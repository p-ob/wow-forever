---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiSkyRendererModule
---@diagnostic disable-next-line: missing-fields
local SkyRenderer = {}
ns.SkyRenderer = SkyRenderer

local STAR_SPECS = {
    { x = -44, y = 32, speed = 2.1, phase = 0.2, c = { 0.95, 0.97, 1.0 } },
    { x = -22, y = 38, speed = 1.6, phase = 1.4, c = { 1.0, 0.96, 0.82 } },
    { x = 8,   y = 35, speed = 2.5, phase = 2.6, c = { 0.85, 0.94, 1.0 } },
    { x = 32,  y = 39, speed = 1.9, phase = 3.8, c = { 1.0, 0.98, 0.90 } },
    { x = 48,  y = 28, speed = 2.3, phase = 5.0, c = { 0.90, 0.95, 1.0 } },
    { x = -8,  y = 26, speed = 1.7, phase = 0.9, c = { 1.0, 0.94, 0.80 } },
}

local FIREFLY_SPECS = {
    { x = -34, y = -8,  speed = 2.4, phase = 0.5 },
    { x = 28,  y = -4,  speed = 1.9, phase = 2.1 },
    { x = 6,   y = -14, speed = 2.7, phase = 4.2 },
}

---Creates an outdoor atmosphere renderer (day/night tint, stars, fireflies & weather particles)
---anchored inside a shell viewport.
---@param screen any
---@param screenBgTex any
---@param screenW number
---@param screenH number
---@return AzerotchiSkyRendererInstance
function SkyRenderer.Create(screen, screenBgTex, screenW, screenH)
    local stars = {}
    for i = 1, #STAR_SPECS do
        local sp = STAR_SPECS[i]
        local st = screen:CreateTexture(nil, "BORDER")
        st:SetSize(2, 2)
        st:SetPoint("CENTER", screen, "CENTER", sp.x, sp.y)
        st:SetColorTexture(sp.c[1], sp.c[2], sp.c[3], 1)
        st:Hide()
        stars[i] = { tex = st, speed = sp.speed, phase = sp.phase }
    end

    local fireflies = {}
    for i = 1, #FIREFLY_SPECS do
        local fp = FIREFLY_SPECS[i]
        local ft = screen:CreateTexture(nil, "BORDER")
        ft:SetSize(2, 2)
        ft:SetPoint("CENTER", screen, "CENTER", fp.x, fp.y)
        ft:SetColorTexture(1.0, 0.88, 0.36, 1)
        ft:Hide()
        fireflies[i] = { tex = ft, x = fp.x, y = fp.y, speed = fp.speed, phase = fp.phase }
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

    local animClock = 0
    local refreshAccum = 0
    local halfW = (screenW * 0.5) - 4
    local halfH = (screenH * 0.5) - 4
    local spanW = halfW * 2
    local spanH = halfH * 2

    ---@type AzerotchiSkyRendererInstance
    ---@diagnostic disable-next-line: missing-fields
    local inst = {
        stars = stars,
        fireflies = fireflies,
        weatherParticles = weatherParticles,
    }

    ---@param backdropId? AzerotchiBackdropId
    function inst:Apply(backdropId)
        if not screenBgTex or not ns.Environment then
            return
        end
        local r, g, b, dn, wx, isOutdoor = ns.Environment.GetBackdropAtmosphere(backdropId)
        if screenBgTex.SetVertexColor then
            screenBgTex:SetVertexColor(r, g, b, 1)
        end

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
            and ns.Environment.FIREFLY_BACKDROPS[backdropId] == true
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
                    wp.tex:SetPoint("CENTER", screenBgTex, "CENTER", px, py)
                elseif wx.kind == "snow" then
                    local fallSpeed = (16 + wp.speed * 10) * (0.7 + 0.4 * wx.intensity)
                    local py = halfH - ((wp.seedY * spanH + animClock * fallSpeed) % spanH)
                    local sway = math.sin(animClock * (1.8 + wp.speed) + wp.phase) * 7
                    local px = -halfW + ((wp.seedX * spanW + sway) % spanW)
                    local sz = (i % 3 == 0) and 3 or 2
                    wp.tex:SetSize(sz, sz)
                    wp.tex:SetColorTexture(0.94, 0.97, 1.0, 0.65 + 0.30 * wx.intensity)
                    wp.tex:ClearAllPoints()
                    wp.tex:SetPoint("CENTER", screenBgTex, "CENTER", px, py)
                else
                    local windSpeed = (82 + wp.speed * 32) * (0.75 + 0.5 * wx.intensity)
                    local px = -halfW + ((wp.seedX * spanW + animClock * windSpeed) % spanW)
                    local py = halfH - ((wp.seedY * spanH + animClock * 12) % spanH)
                    local len = (i % 2 == 0) and 7 or 5
                    wp.tex:SetSize(len, 2)
                    wp.tex:SetColorTexture(0.90, 0.74, 0.44, 0.45 + 0.35 * wx.intensity)
                    wp.tex:ClearAllPoints()
                    wp.tex:SetPoint("CENTER", screenBgTex, "CENTER", px, py)
                end
                wp.tex:Show()
            else
                wp.tex:Hide()
            end
        end
    end

    ---@param dt number
    ---@param backdropId? AzerotchiBackdropId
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
