local _, ns = ...
---@type string, HarvesterNS

local Pins = {}
ns.Pins = Pins

local worldMapOverlay = nil
local worldMapPinPool = {}
local worldMapLinePool = {}
local minimapPinPool = {}
local minimapHooked = false
local worldMapHooked = false

local MINIMAP_UPDATE_INTERVAL = 0.05
local CONTINENT_ZOOM_THRESHOLD = 0.45
local minimapElapsed = 0

local function getWorldMapFrame()
    return _G["WorldMapFrame"]
end

local function getMinimapFrame()
    return _G["Minimap"]
end

local function getWorldMapCanvas()
    local wmf = getWorldMapFrame()
    if not wmf then
        return nil
    end
    if wmf.GetCanvas then
        return wmf:GetCanvas()
    end
    if wmf.ScrollContainer and wmf.ScrollContainer.Child then
        return wmf.ScrollContainer.Child
    end
    return nil
end

local function getWorldMapZoomPercent(wmf)
    if not wmf then
        return 0
    end
    if wmf.GetCanvasZoomPercent then
        return wmf:GetCanvasZoomPercent() or 0
    end
    if wmf.ScrollContainer and wmf.ScrollContainer.GetZoomPercent then
        return wmf.ScrollContainer:GetZoomPercent() or 0
    end
    return 0
end

local function getWorldMapCanvasScale(wmf)
    if wmf and wmf.ScrollContainer and wmf.ScrollContainer.GetCanvasScale then
        local s = wmf.ScrollContainer:GetCanvasScale()
        if s and s > 0 then
            return s
        end
    end
    return 1
end

local function getMapType(mapID)
    if mapID and C_Map and C_Map.GetMapInfo then
        local info = C_Map.GetMapInfo(mapID)
        if info and type(info.mapType) == "number" then
            return info.mapType
        end
    end
    return 3 -- Default to Zone when mapType is unavailable
end

local function ensureWorldMapOverlay()
    if worldMapOverlay then
        return worldMapOverlay
    end
    local canvas = getWorldMapCanvas()
    if not canvas then
        return nil
    end
    local f = CreateFrame("Frame", "HarvesterWorldMapOverlay", canvas)
    f:SetAllPoints(canvas)
    -- MapCanvas detail tiles render at high frame levels (~1000-2000); place pins above them.
    f:SetFrameLevel(math.max((canvas:GetFrameLevel() or 1) + 2200, 2200))
    worldMapOverlay = f
    return f
end

local function acquireWorldMapPin(index, parent)
    local pin = worldMapPinPool[index]
    if pin then
        return pin
    end
    pin = CreateFrame("Button", nil, parent)
    pin:SetSize(16, 16)
    pin:SetFrameLevel((parent:GetFrameLevel() or 2200) + 10)
    pin:EnableMouse(true)

    local bg = pin:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(pin)
    bg:SetColorTexture(0, 0, 0, 0.75)
    pin.bg = bg

    local icon = pin:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", pin, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", pin, "BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    pin.icon = icon

    local border = pin:CreateTexture(nil, "OVERLAY")
    border:SetPoint("TOPLEFT", pin, "TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", pin, "BOTTOMRIGHT", 1, -1)
    border:SetColorTexture(1, 0.82, 0, 0)
    pin.border = border

    pin:SetScript("OnEnter", function(self)
        local node = self.node
        local tip = _G.GameTooltip
        if not node or not tip then
            return
        end
        tip:SetOwner(self, "ANCHOR_RIGHT")
        local c = ns.Catalog.CATEGORY_COLORS[node.category] or { r = 1, g = 1, b = 1 }
        local spotLabel = ns.Catalog.SPOT_LABELS[node.category] or ns.Catalog.CATEGORY_LABELS[node.category] or "Resource Spot"
        tip:AddLine(spotLabel, c.r, c.g, c.b)
        tip:AddLine(
            string.format("%s (%s)", ns.UI and ns.UI.GetZoneName(node.mapID) or ("Map #" .. tostring(node.mapID)), ns.Util.FormatCoords(node.x, node.y)),
            0.78,
            0.74,
            0.66
        )
        local variants = ns.Store.GetVariantList(node)
        if #variants > 0 then
            tip:AddLine("Seen:", 0.92, 0.86, 0.72)
            for v = 1, #variants do
                local item = variants[v]
                if item.count > 0 then
                    tip:AddLine(string.format("  %s (x%d)", item.name, item.count), 1, 1, 1)
                else
                    tip:AddLine(string.format("  %s (spotted)", item.name), 1, 1, 1)
                end
            end
        elseif node.count and node.count > 1 then
            tip:AddLine(string.format("Gathered %d times", node.count), 0.7, 0.7, 0.7)
        end
        local rem = ns.Store.GetVisitedRemainingSec(node.id)
        if rem > 0 then
            local mins = math.ceil(rem / 60)
            tip:AddLine(string.format("Visited recently (~%dm cooldown)", mins), 0.95, 0.72, 0.36)
        end
        tip:AddLine("Click to set waypoint", 0.3, 0.9, 0.4)
        tip:Show()
    end)

    pin:SetScript("OnLeave", function()
        local tip = _G.GameTooltip
        if tip then
            tip:Hide()
        end
    end)

    pin:SetScript("OnClick", function(self)
        local node = self.node
        if node then
            ns.Route.SetSingleTarget(node)
            ns.Util.Print(string.format("Waypoint set to %s (%s).", node.name, ns.Util.FormatCoords(node.x, node.y)))
            if ns.RefreshAll then
                ns.RefreshAll()
            end
        end
    end)

    worldMapPinPool[index] = pin
    return pin
end

local function acquireWorldMapLine(index, parent)
    local line = worldMapLinePool[index]
    if line then
        return line
    end
    if not parent.CreateLine then
        return nil
    end
    line = parent:CreateLine(nil, "BACKGROUND")
    line:SetThickness(2)
    worldMapLinePool[index] = line
    return line
end

function Pins.RefreshWorldMap()
    local wmf = getWorldMapFrame()
    if not wmf or not wmf:IsShown() then
        return
    end
    local overlay = ensureWorldMapOverlay()
    if not overlay then
        return
    end

    -- Hide previous pins & lines
    for i = 1, #worldMapPinPool do
        worldMapPinPool[i]:Hide()
    end
    for i = 1, #worldMapLinePool do
        worldMapLinePool[i]:Hide()
    end

    local db = ns.Store.GetDB()
    if not db.showWorldMapPins then
        return
    end

    local mapID = wmf.GetMapID and wmf:GetMapID() or nil
    if not mapID then
        return
    end

    local canvas = getWorldMapCanvas()
    if not canvas then
        return
    end
    local width = canvas:GetWidth() or 0
    local height = canvas:GetHeight() or 0
    if width <= 0 or height <= 0 then
        return
    end

    local profState = ns.Professions.GetState()
    local mapType = getMapType(mapID)
    local zoomPct = getWorldMapZoomPercent(wmf)
    local canvasScale = getWorldMapCanvasScale(wmf)
    -- Counter-scale by the exact canvasScale so pins keep a consistent on-screen pixel size at every zoom level.
    local invScale = (canvasScale > 0) and (1 / canvasScale) or 1

    -- Build display list of { node, x, y } depending on map hierarchy & zoom:
    -- - World (0/1): hide pins to keep Azeroth overview clean
    -- - Continent (2): only show projected child-zone pins when mouse-wheel zoomed in (>= 45%)
    -- - Zone / Dungeon / Micro (>= 3): show all matching recorded nodes in this zone
    local displayEntries = {}

    if mapType >= 3 then
        local nodes = ns.Store.GetNodesForMap(mapID, function(node)
            return ns.Professions.ShouldShowCategory(node.category, db, profState)
        end)
        for i = 1, #nodes do
            local n = nodes[i]
            displayEntries[#displayEntries + 1] = { node = n, x = n.x, y = n.y }
        end
    elseif mapType == 2 and zoomPct >= CONTINENT_ZOOM_THRESHOLD and C_Map and C_Map.GetMapRectOnMap then
        local allNodes = ns.Store.GetAllNodes(function(node)
            return ns.Professions.ShouldShowCategory(node.category, db, profState)
        end)
        local rectCache = {}
        for i = 1, #allNodes do
            local n = allNodes[i]
            local rect = rectCache[n.mapID]
            if rect == nil then
                local minX, maxX, minY, maxY = C_Map.GetMapRectOnMap(n.mapID, mapID)
                if minX and maxX and minY and maxY and maxX > minX and maxY > minY then
                    rect = { minX, maxX, minY, maxY }
                else
                    rect = false
                end
                rectCache[n.mapID] = rect
            end
            if rect then
                local px = rect[1] + n.x * (rect[2] - rect[1])
                local py = rect[3] + n.y * (rect[4] - rect[3])
                if px >= 0 and px <= 1 and py >= 0 and py <= 1 then
                    displayEntries[#displayEntries + 1] = { node = n, x = px, y = py }
                end
            end
        end
    end

    local activeTarget = ns.Route.GetCurrentTarget()
    for i = 1, #displayEntries do
        local entry = displayEntries[i]
        local node = entry.node
        local pin = acquireWorldMapPin(i, overlay)
        pin.node = node
        pin.icon:SetTexture(ns.Catalog.CATEGORY_ICONS[node.category] or node.icon or 136248)
        local isTarget = activeTarget and activeTarget.id == node.id
        local isVisited = ns.Store.IsVisited(node.id)
        local baseSize = isTarget and 20 or 15
        local scaledSize = math.max(5, math.min(28, baseSize * invScale))
        pin:SetSize(scaledSize, scaledSize)
        if isTarget then
            pin.bg:SetColorTexture(0.2, 0.95, 0.35, 0.95)
            pin:SetAlpha(1.0)
        else
            pin.bg:SetColorTexture(0, 0, 0, 0.78)
            pin:SetAlpha(isVisited and 0.42 or 1.0)
        end
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", overlay, "TOPLEFT", entry.x * width, -entry.y * height)
        pin:Show()
    end

    -- Draw active farming route loop lines if on this map
    local route = ns.Route.GetActiveRoute()
    if db.showRouteLines and route and route.mapID == mapID and not route.isSingleTarget and #route.nodeIds >= 2 then
        local count = #route.nodeIds
        for i = 1, count do
            local a = ns.Store.GetNodeById(mapID, route.nodeIds[i])
            local b = ns.Store.GetNodeById(mapID, route.nodeIds[(i % count) + 1])
            if a and b then
                local line = acquireWorldMapLine(i, overlay)
                if line then
                    line:SetStartPoint("TOPLEFT", overlay, a.x * width, -a.y * height)
                    line:SetEndPoint("TOPLEFT", overlay, b.x * width, -b.y * height)
                    if i == route.currentIndex then
                        line:SetColorTexture(0.3, 1.0, 0.45, 0.9)
                    else
                        line:SetColorTexture(0.95, 0.82, 0.25, 0.55)
                    end
                    line:Show()
                end
            end
        end
    end
end

local function acquireMinimapPin(index, minimap)
    local pin = minimapPinPool[index]
    if pin then
        return pin
    end
    pin = CreateFrame("Frame", nil, minimap)
    pin:SetSize(12, 12)
    pin:SetFrameLevel((minimap:GetFrameLevel() or 1) + 8)

    local bg = pin:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(pin)
    bg:SetColorTexture(0, 0, 0, 0.75)
    pin.bg = bg

    local icon = pin:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", pin, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", pin, "BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    pin.icon = icon

    minimapPinPool[index] = pin
    return pin
end

function Pins.UpdateMinimap()
    local minimap = getMinimapFrame()
    if not minimap or not minimap:IsShown() then
        return
    end

    for i = 1, #minimapPinPool do
        minimapPinPool[i]:Hide()
    end

    local db = ns.Store.GetDB()
    if not db.showMinimapPins then
        return
    end
    if not C_Map or not C_Map.GetBestMapForUnit or not C_Map.GetPlayerMapPosition then
        return
    end

    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID then
        return
    end
    local pos = C_Map.GetPlayerMapPosition(mapID, "player")
    if not pos then
        return
    end
    local px, py = pos:GetXY()
    if not px or not py then
        return
    end

    if ns.Store.CheckProximityVisits(mapID, px, py) then
        Pins.RefreshWorldMap()
    end

    local viewRadiusYards = (C_Minimap and C_Minimap.GetViewRadius and C_Minimap.GetViewRadius()) or 140
    if viewRadiusYards <= 0 then
        viewRadiusYards = 140
    end

    local minimapRadiusPx = (minimap:GetWidth() or 140) * 0.46
    local mapW, mapH = ns.Util.GetMapSizeYards(mapID)

    local rotateMinimap = false
    if C_CVar and C_CVar.GetCVarBool then
        rotateMinimap = C_CVar.GetCVarBool("rotateMinimap") == true
    end
    if rotateMinimap and C_Minimap and C_Minimap.IsRotateMinimapIgnored and C_Minimap.IsRotateMinimapIgnored() then
        rotateMinimap = false
    end
    local facing = rotateMinimap and (GetPlayerFacing and GetPlayerFacing() or 0) or 0
    local cosF = math.cos(-facing)
    local sinF = math.sin(-facing)

    local profState = ns.Professions.GetState()
    local nodes = ns.Store.GetNodesForMap(mapID, function(node)
        if not ns.Professions.ShouldShowCategory(node.category, db, profState) then
            return false
        end
        return ns.Store.IsNodeVisibleAt(node, mapID, px, py)
    end)

    local activeTarget = ns.Route.GetCurrentTarget()
    local shown = 0
    for i = 1, #nodes do
        local node = nodes[i]
        local dxYards = (node.x - px) * mapW  -- positive = East
        local dyYards = (py - node.y) * mapH  -- positive = North
        local distYards = math.sqrt(dxYards * dxYards + dyYards * dyYards)
        if distYards <= viewRadiusYards then
            local rx = dxYards
            local ry = dyYards
            if rotateMinimap then
                rx = dxYards * cosF - dyYards * sinF
                ry = dxYards * sinF + dyYards * cosF
            end
            local scale = minimapRadiusPx / viewRadiusYards
            shown = shown + 1
            local pin = acquireMinimapPin(shown, minimap)
            pin.icon:SetTexture(ns.Catalog.CATEGORY_ICONS[node.category] or node.icon or 136248)
            local isTarget = activeTarget and activeTarget.id == node.id
            if isTarget then
                pin:SetSize(15, 15)
                pin.bg:SetColorTexture(0.2, 0.95, 0.35, 0.95)
            else
                pin:SetSize(12, 12)
                pin.bg:SetColorTexture(0, 0, 0, 0.78)
            end
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", minimap, "CENTER", rx * scale, ry * scale)
            pin:Show()
        end
    end
end

function Pins.RefreshAll()
    Pins.RefreshWorldMap()
    Pins.UpdateMinimap()
end

function Pins.Init()
    local wmf = getWorldMapFrame()
    if wmf and not worldMapHooked then
        worldMapHooked = true
        if wmf.AddDataProvider then
            -- Register as a lightweight WorldMapFrame DataProvider so pins refresh in lockstep
            -- with Blizzard's own map markers on zone switches, zoom animations, and map resizes.
            local noop = function() end
            local refresh = function()
                Pins.RefreshWorldMap()
            end
            local provider = (_G["CreateFromMixins"] and _G["MapCanvasDataProviderMixin"])
                and _G["CreateFromMixins"](_G["MapCanvasDataProviderMixin"])
                or {}
            provider.OnAdded = function(self, mapCanvas)
                self.owningMap = mapCanvas
            end
            provider.OnRemoved = function(self)
                self.owningMap = nil
            end
            provider.GetMap = function(self)
                return self.owningMap
            end
            provider.OnShow = refresh
            provider.OnHide = noop
            provider.OnEvent = noop
            provider.OnMapChanged = refresh
            provider.OnMapInsetSizeChanged = refresh
            provider.OnMapInsetMouseEnter = noop
            provider.OnMapInsetMouseLeave = noop
            provider.OnCanvasScaleChanged = refresh
            provider.OnCanvasPanChanged = noop
            provider.OnCanvasSizeChanged = refresh
            provider.OnGlobalAlphaChanged = noop
            provider.RefreshAllData = refresh
            provider.RemoveAllData = noop
            provider.SignalEvent = noop
            wmf:AddDataProvider(provider)
        else
            if wmf.HookScript then
                wmf:HookScript("OnShow", function()
                    Pins.RefreshWorldMap()
                end)
            end
            if hooksecurefunc and wmf.OnMapChanged then
                hooksecurefunc(wmf, "OnMapChanged", function()
                    Pins.RefreshWorldMap()
                end)
            end
            if hooksecurefunc and wmf.OnCanvasScaleChanged then
                hooksecurefunc(wmf, "OnCanvasScaleChanged", function()
                    Pins.RefreshWorldMap()
                end)
            end
        end
    end

    local minimap = getMinimapFrame()
    if minimap and not minimapHooked then
        minimapHooked = true
        local ticker = CreateFrame("Frame", "HarvesterMinimapTicker", UIParent)
        ticker:SetScript("OnUpdate", function(_, elapsed)
            minimapElapsed = minimapElapsed + elapsed
            if minimapElapsed >= MINIMAP_UPDATE_INTERVAL then
                minimapElapsed = 0
                Pins.UpdateMinimap()
            end
        end)
    end
end
