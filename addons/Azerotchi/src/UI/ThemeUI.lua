---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiThemeUIModule
---@diagnostic disable-next-line: missing-fields
local ThemeUI = {}
ns.ThemeUI = ThemeUI

-- WoW-native crafted heirloom palette: wrought iron, hammered antique bronze,
-- warm oiled tavern leather, parchment gold ink, and crimson wax-seal accents.
ThemeUI.PALETTE = {
    ironOuter = { 0.07, 0.055, 0.045, 0.98 },
    bronzeBorder = { 0.72, 0.54, 0.22, 0.98 },
    bronzeBright = { 0.95, 0.82, 0.48, 0.55 },
    bronzeSubtle = { 0.40, 0.30, 0.15, 0.92 },
    bronzeDivider = { 0.56, 0.41, 0.18, 0.90 },
    panelBg = { 0.095, 0.078, 0.066, 0.97 },
    headerBg = { 0.165, 0.128, 0.094, 0.98 },
    cardBg = { 0.135, 0.110, 0.090, 0.94 },
    cardActiveBg = { 0.215, 0.162, 0.105, 0.97 },
    cardMysteryBg = { 0.18, 0.11, 0.22, 0.95 },
    inputBg = { 0.055, 0.045, 0.038, 0.97 },
    hoverGold = { 0.96, 0.80, 0.38, 0.18 },
    btnDefaultBg = { 0.195, 0.152, 0.110, 0.97 },
    btnPrimaryBg = { 0.45, 0.11, 0.10, 0.98 },
    btnDangerBg = { 0.34, 0.09, 0.09, 0.98 },
    tabActiveBg = { 0.28, 0.205, 0.125, 0.98 },
    tabInactiveBg = { 0.13, 0.105, 0.086, 0.92 },
}

local P = ThemeUI.PALETTE

---@param btn any
---@param bg any
local function applyPushedFeedback(btn, bg)
    if btn and btn.SetPushedTexture then
        local pushed = btn:CreateTexture(nil, "OVERLAY")
        pushed:SetAllPoints(bg)
        pushed:SetColorTexture(0, 0, 0, 0.28)
        btn:SetPushedTexture(pushed)
    end
end

---@param parent any
---@param point string
---@param x number
---@param y number
local function addCornerRivet(parent, point, x, y)
    local outer = parent:CreateTexture(nil, "OVERLAY")
    outer:SetSize(6, 6)
    outer:SetPoint(point, parent, point, x, y)
    outer:SetColorTexture(P.ironOuter[1], P.ironOuter[2], P.ironOuter[3], 1)

    local mid = parent:CreateTexture(nil, "OVERLAY")
    mid:SetSize(4, 4)
    mid:SetPoint("CENTER", outer, "CENTER", 0, 0)
    mid:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 1)

    local shine = parent:CreateTexture(nil, "OVERLAY")
    shine:SetSize(2, 2)
    shine:SetPoint("TOPLEFT", mid, "TOPLEFT", 0, 0)
    shine:SetColorTexture(0.98, 0.88, 0.58, 0.95)
end

---Applies crafted WoW-native wrought-iron, antique bronze, and dark leather chrome to a frame.
---@param frame any
---@param opts? { headerHeight?: number, rivets?: boolean }
---@return any? headerBg
function ThemeUI.ApplyPanelChrome(frame, opts)
    local outer = frame:CreateTexture(nil, "BACKGROUND")
    outer:SetAllPoints(frame)
    outer:SetColorTexture(P.ironOuter[1], P.ironOuter[2], P.ironOuter[3], P.ironOuter[4])

    local bronze = frame:CreateTexture(nil, "BACKGROUND")
    bronze:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    bronze:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    bronze:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], P.bronzeBorder[4])

    local bevel = frame:CreateTexture(nil, "BORDER")
    bevel:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3)
    bevel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
    bevel:SetColorTexture(P.ironOuter[1], P.ironOuter[2], P.ironOuter[3], 0.98)

    local inner = frame:CreateTexture(nil, "BORDER")
    inner:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
    inner:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 4)
    inner:SetColorTexture(P.panelBg[1], P.panelBg[2], P.panelBg[3], P.panelBg[4])

    -- Subtle warm gold specular edge along top trim
    local topSheen = frame:CreateTexture(nil, "ARTWORK")
    topSheen:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -1)
    topSheen:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -3, -1)
    topSheen:SetHeight(1)
    topSheen:SetColorTexture(P.bronzeBright[1], P.bronzeBright[2], P.bronzeBright[3], P.bronzeBright[4])

    local headerBg = nil
    local headerH = opts and opts.headerHeight or nil
    if headerH and headerH > 0 then
        headerBg = frame:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4)
        headerBg:SetHeight(headerH)
        headerBg:SetColorTexture(P.headerBg[1], P.headerBg[2], P.headerBg[3], P.headerBg[4])

        local divider = frame:CreateTexture(nil, "OVERLAY")
        divider:SetPoint("TOPLEFT", headerBg, "BOTTOMLEFT", 0, 0)
        divider:SetPoint("TOPRIGHT", headerBg, "BOTTOMRIGHT", 0, 0)
        divider:SetHeight(1)
        divider:SetColorTexture(P.bronzeDivider[1], P.bronzeDivider[2], P.bronzeDivider[3], P.bronzeDivider[4])
    end

    if not opts or opts.rivets ~= false then
        addCornerRivet(frame, "TOPLEFT", 2, -2)
        addCornerRivet(frame, "TOPRIGHT", -2, -2)
        addCornerRivet(frame, "BOTTOMLEFT", 2, 2)
        addCornerRivet(frame, "BOTTOMRIGHT", -2, 2)
    end

    return headerBg
end

---Applies an engraved dark-leather inset card border and fill to a row/card frame.
---@param card any
---@param isMystery? boolean
---@return any bg
---@return any border
function ThemeUI.ApplyCardChrome(card, isMystery)
    local border = card:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints(card)
    if isMystery then
        border:SetColorTexture(0.55, 0.36, 0.72, 0.92)
    else
        border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], P.bronzeSubtle[4])
    end

    local bg = card:CreateTexture(nil, "BORDER")
    bg:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -1, 1)
    local fill = isMystery and P.cardMysteryBg or P.cardBg
    bg:SetColorTexture(fill[1], fill[2], fill[3], fill[4])

    local sheen = card:CreateTexture(nil, "ARTWORK")
    sheen:SetPoint("TOPLEFT", bg, "TOPLEFT", 0, 0)
    sheen:SetPoint("TOPRIGHT", bg, "TOPRIGHT", 0, 0)
    sheen:SetHeight(1)
    sheen:SetColorTexture(1, 0.90, 0.65, 0.08)

    applyPushedFeedback(card, bg)

    return bg, border
end

---Creates a framed WoW crimson-wax & antique bronze close button.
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
    border:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 0.95)

    local bg = btn:CreateTexture(nil, "BORDER")
    bg:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    bg:SetColorTexture(0.46, 0.13, 0.13, 0.96)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(bg)
    hl:SetColorTexture(1, 0.85, 0.45, 0.25)

    applyPushedFeedback(btn, bg)

    local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    txt:SetPoint("CENTER", btn, "CENTER", 0, 0)
    txt:SetText("|cffffe299X|r")

    btn:SetScript("OnClick", onClose)
    return btn
end

---Creates a beveled WoW-styled button with bronze trim, top sheen, and warm gold hover.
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
        border:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 0.92)
    end

    local bg = btn:CreateTexture(nil, "BORDER")
    bg:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    local fill = P.btnDefaultBg
    if v == "primary" then
        fill = P.btnPrimaryBg
    elseif v == "danger" then
        fill = P.btnDangerBg
    elseif v == "tab" then
        fill = P.tabInactiveBg
    end
    bg:SetColorTexture(fill[1], fill[2], fill[3], fill[4])

    local sheen = btn:CreateTexture(nil, "ARTWORK")
    sheen:SetPoint("TOPLEFT", bg, "TOPLEFT", 0, 0)
    sheen:SetPoint("TOPRIGHT", bg, "TOPRIGHT", 0, 0)
    sheen:SetHeight(1)
    sheen:SetColorTexture(1, 0.92, 0.68, 0.16)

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
            self._bg:SetColorTexture(P.tabActiveBg[1], P.tabActiveBg[2], P.tabActiveBg[3], P.tabActiveBg[4])
        else
            self._border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.90)
            self._bg:SetColorTexture(P.tabInactiveBg[1], P.tabInactiveBg[2], P.tabInactiveBg[3], P.tabInactiveBg[4])
        end
    end

    if onClick then
        btn:SetScript("OnClick", onClick)
    end
    return btn
end

---Creates a reusable clickable + draggable heirloom vertical scrollbar.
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

    local scrollBar = CreateFrame("Button", nil, parent)
    scrollBar:SetSize(trackW, trackH)
    scrollBar:EnableMouse(true)

    local track = scrollBar:CreateTexture(nil, "BORDER")
    track:SetAllPoints(scrollBar)
    track:SetColorTexture(0.08, 0.07, 0.06, 0.94)

    local scrollThumb = scrollBar:CreateTexture(nil, "ARTWORK")
    scrollThumb:SetSize(thumbW, 80)
    scrollThumb:SetPoint("TOP", scrollBar, "TOP", 0, 0)
    scrollThumb:SetColorTexture(0.62, 0.47, 0.22, 0.95)

    local isDragging = false
    local dragGrabOffset = nil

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
        local thumbH = (scrollThumb.GetHeight and scrollThumb:GetHeight()) or 80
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
        scrollThumb:SetColorTexture(0.78, 0.60, 0.30, 1.0)
    end)
    scrollBar:SetScript("OnLeave", function()
        if not isDragging then
            scrollThumb:SetColorTexture(0.62, 0.47, 0.22, 0.95)
        end
    end)
    scrollBar:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" then
            return
        end
        isDragging = true
        scrollThumb:SetColorTexture(0.86, 0.68, 0.34, 1.0)
        local cy = getCursorY()
        local tTop = scrollThumb.GetTop and scrollThumb:GetTop() or nil
        local tBot = scrollThumb.GetBottom and scrollThumb:GetBottom() or nil
        if cy and tTop and tBot and cy <= tTop and cy >= tBot then
            dragGrabOffset = tTop - cy
        else
            local thumbH = (scrollThumb.GetHeight and scrollThumb:GetHeight()) or 80
            dragGrabOffset = thumbH * 0.5
            updateFromCursor()
        end
        scrollBar:SetScript("OnUpdate", function()
            if isDragging then
                updateFromCursor()
            end
        end)
    end)

    local function stopDrag()
        if not isDragging then
            return
        end
        isDragging = false
        dragGrabOffset = nil
        scrollBar:SetScript("OnUpdate", nil)
        scrollThumb:SetColorTexture(0.62, 0.47, 0.22, 0.95)
    end
    scrollBar:SetScript("OnMouseUp", stopDrag)
    scrollBar:SetScript("OnHide", stopDrag)

    local function updateThumb(total, visibleRows, offset)
        local maxOffset = math.max(0, total - visibleRows)
        local ratio = (total > 0) and math.min(1, visibleRows / total) or 1
        local thumbH = math.max(24, math.floor(trackH * ratio + 0.5))
        local travel = math.max(0, trackH - thumbH)
        local frac = (maxOffset > 0) and (offset / maxOffset) or 0
        local topY = -math.floor(travel * frac + 0.5)
        scrollThumb:SetSize(thumbW, thumbH)
        scrollThumb:ClearAllPoints()
        scrollThumb:SetPoint("TOP", scrollBar, "TOP", 0, topY)
    end

    return scrollBar, scrollThumb, updateThumb
end
