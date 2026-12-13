---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store

---@class SquawkerAutoThank
local AutoThank = {}
ns.AutoThank = AutoThank

local THANK_COOLDOWN_SECONDS = 60
local THANK_DELAY_SECONDS = 1.0
local MAX_TRACKED_GUIDS = 200

---@type table<string, number>
local lastThankedAtByGuid = {}

---@return number
local function getNow()
    if GetTime then
        local ok, t = pcall(GetTime)
        if ok and not Util.HasSecret(t) and type(t) == "number" then
            return t
        end
    end
    return time and time() or 0
end

---@return boolean
local function canPerformAutoThank()
    if not (Store.GetAutoThankStrangerBuffs and Store.GetAutoThankStrangerBuffs()) then
        return false
    end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
        local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
        if ok and Util.SafeBool(locked) then
            return false
        end
    end
    if UnitIsDeadOrGhost then
        local ok, dead = pcall(UnitIsDeadOrGhost, "player")
        if ok and Util.SafeBool(dead) then
            return false
        end
    end
    if UnitIsAFK then
        local ok, afk = pcall(UnitIsAFK, "player")
        if ok and Util.SafeBool(afk) then
            return false
        end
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
        if UnitInParty then
            local ok, inP = pcall(UnitInParty, sourceUnit)
            if ok and Util.SafeBool(inP) then
                return true
            end
        end
        if UnitInRaid then
            local ok, inR = pcall(UnitInRaid, sourceUnit)
            if ok and Util.SafeBool(inR) then
                return true
            end
        end
    end

    local inRaid = (IsInRaid and IsInRaid()) and true or false
    local inGroup = inRaid or ((IsInGroup and IsInGroup()) and true or false)
    if not inGroup then
        return false
    end

    if UnitGUID then
        if inRaid then
            local count = (GetNumGroupMembers and GetNumGroupMembers()) or 40
            if Util.HasSecret(count) or type(count) ~= "number" then
                count = 40
            end
            for i = 1, math.min(40, count) do
                local ok, uGuid = pcall(UnitGUID, "raid" .. i)
                if ok and Util.SafeString(uGuid) == casterGUID then
                    return true
                end
            end
        else
            for i = 1, 4 do
                local ok, uGuid = pcall(UnitGUID, "party" .. i)
                if ok and Util.SafeString(uGuid) == casterGUID then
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
    if sourceUnit and UnitIsInMyGuild then
        local ok, inGuild = pcall(UnitIsInMyGuild, sourceUnit)
        if ok and Util.SafeBool(inGuild) then
            return true
        end
    end
    if ns.Actions and ns.Actions.IsGuildMember and ns.Actions.IsGuildMember(playerKey, casterGUID) then
        return true
    end
    local isGuildMemberFn = _G["IsGuildMember"]
    if type(isGuildMemberFn) == "function" then
        local ok, inGuild = pcall(isGuildMemberFn, casterGUID)
        if ok and Util.SafeBool(inGuild) then
            return true
        end
    end
    return false
end

---@param casterGUID string
---@param playerKey string
---@param shortName string
---@return boolean
local function isFriendOrIgnored(casterGUID, playerKey, shortName)
    if ns.Actions and ns.Actions.IsFriend then
        ---@diagnostic disable-next-line: missing-fields
        if ns.Actions.IsFriend(playerKey, { guid = casterGUID, name = shortName }) then
            return true
        end
    end
    if C_FriendList and C_FriendList.IsFriend then
        local ok, isF = pcall(C_FriendList.IsFriend, casterGUID)
        if ok and Util.SafeBool(isF) then
            return true
        end
    end
    if C_BattleNet and C_BattleNet.GetAccountInfoByGUID then
        local ok, bnInfo = pcall(C_BattleNet.GetAccountInfoByGUID, casterGUID)
        if ok and not Util.HasSecret(bnInfo) and type(bnInfo) == "table" then
            return true
        end
    end
    if C_FriendList and C_FriendList.IsIgnoredByGuid then
        local ok, isIgn = pcall(C_FriendList.IsIgnoredByGuid, casterGUID)
        if ok and Util.SafeBool(isIgn) then
            return true
        end
    end
    return false
end

---@param casterGUID string
---@param sourceUnit? string
---@return string? emoteTarget, string? playerKey, string? shortName
local function resolveCasterIdentity(casterGUID, sourceUnit)
    local rawName, rawRealm = nil, nil

    if GetPlayerInfoByGUID then
        local ok, _, _, _, _, _, infoName, infoRealm = pcall(GetPlayerInfoByGUID, casterGUID)
        if ok then
            rawName = Util.SafeString(infoName)
            rawRealm = Util.SafeString(infoRealm)
        end
    end

    local unitToken = sourceUnit
    if not rawName then
        if not unitToken and UnitTokenFromGUID then
            local ok, tok = pcall(UnitTokenFromGUID, casterGUID)
            if ok then
                unitToken = Util.SafeString(tok)
            end
        end
        if unitToken and UnitFullName then
            local ok, uName, uRealm = pcall(UnitFullName, unitToken)
            if ok then
                rawName = Util.SafeString(uName)
                rawRealm = Util.SafeString(uRealm)
            end
        elseif unitToken and UnitName then
            local ok, uName, uRealm = pcall(UnitName, unitToken)
            if ok then
                rawName = Util.SafeString(uName)
                rawRealm = Util.SafeString(uRealm)
            end
        end
    end

    if not rawName then
        return nil, nil, nil
    end

    local ownRealm = (GetRealmName and Util.SafeString(GetRealmName())) or ""
    local ownCompact = ownRealm:gsub("%s+", "")
    local targetCompact = (rawRealm and rawRealm ~= "") and rawRealm:gsub("%s+", "") or ""

    local fullForKey = (targetCompact ~= "") and (rawName .. "-" .. targetCompact) or rawName
    local playerKey, shortName = Util.NormalizePlayer(fullForKey)

    local emoteTarget = rawName
    if targetCompact ~= "" and ownCompact ~= "" and targetCompact:lower() ~= ownCompact:lower() then
        emoteTarget = rawName .. "-" .. targetCompact
    end

    return emoteTarget, playerKey, shortName
end

---@param aura table
---@param now number
---@return boolean thanked
local function processAddedAura(aura, now)
    if type(aura) ~= "table" then
        return false
    end

    local auraInstanceID = Util.SafeNumber(aura.auraInstanceID)
    if auraInstanceID and C_Secrets and C_Secrets.ShouldUnitAuraInstanceBeSecret then
        local okSec, isSec = pcall(C_Secrets.ShouldUnitAuraInstanceBeSecret, "player", auraInstanceID)
        if okSec and Util.SafeBool(isSec) then
            return false
        end
    end

    if Util.HasSecret(aura.isHelpful, aura.isHarmful, aura.isFromPlayerOrPlayerPet) then
        return false
    end
    if aura.isHelpful ~= true or aura.isHarmful == true or aura.isFromPlayerOrPlayerPet == true then
        return false
    end

    local sourceUnit = Util.SafeString(aura.sourceUnit)
    if sourceUnit then
        if UnitIsUnit then
            local okSelf, isSelf = pcall(UnitIsUnit, sourceUnit, "player")
            if okSelf and Util.SafeBool(isSelf) then
                return false
            end
            local okPet, isPet = pcall(UnitIsUnit, sourceUnit, "pet")
            if okPet and Util.SafeBool(isPet) then
                return false
            end
        end
        if UnitIsPlayer then
            local okPlr, isPlr = pcall(UnitIsPlayer, sourceUnit)
            if okPlr and not Util.SafeBool(isPlr) then
                return false
            end
        end
    end

    local casterGUID = nil
    if auraInstanceID and C_UnitAuras and C_UnitAuras.GetAuraCasterGUID then
        local okGuid, g = pcall(C_UnitAuras.GetAuraCasterGUID, "player", auraInstanceID)
        if okGuid then
            casterGUID = Util.SafeString(g)
        end
    end
    if not casterGUID and sourceUnit and UnitGUID then
        local okGuid, g = pcall(UnitGUID, sourceUnit)
        if okGuid then
            casterGUID = Util.SafeString(g)
        end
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

    local emoteTarget, playerKey, shortName = resolveCasterIdentity(casterGUID, sourceUnit)
    if not emoteTarget or not playerKey or not shortName then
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
    if isFriendOrIgnored(casterGUID, playerKey, shortName) then
        return false
    end

    lastThankedAtByGuid[casterGUID] = now
    pruneExpiredCooldowns(now)

    local function sendThank()
        if not canPerformAutoThank() then
            return
        end
        if DoEmote then
            pcall(DoEmote, "THANK", emoteTarget)
        end
    end

    if C_Timer and C_Timer.After then
        C_Timer.After(THANK_DELAY_SECONDS, sendThank)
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
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local okSec, isSec = pcall(C_Secrets.ShouldAurasBeSecret)
        if okSec and Util.SafeBool(isSec) then
            return false
        end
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
