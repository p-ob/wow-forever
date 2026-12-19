---@type string, HarvesterNS
local _, ns = ...

local Theme = _G["POBUI"].Theme
local Widgets = _G["POBUI"].Widgets

---@class HarvesterSettingsUI
local SettingsUI = {}
ns.SettingsUI = SettingsUI

local PAD = 16
local CONTENT_WIDTH = 540

local FILTER_OPTIONS = {
    { value = "auto", label = "Auto" },
    { value = "all", label = "All" },
    { value = "mining", label = "Mining" },
    { value = "herbalism", label = "Herbalism" },
    { value = "fishing", label = "Fishing" },
    { value = "treasure", label = "Treasure" },
}

local PIN_TOGGLES = {
    { key = "showWorldMapPins", label = "Show World Map pins" },
    { key = "showMinimapPins", label = "Show Minimap pins" },
    { key = "showRouteLines", label = "Show farming route lines" },
    { key = "proximityMode", label = "Proximity pin filtering" },
}

local HUD_TOGGLES = {
    { key = "syncSuperTrack", label = "Sync Blizzard 3D waypoint pin" },
    { key = "relativeArrows", label = "Rotate arrows with facing" },
    { key = "locked", label = "Lock Waypoint HUD position" },
    { key = "shareEnabled", label = "Live node sharing (guild/party)" },
    { key = "visionCallout", label = "Gather Vision node callouts" },
    { key = "visionSound", label = "Gather Vision node chime" },
    { key = "visionClutter", label = "Gather Vision reduce clutter" },
    { key = "proximityAlert", label = "Known-spot proximity alerts" },
}

local state = {
    panel = nil,
    categoryID = nil,
    registered = false,
}

---@param fs any
local function styleFont(fs)
    if type(fs.SetShadowOffset) == "function" then
        fs:SetShadowOffset(1, -1)
    end
    if type(fs.SetShadowColor) == "function" then
        fs:SetShadowColor(0, 0, 0, 1)
    end
end

---@param parent any
---@param labelText string
---@param onClick fun()
---@return any
local function createCheckbox(parent, labelText, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetHeight(22)
    btn:EnableMouse(true)

    local box = CreateFrame("Frame", nil, btn)
    box:SetWidth(14)
    box:SetHeight(14)
    box:SetPoint("LEFT", btn, "LEFT", 0, 0)

    local boxBg = box:CreateTexture(nil, "BACKGROUND")
    boxBg:SetAllPoints(box)
    boxBg:SetColorTexture(Theme.CONTROL_BG[1], Theme.CONTROL_BG[2], Theme.CONTROL_BG[3], Theme.CONTROL_BG[4])
    Widgets.AddBorder(box, Theme.BORDER_SUBTLE)

    local fill = box:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", box, "TOPLEFT", 3, -3)
    fill:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3)
    fill:SetColorTexture(1.00, 0.82, 0.24, 0.95)
    fill:Hide()
    btn.fill = fill

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", box, "RIGHT", 6, 0)
    label:SetPoint("RIGHT", btn, "RIGHT", 0, 0)
    label:SetJustifyH("LEFT")
    styleFont(label)
    label:SetText(labelText)
    btn.label = label

    btn:SetScript("OnEnter", function()
        boxBg:SetColorTexture(Theme.CONTROL_HOVER[1], Theme.CONTROL_HOVER[2], Theme.CONTROL_HOVER[3], Theme.CONTROL_HOVER[4])
    end)
    btn:SetScript("OnLeave", function()
        boxBg:SetColorTexture(Theme.CONTROL_BG[1], Theme.CONTROL_BG[2], Theme.CONTROL_BG[3], Theme.CONTROL_BG[4])
    end)
    btn:SetScript("OnClick", function()
        Widgets.PlaySound("toggle")
        onClick()
    end)

    return btn
end

---@param btn any
---@param checked boolean
local function setCheckboxState(btn, checked)
    if not btn or not btn.fill then
        return
    end
    if checked then
        btn.fill:Show()
        btn.label:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
    else
        btn.fill:Hide()
        btn.label:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
    end
end

local function refreshAll()
    if ns.RefreshAll then
        ns.RefreshAll()
    end
    SettingsUI.Refresh()
end

---@param key string
local function toggleOption(key)
    local db = ns.Store.GetDB()
    if key == "locked" then
        db.locked = not db.locked
        if ns.WaypointHUD and ns.WaypointHUD.SetLocked then
            ns.WaypointHUD.SetLocked(db.locked == true)
        end
    elseif key == "syncSuperTrack" then
        db.syncSuperTrack = not db.syncSuperTrack
        if not db.syncSuperTrack and ns.WaypointHUD and ns.WaypointHUD.ClearSuperTrack then
            ns.WaypointHUD.ClearSuperTrack()
        end
    elseif key == "visionClutter" then
        if ns.Vision and ns.Vision.SetClutter then
            ns.Vision.SetClutter(not db.visionClutter)
        else
            db.visionClutter = not db.visionClutter
        end
    elseif key == "visionCallout" then
        db.visionCallout = (db.visionCallout == false)
        if not db.visionCallout and ns.Vision and ns.Vision.HideCallout then
            ns.Vision.HideCallout()
        end
    elseif key == "proximityAlert" then
        db.proximityAlert = (db.proximityAlert == false)
        if ns.Vision and ns.Vision.Refresh then
            ns.Vision.Refresh()
        end
    else
        db[key] = not db[key]
    end
    refreshAll()
end

---@return any
local function buildCanvasPanel()
    if state.panel then
        return state.panel
    end

    ---@type any
    local p = CreateFrame("Frame", "HarvesterOptionsPanel", _G.UIParent)
    p.name = "Harvester"

    local title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -16)
    styleFont(title)
    title:SetText("Harvester")

    local subtitle = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    styleFont(subtitle)
    subtitle:SetText("Gathering node recorder, map pins, farming routes, FarmHUD, and Gather Vision (/hv or /harvester).")

    local y = 64

    -- Section 1: Character (Per-Character)
    y = Widgets.CreateSectionHeader(p, y, "Character (Per-Character)", PAD)

    local filterLabel = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    filterLabel:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -y)
    styleFont(filterLabel)
    filterLabel:SetText("Node Filter:")
    y = y + 20

    p.filterButtons = {}
    local filterBtnW = 82
    for i = 1, #FILTER_OPTIONS do
        local opt = FILTER_OPTIONS[i]
        local btn = Widgets.CreateStyledButton(p, opt.label, filterBtnW, 24, function()
            ns.Store.SetFilterMode(opt.value)
            refreshAll()
        end)
        btn:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + ((i - 1) * (filterBtnW + 6)), -y)
        p.filterButtons[i] = btn
    end
    y = y + 36

    -- Section 2: Map Pins & Proximity (Account-Wide)
    y = Widgets.CreateSectionHeader(p, y, "Map Pins & Proximity (Account-Wide)", PAD)

    p.toggles = {}
    local colWidth = math.floor(CONTENT_WIDTH / 2)
    for i = 1, #PIN_TOGGLES do
        local opt = PIN_TOGGLES[i]
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        local cb = createCheckbox(p, opt.label, function()
            toggleOption(opt.key)
        end)
        cb:SetWidth(colWidth - 10)
        cb:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + (col * colWidth), -(y + (row * 24)))
        cb.dbKey = opt.key
        p.toggles[opt.key] = cb
    end
    y = y + (math.ceil(#PIN_TOGGLES / 2) * 24) + 8

    -- Proximity Radius stepper
    local radiusLabel = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    radiusLabel:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -(y + 4))
    styleFont(radiusLabel)
    radiusLabel:SetText("Proximity Radius:")

    local radiusMinusBtn = Widgets.CreateStyledButton(p, "-", 26, 22, function()
        local db = ns.Store.GetDB()
        db.showRadiusYards = math.max(30, (db.showRadiusYards or 300) - 50)
        refreshAll()
    end)
    radiusMinusBtn:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + 140, -y)
    p.radiusMinusBtn = radiusMinusBtn

    local radiusValText = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    radiusValText:SetPoint("LEFT", radiusMinusBtn, "RIGHT", 6, 0)
    radiusValText:SetWidth(60)
    radiusValText:SetJustifyH("CENTER")
    styleFont(radiusValText)
    p.radiusValText = radiusValText

    local radiusPlusBtn = Widgets.CreateStyledButton(p, "+", 26, 22, function()
        local db = ns.Store.GetDB()
        db.showRadiusYards = math.max(30, (db.showRadiusYards or 300) + 50)
        refreshAll()
    end)
    radiusPlusBtn:SetPoint("LEFT", radiusValText, "RIGHT", 6, 0)
    p.radiusPlusBtn = radiusPlusBtn

    -- Visited Cooldown stepper (same row, right half)
    local cdLabel = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cdLabel:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + colWidth, -(y + 4))
    styleFont(cdLabel)
    cdLabel:SetText("Visited Cooldown:")

    local cdMinusBtn = Widgets.CreateStyledButton(p, "-", 26, 22, function()
        local db = ns.Store.GetDB()
        db.visitedCooldownSec = math.max(60, (db.visitedCooldownSec or 600) - 60)
        refreshAll()
    end)
    cdMinusBtn:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + colWidth + 128, -y)
    p.cdMinusBtn = cdMinusBtn

    local cdValText = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cdValText:SetPoint("LEFT", cdMinusBtn, "RIGHT", 6, 0)
    cdValText:SetWidth(48)
    cdValText:SetJustifyH("CENTER")
    styleFont(cdValText)
    p.cdValText = cdValText

    local cdPlusBtn = Widgets.CreateStyledButton(p, "+", 26, 22, function()
        local db = ns.Store.GetDB()
        db.visitedCooldownSec = math.min(1800, (db.visitedCooldownSec or 600) + 60)
        refreshAll()
    end)
    cdPlusBtn:SetPoint("LEFT", cdValText, "RIGHT", 6, 0)
    p.cdPlusBtn = cdPlusBtn
    y = y + 34

    -- Section 3: HUD, Gather Vision & Sharing (Account-Wide)
    y = Widgets.CreateSectionHeader(p, y, "HUD, Gather Vision & Sharing (Account-Wide)", PAD)

    for i = 1, #HUD_TOGGLES do
        local opt = HUD_TOGGLES[i]
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        local cb = createCheckbox(p, opt.label, function()
            toggleOption(opt.key)
        end)
        cb:SetWidth(colWidth - 10)
        cb:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + (col * colWidth), -(y + (row * 24)))
        cb.dbKey = opt.key
        p.toggles[opt.key] = cb
    end
    y = y + (math.ceil(#HUD_TOGGLES / 2) * 24) + 8

    -- Waypoint HUD Scale stepper
    local scaleLabel = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    scaleLabel:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -(y + 4))
    styleFont(scaleLabel)
    scaleLabel:SetText("Waypoint HUD Scale:")

    local scaleMinusBtn = Widgets.CreateStyledButton(p, "-", 26, 22, function()
        local db = ns.Store.GetDB()
        db.hudScale = math.max(0.5, math.floor(((db.hudScale or 1.0) - 0.05) * 100 + 0.5) / 100)
        refreshAll()
    end)
    scaleMinusBtn:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + 140, -y)
    p.scaleMinusBtn = scaleMinusBtn

    local scaleValText = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    scaleValText:SetPoint("LEFT", scaleMinusBtn, "RIGHT", 6, 0)
    scaleValText:SetWidth(60)
    scaleValText:SetJustifyH("CENTER")
    styleFont(scaleValText)
    p.scaleValText = scaleValText

    local scalePlusBtn = Widgets.CreateStyledButton(p, "+", 26, 22, function()
        local db = ns.Store.GetDB()
        db.hudScale = math.min(2.0, math.floor(((db.hudScale or 1.0) + 0.05) * 100 + 0.5) / 100)
        refreshAll()
    end)
    scalePlusBtn:SetPoint("LEFT", scaleValText, "RIGHT", 6, 0)
    p.scalePlusBtn = scalePlusBtn

    -- Alert Range stepper (same row, right half)
    local alertLabel = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    alertLabel:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + colWidth, -(y + 4))
    styleFont(alertLabel)
    alertLabel:SetText("Alert Range:")

    local alertMinusBtn = Widgets.CreateStyledButton(p, "-", 26, 22, function()
        local db = ns.Store.GetDB()
        db.proximityAlertYards = math.max(30, (db.proximityAlertYards or 60) - 10)
        refreshAll()
    end)
    alertMinusBtn:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + colWidth + 128, -y)
    p.alertMinusBtn = alertMinusBtn

    local alertValText = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    alertValText:SetPoint("LEFT", alertMinusBtn, "RIGHT", 6, 0)
    alertValText:SetWidth(48)
    alertValText:SetJustifyH("CENTER")
    styleFont(alertValText)
    p.alertValText = alertValText

    local alertPlusBtn = Widgets.CreateStyledButton(p, "+", 26, 22, function()
        local db = ns.Store.GetDB()
        db.proximityAlertYards = math.min(150, (db.proximityAlertYards or 60) + 10)
        refreshAll()
    end)
    alertPlusBtn:SetPoint("LEFT", alertValText, "RIGHT", 6, 0)
    p.alertPlusBtn = alertPlusBtn
    y = y + 36

    -- Section 4: Quick Actions
    y = Widgets.CreateSectionHeader(p, y, "Quick Actions", PAD)

    local farmHudBtn = Widgets.CreateStyledButton(p, "FarmHUD: Off", 104, 24, function()
        ns.FarmHUD.Toggle()
        refreshAll()
    end)
    farmHudBtn:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -y)
    p.farmHudBtn = farmHudBtn

    local visionBtn = Widgets.CreateStyledButton(p, "Vision: Off", 96, 24, function()
        ns.Vision.Toggle()
        refreshAll()
    end)
    visionBtn:SetPoint("LEFT", farmHudBtn, "RIGHT", 8, 0)
    p.visionBtn = visionBtn

    local trackBtn = Widgets.CreateStyledButton(p, "Enable Trackings", 118, 24, function()
        local count = ns.Professions.EnableAllMissing()
        if count > 0 then
            ns.Util.Print(string.format("Enabled %d missing gathering tracking filter(s).", count))
        else
            ns.Util.Print("All gathering trackings for your active professions are already on.")
        end
    end)
    trackBtn:SetPoint("LEFT", visionBtn, "RIGHT", 8, 0)
    p.trackBtn = trackBtn

    local resetVisitedBtn = Widgets.CreateStyledButton(p, "Reset Visited", 96, 24, function()
        ns.Store.ClearVisited()
        ns.Util.Print("Cleared visited node cooldowns.")
        refreshAll()
    end)
    resetVisitedBtn:SetPoint("LEFT", trackBtn, "RIGHT", 8, 0)
    p.resetVisitedBtn = resetVisitedBtn

    local browserBtn = Widgets.CreateStyledButton(p, "Node Browser", 96, 24, function()
        ns.UI.Toggle()
    end)
    browserBtn:SetPoint("LEFT", resetVisitedBtn, "RIGHT", 8, 0)
    p.browserBtn = browserBtn

    p:SetScript("OnShow", function()
        SettingsUI.Refresh()
    end)

    state.panel = p
    return p
end

function SettingsUI.Init()
    if state.registered then
        return
    end

    local panel = buildCanvasPanel()
    ---@type any
    local settingsApi = _G.Settings
    if type(settingsApi) == "table"
        and type(settingsApi.RegisterCanvasLayoutCategory) == "function"
        and type(settingsApi.RegisterAddOnCategory) == "function"
    then
        local ok, category = pcall(settingsApi.RegisterCanvasLayoutCategory, panel, "Harvester", "Harvester")
        if ok and category then
            pcall(settingsApi.RegisterAddOnCategory, category)
            if type(category.GetID) == "function" then
                state.categoryID = category:GetID()
            else
                state.categoryID = category.ID
            end
            state.registered = true
        end
    elseif type(_G.InterfaceOptions_AddCategory) == "function" then
        pcall(_G.InterfaceOptions_AddCategory, panel)
        state.registered = true
    end

    SettingsUI.Refresh()
end

function SettingsUI.Refresh()
    local p = state.panel
    if not p then
        return
    end

    local db = ns.Store.GetDB()
    local filterMode = ns.Store.GetFilterMode()

    for i = 1, #p.filterButtons do
        Widgets.SetTabActive(p.filterButtons[i], FILTER_OPTIONS[i].value == filterMode)
    end

    for i = 1, #PIN_TOGGLES do
        local key = PIN_TOGGLES[i].key
        setCheckboxState(p.toggles[key], db[key] == true)
    end
    for i = 1, #HUD_TOGGLES do
        local key = HUD_TOGGLES[i].key
        setCheckboxState(p.toggles[key], db[key] == true)
    end

    p.radiusValText:SetText(string.format("%d yd", db.showRadiusYards or 300))
    p.cdValText:SetText(string.format("%dm", math.floor(((db.visitedCooldownSec or 600) / 60) + 0.5)))
    p.scaleValText:SetText(string.format("%.2fx", db.hudScale or 1.0))
    p.alertValText:SetText(string.format("%d yd", db.proximityAlertYards or 60))

    if p.farmHudBtn._label then
        p.farmHudBtn._label:SetText((ns.FarmHUD and ns.FarmHUD.IsEnabled()) and "FarmHUD: On" or "FarmHUD: Off")
    end
    if p.visionBtn._label then
        p.visionBtn._label:SetText((ns.Vision and ns.Vision.IsEnabled()) and "Vision: On" or "Vision: Off")
    end
end

function SettingsUI.Open()
    SettingsUI.Init()
    SettingsUI.Refresh()

    ---@type any
    local settingsApi = _G.Settings
    if state.categoryID and type(settingsApi) == "table" and type(settingsApi.OpenToCategory) == "function" then
        pcall(settingsApi.OpenToCategory, state.categoryID)
        return
    end
    if state.panel and type(_G.InterfaceOptionsFrame_OpenToCategory) == "function" then
        pcall(_G.InterfaceOptionsFrame_OpenToCategory, state.panel)
        return
    end
    ns.Util.Print("Open Esc -> Options -> AddOns -> Harvester to configure settings.")
end

---@return any
function SettingsUI.GetPanel()
    return state.panel
end

---@return any
function SettingsUI.GetCategoryID()
    return state.categoryID
end

function SettingsUI.ResetForTest()
    state.panel = nil
    state.categoryID = nil
    state.registered = false
end
