---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store
local Safe = POBCore.Safe

---@class SquawkerAutoThank
local AutoThank = {}
ns.AutoThank = AutoThank

local THANK_COOLDOWN_SECONDS = 60
local THANK_DELAY_MIN_SECONDS = 2.0
local THANK_DELAY_MAX_SECONDS = 4.5
local MAX_TRACKED_GUIDS = 200

---@type table<string, number>
local lastThankedAtByGuid = {}

---@return number
local function pickThankDelay()
    return THANK_DELAY_MIN_SECONDS + (math.random() * (THANK_DELAY_MAX_SECONDS - THANK_DELAY_MIN_SECONDS))
end

---@return number
local function getNow()
    return Safe.TryNumber(GetTime) or (time and time() or 0)
end

---@return boolean
local function canPerformAutoThank()
    if not (Store.GetAutoThankStrangerBuffs and Store.GetAutoThankStrangerBuffs()) then
        return false
    end
    if C_ChatInfo and Safe.TryBool(C_ChatInfo.InChatMessagingLockdown) then
        return false
    end
    if Safe.TryBool(UnitIsDeadOrGhost, "player") then
        return false
    end
    if Safe.TryBool(UnitIsAFK, "player") then
        return false
    end
    return true
end

---@param now number
local function pruneExpiredCooldowns(now)
    local count = 0
    for _ in pairs(lastThankedAtByGuid) do
        count = count + 1
    end
    if count <= MAX_TRACKED_GUIDS then
        return
    end
    for guid, ts in pairs(lastThankedAtByGuid) do
        if (now - ts) >= THANK_COOLDOWN_SECONDS then
            lastThankedAtByGuid[guid] = nil
        end
    end
end

---@param casterGUID string
---@param sourceUnit? string
---@param playerKey string
---@return boolean
local function isInPlayerGroup(casterGUID, sourceUnit, playerKey)
    if sourceUnit then
        if sourceUnit:sub(1, 5) == "party" or sourceUnit:sub(1, 4) == "raid" then
            return true
        end
        if Safe.TryBool(UnitInParty, sourceUnit) or Safe.TryNumber(UnitInRaid, sourceUnit) ~= nil then
            return true
        end
    end

    local inRaid = (IsInRaid and IsInRaid()) and true or false
    local inGroup = inRaid or ((IsInGroup and IsInGroup()) and true or false)
    if not inGroup then
        return false
    end

    if UnitGUID then
        if inRaid then
            local count = Safe.TryNumber(GetNumGroupMembers) or 40
            for i = 1, math.min(40, count) do
                if Safe.TryString(UnitGUID, "raid" .. i) == casterGUID then
                    return true
                end
            end
        else
            for i = 1, 4 do
                if Safe.TryString(UnitGUID, "party" .. i) == casterGUID then
                    return true
                end
            end
        end
    end

    local activeParty = Store.GetActiveParty and Store.GetActiveParty() or nil
    if activeParty and type(activeParty.members) == "table" then
        local m = activeParty.members[playerKey]
        if m and not m.left then
            return true
        end
        for _, member in pairs(activeParty.members) do
            if type(member) == "table" and not member.left and member.guid == casterGUID then
                return true
            end
        end
    end

    return false
end

---@param casterGUID string
---@param sourceUnit? string
---@param playerKey string
---@return boolean
local function isGuildMate(casterGUID, sourceUnit, playerKey)
    if not (IsInGuild and IsInGuild()) then
        return false
    end
    if sourceUnit and Safe.TryBool(UnitIsInMyGuild, sourceUnit) then
        return true
    end
    if ns.Actions and ns.Actions.IsGuildMember and ns.Actions.IsGuildMember(playerKey, casterGUID) then
        return true
    end
    if Safe.TryBool(_G["IsGuildMember"], casterGUID) then
        return true
    end
    return false
end

---@param casterGUID string
---@return boolean
local function isFriendOrIgnored(casterGUID)
    if ns.Actions and ns.Actions.IsFriend then
        ---@diagnostic disable-next-line: missing-fields
        if ns.Actions.IsFriend(nil, { guid = casterGUID }) then
            return true
        end
    end
    if C_FriendList and Safe.TryBool(C_FriendList.IsFriend, casterGUID) then
        return true
    end
    if C_BattleNet then
        local ok, bnInfo = Safe.TryCall(C_BattleNet.GetAccountInfoByGUID, casterGUID)
        if ok and type(bnInfo) == "table" then
            return true
        end
    end
    if C_FriendList and Safe.TryBool(C_FriendList.IsIgnoredByGuid, casterGUID) then
        return true
    end
    return false
end

---@param casterGUID string
---@param sourceUnit? string
---@return string? emoteTarget, string? playerKey
local function resolveCasterIdentity(casterGUID, sourceUnit)
    local rawName, rawRealm = nil, nil

    local okInfo, _, _, _, _, _, infoName, infoRealm = Safe.TryCall(GetPlayerInfoByGUID, casterGUID)
    if okInfo then
        rawName = Util.SafeString(infoName)
        rawRealm = Util.SafeString(infoRealm)
    end

    local unitToken = sourceUnit
    if not rawName then
        if not unitToken then
            unitToken = Safe.TryString(UnitTokenFromGUID, casterGUID)
        end
        if unitToken then
            local okU, uName, uRealm = Safe.TryCall(UnitFullName or UnitName, unitToken)
            if okU then
                rawName = Util.SafeString(uName)
                rawRealm = Util.SafeString(uRealm)
            end
        end
    end

    if not rawName then
        return nil, nil
    end

    local ownRealm = (GetRealmName and Util.SafeString(GetRealmName())) or ""
    local ownCompact = ownRealm:gsub("%s+", "")
    local targetCompact = (rawRealm and rawRealm ~= "") and rawRealm:gsub("%s+", "") or ""

    local fullForKey = (targetCompact ~= "") and (rawName .. "-" .. targetCompact) or rawName
    local playerKey = Util.NormalizePlayer(fullForKey)

    local emoteTarget = rawName
    if targetCompact ~= "" and ownCompact ~= "" and targetCompact:lower() ~= ownCompact:lower() then
        emoteTarget = rawName .. "-" .. targetCompact
    end

    return emoteTarget, playerKey
end

---@param aura table
---@param now number
---@return boolean thanked
local function processAddedAura(aura, now)
    if type(aura) ~= "table" then
        return false
    end

    local auraInstanceID = Util.SafeNumber(aura.auraInstanceID)
    if auraInstanceID and C_Secrets and Safe.TryBool(C_Secrets.ShouldUnitAuraInstanceBeSecret, "player", auraInstanceID) then
        return false
    end

    if Safe.HasAnySecret(aura.isHelpful, aura.isHarmful) then
        return false
    end
    if aura.isHelpful ~= true or aura.isHarmful == true then
        return false
    end

    local sourceUnit = Util.SafeString(aura.sourceUnit)
    if sourceUnit then
        if Safe.TryBool(UnitIsUnit, sourceUnit, "player") or Safe.TryBool(UnitIsUnit, sourceUnit, "pet") then
            return false
        end
        local okPlr, isPlr = Safe.TryCall(UnitIsPlayer, sourceUnit)
        if okPlr and not isPlr then
            return false
        end
    end

    local casterGUID = nil
    if auraInstanceID and C_UnitAuras then
        casterGUID = Safe.TryString(C_UnitAuras.GetAuraCasterGUID, "player", auraInstanceID)
    end
    if not casterGUID and sourceUnit then
        casterGUID = Safe.TryString(UnitGUID, sourceUnit)
    end

    if not casterGUID or casterGUID:sub(1, 7) ~= "Player-" then
        return false
    end

    local selfGUID = Util.GetSelfGUID()
    if selfGUID and casterGUID == selfGUID then
        return false
    end

    local prevAt = lastThankedAtByGuid[casterGUID]
    if prevAt and (now - prevAt) < THANK_COOLDOWN_SECONDS then
        return false
    end

    local emoteTarget, playerKey = resolveCasterIdentity(casterGUID, sourceUnit)
    if not emoteTarget or not playerKey then
        return false
    end

    ---@diagnostic disable-next-line: missing-fields
    if Util.IsSelfPlayer(playerKey, { guid = casterGUID }) then
        return false
    end
    if isInPlayerGroup(casterGUID, sourceUnit, playerKey) then
        return false
    end
    if isGuildMate(casterGUID, sourceUnit, playerKey) then
        return false
    end
    if isFriendOrIgnored(casterGUID) then
        return false
    end

    lastThankedAtByGuid[casterGUID] = now
    pruneExpiredCooldowns(now)

    local function sendThank()
        if not canPerformAutoThank() then
            return
        end
        Safe.TryCall(DoEmote, "THANK", emoteTarget)
    end

    if C_Timer and C_Timer.After then
        C_Timer.After(pickThankDelay(), sendThank)
    else
        sendThank()
    end

    return true
end

---@param unitTarget any
---@param updateInfo any
---@return boolean thanked
function AutoThank.OnUnitAura(unitTarget, updateInfo)
    if Util.HasSecret(unitTarget) or unitTarget ~= "player" then
        return false
    end
    if not canPerformAutoThank() then
        return false
    end
    if type(updateInfo) ~= "table" then
        return false
    end
    if Util.HasSecret(updateInfo.isFullUpdate) or updateInfo.isFullUpdate then
        return false
    end
    if C_Secrets and Safe.TryBool(C_Secrets.ShouldAurasBeSecret) then
        return false
    end

    local added = updateInfo.addedAuras
    if Util.HasSecret(added) or type(added) ~= "table" or #added == 0 then
        return false
    end

    local now = getNow()
    local thankedAny = false
    for i = 1, #added do
        if processAddedAura(added[i], now) then
            thankedAny = true
        end
    end
    return thankedAny
end

function AutoThank.ResetCooldowns()
    lastThankedAtByGuid = {}
end
