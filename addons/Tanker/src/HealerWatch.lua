---@type string, TankerNS
local _, ns = ...

---@class TankerHealerWatch
local HealerWatch = {}
ns.HealerWatch = HealerWatch

local MANA_POWER_TYPE = 0

local HEALER_CLASSES = {
    PRIEST = true,
    PALADIN = true,
    DRUID = true,
    SHAMAN = true,
}

---@param unit string
---@return boolean
local function isDrinking(unit)
    ---@type any
    local cSecrets = _G.C_Secrets
    if type(cSecrets) == "table" and type(cSecrets.ShouldAurasBeSecret) == "function" and cSecrets.ShouldAurasBeSecret() then
        return false
    end
    ---@type any
    local cUnitAuras = _G.C_UnitAuras
    if type(cUnitAuras) ~= "table" or type(cUnitAuras.GetAuraDataBySpellName) ~= "function" then
        return false
    end
    local drink = cUnitAuras.GetAuraDataBySpellName(unit, "Drink", "HELPFUL")
    if not ns.Util.IsSecret(drink) and drink ~= nil then
        return true
    end
    local foodDrink = cUnitAuras.GetAuraDataBySpellName(unit, "Food & Drink", "HELPFUL")
    if not ns.Util.IsSecret(foodDrink) and foodDrink ~= nil then
        return true
    end
    return false
end

---@param unit string
---@return number?, boolean
local function readManaPercent(unit)
    ---@type any
    local cSecrets = _G.C_Secrets
    if type(cSecrets) == "table" then
        if type(cSecrets.ShouldUnitPowerBeSecret) == "function" and cSecrets.ShouldUnitPowerBeSecret(unit, MANA_POWER_TYPE) then
            return nil, true
        end
        if type(cSecrets.ShouldUnitPowerMaxBeSecret) == "function" and cSecrets.ShouldUnitPowerMaxBeSecret(unit, MANA_POWER_TYPE) then
            return nil, true
        end
    end

    local unitPower = _G.UnitPower
    local unitPowerMax = _G.UnitPowerMax
    if type(unitPower) ~= "function" or type(unitPowerMax) ~= "function" then
        return nil, false
    end

    local cur = unitPower(unit, MANA_POWER_TYPE)
    local max = unitPowerMax(unit, MANA_POWER_TYPE)
    if ns.Util.HasAnySecret(cur, max) then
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
local function readHealerAggro(unit)
    local cSecrets = _G.C_Secrets
    if type(cSecrets) == "table" and type(cSecrets.ShouldUnitThreatStateBeSecret) == "function" then
        if cSecrets.ShouldUnitThreatStateBeSecret(unit) then
            return false, nil
        end
    end
    local fn = _G.UnitThreatSituation
    if type(fn) ~= "function" then
        return false, nil
    end
    local status = fn(unit)
    if ns.Util.IsSecret(status) or type(status) ~= "number" then
        return false, nil
    end
    return status >= 2, status
end

---@param unit string
---@return TankerHealerEntry
local function buildEntry(unit)
    local name = ns.Util.SafeUnitName(unit) or unit
    local classFile = ns.Util.SafeUnitClass(unit)
    local isOffline = type(_G.UnitIsConnected) == "function" and _G.UnitIsConnected(unit) == false
    local isDead = type(_G.UnitIsDeadOrGhost) == "function" and _G.UnitIsDeadOrGhost(unit) == true
    local manaPct, manaSecret = nil, false
    if not isOffline and not isDead then
        manaPct, manaSecret = readManaPercent(unit)
    end
    local hasAggro, threatStatus = false, nil
    if not isOffline and not isDead then
        hasAggro, threatStatus = readHealerAggro(unit)
    end
    local drinking = (not isOffline and not isDead) and isDrinking(unit) or false

    return {
        unit = unit,
        name = name,
        classFile = classFile,
        manaPct = manaPct,
        manaSecret = manaSecret,
        isDead = isDead,
        isOffline = isOffline,
        isDrinking = drinking,
        hasAggro = hasAggro,
        threatStatus = threatStatus,
    }
end

---@param a TankerHealerEntry
---@param b TankerHealerEntry
---@return boolean
local function sortHealers(a, b)
    if a.hasAggro ~= b.hasAggro then
        return a.hasAggro
    end
    if a.isDead ~= b.isDead then
        return a.isDead
    end
    local aMana = type(a.manaPct) == "number" and a.manaPct or 101
    local bMana = type(b.manaPct) == "number" and b.manaPct or 101
    if aMana ~= bMana then
        return aMana < bMana
    end
    return a.name < b.name
end

---@return TankerHealerEntry[]
function HealerWatch.GetWatchedHealers()
    local isInRaid = type(_G.IsInRaid) == "function" and _G.IsInRaid() == true
    local isInGroup = type(_G.IsInGroup) == "function" and _G.IsInGroup() == true
    local numMembers = type(_G.GetNumGroupMembers) == "function" and (_G.GetNumGroupMembers() or 0) or 0

    if (not isInRaid and not isInGroup) or numMembers <= 0 then
        return {}
    end

    local groupUnits = {}
    if isInRaid then
        for i = 1, numMembers do
            local unit = "raid" .. i
            if type(_G.UnitExists) == "function" and _G.UnitExists(unit) and ns.Util.SafeUnitIsUnit(unit, "player") ~= true then
                groupUnits[#groupUnits + 1] = unit
            end
        end
    else
        local partyCount = math.min(4, numMembers)
        for i = 1, partyCount do
            local unit = "party" .. i
            if type(_G.UnitExists) == "function" and _G.UnitExists(unit) and ns.Util.SafeUnitIsUnit(unit, "player") ~= true then
                groupUnits[#groupUnits + 1] = unit
            end
        end
    end

    if #groupUnits == 0 then
        return {}
    end

    local pinned = ns.Store.GetPinnedHealer()
    local pinnedLower = pinned and string.lower(pinned) or nil
    local roleFn = _G.UnitGroupRolesAssigned

    local selected = {}
    local seen = {}

    -- 1. Pinned healer and explicitly assigned HEALER roles
    for i = 1, #groupUnits do
        local unit = groupUnits[i]
        local matched = false

        if pinnedLower then
            local name = ns.Util.SafeUnitName(unit)
            if name and string.lower(name) == pinnedLower then
                matched = true
            end
        end

        if not matched and type(roleFn) == "function" then
            local role = roleFn(unit)
            if not ns.Util.IsSecret(role) and role == "HEALER" then
                matched = true
            end
        end

        if matched and not seen[unit] then
            seen[unit] = true
            selected[#selected + 1] = buildEntry(unit)
        end
    end

    -- 2. Smart fallback for Classic 5-man parties with no role assignments:
    --    if there is exactly one healer-capable class in the party, or any Priest, watch them.
    if #selected == 0 and not isInRaid then
        local healerClassUnits = {}
        local priestUnits = {}
        for i = 1, #groupUnits do
            local unit = groupUnits[i]
            local classFile = ns.Util.SafeUnitClass(unit)
            if classFile and HEALER_CLASSES[classFile] then
                healerClassUnits[#healerClassUnits + 1] = unit
                if classFile == "PRIEST" then
                    priestUnits[#priestUnits + 1] = unit
                end
            end
        end

        if #healerClassUnits == 1 then
            selected[#selected + 1] = buildEntry(healerClassUnits[1])
        elseif #priestUnits >= 1 then
            for i = 1, #priestUnits do
                selected[#selected + 1] = buildEntry(priestUnits[i])
            end
        end
    end

    table.sort(selected, sortHealers)
    return selected
end
