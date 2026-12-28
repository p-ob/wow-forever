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
    shellRunes = TEX_ROOT .. "shell_runes.tga",
    shellButtons = TEX_ROOT .. "shell_buttons.tga",
    backdrops = TEX_ROOT .. "backdrops_storybook.tga",
    overlays = TEX_ROOT .. "overlays_storybook.tga",
    particles = TEX_ROOT .. "particles_storybook.tga",
    cosmetics = TEX_ROOT .. "cosmetics_storybook.tga",
    milestoneIcons = TEX_ROOT .. "milestone_icons.tga",
    eggs = TEX_ROOT .. "eggs_storybook.tga",
    pets = {
        gryphon = SPECIES_ROOT .. "gryphon\\sprite_storybook.tga",
        wyvern = SPECIES_ROOT .. "wyvern\\sprite_storybook.tga",
        moonkin = SPECIES_ROOT .. "moonkin\\sprite_storybook.tga",
        whelpling = SPECIES_ROOT .. "whelpling\\sprite_storybook.tga",
        murloc = SPECIES_ROOT .. "murloc\\sprite_storybook.tga",
        ram = SPECIES_ROOT .. "ram\\sprite_storybook.tga",
        clockwork = SPECIES_ROOT .. "clockwork\\sprite_storybook.tga",
        wolf = SPECIES_ROOT .. "wolf\\sprite_storybook.tga",
        raptor = SPECIES_ROOT .. "raptor\\sprite_storybook.tga",
        duskbat = SPECIES_ROOT .. "duskbat\\sprite_storybook.tga",
        galestrider = SPECIES_ROOT .. "galestrider\\sprite_storybook.tga",
        gnoll = SPECIES_ROOT .. "gnoll\\sprite_storybook.tga",
        corehound = SPECIES_ROOT .. "corehound\\sprite_storybook.tga",
        onyxian = SPECIES_ROOT .. "onyxian\\sprite_storybook.tga",
        firelord = SPECIES_ROOT .. "firelord\\sprite_storybook.tga",
        pug = SPECIES_ROOT .. "pug\\sprite_storybook.tga",
        skyborne_bear = SPECIES_ROOT .. "skyborne_bear\\sprite_storybook.tga",
    },
}

-- Storybook sprite sheet and atlas registries (#461). All assets resolve with
-- LINEAR filtering and bleed-free UV gutter insets; wearable placement comes from
-- baked rig sockets in STORYBOOK_RIGS (generated Species\<id>\StorybookRig.lua, #469).
---@type table<AzerotchiSpeciesId, AzerotchiStorybookPetEntry>
Assets.STORYBOOK_PETS = {
    gryphon = {
        texture = SPECIES_ROOT .. "gryphon\\sprite_storybook.tga",
        cols = 8,
        rows = 20,
        cellWidth = 128,
        cellHeight = 128,
        gutterPx = 2,
    },
    ram = {
        texture = SPECIES_ROOT .. "ram\\sprite_storybook.tga",
        cols = 8,
        rows = 20,
        cellWidth = 128,
        cellHeight = 128,
        gutterPx = 2,
    },
    clockwork = {
        texture = SPECIES_ROOT .. "clockwork\\sprite_storybook.tga",
        cols = 8,
        rows = 20,
        cellWidth = 128,
        cellHeight = 128,
        gutterPx = 2,
    },
    wolf = {
        texture = SPECIES_ROOT .. "wolf\\sprite_storybook.tga",
        cols = 8,
        rows = 20,
        cellWidth = 128,
        cellHeight = 128,
        gutterPx = 2,
    },
    pug = {
        texture = SPECIES_ROOT .. "pug\\sprite_storybook.tga",
        cols = 8,
        rows = 20,
        cellWidth = 128,
        cellHeight = 128,
        gutterPx = 2,
    },
    wyvern = {
        texture = SPECIES_ROOT .. "wyvern\\sprite_storybook.tga",
        cols = 8,
        rows = 20,
        cellWidth = 128,
        cellHeight = 128,
        gutterPx = 2,
    },
    moonkin = {
        texture = SPECIES_ROOT .. "moonkin\\sprite_storybook.tga",
        cols = 8,
        rows = 20,
        cellWidth = 128,
        cellHeight = 128,
        gutterPx = 2,
    },
    duskbat = {
        texture = SPECIES_ROOT .. "duskbat\\sprite_storybook.tga",
        cols = 8,
        rows = 20,
        cellWidth = 128,
        cellHeight = 128,
        gutterPx = 2,
    },
    galestrider = {
        texture = SPECIES_ROOT .. "galestrider\\sprite_storybook.tga",
        cols = 8,
        rows = 20,
        cellWidth = 128,
        cellHeight = 128,
        gutterPx = 2,
    },
    raptor = {
        texture = SPECIES_ROOT .. "raptor\\sprite_storybook.tga",
        cols = 8,
        rows = 20,
        cellWidth = 128,
        cellHeight = 128,
        gutterPx = 2,
    },
    murloc = {
        texture = SPECIES_ROOT .. "murloc\\sprite_storybook.tga",
        cols = 8,
        rows = 20,
        cellWidth = 128,
        cellHeight = 128,
        gutterPx = 2,
    },
    gnoll = {
        texture = SPECIES_ROOT .. "gnoll\\sprite_storybook.tga",
        cols = 8,
        rows = 20,
        cellWidth = 128,
        cellHeight = 128,
        gutterPx = 2,
    },
    whelpling = {
        texture = SPECIES_ROOT .. "whelpling\\sprite_storybook.tga",
        cols = 8,
        rows = 20,
        cellWidth = 128,
        cellHeight = 128,
        gutterPx = 2,
    },
    onyxian = {
        texture = SPECIES_ROOT .. "onyxian\\sprite_storybook.tga",
        cols = 8,
        rows = 20,
        cellWidth = 128,
        cellHeight = 128,
        gutterPx = 2,
    },
    corehound = {
        texture = SPECIES_ROOT .. "corehound\\sprite_storybook.tga",
        cols = 8,
        rows = 20,
        cellWidth = 128,
        cellHeight = 128,
        gutterPx = 2,
    },
    firelord = {
        texture = SPECIES_ROOT .. "firelord\\sprite_storybook.tga",
        cols = 8,
        rows = 20,
        cellWidth = 128,
        cellHeight = 128,
        gutterPx = 2,
    },
    skyborne_bear = {
        texture = SPECIES_ROOT .. "skyborne_bear\\sprite_storybook.tga",
        cols = 8,
        rows = 20,
        cellWidth = 128,
        cellHeight = 128,
        gutterPx = 2,
    },
}
-- Baked per-stage/per-pose/per-frame rig sockets (crown, eyes, neck, hull) keyed by species.
-- Populated by the generated Species\<id>\StorybookRig.lua files loaded right after this module.
---@type table<AzerotchiSpeciesId, AzerotchiStorybookRig>
Assets.STORYBOOK_RIGS = {}
---@type table<AzerotchiBackdropId, AzerotchiStorybookBackdropEntry>
Assets.STORYBOOK_BACKDROPS = {
    forest     = { texture = TEX_ROOT .. "backdrops_storybook.tga", col = 0, row = 0, cols = 4, rows = 4, texWidth = 1024, texHeight = 1024, gutterPx = 2 },
    inn        = { texture = TEX_ROOT .. "backdrops_storybook.tga", col = 1, row = 0, cols = 4, rows = 4, texWidth = 1024, texHeight = 1024, gutterPx = 2 },
    sky        = { texture = TEX_ROOT .. "backdrops_storybook.tga", col = 2, row = 0, cols = 4, rows = 4, texWidth = 1024, texHeight = 1024, gutterPx = 2 },
    ocean      = { texture = TEX_ROOT .. "backdrops_storybook.tga", col = 3, row = 0, cols = 4, rows = 4, texWidth = 1024, texHeight = 1024, gutterPx = 2 },
    snow       = { texture = TEX_ROOT .. "backdrops_storybook.tga", col = 0, row = 1, cols = 4, rows = 4, texWidth = 1024, texHeight = 1024, gutterPx = 2 },
    dungeon    = { texture = TEX_ROOT .. "backdrops_storybook.tga", col = 1, row = 1, cols = 4, rows = 4, texWidth = 1024, texHeight = 1024, gutterPx = 2 },
    underwater = { texture = TEX_ROOT .. "backdrops_storybook.tga", col = 2, row = 1, cols = 4, rows = 4, texWidth = 1024, texHeight = 1024, gutterPx = 2 },
    camp       = { texture = TEX_ROOT .. "backdrops_storybook.tga", col = 3, row = 1, cols = 4, rows = 4, texWidth = 1024, texHeight = 1024, gutterPx = 2 },
    desert     = { texture = TEX_ROOT .. "backdrops_storybook.tga", col = 0, row = 2, cols = 4, rows = 4, texWidth = 1024, texHeight = 1024, gutterPx = 2 },
    jungle     = { texture = TEX_ROOT .. "backdrops_storybook.tga", col = 1, row = 2, cols = 4, rows = 4, texWidth = 1024, texHeight = 1024, gutterPx = 2 },
    spooky     = { texture = TEX_ROOT .. "backdrops_storybook.tga", col = 2, row = 2, cols = 4, rows = 4, texWidth = 1024, texHeight = 1024, gutterPx = 2 },
    volcanic   = { texture = TEX_ROOT .. "backdrops_storybook.tga", col = 3, row = 2, cols = 4, rows = 4, texWidth = 1024, texHeight = 1024, gutterPx = 2 },
    coastal    = { texture = TEX_ROOT .. "backdrops_storybook.tga", col = 0, row = 3, cols = 4, rows = 4, texWidth = 1024, texHeight = 1024, gutterPx = 2 },
    graveyard  = { texture = TEX_ROOT .. "backdrops_storybook.tga", col = 1, row = 3, cols = 4, rows = 4, texWidth = 1024, texHeight = 1024, gutterPx = 2 },
    zephras    = { texture = TEX_ROOT .. "backdrops_storybook.tga", col = 2, row = 3, cols = 4, rows = 4, texWidth = 1024, texHeight = 1024, gutterPx = 2 },
}
-- Storybook wearables are stamped by art/process_storybook_cosmetics.ps1 so each cell's contact
-- rim sits on Paperdoll.CANONICAL_RIM for its socket (canonicalRim = true): placement on rigged
-- species comes entirely from the rig socket, with no per-item overlayX / overlayY offsets (#469).
-- Rows 0..13: all 14 casual/holiday/prestige cosmetics; rows 14..19: all 6 starter combat helms
-- (giving combat outfits full 360-degree front/side/back views in Wardrobe previews too).
---@type table<AzerotchiCosmeticId, AzerotchiStorybookCosmeticEntry>
Assets.STORYBOOK_COSMETICS = {}
do
    local COS_TEX = TEX_ROOT .. "cosmetics_storybook.tga"
    ---@type { id: AzerotchiCosmeticId, row: integer, size: number, sideSize?: number, ox?: number, oy?: number, sx?: number, sy?: number }[]
    local COS_ROWS = {
        { id = "dungeon_crown",      row = 0,  size = 32, sideSize = 27 },
        { id = "tavern_scarf",       row = 1,  size = 31, sideSize = 29, ox = 0, oy = -16, sx = 4, sy = -13 },
        { id = "winter_hat",         row = 2,  size = 48, sideSize = 31 },
        { id = "laurel_wreath",      row = 3,  size = 33, sideSize = 27 },
        { id = "champion_halo",      row = 4,  size = 28, sideSize = 24 },
        { id = "explorer_goggles",   row = 5,  size = 25, sideSize = 15 },
        { id = "adventurer_cap",     row = 6,  size = 43, sideSize = 35 },
        { id = "angler_hat",         row = 7,  size = 37, sideSize = 31 },
        { id = "artisan_loupe",      row = 8,  size = 24, sideSize = 15 },
        { id = "kobold_candle",      row = 9,  size = 35, sideSize = 30 },
        { id = "elder_starlight",    row = 10, size = 32, sideSize = 26 },
        { id = "legend_solar_crown", row = 11, size = 32, sideSize = 24 },
        { id = "paper_partyhat",     row = 12, size = 32, sideSize = 27 },
        { id = "brewfest_hat",       row = 13, size = 38, sideSize = 31 },
        { id = "gear_tank",          row = 14, size = 38, sideSize = 34 },
        { id = "gear_healer",        row = 15, size = 46, sideSize = 38 },
        { id = "gear_caster",        row = 16, size = 46, sideSize = 38 },
        { id = "gear_hunter",        row = 17, size = 45, sideSize = 36 },
        { id = "gear_dualwield",     row = 18, size = 45, sideSize = 36 },
        { id = "gear_twohand",       row = 19, size = 37, sideSize = 33 },
        { id = "firelord_helm",       row = 20, size = 42, sideSize = 35 },
        { id = "pumpkin_hat",         row = 21, size = 38, sideSize = 31 },
        { id = "brewfest_alpine_hat", row = 22, size = 40, sideSize = 33 },
        { id = "lunar_jade_medallion", row = 23, size = 33, sideSize = 30, ox = 0, oy = -16, sx = 4, sy = -13 },
    }
    for i = 1, #COS_ROWS do
        local c = COS_ROWS[i]
        local base = c.row * 4
        Assets.STORYBOOK_COSMETICS[c.id] = {
            texture = COS_TEX,
            cell = base,
            sideCell = base + 1,
            backCell = base + 2,
            cols = 4,
            rows = 24,
            cellWidth = 64,
            cellHeight = 64,
            gutterPx = 2,
            overlayX = c.ox,
            overlayY = c.oy,
            sideOverlayX = c.sx,
            sideOverlayY = c.sy,
            overlaySize = c.size,
            sideOverlaySize = c.sideSize,
            canonicalRim = true,
        }
    end
end
---@type table<AzerotchiEggChoice, AzerotchiStorybookEggEntry>
Assets.STORYBOOK_EGGS = {}
---@type table<AzerotchiOverlayId, AzerotchiStorybookOverlayEntry>
Assets.STORYBOOK_OVERLAYS = {}
---@type AzerotchiStorybookBackdropEntry?
Assets.STORYBOOK_DAYCARE_PLAYPEN = {
    texture = TEX_ROOT .. "daycare_playpen_storybook.tga",
    u1 = 0,
    u2 = 448 / 512,
    v1 = 0,
    v2 = 1,
}

---Computes UV coordinates for a cell in a LINEAR-filtered atlas with optional gutter padding
---so bilinear sampling never bleeds across neighboring cell edges (#461).
---@param col integer
---@param row integer
---@param cols integer
---@param rows integer
---@param texW number
---@param texH number
---@param gutterPx number
---@param flipX? boolean
---@return number u1
---@return number u2
---@return number v1
---@return number v2
local function computeCellUVs(col, row, cols, rows, texW, texH, gutterPx, flipX)
    local u1 = col / cols
    local u2 = (col + 1) / cols
    local v1 = row / rows
    local v2 = (row + 1) / rows
    if gutterPx and gutterPx > 0 and texW > 0 and texH > 0 then
        local padU = gutterPx / texW
        local padV = gutterPx / texH
        if (u2 - u1) > (padU * 2) then
            u1 = u1 + padU
            u2 = u2 - padU
        end
        if (v2 - v1) > (padV * 2) then
            v1 = v1 + padV
            v2 = v2 - padV
        end
    end
    if flipX then
        return u2, u1, v1, v2
    end
    return u1, u2, v1, v2
end

-- Row index (0-based) in eggs_storybook.tga (4 cols x 18 rows of 128x128).
Assets.EGG_ROW_COUNT = 18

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
    gnoll = 12,
    corehound = 13,
    onyxian = 14,
    firelord = 15,
    pug = 16,
    skyborne_bear = 17,
}

-- Register all 18 Storybook companion eggs (4x18 of 128x128, 2px gutters, Phase 3 #461)
for eggChoice, eggRow in pairs(Assets.EGG_ROWS) do
    Assets.STORYBOOK_EGGS[eggChoice] = {
        texture = TEX_ROOT .. "eggs_storybook.tga",
        row = eggRow,
        cols = 4,
        rows = 18,
        cellWidth = 128,
        cellHeight = 128,
        gutterPx = 2,
    }
end

-- Row index (0-based) in Species/<species>/sprite_storybook.tga (8 cols x 20 rows of 128x128).
-- Cols 0..3 = baby, Cols 4..7 = adult.
Assets.ANIM_ROW_COUNT = 20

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
    idle_back = 12,
    dance = 13,
    death = 14,
    spirit = 15,
    idle_look = 16,
    idle_stretch = 17,
    idle_fidget = 18,
    idle_groom = 19,
}

-- Varied idle behaviors cycled smoothly from neutral idle at cycle boundaries (#395).
-- Every row starts (frame 1) and ends (frame 4) on the neutral idle silhouette for seamless transitions.
---@type { anim: AzerotchiAnimRow, fps: number }[]
Assets.IDLE_VARIANTS = {
    { anim = "idle_look", fps = 2.5 },
    { anim = "idle_stretch", fps = 2.4 },
    { anim = "idle_fidget", fps = 3.4 },
    { anim = "idle_groom", fps = 2.6 },
}

-- Cell index (0..3) in shell_buttons.tga (4x1 strip of 64x64 LINEAR embossed metallic glyphs).
---@type table<AzerotchiShellButtonGlyph, integer>
Assets.SHELL_BUTTON_CELLS = {
    feed = 0,
    pet = 1,
    nap = 2,
    highlight = 3,
}

-- Cell index (0..75) in overlays_storybook.tga (4x19 grid of 64x64).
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
    rotate_arrow = 55,
    hearth_flame = 56,
    tumbleseaweed = 57,
    tumblesnowball = 58,
    tumbleember = 59,
    spirit_wisp = 60,
    spooky_mist = 61,
    lock_closed = 62,
    chat_bubble = 63,
    rps_rock = 64,
    rps_paper = 65,
    rps_scissors = 66,
    disco_ball = 67,
    toy_yarn = 68,
    toy_dummy = 69,
    toy_dummy_hit = 70,
    toy_sparkler = 71,
    toy_sparkler_2 = 72,
    toy_tonk = 73,
    toy_zeppelin = 74,
    toy_plush = 75,
    holiday_candy_corn = 76,
    holiday_pretzel = 77,
    holiday_firework = 78,
}

-- Cell index (0..12) in particles_storybook.tga (4x4 grid of 64x64 LINEAR atmospheric sprites, 2px gutters).
---@type table<AzerotchiParticleId, integer>
Assets.PARTICLE_CELLS = {
    raindrop = 0,
    snowflake = 1,
    snow_puff = 2,
    wind_wisp = 3,
    cloud_1 = 4,
    cloud_2 = 5,
    smoke_puff = 6,
    soft_glow = 7,
    star = 8,
    bubble = 9,
    water_glint = 10,
    butterfly_open = 11,
    butterfly_closed = 12,
}

---Returns texture path, UV coords, and LINEAR filter mode for an atmospheric/weather particle sprite.
---@param particleId AzerotchiParticleId
---@param flipX? boolean
---@return string? texture, number u1, number u2, number v1, number v2, AzerotchiFilterMode filter
function Assets.GetParticleTexCoords(particleId, flipX)
    local cell = Assets.PARTICLE_CELLS[particleId]
    if cell == nil then
        return nil, 0, 1, 0, 1, "LINEAR"
    end
    local col = cell % 4
    local row = math.floor(cell / 4)
    local u1, u2, v1, v2 = computeCellUVs(col, row, 4, 4, 256, 256, 2, flipX)
    return Assets.TEXTURES.particles, u1, u2, v1, v2, "LINEAR"
end

-- Register all 79 Storybook reaction, combat-helm, scene, holiday & companion-toy overlays (4x20 of 64x64, 2px gutters, Phase 3 #461, #436, #324, #325).
-- Worn overlays (combat helms, swim snorkel, flight goggles, rowboat hull, Winter Veil hat) are stamped by
-- art/process_storybook_overlays.ps1 to their socket's canonical contact rim (canonicalRim = true, #469).
do
    local OV_TEX = TEX_ROOT .. "overlays_storybook.tga"
    ---@type table<AzerotchiOverlayId, number>
    local WORN_OVERLAY_SIZE = {
        wind               = 15,
        lifering           = 70,
        bubbles            = 23,
        gear_tank          = 38,
        gear_healer        = 46,
        gear_caster        = 46,
        gear_hunter        = 45,
        gear_dualwield     = 45,
        gear_twohand       = 37,
        holiday_winter_hat = 48,
    }
    for ovId, ovCell in pairs(Assets.OVERLAY_CELLS) do
        local wornSz = WORN_OVERLAY_SIZE[ovId]
        Assets.STORYBOOK_OVERLAYS[ovId] = {
            texture = OV_TEX,
            cell = ovCell,
            cols = 4,
            rows = 20,
            cellWidth = 64,
            cellHeight = 64,
            gutterPx = 2,
            overlaySize = wornSz,
            canonicalRim = (wornSz ~= nil) or nil,
        }
    end
end

-- Unlockable Companion Toys (#324). Hatched companions spontaneously pull out unlocked toys
-- inside the shell, on UI perches (when roamAllowed = true), and during visiting playdates.
---@type AzerotchiToyDef[]
Assets.TOY_CATALOG = {
    {
        id = "yarn_ball",
        name = "Bouncing Yarn Ball",
        desc = "A plump ball of spun wool for pouncing and batting around.",
        overlayId = "toy_yarn",
        roamAllowed = true,
        visitLabel = "batted a Bouncing Yarn Ball",
    },
    {
        id = "murloc_plush",
        name = "Stitched Murloc Plush",
        desc = "A button-eyed cloth Murloc doll for cuddling and playful tosses.",
        overlayId = "toy_plush",
        roamAllowed = true,
        visitLabel = "tossed a Stitched Murloc Plush",
    },
    {
        id = "arcane_sparkler",
        name = "Arcane Sparkler",
        desc = "A festive Dalaran sparkler wand for spontaneous dance celebrations.",
        overlayId = "toy_sparkler",
        overlayAltId = "toy_sparkler_2",
        roamAllowed = true,
        visitLabel = "danced with Arcane Sparklers",
    },
    {
        id = "steam_tonk",
        name = "Wind-Up Steam Tonk",
        desc = "A brass clockwork miniature tonk that chugs back and forth.",
        overlayId = "toy_tonk",
        roamAllowed = true,
        visitLabel = "raced a Wind-Up Steam Tonk",
    },
    {
        id = "paper_zeppelin",
        name = "Paper Zeppelin",
        desc = "A folded parchment flyer that glides in breezy loops overhead.",
        overlayId = "toy_zeppelin",
        roamAllowed = true,
        visitLabel = "flew a Paper Zeppelin",
    },
    {
        id = "target_dummy",
        name = "Mini Target Dummy",
        desc = "A spring-mounted straw training post for pint-sized sparring in battle gear.",
        overlayId = "toy_dummy",
        overlayAltId = "toy_dummy_hit",
        roamAllowed = false,
        visitLabel = "sparred with a Mini Target Dummy",
    },
}

---@type table<string, AzerotchiToyDef>
local TOY_BY_ID = {}
for i = 1, #Assets.TOY_CATALOG do
    local t = Assets.TOY_CATALOG[i]
    TOY_BY_ID[t.id] = t
end

---@param toyId? string
---@return AzerotchiToyDef?
function Assets.GetToyDef(toyId)
    if type(toyId) ~= "string" then
        return nil
    end
    return TOY_BY_ID[toyId]
end

---@param toyId? string
---@param alt? boolean
---@param flipX? boolean
---@return string? texture
---@return number u1
---@return number u2
---@return number v1
---@return number v2
---@return AzerotchiFilterMode filter
function Assets.GetToyTexCoords(toyId, alt, flipX)
    local def = Assets.GetToyDef(toyId)
    if not def then
        return nil, 0, 1, 0, 1, "LINEAR"
    end
    local ovId = (alt and def.overlayAltId) and def.overlayAltId or def.overlayId
    return Assets.GetOverlayTexCoords(ovId, flipX)
end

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
    graveyard = { col = 1, row = 3 },
    zephras = { col = 2, row = 3 },
}

-- Discoverable travel scenery collection (excludes temporary activity dioramas sky/ocean/underwater/camp).
---@type AzerotchiBackdropInfo[]
Assets.BACKDROP_CATALOG = {
    { id = "forest", name = "Elwynn Forest", hint = "Starter Elwynn Forest scenery.", starter = true },
    { id = "inn", name = "Tavern Hearth", hint = "Rest inside an inn or tavern." },
    { id = "snow", name = "Dun Morogh", hint = "Visit Dun Morogh or Winterspring." },
    { id = "desert", name = "The Barrens", hint = "Explore The Barrens or Tanaris." },
    { id = "jungle", name = "Stranglethorn Vale", hint = "Venture into Stranglethorn Vale or Un'Goro Crater." },
    { id = "spooky", name = "Duskwood", hint = "Enter Duskwood, Tirisfal, or the Plaguelands." },
    { id = "volcanic", name = "Blackrock Mountain", hint = "Visit Searing Gorge or Burning Steppes." },
    { id = "coastal", name = "Westfall Coast", hint = "Stroll Westfall, Darkshore, or Azshara." },
    { id = "zephras", name = "Zephras Isle", hint = "Visit Zephras Isle." },
    { id = "dungeon", name = "The Deadmines", hint = "Enter any dungeon or raid." },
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
    happy = { anim = "happy", overlay = nil, motion = "bob", fps = 5, duration = 0, priority = 0 },
    sleep = { anim = "sleep", overlay = "zzz", motion = "breathe", fps = 2, duration = 0, priority = 0 },
    sleep_mirror = { anim = "sleep", overlay = "zzz", motion = "breathe", fps = 2, duration = 0, priority = 24 },
    afk_wait = { anim = "idle_look", overlay = nil, motion = "none", fps = 2.5, duration = 0, priority = 16 },
    afk_nap = { anim = "sleep", overlay = "zzz", motion = "breathe", fps = 2, duration = 0, priority = 16 },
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
        petOffsetX = -22,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 24,
        overlayY = -18,
        overlaySize = 30,
    },
    drink = {
        anim = "work_side",
        overlay = "water_bowl",
        motion = "chomp",
        fps = 5,
        duration = 3.5,
        priority = 20,
        petOffsetX = -22,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 24,
        overlayY = -18,
        overlaySize = 30,
    },
    death_faint = {
        anim = "death",
        overlay = nil,
        motion = "none",
        fps = 2.4,
        duration = 1.8,
        priority = 85,
        noLoop = true,
        hideCosmetic = true,
    },
    death = {
        anim = "spirit",
        overlay = "spirit_wisp",
        motion = "float",
        fps = 3,
        duration = 0,
        priority = 80,
        backdrop = "graveyard",
        petAlpha = 0.82,
        tint = { 0.88, 0.96, 1.0 },
        eggDesaturated = true,
        eggTint = { 0.72, 0.95, 1.0 },
    },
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
    dance = { anim = "dance", overlay = "music", motion = "dance", fps = 7, duration = 5.0, priority = 30 },
    pet_boop = { anim = "happy", overlay = "heart", motion = "hop", fps = 7, duration = 3.0, priority = 30 },
    jump_mimic = { anim = "happy", overlay = "sparkle", motion = "victory_jump", fps = 8, duration = 2.6, priority = 12 },
    toy_spar = { anim = "emote", overlay = nil, motion = "bob", fps = 6, duration = 0, priority = 19 },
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
        socket = "eyes",
        overlayX = 6,
        overlayY = 13,
        overlaySize = 30,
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
        socket = "hull",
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
        socket = "eyes",
        overlayX = 7,
        overlayY = 7,
        overlaySize = 26,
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
    teleport = {
        anim = "emote",
        overlay = "portal_1",
        overlayAlt = "portal_2",
        motion = "swirl",
        fps = 8,
        duration = 10.0,
        priority = 36,
        overlaySize = 28,
        tint = { 0.84, 0.78, 1.0 },
        eggTint = { 0.82, 0.76, 1.0 },
        petAlpha = 0.92,
    },
    mail = { anim = "emote", overlay = "mail", motion = "hop", fps = 6, duration = 3.5, priority = 22 },
    shopping = { anim = "happy", overlay = "coin", motion = "hop", fps = 6, duration = 3.5, priority = 22 },
    epic_loot = { anim = "happy", overlay = "sparkle", overlayAlt = "star", motion = "hop", fps = 7, duration = 4.0, priority = 34 },
    legendary_loot = {
        anim = "happy",
        overlay = "confetti",
        overlayAlt = "star",
        motion = "hop",
        fps = 8,
        duration = 5.5,
        priority = 36,
        tint = { 1.0, 0.92, 0.72 },
    },
    combat_tank = {
        anim = "idle",
        overlay = "gear_tank",
        motion = "bob",
        fps = 4,
        duration = 0,
        priority = 24,
        overlayMode = "worn",
        overlayX = 0,
        overlayY = 24,
        overlaySize = 32,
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
        overlayY = 25,
        overlaySize = 32,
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
        overlayY = 25,
        overlaySize = 34,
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
        overlayY = 26,
        overlaySize = 34,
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
        overlayY = 21,
        overlaySize = 32,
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
        overlayY = 24,
        overlaySize = 32,
    },
    craft_smith = {
        anim = "work_side",
        overlay = "craft_smith",
        overlayAlt = "craft_smith_2",
        motion = "chomp",
        fps = 5,
        duration = 0,
        priority = 15,
        petOffsetX = -20,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 22,
        overlayY = -14,
        overlaySize = 34,
    },
    craft_tailor = {
        anim = "work_side",
        overlay = "craft_tailor",
        overlayAlt = "craft_tailor_2",
        motion = "chomp",
        fps = 5,
        duration = 0,
        priority = 15,
        petOffsetX = -20,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 22,
        overlayY = -14,
        overlaySize = 34,
    },
    craft_alchemy = {
        anim = "work_side",
        overlay = "craft_alchemy",
        overlayAlt = "craft_alchemy_2",
        motion = "chomp",
        fps = 5,
        duration = 0,
        priority = 15,
        petOffsetX = -20,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 22,
        overlayY = -14,
        overlaySize = 34,
    },
    craft_cooking = {
        anim = "work_side",
        overlay = "craft_cooking",
        overlayAlt = "craft_cooking_2",
        motion = "chomp",
        fps = 5,
        duration = 0,
        priority = 15,
        petOffsetX = -20,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 22,
        overlayY = -14,
        overlaySize = 34,
    },
    craft_engineer = {
        anim = "work_side",
        overlay = "craft_engineer",
        overlayAlt = "craft_engineer_2",
        motion = "chomp",
        fps = 5,
        duration = 0,
        priority = 15,
        petOffsetX = -20,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 22,
        overlayY = -14,
        overlaySize = 34,
    },
    craft_enchant = {
        anim = "work_side",
        overlay = "craft_enchant",
        overlayAlt = "craft_enchant_2",
        motion = "chomp",
        fps = 5,
        duration = 0,
        priority = 15,
        petOffsetX = -20,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 22,
        overlayY = -14,
        overlaySize = 34,
    },
    gather_mining = {
        anim = "work_side",
        overlay = "gather_mining",
        overlayAlt = "gather_mining_2",
        motion = "chomp",
        fps = 5,
        duration = 0,
        priority = 15,
        petOffsetX = -20,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 22,
        overlayY = -14,
        overlaySize = 34,
    },
    gather_herb = {
        anim = "work_side",
        overlay = "gather_herb",
        overlayAlt = "gather_herb_2",
        motion = "chomp",
        fps = 5,
        duration = 0,
        priority = 15,
        petOffsetX = -20,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 22,
        overlayY = -14,
        overlaySize = 34,
    },
    gather_skinning = {
        anim = "work_side",
        overlay = "gather_skinning",
        overlayAlt = "gather_skinning_2",
        motion = "chomp",
        fps = 5,
        duration = 0,
        priority = 15,
        petOffsetX = -20,
        petOffsetY = -4,
        overlayMode = "scene",
        overlayX = 22,
        overlayY = -14,
        overlaySize = 34,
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
    holiday_winter_veil_preview = {
        anim = "happy",
        overlay = "holiday_gingerbread",
        motion = "hop",
        fps = 6,
        duration = 3.5,
        priority = 22,
        overlayMode = "corner",
    },
    holiday_brewfest = {
        anim = "happy",
        overlay = "holiday_pretzel",
        motion = "hop",
        fps = 6,
        duration = 3.5,
        priority = 22,
        overlayMode = "corner",
    },
    holiday_hallows_end = {
        anim = "emote",
        overlay = "holiday_candy_corn",
        motion = "hop",
        fps = 6,
        duration = 3.5,
        priority = 22,
        overlayMode = "corner",
    },
    holiday_lunar_festival = {
        anim = "happy",
        overlay = "holiday_firework",
        overlayAlt = "sparkle",
        motion = "victory_jump",
        fps = 7,
        duration = 4.0,
        priority = 22,
        overlayMode = "corner",
    },
    holiday_lunar_firework = {
        anim = "happy",
        overlay = "holiday_firework",
        overlayAlt = "sparkle",
        motion = "victory_jump",
        fps = 7,
        duration = 4.0,
        priority = 22,
        overlayMode = "corner",
    },
    hatch = { anim = "happy", overlay = "sparkle", motion = "victory_jump", fps = 8, duration = 5.5, priority = 65 },
    evolve = { anim = "happy", overlay = "star", motion = "victory_jump", fps = 8, duration = 5.5, priority = 65 },
}

---Returns texture path, UV texcoords, and filter mode for an egg frame (1..4).
---@param species AzerotchiEggChoice
---@param frameIndex integer
---@return string texture
---@return number u1
---@return number u2
---@return number v1
---@return number v2
---@return AzerotchiFilterMode filter
function Assets.GetEggTexCoords(species, frameIndex)
    local col = ((frameIndex - 1) % 4)
    local sb = Assets.STORYBOOK_EGGS[species] or Assets.STORYBOOK_EGGS.mystery
    if sb and sb.texture then
        local cols = sb.cols or 4
        local rows = sb.rows or 17
        local row = sb.row or 0
        local cellW = sb.cellWidth or 128
        local cellH = sb.cellHeight or 128
        local gutter = (sb.gutterPx ~= nil) and sb.gutterPx or 2
        local u1, u2, v1, v2 = computeCellUVs(col, row, cols, rows, cols * cellW, rows * cellH, gutter, false)
        return sb.texture, u1, u2, v1, v2, "LINEAR"
    end
    local row = Assets.EGG_ROWS[species] or Assets.EGG_ROWS.mystery
    local rowCount = Assets.EGG_ROW_COUNT or 17
    local u1, u2, v1, v2 = computeCellUVs(col, row, 4, rowCount, 4 * 128, rowCount * 128, 2, false)
    return Assets.TEXTURES.eggs, u1, u2, v1, v2, "LINEAR"
end

---Returns texture path, UV texcoords, and filter mode for a baby or adult pet frame (1..4).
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
---@return AzerotchiFilterMode filter
function Assets.GetPetTexCoords(species, stage, animRow, frameIndex, flipX)
    local row = Assets.ANIM_ROWS[animRow] or 0
    local colBase = (stage == "adult") and 4 or 0
    local col = colBase + ((frameIndex - 1) % 4)
    local sb = Assets.STORYBOOK_PETS[species] or Assets.STORYBOOK_PETS.gryphon
    local cols = (sb and sb.cols) or 8
    local rows = (sb and sb.rows) or 20
    local cellW = (sb and sb.cellWidth) or 128
    local cellH = (sb and sb.cellHeight) or 128
    local gutter = (sb and sb.gutterPx ~= nil) and sb.gutterPx or 2
    local tex = (sb and sb.texture) or Assets.TEXTURES.pets[species] or Assets.TEXTURES.pets.gryphon
    local u1, u2, v1, v2 = computeCellUVs(col, row, cols, rows, cols * cellW, rows * cellH, gutter, flipX)
    return tex, u1, u2, v1, v2, "LINEAR"
end

---Returns texture path, UV texcoords, and filter mode for a reaction overlay icon.
---@param overlayId AzerotchiOverlayId
---@param flipX? boolean
---@return string? texture
---@return number u1
---@return number u2
---@return number v1
---@return number v2
---@return AzerotchiFilterMode filter
function Assets.GetOverlayTexCoords(overlayId, flipX)
    local sb = Assets.STORYBOOK_OVERLAYS[overlayId]
    if sb and sb.texture then
        local cols = sb.cols or 4
        local rows = sb.rows or 19
        local idx = sb.cell or 0
        local col = idx % cols
        local row = math.floor(idx / cols)
        local cellW = sb.cellWidth or 64
        local cellH = sb.cellHeight or 64
        local gutter = (sb.gutterPx ~= nil) and sb.gutterPx or 2
        local u1, u2, v1, v2 = computeCellUVs(col, row, cols, rows, cols * cellW, rows * cellH, gutter, flipX)
        return sb.texture, u1, u2, v1, v2, "LINEAR"
    end
    return nil, 0, 1, 0, 1, "LINEAR"
end

---@param glyphId AzerotchiShellButtonGlyph
---@return string? texture
---@return number u1
---@return number u2
---@return number v1
---@return number v2
function Assets.GetShellButtonTexCoords(glyphId)
    local idx = Assets.SHELL_BUTTON_CELLS[glyphId]
    if idx == nil then
        return nil, 0, 1, 0, 1
    end
    return Assets.TEXTURES.shellButtons, idx / 4, (idx + 1) / 4, 0, 1
end

---Maps a shell backdrop to its biome-themed empty-shell rolling tumbler sprite (#387).
---@param backdropId? AzerotchiBackdropId
---@return AzerotchiOverlayId
function Assets.GetTumbleOverlayForBackdrop(backdropId)
    if backdropId == "underwater" or backdropId == "coastal" or backdropId == "ocean" then
        return "tumbleseaweed"
    elseif backdropId == "snow" then
        return "tumblesnowball"
    elseif backdropId == "volcanic" then
        return "tumbleember"
    end
    return "tumbleweed"
end

---Returns texture path, UV texcoords, and filter mode for a zone backdrop.
---@param backdropId AzerotchiBackdropId
---@return string texture
---@return number u1
---@return number u2
---@return number v1
---@return number v2
---@return AzerotchiFilterMode filter
function Assets.GetBackdropTexCoords(backdropId)
    local sb = Assets.STORYBOOK_BACKDROPS[backdropId] or Assets.STORYBOOK_BACKDROPS.forest
    if sb and sb.texture then
        if sb.u1 ~= nil and sb.u2 ~= nil and sb.v1 ~= nil and sb.v2 ~= nil then
            return sb.texture, sb.u1, sb.u2, sb.v1, sb.v2, "LINEAR"
        end
        local cols = sb.cols or 4
        local rows = sb.rows or 4
        local col = sb.col or 0
        local row = sb.row or 0
        local texW = sb.texWidth or (cols * 256)
        local texH = sb.texHeight or (rows * 256)
        local defaultGutter = (cols == 1 and rows == 1) and 0.5 or 2
        local gutter = (sb.gutterPx ~= nil) and sb.gutterPx or defaultGutter
        local u1, u2, v1, v2 = computeCellUVs(col, row, cols, rows, texW, texH, gutter, false)
        return sb.texture, u1, u2, v1, v2, "LINEAR"
    end
    local cell = Assets.BACKDROP_CELLS[backdropId] or Assets.BACKDROP_CELLS.forest
    local u1, u2, v1, v2 = computeCellUVs(cell.col, cell.row, 4, 4, 1024, 1024, 2, false)
    return Assets.TEXTURES.backdrops, u1, u2, v1, v2, "LINEAR"
end

---Returns texture path and UV texcoords for a 32x32 wearable cosmetic (cosmetics.tga or starter combat gear in overlays.tga).
---`isSideOrView` accepts `true` / `"side"` (side-profile cells 32..43), `"back"` (back-view cells 44..55),
---or `false` / `nil` / `"front"` (front cells 0..11). When `flipX` is true, mirrors UVs horizontally (#356, #365).
-- Stage- and pose-aware headwear anchor adjustments so worn hats, combat helms,
-- swim masks, and flight goggles sit snugly on both Baby and Adult silhouettes (#371).
Assets.WORN_HEAD_ANCHORS = {
    adult = {
        front = { dx = 0, dy = 0, scale = 1.0 },
        sleep = { dx = 0, dy = -18, scale = 1.0 },
        walk_side = { dx = 0, dy = 0, scale = 1.0 },
        sit_side = { dx = 0, dy = -2, scale = 1.0 },
        work_side = { dx = 0, dy = 0, scale = 1.0 },
        fly_side = { dx = 0, dy = 0, scale = 1.0 },
    },
    baby = {
        front = { dx = 0, dy = -3, scale = 0.85 },
        sleep = { dx = 0, dy = -19, scale = 0.85 },
        walk_side = { dx = 0, dy = -3, scale = 0.85 },
        sit_side = { dx = 0, dy = -4, scale = 0.85 },
        work_side = { dx = 0, dy = -3, scale = 0.85 },
        fly_side = { dx = 0, dy = 0, scale = 0.85 },
    },
}

-- Per-species baked dance head offsets in 64x64 shell px (Y-up, 2x of generate_assets.mjs drawPetDanceFrame).
-- Each entry maps 1-based frameIndex 1..4 to { dy, dx }.
local DANCE_HEAD_OFFSETS = {
    gryphon     = { { 0, 0 },  { 4, -2 }, { 0, 0 },  { 4, 2 } },
    ram         = { { -2, 0 }, { 4, 0 },  { -2, 0 }, { 4, 0 } },
    moonkin     = { { -2, -4 }, { 4, 0 }, { -2, 4 }, { 4, 0 } },
    clockwork   = { { 0, 0 },  { 4, -2 }, { 0, 0 },  { 4, 2 } },
    wolf        = { { 0, 0 },  { 6, 4 },  { 0, 0 },  { 6, -4 } },
    wyvern      = { { 0, 0 },  { 4, -4 }, { 0, 0 },  { 4, 4 } },
    raptor      = { { -2, 0 }, { 2, -2 }, { 6, 0 },  { 2, 2 } },
    duskbat     = { { 6, 0 },  { 8, -2 }, { 6, 0 },  { 4, 2 } },
    galestrider = { { 2, 0 },  { 6, 4 },  { 6, 0 },  { 2, -4 } },
    whelpling   = { { 0, 0 },  { 6, 0 },  { 0, 0 },  { 6, 0 } },
    murloc      = { { 0, -4 }, { 6, 0 },  { 0, 4 },  { 6, 0 } },
    gnoll       = { { -2, 0 }, { 4, -2 }, { -2, 0 }, { 4, 2 } },
    corehound   = { { -2, 0 }, { 4, -2 }, { -2, 0 }, { 4, 2 } },
    onyxian     = { { 0, 0 },  { 4, -2 }, { 0, 0 },  { 4, 2 } },
    firelord    = { { 0, 0 },  { 4, 2 },  { 0, 0 },  { 4, -2 } },
    pug         = { { 0, 0 },  { 6, -2 }, { 0, 0 },  { 6, 2 } },
    skyborne_bear = { { 0, 0 }, { 4, -2 }, { 0, 0 }, { 4, 2 } },
}

---Returns the per-frame baked head displacement (dy, dx in 64x64 shell px, Y-up)
---for a sprite animation row so worn headwear tracks the head smoothly on every frame (#371, #380, #461).
---@param animRow? AzerotchiAnimRow
---@param frameIndex? integer
---@param speciesId? AzerotchiEggChoice
---@param stage? AzerotchiStage
---@return number dy
---@return number dx
function Assets.GetSpriteFrameHeadBobY(animRow, frameIndex, speciesId, stage)
    local f = frameIndex or 1
    if speciesId and speciesId ~= "mystery" then
        ---@cast speciesId AzerotchiSpeciesId
        local sb = Assets.STORYBOOK_PETS[speciesId]
        if sb and type(sb.frameHeadBob) == "table" and animRow then
            local stKey = (stage == "baby") and "baby" or "adult"
            local bobRoot = sb.frameHeadBob[stKey] or sb.frameHeadBob
            local rowTbl = type(bobRoot) == "table" and bobRoot[animRow] or nil
            if type(rowTbl) == "table" then
                local entry = rowTbl[((f - 1) % 4) + 1]
                if type(entry) == "table" then
                    return entry[1] or 0, entry[2] or 0
                end
            end
        end
    end
    if animRow == "idle" or animRow == "spirit" then
        return (f == 2 or f == 3) and 2 or 0, 0
    elseif animRow == "idle_look" then
        return 0, (f == 2) and -2 or ((f == 3) and 2 or 0)
    elseif animRow == "idle_stretch" then
        return (f == 2) and 4 or ((f == 3) and 2 or 0), 0
    elseif animRow == "idle_fidget" then
        return (f == 2) and -2 or ((f == 3) and 6 or 0), 0
    elseif animRow == "idle_groom" then
        if f == 2 then return -4, -2 end
        if f == 3 then return -4, 2 end
        return 0, 0
    elseif animRow == "happy" then
        if f == 3 then return 6, 0 end
        return (f == 2 or f == 4) and 4 or 0, 0
    elseif animRow == "eat" then
        return (f == 2 or f == 4) and -2 or 0, 0
    elseif animRow == "sleep" then
        return (f >= 3) and -2 or 0, 0
    elseif animRow == "scared" then
        return -2, (f == 1 or f == 3) and -2 or 2
    elseif animRow == "grumpy" then
        return (f == 3) and -2 or 0, 0
    elseif animRow == "walk" or animRow == "walk_side" then
        return (f == 2 or f == 4) and 4 or 0, 0
    elseif animRow == "emote" then
        local dy = (f == 2 or f == 4) and 4 or 0
        local dx = (f == 2) and -2 or ((f == 4) and 2 or 0)
        return dy, dx
    elseif animRow == "fly_side" then
        if f == 2 then return 4, 0 end
        if f == 4 then return -2, 0 end
        return 0, 0
    elseif animRow == "idle_back" then
        return (f == 2 or f == 4) and 2 or 0, 0
    elseif animRow == "dance" then
        local spTable = speciesId and DANCE_HEAD_OFFSETS[speciesId] or nil
        local entry = spTable and spTable[((f - 1) % 4) + 1] or nil
        if entry then
            return entry[1], entry[2]
        end
        return (f == 2 or f == 4) and 4 or 0, 0
    end
    return 0, 0
end

---@type table<string, { dx: number, dy: number, scale: number }>
local wornHeadAnchorCache = {}

function Assets.ClearAnchorCache()
    for k in pairs(wornHeadAnchorCache) do
        wornHeadAnchorCache[k] = nil
    end
end

---@param stage? AzerotchiStage
---@param animRow? AzerotchiAnimRow
---@param speciesId? AzerotchiEggChoice
---@return { dx: number, dy: number, scale: number }
function Assets.GetWornHeadAnchor(stage, animRow, speciesId)
    local stKey = (stage == "baby") and "baby" or "adult"
    local poseKey = "front"
    if animRow == "sleep" or animRow == "walk_side" or animRow == "sit_side" or animRow == "work_side" or animRow == "fly_side" then
        poseKey = animRow
    end
    local sbEntry = nil
    if speciesId and speciesId ~= "mystery" then
        ---@cast speciesId AzerotchiSpeciesId
        sbEntry = Assets.STORYBOOK_PETS[speciesId]
    end
    local cacheKey = stKey .. ":" .. poseKey .. ":" .. (speciesId or "")
    local cached = wornHeadAnchorCache[cacheKey]
    if cached then
        return cached
    end

    local base = Assets.WORN_HEAD_ANCHORS[stKey][poseKey] or Assets.WORN_HEAD_ANCHORS.adult.front
    local dx = base.dx
    local dy = base.dy
    local scale = base.scale

    local custom = nil
    local isAbsolute = false
    if sbEntry then
        local stageCustom = sbEntry.stageHeadAnchor and sbEntry.stageHeadAnchor[stKey]
            and (sbEntry.stageHeadAnchor[stKey][poseKey] or sbEntry.stageHeadAnchor[stKey].front) or nil
        custom = stageCustom or (sbEntry.headAnchor and (sbEntry.headAnchor[poseKey] or sbEntry.headAnchor.front)) or nil
        if custom and (custom.absolute == true or sbEntry.absoluteAnchors == true) then
            isAbsolute = true
        end
    end
    if not custom and speciesId and ns.Species and ns.Species.Get then
        local sp = ns.Species.Get(speciesId)
        custom = sp and sp.headAnchor and (sp.headAnchor[poseKey] or sp.headAnchor.front) or nil
    end

    if custom then
        if isAbsolute then
            dx = custom.dx or 0
            dy = custom.dy or 0
            scale = custom.scale or base.scale
        else
            dx = dx + (custom.dx or 0)
            dy = dy + (custom.dy or 0)
            if custom.scale then
                scale = scale * custom.scale
            end
        end
    end

    local result = { dx = dx, dy = dy, scale = scale }
    wornHeadAnchorCache[cacheKey] = result
    return result
end

---@param cosmeticId? AzerotchiCosmeticId
---@param isSideOrView? boolean|"front"|"side"|"back"
---@param flipX? boolean
---@return string? texture
---@return number u1
---@return number u2
---@return number v1
---@return number v2
---@return AzerotchiFilterMode filter
function Assets.GetCosmeticTexCoords(cosmeticId, isSideOrView, flipX)
    local def = ns.Milestones and ns.Milestones.GetCosmeticDef and ns.Milestones.GetCosmeticDef(cosmeticId) or nil
    if not def then
        return nil, 0, 1, 0, 1, "LINEAR"
    end
    if def.shellFinishId then
        local sf = Assets.GetShellFinishDef(def.shellFinishId)
        return sf.texture, 0, 1, 0, 1, "LINEAR"
    end
    if cosmeticId then
        local sb = Assets.STORYBOOK_COSMETICS[cosmeticId]
        if sb and sb.texture then
            local cols = sb.cols or 4
            local rows = sb.rows or 21
            local idx = sb.cell or 0
            if isSideOrView == "back" then
                idx = (type(sb.backCell) == "number") and sb.backCell or idx
            elseif isSideOrView == true or isSideOrView == "side" then
                idx = (type(sb.sideCell) == "number") and sb.sideCell or idx
            end
            local col = idx % cols
            local row = math.floor(idx / cols)
            local cellW = sb.cellWidth or 64
            local cellH = sb.cellHeight or 64
            local gutter = (sb.gutterPx ~= nil) and sb.gutterPx or 2
            local u1, u2, v1, v2 = computeCellUVs(col, row, cols, rows, cols * cellW, rows * cellH, gutter, flipX)
            return sb.texture, u1, u2, v1, v2, "LINEAR"
        end
    end
    if def.overlayId then
        return Assets.GetOverlayTexCoords(def.overlayId, flipX)
    end
    return nil, 0, 1, 0, 1, "LINEAR"
end

---Returns base (overlayX, overlayY, overlaySize) for a wearable cosmetic from the Storybook registry (#461).
---@param cosDef AzerotchiCosmeticDef
---@param isSide? boolean
---@return number x
---@return number y
---@return number? size
function Assets.GetCosmeticPlacement(cosDef, isSide)
    local sb = (cosDef and cosDef.id) and Assets.STORYBOOK_COSMETICS[cosDef.id] or nil
    if isSide then
        local sx = (sb and sb.sideOverlayX ~= nil) and sb.sideOverlayX or (cosDef.sideOverlayX or 2)
        local sy = (sb and sb.sideOverlayY ~= nil) and sb.sideOverlayY
            or (sb and sb.overlayY ~= nil) and sb.overlayY
            or (cosDef.sideOverlayY or cosDef.overlayY or 0)
        local sz = (sb and sb.sideOverlaySize ~= nil) and sb.sideOverlaySize
            or (sb and sb.overlaySize ~= nil) and sb.overlaySize
            or cosDef.overlaySize
        return sx, sy, sz
    end
    local fx = (sb and sb.overlayX ~= nil) and sb.overlayX or (cosDef.overlayX or 0)
    local fy = (sb and sb.overlayY ~= nil) and sb.overlayY or (cosDef.overlayY or 0)
    local fz = (sb and sb.overlaySize ~= nil) and sb.overlaySize or cosDef.overlaySize
    return fx, fy, fz
end

-- Dedicated 1024x512 (16 cols x 8 rows of 64x64) bespoke pixel-art icon atlas for achievement-only milestones (#451).
Assets.MILESTONE_ICON_COLS = 16
Assets.MILESTONE_ICON_ROWS = 8

---@type table<string, integer>
Assets.MILESTONE_ICON_CELLS = {
    personal_space = 0,
    gravity_check = 1,
    spirit_healer = 2,
    are_we_there_yet = 3,
    second_breakfast = 4,
    first_bite = 5,
    first_boop = 6,
    first_hatch = 7,
    free_range = 8,
    hearthbound = 9,
    dance_partner = 10,
    weather_watcher = 11,
    night_owl = 12,
    toasty_hatch = 13,
    tavern_regular = 14,
    jack_of_all_trades = 15,
    boss_slayer = 16,
    menagerie_keeper = 17,
    master_of_arms = 18,
    dungeon_master = 19,
    grand_angler = 20,
    azeroths_finest = 21,
    serial_booper = 22,
    midnight_snack = 23,
    frequent_flyer = 24,
    the_insane = 25,
    full_menagerie = 26,
    ding_10 = 27,
    ding_20 = 28,
    ding_30 = 29,
    ding_40 = 30,
    ding_50 = 31,
    quest_novice = 32,
    quest_journeyman = 33,
    quest_master = 34,
    dungeon_first = 35,
    dungeon_veteran = 36,
    fish_novice = 37,
    fish_journeyman = 38,
    craft_novice = 39,
    craft_expert = 40,
    gather_novice = 41,
    gather_expert = 42,
    first_nap = 43,
    nap_champion = 44,
    snack_provider = 45,
    snack_feast = 46,
    boop_buddy = 47,
    boop_legend = 48,
    boss_vancleef = 49,
    boss_whitemane = 50,
    boss_thermaplugg = 51,
    boss_thaurissan = 52,
    boss_rivendare = 53,
    boss_hakkar = 54,
    boss_nefarian = 55,
    boss_cthun = 56,
    boss_kelthuzad = 57,
    campfire_storyteller = 58,
    hearthstone_regular = 59,
    sea_legs = 60,
    social_butterfly = 61,
    roam_explorer = 62,
    bouncy_companion = 63,
    bouncy_castle = 64,
    sleepyhead = 65,
    glider_pilot = 66,
    under_the_sea = 67,
    mail_call = 68,
    window_shopper = 69,
    spirit_regular = 70,
    afraid_of_heights = 71,
    over_9000 = 72,
    first_playdate = 73,
    long_distance_boop = 74,
    snack_courier = 75,
    campfire_circle = 76,
    odd_couple = 77,
    hitchhiker = 78,
}

---Returns texture path and UV texcoords for a bespoke 32x32 milestone icon from `milestone_icons.tga` (#451).
---@param milestoneId? string
---@return string? texture
---@return number u1
---@return number u2
---@return number v1
---@return number v2
function Assets.GetMilestoneIconTexCoords(milestoneId)
    local idx = (type(milestoneId) == "string") and Assets.MILESTONE_ICON_CELLS[milestoneId] or nil
    if idx == nil then
        return nil, 0, 1, 0, 1
    end
    local cols = Assets.MILESTONE_ICON_COLS
    local rows = Assets.MILESTONE_ICON_ROWS
    local col = idx % cols
    local row = math.floor(idx / cols)
    return Assets.TEXTURES.milestoneIcons, col / cols, (col + 1) / cols, row / rows, (row + 1) / rows
end

-- Unlockable heirloom Shell Finishes (#321)
---@type AzerotchiShellFinishDef[]
Assets.SHELL_FINISHES = {
    {
        id = "bronze",
        name = "Heirloom Bronze",
        desc = "Hammered bronze, oiled leather, and hearth ruby.",
        texture = TEX_ROOT .. "shell.tga",
        badgeBorder = { 0.78, 0.59, 0.23 },
        badgeBg = { 0.14, 0.11, 0.09 },
        pipBorder = { 0.56, 0.41, 0.18 },
        pipBg = { 0.09, 0.07, 0.055 },
        growthBar = { 0.45, 0.85, 0.98 },
        buttonHighlight = { 1.0, 0.95, 0.65 },
        buttonIconTint = { 1.00, 0.85, 0.42 },
        runeGlow = { 1.0, 0.72, 0.25 },
    },
    {
        id = "stormwind",
        name = "Stormwind Silver",
        desc = "Burnished silver, navy leather, and sapphire.",
        texture = TEX_ROOT .. "shell_stormwind.tga",
        cosmeticId = "shell_stormwind",
        badgeBorder = { 0.65, 0.73, 0.83 },
        badgeBg = { 0.09, 0.15, 0.28 },
        pipBorder = { 0.55, 0.66, 0.80 },
        pipBg = { 0.06, 0.10, 0.20 },
        growthBar = { 0.42, 0.78, 1.0 },
        buttonHighlight = { 0.70, 0.88, 1.0 },
        buttonIconTint = { 0.92, 0.96, 1.00 },
        runeGlow = { 0.45, 0.78, 1.0 },
    },
    {
        id = "orgrimmar",
        name = "Orgrimmar Iron",
        desc = "Forged iron, crimson hide, and blood ruby.",
        texture = TEX_ROOT .. "shell_orgrimmar.tga",
        cosmeticId = "shell_orgrimmar",
        badgeBorder = { 0.48, 0.45, 0.48 },
        badgeBg = { 0.24, 0.09, 0.09 },
        pipBorder = { 0.45, 0.42, 0.46 },
        pipBg = { 0.16, 0.06, 0.06 },
        growthBar = { 0.95, 0.42, 0.32 },
        buttonHighlight = { 1.0, 0.65, 0.55 },
        buttonIconTint = { 1.00, 0.82, 0.46 },
        runeGlow = { 1.0, 0.42, 0.22 },
    },
    {
        id = "dalaran",
        name = "Dalaran Arcane",
        desc = "Kirin Tor gold, violet leather, and amethyst.",
        texture = TEX_ROOT .. "shell_dalaran.tga",
        cosmeticId = "shell_dalaran",
        badgeBorder = { 0.81, 0.69, 0.42 },
        badgeBg = { 0.17, 0.11, 0.28 },
        pipBorder = { 0.72, 0.58, 0.34 },
        pipBg = { 0.12, 0.07, 0.20 },
        growthBar = { 0.78, 0.52, 1.0 },
        buttonHighlight = { 0.88, 0.72, 1.0 },
        buttonIconTint = { 1.00, 0.89, 0.54 },
        runeGlow = { 0.82, 0.48, 1.0 },
    },
    {
        id = "emerald",
        name = "Emerald Grove",
        desc = "Woodland brass, forest leather, and emerald.",
        texture = TEX_ROOT .. "shell_emerald.tga",
        cosmeticId = "shell_emerald",
        badgeBorder = { 0.65, 0.68, 0.31 },
        badgeBg = { 0.09, 0.21, 0.14 },
        pipBorder = { 0.54, 0.58, 0.26 },
        pipBg = { 0.06, 0.14, 0.09 },
        growthBar = { 0.42, 0.94, 0.60 },
        buttonHighlight = { 0.68, 1.0, 0.78 },
        buttonIconTint = { 1.00, 0.90, 0.48 },
        runeGlow = { 0.36, 1.0, 0.56 },
    },
}

local SHELL_FINISH_BY_ID = {}
for i = 1, #Assets.SHELL_FINISHES do
    SHELL_FINISH_BY_ID[Assets.SHELL_FINISHES[i].id] = Assets.SHELL_FINISHES[i]
end

---@param finishId? AzerotchiShellFinishId
---@return AzerotchiShellFinishDef
function Assets.GetShellFinishDef(finishId)
    if type(finishId) == "string" and SHELL_FINISH_BY_ID[finishId] then
        return SHELL_FINISH_BY_ID[finishId]
    end
    return SHELL_FINISH_BY_ID.bronze
end

---Returns texture path, UV coords, and filter mode for the dedicated Daycare playpen meadow.
---@return string texture, number u1, number u2, number v1, number v2, AzerotchiFilterMode filter
function Assets.GetDaycarePlaypenTexCoords()
    local sb = Assets.STORYBOOK_DAYCARE_PLAYPEN
    if sb and sb.texture then
        if sb.u1 ~= nil and sb.u2 ~= nil and sb.v1 ~= nil and sb.v2 ~= nil then
            return sb.texture, sb.u1, sb.u2, sb.v1, sb.v2, "LINEAR"
        end
        local texW = sb.texWidth or 512
        local texH = sb.texHeight or 128
        local gutter = (sb.gutterPx ~= nil) and sb.gutterPx or 0.5
        local u1, u2, v1, v2 = computeCellUVs(0, 0, 1, 1, texW, texH, gutter, false)
        return sb.texture, u1, u2, v1, v2, "LINEAR"
    end
    return TEX_ROOT .. "daycare_playpen_storybook.tga", 0, 448 / 512, 0, 1, "LINEAR"
end
