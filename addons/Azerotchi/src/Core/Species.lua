---@type string, AzerotchiNS
local _, ns = ...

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
}

---@type table<AzerotchiSpeciesId, AzerotchiSpecies>
Species.LIST = {
    gryphon = {
        id = "gryphon",
        name = "Gryphon",
        eggName = "Feathered Gryphon Egg",
        faction = "Alliance",
        races = { "Human" },
        flavor = "Proud sky-companion of Stormwind.",
    },
    ram = {
        id = "ram",
        name = "Snow Ram",
        eggName = "Snow Ram Egg",
        faction = "Alliance",
        races = { "Dwarf" },
        flavor = "Sturdy Dun Morogh mountain buddy.",
    },
    moonkin = {
        id = "moonkin",
        name = "Moonkin Hatchling",
        eggName = "Starlit Moonkin Egg",
        faction = "Alliance",
        races = { "NightElf" },
        flavor = "Owlish woodland friend of starlight.",
    },
    clockwork = {
        id = "clockwork",
        name = "Clockwork Squirrel",
        eggName = "Clockwork Capsule",
        faction = "Alliance",
        races = { "Gnome" },
        flavor = "Brass Gnomeregan wind-up pal.",
    },
    wolf = {
        id = "wolf",
        name = "Frostwolf Pup",
        eggName = "Frostwolf Bundle",
        faction = "Horde",
        races = { "Orc" },
        flavor = "Loyal frost-furred Durotar pup.",
    },
    wyvern = {
        id = "wyvern",
        name = "Wyvern",
        eggName = "Wind-Rider Wyvern Egg",
        faction = "Horde",
        races = { "Tauren" },
        flavor = "Playful Kalimdor wind-rider cub.",
    },
    raptor = {
        id = "raptor",
        name = "Raptor Hatchling",
        eggName = "Plumed Raptor Egg",
        faction = "Horde",
        races = { "Troll" },
        flavor = "Bright-plumed Darkspear hatchling.",
    },
    duskbat = {
        id = "duskbat",
        name = "Duskbat",
        eggName = "Tirisfal Duskbat Egg",
        faction = "Horde",
        races = { "Scourge" },
        flavor = "Cozy twilight bat of Tirisfal.",
    },
    galestrider = {
        id = "galestrider",
        name = "Galestrider Chick",
        eggName = "Zephyr Galestrider Egg",
        faction = nil,
        races = { "Skyborne" },
        flavor = "Wind-touched chick of Zephras Isle.",
    },
    whelpling = {
        id = "whelpling",
        name = "Whelpling",
        eggName = "Ember-Scaled Whelpling Egg",
        faction = nil,
        races = {},
        flavor = "Dragonkin who loves dungeons & loot.",
    },
    murloc = {
        id = "murloc",
        name = "Murloc",
        eggName = "Tidal Murloc Egg",
        faction = nil,
        races = {},
        flavor = "Excitable coastal tadpole & fisher.",
    },
    gnoll = {
        id = "gnoll",
        name = "Mini Gnoll Pup",
        eggName = "Spotted Gnoll Bundle",
        faction = nil,
        races = {},
        flavor = "Scrappy Riverpaw pup of Elwynn Forest.",
        rarity = "rare",
        unlockMilestoneId = "boss_hogger",
        unlockHint = "Defeat Hogger (Wanted: Hogger)",
        voiceSpecies = "wolf",
    },
    corehound = {
        id = "corehound",
        name = "Core Hound Pup",
        eggName = "Molten Core Hound Egg",
        faction = nil,
        races = {},
        flavor = "Fiery volcanic pup with a blazing ember mane.",
        rarity = "epic",
        unlockMilestoneId = "boss_corehound",
        unlockHint = "Defeat Magmadar or The Beast",
        voiceSpecies = "wolf",
    },
    onyxian = {
        id = "onyxian",
        name = "Onyxian Whelpling",
        eggName = "Onyxian Clutch Egg",
        faction = nil,
        races = {},
        flavor = "Obsidian broodling of Onyxia's Lair.",
        rarity = "epic",
        unlockMilestoneId = "boss_onyxia",
        unlockHint = "Defeat Onyxia in Onyxia's Lair",
        voiceSpecies = "whelpling",
    },
    firelord = {
        id = "firelord",
        name = "Lil' Firelord",
        eggName = "Smoldering Elemental Core",
        faction = nil,
        races = {},
        flavor = "Tiny molten lord forged in the Firelands.",
        rarity = "legendary",
        unlockMilestoneId = "boss_ragnaros",
        unlockHint = "Defeat Ragnaros in Molten Core",
        voiceSpecies = "whelpling",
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
    return "whelpling"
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
