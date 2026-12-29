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

Trails.GRID_SIZE = GRID_SIZE
Trails.GRID_STRIDE = GRID_STRIDE
Trails.EDGE_SHIFT = EDGE_SHIFT

---@type table<integer, ScrivenerTrailPoint[][]>
local sessionTrails = {}
---@type table<integer, integer>
local sessionPointCounts = {}

local lastState = {
    mapID = nil,
    x = nil,
    y = nil,
    gx = nil,
    gy = nil,
    sampleAt = nil,
    activeSegment = nil,
}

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

---@return ScrivenerTravelMode
local function getCurrentTravelMode()
    if safeBool(UnitOnTaxi, "player") then
        return "taxi"
    end
    if safeBool(UnitIsDeadOrGhost, "player") then
        return "ghost"
    end
    if safeBool(IsSwimming) then
        return "swim"
    end
    if safeBool(IsMounted) then
        return "mounted"
    end
    return "foot"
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
local function recordDesireEdge(mapID, gx1, gy1, gx2, gy2)
    if gx1 == gx2 and gy1 == gy2 then
        return
    end
    local manhattan = math.abs(gx2 - gx1) + math.abs(gy2 - gy1)
    if manhattan > MAX_GRID_STEP then
        return
    end
    local profile = ns.Store.GetCharacterProfile()
    if type(profile.trails) ~= "table" then
        profile.trails = {}
    end
    local mapEdges = profile.trails[mapID]
    if type(mapEdges) ~= "table" then
        mapEdges = {}
        profile.trails[mapID] = mapEdges
    end
    local edgeKey = Trails.EncodeEdge(gx1, gy1, gx2, gy2)
    local existing = mapEdges[edgeKey]
    if existing == nil then
        pruneEdgesIfNeeded(mapEdges)
        mapEdges[edgeKey] = 1
    else
        mapEdges[edgeKey] = existing + 1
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
    seg[#seg + 1] = {
        x = round4(x),
        y = round4(y),
        mode = mode,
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
    lastState.sampleAt = nil
    lastState.activeSegment = nil
end

function Trails.ResetSession()
    sessionTrails = {}
    sessionPointCounts = {}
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
    if mapID then
        profile.trails[mapID] = nil
    else
        profile.trails = {}
    end
    if ns.MapOverlay and ns.MapOverlay.Refresh then
        ns.MapOverlay.Refresh()
    end
end

function Trails.Init()
    Trails.BreakSegment()
end

---@param nowOverride? number
---@return boolean recorded
function Trails.Sample(nowOverride)
    local settings = ns.Store.GetSettings()
    local mode = getCurrentTravelMode()
    if mode == "taxi" and not settings.includeTaxiTrails then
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

    -- First point after login, zone change, teleport, or flight path
    if lastState.mapID ~= mapID or lastState.x == nil or lastState.y == nil then
        lastState.mapID = mapID
        lastState.x = x
        lastState.y = y
        lastState.gx = gx
        lastState.gy = gy
        lastState.sampleAt = now
        lastState.activeSegment = nil
        appendSessionPoint(mapID, x, y, mode, true)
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
        lastState.sampleAt = now
        lastState.activeSegment = nil
        appendSessionPoint(mapID, x, y, mode, true)
        return true
    end

    -- Update timestamp even if standing still so a brief AFK doesn't split the trail unnecessarily
    -- (if truly idle > MAX_GAP_SECONDS, the next move will still check against sampleAt)
    if distSq < MIN_STEP_DIST_SQ then
        lastState.sampleAt = now
        return false
    end

    -- Record quantized desire-path edge if we crossed into a new grid cell
    if lastState.gx ~= nil and lastState.gy ~= nil and (gx ~= lastState.gx or gy ~= lastState.gy) then
        recordDesireEdge(mapID, lastState.gx, lastState.gy, gx, gy)
        lastState.gx = gx
        lastState.gy = gy
    end

    lastState.x = x
    lastState.y = y
    lastState.sampleAt = now
    appendSessionPoint(mapID, x, y, mode, false)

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
---@return ScrivenerDesireEdge[] edges, integer maxCount
function Trails.GetDesireEdges(mapID, scope)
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
            local trails = p.trails
            local mapEdges = type(trails) == "table" and trails[mapID] or nil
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
        local mapEdges = type(profile.trails) == "table" and profile.trails[mapID] or nil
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
                    name = p.name or chars[i].key,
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
        return a.name < b.name
    end)
    return out
end

---@param scope ScrivenerScope
---@return integer[]
function Trails.GetAllDesireMapIDs(scope)
    if scope == "session" then
        return {}
    end
    local seen = {}
    local out = {}
    if scope == "account" then
        local chars = ns.Store.GetAllCharacters()
        for i = 1, #chars do
            local trails = chars[i].profile.trails
            if type(trails) == "table" then
                for mapID, mapEdges in pairs(trails) do
                    if type(mapID) == "number" and type(mapEdges) == "table" and not seen[mapID] and next(mapEdges) ~= nil then
                        seen[mapID] = true
                        out[#out + 1] = mapID
                    end
                end
            end
        end
    else
        local profile = ns.Store.GetCharacterProfile()
        if type(profile.trails) == "table" then
            for mapID, mapEdges in pairs(profile.trails) do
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
