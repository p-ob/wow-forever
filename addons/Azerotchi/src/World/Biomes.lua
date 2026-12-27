---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiBiomesModule
---@diagnostic disable-next-line: missing-fields
local Biomes = {}
ns.Biomes = Biomes

local Safe = POBCore.Safe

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

local ZEPHRAS_ZONE_PATTERNS = {
    "zephras",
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
    -- WoW: Forever (1.60.1.71542 UiMap) zones
    [2482] = "volcanic", -- Mount Hyjal
    [2521] = "zephras",  -- Zephras Isle
    [2548] = "forest",   -- Riverglades
    [2652] = "forest",   -- Shen'dralas
    [2665] = "zephras",  -- Zephras Isle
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

-- Capital cities where IsResting() is true city-wide; show their mapped city biome
-- outside actual inn/tavern subzones so Undercity shows spooky, Ironforge snow, etc.
local CAPITAL_UI_MAPS = {
    [1453] = true, -- Stormwind City
    [1454] = true, -- Orgrimmar
    [1455] = true, -- Ironforge
    [1456] = true, -- Thunder Bluff
    [1457] = true, -- Darnassus
    [1458] = true, -- Undercity
}

local CAPITAL_ZONE_PATTERNS = {
    "stormwind",
    "orgrimmar",
    "ironforge",
    "thunder bluff",
    "darnassus",
    "undercity",
}

local INN_SUBZONE_PATTERNS = {
    "tavern",
    "gilded rose",
    "pig and whistle",
    "blue recluse",
    "slaughtered lamb",
    "stonefire",
    "broken tusk",
    "wyvern's tail",
    "golden keg",
    "gallows' end",
}

local function matchesAnyPattern(lower, patterns)
    for i = 1, #patterns do
        if string.find(lower, patterns[i], 1, true) then
            return true
        end
    end
    return false
end

---@param zoneText? string
---@param uiMapID? number
---@return boolean
local function isCapitalCity(zoneText, uiMapID)
    if not Safe.IsSecret(uiMapID) and type(uiMapID) == "number" and CAPITAL_UI_MAPS[uiMapID] then
        return true
    end
    if not Safe.IsSecret(zoneText) and type(zoneText) == "string" and zoneText ~= "" then
        return matchesAnyPattern(string.lower(zoneText), CAPITAL_ZONE_PATTERNS)
    end
    return false
end

---@param subZoneText? string
---@return boolean
local function isInnSubzone(subZoneText)
    if Safe.IsSecret(subZoneText) or type(subZoneText) ~= "string" or subZoneText == "" then
        return false
    end
    local lower = string.lower(subZoneText)
    if string.find(" " .. lower .. " ", "[^%a]inn[^%a]") ~= nil then
        return true
    end
    return matchesAnyPattern(lower, INN_SUBZONE_PATTERNS)
end

---@return boolean
local function isNonEnglishLocale()
    if type(GetLocale) == "function" then
        local ok, loc = pcall(GetLocale)
        if ok and not Safe.IsSecret(loc) and type(loc) == "string" and loc ~= "" then
            return loc ~= "enUS" and loc ~= "enGB"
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
---@param isIndoors? boolean
---@return AzerotchiBackdropId
function Biomes.ResolveBackdrop(zoneText, resting, inInstance, uiMapID, subZoneText, isIndoors)
    if inInstance then
        return "dungeon"
    end
    if resting then
        if (not isCapitalCity(zoneText, uiMapID))
            or isInnSubzone(subZoneText)
            or (isIndoors == true and isNonEnglishLocale())
        then
            return "inn"
        end
    end
    if not Safe.IsSecret(subZoneText) and type(subZoneText) == "string" and subZoneText ~= "" then
        if matchesAnyPattern(string.lower(subZoneText), COASTAL_SUBZONE_PATTERNS) then
            return "coastal"
        end
    end
    if not Safe.IsSecret(uiMapID) and type(uiMapID) == "number" then
        local byMap = UI_MAP_BIOMES[uiMapID]
        if byMap then
            return byMap
        end
    end
    if not Safe.IsSecret(zoneText) and type(zoneText) == "string" and zoneText ~= "" then
        local lower = string.lower(zoneText)
        if matchesAnyPattern(lower, ZEPHRAS_ZONE_PATTERNS) then return "zephras" end
        if matchesAnyPattern(lower, VOLCANIC_ZONE_PATTERNS) then return "volcanic" end
        if matchesAnyPattern(lower, SNOW_ZONE_PATTERNS) then return "snow" end
        if matchesAnyPattern(lower, JUNGLE_ZONE_PATTERNS) then return "jungle" end
        if matchesAnyPattern(lower, DESERT_ZONE_PATTERNS) then return "desert" end
        if matchesAnyPattern(lower, SPOOKY_ZONE_PATTERNS) then return "spooky" end
        if matchesAnyPattern(lower, COASTAL_ZONE_PATTERNS) then return "coastal" end
    end
    return "forest"
end

---Matches Classic/Forever ship, sea, zeppelin, and tram subzones for travel reactions.
---@param subZone? string
---@param zone? string
---@return "boat"|"zeppelin"|nil
function Biomes.ResolveTransport(subZone, zone)
    local safeSub = (not Safe.IsSecret(subZone) and type(subZone) == "string") and subZone or ""
    local safeZone = (not Safe.IsSecret(zone) and type(zone) == "string") and zone or ""
    if safeSub == "" and safeZone == "" then
        return nil
    end
    local combined = string.lower(safeSub .. " " .. safeZone)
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
