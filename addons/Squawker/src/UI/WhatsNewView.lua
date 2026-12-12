---@type string, SquawkerNS
local _, ns = ...

local Config = ns.Config
local Theme = ns.Theme
local Store = ns.Store
local Widgets = ns.Widgets
local Util = ns.Util
local WhatsNew = ns.WhatsNew

---@class SquawkerWhatsNewView
local WhatsNewView = {}
ns.UI = ns.UI or {}
ns.UI.WhatsNewView = WhatsNewView

local WINDOW_WIDTH = 500
local WINDOW_HEIGHT = 440
local TITLE_HEIGHT = 30
local FOOTER_HEIGHT = 38

local ui = {}
local state = {
    activeVersion = nil,
    renderedVersion = nil,
}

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

---@param parent Frame
---@param yOffset number
---@param title string
---@return number nextY
local function createSectionHeader(parent, yOffset, title)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, -yOffset)
    fs:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -12, -yOffset)
    fs:SetJustifyH("LEFT")
    fs:SetText(title)
    fs:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])

    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, -(yOffset + 15))
    line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -12, -(yOffset + 15))
    line:SetHeight(1)
    Widgets.SetColor(line, Theme.DIVIDER)

    return yOffset + 22
end

---@param text string
---@param width number
---@param lineHeight number
---@return number
local function estimateWrappedHeight(text, width, lineHeight)
    local charsPerLine = math.max(24, math.floor((width or 380) / 6.2))
    local len = type(text) == "string" and #text or 0
    local lines = math.max(1, math.ceil(len / charsPerLine))
    return lines * lineHeight
end

---@param fs FontString
---@param text string
---@param width number
---@param lineHeight number
---@return number
local function measureFontStringHeight(fs, text, width, lineHeight)
    local h = fs.GetStringHeight and fs:GetStringHeight() or 0
    if type(h) == "number" and h >= lineHeight then
        return math.ceil(h)
    end
    return estimateWrappedHeight(text, width, lineHeight)
end

local function clearRenderedContent()
    if not ui.contentWidgets then
        ui.contentWidgets = {}
        return
    end
    for i = 1, #ui.contentWidgets do
        local w = ui.contentWidgets[i]
        if w and w.Hide then
            w:Hide()
        end
    end
    ui.contentWidgets = {}
end

---@param release SquawkerReleaseNotes
---@param y number
---@param contentWidth number
---@param isPrimary boolean
---@return number nextY
local function renderReleaseBlock(release, y, contentWidth, isPrimary)
    local child = ui.scrollChild
    local headerLabel = "VERSION " .. tostring(release.version or "?")
    if release.date and release.date ~= "" then
        headerLabel = headerLabel .. "  ·  " .. release.date
    end

    local headerFs = child:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    headerFs:SetPoint("TOPLEFT", child, "TOPLEFT", 12, -y)
    headerFs:SetPoint("TOPRIGHT", child, "TOPRIGHT", -12, -y)
    headerFs:SetJustifyH("LEFT")
    headerFs:SetText(headerLabel)
    if isPrimary then
        headerFs:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    else
        headerFs:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
    end
    table.insert(ui.contentWidgets, headerFs)

    local div = child:CreateTexture(nil, "ARTWORK")
    div:SetPoint("TOPLEFT", child, "TOPLEFT", 12, -(y + 15))
    div:SetPoint("TOPRIGHT", child, "TOPRIGHT", -12, -(y + 15))
    div:SetHeight(1)
    Widgets.SetColor(div, Theme.DIVIDER)
    table.insert(ui.contentWidgets, div)

    y = y + 22

    local box = CreateFrame("Frame", nil, child)
    box:SetPoint("TOPLEFT", child, "TOPLEFT", 12, -y)
    box:SetPoint("TOPRIGHT", child, "TOPRIGHT", -12, -y)
    Widgets.StylePanel(box, isPrimary and Theme.ROW_BG or Theme.PANEL_BG, isPrimary and Theme.BORDER_SUBTLE or Theme.DIVIDER)
    table.insert(ui.contentWidgets, box)

    local textWidth = math.max(180, contentWidth - 48)
    local boxY = 10
    local items = release.items or {}
    for i = 1, #items do
        local item = items[i]
        local titleText = tostring(item.title or "")
        local bodyText = tostring(item.body or "")
        local combined = "|cffffd100•  " .. titleText .. "|r"
        if bodyText ~= "" then
            combined = combined .. " — " .. bodyText
        end

        local line = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        line:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -boxY)
        line:SetWidth(textWidth)
        line:SetJustifyH("LEFT")
        line:SetWordWrap(true)
        line:SetText(combined)
        line:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])

        local plainForMeasure = "•  " .. titleText .. (bodyText ~= "" and (" — " .. bodyText) or "")
        local lineH = measureFontStringHeight(line, plainForMeasure, textWidth, 14)
        boxY = boxY + lineH + 8
    end

    local boxHeight = math.max(28, boxY + 2)
    box:SetHeight(boxHeight)

    return y + boxHeight + 14
end

---@param preferredVersion? string
---@return SquawkerReleaseNotes? primary, SquawkerReleaseNotes[] older
local function resolveReleases(preferredVersion)
    local all = (WhatsNew and WhatsNew.GetReleases and WhatsNew.GetReleases()) or {}
    if #all == 0 then
        return nil, {}
    end

    local primary = nil
    if preferredVersion and WhatsNew and WhatsNew.GetReleaseForVersion then
        primary = WhatsNew.GetReleaseForVersion(preferredVersion)
    end
    if not primary and WhatsNew and WhatsNew.GetCurrentVersion and WhatsNew.GetReleaseForVersion then
        primary = WhatsNew.GetReleaseForVersion(WhatsNew.GetCurrentVersion())
    end
    if not primary then
        primary = all[1]
    end

    local older = {}
    for i = 1, #all do
        if all[i] ~= primary then
            table.insert(older, all[i])
        end
    end
    return primary, older
end

local function updateOptOutCheckbox()
    if not ui.optOutCheck then
        return
    end
    local showOnUpdates = (not Store.ShouldShowWhatsNew) or Store.ShouldShowWhatsNew()
    ui.optOutCheck:SetShown(not showOnUpdates)
end

local function populateReleases()
    if not ui.scrollChild or not ui.scrollFrame or not ui.updateScroll then
        return
    end

    local primary, older = resolveReleases(state.activeVersion)
    local primaryVersion = primary and primary.version or ""

    if ui.headerTitle then
        if primaryVersion ~= "" then
            ui.headerTitle:SetText("What's New in Squawker v" .. primaryVersion)
        else
            ui.headerTitle:SetText("What's New in Squawker")
        end
    end
    if ui.headerSubtitle then
        local sub = (primary and primary.headline) or "Highlights and improvements in this release."
        ui.headerSubtitle:SetText(sub)
    end

    if state.renderedVersion == primaryVersion and ui.contentWidgets and #ui.contentWidgets > 0 then
        return
    end
    state.renderedVersion = primaryVersion

    clearRenderedContent()

    local scrollW = ui.scrollFrame.GetWidth and ui.scrollFrame:GetWidth() or 0
    local contentWidth = (type(scrollW) == "number" and scrollW > 100) and scrollW or (WINDOW_WIDTH - 48)
    ui.scrollChild:SetWidth(contentWidth)

    local y = 8
    if primary then
        y = renderReleaseBlock(primary, y, contentWidth, true)
    end

    if #older > 0 then
        y = createSectionHeader(ui.scrollChild, y + 2, "PREVIOUS RELEASES")
        for i = 1, #older do
            y = renderReleaseBlock(older[i], y, contentWidth, false)
        end
    end

    Widgets.ApplyScrollHeight(ui.scrollFrame, ui.scrollChild, ui.updateScroll, y + 6)
    ui.scrollFrame:SetVerticalScroll(0)
    ui.updateScroll(y + 6)
end

local function markSeen()
    if WhatsNew and WhatsNew.MarkCurrentVersionSeen then
        WhatsNew.MarkCurrentVersionSeen()
    end
end

local function buildFrame()
    if ui.frame then
        return
    end

    local frame = Widgets.CreateWowFrame("SquawkerWhatsNewFrame", UIParent, Theme.BORDER_GOLD)
    frame:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(25)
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
        markSeen()
    end)
    Widgets.RegisterEscClosable("SquawkerWhatsNewFrame")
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
    barTitle:SetText("What's New")
    barTitle:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])

    local closeBtn = Widgets.CreateCloseButton(titleBar, function()
        WhatsNewView.Hide()
    end)
    closeBtn:SetPoint("RIGHT", titleBar, "RIGHT", -4, 0)
    Widgets.AttachTooltip(closeBtn, "Close", "Closes What's New.")

    -- Body container
    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -(TITLE_HEIGHT + 10))
    body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 10)
    ui.body = body

    -- Intro header
    local header = CreateFrame("Frame", nil, body)
    header:SetPoint("TOPLEFT", body, "TOPLEFT", 16, -6)
    header:SetPoint("TOPRIGHT", body, "TOPRIGHT", -16, -6)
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
    title:SetText("What's New in Squawker")
    title:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    ui.headerTitle = title

    local subtitle = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    subtitle:SetPoint("RIGHT", header, "RIGHT", 0, 0)
    subtitle:SetJustifyH("LEFT")
    subtitle:SetWordWrap(true)
    subtitle:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
    ui.headerSubtitle = subtitle

    -- Scrollable notes container
    local scrollContainer = CreateFrame("Frame", nil, body)
    scrollContainer:SetPoint("TOPLEFT", body, "TOPLEFT", 10, -56)
    scrollContainer:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -10, FOOTER_HEIGHT + 4)
    Widgets.StylePanel(scrollContainer, Theme.PANEL_BG, Theme.BORDER_SUBTLE)

    local scrollFrame, scrollChild, _, updateScroll = Widgets.CreateScrollPane(scrollContainer, {
        left = 2,
        top = -2,
        right = -10,
        bottom = 2,
        trackWidth = 6,
        wheelStep = 36,
    })
    ui.scrollFrame = scrollFrame
    ui.scrollChild = scrollChild
    ui.updateScroll = updateScroll
    ui.contentWidgets = {}

    -- Footer: opt-out checkbox on left, Got It button on right
    local optOutBtn = CreateFrame("Button", nil, body)
    optOutBtn:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 16, 8)
    optOutBtn:SetSize(250, 24)

    local box = CreateFrame("Frame", nil, optOutBtn)
    box:SetSize(14, 14)
    box:SetPoint("LEFT", optOutBtn, "LEFT", 0, 0)
    Widgets.StylePanel(box, Theme.CONTROL_BG, Theme.BORDER)

    local check = box:CreateTexture(nil, "OVERLAY")
    check:SetPoint("TOPLEFT", box, "TOPLEFT", 3, -3)
    check:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3)
    Widgets.SetColor(check, Theme.ACCENT)
    check:Hide()
    ui.optOutCheck = check

    local optOutLabel = optOutBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    optOutLabel:SetPoint("LEFT", box, "RIGHT", 8, 0)
    optOutLabel:SetPoint("RIGHT", optOutBtn, "RIGHT", 0, 0)
    optOutLabel:SetJustifyH("LEFT")
    optOutLabel:SetText("Don't show on future updates")
    optOutLabel:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])

    optOutBtn:SetScript("OnClick", function()
        Util.PlayUISound("click")
        local curShow = (not Store.ShouldShowWhatsNew) or Store.ShouldShowWhatsNew()
        if Store.SetShowWhatsNew then
            Store.SetShowWhatsNew(not curShow)
        end
        updateOptOutCheckbox()
        if ns.UI and ns.UI.SettingsView and ns.UI.SettingsView.Refresh then
            ns.UI.SettingsView.Refresh()
        end
    end)
    Widgets.AttachTooltip(
        optOutBtn,
        "Don't Show on Future Updates",
        "Disables automatic What's New popups after updates. You can still view release notes anytime from Settings or /squawk whatsnew."
    )
    ui.optOutBtn = optOutBtn

    local gotItBtn = createDialogButton(body, "Got It", true, function()
        markSeen()
        WhatsNewView.Hide()
    end)
    gotItBtn:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -16, 6)
    gotItBtn:SetWidth(120)
    Widgets.AttachTooltip(gotItBtn, "Got It", "Dismisses What's New.")
    ui.gotItBtn = gotItBtn
end

function WhatsNewView.Refresh()
    if not ui.frame then
        return
    end
    populateReleases()
    updateOptOutCheckbox()
end

---@param version? string
function WhatsNewView.Show(version)
    state.activeVersion = version
    buildFrame()
    WhatsNewView.Refresh()
    ui.frame:ClearAllPoints()
    ui.frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    ui.frame:Show()
    Util.PlayUISound("open")
end

function WhatsNewView.Hide()
    if ui.frame and ui.frame:IsShown() then
        ui.frame:Hide()
    end
end

function WhatsNewView.Toggle()
    if WhatsNewView.IsShown() then
        WhatsNewView.Hide()
    else
        WhatsNewView.Show()
    end
end

---@return boolean
function WhatsNewView.IsShown()
    return (ui.frame and ui.frame:IsShown()) and true or false
end

function WhatsNewView.Init()
    buildFrame()
end
