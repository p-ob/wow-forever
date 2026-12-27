---@type string, AzerotchiNS
local _, ns = ...

---Centralized string-constant tables for Azerotchi (#412).
---Each table is annotated with `---@enum` so LuaLS enforces a fixed set of keys
---and flags misspelled constant accesses via `undefined-field`, while keeping
---underlying values as plain strings for human-readable SavedVariables.
---@class AzerotchiConstants
local C = {}
ns.C = C

---Internal Events bus names (`ns.Events.On` / `ns.Events.Emit`).
---@enum AzerotchiEventConst
C.EVENT = {
    ON_ACTIVE_PET_CHANGED = "OnActivePetChanged",
    ON_ANNOYED = "OnAnnoyed",
    ON_BACKDROP_DISCOVERED = "OnBackdropDiscovered",
    ON_BOSS_KILL = "OnBossKill",
    ON_CAMPFIRE = "OnCampfire",
    ON_CAMPFIRE_WARM_EGG = "OnCampfireWarmEgg",
    ON_CARE = "OnCare",
    ON_CARE_BLOCKED = "OnCareBlocked",
    ON_CLEAR_REACTION = "OnClearReaction",
    ON_COMBAT_END = "OnCombatEnd",
    ON_COMBAT_START = "OnCombatStart",
    ON_COSMETIC_CHANGED = "OnCosmeticChanged",
    ON_CRAFT_COMPLETE = "OnCraftComplete",
    ON_CRAFTING = "OnCrafting",
    ON_DANCE = "OnDance",
    ON_DEATH = "OnDeath",
    ON_DRINKING = "OnDrinking",
    ON_DUNGEON_CLEAR = "OnDungeonClear",
    ON_EATING = "OnEating",
    ON_FALLING = "OnFalling",
    ON_FISH_CAUGHT = "OnFishCaught",
    ON_FLIGHT_START = "OnFlightStart",
    ON_GATHER_COMPLETE = "OnGatherComplete",
    ON_GATHERING = "OnGathering",
    ON_GLIDING = "OnGliding",
    ON_HEARTHSTONE = "OnHearthstone",
    ON_HOLIDAY_ACTIVE = "OnHolidayActive",
    ON_LANDING = "OnLanding",
    ON_LEVEL_UP = "OnLevelUp",
    ON_MILESTONE_UNLOCKED = "OnMilestoneUnlocked",
    ON_PEER_MESSAGE = "OnPeerMessage",
    ON_PEER_PRESENCE = "OnPeerPresence",
    ON_PET_EVOLVED = "OnPetEvolved",
    ON_PET_HATCHED = "OnPetHatched",
    ON_PET_RELEASED = "OnPetReleased",
    ON_PLAYDATE_COMPLETE = "OnPlaydateComplete",
    ON_QUEST_COMPLETE = "OnQuestComplete",
    ON_REACTION = "OnReaction",
    ON_RESURRECT = "OnResurrect",
    ON_ROAM_START = "OnRoamStart",
    ON_SICK_CHANGED = "OnSickChanged",
    ON_SLEEP = "OnSleep",
    ON_SOCIAL_BOOP_SENT = "OnSocialBoopSent",
    ON_SOCIAL_INTERACTION_RECEIVED = "OnSocialInteractionReceived",
    ON_SOCIAL_TREAT_SENT = "OnSocialTreatSent",
    ON_SWIM_START = "OnSwimStart",
    ON_TOY_PLAY_COMPLETE = "OnToyPlayComplete",
    ON_TRANSPORT_ZONE = "OnTransportZone",
    ON_WEATHER_OBSERVED = "OnWeatherObserved",
}

---Companion life stages.
---@enum AzerotchiStageConst
C.STAGE = {
    EGG = "egg",
    BABY = "baby",
    ADULT = "adult",
}

---Computed companion mood states.
---@enum AzerotchiMoodConst
C.MOOD = {
    GRUMPY = "grumpy",
    SLEEPY = "sleepy",
    HUNGRY = "hungry",
    HAPPY = "happy",
    CONTENT = "content",
}

---Manual care action identifiers.
---@enum AzerotchiCareConst
C.CARE = {
    FEED = "feed",
    PET = "pet",
    NAP = "nap",
}

---Reasons a manual care action can be blocked.
---@enum AzerotchiCareBlockConst
C.CARE_BLOCK = {
    EGG = "egg",
    ANNOYED = "annoyed",
    COOLDOWN = "cooldown",
    STUFFED = "stuffed",
    BUSY = "busy",
}

---Reasons shell care buttons are disabled.
---@enum AzerotchiCareDisabledReasonConst
C.CARE_DISABLED_REASON = {
    EGG = "egg",
    ROAMING = "roaming",
    DEAD = "dead",
    COMBAT = "combat",
    FLIGHT = "flight",
    BOAT = "boat",
    SWIMMING = "swimming",
    FALLING = "falling",
    TELEPORT = "teleport",
    CEREMONY = "ceremony",
}

---Reasons a roaming companion is returned to the shell.
---@enum AzerotchiContainReasonConst
C.CONTAIN_REASON = {
    MANUAL = "manual",
    COMBAT = "combat",
    AUTO = "auto",
    SWITCH = "switch",
    VISIT = "visit",
}

---Wardrobe / cosmetic equipment slots.
---@enum AzerotchiSlotConst
C.SLOT = {
    CASUAL = "casual",
    COMBAT = "combat",
    SHELL = "shell",
    ANY = "any",
}

---Pet Info Hub tab IDs.
---@enum AzerotchiHubTabConst
C.HUB_TAB = {
    WARDROBE = "wardrobe",
    SHELL = "shell",
    MILESTONES = "milestones",
    JOURNAL = "journal",
    PLAYMATES = "playmates",
}

---Milestone rarity tiers.
---@enum AzerotchiRarityConst
C.RARITY = {
    POOR = "poor",
    COMMON = "common",
    UNCOMMON = "uncommon",
    RARE = "rare",
    EPIC = "epic",
    LEGENDARY = "legendary",
}

---Milestone categories referenced across modules.
---@enum AzerotchiMilestoneCategoryConst
C.MILESTONE_CATEGORY = {
    BOSSES = "Bosses",
}

---Milestone IDs referenced across multiple modules.
---@enum AzerotchiMilestoneIdConst
C.MILESTONE_ID = {
    ALL_GROWN_UP = "all_grown_up",
    SALTY_SIDEKICK = "salty_sidekick",
    WORLD_EXPLORER = "world_explorer",
    DING_60 = "ding_60",
    FULL_MENAGERIE = "full_menagerie",
    MENAGERIE_KEEPER = "menagerie_keeper",
    BOSS_HOGGER = "boss_hogger",
    BOSS_COREHOUND = "boss_corehound",
    BOSS_ONYXIA = "boss_onyxia",
    BOSS_RAGNAROS = "boss_ragnaros",
    COMBAT_VANGUARD = "combat_vanguard",
    COMBAT_MENDER = "combat_mender",
    COMBAT_SCHOLAR = "combat_scholar",
    COMBAT_SHARPSHOOTER = "combat_sharpshooter",
    COMBAT_TWIN_BLADES = "combat_twin_blades",
    COMBAT_HEAVY_HITTER = "combat_heavy_hitter",
    PLAYDATE_BUDDY = "playdate_buddy",
    FIRELORD_ASCENDANT = "firelord_ascendant",
    SPARRING_PARTNER = "sparring_partner",
}

---Pet Journal log entry categories.
---@enum AzerotchiLogCategoryConst
C.LOG_CATEGORY = {
    MILESTONE = "milestone",
    MOOD = "mood",
    CARE = "care",
    WORLD = "world",
}

---Per-companion stat keys tracked in `pet.stats`.
---@enum AzerotchiStatConst
C.STAT = {
    QUESTS = "quests",
    NIGHT_QUESTS = "nightQuests",
    DUNGEONS = "dungeons",
    BOSSES = "bosses",
    FISH = "fish",
    CRAFTS = "crafts",
    GATHERS = "gathers",
    MEALS = "meals",
    NIGHT_MEALS = "nightMeals",
    CAMPFIRES = "campfires",
    SNACKS = "snacks",
    BOOPS = "boops",
    NAPS = "naps",
    STUFFED = "stuffed",
    ANNOYED = "annoyed",
    FALLS = "falls",
    GLIDES = "glides",
    DEATHS = "deaths",
    TRANSPORTS = "transports",
    ROAMS = "roams",
    TOASTY_HATCH = "toastyHatch",
    HEARTHS = "hearths",
    DANCES = "dances",
    JUMP_MIMICS = "jumpMimics",
    SLEEPS = "sleeps",
    MAILS = "mails",
    SHOPS = "shops",
    SWIMS = "swims",
    COMBATS = "combats",
    BOSS_HOGGER = "boss_hogger",
    BOSS_COREHOUND = "boss_corehound",
    BOSS_ONYXIA = "boss_onyxia",
    BOSS_RAGNAROS = "boss_ragnaros",
    BOSS_VANCLEEF = "boss_vancleef",
    BOSS_WHITEMANE = "boss_whitemane",
    BOSS_THERMAPLUGG = "boss_thermaplugg",
    BOSS_THAURISSAN = "boss_thaurissan",
    BOSS_RIVENDARE = "boss_rivendare",
    BOSS_HAKKAR = "boss_hakkar",
    BOSS_NEFARIAN = "boss_nefarian",
    BOSS_CTHUN = "boss_cthun",
    BOSS_KELTHUZAD = "boss_kelthuzad",
    COMBAT_TANK = "combat_tank",
    COMBAT_HEALER = "combat_healer",
    COMBAT_CASTER = "combat_caster",
    COMBAT_HUNTER = "combat_hunter",
    COMBAT_DUALWIELD = "combat_dualwield",
    COMBAT_TWOHAND = "combat_twohand",
    WEATHER_RAIN = "weather_rain",
    WEATHER_SNOW = "weather_snow",
    WEATHER_SANDSTORM = "weather_sandstorm",
    PLAYDATES = "playdates",
    SOCIAL_BOOPS_SENT = "socialBoopsSent",
    SOCIAL_TREATS_SENT = "socialTreatsSent",
    SOCIAL_CAMPFIRES = "socialCampfires",
    SOCIAL_CROSS_SPECIES = "socialCrossSpecies",
    SOCIAL_CHATS = "socialChats",
    SOCIAL_SNACKS = "socialSnacks",
    SOCIAL_DANCES = "socialDances",
    SOCIAL_RPS_PLAYED = "socialRpsPlayed",
    SOCIAL_RPS_WINS = "socialRpsWins",
    SOCIAL_TOYS = "socialToys",
    TOY_PLAYS = "toyPlays",
}
