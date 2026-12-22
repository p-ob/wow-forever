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

local INN_FLAME_TONGUES = {
    { ox = -4.5, w = 4, baseH = 5, speed = 8.4, phase = 0.3, r = 1.0, g = 0.46, b = 0.10 },
    { ox = 0.0,  w = 5, baseH = 7, speed = 7.1, phase = 1.7, r = 1.0, g = 0.78, b = 0.24 },
    { ox = 4.5,  w = 4, baseH = 5, speed = 9.2, phase = 3.1, r = 1.0, g = 0.54, b = 0.14 },
}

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

    local animClock = 0
    local refreshAccum = 0
    local halfW = (screenW * 0.5) - 4
    local halfH = (usableH * 0.5) - 4
    local spanW = halfW * 2
    local spanH = halfH * 2
    local defaultMode = opts and opts.mode or nil

    ---@type AzerotchiSkyRendererInstance
    ---@diagnostic disable-next-line: missing-fields
    local inst = {
        stars = stars,
        fireflies = fireflies,
        weatherParticles = weatherParticles,
        ambientParticles = ambientParticles,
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
    local function placeAmbient(p, w, h, r, g, b, a, px, py)
        p.tex:SetSize(w, h)
        p.tex:SetColorTexture(r, g, b, a)
        p.tex:ClearAllPoints()
        p.tex:SetPoint("CENTER", screenBgTex, "CENTER", px, py + yShift)
        p.tex:Show()
    end

    ---@param modeId string
    ---@param dn AzerotchiDayNightState
    ---@param tintR number
    ---@param tintG number
    ---@param tintB number
    local function updateAmbient(modeId, dn, tintR, tintG, tintB)
        local used = 0
        local isDay = (dn and dn.starAlpha or 0) < 0.35

        if modeId == "daycare" then
            -- 3 slow-drifting pixel clouds across upper sky
            for i = 1, 3 do
                used = used + 1
                local p = ambientParticles[used]
                local cw = (i == 2) and 18 or 14
                local px = -halfW + ((p.seedX * spanW + animClock * (3.2 + i * 0.8)) % spanW)
                local py = halfH - (6 + i * 7)
                placeAmbient(p, cw, 4, 0.94 * tintR, 0.96 * tintG, 1.0 * tintB, 0.42, px, py)
            end
            -- 3 gentle rising chimney smoke puffs from the Daycare cottage chimney (left side)
            local chimX = -halfW + math.floor(screenW * 0.19)
            local chimBaseY = -halfH + math.floor(usableH * 0.56)
            for i = 1, 3 do
                used = used + 1
                local p = ambientParticles[used]
                local life = ((animClock * 0.36) + (i - 1) * 0.33) % 1.0
                local px = chimX + math.sin(life * 5.0 + p.phase) * 3 + life * 10
                local py = chimBaseY + life * 24
                local sz = (life > 0.55) and 4 or 3
                local alpha = (1.0 - life) * 0.48
                placeAmbient(p, sz, sz, 0.88 * tintR, 0.90 * tintG, 0.94 * tintB, alpha, px, py)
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
                local px = -halfW + ((p.seedX * spanW + animClock * (3.0 + i * 1.1)) % spanW)
                local py = halfH - (7 + i * 8)
                placeAmbient(p, 14, 4, 0.94 * tintR, 0.96 * tintG, 1.0 * tintB, 0.38, px, py)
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
            local fy = -0.1406 * usableH
            local fireScale = screenW / 128
            local glowPulse = 0.5 + 0.5 * math.sin(animClock * 4.8)
            -- Soft warm hearth light pulse across the firebox
            used = used + 1
            placeAmbient(
                ambientParticles[used],
                math.max(18, math.floor(28 * fireScale + 0.5)),
                math.max(14, math.floor(22 * fireScale + 0.5)),
                1.0, 0.56, 0.14, 0.08 + 0.08 * glowPulse,
                fx, fy + 2 * fireScale
            )
            -- 3 layered flickering flame tongues centered directly inside the hearth
            for i = 1, 3 do
                used = used + 1
                local tg = INN_FLAME_TONGUES[i]
                local flick = 0.5 + 0.5 * math.sin(animClock * tg.speed + tg.phase)
                local tw = math.max(2, math.floor(tg.w * fireScale + 0.5))
                local th = math.max(3, math.floor((tg.baseH + flick * 4.5) * fireScale + 0.5))
                local sway = math.sin(animClock * (tg.speed * 0.65) + tg.phase) * 1.2 * fireScale
                placeAmbient(
                    ambientParticles[used],
                    tw, th,
                    tg.r, tg.g + 0.14 * flick, tg.b, 0.68 + 0.26 * flick,
                    fx + tg.ox * fireScale + sway,
                    fy + (th * 0.35)
                )
            end
            -- 2 tiny glowing embers rising inside the dark chimney opening
            for i = 1, 2 do
                used = used + 1
                local p = ambientParticles[used]
                local life = ((animClock * (0.42 + i * 0.12)) + i * 0.47) % 1.0
                local ex = fx + math.sin(animClock * 3.1 + p.phase) * (5.5 * fireScale)
                local ey = fy + (4 + life * 22) * fireScale
                placeAmbient(p, 2, 2, 1.0, 0.84 - 0.28 * life, 0.28, (1.0 - life) * 0.72, ex, ey)
            end
        elseif modeId == "dungeon" then
            -- Wall torches are at (20, 46) and (106, 46) in the 128x128 tile
            local torchY = 0.1406 * usableH
            local tScale = screenW / 128
            for i = 1, 2 do
                used = used + 1
                local p = ambientParticles[used]
                local flick = 0.5 + 0.5 * math.sin(animClock * (8.2 + i * 2.1) + p.phase)
                local tw = math.max(2, math.floor(4 * tScale + 0.5))
                local th = math.max(3, math.floor((4 + flick * 3.5) * tScale + 0.5))
                placeAmbient(p, tw, th, 1.0, 0.66 + 0.26 * flick, 0.20, 0.65 + 0.30 * flick, DUNGEON_TORCH_NX[i] * screenW, torchY + (th * 0.25))
            end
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
            -- Slow-drifting pale Duskwood mist wisps
            for i = 1, 4 do
                used = used + 1
                local p = ambientParticles[used]
                local px = -halfW + ((p.seedX * spanW + animClock * (4.0 + i * 0.9)) % spanW)
                local py = -halfH + 10 + (i * 7) + math.sin(animClock * 1.2 + p.phase) * 2
                placeAmbient(p, 16, 4, 0.72, 0.80, 0.86, 0.20, px, py)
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
            -- High-altitude drifting clouds
            for i = 1, 3 do
                used = used + 1
                local p = ambientParticles[used]
                local px = -halfW + ((p.seedX * spanW - animClock * (18 + i * 5)) % spanW)
                local py = -halfH + ((p.seedY * spanH) % spanH)
                placeAmbient(p, 16, 4, 0.96, 0.98, 1.0, 0.45, px, py)
            end
        end

        for i = used + 1, AMBIENT_POOL_SIZE do
            ambientParticles[i].tex:Hide()
        end
    end

    function inst:HideAll()
        for i = 1, #stars do stars[i].tex:Hide() end
        for i = 1, #fireflies do fireflies[i].tex:Hide() end
        for i = 1, #weatherParticles do weatherParticles[i].tex:Hide() end
        for i = 1, #ambientParticles do ambientParticles[i].tex:Hide() end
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
        if screenBgTex.SetVertexColor then
            screenBgTex:SetVertexColor(r, g, b, 1)
        end

        updateAmbient(effectiveMode, dn, r, g, b)

        if not isOutdoor then
            for i = 1, #stars do stars[i].tex:Hide() end
            for i = 1, #fireflies do fireflies[i].tex:Hide() end
            for i = 1, #weatherParticles do weatherParticles[i].tex:Hide() end
            return
        end

        local showStars = dn.starAlpha > 0.05
        for i = 1, #stars do
            local st = stars[i]
            if showStars then
                local twinkle = 0.45 + 0.55 * math.sin(animClock * st.speed + st.phase)
                if st.tex.SetAlpha then
                    st.tex:SetAlpha(dn.starAlpha * twinkle)
                end
                st.tex:Show()
            else
                st.tex:Hide()
            end
        end

        local allowFireflies = dn.fireflyAlpha > 0.05
            and wx.kind ~= "rain"
            and wx.kind ~= "sandstorm"
            and ns.Environment.FIREFLY_BACKDROPS[envBackdrop] == true
        for i = 1, #fireflies do
            local ff = fireflies[i]
            if allowFireflies then
                local glow = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(animClock * ff.speed + ff.phase))
                local dx = math.sin(animClock * 0.9 + ff.phase) * 5
                local dy = math.cos(animClock * 1.2 + ff.phase) * 3
                ff.tex:ClearAllPoints()
                ff.tex:SetPoint("CENTER", screenBgTex, "CENTER", ff.x + dx, ff.y + dy)
                if ff.tex.SetAlpha then
                    ff.tex:SetAlpha(dn.fireflyAlpha * glow)
                end
                ff.tex:Show()
            else
                ff.tex:Hide()
            end
        end

        local activeCount = 0
        if wx.kind ~= "clear" and #weatherParticles > 0 then
            activeCount = math.min(#weatherParticles, math.max(4, math.floor(4 + wx.intensity * (#weatherParticles - 4) + 0.5)))
        end
        for i = 1, #weatherParticles do
            local wp = weatherParticles[i]
            if i <= activeCount then
                if wx.kind == "rain" then
                    local fallSpeed = (72 + wp.speed * 28) * (0.7 + 0.5 * wx.intensity)
                    local py = halfH - ((wp.seedY * spanH + animClock * fallSpeed) % spanH)
                    local px = -halfW + ((wp.seedX * spanW - animClock * 18) % spanW)
                    wp.tex:SetSize(2, 7)
                    wp.tex:SetColorTexture(0.68, 0.84, 0.98, 0.55 + 0.30 * wx.intensity)
                    wp.tex:ClearAllPoints()
                    wp.tex:SetPoint("CENTER", screenBgTex, "CENTER", px, py + yShift)
                elseif wx.kind == "snow" then
                    local fallSpeed = (16 + wp.speed * 10) * (0.7 + 0.4 * wx.intensity)
                    local py = halfH - ((wp.seedY * spanH + animClock * fallSpeed) % spanH)
                    local sway = math.sin(animClock * (1.8 + wp.speed) + wp.phase) * 7
                    local px = -halfW + ((wp.seedX * spanW + sway) % spanW)
                    local sz = (i % 3 == 0) and 3 or 2
                    wp.tex:SetSize(sz, sz)
                    wp.tex:SetColorTexture(0.94, 0.97, 1.0, 0.65 + 0.30 * wx.intensity)
                    wp.tex:ClearAllPoints()
                    wp.tex:SetPoint("CENTER", screenBgTex, "CENTER", px, py + yShift)
                else
                    local windSpeed = (82 + wp.speed * 32) * (0.75 + 0.5 * wx.intensity)
                    local px = -halfW + ((wp.seedX * spanW + animClock * windSpeed) % spanW)
                    local py = halfH - ((wp.seedY * spanH + animClock * 12) % spanH)
                    local len = (i % 2 == 0) and 7 or 5
                    wp.tex:SetSize(len, 2)
                    wp.tex:SetColorTexture(0.90, 0.74, 0.44, 0.45 + 0.35 * wx.intensity)
                    wp.tex:ClearAllPoints()
                    wp.tex:SetPoint("CENTER", screenBgTex, "CENTER", px, py + yShift)
                end
                wp.tex:Show()
            else
                wp.tex:Hide()
            end
        end
    end

    ---@param dt number
    ---@param backdropId? AzerotchiBackdropId|"daycare"
    function inst:Step(dt, backdropId)
        animClock = animClock + (dt or 0)
        refreshAccum = refreshAccum + (dt or 0)
        if refreshAccum >= 0.05 then
            refreshAccum = 0
            self:Apply(backdropId)
        end
    end

    return inst
end
