---@type string, TavernKeeperNS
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
    for _, p in pairs(db.players) do
        if type(p.messages) == "table" then
            total = total + #p.messages
        end
    end
    db.totalMessages = total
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

---@param p TavernKeeperPlayer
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

        Store.RecountStoredMessages()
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
