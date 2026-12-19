---@type string, CommanderNS
local _, ns = ...

local Safe = POBCore.Safe
local Theme = _G["POBUI"].Theme
local Widgets = _G["POBUI"].Widgets

---@class CommanderSettingsUI
local SettingsUI = {}
ns.SettingsUI = SettingsUI

local PAD = 16
local CONTENT_WIDTH = 520

local ROLE_OPTIONS = {
    { value = "auto", label = "Auto" },
    { value = "tank", label = "Tank" },
    { value = "healer", label = "Healer" },
    { value = "dps", label = "DPS" },
}

local TOGGLE_OPTIONS = {
    { key = "hideOutOfCombat", label = "Hide out of combat" },
    { key = "soundAlerts", label = "Sound alerts" },
    { key = "showWatchdog", label = "Buff / stance watchdog" },
    { key = "showPackStrip", label = "Pack aggro strip" },
    { key = "showGroupWatch", label = "Group Watch (Healer/Tank)" },
    { key = "showDispelWatch", label = "Dispel Watch (Healer)" },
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

---@param kind "healer"|"tank"
local function pinCurrentTarget(kind)
    local targetName = (Safe.TryBool(_G.UnitExists, "target") == true and Safe.TryBool(_G.UnitIsFriend, "player", "target") ~= false)
        and ns.Util.SafeUnitName("target") or nil
    if not targetName then
        ns.Util.PrintMessage("Target a friendly " .. kind .. " first to pin them.")
        return
    end
    if kind == "healer" then
        ns.Store.SetPinnedHealer(targetName)
        ns.Util.PrintMessage("Pinned healer: " .. targetName .. ".")
    else
        ns.Store.SetPinnedTank(targetName)
        ns.Util.PrintMessage("Pinned tank: " .. targetName .. ".")
    end
    ns.UI.Refresh()
    SettingsUI.Refresh()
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

---@param role CommanderEffectiveRole
---@return string
local function formatRoleLabel(role)
    if role == "tank" then
        return "Tank"
    elseif role == "healer" then
        return "Healer"
    end
    return "DPS"
end

---@return any
local function buildCanvasPanel()
    if state.panel then
        return state.panel
    end

    ---@type any
    local p = CreateFrame("Frame", "CommanderOptionsPanel", _G.UIParent)
    p.name = "Commander"

    local title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -16)
    styleFont(title)
    title:SetText("Commander")

    local subtitle = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    styleFont(subtitle)
    subtitle:SetText("Role-aware combat HUD for Tanks, Healers, and DPS (/commander or /cmd).")

    local y = 66

    -- Section 1: Character (Per-Character)
    y = Widgets.CreateSectionHeader(p, y, "Character (Per-Character)", PAD)

    local roleLabel = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    roleLabel:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -y)
    styleFont(roleLabel)
    roleLabel:SetText("Combat Role:")

    local activeRoleText = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    activeRoleText:SetPoint("LEFT", roleLabel, "RIGHT", 10, 0)
    styleFont(activeRoleText)
    p.activeRoleText = activeRoleText
    y = y + 20

    p.roleButtons = {}
    local roleBtnWidth = 96
    for i = 1, #ROLE_OPTIONS do
        local opt = ROLE_OPTIONS[i]
        local btn = Widgets.CreateStyledButton(p, opt.label, roleBtnWidth, 24, function()
            ns.Store.SetRoleSetting(opt.value)
            ns.UI.Refresh()
            SettingsUI.Refresh()
        end)
        btn:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + ((i - 1) * (roleBtnWidth + 8)), -y)
        p.roleButtons[i] = btn
    end
    y = y + 34

    -- Pinned Healer row
    local healerPinText = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    healerPinText:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -(y + 4))
    healerPinText:SetWidth(230)
    healerPinText:SetJustifyH("LEFT")
    styleFont(healerPinText)
    p.healerPinText = healerPinText

    local pinHealerBtn = Widgets.CreateStyledButton(p, "Pin Target", 88, 22, function()
        pinCurrentTarget("healer")
    end)
    pinHealerBtn:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + 240, -y)
    p.pinHealerBtn = pinHealerBtn

    local clearHealerBtn = Widgets.CreateStyledButton(p, "Clear", 60, 22, function()
        ns.Store.SetPinnedHealer(nil)
        ns.UI.Refresh()
        SettingsUI.Refresh()
    end)
    clearHealerBtn:SetPoint("LEFT", pinHealerBtn, "RIGHT", 8, 0)
    p.clearHealerBtn = clearHealerBtn
    y = y + 28

    -- Pinned Tank row
    local tankPinText = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tankPinText:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -(y + 4))
    tankPinText:SetWidth(230)
    tankPinText:SetJustifyH("LEFT")
    styleFont(tankPinText)
    p.tankPinText = tankPinText

    local pinTankBtn = Widgets.CreateStyledButton(p, "Pin Target", 88, 22, function()
        pinCurrentTarget("tank")
    end)
    pinTankBtn:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + 240, -y)
    p.pinTankBtn = pinTankBtn

    local clearTankBtn = Widgets.CreateStyledButton(p, "Clear", 60, 22, function()
        ns.Store.SetPinnedTank(nil)
        ns.UI.Refresh()
        SettingsUI.Refresh()
    end)
    clearTankBtn:SetPoint("LEFT", pinTankBtn, "RIGHT", 8, 0)
    p.clearTankBtn = clearTankBtn
    y = y + 36

    -- Section 2: HUD Strips & Alerts (Account-Wide)
    y = Widgets.CreateSectionHeader(p, y, "HUD Strips & Alerts (Account-Wide)", PAD)

    p.toggles = {}
    local colWidth = math.floor(CONTENT_WIDTH / 2)
    for i = 1, #TOGGLE_OPTIONS do
        local opt = TOGGLE_OPTIONS[i]
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        local cb = createCheckbox(p, opt.label, function()
            local db = ns.Store.GetDB()
            db[opt.key] = not db[opt.key]
            ns.UI.Refresh()
            SettingsUI.Refresh()
        end)
        cb:SetWidth(colWidth - 10)
        cb:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + (col * colWidth), -(y + (row * 26)))
        cb.dbKey = opt.key
        p.toggles[opt.key] = cb
    end
    y = y + (math.ceil(#TOGGLE_OPTIONS / 2) * 26) + 12

    -- Section 3: Layout & Preview
    y = Widgets.CreateSectionHeader(p, y, "Layout & Preview", PAD)

    -- Scale stepper
    local scaleLabel = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    scaleLabel:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -(y + 4))
    styleFont(scaleLabel)
    scaleLabel:SetText("HUD Scale:")

    local scaleMinusBtn = Widgets.CreateStyledButton(p, "-", 26, 22, function()
        local db = ns.Store.GetDB()
        db.scale = math.max(0.5, math.floor(((db.scale or 1.0) - 0.05) * 100 + 0.5) / 100)
        ns.UI.Refresh()
        SettingsUI.Refresh()
    end)
    scaleMinusBtn:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + 140, -y)
    p.scaleMinusBtn = scaleMinusBtn

    local scaleValText = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    scaleValText:SetPoint("LEFT", scaleMinusBtn, "RIGHT", 6, 0)
    scaleValText:SetWidth(52)
    scaleValText:SetJustifyH("CENTER")
    styleFont(scaleValText)
    p.scaleValText = scaleValText

    local scalePlusBtn = Widgets.CreateStyledButton(p, "+", 26, 22, function()
        local db = ns.Store.GetDB()
        db.scale = math.min(2.0, math.floor(((db.scale or 1.0) + 0.05) * 100 + 0.5) / 100)
        ns.UI.Refresh()
        SettingsUI.Refresh()
    end)
    scalePlusBtn:SetPoint("LEFT", scaleValText, "RIGHT", 6, 0)
    p.scalePlusBtn = scalePlusBtn
    y = y + 28

    -- Max threat rows stepper
    local rowsLabel = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rowsLabel:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -(y + 4))
    styleFont(rowsLabel)
    rowsLabel:SetText("Max Threat Rows:")

    local rowsMinusBtn = Widgets.CreateStyledButton(p, "-", 26, 22, function()
        local db = ns.Store.GetDB()
        db.maxRows = math.max(1, (db.maxRows or 5) - 1)
        ns.UI.Refresh()
        SettingsUI.Refresh()
    end)
    rowsMinusBtn:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + 140, -y)
    p.rowsMinusBtn = rowsMinusBtn

    local rowsValText = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rowsValText:SetPoint("LEFT", rowsMinusBtn, "RIGHT", 6, 0)
    rowsValText:SetWidth(52)
    rowsValText:SetJustifyH("CENTER")
    styleFont(rowsValText)
    p.rowsValText = rowsValText

    local rowsPlusBtn = Widgets.CreateStyledButton(p, "+", 26, 22, function()
        local db = ns.Store.GetDB()
        db.maxRows = math.min(12, (db.maxRows or 5) + 1)
        ns.UI.Refresh()
        SettingsUI.Refresh()
    end)
    rowsPlusBtn:SetPoint("LEFT", rowsValText, "RIGHT", 6, 0)
    p.rowsPlusBtn = rowsPlusBtn
    y = y + 36

    -- Action buttons
    local previewBtn = Widgets.CreateStyledButton(p, "Preview: Off", 122, 24, function()
        ns.UI.CycleTestMode()
        SettingsUI.Refresh()
    end)
    previewBtn:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -y)
    p.previewBtn = previewBtn

    local lockBtn = Widgets.CreateStyledButton(p, "Lock HUD", 96, 24, function()
        ns.UI.SetLocked(not ns.Store.GetDB().locked)
        SettingsUI.Refresh()
    end)
    lockBtn:SetPoint("LEFT", previewBtn, "RIGHT", 8, 0)
    p.lockBtn = lockBtn

    local toggleHudBtn = Widgets.CreateStyledButton(p, "Toggle HUD", 96, 24, function()
        ns.UI.ToggleVisible()
        SettingsUI.Refresh()
    end)
    toggleHudBtn:SetPoint("LEFT", lockBtn, "RIGHT", 8, 0)
    p.toggleHudBtn = toggleHudBtn

    local resetBtn = Widgets.CreateStyledButton(p, "Reset All", 84, 24, function()
        ns.Store.Reset()
        ns.UI.SetTestMode("off")
        ns.UI.ResetPosition()
        ns.UI.SetLocked(false)
        ns.UI.Refresh()
        SettingsUI.Refresh()
        ns.Util.PrintMessage("Settings and position reset.")
    end)
    resetBtn:SetPoint("LEFT", toggleHudBtn, "RIGHT", 8, 0)
    p.resetBtn = resetBtn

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
        local ok, category = pcall(settingsApi.RegisterCanvasLayoutCategory, panel, "Commander", "Commander")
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
    local roleSetting = ns.Store.GetRoleSetting()
    local effectiveRole = ns.Threat.GetEffectiveRole()

    p.activeRoleText:SetText("(Active: " .. formatRoleLabel(effectiveRole) .. ")")

    for i = 1, #p.roleButtons do
        local btn = p.roleButtons[i]
        Widgets.SetTabActive(btn, ROLE_OPTIONS[i].value == roleSetting)
    end

    local pinnedHealer = ns.Store.GetPinnedHealer()
    p.healerPinText:SetText("Pinned Healer: " .. (pinnedHealer and ("|cffffffff" .. pinnedHealer .. "|r") or "|cffada085Auto|r"))
    Widgets.SetActionButtonEnabled(p.clearHealerBtn, pinnedHealer ~= nil)

    local pinnedTank = ns.Store.GetPinnedTank()
    p.tankPinText:SetText("Pinned Tank: " .. (pinnedTank and ("|cffffffff" .. pinnedTank .. "|r") or "|cffada085Auto|r"))
    Widgets.SetActionButtonEnabled(p.clearTankBtn, pinnedTank ~= nil)

    for i = 1, #TOGGLE_OPTIONS do
        local key = TOGGLE_OPTIONS[i].key
        setCheckboxState(p.toggles[key], db[key] == true)
    end

    p.scaleValText:SetText(string.format("%.2fx", db.scale or 1.0))
    p.rowsValText:SetText(tostring(db.maxRows or 5))

    local mode = ns.UI.GetTestMode()
    local modeLabel = mode == "detailed" and "Detailed" or (mode == "coarse" and "Coarse" or "Off")
    if p.previewBtn._label then
        p.previewBtn._label:SetText("Preview: " .. modeLabel)
    end
    if p.lockBtn._label then
        p.lockBtn._label:SetText(db.locked and "Unlock HUD" or "Lock HUD")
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
    ns.Util.PrintMessage("Open Esc -> Options -> AddOns -> Commander to configure settings.")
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
