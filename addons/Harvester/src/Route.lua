local _, ns = ...
---@type string, HarvesterNS

local Route = {}
ns.Route = Route

---@type HarvesterRoute?
local activeRoute = nil
---@type integer?
local requireDepartureNodeId = nil

local function totalLoopYards(mapID, order)
    local count = #order
    if count <= 1 then
        return 0
    end
    local total = 0
    for i = 1, count do
        local a = order[i]
        local b = order[(i % count) + 1]
        total = total + ns.Util.YardsBetween(mapID, a.x, a.y, b.x, b.y)
    end
    return total
end

---Build an optimized closed farming loop using Nearest-Neighbor + 2-opt edge swaps.
function Route.BuildLoop(mapID, nodes, startX, startY)
    if not nodes or #nodes == 0 then
        return nil
    end

    local n = #nodes
    ---@type HarvesterNode[]
    local order = {}

    if n == 1 then
        order[1] = nodes[1]
    else
        -- Pick starting node closest to player (or first node if position unknown).
        local visited = {}
        local firstIdx = 1
        if startX and startY then
            local bestD = nil
            for i = 1, n do
                local d = ns.Util.YardsBetween(mapID, startX, startY, nodes[i].x, nodes[i].y)
                if not bestD or d < bestD then
                    bestD = d
                    firstIdx = i
                end
            end
        end

        visited[firstIdx] = true
        order[1] = nodes[firstIdx]

        -- Nearest-Neighbor greedy construction
        for step = 2, n do
            local prev = order[step - 1]
            local bestIdx = nil
            local bestD = nil
            for i = 1, n do
                if not visited[i] then
                    local d = ns.Util.YardsBetween(mapID, prev.x, prev.y, nodes[i].x, nodes[i].y)
                    if not bestD or d < bestD then
                        bestD = d
                        bestIdx = i
                    end
                end
            end
            if bestIdx then
                visited[bestIdx] = true
                order[step] = nodes[bestIdx]
            end
        end

        -- 2-opt improvement pass (bounded iterations to stay instant even with 100+ nodes)
        if n >= 4 then
            local improved = true
            local passes = 0
            while improved and passes < 25 do
                improved = false
                passes = passes + 1
                for i = 1, n - 2 do
                    local a = order[i]
                    for j = i + 2, n do
                        if not (i == 1 and j == n) then
                            local b = order[i + 1]
                            local c = order[j]
                            local d = order[(j % n) + 1]
                            local curDist = ns.Util.YardsBetween(mapID, a.x, a.y, b.x, b.y)
                                + ns.Util.YardsBetween(mapID, c.x, c.y, d.x, d.y)
                            local newDist = ns.Util.YardsBetween(mapID, a.x, a.y, c.x, c.y)
                                + ns.Util.YardsBetween(mapID, b.x, b.y, d.x, d.y)
                            if newDist + 0.01 < curDist then
                                -- Reverse segment (i + 1) .. j
                                local left = i + 1
                                local right = j
                                while left < right do
                                    order[left], order[right] = order[right], order[left]
                                    left = left + 1
                                    right = right - 1
                                end
                                improved = true
                            end
                        end
                    end
                end
            end
        end
    end

    ---@type integer[]
    local nodeIds = {}
    for i = 1, #order do
        nodeIds[i] = order[i].id
    end

    return {
        mapID = mapID,
        nodeIds = nodeIds,
        currentIndex = 1,
        totalYards = totalLoopYards(mapID, order),
        isSingleTarget = false,
    }
end

function Route.StartRoute(mapID, startX, startY)
    local db = ns.Store.GetDB()
    local profState = ns.Professions.GetState()
    local nodes = ns.Store.GetNodesForMap(mapID, function(node)
        return ns.Professions.ShouldShowCategory(node.category, db, profState)
    end)
    if #nodes == 0 then
        return nil, "No matching nodes recorded in this zone yet. Gather some nodes first."
    end
    activeRoute = Route.BuildLoop(mapID, nodes, startX, startY)
    return activeRoute, nil
end

function Route.SetSingleTarget(node)
    activeRoute = {
        mapID = node.mapID,
        nodeIds = { node.id },
        currentIndex = 1,
        totalYards = 0,
        isSingleTarget = true,
    }
    return activeRoute
end

function Route.IsNodeInRoute(nodeId)
    if not activeRoute or not nodeId then
        return false
    end
    for i = 1, #activeRoute.nodeIds do
        if activeRoute.nodeIds[i] == nodeId then
            return true
        end
    end
    return false
end

---Toggle a node in or out of the active route.
---Checking multiple nodes in the same zone builds an optimized multi-node loop.
---Checking a node in a different zone starts a new route in that zone.
---Unchecking the last node stops the route.
---Returns activeRoute, isIncluded.
function Route.ToggleNode(node, startX, startY)
    if not node then
        return activeRoute, false
    end

    if activeRoute and activeRoute.mapID == node.mapID then
        local remaining = {}
        local found = false
        for i = 1, #activeRoute.nodeIds do
            local id = activeRoute.nodeIds[i]
            if id == node.id then
                found = true
            else
                local existing = ns.Store.GetNodeById(activeRoute.mapID, id)
                if existing then
                    remaining[#remaining + 1] = existing
                end
            end
        end

        if found then
            if #remaining == 0 then
                Route.StopRoute()
                return nil, false
            elseif #remaining == 1 then
                return Route.SetSingleTarget(remaining[1]), false
            else
                activeRoute = Route.BuildLoop(node.mapID, remaining, startX, startY)
                return activeRoute, false
            end
        end

        remaining[#remaining + 1] = node
        if #remaining == 1 then
            return Route.SetSingleTarget(node), true
        end
        activeRoute = Route.BuildLoop(node.mapID, remaining, startX, startY)
        return activeRoute, true
    end

    return Route.SetSingleTarget(node), true
end

function Route.GetActiveRoute()
    return activeRoute
end

function Route.GetCurrentTarget()
    if not activeRoute or #activeRoute.nodeIds == 0 then
        return nil, nil, nil
    end
    -- Prune any deleted node IDs so the route advances cleanly instead of stalling.
    while #activeRoute.nodeIds > 0 do
        local count = #activeRoute.nodeIds
        local idx = activeRoute.currentIndex
        if idx < 1 or idx > count then
            idx = 1
            activeRoute.currentIndex = 1
        end
        local nodeId = activeRoute.nodeIds[idx]
        local node = ns.Store.GetNodeById(activeRoute.mapID, nodeId)
        if node then
            return node, idx, count
        end
        table.remove(activeRoute.nodeIds, idx)
        if activeRoute.currentIndex > #activeRoute.nodeIds then
            activeRoute.currentIndex = 1
        end
    end
    Route.StopRoute()
    return nil, nil, nil
end

function Route.NextWaypoint()
    if not activeRoute or #activeRoute.nodeIds == 0 then
        return nil
    end
    local count = #activeRoute.nodeIds
    activeRoute.currentIndex = (activeRoute.currentIndex % count) + 1
    local node = Route.GetCurrentTarget()
    return node
end

function Route.PrevWaypoint()
    if not activeRoute or #activeRoute.nodeIds == 0 then
        return nil
    end
    local count = #activeRoute.nodeIds
    activeRoute.currentIndex = ((activeRoute.currentIndex - 2) % count) + 1
    local node = Route.GetCurrentTarget()
    return node
end

function Route.StopRoute()
    activeRoute = nil
    requireDepartureNodeId = nil
    if ns.WaypointHUD and ns.WaypointHUD.ClearSuperTrack then
        ns.WaypointHUD.ClearSuperTrack()
    end
end

---Check if player reached the current waypoint; if so, advance (or finish single-target).
---Returns true if the active target changed.
function Route.UpdateProgress(mapID, px, py)
    if not activeRoute or activeRoute.mapID ~= mapID then
        return false
    end
    local target = Route.GetCurrentTarget()
    if not target then
        Route.StopRoute()
        return true
    end
    local db = ns.Store.GetDB()
    local arriveYards = db.arriveYards or 20
    local dist = ns.Util.YardsBetween(mapID, px, py, target.x, target.y)
    if requireDepartureNodeId == target.id then
        if dist > arriveYards then
            requireDepartureNodeId = nil
        end
        return false
    end
    if dist <= arriveYards then
        ns.Store.MarkVisited(target.id)
        if activeRoute.isSingleTarget or #activeRoute.nodeIds <= 1 then
            Route.StopRoute()
            return true
        end
        local nextTarget = Route.NextWaypoint()
        if nextTarget then
            local nextDist = ns.Util.YardsBetween(mapID, px, py, nextTarget.x, nextTarget.y)
            if nextDist <= arriveYards then
                requireDepartureNodeId = nextTarget.id
            end
        end
        return true
    end
    return false
end
