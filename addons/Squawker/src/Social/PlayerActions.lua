---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store
local Safe = POBCore.Safe

---@type SquawkerActions
local Actions = ns.Actions or {}
ns.Actions = Actions

local WHO_TIMEOUT_SECONDS = 5

---@class SquawkerPendingWho
---@field playerKey string
---@field shortName string
---@field displayName string
---@field onComplete? fun(found: boolean, info?: WhoInfo)
---@field restoredFriends boolean

---@type SquawkerPendingWho?
local pendingWho = nil
local pendingFriendsWhoRestore = false

local function restoreFriendsWhoEvent()
    if pendingWho and not pendingWho.restoredFriends then
        pendingWho.restoredFriends = true
        if FriendsFrame then
            if InCombatLockdown and InCombatLockdown() then
                pendingFriendsWhoRestore = true
            else
                pendingFriendsWhoRestore = false
                FriendsFrame:RegisterEvent("WHO_LIST_UPDATE")
            end
        end
    end
end

function Actions.RestoreDeferredWhoEvent()
    if not pendingFriendsWhoRestore then
        return
    end
    if FriendsFrame and not (InCombatLockdown and InCombatLockdown()) then
        pendingFriendsWhoRestore = false
        FriendsFrame:RegisterEvent("WHO_LIST_UPDATE")
    end
end

---@param unit UnitToken
---@param targetKey string
---@param targetShortLower string
---@param targetFirstLower? string
---@param targetGuid? string
---@return boolean
local function unitMatchesPlayer(unit, targetKey, targetShortLower, targetFirstLower, targetGuid)
    if not UnitExists or not UnitExists(unit) then
        return false
    end
    if type(targetGuid) == "string" and targetGuid ~= "" and Safe.TryString(UnitGUID, unit) == targetGuid then
        return true
    end
    local okName, unitName, unitRealm = Safe.TryCall(UnitName, unit)
    if not okName or type(unitName) ~= "string" or unitName == "" then
        return false
    end
    local full = (type(unitRealm) == "string" and unitRealm ~= "") and (unitName .. "-" .. unitRealm) or unitName
    local normKey = Util.NormalizePlayer(full)
    if normKey:lower() == targetKey:lower() then
        return true
    end
    local unitLower = unitName:lower()
    if unitLower == targetShortLower then
        return true
    end
    -- WoW: Forever UnitName() often omits surnames (e.g. "Borin" vs "Borin Ironbrook")
    if targetFirstLower and targetFirstLower ~= "" and unitLower == targetFirstLower then
        return true
    end
    return false
end

---@param playerKey string
---@param displayName? string
---@param playerGuid? string
---@return UnitToken?
function Actions.FindUnitToken(playerKey, displayName, playerGuid)
    local targetShortLower = Util.StripRealm(displayName or playerKey):lower()
    local targetFirstLower = targetShortLower:match("^(%S+)")

    local candidates = { "player", "target", "mouseover", "focus" }
    for i = 1, #candidates do
        if unitMatchesPlayer(candidates[i], playerKey, targetShortLower, targetFirstLower, playerGuid) then
            return candidates[i]
        end
    end

    local groupUnits = Util.GetGroupUnitTokens(false)
    for i = 1, #groupUnits do
        if unitMatchesPlayer(groupUnits[i], playerKey, targetShortLower, targetFirstLower, playerGuid) then
            return groupUnits[i]
        end
    end

    return nil
end

---Finds a party/raid unit token whose full identity exactly matches `playerKey`, scanning only group units
---(never target/mouseover/focus). Used for authorization, so short-name or first-name matches are not accepted;
---WoW: Forever surnames are resolved via `GetPlayerInfoByGUID`. Returns nil when names are secret.
---@param playerKey string
---@return UnitToken?
function Actions.FindGroupUnitToken(playerKey)
    if type(playerKey) ~= "string" or playerKey == "" then
        return nil
    end
    local wantLower = Util.NormalizePlayer(playerKey):lower()

    local function unitExactlyMatches(unit)
        if not UnitExists or not UnitExists(unit) then
            return false
        end
        local uName, uRealm = UnitName(unit)
        if Util.HasSecret(uName, uRealm) or type(uName) ~= "string" or uName == "" then
            return false
        end
        local candidates = {}
        local realm = (type(uRealm) == "string" and uRealm ~= "") and uRealm or nil
        table.insert(candidates, realm and (uName .. "-" .. realm) or uName)
        local guid = Safe.TryString(UnitGUID, unit)
        if guid then
            local ok, _, _, _, _, _, infoName, infoRealm = Safe.TryCall(GetPlayerInfoByGUID, guid)
            if ok and type(infoName) == "string" and infoName ~= "" then
                local r = (type(infoRealm) == "string" and infoRealm ~= "") and infoRealm or realm
                table.insert(candidates, r and (infoName .. "-" .. r) or infoName)
            end
        end
        for i = 1, #candidates do
            if Util.NormalizePlayer(candidates[i]):lower() == wantLower then
                return true
            end
        end
        return false
    end

    local groupUnits = Util.GetGroupUnitTokens(false)
    for i = 1, #groupUnits do
        if unitExactlyMatches(groupUnits[i]) then
            return groupUnits[i]
        end
    end
    return nil
end

---@param playerKey string
---@return SquawkerPlayer? player, string? resolvedKey
function Actions.HydratePlayerInfo(playerKey)
    if type(playerKey) ~= "string" or playerKey == "" then
        return nil, nil
    end

    local bn = Actions.FindOnlineBNetFriendByCharacter and Actions.FindOnlineBNetFriendByCharacter(playerKey) or nil
    if bn and type(bn.playerGuid) == "string" and bn.playerGuid ~= "" and Store.ReconcilePlayerByGUID then
        local _, defaultDisplay = Util.NormalizePlayer(playerKey)
        playerKey = Store.ReconcilePlayerByGUID(playerKey, bn.playerGuid, defaultDisplay)
    end

    local p = Store.EnsurePlayer(playerKey)
    if not p then
        return nil, nil
    end

    local shortName = Util.StripRealm(p.name or playerKey)

    -- 1. Recent Allies (C_RecentAllies) — includes level, class, race, guid, currentLocation
    if C_RecentAllies and C_RecentAllies.GetRecentAllyByFullName then
        local ok, ally = pcall(C_RecentAllies.GetRecentAllyByFullName, playerKey)
        if (not ok or not ally) and shortName ~= playerKey then
            ok, ally = pcall(C_RecentAllies.GetRecentAllyByFullName, shortName)
        end
        if (not ok or not ally) and C_RecentAllies.GetRecentAllies then
            local okList, list = pcall(C_RecentAllies.GetRecentAllies)
            if okList and type(list) == "table" then
                local needleKey = playerKey:lower()
                local needleShort = shortName:lower()
                for i = 1, #list do
                    local entry = list[i]
                    local cd = entry and entry.characterData
                    if cd and not Safe.HasAnySecret(cd.fullName, cd.name) then
                        local fn = type(cd.fullName) == "string" and cd.fullName:lower() or ""
                        local nm = type(cd.name) == "string" and cd.name:lower() or ""
                        if fn == needleKey or nm == needleShort then
                            ally = entry
                            break
                        end
                    end
                end
            end
        end
        if ally and type(ally.characterData) == "table" then
            local cd = ally.characterData
            local sd = ally.stateData
            if not Safe.IsSecret(cd.guid) and type(cd.guid) == "string" and cd.guid ~= "" then
                p.guid = p.guid or cd.guid
                if Store.IndexPlayerGuid then Store.IndexPlayerGuid(playerKey, p.guid) end
                Store.ApplyPlayerIdentity(p, Util.GetPlayerInfoFromGUID(cd.guid))
            end
            if not Safe.IsSecret(cd.level) and type(cd.level) == "number" and cd.level > 0 then
                p.level = cd.level
            end
            if not p.class and type(cd.classID) == "number" and C_CreatureInfo then
                local okC, ci = Safe.TryCall(C_CreatureInfo.GetClassInfo, cd.classID)
                if okC and ci then
                    p.class = ci.classFile
                    p.localizedClass = p.localizedClass or ci.className
                end
            end
            if not p.race and type(cd.raceID) == "number" and C_CreatureInfo then
                local okR, ri = Safe.TryCall(C_CreatureInfo.GetRaceInfo, cd.raceID)
                if okR and ri then
                    p.race = ri.clientFileString
                    p.localizedRace = p.localizedRace or ri.raceName
                    p.faction = p.faction or Util.GetFactionFromRace(p.race)
                end
            end
            if not p.sex and type(cd.sex) == "number" and (cd.sex == 2 or cd.sex == 3) then
                p.sex = cd.sex
            end
            if sd and not Safe.IsSecret(sd.currentLocation) and type(sd.currentLocation) == "string" and sd.currentLocation ~= "" then
                p.lastArea = sd.currentLocation
            end
        end
    end

    -- 2. In-game Friends List (C_FriendList.GetFriendInfo)
    if C_FriendList then
        local ok, fi = Safe.TryCall(C_FriendList.GetFriendInfo, shortName)
        if ok and type(fi) == "table" and not Safe.HasAnySecret(fi.guid, fi.level, fi.area) then
            if type(fi.guid) == "string" and fi.guid ~= "" then
                p.guid = p.guid or fi.guid
                if Store.IndexPlayerGuid then Store.IndexPlayerGuid(playerKey, p.guid) end
                Store.ApplyPlayerIdentity(p, Util.GetPlayerInfoFromGUID(fi.guid))
            end
            if type(fi.level) == "number" and fi.level > 0 then
                p.level = fi.level
            end
            if type(fi.area) == "string" and fi.area ~= "" then
                p.lastArea = fi.area
            end
        end
    end

    -- 2b. Online Battle.net friend playing this character in the same WoW flavor
    if bn then
        if type(bn.playerGuid) == "string" and bn.playerGuid ~= "" then
            p.guid = bn.playerGuid
            if Store.IndexPlayerGuid then Store.IndexPlayerGuid(playerKey, p.guid) end
            Store.ApplyPlayerIdentity(p, Util.GetPlayerInfoFromGUID(bn.playerGuid))
        end
        if bn.bnetKey then
            if Store.LinkPlayerRecordToBNet then
                Store.LinkPlayerRecordToBNet(p, bn.bnetKey, bn.battleTag, bn.accountName)
            elseif Store.LinkPlayerToBNet and type(bn.playerGuid) == "string" and bn.playerGuid ~= "" then
                Store.LinkPlayerToBNet(bn.playerGuid, bn.bnetKey, bn.battleTag, bn.accountName)
            end
        end
        if not p.class and type(bn.classFilename) == "string" and bn.classFilename ~= "" then
            p.class = bn.classFilename
        end
        if type(bn.characterLevel) == "number" and bn.characterLevel > 0 then
            p.level = bn.characterLevel
        end
        if type(bn.areaName) == "string" and bn.areaName ~= "" then
            p.lastArea = bn.areaName
        end
    end

    -- 3. Live unit token (target/party/raid/mouseover)
    if not p.class or not p.level then
        local unit = Actions.FindUnitToken(playerKey, p.name, p.guid)
        if unit then
            local uGuid = Safe.TryString(UnitGUID, unit)
            if uGuid then
                p.guid = p.guid or uGuid
                if Store.IndexPlayerGuid then Store.IndexPlayerGuid(playerKey, p.guid) end
                Store.ApplyPlayerIdentity(p, Util.GetPlayerInfoFromGUID(uGuid))
            end
            if not p.class then
                local okC, locCls, engCls = Safe.TryCall(UnitClass, unit)
                if okC and type(engCls) == "string" and engCls ~= "" then
                    p.class = engCls
                    p.localizedClass = p.localizedClass or locCls
                end
            end
            if not p.level then
                local lvl = Safe.TryNumber(UnitLevel, unit)
                if lvl and lvl > 0 then
                    p.level = lvl
                end
            end
        end
    end

    return p, playerKey
end

---@param playerKey string
---@param player? SquawkerPlayer
function Actions.InspectPlayer(playerKey, player)
    local displayName = (player and player.name) or playerKey
    local unit = Actions.FindUnitToken(playerKey, displayName, player and player.guid)

    if unit == "player" then
        if ToggleCharacter then
            ToggleCharacter("PaperDollFrame")
        end
        return
    end

    if not unit then
        Util.Print("Target or stand near " .. Util.ColorizeName(displayName, player and player.class) .. " to inspect their character.")
        return
    end

    if CanInspect and not CanInspect(unit) then
        Util.Print(Util.ColorizeName(displayName, player and player.class) .. " is too far away to inspect.")
        return
    end

    if InspectUnit then
        InspectUnit(unit)
    end
end

---@param playerKey string
---@param player? SquawkerPlayer
function Actions.WhisperPlayer(playerKey, player)
    local target = Util.ResolveTargetName(playerKey, player)
    if ChatFrame_SendTell then
        ChatFrame_SendTell(target)
    end
end

---@param playerKey string
---@param player? SquawkerPlayer
function Actions.InvitePlayer(playerKey, player)
    local target = Util.ResolveTargetName(playerKey, player)
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        pcall(C_PartyInfo.InviteUnit, target)
    end
end

---@param playerKey string
---@param player? SquawkerPlayer
---@return boolean
function Actions.IsIgnored(playerKey, player)
    if not (C_FriendList and C_FriendList.IsIgnored) then
        return false
    end
    local target = Util.ResolveTargetName(playerKey, player)
    if Safe.TryBool(C_FriendList.IsIgnored, target) then
        return true
    end
    if target ~= playerKey and Safe.TryBool(C_FriendList.IsIgnored, playerKey) then
        return true
    end
    local displayName = (player and player.name) or nil
    if displayName and displayName ~= target and displayName ~= playerKey and Safe.TryBool(C_FriendList.IsIgnored, displayName) then
        return true
    end
    return false
end

---@param playerKey string
---@param player? SquawkerPlayer
---@return boolean nowIgnored
function Actions.ToggleIgnore(playerKey, player)
    if not C_FriendList then
        return false
    end
    local displayName = (player and player.name) or playerKey
    local target = Util.ResolveTargetName(playerKey, player)
    if Actions.IsIgnored(playerKey, player) then
        if C_FriendList.DelIgnore then
            local removed = Safe.TryBool(C_FriendList.DelIgnore, target)
            if not removed and target ~= playerKey then
                Safe.TryCall(C_FriendList.DelIgnore, playerKey)
            end
            if not removed and displayName ~= target and displayName ~= playerKey then
                Safe.TryCall(C_FriendList.DelIgnore, displayName)
            end
        end
        Util.Print("Removed " .. Util.ColorizeName(displayName, player and player.class) .. " from ignore list.")
        return false
    end

    if C_FriendList.AddIgnore then
        Safe.TryCall(C_FriendList.AddIgnore, target)
        Util.Print("Added " .. Util.ColorizeName(displayName, player and player.class) .. " to ignore list.")
        return true
    end
    return false
end

---@return boolean
function Actions.IsWhoPending()
    return pendingWho ~= nil
end

---@param playerKey string
---@param player? SquawkerPlayer
---@param onComplete? fun(found: boolean, info?: WhoInfo)
---@return boolean started
function Actions.LookupWho(playerKey, player, onComplete)
    if not (C_FriendList and C_FriendList.SendWho) then
        return false
    end
    if pendingWho then
        Util.Print("A /who lookup is already in progress, please wait a moment.")
        return false
    end

    local displayName = (player and player.name) or playerKey
    local shortName = Util.StripRealm(displayName)

    local suppressedFriends = false
    if FriendsFrame and not FriendsFrame:IsShown() and not (InCombatLockdown and InCombatLockdown()) then
        FriendsFrame:UnregisterEvent("WHO_LIST_UPDATE")
        suppressedFriends = true
    end

    pendingWho = {
        playerKey = playerKey,
        shortName = shortName,
        displayName = displayName,
        onComplete = onComplete,
        restoredFriends = not suppressedFriends,
    }

    if C_FriendList.SetWhoToUi then
        C_FriendList.SetWhoToUi(true)
    end
    C_FriendList.SendWho('n-"' .. shortName .. '"')

    local request = pendingWho
    if C_Timer and C_Timer.After then
        C_Timer.After(WHO_TIMEOUT_SECONDS, function()
            if pendingWho == request then
                restoreFriendsWhoEvent()
                pendingWho = nil
                if request.onComplete then
                    request.onComplete(false, nil)
                end
            end
        end)
    end

    return true
end

function Actions.OnWhoListUpdate()
    if not pendingWho or not C_FriendList then
        return
    end

    local request = pendingWho
    restoreFriendsWhoEvent()
    pendingWho = nil

    local numResults = C_FriendList.GetNumWhoResults and C_FriendList.GetNumWhoResults() or 0
    local needleShort = request.shortName:lower()
    local needleKey = request.playerKey:lower()

    ---@type WhoInfo?
    local matched = nil
    for i = 1, numResults do
        local info = C_FriendList.GetWhoInfo(i)
        if info and not Util.HasSecret(info.fullName, info.level, info.raceStr, info.classStr, info.area, info.filename, info.fullGuildName)
            and type(info.fullName) == "string"
        then
            local fullLower = info.fullName:lower()
            local shortLower = Util.StripRealm(info.fullName):lower()
            if fullLower == needleKey or shortLower == needleShort then
                matched = info
                break
            end
        end
    end

    if matched then
        Actions.ClearPlayerRecentlyOffline(request.playerKey)
        Store.UpdatePlayerWhoInfo(request.playerKey, {
            level = matched.level,
            guild = matched.fullGuildName,
            area = matched.area,
            class = matched.filename,
            localizedClass = matched.classStr,
            localizedRace = matched.raceStr,
            sex = matched.gender,
        })
        if request.onComplete then
            request.onComplete(true, matched)
        end
    else
        Actions.MarkPlayerRecentlyOffline(request.playerKey)
        Util.Print(request.displayName .. " was not found online via /who (offline or opposite faction).")
        if request.onComplete then
            request.onComplete(false, nil)
        end
    end
end
