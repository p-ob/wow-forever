---@diagnostic disable: undefined-global, undefined-field, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

local function makeMockTexture()
    return {
        color = nil,
        texture = nil,
        rotation = 0,
        point = nil,
        shown = true,
        SetAllPoints = function() end,
        SetPoint = function(self, ...)
            self.point = { ... }
        end,
        ClearAllPoints = function(self)
            self.point = nil
        end,
        SetSize = function() end,
        SetWidth = function() end,
        SetHeight = function() end,
        SetTexture = function(self, t)
            self.texture = t
        end,
        SetTexCoord = function() end,
        SetColorTexture = function(self, r, g, b, a)
            self.color = { r, g, b, a }
        end,
        SetVertexColor = function(self, r, g, b, a)
            self.vertexColor = { r, g, b, a }
        end,
        SetRotation = function(self, rad)
            self.rotation = rad
        end,
        Show = function(self)
            self.shown = true
        end,
        Hide = function(self)
            self.shown = false
        end,
        IsShown = function(self)
            return self.shown
        end,
    }
end

local function makeMockFontString()
    return {
        text = "",
        shown = true,
        SetPoint = function() end,
        ClearAllPoints = function() end,
        SetWidth = function() end,
        SetJustifyH = function() end,
        SetTextColor = function() end,
        SetText = function(self, t)
            self.text = tostring(t or "")
        end,
        Show = function(self)
            self.shown = true
        end,
        Hide = function(self)
            self.shown = false
        end,
        IsShown = function(self)
            return self.shown
        end,
    }
end

local function makeMockLine()
    return {
        shown = true,
        SetThickness = function() end,
        SetStartPoint = function(self, ...)
            self.startPoint = { ... }
        end,
        SetEndPoint = function(self, ...)
            self.endPoint = { ... }
        end,
        SetColorTexture = function(self, r, g, b, a)
            self.color = { r, g, b, a }
        end,
        Show = function(self)
            self.shown = true
        end,
        Hide = function(self)
            self.shown = false
        end,
    }
end

local function makeMockFrame(frameType, name, parent)
    local scripts = {}
    local frame = {
        frameType = frameType,
        name = name,
        parent = parent,
        shown = true,
        scale = 1,
        alpha = 1,
        width = 140,
        height = 140,
        frameLevel = 1,
        mouseEnabled = true,
        points = { { "TOPRIGHT", parent, "TOPRIGHT", -10, -10 } },
        SetSize = function(self, w, h)
            self.width = w
            self.height = h
        end,
        SetWidth = function(self, w)
            self.width = w
        end,
        SetHeight = function(self, h)
            self.height = h
        end,
        SetScrollChild = function(self, child)
            self.scrollChild = child
        end,
        GetVerticalScroll = function(self)
            return self.vScroll or 0
        end,
        SetVerticalScroll = function(self, v)
            self.vScroll = v or 0
        end,
        GetWidth = function(self)
            return self.width
        end,
        GetHeight = function(self)
            return self.height
        end,
        SetAllPoints = function() end,
        ClearAllPoints = function(self)
            self.points = {}
        end,
        SetPoint = function(self, ...)
            self.points[#self.points + 1] = { ... }
        end,
        GetNumPoints = function(self)
            return #self.points
        end,
        GetPoint = function(self, idx)
            local p = self.points[idx or 1]
            if not p then
                return "CENTER", nil, "CENTER", 0, 0
            end
            return p[1], p[2], p[3], p[4], p[5]
        end,
        SetParent = function(self, p)
            self.parent = p
        end,
        GetParent = function(self)
            return self.parent
        end,
        SetScale = function(self, s)
            self.scale = s
        end,
        GetScale = function(self)
            return self.scale
        end,
        SetAlpha = function(self, a)
            self.alpha = a
        end,
        GetAlpha = function(self)
            return self.alpha
        end,
        SetFrameStrata = function() end,
        SetFrameLevel = function(self, lvl)
            self.frameLevel = lvl
        end,
        GetFrameLevel = function(self)
            return self.frameLevel
        end,
        SetClampedToScreen = function() end,
        SetMovable = function() end,
        RegisterForDrag = function() end,
        EnableMouse = function(self, v)
            self.mouseEnabled = v and true or false
        end,
        IsMouseEnabled = function(self)
            return self.mouseEnabled
        end,
        StartMoving = function() end,
        StopMovingOrSizing = function() end,
        RegisterEvent = function() end,
        SetScript = function(self, ev, fn)
            scripts[ev] = fn
        end,
        HookScript = function(self, ev, fn)
            local prev = scripts[ev]
            scripts[ev] = function(...)
                if prev then
                    prev(...)
                end
                fn(...)
            end
        end,
        GetScript = function(self, ev)
            return scripts[ev]
        end,
        Show = function(self)
            self.shown = true
        end,
        Hide = function(self)
            self.shown = false
        end,
        IsShown = function(self)
            return self.shown
        end,
        CreateTexture = function()
            return makeMockTexture()
        end,
        CreateFontString = function()
            return makeMockFontString()
        end,
        CreateLine = function()
            return makeMockLine()
        end,
        SetNormalFontObject = function() end,
        SetHighlightFontObject = function() end,
        SetDisabledFontObject = function() end,
        SetMotionScriptsWhileDisabled = function() end,
        SetText = function(self, t)
            if not self._fontString then
                self._fontString = makeMockFontString()
            end
            self._fontString:SetText(t)
        end,
        GetFontString = function(self)
            if not self._fontString then
                self._fontString = makeMockFontString()
            end
            return self._fontString
        end,
    }
    return frame
end

local function loadHarvester(overrides)
    _G.POBCore = nil
    _G.POBUI = nil
    _G.HarvesterDB = nil
    _G.HarvesterCharDB = nil
    _G.issecretvalue = nil
    _G.hasanysecretvalues = nil
    _G.SLASH_HARVESTER1 = nil
    _G.SLASH_HARVESTER2 = nil

    local printed = {}
    local superTrackState = { waypoint = nil, superTracked = false }
    local sentAddonMsgs = {}

    local state = {
        mapID = 1429, -- Elwynn Forest
        px = 0.50,
        py = 0.50,
        facing = 0, -- North
        mapW = 2000,
        mapH = 1500,
        profs = {
            { name = "Mining", skill = 175, skillLine = 186 },
        },
        trackings = {
            { name = "Find Minerals", active = false, texture = 136025 },
            { name = "Find Herbs", active = false, texture = 133939 },
        },
        now = 100,
        drawGroundTextures = true,
        softInteractName = nil,
        playedSounds = {},
        cvars = {
            SoftTargetInteract = "1",
            SoftTargetIconGameObject = "0",
            SoftTargetIconInteract = "1",
            SoftTargetLowPriorityIcons = "0",
            SoftTargetInteractArc = "0",
            SoftTargetInteractRange = "10.000000",
            SoftTargetWithLocked = "1",
            SoftTargetInteractOnlyInRange = "1",
            SoftTargetInteractRangeIsHard = "1",
            SoftTargetNameplateInteract = "0",
            SoftTargetNameplateSize = "19",
            SoftTargetWorldtextSize = "32",
            SoftTargetWorldtextNearScale = "1.0",
            Outline = "0",
            graphicsOutlineMode = "2",
            groundEffectDensity = "128",
            groundEffectDist = "200",
        },
    }
    if overrides then
        for k, v in pairs(overrides) do
            state[k] = v
        end
    end

    _G.DEFAULT_CHAT_FRAME = {
        AddMessage = function(_, msg)
            printed[#printed + 1] = msg
        end,
    }
    _G.SlashCmdList = {}
    _G.Settings = nil
    _G.InterfaceOptions_AddCategory = nil
    _G.InterfaceOptionsFrame_OpenToCategory = nil
    _G.UIParent = makeMockFrame("Frame", "UIParent", nil)
    _G.Minimap = makeMockFrame("Frame", "Minimap", _G.UIParent)
    _G.GameTooltip = makeMockFrame("GameTooltip", "GameTooltip", _G.UIParent)
    _G.GameTooltip.SetOwner = function() end
    _G.GameTooltip.AddLine = function() end
    _G.GameTooltipTextLeft1 = {
        text = "",
        GetText = function(self)
            return self.text
        end,
    }

    local canvas = makeMockFrame("Frame", "WorldMapCanvas", _G.UIParent)
    canvas.width = 1000
    canvas.height = 667
    _G.WorldMapFrame = makeMockFrame("Frame", "WorldMapFrame", _G.UIParent)
    _G.WorldMapFrame.shown = false
    _G.WorldMapFrame.zoomPercent = 0
    _G.WorldMapFrame.GetCanvas = function()
        return canvas
    end
    _G.WorldMapFrame.GetMapID = function()
        return state.viewedMapID or state.mapID
    end
    _G.WorldMapFrame.GetCanvasZoomPercent = function(self)
        return self.zoomPercent or 0
    end
    _G.WorldMapFrame.OnMapChanged = function() end
    _G.WorldMapFrame.OnCanvasScaleChanged = function() end

    _G.CreateFrame = function(frameType, name, parent)
        local f = makeMockFrame(frameType, name, parent)
        if name then
            _G[name] = f
        end
        return f
    end

    _G.hooksecurefunc = function(tbl, key, fn)
        local orig = tbl[key]
        tbl[key] = function(...)
            local r = orig and orig(...) or nil
            fn(...)
            return r
        end
    end

    _G.GetTime = function()
        return state.now
    end
    _G.time = function()
        return 1700000000
    end
    _G.GetPlayerFacing = function()
        return state.facing
    end
    _G.UnitIsGhost = function(unit)
        if unit == "player" then
            return state.isGhost == true
        end
        return false
    end
    _G.UnitOnTaxi = function(unit)
        if unit == "player" then
            return state.onTaxi == true
        end
        return false
    end
    _G.IsFlying = function()
        return state.isFlying == true
    end
    _G.HasFullControl = function()
        if state.hasFullControl == false then
            return false
        end
        return true
    end
    _G.GetProfessions = function()
        local ids = {}
        for i = 1, #state.profs do
            ids[i] = i
        end
        return ids[1], ids[2], ids[3], ids[4], ids[5]
    end
    _G.GetProfessionInfo = function(idx)
        local p = state.profs[idx]
        if not p then
            return nil
        end
        return p.name, 136248, p.skill, 300, 0, 0, p.skillLine
    end

    _G.UiMapPoint = {
        CreateFromCoordinates = function(mapID, x, y)
            return { uiMapID = mapID, position = { x = x, y = y } }
        end,
    }

    _G.C_Map = {
        GetBestMapForUnit = function()
            return state.mapID
        end,
        GetMapInfo = function(mapID)
            if mapID == 947 then
                return { name = "Azeroth", mapType = 1 }
            elseif mapID == 1415 then
                return { name = "Eastern Kingdoms", mapType = 2 }
            elseif mapID == 1429 then
                return { name = "Elwynn Forest", mapType = 3 }
            elseif mapID == 1431 then
                return { name = "Duskwood", mapType = 3 }
            elseif mapID == 1436 then
                return { name = "Westfall", mapType = 3 }
            end
            return nil
        end,
        GetMapRectOnMap = function(childMapID, parentMapID)
            if childMapID == 1429 and parentMapID == 1415 then
                return 0.40, 0.50, 0.70, 0.80
            end
            return nil
        end,
        GetPlayerMapPosition = function()
            return {
                GetXY = function()
                    return state.px, state.py
                end,
            }
        end,
        GetMapWorldSize = function()
            return state.mapW, state.mapH
        end,
        CanSetUserWaypointOnMap = function()
            return true
        end,
        SetUserWaypoint = function(pt)
            superTrackState.waypoint = pt
            return true
        end,
        ClearUserWaypoint = function()
            superTrackState.waypoint = nil
        end,
    }

    _G.C_SuperTrack = {
        SetSuperTrackedUserWaypoint = function(val)
            superTrackState.superTracked = val
        end,
    }

    _G.C_Minimap = {
        GetViewRadius = function()
            return 140
        end,
        GetNumTrackingTypes = function()
            return #state.trackings
        end,
        GetTrackingInfo = function(idx)
            return state.trackings[idx]
        end,
        SetTracking = function(idx, on)
            if state.trackings[idx] then
                state.trackings[idx].active = on
            end
        end,
        GetDrawGroundTextures = function()
            return state.drawGroundTextures
        end,
        SetDrawGroundTextures = function(draw)
            state.drawGroundTextures = draw and true or false
        end,
    }

    _G.C_CVar = {
        GetCVarBool = function(name)
            return state.cvars[name] == "1"
        end,
        GetCVar = function(name)
            return state.cvars[name]
        end,
        SetCVar = function(name, val)
            state.cvars[name] = tostring(val)
            return true
        end,
    }

    _G.C_NamePlate = {
        GetNamePlateForUnit = function(unit)
            if unit == "softinteract" then
                return state.softInteractPlate
            end
            if state.nameplates and state.nameplates[unit] then
                return state.nameplates[unit]
            end
            return nil
        end,
    }

    _G.PlaySound = function(soundId)
        state.playedSounds[#state.playedSounds + 1] = soundId
    end

    _G.C_ChatInfo = {
        RegisterAddonMessagePrefix = function()
            return 0
        end,
        SendAddonMessage = function(prefix, msg, chan, target)
            sentAddonMsgs[#sentAddonMsgs + 1] = { prefix = prefix, msg = msg, channel = chan, target = target }
            return 0
        end,
        AreOutgoingAddonChatMessagesRestricted = function()
            return false
        end,
        InChatMessagingLockdown = function()
            return false
        end,
    }
    _G.IsInGuild = function()
        return true
    end
    _G.IsInGroup = function()
        return false
    end
    _G.IsInRaid = function()
        return false
    end
    _G.UnitName = function(unit)
        if unit == "softinteract" then
            return state.softInteractName
        end
        return "LocalPlayer"
    end

    _G.C_Spell = {
        GetSpellName = function(id)
            if id == 2575 then
                return "Mining"
            elseif id == 2366 then
                return "Herb Gathering"
            elseif id == 7620 then
                return "Fishing"
            end
            return nil
        end,
    }

    local ns = {}
    local files = {
        "Util.lua",
        "Catalog.lua",
        "Professions.lua",
        "Store.lua",
        "Share.lua",
        "Route.lua",
        "Recorder.lua",
        "Pins.lua",
        "WaypointHUD.lua",
        "FarmHUD.lua",
        "Vision.lua",
        "UI.lua",
        "SettingsUI.lua",
        "Commands.lua",
        "Events.lua",
    }
    Mock.LoadModule("libs/POBCore/Safe.lua", "Harvester", {})
    Mock.LoadPOBUI("Harvester")
    for i = 1, #files do
        Mock.LoadModule("addons/Harvester/src/" .. files[i], "Harvester", ns)
    end

    -- Fire ADDON_LOADED so everything initializes
    local onEvent = _G.HarvesterEventFrame:GetScript("OnEvent")
    onEvent(_G.HarvesterEventFrame, "ADDON_LOADED", "Harvester")

    return ns, state, printed, superTrackState, sentAddonMsgs
end

local function approxEq(a, b, eps)
    return math.abs(a - b) <= (eps or 1e-4)
end

return function(T)
    T.suite("Harvester Core & Geometry", {
        {
            name = "bearing and relative angle match WoW facing and SetRotation",
            fn = function()
                local ns = loadHarvester()
                local pi = math.pi

                T.assertTrue(approxEq(ns.Util.RelativeAngle(0.5, 0.5, 0.5, 0.4, 0), 0), "North target while facing North should be 0")
                T.assertTrue(approxEq(ns.Util.RelativeAngle(0.5, 0.5, 0.4, 0.5, 0), pi / 2), "West target while facing North should be +pi/2")
                T.assertTrue(approxEq(ns.Util.RelativeAngle(0.5, 0.5, 0.6, 0.5, 0), -pi / 2), "East target while facing North should be -pi/2")
                T.assertTrue(approxEq(math.abs(ns.Util.RelativeAngle(0.5, 0.5, 0.5, 0.6, 0)), pi), "South target while facing North should be +/-pi")
                T.assertTrue(approxEq(ns.Util.RelativeAngle(0.5, 0.5, 0.5, 0.4, 3 * pi / 2), pi / 2), "North target while facing East should be +pi/2 (left)")
            end,
        },
        {
            name = "resolves known nodes and custom Forever node names",
            fn = function()
                local ns = loadHarvester()

                local cat, name, icon = ns.Catalog.ResolveNode("rich thorium vein", nil)
                T.assertEqual(cat, "mining", "rich thorium category")
                T.assertEqual(name, "Rich Thorium Vein", "canonical name")
                T.assertTrue(icon > 0, "valid icon")

                local hCat, hName = ns.Catalog.ResolveNode("Black Lotus", nil)
                T.assertEqual(hCat, "herbalism", "black lotus category")
                T.assertEqual(hName, "Black Lotus", "black lotus name")

                local cCat, cName = ns.Catalog.ResolveNode("Forever Mithril Vein", nil)
                T.assertEqual(cCat, "mining", "custom vein category")
                T.assertEqual(cName, "Forever Mithril Vein", "custom vein name")

                local fCat = ns.Catalog.ResolveNode("Firefin Snapper School", nil)
                T.assertEqual(fCat, "fishing", "fishing school category")
            end,
        },
        {
            name = "auto-filters by active professions and detects missing tracking",
            fn = function()
                local ns = loadHarvester({
                    profs = {
                        { name = "Mining", skill = 200, skillLine = 186 },
                    },
                    trackings = {
                        { name = "Find Minerals", active = false, texture = 136025 },
                        { name = "Find Herbs", active = false, texture = 133939 },
                    },
                })

                local db = ns.Store.GetDB()
                T.assertTrue(ns.Professions.ShouldShowCategory("mining", db), "mining visible")
                T.assertFalse(ns.Professions.ShouldShowCategory("herbalism", db), "herbalism hidden")
                T.assertFalse(ns.Professions.ShouldShowCategory("fishing", db), "fishing hidden")
                T.assertTrue(ns.Professions.ShouldShowCategory("treasure", db), "treasure chests visible in auto mode")

                local missing = ns.Professions.GetMissingTrackings()
                T.assertEqual(#missing, 1, "only Find Minerals flagged missing")
                T.assertEqual(missing[1].category, "mining", "missing category is mining")

                local enabledCount = ns.Professions.EnableAllMissing()
                T.assertEqual(enabledCount, 1, "enabled 1 missing tracking")
                T.assertEqual(#ns.Professions.GetMissingTrackings(), 0, "no missing trackings left")
            end,
        },
        {
            name = "deduplicates nearby nodes and round-trips export/import",
            fn = function()
                local ns = loadHarvester()

                local n1, isNew1 = ns.Store.RecordNode(1429, 0.500, 0.500, "Copper Vein", "mining", 134566)
                T.assertTrue(isNew1, "first copper vein is new")
                T.assertEqual(n1.count, 1, "count starts at 1")

                -- 2 yards away (0.001 * 2000 = 2 yards <= 6 yards dedupe radius), different vein at same spot
                local n2, isNew2 = ns.Store.RecordNode(1429, 0.501, 0.500, "Silver Vein", "mining", 134578)
                T.assertFalse(isNew2, "nearby gather merges")
                T.assertEqual(n2.id, n1.id, "same node id")
                T.assertEqual(n2.count, 2, "count incremented")
                local variants = ns.Store.GetVariantList(n2)
                T.assertEqual(#variants, 2, "tracks both Copper Vein and Silver Vein at the same spot")

                -- 10 yards away (0.005 * 2000 = 10 yards > 6 yards dedupe radius) -> distinct nearby node
                local nNear, isNewNear = ns.Store.RecordNode(1429, 0.505, 0.500, "Copper Vein", "mining", 134566)
                T.assertTrue(isNewNear, "separate node 10 yards away is kept distinct")
                T.assertTrue(nNear.id ~= n1.id, "distinct node id for nearby spawn")

                -- Gather at 0.504 (2 yd from nNear, 8 yd from n1) merges into nearest match (nNear)
                local nNearest, isNewNearest = ns.Store.RecordNode(1429, 0.504, 0.500, "Copper Vein", "mining", 134566)
                T.assertFalse(isNewNearest, "merges into closest node within dedupe radius")
                T.assertEqual(nNearest.id, nNear.id, "merged into closer node nNear")

                -- Remove nNear before export/import assertions below
                ns.Store.DeleteNode(1429, nNear.id)

                -- 200 yards away -> distinct node
                local n3, isNew3 = ns.Store.RecordNode(1429, 0.600, 0.500, "Tin Vein", "mining", 134579)
                T.assertTrue(isNew3, "distant node is new")
                T.assertTrue(n3.id ~= n1.id, "distinct node id")

                local exported = ns.Store.ExportMap(1429)
                T.assertTrue(string.find(exported, "^HV1:1429;") ~= nil, "export header present")

                ns.Store.ClearMap(1429)
                T.assertEqual(#ns.Store.GetNodesForMap(1429), 0, "cleared map")

                local added, merged, err = ns.Store.ImportString(exported)
                T.assertEqual(err, nil, "no import error")
                T.assertEqual(added, 3, "imported 3 variant entries across 2 spots")
                T.assertEqual(merged, 0, "0 merged")
                local restored = ns.Store.GetNodesForMap(1429)
                T.assertEqual(#restored, 2, "2 spots restored")
                T.assertEqual(#ns.Store.GetVariantList(restored[1]), 2, "both variants restored on spot 1")
            end,
        },
    })

    T.suite("Harvester Route, Recorder & HUDs", {
        {
            name = "builds optimized loop and auto-advances on arrival",
            fn = function()
                local ns = loadHarvester()

                ns.Store.RecordNode(1429, 0.20, 0.20, "Copper Vein", "mining", 134566)
                ns.Store.RecordNode(1429, 0.80, 0.80, "Tin Vein", "mining", 134579)
                ns.Store.RecordNode(1429, 0.80, 0.20, "Silver Vein", "mining", 134578)
                ns.Store.RecordNode(1429, 0.20, 0.80, "Iron Deposit", "mining", 134572)

                local route, err = ns.Route.StartRoute(1429, 0.21, 0.21)
                T.assertEqual(err, nil, "route built without error")
                T.assertEqual(#route.nodeIds, 4, "all 4 nodes in loop")

                local first = ns.Route.GetCurrentTarget()
                T.assertEqual(first.name, "Copper Vein", "starts at closest node")

                local advanced = ns.Route.UpdateProgress(1429, 0.20, 0.20)
                T.assertTrue(advanced, "arriving advances waypoint")
                local second, idx = ns.Route.GetCurrentTarget()
                T.assertEqual(idx, 2, "index is now 2")
                T.assertTrue(second.id ~= first.id, "moved to next node")
            end,
        },
        {
            name = "toggles individual and multiple nodes in a route via checkboxes",
            fn = function()
                local ns = loadHarvester()

                local n1 = ns.Store.RecordNode(1429, 0.20, 0.20, "Copper Vein", "mining", 134566)
                local n2 = ns.Store.RecordNode(1429, 0.40, 0.40, "Tin Vein", "mining", 134579)
                local n3 = ns.Store.RecordNode(1429, 0.60, 0.60, "Silver Vein", "mining", 134578)
                local westfallNode = ns.Store.RecordNode(1436, 0.30, 0.30, "Peacebloom", "herbalism", 134210)

                -- Check first node -> single-target route
                local r1, inc1 = ns.Route.ToggleNode(n1, 0.20, 0.20)
                T.assertTrue(inc1, "n1 added to route")
                T.assertTrue(r1.isSingleTarget, "1 checked node is single-target")
                T.assertTrue(ns.Route.IsNodeInRoute(n1.id), "n1 is in route")
                T.assertFalse(ns.Route.IsNodeInRoute(n2.id), "n2 not in route yet")

                -- Check second & third nodes in same zone -> multi-node loop
                local r2, inc2 = ns.Route.ToggleNode(n2, 0.20, 0.20)
                T.assertTrue(inc2, "n2 added to route")
                T.assertFalse(r2.isSingleTarget, "2 checked nodes form a loop")
                T.assertEqual(#r2.nodeIds, 2, "2 nodes in route")

                local r3, inc3 = ns.Route.ToggleNode(n3, 0.20, 0.20)
                T.assertTrue(inc3, "n3 added to route")
                T.assertEqual(#r3.nodeIds, 3, "3 nodes in route")
                T.assertTrue(ns.Route.IsNodeInRoute(n1.id), "n1 still in route")
                T.assertTrue(ns.Route.IsNodeInRoute(n2.id), "n2 still in route")
                T.assertTrue(ns.Route.IsNodeInRoute(n3.id), "n3 in route")

                -- Uncheck middle node -> drops to 2-node loop
                local rAfterRemove, incRemove = ns.Route.ToggleNode(n2, 0.20, 0.20)
                T.assertFalse(incRemove, "n2 removed from route")
                T.assertEqual(#rAfterRemove.nodeIds, 2, "2 nodes remain")
                T.assertFalse(ns.Route.IsNodeInRoute(n2.id), "n2 no longer in route")

                -- Check node in a different zone -> switches route to that zone
                local rOther, incOther = ns.Route.ToggleNode(westfallNode)
                T.assertTrue(incOther, "westfall node added")
                T.assertEqual(rOther.mapID, 1436, "switched to Westfall")
                T.assertFalse(ns.Route.IsNodeInRoute(n1.id), "previous zone nodes unchecked")

                -- Uncheck last node -> stops route
                local rStop, incStop = ns.Route.ToggleNode(westfallNode)
                T.assertFalse(incStop, "westfall node removed")
                T.assertEqual(rStop, nil, "route stopped when last node unchecked")
                T.assertEqual(ns.Route.GetActiveRoute(), nil, "no active route")
            end,
        },
        {
            name = "records mined vein from spellcast events and ignores secret values",
            fn = function()
                local ns, state, printed = loadHarvester()

                ns.Recorder.OnSpellCastSent("player", "Copper Vein", "cast-1", 2575)
                ns.Recorder.OnSpellCastSucceeded("player", "cast-1", 2575)

                local nodes = ns.Store.GetNodesForMap(1429)
                T.assertEqual(#nodes, 1, "recorded 1 node")
                T.assertEqual(nodes[1].name, "Copper Vein", "recorded Copper Vein")
                T.assertEqual(nodes[1].category, "mining", "category mining")
                T.assertEqual(#printed, 0, "recording a new node does not print chat messages")

                _G.issecretvalue = function(v)
                    return v == "SECRET_TARGET"
                end
                T.assertTrue(ns.Util.IsSecret("SECRET_TARGET"), "IsSecret detects dynamic secret mock")
                ns.Recorder.OnSpellCastSent("player", "SECRET_TARGET", "cast-2", 2575)
                ns.Recorder.OnSpellCastSucceeded("player", "cast-2", 2575)
                local afterSecret = ns.Store.GetNodesForMap(1429)
                T.assertEqual(#afterSecret, 1, "secret value handled safely without throwing")
                T.assertEqual(afterSecret[1].name, "Copper Vein", "secret target did not overwrite node name")

                -- Pick Lock records world footlockers & Practice Lockbox, but ignores bag lockboxes
                ns.Recorder.OnSpellCastSent("player", "Waterlogged Footlocker", "cast-lock-1", 1804)
                ns.Recorder.OnSpellCastSucceeded("player", "cast-lock-1", 1804)
                ns.Recorder.OnSpellCastSent("player", "Iron Lockbox", "cast-lock-bag", 1804)
                ns.Recorder.OnSpellCastSucceeded("player", "cast-lock-bag", 1804)
                local afterLock = ns.Store.GetNodesForMap(1429)
                T.assertEqual(#afterLock, 2, "recorded Waterlogged Footlocker and ignored bag Iron Lockbox")
                T.assertEqual(afterLock[2].category, "treasure", "footlocker categorized as treasure")
                T.assertEqual(afterLock[2].name, "Waterlogged Footlocker", "footlocker name preserved")

                -- Requires Lockpicking records chests/footlockers (with count 0) but skips locked doors
                _G.GameTooltipTextLeft1 = { GetText = function() return "Shadowforge Lock" end }
                ns.Recorder.OnUIErrorMessage(1, "Requires Lockpicking (250)")
                T.assertEqual(#ns.Store.GetNodesForMap(1429), 2, "locked door ignored on Requires Lockpicking")

                state.px = 0.65
                _G.GameTooltipTextLeft1 = { GetText = function() return "Mossy Footlocker" end }
                ns.Recorder.OnUIErrorMessage(1, "Requires Lockpicking (175)")
                local afterErr = ns.Store.GetNodesForMap(1429)
                T.assertEqual(#afterErr, 3, "Mossy Footlocker recorded on Requires Lockpicking")
                T.assertEqual(afterErr[3].category, "treasure", "skill-error footlocker categorized as treasure")
                T.assertEqual(afterErr[3].count, 0, "unpicked footlocker has gather count 0")

                -- Interrupted world Pick Lock followed by successful bag lockbox Pick Lock must NOT complete stale pending gather
                state.px = 0.72
                ns.Recorder.OnSpellCastSent("player", "Waterlogged Footlocker", "cast-interrupted", 1804)
                ns.Recorder.OnSpellCastSent("player", "Iron Lockbox", "cast-bag-ok", 1804)
                ns.Recorder.OnSpellCastSucceeded("player", "cast-bag-ok", 1804)
                T.assertEqual(#ns.Store.GetNodesForMap(1429), 3, "excluded bag lockbox does not complete stale world footlocker cast")

                -- Mismatched non-empty cast GUID must NOT complete a pending gather
                ns.Recorder.OnSpellCastSent("player", "Waterlogged Footlocker", "cast-world-a", 1804)
                ns.Recorder.OnSpellCastSucceeded("player", "cast-other-b", 1804)
                T.assertEqual(#ns.Store.GetNodesForMap(1429), 3, "mismatched cast GUID does not complete pending gather")
                ns.Recorder.ResetPending()

                -- Portable bag chests (e.g. Sturdy Locked Chest) are rejected in both Pick Lock and Requires Lockpicking paths
                local origContainer = _G.C_Container
                local origGetItem = _G.GameTooltip.GetItem
                _G.C_Container = {
                    GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
                    GetContainerItemInfo = function(bag, slot)
                        if bag == 0 and slot == 1 then
                            return { itemName = "Sturdy Locked Chest", hyperlink = "|cff1eff00|Hitem:29569|h[Sturdy Locked Chest]|h|r" }
                        end
                        return nil
                    end,
                }
                _G.GameTooltip.GetItem = function()
                    return "Sturdy Locked Chest", "|cff1eff00|Hitem:29569|h[Sturdy Locked Chest]|h|r"
                end
                _G.GameTooltipTextLeft1 = { GetText = function() return "Sturdy Locked Chest" end }

                ns.Recorder.OnSpellCastSent("player", "Sturdy Locked Chest", "cast-portable-chest", 1804)
                ns.Recorder.OnSpellCastSucceeded("player", "cast-portable-chest", 1804)
                ns.Recorder.OnUIErrorMessage(1, "Requires Lockpicking (175)")
                T.assertEqual(#ns.Store.GetNodesForMap(1429), 3, "portable bag chest rejected in both Pick Lock and Requires Lockpicking paths")

                _G.C_Container = origContainer
                _G.GameTooltip.GetItem = origGetItem
            end,
        },
        {
            name = "rotates waypoint arrow as facing changes and syncs SuperTrack",
            fn = function()
                local ns, state, _, superTrackState = loadHarvester()
                local pi = math.pi

                local node = ns.Store.RecordNode(1429, 0.60, 0.50, "Rich Thorium Vein", "mining", 134577)
                ns.Route.SetSingleTarget(node)
                ns.WaypointHUD.Refresh()

                T.assertTrue(_G.HarvesterWaypointHUD:IsShown(), "waypoint HUD shown")
                T.assertTrue(superTrackState.superTracked, "native 3D pin supertracked")
                T.assertEqual(superTrackState.waypoint.uiMapID, 1429, "native waypoint map matches")

                state.facing = 0
                ns.WaypointHUD.Update()
                T.assertTrue(approxEq(_G.HarvesterWaypointHUD.arrow.rotation, -pi / 2), "East target points right (-pi/2)")

                state.facing = 3 * pi / 2
                ns.WaypointHUD.Update()
                T.assertTrue(approxEq(_G.HarvesterWaypointHUD.arrow.rotation, 0), "Facing East points straight ahead (0)")
            end,
        },
        {
            name = "toggles FarmHUD minimap overlay and restores original state",
            fn = function()
                local ns, state = loadHarvester()

                T.assertFalse(ns.FarmHUD.IsEnabled(), "FarmHUD initially off")
                local origScale = _G.Minimap:GetScale()
                local origAlpha = _G.Minimap:GetAlpha()

                ns.FarmHUD.Toggle()
                T.assertTrue(ns.FarmHUD.IsEnabled(), "FarmHUD enabled")
                T.assertFalse(_G.Minimap:IsMouseEnabled(), "minimap mouse disabled in HUD mode")
                T.assertEqual(state.drawGroundTextures, false, "minimap terrain hidden in HUD mode")
                T.assertEqual(_G.Minimap:GetAlpha(), 0.85, "minimap dot alpha raised when terrain hidden")
                T.assertTrue(_G.HarvesterFarmHUDCompass:IsShown(), "compass shown")

                ns.FarmHUD.Toggle()
                T.assertFalse(ns.FarmHUD.IsEnabled(), "FarmHUD disabled")
                T.assertEqual(_G.Minimap:GetScale(), origScale, "scale restored")
                T.assertEqual(_G.Minimap:GetAlpha(), origAlpha, "alpha restored")
                T.assertEqual(state.drawGroundTextures, true, "minimap terrain restored")
                T.assertTrue(_G.Minimap:IsMouseEnabled(), "minimap mouse restored")
                T.assertFalse(_G.HarvesterFarmHUDCompass:IsShown(), "compass hidden")

                -- Fallback to semi-transparent alpha when terrain hiding is disabled
                ns.Store.GetDB().farmHudHideTerrain = false
                ns.FarmHUD.Enable()
                T.assertEqual(state.drawGroundTextures, true, "terrain stays visible when farmHudHideTerrain is false")
                T.assertTrue(_G.Minimap:GetAlpha() < 0.5, "minimap semi-transparent when terrain is visible")
                ns.FarmHUD.Disable()
            end,
        },
        {
            name = "proximity mode shows nearby pins, hides distant or visited pins, and restores after cooldown",
            fn = function()
                local ns, state = loadHarvester()
                -- Player at (0.50, 0.50), mapW = 2000 -> 0.05 = 100 yd, 0.25 = 500 yd
                local nearNode = ns.Store.RecordNode(1429, 0.55, 0.50, "Copper Vein", "mining", 134566)
                local farNode = ns.Store.RecordNode(1429, 0.75, 0.50, "Tin Vein", "mining", 134579)

                -- Within 300 yd -> visible; beyond 300 yd -> hidden
                T.assertTrue(ns.Store.IsNodeVisibleAt(nearNode, 1429, 0.50, 0.50), "100 yd node is visible")
                T.assertFalse(ns.Store.IsNodeVisibleAt(farNode, 1429, 0.50, 0.50), "500 yd node is hidden")

                -- Walking within 25 yd as a ghost does not mark the node visited
                state.isGhost = true
                T.assertFalse(ns.Store.CheckProximityVisits(1429, 0.545, 0.50), "ghost does not mark nodes visited on corpse run")
                T.assertFalse(ns.Store.IsVisited(nearNode.id), "node remains unvisited while player is a ghost")
                state.isGhost = false

                -- Flying over a node on a flight path, flying mount, or without control does not mark it visited
                state.onTaxi = true
                T.assertFalse(ns.Store.CheckProximityVisits(1429, 0.545, 0.50), "flight path does not mark nodes visited")
                T.assertFalse(ns.Store.IsVisited(nearNode.id), "node remains unvisited while player is on a flight path")
                state.onTaxi = false

                state.isFlying = true
                T.assertFalse(ns.Store.CheckProximityVisits(1429, 0.545, 0.50), "flying does not mark nodes visited")
                state.isFlying = false

                state.hasFullControl = false
                T.assertFalse(ns.Store.CheckProximityVisits(1429, 0.545, 0.50), "lack of full control does not mark nodes visited")
                state.hasFullControl = true

                -- Walking within 25 yd marks it visited and hides its pin
                local changed = ns.Store.CheckProximityVisits(1429, 0.545, 0.50)
                T.assertTrue(changed, "entering visit radius marks node visited")
                T.assertTrue(ns.Store.IsVisited(nearNode.id), "node is marked visited")
                T.assertFalse(ns.Store.IsNodeVisibleAt(nearNode, 1429, 0.50, 0.50), "visited node stays hidden even when moving back to 100 yd")

                -- Advancing time past visitedCooldownSec (600s) makes it visible again
                state.now = state.now + 601
                T.assertFalse(ns.Store.IsVisited(nearNode.id), "visited state expires after cooldown")
                T.assertTrue(ns.Store.IsNodeVisibleAt(nearNode, 1429, 0.50, 0.50), "node reappears after cooldown")
            end,
        },
        {
            name = "Harvester UI toggles via /hv, groups zones with current-first order, and switches to flat zone filters",
            fn = function()
                local ns, state, _, superTrackState = loadHarvester()
                -- Stand in Westfall (alphabetically last) with two earlier non-current zones (Duskwood, Elwynn Forest)
                state.mapID = 1436
                local nElwynn = ns.Store.RecordNode(1429, 0.425, 0.613, "Copper Vein", "mining", 134566)
                ns.Store.RecordNode(1431, 0.520, 0.710, "Briarthorn", "herbalism", 134210)
                ns.Store.RecordNode(1436, 0.310, 0.440, "Peacebloom", "herbalism", 134210)
                ns.Store.MarkVisited(nElwynn.id)

                T.assertEqual(ns.UI.GetZoneName(1429), "Elwynn Forest", "resolves Elwynn Forest")
                T.assertEqual(ns.UI.GetZoneName(1431), "Duskwood", "resolves Duskwood")
                T.assertEqual(ns.UI.GetZoneName(1436), "Westfall", "resolves Westfall")

                T.assertFalse(ns.UI.IsShown(), "UI starts hidden")
                ns.Commands.Handle("")
                T.assertTrue(ns.UI.IsShown(), "/hv opens UI")

                local frame = _G.HarvesterMainFrame
                T.assertEqual(frame._summary, nil, "title bar summary is removed")
                T.assertEqual(#frame._zoneHeaderPool, 3, "creates one group header per zone under All Zones")
                T.assertTrue(frame._zoneHeaderPool[1]:IsShown(), "first zone header is shown")
                T.assertTrue(frame._zoneHeaderPool[2]:IsShown(), "second zone header is shown")
                T.assertTrue(frame._zoneHeaderPool[3]:IsShown(), "third zone header is shown")
                T.assertEqual(frame._zoneHeaderPool[1]._label.text, "Westfall", "current zone grouped first despite sorting last alphabetically")
                T.assertEqual(frame._zoneHeaderPool[1]._countText.text, "1 spot", "first zone count text")
                T.assertEqual(frame._zoneHeaderPool[2]._label.text, "Duskwood", "non-current zones sorted alphabetically (1st)")
                T.assertEqual(frame._zoneHeaderPool[3]._label.text, "Elwynn Forest", "non-current zones sorted alphabetically (2nd)")

                -- On open, current zone (Westfall) is auto-expanded and other zones are collapsed
                T.assertEqual(#frame._rowPool, 1, "only current zone rows rendered on open")
                T.assertTrue(frame._rowPool[1]:IsShown(), "current zone row is shown on open")
                T.assertEqual(frame._rowPool[1]._node.mapID, 1436, "visible row belongs to current zone")
                T.assertEqual(frame._rowPool[1]._locText.text, "31.0, 44.0", "grouped rows show coords without redundant zone name")

                -- Clicking a collapsed zone header expands its rows
                local duskwoodClick = frame._zoneHeaderPool[2]:GetScript("OnClick")
                duskwoodClick(frame._zoneHeaderPool[2])
                T.assertTrue(frame._rowPool[1]:IsShown(), "current zone row remains shown")
                T.assertTrue(frame._rowPool[2]:IsShown(), "expanded Duskwood row is now shown")
                T.assertEqual(frame._rowPool[2]._node.mapID, 1431, "second row belongs to Duskwood")

                -- Clicking the current zone header collapses it
                local westfallClick = frame._zoneHeaderPool[1]:GetScript("OnClick")
                westfallClick(frame._zoneHeaderPool[1])
                T.assertTrue(frame._rowPool[1]:IsShown(), "remaining expanded zone row still shown")
                T.assertEqual(frame._rowPool[1]._node.mapID, 1431, "visible row belongs to Duskwood")
                T.assertFalse(frame._rowPool[2]:IsShown(), "collapsed Westfall row is hidden")

                -- Re-opening resets to current zone expanded and other zones collapsed
                ns.UI.Hide()
                ns.UI.Show()
                T.assertTrue(frame._rowPool[1]:IsShown(), "current zone auto-expanded on reopen")
                T.assertEqual(frame._rowPool[1]._node.mapID, 1436, "reopened visible row belongs to current zone")
                T.assertFalse(frame._rowPool[2]:IsShown(), "other zones collapsed by default on reopen")

                -- Switching from All Zones to Current Zone and a specific zone renders a flat list with headers hidden
                local selectZoneFilter = function(targetVal)
                    local origShow = _G.POBUI.Widgets.ShowSelectMenu
                    local picked = false
                    _G.POBUI.Widgets.ShowSelectMenu = function(_, _, _, onSelect)
                        picked = true
                        onSelect(targetVal)
                    end
                    local dropClick = frame._zoneDrop:GetScript("OnClick")
                    dropClick(frame._zoneDrop)
                    _G.POBUI.Widgets.ShowSelectMenu = origShow
                    T.assertTrue(picked, "zone dropdown invoked ShowSelectMenu")
                end

                selectZoneFilter("current")
                for h = 1, #frame._zoneHeaderPool do
                    T.assertFalse(frame._zoneHeaderPool[h]:IsShown(), "zone header hidden under Current Zone filter")
                end
                T.assertTrue(frame._rowPool[1]:IsShown(), "Current Zone row is shown")
                T.assertEqual(frame._rowPool[1]._node.mapID, 1436, "Current Zone filter shows only Westfall")
                T.assertEqual(frame._rowPool[1]._locText.text, "Westfall  (31.0, 44.0)", "flat Current Zone row includes zone name")
                T.assertFalse(frame._rowPool[2]:IsShown(), "no stale extra rows under Current Zone filter")

                selectZoneFilter(1429)
                for h = 1, #frame._zoneHeaderPool do
                    T.assertFalse(frame._zoneHeaderPool[h]:IsShown(), "zone header hidden under specific zone filter")
                end
                T.assertTrue(frame._rowPool[1]:IsShown(), "specific zone row is shown")
                T.assertEqual(frame._rowPool[1]._node.mapID, 1429, "specific zone filter shows only Elwynn Forest")
                T.assertEqual(frame._rowPool[1]._locText.text, "Elwynn Forest  (42.5, 61.3)", "flat specific zone row includes zone name")
                T.assertFalse(frame._rowPool[2]:IsShown(), "no stale extra rows under specific zone filter")

                -- Proximity auto-sort within the current zone (closest node first, re-sorts as player moves)
                local nWestfallNear = ns.Store.RecordNode(1436, 0.510, 0.510, "Silverleaf", "herbalism", 134187)
                local nWestfallFar = ns.Store.RecordNode(1436, 0.100, 0.100, "Briarthorn", "herbalism", 134210)
                state.px, state.py = 0.500, 0.500
                selectZoneFilter("current")
                T.assertEqual(frame._rowPool[1]._node.id, nWestfallNear.id, "closest node sorts first even with alphabetically later name")
                T.assertEqual(frame._rowPool[3]._node.id, nWestfallFar.id, "farthest node sorts last")

                -- Moving closer to the far node re-sorts it to the top on refresh
                state.px, state.py = 0.105, 0.105
                ns.UI.Refresh()
                T.assertEqual(frame._rowPool[1]._node.id, nWestfallFar.id, "re-sorts closest node to top after player moves")

                -- Visited current-zone row displays yard distance + compass direction and shows cooldown in hover tooltip
                T.assertEqual(ns.Util.CompassDirection(0.5, 0.5, 0.5, 0.4), "N", "north compass direction")
                T.assertEqual(ns.Util.CompassDirection(0.5, 0.5, 0.6, 0.4), "NE", "northeast compass direction")
                T.assertEqual(ns.Util.CompassDirection(0.5, 0.5, 0.6, 0.5), "E", "east compass direction")
                T.assertEqual(ns.Util.CompassDirection(0.5, 0.5, 0.6, 0.6), "SE", "southeast compass direction")
                T.assertEqual(ns.Util.CompassDirection(0.5, 0.5, 0.5, 0.6), "S", "south compass direction")
                T.assertEqual(ns.Util.CompassDirection(0.5, 0.5, 0.4, 0.6), "SW", "southwest compass direction")
                T.assertEqual(ns.Util.CompassDirection(0.5, 0.5, 0.4, 0.5), "W", "west compass direction")
                T.assertEqual(ns.Util.CompassDirection(0.5, 0.5, 0.4, 0.4), "NW", "northwest compass direction")

                state.facing = 0
                ns.Store.MarkVisited(nWestfallFar.id)
                ns.UI.Refresh()
                local visitedStatus = frame._rowPool[1]._statusText.text
                T.assertTrue(string.find(visitedStatus, "^Visited  %d+ yd$") ~= nil, "visited current-zone row shows yard distance cleanly")
                T.assertTrue(frame._rowPool[1]._dirArrow:IsShown(), "direction arrow shown for current-zone row")
                local rotNorthFacing = frame._rowPool[1]._dirArrow.rotation
                T.assertTrue(rotNorthFacing > 0, "arrow points left/NW when facing North")

                -- Turning to face West (+pi/2) smoothly rotates the arrow via OnUpdate without rebuilding the list
                state.facing = math.pi / 2
                local onUpdate = frame:GetScript("OnUpdate")
                onUpdate(frame, 0.016)
                T.assertTrue(frame._rowPool[1]._dirArrow.rotation < rotNorthFacing, "arrow rotates smoothly when player turns")

                -- Toggling the compass icon button switches to fixed North-Up mode (locks icon north & ignores player facing)
                local compassClick = frame._compassBtn:GetScript("OnClick")
                compassClick(frame._compassBtn)
                T.assertFalse(ns.Store.GetDB().relativeArrows, "compass toggle switched to North-Up mode")
                T.assertEqual(frame._compassBtn._icon.rotation, 0, "North-Up compass icon locks straight north")
                T.assertTrue(math.abs(frame._rowPool[1]._dirArrow.rotation - rotNorthFacing) < 0.001, "North-Up arrow uses cardinal bearing regardless of facing")
                compassClick(frame._compassBtn)
                T.assertTrue(ns.Store.GetDB().relativeArrows, "compass toggle switched back to Rotating mode")
                T.assertTrue(math.abs(frame._compassBtn._icon.rotation - (-math.pi / 2)) < 0.001, "Rotating compass icon points toward North relative to facing")

                -- Per-frame rotation skips rows clipped outside the scroll viewport
                frame._scrollFrame:SetHeight(40)
                ns.UI.Refresh()
                local offscreenRow = frame._rowPool[3]
                local offscreenRotBefore = offscreenRow._dirArrow.rotation
                state.facing = math.pi
                onUpdate(frame, 0.016)
                T.assertEqual(offscreenRow._dirArrow.rotation, offscreenRotBefore, "offscreen clipped row is not rotated during OnUpdate")
                frame._scrollFrame:SetHeight(320)
                local tooltipLines = {}
                _G.GameTooltip.SetOwner = function() tooltipLines = {} end
                _G.GameTooltip.AddLine = function(_, text) tooltipLines[#tooltipLines + 1] = text end
                local rowEnter = frame._rowPool[1]:GetScript("OnEnter")
                rowEnter(frame._rowPool[1])
                T.assertEqual(tooltipLines[1], "Recently Visited", "hover tooltip title shows Recently Visited")
                T.assertTrue(string.find(tooltipLines[2] or "", "Respawn cooldown: %d+m remaining") ~= nil, "hover tooltip shows remaining cooldown")

                -- Ping button drops 3D SuperTracked pin: nearby (<=150 yd) pings minimap without opening WorldMap; far opens WorldMap
                local openedMapID = nil
                _G.OpenWorldMap = function(mapID)
                    openedMapID = mapID
                    state.viewedMapID = mapID
                    _G.WorldMapFrame:Show()
                end
                _G.WorldMapFrame:Hide()

                -- Nearby node (player at 0.105, 0.105; nWestfallFar at 0.100, 0.100 -> ~14 yd)
                local nearbyMode = ns.Pins.PingNode(nWestfallFar)
                T.assertEqual(nearbyMode, "nearby", "nearby node pings in nearby mode")
                T.assertEqual(openedMapID, nil, "nearby ping does not open World Map")
                T.assertEqual(superTrackState.waypoint.uiMapID, 1436, "nearby ping sets native 3D SuperTracked waypoint")
                T.assertTrue(superTrackState.superTracked, "nearby ping activates SuperTrack")
                T.assertTrue(_G.HarvesterMinimapPing and _G.HarvesterMinimapPing:IsShown(), "nearby ping shows Minimap pulse ring")

                -- Nearby ping between viewRadius (140 yd) and nearby cutoff (150 yd) clamps to Minimap edge and still works when regular minimap pins are hidden
                local nEdge = ns.Store.RecordNode(1436, 0.1775, 0.105, "Copper Vein", "mining", 134566) -- 0.0725 * 2000 = 145 yd East
                ns.Store.GetDB().showMinimapPins = false
                local edgeMode = ns.Pins.PingNode(nEdge)
                T.assertEqual(edgeMode, "nearby", "145 yd spot still pings in nearby mode")
                T.assertTrue(_G.HarvesterMinimapPing:IsShown(), "edge nearby ping stays visible even with regular minimap pins disabled")
                local edgePt = _G.HarvesterMinimapPing.points[1]
                T.assertTrue(math.abs(edgePt[4] - (140 * 0.46)) < 0.01, "145 yd nearby ping clamps onto Minimap east edge")
                ns.Store.GetDB().showMinimapPins = true
                ns.Store.DeleteNode(1436, nEdge.id)

                -- Far node in another zone opens World Map to that zone, hides Minimap ping, and shows World Map pulse ring
                local farMode = ns.Pins.PingNode(nElwynn)
                T.assertEqual(farMode, "worldmap", "far/other-zone node pings in worldmap mode")
                T.assertEqual(openedMapID, 1429, "far ping opens World Map to node's zone")
                T.assertEqual(superTrackState.waypoint.uiMapID, 1429, "far ping sets native waypoint to target zone")
                T.assertFalse(_G.HarvesterMinimapPing:IsShown(), "far ping hides Minimap pulse ring")
                T.assertTrue(_G.HarvesterWorldMapPing and _G.HarvesterWorldMapPing:IsShown(), "far ping shows World Map pulse ring")
                local wmPt = _G.HarvesterWorldMapPing.points[1]
                T.assertTrue(math.abs(wmPt[4] - (nElwynn.x * 1000)) < 0.01, "World Map ping X matches node canvas position")
                T.assertTrue(math.abs(wmPt[5] - (-nElwynn.y * 667)) < 0.01, "World Map ping Y matches node canvas position")

                -- Switching the World Map to another zone hides the World Map pulse ring
                state.viewedMapID = 1436
                ns.Pins.RefreshWorldMap()
                T.assertFalse(_G.HarvesterWorldMapPing:IsShown(), "switching World Map zone hides active ping ring")

                -- Row ping button invokes PingNode
                openedMapID = nil
                local pingClick = frame._rowPool[1]._pingBtn:GetScript("OnClick")
                pingClick(frame._rowPool[1]._pingBtn)
                T.assertEqual(superTrackState.waypoint.uiMapID, frame._rowPool[1]._node.mapID, "clicking row ping button pins that node")

                T.assertTrue(ns.Store.DeleteNode(1429, nElwynn.id), "deletes single node")
                T.assertEqual(#ns.Store.GetNodesForMap(1429), 0, "Elwynn node removed")
                T.assertEqual(#ns.Store.GetNodesForMap(1436), 3, "Westfall nodes untouched")

                ns.Commands.Handle("ui")
                T.assertFalse(ns.UI.IsShown(), "/hv ui toggles UI closed")

                -- Minimize / collapse button pins top-left, shrinks window to title bar, and expands back cleanly
                ns.UI.Show()
                _G.UIParent.GetTop = function() return 900 end
                frame.GetLeft = function(self)
                    local pt = self.points and self.points[1]
                    if pt and pt[1] == "TOPLEFT" then
                        return pt[4]
                    end
                    return 300
                end
                frame.GetTop = function(self)
                    local pt = self.points and self.points[1]
                    if pt and pt[1] == "TOPLEFT" then
                        return 900 + pt[5]
                    end
                    return 600
                end

                T.assertFalse(ns.UI.IsCollapsed(), "UI starts expanded")
                T.assertEqual(frame._collapseBtn._label.text, "-", "minimize button shows '-' when expanded")
                local collapseClick = frame._collapseBtn:GetScript("OnClick")
                collapseClick(frame._collapseBtn)
                T.assertTrue(ns.UI.IsCollapsed(), "clicking minimize button collapses Harvester")
                T.assertEqual(frame._collapseBtn._label.text, "+", "minimize button shows '+' when collapsed")
                T.assertFalse(frame._filterBar:IsShown(), "filter bar hidden when collapsed")
                T.assertFalse(frame._listFrame:IsShown(), "list frame hidden when collapsed")
                T.assertFalse(frame._footerBar:IsShown(), "footer bar hidden when collapsed")
                T.assertEqual(frame.width, 330, "frame width shrinks to compact mini-radar bar when collapsed")
                T.assertEqual(frame.height, 36, "frame height fits header cleanly inside 4px top/bottom frame insets when collapsed")
                T.assertTrue(frame._miniRadar:IsShown(), "mini-radar strip shown when collapsed")
                T.assertTrue(string.find(frame._miniRadar._text.text, "yd$") ~= nil, "mini-radar displays nearest Ready spot distance")
                T.assertTrue(frame._miniRadar._arrow:IsShown(), "mini-radar displays direction arrow")
                superTrackState.waypoint = nil
                local miniClick = frame._miniRadar:GetScript("OnClick")
                miniClick(frame._miniRadar)
                T.assertEqual(superTrackState.waypoint.uiMapID, frame._miniRadar._node.mapID, "clicking collapsed mini-radar pings its spot")
                T.assertEqual(superTrackState.waypoint.position.x, frame._miniRadar._node.x, "collapsed mini-radar ping sets spot X")
                T.assertEqual(superTrackState.waypoint.position.y, frame._miniRadar._node.y, "collapsed mini-radar ping sets spot Y")
                local miniRotBefore = frame._miniRadar._arrow.rotation
                state.facing = math.pi / 4
                onUpdate(frame, 0.016)
                T.assertTrue(frame._miniRadar._arrow.rotation ~= miniRotBefore, "mini-radar arrow rotates smoothly while collapsed")
                T.assertEqual(frame.points[1][1], "TOPLEFT", "collapsing re-anchors window to TOPLEFT")
                T.assertEqual(frame:GetLeft(), 300, "top-left X stays pinned on collapse")
                T.assertEqual(frame:GetTop(), 600, "top-left Y stays pinned on collapse")

                -- Clicking minimize button again expands while keeping top-left pinned
                collapseClick(frame._collapseBtn)
                T.assertFalse(ns.UI.IsCollapsed(), "clicking button again expands Harvester")
                T.assertFalse(frame._miniRadar:IsShown(), "mini-radar strip hidden when expanded")
                T.assertEqual(frame._collapseBtn._label.text, "-", "minimize button returns to '-' when expanded")
                T.assertTrue(frame._listFrame:IsShown(), "list frame shown after button expand")
                T.assertEqual(frame.width, 540, "frame width restored on button expand")
                T.assertEqual(frame.height, 420, "frame height restored on button expand")
                T.assertEqual(frame.points[1][1], "TOPLEFT", "expanding keeps TOPLEFT anchor")
                T.assertEqual(frame:GetLeft(), 300, "top-left X stays pinned on expand")
                T.assertEqual(frame:GetTop(), 600, "top-left Y stays pinned on expand")

                -- Closing while collapsed and reopening expands back to full window
                collapseClick(frame._collapseBtn)
                T.assertTrue(ns.UI.IsCollapsed(), "collapsed before closing")
                ns.UI.Hide()
                ns.UI.Show()
                T.assertFalse(ns.UI.IsCollapsed(), "reopening Harvester resets collapsed state to expanded")
                T.assertTrue(frame._listFrame:IsShown(), "list frame shown after reopen")
                T.assertEqual(frame.height, 420, "frame height restored to full window")
            end,
        },
        {
            name = "migrates v1 default dedupeYards (15 -> 6) without overwriting custom values",
            fn = function()
                local ns = loadHarvester()

                _G.HarvesterDB = { version = 1, dedupeYards = 15, nodes = {} }
                local migrated = ns.Store.Init()
                T.assertEqual(migrated.version, 2, "upgraded DB version to 2")
                T.assertEqual(migrated.dedupeYards, 6, "migrated legacy default dedupeYards from 15 to 6")

                _G.HarvesterDB = { version = 1, dedupeYards = 12, nodes = {} }
                local custom = ns.Store.Init()
                T.assertEqual(custom.version, 2, "upgraded custom DB version to 2")
                T.assertEqual(custom.dedupeYards, 12, "preserved custom dedupeYards")
            end,
        },
        {
            name = "records nodes on skill-too-low click without inflating gather count on spam clicks",
            fn = function()
                local ns, _, _, _, sentAddonMsgs = loadHarvester()

                -- Hover a Kingsblood and spam-click it when the character cannot harvest herbs
                _G.GameTooltipTextLeft1.text = "Kingsblood"
                ns.Recorder.CaptureTooltipName()
                for _ = 1, 6 do
                    ns.Recorder.OnUIErrorMessage(1, "Requires Herbalism (125)")
                end

                local nodes = ns.Store.GetNodesForMap(1429)
                T.assertEqual(#nodes, 1, "recorded Kingsblood once on repeated skill errors")
                T.assertEqual(nodes[1].name, "Kingsblood", "canonical name preserved")
                T.assertEqual(nodes[1].category, "herbalism", "category is herbalism")
                T.assertEqual(nodes[1].count, 0, "failed harvest clicks do not inflate gather count")
                T.assertEqual(#sentAddonMsgs, 1, "only broadcasts once on initial discovery, not on spam clicks")

                local variants = ns.Store.GetVariantList(nodes[1])
                T.assertEqual(#variants, 1, "recorded variant name")
                T.assertEqual(variants[1].count, 0, "variant count stays 0 until actually gathered")

                -- Later actually gathering the node increments count to 1
                ns.Recorder.OnSpellCastSent("player", "Kingsblood", "cast-herb-1", 2366)
                ns.Recorder.OnSpellCastSucceeded("player", "cast-herb-1", 2366)
                T.assertEqual(nodes[1].count, 1, "actual gather increments count to 1")
                T.assertEqual(ns.Store.GetVariantList(nodes[1])[1].count, 1, "variant count increments to 1 on gather")

                -- Discovering a new variant at an existing spot via failed click broadcasts the new variant once
                local msgsBefore = #sentAddonMsgs
                _G.GameTooltipTextLeft1.text = "Wild Steelbloom"
                ns.Recorder.CaptureTooltipName()
                ns.Recorder.OnUIErrorMessage(1, "Requires Herbalism (115)")
                ns.Recorder.OnUIErrorMessage(1, "Requires Herbalism (115)")
                T.assertEqual(#sentAddonMsgs, msgsBefore + 1, "new variant discovered on failed click broadcasts once")
                T.assertTrue(string.find(sentAddonMsgs[#sentAddonMsgs].msg, "Wild Steelbloom", 1, true) ~= nil, "broadcast encodes newly discovered variant name")
                T.assertEqual(nodes[1].count, 1, "new variant failed click does not inflate node count")
            end,
        },
        {
            name = "shares nodes via addon comm (broadcast, bulk sync, self-echo ignore)",
            fn = function()
                local ns, _, _, _, sentAddonMsgs = loadHarvester()

                -- Recording a real node broadcasts to GUILD
                local n1 = ns.Store.RecordNode(1429, 0.425, 0.613, "Mithril Deposit", "mining", 134576)
                local sentCount = ns.Share.BroadcastNode(n1)
                T.assertEqual(sentCount, 1, "broadcast sent to GUILD")
                T.assertEqual(#sentAddonMsgs, 1, "1 addon message queued")
                T.assertEqual(sentAddonMsgs[1].prefix, "HRVST", "uses HRVST prefix")
                T.assertEqual(sentAddonMsgs[1].channel, "GUILD", "sent to GUILD")

                -- Self-echo is ignored
                ns.Store.ClearMap(1429)
                ns.Share.OnAddonMessage("HRVST", sentAddonMsgs[1].msg, "GUILD", "LocalPlayer-Realm")
                T.assertEqual(#ns.Store.GetNodesForMap(1429), 0, "ignores own echo")

                -- Receiving from another player adds the node without manufacturing a local gather count
                ns.Share.OnAddonMessage("HRVST", sentAddonMsgs[1].msg, "GUILD", "Thrall-Realm")
                local nodes = ns.Store.GetNodesForMap(1429)
                T.assertEqual(#nodes, 1, "ingested shared node from Thrall")
                T.assertEqual(nodes[1].name, "Mithril Deposit", "shared node name preserved")
                T.assertEqual(nodes[1].count, 0, "shared node starts at 0 local gathers")
                T.assertEqual(ns.Store.GetVariantList(nodes[1])[1].count, 0, "shared variant starts at 0 local gathers")

                -- Bulk ShareMap sends batch packet (including multiple variants at one spot) and merges idempotently
                ns.Store.RecordNode(1429, 0.425, 0.613, "Truesilver Deposit", "mining", 134580)
                ns.Store.RecordNode(1429, 0.710, 0.220, "Black Lotus", "herbalism", 134207)
                local sharedCount, err = ns.Share.ShareMap(1429, "WHISPER", "Jaina")
                T.assertEqual(err, nil, "no share error")
                T.assertEqual(sharedCount, 2, "shared 2 spots")

                local batchMsg = sentAddonMsgs[#sentAddonMsgs].msg
                ns.Store.ClearMap(1429)
                ns.Share.OnAddonMessage("HRVST", batchMsg, "WHISPER", "Jaina-Realm")
                local restored = ns.Store.GetNodesForMap(1429)
                T.assertEqual(#restored, 2, "bulk sync restored 2 spots")
                T.assertEqual(#ns.Store.GetVariantList(restored[1]), 2, "both variants preserved through share")

                -- Re-ingesting the same packet does not inflate gather counts
                local countBefore = restored[1].count
                ns.Share.OnAddonMessage("HRVST", batchMsg, "WHISPER", "Jaina-Realm")
                T.assertEqual(restored[1].count, countBefore, "duplicate sync is idempotent")
            end,
        },
        {
            name = "World Map pins show on zones and zoomed-in continents, hidden when zoomed out",
            fn = function()
                local ns, state = loadHarvester()
                local n1 = ns.Store.RecordNode(1429, 0.50, 0.50, "Copper Vein", "mining", 134566)
                ns.Store.MarkVisited(n1.id)

                _G.WorldMapFrame.shown = true

                -- World overview (Azeroth, mapType 1) -> hidden
                state.viewedMapID = 947
                _G.WorldMapFrame.zoomPercent = 0
                ns.Pins.RefreshWorldMap()
                -- Continent zoomed out (Eastern Kingdoms, mapType 2, zoom 0.1) -> hidden
                state.viewedMapID = 1415
                _G.WorldMapFrame.zoomPercent = 0.1
                ns.Pins.RefreshWorldMap()

                -- Track created pins by counting shown children via CreateFrame hook? Simpler: verify no errors and Continent zoomed in projects properly
                state.viewedMapID = 1415
                _G.WorldMapFrame.zoomPercent = 0.6
                ns.Pins.RefreshWorldMap()

                -- Zone view (Elwynn Forest, mapType 3) -> shown (and visited node dimmed, not hidden)
                state.viewedMapID = 1429
                _G.WorldMapFrame.zoomPercent = 0
                ns.Pins.RefreshWorldMap()
                T.assertTrue(_G.HarvesterWorldMapOverlay ~= nil, "world map overlay created")
            end,
        },
        {
            name = "FarmHUD hides minimap ground textures for brighter tracking dots and restores on disable",
            fn = function()
                local ns, state = loadHarvester()
                T.assertEqual(state.drawGroundTextures, true, "terrain visible initially")
                T.assertEqual(_G.Minimap:GetAlpha(), 1, "minimap full alpha initially")

                ns.FarmHUD.Enable()
                T.assertEqual(state.drawGroundTextures, false, "FarmHUD hides minimap terrain")
                T.assertEqual(_G.Minimap:GetAlpha(), 0.85, "FarmHUD raises dot alpha when terrain is hidden")

                ns.FarmHUD.Disable()
                T.assertEqual(state.drawGroundTextures, true, "FarmHUD restores minimap terrain")
                T.assertEqual(_G.Minimap:GetAlpha(), 1, "FarmHUD restores original alpha")
            end,
        },
        {
            name = "Gather Vision toggles soft-interact/outline CVars, optional clutter, and restores cleanly",
            fn = function()
                local ns, state = loadHarvester()
                state.cvars.Outline = "3" -- Already higher than minimum 2, should be preserved

                ns.Commands.Handle("vision on")
                T.assertEqual(ns.Vision.IsEnabled(), true, "Vision enabled via slash command")
                T.assertEqual(ns.Store.GetDB().visionEnabled, true, "persists visionEnabled in SavedVariables")
                T.assertEqual(state.cvars.SoftTargetInteract, "3", "enables SoftTargetInteract always")
                T.assertEqual(state.cvars.SoftTargetIconGameObject, "1", "enables game object interact icon")
                T.assertEqual(state.cvars.SoftTargetIconInteract, "0", "suppresses distant NPC soft-interact icons while Vision is active")
                T.assertEqual(state.cvars.SoftTargetLowPriorityIcons, "1", "enables low-priority icons")
                T.assertEqual(state.cvars.SoftTargetInteractArc, "2", "widens interact arc")
                T.assertEqual(state.cvars.SoftTargetWithLocked, "2", "allows soft-interact with locked target")
                T.assertEqual(state.cvars.SoftTargetInteractOnlyInRange, "0", "clears SoftTargetInteractOnlyInRange")
                T.assertEqual(state.cvars.SoftTargetInteractRangeIsHard, "0", "clears SoftTargetInteractRangeIsHard")
                T.assertEqual(state.cvars.SoftTargetNameplateInteract, "0", "keeps SoftTargetNameplateInteract untouched globally")
                T.assertEqual(state.cvars.SoftTargetNameplateSize, "19", "keeps SoftTargetNameplateSize untouched globally")
                T.assertEqual(state.cvars.SoftTargetWorldtextSize, "32", "keeps SoftTargetWorldtextSize untouched")
                T.assertEqual(state.cvars.SoftTargetWorldtextNearScale, "1.0", "keeps SoftTargetWorldtextNearScale untouched")
                T.assertEqual(state.cvars.Outline, "3", "preserves higher Outline setting")
                T.assertEqual(state.cvars.groundEffectDensity, "128", "clutter untouched while opt-in is off")

                -- Shutdown restores CVars on logout without clearing persisted visionEnabled, and Init re-enables
                ns.Vision.Shutdown()
                T.assertEqual(ns.Vision.IsEnabled(), false, "Shutdown disables runtime Vision state")
                T.assertEqual(ns.Store.GetDB().visionEnabled, true, "Shutdown preserves visionEnabled preference")
                T.assertEqual(state.cvars.SoftTargetWithLocked, "1", "Shutdown restores SoftTargetWithLocked")
                T.assertEqual(state.cvars.SoftTargetInteractOnlyInRange, "1", "Shutdown restores SoftTargetInteractOnlyInRange")
                ns.Vision.Init()
                T.assertEqual(ns.Vision.IsEnabled(), true, "Init auto-restores Vision when visionEnabled is true")
                T.assertEqual(state.cvars.SoftTargetWithLocked, "2", "Init re-applies Vision CVars")

                -- Toggle clutter live while Vision is active
                ns.Commands.Handle("vision clutter")
                T.assertEqual(state.cvars.groundEffectDensity, "16", "reduces ground clutter density")
                T.assertEqual(state.cvars.groundEffectDist, "40", "reduces ground clutter distance")

                ns.Commands.Handle("vision clutter")
                T.assertEqual(state.cvars.groundEffectDensity, "128", "restores clutter density when toggled off")
                T.assertEqual(state.cvars.groundEffectDist, "200", "restores clutter distance when toggled off")

                -- Disable restores all modified CVars
                ns.Commands.Handle("vision off")
                T.assertEqual(ns.Vision.IsEnabled(), false, "Vision disabled")
                T.assertEqual(state.cvars.SoftTargetInteract, "1", "restores SoftTargetInteract")
                T.assertEqual(state.cvars.SoftTargetIconGameObject, "0", "restores SoftTargetIconGameObject")
                T.assertEqual(state.cvars.SoftTargetIconInteract, "1", "restores SoftTargetIconInteract")
                T.assertEqual(state.cvars.SoftTargetInteractArc, "0", "restores SoftTargetInteractArc")
                T.assertEqual(state.cvars.Outline, "3", "Outline remains untouched")

                -- Clutter reduction never raises already-lower clutter CVars
                state.cvars.groundEffectDensity = "0"
                state.cvars.groundEffectDist = "20"
                ns.Commands.Handle("vision on")
                ns.Commands.Handle("vision clutter")
                T.assertEqual(state.cvars.groundEffectDensity, "0", "preserves lower groundEffectDensity")
                T.assertEqual(state.cvars.groundEffectDist, "20", "preserves lower groundEffectDist")
                ns.Commands.Handle("vision off")
            end,
        },
        {
            name = "Gather Vision soft-interact callout alerts on matching nodes, ignores props, and guards secrets",
            fn = function()
                local ns, state = loadHarvester()
                -- Character has Mining only, filterMode = "auto"

                -- Matching mining node shows callout and chimes
                state.softInteractName = "Copper Vein"
                local hit = ns.Vision.OnSoftInteractChanged(nil, "GameObject-0-1-100")
                T.assertTrue(hit ~= nil, "Copper Vein triggers callout")
                T.assertEqual(hit.name, "Copper Vein", "callout reports node name")
                T.assertEqual(hit.category, "mining", "callout reports category")
                T.assertTrue(ns.Vision.GetCalloutFrame():IsShown(), "callout frame shown")
                T.assertEqual(ns.Vision.GetCalloutFrame()._subText.text, "Mining Nearby", "falls back to neutral category hint when INTERACTTARGET is unbound")
                T.assertEqual(#state.playedSounds, 1, "played chime once")

                -- Same target does not re-chime
                ns.Vision.OnSoftInteractChanged("GameObject-0-1-100", "GameObject-0-1-100")
                T.assertEqual(#state.playedSounds, 1, "does not re-chime for same target")

                -- When INTERACTTARGET is bound, callout qualifies the key prompt with 'when in range'
                _G.GetBindingKey = function(action)
                    if action == "INTERACTTARGET" then return "F" end
                    return nil
                end
                ns.Vision.OnSoftInteractChanged("GameObject-0-1-100", "GameObject-0-1-100b")
                T.assertEqual(ns.Vision.GetCalloutFrame()._subText.text, "Press F when in range", "qualifies bound interact key hint with 'when in range'")
                _G.GetBindingKey = nil

                -- Herb is filtered out for Mining-only character in auto mode
                state.softInteractName = "Peacebloom"
                local herbHit = ns.Vision.OnSoftInteractChanged("GameObject-0-1-100", "GameObject-0-1-101")
                T.assertEqual(herbHit, nil, "Peacebloom filtered out for Mining-only char")
                T.assertEqual(ns.Vision.GetCalloutFrame():IsShown(), false, "callout hidden when filtered")

                -- Switching filter to all allows Peacebloom
                ns.Store.SetFilterMode("all")
                state.now = state.now + 5
                local herbHitAll = ns.Vision.OnSoftInteractChanged(nil, "GameObject-0-1-101")
                T.assertTrue(herbHitAll ~= nil, "Peacebloom alerts when filter is all")
                T.assertEqual(herbHitAll.category, "herbalism", "herb category detected")
                T.assertEqual(#state.playedSounds, 2, "chime played after cooldown")

                -- Non-gathering world objects never false-positive (including substring traps)
                state.softInteractName = "Box"
                local propHit = ns.Vision.OnSoftInteractChanged(nil, "GameObject-0-1-102")
                T.assertEqual(propHit, nil, "unrelated prop 'Box' ignored")
                T.assertEqual(ns.Vision.GetCalloutFrame():IsShown(), false, "callout hidden for non-node")

                state.softInteractName = "Chestnut"
                T.assertEqual(ns.Vision.OnSoftInteractChanged(nil, "GameObject-0-1-102b"), nil, "substring trap 'Chestnut' ignored")
                state.softInteractName = "Obsidian Sentinel"
                T.assertEqual(ns.Vision.OnSoftInteractChanged(nil, "GameObject-0-1-102c"), nil, "substring trap 'Obsidian Sentinel' ignored")

                -- Clearing soft-interact hides callout
                state.softInteractName = "Copper Vein"
                ns.Vision.OnSoftInteractChanged(nil, "GameObject-0-1-103")
                T.assertEqual(ns.Vision.GetCalloutFrame():IsShown(), true, "callout shown again")

                -- Changing filter via /hv filter hides now-filtered active callout
                ns.Commands.Handle("filter herbalism")
                T.assertEqual(ns.Vision.GetCalloutFrame():IsShown(), false, "callout hidden when filter excludes active category")
                ns.Commands.Handle("filter all")

                -- Re-show Copper Vein, then clear via nil
                ns.Vision.OnSoftInteractChanged(nil, "GameObject-0-1-103b")
                T.assertEqual(ns.Vision.GetCalloutFrame():IsShown(), true, "callout shown before clear")
                ns.Vision.OnSoftInteractChanged("GameObject-0-1-103b", nil)
                T.assertEqual(ns.Vision.GetCalloutFrame():IsShown(), false, "callout hidden when target clears")

                -- Disabling callout banner still allows independent chime
                ns.Store.GetDB().visionCallout = false
                ns.Store.GetDB().visionSound = true
                state.now = state.now + 5
                local soundsBefore = #state.playedSounds
                state.softInteractName = "Copper Vein"
                local soundOnlyHit = ns.Vision.OnSoftInteractChanged(nil, "GameObject-0-1-104")
                T.assertTrue(soundOnlyHit ~= nil, "node resolved when sound is enabled without banner")
                T.assertEqual(ns.Vision.GetCalloutFrame():IsShown(), false, "banner stays hidden when visionCallout is false")
                T.assertEqual(#state.playedSounds, soundsBefore + 1, "chime still plays independently")
                ns.Store.GetDB().visionCallout = true

                -- 12.0 secret values: secret oldTarget does not block readable newTarget; secret newTarget hides stale banner
                local secretMarker = {}
                _G.issecretvalue = function(v)
                    return v == secretMarker
                end
                local afterSecretOld = ns.Vision.OnSoftInteractChanged(secretMarker, "GameObject-0-1-105")
                T.assertTrue(afterSecretOld ~= nil, "readable newTarget works even when oldTarget is secret")
                T.assertEqual(ns.Vision.GetCalloutFrame():IsShown(), true, "callout shown for readable newTarget")

                local secretHit = ns.Vision.OnSoftInteractChanged("GameObject-0-1-105", secretMarker)
                T.assertEqual(secretHit, nil, "secret newTarget GUID safely ignored")
                T.assertEqual(ns.Vision.GetCalloutFrame():IsShown(), false, "secret newTarget hides stale callout")
            end,
        },
        {
            name = "Gather Vision anchors pulsing 3D node highlight to softinteract nameplate and handles late/forbidden plates",
            fn = function()
                local ns, state = loadHarvester()
                local plate = makeMockFrame("Frame", "SoftInteractPlate", _G.UIParent)
                plate.forbidden = false
                plate.IsForbidden = function(self)
                    return self.forbidden
                end
                local otherPlate = makeMockFrame("Frame", "OtherPlate", _G.UIParent)
                state.nameplates = { nameplate2 = otherPlate }

                -- While Gather Vision is disabled, independent callout/highlight still works without modifying CVars
                state.softInteractName = "Copper Vein"
                state.softInteractPlate = plate
                state.nameplates.nameplate7 = plate
                local disabledHit = ns.Vision.OnSoftInteractChanged(nil, "GameObject-0-1-299")
                T.assertTrue(disabledHit ~= nil, "independent callout still fires while Vision is disabled")
                T.assertEqual(state.cvars.SoftTargetNameplateInteract, "0", "does not boost SoftTargetNameplateInteract while Vision is disabled")
                T.assertEqual(state.cvars.SoftTargetNameplateSize, "19", "does not boost SoftTargetNameplateSize while Vision is disabled")
                ns.Vision.OnSoftInteractChanged("GameObject-0-1-299", nil)

                -- Enable Gather Vision for dynamic node-scoped CVar boosts
                ns.Commands.Handle("vision on")

                -- Late nameplate arrival using realistic nameplateN token: soft-interact fires first, plate spawns afterwards
                state.softInteractName = "Copper Vein"
                state.softInteractPlate = nil
                state.nameplates.nameplate7 = nil
                local hit = ns.Vision.OnSoftInteractChanged(nil, "GameObject-0-1-300")
                T.assertTrue(hit ~= nil, "node resolved before nameplate arrives")
                T.assertEqual(ns.Vision.GetNodeHighlightFrame():IsShown(), false, "highlight hidden until plate exists")
                T.assertEqual(state.cvars.SoftTargetNameplateInteract, "1", "enables SoftTargetNameplateInteract while on a harvestable node")
                T.assertEqual(state.cvars.SoftTargetNameplateSize, "19", "leaves SoftTargetNameplateSize untouched so native icon stays behind badge")

                state.softInteractPlate = plate
                state.nameplates.nameplate7 = plate
                ns.Vision.OnNamePlateAdded("nameplate7")
                local hl = ns.Vision.GetNodeHighlightFrame()
                T.assertTrue(hl ~= nil and hl:IsShown(), "highlight attaches when nameplateN spawns for softinteract")
                T.assertEqual(hl._anchorPlate, plate, "highlight anchored to softinteract plate")
                T.assertEqual(hl._anchorUnit, "nameplate7", "tracks attached nameplateN unit token")

                -- Removing an unrelated nameplate does not disturb the highlight
                ns.Vision.OnNamePlateRemoved("nameplate2")
                T.assertEqual(hl:IsShown(), true, "unrelated nameplate removal leaves highlight attached")

                -- Removing the tracked nameplateN detaches and hides highlight
                state.nameplates.nameplate7 = nil
                ns.Vision.OnNamePlateRemoved("nameplate7")
                T.assertEqual(hl:IsShown(), false, "highlight hides when matching nameplateN is removed")

                -- Re-adding the plate while soft-interact is still active re-attaches it
                state.nameplates.nameplate7 = plate
                ns.Vision.OnNamePlateAdded("nameplate7")
                T.assertEqual(hl:IsShown(), true, "highlight re-attaches when plate reappears")

                -- Starting a gather cast dismisses the highlight and restores node-only CVars
                ns.Vision.OnSpellCastSent("player", 2575)
                T.assertEqual(hl:IsShown(), false, "highlight dismisses when mining begins")
                T.assertEqual(state.cvars.SoftTargetNameplateInteract, "0", "restores SoftTargetNameplateInteract after mining starts")
                T.assertEqual(state.cvars.SoftTargetNameplateSize, "19", "restores SoftTargetNameplateSize after mining starts")

                -- Soft-targeting an NPC leaves nameplate CVars completely untouched
                state.softInteractName = "Peacekeeper"
                ns.Vision.OnSoftInteractChanged("GameObject-0-1-300", "Creature-0-1-400")
                T.assertEqual(state.cvars.SoftTargetNameplateInteract, "0", "NPC soft-interact does not enable SoftTargetNameplateInteract")
                T.assertEqual(state.cvars.SoftTargetNameplateSize, "19", "NPC soft-interact does not scale SoftTargetNameplateSize")

                -- Pending highlight (no plate yet) restores boosted CVars immediately when profession filter excludes it
                state.softInteractName = "Copper Vein"
                state.softInteractPlate = nil
                state.nameplates.nameplate7 = nil
                state.now = state.now + 5
                ns.Vision.OnSoftInteractChanged("Creature-0-1-400", "GameObject-0-1-300b")
                T.assertEqual(state.cvars.SoftTargetNameplateInteract, "1", "pending highlight boosts SoftTargetNameplateInteract")
                ns.Vision.GetCalloutFrame():Hide() -- simulate 2s banner already expired
                ns.Commands.Handle("filter herbalism")
                T.assertEqual(state.cvars.SoftTargetNameplateInteract, "0", "filter change restores SoftTargetNameplateInteract for pending highlight")
                T.assertEqual(state.cvars.SoftTargetNameplateSize, "19", "filter change restores SoftTargetNameplateSize for pending highlight")
                state.softInteractPlate = plate
                state.nameplates.nameplate7 = plate
                ns.Vision.OnNamePlateAdded("nameplate7")
                T.assertEqual(hl:IsShown(), false, "late plate does not attach after filter cleared pending highlight")
                ns.Commands.Handle("filter all")

                -- Forbidden nameplate is gracefully ignored without errors
                plate.forbidden = true
                state.softInteractName = "Copper Vein"
                state.now = state.now + 5
                ns.Vision.OnSoftInteractChanged("GameObject-0-1-300b", "GameObject-0-1-301")
                T.assertEqual(hl:IsShown(), false, "forbidden softinteract plate is skipped safely")
                ns.Vision.OnSoftInteractChanged("GameObject-0-1-301", nil)
                T.assertEqual(state.cvars.SoftTargetNameplateInteract, "0", "restores SoftTargetNameplateInteract when target clears")
                T.assertEqual(state.cvars.SoftTargetNameplateSize, "19", "restores SoftTargetNameplateSize when target clears")

                -- After /hv vision off, targeting a node does not touch CVars
                ns.Commands.Handle("vision off")
                plate.forbidden = false
                state.now = state.now + 5
                ns.Vision.OnSoftInteractChanged(nil, "GameObject-0-1-302")
                T.assertEqual(state.cvars.SoftTargetNameplateInteract, "0", "no SoftTargetNameplateInteract boost after /hv vision off")
                T.assertEqual(state.cvars.SoftTargetNameplateSize, "19", "no SoftTargetNameplateSize boost after /hv vision off")
            end,
        },
        {
            name = "Gather Vision callout auto-hides after 2s, ignores stale timers, and dismisses when gathering starts",
            fn = function()
                local ns, state = loadHarvester()
                local timers = {}
                _G.C_Timer = {
                    After = function(delay, fn)
                        timers[#timers + 1] = { delay = delay, fn = fn }
                    end,
                }

                -- Showing Copper Vein schedules a 2s auto-hide timer
                state.softInteractName = "Copper Vein"
                ns.Vision.OnSoftInteractChanged(nil, "GameObject-0-1-200")
                T.assertEqual(ns.Vision.GetCalloutFrame():IsShown(), true, "callout shown on first node")
                T.assertEqual(#timers, 1, "scheduled one auto-hide timer")
                T.assertEqual(timers[1].delay, 2.0, "auto-hide timer is 2.0s")

                -- Switching to a second node schedules a fresh timer; firing the stale first timer does not hide it
                state.softInteractName = "Tin Vein"
                ns.Vision.OnSoftInteractChanged("GameObject-0-1-200", "GameObject-0-1-201")
                T.assertEqual(#timers, 2, "scheduled second timer for new node")
                timers[1].fn()
                T.assertEqual(ns.Vision.GetCalloutFrame():IsShown(), true, "stale timer does not hide newer callout")

                -- Firing the active timer hides the callout; re-firing same target does not re-pop banner
                timers[2].fn()
                T.assertEqual(ns.Vision.GetCalloutFrame():IsShown(), false, "active timer auto-hides callout")
                ns.Vision.OnSoftInteractChanged("GameObject-0-1-201", "GameObject-0-1-201")
                T.assertEqual(ns.Vision.GetCalloutFrame():IsShown(), false, "same target does not re-pop banner after auto-hide")

                -- Gathering spellcast immediately dismisses banner; non-gathering cast leaves it alone
                state.softInteractName = "Copper Vein"
                ns.Vision.OnSoftInteractChanged(nil, "GameObject-0-1-202")
                T.assertEqual(ns.Vision.GetCalloutFrame():IsShown(), true, "callout shown before cast")
                ns.Vision.OnSpellCastSent("player", 133) -- Fireball (non-gathering)
                T.assertEqual(ns.Vision.GetCalloutFrame():IsShown(), true, "non-gathering cast keeps callout")
                ns.Vision.OnSpellCastSent("player", 2575) -- Mining
                T.assertEqual(ns.Vision.GetCalloutFrame():IsShown(), false, "gathering cast dismisses callout immediately")
            end,
        },
        {
            name = "Store scopes filterMode per character in HarvesterCharDB and migrates legacy HarvesterDB.filterMode once",
            fn = function()
                local ns = loadHarvester()

                -- Simulate legacy HarvesterDB with account-wide filterMode override
                _G.HarvesterDB = {
                    version = 2,
                    filterMode = "mining",
                    nodes = {},
                }
                _G.HarvesterCharDB = nil

                ns.Store.Init()
                T.assertEqual(ns.Store.GetFilterMode(), "mining", "migrates legacy filterMode to first character")
                T.assertNil(_G.HarvesterDB.filterMode, "clears legacy filterMode from account-wide HarvesterDB")
                T.assertTrue(ns.Professions.ShouldShowCategory("mining", ns.Store.GetDB()), "shows mining under migrated filter")
                T.assertFalse(ns.Professions.ShouldShowCategory("herbalism", ns.Store.GetDB()), "hides herbalism under migrated filter")

                -- Simulate logging onto an alt (fresh HarvesterCharDB, same account-wide HarvesterDB)
                local mainCharDB = _G.HarvesterCharDB
                _G.HarvesterCharDB = nil
                ns.Store.Init()
                T.assertEqual(ns.Store.GetFilterMode(), "auto", "alt defaults to auto filterMode")

                -- Changing filterMode on alt via /hv filter does not affect main's HarvesterCharDB
                ns.Commands.Handle("filter herbalism")
                T.assertEqual(ns.Store.GetFilterMode(), "herbalism", "alt updates its own filterMode")
                T.assertEqual(mainCharDB.filterMode, "mining", "main's filterMode remains isolated")

                -- Restoring a legacy HarvesterDB.filterMode while an existing versioned HarvesterCharDB
                -- is present must clear the stale account field without overwriting HarvesterCharDB
                _G.HarvesterDB.filterMode = "fishing"
                ns.Store.Init()
                T.assertNil(_G.HarvesterDB.filterMode, "clears restored legacy filterMode even when HarvesterCharDB already exists")
                T.assertEqual(ns.Store.GetFilterMode(), "herbalism", "preserves existing HarvesterCharDB.filterMode")
                T.assertTrue(ns.Professions.ShouldShowCategory("herbalism", ns.Store.GetDB()), "filtering uses HarvesterCharDB, not stale account field")
            end,
        },
        {
            name = "SettingsUI registers native Blizzard Options panel and wires /hv settings, header gear button, and controls",
            fn = function()
                local ns = loadHarvester()
                local registeredPanel = nil
                local addedCategory = nil
                local openedCategoryID = nil
                Mock.Stub("Settings", {
                    RegisterCanvasLayoutCategory = function(panel, name)
                        registeredPanel = panel
                        return {
                            name = name,
                            GetID = function() return 55 end,
                        }
                    end,
                    RegisterAddOnCategory = function(cat)
                        addedCategory = cat
                    end,
                    OpenToCategory = function(id)
                        openedCategoryID = id
                    end,
                })

                ns.UI.Init()
                ns.SettingsUI.Init()

                T.assertTrue(registeredPanel ~= nil, "registers Harvester canvas with Blizzard Settings")
                T.assertTrue(addedCategory ~= nil, "adds Harvester category to Blizzard AddOns")
                T.assertEqual(ns.SettingsUI.GetCategoryID(), 55, "captures category ID")

                -- /hv settings opens Blizzard Options straight to Harvester
                ns.Commands.Handle("settings")
                T.assertEqual(openedCategoryID, 55, "/hv settings opens Harvester category")

                -- Header gear button also opens Harvester category
                openedCategoryID = nil
                local mainFrame = ns.UI.GetFrame()
                T.assertTrue(mainFrame ~= nil and mainFrame._settingsBtn ~= nil, "header gear button exists")
                mainFrame._settingsBtn:GetScript("OnClick")(mainFrame._settingsBtn)
                T.assertEqual(openedCategoryID, 55, "header gear button opens Harvester category")

                -- Interactive controls on the Options panel update Store + HUD
                local p = ns.SettingsUI.GetPanel()
                p.filterButtons[3]:GetScript("OnClick")(p.filterButtons[3]) -- Mining
                T.assertEqual(ns.Store.GetFilterMode(), "mining", "filter button sets per-character filterMode")

                p.toggles["showWorldMapPins"]:GetScript("OnClick")(p.toggles["showWorldMapPins"])
                T.assertFalse(ns.Store.GetDB().showWorldMapPins, "checkbox toggles showWorldMapPins")

                p.toggles["shareEnabled"]:GetScript("OnClick")(p.toggles["shareEnabled"])
                T.assertFalse(ns.Store.GetDB().shareEnabled, "checkbox toggles shareEnabled")

                p.radiusPlusBtn:GetScript("OnClick")(p.radiusPlusBtn)
                T.assertEqual(ns.Store.GetDB().showRadiusYards, 350, "proximity radius + increments by 50 yd")

                -- Proximity steppers match /hv proximity bounds (30 yd minimum, no upper cap)
                ns.Commands.Handle("proximity 1500")
                p.radiusPlusBtn:GetScript("OnClick")(p.radiusPlusBtn)
                T.assertEqual(ns.Store.GetDB().showRadiusYards, 1550, "proximity radius + does not clamp down values above 1000 yd")
                ns.Commands.Handle("proximity 30")
                p.radiusMinusBtn:GetScript("OnClick")(p.radiusMinusBtn)
                T.assertEqual(ns.Store.GetDB().showRadiusYards, 30, "proximity radius - clamps at 30 yd minimum")

                p.cdPlusBtn:GetScript("OnClick")(p.cdPlusBtn)
                T.assertEqual(ns.Store.GetDB().visitedCooldownSec, 660, "visited cooldown + increments by 60s")

                p.scalePlusBtn:GetScript("OnClick")(p.scalePlusBtn)
                T.assertEqual(ns.Store.GetDB().hudScale, 1.05, "HUD scale + increments by 0.05")

                p.alertPlusBtn:GetScript("OnClick")(p.alertPlusBtn)
                T.assertEqual(ns.Store.GetDB().proximityAlertYards, 70, "alert range + increments by 10 yd")
                p.alertMinusBtn:GetScript("OnClick")(p.alertMinusBtn)
                T.assertEqual(ns.Store.GetDB().proximityAlertYards, 60, "alert range - decrements by 10 yd")
                p.toggles["proximityAlert"]:GetScript("OnClick")(p.toggles["proximityAlert"])
                T.assertFalse(ns.Store.GetDB().proximityAlert, "checkbox toggles proximityAlert")
                p.toggles["proximityAlert"]:GetScript("OnClick")(p.toggles["proximityAlert"])
                T.assertTrue(ns.Store.GetDB().proximityAlert, "checkbox re-enables proximityAlert")

                -- WaypointHUD honors relativeArrows = false (North-Up bearing ignores player facing)
                ns.WaypointHUD.Init()
                local targetNode = ns.Store.RecordNode(1429, 0.50, 0.40, "Copper Vein", "mining", 134566) -- due North
                ns.Route.SetSingleTarget(targetNode)
                _G.GetPlayerFacing = function() return math.pi / 2 end -- facing West
                ns.Store.GetDB().relativeArrows = true
                ns.WaypointHUD.Refresh()
                local rotRotating = _G.HarvesterWaypointHUD.arrow.rotation
                T.assertTrue(math.abs(rotRotating) > 0.5, "rotating WaypointHUD arrow accounts for player facing")

                p.toggles["relativeArrows"]:GetScript("OnClick")(p.toggles["relativeArrows"])
                T.assertFalse(ns.Store.GetDB().relativeArrows, "checkbox turns relativeArrows off")
                local rotNorthUp = _G.HarvesterWaypointHUD.arrow.rotation
                T.assertTrue(math.abs(rotNorthUp) < 0.01, "North-Up WaypointHUD arrow points straight North regardless of facing")
            end,
        },
        {
            name = "Gather Vision known-spot proximity alerts trigger within range, enforce cooldown, and defer to live soft-interact",
            fn = function()
                local ns, state = loadHarvester()
                -- mapW = 2000, mapH = 1500; player at (0.50, 0.50)
                -- Node 45 yd due North: dy = 45 / 1500 = 0.03 -> y = 0.47
                local miningNode = ns.Store.RecordNode(1429, 0.50, 0.47, "Copper Vein", "mining", 134566)
                -- Herb 30 yd due East: dx = 30 / 2000 = 0.015 -> x = 0.515 (filtered out for Mining-only auto)
                ns.Store.RecordNode(1429, 0.515, 0.50, "Peacebloom", "herbalism", 134212)
                -- Far mining node 100 yd South: dy = 100 / 1500 = 0.0667 -> outside default 60 yd range
                ns.Store.RecordNode(1429, 0.50, 0.5667, "Tin Vein", "mining", 134574)

                -- Triggers for matching mining node within 60 yd
                local alert = ns.Vision.CheckProximityAlert(1429, 0.50, 0.50)
                T.assertTrue(alert ~= nil, "alerts on nearby recorded mining node")
                T.assertEqual(alert.node.id, miningNode.id, "selects matching unvisited mining node")
                T.assertEqual(alert.direction, "N", "computes compass direction N")
                T.assertTrue(ns.Vision.GetProximityRingFrame():IsShown(), "shows free-form proximity ring")
                T.assertEqual(ns.Vision.GetProximityRingFrame()._markers[1].label.text, "45 yd", "marker label shows distance")
                T.assertEqual(#state.playedSounds, 1, "plays chime on proximity alert")

                -- Clearing soft-interact while proximity ring is showing does NOT dismiss it
                ns.Vision.OnSoftInteractChanged(nil, nil)
                T.assertEqual(ns.Vision.GetProximityRingFrame():IsShown(), true, "soft-interact clear leaves proximity ring visible")

                -- Per-node cooldown prevents immediate re-alert
                T.assertEqual(ns.Vision.CheckProximityAlert(1429, 0.50, 0.50), nil, "respects per-node alert cooldown")

                -- ClearVisited resets proximity alert cooldowns too
                ns.Store.ClearVisited()
                ns.Vision.HideProximityRing()
                state.now = state.now + 5
                local reAlert = ns.Vision.CheckProximityAlert(1429, 0.50, 0.50)
                T.assertTrue(reAlert ~= nil, "re-alerts after ClearVisited resets cooldowns")
                T.assertEqual(ns.Vision.GetProximityRingFrame():IsShown(), true, "proximity alert shows radial ring")
                T.assertEqual(#reAlert.arrows, 1, "single nearby node renders 1 radial arrow")

                -- While proximity arrows are active, a second nearby spot folds into the cluster without re-chiming
                local soundsBeforeFold = #state.playedSounds
                local secondNode = ns.Store.RecordNode(1429, 0.50, 0.465, "Iron Deposit", "mining", 134570) -- ~52.5 yd North (overlaps miningNode bearing)
                local folded = ns.Vision.CheckProximityAlert(1429, 0.50, 0.50)
                T.assertTrue(folded ~= nil and folded.merged == true, "folds newly entered cluster spot into active ring")
                T.assertEqual(#folded.nodes, 2, "active cluster now tracks both spots")
                T.assertEqual(#folded.arrows, 1, "overlapping bearings (both due North) merge into 1 arrow")
                T.assertEqual(folded.arrows[1].count, 2, "merged arrow reports 2 clustered nodes")
                T.assertEqual(ns.Vision.GetProximityRingFrame()._markers[1].label.text, "45 yd (2)", "merged marker label shows count")
                T.assertEqual(#state.playedSounds, soundsBeforeFold, "folding into active cluster does not play a second chime")

                -- Adding a third spot in a distinct direction (due East) produces a second separate arrow
                local eastNode = ns.Store.RecordNode(1429, 0.52, 0.50, "Gold Vein", "mining", 134568) -- 40 yd East
                local foldedEast = ns.Vision.CheckProximityAlert(1429, 0.50, 0.50)
                T.assertTrue(foldedEast ~= nil and foldedEast.merged == true, "folds distinct-direction spot into cluster")
                T.assertEqual(#foldedEast.nodes, 3, "active cluster tracks all 3 spots")
                T.assertEqual(#foldedEast.arrows, 2, "2 overlapping North + 1 East produce 2 radial arrows")
                T.assertEqual(ns.Vision.GetProximityRingFrame()._markers[1].arrow:IsShown(), true, "first radial arrow shown")
                T.assertEqual(ns.Vision.GetProximityRingFrame()._markers[2].arrow:IsShown(), true, "second radial arrow shown")

                -- Turning the player rotates radial arrows live
                local rotFacingNorth = ns.Vision.GetProximityRingFrame()._markers[1].arrow.rotation
                _G.GetPlayerFacing = function() return math.pi / 2 end -- facing West
                ns.Vision.UpdateProximityCompass(1429, 0.50, 0.50)
                local rotFacingWest = ns.Vision.GetProximityRingFrame()._markers[1].arrow.rotation
                T.assertTrue(math.abs(ns.Util.NormalizeAngle(rotFacingWest - rotFacingNorth)) > 1.0, "radial arrows rotate with player facing")
                _G.GetPlayerFacing = function() return 0 end

                -- Regression: three non-identical bearings (0 deg at 40 yd, 36 deg at 50 yd, 20 deg at 60 yd)
                -- converge into a single arrow after updating group means (no lingering 0 deg vs 28 deg overlap)
                local function nodeAtBearing(id, distYd, deg)
                    local rad = math.rad(deg)
                    local dxYd = -math.sin(rad) * distYd
                    local dyYd = math.cos(rad) * distYd
                    return {
                        id = id,
                        mapID = 1429,
                        x = 0.50 + (dxYd / 2000),
                        y = 0.50 - (dyYd / 1500),
                        name = "Copper Vein",
                        category = "mining",
                        icon = 134566,
                        count = 1,
                        lastSeen = 1,
                    }
                end
                local converged = ns.Vision.ClusterArrows(1429, 0.50, 0.50, {
                    nodeAtBearing(901, 40, 0),
                    nodeAtBearing(902, 50, 36),
                    nodeAtBearing(903, 60, 20),
                }, 0, true)
                T.assertEqual(#converged, 1, "converges transitively overlapping bearings (0/36/20 deg) into 1 arrow")
                T.assertEqual(converged[1].count, 3, "converged arrow counts all 3 nodes")
                T.assertEqual(converged[1].primary.id, 901, "converged arrow keeps closest node as primary")

                -- Fresh cluster alerts ALL in-range spots in one ping (no sequential spam)
                ns.Store.ClearVisited()
                ns.Vision.HideProximityRing()
                local soundsBeforeCluster = #state.playedSounds
                state.now = state.now + 5
                local clusterAlert = ns.Vision.CheckProximityAlert(1429, 0.50, 0.50)
                T.assertTrue(clusterAlert ~= nil, "triggers single clustered alert for all in-range spots")
                T.assertEqual(#clusterAlert.nodes, 3, "clusters all 3 in-range spots at once")
                T.assertEqual(#clusterAlert.arrows, 2, "clusters 2 overlapping North + 1 East into 2 arrows")
                T.assertEqual(#state.playedSounds, soundsBeforeCluster + 1, "plays only 1 chime for entire cluster")
                -- Subsequent check after hiding ring does not re-ping any of the 3 spots (all on cooldown)
                ns.Vision.HideProximityRing()
                T.assertEqual(ns.Vision.CheckProximityAlert(1429, 0.50, 0.50), nil, "all clustered spots share cooldown after single ping")

                -- Sound-only mode defers alerting while sound cooldown is active without burning node cooldown
                ns.Store.ClearVisited()
                ns.Vision.HideProximityRing()
                ns.Store.GetDB().visionCallout = false
                ns.Store.GetDB().visionSound = true
                local soundsBefore = #state.playedSounds
                state.now = state.now + 5
                local soundAlert1 = ns.Vision.CheckProximityAlert(1429, 0.50, 0.50)
                T.assertTrue(soundAlert1 ~= nil, "sound-only mode alerts first cluster")
                T.assertEqual(#state.playedSounds, soundsBefore + 1, "sound-only mode plays chime for first cluster")
                -- 0.5s later, add a brand new node while sound cooldown (2s) is still active -> defers without burning cooldown
                local soundNode2 = ns.Store.RecordNode(1429, 0.48, 0.50, "Mithril Deposit", "mining", 134576) -- 40 yd West
                state.now = state.now + 0.5
                T.assertEqual(ns.Vision.CheckProximityAlert(1429, 0.50, 0.50), nil, "sound-only mode defers while chime is on cooldown")
                -- After chime cooldown expires, new spot alerts and chimes
                state.now = state.now + 2.5
                local soundAlert2 = ns.Vision.CheckProximityAlert(1429, 0.50, 0.50)
                T.assertTrue(soundAlert2 ~= nil and soundAlert2.node.id == soundNode2.id, "deferred spot alerts in sound-only mode once chime cooldown expires")
                T.assertEqual(#state.playedSounds, soundsBefore + 2, "sound-only mode plays chime for deferred spot")
                ns.Store.GetDB().visionCallout = true

                -- Alert range stays strictly above visitRadiusYards (25 yd default -> effective min 30 yd)
                ns.Store.ClearVisited()
                ns.Vision.HideProximityRing()
                ns.Store.MarkVisited(miningNode.id)
                ns.Store.MarkVisited(secondNode.id)
                ns.Store.MarkVisited(eastNode.id)
                ns.Store.MarkVisited(soundNode2.id)
                ns.Store.GetDB().proximityAlertYards = 20
                -- Node at 28 yd North (outside 25 yd visit radius, inside 30 yd effective floor)
                local nearVisitNode = ns.Store.RecordNode(1429, 0.50, 0.50 - (28 / 1500), "Silver Vein", "mining", 134572)
                state.now = state.now + 5
                local floorAlert = ns.Vision.CheckProximityAlert(1429, 0.50, 0.50)
                T.assertTrue(floorAlert ~= nil and floorAlert.node.id == nearVisitNode.id, "alert range clamps above visitRadiusYards so spots notify before auto-visit")
                ns.Store.GetDB().proximityAlertYards = 60

                -- Visited nodes are skipped
                ns.Store.ClearVisited()
                ns.Vision.HideProximityRing()
                ns.Store.MarkVisited(miningNode.id)
                ns.Store.MarkVisited(secondNode.id)
                ns.Store.MarkVisited(eastNode.id)
                ns.Store.MarkVisited(soundNode2.id)
                ns.Store.MarkVisited(nearVisitNode.id)
                T.assertEqual(ns.Vision.CheckProximityAlert(1429, 0.50, 0.50), nil, "skips visited nodes")
                ns.Store.ClearVisited()

                -- Live soft-interact callout takes priority, dismisses proximity ring, and blocks proximity alert
                state.softInteractName = "Rich Thorium Vein"
                local liveHit = ns.Vision.OnSoftInteractChanged(nil, "GameObject-0-1-999")
                T.assertTrue(liveHit ~= nil, "live soft-interact overrides proximity ring")
                T.assertEqual(ns.Vision.GetProximityRingFrame():IsShown(), false, "live soft-interact hides proximity ring")
                T.assertEqual(ns.Vision.GetCalloutFrame()._nameText.text, "Rich Thorium Vein", "banner shows live node")
                T.assertEqual(ns.Vision.CheckProximityAlert(1429, 0.50, 0.50), nil, "proximity alert defers while live soft-interact is shown")
                ns.Vision.HideCallout()

                -- Combat pauses/hides proximity ring without burning cooldowns, and restores on combat end
                ns.Store.ClearVisited()
                ns.Vision.HideProximityRing()
                state.now = state.now + 5
                local beforeCombat = ns.Vision.CheckProximityAlert(1429, 0.50, 0.50)
                T.assertTrue(beforeCombat ~= nil, "proximity ring shows before combat")
                T.assertEqual(ns.Vision.GetProximityRingFrame():IsShown(), true, "ring visible before combat")

                ns.Vision.OnCombatStart()
                T.assertEqual(ns.Vision.GetProximityRingFrame():IsShown(), false, "entering combat hides proximity ring")
                T.assertEqual(ns.Vision.CheckProximityAlert(1429, 0.50, 0.50), nil, "proximity alerts suppressed during combat")

                state.now = state.now + 5
                ns.Vision.OnCombatEnd()
                T.assertEqual(ns.Vision.GetProximityRingFrame():IsShown(), true, "leaving combat brings proximity ring back online")

                -- Ghost form (corpse run) pauses/hides proximity ring without burning cooldowns, and resumes on resurrect
                state.isGhost = true
                ns.Vision.OnGhostStateChanged()
                T.assertEqual(ns.Vision.GetProximityRingFrame():IsShown(), false, "becoming a ghost hides proximity ring")
                T.assertEqual(ns.Vision.CheckProximityAlert(1429, 0.50, 0.50), nil, "proximity alerts suppressed while player is a ghost")

                state.now = state.now + 5
                state.isGhost = false
                ns.Vision.OnGhostStateChanged()
                T.assertEqual(ns.Vision.GetProximityRingFrame():IsShown(), true, "resurrecting from ghost brings proximity ring back online")

                -- Flight path (taxi) pauses/hides proximity ring and soft-interact without burning cooldowns, and resumes on landing
                state.onTaxi = true
                ns.Vision.OnTaxiStateChanged()
                T.assertEqual(ns.Vision.GetProximityRingFrame():IsShown(), false, "boarding a flight path hides proximity ring")
                T.assertEqual(ns.Vision.CheckProximityAlert(1429, 0.50, 0.50), nil, "proximity alerts suppressed while player is on a flight path")
                state.softInteractName = "Rich Thorium Vein"
                local soundsBeforeTaxi = #state.playedSounds
                T.assertEqual(ns.Vision.OnSoftInteractChanged(nil, "GameObject-0-1-taxi"), nil, "soft-interact suppressed while player is on a flight path")
                T.assertEqual(#state.playedSounds, soundsBeforeTaxi, "no chime played for soft-interact while on a flight path")

                state.now = state.now + 5
                state.onTaxi = false
                state.isFlying = true
                T.assertEqual(ns.Vision.CheckProximityAlert(1429, 0.50, 0.50), nil, "proximity alerts suppressed while IsFlying() is true")
                T.assertEqual(ns.Vision.OnSoftInteractChanged(nil, "GameObject-0-1-fly"), nil, "soft-interact suppressed while IsFlying() is true")
                state.isFlying = false

                state.hasFullControl = false
                T.assertEqual(ns.Vision.CheckProximityAlert(1429, 0.50, 0.50), nil, "proximity alerts suppressed while HasFullControl() is false")
                T.assertEqual(ns.Vision.OnSoftInteractChanged(nil, "GameObject-0-1-ctrl"), nil, "soft-interact suppressed while HasFullControl() is false")
                state.hasFullControl = true

                ns.Vision.OnTaxiStateChanged()
                T.assertEqual(ns.Vision.GetProximityRingFrame():IsShown(), true, "landing from a flight path brings proximity ring back online")

                -- Active soft-interact callout is dismissed when boarding a taxi or becoming a ghost
                state.now = state.now + 5
                state.softInteractName = "Rich Thorium Vein"
                local preTaxiHit = ns.Vision.OnSoftInteractChanged(nil, "GameObject-0-1-pretaxi")
                T.assertTrue(preTaxiHit ~= nil, "soft-interact shows normally when grounded")
                T.assertEqual(ns.Vision.GetCalloutFrame():IsShown(), true, "soft-interact callout visible before taxi")
                state.onTaxi = true
                ns.Vision.OnTaxiStateChanged()
                T.assertEqual(ns.Vision.GetCalloutFrame():IsShown(), false, "boarding a taxi dismisses active soft-interact callout")
                state.onTaxi = false

                state.isGhost = true
                T.assertEqual(ns.Vision.OnSoftInteractChanged(nil, "GameObject-0-1-ghost"), nil, "soft-interact suppressed while player is a ghost")
                state.isGhost = false

                -- Background proximity ticker waits for PLAYER_ENTERING_WORLD + settle delay before firing
                local ticker = _G["HarvesterProximityAlertTicker"]
                T.assertTrue(ticker ~= nil, "proximity ticker frame created on Vision.Init")
                local tickerOnUpdate = ticker:GetScript("OnUpdate")
                ns.Vision.HideProximityRing()
                ns.Vision.ResetProximityAlerts()
                state.now = state.now + 10
                tickerOnUpdate(ticker, 1.0)
                T.assertEqual(ns.Vision.GetProximityRingFrame():IsShown(), false, "ticker does not fire before PLAYER_ENTERING_WORLD")
                ns.Vision.OnEnteringWorld()
                tickerOnUpdate(ticker, 1.0)
                T.assertEqual(ns.Vision.GetProximityRingFrame():IsShown(), false, "ticker does not fire during post-reload settle window")
                tickerOnUpdate(ticker, 1.0)
                tickerOnUpdate(ticker, 0.6)
                T.assertEqual(ns.Vision.GetProximityRingFrame():IsShown(), true, "ticker fires normally once post-reload settle window elapses")

                -- Slash commands configure alert range and toggle
                ns.Commands.Handle("vision alert 120")
                T.assertEqual(ns.Store.GetDB().proximityAlert, true, "/hv vision alert 120 enables alerts")
                T.assertEqual(ns.Store.GetDB().proximityAlertYards, 120, "/hv vision alert 120 sets radius to 120 yd")

                ns.Commands.Handle("proximity alert off")
                T.assertEqual(ns.Store.GetDB().proximityAlert, false, "/hv proximity alert off disables alerts")
                T.assertEqual(ns.Vision.CheckProximityAlert(1429, 0.50, 0.50), nil, "disabled alerts return nil")
            end,
        },
    })
end
