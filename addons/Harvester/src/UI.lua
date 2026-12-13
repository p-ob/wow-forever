local _, ns = ...
---@type string, HarvesterNS

local UI = {}
ns.UI = UI

local Theme = _G["POBUI"].Theme
local Widgets = _G["POBUI"].Widgets
local ICON_PATH = "Interface\\AddOns\\Harvester\\icon.tga"

local WINDOW_WIDTH = 540
local WINDOW_HEIGHT = 420
local TITLE_HEIGHT = 28
local ROW_HEIGHT = 34
local ROW_GAP = 2
local DETAIL_LINE_HEIGHT = 18
local DETAIL_PAD_Y = 6
local CHECK_TEXTURE = "Interface\\Buttons\\UI-CheckBox-Check"

local mainFrame = nil
local rowPool = {}
local zoneNameCache = {}
---@type table<integer, boolean>
local expandedNodes = {}

local uiState = {
    zoneFilter = "all",   -- "all" | "current" | integer (specific mapID)
    category = "all",     -- "all" | "mining" | "herbalism" | "fishing" | "treasure"
    status = "all",       -- "all" | "ready" | "visited"
    search = "",
}

local function setColor(tex, rgba)
    return Widgets.SetColor(tex, rgba)
end

local function closeDropdownMenu()
    Widgets.HideContextMenu()
end

local function openDropdownMenu(ownerBtn, title, options, currentVal, onSelect)
    if Widgets.IsContextMenuShown(title) then
        Widgets.HideContextMenu()
        return
    end
    Widgets.ShowSelectMenu(title, options, currentVal, function(val)
        onSelect(val)
    end, { anchor = ownerBtn })
end

function UI.GetZoneName(mapID)
    if not mapID then
        return "Unknown Zone"
    end
    if zoneNameCache[mapID] then
        return zoneNameCache[mapID]
    end
    if C_Map and C_Map.GetMapInfo then
        local info = C_Map.GetMapInfo(mapID)
        if info and type(info.name) == "string" and info.name ~= "" then
            zoneNameCache[mapID] = info.name
            return info.name
        end
    end
    local fallback = "Map #" .. tostring(mapID)
    zoneNameCache[mapID] = fallback
    return fallback
end

local function formatCooldown(seconds)
    if seconds >= 60 then
        return string.format("Visited (%dm)", math.ceil(seconds / 60))
    end
    return string.format("Visited (%ds)", math.ceil(seconds))
end

local function acquireDetailLine(row, index)
    local line = row._detailLines[index]
    if line then
        return line
    end
    line = CreateFrame("Frame", nil, row._detailFrame)
    line:SetHeight(DETAIL_LINE_HEIGHT)

    local nameTxt = line:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameTxt:SetPoint("LEFT", line, "LEFT", 0, 0)
    nameTxt:SetWidth(260)
    nameTxt:SetJustifyH("LEFT")
    nameTxt:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
    line._nameText = nameTxt

    local countTxt = line:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countTxt:SetPoint("RIGHT", line, "RIGHT", 0, 0)
    countTxt:SetWidth(120)
    countTxt:SetJustifyH("RIGHT")
    countTxt:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
    line._countText = countTxt

    row._detailLines[index] = line
    return line
end

local function styleRouteCheckbox(cb, checked)
    cb._checked = checked and true or false
    if checked then
        setColor(cb._bg, Theme.ROW_ACTIVE)
        cb._check:Show()
    else
        setColor(cb._bg, Theme.CONTROL_BG)
        cb._check:Hide()
    end
end

local function acquireRow(index, parent)
    local row = rowPool[index]
    if row then
        return row
    end

    row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_HEIGHT)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    setColor(bg, Theme.ROW_BG)
    row._bg = bg

    local divider = row:CreateTexture(nil, "BORDER")
    divider:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    divider:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    divider:SetHeight(1)
    setColor(divider, Theme.DIVIDER)

    -- Header container pinned to top so expanding never shifts header elements
    local header = CreateFrame("Frame", nil, row)
    header:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
    header:SetHeight(ROW_HEIGHT)
    row._header = header

    -- Route toggle checkbox
    local checkBtn = CreateFrame("Button", nil, header)
    checkBtn:SetSize(16, 16)
    checkBtn:SetPoint("LEFT", header, "LEFT", 8, 0)
    local checkBg = checkBtn:CreateTexture(nil, "BACKGROUND")
    checkBg:SetAllPoints(checkBtn)
    setColor(checkBg, Theme.CONTROL_BG)
    checkBtn._bg = checkBg
    Widgets.AddBorder(checkBtn, Theme.BORDER_SUBTLE)
    local checkMark = checkBtn:CreateTexture(nil, "OVERLAY")
    checkMark:SetPoint("CENTER", checkBtn, "CENTER", 0, 0)
    checkMark:SetSize(18, 18)
    checkMark:SetTexture(CHECK_TEXTURE)
    checkMark:Hide()
    checkBtn._check = checkMark
    Widgets.AttachTooltip(
        checkBtn,
        "Route to Spot",
        "Toggle this spot in your active route. Check multiple spots in the same zone to build an optimized loop.",
        "ANCHOR_RIGHT"
    )
    checkBtn:SetScript("OnClick", function()
        closeDropdownMenu()
        local node = row._node
        if not node then
            return
        end
        local px, py = nil, nil
        if C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition then
            local pMap = C_Map.GetBestMapForUnit("player")
            if pMap == node.mapID then
                local pos = C_Map.GetPlayerMapPosition(pMap, "player")
                if pos then
                    px, py = pos:GetXY()
                end
            end
        end
        ns.Route.ToggleNode(node, px, py)
        if ns.RefreshAll then
            ns.RefreshAll()
        end
    end)
    row._checkBtn = checkBtn

    -- Expand/collapse chevron
    local chevron = Widgets.CreateChevronTexture(header, 9, "right")
    chevron:SetPoint("LEFT", checkBtn, "RIGHT", 6, 0)
    if chevron.SetVertexColor then
        chevron:SetVertexColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3], 0.9)
    end
    row._chevron = chevron

    local icon = header:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    icon:SetPoint("LEFT", chevron, "RIGHT", 6, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row._icon = icon

    local nameText = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    nameText:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, 1)
    nameText:SetWidth(215)
    nameText:SetJustifyH("LEFT")
    row._nameText = nameText

    local locText = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    locText:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 8, -1)
    locText:SetWidth(235)
    locText:SetJustifyH("LEFT")
    locText:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
    row._locText = locText

    local delBtn = CreateFrame("Button", nil, header)
    delBtn:SetSize(20, 20)
    delBtn:SetPoint("RIGHT", header, "RIGHT", -6, 0)
    local delBg = delBtn:CreateTexture(nil, "BACKGROUND")
    delBg:SetAllPoints(delBtn)
    setColor(delBg, { 0, 0, 0, 0 })
    delBtn._bg = delBg
    local delTxt = delBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    delTxt:SetPoint("CENTER", delBtn, "CENTER", 0, 0)
    delTxt:SetText("x")
    delTxt:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
    delBtn._txt = delTxt
    delBtn:SetScript("OnEnter", function(self)
        setColor(self._bg, Theme.CLOSE_HOVER)
        self._txt:SetTextColor(1, 1, 1)
    end)
    delBtn:SetScript("OnLeave", function(self)
        setColor(self._bg, { 0, 0, 0, 0 })
        self._txt:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
    end)
    delBtn:SetScript("OnClick", function()
        local node = row._node
        if node then
            expandedNodes[node.id] = nil
            ns.Store.DeleteNode(node.mapID, node.id)
            if ns.RefreshAll then
                ns.RefreshAll()
            end
        end
    end)
    row._delBtn = delBtn

    local statusText = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("TOPRIGHT", delBtn, "TOPLEFT", -8, 4)
    statusText:SetWidth(140)
    statusText:SetJustifyH("RIGHT")
    row._statusText = statusText

    local countText = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countText:SetPoint("BOTTOMRIGHT", delBtn, "BOTTOMLEFT", -8, -4)
    countText:SetWidth(140)
    countText:SetJustifyH("RIGHT")
    countText:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
    row._countText = countText

    -- Expandable detail panel below header
    local detailFrame = CreateFrame("Frame", nil, row)
    detailFrame:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
    detailFrame:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, 0)
    local detailBg = detailFrame:CreateTexture(nil, "BACKGROUND")
    detailBg:SetAllPoints(detailFrame)
    setColor(detailBg, Theme.CONTROL_BG)
    detailFrame:Hide()
    row._detailFrame = detailFrame
    row._detailLines = {}

    row:SetScript("OnEnter", function(self)
        if not self._isTarget then
            setColor(self._bg, Theme.ROW_HOVER)
        end
    end)
    row:SetScript("OnLeave", function(self)
        setColor(self._bg, self._isTarget and Theme.ROW_ACTIVE or Theme.ROW_BG)
    end)
    row:SetScript("OnClick", function(self)
        closeDropdownMenu()
        local node = self._node
        if node then
            if expandedNodes[node.id] then
                expandedNodes[node.id] = nil
            else
                expandedNodes[node.id] = true
            end
            UI.Refresh()
        end
    end)

    rowPool[index] = row
    return row
end

local function buildZoneOptions()
    local opts = {
        { value = "all", label = "All Zones" },
        { value = "current", label = "Current Zone" },
    }
    local db = ns.Store.GetDB()
    local zoneList = {}
    for mapID, list in pairs(db.nodes) do
        if type(list) == "table" and #list > 0 then
            zoneList[#zoneList + 1] = { value = mapID, label = UI.GetZoneName(mapID) }
        end
    end
    table.sort(zoneList, function(a, b)
        return a.label < b.label
    end)
    for i = 1, #zoneList do
        opts[#opts + 1] = zoneList[i]
    end
    return opts
end

local TYPE_OPTIONS = {
    { value = "all", label = "All Types" },
    { value = "mining", label = "Mining" },
    { value = "herbalism", label = "Herbalism" },
    { value = "fishing", label = "Fishing" },
    { value = "treasure", label = "Treasure" },
}

local STATUS_OPTIONS = {
    { value = "all", label = "All Status" },
    { value = "ready", label = "Ready" },
    { value = "visited", label = "Visited" },
}

local function labelForOption(options, val, fallback)
    for i = 1, #options do
        if options[i].value == val then
            return options[i].label
        end
    end
    return fallback
end

function UI.Init()
    if mainFrame then
        return
    end

    ---@type any
    local f = Widgets.CreateWowFrame("HarvesterMainFrame", UIParent, Theme.BORDER)
    f:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)

    f:SetScript("OnHide", function()
        closeDropdownMenu()
    end)

    -- Keep Ready/Visited cooldowns and distances fresh while the browser is open.
    local refreshElapsed = 0
    f:SetScript("OnUpdate", function(_, elapsed)
        refreshElapsed = refreshElapsed + elapsed
        if refreshElapsed >= 1.0 then
            refreshElapsed = 0
            UI.Refresh()
        end
    end)

    Widgets.RegisterEscClosable("HarvesterMainFrame")

    -- Header bar (shared POBUI marble + gold title + summary + close button)
    local header = Widgets.CreateWindowHeader(f, {
        height = TITLE_HEIGHT,
        title = "Harvester",
        icon = ICON_PATH,
        summary = true,
        onDragStart = closeDropdownMenu,
        onClose = function()
            f:Hide()
        end,
    })
    f._summary = header._summary

    -- Single compact filter bar (Zone dropdown, Type dropdown, Status dropdown, Search box)
    local filterBar = CreateFrame("Frame", nil, f)
    filterBar:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 6, -6)
    filterBar:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", -6, -6)
    filterBar:SetHeight(24)

    f._zoneDrop = Widgets.CreateDropdownButton(filterBar, 128, function(self)
        openDropdownMenu(self, "Filter Zone", buildZoneOptions(), uiState.zoneFilter, function(val)
            uiState.zoneFilter = val
            UI.Refresh()
        end)
    end)
    f._zoneDrop:SetPoint("LEFT", filterBar, "LEFT", 0, 0)

    f._typeDrop = Widgets.CreateDropdownButton(filterBar, 98, function(self)
        openDropdownMenu(self, "Filter Type", TYPE_OPTIONS, uiState.category, function(val)
            uiState.category = val
            UI.Refresh()
        end)
    end)
    f._typeDrop:SetPoint("LEFT", f._zoneDrop, "RIGHT", 5, 0)

    f._statusDrop = Widgets.CreateDropdownButton(filterBar, 92, function(self)
        openDropdownMenu(self, "Filter Status", STATUS_OPTIONS, uiState.status, function(val)
            uiState.status = val
            UI.Refresh()
        end)
    end)
    f._statusDrop:SetPoint("LEFT", f._typeDrop, "RIGHT", 5, 0)

    -- Search box
    local searchWrap = Widgets.CreateSearchBox(filterBar, "Search...", function(txt)
        uiState.search = string.lower(ns.Util.Trim(txt))
        UI.Refresh()
    end, 0)
    searchWrap:SetPoint("LEFT", f._statusDrop, "RIGHT", 5, 0)
    searchWrap:SetPoint("RIGHT", filterBar, "RIGHT", 0, 0)
    searchWrap:SetHeight(22)
    f._searchBox = searchWrap.editBox

    -- Footer action bar (hint on left, Route / FarmHUD / Reset Visited on right)
    local footerBar = CreateFrame("Frame", nil, f)
    footerBar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 8)
    footerBar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 8)
    footerBar:SetHeight(24)

    local footerHint = footerBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    footerHint:SetPoint("LEFT", footerBar, "LEFT", 2, 0)
    footerHint:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
    footerHint:SetText("Check: route  |  Click row: details  |  x: delete")

    f._resetVisitedBtn = Widgets.CreateStyledButton(footerBar, "Reset Visited", 82, 22, function()
        closeDropdownMenu()
        ns.Store.ClearVisited()
        ns.Util.Print("Cleared visited node cooldowns.")
        if ns.RefreshAll then
            ns.RefreshAll()
        end
    end)
    f._resetVisitedBtn:SetPoint("RIGHT", footerBar, "RIGHT", 0, 0)

    f._shareBtn = Widgets.CreateStyledButton(footerBar, "Share", 54, 22, function()
        closeDropdownMenu()
        local mapID = type(uiState.zoneFilter) == "number" and uiState.zoneFilter
            or (C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
            or nil
        if not mapID then
            ns.Util.Print("Select a zone or stand in a zone to share its nodes.")
            return
        end
        local channel = nil
        if type(IsInGuild) == "function" and IsInGuild() then
            channel = "GUILD"
        elseif type(IsInRaid) == "function" and IsInRaid() then
            channel = "RAID"
        elseif type(IsInGroup) == "function" and IsInGroup() then
            channel = "PARTY"
        else
            ns.Util.Print("Join a guild or party to share, or use /hv share <PlayerName>.")
            return
        end
        local count, err = ns.Share.ShareMap(mapID, channel)
        if err then
            ns.Util.Print(err)
        else
            ns.Util.Print(string.format("Shared %d node(s) in %s to %s.", count, UI.GetZoneName(mapID), string.lower(channel)))
        end
    end)
    f._shareBtn:SetPoint("RIGHT", f._resetVisitedBtn, "LEFT", -5, 0)

    f._hudBtn = Widgets.CreateStyledButton(footerBar, "FarmHUD", 64, 22, function()
        closeDropdownMenu()
        ns.FarmHUD.Toggle()
        UI.Refresh()
    end)
    f._hudBtn:SetPoint("RIGHT", f._shareBtn, "LEFT", -5, 0)

    -- Scrollable node list container
    local listFrame = CreateFrame("Frame", nil, f)
    listFrame:SetPoint("TOPLEFT", filterBar, "BOTTOMLEFT", 0, -6)
    listFrame:SetPoint("BOTTOMRIGHT", footerBar, "TOPRIGHT", 0, 6)
    Widgets.StylePanel(listFrame, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    local scrollFrame, scrollChild, _, updateScroll = Widgets.CreateScrollPane(listFrame, {
        childWidth = WINDOW_WIDTH - 34,
        onBeforeScroll = closeDropdownMenu,
    })
    f._scrollFrame = scrollFrame
    f._scrollChild = scrollChild
    f._updateScroll = updateScroll

    local emptyText = listFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyText:SetPoint("CENTER", listFrame, "CENTER", 0, 0)
    emptyText:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
    emptyText:SetText("No recorded nodes match this filter.\nGather ore, herbs, or fishing pools to record them automatically.")
    emptyText:Hide()
    f._emptyText = emptyText

    f:Hide()
    mainFrame = f
end

function UI.Refresh()
    if not mainFrame or not mainFrame:IsShown() then
        return
    end

    local totalNodes, totalZones = ns.Store.CountAllNodes()
    local nodeWord = totalNodes == 1 and "node" or "nodes"
    local zoneWord = totalZones == 1 and "zone" or "zones"
    mainFrame._summary:SetText(string.format("%d %s across %d %s", totalNodes, nodeWord, totalZones, zoneWord))

    local zoneLabel = "All Zones"
    if uiState.zoneFilter == "current" then
        zoneLabel = "Current Zone"
    elseif type(uiState.zoneFilter) == "number" then
        zoneLabel = UI.GetZoneName(uiState.zoneFilter)
    end
    mainFrame._zoneDrop._label:SetText(zoneLabel)
    mainFrame._typeDrop._label:SetText(labelForOption(TYPE_OPTIONS, uiState.category, "All Types"))
    mainFrame._statusDrop._label:SetText(labelForOption(STATUS_OPTIONS, uiState.status, "All Status"))

    mainFrame._hudBtn._label:SetText(ns.FarmHUD.IsEnabled() and "HUD: On" or "FarmHUD")

    local playerMapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or nil
    local px, py = nil, nil
    if playerMapID and C_Map and C_Map.GetPlayerMapPosition then
        local pos = C_Map.GetPlayerMapPosition(playerMapID, "player")
        if pos then
            px, py = pos:GetXY()
        end
    end

    local query = uiState.search
    local nodes = ns.Store.GetAllNodes(function(node)
        if uiState.zoneFilter == "current" then
            if playerMapID and node.mapID ~= playerMapID then
                return false
            end
        elseif type(uiState.zoneFilter) == "number" then
            if node.mapID ~= uiState.zoneFilter then
                return false
            end
        end
        if uiState.category ~= "all" and node.category ~= uiState.category then
            return false
        end
        local visited = ns.Store.IsVisited(node.id)
        if uiState.status == "visited" and not visited then
            return false
        elseif uiState.status == "ready" and visited then
            return false
        end
        if query ~= "" then
            local parts = { node.name or "", UI.GetZoneName(node.mapID), ns.Catalog.SPOT_LABELS[node.category] or "" }
            local variants = ns.Store.GetVariantList(node)
            for v = 1, #variants do
                parts[#parts + 1] = variants[v].name
            end
            local hay = string.lower(table.concat(parts, " "))
            if not string.find(hay, query, 1, true) then
                return false
            end
        end
        return true
    end)

    -- Sort: current zone first, then zone name, then node name
    table.sort(nodes, function(a, b)
        local aHere = (playerMapID ~= nil and a.mapID == playerMapID)
        local bHere = (playerMapID ~= nil and b.mapID == playerMapID)
        if aHere ~= bHere then
            return aHere
        end
        local za = UI.GetZoneName(a.mapID)
        local zb = UI.GetZoneName(b.mapID)
        if za ~= zb then
            return za < zb
        end
        if a.name ~= b.name then
            return a.name < b.name
        end
        return a.id < b.id
    end)

    for i = 1, #rowPool do
        rowPool[i]:Hide()
    end

    if #nodes == 0 then
        mainFrame._emptyText:Show()
        Widgets.ApplyScrollHeight(mainFrame._scrollFrame, mainFrame._scrollChild, mainFrame._updateScroll, 1)
        return
    end
    mainFrame._emptyText:Hide()

    local activeTarget = ns.Route.GetCurrentTarget()
    local contentWidth = (mainFrame._scrollChild:GetWidth() or (WINDOW_WIDTH - 34))
    local yOffset = 2

    for i = 1, #nodes do
        local node = nodes[i]
        local row = acquireRow(i, mainFrame._scrollChild)
        row._node = node
        row._isTarget = (activeTarget ~= nil and activeTarget.id == node.id)

        local isRouted = ns.Route.IsNodeInRoute(node.id)
        styleRouteCheckbox(row._checkBtn, isRouted)

        local isExpanded = expandedNodes[node.id] == true
        Widgets.SetChevronDirection(row._chevron, isExpanded and "down" or "right")

        setColor(row._bg, row._isTarget and Theme.ROW_ACTIVE or Theme.ROW_BG)
        row._icon:SetTexture(ns.Catalog.CATEGORY_ICONS[node.category] or node.icon or 136248)

        local c = ns.Catalog.CATEGORY_COLORS[node.category] or { r = Theme.TEXT_PARCHMENT[1], g = Theme.TEXT_PARCHMENT[2], b = Theme.TEXT_PARCHMENT[3] }
        local displayTitle = ns.Catalog.SPOT_LABELS[node.category] or node.name
        row._nameText:SetText(displayTitle)
        row._nameText:SetTextColor(c.r, c.g, c.b)

        local zoneName = UI.GetZoneName(node.mapID)
        row._locText:SetText(string.format("%s  (%s)", zoneName, ns.Util.FormatCoords(node.x, node.y)))

        local rem = ns.Store.GetVisitedRemainingSec(node.id)
        if rem > 0 then
            row._statusText:SetText(formatCooldown(rem))
            row._statusText:SetTextColor(Theme.WARNING[1], Theme.WARNING[2], Theme.WARNING[3])
        elseif playerMapID and node.mapID == playerMapID and px and py then
            local dist = ns.Util.YardsBetween(node.mapID, px, py, node.x, node.y)
            row._statusText:SetText("Ready  " .. ns.Util.FormatYards(dist))
            row._statusText:SetTextColor(Theme.SUCCESS[1], Theme.SUCCESS[2], Theme.SUCCESS[3])
        else
            row._statusText:SetText("Ready")
            row._statusText:SetTextColor(Theme.SUCCESS[1], Theme.SUCCESS[2], Theme.SUCCESS[3])
        end

        row._countText:SetText(string.format("Gathered: %d", node.count or 0))

        local rowHeight = ROW_HEIGHT
        if isExpanded then
            local variants = ns.Store.GetVariantList(node)
            local lineCount = math.max(1, #variants)
            local detailHeight = DETAIL_PAD_Y * 2 + lineCount * DETAIL_LINE_HEIGHT
            row._detailFrame:SetHeight(detailHeight)
            row._detailFrame:Show()

            for l = 1, #row._detailLines do
                row._detailLines[l]:Hide()
            end

            if #variants > 0 then
                for v = 1, #variants do
                    local item = variants[v]
                    local line = acquireDetailLine(row, v)
                    line:ClearAllPoints()
                    line:SetPoint("TOPLEFT", row._detailFrame, "TOPLEFT", 68, -(DETAIL_PAD_Y + (v - 1) * DETAIL_LINE_HEIGHT))
                    line:SetPoint("TOPRIGHT", row._detailFrame, "TOPRIGHT", -34, -(DETAIL_PAD_Y + (v - 1) * DETAIL_LINE_HEIGHT))
                    line._nameText:SetText(item.name)
                    line._nameText:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
                    line._countText:SetText(string.format("Gathered: %d", item.count or 0))
                    line:Show()
                end
            else
                local line = acquireDetailLine(row, 1)
                line:ClearAllPoints()
                line:SetPoint("TOPLEFT", row._detailFrame, "TOPLEFT", 68, -DETAIL_PAD_Y)
                line:SetPoint("TOPRIGHT", row._detailFrame, "TOPRIGHT", -34, -DETAIL_PAD_Y)
                line._nameText:SetText("No specific resource recorded yet")
                line._nameText:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
                line._countText:SetText("")
                line:Show()
            end

            rowHeight = ROW_HEIGHT + detailHeight
        else
            row._detailFrame:Hide()
        end

        row:SetHeight(rowHeight)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", mainFrame._scrollChild, "TOPLEFT", 2, -yOffset)
        row:SetWidth(contentWidth - 4)
        row:Show()

        yOffset = yOffset + rowHeight + ROW_GAP
    end

    Widgets.ApplyScrollHeight(mainFrame._scrollFrame, mainFrame._scrollChild, mainFrame._updateScroll, math.max(40, yOffset + 2))
end

function UI.Show()
    UI.Init()
    if mainFrame then
        mainFrame:Show()
        UI.Refresh()
    end
end

function UI.Hide()
    if mainFrame then
        mainFrame:Hide()
    end
end

function UI.Toggle()
    UI.Init()
    if not mainFrame then
        return false
    end
    if mainFrame:IsShown() then
        mainFrame:Hide()
        return false
    end
    mainFrame:Show()
    UI.Refresh()
    return true
end

function UI.IsShown()
    return mainFrame ~= nil and mainFrame:IsShown() == true
end
