---@type string, SquawkerNS
local _, ns = ...

local Config = ns.Config
local Util = ns.Util
local Store = ns.Store

---@type table<string, integer>
local unreadCounts = {}

---@return string? selfKey, SquawkerPlayer? selfPlayer
local function getSelfRecord()
    local selfKey = Store.FindPlayerByGUID(Util.GetSelfGUID())
    if not selfKey then
        local selfFull = Util.GetSelfIdentity()
        if selfFull then
            selfKey = Util.NormalizePlayer(selfFull)
        end
    end
    return selfKey, selfKey and Store.GetPlayer(selfKey) or nil
end

---@param timeframe? SquawkerTimeframe
---@param channelId? integer
---@param zoneId? integer
---@param factionFilter? SquawkerFaction
---@param searchQuery? string
---@param limit? integer
---@return SquawkerFeedItem[]
function Store.GetFeed(timeframe, channelId, zoneId, factionFilter, searchQuery, limit)
    timeframe = timeframe or "session"
    local db = Store.GetDB()
    if not db then
        return {}
    end
    local session = Store.GetSession()
    local chronologicalFeed = Store.GetChronologicalFeed()

    local now = time()
    local todayKey = Util.GetDayKey(now)
    local cutoffTime = nil
    if timeframe == "session" then
        cutoffTime = session.startedAt
    elseif timeframe == "7d" then
        cutoffTime = now - (7 * 86400)
    end

    ---@type table<integer, boolean>?
    local mutedIds = nil
    local chatMuted = db.config and db.config.chatWindow and db.config.chatWindow.mutedChannels or nil
    if not channelId and not zoneId and chatMuted then
        for name, muted in pairs(chatMuted) do
            if muted then
                local cid = db.channelToId[name]
                if cid then
                    mutedIds = mutedIds or {}
                    mutedIds[cid] = true
                end
            end
        end
    end

    local posQuery, excludeTerms = Util.ParseSearchQuery(searchQuery)
    local needle = posQuery:lower()
    local hasSearchFilter = (needle ~= "") or (#excludeTerms > 0)
    local foldWindow = Config.SPAM_FOLD_WINDOW_SECONDS or 120
    local foldSpam = Store.GetChatFoldSpam()
    local todayStart = nil
    if timeframe == "today" and date and time then
        local okDate, dt = pcall(date, "*t")
        if okDate and type(dt) == "table" then
            dt.hour = 0
            dt.min = 0
            dt.sec = 0
            local okTime, ts = pcall(time, dt)
            if okTime and type(ts) == "number" then
                todayStart = ts
            end
        end
    end

    -- Fast reverse-scan path when caller only needs the most recent `limit` items
    if type(limit) == "number" and limit > 0 then
        ---@type SquawkerFeedItem[]
        local revOut = {}
        for i = #chronologicalFeed, 1, -1 do
            local item = chronologicalFeed[i]
            local itemT = item.t or 0
            if cutoffTime and itemT < cutoffTime then
                break
            end
            if timeframe == "today" and todayStart and itemT < todayStart then
                break
            end

            local ok = true
            if item.msg and item.msg.owner and not Store.IsOwnedByCurrentChar(item.msg.owner) then
                ok = false
            elseif timeframe == "today" and not todayStart and Util.GetDayKey(itemT) ~= todayKey then
                ok = false
            end

            if ok and zoneId and item.z ~= zoneId then
                ok = false
            elseif ok and channelId and item.c ~= channelId then
                ok = false
            elseif ok and mutedIds and mutedIds[item.c] then
                ok = false
            end

            local p = ok and db.players[item.playerKey] or nil
            if ok and factionFilter then
                local f = p and (p.faction or Util.GetFactionFromRace(p.race)) or nil
                if f ~= factionFilter then
                    ok = false
                end
            end

            if ok and hasSearchFilter then
                local haystack = (((p and p.name) or item.playerKey) .. " " .. tostring(item.m or "") .. " " .. Store.GetChannelName(item.c)):lower()
                if not Util.MatchesSearchQuery(haystack, needle, excludeTerms) then
                    ok = false
                end
            end

            if ok then
                local prev = revOut[#revOut]
                if foldSpam
                    and prev
                    and prev.playerKey == item.playerKey
                    and prev.c == item.c
                    and prev.z == item.z
                    and prev.sh == item.sh
                    and (prev.msg and prev.msg.lang) == (item.msg and item.msg.lang)
                    and (prev.msg and prev.msg.sub) == (item.msg and item.msg.sub)
                    and prev.m == item.m
                    and ((prev._oldestT or prev.t) - itemT) <= foldWindow
                then
                    prev.repeatCount = (prev.repeatCount or 1) + 1
                    prev._oldestT = itemT
                else
                    if #revOut >= limit then
                        break
                    end
                    table.insert(revOut, {
                        t = item.t,
                        _oldestT = itemT,
                        c = item.c,
                        z = item.z,
                        sh = item.sh,
                        to = item.to,
                        m = item.m,
                        playerKey = item.playerKey,
                        msg = item.msg,
                        repeatCount = 1,
                    })
                end
            end
        end

        ---@type SquawkerFeedItem[]
        local out = {}
        local n = #revOut
        for i = 1, n do
            local entry = revOut[n - i + 1]
            entry._oldestT = nil
            out[i] = entry
        end
        return out
    end

    ---@type SquawkerFeedItem[]
    local out = {}
    for i = 1, #chronologicalFeed do
        local item = chronologicalFeed[i]
        local ok = true

        if item.msg and item.msg.owner and not Store.IsOwnedByCurrentChar(item.msg.owner) then
            ok = false
        elseif cutoffTime and item.t < cutoffTime then
            ok = false
        elseif timeframe == "today" then
            if todayStart then
                if (item.t or 0) < todayStart then
                    ok = false
                end
            elseif Util.GetDayKey(item.t) ~= todayKey then
                ok = false
            end
        end

        if ok and zoneId and item.z ~= zoneId then
            ok = false
        elseif ok and channelId and item.c ~= channelId then
            ok = false
        elseif ok and mutedIds and mutedIds[item.c] then
            ok = false
        end

        local p = ok and db.players[item.playerKey] or nil
        if ok and factionFilter then
            local f = p and (p.faction or Util.GetFactionFromRace(p.race)) or nil
            if f ~= factionFilter then
                ok = false
            end
        end

        if ok and hasSearchFilter then
            local haystack = (((p and p.name) or item.playerKey) .. " " .. tostring(item.m or "") .. " " .. Store.GetChannelName(item.c)):lower()
            if not Util.MatchesSearchQuery(haystack, needle, excludeTerms) then
                ok = false
            end
        end

        if ok then
            -- Fold consecutive duplicate messages from the same sender within foldWindow (if enabled)
            local prev = out[#out]
            if foldSpam
                and prev
                and prev.playerKey == item.playerKey
                and prev.c == item.c
                and prev.z == item.z
                and prev.sh == item.sh
                and (prev.msg and prev.msg.lang) == (item.msg and item.msg.lang)
                and (prev.msg and prev.msg.sub) == (item.msg and item.msg.sub)
                and prev.m == item.m
                and (item.t - prev.t) <= foldWindow
            then
                prev.repeatCount = (prev.repeatCount or 1) + 1
                prev.t = item.t
                prev.msg = item.msg
            else
                table.insert(out, {
                    t = item.t,
                    c = item.c,
                    z = item.z,
                    sh = item.sh,
                    to = item.to,
                    m = item.m,
                    playerKey = item.playerKey,
                    msg = item.msg,
                    repeatCount = 1,
                })
            end
        end
    end

    return out
end

local function compareDrawerMsgAsc(a, b)
    return (a.msg.t or 0) < (b.msg.t or 0)
end

---@param playerKey string
---@param zoneId? integer
---@return SquawkerDrawerMessage[] items, integer totalSaved
function Store.GetPlayerConversation(playerKey, zoneId)
    local p = Store.GetPlayer(playerKey)
    if not p then
        return {}, 0
    end

    ---@type SquawkerDrawerMessage[]
    local combined = {}
    local ownMessages = p.messages or {}
    for i = 1, #ownMessages do
        local m = ownMessages[i]
        local ownerOk = (not m.owner) or Store.IsOwnedByCurrentChar(m.owner)
        if ownerOk and (not zoneId or m.z == zoneId) then
            table.insert(combined, { msg = m, isOutgoingDM = false })
        end
    end

    -- Include outgoing whispers you sent TO this player (when not viewing yourself or a zone filter)
    if not zoneId and not Util.IsSelfPlayer(playerKey, p) then
        local db = Store.GetDB()
        local whisperId = db and db.channelToId and db.channelToId["Whisper"]
        local _, selfPlayer = getSelfRecord()
        if selfPlayer and selfPlayer.messages then
            local targetKeyLower = playerKey:lower()
            local targetPrefix = "[to " .. (p.name or playerKey):lower() .. "] "
            for i = 1, #selfPlayer.messages do
                local m = selfPlayer.messages[i]
                local ownerOk = (not m.owner) or Store.IsOwnedByCurrentChar(m.owner)
                if ownerOk and (not whisperId or m.c == whisperId) then
                    local matchesTo = (m.to and m.to:lower() == targetKeyLower)
                        or (type(m.m) == "string" and m.m:lower():sub(1, #targetPrefix) == targetPrefix)
                    if matchesTo then
                        table.insert(combined, { msg = m, isOutgoingDM = true })
                    end
                end
            end
        end
    end

    table.sort(combined, compareDrawerMsgAsc)

    return combined, #ownMessages
end

---@param bnetKey string
---@param displayName string
---@param battleTag? string
---@param bnetAccountID? integer
---@param text string
---@param isOutgoing boolean
---@param lineID? integer
---@return boolean recorded, string? threadId, boolean? isSelf
function Store.RecordBNetMessage(bnetKey, displayName, battleTag, bnetAccountID, text, isOutgoing, lineID)
    local db = Store.GetDB()
    if not db or type(bnetKey) ~= "string" or bnetKey == "" or type(text) ~= "string" then
        return false
    end
    if Store.IsDuplicateLineID(lineID) then
        return false
    end

    db.bnetThreads = db.bnetThreads or {}
    local now = time()
    local cleanName = (type(displayName) == "string" and displayName ~= "" and not displayName:find("|K", 1, true))
        and displayName
        or nil
    if not cleanName and type(battleTag) == "string" and battleTag ~= "" then
        cleanName = battleTag:match("^([^#]+)") or battleTag
    end

    local thread = db.bnetThreads[bnetKey]
    if not thread then
        thread = {
            key = bnetKey,
            battleTag = battleTag,
            name = cleanName or bnetKey,
            lastAccountID = bnetAccountID,
            lastTime = now,
            messages = {},
        }
        db.bnetThreads[bnetKey] = thread
    else
        if cleanName and cleanName ~= "" then
            thread.name = cleanName
        end
        if type(battleTag) == "string" and battleTag ~= "" then
            thread.battleTag = battleTag
        end
        if type(bnetAccountID) == "number" and bnetAccountID > 0 then
            thread.lastAccountID = bnetAccountID
        end
        thread.lastTime = now
        thread.messages = thread.messages or {}
    end

    ---@type SquawkerBNetMessage
    local msg = {
        t = now,
        m = text,
        isOutgoing = isOutgoing and true or false,
    }
    if Util.StampEventSeq then
        Util.StampEventSeq(msg)
    end
    table.insert(thread.messages, msg)

    local maxPer = (db.config and db.config.maxMessagesPerPlayer) or Config.DEFAULT_MAX_PER_PLAYER or 200
    while #thread.messages > maxPer do
        table.remove(thread.messages, 1)
    end

    local threadId = "bnet:" .. bnetKey
    Store.UndismissDM(threadId)
    return true, threadId, isOutgoing and true or false
end

---@param bnetKey string
---@return SquawkerBNetThread?
function Store.GetBNetThread(bnetKey)
    local db = Store.GetDB()
    if not db or type(db.bnetThreads) ~= "table" or type(bnetKey) ~= "string" then
        return nil
    end
    return db.bnetThreads[bnetKey]
end

---@param bnetKey string
---@return SquawkerBNetMessage[]
function Store.GetBNetConversation(bnetKey)
    local thread = Store.GetBNetThread(bnetKey)
    if not thread or type(thread.messages) ~= "table" then
        return {}
    end
    ---@type SquawkerBNetMessage[]
    local out = {}
    for i = 1, #thread.messages do
        out[i] = thread.messages[i]
    end
    table.sort(out, function(a, b)
        return (a.t or 0) < (b.t or 0)
    end)
    return out
end

---Returns chronological Battle.net whisper messages across all threads owned by the current character
---(used to merge Battle.net DMs into "All Chat").
---@param searchQuery? string
---@param limit? integer
---@return SquawkerAllBNetMessage[]
function Store.GetAllBNetMessages(searchQuery, limit)
    local db = Store.GetDB()
    if not db or type(db.bnetThreads) ~= "table" then
        return {}
    end
    local posQuery, excludeTerms = Util.ParseSearchQuery(searchQuery)
    local needle = posQuery:lower()
    local hasFilter = (needle ~= "") or (#excludeTerms > 0)
    local maxCount = (type(limit) == "number" and limit > 0) and limit or nil
    ---@type SquawkerAllBNetMessage[]
    local out = {}
    for bnetKey, thread in pairs(db.bnetThreads) do
        if type(thread) == "table" and type(thread.messages) == "table" then
            local displayName = (type(thread.name) == "string" and thread.name ~= "") and thread.name or bnetKey
            local nameLower = displayName:lower()
            local matchedInThread = 0
            for i = #thread.messages, 1, -1 do
                local m = thread.messages[i]
                if type(m) == "table" then
                    local body = tostring(m.m or "")
                    local ok = (not hasFilter)
                        or Util.MatchesSearchQuery(nameLower .. " " .. body:lower(), needle, excludeTerms)
                    if ok then
                        table.insert(out, {
                            t = m.t or 0,
                            m = body,
                            isOutgoing = m.isOutgoing and true or false,
                            bnetKey = bnetKey,
                            displayName = displayName,
                            msg = m,
                        })
                        matchedInThread = matchedInThread + 1
                        if maxCount and matchedInThread >= maxCount then
                            break
                        end
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.t ~= b.t then
            return a.t < b.t
        end
        return (Util.GetEventSeq(a.msg) or 0) < (Util.GetEventSeq(b.msg) or 0)
    end)
    if maxCount and #out > maxCount then
        ---@type SquawkerAllBNetMessage[]
        local tail = {}
        local startIdx = #out - maxCount + 1
        for i = startIdx, #out do
            tail[#tail + 1] = out[i]
        end
        return tail
    end
    return out
end

---@param playerName? string
---@param guid? string
---@return string? senderKey, string? senderName, string? senderClass, boolean isSelf
local function resolveLogSender(playerName, guid)
    if type(playerName) ~= "string" or playerName == "" then
        return nil, nil, nil, false
    end
    local normKey, shortName = Util.NormalizePlayer(playerName)
    local senderKey = normKey
    local existing = Store.GetPlayer(normKey)
    if not existing and type(guid) == "string" and guid ~= "" then
        local byGuidKey, byGuidPlayer = Store.FindPlayerByGUID(guid)
        if byGuidKey and byGuidPlayer then
            senderKey = byGuidKey
            existing = byGuidPlayer
        end
    end
    local senderName = (existing and existing.name) or shortName
    local senderClass = existing and existing.class or nil
    if not senderClass and type(guid) == "string" and guid ~= "" then
        local identity = Util.GetPlayerInfoFromGUID(guid)
        senderClass = identity and identity.class or nil
    end
    return senderKey, senderName, senderClass, Util.IsSelfPlayer(senderKey, existing)
end

---@param listKey "systemMessages"|"guildNotices"|"combatMessages"
---@param maxLen integer
---@param kind string
---@param text string
---@param trimText boolean
---@param playerName? string
---@param guid? string
---@param lineID? integer
---@param extra? table
---@return boolean recorded, boolean isSelf
local function recordOwnedLogMessage(listKey, maxLen, kind, text, trimText, playerName, guid, lineID, extra)
    local db = Store.GetDB()
    if not db or type(text) ~= "string" then
        return false, false
    end
    local body = trimText and Util.Trim(text) or text
    if body == "" then
        return false, false
    end
    if Store.IsDuplicateLineID(lineID) then
        return false, false
    end

    local senderKey, senderName, senderClass, isSelf = resolveLogSender(playerName, guid)
    db[listKey] = db[listKey] or {}
    local entry = {
        t = time(),
        kind = kind,
        m = body,
        owner = Util.GetSelfGUID(),
        senderKey = senderKey,
        senderName = senderName,
        senderClass = senderClass,
    }
    if type(extra) == "table" then
        for k, v in pairs(extra) do
            if entry[k] == nil then
                entry[k] = v
            end
        end
    end
    Util.StampEventSeq(entry)
    Util.PushBounded(db[listKey], entry, maxLen)
    return true, isSelf
end

---@generic T: { owner?: string }
---@param list? T[]
---@param searchQuery? string
---@param buildHaystack fun(m: T): string
---@return T[]
local function getOwnedLogMessages(list, searchQuery, buildHaystack)
    if type(list) ~= "table" then
        return {}
    end
    local posQuery, excludeTerms = Util.ParseSearchQuery(searchQuery)
    local needle = posQuery:lower()
    local hasSearchFilter = (needle ~= "") or (#excludeTerms > 0)
    local out = {}
    for i = 1, #list do
        local m = list[i]
        if Store.IsOwnedByCurrentChar(m.owner) then
            if not hasSearchFilter or Util.MatchesSearchQuery(buildHaystack(m):lower(), needle, excludeTerms) then
                table.insert(out, m)
            end
        end
    end
    return out
end

---@param kind SquawkerSystemMessageKind
---@param text string
---@param playerName? string
---@param guid? string
---@param lineID? integer
---@return boolean recorded, string? threadId, boolean? isSelf
function Store.RecordSystemMessage(kind, text, playerName, guid, lineID)
    local ok, isSelf = recordOwnedLogMessage("systemMessages", Config.MAX_SYSTEM_MESSAGES or 200, kind, text, false, playerName, guid, lineID)
    if not ok then
        return false
    end
    return true, "channel:System", isSelf
end

---@param searchQuery? string
---@return SquawkerSystemMessage[]
function Store.GetSystemMessages(searchQuery)
    local db = Store.GetDB()
    return getOwnedLogMessages(db and db.systemMessages or nil, searchQuery, function(m)
        return tostring(m.m or "") .. " " .. tostring(m.senderName or "") .. " " .. tostring(m.channel or "") .. " system"
    end)
end

---@param channelName string
---@param text string
---@param zoneName? string
---@param lineID? integer
---@return boolean recorded, string? threadId, boolean? isSelf
function Store.RecordChannelAlert(channelName, text, zoneName, lineID)
    if type(channelName) ~= "string" or channelName == "" then
        return false
    end
    local ok, isSelf = recordOwnedLogMessage("systemMessages", Config.MAX_SYSTEM_MESSAGES or 200, "defense", text, true, "", nil, lineID, {
        channel = channelName,
        zone = (type(zoneName) == "string" and zoneName ~= "") and zoneName or nil,
    })
    if not ok then
        return false
    end
    return true, "channel:" .. channelName, isSelf
end

---@param channelName string
---@param searchQuery? string
---@return SquawkerSystemMessage[]
function Store.GetChannelAlerts(channelName, searchQuery)
    if type(channelName) ~= "string" or channelName == "" then
        return {}
    end
    local db = Store.GetDB()
    local all = getOwnedLogMessages(db and db.systemMessages or nil, searchQuery, function(m)
        return tostring(m.m or "") .. " " .. tostring(m.channel or "")
    end)
    ---@type SquawkerSystemMessage[]
    local out = {}
    for i = 1, #all do
        local m = all[i]
        if m.kind == "defense" and m.channel == channelName then
            table.insert(out, m)
        end
    end
    return out
end

---@param kind "motd"|"achievement"|"ding"
---@param text string
---@param playerName? string
---@param guid? string
---@param lineID? integer
---@param extra? table
---@return boolean recorded, string? threadId
function Store.RecordGuildNotice(kind, text, playerName, guid, lineID, extra)
    local ok = recordOwnedLogMessage("guildNotices", 50, kind, text, true, playerName, guid, lineID, extra)
    if not ok then
        return false
    end
    return true, "channel:Guild"
end

---@param searchQuery? string
---@return SquawkerGuildNotice[]
function Store.GetGuildNotices(searchQuery)
    local db = Store.GetDB()
    return getOwnedLogMessages(db and db.guildNotices or nil, searchQuery, function(m)
        return tostring(m.m or "") .. " " .. tostring(m.senderName or "") .. " guild " .. tostring(m.kind or "")
    end)
end

---@param kind SquawkerCombatMessageKind
---@param text string
---@param lineID? integer
---@return boolean recorded, string? threadId, boolean? isSelf
function Store.RecordCombatMessage(kind, text, lineID)
    local ok = recordOwnedLogMessage("combatMessages", Config.MAX_COMBAT_MESSAGES or 300, kind, text, false, nil, nil, lineID)
    if not ok then
        return false
    end
    return true, "channel:Combat", true
end

---@param searchQuery? string
---@return SquawkerCombatMessage[]
function Store.GetCombatMessages(searchQuery)
    local db = Store.GetDB()
    return getOwnedLogMessages(db and db.combatMessages or nil, searchQuery, function(m)
        return tostring(m.m or "") .. " combat rewards"
    end)
end

---@return SquawkerDMThreadSummary[]
function Store.GetDMThreads()
    local db = Store.GetDB()
    if not db then
        return {}
    end
    local whisperId = db.channelToId["Whisper"]

    ---@type table<string, SquawkerDMThreadSummary>
    local byPartner = {}

    local function touchPartner(partnerKey, displayName, classToken, ts, rawText)
        local cleanText = tostring(rawText or ""):gsub("^%[To [^%]]+%]%s*", "")
        local existing = byPartner[partnerKey]
        if not existing then
            byPartner[partnerKey] = {
                playerKey = partnerKey,
                name = displayName,
                class = classToken,
                lastTime = ts or 0,
                lastText = cleanText,
                unread = unreadCounts["dm:" .. partnerKey] or 0,
                isBNet = false,
            }
        else
            existing.name = Store.PickBestDisplayName(existing.name, displayName)
            if classToken and not existing.class then
                existing.class = classToken
            end
            if (ts or 0) >= existing.lastTime then
                existing.lastTime = ts or 0
                existing.lastText = cleanText
            end
        end
    end

    if whisperId then
        -- 1. Incoming whispers from other players (scoped to current character via whisper partner index)
        local whisperKeys = Store.GetWhisperPartnerKeys and Store.GetWhisperPartnerKeys() or db.players
        for playerKey in pairs(whisperKeys) do
            local p = db.players[playerKey]
            if p
                and not Util.IsSelfPlayer(playerKey, p)
                and (not p.channels or p.channels[whisperId])
                and type(p.messages) == "table"
            then
                for i = #p.messages, 1, -1 do
                    local m = p.messages[i]
                    if m.c == whisperId and Store.IsOwnedByCurrentChar(m.owner) then
                        touchPartner(playerKey, p.name or playerKey, p.class, m.t, m.m)
                        break
                    end
                end
            end
        end

        -- 2. Outgoing whispers sent by self
        local _, selfPlayer = getSelfRecord()
        if selfPlayer and type(selfPlayer.messages) == "table" then
            for i = 1, #selfPlayer.messages do
                local m = selfPlayer.messages[i]
                if m.c == whisperId and Store.IsOwnedByCurrentChar(m.owner) then
                    local partnerKey = m.to
                    local displayName = nil
                    if not partnerKey and type(m.m) == "string" then
                        local toName = m.m:match("^%[To ([^%]]+)%]%s*")
                        if toName and toName ~= "" then
                            partnerKey, displayName = Util.NormalizePlayer(toName)
                        end
                    end
                    if partnerKey then
                        local partnerPlayer = db.players[partnerKey]
                        if not (partnerPlayer and Util.IsSelfPlayer(partnerKey, partnerPlayer)) then
                            local _, fallbackShort = Util.NormalizePlayer(partnerKey)
                            touchPartner(
                                partnerKey,
                                (partnerPlayer and partnerPlayer.name) or displayName or fallbackShort,
                                partnerPlayer and partnerPlayer.class or nil,
                                m.t,
                                m.m
                            )
                        end
                    end
                end
            end
        end
    end

    ---@type SquawkerDMThreadSummary[]
    local list = {}
    for _, summary in pairs(byPartner) do
        local dismissedAt = Store.GetDMDismissedAt(summary.playerKey)
        if not dismissedAt or (summary.lastTime or 0) > dismissedAt then
            table.insert(list, summary)
        end
    end

    -- 3. Battle.net whisper threads (account-wide)
    if type(db.bnetThreads) == "table" then
        for bnetKey, thread in pairs(db.bnetThreads) do
            if type(thread) == "table" and type(thread.messages) == "table" and #thread.messages > 0 then
                local lastMsg = thread.messages[#thread.messages]
                local lastTime = thread.lastTime or (lastMsg and lastMsg.t) or 0
                local threadId = "bnet:" .. bnetKey
                local dismissedAt = Store.GetDMDismissedAt(threadId)
                if not dismissedAt or lastTime > dismissedAt then
                    table.insert(list, {
                        playerKey = threadId,
                        bnetKey = bnetKey,
                        battleTag = thread.battleTag,
                        bnetAccountID = thread.lastAccountID,
                        name = thread.name or thread.battleTag or bnetKey,
                        lastTime = lastTime,
                        lastText = tostring(lastMsg and lastMsg.m or ""),
                        unread = unreadCounts[threadId] or 0,
                        isBNet = true,
                    })
                end
            end
        end
    end

    -- Pinned DMs float to the top; within each group (pinned / unpinned) sort by most recent message
    for i = 1, #list do
        local s = list[i]
        s.pinOrder = Store.GetDMPinOrder(s.playerKey)
        s.isPinned = s.pinOrder ~= nil
    end

    table.sort(list, function(a, b)
        if a.isPinned ~= b.isPinned then
            return a.isPinned and true or false
        end
        if a.lastTime ~= b.lastTime then
            return a.lastTime > b.lastTime
        end
        return a.name < b.name
    end)
    return list
end

---@param kind "AFK"|"DND"
---@param playerName string
---@param text? string
---@param guid? string
---@param lineID? integer
---@return boolean recorded, string? threadId
function Store.RecordDMStatusReply(kind, playerName, text, guid, lineID)
    local db = Store.GetDB()
    local session = Store.GetSession()
    if not db or not session or type(playerName) ~= "string" or playerName == "" then
        return false
    end
    if kind ~= "AFK" and kind ~= "DND" then
        return false
    end
    if Store.IsDuplicateLineID(lineID) then
        return false
    end

    local normKey, shortName = Util.NormalizePlayer(playerName)
    local playerKey = nil
    local existing = nil
    if type(guid) == "string" and guid ~= "" then
        local byGuidKey, byGuidPlayer = Store.FindPlayerByGUID(guid)
        if byGuidKey and byGuidPlayer then
            playerKey = byGuidKey
            existing = byGuidPlayer
        end
    end
    if not playerKey then
        local resolved = (Store.FindPlayerByName and Store.FindPlayerByName(normKey))
            or (Store.FindPlayerByName and Store.FindPlayerByName(shortName))
            or normKey
        playerKey = resolved
        existing = Store.GetPlayer(playerKey)
    end

    if Util.IsSelfPlayer(playerKey, existing) then
        return false
    end

    local senderName = (existing and existing.name) or shortName
    local senderClass = existing and existing.class or nil
    if not senderClass and type(guid) == "string" and guid ~= "" then
        local identity = Util.GetPlayerInfoFromGUID(guid)
        senderClass = identity and identity.class or nil
    end

    local body = Util.Trim(text)
    if body == "" then
        body = (kind == "AFK") and "Away from Keyboard" or "Do Not Disturb"
    end

    session.dmStatusReplies = session.dmStatusReplies or {}
    local list = session.dmStatusReplies[playerKey]
    if not list then
        list = {}
        session.dmStatusReplies[playerKey] = list
    end
    table.insert(list, {
        t = time(),
        kind = kind,
        senderKey = playerKey,
        senderName = senderName,
        senderClass = senderClass,
        m = body,
        owner = Util.GetSelfGUID(),
    })
    while #list > 20 do
        table.remove(list, 1)
    end

    return true, "dm:" .. playerKey
end

---@param partnerKey string
---@return SquawkerDMMessage[]
function Store.GetDMConversation(partnerKey)
    local db = Store.GetDB()
    if not db or type(partnerKey) ~= "string" then
        return {}
    end
    local whisperId = db.channelToId["Whisper"]
    local session = Store.GetSession()
    local statusReplies = session and session.dmStatusReplies and session.dmStatusReplies[partnerKey] or nil
    if not whisperId and (not statusReplies or #statusReplies == 0) then
        return {}
    end

    ---@type SquawkerDMMessage[]
    local msgs = {}
    local partner = db.players[partnerKey]
    local _, fallbackName = Util.NormalizePlayer(partnerKey)
    local partnerName = (partner and partner.name) or fallbackName

    if whisperId and partner and type(partner.messages) == "table" then
        for i = 1, #partner.messages do
            local m = partner.messages[i]
            if m.c == whisperId and Store.IsOwnedByCurrentChar(m.owner) then
                table.insert(msgs, {
                    t = m.t or 0,
                    senderKey = partnerKey,
                    senderName = partnerName,
                    senderClass = partner.class,
                    isOutgoing = false,
                    m = tostring(m.m or ""),
                    msg = m,
                })
            end
        end
    end

    local selfKey, selfPlayer = getSelfRecord()
    if whisperId and selfPlayer and type(selfPlayer.messages) == "table" then
        local targetKeyLower = partnerKey:lower()
        local targetPrefix = "[to " .. partnerName:lower() .. "] "
        local targetShortPrefix = "[to " .. fallbackName:lower() .. "] "
        for i = 1, #selfPlayer.messages do
            local m = selfPlayer.messages[i]
            if m.c == whisperId and Store.IsOwnedByCurrentChar(m.owner) then
                local raw = tostring(m.m or "")
                local rawLower = raw:lower()
                local matchesTo = (m.to and m.to:lower() == targetKeyLower)
                    or (rawLower:sub(1, #targetPrefix) == targetPrefix)
                    or (rawLower:sub(1, #targetShortPrefix) == targetShortPrefix)
                if matchesTo then
                    local cleanBody = raw:gsub("^%[To [^%]]+%]%s*", "")
                    table.insert(msgs, {
                        t = m.t or 0,
                        senderKey = selfKey or "player",
                        senderName = selfPlayer.name or "You",
                        senderClass = selfPlayer.class,
                        isOutgoing = true,
                        m = cleanBody,
                        msg = m,
                    })
                end
            end
        end
    end

    if statusReplies then
        for i = 1, #statusReplies do
            local sr = statusReplies[i]
            if Store.IsOwnedByCurrentChar(sr.owner) then
                table.insert(msgs, {
                    t = sr.t or 0,
                    senderKey = sr.senderKey or partnerKey,
                    senderName = sr.senderName or partnerName,
                    senderClass = sr.senderClass or (partner and partner.class or nil),
                    isOutgoing = false,
                    statusKind = sr.kind,
                    m = tostring(sr.m or ""),
                })
            end
        end
    end

    table.sort(msgs, function(a, b)
        return a.t < b.t
    end)
    return msgs
end

---@param threadId string
function Store.IncrementUnread(threadId)
    if type(threadId) ~= "string" or threadId == "" then
        return
    end
    unreadCounts[threadId] = (unreadCounts[threadId] or 0) + 1
end

---@param oldThreadId string
---@param newThreadId string
function Store.RenameUnreadThread(oldThreadId, newThreadId)
    if type(oldThreadId) ~= "string" or type(newThreadId) ~= "string" or oldThreadId == newThreadId then
        return
    end
    local count = unreadCounts[oldThreadId]
    if count and count > 0 then
        unreadCounts[newThreadId] = (unreadCounts[newThreadId] or 0) + count
        unreadCounts[oldThreadId] = nil
    end
end

---@param threadId string
function Store.ClearUnread(threadId)
    if type(threadId) ~= "string" then
        return
    end
    unreadCounts[threadId] = nil
end

function Store.ClearAllUnread()
    unreadCounts = {}
end

---Clears unread badges for threads visible in "All Chat" (unmuted channels, DMs, Battle.net DMs, and parties),
---leaving muted channels untouched.
function Store.ClearAllChatVisibleUnread()
    for threadId in pairs(unreadCounts) do
        if threadId:sub(1, 8) == "channel:" then
            local chName = threadId:sub(9)
            if not Store.IsChatChannelMuted(chName) then
                unreadCounts[threadId] = nil
            end
        elseif threadId:sub(1, 3) == "dm:" or threadId:sub(1, 5) == "bnet:" or threadId:sub(1, 6) == "party:" then
            unreadCounts[threadId] = nil
        end
    end
end

---@param threadId string
---@return integer
function Store.GetUnread(threadId)
    return unreadCounts[threadId] or 0
end

---@param threadId string
---@return boolean
function Store.IsPriorityThread(threadId)
    if type(threadId) ~= "string" or threadId == "" then
        return false
    end
    if threadId:sub(1, 3) == "dm:" or threadId:sub(1, 5) == "bnet:" then
        return true
    end
    if threadId:sub(1, 6) == "party:" then
        local partyId = threadId:sub(7)
        return (partyId ~= "") and (not Store.GetPartyById or Store.GetPartyById(partyId) ~= nil)
    end
    if threadId == "channel:Guild" or threadId == "channel:Officer" then
        local chName = threadId:sub(9)
        return not (Store.IsChatChannelMuted and Store.IsChatChannelMuted(chName))
    end
    return false
end

---Returns true when at least one unread priority thread (DM, Battle.net DM, Party/Raid, or unmuted Guild/Officer) exists.
---@return boolean
function Store.HasPriorityUnread()
    for threadId, count in pairs(unreadCounts) do
        if type(count) == "number" and count > 0 and Store.IsPriorityThread(threadId) then
            return true
        end
    end
    return false
end

---@return integer
function Store.GetTotalUnread()
    local total = 0
    for _, count in pairs(unreadCounts) do
        total = total + count
    end
    return total
end

---@param threadId string
---@return integer
local function unreadThreadPriority(threadId)
    if threadId:sub(1, 3) == "dm:" or threadId:sub(1, 5) == "bnet:" then
        return 1
    elseif threadId:sub(1, 6) == "party:" then
        return 2
    elseif threadId:sub(1, 8) == "channel:" then
        return 3
    end
    return 4
end

---Returns all unread thread IDs (> 0, excluding muted channels and deleted/trimmed parties),
---sorted by priority (Direct Messages -> Party/Raid -> Channels -> other) and then thread ID.
---@return string[]
function Store.GetUnreadThreads()
    ---@type string[]
    local list = {}
    for threadId, count in pairs(unreadCounts) do
        if type(threadId) == "string" and threadId ~= "" and type(count) == "number" and count > 0 then
            local skip = false
            if threadId:sub(1, 8) == "channel:" then
                skip = (Store.IsChatChannelMuted and Store.IsChatChannelMuted(threadId:sub(9))) and true or false
            elseif threadId:sub(1, 6) == "party:" then
                local partyId = threadId:sub(7)
                skip = (partyId == "") or (Store.GetPartyById and Store.GetPartyById(partyId) == nil)
            end
            if not skip then
                table.insert(list, threadId)
            end
        end
    end
    table.sort(list, function(a, b)
        local pa, pb = unreadThreadPriority(a), unreadThreadPriority(b)
        if pa ~= pb then
            return pa < pb
        end
        return a < b
    end)
    return list
end
