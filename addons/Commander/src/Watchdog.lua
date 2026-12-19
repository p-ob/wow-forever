---@type string, CommanderNS
local _, ns = ...

local Safe = POBCore.Safe

---@class CommanderWatchdog
local Watchdog = {}
ns.Watchdog = Watchdog

local RIGHTEOUS_FURY_SPELL_ID = 25780
local RIGHTEOUS_FURY_NAME = "Righteous Fury"
local RIGHTEOUS_FURY_ICON = "Interface\\Icons\\Spell_Holy_SealOfFury"
local DEFENSIVE_STANCE_FORM_ID = 18
local DEFENSIVE_STANCE_ICON = "Interface\\Icons\\Ability_Warrior_DefensiveStance"
local CAT_FORM_ID = 1
local TREE_OF_LIFE_FORM_ID = 2
local BEAR_FORM_ID = 5
local DIRE_BEAR_FORM_ID = 8
local MOONKIN_FORM_ID = 31
local BEAR_FORM_ICON = "Interface\\Icons\\Ability_Racial_BearForm"

local HEALER_BUFF_RULES = {
    DRUID = {
        label = "Mark of the Wild Missing",
        icon = "Interface\\Icons\\Spell_Nature_Regeneration",
        buffNames = { "Mark of the Wild", "Gift of the Wild" },
    },
    PRIEST = {
        label = "Fortitude Missing",
        icon = "Interface\\Icons\\Spell_Holy_WordFortitude",
        buffNames = { "Power Word: Fortitude", "Prayer of Fortitude" },
    },
    PALADIN = {
        label = "Blessing Missing",
        icon = "Interface\\Icons\\Spell_Holy_SealOfWisdom",
        buffNames = {
            "Blessing of Wisdom",
            "Greater Blessing of Wisdom",
            "Blessing of Kings",
            "Greater Blessing of Kings",
            "Blessing of Sanctuary",
            "Greater Blessing of Sanctuary",
            "Blessing of Might",
            "Greater Blessing of Might",
        },
    },
    SHAMAN = {
        label = "Shield Missing",
        icon = "Interface\\Icons\\Ability_Shaman_WaterShield",
        buffNames = { "Water Shield", "Lightning Shield", "Earth Shield" },
    },
}

---@return boolean?, boolean
local function hasRighteousFury()
    ---@type any
    local cSecrets = _G.C_Secrets
    if type(cSecrets) == "table" then
        if Safe.TryBool(cSecrets.ShouldAurasBeSecret) == true then
            return nil, true
        end
        if Safe.TryBool(cSecrets.ShouldSpellAuraBeSecret, RIGHTEOUS_FURY_SPELL_ID) == true then
            return nil, true
        end
    end

    ---@type any
    local cUnitAuras = _G.C_UnitAuras
    if type(cUnitAuras) ~= "table" then
        return false, false
    end

    if type(cUnitAuras.GetPlayerAuraBySpellID) == "function" then
        local aura = cUnitAuras.GetPlayerAuraBySpellID(RIGHTEOUS_FURY_SPELL_ID)
        if Safe.IsSecret(aura) then
            return nil, true
        end
        if aura ~= nil then
            return true, false
        end
    end

    if type(cUnitAuras.GetAuraDataBySpellName) == "function" then
        local aura = cUnitAuras.GetAuraDataBySpellName("player", RIGHTEOUS_FURY_NAME, "HELPFUL")
        if Safe.IsSecret(aura) then
            return nil, true
        end
        if aura ~= nil then
            return true, false
        end
    end

    return false, false
end

---@param buffNames string[]
---@return boolean?, boolean
local function hasAnyPlayerBuff(buffNames)
    ---@type any
    local cSecrets = _G.C_Secrets
    if type(cSecrets) == "table" and Safe.TryBool(cSecrets.ShouldAurasBeSecret) == true then
        return nil, true
    end

    ---@type any
    local cUnitAuras = _G.C_UnitAuras
    if type(cUnitAuras) ~= "table" or type(cUnitAuras.GetAuraDataBySpellName) ~= "function" then
        return false, false
    end

    for i = 1, #buffNames do
        local aura = cUnitAuras.GetAuraDataBySpellName("player", buffNames[i], "HELPFUL")
        if Safe.IsSecret(aura) then
            return nil, true
        end
        if aura ~= nil then
            return true, false
        end
    end

    return false, false
end

---@return boolean
local function hasDefensiveStance()
    local formID = Safe.TryNumber(_G.GetShapeshiftFormID)
    if formID ~= nil then
        return formID == DEFENSIVE_STANCE_FORM_ID
    end
    local formIndex = Safe.TryNumber(_G.GetShapeshiftForm)
    if formIndex ~= nil then
        return formIndex == 2
    end
    return false
end

---@return boolean
local function hasBearForm()
    local formID = Safe.TryNumber(_G.GetShapeshiftFormID)
    if formID ~= nil then
        return formID == BEAR_FORM_ID or formID == DIRE_BEAR_FORM_ID
    end
    return false
end

---@return CommanderEffectiveRole?
function Watchdog.GetDruidFormRole()
    if ns.Util.SafeUnitClass("player") ~= "DRUID" then
        return nil
    end
    local formID = Safe.TryNumber(_G.GetShapeshiftFormID)
    if formID == BEAR_FORM_ID or formID == DIRE_BEAR_FORM_ID then
        return "tank"
    elseif formID == CAT_FORM_ID or formID == MOONKIN_FORM_ID then
        return "dps"
    elseif formID == TREE_OF_LIFE_FORM_ID then
        return "healer"
    end
    return "healer"
end

---@return boolean
function Watchdog.HasActiveTankStance()
    local classFile = ns.Util.SafeUnitClass("player")
    if classFile == "PALADIN" then
        local active = hasRighteousFury()
        return active == true
    elseif classFile == "WARRIOR" then
        return hasDefensiveStance()
    elseif classFile == "DRUID" then
        return hasBearForm()
    end
    return false
end

---@param role? CommanderEffectiveRole
---@return CommanderWatchdogState
function Watchdog.Check(role)
    local effectiveRole = role or (ns.Threat and ns.Threat.GetEffectiveRole()) or "tank"
    local classFile = ns.Util.SafeUnitClass("player")

    if effectiveRole == "tank" then
        if classFile == "PALADIN" then
            local active, isSec = hasRighteousFury()
            if isSec then
                return {
                    applicable = true,
                    active = false,
                    missing = false,
                    label = nil,
                    secret = true,
                }
            end
            return {
                applicable = true,
                active = active == true,
                missing = active ~= true,
                label = active ~= true and "Righteous Fury Missing" or nil,
                icon = RIGHTEOUS_FURY_ICON,
                secret = false,
            }
        elseif classFile == "WARRIOR" then
            local active = hasDefensiveStance()
            return {
                applicable = true,
                active = active,
                missing = not active,
                label = not active and "Defensive Stance Missing" or nil,
                icon = DEFENSIVE_STANCE_ICON,
                secret = false,
            }
        elseif classFile == "DRUID" then
            local active = hasBearForm()
            return {
                applicable = true,
                active = active,
                missing = not active,
                label = not active and "Bear Form Missing" or nil,
                icon = BEAR_FORM_ICON,
                secret = false,
            }
        end
    elseif effectiveRole == "healer" then
        local rule = classFile and HEALER_BUFF_RULES[classFile] or nil
        if rule then
            local active, isSec = hasAnyPlayerBuff(rule.buffNames)
            if isSec then
                return {
                    applicable = true,
                    active = false,
                    missing = false,
                    label = nil,
                    secret = true,
                }
            end
            return {
                applicable = true,
                active = active == true,
                missing = active ~= true,
                label = active ~= true and rule.label or nil,
                icon = rule.icon,
                secret = false,
            }
        end
    end

    return {
        applicable = false,
        active = false,
        missing = false,
        label = nil,
        secret = false,
    }
end
