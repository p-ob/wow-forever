---@type string, ScrivenerNS
local _, ns = ...

---@type ScrivenerTrailsModule
---@diagnostic disable-next-line: missing-fields
local Trails = {}
ns.Trails = Trails

local GRID_SIZE = 120
local GRID_STRIDE = 128
local EDGE_SHIFT = 16384 -- 128 * 128

local MIN_STEP_DIST_SQ = 0.0045 * 0.0045
local MAX_STEP_DIST_SQ = 0.08 * 0.08
local MAX_TAXI_STEP_DIST_SQ = 0.22 * 0.22
local MIN_STEP_YARDS = 8
local MAX_GROUND_STEP_YARDS = 140
local MAX_TAXI_STEP_YARDS = 220
local MAX_GAP_SECONDS = 15
local MAX_GRID_STEP = 16
local MAX_GRID_STEP_TRANSIT = 28
local MAX_SESSION_POINTS_PER_MAP = 800
local MAX_DESIRE_EDGES_PER_MAP = 1500
local PRUNE_TARGET_EDGES = 1350
local MAX_VOYAGE_TRANSITION_SECONDS = 90

Trails.GRID_SIZE = GRID_SIZE
Trails.GRID_STRIDE = GRID_STRIDE
Trails.EDGE_SHIFT = EDGE_SHIFT

--- Classic Azeroth boat & zeppelin routes with dock endpoints and Azeroth World Map (mapType=1) arc coords.
---@type ScrivenerVoyageRouteDef[]
Trails.VOYAGE_ROUTES = {
    {
        id = "menethil_theramore",
        kind = "boat",
        label = "Menethil Harbor <-> Theramore",
        a = { mapID = 1437, x = 0.05, y = 0.63, radius = 0.16 },
        b = { mapID = 1445, x = 0.71, y = 0.56, radius = 0.18 },
        wx1 = 0.72, wy1 = 0.51, wx2 = 0.34, wy2 = 0.68, arc = 0.04,
    },
    {
        id = "menethil_auberdine",
        kind = "boat",
        label = "Menethil Harbor <-> Auberdine",
        a = { mapID = 1437, x = 0.05, y = 0.63, radius = 0.16 },
        b = { mapID = 1439, x = 0.32, y = 0.44, radius = 0.18 },
        wx1 = 0.72, wy1 = 0.51, wx2 = 0.24, wy2 = 0.33, arc = -0.05,
    },
    {
        id = "bootybay_ratchet",
        kind = "boat",
        label = "Booty Bay <-> Ratchet",
        a = { mapID = 1434, x = 0.26, y = 0.73, radius = 0.18 },
        b = { mapID = 1413, x = 0.63, y = 0.38, radius = 0.18 },
        wx1 = 0.71, wy1 = 0.80, wx2 = 0.33, wy2 = 0.56, arc = 0.05,
    },
    {
        id = "auberdine_rutheran",
        kind = "boat",
        label = "Auberdine <-> Rut'theran Village",
        a = { mapID = 1439, x = 0.33, y = 0.40, radius = 0.18 },
        b = { mapID = 1438, x = 0.55, y = 0.94, radius = 0.20 },
        wx1 = 0.24, wy1 = 0.33, wx2 = 0.20, wy2 = 0.22, arc = -0.03,
    },
    {
        id = "org_undercity",
        kind = "zeppelin",
        label = "Orgrimmar <-> Undercity",
        a = { mapID = 1411, x = 0.51, y = 0.14, radius = 0.18 },
        b = { mapID = 1420, x = 0.61, y = 0.59, radius = 0.18 },
        wx1 = 0.35, wy1 = 0.47, wx2 = 0.71, wy2 = 0.34, arc = -0.06,
    },
    {
        id = "org_gromgol",
        kind = "zeppelin",
        label = "Orgrimmar <-> Grom'gol",
        a = { mapID = 1411, x = 0.51, y = 0.14, radius = 0.18 },
        b = { mapID = 1434, x = 0.31, y = 0.29, radius = 0.18 },
        wx1 = 0.35, wy1 = 0.47, wx2 = 0.72, wy2 = 0.74, arc = -0.04,
    },
    {
        id = "undercity_gromgol",
        kind = "zeppelin",
        label = "Undercity <-> Grom'gol",
        a = { mapID = 1420, x = 0.61, y = 0.59, radius = 0.18 },
        b = { mapID = 1434, x = 0.31, y = 0.29, radius = 0.18 },
        wx1 = 0.71, wy1 = 0.34, wx2 = 0.72, wy2 = 0.74, arc = -0.06,
    },
}

---@type table<string, ScrivenerVoyageRouteDef>
local VOYAGE_BY_ID = {}
for i = 1, #Trails.VOYAGE_ROUTES do
    VOYAGE_BY_ID[Trails.VOYAGE_ROUTES[i].id] = Trails.VOYAGE_ROUTES[i]
end

---@type table<integer, ScrivenerTrailPoint[][]>
local sessionTrails = {}
---@type table<integer, integer>
local sessionPointCounts = {}
---@type table<string, integer>
local sessionVoyages = {}
local sessionSeq = 0

local lastState = {
    mapID = nil,
    x = nil,
    y = nil,
    gx = nil,
    gy = nil,
    mode = nil,
    sampleAt = nil,
    activeSegment = nil,
}

local lastKnownPos = {
    mapID = nil,
    x = nil,
    y = nil,
    sampleAt = nil,
}

local suppressVoyageUntil = 0
local sessionDiscontinuity = true
---@type table<integer, number[]|false>
local mapWorldSizeCache = {}

---@param fn any
---@param ... any
---@return boolean
local function safeBool(fn, ...)
    if type(fn) ~= "function" then
        return false
    end
    if POBCore and POBCore.Safe and POBCore.Safe.TryBool then
        return POBCore.Safe.TryBool(fn, ...) == true
    end
    local ok, val = pcall(fn, ...)
    return ok and val == true
end

---@param fn any
---@param ... any
---@return number?
local function safeNumber(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    if POBCore and POBCore.Safe and POBCore.Safe.TryNumber then
        return POBCore.Safe.TryNumber(fn, ...)
    end
    local ok, val = pcall(fn, ...)
    if ok and type(val) == "number" then
        return val
    end
    return nil
end

---@param val any
---@return boolean
local function isSecret(val)
    if POBCore and POBCore.Safe and POBCore.Safe.IsSecret then
        return POBCore.Safe.IsSecret(val)
    end
    return type(issecretvalue) == "function" and issecretvalue(val) == true
end

---@param v number
---@param lo number
---@param hi number
---@return number
local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

---@param v number
---@return number
local function round4(v)
    return math.floor(v * 10000 + 0.5) / 10000
end

---@param v number
---@return integer
local function quantizeCoord(v)
    return clamp(math.floor(v * GRID_SIZE + 0.5), 0, GRID_SIZE)
end

---@param gx1 integer
---@param gy1 integer
---@param gx2 integer
---@param gy2 integer
---@return integer
function Trails.EncodeEdge(gx1, gy1, gx2, gy2)
    local a = gx1 * GRID_STRIDE + gy1
    local b = gx2 * GRID_STRIDE + gy2
    if a > b then
        a, b = b, a
    end
    return a * EDGE_SHIFT + b
end

---@param edgeKey integer
---@return number x1, number y1, number x2, number y2
function Trails.DecodeEdge(edgeKey)
    local a = math.floor(edgeKey / EDGE_SHIFT)
    local b = edgeKey - a * EDGE_SHIFT
    local gx1 = math.floor(a / GRID_STRIDE)
    local gy1 = a - gx1 * GRID_STRIDE
    local gx2 = math.floor(b / GRID_STRIDE)
    local gy2 = b - gx2 * GRID_STRIDE
    return gx1 / GRID_SIZE, gy1 / GRID_SIZE, gx2 / GRID_SIZE, gy2 / GRID_SIZE
end

---@return integer? mapID, number? x, number? y
local function getPlayerMapCoords()
    if not C_Map or type(C_Map.GetBestMapForUnit) ~= "function" or type(C_Map.GetPlayerMapPosition) ~= "function" then
        return nil, nil, nil
    end
    local rawMapID = safeNumber(C_Map.GetBestMapForUnit, "player")
    if not rawMapID then
        return nil, nil, nil
    end
    local mapID = math.floor(rawMapID)
    if mapID <= 0 then
        return nil, nil, nil
    end
    local okPos, pos
    if POBCore and POBCore.Safe and POBCore.Safe.TryCall then
        okPos, pos = POBCore.Safe.TryCall(C_Map.GetPlayerMapPosition, mapID, "player")
    else
        okPos, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    end
    if not okPos or type(pos) ~= "table" or isSecret(pos) then
        return nil, nil, nil
    end
    local x, y
    if type(pos.GetXY) == "function" then
        local okXY, px, py = pcall(pos.GetXY, pos)
        if not okXY then
            return nil, nil, nil
        end
        x, y = px, py
    else
        x, y = pos.x, pos.y
    end
    if isSecret(x) or isSecret(y) or type(x) ~= "number" or type(y) ~= "number" then
        return nil, nil, nil
    end
    if x ~= x or y ~= y or x < 0 or x > 1 or y < 0 or y > 1 then
        return nil, nil, nil
    end
    if x == 0 and y == 0 then
        return nil, nil, nil
    end
    return mapID, x, y
end

---@param movedOnMap? boolean
---@return ScrivenerTravelMode
local function getCurrentTravelMode(movedOnMap)
    if safeBool(UnitOnTaxi, "player") then
        return "taxi"
    end
    if safeBool(UnitIsDeadOrGhost, "player") then
        return "ghost"
    end
    if safeBool(IsSwimming) then
        return "swim"
    end
    if movedOnMap and not safeBool(IsFalling) then
        local speed = safeNumber(GetUnitSpeed, "player")
        if speed ~= nil and speed == 0 then
            return "transport"
        end
    end
    if safeBool(IsMounted) then
        return "mounted"
    end
    return "foot"
end

---@param mode ScrivenerTravelMode?
---@return boolean
local function isTransitMode(mode)
    return mode == "taxi" or mode == "transport"
end

---@param nowOverride? number
---@return integer
local function getTodayDay(nowOverride)
    local ts = nowOverride or ns.Store.Now()
    if type(ts) ~= "number" or ts <= 0 then
        return 0
    end
    return math.floor(ts / 86400)
end

---@param raw any
---@return integer count, integer lastDay
local function unpackEdgeValue(raw)
    if type(raw) == "number" then
        return raw, 0
    end
    if type(raw) == "table" then
        local c = type(raw[1]) == "number" and raw[1] or 0
        local d = type(raw[2]) == "number" and raw[2] or 0
        return c, d
    end
    return 0, 0
end

---@return integer? minDay
local function getActiveWindowMinDay()
    local settings = ns.Store.GetSettings()
    local w = settings.mapTrailWindow or "all"
    if w == "all" then
        return nil
    end
    local today = getTodayDay()
    if today <= 0 then
        return nil
    end
    if w == "today" then
        return today
    elseif w == "7d" then
        return today - 6
    elseif w == "30d" then
        return today - 29
    end
    return nil
end

---@param mapEdges table<integer, ScrivenerTrailEdgeValue>
local function pruneEdgesIfNeeded(mapEdges)
    local count = 0
    for _ in pairs(mapEdges) do
        count = count + 1
    end
    if count < MAX_DESIRE_EDGES_PER_MAP then
        return
    end
    local entries = {}
    for k, raw in pairs(mapEdges) do
        local cnt, lastDay = unpackEdgeValue(raw)
        entries[#entries + 1] = { key = k, val = cnt, day = lastDay }
    end
    table.sort(entries, function(a, b)
        if a.val ~= b.val then
            return a.val < b.val
        end
        if a.day ~= b.day then
            return a.day < b.day
        end
        return a.key < b.key
    end)
    local toRemove = count - PRUNE_TARGET_EDGES
    for i = 1, toRemove do
        local item = entries[i]
        if item then
            mapEdges[item.key] = nil
        end
    end
end

---@param mapID integer
---@return number[]|false
local function getMapWorldSize(mapID)
    local cached = mapWorldSizeCache[mapID]
    if cached ~= nil then
        return cached
    end
    if C_Map and type(C_Map.GetMapWorldSize) == "function" then
        local ok, w, h
        if POBCore and POBCore.Safe and POBCore.Safe.TryCall then
            ok, w, h = POBCore.Safe.TryCall(C_Map.GetMapWorldSize, mapID)
        else
            ok, w, h = pcall(C_Map.GetMapWorldSize, mapID)
        end
        if ok and type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then
            local size = { w, h }
            mapWorldSizeCache[mapID] = size
            return size
        end
    end
    mapWorldSizeCache[mapID] = false
    return false
end

---@param mapID integer
---@param gx1 integer
---@param gy1 integer
---@param gx2 integer
---@param gy2 integer
---@param isTransit? boolean
---@param yardValidated? boolean
local function recordDesireEdge(mapID, gx1, gy1, gx2, gy2, isTransit, yardValidated)
    if gx1 == gx2 and gy1 == gy2 then
        return
    end
    local dx = gx2 - gx1
    local dy = gy2 - gy1
    if not yardValidated then
        local manhattan = math.abs(dx) + math.abs(dy)
        local maxGridStep = isTransit and MAX_GRID_STEP_TRANSIT or MAX_GRID_STEP
        if manhattan > maxGridStep then
            return
        end
    end
    local profile = ns.Store.GetCharacterProfile()
    local field = isTransit and "flightTrails" or "trails"
    local container = profile[field]
    if type(container) ~= "table" then
        container = {}
        profile[field] = container
    end
    local mapEdges = container[mapID]
    if type(mapEdges) ~= "table" then
        mapEdges = {}
        container[mapID] = mapEdges
    end

    -- Rasterize into adjacent 8-connected grid-cell edges so walking and mounted
    -- speeds increment the exact same shared road segments.
    local today = getTodayDay()
    local steps = math.max(math.abs(dx), math.abs(dy))
    local prevX = gx1
    local prevY = gy1
    for s = 1, steps do
        local t = s / steps
        local curX = math.floor(gx1 + dx * t + 0.5)
        local curY = math.floor(gy1 + dy * t + 0.5)
        if curX ~= prevX or curY ~= prevY then
            local edgeKey = Trails.EncodeEdge(prevX, prevY, curX, curY)
            local existing = mapEdges[edgeKey]
            if existing == nil then
                pruneEdgesIfNeeded(mapEdges)
                mapEdges[edgeKey] = { 1, today }
            else
                local prevCnt = unpackEdgeValue(existing)
                mapEdges[edgeKey] = { prevCnt + 1, today }
            end
            prevX = curX
            prevY = curY
        end
    end
end

---@param mapID integer
local function trimSessionMapIfNeeded(mapID)
    local segs = sessionTrails[mapID]
    if not segs then
        return
    end
    local total = sessionPointCounts[mapID] or 0
    while total > MAX_SESSION_POINTS_PER_MAP and #segs > 0 do
        local oldest = segs[1]
        if #oldest > 2 then
            table.remove(oldest, 1)
            total = total - 1
        else
            total = total - #oldest
            table.remove(segs, 1)
            if lastState.activeSegment == oldest then
                lastState.activeSegment = nil
            end
        end
    end
    sessionPointCounts[mapID] = math.max(0, total)
end

---@param mapID integer
---@param x number
---@param y number
---@param mode ScrivenerTravelMode
---@param startNewSegment boolean
---@param ts number
---@param discontinuous? boolean
local function appendSessionPoint(mapID, x, y, mode, startNewSegment, ts, discontinuous)
    local segs = sessionTrails[mapID]
    if not segs then
        segs = {}
        sessionTrails[mapID] = segs
        sessionPointCounts[mapID] = 0
    end
    local seg = lastState.activeSegment
    if startNewSegment or not seg then
        seg = {}
        segs[#segs + 1] = seg
        lastState.activeSegment = seg
    end
    sessionSeq = sessionSeq + 1
    seg[#seg + 1] = {
        x = round4(x),
        y = round4(y),
        mode = mode,
        seq = sessionSeq,
        ts = ts,
        discontinuous = discontinuous or nil,
    }
    sessionPointCounts[mapID] = (sessionPointCounts[mapID] or 0) + 1
    trimSessionMapIfNeeded(mapID)
end

function Trails.BreakSegment()
    lastState.mapID = nil
    lastState.x = nil
    lastState.y = nil
    lastState.gx = nil
    lastState.gy = nil
    lastState.mode = nil
    lastState.sampleAt = nil
    lastState.activeSegment = nil
    sessionDiscontinuity = true
end

function Trails.ResetSession()
    sessionTrails = {}
    sessionPointCounts = {}
    sessionVoyages = {}
    sessionSeq = 0
    Trails.BreakSegment()
    if ns.MapOverlay and ns.MapOverlay.Refresh then
        ns.MapOverlay.Refresh()
    end
end

---@param mapID? integer
function Trails.ClearCharacterTrails(mapID)
    local profile = ns.Store.GetCharacterProfile()
    if type(profile.trails) ~= "table" then
        profile.trails = {}
    end
    if type(profile.flightTrails) ~= "table" then
        profile.flightTrails = {}
    end
    if mapID then
        profile.trails[mapID] = nil
        profile.flightTrails[mapID] = nil
    else
        profile.trails = {}
        profile.flightTrails = {}
        profile.voyages = {}
    end
    if ns.MapOverlay and ns.MapOverlay.Refresh then
        ns.MapOverlay.Refresh()
    end
end

---@param nowOverride? number
---@return integer pruned
function Trails.PruneExpired(nowOverride)
    local falloff = ns.Store.GetSettings().mapTrailFalloffDays or 0
    if type(falloff) ~= "number" or falloff <= 0 then
        return 0
    end
    local today = getTodayDay(nowOverride)
    if today <= 0 then
        return 0
    end
    local cutoff = today - falloff
    local chars = ns.Store.GetAllCharacters()
    local pruned = 0
    local fields = { "trails", "flightTrails" }
    for c = 1, #chars do
        local profile = chars[c].profile
        for f = 1, #fields do
            local container = profile[fields[f]]
            if type(container) == "table" then
                for mapID, mapEdges in pairs(container) do
                    if type(mapEdges) == "table" then
                        for edgeKey, raw in pairs(mapEdges) do
                            local _, lastDay = unpackEdgeValue(raw)
                            if lastDay > 0 and lastDay <= cutoff then
                                mapEdges[edgeKey] = nil
                                pruned = pruned + 1
                            end
                        end
                        if next(mapEdges) == nil then
                            container[mapID] = nil
                        end
                    end
                end
            end
        end
    end
    if pruned > 0 and ns.MapOverlay and ns.MapOverlay.Refresh then
        ns.MapOverlay.Refresh()
    end
    return pruned
end

function Trails.Init()
    Trails.BreakSegment()
    lastKnownPos.mapID = nil
    lastKnownPos.x = nil
    lastKnownPos.y = nil
    lastKnownPos.sampleAt = nil
    suppressVoyageUntil = 0
    mapWorldSizeCache = {}
end

---@param nowOverride? number
function Trails.SuppressVoyage(nowOverride)
    local now = nowOverride or safeNumber(GetTime) or ns.Store.Now()
    suppressVoyageUntil = now + 20
    lastKnownPos.mapID = nil
    lastKnownPos.x = nil
    lastKnownPos.y = nil
    lastKnownPos.sampleAt = nil
end

---@param ep ScrivenerVoyageEndpoint
---@param mapID integer
---@param x number
---@param y number
---@return boolean
local function matchesEndpoint(ep, mapID, x, y)
    if ep.mapID ~= mapID then
        return false
    end
    local dx = x - ep.x
    local dy = y - ep.y
    return (dx * dx + dy * dy) <= (ep.radius * ep.radius)
end

---@param nowOverride? number
---@return ScrivenerVoyageRouteDef?
function Trails.OnWorldTransition(nowOverride)
    local prevMap = lastKnownPos.mapID
    local prevX = lastKnownPos.x
    local prevY = lastKnownPos.y
    local prevAt = lastKnownPos.sampleAt

    Trails.BreakSegment()

    local mapID, x, y = getPlayerMapCoords()
    if not mapID or not x or not y then
        return nil
    end

    local now = nowOverride or safeNumber(GetTime) or ns.Store.Now()
    lastKnownPos.mapID = mapID
    lastKnownPos.x = x
    lastKnownPos.y = y
    lastKnownPos.sampleAt = now

    if suppressVoyageUntil > 0 and now <= suppressVoyageUntil then
        suppressVoyageUntil = 0
        return nil
    end
    suppressVoyageUntil = 0

    if not prevMap or not prevX or not prevY or prevMap == mapID then
        return nil
    end
    if prevAt and now >= prevAt and (now - prevAt) > MAX_VOYAGE_TRANSITION_SECONDS then
        return nil
    end

    for i = 1, #Trails.VOYAGE_ROUTES do
        local route = Trails.VOYAGE_ROUTES[i]
        local forward = matchesEndpoint(route.a, prevMap, prevX, prevY) and matchesEndpoint(route.b, mapID, x, y)
        local backward = matchesEndpoint(route.b, prevMap, prevX, prevY) and matchesEndpoint(route.a, mapID, x, y)
        if forward or backward then
            local profile = ns.Store.GetCharacterProfile()
            if type(profile.voyages) ~= "table" then
                profile.voyages = {}
            end
            profile.voyages[route.id] = (profile.voyages[route.id] or 0) + 1
            sessionVoyages[route.id] = (sessionVoyages[route.id] or 0) + 1
            if ns.MapOverlay and ns.MapOverlay.Refresh then
                ns.MapOverlay.Refresh()
            end
            return route
        end
    end
    return nil
end

---@param nowOverride? number
---@return boolean recorded
function Trails.Sample(nowOverride)
    local settings = ns.Store.GetSettings()
    local baseMode = getCurrentTravelMode(false)
    local recordTaxi = settings.includeTaxiTrails ~= false
    if baseMode == "taxi" and not recordTaxi then
        Trails.BreakSegment()
        return false
    end

    local mapID, x, y = getPlayerMapCoords()
    if not mapID or not x or not y then
        Trails.BreakSegment()
        return false
    end

    local now = nowOverride or safeNumber(GetTime) or ns.Store.Now()
    local gx = quantizeCoord(x)
    local gy = quantizeCoord(y)

    lastKnownPos.mapID = mapID
    lastKnownPos.x = x
    lastKnownPos.y = y
    lastKnownPos.sampleAt = now

    -- First point after login, zone change, teleport, or flight path
    if lastState.mapID ~= mapID or lastState.x == nil or lastState.y == nil then
        local prevAt = lastState.sampleAt
        local dtBorder = (prevAt and now >= prevAt) and (now - prevAt) or nil
        local isDiscontinuous = sessionDiscontinuity or (prevAt == nil) or (dtBorder ~= nil and dtBorder > MAX_GAP_SECONDS)
        sessionDiscontinuity = false
        lastState.mapID = mapID
        lastState.x = x
        lastState.y = y
        lastState.gx = gx
        lastState.gy = gy
        lastState.mode = baseMode
        lastState.sampleAt = now
        lastState.activeSegment = nil
        appendSessionPoint(mapID, x, y, baseMode, true, now, isDiscontinuous)
        return true
    end

    local dt = (lastState.sampleAt and now >= lastState.sampleAt) and (now - lastState.sampleAt) or 0
    local dx = x - lastState.x
    local dy = y - lastState.y
    local distSq = dx * dx + dy * dy

    local worldSize = getMapWorldSize(mapID)
    local yardValidated = worldSize ~= false
    local isTeleport = false
    local tooSmall = false
    if worldSize then
        local ydX = dx * worldSize[1]
        local ydY = dy * worldSize[2]
        local yards = math.sqrt(ydX * ydX + ydY * ydY)
        local maxYards = (baseMode == "taxi") and MAX_TAXI_STEP_YARDS or MAX_GROUND_STEP_YARDS
        isTeleport = yards > maxYards
        tooSmall = yards < MIN_STEP_YARDS
    else
        local maxDistSq = (baseMode == "taxi") and MAX_TAXI_STEP_DIST_SQ or MAX_STEP_DIST_SQ
        isTeleport = distSq > maxDistSq
        tooSmall = distSq < MIN_STEP_DIST_SQ
    end

    -- Large jump or long pause -> break segment (teleport, hearth, loading screen)
    if dt > MAX_GAP_SECONDS or isTeleport then
        sessionDiscontinuity = false
        lastState.x = x
        lastState.y = y
        lastState.gx = gx
        lastState.gy = gy
        lastState.mode = baseMode
        lastState.sampleAt = now
        lastState.activeSegment = nil
        appendSessionPoint(mapID, x, y, baseMode, true, now, true)
        return true
    end

    if tooSmall then
        lastState.sampleAt = now
        return false
    end

    local mode = getCurrentTravelMode(true)
    local transitNow = isTransitMode(mode)
    local transitPrev = isTransitMode(lastState.mode)
    local startNewSeg = (transitNow ~= transitPrev)

    -- Record quantized desire-path edge (ground vs. transit kept cleanly separate)
    if not startNewSeg and lastState.gx ~= nil and lastState.gy ~= nil and (gx ~= lastState.gx or gy ~= lastState.gy) then
        recordDesireEdge(mapID, lastState.gx, lastState.gy, gx, gy, transitNow, yardValidated)
    end
    sessionDiscontinuity = false
    lastState.gx = gx
    lastState.gy = gy
    lastState.x = x
    lastState.y = y
    lastState.mode = mode
    lastState.sampleAt = now
    appendSessionPoint(mapID, x, y, mode, startNewSeg, now, false)

    if ns.MapOverlay and ns.MapOverlay.Refresh then
        ns.MapOverlay.Refresh()
    end
    return true
end

---@param mapID integer
---@return ScrivenerTrailPoint[][]
function Trails.GetSessionSegments(mapID)
    return sessionTrails[mapID] or {}
end

---@return table<integer, ScrivenerTrailPoint[][]>
function Trails.GetAllSessionSegments()
    return sessionTrails
end

---@return ScrivenerTrailsSessionSnapshot
function Trails.ExportSessionSnapshot()
    ---@type table<integer, ScrivenerTrailPoint[][]>
    local segsCopy = {}
    for mapID, segs in pairs(sessionTrails) do
        local list = {}
        for i = 1, #segs do
            local seg = segs[i]
            local pts = {}
            for j = 1, #seg do
                local p = seg[j]
                pts[j] = {
                    x = p.x,
                    y = p.y,
                    mode = p.mode,
                    seq = p.seq,
                    ts = p.ts,
                    discontinuous = p.discontinuous,
                }
            end
            list[i] = pts
        end
        segsCopy[mapID] = list
    end
    ---@type table<string, integer>
    local voyagesCopy = {}
    for id, cnt in pairs(sessionVoyages) do
        voyagesCopy[id] = cnt
    end
    return {
        segments = segsCopy,
        voyages = voyagesCopy,
        seq = sessionSeq,
    }
end

---@param snapshot? ScrivenerTrailsSessionSnapshot
function Trails.ImportSessionSnapshot(snapshot)
    sessionTrails = {}
    sessionPointCounts = {}
    sessionVoyages = {}
    sessionSeq = 0
    Trails.BreakSegment()
    if type(snapshot) ~= "table" then
        return
    end
    local maxSeq = type(snapshot.seq) == "number" and snapshot.seq or 0
    if type(snapshot.segments) == "table" then
        for mapID, segs in pairs(snapshot.segments) do
            if type(mapID) == "number" and type(segs) == "table" then
                local list = {}
                local ptCount = 0
                for i = 1, #segs do
                    local seg = segs[i]
                    if type(seg) == "table" and #seg > 0 then
                        local pts = {}
                        for j = 1, #seg do
                            local p = seg[j]
                            if type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" then
                                local seq = type(p.seq) == "number" and p.seq or 0
                                if seq > maxSeq then maxSeq = seq end
                                pts[#pts + 1] = {
                                    x = p.x,
                                    y = p.y,
                                    mode = p.mode or "foot",
                                    seq = seq,
                                    ts = type(p.ts) == "number" and p.ts or nil,
                                    discontinuous = p.discontinuous == true or nil,
                                }
                                ptCount = ptCount + 1
                            end
                        end
                        if #pts > 0 then
                            list[#list + 1] = pts
                        end
                    end
                end
                if #list > 0 then
                    sessionTrails[mapID] = list
                    sessionPointCounts[mapID] = ptCount
                end
            end
        end
    end
    if type(snapshot.voyages) == "table" then
        for id, cnt in pairs(snapshot.voyages) do
            if type(id) == "string" and type(cnt) == "number" and cnt > 0 then
                sessionVoyages[id] = cnt
            end
        end
    end
    sessionSeq = maxSeq
    if ns.MapOverlay and ns.MapOverlay.Refresh then
        ns.MapOverlay.Refresh()
    end
end

---@param mapID integer
---@param scope ScrivenerScope
---@param field "trails"|"flightTrails"
---@return ScrivenerDesireEdge[] edges, integer maxCount
local function getEdgesFromField(mapID, scope, field)
    if scope == "session" then
        return {}, 0
    end

    ---@type table<integer, integer>
    local merged = {}
    ---@type table<integer, string?>
    local dominantClass = {}
    ---@type table<integer, integer>
    local dominantCount = {}
    ---@type table<integer, string>
    local dominantKey = {}
    local minDay = getActiveWindowMinDay()

    if scope == "account" then
        local chars = ns.Store.GetAllCharacters()
        for i = 1, #chars do
            local charKey = chars[i].key
            local p = chars[i].profile
            local container = p[field]
            local mapEdges = type(container) == "table" and container[mapID] or nil
            if type(mapEdges) == "table" then
                for edgeKey, raw in pairs(mapEdges) do
                    local cnt, lastDay = unpackEdgeValue(raw)
                    if type(edgeKey) == "number" and cnt > 0 and (minDay == nil or (lastDay > 0 and lastDay >= minDay)) then
                        merged[edgeKey] = (merged[edgeKey] or 0) + cnt
                        local prevDom = dominantCount[edgeKey] or 0
                        if cnt > prevDom or (cnt == prevDom and (dominantKey[edgeKey] == nil or charKey < dominantKey[edgeKey])) then
                            dominantCount[edgeKey] = cnt
                            dominantClass[edgeKey] = p.classFile
                            dominantKey[edgeKey] = charKey
                        end
                    end
                end
            end
        end
    else
        local profile = ns.Store.GetCharacterProfile()
        local container = profile[field]
        local mapEdges = type(container) == "table" and container[mapID] or nil
        if type(mapEdges) == "table" then
            for edgeKey, raw in pairs(mapEdges) do
                local cnt, lastDay = unpackEdgeValue(raw)
                if type(edgeKey) == "number" and cnt > 0 and (minDay == nil or (lastDay > 0 and lastDay >= minDay)) then
                    merged[edgeKey] = cnt
                    dominantClass[edgeKey] = profile.classFile
                end
            end
        end
    end

    local out = {}
    local maxCount = 0
    for edgeKey, cnt in pairs(merged) do
        local x1, y1, x2, y2 = Trails.DecodeEdge(edgeKey)
        out[#out + 1] = {
            x1 = x1,
            y1 = y1,
            x2 = x2,
            y2 = y2,
            count = cnt,
            classFile = dominantClass[edgeKey],
        }
        if cnt > maxCount then
            maxCount = cnt
        end
    end
    return out, maxCount
end

---@param mapID integer
---@param scope ScrivenerScope
---@return ScrivenerDesireEdge[] edges, integer maxCount
function Trails.GetDesireEdges(mapID, scope)
    return getEdgesFromField(mapID, scope, "trails")
end

---@param mapID integer
---@param scope ScrivenerScope
---@return ScrivenerDesireEdge[] edges, integer maxCount
function Trails.GetTransitEdges(mapID, scope)
    return getEdgesFromField(mapID, scope, "flightTrails")
end

---@param mapID integer
---@return ScrivenerZoneContributor[]
function Trails.GetZoneContributors(mapID)
    local chars = ns.Store.GetAllCharacters()
    local minDay = getActiveWindowMinDay()
    local out = {}
    for i = 1, #chars do
        local p = chars[i].profile
        local mapEdges = type(p.trails) == "table" and p.trails[mapID] or nil
        if type(mapEdges) == "table" then
            local edgeCount = 0
            for _, raw in pairs(mapEdges) do
                local cnt, lastDay = unpackEdgeValue(raw)
                if cnt > 0 and (minDay == nil or (lastDay > 0 and lastDay >= minDay)) then
                    edgeCount = edgeCount + 1
                end
            end
            if edgeCount > 0 then
                out[#out + 1] = {
                    key = chars[i].key,
                    name = p.name or chars[i].key,
                    realm = p.realm,
                    classFile = p.classFile,
                    edges = edgeCount,
                }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.edges ~= b.edges then
            return a.edges > b.edges
        end
        return a.key < b.key
    end)
    return out
end

---@param scope ScrivenerScope
---@param field "trails"|"flightTrails"
---@return integer[]
local function getAllMapIDsFromField(scope, field)
    if scope == "session" then
        return {}
    end
    local seen = {}
    local out = {}
    if scope == "account" then
        local chars = ns.Store.GetAllCharacters()
        for i = 1, #chars do
            local container = chars[i].profile[field]
            if type(container) == "table" then
                for mapID, mapEdges in pairs(container) do
                    if type(mapID) == "number" and type(mapEdges) == "table" and not seen[mapID] and next(mapEdges) ~= nil then
                        seen[mapID] = true
                        out[#out + 1] = mapID
                    end
                end
            end
        end
    else
        local profile = ns.Store.GetCharacterProfile()
        local container = profile[field]
        if type(container) == "table" then
            for mapID, mapEdges in pairs(container) do
                if type(mapID) == "number" and type(mapEdges) == "table" and not seen[mapID] and next(mapEdges) ~= nil then
                    seen[mapID] = true
                    out[#out + 1] = mapID
                end
            end
        end
    end
    table.sort(out)
    return out
end

---@param scope ScrivenerScope
---@return integer[]
function Trails.GetAllDesireMapIDs(scope)
    return getAllMapIDsFromField(scope, "trails")
end

---@param scope ScrivenerScope
---@return integer[]
function Trails.GetAllTransitMapIDs(scope)
    return getAllMapIDsFromField(scope, "flightTrails")
end

---@param scope ScrivenerScope
---@return ScrivenerVoyageSummary[] summaries, integer maxCount
function Trails.GetVoyages(scope)
    ---@type table<string, integer>
    local totals = {}
    if scope == "session" then
        for id, cnt in pairs(sessionVoyages) do
            if cnt > 0 then
                totals[id] = cnt
            end
        end
    elseif scope == "account" then
        local chars = ns.Store.GetAllCharacters()
        for i = 1, #chars do
            local v = chars[i].profile.voyages
            if type(v) == "table" then
                for id, cnt in pairs(v) do
                    if type(cnt) == "number" and cnt > 0 then
                        totals[id] = (totals[id] or 0) + cnt
                    end
                end
            end
        end
    else
        local v = ns.Store.GetCharacterProfile().voyages
        if type(v) == "table" then
            for id, cnt in pairs(v) do
                if type(cnt) == "number" and cnt > 0 then
                    totals[id] = cnt
                end
            end
        end
    end

    local out = {}
    local maxCount = 0
    for id, cnt in pairs(totals) do
        local route = VOYAGE_BY_ID[id]
        if route then
            out[#out + 1] = { route = route, count = cnt }
            if cnt > maxCount then
                maxCount = cnt
            end
        end
    end
    table.sort(out, function(a, b)
        if a.count ~= b.count then
            return a.count > b.count
        end
        return a.route.id < b.route.id
    end)
    return out, maxCount
end

---@param mapID integer
---@param scope ScrivenerScope
---@return integer sessionPoints, integer desireEdges, integer totalVisits
function Trails.GetMapStats(mapID, scope)
    local sessionPts = sessionPointCounts[mapID] or 0
    local edges = Trails.GetDesireEdges(mapID, scope == "session" and "character" or scope)
    local totalVisits = 0
    for i = 1, #edges do
        totalVisits = totalVisits + edges[i].count
    end
    return sessionPts, #edges, totalVisits
end
