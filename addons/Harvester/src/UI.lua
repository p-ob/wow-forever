local _, ns = ...
---@type string, HarvesterNS

local UI = {}
ns.UI = UI

local Theme = _G["POBUI"].Theme
local Widgets = _G["POBUI"].Widgets
local Safe = POBCore.Safe
local ICON_PATH = "Interface\\AddOns\\Harvester\\icon.tga"
local TRASH_ICON_PATH = "Interface\\AddOns\\Harvester\\trash.tga"
local PING_ICON_PATH = "Interface\\AddOns\\Harvester\\ping.tga"
local ARROW_TEXTURE = "Interface\\Minimap\\MinimapArrow"

local WINDOW_WIDTH = 540
local MINIMIZED_WIDTH = 330
local WINDOW_HEIGHT = 420
local TITLE_HEIGHT = 28
local ZONE_HEADER_HEIGHT = 24
local ZONE_GROUP_GAP = 6
local ZONE_HEADER_BG = { 0.14, 0.11, 0.08, 0.78 }
local ROW_HEIGHT = 34
local ROW_GAP = 2
local DETAIL_LINE_HEIGHT = 18
local DETAIL_PAD_Y = 6
local CHECK_TEXTURE = "Interface\\Buttons\\UI-CheckBox-Check"

local mainFrame = nil
local isCollapsed = false
local rowPool = {}
local visibleBearingRows = {}
local zoneHeaderPool = {}
local zoneNameCache = {}
---@type table<integer, boolean>
local expandedNodes = {}
---@type table<integer, boolean>
local expandedZones = {}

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
    local ok, info = Safe.TryCall(C_Map and C_Map.GetMapInfo, mapID)
    if ok and info and type(info.name) == "string" and info.name ~= "" then
        zoneNameCache[mapID] = info.name
        return info.name
    end
    local fallback = "Map #" .. tostring(mapID)
    zoneNameCache[mapID] = fallback
    return fallback
end

local function formatCooldown(seconds)
    if seconds >= 60 then
        return string.format("%dm", math.ceil(seconds / 60))
    end
    return string.format("%ds", math.ceil(seconds))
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
        local pMap = Safe.TryNumber(C_Map and C_Map.GetBestMapForUnit, "player")
        if pMap == node.mapID then
            local okPos, pos = Safe.TryCall(C_Map and C_Map.GetPlayerMapPosition, pMap, "player")
            if okPos and type(pos) == "table" then
                local okXY, x, y = Safe.TryCall(pos.GetXY, pos)
                if okXY then
                    px, py = x, y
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

    local delBtn = Widgets.CreateActionButton(header, "", function()
        local node = row._node
        if node then
            expandedNodes[node.id] = nil
            ns.Store.DeleteNode(node.mapID, node.id)
            if ns.RefreshAll then
                ns.RefreshAll()
            end
        end
    end)
    delBtn:SetSize(24, 22)
    delBtn:SetPoint("RIGHT", header, "RIGHT", -6, 0)
    local delIcon = delBtn:CreateTexture(nil, "OVERLAY")
    delIcon:SetSize(13, 13)
    delIcon:SetPoint("CENTER", delBtn, "CENTER", 0, 0)
    delIcon:SetTexture(TRASH_ICON_PATH)
    delIcon:SetVertexColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3], 0.95)
    delBtn._icon = delIcon
    delBtn:HookScript("OnEnter", function(self)
        self._icon:SetVertexColor(1, 1, 1, 1)
    end)
    delBtn:HookScript("OnLeave", function(self)
        self._icon:SetVertexColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3], 0.95)
    end)
    Widgets.AttachTooltip(delBtn, "Delete Spot", "Remove this recorded spot from Harvester.", "ANCHOR_LEFT")
    row._delBtn = delBtn

    local pingBtn = Widgets.CreateStyledButton(header, "", 22, 22, function()
        closeDropdownMenu()
        local node = row._node
        if node and ns.Pins and ns.Pins.PingNode then
            ns.Pins.PingNode(node)
        end
    end)
    pingBtn:SetPoint("RIGHT", delBtn, "LEFT", -4, 0)
    local pingIcon = pingBtn:CreateTexture(nil, "OVERLAY")
    pingIcon:SetSize(14, 14)
    pingIcon:SetPoint("CENTER", pingBtn, "CENTER", 0, 0)
    pingIcon:SetTexture(PING_ICON_PATH)
    pingIcon:SetVertexColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3], 0.95)
    pingBtn._icon = pingIcon
    pingBtn:HookScript("OnEnter", function(self)
        self._icon:SetVertexColor(1, 1, 1, 1)
    end)
    pingBtn:HookScript("OnLeave", function(self)
        self._icon:SetVertexColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3], 0.95)
    end)
    Widgets.AttachTooltip(
        pingBtn,
        "Ping Spot",
        "Drop a 3D waypoint pin on this spot and pulse it on your Minimap (if nearby) or open and pulse it on the World Map (if far away).",
        "ANCHOR_LEFT"
    )
    row._pingBtn = pingBtn

    local dirArrow = header:CreateTexture(nil, "OVERLAY")
    dirArrow:SetSize(26, 26)
    dirArrow:SetPoint("RIGHT", pingBtn, "LEFT", -4, 0)
    dirArrow:SetTexture(ARROW_TEXTURE)
    dirArrow:Hide()
    row._dirArrow = dirArrow

    local statusText = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("RIGHT", dirArrow, "LEFT", -2, 0)
    statusText:SetWidth(140)
    statusText:SetJustifyH("RIGHT")
    row._statusText = statusText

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
        local node = self._node
        if node and GameTooltip then
            local rem = ns.Store.GetVisitedRemainingSec(node.id)
            if rem > 0 then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine("Recently Visited", Theme.WARNING[1], Theme.WARNING[2], Theme.WARNING[3])
                GameTooltip:AddLine(
                    "Respawn cooldown: " .. formatCooldown(rem) .. " remaining",
                    Theme.TEXT_PARCHMENT[1],
                    Theme.TEXT_PARCHMENT[2],
                    Theme.TEXT_PARCHMENT[3],
                    true
                )
                GameTooltip:Show()
            end
        end
    end)
    row:SetScript("OnLeave", function(self)
        setColor(self._bg, self._isTarget and Theme.ROW_ACTIVE or Theme.ROW_BG)
        if GameTooltip then
            GameTooltip:Hide()
        end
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

local function acquireZoneHeader(index, parent)
    local h = zoneHeaderPool[index]
    if h then
        return h
    end

    h = CreateFrame("Button", nil, parent)
    h:SetHeight(ZONE_HEADER_HEIGHT)

    local bg = h:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(h)
    setColor(bg, ZONE_HEADER_BG)
    h._bg = bg

    local divider = h:CreateTexture(nil, "BORDER")
    divider:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 0, 0)
    divider:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 0, 0)
    divider:SetHeight(1)
    setColor(divider, Theme.BORDER_SUBTLE)

    local chevron = Widgets.CreateChevronTexture(h, 9, "down")
    chevron:SetPoint("LEFT", h, "LEFT", 8, 0)
    if chevron.SetVertexColor then
        chevron:SetVertexColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3], 0.95)
    end
    h._chevron = chevron

    local label = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", chevron, "RIGHT", 6, 0)
    label:SetJustifyH("LEFT")
    label:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    h._label = label

    local countText = h:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countText:SetPoint("RIGHT", h, "RIGHT", -8, 0)
    countText:SetJustifyH("RIGHT")
    countText:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
    h._countText = countText

    h:SetScript("OnEnter", function(self)
        setColor(self._bg, Theme.CONTROL_HOVER)
    end)
    h:SetScript("OnLeave", function(self)
        setColor(self._bg, ZONE_HEADER_BG)
    end)
    h:SetScript("OnClick", function(self)
        closeDropdownMenu()
        local mapID = self._mapID
        if mapID then
            if expandedZones[mapID] then
                expandedZones[mapID] = nil
            else
                expandedZones[mapID] = true
            end
            UI.Refresh()
        end
    end)

    zoneHeaderPool[index] = h
    return h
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

local function updateVisibleArrowRotations(facing)
    for i = 1, #visibleBearingRows do
        local row = visibleBearingRows[i]
        if row._bearing and row._dirArrow then
            row._dirArrow:SetRotation(ns.Util.NormalizeAngle(row._bearing - facing))
        end
    end
end

local function rebuildVisibleBearingRows()
    visibleBearingRows = {}
    if not mainFrame or not mainFrame._scrollFrame then
        return
    end
    local scrollTop = (mainFrame._scrollFrame.GetVerticalScroll and mainFrame._scrollFrame:GetVerticalScroll()) or 0
    local viewH = (mainFrame._scrollFrame.GetHeight and mainFrame._scrollFrame:GetHeight()) or WINDOW_HEIGHT
    if viewH <= 0 then
        viewH = WINDOW_HEIGHT
    end
    local scrollBottom = scrollTop + viewH
    for i = 1, #rowPool do
        local row = rowPool[i]
        if row:IsShown() and row._bearing and row._dirArrow and row._dirArrow:IsShown() then
            local topY = row._topY or 0
            local botY = row._bottomY or (topY + ROW_HEIGHT)
            if botY >= scrollTop and topY <= scrollBottom then
                visibleBearingRows[#visibleBearingRows + 1] = row
            end
        end
    end
end

local function getPlayerLocation()
    local rawPlayerMapID = Safe.TryNumber(C_Map and C_Map.GetBestMapForUnit, "player")
    local playerMapID = rawPlayerMapID and math.floor(rawPlayerMapID) or nil
    local px, py = nil, nil
    if playerMapID then
        local okPos, pos = Safe.TryCall(C_Map and C_Map.GetPlayerMapPosition, playerMapID, "player")
        if okPos and type(pos) == "table" then
            local okXY, x, y = Safe.TryCall(pos.GetXY, pos)
            if okXY then
                px, py = x, y
            end
        end
    end
    return playerMapID, px, py
end

local function updateMiniRadar()
    if not mainFrame or not mainFrame._miniRadar or not isCollapsed then
        return
    end
    local mini = mainFrame._miniRadar
    local playerMapID, px, py = getPlayerLocation()
    local db = ns.Store.GetDB()

    local spot = nil
    if playerMapID and px and py then
        local activeTarget = ns.Route.GetCurrentTarget()
        if activeTarget and activeTarget.mapID == playerMapID then
            spot = activeTarget
        else
            spot = ns.Store.GetNearestNode(playerMapID, px, py, function(node)
                if ns.Store.IsVisited(node.id) then
                    return false
                end
                if uiState.category ~= "all" and node.category ~= uiState.category then
                    return false
                end
                return true
            end)
        end
    end

    if spot and playerMapID and px and py then
        mini._node = spot
        mini:EnableMouse(true)
        local dist = ns.Util.YardsBetween(playerMapID, px, py, spot.x, spot.y)
        local bearing = ns.Util.BearingToTarget(px, py, spot.x, spot.y, playerMapID)
        local rot = bearing
        if db.relativeArrows ~= false then
            local facing = Safe.TryNumber(GetPlayerFacing) or 0
            rot = ns.Util.NormalizeAngle(bearing - facing)
        end
        local c = ns.Catalog.CATEGORY_COLORS[spot.category]
            or { r = Theme.TEXT_PARCHMENT[1], g = Theme.TEXT_PARCHMENT[2], b = Theme.TEXT_PARCHMENT[3] }
        local label = ns.Catalog.SPOT_LABELS[spot.category] or spot.name

        mini._bearing = bearing
        mini._arrow:SetRotation(rot)
        if mini._arrow.SetVertexColor then
            mini._arrow:SetVertexColor(Theme.SUCCESS[1], Theme.SUCCESS[2], Theme.SUCCESS[3], 1)
        end
        mini._arrow:Show()

        mini._text:ClearAllPoints()
        mini._text:SetPoint("RIGHT", mini._arrow, "LEFT", -2, 0)
        mini._text:SetText(label .. "  " .. ns.Util.FormatYards(dist))
        mini._text:SetTextColor(c.r, c.g, c.b)

        mini._icon:SetTexture(ns.Catalog.CATEGORY_ICONS[spot.category] or spot.icon or 136248)
        mini._icon:ClearAllPoints()
        mini._icon:SetPoint("RIGHT", mini._text, "LEFT", -5, 0)
        mini._icon:Show()
    else
        mini._node = nil
        mini._bearing = nil
        mini:EnableMouse(false)
        if mini._hoverBg then
            mini._hoverBg:Hide()
        end
        mini._icon:Hide()
        mini._arrow:Hide()
        mini._text:ClearAllPoints()
        mini._text:SetPoint("RIGHT", mini, "RIGHT", -4, 0)
        mini._text:SetText("No ready spots")
        mini._text:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
    end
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

    -- Keep Ready/Visited cooldowns and distances fresh every 1s, and smoothly rotate direction arrows as you turn.
    local refreshElapsed = 0
    local lastFacing = nil
    f:SetScript("OnUpdate", function(_, elapsed)
        local db = ns.Store.GetDB()
        if db.relativeArrows ~= false then
            local facing = Safe.TryNumber(GetPlayerFacing) or 0
            if facing ~= lastFacing then
                lastFacing = facing
                if isCollapsed then
                    local mini = f._miniRadar
                    if mini and mini._bearing and mini._arrow and mini._arrow:IsShown() then
                        mini._arrow:SetRotation(ns.Util.NormalizeAngle(mini._bearing - facing))
                    end
                else
                    if f._compassBtn and f._compassBtn._icon then
                        f._compassBtn._icon:SetRotation(ns.Util.NormalizeAngle(-facing))
                    end
                    updateVisibleArrowRotations(facing)
                end
            end
        end
        refreshElapsed = refreshElapsed + elapsed
        if refreshElapsed >= 1.0 then
            refreshElapsed = 0
            if isCollapsed then
                updateMiniRadar()
            else
                UI.Refresh()
            end
        end
    end)

    Widgets.RegisterEscClosable("HarvesterMainFrame")

    -- Header bar (shared POBUI marble + gold title + minimize & close buttons)
    local header = Widgets.CreateWindowHeader(f, {
        height = TITLE_HEIGHT,
        title = "Harvester",
        icon = ICON_PATH,
        onDragStart = closeDropdownMenu,
        onClose = function()
            f:Hide()
        end,
    })

    local collapseBtn = Widgets.CreateTitleButton(header, "-", Theme.CONTROL_HOVER, function()
        UI.ToggleCollapse()
    end)
    if header._closeBtn then
        collapseBtn:SetPoint("RIGHT", header._closeBtn, "LEFT", -2, 0)
    else
        collapseBtn:SetPoint("RIGHT", header, "RIGHT", -4, 0)
    end
    Widgets.AttachTooltip(
        collapseBtn,
        function()
            return isCollapsed and "Expand Harvester" or "Minimize Harvester"
        end,
        "Collapses Harvester to its title bar (or double-click the title bar)."
    )
    f._collapseBtn = collapseBtn

    local settingsBtn = Widgets.CreateTitleIconButton(header, "Interface\\Buttons\\UI-OptionsButton", Theme.CONTROL_HOVER, function()
        closeDropdownMenu()
        if ns.SettingsUI then
            ns.SettingsUI.Open()
        end
    end)
    settingsBtn:SetPoint("RIGHT", collapseBtn, "LEFT", -2, 0)
    Widgets.AttachTooltip(settingsBtn, "Harvester Settings", "Open Harvester in Options -> AddOns (/hv settings).")
    f._settingsBtn = settingsBtn

    -- Compact inline mini-radar shown inside the title bar when minimized (click to ping)
    local miniRadar = CreateFrame("Button", nil, header)
    miniRadar:SetPoint("LEFT", header._title, "RIGHT", 8, 0)
    miniRadar:SetPoint("RIGHT", settingsBtn, "LEFT", -6, 0)
    miniRadar:SetHeight(TITLE_HEIGHT - 4)
    local miniHoverBg = miniRadar:CreateTexture(nil, "BACKGROUND")
    miniHoverBg:SetAllPoints(miniRadar)
    setColor(miniHoverBg, Theme.ROW_HOVER)
    miniHoverBg:Hide()
    miniRadar._hoverBg = miniHoverBg

    local miniArrow = miniRadar:CreateTexture(nil, "OVERLAY")
    miniArrow:SetSize(24, 24)
    miniArrow:SetPoint("RIGHT", miniRadar, "RIGHT", 0, 0)
    miniArrow:SetTexture(ARROW_TEXTURE)
    miniArrow:Hide()
    miniRadar._arrow = miniArrow

    local miniText = miniRadar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    miniText:SetPoint("RIGHT", miniArrow, "LEFT", -2, 0)
    miniText:SetJustifyH("RIGHT")
    miniRadar._text = miniText

    local miniIcon = miniRadar:CreateTexture(nil, "ARTWORK")
    miniIcon:SetSize(15, 15)
    miniIcon:SetPoint("RIGHT", miniText, "LEFT", -5, 0)
    miniIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    miniIcon:Hide()
    miniRadar._icon = miniIcon

    miniRadar:SetScript("OnEnter", function(self)
        if self._node then
            self._hoverBg:Show()
        end
    end)
    miniRadar:SetScript("OnLeave", function(self)
        self._hoverBg:Hide()
    end)
    miniRadar:SetScript("OnClick", function(self)
        closeDropdownMenu()
        if self._node and ns.Pins and ns.Pins.PingNode then
            ns.Pins.PingNode(self._node)
        end
    end)
    Widgets.AttachTooltip(
        miniRadar,
        function()
            return miniRadar._node and "Ping Nearest Spot" or ""
        end,
        "Click to drop a 3D waypoint pin and pulse this spot on your Minimap (if nearby) or World Map (if far away).",
        "ANCHOR_BOTTOM"
    )

    miniRadar:EnableMouse(false)
    miniRadar:Hide()
    f._miniRadar = miniRadar

    local lastHeaderClickAt = 0
    header:SetScript("OnMouseUp", function(_, button)
        if button ~= "LeftButton" then
            return
        end
        local now = Safe.TryNumber(GetTime) or 0
        if (now - lastHeaderClickAt) <= 0.35 then
            lastHeaderClickAt = 0
            UI.ToggleCollapse()
        else
            lastHeaderClickAt = now
        end
    end)

    -- Single compact filter bar (Zone dropdown, Type dropdown, Status dropdown, Search box)
    local filterBar = CreateFrame("Frame", nil, f)
    filterBar:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 6, -6)
    filterBar:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", -6, -6)
    filterBar:SetHeight(24)
    f._filterBar = filterBar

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

    -- Footer action bar (Compass mode toggle on left; FarmHUD / Share / Reset Visited on right)
    local footerBar = CreateFrame("Frame", nil, f)
    footerBar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 8)
    footerBar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 8)
    footerBar:SetHeight(24)
    f._footerBar = footerBar

    f._compassBtn = Widgets.CreateStyledButton(footerBar, "", 26, 22, function()
        closeDropdownMenu()
        local db = ns.Store.GetDB()
        db.relativeArrows = (db.relativeArrows == false)
        lastFacing = nil
        UI.Refresh()
    end)
    f._compassBtn:SetPoint("LEFT", footerBar, "LEFT", 0, 0)
    local compassIcon = f._compassBtn:CreateTexture(nil, "OVERLAY")
    compassIcon:SetSize(26, 26)
    compassIcon:SetPoint("CENTER", f._compassBtn, "CENTER", 0, 0)
    compassIcon:SetTexture(ARROW_TEXTURE)
    compassIcon:SetVertexColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3], 1)
    f._compassBtn._icon = compassIcon
    Widgets.AttachTooltip(
        f._compassBtn,
        function()
            local db = ns.Store.GetDB()
            return db.relativeArrows ~= false and "Compass: Rotating" or "Compass: North-Up"
        end,
        function()
            local db = ns.Store.GetDB()
            if db.relativeArrows ~= false then
                return "Arrows rotate as you turn. Click to lock North-Up."
            end
            return "Arrows use fixed North-Up directions. Click to rotate with your facing."
        end,
        "ANCHOR_TOP"
    )

    f._resetVisitedBtn = Widgets.CreateActionButton(footerBar, "Reset Visited", function()
        closeDropdownMenu()
        ns.Store.ClearVisited()
        ns.Util.Print("Cleared visited node cooldowns.")
        if ns.RefreshAll then
            ns.RefreshAll()
        end
    end)
    f._resetVisitedBtn:SetSize(96, 22)
    f._resetVisitedBtn:SetPoint("RIGHT", footerBar, "RIGHT", 0, 0)

    f._shareBtn = Widgets.CreateActionButton(footerBar, "Share", function()
        closeDropdownMenu()
        local rawMapID = type(uiState.zoneFilter) == "number" and uiState.zoneFilter
            or Safe.TryNumber(C_Map and C_Map.GetBestMapForUnit, "player")
            or nil
        if not rawMapID then
            ns.Util.Print("Select a zone or stand in a zone to share its nodes.")
            return
        end
        local mapID = math.floor(rawMapID)
        local channel = nil
        if Safe.TryBool(IsInGuild) then
            channel = "GUILD"
        elseif Safe.TryBool(IsInRaid) then
            channel = "RAID"
        elseif Safe.TryBool(IsInGroup) then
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
    f._shareBtn:SetSize(64, 22)
    f._shareBtn:SetPoint("RIGHT", f._resetVisitedBtn, "LEFT", -6, 0)

    f._hudBtn = Widgets.CreateActionButton(footerBar, "FarmHUD", function()
        closeDropdownMenu()
        ns.FarmHUD.Toggle()
        UI.Refresh()
    end)
    f._hudBtn:SetSize(74, 22)
    f._hudBtn:SetPoint("RIGHT", f._shareBtn, "LEFT", -6, 0)

    f._visionBtn = Widgets.CreateActionButton(footerBar, "Vision", function()
        closeDropdownMenu()
        ns.Vision.Toggle()
        UI.Refresh()
    end)
    f._visionBtn:SetSize(78, 22)
    f._visionBtn:SetPoint("RIGHT", f._hudBtn, "LEFT", -6, 0)
    Widgets.AttachTooltip(
        f._visionBtn,
        "Gather Vision",
        "Highlight nearby herbs, ore veins, and chests with floating icons, outlines, and on-screen callouts. Restores your settings when turned off or on logout.",
        "ANCHOR_TOP"
    )

    -- Scrollable node list container
    local listFrame = CreateFrame("Frame", nil, f)
    listFrame:SetPoint("TOPLEFT", filterBar, "BOTTOMLEFT", 0, -6)
    listFrame:SetPoint("BOTTOMRIGHT", footerBar, "TOPRIGHT", 0, 6)
    Widgets.StylePanel(listFrame, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)
    f._listFrame = listFrame

    local scrollFrame, scrollChild, _, updateScroll = Widgets.CreateScrollPane(listFrame, {
        childWidth = WINDOW_WIDTH - 34,
        onBeforeScroll = closeDropdownMenu,
    })
    if scrollFrame.HookScript then
        scrollFrame:HookScript("OnVerticalScroll", function()
            rebuildVisibleBearingRows()
            local db = ns.Store.GetDB()
            if db.relativeArrows ~= false then
                local facing = Safe.TryNumber(GetPlayerFacing) or 0
                updateVisibleArrowRotations(facing)
            end
        end)
    end
    f._scrollFrame = scrollFrame
    f._scrollChild = scrollChild
    f._updateScroll = updateScroll

    local emptyText = listFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyText:SetPoint("CENTER", listFrame, "CENTER", 0, 0)
    emptyText:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
    emptyText:SetText("No recorded nodes match this filter.\nGather ore, herbs, or fishing pools to record them automatically.")
    emptyText:Hide()
    f._emptyText = emptyText
    f._rowPool = rowPool
    f._zoneHeaderPool = zoneHeaderPool

    f:Hide()
    mainFrame = f
end

local function renderNodeRow(rowIdx, node, parent, contentWidth, yOffset, activeTarget, playerMapID, px, py, showZoneInLoc)
    local row = acquireRow(rowIdx, parent)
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

    local coords = ns.Util.FormatCoords(node.x, node.y)
    if showZoneInLoc then
        local zoneName = UI.GetZoneName(node.mapID)
        row._locText:SetText(string.format("%s  (%s)", zoneName, coords))
    else
        row._locText:SetText(coords)
    end

    local rem = ns.Store.GetVisitedRemainingSec(node.id)
    local statusColor = rem > 0 and Theme.WARNING or Theme.SUCCESS
    local distSuffix = ""
    if playerMapID and node.mapID == playerMapID and px and py then
        local dist = ns.Util.YardsBetween(node.mapID, px, py, node.x, node.y)
        local bearing = ns.Util.BearingToTarget(px, py, node.x, node.y, node.mapID)
        local db = ns.Store.GetDB()
        local rot = bearing
        if db.relativeArrows ~= false then
            local facing = Safe.TryNumber(GetPlayerFacing) or 0
            rot = ns.Util.NormalizeAngle(bearing - facing)
        end
        distSuffix = "  " .. ns.Util.FormatYards(dist)
        row._bearing = bearing
        row._dirArrow:SetRotation(rot)
        if row._dirArrow.SetVertexColor then
            row._dirArrow:SetVertexColor(statusColor[1], statusColor[2], statusColor[3], 1)
        end
        row._dirArrow:Show()
        row._statusText:ClearAllPoints()
        row._statusText:SetPoint("RIGHT", row._dirArrow, "LEFT", -2, 0)
    else
        row._bearing = nil
        row._dirArrow:Hide()
        row._statusText:ClearAllPoints()
        row._statusText:SetPoint("RIGHT", row._pingBtn, "LEFT", -8, 0)
    end
    row._statusText:SetText((rem > 0 and "Visited" or "Ready") .. distSuffix)
    row._statusText:SetTextColor(statusColor[1], statusColor[2], statusColor[3])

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

    row._topY = yOffset
    row._bottomY = yOffset + rowHeight
    row:SetHeight(rowHeight)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 2, -yOffset)
    row:SetWidth(contentWidth - 4)
    row:Show()

    return yOffset + rowHeight + ROW_GAP
end

function UI.Refresh()
    if not mainFrame or not mainFrame:IsShown() or isCollapsed then
        return
    end

    local zoneLabel = "All Zones"
    if uiState.zoneFilter == "current" then
        zoneLabel = "Current Zone"
    elseif type(uiState.zoneFilter) == "number" then
        zoneLabel = UI.GetZoneName(uiState.zoneFilter)
    end
    mainFrame._zoneDrop._label:SetText(zoneLabel)
    mainFrame._typeDrop._label:SetText(labelForOption(TYPE_OPTIONS, uiState.category, "All Types"))
    mainFrame._statusDrop._label:SetText(labelForOption(STATUS_OPTIONS, uiState.status, "All Status"))

    mainFrame._hudBtn:SetText(ns.FarmHUD.IsEnabled() and "HUD: On" or "FarmHUD")
    if mainFrame._visionBtn then
        mainFrame._visionBtn:SetText(ns.Vision.IsEnabled() and "Vision: On" or "Vision")
    end
    if mainFrame._compassBtn and mainFrame._compassBtn._icon then
        local db = ns.Store.GetDB()
        if db.relativeArrows ~= false then
            local facing = Safe.TryNumber(GetPlayerFacing) or 0
            mainFrame._compassBtn._icon:SetRotation(ns.Util.NormalizeAngle(-facing))
            if mainFrame._compassBtn._icon.SetVertexColor then
                mainFrame._compassBtn._icon:SetVertexColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3], 1)
            end
            Widgets.SetBorderColor(mainFrame._compassBtn, Theme.BORDER_GOLD)
        else
            mainFrame._compassBtn._icon:SetRotation(0)
            if mainFrame._compassBtn._icon.SetVertexColor then
                mainFrame._compassBtn._icon:SetVertexColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3], 0.9)
            end
            Widgets.SetBorderColor(mainFrame._compassBtn, Theme.BORDER_SUBTLE)
        end
    end

    local playerMapID, px, py = getPlayerLocation()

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

    -- Precompute distances for current-zone nodes so sorting is O(N) distance calls and deterministic
    ---@type table<integer, number>?
    local distById = nil
    if playerMapID and px and py then
        distById = {}
        for i = 1, #nodes do
            local n = nodes[i]
            if n.mapID == playerMapID then
                distById[n.id] = ns.Util.YardsBetween(playerMapID, px, py, n.x, n.y)
            end
        end
    end

    -- Sort: current zone first (by proximity when position known), then zone name, then mapID, then node name
    table.sort(nodes, function(a, b)
        local aHere = (playerMapID ~= nil and a.mapID == playerMapID)
        local bHere = (playerMapID ~= nil and b.mapID == playerMapID)
        if aHere ~= bHere then
            return aHere
        end
        if aHere and bHere and distById then
            local da = distById[a.id]
            local dbDist = distById[b.id]
            if da ~= nil and dbDist ~= nil and da ~= dbDist then
                return da < dbDist
            end
        end
        local za = UI.GetZoneName(a.mapID)
        local zb = UI.GetZoneName(b.mapID)
        if za ~= zb then
            return za < zb
        end
        if a.mapID ~= b.mapID then
            return a.mapID < b.mapID
        end
        if a.name ~= b.name then
            return a.name < b.name
        end
        return a.id < b.id
    end)

    for i = 1, #rowPool do
        rowPool[i]:Hide()
    end
    for i = 1, #zoneHeaderPool do
        zoneHeaderPool[i]:Hide()
    end

    if #nodes == 0 then
        visibleBearingRows = {}
        mainFrame._emptyText:Show()
        Widgets.ApplyScrollHeight(mainFrame._scrollFrame, mainFrame._scrollChild, mainFrame._updateScroll, 1)
        return
    end
    mainFrame._emptyText:Hide()

    local activeTarget = ns.Route.GetCurrentTarget()
    local contentWidth = (mainFrame._scrollChild:GetWidth() or (WINDOW_WIDTH - 34))
    local yOffset = 2

    if uiState.zoneFilter == "all" then
        local groups = {}
        local currentGroup = nil
        for i = 1, #nodes do
            local node = nodes[i]
            if not currentGroup or currentGroup.mapID ~= node.mapID then
                currentGroup = {
                    mapID = node.mapID,
                    zoneName = UI.GetZoneName(node.mapID),
                    nodes = {},
                }
                groups[#groups + 1] = currentGroup
            end
            currentGroup.nodes[#currentGroup.nodes + 1] = node
        end

        local rowIdx = 0
        for g = 1, #groups do
            local group = groups[g]
            if g > 1 then
                yOffset = yOffset + ZONE_GROUP_GAP
            end

            local h = acquireZoneHeader(g, mainFrame._scrollChild)
            h._mapID = group.mapID
            local isExpanded = expandedZones[group.mapID] == true
            Widgets.SetChevronDirection(h._chevron, isExpanded and "down" or "right")
            h._label:SetText(group.zoneName)
            local spotWord = #group.nodes == 1 and "spot" or "spots"
            h._countText:SetText(string.format("%d %s", #group.nodes, spotWord))
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", mainFrame._scrollChild, "TOPLEFT", 2, -yOffset)
            h:SetWidth(contentWidth - 4)
            h:Show()

            yOffset = yOffset + ZONE_HEADER_HEIGHT + ROW_GAP

            if isExpanded then
                for n = 1, #group.nodes do
                    rowIdx = rowIdx + 1
                    yOffset = renderNodeRow(
                        rowIdx,
                        group.nodes[n],
                        mainFrame._scrollChild,
                        contentWidth,
                        yOffset,
                        activeTarget,
                        playerMapID,
                        px,
                        py,
                        false
                    )
                end
            end
        end
    else
        for i = 1, #nodes do
            yOffset = renderNodeRow(
                i,
                nodes[i],
                mainFrame._scrollChild,
                contentWidth,
                yOffset,
                activeTarget,
                playerMapID,
                px,
                py,
                true
            )
        end
    end

    Widgets.ApplyScrollHeight(mainFrame._scrollFrame, mainFrame._scrollChild, mainFrame._updateScroll, math.max(40, yOffset + 2))
    rebuildVisibleBearingRows()
end

local function resetZoneExpansionForOpen()
    expandedZones = {}
    local rawMapID = Safe.TryNumber(C_Map and C_Map.GetBestMapForUnit, "player")
    if rawMapID then
        expandedZones[math.floor(rawMapID)] = true
    end
end

local function applyCollapsedState(collapsed)
    isCollapsed = collapsed and true or false
    if not mainFrame then
        return
    end
    closeDropdownMenu()
    if mainFrame.GetLeft and UIParent and UIParent.GetTop then
        Widgets.AnchorToTopLeft(mainFrame)
    end
    if mainFrame._collapseBtn and mainFrame._collapseBtn._label then
        mainFrame._collapseBtn._label:SetText(isCollapsed and "+" or "-")
    end
    if isCollapsed then
        if mainFrame._filterBar then mainFrame._filterBar:Hide() end
        if mainFrame._listFrame then mainFrame._listFrame:Hide() end
        if mainFrame._footerBar then mainFrame._footerBar:Hide() end
        mainFrame:SetSize(MINIMIZED_WIDTH, TITLE_HEIGHT + 8)
        if mainFrame._miniRadar then
            mainFrame._miniRadar:Show()
            updateMiniRadar()
        end
    else
        if mainFrame._miniRadar then mainFrame._miniRadar:Hide() end
        mainFrame:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
        if mainFrame._filterBar then mainFrame._filterBar:Show() end
        if mainFrame._listFrame then mainFrame._listFrame:Show() end
        if mainFrame._footerBar then mainFrame._footerBar:Show() end
        if mainFrame:IsShown() then
            UI.Refresh()
        end
    end
end

function UI.SetCollapsed(collapsed)
    UI.Init()
    applyCollapsedState(collapsed)
end

function UI.ToggleCollapse()
    UI.Init()
    applyCollapsedState(not isCollapsed)
    return isCollapsed
end

function UI.IsCollapsed()
    return isCollapsed
end

function UI.Show()
    UI.Init()
    if mainFrame then
        if not mainFrame:IsShown() then
            resetZoneExpansionForOpen()
            if isCollapsed then
                applyCollapsedState(false)
            end
        end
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
    resetZoneExpansionForOpen()
    if isCollapsed then
        applyCollapsedState(false)
    end
    mainFrame:Show()
    UI.Refresh()
    return true
end

function UI.IsShown()
    return mainFrame ~= nil and mainFrame:IsShown() == true
end

function UI.GetFrame()
    return mainFrame
end
