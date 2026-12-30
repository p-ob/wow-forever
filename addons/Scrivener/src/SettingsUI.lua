---@type string, ScrivenerNS
local _, ns = ...

---@type ScrivenerSettingsUIModule
---@diagnostic disable-next-line: missing-fields
local SettingsUI = {}
ns.SettingsUI = SettingsUI

local PAD = 16
local CONTENT_WIDTH = 540
local FALLOFF_ORDER = { 0, 90, 30, 7 }

---@type { key: ScrivenerTrailColorKey, label: string }[]
local ROUTE_COLOR_ITEMS = {
    { key = "foot",       label = "On Foot" },
    { key = "taxi",       label = "Flight Path" },
    { key = "mounted",    label = "Mounted" },
    { key = "transport",  label = "Boat / Zeppelin (In-Zone)" },
    { key = "swim",       label = "Swimming" },
    { key = "boatVoyage", label = "Boat Voyage (World Map)" },
    { key = "ghost",      label = "Ghost / Corpse Run" },
    { key = "zepVoyage",  label = "Zeppelin Voyage (World Map)" },
}

local SCOPE_LABELS = {
    session = "Session",
    character = "Character",
    account = "Account",
}

local WINDOW_LABELS = {
    all = "All Time",
    ["30d"] = "30 Days",
    ["7d"] = "7 Days",
    today = "Today",
}

local state = {
    panel = nil,
    categoryID = nil,
    registered = false,
    falloffDirty = false,
}

---@return table?
local function getTheme()
    return _G["POBUI"] and _G["POBUI"].Theme or nil
end

---@return table?
local function getWidgets()
    return _G["POBUI"] and _G["POBUI"].Widgets or nil
end

---@param fs any
local function styleFont(fs)
    if type(fs.SetShadowOffset) == "function" then
        fs:SetShadowOffset(1, -1)
    end
    if type(fs.SetShadowColor) == "function" then
        fs:SetShadowColor(0, 0, 0, 1)
    end
end

---@param r number
---@param g number
---@param b number
---@return string
local function formatHex(r, g, b)
    return string.format("#%02X%02X%02X",
        math.floor(math.max(0, math.min(1, r)) * 255 + 0.5),
        math.floor(math.max(0, math.min(1, g)) * 255 + 0.5),
        math.floor(math.max(0, math.min(1, b)) * 255 + 0.5)
    )
end

---@param parent any
---@param labelText string
---@param onClick fun()
---@return any
local function createCheckbox(parent, labelText, onClick)
    local Theme = getTheme()
    local Widgets = getWidgets()
    local ctrlBg = Theme and Theme.CONTROL_BG or { 0.11, 0.12, 0.16, 0.92 }
    local ctrlHover = Theme and Theme.CONTROL_HOVER or { 0.18, 0.20, 0.26, 0.95 }
    local borderSubtle = Theme and Theme.BORDER_SUBTLE or { 0.28, 0.30, 0.36, 0.85 }

    local btn = CreateFrame("Button", nil, parent)
    btn:SetHeight(22)
    btn:EnableMouse(true)

    local box = CreateFrame("Frame", nil, btn)
    box:SetWidth(14)
    box:SetHeight(14)
    box:SetPoint("LEFT", btn, "LEFT", 0, 0)

    local boxBg = box:CreateTexture(nil, "BACKGROUND")
    boxBg:SetAllPoints(box)
    boxBg:SetColorTexture(ctrlBg[1], ctrlBg[2], ctrlBg[3], ctrlBg[4])
    if Widgets and Widgets.AddBorder then
        Widgets.AddBorder(box, borderSubtle)
    end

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
        boxBg:SetColorTexture(ctrlHover[1], ctrlHover[2], ctrlHover[3], ctrlHover[4])
    end)
    btn:SetScript("OnLeave", function()
        boxBg:SetColorTexture(ctrlBg[1], ctrlBg[2], ctrlBg[3], ctrlBg[4])
    end)
    btn:SetScript("OnClick", function()
        if Widgets and Widgets.PlaySound then
            Widgets.PlaySound("toggle")
        end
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
    local Theme = getTheme()
    local activeCol = Theme and Theme.TEXT_PARCHMENT or { 0.95, 0.92, 0.84 }
    local mutedCol = Theme and Theme.TEXT_MUTED or { 0.62, 0.66, 0.72 }
    if checked then
        btn.fill:Show()
        btn.label:SetTextColor(activeCol[1], activeCol[2], activeCol[3])
    else
        btn.fill:Hide()
        btn.label:SetTextColor(mutedCol[1], mutedCol[2], mutedCol[3])
    end
end

---@param colorKey ScrivenerTrailColorKey
local function openColorPicker(colorKey)
    local picker = _G["ColorPickerFrame"]
    if type(picker) ~= "table" then
        return
    end
    local initR, initG, initB, initA = ns.MapOverlay.GetRouteColor(colorKey)

    local function applyCurrent()
        if type(picker.GetColorRGB) == "function" then
            local r, g, b = picker:GetColorRGB()
            if type(r) == "number" and type(g) == "number" and type(b) == "number" then
                ns.MapOverlay.SetRouteColor(colorKey, r, g, b, initA)
                SettingsUI.Refresh()
            end
        end
    end

    local function restoreInitial()
        ns.MapOverlay.SetRouteColor(colorKey, initR, initG, initB, initA)
        SettingsUI.Refresh()
    end

    if type(picker.SetupColorPickerAndShow) == "function" then
        picker:SetupColorPickerAndShow({
            r = initR,
            g = initG,
            b = initB,
            hasOpacity = false,
            swatchFunc = applyCurrent,
            cancelFunc = restoreInitial,
        })
    else
        picker.hasOpacity = false
        picker.func = applyCurrent
        picker.cancelFunc = function()
            restoreInitial()
        end
        if type(picker.SetColorRGB) == "function" then
            picker:SetColorRGB(initR, initG, initB)
        end
        if type(picker.Show) == "function" then
            picker:Show()
        end
    end
end

---@param parent any
---@param item { key: ScrivenerTrailColorKey, label: string }
---@return any
local function createColorSwatchRow(parent, item)
    local Theme = getTheme()
    local Widgets = getWidgets()
    local ctrlBg = Theme and Theme.CONTROL_BG or { 0.11, 0.12, 0.16, 0.92 }
    local ctrlHover = Theme and Theme.CONTROL_HOVER or { 0.18, 0.20, 0.26, 0.95 }
    local borderSubtle = Theme and Theme.BORDER_SUBTLE or { 0.28, 0.30, 0.36, 0.85 }

    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(260, 24)
    btn:EnableMouse(true)

    local rowBg = btn:CreateTexture(nil, "BACKGROUND")
    rowBg:SetAllPoints(btn)
    rowBg:SetColorTexture(ctrlBg[1], ctrlBg[2], ctrlBg[3], 0.55)

    local swatchBorder = btn:CreateTexture(nil, "BORDER")
    swatchBorder:SetSize(18, 14)
    swatchBorder:SetPoint("LEFT", btn, "LEFT", 6, 0)
    swatchBorder:SetColorTexture(borderSubtle[1], borderSubtle[2], borderSubtle[3], 0.95)

    local swatch = btn:CreateTexture(nil, "ARTWORK")
    swatch:SetSize(16, 12)
    swatch:SetPoint("CENTER", swatchBorder, "CENTER", 0, 0)
    swatch:SetColorTexture(1, 1, 1, 1)
    btn.swatch = swatch

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", swatchBorder, "RIGHT", 8, 0)
    label:SetJustifyH("LEFT")
    styleFont(label)
    label:SetText(item.label)
    btn.label = label

    local hex = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hex:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
    hex:SetJustifyH("RIGHT")
    styleFont(hex)
    hex:SetTextColor(0.66, 0.70, 0.76)
    btn.hex = hex

    btn:SetScript("OnEnter", function()
        rowBg:SetColorTexture(ctrlHover[1], ctrlHover[2], ctrlHover[3], 0.85)
    end)
    btn:SetScript("OnLeave", function()
        rowBg:SetColorTexture(ctrlBg[1], ctrlBg[2], ctrlBg[3], 0.55)
    end)
    btn:SetScript("OnClick", function()
        if Widgets and Widgets.PlaySound then
            Widgets.PlaySound("click")
        end
        openColorPicker(item.key)
    end)

    btn.colorKey = item.key
    return btn
end

---@param parent any
---@param y number
---@param text string
---@return number nextY
local function createSectionHeader(parent, y, text)
    local Widgets = getWidgets()
    if Widgets and Widgets.CreateSectionHeader then
        return Widgets.CreateSectionHeader(parent, y, text, PAD)
    end
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD, -y)
    styleFont(fs)
    fs:SetText(text)
    return y + 24
end

---@param parent any
---@param label string
---@param width number
---@param height number
---@param onClick fun()
---@return any
local function createButton(parent, label, width, height, onClick)
    local Widgets = getWidgets()
    if Widgets and Widgets.CreateStyledButton then
        return Widgets.CreateStyledButton(parent, label, width, height, onClick)
    end
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width, height)
    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
    fs:SetText(label)
    btn._label = fs
    btn:SetScript("OnClick", onClick)
    return btn
end

---@param btn any
---@param text string
local function setButtonLabel(btn, text)
    if not btn then
        return
    end
    if btn._label and type(btn._label.SetText) == "function" then
        btn._label:SetText(text)
    elseif type(btn.SetText) == "function" then
        btn:SetText(text)
    end
end

---@return any
local function buildCanvasPanel()
    if state.panel then
        return state.panel
    end
    if type(CreateFrame) ~= "function" then
        return nil
    end

    local Widgets = getWidgets()
    ---@type any
    local p = CreateFrame("Frame", "ScrivenerOptionsPanel", _G["UIParent"])
    p.name = "Scrivener"

    local title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -16)
    styleFont(title)
    title:SetText("Scrivener")

    local subtitle = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    styleFont(subtitle)
    subtitle:SetTextColor(0.76, 0.78, 0.84)
    subtitle:SetText("Career stats ledger, Deeds, Chronicle, and World Map trails (/scriv).")

    local y = 62

    -- Section 1: General
    y = createSectionHeader(p, y, "General")

    p.minimapCB = createCheckbox(p, "Show Scrivener minimap button", function()
        local nextVal = not (ns.Store.GetSettings().showMinimapButton ~= false)
        if ns.MinimapButton and ns.MinimapButton.SetShown then
            ns.MinimapButton.SetShown(nextVal)
        else
            ns.Store.GetSettings().showMinimapButton = nextVal
        end
        SettingsUI.Refresh()
    end)
    p.minimapCB:SetWidth(CONTENT_WIDTH)
    p.minimapCB:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -y)
    y = y + 24

    p.toastsCB = createCheckbox(p, "Show Deed unlock toast banners", function()
        local s = ns.Store.GetSettings()
        s.showDeedToasts = not (s.showDeedToasts ~= false)
        SettingsUI.Refresh()
    end)
    p.toastsCB:SetWidth(CONTENT_WIDTH)
    p.toastsCB:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -y)
    y = y + 32

    -- Section 2: World Map Trails
    y = createSectionHeader(p, y, "World Map Trails")

    p.mapTrailsCB = createCheckbox(p, "Show travel routes & desire paths on World Map", function()
        local nextVal = not (ns.Store.GetSettings().showMapTrails ~= false)
        if ns.MapOverlay and ns.MapOverlay.SetEnabled then
            ns.MapOverlay.SetEnabled(nextVal)
        else
            ns.Store.GetSettings().showMapTrails = nextVal
        end
        SettingsUI.Refresh()
    end)
    p.mapTrailsCB:SetWidth(CONTENT_WIDTH)
    p.mapTrailsCB:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -y)
    y = y + 24

    p.transitCB = createCheckbox(p, "Show flight paths, boats & zeppelins", function()
        local s = ns.Store.GetSettings()
        local nextVal = not (s.showTransitTrails ~= false)
        s.showTransitTrails = nextVal
        s.includeTaxiTrails = nextVal
        if ns.MapOverlay and ns.MapOverlay.Refresh then
            ns.MapOverlay.Refresh()
        end
        SettingsUI.Refresh()
    end)
    p.transitCB:SetWidth(CONTENT_WIDTH)
    p.transitCB:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -y)
    y = y + 28

    p.scopeBtn = createButton(p, "Scope: Character", 128, 24, function()
        if ns.MapOverlay and ns.MapOverlay.CycleScope then
            ns.MapOverlay.CycleScope()
        end
        SettingsUI.Refresh()
    end)
    p.scopeBtn:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -y)

    p.colorModeBtn = createButton(p, "Paths: Heat", 118, 24, function()
        if ns.MapOverlay and ns.MapOverlay.CycleColorMode then
            ns.MapOverlay.CycleColorMode()
        end
        SettingsUI.Refresh()
    end)
    p.colorModeBtn:SetPoint("LEFT", p.scopeBtn, "RIGHT", 8, 0)

    p.windowBtn = createButton(p, "Window: All Time", 136, 24, function()
        if ns.MapOverlay and ns.MapOverlay.CycleWindow then
            ns.MapOverlay.CycleWindow()
        end
        SettingsUI.Refresh()
    end)
    p.windowBtn:SetPoint("LEFT", p.colorModeBtn, "RIGHT", 8, 0)

    p.falloffBtn = createButton(p, "Falloff: Off", 118, 24, function()
        local s = ns.Store.GetSettings()
        local cur = s.mapTrailFalloffDays or 0
        local nextVal = FALLOFF_ORDER[1]
        for i = 1, #FALLOFF_ORDER do
            if FALLOFF_ORDER[i] == cur then
                nextVal = FALLOFF_ORDER[(i % #FALLOFF_ORDER) + 1]
                break
            end
        end
        s.mapTrailFalloffDays = nextVal
        state.falloffDirty = true
        SettingsUI.Refresh()
    end)
    p.falloffBtn:SetPoint("LEFT", p.windowBtn, "RIGHT", 8, 0)
    y = y + 36

    -- Section 3: Map Route Colors
    y = createSectionHeader(p, y, "Map Route Colors (Click Any Swatch to Customize)")

    p.colorSwatches = {}
    for i = 1, #ROUTE_COLOR_ITEMS do
        local item = ROUTE_COLOR_ITEMS[i]
        local row = createColorSwatchRow(p, item)
        local colIdx = (i - 1) % 2
        local rowIdx = math.floor((i - 1) / 2)
        row:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + colIdx * 272, -(y + rowIdx * 28))
        p.colorSwatches[item.key] = row
    end
    local numRows = math.ceil(#ROUTE_COLOR_ITEMS / 2)
    y = y + numRows * 28 + 12

    -- Section 4: Data & Actions
    y = createSectionHeader(p, y, "Data & Actions")

    p.syncBtn = createButton(p, "Sync from WoW", 122, 24, function()
        if ns.Commands and ns.Commands.Handle then
            ns.Commands.Handle("seed")
        elseif ns.Seeder and ns.Seeder.SeedFromWoW then
            ns.Seeder.SeedFromWoW(true)
            if ns.UI and ns.UI.Refresh then
                ns.UI.Refresh()
            end
        end
    end)
    p.syncBtn:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -y)
    if Widgets and Widgets.AttachTooltip then
        Widgets.AttachTooltip(
            p.syncBtn,
            "Sync Lifetime Stats from WoW",
            "Safely imports completed quests, /played time, PvP Honorable Kills, and Blizzard Statistics into this character's lifetime totals without changing Session stats."
        )
    end

    p.resetColorsBtn = createButton(p, "Reset Route Colors", 136, 24, function()
        if ns.MapOverlay and ns.MapOverlay.ResetRouteColors then
            ns.MapOverlay.ResetRouteColors()
        end
        SettingsUI.Refresh()
        if ns.Commands and ns.Commands.Print then
            ns.Commands.Print("World Map route colors reset to defaults.")
        end
    end)
    p.resetColorsBtn:SetPoint("LEFT", p.syncBtn, "RIGHT", 8, 0)

    p.resetDefaultsBtn = createButton(p, "Reset All Settings", 130, 24, function()
        ns.Store.ResetSettings()
        if ns.MinimapButton and ns.MinimapButton.Refresh then
            ns.MinimapButton.Refresh()
        end
        if ns.MapOverlay and ns.MapOverlay.Refresh then
            ns.MapOverlay.Refresh()
        end
        SettingsUI.Refresh()
        if ns.Commands and ns.Commands.Print then
            ns.Commands.Print("Scrivener settings reset to defaults.")
        end
    end)
    p.resetDefaultsBtn:SetPoint("LEFT", p.resetColorsBtn, "RIGHT", 8, 0)

    p.openLedgerBtn = createButton(p, "Open Ledger", 104, 24, function()
        if ns.UI and ns.UI.Show then
            ns.UI.Show()
        end
    end)
    p.openLedgerBtn:SetPoint("LEFT", p.resetDefaultsBtn, "RIGHT", 8, 0)

    p:SetScript("OnShow", function()
        state.falloffDirty = false
        SettingsUI.Refresh()
    end)
    p:SetScript("OnHide", function()
        if state.falloffDirty then
            state.falloffDirty = false
            local falloff = ns.Store.GetSettings().mapTrailFalloffDays or 0
            if falloff > 0 and ns.Trails and ns.Trails.PruneExpired then
                ns.Trails.PruneExpired()
            end
            if ns.MapOverlay and ns.MapOverlay.Refresh then
                ns.MapOverlay.Refresh()
            end
        end
    end)

    state.panel = p
    return p
end

function SettingsUI.Init()
    if state.registered then
        return
    end
    local panel = buildCanvasPanel()
    if not panel then
        return
    end

    ---@type any
    local settingsApi = _G["Settings"]
    if type(settingsApi) == "table"
        and type(settingsApi.RegisterCanvasLayoutCategory) == "function"
        and type(settingsApi.RegisterAddOnCategory) == "function"
    then
        local ok, category = pcall(settingsApi.RegisterCanvasLayoutCategory, panel, "Scrivener", "Scrivener")
        if ok and category then
            pcall(settingsApi.RegisterAddOnCategory, category)
            if type(category.GetID) == "function" then
                state.categoryID = category:GetID()
            else
                state.categoryID = category.ID
            end
            state.registered = true
        end
    elseif type(_G["InterfaceOptions_AddCategory"]) == "function" then
        pcall(_G["InterfaceOptions_AddCategory"], panel)
        state.registered = true
    end

    SettingsUI.Refresh()
end

function SettingsUI.Refresh()
    local p = state.panel
    if not p then
        return
    end
    local s = ns.Store.GetSettings()
    setCheckboxState(p.minimapCB, s.showMinimapButton ~= false)
    setCheckboxState(p.toastsCB, s.showDeedToasts ~= false)
    setCheckboxState(p.mapTrailsCB, s.showMapTrails ~= false)
    setCheckboxState(p.transitCB, s.showTransitTrails ~= false)

    setButtonLabel(p.scopeBtn, "Scope: " .. (SCOPE_LABELS[s.mapTrailScope or "character"] or "Character"))
    setButtonLabel(p.colorModeBtn, "Paths: " .. ((s.mapTrailColorMode == "class") and "Class" or "Heat"))
    setButtonLabel(p.windowBtn, "Window: " .. (WINDOW_LABELS[s.mapTrailWindow or "all"] or "All Time"))
    local falloff = s.mapTrailFalloffDays or 0
    setButtonLabel(p.falloffBtn, falloff > 0 and string.format("Falloff: %dd", falloff) or "Falloff: Off")

    if type(p.colorSwatches) == "table" and ns.MapOverlay and ns.MapOverlay.GetRouteColor then
        for key, row in pairs(p.colorSwatches) do
            local r, g, b = ns.MapOverlay.GetRouteColor(key)
            if row.swatch then
                row.swatch:SetColorTexture(r, g, b, 1)
            end
            if row.hex then
                row.hex:SetText(formatHex(r, g, b))
            end
        end
    end
end

function SettingsUI.Open()
    if not state.registered then
        SettingsUI.Init()
    end
    ---@type any
    local settingsApi = _G["Settings"]
    if type(settingsApi) == "table" and type(settingsApi.OpenToCategory) == "function" and state.categoryID then
        pcall(settingsApi.OpenToCategory, state.categoryID)
        return
    end
    if type(_G["InterfaceOptionsFrame_OpenToCategory"]) == "function" and state.panel then
        pcall(_G["InterfaceOptionsFrame_OpenToCategory"], state.panel)
        pcall(_G["InterfaceOptionsFrame_OpenToCategory"], state.panel)
    end
end

---@return Frame?
function SettingsUI.GetPanel()
    return state.panel
end
