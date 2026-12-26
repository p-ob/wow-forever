---@type string, AzerotchiNS
local _, ns = ...

local C = ns.C
local RARITY = C.RARITY
local MILESTONE_ID = C.MILESTONE_ID

---@type AzerotchiSpeciesModule
---@diagnostic disable-next-line: missing-fields
local Species = {}
ns.Species = Species

---@type AzerotchiSpeciesId[]
Species.ORDER = {
    "gryphon",
    "ram",
    "moonkin",
    "clockwork",
    "wolf",
    "wyvern",
    "raptor",
    "duskbat",
    "galestrider",
    "whelpling",
    "murloc",
    -- Unlockable Boss-Defeat Prestige Species (#339)
    "gnoll",
    "corehound",
    "onyxian",
    "firelord",
    -- Unlockable Social Companion Species (#440 / #309)
    "pug",
    -- Unlockable Exploration Companion Species (#441)
    "skyborne_bear",
}

---@type table<AzerotchiSpeciesId, AzerotchiSpecies>
Species.LIST = {
    gryphon = {
        id = "gryphon",
        name = "Gryphon",
        eggName = "Feathered Gryphon Egg",
        faction = "Alliance",
        races = { "Human" },
        flavor = "Proud sky-mount of Stormwind.",
        danceMotion = "hop",
        danceFps = 7,
    },
    ram = {
        id = "ram",
        name = "Snow Ram",
        eggName = "Snow Ram Egg",
        faction = "Alliance",
        races = { "Dwarf" },
        flavor = "Sturdy ram of Dun Morogh.",
        danceMotion = "hop",
        danceFps = 6,
    },
    moonkin = {
        id = "moonkin",
        name = "Moonkin Hatchling",
        eggName = "Starlit Moonkin Egg",
        faction = "Alliance",
        races = { "NightElf" },
        flavor = "Starlit hatchling of Teldrassil.",
        danceMotion = "dance",
        danceFps = 6,
    },
    clockwork = {
        id = "clockwork",
        name = "Clockwork Squirrel",
        eggName = "Clockwork Capsule",
        faction = "Alliance",
        races = { "Gnome" },
        flavor = "Brass Gnomeregan wind-up critter.",
        danceMotion = "bob",
        danceFps = 7,
    },
    wolf = {
        id = "wolf",
        name = "Frostwolf Pup",
        eggName = "Frostwolf Bundle",
        faction = "Horde",
        races = { "Orc" },
        flavor = "Loyal pup of the Frostwolf clan.",
        danceMotion = "dance",
        danceFps = 7,
    },
    wyvern = {
        id = "wyvern",
        name = "Wyvern",
        eggName = "Wind-Rider Wyvern Egg",
        faction = "Horde",
        races = { "Tauren" },
        flavor = "Wind-rider cub of Kalimdor.",
        danceMotion = "swirl",
        danceFps = 7,
    },
    raptor = {
        id = "raptor",
        name = "Raptor Hatchling",
        eggName = "Plumed Raptor Egg",
        faction = "Horde",
        races = { "Troll" },
        flavor = "Plumed hatchling of the Darkspear.",
        danceMotion = "hop",
        danceFps = 8,
    },
    duskbat = {
        id = "duskbat",
        name = "Duskbat",
        eggName = "Tirisfal Duskbat Egg",
        faction = "Horde",
        races = { "Scourge" },
        flavor = "Twilight bat of Tirisfal Glades.",
        danceMotion = "swirl",
        danceFps = 7,
    },
    galestrider = {
        id = "galestrider",
        name = "Galestrider Chick",
        eggName = "Zephyr Galestrider Egg",
        faction = nil,
        races = { "Skyborne" },
        flavor = "Swift chick of Zephras Isle.",
        danceMotion = "swirl",
        danceFps = 8,
    },
    whelpling = {
        id = "whelpling",
        name = "Whelpling",
        eggName = "Ember-Scaled Whelpling Egg",
        faction = nil,
        races = {},
        flavor = "Fiery whelp with an eye for loot.",
        rarity = RARITY.RARE,
        unlockMilestoneId = MILESTONE_ID.ALL_GROWN_UP,
        unlockHint = "Raise a companion to Adult (All Grown Up)",
        danceMotion = "hop",
        danceFps = 7,
    },
    murloc = {
        id = "murloc",
        name = "Murloc",
        eggName = "Tidal Murloc Egg",
        faction = nil,
        races = {},
        flavor = "Mrglglgl! Coastal tadpole and fisher.",
        rarity = RARITY.RARE,
        unlockMilestoneId = MILESTONE_ID.SALTY_SIDEKICK,
        unlockHint = "Catch 300 fish (Salty Sidekick)",
        danceMotion = "dance",
        danceFps = 8,
        headAnchor = {
            front = { dy = 3 },
            walk_side = { dy = 3 },
            fly_side = { dy = 4 },
        },
    },
    gnoll = {
        id = "gnoll",
        name = "Mini Gnoll Pup",
        eggName = "Spotted Gnoll Bundle",
        faction = nil,
        races = {},
        flavor = "Scrappy Riverpaw pup of Elwynn Forest.",
        rarity = RARITY.RARE,
        unlockMilestoneId = MILESTONE_ID.BOSS_HOGGER,
        unlockHint = "Defeat Hogger (Wanted: Hogger)",
        danceMotion = "dance",
        danceFps = 7,
    },
    corehound = {
        id = "corehound",
        name = "Core Hound Pup",
        eggName = "Molten Core Hound Egg",
        faction = nil,
        races = {},
        flavor = "Fiery volcanic pup with a blazing ember mane.",
        rarity = RARITY.EPIC,
        unlockMilestoneId = MILESTONE_ID.BOSS_COREHOUND,
        unlockHint = "Defeat Magmadar or The Beast",
        danceMotion = "hop",
        danceFps = 7,
    },
    onyxian = {
        id = "onyxian",
        name = "Onyxian Whelpling",
        eggName = "Onyxian Clutch Egg",
        faction = nil,
        races = {},
        flavor = "Obsidian broodling of Onyxia's Lair.",
        rarity = RARITY.EPIC,
        unlockMilestoneId = MILESTONE_ID.BOSS_ONYXIA,
        unlockHint = "Defeat Onyxia in Onyxia's Lair",
        danceMotion = "swirl",
        danceFps = 6,
    },
    firelord = {
        id = "firelord",
        name = "Lil' Firelord",
        eggName = "Smoldering Elemental Core",
        faction = nil,
        races = {},
        flavor = "Tiny molten lord forged in the Firelands.",
        rarity = RARITY.LEGENDARY,
        unlockMilestoneId = MILESTONE_ID.BOSS_RAGNAROS,
        unlockHint = "Defeat Ragnaros in Molten Core",
        danceMotion = "swirl",
        danceFps = 7,
    },
    pug = {
        id = "pug",
        name = "Perky Pug",
        eggName = "Collared Pug Egg",
        faction = nil,
        races = {},
        flavor = "Cheerful party pup who loves making new friends.",
        rarity = RARITY.RARE,
        unlockMilestoneId = MILESTONE_ID.PLAYDATE_BUDDY,
        unlockHint = "Complete 5 companion playdates (Playdate Pal)",
        danceMotion = "hop",
        danceFps = 8,
    },
    skyborne_bear = {
        id = "skyborne_bear",
        name = "Skyborne Bear",
        eggName = "Windborne Bear Egg",
        faction = nil,
        races = {},
        flavor = "Wind-blessed cub of the Great Ursera Spirit.",
        rarity = RARITY.RARE,
        unlockMilestoneId = MILESTONE_ID.WORLD_EXPLORER,
        unlockHint = "Discover all 9 travel backdrops (World Explorer)",
        danceMotion = "hop",
        danceFps = 7,
    },
}

---@param id string
---@return AzerotchiSpecies?
function Species.Get(id)
    if type(id) ~= "string" then
        return nil
    end
    ---@type AzerotchiSpecies?
    local entry = Species.LIST[id]
    return entry
end

---@param id string
---@return boolean
function Species.IsValid(id)
    return Species.Get(id) ~= nil
end

---@return AzerotchiSpecies[]
function Species.GetAll()
    ---@type AzerotchiSpecies[]
    local out = {}
    for i = 1, #Species.ORDER do
        local id = Species.ORDER[i]
        out[#out + 1] = Species.LIST[id]
    end
    return out
end

---Returns the recommended species for a character's race and faction.
---@param raceFile? string
---@param faction? string
---@return AzerotchiSpeciesId
function Species.GetAffinity(raceFile, faction)
    if type(raceFile) == "string" and raceFile ~= "" then
        for i = 1, #Species.ORDER do
            local entry = Species.LIST[Species.ORDER[i]]
            for j = 1, #entry.races do
                if entry.races[j] == raceFile then
                    return entry.id
                end
            end
        end
    end

    if faction == "Horde" then
        return "wyvern"
    end
    if faction == "Alliance" then
        return "gryphon"
    end
    return "galestrider"
end

---Resolves a Mystery Egg's hatched species uniformly at random from the starter roster (never bypassing locked boss species, #331, #339).
---@return AzerotchiSpeciesId speciesId
function Species.ResolveMystery()
    local pool = {}
    for i = 1, #Species.ORDER do
        local sp = Species.LIST[Species.ORDER[i]]
        if sp and not sp.unlockMilestoneId then
            pool[#pool + 1] = sp.id
        end
    end
    local count = #pool
    if count == 0 then
        return "gryphon"
    end
    local idx = math.random(1, count)
    return pool[idx] or "gryphon"
end
