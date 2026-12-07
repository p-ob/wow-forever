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
        }
        _G.BankerCharDB = db
    else
        if type(db.version) ~= "number" then
            db.version = DB_VERSION
        end
        if type(db.bankItems) ~= "table" then
            db.bankItems = {}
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

function Store.Reset()
    _G.BankerCharDB = {
        version = DB_VERSION,
        bankItems = {},
        lastBankScan = nil,
    }
end
