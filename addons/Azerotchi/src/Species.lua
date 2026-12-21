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

-- Hybrid playstyle pairs (secondary >= 50% of primary) unlock all 6 expanded species via Mystery Egg.
---@type table<string, AzerotchiSpeciesId>
local MYSTERY_HYBRID_SPECIES = {
    ["combat+travel"] = "wolf",
    ["combat+questing"] = "raptor",
    ["combat+fishing"] = "duskbat",
    ["questing+travel"] = "galestrider",
    ["fishing+questing"] = "clockwork",
    ["fishing+travel"] = "ram",
}

---Resolves a Mystery Egg's hatched species from accumulated playstyle weights.
---@param weights? AzerotchiMysteryWeights
---@param faction? string
---@return AzerotchiSpeciesId speciesId
---@return AzerotchiWeightCategory? winningCategory
function Species.ResolveMystery(weights, faction)
    local entries = {
        { cat = "travel", score = (weights and weights.travel) or 0, tie = 4 },
        { cat = "questing", score = (weights and weights.questing) or 0, tie = 3 },
        { cat = "fishing", score = (weights and weights.fishing) or 0, tie = 2 },
        { cat = "combat", score = (weights and weights.combat) or 0, tie = 1 },
    }
    table.sort(entries, function(a, b)
        if a.score ~= b.score then
            return a.score > b.score
        end
        return a.tie > b.tie
    end)

    local best = entries[1]
    local second = entries[2]
    local bestCategory = best.cat --[[@as AzerotchiWeightCategory]]
    local bestScore = best.score

    if bestScore <= 0 then
        if faction == "Horde" then
            return "wyvern", nil
        elseif faction == "Alliance" then
            return "gryphon", nil
        end
        return "whelpling", nil
    end

    if second.score > 0 and (second.score * 2) >= bestScore then
        local a, b = best.cat, second.cat
        if a > b then
            a, b = b, a
        end
        local hybrid = MYSTERY_HYBRID_SPECIES[a .. "+" .. b]
        if hybrid then
            return hybrid, bestCategory
        end
    end

    if bestCategory == "combat" then
        return "whelpling", "combat"
    elseif bestCategory == "fishing" then
        return "murloc", "fishing"
    elseif bestCategory == "questing" then
        return "moonkin", "questing"
    end

    if faction == "Horde" then
        return "wyvern", "travel"
    end
    return "gryphon", "travel"
end
