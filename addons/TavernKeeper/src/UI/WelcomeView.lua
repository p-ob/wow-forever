---@type string, TavernKeeperNS
local _, ns = ...

local Config = ns.Config
local Theme = ns.Theme
local Util = ns.Util
local Store = ns.Store
local Widgets = ns.Widgets

ns.UI = ns.UI or {}
---@class TavernKeeperWelcomeView
local WelcomeView = {}
ns.UI.WelcomeView = WelcomeView

local MAX_CONTENT_WIDTH = 460
local BOTTOM_PADDING = 14
local BLIZZ_WARNING_HEIGHT = 28

local ui = {}
local state = {
    baseContentHeight = 0,
    contentHeight = 0,
    lastBlizzWarningShown = nil,
}

---@param parent Frame
---@param yOffset number
---@param text string
---@return number nextY
local function createSectionHeader(parent, yOffset, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, -yOffset)
    fs:SetText(text)
    fs:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])

    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, -(yOffset + 14))
    line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -14, -(yOffset + 14))
    line:SetHeight(1)
    Widgets.SetColor(line, Theme.BORDER_SUBTLE)

    return yOffset + 22
end

---@param parent Frame
---@param yOffset number
---@param label string
---@param tooltipTitle string
---@param tooltipBody string
---@param onToggle fun(checked: boolean)
---@return table rowCtrl, number nextY
local function createCheckboxRow(parent, yOffset, label, tooltipTitle, tooltipBody, onToggle)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, -yOffset)
    btn:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -14, -yOffset)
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

    btn:SetScript("OnEnter", function()
        hover:Show()
    end)
    btn:SetScript("OnLeave", function()
        hover:Hide()
    end)
    btn:SetScript("OnClick", function()
        Util.PlayUISound("click")
        ctrl.checked = not ctrl.checked
        ctrl.setChecked(ctrl.checked)
        onToggle(ctrl.checked)
    end)

    Widgets.AttachTooltip(btn, tooltipTitle, tooltipBody, "ANCHOR_RIGHT")
    return ctrl, yOffset + 26
end

local function updateScrollLayout()
    if not ui.scrollFrame or not ui.scrollChild or not ui.content then
        return
    end
    local viewW = math.max(240, ui.scrollFrame:GetWidth() or MAX_CONTENT_WIDTH)
    local viewH = math.max(120, ui.scrollFrame:GetHeight() or 300)
    local contentW = math.min(MAX_CONTENT_WIDTH, viewW)
    local contentH = math.max(state.contentHeight, viewH)

    ui.scrollChild:SetSize(viewW, contentH)
    ui.content:SetSize(contentW, contentH)

    if ui.startBtn and ui.settingsBtn then
        local availW = math.max(200, contentW - 28 - 8)
        local settingsW = math.min(130, math.max(96, math.floor(availW * 0.34)))
        local startW = math.max(100, availW - settingsW)
        ui.startBtn:SetWidth(startW)
        ui.settingsBtn:SetWidth(settingsW)
    end

    local maxScroll = math.max(0, state.contentHeight - viewH)
    local cur = math.max(0, math.min(maxScroll, ui.scrollFrame:GetVerticalScroll() or 0))
    ui.scrollFrame:SetVerticalScroll(cur)
    if ui.scrollTrack then
        Widgets.UpdateScrollbar(ui.scrollTrack, viewH, state.contentHeight, cur)
    end
end

---@param targetTab? "chat"|"social"|"analytics"|"settings"
function WelcomeView.Complete(targetTab)
    if Store.SetWelcomeSeen then
        Store.SetWelcomeSeen(true)
    end
    if Store.SetChatWindowShown then
        Store.SetChatWindowShown(true)
    end
    local dest = targetTab or "chat"
    if ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.SetTab then
        ns.UI.MainWindow.SetTab(dest)
    end
end

function WelcomeView.Refresh()
    if not ui.parentPane then
        return
    end
    if ui.hideBlizzCheck then
        ui.hideBlizzCheck.checked = Store.GetHideBlizzardChat()
        ui.hideBlizzCheck.setChecked(ui.hideBlizzCheck.checked)
    end
    if ui.captureEnterCheck then
        ui.captureEnterCheck.checked = Store.GetChatCaptureEnter()
        ui.captureEnterCheck.setChecked(ui.captureEnterCheck.checked)
    end
    if ui.hideBlizzDamageMeterCheck then
        ui.hideBlizzDamageMeterCheck.checked = Store.GetHideBlizzardDamageMeter()
        ui.hideBlizzDamageMeterCheck.setChecked(ui.hideBlizzDamageMeterCheck.checked)
    end

    local showBlizzWarning = false
    if ui.blizzRow and ui.blizzChatStatus and ns.Actions and ns.Actions.AuditBlizzardChatConfig then
        local audit = ns.Actions.AuditBlizzardChatConfig()
        if audit.hasIssues then
            showBlizzWarning = true
            ui.blizzChatStatus:SetText("|cffffb84d! " .. audit.summary .. "|r")
            ui.blizzRow._auditSummary = audit.summary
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

    if ui.lowerContent and ui.lowerContentBaseY and ui.content and state.lastBlizzWarningShown ~= showBlizzWarning then
        state.lastBlizzWarningShown = showBlizzWarning
        local extra = showBlizzWarning and BLIZZ_WARNING_HEIGHT or 0
        ui.lowerContent:ClearAllPoints()
        ui.lowerContent:SetPoint("TOPLEFT", ui.content, "TOPLEFT", 0, -(ui.lowerContentBaseY + extra))
        ui.lowerContent:SetPoint("BOTTOMRIGHT", ui.content, "BOTTOMRIGHT", 0, 0)
        state.contentHeight = state.baseContentHeight + extra
        updateScrollLayout()
    end
end

function WelcomeView.OnActivate()
    WelcomeView.Refresh()
    updateScrollLayout()
end

function WelcomeView.OnDeactivate()
    Widgets.HideContextMenu()
end

function WelcomeView.OnSizeChanged()
    updateScrollLayout()
end

---@param parentPane Frame
function WelcomeView.Mount(parentPane)
    if ui.parentPane then
        return
    end
    ui.parentPane = parentPane

    local scrollFrame = CreateFrame("ScrollFrame", nil, parentPane)
    scrollFrame:SetPoint("TOPLEFT", parentPane, "TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", parentPane, "BOTTOMRIGHT", -10, 0)
    scrollFrame:EnableMouseWheel(true)
    ui.scrollFrame = scrollFrame

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(MAX_CONTENT_WIDTH, 1)
    scrollFrame:SetScrollChild(scrollChild)
    ui.scrollChild = scrollChild

    local frame = CreateFrame("Frame", nil, scrollChild)
    frame:SetPoint("TOP", scrollChild, "TOP", 0, 0)
    frame:SetSize(MAX_CONTENT_WIDTH, 1)
    ui.content = frame

    ui.scrollTrack = Widgets.CreateScrollbar(parentPane, 6, function(ratio)
        local viewH = scrollFrame:GetHeight() or 300
        local maxScroll = math.max(0, state.contentHeight - viewH)
        local target = ratio * maxScroll
        scrollFrame:SetVerticalScroll(target)
        Widgets.UpdateScrollbar(ui.scrollTrack, viewH, state.contentHeight, target)
    end)
    ui.scrollTrack:SetPoint("TOPRIGHT", parentPane, "TOPRIGHT", 0, 0)
    ui.scrollTrack:SetPoint("BOTTOMRIGHT", parentPane, "BOTTOMRIGHT", 0, 0)

    scrollFrame:SetScript("OnMouseWheel", function(_, delta)
        local viewH = scrollFrame:GetHeight() or 300
        local maxScroll = math.max(0, state.contentHeight - viewH)
        local cur = scrollFrame:GetVerticalScroll() or 0
        local nextScroll = math.max(0, math.min(maxScroll, cur - (delta * 32)))
        scrollFrame:SetVerticalScroll(nextScroll)
        Widgets.UpdateScrollbar(ui.scrollTrack, viewH, state.contentHeight, nextScroll)
    end)

    local y = 12

    -- Intro header
    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -y)
    header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -y)
    header:SetHeight(44)

    local icon = header:CreateTexture(nil, "ARTWORK")
    icon:SetSize(36, 36)
    icon:SetPoint("LEFT", header, "LEFT", 0, 0)
    icon:SetTexture(Config.ICON_PATH)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -1)
    title:SetPoint("RIGHT", header, "RIGHT", 0, 0)
    title:SetJustifyH("LEFT")
    title:SetText("Welcome to TavernKeeper")
    title:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])

    local subtitle = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    subtitle:SetPoint("RIGHT", header, "RIGHT", 0, 0)
    subtitle:SetJustifyH("LEFT")
    subtitle:SetText("Modern two-pane chat, Social hub (Friends & Guild), Party tools, and Analytics.")
    subtitle:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])

    y = y + 54

    -- Section 1: Quick Setup
    y = createSectionHeader(frame, y, "QUICK SETUP")

    ui.hideBlizzCheck, y = createCheckboxRow(
        frame,
        y,
        "Hide Blizzard default chat frame",
        "Hide Blizzard Chat Frame",
        "Makes WoW's default chat frames invisible and click-through while keeping all chat channels subscribed for TavernKeeper.",
        function(checked)
            Store.SetHideBlizzardChat(checked)
            if ns.Actions and ns.Actions.ApplyBlizzardChatVisibility then
                ns.Actions.ApplyBlizzardChatVisibility()
            end
        end
    )

    ui.captureEnterCheck, y = createCheckboxRow(
        frame,
        y,
        "Capture Enter, / & Reply keys for TavernKeeper",
        "Capture Chat Keys",
        "Pressing Enter expands TavernKeeper and focuses the compose box; / starts a slash command; your WoW Reply key jumps to your last incoming DM.",
        function(checked)
            Store.SetChatCaptureEnter(checked)
            if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.SyncEnterBinding then
                ns.UI.ChatWindow.SyncEnterBinding()
            end
        end
    )

    ui.hideBlizzDamageMeterCheck, y = createCheckboxRow(
        frame,
        y,
        "Hide Blizzard Damage Meter (keep recording)",
        "Hide Blizzard Damage Meter",
        "Keeps WoW's built-in Damage Meter recording for TavernKeeper Party Stats & MVP Awards while hiding Blizzard's on-screen widget.",
        function(checked)
            Store.SetHideBlizzardDamageMeter(checked)
            if ns.Actions and ns.Actions.ApplyBlizzardDamageMeterVisibility then
                ns.Actions.ApplyBlizzardDamageMeterVisibility()
            end
        end
    )

    local blizzRow = CreateFrame("Frame", nil, frame)
    blizzRow:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -y)
    blizzRow:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -y)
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
        "Re-enables missing channels & message types on Blizzard's General tab so TavernKeeper receives everything."
    )

    ui.blizzChatStatus = blizzRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.blizzChatStatus:SetPoint("LEFT", blizzRow, "LEFT", 2, 0)
    ui.blizzChatStatus:SetPoint("RIGHT", ui.blizzChatFixBtn, "LEFT", -6, 0)
    ui.blizzChatStatus:SetJustifyH("LEFT")
    ui.blizzChatStatus:SetWordWrap(false)

    -- Lower container shifts down dynamically when the Blizzard chat warning row is shown
    local lowerContent = CreateFrame("Frame", nil, frame)
    lowerContent:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -y)
    lowerContent:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    ui.lowerContent = lowerContent
    ui.lowerContentBaseY = y

    local ly = 8

    -- Section 2: Quick Tips
    ly = createSectionHeader(lowerContent, ly, "QUICK TIPS")

    local tipsBox = CreateFrame("Frame", nil, lowerContent)
    tipsBox:SetPoint("TOPLEFT", lowerContent, "TOPLEFT", 14, -ly)
    tipsBox:SetPoint("TOPRIGHT", lowerContent, "TOPRIGHT", -14, -ly)
    Widgets.StylePanel(tipsBox, Theme.ROW_BG, Theme.BORDER_SUBTLE)

    local tips = {
        "|cffffd100•|r  Type |cffffd100/tk|r or click the |cffffd100Minimap button|r to toggle TavernKeeper (Shift-click for Analytics, Right-click to minimize).",
        "|cffffd100•|r  Press |cffffd100Esc|r, click |cffffd100-|r, or double-click the title bar to minimize downward to the bottom edge.",
        "|cffffd100•|r  Use the top tabs for |cffffd100Chat|r, |cffffd100Social|r, |cffffd100Analytics|r, and the |cffffd100gear icon|r for full Settings.",
        "|cffffd100•|r  Optional keybindings are available under WoW's |cffffd100Keybindings -> TavernKeeper|r menu.",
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
        tipY = tipY + 26
    end
    local tipsHeight = tipY + 4
    tipsBox:SetHeight(tipsHeight)
    ly = ly + tipsHeight + 14

    -- Primary CTA row
    local startBtn = Widgets.CreateActionButton(lowerContent, "Get Started", function()
        WelcomeView.Complete("chat")
    end)
    startBtn:SetPoint("TOPLEFT", lowerContent, "TOPLEFT", 14, -ly)
    startBtn:SetSize(280, 28)
    Widgets.StylePanel(startBtn, Theme.TAB_ACTIVE, Theme.BORDER_GOLD)
    if startBtn._label then
        startBtn._label:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    end
    ui.startBtn = startBtn

    local settingsBtn = Widgets.CreateActionButton(lowerContent, "Open Settings", function()
        WelcomeView.Complete("settings")
    end)
    settingsBtn:SetPoint("TOPRIGHT", lowerContent, "TOPRIGHT", -14, -ly)
    settingsBtn:SetSize(130, 28)
    ui.settingsBtn = settingsBtn

    state.baseContentHeight = ui.lowerContentBaseY + ly + 28 + BOTTOM_PADDING
    state.contentHeight = state.baseContentHeight
    updateScrollLayout()
end

function WelcomeView.Init()
    -- Mounted inside MainWindow during MainWindow.Init()
end
