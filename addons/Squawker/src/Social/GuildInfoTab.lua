---@type string, SquawkerNS
local _, ns = ...

local Theme = ns.Theme
local Actions = ns.Actions
local Widgets = ns.Widgets

ns.UI = ns.UI or {}
local UI = ns.UI

---@class SquawkerGuildInfoTab
local GuildInfoTab = {}
UI.GuildInfoTab = GuildInfoTab

local EVENT_ROW_HEIGHT = 24

local ui = {
    container = nil,
    mainFrame = nil,
    scrollFrame = nil,
    scrollChild = nil,
    scrollTrack = nil,
    motdCard = nil,
    motdEditBtn = nil,
    motdBody = nil,
    infoCard = nil,
    infoEditBtn = nil,
    infoBody = nil,
    logHeader = nil,
    logRefreshBtn = nil,
    logEmptyText = nil,
    eventRowPool = {},
}

local state = {
    lastContentHeight = 1,
    lastRoster = nil,
}

local function refreshParent()
    if UI.SocialView and UI.SocialView.Refresh then
        UI.SocialView.Refresh()
    end
end

local function getMaxScroll()
    if not ui.scrollFrame then
        return 0
    end
    local viewH = ui.scrollFrame:GetHeight() or 1
    return math.max(0, state.lastContentHeight - viewH)
end

local function updateScrollbar()
    if not ui.scrollFrame or not ui.scrollTrack then
        return
    end
    local viewH = math.max(1, ui.scrollFrame:GetHeight() or 1)
    local cur = ui.scrollFrame:GetVerticalScroll() or 0
    Widgets.UpdateScrollbar(ui.scrollTrack, viewH, state.lastContentHeight, cur)
end

---@param ev SquawkerGuildEventEntry
---@return string
local function formatGuildEvent(ev)
    local p1 = ev.player1 and ("|cffffd100" .. ev.player1 .. "|r") or "Someone"
    local p2 = ev.player2 and ("|cffffd100" .. ev.player2 .. "|r") or "Someone"
    local rank = ev.rank and ("|cff80ff80" .. ev.rank .. "|r") or "a new rank"
    local t = ev.eventType
    if t == "invite" then
        return p1 .. " invited " .. p2 .. " to the guild"
    elseif t == "join" then
        return p1 .. " |cff40e87ajoined|r the guild"
    elseif t == "promote" then
        return p1 .. " |cff40e87apromoted|r " .. p2 .. " to " .. rank
    elseif t == "demote" then
        return p1 .. " |cfff0b840demoted|r " .. p2 .. " to " .. rank
    elseif t == "remove" then
        return p1 .. " |cfff05454removed|r " .. p2 .. " from the guild"
    elseif t == "quit" then
        return p1 .. " |cfff05454left|r the guild"
    end
    return p1 .. " · " .. tostring(t)
end

---@param idx integer
local function getOrCreateEventRow(idx)
    local row = ui.eventRowPool[idx]
    if row then
        return row
    end
    row = CreateFrame("Frame", nil, ui.scrollChild)
    row:SetHeight(EVENT_ROW_HEIGHT)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    row._bg = bg

    local ageText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ageText:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    ageText:SetJustifyH("RIGHT")
    row._ageText = ageText

    local descText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    descText:SetPoint("LEFT", row, "LEFT", 8, 0)
    descText:SetPoint("RIGHT", ageText, "LEFT", -8, 0)
    descText:SetJustifyH("LEFT")
    descText:SetWordWrap(false)
    row._descText = descText

    ui.eventRowPool[idx] = row
    return row
end

---@param guildRoster? SquawkerGuildRosterSnapshot
---@return string footerText, string hintText
function GuildInfoTab.Refresh(guildRoster)
    if not ui.container then
        return "Guild Info", ""
    end
    state.lastRoster = guildRoster

    local contentW = math.max(180, Widgets.GetMeasuredWidth(ui.scrollFrame, 360) - 4)
    ui.scrollChild:SetWidth(contentW)
    local yOffset = 0

    -- MOTD Card
    local motdStr = (guildRoster and guildRoster.motd and guildRoster.motd ~= "")
        and guildRoster.motd
        or "|cff6e6658No message of the day set.|r"
    ui.motdEditBtn:SetShown((guildRoster and guildRoster.canEditMotd) and true or false)
    ui.motdBody:SetWidth(math.max(160, contentW - 20))
    ui.motdBody:SetText(motdStr)
    local motdH = math.max(20, math.ceil(ui.motdBody:GetStringHeight() or 18)) + 34
    ui.motdCard:ClearAllPoints()
    ui.motdCard:SetPoint("TOPLEFT", ui.scrollChild, "TOPLEFT", 0, -yOffset)
    ui.motdCard:SetSize(contentW, motdH)
    yOffset = yOffset + motdH + 6

    -- Guild Info Card
    local infoStr = (guildRoster and guildRoster.infoText and guildRoster.infoText ~= "")
        and guildRoster.infoText
        or "|cff6e6658No guild information set.|r"
    ui.infoEditBtn:SetShown((guildRoster and guildRoster.canEditGuildInfo) and true or false)
    ui.infoBody:SetWidth(math.max(160, contentW - 20))
    ui.infoBody:SetText(infoStr)
    local infoH = math.max(24, math.ceil(ui.infoBody:GetStringHeight() or 20)) + 34
    ui.infoCard:ClearAllPoints()
    ui.infoCard:SetPoint("TOPLEFT", ui.scrollChild, "TOPLEFT", 0, -yOffset)
    ui.infoCard:SetSize(contentW, infoH)
    yOffset = yOffset + infoH + 8

    -- Guild Event Log Header
    ui.logHeader:ClearAllPoints()
    ui.logHeader:SetPoint("TOPLEFT", ui.scrollChild, "TOPLEFT", 0, -yOffset)
    ui.logHeader:SetWidth(contentW)
    yOffset = yOffset + 24

    for i = 1, #ui.eventRowPool do
        ui.eventRowPool[i]:Hide()
    end

    local events = Actions.GetGuildEventLog and Actions.GetGuildEventLog() or {}
    for i = 1, #events do
        local ev = events[i]
        local row = getOrCreateEventRow(i)
        local alt = (i % 2 == 0)
        row._bg:SetColorTexture(alt and 0.11 or 0.08, alt and 0.09 or 0.07, alt and 0.07 or 0.05, 0.55)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", ui.scrollChild, "TOPLEFT", 0, -yOffset)
        row:SetWidth(contentW)
        row._descText:SetText(formatGuildEvent(ev))
        row._ageText:SetText(ev.ageText or "")
        row:Show()
        yOffset = yOffset + EVENT_ROW_HEIGHT
    end

    if #events == 0 then
        ui.logEmptyText:ClearAllPoints()
        ui.logEmptyText:SetPoint("TOPLEFT", ui.scrollChild, "TOPLEFT", 8, -(yOffset + 6))
        ui.logEmptyText:Show()
        yOffset = yOffset + 28
    else
        ui.logEmptyText:Hide()
    end

    state.lastContentHeight = math.max(1, yOffset)
    ui.scrollChild:SetHeight(state.lastContentHeight)
    local maxScroll = getMaxScroll()
    if (ui.scrollFrame:GetVerticalScroll() or 0) > maxScroll then
        ui.scrollFrame:SetVerticalScroll(maxScroll)
    end
    updateScrollbar()

    return string.format("%d recent guild event%s", #events, #events == 1 and "" or "s"),
        (guildRoster and (guildRoster.canEditMotd or guildRoster.canEditGuildInfo))
            and "Officers can edit MOTD & Info"
            or "Guild information & activity log"
end

function GuildInfoTab.OnSizeChanged()
    if not ui.container or not ui.container:IsShown() then
        return
    end
    GuildInfoTab.Refresh(state.lastRoster)
end

---@param container Frame
---@param mainFrame Frame
function GuildInfoTab.Mount(container, mainFrame)
    if ui.container then
        return
    end
    ui.container = container
    ui.mainFrame = mainFrame

    local panel = CreateFrame("Frame", nil, container)
    panel:SetAllPoints(container)
    Widgets.StylePanel(panel, Theme.PANEL_BG, Theme.BORDER_SUBTLE)

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel)
    scrollFrame:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -4)
    scrollFrame:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -16, 4)
    scrollFrame:EnableMouseWheel(true)
    ui.scrollFrame = scrollFrame

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(300, 1)
    scrollFrame:SetScrollChild(scrollChild)
    ui.scrollChild = scrollChild

    ui.scrollTrack = Widgets.CreateScrollbar(panel, 10, function(fraction)
        local maxScroll = getMaxScroll()
        scrollFrame:SetVerticalScroll(math.floor((fraction * maxScroll) + 0.5))
        updateScrollbar()
    end)
    ui.scrollTrack:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -3, -4)
    ui.scrollTrack:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -3, 4)

    scrollFrame:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = getMaxScroll()
        local cur = self:GetVerticalScroll() or 0
        local nextVal = math.max(0, math.min(maxScroll, cur - (delta * 40)))
        self:SetVerticalScroll(nextVal)
        updateScrollbar()
    end)

    -- MOTD Card
    local motdCard = CreateFrame("Frame", nil, scrollChild)
    Widgets.StylePanel(motdCard, Theme.ROW_BG, Theme.BORDER_SUBTLE)
    ui.motdCard = motdCard

    local motdTitle = motdCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    motdTitle:SetPoint("TOPLEFT", motdCard, "TOPLEFT", 8, -7)
    motdTitle:SetText("MESSAGE OF THE DAY")
    motdTitle:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])

    local motdEditBtn = Widgets.CreateActionButton(motdCard, "Edit", function()
        local cur = (state.lastRoster and state.lastRoster.motd) or ""
        Widgets.ShowPromptDialog("Edit Guild MOTD", cur, "Save", function(newMotd)
            if Actions.SetGuildMOTD and Actions.SetGuildMOTD(newMotd) then
                if Actions.RequestGuildRoster then
                    Actions.RequestGuildRoster()
                end
                refreshParent()
            end
        end)
    end)
    motdEditBtn:SetSize(48, 18)
    motdEditBtn:SetPoint("TOPRIGHT", motdCard, "TOPRIGHT", -6, -5)
    motdEditBtn:Hide()
    ui.motdEditBtn = motdEditBtn

    local motdBody = motdCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    motdBody:SetPoint("TOPLEFT", motdCard, "TOPLEFT", 8, -24)
    motdBody:SetJustifyH("LEFT")
    motdBody:SetJustifyV("TOP")
    motdBody:SetWordWrap(true)
    ui.motdBody = motdBody

    -- Guild Info Card
    local infoCard = CreateFrame("Frame", nil, scrollChild)
    Widgets.StylePanel(infoCard, Theme.ROW_BG, Theme.BORDER_SUBTLE)
    ui.infoCard = infoCard

    local infoTitle = infoCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    infoTitle:SetPoint("TOPLEFT", infoCard, "TOPLEFT", 8, -7)
    infoTitle:SetText("GUILD INFORMATION")
    infoTitle:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])

    local infoEditBtn = Widgets.CreateActionButton(infoCard, "Edit", function()
        local cur = (state.lastRoster and state.lastRoster.infoText) or ""
        Widgets.ShowMultilinePromptDialog("Edit Guild Info", cur, "Save", function(newInfo)
            if Actions.SetGuildInfoText and Actions.SetGuildInfoText(newInfo) then
                if Actions.RequestGuildRoster then
                    Actions.RequestGuildRoster()
                end
                refreshParent()
            end
        end, 500)
    end)
    infoEditBtn:SetSize(48, 18)
    infoEditBtn:SetPoint("TOPRIGHT", infoCard, "TOPRIGHT", -6, -5)
    infoEditBtn:Hide()
    ui.infoEditBtn = infoEditBtn

    local infoBody = infoCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    infoBody:SetPoint("TOPLEFT", infoCard, "TOPLEFT", 8, -24)
    infoBody:SetJustifyH("LEFT")
    infoBody:SetJustifyV("TOP")
    infoBody:SetWordWrap(true)
    ui.infoBody = infoBody

    -- Event Log Header
    local logHeader = CreateFrame("Frame", nil, scrollChild)
    logHeader:SetHeight(22)
    local logBg = logHeader:CreateTexture(nil, "BACKGROUND")
    logBg:SetAllPoints(logHeader)
    logBg:SetColorTexture(0.14, 0.11, 0.08, 0.65)
    local logLabel = logHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    logLabel:SetPoint("LEFT", logHeader, "LEFT", 8, 0)
    logLabel:SetText("GUILD EVENT LOG")
    logLabel:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    ui.logHeader = logHeader

    local logRefreshBtn = Widgets.CreateActionButton(logHeader, "Refresh", function()
        if Actions.RequestGuildEventLog then
            Actions.RequestGuildEventLog()
        end
        refreshParent()
    end)
    logRefreshBtn:SetSize(58, 18)
    logRefreshBtn:SetPoint("RIGHT", logHeader, "RIGHT", -4, 0)
    ui.logRefreshBtn = logRefreshBtn

    local logEmptyText = scrollChild:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    logEmptyText:SetText("No recent guild events. Click Refresh to query the server.")
    logEmptyText:Hide()
    ui.logEmptyText = logEmptyText
end
