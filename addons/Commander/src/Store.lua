---@type string, CommanderNS
local _, ns = ...

---@class CommanderStore
local Store = {}
ns.Store = Store

local DB_VERSION = 1
local CHAR_DB_VERSION = 1

local DEFAULTS = {
    version = DB_VERSION,
    locked = false,
    hideOutOfCombat = true,
    soundAlerts = true,
    showPackStrip = true,
    showWatchdog = true,
    showGroupWatch = true,
    showDispelWatch = true,
    maxRows = 5,
    scale = 1.0,
    point = "TOP",
    relPoint = "CENTER",
    x = 320,
    y = 30,
}

local CHAR_DEFAULTS = {
    version = CHAR_DB_VERSION,
    role = "auto",
    pinnedHealer = nil,
    pinnedTank = nil,
}

---@param value any
---@return boolean
local function isValidRole(value)
    return value == "auto" or value == "tank" or value == "healer" or value == "dps"
end

---@param db table
local function applyDefaults(db)
    db.version = DB_VERSION
    for key, defaultVal in pairs(DEFAULTS) do
        if db[key] == nil then
            db[key] = defaultVal
        end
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

---@param charDB table
local function applyCharDefaults(charDB)
    charDB.version = CHAR_DB_VERSION
    for key, defaultVal in pairs(CHAR_DEFAULTS) do
        if charDB[key] == nil then
            charDB[key] = defaultVal
        end
    end
    if not isValidRole(charDB.role) then
        charDB.role = "auto"
    end
    if type(charDB.pinnedHealer) == "string" then
        local trimmed = ns.Util.Trim(charDB.pinnedHealer)
        charDB.pinnedHealer = trimmed ~= "" and trimmed or nil
    else
        charDB.pinnedHealer = nil
    end
    if type(charDB.pinnedTank) == "string" then
        local trimmed = ns.Util.Trim(charDB.pinnedTank)
        charDB.pinnedTank = trimmed ~= "" and trimmed or nil
    else
        charDB.pinnedTank = nil
    end
end

---@return CommanderDB, CommanderCharDB
local function ensureDBs()
    ---@type any
    local db = _G.CommanderDB
    if type(db) ~= "table" then
        db = {}
        _G.CommanderDB = db
    end
    applyDefaults(db)

    ---@type any
    local charDB = _G.CommanderCharDB
    if type(charDB) ~= "table" then
        charDB = {}
        _G.CommanderCharDB = charDB
    end
    applyCharDefaults(charDB)

    return db, charDB
end

---@return CommanderDB
function Store.Init()
    local db = ensureDBs()
    return db
end

---@return CommanderDB
function Store.GetDB()
    local db = ensureDBs()
    return db
end

---@return CommanderCharDB
function Store.GetCharDB()
    local _, charDB = ensureDBs()
    return charDB
end

---@return CommanderDB
function Store.Reset()
    ---@type any
    local db = {}
    _G.CommanderDB = db
    applyDefaults(db)

    ---@type any
    local charDB = {}
    _G.CommanderCharDB = charDB
    applyCharDefaults(charDB)

    return db
end

---@return CommanderRoleSetting
function Store.GetRoleSetting()
    return Store.GetCharDB().role
end

---@param role CommanderRoleSetting
---@return boolean
function Store.SetRoleSetting(role)
    if not isValidRole(role) then
        return false
    end
    Store.GetCharDB().role = role
    return true
end

---@return string?
function Store.GetPinnedHealer()
    local name = Store.GetCharDB().pinnedHealer
    if type(name) == "string" and name ~= "" then
        return name
    end
    return nil
end

---@param name? string
function Store.SetPinnedHealer(name)
    local trimmed = ns.Util.Trim(name)
    if trimmed == "" then
        Store.GetCharDB().pinnedHealer = nil
    else
        Store.GetCharDB().pinnedHealer = trimmed
    end
end

---@return string?
function Store.GetPinnedTank()
    local name = Store.GetCharDB().pinnedTank
    if type(name) == "string" and name ~= "" then
        return name
    end
    return nil
end

---@param name? string
function Store.SetPinnedTank(name)
    local trimmed = ns.Util.Trim(name)
    if trimmed == "" then
        Store.GetCharDB().pinnedTank = nil
    else
        Store.GetCharDB().pinnedTank = trimmed
    end
end
