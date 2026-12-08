---@type string, BankerNS
local _, ns = ...

local DB_VERSION = 1

---@class BankerStore
local Store = {}
ns.Store = Store

---@return BankerCharDB
function Store.Init()
    local db = _G.BankerCharDB
    if type(db) ~= "table" then
        db = {
            version = DB_VERSION,
            bankItems = {},
            lastBankScan = nil,
            guildBanks = {},
        }
        _G.BankerCharDB = db
    else
        if type(db.version) ~= "number" then
            db.version = DB_VERSION
        end
        if type(db.bankItems) ~= "table" then
            db.bankItems = {}
        end
        if type(db.guildBanks) ~= "table" then
            db.guildBanks = {}
        end
    end
    return db
end

---@return BankerCharDB
function Store.GetDB()
    return Store.Init()
end

---@param items table<integer, integer>
---@param scannedAt? integer
function Store.SetBankItems(items, scannedAt)
    local db = Store.Init()
    local nextItems = {}
    if type(items) == "table" then
        for itemID, count in pairs(items) do
            if type(itemID) == "number" and type(count) == "number" and count > 0 then
                nextItems[itemID] = count
            end
        end
    end
    db.bankItems = nextItems
    db.lastBankScan = scannedAt or (type(time) == "function" and time() or 0)
end

---@param itemID integer
---@param count integer
function Store.SetItemCount(itemID, count)
    if type(itemID) ~= "number" or itemID <= 0 then
        return
    end
    local db = Store.Init()
    if type(count) == "number" and count > 0 then
        db.bankItems[itemID] = count
    else
        db.bankItems[itemID] = nil
    end
end

---@param itemID integer
---@return integer
function Store.GetCachedCount(itemID)
    if type(itemID) ~= "number" or itemID <= 0 then
        return 0
    end
    local db = Store.Init()
    local count = db.bankItems[itemID]
    if type(count) == "number" and count > 0 then
        return count
    end
    return 0
end

---@return boolean
function Store.HasScannedBank()
    local db = Store.Init()
    return db.lastBankScan ~= nil
end

---@return integer[]
function Store.GetCachedItemIDs()
    local db = Store.Init()
    local ids = {}
    for itemID, count in pairs(db.bankItems) do
        if type(itemID) == "number" and type(count) == "number" and count > 0 then
            ids[#ids + 1] = itemID
        end
    end
    return ids
end

---@param guildKey string
---@param tabIndex integer
---@param items table<integer, integer>
---@param scannedAt? integer
function Store.SetGuildBankTabItems(guildKey, tabIndex, items, scannedAt)
    if type(guildKey) ~= "string" or guildKey == "" then
        return
    end
    if type(tabIndex) ~= "number" or tabIndex < 1 then
        return
    end

    local db = Store.Init()
    local record = db.guildBanks[guildKey]
    if type(record) ~= "table" then
        record = {
            tabs = {},
            lastScan = nil,
        }
        db.guildBanks[guildKey] = record
    end
    if type(record.tabs) ~= "table" then
        record.tabs = {}
    end

    local nextItems = {}
    if type(items) == "table" then
        for itemID, count in pairs(items) do
            if type(itemID) == "number" and itemID > 0 and type(count) == "number" and count > 0 then
                nextItems[itemID] = count
            end
        end
    end

    record.tabs[tabIndex] = nextItems
    record.lastScan = scannedAt or (type(time) == "function" and time() or 0)
end

---@param guildKey string
---@param tabIndex integer
function Store.ClearGuildBankTab(guildKey, tabIndex)
    if type(guildKey) ~= "string" or guildKey == "" or type(tabIndex) ~= "number" then
        return
    end
    local db = Store.Init()
    local record = db.guildBanks[guildKey]
    if type(record) ~= "table" or type(record.tabs) ~= "table" then
        return
    end
    record.tabs[tabIndex] = nil
end

---@param guildKey string
---@param maxTabs integer
function Store.PruneGuildBankTabs(guildKey, maxTabs)
    if type(guildKey) ~= "string" or guildKey == "" or type(maxTabs) ~= "number" then
        return
    end
    local db = Store.Init()
    local record = db.guildBanks[guildKey]
    if type(record) ~= "table" or type(record.tabs) ~= "table" then
        return
    end
    for tabIndex in pairs(record.tabs) do
        if type(tabIndex) == "number" and tabIndex > maxTabs then
            record.tabs[tabIndex] = nil
        end
    end
end

---@param guildKey string
---@param itemID integer
---@return integer
function Store.GetGuildBankCount(guildKey, itemID)
    if type(guildKey) ~= "string" or guildKey == "" then
        return 0
    end
    if type(itemID) ~= "number" or itemID <= 0 then
        return 0
    end

    local db = Store.Init()
    local record = db.guildBanks[guildKey]
    if type(record) ~= "table" or type(record.tabs) ~= "table" then
        return 0
    end

    local total = 0
    for _, tabItems in pairs(record.tabs) do
        if type(tabItems) == "table" then
            local count = tabItems[itemID]
            if type(count) == "number" and count > 0 then
                total = total + count
            end
        end
    end
    return total
end

function Store.Reset()
    _G.BankerCharDB = {
        version = DB_VERSION,
        bankItems = {},
        lastBankScan = nil,
        guildBanks = {},
    }
end
