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

local WINDOW_WIDTH = 480
local BASE_WINDOW_HEIGHT = 314
local BLIZZ_WARNING_HEIGHT = 30
local TITLE_HEIGHT = 30

local ui = {}
local state = {
    lastBlizzWarningShown = false,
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
---@param label string
---@param isPrimary boolean
---@param onClick fun()
---@return SquawkerStyledButton
local function createDialogButton(parent, label, isPrimary, onClick)
    local btn = CreateFrame("Button", nil, parent) --[[@as SquawkerStyledButton]]
    btn:SetHeight(28)
    local normalBg = isPrimary and Theme.TAB_ACTIVE or Theme.CONTROL_BG
    local hoverBg = isPrimary and { 0.34, 0.16, 0.10, 0.98 } or Theme.CONTROL_HOVER
    local border = isPrimary and Theme.BORDER_GOLD or Theme.BORDER
    Widgets.StylePanel(btn, normalBg, border)

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
    fs:SetText(label)
    if isPrimary then
        fs:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    else
        fs:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
    end
    btn._label = fs

    btn:SetScript("OnEnter", function(self)
        Widgets.SetColor(self._bg, hoverBg)
    end)
    btn:SetScript("OnLeave", function(self)
        Widgets.SetColor(self._bg, normalBg)
    end)
    btn:SetScript("OnClick", function()
        Util.PlayUISound("click")
        onClick()
    end)
    return btn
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

    local layout = ns.Layout
    local minW = (layout and layout.MIN_CHAT_WIDTH) or 420
    local minH = (layout and layout.MIN_CHAT_HEIGHT) or 280
    local maxW = (layout and layout.MAX_CHAT_WIDTH) or 900
    local maxH = (layout and layout.MAX_CHAT_HEIGHT) or 800
    local recW = 640
    local recH = 420
    if UIParent and UIParent.GetWidth and UIParent.GetHeight then
        local sw = UIParent:GetWidth() or 0
        local sh = UIParent:GetHeight() or 0
        if sw > 0 then
            recW = math.max(minW, math.min(math.min(740, maxW), math.floor(sw * 0.34)))
        end
        if sh > 0 then
            recH = math.max(minH, math.min(math.min(460, maxH), math.floor(sh * 0.42)))
        end
    end
    local actionBar = _G["MainActionBar"] or _G["MainMenuBar"]
    if actionBar and actionBar.GetLeft then
        local okLeft, barLeft = pcall(actionBar.GetLeft, actionBar)
        if okLeft and type(barLeft) == "number" and barLeft > (minW + 84) then
            recW = math.max(minW, math.min(math.min(720, maxW), math.floor(barLeft - 84)))
        end
    end

    if Store.SaveChatWindowSize then
        Store.SaveChatWindowSize(recW, recH)
    end
    if Store.SaveChatWindowPosition then
        Store.SaveChatWindowPosition("BOTTOMLEFT", "BOTTOMLEFT", 0, 0)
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

    if ns.Actions and ns.Actions.FixBlizzardChatConfig then
        ns.Actions.FixBlizzardChatConfig()
    end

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
    barTitle:SetText("Welcome to Squawker")
    barTitle:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])

    local closeBtn = Widgets.CreateCloseButton(titleBar, function()
        WelcomeView.Complete("chat")
    end)
    closeBtn:SetPoint("RIGHT", titleBar, "RIGHT", -4, 0)
    Widgets.AttachTooltip(closeBtn, "Dismiss Welcome", "Closes Welcome and opens Squawker.")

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

    -- Optional Blizzard General Chat warning row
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

    local ly = 4

    -- Quick Tips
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
    ly = ly + tipsHeight + 16

    -- Bottom action row: anchored flush to the bottom of the dialog
    local recBtn = createDialogButton(body, "Use Recommended Settings", true, function()
        WelcomeView.ApplyRecommendedSettings()
        WelcomeView.Complete("chat")
    end)
    recBtn:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 18, 6)
    recBtn:SetWidth(292)
    Widgets.AttachTooltip(
        recBtn,
        "Use Recommended Settings",
        "Shows the minimap button, docks Squawker to the bottom-left corner, hides Blizzard's default chat frame & Damage Meter (while keeping combat recording), and enables Enter / Slash / Reply capture."
    )
    ui.recommendedBtn = recBtn

    local dismissBtn = createDialogButton(body, "Dismiss", false, function()
        WelcomeView.Complete("chat")
    end)
    dismissBtn:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -18, 6)
    dismissBtn:SetWidth(130)
    Widgets.AttachTooltip(dismissBtn, "Dismiss", "Keep current settings and open Squawker.")
    ui.dismissBtn = dismissBtn

    updateWindowHeight()
end

function WelcomeView.Show()
    buildFrame()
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
