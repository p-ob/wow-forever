local _, ns = ...
---@type string, HarvesterNS

local Vision = {}
ns.Vision = Vision

local Theme = _G["POBUI"].Theme
local Widgets = _G["POBUI"].Widgets
local Safe = POBCore.Safe

local SOUND_COOLDOWN_SEC = 2.0
local CALLOUT_DURATION_SEC = 2.0
local PROXIMITY_CALLOUT_DURATION_SEC = 4.0
local PROXIMITY_CHECK_INTERVAL = 0.5
local COMPASS_UPDATE_INTERVAL = 0.05
local NODE_ALERT_COOLDOWN_SEC = 120.0
local ARROW_OVERLAP_RAD = math.rad(35)
local COMPASS_ORBIT_RADIUS = 16
local ARROW_TEXTURE = "Interface\\Minimap\\MinimapArrow"

-- Core Forever (12.0 engine) CVars that add floating icons and outlines to nearby harvestable objects.
-- Entries with minValue only raise the CVar if the player's current numeric value is lower.
local CORE_CVARS = {
    { name = "SoftTargetInteract", value = "3" },
    { name = "SoftTargetIconGameObject", value = "1" },
    { name = "SoftTargetIconInteract", value = "1" },
    { name = "SoftTargetLowPriorityIcons", value = "1" },
    { name = "SoftTargetInteractArc", value = "2" },
    { name = "SoftTargetInteractRange", value = "45" },
    { name = "SoftTargetWithLocked", value = "2", minValue = 2 },
    { name = "SoftTargetInteractOnlyInRange", value = "0" },
    { name = "SoftTargetInteractRangeIsHard", value = "0" },
    { name = "Outline", value = "2", minValue = 2 },
    { name = "graphicsOutlineMode", value = "2", minValue = 2 },
}

-- Optional ground-clutter CVars to clear decorative grass/flowers while farming.
-- Entries with maxValue only lower the CVar if the player's current numeric value is higher.
local CLUTTER_CVARS = {
    { name = "groundEffectDensity", value = "16", maxValue = 16 },
    { name = "groundEffectDist", value = "40", maxValue = 40 },
}

-- Strict word-bounded fallback for soft-interact objects not listed verbatim in Catalog.NODES.
-- Intentionally avoids bare substring matching so props like "Chestnut" or "Obsidian Sentinel" never match.
local SOFT_INTERACT_KEYWORDS = {
    { pattern = "[^%a]vein[^%a]", category = "mining" },
    { pattern = "[^%a]deposit[^%a]", category = "mining" },
    { pattern = "[^%a]mineral vein[^%a]", category = "mining" },
    { pattern = "[^%a]obsidian chunk[^%a]", category = "mining" },
    { pattern = "[^%a]ore[^%a]", category = "mining" },
    { pattern = "[^%a]school of ", category = "fishing" },
    { pattern = "[^%a]school[^%a]", category = "fishing" },
    { pattern = "[^%a]swarm[^%a]", category = "fishing" },
    { pattern = "[^%a]wreckage[^%a]", category = "fishing" },
    { pattern = "[^%a]floating debris[^%a]", category = "fishing" },
    { pattern = "[^%a]pure water[^%a]", category = "fishing" },
    { pattern = "[^%a]elemental water[^%a]", category = "fishing" },
    { pattern = "[^%a]chest[^%a]", category = "treasure" },
    { pattern = "[^%a]strongbox[^%a]", category = "treasure" },
    { pattern = "[^%a]footlocker[^%a]", category = "treasure" },
}

local enabled = false
---@type table<string, string>
local savedCVars = {}
local calloutFrame = nil
local proximityTicker = nil
local proximityElapsed = 0
local compassElapsed = 0
---@type HarvesterCategory?
local activeCalloutCategory = nil
---@type "softinteract"|"proximity"|nil
local activeCalloutSource = nil
---@type { mapID: integer, nodes: HarvesterNode[], nodesById: table<integer, boolean> }?
local activeProximityCluster = nil
local calloutToken = 0
local lastAlertTarget = nil
local lastSoundAt = -999
---@type table<integer, number>
local alertedNodes = {}

local function getCVar(name)
    if not C_CVar or not C_CVar.GetCVar then
        return nil
    end
    return Safe.TryString(C_CVar.GetCVar, name)
end

local function setCVar(name, value)
    if not C_CVar or not C_CVar.SetCVar then
        return false
    end
    local ok = Safe.TryCall(C_CVar.SetCVar, name, tostring(value))
    return ok == true
end

local function applyCVarSpec(spec)
    local cur = getCVar(spec.name)
    if cur == nil then
        return
    end
    if spec.minValue ~= nil then
        local curNum = tonumber(cur)
        if curNum and curNum >= spec.minValue then
            return
        end
    end
    if spec.maxValue ~= nil then
        local curNum = tonumber(cur)
        if curNum and curNum <= spec.maxValue then
            return
        end
    end
    if savedCVars[spec.name] == nil then
        savedCVars[spec.name] = cur
    end
    setCVar(spec.name, spec.value)
end

local function restoreCVarSpec(spec)
    local prev = savedCVars[spec.name]
    if prev ~= nil then
        setCVar(spec.name, prev)
        savedCVars[spec.name] = nil
    end
end

local function acquireCompassArrow(f, index)
    local pool = f._compassArrows
    local arrow = pool[index]
    if arrow then
        return arrow
    end
    arrow = f._compass:CreateTexture(nil, "OVERLAY")
    arrow:SetSize(14, 14)
    arrow:SetTexture(ARROW_TEXTURE)
    arrow:Hide()
    pool[index] = arrow
    return arrow
end

local function ensureCalloutFrame()
    if calloutFrame then
        return calloutFrame
    end

    local f = CreateFrame("Frame", "HarvesterVisionCallout", UIParent)
    f:SetSize(240, 42)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, -140)
    f:SetFrameStrata("MEDIUM")
    f:EnableMouse(false)
    Widgets.StylePanel(f, Theme.PANEL_BG, Theme.BORDER_GOLD)

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(26, 26)
    icon:SetPoint("LEFT", f, "LEFT", 10, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f._icon = icon

    local compass = CreateFrame("Frame", nil, f)
    compass:SetSize(44, 44)
    compass:SetPoint("RIGHT", f, "RIGHT", -8, 0)
    local compassBg = compass:CreateTexture(nil, "BACKGROUND")
    compassBg:SetAllPoints(compass)
    compassBg:SetColorTexture(0.08, 0.07, 0.06, 0.72)
    Widgets.AddBorder(compass, Theme.BORDER_SUBTLE)
    local centerDot = compass:CreateTexture(nil, "ARTWORK")
    centerDot:SetSize(4, 4)
    centerDot:SetPoint("CENTER", compass, "CENTER", 0, 0)
    centerDot:SetColorTexture(0.95, 0.90, 0.76, 0.9)
    compass._centerDot = centerDot
    compass:Hide()
    f._compass = compass
    f._compassArrows = {}

    local nameText = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nameText:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -1)
    nameText:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    nameText:SetJustifyH("LEFT")
    f._nameText = nameText

    local subText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subText:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 10, 1)
    subText:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    subText:SetJustifyH("LEFT")
    subText:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
    f._subText = subText

    f:SetScript("OnUpdate", function(_, elapsed)
        if activeCalloutSource ~= "proximity" or not activeProximityCluster then
            return
        end
        compassElapsed = compassElapsed + (elapsed or 0)
        if compassElapsed >= COMPASS_UPDATE_INTERVAL then
            compassElapsed = 0
            Vision.UpdateProximityCompass()
        end
    end)

    f:Hide()
    calloutFrame = f
    return f
end

local function playChime()
    local playSound = _G["PlaySound"]
    if type(playSound) ~= "function" then
        return
    end
    local kit = _G["SOUNDKIT"]
    local soundId = (type(kit) == "table" and kit.MAP_PING) or 1174
    Safe.TryCall(playSound, soundId, "Master")
end

---@param rawName string?
---@return HarvesterCategory?, string?, integer?
local function resolveSoftInteractNode(rawName)
    local cleanName = ns.Util.Trim(ns.Util.SafeStr(rawName, ""))
    if cleanName == "" then
        return nil, nil, nil
    end

    local lower = string.lower(cleanName)
    local exact = ns.Catalog.NODES[lower]
    if exact then
        return exact.category, exact.name, exact.icon
    end

    local padded = " " .. lower .. " "
    for i = 1, #SOFT_INTERACT_KEYWORDS do
        local rule = SOFT_INTERACT_KEYWORDS[i]
        if string.find(padded, rule.pattern, 1, false) then
            local cat = rule.category
            return cat, cleanName, ns.Catalog.CATEGORY_ICONS[cat]
        end
    end

    return nil, nil, nil
end

local function dismissBanner()
    calloutToken = calloutToken + 1
    activeCalloutCategory = nil
    activeCalloutSource = nil
    activeProximityCluster = nil
    compassElapsed = 0
    if calloutFrame then
        if calloutFrame._compass then
            calloutFrame._compass:Hide()
        end
        if calloutFrame._compassArrows then
            for i = 1, #calloutFrame._compassArrows do
                calloutFrame._compassArrows[i]:Hide()
            end
        end
        calloutFrame:Hide()
    end
end

local function layoutBannerForSource(f, source)
    f._nameText:ClearAllPoints()
    f._subText:ClearAllPoints()
    if source == "proximity" then
        f:SetSize(276, 52)
        f._compass:Show()
        f._nameText:SetPoint("TOPLEFT", f._icon, "TOPRIGHT", 10, -1)
        f._nameText:SetPoint("RIGHT", f._compass, "LEFT", -8, 0)
        f._subText:SetPoint("BOTTOMLEFT", f._icon, "BOTTOMRIGHT", 10, 1)
        f._subText:SetPoint("RIGHT", f._compass, "LEFT", -8, 0)
    else
        f:SetSize(240, 42)
        f._compass:Hide()
        for i = 1, #f._compassArrows do
            f._compassArrows[i]:Hide()
        end
        f._nameText:SetPoint("TOPLEFT", f._icon, "TOPRIGHT", 10, -1)
        f._nameText:SetPoint("RIGHT", f, "RIGHT", -10, 0)
        f._subText:SetPoint("BOTTOMLEFT", f._icon, "BOTTOMRIGHT", 10, 1)
        f._subText:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    end
end

local function showCalloutBanner(cat, titleText, subText, iconId, source, durationSec)
    local f = ensureCalloutFrame()
    layoutBannerForSource(f, source)
    if source ~= "proximity" then
        activeProximityCluster = nil
    end
    local color = ns.Catalog.CATEGORY_COLORS[cat] or { r = 1, g = 0.85, b = 0.3 }
    f._icon:SetTexture(iconId or ns.Catalog.CATEGORY_ICONS[cat] or 136248)
    f._nameText:SetText(titleText)
    f._nameText:SetTextColor(color.r, color.g, color.b)
    f._subText:SetText(subText)
    activeCalloutCategory = cat
    activeCalloutSource = source
    f:Show()

    calloutToken = calloutToken + 1
    local token = calloutToken
    local delay = durationSec or CALLOUT_DURATION_SEC
    if C_Timer and C_Timer.After then
        Safe.TryCall(C_Timer.After, delay, function()
            if token == calloutToken then
                dismissBanner()
            end
        end)
    end
end

local function maybePlayChime(now)
    if (now - lastSoundAt) >= SOUND_COOLDOWN_SEC then
        playChime()
        lastSoundAt = now
    end
end

function Vision.HideCallout()
    lastAlertTarget = nil
    dismissBanner()
end

local function clearSoftInteractBanner()
    lastAlertTarget = nil
    if activeCalloutSource == "softinteract" then
        dismissBanner()
    end
end

function Vision.ResetProximityAlerts()
    for k in pairs(alertedNodes) do
        alertedNodes[k] = nil
    end
end

---@param unit string?
---@param spellID integer?
function Vision.OnSpellCastSent(unit, spellID)
    if ns.Util.IsSecret(unit) or ns.Util.IsSecret(spellID) then
        return
    end
    if unit ~= "player" or not calloutFrame or not calloutFrame:IsShown() then
        return
    end
    if ns.Catalog.CategoryFromSpell(spellID) then
        dismissBanner()
    end
end

function Vision.Refresh()
    if not calloutFrame or not calloutFrame:IsShown() then
        return
    end
    local db = ns.Store.GetDB()
    if db.visionCallout == false then
        dismissBanner()
        return
    end
    if activeCalloutSource == "proximity" then
        if db.proximityAlert == false then
            dismissBanner()
            return
        end
        Vision.UpdateProximityCompass()
        return
    end
    if activeCalloutCategory and not ns.Professions.ShouldShowCategory(activeCalloutCategory, db) then
        Vision.HideCallout()
    end
end

function Vision.GetCalloutFrame()
    return calloutFrame
end

local function restoreAllCVars()
    for name, prev in pairs(savedCVars) do
        setCVar(name, prev)
        savedCVars[name] = nil
    end
end

function Vision.Enable()
    local db = ns.Store.GetDB()
    db.visionEnabled = true
    if enabled then
        return true
    end

    for i = 1, #CORE_CVARS do
        applyCVarSpec(CORE_CVARS[i])
    end

    if db.visionClutter then
        for i = 1, #CLUTTER_CVARS do
            applyCVarSpec(CLUTTER_CVARS[i])
        end
    end

    enabled = true
    return true
end

function Vision.Disable()
    local db = ns.Store.GetDB()
    db.visionEnabled = false
    if not enabled then
        return false
    end

    restoreAllCVars()
    Vision.HideCallout()
    enabled = false
    return true
end

---Restore modified CVars cleanly on logout without clearing the persisted visionEnabled preference.
function Vision.Shutdown()
    if not enabled then
        return
    end
    restoreAllCVars()
    Vision.HideCallout()
    enabled = false
end

function Vision.Toggle()
    if enabled then
        Vision.Disable()
    else
        Vision.Enable()
    end
    return enabled
end

function Vision.IsEnabled()
    return enabled
end

---@param on boolean
---@return boolean
function Vision.SetClutter(on)
    local db = ns.Store.GetDB()
    db.visionClutter = on and true or false
    if enabled then
        if db.visionClutter then
            for i = 1, #CLUTTER_CVARS do
                applyCVarSpec(CLUTTER_CVARS[i])
            end
        else
            for i = 1, #CLUTTER_CVARS do
                restoreCVarSpec(CLUTTER_CVARS[i])
            end
        end
    end
    return db.visionClutter
end

---@param _oldTarget any
---@param newTarget any
---@return { name: string, category: HarvesterCategory, icon: integer }?
function Vision.OnSoftInteractChanged(_oldTarget, newTarget)
    if ns.Util.IsSecret(newTarget) then
        clearSoftInteractBanner()
        return nil
    end
    if not newTarget or newTarget == "" then
        clearSoftInteractBanner()
        return nil
    end

    local db = ns.Store.GetDB()
    local showBanner = (db.visionCallout ~= false)
    local playSoundAlert = (db.visionSound ~= false)
    if not showBanner and not playSoundAlert then
        clearSoftInteractBanner()
        return nil
    end

    local rawName = Safe.TryString(UnitName, "softinteract")
    if not rawName or rawName == "" then
        clearSoftInteractBanner()
        return nil
    end

    local cat, resolvedName, icon = resolveSoftInteractNode(rawName)
    if not cat or not resolvedName then
        clearSoftInteractBanner()
        return nil
    end

    if not ns.Professions.ShouldShowCategory(cat, db) then
        clearSoftInteractBanner()
        return nil
    end

    local targetKey = tostring(newTarget)
    local isNewTarget = (targetKey ~= lastAlertTarget)

    if showBanner then
        if isNewTarget then
            showCalloutBanner(
                cat,
                resolvedName,
                (ns.Catalog.CATEGORY_LABELS[cat] or "Resource") .. " Nearby",
                icon or ns.Catalog.CATEGORY_ICONS[cat] or 136248,
                "softinteract"
            )
        end
    elseif calloutFrame and activeCalloutSource == "softinteract" then
        dismissBanner()
    end

    if playSoundAlert and isNewTarget then
        local now = Safe.TryNumber(GetTime) or 0
        maybePlayChime(now)
    end
    lastAlertTarget = targetKey

    return {
        name = resolvedName,
        category = cat,
        icon = icon or ns.Catalog.CATEGORY_ICONS[cat] or 136248,
    }
end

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
    if not okXY or type(x) ~= "number" or type(y) ~= "number" then
        return mapID, nil, nil
    end
    return mapID, x, y
end

---Group nearby nodes into directional compass arrows, merging nodes whose bearings
---fall within ARROW_OVERLAP_RAD (~35 degrees) so arrows never visually stack on top of each other.
---@param mapID integer
---@param px number
---@param py number
---@param nodes HarvesterNode[]
---@param facing number?
---@param relativeArrows boolean?
---@return HarvesterCompassArrow[]
function Vision.ClusterArrows(mapID, px, py, nodes, facing, relativeArrows)
    local entries = {}
    for i = 1, #nodes do
        local node = nodes[i]
        local d = ns.Util.YardsBetween(mapID, px, py, node.x, node.y)
        local ang
        if relativeArrows == false then
            ang = ns.Util.BearingToTarget(px, py, node.x, node.y, mapID)
        else
            ang = ns.Util.RelativeAngle(px, py, node.x, node.y, facing or 0, mapID)
        end
        entries[#entries + 1] = {
            node = node,
            dist = d,
            angle = ang,
        }
    end

    table.sort(entries, function(a, b)
        if a.dist ~= b.dist then
            return a.dist < b.dist
        end
        return (a.node.id or 0) < (b.node.id or 0)
    end)

    ---@type { angle: number, sumSin: number, sumCos: number, minDist: number, primary: HarvesterNode, nodes: HarvesterNode[], count: integer }[]
    local groups = {}
    for i = 1, #entries do
        local e = entries[i]
        local bestGroup = nil
        local bestDiff = nil
        for j = 1, #groups do
            local g = groups[j]
            local diff = math.abs(ns.Util.NormalizeAngle(e.angle - g.angle))
            if diff <= ARROW_OVERLAP_RAD and (not bestDiff or diff < bestDiff) then
                bestDiff = diff
                bestGroup = g
            end
        end

        if bestGroup then
            bestGroup.count = bestGroup.count + 1
            bestGroup.nodes[#bestGroup.nodes + 1] = e.node
            bestGroup.sumSin = bestGroup.sumSin + math.sin(e.angle)
            bestGroup.sumCos = bestGroup.sumCos + math.cos(e.angle)
            bestGroup.angle = math.atan2(bestGroup.sumSin, bestGroup.sumCos)
        else
            groups[#groups + 1] = {
                angle = e.angle,
                sumSin = math.sin(e.angle),
                sumCos = math.cos(e.angle),
                minDist = e.dist,
                primary = e.node,
                nodes = { e.node },
                count = 1,
            }
        end
    end

    ---@type HarvesterCompassArrow[]
    local out = {}
    for i = 1, #groups do
        local g = groups[i]
        out[i] = {
            angle = g.angle,
            minDist = g.minDist,
            primary = g.primary,
            nodes = g.nodes,
            count = g.count,
        }
    end
    return out
end

local function formatClusterText(nodes, closestDist)
    local primary = nodes[1]
    if #nodes == 1 then
        local title = (primary.name and primary.name ~= "")
            and primary.name
            or (ns.Catalog.SPOT_LABELS[primary.category] or "Resource Spot")
        return title, string.format("Known Spot - %s", ns.Util.FormatYards(closestDist))
    end

    local sharedCat = primary.category
    for i = 2, #nodes do
        if nodes[i].category ~= sharedCat then
            sharedCat = nil
            break
        end
    end
    local title
    if sharedCat then
        local label = ns.Catalog.SPOT_LABELS[sharedCat] or "Resource Spot"
        title = string.format("%d %ss", #nodes, label)
    else
        title = string.format("%d Nearby Spots", #nodes)
    end
    return title, string.format("Closest: %s", ns.Util.FormatYards(closestDist))
end

---@param mapID integer?
---@param px number?
---@param py number?
---@return HarvesterCompassArrow[]?
function Vision.UpdateProximityCompass(mapID, px, py)
    if activeCalloutSource ~= "proximity" or not activeProximityCluster or not calloutFrame or not calloutFrame:IsShown() then
        return nil
    end

    if not mapID or not px or not py then
        mapID, px, py = getPlayerMapAndPos()
        if not mapID or not px or not py then
            return nil
        end
    end

    if mapID ~= activeProximityCluster.mapID then
        dismissBanner()
        return nil
    end

    local db = ns.Store.GetDB()
    local profState = ns.Professions.GetState()
    ---@type HarvesterNode[]
    local liveNodes = {}
    local liveById = {}
    for i = 1, #activeProximityCluster.nodes do
        local node = activeProximityCluster.nodes[i]
        if not ns.Store.IsVisited(node.id) and ns.Professions.ShouldShowCategory(node.category, db, profState) then
            liveNodes[#liveNodes + 1] = node
            liveById[node.id] = true
        end
    end

    if #liveNodes == 0 then
        dismissBanner()
        return nil
    end

    activeProximityCluster.nodes = liveNodes
    activeProximityCluster.nodesById = liveById

    local facing = Safe.TryNumber(GetPlayerFacing) or 0
    local arrows = Vision.ClusterArrows(mapID, px, py, liveNodes, facing, db.relativeArrows ~= false)
    if #arrows == 0 then
        dismissBanner()
        return nil
    end

    -- Keep liveNodes ordered with the closest node first for title/icon consistency
    local closestPrimary = arrows[1].primary
    local closestDist = arrows[1].minDist
    local orderedNodes = { closestPrimary }
    for i = 1, #liveNodes do
        if liveNodes[i].id ~= closestPrimary.id then
            orderedNodes[#orderedNodes + 1] = liveNodes[i]
        end
    end

    local title, subText = formatClusterText(orderedNodes, closestDist)
    local color = ns.Catalog.CATEGORY_COLORS[closestPrimary.category] or { r = 1, g = 0.85, b = 0.3 }
    calloutFrame._icon:SetTexture(closestPrimary.icon or ns.Catalog.CATEGORY_ICONS[closestPrimary.category] or 136248)
    calloutFrame._nameText:SetText(title)
    calloutFrame._nameText:SetTextColor(color.r, color.g, color.b)
    calloutFrame._subText:SetText(subText)
    activeCalloutCategory = closestPrimary.category

    local compass = calloutFrame._compass
    for i = 1, #arrows do
        local g = arrows[i]
        local arrow = acquireCompassArrow(calloutFrame, i)
        local ox = -math.sin(g.angle) * COMPASS_ORBIT_RADIUS
        local oy = math.cos(g.angle) * COMPASS_ORBIT_RADIUS
        arrow:ClearAllPoints()
        arrow:SetPoint("CENTER", compass, "CENTER", ox, oy)
        if arrow.SetRotation then
            arrow:SetRotation(g.angle)
        end
        local sz = (g.count > 1) and 16 or 14
        arrow:SetSize(sz, sz)
        if g.minDist <= 35 then
            arrow:SetVertexColor(0.25, 1.0, 0.4, 1.0)
        else
            local ac = ns.Catalog.CATEGORY_COLORS[g.primary.category] or { r = 1, g = 0.85, b = 0.25 }
            arrow:SetVertexColor(ac.r, ac.g, ac.b, 1.0)
        end
        arrow:Show()
    end
    for i = #arrows + 1, #calloutFrame._compassArrows do
        calloutFrame._compassArrows[i]:Hide()
    end

    return arrows
end

---@param mapID integer?
---@param px number?
---@param py number?
---@return HarvesterProximityAlertResult?
function Vision.CheckProximityAlert(mapID, px, py)
    local db = ns.Store.GetDB()
    if db.proximityAlert == false then
        return nil
    end

    local showBanner = (db.visionCallout ~= false)
    local playSoundAlert = (db.visionSound ~= false)
    if not showBanner and not playSoundAlert then
        return nil
    end

    -- Live soft-interact callouts always take priority over recorded-spot alerts.
    if calloutFrame and calloutFrame:IsShown() and activeCalloutSource == "softinteract" then
        return nil
    end

    if not mapID or not px or not py then
        mapID, px, py = getPlayerMapAndPos()
        if not mapID or not px or not py then
            return nil
        end
    end

    local isActiveProximity = (
        calloutFrame ~= nil
        and calloutFrame:IsShown()
        and activeCalloutSource == "proximity"
        and activeProximityCluster ~= nil
        and activeProximityCluster.mapID == mapID
    )

    local now = Safe.TryNumber(GetTime) or 0
    -- In sound-only mode, defer announcing another cluster until the chime cooldown has elapsed
    -- so we never consume a spot's 120s cooldown without actually notifying the player.
    if not isActiveProximity and not showBanner and (now - lastSoundAt) < SOUND_COOLDOWN_SEC then
        return nil
    end

    local radius = db.proximityAlertYards or 60
    if radius <= 0 then
        return nil
    end
    local minRadius = (db.visitRadiusYards or 25) + 5
    if radius < minRadius then
        radius = minRadius
    end

    local profState = ns.Professions.GetState()
    local nodes = ns.Store.GetNodesForMap(mapID, function(node)
        if not ns.Professions.ShouldShowCategory(node.category, db, profState) then
            return false
        end
        if ns.Store.IsVisited(node.id) then
            return false
        end
        local lastAt = alertedNodes[node.id]
        if lastAt and (now - lastAt) < NODE_ALERT_COOLDOWN_SEC then
            return false
        end
        return true
    end)

    local inRange = {}
    for i = 1, #nodes do
        local node = nodes[i]
        local d = ns.Util.YardsBetween(mapID, px, py, node.x, node.y)
        if d <= radius then
            inRange[#inRange + 1] = { node = node, dist = d }
        end
    end

    if #inRange == 0 then
        return nil
    end

    table.sort(inRange, function(a, b)
        if a.dist ~= b.dist then
            return a.dist < b.dist
        end
        return (a.node.id or 0) < (b.node.id or 0)
    end)

    -- Mark every node in this cluster alerted at once so nearby nodes don't fire separate pings.
    ---@type HarvesterNode[]
    local newNodes = {}
    for i = 1, #inRange do
        local node = inRange[i].node
        alertedNodes[node.id] = now
        newNodes[i] = node
    end

    -- If a proximity banner is already showing for this zone, silently fold newly entered
    -- cluster nodes into it (updating arrows and count live without playing another chime).
    if isActiveProximity and activeProximityCluster then
        for i = 1, #newNodes do
            local node = newNodes[i]
            if not activeProximityCluster.nodesById[node.id] then
                activeProximityCluster.nodes[#activeProximityCluster.nodes + 1] = node
                activeProximityCluster.nodesById[node.id] = true
            end
        end
        local arrows = Vision.UpdateProximityCompass(mapID, px, py) or {}
        local primary = (arrows[1] and arrows[1].primary) or newNodes[1]
        local dist = (arrows[1] and arrows[1].minDist) or inRange[1].dist
        local dir = ns.Util.CompassDirection(px, py, primary.x, primary.y, mapID)
        return {
            node = primary,
            nodes = activeProximityCluster.nodes,
            dist = dist,
            direction = dir,
            arrows = arrows,
            merged = true,
        }
    end

    local primary = newNodes[1]
    local closestDist = inRange[1].dist
    local dir = ns.Util.CompassDirection(px, py, primary.x, primary.y, mapID)
    local facing = Safe.TryNumber(GetPlayerFacing) or 0
    local arrows = Vision.ClusterArrows(mapID, px, py, newNodes, facing, db.relativeArrows ~= false)

    if showBanner then
        local nodesById = {}
        for i = 1, #newNodes do
            nodesById[newNodes[i].id] = true
        end
        activeProximityCluster = {
            mapID = mapID,
            nodes = newNodes,
            nodesById = nodesById,
        }
        local title, subText = formatClusterText(newNodes, closestDist)
        showCalloutBanner(
            primary.category,
            title,
            subText,
            primary.icon or ns.Catalog.CATEGORY_ICONS[primary.category] or 136248,
            "proximity",
            PROXIMITY_CALLOUT_DURATION_SEC
        )
        arrows = Vision.UpdateProximityCompass(mapID, px, py) or arrows
    end

    if playSoundAlert then
        maybePlayChime(now)
    end

    return {
        node = primary,
        nodes = newNodes,
        dist = closestDist,
        direction = dir,
        arrows = arrows,
    }
end

function Vision.Init()
    local db = ns.Store.GetDB()
    if db.visionEnabled then
        Vision.Enable()
    end

    if not proximityTicker and _G.UIParent then
        local f = CreateFrame("Frame", "HarvesterProximityAlertTicker", _G.UIParent)
        f:SetScript("OnUpdate", function(_, elapsed)
            proximityElapsed = proximityElapsed + elapsed
            if proximityElapsed >= PROXIMITY_CHECK_INTERVAL then
                proximityElapsed = 0
                Vision.CheckProximityAlert()
            end
        end)
        proximityTicker = f
    end
end
