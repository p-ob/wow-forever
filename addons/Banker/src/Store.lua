---@type string, BankerNS
local _, ns = ...

local Safe = POBCore.Safe

local DB_VERSION = 2

---@type BankerSettings
local DEFAULT_SETTINGS = {
    showZeroBankCount = true,
    showAltCounts = true,
    showGuildBankCount = true,
    showBankButtons = true,
}

---@param settings table
---@return BankerSettings
local function ensureSettings(settings)
    if type(settings) ~= "table" then
        settings = {}
    end
    for k, v in pairs(DEFAULT_SETTINGS) do
        if settings[k] == nil then
            settings[k] = v
        end
    end
    return settings
end

---@class BankerStore
local Store = {}
ns.Store = Store

---@class BankerCharacterIdentity
---@field key string
---@field name string
---@field realm string
---@field class? string
---@field faction? string

---@type BankerCharacterIdentity?
local cachedIdentity = nil

---@param existing? string
---@param candidate? string
---@return string?
local function pickBestName(existing, candidate)
    if type(candidate) ~= "string" or candidate == "" then
        return existing
    end
    if type(existing) ~= "string" or existing == "" then
        return candidate
    end
    -- Prefer WoW: Forever full "First Last" name over first-name-only variant
    if existing:find(" ", 1, true) and not candidate:find(" ", 1, true) then
        local firstWord = existing:match("^([^%s]+)")
        if firstWord and firstWord:lower() == candidate:lower() then
            return existing
        end
    end
    return candidate
end

---@return BankerCharacterIdentity?
local function readCurrentCharacterInfo()
    local guid = Safe.TryString(_G.UnitGUID, "player")
    local realm = Safe.TryString(_G.GetRealmName) or ""

    local name = nil
    if guid then
        local okInfo, _, _, _, _, _, infoName, infoRealm = Safe.TryCall(_G.GetPlayerInfoByGUID, guid)
        if okInfo then
            if not Safe.IsSecret(infoName) and type(infoName) == "string" and infoName ~= "" then
                name = infoName
            end
            if realm == "" and not Safe.IsSecret(infoRealm) and type(infoRealm) == "string" and infoRealm ~= "" then
                realm = infoRealm
            end
        end
    end

    if not name then
        local okFull, fullName, fullRealm = Safe.TryCall(_G.UnitFullName, "player")
        if okFull then
            if not Safe.IsSecret(fullName) and type(fullName) == "string" and fullName ~= "" then
                name = fullName
            end
            if realm == "" and not Safe.IsSecret(fullRealm) and type(fullRealm) == "string" and fullRealm ~= "" then
                realm = fullRealm
            end
        end
    end

    if not name then
        local okName, firstName, secondVal = Safe.TryCall(_G.UnitName, "player")
        if okName and not Safe.IsSecret(firstName) and type(firstName) == "string" and firstName ~= "" then
            if not Safe.IsSecret(secondVal) and type(secondVal) == "string" and secondVal ~= "" and secondVal ~= realm then
                -- WoW: Forever returns first name and surname separately from UnitName
                name = firstName .. " " .. secondVal
            else
                name = firstName
            end
        end
    end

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

    local liveKey = nil
    if guid then
        liveKey = guid
    elseif name then
        liveKey = realm ~= "" and (name .. "@" .. realm) or name
    end

    if not liveKey then
        return cachedIdentity
    end

    if cachedIdentity and cachedIdentity.key == liveKey then
        cachedIdentity.name = pickBestName(cachedIdentity.name, name) or cachedIdentity.name
        if realm ~= "" then
            cachedIdentity.realm = realm
        end
        if classFile then
            cachedIdentity.class = classFile
        end
        if faction then
            cachedIdentity.faction = faction
        end
        return cachedIdentity
    end

    cachedIdentity = {
        key = liveKey,
        name = name or liveKey,
        realm = realm,
        class = classFile,
        faction = faction,
    }
    return cachedIdentity
end

---@param db BankerDB
---@param identity BankerCharacterIdentity
---@return BankerCharacterRecord
local function ensureCharacterRecord(db, identity)
    local record = db.characters[identity.key]
    if type(record) ~= "table" then
        record = {
            name = identity.name,
            realm = identity.realm,
            class = identity.class,
            faction = identity.faction,
            bankItems = {},
            lastBankScan = nil,
        }
        db.characters[identity.key] = record
    else
        local bestName = pickBestName(record.name, identity.name)
        if bestName then
            record.name = bestName
        end
        if type(record.realm) ~= "string" then
            record.realm = identity.realm
        elseif identity.realm ~= "" then
            record.realm = identity.realm
        end
        if identity.class then
            record.class = identity.class
        end
        if identity.faction then
            record.faction = identity.faction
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
    local clearedAt = type(db.cacheClearedAt) == "number" and db.cacheClearedAt or nil
    if type(legacy.bankItems) == "table" then
        local legacyScan = type(legacy.lastBankScan) == "number" and legacy.lastBankScan or nil
        local blockedByClear = clearedAt ~= nil and (legacyScan == nil or legacyScan <= clearedAt)
        local currentScan = type(charRecord.lastBankScan) == "number" and charRecord.lastBankScan or nil
        local hasCurrentItems = next(charRecord.bankItems) ~= nil
        local shouldImportBank = (not blockedByClear)
            and ((currentScan == nil and not hasCurrentItems)
                or (legacyScan ~= nil and (currentScan == nil or legacyScan > currentScan)))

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
                local legacyScan = type(legacyGuild.lastScan) == "number" and legacyGuild.lastScan or nil
                local blockedByClear = clearedAt ~= nil and (legacyScan == nil or legacyScan <= clearedAt)
                local existingScan = (type(existingGuild) == "table" and type(existingGuild.lastScan) == "number")
                    and existingGuild.lastScan or -1

                if (not blockedByClear) and (type(existingGuild) ~= "table" or (legacyScan or 0) > existingScan) then
                    local copiedTabs = {}
                    for tabIndex, tabItems in pairs(legacyGuild.tabs) do
                        if type(tabIndex) == "number" and tabIndex >= 1 and type(tabItems) == "table" then
                            copiedTabs[tabIndex] = copyPositiveItemMap(tabItems)
                        end
                    end
                    db.guildBanks[guildKey] = {
                        tabs = copiedTabs,
                        lastScan = legacyScan,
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
            settings = ensureSettings({}),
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
        db.settings = ensureSettings(db.settings)
    end

    local identity = readCurrentCharacterInfo()
    if identity then
        local charRecord = ensureCharacterRecord(db, identity)
        migrateLegacyCharDB(db, charRecord)
    end

    return db
end

---@return BankerDB
function Store.GetDB()
    return Store.Init()
end

---@return string?
function Store.GetCurrentCharacterKey()
    local identity = readCurrentCharacterInfo()
    return identity and identity.key or nil
end

---@return BankerCharacterRecord?
function Store.GetCurrentCharacterRecord()
    local db = Store.Init()
    local identity = readCurrentCharacterInfo()
    if not identity then
        return nil
    end
    return ensureCharacterRecord(db, identity)
end

---@param items table<integer, integer>
---@param scannedAt? integer
function Store.SetBankItems(items, scannedAt)
    local charRecord = Store.GetCurrentCharacterRecord()
    if not charRecord then
        return
    end
    charRecord.bankItems = copyPositiveItemMap(items)
    charRecord.lastBankScan = scannedAt or (type(time) == "function" and time() or 0)
    if ns.SettingsUI and ns.SettingsUI.RefreshIfShown then
        ns.SettingsUI.RefreshIfShown()
    end
end

---@param itemID integer
---@param count integer
function Store.SetItemCount(itemID, count)
    if type(itemID) ~= "number" or itemID <= 0 then
        return
    end
    local charRecord = Store.GetCurrentCharacterRecord()
    if not charRecord then
        return
    end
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
    if not charRecord then
        return 0
    end
    local count = charRecord.bankItems[itemID]
    if type(count) == "number" and count > 0 then
        return count
    end
    return 0
end

---@return boolean
function Store.HasScannedBank()
    local charRecord = Store.GetCurrentCharacterRecord()
    return charRecord ~= nil and charRecord.lastBankScan ~= nil
end

---@return integer[]
function Store.GetCachedItemIDs()
    local charRecord = Store.GetCurrentCharacterRecord()
    if not charRecord then
        return {}
    end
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
    local identity = readCurrentCharacterInfo()
    if not identity
        or type(identity.realm) ~= "string" or identity.realm == ""
        or type(identity.faction) ~= "string" or identity.faction == ""
    then
        return {}, 0
    end

    ---@type BankerAltCountEntry[]
    local entries = {}
    local total = 0

    for charKey, record in pairs(db.characters) do
        if charKey ~= identity.key and type(record) == "table" and type(record.bankItems) == "table" then
            local realmMatch = type(record.realm) == "string"
                and record.realm ~= ""
                and record.realm == identity.realm
            local factionMatch = type(record.faction) == "string"
                and record.faction ~= ""
                and record.faction == identity.faction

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
    if ns.SettingsUI and ns.SettingsUI.RefreshIfShown then
        ns.SettingsUI.RefreshIfShown()
    end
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

---@return BankerSettings
function Store.GetSettings()
    local db = _G.BankerDB
    if type(db) == "table" and type(db.settings) == "table" then
        return db.settings
    end
    db = Store.Init()
    db.settings = ensureSettings(db.settings)
    return db.settings
end

---@param key string
---@return boolean
function Store.GetSetting(key)
    local db = _G.BankerDB
    local settings = (type(db) == "table" and type(db.settings) == "table") and db.settings or Store.GetSettings()
    if settings[key] ~= nil then
        return settings[key] == true
    end
    return DEFAULT_SETTINGS[key] == true
end

---@param key string
---@param value boolean
function Store.SetSetting(key, value)
    if DEFAULT_SETTINGS[key] == nil then
        return
    end
    local settings = Store.GetSettings()
    settings[key] = value and true or false
end

function Store.ResetSettings()
    local db = Store.Init()
    db.settings = ensureSettings({})
end

---@return integer charCount, integer guildCount, boolean currentScanned
function Store.GetCacheSummary()
    local db = Store.Init()
    local chars = 0
    for _, record in pairs(db.characters) do
        if type(record) == "table" and (record.lastBankScan ~= nil or (type(record.bankItems) == "table" and next(record.bankItems) ~= nil)) then
            chars = chars + 1
        end
    end
    local guilds = 0
    for _, record in pairs(db.guildBanks) do
        if type(record) == "table" and type(record.tabs) == "table" and next(record.tabs) ~= nil then
            guilds = guilds + 1
        end
    end
    return chars, guilds, Store.HasScannedBank()
end

function Store.ClearCache()
    local db = Store.Init()
    db.characters = {}
    db.guildBanks = {}
    db.cacheClearedAt = (type(time) == "function" and time()) or 1
    local identity = readCurrentCharacterInfo()
    if identity then
        ensureCharacterRecord(db, identity)
    end
end

function Store.Reset()
    cachedIdentity = nil
    _G.BankerDB = {
        version = DB_VERSION,
        characters = {},
        guildBanks = {},
        settings = ensureSettings({}),
    }
    _G.BankerCharDB = nil
end
