---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store

---@type SquawkerActions
local Actions = ns.Actions or {}
ns.Actions = Actions

local safeStr = Util.SafeString
local safeBool = Util.SafeBool
local safeNum = Util.SafeNumber
local normalizeClassToken = Util.NormalizeClassToken

---@class SquawkerFriendRosterEntry
---@field isBNet boolean
---@field key string
---@field displayName string
---@field bnetAccountID? integer
---@field bnetKey? string
---@field battleTag? string
---@field gameAccountID? integer
---@field clientProgram? string
---@field characterName? string
---@field playerKey? string
---@field _sortName? string
---@field guid? string
---@field class? string
---@field level? integer
---@field area? string
---@field realmName? string
---@field richPresence? string
---@field note? string
---@field isOnline boolean
---@field isAFK boolean
---@field isDND boolean
---@field isInWoW boolean
---@field isPinned boolean

local function sortOnlineFriend(a, b)
    if a.isPinned ~= b.isPinned then
        return a.isPinned
    end
    if a.isInWoW ~= b.isInWoW then
        return a.isInWoW
    end
    if a.isBNet ~= b.isBNet then
        return a.isBNet
    end
    return (a._sortName or a.displayName) < (b._sortName or b.displayName)
end

local function sortOfflineFriend(a, b)
    if a.isPinned ~= b.isPinned then
        return a.isPinned
    end
    if a.isBNet ~= b.isBNet then
        return a.isBNet
    end
    return (a._sortName or a.displayName) < (b._sortName or b.displayName)
end

local function sortIgnoreEntry(a, b)
    return (a._sortName or a.name) < (b._sortName or b.name)
end

---@return { online: SquawkerFriendRosterEntry[], offline: SquawkerFriendRosterEntry[], onlineCount: integer, totalCount: integer }
function Actions.GetFriendsRoster()
    ---@type SquawkerFriendRosterEntry[]
    local online = {}
    ---@type SquawkerFriendRosterEntry[]
    local offline = {}

    -- 1. Battle.net friends
    if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendAccountInfo then
        local okNum, numBN = pcall(BNGetNumFriends)
        if okNum and type(numBN) == "number" and numBN > 0 then
            for i = 1, numBN do
                local okInfo, bn = pcall(C_BattleNet.GetFriendAccountInfo, i)
                if okInfo and type(bn) == "table" and type(bn.bnetAccountID) == "number" then
                    local tag = safeStr(bn.battleTag)
                    local accName = safeStr(bn.accountName)
                    local note = safeStr(bn.note)
                    local ga = (type(bn.gameAccountInfo) == "table") and bn.gameAccountInfo or nil
                    local ownProjectID = (type(_G["WOW_PROJECT_ID"]) == "number") and _G["WOW_PROJECT_ID"] or nil
                    if C_BattleNet.GetFriendNumGameAccounts and C_BattleNet.GetFriendGameAccountInfo then
                        local okGA, numGA = pcall(C_BattleNet.GetFriendNumGameAccounts, i)
                        if okGA and type(numGA) == "number" and numGA > 1 then
                            local bestGA = ga
                            local bestScore = -1
                            for gi = 1, numGA do
                                local okSub, subGA = pcall(C_BattleNet.GetFriendGameAccountInfo, i, gi)
                                if okSub and type(subGA) == "table" and safeBool(subGA.isOnline) then
                                    local prog = safeStr(subGA.clientProgram)
                                    local proj = safeNum(subGA.wowProjectID)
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
                    local gameOnline = ga and safeBool(ga.isOnline) or false
                    local isOnline = (not safeBool(bn.appearOffline)) and gameOnline

                    local cleanDisplay = nil
                    if accName and not accName:find("|K", 1, true) then
                        cleanDisplay = accName
                    elseif tag then
                        cleanDisplay = tag:match("^([^#]+)") or tag
                    end

                    local clientProgram = ga and safeStr(ga.clientProgram) or nil
                    local charName = ga and safeStr(ga.characterName) or nil
                    local realmName = ga and (safeStr(ga.realmDisplayName) or safeStr(ga.realmName)) or nil
                    local areaName = ga and safeStr(ga.areaName) or nil
                    local richPresence = ga and safeStr(ga.richPresence) or nil
                    local pGuid = ga and safeStr(ga.playerGuid) or nil
                    local gameAccountID = ga and safeNum(ga.gameAccountID) or nil
                    local wowProjectID = ga and safeNum(ga.wowProjectID) or nil
                    local level = ga and safeNum(ga.characterLevel) or nil
                    local rawClass = ga and safeStr(rawget(ga, "classFilename")) or nil
                    if not rawClass and ga then
                        rawClass = normalizeClassToken(safeStr(ga.className))
                    end

                    local bnetKey = tag and tag:lower() or ("id:" .. tostring(bn.bnetAccountID))
                    local sameFlavor = (not ownProjectID) or (not wowProjectID) or (wowProjectID == ownProjectID)
                    local isInWoW = isOnline and (clientProgram == "WoW" or clientProgram == "WoWC") and sameFlavor
                    local playerKey = nil
                    if charName then
                        local fullChar = (realmName and realmName ~= "") and (charName .. "-" .. realmName:gsub("%s+", "")) or charName
                        playerKey = Util.NormalizePlayer(fullChar)
                    end

                    local entryKey = "bnet:" .. bnetKey
                    ---@type SquawkerFriendRosterEntry
                    local entry = {
                        isBNet = true,
                        key = entryKey,
                        displayName = cleanDisplay or ("Battle.net #" .. tostring(bn.bnetAccountID)),
                        bnetAccountID = bn.bnetAccountID,
                        bnetKey = bnetKey,
                        battleTag = tag,
                        gameAccountID = gameAccountID,
                        clientProgram = clientProgram,
                        characterName = charName,
                        playerKey = playerKey,
                        guid = pGuid,
                        class = rawClass,
                        level = (level and level > 0) and level or nil,
                        area = areaName,
                        realmName = realmName,
                        richPresence = richPresence,
                        note = note,
                        isOnline = isOnline,
                        isAFK = safeBool(bn.isAFK),
                        isDND = safeBool(bn.isDND),
                        isInWoW = isInWoW,
                        isPinned = (Store.IsFriendPinned and Store.IsFriendPinned(entryKey)) and true or false,
                    }
                    if isOnline then
                        table.insert(online, entry)
                    else
                        table.insert(offline, entry)
                    end
                end
            end
        end
    end

    -- 2. Character friends
    if C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex then
        local okNum, num = pcall(C_FriendList.GetNumFriends)
        if okNum and type(num) == "number" and num > 0 then
            for i = 1, num do
                local okInfo, info = pcall(C_FriendList.GetFriendInfoByIndex, i)
                if okInfo and type(info) == "table" then
                    local rawName = safeStr(info.name)
                    if rawName then
                        local normKey, shortName = Util.NormalizePlayer(rawName)
                        local isOnline = safeBool(info.connected)
                        local classToken = normalizeClassToken(safeStr(info.className))
                        local lvl = safeNum(info.level)
                        local entryKey = "char:" .. normKey:lower()
                        ---@type SquawkerFriendRosterEntry
                        local entry = {
                            isBNet = false,
                            key = entryKey,
                            displayName = shortName,
                            playerKey = normKey,
                            guid = safeStr(info.guid),
                            class = classToken,
                            level = (lvl and lvl > 0) and lvl or nil,
                            area = safeStr(info.area),
                            note = safeStr(info.notes),
                            isOnline = isOnline,
                            isAFK = safeBool(info.afk),
                            isDND = safeBool(info.dnd),
                            isInWoW = isOnline,
                            isPinned = (Store.IsFriendPinned and Store.IsFriendPinned(entryKey)) and true or false,
                        }
                        if isOnline then
                            table.insert(online, entry)
                        else
                            table.insert(offline, entry)
                        end
                    end
                end
            end
        end
    end

    for i = 1, #online do
        online[i]._sortName = online[i].displayName:lower()
    end
    for i = 1, #offline do
        offline[i]._sortName = offline[i].displayName:lower()
    end
    table.sort(online, sortOnlineFriend)
    table.sort(offline, sortOfflineFriend)

    return {
        online = online,
        offline = offline,
        onlineCount = #online,
        totalCount = #online + #offline,
    }
end

---@class SquawkerFriendInviteEntry
---@field inviteID integer
---@field accountName string
---@field isBattleTag boolean

---@return SquawkerFriendInviteEntry[]
function Actions.GetFriendInvites()
    ---@type SquawkerFriendInviteEntry[]
    local out = {}
    if not BNGetNumFriendInvites then
        return out
    end
    local okNum, num = pcall(BNGetNumFriendInvites)
    if not okNum or type(num) ~= "number" or num <= 0 then
        return out
    end
    for i = 1, num do
        local inviteID, accountName, isBattleTag
        if C_BattleNet and C_BattleNet.GetFriendInviteInfo then
            local ok, info = pcall(C_BattleNet.GetFriendInviteInfo, i)
            if ok and type(info) == "table" then
                inviteID = safeNum(info.inviteID)
                accountName = safeStr(info.accountName)
                isBattleTag = (accountName ~= nil and accountName:find("#", 1, true) ~= nil)
            end
        elseif BNGetFriendInviteInfo then
            local ok, id, name, isTag = pcall(BNGetFriendInviteInfo, i)
            if ok then
                inviteID = safeNum(id)
                accountName = safeStr(name)
                isBattleTag = safeBool(isTag)
            end
        end
        if inviteID and accountName then
            table.insert(out, {
                inviteID = inviteID,
                accountName = accountName,
                isBattleTag = isBattleTag and true or false,
            })
        end
    end
    return out
end

---@class SquawkerIgnoreEntry
---@field index integer
---@field name string
---@field playerKey string

---@return integer
function Actions.GetIgnoreCount()
    if not (C_FriendList and C_FriendList.GetNumIgnores) then
        return 0
    end
    local okNum, num = pcall(C_FriendList.GetNumIgnores)
    if okNum and type(num) == "number" and num > 0 then
        return num
    end
    return 0
end

---@return SquawkerIgnoreEntry[]
function Actions.GetIgnoreList()
    ---@type SquawkerIgnoreEntry[]
    local out = {}
    if not (C_FriendList and C_FriendList.GetNumIgnores and C_FriendList.GetIgnoreName) then
        return out
    end
    local okNum, num = pcall(C_FriendList.GetNumIgnores)
    if not okNum or type(num) ~= "number" or num <= 0 then
        return out
    end
    for i = 1, num do
        local okName, rawName = pcall(C_FriendList.GetIgnoreName, i)
        local name = okName and safeStr(rawName) or nil
        if name then
            local normKey = Util.NormalizePlayer(name)
            table.insert(out, {
                index = i,
                name = name,
                _sortName = name:lower(),
                playerKey = normKey,
            })
        end
    end
    table.sort(out, sortIgnoreEntry)
    return out
end

---@return "online"|"afk"|"dnd"|"offline" status, string broadcastText, boolean bnetConnected
function Actions.GetSelfPresenceStatus()
    local status = "online"
    local broadcastText = ""
    local bnetConnected = false

    if BNConnected then
        local okConn, conn = pcall(BNConnected)
        bnetConnected = (okConn and conn) and true or false
    end

    if bnetConnected and BNGetInfo then
        -- WoW: Forever BNGetInfo() returns 8 values:
        -- 1:presenceID, 2:battleTag, 3:toonID, 4:customMessage, 5:isAFK, 6:isDND, 7:isRIDEnabled, 8:appearOffline
        local okInfo, _, _, _, customMsg, isAFK, isDND, _, appearOffline = pcall(BNGetInfo)
        if okInfo then
            broadcastText = safeStr(customMsg) or ""
            if safeBool(appearOffline) then
                status = "offline"
            elseif safeBool(isDND) then
                status = "dnd"
            elseif safeBool(isAFK) then
                status = "afk"
            else
                status = "online"
            end
            return status, broadcastText, true
        end
    end

    if UnitIsDND then
        local okDnd, dnd = pcall(UnitIsDND, "player")
        if okDnd and safeBool(dnd) then
            return "dnd", broadcastText, bnetConnected
        end
    end
    if UnitIsAFK then
        local okAfk, afk = pcall(UnitIsAFK, "player")
        if okAfk and safeBool(afk) then
            return "afk", broadcastText, bnetConnected
        end
    end
    return status, broadcastText, bnetConnected
end

---@type { afk: boolean, dnd: boolean, offline: boolean, expiresAt: number }?
local pendingPresenceFlags = nil
local PENDING_PRESENCE_TTL = 4.0

---@param status "online"|"afk"|"dnd"|"offline"
---@return boolean
function Actions.SetSelfPresenceStatus(status)
    local bnetConnected = (BNConnected and BNConnected()) and true or false
    if not bnetConnected or not C_BattleNet then
        if status == "offline" then
            return false
        end
        if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
            return false
        end
        if not (C_ChatInfo and C_ChatInfo.SendChatMessage) then
            return false
        end
        local curInGameAFK = (UnitIsAFK and safeBool(UnitIsAFK("player"))) or false
        local curInGameDND = (UnitIsDND and safeBool(UnitIsDND("player"))) or false
        if status == "afk" then
            if not curInGameAFK then
                return pcall(C_ChatInfo.SendChatMessage, "", "AFK") and true or false
            end
            return true
        elseif status == "dnd" then
            if not curInGameDND then
                return pcall(C_ChatInfo.SendChatMessage, "", "DND") and true or false
            end
            return true
        else
            if curInGameAFK then
                pcall(C_ChatInfo.SendChatMessage, "", "AFK")
            end
            if curInGameDND then
                pcall(C_ChatInfo.SendChatMessage, "", "DND")
            end
            return true
        end
    end

    -- Read current flags so we only send the Battle.net RPCs that actually need to change.
    -- Track in-flight expected flags briefly so rapid toggles (e.g. Appear Offline -> Online
    -- before Battle.net confirms the first call) still send the reversing RPC cleanly.
    local now = (GetTime and GetTime()) or 0
    local curAFK, curDND, curOffline = false, false, false
    if BNConnected and BNConnected() and BNGetInfo then
        local okInfo, _, _, _, _, isAFK, isDND, _, appearOffline = pcall(BNGetInfo)
        if okInfo then
            curAFK = safeBool(isAFK)
            curDND = safeBool(isDND)
            curOffline = safeBool(appearOffline)
        end
    end

    if pendingPresenceFlags then
        if (curAFK == pendingPresenceFlags.afk
            and curDND == pendingPresenceFlags.dnd
            and curOffline == pendingPresenceFlags.offline)
            or now >= pendingPresenceFlags.expiresAt
        then
            pendingPresenceFlags = nil
        else
            curAFK = pendingPresenceFlags.afk
            curDND = pendingPresenceFlags.dnd
            curOffline = pendingPresenceFlags.offline
        end
    end

    local wantAFK, wantDND, wantOffline = curAFK, curDND, curOffline
    local sentOk = false

    if status == "offline" then
        if not C_BattleNet.SetAppearOffline then
            return false
        end
        wantOffline = true
        if not curOffline then
            sentOk = pcall(C_BattleNet.SetAppearOffline, true) and true or false
        else
            sentOk = true
        end
    else
        wantOffline = false
        if curOffline and C_BattleNet.SetAppearOffline then
            pcall(C_BattleNet.SetAppearOffline, false)
        end

        if status == "afk" then
            wantAFK, wantDND = true, false
            if curDND and C_BattleNet.SetDND then
                pcall(C_BattleNet.SetDND, false)
            end
            if C_BattleNet.SetAFK then
                sentOk = (not curAFK) and (pcall(C_BattleNet.SetAFK, true) and true or false) or true
            end
        elseif status == "dnd" then
            wantAFK, wantDND = false, true
            if curAFK and C_BattleNet.SetAFK then
                pcall(C_BattleNet.SetAFK, false)
            end
            if C_BattleNet.SetDND then
                sentOk = (not curDND) and (pcall(C_BattleNet.SetDND, true) and true or false) or true
            end
        else
            wantAFK, wantDND = false, false
            if curAFK and C_BattleNet.SetAFK then
                pcall(C_BattleNet.SetAFK, false)
            end
            if curDND and C_BattleNet.SetDND then
                pcall(C_BattleNet.SetDND, false)
            end
            sentOk = true
        end
    end

    if sentOk then
        pendingPresenceFlags = {
            afk = wantAFK,
            dnd = wantDND,
            offline = wantOffline,
            expiresAt = now + PENDING_PRESENCE_TTL,
        }
    end
    return sentOk
end

---@param message string
---@return boolean
function Actions.SetBroadcastMessage(message)
    if not (C_BattleNet and C_BattleNet.SetCustomMessage) then
        return false
    end
    local text = Util.Trim(tostring(message or ""))
    local ok, res = pcall(C_BattleNet.SetCustomMessage, text)
    return (ok and res ~= false) and true or false
end

---@param input string
---@param note? string
---@return boolean ok, "bnet"|"character"|nil kind
function Actions.AddFriend(input, note)
    local target = Util.Trim(tostring(input or ""))
    if target == "" then
        return false, nil
    end

    if target:find("#", 1, true) or target:find("@", 1, true) then
        if not BNSendFriendInvite then
            Util.Print("Battle.net friend invites are not available.")
            return false, nil
        end
        local ok = pcall(BNSendFriendInvite, target, note and Util.Trim(note) or nil)
        if ok then
            Util.Print("Sent Battle.net friend request to " .. target .. ".")
            return true, "bnet"
        end
        return false, nil
    end

    if not (C_FriendList and C_FriendList.AddFriend) then
        return false, nil
    end
    local cleanNote = (type(note) == "string" and Util.Trim(note) ~= "") and Util.Trim(note) or nil
    local ok = pcall(C_FriendList.AddFriend, target, cleanNote)
    if ok then
        if Actions.RefreshFriendsCache then
            Actions.RefreshFriendsCache()
        end
        return true, "character"
    end
    return false, nil
end

---@param nameOrKey string
---@return boolean
function Actions.RemoveCharacterFriend(nameOrKey)
    if not (C_FriendList and C_FriendList.RemoveFriend) then
        return false
    end
    local target = Util.Trim(tostring(nameOrKey or ""))
    if target == "" then
        return false
    end
    local ok, removed = pcall(C_FriendList.RemoveFriend, target)
    if not (ok and removed) then
        local short = Util.StripRealm(target)
        if short ~= target then
            ok, removed = pcall(C_FriendList.RemoveFriend, short)
        end
    end
    if ok and removed then
        if Actions.RefreshFriendsCache then
            Actions.RefreshFriendsCache()
        end
        return true
    end
    return false
end

---@param bnetAccountID integer
---@return boolean
function Actions.RemoveBNetFriend(bnetAccountID)
    if type(bnetAccountID) ~= "number" or not BNRemoveFriend then
        return false
    end
    local ok = pcall(BNRemoveFriend, bnetAccountID)
    if ok then
        if Actions.RefreshFriendsCache then
            Actions.RefreshFriendsCache()
        end
        return true
    end
    return false
end

---@param nameOrKey string
---@param note string
---@return boolean
function Actions.SetCharacterFriendNote(nameOrKey, note)
    if not (C_FriendList and C_FriendList.SetFriendNotes) then
        return false
    end
    local target = Util.Trim(tostring(nameOrKey or ""))
    if target == "" then
        return false
    end
    local text = Util.Trim(tostring(note or ""))
    local ok, found = pcall(C_FriendList.SetFriendNotes, target, text)
    if not (ok and found) then
        local short = Util.StripRealm(target)
        if short ~= target then
            ok, found = pcall(C_FriendList.SetFriendNotes, short, text)
        end
    end
    if ok and found then
        if Actions.RefreshFriendsCache then
            Actions.RefreshFriendsCache()
        end
        return true
    end
    return false
end

---@param bnetAccountID integer
---@param note string
---@return boolean
function Actions.SetBNetFriendNote(bnetAccountID, note)
    if type(bnetAccountID) ~= "number" or not BNSetFriendNote then
        return false
    end
    local text = Util.Trim(tostring(note or ""))
    local ok = pcall(BNSetFriendNote, bnetAccountID, text)
    if ok then
        if Actions.RefreshFriendsCache then
            Actions.RefreshFriendsCache()
        end
        return true
    end
    return false
end

---@param inviteID integer
---@return boolean
function Actions.AcceptFriendInvite(inviteID)
    if type(inviteID) ~= "number" or not BNAcceptFriendInvite then
        return false
    end
    return pcall(BNAcceptFriendInvite, inviteID) and true or false
end

---@param inviteID integer
---@return boolean
function Actions.DeclineFriendInvite(inviteID)
    if type(inviteID) ~= "number" or not BNDeclineFriendInvite then
        return false
    end
    return pcall(BNDeclineFriendInvite, inviteID) and true or false
end

---@param name string
---@return boolean
function Actions.AddIgnoreByName(name)
    if not (C_FriendList and C_FriendList.AddIgnore) then
        return false
    end
    local target = Util.Trim(tostring(name or ""))
    if target == "" then
        return false
    end
    local ok, added = pcall(C_FriendList.AddIgnore, target)
    return (ok and added) and true or false
end

---@param nameOrIndex string|integer
---@return boolean
function Actions.RemoveIgnore(nameOrIndex)
    if not C_FriendList then
        return false
    end
    if type(nameOrIndex) == "number" and C_FriendList.DelIgnoreByIndex then
        return pcall(C_FriendList.DelIgnoreByIndex, nameOrIndex) and true or false
    end
    if type(nameOrIndex) == "string" and C_FriendList.DelIgnore then
        local target = Util.Trim(nameOrIndex)
        if target == "" then
            return false
        end
        local ok, removed = pcall(C_FriendList.DelIgnore, target)
        if not (ok and removed) then
            local short = Util.StripRealm(target)
            if short ~= target then
                ok, removed = pcall(C_FriendList.DelIgnore, short)
            end
        end
        return (ok and removed) and true or false
    end
    return false
end

---@return integer onlineCount, integer totalCount, integer pendingInvites
function Actions.GetFriendsSummaryCounts()
    local onlineCount = 0
    local totalCount = 0
    local pendingInvites = 0

    if BNGetNumFriends then
        local okBN, bnTotal, bnOnline = pcall(BNGetNumFriends)
        if okBN then
            totalCount = totalCount + (safeNum(bnTotal) or 0)
            onlineCount = onlineCount + (safeNum(bnOnline) or 0)
        end
    end
    if C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetNumOnlineFriends then
        local okT, cTotal = pcall(C_FriendList.GetNumFriends)
        local okO, cOnline = pcall(C_FriendList.GetNumOnlineFriends)
        if okT then
            totalCount = totalCount + (safeNum(cTotal) or 0)
        end
        if okO then
            onlineCount = onlineCount + (safeNum(cOnline) or 0)
        end
    end
    if BNGetNumFriendInvites then
        local okInv, invCount = pcall(BNGetNumFriendInvites)
        if okInv then
            pendingInvites = safeNum(invCount) or 0
        end
    end

    return onlineCount, totalCount, pendingInvites
end

---@param playerKey string
---@param player? SquawkerPlayer
---@return boolean isCharFriend
function Actions.IsCharacterFriend(playerKey, player)
    local info = Actions.GetFriendInfo and Actions.GetFriendInfo(playerKey, player) or nil
    if info and info.isFriend and not info.isBNet then
        return true
    end
    if C_FriendList and C_FriendList.IsFriend and player and type(player.guid) == "string" and player.guid ~= "" then
        local ok, res = pcall(C_FriendList.IsFriend, player.guid)
        if ok and not Util.HasSecret(res) and res then
            return true
        end
    end
    return false
end

-- Keep reference to Store so future hooks can check character-scoped settings if needed
local _ = Store
