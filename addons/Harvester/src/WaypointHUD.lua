local _, ns = ...
---@type string, HarvesterNS

local WaypointHUD = {}
ns.WaypointHUD = WaypointHUD

local Safe = POBCore.Safe

local hudFrame = nil
local lastSuperTrackedNodeId = nil
---@type { mapID: integer, x: number, y: number }?
local lastSuperTrackedCoord = nil

local ORBIT_RADIUS = 30
local ARROW_TEXTURE = "Interface\\Minimap\\MinimapArrow"

local function matchesOurUserWaypoint()
    if not lastSuperTrackedCoord then
        return false
    end
    if not C_Map or not C_Map.GetUserWaypoint then
        return true
    end
    local cur = C_Map.GetUserWaypoint()
    if not cur or cur.uiMapID ~= lastSuperTrackedCoord.mapID then
        return false
    end
    local pos = cur.position
    if not pos then
        return false
    end
    local cx, cy = nil, nil
    if pos.GetXY then
        cx, cy = pos:GetXY()
    else
        cx, cy = pos.x, pos.y
    end
    if not cx or not cy then
        return false
    end
    return math.abs(cx - lastSuperTrackedCoord.x) <= 0.0005 and math.abs(cy - lastSuperTrackedCoord.y) <= 0.0005
end

local function syncNativeSuperTrack(node)
    local db = ns.Store.GetDB()
    if not db.syncSuperTrack then
        return
    end
    if not node then
        if lastSuperTrackedNodeId ~= nil then
            WaypointHUD.ClearSuperTrack()
        end
        return
    end
    if lastSuperTrackedNodeId == node.id then
        return
    end
    local uiMapPoint = _G["UiMapPoint"]
    if C_Map and C_Map.CanSetUserWaypointOnMap and C_Map.SetUserWaypoint and uiMapPoint and uiMapPoint.CreateFromCoordinates then
        if C_Map.CanSetUserWaypointOnMap(node.mapID) then
            local point = uiMapPoint.CreateFromCoordinates(node.mapID, node.x, node.y)
            C_Map.SetUserWaypoint(point)
            Safe.TryCall(C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint, true)
            lastSuperTrackedNodeId = node.id
            lastSuperTrackedCoord = { mapID = node.mapID, x = node.x, y = node.y }
        end
    end
end

function WaypointHUD.ClearSuperTrack()
    if lastSuperTrackedNodeId ~= nil then
        local ownsWaypoint = matchesOurUserWaypoint()
        lastSuperTrackedNodeId = nil
        lastSuperTrackedCoord = nil
        if ownsWaypoint then
            Safe.TryCall(C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint, false)
            Safe.TryCall(C_Map and C_Map.ClearUserWaypoint)
        end
    end
end

local function createButton(parent, label, width, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width, 16)

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(btn)
    bg:SetColorTexture(0.12, 0.14, 0.18, 0.85)
    btn.bg = bg

    local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("CENTER", btn, "CENTER", 0, 0)
    txt:SetText(label)
    btn.txt = txt

    btn:SetScript("OnEnter", function(self)
        self.bg:SetColorTexture(0.24, 0.28, 0.36, 0.95)
    end)
    btn:SetScript("OnLeave", function(self)
        self.bg:SetColorTexture(0.12, 0.14, 0.18, 0.85)
    end)
    btn:SetScript("OnClick", onClick)
    return btn
end

function WaypointHUD.Init()
    if hudFrame then
        return
    end

    local db = ns.Store.GetDB()
    local f = CreateFrame("Frame", "HarvesterWaypointHUD", UIParent)
    f:SetSize(160, 118)
    f:SetPoint(db.waypointPoint or "CENTER", UIParent, db.waypointRelPoint or "CENTER", db.waypointX or 0, db.waypointY or 180)
    f:SetScale(db.hudScale or 1.0)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")

    f:SetScript("OnDragStart", function(self)
        if not ns.Store.GetDB().locked then
            self:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        local currentDB = ns.Store.GetDB()
        currentDB.waypointPoint = point
        currentDB.waypointRelPoint = relPoint
        currentDB.waypointX = x
        currentDB.waypointY = y
    end)

    -- Center icon container
    local badge = CreateFrame("Frame", nil, f)
    badge:SetSize(36, 36)
    badge:SetPoint("TOP", f, "TOP", 0, -20)
    f.badge = badge

    local ring = badge:CreateTexture(nil, "BACKGROUND")
    ring:SetPoint("TOPLEFT", badge, "TOPLEFT", -2, 2)
    ring:SetPoint("BOTTOMRIGHT", badge, "BOTTOMRIGHT", 2, -2)
    ring:SetColorTexture(0.95, 0.68, 0.25, 0.95)
    f.ring = ring

    local icon = badge:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(badge)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.icon = icon

    -- Orbital rotating pointer arrow (orbits around badge AND rotates to point toward target)
    local arrow = f:CreateTexture(nil, "OVERLAY")
    arrow:SetSize(24, 24)
    arrow:SetTexture(ARROW_TEXTURE)
    arrow:SetPoint("CENTER", badge, "CENTER", 0, ORBIT_RADIUS)
    f.arrow = arrow

    -- Node title
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", badge, "BOTTOM", 0, -14)
    title:SetWidth(160)
    title:SetJustifyH("CENTER")
    f.title = title

    -- Distance & route progress
    local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle:SetPoint("TOP", title, "BOTTOM", 0, -2)
    subtitle:SetWidth(160)
    subtitle:SetJustifyH("CENTER")
    f.subtitle = subtitle

    -- Compact control bar (<, >, x)
    local prevBtn = createButton(f, "<", 22, function()
        ns.Route.PrevWaypoint()
        WaypointHUD.Refresh()
        ns.Pins.RefreshWorldMap()
    end)
    prevBtn:SetPoint("TOP", subtitle, "BOTTOM", -26, -4)
    f.prevBtn = prevBtn

    local nextBtn = createButton(f, ">", 22, function()
        ns.Route.NextWaypoint()
        WaypointHUD.Refresh()
        ns.Pins.RefreshWorldMap()
    end)
    nextBtn:SetPoint("LEFT", prevBtn, "RIGHT", 4, 0)
    f.nextBtn = nextBtn

    local stopBtn = createButton(f, "x", 22, function()
        ns.Route.StopRoute()
        WaypointHUD.Refresh()
        ns.Pins.RefreshAll()
    end)
    stopBtn:SetPoint("LEFT", nextBtn, "RIGHT", 4, 0)
    f.stopBtn = stopBtn

    f:SetScript("OnUpdate", function()
        WaypointHUD.Update()
    end)

    hudFrame = f
    WaypointHUD.SetLocked(db.locked == true)
    f:Hide()
end

function WaypointHUD.SetLocked(locked)
    if hudFrame then
        hudFrame:EnableMouse(not locked)
    end
end

function WaypointHUD.Refresh()
    if not hudFrame then
        return
    end
    local db = ns.Store.GetDB()
    hudFrame:SetScale(db.hudScale or 1.0)
    local target, idx, count = ns.Route.GetCurrentTarget()
    if not target then
        hudFrame:Hide()
        syncNativeSuperTrack(nil)
        return
    end

    hudFrame.icon:SetTexture(target.icon or ns.Catalog.CATEGORY_ICONS[target.category] or 136248)
    local c = ns.Catalog.CATEGORY_COLORS[target.category] or { r = 1, g = 0.82, b = 0.2 }
    hudFrame.ring:SetColorTexture(c.r, c.g, c.b, 0.95)
    hudFrame.title:SetText(target.name)
    hudFrame.title:SetTextColor(c.r, c.g, c.b)

    local multi = (count or 0) > 1
    if multi then
        hudFrame.prevBtn:Show()
        hudFrame.nextBtn:Show()
    else
        hudFrame.prevBtn:Hide()
        hudFrame.nextBtn:Hide()
    end

    syncNativeSuperTrack(target)
    hudFrame:Show()
    WaypointHUD.Update(true)
end

function WaypointHUD.Update(skipArrivalCheck)
    if not hudFrame or not hudFrame:IsShown() then
        return
    end

    local target, idx, count = ns.Route.GetCurrentTarget()
    if not target then
        hudFrame:Hide()
        return
    end

    if not C_Map or not C_Map.GetBestMapForUnit or not C_Map.GetPlayerMapPosition then
        return
    end

    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID or mapID ~= target.mapID then
        hudFrame.subtitle:SetText("Different zone")
        hudFrame.arrow:Hide()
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

    -- Auto-advance route if player arrived at target (skipped when called from Refresh to avoid recursion)
    if not skipArrivalCheck and ns.Route.UpdateProgress(mapID, px, py) then
        WaypointHUD.Refresh()
        ns.Pins.RefreshAll()
        return
    end

    local dist = ns.Util.YardsBetween(mapID, px, py, target.x, target.y)
    local db = ns.Store.GetDB()
    local arrowAngle
    if db.relativeArrows == false then
        arrowAngle = ns.Util.BearingToTarget(px, py, target.x, target.y, mapID)
    else
        local facing = Safe.TryNumber(GetPlayerFacing) or 0
        arrowAngle = ns.Util.RelativeAngle(px, py, target.x, target.y, facing, mapID)
    end

    -- Position arrow around the icon ring: arrowAngle = 0 is straight UP (0, +R), +pi/2 is LEFT (-R, 0)
    local ox = -math.sin(arrowAngle) * ORBIT_RADIUS
    local oy = math.cos(arrowAngle) * ORBIT_RADIUS
    hudFrame.arrow:ClearAllPoints()
    hudFrame.arrow:SetPoint("CENTER", hudFrame.badge, "CENTER", ox, oy)
    if hudFrame.arrow.SetRotation then
        hudFrame.arrow:SetRotation(arrowAngle)
    end
    hudFrame.arrow:Show()

    -- Color cue: bright green when close (< 35 yd), warm gold otherwise
    if dist <= 35 then
        hudFrame.arrow:SetVertexColor(0.25, 1.0, 0.4, 1.0)
        hudFrame.subtitle:SetTextColor(0.3, 1.0, 0.45)
    else
        hudFrame.arrow:SetVertexColor(1.0, 0.85, 0.25, 1.0)
        hudFrame.subtitle:SetTextColor(0.92, 0.92, 0.92)
    end

    local distText = ns.Util.FormatYards(dist)
    if count and count > 1 then
        hudFrame.subtitle:SetText(string.format("%s  (%d/%d)", distText, idx or 1, count))
    else
        hudFrame.subtitle:SetText(distText)
    end
end
