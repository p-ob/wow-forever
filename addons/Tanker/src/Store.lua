---@type string, TankerNS
local _, ns = ...

---@class TankerStore
local Store = {}
ns.Store = Store

local DB_VERSION = 1

local DEFAULTS = {
    version = DB_VERSION,
    locked = false,
    role = "auto",
    hideOutOfCombat = true,
    soundAlerts = true,
    showPackStrip = true,
    showWatchdog = true,
    showHealerWatch = true,
    maxRows = 5,
    scale = 1.0,
    pinnedHealer = nil,
    point = "CENTER",
    relPoint = "CENTER",
    x = 320,
    y = -40,
}

---@param db table
local function applyDefaults(db)
    db.version = DB_VERSION
    for key, defaultVal in pairs(DEFAULTS) do
        if db[key] == nil then
            db[key] = defaultVal
        end
    end
    if db.role ~= "auto" and db.role ~= "tank" and db.role ~= "dps" then
        db.role = "auto"
    end
    if type(db.maxRows) ~= "number" or db.maxRows < 1 then
        db.maxRows = DEFAULTS.maxRows
    elseif db.maxRows > 12 then
        db.maxRows = 12
    end
    if type(db.scale) ~= "number" or db.scale < 0.5 or db.scale > 2.0 then
        db.scale = DEFAULTS.scale
    end
end

---@return TankerDB
function Store.Init()
    ---@type any
    local db = _G.TankerDB
    if type(db) ~= "table" then
        db = {}
        _G.TankerDB = db
    end
    applyDefaults(db)
    return db
end

---@return TankerDB
function Store.GetDB()
    return Store.Init()
end

---@return TankerDB
function Store.Reset()
    ---@type any
    local db = {}
    _G.TankerDB = db
    applyDefaults(db)
    return db
end

---@return TankerRoleSetting
function Store.GetRoleSetting()
    return Store.GetDB().role
end

---@param role TankerRoleSetting
---@return boolean
function Store.SetRoleSetting(role)
    if role ~= "auto" and role ~= "tank" and role ~= "dps" then
        return false
    end
    Store.GetDB().role = role
    return true
end

---@return string?
function Store.GetPinnedHealer()
    local name = Store.GetDB().pinnedHealer
    if type(name) == "string" and name ~= "" then
        return name
    end
    return nil
end

---@param name? string
function Store.SetPinnedHealer(name)
    local trimmed = ns.Util.Trim(name)
    if trimmed == "" then
        Store.GetDB().pinnedHealer = nil
    else
        Store.GetDB().pinnedHealer = trimmed
    end
end
