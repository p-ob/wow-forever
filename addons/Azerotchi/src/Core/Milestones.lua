---@type string, AzerotchiNS
local _, ns = ...

local C = ns.C
local EV = C.EVENT
local STAGE = C.STAGE
local CARE = C.CARE
local CARE_BLOCK = C.CARE_BLOCK
local SLOT = C.SLOT
local LOG_CAT = C.LOG_CATEGORY
local MID = C.MILESTONE_ID
local MCAT = C.MILESTONE_CATEGORY
local STAT = C.STAT

---@type AzerotchiMilestonesModule
---@diagnostic disable-next-line: missing-fields
local Milestones = {}
ns.Milestones = Milestones

-- Classic WoW item-quality rarity tiers (#335).
---@type table<AzerotchiMilestoneRarity, AzerotchiRarityDef>
Milestones.RARITIES = {
    poor = { id = "poor", name = "Poor", rank = 1, hex = "ff9d9d9d", r = 0.62, g = 0.62, b = 0.62 },
    common = { id = "common", name = "Common", rank = 2, hex = "ffffffff", r = 1.00, g = 1.00, b = 1.00 },
    uncommon = { id = "uncommon", name = "Uncommon", rank = 3, hex = "ff1eff00", r = 0.12, g = 1.00, b = 0.00 },
    rare = { id = "rare", name = "Rare", rank = 4, hex = "ff0070dd", r = 0.00, g = 0.44, b = 0.87 },
    epic = { id = "epic", name = "Epic", rank = 5, hex = "ffa335ee", r = 0.64, g = 0.21, b = 0.93 },
    legendary = { id = "legendary", name = "Legendary", rank = 6, hex = "ffff8000", r = 1.00, g = 0.50, b = 0.00 },
}

---Resolves a rarity definition from either a rarity key or a milestone def table (defaults safely to `common`).
---@param rarityOrDef? AzerotchiMilestoneRarity|AzerotchiMilestoneDef
---@return AzerotchiRarityDef
function Milestones.GetRarityDef(rarityOrDef)
    local key = nil
    if type(rarityOrDef) == "string" then
        key = rarityOrDef
    elseif type(rarityOrDef) == "table" and type(rarityOrDef.rarity) == "string" then
        key = rarityOrDef.rarity
    end
    return (key and Milestones.RARITIES[key]) or Milestones.RARITIES.common
end

---Formats a non-negative integer with thousands separators (e.g. `50000` -> `"50,000"`).
---@param n? number
---@return string
function Milestones.FormatNumber(n)
    local num = math.floor(tonumber(n) or 0)
    local s = tostring(num)
    local out = s
    while true do
        local nextStr, count = string.gsub(out, "^(-?%d+)(%d%d%d)", "%1,%2")
        out = nextStr
        if count == 0 then
            break
        end
    end
    return out
end

---Counts distinct species raised to Adult across both retained companions and persistent `all_grown_up` history.
---@param starterOnly? boolean When true, only counts starter species (excludes unlockable species).
---@return integer
local function countAccountAdultSpecies(starterOnly)
    local seen = {}
    local count = 0
    local function mark(sp)
        if type(sp) == "string" and sp ~= "" and sp ~= "mystery" and not seen[sp] then
            local spInfo = ns.Species and ns.Species.Get(sp)
            if spInfo and (not starterOnly or not spInfo.unlockMilestoneId) then
                seen[sp] = true
                count = count + 1
            end
        end
    end
    if ns.Store and ns.Store.ForEachAccountPet then
        ns.Store.ForEachAccountPet(function(p)
            if p and p.stage == STAGE.ADULT then
                mark(p.species)
            end
        end)
    elseif ns.Store and ns.Store.ListAccountPets then
        local pets = ns.Store.ListAccountPets()
        for i = 1, #pets do
            local p = pets[i]
            if p and p.stage == STAGE.ADULT then
                mark(p.species)
            end
        end
    end
    if ns.Store and ns.Store.GetMilestoneRecord then
        local rec = ns.Store.GetMilestoneRecord(MID.ALL_GROWN_UP)
        if rec and type(rec.earnedBy) == "table" then
            for _, info in pairs(rec.earnedBy) do
                if type(info) == "table" then
                    mark(info.species)
                end
            end
        end
    end
    return count
end

---Returns 1 if the account has ever raised `targetSpecies` to Adult (including later-released Adults via `all_grown_up` history).
---@param targetSpecies AzerotchiSpeciesId
---@return integer
local function hasAccountAdultSpecies(targetSpecies)
    if ns.Store and ns.Store.ForEachAccountPet then
        local found = false
        ns.Store.ForEachAccountPet(function(p)
            if p and p.species == targetSpecies and p.stage == STAGE.ADULT then
                found = true
                return true
            end
        end)
        if found then
            return 1
        end
    elseif ns.Store and ns.Store.ListAccountPets then
        local pets = ns.Store.ListAccountPets()
        for i = 1, #pets do
            local p = pets[i]
            if p and p.species == targetSpecies and p.stage == STAGE.ADULT then
                return 1
            end
        end
    end
    if ns.Store and ns.Store.GetMilestoneRecord then
        local rec = ns.Store.GetMilestoneRecord(MID.ALL_GROWN_UP)
        if rec and type(rec.earnedBy) == "table" then
            for _, info in pairs(rec.earnedBy) do
                if type(info) == "table" and info.species == targetSpecies then
                    return 1
                end
            end
        end
    end
    return 0
end

---@param pet? AzerotchiPet
---@return integer
local function evalPlayerMaxLevel(pet)
    local recorded = (pet and pet.stats and pet.stats.maxLevel) or 0
    local live = 0
    if type(UnitLevel) == "function" then
        local ok, lvl = pcall(UnitLevel, "player")
        if ok and type(lvl) == "number" then
            if not (type(issecretvalue) == "function" and issecretvalue(lvl)) then
                live = lvl
            end
        end
    end
    return math.max(recorded, live)
end

-- Scalable, declarative Milestone & Wearable Cosmetic registry (#310, #429).
-- Adding a future milestone only requires appending an entry here and adding a cell in Textures/cosmetics_storybook.tga.
---@type AzerotchiMilestoneDef[]
Milestones.CATALOG = {
    {
        id = "merrymaker",
        name = "Merrymaker",
        category = "Seasonal",
        rarity = "uncommon",
        desc = "Log in during Feast of Winter Veil (Dec 15 - Jan 2).",
        target = 1,
        holidayId = "winter_veil",
        cosmetic = {
            id = "winter_hat",
            name = "Winter Veil Santa Hat",
            slot = "casual",
            cell = 0,
            overlayX = 0,
            overlayY = 20,
            overlaySize = 32,
        },
    },
    {
        id = "brewfest_reveler",
        name = "Brewfest Reveler",
        category = "Seasonal",
        rarity = "uncommon",
        desc = "Log in during Brewfest (Sep 20 - Oct 6).",
        target = 1,
        holidayId = "brewfest",
        cosmetic = {
            id = "brewfest_alpine_hat",
            name = "Festive Brewfest Hat",
            slot = "casual",
            cell = 22,
            overlayX = 0,
            overlayY = 20,
            overlaySize = 32,
        },
    },
    {
        id = "hallowed_companion",
        name = "Hallowed Companion",
        category = "Seasonal",
        rarity = "uncommon",
        desc = "Log in during Hallow's End (Oct 18 - Nov 1).",
        target = 1,
        holidayId = "hallows_end",
        cosmetic = {
            id = "pumpkin_hat",
            name = "Hallowed Pumpkin Hat",
            slot = "casual",
            cell = 21,
            overlayX = 0,
            overlayY = 20,
            overlaySize = 32,
        },
    },
    {
        id = "lunar_elder",
        name = "Lunar Elder",
        category = "Seasonal",
        rarity = "uncommon",
        desc = "Log in during Lunar Festival (Jan 20 - Feb 18).",
        target = 1,
        holidayId = "lunar_festival",
        cosmetic = {
            id = "lunar_jade_medallion",
            name = "Lunar Jade Medallion",
            socket = "neck",
            slot = "casual",
            cell = 23,
            overlayX = 0,
            overlayY = -4,
            overlaySize = 32,
        },
    },
    {
        id = "all_grown_up",
        name = "All Grown Up",
        category = "Growth",
        rarity = "rare",
        desc = "Raise a companion to Adult (30,000 XP).",
        target = 1,
        rewardSpeciesId = "whelpling",
        cosmetic = {
            id = "laurel_wreath",
            name = "Golden Laurel Wreath",
            slot = "any",
            cell = 1,
            overlayX = 0,
            overlayY = 22,
            overlaySize = 32,
        },
        evaluator = function(pet)
            return (pet and pet.stage == "adult") and 1 or 0
        end,
    },
    {
        id = "ding_60",
        name = "Ding! 60",
        category = "Leveling",
        rarity = "epic",
        desc = "Reach Level 60 with an active companion.",
        target = 60,
        cosmetic = {
            id = "champion_halo",
            name = "Champion's Halo",
            slot = "any",
            cell = 2,
            overlayX = 0,
            overlayY = 26,
            overlaySize = 32,
        },
        evaluator = evalPlayerMaxLevel,
    },
    {
        id = MID.WORLD_EXPLORER,
        name = "World Explorer",
        category = "Exploration",
        rarity = "rare",
        desc = "Discover 9 travel backdrops.",
        target = 9,
        rewardSpeciesId = "skyborne_bear",
        cosmetic = {
            id = "explorer_goggles",
            name = "Explorer's Aviator Goggles",
            socket = "eyes",
            cell = 3,
            overlayX = 0,
            overlayY = 18,
            overlaySize = 32,
        },
        evaluator = function()
            if ns.Store and ns.Store.GetDiscoveredBackdropCount then
                local count = ns.Store.GetDiscoveredBackdropCount()
                return count
            end
            return 0
        end,
    },
    {
        id = "loremaster_helper",
        name = "Loremaster's Helper",
        category = "Questing",
        rarity = "epic",
        desc = "Turn in 500 quests.",
        target = 500,
        statKey = "quests",
        cosmetic = {
            id = "adventurer_cap",
            name = "Plumed Adventurer's Cap",
            cell = 4,
            overlayX = 0,
            overlayY = 22,
            overlaySize = 34,
        },
    },
    {
        id = "dungeon_delver",
        name = "Dungeon Delver",
        category = "Dungeons",
        rarity = "rare",
        desc = "Clear 25 dungeons.",
        target = 25,
        statKey = "dungeons",
        cosmetic = {
            id = "dungeon_crown",
            name = "Mini Conqueror's Crown",
            slot = "any",
            cell = 5,
            overlayX = 0,
            overlayY = 20,
            overlaySize = 32,
        },
    },
    {
        id = "salty_sidekick",
        name = "Salty Sidekick",
        category = "Fishing",
        rarity = "rare",
        desc = "Catch 300 fish.",
        target = 300,
        statKey = "fish",
        rewardSpeciesId = "murloc",
        cosmetic = {
            id = "angler_hat",
            name = "Nat Pagle Angler Hat",
            cell = 6,
            overlayX = 0,
            overlayY = 21,
            overlaySize = 36,
        },
    },
    {
        id = "master_artisan",
        name = "Master Artisan",
        category = "Professions",
        rarity = "rare",
        desc = "Complete 250 crafting sessions.",
        target = 250,
        statKey = "crafts",
        cosmetic = {
            id = "artisan_loupe",
            name = "Artisan's Magnifying Loupe",
            socket = "eyes",
            cell = 7,
            overlayX = 0,
            overlayY = 14,
            sideOverlayX = 3,
            sideOverlayY = 14,
            overlaySize = 32,
        },
    },
    {
        id = "you_no_take_candle",
        name = "You No Take Candle!",
        category = "Gathering",
        rarity = "epic",
        desc = "Gather 350 Mining, Herbalism, or Skinning nodes.",
        target = 350,
        statKey = "gathers",
        cosmetic = {
            id = "kobold_candle",
            name = "Kobold Candle Helm",
            slot = "any",
            cell = 8,
            overlayX = 0,
            overlayY = 25,
            overlaySize = 34,
        },
    },
    {
        id = "hearth_and_home",
        name = "Hearth & Home",
        category = "Cozy",
        rarity = "uncommon",
        desc = "Share 150 meals or drinks, or 50 Basic Campfire rests.",
        target = 150,
        cosmetic = {
            id = "tavern_scarf",
            name = "Cozy Tavern Scarf",
            socket = "neck",
            slot = "casual",
            cell = 9,
            overlayX = 0,
            overlayY = -4,
            overlaySize = 34,
        },
        evaluator = function(pet)
            local stats = pet and pet.stats or nil
            local meals = (stats and stats.meals) or 0
            local campfires = (stats and stats.campfires) or 0
            return math.max(meals, campfires * 3)
        end,
    },
    {
        id = "combat_vanguard",
        name = "Vanguard's Mettle",
        category = "Combat",
        rarity = "uncommon",
        desc = "Finish 25 combats as a Tank or with a shield equipped.",
        target = 25,
        statKey = "combat_tank",
        cosmetic = {
            id = "gear_tank",
            name = "Tank Winged Helm",
            slot = "combat",
            overlayId = "gear_tank",
            combatReaction = "combat_tank",
            overlayX = 0,
            overlayY = 20,
            overlaySize = 36,
        },
    },
    {
        id = "combat_mender",
        name = "Mender's Grace",
        category = "Combat",
        rarity = "uncommon",
        desc = "Finish 25 combats in a Healer role.",
        target = 25,
        statKey = "combat_healer",
        cosmetic = {
            id = "gear_healer",
            name = "Healer Radiant Halo",
            slot = "combat",
            overlayId = "gear_healer",
            combatReaction = "combat_healer",
            overlayX = 0,
            overlayY = 24,
            overlaySize = 34,
        },
    },
    {
        id = "combat_scholar",
        name = "Arcane Scholar",
        category = "Combat",
        rarity = "uncommon",
        desc = "Finish 25 combats as a Spellcaster.",
        target = 25,
        statKey = "combat_caster",
        cosmetic = {
            id = "gear_caster",
            name = "Arcane Wizard Hat",
            slot = "combat",
            overlayId = "gear_caster",
            combatReaction = "combat_caster",
            overlayX = 0,
            overlayY = 22,
            overlaySize = 36,
        },
    },
    {
        id = "combat_sharpshooter",
        name = "Sharpshooter's Mark",
        category = "Combat",
        rarity = "uncommon",
        desc = "Finish 25 combats as a Hunter or ranged fighter.",
        target = 25,
        statKey = "combat_hunter",
        cosmetic = {
            id = "gear_hunter",
            name = "Feathered Ranger Cap",
            slot = "combat",
            overlayId = "gear_hunter",
            combatReaction = "combat_hunter",
            overlayX = 0,
            overlayY = 21,
            overlaySize = 34,
        },
    },
    {
        id = "combat_twin_blades",
        name = "Twin Blades",
        category = "Combat",
        rarity = "uncommon",
        desc = "Finish 25 combats while dual-wielding.",
        target = 25,
        statKey = "combat_dualwield",
        cosmetic = {
            id = "gear_dualwield",
            name = "Crimson Rogue Bandana",
            slot = "combat",
            overlayId = "gear_dualwield",
            combatReaction = "combat_dualwield",
            overlayX = 0,
            overlayY = 18,
            overlaySize = 36,
        },
    },
    {
        id = "combat_heavy_hitter",
        name = "Heavy Hitter",
        category = "Combat",
        rarity = "uncommon",
        desc = "Finish 25 combats wielding a two-handed weapon.",
        target = 25,
        statKey = "combat_twohand",
        cosmetic = {
            id = "gear_twohand",
            name = "Berserker Horned Helm",
            slot = "combat",
            overlayId = "gear_twohand",
            combatReaction = "combat_twohand",
            overlayX = 0,
            overlayY = 20,
            overlaySize = 36,
        },
    },
    -- ===== POST-ADULT ELDER / PRESTIGE XP MILESTONES (#326) =====
    {
        id = "seasoned_companion",
        name = "Seasoned Companion",
        category = "Prestige",
        rarity = "epic",
        desc = "Earn 50,000 lifetime companion XP.",
        target = 50000,
        cosmetic = {
            id = "elder_starlight",
            name = "Elder Starlight Halo",
            slot = "any",
            cell = 10,
            overlayX = 0,
            overlayY = 21,
            overlaySize = 36,
        },
        evaluator = function(pet)
            return math.floor((pet and pet.growthXP) or 0)
        end,
    },
    {
        id = "living_legend",
        name = "Living Legend",
        category = "Prestige",
        rarity = "legendary",
        desc = "Earn 150,000 lifetime companion XP.",
        target = 150000,
        cosmetic = {
            id = "legend_solar_crown",
            name = "Living Legend's Solar Diadem",
            slot = "any",
            cell = 11,
            overlayX = 0,
            overlayY = 20,
            overlaySize = 36,
        },
        evaluator = function(pet)
            return math.floor((pet and pet.growthXP) or 0)
        end,
    },
    -- ===== UNLOCKABLE SHELL FINISHES (#321) =====
    {
        id = "finish_stormwind",
        name = "Stormwind Silver",
        category = "Shell",
        rarity = "rare",
        desc = "Complete 100 quests.",
        target = 100,
        statKey = "quests",
        cosmetic = {
            id = "shell_stormwind",
            name = "Stormwind Silver",
            slot = "shell",
            shellFinishId = "stormwind",
        },
    },
    {
        id = "finish_orgrimmar",
        name = "Orgrimmar Iron",
        category = "Shell",
        rarity = "rare",
        desc = "Clear 25 dungeons.",
        target = 25,
        statKey = "dungeons",
        cosmetic = {
            id = "shell_orgrimmar",
            name = "Orgrimmar Iron",
            slot = "shell",
            shellFinishId = "orgrimmar",
        },
    },
    {
        id = "finish_dalaran",
        name = "Dalaran Arcane",
        category = "Shell",
        rarity = "rare",
        desc = "Complete 100 crafting sessions.",
        target = 100,
        statKey = "crafts",
        cosmetic = {
            id = "shell_dalaran",
            name = "Dalaran Arcane",
            slot = "shell",
            shellFinishId = "dalaran",
        },
    },
    {
        id = "finish_emerald",
        name = "Emerald Grove",
        category = "Shell",
        rarity = "rare",
        desc = "Discover all 7 outdoor biomes.",
        target = 7,
        evaluator = function()
            if not (ns.Store and ns.Store.IsBackdropDiscovered) then
                return 0
            end
            local required = { "forest", "snow", "desert", "jungle", "spooky", "volcanic", "coastal" }
            local count = 0
            for i = 1, #required do
                if ns.Store.IsBackdropDiscovered(required[i]) then
                    count = count + 1
                end
            end
            return count
        end,
        cosmetic = {
            id = "shell_emerald",
            name = "Emerald Grove",
            slot = "shell",
            shellFinishId = "emerald",
        },
    },
    -- ===== ACHIEVEMENT-ONLY MILESTONES (POOR TO LEGENDARY, #337) =====
    -- Poor (Playful / "Oops" Moments — hidden until discovered!)
    {
        id = "personal_space",
        name = "Personal Space!",
        category = "Mischief",
        rarity = "poor",
        hidden = true,
        desc = "Poke or boop your companion until they get annoyed.",
        target = 1,
        statKey = "annoyed",
        iconOverlay = "grumpy",
    },
    {
        id = "gravity_check",
        name = "Going Down?",
        category = "Mischief",
        rarity = "poor",
        hidden = true,
        desc = "Experience a sustained unprotected fall with your companion watching.",
        target = 1,
        statKey = "falls",
        iconOverlay = "scared",
    },
    {
        id = "spirit_healer",
        name = "Spirit Healer Regular",
        category = "Mischief",
        rarity = "poor",
        hidden = true,
        desc = "Fall in battle 10 times with your companion by your side.",
        target = 10,
        statKey = "deaths",
        iconOverlay = "scared",
    },
    {
        id = "are_we_there_yet",
        name = "Are We There Yet?",
        category = "Travel",
        rarity = "poor",
        desc = "Take 10 flight paths, boats, or zeppelin rides together.",
        target = 10,
        statKey = "transports",
        iconOverlay = "wind",
    },
    {
        id = "second_breakfast",
        name = "Second Breakfast",
        category = "Mischief",
        rarity = "poor",
        hidden = true,
        desc = "Try to feed your companion 10 times when they're already stuffed.",
        target = 10,
        statKey = "stuffed",
        iconOverlay = "snack",
    },
    -- Common (First-Time Onboarding Milestones)
    {
        id = "first_bite",
        name = "First Bite",
        category = "Care",
        rarity = "common",
        desc = "Feed your companion their very first Snack.",
        target = 1,
        statKey = "snacks",
        iconOverlay = "snack",
    },
    {
        id = "first_boop",
        name = "Boop!",
        category = "Care",
        rarity = "common",
        desc = "Pet or boop your companion for the first time.",
        target = 1,
        statKey = "boops",
        iconOverlay = "heart",
    },
    {
        id = "first_hatch",
        name = "Crack Goes the Shell",
        category = "Growth",
        rarity = "common",
        desc = "Hatch your first egg.",
        target = 1,
        iconOverlay = "badge_egg",
        rewardToyId = "yarn_ball",
        evaluator = function(pet)
            return (pet and pet.stage ~= "egg") and 1 or 0
        end,
    },
    {
        id = "free_range",
        name = "Free-Range Friend",
        category = "Roaming",
        rarity = "common",
        desc = "Let your companion out to roam.",
        target = 1,
        statKey = "roams",
        iconOverlay = "lock_open",
    },
    {
        id = "hearthbound",
        name = "Hearthbound",
        category = "Travel",
        rarity = "common",
        desc = "Cast Hearthstone home.",
        target = 1,
        statKey = "hearths",
        iconOverlay = "hearth",
    },
    {
        id = "dance_partner",
        name = "Dance Partner",
        category = "Social",
        rarity = "common",
        desc = "/dance with your companion 5 times.",
        target = 5,
        statKey = "dances",
        iconOverlay = "music",
    },
    -- Uncommon (Cozy & World-Immersion Habits)
    {
        id = "weather_watcher",
        name = "Rain or Shine",
        category = "Exploration",
        rarity = "uncommon",
        desc = "Experience rain, snow, and sandstorm weather outdoors.",
        target = 3,
        iconOverlay = "bubbles",
        evaluator = function(pet)
            local stats = pet and pet.stats or nil
            if not stats then return 0 end
            local c = 0
            if (stats.weather_rain or 0) > 0 then c = c + 1 end
            if (stats.weather_snow or 0) > 0 then c = c + 1 end
            if (stats.weather_sandstorm or 0) > 0 then c = c + 1 end
            return c
        end,
    },
    {
        id = "night_owl",
        name = "Night Owl",
        category = "Questing",
        rarity = "uncommon",
        desc = "Complete 10 quests at night.",
        target = 10,
        statKey = "nightQuests",
        iconOverlay = "star",
    },
    {
        id = "toasty_hatch",
        name = "Fired Up!",
        category = "Cozy",
        rarity = "uncommon",
        desc = "Hatch an egg while Toasty Egg is active.",
        target = 1,
        statKey = "toastyHatch",
        iconOverlay = "campfire",
    },
    {
        id = "tavern_regular",
        name = "Tavern Regular",
        category = "Cozy",
        rarity = "uncommon",
        desc = "Share 25 meals or drinks.",
        target = 25,
        statKey = "meals",
        iconOverlay = "drink",
    },
    {
        id = "jack_of_all_trades",
        name = "Jack of All Trades",
        category = "Combat",
        rarity = "uncommon",
        desc = "Finish combat in 3 different roles or weapon loadouts.",
        target = 3,
        iconOverlay = "helm",
        evaluator = function(pet)
            local stats = pet and pet.stats or nil
            if not stats then return 0 end
            local keys = { "combat_tank", "combat_healer", "combat_caster", "combat_hunter", "combat_dualwield", "combat_twohand" }
            local c = 0
            for i = 1, #keys do
                if (stats[keys[i]] or 0) > 0 then
                    c = c + 1
                end
            end
            return c
        end,
    },
    {
        id = MID.SPARRING_PARTNER,
        name = "Sparring Partner",
        category = "Combat",
        rarity = "uncommon",
        desc = "Finish 30 combat encounters alongside your companion.",
        statKey = STAT.COMBATS,
        target = 30,
        rewardToyId = "target_dummy",
    },
    -- Rare (1-60 & Account Milestones)
    {
        id = "boss_slayer",
        name = "Boss Slayer",
        category = "Dungeons",
        rarity = "rare",
        desc = "Defeat 50 dungeon or raid bosses.",
        target = 50,
        statKey = "bosses",
        iconOverlay = "helm",
    },
    {
        id = "menagerie_keeper",
        name = "Menagerie Keeper",
        category = "Menagerie",
        rarity = "rare",
        desc = "Raise 3 different species to Adult across your account.",
        target = 3,
        iconOverlay = "star",
        evaluator = function()
            return countAccountAdultSpecies(false)
        end,
    },
    {
        id = "master_of_arms",
        name = "Master of Arms",
        category = "Combat",
        rarity = "rare",
        desc = "Unlock all 6 combat gear milestones.",
        target = 6,
        iconOverlay = "gear_tank",
        evaluator = function()
            if not (ns.Store and ns.Store.IsMilestoneUnlocked) then return 0 end
            local ids = { MID.COMBAT_VANGUARD, MID.COMBAT_MENDER, MID.COMBAT_SCHOLAR, MID.COMBAT_SHARPSHOOTER, MID.COMBAT_TWIN_BLADES, MID.COMBAT_HEAVY_HITTER }
            local count = 0
            for i = 1, #ids do
                if ns.Store.IsMilestoneUnlocked(ids[i]) then
                    count = count + 1
                end
            end
            return count
        end,
    },
    -- Epic (Classic WoW Grinds)
    {
        id = "dungeon_master",
        name = "You Shall Not Pass!",
        category = "Dungeons",
        rarity = "epic",
        desc = "Clear 100 dungeons.",
        target = 100,
        statKey = "dungeons",
        iconOverlay = "confetti",
    },
    {
        id = "grand_angler",
        name = "There's Always a Bigger Fish",
        category = "Fishing",
        rarity = "epic",
        desc = "Catch 1,000 fish.",
        target = 1000,
        statKey = "fish",
        iconOverlay = "fish",
    },
    {
        id = "azeroths_finest",
        name = "Azeroth's Finest",
        category = "Leveling",
        rarity = "epic",
        desc = "Reach Level 60 on 2 different characters.",
        target = 2,
        iconOverlay = "star",
        evaluator = function()
            if not (ns.Store and ns.Store.GetMilestoneRecord) then return 0 end
            local rec = ns.Store.GetMilestoneRecord(MID.DING_60)
            if not rec or type(rec.earnedBy) ~= "table" then return 0 end
            local chars = {}
            local count = 0
            for _, info in pairs(rec.earnedBy) do
                local ck = type(info) == "table" and info.charKey or nil
                if type(ck) == "string" and ck ~= "" and not chars[ck] then
                    chars[ck] = true
                    count = count + 1
                end
            end
            return count
        end,
    },
    -- ===== BOSS-DEFEAT COMPANION SPECIES MILESTONES (#339) =====
    {
        id = MID.BOSS_HOGGER,
        name = "Scourge of Elwynn",
        category = MCAT.BOSSES,
        rarity = "rare",
        desc = "Defeat Hogger in Elwynn Forest.",
        target = 1,
        statKey = STAT.BOSS_HOGGER,
        rewardSpeciesId = "gnoll",
    },
    {
        id = MID.BOSS_COREHOUND,
        name = "Tamer of the Core",
        category = MCAT.BOSSES,
        rarity = "epic",
        desc = "Defeat Magmadar in Molten Core or The Beast in UBRS.",
        target = 1,
        statKey = STAT.BOSS_COREHOUND,
        rewardSpeciesId = "corehound",
    },
    {
        id = MID.BOSS_ONYXIA,
        name = "More Dots!",
        category = MCAT.BOSSES,
        rarity = "epic",
        desc = "Defeat Onyxia in Onyxia's Lair.",
        target = 1,
        statKey = STAT.BOSS_ONYXIA,
        rewardSpeciesId = "onyxian",
    },
    {
        id = MID.BOSS_RAGNAROS,
        name = "By Fire Be Purged!",
        category = MCAT.BOSSES,
        rarity = "legendary",
        desc = "Defeat Ragnaros in Molten Core.",
        target = 1,
        statKey = STAT.BOSS_RAGNAROS,
        rewardSpeciesId = "firelord",
    },
    -- Additional Secret / Hidden Milestones (#340) — placed before meta-count milestones like The Insane
    {
        id = "serial_booper",
        name = "Serial Booper",
        category = "Care",
        rarity = "common",
        hidden = true,
        desc = "Pet or boop your companion 50 times.",
        target = 50,
        statKey = "boops",
        iconOverlay = "heart",
    },
    {
        id = "midnight_snack",
        name = "Midnight Snack",
        category = "Cozy",
        rarity = "uncommon",
        hidden = true,
        desc = "Share a meal or drink at night.",
        target = 1,
        statKey = "nightMeals",
        iconOverlay = "food_bowl",
    },
    {
        id = "frequent_flyer",
        name = "Frequent Flyer",
        category = "Travel",
        rarity = "uncommon",
        hidden = true,
        desc = "Glide or Slow Fall 5 times.",
        target = 5,
        statKey = "glides",
        iconOverlay = "wind",
    },
    {
        id = MID.FIRELORD_ASCENDANT,
        name = "Lord of the Flame",
        category = "Growth",
        rarity = "legendary",
        desc = "Raise a Lil' Firelord to Adult.",
        target = 1,
        cosmetic = {
            id = "firelord_helm",
            name = "Crown of the Firelord",
            slot = "any",
            cell = 14,
            sideCell = 60,
            backCell = 61,
            overlayX = 0,
            overlayY = 22,
            overlaySize = 32,
        },
        evaluator = function()
            return hasAccountAdultSpecies("firelord")
        end,
    },
    -- Legendary (Aspirational Account Prestige)
    {
        id = "the_insane",
        name = "The Insane (Companion Edition)",
        category = "Prestige",
        rarity = "legendary",
        desc = "Earn 30 milestones across your account.",
        target = 30,
        iconOverlay = "confetti",
        evaluator = function()
            if not (ns.Store and ns.Store.GetUnlockedMilestoneCount) then return 0 end
            local unlocked = ns.Store.GetUnlockedMilestoneCount()
            return unlocked or 0
        end,
    },
    {
        id = "full_menagerie",
        name = "Gotta Hatch 'Em All",
        category = "Menagerie",
        rarity = "legendary",
        desc = "Raise all 9 starter species to Adult across your account.",
        target = 9,
        iconOverlay = "badge_egg",
        evaluator = function()
            return countAccountAdultSpecies(true)
        end,
    },

    -- ===== 1-60 Leveling & Tiered Progression Ladders (#429) =====
    {
        id = "ding_10",
        name = "First Footsteps",
        category = "Leveling",
        rarity = "common",
        desc = "Reach Level 10 with an active companion.",
        target = 10,
        iconOverlay = "star",
        evaluator = evalPlayerMaxLevel,
    },
    {
        id = "ding_20",
        name = "Seasoned Traveler",
        category = "Leveling",
        rarity = "common",
        desc = "Reach Level 20 with an active companion.",
        target = 20,
        iconOverlay = "star",
        evaluator = evalPlayerMaxLevel,
    },
    {
        id = "ding_30",
        name = "Tested in the Wilds",
        category = "Leveling",
        rarity = "uncommon",
        desc = "Reach Level 30 with an active companion.",
        target = 30,
        iconOverlay = "star",
        evaluator = evalPlayerMaxLevel,
    },
    {
        id = "ding_40",
        name = "Saddle Up!",
        category = "Leveling",
        rarity = "uncommon",
        desc = "Reach Level 40 with an active companion.",
        target = 40,
        iconOverlay = "star",
        evaluator = evalPlayerMaxLevel,
    },
    {
        id = "ding_50",
        name = "Hero of the Realm",
        category = "Leveling",
        rarity = "rare",
        desc = "Reach Level 50 with an active companion.",
        target = 50,
        iconOverlay = "star",
        evaluator = evalPlayerMaxLevel,
    },
    {
        id = "quest_novice",
        name = "Errand Runner",
        category = "Questing",
        rarity = "common",
        desc = "Complete 10 quests alongside your companion.",
        statKey = STAT.QUESTS,
        target = 10,
        iconOverlay = "quest",
    },
    {
        id = "quest_journeyman",
        name = "Road Scholar",
        category = "Questing",
        rarity = "uncommon",
        desc = "Complete 50 quests alongside your companion.",
        statKey = STAT.QUESTS,
        target = 50,
        iconOverlay = "quest",
    },
    {
        id = "quest_master",
        name = "Chronicle Keeper",
        category = "Questing",
        rarity = "legendary",
        desc = "Complete 500 quests alongside your companion.",
        statKey = STAT.QUESTS,
        target = 500,
        iconOverlay = "quest",
    },
    {
        id = "dungeon_first",
        name = "First Delve",
        category = "Dungeons",
        rarity = "common",
        desc = "Clear your first dungeon with your companion.",
        statKey = STAT.DUNGEONS,
        target = 1,
        iconOverlay = "helm",
    },
    {
        id = "dungeon_veteran",
        name = "Instance Veteran",
        category = "Dungeons",
        rarity = "rare",
        desc = "Clear 10 dungeons with your companion.",
        statKey = STAT.DUNGEONS,
        target = 10,
        iconOverlay = "helm",
    },
    {
        id = "fish_novice",
        name = "Bobber Watcher",
        category = "Fishing",
        rarity = "common",
        desc = "Catch 10 fish while your companion watches.",
        statKey = STAT.FISH,
        target = 10,
        iconOverlay = "fish",
    },
    {
        id = "fish_journeyman",
        name = "River Angler",
        category = "Fishing",
        rarity = "uncommon",
        desc = "Catch 50 fish while your companion watches.",
        statKey = STAT.FISH,
        target = 50,
        iconOverlay = "fish",
    },
    {
        id = "craft_novice",
        name = "Apprentice Hands",
        category = "Professions",
        rarity = "common",
        desc = "Craft 10 items while your companion helps.",
        statKey = STAT.CRAFTS,
        target = 10,
        iconOverlay = "craft_smith",
    },
    {
        id = "craft_expert",
        name = "Make It So",
        category = "Professions",
        rarity = "uncommon",
        desc = "Craft 25 items alongside your companion.",
        statKey = STAT.CRAFTS,
        target = 25,
        iconOverlay = "craft_engineer",
        rewardToyId = "steam_tonk",
    },
    {
        id = "gather_novice",
        name = "Forager's Friend",
        category = "Gathering",
        rarity = "common",
        desc = "Gather 25 herbs, mineral veins, or pelts.",
        statKey = STAT.GATHERS,
        target = 25,
        iconOverlay = "gather_herb",
    },
    {
        id = "gather_expert",
        name = "Vein & Petal",
        category = "Gathering",
        rarity = "rare",
        desc = "Gather 250 herbs, mineral veins, or pelts.",
        statKey = STAT.GATHERS,
        target = 250,
        iconOverlay = "gather_mining",
    },
    {
        id = "first_nap",
        name = "Catnap",
        category = "Care",
        rarity = "common",
        desc = "Tuck your companion in for their first Nap.",
        statKey = STAT.NAPS,
        target = 1,
        iconOverlay = "zzz",
    },
    {
        id = "nap_champion",
        name = "Well-Rested",
        category = "Care",
        rarity = "uncommon",
        desc = "Tuck your companion in for 25 Naps.",
        statKey = STAT.NAPS,
        target = 25,
        iconOverlay = "zzz",
    },
    {
        id = "snack_provider",
        name = "Trail Rations",
        category = "Care",
        rarity = "common",
        desc = "Feed your companion 25 Snacks.",
        statKey = STAT.SNACKS,
        target = 25,
        iconOverlay = "snack",
    },
    {
        id = "snack_feast",
        name = "Banquet Host",
        category = "Care",
        rarity = "rare",
        desc = "Feed your companion 250 Snacks.",
        statKey = STAT.SNACKS,
        target = 250,
        iconOverlay = "snack",
    },
    {
        id = "boop_buddy",
        name = "Headpats Galore",
        category = "Care",
        rarity = "uncommon",
        desc = "Pet your companion 50 times.",
        statKey = STAT.BOOPS,
        target = 50,
        iconOverlay = "heart",
        rewardToyId = "murloc_plush",
    },
    {
        id = "boop_legend",
        name = "Devoted Friend",
        category = "Care",
        rarity = "epic",
        desc = "Pet your companion 500 times.",
        statKey = STAT.BOOPS,
        target = 500,
        iconOverlay = "heart",
    },

    -- ===== Iconic Classic & WoW: Forever Dungeon & Raid Bosses (#429) =====
    {
        id = "boss_vancleef",
        name = "Lapdogs, All of You!",
        category = MCAT.BOSSES,
        rarity = "uncommon",
        desc = "Defeat Edwin VanCleef in the Deadmines.",
        statKey = STAT.BOSS_VANCLEEF,
        target = 1,
        iconOverlay = "helm",
    },
    {
        id = "boss_whitemane",
        name = "Arise, My Champion!",
        category = MCAT.BOSSES,
        rarity = "rare",
        desc = "Defeat High Inquisitor Whitemane in Scarlet Monastery.",
        statKey = STAT.BOSS_WHITEMANE,
        target = 1,
        iconOverlay = "helm",
    },
    {
        id = "boss_thermaplugg",
        name = "Explosions! More Explosions!",
        category = MCAT.BOSSES,
        rarity = "rare",
        desc = "Defeat Mekgineer Thermaplugg in Gnomeregan.",
        statKey = STAT.BOSS_THERMAPLUGG,
        target = 1,
        iconOverlay = "craft_engineer",
    },
    {
        id = "boss_thaurissan",
        name = "Court of the Emperor",
        category = MCAT.BOSSES,
        rarity = "rare",
        desc = "Defeat Emperor Dagran Thaurissan in Blackrock Depths.",
        statKey = STAT.BOSS_THAURISSAN,
        target = 1,
        iconOverlay = "helm",
    },
    {
        id = "boss_rivendare",
        name = "Scourge of Stratholme",
        category = MCAT.BOSSES,
        rarity = "rare",
        desc = "Defeat Baron Rivendare in Stratholme.",
        statKey = STAT.BOSS_RIVENDARE,
        target = 1,
        iconOverlay = "helm",
    },
    {
        id = "boss_hakkar",
        name = "Soulflayer's Bane",
        category = MCAT.BOSSES,
        rarity = "epic",
        desc = "Defeat Hakkar the Soulflayer in Zul'Gurub.",
        statKey = STAT.BOSS_HAKKAR,
        target = 1,
        iconOverlay = "helm",
    },
    {
        id = "boss_nefarian",
        name = "Blackwing's Fall",
        category = MCAT.BOSSES,
        rarity = "epic",
        desc = "Defeat Nefarian in Blackwing Lair.",
        statKey = STAT.BOSS_NEFARIAN,
        target = 1,
        iconOverlay = "helm",
    },
    {
        id = "boss_cthun",
        name = "Eye of the Old God",
        category = MCAT.BOSSES,
        rarity = "legendary",
        desc = "Defeat C'Thun in the Temple of Ahn'Qiraj.",
        statKey = STAT.BOSS_CTHUN,
        target = 1,
        iconOverlay = "helm",
    },
    {
        id = "boss_kelthuzad",
        name = "Bane of Naxxramas",
        category = MCAT.BOSSES,
        rarity = "legendary",
        desc = "Defeat Kel'Thuzad in Naxxramas.",
        statKey = STAT.BOSS_KELTHUZAD,
        target = 1,
        iconOverlay = "helm",
    },

    -- ===== Cozy World Habits & Social (#429) =====
    {
        id = "campfire_storyteller",
        name = "Campfire Storyteller",
        category = "Cozy",
        rarity = "rare",
        desc = "Rest beside 25 campfires with your companion.",
        statKey = STAT.CAMPFIRES,
        target = 25,
        iconOverlay = "campfire",
    },
    {
        id = "hearthstone_regular",
        name = "No Place Like Home",
        category = "Travel",
        rarity = "uncommon",
        desc = "Cast your Hearthstone 15 times with a companion.",
        statKey = STAT.HEARTHS,
        target = 15,
        iconOverlay = "hearth",
    },
    {
        id = "sea_legs",
        name = "Sea Legs",
        category = "Travel",
        rarity = "uncommon",
        desc = "Ride 10 flight paths, boats, or zeppelins.",
        statKey = STAT.TRANSPORTS,
        target = 10,
        iconOverlay = "lifering",
        rewardToyId = "paper_zeppelin",
    },
    {
        id = "social_butterfly",
        name = "Life of the Tavern",
        category = "Social",
        rarity = "uncommon",
        desc = "Dance with your companion 15 times.",
        statKey = STAT.DANCES,
        target = 15,
        iconOverlay = "music",
        rewardToyId = "arcane_sparkler",
    },
    {
        id = "roam_explorer",
        name = "Desk Wanderer",
        category = "Roaming",
        rarity = "uncommon",
        desc = "Let your companion roam free across your UI 25 times.",
        statKey = STAT.ROAMS,
        target = 25,
        iconOverlay = "sparkle",
    },

    -- =========================================================================
    -- SPOILERS BELOW: Hidden 1-60 Surprises & Rare Easter Eggs (#429)
    -- Look away if you'd rather discover these organically in-game!
    -- =========================================================================
    {
        id = "bouncy_companion",
        name = "Hop Along",
        category = "Social",
        rarity = "common",
        hidden = true,
        desc = "Catch your companion mimicking your jumps.",
        statKey = STAT.JUMP_MIMICS,
        target = 1,
        iconOverlay = "sparkle",
    },
    {
        id = "bouncy_castle",
        name = "Spring in Their Step",
        category = "Social",
        rarity = "rare",
        hidden = true,
        desc = "Catch your companion mimicking your jumps 10 times.",
        statKey = STAT.JUMP_MIMICS,
        target = 10,
        iconOverlay = "sparkle",
    },
    {
        id = "sleepyhead",
        name = "Snooze Crew",
        category = "Cozy",
        rarity = "uncommon",
        hidden = true,
        desc = "Mirror /sleep with your companion 5 times.",
        statKey = STAT.SLEEPS,
        target = 5,
        iconOverlay = "zzz",
    },
    {
        id = "glider_pilot",
        name = "Feather Fall",
        category = "Travel",
        rarity = "rare",
        hidden = true,
        desc = "Safely glide or slow-fall 15 times with your companion.",
        statKey = STAT.GLIDES,
        target = 15,
        iconOverlay = "wind",
    },
    {
        id = "under_the_sea",
        name = "Deep Diver",
        category = "Exploration",
        rarity = "uncommon",
        hidden = true,
        desc = "Go swimming with your companion 10 times.",
        statKey = STAT.SWIMS,
        target = 10,
        iconOverlay = "bubbles",
    },
    {
        id = "mail_call",
        name = "Postmaster's Helper",
        category = "Cozy",
        rarity = "common",
        hidden = true,
        desc = "Check the mailbox 25 times with your companion.",
        statKey = STAT.MAILS,
        target = 25,
        iconOverlay = "mail",
    },
    {
        id = "window_shopper",
        name = "Auction & Apothecary",
        category = "Cozy",
        rarity = "common",
        hidden = true,
        desc = "Visit merchants 25 times with your companion.",
        statKey = STAT.SHOPS,
        target = 25,
        iconOverlay = "coin",
    },
    {
        id = "spirit_regular",
        name = "Not Today, Spirit Healer",
        category = "Mischief",
        rarity = "uncommon",
        hidden = true,
        desc = "Visit the Spirit World 10 times with your companion.",
        statKey = STAT.DEATHS,
        target = 10,
        iconOverlay = "scared",
    },
    {
        id = "afraid_of_heights",
        name = "Mind the Step",
        category = "Mischief",
        rarity = "poor",
        hidden = true,
        desc = "Scare your companion with 10 long falls.",
        statKey = STAT.FALLS,
        target = 10,
        iconOverlay = "scared",
    },
    {
        id = "over_9000",
        name = "It's Over 9,000!",
        category = "Prestige",
        rarity = "rare",
        hidden = true,
        desc = "Reach 9,001 total Growth XP on a companion.",
        target = 9001,
        iconOverlay = "sparkle",
        evaluator = function(pet)
            return (pet and pet.growthXP) or 0
        end,
    },
    -- =========================================================================
    -- SOCIAL & AMBIENT COMPANION VISITS (#436 / #309 — Optional, never blocks solo 1-60)
    -- =========================================================================
    {
        id = "first_playdate",
        name = "Surprise Visitor",
        category = "Social",
        rarity = "common",
        desc = "Share your first companion visit.",
        statKey = STAT.PLAYDATES,
        target = 1,
        iconOverlay = "wave",
    },
    {
        id = MID.PLAYDATE_BUDDY,
        name = "Playdate Pal",
        category = "Social",
        rarity = "rare",
        desc = "Share 5 companion visits.",
        statKey = STAT.PLAYDATES,
        target = 5,
        rewardSpeciesId = "pug",
    },
    {
        id = "party_animal",
        name = "Life of the Party",
        category = "Social",
        rarity = "epic",
        desc = "Share 25 companion visits.",
        statKey = STAT.PLAYDATES,
        target = 25,
        cosmetic = {
            id = "paper_partyhat",
            name = "Blue Paper Partyhat",
            slot = "casual",
            cell = 12,
            sideCell = 56,
            backCell = 58,
            overlayX = 0,
            overlayY = 22,
            overlaySize = 32,
        },
    },
    {
        id = "friendly_circle",
        name = "Friendly Circle",
        category = "Social",
        rarity = "uncommon",
        desc = "Share companion visits with 5 different Azerotchi owners.",
        target = 5,
        cosmetic = {
            id = "brewfest_hat",
            name = "Brewfest Tavern Hat",
            slot = "casual",
            cell = 13,
            sideCell = 57,
            backCell = 59,
            overlayX = 0,
            overlayY = 22,
            overlaySize = 32,
        },
        evaluator = function()
            return (ns.Store and ns.Store.GetUniquePlaymateCount) and ns.Store.GetUniquePlaymateCount() or 0
        end,
    },
    {
        id = "long_distance_boop",
        name = "Icon Chatter",
        category = "Social",
        rarity = "common",
        desc = "Share 5 icon-bubble chats with visiting companions.",
        target = 5,
        iconOverlay = "heart",
        evaluator = function(pet)
            local st = pet and pet.stats
            return st and ((st.socialChats or 0) + (st.socialBoopsSent or 0)) or 0
        end,
    },
    {
        id = "snack_courier",
        name = "Shared Treats",
        category = "Social",
        rarity = "uncommon",
        desc = "Share 5 snack visits with visiting companions.",
        target = 5,
        iconOverlay = "snack",
        evaluator = function(pet)
            local st = pet and pet.stats
            return st and ((st.socialSnacks or 0) + (st.socialTreatsSent or 0)) or 0
        end,
    },
    {
        id = "disco_fever",
        name = "Tavern Disco",
        category = "Social",
        rarity = "rare",
        desc = "Share 3 disco dance parties during companion visits.",
        statKey = STAT.SOCIAL_DANCES,
        target = 3,
        iconOverlay = "disco_ball",
    },
    {
        id = "shears_champion",
        name = "Rock, Parchment, Shears",
        category = "Social",
        rarity = "uncommon",
        desc = "Win 3 games of Rock, Paper, Scissors during companion visits.",
        statKey = STAT.SOCIAL_RPS_WINS,
        target = 3,
        iconOverlay = "rps_scissors",
    },
    {
        id = "campfire_circle",
        name = "Campfire Circle",
        category = "Social",
        rarity = "rare",
        hidden = true,
        desc = "Share 3 campfire visits with another Azerotchi owner.",
        statKey = STAT.SOCIAL_CAMPFIRES,
        target = 3,
        iconOverlay = "campfire",
    },
    {
        id = "odd_couple",
        name = "Odd Couple",
        category = "Social",
        rarity = "uncommon",
        hidden = true,
        desc = "Share a visit with a companion of a different species.",
        statKey = STAT.SOCIAL_CROSS_SPECIES,
        target = 1,
        iconOverlay = "sparkle",
    },
    {
        id = "hitchhiker",
        name = "Don't Panic",
        category = "Mischief",
        rarity = "uncommon",
        hidden = true,
        desc = "Survive 42 combat encounters alongside your companion.",
        statKey = STAT.COMBATS,
        target = 42,
        iconOverlay = "helm",
    },
    -- ===== TRAVEL SCENERY / BACKDROP EXPLORATION MILESTONES =====
    {
        id = "explore_inn",
        name = "Hearthside Visitor",
        category = "Exploration",
        rarity = "common",
        desc = "Rest inside an inn or tavern.",
        target = 1,
        rewardBackdropId = "inn",
        evaluator = function()
            return (ns.Store and ns.Store.IsBackdropDiscovered and ns.Store.IsBackdropDiscovered("inn")) and 1 or 0
        end,
    },
    {
        id = "explore_snow",
        name = "Winter's Reach",
        category = "Exploration",
        rarity = "common",
        desc = "Visit Dun Morogh or Winterspring.",
        target = 1,
        rewardBackdropId = "snow",
        evaluator = function()
            return (ns.Store and ns.Store.IsBackdropDiscovered and ns.Store.IsBackdropDiscovered("snow")) and 1 or 0
        end,
    },
    {
        id = "explore_desert",
        name = "Sun-Scorched Sands",
        category = "Exploration",
        rarity = "common",
        desc = "Explore The Barrens or Tanaris.",
        target = 1,
        rewardBackdropId = "desert",
        evaluator = function()
            return (ns.Store and ns.Store.IsBackdropDiscovered and ns.Store.IsBackdropDiscovered("desert")) and 1 or 0
        end,
    },
    {
        id = "explore_jungle",
        name = "Into the Canopy",
        category = "Exploration",
        rarity = "common",
        desc = "Venture into Stranglethorn Vale or Un'Goro Crater.",
        target = 1,
        rewardBackdropId = "jungle",
        evaluator = function()
            return (ns.Store and ns.Store.IsBackdropDiscovered and ns.Store.IsBackdropDiscovered("jungle")) and 1 or 0
        end,
    },
    {
        id = "explore_spooky",
        name = "Shadowed Woods",
        category = "Exploration",
        rarity = "common",
        desc = "Enter Duskwood, Tirisfal, or the Plaguelands.",
        target = 1,
        rewardBackdropId = "spooky",
        evaluator = function()
            return (ns.Store and ns.Store.IsBackdropDiscovered and ns.Store.IsBackdropDiscovered("spooky")) and 1 or 0
        end,
    },
    {
        id = "explore_volcanic",
        name = "Embers of Blackrock",
        category = "Exploration",
        rarity = "uncommon",
        desc = "Visit Searing Gorge or Burning Steppes.",
        target = 1,
        rewardBackdropId = "volcanic",
        evaluator = function()
            return (ns.Store and ns.Store.IsBackdropDiscovered and ns.Store.IsBackdropDiscovered("volcanic")) and 1 or 0
        end,
    },
    {
        id = "explore_coastal",
        name = "Salt & Surf",
        category = "Exploration",
        rarity = "common",
        desc = "Stroll Westfall, Darkshore, or Azshara.",
        target = 1,
        rewardBackdropId = "coastal",
        evaluator = function()
            return (ns.Store and ns.Store.IsBackdropDiscovered and ns.Store.IsBackdropDiscovered("coastal")) and 1 or 0
        end,
    },
    {
        id = "explore_zephras",
        name = "Above the Clouds",
        category = "Exploration",
        rarity = "uncommon",
        desc = "Visit Zephras Isle.",
        target = 1,
        rewardBackdropId = "zephras",
        evaluator = function()
            return (ns.Store and ns.Store.IsBackdropDiscovered and ns.Store.IsBackdropDiscovered("zephras")) and 1 or 0
        end,
    },
    {
        id = "explore_dungeon",
        name = "Into the Depths",
        category = "Exploration",
        rarity = "common",
        desc = "Enter any dungeon or raid.",
        target = 1,
        rewardBackdropId = "dungeon",
        evaluator = function()
            return (ns.Store and ns.Store.IsBackdropDiscovered and ns.Store.IsBackdropDiscovered("dungeon")) and 1 or 0
        end,
    },
}

---@type AzerotchiMilestoneDef[]
Milestones.COMBAT_OUTFITS = {}
---@type table<string, AzerotchiMilestoneDef>
local BY_ID = {}
---@type table<AzerotchiCosmeticId, AzerotchiMilestoneDef>
local BY_COSMETIC_ID = {}
---@type table<AzerotchiCosmeticId, AzerotchiCosmeticDef>
local COSMETIC_BY_ID = {}
---@type table<AzerotchiReactionId, AzerotchiCosmeticDef>
local COMBAT_BY_REACTION = {}
---@type table<AzerotchiToyId, AzerotchiMilestoneDef>
local BY_TOY_ID = {}
---@type table<AzerotchiBackdropId, AzerotchiMilestoneDef>
local BY_BACKDROP_ID = {}

for i = 1, #Milestones.CATALOG do
    local entry = Milestones.CATALOG[i]
    BY_ID[entry.id] = entry
    if entry.rewardToyId then
        BY_TOY_ID[entry.rewardToyId] = entry
    end
    if entry.rewardBackdropId then
        BY_BACKDROP_ID[entry.rewardBackdropId] = entry
    end
    if entry.cosmetic then
        entry.cosmetic.slot = entry.cosmetic.slot or "casual"
        BY_COSMETIC_ID[entry.cosmetic.id] = entry
        COSMETIC_BY_ID[entry.cosmetic.id] = entry.cosmetic
        if entry.cosmetic.combatReaction then
            COMBAT_BY_REACTION[entry.cosmetic.combatReaction] = entry.cosmetic
            Milestones.COMBAT_OUTFITS[#Milestones.COMBAT_OUTFITS + 1] = entry
        end
    end
end

---@param reactionId? AzerotchiReactionId
---@return AzerotchiCosmeticDef?
function Milestones.GetCombatByReaction(reactionId)
    if type(reactionId) ~= "string" then
        return nil
    end
    return COMBAT_BY_REACTION[reactionId]
end

---@param slot "casual"|"combat"|"shell"
---@return AzerotchiMilestoneDef[]
function Milestones.ListForSlot(slot)
    local out = {}
    if slot == SLOT.SHELL then
        for i = 1, #Milestones.CATALOG do
            local c = Milestones.CATALOG[i].cosmetic
            if c and c.slot == SLOT.SHELL then
                out[#out + 1] = Milestones.CATALOG[i]
            end
        end
    elseif slot == SLOT.COMBAT then
        for i = 1, #Milestones.CATALOG do
            local c = Milestones.CATALOG[i].cosmetic
            if c and (c.slot == SLOT.COMBAT or c.slot == SLOT.ANY) then
                out[#out + 1] = Milestones.CATALOG[i]
            end
        end
    else
        for i = 1, #Milestones.CATALOG do
            local c = Milestones.CATALOG[i].cosmetic
            if c and (c.slot == SLOT.CASUAL or c.slot == SLOT.ANY or c.slot == nil) then
                out[#out + 1] = Milestones.CATALOG[i]
            end
        end
    end
    return out
end

---Resolves the display icon texture and UVs for any milestone (cosmetic, shell finish, species, toy, or overlay icon).
---@param milestoneDef AzerotchiMilestoneDef
---@return string? texture
---@return number u1
---@return number u2
---@return number v1
---@return number v2
---@return AzerotchiFilterMode? filter
function Milestones.GetIconTexCoords(milestoneDef)
    if type(milestoneDef) ~= "table" or not ns.Assets then
        return nil, 0, 1, 0, 1, nil
    end
    if milestoneDef.cosmetic and ns.Assets.GetCosmeticTexCoords then
        return ns.Assets.GetCosmeticTexCoords(milestoneDef.cosmetic.id)
    end
    if milestoneDef.rewardSpeciesId and ns.Assets.GetEggTexCoords then
        return ns.Assets.GetEggTexCoords(milestoneDef.rewardSpeciesId, 4)
    end
    if milestoneDef.rewardToyId and ns.Assets.GetToyTexCoords then
        return ns.Assets.GetToyTexCoords(milestoneDef.rewardToyId)
    end
    if milestoneDef.rewardBackdropId and ns.Assets.GetBackdropTexCoords then
        return ns.Assets.GetBackdropTexCoords(milestoneDef.rewardBackdropId)
    end
    if ns.Assets.GetMilestoneIconTexCoords then
        local mTex, mu1, mu2, mv1, mv2 = ns.Assets.GetMilestoneIconTexCoords(milestoneDef.id)
        if mTex then
            return mTex, mu1, mu2, mv1, mv2, "LINEAR"
        end
    end
    if ns.Assets.GetOverlayTexCoords then
        return ns.Assets.GetOverlayTexCoords(milestoneDef.iconOverlay or "star")
    end
    return nil, 0, 1, 0, 1, nil
end

---@param milestoneId string
---@return AzerotchiMilestoneDef?
function Milestones.Get(milestoneId)
    return BY_ID[milestoneId]
end

---@param cosmeticId? AzerotchiCosmeticId
---@return AzerotchiCosmeticDef?
function Milestones.GetCosmeticDef(cosmeticId)
    if type(cosmeticId) ~= "string" then
        return nil
    end
    return COSMETIC_BY_ID[cosmeticId]
end

---@param cosmeticId? AzerotchiCosmeticId
---@return AzerotchiMilestoneDef?
function Milestones.GetByCosmetic(cosmeticId)
    if type(cosmeticId) ~= "string" then
        return nil
    end
    return BY_COSMETIC_ID[cosmeticId]
end

---@param toyId? AzerotchiToyId
---@return AzerotchiMilestoneDef?
function Milestones.GetByToy(toyId)
    if type(toyId) ~= "string" then
        return nil
    end
    return BY_TOY_ID[toyId]
end

---@param backdropId? AzerotchiBackdropId
---@return AzerotchiMilestoneDef?
function Milestones.GetByBackdrop(backdropId)
    if type(backdropId) ~= "string" then
        return nil
    end
    return BY_BACKDROP_ID[backdropId]
end

---Computes the active companion's current numeric progress toward a milestone.
---@param milestoneDef AzerotchiMilestoneDef
---@param pet? AzerotchiPet
---@return integer current
---@return integer target
function Milestones.GetProgress(milestoneDef, pet)
    local target = milestoneDef.target or 1
    if milestoneDef.holidayId then
        local active = ns.Assets and ns.Assets.GetActiveHoliday and ns.Assets.GetActiveHoliday(nil, "auto") or nil
        if active == milestoneDef.holidayId then
            return 1, 1
        end
        return 0, 1
    end
    local cur = 0
    if type(milestoneDef.evaluator) == "function" then
        cur = milestoneDef.evaluator(pet) or 0
    elseif milestoneDef.statKey and pet and pet.stats then
        cur = pet.stats[milestoneDef.statKey] or 0
    end
    if cur > target then
        cur = target
    end
    return math.floor(cur), target
end

local MILESTONE_LINK_PREFIX = "addon:Azerotchi:milestone:"

---Formats a hoverable & clickable WoW `addon:` chat hyperlink for a milestone.
---@param milestoneDef AzerotchiMilestoneDef
---@return string
function Milestones.FormatChatLink(milestoneDef)
    local rar = Milestones.GetRarityDef(milestoneDef)
    return "|c" .. rar.hex .. "|H" .. MILESTONE_LINK_PREFIX .. tostring(milestoneDef.id) .. "|h[" .. milestoneDef.name .. "]|h|r"
end

---Parses an `addon:Azerotchi:milestone:<id>` hyperlink payload and returns its milestone ID.
---@param linkData? any
---@return string?
function Milestones.ParseChatLink(linkData)
    if (POBCore and POBCore.Safe and POBCore.Safe.IsSecret(linkData)) or type(linkData) ~= "string" then
        return nil
    end
    if string.sub(linkData, 1, #MILESTONE_LINK_PREFIX) ~= MILESTONE_LINK_PREFIX then
        return nil
    end
    local id = string.sub(linkData, #MILESTONE_LINK_PREFIX + 1)
    if id == "" or not string.match(id, "^[%w_%-]+$") then
        return nil
    end
    return id
end

---Populates `GameTooltip` with rich milestone details when hovering a milestone chat link.
---@param owner any
---@param milestoneId? string
---@return boolean shown
function Milestones.ShowChatTooltip(owner, milestoneId)
    if not GameTooltip or not owner or type(milestoneId) ~= "string" then
        return false
    end
    local def = Milestones.Get(milestoneId)
    if not def then
        return false
    end
    local rar = Milestones.GetRarityDef(def)
    GameTooltip:SetOwner(owner, "ANCHOR_CURSOR")
    GameTooltip:SetText(def.name, rar.r, rar.g, rar.b)

    local subtitle = rar.name .. " Milestone"
    if def.hidden then
        subtitle = subtitle .. " • Hidden"
    end
    GameTooltip:AddLine(subtitle, 0.85, 0.78, 0.58)
    if type(def.desc) == "string" and def.desc ~= "" then
        GameTooltip:AddLine(def.desc, 0.94, 0.92, 0.86, true)
    end

    if def.cosmetic and def.cosmetic.name then
        GameTooltip:AddLine("Reward: |c" .. rar.hex .. def.cosmetic.name .. "|r (Wardrobe)", 0.9, 0.9, 0.9, true)
    end
    local rewardSpecies = def.rewardSpeciesId and ns.Species and ns.Species.Get and ns.Species.Get(def.rewardSpeciesId) or nil
    if rewardSpecies and rewardSpecies.name then
        GameTooltip:AddLine("Reward: |c" .. rar.hex .. rewardSpecies.name .. "|r (Adoption)", 0.9, 0.9, 0.9, true)
    end
    local rewardToy = def.rewardToyId and ns.Assets and ns.Assets.GetToyDef and ns.Assets.GetToyDef(def.rewardToyId) or nil
    if rewardToy and rewardToy.name then
        GameTooltip:AddLine("Reward: |c" .. rar.hex .. rewardToy.name .. "|r (Toy Box)", 0.9, 0.9, 0.9, true)
    end
    local rewardBackdrop = def.rewardBackdropId and ns.Assets and ns.Assets.GetBackdropInfo and ns.Assets.GetBackdropInfo(def.rewardBackdropId) or nil
    if rewardBackdrop and rewardBackdrop.name then
        GameTooltip:AddLine("Reward: |c" .. rar.hex .. rewardBackdrop.name .. "|r (Scenery)", 0.9, 0.9, 0.9, true)
    end

    local rec = ns.Store and ns.Store.GetMilestoneRecord and ns.Store.GetMilestoneRecord(def.id) or nil
    if rec then
        local earnedAt = tonumber(rec.unlockedAt)
        if earnedAt and earnedAt > 0 and type(date) == "function" then
            local okDate, formatted = pcall(date, "%Y-%m-%d", earnedAt)
            if okDate and type(formatted) == "string" then
                GameTooltip:AddLine("Earned " .. formatted, 0.43, 0.91, 0.48)
            else
                GameTooltip:AddLine("Earned", 0.43, 0.91, 0.48)
            end
        else
            GameTooltip:AddLine("Earned", 0.43, 0.91, 0.48)
        end
    end

    GameTooltip:AddLine("Click to view in Milestones", 0.40, 0.85, 0.94)
    GameTooltip:Show()
    return true
end

local chatHyperlinksRegistered = false
local hookedChatFrames = {}

---Registers standard WoW chat frame hover (`OnHyperlinkEnter`/`Leave`) and click (`SetItemRef`)
---handlers for `addon:Azerotchi:milestone:<id>` links.
function Milestones.RegisterChatHyperlinks()
    local function hookChatFrame(cf)
        if not cf or hookedChatFrames[cf] then
            return
        end
        if type(cf.HookScript) ~= "function" then
            return
        end
        hookedChatFrames[cf] = true
        cf:HookScript("OnHyperlinkEnter", function(self, linkData)
            local milestoneId = Milestones.ParseChatLink(linkData)
            if milestoneId then
                Milestones.ShowChatTooltip(self, milestoneId)
            end
        end)
        cf:HookScript("OnHyperlinkLeave", function(_, linkData)
            if Milestones.ParseChatLink(linkData) and GameTooltip then
                GameTooltip:Hide()
            end
        end)
    end

    hookChatFrame(_G["DEFAULT_CHAT_FRAME"])
    local count = tonumber(_G["NUM_CHAT_WINDOWS"]) or 10
    for i = 1, count do
        hookChatFrame(_G["ChatFrame" .. i])
    end

    if not chatHyperlinksRegistered then
        chatHyperlinksRegistered = true
        local reg = _G["EventRegistry"]
        if type(reg) == "table" and type(reg.RegisterCallback) == "function" then
            reg:RegisterCallback("OnHyperlinkEnter", function(_, owner, linkData)
                local milestoneId = Milestones.ParseChatLink(linkData)
                if milestoneId then
                    Milestones.ShowChatTooltip(owner, milestoneId)
                end
            end, Milestones)
            reg:RegisterCallback("OnHyperlinkLeave", function(_, _, linkData)
                if Milestones.ParseChatLink(linkData) and GameTooltip then
                    GameTooltip:Hide()
                end
            end, Milestones)
        end
        if type(hooksecurefunc) == "function" and type(_G["SetItemRef"]) == "function" then
            hooksecurefunc("SetItemRef", function(linkData)
                local milestoneId = Milestones.ParseChatLink(linkData)
                if milestoneId and ns.MilestonesUI then
                    if ns.MilestonesUI.FocusMilestone then
                        ns.MilestonesUI.FocusMilestone(milestoneId)
                    elseif ns.MilestonesUI.Show then
                        ns.MilestonesUI.Show()
                    end
                end
            end)
        end
    end
end

---@param milestoneDef AzerotchiMilestoneDef
---@param pet? AzerotchiPet
---@param now? number
---@return boolean newlyEarnedForChar
local function tryAward(milestoneDef, pet, now)
    if not pet or not ns.Store or not ns.Store.UnlockMilestone then
        return false
    end
    -- Fast-path skip when this companion has already earned the milestone (avoids expensive evaluators).
    if ns.Store.GetMilestoneRecord then
        local rec = ns.Store.GetMilestoneRecord(milestoneDef.id)
        if rec and type(rec.earnedBy) == "table" then
            local earnerKey = (type(pet.id) == "string" and pet.id ~= "")
                and pet.id
                or (pet.ownerChar or (ns.Store.GetCharKey and ns.Store.GetCharKey()) or nil)
            if earnerKey and rec.earnedBy[earnerKey] ~= nil then
                return false
            end
        end
    end
    local cur, target = Milestones.GetProgress(milestoneDef, pet)
    if cur < target then
        return false
    end
    local ts = now or ns.Store.Now()
    local newlyForChar, newlyForAccount = ns.Store.UnlockMilestone(milestoneDef.id, pet, ts)
    if newlyForChar then
        local rar = Milestones.GetRarityDef(milestoneDef)
        local rewardSpecies = milestoneDef.rewardSpeciesId and ns.Species and ns.Species.Get and ns.Species.Get(milestoneDef.rewardSpeciesId) or nil
        local rewardToy = milestoneDef.rewardToyId and ns.Assets and ns.Assets.GetToyDef and ns.Assets.GetToyDef(milestoneDef.rewardToyId) or nil
        local rewardBackdrop = milestoneDef.rewardBackdropId and ns.Assets and ns.Assets.GetBackdropInfo and ns.Assets.GetBackdropInfo(milestoneDef.rewardBackdropId) or nil
        local coloredName = "|c" .. rar.hex .. milestoneDef.name .. "|r"
        local chatLink = Milestones.FormatChatLink(milestoneDef)
        local rewardParts = {}
        if milestoneDef.cosmetic then
            rewardParts[#rewardParts + 1] = "|c" .. rar.hex .. milestoneDef.cosmetic.name .. "|r in Wardrobe"
        end
        if rewardSpecies then
            rewardParts[#rewardParts + 1] = "|c" .. rar.hex .. rewardSpecies.name .. "|r in Adoption"
        end
        if rewardToy then
            rewardParts[#rewardParts + 1] = "|c" .. rar.hex .. rewardToy.name .. "|r in Toy Box"
        end
        if rewardBackdrop then
            rewardParts[#rewardParts + 1] = "|c" .. rar.hex .. rewardBackdrop.name .. "|r in Scenery"
        end
        local rewardSummary = (#rewardParts > 0) and table.concat(rewardParts, " and ") or nil
        local bang = (milestoneDef.name:sub(-1) == "!") and "" or "!"
        ns.Store.AddLog(
            pet,
            LOG_CAT.MILESTONE,
            "Earned Milestone: " .. coloredName .. bang,
            rewardSummary and ("Unlocked " .. rewardSummary) or milestoneDef.desc,
            ts
        )
        if newlyForAccount then
            if rewardSummary then
                ns.Print(
                    rar.name .. " milestone unlocked: " .. chatLink .. bang .. " Unlocked "
                        .. rewardSummary .. "."
                )
            else
                ns.Print(rar.name .. " milestone unlocked: " .. chatLink .. bang)
            end
            if ns.Sound then
                ns.Sound.Play("milestone", { milestone = true })
            end
        else
            ns.Print(pet.name .. " also earned the " .. chatLink .. " milestone!")
        end
        if ns.Events then
            ns.Events.Emit(EV.ON_MILESTONE_UNLOCKED, pet, milestoneDef, newlyForAccount, ts)
        end
    end
    return newlyForChar
end

---Evaluates every milestone in the catalog for `pet` (safe to call on login or after stat updates).
---@param pet? AzerotchiPet
---@param now? number
---@return integer unlockedCount
function Milestones.EvaluateAll(pet, now)
    local active = pet or (ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet()) or nil
    if not active then
        return 0
    end
    local earned = 0
    for i = 1, #Milestones.CATALOG do
        if tryAward(Milestones.CATALOG[i], active, now) then
            earned = earned + 1
        end
    end
    -- Re-check account-count meta-milestone if any later catalog entry unlocked in this pass.
    if earned > 0 then
        local insaneDef = Milestones.Get("the_insane")
        if insaneDef and tryAward(insaneDef, active, now) then
            earned = earned + 1
        end
    end
    if ns.WardrobeUI and ns.WardrobeUI.IsShown and ns.WardrobeUI.IsShown() then
        ns.WardrobeUI.Refresh()
    end
    if ns.MilestonesUI and ns.MilestonesUI.IsShown and ns.MilestonesUI.IsShown() then
        ns.MilestonesUI.Refresh()
    end
    if ns.BackdropUI and ns.BackdropUI.IsShown and ns.BackdropUI.IsShown() then
        ns.BackdropUI.Refresh()
    end
    return earned
end

local registered = false

---Subscribes to the internal Events bus so gameplay & seasonal events increment stats and unlock milestones.
function Milestones.RegisterSubscribers()
    if registered or not ns.Events then
        return
    end
    registered = true
    local E = ns.Events

    ---@param pet? AzerotchiPet
    ---@param statKey string
    ---@param amount? number
    ---@param ts? number
    local function bumpAndCheck(pet, statKey, amount, ts)
        if not pet or not ns.Store or not ns.Store.IncrementPetStat then
            return
        end
        ns.Store.IncrementPetStat(pet, statKey, amount or 1)
        Milestones.EvaluateAll(pet, ts)
    end

    E.On(EV.ON_QUEST_COMPLETE, function(pet, ts, questId)
        if pet and ns.Environment and ns.Environment.GetDayNightState then
            local dn = ns.Environment.GetDayNightState()
            if dn and dn.phase == "night" and ns.Store and ns.Store.IncrementPetStat then
                ns.Store.IncrementPetStat(pet, STAT.NIGHT_QUESTS, 1)
            end
        end
        if pet and questId == 176 and ns.Store and ns.Store.IncrementPetStat then
            -- Classic quest 176: "Wanted: 'Hogger'"
            ns.Store.IncrementPetStat(pet, STAT.BOSS_HOGGER, 1)
        end
        bumpAndCheck(pet, STAT.QUESTS, 1, ts)
    end)

    E.On(EV.ON_DUNGEON_CLEAR, function(pet, _, ts)
        bumpAndCheck(pet, STAT.DUNGEONS, 1, ts)
    end)

    E.On(EV.ON_FISH_CAUGHT, function(pet, ts)
        bumpAndCheck(pet, STAT.FISH, 1, ts)
    end)

    E.On(EV.ON_CRAFT_COMPLETE, function(pet, ts)
        bumpAndCheck(pet, STAT.CRAFTS, 1, ts)
    end)

    E.On(EV.ON_GATHER_COMPLETE, function(pet, ts)
        bumpAndCheck(pet, STAT.GATHERS, 1, ts)
    end)

    E.On(EV.ON_EATING, function(pet, ts)
        if pet and ns.Environment and ns.Environment.GetDayNightState then
            local dn = ns.Environment.GetDayNightState()
            if dn and dn.phase == "night" and ns.Store and ns.Store.IncrementPetStat then
                ns.Store.IncrementPetStat(pet, STAT.NIGHT_MEALS, 1)
            end
        end
        bumpAndCheck(pet, STAT.MEALS, 1, ts)
    end)

    E.On(EV.ON_DRINKING, function(pet, ts)
        if pet and ns.Environment and ns.Environment.GetDayNightState then
            local dn = ns.Environment.GetDayNightState()
            if dn and dn.phase == "night" and ns.Store and ns.Store.IncrementPetStat then
                ns.Store.IncrementPetStat(pet, STAT.NIGHT_MEALS, 1)
            end
        end
        bumpAndCheck(pet, STAT.MEALS, 1, ts)
    end)

    E.On(EV.ON_CAMPFIRE, function(pet, ts)
        bumpAndCheck(pet, STAT.CAMPFIRES, 1, ts)
    end)

    E.On(EV.ON_LEVEL_UP, function(pet, level, ts)
        if pet and type(level) == "number" and ns.Store and ns.Store.EnsurePetStats then
            local stats = ns.Store.EnsurePetStats(pet)
            if stats and level > (stats.maxLevel or 0) then
                stats.maxLevel = level
            end
        end
        Milestones.EvaluateAll(pet, ts)
    end)

    E.On(EV.ON_BACKDROP_DISCOVERED, function(pet, _, _, ts)
        Milestones.EvaluateAll(pet, ts)
    end)

    E.On(EV.ON_PET_EVOLVED, function(pet, ts)
        Milestones.EvaluateAll(pet, ts)
    end)

    E.On(EV.ON_HOLIDAY_ACTIVE, function(pet, _, ts)
        Milestones.EvaluateAll(pet, ts)
    end)

    E.On(EV.ON_CARE, function(pet, action, ts)
        if action == CARE.FEED then
            bumpAndCheck(pet, STAT.SNACKS, 1, ts)
        elseif action == CARE.PET then
            bumpAndCheck(pet, STAT.BOOPS, 1, ts)
        elseif action == CARE.NAP then
            bumpAndCheck(pet, STAT.NAPS, 1, ts)
        else
            Milestones.EvaluateAll(pet, ts)
        end
    end)

    E.On(EV.ON_CARE_BLOCKED, function(pet, _, reason, ts)
        if reason == CARE_BLOCK.STUFFED then
            bumpAndCheck(pet, STAT.STUFFED, 1, ts)
        end
    end)

    E.On(EV.ON_ANNOYED, function(pet, _, ts)
        bumpAndCheck(pet, STAT.ANNOYED, 1, ts)
    end)

    E.On(EV.ON_FALLING, function(pet, ts)
        bumpAndCheck(pet, STAT.FALLS, 1, ts)
    end)

    E.On(EV.ON_LANDING, function(pet, isTaxi, ts)
        if not isTaxi then
            bumpAndCheck(pet, STAT.GLIDES, 1, ts)
        end
    end)

    E.On(EV.ON_DEATH, function(pet, ts)
        bumpAndCheck(pet, STAT.DEATHS, 1, ts)
    end)

    E.On(EV.ON_FLIGHT_START, function(pet, ts)
        bumpAndCheck(pet, STAT.TRANSPORTS, 1, ts)
    end)

    E.On(EV.ON_TRANSPORT_ZONE, function(pet, _, ts)
        bumpAndCheck(pet, STAT.TRANSPORTS, 1, ts)
    end)

    E.On(EV.ON_ROAM_START, function(pet, ts)
        bumpAndCheck(pet, STAT.ROAMS, 1, ts)
    end)

    E.On(EV.ON_PET_HATCHED, function(pet, wasToasty, ts)
        if wasToasty then
            bumpAndCheck(pet, STAT.TOASTY_HATCH, 1, ts)
        else
            Milestones.EvaluateAll(pet, ts)
        end
    end)

    E.On(EV.ON_WEATHER_OBSERVED, function(pet, weatherKind, ts)
        if weatherKind == "rain" or weatherKind == "snow" or weatherKind == "sandstorm" then
            bumpAndCheck(pet, "weather_" .. weatherKind, 1, ts)
        end
    end)

    E.On(EV.ON_HEARTHSTONE, function(pet, ts)
        bumpAndCheck(pet, STAT.HEARTHS, 1, ts)
    end)

    E.On(EV.ON_DANCE, function(pet, ts)
        bumpAndCheck(pet, STAT.DANCES, 1, ts)
    end)

    E.On(EV.ON_SLEEP, function(pet, ts)
        bumpAndCheck(pet, STAT.SLEEPS, 1, ts)
    end)

    E.On(EV.ON_SWIM_START, function(pet, ts)
        bumpAndCheck(pet, STAT.SWIMS, 1, ts)
    end)

    E.On(EV.ON_REACTION, function(reactionId, _, opts)
        local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
        if not pet then return end
        local ts = type(opts) == "table" and opts.now or nil
        local isPersistent = type(opts) == "table" and opts.persistent
        if reactionId == "dance" and not isPersistent then
            bumpAndCheck(pet, STAT.DANCES, 1, ts)
        elseif reactionId == "jump_mimic" then
            bumpAndCheck(pet, STAT.JUMP_MIMICS, 1, ts)
        elseif reactionId == "mail" then
            bumpAndCheck(pet, STAT.MAILS, 1, ts)
        elseif reactionId == "shopping" then
            bumpAndCheck(pet, STAT.SHOPS, 1, ts)
        end
    end)

    E.On(EV.ON_BOSS_KILL, function(pet, bossName, ts, encounterId)
        if pet and ns.Store and ns.Store.IncrementPetStat then
            local lower = (type(bossName) == "string") and string.lower(bossName) or ""
            if string.find(lower, "hogger", 1, true) then
                ns.Store.IncrementPetStat(pet, STAT.BOSS_HOGGER, 1)
            elseif encounterId == 664 or encounterId == 274 or string.find(lower, "magmadar", 1, true) or string.find(lower, "the beast", 1, true) then
                ns.Store.IncrementPetStat(pet, STAT.BOSS_COREHOUND, 1)
            elseif encounterId == 1084 or string.find(lower, "onyxia", 1, true) then
                ns.Store.IncrementPetStat(pet, STAT.BOSS_ONYXIA, 1)
            elseif encounterId == 672 or string.find(lower, "ragnaros", 1, true) then
                ns.Store.IncrementPetStat(pet, STAT.BOSS_RAGNAROS, 1)
            elseif encounterId == 1081 or string.find(lower, "vancleef", 1, true) then
                ns.Store.IncrementPetStat(pet, STAT.BOSS_VANCLEEF, 1)
            elseif encounterId == 449 or string.find(lower, "whitemane", 1, true) then
                ns.Store.IncrementPetStat(pet, STAT.BOSS_WHITEMANE, 1)
            elseif encounterId == 422 or string.find(lower, "thermaplugg", 1, true) then
                ns.Store.IncrementPetStat(pet, STAT.BOSS_THERMAPLUGG, 1)
            elseif encounterId == 238 or string.find(lower, "thaurissan", 1, true) then
                ns.Store.IncrementPetStat(pet, STAT.BOSS_THAURISSAN, 1)
            elseif encounterId == 456 or string.find(lower, "rivendare", 1, true) then
                ns.Store.IncrementPetStat(pet, STAT.BOSS_RIVENDARE, 1)
            elseif encounterId == 793 or string.find(lower, "hakkar", 1, true) then
                ns.Store.IncrementPetStat(pet, STAT.BOSS_HAKKAR, 1)
            elseif encounterId == 617 or string.find(lower, "nefarian", 1, true) then
                ns.Store.IncrementPetStat(pet, STAT.BOSS_NEFARIAN, 1)
            elseif encounterId == 717 or string.find(lower, "c'thun", 1, true) then
                ns.Store.IncrementPetStat(pet, STAT.BOSS_CTHUN, 1)
            elseif encounterId == 1114 or string.find(lower, "kel'thuzad", 1, true) then
                ns.Store.IncrementPetStat(pet, STAT.BOSS_KELTHUZAD, 1)
            end
        end
        bumpAndCheck(pet, STAT.BOSSES, 1, ts)
    end)

    E.On(EV.ON_COMBAT_END, function(ts)
        local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
        if not pet or pet.stage == STAGE.EGG then
            return
        end
        if ns.Store and ns.Store.IncrementPetStat then
            ns.Store.IncrementPetStat(pet, STAT.COMBATS, 1)
        end
        local loadout = ns.Hooks and ns.Hooks.GetCombatLoadout and ns.Hooks.GetCombatLoadout() or STAT.COMBAT_TWOHAND
        bumpAndCheck(pet, loadout, 1, ts)
    end)

    E.On(EV.ON_PLAYDATE_COMPLETE, function(pet, peer, scene, ts, outcome, toyId)
        if not pet then
            return
        end
        if peer and peer.ownerKey and ns.Store then
            if ns.Store.RecordGuestbookVisit then
                ns.Store.RecordGuestbookVisit(peer, scene, outcome, ts, toyId)
            elseif ns.Store.RecordSocialPlaymate then
                ns.Store.RecordSocialPlaymate(peer.ownerKey, ts)
            end
        end
        if ns.Store and ns.Store.IncrementPetStat then
            if scene == "campfire" then
                ns.Store.IncrementPetStat(pet, STAT.SOCIAL_CAMPFIRES, 1)
            elseif scene == "chat" then
                ns.Store.IncrementPetStat(pet, STAT.SOCIAL_CHATS, 1)
            elseif scene == "snack" then
                ns.Store.IncrementPetStat(pet, STAT.SOCIAL_SNACKS, 1)
            elseif scene == "dance" then
                ns.Store.IncrementPetStat(pet, STAT.SOCIAL_DANCES, 1)
            elseif scene == "toy" then
                ns.Store.IncrementPetStat(pet, STAT.SOCIAL_TOYS, 1)
            elseif scene == "rps" then
                if outcome ~= nil then
                    ns.Store.IncrementPetStat(pet, STAT.SOCIAL_RPS_PLAYED, 1)
                    if outcome == "win" then
                        ns.Store.IncrementPetStat(pet, STAT.SOCIAL_RPS_WINS, 1)
                    end
                end
            end
            if peer and peer.species and peer.species ~= "mystery" and not peer.unknownSpecies
                and pet.species and pet.species ~= peer.species
            then
                ns.Store.IncrementPetStat(pet, STAT.SOCIAL_CROSS_SPECIES, 1)
            end
        end
        bumpAndCheck(pet, STAT.PLAYDATES, 1, ts)
    end)

    E.On(EV.ON_SOCIAL_BOOP_SENT, function(pet, peer, ts)
        if peer and peer.ownerKey and ns.Store and ns.Store.RecordSocialPlaymate then
            ns.Store.RecordSocialPlaymate(peer.ownerKey, ts)
        end
        if pet then
            bumpAndCheck(pet, STAT.SOCIAL_BOOPS_SENT, 1, ts)
        else
            Milestones.EvaluateAll(nil, ts)
        end
    end)

    E.On(EV.ON_SOCIAL_TREAT_SENT, function(pet, peer, ts)
        if peer and peer.ownerKey and ns.Store and ns.Store.RecordSocialPlaymate then
            ns.Store.RecordSocialPlaymate(peer.ownerKey, ts)
        end
        if pet then
            bumpAndCheck(pet, STAT.SOCIAL_TREATS_SENT, 1, ts)
        else
            Milestones.EvaluateAll(nil, ts)
        end
    end)
end
