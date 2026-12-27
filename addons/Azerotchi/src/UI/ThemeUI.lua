---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiThemeUIModule
---@diagnostic disable-next-line: missing-fields
local ThemeUI = {}
ns.ThemeUI = ThemeUI

-- WoW-native sculpted 3D heirloom palette: wrought iron, hammered antique bronze,
-- warm oiled tavern leather, parchment gold ink, and crimson wax-seal accents (#425).
ThemeUI.PALETTE = {
    ironOuter = { 0.055, 0.042, 0.034, 0.98 },
    bronzeBorder = { 0.72, 0.54, 0.22, 0.98 },
    bronzeBright = { 0.96, 0.84, 0.50, 0.78 },
    bronzeShadow = { 0.34, 0.24, 0.10, 0.98 },
    bronzeSubtle = { 0.42, 0.31, 0.15, 0.92 },
    bronzeDivider = { 0.64, 0.48, 0.20, 0.95 },
    panelBg = { 0.105, 0.084, 0.070, 0.97 },
    panelBgTop = { 0.135, 0.108, 0.088, 0.98 },
    panelBgBot = { 0.075, 0.060, 0.050, 0.98 },
    headerBg = { 0.18, 0.138, 0.098, 0.98 },
    headerBgTop = { 0.235, 0.178, 0.122, 0.99 },
    headerBgBot = { 0.135, 0.102, 0.074, 0.99 },
    cardBg = { 0.135, 0.110, 0.090, 0.95 },
    cardBgTop = { 0.160, 0.128, 0.102, 0.96 },
    cardBgBot = { 0.105, 0.084, 0.068, 0.96 },
    cardActiveBg = { 0.225, 0.170, 0.108, 0.98 },
    cardMysteryBg = { 0.18, 0.11, 0.22, 0.95 },
    inputBg = { 0.055, 0.045, 0.038, 0.97 },
    hoverGold = { 0.96, 0.80, 0.38, 0.18 },
    btnDefaultBg = { 0.205, 0.158, 0.114, 0.98 },
    btnDefaultTop = { 0.265, 0.204, 0.145, 0.99 },
    btnDefaultBot = { 0.148, 0.112, 0.080, 0.99 },
    btnPrimaryBg = { 0.48, 0.12, 0.11, 0.98 },
    btnPrimaryTop = { 0.60, 0.16, 0.14, 0.99 },
    btnPrimaryBot = { 0.34, 0.08, 0.075, 0.99 },
    btnDangerBg = { 0.38, 0.10, 0.10, 0.98 },
    btnDangerTop = { 0.48, 0.13, 0.12, 0.99 },
    btnDangerBot = { 0.26, 0.065, 0.065, 0.99 },
    tabActiveBg = { 0.28, 0.205, 0.125, 0.98 },
    tabActiveTop = { 0.35, 0.26, 0.155, 0.99 },
    tabActiveBot = { 0.20, 0.148, 0.092, 0.99 },
    tabInactiveBg = { 0.13, 0.105, 0.086, 0.94 },
    tabInactiveTop = { 0.16, 0.128, 0.102, 0.95 },
    tabInactiveBot = { 0.095, 0.076, 0.062, 0.95 },
}

local P = ThemeUI.PALETTE

---Applies a vertical GPU gradient when running on the live WoW client (safe no-op in unit test mocks).
---@param tex any
---@param topCol number[]
---@param botCol number[]
function ThemeUI.ApplyVerticalGradient(tex, topCol, botCol)
    if not tex then
        return
    end
    if tex.SetGradient and type(CreateColor) == "function" then
        tex:SetColorTexture(1, 1, 1, 1)
        -- WoW VERTICAL gradient maps minColor -> bottom, maxColor -> top
        tex:SetGradient(
            "VERTICAL",
            CreateColor(botCol[1], botCol[2], botCol[3], botCol[4] or 1),
            CreateColor(topCol[1], topCol[2], topCol[3], topCol[4] or 1)
        )
    else
        tex:SetColorTexture(topCol[1], topCol[2], topCol[3], topCol[4] or 1)
    end
end

---Recolors a gradient-backed card texture cleanly with a white base + subtle vertical 3D sheen (#425).
---@param tex any
---@param r number
---@param g number
---@param b number
---@param a? number
function ThemeUI.SetCardFill(tex, r, g, b, a)
    if not tex then
        return
    end
    local alpha = a or 1
    ThemeUI.ApplyVerticalGradient(
        tex,
        { math.min(1, r * 1.18), math.min(1, g * 1.18), math.min(1, b * 1.18), alpha },
        { r * 0.78, g * 0.78, b * 0.78, alpha }
    )
end

---@param btn any
---@param bg any
local function applyPushedFeedback(btn, bg)
    if btn and btn.SetPushedTexture then
        local pushed = btn:CreateTexture(nil, "OVERLAY")
        pushed:SetAllPoints(bg)
        pushed:SetColorTexture(0, 0, 0, 0.30)
        btn:SetPushedTexture(pushed)
    end
end

---Creates a sculpted 3D bronze corner clasp + domed specular rivet on a panel corner.
---@param parent any
---@param point "TOPLEFT"|"TOPRIGHT"|"BOTTOMLEFT"|"BOTTOMRIGHT"
local function addCornerClasp(parent, point)
    local isTop = (point == "TOPLEFT" or point == "TOPRIGHT")
    local isLeft = (point == "TOPLEFT" or point == "BOTTOMLEFT")
    local sx = isLeft and 1 or -1
    local sy = isTop and -1 or 1

    -- Horizontal & vertical sculpted bronze L-bracket bars
    local hBar = parent:CreateTexture(nil, "OVERLAY", nil, 1)
    hBar:SetSize(14, 4)
    hBar:SetPoint(point, parent, point, sx * 1, sy * 1)
    hBar:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 0.98)

    local vBar = parent:CreateTexture(nil, "OVERLAY", nil, 1)
    vBar:SetSize(4, 14)
    vBar:SetPoint(point, parent, point, sx * 1, sy * 1)
    vBar:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 0.98)

    -- Specular edge on the clasp
    local hShine = parent:CreateTexture(nil, "OVERLAY", nil, 2)
    hShine:SetSize(12, 1)
    hShine:SetPoint(point, parent, point, sx * 2, sy * 1)
    hShine:SetColorTexture(P.bronzeBright[1], P.bronzeBright[2], P.bronzeBright[3], isTop and 0.85 or 0.35)

    -- Domed 3D bronze rivet at the corner nexus
    local rShadow = parent:CreateTexture(nil, "OVERLAY", nil, 2)
    rShadow:SetSize(7, 7)
    rShadow:SetPoint(point, parent, point, sx * 2, sy * 2)
    rShadow:SetColorTexture(P.ironOuter[1], P.ironOuter[2], P.ironOuter[3], 0.98)

    local rMid = parent:CreateTexture(nil, "OVERLAY", nil, 3)
    rMid:SetSize(5, 5)
    rMid:SetPoint("CENTER", rShadow, "CENTER", 0, 0)
    rMid:SetColorTexture(0.80, 0.62, 0.27, 1)

    local rShine = parent:CreateTexture(nil, "OVERLAY", nil, 4)
    rShine:SetSize(2, 2)
    rShine:SetPoint("TOPLEFT", rMid, "TOPLEFT", 1, -1)
    rShine:SetColorTexture(1.0, 0.94, 0.72, 0.95)
end

---Applies sculpted 3D WoW-native wrought-iron, antique bronze, and oiled leather chrome to a frame.
---@param frame any
---@param opts? { headerHeight?: number, rivets?: boolean }
---@return any? headerBg
function ThemeUI.ApplyPanelChrome(frame, opts)
    -- Soft layered outer drop shadow so the dialog lifts off the game world
    local shadowLayers = {
        { pad = 6, alpha = 0.16, ox = 2, oy = -3 },
        { pad = 3, alpha = 0.28, ox = 1, oy = -2 },
    }
    for i = 1, #shadowLayers do
        local sl = shadowLayers[i]
        local sh = frame:CreateTexture(nil, "BACKGROUND", nil, -4 + i)
        sh:SetPoint("TOPLEFT", frame, "TOPLEFT", -sl.pad + sl.ox, sl.pad + sl.oy)
        sh:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", sl.pad + sl.ox, -sl.pad + sl.oy)
        sh:SetColorTexture(0.01, 0.01, 0.015, sl.alpha)
    end

    -- Outer wrought-iron silhouette edge
    local outer = frame:CreateTexture(nil, "BACKGROUND", nil, 0)
    outer:SetAllPoints(frame)
    outer:SetColorTexture(P.ironOuter[1], P.ironOuter[2], P.ironOuter[3], P.ironOuter[4])

    -- Hammered antique bronze main rim
    local bronze = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    bronze:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    bronze:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    ThemeUI.ApplyVerticalGradient(bronze, { 0.84, 0.65, 0.30, 0.99 }, { 0.46, 0.33, 0.13, 0.99 })

    -- Directional 3D specular bevels on the outer bronze rim (bright top/left, shadowed bottom/right)
    local topBevel = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
    topBevel:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -1)
    topBevel:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -1)
    topBevel:SetHeight(1)
    topBevel:SetColorTexture(P.bronzeBright[1], P.bronzeBright[2], P.bronzeBright[3], 0.90)

    local leftBevel = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
    leftBevel:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -2)
    leftBevel:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 2)
    leftBevel:SetWidth(1)
    leftBevel:SetColorTexture(P.bronzeBright[1], P.bronzeBright[2], P.bronzeBright[3], 0.55)

    local botBevel = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
    botBevel:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 2, 1)
    botBevel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 1)
    botBevel:SetHeight(1)
    botBevel:SetColorTexture(P.bronzeShadow[1], P.bronzeShadow[2], P.bronzeShadow[3], 0.95)

    local rightBevel = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
    rightBevel:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -2)
    rightBevel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 2)
    rightBevel:SetWidth(1)
    rightBevel:SetColorTexture(P.bronzeShadow[1], P.bronzeShadow[2], P.bronzeShadow[3], 0.85)

    -- Deep recessed wrought-iron groove separating bronze rim from leather body
    local groove = frame:CreateTexture(nil, "BORDER", nil, 0)
    groove:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
    groove:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 4)
    groove:SetColorTexture(P.ironOuter[1], P.ironOuter[2], P.ironOuter[3], 0.98)

    -- Subtle inner gold filigree hairline
    local innerGold = frame:CreateTexture(nil, "BORDER", nil, 1)
    innerGold:SetPoint("TOPLEFT", frame, "TOPLEFT", 5, -5)
    innerGold:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -5, 5)
    innerGold:SetColorTexture(0.45, 0.34, 0.16, 0.65)

    -- Rich oiled-leather gradient panel body
    local inner = frame:CreateTexture(nil, "BORDER", nil, 2)
    inner:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -6)
    inner:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 6)
    ThemeUI.ApplyVerticalGradient(inner, P.panelBgTop, P.panelBgBot)

    -- Subtle bottom inner-lip highlight
    local innerBotGlow = frame:CreateTexture(nil, "BORDER", nil, 3)
    innerBotGlow:SetPoint("BOTTOMLEFT", inner, "BOTTOMLEFT", 0, 0)
    innerBotGlow:SetPoint("BOTTOMRIGHT", inner, "BOTTOMRIGHT", 0, 0)
    innerBotGlow:SetHeight(1)
    innerBotGlow:SetColorTexture(0.95, 0.78, 0.42, 0.14)

    local headerBg = nil
    local headerH = opts and opts.headerHeight or nil
    if headerH and headerH > 0 then
        headerBg = frame:CreateTexture(nil, "ARTWORK", nil, 0)
        headerBg:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -6)
        headerBg:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -6)
        headerBg:SetHeight(headerH)
        ThemeUI.ApplyVerticalGradient(headerBg, P.headerBgTop, P.headerBgBot)

        -- Subtle top specular sheen inside header
        local hTopSheen = frame:CreateTexture(nil, "ARTWORK", nil, 1)
        hTopSheen:SetPoint("TOPLEFT", headerBg, "TOPLEFT", 0, 0)
        hTopSheen:SetPoint("TOPRIGHT", headerBg, "TOPRIGHT", 0, 0)
        hTopSheen:SetHeight(1)
        hTopSheen:SetColorTexture(1.0, 0.88, 0.56, 0.22)

        -- Embossed antique-bronze divider bar under header
        local divider = frame:CreateTexture(nil, "OVERLAY", nil, 0)
        divider:SetPoint("TOPLEFT", headerBg, "BOTTOMLEFT", 0, 0)
        divider:SetPoint("TOPRIGHT", headerBg, "BOTTOMRIGHT", 0, 0)
        divider:SetHeight(1)
        divider:SetColorTexture(P.bronzeDivider[1], P.bronzeDivider[2], P.bronzeDivider[3], P.bronzeDivider[4])

        -- Soft cast drop shadow below the header bar onto the leather body
        local headerShadows = { 0.42, 0.24, 0.12, 0.05 }
        for i = 1, #headerShadows do
            local hSh = frame:CreateTexture(nil, "ARTWORK", nil, 2)
            hSh:SetPoint("TOPLEFT", headerBg, "BOTTOMLEFT", 0, -i)
            hSh:SetPoint("TOPRIGHT", headerBg, "BOTTOMRIGHT", 0, -i)
            hSh:SetHeight(1)
            hSh:SetColorTexture(0.01, 0.008, 0.01, headerShadows[i])
        end
    end

    if not opts or opts.rivets ~= false then
        addCornerClasp(frame, "TOPLEFT")
        addCornerClasp(frame, "TOPRIGHT")
        addCornerClasp(frame, "BOTTOMLEFT")
        addCornerClasp(frame, "BOTTOMRIGHT")
    end

    return headerBg
end

---Applies a recessed 3D engraved dark-leather inset card border and gradient fill to a row/card frame.
---@param card any
---@param isMystery? boolean
---@return any bg
---@return any border
function ThemeUI.ApplyCardChrome(card, isMystery)
    local border = card:CreateTexture(nil, "BACKGROUND", nil, 0)
    border:SetAllPoints(card)
    if isMystery then
        border:SetColorTexture(0.55, 0.36, 0.72, 0.94)
    else
        border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], P.bronzeSubtle[4])
    end

    local bg = card:CreateTexture(nil, "BORDER", nil, 0)
    bg:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -1, 1)
    if isMystery then
        ThemeUI.ApplyVerticalGradient(bg, { 0.22, 0.135, 0.28, 0.96 }, { 0.135, 0.08, 0.175, 0.96 })
    else
        ThemeUI.ApplyVerticalGradient(bg, P.cardBgTop, P.cardBgBot)
    end

    -- Subtle recessed top inner shadow + lit bottom bevel lip for tactile inset depth
    local topShadow = card:CreateTexture(nil, "ARTWORK", nil, 0)
    topShadow:SetPoint("TOPLEFT", bg, "TOPLEFT", 0, 0)
    topShadow:SetPoint("TOPRIGHT", bg, "TOPRIGHT", 0, 0)
    topShadow:SetHeight(2)
    topShadow:SetColorTexture(0.02, 0.015, 0.015, 0.34)

    local botLip = card:CreateTexture(nil, "ARTWORK", nil, 0)
    botLip:SetPoint("BOTTOMLEFT", bg, "BOTTOMLEFT", 0, 0)
    botLip:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", 0, 0)
    botLip:SetHeight(1)
    botLip:SetColorTexture(1.0, 0.88, 0.58, 0.12)

    applyPushedFeedback(card, bg)

    return bg, border
end

---Creates a sculpted 3D WoW crimson-wax & antique bronze close button.
---@param parent any
---@param headerAnchor any
---@param onClose fun()
---@return any
function ThemeUI.CreateCloseButton(parent, headerAnchor, onClose)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(22, 22)
    btn:SetPoint("RIGHT", headerAnchor, "RIGHT", -8, 0)

    local border = btn:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints(btn)
    border:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 0.96)

    local bg = btn:CreateTexture(nil, "BORDER")
    bg:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    ThemeUI.ApplyVerticalGradient(bg, P.btnPrimaryTop, P.btnPrimaryBot)

    local topSheen = btn:CreateTexture(nil, "ARTWORK")
    topSheen:SetPoint("TOPLEFT", bg, "TOPLEFT", 0, 0)
    topSheen:SetPoint("TOPRIGHT", bg, "TOPRIGHT", 0, 0)
    topSheen:SetHeight(1)
    topSheen:SetColorTexture(1.0, 0.80, 0.72, 0.38)

    local botShade = btn:CreateTexture(nil, "ARTWORK")
    botShade:SetPoint("BOTTOMLEFT", bg, "BOTTOMLEFT", 0, 0)
    botShade:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", 0, 0)
    botShade:SetHeight(1)
    botShade:SetColorTexture(0.05, 0.01, 0.01, 0.55)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(bg)
    hl:SetColorTexture(1, 0.85, 0.45, 0.28)

    applyPushedFeedback(btn, bg)

    local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    txt:SetPoint("CENTER", btn, "CENTER", 0, 0)
    txt:SetText("|cffffe299X|r")

    btn:SetScript("OnClick", onClose)
    return btn
end

---Creates a sculpted 3D beveled WoW button with vertical gradient, bronze trim, top specular edge, and bottom bevel.
---@param parent any
---@param w number
---@param h number
---@param label string
---@param variant? "default"|"primary"|"danger"|"tab"
---@param onClick? fun()
---@return any btn
function ThemeUI.CreateButton(parent, w, h, label, variant, onClick)
    local v = variant or "default"
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(w, h)

    local border = btn:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints(btn)
    if v == "tab" then
        border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.92)
    else
        border:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 0.96)
    end

    local bg = btn:CreateTexture(nil, "BORDER")
    bg:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    if v == "primary" then
        ThemeUI.ApplyVerticalGradient(bg, P.btnPrimaryTop, P.btnPrimaryBot)
    elseif v == "danger" then
        ThemeUI.ApplyVerticalGradient(bg, P.btnDangerTop, P.btnDangerBot)
    elseif v == "tab" then
        ThemeUI.ApplyVerticalGradient(bg, P.tabInactiveTop, P.tabInactiveBot)
    else
        ThemeUI.ApplyVerticalGradient(bg, P.btnDefaultTop, P.btnDefaultBot)
    end

    -- Crisp top specular highlight + dark bottom bevel shadow for tactile 3D button feel
    local sheen = btn:CreateTexture(nil, "ARTWORK")
    sheen:SetPoint("TOPLEFT", bg, "TOPLEFT", 0, 0)
    sheen:SetPoint("TOPRIGHT", bg, "TOPRIGHT", 0, 0)
    sheen:SetHeight(1)
    sheen:SetColorTexture(1, 0.92, 0.68, (v == "primary") and 0.30 or 0.22)

    local botEdge = btn:CreateTexture(nil, "ARTWORK")
    botEdge:SetPoint("BOTTOMLEFT", bg, "BOTTOMLEFT", 0, 0)
    botEdge:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", 0, 0)
    botEdge:SetHeight(1)
    botEdge:SetColorTexture(0.02, 0.01, 0.01, 0.50)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(bg)
    hl:SetColorTexture(P.hoverGold[1], P.hoverGold[2], P.hoverGold[3], P.hoverGold[4])

    applyPushedFeedback(btn, bg)

    local fontObj = (v == "primary") and "GameFontNormalSmall" or "GameFontHighlightSmall"
    local txt = btn:CreateFontString(nil, "OVERLAY", fontObj)
    txt:SetPoint("CENTER", btn, "CENTER", 0, 0)
    txt:SetText(label)

    btn._bg = bg
    btn._border = border
    btn._txt = txt
    btn.SetTabActive = function(self, active)
        if active then
            self._border:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 1)
            ThemeUI.ApplyVerticalGradient(self._bg, P.tabActiveTop, P.tabActiveBot)
        else
            self._border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.90)
            ThemeUI.ApplyVerticalGradient(self._bg, P.tabInactiveTop, P.tabInactiveBot)
        end
    end

    if onClick then
        btn:SetScript("OnClick", onClick)
    end
    return btn
end

---Creates a reusable clickable + draggable 3D beveled heirloom vertical scrollbar.
---Returns `scrollBar, scrollThumb, updateThumb(total, visibleRows, offset)`.
---@param parent any
---@param opts AzerotchiScrollbarOpts
---@return any scrollBar
---@return any scrollThumb
---@return fun(total: integer, visibleRows: integer, offset: integer) updateThumb
function ThemeUI.CreateScrollbar(parent, opts)
    local trackW = opts.width or 12
    local trackH = opts.height
    local thumbW = math.max(6, trackW - 4)

    local scrollBar = CreateFrame("Frame", nil, parent)
    scrollBar:SetSize(trackW, trackH)
    scrollBar:EnableMouse(true)
    if scrollBar.SetHitRectInsets then
        scrollBar:SetHitRectInsets(-4, -4, -2, -2)
    end
    if scrollBar.EnableMouseWheel then
        scrollBar:EnableMouseWheel(true)
    end

    local trackBorder = scrollBar:CreateTexture(nil, "BACKGROUND")
    trackBorder:SetAllPoints(scrollBar)
    trackBorder:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.55)

    local track = scrollBar:CreateTexture(nil, "BORDER")
    track:SetPoint("TOPLEFT", scrollBar, "TOPLEFT", 1, -1)
    track:SetPoint("BOTTOMRIGHT", scrollBar, "BOTTOMRIGHT", -1, 1)
    track:SetColorTexture(0.055, 0.045, 0.038, 0.96)

    local scrollThumb = scrollBar:CreateTexture(nil, "ARTWORK")
    scrollThumb:SetSize(thumbW, 80)
    scrollThumb:SetPoint("TOP", scrollBar, "TOP", 0, 0)

    local isDragging = false
    local isHovered = false
    local dragGrabOffset = nil
    local lastThumbH = 80

    local function applyThumbVisual()
        if isDragging then
            ThemeUI.ApplyVerticalGradient(scrollThumb, { 0.98, 0.82, 0.44, 1.0 }, { 0.68, 0.50, 0.22, 1.0 })
            trackBorder:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 0.90)
        elseif isHovered then
            ThemeUI.ApplyVerticalGradient(scrollThumb, { 0.92, 0.74, 0.36, 1.0 }, { 0.60, 0.44, 0.18, 1.0 })
            trackBorder:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 0.75)
        else
            ThemeUI.ApplyVerticalGradient(scrollThumb, { 0.80, 0.62, 0.28, 0.98 }, { 0.48, 0.34, 0.14, 0.98 })
            trackBorder:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.55)
        end
    end
    applyThumbVisual()

    local function getCursorY()
        if type(GetCursorPosition) ~= "function" then
            return nil
        end
        local scale = (scrollBar.GetEffectiveScale and scrollBar:GetEffectiveScale()) or 1
        if scale <= 0 then
            scale = 1
        end
        local _, cy = GetCursorPosition()
        return cy / scale
    end

    local function getThumbHeight()
        if scrollThumb.GetHeight then
            local h = scrollThumb:GetHeight()
            if type(h) == "number" and h > 0 then
                return h
            end
        end
        return lastThumbH
    end

    local function stopDrag()
        if not isDragging then
            return
        end
        isDragging = false
        dragGrabOffset = nil
        scrollBar:SetScript("OnUpdate", nil)
        if scrollBar.IsMouseOver then
            isHovered = scrollBar:IsMouseOver() == true
        end
        applyThumbVisual()
    end

    local function updateFromCursor()
        local maxOffset = opts.getMaxOffset()
        if maxOffset <= 0 then
            return
        end
        if not scrollBar.GetTop or not scrollBar.GetBottom then
            return
        end
        local cy = getCursorY()
        if not cy then
            return
        end
        local top = scrollBar:GetTop()
        local bottom = scrollBar:GetBottom()
        if not top or not bottom or top <= bottom then
            return
        end
        local thumbH = getThumbHeight()
        local grab = dragGrabOffset or (thumbH * 0.5)
        local travel = (top - bottom) - thumbH
        local frac
        if travel > 0 then
            frac = (top - (cy + grab)) / travel
        else
            frac = (top - cy) / (top - bottom)
        end
        if frac < 0 then
            frac = 0
        elseif frac > 1 then
            frac = 1
        end
        local targetOffset = math.floor(frac * maxOffset + 0.5)
        if targetOffset ~= opts.getOffset() then
            opts.setOffset(targetOffset)
        end
    end

    scrollBar:SetScript("OnEnter", function()
        isHovered = true
        applyThumbVisual()
    end)
    scrollBar:SetScript("OnLeave", function()
        isHovered = false
        applyThumbVisual()
    end)
    scrollBar:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" then
            return
        end
        if opts.getMaxOffset() <= 0 then
            return
        end
        isDragging = true
        applyThumbVisual()
        local cy = getCursorY()
        local tTop = scrollThumb.GetTop and scrollThumb:GetTop() or nil
        local tBot = scrollThumb.GetBottom and scrollThumb:GetBottom() or nil
        if cy and tTop and tBot and cy <= tTop and cy >= tBot then
            dragGrabOffset = tTop - cy
        else
            dragGrabOffset = getThumbHeight() * 0.5
            updateFromCursor()
        end
        scrollBar:SetScript("OnUpdate", function()
            if not isDragging then
                return
            end
            if type(IsMouseButtonDown) == "function" and not IsMouseButtonDown("LeftButton") then
                stopDrag()
                return
            end
            updateFromCursor()
        end)
    end)
    scrollBar:SetScript("OnMouseUp", function(_, button)
        if button == nil or button == "LeftButton" then
            stopDrag()
        end
    end)
    scrollBar:SetScript("OnHide", stopDrag)
    scrollBar:SetScript("OnMouseWheel", function(_, delta)
        local maxOffset = opts.getMaxOffset()
        if maxOffset <= 0 then
            return
        end
        local step = opts.wheelStep or 1
        local cur = opts.getOffset()
        local nextOff = (delta > 0) and (cur - step) or (cur + step)
        if nextOff < 0 then
            nextOff = 0
        elseif nextOff > maxOffset then
            nextOff = maxOffset
        end
        if nextOff ~= cur then
            opts.setOffset(nextOff)
        end
    end)

    local function updateThumb(total, visibleRows, offset)
        local curTrackH = (scrollBar.GetHeight and scrollBar:GetHeight()) or trackH
        if type(curTrackH) ~= "number" or curTrackH <= 0 then
            curTrackH = trackH
        end
        local maxOffset = math.max(0, total - visibleRows)
        local ratio = (total > 0) and math.min(1, visibleRows / total) or 1
        local thumbH = math.min(curTrackH, math.max(24, math.floor(curTrackH * ratio + 0.5)))
        lastThumbH = thumbH
        local travel = math.max(0, curTrackH - thumbH)
        local frac = (maxOffset > 0) and (offset / maxOffset) or 0
        local topY = -math.floor(travel * frac + 0.5)
        scrollThumb:SetSize(thumbW, thumbH)
        scrollThumb:ClearAllPoints()
        scrollThumb:SetPoint("TOP", scrollBar, "TOP", 0, topY)
    end

    scrollBar._thumb = scrollThumb
    scrollBar._trackBorder = trackBorder
    scrollBar._isDragging = function() return isDragging end
    return scrollBar, scrollThumb, updateThumb
end
