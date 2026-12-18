---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store
local Safe = POBCore.Safe

---@class SquawkerAutoThank
local AutoThank = {}
ns.AutoThank = AutoThank

local THANK_COOLDOWN_SECONDS = 60
local RECIPROCAL_BUFF_WINDOW_SECONDS = 15
local PENDING_CAST_TTL_SECONDS = 10
local RESURRECT_TTL_SECONDS = 65
local THANK_DELAY_MIN_SECONDS = 2.0
local THANK_DELAY_MAX_SECONDS = 4.5
local MAX_TRACKED_GUIDS = 200
local CANDIDATE_TARGET_UNITS = { "target", "mouseover", "pet" }
local HEAL_COMBAT_TEXT_TYPES = {
    HEAL = true,
    HEAL_CRIT = true,
    PERIODIC_HEAL = true,
    PERIODIC_HEAL_CRIT = true,
}

---@type table<string, number>
local lastThankedAtByGuid = {}
---@type table<string, number>
local lastThankedAtByKey = {}
---@type table<string, { targetKey: string, targetGuid?: string, sentAt: number }>
local pendingOutgoingBuffs = {}
---@type table<string, number>
local recentBuffedByGuid = {}
---@type table<string, number>
local recentBuffedByKey = {}
---@type { emoteTarget: string, playerKey: string, guid?: string, receivedAt: number }?
local pendingResurrect = nil

---@return number
local function pickThankDelay()
    return THANK_DELAY_MIN_SECONDS + (math.random() * (THANK_DELAY_MAX_SECONDS - THANK_DELAY_MIN_SECONDS))
end

---@return number
local function getNow()
    return Safe.TryNumber(GetTime) or (time and time() or 0)
end

---@param allowDead? boolean
---@return boolean
local function canPerformAutoThank(allowDead)
    if not (Store.GetAutoThankStrangerBuffs and Store.GetAutoThankStrangerBuffs()) then
        return false
    end
    if C_ChatInfo and Safe.TryBool(C_ChatInfo.InChatMessagingLockdown) then
        return false
    end
    if not allowDead and Safe.TryBool(UnitIsDeadOrGhost, "player") then
        return false
    end
    if Safe.TryBool(UnitIsAFK, "player") then
        return false
    end
    return true
end

---@param tbl table<string, number>
---@param now number
---@param ttlSeconds number
local function pruneTimestampMap(tbl, now, ttlSeconds)
    local count = 0
    for _ in pairs(tbl) do
        count = count + 1
    end
    if count <= MAX_TRACKED_GUIDS then
        return
    end
    for k, ts in pairs(tbl) do
        if (now - ts) >= ttlSeconds then
            tbl[k] = nil
        end
    end
end

---@param now number
local function prunePendingCasts(now)
    for castGUID, entry in pairs(pendingOutgoingBuffs) do
        if (now - entry.sentAt) >= PENDING_CAST_TTL_SECONDS then
            pendingOutgoingBuffs[castGUID] = nil
        end
    end
end

---@param targetKeyLower string
---@return string? targetGuid, boolean isKnownNonPlayer
local function resolveTargetUnitGuid(targetKeyLower)
    local matchedNonPlayer = false
    for i = 1, #CANDIDATE_TARGET_UNITS do
        local unit = CANDIDATE_TARGET_UNITS[i]
        local okName, uName, uRealm = Safe.TryCall(UnitFullName or UnitName, unit)
        local cleanName = okName and Util.SafeString(uName) or nil
        if cleanName then
            local cleanRealm = Util.SafeString(uRealm)
            local full = (cleanRealm and cleanRealm ~= "") and (cleanName .. "-" .. cleanRealm:gsub("%s+", "")) or cleanName
            local unitKey = Util.NormalizePlayer(full)
            if unitKey and unitKey:lower() == targetKeyLower then
                local okPlr, isPlr = Safe.TryCall(UnitIsPlayer, unit)
                local guid = UnitGUID and Safe.TryString(UnitGUID, unit) or nil
                local isNonPlayerGuid = (guid ~= nil and guid ~= "" and guid:sub(1, 7) ~= "Player-")
                if (okPlr and not isPlr) or isNonPlayerGuid then
                    matchedNonPlayer = true
                elseif guid and guid:sub(1, 7) == "Player-" then
                    return guid, false
                end
            end
        end
    end
    return nil, matchedNonPlayer
end

---@param casterGUID string
---@param playerKey string
---@param now number
---@return boolean
local function wasRecentlyBuffedBySelf(casterGUID, playerKey, now)
    if casterGUID then
        local guidAt = recentBuffedByGuid[casterGUID]
        if guidAt and (now - guidAt) < RECIPROCAL_BUFF_WINDOW_SECONDS then
            return true
        end
    end
    if type(playerKey) == "string" and playerKey ~= "" then
        local keyAt = recentBuffedByKey[playerKey:lower()]
        if keyAt and (now - keyAt) < RECIPROCAL_BUFF_WINDOW_SECONDS then
            return true
        end
    end
    return false
end

---@param unit string
---@param casterGUID? string
---@param keyLower? string
---@param shortLower? string
---@return boolean
local function matchesGroupUnit(unit, casterGUID, keyLower, shortLower)
    if casterGUID and UnitGUID and Safe.TryString(UnitGUID, unit) == casterGUID then
        return true
    end
    if keyLower and (UnitFullName or UnitName) then
        local okU, uName, uRealm = Safe.TryCall(UnitFullName or UnitName, unit)
        local cleanName = okU and Util.SafeString(uName) or nil
        if cleanName then
            local cleanRealm = Util.SafeString(uRealm)
            local full = (cleanRealm and cleanRealm ~= "") and (cleanName .. "-" .. cleanRealm:gsub("%s+", "")) or cleanName
            local uKey, uShort = Util.NormalizePlayer(full)
            if uKey:lower() == keyLower or (shortLower and uShort:lower() == shortLower) then
                return true
            end
        end
    end
    return false
end

---@param casterGUID? string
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

    if casterGUID and C_PartyInfo and C_PartyInfo.IsGUIDInGroup and Safe.TryBool(C_PartyInfo.IsGUIDInGroup, casterGUID) then
        return true
    end

    local inRaid = (IsInRaid and IsInRaid()) and true or false
    local inGroup = inRaid or ((IsInGroup and IsInGroup()) and true or false)
    if not inGroup then
        return false
    end

    local keyLower = (type(playerKey) == "string" and playerKey ~= "") and playerKey:lower() or nil

    -- Pass an explicit party category when supported so Store.GetActiveParty stops at the tail active thread
    -- instead of scanning archived parties.
    local activeCat = nil
    if IsInGroup and Util.GetPartyCategories then
        local homeCat, instCat = Util.GetPartyCategories()
        if not IsInGroup(999) then
            activeCat = IsInGroup(instCat) and instCat or homeCat
        end
    end
    local activeParty = Store.GetActiveParty and Store.GetActiveParty(activeCat) or nil
    if activeParty and type(activeParty.members) == "table" then
        local m = activeParty.members[playerKey]
        if m and not m.left then
            return true
        end
        for mKey, member in pairs(activeParty.members) do
            if type(member) == "table" and not member.left then
                if casterGUID and member.guid == casterGUID then
                    return true
                end
                if keyLower and type(mKey) == "string" and mKey:lower() == keyLower then
                    return true
                end
            end
        end
    end

    local _, shortName = Util.NormalizePlayer(playerKey)
    local shortLower = (type(shortName) == "string" and shortName ~= "") and shortName:lower() or nil

    if inRaid then
        local count = Safe.TryNumber(GetNumGroupMembers) or 40
        for i = 1, math.min(40, count) do
            if matchesGroupUnit("raid" .. i, casterGUID, keyLower, shortLower) then
                return true
            end
        end
    else
        for i = 1, 4 do
            if matchesGroupUnit("party" .. i, casterGUID, keyLower, shortLower) then
                return true
            end
        end
    end

    return false
end

---@param casterGUID? string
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
    if casterGUID and Safe.TryBool(_G["IsGuildMember"], casterGUID) then
        return true
    end
    return false
end

---@param casterGUID? string
---@param playerKey? string
---@return boolean
local function isFriendOrIgnored(casterGUID, playerKey)
    if ns.Actions and ns.Actions.IsFriend then
        if casterGUID then
            ---@diagnostic disable-next-line: missing-fields
            if ns.Actions.IsFriend(nil, { guid = casterGUID }) then
                return true
            end
        elseif playerKey then
            local storedPlayer = Store.GetPlayer and Store.GetPlayer(playerKey) or nil
            if ns.Actions.IsFriend(playerKey, storedPlayer) then
                return true
            end
        end
    end
    if casterGUID and C_FriendList and Safe.TryBool(C_FriendList.IsFriend, casterGUID) then
        return true
    end
    if casterGUID and C_BattleNet then
        local ok, bnInfo = Safe.TryCall(C_BattleNet.GetAccountInfoByGUID, casterGUID)
        if ok and type(bnInfo) == "table" then
            return true
        end
    end
    if casterGUID and C_FriendList and Safe.TryBool(C_FriendList.IsIgnoredByGuid, casterGUID) then
        return true
    end
    if type(playerKey) == "string" and playerKey ~= "" and C_FriendList and C_FriendList.IsIgnored then
        if Safe.TryBool(C_FriendList.IsIgnored, playerKey) then
            return true
        end
        local _, shortName = Util.NormalizePlayer(playerKey)
        if shortName and shortName ~= playerKey and Safe.TryBool(C_FriendList.IsIgnored, shortName) then
            return true
        end
    end
    return false
end

---@param casterGUID? string
---@param playerKey string
---@param now number
---@return boolean
local function isOnThankCooldown(casterGUID, playerKey, now)
    if casterGUID then
        local prevAt = lastThankedAtByGuid[casterGUID]
        if prevAt and (now - prevAt) < THANK_COOLDOWN_SECONDS then
            return true
        end
    end
    if type(playerKey) == "string" and playerKey ~= "" then
        local prevKeyAt = lastThankedAtByKey[playerKey:lower()]
        if prevKeyAt and (now - prevKeyAt) < THANK_COOLDOWN_SECONDS then
            return true
        end
    end
    return false
end

---@param casterGUID? string
---@param playerKey string
---@param now number
local function recordThankCooldown(casterGUID, playerKey, now)
    if casterGUID then
        lastThankedAtByGuid[casterGUID] = now
        pruneTimestampMap(lastThankedAtByGuid, now, THANK_COOLDOWN_SECONDS)
    end
    if type(playerKey) == "string" and playerKey ~= "" then
        lastThankedAtByKey[playerKey:lower()] = now
        pruneTimestampMap(lastThankedAtByKey, now, THANK_COOLDOWN_SECONDS)
    end
end

---@param emoteTarget string
local function scheduleThankEmote(emoteTarget)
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
end

---@param rawName any
---@return string? emoteTarget, string? playerKey, string? guid
local function resolveNameIdentity(rawName)
    local clean = Util.SafeString(rawName)
    if not clean then
        return nil, nil, nil
    end
    clean = Util.Trim(clean)
    if clean == "" then
        return nil, nil, nil
    end

    local dashPos = clean:find("-", 1, true)
    local namePart = dashPos and clean:sub(1, dashPos - 1) or clean
    local realmPart = dashPos and clean:sub(dashPos + 1) or ""
    if namePart == "" then
        return nil, nil, nil
    end

    local targetCompact = (realmPart ~= "") and realmPart:gsub("%s+", "") or ""
    local fullForKey = (targetCompact ~= "") and (namePart .. "-" .. targetCompact) or namePart
    local playerKey = Util.NormalizePlayer(fullForKey)
    if type(playerKey) ~= "string" or playerKey == "" then
        return nil, nil, nil
    end

    if Util.IsSelfPlayer(playerKey) then
        return nil, nil, nil
    end

    local guid, isKnownNonPlayer = resolveTargetUnitGuid(playerKey:lower())
    if isKnownNonPlayer then
        return nil, nil, nil
    end

    local emoteTarget = namePart
    if targetCompact ~= "" then
        local ownRealm = (GetRealmName and Util.SafeString(GetRealmName())) or ""
        local ownCompact = (ownRealm ~= "") and ownRealm:gsub("%s+", "") or ""
        if ownCompact ~= "" and targetCompact:lower() ~= ownCompact:lower() then
            emoteTarget = namePart .. "-" .. targetCompact
        end
    end

    return emoteTarget, playerKey, guid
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

    local targetCompact = (rawRealm and rawRealm ~= "") and rawRealm:gsub("%s+", "") or ""
    local fullForKey = (targetCompact ~= "") and (rawName .. "-" .. targetCompact) or rawName
    local playerKey = Util.NormalizePlayer(fullForKey)

    local emoteTarget = rawName
    if targetCompact ~= "" then
        local ownRealm = (GetRealmName and Util.SafeString(GetRealmName())) or ""
        local ownCompact = (ownRealm ~= "") and ownRealm:gsub("%s+", "") or ""
        if ownCompact ~= "" and targetCompact:lower() ~= ownCompact:lower() then
            emoteTarget = rawName .. "-" .. targetCompact
        end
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

    if isOnThankCooldown(casterGUID, "", now) then
        return false
    end

    local emoteTarget, playerKey = resolveCasterIdentity(casterGUID, sourceUnit)
    if not emoteTarget or not playerKey then
        return false
    end

    if isOnThankCooldown(casterGUID, playerKey, now) then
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
    if isFriendOrIgnored(casterGUID, playerKey) then
        return false
    end
    if wasRecentlyBuffedBySelf(casterGUID, playerKey, now) then
        return false
    end

    recordThankCooldown(casterGUID, playerKey, now)
    scheduleThankEmote(emoteTarget)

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

---@param unitTarget any
---@param target any
---@param castGUID any
---@param spellID any
---@return boolean tracked
function AutoThank.OnUnitSpellcastSent(unitTarget, target, castGUID, spellID)
    if Safe.HasAnySecret(unitTarget, target, castGUID, spellID) then
        return false
    end
    if unitTarget ~= "player" then
        return false
    end
    if not (Store.GetAutoThankStrangerBuffs and Store.GetAutoThankStrangerBuffs()) then
        return false
    end
    if type(target) ~= "string" or target == "" or type(castGUID) ~= "string" or castGUID == "" then
        return false
    end
    if C_Spell and C_Spell.IsSpellHelpful and type(spellID) == "number" then
        local okHelpful, isHelpful = Safe.TryCall(C_Spell.IsSpellHelpful, spellID)
        if okHelpful and isHelpful == false then
            return false
        end
    end

    local targetKey = Util.NormalizePlayer(target)
    if type(targetKey) ~= "string" or targetKey == "" then
        return false
    end
    if Util.IsSelfPlayer(targetKey) then
        return false
    end

    local now = getNow()
    prunePendingCasts(now)

    local targetKeyLower = targetKey:lower()
    local targetGuid, isKnownNonPlayer = resolveTargetUnitGuid(targetKeyLower)
    if isKnownNonPlayer then
        return false
    end
    pendingOutgoingBuffs[castGUID] = {
        targetKey = targetKeyLower,
        targetGuid = targetGuid,
        sentAt = now,
    }
    return true
end

---@param unitTarget any
---@param castGUID any
---@return boolean recorded
function AutoThank.OnUnitSpellcastSucceeded(unitTarget, castGUID)
    if Safe.HasAnySecret(unitTarget, castGUID) then
        return false
    end
    if unitTarget ~= "player" or type(castGUID) ~= "string" or castGUID == "" then
        return false
    end
    local pending = pendingOutgoingBuffs[castGUID]
    if not pending then
        return false
    end
    pendingOutgoingBuffs[castGUID] = nil

    local now = getNow()
    if pending.targetGuid then
        recentBuffedByGuid[pending.targetGuid] = now
        pruneTimestampMap(recentBuffedByGuid, now, RECIPROCAL_BUFF_WINDOW_SECONDS)
    end
    if pending.targetKey then
        recentBuffedByKey[pending.targetKey] = now
        pruneTimestampMap(recentBuffedByKey, now, RECIPROCAL_BUFF_WINDOW_SECONDS)
    end
    return true
end

---@param unitTarget any
---@param castGUID any
function AutoThank.OnUnitSpellcastFailed(unitTarget, castGUID)
    if Safe.HasAnySecret(unitTarget, castGUID) then
        return
    end
    if unitTarget ~= "player" or type(castGUID) ~= "string" or castGUID == "" then
        return
    end
    pendingOutgoingBuffs[castGUID] = nil
end

---@param inviter any
---@return boolean tracked
function AutoThank.OnResurrectRequest(inviter)
    pendingResurrect = nil
    if not canPerformAutoThank(true) then
        return false
    end
    local emoteTarget, playerKey, guid = resolveNameIdentity(inviter)
    if not emoteTarget or not playerKey then
        return false
    end
    local selfInfo = guid and { guid = guid } or nil
    ---@diagnostic disable-next-line: missing-fields
    if Util.IsSelfPlayer(playerKey, selfInfo) then
        return false
    end
    if isInPlayerGroup(guid, nil, playerKey) then
        return false
    end
    if isGuildMate(guid, nil, playerKey) then
        return false
    end
    if isFriendOrIgnored(guid, playerKey) then
        return false
    end

    pendingResurrect = {
        emoteTarget = emoteTarget,
        playerKey = playerKey,
        guid = guid,
        receivedAt = getNow(),
    }
    return true
end

---@return boolean thanked
function AutoThank.OnPlayerAlive()
    local pending = pendingResurrect
    if not pending then
        return false
    end
    if Safe.TryBool(UnitIsDeadOrGhost, "player") then
        return false
    end
    pendingResurrect = nil

    local now = getNow()
    if (now - pending.receivedAt) > RESURRECT_TTL_SECONDS then
        return false
    end
    if not canPerformAutoThank() then
        return false
    end
    if isOnThankCooldown(pending.guid, pending.playerKey, now) then
        return false
    end

    recordThankCooldown(pending.guid, pending.playerKey, now)
    scheduleThankEmote(pending.emoteTarget)
    return true
end

---@param combatTextType any
---@return boolean thanked
function AutoThank.OnCombatTextUpdate(combatTextType)
    if Util.HasSecret(combatTextType) or type(combatTextType) ~= "string" then
        return false
    end
    if not HEAL_COMBAT_TEXT_TYPES[combatTextType] then
        return false
    end
    if not canPerformAutoThank() then
        return false
    end

    local getInfo = (C_CombatText and C_CombatText.GetCurrentEventInfo) or _G["GetCurrentCombatTextEventInfo"]
    if type(getInfo) ~= "function" then
        return false
    end
    local ok, casterName = Safe.TryCall(getInfo)
    if not ok then
        return false
    end

    local emoteTarget, playerKey, guid = resolveNameIdentity(casterName)
    if not emoteTarget or not playerKey then
        return false
    end

    local now = getNow()
    if isOnThankCooldown(guid, playerKey, now) then
        return false
    end

    local selfInfo = guid and { guid = guid } or nil
    ---@diagnostic disable-next-line: missing-fields
    if Util.IsSelfPlayer(playerKey, selfInfo) then
        return false
    end
    if isInPlayerGroup(guid, nil, playerKey) then
        return false
    end
    if isGuildMate(guid, nil, playerKey) then
        return false
    end
    if isFriendOrIgnored(guid, playerKey) then
        return false
    end

    recordThankCooldown(guid, playerKey, now)
    scheduleThankEmote(emoteTarget)
    return true
end

function AutoThank.ResetCooldowns()
    lastThankedAtByGuid = {}
    lastThankedAtByKey = {}
    pendingOutgoingBuffs = {}
    recentBuffedByGuid = {}
    recentBuffedByKey = {}
    pendingResurrect = nil
end
