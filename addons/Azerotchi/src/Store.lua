---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiStoreModule
---@diagnostic disable-next-line: missing-fields
local Store = {}
ns.Store = Store

Store.SCHEMA_VERSION = 1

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

local cachedCharKey = nil

---@param v any
---@return boolean
local function isSecret(v)
    return type(issecretvalue) == "function" and issecretvalue(v) == true
end

---@return string
function Store.GetCharKey()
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

    if type(name) == "string" and name ~= "" and type(realm) == "string" and realm ~= "" then
        cachedCharKey = name .. "-" .. realm
        return cachedCharKey
    end
    if cachedCharKey then
        return cachedCharKey
    end

    local safeName = (type(name) == "string" and name ~= "") and name or "Unknown"
    local safeRealm = (type(realm) == "string" and realm ~= "") and realm or "Realm"
    return safeName .. "-" .. safeRealm
end

---@return AzerotchiSettings
local function defaultSettings()
    return {
        sharedPet = false,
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
        sharedPetId = nil,
        lastActivePetId = nil,
        activeByChar = {},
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
        local babyBase = (ns.Sim and ns.Sim.STAGE_BABY_XP) or 1500
        local adultBase = (ns.Sim and ns.Sim.STAGE_ADULT_XP) or 15000
        local legacyBabyBase = 100
        local legacyAdultBase = 350
        for _, pet in pairs(db.pets) do
            if type(pet) == "table" then
                if pet.paused == nil then
                    pet.paused = false
                end
                -- Migrate legacy Babies whose growthXP predates the 1-60 threshold tuning
                -- so their displayed Baby progress bar is preserved instead of clamping to 0.
                if pet.stage == "baby" and type(pet.growthXP) == "number" and pet.growthXP < babyBase then
                    if pet.growthXP < legacyAdultBase then
                        local legacyPct = ns.Sim.Clamp(
                            (pet.growthXP - legacyBabyBase) / (legacyAdultBase - legacyBabyBase),
                            0,
                            1
                        )
                        pet.growthXP = math.floor(babyBase + legacyPct * (adultBase - babyBase) + 0.5)
                    else
                        pet.growthXP = babyBase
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

---@return AzerotchiPet[]
function Store.ListPets()
    local db = Store.GetDB()
    ---@type AzerotchiPet[]
    local out = {}
    for i = 1, #db.petOrder do
        local pet = db.pets[db.petOrder[i]]
        if pet then
            out[#out + 1] = pet
        end
    end
    return out
end

---@param charKey? string
---@return string?
function Store.GetActivePetId(charKey)
    local db = Store.GetDB()
    if db.settings.sharedPet then
        if db.sharedPetId and db.pets[db.sharedPetId] then
            return db.sharedPetId
        end
        return db.petOrder[1]
    end
    local key = charKey or Store.GetCharKey()
    local petId = db.activeByChar[key]
    if petId and db.pets[petId] then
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

---@param speciesChoice AzerotchiEggChoice
---@param name? string
---@param now? number
---@param charKey? string
---@return AzerotchiPet
function Store.AdoptEgg(speciesChoice, name, now, charKey)
    local db = Store.GetDB()
    local ts = now or Store.Now()

    local outgoing = Store.GetActivePet(charKey)
    if outgoing then
        if outgoing.paused ~= true then
            tickPetAndNotify(outgoing, ts)
        end
        outgoing.paused = true
    end

    local id = "pet-" .. tostring(db.nextPetNum)
    db.nextPetNum = db.nextPetNum + 1

    local pet = ns.Sim.CreatePet({
        id = id,
        name = name,
        species = speciesChoice,
        now = ts,
    })
    pet.paused = false

    db.pets[id] = pet
    db.petOrder[#db.petOrder + 1] = id

    if db.settings.sharedPet then
        db.sharedPetId = id
    else
        local key = charKey or Store.GetCharKey()
        db.activeByChar[key] = id
    end
    if not db.sharedPetId then
        db.sharedPetId = id
    end
    db.lastActivePetId = id

    return pet
end

---Switches the active pet. Ticks any outgoing active pet first so elapsed active time
---is never discarded, marks it paused, and resumes the newly activated pet at `now`
---so inactive pets sitting in the Menagerie pause cleanly with zero decay.
---@param petId string
---@param now? number
---@param charKey? string
---@return boolean
function Store.SetActivePet(petId, now, charKey)
    local db = Store.GetDB()
    local target = db.pets[petId]
    if not target then
        return false
    end

    local ts = now or Store.Now()
    local prev = Store.GetActivePet(charKey)

    if prev and prev.id == target.id then
        -- Already active: never reset lastTickAt (which would suppress decay/growth).
        if target.paused then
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
    end

    target.paused = false
    target.lastTickAt = ts

    if db.settings.sharedPet then
        db.sharedPetId = petId
    else
        local key = charKey or Store.GetCharKey()
        db.activeByChar[key] = petId
    end
    db.lastActivePetId = target.id
    return true
end

---@param enabled boolean
---@param now? number
---@param charKey? string
---@return boolean
function Store.SetSharedMode(enabled, now, charKey)
    local db = Store.GetDB()
    local ts = now or Store.Now()
    local wantShared = enabled == true
    local current = Store.GetActivePet(charKey)

    if db.settings.sharedPet == wantShared then
        return db.settings.sharedPet
    end

    db.settings.sharedPet = wantShared
    if db.settings.sharedPet then
        if current then
            db.sharedPetId = current.id
        elseif not db.sharedPetId and db.petOrder[1] then
            db.sharedPetId = db.petOrder[1]
        end
    end

    local nextActive = Store.GetActivePet(charKey)
    if current and (not nextActive or nextActive.id ~= current.id) then
        if current.paused ~= true then
            tickPetAndNotify(current, ts)
        end
        current.paused = true
    end

    if nextActive then
        local changedPet = (not current) or (nextActive.id ~= current.id)
        if changedPet or nextActive.paused then
            nextActive.paused = false
            nextActive.lastTickAt = ts
        end
        db.lastActivePetId = nextActive.id
    else
        db.lastActivePetId = nil
    end

    return db.settings.sharedPet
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

---@param now? number
---@return AzerotchiDB
function Store.Reset(now)
    AzerotchiDB = defaultDB()
    return Store.Init(now)
end
