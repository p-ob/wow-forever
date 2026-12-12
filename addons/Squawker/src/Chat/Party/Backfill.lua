---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store
local Comm = ns.Comm

---@class SquawkerPartyBackfill
local PartyBackfill = {}
ns.PartyBackfill = PartyBackfill

local MAX_BACKFILL_MESSAGES = 40
local MAX_BACKFILL_LOOT = 20
local MAX_STATS_SOURCES = 10
local MESSAGE_SKEW_WINDOW = 120
local LOOT_SKEW_WINDOW = 300

local REQUEST_COOLDOWN = 60
-- Must exceed the longest responder election delay (1.0 + 10 * 0.8 + 0.4 = 9.4s)
local REQUEST_TIMEOUT = 14
local REQUEST_TTL = 60
local MAX_REQUEST_ATTEMPTS = 2
local MAX_SEND_RETRIES = 6
local SEND_RETRY_DELAY = 5
local RESPONDER_COOLDOWN = 30
local PAYLOAD_PACE = 0.5
-- Comm sends the first frame immediately and the rest 0.2s apart; wait a bit longer per frame
local FRAME_PACE = 0.25
local END_MARKER_DELAY = 1.0
local MAX_PAYLOAD_RETRIES = 5

local MESSAGES_PER_PACKET = 8
local LOOT_PER_PACKET = 4

local GROUP_CHANNELS = {
    PARTY = true,
    RAID = true,
    INSTANCE_CHAT = true,
}

---@type (fun(partyId: string))[]
local listeners = {}

---@class SquawkerBackfillRequest
---@field nonce string
---@field channel string
---@field partyId string
---@field sentAt number
---@field responderKey? string
---@field statsAccepted boolean
---@field attempt integer
---@field reason string
---@field runResetAt? integer Party run-reset generation when the request was sent

---@class SquawkerBackfillWatermarks
---@field msg integer
---@field loot integer

---@type SquawkerBackfillRequest?
local pending = nil
---@type table<string, number>
local lastRequestAtByParty = {}
local scheduleToken = 0

---@type table<string, { token: integer }>
local scheduledResponses = {}
---@type table<string, boolean>
local claimedNonces = {}
---@type table<string, number>
local responderCooldowns = {}

---@return number
local function nowMono()
    if GetTime then
        local ok, t = pcall(GetTime)
        if ok and not Util.HasSecret(t) and type(t) == "number" then
            return t
        end
    end
    return time and time() or 0
end

---@param partyId string
local function notifyListeners(partyId)
    for i = 1, #listeners do
        pcall(listeners[i], partyId)
    end
end

---Registers a listener notified when backfilled data is merged into a party thread.
---@param fn fun(partyId: string)
function PartyBackfill.RegisterListener(fn)
    if type(fn) ~= "function" then
        return
    end
    for i = 1, #listeners do
        if listeners[i] == fn then
            return
        end
    end
    table.insert(listeners, fn)
end

-- ============================================================================
-- Wire Encoding Helpers (Lua 5.1 safe)
-- ============================================================================

---@param s? string|number|boolean
---@return string
local function esc(s)
    if s == nil then
        return ""
    end
    return (tostring(s):gsub("[%%~;,:/\n\r|]", function(ch)
        return string.format("%%%02X", string.byte(ch))
    end))
end

---@param s? string
---@return string
local function unesc(s)
    if type(s) ~= "string" or s == "" then
        return ""
    end
    return (s:gsub("%%(%x%x)", function(hex)
        return string.char(tonumber(hex, 16) or 63)
    end))
end

---@param s? string
---@return string?
local function unescOpt(s)
    local v = unesc(s)
    return (v ~= "") and v or nil
end

---@param s string
---@param sep string
---@return string[]
local function splitPlain(s, sep)
    local out = {}
    if type(s) ~= "string" then
        return out
    end
    local start = 1
    while true do
        local idx = s:find(sep, start, true)
        if not idx then
            table.insert(out, s:sub(start))
            break
        end
        table.insert(out, s:sub(start, idx - 1))
        start = idx + #sep
    end
    return out
end

---@return string
local function newNonce()
    return string.format("%04x%04x", math.random(0, 65535), math.random(0, 65535))
end

---@param msg SquawkerPartyMessage
---@return string
function PartyBackfill.EncodeMessage(msg)
    return table.concat({
        tostring(math.floor(msg.t or 0)),
        esc(msg.senderKey or ""),
        esc(msg.senderName or ""),
        esc(msg.senderClass or ""),
        esc(msg.chatType or ""),
        esc(msg.m or ""),
    }, ";")
end

---@param record string
---@return SquawkerPartyMessage?
function PartyBackfill.DecodeMessage(record)
    local f = splitPlain(record, ";")
    if #f < 6 then
        return nil
    end
    local t = tonumber(f[1])
    local m = unesc(f[6])
    if not t or t <= 0 or m == "" or #m > 1000 then
        return nil
    end
    local chatType = unescOpt(f[5])
    if chatType and #chatType > 32 then
        chatType = nil
    end
    return {
        t = math.floor(t),
        senderKey = unesc(f[2]),
        senderName = unesc(f[3]),
        senderClass = unescOpt(f[4]),
        chatType = chatType,
        m = m,
    }
end

---@param item SquawkerPartyLootItem
---@return string
function PartyBackfill.EncodeLoot(item)
    local rollParts = {}
    local rolls = type(item.rolls) == "table" and item.rolls or {}
    for i = 1, #rolls do
        local r = rolls[i]
        table.insert(rollParts, table.concat({
            esc(r.playerName or ""),
            esc(r.playerKey or ""),
            esc(r.playerClass or ""),
            esc(r.rollType or ""),
            tostring(r.roll or ""),
        }, ":"))
    end
    return table.concat({
        tostring(math.floor(item.t or 0)),
        esc(item.itemLink or ""),
        tostring(item.quantity or ""),
        esc(item.winnerName or ""),
        esc(item.winnerKey or ""),
        esc(item.winnerClass or ""),
        esc(item.winnerRollType or ""),
        esc(item.winType or ""),
        tostring(item.winnerRoll or ""),
        item.allPassed and "1" or "0",
        table.concat(rollParts, "/"),
    }, ";")
end

---@param record string
---@return SquawkerPartyLootItem?
function PartyBackfill.DecodeLoot(record)
    local f = splitPlain(record, ";")
    if #f < 11 then
        return nil
    end
    local t = tonumber(f[1])
    local link = unesc(f[2])
    if not t or t <= 0 or not link:find("|Hitem:", 1, true) then
        return nil
    end
    ---@type SquawkerPartyLootRoll[]
    local rolls = {}
    if f[11] ~= "" then
        local rawRolls = splitPlain(f[11], "/")
        for i = 1, math.min(#rawRolls, 40) do
            local rf = splitPlain(rawRolls[i], ":")
            if #rf >= 5 then
                local pName = unesc(rf[1])
                if pName ~= "" then
                    table.insert(rolls, {
                        playerName = pName,
                        playerKey = unescOpt(rf[2]),
                        playerClass = unescOpt(rf[3]),
                        rollType = unesc(rf[4]),
                        roll = tonumber(rf[5]),
                    })
                end
            end
        end
    end
    return {
        id = "",
        t = math.floor(t),
        itemLink = link,
        itemName = "",
        quality = 0,
        quantity = tonumber(f[3]),
        winnerName = unescOpt(f[4]),
        winnerKey = unescOpt(f[5]),
        winnerClass = unescOpt(f[6]),
        winnerRollType = unescOpt(f[7]),
        winType = unescOpt(f[8]),
        winnerRoll = tonumber(f[9]),
        allPassed = (f[10] == "1") or nil,
        rolls = rolls,
    }
end

-- ============================================================================
-- Group Helpers
-- ============================================================================

---@param channel string
---@return integer category
local function categoryForChannel(channel)
    if channel == "INSTANCE_CHAT" then
        return _G["LE_PARTY_CATEGORY_INSTANCE"] or (Enum and Enum.PartyCategory and Enum.PartyCategory.Instance) or 2
    end
    return _G["LE_PARTY_CATEGORY_HOME"] or (Enum and Enum.PartyCategory and Enum.PartyCategory.Home) or 1
end

---@param channel string
---@return SquawkerPartyThread?
local function getPartyForChannel(channel)
    if not (Store and Store.GetActiveParty) then
        return nil
    end
    local party = Store.GetActiveParty(categoryForChannel(channel))
    if party and party.active then
        return party
    end
    return nil
end

---Returns true when `senderKey` is a current member of the local player's group.
---Checks live party/raid units first, then the active party roster (excluding members who left).
---Fails closed when membership cannot be confirmed.
---@param senderKey string
---@param party? SquawkerPartyThread
---@return boolean
function PartyBackfill.IsGroupMember(senderKey, party)
    if type(senderKey) ~= "string" or senderKey == "" then
        return false
    end
    if ns.Actions and ns.Actions.FindGroupUnitToken and ns.Actions.FindGroupUnitToken(senderKey) then
        return true
    end
    if type(party) == "table" and type(party.members) == "table" then
        local wantLower = Util.NormalizePlayer(senderKey):lower()
        for key, m in pairs(party.members) do
            if type(m) == "table" and not m.left and type(key) == "string" and key:lower() == wantLower then
                return true
            end
        end
    end
    return false
end

---Computes this client's responder rank among current members (0 = first), excluding the requester.
---All clients sort the same roster keys, so ranks agree without extra coordination.
---@param selfKey string
---@param requesterKey string
---@param memberKeys string[]
---@return integer
function PartyBackfill.ComputeResponderRank(selfKey, requesterKey, memberKeys)
    local selfLower = (selfKey or ""):lower()
    local reqLower = (requesterKey or ""):lower()
    local sorted = {}
    local seen = {}
    for i = 1, #memberKeys do
        local k = memberKeys[i]:lower()
        if k ~= reqLower and not seen[k] then
            seen[k] = true
            table.insert(sorted, k)
        end
    end
    if not seen[selfLower] and selfLower ~= reqLower then
        table.insert(sorted, selfLower)
    end
    table.sort(sorted)
    for i = 1, #sorted do
        if sorted[i] == selfLower then
            return i - 1
        end
    end
    return #sorted
end

---Returns the delay before this client offers a backfill response.
---The group leader responds first; other members wait by roster rank.
---@param rank integer
---@param isLeader boolean
---@param jitter? number
---@return number
function PartyBackfill.ComputeResponderDelay(rank, isLeader, jitter)
    local j = jitter or (math.random() * 0.4)
    if isLeader then
        return 0.3 + j
    end
    return 1.0 + (math.min(rank, 10) * 0.8) + j
end

---@param party SquawkerPartyThread
---@return string[]
local function getMemberKeys(party)
    local keys = {}
    if type(party.members) == "table" then
        for key, m in pairs(party.members) do
            if type(key) == "string" and type(m) == "table" and not m.left then
                table.insert(keys, key)
            end
        end
    end
    return keys
end

---@return boolean
local function isLocalLeader()
    if UnitIsGroupLeader then
        local ok, isLeader = pcall(UnitIsGroupLeader, "player")
        if ok and not Util.HasSecret(isLeader) then
            return isLeader and true or false
        end
    end
    return false
end

-- ============================================================================
-- Requester
-- ============================================================================

---@param party SquawkerPartyThread
---@return integer sinceMsgT, integer sinceLootT
local function getLocalWatermarks(party)
    local sinceMsgT, sinceLootT = 0, 0
    local msgs = type(party.messages) == "table" and party.messages or {}
    for i = #msgs, 1, -1 do
        local m = msgs[i]
        if type(m.t) == "number" and m.t > sinceMsgT and not m.backfilled then
            sinceMsgT = m.t
            break
        end
    end
    local loot = type(party.loot) == "table" and party.loot or {}
    for i = #loot, 1, -1 do
        local l = loot[i]
        if type(l.t) == "number" and l.t > sinceLootT and not l.backfilled then
            sinceLootT = l.t
            break
        end
    end
    return sinceMsgT, sinceLootT
end

local sendRequest

---@param attempt integer
---@param reason string
---@param sendTries integer
---@param watermarks? SquawkerBackfillWatermarks Captured before any catch-up so new traffic can't hide missing history
sendRequest = function(attempt, reason, sendTries, watermarks)
    if not (Comm and Comm.Send) then
        return
    end
    local channel = Comm.GetActiveGroupChannel and Comm.GetActiveGroupChannel() or nil
    if not channel then
        pending = nil
        return
    end
    local party = getPartyForChannel(channel)
    if not party then
        pending = nil
        return
    end

    -- Cooldown is per party, so joining a different group still gets its own catch-up
    if attempt == 1 and sendTries == 0 then
        local lastAt = lastRequestAtByParty[party.id]
        if lastAt and (nowMono() - lastAt) < REQUEST_COOLDOWN then
            return
        end
    end

    if not watermarks then
        local m, l = getLocalWatermarks(party)
        watermarks = { msg = m, loot = l }
    end
    local wantStats = (reason == "join") and (party.stats == nil) and (party.backfilledStats == nil)
    local nonce = newNonce()
    local payload = table.concat({
        nonce,
        tostring(watermarks.msg),
        tostring(watermarks.loot),
        wantStats and "1" or "0",
    }, "~")

    local ok, why = Comm.Send("PBQ", payload, channel)
    if not ok then
        local tries = sendTries + 1
        if (why == "lockdown" or why == "rate_limited") and tries < MAX_SEND_RETRIES and C_Timer and C_Timer.After then
            C_Timer.After(SEND_RETRY_DELAY, function()
                sendRequest(attempt, reason, tries, watermarks)
            end)
        end
        return
    end

    lastRequestAtByParty[party.id] = nowMono()
    pending = {
        nonce = nonce,
        channel = channel,
        partyId = party.id,
        sentAt = nowMono(),
        responderKey = nil,
        statsAccepted = wantStats,
        attempt = attempt,
        reason = reason,
        runResetAt = party.runResetAt,
    }

    if C_Timer and C_Timer.After then
        C_Timer.After(REQUEST_TIMEOUT, function()
            if pending and pending.nonce == nonce and not pending.responderKey then
                pending = nil
                if attempt < MAX_REQUEST_ATTEMPTS then
                    sendRequest(attempt + 1, reason, 0, watermarks)
                end
            end
        end)
    end
end

---Schedules a backfill request after joining a group or reloading while in one.
---Watermarks are captured now: zero for a new join (fetch full recent history), or the saved
---pre-catch-up values for reload/login, and are preserved across retries.
---@param reason "join"|"reload"|"login"
---@param delay? number
function PartyBackfill.ScheduleRequest(reason, delay)
    ---@type SquawkerBackfillWatermarks?
    local watermarks = nil
    if reason == "join" then
        watermarks = { msg = 0, loot = 0 }
    else
        local party = Store and Store.GetActiveParty and Store.GetActiveParty() or nil
        if party and party.active then
            local m, l = getLocalWatermarks(party)
            watermarks = { msg = m, loot = l }
        end
    end
    scheduleToken = scheduleToken + 1
    local myToken = scheduleToken
    local function fire()
        if myToken ~= scheduleToken then
            return
        end
        sendRequest(1, reason, 0, watermarks)
    end
    if C_Timer and C_Timer.After and (delay or 0) > 0 then
        C_Timer.After(delay, fire)
    else
        fire()
    end
end

---@param sender SquawkerCommSender
---@param nonce string
---@return SquawkerPartyThread?
local function acceptFromResponder(sender, nonce)
    if not pending or pending.nonce ~= nonce then
        return nil
    end
    if (nowMono() - pending.sentAt) > REQUEST_TTL then
        pending = nil
        return nil
    end
    local party = Store and Store.GetPartyById and Store.GetPartyById(pending.partyId) or nil
    if not party or not party.active then
        return nil
    end
    if not PartyBackfill.IsGroupMember(sender.key, party) then
        return nil
    end
    -- A run reset since the request means shared stats belong to the previous run
    if (party.runResetAt or 0) ~= (pending.runResetAt or 0) then
        pending.statsAccepted = false
    end
    local senderLower = sender.key:lower()
    if pending.responderKey == nil then
        pending.responderKey = senderLower
    elseif pending.responderKey ~= senderLower then
        return nil
    end
    return party
end

---@param party SquawkerPartyThread
---@param fields string[]
---@param sender SquawkerCommSender
local function applyStatsPacket(party, fields, sender)
    if not pending or not pending.statsAccepted then
        return false
    end
    if party.stats ~= nil then
        return false
    end
    local metricKey = unesc(fields[3])
    local maxAmount = tonumber(fields[4])
    local totalAmount = tonumber(fields[5])
    local duration = tonumber(fields[6])
    if metricKey == "" or #metricKey > 32 or not maxAmount or not totalAmount then
        return false
    end
    ---@type SquawkerPartyStatsSourceSnapshot[]
    local sources = {}
    local raw = (fields[7] and fields[7] ~= "") and splitPlain(fields[7], ",") or {}
    for i = 1, math.min(#raw, MAX_STATS_SOURCES) do
        local sf = splitPlain(raw[i], ";")
        local amt = tonumber(sf[6])
        local name = unesc(sf[3])
        if #sf >= 8 and amt and name ~= "" then
            local pKey = unescOpt(sf[2])
            table.insert(sources, {
                key = unescOpt(sf[1]) or ("bf:" .. i),
                playerKey = pKey,
                name = name,
                classFilename = unescOpt(sf[4]),
                specIconID = tonumber(sf[5]),
                totalAmount = amt,
                amountPerSecond = tonumber(sf[7]),
                deathTimeSeconds = tonumber(sf[8]),
                isLocalPlayer = (pKey ~= nil and Util.IsSelfPlayer and Util.IsSelfPlayer(pKey)) or false,
            })
        end
    end
    if #sources == 0 then
        return false
    end
    local bf = party.backfilledStats
    if type(bf) ~= "table" then
        bf = {
            updatedAt = time and time() or 0,
            durationSeconds = duration,
            metrics = {},
            sharedBy = sender.name,
        }
        party.backfilledStats = bf
    end
    bf.metrics[metricKey] = {
        maxAmount = maxAmount,
        totalAmount = totalAmount,
        durationSeconds = duration,
        sources = sources,
    }
    if duration and (not bf.durationSeconds or duration > bf.durationSeconds) then
        bf.durationSeconds = duration
    end
    return true
end

---@param payload string
---@param sender SquawkerCommSender
---@param channel string
local function onBackfillData(payload, sender, channel)
    if channel ~= "WHISPER" then
        return
    end
    local fields = splitPlain(payload, "~")
    if #fields < 2 then
        return
    end
    local nonce, kind = fields[1], fields[2]
    local party = acceptFromResponder(sender, nonce)
    if not party then
        return
    end

    local changed = false
    if kind == "M" then
        local incoming = {}
        local raw = (fields[3] and fields[3] ~= "") and splitPlain(fields[3], ",") or {}
        for i = 1, math.min(#raw, MESSAGES_PER_PACKET * 2) do
            local msg = PartyBackfill.DecodeMessage(raw[i])
            if msg then
                table.insert(incoming, msg)
            end
        end
        changed = (Store.MergeBackfilledPartyMessages and Store.MergeBackfilledPartyMessages(party, incoming) or 0) > 0
    elseif kind == "L" then
        local incoming = {}
        local raw = (fields[3] and fields[3] ~= "") and splitPlain(fields[3], ",") or {}
        for i = 1, math.min(#raw, LOOT_PER_PACKET * 2) do
            local item = PartyBackfill.DecodeLoot(raw[i])
            if item then
                table.insert(incoming, item)
            end
        end
        if Store.MergeBackfilledPartyLoot then
            local added, updated = Store.MergeBackfilledPartyLoot(party, incoming)
            changed = (added + updated) > 0
        end
    elseif kind == "S" then
        changed = applyStatsPacket(party, fields, sender)
    elseif kind == "E" then
        pending = nil
    end

    if changed then
        notifyListeners(party.id)
    end
end

---@param payload string
---@param sender SquawkerCommSender
---@param channel string
local function onBackfillClaim(payload, sender, channel)
    if not GROUP_CHANNELS[channel] then
        return
    end
    local nonce = payload
    if type(nonce) ~= "string" or nonce == "" then
        return
    end
    -- Only a confirmed current group member's claim may cancel responders or lock in the requester
    if not PartyBackfill.IsGroupMember(sender.key, getPartyForChannel(channel)) then
        return
    end
    claimedNonces[nonce] = true
    -- Responder side: another member already claimed this request, so cancel ours.
    local sched = scheduledResponses[nonce]
    if sched then
        scheduledResponses[nonce] = nil
    end
    -- Requester side: lock in the first claimant as the only accepted responder.
    if pending and pending.nonce == nonce and pending.responderKey == nil then
        local party = Store and Store.GetPartyById and Store.GetPartyById(pending.partyId) or nil
        if PartyBackfill.IsGroupMember(sender.key, party) then
            pending.responderKey = sender.key:lower()
        end
    end
end

-- ============================================================================
-- Responder
-- ============================================================================

---@param party SquawkerPartyThread
---@param sinceMsgT integer
---@param sinceLootT integer
---@param wantStats boolean
---@return string[]
function PartyBackfill.BuildResponsePayloads(nonce, party, sinceMsgT, sinceLootT, wantStats)
    ---@type string[]
    local payloads = {}

    local msgs = type(party.messages) == "table" and party.messages or {}
    local selected = {}
    local minMsgT = (sinceMsgT > 0) and (sinceMsgT - MESSAGE_SKEW_WINDOW) or 0
    for i = #msgs, 1, -1 do
        local m = msgs[i]
        if #selected >= MAX_BACKFILL_MESSAGES then
            break
        end
        if type(m) == "table" and type(m.m) == "string" and m.m ~= "" and (m.t or 0) >= minMsgT and not m.backfilled then
            table.insert(selected, 1, m)
        end
    end
    for i = 1, #selected, MESSAGES_PER_PACKET do
        local recs = {}
        for j = i, math.min(#selected, i + MESSAGES_PER_PACKET - 1) do
            table.insert(recs, PartyBackfill.EncodeMessage(selected[j]))
        end
        table.insert(payloads, nonce .. "~M~" .. table.concat(recs, ","))
    end

    local loot = type(party.loot) == "table" and party.loot or {}
    local selectedLoot = {}
    local minLootT = (sinceLootT > 0) and (sinceLootT - LOOT_SKEW_WINDOW) or 0
    for i = #loot, 1, -1 do
        local l = loot[i]
        if #selectedLoot >= MAX_BACKFILL_LOOT then
            break
        end
        if type(l) == "table" and type(l.itemLink) == "string" and (l.t or 0) >= minLootT and not l.backfilled then
            table.insert(selectedLoot, 1, l)
        end
    end
    for i = 1, #selectedLoot, LOOT_PER_PACKET do
        local recs = {}
        for j = i, math.min(#selectedLoot, i + LOOT_PER_PACKET - 1) do
            table.insert(recs, PartyBackfill.EncodeLoot(selectedLoot[j]))
        end
        table.insert(payloads, nonce .. "~L~" .. table.concat(recs, ","))
    end

    if wantStats and type(party.stats) == "table" and type(party.stats.metrics) == "table" then
        for metricKey, snap in pairs(party.stats.metrics) do
            if type(snap) == "table" and type(snap.sources) == "table" and #snap.sources > 0 then
                local srcRecs = {}
                for i = 1, math.min(#snap.sources, MAX_STATS_SOURCES) do
                    local s = snap.sources[i]
                    table.insert(srcRecs, table.concat({
                        esc(s.key or ""),
                        esc(s.playerKey or ""),
                        esc(s.name or ""),
                        esc(s.classFilename or ""),
                        tostring(s.specIconID or ""),
                        tostring(s.totalAmount or 0),
                        tostring(s.amountPerSecond or ""),
                        tostring(s.deathTimeSeconds or ""),
                    }, ";"))
                end
                table.insert(payloads, table.concat({
                    nonce,
                    "S",
                    esc(metricKey),
                    tostring(snap.maxAmount or 0),
                    tostring(snap.totalAmount or 0),
                    tostring(snap.durationSeconds or party.stats.durationSeconds or ""),
                    table.concat(srcRecs, ","),
                }, "~"))
            end
        end
    end

    table.insert(payloads, nonce .. "~E")
    return payloads
end

---Whispers response payloads one at a time. Each packet waits for all of its Comm frames to go out
---(the first is sent immediately, the rest 0.2s apart) before the next starts, and the end marker gets an
---extra delay so it can never arrive before the last data packet finishes reassembling.
---Stops if `isStillValid()` returns false (requester left, or this client left the group).
---@param payloads string[]
---@param target string
---@param isStillValid fun(): boolean
local function sendPayloads(payloads, target, isStillValid)
    local function sendAt(idx, retries)
        if idx > #payloads or not Comm or (Comm.IsMessagingRestricted and Comm.IsMessagingRestricted()) then
            return
        end
        if not isStillValid() then
            return
        end
        local ok, reason = false, "unsupported"
        if Comm.Send then
            ok, reason = Comm.Send("PBD", payloads[idx], "WHISPER", target)
        end
        if not ok and reason == "rate_limited" and retries < MAX_PAYLOAD_RETRIES then
            if C_Timer and C_Timer.After then
                C_Timer.After(PAYLOAD_PACE, function()
                    sendAt(idx, retries + 1)
                end)
            end
            return
        end
        if idx < #payloads then
            local frames = Comm.EncodeFrames and Comm.EncodeFrames("PBD", payloads[idx]) or nil
            local frameCount = (type(frames) == "table") and #frames or 1
            local wait = (frameCount * FRAME_PACE) + PAYLOAD_PACE
            if idx + 1 == #payloads then
                wait = wait + END_MARKER_DELAY
            end
            if C_Timer and C_Timer.After then
                C_Timer.After(wait, function()
                    sendAt(idx + 1, 0)
                end)
            else
                sendAt(idx + 1, 0)
            end
        end
    end
    sendAt(1, 0)
end

---@param payload string
---@param sender SquawkerCommSender
---@param channel string
local function onBackfillRequest(payload, sender, channel)
    if not GROUP_CHANNELS[channel] or not Comm then
        return
    end
    local fields = splitPlain(payload, "~")
    if #fields < 4 then
        return
    end
    local nonce = fields[1]
    local sinceMsgT = tonumber(fields[2]) or 0
    local sinceLootT = tonumber(fields[3]) or 0
    local wantStats = fields[4] == "1"
    if nonce == "" or #nonce > 16 or claimedNonces[nonce] then
        return
    end

    local party = getPartyForChannel(channel)
    if not party or not PartyBackfill.IsGroupMember(sender.key, party) then
        return
    end

    local senderLower = sender.key:lower()
    local lastServed = responderCooldowns[senderLower]
    if lastServed and (nowMono() - lastServed) < RESPONDER_COOLDOWN then
        return
    end

    local hasMessages = type(party.messages) == "table" and #party.messages > 0
    local hasLoot = type(party.loot) == "table" and #party.loot > 0
    if not hasMessages and not hasLoot and not wantStats then
        return
    end

    local partyId = party.id
    local requesterKey = sender.key
    ---Re-checks that this response still belongs to an active group the requester is still in.
    ---@return boolean
    local function isStillValid()
        local p = Store and Store.GetPartyById and Store.GetPartyById(partyId) or nil
        return (p ~= nil) and p.active and PartyBackfill.IsGroupMember(requesterKey, p)
    end

    local selfKey = (Util.GetSelfIdentity and Util.GetSelfIdentity()) or ""
    selfKey = (type(selfKey) == "string" and selfKey ~= "") and Util.NormalizePlayer(selfKey) or ""
    local rank = PartyBackfill.ComputeResponderRank(selfKey, sender.key, getMemberKeys(party))
    local delay = PartyBackfill.ComputeResponderDelay(rank, isLocalLeader())

    local myToken = (scheduledResponses[nonce] and scheduledResponses[nonce].token or 0) + 1
    scheduledResponses[nonce] = { token = myToken }

    local function respond()
        local sched = scheduledResponses[nonce]
        if not sched or sched.token ~= myToken then
            return
        end
        scheduledResponses[nonce] = nil
        if claimedNonces[nonce] then
            return
        end
        if Comm.IsMessagingRestricted and Comm.IsMessagingRestricted() then
            return
        end
        if not isStillValid() then
            return
        end
        local current = Store.GetPartyById(partyId)
        if not current then
            return
        end
        if wantStats and not (InCombatLockdown and InCombatLockdown()) and ns.Actions and ns.Actions.SnapshotActivePartyStats then
            pcall(ns.Actions.SnapshotActivePartyStats, current)
        end
        -- Build first: if there's nothing newer than the requester already has (only the end marker),
        -- stay silent so a member who does have the missing history can claim instead.
        local payloads = PartyBackfill.BuildResponsePayloads(nonce, current, sinceMsgT, sinceLootT, wantStats)
        if #payloads <= 1 then
            return
        end
        local claimed = Comm.Send("PBC", nonce, channel)
        if not claimed then
            return
        end
        claimedNonces[nonce] = true
        responderCooldowns[senderLower] = nowMono()
        sendPayloads(payloads, requesterKey, isStillValid)
    end

    if C_Timer and C_Timer.After then
        C_Timer.After(delay, respond)
    else
        respond()
    end
end

if Comm and Comm.RegisterHandler then
    Comm.RegisterHandler("PBQ", onBackfillRequest)
    Comm.RegisterHandler("PBC", onBackfillClaim)
    Comm.RegisterHandler("PBD", onBackfillData)
end

---@return SquawkerBackfillRequest?
function PartyBackfill.GetPendingRequest()
    return pending
end

---Resets transient state (intended for unit tests).
function PartyBackfill.ResetState()
    pending = nil
    lastRequestAtByParty = {}
    scheduleToken = scheduleToken + 1
    scheduledResponses = {}
    claimedNonces = {}
    responderCooldowns = {}
end
