---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiSpeciesModule
---@diagnostic disable-next-line: missing-fields
local Species = {}
ns.Species = Species

---@type AzerotchiSpeciesId[]
Species.ORDER = {
    "gryphon",
    "wyvern",
    "moonkin",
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
        races = { "Human", "Dwarf", "Gnome", "HighElf" },
        flavor = "A proud, fluffy sky-companion favored across the Eastern Kingdoms.",
    },
    wyvern = {
        id = "wyvern",
        name = "Wyvern",
        eggName = "Wind-Rider Wyvern Egg",
        faction = "Horde",
        races = { "Orc", "Tauren", "Troll", "Scourge", "Goblin" },
        flavor = "A fiercely loyal Kalimdor wind-rider with a playful streak.",
    },
    moonkin = {
        id = "moonkin",
        name = "Moonkin Hatchling",
        eggName = "Starlit Moonkin Egg",
        faction = nil,
        races = { "NightElf", "BloodElf" },
        flavor = "A round, owlish woodland buddy drawn to starlight and quiet glades.",
    },
    whelpling = {
        id = "whelpling",
        name = "Whelpling",
        eggName = "Ember-Scaled Whelpling Egg",
        faction = nil,
        races = {},
        flavor = "A tiny Azerothian dragonkin that loves dungeons and shiny loot.",
    },
    murloc = {
        id = "murloc",
        name = "Murloc",
        eggName = "Tidal Murloc Egg",
        faction = nil,
        races = {},
        flavor = "An excitable coastal tadpole who cheers at every splash and catch.",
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

---Resolves a Mystery Egg's hatched species from accumulated playstyle weights.
---@param weights? AzerotchiMysteryWeights
---@param faction? string
---@return AzerotchiSpeciesId speciesId
---@return AzerotchiWeightCategory? winningCategory
function Species.ResolveMystery(weights, faction)
    local combat = (weights and weights.combat) or 0
    local fishing = (weights and weights.fishing) or 0
    local questing = (weights and weights.questing) or 0
    local travel = (weights and weights.travel) or 0

    ---@type AzerotchiWeightCategory
    local bestCategory = "travel"
    local bestScore = travel

    if questing > bestScore then
        bestCategory = "questing"
        bestScore = questing
    end
    if fishing > bestScore then
        bestCategory = "fishing"
        bestScore = fishing
    end
    if combat > bestScore then
        bestCategory = "combat"
        bestScore = combat
    end

    if bestScore <= 0 then
        if faction == "Horde" then
            return "wyvern", nil
        elseif faction == "Alliance" then
            return "gryphon", nil
        end
        return "whelpling", nil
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
