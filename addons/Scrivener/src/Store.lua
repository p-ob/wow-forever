---@type string, ScrivenerNS
local _, ns = ...

---@type ScrivenerStoreModule
---@diagnostic disable-next-line: missing-fields
local Store = {}
ns.Store = Store

local DB_VERSION = 1
local DEFAULT_MINIMAP_ANGLE = 225
local MAX_CHRONICLE_ENTRIES = 200

---@type ScrivenerBucket
local sessionBucket = nil

---@type ScrivenerChronicleEntry[]
local sessionChronicle = {}

---@type string?
local cachedCharKey = nil
local sessionRestoredThisLoad = false

---@return number
function Store.Now()
    if type(time) == "function" then
        return time()
    end
    return 0
end

---@return ScrivenerBucket
function Store.CreateEmptyBucket()
    return {
        counters = {},
        records = {},
        zones = {},
        xpByZone = {},
        dungeons = {},
        dungeonTime = {},
        dungeonXp = {},
        spells = {},
        emotes = {},
        levelSplits = {},
    }
end

---@param map table<string, number>
---@param dungeonTimeMap? table<string, number>
local function migrateLegacyDungeonKeys(map, dungeonTimeMap)
    if not (ns.Catalog and ns.Catalog.DUNGEON_PARENT_ZONE) then
        return
    end
    local toMigrate = nil
    for k, v in pairs(map) do
        local parent = ns.Catalog.DUNGEON_PARENT_ZONE[k]
        if parent and parent ~= k and type(v) == "number" then
            if not toMigrate then
                toMigrate = {}
            end
            toMigrate[k] = v
        end
    end
    if not toMigrate then
        return
    end
    for dungeonName, val in pairs(toMigrate) do
        local parent = ns.Catalog.DUNGEON_PARENT_ZONE[dungeonName]
        map[parent] = (map[parent] or 0) + val
        map[dungeonName] = nil
        if dungeonTimeMap and val > (dungeonTimeMap[dungeonName] or 0) then
            dungeonTimeMap[dungeonName] = val
        end
    end
end

---@param bucket any
---@return ScrivenerBucket
local function ensureBucket(bucket)
    if type(bucket) ~= "table" then
        return Store.CreateEmptyBucket()
    end
    if type(bucket.counters) ~= "table" then bucket.counters = {} end
    if type(bucket.records) ~= "table" then bucket.records = {} end
    if type(bucket.zones) ~= "table" then bucket.zones = {} end
    if type(bucket.xpByZone) ~= "table" then bucket.xpByZone = {} end
    if type(bucket.dungeons) ~= "table" then bucket.dungeons = {} end
    if type(bucket.dungeonTime) ~= "table" then bucket.dungeonTime = {} end
    if type(bucket.dungeonXp) ~= "table" then bucket.dungeonXp = {} end
    if type(bucket.spells) ~= "table" then bucket.spells = {} end
    if type(bucket.emotes) ~= "table" then bucket.emotes = {} end
    if type(bucket.levelSplits) ~= "table" then bucket.levelSplits = {} end

    migrateLegacyDungeonKeys(bucket.zones, bucket.dungeonTime)
    migrateLegacyDungeonKeys(bucket.xpByZone, bucket.dungeonXp)
    return bucket
end

---@return string name, string realm, string? classFile, number? level
local function getCurrentCharacterInfo()
    local safe = POBCore and POBCore.Safe
    local name, realm
    if POBCore and POBCore.Identity and POBCore.Identity.GetUnitFullName then
        local n, r = POBCore.Identity.GetUnitFullName("player")
        name = n
        realm = r
    end
    if not name and type(UnitName) == "function" then
        if safe then
            name = safe.TryString(UnitName, "player")
        else
            name = UnitName("player")
        end
    end
    if not realm and POBCore and POBCore.Identity and POBCore.Identity.GetOwnRealm then
        realm = POBCore.Identity.GetOwnRealm()
    end
    if not realm and type(GetRealmName) == "function" then
        if safe then
            realm = safe.TryString(GetRealmName)
        else
            realm = GetRealmName()
        end
    end

    local classFile = nil
    if type(UnitClass) == "function" then
        local ok, _, cf = pcall(UnitClass, "player")
        if ok and type(cf) == "string" and (not safe or not safe.IsSecret(cf)) then
            classFile = cf
        end
    end

    local level = nil
    if type(UnitLevel) == "function" then
        if safe then
            level = safe.TryNumber(UnitLevel, "player")
        else
            level = UnitLevel("player")
        end
    end

    return (name and name ~= "" and name or "Unknown"),
        (realm and realm ~= "" and realm or "Unknown"),
        classFile,
        level
end

---@return string
function Store.GetCharKey()
    if cachedCharKey then
        return cachedCharKey
    end
    local name, realm = getCurrentCharacterInfo()
    local compactRealm = realm
    if POBCore and POBCore.Identity and POBCore.Identity.CompactRealm then
        compactRealm = POBCore.Identity.CompactRealm(realm) or realm
    else
        compactRealm = string.gsub(realm, "[%s%-']", "")
    end
    cachedCharKey = name .. "-" .. compactRealm
    return cachedCharKey
end

---@return ScrivenerDB
function Store.Init()
    cachedCharKey = nil
    sessionRestoredThisLoad = false
    if type(ScrivenerDB) ~= "table" then
        ScrivenerDB = {}
    end
    local db = ScrivenerDB
    db.version = DB_VERSION
    if type(db.settings) ~= "table" then
        db.settings = {
            showMinimapButton = true,
            minimapAngle = DEFAULT_MINIMAP_ANGLE,
            activeScope = "character",
            activeCategory = "highlights",
            rosterSortKey = "time_tracked",
            showDeedToasts = true,
            showMapTrails = true,
            mapTrailScope = "character",
            mapTrailLayer = "both",
            mapTrailColorMode = "heat",
            mapTrailWindow = "all",
            mapTrailFalloffDays = 0,
            showTransitTrails = true,
            includeTaxiTrails = true,
        }
    end
    local s = db.settings
    if s.showMinimapButton == nil then s.showMinimapButton = true end
    if s.showDeedToasts == nil then s.showDeedToasts = true end
    if s.showMapTrails == nil then s.showMapTrails = true end
    if s.showTransitTrails == nil then s.showTransitTrails = true end
    if s.includeTaxiTrails == nil then s.includeTaxiTrails = s.showTransitTrails ~= false end
    if s.mapTrailScope ~= "session" and s.mapTrailScope ~= "character" and s.mapTrailScope ~= "account" then
        s.mapTrailScope = "character"
    end
    if s.mapTrailLayer ~= "both" and s.mapTrailLayer ~= "session" and s.mapTrailLayer ~= "desire" then
        s.mapTrailLayer = "both"
    end
    if s.mapTrailColorMode ~= "heat" and s.mapTrailColorMode ~= "class" then
        s.mapTrailColorMode = "heat"
    end
    if s.mapTrailWindow ~= "all" and s.mapTrailWindow ~= "30d" and s.mapTrailWindow ~= "7d" and s.mapTrailWindow ~= "today" then
        s.mapTrailWindow = "all"
    end
    if type(s.mapTrailFalloffDays) ~= "number" or s.mapTrailFalloffDays < 0 then
        s.mapTrailFalloffDays = 0
    end
    if s.mapTrailColors ~= nil and type(s.mapTrailColors) ~= "table" then
        s.mapTrailColors = nil
    end
    if type(s.minimapAngle) ~= "number" then s.minimapAngle = DEFAULT_MINIMAP_ANGLE end
    if s.activeScope ~= "session" and s.activeScope ~= "character" and s.activeScope ~= "account" then
        s.activeScope = "character"
    end
    if s.activeCategory ~= "highlights"
        and s.activeCategory ~= "deeds"
        and s.activeCategory ~= "chronicle"
        and s.activeCategory ~= "roster"
        and s.activeCategory ~= "movement"
        and s.activeCategory ~= "combat"
        and s.activeCategory ~= "economy"
        and s.activeCategory ~= "world" then
        s.activeCategory = "highlights"
    end
    if type(s.rosterSortKey) ~= "string" or not (ns.Catalog and ns.Catalog.STAT_BY_KEY[s.rosterSortKey]) then
        s.rosterSortKey = "time_tracked"
    end

    if type(db.accountDeeds) ~= "table" then
        db.accountDeeds = {}
    end

    if type(db.characters) ~= "table" then
        db.characters = {}
    end

    -- One-time fix for characters seeded with Statistic 107 (Creatures killed) instead of 108 (Critters killed)
    if not db.critterStatMigrated then
        db.critterStatMigrated = true
        for _, profile in pairs(db.characters) do
            if type(profile) == "table" then
                if type(profile.data) == "table" and type(profile.data.counters) == "table" then
                    profile.data.counters.critters_killed = nil
                end
                profile.deeds = {}
            end
        end
        db.accountDeeds = {}
    end

    -- Clean up any ghost profiles created before PLAYER_LOGIN or with a Player GUID as realm
    for k, profile in pairs(db.characters) do
        if type(k) == "string" and (
            k == "Unknown-Unknown"
            or string.find(k, "%-Player%x+$") ~= nil
            or (type(profile) == "table" and type(profile.realm) == "string" and string.find(profile.realm, "^Player%-") ~= nil)
        ) then
            db.characters[k] = nil
        end
    end

    if not sessionBucket then
        sessionBucket = Store.CreateEmptyBucket()
    end
    if type(sessionChronicle) ~= "table" then
        sessionChronicle = {}
    end

    Store.GetCharacterProfile()
    return db
end

---@return ScrivenerDB
function Store.GetDB()
    if type(ScrivenerDB) ~= "table" or type(ScrivenerDB.settings) ~= "table" then
        return Store.Init()
    end
    return ScrivenerDB
end

---@return ScrivenerSettings
function Store.GetSettings()
    return Store.GetDB().settings
end

---@return ScrivenerCharProfile
function Store.GetCharacterProfile()
    local db = Store.GetDB()
    local key = Store.GetCharKey()
    local profile = db.characters[key]
    local name, realm, classFile, level = getCurrentCharacterInfo()
    local now = Store.Now()
    if type(profile) ~= "table" then
        profile = {
            name = name,
            realm = realm,
            classFile = classFile,
            level = level,
            firstSeen = now,
            lastSeen = now,
            chronicle = {},
            deeds = {},
            trails = {},
            flightTrails = {},
            voyages = {},
            data = Store.CreateEmptyBucket(),
        }
        db.characters[key] = profile
    else
        profile.name = name
        profile.realm = realm
        if classFile then profile.classFile = classFile end
        if level and level > 0 then profile.level = level end
        profile.lastSeen = now
        if type(profile.chronicle) ~= "table" then profile.chronicle = {} end
        if type(profile.deeds) ~= "table" then profile.deeds = {} end
        if type(profile.trails) ~= "table" then profile.trails = {} end
        if type(profile.flightTrails) ~= "table" then profile.flightTrails = {} end
        if type(profile.voyages) ~= "table" then profile.voyages = {} end
        profile.data = ensureBucket(profile.data)
    end
    return profile
end

---@return ScrivenerBucket
function Store.GetSessionBucket()
    if not sessionBucket then
        sessionBucket = Store.CreateEmptyBucket()
    end
    if type(sessionChronicle) ~= "table" then
        sessionChronicle = {}
    end
    return sessionBucket
end

---@param target ScrivenerBucket
---@param source ScrivenerBucket
local function mergeBucketInto(target, source)
    for k, v in pairs(source.counters) do
        if type(v) == "number" then
            target.counters[k] = (target.counters[k] or 0) + v
        end
    end
    for k, v in pairs(source.records) do
        if type(v) == "number" and v > (target.records[k] or 0) then
            target.records[k] = v
        end
    end
    for k, v in pairs(source.zones) do
        if type(v) == "number" then
            target.zones[k] = (target.zones[k] or 0) + v
        end
    end
    for k, v in pairs(source.xpByZone) do
        if type(v) == "number" then
            target.xpByZone[k] = (target.xpByZone[k] or 0) + v
        end
    end
    for k, v in pairs(source.dungeons) do
        if type(v) == "number" then
            target.dungeons[k] = (target.dungeons[k] or 0) + v
        end
    end
    for k, v in pairs(source.dungeonTime) do
        if type(v) == "number" then
            target.dungeonTime[k] = (target.dungeonTime[k] or 0) + v
        end
    end
    for k, v in pairs(source.dungeonXp) do
        if type(v) == "number" then
            target.dungeonXp[k] = (target.dungeonXp[k] or 0) + v
        end
    end
    for k, v in pairs(source.spells) do
        if type(v) == "number" then
            target.spells[k] = (target.spells[k] or 0) + v
        end
    end
    for k, v in pairs(source.emotes) do
        if type(v) == "number" then
            target.emotes[k] = (target.emotes[k] or 0) + v
        end
    end
    for k, v in pairs(source.levelSplits) do
        if type(v) == "number" then
            target.levelSplits[k] = (target.levelSplits[k] or 0) + v
        end
    end
end

---@param scope ScrivenerScope
---@return ScrivenerBucket
function Store.GetBucketForScope(scope)
    if scope == "session" then
        return Store.GetSessionBucket()
    end
    if scope == "account" then
        local agg = Store.CreateEmptyBucket()
        local db = Store.GetDB()
        for _, profile in pairs(db.characters) do
            if type(profile) == "table" and type(profile.data) == "table" then
                mergeBucketInto(agg, ensureBucket(profile.data))
            end
        end
        return agg
    end
    return Store.GetCharacterProfile().data
end

---@param key string
---@param amount? number
function Store.Increment(key, amount)
    local delta = amount or 1
    if type(delta) ~= "number" or delta == 0 then
        return
    end
    local session = Store.GetSessionBucket()
    session.counters[key] = (session.counters[key] or 0) + delta

    local charData = Store.GetCharacterProfile().data
    charData.counters[key] = (charData.counters[key] or 0) + delta
end

--- Seeds a lifetime counter on the current character only (never modifies session),
--- keeping whichever value is higher so live progress is never lost or double-counted.
---@param key string
---@param value number
---@return boolean updated
function Store.SeedCounter(key, value)
    if type(value) ~= "number" or value <= 0 then
        return false
    end
    local charData = Store.GetCharacterProfile().data
    local current = charData.counters[key] or 0
    if value > current then
        charData.counters[key] = value
        return true
    end
    return false
end

--- Seeds a lifetime record on the current character only (never modifies session).
---@param key string
---@param value number
---@return boolean updated
function Store.SeedRecord(key, value)
    if type(value) ~= "number" or value <= 0 then
        return false
    end
    local charData = Store.GetCharacterProfile().data
    local current = charData.records[key] or 0
    if value > current then
        charData.records[key] = value
        return true
    end
    return false
end

---@param key string
---@param value number
function Store.RecordCharacterMax(key, value)
    if type(value) ~= "number" or value <= 0 then
        return
    end
    local charData = Store.GetCharacterProfile().data
    if value > (charData.records[key] or 0) then
        charData.records[key] = value
    end
end

---@param key string
---@param value number
function Store.RecordSessionMax(key, value)
    if type(value) ~= "number" or value <= 0 then
        return
    end
    local session = Store.GetSessionBucket()
    if value > (session.records[key] or 0) then
        session.records[key] = value
    end
end

---@param key string
---@param value number
function Store.RecordMax(key, value)
    Store.RecordSessionMax(key, value)
    Store.RecordCharacterMax(key, value)
end

---@param mapName "zones"|"xpByZone"|"dungeons"|"dungeonTime"|"dungeonXp"|"spells"|"emotes"|"levelSplits"
---@param entryKey string
---@param amount? number
function Store.IncrementCharacterMap(mapName, entryKey, amount)
    if type(entryKey) ~= "string" or entryKey == "" then
        return
    end
    local delta = amount or 1
    if type(delta) ~= "number" or delta == 0 then
        return
    end
    local charData = Store.GetCharacterProfile().data
    local cMap = charData[mapName]
    if type(cMap) == "table" then
        cMap[entryKey] = (cMap[entryKey] or 0) + delta
    end
end

---@param mapName "zones"|"xpByZone"|"dungeons"|"dungeonTime"|"dungeonXp"|"spells"|"emotes"|"levelSplits"
---@param entryKey string
---@param amount? number
function Store.IncrementSessionMap(mapName, entryKey, amount)
    if type(entryKey) ~= "string" or entryKey == "" then
        return
    end
    local delta = amount or 1
    if type(delta) ~= "number" or delta == 0 then
        return
    end
    local session = Store.GetSessionBucket()
    local sMap = session[mapName]
    if type(sMap) == "table" then
        sMap[entryKey] = (sMap[entryKey] or 0) + delta
    end
end

---@param mapName "zones"|"xpByZone"|"dungeons"|"dungeonTime"|"dungeonXp"|"spells"|"emotes"|"levelSplits"
---@param entryKey string
---@param amount? number
function Store.IncrementMap(mapName, entryKey, amount)
    Store.IncrementSessionMap(mapName, entryKey, amount)
    Store.IncrementCharacterMap(mapName, entryKey, amount)
end

---@param bucket ScrivenerBucket
---@param statDef ScrivenerStatDef
---@return number
function Store.GetStatValue(bucket, statDef)
    if statDef.aggregate == "max" then
        return (bucket.records and bucket.records[statDef.key]) or 0
    end
    return (bucket.counters and bucket.counters[statDef.key]) or 0
end

function Store.ResetSettings()
    local s = Store.GetSettings()
    s.showMinimapButton = true
    s.minimapAngle = DEFAULT_MINIMAP_ANGLE
    s.showDeedToasts = true
    s.showMapTrails = true
    s.mapTrailScope = "character"
    s.mapTrailLayer = "both"
    s.mapTrailColorMode = "heat"
    s.mapTrailWindow = "all"
    s.mapTrailFalloffDays = 0
    s.mapTrailColors = nil
    s.showTransitTrails = true
    s.includeTaxiTrails = true
end

function Store.ResetSession()
    sessionBucket = Store.CreateEmptyBucket()
    sessionChronicle = {}
    local profile = Store.GetCharacterProfile()
    profile.lastSession = nil
    profile.pendingReload = nil
    if ns.Trails and ns.Trails.ResetSession then
        ns.Trails.ResetSession()
    end
    if ns.Tracker and ns.Tracker.RestoreSessionState then
        ns.Tracker.RestoreSessionState({ killStreak = 0, deathlessElapsed = 0, levelElapsed = 0 })
    end
end

---@param src any
---@return any
local function deepCopy(src)
    if type(src) ~= "table" then
        return src
    end
    local out = {}
    for k, v in pairs(src) do
        out[k] = deepCopy(v)
    end
    return out
end

---@param isReload? boolean
function Store.SaveSessionSnapshot(isReload)
    local profile = Store.GetCharacterProfile()
    if isReload then
        profile.pendingReload = true
    end
    profile.lastSession = {
        bucket = deepCopy(Store.GetSessionBucket()),
        chronicle = deepCopy(sessionChronicle or {}),
        trails = (ns.Trails and ns.Trails.ExportSessionSnapshot) and ns.Trails.ExportSessionSnapshot() or nil,
        tracker = (ns.Tracker and ns.Tracker.ExportSessionState) and ns.Tracker.ExportSessionState() or nil,
        savedAt = Store.Now(),
    }
end

function Store.ClearSessionSnapshot()
    local profile = Store.GetCharacterProfile()
    profile.lastSession = nil
    profile.pendingReload = nil
end

---@return boolean restored
function Store.RestoreSessionSnapshot()
    if sessionRestoredThisLoad then
        return false
    end
    local profile = Store.GetCharacterProfile()
    local snap = profile.lastSession
    profile.pendingReload = nil
    if type(snap) ~= "table" then
        return false
    end
    sessionRestoredThisLoad = true
    sessionBucket = ensureBucket(deepCopy(snap.bucket))
    sessionChronicle = type(snap.chronicle) == "table" and deepCopy(snap.chronicle) or {}
    if ns.Trails and ns.Trails.ImportSessionSnapshot then
        ns.Trails.ImportSessionSnapshot(snap.trails)
    end
    if ns.Tracker and ns.Tracker.RestoreSessionState then
        ns.Tracker.RestoreSessionState(snap.tracker)
    end
    return true
end

---@return integer
function Store.GetCharacterCount()
    local db = Store.GetDB()
    local count = 0
    for _ in pairs(db.characters) do
        count = count + 1
    end
    return count
end

---@return { key: string, profile: ScrivenerCharProfile }[]
function Store.GetAllCharacters()
    local db = Store.GetDB()
    local out = {}
    for k, profile in pairs(db.characters) do
        if type(profile) == "table" then
            profile.data = ensureBucket(profile.data)
            if type(profile.chronicle) ~= "table" then
                profile.chronicle = {}
            end
            out[#out + 1] = { key = k, profile = profile }
        end
    end
    return out
end

---@param kind ScrivenerChronicleKind
---@param text string
---@param zone? string
---@return ScrivenerChronicleEntry?
function Store.AddChronicleEntry(kind, text, zone)
    if type(text) ~= "string" then
        return nil
    end
    local clean = string.gsub(text, "^%s*(.-)%s*$", "%1")
    if clean == "" then
        return nil
    end
    local profile = Store.GetCharacterProfile()
    ---@type ScrivenerChronicleEntry
    local entry = {
        ts = Store.Now(),
        kind = kind,
        text = clean,
        zone = (type(zone) == "string" and zone ~= "") and zone or nil,
        level = profile.level,
    }

    -- Insert newest-first into character chronicle (capped)
    if type(profile.chronicle) ~= "table" then
        profile.chronicle = {}
    end
    table.insert(profile.chronicle, 1, entry)
    while #profile.chronicle > MAX_CHRONICLE_ENTRIES do
        table.remove(profile.chronicle)
    end

    -- Insert newest-first into session chronicle (capped)
    table.insert(sessionChronicle, 1, entry)
    while #sessionChronicle > MAX_CHRONICLE_ENTRIES do
        table.remove(sessionChronicle)
    end

    return entry
end

---@param scope ScrivenerScope
---@return ScrivenerChronicleEntry[]
function Store.GetChronicleForScope(scope)
    if scope == "session" then
        return sessionChronicle
    end
    if scope == "account" then
        local merged = {}
        local chars = Store.GetAllCharacters()
        for i = 1, #chars do
            local charKey = chars[i].key
            local p = chars[i].profile
            local entries = p.chronicle or {}
            for j = 1, #entries do
                local e = entries[j]
                if type(e) == "table" and type(e.text) == "string" then
                    merged[#merged + 1] = {
                        ts = e.ts or 0,
                        kind = e.kind or "note",
                        text = e.text,
                        zone = e.zone,
                        level = e.level,
                        charName = p.name,
                        classFile = p.classFile,
                        _charKey = charKey,
                        _idx = j,
                    }
                end
            end
        end
        table.sort(merged, function(a, b)
            if (a.ts or 0) ~= (b.ts or 0) then
                return (a.ts or 0) > (b.ts or 0)
            end
            if a._charKey == b._charKey then
                return a._idx < b._idx
            end
            return a._charKey < b._charKey
        end)
        local out = {}
        for i = 1, #merged do
            local m = merged[i]
            out[i] = {
                ts = m.ts,
                kind = m.kind,
                text = m.text,
                zone = m.zone,
                level = m.level,
                charName = m.charName,
                classFile = m.classFile,
            }
        end
        return out
    end
    return Store.GetCharacterProfile().chronicle or {}
end
