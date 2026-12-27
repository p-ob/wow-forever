---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiSkyRendererModule
---@diagnostic disable-next-line: missing-fields
local SkyRenderer = {}
ns.SkyRenderer = SkyRenderer

local STAR_SPECS = {
    { nx = -0.37, ny = 0.34, speed = 2.1, phase = 0.2, c = { 0.95, 0.97, 1.0 } },
    { nx = -0.18, ny = 0.40, speed = 1.6, phase = 1.4, c = { 1.0, 0.96, 0.82 } },
    { nx = 0.07,  ny = 0.37, speed = 2.5, phase = 2.6, c = { 0.85, 0.94, 1.0 } },
    { nx = 0.27,  ny = 0.41, speed = 1.9, phase = 3.8, c = { 1.0, 0.98, 0.90 } },
    { nx = 0.40,  ny = 0.30, speed = 2.3, phase = 5.0, c = { 0.90, 0.95, 1.0 } },
    { nx = -0.07, ny = 0.28, speed = 1.7, phase = 0.9, c = { 1.0, 0.94, 0.80 } },
}

local FIREFLY_SPECS = {
    { nx = -0.28, ny = -0.08, speed = 2.4, phase = 0.5 },
    { nx = 0.23,  ny = -0.04, speed = 1.9, phase = 2.1 },
    { nx = 0.05,  ny = -0.15, speed = 2.7, phase = 4.2 },
}

local AMBIENT_POOL_SIZE = 8

local DUNGEON_TORCH_NX = { -0.3438, 0.3281 }

---Creates a lightweight atmosphere & biome ambient renderer (day/night tint, stars, fireflies,
---weather particles, and biome-specific animated ambient layers) anchored inside a viewport (#377).
---@param screen any
---@param screenBgTex any
---@param screenW number
---@param screenH number
---@param opts? { mode?: string, topInset?: number }
---@return AzerotchiSkyRendererInstance
function SkyRenderer.Create(screen, screenBgTex, screenW, screenH, opts)
    local topInset = (opts and opts.topInset) or 0
    local usableH = math.max(32, screenH - topInset)
    local yShift = -(topInset * 0.5)

    local stars = {}
    for i = 1, #STAR_SPECS do
        local sp = STAR_SPECS[i]
        local st = screen:CreateTexture(nil, "BORDER")
        st:SetSize(2, 2)
        st:SetPoint("CENTER", screenBgTex, "CENTER", sp.nx * screenW, sp.ny * usableH + yShift)
        st:SetColorTexture(sp.c[1], sp.c[2], sp.c[3], 1)
        st:Hide()
        stars[i] = { tex = st, speed = sp.speed, phase = sp.phase }
    end

    local fireflies = {}
    for i = 1, #FIREFLY_SPECS do
        local fp = FIREFLY_SPECS[i]
        local ft = screen:CreateTexture(nil, "BORDER")
        ft:SetSize(2, 2)
        ft:SetPoint("CENTER", screenBgTex, "CENTER", fp.nx * screenW, fp.ny * usableH + yShift)
        ft:SetColorTexture(1.0, 0.88, 0.36, 1)
        ft:Hide()
        fireflies[i] = {
            tex = ft,
            x = fp.nx * screenW,
            y = fp.ny * usableH + yShift,
            speed = fp.speed,
            phase = fp.phase,
        }
    end

    local weatherParticles = {}
    for i = 1, 14 do
        local wt = screen:CreateTexture(nil, "ARTWORK")
        wt:SetSize(2, 6)
        wt:SetColorTexture(0.7, 0.85, 1.0, 0.7)
        wt:Hide()
        weatherParticles[i] = {
            tex = wt,
            seedX = ((i * 37) % 100) / 100,
            seedY = ((i * 53 + 17) % 100) / 100,
            speed = 0.4 + ((i * 29) % 10) * 0.1,
            phase = i * 1.3,
        }
    end

    local ambientParticles = {}
    for i = 1, AMBIENT_POOL_SIZE do
        local at = screen:CreateTexture(nil, "BORDER")
        at:SetSize(3, 3)
        at:SetColorTexture(1, 1, 1, 0.6)
        at:Hide()
        ambientParticles[i] = {
            tex = at,
            seedX = ((i * 41 + 13) % 100) / 100,
            seedY = ((i * 67 + 29) % 100) / 100,
            speed = 0.5 + ((i * 19) % 10) * 0.08,
            phase = i * 1.15,
        }
    end

    -- Dedicated pixel-art flame sprite textures (overlays.tga "campfire" cell) for jagged, organic hearth & torch fire
    local flameTex1 = screen:CreateTexture(nil, "BORDER")
    flameTex1:SetSize(20, 20)
    flameTex1:Hide()
    local flameTex2 = screen:CreateTexture(nil, "BORDER")
    flameTex2:SetSize(12, 12)
    flameTex2:Hide()

    local animClock = 0
    local atmosphereAccum = 0
    local particleAccum = 0
    local ATMOSPHERE_POLL_INTERVAL = 0.2
    local PARTICLE_STEP_INTERVAL = 0.05
    local halfW = (screenW * 0.5) - 4
    local halfH = (usableH * 0.5) - 4
    local spanW = halfW * 2
    local spanH = halfH * 2
    local defaultMode = opts and opts.mode or nil
    local cachedMode = nil
    local cachedEnvBackdrop = nil
    local cachedR, cachedG, cachedB = 1, 1, 1
    local appliedBgR, appliedBgG, appliedBgB = nil, nil, nil
    local cachedDn = nil
    local cachedWx = nil
    local cachedIsOutdoor = false
    local transitionAlpha = 1.0
    local prevAmbientUsed = 0
    local prevStarsShown = false
    local prevFirefliesShown = false
    local prevWeatherCount = 0
    local flame1State = { shown = false, overlayId = nil, flipX = nil, w = nil, h = nil }
    local flame2State = { shown = false, overlayId = nil, flipX = nil, w = nil, h = nil }
    local usedFlame1 = false
    local usedFlame2 = false

    ---@type AzerotchiSkyRendererInstance
    ---@diagnostic disable-next-line: missing-fields
    local inst = {
        stars = stars,
        fireflies = fireflies,
        weatherParticles = weatherParticles,
        ambientParticles = ambientParticles,
        flameTex1 = flameTex1,
        flameTex2 = flameTex2,
    }

    ---@param p table
    ---@param w number
    ---@param h number
    ---@param r number
    ---@param g number
    ---@param b number
    ---@param a number
    ---@param px number
    ---@param py number
    local function placeAmbient(p, w, h, r, g, b, a, px, py, rawY)
        if p.lastW ~= w or p.lastH ~= h then
            p.lastW, p.lastH = w, h
            p.tex:SetSize(w, h)
        end
        p.tex:SetColorTexture(r, g, b, a * transitionAlpha)
        p.tex:ClearAllPoints()
        p.tex:SetPoint("CENTER", screenBgTex, "CENTER", px, rawY and py or (py + yShift))
        if not p.shown then
            p.shown = true
            p.tex:Show()
        end
    end

    local function placeOverlaySprite(tex, fState, overlayId, w, h, px, py, flipX, alpha, rawY)
        if not ns.Assets or not ns.Assets.GetOverlayTexCoords then
            if fState.shown then
                fState.shown = false
                tex:Hide()
            end
            return
        end
        if fState.overlayId ~= overlayId or fState.flipX ~= flipX then
            local fTex, u1, u2, v1, v2, fFilter = ns.Assets.GetOverlayTexCoords(overlayId, flipX)
            if not fTex then
                if fState.shown then
                    fState.shown = false
                    tex:Hide()
                end
                return
            end
            fState.overlayId = overlayId
            fState.flipX = flipX
            tex:SetTexture(fTex, "CLAMP", "CLAMP", fFilter or "LINEAR")
            tex:SetTexCoord(u1, u2, v1, v2)
        end
        if fState.w ~= w or fState.h ~= h then
            fState.w, fState.h = w, h
            tex:SetSize(w, h)
        end
        tex:ClearAllPoints()
        tex:SetPoint("CENTER", screenBgTex, "CENTER", px, rawY and py or (py + yShift))
        if tex.SetAlpha then
            tex:SetAlpha((alpha or 1) * transitionAlpha)
        end
        if not fState.shown then
            fState.shown = true
            tex:Show()
        end
    end

    local function placeFlame(tex, fState, w, h, px, py, flipX, alpha, rawY)
        placeOverlaySprite(tex, fState, "hearth_flame", w, h, px, py, flipX, alpha, rawY)
    end

    ---@param modeId string
    ---@param dn AzerotchiDayNightState
    ---@param tintR number
    ---@param tintG number
    ---@param tintB number
    local function updateAmbient(modeId, dn, tintR, tintG, tintB)
        local used = 0
        local isDay = (dn and dn.starAlpha or 0) < 0.35
        usedFlame1 = false
        usedFlame2 = false

        if modeId == "daycare" then
            -- 3 slow-drifting pixel clouds across upper sky (bounded strictly inside screenW with soft edge fade)
            for i = 1, 3 do
                used = used + 1
                local p = ambientParticles[used]
                local cw = (i == 2) and 18 or 14
                local cHalf = math.max(1, (screenW * 0.5) - (cw * 0.5) - 2)
                local cSpan = cHalf * 2
                local ct = ((p.seedX * cSpan + animClock * (3.2 + i * 0.8)) % cSpan) / cSpan
                local px = -cHalf + ct * cSpan
                local py = halfH - (6 + i * 7)
                placeAmbient(p, cw, 4, 0.94 * tintR, 0.96 * tintG, 1.0 * tintB, 0.42 * math.sin(ct * math.pi), px, py)
            end
            -- 3 gentle rising chimney smoke puffs from the Daycare cottage chimney mouth
            -- (34.5, 22) in the 224x64 artwork -> nx = -0.3460, ny = +0.1563 relative to full backdrop center
            local chimX = -0.3460 * screenW
            local chimBaseY = 0.1563 * screenH
            for i = 1, 3 do
                used = used + 1
                local p = ambientParticles[used]
                local life = ((animClock * 0.36) + (i - 1) * 0.33) % 1.0
                local px = chimX + math.sin(life * 5.0 + p.phase) * 3 + life * 10
                local py = chimBaseY + life * 22
                local sz = (life > 0.55) and 4 or 3
                local alpha = (1.0 - life) * 0.48
                placeAmbient(p, sz, sz, 0.88 * tintR, 0.90 * tintG, 0.94 * tintB, alpha, px, py, true)
            end
            -- 2 fluttering daytime meadow butterflies
            if isDay then
                for i = 1, 2 do
                    used = used + 1
                    local p = ambientParticles[used]
                    local px = math.sin(animClock * (0.45 + i * 0.15) + p.phase) * (halfW * 0.65)
                    local py = -halfH * 0.25 + math.sin(animClock * 3.8 + p.phase) * 5
                    local bw = (math.floor(animClock * 8 + i) % 2 == 0) and 3 or 2
                    local br = (i == 1) and 1.0 or 0.72
                    local bg = (i == 1) and 0.86 or 0.92
                    local bb = (i == 1) and 0.38 or 1.0
                    placeAmbient(p, bw, 2, br, bg, bb, 0.85, px, py)
                end
            end
        elseif modeId == "forest" then
            -- 2 slow-drifting clouds + 2 fluttering daytime butterflies
            for i = 1, 2 do
                used = used + 1
                local p = ambientParticles[used]
                local cHalf = math.max(1, (screenW * 0.5) - 9)
                local cSpan = cHalf * 2
                local ct = ((p.seedX * cSpan + animClock * (3.0 + i * 1.1)) % cSpan) / cSpan
                local px = -cHalf + ct * cSpan
                local py = halfH - (7 + i * 8)
                placeAmbient(p, 14, 4, 0.94 * tintR, 0.96 * tintG, 1.0 * tintB, 0.38 * math.sin(ct * math.pi), px, py)
            end
            if isDay then
                for i = 1, 2 do
                    used = used + 1
                    local p = ambientParticles[used]
                    local px = math.sin(animClock * (0.55 + i * 0.18) + p.phase) * (halfW * 0.7)
                    local py = -4 + math.sin(animClock * 4.2 + p.phase) * 5
                    local bw = (math.floor(animClock * 8 + i) % 2 == 0) and 3 or 2
                    placeAmbient(p, bw, 2, 1.0, (i == 1) and 0.88 or 0.72, (i == 1) and 0.40 or 0.96, 0.82, px, py)
                end
            end
        elseif modeId == "inn" then
            -- Tavern Hearth fireplace is centered at (50, 82) in the 128x128 tile:
            -- nx = (50 - 64) / 128 = -0.1094, ny = (64 - 82) / 128 = -0.1406
            local fx = -0.1094 * screenW
            local fy = -0.1406 * screenH
            local fireScale = screenW / 128
            local flick = 0.5 + 0.5 * math.sin(animClock * 7.8)
            local flip = (math.floor(animClock * 6.5) % 2) == 1
            local fw = math.max(18, math.floor((24 + flick * 2) * fireScale + 0.5))
            local fh = math.max(16, math.floor((20 + flick * 5) * fireScale + 0.5))
            usedFlame1 = true
            placeFlame(flameTex1, flame1State, fw, fh, fx, fy + (2 + flick * 1.5) * fireScale, flip, 0.90 + 0.10 * flick, true)

            -- 3 tiny glowing golden embers drifting lazily up inside the dark chimney
            for i = 1, 3 do
                used = used + 1
                local p = ambientParticles[used]
                local life = ((animClock * (0.38 + i * 0.11)) + i * 0.33) % 1.0
                local ex = fx + math.sin(animClock * 2.8 + p.phase) * (6 * fireScale)
                local ey = fy + (6 + life * 20) * fireScale
                placeAmbient(p, 2, 2, 1.0, 0.86 - 0.32 * life, 0.28, (1.0 - life) * 0.78, ex, ey, true)
            end
        elseif modeId == "dungeon" then
            -- Wall torches are at (20, 46) and (106, 46) in the 128x128 tile
            local torchY = 0.1406 * screenH
            local tScale = screenW / 128
            local f1 = 0.5 + 0.5 * math.sin(animClock * 8.2)
            local f2 = 0.5 + 0.5 * math.sin(animClock * 9.1 + 1.8)
            local flip1 = (math.floor(animClock * 7.0) % 2) == 1
            local flip2 = (math.floor(animClock * 7.0 + 1) % 2) == 1
            usedFlame1 = true
            placeFlame(
                flameTex1, flame1State,
                math.max(9, math.floor(11 * tScale + 0.5)),
                math.max(9, math.floor((11 + f1 * 3) * tScale + 0.5)),
                DUNGEON_TORCH_NX[1] * screenW, torchY + 2 * tScale, flip1, 0.85 + 0.15 * f1, true
            )
            usedFlame2 = true
            placeFlame(
                flameTex2, flame2State,
                math.max(9, math.floor(11 * tScale + 0.5)),
                math.max(9, math.floor((11 + f2 * 3) * tScale + 0.5)),
                DUNGEON_TORCH_NX[2] * screenW, torchY + 2 * tScale, flip2, 0.85 + 0.15 * f2, true
            )
            for i = 1, 3 do
                used = used + 1
                local p = ambientParticles[used]
                local px = -halfW + ((p.seedX * spanW + math.sin(animClock * 0.7 + p.phase) * 8) % spanW)
                local py = -halfH + ((p.seedY * spanH + animClock * 4.0) % spanH)
                placeAmbient(p, 2, 2, 0.76, 0.78, 0.86, 0.32, px, py)
            end
        elseif modeId == "volcanic" or modeId == "camp" then
            -- Rising glowing lava embers / campfire sparks
            for i = 1, 6 do
                used = used + 1
                local p = ambientParticles[used]
                local life = ((animClock * (0.35 + p.speed * 0.25)) + p.seedY) % 1.0
                local px = -halfW + ((p.seedX * spanW + math.sin(animClock * 2.4 + p.phase) * 6) % spanW)
                local py = -halfH + life * spanH
                local glow = (1.0 - life) * 0.85
                placeAmbient(p, 2, 2, 1.0, 0.48 + 0.40 * (1.0 - life), 0.14, glow, px, py)
            end
        elseif modeId == "coastal" or modeId == "ocean" then
            -- Shimmering water light-glints along the lower ocean band
            for i = 1, 5 do
                used = used + 1
                local p = ambientParticles[used]
                local shimmer = 0.25 + 0.75 * (0.5 + 0.5 * math.sin(animClock * (2.6 + i * 0.7) + p.phase))
                local px = -halfW + ((p.seedX * spanW + animClock * 4.5) % spanW)
                local py = -halfH + 8 + (i * 5)
                placeAmbient(p, 6, 2, 0.86 * tintR, 0.96 * tintG, 1.0 * tintB, shimmer * 0.45, px, py)
            end
        elseif modeId == "underwater" then
            -- Rising aqua air bubbles
            for i = 1, 6 do
                used = used + 1
                local p = ambientParticles[used]
                local life = ((animClock * (0.28 + p.speed * 0.22)) + p.seedY) % 1.0
                local px = -halfW + ((p.seedX * spanW + math.sin(animClock * 3.0 + p.phase) * 4) % spanW)
                local py = -halfH + life * spanH
                local sz = (i % 3 == 0) and 3 or 2
                placeAmbient(p, sz, sz, 0.74, 0.94, 1.0, 0.55 * (1.0 - life * 0.35), px, py)
            end
        elseif modeId == "spooky" then
            -- Two soft, feathered Duskwood ground mist banks creeping slowly across the bog (#408).
            -- Keep each mist sprite's full width inside [-screenW/2, +screenW/2] and fade alpha
            -- smoothly at both edges so mist never bleeds out over the shell bezel.
            local m1Half = math.max(1, (screenW * 0.5) - 28)
            local m1Span = m1Half * 2
            local m1t = ((animClock * 4.2 + 12) % m1Span) / m1Span
            local m1x = -m1Half + m1t * m1Span
            local m1y = -halfH + 11 + math.sin(animClock * 0.7) * 1.5
            local m1a = (0.44 + 0.10 * math.sin(animClock * 0.9)) * math.sin(m1t * math.pi)
            usedFlame1 = true
            placeOverlaySprite(flameTex1, flame1State, "spooky_mist", 56, 26, m1x, m1y, false, m1a)

            local m2Half = math.max(1, (screenW * 0.5) - 24)
            local m2Span = m2Half * 2
            local m2t = ((animClock * 2.8 + m2Span * 0.52) % m2Span) / m2Span
            local m2x = -m2Half + m2t * m2Span
            local m2y = -halfH + 18 + math.sin(animClock * 0.55 + 2.1) * 1.5
            local m2a = (0.34 + 0.08 * math.sin(animClock * 0.75 + 1.4)) * math.sin(m2t * math.pi)
            usedFlame2 = true
            placeOverlaySprite(flameTex2, flame2State, "spooky_mist", 48, 22, m2x, m2y, true, m2a)

            -- 4 subtle eerie pale-green & ghostly violet will-o'-wisp motes drifting around the gnarled trees
            for i = 1, 4 do
                used = used + 1
                local p = ambientParticles[used]
                local life = ((animClock * (0.16 + p.speed * 0.12)) + p.seedY) % 1.0
                local px = -halfW + ((p.seedX * spanW + math.sin(animClock * (1.1 + i * 0.18) + p.phase) * 7) % spanW)
                local py = -halfH + 12 + life * (spanH * 0.74)
                local pulse = 0.55 + 0.45 * (0.5 + 0.5 * math.sin(animClock * (2.2 + i * 0.4) + p.phase))
                local alpha = math.sin(life * math.pi) * pulse * 0.68
                local sz = (i % 2 == 0) and 3 or 2
                if i % 2 == 0 then
                    placeAmbient(p, sz, sz, 0.58, 0.96, 0.68, alpha, px, py, true)
                else
                    placeAmbient(p, sz, sz, 0.78, 0.64, 1.0, alpha, px, py, true)
                end
            end
        elseif modeId == "graveyard" then
            -- 2 delicate twinkling halo motes orbiting above the Spirit Healer NPC at (34, 44)
            local shX = -0.2344 * screenW
            local shY = 0.2422 * screenH
            for i = 1, 2 do
                used = used + 1
                local p = ambientParticles[used]
                local angle = animClock * 1.4 + (i - 1) * math.pi
                local mx = shX + math.cos(angle) * 7
                local my = shY + math.sin(angle) * 2.5
                local ma = 0.35 + 0.45 * (0.5 + 0.5 * math.sin(animClock * 3.0 + i * 1.7))
                placeAmbient(p, 2, 2, 0.84, 0.97, 1.0, ma, mx, my, true)
            end
            -- 4 rising translucent cyan spirit wisps drifting gently through the graveyard mist
            for i = 1, 4 do
                used = used + 1
                local p = ambientParticles[used]
                local life = ((animClock * (0.20 + p.speed * 0.14)) + p.seedY) % 1.0
                local px = -halfW + ((p.seedX * spanW + math.sin(animClock * 1.6 + p.phase) * 6) % spanW)
                local py = -halfH + life * (spanH * 0.85)
                local sz = (i % 2 == 0) and 3 or 2
                local alpha = math.sin(life * math.pi) * 0.62
                placeAmbient(p, sz, sz, 0.72, 0.94, 1.0, alpha, px, py)
            end
        elseif modeId == "jungle" then
            -- Floating golden-green jungle pollen & sun-motes
            for i = 1, 5 do
                used = used + 1
                local p = ambientParticles[used]
                local px = -halfW + ((p.seedX * spanW + math.sin(animClock * 0.9 + p.phase) * 10) % spanW)
                local py = -halfH + ((p.seedY * spanH + animClock * 5.0) % spanH)
                local alpha = 0.35 + 0.35 * math.sin(animClock * 2.1 + p.phase)
                placeAmbient(p, 2, 2, 0.92, 0.98, 0.52, alpha, px, py)
            end
        elseif modeId == "desert" then
            -- Pulsing Barrens heat-sun halo centered on the sun at (98, 24) in the 128x128 tile
            if isDay then
                local sunX = 0.2656 * screenW
                local sunY = 0.3125 * screenH
                local sunScale = screenW / 128
                local pulse = 0.5 + 0.5 * math.sin(animClock * 2.4)
                local outerSz = math.max(18, math.floor((28 + pulse * 8) * sunScale + 0.5))
                local innerSz = math.max(12, math.floor((20 + pulse * 4) * sunScale + 0.5))
                used = used + 1
                placeAmbient(ambientParticles[used], outerSz, outerSz, 1.0, 0.86, 0.42, 0.08 + 0.12 * pulse, sunX, sunY, true)
                used = used + 1
                placeAmbient(ambientParticles[used], innerSz, innerSz, 1.0, 0.96, 0.72, 0.12 + 0.14 * pulse, sunX, sunY, true)
            end
            -- Subtle drifting warm Barrens dust motes
            for i = 1, 5 do
                used = used + 1
                local p = ambientParticles[used]
                local px = -halfW + ((p.seedX * spanW + animClock * (14 + i * 2.5)) % spanW)
                local py = -halfH + ((p.seedY * spanH + math.sin(animClock * 1.4 + p.phase) * 4) % spanH)
                placeAmbient(p, 4, 2, 0.94 * tintR, 0.80 * tintG, 0.52 * tintB, 0.30, px, py)
            end
        elseif modeId == "snow" then
            -- Light ambient Dun Morogh snow flurries (distinct from full storm weather)
            for i = 1, 6 do
                used = used + 1
                local p = ambientParticles[used]
                local py = halfH - ((p.seedY * spanH + animClock * (10 + p.speed * 6)) % spanH)
                local px = -halfW + ((p.seedX * spanW + math.sin(animClock * 1.5 + p.phase) * 6) % spanW)
                placeAmbient(p, 2, 2, 0.95 * tintR, 0.98 * tintG, 1.0 * tintB, 0.58, px, py)
            end
        elseif modeId == "sky" then
            -- High-altitude drifting clouds (bounded strictly inside screenW with soft edge fade)
            for i = 1, 3 do
                used = used + 1
                local p = ambientParticles[used]
                local cHalf = math.max(1, (screenW * 0.5) - 10)
                local cSpan = cHalf * 2
                local ct = ((p.seedX * cSpan - animClock * (18 + i * 5)) % cSpan) / cSpan
                local px = -cHalf + ct * cSpan
                local py = -halfH + ((p.seedY * spanH) % spanH)
                placeAmbient(p, 16, 4, 0.96, 0.98, 1.0, 0.45 * math.sin(ct * math.pi), px, py)
            end
        elseif modeId == "zephras" then
            -- Gentle sky-island drifting clouds across upper sky + breezy sunlit air motes (#501)
            for i = 1, 3 do
                used = used + 1
                local p = ambientParticles[used]
                local cw = (i == 2) and 16 or 12
                local cHalf = math.max(1, (screenW * 0.5) - (cw * 0.5) - 2)
                local cSpan = cHalf * 2
                local ct = ((p.seedX * cSpan + animClock * (4.5 + i * 1.4)) % cSpan) / cSpan
                local px = -cHalf + ct * cSpan
                local py = halfH - (6 + i * 8)
                placeAmbient(p, cw, 4, 0.96 * tintR, 0.98 * tintG, 1.0 * tintB, 0.42 * math.sin(ct * math.pi), px, py)
            end
            for i = 1, 3 do
                used = used + 1
                local p = ambientParticles[used]
                local life = ((animClock * (0.24 + p.speed * 0.14)) + p.seedY) % 1.0
                local px = -halfW + ((p.seedX * spanW + animClock * (8 + i * 2.2)) % spanW)
                local py = -halfH + 14 + life * (spanH * 0.65) + math.sin(animClock * 2.2 + p.phase) * 3
                local alpha = math.sin(life * math.pi) * 0.58
                placeAmbient(p, 2, 2, 0.78 * tintR, 0.98 * tintG, 0.94 * tintB, alpha, px, py)
            end
        end

        if not usedFlame1 and flame1State.shown then
            flame1State.shown = false
            flameTex1:Hide()
        end
        if not usedFlame2 and flame2State.shown then
            flame2State.shown = false
            flameTex2:Hide()
        end
        for i = used + 1, prevAmbientUsed do
            local p = ambientParticles[i]
            if p.shown then
                p.shown = false
                p.tex:Hide()
            end
        end
        prevAmbientUsed = used
    end

    local function updateOutdoorParticles(envBackdrop, dn, wx, isOutdoor)
        if not isOutdoor then
            if prevStarsShown then
                prevStarsShown = false
                for i = 1, #stars do stars[i].tex:Hide() end
            end
            if prevFirefliesShown then
                prevFirefliesShown = false
                for i = 1, #fireflies do fireflies[i].tex:Hide() end
            end
            if prevWeatherCount > 0 then
                for i = 1, prevWeatherCount do weatherParticles[i].tex:Hide() end
                prevWeatherCount = 0
            end
            return
        end

        local showStars = dn.starAlpha > 0.05
        if showStars then
            for i = 1, #stars do
                local st = stars[i]
                local twinkle = 0.45 + 0.55 * (0.5 + 0.5 * math.sin(animClock * st.speed + st.phase))
                if st.tex.SetAlpha then
                    st.tex:SetAlpha(dn.starAlpha * twinkle * transitionAlpha)
                end
                if not prevStarsShown then
                    st.tex:Show()
                end
            end
            prevStarsShown = true
        elseif prevStarsShown then
            prevStarsShown = false
            for i = 1, #stars do stars[i].tex:Hide() end
        end

        local allowFireflies = dn.fireflyAlpha > 0.05
            and wx.kind ~= "rain"
            and wx.kind ~= "sandstorm"
            and ns.Environment.FIREFLY_BACKDROPS[envBackdrop] == true
        if allowFireflies then
            for i = 1, #fireflies do
                local ff = fireflies[i]
                local glow = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(animClock * ff.speed + ff.phase))
                local dx = math.sin(animClock * 0.9 + ff.phase) * 5
                local dy = math.cos(animClock * 1.2 + ff.phase) * 3
                ff.tex:ClearAllPoints()
                ff.tex:SetPoint("CENTER", screenBgTex, "CENTER", ff.x + dx, ff.y + dy)
                if ff.tex.SetAlpha then
                    ff.tex:SetAlpha(dn.fireflyAlpha * glow * transitionAlpha)
                end
                if not prevFirefliesShown then
                    ff.tex:Show()
                end
            end
            prevFirefliesShown = true
        elseif prevFirefliesShown then
            prevFirefliesShown = false
            for i = 1, #fireflies do fireflies[i].tex:Hide() end
        end

        local activeCount = 0
        if wx.kind ~= "clear" and #weatherParticles > 0 then
            activeCount = math.min(#weatherParticles, math.max(4, math.floor(4 + wx.intensity * (#weatherParticles - 4) + 0.5)))
        end
        for i = 1, activeCount do
            local wp = weatherParticles[i]
            if wx.kind == "rain" then
                local fallSpeed = (72 + wp.speed * 28) * (0.7 + 0.5 * wx.intensity)
                local py = halfH - ((wp.seedY * spanH + animClock * fallSpeed) % spanH)
                local px = -halfW + ((wp.seedX * spanW - animClock * 18) % spanW)
                if wp.lastW ~= 2 or wp.lastH ~= 7 then
                    wp.lastW, wp.lastH = 2, 7
                    wp.tex:SetSize(2, 7)
                end
                wp.tex:SetColorTexture(0.68, 0.84, 0.98, (0.55 + 0.30 * wx.intensity) * transitionAlpha)
                wp.tex:ClearAllPoints()
                wp.tex:SetPoint("CENTER", screenBgTex, "CENTER", px, py + yShift)
            elseif wx.kind == "snow" then
                local fallSpeed = (16 + wp.speed * 10) * (0.7 + 0.4 * wx.intensity)
                local py = halfH - ((wp.seedY * spanH + animClock * fallSpeed) % spanH)
                local sway = math.sin(animClock * (1.8 + wp.speed) + wp.phase) * 7
                local px = -halfW + ((wp.seedX * spanW + sway) % spanW)
                local sz = (i % 3 == 0) and 3 or 2
                if wp.lastW ~= sz or wp.lastH ~= sz then
                    wp.lastW, wp.lastH = sz, sz
                    wp.tex:SetSize(sz, sz)
                end
                wp.tex:SetColorTexture(0.94, 0.97, 1.0, (0.65 + 0.30 * wx.intensity) * transitionAlpha)
                wp.tex:ClearAllPoints()
                wp.tex:SetPoint("CENTER", screenBgTex, "CENTER", px, py + yShift)
            else
                local windSpeed = (82 + wp.speed * 32) * (0.75 + 0.5 * wx.intensity)
                local px = -halfW + ((wp.seedX * spanW + animClock * windSpeed) % spanW)
                local py = halfH - ((wp.seedY * spanH + animClock * 12) % spanH)
                local len = (i % 2 == 0) and 7 or 5
                if wp.lastW ~= len or wp.lastH ~= 2 then
                    wp.lastW, wp.lastH = len, 2
                    wp.tex:SetSize(len, 2)
                end
                wp.tex:SetColorTexture(0.90, 0.74, 0.44, (0.45 + 0.35 * wx.intensity) * transitionAlpha)
                wp.tex:ClearAllPoints()
                wp.tex:SetPoint("CENTER", screenBgTex, "CENTER", px, py + yShift)
            end
            if i > prevWeatherCount then
                wp.tex:Show()
            end
        end
        for i = activeCount + 1, prevWeatherCount do
            weatherParticles[i].tex:Hide()
        end
        prevWeatherCount = activeCount
    end

    function inst:SetTransitionAlpha(alpha)
        if type(alpha) ~= "number" then
            transitionAlpha = 1.0
        else
            transitionAlpha = math.max(0, math.min(1, alpha))
        end
    end

    function inst:HideAll()
        flame1State.shown = false
        flame2State.shown = false
        flameTex1:Hide()
        flameTex2:Hide()
        prevStarsShown = false
        prevFirefliesShown = false
        prevWeatherCount = 0
        prevAmbientUsed = 0
        for i = 1, #stars do stars[i].tex:Hide() end
        for i = 1, #fireflies do fireflies[i].tex:Hide() end
        for i = 1, #weatherParticles do weatherParticles[i].tex:Hide() end
        for i = 1, #ambientParticles do
            ambientParticles[i].shown = false
            ambientParticles[i].tex:Hide()
        end
    end

    ---@param backdropId? AzerotchiBackdropId|"daycare"
    function inst:Apply(backdropId)
        if not screenBgTex or not ns.Environment then
            return
        end
        local effectiveMode = defaultMode or backdropId or "forest"
        local envBackdrop = (effectiveMode == "daycare") and "forest" or effectiveMode
        ---@cast envBackdrop AzerotchiBackdropId
        local r, g, b, dn, wx, isOutdoor = ns.Environment.GetBackdropAtmosphere(envBackdrop)
        cachedMode = effectiveMode
        cachedEnvBackdrop = envBackdrop
        cachedR, cachedG, cachedB = r, g, b
        cachedDn = dn
        cachedWx = wx
        cachedIsOutdoor = isOutdoor
        if screenBgTex.SetVertexColor and (appliedBgR ~= r or appliedBgG ~= g or appliedBgB ~= b) then
            appliedBgR, appliedBgG, appliedBgB = r, g, b
            screenBgTex:SetVertexColor(r, g, b, 1)
        end

        updateAmbient(effectiveMode, dn, r, g, b)
        updateOutdoorParticles(envBackdrop, dn, wx, isOutdoor)
    end

    ---@param dt number
    ---@param backdropId? AzerotchiBackdropId|"daycare"
    function inst:Step(dt, backdropId)
        local step = dt or 0
        animClock = animClock + step
        atmosphereAccum = atmosphereAccum + step
        particleAccum = particleAccum + step
        local effectiveMode = defaultMode or backdropId or "forest"
        if atmosphereAccum >= ATMOSPHERE_POLL_INTERVAL or cachedMode ~= effectiveMode or not cachedDn then
            atmosphereAccum = 0
            particleAccum = 0
            self:Apply(backdropId)
        elseif particleAccum >= PARTICLE_STEP_INTERVAL then
            particleAccum = 0
            updateAmbient(effectiveMode, cachedDn, cachedR, cachedG, cachedB)
            updateOutdoorParticles(cachedEnvBackdrop, cachedDn, cachedWx, cachedIsOutdoor)
        end
    end

    return inst
end
