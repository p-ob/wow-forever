---@type string, AzerotchiNS
local _, ns = ...

local C = ns.C
local EV = C.EVENT

---@type AzerotchiHooksModule
---@diagnostic disable-next-line: missing-fields
local Hooks = {}
ns.Hooks = Hooks

-- Optional final-boss encounter IDs for walk-in Classic/Forever dungeons so manual
-- dungeon runs trigger the same full dungeon_clear finale as LFG_COMPLETION_REWARD.
---@type table<integer, boolean>
Hooks.FINAL_BOSS_ENCOUNTERS = {
    [438] = true,  -- Taragaman / Ragefire Chasm
    [590] = true,  -- Mutanus the Devourer (Wailing Caverns)
    [1081] = true, -- Edwin VanCleef (Deadmines)
    [469] = true,  -- Archmage Arugal (Shadowfang Keep)
    [443] = true,  -- Aku'mai (Blackfathom Deeps)
    [422] = true,  -- Mekgineer Thermaplugg (Gnomeregan)
    [433] = true,  -- Charlga Razorflank (Razorfen Kraul)
    [449] = true,  -- High Inquisitor Whitemane (Scarlet Monastery Cathedral)
    [440] = true,  -- Amnennar the Coldbringer (Razorfen Downs)
    [554] = true,  -- Archaedas (Uldaman)
    [599] = true,  -- Chief Ukorz Sandscalp (Zul'Farrak)
    [429] = true,  -- Princess Theradras (Maraudon)
    [492] = true,  -- Shade of Eranikus (Sunken Temple)
    [238] = true,  -- Emperor Dagran Thaurissan (Blackrock Depths)
    [275] = true,  -- General Drakkisath (Upper Blackrock Spire)
    [368] = true,  -- Prince Tortheldrin (Dire Maul)
    [456] = true,  -- Baron Rivendare (Stratholme)
    [463] = true,  -- Darkmaster Gandling (Scholomance)
}

-- Visual trigger chances for common/repetitive events (milestone events always trigger 100%).
---@type table<string, number>
Hooks.TRIGGER_CHANCE = {
    fishing = 0.45,
    tradeskill = 0.35,
    swimming = 0.40,
    falling = 0.65,
    jump_mimic = 0.12,
}

-- Minimum continuous airborne duration (seconds) before an unprotected fall scares the pet.
-- Standard jumps last ~0.8s and steep downhill/mounted hops can reach ~1.8s, so >= 2.2s targets genuine fall-damage drops (#345).
Hooks.FALL_PANIC_MIN_SECONDS = 2.2
-- Continuous water immersion / exit grace thresholds so brief dips into puddles or canals
-- (e.g. Undercity ooze) don't instantly snap to the underwater backdrop.
Hooks.SWIM_ENTER_MIN_SECONDS = 1.5
Hooks.SWIM_EXIT_GRACE_SECONDS = 0.6
-- Dwell duration for subzone / resting doorway biome changes so stepping across thresholds doesn't flicker.
Hooks.BIOME_DWELL_SECONDS = 1.0
Hooks.MOVEMENT_POLL_INTERVAL = 0.25
-- Minimum display duration (seconds) for buff-backed mirrored reactions (eat/drink) so early cancels never flicker (#285).
Hooks.MIRROR_MIN_DURATION_SECONDS = 3.0
Hooks.REST_ANIM_COOLDOWN_SECONDS = 60
-- Minimum continuous campfire sit/rest duration (seconds) before granting Campfire Rested without Camp Benefits (#480).
Hooks.CAMPFIRE_REST_MIN_SECONDS = 60
-- Two-stage AFK progression: gentle waiting look-around, then cozy AFK nap, plus return greeting after longer breaks (#465).
Hooks.AFK_WAIT_DURATION_SECONDS = 45
Hooks.AFK_GREETING_MIN_SECONDS = 300
-- Repeated grounded player jumps occasionally trigger companion jump mimicking (#427).
Hooks.JUMP_MIMIC_THRESHOLD = 3
Hooks.JUMP_MIMIC_WINDOW_SECONDS = 4.0
Hooks.JUMP_MIMIC_COOLDOWN_SECONDS = 30.0
-- Minimum seconds between Epic/Legendary loot celebration reactions (#502).
Hooks.LOOT_CELEBRATE_COOLDOWN_SECONDS = 6.0

---@param chance number
---@return boolean
function Hooks.RollChance(chance)
    if chance >= 1 then
        return true
    end
    if chance <= 0 then
        return false
    end
    return math.random() <= chance
end

-- Canonical WoW emote tokens passed to DoEmote / C_ChatInfo.PerformEmote (locale-independent).
local DANCE_EMOTE_TOKENS = {
    DANCE = true,
}

local SLEEP_EMOTE_TOKENS = {
    SLEEP = true,
    LAYDOWN = true,
    LAY = true,
}

local THANKS_EMOTE_TOKENS = {
    THANK = true,
    THANKS = true,
    TY = true,
}

local WAVE_EMOTE_TOKENS = {
    WAVE = true,
    CHEER = true,
    GREET = true,
    BOW = true,
    SALUTE = true,
    HELLO = true,
    HI = true,
    WELCOME = true,
}

local AFFECTION_EMOTE_TOKENS = {
    PET = true,
    HUG = true,
    LOVE = true,
    CUDDLE = true,
    PAT = true,
    SNUGGLE = true,
    KISS = true,
}

local SICKNESS_DISPEL_TYPES = {
    Poison = true,
    Disease = true,
    Curse = true,
}

-- Canonical WoW: Forever spell ID tables sourced from docs/db2/SpellName.csv (wowf 1.60.1.71542).
-- Refresh via `.\scripts\query-spells.ps1 -Update` when new patches add buffs.

-- Live proximity / sitting campfire buffs that keep the pet seated by the fire.
local CAMPFIRE_PROXIMITY_SPELLS = {
    [7353] = true,    -- Cozy Fire
    [7358] = true,    -- Cozy Fire
    [1229736] = true, -- Campfire (Forever)
    [1229739] = true, -- Welcoming Campfire (Forever 60s sitting countdown)
    [1232234] = true, -- Cozy Fire (Forever)
    [1289723] = true, -- Welcoming Campfire (Forever)
}

-- Ambient campfire indicators that must NOT trigger campfire resting / Campfire Rested
-- (and must also bypass the name-matching fallback below).
local CAMPFIRE_IGNORED_SPELLS = {
    [1283391] = true, -- Campfire Nearby (Forever ambient smoke indicator, not resting at a fire)
}

-- Long-lived walk-away camp / bonfire buffs that grant Campfire Rested / Toasty Egg once
-- without locking the pet into the campfire scene.
local CAMPFIRE_TIMED_SPELLS = {
    [28803] = true,   -- Bonfire Superbuff (Midsummer)
    [29846] = true,   -- Fire Festival Fury (Midsummer)
    [1229741] = true, -- Camp Benefits (Forever, granted after Welcoming Campfire)
}

-- Food / Eating / Refreshment buffs (EffectAura=84 + named Food/Eating/Refreshment in wowf 1.60.1.71542).
local FOOD_SPELLS = {
    [433] = true,     -- Food
    [434] = true,     -- Food
    [435] = true,     -- Food
    [1127] = true,    -- Food
    [1129] = true,    -- Food
    [1131] = true,    -- Food
    [2639] = true,    -- Food
    [5004] = true,    -- Food
    [5005] = true,    -- Food
    [5006] = true,    -- Food
    [5007] = true,    -- Food
    [6410] = true,    -- Food
    [7737] = true,    -- Food
    [9177] = true,    -- Tigule's Strawberry Ice Cream
    [10256] = true,   -- Food
    [10257] = true,   -- Food
    [18124] = true,   -- Blessed Sunfruit
    [18229] = true,   -- Food
    [18230] = true,   -- Food
    [18231] = true,   -- Food
    [18232] = true,   -- Food
    [18233] = true,   -- Food
    [18234] = true,   -- Food
    [21149] = true,   -- Egg Nog
    [22731] = true,   -- Food
    [24005] = true,   -- Food
    [24707] = true,   -- Food
    [24800] = true,   -- Food
    [24869] = true,   -- Food
    [25660] = true,   -- Food
    [25695] = true,   -- Food
    [25697] = true,   -- Old Enriched Manna Biscuit
    [25700] = true,   -- Food
    [25702] = true,   -- Food
    [25886] = true,   -- Food
    [25888] = true,   -- Food
    [26030] = true,   -- Windblossom Berries
    [26260] = true,   -- Food
    [26401] = true,   -- Food
    [26472] = true,   -- Food
    [26474] = true,   -- Food
    [28616] = true,   -- Food
    [29008] = true,   -- Food
    [29041] = true,   -- Tasty Summer Treat
    [29073] = true,   -- Food
    [167152] = true,  -- Refreshment
    [446713] = true,  -- Food
    [470362] = true,  -- Food
    [470369] = true,  -- Food
    [1225769] = true, -- Food (Forever)
    [1225771] = true, -- Food (Forever)
    [1225772] = true, -- Food (Forever)
    [1225774] = true, -- Food (Forever)
    [1226808] = true, -- Food (Forever)
    [1269354] = true, -- Ketharas' Hyjal Stew (Forever)
    [1287151] = true, -- Eating (Forever)
    [1306672] = true, -- Sporebloom (Forever)
}

-- Drink / Beverage buffs (EffectAura=85 + named Drink in wowf 1.60.1.71542).
local DRINK_SPELLS = {
    [430] = true,     -- Drink
    [431] = true,     -- Drink
    [432] = true,     -- Drink
    [833] = true,     -- Green Tea
    [1133] = true,    -- Drink
    [1135] = true,    -- Drink
    [1137] = true,    -- Drink
    [8384] = true,    -- Pure Water
    [10250] = true,   -- Drink
    [18140] = true,   -- Blessed Sunfruit Juice
    [22734] = true,   -- Drink
    [23698] = true,   -- Alterac Spring Water
    [24355] = true,   -- Drink
    [25696] = true,   -- Drink
    [26261] = true,   -- Drink
    [26402] = true,   -- Drink
    [26473] = true,   -- Drink
    [26475] = true,   -- Drink
    [29007] = true,   -- Drink
    [29039] = true,   -- Fizzy Energy Drink
    [446714] = true,  -- Drink
    [468767] = true,  -- Drink
    [1330734] = true, -- Drink (Forever)
}

-- Canonical WoW: Forever hearthstone / recall spell IDs (docs/db2/SpellName.csv, wowf 1.60.1.71542).
local HEARTHSTONE_SPELLS = {
    [556] = true,     -- Astral Recall
    [8690] = true,    -- Hearthstone
    [39937] = true,   -- There's No Place Like Home
    [1235126] = true, -- Hearthstone of the Dawn (Forever)
    [1303762] = true, -- Hearthstone (Forever)
    [1312670] = true, -- Crumbling Hearthstone (Forever)
    [1315212] = true, -- Hearthstone (Forever)
}

-- Canonical WoW: Forever teleport & portal spell IDs (docs/db2/SpellName.csv, wowf 1.60.1.71542, #455).
local TELEPORT_SPELLS = {
    -- Mage Teleports
    [3561] = true,    -- Teleport: Stormwind
    [3562] = true,    -- Teleport: Ironforge
    [3563] = true,    -- Teleport: Undercity
    [3565] = true,    -- Teleport: Darnassus
    [3566] = true,    -- Teleport: Thunder Bluff
    [3567] = true,    -- Teleport: Orgrimmar
    [3577] = true,    -- Teleport: Undercity
    [27597] = true,   -- Teleport: Ironforge
    [27598] = true,   -- Teleport: Undercity
    [27600] = true,   -- Teleport: IF/UC
    [27601] = true,   -- Teleport: IF/UC
    [465789] = true,  -- Teleport: Elsewhen
    [1297659] = true, -- Teleport: Dalaran
    [1297660] = true, -- Teleport: Dalaran
    [1308652] = true, -- Teleport: Dalaran
    -- Mage Portals
    [10059] = true,   -- Portal: Stormwind
    [11416] = true,   -- Portal: Ironforge
    [11417] = true,   -- Portal: Orgrimmar
    [11418] = true,   -- Portal: Undercity
    [11419] = true,   -- Portal: Darnassus
    [11420] = true,   -- Portal: Thunder Bluff
    [28148] = true,   -- Portal: Karazhan
    [1232033] = true, -- Portal: Elsewhere
    [1269466] = true, -- Portal: Valanaar
    -- Druid
    [18960] = true,   -- Teleport: Moonglade
    [19027] = true,   -- Teleport: Moonglade
    -- Engineering Teleporters
    [23486] = true,   -- Dimensional Ripper - Everlook
    [23489] = true,   -- Ultrasafe Transporter - Gadgetzan
}

-- Slow-fall / glide / parachute buffs (EffectAura=105 + parachute/glider spells in wowf 1.60.1.71542).
local SLOW_FALL_SPELLS = {
    [130] = true,     -- Slow Fall (Mage)
    [1706] = true,    -- Levitate (Priest)
    [10729] = true,   -- Feather Fall
    [12438] = true,   -- Slow Fall
    [12616] = true,   -- Parachute Cloak
    [16593] = true,   -- Noggenfogger Elixir (slow fall)
    [24742] = true,   -- Magic Wings
    [24927] = true,   -- Hallow's End Candy
    [25851] = true,   -- Lightheaded
    [27986] = true,   -- Levitate
    [461329] = true,  -- Levitate
    [1251394] = true, -- Parachute (Forever)
    [1259416] = true, -- Walk on Air (Skyborne racial)
    [1266923] = true, -- SAF-T Disposable Parachute (Forever)
    [1266938] = true, -- Ultralight Goblin Glider (Forever)
    [1270422] = true, -- Levitate (Forever)
    [1271020] = true, -- Gliding on Air (Forever)
    [1292399] = true, -- Aviana's Blessing of the Feather (Forever)
    [1307411] = true, -- Lightheaded (Forever)
    [1308663] = true, -- Walk on Air (Forever)
    [1317675] = true, -- Slow Fall (Forever)
}

-- Minimal fallback patterns used only for unlisted future-patch slow-fall buffs.
local SLOW_FALL_FALLBACK_PATTERNS = {
    "slow fall",
    "levitate",
    "parachute",
    "glide",
    "walk on air",
    "feather fall",
}

-- Invulnerability / fall-immunity buffs in wowf 1.60.1.71542 that keep the player safe
-- from fall damage (suppresses scared falling panic without putting on aviator goggles).
local FALL_SAFE_SPELLS = {
    [498] = true,     -- Divine Protection
    [642] = true,     -- Divine Shield
    [1020] = true,    -- Divine Shield
    [1022] = true,    -- Blessing of Protection
    [5573] = true,    -- Divine Protection
    [5599] = true,    -- Blessing of Protection
    [10278] = true,   -- Blessing of Protection
    [11958] = true,   -- Ice Block
    [13007] = true,   -- Divine Protection
    [13874] = true,   -- Divine Shield
    [27619] = true,   -- Ice Block
    [442948] = true,  -- Blessing of Protection
    [458312] = true,  -- Divine Protection
    [458371] = true,  -- Divine Protection
    [1213300] = true, -- Divine Protection
}

local state = {
    inInstance = false,
    instanceKey = nil,
    instanceCleared = false,
    inCombat = false,
    isDead = false,
    deathFaintUntil = nil,
    isSick = false,
    sickLoggedByPet = {},
    isEating = false,
    isDrinking = false,
    mirrorReaction = nil,
    mirrorStartedAt = nil,
    mirrorHoldUntil = nil,
    pendingMirrorReaction = nil,
    openProfessionInfo = nil,
    craftReaction = nil,
    craftStartedAt = nil,
    craftHoldUntil = nil,
    craftSource = nil,
    craftCastGUID = nil,
    craftSpellID = nil,
    hearthCastGUID = nil,
    hearthSpellID = nil,
    isTeleporting = false,
    teleportIsChannel = false,
    teleportCastGUID = nil,
    teleportSpellID = nil,
    teleportArrivingUntil = nil,
    atCampfire = false,
    campfireSince = nil,
    campfireRestGrantedByPet = {},
    hadTimedCampfire = false,
    timedCampfireExp = nil,
    timedCampfireInstanceId = nil,
    pendingTimedCampfireSeed = false,
    isAFK = false,
    afkSince = nil,
    afkStage = nil,
    onTaxi = false,
    onBoat = false,
    onZeppelin = false,
    isGliding = false,
    hasSlowFallBuff = false,
    hasFallSafeBuff = false,
    fallingSince = nil,
    isFalling = false,
    isSwimming = false,
    isSubmerged = false,
    swimPendingSince = nil,
    swimLeftSince = nil,
    isStealthed = false,
    isHearthing = false,
    isDancing = false,
    isSleeping = false,
    wasResting = false,
    lastRestAnimAt = -999,
    combatLoadout = "combat_twohand",
    currentMapBiome = "forest",
    biomeInitialized = false,
    pendingBiome = nil,
    pendingBiomeSince = nil,
    activePersistent = nil,
    lastEatAt = 0,
    lastDrinkAt = 0,
    lastCampfireAt = 0,
    lastTownAt = 0,
    lastXpAt = 0,
    lastMoveAt = 0,
    lastFallAt = 0,
    pollAccum = 0,
    lastEmoteAt = 0,
    lastEmoteToken = nil,
    lastEmoteTokenMonoAt = -999,
    lastLootAt = 0,
    lastEpicLootAt = -999,
    lastTradeskillAt = 0,
    registered = false,
    moveTicker = nil,
    jumpTimestamps = {},
    lastJumpMimicAt = -999,
}

local Safe = POBCore.Safe

---@param v any
---@return boolean
local function isSecret(v)
    return Safe.IsSecret(v)
end

---@return boolean
local function areAurasSecret()
    if type(InCombatLockdown) == "function" and InCombatLockdown() == true then
        return true
    end
    if type(C_Secrets) == "table" and type(C_Secrets.ShouldAurasBeSecret) == "function" then
        local ok, sec = pcall(C_Secrets.ShouldAurasBeSecret)
        if ok and sec == true then
            return true
        end
    end
    return false
end

---@return string?
local function getPlayerFaction()
    if type(UnitFactionGroup) == "function" then
        local f = UnitFactionGroup("player")
        if not isSecret(f) and type(f) == "string" then
            return f
        end
    end
    return nil
end

---@param lowerName string
---@return boolean
local function isSlowFallFallbackName(lowerName)
    for i = 1, #SLOW_FALL_FALLBACK_PATTERNS do
        if string.find(lowerName, SLOW_FALL_FALLBACK_PATTERNS[i], 1, true) then
            return true
        end
    end
    return false
end

---@param fallNowOverride? number
---@return number
local function getFallClock(fallNowOverride)
    if type(fallNowOverride) == "number" then
        return fallNowOverride
    end
    if type(GetTime) == "function" then
        return GetTime()
    end
    return ns.Store.Now()
end

---@return boolean
local function isEngineGliding()
    if type(C_PlayerInfo) == "table" and type(C_PlayerInfo.GetGlidingInfo) == "function" then
        local ok, gliding = pcall(C_PlayerInfo.GetGlidingInfo)
        if ok and not isSecret(gliding) and gliding == true then
            return true
        end
    end
    return false
end

---@return boolean
local function isPlayerDeadOrGhost()
    if type(UnitIsDeadOrGhost) == "function" then
        return UnitIsDeadOrGhost("player") == true
    end
    return false
end

---@return boolean?
local function readPlayerAFK()
    if type(UnitIsAFK) ~= "function" then
        return nil
    end
    return Safe.TryBool(UnitIsAFK, "player")
end

---@return string?
local function getCurrentInstanceKey()
    if type(GetInstanceInfo) == "function" then
        local ok, instName, instType, _, _, _, _, _, instanceID = pcall(GetInstanceInfo)
        if ok and not isSecret(instName) and not isSecret(instanceID) then
            if type(instanceID) == "number" and instanceID > 0 then
                return tostring(instanceID) .. ":" .. tostring(instType or "")
            elseif type(instName) == "string" and instName ~= "" then
                return instName .. ":" .. tostring(instType or "")
            end
        end
    end
    if type(GetRealZoneText) == "function" then
        local z = GetRealZoneText()
        if not isSecret(z) and type(z) == "string" and z ~= "" then
            return z
        end
    end
    return nil
end

---@param reactionId AzerotchiReactionId
---@param durationOverride? number
---@param soundOpts? table
local function triggerVisual(reactionId, durationOverride, soundOpts)
    if ns.Events then
        ns.Events.Emit(EV.ON_REACTION, reactionId, durationOverride, soundOpts)
    end
    if Hooks.OnReaction then
        Hooks.OnReaction(reactionId, durationOverride)
    end
end

---@param expectedReaction AzerotchiReactionId
---@param persistentOnly? boolean
local function clearVisualIf(expectedReaction, persistentOnly)
    if ns.Events then
        ns.Events.Emit(EV.ON_CLEAR_REACTION, expectedReaction, persistentOnly)
    end
end

---@param amount number
---@param now? number
local function awardGrowth(amount, now)
    local pet = ns.Store.GetActivePet()
    if not pet then
        return
    end
    local ts = now or ns.Store.Now()
    local res = ns.Sim.AddGrowthXP(pet, amount, ts)
    if ns.OnPetUpdated then
        ns.OnPetUpdated(pet, res)
    end
end

---@param delta number
local function adjustMood(delta)
    local pet = ns.Store.GetActivePet()
    if not pet then
        return
    end
    local fromMood = ns.Sim.GetMoodState(pet)
    local wasGrumpy = pet.isGrumpy == true
    pet.mood = ns.Sim.Clamp(pet.mood + delta, 0, 100)
    if ns.RecordMoodTransition then
        ns.RecordMoodTransition(pet, fromMood, wasGrumpy)
    end
    if ns.OnPetUpdated then
        ns.OnPetUpdated(pet, nil)
    end
end

---Determines the appropriate contained screen backdrop for the player's current location (secret-safe, map-aware).
---@param zoneText? string
---@param resting? boolean
---@param inInstance? boolean
---@param uiMapID? number
---@param subZoneText? string
---@param isIndoors? boolean
---@return AzerotchiBackdropId
function Hooks.ResolveBackdrop(zoneText, resting, inInstance, uiMapID, subZoneText, isIndoors)
    return ns.Biomes.ResolveBackdrop(zoneText, resting, inInstance, uiMapID, subZoneText, isIndoors)
end

---Retries first-time backdrop discovery for the cached current biome when an active companion is present.
---@param now? number
---@return boolean
function Hooks.CheckCurrentBiomeDiscovery(now)
    local biome = state.currentMapBiome
    if not biome then
        return false
    end
    local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
    if not pet or not ns.Store.DiscoverBackdrop then
        return false
    end
    local ts = now or ns.Store.Now()
    if ns.Store.DiscoverBackdrop(biome, ts) then
        local info = ns.Assets and ns.Assets.GetBackdropInfo and ns.Assets.GetBackdropInfo(biome)
        awardGrowth(15, ts)
        triggerVisual("happy", 3.5)
        if ns.Events then
            ns.Events.Emit(EV.ON_BACKDROP_DISCOVERED, pet, biome, info, ts)
        end
        return true
    end
    return false
end

---Applies either the player's pinned backdrop or the live current-map biome to ShellUI.
---@return AzerotchiBackdropId
function Hooks.ApplyEffectiveBackdrop()
    local mode = (ns.Store and ns.Store.GetBackdropMode) and ns.Store.GetBackdropMode() or "auto"
    local effective = (mode ~= "auto") and mode or (state.currentMapBiome or "forest")
    if ns.ShellUI then
        ns.ShellUI.SetBackdrop(effective)
    end
    if ns.BackdropUI and ns.BackdropUI.IsShown and ns.BackdropUI.IsShown() then
        ns.BackdropUI.Refresh()
    end
    return effective
end

---Matches Classic/Forever ship, sea, zeppelin, and tram subzones for travel reactions.
---@param subZone? string
---@param zone? string
---@return "boat"|"zeppelin"|nil
function Hooks.ResolveTransport(subZone, zone)
    return ns.Biomes.ResolveTransport(subZone, zone)
end

---Determines the companion's role- and gear-correlated combat outfit from player role, class, and equipped weapons.
---@param info? table
---@return AzerotchiReactionId
function Hooks.ResolveCombatLoadout(info)
    return ns.Loadout.Resolve(info)
end

---Inspects the player's current role, class, and equipped weapons (secret-safe) and caches the combat outfit.
---@return AzerotchiReactionId
function Hooks.RefreshCombatLoadout()
    state.combatLoadout = ns.Loadout.InspectPlayer()
    return state.combatLoadout
end

---Resolves a crafting profession reaction from recipe spellID, open profession info/name, or spell name (secret-safe, locale-independent).
---@param spellID? any
---@param profOverride? any
---@param spellNameOverride? any
---@return AzerotchiReactionId? reactionId
---@return string? label
---@return string? reason
function Hooks.ResolveProfessionCategory(spellID, profOverride, spellNameOverride)
    return ns.Professions.ResolveCrafting(spellID, profOverride, spellNameOverride)
end

---Resolves a gathering/harvesting reaction (Mining, Herbalism, Skinning) from spellID or spell name (secret-safe, locale-independent).
---@param spellID? any
---@param spellNameOverride? any
---@return AzerotchiReactionId? reactionId
---@return string? label
---@return string? reason
function Hooks.ResolveGatheringCategory(spellID, spellNameOverride)
    return ns.Professions.ResolveGathering(spellID, spellNameOverride)
end

---@return table?
local function readOpenProfessionInfo()
    return ns.Professions.ReadOpenProfessionInfo()
end

---@return AzerotchiReactionId
function Hooks.GetCombatLoadout()
    return state.combatLoadout or "combat_twohand"
end

---Returns the highest-priority active persistent world reaction so ShellUI/RoamUI stay in sync.
---@return AzerotchiReactionId?
function Hooks.GetPersistentReaction()
    local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
    local isEgg = (pet ~= nil and pet.stage == "egg")

    if state.isDead then
        return "death"
    end
    if (state.onTaxi or state.onZeppelin or state.isGliding) and not isEgg then
        return "flight"
    end
    if state.isSick then
        return "sick"
    end
    if state.inCombat and not isEgg then
        local combatChoice = (ns.Store and ns.Store.GetEquippedCombatCosmetic)
            and ns.Store.GetEquippedCombatCosmetic(pet)
            or "auto"
        if combatChoice == "none" then
            -- No battle gear configured for this companion
        elseif combatChoice == "auto" then
            local loadout = state.combatLoadout or "combat_twohand"
            local cDef = ns.Milestones and ns.Milestones.GetCombatByReaction and ns.Milestones.GetCombatByReaction(loadout) or nil
            if (not cDef) or (ns.Store and ns.Store.IsCosmeticUnlocked and ns.Store.IsCosmeticUnlocked(cDef.id)) then
                return loadout
            end
        else
            local cDef = ns.Milestones and ns.Milestones.GetCosmeticDef and ns.Milestones.GetCosmeticDef(combatChoice) or nil
            if cDef and cDef.combatReaction then
                return cDef.combatReaction
            elseif cDef then
                return state.combatLoadout or "combat_twohand"
            end
        end
    end
    if state.onBoat and not isEgg then
        return "boat"
    end
    if state.isSwimming and not isEgg then
        return "swimming"
    end
    if state.craftReaction and not isEgg and not state.inCombat then
        return state.craftReaction
    end
    if state.mirrorReaction and not isEgg then
        return state.mirrorReaction
    end
    if state.isDancing then
        return "dance"
    end
    if state.isSleeping and not isEgg then
        return "sleep_mirror"
    end
    if state.atCampfire then
        return "campfire"
    end
    if state.isStealthed and not isEgg then
        return "stealth"
    end
    if state.isAFK and not isEgg and not state.inCombat then
        return (state.afkStage == "nap") and "afk_nap" or "afk_wait"
    end
    return nil
end

---@return AzerotchiCareDisabledReasonConst?
function Hooks.GetCareDisabledReason()
    local DR = C.CARE_DISABLED_REASON
    if state.isDead or isPlayerDeadOrGhost() then
        return DR.DEAD
    end
    if state.inCombat or (type(InCombatLockdown) == "function" and InCombatLockdown() == true) then
        return DR.COMBAT
    end
    if state.onTaxi
        or state.onZeppelin
        or state.isGliding
        or (type(UnitOnTaxi) == "function" and UnitOnTaxi("player") == true)
        or (type(IsFlying) == "function" and IsFlying() == true)
    then
        return DR.FLIGHT
    end
    if state.onBoat then
        return DR.BOAT
    end
    if state.isSwimming then
        return DR.SWIMMING
    end
    if state.isFalling then
        return DR.FALLING
    end
    if state.isHearthing or state.isTeleporting then
        return DR.TELEPORT
    end
    return nil
end

---@return boolean
function Hooks.IsAtCampfire()
    return state.atCampfire == true
end

---@return boolean
function Hooks.IsAFK()
    return state.isAFK == true
end

---@return boolean
function Hooks.IsDead()
    return state.isDead == true or isPlayerDeadOrGhost()
end

---@return boolean
function Hooks.IsDancing()
    return state.isDancing == true
end

---@return boolean
function Hooks.IsSleeping()
    return state.isSleeping == true
end

---@param nowOverride? number
---@return boolean
function Hooks.IsDeathFaintExpired(nowOverride)
    if not state.deathFaintUntil then
        return false
    end
    return getFallClock(nowOverride) >= state.deathFaintUntil
end

local function syncPersistentVisual()
    local nextReaction = Hooks.GetPersistentReaction()
    if nextReaction == state.activePersistent then
        return
    end
    local prev = state.activePersistent
    state.activePersistent = nextReaction
    if prev then
        clearVisualIf(prev, true)
    end
    if nextReaction then
        triggerVisual(nextReaction, 0, { persistent = true })
    end
end

function Hooks.SyncPersistentReaction()
    syncPersistentVisual()
end

function Hooks.StopDancing()
    if state.isDancing then
        state.isDancing = false
        syncPersistentVisual()
    end
end

function Hooks.StopSleeping()
    if state.isSleeping then
        state.isSleeping = false
        syncPersistentVisual()
    end
end

---Updates player <AFK> state from PLAYER_FLAGS_CHANGED / polling (12.0 secret-safe, #465).
---@param _now? number
---@param monoNow? number
function Hooks.CheckPlayerAFK(_now, monoNow)
    local afk = readPlayerAFK()
    if afk == nil then
        return
    end
    local monoTs = getFallClock(monoNow)
    if afk then
        if not state.isAFK then
            state.isAFK = true
            state.afkSince = monoTs
            state.afkStage = "wait"
            syncPersistentVisual()
        elseif state.afkStage ~= "nap"
            and state.afkSince ~= nil
            and (monoTs - state.afkSince) >= Hooks.AFK_WAIT_DURATION_SECONDS
        then
            state.afkStage = "nap"
            syncPersistentVisual()
        end
    elseif state.isAFK then
        local elapsedAFK = state.afkSince and (monoTs - state.afkSince) or 0
        state.isAFK = false
        state.afkSince = nil
        state.afkStage = nil
        syncPersistentVisual()
        local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
        if elapsedAFK >= Hooks.AFK_GREETING_MIN_SECONDS
            and pet and pet.stage ~= "egg"
            and (not state.isDead) and (not Hooks.IsInCombat())
        then
            triggerVisual("wave", 3.0)
        end
    end
end

---@param pet AzerotchiPet
---@param ts number
---@param didSettleTick? boolean
local function grantCampfireRestedIfEligible(pet, ts, didSettleTick)
    if not pet or pet.stage == "egg" then
        return
    end
    if not didSettleTick then
        local tickRes = ns.Store.TickActivePet(ts)
        if ns.OnPetUpdated and tickRes then
            ns.OnPetUpdated(pet, tickRes)
        end
    end
    local alreadyRested = ns.Sim.GrantCampfireRested(pet, ts)
    if not alreadyRested then
        ns.Print(pet.name .. " warms up by the fire! Campfire Rested: 2x XP & slower decay for 20 min.")
        if ns.OnPetUpdated then
            ns.OnPetUpdated(pet, nil)
        end
    end
end

---@param opts? { immediate?: boolean, monoNow?: number }
function Hooks.UpdateInstanceAndZone(opts)
    local prevInInstance = state.inInstance
    local inInst = false
    if type(IsInInstance) == "function" then
        local ok, inst, instType = pcall(IsInInstance)
        if ok and inst == true and (instType == "party" or instType == "raid" or instType == "scenario" or instType == "pvp" or instType == "arena") then
            inInst = true
        end
    end

    local nextKey = inInst and getCurrentInstanceKey() or nil
    if inInst ~= state.inInstance or nextKey ~= state.instanceKey then
        state.inInstance = inInst
        state.instanceKey = nextKey
        state.instanceCleared = false
    end

    local resting = type(IsResting) == "function" and IsResting() == true
    local zoneText = nil
    if type(GetRealZoneText) == "function" then
        local z = GetRealZoneText()
        if not isSecret(z) and type(z) == "string" then
            zoneText = z
        end
    end
    local subZoneText = nil
    if type(GetSubZoneText) == "function" then
        local sz = GetSubZoneText()
        if not isSecret(sz) and type(sz) == "string" then
            subZoneText = sz
        end
    end

    local transport = Hooks.ResolveTransport(subZoneText, zoneText)
    local nextBoat = (transport == "boat")
    local nextZeppelin = (transport == "zeppelin")
    local enteredTransportZone = (nextBoat and not state.onBoat) or (nextZeppelin and not state.onZeppelin)
    state.onBoat = nextBoat
    state.onZeppelin = nextZeppelin
    if enteredTransportZone then
        local pet = ns.Store.GetActivePet()
        local loc = (subZoneText and subZoneText ~= "") and subZoneText or zoneText
        if pet and loc and loc ~= "" and ns.Events then
            ns.Events.Emit(EV.ON_TRANSPORT_ZONE, pet, loc, ns.Store.Now())
        end
    end
    syncPersistentVisual()

    local uiMapID = nil
    if type(C_Map) == "table" and type(C_Map.GetBestMapForUnit) == "function" then
        local okMap, mId = pcall(C_Map.GetBestMapForUnit, "player")
        if okMap and not isSecret(mId) and type(mId) == "number" then
            uiMapID = mId
        end
    end

    local isIndoors = (type(IsIndoors) == "function" and IsIndoors() == true)
    local biome = Hooks.ResolveBackdrop(zoneText, resting, state.inInstance, uiMapID, subZoneText, isIndoors)
    local optsTable = (type(opts) == "table") and opts or nil
    local immediate = (optsTable == nil)
        or (optsTable.immediate ~= false)
        or (not state.biomeInitialized)
        or (inInst ~= prevInInstance)
        or (biome == "dungeon")
    if immediate or biome == state.currentMapBiome then
        state.pendingBiome = nil
        state.pendingBiomeSince = nil
        state.biomeInitialized = true
        state.currentMapBiome = biome
        Hooks.CheckCurrentBiomeDiscovery()
        Hooks.ApplyEffectiveBackdrop()
    elseif state.pendingBiome ~= biome then
        state.pendingBiome = biome
        state.pendingBiomeSince = getFallClock(optsTable and optsTable.monoNow)
    end
    if ns.RoamUI then
        ns.RoamUI.OnInstanceStateChanged()
    end
end

---Returns true when the companion must remain strictly contained due to an active dungeon/instance.
---@return boolean
function Hooks.IsInstanceContainmentActive()
    return state.inInstance == true and state.instanceCleared ~= true
end

---@return boolean
function Hooks.IsInCombat()
    if state.inCombat == true then
        return true
    end
    if type(InCombatLockdown) == "function" and InCombatLockdown() == true then
        return true
    end
    return false
end

---@type table<number, string>
local ignoredAuraNameBySpellId = {}
local ignoredAuraCacheCount = 0

---Classifies whether a non-secret buff aura is a timed walk-away campfire buff (Camp Benefits / Bonfire).
---@param aura table
---@return boolean isTimed
---@return number exp
---@return number? instId
local function classifyTimedCampfireAura(aura)
    local rawSpellId = aura.spellId
    local safeSpellId = (not isSecret(rawSpellId) and type(rawSpellId) == "number") and rawSpellId or nil
    local isTimed = false

    if safeSpellId then
        if CAMPFIRE_IGNORED_SPELLS[safeSpellId] or CAMPFIRE_PROXIMITY_SPELLS[safeSpellId] then
            return false, 0, nil
        elseif CAMPFIRE_TIMED_SPELLS[safeSpellId] then
            isTimed = true
        end
    end

    if not isTimed then
        local name = aura.name
        if not isSecret(name) and type(name) == "string" then
            local lower = string.lower(name)
            if (string.find(lower, "cozy fire", 1, true)
                or string.find(lower, "campfire", 1, true)
                or string.find(lower, "bonfire", 1, true))
                and not string.find(lower, "campfire nearby", 1, true)
            then
                local dur = (not isSecret(aura.duration) and type(aura.duration) == "number") and aura.duration or 0
                local exp = (not isSecret(aura.expirationTime) and type(aura.expirationTime) == "number") and aura.expirationTime or 0
                local isSittingCountdown = string.find(lower, "welcoming campfire", 1, true) ~= nil and (dur == 0 or dur <= 90)
                if (not isSittingCountdown) and (dur > 0 or exp > 0) then
                    isTimed = true
                end
            end
        end
    end

    if not isTimed then
        return false, 0, nil
    end
    local exp = (not isSecret(aura.expirationTime) and type(aura.expirationTime) == "number") and aura.expirationTime or 0
    local instId = (not isSecret(aura.auraInstanceID) and type(aura.auraInstanceID) == "number") and aura.auraInstanceID or nil
    return true, exp, instId
end

---Passively snapshots any already-active timed campfire buff (e.g. Camp Benefits) on login, /reload,
---or loading screen so existing buffs do not falsely re-grant 20m Campfire Rested / Toasty Egg.
---@param forceSeed boolean
local function seedTimedCampfireState(forceSeed)
    if areAurasSecret() then
        if forceSeed then
            state.pendingTimedCampfireSeed = true
        end
        return
    end
    if type(C_UnitAuras) ~= "table" or type(C_UnitAuras.GetBuffDataByIndex) ~= "function" then
        return
    end

    local sawTimed = false
    ---@type number?
    local maxExp = nil
    ---@type number?
    local bestInstId = nil

    for i = 1, 40 do
        local aura = C_UnitAuras.GetBuffDataByIndex("player", i)
        if aura == nil then
            break
        end
        if not isSecret(aura) and type(aura) == "table" then
            local isTimed, exp, instId = classifyTimedCampfireAura(aura)
            if isTimed then
                sawTimed = true
                if maxExp == nil or exp > maxExp then
                    maxExp = exp
                    bestInstId = instId
                end
            end
        end
    end

    local shouldSeed = forceSeed or state.pendingTimedCampfireSeed
    state.pendingTimedCampfireSeed = false
    if shouldSeed then
        if sawTimed then
            state.hadTimedCampfire = true
            state.timedCampfireExp = maxExp
            state.timedCampfireInstanceId = bestInstId
        else
            state.hadTimedCampfire = false
            state.timedCampfireExp = nil
            state.timedCampfireInstanceId = nil
        end
    elseif state.hadTimedCampfire and sawTimed then
        -- Across a loading screen / zone transition, WoW may reassign auraInstanceID while keeping
        -- the same expirationTime; refresh the tracked ID so the next UNIT_AURA doesn't re-trigger.
        if maxExp ~= nil and state.timedCampfireExp ~= nil and maxExp > 0 and math.abs(maxExp - state.timedCampfireExp) <= 2 then
            state.timedCampfireExp = maxExp
            state.timedCampfireInstanceId = bestInstId
        end
    end
end

---Scans player buffs & debuffs out of combat (secret-safe) to mirror eating, drinking, and sickness.
---@param now? number
---@param monoNow? number
function Hooks.CheckPlayerAuras(now, monoNow)
    if areAurasSecret() then
        return
    end
    if type(C_UnitAuras) ~= "table" then
        return
    end
    local pet = ns.Store.GetActivePet()
    if not pet then
        return
    end

    local ts = now or ns.Store.Now()
    local monoTs = getFallClock(monoNow)
    local sawFood = false
    local sawDrink = false
    local sawProximityCampfire = false
    local sawTimedCampfire = false
    ---@type number?
    local timedCampfireExp = nil
    ---@type number?
    local timedCampfireInstanceId = nil
    local sawSlowFall = false
    local sawFallSafe = false
    local sawSick = false
    ---@type string?
    local sickDispel = nil

    if type(C_UnitAuras.GetBuffDataByIndex) == "function" then
        for i = 1, 40 do
            local aura = C_UnitAuras.GetBuffDataByIndex("player", i)
            if aura == nil then
                break
            end
            if not isSecret(aura) and type(aura) == "table" then
                local rawSpellId = aura.spellId
                local safeSpellId = (not isSecret(rawSpellId) and type(rawSpellId) == "number") and rawSpellId or nil
                local matchedById = false
                local campfireKind = nil -- "proximity" | "timed"

                if safeSpellId then
                    if CAMPFIRE_IGNORED_SPELLS[safeSpellId] then
                        matchedById = true
                    elseif CAMPFIRE_PROXIMITY_SPELLS[safeSpellId] then
                        campfireKind = "proximity"
                        matchedById = true
                    elseif CAMPFIRE_TIMED_SPELLS[safeSpellId] then
                        campfireKind = "timed"
                        matchedById = true
                    end
                    if FOOD_SPELLS[safeSpellId] then
                        sawFood = true
                        matchedById = true
                    end
                    if DRINK_SPELLS[safeSpellId] then
                        sawDrink = true
                        matchedById = true
                    end
                    if SLOW_FALL_SPELLS[safeSpellId] then
                        sawSlowFall = true
                        matchedById = true
                    end
                    if FALL_SAFE_SPELLS[safeSpellId] then
                        sawFallSafe = true
                        matchedById = true
                    end
                end

                -- Fallback to name matching only when the aura's spellId is not in our DB2 tables
                -- (e.g. brand-new content added before docs/db2/SpellName.csv is refreshed).
                if not matchedById then
                    local name = aura.name
                    if not isSecret(name) and type(name) == "string" then
                        if not (safeSpellId and ignoredAuraNameBySpellId[safeSpellId] == name) then
                            local matchedByName = false
                            local lower = string.lower(name)
                            if (string.find(lower, "cozy fire", 1, true)
                                or string.find(lower, "campfire", 1, true)
                                or string.find(lower, "bonfire", 1, true))
                                and not string.find(lower, "campfire nearby", 1, true)
                            then
                                matchedByName = true
                                local dur = (not isSecret(aura.duration) and type(aura.duration) == "number") and aura.duration or 0
                                local exp = (not isSecret(aura.expirationTime) and type(aura.expirationTime) == "number") and aura.expirationTime or 0
                                local isSittingCountdown = string.find(lower, "welcoming campfire", 1, true) ~= nil and (dur == 0 or dur <= 90)
                                if (not isSittingCountdown) and (dur > 0 or exp > 0) then
                                    campfireKind = "timed"
                                else
                                    campfireKind = "proximity"
                                end
                            elseif isSlowFallFallbackName(lower) then
                                matchedByName = true
                                sawSlowFall = true
                            elseif string.find(lower, "food", 1, true)
                                or string.find(lower, "eating", 1, true)
                                or string.find(lower, "refreshment", 1, true)
                            then
                                matchedByName = true
                                sawFood = true
                            elseif string.find(lower, "drink", 1, true) then
                                matchedByName = true
                                sawDrink = true
                            end
                            if (not matchedByName) and safeSpellId then
                                if ignoredAuraCacheCount >= 512 then
                                    ignoredAuraNameBySpellId = {}
                                    ignoredAuraCacheCount = 0
                                end
                                if ignoredAuraNameBySpellId[safeSpellId] == nil then
                                    ignoredAuraCacheCount = ignoredAuraCacheCount + 1
                                end
                                ignoredAuraNameBySpellId[safeSpellId] = name
                            end
                        end
                    end
                end

                if campfireKind == "timed" then
                    local exp = (not isSecret(aura.expirationTime) and type(aura.expirationTime) == "number") and aura.expirationTime or 0
                    local instId = (not isSecret(aura.auraInstanceID) and type(aura.auraInstanceID) == "number") and aura.auraInstanceID or nil
                    sawTimedCampfire = true
                    if timedCampfireExp == nil or exp > timedCampfireExp then
                        timedCampfireExp = exp
                        timedCampfireInstanceId = instId
                    end
                elseif campfireKind == "proximity" then
                    sawProximityCampfire = true
                end
            end
        end
    end

    if type(C_UnitAuras.GetDebuffDataByIndex) == "function" then
        for i = 1, 40 do
            local debuff = C_UnitAuras.GetDebuffDataByIndex("player", i)
            if debuff == nil then
                break
            end
            if not isSecret(debuff) and type(debuff) == "table" then
                local dispel = debuff.dispelName
                if not isSecret(dispel) and type(dispel) == "string" and SICKNESS_DISPEL_TYPES[dispel] then
                    sawSick = true
                    sickDispel = dispel
                    break
                end
            end
        end
    end

    local canFeed = sawFood and (ts - state.lastEatAt) >= 15
    local canDrink = sawDrink and (ts - state.lastDrinkAt) >= 15

    if canFeed or canDrink then
        -- Tick active pet first so elapsed decay/growth is never overwritten by Sim.Feed.
        local tickRes = ns.Store.TickActivePet(ts)
        if ns.OnPetUpdated and tickRes then
            ns.OnPetUpdated(pet, tickRes)
        end
    end

    local beforeEatMood = (canFeed or canDrink) and ns.Sim.GetMoodState(pet) or nil
    local beforeEatGrumpy = (canFeed or canDrink) and (pet.isGrumpy == true) or false

    if canFeed then
        state.lastEatAt = ts
        ns.Sim.Feed(pet, 18, ts)
        if ns.Events then
            ns.Events.Emit(EV.ON_EATING, pet, ts)
        end
    end

    if canDrink then
        state.lastDrinkAt = ts
        ns.Sim.Feed(pet, 12, ts)
        pet.energy = ns.Sim.Clamp(pet.energy + 8, 0, 100)
        if ns.Events then
            ns.Events.Emit(EV.ON_DRINKING, pet, ts)
        end
    end

    if canFeed or canDrink then
        if ns.RecordMoodTransition then
            ns.RecordMoodTransition(pet, beforeEatMood, beforeEatGrumpy, ts)
        end
        if ns.OnPetUpdated then
            ns.OnPetUpdated(pet, nil)
        end
    end

    -- Mirror Poison / Disease / Curse debuffs, Eating/Drinking duration, and Cozy Fire campfire rest persistently.
    local persistentChanged = false
    state.isEating = sawFood
    state.isDrinking = sawDrink
    local desiredMirror = sawFood and "eat" or (sawDrink and "drink" or nil)
    if desiredMirror then
        if not state.mirrorReaction then
            state.mirrorReaction = desiredMirror
            state.mirrorStartedAt = monoTs
            state.mirrorHoldUntil = nil
            state.pendingMirrorReaction = nil
            persistentChanged = true
        elseif state.mirrorReaction == desiredMirror then
            -- Player resumed or continued the same mirrored action: cancel any pending early-exit hold.
            state.mirrorHoldUntil = nil
            state.pendingMirrorReaction = nil
        else
            -- Switching between eat and drink: honor any remaining minimum hold before swapping scenes.
            local elapsedMirror = monoTs - (state.mirrorStartedAt or monoTs)
            if elapsedMirror >= Hooks.MIRROR_MIN_DURATION_SECONDS then
                state.mirrorReaction = desiredMirror
                state.mirrorStartedAt = monoTs
                state.mirrorHoldUntil = nil
                state.pendingMirrorReaction = nil
                persistentChanged = true
            else
                state.pendingMirrorReaction = desiredMirror
                state.mirrorHoldUntil = (state.mirrorStartedAt or monoTs) + Hooks.MIRROR_MIN_DURATION_SECONDS
            end
        end
    elseif state.mirrorReaction then
        state.pendingMirrorReaction = nil
        local elapsedMirror = monoTs - (state.mirrorStartedAt or monoTs)
        if elapsedMirror >= Hooks.MIRROR_MIN_DURATION_SECONDS then
            state.mirrorReaction = nil
            state.mirrorStartedAt = nil
            state.mirrorHoldUntil = nil
            persistentChanged = true
        elseif not state.mirrorHoldUntil then
            state.mirrorHoldUntil = (state.mirrorStartedAt or monoTs) + Hooks.MIRROR_MIN_DURATION_SECONDS
        end
    end
    if sawSick ~= state.isSick then
        state.isSick = sawSick
        persistentChanged = true
    end
    -- Track observed sickness per pet for journal entries so switching pets mid-debuff
    -- never logs an orphaned recovery on a different pet.
    local petWasSick = state.sickLoggedByPet[pet.id] == true
    if sawSick and not petWasSick then
        state.sickLoggedByPet[pet.id] = true
        if ns.Events then
            ns.Events.Emit(EV.ON_SICK_CHANGED, pet, true, sickDispel, ts)
        end
    elseif (not sawSick) and petWasSick then
        state.sickLoggedByPet[pet.id] = false
        if ns.Events then
            ns.Events.Emit(EV.ON_SICK_CHANGED, pet, false, nil, ts)
        end
    end
    local wasAtCampfire = state.atCampfire
    local timedCampfireTriggered = false
    if state.pendingTimedCampfireSeed then
        state.pendingTimedCampfireSeed = false
        if sawTimedCampfire then
            state.hadTimedCampfire = true
            state.timedCampfireExp = timedCampfireExp
            state.timedCampfireInstanceId = timedCampfireInstanceId
        else
            state.hadTimedCampfire = false
            state.timedCampfireExp = nil
            state.timedCampfireInstanceId = nil
        end
    elseif sawTimedCampfire then
        local expIncreased = (timedCampfireExp ~= nil and state.timedCampfireExp ~= nil and timedCampfireExp > (state.timedCampfireExp + 2))
        local sameExpiration = (timedCampfireExp ~= nil and state.timedCampfireExp ~= nil and timedCampfireExp > 0 and math.abs(timedCampfireExp - state.timedCampfireExp) <= 2)
        local instChanged = (not sameExpiration) and (timedCampfireInstanceId ~= nil and state.timedCampfireInstanceId ~= nil and timedCampfireInstanceId ~= state.timedCampfireInstanceId)
        if (not state.hadTimedCampfire) or expIncreased or instChanged then
            timedCampfireTriggered = true
        end
        state.hadTimedCampfire = true
        state.timedCampfireExp = timedCampfireExp
        state.timedCampfireInstanceId = timedCampfireInstanceId
    else
        state.hadTimedCampfire = false
        state.timedCampfireExp = nil
        state.timedCampfireInstanceId = nil
    end

    if sawProximityCampfire then
        if (not wasAtCampfire) or (state.campfireSince == nil) then
            state.campfireSince = monoTs
            state.campfireRestGrantedByPet = {}
        end
    else
        state.campfireSince = nil
        state.campfireRestGrantedByPet = {}
    end

    local proximityEntered = sawProximityCampfire and (not wasAtCampfire)
    local shouldWarmEgg = timedCampfireTriggered
        or proximityEntered
        or (sawProximityCampfire and pet.stage == "egg" and not ns.Sim.IsIncubating(pet, ts))
    -- Require the player to earn the campfire resting bonus (Camp Benefits / Bonfire buff or sustained 60s rest)
    -- before awarding Baby/Adult Campfire Rested 2x XP (#480).
    local campfireDwellReached = sawProximityCampfire
        and (state.campfireSince ~= nil)
        and ((monoTs - state.campfireSince) >= Hooks.CAMPFIRE_REST_MIN_SECONDS)
        and (not state.campfireRestGrantedByPet[pet.id])
    local shouldRestCompanion = timedCampfireTriggered or campfireDwellReached

    local didSettleTick = false
    if shouldWarmEgg and pet.stage == "egg" then
        -- Settle passive growth before applying/refreshing warmth so pre-campfire time isn't doubled.
        local tickRes = ns.Store.TickActivePet(ts)
        didSettleTick = true
        if ns.OnPetUpdated and tickRes then
            ns.OnPetUpdated(pet, tickRes)
        end
        if pet.stage == "egg" then
            local alreadyWarmed = ns.Sim.WarmEgg(pet, ts)
            if not alreadyWarmed then
                ns.Print(pet.name .. " feels nice and toasty by the fire! Hatch speed doubled for 20 min.")
                if ns.Events then
                    ns.Events.Emit(EV.ON_CAMPFIRE_WARM_EGG, pet, ts)
                end
                awardGrowth(10, ts)
            end
        end
    end
    if pet.stage ~= "egg" and shouldRestCompanion then
        -- Settle passive tick before granting Campfire Rested so pre-campfire time isn't retroactively boosted (#378).
        -- Checked independently after egg warming so a newly hatched Baby also receives Campfire Rested on Camp Benefits / Bonfires.
        grantCampfireRestedIfEligible(pet, ts, didSettleTick)
        if sawProximityCampfire or timedCampfireTriggered then
            state.campfireRestGrantedByPet[pet.id] = true
        end
    end

    if sawProximityCampfire ~= state.atCampfire then
        state.atCampfire = sawProximityCampfire
        persistentChanged = true
    end

    if proximityEntered or timedCampfireTriggered then
        if pet.stage ~= "egg" and ns.Events then
            ns.Events.Emit(EV.ON_CAMPFIRE, pet, ts)
        end
        if (ts - state.lastCampfireAt) >= 30 then
            state.lastCampfireAt = ts
            pet.energy = ns.Sim.Clamp(pet.energy + 6, 0, 100)
            if ns.OnPetUpdated then
                ns.OnPetUpdated(pet, nil)
            end
        end
        if timedCampfireTriggered and (not sawProximityCampfire) and (not state.inCombat) then
            triggerVisual("campfire", 8.0)
        end
    end
    if sawFallSafe ~= state.hasFallSafeBuff then
        state.hasFallSafeBuff = sawFallSafe
        if sawFallSafe then
            state.fallingSince = nil
            state.isFalling = false
            clearVisualIf("falling")
        end
    end
    if sawSlowFall ~= state.hasSlowFallBuff then
        state.hasSlowFallBuff = sawSlowFall
        local isFallingNow = (type(IsFalling) == "function" and IsFalling() == true)
        local nextGliding = (not state.onTaxi) and (isEngineGliding() or (isFallingNow and sawSlowFall))
        if nextGliding ~= state.isGliding then
            state.isGliding = nextGliding
            if nextGliding then
                state.fallingSince = nil
                state.isFalling = false
                clearVisualIf("falling")
            end
            if ns.Events then
                ns.Events.Emit(EV.ON_GLIDING, pet, nextGliding, ts)
            end
            persistentChanged = true
        end
    end
    if persistentChanged then
        syncPersistentVisual()
    end
end

---@param now? number
function Hooks.TriggerDungeonClear(now)
    if state.instanceCleared then
        return
    end
    local ts = now or ns.Store.Now()
    state.instanceCleared = true
    local instReason = "Completed a dungeon"
    if type(GetInstanceInfo) == "function" then
        local ok, instName = pcall(GetInstanceInfo)
        if ok and not isSecret(instName) and type(instName) == "string" and instName ~= "" then
            instReason = "Cleared " .. instName
        end
    end
    local pet = ns.Store.GetActivePet()
    adjustMood(20)
    awardGrowth(40, ts)
    triggerVisual("dungeon_clear", 6.0)
    if ns.Events then
        ns.Events.Emit(EV.ON_DUNGEON_CLEAR, pet, instReason, ts)
    end
    if Hooks.OnInstanceClear then
        Hooks.OnInstanceClear()
    end
end

---Handles canonical player emote tokens from DoEmote / C_ChatInfo.PerformEmote (locale-independent).
---@param emoteToken any
---@param now? number
function Hooks.HandleEmoteToken(emoteToken, now)
    if isSecret(emoteToken) or type(emoteToken) ~= "string" then
        return
    end
    local token = string.upper(string.match(emoteToken, "^%s*(.-)%s*$") or "")
    if token == "" then
        return
    end

    -- Deduplicate if DoEmote internally invokes C_ChatInfo.PerformEmote in the same frame.
    local monoTs = getFallClock(now)
    if state.lastEmoteToken == token and (monoTs - (state.lastEmoteTokenMonoAt or -999)) < 0.05 then
        return
    end
    state.lastEmoteToken = token
    state.lastEmoteTokenMonoAt = monoTs

    local ts = now or ns.Store.Now()
    local isDanceEmote = (DANCE_EMOTE_TOKENS[token] == true)
    local isSleepEmote = (SLEEP_EMOTE_TOKENS[token] == true)

    -- Any non-dance player emote (e.g. /sit, /sleep, /kneel, /wave) ends player dancing immediately.
    if state.isDancing and not isDanceEmote then
        Hooks.StopDancing()
    elseif isDanceEmote then
        -- Always sync persistent dance state even within the 2s reward/sound throttle (/dance -> /sit -> /dance).
        state.isDancing = true
        state.isSleeping = false
        syncPersistentVisual()
    end
    -- Mirror player /sleep persistently until they move, jump, cast, enter combat, or run another emote (#397).
    if state.isSleeping and not isSleepEmote then
        Hooks.StopSleeping()
    elseif isSleepEmote then
        state.isSleeping = true
        state.isDancing = false
        syncPersistentVisual()
    end

    if (ts - state.lastEmoteAt) < 2 then
        return
    end

    if THANKS_EMOTE_TOKENS[token] then
        state.lastEmoteAt = ts
        adjustMood(5)
        triggerVisual("thanks")
    elseif isDanceEmote then
        state.lastEmoteAt = ts
        adjustMood(6)
        local pet = ns.Store.GetActivePet()
        if pet and ns.Events then
            ns.Events.Emit(EV.ON_DANCE, pet, ts)
        end
        if (not pet or pet.stage ~= "egg") and ns.Sound and ns.Sound.PlayReaction then
            ns.Sound.PlayReaction("dance")
        end
    elseif isSleepEmote then
        state.lastEmoteAt = ts
        local pet = ns.Store.GetActivePet()
        if pet and ns.Events then
            ns.Events.Emit(EV.ON_SLEEP, pet, ts)
        end
    elseif WAVE_EMOTE_TOKENS[token] then
        state.lastEmoteAt = ts
        adjustMood(4)
        triggerVisual("wave")
    elseif AFFECTION_EMOTE_TOKENS[token] then
        state.lastEmoteAt = ts
        adjustMood(8)
        triggerVisual("pet_boop")
    end
end

Hooks.TRADESKILL_COOLDOWN_SECONDS = 8

---@param now? number
local function awardCraftCompletionXP(now)
    local ts = now or ns.Store.Now()
    if state.lastTradeskillAt > 0 and (ts - state.lastTradeskillAt) < Hooks.TRADESKILL_COOLDOWN_SECONDS then
        return
    end
    state.lastTradeskillAt = ts
    awardGrowth(6, ts)
    if (not state.craftReaction) and Hooks.RollChance(Hooks.TRIGGER_CHANCE.tradeskill) then
        triggerVisual("happy", 2.5)
    end
end

---Handles LOOT_OPENED using WoW's canonical IsFishingLoot() API instead of parsing chat item names.
---@param now? number
function Hooks.HandleLootOpened(now)
    if type(IsFishingLoot) ~= "function" then
        return
    end
    local ok, isFishing = pcall(IsFishingLoot)
    if (not ok) or isSecret(isFishing) or isFishing ~= true then
        return
    end
    local ts = now or ns.Store.Now()
    if (ts - state.lastLootAt) < 5 then
        return
    end
    state.lastLootAt = ts
    awardGrowth(8, ts)
    local pet = ns.Store.GetActivePet()
    if pet and ns.Events then
        ns.Events.Emit(EV.ON_FISH_CAUGHT, pet, ts)
    end
    if Hooks.RollChance(Hooks.TRIGGER_CHANCE.fishing) then
        triggerVisual("fishing")
    end
end

---Extracts an item hyperlink from `text` and resolves its WoW ItemQuality (4 = Epic, 5 = Legendary).
---Uses C_Item.GetItemInfo when cached, falling back to canonical hex (`|cffa335ee`/`|cffff8000`)
---and modern named-color (`|cnIQ4:`/`|cnIQ5:`) item-link rarity prefixes.
---@param itemLinkOrText any
---@return integer? quality
local function resolveLootItemQuality(itemLinkOrText)
    if isSecret(itemLinkOrText) or type(itemLinkOrText) ~= "string" or itemLinkOrText == "" then
        return nil
    end
    local link = itemLinkOrText:match("|cn[^:]+:|Hitem:[^|]+|h%[[^%]]+%]|h|r")
        or itemLinkOrText:match("|c%x+|Hitem:[^|]+|h%[[^%]]+%]|h|r")
        or itemLinkOrText:match("|Hitem:[^|]+|h")
    if not link then
        return nil
    end
    if type(C_Item) == "table" and type(C_Item.GetItemInfo) == "function" then
        local ok, _, _, quality = pcall(C_Item.GetItemInfo, link)
        if ok and not isSecret(quality) and type(quality) == "number" then
            return math.floor(quality)
        end
    end
    local namedIQ = link:match("^|cnIQ(%d+):|Hitem:")
    if namedIQ then
        return tonumber(namedIQ)
    end
    local colorHex = link:match("^|c[fF][fF](%x%x%x%x%x%x)|Hitem:")
    if colorHex then
        local lower = string.lower(colorHex)
        if lower == "a335ee" then
            return 4
        elseif lower == "ff8000" then
            return 5
        end
    end
    return nil
end

local SELF_LOOT_GLOBAL_NAMES = {
    "LOOT_ITEM_SELF",
    "LOOT_ITEM_SELF_MULTIPLE",
    "LOOT_ITEM_PUSHED_SELF",
    "LOOT_ITEM_PUSHED_SELF_MULTIPLE",
    "LOOT_ITEM_BONUS_ROLL_SELF",
    "LOOT_ITEM_BONUS_ROLL_SELF_MULTIPLE",
    "LOOT_ITEM_CREATED_SELF",
    "LOOT_ITEM_CREATED_SELF_MULTIPLE",
}

local ENGLISH_SELF_LOOT_PREFIXES = {
    "^You receive loot:",
    "^You receive item:",
    "^You create:",
}

---@type table<string, string>
local compiledLootPatterns = {}

---@param fmt string
---@return string
local function globalFmtToPattern(fmt)
    local cached = compiledLootPatterns[fmt]
    if cached then
        return cached
    end
    local escaped = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    -- Replace escaped %s / %d / %1$s / %2$d tokens with Lua captures
    escaped = escaped:gsub("%%%%%d+%$s", ".+")
    escaped = escaped:gsub("%%%%%d+%$d", "%%d+")
    escaped = escaped:gsub("%%%%s", ".+")
    escaped = escaped:gsub("%%%%d", "%%d+")
    local pattern = "^" .. escaped .. "$"
    compiledLootPatterns[fmt] = pattern
    return pattern
end

---@param text string
---@return boolean
local function matchesSelfLootTemplate(text)
    local checkedGlobal = false
    for i = 1, #SELF_LOOT_GLOBAL_NAMES do
        local fmt = _G[SELF_LOOT_GLOBAL_NAMES[i]]
        if not isSecret(fmt) and type(fmt) == "string" and fmt ~= "" then
            checkedGlobal = true
            if text:match(globalFmtToPattern(fmt)) then
                return true
            end
        end
    end
    if not checkedGlobal then
        for i = 1, #ENGLISH_SELF_LOOT_PREFIXES do
            if text:match(ENGLISH_SELF_LOOT_PREFIXES[i]) then
                return true
            end
        end
    end
    return false
end

---@param text any
---@param playerName any
---@param guid any
---@return boolean
local function isLocalPlayerLoot(text, playerName, guid)
    if not isSecret(guid) and type(guid) == "string" and guid ~= "" and type(UnitGUID) == "function" then
        local ok, myGuid = pcall(UnitGUID, "player")
        if ok and not isSecret(myGuid) and type(myGuid) == "string" and myGuid ~= "" then
            return guid == myGuid
        end
    end
    if not isSecret(playerName) and type(playerName) == "string" and playerName ~= "" then
        if POBCore and POBCore.Identity and type(POBCore.Identity.IsSelfOwnerKey) == "function" then
            return POBCore.Identity.IsSelfOwnerKey(playerName)
        end
        if type(UnitName) == "function" then
            local ok, myName = pcall(UnitName, "player")
            if ok and not isSecret(myName) and type(myName) == "string" and myName ~= "" then
                local short = playerName:match("^([^%-]+)") or playerName
                return short == myName
            end
        end
    end
    -- Empty sender/GUID fallback: match localized self-acquisition templates only
    if not isSecret(text) and type(text) == "string" and text ~= "" then
        return matchesSelfLootTemplate(text)
    end
    return false
end

---Triggers a non-verbal celebratory reaction when the local player acquires an Epic (4) or Legendary (5) item (#502).
---Purely atmospheric (0 Growth XP, 0 mood mutation, secret-safe, suppressed in combat/death/egg states).
---@param itemLinkOrText any
---@param now? number
---@return boolean triggered
---@return AzerotchiReactionId? reactionId
function Hooks.HandleLootItem(itemLinkOrText, now)
    local quality = resolveLootItemQuality(itemLinkOrText)
    if quality ~= 4 and quality ~= 5 then
        return false, nil
    end
    if state.inCombat or state.isDead then
        return false, nil
    end
    if type(InCombatLockdown) == "function" then
        local ok, locked = pcall(InCombatLockdown)
        if ok and not isSecret(locked) and locked == true then
            return false, nil
        end
    end
    local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
    if not pet or pet.stage == "egg" then
        return false, nil
    end
    local ts = now or ns.Store.Now()
    if (ts - state.lastEpicLootAt) < Hooks.LOOT_CELEBRATE_COOLDOWN_SECONDS then
        return false, nil
    end
    state.lastEpicLootAt = ts

    ---@type AzerotchiReactionId
    local reactionId = (quality >= 5) and "legendary_loot" or "epic_loot"
    triggerVisual(reactionId)
    if ns.Sound then
        if quality >= 5 then
            if ns.Sound.Play then
                ns.Sound.Play("legendary_loot", { cooldownKey = "legendary_loot" })
            end
            if ns.Sound.PlayVoice then
                ns.Sound.PlayVoice("happy", { paired = true, cooldownKey = "legendary_loot_voice", cooldownSec = 8 })
            end
        else
            if ns.Sound.PlayVoice then
                ns.Sound.PlayVoice("happy", { cooldownKey = "epic_loot" })
            end
        end
    end
    return true, reactionId
end

---Handles CHAT_MSG_LOOT for the local player, celebrating Epic/Legendary acquisitions (#502).
---@param text any
---@param playerName? any
---@param guid? any
---@param now? number
---@return boolean triggered
---@return AzerotchiReactionId? reactionId
function Hooks.HandleLootMessage(text, playerName, guid, now)
    if not isLocalPlayerLoot(text, playerName, guid) then
        return false, nil
    end
    return Hooks.HandleLootItem(text, now)
end

---Polls lightweight movement & travel flags (flight paths, swimming/diving, stealth, falling, mounting).
---Uses sub-second `GetTime()` for falling duration while retaining server time (`Store.Now()`) for growth & logging.
---@param now? number
---@param fallNow? number
function Hooks.PollMovement(now, fallNow)
    local fallTs = getFallClock(fallNow or now)
    if state.pendingBiome and state.pendingBiomeSince then
        if (fallTs - state.pendingBiomeSince) >= Hooks.BIOME_DWELL_SECONDS then
            state.currentMapBiome = state.pendingBiome
            state.biomeInitialized = true
            state.pendingBiome = nil
            state.pendingBiomeSince = nil
            Hooks.CheckCurrentBiomeDiscovery()
            Hooks.ApplyEffectiveBackdrop()
        end
    end

    local pet = ns.Store.GetActivePet()
    if not pet then
        return
    end
    local ts = now or ns.Store.Now()

    if state.craftHoldUntil and fallTs >= state.craftHoldUntil then
        state.craftReaction = nil
        state.craftStartedAt = nil
        state.craftHoldUntil = nil
        syncPersistentVisual()
    end
    if state.mirrorHoldUntil and fallTs >= state.mirrorHoldUntil then
        if state.pendingMirrorReaction then
            state.mirrorReaction = state.pendingMirrorReaction
            state.mirrorStartedAt = fallTs
            state.mirrorHoldUntil = nil
            state.pendingMirrorReaction = nil
        else
            state.mirrorReaction = nil
            state.mirrorStartedAt = nil
            state.mirrorHoldUntil = nil
        end
        syncPersistentVisual()
    end

    -- Award Campfire Rested after 60s of continuous campfire rest even if no follow-up aura event fires (#480).
    if state.atCampfire
        and (not state.inCombat)
        and (not state.isDead)
        and state.campfireSince ~= nil
        and (not state.campfireRestGrantedByPet[pet.id])
        and pet.stage ~= "egg"
        and (fallTs - state.campfireSince) >= Hooks.CAMPFIRE_REST_MIN_SECONDS
    then
        state.campfireRestGrantedByPet[pet.id] = true
        grantCampfireRestedIfEligible(pet, ts, false)
    end

    -- Advance two-stage AFK waiting -> cozy AFK nap after AFK_WAIT_DURATION_SECONDS (#465).
    if state.isAFK
        and state.afkStage ~= "nap"
        and state.afkSince ~= nil
        and (fallTs - state.afkSince) >= Hooks.AFK_WAIT_DURATION_SECONDS
    then
        state.afkStage = "nap"
        syncPersistentVisual()
    end

    local onTaxi = (type(UnitOnTaxi) == "function" and UnitOnTaxi("player") == true)
    local startedTaxi = onTaxi and not state.onTaxi
    local landedFromTaxi = state.onTaxi and not onTaxi
    local isFalling = (type(IsFalling) == "function" and IsFalling() == true)
    local isGliding = (not onTaxi) and (isEngineGliding() or (isFalling and state.hasSlowFallBuff))
    local landedFromGlide = state.isGliding and (not isGliding) and (not isFalling) and (not onTaxi)
    local rawSwimming = (type(IsSwimming) == "function" and IsSwimming() == true)
        or (type(IsSubmerged) == "function" and IsSubmerged() == true)
    local isSwimming = state.isSwimming
    if rawSwimming then
        state.swimLeftSince = nil
        if not state.isSwimming then
            if not state.swimPendingSince then
                state.swimPendingSince = fallTs
            end
            if (fallTs - state.swimPendingSince) >= Hooks.SWIM_ENTER_MIN_SECONDS then
                isSwimming = true
                state.swimPendingSince = nil
            end
        end
    else
        state.swimPendingSince = nil
        if state.isSwimming then
            if not state.swimLeftSince then
                state.swimLeftSince = fallTs
            end
            if (fallTs - state.swimLeftSince) >= Hooks.SWIM_EXIT_GRACE_SECONDS then
                isSwimming = false
                state.swimLeftSince = nil
            end
        end
    end
    local startedSwimming = isSwimming and not state.isSwimming
    local isStealthed = (not state.inCombat) and (type(IsStealthed) == "function" and IsStealthed() == true)

    local isFlying = (type(IsFlying) == "function" and IsFlying() == true)
    local isMounted = (type(IsMounted) == "function" and IsMounted() == true)
    local moveSpeed = (type(GetUnitSpeed) == "function") and GetUnitSpeed("player") or 0
    local isMoving = (not isSecret(moveSpeed) and type(moveSpeed) == "number" and moveSpeed > 0)
    local stoppedDance = false
    if state.isDancing and (isMoving or isFalling or rawSwimming or onTaxi or isGliding or isFlying or isMounted) then
        state.isDancing = false
        stoppedDance = true
    end
    local stoppedSleep = false
    if state.isSleeping and (isMoving or isFalling or rawSwimming or onTaxi or isGliding or isFlying or isMounted) then
        state.isSleeping = false
        stoppedSleep = true
    end

    local persistentChanged = (onTaxi ~= state.onTaxi)
        or (isGliding ~= state.isGliding)
        or (isSwimming ~= state.isSwimming)
        or (isStealthed ~= state.isStealthed)
        or stoppedDance
        or stoppedSleep

    local glideChanged = (isGliding ~= state.isGliding)
    state.onTaxi = onTaxi
    state.isGliding = isGliding
    state.isSwimming = isSwimming
    state.isStealthed = isStealthed

    if startedTaxi and ns.Events then
        ns.Events.Emit(EV.ON_FLIGHT_START, pet, ts)
    end
    if glideChanged and ns.Events then
        ns.Events.Emit(EV.ON_GLIDING, pet, isGliding, ts)
    end
    if startedSwimming and ns.Events then
        ns.Events.Emit(EV.ON_SWIM_START, pet, ts)
    end

    if persistentChanged then
        if isGliding then
            state.fallingSince = nil
            state.isFalling = false
            clearVisualIf("falling")
        end
        syncPersistentVisual()
        if (landedFromTaxi or landedFromGlide) and not state.isDead and not state.inCombat then
            triggerVisual("landing", 3.0)
            if ns.Events then
                ns.Events.Emit(EV.ON_LANDING, pet, landedFromTaxi, ts)
            end
        end
    end

    if isFalling and not onTaxi and not isGliding and not isFlying and not rawSwimming and not state.hasFallSafeBuff then
        if not state.fallingSince then
            state.fallingSince = fallTs
        end
        local nextFalling = (fallTs - state.fallingSince) >= Hooks.FALL_PANIC_MIN_SECONDS
        local fallingChanged = (nextFalling ~= state.isFalling)
        state.isFalling = nextFalling
        if nextFalling and (fallTs - state.lastFallAt) >= 4 then
            state.lastFallAt = fallTs
            if Hooks.RollChance(Hooks.TRIGGER_CHANCE.falling) then
                triggerVisual("falling", 2.0)
                if ns.Events then
                    ns.Events.Emit(EV.ON_FALLING, pet, ts)
                end
            end
        end
        if fallingChanged and ns.ShellUI and ns.ShellUI.Refresh then
            ns.ShellUI.Refresh()
        end
        return
    else
        local wasFalling = state.isFalling == true
        state.fallingSince = nil
        state.isFalling = false
        if wasFalling and ns.ShellUI and ns.ShellUI.Refresh then
            ns.ShellUI.Refresh()
        end
    end

    if ns.RoamUI then
        ns.RoamUI.CheckCalmTimer(ts)
    end
end

---@param event string
---@param arg1? any
---@param _arg2? any
---@param _arg3? any
---@param _arg4? any
---@param arg5? any
---@param ... any
function Hooks.HandleEvent(event, arg1, _arg2, _arg3, _arg4, arg5, ...)
    local now = ns.Store.Now()

    if event == "UNIT_AURA" then
        if arg1 == "player" then
            Hooks.CheckPlayerAuras(now)
        end
    elseif event == "PLAYER_FLAGS_CHANGED" then
        if arg1 == "player" or arg1 == nil then
            Hooks.CheckPlayerAFK(now)
        end
    elseif event == "PLAYER_DEAD" then
        state.isDead = true
        state.isDancing = false
        state.isSleeping = false
        state.atCampfire = false
        state.campfireSince = nil
        state.campfireRestGrantedByPet = {}
        state.isHearthing = false
        state.hearthCastGUID = nil
        state.hearthSpellID = nil
        if state.isTeleporting then
            state.isTeleporting = false
            state.teleportIsChannel = false
            state.teleportCastGUID = nil
            state.teleportSpellID = nil
            clearVisualIf("teleport")
        end
        state.teleportArrivingUntil = nil
        state.isEating = false
        state.isDrinking = false
        state.mirrorReaction = nil
        state.mirrorStartedAt = nil
        state.mirrorHoldUntil = nil
        state.pendingMirrorReaction = nil
        state.craftReaction = nil
        state.craftStartedAt = nil
        state.craftHoldUntil = nil
        state.craftSource = nil
        state.craftCastGUID = nil
        state.craftSpellID = nil
        local pet = ns.Store.GetActivePet()
        if pet then
            local tickRes = ns.Store.TickActivePet(now)
            if ns.Sim and ns.Sim.ClearTemporaryBuffs then
                ns.Sim.ClearTemporaryBuffs(pet, now)
            end
            if ns.OnPetUpdated then
                ns.OnPetUpdated(pet, tickRes)
            end
            if ns.Events then
                ns.Events.Emit(EV.ON_DEATH, pet, now)
            end
        end
        adjustMood(-8)
        syncPersistentVisual()
        -- Play the brief dramatic death/faint transition before settling into persistent Spirit form (#394).
        if pet and pet.stage ~= "egg" then
            state.deathFaintUntil = getFallClock() + 1.8
            triggerVisual("death_faint", 1.8)
        else
            state.deathFaintUntil = nil
        end
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        -- PLAYER_ALIVE also fires when releasing corpse as a ghost; verify player is truly alive.
        if state.isDead and not isPlayerDeadOrGhost() then
            state.isDead = false
            state.deathFaintUntil = nil
            clearVisualIf("death_faint")
            syncPersistentVisual()
            local pet = ns.Store.GetActivePet()
            if pet and ns.Events then
                ns.Events.Emit(EV.ON_RESURRECT, pet, now)
            end
            adjustMood(6)
            triggerVisual("wave", 3.0)
        end
    elseif event == "PLAYER_UPDATE_RESTING" then
        Hooks.RefreshCombatLoadout()
        Hooks.UpdateInstanceAndZone({ immediate = false })
        local isRestingNow = (type(IsResting) == "function" and IsResting() == true)
        local enteredRested = isRestingNow and not state.wasResting
        state.wasResting = isRestingNow
        if enteredRested and not state.inCombat then
            local pet = ns.Store.GetActivePet()
            if pet and pet.stage ~= "egg" and (now - state.lastRestAnimAt) >= Hooks.REST_ANIM_COOLDOWN_SECONDS then
                state.lastRestAnimAt = now
                triggerVisual("sleep", 4.0, { silent = true })
            end
        end
    elseif event == "PLAYER_STARTED_MOVING" then
        Hooks.StopDancing()
        Hooks.StopSleeping()
    elseif event == "ZONE_CHANGED"
        or event == "ZONE_CHANGED_INDOORS"
    then
        Hooks.RefreshCombatLoadout()
        Hooks.UpdateInstanceAndZone({ immediate = false })
    elseif event == "ZONE_CHANGED_NEW_AREA"
        or event == "PLAYER_ENTERING_WORLD"
    then
        if event == "PLAYER_ENTERING_WORLD" then
            state.isDancing = false
            state.isSleeping = false
            state.deathFaintUntil = nil
            state.isDead = isPlayerDeadOrGhost()
            seedTimedCampfireState(arg1 == true or _arg2 == true)
            if state.isTeleporting then
                state.isTeleporting = false
                state.teleportIsChannel = false
                state.teleportCastGUID = nil
                state.teleportSpellID = nil
                clearVisualIf("teleport")
            end
            syncPersistentVisual()
            if state.teleportArrivingUntil then
                local arriving = getFallClock() <= state.teleportArrivingUntil
                state.teleportArrivingUntil = nil
                if arriving and not state.isDead and not state.inCombat then
                    if ns.ShellUI and ns.ShellUI.PlayPortalEffect then
                        ns.ShellUI.PlayPortalEffect("in")
                    end
                    triggerVisual("wave", 2.5)
                end
            end
        end
        Hooks.RefreshCombatLoadout()
        Hooks.UpdateInstanceAndZone({ immediate = true })
    elseif event == "PLAYER_CONTROL_LOST"
        or event == "PLAYER_CONTROL_GAINED"
        or event == "PLAYER_IS_GLIDING_CHANGED"
    then
        Hooks.PollMovement()
    elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_DATA_SOURCE_CHANGED" then
        state.openProfessionInfo = readOpenProfessionInfo()
    elseif event == "TRADE_SKILL_CLOSE" then
        state.openProfessionInfo = nil
    elseif event == "TRADE_SKILL_CRAFT_BEGIN" then
        Hooks.StopDancing()
        Hooks.StopSleeping()
        local pet = ns.Store.GetActivePet()
        if not state.inCombat and (not pet or pet.stage ~= "egg") then
            local monoTs = getFallClock()
            local r, label, reason = Hooks.ResolveProfessionCategory(arg1, state.openProfessionInfo)
            if r then
                state.craftReaction = r
                state.craftStartedAt = monoTs
                state.craftHoldUntil = nil
                state.craftSource = "tradeskill"
                state.craftCastGUID = nil
                state.craftSpellID = (not isSecret(arg1) and type(arg1) == "number") and arg1 or nil
                syncPersistentVisual()
                if pet and ns.Events then
                    ns.Events.Emit(EV.ON_CRAFTING, pet, label or "Crafting", reason or "Helped at the workshop", now)
                end
            end
        end
    elseif event == "UPDATE_TRADESKILL_CAST_STOPPED" then
        if state.craftReaction then
            local monoTs = getFallClock()
            local elapsedCraft = monoTs - (state.craftStartedAt or monoTs)
            if elapsedCraft >= Hooks.MIRROR_MIN_DURATION_SECONDS then
                state.craftReaction = nil
                state.craftStartedAt = nil
                state.craftHoldUntil = nil
                state.craftSource = nil
                state.craftCastGUID = nil
                state.craftSpellID = nil
                syncPersistentVisual()
            else
                state.craftHoldUntil = (state.craftStartedAt or monoTs) + Hooks.MIRROR_MIN_DURATION_SECONDS
            end
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        if not isSecret(arg1) and arg1 == "player" then
            Hooks.StopDancing()
            Hooks.StopSleeping()
            if not isSecret(_arg3) and type(_arg3) == "number" and TELEPORT_SPELLS[_arg3] then
                local safeCastGUID = (not isSecret(_arg2) and type(_arg2) == "string") and _arg2 or nil
                state.isTeleporting = true
                state.teleportIsChannel = true
                state.teleportCastGUID = safeCastGUID
                state.teleportSpellID = _arg3
                triggerVisual("teleport", 0)
            end
        end
    elseif event == "UNIT_SPELLCAST_START" then
        if not isSecret(arg1) and arg1 == "player" then
            Hooks.StopDancing()
            Hooks.StopSleeping()
        end
        if not isSecret(arg1) and arg1 == "player" and not isSecret(_arg3) and type(_arg3) == "number" then
            local safeCastGUID = (not isSecret(_arg2) and type(_arg2) == "string") and _arg2 or nil
            if HEARTHSTONE_SPELLS[_arg3] then
                state.isHearthing = true
                state.hearthCastGUID = safeCastGUID
                state.hearthSpellID = _arg3
                triggerVisual("hearthstone", 10.0)
            elseif TELEPORT_SPELLS[_arg3] then
                state.isTeleporting = true
                state.teleportIsChannel = false
                state.teleportCastGUID = safeCastGUID
                state.teleportSpellID = _arg3
                triggerVisual("teleport", 0)
            elseif not state.inCombat then
                local isDisenchant = (_arg3 == ns.Professions.DISENCHANT_SPELL_ID)
                if not isDisenchant and type(C_Spell) == "table" and type(C_Spell.GetSpellInfo) == "function" then
                    local ok, info = pcall(C_Spell.GetSpellInfo, _arg3)
                    if ok and not isSecret(info) and type(info) == "table" and not isSecret(info.name) and type(info.name) == "string" then
                        isDisenchant = (string.find(string.lower(info.name), "disenchant", 1, true) ~= nil)
                    end
                end
                if isDisenchant then
                    local pet = ns.Store.GetActivePet()
                    if not pet or pet.stage ~= "egg" then
                        local monoTs = getFallClock()
                        state.craftReaction = "craft_enchant"
                        state.craftStartedAt = monoTs
                        state.craftHoldUntil = nil
                        state.craftSource = "spellcast"
                        state.craftCastGUID = safeCastGUID
                        state.craftSpellID = _arg3
                        syncPersistentVisual()
                        if pet and ns.Events then
                            ns.Events.Emit(EV.ON_CRAFTING, pet, "Disenchanting", "Unraveled arcane dust", now)
                        end
                    end
                else
                    local gr, glabel, greason = Hooks.ResolveGatheringCategory(_arg3)
                    if gr then
                        local pet = ns.Store.GetActivePet()
                        if not pet or pet.stage ~= "egg" then
                            local monoTs = getFallClock()
                            state.craftReaction = gr
                            state.craftStartedAt = monoTs
                            state.craftHoldUntil = nil
                            state.craftSource = "spellcast"
                            state.craftCastGUID = safeCastGUID
                            state.craftSpellID = _arg3
                            syncPersistentVisual()
                            if pet and ns.Events then
                                ns.Events.Emit(EV.ON_GATHERING, pet, glabel or "Gathering", greason or "Gathered resources", now)
                            end
                        end
                    end
                end
            end
        end
    elseif event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_CHANNEL_STOP" or event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not isSecret(arg1) and arg1 == "player" then
            if event == "UNIT_SPELLCAST_SUCCEEDED" then
                Hooks.StopDancing()
                Hooks.StopSleeping()
            end
            local safeCastGUID = (not isSecret(_arg2) and type(_arg2) == "string") and _arg2 or nil
            local safeSpellID = (not isSecret(_arg3) and type(_arg3) == "number") and _arg3 or nil
            if state.isTeleporting then
                -- For channeled teleports, UNIT_SPELLCAST_SUCCEEDED fires at channel start rather than completion.
                local ignoreChannelStartSuccess = state.teleportIsChannel and (event == "UNIT_SPELLCAST_SUCCEEDED")
                if not ignoreChannelStartSuccess then
                    local matchesTeleport = false
                    if state.teleportCastGUID ~= nil and safeCastGUID ~= nil then
                        matchesTeleport = (safeCastGUID == state.teleportCastGUID)
                    elseif state.teleportSpellID ~= nil and safeSpellID ~= nil then
                        matchesTeleport = (safeSpellID == state.teleportSpellID)
                    elseif state.teleportCastGUID == nil and state.teleportSpellID == nil then
                        matchesTeleport = true
                    end
                    if matchesTeleport then
                        local wasChannel = state.teleportIsChannel
                        state.isTeleporting = false
                        state.teleportIsChannel = false
                        state.teleportCastGUID = nil
                        state.teleportSpellID = nil
                        clearVisualIf("teleport")
                        local completed = (wasChannel and event == "UNIT_SPELLCAST_CHANNEL_STOP")
                            or ((not wasChannel) and event == "UNIT_SPELLCAST_SUCCEEDED")
                        if completed then
                            state.teleportArrivingUntil = getFallClock() + 15.0
                            if ns.ShellUI and ns.ShellUI.PlayPortalEffect then
                                ns.ShellUI.PlayPortalEffect("out")
                            end
                        end
                        local p = Hooks.GetPersistentReaction()
                        if p then
                            triggerVisual(p, 0, { persistent = true })
                        end
                    end
                end
            end
            if state.isHearthing then
                local matchesHearth = (state.hearthCastGUID == nil and state.hearthSpellID == nil)
                    or (state.hearthCastGUID ~= nil and safeCastGUID == state.hearthCastGUID)
                    or (state.hearthCastGUID == nil and state.hearthSpellID ~= nil and safeSpellID == state.hearthSpellID)
                if matchesHearth then
                    state.isHearthing = false
                    state.hearthCastGUID = nil
                    state.hearthSpellID = nil
                    clearVisualIf("hearthstone")
                    local p = Hooks.GetPersistentReaction()
                    if p then
                        triggerVisual(p, 0, { persistent = true })
                    end
                    if event == "UNIT_SPELLCAST_SUCCEEDED" then
                        local pet = ns.Store.GetActivePet()
                        if pet and ns.Events then
                            ns.Events.Emit(EV.ON_HEARTHSTONE, pet, now)
                        end
                    end
                end
            elseif event == "UNIT_SPELLCAST_SUCCEEDED" and safeSpellID and HEARTHSTONE_SPELLS[safeSpellID] then
                local pet = ns.Store.GetActivePet()
                if pet and ns.Events then
                    ns.Events.Emit(EV.ON_HEARTHSTONE, pet, now)
                end
            end
            if event == "UNIT_SPELLCAST_SUCCEEDED" then
                local completedCraft = false
                if state.craftReaction then
                    local pet = ns.Store.GetActivePet()
                    if state.craftSource == "tradeskill" then
                        local matchesTs = (state.craftSpellID == nil) or (safeSpellID == state.craftSpellID)
                        if matchesTs and (safeCastGUID == nil or safeCastGUID ~= state.lastCompletedCraftGUID) then
                            state.lastCompletedCraftGUID = safeCastGUID
                            completedCraft = true
                            if pet and ns.Events then
                                ns.Events.Emit(EV.ON_CRAFT_COMPLETE, pet, now)
                            end
                        end
                    elseif state.craftSource == "spellcast" then
                        local matchesSc = (state.craftCastGUID == nil and state.craftSpellID == nil)
                            or (state.craftCastGUID ~= nil and safeCastGUID == state.craftCastGUID)
                            or (state.craftCastGUID == nil and state.craftSpellID ~= nil and safeSpellID == state.craftSpellID)
                        if matchesSc and (safeCastGUID == nil or safeCastGUID ~= state.lastCompletedCraftGUID) then
                            state.lastCompletedCraftGUID = safeCastGUID
                            if state.craftReaction == "craft_enchant" then
                                completedCraft = true
                                if pet and ns.Events then
                                    ns.Events.Emit(EV.ON_CRAFT_COMPLETE, pet, now)
                                end
                            elseif string.sub(state.craftReaction, 1, 7) == "gather_" then
                                if pet and ns.Events then
                                    ns.Events.Emit(EV.ON_GATHER_COMPLETE, pet, now)
                                end
                            end
                        end
                    end
                elseif safeSpellID and (safeCastGUID == nil or safeCastGUID ~= state.lastCompletedCraftGUID) then
                    local cr = ns.Professions and ns.Professions.ResolveRecipeCrafting(safeSpellID) or nil
                    if cr then
                        state.lastCompletedCraftGUID = safeCastGUID
                        completedCraft = true
                        local pet = ns.Store.GetActivePet()
                        if pet and ns.Events then
                            ns.Events.Emit(EV.ON_CRAFT_COMPLETE, pet, now)
                        end
                    end
                end
                if completedCraft then
                    awardCraftCompletionXP(now)
                end
            end
            if state.craftReaction and state.craftSource == "spellcast" then
                local matchesCraft = (state.craftCastGUID == nil and state.craftSpellID == nil)
                    or (state.craftCastGUID ~= nil and safeCastGUID == state.craftCastGUID)
                    or (state.craftCastGUID == nil and state.craftSpellID ~= nil and safeSpellID == state.craftSpellID)
                if matchesCraft then
                    local monoTs = getFallClock()
                    local elapsedCraft = monoTs - (state.craftStartedAt or monoTs)
                    if elapsedCraft >= Hooks.MIRROR_MIN_DURATION_SECONDS then
                        state.craftReaction = nil
                        state.craftStartedAt = nil
                        state.craftHoldUntil = nil
                        state.craftSource = nil
                        state.craftCastGUID = nil
                        state.craftSpellID = nil
                        syncPersistentVisual()
                    else
                        state.craftHoldUntil = (state.craftStartedAt or monoTs) + Hooks.MIRROR_MIN_DURATION_SECONDS
                    end
                end
            end
        end
    elseif event == "MAIL_SHOW" then
        if not state.inCombat and (now - state.lastTownAt) >= 30 then
            state.lastTownAt = now
            triggerVisual("mail")
        end
    elseif event == "AUCTION_HOUSE_SHOW" or event == "MERCHANT_SHOW" then
        if not state.inCombat and (now - state.lastTownAt) >= 30 then
            state.lastTownAt = now
            triggerVisual("shopping")
        end
    elseif event == "QUEST_TURNED_IN" then
        local safeQuestId = (not isSecret(arg1) and type(arg1) == "number") and arg1 or nil
        local pet = ns.Store.GetActivePet()
        if pet and ns.Events then
            ns.Events.Emit(EV.ON_QUEST_COMPLETE, pet, now, safeQuestId)
        end
        adjustMood(10)
        awardGrowth(22, now)
        triggerVisual("quest_complete")
    elseif event == "PLAYER_LEVEL_UP" then
        local safeLevel = (not isSecret(arg1) and type(arg1) == "number") and arg1 or nil
        local pet = ns.Store.GetActivePet()
        if pet and ns.Events then
            ns.Events.Emit(EV.ON_LEVEL_UP, pet, safeLevel, now)
        end
        adjustMood(20)
        awardGrowth(45, now)
        triggerVisual("level_up")
    elseif event == "PLAYER_XP_UPDATE" then
        if arg1 == "player" and (now - state.lastXpAt) >= 15 then
            state.lastXpAt = now
            awardGrowth(4, now)
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        state.inCombat = true
        state.isDancing = false
        state.isSleeping = false
        state.atCampfire = false
        state.isStealthed = false
        state.isEating = false
        state.isDrinking = false
        state.mirrorReaction = nil
        state.mirrorStartedAt = nil
        state.mirrorHoldUntil = nil
        state.pendingMirrorReaction = nil
        state.craftReaction = nil
        state.craftStartedAt = nil
        state.craftHoldUntil = nil
        state.craftSource = nil
        state.craftCastGUID = nil
        state.craftSpellID = nil
        if state.isHearthing then
            state.isHearthing = false
            state.hearthCastGUID = nil
            state.hearthSpellID = nil
            clearVisualIf("hearthstone")
        end
        if state.isTeleporting then
            state.isTeleporting = false
            state.teleportIsChannel = false
            state.teleportCastGUID = nil
            state.teleportSpellID = nil
            clearVisualIf("teleport")
        end
        state.teleportArrivingUntil = nil
        state.campfireSince = nil
        state.campfireRestGrantedByPet = {}
        syncPersistentVisual()
        if ns.Events then
            ns.Events.Emit(EV.ON_COMBAT_START, now)
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        state.inCombat = false
        syncPersistentVisual()
        -- Rescan auras on combat exit so debuffs cleared during combat record sickness recovery.
        Hooks.CheckPlayerAuras(now)
        if ns.Events then
            ns.Events.Emit(EV.ON_COMBAT_END, now)
        end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "PLAYER_ROLES_ASSIGNED" then
        Hooks.RefreshCombatLoadout()
        if state.inCombat then
            syncPersistentVisual()
        end
    elseif event == "ENCOUNTER_START" then
        triggerVisual("boss_pull")
    elseif event == "ENCOUNTER_END" then
        local encounterID = arg1
        local encounterName = _arg2
        local success = arg5
        if (not isSecret(success)) and success == 1 then
            local safeEncounterId = (not isSecret(encounterID) and type(encounterID) == "number") and encounterID or nil
            local safeBossName = (not isSecret(encounterName) and type(encounterName) == "string" and encounterName ~= "")
                and encounterName
                or nil
            local pet = ns.Store.GetActivePet()
            if pet and ns.Events then
                ns.Events.Emit(EV.ON_BOSS_KILL, pet, safeBossName, now, safeEncounterId)
            end
            if safeEncounterId and Hooks.FINAL_BOSS_ENCOUNTERS[safeEncounterId] then
                Hooks.TriggerDungeonClear(now)
            else
                adjustMood(12)
                awardGrowth(25, now)
                triggerVisual("boss_kill")
            end
        end
    elseif event == "LFG_COMPLETION_REWARD" then
        Hooks.TriggerDungeonClear(now)
    elseif event == "LOOT_OPENED" then
        Hooks.HandleLootOpened(now)
    elseif event == "CHAT_MSG_LOOT" then
        local guid = select(7, ...)
        Hooks.HandleLootMessage(arg1, _arg2, guid, now)
    elseif event == "LOOT_ITEM_ROLL_WON" or event == "SHOW_LOOT_TOAST_LEGENDARY_LOOTED" then
        Hooks.HandleLootItem(arg1, now)
    elseif event == "DIEL_CYCLE_CHANGED" then
        if ns.Assets and ns.Assets.OnDielCycleChanged then
            ns.Assets.OnDielCycleChanged(arg1)
        end
        if ns.ShellUI then
            ns.ShellUI.Refresh()
        end
        if ns.WardrobeUI and ns.WardrobeUI.IsShown() then
            ns.WardrobeUI.Refresh()
        end
    elseif event == "WEATHER_CHANGED" then
        if ns.Environment and ns.Environment.GetWeatherState and ns.Events then
            local ws = ns.Environment.GetWeatherState()
            local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
            if pet and ws and (ws.kind == "rain" or ws.kind == "snow" or ws.kind == "sandstorm") then
                ns.Events.Emit(EV.ON_WEATHER_OBSERVED, pet, ws.kind, ns.Store.Now())
            end
        end
        if ns.ShellUI then
            ns.ShellUI.Refresh()
        end
        if ns.WardrobeUI and ns.WardrobeUI.IsShown() then
            ns.WardrobeUI.Refresh()
        end
    end
end

local HOOK_UNIT_EVENTS = {
    "UNIT_AURA",
    "PLAYER_FLAGS_CHANGED",
    "UNIT_SPELLCAST_START",
    "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_SUCCEEDED",
}

local HOOK_EVENTS = {
    "PLAYER_DEAD",
    "PLAYER_ALIVE",
    "PLAYER_UNGHOST",
    "PLAYER_UPDATE_RESTING",
    "DIEL_CYCLE_CHANGED",
    "WEATHER_CHANGED",
    "ZONE_CHANGED",
    "ZONE_CHANGED_INDOORS",
    "ZONE_CHANGED_NEW_AREA",
    "PLAYER_ENTERING_WORLD",
    "PLAYER_STARTED_MOVING",
    "PLAYER_CONTROL_LOST",
    "PLAYER_CONTROL_GAINED",
    "PLAYER_IS_GLIDING_CHANGED",
    "TRADE_SKILL_SHOW",
    "TRADE_SKILL_CLOSE",
    "TRADE_SKILL_DATA_SOURCE_CHANGED",
    "TRADE_SKILL_CRAFT_BEGIN",
    "UPDATE_TRADESKILL_CAST_STOPPED",
    "MAIL_SHOW",
    "AUCTION_HOUSE_SHOW",
    "MERCHANT_SHOW",
    "QUEST_TURNED_IN",
    "PLAYER_LEVEL_UP",
    "PLAYER_XP_UPDATE",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
    "PLAYER_EQUIPMENT_CHANGED",
    "PLAYER_ROLES_ASSIGNED",
    "ENCOUNTER_START",
    "ENCOUNTER_END",
    "LFG_COMPLETION_REWARD",
    "LOOT_OPENED",
    "CHAT_MSG_LOOT",
    "LOOT_ITEM_ROLL_WON",
    "SHOW_LOOT_TOAST_LEGENDARY_LOOTED",
}

---Resets the airborne fall timer when a jump input fires from a non-falling state (grounded/swimming/flying),
---and triggers companion jump mimicking when the player jumps repeatedly while grounded (#345, #427).
---Repeated Spacebar presses while already mid-fall (`IsFalling() == true`) are ignored so genuine cliff falls still trigger panic.
---@param now? number
function Hooks.OnJumpInput(now)
    Hooks.StopDancing()
    Hooks.StopSleeping()
    local isFalling = (type(IsFalling) == "function" and IsFalling() == true)
    if not isFalling then
        state.fallingSince = nil
    else
        return
    end

    -- Mimic repeated grounded player jumps out of combat (ignoring swimming, flying, taxi, dead/ghost) (#427).
    if Hooks.IsInCombat() or state.isDead then
        return
    end
    if type(UnitIsDeadOrGhost) == "function" and UnitIsDeadOrGhost("player") == true then
        return
    end
    if (type(IsSwimming) == "function" and IsSwimming() == true)
        or (type(IsSubmerged) == "function" and IsSubmerged() == true)
        or (type(IsFlying) == "function" and IsFlying() == true)
        or (type(UnitOnTaxi) == "function" and UnitOnTaxi("player") == true)
    then
        return
    end
    if not (ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet()) then
        return
    end

    local ts = getFallClock(now)
    local cutoff = ts - Hooks.JUMP_MIMIC_WINDOW_SECONDS
    local kept = {}
    for i = 1, #state.jumpTimestamps do
        if state.jumpTimestamps[i] >= cutoff then
            kept[#kept + 1] = state.jumpTimestamps[i]
        end
    end
    kept[#kept + 1] = ts
    state.jumpTimestamps = kept

    if #kept >= Hooks.JUMP_MIMIC_THRESHOLD then
        state.jumpTimestamps = {}
        if (ts - state.lastJumpMimicAt) >= Hooks.JUMP_MIMIC_COOLDOWN_SECONDS
            and Hooks.RollChance(Hooks.TRIGGER_CHANCE.jump_mimic)
        then
            state.lastJumpMimicAt = ts
            triggerVisual("jump_mimic")
        end
    end
end

---Frame-level movement stepper called from OnUpdate: resets `fallingSince` on the very
---first grounded, flying, or swimming frame so rapid back-to-back spacebar jumps never miss a short landing window,
---and drives periodic `Hooks.PollMovement` checks.
---@param dt number
---@param now? number
---@param fallNow? number
function Hooks.StepMovementFrame(dt, now, fallNow)
    if state.fallingSince or state.isFalling then
        local notFalling = (type(IsFalling) ~= "function" or IsFalling() ~= true)
        local flying = (type(IsFlying) == "function" and IsFlying() == true)
        local swimming = (type(IsSwimming) == "function" and IsSwimming() == true)
            or (type(IsSubmerged) == "function" and IsSubmerged() == true)
        if notFalling or flying or swimming then
            local wasFalling = state.isFalling == true
            state.fallingSince = nil
            state.isFalling = false
            if wasFalling and ns.ShellUI and ns.ShellUI.Refresh then
                ns.ShellUI.Refresh()
            end
        end
    end
    if state.craftHoldUntil then
        local monoTs = getFallClock(fallNow or now)
        if monoTs >= state.craftHoldUntil then
            state.craftReaction = nil
            state.craftStartedAt = nil
            state.craftHoldUntil = nil
            state.craftSource = nil
            state.craftCastGUID = nil
            state.craftSpellID = nil
            syncPersistentVisual()
        end
    end
    if state.activePersistent then
        local anim = ns.ShellUI and ns.ShellUI.GetAnimator and ns.ShellUI.GetAnimator() or nil
        if anim and anim.activeReaction == nil then
            syncPersistentVisual()
            if state.activePersistent then
                triggerVisual(state.activePersistent, 0, { persistent = true })
            end
        end
    end
    if state.mirrorHoldUntil then
        local monoTs = getFallClock(fallNow or now)
        if monoTs >= state.mirrorHoldUntil then
            if state.pendingMirrorReaction then
                state.mirrorReaction = state.pendingMirrorReaction
                state.mirrorStartedAt = monoTs
                state.mirrorHoldUntil = nil
                state.pendingMirrorReaction = nil
            else
                state.mirrorReaction = nil
                state.mirrorStartedAt = nil
                state.mirrorHoldUntil = nil
            end
            syncPersistentVisual()
        end
    end
    state.pollAccum = state.pollAccum + (dt or 0)
    if state.pollAccum >= Hooks.MOVEMENT_POLL_INTERVAL then
        state.pollAccum = 0
        Hooks.PollMovement(now, fallNow)
    end
end

local jumpHooked = false
local cancelEmoteHooked = false
local emoteHooked = false

function Hooks.Init()
    if state.registered then
        return
    end
    state.registered = true
    state.inCombat = (type(InCombatLockdown) == "function" and InCombatLockdown() == true)
    state.isDead = isPlayerDeadOrGhost()
    state.deathFaintUntil = nil
    state.wasResting = (type(IsResting) == "function" and IsResting() == true)

    if (not jumpHooked) and type(hooksecurefunc) == "function" and type(JumpOrAscendStart) == "function" then
        jumpHooked = true
        hooksecurefunc("JumpOrAscendStart", Hooks.OnJumpInput)
    end
    if (not cancelEmoteHooked) and type(hooksecurefunc) == "function" then
        cancelEmoteHooked = true
        local function onCancelEmote()
            Hooks.StopDancing()
            Hooks.StopSleeping()
        end
        if type(_G["CancelEmote"]) == "function" then
            hooksecurefunc("CancelEmote", onCancelEmote)
        end
        if type(C_ChatInfo) == "table" and type(C_ChatInfo.CancelEmote) == "function" then
            hooksecurefunc(C_ChatInfo, "CancelEmote", onCancelEmote)
        end
    end
    if (not emoteHooked) and type(hooksecurefunc) == "function" then
        emoteHooked = true
        local function onPerformEmote(emoteToken)
            Hooks.HandleEmoteToken(emoteToken)
        end
        if type(_G["DoEmote"]) == "function" then
            hooksecurefunc("DoEmote", onPerformEmote)
        end
        if type(C_ChatInfo) == "table" and type(C_ChatInfo.PerformEmote) == "function" then
            hooksecurefunc(C_ChatInfo, "PerformEmote", onPerformEmote)
        end
    end

    local f = CreateFrame("Frame")
    for i = 1, #HOOK_UNIT_EVENTS do
        if type(f.RegisterUnitEvent) == "function" then
            pcall(f.RegisterUnitEvent, f, HOOK_UNIT_EVENTS[i], "player")
        else
            pcall(f.RegisterEvent, f, HOOK_UNIT_EVENTS[i])
        end
    end
    for i = 1, #HOOK_EVENTS do
        pcall(f.RegisterEvent, f, HOOK_EVENTS[i])
    end
    f:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, a5, ...)
        Hooks.HandleEvent(event, a1, a2, a3, a4, a5, ...)
    end)
    f:SetScript("OnUpdate", function(_, dt)
        Hooks.StepMovementFrame(dt)
    end)

    Hooks.RefreshCombatLoadout()
    Hooks.UpdateInstanceAndZone()
    Hooks.CheckPlayerAFK()
    seedTimedCampfireState(true)
end

function Hooks.ResetStateForTest()
    state.inInstance = false
    state.instanceKey = nil
    state.instanceCleared = false
    state.inCombat = false
    state.isDead = false
    state.deathFaintUntil = nil
    state.isSick = false
    state.sickLoggedByPet = {}
    state.isEating = false
    state.isDrinking = false
    state.mirrorReaction = nil
    state.mirrorStartedAt = nil
    state.mirrorHoldUntil = nil
    state.pendingMirrorReaction = nil
    state.openProfessionInfo = nil
    state.craftReaction = nil
    state.craftStartedAt = nil
    state.craftHoldUntil = nil
    state.craftSource = nil
    state.craftCastGUID = nil
    state.craftSpellID = nil
    state.lastCompletedCraftGUID = nil
    state.hearthCastGUID = nil
    state.hearthSpellID = nil
    state.isTeleporting = false
    state.teleportIsChannel = false
    state.teleportCastGUID = nil
    state.teleportSpellID = nil
    state.teleportArrivingUntil = nil
    state.atCampfire = false
    state.campfireSince = nil
    state.campfireRestGrantedByPet = {}
    state.hadTimedCampfire = false
    state.timedCampfireExp = nil
    state.timedCampfireInstanceId = nil
    state.pendingTimedCampfireSeed = false
    state.isAFK = false
    state.afkSince = nil
    state.afkStage = nil
    state.onTaxi = false
    state.onBoat = false
    state.onZeppelin = false
    state.isGliding = false
    state.hasSlowFallBuff = false
    state.hasFallSafeBuff = false
    state.fallingSince = nil
    state.isFalling = false
    state.jumpTimestamps = {}
    state.lastJumpMimicAt = -999
    state.isSwimming = false
    state.isSubmerged = false
    state.swimPendingSince = nil
    state.swimLeftSince = nil
    state.isStealthed = false
    state.isHearthing = false
    state.isDancing = false
    state.isSleeping = false
    state.wasResting = false
    state.lastRestAnimAt = -999
    state.combatLoadout = "combat_twohand"
    state.currentMapBiome = "forest"
    state.biomeInitialized = false
    state.pendingBiome = nil
    state.pendingBiomeSince = nil
    state.activePersistent = nil
    state.lastEatAt = 0
    state.lastDrinkAt = 0
    state.lastCampfireAt = 0
    state.lastTownAt = 0
    state.lastXpAt = 0
    state.lastMoveAt = 0
    state.lastFallAt = 0
    state.pollAccum = 0
    state.lastEmoteAt = 0
    state.lastEmoteToken = nil
    state.lastEmoteTokenMonoAt = -999
    state.lastLootAt = 0
    state.lastEpicLootAt = -999
    state.lastTradeskillAt = 0
    state.registered = false
    state.moveTicker = nil
end
