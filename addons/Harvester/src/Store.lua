local _, ns = ...
---@type string, HarvesterNS

local Store = {}
ns.Store = Store

local Safe = POBCore.Safe

---@type HarvesterDB
Store.DEFAULTS = {
    version = 2,
    nextNodeId = 1,
    showWorldMapPins = true,
    showMinimapPins = true,
    showRouteLines = true,
    syncSuperTrack = true,
    relativeArrows = true,
    shareEnabled = true,
    locked = false,
    arriveYards = 20,
    dedupeYards = 6,
    proximityMode = true,
    showRadiusYards = 300,
    visitRadiusYards = 25,
    visitedCooldownSec = 600,
    hudScale = 1.0,
    farmHudScale = 1.8,
    farmHudAlpha = 0.25,
    farmHudDotAlpha = 0.85,
    farmHudHideTerrain = true,
    visionEnabled = false,
    visionClutter = false,
    visionCallout = true,
    visionSound = true,
    proximityAlert = true,
    proximityAlertYards = 60,
    waypointPoint = "CENTER",
    waypointRelPoint = "CENTER",
    waypointX = 0,
    waypointY = 180,
    nodes = {},
}

---@type HarvesterCharDB
Store.CHAR_DEFAULTS = {
    version = 1,
    filterMode = "auto",
}

local VALID_FILTER_MODES = {
    auto = true,
    all = true,
    mining = true,
    herbalism = true,
    fishing = true,
    treasure = true,
}

local visitedAt = {}

local function nowTimestamp()
    return math.floor(Safe.TryNumber(time) or 0)
end

local function nowSec()
    return Safe.TryNumber(GetTime) or 0
end

function Store.Init()
    if type(HarvesterDB) ~= "table" then
        HarvesterDB = {}
    end
    local db = HarvesterDB
    for k, v in pairs(Store.DEFAULTS) do
        if db[k] == nil then
            if type(v) == "table" then
                db[k] = {}
            else
                db[k] = v
            end
        end
    end
    if type(db.nodes) ~= "table" then
        db.nodes = {}
    end
    if type(db.nextNodeId) ~= "number" or db.nextNodeId < 1 then
        db.nextNodeId = 1
    end
    if (db.version or 1) < 2 then
        if db.dedupeYards == 15 then
            db.dedupeYards = Store.DEFAULTS.dedupeYards
        end
        db.version = 2
    end

    local isNewCharDB = type(HarvesterCharDB) ~= "table" or HarvesterCharDB.version == nil
    if type(HarvesterCharDB) ~= "table" then
        HarvesterCharDB = {}
    end
    local charDB = HarvesterCharDB
    if db.filterMode ~= nil then
        -- One-time migration of legacy account-wide filterMode into the first
        -- character that loads; always clear it from HarvesterDB so a restored
        -- legacy account DB can never shadow HarvesterCharDB or bleed onto alts.
        if isNewCharDB and VALID_FILTER_MODES[db.filterMode] then
            charDB.filterMode = db.filterMode
        end
        db.filterMode = nil
    end
    charDB.version = Store.CHAR_DEFAULTS.version
    if not VALID_FILTER_MODES[charDB.filterMode] then
        charDB.filterMode = Store.CHAR_DEFAULTS.filterMode
    end

    return db
end

function Store.GetDB()
    if type(HarvesterDB) ~= "table" then
        return Store.Init()
    end
    return HarvesterDB
end

function Store.GetCharDB()
    if type(HarvesterCharDB) ~= "table" or HarvesterCharDB.version == nil then
        Store.Init()
    end
    return HarvesterCharDB
end

function Store.GetFilterMode()
    local charDB = Store.GetCharDB()
    if VALID_FILTER_MODES[charDB.filterMode] then
        return charDB.filterMode
    end
    return Store.CHAR_DEFAULTS.filterMode
end

function Store.SetFilterMode(mode)
    if not VALID_FILTER_MODES[mode] then
        return false
    end
    Store.GetCharDB().filterMode = mode
    return true
end

local function isGenericNodeName(name)
    return not name or name == "" or string.find(name, " Node$", 1, false) ~= nil
end

local function recordVariant(node, name, gathered)
    if isGenericNodeName(name) then
        return false
    end
    if type(node.variants) ~= "table" then
        node.variants = {}
        if not isGenericNodeName(node.name) then
            node.variants[node.name] = node.count or 0
        end
    end
    local addedVariant = (node.variants[name] == nil)
    if gathered then
        node.variants[name] = (node.variants[name] or 0) + 1
    elseif addedVariant then
        node.variants[name] = 0
    end
    return addedVariant
end

local function findNearestMatch(list, mapID, x, y, category, maxYards)
    local bestNode = nil
    local bestDist = nil
    for i = 1, #list do
        local existing = list[i]
        if existing.category == category then
            local dist = ns.Util.YardsBetween(mapID, existing.x, existing.y, x, y)
            if dist <= maxYards and (not bestDist or dist < bestDist) then
                bestDist = dist
                bestNode = existing
            end
        end
    end
    return bestNode
end

function Store.RecordNode(mapID, x, y, name, category, icon, opts)
    local db = Store.GetDB()
    local list = db.nodes[mapID]
    if not list then
        list = {}
        db.nodes[mapID] = list
    end

    local gathered = (not opts) or (opts.gathered ~= false)
    local dedupeYards = db.dedupeYards or Store.DEFAULTS.dedupeYards
    local now = nowTimestamp()

    local existing = findNearestMatch(list, mapID, x, y, category, dedupeYards)
    if existing then
        local addedVariant = recordVariant(existing, name, gathered)
        if gathered then
            existing.count = (existing.count or 0) + 1
        elseif existing.count == nil then
            existing.count = 0
        end
        existing.lastSeen = now
        if not isGenericNodeName(name) and (gathered or isGenericNodeName(existing.name)) then
            existing.name = name
        end
        if icon and icon > 0 and (gathered or not existing.icon or existing.icon == 0) then
            existing.icon = icon
        end
        return existing, false, addedVariant
    end

    local id = db.nextNodeId or 1
    db.nextNodeId = id + 1

    local initialCount = gathered and 1 or 0
    local variants = nil
    local addedVariant = false
    if not isGenericNodeName(name) then
        variants = { [name] = initialCount }
        addedVariant = true
    end

    ---@type HarvesterNode
    local node = {
        id = id,
        mapID = mapID,
        x = x,
        y = y,
        name = name,
        category = category,
        icon = icon or ns.Catalog.CATEGORY_ICONS[category] or 136248,
        count = initialCount,
        lastSeen = now,
        variants = variants,
    }
    list[#list + 1] = node
    return node, true, addedVariant
end

---Idempotently merge a shared or imported node without inflating local gather counts or lastSeen.
---Returns node, isNew (true if a new spot or a newly-discovered variant was added).
function Store.MergeSharedNode(mapID, x, y, name, category, icon)
    local db = Store.GetDB()
    local list = db.nodes[mapID]
    if not list then
        list = {}
        db.nodes[mapID] = list
    end

    local dedupeYards = db.dedupeYards or Store.DEFAULTS.dedupeYards
    local existing = findNearestMatch(list, mapID, x, y, category, dedupeYards)
    if existing then
        local addedVariant = false
        if not isGenericNodeName(name) then
            if type(existing.variants) ~= "table" then
                existing.variants = {}
                if not isGenericNodeName(existing.name) then
                    existing.variants[existing.name] = existing.count or 0
                end
            end
            if not existing.variants[name] then
                existing.variants[name] = 0
                addedVariant = true
            end
            if isGenericNodeName(existing.name) then
                existing.name = name
            end
        end
        return existing, addedVariant
    end

    local id = db.nextNodeId or 1
    db.nextNodeId = id + 1

    local variants = nil
    if not isGenericNodeName(name) then
        variants = { [name] = 0 }
    end

    ---@type HarvesterNode
    local node = {
        id = id,
        mapID = mapID,
        x = x,
        y = y,
        name = name,
        category = category,
        icon = icon or ns.Catalog.CATEGORY_ICONS[category] or 136248,
        count = 0,
        lastSeen = nowTimestamp(),
        variants = variants,
    }
    list[#list + 1] = node
    return node, true
end

function Store.GetVariantList(node)
    local out = {}
    if not node then
        return out
    end
    if type(node.variants) == "table" then
        for vName, vCount in pairs(node.variants) do
            out[#out + 1] = { name = vName, count = vCount }
        end
    elseif not isGenericNodeName(node.name) then
        out[1] = { name = node.name, count = node.count or 1 }
    end
    table.sort(out, function(a, b)
        if a.count ~= b.count then
            return a.count > b.count
        end
        return a.name < b.name
    end)
    return out
end

function Store.GetNodesForMap(mapID, filterFn)
    local db = Store.GetDB()
    local list = db.nodes[mapID]
    ---@type HarvesterNode[]
    local out = {}
    if not list then
        return out
    end
    for i = 1, #list do
        local node = list[i]
        if not filterFn or filterFn(node) then
            out[#out + 1] = node
        end
    end
    return out
end

function Store.GetNodeById(mapID, nodeId)
    local db = Store.GetDB()
    local list = db.nodes[mapID]
    if not list then
        return nil
    end
    for i = 1, #list do
        if list[i].id == nodeId then
            return list[i]
        end
    end
    return nil
end

function Store.GetNearestNode(mapID, px, py, filterFn)
    local nodes = Store.GetNodesForMap(mapID, filterFn)
    local bestNode = nil
    local bestDist = nil
    for i = 1, #nodes do
        local n = nodes[i]
        local d = ns.Util.YardsBetween(mapID, px, py, n.x, n.y)
        if not bestDist or d < bestDist then
            bestDist = d
            bestNode = n
        end
    end
    return bestNode, bestDist
end

function Store.ClearMap(mapID)
    local db = Store.GetDB()
    local list = db.nodes[mapID]
    if not list then
        return 0
    end
    local removed = #list
    db.nodes[mapID] = nil
    return removed
end

function Store.DeleteNode(mapID, nodeId)
    local db = Store.GetDB()
    local list = db.nodes[mapID]
    if not list then
        return false
    end
    for i = 1, #list do
        if list[i].id == nodeId then
            table.remove(list, i)
            visitedAt[nodeId] = nil
            if #list == 0 then
                db.nodes[mapID] = nil
            end
            return true
        end
    end
    return false
end

function Store.GetAllNodes(filterFn)
    local db = Store.GetDB()
    ---@type HarvesterNode[]
    local out = {}
    for _, list in pairs(db.nodes) do
        if type(list) == "table" then
            for i = 1, #list do
                local node = list[i]
                if not filterFn or filterFn(node) then
                    out[#out + 1] = node
                end
            end
        end
    end
    return out
end

function Store.MarkVisited(nodeId)
    if nodeId then
        visitedAt[nodeId] = nowSec()
    end
end

function Store.GetVisitedRemainingSec(nodeId)
    local t = visitedAt[nodeId]
    if not t then
        return 0
    end
    local cooldown = Store.GetDB().visitedCooldownSec or 600
    local rem = cooldown - (nowSec() - t)
    if rem <= 0 then
        visitedAt[nodeId] = nil
        return 0
    end
    return rem
end

function Store.IsVisited(nodeId)
    return Store.GetVisitedRemainingSec(nodeId) > 0
end

function Store.ClearVisited()
    for k in pairs(visitedAt) do
        visitedAt[k] = nil
    end
    if ns.Vision and ns.Vision.ResetProximityAlerts then
        ns.Vision.ResetProximityAlerts()
    end
end

---Mark any nodes within visitRadiusYards of the player as visited.
---Returns true if at least one node transitioned to visited.
function Store.CheckProximityVisits(mapID, px, py)
    if Safe.TryBool(UnitIsGhost, "player") == true
        or Safe.TryBool(UnitOnTaxi, "player") == true
        or Safe.TryBool(IsFlying) == true
        or Safe.TryBool(HasFullControl) == false
    then
        return false
    end
    local db = Store.GetDB()
    local list = db.nodes[mapID]
    if not list or not px or not py then
        return false
    end
    local visitRadius = db.visitRadiusYards or 25
    local changed = false
    for i = 1, #list do
        local node = list[i]
        if not Store.IsVisited(node.id) then
            local dist = ns.Util.YardsBetween(mapID, px, py, node.x, node.y)
            if dist <= visitRadius then
                Store.MarkVisited(node.id)
                changed = true
            end
        end
    end
    return changed
end

---Returns true if a node's pin should currently be shown given player position and proximity/visited rules.
function Store.IsNodeVisibleAt(node, playerMapID, px, py)
    local db = Store.GetDB()
    if Store.IsVisited(node.id) then
        return false
    end
    if not db.proximityMode then
        return true
    end
    if not playerMapID or playerMapID ~= node.mapID or not px or not py then
        return false
    end
    local dist = ns.Util.YardsBetween(node.mapID, px, py, node.x, node.y)
    local showRadius = db.showRadiusYards or 300
    local visitRadius = db.visitRadiusYards or 25
    return dist > visitRadius and dist <= showRadius
end

function Store.CountAllNodes()
    local db = Store.GetDB()
    local total = 0
    local zones = 0
    for _, list in pairs(db.nodes) do
        if type(list) == "table" and #list > 0 then
            zones = zones + 1
            total = total + #list
        end
    end
    return total, zones
end

local CAT_CODE = {
    mining = "M",
    herbalism = "H",
    fishing = "F",
    treasure = "T",
}

local CODE_CAT = {
    M = "mining",
    H = "herbalism",
    F = "fishing",
    T = "treasure",
}

---Export all nodes for a map into a compact shareable string: HV1:<mapID>;<cat>,<x10000>,<y10000>,<name>;...
function Store.ExportMap(mapID)
    local nodes = Store.GetNodesForMap(mapID)
    local parts = { "HV1:" .. tostring(mapID) }
    for i = 1, #nodes do
        local n = nodes[i]
        local code = CAT_CODE[n.category] or "M"
        local xi = math.floor(n.x * 10000 + 0.5)
        local yi = math.floor(n.y * 10000 + 0.5)
        local variants = Store.GetVariantList(n)
        if #variants > 0 then
            for v = 1, #variants do
                local safeName = (variants[v].name or ""):gsub("[;,]", " ")
                parts[#parts + 1] = string.format("%s,%d,%d,%s", code, xi, yi, safeName)
            end
        else
            local safeName = (n.name or ""):gsub("[;,]", " ")
            parts[#parts + 1] = string.format("%s,%d,%d,%s", code, xi, yi, safeName)
        end
    end
    return table.concat(parts, ";")
end

---Import a string created by ExportMap. Returns addedCount, mergedCount, errMsg.
function Store.ImportString(payload)
    local text = ns.Util.Trim(payload or "")
    local mapStr, rest = string.match(text, "^HV1:(%d+);?(.*)$")
    local mapID = tonumber(mapStr)
    if not mapID then
        return 0, 0, "Invalid Harvester export string (expected HV1:<mapID>;...)."
    end

    local added = 0
    local merged = 0
    for entry in string.gmatch(rest, "[^;]+") do
        local code, xs, ys, name = string.match(entry, "^([MHFT]),(%d+),(%d+),(.+)$")
        local cat = code and CODE_CAT[code] or nil
        local xi = tonumber(xs)
        local yi = tonumber(ys)
        if cat and xi and yi and xi >= 0 and xi <= 10000 and yi >= 0 and yi <= 10000 then
            local resolvedCat, resolvedName, icon = ns.Catalog.ResolveNode(name, cat)
            local _, isNew = Store.MergeSharedNode(mapID, xi / 10000, yi / 10000, resolvedName, resolvedCat or cat, icon)
            if isNew then
                added = added + 1
            else
                merged = merged + 1
            end
        end
    end

    return added, merged, nil
end
