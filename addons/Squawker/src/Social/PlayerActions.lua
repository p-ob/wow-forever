---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store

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
    if type(targetGuid) == "string" and targetGuid ~= "" and UnitGUID then
        local uGuid = UnitGUID(unit)
        if not (hasanysecretvalues and hasanysecretvalues(uGuid)) and type(uGuid) == "string" and uGuid == targetGuid then
            return true
        end
    end
    local unitName, unitRealm = UnitName(unit)
    if hasanysecretvalues and hasanysecretvalues(unitName, unitRealm) then
        return false
    end
    if type(unitName) ~= "string" or unitName == "" then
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

    if IsInRaid and IsInRaid() then
        for i = 1, 40 do
            local unit = "raid" .. i
            if unitMatchesPlayer(unit, playerKey, targetShortLower, targetFirstLower, playerGuid) then
                return unit
            end
        end
    elseif IsInGroup and IsInGroup() then
        for i = 1, 4 do
            local unit = "party" .. i
            if unitMatchesPlayer(unit, playerKey, targetShortLower, targetFirstLower, playerGuid) then
                return unit
            end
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
        local guid = UnitGUID and UnitGUID(unit) or nil
        if not Util.HasSecret(guid) and type(guid) == "string" and guid ~= "" and GetPlayerInfoByGUID then
            local ok, _, _, _, _, _, infoName, infoRealm = pcall(GetPlayerInfoByGUID, guid)
            if ok and not Util.HasSecret(infoName, infoRealm) and type(infoName) == "string" and infoName ~= "" then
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

    if IsInRaid and IsInRaid() then
        for i = 1, 40 do
            if unitExactlyMatches("raid" .. i) then
                return "raid" .. i
            end
        end
    elseif IsInGroup and IsInGroup() then
        for i = 1, 4 do
            if unitExactlyMatches("party" .. i) then
                return "party" .. i
            end
        end
    end
    return nil
end

---@param playerKey string
---@return SquawkerPlayer?
function Actions.HydratePlayerInfo(playerKey)
    if type(playerKey) ~= "string" or playerKey == "" then
        return nil
    end
    local p = Store.EnsurePlayer(playerKey)
    if not p then
        return nil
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
                    if cd and not (hasanysecretvalues and hasanysecretvalues(cd.fullName, cd.name)) then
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
            if type(cd.guid) == "string" and cd.guid ~= "" and not (hasanysecretvalues and hasanysecretvalues(cd.guid)) then
                p.guid = p.guid or cd.guid
                if Store.IndexPlayerGuid then Store.IndexPlayerGuid(playerKey, p.guid) end
                Store.ApplyPlayerIdentity(p, Util.GetPlayerInfoFromGUID(cd.guid))
            end
            if type(cd.level) == "number" and cd.level > 0 and not (hasanysecretvalues and hasanysecretvalues(cd.level)) then
                p.level = cd.level
            end
            if not p.class and type(cd.classID) == "number" and C_CreatureInfo and C_CreatureInfo.GetClassInfo then
                local okC, ci = pcall(C_CreatureInfo.GetClassInfo, cd.classID)
                if okC and ci then
                    p.class = ci.classFile
                    p.localizedClass = p.localizedClass or ci.className
                end
            end
            if not p.race and type(cd.raceID) == "number" and C_CreatureInfo and C_CreatureInfo.GetRaceInfo then
                local okR, ri = pcall(C_CreatureInfo.GetRaceInfo, cd.raceID)
                if okR and ri then
                    p.race = ri.clientFileString
                    p.localizedRace = p.localizedRace or ri.raceName
                    p.faction = p.faction or Util.GetFactionFromRace(p.race)
                end
            end
            if not p.sex and type(cd.sex) == "number" and (cd.sex == 2 or cd.sex == 3) then
                p.sex = cd.sex
            end
            if sd and type(sd.currentLocation) == "string" and sd.currentLocation ~= ""
                and not (hasanysecretvalues and hasanysecretvalues(sd.currentLocation))
            then
                p.lastArea = sd.currentLocation
            end
        end
    end

    -- 2. In-game Friends List (C_FriendList.GetFriendInfo)
    if C_FriendList and C_FriendList.GetFriendInfo then
        local ok, fi = pcall(C_FriendList.GetFriendInfo, shortName)
        if ok and type(fi) == "table" and not (hasanysecretvalues and hasanysecretvalues(fi.guid, fi.level, fi.area)) then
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

    -- 3. Live unit token (target/party/raid/mouseover)
    if not p.class or not p.level then
        local unit = Actions.FindUnitToken(playerKey, p.name, p.guid)
        if unit then
            if UnitGUID then
                local uGuid = UnitGUID(unit)
                if not (hasanysecretvalues and hasanysecretvalues(uGuid)) and type(uGuid) == "string" and uGuid ~= "" then
                    p.guid = p.guid or uGuid
                    if Store.IndexPlayerGuid then Store.IndexPlayerGuid(playerKey, p.guid) end
                    Store.ApplyPlayerIdentity(p, Util.GetPlayerInfoFromGUID(uGuid))
                end
            end
            if not p.class and UnitClass then
                local locCls, engCls = UnitClass(unit)
                if not (hasanysecretvalues and hasanysecretvalues(locCls, engCls)) and type(engCls) == "string" and engCls ~= "" then
                    p.class = engCls
                    p.localizedClass = p.localizedClass or locCls
                end
            end
            if not p.level and UnitLevel then
                local lvl = UnitLevel(unit)
                if not (hasanysecretvalues and hasanysecretvalues(lvl)) and type(lvl) == "number" and lvl > 0 then
                    p.level = lvl
                end
            end
        end
    end

    return p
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
    local ok1, res1 = pcall(C_FriendList.IsIgnored, target)
    if ok1 and Util.SafeBool(res1) then
        return true
    end
    if target ~= playerKey then
        local ok2, res2 = pcall(C_FriendList.IsIgnored, playerKey)
        if ok2 and Util.SafeBool(res2) then
            return true
        end
    end
    local displayName = (player and player.name) or nil
    if displayName and displayName ~= target and displayName ~= playerKey then
        local ok3, res3 = pcall(C_FriendList.IsIgnored, displayName)
        if ok3 and Util.SafeBool(res3) then
            return true
        end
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
            local ok1, removed = pcall(C_FriendList.DelIgnore, target)
            if (not ok1 or not Util.SafeBool(removed)) and target ~= playerKey then
                pcall(C_FriendList.DelIgnore, playerKey)
            end
            if (not ok1 or not Util.SafeBool(removed)) and displayName ~= target and displayName ~= playerKey then
                pcall(C_FriendList.DelIgnore, displayName)
            end
        end
        Util.Print("Removed " .. Util.ColorizeName(displayName, player and player.class) .. " from ignore list.")
        return false
    end

    if C_FriendList.AddIgnore then
        pcall(C_FriendList.AddIgnore, target)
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
