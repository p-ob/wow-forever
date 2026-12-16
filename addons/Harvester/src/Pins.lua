local _, ns = ...
---@type string, HarvesterNS

local Pins = {}
ns.Pins = Pins

local Safe = POBCore.Safe

local worldMapOverlay = nil
local worldMapPinPool = {}
local worldMapLinePool = {}
local minimapPinPool = {}
local minimapHooked = false
local worldMapHooked = false

local MINIMAP_UPDATE_INTERVAL = 0.05
local CONTINENT_ZOOM_THRESHOLD = 0.45
local NEARBY_PING_YARDS = 150
local PING_DURATION_SEC = 3.0
local PING_RING_TEXTURE = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_2"
local minimapElapsed = 0

---@type { mapID: integer, x: number, y: number, startedAt: number, expiresAt: number, target: "minimap"|"worldmap" }?
local activePing = nil
local worldMapPingFrame = nil
local minimapPingFrame = nil
local pingAnimTicker = nil
local positionWorldMapPing

local function nowSec()
    return Safe.TryNumber(GetTime) or 0
end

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
        local canvas = wmf:GetCanvas()
        if canvas then
            return canvas
        end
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
        local pct = wmf:GetCanvasZoomPercent()
        if type(pct) == "number" then
            return pct
        end
    end
    if wmf.ScrollContainer and wmf.ScrollContainer.GetZoomPercent then
        local pct2 = wmf.ScrollContainer:GetZoomPercent()
        if type(pct2) == "number" then
            return pct2
        end
    end
    return 0
end

local function getWorldMapCanvasScale(wmf)
    if wmf and wmf.ScrollContainer and wmf.ScrollContainer.GetCanvasScale then
        local s = wmf.ScrollContainer:GetCanvasScale()
        if type(s) == "number" and s > 0 then
            return s
        end
    end
    return 1
end

local function getMapType(mapID)
    if mapID then
        local ok, info = Safe.TryCall(C_Map and C_Map.GetMapInfo, mapID)
        if ok and info and type(info.mapType) == "number" then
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
                tip:AddLine(string.format("  %s (x%d)", item.name, item.count), 1, 1, 1)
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
        if positionWorldMapPing then
            positionWorldMapPing()
        end
        return
    end

    local mapID = wmf.GetMapID and wmf:GetMapID() or nil
    if not mapID then
        if positionWorldMapPing then
            positionWorldMapPing()
        end
        return
    end

    local canvas = getWorldMapCanvas()
    if not canvas then
        if positionWorldMapPing then
            positionWorldMapPing()
        end
        return
    end
    local width = canvas:GetWidth() or 0
    local height = canvas:GetHeight() or 0
    if width <= 0 or height <= 0 then
        if positionWorldMapPing then
            positionWorldMapPing()
        end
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

    if positionWorldMapPing then
        positionWorldMapPing()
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
    local hasMinimapPing = activePing ~= nil and activePing.target == "minimap" and minimapPingFrame ~= nil
    if not db.showMinimapPins and not hasMinimapPing then
        if minimapPingFrame then
            minimapPingFrame:Hide()
        end
        return
    end
    if not C_Map or not C_Map.GetBestMapForUnit or not C_Map.GetPlayerMapPosition then
        if minimapPingFrame then
            minimapPingFrame:Hide()
        end
        return
    end

    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID then
        if minimapPingFrame then
            minimapPingFrame:Hide()
        end
        return
    end
    local pos = C_Map.GetPlayerMapPosition(mapID, "player")
    if not pos then
        if minimapPingFrame then
            minimapPingFrame:Hide()
        end
        return
    end
    local px, py = pos:GetXY()
    if not px or not py then
        if minimapPingFrame then
            minimapPingFrame:Hide()
        end
        return
    end

    if db.showMinimapPins and ns.Store.CheckProximityVisits(mapID, px, py) then
        Pins.RefreshWorldMap()
    end

    local viewRadiusYards = Safe.TryNumber(C_Minimap and C_Minimap.GetViewRadius) or 140
    if viewRadiusYards <= 0 then
        viewRadiusYards = 140
    end

    local minimapRadiusPx = (minimap:GetWidth() or 140) * 0.46
    local mapW, mapH = ns.Util.GetMapSizeYards(mapID)

    local rotateMinimap = Safe.TryBool(C_CVar and C_CVar.GetCVarBool, "rotateMinimap") == true
    if rotateMinimap and Safe.TryBool(C_Minimap and C_Minimap.IsRotateMinimapIgnored) then
        rotateMinimap = false
    end
    local facing = rotateMinimap and (Safe.TryNumber(GetPlayerFacing) or 0) or 0
    local cosF = math.cos(-facing)
    local sinF = math.sin(-facing)

    if db.showMinimapPins then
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

    -- Keep active minimap ping ring tracking the pinged spot as the player moves/rotates.
    -- Clamp spots beyond viewRadiusYards (e.g. 140-150 yd nearby pings) onto the Minimap edge.
    if activePing and minimapPingFrame then
        local now = nowSec()
        if now >= activePing.expiresAt then
            activePing = nil
            minimapPingFrame:Hide()
            if worldMapPingFrame then
                worldMapPingFrame:Hide()
            end
        elseif activePing.target == "minimap" and activePing.mapID == mapID then
            local dxYards = (activePing.x - px) * mapW
            local dyYards = (py - activePing.y) * mapH
            local distYards = math.sqrt(dxYards * dxYards + dyYards * dyYards)
            local rx = dxYards
            local ry = dyYards
            if rotateMinimap then
                rx = dxYards * cosF - dyYards * sinF
                ry = dxYards * sinF + dyYards * cosF
            end
            local scale = (distYards > viewRadiusYards and distYards > 0)
                and (minimapRadiusPx / distYards)
                or (minimapRadiusPx / viewRadiusYards)
            minimapPingFrame:ClearAllPoints()
            minimapPingFrame:SetPoint("CENTER", minimap, "CENTER", rx * scale, ry * scale)
            minimapPingFrame:Show()
        else
            minimapPingFrame:Hide()
        end
    elseif minimapPingFrame then
        minimapPingFrame:Hide()
    end
end

local function ensureWorldMapPingFrame()
    if worldMapPingFrame then
        return worldMapPingFrame
    end
    local overlay = ensureWorldMapOverlay()
    if not overlay then
        return nil
    end
    local f = CreateFrame("Frame", "HarvesterWorldMapPing", overlay)
    f:SetSize(24, 24)
    f:SetFrameLevel((overlay:GetFrameLevel() or 2200) + 30)
    local ring = f:CreateTexture(nil, "OVERLAY")
    ring:SetAllPoints(f)
    ring:SetTexture(PING_RING_TEXTURE)
    if ring.SetBlendMode then
        ring:SetBlendMode("ADD")
    end
    if ring.SetVertexColor then
        ring:SetVertexColor(1.0, 0.85, 0.2, 1.0)
    end
    f._ring = ring
    f:Hide()
    worldMapPingFrame = f
    return f
end

local function ensureMinimapPingFrame()
    if minimapPingFrame then
        return minimapPingFrame
    end
    local minimap = getMinimapFrame()
    if not minimap then
        return nil
    end
    local f = CreateFrame("Frame", "HarvesterMinimapPing", minimap)
    f:SetSize(20, 20)
    f:SetFrameLevel((minimap:GetFrameLevel() or 5) + 25)
    local ring = f:CreateTexture(nil, "OVERLAY")
    ring:SetAllPoints(f)
    ring:SetTexture(PING_RING_TEXTURE)
    if ring.SetBlendMode then
        ring:SetBlendMode("ADD")
    end
    if ring.SetVertexColor then
        ring:SetVertexColor(1.0, 0.85, 0.2, 1.0)
    end
    f._ring = ring
    f:Hide()
    minimapPingFrame = f
    return f
end

positionWorldMapPing = function()
    if not activePing or activePing.target ~= "worldmap" then
        if worldMapPingFrame then
            worldMapPingFrame:Hide()
        end
        return
    end
    local wmf = getWorldMapFrame()
    if not wmf or not wmf:IsShown() then
        if worldMapPingFrame then
            worldMapPingFrame:Hide()
        end
        return
    end
    local shownMapID = wmf.GetMapID and wmf:GetMapID() or nil
    if shownMapID ~= activePing.mapID then
        if worldMapPingFrame then
            worldMapPingFrame:Hide()
        end
        return
    end
    local overlay = ensureWorldMapOverlay()
    local pf = ensureWorldMapPingFrame()
    local canvas = getWorldMapCanvas()
    if not overlay or not pf or not canvas then
        return
    end
    local w = canvas:GetWidth() or overlay:GetWidth() or 0
    local h = canvas:GetHeight() or overlay:GetHeight() or 0
    if w <= 0 or h <= 0 then
        return
    end
    pf:ClearAllPoints()
    pf:SetPoint("CENTER", overlay, "TOPLEFT", activePing.x * w, -activePing.y * h)
    pf:Show()
end

local function ensurePingAnimTicker()
    if pingAnimTicker then
        return pingAnimTicker
    end
    local f = CreateFrame("Frame", "HarvesterPingAnimTicker", UIParent)
    f:SetScript("OnUpdate", function()
        if not activePing then
            if worldMapPingFrame then worldMapPingFrame:Hide() end
            if minimapPingFrame then minimapPingFrame:Hide() end
            f:Hide()
            return
        end
        local now = nowSec()
        if now >= activePing.expiresAt then
            activePing = nil
            if worldMapPingFrame then worldMapPingFrame:Hide() end
            if minimapPingFrame then minimapPingFrame:Hide() end
            f:Hide()
            return
        end
        local cycle = (now - activePing.startedAt) % 1.0
        local alpha = math.max(0, 1.0 - cycle)

        if worldMapPingFrame and worldMapPingFrame:IsShown() then
            local wmf = getWorldMapFrame()
            local canvasScale = getWorldMapCanvasScale(wmf)
            local size = (16 + cycle * 42) / math.max(0.5, canvasScale)
            worldMapPingFrame:SetSize(size, size)
            if worldMapPingFrame.SetAlpha then
                worldMapPingFrame:SetAlpha(alpha)
            end
        end
        if minimapPingFrame and minimapPingFrame:IsShown() then
            local size = 14 + cycle * 34
            minimapPingFrame:SetSize(size, size)
            if minimapPingFrame.SetAlpha then
                minimapPingFrame:SetAlpha(alpha)
            end
        end
    end)
    f:Hide()
    pingAnimTicker = f
    return f
end

local function setNativeSuperTrackPin(node)
    local uiMapPoint = _G["UiMapPoint"]
    if C_Map and C_Map.CanSetUserWaypointOnMap and C_Map.SetUserWaypoint and uiMapPoint and uiMapPoint.CreateFromCoordinates then
        if C_Map.CanSetUserWaypointOnMap(node.mapID) then
            local point = uiMapPoint.CreateFromCoordinates(node.mapID, node.x, node.y)
            if point then
                local okSet, wasSet = Safe.TryCall(C_Map.SetUserWaypoint, point)
                if okSet and wasSet == true and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                    C_SuperTrack.SetSuperTrackedUserWaypoint(true)
                end
            end
        end
    end
end

---Ping a recorded node: drops Blizzard's native 3D SuperTracked pin and pulses on the Minimap
---when nearby (<= 150 yd in current zone), or opens and pulses on the World Map when far away.
---@param node HarvesterNode?
---@return string? mode "nearby" | "worldmap" | nil
function Pins.PingNode(node)
    if not node or not node.mapID or not node.x or not node.y then
        return nil
    end

    setNativeSuperTrackPin(node)

    local playSound = _G["PlaySound"]
    if type(playSound) == "function" then
        local kit = _G["SOUNDKIT"]
        local soundId = (type(kit) == "table" and kit.MAP_PING) or 1174
        Safe.TryCall(playSound, soundId, "Master")
    end

    local isNearby = false
    local rawPlayerMapID = Safe.TryNumber(C_Map and C_Map.GetBestMapForUnit, "player")
    local playerMapID = rawPlayerMapID and math.floor(rawPlayerMapID) or nil
    if playerMapID and playerMapID == node.mapID then
        local okPos, pos = Safe.TryCall(C_Map and C_Map.GetPlayerMapPosition, playerMapID, "player")
        if okPos and type(pos) == "table" then
            local okXY, px, py = Safe.TryCall(pos.GetXY, pos)
            if okXY and px and py then
                local dist = ns.Util.YardsBetween(playerMapID, px, py, node.x, node.y)
                if dist <= NEARBY_PING_YARDS then
                    isNearby = true
                end
            end
        end
    end

    local now = nowSec()
    activePing = {
        mapID = node.mapID,
        x = node.x,
        y = node.y,
        startedAt = now,
        expiresAt = now + PING_DURATION_SEC,
        target = isNearby and "minimap" or "worldmap",
    }

    if isNearby then
        ensureMinimapPingFrame()
        Pins.UpdateMinimap()
        positionWorldMapPing()
    else
        if minimapPingFrame then
            minimapPingFrame:Hide()
        end
        local openWorldMap = _G["OpenWorldMap"]
        if type(openWorldMap) == "function" then
            Safe.TryCall(openWorldMap, node.mapID)
        else
            local wmf = getWorldMapFrame()
            if wmf then
                if wmf.Show then
                    wmf:Show()
                end
                if wmf.SetMapID then
                    Safe.TryCall(wmf.SetMapID, wmf, node.mapID)
                end
            end
        end
        Pins.RefreshWorldMap()
        positionWorldMapPing()
    end

    local ticker = ensurePingAnimTicker()
    if ticker then
        ticker:Show()
    end

    return isNearby and "nearby" or "worldmap"
end

function Pins.RefreshAll()
    Pins.RefreshWorldMap()
    Pins.UpdateMinimap()
    positionWorldMapPing()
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
