---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store
local Safe = POBCore.Safe

---@type SquawkerActions
local Actions = ns.Actions or {}
ns.Actions = Actions

---@type table<string, SquawkerFriendStatus>
local friendsByGuid = {}
---@type table<string, SquawkerFriendStatus>
local friendsByName = {}
---@type table<string, SquawkerFriendStatus>
local bnetFriendsByGuid = {}
---@type table<string, SquawkerFriendStatus>
local knownBNetByGuid = {}
---@type table<string, SquawkerBNetFriendInfo>
local bnetByKey = {}
---@type table<integer, SquawkerBNetFriendInfo>
local bnetById = {}
---@type table<integer, SquawkerBNetFriendInfo>
local bnetByGameAccountId = {}
---@type table<string, boolean>
local guildOnlineByGuid = {}
---@type table<string, boolean>
local guildOnlineByName = {}
---@type table<string, number>
local recentOfflineByKey = {}

local RECENT_OFFLINE_TTL_SECONDS = 300
local FRIENDS_REFRESH_MIN_INTERVAL = 2.0
local lastFriendsRefreshTime = 0
local friendsRefreshPending = false
local friendsRefreshRunning = false

local safeStr = Util.SafeString

---@param bn? BNetAccountInfo
---@param friendIndex? integer
---@return SquawkerBNetFriendInfo?
local function extractBNetFriendInfo(bn, friendIndex)
    if type(bn) ~= "table" or Util.HasSecret(bn.bnetAccountID) or type(bn.bnetAccountID) ~= "number" or bn.bnetAccountID <= 0 then
        return nil
    end
    local tag = safeStr(bn.battleTag)
    local accName = safeStr(bn.accountName)
    local note = safeStr(bn.note)

    local ga = (type(bn.gameAccountInfo) == "table") and bn.gameAccountInfo or nil
    local ownProjectID = (type(_G["WOW_PROJECT_ID"]) == "number") and _G["WOW_PROJECT_ID"] or nil
    if friendIndex and C_BattleNet and C_BattleNet.GetFriendNumGameAccounts and C_BattleNet.GetFriendGameAccountInfo then
        local okGA, numGA = pcall(C_BattleNet.GetFriendNumGameAccounts, friendIndex)
        if okGA and type(numGA) == "number" and numGA > 1 then
            local bestGA = ga
            local bestScore = -1
            for gi = 1, numGA do
                local okSub, subGA = pcall(C_BattleNet.GetFriendGameAccountInfo, friendIndex, gi)
                if okSub and type(subGA) == "table" and Util.SafeBool(subGA.isOnline) then
                    local prog = safeStr(subGA.clientProgram)
                    local proj = (not Util.HasSecret(subGA.wowProjectID) and type(subGA.wowProjectID) == "number") and subGA.wowProjectID or nil
                    local score = 0
                    if prog == "WoW" or prog == "WoWC" then
                        score = (ownProjectID and proj == ownProjectID) and 3 or 2
                    elseif prog then
                        score = 1
                    end
                    if score > bestScore then
                        bestScore = score
                        bestGA = subGA
                    end
                end
            end
            ga = bestGA
        end
    end
    local gameOnline = (ga and Util.SafeBool(ga.isOnline)) and true or false
    local isOnline = (not Util.SafeBool(bn.appearOffline)) and gameOnline

    local cleanDisplay = nil
    if accName and not accName:find("|K", 1, true) then
        cleanDisplay = accName
    elseif tag then
        cleanDisplay = tag:match("^([^#]+)") or tag
    end

    local rawClass = ga and safeStr(rawget(ga, "classFilename")) or nil
    if not rawClass and ga then
        rawClass = Util.NormalizeClassToken(safeStr(ga.className))
    end
    local charLevel = ga and Util.SafeNumber(ga.characterLevel) or nil

    local bnetKey = tag and tag:lower() or ("id:" .. tostring(bn.bnetAccountID))
    ---@type SquawkerBNetFriendInfo
    local info = {
        bnetKey = bnetKey,
        bnetAccountID = bn.bnetAccountID,
        battleTag = tag,
        accountName = accName,
        displayName = cleanDisplay or ("Battle.net #" .. tostring(bn.bnetAccountID)),
        isOnline = isOnline,
        isAFK = Util.SafeBool(bn.isAFK),
        isDND = Util.SafeBool(bn.isDND),
        note = note,
        clientProgram = ga and safeStr(ga.clientProgram) or nil,
        characterName = ga and safeStr(ga.characterName) or nil,
        characterLevel = (charLevel and charLevel > 0) and charLevel or nil,
        classFilename = rawClass,
        areaName = ga and safeStr(ga.areaName) or nil,
        realmName = ga and (safeStr(ga.realmDisplayName) or safeStr(ga.realmName)) or nil,
        factionName = ga and safeStr(ga.factionName) or nil,
        playerGuid = ga and safeStr(ga.playerGuid) or nil,
        gameAccountID = ga and Util.SafeNumber(ga.gameAccountID) or nil,
        wowProjectID = ga and Util.SafeNumber(ga.wowProjectID) or nil,
        richPresence = ga and safeStr(ga.richPresence) or nil,
    }
    return info
end

Actions.ExtractBNetFriendInfo = extractBNetFriendInfo

function Actions.RefreshFriendsCache()
    if friendsRefreshRunning then
        return
    end
    friendsRefreshRunning = true
    local ok = pcall(function()
        lastFriendsRefreshTime = (GetTime and GetTime()) or 0

        friendsByGuid = {}
        friendsByName = {}
        bnetFriendsByGuid = {}
        bnetByKey = {}
        bnetById = {}
        bnetByGameAccountId = {}

        if C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex then
            local num = C_FriendList.GetNumFriends() or 0
            for i = 1, num do
                local info = C_FriendList.GetFriendInfoByIndex(i)
                local fName = info and safeStr(info.name) or nil
                if info and fName then
                    local fGuid = safeStr(info.guid)
                    local fNote = safeStr(info.notes)
                    ---@type SquawkerFriendStatus
                    local status = {
                        isFriend = true,
                        isBNet = false,
                        online = Util.SafeBool(info.connected),
                        note = fNote,
                    }
                    if fGuid then
                        friendsByGuid[fGuid] = status
                    end
                    local normKey, shortName = Util.NormalizePlayer(fName)
                    friendsByName[normKey:lower()] = status
                    friendsByName[shortName:lower()] = status
                    friendsByName[fName:lower()] = status
                end
            end
        end

        if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendAccountInfo then
            local okNum, numBN = pcall(BNGetNumFriends)
            if okNum and type(numBN) == "number" and numBN > 0 then
                for i = 1, numBN do
                    local okInfo, bn = pcall(C_BattleNet.GetFriendAccountInfo, i)
                    if okInfo and bn then
                        local parsed = extractBNetFriendInfo(bn, i)
                        if parsed then
                            bnetByKey[parsed.bnetKey] = parsed
                            bnetById[parsed.bnetAccountID] = parsed
                            if parsed.gameAccountID then
                                bnetByGameAccountId[parsed.gameAccountID] = parsed
                            end
                            if C_BattleNet.GetFriendNumGameAccounts and C_BattleNet.GetFriendGameAccountInfo then
                                local okGA, numGA = pcall(C_BattleNet.GetFriendNumGameAccounts, i)
                                if okGA and type(numGA) == "number" and numGA > 0 then
                                    for gi = 1, numGA do
                                        local okSub, subGA = pcall(C_BattleNet.GetFriendGameAccountInfo, i, gi)
                                        if okSub and type(subGA) == "table" then
                                            local subGaId = Util.SafeNumber(subGA.gameAccountID)
                                            if subGaId and subGaId > 0 then
                                                bnetByGameAccountId[subGaId] = parsed
                                            end
                                        end
                                    end
                                end
                            end

                            local pGuid = parsed.playerGuid
                            if pGuid then
                                ---@type SquawkerFriendStatus
                                local bnStatus = {
                                    isFriend = true,
                                    isBNet = true,
                                    online = parsed.isOnline,
                                    bnetOnline = parsed.isOnline,
                                    bnetKey = parsed.bnetKey,
                                    bnetCharacter = parsed.characterName,
                                    note = parsed.note,
                                    battleTag = parsed.battleTag,
                                    accountName = parsed.accountName,
                                }
                                bnetFriendsByGuid[pGuid] = bnStatus
                                knownBNetByGuid[pGuid] = bnStatus
                                if Store.LinkPlayerToBNet then
                                    Store.LinkPlayerToBNet(pGuid, parsed.bnetKey, parsed.battleTag, parsed.accountName)
                                end
                            end
                        end
                    end
                end
            end
        end

    end)
    friendsRefreshRunning = false
    if not ok then
        return
    end
end

local guildOnlineCount = 0
local guildTotalCount = 0
---@type SquawkerGuildMember[]
local onlineGuildMembers = {}

local function compareGuildMemberAsc(a, b)
    return (a.nameLower or "") < (b.nameLower or "")
end

function Actions.RefreshGuildCache()
    guildOnlineByGuid = {}
    guildOnlineByName = {}
    guildOnlineCount = 0
    guildTotalCount = 0
    onlineGuildMembers = {}

    if not (IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo) then
        return
    end
    local okNum, total, onlineTotal = pcall(GetNumGuildMembers)
    if not okNum or type(total) ~= "number" or total <= 0 then
        return
    end
    guildTotalCount = total
    local countedOnline = 0
    for i = 1, total do
        local okRow, fullName, rankName, _, level, _, zone, _, _, online, status, classFile, _, _, _, _, _, guid = pcall(GetGuildRosterInfo, i)
        if okRow and not Util.HasSecret(fullName) and type(fullName) == "string" and fullName ~= "" then
            local isOnline = Util.SafeBool(online)
            local normKey, shortName = Util.NormalizePlayer(fullName)
            local safeClass = safeStr(classFile)
            local safeLevel = (not Util.HasSecret(level) and type(level) == "number" and level > 0) and level or nil
            local safeZone = safeStr(zone)
            local safeRank = safeStr(rankName)
            local safeStatus = (not Util.HasSecret(status) and type(status) == "number") and status or 0
            local safeGuid = safeStr(guid)
            if isOnline then
                countedOnline = countedOnline + 1
                table.insert(onlineGuildMembers, {
                    key = normKey,
                    name = shortName,
                    nameLower = shortName:lower(),
                    class = safeClass,
                    level = safeLevel,
                    zone = safeZone,
                    rankName = safeRank,
                    status = safeStatus,
                    guid = safeGuid,
                })
            end
            if safeGuid then
                guildOnlineByGuid[safeGuid] = isOnline
            end
            guildOnlineByName[normKey:lower()] = isOnline
            guildOnlineByName[shortName:lower()] = isOnline
            guildOnlineByName[fullName:lower()] = isOnline
        end
    end
    table.sort(onlineGuildMembers, compareGuildMemberAsc)
    guildOnlineCount = (type(onlineTotal) == "number" and onlineTotal > 0) and onlineTotal or countedOnline
end

---@return SquawkerGuildMember[]
function Actions.GetOnlineGuildMembers()
    return onlineGuildMembers
end

---@return boolean
function Actions.CanSpeakInOfficerChat()
    if not (IsInGuild and IsInGuild()) then
        return false
    end
    return (C_GuildInfo and Safe.TryBool(C_GuildInfo.IsGuildOfficer)) and true or false
end

---@return string? guildName, integer onlineCount, integer totalCount, string? motd
function Actions.GetGuildHeaderInfo()
    if not (IsInGuild and IsInGuild()) then
        return nil, 0, 0, nil
    end
    local guildName = Safe.TryString(GetGuildInfo, "player")
    local motd = nil
    local rawMotd = C_GuildInfo and Safe.TryString(C_GuildInfo.GetMOTD) or nil
    if rawMotd then
        local trimmed = Util.Trim(rawMotd)
        if trimmed ~= "" then
            motd = trimmed
        end
    end
    return guildName, guildOnlineCount, guildTotalCount, motd
end

---@param playerKey? string
function Actions.MarkPlayerRecentlyOffline(playerKey)
    if type(playerKey) ~= "string" or playerKey == "" then
        return
    end
    local now = (GetTime and GetTime()) or time()
    recentOfflineByKey[playerKey:lower()] = now
end

---@param playerKey? string
function Actions.ClearPlayerRecentlyOffline(playerKey)
    if type(playerKey) ~= "string" or playerKey == "" then
        return
    end
    recentOfflineByKey[playerKey:lower()] = nil
end

local cachedOfflineErrRaw = nil
local cachedOfflineErrPattern = "^No player named '([^']+)' is currently playing%.$"

---@param text string
---@return boolean matched
function Actions.HandleSystemOfflineMessage(text)
    if type(text) ~= "string" or text == "" then
        return false
    end
    local errGlobal = _G["ERR_CHAT_PLAYER_NOT_FOUND_S"]
    if errGlobal ~= cachedOfflineErrRaw then
        cachedOfflineErrRaw = errGlobal
        if type(errGlobal) == "string" and errGlobal ~= "" then
            local escaped = errGlobal:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)")
            cachedOfflineErrPattern = "^" .. escaped .. "$"
        else
            cachedOfflineErrPattern = "^No player named '([^']+)' is currently playing%.$"
        end
    end
    local missingName = text:match(cachedOfflineErrPattern)
    if not missingName or missingName == "" then
        return false
    end
    local key = Store.FindPlayerByName and Store.FindPlayerByName(missingName) or nil
    if key then
        Actions.MarkPlayerRecentlyOffline(key)
        return true
    end
    local normKey = Util.NormalizePlayer(missingName)
    if normKey and normKey ~= "" then
        Actions.MarkPlayerRecentlyOffline(normKey)
        return true
    end
    return false
end

---@param onDone? fun()
function Actions.ScheduleFriendsCacheRefresh(onDone)
    if friendsRefreshPending then
        return
    end
    local now = (GetTime and GetTime()) or 0
    local elapsed = now - lastFriendsRefreshTime
    local delay = (elapsed >= FRIENDS_REFRESH_MIN_INTERVAL) and 0.25 or (FRIENDS_REFRESH_MIN_INTERVAL - elapsed)
    friendsRefreshPending = true
    if C_Timer and C_Timer.After then
        C_Timer.After(delay, function()
            friendsRefreshPending = false
            Actions.RefreshFriendsCache()
            if onDone then
                onDone()
            end
        end)
    else
        friendsRefreshPending = false
        Actions.RefreshFriendsCache()
        if onDone then
            onDone()
        end
    end
end

---@param bnetAccountID integer
---@param fallbackName? string
---@return string bnetKey, string displayName, string? battleTag
function Actions.ResolveBNetSender(bnetAccountID, fallbackName)
    ---@type SquawkerBNetFriendInfo?
    local cached = bnetById[bnetAccountID]
    if not cached and C_BattleNet and C_BattleNet.GetAccountInfoByID then
        local ok, bn = pcall(C_BattleNet.GetAccountInfoByID, bnetAccountID)
        if ok and bn then
            cached = extractBNetFriendInfo(bn)
            if cached then
                bnetByKey[cached.bnetKey] = cached
                bnetById[cached.bnetAccountID] = cached
            end
        end
    end
    if cached then
        return cached.bnetKey, cached.displayName, cached.battleTag
    end
    local cleanFallback = (type(fallbackName) == "string" and fallbackName ~= "" and not fallbackName:find("|K", 1, true))
        and fallbackName
        or ("Battle.net #" .. tostring(bnetAccountID))
    return "id:" .. tostring(bnetAccountID), cleanFallback, nil
end

---@param bnetKey string
---@param fallbackAccountID? integer
---@return SquawkerBNetFriendInfo?
function Actions.GetBNetFriendInfo(bnetKey, fallbackAccountID)
    if type(bnetKey) == "string" and bnetByKey[bnetKey] then
        return bnetByKey[bnetKey]
    end
    if type(fallbackAccountID) == "number" and fallbackAccountID > 0 and bnetById[fallbackAccountID] then
        return bnetById[fallbackAccountID]
    end
    return nil
end

---@param gameAccountID integer
---@return SquawkerBNetFriendInfo?
function Actions.GetBNetFriendByGameAccountID(gameAccountID)
    if type(gameAccountID) ~= "number" or gameAccountID <= 0 then
        return nil
    end
    if bnetByGameAccountId[gameAccountID] then
        return bnetByGameAccountId[gameAccountID]
    end
    for _, info in pairs(bnetByKey) do
        if info.gameAccountID == gameAccountID then
            return info
        end
    end
    return nil
end

---@param nameOrTag string
---@return SquawkerBNetFriendInfo?
function Actions.FindBNetFriendByName(nameOrTag)
    if type(nameOrTag) ~= "string" or nameOrTag == "" then
        return nil
    end
    local needle = nameOrTag:lower()
    for _, info in pairs(bnetByKey) do
        if (info.accountName and info.accountName:lower() == needle)
            or (info.displayName and info.displayName:lower() == needle)
            or (info.battleTag and info.battleTag:lower() == needle)
        then
            return info
        end
        if info.battleTag then
            local shortTag = info.battleTag:match("^([^#]+)")
            if shortTag and shortTag:lower() == needle then
                return info
            end
        end
    end
    return nil
end

---@param playerKey string
---@return SquawkerBNetFriendInfo?
function Actions.FindOnlineBNetFriendByCharacter(playerKey)
    if type(playerKey) ~= "string" or playerKey == "" then
        return nil
    end
    local normKey, shortName = Util.NormalizePlayer(playerKey)
    local normLower = normKey:lower()
    local shortLower = shortName:lower()
    local fallback = nil
    for _, info in pairs(bnetByKey) do
        if Actions.IsBNetFriendInSameWoW(info) then
            local charKey, isLocalRealm = Actions.ResolveBNetFriendPlayerKey(info)
            if charKey and charKey:lower() == normLower then
                return info
            end
            if not fallback and isLocalRealm and info.characterName and info.characterName:lower() == shortLower then
                fallback = info
            end
        end
    end
    return fallback
end

---@param bnetKey string
---@param text string
---@param fallbackAccountID? integer
---@param allowLeadingSlash? boolean
---@return boolean sent, string? unsentRemainder
function Actions.SendBNetWhisper(bnetKey, text, fallbackAccountID, allowLeadingSlash)
    local trimmed = Util.Trim(text)
    if trimmed == "" then
        return false
    end
    if not allowLeadingSlash and trimmed:sub(1, 1) == "/" then
        Util.Print("Slash commands must be entered in WoW's default chat box.")
        return false
    end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        Util.Print("Chat messaging is currently restricted during this encounter.")
        return false
    end

    local info = Actions.GetBNetFriendInfo(bnetKey, fallbackAccountID)
    local targetId = (info and info.bnetAccountID) or fallbackAccountID
    if type(targetId) ~= "number" or targetId <= 0 then
        Util.Print("Could not resolve Battle.net friend ID (friend may be offline).")
        return false
    end
    if info and not info.isOnline then
        Util.Print((info.displayName or bnetKey) .. " is currently offline on Battle.net.")
        return false
    end

    local expanded = Util.ExpandChatTokens and Util.ExpandChatTokens(trimmed) or trimmed

    if C_BattleNet and C_BattleNet.SendWhisper then
        local destKey = "BNET:" .. tostring(targetId)
        local chunks = (#expanded > 255 and Util.SplitChatMessage) and Util.SplitChatMessage(expanded, 255) or { expanded }
        local function sendOne(chunkText)
            if not (C_BattleNet and C_BattleNet.SendWhisper) then
                return false
            end
            local ok, sent = pcall(C_BattleNet.SendWhisper, targetId, chunkText)
            return (ok and sent ~= false) and true or false
        end

        if Actions.HasPendingPacedSend and Actions.HasPendingPacedSend(destKey) and Actions.EnqueuePacedChunks and C_Timer and C_Timer.After then
            Actions.EnqueuePacedChunks(destKey, chunks, 1, sendOne)
            return true
        end

        if #chunks == 1 then
            return sendOne(chunks[1])
        end

        local canPace = (#chunks >= 3) and (Actions.EnqueuePacedChunks ~= nil) and (C_Timer ~= nil and C_Timer.After ~= nil)
        local syncLimit = canPace and 2 or #chunks
        local sentCount = 0
        for i = 1, syncLimit do
            if sendOne(chunks[i]) then
                sentCount = sentCount + 1
            else
                break
            end
        end
        if sentCount < syncLimit then
            if sentCount > 0 then
                local remainderParts = {}
                for i = sentCount + 1, #chunks do
                    table.insert(remainderParts, chunks[i])
                end
                Util.Print(string.format("Only sent %d of %d message parts; the remaining text was kept in the input box.", sentCount, #chunks))
                return true, table.concat(remainderParts, " ")
            end
            return false
        end
        if canPace then
            Actions.EnqueuePacedChunks(destKey, chunks, syncLimit + 1, sendOne)
            return true
        end
        return sentCount > 0
    end
    local legacySend = _G["BNSendWhisper"]
    if type(legacySend) == "function" then
        local ok = pcall(legacySend, targetId, expanded)
        if ok then
            return true
        end
    end
    Util.Print("Unable to send Battle.net whisper.")
    return false
end

---Returns true when a Battle.net friend is online in the same WoW client/project.
---@param info? SquawkerBNetFriendInfo
---@return boolean
function Actions.IsBNetFriendInSameWoW(info)
    if not info or not info.isOnline
        or (info.clientProgram ~= "WoW" and info.clientProgram ~= "WoWC")
        or type(info.characterName) ~= "string" or info.characterName == ""
    then
        return false
    end
    local ownProjectID = (type(_G["WOW_PROJECT_ID"]) == "number") and _G["WOW_PROJECT_ID"] or nil
    if ownProjectID and type(info.wowProjectID) == "number" and info.wowProjectID ~= ownProjectID then
        return false
    end
    return true
end

---Resolves a realm-qualified Squawker playerKey for a same-WoW Battle.net friend,
---plus whether the character is on the local realm (eligible for /who).
---@param info? SquawkerBNetFriendInfo
---@return string? playerKey, boolean isLocalRealm
function Actions.ResolveBNetFriendPlayerKey(info)
    if not info or not Actions.IsBNetFriendInSameWoW(info) then
        return nil, false
    end
    local charName = info.characterName --[[@as string]]
    local realm = (type(info.realmName) == "string" and info.realmName ~= "") and info.realmName or nil
    local qualified = (realm and not charName:find("-", 1, true)) and (charName .. "-" .. realm) or charName
    local normKey = Util.NormalizePlayer(qualified)
    if not normKey or normKey == "" then
        return nil, false
    end
    local existing = Store and Store.FindPlayerByName and Store.FindPlayerByName(normKey) or nil
    local isLocalRealm = true
    if realm then
        local localRealm = (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName()) or ""
        local compactFriend = realm:gsub("[%s%-']", ""):lower()
        local compactLocal = tostring(localRealm):gsub("[%s%-']", ""):lower()
        if compactLocal ~= "" and compactFriend ~= "" then
            isLocalRealm = (compactFriend == compactLocal)
        end
    end
    return existing or normKey, isLocalRealm
end

---Returns true when a Battle.net friend's active WoW character is known to be on the opposite faction.
---@param info? SquawkerBNetFriendInfo
---@return boolean
function Actions.IsBNetFriendOppositeFaction(info)
    if not info or type(info.factionName) ~= "string" or info.factionName == "" then
        return false
    end
    local friendFaction = info.factionName
    if friendFaction ~= "Alliance" and friendFaction ~= "Horde" then
        return false
    end
    local selfFaction = UnitFactionGroup and Safe.TryString(UnitFactionGroup, "player") or nil
    if selfFaction ~= "Alliance" and selfFaction ~= "Horde" then
        return false
    end
    return friendFaction ~= selfFaction
end

---Returns whether the current player can invite this Battle.net friend to a party, plus an optional reason when blocked.
---@param info? SquawkerBNetFriendInfo
---@return boolean canInvite, string? reason
function Actions.CanInviteBNetFriend(info)
    if not Actions.IsBNetFriendInSameWoW(info)
        or not info
        or type(info.gameAccountID) ~= "number" or info.gameAccountID <= 0
    then
        return false, "Not online in World of Warcraft"
    end
    if Actions.IsBNetFriendOppositeFaction(info) then
        local crossFactionAllowed = (C_PartyInfo and C_PartyInfo.CanFormCrossFactionParties)
            and Safe.TryBool(C_PartyInfo.CanFormCrossFactionParties)
            or false
        if not crossFactionAllowed then
            return false, "Opposite faction"
        end
    end
    return true, nil
end

---@param bnetKey string
---@param fallbackAccountID? integer
---@return boolean invited
function Actions.InviteBNetFriend(bnetKey, fallbackAccountID)
    local info = Actions.GetBNetFriendInfo(bnetKey, fallbackAccountID)
    local ownProjectID = (type(_G["WOW_PROJECT_ID"]) == "number") and _G["WOW_PROJECT_ID"] or nil
    if not info or not info.isOnline
        or (info.clientProgram ~= "WoW" and info.clientProgram ~= "WoWC")
        or type(info.characterName) ~= "string" or info.characterName == ""
        or type(info.gameAccountID) ~= "number" or info.gameAccountID <= 0
    then
        Util.Print("This Battle.net friend is not currently online in World of Warcraft.")
        return false
    end
    if ownProjectID and type(info.wowProjectID) == "number" and info.wowProjectID ~= ownProjectID then
        Util.Print("This Battle.net friend is playing a different version of World of Warcraft.")
        return false
    end
    local canInvite, reason = Actions.CanInviteBNetFriend(info)
    if not canInvite then
        if reason == "Opposite faction" then
            Util.Print("Cannot invite an opposite-faction character to your party.")
        else
            Util.Print("This Battle.net friend cannot be invited right now.")
        end
        return false
    end
    if C_BattleNet and C_BattleNet.InviteFriend then
        local ok = pcall(C_BattleNet.InviteFriend, info.gameAccountID)
        return ok and true or false
    end
    return false
end

---@param playerKey? string
---@param player? SquawkerPlayer
---@return SquawkerFriendStatus?
function Actions.GetFriendInfo(playerKey, player)
    -- Pure O(1) cache lookup (zero WoW API calls during UI rendering)
    local guid = player and player.guid or nil
    if type(guid) == "string" and guid ~= "" then
        local cached = friendsByGuid[guid]
        if cached then
            return cached
        end
        local bnetOnline = bnetFriendsByGuid[guid]
        if bnetOnline then
            return bnetOnline
        end
    end

    if type(playerKey) == "string" and playerKey ~= "" then
        local byKey = friendsByName[playerKey:lower()]
        if byKey then
            return byKey
        end
        local short = Util.StripRealm(playerKey):lower()
        if friendsByName[short] then
            return friendsByName[short]
        end
    end

    if player and type(player.name) == "string" and player.name ~= "" then
        local byDisplay = friendsByName[player.name:lower()]
        if byDisplay then
            return byDisplay
        end
    end

    -- Persisted or session-remembered Battle.net friend link (survives relogs while BNet friend is offline or on an alt)
    local persistedBNetKey = player and player.bnetKey or nil
    local prevBNet = (type(guid) == "string" and guid ~= "") and knownBNetByGuid[guid] or nil
    local bnetKey = persistedBNetKey or (prevBNet and prevBNet.bnetKey) or nil
    if bnetKey or prevBNet then
        local liveBN = bnetKey and bnetByKey[bnetKey] or nil
        local bnetOnline = (liveBN and liveBN.isOnline) and true or false
        local charOnline = false
        if bnetOnline and liveBN and type(liveBN.characterName) == "string" and liveBN.characterName ~= "" then
            local liveKey, liveIsLocal = Actions.ResolveBNetFriendPlayerKey(liveBN)
            if liveKey and type(playerKey) == "string" and playerKey ~= "" then
                local normTarget = Util.NormalizePlayer(playerKey)
                if normTarget:lower() == liveKey:lower() then
                    charOnline = true
                end
            end
            if not charOnline then
                local pName = (player and player.name) or (type(playerKey) == "string" and Util.StripRealm(playerKey)) or nil
                if pName then
                    local pShort = Util.StripRealm(pName)
                    if liveBN.characterName:lower() == pName:lower()
                        or (liveIsLocal and liveBN.characterName:lower() == pShort:lower())
                    then
                        charOnline = true
                    end
                end
            end
        end
        return {
            isFriend = true,
            isBNet = true,
            online = charOnline,
            bnetOnline = bnetOnline,
            bnetKey = bnetKey,
            bnetCharacter = liveBN and liveBN.characterName or nil,
            note = (liveBN and liveBN.note) or (prevBNet and prevBNet.note) or nil,
            battleTag = (liveBN and liveBN.battleTag) or (player and player.bnetBattleTag) or (prevBNet and prevBNet.battleTag) or nil,
            accountName = (liveBN and liveBN.accountName) or (player and player.bnetAccountName) or (prevBNet and prevBNet.accountName) or nil,
        }
    end

    return nil
end

---@param playerKey? string
---@param player? SquawkerPlayer
---@return SquawkerPlayerPresence
function Actions.GetPlayerPresence(playerKey, player)
    local friendInfo = Actions.GetFriendInfo(playerKey, player)

    -- 1. Active Party / Raid connection state
    local activeParty = Store.GetActiveParty and Store.GetActiveParty() or nil
    if activeParty and type(activeParty.members) == "table" and type(playerKey) == "string" then
        local m = activeParty.members[playerKey]
        if m and not m.left then
            if m.offline then
                return {
                    status = "offline",
                    isLive = true,
                    friendInfo = friendInfo,
                    bnetOnline = friendInfo and friendInfo.bnetOnline or nil,
                    bnetKey = friendInfo and friendInfo.bnetKey or nil,
                    bnetCharacter = friendInfo and friendInfo.bnetCharacter or nil,
                    detail = "Disconnected from group",
                }
            end
            return {
                status = "online",
                isLive = true,
                friendInfo = friendInfo,
                bnetOnline = friendInfo and friendInfo.bnetOnline or nil,
                bnetKey = friendInfo and friendInfo.bnetKey or nil,
                bnetCharacter = friendInfo and friendInfo.bnetCharacter or nil,
            }
        end
    end

    -- 2. In-game Friend or Battle.net Friend (including persisted BNet character link)
    if friendInfo then
        if friendInfo.online then
            return {
                status = "online",
                isLive = true,
                friendInfo = friendInfo,
                bnetOnline = friendInfo.bnetOnline,
                bnetKey = friendInfo.bnetKey,
                bnetCharacter = friendInfo.bnetCharacter,
            }
        end
        local detail = "Offline"
        if friendInfo.isBNet and friendInfo.bnetOnline then
            if friendInfo.bnetCharacter and friendInfo.bnetCharacter ~= "" then
                detail = "Offline · Playing " .. friendInfo.bnetCharacter
            else
                detail = "Offline · Online on Battle.net"
            end
        end
        return {
            status = "offline",
            isLive = true,
            friendInfo = friendInfo,
            bnetOnline = friendInfo.bnetOnline,
            bnetKey = friendInfo.bnetKey,
            bnetCharacter = friendInfo.bnetCharacter,
            detail = detail,
        }
    end

    -- 3. Guild roster online/offline cache
    local guildOnline = nil
    local guid = player and player.guid or nil
    if type(guid) == "string" and guid ~= "" and guildOnlineByGuid[guid] ~= nil then
        guildOnline = guildOnlineByGuid[guid]
    elseif type(playerKey) == "string" and playerKey ~= "" then
        local keyLower = playerKey:lower()
        if guildOnlineByName[keyLower] ~= nil then
            guildOnline = guildOnlineByName[keyLower]
        else
            local shortLower = Util.StripRealm(playerKey):lower()
            if guildOnlineByName[shortLower] ~= nil then
                guildOnline = guildOnlineByName[shortLower]
            end
        end
    end
    if guildOnline == nil and player and type(player.name) == "string" and player.name ~= "" then
        local dispLower = player.name:lower()
        if guildOnlineByName[dispLower] ~= nil then
            guildOnline = guildOnlineByName[dispLower]
        end
    end
    if guildOnline ~= nil then
        return {
            status = guildOnline and "online" or "offline",
            isLive = true,
            isGuild = true,
            detail = guildOnline and "Online (Guild)" or "Offline (Guild)",
        }
    end

    -- 4. Temporary offline signal from a recent /who miss or bounced whisper
    if type(playerKey) == "string" and playerKey ~= "" then
        local markedAt = recentOfflineByKey[playerKey:lower()]
        if markedAt then
            local now = (GetTime and GetTime()) or time()
            if (now - markedAt) <= RECENT_OFFLINE_TTL_SECONDS then
                return {
                    status = "offline",
                    isLive = false,
                    detail = "Not currently online",
                }
            else
                recentOfflineByKey[playerKey:lower()] = nil
            end
        end
    end

    return {
        status = "unknown",
        isLive = false,
    }
end

---@param playerKey? string
---@param player? SquawkerPlayer
---@return boolean
function Actions.IsFriend(playerKey, player)
    return Actions.GetFriendInfo(playerKey, player) ~= nil
end

---@param playerKey? string
---@param guid? string
---@return boolean
function Actions.IsGuildMember(playerKey, guid)
    if type(guid) == "string" and guid ~= "" and guildOnlineByGuid[guid] ~= nil then
        return true
    end
    if type(playerKey) == "string" and playerKey ~= "" then
        local keyLower = playerKey:lower()
        if guildOnlineByName[keyLower] ~= nil then
            return true
        end
    end
    return false
end

local cachedBNetAtlas = nil
local checkedBNetAtlas = false
local bnetMarkupCache = {}
local bnetMarkupCachedFn = nil

---@param size? integer
---@return string
function Actions.GetBNetIconMarkup(size)
    local sz = size or 14
    local getEmbedded = _G["BNet_GetClientEmbeddedAtlas"]
    if getEmbedded ~= bnetMarkupCachedFn then
        bnetMarkupCachedFn = getEmbedded
        bnetMarkupCache = {}
    end
    local cached = bnetMarkupCache[sz]
    if cached then
        return cached
    end
    if type(getEmbedded) == "function" then
        local ok, markup = pcall(getEmbedded, "App", sz, sz)
        if ok and type(markup) == "string" and markup ~= "" then
            bnetMarkupCache[sz] = markup
            return markup
        end
    end
    if not checkedBNetAtlas then
        checkedBNetAtlas = true
        local getBNetAtlas = _G["BNet_GetBattlenetClientAtlas"]
        if type(getBNetAtlas) == "function" then
            local ok, atlas = pcall(getBNetAtlas)
            if ok and type(atlas) == "string" and atlas ~= "" then
                cachedBNetAtlas = atlas
            end
        end
        if not cachedBNetAtlas and C_Texture and C_Texture.GetAtlasExists then
            local candidates = { "Battlenet-ClientIcon-App", "UI-ChatIcon-Battlenet" }
            for i = 1, #candidates do
                local ok, exists = pcall(C_Texture.GetAtlasExists, candidates[i])
                if ok and exists then
                    cachedBNetAtlas = candidates[i]
                    break
                end
            end
        end
    end
    local result
    if cachedBNetAtlas then
        result = string.format("|A:%s:%d:%d:0:0|a", cachedBNetAtlas, sz, sz)
    else
        result = string.format("|TInterface\\ChatFrame\\UI-ChatIcon-Battlenet:%d:%d:0:0|t", sz, sz)
    end
    bnetMarkupCache[sz] = result
    return result
end

---@param info? SquawkerFriendStatus
---@return string
function Actions.FormatFriendTag(info)
    if not info then
        return ""
    end
    if info.isBNet then
        return Actions.GetBNetIconMarkup(14)
    end
    return "|cff55e68a[Friend]|r"
end

---@param info? SquawkerFriendStatus
---@return string
function Actions.FormatFriendPip(info)
    if not info then
        return ""
    end
    if info.isBNet then
        return Actions.GetBNetIconMarkup(13) .. " "
    end
    return "|cff55e68a*|r "
end
