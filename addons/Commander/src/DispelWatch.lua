---@type string, CommanderNS
local _, ns = ...

local Safe = POBCore.Safe

---@class CommanderDispelWatch
local DispelWatch = {}
ns.DispelWatch = DispelWatch

---@type table<string, table<CommanderDispelType, boolean>>
local CLASS_CURABLE = {
    DRUID = { Curse = true, Poison = true },
    PRIEST = { Magic = true, Disease = true },
    PALADIN = { Magic = true, Poison = true, Disease = true },
    SHAMAN = { Poison = true, Disease = true },
    MAGE = { Curse = true },
}

local DISPEL_PRIORITY = {
    Magic = 1,
    Curse = 2,
    Poison = 3,
    Disease = 4,
}

local MAX_DEBUFFS_PER_UNIT = 40

---@param classFile? string
---@return table<CommanderDispelType, boolean>
function DispelWatch.GetCurableTypes(classFile)
    local cls = classFile or ns.Util.SafeUnitClass("player")
    if cls and CLASS_CURABLE[cls] then
        return CLASS_CURABLE[cls]
    end
    return {}
end

---@return string[]
local function collectFriendlyUnits()
    local units = { "player" }
    local isInRaid = Safe.TryBool(_G.IsInRaid) == true
    local isInGroup = Safe.TryBool(_G.IsInGroup) == true
    local numMembers = Safe.TryNumber(_G.GetNumGroupMembers) or 0

    if isInRaid and numMembers > 0 then
        for i = 1, numMembers do
            local unit = "raid" .. i
            if Safe.TryBool(_G.UnitExists, unit) == true and ns.Util.SafeUnitIsUnit(unit, "player") ~= true then
                units[#units + 1] = unit
            end
        end
    elseif isInGroup and numMembers > 0 then
        local partyCount = math.min(4, numMembers)
        for i = 1, partyCount do
            local unit = "party" .. i
            if Safe.TryBool(_G.UnitExists, unit) == true and ns.Util.SafeUnitIsUnit(unit, "player") ~= true then
                units[#units + 1] = unit
            end
        end
    end

    return units
end

---@param a CommanderDispelEntry
---@param b CommanderDispelEntry
---@return boolean
local function sortDispels(a, b)
    if a.isPlayer ~= b.isPlayer then
        return a.isPlayer
    end
    local pa = DISPEL_PRIORITY[a.dispelType] or 9
    local pb = DISPEL_PRIORITY[b.dispelType] or 9
    if pa ~= pb then
        return pa < pb
    end
    return a.name < b.name
end

---@return CommanderDispelEntry[]
function DispelWatch.GetDispellableDebuffs()
    local curable = DispelWatch.GetCurableTypes()
    if not next(curable) then
        return {}
    end

    ---@type any
    local cSecrets = _G.C_Secrets
    if type(cSecrets) == "table" and Safe.TryBool(cSecrets.ShouldAurasBeSecret) == true then
        return {}
    end

    ---@type any
    local cUnitAuras = _G.C_UnitAuras
    if type(cUnitAuras) ~= "table" then
        return {}
    end
    local getDebuff = cUnitAuras.GetDebuffDataByIndex
    if type(getDebuff) ~= "function" then
        return {}
    end

    local units = collectFriendlyUnits()
    local results = {}

    for u = 1, #units do
        local unit = units[u]
        if Safe.TryBool(_G.UnitIsConnected, unit) ~= false and Safe.TryBool(_G.UnitIsDeadOrGhost, unit) ~= true then
            for index = 1, MAX_DEBUFFS_PER_UNIT do
                if type(cSecrets) == "table"
                    and Safe.TryBool(cSecrets.ShouldUnitAuraIndexBeSecret, unit, index, "HARMFUL") == true
                then
                    break
                end
                local aura = getDebuff(unit, index, "HARMFUL")
                if Safe.IsSecret(aura) then
                    break
                end
                if type(aura) ~= "table" then
                    break
                end
                local dispelType = aura.dispelName
                if not Safe.IsSecret(dispelType) and type(dispelType) == "string" and curable[dispelType] then
                    local debuffName = aura.name
                    if Safe.IsSecret(debuffName) or type(debuffName) ~= "string" then
                        debuffName = dispelType
                    end
                    local icon = aura.icon
                    if Safe.IsSecret(icon) then
                        icon = nil
                    end
                    local isPlayer = unit == "player"
                    results[#results + 1] = {
                        unit = unit,
                        name = ns.Util.SafeUnitName(unit) or (isPlayer and "You" or unit),
                        classFile = ns.Util.SafeUnitClass(unit),
                        debuffName = debuffName,
                        dispelType = dispelType,
                        icon = icon,
                        isPlayer = isPlayer,
                    }
                    break
                end
            end
        end
    end

    table.sort(results, sortDispels)
    return results
end
