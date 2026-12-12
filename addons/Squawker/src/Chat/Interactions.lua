---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store
local Comm = ns.Comm

---@class SquawkerInteractions
local Interactions = {}
ns.Interactions = Interactions

Interactions.BUCKET_SECONDS = 15
Interactions.MAX_TRACKED_MESSAGES = 400
Interactions.MAX_REPLY_SENDER_LEN = 32
Interactions.MAX_REPLY_SNIPPET_LEN = 90

---@type SquawkerReactionDef[]
Interactions.REACTIONS = {
    { id = "check", label = "Yes", icon = "Interface\\RaidFrame\\ReadyCheck-Ready" },
    { id = "star", label = "Star", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1" },
    { id = "skull", label = "Skull", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8" },
    { id = "diamond", label = "Diamond", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_3" },
    { id = "triangle", label = "Triangle", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_4" },
    { id = "question", label = "Question", icon = "Interface\\RaidFrame\\ReadyCheck-Waiting" },
    { id = "cross", label = "No", icon = "Interface\\RaidFrame\\ReadyCheck-NotReady" },
}

---@type table<string, SquawkerReactionDef>
Interactions.REACTION_BY_ID = {}
for i = 1, #Interactions.REACTIONS do
    local def = Interactions.REACTIONS[i]
    Interactions.REACTION_BY_ID[def.id] = def
end

---Quick-react subset shown directly on row hover.
---@type string[]
Interactions.QUICK_REACTIONS = { "check", "star", "skull" }

---@type table<string, table<string, table<string, table<string, SquawkerReactionActor>>>>
-- reactionsByThread[threadId][msgId][reactionId][actorLookupKey] = { key, name, isSelf }
local reactionsByThread = {}

---@type table<string, table<string, SquawkerReplyRef>>
-- repliesByThread[threadId][replyMsgId] = { targetMsgId, targetSender, targetSnippet }
local repliesByThread = {}

---@type { kind: "rxn"|"rpl", threadId: string, msgId: string }[]
local trackedOrder = {}
---@type table<string, boolean>
local trackedSet = {}

---@type (fun(threadId: string))[]
local listeners = {}

---@param threadId string
local function notifyListeners(threadId)
    for i = 1, #listeners do
        pcall(listeners[i], threadId)
    end
end

---Registers a listener notified whenever a thread's reactions or reply links change.
---@param fn fun(threadId: string)
function Interactions.RegisterListener(fn)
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

---@param kind "rxn"|"rpl"
---@param threadId string
---@param msgId string
local function trackEntry(kind, threadId, msgId)
    local key = kind .. "|" .. threadId .. "|" .. msgId
    if trackedSet[key] then
        return
    end
    trackedSet[key] = true
    table.insert(trackedOrder, { kind = kind, threadId = threadId, msgId = msgId })
    while #trackedOrder > Interactions.MAX_TRACKED_MESSAGES do
        local oldest = table.remove(trackedOrder, 1)
        if oldest then
            local oldKey = oldest.kind .. "|" .. oldest.threadId .. "|" .. oldest.msgId
            trackedSet[oldKey] = nil
            if oldest.kind == "rxn" then
                local tMap = reactionsByThread[oldest.threadId]
                if tMap then
                    tMap[oldest.msgId] = nil
                    if next(tMap) == nil then
                        reactionsByThread[oldest.threadId] = nil
                    end
                end
            else
                local tMap = repliesByThread[oldest.threadId]
                if tMap then
                    tMap[oldest.msgId] = nil
                    if next(tMap) == nil then
                        repliesByThread[oldest.threadId] = nil
                    end
                end
            end
        end
    end
end

---@param str string
---@return string
local function hashTextHex(str)
    local h = 5381
    for i = 1, #str do
        h = (h * 33 + string.byte(str, i)) % 2147483647
    end
    return string.format("%08x", h)
end

---@param rawText? string
---@return string
local function normalizeTextForHash(rawText)
    if type(rawText) ~= "string" then
        return ""
    end
    local stripped = Util.StripChatFormatting(rawText:gsub("^%[To [^%]]+%]%s*", ""))
    local trimmed = Util.Trim(stripped):gsub("%s+", " ")
    return trimmed
end

---Returns the local player's lowercased BattleTag when available via `BNGetInfo()`.
---@return string?
function Interactions.GetSelfBNetKey()
    if BNGetInfo then
        local ok, _, battleTag = pcall(BNGetInfo)
        if ok and not Util.HasSecret(battleTag) and type(battleTag) == "string" and battleTag ~= "" then
            return battleTag:lower()
        end
    end
    return nil
end

---@param senderKey? string
---@param isBNet? boolean
---@return string
local function normalizeSenderSlug(senderKey, isBNet)
    if isBNet then
        if type(senderKey) == "string" and senderKey ~= "" then
            local clean = senderKey:lower():gsub("^bnet:", ""):gsub("[:|%s]+", "")
            if clean ~= "" then
                return "bn-" .. clean:sub(1, 24)
            end
        end
        return "bnet"
    end
    if type(senderKey) ~= "string" or senderKey == "" then
        return "unknown"
    end
    local short = Util.StripRealm(senderKey):lower()
    short = short:gsub("[:|%s]+", "")
    if short == "" then
        return "unknown"
    end
    return short:sub(1, 24)
end

---Computes a deterministic, compact fingerprint for a message at a specific 15-second bucket.
---@param senderKey? string
---@param timestamp? integer
---@param rawText? string
---@param opts? { isBNet?: boolean, bucketOffset?: integer }
---@return string?
function Interactions.ComputeMessageId(senderKey, timestamp, rawText, opts)
    local normText = normalizeTextForHash(rawText)
    if normText == "" then
        return nil
    end
    local isBNet = (opts and opts.isBNet) and true or false
    local slug = normalizeSenderSlug(senderKey, isBNet)
    local ts = (type(timestamp) == "number" and timestamp > 0) and timestamp or 0
    local bucket = math.floor(ts / Interactions.BUCKET_SECONDS) + ((opts and opts.bucketOffset) or 0)
    if bucket < 0 then
        bucket = 0
    end
    return slug .. ":" .. tostring(bucket) .. ":" .. hashTextHex(normText)
end

---Returns candidate fingerprints covering +/- 1 time bucket (30s total skew tolerance).
---@param senderKey? string
---@param timestamp? integer
---@param rawText? string
---@param opts? { isBNet?: boolean }
---@return string[]
function Interactions.GetCandidateMessageIds(senderKey, timestamp, rawText, opts)
    local isBNet = (opts and opts.isBNet) and true or false
    local primary = Interactions.ComputeMessageId(senderKey, timestamp, rawText, { isBNet = isBNet, bucketOffset = 0 })
    if not primary then
        return {}
    end
    ---@type string[]
    local out = { primary }
    local seen = { [primary] = true }
    local prev = Interactions.ComputeMessageId(senderKey, timestamp, rawText, { isBNet = isBNet, bucketOffset = -1 })
    if prev and not seen[prev] then
        seen[prev] = true
        table.insert(out, prev)
    end
    local nextId = Interactions.ComputeMessageId(senderKey, timestamp, rawText, { isBNet = isBNet, bucketOffset = 1 })
    if nextId and not seen[nextId] then
        seen[nextId] = true
        table.insert(out, nextId)
    end
    return out
end

---@param text? string
---@param maxLen integer
---@return string
local function sanitizeWireField(text, maxLen)
    if type(text) ~= "string" then
        return ""
    end
    local clean = Util.StripChatFormatting(text)
    clean = clean:gsub("[|\r\n\t]+", " ")
    clean = Util.Trim(clean:gsub("%s+", " "))
    if #clean > maxLen then
        clean = clean:sub(1, maxLen - 3) .. "..."
    end
    return clean
end

---@return string lookupKey, string displayName
local function getSelfActor()
    local selfFull = Util.GetSelfIdentity and Util.GetSelfIdentity() or nil
    if type(selfFull) == "string" and selfFull ~= "" then
        local normKey, shortName = Util.NormalizePlayer(selfFull)
        return normKey:lower(), shortName
    end
    return "self", "You"
end

---@param threadId? string
---@return string kind, string val
local function parseThreadId(threadId)
    if type(threadId) ~= "string" or threadId == "" or threadId == "all" then
        return "all", ""
    end
    local kind, val = threadId:match("^([^:]+):(.*)$")
    if kind and val then
        return kind, val
    end
    return "all", ""
end

---Resolves the addon comm channel & target for an outgoing reaction or reply on `threadId`.
---@param threadId? string
---@param opts? { allChatTarget?: { chatType?: string } }
---@return "WHISPER"|"PARTY"|"RAID"|"INSTANCE_CHAT"|"GUILD"|"OFFICER"|"BNET"|nil channel, string|integer|nil target
function Interactions.ResolveOutgoingTarget(threadId, opts)
    local kind, val = parseThreadId(threadId)
    local Actions = ns.Actions

    if kind == "dm" and val ~= "" then
        local partner = Store and Store.GetPlayer and Store.GetPlayer(val) or nil
        if Actions and Actions.GetPlayerPresence then
            local presence = Actions.GetPlayerPresence(val, partner)
            if presence and presence.status == "offline" then
                return nil, nil
            end
        end
        return "WHISPER", val
    elseif kind == "bnet" and val ~= "" then
        local thread = Store and Store.GetBNetThread and Store.GetBNetThread(val) or nil
        local bnInfo = Actions and Actions.GetBNetFriendInfo and Actions.GetBNetFriendInfo(val, thread and thread.lastAccountID or nil) or nil
        if not bnInfo or not bnInfo.isOnline or type(bnInfo.gameAccountID) ~= "number" or bnInfo.gameAccountID <= 0 then
            return nil, nil
        end
        return "BNET", bnInfo.gameAccountID
    elseif kind == "party" and val ~= "" then
        local party = Store and Store.GetPartyById and Store.GetPartyById(val) or nil
        if not party or not party.active then
            return nil, nil
        end
        local instCat = _G["LE_PARTY_CATEGORY_INSTANCE"] or (Enum and Enum.PartyCategory and Enum.PartyCategory.Instance) or 2
        if party.category == instCat then
            return "INSTANCE_CHAT", nil
        elseif party.isRaid then
            return "RAID", nil
        end
        return "PARTY", nil
    elseif kind == "channel" then
        if val == "Guild" then
            if IsInGuild and IsInGuild() then
                return "GUILD", nil
            end
            return nil, nil
        elseif val == "Officer" then
            if Actions and Actions.CanSpeakInOfficerChat and Actions.CanSpeakInOfficerChat() then
                return "OFFICER", nil
            end
            return nil, nil
        end
        return nil, nil
    elseif kind == "all" and opts and type(opts.allChatTarget) == "table" then
        local ct = opts.allChatTarget.chatType
        if ct == "GUILD" then
            return (IsInGuild and IsInGuild()) and "GUILD" or nil, nil
        elseif ct == "OFFICER" then
            return (Actions and Actions.CanSpeakInOfficerChat and Actions.CanSpeakInOfficerChat()) and "OFFICER" or nil, nil
        elseif ct == "INSTANCE_CHAT" or ct == "RAID" or ct == "PARTY" then
            local activeChan = Comm and Comm.GetActiveGroupChannel and Comm.GetActiveGroupChannel() or nil
            if activeChan then
                return ct, nil
            end
            return nil, nil
        end
    end

    return nil, nil
end

---Returns true when `threadId` supports out-of-band Squawker reactions and inline replies.
---@param threadId? string
---@param opts? { allChatTarget?: { chatType?: string } }
---@return boolean
function Interactions.SupportsThread(threadId, opts)
    local chan = Interactions.ResolveOutgoingTarget(threadId, opts)
    return chan ~= nil
end

---@param channel string
---@param sender SquawkerCommSender
---@return string? threadId
local function resolveIncomingThreadId(channel, sender)
    if channel == "WHISPER" then
        local resolved = (Store and Store.FindPlayerByName and Store.FindPlayerByName(sender.key))
            or (Store and Store.FindPlayerByName and Store.FindPlayerByName(sender.name))
            or sender.key
        return "dm:" .. resolved
    elseif channel == "BNET" then
        if type(sender.bnetKey) == "string" and sender.bnetKey ~= "" then
            return "bnet:" .. sender.bnetKey
        end
        return nil
    elseif channel == "GUILD" then
        return "channel:Guild"
    elseif channel == "OFFICER" then
        return "channel:Officer"
    elseif channel == "PARTY" or channel == "RAID" or channel == "INSTANCE_CHAT" then
        local instCat = _G["LE_PARTY_CATEGORY_INSTANCE"] or (Enum and Enum.PartyCategory and Enum.PartyCategory.Instance) or 2
        local homeCat = _G["LE_PARTY_CATEGORY_HOME"] or (Enum and Enum.PartyCategory and Enum.PartyCategory.Home) or 1
        local cat = (channel == "INSTANCE_CHAT") and instCat or homeCat
        local party = (Store and Store.GetActiveParty) and (Store.GetActiveParty(cat) or Store.GetActiveParty()) or nil
        if party and party.active and party.id then
            return "party:" .. party.id
        end
        return nil
    end
    return nil
end

---@param sender SquawkerCommSender
---@return string lookupKey, string displayName
local function resolveSenderActor(sender)
    if sender.isBNet then
        local lookup = ("bnet:" .. (sender.bnetKey or tostring(sender.gameAccountID or ""))):lower()
        return lookup, sender.name or "Battle.net Friend"
    end
    local p = Store and Store.GetPlayer and Store.GetPlayer(sender.key) or nil
    local displayName = (p and p.name) or sender.name or Util.StripRealm(sender.key)
    return sender.key:lower(), displayName
end

---@param threadId string
---@param msgId string
---@param reactionId string
---@param op "+"|"-"
---@param actorLookup string
---@param actorName string
---@param isSelf boolean
---@return boolean changed
local function applyReaction(threadId, msgId, reactionId, op, actorLookup, actorName, isSelf)
    if not Interactions.REACTION_BY_ID[reactionId] then
        return false
    end
    if op == "+" then
        local tMap = reactionsByThread[threadId]
        if not tMap then
            tMap = {}
            reactionsByThread[threadId] = tMap
        end
        local mMap = tMap[msgId]
        if not mMap then
            mMap = {}
            tMap[msgId] = mMap
            trackEntry("rxn", threadId, msgId)
        end
        local rMap = mMap[reactionId]
        if not rMap then
            rMap = {}
            mMap[reactionId] = rMap
        end
        local existed = (rMap[actorLookup] ~= nil)
        rMap[actorLookup] = {
            key = actorLookup,
            name = actorName,
            isSelf = isSelf,
        }
        return not existed
    elseif op == "-" then
        local tMap = reactionsByThread[threadId]
        local mMap = tMap and tMap[msgId] or nil
        local rMap = mMap and mMap[reactionId] or nil
        if not rMap or not rMap[actorLookup] then
            return false
        end
        rMap[actorLookup] = nil
        if next(rMap) == nil then
            mMap[reactionId] = nil
        end
        if next(mMap) == nil then
            tMap[msgId] = nil
        end
        if next(tMap) == nil then
            reactionsByThread[threadId] = nil
        end
        return true
    end
    return false
end

---Toggles the local player's reaction on a message and broadcasts the change over `ns.Comm`.
---Commits local state only after `Comm.Send` accepts the packet so local UI stays in sync with peers.
---@param threadId string
---@param msgId string
---@param reactionId string
---@param opts? { allChatTarget?: { chatType?: string }, candidateIds?: string[] }
---@return boolean added, boolean sent
function Interactions.ToggleReaction(threadId, msgId, reactionId, opts)
    if type(threadId) ~= "string" or threadId == "" or type(msgId) ~= "string" or msgId == "" then
        return false, false
    end
    if not Interactions.REACTION_BY_ID[reactionId] then
        return false, false
    end

    local channel, target = Interactions.ResolveOutgoingTarget(threadId, opts)
    if not channel or not (Comm and Comm.Send) then
        return false, false
    end

    local selfLookup, selfName = getSelfActor()

    -- Collect deduplicated candidate IDs (always including msgId)
    ---@type string[]
    local candidates = {}
    local seen = {}
    if opts and type(opts.candidateIds) == "table" then
        for i = 1, #opts.candidateIds do
            local cid = opts.candidateIds[i]
            if type(cid) == "string" and cid ~= "" and not seen[cid] then
                seen[cid] = true
                table.insert(candidates, cid)
            end
        end
    end
    if not seen[msgId] then
        table.insert(candidates, 1, msgId)
    end

    local tMap = reactionsByThread[threadId]

    -- Check self membership across ALL candidate IDs so an adjacent-bucket self-reaction
    -- is cleanly removed instead of adding a duplicate on another bucket.
    ---@type string[]
    local existingSelfIds = {}
    if tMap then
        for i = 1, #candidates do
            local cid = candidates[i]
            local mMap = tMap[cid]
            local rMap = mMap and mMap[reactionId] or nil
            if rMap and rMap[selfLookup] ~= nil then
                table.insert(existingSelfIds, cid)
            end
        end
    end

    if #existingSelfIds > 0 then
        local anySent = false
        local anyChanged = false
        for i = 1, #existingSelfIds do
            local cid = existingSelfIds[i]
            local payload = "-|" .. reactionId .. "|" .. cid
            if Comm.Send("RXN", payload, channel, target) then
                anySent = true
                if applyReaction(threadId, cid, reactionId, "-", selfLookup, selfName, true) then
                    anyChanged = true
                end
            end
        end
        if anyChanged then
            notifyListeners(threadId)
        end
        return false, anySent
    end

    -- Adding a reaction: if a peer already reacted under an adjacent candidate ID, reuse
    -- that exact ID so counts merge cleanly across clock skew.
    local effectiveMsgId = msgId
    if tMap then
        for i = 1, #candidates do
            local cid = candidates[i]
            if tMap[cid] then
                effectiveMsgId = cid
                break
            end
        end
    end

    local payload = "+|" .. reactionId .. "|" .. effectiveMsgId
    local sent = Comm.Send("RXN", payload, channel, target) and true or false
    if not sent then
        return false, false
    end
    applyReaction(threadId, effectiveMsgId, reactionId, "+", selfLookup, selfName, true)
    notifyListeners(threadId)
    return true, true
end

---Returns aggregated reaction pills for a message (checking +/- 1 bucket for clock skew).
---@param threadId? string
---@param senderKey? string
---@param timestamp? integer
---@param rawText? string
---@param opts? { isBNet?: boolean }
---@return SquawkerReactionSummary[] summaries, string? canonicalMsgId
function Interactions.GetReactionsForMessage(threadId, senderKey, timestamp, rawText, opts)
    if type(threadId) ~= "string" or threadId == "" then
        return {}, nil
    end
    local candidates = Interactions.GetCandidateMessageIds(senderKey, timestamp, rawText, opts)
    if #candidates == 0 then
        return {}, nil
    end
    local tMap = reactionsByThread[threadId]
    if not tMap then
        return {}, candidates[1]
    end

    local matchedId = candidates[1]
    ---@type table<string, table<string, SquawkerReactionActor>>
    local merged = {}
    local foundAny = false
    for i = 1, #candidates do
        local cid = candidates[i]
        local mMap = tMap[cid]
        if mMap then
            if not foundAny then
                matchedId = cid
                foundAny = true
            end
            for reactionId, rMap in pairs(mMap) do
                if Interactions.REACTION_BY_ID[reactionId] then
                    local bucket = merged[reactionId]
                    if not bucket then
                        bucket = {}
                        merged[reactionId] = bucket
                    end
                    for actorKey, actor in pairs(rMap) do
                        bucket[actorKey] = actor
                    end
                end
            end
        end
    end

    if not foundAny then
        return {}, matchedId
    end

    ---@type SquawkerReactionSummary[]
    local out = {}
    for i = 1, #Interactions.REACTIONS do
        local def = Interactions.REACTIONS[i]
        local actorsMap = merged[def.id]
        if actorsMap then
            ---@type string[]
            local names = {}
            local reactedBySelf = false
            for _, actor in pairs(actorsMap) do
                table.insert(names, actor.name or "Someone")
                if actor.isSelf then
                    reactedBySelf = true
                end
            end
            if #names > 0 then
                table.sort(names, function(a, b)
                    return a:lower() < b:lower()
                end)
                table.insert(out, {
                    id = def.id,
                    label = def.label,
                    icon = def.icon,
                    count = #names,
                    reactedBySelf = reactedBySelf,
                    actors = names,
                })
            end
        end
    end
    return out, matchedId
end

---@param threadId string
---@param replyMsgId string
---@param ref SquawkerReplyRef
local function storeReplyRef(threadId, replyMsgId, ref)
    local tMap = repliesByThread[threadId]
    if not tMap then
        tMap = {}
        repliesByThread[threadId] = tMap
    end
    local isNew = (tMap[replyMsgId] == nil)
    tMap[replyMsgId] = ref
    if isNew then
        trackEntry("rpl", threadId, replyMsgId)
    end
end

---Records and broadcasts an out-of-band inline reply link for a chat message just sent.
---@param threadId string
---@param sentText string
---@param targetRef SquawkerReplyTarget
---@param opts? { timestamp?: integer, allChatTarget?: { chatType?: string } }
---@return boolean sent, string? replyMsgId
function Interactions.SendReplyLink(threadId, sentText, targetRef, opts)
    if type(threadId) ~= "string" or threadId == "" or type(sentText) ~= "string" or type(targetRef) ~= "table" then
        return false, nil
    end
    local kind = parseThreadId(threadId)
    local isBNet = (kind == "bnet")
    local selfSenderKey = isBNet
        and Interactions.GetSelfBNetKey()
        or (Util.GetSelfIdentity and Util.GetSelfIdentity() or "You")
    local ts = (opts and type(opts.timestamp) == "number") and opts.timestamp or (time and time() or 0)
    local replyMsgId = Interactions.ComputeMessageId(selfSenderKey, ts, sentText, { isBNet = isBNet })
    if not replyMsgId then
        return false, nil
    end

    local targetMsgId = sanitizeWireField(targetRef.msgId or "", 64)
    local targetSender = sanitizeWireField(targetRef.senderName or "Someone", Interactions.MAX_REPLY_SENDER_LEN)
    local targetSnippet = sanitizeWireField(targetRef.snippet or "", Interactions.MAX_REPLY_SNIPPET_LEN)
    if targetSender == "" then
        targetSender = "Someone"
    end

    storeReplyRef(threadId, replyMsgId, {
        targetMsgId = targetMsgId,
        targetSender = targetSender,
        targetSnippet = targetSnippet,
    })
    notifyListeners(threadId)

    local channel, target = Interactions.ResolveOutgoingTarget(threadId, opts)
    local sent = false
    if channel and Comm and Comm.Send then
        local payload = replyMsgId .. "|" .. targetMsgId .. "|" .. targetSender .. "|" .. targetSnippet
        sent = Comm.Send("RPL", payload, channel, target) and true or false
    end
    return sent, replyMsgId
end

---Looks up inline reply metadata for a rendered message (checking +/- 1 bucket for clock skew).
---@param threadId? string
---@param senderKey? string
---@param timestamp? integer
---@param rawText? string
---@param opts? { isBNet?: boolean }
---@return SquawkerReplyRef?
function Interactions.GetReplyForMessage(threadId, senderKey, timestamp, rawText, opts)
    if type(threadId) ~= "string" or threadId == "" then
        return nil
    end
    local tMap = repliesByThread[threadId]
    if not tMap then
        return nil
    end
    local candidates = Interactions.GetCandidateMessageIds(senderKey, timestamp, rawText, opts)
    for i = 1, #candidates do
        local ref = tMap[candidates[i]]
        if ref then
            return ref
        end
    end
    return nil
end

---@param payload string
---@param sender SquawkerCommSender
---@param channel string
local function onIncomingReaction(payload, sender, channel)
    if type(payload) ~= "string" or payload == "" then
        return
    end
    local op, reactionId, msgId = payload:match("^([+-])|([^|]+)|(.+)$")
    if not op or not reactionId or not msgId or msgId == "" then
        return
    end
    if not Interactions.REACTION_BY_ID[reactionId] then
        return
    end
    local threadId = resolveIncomingThreadId(channel, sender)
    if not threadId then
        return
    end
    local actorLookup, actorName = resolveSenderActor(sender)
    if applyReaction(threadId, msgId, reactionId, op, actorLookup, actorName, false) then
        notifyListeners(threadId)
    end
end

---@param payload string
---@param sender SquawkerCommSender
---@param channel string
local function onIncomingReply(payload, sender, channel)
    if type(payload) ~= "string" or payload == "" then
        return
    end
    local replyMsgId, targetMsgId, targetSender, targetSnippet = payload:match("^([^|]+)|([^|]*)|([^|]+)|(.*)$")
    if not replyMsgId or replyMsgId == "" or not targetSender or targetSender == "" then
        return
    end
    local threadId = resolveIncomingThreadId(channel, sender)
    if not threadId then
        return
    end
    -- Authenticate that the reply's fingerprint author matches the authenticated addon-message sender
    local authorSlug = replyMsgId:match("^([^:]+):")
    if not authorSlug or authorSlug == "" then
        return
    end
    if sender.isBNet then
        local expectedSlug = normalizeSenderSlug(sender.bnetKey, true)
        if authorSlug ~= expectedSlug and authorSlug ~= "bnet" then
            return
        end
    else
        local expectedSlug = normalizeSenderSlug(sender.key, false)
        if authorSlug ~= expectedSlug then
            return
        end
    end
    storeReplyRef(threadId, replyMsgId, {
        targetMsgId = targetMsgId or "",
        targetSender = sanitizeWireField(targetSender, Interactions.MAX_REPLY_SENDER_LEN),
        targetSnippet = sanitizeWireField(targetSnippet or "", Interactions.MAX_REPLY_SNIPPET_LEN),
    })
    notifyListeners(threadId)
end

if Comm and Comm.RegisterHandler then
    Comm.RegisterHandler("RXN", onIncomingReaction)
    Comm.RegisterHandler("RPL", onIncomingReply)
end

---Resets session reaction and reply state (intended for unit tests).
function Interactions.ResetState()
    reactionsByThread = {}
    repliesByThread = {}
    trackedOrder = {}
    trackedSet = {}
end
