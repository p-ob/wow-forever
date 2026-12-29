---@type string, ScrivenerNS
local _, ns = ...

---@type ScrivenerMapOverlayModule
---@diagnostic disable-next-line: missing-fields
local MapOverlay = {}
ns.MapOverlay = MapOverlay

local MAX_RENDER_DESIRE_LINES = 1200
local MAX_RENDER_SESSION_LINES = 800

local MODE_COLORS = {
    foot    = { 0.96, 0.86, 0.44, 0.90 },
    mounted = { 0.36, 0.86, 1.00, 0.92 },
    swim    = { 0.22, 0.66, 0.96, 0.90 },
    ghost   = { 0.92, 0.42, 0.52, 0.90 },
    taxi    = { 0.82, 0.82, 0.88, 0.65 },
}

local SCOPE_ORDER = { "session", "character", "account" }
local LAYER_ORDER = { "both", "desire", "session" }

local SCOPE_LABELS = {
    session = "Session",
    character = "Character",
    account = "Account",
}

local LAYER_LABELS = {
    both = "Both",
    desire = "Paths",
    session = "Trail",
}

---@class ScrivenerMapPillButton : Button
---@field border Texture
---@field bg Texture
---@field label FontString

local worldMapHooked = false
---@type Frame?
local overlayFrame = nil
---@type Frame?
local controlBar = nil
---@type ScrivenerMapPillButton?
local toggleBtn = nil
---@type ScrivenerMapPillButton?
local scopeBtn = nil
---@type table[]
local desireLinePool = {}
---@type table[]
local sessionLinePool = {}

---@return any
local function getWorldMapFrame()
    return _G["WorldMapFrame"]
end

---@return any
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

---@param wmf any
---@return number
local function getWorldMapCanvasScale(wmf)
    if wmf and wmf.ScrollContainer and wmf.ScrollContainer.GetCanvasScale then
        local s = wmf.ScrollContainer:GetCanvasScale()
        if type(s) == "number" and s > 0 then
            return s
        end
    end
    return 1
end

---@param mapID integer?
---@return integer
local function getMapType(mapID)
    if mapID and C_Map and type(C_Map.GetMapInfo) == "function" then
        local ok, info
        if POBCore and POBCore.Safe and POBCore.Safe.TryCall then
            ok, info = POBCore.Safe.TryCall(C_Map.GetMapInfo, mapID)
        else
            ok, info = pcall(C_Map.GetMapInfo, mapID)
        end
        if ok and type(info) == "table" and type(info.mapType) == "number" then
            return info.mapType
        end
    end
    return 3
end

---@param mapID integer?
---@return string
local function getMapDisplayName(mapID)
    if mapID and C_Map and type(C_Map.GetMapInfo) == "function" then
        local ok, info
        if POBCore and POBCore.Safe and POBCore.Safe.TryCall then
            ok, info = POBCore.Safe.TryCall(C_Map.GetMapInfo, mapID)
        else
            ok, info = pcall(C_Map.GetMapInfo, mapID)
        end
        if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then
            return info.name
        end
    end
    return mapID and ("Map #" .. tostring(mapID)) or "Current Map"
end

---@return Frame?
local function ensureOverlayFrame()
    if overlayFrame then
        return overlayFrame
    end
    if type(CreateFrame) ~= "function" then
        return nil
    end
    local canvas = getWorldMapCanvas()
    if not canvas then
        return nil
    end
    local f = CreateFrame("Frame", "ScrivenerWorldMapTrailOverlay", canvas)
    f:SetAllPoints(canvas)
    -- Render above map art tiles (~1000-2000) and just beneath map pins (~2200).
    local baseLevel = (canvas.GetFrameLevel and canvas:GetFrameLevel()) or 1
    f:SetFrameLevel(math.max(baseLevel + 2150, 2150))
    overlayFrame = f
    return f
end

---@param pool table[]
---@param index integer
---@param parent Frame
---@param layer "BACKGROUND"|"ARTWORK"
---@return any
local function acquireLine(pool, index, parent, layer)
    local line = pool[index]
    if line then
        return line
    end
    if not parent.CreateLine then
        return nil
    end
    line = parent:CreateLine(nil, layer)
    pool[index] = line
    return line
end

---@param count integer
---@param maxCount integer
---@return number r, number g, number b, number a, number thickness
local function getDesireStyle(count, maxCount)
    local denom = math.log((maxCount > 1 and maxCount or 2) + 1)
    local t = denom > 0 and (math.log(count + 1) / denom) or 0
    if t < 0 then t = 0 end
    if t > 1 then t = 1 end

    -- Ramp: soft amber -> rich gold -> radiant pale-gold highway
    local r = 0.88 + 0.12 * t
    local g = 0.54 + 0.40 * t
    local b = 0.20 + 0.38 * (t * t)
    local a = 0.34 + 0.54 * t
    local thickness = 1.6 + 1.8 * t
    return r, g, b, a, thickness
end

---@param childMapID integer
---@param parentMapID integer
---@param cache table<integer, number[]|false>
---@return number[]|false
local function getProjectedRect(childMapID, parentMapID, cache)
    local rect = cache[childMapID]
    if rect ~= nil then
        return rect
    end
    if C_Map and type(C_Map.GetMapRectOnMap) == "function" then
        local ok, minX, maxX, minY, maxY = pcall(C_Map.GetMapRectOnMap, childMapID, parentMapID)
        if ok and type(minX) == "number" and type(maxX) == "number"
            and type(minY) == "number" and type(maxY) == "number"
            and maxX > minX and maxY > minY then
            rect = { minX, maxX, minY, maxY }
            cache[childMapID] = rect
            return rect
        end
    end
    cache[childMapID] = false
    return false
end

local function updateControlBar()
    if not controlBar or not toggleBtn or not scopeBtn then
        return
    end
    local settings = ns.Store.GetSettings()
    local enabled = settings.showMapTrails ~= false
    local scope = settings.mapTrailScope or "character"
    local layer = settings.mapTrailLayer or "both"

    if toggleBtn.label then
        toggleBtn.label:SetText(enabled and "Trails" or "Trails: Off")
        if enabled then
            toggleBtn.label:SetTextColor(0.95, 0.82, 0.42, 1)
        else
            toggleBtn.label:SetTextColor(0.60, 0.64, 0.70, 1)
        end
    end
    if toggleBtn.border then
        if enabled then
            toggleBtn.border:SetColorTexture(0.84, 0.68, 0.28, 0.85)
        else
            toggleBtn.border:SetColorTexture(0.32, 0.35, 0.40, 0.65)
        end
    end

    if enabled then
        scopeBtn:Show()
        local scopeLabel = SCOPE_LABELS[scope] or "Character"
        local text = scopeLabel
        if scope ~= "session" and layer ~= "both" then
            text = scopeLabel .. " · " .. (LAYER_LABELS[layer] or "")
        end
        if scopeBtn.label then
            scopeBtn.label:SetText(text)
            scopeBtn.label:SetTextColor(0.92, 0.94, 0.98, 1)
        end
        controlBar:SetSize(184, 22)
    else
        scopeBtn:Hide()
        controlBar:SetSize(74, 22)
    end
end

---@param anchor Button
local function showControlTooltip(anchor)
    local tip = _G["GameTooltip"]
    if not tip then
        return
    end
    local settings = ns.Store.GetSettings()
    local enabled = settings.showMapTrails ~= false
    local scope = settings.mapTrailScope or "character"
    local layer = settings.mapTrailLayer or "both"
    local wmf = getWorldMapFrame()
    local mapID = wmf and wmf.GetMapID and wmf:GetMapID() or nil

    tip:SetOwner(anchor, "ANCHOR_TOP")
    tip:AddLine("|cffe6c27aScrivener Trails|r", 1, 1, 1)
    tip:AddDoubleLine(
        "Overlay:",
        enabled and "Shown" or "Hidden",
        0.72, 0.76, 0.82,
        enabled and 0.45 or 0.75, enabled and 0.90 or 0.45, enabled and 0.55 or 0.45
    )
    tip:AddDoubleLine(
        "Scope:",
        SCOPE_LABELS[scope] or "Character",
        0.72, 0.76, 0.82,
        0.95, 0.86, 0.55
    )
    if scope ~= "session" then
        tip:AddDoubleLine(
            "Layers:",
            LAYER_LABELS[layer] or "Both",
            0.72, 0.76, 0.82,
            0.85, 0.90, 0.96
        )
    end

    if mapID and ns.Trails and ns.Trails.GetMapStats then
        local sessionPts, desireEdges, totalVisits = ns.Trails.GetMapStats(mapID, scope)
        tip:AddLine(" ")
        tip:AddLine(getMapDisplayName(mapID), 0.92, 0.86, 0.68)
        tip:AddDoubleLine("Session Trail Points:", ns.Catalog.FormatCount(sessionPts), 0.72, 0.76, 0.82, 0.96, 0.86, 0.44)
        tip:AddDoubleLine("Worn Path Segments:", ns.Catalog.FormatCount(desireEdges), 0.72, 0.76, 0.82, 0.98, 0.74, 0.24)
        if totalVisits > 0 then
            tip:AddDoubleLine("Total Path Crossings:", ns.Catalog.FormatCount(totalVisits), 0.72, 0.76, 0.82, 0.92, 0.94, 0.98)
        end
    end

    tip:AddLine(" ")
    tip:AddLine("Trail Colors: |cfff5db70Foot|r · |cff5cdbffMounted|r · |cff38a8f5Swim|r · |cffeb6b85Ghost|r", 0.72, 0.76, 0.82)
    tip:AddLine("Desire Paths glow brighter the more you travel them.", 0.66, 0.70, 0.76)
    tip:AddLine(" ")
    tip:AddLine("Trails button: Toggle overlay on/off", 0.45, 0.85, 0.65)
    tip:AddLine("Scope button: Left-click Scope · Right-click Layers", 1.00, 0.85, 0.40)
    tip:Show()
end

---@param parent Frame
---@param width number
---@param height number
---@return ScrivenerMapPillButton
local function createPillButton(parent, width, height)
    ---@type ScrivenerMapPillButton
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width, height)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local border = btn:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints(btn)
    border:SetColorTexture(0.32, 0.35, 0.40, 0.75)
    btn.border = border

    local bg = btn:CreateTexture(nil, "BORDER")
    bg:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    bg:SetColorTexture(0.08, 0.09, 0.12, 0.92)
    btn.bg = bg

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(0.95, 0.82, 0.42, 0.16)

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("CENTER", btn, "CENTER", 0, 0)
    btn.label = label

    return btn
end

local function ensureControlBar()
    if controlBar then
        return controlBar
    end
    if type(CreateFrame) ~= "function" then
        return nil
    end
    local wmf = getWorldMapFrame()
    if not wmf then
        return nil
    end
    local bar = CreateFrame("Frame", "ScrivenerMapTrailBar", wmf)
    bar:SetSize(184, 22)
    local anchorTarget = wmf.BorderFrame or wmf
    bar:SetPoint("BOTTOMLEFT", anchorTarget, "BOTTOMLEFT", 14, 10)
    bar:SetFrameStrata("HIGH")
    local baseLevel = (wmf.GetFrameLevel and wmf:GetFrameLevel()) or 10
    bar:SetFrameLevel(baseLevel + 50)

    local tBtn = createPillButton(bar, 72, 22)
    tBtn:SetPoint("LEFT", bar, "LEFT", 0, 0)
    tBtn:SetScript("OnClick", function()
        MapOverlay.SetEnabled(not MapOverlay.IsEnabled())
        if _G["GameTooltip"] and _G["GameTooltip"].IsOwned and _G["GameTooltip"]:IsOwned(tBtn) then
            showControlTooltip(tBtn)
        end
    end)
    tBtn:SetScript("OnEnter", function(self) showControlTooltip(self) end)
    tBtn:SetScript("OnLeave", function()
        if _G["GameTooltip"] then _G["GameTooltip"]:Hide() end
    end)

    local sBtn = createPillButton(bar, 108, 22)
    sBtn:SetPoint("LEFT", tBtn, "RIGHT", 4, 0)
    sBtn:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            MapOverlay.CycleLayer()
        else
            MapOverlay.CycleScope()
        end
        if _G["GameTooltip"] and _G["GameTooltip"].IsOwned and _G["GameTooltip"]:IsOwned(sBtn) then
            showControlTooltip(sBtn)
        end
    end)
    sBtn:SetScript("OnEnter", function(self) showControlTooltip(self) end)
    sBtn:SetScript("OnLeave", function()
        if _G["GameTooltip"] then _G["GameTooltip"]:Hide() end
    end)

    controlBar = bar
    toggleBtn = tBtn
    scopeBtn = sBtn
    updateControlBar()
    return bar
end

---@param enabled boolean
function MapOverlay.SetEnabled(enabled)
    ns.Store.GetSettings().showMapTrails = enabled == true
    updateControlBar()
    MapOverlay.Refresh()
end

---@return boolean
function MapOverlay.IsEnabled()
    return ns.Store.GetSettings().showMapTrails ~= false
end

---@return ScrivenerScope
function MapOverlay.CycleScope()
    local settings = ns.Store.GetSettings()
    local current = settings.mapTrailScope or "character"
    local nextScope = SCOPE_ORDER[1]
    for i = 1, #SCOPE_ORDER do
        if SCOPE_ORDER[i] == current then
            nextScope = SCOPE_ORDER[(i % #SCOPE_ORDER) + 1]
            break
        end
    end
    settings.mapTrailScope = nextScope
    updateControlBar()
    MapOverlay.Refresh()
    return nextScope
end

---@return ScrivenerTrailLayer
function MapOverlay.CycleLayer()
    local settings = ns.Store.GetSettings()
    local current = settings.mapTrailLayer or "both"
    local nextLayer = LAYER_ORDER[1]
    for i = 1, #LAYER_ORDER do
        if LAYER_ORDER[i] == current then
            nextLayer = LAYER_ORDER[(i % #LAYER_ORDER) + 1]
            break
        end
    end
    settings.mapTrailLayer = nextLayer
    updateControlBar()
    MapOverlay.Refresh()
    return nextLayer
end

local function hideAllLines()
    for i = 1, #desireLinePool do
        desireLinePool[i]:Hide()
    end
    for i = 1, #sessionLinePool do
        sessionLinePool[i]:Hide()
    end
end

function MapOverlay.Refresh()
    if not worldMapHooked and getWorldMapFrame() then
        MapOverlay.Init()
    end
    updateControlBar()
    local wmf = getWorldMapFrame()
    if not wmf or not wmf.IsShown or not wmf:IsShown() then
        return
    end
    local overlay = ensureOverlayFrame()
    if not overlay then
        return
    end

    hideAllLines()

    local settings = ns.Store.GetSettings()
    if settings.showMapTrails == false then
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
    local width = (canvas.GetWidth and canvas:GetWidth()) or 0
    local height = (canvas.GetHeight and canvas:GetHeight()) or 0
    if width <= 0 or height <= 0 then
        return
    end

    local mapType = getMapType(mapID)
    -- Keep World/Cosmic overview maps clean
    if mapType <= 1 then
        return
    end

    local scope = settings.mapTrailScope or "character"
    local layer = settings.mapTrailLayer or "both"
    local showDesire = (scope ~= "session") and (layer == "both" or layer == "desire")
    local showSession = (scope == "session") or (layer == "both" or layer == "session")

    local canvasScale = getWorldMapCanvasScale(wmf)
    local invScale = (canvasScale > 0) and (1 / canvasScale) or 1
    local rectCache = {}

    -- 1. Render Desire Paths (Character or Account)
    if showDesire and ns.Trails then
        ---@type ScrivenerDesireEdge[]
        local drawEdges = {}
        local maxCount = 0

        if mapType >= 3 then
            drawEdges, maxCount = ns.Trails.GetDesireEdges(mapID, scope)
        elseif mapType == 2 then
            local childMaps = ns.Trails.GetAllDesireMapIDs(scope)
            for m = 1, #childMaps do
                local childID = childMaps[m]
                local rect = getProjectedRect(childID, mapID, rectCache)
                if rect then
                    local rx = rect[2] - rect[1]
                    local ry = rect[4] - rect[3]
                    local childEdges, childMax = ns.Trails.GetDesireEdges(childID, scope)
                    if childMax > maxCount then
                        maxCount = childMax
                    end
                    for e = 1, #childEdges do
                        local edge = childEdges[e]
                        drawEdges[#drawEdges + 1] = {
                            x1 = rect[1] + edge.x1 * rx,
                            y1 = rect[3] + edge.y1 * ry,
                            x2 = rect[1] + edge.x2 * rx,
                            y2 = rect[3] + edge.y2 * ry,
                            count = edge.count,
                        }
                    end
                end
            end
        end

        -- Prioritize highest-traffic roads if over the render budget
        if #drawEdges > MAX_RENDER_DESIRE_LINES then
            table.sort(drawEdges, function(a, b)
                return a.count > b.count
            end)
        end

        local countToDraw = math.min(#drawEdges, MAX_RENDER_DESIRE_LINES)
        local lineIdx = 0
        for i = 1, countToDraw do
            local edge = drawEdges[i]
            lineIdx = lineIdx + 1
            local line = acquireLine(desireLinePool, lineIdx, overlay, "BACKGROUND")
            if line then
                local r, g, b, a, baseThick = getDesireStyle(edge.count, maxCount)
                local thick = math.max(0.9, math.min(5.5, baseThick * invScale))
                if mapType == 2 then
                    thick = math.max(0.8, thick * 0.75)
                end
                line:SetThickness(thick)
                line:SetColorTexture(r, g, b, a)
                line:SetStartPoint("TOPLEFT", overlay, edge.x1 * width, -edge.y1 * height)
                line:SetEndPoint("TOPLEFT", overlay, edge.x2 * width, -edge.y2 * height)
                line:Show()
            end
        end
    end

    -- 2. Render Session Polylines
    if showSession and ns.Trails then
        ---@type { x1: number, y1: number, x2: number, y2: number, mode: ScrivenerTravelMode }[]
        local drawSegments = {}

        if mapType >= 3 then
            local segs = ns.Trails.GetSessionSegments(mapID)
            for s = 1, #segs do
                local seg = segs[s]
                for p = 2, #seg do
                    local a = seg[p - 1]
                    local b = seg[p]
                    drawSegments[#drawSegments + 1] = {
                        x1 = a.x,
                        y1 = a.y,
                        x2 = b.x,
                        y2 = b.y,
                        mode = b.mode or "foot",
                    }
                end
            end
        elseif mapType == 2 then
            local allSess = ns.Trails.GetAllSessionSegments()
            for childID, segs in pairs(allSess) do
                local rect = getProjectedRect(childID, mapID, rectCache)
                if rect then
                    local rx = rect[2] - rect[1]
                    local ry = rect[4] - rect[3]
                    for s = 1, #segs do
                        local seg = segs[s]
                        for p = 2, #seg do
                            local a = seg[p - 1]
                            local b = seg[p]
                            drawSegments[#drawSegments + 1] = {
                                x1 = rect[1] + a.x * rx,
                                y1 = rect[3] + a.y * ry,
                                x2 = rect[1] + b.x * rx,
                                y2 = rect[3] + b.y * ry,
                                mode = b.mode or "foot",
                            }
                        end
                    end
                end
            end
        end

        local startIdx = 1
        if #drawSegments > MAX_RENDER_SESSION_LINES then
            startIdx = #drawSegments - MAX_RENDER_SESSION_LINES + 1
        end
        local baseThick = (mapType == 2) and 1.6 or 2.2
        local thick = math.max(1.0, math.min(5.0, baseThick * invScale))
        local lineIdx = 0
        for i = startIdx, #drawSegments do
            local seg = drawSegments[i]
            lineIdx = lineIdx + 1
            local line = acquireLine(sessionLinePool, lineIdx, overlay, "ARTWORK")
            if line then
                local col = MODE_COLORS[seg.mode] or MODE_COLORS.foot
                line:SetThickness(thick)
                line:SetColorTexture(col[1], col[2], col[3], col[4])
                line:SetStartPoint("TOPLEFT", overlay, seg.x1 * width, -seg.y1 * height)
                line:SetEndPoint("TOPLEFT", overlay, seg.x2 * width, -seg.y2 * height)
                line:Show()
            end
        end
    end
end

function MapOverlay.Init()
    local wmf = getWorldMapFrame()
    if not wmf or worldMapHooked then
        return
    end
    worldMapHooked = true
    ensureControlBar()

    if wmf.AddDataProvider then
        local noop = function() end
        local refresh = function()
            MapOverlay.Refresh()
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
                MapOverlay.Refresh()
            end)
        end
        if type(hooksecurefunc) == "function" then
            if wmf.OnMapChanged then
                hooksecurefunc(wmf, "OnMapChanged", function()
                    MapOverlay.Refresh()
                end)
            end
            if wmf.OnCanvasScaleChanged then
                hooksecurefunc(wmf, "OnCanvasScaleChanged", function()
                    MapOverlay.Refresh()
                end)
            end
        end
    end
end
