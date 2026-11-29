---@type string, YapperNS
local _, ns = ...

local Config = ns.Config
local Layout = ns.Layout
local Theme = ns.Theme
local Timeframes = ns.Timeframes
local SortModes = ns.SortModes
local Util = ns.Util
local Store = ns.Store
local Actions = ns.Actions
local Widgets = ns.Widgets

---@class YapperUI
ns.UI = ns.UI or {}
local UI = ns.UI
local DetailDrawer = UI.DetailDrawer

---@class YapperMainState
---@field timeframe YapperTimeframe
---@field viewMode YapperViewMode
---@field sortMode YapperSortMode
---@field channelId? integer
---@field zoneId? integer
---@field factionFilter? YapperFaction
---@field searchQuery string
---@field collapsed boolean
---@field expandedWidth number
---@field expandedHeight number
---@field scrollOffset integer
---@field entries YapperLeaderboardEntry[]
---@field filteredEntries YapperLeaderboardEntry[]
---@field grandTotal integer
---@field zoneEntries YapperBreakdownItem[]
---@field filteredZoneEntries YapperBreakdownItem[]
---@field zoneTotal integer
local state = {
    timeframe = "session",
    viewMode = "players",
    sortMode = "msgs",
    channelId = nil,      -- nil = All Channels
    zoneId = nil,         -- optional zone drill-down filter
    factionFilter = nil,  -- nil | "Alliance" | "Horde"
    searchQuery = "",
    collapsed = false,
    expandedWidth = Layout.MAIN_WIDTH,
    expandedHeight = Layout.MAIN_HEIGHT,
    scrollOffset = 0,
    entries = {},
    filteredEntries = {},
    grandTotal = 0,
    zoneEntries = {},
    filteredZoneEntries = {},
    zoneTotal = 0,
}

-- Grouped into a table so MainWindow stays well under Lua 5.1's 60-upvalue limit
local ui = {
    tabButtons = {},
    modeButtons = {},
    dropdownButtons = {},
    rowButtons = {},
    lastFactionSplit = { alliance = 0, horde = 0, unknown = 0, total = 0 },
}

local function hideChannelDropdown()
    if ui.channelDropdown then
        ui.channelDropdown:Hide()
    end
end

local function updateTabsVisual()
    for _, key in ipairs(Timeframes.ORDER) do
        local btn = ui.tabButtons[key]
        if btn then
            local active = (state.timeframe == key)
            Widgets.SetColor(btn._bg, active and Theme.TAB_ACTIVE or Theme.TAB_IDLE)
            btn._accent:SetShown(active)
            if active then
                btn._label:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
            else
                btn._label:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
            end
        end
    end
end

local function updateModeVisual()
    local modes = { "players", "zones" }
    for i = 1, #modes do
        local mode = modes[i]
        local btn = ui.modeButtons[mode]
        if btn then
            local active = (state.viewMode == mode)
            Widgets.SetColor(btn._bg, active and Theme.TAB_ACTIVE or Theme.TAB_IDLE)
            btn._accent:SetShown(active)
            if active then
                btn._label:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
            else
                btn._label:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
            end
        end
    end
end

local function updateChannelButtonText()
    if not ui.channelButtonText then
        return
    end
    local hasActiveFilter = (state.viewMode == "players") and (state.zoneId ~= nil or state.channelId ~= nil)
    if ui.clearFilterBtn then
        ui.clearFilterBtn:SetShown(hasActiveFilter)
    end
    if ui.channelArrowText then
        ui.channelArrowText:SetShown(not hasActiveFilter)
    end

    if state.viewMode == "zones" then
        ui.channelButtonText:SetText("|cff6e7888Zone Channels|r")
    elseif state.zoneId then
        local zName = Store.GetZoneName(state.zoneId) or "Zone"
        ui.channelButtonText:SetText("|cff6eb5d8Zone:|r " .. zName)
    elseif state.channelId then
        ui.channelButtonText:SetText("|cff8c96a6Channel:|r " .. Store.GetChannelName(state.channelId))
    else
        local mutedCount = Store.GetMutedChannelCount()
        if mutedCount > 0 then
            ui.channelButtonText:SetText(string.format("|cff8c96a6Channel:|r All |cffe09050(%d muted)|r", mutedCount))
        else
            ui.channelButtonText:SetText("|cff8c96a6Channel:|r All Channels")
        end
    end
end

local function updateSortButtonText()
    if not ui.sortButton or not ui.sortButton._label then
        return
    end
    local label = SortModes.LABELS[state.sortMode] or "Msgs"
    ui.sortButton._label:SetText("Sort: " .. label)
end

---@param entry YapperLeaderboardEntry
---@param needle string
---@return boolean
local function playerMatchesQuery(entry, needle)
    if entry.name:lower():find(needle, 1, true) or entry.key:lower():find(needle, 1, true) then
        return true
    end
    if entry.class and entry.class:lower():find(needle, 1, true) then
        return true
    end
    if entry.faction and entry.faction:lower():find(needle, 1, true) then
        return true
    end
    local friendInfo = Actions.GetFriendInfo(entry.key, entry.player)
    if friendInfo then
        if ("friend"):find(needle, 1, true) or (friendInfo.isBNet and ("bnet"):find(needle, 1, true)) then
            return true
        end
        if friendInfo.note and friendInfo.note:lower():find(needle, 1, true) then
            return true
        end
    end
    local p = entry.player
    if p then
        if p.localizedClass and p.localizedClass:lower():find(needle, 1, true) then
            return true
        end
        if p.localizedRace and p.localizedRace:lower():find(needle, 1, true) then
            return true
        end
        if p.race and p.race:lower():find(needle, 1, true) then
            return true
        end
        if p.guild and p.guild:lower():find(needle, 1, true) then
            return true
        end
        if p.lastArea and p.lastArea:lower():find(needle, 1, true) then
            return true
        end
        if p.messages then
            for i = #p.messages, 1, -1 do
                local msg = p.messages[i].m
                if type(msg) == "string" and msg:lower():find(needle, 1, true) then
                    return true
                end
            end
        end
    end
    return false
end

local function applySearchFilter()
    local needle = Util.Trim(state.searchQuery):lower()
    local factionFilter = state.factionFilter

    if needle == "" and not factionFilter then
        for i = 1, #state.entries do
            state.entries[i].rank = i
        end
        for i = 1, #state.zoneEntries do
            state.zoneEntries[i].rank = i
        end
        state.filteredEntries = state.entries
        state.filteredZoneEntries = state.zoneEntries
        return
    end

    ---@type YapperLeaderboardEntry[]
    local matchedPlayers = {}
    for i = 1, #state.entries do
        local e = state.entries[i]
        e.rank = i
        local factionOk = (not factionFilter) or (e.faction == factionFilter)
        local queryOk = (needle == "") or playerMatchesQuery(e, needle)
        if factionOk and queryOk then
            table.insert(matchedPlayers, e)
        end
    end
    state.filteredEntries = matchedPlayers

    if needle == "" then
        for i = 1, #state.zoneEntries do
            state.zoneEntries[i].rank = i
        end
        state.filteredZoneEntries = state.zoneEntries
        return
    end

    ---@type YapperBreakdownItem[]
    local matchedZones = {}
    for i = 1, #state.zoneEntries do
        local z = state.zoneEntries[i]
        z.rank = i
        if z.name:lower():find(needle, 1, true) then
            table.insert(matchedZones, z)
        end
    end
    state.filteredZoneEntries = matchedZones
end

---@return integer
local function getVisibleRowCount()
    if not ui.listFrameRef then
        return Layout.VISIBLE_ROWS
    end
    local h = ui.listFrameRef:GetHeight()
    if not h or h <= 0 then
        return Layout.VISIBLE_ROWS
    end
    return math.max(3, math.floor(h / Layout.ROW_PITCH))
end

local function layoutTabs()
    if not ui.tabBarFrame then
        return
    end
    local barWidth = ui.tabBarFrame:GetWidth()
    if not barWidth or barWidth <= 0 then
        barWidth = state.expandedWidth - 20
    end
    local tabCount = #Timeframes.ORDER
    local tabGap = 3
    local tabWidth = math.floor((barWidth - (tabGap * (tabCount - 1))) / tabCount)

    for idx, key in ipairs(Timeframes.ORDER) do
        local btn = ui.tabButtons[key]
        if btn then
            local w = (idx == tabCount) and (barWidth - ((tabWidth + tabGap) * (tabCount - 1))) or tabWidth
            btn:SetSize(math.max(20, w), Layout.TABS_HEIGHT)
            btn:ClearAllPoints()
            btn:SetPoint("LEFT", ui.tabBarFrame, "LEFT", (idx - 1) * (tabWidth + tabGap), 0)
        end
    end
end

local getOrCreateRow

local function renderZoneRows()
    local visibleRows = getVisibleRowCount()
    local zones = state.filteredZoneEntries
    local totalZones = #zones
    local maxOffset = math.max(0, totalZones - visibleRows)
    state.scrollOffset = math.max(0, math.min(maxOffset, state.scrollOffset))

    local isSearching = Util.Trim(state.searchQuery) ~= ""
    if isSearching then
        ui.emptyText:SetText("No zones match '" .. Util.Trim(state.searchQuery) .. "'.")
        ui.hintText:SetText(string.format("Showing %d of %d zones Â· click to filter", totalZones, #state.zoneEntries))
    else
        ui.emptyText:SetText("No zone-scoped chat recorded yet.\nChannels like General - <Zone> and Trade - City will appear here.")
        ui.hintText:SetText("Click a zone to filter players & messages")
    end
    ui.emptyText:SetShown(totalZones == 0)

    local topCount = (state.zoneEntries[1] and state.zoneEntries[1].count) or 1
    local grandTotal = math.max(1, state.zoneTotal)

    for i = 1, visibleRows do
        local row = getOrCreateRow(i)
        local idx = state.scrollOffset + i
        local z = zones[idx]
        if z then
            local displayRank = z.rank or idx
            row.entry = nil
            row.zoneEntry = z
            row.rank = displayRank

            local rowWidth = row:GetWidth()
            if not rowWidth or rowWidth <= 0 then
                rowWidth = state.expandedWidth - 30
            end
            local barWidth = math.max(4, math.floor((rowWidth * (z.count / topCount)) + 0.5))

            row.barR, row.barG, row.barB = 0.72, 0.56, 0.24
            row.isSelected = false
            row.bar:SetWidth(barWidth)
            row.bar:SetVertexColor(0.72, 0.56, 0.24, 0.42)
            row.selectedAccent:Hide()
            row.classIcon:Hide()
            row.friendIcon:Hide()

            row.rankText:SetText("#" .. displayRank)
            row.nameText:ClearAllPoints()
            row.nameText:SetPoint("LEFT", row.rankText, "RIGHT", 2, 0)
            row.nameText:SetPoint("RIGHT", row.countText, "LEFT", -8, 0)
            row.nameText:SetText("|cfff2e6cc" .. z.name .. "|r")

            local pct = math.floor(((z.count / grandTotal) * 100) + 0.5)
            row.countText:SetText(string.format("%d |cff8c96a6(%d%%)|r", z.count, pct))
            row:Show()
        else
            row.entry = nil
            row.zoneEntry = nil
            row:Hide()
        end
    end

    for i = visibleRows + 1, #ui.rowButtons do
        ui.rowButtons[i].entry = nil
        ui.rowButtons[i].zoneEntry = nil
        ui.rowButtons[i]:Hide()
    end

    Widgets.UpdateScrollbar(ui.listScrollTrack, visibleRows, totalZones, state.scrollOffset)
end

local function renderRows()
    if state.viewMode == "zones" then
        renderZoneRows()
        return
    end

    local visibleRows = getVisibleRowCount()
    local entries = state.filteredEntries
    local totalEntries = #entries
    local maxOffset = math.max(0, totalEntries - visibleRows)
    state.scrollOffset = math.max(0, math.min(maxOffset, state.scrollOffset))

    local isSearching = Util.Trim(state.searchQuery) ~= ""
    if state.factionFilter and isSearching then
        ui.emptyText:SetText("No " .. state.factionFilter .. " players match '" .. Util.Trim(state.searchQuery) .. "'.")
        ui.hintText:SetText(string.format("%s Â· %d of %d players", state.factionFilter, totalEntries, #state.entries))
    elseif state.factionFilter then
        ui.emptyText:SetText("No " .. state.factionFilter .. " players recorded in this view.")
        ui.hintText:SetText(string.format("Filtering: %s (%d of %d) Â· click bar to clear", state.factionFilter, totalEntries, #state.entries))
    elseif isSearching then
        ui.emptyText:SetText("No players match '" .. Util.Trim(state.searchQuery) .. "'.")
        ui.hintText:SetText(string.format("Showing %d of %d players", totalEntries, #state.entries))
    else
        ui.emptyText:SetText("No global chat recorded yet.\nMessages in General, Trade, LFG, and World will appear here.")
        ui.hintText:SetText("Click a player to view recent messages")
    end
    ui.emptyText:SetShown(totalEntries == 0)

    local topMetric = 1
    for i = 1, #state.entries do
        local m = (state.sortMode == "words") and (state.entries[i].periodWords or 0) or state.entries[i].count
        if m > topMetric then
            topMetric = m
        end
    end

    local grandTotal = math.max(1, state.grandTotal)
    local selectedKey = DetailDrawer.IsShown() and DetailDrawer.GetSelectedPlayerKey() or nil

    for i = 1, visibleRows do
        local row = getOrCreateRow(i)
        local entryIndex = state.scrollOffset + i
        local entry = entries[entryIndex]
        if entry then
            local displayRank = entry.rank or entryIndex
            row.entry = entry
            row.zoneEntry = nil
            row.rank = displayRank

            local r, g, b = Util.GetClassRGB(entry.class)
            local rowWidth = row:GetWidth()
            if not rowWidth or rowWidth <= 0 then
                rowWidth = state.expandedWidth - 30
            end
            local metric = (state.sortMode == "words") and (entry.periodWords or 0) or entry.count
            local barWidth = math.max(4, math.floor((rowWidth * (metric / topMetric)) + 0.5))
            local isSelected = (selectedKey == entry.key)

            row.barR, row.barG, row.barB = r, g, b
            row.isSelected = isSelected
            row.bar:SetWidth(barWidth)
            row.bar:SetVertexColor(r, g, b, isSelected and 0.52 or 0.34)
            row.selectedAccent:SetShown(isSelected)
            if isSelected then
                row.selectedAccent:SetColorTexture(Theme.ACCENT[1], Theme.ACCENT[2], Theme.ACCENT[3], 0.95)
            end

            row.rankText:SetText("#" .. displayRank)

            local hasIcon = Widgets.SetClassIcon(row.classIcon, entry.class)
            row.classIcon:SetShown(hasIcon)

            local friendInfo = Actions.GetFriendInfo(entry.key, entry.player)
            local isFriend = friendInfo ~= nil
            if friendInfo then
                Widgets.SetFriendIcon(row.friendIcon, friendInfo.isBNet)
            end
            row.friendIcon:SetShown(isFriend)
            row.friendIcon:ClearAllPoints()
            if hasIcon then
                row.friendIcon:SetPoint("LEFT", row.classIcon, "RIGHT", 3, 0)
            else
                row.friendIcon:SetPoint("LEFT", row.rankText, "RIGHT", 2, 0)
            end

            row.nameText:ClearAllPoints()
            if isFriend then
                row.nameText:SetPoint("LEFT", row.friendIcon, "RIGHT", 3, 0)
            elseif hasIcon then
                row.nameText:SetPoint("LEFT", row.classIcon, "RIGHT", 4, 0)
            else
                row.nameText:SetPoint("LEFT", row.rankText, "RIGHT", 2, 0)
            end
            row.nameText:SetPoint("RIGHT", row.countText, "LEFT", -8, 0)
            row.nameText:SetText(Util.ColorizeName(entry.name, entry.class))

            if state.sortMode == "words" then
                row.countText:SetText(string.format("%dw |cff8c96a6(%d)|r", entry.periodWords or 0, entry.count))
            elseif state.sortMode == "recent" then
                row.countText:SetText(string.format("%s |cff8c96a6(%d)|r", Util.FormatRelativeTime(entry.lastSeen), entry.count))
            else
                local pct = math.floor(((entry.count / grandTotal) * 100) + 0.5)
                row.countText:SetText(string.format("%d |cff8c96a6(%d%%)|r", entry.count, pct))
            end
            row:Show()
        else
            row.entry = nil
            row.zoneEntry = nil
            row:Hide()
        end
    end

    for i = visibleRows + 1, #ui.rowButtons do
        ui.rowButtons[i].entry = nil
        ui.rowButtons[i].zoneEntry = nil
        ui.rowButtons[i]:Hide()
    end

    Widgets.UpdateScrollbar(ui.listScrollTrack, visibleRows, totalEntries, state.scrollOffset)
end

---@param row YapperRowButton
local function showRowTooltip(row)
    if not GameTooltip then
        return
    end
    local z = row.zoneEntry
    if z then
        local tfLabel = Timeframes.LABELS[state.timeframe] or state.timeframe
        local pct = math.floor(((z.count / math.max(1, state.zoneTotal)) * 100) + 0.5)
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:AddLine(z.name, 1, 1, 1)
        GameTooltip:AddDoubleLine("Messages (" .. tfLabel .. "):", string.format("%d (%d%%)", z.count, pct), 0.72, 0.76, 0.82, 1, 1, 1)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Click to filter players by this zone", 0.45, 0.82, 0.65)
        GameTooltip:Show()
        return
    end

    local entry = row.entry
    if not entry then
        return
    end

    local player = entry.player
    local tfLabel = Timeframes.LABELS[state.timeframe] or state.timeframe
    local filterDesc = tfLabel
    if state.zoneId then
        filterDesc = tfLabel .. " Â· " .. (Store.GetZoneName(state.zoneId) or "Zone")
    elseif state.channelId then
        filterDesc = tfLabel .. " Â· " .. Store.GetChannelName(state.channelId)
    end

    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    local nameHeading = Util.ColorizeName(entry.name, entry.class)
    local friendInfo = Actions.GetFriendInfo(entry.key, entry.player)
    if friendInfo then
        nameHeading = nameHeading .. " " .. Actions.FormatFriendTag(friendInfo)
    end
    GameTooltip:AddLine(nameHeading, 1, 1, 1)
    if friendInfo then
        local statusParts = {}
        if friendInfo.online ~= nil then
            table.insert(statusParts, friendInfo.online and "|cff55e68aOnline|r" or "|cff8c96a6Offline|r")
        end
        if friendInfo.battleTag then
            table.insert(statusParts, "|cff52c8ff" .. friendInfo.battleTag .. "|r")
        end
        if friendInfo.note then
            table.insert(statusParts, "|cfff2e6cc" .. friendInfo.note .. "|r")
        end
        if #statusParts > 0 then
            GameTooltip:AddLine(table.concat(statusParts, "  Â·  "), 0.85, 0.88, 0.94, true)
        end
    end
    if player then
        GameTooltip:AddLine(Util.FormatPlayerSubtitle(player), 0.85, 0.88, 0.94)
        if player.guild and player.guild ~= "" then
            GameTooltip:AddLine("<" .. player.guild .. ">", 0.44, 0.84, 0.54)
        end
        if player.lastArea and player.lastArea ~= "" then
            GameTooltip:AddDoubleLine("Last /who Zone:", player.lastArea, 0.65, 0.70, 0.76, 0.9, 0.94, 1.0)
        end
    end
    GameTooltip:AddDoubleLine(filterDesc .. ":", tostring(entry.count), 0.72, 0.76, 0.82, 1, 1, 1)
    GameTooltip:AddDoubleLine("All-Time:", tostring(entry.totalAll), 0.72, 0.76, 0.82, 1, 1, 1)

    if entry.totalAll > 0 then
        local avgChars = math.floor((entry.chars / entry.totalAll) + 0.5)
        local avgWords = math.floor(((entry.words / entry.totalAll) * 10) + 0.5) / 10
        GameTooltip:AddDoubleLine("Avg Length:", string.format("%d chars / %.1f words", avgChars, avgWords), 0.72, 0.76, 0.82, 0.9, 0.9, 0.9)
    end

    local breakdown = Store.GetPlayerChannelBreakdown(entry.key, state.timeframe)
    if #breakdown > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Channels (" .. tfLabel .. "):", 0.55, 0.78, 0.92)
        for i = 1, math.min(#breakdown, 5) do
            GameTooltip:AddDoubleLine("  " .. breakdown[i].name, tostring(breakdown[i].count), 0.82, 0.85, 0.90, 1, 1, 1)
        end
    end

    local zones = Store.GetPlayerZoneBreakdown(entry.key, state.timeframe)
    if #zones > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Zones (" .. tfLabel .. "):", 0.55, 0.78, 0.92)
        for i = 1, math.min(#zones, 4) do
            GameTooltip:AddDoubleLine("  " .. zones[i].name, tostring(zones[i].count), 0.82, 0.85, 0.90, 1, 1, 1)
        end
    end

    if player then
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("Last Seen:", Util.FormatRelativeTime(player.lastSeen), 0.65, 0.70, 0.76, 0.85, 0.88, 0.92)
        GameTooltip:AddDoubleLine("Saved Messages:", tostring((player.messages and #player.messages) or 0), 0.65, 0.70, 0.76, 0.85, 0.88, 0.92)
    end

    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click to inspect recent messages", 0.45, 0.82, 0.65)
    GameTooltip:Show()
end

local function populateChannelDropdown()
    if not ui.channelDropdown then
        return
    end
    local items = { { id = nil, name = nil, label = "All Channels" } }
    for _, ch in ipairs(Store.GetChannelsSorted()) do
        local isMuted = Store.IsChannelMuted(ch.name)
        local displayName = isMuted and ("|cff6e7684" .. ch.name .. "|r") or ch.name
        table.insert(items, {
            id = ch.id,
            name = ch.name,
            muted = isMuted,
            label = string.format("%s |cff8c96a6(%d)|r", displayName, ch.total),
        })
    end

    local itemHeight = 20
    local padding = 6
    ui.channelDropdown:SetHeight((#items * itemHeight) + (padding * 2))

    for i = 1, #items do
        local btn = ui.dropdownButtons[i]
        if not btn then
            btn = CreateFrame("Button", nil, ui.channelDropdown) --[[@as YapperDropdownButton]]
            btn:SetHeight(itemHeight)

            local bg = btn:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(btn)
            bg:SetColorTexture(0, 0, 0, 0)
            btn._bg = bg

            local muteBtn = CreateFrame("Button", nil, btn)
            muteBtn:SetSize(38, itemHeight - 2)
            muteBtn:SetPoint("RIGHT", btn, "RIGHT", -3, 0)

            local muteLabel = muteBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            muteLabel:SetPoint("CENTER", muteBtn, "CENTER", 0, 0)
            btn._muteBtn = muteBtn
            btn._muteLabel = muteLabel

            muteBtn:SetScript("OnEnter", function()
                if btn._channelName and not Store.IsChannelMuted(btn._channelName) then
                    muteLabel:SetTextColor(0.95, 0.72, 0.45)
                else
                    muteLabel:SetTextColor(1, 1, 1)
                end
            end)
            muteBtn:SetScript("OnLeave", function()
                if btn._channelName and Store.IsChannelMuted(btn._channelName) then
                    muteLabel:SetTextColor(0.90, 0.55, 0.30)
                else
                    muteLabel:SetTextColor(0.50, 0.56, 0.65)
                end
            end)
            muteBtn:SetScript("OnClick", function()
                if btn._channelName then
                    Store.ToggleChannelMuted(btn._channelName)
                    populateChannelDropdown()
                    UI.Refresh()
                end
            end)
            Widgets.AttachTooltip(
                muteBtn,
                function()
                    if btn._channelName and Store.IsChannelMuted(btn._channelName) then
                        return "Unhide Channel"
                    end
                    return "Hide from All Channels"
                end,
                "Excludes this channel from the All Channels total without deleting data. You can still select it directly.",
                "ANCHOR_RIGHT"
            )

            local text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            text:SetPoint("LEFT", btn, "LEFT", 8, 0)
            text:SetPoint("RIGHT", muteBtn, "LEFT", -4, 0)
            text:SetJustifyH("LEFT")
            text:SetWordWrap(false)
            btn._text = text

            btn:SetScript("OnEnter", function(self)
                self._bg:SetColorTexture(0.42, 0.30, 0.14, 0.65)
            end)
            btn:SetScript("OnLeave", function(self)
                if not state.zoneId and state.channelId == self._channelId then
                    self._bg:SetColorTexture(0.30, 0.21, 0.10, 0.55)
                else
                    self._bg:SetColorTexture(0, 0, 0, 0)
                end
            end)
            btn:SetScript("OnClick", function(self)
                state.channelId = self._channelId
                state.zoneId = nil
                state.scrollOffset = 0
                hideChannelDropdown()
                DetailDrawer.SetZoneFilter(nil)
                UI.Refresh()
            end)

            ui.dropdownButtons[i] = btn
        end

        local spec = items[i]
        btn._channelId = spec.id
        btn._channelName = spec.name
        btn._text:SetText(spec.label)
        if spec.name and btn._muteBtn and btn._muteLabel then
            btn._muteBtn:Show()
            if spec.muted then
                btn._muteLabel:SetText("muted")
                btn._muteLabel:SetTextColor(0.90, 0.55, 0.30)
            else
                btn._muteLabel:SetText("hide")
                btn._muteLabel:SetTextColor(0.50, 0.56, 0.65)
            end
        elseif btn._muteBtn then
            btn._muteBtn:Hide()
        end

        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", ui.channelDropdown, "TOPLEFT", 5, -padding - ((i - 1) * itemHeight))
        btn:SetPoint("TOPRIGHT", ui.channelDropdown, "TOPRIGHT", -5, -padding - ((i - 1) * itemHeight))
        if not state.zoneId and state.channelId == spec.id then
            btn._bg:SetColorTexture(0.30, 0.21, 0.10, 0.55)
        else
            btn._bg:SetColorTexture(0, 0, 0, 0)
        end
        btn:Show()
    end

    for i = #items + 1, #ui.dropdownButtons do
        ui.dropdownButtons[i]:Hide()
    end
end

local function anchorMainToTopLeft()
    Widgets.AnchorToTopLeft(ui.mainFrame, Store.SaveWindowPosition)
end

---@param collapsed boolean
---@param skipPersist? boolean
local function applyCollapsedState(collapsed, skipPersist)
    state.collapsed = collapsed and true or false
    if not ui.mainFrame then
        return
    end

    if not skipPersist then
        anchorMainToTopLeft()
        Store.SetWindowCollapsed(state.collapsed)
    end

    if state.collapsed then
        if ui.searchBox and ui.searchBox.editBox then
            ui.searchBox.editBox:ClearFocus()
        end
        hideChannelDropdown()
        DetailDrawer.Hide()
        if ui.bodyFrame then
            ui.bodyFrame:Hide()
        end
        ui.mainFrame:SetHeight(Layout.TITLE_HEIGHT + 8)
    else
        ui.mainFrame:SetHeight(state.expandedHeight or Layout.MAIN_HEIGHT)
        if ui.bodyFrame then
            ui.bodyFrame:Show()
        end
    end

    if ui.collapseBtn and ui.collapseBtn._label then
        ui.collapseBtn._label:SetText(state.collapsed and "+" or "-")
    end

    if not state.collapsed and not skipPersist then
        UI.Refresh()
    end
end

local function buildTitleBar(parent)
    local titleBar = Widgets.CreateHeaderBar(parent, Layout.TITLE_HEIGHT)
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    titleBar:SetScript("OnDragStart", function()
        hideChannelDropdown()
        ui.mainFrame:StartMoving()
    end)
    titleBar:SetScript("OnDragStop", function()
        ui.mainFrame:StopMovingOrSizing()
        anchorMainToTopLeft()
        DetailDrawer.Reposition()
    end)
    titleBar:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then
            return
        end
        local now = GetTime()
        if self._lastClick and (now - self._lastClick) < 0.35 then
            self._lastClick = nil
            applyCollapsedState(not state.collapsed)
        else
            self._lastClick = now
        end
    end)

    local icon = titleBar:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", titleBar, "LEFT", 7, 0)
    icon:SetTexture(Config.ICON_PATH)
    ui.titleIcon = icon

    local titleText = titleBar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleText:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    titleText:SetJustifyH("LEFT")
    titleText:SetWordWrap(false)
    titleText:SetText("Yapper - Analytics")
    titleText:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])

    local closeBtn = Widgets.CreateCloseButton(titleBar, function()
        UI.Hide()
    end)
    closeBtn:SetPoint("RIGHT", titleBar, "RIGHT", -4, 0)
    Widgets.AttachTooltip(closeBtn, "Close", "Hides Yapper - Analytics. Reopen anytime via /yap or the minimap icon.")

    ui.collapseBtn = Widgets.CreateTitleButton(titleBar, "-", Theme.CONTROL_HOVER, function()
        applyCollapsedState(not state.collapsed)
    end)
    ui.collapseBtn:SetPoint("RIGHT", closeBtn, "LEFT", -2, 0)
    Widgets.AttachTooltip(
        ui.collapseBtn,
        function()
            return state.collapsed and "Expand" or "Minimize"
        end,
        "Collapses Yapper - Analytics to its title bar (you can also double-click the title bar)."
    )

    local settingsBtn = Widgets.CreateTitleIconButton(titleBar, "Interface\\Buttons\\UI-OptionsButton", Theme.CONTROL_HOVER, function()
        if ns.UI and ns.UI.SettingsWindow then
            ns.UI.SettingsWindow.Toggle()
        end
    end)
    settingsBtn:SetPoint("RIGHT", ui.collapseBtn, "LEFT", -2, 0)
    Widgets.AttachTooltip(settingsBtn, "Yapper Settings", "Open chat, appearance, and storage settings (/yap settings).")

    ui.chatBtn = Widgets.CreateActionButton(titleBar, "Chat", function()
        if ns.UI and ns.UI.ChatWindow then
            ns.UI.ChatWindow.Toggle()
        end
    end)
    ui.chatBtn:SetSize(40, 19)
    ui.chatBtn:SetPoint("RIGHT", settingsBtn, "LEFT", -4, 0)
    Widgets.AttachTooltip(
        ui.chatBtn,
        "Yapper - Chat",
        "Open the dedicated two-pane Yapper - Chat window for live channels, DMs, and Party threads (/yap chat)."
    )

    ui.titleTotalText = titleBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.titleTotalText:SetPoint("RIGHT", ui.chatBtn, "LEFT", -6, 0)
    ui.titleTotalText:SetText("0 msgs")
    ui.titleTotalText:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
    ui.titleText = titleText
    titleText:SetPoint("RIGHT", ui.titleTotalText, "LEFT", -6, 0)

    return titleBar
end

local function buildTimeframeTabs(parent)
    local tabBar = CreateFrame("Frame", nil, parent)
    tabBar:SetPoint("TOPLEFT", parent, "TOPLEFT", 10, -6)
    tabBar:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -10, -6)
    tabBar:SetHeight(Layout.TABS_HEIGHT)
    ui.tabBarFrame = tabBar

    for _, key in ipairs(Timeframes.ORDER) do
        local btn = CreateFrame("Button", nil, tabBar) --[[@as YapperTabButton]]
        btn:SetHeight(Layout.TABS_HEIGHT)

        local bg = btn:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(btn)
        Widgets.SetColor(bg, Theme.TAB_IDLE)
        btn._bg = bg
        Widgets.AddBorder(btn, Theme.BORDER_SUBTLE)

        local accent = btn:CreateTexture(nil, "ARTWORK")
        accent:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
        accent:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
        accent:SetHeight(2)
        Widgets.SetColor(accent, Theme.ACCENT)
        accent:Hide()
        btn._accent = accent

        local label = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetPoint("CENTER", btn, "CENTER", 0, 0)
        label:SetText(Timeframes.LABELS[key] or key)
        btn._label = label

        btn:SetScript("OnEnter", function()
            if state.timeframe ~= key then
                Widgets.SetColor(bg, Theme.TAB_HOVER)
                label:SetTextColor(0.92, 0.95, 1.0)
            end
        end)
        btn:SetScript("OnLeave", updateTabsVisual)
        btn:SetScript("OnClick", function()
            state.timeframe = key
            state.scrollOffset = 0
            hideChannelDropdown()
            UI.Refresh()
        end)

        ui.tabButtons[key] = btn
    end

    layoutTabs()
    return tabBar
end

local function buildChannelFilter(parent, anchorBelow)
    local filterRow = CreateFrame("Frame", nil, parent)
    filterRow:SetPoint("TOPLEFT", anchorBelow, "BOTTOMLEFT", 0, -5)
    filterRow:SetPoint("TOPRIGHT", anchorBelow, "BOTTOMRIGHT", 0, -5)
    filterRow:SetHeight(Layout.FILTER_HEIGHT)

    local modeSpecs = {
        { key = "players", label = "Players", width = 50 },
        { key = "zones", label = "Zones", width = 44 },
    }
    local modeGap = 2
    local modeGroupWidth = 0
    for i = 1, #modeSpecs do
        modeGroupWidth = modeGroupWidth + modeSpecs[i].width
        if i > 1 then
            modeGroupWidth = modeGroupWidth + modeGap
        end
    end

    local rightOffset = 0
    for i = #modeSpecs, 1, -1 do
        local spec = modeSpecs[i]
        local btn = CreateFrame("Button", nil, filterRow) --[[@as YapperTabButton]]
        btn:SetSize(spec.width, Layout.FILTER_HEIGHT)
        btn:SetPoint("RIGHT", filterRow, "RIGHT", -rightOffset, 0)
        rightOffset = rightOffset + spec.width + modeGap

        local bg = btn:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(btn)
        Widgets.SetColor(bg, Theme.TAB_IDLE)
        btn._bg = bg
        Widgets.AddBorder(btn, Theme.BORDER_SUBTLE)

        local accent = btn:CreateTexture(nil, "ARTWORK")
        accent:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
        accent:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
        accent:SetHeight(2)
        Widgets.SetColor(accent, Theme.ACCENT)
        accent:Hide()
        btn._accent = accent

        local label = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetPoint("CENTER", btn, "CENTER", 0, 0)
        label:SetText(spec.label)
        btn._label = label

        btn:SetScript("OnEnter", function()
            if state.viewMode ~= spec.key then
                Widgets.SetColor(bg, Theme.TAB_HOVER)
                label:SetTextColor(0.92, 0.95, 1.0)
            end
        end)
        btn:SetScript("OnLeave", updateModeVisual)
        btn:SetScript("OnClick", function()
            if state.viewMode ~= spec.key then
                state.viewMode = spec.key --[[@as YapperViewMode]]
                state.scrollOffset = 0
                hideChannelDropdown()
                UI.Refresh()
            end
        end)

        ui.modeButtons[spec.key] = btn
    end

    ui.channelButton = CreateFrame("Button", nil, filterRow) --[[@as YapperStyledButton]]
    ui.channelButton:SetPoint("TOPLEFT", filterRow, "TOPLEFT", 0, 0)
    ui.channelButton:SetPoint("BOTTOMRIGHT", filterRow, "BOTTOMRIGHT", -(modeGroupWidth + 4), 0)
    Widgets.StylePanel(ui.channelButton, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    ui.channelButtonText = ui.channelButton:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.channelButtonText:SetPoint("LEFT", ui.channelButton, "LEFT", 7, 0)
    ui.channelButtonText:SetPoint("RIGHT", ui.channelButton, "RIGHT", -20, 0)
    ui.channelButtonText:SetJustifyH("LEFT")
    ui.channelButtonText:SetWordWrap(false)

    ui.channelArrowText = ui.channelButton:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ui.channelArrowText:SetPoint("RIGHT", ui.channelButton, "RIGHT", -6, 0)
    ui.channelArrowText:SetText("v")
    ui.channelArrowText:SetTextColor(0.65, 0.72, 0.80)

    ui.clearFilterBtn = CreateFrame("Button", nil, ui.channelButton)
    ui.clearFilterBtn:SetSize(18, 18)
    ui.clearFilterBtn:SetPoint("RIGHT", ui.channelButton, "RIGHT", -2, 0)
    ui.clearFilterBtn:Hide()

    local clearFilterLabel = ui.clearFilterBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    clearFilterLabel:SetPoint("CENTER", ui.clearFilterBtn, "CENTER", 0, 0)
    clearFilterLabel:SetText("x")
    clearFilterLabel:SetTextColor(0.70, 0.76, 0.84)

    ui.clearFilterBtn:SetScript("OnEnter", function()
        clearFilterLabel:SetTextColor(1, 1, 1)
    end)
    ui.clearFilterBtn:SetScript("OnLeave", function()
        clearFilterLabel:SetTextColor(0.70, 0.76, 0.84)
    end)
    ui.clearFilterBtn:SetScript("OnClick", function()
        state.channelId = nil
        state.zoneId = nil
        state.scrollOffset = 0
        hideChannelDropdown()
        DetailDrawer.SetZoneFilter(nil)
        UI.Refresh()
    end)
    Widgets.AttachTooltip(ui.clearFilterBtn, "Clear Filter", "Return to All Channels.")

    ui.channelButton:SetScript("OnEnter", function()
        if state.viewMode == "players" then
            Widgets.SetColor(ui.channelButton._bg, Theme.CONTROL_HOVER)
        end
    end)
    ui.channelButton:SetScript("OnLeave", function()
        Widgets.SetColor(ui.channelButton._bg, Theme.CONTROL_BG)
    end)
    ui.channelButton:SetScript("OnClick", function()
        if state.viewMode ~= "players" then
            return
        end
        if ui.channelDropdown:IsShown() then
            ui.channelDropdown:Hide()
        else
            populateChannelDropdown()
            ui.channelDropdown:Show()
        end
    end)

    return filterRow
end

local function showFactionTooltip(owner)
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Faction Split", Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    GameTooltip:AddDoubleLine("Alliance:", tostring(ui.lastFactionSplit.alliance), Theme.ALLIANCE_TEXT[1], Theme.ALLIANCE_TEXT[2], Theme.ALLIANCE_TEXT[3], 1, 1, 1)
    GameTooltip:AddDoubleLine("Horde:", tostring(ui.lastFactionSplit.horde), Theme.HORDE_TEXT[1], Theme.HORDE_TEXT[2], Theme.HORDE_TEXT[3], 1, 1, 1)
    if ui.lastFactionSplit.unknown > 0 then
        GameTooltip:AddDoubleLine("Unknown:", tostring(ui.lastFactionSplit.unknown), 0.65, 0.70, 0.76, 0.85, 0.85, 0.85)
    end
    GameTooltip:AddLine(" ")
    if state.factionFilter then
        GameTooltip:AddLine("Filtering: " .. state.factionFilter .. " â€” click again to show both", 0.45, 0.82, 0.65)
    else
        GameTooltip:AddLine("Click left for Alliance Â· Click right for Horde", 0.45, 0.82, 0.65)
    end
    GameTooltip:Show()
end

local function toggleFactionFilter(faction)
    if state.factionFilter == faction then
        state.factionFilter = nil
    else
        state.factionFilter = faction
        if state.viewMode == "zones" then
            state.viewMode = "players"
        end
    end
    state.scrollOffset = 0
    hideChannelDropdown()
    UI.Refresh()
    if GameTooltip and GameTooltip:IsShown() then
        showFactionTooltip(ui.factionBarFrame)
    end
end

local function renderFactionBar()
    if not ui.factionBarFrame then
        return
    end
    local split = Store.ComputeFactionSplit(state.entries)
    ui.lastFactionSplit = split

    local known = split.alliance + split.horde
    local innerWidth = math.max(1, (ui.factionBarFrame:GetWidth() or (state.expandedWidth - 20)) - 2)
    local halfWidth = math.floor(innerWidth * 0.5)

    if ui.allianceHitBtn and ui.hordeHitBtn then
        ui.allianceHitBtn:SetWidth(halfWidth)
        ui.hordeHitBtn:SetWidth(innerWidth - halfWidth)
    end

    if known == 0 then
        ui.allianceBarFill:Hide()
        ui.hordeBarFill:Hide()
        ui.allianceIconTex:Hide()
        ui.hordeIconTex:Hide()
        ui.allianceLabel:Hide()
        ui.hordeLabel:Hide()
        ui.factionEmptyLabel:Show()
        return
    end

    ui.factionEmptyLabel:Hide()
    ui.allianceIconTex:Show()
    ui.hordeIconTex:Show()
    ui.allianceLabel:Show()
    ui.hordeLabel:Show()

    local aPct = math.floor(((split.alliance / known) * 100) + 0.5)
    local hPct = 100 - aPct
    local aWidth = math.floor((innerWidth * (split.alliance / known)) + 0.5)
    local hWidth = innerWidth - aWidth

    local aAlpha = (state.factionFilter == "Horde") and 0.18 or ((state.factionFilter == "Alliance") and 0.95 or Theme.ALLIANCE_BAR[4])
    local hAlpha = (state.factionFilter == "Alliance") and 0.18 or ((state.factionFilter == "Horde") and 0.95 or Theme.HORDE_BAR[4])

    if aWidth > 0 then
        ui.allianceBarFill:SetWidth(aWidth)
        ui.allianceBarFill:SetVertexColor(Theme.ALLIANCE_BAR[1], Theme.ALLIANCE_BAR[2], Theme.ALLIANCE_BAR[3], aAlpha)
        ui.allianceBarFill:Show()
    else
        ui.allianceBarFill:Hide()
    end
    if hWidth > 0 then
        ui.hordeBarFill:SetWidth(hWidth)
        ui.hordeBarFill:SetVertexColor(Theme.HORDE_BAR[1], Theme.HORDE_BAR[2], Theme.HORDE_BAR[3], hAlpha)
        ui.hordeBarFill:Show()
    else
        ui.hordeBarFill:Hide()
    end

    if state.factionFilter == "Horde" then
        ui.allianceIconTex:SetAlpha(0.35)
        ui.allianceLabel:SetTextColor(0.45, 0.50, 0.58)
    else
        ui.allianceIconTex:SetAlpha(1.0)
        ui.allianceLabel:SetTextColor(Theme.ALLIANCE_TEXT[1], Theme.ALLIANCE_TEXT[2], Theme.ALLIANCE_TEXT[3])
    end

    if state.factionFilter == "Alliance" then
        ui.hordeIconTex:SetAlpha(0.35)
        ui.hordeLabel:SetTextColor(0.55, 0.45, 0.45)
    else
        ui.hordeIconTex:SetAlpha(1.0)
        ui.hordeLabel:SetTextColor(Theme.HORDE_TEXT[1], Theme.HORDE_TEXT[2], Theme.HORDE_TEXT[3])
    end

    local aPrefix = (state.factionFilter == "Alliance") and "|cffffd100*|r " or ""
    local hSuffix = (state.factionFilter == "Horde") and " |cffffd100*|r" or ""
    ui.allianceLabel:SetText(string.format("%s%d%% (%d)", aPrefix, aPct, split.alliance))
    ui.hordeLabel:SetText(string.format("(%d) %d%%%s", split.horde, hPct, hSuffix))
end

local function buildFactionBar(parent, anchorBelow)
    ui.factionBarFrame = CreateFrame("Frame", nil, parent)
    ui.factionBarFrame:SetPoint("TOPLEFT", anchorBelow, "BOTTOMLEFT", 0, -4)
    ui.factionBarFrame:SetPoint("TOPRIGHT", anchorBelow, "BOTTOMRIGHT", 0, -4)
    ui.factionBarFrame:SetHeight(Layout.FACTION_BAR_HEIGHT)
    ui.factionBarFrame:EnableMouse(true)
    Widgets.StylePanel(ui.factionBarFrame, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    ui.allianceBarFill = ui.factionBarFrame:CreateTexture(nil, "ARTWORK")
    ui.allianceBarFill:SetPoint("TOPLEFT", ui.factionBarFrame, "TOPLEFT", 1, -1)
    ui.allianceBarFill:SetPoint("BOTTOMLEFT", ui.factionBarFrame, "BOTTOMLEFT", 1, 1)
    ui.allianceBarFill:SetTexture(Theme.STATUSBAR_TEXTURE)
    ui.allianceBarFill:SetVertexColor(Theme.ALLIANCE_BAR[1], Theme.ALLIANCE_BAR[2], Theme.ALLIANCE_BAR[3], Theme.ALLIANCE_BAR[4])
    ui.allianceBarFill:Hide()

    ui.hordeBarFill = ui.factionBarFrame:CreateTexture(nil, "ARTWORK")
    ui.hordeBarFill:SetPoint("TOPRIGHT", ui.factionBarFrame, "TOPRIGHT", -1, -1)
    ui.hordeBarFill:SetPoint("BOTTOMRIGHT", ui.factionBarFrame, "BOTTOMRIGHT", -1, 1)
    ui.hordeBarFill:SetTexture(Theme.STATUSBAR_TEXTURE)
    ui.hordeBarFill:SetVertexColor(Theme.HORDE_BAR[1], Theme.HORDE_BAR[2], Theme.HORDE_BAR[3], Theme.HORDE_BAR[4])
    ui.hordeBarFill:Hide()

    ui.allianceIconTex = ui.factionBarFrame:CreateTexture(nil, "OVERLAY")
    ui.allianceIconTex:SetSize(12, 12)
    ui.allianceIconTex:SetPoint("LEFT", ui.factionBarFrame, "LEFT", 5, 0)
    Widgets.SetFactionIcon(ui.allianceIconTex, "Alliance")
    ui.allianceIconTex:Hide()

    ui.hordeIconTex = ui.factionBarFrame:CreateTexture(nil, "OVERLAY")
    ui.hordeIconTex:SetSize(12, 12)
    ui.hordeIconTex:SetPoint("RIGHT", ui.factionBarFrame, "RIGHT", -5, 0)
    Widgets.SetFactionIcon(ui.hordeIconTex, "Horde")
    ui.hordeIconTex:Hide()

    ui.allianceLabel = ui.factionBarFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.allianceLabel:SetPoint("LEFT", ui.allianceIconTex, "RIGHT", 4, 0)
    ui.allianceLabel:SetTextColor(Theme.ALLIANCE_TEXT[1], Theme.ALLIANCE_TEXT[2], Theme.ALLIANCE_TEXT[3])
    ui.allianceLabel:Hide()

    ui.hordeLabel = ui.factionBarFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.hordeLabel:SetPoint("RIGHT", ui.hordeIconTex, "LEFT", -4, 0)
    ui.hordeLabel:SetTextColor(Theme.HORDE_TEXT[1], Theme.HORDE_TEXT[2], Theme.HORDE_TEXT[3])
    ui.hordeLabel:Hide()

    ui.factionEmptyLabel = ui.factionBarFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.factionEmptyLabel:SetPoint("CENTER", ui.factionBarFrame, "CENTER", 0, 0)
    ui.factionEmptyLabel:SetText("Alliance vs Horde")

    ui.allianceHitBtn = CreateFrame("Button", nil, ui.factionBarFrame)
    ui.allianceHitBtn:SetPoint("TOPLEFT", ui.factionBarFrame, "TOPLEFT", 1, -1)
    ui.allianceHitBtn:SetPoint("BOTTOMLEFT", ui.factionBarFrame, "BOTTOMLEFT", 1, 1)
    ui.allianceHitBtn:SetScript("OnEnter", function() showFactionTooltip(ui.factionBarFrame) end)
    ui.allianceHitBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    ui.allianceHitBtn:SetScript("OnClick", function()
        toggleFactionFilter("Alliance")
    end)

    ui.hordeHitBtn = CreateFrame("Button", nil, ui.factionBarFrame)
    ui.hordeHitBtn:SetPoint("TOPRIGHT", ui.factionBarFrame, "TOPRIGHT", -1, -1)
    ui.hordeHitBtn:SetPoint("BOTTOMRIGHT", ui.factionBarFrame, "BOTTOMRIGHT", -1, 1)
    ui.hordeHitBtn:SetScript("OnEnter", function() showFactionTooltip(ui.factionBarFrame) end)
    ui.hordeHitBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    ui.hordeHitBtn:SetScript("OnClick", function()
        toggleFactionFilter("Horde")
    end)

    return ui.factionBarFrame
end

local function buildLeaderboardList(parent, anchorBelow)
    local listFrame = CreateFrame("Frame", nil, parent)
    listFrame:SetPoint("TOPLEFT", anchorBelow, "BOTTOMLEFT", 0, -6)
    listFrame:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -10, 22)
    listFrame:EnableMouseWheel(true)
    ui.listFrameRef = listFrame

    listFrame:SetScript("OnMouseWheel", function(_, delta)
        local itemCount = (state.viewMode == "zones") and #state.filteredZoneEntries or #state.filteredEntries
        local maxOffset = math.max(0, itemCount - getVisibleRowCount())
        if maxOffset == 0 then
            return
        end
        state.scrollOffset = math.max(0, math.min(maxOffset, state.scrollOffset - delta))
        renderRows()
    end)

    ui.listScrollTrack = Widgets.CreateScrollbar(listFrame, 6, function(ratio)
        local itemCount = (state.viewMode == "zones") and #state.filteredZoneEntries or #state.filteredEntries
        local maxOffset = math.max(0, itemCount - getVisibleRowCount())
        local nextOffset = math.floor((ratio * maxOffset) + 0.5)
        if nextOffset ~= state.scrollOffset then
            state.scrollOffset = nextOffset
            renderRows()
        end
    end)
    ui.listScrollTrack:SetPoint("TOPRIGHT", listFrame, "TOPRIGHT", 0, 0)
    ui.listScrollTrack:SetPoint("BOTTOMRIGHT", listFrame, "BOTTOMRIGHT", 0, 0)

    getOrCreateRow = function(i)
        local existing = ui.rowButtons[i]
        if existing then
            return existing
        end

        local row = CreateFrame("Button", nil, listFrame) --[[@as YapperRowButton]]
        row:SetHeight(Layout.ROW_HEIGHT)
        row:SetPoint("TOPLEFT", listFrame, "TOPLEFT", 0, -((i - 1) * Layout.ROW_PITCH))
        row:SetPoint("TOPRIGHT", listFrame, "TOPRIGHT", -10, -((i - 1) * Layout.ROW_PITCH))

        local rowBg = row:CreateTexture(nil, "BACKGROUND")
        rowBg:SetAllPoints(row)
        Widgets.SetColor(rowBg, Theme.ROW_BG)

        local bar = row:CreateTexture(nil, "ARTWORK")
        bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
        bar:SetWidth(4)
        bar:SetTexture(Theme.STATUSBAR_TEXTURE)
        bar:SetVertexColor(0.72, 0.56, 0.24, 0.35)
        row.bar = bar

        local selectedAccent = row:CreateTexture(nil, "OVERLAY")
        selectedAccent:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        selectedAccent:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
        selectedAccent:SetWidth(2)
        selectedAccent:Hide()
        row.selectedAccent = selectedAccent

        local rankText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        rankText:SetPoint("LEFT", row, "LEFT", 6, 0)
        rankText:SetWidth(32)
        rankText:SetJustifyH("LEFT")
        rankText:SetTextColor(0.62, 0.68, 0.76)
        row.rankText = rankText

        local classIcon = row:CreateTexture(nil, "OVERLAY")
        classIcon:SetSize(14, 14)
        classIcon:SetPoint("LEFT", rankText, "RIGHT", 1, 0)
        classIcon:Hide()
        row.classIcon = classIcon

        local friendIcon = row:CreateTexture(nil, "OVERLAY")
        friendIcon:SetSize(12, 12)
        friendIcon:SetPoint("LEFT", classIcon, "RIGHT", 3, 0)
        Widgets.SetFriendIcon(friendIcon, false)
        friendIcon:Hide()
        row.friendIcon = friendIcon

        local countText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        countText:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        countText:SetJustifyH("RIGHT")
        row.countText = countText

        local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        nameText:SetPoint("LEFT", classIcon, "RIGHT", 4, 0)
        nameText:SetPoint("RIGHT", countText, "LEFT", -8, 0)
        nameText:SetJustifyH("LEFT")
        nameText:SetWordWrap(false)
        row.nameText = nameText

        row:SetScript("OnEnter", function(self)
            if self.entry or self.zoneEntry then
                self.bar:SetVertexColor(self.barR or 0.72, self.barG or 0.56, self.barB or 0.24, 0.62)
                showRowTooltip(self)
            end
        end)
        row:SetScript("OnLeave", function(self)
            if self.entry or self.zoneEntry then
                local baseAlpha = self.zoneEntry and 0.42 or (self.isSelected and 0.52 or 0.34)
                self.bar:SetVertexColor(self.barR or 0.72, self.barG or 0.56, self.barB or 0.24, baseAlpha)
            end
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
        row:SetScript("OnClick", function(self)
            hideChannelDropdown()
            if self.zoneEntry then
                state.zoneId = self.zoneEntry.id
                state.channelId = nil
                state.viewMode = "players"
                state.scrollOffset = 0
                DetailDrawer.SetZoneFilter(state.zoneId)
                UI.Refresh()
                return
            end
            if not self.entry then
                return
            end
            if DetailDrawer.IsShown() and DetailDrawer.GetSelectedPlayerKey() == self.entry.key then
                DetailDrawer.Hide()
            else
                DetailDrawer.ShowPlayer(self.entry.key, state.zoneId, state.searchQuery)
            end
            renderRows()
        end)

        row:Hide()
        ui.rowButtons[i] = row
        return row
    end

    for i = 1, Layout.VISIBLE_ROWS do
        getOrCreateRow(i)
    end

    ui.emptyText = listFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.emptyText:SetPoint("CENTER", listFrame, "CENTER", 0, 8)
    ui.emptyText:SetPoint("LEFT", listFrame, "LEFT", 14, 0)
    ui.emptyText:SetPoint("RIGHT", listFrame, "RIGHT", -18, 0)
    ui.emptyText:SetJustifyH("CENTER")
    ui.emptyText:SetText("No global chat recorded yet.\nMessages in General, Trade, LFG, and World will appear here.")

    ui.hintText = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.hintText:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 10, 7)
    ui.hintText:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -22, 7)
    ui.hintText:SetJustifyH("LEFT")
    ui.hintText:SetWordWrap(false)
    ui.hintText:SetText("Click a player to view recent messages")
end

function UI.UpdateChatUnreadBadge()
    if not ui.chatBtn or not ui.chatBtn._label then
        return
    end
    local unread = Store.GetTotalUnread()
    if unread > 0 then
        local countStr = (unread > 99) and "99+" or tostring(unread)
        ui.chatBtn._label:SetText("Chat |cffffd100(" .. countStr .. ")|r")
        ui.chatBtn:SetWidth(60)
    else
        ui.chatBtn._label:SetText("Chat")
        ui.chatBtn:SetWidth(40)
    end
end

local function syncTitleBarLayout()
    if not ui.mainFrame or not ui.titleText or not ui.titleIcon or not ui.titleTotalText or not ui.chatBtn then
        return
    end
    local showCount = (ui.mainFrame:GetWidth() or Layout.MAIN_WIDTH) >= 348
    ui.titleTotalText:SetShown(showCount)
    ui.titleText:ClearAllPoints()
    ui.titleText:SetPoint("LEFT", ui.titleIcon, "RIGHT", 6, 0)
    if showCount then
        ui.titleText:SetPoint("RIGHT", ui.titleTotalText, "LEFT", -6, 0)
    else
        ui.titleText:SetPoint("RIGHT", ui.chatBtn, "LEFT", -6, 0)
    end
end

function UI.Refresh()
    UI.UpdateChatUnreadBadge()
    if not ui.mainFrame or not ui.mainFrame:IsShown() then
        DetailDrawer.Refresh()
        return
    end
    syncTitleBarLayout()

    local entries, grandTotal = Store.GetLeaderboard(state.timeframe, state.channelId, state.zoneId, state.sortMode)
    state.entries = entries
    state.grandTotal = grandTotal

    local zoneEntries, zoneTotal = Store.GetZonesBreakdown(state.timeframe)
    state.zoneEntries = zoneEntries
    state.zoneTotal = zoneTotal

    applySearchFilter()

    if ui.searchBox then
        ui.searchBox:SetPlaceholder(state.viewMode == "zones" and "Search zones..." or "Search name, class, guild, msg...")
    end

    local headerTotal = (state.viewMode == "zones") and zoneTotal or grandTotal
    ui.titleTotalText:SetText(string.format("%d msgs", headerTotal))

    if state.collapsed then
        return
    end

    updateTabsVisual()
    updateModeVisual()
    updateChannelButtonText()
    updateSortButtonText()
    renderFactionBar()
    renderRows()
    DetailDrawer.Refresh()
end

---@param playerKey string
function UI.OpenPlayerProfile(playerKey)
    if type(playerKey) ~= "string" or playerKey == "" then
        return
    end
    local anchor = nil
    if ui.mainFrame and ui.mainFrame:IsShown() then
        anchor = ui.mainFrame
    elseif _G["YapperChatFrame"] and _G["YapperChatFrame"]:IsShown() then
        anchor = _G["YapperChatFrame"]
    end
    DetailDrawer.ShowPlayer(playerKey, nil, "", anchor)
    if ui.mainFrame and ui.mainFrame:IsShown() then
        renderRows()
    end
end

function UI.ClearSelection()
    DetailDrawer.Hide()
    renderRows()
end

function UI.ResetFilters()
    state.channelId = nil
    state.zoneId = nil
    state.factionFilter = nil
    state.searchQuery = ""
    state.scrollOffset = 0
    if ui.searchBox then
        ui.searchBox:Clear()
    end
    hideChannelDropdown()
    DetailDrawer.Hide()
end

function UI.Show()
    if not ui.mainFrame then
        return
    end
    ui.mainFrame:Show()
    Store.SetWindowShown(true)
    UI.Refresh()
end

function UI.Hide()
    if not ui.mainFrame then
        return
    end
    if ui.searchBox and ui.searchBox.editBox then
        ui.searchBox.editBox:ClearFocus()
    end
    hideChannelDropdown()
    ui.mainFrame:Hide()
    Store.SetWindowShown(false)
end

function UI.Toggle()
    if not ui.mainFrame then
        return
    end
    if ui.mainFrame:IsShown() then
        UI.Hide()
    else
        UI.Show()
    end
end

function UI.ToggleCollapse()
    if not ui.mainFrame then
        return
    end
    if not ui.mainFrame:IsShown() then
        UI.Show()
        if state.collapsed then
            applyCollapsedState(false)
        end
        return
    end
    applyCollapsedState(not state.collapsed)
end

function UI.Init()
    if ui.mainFrame then
        return
    end

    local winCfg = Store.GetWindowConfig()
    local initWidth = math.max(Layout.MIN_MAIN_WIDTH, math.min(Layout.MAX_MAIN_WIDTH, winCfg.width or Layout.MAIN_WIDTH))
    local initHeight = math.max(Layout.MIN_MAIN_HEIGHT, math.min(Layout.MAX_MAIN_HEIGHT, winCfg.height or Layout.MAIN_HEIGHT))
    state.expandedWidth = initWidth
    state.expandedHeight = initHeight

    ui.mainFrame = Widgets.CreateWowFrame("YapperFrame", UIParent, Theme.BORDER)
    ui.mainFrame:SetSize(initWidth, initHeight)
    ui.mainFrame:SetFrameStrata("MEDIUM")
    ui.mainFrame:SetMovable(true)
    ui.mainFrame:SetResizable(true)
    if ui.mainFrame.SetResizeBounds then
        ui.mainFrame:SetResizeBounds(Layout.MIN_MAIN_WIDTH, Layout.MIN_MAIN_HEIGHT, Layout.MAX_MAIN_WIDTH, Layout.MAX_MAIN_HEIGHT)
    end
    ui.mainFrame:SetClampedToScreen(true)
    ui.mainFrame:EnableMouse(true)

    ui.mainFrame:SetPoint(
        winCfg.point or "CENTER",
        UIParent,
        winCfg.relativePoint or "CENTER",
        winCfg.x or 0,
        winCfg.y or 0
    )

    buildTitleBar(ui.mainFrame)

    ui.bodyFrame = CreateFrame("Frame", nil, ui.mainFrame)
    ui.bodyFrame:SetPoint("TOPLEFT", ui.mainFrame, "TOPLEFT", 0, -(Layout.TITLE_HEIGHT + 4))
    ui.bodyFrame:SetPoint("BOTTOMRIGHT", ui.mainFrame, "BOTTOMRIGHT", 0, 0)

    local tabBar = buildTimeframeTabs(ui.bodyFrame)
    local filterBtn = buildChannelFilter(ui.bodyFrame, tabBar)

    local searchRow = CreateFrame("Frame", nil, ui.bodyFrame)
    searchRow:SetPoint("TOPLEFT", filterBtn, "BOTTOMLEFT", 0, -4)
    searchRow:SetPoint("TOPRIGHT", filterBtn, "BOTTOMRIGHT", 0, -4)
    searchRow:SetHeight(Layout.SEARCH_HEIGHT)

    local sortBtnWidth = 76
    ui.sortButton = Widgets.CreateActionButton(searchRow, "Sort: Msgs", function()
        local order = SortModes.ORDER
        local nextIdx = 1
        for i = 1, #order do
            if order[i] == state.sortMode then
                nextIdx = (i % #order) + 1
                break
            end
        end
        state.sortMode = order[nextIdx]
        state.scrollOffset = 0
        UI.Refresh()
    end)
    ui.sortButton:SetSize(sortBtnWidth, Layout.SEARCH_HEIGHT)
    ui.sortButton:SetPoint("RIGHT", searchRow, "RIGHT", 0, 0)
    Widgets.AttachTooltip(
        ui.sortButton,
        "Sort Order",
        "Click to cycle sorting: Messages Â· Words Â· Most Recent.",
        "ANCHOR_RIGHT"
    )

    ui.searchBox = Widgets.CreateSearchBox(searchRow, "Search name, class, guild, msg...", function(text)
        state.searchQuery = text
        state.scrollOffset = 0
        applySearchFilter()
        renderRows()
        DetailDrawer.SetSearchQuery(text)
    end)
    ui.searchBox:SetPoint("TOPLEFT", searchRow, "TOPLEFT", 0, 0)
    ui.searchBox:SetPoint("BOTTOMRIGHT", ui.sortButton, "BOTTOMLEFT", -4, 0)

    local factionBar = buildFactionBar(ui.bodyFrame, searchRow)
    buildLeaderboardList(ui.bodyFrame, factionBar)

    Widgets.CreateResizeHandle(ui.bodyFrame, function()
        hideChannelDropdown()
    end, function()
        if not ui.mainFrame or state.collapsed then
            return
        end
        local w, h = ui.mainFrame:GetSize()
        state.expandedWidth = w
        state.expandedHeight = h
        Store.SaveWindowSize(w, h)
        anchorMainToTopLeft()
        DetailDrawer.SyncHeight(h)
        DetailDrawer.Reposition()
    end)

    ui.mainFrame:SetScript("OnSizeChanged", function(_, width, height)
        if state.collapsed then
            return
        end
        state.expandedWidth = width
        state.expandedHeight = height
        syncTitleBarLayout()
        layoutTabs()
        renderFactionBar()
        renderRows()
        DetailDrawer.SyncHeight(height)
        DetailDrawer.Reposition()
    end)

    ui.channelDropdown = Widgets.CreateWowFrame(nil, ui.mainFrame, Theme.DROPDOWN_BORDER)
    ui.channelDropdown:SetPoint("TOPLEFT", ui.channelButton, "BOTTOMLEFT", 0, -2)
    ui.channelDropdown:SetPoint("TOPRIGHT", ui.channelButton, "BOTTOMRIGHT", 0, -2)
    ui.channelDropdown:SetFrameStrata("DIALOG")
    ui.channelDropdown:EnableMouse(true)
    ui.channelDropdown:Hide()

    DetailDrawer.Create(ui.mainFrame, renderRows)
    DetailDrawer.SyncHeight(initHeight)

    applyCollapsedState(winCfg.collapsed and true or false, true)

    if winCfg.shown then
        ui.mainFrame:Show()
        UI.Refresh()
    else
        ui.mainFrame:Hide()
    end

    ui.mainFrame:SetScript("OnHide", function()
        if ui.searchBox and ui.searchBox.editBox then
            ui.searchBox.editBox:ClearFocus()
        end
        hideChannelDropdown()
        Store.SetWindowShown(false)
    end)
    Widgets.RegisterEscClosable("YapperFrame")
    syncTitleBarLayout()
    UI.ApplyOpacity()
end

function UI.ApplyOpacity()
    if ui.mainFrame then
        ui.mainFrame:SetAlpha(Store.GetWindowOpacity())
    end
    if DetailDrawer.ApplyOpacity then
        DetailDrawer.ApplyOpacity()
    end
end
