---@type string, TankerNS
local _, ns = ...

---@class TankerUI
local UI = {}
ns.UI = UI

local FRAME_WIDTH = 248
local PAD = 6
local HEADER_HEIGHT = 20
local ROW_HEIGHT = 17
local ROW_GAP = 2
local BANNER_HEIGHT = 18
local COARSE_BAR_HEIGHT = 20
local COARSE_SUB_HEIGHT = 15
local STRIP_HEIGHT = 18
local HEALER_BAR_HEIGHT = 18
local ALERT_THROTTLE_SECONDS = 3.0

local mainFrame = nil
---@type "auto"|"show"|"hide"
local manualVisibility = "auto"
---@type TankerTestMode
local testMode = "off"
local lastTargetStatus = nil
local lastAlertAt = 0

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

---@param status? integer
---@param role TankerEffectiveRole
---@return number, number, number
local function getRoleAwareStatusColor(status, role)
    if type(status) ~= "number" then
        return 0.35, 0.40, 0.48
    end
    if role == "tank" then
        if status == 3 then
            return 0.18, 0.70, 0.36
        elseif status == 2 then
            return 0.95, 0.56, 0.12
        else
            return 0.88, 0.20, 0.20
        end
    end
    if status == 0 then
        return 0.18, 0.70, 0.36
    elseif status == 1 then
        return 0.95, 0.78, 0.14
    elseif status == 2 then
        return 0.95, 0.48, 0.10
    end
    return 0.88, 0.20, 0.20
end

---@param alertKind "warning"|"danger"
local function playAlertSound(alertKind)
    local db = ns.Store.GetDB()
    if not db.soundAlerts then
        return
    end
    local t = now()
    if t > 0 and (t - lastAlertAt) < ALERT_THROTTLE_SECONDS then
        return
    end
    lastAlertAt = t

    local playSoundFn = _G.PlaySound
    if type(playSoundFn) ~= "function" then
        return
    end
    local kit = _G.SOUNDKIT
    local soundID = nil
    if type(kit) == "table" then
        if alertKind == "danger" then
            soundID = kit.RAID_WARNING or kit.IG_QUEST_FAILED or kit.READY_CHECK
        else
            soundID = kit.READY_CHECK or kit.UI_BNET_TOAST or kit.IG_MAINMENU_OPTION_CHECKBOX_ON
        end
    end
    if soundID then
        pcall(playSoundFn, soundID, "Master")
    end
end

---@return TankerThreatSnapshot, TankerPackSummary, TankerWatchdogState, TankerHealerEntry[]
local function buildTestData()
    local role = ns.Threat.GetEffectiveRole()
    local watchdog = {
        applicable = true,
        active = false,
        missing = true,
        label = "Righteous Fury Missing (Preview)",
        secret = false,
    }
    local pack = {
        engaged = 4,
        secure = 2,
        slipping = 1,
        loose = 1,
        secretCount = 0,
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
    }

    if testMode == "coarse" then
        local snapshot = {
            hasTarget = true,
            mode = "coarse",
            targetName = "Ragnaros (Preview)",
            entries = {},
            status = role == "tank" and 2 or 1,
            statusLabel = role == "tank" and "Losing Aggro" or "High Threat",
            targetOfTarget = "You",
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

---@param parent any
---@param height number
---@return any
local function createThreatRow(parent, height)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetHeight(height)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetMinMaxValues(0, 100)
    bar:SetValue(0)

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(bar)
    bg:SetColorTexture(0.08, 0.09, 0.12, 0.85)
    bar.bg = bg

    local leftText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    leftText:SetPoint("LEFT", bar, "LEFT", 4, 0)
    leftText:SetJustifyH("LEFT")
    bar.leftText = leftText

    local rightText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rightText:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
    rightText:SetJustifyH("RIGHT")
    bar.rightText = rightText

    bar:Hide()
    return bar
end

---@return any
local function ensureFrame()
    if mainFrame then
        return mainFrame
    end

    local db = ns.Store.GetDB()
    local f = CreateFrame("Frame", "TankerMainFrame", _G.UIParent)
    f:SetWidth(FRAME_WIDTH)
    f:SetHeight(80)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(not db.locked)
    f:RegisterForDrag("LeftButton")
    f:SetScale(db.scale or 1.0)
    f:SetPoint(db.point or "CENTER", _G.UIParent, db.relPoint or "CENTER", db.x or 320, db.y or -40)

    f:SetScript("OnDragStart", function(self)
        if not ns.Store.GetDB().locked then
            self:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        local curDB = ns.Store.GetDB()
        curDB.point = point or "CENTER"
        curDB.relPoint = relPoint or "CENTER"
        curDB.x = x or 0
        curDB.y = y or 0
    end)

    -- Dark background + crisp 1px border
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    bg:SetColorTexture(0.05, 0.06, 0.09, 0.88)
    f.bg = bg

    local topBorder = f:CreateTexture(nil, "BORDER")
    topBorder:SetHeight(1)
    topBorder:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    topBorder:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    topBorder:SetColorTexture(0.25, 0.30, 0.38, 0.9)
    f.topBorder = topBorder

    local bottomBorder = f:CreateTexture(nil, "BORDER")
    bottomBorder:SetHeight(1)
    bottomBorder:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    bottomBorder:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    bottomBorder:SetColorTexture(0.25, 0.30, 0.38, 0.9)
    f.bottomBorder = bottomBorder

    local leftBorder = f:CreateTexture(nil, "BORDER")
    leftBorder:SetWidth(1)
    leftBorder:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    leftBorder:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    leftBorder:SetColorTexture(0.25, 0.30, 0.38, 0.9)
    f.leftBorder = leftBorder

    local rightBorder = f:CreateTexture(nil, "BORDER")
    rightBorder:SetWidth(1)
    rightBorder:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    rightBorder:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    rightBorder:SetColorTexture(0.25, 0.30, 0.38, 0.9)
    f.rightBorder = rightBorder

    -- Header
    local headerBg = f:CreateTexture(nil, "ARTWORK")
    headerBg:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    headerBg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
    headerBg:SetHeight(HEADER_HEIGHT)
    headerBg:SetColorTexture(0.10, 0.12, 0.18, 0.95)
    f.headerBg = headerBg

    local titleText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    titleText:SetPoint("LEFT", headerBg, "LEFT", 6, 0)
    titleText:SetJustifyH("LEFT")
    titleText:SetText("Tanker")
    f.titleText = titleText

    local summaryText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    summaryText:SetPoint("RIGHT", headerBg, "RIGHT", -6, 0)
    summaryText:SetJustifyH("RIGHT")
    summaryText:SetText("")
    f.summaryText = summaryText

    -- Watchdog banner
    local watchdogFrame = CreateFrame("Frame", nil, f)
    watchdogFrame:SetHeight(BANNER_HEIGHT)
    local watchdogBg = watchdogFrame:CreateTexture(nil, "BACKGROUND")
    watchdogBg:SetAllPoints(watchdogFrame)
    watchdogBg:SetColorTexture(0.65, 0.25, 0.08, 0.92)
    local watchdogText = watchdogFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    watchdogText:SetPoint("CENTER", watchdogFrame, "CENTER", 0, 0)
    watchdogFrame.text = watchdogText
    watchdogFrame:Hide()
    f.watchdogFrame = watchdogFrame

    -- Detailed rows pool
    f.rows = {}
    for i = 1, 12 do
        f.rows[i] = createThreatRow(f, ROW_HEIGHT)
    end

    -- Coarse bar + subtext
    local coarseBar = createThreatRow(f, COARSE_BAR_HEIGHT)
    f.coarseBar = coarseBar

    local coarseSub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    coarseSub:SetJustifyH("LEFT")
    coarseSub:Hide()
    f.coarseSub = coarseSub

    -- Empty target text
    local emptyText = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    emptyText:SetJustifyH("CENTER")
    emptyText:SetText("No hostile target")
    emptyText:Hide()
    f.emptyText = emptyText

    -- Pack Aggro strip
    local packFrame = CreateFrame("Frame", nil, f)
    packFrame:SetHeight(STRIP_HEIGHT)
    local packBg = packFrame:CreateTexture(nil, "BACKGROUND")
    packBg:SetAllPoints(packFrame)
    packBg:SetColorTexture(0.09, 0.11, 0.15, 0.92)
    local packText = packFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    packText:SetPoint("LEFT", packFrame, "LEFT", 5, 0)
    packText:SetPoint("RIGHT", packFrame, "RIGHT", -5, 0)
    packText:SetJustifyH("LEFT")
    packFrame.text = packText
    packFrame:Hide()
    f.packFrame = packFrame

    -- Healer Watch strip
    local healerBar = createThreatRow(f, HEALER_BAR_HEIGHT)
    f.healerBar = healerBar

    mainFrame = f
    return f
end

---@param f any
---@param r number
---@param g number
---@param b number
local function setBorderColor(f, r, g, b)
    f.topBorder:SetColorTexture(r, g, b, 0.95)
    f.bottomBorder:SetColorTexture(r, g, b, 0.95)
    f.leftBorder:SetColorTexture(r, g, b, 0.95)
    f.rightBorder:SetColorTexture(r, g, b, 0.95)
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

function UI.Init()
    ensureFrame()
    UI.Refresh()
end

function UI.Refresh()
    local f = ensureFrame()
    local db = ns.Store.GetDB()
    f:SetScale(db.scale or 1.0)
    f:EnableMouse(not db.locked)

    local role = ns.Threat.GetEffectiveRole()
    local snapshot, pack, watchdog, healers

    if testMode ~= "off" then
        snapshot, pack, watchdog, healers = buildTestData()
    else
        snapshot = ns.Threat.GetTargetThreatSnapshot()
        pack = db.showPackStrip and ns.Threat.ScanPackAggro() or { engaged = 0, secure = 0, slipping = 0, loose = 0, secretCount = 0 }
        watchdog = (db.showWatchdog and role == "tank") and ns.Watchdog.Check() or { applicable = false, active = false, missing = false, secret = false }
        healers = db.showHealerWatch and ns.HealerWatch.GetWatchedHealers() or {}

        -- Evaluate threat transition alerts only on live combat data
        if snapshot.hasTarget and type(snapshot.status) == "number" then
            local alert = ns.Threat.EvaluateAlert(lastTargetStatus, snapshot.status, role)
            if alert then
                playAlertSound(alert)
            end
            lastTargetStatus = snapshot.status
        else
            lastTargetStatus = nil
        end
    end

    -- Decide visibility
    if testMode == "off" and manualVisibility == "hide" then
        f:Hide()
        return
    end

    local inCombat = isInCombat()
    local inGroup = isInAnyGroup()
    local showWatchdogBanner = db.showWatchdog and role == "tank" and watchdog.missing and (testMode ~= "off" or inCombat or inGroup or snapshot.hasTarget)
    local showHealerStrip = db.showHealerWatch and #healers > 0
    local showPackStrip = db.showPackStrip and (pack.engaged > 0)

    local shouldShow = (testMode ~= "off")
        or (manualVisibility == "show")
        or (not db.hideOutOfCombat)
        or inCombat
        or showWatchdogBanner
        or (inGroup and showHealerStrip and hasUrgentHealer(healers))

    if not shouldShow then
        f:Hide()
        return
    end

    f:Show()

    -- Header title + mode tag
    local roleTag = role == "tank" and "|cff66ccffTANK|r" or "|cffffcc66DPS|r"
    local modeTag = ""
    if testMode ~= "off" then
        modeTag = " |cffaaaaaa[TEST]|r"
    elseif snapshot.mode == "coarse" then
        modeTag = " |cff88dd88[SAFE]|r"
    end
    f.titleText:SetText("Tanker " .. roleTag .. modeTag)

    -- Header right summary
    if snapshot.mode == "detailed" then
        if type(snapshot.leadRaw) == "number" and snapshot.secondPct then
            local leadColor = snapshot.secondPct >= 90 and "|cffff6644" or (snapshot.secondPct >= 80 and "|cffffbb33" or "|cff55dd77")
            f.summaryText:SetText(string.format("%s+%s|r (#2 %s)", leadColor, ns.Util.FormatNumber(snapshot.leadRaw), ns.Util.FormatPercent(snapshot.secondPct)))
        elseif type(snapshot.gapToTankRaw) == "number" then
            f.summaryText:SetText(string.format("|cffff9944-%s|r to tank", ns.Util.FormatNumber(snapshot.gapToTankRaw)))
        elseif snapshot.playerEntry and snapshot.playerEntry.isTanking then
            f.summaryText:SetText("|cff55dd77Solo Lead|r")
        else
            f.summaryText:SetText(snapshot.targetName or "")
        end
    elseif snapshot.mode == "coarse" then
        f.summaryText:SetText(snapshot.targetName or "Target")
    else
        f.summaryText:SetText(inCombat and "In Combat" or "Standby")
    end

    -- Border alert accent
    local borderR, borderG, borderB = 0.25, 0.30, 0.38
    if showHealerStrip and healers[1].hasAggro then
        borderR, borderG, borderB = 0.95, 0.20, 0.20
    elseif role == "tank" and snapshot.hasTarget and type(snapshot.status) == "number" then
        if snapshot.status <= 1 then
            borderR, borderG, borderB = 0.92, 0.22, 0.22
        elseif snapshot.status == 2 then
            borderR, borderG, borderB = 0.95, 0.58, 0.12
        end
    elseif role == "dps" and snapshot.hasTarget and type(snapshot.status) == "number" then
        if snapshot.status >= 2 then
            borderR, borderG, borderB = 0.92, 0.22, 0.22
        elseif snapshot.status == 1 then
            borderR, borderG, borderB = 0.95, 0.78, 0.14
        end
    elseif pack.loose > 0 then
        borderR, borderG, borderB = 0.92, 0.25, 0.25
    elseif showWatchdogBanner then
        borderR, borderG, borderB = 0.92, 0.50, 0.12
    end
    setBorderColor(f, borderR, borderG, borderB)

    -- Layout vertical stack
    local yOffset = HEADER_HEIGHT + 4

    -- 1. Watchdog banner
    if showWatchdogBanner then
        f.watchdogFrame:ClearAllPoints()
        f.watchdogFrame:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -yOffset)
        f.watchdogFrame:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -yOffset)
        f.watchdogFrame.text:SetText("! " .. (watchdog.label or "Tank Buff Missing"))
        f.watchdogFrame:Show()
        yOffset = yOffset + BANNER_HEIGHT + 4
    else
        f.watchdogFrame:Hide()
    end

    -- 2. Threat section
    for i = 1, #f.rows do
        f.rows[i]:Hide()
    end
    f.coarseBar:Hide()
    f.coarseSub:Hide()
    f.emptyText:Hide()

    if snapshot.mode == "detailed" and #snapshot.entries > 0 then
        local maxRows = math.min(db.maxRows or 5, #f.rows)
        local count = math.min(#snapshot.entries, maxRows)
        for i = 1, count do
            local entry = snapshot.entries[i]
            local row = f.rows[i]
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -yOffset)
            row:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -yOffset)

            local r, g, b = ns.Util.GetClassColor(entry.classFile)
            row:SetStatusBarColor(r, g, b, entry.isPlayer and 0.95 or 0.72)
            row:SetMinMaxValues(0, 100)
            row:SetValue(math.min(100, math.max(0, entry.scaledPct)))

            local prefix = entry.isTanking and "*" or tostring(i) .. "."
            local label = entry.isPlayer and ("|cffffffff" .. prefix .. " " .. entry.name .. "|r") or (prefix .. " " .. entry.name)
            row.leftText:SetText(label)
            row.rightText:SetText(string.format("%s (%s)", ns.Util.FormatNumber(entry.rawThreat), ns.Util.FormatPercent(entry.scaledPct)))
            row:Show()
            yOffset = yOffset + ROW_HEIGHT + ROW_GAP
        end
        yOffset = yOffset + 2
    elseif snapshot.mode == "coarse" then
        local bar = f.coarseBar
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -yOffset)
        bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -yOffset)

        local r, g, b = getRoleAwareStatusColor(snapshot.status, role)
        bar:SetStatusBarColor(r, g, b, 0.92)
        bar:SetMinMaxValues(0, 3)
        bar:SetValue(type(snapshot.status) == "number" and math.max(0.35, snapshot.status) or 0)
        bar.leftText:SetText(snapshot.statusLabel or "Unknown")
        bar.rightText:SetText(snapshot.stateSecret and "Secret" or "Safe Mode")
        bar:Show()
        yOffset = yOffset + COARSE_BAR_HEIGHT + 2

        local subText = snapshot.targetOfTarget
            and ("Aggro: " .. snapshot.targetOfTarget)
            or (snapshot.stateSecret and "Combat values restricted" or "Aggro: --")
        f.coarseSub:ClearAllPoints()
        f.coarseSub:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 2, -yOffset)
        f.coarseSub:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD - 2, -yOffset)
        f.coarseSub:SetText(subText)
        f.coarseSub:Show()
        yOffset = yOffset + COARSE_SUB_HEIGHT + 3
    else
        f.emptyText:ClearAllPoints()
        f.emptyText:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -yOffset)
        f.emptyText:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -yOffset)
        if snapshot.hasTarget then
            f.emptyText:SetText("No threat on target")
        else
            f.emptyText:SetText("No hostile target")
        end
        f.emptyText:Show()
        yOffset = yOffset + 16 + 3
    end

    -- 3. Pack Aggro strip
    if showPackStrip then
        local parts = {}
        if pack.secure > 0 then
            parts[#parts + 1] = string.format("|cff55dd77%d secure|r", pack.secure)
        end
        if pack.slipping > 0 then
            parts[#parts + 1] = string.format("|cffffaa33%d slipping|r", pack.slipping)
        end
        if pack.loose > 0 then
            parts[#parts + 1] = string.format("|cffff4444%d loose|r", pack.loose)
        end
        if pack.secretCount > 0 then
            parts[#parts + 1] = string.format("|cffaaaaaa%d hidden|r", pack.secretCount)
        end
        f.packFrame:ClearAllPoints()
        f.packFrame:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -yOffset)
        f.packFrame:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -yOffset)
        f.packFrame.text:SetText("Pack: " .. table.concat(parts, " | "))
        f.packFrame:Show()
        yOffset = yOffset + STRIP_HEIGHT + 3
    else
        f.packFrame:Hide()
    end

    -- 4. Healer Watch strip
    if showHealerStrip then
        local h = healers[1]
        local hBar = f.healerBar
        hBar:ClearAllPoints()
        hBar:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -yOffset)
        hBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -yOffset)

        hBar:SetMinMaxValues(0, 100)
        if h.hasAggro then
            hBar:SetStatusBarColor(0.90, 0.18, 0.18, 0.95)
            hBar:SetValue(100)
        elseif h.isDead or h.isOffline then
            hBar:SetStatusBarColor(0.45, 0.45, 0.48, 0.85)
            hBar:SetValue(0)
        elseif type(h.manaPct) == "number" then
            if h.manaPct < 25 then
                hBar:SetStatusBarColor(0.92, 0.42, 0.12, 0.92)
            elseif h.isDrinking then
                hBar:SetStatusBarColor(0.20, 0.65, 0.95, 0.92)
            else
                hBar:SetStatusBarColor(0.18, 0.48, 0.88, 0.90)
            end
            hBar:SetValue(h.manaPct)
        else
            hBar:SetStatusBarColor(0.25, 0.45, 0.72, 0.80)
            hBar:SetValue(100)
        end

        local extra = #healers > 1 and string.format(" (+%d)", #healers - 1) or ""
        hBar.leftText:SetText("Healer: " .. h.name .. extra)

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
        yOffset = yOffset + HEALER_BAR_HEIGHT + 3
    else
        f.healerBar:Hide()
    end

    f:SetHeight(yOffset + 3)
end

function UI.OnTargetChanged()
    lastTargetStatus = nil
    UI.Refresh()
end

function UI.ToggleVisible()
    if UI.IsVisible() then
        manualVisibility = "hide"
    else
        manualVisibility = "show"
    end
    UI.Refresh()
end

---@param visible boolean
function UI.SetVisible(visible)
    manualVisibility = visible and "show" or "hide"
    UI.Refresh()
end

---@return boolean
function UI.IsVisible()
    if not mainFrame then
        return false
    end
    return mainFrame:IsShown() == true
end

---@param locked boolean
function UI.SetLocked(locked)
    ns.Store.GetDB().locked = locked == true
    if mainFrame then
        mainFrame:EnableMouse(not locked)
    end
end

---@param mode TankerTestMode
function UI.SetTestMode(mode)
    if mode ~= "off" and mode ~= "detailed" and mode ~= "coarse" then
        mode = "off"
    end
    testMode = mode
    if mode ~= "off" and manualVisibility == "hide" then
        manualVisibility = "auto"
    end
    UI.Refresh()
end

---@return TankerTestMode
function UI.GetTestMode()
    return testMode
end

---@return TankerTestMode
function UI.CycleTestMode()
    if testMode == "off" then
        UI.SetTestMode("detailed")
    elseif testMode == "detailed" then
        UI.SetTestMode("coarse")
    else
        UI.SetTestMode("off")
    end
    return testMode
end

function UI.ResetPosition()
    local db = ns.Store.GetDB()
    db.point = "CENTER"
    db.relPoint = "CENTER"
    db.x = 320
    db.y = -40
    manualVisibility = "auto"
    if mainFrame then
        mainFrame:ClearAllPoints()
        mainFrame:SetPoint(db.point, _G.UIParent, db.relPoint, db.x, db.y)
    end
end

---@return any
function UI.GetFrame()
    return mainFrame
end

function UI.ResetForTest()
    mainFrame = nil
    manualVisibility = "auto"
    testMode = "off"
    lastTargetStatus = nil
    lastAlertAt = 0
end
