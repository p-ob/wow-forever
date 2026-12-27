---@type string, AzerotchiNS
local _, ns = ...

local C = ns.C
local EV = C.EVENT
local SLOT = C.SLOT

---@type AzerotchiStoreModule
---@diagnostic disable-next-line: missing-fields
local Store = {}
ns.Store = Store

Store.SCHEMA_VERSION = 1
Store.MAX_LOG_ENTRIES = 80
Store.MAX_NAME_LENGTH = 20
Store.MAX_PETS_PER_CHAR = 3
Store.MAX_GUESTBOOK_ENTRIES = 30
Store.DAYCARE_RECOVERY_PER_HOUR = 25
Store.POWER_ON_ABSENCE_SECONDS = 4 * 3600

local VALID_LOG_KINDS = {
    milestone = true,
    mood = true,
    care = true,
    world = true,
}

---@return number
function Store.Now()
    if type(GetServerTime) == "function" then
        return GetServerTime()
    end
    if type(time) == "function" then
        return time()
    end
    return 0
end

local Safe = POBCore.Safe
local cachedCharKey = nil
local cachedCharName = nil
local cachedCharRealm = nil

---@param v any
---@return boolean
local function isSecret(v)
    return Safe.IsSecret(v)
end

---@return string?
local function getResolvedCharKey()
    local name = nil
    if type(UnitName) == "function" then
        name = UnitName("player")
    end
    local realm = nil
    if type(GetRealmName) == "function" then
        realm = GetRealmName()
    end

    if isSecret(name) then
        name = nil
    end
    if isSecret(realm) then
        realm = nil
    end

    if type(name) == "string" and name ~= "" and name ~= "Unknown" and type(realm) == "string" and realm ~= "" then
        if name ~= cachedCharName or realm ~= cachedCharRealm or not cachedCharKey then
            cachedCharName = name
            cachedCharRealm = realm
            cachedCharKey = name .. "-" .. realm
        end
        return cachedCharKey
    end
    if cachedCharKey then
        return cachedCharKey
    end
    return nil
end

---@return string
function Store.GetCharKey()
    local resolved = getResolvedCharKey()
    if resolved then
        return resolved
    end
    local name = (type(UnitName) == "function") and UnitName("player") or nil
    local realm = (type(GetRealmName) == "function") and GetRealmName() or nil
    if isSecret(name) then name = nil end
    if isSecret(realm) then realm = nil end
    local safeName = (type(name) == "string" and name ~= "") and name or "Unknown"
    local safeRealm = (type(realm) == "string" and realm ~= "") and realm or "Realm"
    return safeName .. "-" .. safeRealm
end

---Returns the last recorded unix timestamp for a character (used for per-character 4h absence power-on, #396).
---@param charKey? string
---@return integer?
function Store.GetLastSeen(charKey)
    local db = Store.GetDB()
    if type(db.lastSeenByChar) ~= "table" then
        return nil
    end
    local key = charKey or Store.GetCharKey()
    local ts = db.lastSeenByChar[key]
    return (type(ts) == "number") and ts or nil
end

---Updates the per-character last-seen timestamp and returns the previous timestamp and elapsed seconds (#396).
---@param now? number
---@param charKey? string
---@return integer? previousLastSeen
---@return number? elapsedSeconds
function Store.TouchLastSeen(now, charKey)
    local db = Store.GetDB()
    if type(db.lastSeenByChar) ~= "table" then
        db.lastSeenByChar = {}
    end
    local key = charKey or Store.GetCharKey()
    local ts = math.floor(now or Store.Now())
    local prev = (type(db.lastSeenByChar[key]) == "number") and db.lastSeenByChar[key] or nil
    db.lastSeenByChar[key] = ts
    local elapsed = prev and math.max(0, ts - prev) or nil
    return prev, elapsed
end

---Returns true when the character has been away for at least `Store.POWER_ON_ABSENCE_SECONDS` (4 hours, #396).
---@param now? number
---@param charKey? string
---@return boolean shouldPowerOn
---@return number elapsedSeconds
function Store.WasAwayForPowerOn(now, charKey)
    local prev = Store.GetLastSeen(charKey)
    if not prev then
        return false, 0
    end
    local ts = math.floor(now or Store.Now())
    local elapsed = math.max(0, ts - prev)
    return elapsed >= Store.POWER_ON_ABSENCE_SECONDS, elapsed
end

---@param val any
---@return any
local function deepCopy(val)
    if type(val) ~= "table" then
        return val
    end
    local out = {}
    for k, v in pairs(val) do
        out[k] = deepCopy(v)
    end
    return out
end

---@return AzerotchiSettings
local function defaultSettings()
    return {
        containedOnly = false,
        autoContainInCombat = true,
        calmCooldownSec = 180,
        roamPerch = "multi",
        soundEnabled = true,
        quietInCombat = true,
        soundChannel = "SFX",
        minimized = false,
        lockPosition = false,
        combatShellMode = "stay",
        combatGearEnabled = true,
        backdropMode = "auto",
        dayNightEnabled = true,
        weatherEnabled = true,
        holidayMode = "auto",
        socialMode = "all",
        showPeerTooltip = true,
        notifyOutdatedVersion = true,
        welcomeSeen = false,
        showMinimapButton = true,
        minimapAngle = 195,
        shellScale = 1.0,
        point = nil,
        relPoint = nil,
        x = nil,
        y = nil,
    }
end

---@return AzerotchiDB
local function defaultDB()
    return {
        version = Store.SCHEMA_VERSION,
        nextPetNum = 1,
        settings = defaultSettings(),
        pets = {},
        petOrder = {},
        lastActivePetId = nil,
        activeByChar = {},
        lastSeenByChar = {},
        discoveredBackdrops = { forest = 1 },
        milestones = {},
        releasedPets = {},
        socialPlaymates = {},
        socialGuestbook = {},
    }
end

---@param db AzerotchiDB
local function normalizeDB(db)
    if type(db.version) ~= "number" then
        db.version = Store.SCHEMA_VERSION
    end
    if type(db.nextPetNum) ~= "number" or db.nextPetNum < 1 then
        db.nextPetNum = 1
    end
    if type(db.settings) ~= "table" then
        db.settings = defaultSettings()
    else
        local defs = defaultSettings()
        for k, v in pairs(defs) do
            if db.settings[k] == nil then
                db.settings[k] = v
            end
        end
    end
    if type(db.pets) ~= "table" then
        db.pets = {}
    else
        for _, pet in pairs(db.pets) do
            if type(pet) == "table" then
                if pet.paused == nil then
                    pet.paused = false
                end
                if type(pet.log) ~= "table" then
                    pet.log = {}
                else
                    while #pet.log > Store.MAX_LOG_ENTRIES do
                        table.remove(pet.log, 1)
                    end
                end
            end
        end
    end
    if type(db.petOrder) ~= "table" then
        db.petOrder = {}
    end
    if type(db.activeByChar) ~= "table" then
        db.activeByChar = {}
    else
        for ck, pid in pairs(db.activeByChar) do
            local p = type(pid) == "string" and db.pets[pid] or nil
            if not p or p.ownerChar ~= ck then
                db.activeByChar[ck] = nil
            end
        end
    end
    if type(db.lastSeenByChar) ~= "table" then
        db.lastSeenByChar = {}
    end
    if type(db.discoveredBackdrops) ~= "table" then
        db.discoveredBackdrops = { forest = 1 }
    elseif not db.discoveredBackdrops.forest then
        db.discoveredBackdrops.forest = 1
    end
    if type(db.milestones) ~= "table" then
        db.milestones = {}
    end
    if type(db.socialPlaymates) ~= "table" then
        db.socialPlaymates = {}
    end
    if type(db.socialGuestbook) ~= "table" then
        db.socialGuestbook = {}
    else
        for i = #db.socialGuestbook, 1, -1 do
            local entry = db.socialGuestbook[i]
            if type(entry) ~= "table" or type(entry.ownerKey) ~= "string" or entry.ownerKey == "" then
                table.remove(db.socialGuestbook, i)
            end
        end
        while #db.socialGuestbook > Store.MAX_GUESTBOOK_ENTRIES do
            table.remove(db.socialGuestbook)
        end
    end
    if type(db.releasedPets) ~= "table" then
        db.releasedPets = {}
    end
    if db.settings.socialMode ~= "all" and db.settings.socialMode ~= "party" and db.settings.socialMode ~= "off" then
        db.settings.socialMode = "all"
    end
    -- Clean up legacy artStyle setting removed after completing the Storybook overhaul (#461)
    rawset(db.settings, "artStyle", nil)
    if db.settings.backdropMode ~= "auto" then
        local info = ns.Assets and ns.Assets.GetBackdropInfo and ns.Assets.GetBackdropInfo(db.settings.backdropMode)
        if not info or not db.discoveredBackdrops[db.settings.backdropMode] then
            db.settings.backdropMode = "auto"
        end
    end
end

---@return string?
local function getPlayerFaction()
    if type(UnitFactionGroup) == "function" then
        local f = UnitFactionGroup("player")
        if not isSecret(f) and type(f) == "string" then
            return f
        end
    end
    return nil
end

---@return boolean
local function isPlayerResting()
    if type(IsResting) == "function" and IsResting() == true then
        return true
    end
    if ns.Hooks and ns.Hooks.IsAtCampfire and ns.Hooks.IsAtCampfire() then
        return true
    end
    return false
end

---Ticks a pet at `now` and notifies `ns.OnPetUpdated` if a transition occurred.
---@param pet AzerotchiPet
---@param now number
---@param opts? { faction?: string, resting?: boolean }
---@return AzerotchiTickResult
local function tickPetAndNotify(pet, now, opts)
    local faction = (opts and opts.faction) or getPlayerFaction()
    local resting = opts and opts.resting
    if resting == nil then
        resting = isPlayerResting()
    end
    local result = ns.Sim.TickPet(pet, now, {
        faction = faction,
        resting = resting,
    })
    if ns.OnPetUpdated then
        ns.OnPetUpdated(pet, result)
    end
    return result
end

---Resumes a pet if it was paused (or was not the last active session pet) without
---charging paused elapsed time, while preserving legitimate offline decay for the
---pet that remained active across sessions.
---@param now? number
---@param charKey? string
---@return AzerotchiPet?
function Store.ActivateSessionPet(now, charKey)
    -- If player identity is not yet available (e.g. cold ADDON_LOADED before PLAYER_LOGIN),
    -- do not pause or clear db.lastActivePetId so offline decay is preserved on PLAYER_LOGIN.
    if charKey == nil and getResolvedCharKey() == nil then
        return nil
    end
    local db = Store.GetDB()
    local ts = now or Store.Now()
    local active = Store.GetActivePet(charKey)

    if db.lastActivePetId and (not active or db.lastActivePetId ~= active.id) then
        local prevSessionPet = db.pets[db.lastActivePetId]
        if prevSessionPet then
            prevSessionPet.paused = true
        end
    end

    if not active then
        db.lastActivePetId = nil
        return nil
    end

    local wasSameActiveSession = (db.lastActivePetId == active.id) and (active.paused ~= true)
    if not wasSameActiveSession then
        -- Pet was paused in the Menagerie or belongs to a different character than the last session.
        active.lastTickAt = ts
        active.paused = false
    elseif not active.lastTickAt or active.lastTickAt == 0 then
        active.lastTickAt = ts
    end

    db.lastActivePetId = active.id
    return active
end

---@param now? number
---@return AzerotchiDB
function Store.Init(now)
    cachedCharKey = nil
    cachedCharName = nil
    cachedCharRealm = nil
    if type(AzerotchiDB) ~= "table" then
        AzerotchiDB = defaultDB()
    else
        normalizeDB(AzerotchiDB)
    end
    Store.ActivateSessionPet(now)
    return AzerotchiDB
end

---@return AzerotchiDB
function Store.GetDB()
    if type(AzerotchiDB) ~= "table" then
        return Store.Init()
    end
    return AzerotchiDB
end

---@return AzerotchiSettings
function Store.GetSettings()
    return Store.GetDB().settings
end

---@param petId? string
---@return AzerotchiPet?
function Store.GetPet(petId)
    if type(petId) ~= "string" then
        return nil
    end
    return Store.GetDB().pets[petId]
end

---@param pet? AzerotchiPet
---@param charKey? string
---@return boolean
function Store.IsOwnedBy(pet, charKey)
    if type(pet) ~= "table" then
        return false
    end
    local key = charKey or Store.GetCharKey()
    return pet.ownerChar == key
end

---Returns companions owned by the given character (defaults to the current character).
---@param charKey? string
---@return AzerotchiPet[]
function Store.ListPets(charKey)
    local db = Store.GetDB()
    local key = charKey or Store.GetCharKey()
    ---@type AzerotchiPet[]
    local out = {}
    for i = 1, #db.petOrder do
        local pet = db.pets[db.petOrder[i]]
        if pet and pet.ownerChar == key then
            out[#out + 1] = pet
        end
    end
    return out
end

---Iterates account-wide companion records in order without deep-copying (read-only callers only).
---@param fn fun(pet: AzerotchiPet): boolean?
function Store.ForEachAccountPet(fn)
    if type(fn) ~= "function" then
        return
    end
    local db = Store.GetDB()
    for i = 1, #db.petOrder do
        local pet = db.pets[db.petOrder[i]]
        if pet and fn(pet) == true then
            return
        end
    end
end

---Returns detached read-only deep copies of account-wide companion records (preserving ownerChar metadata for future cross-character interactions).
---@return AzerotchiPet[]
function Store.ListAccountPets()
    local db = Store.GetDB()
    ---@type AzerotchiPet[]
    local out = {}
    for i = 1, #db.petOrder do
        local pet = db.pets[db.petOrder[i]]
        if pet then
            out[#out + 1] = deepCopy(pet)
        end
    end
    return out
end

---@param charKey? string
---@return string?
function Store.GetActivePetId(charKey)
    local db = Store.GetDB()
    local key = charKey or Store.GetCharKey()
    local petId = db.activeByChar[key]
    if petId and db.pets[petId] and Store.IsOwnedBy(db.pets[petId], key) then
        return petId
    end
    return nil
end

---@param charKey? string
---@return AzerotchiPet?
function Store.GetActivePet(charKey)
    local petId = Store.GetActivePetId(charKey)
    if not petId then
        return nil
    end
    return Store.GetPet(petId)
end

---Returns the character key currently adventuring with `petId`, or nil if the companion is relaxing in Daycare.
---@param petId? string
---@return string?
function Store.GetPetActiveChar(petId)
    if type(petId) ~= "string" then
        return nil
    end
    local db = Store.GetDB()
    if not db.pets[petId] then
        return nil
    end
    for ck, pid in pairs(db.activeByChar) do
        if pid == petId then
            return ck
        end
    end
    return nil
end

---Returns true when the companion exists and is relaxing in the Account-Wide Daycare.
---@param petId? string
---@return boolean
function Store.IsPetInDaycare(petId)
    if type(petId) ~= "string" then
        return false
    end
    local db = Store.GetDB()
    if not db.pets[petId] then
        return false
    end
    return Store.GetPetActiveChar(petId) == nil
end

---Gently restores Fullness, Energy, and Mood for non-egg companions relaxing in Daycare.
---@param pet AzerotchiPet
---@param now number
local function applyDaycareRest(pet, now)
    if type(pet) ~= "table" or pet.stage == "egg" then
        pet.daycareSince = nil
        return
    end
    if type(pet.daycareSince) == "number" and now > pet.daycareSince then
        local hours = (now - pet.daycareSince) / 3600
        local gain = hours * (Store.DAYCARE_RECOVERY_PER_HOUR or 25)
        if gain > 0 then
            pet.fullness = math.min(100, (pet.fullness or 100) + gain)
            pet.energy = math.min(100, (pet.energy or 100) + gain)
            pet.mood = math.min(100, (pet.mood or 100) + gain)
            -- Match Sim.lua's grumpy exit threshold (both Fullness and Mood >= 40).
            if pet.fullness >= 40 and pet.mood >= 40 then
                pet.isGrumpy = false
            end
        end
    end
    pet.daycareSince = nil
end

---Checks the current character's active companion into the Account-Wide Daycare (paused, zero offline decay).
---@param petId? string
---@param now? number
---@param charKey? string
---@return boolean sent
---@return AzerotchiPet? pet
function Store.SendToDaycare(petId, now, charKey)
    local db = Store.GetDB()
    local key = charKey or Store.GetCharKey()
    local targetId = petId or db.activeByChar[key]
    if type(targetId) ~= "string" then
        return false, nil
    end
    local pet = db.pets[targetId]
    if not pet or not Store.IsOwnedBy(pet, key) or db.activeByChar[key] ~= targetId then
        return false, nil
    end

    local ts = now or Store.Now()
    if pet.paused ~= true then
        tickPetAndNotify(pet, ts)
    end
    pet.paused = true
    pet.daycareSince = ts
    db.activeByChar[key] = nil
    if db.lastActivePetId == targetId then
        db.lastActivePetId = nil
    end

    if ns.RoamUI and ns.RoamUI.IsUncontained and ns.RoamUI.IsUncontained() then
        ns.RoamUI.Contain("daycare")
    end
    if ns.Events then
        ns.Events.Emit(EV.ON_ACTIVE_PET_CHANGED, nil, ts)
    end
    if ns.ShellUI then ns.ShellUI.Refresh() end
    if ns.MenagerieUI and ns.MenagerieUI.IsShown and ns.MenagerieUI.IsShown() then
        ns.MenagerieUI.Refresh()
    end
    if ns.HubUI and ns.HubUI.IsShown and ns.HubUI.IsShown() then
        ns.HubUI.Refresh()
    end
    if ns.MinimapButton and ns.MinimapButton.Refresh then
        ns.MinimapButton.Refresh()
    end
    return true, pet
end

---@param str string
---@return integer
local function utf8CharCount(str)
    local _, count = str:gsub("[^\128-\191]", "")
    return count
end

---Sanitizes and validates a companion name using WoW's built-in hyperlink stripper and C_Club.ValidateText.
---@param rawName any
---@return string? cleanName
---@return string? errCode
---@return string? errMsg
function Store.ValidatePetName(rawName)
    if isSecret(rawName) or type(rawName) ~= "string" then
        return nil, "empty", "Give your companion a name first!"
    end

    local cleaned = rawName
    if type(C_StringUtil) == "table" and type(C_StringUtil.StripHyperlinks) == "function" then
        -- Pass stripNewlines=false so |n is normalized to a space consistently with the fallback path below.
        local ok, stripped = pcall(C_StringUtil.StripHyperlinks, cleaned, false, false, false, false, false)
        if ok and not isSecret(stripped) and type(stripped) == "string" then
            cleaned = stripped
        end
    end

    -- Fallback / defense-in-depth escape & control-character stripping (safe for future P2P wire data)
    cleaned = cleaned:gsub("|c%x%x%x%x%x%x%x%x", "")
    cleaned = cleaned:gsub("|cn[^:]+:", "")
    cleaned = cleaned:gsub("|r", "")
    cleaned = cleaned:gsub("|H.-|h", "")
    cleaned = cleaned:gsub("|h", "")
    cleaned = cleaned:gsub("|T.-|t", "")
    cleaned = cleaned:gsub("|A.-|a", "")
    cleaned = cleaned:gsub("|K.-|k", "")
    cleaned = cleaned:gsub("|n", " ")
    cleaned = cleaned:gsub("|", "")
    cleaned = cleaned:gsub("[%c]", " ")
    cleaned = cleaned:gsub("%s+", " ")
    cleaned = cleaned:match("^%s*(.-)%s*$") or ""

    if cleaned == "" then
        return nil, "empty", "Give your companion a name first!"
    end

    if utf8CharCount(cleaned) > Store.MAX_NAME_LENGTH then
        return nil, "too_long", "Companion name must be " .. tostring(Store.MAX_NAME_LENGTH) .. " characters or fewer."
    end

    -- Native client-side profanity & character check via C_Club.ValidateText when available.
    if type(C_Club) == "table" and type(C_Club.ValidateText) == "function" then
        local clubType = (type(Enum) == "table" and Enum.ClubType and Enum.ClubType.Character) or 1
        local fieldType = (type(Enum) == "table" and Enum.ClubFieldType and Enum.ClubFieldType.ClubName) or 0
        local ok, result = pcall(C_Club.ValidateText, clubType, cleaned, fieldType)
        if ok and not isSecret(result) and type(result) == "number" then
            local profaneCode = (type(Enum) == "table" and Enum.ValidateNameResult and Enum.ValidateNameResult.Profane) or 7
            local invalidCharCode = (type(Enum) == "table" and Enum.ValidateNameResult and Enum.ValidateNameResult.InvalidCharacter) or 5
            if result == profaneCode then
                return nil, "profane", "That name isn't allowed — please choose a friendlier name!"
            elseif result == invalidCharCode then
                return nil, "invalid_char", "Please use standard letters, numbers, or spaces."
            end
        end
    end

    return cleaned, nil, nil
end

---@param speciesChoice AzerotchiEggChoice
---@param name? string
---@param now? number
---@param charKey? string
---@return AzerotchiPet?
---@return string? errReason
---@return string? errMsg
function Store.AdoptEgg(speciesChoice, name, now, charKey)
    local db = Store.GetDB()
    local ts = now or Store.Now()
    local key = charKey or Store.GetCharKey()

    local maxPets = Store.MAX_PETS_PER_CHAR or 3
    if #Store.ListPets(key) >= maxPets then
        return nil, "full", "You already have " .. tostring(maxPets) .. " companions on this character. Let one go in Daycare to adopt a new egg."
    end

    local cleanName, nameErr, nameMsg = Store.ValidatePetName(name)
    if not cleanName then
        return nil, nameErr, nameMsg
    end

    if speciesChoice ~= "mystery" and not Store.IsSpeciesUnlocked(speciesChoice) then
        local sp = ns.Species.Get(speciesChoice)
        local hint = (sp and sp.unlockHint) or "Earn its milestone"
        return nil, "species_locked", "Locked companion — " .. hint .. " to unlock!"
    end

    -- Check any currently active companion into Account-Wide Daycare cleanly (#352).
    local prev = Store.GetActivePet(key)
    if prev then
        if prev.paused ~= true then
            tickPetAndNotify(prev, ts)
        end
        prev.paused = true
        prev.daycareSince = ts
        if ns.RoamUI and ns.RoamUI.IsUncontained and ns.RoamUI.IsUncontained() then
            ns.RoamUI.Contain("daycare")
        end
    end

    local id = "pet-" .. tostring(db.nextPetNum)
    db.nextPetNum = db.nextPetNum + 1

    local pet = ns.Sim.CreatePet({
        id = id,
        name = cleanName,
        species = speciesChoice,
        now = ts,
    })
    pet.ownerChar = key
    pet.paused = false
    pet.daycareSince = nil

    db.pets[id] = pet
    db.petOrder[#db.petOrder + 1] = id

    db.activeByChar[key] = id
    db.lastActivePetId = id

    local spInfo = (speciesChoice ~= "mystery") and ns.Species.Get(speciesChoice) or nil
    local eggReason = (speciesChoice == "mystery") and "Mystery Egg" or ((spInfo and spInfo.eggName) or "Companion Egg")
    Store.AddLog(pet, "milestone", "Adopted as an egg", eggReason, ts)
    if ns.Hooks and ns.Hooks.CheckCurrentBiomeDiscovery then
        ns.Hooks.CheckCurrentBiomeDiscovery(ts)
    end
    if ns.Events then
        ns.Events.Emit(EV.ON_ACTIVE_PET_CHANGED, pet, ts)
    end

    return pet, nil, nil
end

---Renames a character-owned companion using the standard name validation pipeline.
---@param petId? string
---@param rawName? any
---@param charKey? string
---@param now? number
---@return boolean ok
---@return string? newNameOrErrCode
---@return string? errMessage
function Store.RenamePet(petId, rawName, charKey, now)
    local db = Store.GetDB()
    local key = charKey or Store.GetCharKey()
    local targetId = petId or db.activeByChar[key]
    if type(targetId) ~= "string" then
        return false, "not_found", "No companion selected to rename."
    end
    local pet = db.pets[targetId]
    if not pet or not Store.IsOwnedBy(pet, key) then
        return false, "not_owned", "You can only rename your own companions."
    end
    local cleanName, errCode, errMsg = Store.ValidatePetName(rawName)
    if not cleanName then
        return false, errCode or "invalid", errMsg or "Invalid companion name."
    end
    local oldName = pet.name
    pet.name = cleanName
    if oldName ~= cleanName then
        Store.AddLog(pet, "care", "Renamed from " .. tostring(oldName) .. " to " .. cleanName, nil, now or Store.Now())
    end
    return true, cleanName, nil
end

---Releases a character's companion back into the wilds of Azeroth, recording a lightweight memorial entry.
---@param petId? string
---@param now? number
---@param charKey? string
---@return boolean released
---@return AzerotchiPet? releasedPet
function Store.ReleasePet(petId, now, charKey)
    local db = Store.GetDB()
    local key = charKey or Store.GetCharKey()
    local targetId = petId or db.activeByChar[key]
    if type(targetId) ~= "string" then
        return false, nil
    end
    local pet = db.pets[targetId]
    if not pet or not Store.IsOwnedBy(pet, key) then
        return false, nil
    end

    local wasActiveOnKey = (db.activeByChar[key] == targetId)
    local ts = now or Store.Now()
    db.pets[targetId] = nil
    for i = #db.petOrder, 1, -1 do
        if db.petOrder[i] == targetId then
            table.remove(db.petOrder, i)
            break
        end
    end
    if db.activeByChar[key] == targetId then
        db.activeByChar[key] = nil
    end
    if db.lastActivePetId == targetId then
        db.lastActivePetId = nil
    end

    -- Preserve lightweight memorial metadata (bounded to 25 entries)
    if type(db.releasedPets) ~= "table" then
        db.releasedPets = {}
    end
    db.releasedPets[#db.releasedPets + 1] = {
        id = pet.id,
        name = pet.name,
        species = pet.species,
        stage = pet.stage,
        ownerChar = pet.ownerChar or key,
        releasedAt = math.floor(ts),
    }
    while #db.releasedPets > 25 do
        table.remove(db.releasedPets, 1)
    end

    if ns.Events then
        ns.Events.Emit(EV.ON_PET_RELEASED, pet, ts)
    end
    if wasActiveOnKey and ns.RoamUI and ns.RoamUI.IsUncontained and ns.RoamUI.IsUncontained() then
        ns.RoamUI.Contain("release")
    end
    if ns.ShellUI then
        ns.ShellUI.Refresh()
    end
    if ns.MenagerieUI and ns.MenagerieUI.IsShown and ns.MenagerieUI.IsShown() then
        ns.MenagerieUI.Refresh()
    end
    if ns.HubUI and ns.HubUI.IsShown and ns.HubUI.IsShown() then
        ns.HubUI.Refresh()
    end
    if ns.JournalUI and ns.JournalUI.IsShown and ns.JournalUI.IsShown() then
        ns.JournalUI.Refresh()
    end
    if ns.MinimapButton and ns.MinimapButton.Refresh then
        ns.MinimapButton.Refresh()
    end
    return true, pet
end

---@return AzerotchiReleasedPet[]
function Store.ListReleasedPets()
    local db = Store.GetDB()
    return (type(db.releasedPets) == "table") and db.releasedPets or {}
end

---Switches the active pet for `charKey` (character-bound ownership enforced).
---Ticks any outgoing active pet first so elapsed active time is never discarded, checks it
---into Daycare (paused, zero decay), gently restores rested stats on the incoming pet, and
---activates it on `charKey`.
---@param petId string
---@param now? number
---@param charKey? string
---@return boolean
function Store.SetActivePet(petId, now, charKey)
    local db = Store.GetDB()
    local key = charKey or Store.GetCharKey()
    local target = db.pets[petId]
    if not target or not Store.IsOwnedBy(target, key) then
        return false
    end

    local ts = now or Store.Now()
    local prev = Store.GetActivePet(key)

    if prev and prev.id == target.id then
        -- Already active: never reset lastTickAt (which would suppress decay/growth).
        if target.paused then
            applyDaycareRest(target, ts)
            target.paused = false
            target.lastTickAt = ts
        end
        db.lastActivePetId = target.id
        return true
    end

    if prev then
        if prev.paused ~= true then
            tickPetAndNotify(prev, ts)
        end
        prev.paused = true
        prev.daycareSince = ts
        if ns.RoamUI and ns.RoamUI.IsUncontained and ns.RoamUI.IsUncontained() then
            ns.RoamUI.Contain("daycare")
        end
    end

    if target.paused == true then
        applyDaycareRest(target, ts)
    else
        target.daycareSince = nil
    end

    target.paused = false
    target.lastTickAt = ts

    db.activeByChar[key] = petId
    db.lastActivePetId = target.id
    if ns.Hooks and ns.Hooks.CheckCurrentBiomeDiscovery then
        ns.Hooks.CheckCurrentBiomeDiscovery(ts)
    end
    if ns.Hooks and ns.Hooks.SyncPersistentReaction then
        ns.Hooks.SyncPersistentReaction()
    end
    if ns.HubUI and ns.HubUI.IsShown and ns.HubUI.IsShown() then
        ns.HubUI.Refresh()
    end
    if ns.MinimapButton and ns.MinimapButton.Refresh then
        ns.MinimapButton.Refresh()
    end
    if ns.Events then
        ns.Events.Emit(EV.ON_ACTIVE_PET_CHANGED, target, ts)
    end
    return true
end

---Ticks ONLY the currently active pet. Inactive pets in the Menagerie are paused.
---@param now? number
---@param opts? { faction?: string, resting?: boolean, charKey?: string }
---@return AzerotchiTickResult?
function Store.TickActivePet(now, opts)
    local charKey = opts and opts.charKey or nil
    local pet = Store.GetActivePet(charKey)
    if not pet then
        return nil
    end

    local ts = now or Store.Now()
    if pet.paused then
        pet.paused = false
        pet.lastTickAt = ts
    end

    local db = Store.GetDB()
    db.lastActivePetId = pet.id

    local faction = (opts and opts.faction) or getPlayerFaction()
    local resting = opts and opts.resting
    if resting == nil then
        resting = isPlayerResting()
    end

    return ns.Sim.TickPet(pet, ts, {
        faction = faction,
        resting = resting,
    })
end

---Appends a bounded, secret-safe journal entry to a pet's activity log.
---@param pet? AzerotchiPet
---@param kind? AzerotchiLogKind
---@param text? any
---@param reason? any
---@param now? number
---@param dedupeSec? number
---@return boolean
function Store.AddLog(pet, kind, text, reason, now, dedupeSec)
    if type(pet) ~= "table" then
        return false
    end
    if isSecret(text) or type(text) ~= "string" or text == "" then
        return false
    end

    ---@type AzerotchiLogKind
    local safeKind = (type(kind) == "string" and VALID_LOG_KINDS[kind]) and kind or "world"
    ---@type string?
    local safeReason = nil
    if not isSecret(reason) and type(reason) == "string" and reason ~= "" then
        safeReason = reason
    end

    local ts = math.floor(now or Store.Now())
    if type(pet.log) ~= "table" then
        pet.log = {}
    end

    if type(dedupeSec) == "number" and dedupeSec > 0 then
        for i = #pet.log, 1, -1 do
            local existing = pet.log[i]
            if existing and existing.kind == safeKind and existing.text == text and existing.reason == safeReason then
                if math.abs(ts - (existing.at or 0)) < dedupeSec then
                    return false
                end
            end
        end
    end

    pet.log[#pet.log + 1] = {
        at = ts,
        kind = safeKind,
        text = text,
        reason = safeReason,
    }
    while #pet.log > Store.MAX_LOG_ENTRIES do
        table.remove(pet.log, 1)
    end

    if ns.JournalUI and ns.JournalUI.IsShown() then
        local viewingId = ns.JournalUI.GetPetId()
        if viewingId == pet.id or (viewingId == nil and Store.GetActivePetId() == pet.id) then
            ns.JournalUI.Refresh()
        end
    end
    return true
end

---Returns a pet's activity log entries ordered newest-first, optionally filtered.
---@param pet? AzerotchiPet
---@param filter? AzerotchiLogFilter
---@return AzerotchiLogEntry[]
function Store.GetLog(pet, filter)
    ---@type AzerotchiLogEntry[]
    local out = {}
    if type(pet) ~= "table" or type(pet.log) ~= "table" then
        return out
    end
    local f = filter or "all"
    for i = #pet.log, 1, -1 do
        local entry = pet.log[i]
        if type(entry) == "table" then
            local keep = (f == "all")
                or (f == "milestone" and entry.kind == "milestone")
                or (f == "mood_care" and (entry.kind == "mood" or entry.kind == "care"))
                or (f == "world" and entry.kind == "world")
            if keep then
                out[#out + 1] = entry
            end
        end
    end
    return out
end

---Clears all activity log entries for an owned pet.
---@param pet? AzerotchiPet
---@param charKey? string
---@return boolean
function Store.ClearLog(pet, charKey)
    if type(pet) ~= "table" or not Store.IsOwnedBy(pet, charKey) then
        return false
    end
    pet.log = {}
    if ns.JournalUI and ns.JournalUI.IsShown() and ns.JournalUI.GetPetId() == pet.id then
        ns.JournalUI.Refresh()
    end
    return true
end

---Marks a collectible travel backdrop as discovered account-wide. Returns true only on first-time discovery.
---@param backdropId AzerotchiBackdropId
---@param now? number
---@return boolean newlyDiscovered
function Store.DiscoverBackdrop(backdropId, now)
    if type(backdropId) ~= "string" then
        return false
    end
    local info = ns.Assets and ns.Assets.GetBackdropInfo and ns.Assets.GetBackdropInfo(backdropId)
    if not info then
        return false
    end
    local db = Store.GetDB()
    if type(db.discoveredBackdrops) ~= "table" then
        db.discoveredBackdrops = { forest = 1 }
    end
    if db.discoveredBackdrops[backdropId] then
        return false
    end
    db.discoveredBackdrops[backdropId] = math.floor(now or Store.Now())
    if ns.BackdropUI and ns.BackdropUI.IsShown and ns.BackdropUI.IsShown() then
        ns.BackdropUI.Refresh()
    end
    return true
end

---@param backdropId AzerotchiBackdropId
---@return boolean
function Store.IsBackdropDiscovered(backdropId)
    local db = Store.GetDB()
    if type(db.discoveredBackdrops) ~= "table" then
        return backdropId == "forest"
    end
    return db.discoveredBackdrops[backdropId] ~= nil
end

---@return integer discovered
---@return integer total
function Store.GetDiscoveredBackdropCount()
    local catalog = (ns.Assets and ns.Assets.BACKDROP_CATALOG) or {}
    local count = 0
    for i = 1, #catalog do
        if Store.IsBackdropDiscovered(catalog[i].id) then
            count = count + 1
        end
    end
    return count, #catalog
end

---@return "auto"|AzerotchiBackdropId
function Store.GetBackdropMode()
    local mode = Store.GetSettings().backdropMode
    if mode == "auto" then
        return "auto"
    end
    if type(mode) == "string" and Store.IsBackdropDiscovered(mode) then
        return mode
    end
    return "auto"
end

---@param mode "auto"|AzerotchiBackdropId
---@return boolean
function Store.SetBackdropMode(mode)
    if mode ~= "auto" then
        local info = ns.Assets and ns.Assets.GetBackdropInfo and ns.Assets.GetBackdropInfo(mode)
        if not info or not Store.IsBackdropDiscovered(mode) then
            return false
        end
    end
    Store.GetSettings().backdropMode = mode
    if ns.Hooks and ns.Hooks.ApplyEffectiveBackdrop then
        ns.Hooks.ApplyEffectiveBackdrop()
    end
    if ns.BackdropUI and ns.BackdropUI.IsShown and ns.BackdropUI.IsShown() then
        ns.BackdropUI.Refresh()
    end
    return true
end

---Ensures a pet's per-companion milestone stats table exists.
---@param pet AzerotchiPet
---@return AzerotchiPetStats
function Store.EnsurePetStats(pet)
    if type(pet.stats) ~= "table" then
        pet.stats = {
            quests = 0,
            dungeons = 0,
            fish = 0,
            crafts = 0,
            gathers = 0,
            meals = 0,
            campfires = 0,
            maxLevel = 0,
        }
    end
    return pet.stats
end

---@param pet? AzerotchiPet
---@param statKey string
---@param amount? number
---@return integer
function Store.IncrementPetStat(pet, statKey, amount)
    if type(pet) ~= "table" or type(statKey) ~= "string" then
        return 0
    end
    local stats = Store.EnsurePetStats(pet)
    if not stats then
        return 0
    end
    local nextVal = (stats[statKey] or 0) + (amount or 1)
    stats[statKey] = nextVal
    return nextVal
end

---Records a milestone completion account-wide and for the specific character/companion.
---@param milestoneId string
---@param pet AzerotchiPet
---@param now? number
---@param charKey? string
---@return boolean newlyEarnedForChar
---@return boolean newlyUnlockedForAccount
function Store.UnlockMilestone(milestoneId, pet, now, charKey)
    if type(milestoneId) ~= "string" or type(pet) ~= "table" then
        return false, false
    end
    local db = Store.GetDB()
    if type(db.milestones) ~= "table" then
        db.milestones = {}
    end
    if type(db.socialPlaymates) ~= "table" then
        db.socialPlaymates = {}
    end
    if type(db.socialGuestbook) ~= "table" then
        db.socialGuestbook = {}
    else
        for i = #db.socialGuestbook, 1, -1 do
            local entry = db.socialGuestbook[i]
            if type(entry) ~= "table" or type(entry.ownerKey) ~= "string" or entry.ownerKey == "" then
                table.remove(db.socialGuestbook, i)
            end
        end
        while #db.socialGuestbook > Store.MAX_GUESTBOOK_ENTRIES do
            table.remove(db.socialGuestbook)
        end
    end
    local ts = math.floor(now or Store.Now())
    local key = charKey or pet.ownerChar or Store.GetCharKey()
    local rec = db.milestones[milestoneId]
    local newlyForAccount = false
    if type(rec) ~= "table" then
        rec = {
            unlockedAt = ts,
            firstCharKey = key,
            firstPetName = pet.name,
            earnedBy = {},
        }
        db.milestones[milestoneId] = rec
        newlyForAccount = true
    end
    if type(rec.earnedBy) ~= "table" then
        rec.earnedBy = {}
    end
    local earnerKey = (type(pet.id) == "string" and pet.id ~= "") and pet.id or key
    if rec.earnedBy[earnerKey] ~= nil then
        return false, false
    end
    rec.earnedBy[earnerKey] = {
        charKey = key,
        petId = pet.id,
        petName = pet.name,
        species = pet.species,
        earnedAt = ts,
    }
    return true, newlyForAccount
end

---@param milestoneId string
---@return AzerotchiMilestoneRecord?
function Store.GetMilestoneRecord(milestoneId)
    local db = Store.GetDB()
    if type(db.milestones) ~= "table" then
        return nil
    end
    return db.milestones[milestoneId]
end

---@param milestoneId string
---@return boolean
function Store.IsMilestoneUnlocked(milestoneId)
    return Store.GetMilestoneRecord(milestoneId) ~= nil
end

---@param cosmeticId? AzerotchiCosmeticId
---@return boolean
function Store.IsCosmeticUnlocked(cosmeticId)
    if type(cosmeticId) ~= "string" or not ns.Milestones or not ns.Milestones.GetByCosmetic then
        return false
    end
    local def = ns.Milestones.GetByCosmetic(cosmeticId)
    if not def then
        return false
    end
    return Store.IsMilestoneUnlocked(def.id)
end

---@param speciesId? AzerotchiEggChoice
---@return boolean
function Store.IsSpeciesUnlocked(speciesId)
    if speciesId == "mystery" then
        return true
    end
    if type(speciesId) ~= "string" or not ns.Species or not ns.Species.Get then
        return false
    end
    local sp = ns.Species.Get(speciesId)
    if not sp then
        return false
    end
    if type(sp.unlockMilestoneId) == "string" and sp.unlockMilestoneId ~= "" then
        return Store.IsMilestoneUnlocked(sp.unlockMilestoneId)
    end
    return true
end

---@param toyId? AzerotchiToyId
---@return boolean
function Store.IsToyUnlocked(toyId)
    if type(toyId) ~= "string" or not ns.Assets or not ns.Assets.GetToyDef then
        return false
    end
    local toyDef = ns.Assets.GetToyDef(toyId)
    if not toyDef then
        return false
    end
    local msDef = ns.Milestones and ns.Milestones.GetByToy and ns.Milestones.GetByToy(toyDef.id) or nil
    if not msDef then
        return false
    end
    return Store.IsMilestoneUnlocked(msDef.id)
end

---@param opts? { roamOnly?: boolean }
---@return AzerotchiToyDef[]
function Store.GetUnlockedToys(opts)
    local catalog = (ns.Assets and ns.Assets.TOY_CATALOG) or {}
    local roamOnly = (opts and opts.roamOnly == true) or false
    ---@type AzerotchiToyDef[]
    local out = {}
    for i = 1, #catalog do
        local toy = catalog[i]
        if (not roamOnly or toy.roamAllowed == true) and Store.IsToyUnlocked(toy.id) then
            out[#out + 1] = toy
        end
    end
    return out
end

---@return integer unlocked
---@return integer total
function Store.GetUnlockedToyCount()
    local catalog = (ns.Assets and ns.Assets.TOY_CATALOG) or {}
    local unlocked = 0
    for i = 1, #catalog do
        if Store.IsToyUnlocked(catalog[i].id) then
            unlocked = unlocked + 1
        end
    end
    return unlocked, #catalog
end

---@return integer unlocked
---@return integer total
function Store.GetUnlockedMilestoneCount()
    local catalog = (ns.Milestones and ns.Milestones.CATALOG) or {}
    local unlocked = 0
    for i = 1, #catalog do
        local def = catalog[i]
        if Store.IsMilestoneUnlocked(def.id) then
            unlocked = unlocked + 1
        end
    end
    return unlocked, #catalog
end

---@param pet? AzerotchiPet
---@return AzerotchiCosmeticId?
function Store.GetEquippedCosmetic(pet)
    local target = pet or Store.GetActivePet()
    if not target or type(target.equippedCosmetic) ~= "string" then
        return nil
    end
    if not Store.IsCosmeticUnlocked(target.equippedCosmetic) then
        return nil
    end
    return target.equippedCosmetic
end

---@param cosmeticId? AzerotchiCosmeticId
---@param pet? AzerotchiPet
---@return boolean
function Store.SetEquippedCosmetic(cosmeticId, pet)
    local target = pet or Store.GetActivePet()
    if not target then
        return false
    end
    if cosmeticId == nil or cosmeticId == "" then
        target.equippedCosmetic = nil
        if ns.Events then ns.Events.Emit(EV.ON_COSMETIC_CHANGED, target, SLOT.CASUAL, nil) end
        if ns.ShellUI then ns.ShellUI.Refresh() end
        if ns.RoamUI then ns.RoamUI.Refresh() end
        return true
    end
    if not Store.IsCosmeticUnlocked(cosmeticId) then
        return false
    end
    local cDef = ns.Milestones and ns.Milestones.GetCosmeticDef and ns.Milestones.GetCosmeticDef(cosmeticId) or nil
    if cDef and cDef.slot == "combat" then
        return false
    end
    target.equippedCosmetic = cosmeticId
    if ns.Events then ns.Events.Emit(EV.ON_COSMETIC_CHANGED, target, SLOT.CASUAL, cosmeticId) end
    if ns.ShellUI then ns.ShellUI.Refresh() end
    if ns.RoamUI then ns.RoamUI.Refresh() end
    return true
end

---@param pet? AzerotchiPet
---@return AzerotchiCombatCosmeticChoice
function Store.GetEquippedCombatCosmetic(pet)
    local settings = Store.GetSettings()
    local target = pet or Store.GetActivePet()
    if not target then
        return (settings.combatGearEnabled == false) and "none" or "auto"
    end
    local choice = target.equippedCombatCosmetic
    if choice == nil then
        return (settings.combatGearEnabled == false) and "none" or "auto"
    end
    if choice == "auto" or choice == "none" then
        return choice
    end
    if Store.IsCosmeticUnlocked(choice) then
        return choice
    end
    return "auto"
end

---@param choice? AzerotchiCombatCosmeticChoice
---@param pet? AzerotchiPet
---@return boolean
function Store.SetEquippedCombatCosmetic(choice, pet)
    local target = pet or Store.GetActivePet()
    if not target then
        return false
    end
    if choice == nil or choice == "" or choice == "auto" then
        target.equippedCombatCosmetic = "auto"
    elseif choice == "none" then
        target.equippedCombatCosmetic = "none"
    else
        if not Store.IsCosmeticUnlocked(choice) then
            return false
        end
        local cDef = ns.Milestones and ns.Milestones.GetCosmeticDef and ns.Milestones.GetCosmeticDef(choice) or nil
        if not cDef or (cDef.slot ~= "combat" and cDef.slot ~= "any") then
            return false
        end
        target.equippedCombatCosmetic = choice
    end
    if ns.Events then ns.Events.Emit(EV.ON_COSMETIC_CHANGED, target, SLOT.COMBAT, target.equippedCombatCosmetic) end
    if ns.Hooks and ns.Hooks.SyncPersistentReaction then
        ns.Hooks.SyncPersistentReaction()
    end
    if ns.SettingsUI and ns.SettingsUI.Refresh then
        ns.SettingsUI.Refresh()
    end
    if ns.ShellUI then ns.ShellUI.Refresh() end
    if ns.RoamUI then ns.RoamUI.Refresh() end
    return true
end

---@param finishId? AzerotchiShellFinishId
---@return boolean
function Store.IsShellFinishUnlocked(finishId)
    if finishId == nil or finishId == "bronze" then
        return true
    end
    local def = ns.Assets and ns.Assets.GetShellFinishDef and ns.Assets.GetShellFinishDef(finishId) or nil
    if not def or def.id ~= finishId then
        return false
    end
    if not def.cosmeticId then
        return true
    end
    return Store.IsCosmeticUnlocked(def.cosmeticId)
end

---@param pet? AzerotchiPet
---@return AzerotchiShellFinishId
function Store.GetEquippedShellFinish(pet)
    local target = pet or Store.GetActivePet()
    if not target or type(target.equippedShellFinish) ~= "string" then
        return "bronze"
    end
    if not Store.IsShellFinishUnlocked(target.equippedShellFinish) then
        return "bronze"
    end
    return target.equippedShellFinish
end

---@param finishId? AzerotchiShellFinishId
---@param pet? AzerotchiPet
---@return boolean
function Store.SetEquippedShellFinish(finishId, pet)
    local target = pet or Store.GetActivePet()
    if not target then
        return false
    end
    local nextId = (finishId == nil or finishId == "") and "bronze" or finishId
    if not Store.IsShellFinishUnlocked(nextId) then
        return false
    end
    target.equippedShellFinish = nextId
    if ns.Events then ns.Events.Emit(EV.ON_COSMETIC_CHANGED, target, SLOT.SHELL, nextId) end
    if ns.ShellUI then ns.ShellUI.Refresh() end
    return true
end

---@param ownerKey? string
---@param now? number
---@return boolean added
function Store.RecordSocialPlaymate(ownerKey, now)
    if type(ownerKey) ~= "string" or ownerKey == "" then
        return false
    end
    if ns.Comm and ns.Comm.IsSelfOwnerKey and ns.Comm.IsSelfOwnerKey(ownerKey) then
        return false
    end
    local db = Store.GetDB()
    if type(db.socialPlaymates) ~= "table" then
        db.socialPlaymates = {}
    end
    if type(db.socialGuestbook) ~= "table" then
        db.socialGuestbook = {}
    else
        for i = #db.socialGuestbook, 1, -1 do
            local entry = db.socialGuestbook[i]
            if type(entry) ~= "table" or type(entry.ownerKey) ~= "string" or entry.ownerKey == "" then
                table.remove(db.socialGuestbook, i)
            end
        end
        while #db.socialGuestbook > Store.MAX_GUESTBOOK_ENTRIES do
            table.remove(db.socialGuestbook)
        end
    end
    local key = string.lower(ownerKey)
    if db.socialPlaymates[key] then
        return false
    end
    db.socialPlaymates[key] = math.floor(now or Store.Now())
    return true
end

---@return integer count
function Store.GetUniquePlaymateCount()
    local db = Store.GetDB()
    if type(db.socialPlaymates) ~= "table" then
        return 0
    end
    local n = 0
    for _ in pairs(db.socialPlaymates) do
        n = n + 1
    end
    return n
end

---@param entry AzerotchiGuestbookEntry
---@return AzerotchiGuestbookEntry
local function copyGuestbookEntry(entry)
    return {
        ownerKey = entry.ownerKey,
        ownerName = entry.ownerName,
        petName = entry.petName,
        species = entry.species,
        unknownSpecies = entry.unknownSpecies,
        stage = entry.stage,
        cosmetic = entry.cosmetic,
        visitCount = entry.visitCount,
        lastScene = entry.lastScene,
        lastOutcome = entry.lastOutcome,
        lastToyId = entry.lastToyId,
        lastVisitAt = entry.lastVisitAt,
    }
end

---Records or updates a visiting companion in the persistent Guestbook (most-recent-first, capped at 30).
---@param peer? AzerotchiPeerInfo
---@param scene AzerotchiPlaydateScene
---@param outcome? AzerotchiRpsOutcome
---@param now? number
---@param toyId? AzerotchiToyId
---@return AzerotchiGuestbookEntry?
function Store.RecordGuestbookVisit(peer, scene, outcome, now, toyId)
    if type(peer) ~= "table" or isSecret(peer.ownerKey) or type(peer.ownerKey) ~= "string" or peer.ownerKey == "" then
        return nil
    end
    if ns.Comm and ns.Comm.IsSelfOwnerKey and ns.Comm.IsSelfOwnerKey(peer.ownerKey) then
        return nil
    end
    local db = Store.GetDB()
    if type(db.socialGuestbook) ~= "table" then
        db.socialGuestbook = {}
    end
    local ts = math.floor(now or Store.Now())
    local lowerKey = string.lower(peer.ownerKey)
    local existingIdx = nil
    local existing = nil
    for i = 1, #db.socialGuestbook do
        local item = db.socialGuestbook[i]
        if type(item) == "table" and type(item.ownerKey) == "string" and string.lower(item.ownerKey) == lowerKey then
            existingIdx = i
            existing = item
            break
        end
    end

    local safeOwnerName = (not isSecret(peer.ownerName) and type(peer.ownerName) == "string" and peer.ownerName ~= "")
        and peer.ownerName
        or (peer.ownerKey:match("^([^%-]+)") or peer.ownerKey)
    local safePetName = (not isSecret(peer.petName) and type(peer.petName) == "string" and peer.petName ~= "")
        and peer.petName
        or "Companion"
    local safeSpecies = (not isSecret(peer.species) and type(peer.species) == "string" and peer.species ~= "")
        and peer.species
        or "mystery"
    local safeStage = (peer.stage == "baby" or peer.stage == "adult" or peer.stage == "egg")
        and peer.stage
        or "adult"
    local safeCosmetic = (not isSecret(peer.cosmetic) and type(peer.cosmetic) == "string" and peer.cosmetic ~= "")
        and peer.cosmetic
        or nil
    ---@type AzerotchiRpsOutcome?
    local safeOutcome = (outcome == "win" or outcome == "loss" or outcome == "tie") and outcome or nil
    ---@type AzerotchiToyId?
    local safeToyId = (scene == "toy" and not isSecret(toyId) and type(toyId) == "string" and ns.Assets and ns.Assets.GetToyDef and ns.Assets.GetToyDef(toyId) ~= nil)
        and toyId
        or nil

    ---@type AzerotchiGuestbookEntry
    local entry = {
        ownerKey = peer.ownerKey,
        ownerName = safeOwnerName,
        petName = safePetName,
        species = safeSpecies,
        unknownSpecies = (peer.unknownSpecies == true) or nil,
        stage = safeStage,
        cosmetic = safeCosmetic,
        visitCount = (existing and type(existing.visitCount) == "number" and existing.visitCount or 0) + 1,
        lastScene = scene,
        lastOutcome = safeOutcome,
        lastToyId = safeToyId,
        lastVisitAt = ts,
    }

    if existingIdx then
        table.remove(db.socialGuestbook, existingIdx)
    end
    table.insert(db.socialGuestbook, 1, entry)
    while #db.socialGuestbook > Store.MAX_GUESTBOOK_ENTRIES do
        table.remove(db.socialGuestbook)
    end

    Store.RecordSocialPlaymate(peer.ownerKey, ts)
    return copyGuestbookEntry(entry)
end

---Returns shallow copies of all saved Guestbook entries ordered most-recent-first.
---@return AzerotchiGuestbookEntry[]
function Store.GetGuestbookEntries()
    local db = Store.GetDB()
    ---@type AzerotchiGuestbookEntry[]
    local out = {}
    if type(db.socialGuestbook) ~= "table" then
        return out
    end
    local isSelfFn = (ns.Comm and ns.Comm.IsSelfOwnerKey) or nil
    for i = 1, #db.socialGuestbook do
        local entry = db.socialGuestbook[i]
        if type(entry) == "table" then
            local skipSelf = isSelfFn ~= nil
                and type(entry.ownerKey) == "string"
                and isSelfFn(entry.ownerKey)
            if not skipSelf then
                out[#out + 1] = copyGuestbookEntry(entry)
            end
        end
    end
    return out
end

---Removes any stale self-entries from `socialGuestbook` and `socialPlaymates`
---(e.g. from before WoW: Forever surname identity matching was hardened).
---@param isSelfFn fun(ownerKey?: string): boolean
---@return integer removedCount
function Store.PruneSelfGuestbookEntries(isSelfFn)
    if type(isSelfFn) ~= "function" then
        return 0
    end
    local db = Store.GetDB()
    local removed = 0
    if type(db.socialGuestbook) == "table" then
        for i = #db.socialGuestbook, 1, -1 do
            local entry = db.socialGuestbook[i]
            if type(entry) == "table" and type(entry.ownerKey) == "string" and isSelfFn(entry.ownerKey) then
                table.remove(db.socialGuestbook, i)
                removed = removed + 1
            end
        end
    end
    if type(db.socialPlaymates) == "table" then
        local toDelete = {}
        for k in pairs(db.socialPlaymates) do
            if type(k) == "string" and isSelfFn(k) then
                toDelete[#toDelete + 1] = k
            end
        end
        for i = 1, #toDelete do
            db.socialPlaymates[toDelete[i]] = nil
            removed = removed + 1
        end
    end
    return removed
end

---Looks up a single Guestbook entry case-insensitively by `ownerKey`, returning a shallow copy.
---@param ownerKey? string
---@return AzerotchiGuestbookEntry?
function Store.GetGuestbookEntry(ownerKey)
    if isSecret(ownerKey) or type(ownerKey) ~= "string" or ownerKey == "" then
        return nil
    end
    local db = Store.GetDB()
    if type(db.socialGuestbook) ~= "table" then
        return nil
    end
    local lowerKey = string.lower(ownerKey)
    for i = 1, #db.socialGuestbook do
        local entry = db.socialGuestbook[i]
        if type(entry) == "table" and type(entry.ownerKey) == "string" and string.lower(entry.ownerKey) == lowerKey then
            return copyGuestbookEntry(entry)
        end
    end
    return nil
end

---@param now? number
---@return AzerotchiDB
function Store.Reset(now)
    AzerotchiDB = defaultDB()
    return Store.Init(now)
end
