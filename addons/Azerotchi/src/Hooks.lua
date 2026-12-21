---@type string, AzerotchiNS
local _, ns = ...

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
}

-- Minimum continuous airborne duration (seconds) before an unprotected fall scares the pet.
-- A standard WoW spacebar jump lasts ~0.8s, so >= 1.2s ignores town hops & steps while catching real falls.
Hooks.FALL_PANIC_MIN_SECONDS = 1.2
Hooks.MOVEMENT_POLL_INTERVAL = 0.25
-- Minimum display duration (seconds) for buff-backed mirrored reactions (eat/drink) so early cancels never flicker (#285).
Hooks.MIRROR_MIN_DURATION_SECONDS = 3.0
Hooks.REST_ANIM_COOLDOWN_SECONDS = 60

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

local SNOW_ZONE_PATTERNS = {
    "dun morogh",
    "ironforge",
    "winterspring",
    "alterac",
    "frostfire",
    "icecrown",
    "storm peaks",
    "dragonblight",
    "borean",
    "coldridge",
}

local DESERT_ZONE_PATTERNS = {
    "barrens",
    "durotar",
    "tanaris",
    "thousand needles",
    "badlands",
    "silithus",
    "orgrimmar",
    "desolace",
    "uldum",
}

local JUNGLE_ZONE_PATTERNS = {
    "stranglethorn",
    "un'goro",
    "ungoro",
    "feralas",
    "sholazar",
    "zangarmarsh",
    "zuldazar",
}

local SPOOKY_ZONE_PATTERNS = {
    "duskwood",
    "tirisfal",
    "undercity",
    "swamp of sorrows",
    "plaguelands",
    "deadwind",
    "felwood",
    "dustwallow",
    "silverpine",
    "shadowmoon",
}

local VOLCANIC_ZONE_PATTERNS = {
    "searing gorge",
    "burning steppes",
    "blackrock",
    "molten",
    "mount hyjal",
    "blasted lands",
}

local COASTAL_SUBZONE_PATTERNS = {
    "booty bay",
    "theramore",
    "ratchet",
    "menethil",
    "auberdine",
}

local COASTAL_ZONE_PATTERNS = {
    "westfall",
    "booty bay",
    "darkshore",
    "azshara",
    "wetlands",
    "theramore",
    "ratchet",
    "menethil",
    "auberdine",
}

-- Classic / Forever uiMapID -> biome backdrop lookup (locale-independent).
local UI_MAP_BIOMES = {
    [1426] = "snow",     -- Dun Morogh
    [1452] = "snow",     -- Winterspring
    [1416] = "snow",     -- Alterac Mountains
    [1455] = "snow",     -- Ironforge
    [1411] = "desert",   -- Durotar
    [1413] = "desert",   -- The Barrens
    [1441] = "desert",   -- Thousand Needles
    [1446] = "desert",   -- Tanaris
    [1418] = "desert",   -- Badlands
    [1451] = "desert",   -- Silithus
    [1443] = "desert",   -- Desolace
    [1454] = "desert",   -- Orgrimmar
    [1434] = "jungle",   -- Stranglethorn Vale
    [1449] = "jungle",   -- Un'Goro Crater
    [1444] = "jungle",   -- Feralas
    [1431] = "spooky",   -- Duskwood
    [1420] = "spooky",   -- Tirisfal Glades
    [1458] = "spooky",   -- Undercity
    [1435] = "spooky",   -- Swamp of Sorrows
    [1422] = "spooky",   -- Western Plaguelands
    [1423] = "spooky",   -- Eastern Plaguelands
    [1430] = "spooky",   -- Deadwind Pass
    [1448] = "spooky",   -- Felwood
    [1445] = "spooky",   -- Dustwallow Marsh
    [1421] = "spooky",   -- Silverpine Forest
    [1427] = "volcanic", -- Searing Gorge
    [1428] = "volcanic", -- Burning Steppes
    [1419] = "volcanic", -- Blasted Lands
    [1436] = "coastal",  -- Westfall
    [1439] = "coastal",  -- Darkshore
    [1447] = "coastal",  -- Azshara
    [1437] = "coastal",  -- Wetlands
    [1429] = "forest",   -- Elwynn Forest
    [1438] = "forest",   -- Teldrassil
    [1440] = "forest",   -- Ashenvale
    [1412] = "forest",   -- Mulgore
    [1432] = "forest",   -- Loch Modan
    [1424] = "forest",   -- Hillsbrad Foothills
    [1425] = "forest",   -- The Hinterlands
    [1450] = "forest",   -- Moonglade
    [1417] = "forest",   -- Arathi Highlands
    [1433] = "forest",   -- Redridge Mountains
    [1442] = "forest",   -- Stonetalon Mountains
    [1453] = "forest",   -- Stormwind City
    [1456] = "forest",   -- Thunder Bluff
    [1457] = "forest",   -- Darnassus
}

-- Whole-word fish item keywords (checked only on bracketed item names from self loot lines).
local FISH_ITEM_WORDS = {
    "fish",
    "smallfish",
    "longjaw",
    "mudsnapper",
    "snapper",
    "trout",
    "salmon",
    "clam",
    "lobster",
    "blackmouth",
    "deviate",
    "eel",
    "squid",
    "grouper",
    "bass",
    "cod",
    "crab",
    "mackerel",
    "catfish",
    "yellowtail",
    "halibut",
    "sunscale",
    "nightfin",
}

local SICKNESS_DISPEL_TYPES = {
    Poison = true,
    Disease = true,
    Curse = true,
}

local COZY_FIRE_SPELL_ID = 7353

local HEARTHSTONE_SPELLS = {
    [8690] = true,  -- Hearthstone
    [556] = true,   -- Astral Recall
    [39937] = true, -- There's No Place Like Home
}

-- Classic & WoW: Forever slow-fall / glide spells & buff name keywords (e.g., Skyborne graceful fall, Slow Fall, Levitate, Parachute).
local SLOW_FALL_SPELLS = {
    [130] = true,    -- Slow Fall (Mage)
    [1706] = true,   -- Levitate (Priest)
    [12438] = true,  -- Parachute
    [126389] = true, -- Goblin Glider
    [131347] = true, -- Glide
}

local SLOW_FALL_PATTERNS = {
    "slow fall",
    "levitate",
    "parachute",
    "glide",
    "graceful",
    "featherfall",
    "feather fall",
    "safe fall",
    "updraft",
    "windwalk",
}

-- Invulnerability / fall-immunity buffs that keep the player safe from fall damage
-- (suppresses scared falling panic without putting on aviator goggles).
local FALL_SAFE_SPELLS = {
    [498] = true,   -- Divine Protection
    [642] = true,   -- Divine Shield
    [1022] = true,  -- Blessing of Protection
    [45438] = true, -- Ice Block
}

local FALL_SAFE_PATTERNS = {
    "divine protection",
    "divine shield",
    "blessing of protection",
    "hand of protection",
    "ice block",
}

local BOAT_SUBZONE_PATTERNS = {
    "maiden's virtue",
    "the bravery",
    "lady mehley",
    "great sea",
    "veiled sea",
    "forbidding sea",
    "northsea",
}

local ZEPPELIN_SUBZONE_PATTERNS = {
    "thundercaller",
    "iron eagle",
    "purple princess",
    "mighty wind",
    "cloudkisser",
    "zeppelin",
    "deeprun tram",
}

local state = {
    inInstance = false,
    instanceKey = nil,
    instanceCleared = false,
    inCombat = false,
    isDead = false,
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
    atCampfire = false,
    onTaxi = false,
    onBoat = false,
    onZeppelin = false,
    isGliding = false,
    hasSlowFallBuff = false,
    hasFallSafeBuff = false,
    fallingSince = nil,
    isSwimming = false,
    isSubmerged = false,
    isStealthed = false,
    isHearthing = false,
    wasResting = false,
    lastRestAnimAt = -999,
    combatLoadout = "combat_twohand",
    currentMapBiome = "forest",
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
    lastLootAt = 0,
    registered = false,
    moveTicker = nil,
}

---@param v any
---@return boolean
local function isSecret(v)
    return type(issecretvalue) == "function" and issecretvalue(v) == true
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
local function isSlowFallBuffName(lowerName)
    for i = 1, #SLOW_FALL_PATTERNS do
        if string.find(lowerName, SLOW_FALL_PATTERNS[i], 1, true) then
            return true
        end
    end
    return false
end

---@param lowerName string
---@return boolean
local function isFallSafeBuffName(lowerName)
    for i = 1, #FALL_SAFE_PATTERNS do
        if string.find(lowerName, FALL_SAFE_PATTERNS[i], 1, true) then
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
        ns.Events.Emit("OnReaction", reactionId, durationOverride, soundOpts)
    end
    if Hooks.OnReaction then
        Hooks.OnReaction(reactionId, durationOverride)
    end
end

---@param expectedReaction AzerotchiReactionId
---@param persistentOnly? boolean
local function clearVisualIf(expectedReaction, persistentOnly)
    if ns.Events then
        ns.Events.Emit("OnClearReaction", expectedReaction, persistentOnly)
    end
end

---@param amount number
---@param category? AzerotchiWeightCategory
---@param now? number
local function awardGrowth(amount, category, now)
    local pet = ns.Store.GetActivePet()
    if not pet then
        return
    end
    local ts = now or ns.Store.Now()
    local res = ns.Sim.AddGrowthXP(pet, amount, category, ts, getPlayerFaction())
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

---@param lower string
---@param patterns string[]
---@return boolean
local function matchesAnyPattern(lower, patterns)
    for i = 1, #patterns do
        if string.find(lower, patterns[i], 1, true) then
            return true
        end
    end
    return false
end

---Determines the appropriate contained screen backdrop for the player's current location (secret-safe, map-aware).
---@param zoneText? string
---@param resting? boolean
---@param inInstance? boolean
---@param uiMapID? number
---@param subZoneText? string
---@return AzerotchiBackdropId
function Hooks.ResolveBackdrop(zoneText, resting, inInstance, uiMapID, subZoneText)
    if inInstance then
        return "dungeon"
    end
    if resting then
        return "inn"
    end
    if not isSecret(subZoneText) and type(subZoneText) == "string" and subZoneText ~= "" then
        if matchesAnyPattern(string.lower(subZoneText), COASTAL_SUBZONE_PATTERNS) then
            return "coastal"
        end
    end
    if not isSecret(uiMapID) and type(uiMapID) == "number" then
        local byMap = UI_MAP_BIOMES[uiMapID]
        if byMap then
            return byMap
        end
    end
    if not isSecret(zoneText) and type(zoneText) == "string" and zoneText ~= "" then
        local lower = string.lower(zoneText)
        if matchesAnyPattern(lower, VOLCANIC_ZONE_PATTERNS) then return "volcanic" end
        if matchesAnyPattern(lower, SNOW_ZONE_PATTERNS) then return "snow" end
        if matchesAnyPattern(lower, JUNGLE_ZONE_PATTERNS) then return "jungle" end
        if matchesAnyPattern(lower, DESERT_ZONE_PATTERNS) then return "desert" end
        if matchesAnyPattern(lower, SPOOKY_ZONE_PATTERNS) then return "spooky" end
        if matchesAnyPattern(lower, COASTAL_ZONE_PATTERNS) then return "coastal" end
    end
    return "forest"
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
        awardGrowth(15, "travel", ts)
        triggerVisual("happy", 3.5)
        if ns.Events then
            ns.Events.Emit("OnBackdropDiscovered", pet, biome, info, ts)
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
    return effective
end

---Matches Classic/Forever ship, sea, zeppelin, and tram subzones for travel reactions.
---@param subZone? string
---@param zone? string
---@return "boat"|"zeppelin"|nil
function Hooks.ResolveTransport(subZone, zone)
    local combined = string.lower((type(subZone) == "string" and subZone or "") .. " " .. (type(zone) == "string" and zone or ""))
    for i = 1, #ZEPPELIN_SUBZONE_PATTERNS do
        if string.find(combined, ZEPPELIN_SUBZONE_PATTERNS[i], 1, true) then
            return "zeppelin"
        end
    end
    for i = 1, #BOAT_SUBZONE_PATTERNS do
        if string.find(combined, BOAT_SUBZONE_PATTERNS[i], 1, true) then
            return "boat"
        end
    end
    return nil
end

local RANGED_WEAPON_SUBCLASSES = {
    [2] = true,  -- Bows
    [3] = true,  -- Guns
    [18] = true, -- Crossbows
}

---Determines the companion's role- and gear-correlated combat outfit from player role, class, and equipped weapons.
---@param info? table
---@return AzerotchiReactionId
function Hooks.ResolveCombatLoadout(info)
    info = info or {}
    local role = info.role
    local cls = info.classFile

    -- 1. Shield equipped or explicit Tank role -> Tank helm + buckler
    if info.offEquipLoc == "INVTYPE_SHIELD" or (info.offClassID == 4 and info.offSubClassID == 6) or role == "TANK" then
        return "combat_tank"
    end

    -- 2. Explicit Healer role -> Golden healer halo
    if role == "HEALER" then
        return "combat_healer"
    end

    -- 3. Hunter or ranged Bow/Gun/Crossbow equipped -> Feathered ranger cap
    if cls == "HUNTER" or (info.rangedClassID == 2 and RANGED_WEAPON_SUBCLASSES[info.rangedSubClassID]) then
        return "combat_hunter"
    end

    -- 4. Dual-wielding weapons in both Main Hand & Off Hand -> Rogue bandana + twin daggers
    if info.mainClassID == 2 and info.offClassID == 2 then
        return "combat_dualwield"
    end

    -- 5. Staff or Caster classes / Caster offhand frill -> Wizard hat (or Healer halo for Priests)
    if info.mainSubClassID == 10 or info.offEquipLoc == "INVTYPE_HOLDABLE" then
        if cls == "PRIEST" then
            return "combat_healer"
        end
        return "combat_caster"
    end

    -- 6. Two-handed melee weapon -> Horned berserker helm
    if info.mainEquipLoc == "INVTYPE_2HWEAPON" then
        return "combat_twohand"
    end

    -- 7. Class fallback when naked or using starter 1H gear
    if cls == "MAGE" or cls == "WARLOCK" then
        return "combat_caster"
    elseif cls == "PRIEST" then
        return "combat_healer"
    elseif cls == "ROGUE" then
        return "combat_dualwield"
    elseif cls == "DRUID" or cls == "SHAMAN" then
        return "combat_caster"
    end
    return "combat_twohand"
end

---@param slotId integer
---@return number? classID, number? subClassID, string? equipLoc
local function inspectEquippedSlot(slotId)
    if type(GetInventoryItemID) ~= "function" then
        return nil, nil, nil
    end
    local okId, itemID = pcall(GetInventoryItemID, "player", slotId)
    if not okId or isSecret(itemID) or type(itemID) ~= "number" then
        return nil, nil, nil
    end
    if type(C_Item) == "table" and type(C_Item.GetItemInfoInstant) == "function" then
        local okInfo, _, _, _, equipLoc, _, classID, subClassID = pcall(C_Item.GetItemInfoInstant, itemID)
        if okInfo and not isSecret(classID) and not isSecret(subClassID) and not isSecret(equipLoc) then
            return classID, subClassID, equipLoc
        end
    end
    return nil, nil, nil
end

---Inspects the player's current role, class, and equipped weapons (secret-safe) and caches the combat outfit.
---@return AzerotchiReactionId
function Hooks.RefreshCombatLoadout()
    local role = nil
    if type(UnitGroupRolesAssigned) == "function" then
        local okR, r = pcall(UnitGroupRolesAssigned, "player")
        if okR and not isSecret(r) and type(r) == "string" and r ~= "NONE" then
            role = r
        end
    end

    local classFile = nil
    if type(UnitClass) == "function" then
        local okC, _, cf = pcall(UnitClass, "player")
        if okC and not isSecret(cf) and type(cf) == "string" then
            classFile = cf
        end
    end

    local mainClassID, mainSubClassID, mainEquipLoc = inspectEquippedSlot(16)
    local offClassID, offSubClassID, offEquipLoc = inspectEquippedSlot(17)
    local rangedClassID, rangedSubClassID = inspectEquippedSlot(18)

    state.combatLoadout = Hooks.ResolveCombatLoadout({
        role = role,
        classFile = classFile,
        mainClassID = mainClassID,
        mainSubClassID = mainSubClassID,
        mainEquipLoc = mainEquipLoc,
        offClassID = offClassID,
        offSubClassID = offSubClassID,
        offEquipLoc = offEquipLoc,
        rangedClassID = rangedClassID,
        rangedSubClassID = rangedSubClassID,
    })
    return state.combatLoadout
end

local DISENCHANT_SPELL_ID = 13262

-- Locale-independent gathering spell IDs (Mining, Herb Gathering, Skinning across Classic/Forever ranks).
local GATHER_SPELL_MAP = {
    -- Mining
    [2575] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [2576] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [3564] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [10248] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [29354] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [32606] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [50310] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [74517] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    -- Herb Gathering
    [2366] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [2368] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [3570] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [11993] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [28695] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [50300] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [74519] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    -- Skinning
    [8613] = { reaction = "gather_skinning", label = "Skinning", reason = "Prepared a fresh leather hide" },
    [8617] = { reaction = "gather_skinning", label = "Skinning", reason = "Prepared a fresh leather hide" },
    [8618] = { reaction = "gather_skinning", label = "Skinning", reason = "Prepared a fresh leather hide" },
    [10768] = { reaction = "gather_skinning", label = "Skinning", reason = "Prepared a fresh leather hide" },
    [32678] = { reaction = "gather_skinning", label = "Skinning", reason = "Prepared a fresh leather hide" },
    [50305] = { reaction = "gather_skinning", label = "Skinning", reason = "Prepared a fresh leather hide" },
    [74522] = { reaction = "gather_skinning", label = "Skinning", reason = "Prepared a fresh leather hide" },
}

-- Locale-independent WoW SkillLine IDs for crafting professions (excludes field gathering).
local CRAFT_SKILLLINE_MAP = {
    [164] = { reaction = "craft_smith", label = "Blacksmithing", reason = "Hammered away at the anvil" },
    [186] = { reaction = "craft_smith", label = "Smelting", reason = "Smelted ingots at the forge" },
    [197] = { reaction = "craft_tailor", label = "Tailoring", reason = "Stitched up something cozy" },
    [165] = { reaction = "craft_tailor", label = "Leatherworking", reason = "Worked leather at the bench" },
    [129] = { reaction = "craft_tailor", label = "First Aid", reason = "Rolled crisp bandages" },
    [171] = { reaction = "craft_alchemy", label = "Alchemy", reason = "Brewed a bubbling concoction" },
    [185] = { reaction = "craft_cooking", label = "Cooking", reason = "Simmered a hearty dish" },
    [202] = { reaction = "craft_engineer", label = "Engineering", reason = "Tinkered with brass gears" },
    [755] = { reaction = "craft_engineer", label = "Jewelcrafting", reason = "Cut sparkling gems" },
    [333] = { reaction = "craft_enchant", label = "Enchanting", reason = "Wove arcane runes" },
    [773] = { reaction = "craft_enchant", label = "Inscription", reason = "Inscribed glowing glyphs" },
}

---@param profEnum any
---@return { reaction: AzerotchiReactionId, label: string, reason: string }?
local function matchProfessionEnum(profEnum)
    if isSecret(profEnum) or type(profEnum) ~= "number" or type(Enum) ~= "table" or type(Enum.Profession) ~= "table" then
        return nil
    end
    local P = Enum.Profession
    if profEnum == P.Blacksmithing then return CRAFT_SKILLLINE_MAP[164] end
    if profEnum == P.Mining then return CRAFT_SKILLLINE_MAP[186] end
    if profEnum == P.Tailoring then return CRAFT_SKILLLINE_MAP[197] end
    if profEnum == P.Leatherworking then return CRAFT_SKILLLINE_MAP[165] end
    if profEnum == P.FirstAid then return CRAFT_SKILLLINE_MAP[129] end
    if profEnum == P.Alchemy then return CRAFT_SKILLLINE_MAP[171] end
    if profEnum == P.Cooking then return CRAFT_SKILLLINE_MAP[185] end
    if profEnum == P.Engineering then return CRAFT_SKILLLINE_MAP[202] end
    if profEnum == P.Jewelcrafting then return CRAFT_SKILLLINE_MAP[755] end
    if profEnum == P.Enchanting then return CRAFT_SKILLLINE_MAP[333] end
    if profEnum == P.Inscription then return CRAFT_SKILLLINE_MAP[773] end
    return nil
end

---@param name string
---@return AzerotchiReactionId? reactionId
---@return string? label
---@return string? reason
local function matchProfessionText(name)
    local lower = string.lower(name)
    if string.find(lower, "blacksmith", 1, true) then
        return "craft_smith", "Blacksmithing", "Hammered away at the anvil"
    elseif string.find(lower, "smelt", 1, true) then
        return "craft_smith", "Smelting", "Smelted ingots at the forge"
    elseif string.find(lower, "tailor", 1, true) then
        return "craft_tailor", "Tailoring", "Stitched up something cozy"
    elseif string.find(lower, "leatherwork", 1, true) then
        return "craft_tailor", "Leatherworking", "Worked leather at the bench"
    elseif string.find(lower, "first aid", 1, true) or string.find(lower, "bandage", 1, true) then
        return "craft_tailor", "First Aid", "Rolled crisp bandages"
    elseif string.find(lower, "alchem", 1, true) then
        return "craft_alchemy", "Alchemy", "Brewed a bubbling concoction"
    elseif string.find(lower, "cook", 1, true) then
        return "craft_cooking", "Cooking", "Simmered a hearty dish"
    elseif string.find(lower, "engineer", 1, true) then
        return "craft_engineer", "Engineering", "Tinkered with brass gears"
    elseif string.find(lower, "jewelcraft", 1, true) or string.find(lower, "prospecting", 1, true) then
        return "craft_engineer", "Jewelcrafting", "Cut sparkling gems"
    elseif string.find(lower, "disenchant", 1, true) then
        return "craft_enchant", "Disenchanting", "Unraveled arcane dust"
    elseif string.find(lower, "enchant", 1, true) or string.find(lower, "runeforg", 1, true) then
        return "craft_enchant", "Enchanting", "Wove arcane runes"
    elseif string.find(lower, "inscript", 1, true) or string.find(lower, "milling", 1, true) then
        return "craft_enchant", "Inscription", "Inscribed glowing glyphs"
    end
    return nil, nil, nil
end

---@param info any
---@return AzerotchiReactionId? reactionId
---@return string? label
---@return string? reason
local function matchProfessionInfoTable(info)
    if isSecret(info) or type(info) ~= "table" then
        return nil, nil, nil
    end
    local pName = info.parentProfessionName or info.professionName
    local safeName = (not isSecret(pName) and type(pName) == "string" and pName ~= "") and pName or nil
    local entry = matchProfessionEnum(info.profession)
    if not entry then
        local parentId = info.parentProfessionID
        local profId = info.professionID
        if not isSecret(parentId) and type(parentId) == "number" then
            entry = CRAFT_SKILLLINE_MAP[parentId]
        end
        if not entry and not isSecret(profId) and type(profId) == "number" then
            entry = CRAFT_SKILLLINE_MAP[profId]
        end
    end
    if entry then
        return entry.reaction, safeName or entry.label, entry.reason
    end
    if safeName then
        return matchProfessionText(safeName)
    end
    return nil, nil, nil
end

---Resolves a crafting profession reaction from recipe spellID, open profession info/name, or spell name (secret-safe, locale-independent).
---@param spellID? any
---@param profOverride? any
---@param spellNameOverride? any
---@return AzerotchiReactionId? reactionId
---@return string? label
---@return string? reason
function Hooks.ResolveProfessionCategory(spellID, profOverride, spellNameOverride)
    if not isSecret(spellID) and type(spellID) == "number" then
        if spellID == DISENCHANT_SPELL_ID then
            return "craft_enchant", "Disenchanting", "Unraveled arcane dust"
        end
        if type(C_TradeSkillUI) == "table" and type(C_TradeSkillUI.GetProfessionInfoByRecipeID) == "function" then
            local ok, info = pcall(C_TradeSkillUI.GetProfessionInfoByRecipeID, spellID)
            if ok then
                local r, l, reason = matchProfessionInfoTable(info)
                if r then return r, l, reason end
            end
        end
    end
    if type(profOverride) == "table" then
        local r, l, reason = matchProfessionInfoTable(profOverride)
        if r then return r, l, reason end
    elseif not isSecret(profOverride) and type(profOverride) == "string" and profOverride ~= "" then
        local r, l, reason = matchProfessionText(profOverride)
        if r then return r, l, reason end
    end
    local sName = nil
    if not isSecret(spellNameOverride) and type(spellNameOverride) == "string" and spellNameOverride ~= "" then
        sName = spellNameOverride
    elseif not isSecret(spellID) and type(spellID) == "number" and type(C_Spell) == "table" and type(C_Spell.GetSpellInfo) == "function" then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        if ok and not isSecret(info) and type(info) == "table" and not isSecret(info.name) and type(info.name) == "string" then
            sName = info.name
        end
    end
    if sName then
        local r, l, reason = matchProfessionText(sName)
        if r then return r, l, reason end
    end
    return nil, nil, nil
end

---Resolves a gathering/harvesting reaction (Mining, Herbalism, Skinning) from spellID or spell name (secret-safe, locale-independent).
---@param spellID? any
---@param spellNameOverride? any
---@return AzerotchiReactionId? reactionId
---@return string? label
---@return string? reason
function Hooks.ResolveGatheringCategory(spellID, spellNameOverride)
    if not isSecret(spellID) and type(spellID) == "number" then
        local entry = GATHER_SPELL_MAP[spellID]
        if entry then
            return entry.reaction, entry.label, entry.reason
        end
    end
    local sName = nil
    if not isSecret(spellNameOverride) and type(spellNameOverride) == "string" and spellNameOverride ~= "" then
        sName = spellNameOverride
    elseif not isSecret(spellID) and type(spellID) == "number" and type(C_Spell) == "table" and type(C_Spell.GetSpellInfo) == "function" then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        if ok and not isSecret(info) and type(info) == "table" and not isSecret(info.name) and type(info.name) == "string" then
            sName = info.name
        end
    end
    if sName then
        local lower = string.lower(sName)
        if string.find(lower, "mining", 1, true) then
            return "gather_mining", "Mining", "Mined a gleaming ore vein"
        elseif string.find(lower, "herb gathering", 1, true) or string.find(lower, "herbalism", 1, true) then
            return "gather_herb", "Herbalism", "Picked fresh Azerothian herbs"
        elseif string.find(lower, "skinning", 1, true) then
            return "gather_skinning", "Skinning", "Prepared a fresh leather hide"
        end
    end
    return nil, nil, nil
end

---@return table?
local function readOpenProfessionInfo()
    if type(C_TradeSkillUI) == "table" and type(C_TradeSkillUI.GetBaseProfessionInfo) == "function" then
        local ok, info = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
        if ok and not isSecret(info) and type(info) == "table" then
            return info
        end
    end
    return nil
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
    if state.atCampfire then
        return "campfire"
    end
    if state.isStealthed and not isEgg then
        return "stealth"
    end
    return nil
end

---@return boolean
function Hooks.IsAtCampfire()
    return state.atCampfire == true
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
        triggerVisual(nextReaction, 0)
    end
end

function Hooks.SyncPersistentReaction()
    syncPersistentVisual()
end

function Hooks.UpdateInstanceAndZone()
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
            ns.Events.Emit("OnTransportZone", pet, loc, ns.Store.Now())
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

    local biome = Hooks.ResolveBackdrop(zoneText, resting, state.inInstance, uiMapID, subZoneText)
    state.currentMapBiome = biome
    Hooks.CheckCurrentBiomeDiscovery()

    Hooks.ApplyEffectiveBackdrop()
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
    local sawCampfire = false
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
                local spellId = aura.spellId
                if not isSecret(spellId) and type(spellId) == "number" then
                    if spellId == COZY_FIRE_SPELL_ID then
                        sawCampfire = true
                    end
                    if SLOW_FALL_SPELLS[spellId] then
                        sawSlowFall = true
                    end
                    if FALL_SAFE_SPELLS[spellId] then
                        sawFallSafe = true
                    end
                end
                local name = aura.name
                if not isSecret(name) and type(name) == "string" then
                    local lower = string.lower(name)
                    if string.find(lower, "cozy fire", 1, true) then
                        sawCampfire = true
                    elseif isSlowFallBuffName(lower) then
                        sawSlowFall = true
                    elseif isFallSafeBuffName(lower) then
                        sawFallSafe = true
                    elseif string.find(lower, "food", 1, true)
                        or string.find(lower, "eating", 1, true)
                        or string.find(lower, "refreshment", 1, true)
                    then
                        sawFood = true
                    elseif string.find(lower, "drink", 1, true) then
                        sawDrink = true
                    end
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
            ns.Events.Emit("OnEating", pet, ts)
        end
    end

    if canDrink then
        state.lastDrinkAt = ts
        ns.Sim.Feed(pet, 12, ts)
        pet.energy = ns.Sim.Clamp(pet.energy + 8, 0, 100)
        if ns.Events then
            ns.Events.Emit("OnDrinking", pet, ts)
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
            ns.Events.Emit("OnSickChanged", pet, true, sickDispel, ts)
        end
    elseif (not sawSick) and petWasSick then
        state.sickLoggedByPet[pet.id] = false
        if ns.Events then
            ns.Events.Emit("OnSickChanged", pet, false, nil, ts)
        end
    end
    if sawCampfire then
        if pet.stage == "egg" then
            -- Settle passive growth before applying/refreshing warmth so pre-campfire time isn't doubled.
            local tickRes = ns.Store.TickActivePet(ts)
            if ns.OnPetUpdated and tickRes then
                ns.OnPetUpdated(pet, tickRes)
            end
        end
        if pet.stage == "egg" then
            local alreadyWarmed = ns.Sim.WarmEgg(pet, ts)
            if not alreadyWarmed then
                ns.Print(pet.name .. " feels nice and toasty by the fire! Hatch speed doubled for 20 min.")
                if ns.Events then
                    ns.Events.Emit("OnCampfireWarmEgg", pet, ts)
                end
                awardGrowth(10, "questing", ts)
            end
        end
    end
    if sawCampfire ~= state.atCampfire then
        state.atCampfire = sawCampfire
        persistentChanged = true
        if sawCampfire and pet.stage ~= "egg" and ns.Events then
            ns.Events.Emit("OnCampfire", pet, ts)
        end
        if sawCampfire and (ts - state.lastCampfireAt) >= 30 then
            state.lastCampfireAt = ts
            pet.energy = ns.Sim.Clamp(pet.energy + 6, 0, 100)
            if ns.OnPetUpdated then
                ns.OnPetUpdated(pet, nil)
            end
        end
    end
    if sawFallSafe ~= state.hasFallSafeBuff then
        state.hasFallSafeBuff = sawFallSafe
        if sawFallSafe then
            state.fallingSince = nil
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
                clearVisualIf("falling")
            end
            if ns.Events then
                ns.Events.Emit("OnGliding", pet, nextGliding, ts)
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
    awardGrowth(40, "combat", ts)
    triggerVisual("dungeon_clear", 6.0)
    if ns.Events then
        ns.Events.Emit("OnDungeonClear", pet, instReason, ts)
    end
    if Hooks.OnInstanceClear then
        Hooks.OnInstanceClear()
    end
end

---@param text any
---@param now? number
function Hooks.HandleTextEmote(text, now)
    if isSecret(text) or type(text) ~= "string" then
        return
    end
    local ts = now or ns.Store.Now()
    if (ts - state.lastEmoteAt) < 2 then
        return
    end
    -- Only mirror emotes performed by the player themselves.
    if not string.find(text, "^You ") then
        return
    end

    local lower = string.lower(text)
    if string.find(lower, "thank", 1, true) then
        state.lastEmoteAt = ts
        adjustMood(5)
        triggerVisual("thanks")
    elseif string.find(lower, "dance", 1, true) then
        state.lastEmoteAt = ts
        adjustMood(6)
        triggerVisual("dance")
    elseif string.find(lower, "wave", 1, true)
        or string.find(lower, "cheer", 1, true)
        or string.find(lower, "greet", 1, true)
        or string.find(lower, "bow", 1, true)
        or string.find(lower, "salute", 1, true)
    then
        state.lastEmoteAt = ts
        adjustMood(4)
        triggerVisual("wave")
    elseif string.find(lower, "pet", 1, true)
        or string.find(lower, "hug", 1, true)
        or string.find(lower, "love", 1, true)
        or string.find(lower, "cuddle", 1, true)
    then
        state.lastEmoteAt = ts
        adjustMood(8)
        triggerVisual("pet_boop")
    end
end

---@param itemName string
---@return boolean
local function isFishItemName(itemName)
    local lower = string.lower(itemName)
    for i = 1, #FISH_ITEM_WORDS do
        local word = FISH_ITEM_WORDS[i]
        if string.find(lower, "%f[%a]" .. word .. "%f[%A]") then
            return true
        end
    end
    return false
end

---@param text any
---@param now? number
function Hooks.HandleLootMessage(text, now)
    if isSecret(text) or type(text) ~= "string" then
        return
    end
    -- Only inspect the player's own loot receipts (ignore other party members' loot).
    if not string.find(text, "^You receive loot:") and not string.find(text, "^You loot ") then
        return
    end
    local itemName = string.match(text, "%[([^%]]+)%]")
    if not itemName or not isFishItemName(itemName) then
        return
    end
    local ts = now or ns.Store.Now()
    if (ts - state.lastLootAt) < 5 then
        return
    end
    state.lastLootAt = ts
    awardGrowth(8, "fishing", ts)
    local pet = ns.Store.GetActivePet()
    if pet and ns.Events then
        ns.Events.Emit("OnFishCaught", pet, ts)
    end
    if Hooks.RollChance(Hooks.TRIGGER_CHANCE.fishing) then
        triggerVisual("fishing")
    end
end

---Polls lightweight movement & travel flags (flight paths, swimming/diving, stealth, falling, mounting).
---Uses sub-second `GetTime()` for falling duration while retaining server time (`Store.Now()`) for growth & logging.
---@param now? number
---@param fallNow? number
function Hooks.PollMovement(now, fallNow)
    local pet = ns.Store.GetActivePet()
    if not pet then
        return
    end
    local ts = now or ns.Store.Now()
    local fallTs = getFallClock(fallNow or now)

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

    local onTaxi = (type(UnitOnTaxi) == "function" and UnitOnTaxi("player") == true)
    local startedTaxi = onTaxi and not state.onTaxi
    local landedFromTaxi = state.onTaxi and not onTaxi
    local isFalling = (type(IsFalling) == "function" and IsFalling() == true)
    local isGliding = (not onTaxi) and (isEngineGliding() or (isFalling and state.hasSlowFallBuff))
    local landedFromGlide = state.isGliding and (not isGliding) and (not isFalling) and (not onTaxi)
    local isSwimming = (type(IsSwimming) == "function" and IsSwimming() == true)
        or (type(IsSubmerged) == "function" and IsSubmerged() == true)
    local isStealthed = (not state.inCombat) and (type(IsStealthed) == "function" and IsStealthed() == true)

    local persistentChanged = (onTaxi ~= state.onTaxi)
        or (isGliding ~= state.isGliding)
        or (isSwimming ~= state.isSwimming)
        or (isStealthed ~= state.isStealthed)

    local glideChanged = (isGliding ~= state.isGliding)
    state.onTaxi = onTaxi
    state.isGliding = isGliding
    state.isSwimming = isSwimming
    state.isStealthed = isStealthed

    if startedTaxi and ns.Events then
        ns.Events.Emit("OnFlightStart", pet, ts)
    end
    if glideChanged and ns.Events then
        ns.Events.Emit("OnGliding", pet, isGliding, ts)
    end

    if persistentChanged then
        if isGliding then
            state.fallingSince = nil
            clearVisualIf("falling")
        end
        syncPersistentVisual()
        if (landedFromTaxi or landedFromGlide) and not state.isDead and not state.inCombat then
            if landedFromTaxi then
                awardGrowth(6, "travel", ts)
            end
            triggerVisual("landing", 3.0)
            if ns.Events then
                ns.Events.Emit("OnLanding", pet, landedFromTaxi, ts)
            end
        end
    end

    if isFalling and not onTaxi and not isGliding and not state.hasFallSafeBuff then
        if not state.fallingSince then
            state.fallingSince = fallTs
        end
        if (fallTs - state.fallingSince) >= Hooks.FALL_PANIC_MIN_SECONDS and (fallTs - state.lastFallAt) >= 4 then
            state.lastFallAt = fallTs
            if Hooks.RollChance(Hooks.TRIGGER_CHANCE.falling) then
                triggerVisual("falling", 2.0)
                if ns.Events then
                    ns.Events.Emit("OnFalling", pet, ts)
                end
            end
        end
        return
    else
        state.fallingSince = nil
    end

    if ns.RoamUI then
        ns.RoamUI.CheckCalmTimer(ts)
    end

    if (ts - state.lastMoveAt) < 20 then
        return
    end

    if isSwimming then
        state.lastMoveAt = ts
        awardGrowth(3, "fishing", ts)
    elseif onTaxi or (type(IsMounted) == "function" and IsMounted() == true) then
        state.lastMoveAt = ts
        awardGrowth(3, "travel", ts)
    end
end

---@param event string
---@param arg1? any
---@param _arg2? any
---@param _arg3? any
---@param _arg4? any
---@param arg5? any
function Hooks.HandleEvent(event, arg1, _arg2, _arg3, _arg4, arg5)
    local now = ns.Store.Now()

    if event == "UNIT_AURA" then
        if arg1 == "player" then
            Hooks.CheckPlayerAuras(now)
        end
    elseif event == "PLAYER_DEAD" then
        state.isDead = true
        state.isHearthing = false
        state.hearthCastGUID = nil
        state.hearthSpellID = nil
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
        if pet and ns.Events then
            ns.Events.Emit("OnDeath", pet, now)
        end
        adjustMood(-8)
        syncPersistentVisual()
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        -- PLAYER_ALIVE also fires when releasing corpse as a ghost; verify player is truly alive.
        if state.isDead and not isPlayerDeadOrGhost() then
            state.isDead = false
            syncPersistentVisual()
            local pet = ns.Store.GetActivePet()
            if pet and ns.Events then
                ns.Events.Emit("OnResurrect", pet, now)
            end
            adjustMood(6)
            triggerVisual("wave", 3.0)
        end
    elseif event == "PLAYER_UPDATE_RESTING" then
        Hooks.RefreshCombatLoadout()
        Hooks.UpdateInstanceAndZone()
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
    elseif event == "ZONE_CHANGED"
        or event == "ZONE_CHANGED_INDOORS"
        or event == "ZONE_CHANGED_NEW_AREA"
        or event == "PLAYER_ENTERING_WORLD"
    then
        Hooks.RefreshCombatLoadout()
    Hooks.UpdateInstanceAndZone()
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
                    ns.Events.Emit("OnCrafting", pet, label or "Crafting", reason or "Helped at the workshop", now)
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
    elseif event == "UNIT_SPELLCAST_START" then
        if not isSecret(arg1) and arg1 == "player" and not isSecret(_arg3) and type(_arg3) == "number" then
            local safeCastGUID = (not isSecret(_arg2) and type(_arg2) == "string") and _arg2 or nil
            if HEARTHSTONE_SPELLS[_arg3] then
                state.isHearthing = true
                state.hearthCastGUID = safeCastGUID
                state.hearthSpellID = _arg3
                triggerVisual("hearthstone", 10.0)
            elseif not state.inCombat then
                local isDisenchant = (_arg3 == DISENCHANT_SPELL_ID)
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
                            ns.Events.Emit("OnCrafting", pet, "Disenchanting", "Unraveled arcane dust", now)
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
                                ns.Events.Emit("OnGathering", pet, glabel or "Gathering", greason or "Gathered resources", now)
                            end
                        end
                    end
                end
            end
        end
    elseif event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not isSecret(arg1) and arg1 == "player" then
            local safeCastGUID = (not isSecret(_arg2) and type(_arg2) == "string") and _arg2 or nil
            local safeSpellID = (not isSecret(_arg3) and type(_arg3) == "number") and _arg3 or nil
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
                        triggerVisual(p, 0)
                    end
                end
            end
            if event == "UNIT_SPELLCAST_SUCCEEDED" and state.craftReaction then
                local pet = ns.Store.GetActivePet()
                if pet and ns.Events then
                    if state.craftSource == "tradeskill" then
                        local matchesTs = (state.craftSpellID == nil) or (safeSpellID == state.craftSpellID)
                        if matchesTs and (safeCastGUID == nil or safeCastGUID ~= state.lastCompletedCraftGUID) then
                            state.lastCompletedCraftGUID = safeCastGUID
                            ns.Events.Emit("OnCraftComplete", pet, now)
                        end
                    elseif state.craftSource == "spellcast" then
                        local matchesSc = (state.craftCastGUID == nil and state.craftSpellID == nil)
                            or (state.craftCastGUID ~= nil and safeCastGUID == state.craftCastGUID)
                            or (state.craftCastGUID == nil and state.craftSpellID ~= nil and safeSpellID == state.craftSpellID)
                        if matchesSc and (safeCastGUID == nil or safeCastGUID ~= state.lastCompletedCraftGUID) then
                            state.lastCompletedCraftGUID = safeCastGUID
                            if state.craftReaction == "craft_enchant" then
                                ns.Events.Emit("OnCraftComplete", pet, now)
                            elseif string.sub(state.craftReaction, 1, 7) == "gather_" then
                                ns.Events.Emit("OnGatherComplete", pet, now)
                            end
                        end
                    end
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
        local pet = ns.Store.GetActivePet()
        if pet and ns.Events then
            ns.Events.Emit("OnQuestComplete", pet, now)
        end
        adjustMood(10)
        awardGrowth(22, "questing", now)
        triggerVisual("quest_complete")
    elseif event == "PLAYER_LEVEL_UP" then
        local safeLevel = (not isSecret(arg1) and type(arg1) == "number") and arg1 or nil
        local pet = ns.Store.GetActivePet()
        if pet and ns.Events then
            ns.Events.Emit("OnLevelUp", pet, safeLevel, now)
        end
        adjustMood(20)
        awardGrowth(45, "questing", now)
        triggerVisual("level_up")
    elseif event == "PLAYER_XP_UPDATE" then
        if arg1 == "player" and (now - state.lastXpAt) >= 15 then
            state.lastXpAt = now
            awardGrowth(4, state.inCombat and "combat" or "questing", now)
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        state.inCombat = true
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
        syncPersistentVisual()
        if ns.Events then
            ns.Events.Emit("OnCombatStart", now)
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        state.inCombat = false
        syncPersistentVisual()
        -- Rescan auras on combat exit so debuffs cleared during combat record sickness recovery.
        Hooks.CheckPlayerAuras(now)
        if ns.Events then
            ns.Events.Emit("OnCombatEnd", now)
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
        if success == 1 then
            if type(encounterID) == "number" and Hooks.FINAL_BOSS_ENCOUNTERS[encounterID] then
                Hooks.TriggerDungeonClear(now)
            else
                local safeBossName = (not isSecret(encounterName) and type(encounterName) == "string" and encounterName ~= "")
                    and encounterName
                    or nil
                local pet = ns.Store.GetActivePet()
                if pet and ns.Events then
                    ns.Events.Emit("OnBossKill", pet, safeBossName, now)
                end
                adjustMood(12)
                awardGrowth(25, "combat", now)
                triggerVisual("boss_kill")
            end
        end
    elseif event == "LFG_COMPLETION_REWARD" then
        Hooks.TriggerDungeonClear(now)
    elseif event == "CHAT_MSG_TEXT_EMOTE" then
        Hooks.HandleTextEmote(arg1, now)
    elseif event == "CHAT_MSG_TRADESKILLS" then
        if not isSecret(arg1) then
            awardGrowth(6, "questing", now)
            if Hooks.RollChance(Hooks.TRIGGER_CHANCE.tradeskill) then
                triggerVisual("happy", 2.5)
            end
        end
    elseif event == "CHAT_MSG_LOOT" then
        Hooks.HandleLootMessage(arg1, now)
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
        if ns.ShellUI then
            ns.ShellUI.Refresh()
        end
        if ns.WardrobeUI and ns.WardrobeUI.IsShown() then
            ns.WardrobeUI.Refresh()
        end
    end
end

local HOOK_EVENTS = {
    "UNIT_AURA",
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
    "PLAYER_CONTROL_LOST",
    "PLAYER_CONTROL_GAINED",
    "PLAYER_IS_GLIDING_CHANGED",
    "UNIT_SPELLCAST_START",
    "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_SUCCEEDED",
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
    "CHAT_MSG_TEXT_EMOTE",
    "CHAT_MSG_TRADESKILLS",
    "CHAT_MSG_LOOT",
}

---Frame-level movement stepper called from OnUpdate: resets `fallingSince` on the very
---first grounded frame so rapid back-to-back spacebar jumps never miss a short landing window,
---and drives periodic `Hooks.PollMovement` checks.
---@param dt number
---@param now? number
---@param fallNow? number
function Hooks.StepMovementFrame(dt, now, fallNow)
    if state.fallingSince and (type(IsFalling) ~= "function" or IsFalling() ~= true) then
        state.fallingSince = nil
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
        syncPersistentVisual()
        if state.activePersistent then
            local anim = ns.ShellUI and ns.ShellUI.GetAnimator and ns.ShellUI.GetAnimator() or nil
            if anim and anim.activeReaction == nil then
                triggerVisual(state.activePersistent, 0)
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

function Hooks.Init()
    if state.registered then
        return
    end
    state.registered = true
    state.inCombat = (type(InCombatLockdown) == "function" and InCombatLockdown() == true)
    state.wasResting = (type(IsResting) == "function" and IsResting() == true)

    local f = CreateFrame("Frame")
    for i = 1, #HOOK_EVENTS do
        pcall(f.RegisterEvent, f, HOOK_EVENTS[i])
    end
    f:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, a5)
        Hooks.HandleEvent(event, a1, a2, a3, a4, a5)
    end)
    f:SetScript("OnUpdate", function(_, dt)
        Hooks.StepMovementFrame(dt)
    end)

    Hooks.RefreshCombatLoadout()
    Hooks.UpdateInstanceAndZone()
end

function Hooks.ResetStateForTest()
    state.inInstance = false
    state.instanceKey = nil
    state.instanceCleared = false
    state.inCombat = false
    state.isDead = false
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
    state.atCampfire = false
    state.onTaxi = false
    state.onBoat = false
    state.onZeppelin = false
    state.isGliding = false
    state.hasSlowFallBuff = false
    state.hasFallSafeBuff = false
    state.fallingSince = nil
    state.isSwimming = false
    state.isSubmerged = false
    state.isStealthed = false
    state.isHearthing = false
    state.wasResting = false
    state.lastRestAnimAt = -999
    state.combatLoadout = "combat_twohand"
    state.currentMapBiome = "forest"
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
    state.lastLootAt = 0
    state.registered = false
    state.moveTicker = nil
end
