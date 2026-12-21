---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiAssetsModule
---@diagnostic disable-next-line: missing-fields
local Assets = {}
ns.Assets = Assets

local TEX_ROOT = "Interface\\AddOns\\Azerotchi\\Textures\\"
local SPECIES_ROOT = "Interface\\AddOns\\Azerotchi\\Species\\"

Assets.TEXTURES = {
    shell = TEX_ROOT .. "shell.tga",
    backdrops = TEX_ROOT .. "backdrops.tga",
    overlays = TEX_ROOT .. "overlays.tga",
    cosmetics = TEX_ROOT .. "cosmetics.tga",
    eggs = TEX_ROOT .. "eggs.tga",
    pets = {
        gryphon = SPECIES_ROOT .. "gryphon\\sprite.tga",
        wyvern = SPECIES_ROOT .. "wyvern\\sprite.tga",
        moonkin = SPECIES_ROOT .. "moonkin\\sprite.tga",
        whelpling = SPECIES_ROOT .. "whelpling\\sprite.tga",
        murloc = SPECIES_ROOT .. "murloc\\sprite.tga",
        ram = SPECIES_ROOT .. "ram\\sprite.tga",
        clockwork = SPECIES_ROOT .. "clockwork\\sprite.tga",
        wolf = SPECIES_ROOT .. "wolf\\sprite.tga",
        raptor = SPECIES_ROOT .. "raptor\\sprite.tga",
        duskbat = SPECIES_ROOT .. "duskbat\\sprite.tga",
        galestrider = SPECIES_ROOT .. "galestrider\\sprite.tga",
    },
}

-- Row index (0-based) in eggs.tga (4 cols x 16 rows of 32x32).
---@type table<AzerotchiEggChoice, integer>
Assets.EGG_ROWS = {
    gryphon = 0,
    wyvern = 1,
    moonkin = 2,
    whelpling = 3,
    murloc = 4,
    mystery = 5,
    ram = 6,
    clockwork = 7,
    wolf = 8,
    raptor = 9,
    duskbat = 10,
    galestrider = 11,
}

-- Row index (0-based) in Species/<species>/sprite.tga (8 cols x 16 rows of 32x32).
-- Cols 0..3 = baby, Cols 4..7 = adult.
---@type table<AzerotchiAnimRow, integer>
Assets.ANIM_ROWS = {
    idle = 0,
    happy = 1,
    eat = 2,
    sleep = 3,
    scared = 4,
    grumpy = 5,
    walk = 6,
    emote = 7,
    work_side = 8,
    walk_side = 9,
    sit_side = 10,
    fly_side = 11,
}

-- Cell index (0..49) in overlays.tga (4x16 grid of 32x32).
---@type table<AzerotchiOverlayId, integer>
Assets.OVERLAY_CELLS = {
    heart = 0,
    snack = 1,
    drink = 2,
    zzz = 3,
    grumpy = 4,
    scared = 5,
    music = 6,
    quest = 7,
    star = 8,
    confetti = 9,
    helm = 10,
    wave = 11,
    fish = 12,
    sparkle = 13,
    badge_egg = 14,
    lock_open = 15,
    campfire = 16,
    wind = 17,
    lifering = 18,
    bubbles = 19,
    stealth = 20,
    hearth = 21,
    mail = 22,
    coin = 23,
    gear_tank = 24,
    gear_healer = 25,
    gear_caster = 26,
    gear_hunter = 27,
    gear_dualwield = 28,
    gear_twohand = 29,
    food_bowl = 30,
    water_bowl = 31,
    craft_smith = 32,
    craft_tailor = 33,
    craft_alchemy = 34,
    craft_cooking = 35,
    craft_engineer = 36,
    craft_enchant = 37,
    craft_smith_2 = 38,
    craft_tailor_2 = 39,
    craft_alchemy_2 = 40,
    craft_cooking_2 = 41,
    craft_engineer_2 = 42,
    craft_enchant_2 = 43,
    gather_mining = 44,
    gather_herb = 45,
    gather_skinning = 46,
    gather_mining_2 = 47,
    gather_herb_2 = 48,
    gather_skinning_2 = 49,
    holiday_winter_hat = 50,
    holiday_gingerbread = 51,
    tumbleweed = 52,
    portal_1 = 53,
    portal_2 = 54,
}

-- Cell (col, row) in backdrops.tga (4x4 grid of 128x128).
---@type table<AzerotchiBackdropId, { col: integer, row: integer }>
Assets.BACKDROP_CELLS = {
    forest = { col = 0, row = 0 },
    inn = { col = 1, row = 0 },
    sky = { col = 2, row = 0 },
    ocean = { col = 3, row = 0 },
    snow = { col = 0, row = 1 },
    dungeon = { col = 1, row = 1 },
    underwater = { col = 2, row = 1 },
    camp = { col = 3, row = 1 },
    desert = { col = 0, row = 2 },
    jungle = { col = 1, row = 2 },
    spooky = { col = 2, row = 2 },
    volcanic = { col = 3, row = 2 },
    coastal = { col = 0, row = 3 },
}

-- Discoverable travel scenery collection (excludes temporary activity dioramas sky/ocean/underwater/camp).
---@type AzerotchiBackdropInfo[]
Assets.BACKDROP_CATALOG = {
    { id = "forest", name = "Elwynn Forest", hint = "Starter scenery from Azeroth's lush forests.", starter = true },
    { id = "inn", name = "Tavern Hearth", hint = "Rest inside an inn or capital city with your companion." },
    { id = "snow", name = "Dun Morogh", hint = "Visit a snowy region like Dun Morogh or Winterspring." },
    { id = "desert", name = "The Barrens", hint = "Explore a desert or savanna like The Barrens or Tanaris." },
    { id = "jungle", name = "Stranglethorn Vale", hint = "Venture into a jungle like Stranglethorn Vale or Un'Goro Crater." },
    { id = "spooky", name = "Duskwood", hint = "Brave a shadowy zone like Duskwood, Tirisfal, or Plaguelands." },
    { id = "volcanic", name = "Blackrock Mountain", hint = "Travel to volcanic lands like Searing Gorge or Burning Steppes." },
    { id = "coastal", name = "Westfall Coast", hint = "Stroll along the coast in Westfall, Darkshore, or Azshara." },
    { id = "dungeon", name = "The Deadmines", hint = "Step inside a dungeon or raid instance with your companion." },
}

local BACKDROP_INFO_BY_ID = {}
for i = 1, #Assets.BACKDROP_CATALOG do
    local entry = Assets.BACKDROP_CATALOG[i]
    BACKDROP_INFO_BY_ID[entry.id] = entry
end

---@param backdropId AzerotchiBackdropId
---@return AzerotchiBackdropInfo?
function Assets.GetBackdropInfo(backdropId)
    return BACKDROP_INFO_BY_ID[backdropId]
end

-- Rich catalog of expressive reactions & base states so every WoW event feels distinct.
---@type table<AzerotchiReactionId, AzerotchiReactionDef>
Assets.REACTIONS = {
    -- Persistent base states
    idle = { anim = "idle", overlay = nil, motion = "none", fps = 3, duration = 0, priority = 0 },
    happy = { anim = "happy", overlay = "sparkle", motion = "bob", fps = 5, duration = 0, priority = 0 },
    sleep = { anim = "sleep", overlay = "zzz", motion = "breathe", fps = 2, duration = 0, priority = 0 },
    grumpy = { anim = "grumpy", overlay = "grumpy", motion = "none", fps = 3, duration = 0, priority = 0 },
    walk = { anim = "walk_side", overlay = nil, motion = "bob", fps = 6, duration = 0, priority = 0 },

    -- Gameplay & emote reactions (duration = 0 means persistent until explicitly cleared)
    annoyed = { anim = "grumpy", overlay = "grumpy", motion = "shiver", fps = 6, duration = 4.0, priority = 38 },
    eat = {
        anim = "work_side",
        overlay = "food_bowl",
        motion = "chomp",
        fps = 6,
        duration = 3.5,
        priority = 20,
        petOffsetX = -16,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 18,
        overlayY = -12,
        overlaySize = 34,
    },
    drink = {
        anim = "work_side",
        overlay = "water_bowl",
        motion = "chomp",
        fps = 5,
        duration = 3.5,
        priority = 20,
        petOffsetX = -16,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 18,
        overlayY = -12,
        overlaySize = 34,
    },
    death = { anim = "scared", overlay = "scared", motion = "shiver", fps = 8, duration = 0, priority = 50 },
    sick = {
        anim = "scared",
        overlay = "scared",
        motion = "breathe",
        fps = 4,
        duration = 0,
        priority = 32,
        tint = { 0.66, 0.96, 0.58 },
        overlayTint = { 0.48, 0.98, 0.40 },
    },
    falling = { anim = "scared", overlay = "scared", motion = "shiver", fps = 10, duration = 2.0, priority = 40 },
    dungeon_clear = { anim = "happy", overlay = "confetti", motion = "victory_jump", fps = 8, duration = 6.0, priority = 60 },
    boss_kill = { anim = "happy", overlay = "helm", motion = "hop", fps = 7, duration = 4.0, priority = 45 },
    boss_pull = { anim = "emote", overlay = "helm", motion = "bob", fps = 6, duration = 3.0, priority = 35 },
    quest_complete = { anim = "happy", overlay = "quest", motion = "hop", fps = 7, duration = 4.0, priority = 35 },
    level_up = { anim = "happy", overlay = "star", motion = "victory_jump", fps = 8, duration = 5.5, priority = 55 },
    thanks = { anim = "emote", overlay = "heart", motion = "hop", fps = 6, duration = 3.0, priority = 25 },
    wave = { anim = "emote", overlay = "wave", motion = "bob", fps = 6, duration = 3.0, priority = 25 },
    dance = { anim = "emote", overlay = "music", motion = "dance", fps = 7, duration = 5.0, priority = 30 },
    pet_boop = { anim = "happy", overlay = "heart", motion = "hop", fps = 7, duration = 3.0, priority = 30 },
    fishing = { anim = "idle", overlay = "fish", motion = "bob", fps = 4, duration = 3.5, priority = 15 },
    swimming = {
        anim = "fly_side",
        overlay = "bubbles",
        motion = "swim_float",
        fps = 4,
        duration = 0,
        priority = 26,
        backdrop = "underwater",
        overlayMode = "worn",
        overlayX = 8,
        overlayY = 6,
        overlaySize = 28,
        tint = { 0.82, 0.96, 1.0 },
    },
    boat = {
        anim = "idle",
        overlay = "lifering",
        motion = "bob",
        fps = 3,
        duration = 0,
        priority = 28,
        backdrop = "ocean",
        petOffsetY = 0,
        overlayMode = "worn",
        overlayX = 0,
        overlayY = -18,
        overlaySize = 52,
    },
    flight = {
        anim = "fly_side",
        overlay = "wind",
        motion = "soar",
        fps = 5,
        duration = 0,
        priority = 38,
        backdrop = "sky",
        overlayMode = "worn",
        overlayX = 6,
        overlayY = 6,
        overlaySize = 28,
    },
    landing = { anim = "happy", overlay = "sparkle", motion = "hop", fps = 7, duration = 3.0, priority = 34 },
    campfire = {
        anim = "sit_side",
        overlay = "campfire",
        motion = "breathe",
        fps = 2,
        duration = 0,
        priority = 22,
        backdrop = "camp",
        petOffsetX = -26,
        petOffsetY = -8,
        overlayMode = "scene",
        overlayX = 8,
        overlayY = -8,
        overlaySize = 36,
        tint = { 1.0, 0.88, 0.70 },
    },
    stealth = {
        anim = "walk_side",
        overlay = "stealth",
        motion = "tiptoe",
        fps = 3,
        duration = 0,
        priority = 18,
        tint = { 0.65, 0.72, 0.88 },
    },
    hearthstone = {
        anim = "happy",
        overlay = "hearth",
        motion = "swirl",
        fps = 6,
        duration = 10.0,
        priority = 36,
    },
    mail = { anim = "emote", overlay = "mail", motion = "hop", fps = 6, duration = 3.5, priority = 22 },
    shopping = { anim = "happy", overlay = "coin", motion = "hop", fps = 6, duration = 3.5, priority = 22 },
    combat_tank = {
        anim = "idle",
        overlay = "gear_tank",
        motion = "bob",
        fps = 4,
        duration = 0,
        priority = 24,
        overlayMode = "worn",
        overlayX = 0,
        overlayY = 16,
        overlaySize = 36,
    },
    combat_healer = {
        anim = "idle",
        overlay = "gear_healer",
        motion = "bob",
        fps = 4,
        duration = 0,
        priority = 24,
        overlayMode = "worn",
        overlayX = 0,
        overlayY = 22,
        overlaySize = 34,
    },
    combat_caster = {
        anim = "idle",
        overlay = "gear_caster",
        motion = "bob",
        fps = 4,
        duration = 0,
        priority = 24,
        overlayMode = "worn",
        overlayX = 0,
        overlayY = 18,
        overlaySize = 36,
    },
    combat_hunter = {
        anim = "idle",
        overlay = "gear_hunter",
        motion = "bob",
        fps = 4,
        duration = 0,
        priority = 24,
        overlayMode = "worn",
        overlayX = 0,
        overlayY = 17,
        overlaySize = 36,
    },
    combat_dualwield = {
        anim = "idle",
        overlay = "gear_dualwield",
        motion = "bob",
        fps = 4,
        duration = 0,
        priority = 24,
        overlayMode = "worn",
        overlayX = 0,
        overlayY = 14,
        overlaySize = 34,
    },
    combat_twohand = {
        anim = "idle",
        overlay = "gear_twohand",
        motion = "bob",
        fps = 4,
        duration = 0,
        priority = 24,
        overlayMode = "worn",
        overlayX = 0,
        overlayY = 16,
        overlaySize = 36,
    },
    craft_smith = {
        anim = "work_side",
        overlay = "craft_smith",
        overlayAlt = "craft_smith_2",
        motion = "chomp",
        fps = 5,
        duration = 0,
        priority = 15,
        petOffsetX = -15,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 17,
        overlayY = -10,
        overlaySize = 36,
    },
    craft_tailor = {
        anim = "work_side",
        overlay = "craft_tailor",
        overlayAlt = "craft_tailor_2",
        motion = "chomp",
        fps = 5,
        duration = 0,
        priority = 15,
        petOffsetX = -15,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 17,
        overlayY = -10,
        overlaySize = 36,
    },
    craft_alchemy = {
        anim = "work_side",
        overlay = "craft_alchemy",
        overlayAlt = "craft_alchemy_2",
        motion = "chomp",
        fps = 5,
        duration = 0,
        priority = 15,
        petOffsetX = -15,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 17,
        overlayY = -10,
        overlaySize = 36,
    },
    craft_cooking = {
        anim = "work_side",
        overlay = "craft_cooking",
        overlayAlt = "craft_cooking_2",
        motion = "chomp",
        fps = 5,
        duration = 0,
        priority = 15,
        petOffsetX = -15,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 17,
        overlayY = -10,
        overlaySize = 36,
    },
    craft_engineer = {
        anim = "work_side",
        overlay = "craft_engineer",
        overlayAlt = "craft_engineer_2",
        motion = "chomp",
        fps = 5,
        duration = 0,
        priority = 15,
        petOffsetX = -15,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 17,
        overlayY = -10,
        overlaySize = 36,
    },
    craft_enchant = {
        anim = "work_side",
        overlay = "craft_enchant",
        overlayAlt = "craft_enchant_2",
        motion = "chomp",
        fps = 5,
        duration = 0,
        priority = 15,
        petOffsetX = -15,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 17,
        overlayY = -10,
        overlaySize = 36,
    },
    gather_mining = {
        anim = "work_side",
        overlay = "gather_mining",
        overlayAlt = "gather_mining_2",
        motion = "chomp",
        fps = 5,
        duration = 0,
        priority = 15,
        petOffsetX = -15,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 17,
        overlayY = -10,
        overlaySize = 36,
    },
    gather_herb = {
        anim = "work_side",
        overlay = "gather_herb",
        overlayAlt = "gather_herb_2",
        motion = "chomp",
        fps = 5,
        duration = 0,
        priority = 15,
        petOffsetX = -15,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 17,
        overlayY = -10,
        overlaySize = 36,
    },
    gather_skinning = {
        anim = "work_side",
        overlay = "gather_skinning",
        overlayAlt = "gather_skinning_2",
        motion = "chomp",
        fps = 5,
        duration = 0,
        priority = 15,
        petOffsetX = -15,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 17,
        overlayY = -10,
        overlaySize = 36,
    },
    holiday_winter_veil = {
        anim = "idle",
        overlay = "holiday_winter_hat",
        motion = "none",
        fps = 3,
        duration = 0,
        priority = 5,
        overlayMode = "worn",
        overlayX = 0,
        overlayY = 24,
        overlaySize = 32,
    },
    hatch = { anim = "happy", overlay = "sparkle", motion = "victory_jump", fps = 8, duration = 5.5, priority = 65 },
    evolve = { anim = "happy", overlay = "star", motion = "victory_jump", fps = 8, duration = 5.5, priority = 65 },
}

---Returns texture path and UV texcoords for an egg frame (1..4).
---@param species AzerotchiEggChoice
---@param frameIndex integer
---@return string texture
---@return number u1
---@return number u2
---@return number v1
---@return number v2
function Assets.GetEggTexCoords(species, frameIndex)
    local row = Assets.EGG_ROWS[species] or Assets.EGG_ROWS.mystery
    local col = ((frameIndex - 1) % 4)
    local u1 = col / 4
    local u2 = (col + 1) / 4
    local v1 = row / 16
    local v2 = (row + 1) / 16
    return Assets.TEXTURES.eggs, u1, u2, v1, v2
end

---Returns texture path and UV texcoords for a baby or adult pet frame (1..4).
---@param species AzerotchiSpeciesId
---@param stage "baby"|"adult"
---@param animRow AzerotchiAnimRow
---@param frameIndex integer
---@param flipX? boolean
---@return string texture
---@return number u1
---@return number u2
---@return number v1
---@return number v2
function Assets.GetPetTexCoords(species, stage, animRow, frameIndex, flipX)
    local tex = Assets.TEXTURES.pets[species] or Assets.TEXTURES.pets.gryphon
    local row = Assets.ANIM_ROWS[animRow] or 0
    local colBase = (stage == "adult") and 4 or 0
    local col = colBase + ((frameIndex - 1) % 4)
    local u1 = col / 8
    local u2 = (col + 1) / 8
    local v1 = row / 16
    local v2 = (row + 1) / 16
    if flipX then
        return tex, u2, u1, v1, v2
    end
    return tex, u1, u2, v1, v2
end

---Returns texture path and UV texcoords for a 32x32 reaction overlay icon.
---@param overlayId AzerotchiOverlayId
---@return string? texture
---@return number u1
---@return number u2
---@return number v1
---@return number v2
function Assets.GetOverlayTexCoords(overlayId)
    local idx = Assets.OVERLAY_CELLS[overlayId]
    if idx == nil then
        return nil, 0, 1, 0, 1
    end
    local col = idx % 4
    local row = math.floor(idx / 4)
    return Assets.TEXTURES.overlays, col / 4, (col + 1) / 4, row / 16, (row + 1) / 16
end

---Returns texture path and UV texcoords for a 128x128 zone backdrop.
---@param backdropId AzerotchiBackdropId
---@return string texture
---@return number u1
---@return number u2
---@return number v1
---@return number v2
function Assets.GetBackdropTexCoords(backdropId)
    local cell = Assets.BACKDROP_CELLS[backdropId] or Assets.BACKDROP_CELLS.forest
    return Assets.TEXTURES.backdrops, cell.col / 4, (cell.col + 1) / 4, cell.row / 4, (cell.row + 1) / 4
end

---Returns texture path and UV texcoords for a 32x32 wearable cosmetic (cosmetics.tga or starter combat gear in overlays.tga).
---@param cosmeticId? AzerotchiCosmeticId
---@return string? texture
---@return number u1
---@return number u2
---@return number v1
---@return number v2
function Assets.GetCosmeticTexCoords(cosmeticId)
    local def = ns.Milestones and ns.Milestones.GetCosmeticDef and ns.Milestones.GetCosmeticDef(cosmeticId) or nil
    if not def then
        return nil, 0, 1, 0, 1
    end
    if def.overlayId then
        return Assets.GetOverlayTexCoords(def.overlayId)
    end
    if type(def.cell) ~= "number" then
        return nil, 0, 1, 0, 1
    end
    local idx = def.cell
    local col = idx % 4
    local row = math.floor(idx / 4)
    return Assets.TEXTURES.cosmetics, col / 4, (col + 1) / 4, row / 16, (row + 1) / 16
end

-- Extensible WoW holiday calendar (supports year-wrap ranges like Dec 15 - Jan 2).
---@type AzerotchiHolidayDef[]
Assets.HOLIDAYS = {
    {
        id = "winter_veil",
        name = "Feast of Winter Veil",
        startMonth = 12,
        startDay = 15,
        endMonth = 1,
        endDay = 2,
        reactionId = "holiday_winter_veil",
        hatOverlay = "holiday_winter_hat",
        snackOverlay = "holiday_gingerbread",
        soundCue = "winter_veil",
        bubbles = { "Happy Winter Veil!", "Ho ho!", "*jingle jingle*" },
    },
}

local HOLIDAY_BY_ID = {}
for i = 1, #Assets.HOLIDAYS do
    HOLIDAY_BY_ID[Assets.HOLIDAYS[i].id] = Assets.HOLIDAYS[i]
end

---@param holidayId? AzerotchiHolidayId
---@return AzerotchiHolidayDef?
function Assets.GetHolidayDef(holidayId)
    if type(holidayId) ~= "string" then
        return nil
    end
    return HOLIDAY_BY_ID[holidayId]
end

---@param v any
---@return boolean
local function isSecretVal(v)
    return type(issecretvalue) == "function" and issecretvalue(v) == true
end

---Reads the current calendar month and day via C_DateAndTime.GetCurrentCalendarTime (with date("*t") fallback).
---@return integer? month
---@return integer? monthDay
function Assets.GetCurrentDate()
    if type(C_DateAndTime) == "table" and type(C_DateAndTime.GetCurrentCalendarTime) == "function" then
        local ok, cal = pcall(C_DateAndTime.GetCurrentCalendarTime)
        if ok and not isSecretVal(cal) and type(cal) == "table" then
            local m = cal.month
            local d = cal.monthDay
            if not isSecretVal(m) and not isSecretVal(d) and type(m) == "number" and type(d) == "number" then
                return m, d
            end
        end
    end
    if type(date) == "function" then
        local ok, dt = pcall(date, "*t")
        if ok and type(dt) == "table" and type(dt.month) == "number" and type(dt.day) == "number" then
            return dt.month, dt.day
        end
    end
    return nil, nil
end

---@param month integer
---@param day integer
---@param def AzerotchiHolidayDef
---@return boolean
local function isDateInHoliday(month, day, def)
    local cur = month * 100 + day
    local startVal = def.startMonth * 100 + def.startDay
    local endVal = def.endMonth * 100 + def.endDay
    if startVal <= endVal then
        return cur >= startVal and cur <= endVal
    end
    -- Year-wrapping range (e.g. Dec 15 .. Jan 2)
    return cur >= startVal or cur <= endVal
end

---Returns the currently active WoW holiday ID (respecting holidayMode setting and optional test date override).
---@param dateOverride? { month: integer, monthDay: integer }
---@param modeOverride? AzerotchiHolidayMode
---@return AzerotchiHolidayId?
function Assets.GetActiveHoliday(dateOverride, modeOverride)
    local mode = modeOverride
    if mode == nil and ns.Store and ns.Store.GetSettings then
        mode = ns.Store.GetSettings().holidayMode or "auto"
    end
    if mode == "off" then
        return nil
    end
    if type(mode) == "string" and mode ~= "auto" and HOLIDAY_BY_ID[mode] then
        return mode --[[@as AzerotchiHolidayId]]
    end
    local m, d
    if type(dateOverride) == "table" then
        m, d = dateOverride.month, dateOverride.monthDay
    else
        m, d = Assets.GetCurrentDate()
    end
    if type(m) ~= "number" or type(d) ~= "number" then
        return nil
    end
    for i = 1, #Assets.HOLIDAYS do
        if isDateInHoliday(m, d, Assets.HOLIDAYS[i]) then
            return Assets.HOLIDAYS[i].id
        end
    end
    return nil
end

-- Outdoor backdrops that receive server-time Day/Night sky lighting (#322).
-- Indoor/fixed-mood scenes (inn, dungeon, underwater, camp, spooky, volcanic) stay neutral.
---@type table<AzerotchiBackdropId, boolean>
Assets.OUTDOOR_BACKDROPS = {
    forest = true,
    snow = true,
    desert = true,
    jungle = true,
    coastal = true,
    sky = true,
    ocean = true,
}

-- Outdoor biomes that display soft drifting fireflies at night (#322).
---@type table<AzerotchiBackdropId, boolean>
Assets.FIREFLY_BACKDROPS = {
    forest = true,
    jungle = true,
    coastal = true,
}

Assets.DIEL_TRANSITION_SECONDS = 60

---@type boolean?
local dielIsDay = nil
---@type { toDay: boolean, startedAt: number, duration: number }?
local dielTransition = nil

local function getMonoClock(nowOverride)
    if type(nowOverride) == "number" then
        return nowOverride
    end
    if type(GetTime) == "function" then
        local ok, t = pcall(GetTime)
        if ok and type(t) == "number" then
            return t
        end
    end
    return 0
end

---@param backdropId? AzerotchiBackdropId
---@return boolean
function Assets.IsOutdoorBackdrop(backdropId)
    return backdropId ~= nil and Assets.OUTDOOR_BACKDROPS[backdropId] == true
end

---Reads WoW: Forever's live in-world diel cycle (`C_DateAndTime.IsDayTime()`) safely.
---Returns `true` (day), `false` (night), or `nil` when the API is unavailable/secret.
---@return boolean?
function Assets.GetDielIsDayTime()
    if C_DateAndTime and type(C_DateAndTime.IsDayTime) == "function" then
        local ok, isDay = pcall(C_DateAndTime.IsDayTime)
        if ok and type(isDay) == "boolean" then
            local sec = (type(issecretvalue) == "function") and issecretvalue(isDay)
            if not sec then
                return isDay
            end
        end
    end
    return nil
end

---Records an in-world `DIEL_CYCLE_CHANGED` flip and starts a smooth Dawn/Sunset transition.
---@param isDayTime any
---@param nowOverride? number
function Assets.OnDielCycleChanged(isDayTime, nowOverride)
    if type(issecretvalue) == "function" and issecretvalue(isDayTime) then
        return
    end
    if type(isDayTime) ~= "boolean" then
        return
    end
    if dielIsDay ~= nil and dielIsDay ~= isDayTime then
        dielTransition = {
            toDay = isDayTime,
            startedAt = getMonoClock(nowOverride),
            duration = Assets.DIEL_TRANSITION_SECONDS,
        }
    end
    dielIsDay = isDayTime
end

function Assets.ResetDielStateForTest()
    dielIsDay = nil
    dielTransition = nil
end

---Reads the server game clock safely (GetGameTime with date fallback).
---@return integer hour
---@return integer minute
function Assets.GetGameClock()
    if type(GetGameTime) == "function" then
        local ok, h, m = pcall(GetGameTime)
        if ok and type(h) == "number" and type(m) == "number" then
            local sec = (type(issecretvalue) == "function") and (issecretvalue(h) or issecretvalue(m))
            if not sec then
                return math.floor(h) % 24, math.floor(m) % 60
            end
        end
    end
    if type(date) == "function" then
        local ok, t = pcall(date, "*t")
        if ok and type(t) == "table" and type(t.hour) == "number" and type(t.min) == "number" then
            return math.floor(t.hour) % 24, math.floor(t.min) % 60
        end
    end
    return 12, 0
end

local function lerp(a, b, t)
    return a + (b - a) * t
end

---@param u number 0..1 progress through dawn (Night -> Dawn -> Day)
---@return AzerotchiDayNightState
local function evalDawnTransition(u)
    if u < 0.5 then
        local k = u / 0.5
        return {
            phase = "dawn",
            r = lerp(0.46, 1.0, k),
            g = lerp(0.54, 0.86, k),
            b = lerp(0.78, 0.78, k),
            starAlpha = lerp(1.0, 0.2, k),
            fireflyAlpha = lerp(0.8, 0.0, k),
        }
    else
        local k = (u - 0.5) / 0.5
        return {
            phase = "dawn",
            r = 1.0,
            g = lerp(0.86, 1.0, k),
            b = lerp(0.78, 1.0, k),
            starAlpha = lerp(0.2, 0.0, k),
            fireflyAlpha = 0,
        }
    end
end

---@param u number 0..1 progress through sunset (Day -> Sunset -> Night)
---@return AzerotchiDayNightState
local function evalSunsetTransition(u)
    if u < 0.5 then
        local k = u / 0.5
        return {
            phase = "sunset",
            r = 1.0,
            g = lerp(1.0, 0.76, k),
            b = lerp(1.0, 0.58, k),
            starAlpha = lerp(0.0, 0.25, k),
            fireflyAlpha = lerp(0.0, 0.45, k),
        }
    else
        local k = (u - 0.5) / 0.5
        return {
            phase = "sunset",
            r = lerp(1.0, 0.46, k),
            g = lerp(0.76, 0.54, k),
            b = lerp(0.58, 0.78, k),
            starAlpha = lerp(0.25, 1.0, k),
            fireflyAlpha = lerp(0.45, 1.0, k),
        }
    end
end

---Computes smooth outdoor sky tinting and night star/firefly opacity (#322).
---Prefers WoW: Forever's in-world diel cycle (`C_DateAndTime.IsDayTime()` + `DIEL_CYCLE_CHANGED`
---with smooth Dawn/Sunset transitions), falling back to `GetGameTime()` when unavailable.
---@param hourOverride? number
---@param minuteOverride? number
---@param nowOverride? number
---@return AzerotchiDayNightState
function Assets.GetDayNightState(hourOverride, minuteOverride, nowOverride)
    -- 1) Live in-world diel cycle (unless caller explicitly requests a clock override)
    if type(hourOverride) ~= "number" then
        local liveIsDay = Assets.GetDielIsDayTime()
        if liveIsDay ~= nil then
            if dielIsDay == nil then
                dielIsDay = liveIsDay
            elseif liveIsDay ~= dielIsDay then
                Assets.OnDielCycleChanged(liveIsDay, nowOverride)
            end
        end
        if dielIsDay ~= nil then
            if dielTransition then
                local now = getMonoClock(nowOverride)
                local elapsed = math.max(0, now - dielTransition.startedAt)
                local dur = dielTransition.duration > 0 and dielTransition.duration or Assets.DIEL_TRANSITION_SECONDS
                if elapsed < dur then
                    local u = elapsed / dur
                    if dielTransition.toDay then
                        return evalDawnTransition(u)
                    else
                        return evalSunsetTransition(u)
                    end
                else
                    dielTransition = nil
                end
            end
            if dielIsDay then
                return { phase = "day", r = 1.0, g = 1.0, b = 1.0, starAlpha = 0, fireflyAlpha = 0 }
            else
                return { phase = "night", r = 0.46, g = 0.54, b = 0.78, starAlpha = 1.0, fireflyAlpha = 1.0 }
            end
        end
    end

    -- 2) Fallback: 24-hour clock curve (GetGameTime / date / explicit hourOverride)
    local h, m
    if type(hourOverride) == "number" then
        h = hourOverride
        m = type(minuteOverride) == "number" and minuteOverride or 0
    else
        h, m = Assets.GetGameClock()
    end
    local tHours = (h + (m / 60)) % 24

    if tHours >= 7.5 and tHours < 17.5 then
        return { phase = "day", r = 1.0, g = 1.0, b = 1.0, starAlpha = 0, fireflyAlpha = 0 }
    elseif tHours >= 5.0 and tHours < 7.5 then
        return evalDawnTransition((tHours - 5.0) / 2.5)
    elseif tHours >= 17.5 and tHours < 20.0 then
        return evalSunsetTransition((tHours - 17.5) / 2.5)
    else
        return { phase = "night", r = 0.46, g = 0.54, b = 0.78, starAlpha = 1.0, fireflyAlpha = 1.0 }
    end
end

-- Live in-world weather support (C_Weather.GetCurrentWeather + WEATHER_CHANGED) (#328)
Assets.WEATHER_BUBBLES = {
    clear = {},
    rain = { "*splish splash*", "Raindrops!", "Cozy rain!" },
    snow = { "*brrr!*", "Snowflakes!", "So snowy!" },
    sandstorm = { "*cough* Dusty!", "Hold onto your hat!", "So windy!" },
}

---@param rawType any
---@return AzerotchiWeatherKind
function Assets.NormalizeWeatherType(rawType)
    if rawType == nil then
        return "clear"
    end
    if type(issecretvalue) == "function" and issecretvalue(rawType) then
        return "clear"
    end
    -- Resolve Enum.WeatherType reverse lookup if present on the client
    if type(rawType) == "number" and type(Enum) == "table" and type(Enum.WeatherType) == "table" then
        for name, val in pairs(Enum.WeatherType) do
            if val == rawType and type(name) == "string" then
                rawType = name
                break
            end
        end
    end
    if type(rawType) == "number" then
        if rawType == 1 then
            return "rain"
        elseif rawType == 2 then
            return "snow"
        elseif rawType == 3 then
            return "sandstorm"
        end
        return "clear"
    end
    if type(rawType) == "string" then
        local lower = string.lower(rawType)
        if string.find(lower, "sand", 1, true) or string.find(lower, "dust", 1, true) or string.find(lower, "ash", 1, true) then
            return "sandstorm"
        elseif string.find(lower, "snow", 1, true) or string.find(lower, "blizzard", 1, true) or string.find(lower, "frost", 1, true) or string.find(lower, "flurr", 1, true) then
            return "snow"
        elseif string.find(lower, "rain", 1, true) or string.find(lower, "drizzle", 1, true) or string.find(lower, "storm", 1, true) or string.find(lower, "thunder", 1, true) then
            return "rain"
        end
    end
    return "clear"
end

---@param kind AzerotchiWeatherKind
---@param intensity number
---@return number r, number g, number b
local function weatherSkyTint(kind, intensity)
    local k = math.max(0, math.min(1, intensity))
    if kind == "rain" then
        return lerp(1.0, 0.84, k), lerp(1.0, 0.88, k), lerp(1.0, 0.96, k)
    elseif kind == "snow" then
        return lerp(1.0, 0.92, k), lerp(1.0, 0.95, k), 1.0
    elseif kind == "sandstorm" then
        return 1.0, lerp(1.0, 0.86, k), lerp(1.0, 0.68, k)
    end
    return 1.0, 1.0, 1.0
end

---Reads live in-world weather safely via `C_Weather.GetCurrentWeather()` (#328).
---@param overrideState? { type?: any, kind?: AzerotchiWeatherKind, intensity?: number }
---@return AzerotchiWeatherState
function Assets.GetWeatherState(overrideState)
    local rawType = nil
    local rawIntensity = nil
    if type(overrideState) == "table" then
        rawType = overrideState.kind or overrideState.type
        rawIntensity = overrideState.intensity
    elseif C_Weather and type(C_Weather.GetCurrentWeather) == "function" then
        local ok, info = pcall(C_Weather.GetCurrentWeather)
        if ok and type(info) == "table" then
            local secInfo = (type(issecretvalue) == "function") and issecretvalue(info)
            if not secInfo then
                rawType = info.type
                rawIntensity = info.intensity
            end
        end
    end

    local kind = Assets.NormalizeWeatherType(rawType)
    if kind == "clear" then
        return { kind = "clear", intensity = 0, tintR = 1.0, tintG = 1.0, tintB = 1.0 }
    end

    local intensity = 0.6
    if type(rawIntensity) == "number" then
        local secInt = (type(issecretvalue) == "function") and issecretvalue(rawIntensity)
        if not secInt then
            intensity = math.max(0, math.min(1, rawIntensity))
        end
    end
    if intensity <= 0.01 then
        return { kind = "clear", intensity = 0, tintR = 1.0, tintG = 1.0, tintB = 1.0 }
    end

    local tr, tg, tb = weatherSkyTint(kind, intensity)
    return {
        kind = kind,
        intensity = intensity,
        tintR = tr,
        tintG = tg,
        tintB = tb,
    }
end
