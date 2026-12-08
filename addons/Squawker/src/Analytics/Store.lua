---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store

---@param channelsMap? table<integer, integer>
---@param mutedIds? table<integer, boolean>
---@return integer
local function sumUnmutedChannels(channelsMap, mutedIds)
    if not channelsMap then
        return 0
    end
    local sum = 0
    for cid, cnt in pairs(channelsMap) do
        if not (mutedIds and mutedIds[cid]) then
            sum = sum + cnt
        end
    end
    return sum
end

---@type boolean
local totalsCacheDirty = true
---@type SquawkerDB?
local totalsCacheDb = nil
---@type SquawkerSession?
local totalsCacheSession = nil
---@type integer
local cachedSessionTotal = 0
---@type integer
local cachedAllTotal = 0

function Store.InvalidateAnalyticsTotalsCache()
    totalsCacheDirty = true
end

---@return integer sessionTotal, integer allTotal
function Store.GetMessageTotals()
    local db = Store.GetDB()
    local session = Store.GetSession()
    if not totalsCacheDirty and totalsCacheDb == db and totalsCacheSession == session then
        return cachedSessionTotal, cachedAllTotal
    end

    local mutedIds = Store.GetMutedChannelIds and Store.GetMutedChannelIds() or nil
    local sessionTotal = 0
    local allTotal = 0

    if session and session.players then
        for playerKey, sp in pairs(session.players) do
            local dp = db and db.players and db.players[playerKey] or nil
            if not Util.IsSelfPlayer(playerKey, dp) then
                if mutedIds then
                    sessionTotal = sessionTotal + sumUnmutedChannels(sp.channels, mutedIds)
                else
                    sessionTotal = sessionTotal + (sp.total or 0)
                end
            end
        end
    end

    if db and db.players then
        for playerKey, p in pairs(db.players) do
            if not Util.IsSelfPlayer(playerKey, p) then
                if mutedIds then
                    allTotal = allTotal + sumUnmutedChannels(p.channels, mutedIds)
                else
                    allTotal = allTotal + (p.total or 0)
                end
            end
        end
    end

    totalsCacheDb = db
    totalsCacheSession = session
    cachedSessionTotal = sessionTotal
    cachedAllTotal = allTotal
    totalsCacheDirty = false
    return sessionTotal, allTotal
end

---@param playerKey string
---@param p SquawkerPlayer
---@param timeframe SquawkerTimeframe
---@param channelId? integer
---@param zoneId? integer
---@param mutedIds? table<integer, boolean>
---@param todayKey string
---@param last7Keys? string[]
---@return integer count, integer periodWords
local function getPlayerStatsForFilter(playerKey, p, timeframe, channelId, zoneId, mutedIds, todayKey, last7Keys)
    local session = Store.GetSession()
    local count = 0
    local exactWords = nil

    if timeframe == "session" then
        local sp = session.players[playerKey]
        if not sp then
            return 0, 0
        end
        if zoneId then
            count = (sp.zones and sp.zones[zoneId]) or 0
        elseif channelId then
            count = sp.channels[channelId] or 0
        elseif mutedIds then
            count = sumUnmutedChannels(sp.channels, mutedIds)
        else
            count = sp.total or 0
            exactWords = sp.words or 0
        end
    elseif timeframe == "today" then
        local bucket = p.daily and p.daily[todayKey]
        if not bucket then
            return 0, 0
        end
        if zoneId then
            count = (bucket.zones and bucket.zones[zoneId]) or 0
        elseif channelId then
            count = (bucket.channels and bucket.channels[channelId]) or 0
        elseif mutedIds then
            count = sumUnmutedChannels(bucket.channels, mutedIds)
        else
            count = bucket.total or 0
            if type(bucket.words) == "number" then
                exactWords = bucket.words
            end
        end
    elseif timeframe == "7d" then
        if not p.daily or not last7Keys then
            return 0, 0
        end
        local wordSum = 0
        local allBucketsHaveWords = true
        for i = 1, #last7Keys do
            local bucket = p.daily[last7Keys[i]]
            if bucket then
                if zoneId then
                    count = count + ((bucket.zones and bucket.zones[zoneId]) or 0)
                elseif channelId then
                    count = count + ((bucket.channels and bucket.channels[channelId]) or 0)
                elseif mutedIds then
                    count = count + sumUnmutedChannels(bucket.channels, mutedIds)
                else
                    count = count + (bucket.total or 0)
                    if type(bucket.words) == "number" then
                        wordSum = wordSum + bucket.words
                    else
                        allBucketsHaveWords = false
                    end
                end
            end
        end
        if not zoneId and not channelId and not mutedIds and allBucketsHaveWords then
            exactWords = wordSum
        end
    else
        if zoneId then
            count = (p.zones and p.zones[zoneId]) or 0
        elseif channelId then
            count = (p.channels and p.channels[channelId]) or 0
        elseif mutedIds then
            count = sumUnmutedChannels(p.channels, mutedIds)
        else
            count = p.total or 0
            exactWords = p.words or 0
        end
    end

    if count <= 0 then
        return 0, 0
    end

    if exactWords ~= nil then
        return count, exactWords
    end
    local avgWords = (p.total and p.total > 0) and ((p.words or 0) / p.total) or 0
    return count, math.floor((avgWords * count) + 0.5)
end

local function compareLeaderboardWords(a, b)
    if a.periodWords ~= b.periodWords then
        return a.periodWords > b.periodWords
    end
    if a.count ~= b.count then
        return a.count > b.count
    end
    return a.name < b.name
end

local function compareLeaderboardRecent(a, b)
    if (a.lastSeen or 0) ~= (b.lastSeen or 0) then
        return (a.lastSeen or 0) > (b.lastSeen or 0)
    end
    if a.count ~= b.count then
        return a.count > b.count
    end
    return a.name < b.name
end

local function compareLeaderboardMsgs(a, b)
    if a.count ~= b.count then
        return a.count > b.count
    end
    if (a.lastSeen or 0) ~= (b.lastSeen or 0) then
        return (a.lastSeen or 0) > (b.lastSeen or 0)
    end
    return a.name < b.name
end

local LEADERBOARD_COMPARATORS = {
    words = compareLeaderboardWords,
    recent = compareLeaderboardRecent,
    msgs = compareLeaderboardMsgs,
}

---@param sortMode? SquawkerSortMode
---@return SquawkerLeaderboardEntry[] entries, integer grandTotal
function Store.GetLeaderboard(timeframe, channelId, zoneId, sortMode)
    timeframe = timeframe or "session"
    sortMode = sortMode or "msgs"
    local db = Store.GetDB()
    if not db then
        return {}, 0
    end

    local now = time()
    local todayKey = Util.GetDayKey(now)
    local last7Keys = (timeframe == "7d") and Util.GetLastNDaysKeys(7, now) or nil

    ---@type table<integer, boolean>?
    local mutedIds = nil
    if not channelId and not zoneId and Store.GetMutedChannelIds then
        mutedIds = Store.GetMutedChannelIds()
    end

    ---@type SquawkerLeaderboardEntry[]
    local entries = {}
    local grandTotal = 0

    local function considerPlayer(playerKey, p)
        if not p or Util.IsSelfPlayer(playerKey, p) then
            return
        end
        local count, periodWords = getPlayerStatsForFilter(playerKey, p, timeframe, channelId, zoneId, mutedIds, todayKey, last7Keys)
        if count > 0 then
            grandTotal = grandTotal + count
            table.insert(entries, {
                key = playerKey,
                name = p.name or playerKey,
                class = p.class,
                race = p.race,
                sex = p.sex,
                faction = p.faction or Util.GetFactionFromRace(p.race),
                count = count,
                periodWords = periodWords,
                totalAll = p.total or 0,
                chars = p.chars or 0,
                words = p.words or 0,
                firstSeen = p.firstSeen,
                lastSeen = p.lastSeen,
                player = p,
            })
        end
    end

    if timeframe == "session" then
        local session = Store.GetSession()
        if session and session.players then
            for playerKey in pairs(session.players) do
                considerPlayer(playerKey, db.players[playerKey])
            end
        end
    else
        for playerKey, p in pairs(db.players) do
            considerPlayer(playerKey, p)
        end
    end

    table.sort(entries, LEADERBOARD_COMPARATORS[sortMode] or compareLeaderboardMsgs)

    return entries, grandTotal
end

---@return SquawkerChannelSummary[]
function Store.GetChannelsSorted()
    local db = Store.GetDB()
    if not db then
        return {}
    end

    ---@type table<integer, integer>
    local totals = {}
    for playerKey, p in pairs(db.players) do
        if not Util.IsSelfPlayer(playerKey, p) and p.channels then
            for cid, cnt in pairs(p.channels) do
                totals[cid] = (totals[cid] or 0) + cnt
            end
        end
    end

    ---@type SquawkerChannelSummary[]
    local list = {}
    for cid, name in ipairs(db.channels) do
        if type(name) == "string" and name ~= "" and (totals[cid] or 0) > 0 and not Util.IsHiddenAddonChannel(name) then
            table.insert(list, {
                id = cid,
                name = name,
                total = totals[cid] or 0,
            })
        end
    end

    table.sort(list, function(a, b)
        if a.total ~= b.total then
            return a.total > b.total
        end
        return a.name < b.name
    end)

    return list
end

---@param playerKey string
---@param timeframe? SquawkerTimeframe
---@return SquawkerBreakdownItem[]
function Store.GetPlayerChannelBreakdown(playerKey, timeframe)
    local p = Store.GetPlayer(playerKey)
    if not p then
        return {}
    end
    local session = Store.GetSession()

    ---@type table<integer, integer>
    local counts = {}
    if timeframe == "session" then
        local sp = session.players[playerKey]
        if sp and sp.channels then
            for cid, cnt in pairs(sp.channels) do
                counts[cid] = cnt
            end
        end
    elseif timeframe == "today" then
        local bucket = p.daily and p.daily[Util.GetDayKey(time())]
        if bucket and bucket.channels then
            for cid, cnt in pairs(bucket.channels) do
                counts[cid] = cnt
            end
        end
    elseif timeframe == "7d" then
        if p.daily then
            local days = Util.GetLastNDaysKeys(7)
            for i = 1, #days do
                local bucket = p.daily[days[i]]
                if bucket and bucket.channels then
                    for cid, cnt in pairs(bucket.channels) do
                        counts[cid] = (counts[cid] or 0) + cnt
                    end
                end
            end
        end
    elseif p.channels then
        for cid, cnt in pairs(p.channels) do
            counts[cid] = cnt
        end
    end

    ---@type SquawkerBreakdownItem[]
    local list = {}
    for cid, cnt in pairs(counts) do
        if cnt > 0 then
            table.insert(list, {
                id = cid,
                name = Store.GetChannelName(cid),
                count = cnt,
            })
        end
    end

    table.sort(list, function(a, b)
        if a.count ~= b.count then
            return a.count > b.count
        end
        return a.name < b.name
    end)

    return list
end

---@param playerKey string
---@param timeframe? SquawkerTimeframe
---@return SquawkerBreakdownItem[]
function Store.GetPlayerZoneBreakdown(playerKey, timeframe)
    local p = Store.GetPlayer(playerKey)
    if not p then
        return {}
    end
    local session = Store.GetSession()

    ---@type table<integer, integer>
    local counts = {}
    if timeframe == "session" then
        local sp = session.players[playerKey]
        if sp and sp.zones then
            for zid, cnt in pairs(sp.zones) do
                counts[zid] = cnt
            end
        end
    elseif timeframe == "today" then
        local bucket = p.daily and p.daily[Util.GetDayKey(time())]
        if bucket and bucket.zones then
            for zid, cnt in pairs(bucket.zones) do
                counts[zid] = cnt
            end
        end
    elseif timeframe == "7d" then
        if p.daily then
            local days = Util.GetLastNDaysKeys(7)
            for i = 1, #days do
                local bucket = p.daily[days[i]]
                if bucket and bucket.zones then
                    for zid, cnt in pairs(bucket.zones) do
                        counts[zid] = (counts[zid] or 0) + cnt
                    end
                end
            end
        end
    elseif p.zones then
        for zid, cnt in pairs(p.zones) do
            counts[zid] = cnt
        end
    end

    ---@type SquawkerBreakdownItem[]
    local list = {}
    for zid, cnt in pairs(counts) do
        local name = Store.GetZoneName(zid)
        if cnt > 0 and name then
            table.insert(list, {
                id = zid,
                name = name,
                count = cnt,
            })
        end
    end

    table.sort(list, function(a, b)
        if a.count ~= b.count then
            return a.count > b.count
        end
        return a.name < b.name
    end)

    return list
end

local function compareBreakdownDesc(a, b)
    if a.count ~= b.count then
        return a.count > b.count
    end
    return a.name < b.name
end

---@param timeframe? SquawkerTimeframe
---@return SquawkerBreakdownItem[] zones, integer totalZoneMsgs
function Store.GetZonesBreakdown(timeframe)
    timeframe = timeframe or "all"
    local db = Store.GetDB()
    if not db then
        return {}, 0
    end
    local session = Store.GetSession()
    local mutedIds = Store.GetMutedChannelIds and Store.GetMutedChannelIds() or nil

    ---@type table<integer, integer>
    local totals = {}
    local grandTotal = 0

    if timeframe == "session" then
        if session and session.players then
            for playerKey, sp in pairs(session.players) do
                local p = db.players[playerKey]
                if p and not Util.IsSelfPlayer(playerKey, p) and sp.zones then
                    if not mutedIds or sumUnmutedChannels(sp.channels, mutedIds) > 0 then
                        for zid, cnt in pairs(sp.zones) do
                            totals[zid] = (totals[zid] or 0) + cnt
                            grandTotal = grandTotal + cnt
                        end
                    end
                end
            end
        end
    else
        local todayKey = (timeframe == "today") and Util.GetDayKey(time()) or nil
        local last7Keys = (timeframe == "7d") and Util.GetLastNDaysKeys(7) or nil
        for playerKey, p in pairs(db.players) do
            if not Util.IsSelfPlayer(playerKey, p) then
                if timeframe == "today" then
                    local bucket = p.daily and p.daily[todayKey]
                    if bucket and bucket.zones and (not mutedIds or sumUnmutedChannels(bucket.channels, mutedIds) > 0) then
                        for zid, cnt in pairs(bucket.zones) do
                            totals[zid] = (totals[zid] or 0) + cnt
                            grandTotal = grandTotal + cnt
                        end
                    end
                elseif timeframe == "7d" and last7Keys then
                    if p.daily then
                        for i = 1, #last7Keys do
                            local bucket = p.daily[last7Keys[i]]
                            if bucket and bucket.zones and (not mutedIds or sumUnmutedChannels(bucket.channels, mutedIds) > 0) then
                                for zid, cnt in pairs(bucket.zones) do
                                    totals[zid] = (totals[zid] or 0) + cnt
                                    grandTotal = grandTotal + cnt
                                end
                            end
                        end
                    end
                elseif p.zones and (not mutedIds or sumUnmutedChannels(p.channels, mutedIds) > 0) then
                    for zid, cnt in pairs(p.zones) do
                        totals[zid] = (totals[zid] or 0) + cnt
                        grandTotal = grandTotal + cnt
                    end
                end
            end
        end
    end

    ---@type SquawkerBreakdownItem[]
    local list = {}
    for zid, cnt in pairs(totals) do
        local name = Store.GetZoneName(zid)
        if cnt > 0 and name then
            table.insert(list, {
                id = zid,
                name = name,
                count = cnt,
            })
        end
    end

    table.sort(list, compareBreakdownDesc)

    return list, grandTotal
end

---@param entries SquawkerLeaderboardEntry[]
---@return SquawkerFactionSplit
function Store.ComputeFactionSplit(entries)
    local split = {
        alliance = 0,
        horde = 0,
        unknown = 0,
        total = 0,
    }
    for i = 1, #entries do
        local e = entries[i]
        split.total = split.total + e.count
        if e.faction == "Alliance" then
            split.alliance = split.alliance + e.count
        elseif e.faction == "Horde" then
            split.horde = split.horde + e.count
        else
            split.unknown = split.unknown + e.count
        end
    end
    return split
end

---@param query string
---@return string? playerKey, SquawkerPlayer? player
function Store.FindPlayer(query)
    local db = Store.GetDB()
    if not db then
        return nil, nil
    end
    local needle = Util.Trim(query):lower()
    if needle == "" then
        return nil, nil
    end

    ---@type string?, SquawkerPlayer?
    local prefixKey, prefixPlayer
    ---@type string?, SquawkerPlayer?
    local subKey, subPlayer

    for key, p in pairs(db.players) do
        if not Util.IsSelfPlayer(key, p) then
            local keyLower = key:lower()
            local nameLower = (p.name or key):lower()
            if keyLower == needle or nameLower == needle then
                return key, p
            elseif not prefixKey and (nameLower:sub(1, #needle) == needle or keyLower:sub(1, #needle) == needle) then
                prefixKey, prefixPlayer = key, p
            elseif not subKey and (nameLower:find(needle, 1, true) or keyLower:find(needle, 1, true)) then
                subKey, subPlayer = key, p
            end
        end
    end

    if prefixKey then
        return prefixKey, prefixPlayer
    end
    return subKey, subPlayer
end
