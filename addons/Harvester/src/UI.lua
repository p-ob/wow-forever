local _, ns = ...
---@type string, HarvesterNS

local UI = {}
ns.UI = UI

-- Matches Squawker's warm dark Warcraft/parchment/gold visual suite.
local THEME = {
    PANEL_BG = { 0.18, 0.16, 0.14, 0.95 },
    HEADER_BG = { 0.15, 0.12, 0.09, 0.96 },
    CONTROL_BG = { 0.07, 0.06, 0.05, 0.92 },
    CONTROL_HOVER = { 0.16, 0.13, 0.09, 0.96 },
    DROPDOWN_BG = { 0.12, 0.10, 0.08, 0.98 },
    DROPDOWN_BORDER = { 0.76, 0.62, 0.38, 0.98 },
    BORDER = { 0.72, 0.59, 0.36, 0.95 },
    BORDER_SUBTLE = { 0.44, 0.36, 0.23, 0.92 },
    ACCENT = { 1.00, 0.82, 0.00, 0.95 },
    ROW_BG = { 0.07, 0.06, 0.04, 0.68 },
    ROW_HOVER = { 0.75, 0.62, 0.35, 0.18 },
    ROW_ACTIVE = { 0.36, 0.16, 0.10, 0.82 },
    DIVIDER = { 0.72, 0.59, 0.36, 0.24 },
    CLOSE_HOVER = { 0.72, 0.16, 0.12, 0.75 },
    SUCCESS = { 0.45, 0.90, 0.56 },
    WARNING = { 0.95, 0.72, 0.36 },
    TEXT_GOLD = { 1.00, 0.82, 0.00 },
    TEXT_PARCHMENT = { 0.92, 0.86, 0.72 },
    TEXT_MUTED = { 0.68, 0.62, 0.50 },
    PANEL_BG_TEXTURE = "Interface\\FrameGeneral\\UI-Background-Rock",
    PANEL_EDGE_TEXTURE = "Interface\\Tooltips\\UI-Tooltip-Border",
    HEADER_BG_TEXTURE = "Interface\\FrameGeneral\\UI-Background-Marble",
    CHEVRON_TEXTURE = "Interface\\ChatFrame\\ChatFrameExpandArrow",
    ICON_PATH = "Interface\\AddOns\\Harvester\\icon.tga",
}

local WINDOW_WIDTH = 540
local WINDOW_HEIGHT = 420
local TITLE_HEIGHT = 28
local ROW_HEIGHT = 34
local ROW_PITCH = 36

local mainFrame = nil
local activeDropdownMenu = nil
local rowPool = {}
local menuItemPool = {}
local zoneNameCache = {}

local uiState = {
    zoneFilter = "all",   -- "all" | "current" | integer (specific mapID)
    category = "all",     -- "all" | "mining" | "herbalism" | "fishing" | "treasure"
    status = "all",       -- "all" | "ready" | "visited"
    search = "",
}

local function setColor(tex, rgba)
    if tex and tex.SetColorTexture then
        tex:SetColorTexture(rgba[1], rgba[2], rgba[3], rgba[4] or 1)
    end
end

local function addBorder(frame, rgba)
    local c = rgba or THEME.BORDER_SUBTLE
    local edges = {
        { "TOPLEFT", "TOPRIGHT", nil, 1 },
        { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 },
        { "TOPLEFT", "BOTTOMLEFT", 1, nil },
        { "TOPRIGHT", "BOTTOMRIGHT", 1, nil },
    }
    for i = 1, #edges do
        local e = edges[i]
        local t = frame:CreateTexture(nil, "BORDER")
        t:SetPoint(e[1], frame, e[1], 0, 0)
        t:SetPoint(e[2], frame, e[2], 0, 0)
        if e[3] then
            t:SetWidth(e[3])
        end
        if e[4] then
            t:SetHeight(e[4])
        end
        setColor(t, c)
    end
end

local function closeDropdownMenu()
    if activeDropdownMenu then
        activeDropdownMenu:Hide()
        activeDropdownMenu._owner = nil
    end
end

local MAX_DROPDOWN_VISIBLE = 10

local function ensureDropdownMenu(parent)
    if activeDropdownMenu then
        return activeDropdownMenu
    end
    local menu = CreateFrame("Frame", "HarvesterDropdownMenu", parent)
    menu:SetFrameStrata("TOOLTIP")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)

    local bg = menu:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(menu)
    setColor(bg, THEME.DROPDOWN_BG)
    addBorder(menu, THEME.DROPDOWN_BORDER)

    local scroll = CreateFrame("ScrollFrame", "HarvesterDropdownScroll", menu, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", menu, "TOPLEFT", 2, -4)
    scroll:SetPoint("BOTTOMRIGHT", menu, "BOTTOMRIGHT", -22, 4)

    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(120, 40)
    if scroll.SetScrollChild then
        scroll:SetScrollChild(child)
    end
    menu._scroll = scroll
    menu._child = child

    menu:Hide()
    activeDropdownMenu = menu
    return menu
end

local function acquireMenuItem(index, parent)
    local item = menuItemPool[index]
    if item then
        return item
    end
    item = CreateFrame("Button", nil, parent)
    item:SetHeight(22)

    local bg = item:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(item)
    setColor(bg, { 0, 0, 0, 0 })
    item._bg = bg

    local label = item:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", item, "LEFT", 8, 0)
    label:SetPoint("RIGHT", item, "RIGHT", -8, 0)
    label:SetJustifyH("LEFT")
    item._label = label

    item:SetScript("OnEnter", function(self)
        setColor(self._bg, THEME.CONTROL_HOVER)
    end)
    item:SetScript("OnLeave", function(self)
        setColor(self._bg, self._selected and THEME.ROW_ACTIVE or { 0, 0, 0, 0 })
    end)

    menuItemPool[index] = item
    return item
end

local function openDropdownMenu(ownerBtn, options, currentVal, onSelect)
    if not mainFrame then
        return
    end
    local menu = ensureDropdownMenu(mainFrame)
    if menu:IsShown() and menu._owner == ownerBtn then
        closeDropdownMenu()
        return
    end

    for i = 1, #menuItemPool do
        menuItemPool[i]:Hide()
    end

    local width = math.max(ownerBtn:GetWidth() or 120, 148)
    local itemH = 22
    local pad = 4
    local visibleCount = math.min(#options, MAX_DROPDOWN_VISIBLE)
    local contentHeight = #options * itemH
    local menuHeight = visibleCount * itemH + pad * 2
    menu:SetSize(width, menuHeight)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", ownerBtn, "BOTTOMLEFT", 0, -2)
    menu._owner = ownerBtn

    local child = menu._child
    local itemWidth = width - 28
    child:SetSize(itemWidth, math.max(itemH, contentHeight))

    for i = 1, #options do
        local opt = options[i]
        local item = acquireMenuItem(i, child)
        item:ClearAllPoints()
        item:SetPoint("TOPLEFT", child, "TOPLEFT", 2, -((i - 1) * itemH))
        item:SetWidth(itemWidth - 4)
        item._selected = (opt.value == currentVal)
        setColor(item._bg, item._selected and THEME.ROW_ACTIVE or { 0, 0, 0, 0 })
        item._label:SetText(opt.label)
        local c = item._selected and THEME.TEXT_GOLD or THEME.TEXT_PARCHMENT
        item._label:SetTextColor(c[1], c[2], c[3])
        item:SetScript("OnClick", function()
            closeDropdownMenu()
            onSelect(opt.value)
        end)
        item:Show()
    end

    menu:Show()
end

local function createStyledButton(parent, label, width, height, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width, height or 22)

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(btn)
    setColor(bg, THEME.CONTROL_BG)
    btn._bg = bg

    addBorder(btn, THEME.BORDER_SUBTLE)

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
    fs:SetText(label)
    fs:SetTextColor(THEME.TEXT_PARCHMENT[1], THEME.TEXT_PARCHMENT[2], THEME.TEXT_PARCHMENT[3])
    btn._label = fs

    btn:SetScript("OnEnter", function(self)
        setColor(self._bg, THEME.CONTROL_HOVER)
    end)
    btn:SetScript("OnLeave", function(self)
        setColor(self._bg, THEME.CONTROL_BG)
    end)
    btn:SetScript("OnClick", onClick)
    return btn
end

local function createDropdownButton(parent, width, onClick)
    local btn = createStyledButton(parent, "", width, 22, onClick)

    local chevron = btn:CreateTexture(nil, "OVERLAY")
    chevron:SetSize(9, 9)
    chevron:SetPoint("RIGHT", btn, "RIGHT", -7, -1)
    chevron:SetTexture(THEME.CHEVRON_TEXTURE)
    if chevron.SetRotation then
        chevron:SetRotation(-math.pi * 0.5)
    end
    if chevron.SetVertexColor then
        chevron:SetVertexColor(1.0, 0.84, 0.24, 0.95)
    end

    btn._label:ClearAllPoints()
    btn._label:SetPoint("LEFT", btn, "LEFT", 8, 0)
    btn._label:SetPoint("RIGHT", chevron, "LEFT", -4, 0)
    btn._label:SetJustifyH("LEFT")
    return btn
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

local function acquireRow(index, parent)
    local row = rowPool[index]
    if row then
        return row
    end

    row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_HEIGHT)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    setColor(bg, THEME.ROW_BG)
    row._bg = bg

    local divider = row:CreateTexture(nil, "BORDER")
    divider:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    divider:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    divider:SetHeight(1)
    setColor(divider, THEME.DIVIDER)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    icon:SetPoint("LEFT", row, "LEFT", 8, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row._icon = icon

    local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    nameText:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, 1)
    nameText:SetWidth(240)
    nameText:SetJustifyH("LEFT")
    row._nameText = nameText

    local locText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    locText:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 8, -1)
    locText:SetWidth(260)
    locText:SetJustifyH("LEFT")
    locText:SetTextColor(THEME.TEXT_MUTED[1], THEME.TEXT_MUTED[2], THEME.TEXT_MUTED[3])
    row._locText = locText

    local delBtn = CreateFrame("Button", nil, row)
    delBtn:SetSize(20, 20)
    delBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    local delBg = delBtn:CreateTexture(nil, "BACKGROUND")
    delBg:SetAllPoints(delBtn)
    setColor(delBg, { 0, 0, 0, 0 })
    delBtn._bg = delBg
    local delTxt = delBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    delTxt:SetPoint("CENTER", delBtn, "CENTER", 0, 0)
    delTxt:SetText("x")
    delTxt:SetTextColor(THEME.TEXT_MUTED[1], THEME.TEXT_MUTED[2], THEME.TEXT_MUTED[3])
    delBtn._txt = delTxt
    delBtn:SetScript("OnEnter", function(self)
        setColor(self._bg, THEME.CLOSE_HOVER)
        self._txt:SetTextColor(1, 1, 1)
    end)
    delBtn:SetScript("OnLeave", function(self)
        setColor(self._bg, { 0, 0, 0, 0 })
        self._txt:SetTextColor(THEME.TEXT_MUTED[1], THEME.TEXT_MUTED[2], THEME.TEXT_MUTED[3])
    end)
    delBtn:SetScript("OnClick", function()
        local node = row._node
        if node then
            ns.Store.DeleteNode(node.mapID, node.id)
            if ns.RefreshAll then
                ns.RefreshAll()
            end
        end
    end)
    row._delBtn = delBtn

    local statusText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("TOPRIGHT", delBtn, "TOPLEFT", -8, 4)
    statusText:SetWidth(140)
    statusText:SetJustifyH("RIGHT")
    row._statusText = statusText

    local countText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countText:SetPoint("BOTTOMRIGHT", delBtn, "BOTTOMLEFT", -8, -4)
    countText:SetWidth(140)
    countText:SetJustifyH("RIGHT")
    countText:SetTextColor(THEME.TEXT_MUTED[1], THEME.TEXT_MUTED[2], THEME.TEXT_MUTED[3])
    row._countText = countText

    row:SetScript("OnEnter", function(self)
        if not self._isTarget then
            setColor(self._bg, THEME.ROW_HOVER)
        end
    end)
    row:SetScript("OnLeave", function(self)
        setColor(self._bg, self._isTarget and THEME.ROW_ACTIVE or THEME.ROW_BG)
    end)
    row:SetScript("OnClick", function(self)
        closeDropdownMenu()
        local node = self._node
        if node then
            ns.Route.SetSingleTarget(node)
            ns.Util.Print(string.format("Waypoint set to %s (%s — %s).", node.name, UI.GetZoneName(node.mapID), ns.Util.FormatCoords(node.x, node.y)))
            if ns.RefreshAll then
                ns.RefreshAll()
            end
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

    local f = CreateFrame("Frame", "HarvesterMainFrame", UIParent, "BackdropTemplate")
    f:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)

    if f.SetBackdrop then
        f:SetBackdrop({
            bgFile = THEME.PANEL_BG_TEXTURE,
            edgeFile = THEME.PANEL_EDGE_TEXTURE,
            tile = true,
            tileSize = 256,
            edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        f:SetBackdropColor(THEME.PANEL_BG[1], THEME.PANEL_BG[2], THEME.PANEL_BG[3], THEME.PANEL_BG[4])
        f:SetBackdropBorderColor(THEME.BORDER[1], THEME.BORDER[2], THEME.BORDER[3], THEME.BORDER[4])
    else
        local fallbackBg = f:CreateTexture(nil, "BACKGROUND")
        fallbackBg:SetAllPoints(f)
        setColor(fallbackBg, THEME.PANEL_BG)
        addBorder(f, THEME.BORDER)
    end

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

    local specialFrames = _G["UISpecialFrames"]
    if type(specialFrames) == "table" then
        specialFrames[#specialFrames + 1] = "HarvesterMainFrame"
    end

    -- Header bar (Squawker marble + gold title + close button)
    local header = CreateFrame("Frame", nil, f)
    header:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    header:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    header:SetHeight(TITLE_HEIGHT)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        closeDropdownMenu()
        f:StartMoving()
    end)
    header:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
    end)

    local headerBg = header:CreateTexture(nil, "BACKGROUND")
    headerBg:SetAllPoints(header)
    headerBg:SetTexture(THEME.HEADER_BG_TEXTURE)
    headerBg:SetVertexColor(THEME.HEADER_BG[1] * 2.5, THEME.HEADER_BG[2] * 2.5, THEME.HEADER_BG[3] * 2.5, THEME.HEADER_BG[4])

    local headerLine = header:CreateTexture(nil, "BORDER")
    headerLine:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
    headerLine:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
    headerLine:SetHeight(1)
    setColor(headerLine, THEME.BORDER_SUBTLE)

    local brandIcon = header:CreateTexture(nil, "ARTWORK")
    brandIcon:SetSize(18, 18)
    brandIcon:SetPoint("LEFT", header, "LEFT", 8, 0)
    brandIcon:SetTexture(THEME.ICON_PATH)

    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", brandIcon, "RIGHT", 6, 0)
    title:SetText("Harvester")
    title:SetTextColor(THEME.TEXT_GOLD[1], THEME.TEXT_GOLD[2], THEME.TEXT_GOLD[3])

    local summary = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    summary:SetPoint("LEFT", title, "RIGHT", 10, 0)
    summary:SetTextColor(THEME.TEXT_MUTED[1], THEME.TEXT_MUTED[2], THEME.TEXT_MUTED[3])
    f._summary = summary

    local closeBtn = CreateFrame("Button", nil, header)
    closeBtn:SetSize(22, 22)
    closeBtn:SetPoint("RIGHT", header, "RIGHT", -4, 0)
    local closeBg = closeBtn:CreateTexture(nil, "BACKGROUND")
    closeBg:SetAllPoints(closeBtn)
    setColor(closeBg, { 0, 0, 0, 0 })
    closeBtn._bg = closeBg
    local closeTxt = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    closeTxt:SetPoint("CENTER", closeBtn, "CENTER", 0, 0)
    closeTxt:SetText("x")
    closeTxt:SetTextColor(THEME.TEXT_PARCHMENT[1], THEME.TEXT_PARCHMENT[2], THEME.TEXT_PARCHMENT[3])
    closeBtn:SetScript("OnEnter", function(self)
        setColor(self._bg, THEME.CLOSE_HOVER)
    end)
    closeBtn:SetScript("OnLeave", function(self)
        setColor(self._bg, { 0, 0, 0, 0 })
    end)
    closeBtn:SetScript("OnClick", function()
        f:Hide()
    end)

    -- Single compact filter bar (Zone dropdown, Type dropdown, Status dropdown, Search box)
    local filterBar = CreateFrame("Frame", nil, f)
    filterBar:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 6, -6)
    filterBar:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", -6, -6)
    filterBar:SetHeight(24)

    f._zoneDrop = createDropdownButton(filterBar, 128, function(self)
        openDropdownMenu(self, buildZoneOptions(), uiState.zoneFilter, function(val)
            uiState.zoneFilter = val
            UI.Refresh()
        end)
    end)
    f._zoneDrop:SetPoint("LEFT", filterBar, "LEFT", 0, 0)

    f._typeDrop = createDropdownButton(filterBar, 98, function(self)
        openDropdownMenu(self, TYPE_OPTIONS, uiState.category, function(val)
            uiState.category = val
            UI.Refresh()
        end)
    end)
    f._typeDrop:SetPoint("LEFT", f._zoneDrop, "RIGHT", 5, 0)

    f._statusDrop = createDropdownButton(filterBar, 92, function(self)
        openDropdownMenu(self, STATUS_OPTIONS, uiState.status, function(val)
            uiState.status = val
            UI.Refresh()
        end)
    end)
    f._statusDrop:SetPoint("LEFT", f._typeDrop, "RIGHT", 5, 0)

    -- Search box
    local searchWrap = CreateFrame("Frame", nil, filterBar)
    searchWrap:SetPoint("LEFT", f._statusDrop, "RIGHT", 5, 0)
    searchWrap:SetPoint("RIGHT", filterBar, "RIGHT", 0, 0)
    searchWrap:SetHeight(22)
    local searchBg = searchWrap:CreateTexture(nil, "BACKGROUND")
    searchBg:SetAllPoints(searchWrap)
    setColor(searchBg, THEME.CONTROL_BG)
    addBorder(searchWrap, THEME.BORDER_SUBTLE)

    local searchBox = CreateFrame("EditBox", nil, searchWrap)
    searchBox:SetPoint("TOPLEFT", searchWrap, "TOPLEFT", 6, -2)
    searchBox:SetPoint("BOTTOMRIGHT", searchWrap, "BOTTOMRIGHT", -6, 2)
    if searchBox.SetFontObject then
        searchBox:SetFontObject("GameFontHighlightSmall")
    end
    if searchBox.SetAutoFocus then
        searchBox:SetAutoFocus(false)
    end

    local placeholder = searchWrap:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    placeholder:SetPoint("LEFT", searchWrap, "LEFT", 6, 0)
    placeholder:SetText("Search...")
    placeholder:SetTextColor(THEME.TEXT_MUTED[1], THEME.TEXT_MUTED[2], THEME.TEXT_MUTED[3])

    searchBox:SetScript("OnTextChanged", function(self)
        local txt = self.GetText and self:GetText() or ""
        uiState.search = string.lower(ns.Util.Trim(txt))
        if uiState.search == "" then
            placeholder:Show()
        else
            placeholder:Hide()
        end
        UI.Refresh()
    end)
    searchBox:SetScript("OnEscapePressed", function(self)
        if self.ClearFocus then
            self:ClearFocus()
        end
    end)
    f._searchBox = searchBox

    -- Footer action bar (hint on left, Route / FarmHUD / Reset Visited on right)
    local footerBar = CreateFrame("Frame", nil, f)
    footerBar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 8)
    footerBar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 8)
    footerBar:SetHeight(24)

    local footerHint = footerBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    footerHint:SetPoint("LEFT", footerBar, "LEFT", 2, 0)
    footerHint:SetTextColor(THEME.TEXT_MUTED[1], THEME.TEXT_MUTED[2], THEME.TEXT_MUTED[3])
    footerHint:SetText("Click row: waypoint  |  x: delete")

    f._resetVisitedBtn = createStyledButton(footerBar, "Reset Visited", 82, 22, function()
        closeDropdownMenu()
        ns.Store.ClearVisited()
        ns.Util.Print("Cleared visited node cooldowns.")
        if ns.RefreshAll then
            ns.RefreshAll()
        end
    end)
    f._resetVisitedBtn:SetPoint("RIGHT", footerBar, "RIGHT", 0, 0)

    f._shareBtn = createStyledButton(footerBar, "Share", 54, 22, function()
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

    f._hudBtn = createStyledButton(footerBar, "FarmHUD", 64, 22, function()
        closeDropdownMenu()
        ns.FarmHUD.Toggle()
        UI.Refresh()
    end)
    f._hudBtn:SetPoint("RIGHT", f._shareBtn, "LEFT", -5, 0)

    f._routeBtn = createStyledButton(footerBar, "Start Route", 78, 22, function()
        closeDropdownMenu()
        if ns.Route.GetActiveRoute() then
            ns.Route.StopRoute()
            ns.Util.Print("Farming route stopped.")
        else
            local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or nil
            local px, py = nil, nil
            if mapID and C_Map and C_Map.GetPlayerMapPosition then
                local pos = C_Map.GetPlayerMapPosition(mapID, "player")
                if pos then
                    px, py = pos:GetXY()
                end
            end
            if mapID then
                local route, err = ns.Route.StartRoute(mapID, px, py)
                if route then
                    ns.Util.Print(string.format("Started farming loop: %d node(s).", #route.nodeIds))
                elseif err then
                    ns.Util.Print(err)
                end
            end
        end
        if ns.RefreshAll then
            ns.RefreshAll()
        end
    end)
    f._routeBtn:SetPoint("RIGHT", f._hudBtn, "LEFT", -5, 0)

    -- Scrollable node list container
    local listFrame = CreateFrame("Frame", nil, f)
    listFrame:SetPoint("TOPLEFT", filterBar, "BOTTOMLEFT", 0, -6)
    listFrame:SetPoint("BOTTOMRIGHT", footerBar, "TOPRIGHT", 0, 6)

    local listBg = listFrame:CreateTexture(nil, "BACKGROUND")
    listBg:SetAllPoints(listFrame)
    setColor(listBg, THEME.CONTROL_BG)
    addBorder(listFrame, THEME.BORDER_SUBTLE)

    local scrollFrame = CreateFrame("ScrollFrame", "HarvesterNodeScrollFrame", listFrame, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", listFrame, "TOPLEFT", 2, -2)
    scrollFrame:SetPoint("BOTTOMRIGHT", listFrame, "BOTTOMRIGHT", -24, 2)

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(WINDOW_WIDTH - 52, 100)
    if scrollFrame.SetScrollChild then
        scrollFrame:SetScrollChild(scrollChild)
    end
    f._scrollChild = scrollChild

    local emptyText = listFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyText:SetPoint("CENTER", listFrame, "CENTER", 0, 0)
    emptyText:SetTextColor(THEME.TEXT_MUTED[1], THEME.TEXT_MUTED[2], THEME.TEXT_MUTED[3])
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

    local hasRoute = ns.Route.GetActiveRoute() ~= nil
    mainFrame._routeBtn._label:SetText(hasRoute and "Stop Route" or "Start Route")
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
        mainFrame._scrollChild:SetHeight(40)
        return
    end
    mainFrame._emptyText:Hide()

    local activeTarget = ns.Route.GetCurrentTarget()
    local contentWidth = (mainFrame._scrollChild:GetWidth() or (WINDOW_WIDTH - 52))
    mainFrame._scrollChild:SetHeight(math.max(40, #nodes * ROW_PITCH + 4))

    for i = 1, #nodes do
        local node = nodes[i]
        local row = acquireRow(i, mainFrame._scrollChild)
        row._node = node
        row._isTarget = (activeTarget ~= nil and activeTarget.id == node.id)

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", mainFrame._scrollChild, "TOPLEFT", 2, -((i - 1) * ROW_PITCH + 2))
        row:SetWidth(contentWidth - 4)

        setColor(row._bg, row._isTarget and THEME.ROW_ACTIVE or THEME.ROW_BG)
        row._icon:SetTexture(ns.Catalog.CATEGORY_ICONS[node.category] or node.icon or 136248)

        local c = ns.Catalog.CATEGORY_COLORS[node.category] or { r = THEME.TEXT_PARCHMENT[1], g = THEME.TEXT_PARCHMENT[2], b = THEME.TEXT_PARCHMENT[3] }
        local variants = ns.Store.GetVariantList(node)
        local displayTitle = ns.Catalog.SPOT_LABELS[node.category] or node.name
        if #variants == 1 then
            displayTitle = string.format("%s — %s", displayTitle, variants[1].name)
        elseif #variants > 1 then
            local names = {}
            for v = 1, math.min(#variants, 3) do
                names[#names + 1] = variants[v].name
            end
            displayTitle = string.format("%s — %s", displayTitle, table.concat(names, ", "))
        end
        row._nameText:SetText(displayTitle)
        row._nameText:SetTextColor(c.r, c.g, c.b)

        local zoneName = UI.GetZoneName(node.mapID)
        row._locText:SetText(string.format("%s  (%s)", zoneName, ns.Util.FormatCoords(node.x, node.y)))

        local rem = ns.Store.GetVisitedRemainingSec(node.id)
        if rem > 0 then
            row._statusText:SetText(formatCooldown(rem))
            row._statusText:SetTextColor(THEME.WARNING[1], THEME.WARNING[2], THEME.WARNING[3])
        elseif playerMapID and node.mapID == playerMapID and px and py then
            local dist = ns.Util.YardsBetween(node.mapID, px, py, node.x, node.y)
            row._statusText:SetText("Ready  " .. ns.Util.FormatYards(dist))
            row._statusText:SetTextColor(THEME.SUCCESS[1], THEME.SUCCESS[2], THEME.SUCCESS[3])
        else
            row._statusText:SetText("Ready")
            row._statusText:SetTextColor(THEME.SUCCESS[1], THEME.SUCCESS[2], THEME.SUCCESS[3])
        end

        row._countText:SetText(string.format("Gathered x%d", node.count or 1))
        row:Show()
    end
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
