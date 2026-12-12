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
local WINDOW_HEIGHT = 400
local TITLE_HEIGHT = 30
local FOOTER_HEIGHT = 38

local ui = {}
local state = {
    selectedVersion = nil,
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

---@param preferredVersion? string
---@return SquawkerReleaseNotes?
local function resolveSelectedRelease(preferredVersion)
    if preferredVersion and WhatsNew and WhatsNew.GetReleaseForVersion then
        local found = WhatsNew.GetReleaseForVersion(preferredVersion)
        if found then
            return found
        end
    end
    if WhatsNew and WhatsNew.GetCurrentVersion and WhatsNew.GetReleaseForVersion then
        local current = WhatsNew.GetReleaseForVersion(WhatsNew.GetCurrentVersion())
        if current then
            return current
        end
    end
    if WhatsNew and WhatsNew.GetLatestRelease then
        return WhatsNew.GetLatestRelease()
    end
    return nil
end

local function updateOptOutCheckbox()
    if not ui.optOutCheck then
        return
    end
    local showOnUpdates = (not Store.ShouldShowWhatsNew) or Store.ShouldShowWhatsNew()
    ui.optOutCheck:SetShown(not showOnUpdates)
end

local function updateVersionDropdown(release)
    if not ui.versionBtn then
        return
    end
    local all = (WhatsNew and WhatsNew.GetReleases and WhatsNew.GetReleases()) or {}
    if #all == 0 or not release then
        ui.versionBtn:Hide()
        return
    end
    ui.versionBtn:Show()
    if ui.versionBtn._label then
        ui.versionBtn._label:SetText("v" .. tostring(release.version or "?"))
    end
    if ui.versionBtn._chevron then
        ui.versionBtn._chevron:SetShown(#all > 1)
    end
end

local function openVersionMenu()
    if not ui.versionBtn or not WhatsNew or not WhatsNew.GetReleases then
        return
    end
    local all = WhatsNew.GetReleases()
    if #all <= 1 then
        return
    end
    local currentVer = WhatsNew.GetCurrentVersion and WhatsNew.GetCurrentVersion() or nil
    local options = {}
    for i = 1, #all do
        local rel = all[i]
        local label = "v" .. tostring(rel.version)
        if rel.date and rel.date ~= "" then
            label = label .. "  (" .. rel.date .. ")"
        end
        if currentVer and rel.version == currentVer then
            label = label .. "  [Current]"
        end
        table.insert(options, {
            value = rel.version,
            label = label,
        })
    end
    Widgets.ShowSelectMenu("Select Version", options, state.selectedVersion, function(chosenVersion)
        WhatsNewView.SelectVersion(chosenVersion)
    end, { anchor = ui.versionBtn })
end

local function renderSelectedRelease()
    if not ui.scrollChild or not ui.scrollFrame or not ui.updateScroll then
        return
    end

    local release = resolveSelectedRelease(state.selectedVersion)
    state.selectedVersion = release and release.version or nil

    local versionStr = release and release.version or ""
    if ui.headerTitle then
        if versionStr ~= "" then
            ui.headerTitle:SetText("What's New in v" .. versionStr)
        else
            ui.headerTitle:SetText("What's New in Squawker")
        end
    end
    if ui.headerSubtitle then
        local sub = (release and release.headline) or "Highlights and improvements in this release."
        ui.headerSubtitle:SetText(sub)
    end
    updateVersionDropdown(release)

    local scrollW = ui.scrollFrame.GetWidth and ui.scrollFrame:GetWidth() or 0
    local contentWidth = (type(scrollW) == "number" and scrollW > 100) and scrollW or (WINDOW_WIDTH - 48)
    ui.scrollChild:SetWidth(contentWidth)

    if not release then
        if ui.sectionLabel then
            ui.sectionLabel:Hide()
        end
        if ui.sectionDivider then
            ui.sectionDivider:Hide()
        end
        if ui.releaseBox then
            ui.releaseBox:Hide()
        end
        Widgets.ApplyScrollHeight(ui.scrollFrame, ui.scrollChild, ui.updateScroll, 1)
        return
    end

    local headerLabel = "RELEASE HIGHLIGHTS"
    if release.date and release.date ~= "" then
        headerLabel = headerLabel .. "  ·  " .. release.date
    end
    if ui.sectionLabel then
        ui.sectionLabel:SetText(headerLabel)
        ui.sectionLabel:Show()
    end
    if ui.sectionDivider then
        ui.sectionDivider:Show()
    end
    if ui.releaseBox then
        ui.releaseBox:Show()
    end

    local textWidth = math.max(180, contentWidth - 48)
    local boxY = 10
    local items = release.items or {}
    ui.itemLines = ui.itemLines or {}

    for i = 1, #items do
        local item = items[i]
        local line = ui.itemLines[i]
        if not line then
            line = ui.releaseBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            line:SetJustifyH("LEFT")
            line:SetWordWrap(true)
            line:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
            ui.itemLines[i] = line
        end

        local titleText = tostring(item.title or "")
        local bodyText = tostring(item.body or "")
        local combined = "|cffffd100•  " .. titleText .. "|r"
        if bodyText ~= "" then
            combined = combined .. " — " .. bodyText
        end

        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", ui.releaseBox, "TOPLEFT", 10, -boxY)
        line:SetWidth(textWidth)
        line:SetText(combined)
        line:Show()

        local plainForMeasure = "•  " .. titleText .. (bodyText ~= "" and (" — " .. bodyText) or "")
        local lineH = measureFontStringHeight(line, plainForMeasure, textWidth, 14)
        boxY = boxY + lineH + 10
    end

    for i = #items + 1, #ui.itemLines do
        ui.itemLines[i]:Hide()
    end

    local boxHeight = math.max(32, boxY + 2)
    ui.releaseBox:SetHeight(boxHeight)

    local totalHeight = 30 + boxHeight + 12
    Widgets.ApplyScrollHeight(ui.scrollFrame, ui.scrollChild, ui.updateScroll, totalHeight)
    ui.scrollFrame:SetVerticalScroll(0)
    ui.updateScroll(totalHeight)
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

    -- Version selector dropdown in title bar
    local versionBtn = Widgets.CreateActionButton(titleBar, "v1.0.0", openVersionMenu)
    versionBtn:SetSize(84, 20)
    versionBtn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
    Widgets.AttachDropdownChevron(versionBtn)
    Widgets.AttachTooltip(versionBtn, "Switch Release Version", "View release highlights from other Squawker versions.")
    ui.versionBtn = versionBtn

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

    -- Scrollable notes container (single pooled release card)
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

    local sectionLabel = scrollChild:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sectionLabel:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 12, -8)
    sectionLabel:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", -12, -8)
    sectionLabel:SetJustifyH("LEFT")
    sectionLabel:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    ui.sectionLabel = sectionLabel

    local sectionDivider = scrollChild:CreateTexture(nil, "ARTWORK")
    sectionDivider:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 12, -23)
    sectionDivider:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", -12, -23)
    sectionDivider:SetHeight(1)
    Widgets.SetColor(sectionDivider, Theme.DIVIDER)
    ui.sectionDivider = sectionDivider

    local releaseBox = CreateFrame("Frame", nil, scrollChild)
    releaseBox:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 12, -30)
    releaseBox:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", -12, -30)
    Widgets.StylePanel(releaseBox, Theme.ROW_BG, Theme.BORDER_SUBTLE)
    ui.releaseBox = releaseBox
    ui.itemLines = {}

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

---@param version string
function WhatsNewView.SelectVersion(version)
    state.selectedVersion = version
    if ui.frame then
        renderSelectedRelease()
    end
end

---@return string?
function WhatsNewView.GetSelectedVersion()
    return state.selectedVersion
end

function WhatsNewView.Refresh()
    if not ui.frame then
        return
    end
    renderSelectedRelease()
    updateOptOutCheckbox()
end

---@param version? string
function WhatsNewView.Show(version)
    state.selectedVersion = version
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
