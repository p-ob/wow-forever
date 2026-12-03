---@type string, YapperNS
local _, ns = ...

local Util = ns.Util
local Config = ns.Config

---@class YapperStore
local Store = {}
ns.Store = Store

---@type YapperDB?
local db = nil

---@type YapperSession
local session = {
    startedAt = time(),
    total = 0,
    players = {},
}

---@type table<integer, boolean>
local recentLineIDs = {}
---@type integer[]
local recentLineOrder = {}
---@type table<YapperMessage|YapperPartyMessage, integer>
local sessionMessageLineIDs = setmetatable({}, { __mode = "k" })
---@type YapperFeedItem[]
local chronologicalFeed = {}
---@type table<string, string>
local playersByGuid = {}

---@type table<string, boolean>
local whisperPartnerKeys = {}
---@type table<string, boolean>
local backfillPending = {}
---@type table<integer, boolean>
local activeChannelIds = {}

---@param maxFeed integer
local function trimChronologicalFeed(maxFeed)
    local n = #chronologicalFeed
    if n <= maxFeed then
        return
    end
    local startIdx = n - maxFeed + 1
    local trimmed = {}
    local j = 0
    for i = startIdx, n do
        j = j + 1
        trimmed[j] = chronologicalFeed[i]
    end
    chronologicalFeed = trimmed
end

local function rebuildPlayersByGuid()
    playersByGuid = {}
    if not db or type(db.players) ~= "table" then
        return
    end
    for key, p in pairs(db.players) do
        if type(p.guid) == "string" and p.guid ~= "" then
            playersByGuid[p.guid] = key
        end
    end
end

local PRIVATE_CHANNELS = {
    Whisper = true,
    Party = true,
    Instance = true,
    Raid = true,
    Guild = true,
    Officer = true,
}

---@param ownerGuid? string
---@return boolean
local function isOwnedByCurrentChar(ownerGuid)
    local myGuid = Util.GetSelfGUID()
    if not myGuid or not ownerGuid or ownerGuid == "" then
        return true
    end
    return ownerGuid == myGuid
end

---@return YapperWindowConfig
local function createDefaultWindowConfig()
    return {
        point = "CENTER",
        relativePoint = "CENTER",
        x = 0,
        y = 0,
        shown = false,
        collapsed = false,
    }
end

---@return YapperChatWindowConfig
local function createDefaultChatWindowConfig()
    return {
        point = "CENTER",
        relativePoint = "CENTER",
        x = 180,
        y = 0,
        shown = false,
        collapsed = false,
        lastThreadId = nil,
        captureEnter = true,
        fontSize = 13,
        timestampFormat = "wow",
        foldSpam = true,
        whisperSound = true,
        alertSound = (ns.AlertSounds and ns.AlertSounds.DEFAULT) or "tell",
        hideBlizzardChat = false,
        hiddenChannels = {},
        mutedChannels = {},
        collapsedSections = {},
        dismissedDMs = {},
        pinnedDMs = {},
    }
end

---@param target YapperDB
---@param isFresh boolean
local function ensureDefaults(target, isFresh)
    if isFresh then
        target.version = Config.VERSION
    elseif type(target.version) ~= "number" then
        target.version = 1
    end
    target.config = target.config or {}

    if type(target.config.maxMessagesPerPlayer) ~= "number" or target.config.maxMessagesPerPlayer < 1 then
        target.config.maxMessagesPerPlayer = Config.DEFAULT_MAX_PER_PLAYER
    end
    if type(target.config.maxTotalMessages) ~= "number" or target.config.maxTotalMessages < 10 then
        target.config.maxTotalMessages = Config.DEFAULT_MAX_TOTAL_MESSAGES
    end
    if type(target.config.windowOpacity) ~= "number" or target.config.windowOpacity < 0.65 or target.config.windowOpacity > 1.0 then
        target.config.windowOpacity = 1.0
    end
    if type(target.config.window) ~= "table" then
        target.config.window = createDefaultWindowConfig()
    end
    if type(target.config.chatWindow) ~= "table" then
        target.config.chatWindow = createDefaultChatWindowConfig()
    else
        if target.config.chatWindow.captureEnter == nil then
            target.config.chatWindow.captureEnter = true
        end
        if type(target.config.chatWindow.timestampFormat) ~= "string" or target.config.chatWindow.timestampFormat == "" then
            target.config.chatWindow.timestampFormat = "wow"
        end
        if target.config.chatWindow.foldSpam == nil then
            target.config.chatWindow.foldSpam = true
        end
        local defaultAlertSound = (ns.AlertSounds and ns.AlertSounds.DEFAULT) or "tell"
        local validSounds = ns.AlertSounds and ns.AlertSounds.BY_KEY
        if type(target.config.chatWindow.alertSound) ~= "string" or (validSounds and not validSounds[target.config.chatWindow.alertSound]) then
            target.config.chatWindow.alertSound = defaultAlertSound
        end
        target.config.chatWindow.whisperSound = (target.config.chatWindow.alertSound ~= "none")
        if target.config.chatWindow.hideBlizzardChat == nil then
            target.config.chatWindow.hideBlizzardChat = false
        end
        if type(target.config.chatWindow.hiddenChannels) ~= "table" then
            target.config.chatWindow.hiddenChannels = {}
        end
        if type(target.config.chatWindow.mutedChannels) ~= "table" then
            target.config.chatWindow.mutedChannels = {}
        end
        if type(target.config.chatWindow.collapsedSections) ~= "table" then
            target.config.chatWindow.collapsedSections = {}
        end
        if type(target.config.chatWindow.dismissedDMs) ~= "table" then
            target.config.chatWindow.dismissedDMs = {}
        end
        if type(target.config.chatWindow.pinnedDMs) ~= "table" then
            target.config.chatWindow.pinnedDMs = {}
        end
    end
    if type(target.config.minimap) ~= "table" then
        target.config.minimap = { angle = 225, hidden = false }
    else
        if type(target.config.minimap.angle) ~= "number" then
            target.config.minimap.angle = 225
        end
        target.config.minimap.hidden = target.config.minimap.hidden and true or false
    end
    if type(target.config.mutedChannels) ~= "table" then
        target.config.mutedChannels = {}
    end

    target.channels = target.channels or {}
    target.channelToId = target.channelToId or {}
    target.zones = target.zones or {}
    target.zoneToId = target.zoneToId or {}
    target.players = target.players or {}
    target.parties = target.parties or {}
    target.bnetThreads = target.bnetThreads or {}
    target.systemMessages = target.systemMessages or {}
    target.combatMessages = target.combatMessages or {}
    target.sessions = target.sessions or {}
    target.totalMessages = target.totalMessages or 0
end

---@param existing? string
---@param candidate? string
---@return boolean
local function isSamePlayerSurnameVariant(existing, candidate)
    if type(existing) ~= "string" or type(candidate) ~= "string" or existing == "" or candidate == "" then
        return false
    end
    local existingHasSpace = existing:find(" ", 1, true) ~= nil
    local candidateHasSpace = candidate:find(" ", 1, true) ~= nil
    if existingHasSpace and not candidateHasSpace then
        local firstWord = existing:match("^([^%s]+)")
        if firstWord and firstWord:lower() == candidate:lower() then
            return true
        end
    end
    return false
end

---@param existing? string
---@param candidate string
---@return string
local function pickBestDisplayName(existing, candidate)
    if type(existing) ~= "string" or existing == "" then
        return candidate
    end
    if type(candidate) ~= "string" or candidate == "" then
        return existing
    end
    -- Preserve WoW: Forever full "First Last" names over first-name-only UnitName variants,
    -- while still allowing genuine character renames (including "First Last" -> "Newname").
    if isSamePlayerSurnameVariant(existing, candidate) then
        return existing
    end
    return candidate
end

---@param p YapperPlayer
---@param identity? YapperPlayerIdentity
---@return boolean updated
local function applyPlayerIdentity(p, identity)
    if not p or not identity then
        return false
    end
    local updated = false
    if identity.class and p.class ~= identity.class then
        p.class = identity.class
        updated = true
    end
    if identity.localizedClass and p.localizedClass ~= identity.localizedClass then
        p.localizedClass = identity.localizedClass
        updated = true
    end
    if identity.race and p.race ~= identity.race then
        p.race = identity.race
        updated = true
    end
    if identity.localizedRace and p.localizedRace ~= identity.localizedRace then
        p.localizedRace = identity.localizedRace
        updated = true
    end
    if identity.sex and p.sex ~= identity.sex then
        p.sex = identity.sex
        updated = true
    end
    local faction = identity.faction or Util.GetFactionFromRace(p.race)
    if faction and p.faction ~= faction then
        p.faction = faction
        updated = true
    end
    return updated
end

local function recountStoredMessages()
    if not db then
        return
    end
    local total = 0
    for _, p in pairs(db.players) do
        if type(p.messages) == "table" then
            total = total + #p.messages
        end
    end
    db.totalMessages = total
end

local function pruneOldDailyBuckets()
    if not db then
        return
    end
    local keepSet = {}
    local recentDays = Util.GetLastNDaysKeys(Config.DAILY_RETENTION_DAYS)
    for i = 1, #recentDays do
        keepSet[recentDays[i]] = true
    end

    for _, p in pairs(db.players) do
        if type(p.daily) == "table" then
            for dayKey in pairs(p.daily) do
                if not keepSet[dayKey] then
                    p.daily[dayKey] = nil
                end
            end
        end
    end
end

---@param p YapperPlayer
---@param maxPerPlayer integer
function Store.PrunePlayerMessages(p, maxPerPlayer)
    if not db or not p or type(p.messages) ~= "table" or #p.messages <= maxPerPlayer then
        return
    end
    local whisperId = db.channelToId and db.channelToId["Whisper"] or nil
    while #p.messages > maxPerPlayer do
        local evictIdx = nil
        if whisperId then
            for i = 1, #p.messages do
                if p.messages[i].c ~= whisperId then
                    evictIdx = i
                    break
                end
            end
        end
        table.remove(p.messages, evictIdx or 1)
        db.totalMessages = math.max(0, (db.totalMessages or 0) - 1)
    end
end

function Store.PruneGlobalMessageCap()
    if not db then
        return
    end
    local maxTotal = db.config.maxTotalMessages
    local excess = (db.totalMessages or 0) - maxTotal
    if excess <= 0 then
        return
    end

    local whisperId = db.channelToId and db.channelToId["Whisper"] or nil

    -- Fast O(N log N) bulk prune when trimming many messages at once (e.g. lowering cap in Settings)
    if excess > 50 then
        local allEntries = {}
        for _, p in pairs(db.players) do
            local msgs = p.messages
            if type(msgs) == "table" then
                for i = 1, #msgs do
                    local m = msgs[i]
                    table.insert(allEntries, {
                        p = p,
                        idx = i,
                        t = m.t or 0,
                        isWhisper = (whisperId ~= nil and m.c == whisperId),
                    })
                end
            end
        end

        table.sort(allEntries, function(a, b)
            if a.isWhisper ~= b.isWhisper then
                return not a.isWhisper -- evict public chatter before private DMs
            end
            return a.t < b.t
        end)

        local removeCount = math.min(excess, #allEntries)
        local toRemoveByPlayer = {}
        for i = 1, removeCount do
            local entry = allEntries[i]
            local set = toRemoveByPlayer[entry.p]
            if not set then
                set = {}
                toRemoveByPlayer[entry.p] = set
            end
            set[entry.idx] = true
        end

        for p, removeSet in pairs(toRemoveByPlayer) do
            local kept = {}
            local msgs = p.messages
            for i = 1, #msgs do
                if not removeSet[i] then
                    table.insert(kept, msgs[i])
                end
            end
            p.messages = kept
        end

        recountStoredMessages()
        return
    end

    -- Incremental path (steady state: 1 or a few messages over cap)
    while db.totalMessages > maxTotal do
        local oldestPlayer = nil
        local oldestIdx = nil
        local oldestTime = nil
        local oldestIsWhisper = true

        for _, p in pairs(db.players) do
            local msgs = p.messages
            if msgs and msgs[1] then
                -- Prefer this player's oldest non-Whisper; fall back to oldest Whisper
                local candIdx = 1
                local candIsWhisper = (whisperId ~= nil and msgs[1].c == whisperId)
                if candIsWhisper then
                    for i = 2, #msgs do
                        if msgs[i].c ~= whisperId then
                            candIdx = i
                            candIsWhisper = false
                            break
                        end
                    end
                end
                local ts = msgs[candIdx].t or 0
                if not oldestPlayer
                    or (oldestIsWhisper and not candIsWhisper)
                    or (oldestIsWhisper == candIsWhisper and ts < oldestTime)
                then
                    oldestPlayer = p
                    oldestIdx = candIdx
                    oldestTime = ts
                    oldestIsWhisper = candIsWhisper
                end
            end
        end

        if not oldestPlayer or not oldestIdx then
            db.totalMessages = 0
            break
        end

        table.remove(oldestPlayer.messages, oldestIdx)
        db.totalMessages = math.max(0, db.totalMessages - 1)
    end
end

---@param channelName string
---@return integer
local function getOrCreateChannelId(channelName)
    if not db then
        return 0
    end
    local id = db.channelToId[channelName]
    if id then
        return id
    end
    id = #db.channels + 1
    db.channels[id] = channelName
    db.channelToId[channelName] = id
    return id
end

---@param zoneName string
---@return integer
local function getOrCreateZoneId(zoneName)
    if not db then
        return 0
    end
    local id = db.zoneToId[zoneName]
    if id then
        return id
    end
    id = #db.zones + 1
    db.zones[id] = zoneName
    db.zoneToId[zoneName] = id
    return id
end

---@param lineID? integer
---@return boolean
local function isDuplicateLineID(lineID)
    if type(lineID) ~= "number" or lineID == 0 then
        return false
    end
    if recentLineIDs[lineID] then
        return true
    end
    recentLineIDs[lineID] = true
    table.insert(recentLineOrder, lineID)
    if #recentLineOrder > Config.MAX_RECENT_LINE_IDS then
        local evicted = table.remove(recentLineOrder, 1)
        recentLineIDs[evicted] = nil
    end
    return false
end

local function rebuildChronologicalFeed()
    chronologicalFeed = {}
    playersByGuid = {}
    whisperPartnerKeys = {}
    backfillPending = {}
    activeChannelIds = {}
    if not db then
        return
    end
    local whisperId = db.channelToId and db.channelToId["Whisper"] or nil
    for playerKey, p in pairs(db.players) do
        if whisperId and p.channels and p.channels[whisperId] then
            whisperPartnerKeys[playerKey] = true
        end
        if type(p.messages) == "table" then
            for i = 1, #p.messages do
                local m = p.messages[i]
                if m.c then
                    activeChannelIds[m.c] = true
                    if whisperId and m.c == whisperId then
                        whisperPartnerKeys[playerKey] = true
                    end
                end
                table.insert(chronologicalFeed, {
                    t = m.t or 0,
                    c = m.c,
                    z = m.z,
                    sh = m.sh,
                    to = m.to,
                    m = m.m or "",
                    playerKey = playerKey,
                    msg = m,
                })
            end
        end
    end
    table.sort(chronologicalFeed, function(a, b)
        if a.t ~= b.t then
            return a.t < b.t
        end
        return a.playerKey < b.playerKey
    end)
    local maxFeed = Config.MAX_FEED_MESSAGES or 500
    trimChronologicalFeed(maxFeed)
    rebuildPlayersByGuid()
end

---@return table<string, boolean>
function Store.GetWhisperPartnerKeys()
    return whisperPartnerKeys
end

---@param playerKey string
---@param guid? string
function Store.IndexPlayerGuid(playerKey, guid)
    if type(guid) == "string" and guid ~= "" and type(playerKey) == "string" and playerKey ~= "" then
        playersByGuid[guid] = playerKey
    end
end

-- Shared internal accessors used by Store submodules (Settings, Analytics, Chat, Party)

---@return YapperDB?
function Store.GetDB()
    return db
end

---@return YapperSession
function Store.GetSession()
    return session
end

---@return YapperFeedItem[]
function Store.GetChronologicalFeed()
    return chronologicalFeed
end

---@return YapperWindowConfig
function Store.CreateDefaultWindowConfig()
    return createDefaultWindowConfig()
end

---@return YapperChatWindowConfig
function Store.CreateDefaultChatWindowConfig()
    return createDefaultChatWindowConfig()
end

---@param ownerGuid? string
---@return boolean
function Store.IsOwnedByCurrentChar(ownerGuid)
    return isOwnedByCurrentChar(ownerGuid)
end

---@param lineID? integer
---@return boolean
function Store.IsDuplicateLineID(lineID)
    return isDuplicateLineID(lineID)
end

---@param msg YapperMessage|YapperPartyMessage
---@param lineID? integer
function Store.TrackMessageLineID(msg, lineID)
    if msg and type(lineID) == "number" and lineID > 0 then
        sessionMessageLineIDs[msg] = lineID
    end
end

---@param existing? string
---@param candidate string
---@return string
function Store.PickBestDisplayName(existing, candidate)
    return pickBestDisplayName(existing, candidate)
end

---@param p YapperPlayer
---@param identity? YapperPlayerIdentity
---@return boolean updated
function Store.ApplyPlayerIdentity(p, identity)
    return applyPlayerIdentity(p, identity)
end

---@param map? table<string, any>
local function normalizeChannelKeyMap(map)
    if type(map) ~= "table" then
        return
    end
    local toRewrite = {}
    for name, val in pairs(map) do
        if type(name) == "string" then
            local norm = Util.NormalizeChannelName(name, name)
            if norm ~= name then
                toRewrite[name] = { norm = norm, val = val }
            end
        end
    end
    for oldName, entry in pairs(toRewrite) do
        map[oldName] = nil
        if entry.val then
            map[entry.norm] = entry.val
        end
    end
end

local function normalizeStoredChannels()
    if not db or type(db.channels) ~= "table" then
        return
    end

    normalizeChannelKeyMap(db.config and db.config.mutedChannels)
    if db.config and db.config.chatWindow then
        normalizeChannelKeyMap(db.config.chatWindow.mutedChannels)
        normalizeChannelKeyMap(db.config.chatWindow.hiddenChannels)
        local lastTid = db.config.chatWindow.lastThreadId
        if type(lastTid) == "string" and lastTid:sub(1, 8) == "channel:" then
            local chName = lastTid:sub(9)
            local norm = Util.NormalizeChannelName(chName, chName)
            if norm ~= chName then
                db.config.chatWindow.lastThreadId = "channel:" .. norm
            end
        end
    end

    local needsRemap = false
    for cid, name in ipairs(db.channels) do
        if type(name) == "string" then
            local norm = Util.NormalizeChannelName(name, name)
            if norm ~= name or db.channelToId[norm] ~= cid then
                needsRemap = true
                break
            end
        end
    end
    if not needsRemap then
        return
    end

    ---@type string[]
    local newChannels = {}
    ---@type table<string, integer>
    local newChannelToId = {}
    ---@type table<integer, integer>
    local idRemap = {}
    ---@type table<integer, string>
    local oldIdShard = {}

    for oldId, oldName in ipairs(db.channels) do
        local norm, _, shard
        if type(oldName) == "string" and oldName ~= "" then
            norm, _, shard = Util.ParseChannelInfo(oldName, oldName)
        else
            norm = "Channel"
        end
        local newId = newChannelToId[norm]
        if not newId then
            newId = #newChannels + 1
            newChannels[newId] = norm
            newChannelToId[norm] = newId
        end
        idRemap[oldId] = newId
        if shard then
            oldIdShard[oldId] = shard
        end
    end

    db.channels = newChannels
    db.channelToId = newChannelToId

    for _, p in pairs(db.players) do
        if type(p.channels) == "table" then
            local merged = {}
            for oldId, count in pairs(p.channels) do
                local mapped = idRemap[oldId] or oldId
                merged[mapped] = (merged[mapped] or 0) + (count or 0)
            end
            p.channels = merged
        end
        if type(p.daily) == "table" then
            for _, bucket in pairs(p.daily) do
                if type(bucket.channels) == "table" then
                    local merged = {}
                    for oldId, count in pairs(bucket.channels) do
                        local mapped = idRemap[oldId] or oldId
                        merged[mapped] = (merged[mapped] or 0) + (count or 0)
                    end
                    bucket.channels = merged
                end
            end
        end
        if type(p.messages) == "table" then
            for i = 1, #p.messages do
                local m = p.messages[i]
                if m.c then
                    if not m.sh and oldIdShard[m.c] then
                        m.sh = oldIdShard[m.c]
                    end
                    if idRemap[m.c] then
                        m.c = idRemap[m.c]
                    end
                end
            end
        end
    end
end

function Store.Init()
    local isFresh = (YapperDB == nil) or (next(YapperDB) == nil)
    ---@diagnostic disable-next-line: missing-fields
    YapperDB = YapperDB or {}
    db = YapperDB
    ensureDefaults(db, isFresh)
    db.version = Config.VERSION
    normalizeStoredChannels()
    pruneOldDailyBuckets()
    recountStoredMessages()
    if db.totalMessages > db.config.maxTotalMessages then
        Store.PruneGlobalMessageCap()
    end
    rebuildChronologicalFeed()
    Store.CleanupPartyMembers()
end

local MAX_RECORDED_SESSIONS = 50

---@param ts? integer
---@return integer?
function Store.RecordSessionStart(ts)
    if not db then
        return nil
    end
    db.sessions = db.sessions or {}
    local now = (type(ts) == "number" and ts > 0) and ts or time()
    local last = db.sessions[#db.sessions]
    if last and (now - last) < 60 then
        return last
    end
    table.insert(db.sessions, now)
    while #db.sessions > MAX_RECORDED_SESSIONS do
        table.remove(db.sessions, 1)
    end
    return now
end

---@return integer[]
function Store.GetSessionStarts()
    if not db or type(db.sessions) ~= "table" then
        return {}
    end
    return db.sessions
end

---@param prevTime? integer
---@param curTime? integer
---@return integer? breakTimestamp
function Store.FindSessionBreak(prevTime, curTime)
    if type(prevTime) ~= "number" or type(curTime) ~= "number" or prevTime <= 0 or curTime <= prevTime then
        return nil
    end
    if db and type(db.sessions) == "table" then
        for i = #db.sessions, 1, -1 do
            local s = db.sessions[i]
            if type(s) == "number" and s > prevTime and s <= curTime then
                return s
            end
        end
    end
    return nil
end

---@param channelId? integer
---@return string
function Store.GetChannelName(channelId)
    if not db or not channelId then
        return "Unknown"
    end
    return db.channels[channelId] or "Unknown"
end

---@param channelName string
---@return integer?
function Store.GetChannelId(channelName)
    if not db or type(channelName) ~= "string" then
        return nil
    end
    return db.channelToId[channelName]
end

---@param zoneId? integer
---@return string?
function Store.GetZoneName(zoneId)
    if not db or not zoneId then
        return nil
    end
    local name = db.zones[zoneId]
    if type(name) ~= "string" or name == "" then
        return nil
    end
    return name
end

---@param playerKey string
---@return integer? lineID, YapperMessage? message
function Store.GetSessionLineInfo(playerKey)
    local sp = session.players[playerKey]
    if not sp then
        return nil, nil
    end
    return sp.lastLineID, sp.lastMessage
end

---@param msg? YapperMessage|YapperPartyMessage
---@return integer? lineID
function Store.GetMessageLineID(msg)
    if not msg then
        return nil
    end
    return sessionMessageLineIDs[msg]
end

---@param playerKey? string
---@return YapperPlayer?
function Store.GetPlayer(playerKey)
    if not db or not playerKey then
        return nil
    end
    return db.players[playerKey]
end

---@param guid? string
---@return string? playerKey, YapperPlayer? player
function Store.FindPlayerByGUID(guid)
    if not db or type(guid) ~= "string" or guid == "" then
        return nil, nil
    end
    local cachedKey = playersByGuid[guid]
    if cachedKey then
        local cachedPlayer = db.players[cachedKey]
        if cachedPlayer and cachedPlayer.guid == guid then
            return cachedKey, cachedPlayer
        end
        playersByGuid[guid] = nil
    end
    return nil, nil
end

---@return string[]
function Store.GetKnownChannelNames()
    if not db or type(db.channels) ~= "table" then
        return {}
    end
    local out = {}
    for cid, name in pairs(db.channels) do
        if activeChannelIds[cid] and type(name) == "string" and name ~= "" then
            table.insert(out, name)
        end
    end
    return out
end

---@param guid? string
---@param bnetKey string
---@param battleTag? string
---@param accountName? string
---@return boolean linked
function Store.LinkPlayerToBNet(guid, bnetKey, battleTag, accountName)
    if not db or type(guid) ~= "string" or guid == "" or type(bnetKey) ~= "string" or bnetKey == "" then
        return false
    end
    local _, p = Store.FindPlayerByGUID(guid)
    if not p then
        return false
    end
    local changed = false
    if p.bnetKey ~= bnetKey then
        p.bnetKey = bnetKey
        changed = true
    end
    if type(battleTag) == "string" and battleTag ~= "" and p.bnetBattleTag ~= battleTag then
        p.bnetBattleTag = battleTag
        changed = true
    end
    if type(accountName) == "string" and accountName ~= "" and not accountName:find("|K", 1, true) and p.bnetAccountName ~= accountName then
        p.bnetAccountName = accountName
        changed = true
    end
    return changed
end

---@param name? string
---@return string? playerKey, YapperPlayer? player
function Store.FindPlayerByName(name)
    if not db or type(name) ~= "string" or name == "" then
        return nil, nil
    end
    local needle = name:lower()
    local direct = db.players[name]
    if direct then
        return name, direct
    end
    for key, p in pairs(db.players) do
        if key:lower() == needle then
            return key, p
        end
        if type(p.name) == "string" and p.name:lower() == needle then
            return key, p
        end
        local keyShort = key:match("^([^%-]+)")
        if keyShort and keyShort:lower() == needle then
            return key, p
        end
    end
    return nil, nil
end

---@param playerKey string
---@return boolean updated
function Store.BackfillPlayerFromGUID(playerKey)
    local p = Store.GetPlayer(playerKey)
    if not p or not p.guid then
        return false
    end
    return applyPlayerIdentity(p, Util.GetPlayerInfoFromGUID(p.guid))
end

---@param playerKey string
---@param displayName? string
---@return YapperPlayer?
function Store.EnsurePlayer(playerKey, displayName)
    local db = Store.GetDB()
    if not db or type(playerKey) ~= "string" or playerKey == "" then
        return nil
    end
    local existing = db.players[playerKey]
    if existing then
        if type(displayName) == "string" and displayName ~= "" then
            existing.name = pickBestDisplayName(existing.name, displayName)
        end
        return existing
    end
    local _, fallbackName = Util.NormalizePlayer(playerKey)
    local now = time()
    ---@type YapperPlayer
    local p = {
        name = (type(displayName) == "string" and displayName ~= "") and displayName or fallbackName,
        total = 0,
        chars = 0,
        words = 0,
        firstSeen = now,
        lastSeen = now,
        channels = {},
        zones = {},
        daily = {},
        messages = {},
    }
    db.players[playerKey] = p
    return p
end

---@param playerKey string
---@param info YapperWhoUpdate
---@return boolean updated
function Store.UpdatePlayerWhoInfo(playerKey, info)
    local p = Store.EnsurePlayer(playerKey)
    if not p or type(info) ~= "table" then
        return false
    end

    if type(info.level) == "number" and info.level > 0 then
        p.level = info.level
    end
    if type(info.guild) == "string" then
        p.guild = (info.guild ~= "") and info.guild or nil
    end
    if type(info.area) == "string" and info.area ~= "" then
        p.lastArea = info.area
    end
    if type(info.class) == "string" and info.class ~= "" and not p.class then
        p.class = info.class
    end
    if type(info.localizedClass) == "string" and info.localizedClass ~= "" and not p.localizedClass then
        p.localizedClass = info.localizedClass
    end
    if type(info.localizedRace) == "string" and info.localizedRace ~= "" and not p.localizedRace then
        p.localizedRace = info.localizedRace
    end
    if type(info.sex) == "number" and (info.sex == 2 or info.sex == 3) and not p.sex then
        p.sex = info.sex
    end

    p.lastWhoAt = time()
    return true
end

---@param oldKey string
---@param newKey string
---@param newDisplayName? string
---@param recordPreviousName? boolean
---@return boolean renamed
function Store.RenamePlayerKey(oldKey, newKey, newDisplayName, recordPreviousName)
    if not db or type(oldKey) ~= "string" or type(newKey) ~= "string" or oldKey == "" or newKey == "" or oldKey == newKey then
        return false
    end
    local p = db.players[oldKey]
    if not p then
        return false
    end
    local existingAtNew = db.players[newKey]
    if existingAtNew and existingAtNew ~= p then
        -- Never clobber a different character's GUID at newKey
        if existingAtNew.guid and p.guid and existingAtNew.guid ~= p.guid then
            return false
        end
    end

    local oldDisplay = p.name
    if recordPreviousName and type(oldDisplay) == "string" and oldDisplay ~= "" and type(newDisplayName) == "string" and newDisplayName ~= "" and oldDisplay:lower() ~= newDisplayName:lower() then
        p.previousNames = p.previousNames or {}
        local already = false
        for i = 1, #p.previousNames do
            if p.previousNames[i]:lower() == oldDisplay:lower() then
                already = true
                break
            end
        end
        if not already then
            table.insert(p.previousNames, oldDisplay)
            while #p.previousNames > 5 do
                table.remove(p.previousNames, 1)
            end
        end
    end
    if type(newDisplayName) == "string" and newDisplayName ~= "" then
        p.name = newDisplayName
    end

    db.players[newKey] = p
    db.players[oldKey] = nil
    if p.guid then
        playersByGuid[p.guid] = newKey
    end
    if whisperPartnerKeys[oldKey] then
        whisperPartnerKeys[oldKey] = nil
        whisperPartnerKeys[newKey] = true
    end

    -- Move session bucket if present
    if session.players[oldKey] then
        local spOld = session.players[oldKey]
        local spNew = session.players[newKey]
        if not spNew then
            session.players[newKey] = spOld
        else
            spNew.total = (spNew.total or 0) + (spOld.total or 0)
            spNew.chars = (spNew.chars or 0) + (spOld.chars or 0)
            spNew.words = (spNew.words or 0) + (spOld.words or 0)
        end
        session.players[oldKey] = nil
    end

    -- Re-point chronological feed entries and outgoing whisper recipients
    for i = 1, #chronologicalFeed do
        local item = chronologicalFeed[i]
        if item.playerKey == oldKey then
            item.playerKey = newKey
        end
        if item.to == oldKey then
            item.to = newKey
        end
    end
    for _, other in pairs(db.players) do
        if type(other.messages) == "table" then
            for i = 1, #other.messages do
                local m = other.messages[i]
                if m.to == oldKey then
                    m.to = newKey
                end
            end
        end
    end

    -- Migrate chat window DM state (dismissed DMs, active thread, unread badge)
    local cw = db.config and db.config.chatWindow or nil
    if cw then
        if type(cw.dismissedDMs) == "table" then
            for charGuid, map in pairs(cw.dismissedDMs) do
                if type(map) == "table" and map[oldKey] ~= nil then
                    map[newKey] = map[newKey] or map[oldKey]
                    map[oldKey] = nil
                elseif charGuid == oldKey then
                    cw.dismissedDMs[newKey] = cw.dismissedDMs[newKey] or map
                    cw.dismissedDMs[oldKey] = nil
                end
            end
        end
        if cw.lastThreadId == ("dm:" .. oldKey) then
            cw.lastThreadId = "dm:" .. newKey
        end
        -- Pinned DMs are keyed "ownerGuid|partnerkey" (lowercased partner key)
        if type(cw.pinnedDMs) == "table" then
            local oldSuffix = "|" .. oldKey:lower()
            local newSuffix = "|" .. newKey:lower()
            ---@type table<string, integer>
            local moved = {}
            for k, order in pairs(cw.pinnedDMs) do
                if type(k) == "string" and #k > #oldSuffix and k:sub(-#oldSuffix) == oldSuffix then
                    moved[k] = order
                end
            end
            for k, order in pairs(moved) do
                cw.pinnedDMs[k] = nil
                local nk = k:sub(1, #k - #oldSuffix) .. newSuffix
                cw.pinnedDMs[nk] = cw.pinnedDMs[nk] or order
            end
        end
    end
    if Store.RenameUnreadThread then
        Store.RenameUnreadThread("dm:" .. oldKey, "dm:" .. newKey)
    end

    -- Update party member keys so clicks still resolve to the renamed player's profile/DM
    if type(db.parties) == "table" then
        for _, party in pairs(db.parties) do
            if type(party.members) == "table" and party.members[oldKey] then
                local m = party.members[oldKey]
                m.key = newKey
                if party.active and type(newDisplayName) == "string" and newDisplayName ~= "" then
                    m.name = newDisplayName
                end
                party.members[newKey] = m
                party.members[oldKey] = nil
            end
            if type(party.messages) == "table" then
                for i = 1, #party.messages do
                    if party.messages[i].senderKey == oldKey then
                        party.messages[i].senderKey = newKey
                    end
                end
            end
            if type(party.loot) == "table" then
                for i = 1, #party.loot do
                    local loot = party.loot[i]
                    if loot.winnerKey == oldKey then
                        loot.winnerKey = newKey
                    end
                    if type(loot.rolls) == "table" then
                        for r = 1, #loot.rolls do
                            if loot.rolls[r].playerKey == oldKey then
                                loot.rolls[r].playerKey = newKey
                            end
                        end
                    end
                end
            end
        end
    end

    if type(db.systemMessages) == "table" then
        for i = 1, #db.systemMessages do
            if db.systemMessages[i].senderKey == oldKey then
                db.systemMessages[i].senderKey = newKey
            end
        end
    end

    return true
end

---@param text string
---@param playerName string
---@param channelBaseName? string
---@param channelName? string
---@param guid? string
---@param lineID? integer
---@param recipientKey? string
---@param groupChatType? string Group-thread subtype override (e.g. "RaidWarning"); defaults to the normalized channel
---@param langName? string Optional non-default spoken language name (for Say/Yell)
---@param langUnknown? boolean True when the player does not understand `langName`
---@return boolean recorded, string? threadId, string? channelName, boolean? isSelf
function Store.RecordMessage(text, playerName, channelBaseName, channelName, guid, lineID, recipientKey, groupChatType, langName, langUnknown)
    if not db then
        return false
    end
    if type(text) ~= "string" or type(playerName) ~= "string" or playerName == "" then
        return false
    end
    if isDuplicateLineID(lineID) then
        return false
    end

    local now = time()
    local dayKey = Util.GetDayKey(now)
    local normChannel, zoneName, shardName = Util.ParseChannelInfo(channelBaseName, channelName)
    if Util.IsHiddenAddonChannel(normChannel) then
        return false
    end
    local channelId = getOrCreateChannelId(normChannel)
    local zoneId = zoneName and getOrCreateZoneId(zoneName) or nil
    local playerKey, displayName = Util.NormalizePlayer(playerName)
    local charLen = #text
    local wordLen = Util.CountWords(text)

    local validGuid = (type(guid) == "string" and guid ~= "") and guid or nil

    -- Persistent aggregate + rolling recent messages (GUID-authoritative across renames & recycled names)
    ---@type YapperPlayer?
    local p = db.players[playerKey]
    if p and validGuid and p.guid and p.guid ~= validGuid then
        -- Another character previously used this name (renamed away and a new character claimed it)
        local suffix = p.guid:match("([^%-]+)$") or p.guid
        local archivedKey = playerKey .. "#" .. suffix:sub(-6)
        Store.RenamePlayerKey(playerKey, archivedKey, p.name, false)
        p = nil
    end

    if not p and validGuid then
        local existingKey, existingPlayer = Store.FindPlayerByGUID(validGuid)
        if existingKey and existingPlayer then
            if existingKey:lower() ~= playerKey:lower() and not isSamePlayerSurnameVariant(existingPlayer.name, displayName) then
                if Store.RenamePlayerKey(existingKey, playerKey, displayName, true) then
                    p = db.players[playerKey]
                else
                    playerKey = existingKey
                    p = existingPlayer
                end
            else
                playerKey = existingKey
                p = existingPlayer
            end
        end
    end

    local needsIdentity = (not p) or (not p.class) or (not p.race) or (not p.sex)
    local identity = (needsIdentity and validGuid) and Util.GetPlayerInfoFromGUID(validGuid) or nil

    if not p then
        p = {
            name = displayName,
            guid = validGuid,
            total = 0,
            chars = 0,
            words = 0,
            firstSeen = now,
            lastSeen = now,
            channels = {},
            zones = {},
            daily = {},
            messages = {},
        }
        applyPlayerIdentity(p, identity)
        db.players[playerKey] = p
    else
        p.name = pickBestDisplayName(p.name, displayName)
        if validGuid then
            p.guid = validGuid
        end
        if identity then
            applyPlayerIdentity(p, identity)
        end
        p.lastSeen = now
    end

    if validGuid then
        playersByGuid[validGuid] = playerKey
    end

    -- Retry GUID lookup briefly if client hasn't cached this player's race/class yet
    if validGuid and not p.race and not backfillPending[playerKey] and C_Timer and C_Timer.After then
        backfillPending[playerKey] = true
        C_Timer.After(1.5, function()
            backfillPending[playerKey] = nil
            if Store.BackfillPlayerFromGUID(playerKey) and ns.UI and ns.UI.Refresh then
                ns.UI.Refresh()
            end
        end)
    end

    p.total = (p.total or 0) + 1
    p.chars = (p.chars or 0) + charLen
    p.words = (p.words or 0) + wordLen
    p.channels[channelId] = (p.channels[channelId] or 0) + 1

    if zoneId then
        p.zones = p.zones or {}
        p.zones[zoneId] = (p.zones[zoneId] or 0) + 1
    end

    local dayBucket = p.daily[dayKey]
    if not dayBucket then
        dayBucket = { total = 0, words = 0, channels = {}, zones = {} }
        p.daily[dayKey] = dayBucket
    end
    dayBucket.total = dayBucket.total + 1
    dayBucket.words = (dayBucket.words or 0) + wordLen
    dayBucket.channels[channelId] = (dayBucket.channels[channelId] or 0) + 1
    if zoneId then
        dayBucket.zones = dayBucket.zones or {}
        dayBucket.zones[zoneId] = (dayBucket.zones[zoneId] or 0) + 1
    end

    local cleanLang = (type(langName) == "string" and langName ~= "") and langName or nil
    local msgRecord = {
        t = now,
        c = channelId,
        z = zoneId,
        sh = shardName,
        to = recipientKey,
        owner = PRIVATE_CHANNELS[normChannel] and Util.GetSelfGUID() or nil,
        lang = cleanLang,
        langUnknown = (cleanLang and langUnknown) and true or nil,
        m = text,
    }
    table.insert(p.messages, msgRecord)
    if type(lineID) == "number" and lineID > 0 then
        sessionMessageLineIDs[msgRecord] = lineID
    end

    table.insert(chronologicalFeed, {
        t = now,
        c = channelId,
        z = zoneId,
        sh = shardName,
        to = recipientKey,
        m = text,
        playerKey = playerKey,
        msg = msgRecord,
    })
    activeChannelIds[channelId] = true
    if normChannel == "Whisper" then
        whisperPartnerKeys[playerKey] = true
        if recipientKey then
            whisperPartnerKeys[recipientKey] = true
        end
    end
    local maxFeed = Config.MAX_FEED_MESSAGES or 500
    if #chronologicalFeed > (maxFeed + 256) then
        trimChronologicalFeed(maxFeed)
    end
    db.totalMessages = (db.totalMessages or 0) + 1

    Store.PrunePlayerMessages(p, db.config.maxMessagesPerPlayer)
    local maxTotal = db.config.maxTotalMessages or Config.DEFAULT_MAX_TOTAL_MESSAGES
    local pruneHysteresis = math.min(500, math.max(50, math.floor(maxTotal * 0.05)))
    if db.totalMessages > (maxTotal + pruneHysteresis) then
        Store.PruneGlobalMessageCap()
    end

    -- Session-only in-memory record
    session.total = session.total + 1
    local sp = session.players[playerKey]
    if not sp then
        sp = { total = 0, chars = 0, words = 0, channels = {}, zones = {} }
        session.players[playerKey] = sp
    end
    sp.total = sp.total + 1
    sp.chars = sp.chars + charLen
    sp.words = sp.words + wordLen
    sp.channels[channelId] = (sp.channels[channelId] or 0) + 1
    if zoneId then
        sp.zones[zoneId] = (sp.zones[zoneId] or 0) + 1
    end
    if type(lineID) == "number" and lineID > 0 then
        sp.lastLineID = lineID
        sp.lastMessage = msgRecord
    end

    local threadId = "channel:" .. normChannel
    if normChannel == "Party" or normChannel == "Instance" or normChannel == "Raid" then
        local partyThreadId = Store.RecordPartyMessage(playerKey, p.name, p.class, text, groupChatType or normChannel, lineID)
        if partyThreadId then
            threadId = partyThreadId
        end
    elseif normChannel == "Whisper" then
        local dmPartner = recipientKey or playerKey
        Store.UndismissDM(dmPartner)
        threadId = "dm:" .. dmPartner
    end

    local isSelfMsg = Util.IsSelfPlayer(playerKey, p)
    if not isSelfMsg and ns.Actions and ns.Actions.ClearPlayerRecentlyOffline then
        ns.Actions.ClearPlayerRecentlyOffline(playerKey)
    end
    return true, threadId, normChannel, isSelfMsg
end

function Store.ResetSession()
    session = {
        startedAt = time(),
        total = 0,
        players = {},
    }
end

function Store.ResetAll()
    local windowCfg = db and db.config and db.config.window or createDefaultWindowConfig()
    local chatWindowCfg = db and db.config and db.config.chatWindow or createDefaultChatWindowConfig()
    local minimapCfg = db and db.config and db.config.minimap
    ---@diagnostic disable-next-line: missing-fields
    YapperDB = {}
    db = YapperDB
    ensureDefaults(db, true)
    db.config.window = windowCfg
    db.config.chatWindow = chatWindowCfg
    if minimapCfg then
        db.config.minimap = minimapCfg
    end
    chronologicalFeed = {}
    playersByGuid = {}
    whisperPartnerKeys = {}
    backfillPending = {}
    activeChannelIds = {}
    if Store.ClearAllUnread then
        Store.ClearAllUnread()
    end
    Store.ResetSession()
end
