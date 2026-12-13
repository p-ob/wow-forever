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
    f:SetFrameLevel((canvas:GetFrameLevel() or 1) + 15)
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
        tip:AddLine(node.name, c.r, c.g, c.b)
        tip:AddLine(
            string.format("%s (%s)", ns.Catalog.CATEGORY_LABELS[node.category] or node.category, ns.Util.FormatCoords(node.x, node.y)),
            0.85,
            0.85,
            0.85
        )
        if node.count and node.count > 1 then
            tip:AddLine(string.format("Gathered %d times", node.count), 0.7, 0.7, 0.7)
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

    local playerMapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or nil
    local px, py = nil, nil
    if playerMapID and C_Map and C_Map.GetPlayerMapPosition then
        local pos = C_Map.GetPlayerMapPosition(playerMapID, "player")
        if pos then
            px, py = pos:GetXY()
        end
    end

    local profState = ns.Professions.GetState()
    local nodes = ns.Store.GetNodesForMap(mapID, function(node)
        if not ns.Professions.ShouldShowCategory(node.category, db, profState) then
            return false
        end
        return ns.Store.IsNodeVisibleAt(node, playerMapID, px, py)
    end)

    local activeTarget = ns.Route.GetCurrentTarget()
    for i = 1, #nodes do
        local node = nodes[i]
        local pin = acquireWorldMapPin(i, overlay)
        pin.node = node
        pin.icon:SetTexture(node.icon or ns.Catalog.CATEGORY_ICONS[node.category] or 136248)
        local isTarget = activeTarget and activeTarget.id == node.id
        if isTarget then
            pin:SetSize(22, 22)
            pin.bg:SetColorTexture(0.2, 0.95, 0.35, 0.95)
        else
            pin:SetSize(16, 16)
            pin.bg:SetColorTexture(0, 0, 0, 0.78)
        end
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", overlay, "TOPLEFT", node.x * width, -node.y * height)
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
            pin.icon:SetTexture(node.icon or ns.Catalog.CATEGORY_ICONS[node.category] or 136248)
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
