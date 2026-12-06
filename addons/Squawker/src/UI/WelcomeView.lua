---@type string, SquawkerNS
local _, ns = ...

local Config = ns.Config
local Theme = ns.Theme
local Store = ns.Store
local Widgets = ns.Widgets
local Util = ns.Util

---@class SquawkerWelcomeView
local WelcomeView = {}
ns.UI = ns.UI or {}
ns.UI.WelcomeView = WelcomeView

local WINDOW_WIDTH = 500
local BASE_WINDOW_HEIGHT = 486
local BLIZZ_WARNING_HEIGHT = 30
local TITLE_HEIGHT = 30

local ui = {}
local state = {
    lastBlizzWarningShown = false,
    recommendedApplied = false,
}

---@param parent Frame
---@param yOffset number
---@param title string
---@return number nextY
local function createSectionHeader(parent, yOffset, title)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, -yOffset)
    fs:SetText(title)
    fs:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])

    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, -(yOffset + 15))
    line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -18, -(yOffset + 15))
    line:SetHeight(1)
    Widgets.SetColor(line, Theme.DIVIDER)

    return yOffset + 22
end

---@param parent Frame
---@param yOffset number
---@param label string
---@param tooltipTitle string
---@param tooltipBody string
---@param onToggle fun(checked: boolean)
---@return { button: Button, setChecked: fun(val: boolean), checked: boolean }, number nextY
local function createCheckboxRow(parent, yOffset, label, tooltipTitle, tooltipBody, onToggle)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, -yOffset)
    btn:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -18, -yOffset)
    btn:SetHeight(24)

    local hover = btn:CreateTexture(nil, "BACKGROUND")
    hover:SetAllPoints(btn)
    hover:SetColorTexture(0.75, 0.62, 0.35, 0.10)
    hover:Hide()

    local box = CreateFrame("Frame", nil, btn)
    box:SetSize(14, 14)
    box:SetPoint("LEFT", btn, "LEFT", 2, 0)
    Widgets.StylePanel(box, Theme.CONTROL_BG, Theme.BORDER)

    local check = box:CreateTexture(nil, "OVERLAY")
    check:SetPoint("TOPLEFT", box, "TOPLEFT", 3, -3)
    check:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3)
    Widgets.SetColor(check, Theme.ACCENT)
    check:Hide()

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", box, "RIGHT", 8, 0)
    fs:SetPoint("RIGHT", btn, "RIGHT", -4, 0)
    fs:SetJustifyH("LEFT")
    fs:SetText(label)
    fs:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])

    local ctrl = {
        button = btn,
        checked = false,
        setChecked = function(val)
            check:SetShown(val and true or false)
        end,
    }
    local function setChecked(val)
        ctrl.checked = val and true or false
        check:SetShown(ctrl.checked)
    end
    ctrl.setChecked = setChecked

    btn:SetScript("OnEnter", function()
        hover:Show()
    end)
    btn:SetScript("OnLeave", function()
        hover:Hide()
    end)
    btn:SetScript("OnClick", function()
        Util.PlayUISound("checkbox")
        setChecked(not ctrl.checked)
        onToggle(ctrl.checked)
    end)
    Widgets.AttachTooltip(btn, tooltipTitle, tooltipBody, "ANCHOR_RIGHT")

    return ctrl, yOffset + 26
end

local function updateWindowHeight()
    if not ui.frame then
        return
    end
    local extra = state.lastBlizzWarningShown and BLIZZ_WARNING_HEIGHT or 0
    ui.frame:SetHeight(BASE_WINDOW_HEIGHT + extra)
end

---Applies the recommended setup preset: show minimap button, dock main window to bottom-left,
---hide Blizzard default chat & Damage Meter (while keeping recording), and capture Enter/Slash/Reply keys.
function WelcomeView.ApplyRecommendedSettings()
    if Store.SetMinimapHidden then
        Store.SetMinimapHidden(false)
    end
    if ns.UI and ns.UI.MinimapButton and ns.UI.MinimapButton.Show then
        ns.UI.MinimapButton.Show()
    end

    if Store.SaveChatWindowPosition then
        Store.SaveChatWindowPosition("BOTTOMLEFT", "BOTTOMLEFT", 18, 18)
    end
    if ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.ApplySavedPosition then
        ns.UI.MainWindow.ApplySavedPosition()
    end

    if Store.SetHideBlizzardChat then
        Store.SetHideBlizzardChat(true)
    end
    if ns.Actions and ns.Actions.ApplyBlizzardChatVisibility then
        ns.Actions.ApplyBlizzardChatVisibility()
    end

    if Store.SetHideBlizzardDamageMeter then
        Store.SetHideBlizzardDamageMeter(true)
    end
    if ns.Actions and ns.Actions.ApplyBlizzardDamageMeterVisibility then
        ns.Actions.ApplyBlizzardDamageMeterVisibility()
    end

    if Store.SetChatCaptureEnter then
        Store.SetChatCaptureEnter(true)
    end
    if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.SyncEnterBinding then
        ns.UI.ChatWindow.SyncEnterBinding()
    end

    state.recommendedApplied = true
    WelcomeView.Refresh()
    if ns.UI and ns.UI.SettingsView and ns.UI.SettingsView.Refresh then
        ns.UI.SettingsView.Refresh()
    end
end

---@param targetTab? "chat"|"social"|"analytics"|"settings"
function WelcomeView.Complete(targetTab)
    if Store.SetWelcomeSeen then
        Store.SetWelcomeSeen(true)
    end
    if ui.frame and ui.frame:IsShown() then
        ui.frame:Hide()
    end
    local dest = targetTab or "chat"
    if ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.OpenTab then
        ns.UI.MainWindow.OpenTab(dest)
    elseif ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.Show then
        ns.UI.MainWindow.Show(dest)
    end
end

function WelcomeView.Refresh()
    if not ui.frame then
        return
    end
    if ui.hideBlizzCheck and Store.GetHideBlizzardChat then
        ui.hideBlizzCheck.setChecked(Store.GetHideBlizzardChat())
    end
    if ui.captureEnterCheck and Store.GetChatCaptureEnter then
        ui.captureEnterCheck.setChecked(Store.GetChatCaptureEnter())
    end
    if ui.hideBlizzDamageMeterCheck and Store.GetHideBlizzardDamageMeter then
        ui.hideBlizzDamageMeterCheck.setChecked(Store.GetHideBlizzardDamageMeter())
    end
    if ui.recommendedBtn and ui.recommendedBtn._label then
        if state.recommendedApplied then
            ui.recommendedBtn._label:SetText("|cff4cd964Recommended Settings Applied|r")
        else
            ui.recommendedBtn._label:SetText("|cffffd100Use Recommended Settings|r")
        end
    end

    local showBlizzWarning = false
    if ui.blizzRow and ui.blizzChatStatus then
        local audit = ns.Actions and ns.Actions.AuditBlizzardChatConfig and ns.Actions.AuditBlizzardChatConfig() or nil
        if audit and audit.hasIssues then
            showBlizzWarning = true
            ui.blizzRow._auditSummary = audit.summary
            ui.blizzChatStatus:SetText("|cffffaa33!|r " .. (audit.summary or "Blizzard chat settings need attention"))
            ui.blizzRow:Show()
            if ui.blizzChatFixBtn then
                ui.blizzChatFixBtn:Show()
            end
        else
            ui.blizzRow._auditSummary = nil
            ui.blizzRow:Hide()
            if ui.blizzChatFixBtn then
                ui.blizzChatFixBtn:Hide()
            end
        end
    end

    if ui.lowerContent and ui.lowerContentBaseY and state.lastBlizzWarningShown ~= showBlizzWarning then
        state.lastBlizzWarningShown = showBlizzWarning
        local extra = showBlizzWarning and BLIZZ_WARNING_HEIGHT or 0
        ui.lowerContent:ClearAllPoints()
        ui.lowerContent:SetPoint("TOPLEFT", ui.body, "TOPLEFT", 0, -(ui.lowerContentBaseY + extra))
        ui.lowerContent:SetPoint("BOTTOMRIGHT", ui.body, "BOTTOMRIGHT", 0, 0)
        updateWindowHeight()
    end
end

local function buildFrame()
    if ui.frame then
        return
    end

    local frame = Widgets.CreateWowFrame("SquawkerWelcomeFrame", UIParent, Theme.BORDER_GOLD)
    frame:SetSize(WINDOW_WIDTH, BASE_WINDOW_HEIGHT)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(24)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
    end)
    frame:Hide()
    frame:SetScript("OnHide", function()
        if UIParent and UIParent.IsShown and not UIParent:IsShown() then
            return
        end
        if Store.SetWelcomeSeen then
            Store.SetWelcomeSeen(true)
        end
    end)
    Widgets.RegisterEscClosable("SquawkerWelcomeFrame")
    ui.frame = frame

    -- Title bar
    local titleBar = CreateFrame("Frame", nil, frame)
    titleBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -6)
    titleBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -6)
    titleBar:SetHeight(TITLE_HEIGHT)
    Widgets.StylePanel(titleBar, Theme.HEADER_BG, Theme.BORDER_SUBTLE)

    local brandIcon = titleBar:CreateTexture(nil, "ARTWORK")
    brandIcon:SetSize(18, 18)
    brandIcon:SetPoint("LEFT", titleBar, "LEFT", 8, 0)
    brandIcon:SetTexture(Config.ICON_PATH)
    brandIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local barTitle = titleBar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    barTitle:SetPoint("LEFT", brandIcon, "RIGHT", 6, 0)
    barTitle:SetText("Squawker — Quick Setup")
    barTitle:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])

    local closeBtn = Widgets.CreateCloseButton(titleBar, function()
        WelcomeView.Complete("chat")
    end)
    closeBtn:SetPoint("RIGHT", titleBar, "RIGHT", -4, 0)
    Widgets.AttachTooltip(closeBtn, "Close Welcome", "Dismisses Welcome and opens Squawker.")

    -- Body container
    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -(TITLE_HEIGHT + 10))
    body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 10)
    ui.body = body

    local y = 8

    -- Intro header
    local header = CreateFrame("Frame", nil, body)
    header:SetPoint("TOPLEFT", body, "TOPLEFT", 18, -y)
    header:SetPoint("TOPRIGHT", body, "TOPRIGHT", -18, -y)
    header:SetHeight(44)

    local icon = header:CreateTexture(nil, "ARTWORK")
    icon:SetSize(38, 38)
    icon:SetPoint("LEFT", header, "LEFT", 0, 0)
    icon:SetTexture(Config.ICON_PATH)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -1)
    title:SetPoint("RIGHT", header, "RIGHT", 0, 0)
    title:SetJustifyH("LEFT")
    title:SetText("Welcome to Squawker")
    title:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])

    local subtitle = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    subtitle:SetPoint("RIGHT", header, "RIGHT", 0, 0)
    subtitle:SetJustifyH("LEFT")
    subtitle:SetText("Modern two-pane chat, Social hub (Friends & Guild), Party tools, and Analytics.")
    subtitle:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])

    y = y + 54

    -- Section 1: Quick Setup
    y = createSectionHeader(body, y, "QUICK SETUP")

    local recBtn = Widgets.CreateActionButton(body, "|cffffd100Use Recommended Settings|r", function()
        WelcomeView.ApplyRecommendedSettings()
    end)
    recBtn:SetPoint("TOPLEFT", body, "TOPLEFT", 18, -y)
    recBtn:SetPoint("TOPRIGHT", body, "TOPRIGHT", -18, -y)
    recBtn:SetHeight(26)
    Widgets.StylePanel(recBtn, Theme.TAB_ACTIVE, Theme.BORDER_GOLD)
    Widgets.AttachTooltip(
        recBtn,
        "Apply Recommended Settings",
        "Shows the minimap button, docks Squawker to the bottom-left corner, enables Enter / Slash / Reply capture, and hides Blizzard's default chat frame & Damage Meter (while keeping combat recording active)."
    )
    ui.recommendedBtn = recBtn
    y = y + 34

    ui.hideBlizzCheck, y = createCheckboxRow(
        body,
        y,
        "Hide Blizzard default chat frame",
        "Hide Blizzard Chat Frame",
        "Makes WoW's default chat frames invisible and click-through while keeping all chat channels subscribed for Squawker.",
        function(checked)
            Store.SetHideBlizzardChat(checked)
            if ns.Actions and ns.Actions.ApplyBlizzardChatVisibility then
                ns.Actions.ApplyBlizzardChatVisibility()
            end
        end
    )

    ui.captureEnterCheck, y = createCheckboxRow(
        body,
        y,
        "Capture Enter, / & Reply keys for Squawker",
        "Capture Chat Keys",
        "Pressing Enter expands Squawker and focuses the compose box; / starts a slash command; your WoW Reply key jumps to your last incoming DM.",
        function(checked)
            Store.SetChatCaptureEnter(checked)
            if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.SyncEnterBinding then
                ns.UI.ChatWindow.SyncEnterBinding()
            end
        end
    )

    ui.hideBlizzDamageMeterCheck, y = createCheckboxRow(
        body,
        y,
        "Hide Blizzard Damage Meter (keep recording)",
        "Hide Blizzard Damage Meter",
        "Keeps WoW's built-in Damage Meter recording for Squawker Party Stats & MVP Awards while hiding Blizzard's on-screen widget.",
        function(checked)
            Store.SetHideBlizzardDamageMeter(checked)
            if ns.Actions and ns.Actions.ApplyBlizzardDamageMeterVisibility then
                ns.Actions.ApplyBlizzardDamageMeterVisibility()
            end
        end
    )

    local blizzRow = CreateFrame("Frame", nil, body)
    blizzRow:SetPoint("TOPLEFT", body, "TOPLEFT", 18, -y)
    blizzRow:SetPoint("TOPRIGHT", body, "TOPRIGHT", -18, -y)
    blizzRow:SetHeight(24)
    blizzRow:EnableMouse(true)
    blizzRow:Hide()
    Widgets.AttachTooltip(
        blizzRow,
        "Blizzard General Chat Warning",
        function()
            return blizzRow._auditSummary
        end,
        "ANCHOR_RIGHT"
    )
    ui.blizzRow = blizzRow

    ui.blizzChatFixBtn = Widgets.CreateActionButton(blizzRow, "Fix", function()
        if ns.Actions and ns.Actions.FixBlizzardChatConfig then
            ns.Actions.FixBlizzardChatConfig()
            WelcomeView.Refresh()
        end
    end)
    ui.blizzChatFixBtn:SetSize(44, 20)
    ui.blizzChatFixBtn:SetPoint("RIGHT", blizzRow, "RIGHT", 0, 0)
    ui.blizzChatFixBtn:Hide()
    Widgets.AttachTooltip(
        ui.blizzChatFixBtn,
        "Restore Blizzard Chat Config",
        "Re-enables missing channels & message types on Blizzard's General tab so Squawker receives everything."
    )

    ui.blizzChatStatus = blizzRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.blizzChatStatus:SetPoint("LEFT", blizzRow, "LEFT", 2, 0)
    ui.blizzChatStatus:SetPoint("RIGHT", ui.blizzChatFixBtn, "LEFT", -6, 0)
    ui.blizzChatStatus:SetJustifyH("LEFT")
    ui.blizzChatStatus:SetWordWrap(false)

    -- Lower container shifts down dynamically when the Blizzard chat warning row is shown
    local lowerContent = CreateFrame("Frame", nil, body)
    lowerContent:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -y)
    lowerContent:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
    ui.lowerContent = lowerContent
    ui.lowerContentBaseY = y

    local ly = 8

    -- Section 2: Quick Tips
    ly = createSectionHeader(lowerContent, ly, "QUICK TIPS")

    local tipsBox = CreateFrame("Frame", nil, lowerContent)
    tipsBox:SetPoint("TOPLEFT", lowerContent, "TOPLEFT", 18, -ly)
    tipsBox:SetPoint("TOPRIGHT", lowerContent, "TOPRIGHT", -18, -ly)
    Widgets.StylePanel(tipsBox, Theme.ROW_BG, Theme.BORDER_SUBTLE)

    local tips = {
        "|cffffd100•|r  Type |cffffd100/squawk|r or click the |cffffd100Minimap button|r to toggle Squawker (Shift-click for Analytics, Right-click to minimize).",
        "|cffffd100•|r  Press |cffffd100Esc|r, click |cffffd100-|r, or double-click the title bar to minimize downward to the bottom edge.",
        "|cffffd100•|r  Use the top tabs for |cffffd100Chat|r, |cffffd100Social|r, |cffffd100Analytics|r, and the |cffffd100gear icon|r for full Settings.",
        "|cffffd100•|r  Optional keybindings are available under WoW's |cffffd100Keybindings -> Squawker|r menu.",
    }

    local tipY = 10
    for i = 1, #tips do
        local line = tipsBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        line:SetPoint("TOPLEFT", tipsBox, "TOPLEFT", 10, -tipY)
        line:SetPoint("TOPRIGHT", tipsBox, "TOPRIGHT", -10, -tipY)
        line:SetJustifyH("LEFT")
        line:SetWordWrap(true)
        line:SetText(tips[i])
        line:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
        tipY = tipY + 28
    end
    local tipsHeight = tipY + 4
    tipsBox:SetHeight(tipsHeight)
    ly = ly + tipsHeight + 14

    -- Bottom CTA row
    local startBtn = Widgets.CreateActionButton(lowerContent, "Get Started", function()
        WelcomeView.Complete("chat")
    end)
    startBtn:SetPoint("TOPLEFT", lowerContent, "TOPLEFT", 18, -ly)
    startBtn:SetSize(316, 28)
    Widgets.StylePanel(startBtn, Theme.TAB_ACTIVE, Theme.BORDER_GOLD)
    if startBtn._label then
        startBtn._label:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    end
    ui.startBtn = startBtn

    local settingsBtn = Widgets.CreateActionButton(lowerContent, "Open Settings", function()
        WelcomeView.Complete("settings")
    end)
    settingsBtn:SetPoint("TOPRIGHT", lowerContent, "TOPRIGHT", -18, -ly)
    settingsBtn:SetSize(128, 28)
    ui.settingsBtn = settingsBtn

    updateWindowHeight()
end

function WelcomeView.Show()
    buildFrame()
    state.recommendedApplied = false
    WelcomeView.Refresh()
    ui.frame:ClearAllPoints()
    ui.frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    ui.frame:Show()
    Util.PlayUISound("open")
end

function WelcomeView.Hide()
    if ui.frame and ui.frame:IsShown() then
        ui.frame:Hide()
    end
end

---@return boolean
function WelcomeView.IsShown()
    return (ui.frame and ui.frame:IsShown()) and true or false
end

function WelcomeView.Init()
    buildFrame()
end
