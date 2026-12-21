---@type string, AzerotchiNS
local _, ns = ...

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

---Counts distinct starter species raised to Adult across both retained companions and persistent `all_grown_up` history.
---@return integer
local function countAccountAdultSpecies()
    local seen = {}
    local count = 0
    local function mark(sp)
        if type(sp) == "string" and sp ~= "" and sp ~= "mystery" and not seen[sp] then
            local spInfo = ns.Species and ns.Species.Get(sp)
            if spInfo and not spInfo.unlockMilestoneId then
                seen[sp] = true
                count = count + 1
            end
        end
    end
    if ns.Store and ns.Store.ListAccountPets then
        local pets = ns.Store.ListAccountPets()
        for i = 1, #pets do
            local p = pets[i]
            if p and p.stage == "adult" then
                mark(p.species)
            end
        end
    end
    if ns.Store and ns.Store.GetMilestoneRecord then
        local rec = ns.Store.GetMilestoneRecord("all_grown_up")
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

-- Scalable, declarative Milestone & Wearable Cosmetic registry (#310).
-- Adding a future milestone only requires appending an entry here and adding a 32x32 cell in Textures/cosmetics.tga.
---@type AzerotchiMilestoneDef[]
Milestones.CATALOG = {
    {
        id = "merrymaker",
        name = "Merrymaker",
        category = "Seasonal",
        rarity = "uncommon",
        desc = "Log in with a companion during Feast of Winter Veil (Dec 15 - Jan 2).",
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
        id = "all_grown_up",
        name = "All Grown Up",
        category = "Growth",
        rarity = "rare",
        desc = "Raise a companion all the way to Adult (15,000 growth XP).",
        target = 1,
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
        desc = "Reach Level 60 with your companion by your side.",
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
        evaluator = function(pet)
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
        end,
    },
    {
        id = "world_explorer",
        name = "World Explorer",
        category = "Exploration",
        rarity = "rare",
        desc = "Discover all 9 collectible Azeroth travel backdrops.",
        target = 9,
        cosmetic = {
            id = "explorer_goggles",
            name = "Explorer's Aviator Goggles",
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
        desc = "Turn in 500 quests alongside your companion.",
        target = 500,
        statKey = "quests",
        cosmetic = {
            id = "adventurer_cap",
            name = "Plumed Adventurer's Cap",
            cell = 4,
            overlayX = 0,
            overlayY = 24,
            overlaySize = 34,
        },
    },
    {
        id = "dungeon_delver",
        name = "Dungeon Delver",
        category = "Dungeons",
        rarity = "rare",
        desc = "Clear 25 dungeons with your companion.",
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
        desc = "Catch 300 fish together on your travels.",
        target = 300,
        statKey = "fish",
        cosmetic = {
            id = "angler_hat",
            name = "Nat Pagle Angler Hat",
            cell = 6,
            overlayX = 0,
            overlayY = 23,
            overlaySize = 36,
        },
    },
    {
        id = "master_artisan",
        name = "Master Artisan",
        category = "Professions",
        rarity = "rare",
        desc = "Complete 250 crafting sessions together.",
        target = 250,
        statKey = "crafts",
        cosmetic = {
            id = "artisan_loupe",
            name = "Artisan's Magnifying Loupe",
            cell = 7,
            overlayX = 0,
            overlayY = 21,
            overlaySize = 32,
        },
    },
    {
        id = "you_no_take_candle",
        name = "You No Take Candle!",
        category = "Gathering",
        rarity = "epic",
        desc = "Gather 350 nodes (Mining, Herbalism, or Skinning).",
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
        desc = "Share 150 meals/drinks or 50 Basic Campfire rests together.",
        target = 150,
        cosmetic = {
            id = "tavern_scarf",
            name = "Cozy Tavern Scarf",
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
        desc = "Accumulate 50,000 lifetime growth XP alongside your companion.",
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
        desc = "Accumulate 150,000 lifetime growth XP alongside your companion.",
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
        desc = "Complete 100 quests with a companion to forge the Stormwind Silver & Sapphire locket.",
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
        desc = "Clear 25 dungeons with a companion to forge the Orgrimmar Iron & Crimson locket.",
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
        desc = "Craft 100 profession items with a companion to enchant the Dalaran Arcane Violet locket.",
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
        desc = "Discover all 7 outdoor Azerothian biomes to weave the Emerald Grove locket.",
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
        desc = "Trigger the Annoyed state by poking or booping your companion too many times.",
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
        desc = "Give your companion their very first Pet or Boop.",
        target = 1,
        statKey = "boops",
        iconOverlay = "heart",
    },
    {
        id = "first_hatch",
        name = "Crack Goes the Shell",
        category = "Growth",
        rarity = "common",
        desc = "Hatch your first companion egg into a Baby.",
        target = 1,
        iconOverlay = "badge_egg",
        evaluator = function(pet)
            return (pet and pet.stage ~= "egg") and 1 or 0
        end,
    },
    {
        id = "free_range",
        name = "Free-Range Friend",
        category = "Roaming",
        rarity = "common",
        desc = "Let your companion out of their shell to roam freely for the first time.",
        target = 1,
        statKey = "roams",
        iconOverlay = "lock_open",
    },
    {
        id = "hearthbound",
        name = "Hearthbound",
        category = "Travel",
        rarity = "common",
        desc = "Successfully cast Hearthstone home alongside your companion.",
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
        desc = "Brave Rain, Snow, and Sandstorm weather outdoors with your companion.",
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
        desc = "Complete 10 quests alongside your companion under the night sky.",
        target = 10,
        statKey = "nightQuests",
        iconOverlay = "star",
    },
    {
        id = "toasty_hatch",
        name = "Fired Up!",
        category = "Cozy",
        rarity = "uncommon",
        desc = "Hatch a companion egg while Toasty Egg campfire incubation is active.",
        target = 1,
        statKey = "toastyHatch",
        iconOverlay = "campfire",
    },
    {
        id = "tavern_regular",
        name = "Tavern Regular",
        category = "Cozy",
        rarity = "uncommon",
        desc = "Share 25 meals or drinks together at camp or in town.",
        target = 25,
        statKey = "meals",
        iconOverlay = "drink",
    },
    {
        id = "jack_of_all_trades",
        name = "Jack of All Trades",
        category = "Combat",
        rarity = "uncommon",
        desc = "Finish combat in at least 3 different combat roles or loadouts.",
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
    -- Rare (1-60 & Account Milestones)
    {
        id = "boss_slayer",
        name = "Boss Slayer",
        category = "Dungeons",
        rarity = "rare",
        desc = "Defeat 50 dungeon or raid bosses alongside your companion.",
        target = 50,
        statKey = "bosses",
        iconOverlay = "helm",
    },
    {
        id = "menagerie_keeper",
        name = "Menagerie Keeper",
        category = "Menagerie",
        rarity = "rare",
        desc = "Raise 3 different companion species to Adult across your account.",
        target = 3,
        iconOverlay = "star",
        evaluator = countAccountAdultSpecies,
    },
    {
        id = "master_of_arms",
        name = "Master of Arms",
        category = "Combat",
        rarity = "rare",
        desc = "Unlock all 6 In-Combat gear milestones.",
        target = 6,
        iconOverlay = "gear_tank",
        evaluator = function()
            if not (ns.Store and ns.Store.IsMilestoneUnlocked) then return 0 end
            local ids = { "combat_vanguard", "combat_mender", "combat_scholar", "combat_sharpshooter", "combat_twin_blades", "combat_heavy_hitter" }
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
        desc = "Clear 100 dungeons alongside your companion.",
        target = 100,
        statKey = "dungeons",
        iconOverlay = "confetti",
    },
    {
        id = "grand_angler",
        name = "There's Always a Bigger Fish",
        category = "Fishing",
        rarity = "epic",
        desc = "Catch 1,000 fish together on your travels.",
        target = 1000,
        statKey = "fish",
        iconOverlay = "fish",
    },
    {
        id = "azeroths_finest",
        name = "Azeroth's Finest",
        category = "Leveling",
        rarity = "epic",
        desc = "Reach Level 60 on 2 different characters with companions.",
        target = 2,
        iconOverlay = "star",
        evaluator = function()
            if not (ns.Store and ns.Store.GetMilestoneRecord) then return 0 end
            local rec = ns.Store.GetMilestoneRecord("ding_60")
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
        id = "boss_hogger",
        name = "Scourge of Elwynn",
        category = "Bosses",
        rarity = "rare",
        desc = "Defeat Hogger in Elwynn Forest (Wanted: Hogger) to unlock the Mini Gnoll Pup.",
        target = 1,
        statKey = "boss_hogger",
        rewardSpeciesId = "gnoll",
    },
    {
        id = "boss_corehound",
        name = "Tamer of the Core",
        category = "Bosses",
        rarity = "epic",
        desc = "Defeat Magmadar in Molten Core or The Beast in UBRS to unlock the Core Hound Pup.",
        target = 1,
        statKey = "boss_corehound",
        rewardSpeciesId = "corehound",
    },
    {
        id = "boss_onyxia",
        name = "More Dots!",
        category = "Bosses",
        rarity = "epic",
        desc = "Defeat Onyxia in Onyxia's Lair to unlock the Onyxian Whelpling.",
        target = 1,
        statKey = "boss_onyxia",
        rewardSpeciesId = "onyxian",
    },
    {
        id = "boss_ragnaros",
        name = "By Fire Be Purged!",
        category = "Bosses",
        rarity = "legendary",
        desc = "Defeat Ragnaros in Molten Core to unlock Lil' Firelord.",
        target = 1,
        statKey = "boss_ragnaros",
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
        desc = "Share a meal or drink with your companion under the night sky.",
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
        desc = "Glide or Slow Fall safely through the skies 5 times with your companion.",
        target = 5,
        statKey = "glides",
        iconOverlay = "wind",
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
        desc = "Raise all 11 starter Azerotchi species to Adult across your account.",
        target = 11,
        iconOverlay = "badge_egg",
        evaluator = countAccountAdultSpecies,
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

for i = 1, #Milestones.CATALOG do
    local entry = Milestones.CATALOG[i]
    BY_ID[entry.id] = entry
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
    if slot == "shell" then
        for i = 1, #Milestones.CATALOG do
            local c = Milestones.CATALOG[i].cosmetic
            if c and c.slot == "shell" then
                out[#out + 1] = Milestones.CATALOG[i]
            end
        end
    elseif slot == "combat" then
        for i = 1, #Milestones.CATALOG do
            local c = Milestones.CATALOG[i].cosmetic
            if c and (c.slot == "combat" or c.slot == "any") then
                out[#out + 1] = Milestones.CATALOG[i]
            end
        end
    else
        for i = 1, #Milestones.CATALOG do
            local c = Milestones.CATALOG[i].cosmetic
            if c and (c.slot == "casual" or c.slot == "any" or c.slot == nil) then
                out[#out + 1] = Milestones.CATALOG[i]
            end
        end
    end
    return out
end

---Resolves the display icon texture and UVs for any milestone (cosmetic, shell finish, or overlay icon).
---@param milestoneDef AzerotchiMilestoneDef
---@return string? texture
---@return number u1
---@return number u2
---@return number v1
---@return number v2
function Milestones.GetIconTexCoords(milestoneDef)
    if type(milestoneDef) ~= "table" or not ns.Assets then
        return nil, 0, 1, 0, 1
    end
    if milestoneDef.cosmetic and ns.Assets.GetCosmeticTexCoords then
        return ns.Assets.GetCosmeticTexCoords(milestoneDef.cosmetic.id)
    end
    if milestoneDef.rewardSpeciesId and ns.Assets.GetEggTexCoords then
        return ns.Assets.GetEggTexCoords(milestoneDef.rewardSpeciesId, 4)
    end
    if ns.Assets.GetOverlayTexCoords then
        return ns.Assets.GetOverlayTexCoords(milestoneDef.iconOverlay or "star")
    end
    return nil, 0, 1, 0, 1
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

---@param milestoneDef AzerotchiMilestoneDef
---@param pet? AzerotchiPet
---@param now? number
---@return boolean newlyEarnedForChar
local function tryAward(milestoneDef, pet, now)
    if not pet or not ns.Store or not ns.Store.UnlockMilestone then
        return false
    end
    local cur, target = Milestones.GetProgress(milestoneDef, pet)
    if cur < target then
        return false
    end
    local ts = now or ns.Store.Now()
    local newlyForChar, newlyForAccount = ns.Store.UnlockMilestone(milestoneDef.id, pet, ts)
    if newlyForChar then
        local rar = Milestones.GetRarityDef(milestoneDef)
        local hasReward = milestoneDef.cosmetic ~= nil
        local rewardSpecies = milestoneDef.rewardSpeciesId and ns.Species and ns.Species.Get and ns.Species.Get(milestoneDef.rewardSpeciesId) or nil
        local rewardName = hasReward and milestoneDef.cosmetic.name or (rewardSpecies and rewardSpecies.name or nil)
        local coloredName = "|c" .. rar.hex .. milestoneDef.name .. "|r"
        local coloredReward = rewardName and ("|c" .. rar.hex .. rewardName .. "|r") or nil
        local rewardWhere = rewardSpecies and " in the Adoption Picker" or " in Wardrobe"
        local secretPrefix = milestoneDef.hidden and "Secret " or ""
        local logVerb = milestoneDef.hidden and "Discovered " or "Earned "
        ns.Store.AddLog(
            pet,
            "milestone",
            logVerb .. secretPrefix .. rar.name .. " Milestone: " .. coloredName .. "!",
            coloredReward and ("Unlocked " .. coloredReward .. rewardWhere) or milestoneDef.desc,
            ts
        )
        if newlyForAccount then
            local verb = milestoneDef.hidden and "discovered" or "unlocked"
            if coloredReward then
                ns.Print(
                    secretPrefix .. rar.name .. " milestone " .. verb .. ": " .. coloredName .. "! "
                        .. coloredReward .. " is now available" .. rewardWhere .. "."
                )
            else
                ns.Print(secretPrefix .. rar.name .. " milestone " .. verb .. ": " .. coloredName .. "!")
            end
            if ns.Sound then
                ns.Sound.Play("fanfare", { milestone = true, now = ts })
            end
        else
            ns.Print(pet.name .. " also earned the " .. coloredName .. " milestone!")
        end
        if ns.Events then
            ns.Events.Emit("OnMilestoneUnlocked", pet, milestoneDef, newlyForAccount, ts)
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

    E.On("OnQuestComplete", function(pet, ts, questId)
        if pet and ns.Environment and ns.Environment.GetDayNightState then
            local dn = ns.Environment.GetDayNightState()
            if dn and dn.phase == "night" and ns.Store and ns.Store.IncrementPetStat then
                ns.Store.IncrementPetStat(pet, "nightQuests", 1)
            end
        end
        if pet and questId == 176 and ns.Store and ns.Store.IncrementPetStat then
            -- Classic quest 176: "Wanted: 'Hogger'"
            ns.Store.IncrementPetStat(pet, "boss_hogger", 1)
        end
        bumpAndCheck(pet, "quests", 1, ts)
    end)

    E.On("OnDungeonClear", function(pet, _, ts)
        bumpAndCheck(pet, "dungeons", 1, ts)
    end)

    E.On("OnFishCaught", function(pet, ts)
        bumpAndCheck(pet, "fish", 1, ts)
    end)

    E.On("OnCraftComplete", function(pet, ts)
        bumpAndCheck(pet, "crafts", 1, ts)
    end)

    E.On("OnGatherComplete", function(pet, ts)
        bumpAndCheck(pet, "gathers", 1, ts)
    end)

    E.On("OnEating", function(pet, ts)
        if pet and ns.Environment and ns.Environment.GetDayNightState then
            local dn = ns.Environment.GetDayNightState()
            if dn and dn.phase == "night" and ns.Store and ns.Store.IncrementPetStat then
                ns.Store.IncrementPetStat(pet, "nightMeals", 1)
            end
        end
        bumpAndCheck(pet, "meals", 1, ts)
    end)

    E.On("OnDrinking", function(pet, ts)
        if pet and ns.Environment and ns.Environment.GetDayNightState then
            local dn = ns.Environment.GetDayNightState()
            if dn and dn.phase == "night" and ns.Store and ns.Store.IncrementPetStat then
                ns.Store.IncrementPetStat(pet, "nightMeals", 1)
            end
        end
        bumpAndCheck(pet, "meals", 1, ts)
    end)

    E.On("OnCampfire", function(pet, ts)
        bumpAndCheck(pet, "campfires", 1, ts)
    end)

    E.On("OnLevelUp", function(pet, level, ts)
        if pet and type(level) == "number" and ns.Store and ns.Store.EnsurePetStats then
            local stats = ns.Store.EnsurePetStats(pet)
            if stats and level > (stats.maxLevel or 0) then
                stats.maxLevel = level
            end
        end
        Milestones.EvaluateAll(pet, ts)
    end)

    E.On("OnBackdropDiscovered", function(pet, _, _, ts)
        Milestones.EvaluateAll(pet, ts)
    end)

    E.On("OnPetEvolved", function(pet, ts)
        Milestones.EvaluateAll(pet, ts)
    end)

    E.On("OnHolidayActive", function(pet, _, ts)
        Milestones.EvaluateAll(pet, ts)
    end)

    E.On("OnCare", function(pet, action, ts)
        if action == "feed" then
            bumpAndCheck(pet, "snacks", 1, ts)
        elseif action == "pet" then
            bumpAndCheck(pet, "boops", 1, ts)
        else
            Milestones.EvaluateAll(pet, ts)
        end
    end)

    E.On("OnCareBlocked", function(pet, _, reason, ts)
        if reason == "stuffed" then
            bumpAndCheck(pet, "stuffed", 1, ts)
        end
    end)

    E.On("OnAnnoyed", function(pet, _, ts)
        bumpAndCheck(pet, "annoyed", 1, ts)
    end)

    E.On("OnFalling", function(pet, ts)
        bumpAndCheck(pet, "falls", 1, ts)
    end)

    E.On("OnLanding", function(pet, isTaxi, ts)
        if not isTaxi then
            bumpAndCheck(pet, "glides", 1, ts)
        end
    end)

    E.On("OnDeath", function(pet, ts)
        bumpAndCheck(pet, "deaths", 1, ts)
    end)

    E.On("OnFlightStart", function(pet, ts)
        bumpAndCheck(pet, "transports", 1, ts)
    end)

    E.On("OnTransportZone", function(pet, _, ts)
        bumpAndCheck(pet, "transports", 1, ts)
    end)

    E.On("OnRoamStart", function(pet, ts)
        bumpAndCheck(pet, "roams", 1, ts)
    end)

    E.On("OnPetHatched", function(pet, wasToasty, ts)
        if wasToasty then
            bumpAndCheck(pet, "toastyHatch", 1, ts)
        else
            Milestones.EvaluateAll(pet, ts)
        end
    end)

    E.On("OnWeatherObserved", function(pet, weatherKind, ts)
        if weatherKind == "rain" or weatherKind == "snow" or weatherKind == "sandstorm" then
            bumpAndCheck(pet, "weather_" .. weatherKind, 1, ts)
        end
    end)

    E.On("OnHearthstone", function(pet, ts)
        bumpAndCheck(pet, "hearths", 1, ts)
    end)

    E.On("OnReaction", function(reactionId, _, opts)
        local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
        if not pet then return end
        local ts = type(opts) == "table" and opts.now or nil
        if reactionId == "dance" then
            bumpAndCheck(pet, "dances", 1, ts)
        end
    end)

    E.On("OnBossKill", function(pet, bossName, ts, encounterId)
        if pet and ns.Store and ns.Store.IncrementPetStat then
            local lower = (type(bossName) == "string") and string.lower(bossName) or ""
            if string.find(lower, "hogger", 1, true) then
                ns.Store.IncrementPetStat(pet, "boss_hogger", 1)
            elseif encounterId == 664 or encounterId == 274 or string.find(lower, "magmadar", 1, true) or string.find(lower, "the beast", 1, true) then
                ns.Store.IncrementPetStat(pet, "boss_corehound", 1)
            elseif encounterId == 1084 or string.find(lower, "onyxia", 1, true) then
                ns.Store.IncrementPetStat(pet, "boss_onyxia", 1)
            elseif encounterId == 672 or string.find(lower, "ragnaros", 1, true) then
                ns.Store.IncrementPetStat(pet, "boss_ragnaros", 1)
            end
        end
        bumpAndCheck(pet, "bosses", 1, ts)
    end)

    E.On("OnCombatEnd", function(ts)
        local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
        if not pet or pet.stage == "egg" then
            return
        end
        local loadout = ns.Hooks and ns.Hooks.GetCombatLoadout and ns.Hooks.GetCombatLoadout() or "combat_twohand"
        bumpAndCheck(pet, loadout, 1, ts)
    end)
end
