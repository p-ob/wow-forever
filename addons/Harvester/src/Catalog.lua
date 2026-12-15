local _, ns = ...
---@type string, HarvesterNS

local Catalog = {}
ns.Catalog = Catalog

local Safe = POBCore.Safe

---@type table<HarvesterCategory, HarvesterColor>
Catalog.CATEGORY_COLORS = {
    mining = { r = 0.95, g = 0.68, b = 0.25 },
    herbalism = { r = 0.30, g = 0.88, b = 0.42 },
    fishing = { r = 0.30, g = 0.72, b = 0.98 },
    treasure = { r = 0.98, g = 0.84, b = 0.22 },
}

---@type table<HarvesterCategory, string>
Catalog.CATEGORY_LABELS = {
    mining = "Mining",
    herbalism = "Herbalism",
    fishing = "Fishing",
    treasure = "Treasure",
}

---@type table<HarvesterCategory, string>
Catalog.SPOT_LABELS = {
    mining = "Ore Spot",
    herbalism = "Herb Spot",
    fishing = "Fishing Spot",
    treasure = "Treasure Spot",
}

-- Standard WoW icon fileIDs (Classic-era & universal across 12.0 engine).
---@type table<HarvesterCategory, integer>
Catalog.CATEGORY_ICONS = {
    mining = 136248,    -- Trade_Mining (pickaxe)
    herbalism = 136246, -- Trade_Herbalism (flower)
    fishing = 136245,   -- Trade_Fishing (fishing rod)
    treasure = 132594,  -- INV_Box_01 (chest)
}

local ICON_COPPER = 134566
local ICON_TIN = 134579
local ICON_SILVER = 134578
local ICON_IRON = 134572
local ICON_GOLD = 134570
local ICON_MITHRIL = 134576
local ICON_TRUESILVER = 134580
local ICON_DARK_IRON = 134567
local ICON_THORIUM = 134577
local ICON_OBSIDIAN = 134573

local ICON_HERB_GREEN = 134187
local ICON_HERB_FLOWER = 134210
local ICON_HERB_LOTUS = 134207
local ICON_HERB_MUSHROOM = 134532
local ICON_HERB_ROOT = 134185
local ICON_HERB_SUN = 134224
local ICON_HERB_ICE = 134213

local ICON_FISH_POOL = 134300
local ICON_WRECKAGE = 132596
local ICON_ELEMENTAL_WATER = 132852

-- Indexed by lowercase node name for O(1) lookup.
---@type table<string, HarvesterCatalogEntry>
Catalog.NODES = {}

---@param name string
---@param category HarvesterCategory
---@param icon integer
---@param minSkill? integer
local function addNode(name, category, icon, minSkill)
    Catalog.NODES[string.lower(name)] = {
        name = name,
        category = category,
        icon = icon,
        minSkill = minSkill,
    }
end

-- Mining nodes
addNode("Copper Vein", "mining", ICON_COPPER, 1)
addNode("Tin Vein", "mining", ICON_TIN, 65)
addNode("Silver Vein", "mining", ICON_SILVER, 75)
addNode("Incendicite Mineral Vein", "mining", ICON_IRON, 65)
addNode("Lesser Bloodstone Deposit", "mining", ICON_IRON, 75)
addNode("Iron Deposit", "mining", ICON_IRON, 125)
addNode("Indurium Mineral Vein", "mining", ICON_IRON, 150)
addNode("Gold Vein", "mining", ICON_GOLD, 155)
addNode("Mithril Deposit", "mining", ICON_MITHRIL, 175)
addNode("Ooze Covered Mithril Deposit", "mining", ICON_MITHRIL, 175)
addNode("Ooze Covered Silver Vein", "mining", ICON_SILVER, 75)
addNode("Ooze Covered Gold Vein", "mining", ICON_GOLD, 155)
addNode("Truesilver Deposit", "mining", ICON_TRUESILVER, 230)
addNode("Ooze Covered Truesilver Deposit", "mining", ICON_TRUESILVER, 230)
addNode("Dark Iron Deposit", "mining", ICON_DARK_IRON, 230)
addNode("Small Thorium Vein", "mining", ICON_THORIUM, 245)
addNode("Ooze Covered Thorium Vein", "mining", ICON_THORIUM, 245)
addNode("Rich Thorium Vein", "mining", ICON_THORIUM, 275)
addNode("Ooze Covered Rich Thorium Vein", "mining", ICON_THORIUM, 275)
addNode("Hakkari Thorium Vein", "mining", ICON_THORIUM, 275)
addNode("Small Obsidian Chunk", "mining", ICON_OBSIDIAN, 305)
addNode("Large Obsidian Chunk", "mining", ICON_OBSIDIAN, 305)

-- Herbalism nodes
addNode("Peacebloom", "herbalism", ICON_HERB_FLOWER, 1)
addNode("Silverleaf", "herbalism", ICON_HERB_GREEN, 1)
addNode("Earthroot", "herbalism", ICON_HERB_ROOT, 15)
addNode("Mageroyal", "herbalism", ICON_HERB_FLOWER, 50)
addNode("Briarthorn", "herbalism", ICON_HERB_ROOT, 70)
addNode("Stranglekelp", "herbalism", ICON_HERB_GREEN, 85)
addNode("Bruiseweed", "herbalism", ICON_HERB_GREEN, 100)
addNode("Wild Steelbloom", "herbalism", ICON_HERB_FLOWER, 115)
addNode("Grave Moss", "herbalism", ICON_HERB_GREEN, 120)
addNode("Kingsblood", "herbalism", ICON_HERB_FLOWER, 125)
addNode("Liferoot", "herbalism", ICON_HERB_ROOT, 150)
addNode("Fadeleaf", "herbalism", ICON_HERB_GREEN, 160)
addNode("Goldthorn", "herbalism", ICON_HERB_FLOWER, 170)
addNode("Khadgar's Whisker", "herbalism", ICON_HERB_ROOT, 185)
addNode("Wintersbite", "herbalism", ICON_HERB_ICE, 195)
addNode("Firebloom", "herbalism", ICON_HERB_SUN, 205)
addNode("Purple Lotus", "herbalism", ICON_HERB_LOTUS, 210)
addNode("Arthas' Tears", "herbalism", ICON_HERB_FLOWER, 220)
addNode("Sungrass", "herbalism", ICON_HERB_SUN, 230)
addNode("Blindweed", "herbalism", ICON_HERB_GREEN, 235)
addNode("Ghost Mushroom", "herbalism", ICON_HERB_MUSHROOM, 245)
addNode("Gromsblood", "herbalism", ICON_HERB_FLOWER, 250)
addNode("Golden Sansam", "herbalism", ICON_HERB_SUN, 260)
addNode("Dreamfoil", "herbalism", ICON_HERB_GREEN, 270)
addNode("Mountain Silversage", "herbalism", ICON_HERB_GREEN, 280)
addNode("Plaguebloom", "herbalism", ICON_HERB_FLOWER, 285)
addNode("Icecap", "herbalism", ICON_HERB_ICE, 290)
addNode("Black Lotus", "herbalism", ICON_HERB_LOTUS, 300)
addNode("Bloodvine", "herbalism", ICON_HERB_ROOT, 300)

-- Fishing pools
addNode("Floating Wreckage", "fishing", ICON_WRECKAGE, 1)
addNode("Floating Debris", "fishing", ICON_WRECKAGE, 1)
addNode("Schooner Wreckage", "fishing", ICON_WRECKAGE, 1)
addNode("Bloodsail Wreckage", "fishing", ICON_WRECKAGE, 1)
addNode("School of Deviate Fish", "fishing", ICON_FISH_POOL, 1)
addNode("Oily Blackmouth School", "fishing", ICON_FISH_POOL, 1)
addNode("Firefin Snapper School", "fishing", ICON_FISH_POOL, 1)
addNode("Sagefish School", "fishing", ICON_FISH_POOL, 1)
addNode("Greater Sagefish School", "fishing", ICON_FISH_POOL, 1)
addNode("Stonescale Eel Swarm", "fishing", ICON_FISH_POOL, 1)
addNode("School of Tastyfish", "fishing", ICON_FISH_POOL, 1)
addNode("Pure Water", "fishing", ICON_ELEMENTAL_WATER, 1)
addNode("Patch of Elemental Water", "fishing", ICON_ELEMENTAL_WATER, 1)

-- Treasure / world containers & lockpicking footlockers
addNode("Battered Chest", "treasure", Catalog.CATEGORY_ICONS.treasure, 1)
addNode("Tattered Chest", "treasure", Catalog.CATEGORY_ICONS.treasure, 1)
addNode("Solid Chest", "treasure", Catalog.CATEGORY_ICONS.treasure, 1)
addNode("Large Battered Chest", "treasure", Catalog.CATEGORY_ICONS.treasure, 1)
addNode("Large Solid Chest", "treasure", Catalog.CATEGORY_ICONS.treasure, 1)
addNode("Large Iron Bound Chest", "treasure", Catalog.CATEGORY_ICONS.treasure, 1)
addNode("Large Mithril Bound Chest", "treasure", Catalog.CATEGORY_ICONS.treasure, 1)
addNode("Bound Adamantite Chest", "treasure", Catalog.CATEGORY_ICONS.treasure, 1)
addNode("Buccaneer's Strongbox", "treasure", Catalog.CATEGORY_ICONS.treasure, 1)
addNode("Practice Lockbox", "treasure", Catalog.CATEGORY_ICONS.treasure, 1)
addNode("Battered Footlocker", "treasure", Catalog.CATEGORY_ICONS.treasure, 1)
addNode("Waterlogged Footlocker", "treasure", Catalog.CATEGORY_ICONS.treasure, 70)
addNode("Dented Footlocker", "treasure", Catalog.CATEGORY_ICONS.treasure, 110)
addNode("Mossy Footlocker", "treasure", Catalog.CATEGORY_ICONS.treasure, 175)
addNode("Scarlet Footlocker", "treasure", Catalog.CATEGORY_ICONS.treasure, 225)
addNode("Giant Clam", "treasure", Catalog.CATEGORY_ICONS.treasure, 1)

-- Known gathering spell IDs (Classic + modern shared IDs).
local SPELL_ID_CATEGORY = {
    [2575] = "mining",
    [2576] = "mining",
    [3564] = "mining",
    [10248] = "mining",
    [29354] = "mining",
    [32606] = "mining",
    [2366] = "herbalism",
    [2368] = "herbalism",
    [3570] = "herbalism",
    [11993] = "herbalism",
    [28695] = "herbalism",
    [7620] = "fishing",
    [7731] = "fishing",
    [7732] = "fishing",
    [18248] = "fishing",
    [33095] = "fishing",
    [131474] = "fishing",
    [1804] = "treasure", -- Pick Lock
    [3365] = "treasure", -- Opening
    [22810] = "treasure",
}

local SPELL_NAME_PATTERNS = {
    { pattern = "^mining$", category = "mining" },
    { pattern = "herb gathering", category = "herbalism" },
    { pattern = "^herbalism$", category = "herbalism" },
    { pattern = "^fishing$", category = "fishing" },
    { pattern = "^opening", category = "treasure" },
    { pattern = "^pick lock", category = "treasure" },
}

local NAME_KEYWORD_CATEGORY = {
    { pattern = "vein", category = "mining", plain = true },
    { pattern = "deposit", category = "mining", plain = true },
    { pattern = "mineral", category = "mining", plain = true },
    { pattern = "obsidian", category = "mining", plain = true },
    { pattern = "[^%a]ore[^%a]", category = "mining", plain = false },
    { pattern = "school", category = "fishing", plain = true },
    { pattern = "swarm", category = "fishing", plain = true },
    { pattern = "wreckage", category = "fishing", plain = true },
    { pattern = "debris", category = "fishing", plain = true },
    { pattern = "pure water", category = "fishing", plain = true },
    { pattern = "elemental water", category = "fishing", plain = true },
    { pattern = "chest", category = "treasure", plain = true },
    { pattern = "strongbox", category = "treasure", plain = true },
    { pattern = "footlocker", category = "treasure", plain = true },
}

function Catalog.CategoryFromSpell(spellID, spellName)
    if spellID and SPELL_ID_CATEGORY[spellID] then
        return SPELL_ID_CATEGORY[spellID]
    end
    local resolvedName = spellName
    if (not resolvedName or resolvedName == "") and spellID then
        resolvedName = Safe.TryString(C_Spell and C_Spell.GetSpellName, spellID)
    end
    if type(resolvedName) == "string" and resolvedName ~= "" then
        local lower = string.lower(resolvedName)
        for i = 1, #SPELL_NAME_PATTERNS do
            local rule = SPELL_NAME_PATTERNS[i]
            if string.find(lower, rule.pattern) then
                return rule.category
            end
        end
    end
    return nil
end

function Catalog.ResolveNode(name, categoryHint)
    local cleanName = ns.Util.Trim(ns.Util.SafeStr(name, ""))
    if cleanName ~= "" then
        local exact = Catalog.NODES[string.lower(cleanName)]
        if exact then
            return exact.category, exact.name, exact.icon
        end
        local lower = string.lower(cleanName)
        local padded = " " .. lower .. " "
        for i = 1, #NAME_KEYWORD_CATEGORY do
            local rule = NAME_KEYWORD_CATEGORY[i]
            local hay = rule.plain and lower or padded
            if string.find(hay, rule.pattern, 1, rule.plain) then
                local cat = rule.category
                return cat, cleanName, Catalog.CATEGORY_ICONS[cat]
            end
        end
        -- Shorthand substring match against known catalog entries (e.g. "mithril" -> "Mithril Deposit")
        for key, entry in pairs(Catalog.NODES) do
            if string.find(key, lower, 1, true) then
                return entry.category, entry.name, entry.icon
            end
        end
    end

    if categoryHint and Catalog.CATEGORY_ICONS[categoryHint] then
        local fallbackName = cleanName ~= "" and cleanName or (Catalog.CATEGORY_LABELS[categoryHint] .. " Node")
        return categoryHint, fallbackName, Catalog.CATEGORY_ICONS[categoryHint]
    end

    return nil, cleanName, Catalog.CATEGORY_ICONS.mining
end
