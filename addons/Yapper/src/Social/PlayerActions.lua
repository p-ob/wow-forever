---@type string, YapperNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store

---@type YapperActions
local Actions = ns.Actions or {}
ns.Actions = Actions

local WHO_TIMEOUT_SECONDS = 5

---@class YapperPendingWho
---@field playerKey string
---@field shortName string
---@field displayName string
---@field onComplete? fun(found: boolean, info?: WhoInfo)
---@field restoredFriends boolean

---@type YapperPendingWho?
local pendingWho = nil

local function restoreFriendsWhoEvent()
    if pendingWho and not pendingWho.restoredFriends then
        pendingWho.restoredFriends = true
        if FriendsFrame and not InCombatLockdown() then
            FriendsFrame:RegisterEvent("WHO_LIST_UPDATE")
        end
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

---@param playerKey string
---@param player? YapperPlayer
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
---@param player? YapperPlayer
function Actions.WhisperPlayer(playerKey, player)
    local target = (player and player.name) or playerKey
    if ChatFrame_SendTell then
        ChatFrame_SendTell(target)
    end
end

---@param playerKey string
---@param player? YapperPlayer
function Actions.InvitePlayer(playerKey, player)
    local target = (player and player.name) or playerKey
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        C_PartyInfo.InviteUnit(target)
    end
end

---@param playerKey string
---@param player? YapperPlayer
---@return boolean
function Actions.IsIgnored(playerKey, player)
    if not (C_FriendList and C_FriendList.IsIgnored) then
        return false
    end
    local displayName = (player and player.name) or playerKey
    if C_FriendList.IsIgnored(displayName) then
        return true
    end
    if displayName ~= playerKey and C_FriendList.IsIgnored(playerKey) then
        return true
    end
    return false
end

---@param playerKey string
---@param player? YapperPlayer
---@return boolean nowIgnored
function Actions.ToggleIgnore(playerKey, player)
    if not C_FriendList then
        return false
    end
    local displayName = (player and player.name) or playerKey
    if Actions.IsIgnored(playerKey, player) then
        if C_FriendList.DelIgnore then
            if not C_FriendList.DelIgnore(displayName) and displayName ~= playerKey then
                C_FriendList.DelIgnore(playerKey)
            end
        end
        Util.Print("Removed " .. Util.ColorizeName(displayName, player and player.class) .. " from ignore list.")
        return false
    end

    if C_FriendList.AddIgnore then
        C_FriendList.AddIgnore(displayName)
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
---@param player? YapperPlayer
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
    if FriendsFrame and not FriendsFrame:IsShown() and not InCombatLockdown() then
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
        if info and type(info.fullName) == "string" then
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
