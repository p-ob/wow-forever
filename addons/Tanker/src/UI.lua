---@type string, TankerNS
local _, ns = ...

---@class TankerUI
local UI = {}
ns.UI = UI

local LAYOUT = {
    WIDTH = 264,
    PAD = 9,
    HEADER_HEIGHT = 24,
    ROW_HEIGHT = 19,
    ROW_GAP = 3,
    BANNER_HEIGHT = 21,
    COARSE_BAR_HEIGHT = 23,
    PACK_HEIGHT = 26,
    PACK_BAR_HEIGHT = 4,
    HEALER_BAR_HEIGHT = 20,
    ALERT_THROTTLE_SECONDS = 3.0,
}

local THEME = {
    ADDON_ICON = "Interface\\AddOns\\Tanker\\icon.tga",
    BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar",
    PANEL_BG_TEXTURE = "Interface\\FrameGeneral\\UI-Background-Rock",
    PANEL_EDGE_TEXTURE = "Interface\\Tooltips\\UI-Tooltip-Border",
    HEADER_BG_TEXTURE = "Interface\\FrameGeneral\\UI-Background-Marble",
    PACK_ICON = "Interface\\Icons\\Ability_Defend",
    HEALER_ICON = "Interface\\Icons\\Spell_Holy_FlashHeal",
    DRINK_ICON = "Interface\\Icons\\INV_Drink_07",
    DEFAULT_WATCHDOG_ICON = "Interface\\Icons\\Spell_Holy_SealOfFury",

    PANEL_BG = { 0.18, 0.16, 0.14, 0.95 },
    PANEL_VEIL = { 0.04, 0.03, 0.02, 0.58 },
    HEADER_MARBLE = { 0.24, 0.19, 0.14, 0.95 },
    HEADER_TINT = { 0.15, 0.12, 0.09, 0.88 },
    BORDER = { 0.72, 0.59, 0.36, 0.95 },
    BORDER_SUBTLE = { 0.44, 0.36, 0.23, 0.92 },
    BORDER_GOLD = { 0.85, 0.70, 0.35, 1.00 },
    ROW_BG = { 0.07, 0.06, 0.04, 0.82 },
    CONTROL_BG = { 0.10, 0.08, 0.06, 0.72 },
    CONTROL_HOVER = { 0.22, 0.16, 0.11, 0.95 },
    WATCHDOG_BG = { 0.34, 0.13, 0.09, 0.95 },
    WATCHDOG_BORDER = { 0.90, 0.56, 0.18, 0.92 },
    TEXT_PARCHMENT = { 0.92, 0.86, 0.72 },
    TEXT_MUTED = { 0.68, 0.62, 0.50 },
    DANGER = { 0.95, 0.24, 0.20 },
    WARNING = { 0.96, 0.62, 0.16 },
    SUCCESS = { 0.45, 0.90, 0.56 },
    SECRET_BAR = { 0.50, 0.44, 0.35 },
}

local WOW_BACKDROP = {
    bgFile = THEME.PANEL_BG_TEXTURE,
    edgeFile = THEME.PANEL_EDGE_TEXTURE,
    tile = true,
    tileSize = 128,
    edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local state = {
    mainFrame = nil,
    ---@type "auto"|"show"|"hide"
    manualVisibility = "auto",
    ---@type TankerTestMode
    testMode = "off",
    lastTargetStatus = nil,
    lastHealerAggro = false,
    lastPackLoose = 0,
    lastAlertAt = 0,
    ---@type TankerHealerEntry[]
    lastHealers = {},
    ---@type TankerPackSummary?
    lastPack = nil,
    pulseMode = "none",
    pulseElapsed = 0,
}

---@return number
local function now()
    if type(_G.GetTime) == "function" then
        return _G.GetTime()
    end
    return 0
end

---@return boolean
local function isInCombat()
    if type(_G.InCombatLockdown) == "function" and _G.InCombatLockdown() == true then
        return true
    end
    if type(_G.UnitAffectingCombat) == "function" then
        local c = _G.UnitAffectingCombat("player")
        if not ns.Util.IsSecret(c) and c == true then
            return true
        end
    end
    return false
end

---@return boolean
local function isInAnyGroup()
    if type(_G.IsInRaid) == "function" and _G.IsInRaid() == true then
        return true
    end
    if type(_G.IsInGroup) == "function" and _G.IsInGroup() == true then
        return true
    end
    return false
end

---@param fs any
local function styleFontString(fs)
    if type(fs.SetShadowOffset) == "function" then
        fs:SetShadowOffset(1, -1)
    end
    if type(fs.SetShadowColor) == "function" then
        fs:SetShadowColor(0, 0, 0, 1)
    end
    if type(fs.SetWordWrap) == "function" then
        fs:SetWordWrap(false)
    end
end

---@param tex any
---@param path string
---@param crop boolean
local function applyIconTexture(tex, path, crop)
    if type(tex.SetTexture) == "function" then
        tex:SetTexture(path)
    end
    if type(tex.SetTexCoord) == "function" then
        if crop then
            tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        else
            tex:SetTexCoord(0, 1, 0, 1)
        end
    end
end

---@param parent any
---@param color number[]
---@return any[]
local function addBorder(parent, color)
    local top = parent:CreateTexture(nil, "BORDER")
    top:SetHeight(1)
    top:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
    top:SetColorTexture(color[1], color[2], color[3], color[4] or 1)

    local bot = parent:CreateTexture(nil, "BORDER")
    bot:SetHeight(1)
    bot:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 0)
    bot:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
    bot:SetColorTexture(color[1], color[2], color[3], color[4] or 1)

    local left = parent:CreateTexture(nil, "BORDER")
    left:SetWidth(1)
    left:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 0)
    left:SetColorTexture(color[1], color[2], color[3], color[4] or 1)

    local right = parent:CreateTexture(nil, "BORDER")
    right:SetWidth(1)
    right:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
    right:SetColorTexture(color[1], color[2], color[3], color[4] or 1)

    return { top, bot, left, right }
end

---@param parent any
---@param size number
---@return any
local function createFramedIcon(parent, size)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetWidth(size + 2)
    holder:SetHeight(size + 2)

    local bg = holder:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(holder)
    bg:SetColorTexture(0.04, 0.03, 0.02, 0.95)

    local tex = holder:CreateTexture(nil, "ARTWORK")
    tex:SetWidth(size)
    tex:SetHeight(size)
    tex:SetPoint("CENTER", holder, "CENTER", 0, 0)
    holder.tex = tex

    holder.borders = addBorder(holder, THEME.BORDER_SUBTLE)
    return holder
end

---@param soundKey "click"|"warning"|"danger"
local function playSound(soundKey)
    local playSoundFn = _G.PlaySound
    if type(playSoundFn) ~= "function" then
        return
    end
    local kit = _G.SOUNDKIT
    if type(kit) ~= "table" then
        return
    end
    local soundID = nil
    if soundKey == "click" then
        soundID = kit.IG_MAINMENU_OPTION_CHECKBOX_ON
    elseif soundKey == "danger" then
        soundID = kit.RAID_WARNING or kit.IG_QUEST_FAILED or kit.READY_CHECK
    else
        soundID = kit.READY_CHECK or kit.UI_BNET_TOAST or kit.IG_MAINMENU_OPTION_CHECKBOX_ON
    end
    if soundID then
        pcall(playSoundFn, soundID, "Master")
    end
end

---@param alertKind "warning"|"danger"
local function playAlertSound(alertKind)
    local db = ns.Store.GetDB()
    if not db.soundAlerts then
        return
    end
    local t = now()
    if t > 0 and (t - state.lastAlertAt) < LAYOUT.ALERT_THROTTLE_SECONDS then
        return
    end
    state.lastAlertAt = t
    playSound(alertKind)
end

---@param status? integer
---@param role TankerEffectiveRole
---@return number, number, number
local function getRoleAwareStatusColor(status, role)
    if type(status) ~= "number" then
        return 0.48, 0.42, 0.34
    end
    if role == "tank" then
        if status == 3 then
            return 0.22, 0.68, 0.28
        elseif status == 2 then
            return 0.92, 0.56, 0.10
        else
            return 0.85, 0.18, 0.16
        end
    end
    if status == 0 then
        return 0.22, 0.68, 0.28
    elseif status == 1 then
        return 0.94, 0.76, 0.12
    elseif status == 2 then
        return 0.92, 0.46, 0.10
    end
    return 0.85, 0.18, 0.16
end

---@param point? string
---@return boolean
local function isTopAnchor(point)
    return point == "TOP" or point == "TOPLEFT" or point == "TOPRIGHT"
end

---@param frame any
---@param requireBounds? boolean
local function anchorToTopLeft(frame, requireBounds)
    local curDB = ns.Store.GetDB()
    local uiParent = _G.UIParent
    if type(frame.GetLeft) == "function"
        and type(frame.GetTop) == "function"
        and type(uiParent) == "table"
        and type(uiParent.GetTop) == "function"
    then
        local left = frame:GetLeft()
        local top = frame:GetTop()
        local uiTop = uiParent:GetTop()
        if type(left) == "number" and type(top) == "number" and type(uiTop) == "number" then
            local frameScale = type(frame.GetEffectiveScale) == "function" and frame:GetEffectiveScale() or 1
            local parentScale = type(uiParent.GetEffectiveScale) == "function" and uiParent:GetEffectiveScale() or 1
            if type(frameScale) ~= "number" or frameScale <= 0 then
                frameScale = 1
            end
            if type(parentScale) ~= "number" or parentScale <= 0 then
                parentScale = 1
            end
            local uiTopInFrameSpace = uiTop * (parentScale / frameScale)
            local offsetX = math.floor(left + 0.5)
            local offsetY = math.floor((top - uiTopInFrameSpace) + 0.5)
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", uiParent, "TOPLEFT", offsetX, offsetY)
            curDB.point = "TOPLEFT"
            curDB.relPoint = "TOPLEFT"
            curDB.x = offsetX
            curDB.y = offsetY
            return
        end
    end
    if requireBounds then
        return
    end
    local point, _, relPoint, x, y = frame:GetPoint()
    curDB.point = point or "TOP"
    curDB.relPoint = relPoint or "CENTER"
    curDB.x = x or 0
    curDB.y = y or 0
end

---@param frame any
local function normalizeTopAnchorIfNeeded(frame)
    local curDB = ns.Store.GetDB()
    if isTopAnchor(curDB.point) then
        return
    end
    anchorToTopLeft(frame, true)
end

---@return TankerThreatSnapshot, TankerPackSummary, TankerWatchdogState, TankerHealerEntry[]
local function buildTestData()
    local role = ns.Threat.GetEffectiveRole()
    local watchdog = {
        applicable = true,
        active = false,
        missing = true,
        label = "Righteous Fury Missing (Preview)",
        icon = THEME.DEFAULT_WATCHDOG_ICON,
        secret = false,
    }
    local looseMob = {
        unit = "nameplate4",
        name = "Defias Pillager",
        state = "loose",
        targetName = "Elune",
        targetClass = "PRIEST",
    }
    local pack = {
        engaged = 4,
        secure = 2,
        slipping = 1,
        loose = 1,
        secretCount = 0,
        mobs = {
            looseMob,
            { unit = "nameplate3", name = "Defias Trapper", state = "slipping", targetName = "Pyroblast", targetClass = "MAGE" },
            { unit = "nameplate1", name = "Defias Highwayman", state = "secure" },
            { unit = "nameplate2", name = "Defias Smuggler", state = "secure" },
        },
        firstLoose = looseMob,
    }
    local healers = {
        {
            unit = "party1",
            name = "Elune",
            classFile = "PRIEST",
            manaPct = 34,
            manaSecret = false,
            isDead = false,
            isOffline = false,
            isDrinking = false,
            hasAggro = false,
            threatStatus = 0,
        },
        {
            unit = "party4",
            name = "Malfurion",
            classFile = "DRUID",
            manaPct = 78,
            manaSecret = false,
            isDead = false,
            isOffline = false,
            isDrinking = false,
            hasAggro = false,
            threatStatus = 0,
        },
    }

    if state.testMode == "coarse" then
        local snapshot = {
            hasTarget = true,
            mode = "coarse",
            targetName = "Ragnaros (Preview)",
            entries = {},
            status = role == "tank" and 2 or 1,
            statusLabel = role == "tank" and "Losing Aggro" or "High Threat",
            targetOfTarget = "Uther",
            targetOfTargetClass = "PALADIN",
            playerGlobalStatus = 2,
            stateSecret = false,
        }
        return snapshot, pack, watchdog, healers
    end

    local entries = {
        {
            unit = "player",
            name = "You",
            classFile = ns.Util.SafeUnitClass("player") or "PALADIN",
            isPlayer = true,
            isTanking = true,
            status = 3,
            scaledPct = 100,
            rawPct = 100,
            rawThreat = 14820,
        },
        {
            unit = "party2",
            name = "Pyroblast",
            classFile = "MAGE",
            isPlayer = false,
            isTanking = false,
            status = 1,
            scaledPct = 86,
            rawPct = 86,
            rawThreat = 12745,
        },
        {
            unit = "party3",
            name = "Stabby",
            classFile = "ROGUE",
            isPlayer = false,
            isTanking = false,
            status = 0,
            scaledPct = 71,
            rawPct = 71,
            rawThreat = 10520,
        },
        {
            unit = "party1",
            name = "Elune",
            classFile = "PRIEST",
            isPlayer = false,
            isTanking = false,
            status = 0,
            scaledPct = 38,
            rawPct = 38,
            rawThreat = 5630,
        },
    }

    local snapshot = {
        hasTarget = true,
        mode = "detailed",
        targetName = "Onyxia (Preview)",
        entries = entries,
        playerEntry = entries[1],
        playerRank = 1,
        tankEntry = entries[1],
        secondEntry = entries[2],
        leadRaw = entries[1].rawThreat - entries[2].rawThreat,
        secondPct = entries[2].scaledPct,
        gapToTankRaw = nil,
        status = 3,
        statusLabel = "Tanking",
        targetOfTarget = "You",
        targetOfTargetClass = "PALADIN",
        playerGlobalStatus = 3,
        stateSecret = false,
    }
    return snapshot, pack, watchdog, healers
end

---@param owner any
local function showHealerTooltip(owner)
    local tooltip = _G.GameTooltip
    if type(tooltip) ~= "table" or type(tooltip.SetOwner) ~= "function" then
        return
    end
    local healers = state.lastHealers
    if not healers or #healers == 0 then
        return
    end
    tooltip:SetOwner(owner, "ANCHOR_TOP")
    tooltip:SetText("Healer Watch", 1.0, 0.82, 0.0)
    for i = 1, #healers do
        local h = healers[i]
        local nameText = ns.Util.ClassColorText(h.name, h.classFile)
        local statusText
        if h.hasAggro then
            statusText = "|cffff3b30AGGRO!|r"
        elseif h.isDead then
            statusText = "|cff999999DEAD|r"
        elseif h.isOffline then
            statusText = "|cff999999OFFLINE|r"
        elseif h.manaSecret then
            statusText = "|cffb3a282Restricted|r"
        elseif type(h.manaPct) == "number" then
            if h.isDrinking then
                statusText = string.format("|cff4fc3f7Drink %d%%|r", h.manaPct)
            elseif h.manaPct < 25 then
                statusText = string.format("|cffff9f40%d%% LOW|r", h.manaPct)
            else
                statusText = string.format("|cff66b2ff%d%%|r", h.manaPct)
            end
        else
            statusText = "--%"
        end
        if type(tooltip.AddDoubleLine) == "function" then
            tooltip:AddDoubleLine(nameText, statusText, 1, 1, 1, 1, 1, 1)
        elseif type(tooltip.AddLine) == "function" then
            tooltip:AddLine(nameText .. "  " .. statusText, 1, 1, 1)
        end
    end
    if type(tooltip.Show) == "function" then
        tooltip:Show()
    end
end

---@param owner any
local function showPackTooltip(owner)
    local tooltip = _G.GameTooltip
    if type(tooltip) ~= "table" or type(tooltip.SetOwner) ~= "function" then
        return
    end
    local pack = state.lastPack
    if not pack or pack.engaged <= 0 then
        return
    end
    tooltip:SetOwner(owner, "ANCHOR_TOP")
    tooltip:SetText(string.format("Pack Aggro (%d off-target)", pack.engaged), 1.0, 0.82, 0.0)
    local mobs = pack.mobs or {}
    local shown = 0
    for i = 1, #mobs do
        if shown >= 8 then
            break
        end
        local m = mobs[i]
        local stateTag
        if m.state == "loose" then
            stateTag = "|cffff4d4dLoose|r"
        elseif m.state == "slipping" then
            stateTag = "|cffffb033Slipping|r"
        elseif m.state == "secret" then
            stateTag = "|cffb3a282Hidden|r"
        else
            stateTag = "|cff66dd77Secure|r"
        end
        local left = m.name
        if m.targetName and m.state ~= "secure" then
            left = left .. " |cff8c7853->|r " .. ns.Util.ClassColorText(m.targetName, m.targetClass)
        end
        if type(tooltip.AddDoubleLine) == "function" then
            tooltip:AddDoubleLine(left, stateTag, 0.92, 0.86, 0.72, 1, 1, 1)
        elseif type(tooltip.AddLine) == "function" then
            tooltip:AddLine(left .. " (" .. stateTag .. ")", 0.92, 0.86, 0.72)
        end
        shown = shown + 1
    end
    if #mobs > shown and type(tooltip.AddLine) == "function" then
        tooltip:AddLine(string.format("...and %d more", #mobs - shown), 0.68, 0.62, 0.50)
    end
    if type(tooltip.Show) == "function" then
        tooltip:Show()
    end
end

local function hideTooltip()
    local tooltip = _G.GameTooltip
    if type(tooltip) == "table" and type(tooltip.Hide) == "function" then
        tooltip:Hide()
    end
end

---@param parent any
---@param height number
---@param withIcon? boolean
---@return any
local function createThreatRow(parent, height, withIcon)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetHeight(height)
    bar:SetStatusBarTexture(THEME.BAR_TEXTURE)
    bar:SetMinMaxValues(0, 100)
    bar:SetValue(0)

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(bar)
    bg:SetColorTexture(THEME.ROW_BG[1], THEME.ROW_BG[2], THEME.ROW_BG[3], THEME.ROW_BG[4])
    bar.bg = bg

    local topEdge = bar:CreateTexture(nil, "BORDER")
    topEdge:SetHeight(1)
    topEdge:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
    topEdge:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 0, 0)
    topEdge:SetColorTexture(THEME.BORDER_SUBTLE[1], THEME.BORDER_SUBTLE[2], THEME.BORDER_SUBTLE[3], 0.70)

    local botEdge = bar:CreateTexture(nil, "BORDER")
    botEdge:SetHeight(1)
    botEdge:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
    botEdge:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)
    botEdge:SetColorTexture(0.02, 0.01, 0.01, 0.92)

    local playerAccent = bar:CreateTexture(nil, "OVERLAY")
    playerAccent:SetWidth(2)
    playerAccent:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, -1)
    playerAccent:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 1)
    playerAccent:SetColorTexture(1.00, 0.84, 0.28, 0.95)
    playerAccent:Hide()
    bar.playerAccent = playerAccent

    local leftAnchor = bar
    local leftOffset = 5
    if withIcon then
        local iconSize = math.max(12, height - 6)
        local iconFrame = createFramedIcon(bar, iconSize)
        iconFrame:SetPoint("LEFT", bar, "LEFT", 3, 0)
        bar.iconFrame = iconFrame
        bar.icon = iconFrame.tex
        leftAnchor = iconFrame
        leftOffset = 4
    end

    local rightText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rightText:SetPoint("RIGHT", bar, "RIGHT", -5, 0)
    rightText:SetJustifyH("RIGHT")
    styleFontString(rightText)
    bar.rightText = rightText

    local leftText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if withIcon then
        leftText:SetPoint("LEFT", leftAnchor, "RIGHT", leftOffset, 0)
    else
        leftText:SetPoint("LEFT", bar, "LEFT", leftOffset, 0)
    end
    leftText:SetPoint("RIGHT", rightText, "LEFT", -6, 0)
    leftText:SetJustifyH("LEFT")
    styleFontString(leftText)
    bar.leftText = leftText

    bar:Hide()
    return bar
end

---@param f any
---@param r number
---@param g number
---@param b number
local function setBorderColor(f, r, g, b)
    if f.hasBackdrop and type(f.SetBackdropBorderColor) == "function" then
        f:SetBackdropBorderColor(r, g, b, 1.0)
    end
end

---@param f any
---@param mode "none"|"danger"|"warning"
local function updateDangerPulse(f, mode)
    if not f.glowEdges then
        return
    end
    if state.pulseMode == mode then
        return
    end
    state.pulseMode = mode
    if mode == "none" then
        f:SetScript("OnUpdate", nil)
        for i = 1, #f.glowEdges do
            f.glowEdges[i]:Hide()
        end
        return
    end

    local color = mode == "danger" and THEME.DANGER or THEME.WARNING
    state.pulseElapsed = 0
    for i = 1, #f.glowEdges do
        f.glowEdges[i]:SetColorTexture(color[1], color[2], color[3], 0.45)
        f.glowEdges[i]:Show()
    end
    f:SetScript("OnUpdate", function(_, dt)
        state.pulseElapsed = state.pulseElapsed + (dt or 0)
        local wave = 0.5 + 0.5 * math.sin(state.pulseElapsed * 5.0)
        local alpha = 0.14 + (0.48 * wave)
        for i = 1, #f.glowEdges do
            if type(f.glowEdges[i].SetAlpha) == "function" then
                f.glowEdges[i]:SetAlpha(alpha)
            end
        end
    end)
end

---@param f any
local function syncLockButton(f)
    if not f or not f.lockBtn then
        return
    end
    local locked = ns.Store.GetDB().locked == true
    f.lockBtn.label:SetText(locked and "L" or "U")
    if locked then
        f.lockBtn.label:SetTextColor(THEME.TEXT_MUTED[1], THEME.TEXT_MUTED[2], THEME.TEXT_MUTED[3])
    else
        f.lockBtn.label:SetTextColor(1.0, 0.84, 0.28)
    end
end

---@return any
local function ensureFrame()
    if state.mainFrame then
        return state.mainFrame
    end

    local db = ns.Store.GetDB()
    local template = _G.BackdropTemplateMixin and "BackdropTemplate" or nil
    ---@type any
    local f = CreateFrame("Frame", "TankerMainFrame", _G.UIParent, template)
    f:SetWidth(LAYOUT.WIDTH)
    f:SetHeight(92)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(not db.locked)
    f:RegisterForDrag("LeftButton")
    f:SetScale(db.scale or 1.0)
    f:SetPoint(db.point or "TOP", _G.UIParent, db.relPoint or "CENTER", db.x or 320, db.y or 30)

    f:SetScript("OnDragStart", function(self)
        if not ns.Store.GetDB().locked then
            self:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        anchorToTopLeft(self)
    end)

    -- Carved stone WoW: Forever frame matching Squawker
    if type(f.SetBackdrop) == "function" then
        f:SetBackdrop(WOW_BACKDROP)
        if type(f.SetBackdropColor) == "function" then
            f:SetBackdropColor(THEME.PANEL_BG[1], THEME.PANEL_BG[2], THEME.PANEL_BG[3], THEME.PANEL_BG[4])
        end
        if type(f.SetBackdropBorderColor) == "function" then
            f:SetBackdropBorderColor(THEME.BORDER[1], THEME.BORDER[2], THEME.BORDER[3], THEME.BORDER[4])
        end
        local veil = f:CreateTexture(nil, "BACKGROUND", nil, 1)
        veil:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -3)
        veil:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 3)
        veil:SetColorTexture(THEME.PANEL_VEIL[1], THEME.PANEL_VEIL[2], THEME.PANEL_VEIL[3], THEME.PANEL_VEIL[4])
        f.veil = veil
        f.hasBackdrop = true
    else
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(f)
        bg:SetColorTexture(THEME.PANEL_BG[1], THEME.PANEL_BG[2], THEME.PANEL_BG[3], THEME.PANEL_BG[4])
        f.bg = bg
        f.hasBackdrop = false
    end

    -- Inner edge glow strips for smooth urgency pulse
    local glowTop = f:CreateTexture(nil, "OVERLAY")
    glowTop:SetHeight(2)
    glowTop:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    glowTop:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    glowTop:Hide()
    local glowBot = f:CreateTexture(nil, "OVERLAY")
    glowBot:SetHeight(2)
    glowBot:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 4, 4)
    glowBot:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, 4)
    glowBot:Hide()
    local glowLeft = f:CreateTexture(nil, "OVERLAY")
    glowLeft:SetWidth(2)
    glowLeft:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    glowLeft:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 4, 4)
    glowLeft:Hide()
    local glowRight = f:CreateTexture(nil, "OVERLAY")
    glowRight:SetWidth(2)
    glowRight:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    glowRight:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, 4)
    glowRight:Hide()
    f.glowEdges = { glowTop, glowBot, glowLeft, glowRight }

    -- Marble header bar matching Squawker's CreateHeaderBar
    local header = CreateFrame("Frame", nil, f)
    header:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    header:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    header:SetHeight(LAYOUT.HEADER_HEIGHT)

    local headerMarble = header:CreateTexture(nil, "BACKGROUND")
    headerMarble:SetAllPoints(header)
    if type(headerMarble.SetTexture) == "function" then
        headerMarble:SetTexture(THEME.HEADER_BG_TEXTURE, "REPEAT", "REPEAT")
    end
    if type(headerMarble.SetVertexColor) == "function" then
        headerMarble:SetVertexColor(THEME.HEADER_MARBLE[1], THEME.HEADER_MARBLE[2], THEME.HEADER_MARBLE[3], THEME.HEADER_MARBLE[4])
    end

    local headerTint = header:CreateTexture(nil, "BACKGROUND", nil, 1)
    headerTint:SetAllPoints(header)
    headerTint:SetColorTexture(THEME.HEADER_TINT[1], THEME.HEADER_TINT[2], THEME.HEADER_TINT[3], THEME.HEADER_TINT[4])

    local headerDivider = header:CreateTexture(nil, "ARTWORK")
    headerDivider:SetHeight(1)
    headerDivider:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
    headerDivider:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
    headerDivider:SetColorTexture(THEME.BORDER[1], THEME.BORDER[2], THEME.BORDER[3], THEME.BORDER[4])
    f.header = header
    f.headerDivider = headerDivider

    local headerIconFrame = createFramedIcon(header, 14)
    headerIconFrame:SetPoint("LEFT", header, "LEFT", 5, 0)
    applyIconTexture(headerIconFrame.tex, THEME.ADDON_ICON, false)
    f.headerIcon = headerIconFrame.tex

    -- Compact bronze-framed Lock toggle button in header
    local lockBtn = CreateFrame("Button", nil, header)
    lockBtn:SetWidth(16)
    lockBtn:SetHeight(16)
    lockBtn:SetPoint("RIGHT", header, "RIGHT", -4, 0)
    local lockBg = lockBtn:CreateTexture(nil, "BACKGROUND")
    lockBg:SetAllPoints(lockBtn)
    lockBg:SetColorTexture(THEME.CONTROL_BG[1], THEME.CONTROL_BG[2], THEME.CONTROL_BG[3], THEME.CONTROL_BG[4])
    lockBtn.bg = lockBg
    addBorder(lockBtn, THEME.BORDER_SUBTLE)
    local lockLabel = lockBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lockLabel:SetPoint("CENTER", lockBtn, "CENTER", 0, 0)
    styleFontString(lockLabel)
    lockBtn.label = lockLabel
    lockBtn:SetScript("OnEnter", function(self)
        self.bg:SetColorTexture(THEME.CONTROL_HOVER[1], THEME.CONTROL_HOVER[2], THEME.CONTROL_HOVER[3], THEME.CONTROL_HOVER[4])
        local tooltip = _G.GameTooltip
        if type(tooltip) == "table" and type(tooltip.SetOwner) == "function" then
            local locked = ns.Store.GetDB().locked == true
            tooltip:SetOwner(self, "ANCHOR_TOP")
            tooltip:SetText(locked and "Tanker: Locked" or "Tanker: Unlocked", 1.0, 0.82, 0.0)
            if type(tooltip.AddLine) == "function" then
                tooltip:AddLine(locked and "Click to unlock and drag the HUD." or "Drag the HUD to move. Click to lock.", 0.92, 0.86, 0.72, true)
            end
            if type(tooltip.Show) == "function" then
                tooltip:Show()
            end
        end
    end)
    lockBtn:SetScript("OnLeave", function(self)
        self.bg:SetColorTexture(THEME.CONTROL_BG[1], THEME.CONTROL_BG[2], THEME.CONTROL_BG[3], THEME.CONTROL_BG[4])
        hideTooltip()
    end)
    lockBtn:SetScript("OnClick", function()
        playSound("click")
        UI.SetLocked(not ns.Store.GetDB().locked)
    end)
    f.lockBtn = lockBtn
    syncLockButton(f)

    local titleText = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleText:SetPoint("LEFT", headerIconFrame, "RIGHT", 5, 0)
    if type(titleText.SetWidth) == "function" then
        titleText:SetWidth(108)
    end
    titleText:SetJustifyH("LEFT")
    styleFontString(titleText)
    titleText:SetText("Tanker")
    f.titleText = titleText

    local summaryText = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    summaryText:SetPoint("LEFT", titleText, "RIGHT", 4, 0)
    summaryText:SetPoint("RIGHT", lockBtn, "LEFT", -5, 0)
    summaryText:SetJustifyH("RIGHT")
    styleFontString(summaryText)
    summaryText:SetText("")
    f.summaryText = summaryText

    -- Watchdog banner (crimson-bronze accent + framed spell icon)
    local watchdogFrame = CreateFrame("Frame", nil, f)
    watchdogFrame:SetHeight(LAYOUT.BANNER_HEIGHT)
    local watchdogBg = watchdogFrame:CreateTexture(nil, "BACKGROUND")
    watchdogBg:SetAllPoints(watchdogFrame)
    watchdogBg:SetColorTexture(THEME.WATCHDOG_BG[1], THEME.WATCHDOG_BG[2], THEME.WATCHDOG_BG[3], THEME.WATCHDOG_BG[4])
    addBorder(watchdogFrame, THEME.WATCHDOG_BORDER)
    local watchdogIconFrame = createFramedIcon(watchdogFrame, 13)
    watchdogIconFrame:SetPoint("LEFT", watchdogFrame, "LEFT", 4, 0)
    applyIconTexture(watchdogIconFrame.tex, THEME.DEFAULT_WATCHDOG_ICON, true)
    watchdogFrame.icon = watchdogIconFrame.tex
    local watchdogText = watchdogFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    watchdogText:SetPoint("LEFT", watchdogIconFrame, "RIGHT", 5, 0)
    watchdogText:SetPoint("RIGHT", watchdogFrame, "RIGHT", -5, 0)
    watchdogText:SetJustifyH("LEFT")
    styleFontString(watchdogText)
    watchdogFrame.text = watchdogText
    watchdogFrame:Hide()
    f.watchdogFrame = watchdogFrame

    -- Detailed rows pool (with framed class icons)
    f.rows = {}
    for i = 1, 12 do
        f.rows[i] = createThreatRow(f, LAYOUT.ROW_HEIGHT, true)
    end

    -- Pinned player row + divider (shown when player falls below maxRows)
    local pinnedDivider = f:CreateTexture(nil, "ARTWORK")
    pinnedDivider:SetHeight(1)
    pinnedDivider:SetColorTexture(THEME.BORDER[1], THEME.BORDER[2], THEME.BORDER[3], 0.55)
    pinnedDivider:Hide()
    f.pinnedDivider = pinnedDivider
    f.pinnedRow = createThreatRow(f, LAYOUT.ROW_HEIGHT, true)

    -- Coarse / Safe Mode bar
    f.coarseBar = createThreatRow(f, LAYOUT.COARSE_BAR_HEIGHT, false)

    -- Empty target text
    local emptyText = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    emptyText:SetJustifyH("CENTER")
    styleFontString(emptyText)
    emptyText:SetText("No hostile target")
    emptyText:Hide()
    f.emptyText = emptyText

    -- Pack Aggro strip (recessed stone inset + segmented bar + actionable label + hover tooltip)
    local packFrame = CreateFrame("Frame", nil, f)
    packFrame:SetHeight(LAYOUT.PACK_HEIGHT)
    packFrame:EnableMouse(true)
    local packBg = packFrame:CreateTexture(nil, "BACKGROUND")
    packBg:SetAllPoints(packFrame)
    packBg:SetColorTexture(THEME.ROW_BG[1], THEME.ROW_BG[2], THEME.ROW_BG[3], 0.88)
    addBorder(packFrame, THEME.BORDER_SUBTLE)

    local packIconFrame = createFramedIcon(packFrame, 14)
    packIconFrame:SetPoint("LEFT", packFrame, "LEFT", 4, 0)
    applyIconTexture(packIconFrame.tex, THEME.PACK_ICON, true)
    packFrame.icon = packIconFrame.tex

    local packText = packFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    packText:SetPoint("TOPLEFT", packIconFrame, "TOPRIGHT", 5, 1)
    packText:SetPoint("TOPRIGHT", packFrame, "TOPRIGHT", -5, -3)
    packText:SetJustifyH("LEFT")
    styleFontString(packText)
    packFrame.text = packText

    local segTrack = CreateFrame("Frame", nil, packFrame)
    segTrack:SetHeight(LAYOUT.PACK_BAR_HEIGHT)
    segTrack:SetPoint("BOTTOMLEFT", packIconFrame, "BOTTOMRIGHT", 5, 0)
    segTrack:SetPoint("BOTTOMRIGHT", packFrame, "BOTTOMRIGHT", -5, 4)
    local segBg = segTrack:CreateTexture(nil, "BACKGROUND")
    segBg:SetAllPoints(segTrack)
    segBg:SetColorTexture(0.03, 0.02, 0.02, 0.90)

    local segSecure = segTrack:CreateTexture(nil, "ARTWORK")
    segSecure:SetColorTexture(THEME.SUCCESS[1], THEME.SUCCESS[2], THEME.SUCCESS[3], 0.92)
    local segSlipping = segTrack:CreateTexture(nil, "ARTWORK")
    segSlipping:SetColorTexture(THEME.WARNING[1], THEME.WARNING[2], THEME.WARNING[3], 0.95)
    local segLoose = segTrack:CreateTexture(nil, "ARTWORK")
    segLoose:SetColorTexture(THEME.DANGER[1], THEME.DANGER[2], THEME.DANGER[3], 0.98)
    local segSecret = segTrack:CreateTexture(nil, "ARTWORK")
    segSecret:SetColorTexture(THEME.SECRET_BAR[1], THEME.SECRET_BAR[2], THEME.SECRET_BAR[3], 0.85)
    packFrame.segTrack = segTrack
    packFrame.segments = {
        secure = segSecure,
        slipping = segSlipping,
        loose = segLoose,
        secret = segSecret,
    }
    packFrame:SetScript("OnEnter", showPackTooltip)
    packFrame:SetScript("OnLeave", hideTooltip)
    packFrame:Hide()
    f.packFrame = packFrame

    -- Healer Watch strip (with framed class/drink/heal icon + hover tooltip)
    local healerBar = createThreatRow(f, LAYOUT.HEALER_BAR_HEIGHT, true)
    applyIconTexture(healerBar.icon, THEME.HEALER_ICON, true)
    healerBar:EnableMouse(true)
    healerBar:SetScript("OnEnter", showHealerTooltip)
    healerBar:SetScript("OnLeave", hideTooltip)
    f.healerBar = healerBar

    state.mainFrame = f
    return f
end

---@param healers TankerHealerEntry[]
---@return boolean
local function hasUrgentHealer(healers)
    for i = 1, #healers do
        local h = healers[i]
        if h.hasAggro or h.isDead or h.isDrinking or (type(h.manaPct) == "number" and h.manaPct < 50) then
            return true
        end
    end
    return false
end

---@param row any
---@param entry TankerThreatEntry
---@param rank integer
local function populateThreatRow(row, entry, rank)
    local r, g, b = ns.Util.GetClassColor(entry.classFile)
    row:SetStatusBarColor(r, g, b, entry.isPlayer and 0.95 or 0.72)
    row:SetMinMaxValues(0, 100)
    row:SetValue(math.min(100, math.max(0, entry.scaledPct)))

    if row.playerAccent then
        if entry.isPlayer then
            row.playerAccent:Show()
        else
            row.playerAccent:Hide()
        end
    end

    if row.icon then
        if not ns.Util.SetClassIcon(row.icon, entry.classFile) then
            applyIconTexture(row.icon, THEME.ADDON_ICON, false)
        end
    end

    local prefix = entry.isTanking and ns.Util.FormatRoleIcon("TANK", 12) or (tostring(rank) .. ".")
    local nameText = entry.isPlayer
        and ("|cffffffff" .. entry.name .. "|r")
        or ("|cffeae0c8" .. entry.name .. "|r")
    row.leftText:SetText(prefix .. " " .. nameText)
    row.rightText:SetText(string.format("%s (%s)", ns.Util.FormatNumber(entry.rawThreat), ns.Util.FormatPercent(entry.scaledPct)))
end

---@param packFrame any
---@param pack TankerPackSummary
local function updatePackSegments(packFrame, pack)
    local segs = packFrame.segments
    if not segs or pack.engaged <= 0 then
        return
    end
    local trackWidth = LAYOUT.WIDTH - (LAYOUT.PAD * 2) - 29
    local order = {
        { tex = segs.secure, count = pack.secure },
        { tex = segs.slipping, count = pack.slipping },
        { tex = segs.loose, count = pack.loose },
        { tex = segs.secret, count = pack.secretCount },
    }
    local xOffset = 0
    for i = 1, #order do
        local item = order[i]
        local tex = item.tex
        if item.count > 0 then
            local w = math.max(3, math.floor((item.count / pack.engaged) * trackWidth + 0.5))
            if xOffset + w > trackWidth then
                w = math.max(1, trackWidth - xOffset)
            end
            tex:ClearAllPoints()
            tex:SetPoint("TOPLEFT", packFrame.segTrack, "TOPLEFT", xOffset, 0)
            tex:SetPoint("BOTTOMLEFT", packFrame.segTrack, "BOTTOMLEFT", xOffset, 0)
            tex:SetWidth(w)
            tex:Show()
            xOffset = xOffset + w
        else
            tex:Hide()
        end
    end
end

function UI.Init()
    ensureFrame()
    UI.Refresh()
end

function UI.Refresh()
    local f = ensureFrame()
    local db = ns.Store.GetDB()
    f:SetScale(db.scale or 1.0)
    f:EnableMouse(not db.locked)
    syncLockButton(f)

    local role = ns.Threat.GetEffectiveRole()
    local snapshot, pack, watchdog, healers

    if state.testMode ~= "off" then
        snapshot, pack, watchdog, healers = buildTestData()
    else
        snapshot = ns.Threat.GetTargetThreatSnapshot()
        pack = db.showPackStrip and ns.Threat.ScanPackAggro() or { engaged = 0, secure = 0, slipping = 0, loose = 0, secretCount = 0, mobs = {} }
        watchdog = (db.showWatchdog and role == "tank") and ns.Watchdog.Check() or { applicable = false, active = false, missing = false, secret = false }
        healers = db.showHealerWatch and ns.HealerWatch.GetWatchedHealers() or {}

        -- Evaluate threat, healer aggro, and loose-mob transition alerts on live data
        local alertKind = nil
        if snapshot.hasTarget and type(snapshot.status) == "number" then
            alertKind = ns.Threat.EvaluateAlert(state.lastTargetStatus, snapshot.status, role)
            state.lastTargetStatus = snapshot.status
        else
            state.lastTargetStatus = nil
        end

        local healerAggroNow = (#healers > 0 and healers[1].hasAggro == true)
        if healerAggroNow and not state.lastHealerAggro then
            alertKind = "danger"
        end
        state.lastHealerAggro = healerAggroNow

        local looseNow = (role == "tank") and (pack.loose or 0) or 0
        if looseNow > 0 and state.lastPackLoose == 0 and not alertKind then
            alertKind = "warning"
        end
        state.lastPackLoose = looseNow

        if alertKind then
            playAlertSound(alertKind)
        end
    end

    state.lastHealers = healers
    state.lastPack = pack

    -- Decide visibility
    if state.testMode == "off" and state.manualVisibility == "hide" then
        updateDangerPulse(f, "none")
        f:Hide()
        local tooltip = _G.GameTooltip
        if type(tooltip) == "table" and type(tooltip.IsShown) == "function" and tooltip:IsShown() and type(tooltip.GetOwner) == "function" then
            local owner = tooltip:GetOwner()
            if owner == f.healerBar or owner == f.packFrame or owner == f.lockBtn then
                hideTooltip()
            end
        end
        return
    end

    local inCombat = isInCombat()
    local inGroup = isInAnyGroup()
    local showWatchdogBanner = db.showWatchdog and role == "tank" and watchdog.missing and (state.testMode ~= "off" or inCombat or inGroup or snapshot.hasTarget)
    local showHealerStrip = db.showHealerWatch and #healers > 0
    local showPackStrip = db.showPackStrip and (pack.engaged > 0)

    local shouldShow = (state.testMode ~= "off")
        or (state.manualVisibility == "show")
        or (not db.hideOutOfCombat)
        or inCombat
        or showWatchdogBanner
        or (inGroup and showHealerStrip and hasUrgentHealer(healers))

    if not shouldShow then
        updateDangerPulse(f, "none")
        f:Hide()
        local tooltip = _G.GameTooltip
        if type(tooltip) == "table" and type(tooltip.IsShown) == "function" and tooltip:IsShown() and type(tooltip.GetOwner) == "function" then
            local owner = tooltip:GetOwner()
            if owner == f.healerBar or owner == f.packFrame or owner == f.lockBtn then
                hideTooltip()
            end
        end
        return
    end

    f:Show()
    normalizeTopAnchorIfNeeded(f)

    -- Header title with native WoW role icon
    local roleIcon = ns.Util.FormatRoleIcon(role == "tank" and "TANK" or "DAMAGER", 13)
    local modeTag = ""
    if state.testMode ~= "off" then
        modeTag = " |cffcbb994[Preview]|r"
    elseif snapshot.mode == "coarse" then
        modeTag = " |cff7fd47f[Safe]|r"
    end
    f.titleText:SetText("Tanker " .. roleIcon .. modeTag)

    -- Header right summary
    if snapshot.mode == "detailed" then
        if type(snapshot.leadRaw) == "number" and snapshot.secondPct then
            local leadColor = snapshot.secondPct >= 90 and "|cffff5544" or (snapshot.secondPct >= 80 and "|cffffb833" or "|cff73e68c")
            f.summaryText:SetText(string.format("%s+%s|r (#2 %s)", leadColor, ns.Util.FormatNumber(snapshot.leadRaw), ns.Util.FormatPercent(snapshot.secondPct)))
        elseif type(snapshot.gapToTankRaw) == "number" then
            f.summaryText:SetText(string.format("|cffff9944-%s|r to tank", ns.Util.FormatNumber(snapshot.gapToTankRaw)))
        elseif snapshot.playerEntry and snapshot.playerEntry.isTanking then
            f.summaryText:SetText("|cff73e68cSolo Lead|r")
        else
            f.summaryText:SetText(snapshot.targetName or "")
        end
    elseif snapshot.mode == "coarse" then
        f.summaryText:SetText(snapshot.targetName or "Target")
    else
        f.summaryText:SetText(inCombat and "|cffe6d2a2In Combat|r" or "|cffada085Standby|r")
    end

    -- Border color & urgency pulse (evaluate independent urgency sources by priority)
    local borderR, borderG, borderB = THEME.BORDER[1], THEME.BORDER[2], THEME.BORDER[3]
    ---@type "none"|"danger"|"warning"
    local pulseMode = "none"

    local healerHasAggro = showHealerStrip and healers[1].hasAggro == true
    local targetStatus = (snapshot.hasTarget and type(snapshot.status) == "number") and snapshot.status or nil
    local targetDanger = (role == "tank" and targetStatus ~= nil and targetStatus <= 1)
        or (role == "dps" and targetStatus ~= nil and targetStatus >= 2)
    local tankPackLoose = (role == "tank" and showPackStrip and (pack.loose or 0) > 0)
    local tankTargetSlipping = (role == "tank" and targetStatus == 2)
    local dpsHighThreat = (role == "dps" and targetStatus == 1)

    if healerHasAggro or targetDanger or tankPackLoose then
        borderR, borderG, borderB = THEME.DANGER[1], THEME.DANGER[2], THEME.DANGER[3]
        pulseMode = "danger"
    elseif tankTargetSlipping then
        borderR, borderG, borderB = THEME.WARNING[1], THEME.WARNING[2], THEME.WARNING[3]
        pulseMode = "warning"
    elseif showWatchdogBanner then
        borderR, borderG, borderB = THEME.WARNING[1], THEME.WARNING[2], THEME.WARNING[3]
        if inCombat or state.testMode ~= "off" then
            pulseMode = "warning"
        end
    elseif dpsHighThreat then
        borderR, borderG, borderB = 0.98, 0.78, 0.16
    end
    setBorderColor(f, borderR, borderG, borderB)
    updateDangerPulse(f, pulseMode)

    -- Layout vertical stack (grows cleanly downward from TOP)
    local yOffset = LAYOUT.HEADER_HEIGHT + 9

    -- 1. Watchdog banner
    if showWatchdogBanner then
        f.watchdogFrame:ClearAllPoints()
        f.watchdogFrame:SetPoint("TOPLEFT", f, "TOPLEFT", LAYOUT.PAD, -yOffset)
        f.watchdogFrame:SetPoint("TOPRIGHT", f, "TOPRIGHT", -LAYOUT.PAD, -yOffset)
        applyIconTexture(f.watchdogFrame.icon, watchdog.icon or THEME.DEFAULT_WATCHDOG_ICON, true)
        f.watchdogFrame.text:SetText("|cffffd166" .. (watchdog.label or "Tank Buff Missing") .. "|r")
        f.watchdogFrame:Show()
        yOffset = yOffset + LAYOUT.BANNER_HEIGHT + 4
    else
        f.watchdogFrame:Hide()
    end

    -- 2. Threat section
    for i = 1, #f.rows do
        f.rows[i]:Hide()
    end
    f.pinnedDivider:Hide()
    f.pinnedRow:Hide()
    f.coarseBar:Hide()
    f.emptyText:Hide()

    if snapshot.mode == "detailed" and #snapshot.entries > 0 then
        local maxRows = math.min(db.maxRows or 5, #f.rows)
        local count = math.min(#snapshot.entries, maxRows)
        for i = 1, count do
            local entry = snapshot.entries[i]
            local row = f.rows[i]
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", f, "TOPLEFT", LAYOUT.PAD, -yOffset)
            row:SetPoint("TOPRIGHT", f, "TOPRIGHT", -LAYOUT.PAD, -yOffset)
            populateThreatRow(row, entry, i)
            row:Show()
            yOffset = yOffset + LAYOUT.ROW_HEIGHT + LAYOUT.ROW_GAP
        end

        -- Pin player's own row at the bottom if they fall below maxRows
        if snapshot.playerEntry and type(snapshot.playerRank) == "number" and snapshot.playerRank > count then
            f.pinnedDivider:ClearAllPoints()
            f.pinnedDivider:SetPoint("TOPLEFT", f, "TOPLEFT", LAYOUT.PAD + 2, -(yOffset + 1))
            f.pinnedDivider:SetPoint("TOPRIGHT", f, "TOPRIGHT", -(LAYOUT.PAD + 2), -(yOffset + 1))
            f.pinnedDivider:Show()
            yOffset = yOffset + 4

            f.pinnedRow:ClearAllPoints()
            f.pinnedRow:SetPoint("TOPLEFT", f, "TOPLEFT", LAYOUT.PAD, -yOffset)
            f.pinnedRow:SetPoint("TOPRIGHT", f, "TOPRIGHT", -LAYOUT.PAD, -yOffset)
            populateThreatRow(f.pinnedRow, snapshot.playerEntry, snapshot.playerRank)
            f.pinnedRow:Show()
            yOffset = yOffset + LAYOUT.ROW_HEIGHT + LAYOUT.ROW_GAP
        end

        yOffset = yOffset + 2
    elseif snapshot.mode == "coarse" then
        local bar = f.coarseBar
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", f, "TOPLEFT", LAYOUT.PAD, -yOffset)
        bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -LAYOUT.PAD, -yOffset)

        local r, g, b = getRoleAwareStatusColor(snapshot.status, role)
        bar:SetStatusBarColor(r, g, b, 0.92)
        bar:SetMinMaxValues(0, 3)
        bar:SetValue(type(snapshot.status) == "number" and math.max(0.35, snapshot.status) or 0)
        bar.leftText:SetText(snapshot.statusLabel or "Unknown")

        local rightLabel
        if snapshot.targetOfTarget then
            rightLabel = "|cffe6cc80Aggro:|r " .. ns.Util.ClassColorText(snapshot.targetOfTarget, snapshot.targetOfTargetClass)
        elseif snapshot.stateSecret then
            rightLabel = "|cffb3a282Restricted|r"
        else
            rightLabel = "|cffe6cc80Aggro:|r --"
        end
        bar.rightText:SetText(rightLabel)
        bar:Show()
        yOffset = yOffset + LAYOUT.COARSE_BAR_HEIGHT + 5
    else
        f.emptyText:ClearAllPoints()
        f.emptyText:SetPoint("TOPLEFT", f, "TOPLEFT", LAYOUT.PAD, -yOffset)
        f.emptyText:SetPoint("TOPRIGHT", f, "TOPRIGHT", -LAYOUT.PAD, -yOffset)
        if snapshot.hasTarget then
            f.emptyText:SetText("|cffada085No threat on target|r")
        else
            f.emptyText:SetText("|cffada085No hostile target|r")
        end
        f.emptyText:Show()
        yOffset = yOffset + 16 + 4
    end

    -- 3. Pack Aggro strip (segmented bar + actionable loose callout)
    if showPackStrip then
        f.packFrame:ClearAllPoints()
        f.packFrame:SetPoint("TOPLEFT", f, "TOPLEFT", LAYOUT.PAD, -yOffset)
        f.packFrame:SetPoint("TOPRIGHT", f, "TOPRIGHT", -LAYOUT.PAD, -yOffset)

        local loose = pack.firstLoose
        if loose then
            local extra = pack.loose > 1 and string.format(" |cffff7a7a(+%d)|r", pack.loose - 1) or ""
            if loose.targetName then
                f.packFrame.text:SetText(string.format("|cffff4d4dLoose:|r %s |cff8c7853->|r %s%s",
                    loose.name, ns.Util.ClassColorText(loose.targetName, loose.targetClass), extra))
            else
                f.packFrame.text:SetText(string.format("|cffff4d4dLoose:|r %s%s", loose.name, extra))
            end
        else
            local parts = {}
            if pack.secure > 0 then
                parts[#parts + 1] = string.format("|cff73e68c%d Secure|r", pack.secure)
            end
            if pack.slipping > 0 then
                parts[#parts + 1] = string.format("|cffffb033%d Slipping|r", pack.slipping)
            end
            if pack.secretCount > 0 then
                parts[#parts + 1] = string.format("|cffb3a282%d Hidden|r", pack.secretCount)
            end
            f.packFrame.text:SetText("|cffe6cc80Pack:|r " .. table.concat(parts, " |cff7a6a50/|r "))
        end
        updatePackSegments(f.packFrame, pack)
        f.packFrame:Show()
        yOffset = yOffset + LAYOUT.PACK_HEIGHT + 4
    else
        f.packFrame:Hide()
    end

    -- 4. Healer Watch strip
    if showHealerStrip then
        local h = healers[1]
        local hBar = f.healerBar
        hBar:ClearAllPoints()
        hBar:SetPoint("TOPLEFT", f, "TOPLEFT", LAYOUT.PAD, -yOffset)
        hBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -LAYOUT.PAD, -yOffset)

        if h.isDrinking then
            applyIconTexture(hBar.icon, THEME.DRINK_ICON, true)
        elseif h.hasAggro or not ns.Util.SetClassIcon(hBar.icon, h.classFile) then
            applyIconTexture(hBar.icon, THEME.HEALER_ICON, true)
        end

        hBar:SetMinMaxValues(0, 100)
        if h.hasAggro then
            hBar:SetStatusBarColor(0.88, 0.16, 0.16, 0.95)
            hBar:SetValue(100)
        elseif h.isDead or h.isOffline then
            hBar:SetStatusBarColor(0.45, 0.42, 0.38, 0.85)
            hBar:SetValue(0)
        elseif type(h.manaPct) == "number" then
            if h.manaPct < 25 then
                hBar:SetStatusBarColor(0.90, 0.42, 0.10, 0.92)
            elseif h.isDrinking then
                hBar:SetStatusBarColor(0.18, 0.62, 0.92, 0.92)
            else
                hBar:SetStatusBarColor(0.12, 0.44, 0.88, 0.92)
            end
            hBar:SetValue(h.manaPct)
        else
            hBar:SetStatusBarColor(0.22, 0.44, 0.72, 0.82)
            hBar:SetValue(100)
        end

        local extra = #healers > 1 and string.format(" |cffcbb994(+%d)|r", #healers - 1) or ""
        hBar.leftText:SetText(h.name .. extra)

        local rightStatus
        if h.hasAggro then
            rightStatus = "|cffffffffAGGRO!|r"
        elseif h.isDead then
            rightStatus = "DEAD"
        elseif h.isOffline then
            rightStatus = "OFFLINE"
        elseif h.manaSecret then
            rightStatus = "Secret"
        elseif type(h.manaPct) == "number" then
            if h.isDrinking then
                rightStatus = string.format("Drink %d%%", h.manaPct)
            elseif h.manaPct < 25 then
                rightStatus = string.format("%d%% LOW", h.manaPct)
            else
                rightStatus = string.format("%d%%", h.manaPct)
            end
        else
            rightStatus = "--%"
        end
        hBar.rightText:SetText(rightStatus)
        hBar:Show()
        yOffset = yOffset + LAYOUT.HEALER_BAR_HEIGHT + 4
    else
        f.healerBar:Hide()
    end

    f:SetHeight(yOffset + 5)

    -- Refresh or hide an already-visible tooltip owned by Tanker strips
    local tooltip = _G.GameTooltip
    if type(tooltip) == "table" and type(tooltip.IsShown) == "function" and tooltip:IsShown() and type(tooltip.GetOwner) == "function" then
        local owner = tooltip:GetOwner()
        if owner == f.healerBar then
            if showHealerStrip then
                showHealerTooltip(f.healerBar)
            else
                hideTooltip()
            end
        elseif owner == f.packFrame then
            if showPackStrip then
                showPackTooltip(f.packFrame)
            else
                hideTooltip()
            end
        end
    end
end

function UI.OnTargetChanged()
    state.lastTargetStatus = nil
    UI.Refresh()
end

function UI.ToggleVisible()
    if UI.IsVisible() then
        state.manualVisibility = "hide"
    else
        state.manualVisibility = "show"
    end
    UI.Refresh()
end

---@param visible boolean
function UI.SetVisible(visible)
    state.manualVisibility = visible and "show" or "hide"
    UI.Refresh()
end

---@return boolean
function UI.IsVisible()
    if not state.mainFrame then
        return false
    end
    return state.mainFrame:IsShown() == true
end

---@param locked boolean
function UI.SetLocked(locked)
    ns.Store.GetDB().locked = locked == true
    if state.mainFrame then
        state.mainFrame:EnableMouse(not locked)
        syncLockButton(state.mainFrame)
    end
end

---@param mode TankerTestMode
function UI.SetTestMode(mode)
    if mode ~= "off" and mode ~= "detailed" and mode ~= "coarse" then
        mode = "off"
    end
    state.testMode = mode
    if mode ~= "off" and state.manualVisibility == "hide" then
        state.manualVisibility = "auto"
    end
    UI.Refresh()
end

---@return TankerTestMode
function UI.GetTestMode()
    return state.testMode
end

---@return TankerTestMode
function UI.CycleTestMode()
    if state.testMode == "off" then
        UI.SetTestMode("detailed")
    elseif state.testMode == "detailed" then
        UI.SetTestMode("coarse")
    else
        UI.SetTestMode("off")
    end
    return state.testMode
end

function UI.ResetPosition()
    local db = ns.Store.GetDB()
    db.point = "TOP"
    db.relPoint = "CENTER"
    db.x = 320
    db.y = 30
    state.manualVisibility = "auto"
    if state.mainFrame then
        state.mainFrame:ClearAllPoints()
        state.mainFrame:SetPoint(db.point, _G.UIParent, db.relPoint, db.x, db.y)
    end
end

---@return any
function UI.GetFrame()
    return state.mainFrame
end

function UI.ResetForTest()
    state.mainFrame = nil
    state.manualVisibility = "auto"
    state.testMode = "off"
    state.lastTargetStatus = nil
    state.lastHealerAggro = false
    state.lastPackLoose = 0
    state.lastAlertAt = 0
    state.lastHealers = {}
    state.lastPack = nil
    state.pulseMode = "none"
    state.pulseElapsed = 0
end
