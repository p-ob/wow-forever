---@type string, BankerNS
local _, ns = ...

local Safe = POBCore.Safe

local DB_VERSION = 2

---@class BankerStore
local Store = {}
ns.Store = Store

---@return string key, string name, string realm, string? classFile, string? faction
local function readCurrentCharacterInfo()
    local name = Safe.TryString(_G.UnitName, "player") or "Player"
    local realm = Safe.TryString(_G.GetRealmName) or ""
    local key = realm ~= "" and (name .. "@" .. realm) or name

    local classFile = nil
    local okClass, _, englishClass = Safe.TryCall(_G.UnitClass, "player")
    if okClass and not Safe.IsSecret(englishClass) and type(englishClass) == "string" and englishClass ~= "" then
        classFile = englishClass
    end

    local faction = nil
    local okFaction, englishFaction = Safe.TryCall(_G.UnitFactionGroup, "player")
    if okFaction and not Safe.IsSecret(englishFaction) and type(englishFaction) == "string" and englishFaction ~= "" then
        faction = englishFaction
    end

    return key, name, realm, classFile, faction
end

---@param db BankerDB
---@param key string
---@param name string
---@param realm string
---@param classFile? string
---@param faction? string
---@return BankerCharacterRecord
local function ensureCharacterRecord(db, key, name, realm, classFile, faction)
    local record = db.characters[key]
    if type(record) ~= "table" then
        record = {
            name = name,
            realm = realm,
            class = classFile,
            faction = faction,
            bankItems = {},
            lastBankScan = nil,
        }
        db.characters[key] = record
    else
        if type(record.name) ~= "string" or record.name == "" then
            record.name = name
        end
        if type(record.realm) ~= "string" then
            record.realm = realm
        elseif record.realm == "" and realm ~= "" then
            record.realm = realm
        end
        if classFile then
            record.class = classFile
        end
        if faction then
            record.faction = faction
        end
        if type(record.bankItems) ~= "table" then
            record.bankItems = {}
        end
    end
    return record
end

---@param source table
---@return table<integer, integer>
local function copyPositiveItemMap(source)
    local out = {}
    if type(source) ~= "table" then
        return out
    end
    for itemID, count in pairs(source) do
        if type(itemID) == "number" and itemID > 0 and type(count) == "number" and count > 0 then
            out[itemID] = count
        end
    end
    return out
end

---@param db BankerDB
---@param charRecord BankerCharacterRecord
local function migrateLegacyCharDB(db, charRecord)
    local legacy = _G.BankerCharDB
    if type(legacy) ~= "table" or legacy.migratedToAccountDB then
        return
    end

    -- Migrate personal bank items if this character has no newer snapshot in BankerDB
    if type(legacy.bankItems) == "table" then
        local legacyScan = type(legacy.lastBankScan) == "number" and legacy.lastBankScan or nil
        local currentScan = type(charRecord.lastBankScan) == "number" and charRecord.lastBankScan or nil
        local hasCurrentItems = next(charRecord.bankItems) ~= nil
        local shouldImportBank = (currentScan == nil and not hasCurrentItems)
            or (legacyScan ~= nil and (currentScan == nil or legacyScan > currentScan))

        if shouldImportBank then
            local copied = copyPositiveItemMap(legacy.bankItems)
            if next(copied) ~= nil or legacyScan ~= nil then
                charRecord.bankItems = copied
                if legacyScan ~= nil then
                    charRecord.lastBankScan = legacyScan
                end
            end
        end
    end

    -- Migrate guild bank caches, preferring whichever snapshot is newer
    if type(legacy.guildBanks) == "table" then
        for guildKey, legacyGuild in pairs(legacy.guildBanks) do
            if type(guildKey) == "string" and guildKey ~= ""
                and type(legacyGuild) == "table"
                and type(legacyGuild.tabs) == "table"
            then
                local existingGuild = db.guildBanks[guildKey]
                local legacyScan = type(legacyGuild.lastScan) == "number" and legacyGuild.lastScan or 0
                local existingScan = (type(existingGuild) == "table" and type(existingGuild.lastScan) == "number")
                    and existingGuild.lastScan or -1

                if type(existingGuild) ~= "table" or legacyScan > existingScan then
                    local copiedTabs = {}
                    for tabIndex, tabItems in pairs(legacyGuild.tabs) do
                        if type(tabIndex) == "number" and tabIndex >= 1 and type(tabItems) == "table" then
                            copiedTabs[tabIndex] = copyPositiveItemMap(tabItems)
                        end
                    end
                    db.guildBanks[guildKey] = {
                        tabs = copiedTabs,
                        lastScan = type(legacyGuild.lastScan) == "number" and legacyGuild.lastScan or nil,
                    }
                end
            end
        end
    end

    legacy.migratedToAccountDB = true
end

---@return BankerDB
function Store.Init()
    local db = _G.BankerDB
    if type(db) ~= "table" then
        db = {
            version = DB_VERSION,
            characters = {},
            guildBanks = {},
        }
        _G.BankerDB = db
    else
        if type(db.version) ~= "number" or db.version < DB_VERSION then
            db.version = DB_VERSION
        end
        if type(db.characters) ~= "table" then
            db.characters = {}
        end
        if type(db.guildBanks) ~= "table" then
            db.guildBanks = {}
        end
    end

    local key, name, realm, classFile, faction = readCurrentCharacterInfo()
    local charRecord = ensureCharacterRecord(db, key, name, realm, classFile, faction)
    migrateLegacyCharDB(db, charRecord)

    return db
end

---@return BankerDB
function Store.GetDB()
    return Store.Init()
end

---@return string
function Store.GetCurrentCharacterKey()
    local key = readCurrentCharacterInfo()
    return key
end

---@return BankerCharacterRecord
function Store.GetCurrentCharacterRecord()
    local db = Store.Init()
    local key, name, realm, classFile, faction = readCurrentCharacterInfo()
    return ensureCharacterRecord(db, key, name, realm, classFile, faction)
end

---@param items table<integer, integer>
---@param scannedAt? integer
function Store.SetBankItems(items, scannedAt)
    local charRecord = Store.GetCurrentCharacterRecord()
    charRecord.bankItems = copyPositiveItemMap(items)
    charRecord.lastBankScan = scannedAt or (type(time) == "function" and time() or 0)
end

---@param itemID integer
---@param count integer
function Store.SetItemCount(itemID, count)
    if type(itemID) ~= "number" or itemID <= 0 then
        return
    end
    local charRecord = Store.GetCurrentCharacterRecord()
    if type(count) == "number" and count > 0 then
        charRecord.bankItems[itemID] = count
    else
        charRecord.bankItems[itemID] = nil
    end
end

---@param itemID integer
---@return integer
function Store.GetCachedCount(itemID)
    if type(itemID) ~= "number" or itemID <= 0 then
        return 0
    end
    local charRecord = Store.GetCurrentCharacterRecord()
    local count = charRecord.bankItems[itemID]
    if type(count) == "number" and count > 0 then
        return count
    end
    return 0
end

---@return boolean
function Store.HasScannedBank()
    local charRecord = Store.GetCurrentCharacterRecord()
    return charRecord.lastBankScan ~= nil
end

---@return integer[]
function Store.GetCachedItemIDs()
    local charRecord = Store.GetCurrentCharacterRecord()
    local ids = {}
    for itemID, count in pairs(charRecord.bankItems) do
        if type(itemID) == "number" and type(count) == "number" and count > 0 then
            ids[#ids + 1] = itemID
        end
    end
    return ids
end

---@param itemID integer
---@return BankerAltCountEntry[] entries, integer total
function Store.GetAltBankCounts(itemID)
    if Safe.IsSecret(itemID) or type(itemID) ~= "number" or itemID <= 0 then
        return {}, 0
    end

    local db = Store.Init()
    local currentKey, _, currentRealm, _, currentFaction = readCurrentCharacterInfo()

    ---@type BankerAltCountEntry[]
    local entries = {}
    local total = 0

    for charKey, record in pairs(db.characters) do
        if charKey ~= currentKey and type(record) == "table" and type(record.bankItems) == "table" then
            local realmMatch = currentRealm == ""
                or type(record.realm) ~= "string"
                or record.realm == ""
                or record.realm == currentRealm
            local factionMatch = not currentFaction
                or type(record.faction) ~= "string"
                or record.faction == ""
                or record.faction == currentFaction

            if realmMatch and factionMatch then
                local count = record.bankItems[itemID]
                if type(count) == "number" and count > 0 then
                    local displayName = (type(record.name) == "string" and record.name ~= "")
                        and record.name
                        or (string.match(charKey, "^([^@]+)") or charKey)
                    entries[#entries + 1] = {
                        key = charKey,
                        name = displayName,
                        count = count,
                        class = type(record.class) == "string" and record.class or nil,
                    }
                    total = total + count
                end
            end
        end
    end

    table.sort(entries, function(a, b)
        if a.count ~= b.count then
            return a.count > b.count
        end
        return a.name < b.name
    end)

    return entries, total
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

    record.tabs[tabIndex] = copyPositiveItemMap(items)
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
    _G.BankerDB = {
        version = DB_VERSION,
        characters = {},
        guildBanks = {},
    }
    _G.BankerCharDB = nil
end
