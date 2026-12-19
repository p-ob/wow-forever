---@type string, CommanderNS
local _, ns = ...

local Safe = POBCore.Safe

---@class CommanderTankWatch
local TankWatch = {}
ns.TankWatch = TankWatch

local TANK_CLASSES = {
    WARRIOR = true,
    PALADIN = true,
    DRUID = true,
}

---@param unit string
---@return number?, boolean
local function readHealthPercent(unit)
    ---@type any
    local cSecrets = _G.C_Secrets
    if type(cSecrets) == "table" then
        if Safe.TryBool(cSecrets.ShouldUnitHealthMaxBeSecret, unit) == true then
            return nil, true
        end
    end

    local unitHealth = _G.UnitHealth
    local unitHealthMax = _G.UnitHealthMax
    if type(unitHealth) ~= "function" or type(unitHealthMax) ~= "function" then
        return nil, false
    end

    local cur = unitHealth(unit)
    local max = unitHealthMax(unit)
    if Safe.HasAnySecret(cur, max) then
        return nil, true
    end
    if type(cur) ~= "number" or type(max) ~= "number" or max <= 0 then
        return nil, false
    end
    local pct = math.floor((cur / max) * 100 + 0.5)
    if pct < 0 then
        pct = 0
    elseif pct > 100 then
        pct = 100
    end
    return pct, false
end

---@param unit string
---@return boolean, integer?
local function readTankAggro(unit)
    ---@type any
    local cSecrets = _G.C_Secrets
    if type(cSecrets) == "table" and Safe.TryBool(cSecrets.ShouldUnitThreatStateBeSecret, unit) == true then
        return false, nil
    end
    local status = Safe.TryNumber(_G.UnitThreatSituation, unit)
    if not status then
        return false, nil
    end
    return status >= 2, status
end

---@param unit string
---@return CommanderTankEntry
local function buildEntry(unit)
    local name = ns.Util.SafeUnitName(unit) or unit
    local classFile = ns.Util.SafeUnitClass(unit)
    local isOffline = Safe.TryBool(_G.UnitIsConnected, unit) == false
    local isDead = Safe.TryBool(_G.UnitIsDeadOrGhost, unit) == true
    local inCombat = (not isOffline and not isDead) and (Safe.TryBool(_G.UnitAffectingCombat, unit) == true) or false
    local healthPct, healthSecret = nil, false
    if not isOffline and not isDead then
        healthPct, healthSecret = readHealthPercent(unit)
    end
    local hasAggro, threatStatus = false, nil
    if not isOffline and not isDead then
        hasAggro, threatStatus = readTankAggro(unit)
    end

    return {
        unit = unit,
        name = name,
        classFile = classFile,
        healthPct = healthPct,
        healthSecret = healthSecret,
        isDead = isDead,
        isOffline = isOffline,
        inCombat = inCombat,
        hasAggro = hasAggro,
        threatStatus = threatStatus,
    }
end

---@param a CommanderTankEntry
---@param b CommanderTankEntry
---@return boolean
local function sortTanks(a, b)
    if a.isDead ~= b.isDead then
        return a.isDead
    end
    local aHp = type(a.healthPct) == "number" and a.healthPct or 101
    local bHp = type(b.healthPct) == "number" and b.healthPct or 101
    if aHp ~= bHp then
        return aHp < bHp
    end
    return a.name < b.name
end

---@return CommanderTankEntry[]
function TankWatch.GetWatchedTanks()
    local isInRaid = Safe.TryBool(_G.IsInRaid) == true
    local isInGroup = Safe.TryBool(_G.IsInGroup) == true
    local numMembers = Safe.TryNumber(_G.GetNumGroupMembers) or 0

    if (not isInRaid and not isInGroup) or numMembers <= 0 then
        return {}
    end

    local groupUnits = {}
    if isInRaid then
        for i = 1, numMembers do
            local unit = "raid" .. i
            if Safe.TryBool(_G.UnitExists, unit) == true and ns.Util.SafeUnitIsUnit(unit, "player") ~= true then
                groupUnits[#groupUnits + 1] = unit
            end
        end
    else
        local partyCount = math.min(4, numMembers)
        for i = 1, partyCount do
            local unit = "party" .. i
            if Safe.TryBool(_G.UnitExists, unit) == true and ns.Util.SafeUnitIsUnit(unit, "player") ~= true then
                groupUnits[#groupUnits + 1] = unit
            end
        end
    end

    if #groupUnits == 0 then
        return {}
    end

    local pinned = ns.Store.GetPinnedTank()
    local pinnedLower = pinned and string.lower(pinned) or nil

    local selected = {}
    local seen = {}

    -- 1. Pinned tank, explicitly assigned TANK roles, or MAINTANK assignment
    for i = 1, #groupUnits do
        local unit = groupUnits[i]
        local matched = false

        if pinnedLower then
            local name = ns.Util.SafeUnitName(unit)
            if name and string.lower(name) == pinnedLower then
                matched = true
            end
        end

        if not matched and Safe.TryString(_G.UnitGroupRolesAssigned, unit) == "TANK" then
            matched = true
        end

        if not matched and Safe.TryBool(_G.GetPartyAssignment, "MAINTANK", unit) == true then
            matched = true
        end

        if matched and not seen[unit] then
            seen[unit] = true
            selected[#selected + 1] = buildEntry(unit)
        end
    end

    -- 2. Smart fallback for Classic 5-man parties with no role assignments:
    --    if there is exactly one tank-capable class, or any Warrior, watch them.
    if #selected == 0 and not isInRaid then
        local tankClassUnits = {}
        local warriorUnits = {}
        for i = 1, #groupUnits do
            local unit = groupUnits[i]
            local classFile = ns.Util.SafeUnitClass(unit)
            if classFile and TANK_CLASSES[classFile] then
                tankClassUnits[#tankClassUnits + 1] = unit
                if classFile == "WARRIOR" then
                    warriorUnits[#warriorUnits + 1] = unit
                end
            end
        end

        if #tankClassUnits == 1 then
            selected[#selected + 1] = buildEntry(tankClassUnits[1])
        elseif #warriorUnits >= 1 then
            for i = 1, #warriorUnits do
                selected[#selected + 1] = buildEntry(warriorUnits[i])
            end
        end
    end

    table.sort(selected, sortTanks)
    return selected
end
