---@type string, CommanderNS
local _, ns = ...

---@class CommanderUI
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
    GROUP_BAR_HEIGHT = 20,
    DISPEL_BAR_HEIGHT = 20,
    ALERT_THROTTLE_SECONDS = 3.0,
}

local Safe = POBCore.Safe
local SharedTheme = _G["POBUI"].Theme
local SharedWidgets = _G["POBUI"].Widgets

local THEME = setmetatable({
    ADDON_ICON = "Interface\\AddOns\\Commander\\icon.tga",
    PACK_ICON = "Interface\\Icons\\Ability_Defend",
    HEALER_ICON = "Interface\\Icons\\Spell_Holy_FlashHeal",
    TANK_ICON = "Interface\\Icons\\Ability_Warrior_DefensiveStance",
    DRINK_ICON = "Interface\\Icons\\INV_Drink_07",
    DISPEL_ICON = "Interface\\Icons\\Spell_Nature_RemoveCurse",
    AGGRO_ICON = "Interface\\Icons\\Ability_Physical_Taunt",
    DEFAULT_WATCHDOG_ICON = "Interface\\Icons\\Spell_Holy_SealOfFury",

    HEADER_TINT = { 0.15, 0.12, 0.09, 0.88 },
    ROW_BG = { 0.07, 0.06, 0.04, 0.82 },
    CONTROL_BG = { 0.10, 0.08, 0.06, 0.72 },
    WATCHDOG_BG = { 0.34, 0.13, 0.09, 0.95 },
    WATCHDOG_BORDER = { 0.90, 0.56, 0.18, 0.92 },
    AGGRO_BG = { 0.45, 0.08, 0.08, 0.96 },
    AGGRO_BORDER = { 0.98, 0.28, 0.24, 0.96 },
    DANGER = { 0.95, 0.24, 0.20 },
    WARNING = { 0.96, 0.62, 0.16 },
    SECRET_BAR = { 0.50, 0.44, 0.35 },
}, {
    __index = function(_, k)
        if k == "BAR_TEXTURE" then
            return SharedTheme.STATUSBAR_TEXTURE
        elseif k == "CONTROL_HOVER" then
            return SharedTheme.TAB_HOVER
        end
        return SharedTheme[k]
    end,
})

local DISPEL_COLORS = {
    Magic = { 0.20, 0.60, 0.95 },
    Curse = { 0.65, 0.25, 0.90 },
    Poison = { 0.15, 0.72, 0.24 },
    Disease = { 0.70, 0.50, 0.20 },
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
    ---@type CommanderTestMode
    testMode = "off",
    lastTargetStatus = nil,
    lastHealerAggro = false,
    lastSelfHealerAggro = false,
    lastPackLoose = 0,
    lastAlertAt = 0,
    ---@type CommanderEffectiveRole
    lastRole = "tank",
    ---@type CommanderHealerEntry[]
    lastHealers = {},
    ---@type CommanderTankEntry[]
    lastTanks = {},
    ---@type CommanderDispelEntry[]
    lastDispels = {},
    ---@type CommanderPackSummary?
    lastPack = nil,
    pulseMode = "none",
    pulseElapsed = 0,
}

---@return number
local function now()
    return Safe.TryNumber(_G.GetTime) or 0
end

---@return boolean
local function isInCombat()
    if Safe.TryBool(_G.InCombatLockdown) == true then
        return true
    end
    return Safe.TryBool(_G.UnitAffectingCombat, "player") == true
end

---@return boolean
local function isInAnyGroup()
    return Safe.TryBool(_G.IsInRaid) == true or Safe.TryBool(_G.IsInGroup) == true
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
---@param path string|integer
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

local function addBorder(parent, color)
    return SharedWidgets.AddBorder(parent, color)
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
        Safe.TryCall(_G.PlaySound, soundID, "Master")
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
---@param role CommanderEffectiveRole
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

---@return CommanderThreatSnapshot, CommanderPackSummary, CommanderWatchdogState, CommanderHealerEntry[], CommanderTankEntry[], CommanderDispelEntry[]
local function buildTestData()
    local role = ns.Threat.GetEffectiveRole()
    local watchdog
    if role == "healer" then
        watchdog = {
            applicable = true,
            active = false,
            missing = true,
            label = "Mark of the Wild Missing (Preview)",
            icon = "Interface\\Icons\\Spell_Nature_Regeneration",
            secret = false,
        }
    else
        watchdog = {
            applicable = true,
            active = false,
            missing = true,
            label = "Righteous Fury Missing (Preview)",
            icon = THEME.DEFAULT_WATCHDOG_ICON,
            secret = false,
        }
    end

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
    local tanks = {
        {
            unit = "party1",
            name = "Uther",
            classFile = "PALADIN",
            healthPct = 62,
            healthSecret = false,
            isDead = false,
            isOffline = false,
            inCombat = true,
            hasAggro = true,
            threatStatus = 3,
        },
    }
    local dispels = {
        {
            unit = "party1",
            name = "Uther",
            classFile = "PALADIN",
            debuffName = "Curse of Weakness",
            dispelType = "Curse",
            icon = THEME.DISPEL_ICON,
            isPlayer = false,
        },
        {
            unit = "party2",
            name = "Pyroblast",
            classFile = "MAGE",
            debuffName = "Venom Sting",
            dispelType = "Poison",
            icon = THEME.DISPEL_ICON,
            isPlayer = false,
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
            playerGlobalStatus = role == "tank" and 2 or 1,
            stateSecret = false,
        }
        return snapshot, pack, watchdog, healers, tanks, dispels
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
        status = role == "healer" and 0 or 3,
        statusLabel = role == "healer" and "Safe" or "Tanking",
        targetOfTarget = "You",
        targetOfTargetClass = "PALADIN",
        playerGlobalStatus = role == "healer" and 0 or 3,
        stateSecret = false,
    }
    return snapshot, pack, watchdog, healers, tanks, dispels
end

---@param owner any
local function showGroupTooltip(owner)
    local tooltip = _G.GameTooltip
    if type(tooltip) ~= "table" or type(tooltip.SetOwner) ~= "function" then
        return
    end
    if state.lastRole == "healer" then
        local tanks = state.lastTanks
        if not tanks or #tanks == 0 then
            return
        end
        tooltip:SetOwner(owner, "ANCHOR_TOP")
        tooltip:SetText("Tank Watch", 1.0, 0.82, 0.0)
        for i = 1, #tanks do
            local t = tanks[i]
            local nameText = ns.Util.ClassColorText(t.name, t.classFile)
            local statusText
            if t.isDead then
                statusText = "|cff999999DEAD|r"
            elseif t.isOffline then
                statusText = "|cff999999OFFLINE|r"
            elseif t.healthSecret then
                statusText = "|cffb3a282Restricted|r"
            elseif type(t.healthPct) == "number" then
                local aggroTag = (t.inCombat and t.threatStatus ~= nil and not t.hasAggro) and " |cffff9f40(No Aggro)|r" or ""
                if t.healthPct < 35 then
                    statusText = string.format("|cffff4d4d%d%% LOW|r%s", t.healthPct, aggroTag)
                elseif t.healthPct < 65 then
                    statusText = string.format("|cffffb033%d%%|r%s", t.healthPct, aggroTag)
                else
                    statusText = string.format("|cff66dd77%d%%|r%s", t.healthPct, aggroTag)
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
local function showDispelTooltip(owner)
    local tooltip = _G.GameTooltip
    if type(tooltip) ~= "table" or type(tooltip.SetOwner) ~= "function" then
        return
    end
    local dispels = state.lastDispels
    if not dispels or #dispels == 0 then
        return
    end
    tooltip:SetOwner(owner, "ANCHOR_TOP")
    tooltip:SetText("Dispel Watch", 1.0, 0.82, 0.0)
    for i = 1, #dispels do
        local d = dispels[i]
        local nameText = ns.Util.ClassColorText(d.name, d.classFile)
        local c = DISPEL_COLORS[d.dispelType] or { 0.85, 0.80, 0.70 }
        local debuffText = ns.Util.ColorText(d.dispelType .. ": " .. d.debuffName, c[1], c[2], c[3])
        if type(tooltip.AddDoubleLine) == "function" then
            tooltip:AddDoubleLine(nameText, debuffText, 1, 1, 1, 1, 1, 1)
        elseif type(tooltip.AddLine) == "function" then
            tooltip:AddLine(nameText .. "  " .. debuffText, 1, 1, 1)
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

---@return any
local function getVisibleTooltipOwner()
    local tooltip = _G.GameTooltip
    if type(tooltip) == "table"
        and type(tooltip.IsShown) == "function"
        and tooltip:IsShown()
        and type(tooltip.GetOwner) == "function"
    then
        return tooltip:GetOwner()
    end
    return nil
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

---@param parent any
---@param bgColor number[]
---@param borderColor number[]
---@param defaultIcon string
---@return any
local function createBannerFrame(parent, bgColor, borderColor, defaultIcon)
    local banner = CreateFrame("Frame", nil, parent)
    banner:SetHeight(LAYOUT.BANNER_HEIGHT)
    local bg = banner:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(banner)
    bg:SetColorTexture(bgColor[1], bgColor[2], bgColor[3], bgColor[4])
    addBorder(banner, borderColor)
    local iconFrame = createFramedIcon(banner, 13)
    iconFrame:SetPoint("LEFT", banner, "LEFT", 4, 0)
    applyIconTexture(iconFrame.tex, defaultIcon, true)
    banner.icon = iconFrame.tex
    local text = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    text:SetPoint("LEFT", iconFrame, "RIGHT", 5, 0)
    text:SetPoint("RIGHT", banner, "RIGHT", -5, 0)
    text:SetJustifyH("LEFT")
    styleFontString(text)
    banner.text = text
    banner:Hide()
    return banner
end

---@return any
local function ensureFrame()
    if state.mainFrame then
        return state.mainFrame
    end

    local db = ns.Store.GetDB()
    local template = _G.BackdropTemplateMixin and "BackdropTemplate" or nil
    ---@type any
    local f = CreateFrame("Frame", "CommanderMainFrame", _G.UIParent, template)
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

    -- Marble header bar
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
            tooltip:SetText(locked and "Commander: Locked" or "Commander: Unlocked", 1.0, 0.82, 0.0)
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

    -- Compact bronze-framed Settings button next to lock button
    local settingsBtn = CreateFrame("Button", nil, header)
    settingsBtn:SetWidth(16)
    settingsBtn:SetHeight(16)
    settingsBtn:SetPoint("RIGHT", lockBtn, "LEFT", -3, 0)
    local settingsBg = settingsBtn:CreateTexture(nil, "BACKGROUND")
    settingsBg:SetAllPoints(settingsBtn)
    settingsBg:SetColorTexture(THEME.CONTROL_BG[1], THEME.CONTROL_BG[2], THEME.CONTROL_BG[3], THEME.CONTROL_BG[4])
    settingsBtn.bg = settingsBg
    addBorder(settingsBtn, THEME.BORDER_SUBTLE)
    local settingsIcon = settingsBtn:CreateTexture(nil, "ARTWORK")
    settingsIcon:SetWidth(12)
    settingsIcon:SetHeight(12)
    settingsIcon:SetPoint("CENTER", settingsBtn, "CENTER", 0, 0)
    applyIconTexture(settingsIcon, "Interface\\Buttons\\UI-OptionsButton", false)
    settingsBtn.icon = settingsIcon
    settingsBtn:SetScript("OnEnter", function(self)
        self.bg:SetColorTexture(THEME.CONTROL_HOVER[1], THEME.CONTROL_HOVER[2], THEME.CONTROL_HOVER[3], THEME.CONTROL_HOVER[4])
        local tooltip = _G.GameTooltip
        if type(tooltip) == "table" and type(tooltip.SetOwner) == "function" then
            tooltip:SetOwner(self, "ANCHOR_TOP")
            tooltip:SetText("Commander Settings", 1.0, 0.82, 0.0)
            if type(tooltip.AddLine) == "function" then
                tooltip:AddLine("Open Commander in Options -> AddOns.", 0.92, 0.86, 0.72, true)
            end
            if type(tooltip.Show) == "function" then
                tooltip:Show()
            end
        end
    end)
    settingsBtn:SetScript("OnLeave", function(self)
        self.bg:SetColorTexture(THEME.CONTROL_BG[1], THEME.CONTROL_BG[2], THEME.CONTROL_BG[3], THEME.CONTROL_BG[4])
        hideTooltip()
    end)
    settingsBtn:SetScript("OnClick", function()
        playSound("click")
        if ns.SettingsUI then
            ns.SettingsUI.Open()
        end
    end)
    f.settingsBtn = settingsBtn

    local titleText = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleText:SetPoint("LEFT", headerIconFrame, "RIGHT", 5, 0)
    if type(titleText.SetWidth) == "function" then
        titleText:SetWidth(114)
    end
    titleText:SetJustifyH("LEFT")
    styleFontString(titleText)
    titleText:SetText("Commander")
    f.titleText = titleText

    local summaryText = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    summaryText:SetPoint("LEFT", titleText, "RIGHT", 4, 0)
    summaryText:SetPoint("RIGHT", settingsBtn, "LEFT", -4, 0)
    summaryText:SetJustifyH("RIGHT")
    styleFontString(summaryText)
    summaryText:SetText("")
    f.summaryText = summaryText

    -- Healer Aggro Alert banner
    f.aggroBanner = createBannerFrame(f, THEME.AGGRO_BG, THEME.AGGRO_BORDER, THEME.AGGRO_ICON)
    f.aggroBanner.text:SetText("|cffffffffAGGRO ON YOU!|r")

    -- Watchdog banner (tank stance/buff or healer buff)
    f.watchdogFrame = createBannerFrame(f, THEME.WATCHDOG_BG, THEME.WATCHDOG_BORDER, THEME.DEFAULT_WATCHDOG_ICON)

    -- Detailed rows pool
    f.rows = {}
    for i = 1, 12 do
        f.rows[i] = createThreatRow(f, LAYOUT.ROW_HEIGHT, true)
    end

    -- Pinned player row + divider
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

    -- Pack Aggro strip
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

    -- Group Watch strip (Healer Watch in tank/dps mode, Tank Watch in healer mode)
    local groupBar = createThreatRow(f, LAYOUT.GROUP_BAR_HEIGHT, true)
    applyIconTexture(groupBar.icon, THEME.HEALER_ICON, true)
    groupBar:EnableMouse(true)
    groupBar:SetScript("OnEnter", showGroupTooltip)
    groupBar:SetScript("OnLeave", hideTooltip)
    f.groupBar = groupBar
    f.healerBar = groupBar -- alias for readability

    -- Dispel Watch strip (shown in healer mode when curable debuffs exist)
    local dispelBar = createThreatRow(f, LAYOUT.DISPEL_BAR_HEIGHT, true)
    applyIconTexture(dispelBar.icon, THEME.DISPEL_ICON, true)
    dispelBar:EnableMouse(true)
    dispelBar:SetScript("OnEnter", showDispelTooltip)
    dispelBar:SetScript("OnLeave", hideTooltip)
    f.dispelBar = dispelBar

    state.mainFrame = f
    return f
end

---@param healers CommanderHealerEntry[]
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

---@param tanks CommanderTankEntry[]
---@return boolean
local function hasUrgentTank(tanks)
    for i = 1, #tanks do
        local t = tanks[i]
        if t.isDead or (type(t.healthPct) == "number" and t.healthPct < 50) or (t.inCombat and t.threatStatus ~= nil and not t.hasAggro) then
            return true
        end
    end
    return false
end

---@param row any
---@param entry CommanderThreatEntry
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
---@param pack CommanderPackSummary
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

---@param gBar any
---@param healers CommanderHealerEntry[]
local function populateHealerStrip(gBar, healers)
    local h = healers[1]
    if h.isDrinking then
        applyIconTexture(gBar.icon, THEME.DRINK_ICON, true)
    elseif h.hasAggro or not ns.Util.SetClassIcon(gBar.icon, h.classFile) then
        applyIconTexture(gBar.icon, THEME.HEALER_ICON, true)
    end

    gBar:SetMinMaxValues(0, 100)
    if h.hasAggro then
        gBar:SetStatusBarColor(0.88, 0.16, 0.16, 0.95)
        gBar:SetValue(100)
    elseif h.isDead or h.isOffline then
        gBar:SetStatusBarColor(0.45, 0.42, 0.38, 0.85)
        gBar:SetValue(0)
    elseif type(h.manaPct) == "number" then
        if h.manaPct < 25 then
            gBar:SetStatusBarColor(0.90, 0.42, 0.10, 0.92)
        elseif h.isDrinking then
            gBar:SetStatusBarColor(0.18, 0.62, 0.92, 0.92)
        else
            gBar:SetStatusBarColor(0.12, 0.44, 0.88, 0.92)
        end
        gBar:SetValue(h.manaPct)
    else
        gBar:SetStatusBarColor(0.22, 0.44, 0.72, 0.82)
        gBar:SetValue(100)
    end

    local extra = #healers > 1 and string.format(" |cffcbb994(+%d)|r", #healers - 1) or ""
    gBar.leftText:SetText(h.name .. extra)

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
    gBar.rightText:SetText(rightStatus)
end

---@param gBar any
---@param tanks CommanderTankEntry[]
local function populateTankStrip(gBar, tanks)
    local t = tanks[1]
    if not ns.Util.SetClassIcon(gBar.icon, t.classFile) then
        applyIconTexture(gBar.icon, THEME.TANK_ICON, true)
    end

    gBar:SetMinMaxValues(0, 100)
    if t.isDead or t.isOffline then
        gBar:SetStatusBarColor(0.45, 0.42, 0.38, 0.85)
        gBar:SetValue(0)
    elseif type(t.healthPct) == "number" then
        if t.healthPct < 35 then
            gBar:SetStatusBarColor(0.88, 0.18, 0.16, 0.95)
        elseif t.healthPct < 65 then
            gBar:SetStatusBarColor(0.92, 0.54, 0.12, 0.92)
        else
            gBar:SetStatusBarColor(0.20, 0.66, 0.28, 0.92)
        end
        gBar:SetValue(t.healthPct)
    else
        gBar:SetStatusBarColor(0.26, 0.56, 0.34, 0.82)
        gBar:SetValue(100)
    end

    local extra = #tanks > 1 and string.format(" |cffcbb994(+%d)|r", #tanks - 1) or ""
    gBar.leftText:SetText(ns.Util.FormatRoleIcon("TANK", 12) .. " " .. t.name .. extra)

    local rightStatus
    if t.isDead then
        rightStatus = "DEAD"
    elseif t.isOffline then
        rightStatus = "OFFLINE"
    elseif t.healthSecret then
        rightStatus = "Secret"
    elseif type(t.healthPct) == "number" then
        if t.healthPct < 35 then
            rightStatus = string.format("%d%% LOW", t.healthPct)
        elseif t.inCombat and t.threatStatus ~= nil and not t.hasAggro then
            rightStatus = string.format("%d%% NO AGGRO", t.healthPct)
        else
            rightStatus = string.format("%d%%", t.healthPct)
        end
    else
        rightStatus = "--%"
    end
    gBar.rightText:SetText(rightStatus)
end

---@param dBar any
---@param dispels CommanderDispelEntry[]
local function populateDispelStrip(dBar, dispels)
    local d = dispels[1]
    applyIconTexture(dBar.icon, d.icon or THEME.DISPEL_ICON, true)

    local c = DISPEL_COLORS[d.dispelType] or { 0.65, 0.35, 0.85 }
    dBar:SetMinMaxValues(0, 100)
    dBar:SetValue(100)
    dBar:SetStatusBarColor(c[1], c[2], c[3], 0.88)

    local extra = #dispels > 1 and string.format(" |cffcbb994(+%d)|r", #dispels - 1) or ""
    dBar.leftText:SetText(d.dispelType .. ": " .. ns.Util.ClassColorText(d.name, d.classFile) .. extra)
    dBar.rightText:SetText(d.debuffName)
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
    state.lastRole = role

    local snapshot, pack, watchdog, healers, tanks, dispels

    if state.testMode ~= "off" then
        snapshot, pack, watchdog, healers, tanks, dispels = buildTestData()
    else
        snapshot = ns.Threat.GetTargetThreatSnapshot()
        pack = db.showPackStrip and ns.Threat.ScanPackAggro() or { engaged = 0, secure = 0, slipping = 0, loose = 0, secretCount = 0, mobs = {} }
        watchdog = (db.showWatchdog and (role == "tank" or role == "healer"))
            and ns.Watchdog.Check(role)
            or { applicable = false, active = false, missing = false, secret = false }

        if db.showGroupWatch then
            if role == "healer" then
                healers = {}
                tanks = ns.TankWatch.GetWatchedTanks()
            else
                healers = ns.HealerWatch.GetWatchedHealers()
                tanks = {}
            end
        else
            healers = {}
            tanks = {}
        end

        dispels = (db.showDispelWatch and role == "healer")
            and ns.DispelWatch.GetDispellableDebuffs()
            or {}

        -- Evaluate threat, healer aggro, and loose-mob transition alerts on live data
        local alertKind = nil
        if snapshot.hasTarget and type(snapshot.status) == "number" then
            alertKind = ns.Threat.EvaluateAlert(state.lastTargetStatus, snapshot.status, role)
            state.lastTargetStatus = snapshot.status
        else
            state.lastTargetStatus = nil
        end

        local selfHealerAggroNow = (role == "healer") and (
            (type(snapshot.playerGlobalStatus) == "number" and snapshot.playerGlobalStatus >= 2)
            or (snapshot.hasTarget and type(snapshot.status) == "number" and snapshot.status >= 2)
        )
        if selfHealerAggroNow and not state.lastSelfHealerAggro then
            alertKind = "danger"
        end
        state.lastSelfHealerAggro = selfHealerAggroNow

        local healerAggroNow = (role ~= "healer") and (#healers > 0 and healers[1].hasAggro == true)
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
    state.lastTanks = tanks
    state.lastDispels = dispels
    state.lastPack = pack

    -- Keep open Blizzard Options panel in sync even when the HUD is hidden out of combat
    if ns.SettingsUI and ns.SettingsUI.GetPanel() then
        local panel = ns.SettingsUI.GetPanel()
        if type(panel.IsShown) == "function" and panel:IsShown() then
            ns.SettingsUI.Refresh()
        end
    end

    -- Decide visibility
    if state.testMode == "off" and state.manualVisibility == "hide" then
        updateDangerPulse(f, "none")
        f:Hide()
        local owner = getVisibleTooltipOwner()
        if owner == f.groupBar or owner == f.dispelBar or owner == f.packFrame or owner == f.lockBtn or owner == f.settingsBtn then
            hideTooltip()
        end
        return
    end

    local inCombat = isInCombat()
    local inGroup = isInAnyGroup()
    local selfHealerHasAggro = (role == "healer") and (
        (type(snapshot.playerGlobalStatus) == "number" and snapshot.playerGlobalStatus >= 2)
        or (snapshot.hasTarget and type(snapshot.status) == "number" and snapshot.status >= 2)
    )
    local showWatchdogBanner = db.showWatchdog
        and (role == "tank" or role == "healer")
        and watchdog.missing
        and (state.testMode ~= "off" or inCombat or inGroup or snapshot.hasTarget)
    local showGroupStrip = db.showGroupWatch and ((role == "healer" and #tanks > 0) or (role ~= "healer" and #healers > 0))
    local showDispelStrip = db.showDispelWatch and role == "healer" and #dispels > 0
    local showPackStrip = db.showPackStrip and (pack.engaged > 0)

    local shouldShow = (state.testMode ~= "off")
        or (state.manualVisibility == "show")
        or (not db.hideOutOfCombat)
        or inCombat
        or selfHealerHasAggro
        or showWatchdogBanner
        or showDispelStrip
        or (inGroup and showGroupStrip and (role == "healer" and hasUrgentTank(tanks) or hasUrgentHealer(healers)))

    if not shouldShow then
        updateDangerPulse(f, "none")
        f:Hide()
        local owner = getVisibleTooltipOwner()
        if owner == f.groupBar or owner == f.dispelBar or owner == f.packFrame or owner == f.lockBtn or owner == f.settingsBtn then
            hideTooltip()
        end
        return
    end

    f:Show()
    normalizeTopAnchorIfNeeded(f)

    -- Header title with native WoW role icon
    local iconRole = role == "tank" and "TANK" or (role == "healer" and "HEALER" or "DAMAGER")
    local roleIcon = ns.Util.FormatRoleIcon(iconRole, 13)
    local modeTag = ""
    if state.testMode ~= "off" then
        modeTag = " |cffcbb994[Preview]|r"
    elseif snapshot.mode == "coarse" then
        modeTag = " |cff7fd47f[Safe]|r"
    end
    f.titleText:SetText("Commander " .. roleIcon .. modeTag)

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

    -- Border color & urgency pulse
    local borderR, borderG, borderB = THEME.BORDER[1], THEME.BORDER[2], THEME.BORDER[3]
    ---@type "none"|"danger"|"warning"
    local pulseMode = "none"

    local healerHasAggro = (role ~= "healer") and showGroupStrip and #healers > 0 and healers[1].hasAggro == true
    local tankCritical = (role == "healer") and showGroupStrip and #tanks > 0 and (tanks[1].isDead or (type(tanks[1].healthPct) == "number" and tanks[1].healthPct < 35))
    local targetStatus = (snapshot.hasTarget and type(snapshot.status) == "number") and snapshot.status or nil
    local targetDanger = (role == "tank" and targetStatus ~= nil and targetStatus <= 1)
        or (role ~= "tank" and targetStatus ~= nil and targetStatus >= 2)
    local tankPackLoose = (role == "tank" and showPackStrip and (pack.loose or 0) > 0)
    local tankTargetSlipping = (role == "tank" and targetStatus == 2)
    local nonTankHighThreat = (role ~= "tank" and targetStatus == 1)

    if selfHealerHasAggro or healerHasAggro or targetDanger or tankPackLoose or tankCritical then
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
    elseif showDispelStrip then
        local c = DISPEL_COLORS[dispels[1].dispelType] or { 0.65, 0.35, 0.85 }
        borderR, borderG, borderB = c[1], c[2], c[3]
    elseif nonTankHighThreat then
        borderR, borderG, borderB = 0.98, 0.78, 0.16
    end
    setBorderColor(f, borderR, borderG, borderB)
    updateDangerPulse(f, pulseMode)

    -- Layout vertical stack
    local yOffset = LAYOUT.HEADER_HEIGHT + 9

    -- 0. Healer Aggro Alert banner
    if selfHealerHasAggro then
        f.aggroBanner:ClearAllPoints()
        f.aggroBanner:SetPoint("TOPLEFT", f, "TOPLEFT", LAYOUT.PAD, -yOffset)
        f.aggroBanner:SetPoint("TOPRIGHT", f, "TOPRIGHT", -LAYOUT.PAD, -yOffset)
        f.aggroBanner:Show()
        yOffset = yOffset + LAYOUT.BANNER_HEIGHT + 4
    else
        f.aggroBanner:Hide()
    end

    -- 1. Watchdog banner
    if showWatchdogBanner then
        f.watchdogFrame:ClearAllPoints()
        f.watchdogFrame:SetPoint("TOPLEFT", f, "TOPLEFT", LAYOUT.PAD, -yOffset)
        f.watchdogFrame:SetPoint("TOPRIGHT", f, "TOPRIGHT", -LAYOUT.PAD, -yOffset)
        applyIconTexture(f.watchdogFrame.icon, watchdog.icon or THEME.DEFAULT_WATCHDOG_ICON, true)
        f.watchdogFrame.text:SetText("|cffffd166" .. (watchdog.label or "Buff Missing") .. "|r")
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

    -- 3. Pack Aggro strip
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

    -- 4. Group Watch strip (Tank Watch when healing, Healer Watch when tanking/DPS)
    if showGroupStrip then
        local gBar = f.groupBar
        gBar:ClearAllPoints()
        gBar:SetPoint("TOPLEFT", f, "TOPLEFT", LAYOUT.PAD, -yOffset)
        gBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -LAYOUT.PAD, -yOffset)
        if role == "healer" then
            populateTankStrip(gBar, tanks)
        else
            populateHealerStrip(gBar, healers)
        end
        gBar:Show()
        yOffset = yOffset + LAYOUT.GROUP_BAR_HEIGHT + 4
    else
        f.groupBar:Hide()
    end

    -- 5. Dispel Watch strip (when healing and curable debuffs exist)
    if showDispelStrip then
        local dBar = f.dispelBar
        dBar:ClearAllPoints()
        dBar:SetPoint("TOPLEFT", f, "TOPLEFT", LAYOUT.PAD, -yOffset)
        dBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -LAYOUT.PAD, -yOffset)
        populateDispelStrip(dBar, dispels)
        dBar:Show()
        yOffset = yOffset + LAYOUT.DISPEL_BAR_HEIGHT + 4
    else
        f.dispelBar:Hide()
    end

    f:SetHeight(yOffset + 5)

    -- Refresh or hide an already-visible tooltip owned by Commander strips
    local owner = getVisibleTooltipOwner()
    if owner == f.groupBar then
        if showGroupStrip then
            showGroupTooltip(f.groupBar)
        else
            hideTooltip()
        end
    elseif owner == f.dispelBar then
        if showDispelStrip then
            showDispelTooltip(f.dispelBar)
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

---@param mode CommanderTestMode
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

---@return CommanderTestMode
function UI.GetTestMode()
    return state.testMode
end

---@return CommanderTestMode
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
    state.lastSelfHealerAggro = false
    state.lastPackLoose = 0
    state.lastAlertAt = 0
    state.lastRole = "tank"
    state.lastHealers = {}
    state.lastTanks = {}
    state.lastDispels = {}
    state.lastPack = nil
    state.pulseMode = "none"
    state.pulseElapsed = 0
end
