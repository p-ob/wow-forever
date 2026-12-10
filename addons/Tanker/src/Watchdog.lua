---@type string, TankerNS
local _, ns = ...

---@class TankerWatchdog
local Watchdog = {}
ns.Watchdog = Watchdog

local RIGHTEOUS_FURY_SPELL_ID = 25780
local RIGHTEOUS_FURY_NAME = "Righteous Fury"
local RIGHTEOUS_FURY_ICON = "Interface\\Icons\\Spell_Holy_SealOfFury"
local DEFENSIVE_STANCE_FORM_ID = 18
local DEFENSIVE_STANCE_ICON = "Interface\\Icons\\Ability_Warrior_DefensiveStance"
local BEAR_FORM_ID = 5
local DIRE_BEAR_FORM_ID = 8
local BEAR_FORM_ICON = "Interface\\Icons\\Ability_Racial_BearForm"

---@return boolean?, boolean
local function hasRighteousFury()
    ---@type any
    local cSecrets = _G.C_Secrets
    if type(cSecrets) == "table" then
        if type(cSecrets.ShouldAurasBeSecret) == "function" and cSecrets.ShouldAurasBeSecret() then
            return nil, true
        end
        if type(cSecrets.ShouldSpellAuraBeSecret) == "function" and cSecrets.ShouldSpellAuraBeSecret(RIGHTEOUS_FURY_SPELL_ID) then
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
        if ns.Util.IsSecret(aura) then
            return nil, true
        end
        if aura ~= nil then
            return true, false
        end
    end

    if type(cUnitAuras.GetAuraDataBySpellName) == "function" then
        local aura = cUnitAuras.GetAuraDataBySpellName("player", RIGHTEOUS_FURY_NAME, "HELPFUL")
        if ns.Util.IsSecret(aura) then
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
    local getFormID = _G.GetShapeshiftFormID
    if type(getFormID) == "function" then
        local formID = getFormID()
        if not ns.Util.IsSecret(formID) and type(formID) == "number" then
            return formID == DEFENSIVE_STANCE_FORM_ID
        end
    end
    local getForm = _G.GetShapeshiftForm
    if type(getForm) == "function" then
        local formIndex = getForm()
        if not ns.Util.IsSecret(formIndex) and type(formIndex) == "number" then
            return formIndex == 2
        end
    end
    return false
end

---@return boolean
local function hasBearForm()
    local getFormID = _G.GetShapeshiftFormID
    if type(getFormID) == "function" then
        local formID = getFormID()
        if not ns.Util.IsSecret(formID) and type(formID) == "number" then
            return formID == BEAR_FORM_ID or formID == DIRE_BEAR_FORM_ID
        end
    end
    return false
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

---@return TankerWatchdogState
function Watchdog.Check()
    local classFile = ns.Util.SafeUnitClass("player")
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

    return {
        applicable = false,
        active = false,
        missing = false,
        label = nil,
        secret = false,
    }
end
