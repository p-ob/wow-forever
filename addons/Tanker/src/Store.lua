---@type string, TankerNS
local _, ns = ...

---@class TankerStore
local Store = {}
ns.Store = Store

local DB_VERSION = 2
local CHAR_DB_VERSION = 1

local DEFAULTS = {
    version = DB_VERSION,
    locked = false,
    hideOutOfCombat = true,
    soundAlerts = true,
    showPackStrip = true,
    showWatchdog = true,
    showHealerWatch = true,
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
}

---@param value any
---@return boolean
local function isValidRole(value)
    return value == "auto" or value == "tank" or value == "dps"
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
---@param accountDB? table
---@param isNewCharDB boolean
local function applyCharDefaults(charDB, accountDB, isNewCharDB)
    if isNewCharDB and type(accountDB) == "table" then
        -- One-time migration of legacy account-wide role/pinnedHealer into the first
        -- character that loads, then clear them from TankerDB so they don't bleed onto alts.
        if isValidRole(accountDB.role) then
            charDB.role = accountDB.role
        end
        if type(accountDB.pinnedHealer) == "string" then
            local trimmed = ns.Util.Trim(accountDB.pinnedHealer)
            if trimmed ~= "" then
                charDB.pinnedHealer = trimmed
            end
        end
        accountDB.role = nil
        accountDB.pinnedHealer = nil
    end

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
end

---@return TankerDB, TankerCharDB
local function ensureDBs()
    ---@type any
    local db = _G.TankerDB
    if type(db) ~= "table" then
        db = {}
        _G.TankerDB = db
    end
    applyDefaults(db)

    ---@type any
    local charDB = _G.TankerCharDB
    local isNewCharDB = type(charDB) ~= "table" or charDB.version == nil
    if type(charDB) ~= "table" then
        charDB = {}
        _G.TankerCharDB = charDB
    end
    applyCharDefaults(charDB, db, isNewCharDB)

    return db, charDB
end

---@return TankerDB
function Store.Init()
    local db = ensureDBs()
    return db
end

---@return TankerDB
function Store.GetDB()
    local db = ensureDBs()
    return db
end

---@return TankerCharDB
function Store.GetCharDB()
    local _, charDB = ensureDBs()
    return charDB
end

---@return TankerDB
function Store.Reset()
    ---@type any
    local db = {}
    _G.TankerDB = db
    applyDefaults(db)

    ---@type any
    local charDB = {}
    _G.TankerCharDB = charDB
    applyCharDefaults(charDB, nil, false)

    return db
end

---@return TankerRoleSetting
function Store.GetRoleSetting()
    return Store.GetCharDB().role
end

---@param role TankerRoleSetting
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
