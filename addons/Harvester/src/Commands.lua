local _, ns = ...
---@type string, HarvesterNS

local Commands = {}
ns.Commands = Commands

local Safe = POBCore.Safe

local VALID_FILTERS = {
    auto = true,
    all = true,
    mining = true,
    herbalism = true,
    fishing = true,
    treasure = true,
}

local function getPlayerMapAndPos()
    local rawMapID = Safe.TryNumber(C_Map and C_Map.GetBestMapForUnit, "player")
    if not rawMapID then
        return nil, nil, nil
    end
    local mapID = math.floor(rawMapID)
    local okPos, pos = Safe.TryCall(C_Map and C_Map.GetPlayerMapPosition, mapID, "player")
    if not okPos or type(pos) ~= "table" then
        return mapID, nil, nil
    end
    local okXY, x, y = Safe.TryCall(pos.GetXY, pos)
    if not okXY then
        return mapID, nil, nil
    end
    return mapID, x, y
end

local function printHelp()
    ns.Util.Print("Commands (/hv or /harvester):")
    ns.Util.Print("  /hv — Toggle the Harvester node browser window")
    ns.Util.Print("  /hv settings — Open Harvester in Options -> AddOns")
    ns.Util.Print("  /hv status — Show active professions, zone node counts, and route status")
    ns.Util.Print("  /hv route [next|prev|stop] — Start/stop an optimized farming loop in this zone")
    ns.Util.Print("  /hv nearest — Point the waypoint HUD to the nearest known node")
    ns.Util.Print("  /hv hud — Toggle the centered FarmHUD minimap overlay")
    ns.Util.Print("  /hv vision [on|off|clutter|callout|sound|alert [on|off|<yards>]] — Toggle Gather Vision highlights and alerts")
    ns.Util.Print("  /hv filter <auto|all|mining|herbalism|fishing|treasure> — Set node filter")
    ns.Util.Print("  /hv pins — Toggle World Map & Minimap pins")
    ns.Util.Print("  /hv proximity [on|off|<yards>] — Only show nearby unvisited pins (default 300 yd)")
    ns.Util.Print("  /hv track — Enable any missing gathering trackings (Find Minerals/Herbs/Fish)")
    ns.Util.Print("  /hv supertrack — Toggle syncing active waypoint to Blizzard 3D pin")
    ns.Util.Print("  /hv lock | unlock — Lock/unlock dragging the on-screen waypoint HUD")
    ns.Util.Print("  /hv share [guild|party|raid|<player>|on|off] — Share zone nodes with other Harvester users")
    ns.Util.Print("  /hv export | /hv import <string> — Copy/paste recorded nodes for this zone")
    ns.Util.Print("  /hv clear [visited] — Clear zone nodes or reset visited cooldowns")
end

local function printStatus()
    local db = ns.Store.GetDB()
    local prof = ns.Professions.GetState()
    local profParts = {}
    if prof.mining then
        profParts[#profParts + 1] = "Mining (" .. tostring(prof.mining) .. ")"
    end
    if prof.herbalism then
        profParts[#profParts + 1] = "Herbalism (" .. tostring(prof.herbalism) .. ")"
    end
    if prof.fishing then
        profParts[#profParts + 1] = "Fishing (" .. tostring(prof.fishing) .. ")"
    end
    local profStr = #profParts > 0 and table.concat(profParts, ", ") or "None detected"

    local totalNodes, totalZones = ns.Store.CountAllNodes()
    local mapID = getPlayerMapAndPos()
    local zoneCount = mapID and #ns.Store.GetNodesForMap(mapID) or 0
    local route = ns.Route.GetActiveRoute()
    local routeStr = route and string.format("Active (%d/%d)", route.currentIndex, #route.nodeIds) or "Inactive"

    local visionStr = (ns.Vision and ns.Vision.IsEnabled()) and "On" or "Off"
    ns.Util.Print(string.format("Professions: %s | Filter: %s | Vision: %s", profStr, ns.Store.GetFilterMode(), visionStr))
    ns.Util.Print(string.format("Nodes: %d in this zone (%d total across %d zones) | Route: %s", zoneCount, totalNodes, totalZones, routeStr))
end

function Commands.Handle(msg)
    local trimmed = ns.Util.Trim(msg or "")
    local cmd, rest = string.match(trimmed, "^(%S+)%s*(.*)$")
    cmd = cmd and string.lower(cmd) or "ui"
    rest = ns.Util.Trim(rest or "")

    local db = ns.Store.GetDB()

    if cmd == "ui" or cmd == "show" or cmd == "open" or cmd == "window" then
        ns.UI.Toggle()
    elseif cmd == "settings" or cmd == "options" or cmd == "config" then
        if ns.SettingsUI then
            ns.SettingsUI.Open()
        end
    elseif cmd == "help" or cmd == "?" then
        printHelp()
    elseif cmd == "status" then
        printStatus()
    elseif cmd == "route" then
        local sub = string.lower(rest)
        if sub == "stop" or sub == "off" then
            ns.Route.StopRoute()
            ns.Util.Print("Farming route stopped.")
            if ns.RefreshAll then
                ns.RefreshAll()
            end
        elseif sub == "next" then
            local node = ns.Route.NextWaypoint()
            if node then
                ns.Util.Print("Next waypoint: " .. node.name)
            end
            if ns.RefreshAll then
                ns.RefreshAll()
            end
        elseif sub == "prev" then
            local node = ns.Route.PrevWaypoint()
            if node then
                ns.Util.Print("Previous waypoint: " .. node.name)
            end
            if ns.RefreshAll then
                ns.RefreshAll()
            end
        else
            if ns.Route.GetActiveRoute() and sub == "" then
                ns.Route.StopRoute()
                ns.Util.Print("Farming route stopped.")
            else
                local mapID, px, py = getPlayerMapAndPos()
                if not mapID then
                    ns.Util.Print("Cannot start route: current map unavailable.")
                    return
                end
                local route, err = ns.Route.StartRoute(mapID, px, py)
                if route then
                    ns.Util.Print(string.format("Started farming loop: %d node(s), ~%s total.", #route.nodeIds, ns.Util.FormatYards(route.totalYards)))
                else
                    ns.Util.Print(err or "No nodes available for a route.")
                end
            end
            if ns.RefreshAll then
                ns.RefreshAll()
            end
        end
    elseif cmd == "nearest" then
        local mapID, px, py = getPlayerMapAndPos()
        if not mapID or not px or not py then
            ns.Util.Print("Current position unavailable.")
            return
        end
        local prof = ns.Professions.GetState()
        local node, dist = ns.Store.GetNearestNode(mapID, px, py, function(n)
            return ns.Professions.ShouldShowCategory(n.category, db, prof)
        end)
        if node then
            ns.Route.SetSingleTarget(node)
            ns.Util.Print(string.format("Waypoint set to nearest node: %s (%s).", node.name, ns.Util.FormatYards(dist or 0)))
            if ns.RefreshAll then
                ns.RefreshAll()
            end
        else
            ns.Util.Print("No matching nodes recorded in this zone yet.")
        end
    elseif cmd == "hud" then
        local isOn = ns.FarmHUD.Toggle()
        ns.Util.Print("FarmHUD " .. (isOn and "enabled." or "disabled."))
        if ns.UI and ns.UI.Refresh then
            ns.UI.Refresh()
        end
    elseif cmd == "vision" then
        local sub, subArg = string.match(string.lower(rest), "^(%S+)%s*(.*)$")
        sub = sub or ""
        subArg = ns.Util.Trim(subArg or "")
        if sub == "on" then
            ns.Vision.Enable()
            ns.Util.Print("Gather Vision enabled (icons, outlines, and callouts active).")
        elseif sub == "off" then
            ns.Vision.Disable()
            ns.Util.Print("Gather Vision disabled (settings restored).")
        elseif sub == "clutter" then
            local clutterOn = ns.Vision.SetClutter(not db.visionClutter)
            ns.Util.Print("Gather Vision ground clutter reduction " .. (clutterOn and "enabled." or "disabled."))
        elseif sub == "callout" then
            db.visionCallout = (db.visionCallout == false)
            if not db.visionCallout then
                ns.Vision.HideCallout()
            end
            ns.Util.Print("Gather Vision on-screen node callouts " .. (db.visionCallout and "enabled." or "disabled."))
        elseif sub == "sound" then
            db.visionSound = (db.visionSound == false)
            ns.Util.Print("Gather Vision node chime " .. (db.visionSound and "enabled." or "disabled."))
        elseif sub == "alert" then
            local yards = tonumber(subArg)
            if yards and yards >= 20 then
                db.proximityAlert = true
                db.proximityAlertYards = math.min(150, math.floor(yards))
                ns.Util.Print(string.format("Known-spot proximity alerts enabled within %d yd.", db.proximityAlertYards))
            elseif subArg == "on" then
                db.proximityAlert = true
                ns.Util.Print(string.format("Known-spot proximity alerts enabled (%d yd range).", db.proximityAlertYards or 60))
            elseif subArg == "off" then
                db.proximityAlert = false
                ns.Vision.Refresh()
                ns.Util.Print("Known-spot proximity alerts disabled.")
            else
                db.proximityAlert = (db.proximityAlert == false)
                ns.Vision.Refresh()
                ns.Util.Print("Known-spot proximity alerts " .. (db.proximityAlert and string.format("enabled (%d yd range).", db.proximityAlertYards or 60) or "disabled."))
            end
        else
            local isOn = ns.Vision.Toggle()
            ns.Util.Print("Gather Vision " .. (isOn and "enabled (icons, outlines, and callouts active)." or "disabled (settings restored)."))
        end
        if ns.UI and ns.UI.Refresh then
            ns.UI.Refresh()
        end
        if ns.SettingsUI and ns.SettingsUI.Refresh then
            ns.SettingsUI.Refresh()
        end
    elseif cmd == "filter" then
        local mode = string.lower(rest)
        if VALID_FILTERS[mode] then
            ns.Store.SetFilterMode(mode)
            ns.Util.Print("Node filter set to: " .. mode)
            if ns.RefreshAll then
                ns.RefreshAll()
            end
        else
            ns.Util.Print("Usage: /hv filter <auto|all|mining|herbalism|fishing|treasure> (current: " .. ns.Store.GetFilterMode() .. ")")
        end
    elseif cmd == "pins" then
        local nextVal = not db.showWorldMapPins
        db.showWorldMapPins = nextVal
        db.showMinimapPins = nextVal
        ns.Util.Print("Map & Minimap pins " .. (nextVal and "shown." or "hidden."))
        if ns.RefreshAll then
            ns.RefreshAll()
        end
    elseif cmd == "proximity" then
        local sub, subArg = string.match(string.lower(rest), "^(%S+)%s*(.*)$")
        sub = sub or ""
        subArg = ns.Util.Trim(subArg or "")
        if sub == "alert" then
            local yards = tonumber(subArg)
            if yards and yards >= 20 then
                db.proximityAlert = true
                db.proximityAlertYards = math.min(150, math.floor(yards))
                ns.Util.Print(string.format("Known-spot proximity alerts enabled within %d yd.", db.proximityAlertYards))
            elseif subArg == "on" then
                db.proximityAlert = true
                ns.Util.Print(string.format("Known-spot proximity alerts enabled (%d yd range).", db.proximityAlertYards or 60))
            elseif subArg == "off" then
                db.proximityAlert = false
                if ns.Vision and ns.Vision.Refresh then
                    ns.Vision.Refresh()
                end
                ns.Util.Print("Known-spot proximity alerts disabled.")
            else
                db.proximityAlert = (db.proximityAlert == false)
                if ns.Vision and ns.Vision.Refresh then
                    ns.Vision.Refresh()
                end
                ns.Util.Print("Known-spot proximity alerts " .. (db.proximityAlert and string.format("enabled (%d yd range).", db.proximityAlertYards or 60) or "disabled."))
            end
            if ns.RefreshAll then
                ns.RefreshAll()
            end
            return
        end
        local arg = string.lower(rest)
        local yards = tonumber(arg)
        if yards and yards >= 30 then
            db.proximityMode = true
            db.showRadiusYards = math.floor(yards)
            ns.Util.Print(string.format("Proximity pins enabled within %d yd (hides once visited within %d yd).", db.showRadiusYards, db.visitRadiusYards or 25))
        elseif arg == "on" then
            db.proximityMode = true
            ns.Util.Print(string.format("Proximity pins enabled (%d yd radius).", db.showRadiusYards or 300))
        elseif arg == "off" then
            db.proximityMode = false
            ns.Util.Print("Proximity pins disabled (showing all unvisited pins on the map).")
        else
            db.proximityMode = not db.proximityMode
            ns.Util.Print("Proximity pins " .. (db.proximityMode and string.format("enabled (%d yd radius).", db.showRadiusYards or 300) or "disabled."))
        end
        if ns.RefreshAll then
            ns.RefreshAll()
        end
    elseif cmd == "track" then
        local count = ns.Professions.EnableAllMissing()
        if count > 0 then
            ns.Util.Print(string.format("Enabled %d missing gathering tracking filter(s).", count))
        else
            ns.Util.Print("All gathering trackings for your active professions are already on.")
        end
    elseif cmd == "supertrack" then
        db.syncSuperTrack = not db.syncSuperTrack
        if not db.syncSuperTrack then
            ns.WaypointHUD.ClearSuperTrack()
        else
            ns.WaypointHUD.Refresh()
        end
        ns.Util.Print("Blizzard 3D waypoint pin sync " .. (db.syncSuperTrack and "enabled." or "disabled."))
    elseif cmd == "lock" then
        db.locked = true
        ns.WaypointHUD.SetLocked(true)
        ns.Util.Print("Waypoint HUD locked.")
    elseif cmd == "unlock" then
        db.locked = false
        ns.WaypointHUD.SetLocked(false)
        ns.Util.Print("Waypoint HUD unlocked (drag to reposition).")
    elseif cmd == "share" then
        local arg = string.lower(rest)
        if arg == "on" then
            db.shareEnabled = true
            ns.Util.Print("Live node sharing enabled.")
            return
        elseif arg == "off" then
            db.shareEnabled = false
            ns.Util.Print("Live node sharing disabled.")
            return
        end

        local mapID = getPlayerMapAndPos()
        if not mapID then
            ns.Util.Print("Current map unavailable.")
            return
        end

        local channel = nil
        local target = nil
        if arg == "" or arg == "guild" then
            if Safe.TryBool(IsInGuild) then
                channel = "GUILD"
            elseif Safe.TryBool(IsInRaid) then
                channel = "RAID"
            elseif Safe.TryBool(IsInGroup) then
                channel = "PARTY"
            else
                ns.Util.Print("Join a guild or party, or specify a player name: /hv share <PlayerName>")
                return
            end
        elseif arg == "party" then
            channel = "PARTY"
        elseif arg == "raid" then
            channel = "RAID"
        elseif arg == "instance" then
            channel = "INSTANCE_CHAT"
        else
            channel = "WHISPER"
            target = rest
        end

        local count, err = ns.Share.ShareMap(mapID, channel, target)
        if err then
            ns.Util.Print(err)
        else
            local dest = target and ("to " .. target) or ("to " .. string.lower(channel))
            ns.Util.Print(string.format("Shared %d node(s) in %s %s.", count, ns.UI.GetZoneName(mapID), dest))
        end
    elseif cmd == "export" then
        local mapID = getPlayerMapAndPos()
        if not mapID then
            ns.Util.Print("Current map unavailable.")
            return
        end
        local str = ns.Store.ExportMap(mapID)
        ns.Util.Print("Export string: " .. str)
    elseif cmd == "import" then
        if rest == "" then
            ns.Util.Print("Usage: /hv import <HV1:...>")
            return
        end
        local added, merged, err = ns.Store.ImportString(rest)
        if err then
            ns.Util.Print(err)
        else
            ns.Util.Print(string.format("Imported %d new node(s) (%d merged).", added, merged))
            if ns.RefreshAll then
                ns.RefreshAll()
            end
        end
    elseif cmd == "clear" then
        local sub = string.lower(rest)
        if sub == "visited" then
            ns.Store.ClearVisited()
            ns.Util.Print("Cleared visited node cooldowns.")
            if ns.RefreshAll then
                ns.RefreshAll()
            end
            return
        end
        local mapID = getPlayerMapAndPos()
        if not mapID then
            ns.Util.Print("Current map unavailable.")
            return
        end
        local removed = ns.Store.ClearMap(mapID)
        ns.Route.StopRoute()
        ns.Util.Print(string.format("Cleared %d node(s) from this zone.", removed))
        if ns.RefreshAll then
            ns.RefreshAll()
        end
    else
        ns.Util.Print("Unknown subcommand '" .. cmd .. "'. Type /hv help for usage.")
    end
end

function Commands.Register()
    _G["SLASH_HARVESTER1"] = "/harvester"
    _G["SLASH_HARVESTER2"] = "/hv"
    SlashCmdList["HARVESTER"] = function(msg)
        Commands.Handle(msg)
    end
end
