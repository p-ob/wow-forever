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

local CLASSIC_CLASS_TCOORDS = {
    WARRIOR = { 0.00, 0.25, 0.00, 0.25 },
    MAGE = { 0.25, 0.50, 0.00, 0.25 },
    ROGUE = { 0.50, 0.75, 0.00, 0.25 },
    DRUID = { 0.75, 1.00, 0.00, 0.25 },
    HUNTER = { 0.00, 0.25, 0.25, 0.50 },
    SHAMAN = { 0.25, 0.50, 0.25, 0.50 },
    PRIEST = { 0.50, 0.75, 0.25, 0.50 },
    WARLOCK = { 0.75, 1.00, 0.25, 0.50 },
    PALADIN = { 0.00, 0.25, 0.50, 0.75 },
    DEATHKNIGHT = { 0.25, 0.50, 0.50, 0.75 },
    MONK = { 0.50, 0.75, 0.50, 0.75 },
    DEMONHUNTER = { 0.75, 1.00, 0.50, 0.75 },
}

local ROLE_ATLAS_CANDIDATES = {
    TANK = { "roleicon-tiny-tank", "groupfinder-icon-role-large-tank", "UI-LFG-RoleIcon-Tank-Micro" },
    HEALER = { "roleicon-tiny-healer", "groupfinder-icon-role-large-healer", "UI-LFG-RoleIcon-Healer-Micro" },
    DAMAGER = { "roleicon-tiny-dps", "groupfinder-icon-role-large-dps", "UI-LFG-RoleIcon-DPS-Micro" },
}

local ROLE_FALLBACK_TEX = {
    TANK = "0:19:22:41",
    HEALER = "20:39:1:20",
    DAMAGER = "20:39:22:41",
}

local roleIconCache = {}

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
    return 0.82, 0.74, 0.58
end

---@param text string
---@param r number
---@param g number
---@param b number
---@return string
function Util.ColorText(text, r, g, b)
    local cr = math.max(0, math.min(255, math.floor((r or 1) * 255 + 0.5)))
    local cg = math.max(0, math.min(255, math.floor((g or 1) * 255 + 0.5)))
    local cb = math.max(0, math.min(255, math.floor((b or 1) * 255 + 0.5)))
    return string.format("|cff%02x%02x%02x%s|r", cr, cg, cb, tostring(text or ""))
end

---@param text string
---@param classFile? string
---@return string
function Util.ClassColorText(text, classFile)
    local r, g, b = Util.GetClassColor(classFile)
    return Util.ColorText(text, r, g, b)
end

---@param atlas string
---@return boolean
local function atlasExists(atlas)
    ---@type any
    local cTex = _G.C_Texture
    if type(cTex) == "table" and type(cTex.GetAtlasInfo) == "function" then
        local ok, info = pcall(cTex.GetAtlasInfo, atlas)
        return ok and type(info) == "table" and type(info.width) == "number" and info.width > 0
    end
    return false
end

---@param texture any
---@param classFile? string
---@return boolean
function Util.SetClassIcon(texture, classFile)
    if not texture or type(classFile) ~= "string" or classFile == "" then
        return false
    end
    local atlas = "classicon-" .. string.lower(classFile)
    if type(texture.SetAtlas) == "function" and atlasExists(atlas) then
        if type(texture.SetTexCoord) == "function" then
            texture:SetTexCoord(0, 1, 0, 1)
        end
        texture:SetAtlas(atlas, false)
        return true
    end
    local coords = CLASSIC_CLASS_TCOORDS[classFile]
    if coords and type(texture.SetTexture) == "function" then
        texture:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
        if type(texture.SetTexCoord) == "function" then
            texture:SetTexCoord(coords[1] + 0.02, coords[2] - 0.02, coords[3] + 0.02, coords[4] - 0.02)
        end
        return true
    end
    return false
end

---@param role? string
---@param size? integer
---@return string
function Util.FormatRoleIcon(role, size)
    if role ~= "TANK" and role ~= "HEALER" and role ~= "DAMAGER" then
        return ""
    end
    local sz = size or 13
    local cacheKey = role .. ":" .. tostring(sz)
    local cached = roleIconCache[cacheKey]
    if cached ~= nil then
        return cached
    end

    ---@type any
    local cTex = _G.C_Texture
    if type(cTex) == "table" and type(cTex.GetAtlasInfo) == "function" then
        local candidates = ROLE_ATLAS_CANDIDATES[role]
        for i = 1, #candidates do
            local ok, info = pcall(cTex.GetAtlasInfo, candidates[i])
            if ok and type(info) == "table" and type(info.width) == "number" and type(info.height) == "number" and info.width > 0 and info.height > 0 then
                local w = math.floor((info.width / info.height) * sz + 0.5)
                local markup = string.format("|A:%s:%d:%d:0:-1|a", candidates[i], sz, w)
                roleIconCache[cacheKey] = markup
                return markup
            end
        end
    end

    local coords = ROLE_FALLBACK_TEX[role]
    local markup = string.format("|TInterface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES:%d:%d:0:-1:64:64:%s|t", sz, sz, coords)
    roleIconCache[cacheKey] = markup
    return markup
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
        chatFrame:AddMessage("|cffffd100Tanker:|r " .. tostring(message))
    end
end
