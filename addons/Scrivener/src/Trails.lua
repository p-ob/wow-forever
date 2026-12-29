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
local MAX_GAP_SECONDS = 15
local MAX_GRID_STEP = 8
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

---@param mapEdges table<integer, integer>
local function pruneEdgesIfNeeded(mapEdges)
    local count = 0
    for _ in pairs(mapEdges) do
        count = count + 1
    end
    if count < MAX_DESIRE_EDGES_PER_MAP then
        return
    end
    local entries = {}
    for k, v in pairs(mapEdges) do
        entries[#entries + 1] = { key = k, val = v }
    end
    table.sort(entries, function(a, b)
        if a.val ~= b.val then
            return a.val < b.val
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
---@param gx1 integer
---@param gy1 integer
---@param gx2 integer
---@param gy2 integer
---@param isTransit? boolean
local function recordDesireEdge(mapID, gx1, gy1, gx2, gy2, isTransit)
    if gx1 == gx2 and gy1 == gy2 then
        return
    end
    local dx = gx2 - gx1
    local dy = gy2 - gy1
    local manhattan = math.abs(dx) + math.abs(dy)
    if manhattan > MAX_GRID_STEP then
        return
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
                mapEdges[edgeKey] = 1
            else
                mapEdges[edgeKey] = existing + 1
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
local function appendSessionPoint(mapID, x, y, mode, startNewSegment)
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

function Trails.Init()
    Trails.BreakSegment()
    lastKnownPos.mapID = nil
    lastKnownPos.x = nil
    lastKnownPos.y = nil
    lastKnownPos.sampleAt = nil
    suppressVoyageUntil = 0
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
        lastState.mapID = mapID
        lastState.x = x
        lastState.y = y
        lastState.gx = gx
        lastState.gy = gy
        lastState.mode = baseMode
        lastState.sampleAt = now
        lastState.activeSegment = nil
        appendSessionPoint(mapID, x, y, baseMode, true)
        return true
    end

    local dt = (lastState.sampleAt and now >= lastState.sampleAt) and (now - lastState.sampleAt) or 0
    local dx = x - lastState.x
    local dy = y - lastState.y
    local distSq = dx * dx + dy * dy

    -- Large jump or long pause -> break segment (teleport, hearth, loading screen)
    if dt > MAX_GAP_SECONDS or distSq > MAX_STEP_DIST_SQ then
        lastState.x = x
        lastState.y = y
        lastState.gx = gx
        lastState.gy = gy
        lastState.mode = baseMode
        lastState.sampleAt = now
        lastState.activeSegment = nil
        appendSessionPoint(mapID, x, y, baseMode, true)
        return true
    end

    if distSq < MIN_STEP_DIST_SQ then
        lastState.sampleAt = now
        return false
    end

    local mode = getCurrentTravelMode(true)
    local transitNow = isTransitMode(mode)
    local transitPrev = isTransitMode(lastState.mode)
    local startNewSeg = (transitNow ~= transitPrev)

    -- Record quantized desire-path edge (ground vs. transit kept cleanly separate)
    if not startNewSeg and lastState.gx ~= nil and lastState.gy ~= nil and (gx ~= lastState.gx or gy ~= lastState.gy) then
        recordDesireEdge(mapID, lastState.gx, lastState.gy, gx, gy, transitNow)
    end
    lastState.gx = gx
    lastState.gy = gy
    lastState.x = x
    lastState.y = y
    lastState.mode = mode
    lastState.sampleAt = now
    appendSessionPoint(mapID, x, y, mode, startNewSeg)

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

    if scope == "account" then
        local chars = ns.Store.GetAllCharacters()
        for i = 1, #chars do
            local charKey = chars[i].key
            local p = chars[i].profile
            local container = p[field]
            local mapEdges = type(container) == "table" and container[mapID] or nil
            if type(mapEdges) == "table" then
                for edgeKey, cnt in pairs(mapEdges) do
                    if type(edgeKey) == "number" and type(cnt) == "number" and cnt > 0 then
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
            for edgeKey, cnt in pairs(mapEdges) do
                if type(edgeKey) == "number" and type(cnt) == "number" and cnt > 0 then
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
    local out = {}
    for i = 1, #chars do
        local p = chars[i].profile
        local mapEdges = type(p.trails) == "table" and p.trails[mapID] or nil
        if type(mapEdges) == "table" then
            local edgeCount = 0
            for _, cnt in pairs(mapEdges) do
                if type(cnt) == "number" and cnt > 0 then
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
