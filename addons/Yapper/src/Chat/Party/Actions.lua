---@type string, YapperNS
local _, ns = ...

local Util = ns.Util

---@type YapperActions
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

---@return boolean
function Actions.IsSelfGroupLeader()
    if UnitIsGroupLeader then
        return UnitIsGroupLeader("player") and true or false
    end
    return false
end

---@return boolean
function Actions.CanManageGroup()
    if Actions.IsSelfGroupLeader() then
        return true
    end
    if IsInRaid and IsInRaid() and UnitIsGroupAssistant then
        return UnitIsGroupAssistant("player") and true or false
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
    if not unit or not UnitName then
        return nil
    end
    local uName = UnitName(unit)
    if hasanysecretvalues and hasanysecretvalues(uName) then
        return nil
    end
    if type(uName) == "string" and uName ~= "" then
        return uName
    end
    return nil
end

---@return integer methodId, string methodLabel, integer thresholdId, string thresholdLabel, string thresholdHex, string? masterLooterName
function Actions.GetPartyLootSettings()
    local methodId = 3
    local masterLooterName = nil
    if C_PartyInfo and C_PartyInfo.GetLootMethod then
        local ok, m, mlPartyID, mlRaidID = pcall(C_PartyInfo.GetLootMethod)
        if ok and type(m) == "number" then
            methodId = m
            if methodId == 2 then
                masterLooterName = resolveMasterLooterName(mlPartyID, mlRaidID)
            end
        end
    end
    local thresholdId = 2
    local getThresh = _G["GetLootThreshold"]
    if type(getThresh) == "function" then
        local ok, t = pcall(getThresh)
        if ok and type(t) == "number" and LOOT_THRESHOLD_INFO[t] then
            thresholdId = t
        end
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
            local plain = string.format("Yapper: %s%s%s (%s)", verb, methodLabel, who, threshLabel)
            if methodId == 2 then
                UIErrorsFrame:AddMessage(plain, 1.0, 0.30, 0.30)
            else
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
        master = (UnitName and UnitName("player")) or nil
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

---@param memberKey string
---@param memberName? string
---@param memberGuid? string
---@return boolean
function Actions.PromoteMemberToLeader(memberKey, memberName, memberGuid)
    if not Actions.IsSelfGroupLeader() then
        Util.Print("Only the group leader can promote a new leader.")
        return false
    end
    local unit = Actions.FindUnitToken(memberKey, memberName, memberGuid)
    local target = nil
    if unit and UnitName then
        local uName, uRealm = UnitName(unit)
        if not (hasanysecretvalues and hasanysecretvalues(uName, uRealm)) and type(uName) == "string" and uName ~= "" then
            target = (type(uRealm) == "string" and uRealm ~= "") and (uName .. "-" .. uRealm) or uName
        end
    end
    target = target or memberName or memberKey
    if C_PartyInfo and C_PartyInfo.PromoteToLeader then
        local ok = pcall(C_PartyInfo.PromoteToLeader, target)
        return ok and true or false
    end
    local legacyPromote = _G["PromoteToLeader"]
    if type(legacyPromote) == "function" then
        local ok = pcall(legacyPromote, target)
        return ok and true or false
    end
    return false
end

---@param memberKey string
---@param memberName? string
---@param memberGuid? string
---@param promote boolean
---@return boolean
function Actions.SetMemberAssistant(memberKey, memberName, memberGuid, promote)
    if not Actions.IsSelfGroupLeader() or not (IsInRaid and IsInRaid()) then
        return false
    end
    local unit = Actions.FindUnitToken(memberKey, memberName, memberGuid)
    local target = (unit and UnitName and UnitName(unit)) or memberName or memberKey
    if promote and C_PartyInfo and C_PartyInfo.PromoteToAssistant then
        local ok = pcall(C_PartyInfo.PromoteToAssistant, target)
        return ok and true or false
    elseif (not promote) and C_PartyInfo and C_PartyInfo.DemoteAssistant then
        local ok = pcall(C_PartyInfo.DemoteAssistant, target)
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

function Actions.LeaveGroup()
    if C_PartyInfo and C_PartyInfo.LeaveParty then
        local ok = pcall(C_PartyInfo.LeaveParty)
        return ok and true or false
    end
    return false
end
