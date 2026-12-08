---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Config = ns.Config
local Store = ns.Store

function Store.RecountStoredMessages()
    local db = Store.GetDB()
    if not db then
        return
    end
    local total = 0
    for playerKey, p in pairs(db.players) do
        local hasMsgs = type(p.messages) == "table" and #p.messages > 0
        if hasMsgs then
            total = total + #p.messages
        end
        if Store.MarkPlayerHasMessages then
            Store.MarkPlayerHasMessages(playerKey, hasMsgs)
        end
    end
    db.totalMessages = total
end

---Safely prunes long-inactive, low-activity player records that have no stored messages,
---no whisper history, and no Battle.net link, preventing unbounded `db.players` growth.
---@param maxAgeDays? integer
---@param maxTotalThreshold? integer
---@return integer removedCount
function Store.PruneInactivePlayers(maxAgeDays, maxTotalThreshold)
    local db = Store.GetDB()
    if not db or type(db.players) ~= "table" then
        return 0
    end
    local days = maxAgeDays or Config.INACTIVE_PLAYER_RETENTION_DAYS or 90
    local maxTotal = maxTotalThreshold or Config.INACTIVE_PLAYER_MAX_MSGS or 3
    if days <= 0 then
        return 0
    end
    local cutoff = time() - (days * 86400)
    local whisperId = db.channelToId and db.channelToId["Whisper"] or nil
    local whisperPartners = Store.GetWhisperPartnerKeys and Store.GetWhisperPartnerKeys() or nil

    -- Build a protected set of outgoing whisper recipients (including legacy "[To Name]" entries),
    -- because outgoing whispers are stored on the sender record rather than the recipient's channels.
    ---@type table<string, boolean>
    local protectedRecipients = {}
    ---@type table<string, boolean>
    local protectedRecipientNamesLower = {}
    for _, p in pairs(db.players) do
        if type(p.messages) == "table" then
            for i = 1, #p.messages do
                local m = p.messages[i]
                if type(m.to) == "string" and m.to ~= "" then
                    protectedRecipients[m.to] = true
                    protectedRecipientNamesLower[m.to:lower()] = true
                elseif whisperId ~= nil and m.c == whisperId and type(m.m) == "string" then
                    local legacyTo = m.m:match("^%[To ([^%]]+)%]")
                    if legacyTo and legacyTo ~= "" then
                        protectedRecipientNamesLower[legacyTo:lower()] = true
                    end
                end
            end
        end
    end

    local toRemove = {}
    for playerKey, p in pairs(db.players) do
        local hasStoredMsgs = type(p.messages) == "table" and #p.messages > 0
        local nameLower = (type(p.name) == "string" and p.name ~= "") and p.name:lower() or nil
        local isWhisperPartner = (whisperPartners and whisperPartners[playerKey])
            or protectedRecipients[playerKey]
            or protectedRecipientNamesLower[playerKey:lower()]
            or (nameLower ~= nil and protectedRecipientNamesLower[nameLower])
            or (whisperId ~= nil and type(p.channels) == "table" and (p.channels[whisperId] or 0) > 0)
        local isBNetLinked = (p.bnetKey ~= nil) or (p.bnetAccountID ~= nil)
        local lastSeen = (type(p.lastSeen) == "number") and p.lastSeen or 0
        local total = (type(p.total) == "number") and p.total or 0

        if not hasStoredMsgs
            and not isWhisperPartner
            and not isBNetLinked
            and not Util.IsSelfPlayer(playerKey, p)
            and total <= maxTotal
            and lastSeen > 0
            and lastSeen < cutoff
        then
            table.insert(toRemove, playerKey)
        end
    end

    for i = 1, #toRemove do
        local k = toRemove[i]
        db.players[k] = nil
        if Store.MarkPlayerHasMessages then
            Store.MarkPlayerHasMessages(k, false)
        end
    end
    if #toRemove > 0 and Store.InvalidateAnalyticsTotalsCache then
        Store.InvalidateAnalyticsTotalsCache()
    end
    return #toRemove
end

function Store.PruneOldDailyBuckets()
    local db = Store.GetDB()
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

---@param p SquawkerPlayer
---@param maxPerPlayer integer
function Store.PrunePlayerMessages(p, maxPerPlayer)
    local db = Store.GetDB()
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
    local db = Store.GetDB()
    if not db then
        return
    end
    local maxTotal = db.config.maxTotalMessages
    local excess = (db.totalMessages or 0) - maxTotal
    if excess <= 0 then
        return
    end

    local whisperId = db.channelToId and db.channelToId["Whisper"] or nil
    local msgIndex = Store.GetPlayersWithMessages and Store.GetPlayersWithMessages() or nil
    local useIndex = (msgIndex ~= nil and next(msgIndex) ~= nil)

    -- Fast O(N log N) bulk prune when trimming many messages at once (e.g. lowering cap in Settings)
    if excess > 50 then
        local allEntries = {}
        local function collectPlayer(playerKey, p)
            local msgs = p and p.messages or nil
            if type(msgs) == "table" and #msgs > 0 then
                for i = 1, #msgs do
                    local m = msgs[i]
                    table.insert(allEntries, {
                        key = playerKey,
                        p = p,
                        idx = i,
                        t = m.t or 0,
                        isWhisper = (whisperId ~= nil and m.c == whisperId),
                    })
                end
            end
        end

        if useIndex then
            for playerKey in pairs(msgIndex) do
                collectPlayer(playerKey, db.players[playerKey])
            end
        else
            for playerKey, p in pairs(db.players) do
                collectPlayer(playerKey, p)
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
        local keyByPlayer = {}
        for i = 1, removeCount do
            local entry = allEntries[i]
            local set = toRemoveByPlayer[entry.p]
            if not set then
                set = {}
                toRemoveByPlayer[entry.p] = set
                keyByPlayer[entry.p] = entry.key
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
            if #kept == 0 and Store.MarkPlayerHasMessages and keyByPlayer[p] then
                Store.MarkPlayerHasMessages(keyByPlayer[p], false)
            end
        end

        Store.RecountStoredMessages()
        return
    end

    -- Incremental path (steady state: 1 or a few messages over cap)
    -- Iterates only players indexed as having stored messages instead of all historical db.players.
    while db.totalMessages > maxTotal do
        local oldestKey = nil
        local oldestPlayer = nil
        local oldestIdx = nil
        local oldestTime = nil
        local oldestIsWhisper = true

        local function inspectCandidate(playerKey, p)
            local msgs = p and p.messages or nil
            if not msgs or not msgs[1] then
                if useIndex and Store.MarkPlayerHasMessages then
                    Store.MarkPlayerHasMessages(playerKey, false)
                end
                return
            end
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
                oldestKey = playerKey
                oldestPlayer = p
                oldestIdx = candIdx
                oldestTime = ts
                oldestIsWhisper = candIsWhisper
            end
        end

        if useIndex then
            for playerKey in pairs(msgIndex) do
                inspectCandidate(playerKey, db.players[playerKey])
            end
        else
            for playerKey, p in pairs(db.players) do
                inspectCandidate(playerKey, p)
            end
        end

        if not oldestPlayer or not oldestIdx then
            db.totalMessages = 0
            break
        end

        table.remove(oldestPlayer.messages, oldestIdx)
        if #oldestPlayer.messages == 0 and oldestKey and Store.MarkPlayerHasMessages then
            Store.MarkPlayerHasMessages(oldestKey, false)
        end
        db.totalMessages = math.max(0, db.totalMessages - 1)
    end
end
