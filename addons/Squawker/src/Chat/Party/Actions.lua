---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store
local Safe = POBCore.Safe

---@type SquawkerActions
local Actions = ns.Actions or {}
ns.Actions = Actions

local LOOT_METHOD_LABELS = {
    [0] = "Free for All",
    [1] = "Round Robin",
    [2] = "Master Looter",
    [3] = "Group Loot",
    [4] = "Need Before Greed",
    [5] = "Personal Loot",
}

local LOOT_THRESHOLD_INFO = {
    [2] = { label = "Uncommon+", hex = "1eff00" },
    [3] = { label = "Rare+", hex = "0070dd" },
    [4] = { label = "Epic+", hex = "a335ee" },
    [5] = { label = "Legendary", hex = "ff8000" },
}

---@param category? integer
---@return boolean
function Actions.IsSelfGroupLeader(category)
    if UnitIsGroupLeader then
        if type(category) == "number" then
            return Util.SafeBool(UnitIsGroupLeader("player", category))
        end
        return Util.SafeBool(UnitIsGroupLeader("player"))
    end
    return false
end

---@param category? integer
---@return boolean
function Actions.CanManageGroup(category)
    if Actions.IsSelfGroupLeader(category) then
        return true
    end
    local inRaid = false
    if IsInRaid then
        if type(category) == "number" then
            inRaid = IsInRaid(category) and true or false
        else
            inRaid = IsInRaid() and true or false
        end
    end
    if not inRaid then
        return false
    end
    if type(category) == "number" then
        -- UnitIsGroupAssistant only accepts a unit token (no partyCategory), so check the
        -- category's active party snapshot first and only fall back when that category is active.
        local active = Store and Store.GetActiveParty and Store.GetActiveParty(category) or nil
        if active and type(active.members) == "table" then
            for mKey, member in pairs(active.members) do
                if type(member) == "table" and not member.left then
                    local mp = Store.GetPlayer and Store.GetPlayer(mKey) or nil
                    if Util.IsSelfPlayer(mKey, mp) then
                        return member.isAssistant and true or false
                    end
                end
            end
        end
        local homeCat = _G["LE_PARTY_CATEGORY_HOME"] or 1
        local instCat = _G["LE_PARTY_CATEGORY_INSTANCE"] or 2
        local otherCat = (category == instCat) and homeCat or instCat
        local otherActive = (IsInGroup and IsInGroup(otherCat)) and true or false
        if otherActive then
            return false
        end
    end
    if UnitIsGroupAssistant then
        return Util.SafeBool(UnitIsGroupAssistant("player"))
    end
    return false
end

---@param partyID? integer
---@param raidID? integer
---@return string?
local function resolveMasterLooterName(partyID, raidID)
    local unit = nil
    if type(raidID) == "number" and raidID >= 1 then
        unit = "raid" .. raidID
    elseif partyID == 0 then
        unit = "player"
    elseif type(partyID) == "number" and partyID >= 1 then
        unit = "party" .. partyID
    end
    if not unit then
        return nil
    end
    return Safe.TryString(UnitName, unit)
end

---@return integer methodId, string methodLabel, integer thresholdId, string thresholdLabel, string thresholdHex, string? masterLooterName
function Actions.GetPartyLootSettings()
    local methodId = 3
    local masterLooterName = nil
    if C_PartyInfo then
        local ok, m, mlPartyID, mlRaidID = Safe.TryCall(C_PartyInfo.GetLootMethod)
        if ok and type(m) == "number" then
            methodId = m
            if methodId == 2 then
                masterLooterName = resolveMasterLooterName(mlPartyID, mlRaidID)
            end
        end
    end
    local thresholdId = 2
    local t = Safe.TryNumber(_G["GetLootThreshold"])
    if t and LOOT_THRESHOLD_INFO[t] then
        thresholdId = t
    end
    local tInfo = LOOT_THRESHOLD_INFO[thresholdId] or LOOT_THRESHOLD_INFO[2]
    return methodId, LOOT_METHOD_LABELS[methodId] or "Group Loot", thresholdId, tInfo.label, tInfo.hex, masterLooterName
end

---@return string? badge, boolean isRisky
function Actions.FormatLootWarningBadge()
    if not ((IsInRaid and IsInRaid()) or (IsInGroup and IsInGroup())) then
        return nil, false
    end
    local methodId, _, _, _, _, mlName = Actions.GetPartyLootSettings()
    if methodId == 2 then
        local who = mlName and (": " .. mlName) or ""
        return "|cffff4d4d[MASTER LOOT" .. who .. "]|r", true
    elseif methodId == 0 then
        return "|cffffb84d[FREE FOR ALL]|r", true
    end
    return nil, false
end

---@type string?
local lastLootAlertSig = nil
---@type boolean
local lastLootWasRisky = false

function Actions.ResetPartyLootAlert()
    lastLootAlertSig = nil
    lastLootWasRisky = false
end

---@param isChangeEvent? boolean
---@return boolean alerted
function Actions.CheckPartyLootAlert(isChangeEvent)
    if not ((IsInRaid and IsInRaid()) or (IsInGroup and IsInGroup())) then
        Actions.ResetPartyLootAlert()
        return false
    end

    local methodId, methodLabel, thresholdId, threshLabel, threshHex, mlName = Actions.GetPartyLootSettings()
    local isRisky = (methodId == 2 or methodId == 0)
    local active = ns.Store and ns.Store.GetActiveParty and ns.Store.GetActiveParty() or nil
    local groupId = (active and active.id) or "live"
    local sig = string.format("%s:%d:%d:%s", groupId, methodId, thresholdId, mlName or "")

    if sig == lastLootAlertSig then
        return false
    end
    local wasRisky = lastLootWasRisky
    lastLootAlertSig = sig
    lastLootWasRisky = isRisky

    if isRisky then
        local who = (methodId == 2 and mlName) and (" (" .. mlName .. ")") or ""
        local verb = isChangeEvent and "Loot changed to " or "Group loot is set to "
        local colorHex = (methodId == 2) and "ff4d4d" or "ffb84d"
        local chatLine = string.format(
            "|cff%s%s%s%s|r |cff8c96a6(|r|cff%s%s|r|cff8c96a6)|r",
            colorHex,
            verb,
            methodLabel,
            who,
            threshHex,
            threshLabel
        )
        if ns.Store and ns.Store.RecordPartySystemMessage then
            ns.Store.RecordPartySystemMessage(chatLine, "LootAlert")
        end
        if UIErrorsFrame and UIErrorsFrame.AddMessage then
            local plain = string.format("Squawker: %s%s%s (%s)", verb, methodLabel, who, threshLabel)
            if methodId == 2 then
                ---@diagnostic disable-next-line: redundant-parameter
                UIErrorsFrame:AddMessage(plain, 1.0, 0.30, 0.30)
            else
                ---@diagnostic disable-next-line: redundant-parameter
                UIErrorsFrame:AddMessage(plain, 1.0, 0.72, 0.30)
            end
        end
        if PlaySound then
            local sk = _G["SOUNDKIT"]
            local kit = (type(sk) == "table" and sk.RAID_WARNING) or 8959
            pcall(PlaySound, kit, "Master")
        end
        return true
    elseif isChangeEvent and wasRisky then
        local chatLine = string.format(
            "|cff40ff40Loot changed back to %s|r |cff8c96a6(|r|cff%s%s|r|cff8c96a6)|r",
            methodLabel,
            threshHex,
            threshLabel
        )
        if ns.Store and ns.Store.RecordPartySystemMessage then
            ns.Store.RecordPartySystemMessage(chatLine, "LootAlert")
        end
        return true
    end

    return false
end

---@return { id: integer, label: string }[]
function Actions.GetAvailableLootMethodOptions()
    local out = {}
    if C_PartyInfo and C_PartyInfo.GetAvailableLootMethods then
        local ok, methods = pcall(C_PartyInfo.GetAvailableLootMethods)
        if ok and type(methods) == "table" and #methods > 0 then
            for i = 1, #methods do
                local id = methods[i]
                if type(id) == "number" and LOOT_METHOD_LABELS[id] then
                    table.insert(out, { id = id, label = LOOT_METHOD_LABELS[id] })
                end
            end
            if #out > 0 then
                return out
            end
        end
    end
    local defaults = { 3, 0, 1, 2, 4 }
    for i = 1, #defaults do
        local id = defaults[i]
        table.insert(out, { id = id, label = LOOT_METHOD_LABELS[id] })
    end
    return out
end

---@param methodId integer
---@param lootMasterName? string
---@return boolean
function Actions.SetPartyLootMethod(methodId, lootMasterName)
    if not Actions.IsSelfGroupLeader() then
        Util.Print("Only the group leader can change the loot method.")
        return false
    end
    if not (C_PartyInfo and C_PartyInfo.SetLootMethod) then
        return false
    end
    local master = lootMasterName
    if methodId == 2 and (type(master) ~= "string" or master == "") then
        local selfName = nil
        if UnitName then
            selfName = UnitName("player")
        end
        if not Util.HasSecret(selfName) and type(selfName) == "string" and selfName ~= "" then
            master = selfName
        end
    end
    local ok, res = pcall(C_PartyInfo.SetLootMethod, methodId, master)
    return ok and (res ~= false)
end

---@param threshold integer
---@return boolean
function Actions.SetPartyLootThreshold(threshold)
    if not Actions.IsSelfGroupLeader() then
        Util.Print("Only the group leader can change the loot threshold.")
        return false
    end
    local setThresh = _G["SetLootThreshold"]
    if type(setThresh) == "function" then
        local ok = pcall(setThresh, threshold)
        return ok and true or false
    end
    return false
end

---Resolves a live party/raid unit's full target string (preserving WoW: Forever surnames via
---`GetPlayerInfoByGUID` / `UnitFullName` since `UnitName` often returns first-name-only).
---@param unit UnitToken
---@param uGuid? string
---@return string? targetStr, string? shortName
local function resolveLiveGroupUnitTarget(unit, uGuid)
    local rawName, rawRealm = nil, nil
    if type(uGuid) == "string" and uGuid ~= "" and GetPlayerInfoByGUID then
        local okInfo, _, _, _, _, _, infoName, infoRealm = Safe.TryCall(GetPlayerInfoByGUID, uGuid)
        if okInfo then
            rawName = Util.SafeString(infoName)
            rawRealm = Util.SafeString(infoRealm)
        end
    end
    if not rawName and UnitFullName then
        local okF, fName, fRealm = Safe.TryCall(UnitFullName, unit)
        if okF then
            rawName = Util.SafeString(fName)
            rawRealm = Util.SafeString(fRealm)
        end
    end
    if not rawName and UnitName then
        local okN, nName, nRealm = Safe.TryCall(UnitName, unit)
        if okN then
            rawName = Util.SafeString(nName)
            rawRealm = Util.SafeString(nRealm)
        end
    end
    if not rawName or rawName == "" then
        return nil, nil
    end

    local ownRealm = (GetRealmName and Util.SafeString(GetRealmName())) or ""
    local ownCompact = ownRealm:gsub("%s+", "")
    local targetCompact = (type(rawRealm) == "string" and rawRealm ~= "") and rawRealm:gsub("%s+", "") or ""
    if targetCompact ~= "" and (ownCompact == "" or targetCompact:lower() ~= ownCompact:lower()) then
        return rawName .. "-" .. targetCompact, rawName
    end
    return rawName, rawName
end

---@type fun(memberKey: string, memberName?: string, memberGuid?: string): string?
local resolveStrictGroupMemberTarget

---@param memberKey string
---@param memberName? string
---@param memberGuid? string
---@param category? integer
---@return boolean
function Actions.PromoteMemberToLeader(memberKey, memberName, memberGuid, category)
    if not Actions.IsSelfGroupLeader(category) then
        Util.Print("Only the group leader can promote a new leader.")
        return false
    end
    local target = resolveStrictGroupMemberTarget(memberKey, memberName, memberGuid)
    if type(target) ~= "string" or target == "" then
        Util.Print("Could not resolve live group member: " .. (memberName or memberKey) .. ".")
        return false
    end
    if C_PartyInfo and C_PartyInfo.PromoteToLeader then
        local ok = pcall(C_PartyInfo.PromoteToLeader, target, true)
        return ok and true or false
    end
    local legacyPromote = _G["PromoteToLeader"]
    if type(legacyPromote) == "function" then
        local ok = pcall(legacyPromote, target, true)
        return ok and true or false
    end
    return false
end

---@param memberKey string
---@param memberName? string
---@param memberGuid? string
---@param promote boolean
---@param category? integer
---@return boolean
function Actions.SetMemberAssistant(memberKey, memberName, memberGuid, promote, category)
    local inRaid = false
    if IsInRaid then
        if type(category) == "number" then
            inRaid = IsInRaid(category) and true or false
        else
            inRaid = IsInRaid() and true or false
        end
    end
    if not Actions.IsSelfGroupLeader(category) or not inRaid then
        return false
    end
    local target = resolveStrictGroupMemberTarget(memberKey, memberName, memberGuid)
    if type(target) ~= "string" or target == "" then
        Util.Print("Could not resolve live group member: " .. (memberName or memberKey) .. ".")
        return false
    end
    if promote and C_PartyInfo and C_PartyInfo.PromoteToAssistant then
        local ok = pcall(C_PartyInfo.PromoteToAssistant, target, true)
        return ok and true or false
    elseif (not promote) and C_PartyInfo and C_PartyInfo.DemoteAssistant then
        local ok = pcall(C_PartyInfo.DemoteAssistant, target, true)
        return ok and true or false
    end
    return false
end

---@param memberKey string
---@param memberName? string
---@param memberGuid? string
---@param markerIndex integer 0 to clear, 1..8 for Star..Skull
---@return boolean
function Actions.SetMemberRaidMarker(memberKey, memberName, memberGuid, markerIndex)
    if not Actions.CanManageGroup() or not SetRaidTarget then
        return false
    end
    local unit = Actions.FindUnitToken(memberKey, memberName, memberGuid)
    if not unit then
        Util.Print("Could not resolve live group unit for " .. (memberName or memberKey) .. ".")
        return false
    end
    local ok = pcall(SetRaidTarget, unit, markerIndex)
    return ok and true or false
end

---Strictly resolves a live group member's uninvite target name from party/raid roster tokens only.
---Matches by GUID first, or by unambiguous normalized full name, rejecting mismatched GUIDs and ambiguous short names.
---@param memberKey string
---@param memberName? string
---@param memberGuid? string
---@return string? targetName
resolveStrictGroupMemberTarget = function(memberKey, memberName, memberGuid)
    local normKey = (Util.NormalizePlayer and type(memberKey) == "string" and memberKey ~= "")
        and Util.NormalizePlayer(memberKey)
        or (type(memberKey) == "string" and memberKey or nil)
    local normKeyLower = normKey and normKey:lower() or nil
    local hasExplicitRealm = (type(memberKey) == "string" and memberKey:find("-", 1, true) ~= nil)
    local shortNameLower = nil
    if not hasExplicitRealm then
        local rawShort = (type(memberName) == "string" and memberName ~= "") and memberName or memberKey
        if type(rawShort) == "string" and rawShort ~= "" then
            shortNameLower = (Util.StripRealm and Util.StripRealm(rawShort) or rawShort):lower()
        end
    end

    local hasGuid = (type(memberGuid) == "string" and memberGuid ~= "")
    local units = Util.GetGroupUnitTokens(false)
    if #units == 0 then
        return nil
    end

    ---@type string[]
    local nameCandidates = {}
    for i = 1, #units do
        local u = units[i]
        if UnitExists and UnitExists(u) then
            local uGuid = UnitGUID and UnitGUID(u) or nil
            local guidReadable = (not Util.HasSecret(uGuid)) and type(uGuid) == "string" and uGuid ~= ""
            local targetStr, fullShortName = resolveLiveGroupUnitTarget(u, guidReadable and uGuid or nil)

            if hasGuid and guidReadable and uGuid == memberGuid then
                return targetStr or memberKey
            end

            if targetStr and (not hasGuid or not guidReadable) then
                local uNorm = Util.NormalizePlayer and Util.NormalizePlayer(targetStr) or targetStr
                local uNormLower = type(uNorm) == "string" and uNorm:lower() or nil
                if normKeyLower and uNormLower and uNormLower == normKeyLower then
                    table.insert(nameCandidates, targetStr)
                elseif shortNameLower and type(fullShortName) == "string" and fullShortName:lower() == shortNameLower then
                    table.insert(nameCandidates, targetStr)
                end
            end
        end
    end

    if #nameCandidates == 1 then
        return nameCandidates[1]
    end
    return nil
end

---@param memberKey string
---@param memberName? string
---@param memberGuid? string
---@param reason? string
---@param category? integer
---@return boolean
function Actions.UninviteMember(memberKey, memberName, memberGuid, reason, category)
    if not Actions.CanManageGroup(category) then
        Util.Print("Only the group leader or raid assistant can remove group members.")
        return false
    end
    local mp = Store and Store.GetPlayer and Store.GetPlayer(memberKey) or nil
    if Util.IsSelfPlayer(memberKey, mp or (memberGuid and { guid = memberGuid } or nil)) then
        return false
    end
    local target = resolveStrictGroupMemberTarget(memberKey, memberName, memberGuid)
    if type(target) ~= "string" or target == "" then
        Util.Print("Could not resolve live group member: " .. (memberName or memberKey) .. ".")
        return false
    end
    if C_PartyInfo and C_PartyInfo.UninviteUnit then
        local ok, err
        if type(reason) == "string" and reason ~= "" then
            ok, err = pcall(C_PartyInfo.UninviteUnit, target, reason, true)
        else
            ok, err = pcall(C_PartyInfo.UninviteUnit, target, nil, true)
        end
        if not ok and err then
            Util.Print("Could not remove " .. target .. ": " .. tostring(err))
        end
        return ok and true or false
    end
    local legacyUninvite = _G["UninviteUnit"]
    if type(legacyUninvite) == "function" then
        local ok, err
        if type(reason) == "string" and reason ~= "" then
            ok, err = pcall(legacyUninvite, target, reason, true)
        else
            ok, err = pcall(legacyUninvite, target, nil, true)
        end
        if not ok and err then
            Util.Print("Could not remove " .. target .. ": " .. tostring(err))
        end
        return ok and true or false
    end
    return false
end

function Actions.DoReadyCheck()
    if not Actions.CanManageGroup() then
        Util.Print("Only the group leader or raid assistant can start a ready check.")
        return false
    end
    if C_PartyInfo and C_PartyInfo.DoReadyCheck then
        local ok = pcall(C_PartyInfo.DoReadyCheck)
        return ok and true or false
    end
    return false
end

function Actions.DoRolePoll()
    if not Actions.CanManageGroup() then
        Util.Print("Only the group leader or raid assistant can start a role poll.")
        return false
    end
    local initiate = _G["InitiateRolePoll"]
    if type(initiate) == "function" then
        local ok = pcall(initiate)
        return ok and true or false
    end
    return false
end

---@param seconds integer
function Actions.DoPullCountdown(seconds)
    if not Actions.CanManageGroup() then
        Util.Print("Only the group leader or raid assistant can start a pull timer.")
        return false
    end
    if C_PartyInfo and C_PartyInfo.DoCountdown then
        local ok = pcall(C_PartyInfo.DoCountdown, seconds)
        return ok and true or false
    end
    return false
end

function Actions.ToggleRaidConversion()
    if not Actions.IsSelfGroupLeader() or not C_PartyInfo then
        return false
    end
    local inRaid = (IsInRaid and IsInRaid()) and true or false
    if inRaid and C_PartyInfo.ConvertToParty then
        local ok = pcall(C_PartyInfo.ConvertToParty)
        return ok and true or false
    elseif (not inRaid) and C_PartyInfo.ConvertToRaid then
        local ok = pcall(C_PartyInfo.ConvertToRaid)
        return ok and true or false
    end
    return false
end

function Actions.ResetAllInstances()
    if not Actions.IsSelfGroupLeader() and IsInGroup and IsInGroup() then
        Util.Print("Only the group leader can reset instances.")
        return false
    end
    if IsInInstance and IsInInstance() then
        Util.Print("Leave the instance before resetting instances.")
        return false
    end
    if ResetInstances then
        local ok = pcall(ResetInstances)
        if ok then
            Util.Print("Requested instance reset.")
            return true
        end
    end
    return false
end

---@param category? integer
---@return integer?
local function resolveLeaveCategory(category)
    local homeCat, instCat = Util.GetPartyCategories()
    if category == homeCat or category == instCat then
        return category
    end
    if C_PartyInfo and type(C_PartyInfo.GetActiveCategories) == "function" then
        local ok, cats = pcall(C_PartyInfo.GetActiveCategories)
        if ok and type(cats) == "table" then
            local hasHome, hasInst = false, false
            for i = 1, #cats do
                local c = cats[i]
                if not Util.HasSecret(c) then
                    if c == instCat then
                        hasInst = true
                    elseif c == homeCat then
                        hasHome = true
                    end
                end
            end
            if hasInst then
                return instCat
            elseif hasHome then
                return homeCat
            end
        end
    end
    if IsInGroup then
        local inInst = IsInGroup(instCat) and true or false
        local inHome = IsInGroup(homeCat) and true or false
        if inInst and inHome and IsInGroup(999) then
            return homeCat
        end
        if inInst then
            return instCat
        elseif inHome then
            return homeCat
        end
    end
    return nil
end

---@param category? integer
---@return boolean
function Actions.LeaveGroup(category)
    if C_PartyInfo and C_PartyInfo.LeaveParty then
        local targetCat = resolveLeaveCategory(category)
        local ok
        if targetCat ~= nil then
            ok = pcall(C_PartyInfo.LeaveParty, targetCat)
        else
            ok = pcall(C_PartyInfo.LeaveParty)
        end
        return ok and true or false
    end
    return false
end

---@param reason? integer
function Actions.HandleLeavePartyConfirmation(reason)
    if Util.HasSecret(reason) then
        return
    end
    -- Blizzard's UIParent displays StaticPopup ("CONFIRM_LEAVE_INSTANCE_PARTY" / "CONFIRM_LEAVE_PARTY")
    -- when LEAVE_PARTY_CONFIRMATION fires; surface a brief hint if StaticPopup is not visible.
    local popupVisible = _G["StaticPopup_Visible"]
    local hasPopup = type(popupVisible) == "function"
        and (popupVisible("CONFIRM_LEAVE_INSTANCE_PARTY") or popupVisible("CONFIRM_LEAVE_PARTY"))
    if not hasPopup then
        Util.Print("Leaving this group requires confirmation in Blizzard's dialog.")
    end
end

---@param role "TANK"|"HEALER"|"DAMAGER"|"NONE"
---@param memberKey? string
---@param memberName? string
---@param memberGuid? string
---@return boolean
function Actions.SetPartyRole(role, memberKey, memberName, memberGuid)
    if not (IsInGroup and IsInGroup()) then
        return false
    end
    local setRole = _G["UnitSetRole"]
    if type(setRole) ~= "function" then
        return false
    end
    if role ~= "TANK" and role ~= "HEALER" and role ~= "DAMAGER" and role ~= "NONE" then
        return false
    end
    local unit = "player"
    if memberKey then
        local mp = Store and Store.GetPlayer and Store.GetPlayer(memberKey) or nil
        if not Util.IsSelfPlayer(memberKey, mp or (memberGuid and { guid = memberGuid } or nil)) then
            if not Actions.CanManageGroup() then
                return false
            end
            unit = Actions.FindUnitToken(memberKey, memberName, memberGuid)
            if not unit then
                return false
            end
        end
    end
    local ok, res = pcall(setRole, unit, role)
    return (ok and res ~= false) and true or false
end

---@param party? SquawkerPartyThread
---@return SquawkerPartyMember[]
function Actions.GetReinviteCandidates(party)
    if not party or type(party.members) ~= "table" then
        return {}
    end
    local activeParty = Store and Store.GetActiveParty and Store.GetActiveParty() or nil
    local inActiveByKey = {}
    local inActiveByGuid = {}
    if activeParty and activeParty.active and type(activeParty.members) == "table" then
        for k, am in pairs(activeParty.members) do
            if not am.left then
                inActiveByKey[k:lower()] = true
                if am.guid and am.guid ~= "" then
                    inActiveByGuid[am.guid] = true
                end
            end
        end
    end

    ---@type SquawkerPartyMember[]
    local out = {}
    for key, m in pairs(party.members) do
        local mp = Store and Store.GetPlayer and Store.GetPlayer(key) or nil
        local isSelf = Util.IsSelfPlayer(key, mp or m)
        local alreadyInGroup = inActiveByKey[key:lower()] or (m.guid and inActiveByGuid[m.guid])
        if not isSelf and not alreadyInGroup then
            table.insert(out, m)
        end
    end
    table.sort(out, function(a, b)
        return (a.name or a.key or ""):lower() < (b.name or b.key or ""):lower()
    end)
    return out
end

local lastReinviteAt = 0
local lastQuestShareAt = 0
local REINVITE_COOLDOWN_SEC = 10
local QUEST_SHARE_COOLDOWN_SEC = 4
local INVITE_STAGGER_SEC = 0.25
local QUEST_SHARE_STAGGER_SEC = 0.60
local QUEST_SHARE_SETTLE_SEC = 0.80
local QUEST_SHARE_RETRY_DELAY_SEC = 2.50
local QUEST_SHARE_MAX_RETRIES = 2
local MAX_QUEST_SHARE_BATCH = 35

local shareSessionToken = 0
---@type { token: integer, queue: SquawkerShareableQuest[], index: integer, pushedInPass: SquawkerShareableQuest[], retryQueue: SquawkerShareableQuest[], retrySeen: table<number, boolean>, retriesLeft: integer, prevSelected?: number }?
local shareSession = nil

---@param msg string
---@return boolean
local function isQuestPushBusyMessage(msg)
    if type(msg) ~= "string" or msg == "" then
        return false
    end
    local tmpl = _G["ERR_QUEST_PUSH_BUSY_S"]
    if type(tmpl) == "string" and tmpl ~= "" then
        local pat = "^" .. tmpl:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", ".+") .. "$"
        if msg:match(pat) then
            return true
        end
    end
    return msg:lower():find("is busy", 1, true) ~= nil
end

---@param party? SquawkerPartyThread
---@return integer invitedCount
function Actions.ReinvitePartyMembers(party)
    local now = (GetTime and GetTime()) or (time and time()) or 0
    if lastReinviteAt > 0 and (now - lastReinviteAt) < REINVITE_COOLDOWN_SEC then
        Util.Print("Please wait a few seconds before sending party invites again.")
        return 0
    end
    local candidates = Actions.GetReinviteCandidates(party)
    if #candidates == 0 then
        Util.Print("No past party members available to re-invite.")
        return 0
    end
    if not Actions.InvitePlayer then
        return 0
    end
    lastReinviteAt = now

    local title = (party and party.title) or "past party"
    local count = #candidates
    local function inviteOne(idx)
        local m = candidates[idx]
        if not m then
            return
        end
        local mp = Store and Store.GetPlayer and Store.GetPlayer(m.key) or nil
        Actions.InvitePlayer(m.key, mp)
    end

    if C_Timer and C_Timer.After and count > 1 then
        inviteOne(1)
        for i = 2, count do
            local idx = i
            C_Timer.After((idx - 1) * INVITE_STAGGER_SEC, function()
                inviteOne(idx)
            end)
        end
    else
        for i = 1, count do
            inviteOne(i)
        end
    end

    Util.Print(string.format("Sending party %s to %d %s from %s.", count == 1 and "invite" or "invites", count, count == 1 and "player" or "players", title))
    return count
end

---@return SquawkerShareableQuest[]
function Actions.GetShareableQuests()
    if not C_QuestLog or type(C_QuestLog.GetNumQuestLogEntries) ~= "function" or type(C_QuestLog.GetInfo) ~= "function" then
        return {}
    end
    local okN, numEntries = pcall(C_QuestLog.GetNumQuestLogEntries)
    if not okN or type(numEntries) ~= "number" or numEntries <= 0 then
        return {}
    end

    ---@type SquawkerShareableQuest[]
    local out = {}
    for i = 1, numEntries do
        local okI, info = pcall(C_QuestLog.GetInfo, i)
        if okI and type(info) == "table" and not info.isHeader and not info.isHidden and not info.isTask and not info.isBounty then
            local qid = info.questID
            if type(qid) == "number" and qid > 0 and C_QuestLog.IsPushableQuest then
                local okP, pushable = pcall(C_QuestLog.IsPushableQuest, qid)
                if okP and pushable then
                    local onMap = false
                    if C_QuestLog.IsOnMap then
                        local okM, mVal = pcall(C_QuestLog.IsOnMap, qid)
                        if okM and mVal then
                            onMap = true
                        end
                    end
                    local qLevel = Util.SafeNumber(info.level)
                    if (not qLevel or qLevel <= 0) and C_QuestLog.GetQuestDifficultyLevel then
                        local okL, dLvl = pcall(C_QuestLog.GetQuestDifficultyLevel, qid)
                        if okL then
                            qLevel = Util.SafeNumber(dLvl)
                        end
                    end
                    if qLevel and qLevel > 0 then
                        qLevel = math.floor(qLevel)
                    else
                        qLevel = nil
                    end

                    local tagSuffix = nil
                    if C_QuestLog.GetQuestTagInfo then
                        local okT, tagInfo = pcall(C_QuestLog.GetQuestTagInfo, qid)
                        if okT and type(tagInfo) == "table" then
                            local tagID = Util.SafeNumber(tagInfo.tagID)
                            local tagName = Util.SafeString(tagInfo.tagName)
                            if tagID == 81 or tagName == "Dungeon" then
                                tagSuffix = "D"
                            elseif tagID == 62 or tagName == "Raid" then
                                tagSuffix = "R"
                            elseif tagID == 41 or tagName == "PvP" then
                                tagSuffix = "P"
                            elseif tagID == 1 or tagName == "Group" or tagName == "Elite" then
                                tagSuffix = "+"
                            end
                        end
                    end
                    if not tagSuffix then
                        local isElite = false
                        if C_QuestLog.IsEliteQuest then
                            local okE, eVal = pcall(C_QuestLog.IsEliteQuest, qid)
                            if okE and not Util.HasSecret(eVal) and eVal then
                                isElite = true
                            end
                        end
                        local suggestedGroup = Util.SafeNumber(info.suggestedGroup)
                        if (not suggestedGroup or suggestedGroup <= 0) and C_QuestLog.GetSuggestedGroupSize then
                            local okG, gVal = pcall(C_QuestLog.GetSuggestedGroupSize, qid)
                            if okG then
                                suggestedGroup = Util.SafeNumber(gVal)
                            end
                        end
                        if isElite or (suggestedGroup and suggestedGroup > 0) then
                            tagSuffix = "+"
                        end
                    end

                    table.insert(out, {
                        questID = qid,
                        title = (type(info.title) == "string" and info.title ~= "") and info.title or ("Quest #" .. tostring(qid)),
                        isOnMap = onMap,
                        level = qLevel,
                        tagSuffix = tagSuffix,
                    })
                end
            end
        end
    end
    return out
end

---@param questID number
---@param questTitle? string
---@return boolean
function Actions.ShareQuestWithParty(questID, questTitle)
    if not (IsInGroup and IsInGroup()) then
        Util.Print("Join a party or raid before sharing quests.")
        return false
    end
    local pushFn = _G["QuestLogPushQuest"]
    if type(pushFn) ~= "function" or not C_QuestLog or type(C_QuestLog.SetSelectedQuest) ~= "function" then
        return false
    end
    local prevSelected = (type(C_QuestLog.GetSelectedQuest) == "function") and select(2, pcall(C_QuestLog.GetSelectedQuest)) or nil
    local okSel = pcall(C_QuestLog.SetSelectedQuest, questID)
    local okPush = okSel and pcall(pushFn) or false
    if type(prevSelected) == "number" and prevSelected > 0 then
        pcall(C_QuestLog.SetSelectedQuest, prevSelected)
    end
    if okPush and questTitle and questTitle ~= "" then
        Util.Print("Shared quest: " .. questTitle)
    end
    return okPush and true or false
end

---@param onlyCurrentMap? boolean
---@return integer sharedCount
function Actions.ShareAllQuestsWithParty(onlyCurrentMap)
    if not (IsInGroup and IsInGroup()) then
        Util.Print("Join a party or raid before sharing quests.")
        return 0
    end
    if shareSession ~= nil then
        Util.Print("A quest share batch is already in progress.")
        return 0
    end
    local now = (GetTime and GetTime()) or (time and time()) or 0
    if lastQuestShareAt > 0 and (now - lastQuestShareAt) < QUEST_SHARE_COOLDOWN_SEC then
        Util.Print("Please wait a moment before sharing quests again.")
        return 0
    end
    local pushFn = _G["QuestLogPushQuest"]
    if type(pushFn) ~= "function" or not C_QuestLog or type(C_QuestLog.SetSelectedQuest) ~= "function" then
        return 0
    end

    local quests = Actions.GetShareableQuests()
    ---@type SquawkerShareableQuest[]
    local toShare = {}
    for i = 1, #quests do
        local q = quests[i]
        if (not onlyCurrentMap) or q.isOnMap then
            table.insert(toShare, q)
            if #toShare >= MAX_QUEST_SHARE_BATCH then
                break
            end
        end
    end

    if #toShare == 0 then
        Util.Print("No shareable quests found in your quest log.")
        return 0
    end

    lastQuestShareAt = now
    local prevSelected = (type(C_QuestLog.GetSelectedQuest) == "function") and select(2, pcall(C_QuestLog.GetSelectedQuest)) or nil

    shareSessionToken = shareSessionToken + 1
    local token = shareSessionToken
    local session = {
        token = token,
        queue = toShare,
        index = 1,
        pushedInPass = {},
        retryQueue = {},
        retrySeen = {},
        retriesLeft = QUEST_SHARE_MAX_RETRIES,
        prevSelected = (type(prevSelected) == "number" and prevSelected > 0) and prevSelected or nil,
    }
    shareSession = session

    local function restoreSelected()
        if session.prevSelected then
            pcall(C_QuestLog.SetSelectedQuest, session.prevSelected)
        end
    end

    local runNext
    runNext = function()
        if shareSession ~= session or session.token ~= token then
            return
        end
        if not (IsInGroup and IsInGroup()) then
            restoreSelected()
            shareSession = nil
            return
        end
        local q = session.queue[session.index]
        if not q then
            restoreSelected()
            shareSession = nil
            return
        end
        table.insert(session.pushedInPass, q)
        session.index = session.index + 1
        local okSel = pcall(C_QuestLog.SetSelectedQuest, q.questID)
        if okSel then
            pcall(pushFn)
        end

        if session.index <= #session.queue then
            C_Timer.After(QUEST_SHARE_STAGGER_SEC, runNext)
        else
            restoreSelected()
            C_Timer.After(QUEST_SHARE_SETTLE_SEC, function()
                if shareSession ~= session or session.token ~= token then
                    return
                end
                if #session.retryQueue > 0 and session.retriesLeft > 0 and IsInGroup and IsInGroup() then
                    local retryCount = #session.retryQueue
                    session.queue = session.retryQueue
                    session.index = 1
                    session.pushedInPass = {}
                    session.retryQueue = {}
                    session.retrySeen = {}
                    session.retriesLeft = session.retriesLeft - 1
                    Util.Print(string.format("Some party members were busy — retrying %d %s shortly.", retryCount, retryCount == 1 and "quest" or "quests"))
                    C_Timer.After(QUEST_SHARE_RETRY_DELAY_SEC, runNext)
                else
                    shareSession = nil
                end
            end)
        end
    end

    if C_Timer and C_Timer.After then
        runNext()
    else
        for i = 1, #toShare do
            if not (IsInGroup and IsInGroup()) then
                break
            end
            local okSel = pcall(C_QuestLog.SetSelectedQuest, toShare[i].questID)
            if okSel then
                pcall(pushFn)
            end
        end
        restoreSelected()
        shareSession = nil
    end

    Util.Print(string.format("Sharing %d %s with party.", #toShare, #toShare == 1 and "quest" or "quests"))
    return #toShare
end

---@param message? string
---@return boolean queuedRetry
function Actions.HandleQuestPushInfoMessage(message)
    local session = shareSession
    if not session or #session.pushedInPass == 0 then
        return false
    end
    if Util.HasSecret(message) or type(message) ~= "string" or message == "" then
        return false
    end
    if not isQuestPushBusyMessage(message) then
        return false
    end
    local queuedAny = false
    for i = 1, #session.pushedInPass do
        local q = session.pushedInPass[i]
        if q and not session.retrySeen[q.questID] then
            session.retrySeen[q.questID] = true
            table.insert(session.retryQueue, q)
            queuedAny = true
        end
    end
    return queuedAny
end

---@return boolean accepted
function Actions.HandleQuestDetail()
    if not (Store and Store.GetAutoAcceptSharedQuests and Store.GetAutoAcceptSharedQuests()) then
        return false
    end
    if IsShiftKeyDown and IsShiftKeyDown() then
        return false
    end
    if not (IsInGroup and IsInGroup()) then
        return false
    end
    if QuestGetAutoAccept and QuestGetAutoAccept() then
        return false
    end
    if not (UnitExists and UnitExists("questnpc")) then
        return false
    end
    local isPlayer = UnitIsPlayer and UnitIsPlayer("questnpc") or false
    local inParty = UnitInParty and UnitInParty("questnpc") or false
    local inRaid = UnitInRaid and UnitInRaid("questnpc") or false
    if Util.HasSecret(isPlayer, inParty, inRaid) then
        return false
    end
    if not (isPlayer and (inParty or inRaid)) then
        return false
    end
    local acceptFn = _G["AcceptQuest"]
    if type(acceptFn) ~= "function" then
        return false
    end
    ---@type string?
    local title = (GetTitleText and GetTitleText()) or nil
    if Util.HasSecret(title) or type(title) ~= "string" or title == "" then
        title = nil
    end
    local ok = pcall(acceptFn)
    if ok then
        Util.Print(title and ("Auto-accepted shared quest: " .. title) or "Auto-accepted shared quest.")
        return true
    end
    return false
end

---@param name? string
---@param questTitle? string
---@return boolean accepted
function Actions.HandleQuestAcceptConfirm(name, questTitle)
    if not (Store and Store.GetAutoAcceptSharedQuests and Store.GetAutoAcceptSharedQuests()) then
        return false
    end
    if IsShiftKeyDown and IsShiftKeyDown() then
        return false
    end
    if not (IsInGroup and IsInGroup()) then
        return false
    end
    if Util.HasSecret(name, questTitle) then
        return false
    end
    local confirmFn = _G["ConfirmAcceptQuest"]
    if type(confirmFn) ~= "function" then
        return false
    end
    local ok = pcall(confirmFn)
    if ok then
        local hidePopup = _G["StaticPopup_Hide"]
        if type(hidePopup) == "function" then
            pcall(hidePopup, "QUEST_ACCEPT")
        end
        if type(questTitle) == "string" and questTitle ~= "" then
            Util.Print("Auto-accepted shared quest: " .. questTitle)
        else
            Util.Print("Auto-accepted shared quest.")
        end
        return true
    end
    return false
end

-- ============================================================================
-- Party Sync & Phase Status (C_QuestSession / UnitPhaseReason)
-- ============================================================================

---@type table<integer, { tag: string, label: string, hint: string }>
Actions.PHASE_REASON_INFO = {
    [0] = {
        tag = "PHASED",
        label = "Different Quest Phase",
        hint = "Start Party Sync to align quest phases with your group.",
    },
    [1] = {
        tag = "SHARD",
        label = "Different Shard/Layer",
        hint = "Leave combat in the same zone to sync to the party leader's shard, or promote them to leader to join theirs.",
    },
    [2] = {
        tag = "WAR MODE",
        label = "War Mode Mismatch",
        hint = "Toggle War Mode in a capital city to see each other.",
    },
    [3] = {
        tag = "TIMELINE",
        label = "Different Timeline",
        hint = "Start Party Sync or switch to the same timeline to phase together.",
    },
    [4] = {
        tag = "PHASED",
        label = "Different Event Phase",
        hint = "Players are in different event phases.",
    },
    [5] = {
        tag = "PHASED",
        label = "Different Rule Set",
        hint = "Players are in different rule sets.",
    },
}

local UNKNOWN_PHASE_REASON_INFO = {
    tag = "PHASED",
    label = "Phased Out",
    hint = "This player is currently in a different phase.",
}

---@param reason? number
---@return { tag: string, label: string, hint: string }?
function Actions.GetPhaseReasonInfo(reason)
    if type(reason) ~= "number" then
        return nil
    end
    return Actions.PHASE_REASON_INFO[reason] or UNKNOWN_PHASE_REASON_INFO
end

---@return SquawkerPartySyncState
function Actions.GetPartySyncState()
    if not C_QuestSession then
        return { exists = false, joined = false, canStart = false, canStop = false, pending = false }
    end
    return {
        exists = Safe.TryBool(C_QuestSession.Exists) and true or false,
        joined = Safe.TryBool(C_QuestSession.HasJoined) and true or false,
        canStart = Safe.TryBool(C_QuestSession.CanStart) and true or false,
        canStop = Safe.TryBool(C_QuestSession.CanStop) and true or false,
        pending = Safe.TryBool(C_QuestSession.HasPendingCommand) and true or false,
    }
end

---@return boolean started
function Actions.StartPartySync()
    if not (IsInGroup and IsInGroup()) then
        Util.Print("Join a party before starting Party Sync.")
        return false
    end
    if not (C_QuestSession and C_QuestSession.RequestSessionStart) then
        return false
    end
    if C_QuestSession.CanStart and not Safe.TryBool(C_QuestSession.CanStart) then
        Util.Print("Party Sync is not currently available for this group.")
        return false
    end
    local ok = Safe.TryCall(C_QuestSession.RequestSessionStart)
    if ok then
        Util.Print("Requested Party Sync with your group.")
        return true
    end
    return false
end

---@return boolean stopped
function Actions.StopPartySync()
    if not (C_QuestSession and C_QuestSession.RequestSessionStop) then
        return false
    end
    if C_QuestSession.CanStop and not Safe.TryBool(C_QuestSession.CanStop) then
        return false
    end
    local ok = Safe.TryCall(C_QuestSession.RequestSessionStop)
    if ok then
        Util.Print("Stopped Party Sync.")
        return true
    end
    return false
end
