---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiMilestonesModule
---@diagnostic disable-next-line: missing-fields
local Milestones = {}
ns.Milestones = Milestones

-- Scalable, declarative Milestone & Wearable Cosmetic registry (#310).
-- Adding a future milestone only requires appending an entry here and adding a 32x32 cell in Textures/cosmetics.tga.
---@type AzerotchiMilestoneDef[]
Milestones.CATALOG = {
    {
        id = "merrymaker",
        name = "Merrymaker",
        category = "Seasonal",
        desc = "Log in with a companion during Feast of Winter Veil (Dec 15 - Jan 2).",
        target = 1,
        holidayId = "winter_veil",
        cosmetic = {
            id = "winter_hat",
            name = "Winter Veil Santa Hat",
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
        desc = "Raise a companion all the way to Adult (15,000 growth XP).",
        target = 1,
        cosmetic = {
            id = "laurel_wreath",
            name = "Golden Laurel Wreath",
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
        desc = "Reach Level 60 with your companion by your side.",
        target = 60,
        cosmetic = {
            id = "champion_halo",
            name = "Champion's Halo",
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
        desc = "Clear 25 dungeons with your companion.",
        target = 25,
        statKey = "dungeons",
        cosmetic = {
            id = "dungeon_crown",
            name = "Mini Conqueror's Crown",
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
        desc = "Gather 350 nodes (Mining, Herbalism, or Skinning).",
        target = 350,
        statKey = "gathers",
        cosmetic = {
            id = "kobold_candle",
            name = "Kobold Candle Helm",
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
        desc = "Share 150 meals/drinks or 50 Basic Campfire rests together.",
        target = 150,
        cosmetic = {
            id = "tavern_scarf",
            name = "Cozy Tavern Scarf",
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
}

---@type table<string, AzerotchiMilestoneDef>
local BY_ID = {}
---@type table<AzerotchiCosmeticId, AzerotchiMilestoneDef>
local BY_COSMETIC_ID = {}
---@type table<AzerotchiCosmeticId, AzerotchiCosmeticDef>
local COSMETIC_BY_ID = {}

for i = 1, #Milestones.CATALOG do
    local entry = Milestones.CATALOG[i]
    BY_ID[entry.id] = entry
    if entry.cosmetic then
        BY_COSMETIC_ID[entry.cosmetic.id] = entry
        COSMETIC_BY_ID[entry.cosmetic.id] = entry.cosmetic
    end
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
        local active = ns.Assets and ns.Assets.GetActiveHoliday and ns.Assets.GetActiveHoliday() or nil
        if active == milestoneDef.holidayId then
            return 1, 1
        end
        if ns.Store and ns.Store.IsMilestoneUnlocked and ns.Store.IsMilestoneUnlocked(milestoneDef.id) then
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
        local rewardName = milestoneDef.cosmetic and milestoneDef.cosmetic.name or milestoneDef.name
        ns.Store.AddLog(
            pet,
            "milestone",
            "Earned Milestone: " .. milestoneDef.name .. "!",
            "Unlocked " .. rewardName .. " in Wardrobe",
            ts
        )
        if newlyForAccount then
            ns.Print(
                "Milestone unlocked: |cffffd233" .. milestoneDef.name .. "|r! "
                    .. rewardName .. " is now available in your Wardrobe."
            )
            if ns.Sound then
                ns.Sound.Play("fanfare", { milestone = true, now = ts })
            end
        else
            ns.Print(pet.name .. " also earned the |cffffd233" .. milestoneDef.name .. "|r milestone!")
        end
        if ns.Events then
            ns.Events.Emit("OnMilestoneUnlocked", pet, milestoneDef, newlyForAccount, ts)
        end
        if ns.WardrobeUI and ns.WardrobeUI.IsShown and ns.WardrobeUI.IsShown() then
            ns.WardrobeUI.Refresh()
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

    E.On("OnCrafting", function(pet, _, _, ts)
        bumpAndCheck(pet, "crafts", 1, ts)
    end)

    E.On("OnGathering", function(pet, _, _, ts)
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
end
