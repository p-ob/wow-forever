---@type string, TankerNS
local _, ns = ...

---@class TankerUtil
local Util = {}
ns.Util = Util

local FALLBACK_CLASS_COLORS = {
    WARRIOR = { 0.78, 0.61, 0.43 },
    PALADIN = { 0.96, 0.55, 0.73 },
    HUNTER = { 0.67, 0.83, 0.45 },
    ROGUE = { 1.00, 0.96, 0.41 },
    PRIEST = { 1.00, 1.00, 1.00 },
    DEATHKNIGHT = { 0.77, 0.12, 0.23 },
    SHAMAN = { 0.00, 0.44, 0.87 },
    MAGE = { 0.25, 0.78, 0.92 },
    WARLOCK = { 0.53, 0.53, 0.93 },
    MONK = { 0.00, 1.00, 0.60 },
    DRUID = { 1.00, 0.49, 0.04 },
    DEMONHUNTER = { 0.64, 0.19, 0.79 },
    EVOKER = { 0.20, 0.58, 0.50 },
}

local FALLBACK_THREAT_COLORS = {
    [0] = { 0.45, 0.75, 0.45 },
    [1] = { 0.95, 0.80, 0.15 },
    [2] = { 1.00, 0.50, 0.10 },
    [3] = { 0.92, 0.22, 0.22 },
}

---@param value any
---@return boolean
function Util.IsSecret(value)
    local fn = _G.issecretvalue
    if type(fn) == "function" then
        return fn(value) == true
    end
    return false
end

---@param ... any
---@return boolean
function Util.HasAnySecret(...)
    local fn = _G.hasanysecretvalues
    if type(fn) == "function" then
        return fn(...) == true
    end
    local count = select("#", ...)
    for i = 1, count do
        if Util.IsSecret(select(i, ...)) then
            return true
        end
    end
    return false
end

---@param unit string
---@return string?
function Util.SafeUnitName(unit)
    local cSecrets = _G.C_Secrets
    if type(cSecrets) == "table" and type(cSecrets.ShouldUnitIdentityBeSecret) == "function" then
        if cSecrets.ShouldUnitIdentityBeSecret(unit) then
            return nil
        end
    end
    local unitNameFn = _G.UnitName
    if type(unitNameFn) ~= "function" then
        return nil
    end
    local name = unitNameFn(unit)
    if Util.IsSecret(name) or type(name) ~= "string" or name == "" then
        return nil
    end
    return name
end

---@param unit string
---@return string?
function Util.SafeUnitClass(unit)
    local unitClassFn = _G.UnitClass
    if type(unitClassFn) ~= "function" then
        return nil
    end
    local _, classFile = unitClassFn(unit)
    if Util.IsSecret(classFile) or type(classFile) ~= "string" or classFile == "" then
        return nil
    end
    return classFile
end

---@param unit1 string
---@param unit2 string
---@return boolean?
function Util.SafeUnitIsUnit(unit1, unit2)
    ---@type any
    local cSecrets = _G.C_Secrets
    if type(cSecrets) == "table" then
        if type(cSecrets.CanCompareUnitTokens) == "function" then
            if not cSecrets.CanCompareUnitTokens(unit1, unit2) then
                return nil
            end
        elseif type(cSecrets.ShouldUnitComparisonBeSecret) == "function" then
            if cSecrets.ShouldUnitComparisonBeSecret(unit1, unit2) then
                return nil
            end
        end
    end
    local fn = _G.UnitIsUnit
    if type(fn) ~= "function" then
        return nil
    end
    local result = fn(unit1, unit2)
    if Util.IsSecret(result) then
        return nil
    end
    return result == true
end

---@param classFile? string
---@return number, number, number
function Util.GetClassColor(classFile)
    if type(classFile) == "string" and classFile ~= "" then
        local raidColors = _G.RAID_CLASS_COLORS
        if type(raidColors) == "table" then
            local c = raidColors[classFile]
            if type(c) == "table" and type(c.r) == "number" and type(c.g) == "number" and type(c.b) == "number" then
                return c.r, c.g, c.b
            end
        end
        local fb = FALLBACK_CLASS_COLORS[classFile]
        if fb then
            return fb[1], fb[2], fb[3]
        end
    end
    return 0.65, 0.70, 0.78
end

---@param status? integer
---@return number, number, number
function Util.GetThreatColor(status)
    local key = type(status) == "number" and status or 0
    local getColor = _G.GetThreatStatusColor
    if type(getColor) == "function" then
        local r, g, b = getColor(key)
        if not Util.HasAnySecret(r, g, b) and type(r) == "number" and type(g) == "number" and type(b) == "number" then
            return r, g, b
        end
    end
    local fb = FALLBACK_THREAT_COLORS[key] or FALLBACK_THREAT_COLORS[0]
    return fb[1], fb[2], fb[3]
end

---@param value? number
---@return string
function Util.FormatNumber(value)
    if type(value) ~= "number" or Util.IsSecret(value) then
        return "0"
    end
    local absVal = math.abs(value)
    local sign = value < 0 and "-" or ""
    if absVal >= 1000000 then
        return string.format("%s%.1fm", sign, absVal / 1000000)
    elseif absVal >= 1000 then
        return string.format("%s%.1fk", sign, absVal / 1000)
    end
    return string.format("%s%d", sign, math.floor(absVal + 0.5))
end

---@param value? number
---@return string
function Util.FormatPercent(value)
    if type(value) ~= "number" or Util.IsSecret(value) then
        return "--%"
    end
    return string.format("%d%%", math.floor(value + 0.5))
end

---@param text any
---@return string
function Util.Trim(text)
    if type(text) ~= "string" then
        return ""
    end
    return (string.match(text, "^%s*(.-)%s*$") or "")
end

---@param message string
function Util.PrintMessage(message)
    local chatFrame = _G.DEFAULT_CHAT_FRAME
    if type(chatFrame) == "table" and type(chatFrame.AddMessage) == "function" then
        chatFrame:AddMessage("|cff4fb3ffTanker:|r " .. tostring(message))
    end
end
