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
            overlayY = 24,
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
            overlayY = 24,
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
            overlayY = 25,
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
            overlayY = 25,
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
        local rewardName = milestoneDef.cosmetic and milestoneDef.cosmetic.name or milestoneDef.name
        local coloredName = "|c" .. rar.hex .. milestoneDef.name .. "|r"
        local coloredReward = "|c" .. rar.hex .. rewardName .. "|r"
        ns.Store.AddLog(
            pet,
            "milestone",
            "Earned " .. rar.name .. " Milestone: " .. coloredName .. "!",
            "Unlocked " .. coloredReward .. " in Wardrobe",
            ts
        )
        if newlyForAccount then
            ns.Print(
                rar.name .. " milestone unlocked: " .. coloredName .. "! "
                    .. coloredReward .. " is now available in your Wardrobe."
            )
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

    E.On("OnQuestComplete", function(pet, ts)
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
        bumpAndCheck(pet, "meals", 1, ts)
    end)

    E.On("OnDrinking", function(pet, ts)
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

    E.On("OnCare", function(pet, _, ts)
        Milestones.EvaluateAll(pet, ts)
    end)

    E.On("OnBossKill", function(pet, _, ts)
        Milestones.EvaluateAll(pet, ts)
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
