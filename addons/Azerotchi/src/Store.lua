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

---@return string
function Store.GetCharKey()
    local name = type(UnitName) == "function" and UnitName("player") or nil
    local realm = type(GetRealmName) == "function" and GetRealmName() or nil
    if type(issecretvalue) == "function" then
        if issecretvalue(name) then
            name = nil
        end
        if issecretvalue(realm) then
            realm = nil
        end
    end
    name = (type(name) == "string" and name ~= "") and name or "Unknown"
    realm = (type(realm) == "string" and realm ~= "") and realm or "Realm"
    return name .. "-" .. realm
end

---@return AzerotchiSettings
local function defaultSettings()
    return {
        sharedPet = false,
        containedOnly = false,
        autoContainInCombat = true,
        calmCooldownSec = 180,
        minimized = false,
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
    end
    if type(db.petOrder) ~= "table" then
        db.petOrder = {}
    end
    if type(db.activeByChar) ~= "table" then
        db.activeByChar = {}
    end
end

---@param now? number
---@return AzerotchiDB
function Store.Init(now)
    if type(AzerotchiDB) ~= "table" then
        AzerotchiDB = defaultDB()
    else
        normalizeDB(AzerotchiDB)
    end
    -- Ensure active pet timestamp is initialized if needed.
    local active = Store.GetActivePet()
    if active and (not active.lastTickAt or active.lastTickAt == 0) then
        active.lastTickAt = now or Store.Now()
    end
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
    local id = "pet-" .. tostring(db.nextPetNum)
    db.nextPetNum = db.nextPetNum + 1

    local pet = ns.Sim.CreatePet({
        id = id,
        name = name,
        species = speciesChoice,
        now = ts,
    })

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

    return pet
end

---Switches the active pet. The newly activated pet's lastTickAt is stamped to `now`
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
    if prev and prev.id ~= target.id then
        prev.lastTickAt = ts
    end

    target.lastTickAt = ts

    if db.settings.sharedPet then
        db.sharedPetId = petId
    else
        local key = charKey or Store.GetCharKey()
        db.activeByChar[key] = petId
    end
    return true
end

---@param enabled boolean
---@param now? number
---@param charKey? string
---@return boolean
function Store.SetSharedMode(enabled, now, charKey)
    local db = Store.GetDB()
    local ts = now or Store.Now()
    local current = Store.GetActivePet(charKey)

    db.settings.sharedPet = enabled == true
    if db.settings.sharedPet then
        if current then
            db.sharedPetId = current.id
        elseif not db.sharedPetId and db.petOrder[1] then
            db.sharedPetId = db.petOrder[1]
        end
    end

    local nextActive = Store.GetActivePet(charKey)
    if nextActive then
        nextActive.lastTickAt = ts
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
    local faction = opts and opts.faction or nil
    if not faction and type(UnitFactionGroup) == "function" then
        local f = UnitFactionGroup("player")
        if type(f) == "string" then
            faction = f
        end
    end
    local resting = opts and opts.resting
    if resting == nil and type(IsResting) == "function" then
        resting = IsResting() == true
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
