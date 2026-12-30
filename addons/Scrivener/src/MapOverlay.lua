---@type string, ScrivenerNS
local _, ns = ...

---@type ScrivenerMapOverlayModule
---@diagnostic disable-next-line: missing-fields
local MapOverlay = {}
ns.MapOverlay = MapOverlay

local MAX_RENDER_DESIRE_LINES = 1200
local MAX_RENDER_TRANSIT_LINES = 600
local MAX_RENDER_SESSION_LINES = 800
local MAX_RENDER_CHEVRONS = 80
local CHEVRON_SPACING_PX = 42
local CHEVRON_ARM_LEN_PX = 5.5
local CHEVRON_ANGLE_RAD = 2.55 -- ~146 deg back from forward vector (crisp '>' head)
local MAX_CONTINENT_BRIDGE_DIST_SQ = 0.04 * 0.04
local MAX_CONTINENT_BRIDGE_GAP_SEC = 15

local DEFAULT_COLORS = {
    foot       = { 0.96, 0.86, 0.44, 0.90 },
    mounted    = { 0.36, 0.86, 1.00, 0.92 },
    swim       = { 0.22, 0.66, 0.96, 0.90 },
    ghost      = { 0.92, 0.42, 0.52, 0.90 },
    taxi       = { 0.80, 0.82, 0.96, 0.78 },
    transport  = { 0.30, 0.92, 0.76, 0.90 },
    boatVoyage = { 0.28, 0.86, 0.88, 0.85 },
    zepVoyage  = { 0.94, 0.84, 0.60, 0.85 },
}

MapOverlay.DEFAULT_COLORS = DEFAULT_COLORS

---@param key ScrivenerTrailColorKey
---@return number r, number g, number b, number a
function MapOverlay.GetRouteColor(key)
    local def = DEFAULT_COLORS[key] or DEFAULT_COLORS.foot
    local settings = ns.Store and ns.Store.GetSettings and ns.Store.GetSettings() or nil
    local custom = settings and type(settings.mapTrailColors) == "table" and settings.mapTrailColors[key] or nil
    if type(custom) == "table" and type(custom[1]) == "number" and type(custom[2]) == "number" and type(custom[3]) == "number" then
        local a = type(custom[4]) == "number" and custom[4] or def[4]
        return custom[1], custom[2], custom[3], a
    end
    return def[1], def[2], def[3], def[4]
end

---@param key ScrivenerTrailColorKey
---@param r number
---@param g number
---@param b number
---@param a? number
function MapOverlay.SetRouteColor(key, r, g, b, a)
    local def = DEFAULT_COLORS[key]
    if not def then
        return
    end
    local settings = ns.Store.GetSettings()
    if type(settings.mapTrailColors) ~= "table" then
        settings.mapTrailColors = {}
    end
    settings.mapTrailColors[key] = {
        math.max(0, math.min(1, r)),
        math.max(0, math.min(1, g)),
        math.max(0, math.min(1, b)),
        type(a) == "number" and math.max(0.1, math.min(1, a)) or def[4],
    }
    MapOverlay.Refresh()
end

function MapOverlay.ResetRouteColors()
    local settings = ns.Store.GetSettings()
    settings.mapTrailColors = nil
    MapOverlay.Refresh()
end

---@param r number
---@param g number
---@param b number
---@return string
local function rgbToHex(r, g, b)
    return string.format("%02x%02x%02x",
        math.floor(math.max(0, math.min(1, r)) * 255 + 0.5),
        math.floor(math.max(0, math.min(1, g)) * 255 + 0.5),
        math.floor(math.max(0, math.min(1, b)) * 255 + 0.5)
    )
end

local SCOPE_ORDER = { "session", "character", "account" }
local LAYER_ORDER = { "both", "desire", "session" }
local WINDOW_ORDER = { "all", "30d", "7d", "today" }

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

local COLOR_MODE_LABELS = {
    heat = "Heat",
    class = "Class",
}

local WINDOW_LABELS = {
    all = "All",
    ["30d"] = "30d",
    ["7d"] = "7d",
    today = "Today",
}

local WINDOW_LONG_LABELS = {
    all = "All Time",
    ["30d"] = "Last 30 Days",
    ["7d"] = "Last 7 Days",
    today = "Today",
}

local CLASS_COLOR_FALLBACKS = {
    WARRIOR     = { 0.78, 0.61, 0.43 },
    PALADIN     = { 0.96, 0.55, 0.73 },
    HUNTER      = { 0.67, 0.83, 0.45 },
    ROGUE       = { 1.00, 0.96, 0.41 },
    PRIEST      = { 1.00, 1.00, 1.00 },
    SHAMAN      = { 0.00, 0.44, 0.87 },
    MAGE        = { 0.25, 0.78, 0.92 },
    WARLOCK     = { 0.53, 0.53, 0.93 },
    DRUID       = { 1.00, 0.49, 0.04 },
    DEATHKNIGHT = { 0.77, 0.12, 0.23 },
    MONK        = { 0.00, 1.00, 0.59 },
    DEMONHUNTER = { 0.64, 0.19, 0.79 },
    EVOKER      = { 0.20, 0.58, 0.50 },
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
---@type ScrivenerMapPillButton?
local colorBtn = nil
---@type ScrivenerMapPillButton?
local windowBtn = nil
---@type table[]
local desireLinePool = {}
---@type table[]
local transitLinePool = {}
---@type table[]
local sessionLinePool = {}
---@type table[]
local chevronLinePool = {}

local shownDesireCount = 0
local shownTransitCount = 0
local shownSessionCount = 0
local shownChevronCount = 0
---@type integer?
local renderedMapID = nil
local renderedWidth = 0
local renderedHeight = 0
local pendingRefresh = false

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
    if f.SetClipsChildren then
        f:SetClipsChildren(true)
    end
    -- Render above map art tiles (~1000-2000) and just beneath map pins (~2200).
    local baseLevel = (canvas.GetFrameLevel and canvas:GetFrameLevel()) or 1
    f:SetFrameLevel(math.max(baseLevel + 2150, 2150))
    overlayFrame = f
    return f
end

---@param pool table[]
---@param index integer
---@param parent Frame
---@param layer "BACKGROUND"|"BORDER"|"ARTWORK"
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

---@param classFile? string
---@return number?, number?, number?
local function getClassRGB(classFile)
    if type(classFile) ~= "string" or classFile == "" then
        return nil, nil, nil
    end
    local rcc = _G["RAID_CLASS_COLORS"]
    if type(rcc) == "table" then
        local c = rcc[classFile]
        if type(c) == "table" and type(c.r) == "number" and type(c.g) == "number" and type(c.b) == "number" then
            return c.r, c.g, c.b
        end
    end
    local fb = CLASS_COLOR_FALLBACKS[classFile]
    if fb then
        return fb[1], fb[2], fb[3]
    end
    return nil, nil, nil
end

---@param count integer
---@param maxCount integer
---@param colorMode? ScrivenerTrailColorMode
---@param classFile? string
---@return number r, number g, number b, number a, number thickness
local function getDesireStyle(count, maxCount, colorMode, classFile)
    local denom = math.log((maxCount > 1 and maxCount or 2) + 1)
    local t = denom > 0 and (math.log(count + 1) / denom) or 0
    if t < 0 then t = 0 end
    if t > 1 then t = 1 end

    local thickness = 1.6 + 1.8 * t
    if colorMode == "class" then
        local cr, cg, cb = getClassRGB(classFile)
        if cr and cg and cb then
            -- Lift brightness slightly on heavily traveled roads while preserving class hue
            local lift = 0.22 * t
            local r = cr + (1 - cr) * lift
            local g = cg + (1 - cg) * lift
            local b = cb + (1 - cb) * lift
            local a = 0.42 + 0.50 * t
            return r, g, b, a, thickness
        end
    end

    -- Ramp: soft amber -> rich gold -> radiant pale-gold highway
    local r = 0.88 + 0.12 * t
    local g = 0.54 + 0.40 * t
    local b = 0.20 + 0.38 * (t * t)
    local a = 0.34 + 0.54 * t
    return r, g, b, a, thickness
end

---@param count integer
---@param maxCount integer
---@return number r, number g, number b, number a, number thickness
local function getTransitStyle(count, maxCount)
    local denom = math.log((maxCount > 1 and maxCount or 2) + 1)
    local t = denom > 0 and (math.log(count + 1) / denom) or 0
    if t < 0 then t = 0 end
    if t > 1 then t = 1 end

    -- Base hue from the customizable Flight Path ("taxi") color, lifted gently with traffic
    local br, bg, bb = MapOverlay.GetRouteColor("taxi")
    local lift = 0.20 * t
    local r = br + (1 - br) * lift
    local g = bg + (1 - bg) * lift
    local b = bb + (1 - bb) * lift
    local a = 0.36 + 0.44 * t
    local thickness = 1.4 + 1.4 * t
    return r, g, b, a, thickness
end

---@param mapID integer?
---@return integer?
local function getContinentMapID(mapID)
    if not mapID or not C_Map or type(C_Map.GetMapInfo) ~= "function" then
        return nil
    end
    local cur = mapID
    for _ = 1, 5 do
        local ok, info
        if POBCore and POBCore.Safe and POBCore.Safe.TryCall then
            ok, info = POBCore.Safe.TryCall(C_Map.GetMapInfo, cur)
        else
            ok, info = pcall(C_Map.GetMapInfo, cur)
        end
        if not ok or type(info) ~= "table" then
            return nil
        end
        if info.mapType == 2 then
            return cur
        end
        if type(info.parentMapID) ~= "number" or info.parentMapID <= 0 or info.parentMapID == cur then
            return nil
        end
        cur = info.parentMapID
    end
    return nil
end

--- Liang-Barsky line clipping against the [0, 1] x [0, 1] normalized map canvas.
---@param x1 number
---@param y1 number
---@param x2 number
---@param y2 number
---@return number?, number?, number?, number?
local function clipSegmentToUnitBox(x1, y1, x2, y2)
    if x1 >= 0 and x1 <= 1 and y1 >= 0 and y1 <= 1
        and x2 >= 0 and x2 <= 1 and y2 >= 0 and y2 <= 1 then
        return x1, y1, x2, y2
    end
    local dx = x2 - x1
    local dy = y2 - y1
    local t0, t1 = 0, 1
    local pList = { -dx, dx, -dy, dy }
    local qList = { x1, 1 - x1, y1, 1 - y1 }
    for i = 1, 4 do
        local p = pList[i]
        local q = qList[i]
        if p == 0 then
            if q < 0 then
                return nil
            end
        else
            local r = q / p
            if p < 0 then
                if r > t1 then return nil end
                if r > t0 then t0 = r end
            else
                if r < t0 then return nil end
                if r < t1 then t1 = r end
            end
        end
    end
    if t0 > t1 then
        return nil
    end
    return x1 + t0 * dx, y1 + t0 * dy, x1 + t1 * dx, y1 + t1 * dy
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
    local colorMode = settings.mapTrailColorMode or "heat"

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
        if colorBtn then
            if scope ~= "session" and layer ~= "session" then
                colorBtn:Show()
                colorBtn.label:SetText(COLOR_MODE_LABELS[colorMode] or "Heat")
                if colorMode == "class" then
                    colorBtn.label:SetTextColor(0.64, 0.88, 1.00, 1)
                    colorBtn.border:SetColorTexture(0.42, 0.72, 0.92, 0.80)
                else
                    colorBtn.label:SetTextColor(0.95, 0.78, 0.42, 1)
                    colorBtn.border:SetColorTexture(0.32, 0.35, 0.40, 0.75)
                end
                if windowBtn then
                    local win = settings.mapTrailWindow or "all"
                    windowBtn:Show()
                    windowBtn.label:SetText(WINDOW_LABELS[win] or "All")
                    if win ~= "all" then
                        windowBtn.label:SetTextColor(0.60, 0.95, 0.72, 1)
                        windowBtn.border:SetColorTexture(0.36, 0.76, 0.52, 0.80)
                    else
                        windowBtn.label:SetTextColor(0.84, 0.86, 0.92, 1)
                        windowBtn.border:SetColorTexture(0.32, 0.35, 0.40, 0.75)
                    end
                    controlBar:SetSize(286, 22)
                else
                    controlBar:SetSize(236, 22)
                end
            else
                colorBtn:Hide()
                if windowBtn then
                    windowBtn:Hide()
                end
                controlBar:SetSize(184, 22)
            end
        else
            controlBar:SetSize(184, 22)
        end
    else
        scopeBtn:Hide()
        if colorBtn then
            colorBtn:Hide()
        end
        if windowBtn then
            windowBtn:Hide()
        end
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
    local colorMode = settings.mapTrailColorMode or "heat"
    local showTransit = settings.showTransitTrails ~= false
    local wmf = getWorldMapFrame()
    local mapID = wmf and wmf.GetMapID and wmf:GetMapID() or nil
    local mapType = getMapType(mapID)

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
        tip:AddDoubleLine(
            "Path Color:",
            colorMode == "class" and "By Character Class" or "Traffic Heat",
            0.72, 0.76, 0.82,
            colorMode == "class" and 0.64 or 0.98, colorMode == "class" and 0.88 or 0.76, colorMode == "class" and 1.00 or 0.34
        )
        local win = settings.mapTrailWindow or "all"
        tip:AddDoubleLine(
            "Time Window:",
            WINDOW_LONG_LABELS[win] or "All Time",
            0.72, 0.76, 0.82,
            win ~= "all" and 0.60 or 0.85, win ~= "all" and 0.95 or 0.90, win ~= "all" and 0.72 or 0.96
        )
        local falloff = settings.mapTrailFalloffDays or 0
        if falloff > 0 then
            tip:AddDoubleLine(
                "Auto-Falloff:",
                string.format("%d days", falloff),
                0.72, 0.76, 0.82,
                0.95, 0.72, 0.42
            )
        end
    end
    tip:AddDoubleLine(
        "Flights / Boats / Zeppelins:",
        showTransit and "Shown" or "Hidden",
        0.72, 0.76, 0.82,
        showTransit and 0.76 or 0.60, showTransit and 0.82 or 0.62, showTransit and 0.98 or 0.66
    )

    if mapType == 1 and ns.Trails and ns.Trails.GetVoyages then
        local voyages = ns.Trails.GetVoyages(scope)
        tip:AddLine(" ")
        tip:AddLine("Recorded Voyages (" .. (SCOPE_LABELS[scope] or "Character") .. ")", 0.92, 0.86, 0.68)
        if #voyages == 0 then
            tip:AddLine("  No boat or zeppelin crossings recorded yet.", 0.66, 0.70, 0.76)
        else
            for i = 1, #voyages do
                local v = voyages[i]
                local isBoat = v.route.kind == "boat"
                tip:AddDoubleLine(
                    "  " .. v.route.label,
                    ns.Catalog.FormatCount(v.count) .. "x",
                    isBoat and 0.30 or 0.94, isBoat and 0.88 or 0.84, isBoat and 0.90 or 0.62,
                    0.92, 0.94, 0.98
                )
            end
        end
    elseif mapID and ns.Trails and ns.Trails.GetMapStats then
        local sessionPts, desireEdges, totalVisits = 0, 0, 0
        ---@type ScrivenerZoneContributor[]
        local contributors = {}

        if mapType == 2 then
            -- Aggregate stats & contributors across all projectable child zones on this continent
            local rectCache = {}
            local seenMaps = {}
            local effectiveScope = scope == "session" and "character" or scope
            local desireMaps = ns.Trails.GetAllDesireMapIDs(effectiveScope)
            for i = 1, #desireMaps do
                seenMaps[desireMaps[i]] = true
            end
            for childID in pairs(ns.Trails.GetAllSessionSegments()) do
                seenMaps[childID] = true
            end

            ---@type table<string, ScrivenerZoneContributor>
            local contribByKey = {}
            for childID in pairs(seenMaps) do
                if getProjectedRect(childID, mapID, rectCache) then
                    local sp, de, tv = ns.Trails.GetMapStats(childID, scope)
                    sessionPts = sessionPts + sp
                    desireEdges = desireEdges + de
                    totalVisits = totalVisits + tv
                    if scope == "account" and ns.Trails.GetZoneContributors then
                        local childContribs = ns.Trails.GetZoneContributors(childID)
                        for j = 1, #childContribs do
                            local c = childContribs[j]
                            local ck = c.key or ((c.name or "") .. ":" .. (c.realm or ""))
                            local existing = contribByKey[ck]
                            if existing then
                                existing.edges = existing.edges + c.edges
                            else
                                local copy = {
                                    key = ck,
                                    name = c.name,
                                    realm = c.realm,
                                    classFile = c.classFile,
                                    edges = c.edges,
                                }
                                contribByKey[ck] = copy
                                contributors[#contributors + 1] = copy
                            end
                        end
                    end
                end
            end
            table.sort(contributors, function(a, b)
                if a.edges ~= b.edges then
                    return a.edges > b.edges
                end
                return (a.key or a.name) < (b.key or b.name)
            end)
        else
            sessionPts, desireEdges, totalVisits = ns.Trails.GetMapStats(mapID, scope)
            if scope == "account" and ns.Trails.GetZoneContributors then
                contributors = ns.Trails.GetZoneContributors(mapID)
            end
        end

        tip:AddLine(" ")
        tip:AddLine(getMapDisplayName(mapID), 0.92, 0.86, 0.68)
        tip:AddDoubleLine("Session Trail Points:", ns.Catalog.FormatCount(sessionPts), 0.72, 0.76, 0.82, 0.96, 0.86, 0.44)
        tip:AddDoubleLine("Worn Path Segments:", ns.Catalog.FormatCount(desireEdges), 0.72, 0.76, 0.82, 0.98, 0.74, 0.24)
        if totalVisits > 0 then
            tip:AddDoubleLine("Total Path Crossings:", ns.Catalog.FormatCount(totalVisits), 0.72, 0.76, 0.82, 0.92, 0.94, 0.98)
        end
        if scope == "account" and #contributors > 0 then
            local nameCounts = {}
            for i = 1, #contributors do
                local n = contributors[i].name
                nameCounts[n] = (nameCounts[n] or 0) + 1
            end
            tip:AddLine(" ")
            tip:AddLine(mapType == 2 and "Travelers on this continent:" or "Travelers in this zone:", 0.80, 0.84, 0.90)
            local limit = math.min(#contributors, 6)
            for i = 1, limit do
                local c = contributors[i]
                local cr, cg, cb = getClassRGB(c.classFile)
                local displayName = (nameCounts[c.name] or 0) > 1 and c.realm and c.realm ~= ""
                    and (c.name .. " (" .. c.realm .. ")")
                    or c.name
                tip:AddDoubleLine(
                    "  " .. displayName,
                    ns.Catalog.FormatCount(c.edges) .. " segs",
                    cr or 0.92, cg or 0.94, cb or 0.98,
                    0.72, 0.76, 0.82
                )
            end
        end
    end

    local fr, fg, fb = MapOverlay.GetRouteColor("foot")
    local mr, mg, mb = MapOverlay.GetRouteColor("mounted")
    local sr, sg, sb = MapOverlay.GetRouteColor("swim")
    local gr, gg, gb = MapOverlay.GetRouteColor("ghost")
    local tr, tg, tb = MapOverlay.GetRouteColor("taxi")
    local vr, vg, vb = MapOverlay.GetRouteColor("transport")

    tip:AddLine(" ")
    tip:AddLine(string.format(
        "Trail Colors: |cff%sFoot|r · |cff%sMounted|r · |cff%sSwim|r · |cff%sGhost|r",
        rgbToHex(fr, fg, fb), rgbToHex(mr, mg, mb), rgbToHex(sr, sg, sb), rgbToHex(gr, gg, gb)
    ), 0.72, 0.76, 0.82)
    tip:AddLine(string.format(
        "Transit: |cff%sFlight Paths|r · |cff%sBoats/Zeppelins|r",
        rgbToHex(tr, tg, tb), rgbToHex(vr, vg, vb)
    ), 0.72, 0.76, 0.82)
    tip:AddLine(" ")
    tip:AddLine("Trails button: Toggle overlay on/off", 0.45, 0.85, 0.65)
    tip:AddLine("Scope button: Left-click Scope · Right-click Layers", 1.00, 0.85, 0.40)
    tip:AddLine("Heat/Class button: Left-click Color · Right-click Transit", 0.64, 0.88, 1.00)
    tip:AddLine("Time button: Cycle All / 30d / 7d / Today", 0.60, 0.95, 0.72)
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

    local cBtn = createPillButton(bar, 48, 22)
    cBtn:SetPoint("LEFT", sBtn, "RIGHT", 4, 0)
    cBtn:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            local s = ns.Store.GetSettings()
            s.showTransitTrails = not (s.showTransitTrails ~= false)
            s.includeTaxiTrails = s.showTransitTrails
            MapOverlay.Refresh()
        else
            MapOverlay.CycleColorMode()
        end
        if _G["GameTooltip"] and _G["GameTooltip"].IsOwned and _G["GameTooltip"]:IsOwned(cBtn) then
            showControlTooltip(cBtn)
        end
    end)
    cBtn:SetScript("OnEnter", function(self) showControlTooltip(self) end)
    cBtn:SetScript("OnLeave", function()
        if _G["GameTooltip"] then _G["GameTooltip"]:Hide() end
    end)

    local wBtn = createPillButton(bar, 46, 22)
    wBtn:SetPoint("LEFT", cBtn, "RIGHT", 4, 0)
    wBtn:SetScript("OnClick", function()
        MapOverlay.CycleWindow()
        if _G["GameTooltip"] and _G["GameTooltip"].IsOwned and _G["GameTooltip"]:IsOwned(wBtn) then
            showControlTooltip(wBtn)
        end
    end)
    wBtn:SetScript("OnEnter", function(self) showControlTooltip(self) end)
    wBtn:SetScript("OnLeave", function()
        if _G["GameTooltip"] then _G["GameTooltip"]:Hide() end
    end)

    controlBar = bar
    toggleBtn = tBtn
    scopeBtn = sBtn
    colorBtn = cBtn
    windowBtn = wBtn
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

---@return ScrivenerTrailColorMode
function MapOverlay.CycleColorMode()
    local settings = ns.Store.GetSettings()
    local nextMode = (settings.mapTrailColorMode == "class") and "heat" or "class"
    settings.mapTrailColorMode = nextMode
    updateControlBar()
    MapOverlay.Refresh()
    return nextMode
end

---@return ScrivenerTrailWindow
function MapOverlay.CycleWindow()
    local settings = ns.Store.GetSettings()
    local current = settings.mapTrailWindow or "all"
    local nextWin = WINDOW_ORDER[1]
    for i = 1, #WINDOW_ORDER do
        if WINDOW_ORDER[i] == current then
            nextWin = WINDOW_ORDER[(i % #WINDOW_ORDER) + 1]
            break
        end
    end
    settings.mapTrailWindow = nextWin
    updateControlBar()
    MapOverlay.Refresh()
    return nextWin
end

local function hideAllLines()
    for i = 1, #desireLinePool do
        desireLinePool[i]:Hide()
    end
    for i = 1, #transitLinePool do
        transitLinePool[i]:Hide()
    end
    for i = 1, #sessionLinePool do
        sessionLinePool[i]:Hide()
    end
    for i = 1, #chevronLinePool do
        chevronLinePool[i]:Hide()
    end
    shownDesireCount = 0
    shownTransitCount = 0
    shownSessionCount = 0
    shownChevronCount = 0
end

---@param line any
---@param baseThick number
---@param minThick number
---@param maxThick number
---@param invScale number
local function applyScaledThickness(line, baseThick, minThick, maxThick, invScale)
    line._baseThick = baseThick
    line._minThick = minThick
    line._maxThick = maxThick
    line:SetThickness(math.max(minThick, math.min(maxThick, baseThick * invScale)))
end

---@param pool table[]
---@param count integer
---@param invScale number
local function rescalePool(pool, count, invScale)
    for i = 1, count do
        local line = pool[i]
        if line and line._baseThick then
            line:SetThickness(math.max(line._minThick or 0.8, math.min(line._maxThick or 5.5, line._baseThick * invScale)))
        end
    end
end

local function scheduleRefresh()
    if pendingRefresh then
        return
    end
    if C_Timer and type(C_Timer.After) == "function" then
        pendingRefresh = true
        C_Timer.After(0, function()
            pendingRefresh = false
            MapOverlay.Refresh()
        end)
    else
        MapOverlay.Refresh()
    end
end

local function rescaleChevrons(overlay, count, invScale)
    if not overlay then
        return
    end
    local armLen = math.max(3.0, math.min(9.0, CHEVRON_ARM_LEN_PX * invScale))
    for i = 1, count do
        local line = chevronLinePool[i]
        if line then
            if line._baseThick then
                line:SetThickness(math.max(line._minThick or 0.9, math.min(line._maxThick or 3.5, line._baseThick * invScale)))
            end
            if line._mx and line._my and line._wx and line._wy then
                local ex = line._mx + line._wx * armLen
                local ey = line._my + line._wy * armLen
                if renderedWidth > 0 and renderedHeight > 0 then
                    local cx1, cy1, cx2, cy2 = clipSegmentToUnitBox(
                        line._mx / renderedWidth, -line._my / renderedHeight,
                        ex / renderedWidth, -ey / renderedHeight
                    )
                    if cx1 and cy1 and cx2 and cy2 then
                        line:SetStartPoint("TOPLEFT", overlay, cx1 * renderedWidth, -cy1 * renderedHeight)
                        line:SetEndPoint("TOPLEFT", overlay, cx2 * renderedWidth, -cy2 * renderedHeight)
                    end
                else
                    line:SetEndPoint("TOPLEFT", overlay, ex, ey)
                end
            end
        end
    end
end

local function onCanvasScaleChanged()
    local wmf = getWorldMapFrame()
    if not wmf or not wmf.IsShown or not wmf:IsShown() then
        return
    end
    local mapID = wmf.GetMapID and wmf:GetMapID() or nil
    local canvas = getWorldMapCanvas()
    local width = (canvas and canvas.GetWidth and canvas:GetWidth()) or 0
    local height = (canvas and canvas.GetHeight and canvas:GetHeight()) or 0
    if not mapID or mapID ~= renderedMapID or width ~= renderedWidth or height ~= renderedHeight then
        scheduleRefresh()
        return
    end
    local canvasScale = getWorldMapCanvasScale(wmf)
    local invScale = (canvasScale > 0) and (1 / canvasScale) or 1
    rescalePool(desireLinePool, shownDesireCount, invScale)
    rescalePool(transitLinePool, shownTransitCount, invScale)
    rescalePool(sessionLinePool, shownSessionCount, invScale)
    rescaleChevrons(overlayFrame, shownChevronCount, invScale)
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
    renderedMapID = nil
    renderedWidth = 0
    renderedHeight = 0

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
    renderedMapID = mapID
    renderedWidth = width
    renderedHeight = height

    local mapType = getMapType(mapID)
    -- Keep Cosmic overview clean
    if mapType <= 0 then
        return
    end

    local scope = settings.mapTrailScope or "character"
    local layer = settings.mapTrailLayer or "both"
    local colorMode = settings.mapTrailColorMode or "heat"
    local showTransit = settings.showTransitTrails ~= false
    local showDesire = (scope ~= "session") and (layer == "both" or layer == "desire")
    local showSession = (scope == "session") or (layer == "both" or layer == "session")

    local canvasScale = getWorldMapCanvasScale(wmf)
    local invScale = (canvasScale > 0) and (1 / canvasScale) or 1
    local rectCache = {}

    -- For Zone maps (mapType == 3), resolve the parent continent & this zone's rect on it
    -- so overlapping neighbor zones (e.g. Undercity + Tirisfal on Silverpine's map) project seamlessly.
    local continentID = (mapType == 3) and getContinentMapID(mapID) or nil
    local viewedZoneRect = (continentID and getProjectedRect(mapID, continentID, rectCache)) or false

    ---@param otherMapID integer
    ---@return number? ox, number? oy, number? sx, number? sy, number[]? contRect
    local function getZoneProjection(otherMapID)
        if mapType == 2 then
            local rect = getProjectedRect(otherMapID, mapID, rectCache)
            if not rect then
                return nil
            end
            return rect[1], rect[3], rect[2] - rect[1], rect[4] - rect[3], rect
        end
        if otherMapID == mapID then
            return 0, 0, 1, 1, viewedZoneRect or nil
        end
        if not continentID or not viewedZoneRect then
            return nil
        end
        local otherRect = getProjectedRect(otherMapID, continentID, rectCache)
        if not otherRect then
            return nil
        end
        -- Quick bounding-box overlap check against the viewed zone's canvas
        if otherRect[2] < viewedZoneRect[1] or otherRect[1] > viewedZoneRect[2]
            or otherRect[4] < viewedZoneRect[3] or otherRect[3] > viewedZoneRect[4] then
            return nil
        end
        local vw = viewedZoneRect[2] - viewedZoneRect[1]
        local vh = viewedZoneRect[4] - viewedZoneRect[3]
        if vw <= 0 or vh <= 0 then
            return nil
        end
        local ox = (otherRect[1] - viewedZoneRect[1]) / vw
        local oy = (otherRect[3] - viewedZoneRect[3]) / vh
        local sx = (otherRect[2] - otherRect[1]) / vw
        local sy = (otherRect[4] - otherRect[3]) / vh
        return ox, oy, sx, sy, otherRect
    end

    -- 0. Azeroth World Map (mapType == 1): draw dashed sea & airship arcs for recorded boat/zeppelin voyages
    if mapType == 1 then
        if showTransit and ns.Trails and ns.Trails.GetVoyages then
            local voyages, maxVoyages = ns.Trails.GetVoyages(scope)
            local lineIdx = 0
            local dashSegments = 18
            for v = 1, #voyages do
                local item = voyages[v]
                local rDef = item.route
                local denom = math.log((maxVoyages > 1 and maxVoyages or 2) + 1)
                local t = denom > 0 and (math.log(item.count + 1) / denom) or 0
                local isBoat = rDef.kind == "boat"
                local cr, cg, cb = MapOverlay.GetRouteColor(isBoat and "boatVoyage" or "zepVoyage")
                local ca = 0.55 + 0.35 * t

                -- Quadratic Bezier control point offset perpendicular to the chord
                local mx = (rDef.wx1 + rDef.wx2) * 0.5
                local my = (rDef.wy1 + rDef.wy2) * 0.5
                local cx = mx
                local cy = my + (rDef.arc or 0)

                -- Draw every other sub-segment for a clean dashed sea/airship lane look
                for s = 0, dashSegments - 1, 2 do
                    local u1 = s / dashSegments
                    local u2 = math.min(1, (s + 1) / dashSegments)
                    local inv1 = 1 - u1
                    local inv2 = 1 - u2
                    local x1 = inv1 * inv1 * rDef.wx1 + 2 * inv1 * u1 * cx + u1 * u1 * rDef.wx2
                    local y1 = inv1 * inv1 * rDef.wy1 + 2 * inv1 * u1 * cy + u1 * u1 * rDef.wy2
                    local x2 = inv2 * inv2 * rDef.wx1 + 2 * inv2 * u2 * cx + u2 * u2 * rDef.wx2
                    local y2 = inv2 * inv2 * rDef.wy1 + 2 * inv2 * u2 * cy + u2 * u2 * rDef.wy2

                    lineIdx = lineIdx + 1
                    local line = acquireLine(transitLinePool, lineIdx, overlay, "BORDER")
                    if line then
                        applyScaledThickness(line, 1.8 + 1.4 * t, 1.2, 4.2, invScale)
                        line:SetColorTexture(cr, cg, cb, ca)
                        line:SetStartPoint("TOPLEFT", overlay, x1 * width, -y1 * height)
                        line:SetEndPoint("TOPLEFT", overlay, x2 * width, -y2 * height)
                        line:Show()
                        shownTransitCount = lineIdx
                    end
                end
            end
        end
        return
    end

    -- 1. Render Desire Paths (Character or Account)
    if showDesire and ns.Trails then
        ---@type ScrivenerDesireEdge[]
        local drawEdges = {}
        local maxCount = 0

        local useMultiMap = (mapType == 2) or (mapType == 3 and viewedZoneRect ~= false)
        if not useMultiMap then
            drawEdges, maxCount = ns.Trails.GetDesireEdges(mapID, scope)
        else
            local childMaps = ns.Trails.GetAllDesireMapIDs(scope)
            for m = 1, #childMaps do
                local childID = childMaps[m]
                local ox, oy, sx, sy = getZoneProjection(childID)
                if ox and oy and sx and sy then
                    local childEdges, childMax = ns.Trails.GetDesireEdges(childID, scope)
                    if childMax > maxCount then
                        maxCount = childMax
                    end
                    for e = 1, #childEdges do
                        local edge = childEdges[e]
                        local cx1, cy1, cx2, cy2 = clipSegmentToUnitBox(
                            ox + edge.x1 * sx,
                            oy + edge.y1 * sy,
                            ox + edge.x2 * sx,
                            oy + edge.y2 * sy
                        )
                        if cx1 and cy1 and cx2 and cy2 then
                            drawEdges[#drawEdges + 1] = {
                                x1 = cx1,
                                y1 = cy1,
                                x2 = cx2,
                                y2 = cy2,
                                count = edge.count,
                                classFile = edge.classFile,
                            }
                        end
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
                local r, g, b, a, baseThick = getDesireStyle(edge.count, maxCount, colorMode, edge.classFile)
                local effectiveBase = (mapType == 2) and (baseThick * 0.75) or baseThick
                local minThick = (mapType == 2) and 0.8 or 0.9
                applyScaledThickness(line, effectiveBase, minThick, 5.5, invScale)
                line:SetColorTexture(r, g, b, a)
                line:SetStartPoint("TOPLEFT", overlay, edge.x1 * width, -edge.y1 * height)
                line:SetEndPoint("TOPLEFT", overlay, edge.x2 * width, -edge.y2 * height)
                line:Show()
                shownDesireCount = lineIdx
            end
        end
    end

    -- 1b. Render Transit Paths (Flight Paths, Boats & Zeppelins) in a distinct silver-lavender layer
    if showDesire and showTransit and ns.Trails and ns.Trails.GetTransitEdges then
        ---@type ScrivenerDesireEdge[]
        local drawTransit = {}
        local maxTransit = 0

        local useMultiMap = (mapType == 2) or (mapType == 3 and viewedZoneRect ~= false)
        if not useMultiMap then
            drawTransit, maxTransit = ns.Trails.GetTransitEdges(mapID, scope)
        else
            local childMaps = ns.Trails.GetAllTransitMapIDs(scope)
            for m = 1, #childMaps do
                local childID = childMaps[m]
                local ox, oy, sx, sy = getZoneProjection(childID)
                if ox and oy and sx and sy then
                    local childEdges, childMax = ns.Trails.GetTransitEdges(childID, scope)
                    if childMax > maxTransit then
                        maxTransit = childMax
                    end
                    for e = 1, #childEdges do
                        local edge = childEdges[e]
                        local cx1, cy1, cx2, cy2 = clipSegmentToUnitBox(
                            ox + edge.x1 * sx,
                            oy + edge.y1 * sy,
                            ox + edge.x2 * sx,
                            oy + edge.y2 * sy
                        )
                        if cx1 and cy1 and cx2 and cy2 then
                            drawTransit[#drawTransit + 1] = {
                                x1 = cx1,
                                y1 = cy1,
                                x2 = cx2,
                                y2 = cy2,
                                count = edge.count,
                            }
                        end
                    end
                end
            end
        end

        if #drawTransit > MAX_RENDER_TRANSIT_LINES then
            table.sort(drawTransit, function(a, b)
                return a.count > b.count
            end)
        end

        local countToDraw = math.min(#drawTransit, MAX_RENDER_TRANSIT_LINES)
        local lineIdx = 0
        for i = 1, countToDraw do
            local edge = drawTransit[i]
            lineIdx = lineIdx + 1
            local line = acquireLine(transitLinePool, lineIdx, overlay, "BORDER")
            if line then
                local r, g, b, a, baseThick = getTransitStyle(edge.count, maxTransit)
                local effectiveBase = (mapType == 2) and (baseThick * 0.8) or baseThick
                applyScaledThickness(line, effectiveBase, 0.8, 4.5, invScale)
                line:SetColorTexture(r, g, b, a)
                line:SetStartPoint("TOPLEFT", overlay, edge.x1 * width, -edge.y1 * height)
                line:SetEndPoint("TOPLEFT", overlay, edge.x2 * width, -edge.y2 * height)
                line:Show()
                shownTransitCount = lineIdx
            end
        end
    end

    -- 2. Render Session Polylines
    if showSession and ns.Trails then
        ---@type { x1: number, y1: number, x2: number, y2: number, mode: ScrivenerTravelMode, seq: integer }[]
        local drawSegments = {}

        local useMultiMap = (mapType == 2) or (mapType == 3 and viewedZoneRect ~= false)
        if not useMultiMap then
            local segs = ns.Trails.GetSessionSegments(mapID)
            for s = 1, #segs do
                local seg = segs[s]
                for p = 2, #seg do
                    local a = seg[p - 1]
                    local b = seg[p]
                    local mode = b.mode or "foot"
                    if showTransit or (mode ~= "taxi" and mode ~= "transport") then
                        drawSegments[#drawSegments + 1] = {
                            x1 = a.x,
                            y1 = a.y,
                            x2 = b.x,
                            y2 = b.y,
                            mode = mode,
                            seq = b.seq or 0,
                        }
                    end
                end
            end
        else
            local allSess = ns.Trails.GetAllSessionSegments()
            ---@type { x: number, y: number, cx: number, cy: number, mode: ScrivenerTravelMode, seq: integer, ts?: number, discontinuous?: boolean, mapID: integer, segRef: table }[]
            local projectedPts = {}
            for childID, segs in pairs(allSess) do
                local ox, oy, sx, sy, contRect = getZoneProjection(childID)
                if ox and oy and sx and sy then
                    local crx = contRect and (contRect[2] - contRect[1]) or 0
                    local cry = contRect and (contRect[4] - contRect[3]) or 0
                    for s = 1, #segs do
                        local seg = segs[s]
                        for p = 1, #seg do
                            local pt = seg[p]
                            local vx = ox + pt.x * sx
                            local vy = oy + pt.y * sy
                            local cx = contRect and (contRect[1] + pt.x * crx) or vx
                            local cy = contRect and (contRect[3] + pt.y * cry) or vy
                            projectedPts[#projectedPts + 1] = {
                                x = vx,
                                y = vy,
                                cx = cx,
                                cy = cy,
                                mode = pt.mode or "foot",
                                seq = pt.seq or 0,
                                ts = pt.ts,
                                discontinuous = pt.discontinuous,
                                mapID = childID,
                                segRef = seg,
                            }
                        end
                    end
                end
            end
            -- Sort by global recording sequence so intra-zone segments stay ordered
            -- and consecutive cross-zone transitions bridge seamlessly across zone borders
            -- (while rejecting discontinuities, teleports, and long time gaps).
            table.sort(projectedPts, function(a, b)
                return a.seq < b.seq
            end)
            for p = 2, #projectedPts do
                local a = projectedPts[p - 1]
                local b = projectedPts[p]
                local mode = b.mode or "foot"
                if showTransit or (mode ~= "taxi" and mode ~= "transport") then
                    local connect = (a.segRef == b.segRef)
                    if not connect and a.mapID ~= b.mapID and b.seq == (a.seq + 1) and not b.discontinuous then
                        local timeOk = a.ts ~= nil and b.ts ~= nil and b.ts >= a.ts and (b.ts - a.ts) <= MAX_CONTINENT_BRIDGE_GAP_SEC
                        local aTransit = (a.mode == "taxi" or a.mode == "transport")
                        local bTransit = (mode == "taxi" or mode == "transport")
                        if timeOk and aTransit == bTransit then
                            local bdx = b.cx - a.cx
                            local bdy = b.cy - a.cy
                            if (bdx * bdx + bdy * bdy) <= MAX_CONTINENT_BRIDGE_DIST_SQ then
                                connect = true
                            end
                        end
                    end
                    if connect then
                        local cx1, cy1, cx2, cy2 = clipSegmentToUnitBox(a.x, a.y, b.x, b.y)
                        if cx1 and cy1 and cx2 and cy2 then
                            drawSegments[#drawSegments + 1] = {
                                x1 = cx1,
                                y1 = cy1,
                                x2 = cx2,
                                y2 = cy2,
                                mode = mode,
                                seq = b.seq,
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
        local segCount = #drawSegments - startIdx + 1
        local baseThick = (mapType == 2) and 1.6 or 2.2
        local lineIdx = 0
        local chevronLineIdx = 0
        local chevronsDrawn = 0
        local distSinceChevron = CHEVRON_SPACING_PX * 0.5
        local prevEndX, prevEndY = nil, nil
        local armLen = math.max(3.0, math.min(9.0, CHEVRON_ARM_LEN_PX * invScale))
        local cosA = math.cos(CHEVRON_ANGLE_RAD)
        local sinA = math.sin(CHEVRON_ANGLE_RAD)

        for i = startIdx, #drawSegments do
            local seg = drawSegments[i]
            lineIdx = lineIdx + 1
            local line = acquireLine(sessionLinePool, lineIdx, overlay, "ARTWORK")
            local ageT = (segCount > 1) and ((i - startIdx) / (segCount - 1)) or 1
            local cr, cg, cb, ca = MapOverlay.GetRouteColor(seg.mode or "foot")
            local segAlpha = ca * (0.35 + 0.65 * ageT)
            local segBaseThick = baseThick * (0.85 + 0.30 * ageT)
            local sx1 = seg.x1 * width
            local sy1 = -seg.y1 * height
            local sx2 = seg.x2 * width
            local sy2 = -seg.y2 * height

            if line then
                applyScaledThickness(line, segBaseThick, 0.9, 5.2, invScale)
                line:SetColorTexture(cr, cg, cb, segAlpha)
                line:SetStartPoint("TOPLEFT", overlay, sx1, sy1)
                line:SetEndPoint("TOPLEFT", overlay, sx2, sy2)
                line:Show()
                shownSessionCount = lineIdx
            end

            -- Reset spacing accumulator across disconnected segments
            if prevEndX ~= nil and (math.abs(sx1 - prevEndX) > 1.5 or math.abs(sy1 - prevEndY) > 1.5) then
                distSinceChevron = CHEVRON_SPACING_PX * 0.5
            end
            prevEndX, prevEndY = sx2, sy2

            local dx = sx2 - sx1
            local dy = sy2 - sy1
            local segLen = math.sqrt(dx * dx + dy * dy)
            distSinceChevron = distSinceChevron + segLen

            if chevronsDrawn < MAX_RENDER_CHEVRONS and segLen > 0.5 and distSinceChevron >= CHEVRON_SPACING_PX then
                distSinceChevron = 0
                local ux = dx / segLen
                local uy = dy / segLen
                local mx = (sx1 + sx2) * 0.5
                local my = (sy1 + sy2) * 0.5

                -- Left & right unit wing vectors of the directional chevron
                local lwx = ux * cosA - uy * sinA
                local lwy = ux * sinA + uy * cosA
                local rwx = ux * cosA + uy * sinA
                local rwy = -ux * sinA + uy * cosA
                local lx = mx + lwx * armLen
                local ly = my + lwy * armLen
                local rx = mx + rwx * armLen
                local ry = my + rwy * armLen

                local chevBaseThick = segBaseThick * 0.85
                local chevAlpha = math.min(1, segAlpha + 0.08)

                local clx1, cly1, clx2, cly2 = clipSegmentToUnitBox(mx / width, -my / height, lx / width, -ly / height)
                if clx1 and cly1 and clx2 and cly2 then
                    chevronLineIdx = chevronLineIdx + 1
                    local leftWing = acquireLine(chevronLinePool, chevronLineIdx, overlay, "ARTWORK")
                    if leftWing then
                        applyScaledThickness(leftWing, chevBaseThick, 0.9, 3.5, invScale)
                        leftWing._mx, leftWing._my, leftWing._wx, leftWing._wy = mx, my, lwx, lwy
                        leftWing:SetColorTexture(cr, cg, cb, chevAlpha)
                        leftWing:SetStartPoint("TOPLEFT", overlay, clx1 * width, -cly1 * height)
                        leftWing:SetEndPoint("TOPLEFT", overlay, clx2 * width, -cly2 * height)
                        leftWing:Show()
                        shownChevronCount = chevronLineIdx
                    end
                end

                local crx1, cry1, crx2, cry2 = clipSegmentToUnitBox(mx / width, -my / height, rx / width, -ry / height)
                if crx1 and cry1 and crx2 and cry2 then
                    chevronLineIdx = chevronLineIdx + 1
                    local rightWing = acquireLine(chevronLinePool, chevronLineIdx, overlay, "ARTWORK")
                    if rightWing then
                        applyScaledThickness(rightWing, chevBaseThick, 0.9, 3.5, invScale)
                        rightWing._mx, rightWing._my, rightWing._wx, rightWing._wy = mx, my, rwx, rwy
                        rightWing:SetColorTexture(cr, cg, cb, chevAlpha)
                        rightWing:SetStartPoint("TOPLEFT", overlay, crx1 * width, -cry1 * height)
                        rightWing:SetEndPoint("TOPLEFT", overlay, crx2 * width, -cry2 * height)
                        rightWing:Show()
                        shownChevronCount = chevronLineIdx
                    end
                end

                chevronsDrawn = chevronsDrawn + 1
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
        local onMapChanged = function()
            hideAllLines()
            renderedMapID = nil
            scheduleRefresh()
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
        provider.OnShow = scheduleRefresh
        provider.OnHide = noop
        provider.OnEvent = noop
        provider.OnMapChanged = onMapChanged
        provider.OnMapInsetSizeChanged = scheduleRefresh
        provider.OnMapInsetMouseEnter = noop
        provider.OnMapInsetMouseLeave = noop
        provider.OnCanvasScaleChanged = onCanvasScaleChanged
        provider.OnCanvasPanChanged = noop
        provider.OnCanvasSizeChanged = scheduleRefresh
        provider.OnGlobalAlphaChanged = noop
        provider.RefreshAllData = scheduleRefresh
        provider.RemoveAllData = noop
        provider.SignalEvent = noop
        wmf:AddDataProvider(provider)
    else
        if wmf.HookScript then
            wmf:HookScript("OnShow", function()
                scheduleRefresh()
            end)
        end
        if type(hooksecurefunc) == "function" then
            if wmf.OnMapChanged then
                hooksecurefunc(wmf, "OnMapChanged", function()
                    hideAllLines()
                    renderedMapID = nil
                    scheduleRefresh()
                end)
            end
            if wmf.OnCanvasScaleChanged then
                hooksecurefunc(wmf, "OnCanvasScaleChanged", onCanvasScaleChanged)
            end
        end
    end
end
