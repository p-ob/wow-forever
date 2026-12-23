---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store
local Comm = ns.Comm
local Safe = POBCore.Safe

---@class SquawkerDing
local Ding = {}
ns.Ding = Ding

local MSG_TYPE_DING = "DING"
local MAX_SEEN_DINGS = 200
local MAX_ZONE_LEN = 64
local ECHO_DEDUPE_WINDOW_SECS = 15

---@type integer?
local lastAnnouncedLevel = nil
---@type table<string, boolean>
local seenDingSet = {}
---@type string[]
local seenDingOrder = {}

---@param dedupeKey string
---@return boolean isNew
local function markDingSeen(dedupeKey)
    if seenDingSet[dedupeKey] then
        return false
    end
    seenDingSet[dedupeKey] = true
    table.insert(seenDingOrder, dedupeKey)
    while #seenDingOrder > MAX_SEEN_DINGS do
        local old = table.remove(seenDingOrder, 1)
        if old then
            seenDingSet[old] = nil
        end
    end
    return true
end

---@return string?
local function getCurrentZone()
    local z = (GetRealZoneText and Util.SafeString(GetRealZoneText()))
        or (GetZoneText and Util.SafeString(GetZoneText()))
        or nil
    if not z then
        return nil
    end
    z = Util.Trim(z)
    if z == "" then
        return nil
    end
    if #z > MAX_ZONE_LEN then
        z = z:sub(1, MAX_ZONE_LEN)
    end
    return z
end

---@return string?
local function getSelfClassToken()
    if UnitClass then
        local ok, _, token = Safe.TryCall(UnitClass, "player")
        if ok then
            return Util.SafeString(token)
        end
    end
    return nil
end

---@param senderKey string
---@param level integer
---@param timestamp? integer
---@return string
function Ding.BuildDingId(senderKey, level, timestamp)
    local norm = (type(senderKey) == "string" and senderKey ~= "") and senderKey:lower():gsub("[^%w%-]", "") or "player"
    local ts = (type(timestamp) == "number" and timestamp > 0) and timestamp or (time and time() or 0)
    local bucket = math.floor(ts / 60)
    return "ding:" .. norm .. ":" .. tostring(level) .. ":" .. tostring(bucket)
end

---@param displayName string
---@param classToken? string
---@param level integer
---@param zone? string
---@return string
function Ding.FormatMilestoneText(displayName, classToken, level, zone)
    local coloredName = (Util.ColorizeName and Util.ColorizeName(displayName, classToken)) or displayName
    local base = string.format("%s reached Level |cffffd100%d|r", coloredName, level)
    if type(zone) == "string" and zone ~= "" then
        return base .. " in |cffd8ccb4" .. zone .. "|r!"
    end
    return base .. "!"
end

---@param level integer
---@param zone? string
---@return string
function Ding.BuildNormalChatText(level, zone)
    if type(zone) == "string" and zone ~= "" then
        return string.format("Ding! Level %d in %s!", level, zone)
    end
    return string.format("Ding! Level %d!", level)
end

---@param rawKey any
---@return string?
local function normalizeEchoSender(rawKey)
    if type(rawKey) ~= "string" then
        return nil
    end
    local trimmed = Util.Trim and Util.Trim(rawKey) or rawKey
    if trimmed == "" then
        return nil
    end
    if Util.NormalizePlayer then
        local canonicalKey = Util.NormalizePlayer(trimmed)
        if type(canonicalKey) == "string" and canonicalKey ~= "" then
            return canonicalKey:lower()
        end
    end
    return trimmed:lower()
end

---@param text any
---@return integer? level
function Ding.ParseNormalChatLevel(text)
    if type(text) ~= "string" or text == "" then
        return nil
    end
    local lvl = text:match("^Ding! Level (%d+)!$") or text:match("^Ding! Level (%d+) in .+!$")
    if not lvl then
        return nil
    end
    local n = tonumber(lvl)
    if not n or n < 2 or n > 200 then
        return nil
    end
    return math.floor(n)
end

---@param entry table
---@return integer? level
local function extractCardLevel(entry)
    if type(entry.level) == "number" then
        local n = math.floor(entry.level)
        if n >= 2 and n <= 200 then
            return n
        end
    end
    if type(entry.dingId) == "string" then
        local lvl = entry.dingId:match("^ding:[^:]+:(%d+):")
        if lvl then
            local n = tonumber(lvl)
            if n and n >= 2 and n <= 200 then
                return math.floor(n)
            end
        end
    end
    return nil
end

---@param entries table[]?
---@param predicate? fun(entry: table): boolean
---@return table<string, integer[]>? dingIndex
function Ding.BuildEchoIndex(entries, predicate)
    if type(entries) ~= "table" or #entries == 0 then
        return nil
    end
    ---@type table<string, integer[]>?
    local index = nil
    for i = 1, #entries do
        local entry = entries[i]
        if type(entry) == "table" and (not predicate or predicate(entry)) then
            local sender = normalizeEchoSender(entry.senderKey or entry.playerKey or entry.senderName)
            local level = extractCardLevel(entry)
            local ts = tonumber(entry.t or entry.timestamp)
            if sender and level and ts then
                index = index or {}
                local key = sender .. ":" .. tostring(level)
                local list = index[key]
                if not list then
                    list = {}
                    index[key] = list
                end
                table.insert(list, ts)
            end
        end
    end
    return index
end

---@param dingIndex table<string, integer[]>?
---@param senderKey any
---@param timestamp any
---@param text any
---@return boolean
function Ding.IsDuplicateNormalChat(dingIndex, senderKey, timestamp, text)
    if not dingIndex then
        return false
    end
    local level = Ding.ParseNormalChatLevel(text)
    if not level then
        return false
    end
    local sender = normalizeEchoSender(senderKey)
    local ts = tonumber(timestamp)
    if not sender or not ts then
        return false
    end
    local timestamps = dingIndex[sender .. ":" .. tostring(level)]
    if not timestamps then
        return false
    end
    for i = 1, #timestamps do
        if math.abs(ts - timestamps[i]) <= ECHO_DEDUPE_WINDOW_SECS then
            return true
        end
    end
    return false
end

---@param rows table[]?
---@return table[]
function Ding.FilterDuplicateNormalChatRows(rows)
    if type(rows) ~= "table" or #rows == 0 then
        return rows or {}
    end
    local dingIndex = Ding.BuildEchoIndex(rows, function(row)
        return type(row.dingId) == "string" and row.dingId ~= ""
    end)
    if not dingIndex then
        return rows
    end
    local writeIdx = 0
    for i = 1, #rows do
        local row = rows[i]
        local isCard = type(row.dingId) == "string" and row.dingId ~= ""
        if isCard or not Ding.IsDuplicateNormalChat(
            dingIndex,
            row.senderKey or row.playerKey or row.senderName,
            row.timestamp or row.t,
            row.rawText or row.m
        ) then
            writeIdx = writeIdx + 1
            rows[writeIdx] = row
        end
    end
    for i = writeIdx + 1, #rows do
        rows[i] = nil
    end
    return rows
end

---@param threadId? string
---@param isSelf boolean
---@param skipRefresh? boolean
local function notifyUI(threadId, isSelf, skipRefresh)
    if not threadId then
        return
    end
    if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.OnNewMessage then
        ns.UI.ChatWindow.OnNewMessage(threadId, isSelf)
    end
    if threadId == "channel:Guild" and ns.UI and ns.UI.GuildView and ns.UI.GuildView.IsViewingGuildChat and ns.UI.GuildView.IsViewingGuildChat() then
        ns.UI.GuildView.OnGuildChatMessage()
    end
    if not skipRefresh then
        if ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.Refresh then
            ns.UI.MainWindow.Refresh({ fullChat = true })
        elseif ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.Refresh then
            ns.UI.ChatWindow.Refresh()
        end
    end
end

local function refreshMainUI()
    if ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.Refresh then
        ns.UI.MainWindow.Refresh({ fullChat = true })
    elseif ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.Refresh then
        ns.UI.ChatWindow.Refresh()
    end
end

---@param dingId string
---@param level integer
---@param classToken? string
---@param zone? string
---@return string
local function encodeDingPayload(dingId, level, classToken, zone)
    local esc = Comm and Comm.EscapeWire or function(s) return tostring(s or "") end
    return table.concat({
        esc(dingId),
        tostring(level),
        esc(classToken or ""),
        esc(zone or ""),
    }, "|")
end

---@param payload string
---@return string? dingId, integer? level, string? classToken, string? zone
local function decodeDingPayload(payload)
    if type(payload) ~= "string" or payload == "" then
        return nil, nil, nil, nil
    end
    local split = Comm and Comm.SplitPlain
    local unesc = Comm and Comm.UnescapeWire
    if not split or not unesc then
        return nil, nil, nil, nil
    end
    local parts = split(payload, "|")
    if #parts < 2 then
        return nil, nil, nil, nil
    end
    local dingId = unesc(parts[1])
    local level = tonumber(parts[2])
    if type(dingId) ~= "string" or dingId == "" or not level or level < 2 or level > 200 then
        return nil, nil, nil, nil
    end
    level = math.floor(level)
    local classToken = (parts[3] and parts[3] ~= "") and unesc(parts[3]) or nil
    if classToken and not classToken:match("^[A-Z]+$") then
        classToken = nil
    end
    local zone = (parts[4] and parts[4] ~= "") and unesc(parts[4]) or nil
    if zone then
        zone = Util.Trim(zone:gsub("[|\r\n]", ""))
        if zone == "" then
            zone = nil
        elseif #zone > MAX_ZONE_LEN then
            zone = zone:sub(1, MAX_ZONE_LEN)
        end
    end
    return dingId, level, classToken, zone
end

---@param channel string
---@return integer?
local function getCategoryForGroupChannel(channel)
    if channel == "INSTANCE_CHAT" then
        return _G["LE_PARTY_CATEGORY_INSTANCE"] or 2
    end
    if channel == "PARTY" or channel == "RAID" then
        return _G["LE_PARTY_CATEGORY_HOME"] or 1
    end
    return nil
end

---@param text string
---@param channel "GUILD"|"PARTY"|"RAID"|"INSTANCE_CHAT"
local function sendNormalChat(text, channel)
    if C_ChatInfo and Safe.TryBool(C_ChatInfo.InChatMessagingLockdown) then
        return
    end
    if C_ChatInfo and C_ChatInfo.SendChatMessage then
        Safe.TryCall(C_ChatInfo.SendChatMessage, text, channel)
    end
end

---@param newLevel any
---@return boolean announced
function Ding.OnPlayerLevelUp(newLevel)
    local level = Util.SafeNumber(newLevel)
    if not level then
        return false
    end
    level = math.floor(level)
    if level < 2 then
        return false
    end
    if lastAnnouncedLevel == level then
        return false
    end
    lastAnnouncedLevel = level

    local shareMilestones = (Store.GetShareDingMilestones == nil) or Store.GetShareDingMilestones()
    local sendNormal = (Store.GetDingNormalChat ~= nil) and Store.GetDingNormalChat() or false
    if not shareMilestones and not sendNormal then
        return false
    end

    local inGuild = (IsInGuild and IsInGuild()) and true or false
    local groupChan = (Comm and Comm.GetActiveGroupChannel and Comm.GetActiveGroupChannel()) or nil
    if not inGuild and not groupChan then
        return false
    end

    local zone = getCurrentZone()
    local selfFullName, selfGuid = Util.GetSelfIdentity()
    local selfKey, selfShort = Util.NormalizePlayer(selfFullName or "You")
    local classToken = getSelfClassToken()
    local dingId = Ding.BuildDingId(selfKey, level, time and time() or 0)
    local milestoneText = Ding.FormatMilestoneText(selfShort or selfKey or "You", classToken, level, zone)
    local payload = encodeDingPayload(dingId, level, classToken, zone)
    local extra = {
        dingId = dingId,
        level = level,
        zone = zone,
        classToken = classToken,
        senderKey = selfKey,
        senderName = selfShort,
    }

    local didAny = false
    local recordedMilestone = false

    if shareMilestones then
        if inGuild then
            markDingSeen("GUILD:" .. dingId)
            if Store.RecordGuildNotice then
                local ok, threadId = Store.RecordGuildNotice("ding", milestoneText, selfFullName, selfGuid, nil, extra)
                if ok then
                    notifyUI(threadId, true, true)
                    recordedMilestone = true
                    didAny = true
                end
            end
            if Comm and Comm.Send then
                Comm.Send(MSG_TYPE_DING, payload, "GUILD", nil, { defer = true })
            end
        end
        if groupChan then
            markDingSeen(groupChan .. ":" .. dingId)
            local groupCategory = getCategoryForGroupChannel(groupChan)
            if Store.RecordPartySystemMessage then
                local threadId = Store.RecordPartySystemMessage(milestoneText, "Ding", extra, groupCategory)
                if threadId then
                    notifyUI(threadId, true, true)
                    recordedMilestone = true
                    didAny = true
                end
            end
            if Comm and Comm.Send then
                Comm.Send(MSG_TYPE_DING, payload, groupChan, nil, { defer = true })
            end
        end
        if recordedMilestone then
            refreshMainUI()
        end
    end

    if sendNormal then
        local chatText = Ding.BuildNormalChatText(level, zone)
        if inGuild then
            sendNormalChat(chatText, "GUILD")
            didAny = true
        end
        if groupChan then
            sendNormalChat(chatText, groupChan)
            didAny = true
        end
    end

    return didAny
end

---@param payload string
---@param sender SquawkerCommSender
---@param channel string
function Ding.OnCommDing(payload, sender, channel)
    if type(sender) ~= "table" then
        return
    end
    if type(sender.key) == "string" and sender.key ~= "" and Util.IsSelfPlayer and Util.IsSelfPlayer(sender.key) then
        return
    end
    if channel ~= "GUILD" and channel ~= "PARTY" and channel ~= "RAID" and channel ~= "INSTANCE_CHAT" then
        return
    end
    if Store.GetShareDingMilestones and not Store.GetShareDingMilestones() then
        return
    end

    local dingId, level, classToken, zone = decodeDingPayload(payload)
    if not dingId or not level then
        return
    end

    local dedupeKey = channel .. ":" .. dingId
    if not markDingSeen(dedupeKey) then
        return
    end

    local rawSender = sender.key or sender.rawSender or sender.name or "Someone"
    local senderKey, shortName = Util.NormalizePlayer(rawSender)
    if not classToken and Store.GetPlayer then
        local existing = Store.GetPlayer(senderKey)
        classToken = existing and existing.class or nil
    end

    local milestoneText = Ding.FormatMilestoneText(shortName or senderKey, classToken, level, zone)
    local extra = {
        dingId = dingId,
        level = level,
        zone = zone,
        classToken = classToken,
        senderKey = senderKey,
        senderName = shortName,
    }

    if channel == "GUILD" then
        if Store.RecordGuildNotice then
            local ok, threadId = Store.RecordGuildNotice("ding", milestoneText, senderKey, nil, nil, extra)
            if ok then
                notifyUI(threadId, false)
            end
        end
    else
        local groupCategory = getCategoryForGroupChannel(channel)
        if Store.RecordPartySystemMessage then
            local threadId = Store.RecordPartySystemMessage(milestoneText, "Ding", extra, groupCategory)
            if threadId then
                notifyUI(threadId, false)
            end
        end
    end
end

function Ding.Init()
    if Comm and Comm.RegisterHandler then
        Comm.RegisterHandler(MSG_TYPE_DING, Ding.OnCommDing)
    end
end

function Ding.ResetState()
    lastAnnouncedLevel = nil
    seenDingSet = {}
    seenDingOrder = {}
end

Ding.Init()
