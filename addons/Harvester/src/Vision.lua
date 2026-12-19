local _, ns = ...
---@type string, HarvesterNS

local Vision = {}
ns.Vision = Vision

local Theme = _G["POBUI"].Theme
local Widgets = _G["POBUI"].Widgets
local Safe = POBCore.Safe

local SOUND_COOLDOWN_SEC = 2.0
local CALLOUT_DURATION_SEC = 2.0
local PROXIMITY_CHECK_INTERVAL = 0.5
local NODE_ALERT_COOLDOWN_SEC = 120.0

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
---@type HarvesterCategory?
local activeCalloutCategory = nil
---@type "softinteract"|"proximity"|nil
local activeCalloutSource = nil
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
    if calloutFrame then
        calloutFrame:Hide()
    end
end

local function showCalloutBanner(cat, titleText, subText, iconId, source)
    local f = ensureCalloutFrame()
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
    if C_Timer and C_Timer.After then
        Safe.TryCall(C_Timer.After, CALLOUT_DURATION_SEC, function()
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
    if activeCalloutSource == "proximity" and db.proximityAlert == false then
        dismissBanner()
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

---@param mapID integer?
---@param px number?
---@param py number?
---@return { node: HarvesterNode, dist: number, direction: string }?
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

    -- Wait for any currently shown callout (live soft-interact or an active proximity banner)
    -- to finish before announcing another recorded spot; live soft-interact still overrides anytime.
    if calloutFrame and calloutFrame:IsShown() then
        return nil
    end

    local now = Safe.TryNumber(GetTime) or 0
    -- In sound-only mode, defer announcing another spot until the chime cooldown has elapsed
    -- so we never consume a spot's 120s cooldown without actually notifying the player.
    if not showBanner and (now - lastSoundAt) < SOUND_COOLDOWN_SEC then
        return nil
    end

    if not mapID or not px or not py then
        local rawMapID = Safe.TryNumber(C_Map and C_Map.GetBestMapForUnit, "player")
        if not rawMapID then
            return nil
        end
        mapID = math.floor(rawMapID)
        local okPos, pos = Safe.TryCall(C_Map and C_Map.GetPlayerMapPosition, mapID, "player")
        if not okPos or type(pos) ~= "table" then
            return nil
        end
        local okXY, x, y = Safe.TryCall(pos.GetXY, pos)
        if not okXY or type(x) ~= "number" or type(y) ~= "number" then
            return nil
        end
        px, py = x, y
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

    local bestNode = nil
    local bestDist = nil
    for i = 1, #nodes do
        local node = nodes[i]
        local d = ns.Util.YardsBetween(mapID, px, py, node.x, node.y)
        if d <= radius and (not bestDist or d < bestDist) then
            bestDist = d
            bestNode = node
        end
    end

    if not bestNode or not bestDist then
        return nil
    end

    alertedNodes[bestNode.id] = now

    local dir = ns.Util.CompassDirection(px, py, bestNode.x, bestNode.y, mapID)
    local title = (bestNode.name and bestNode.name ~= "")
        and bestNode.name
        or (ns.Catalog.SPOT_LABELS[bestNode.category] or "Resource Spot")
    local subText = string.format("Known Spot - %s %s", ns.Util.FormatYards(bestDist), dir)

    if showBanner then
        showCalloutBanner(
            bestNode.category,
            title,
            subText,
            bestNode.icon or ns.Catalog.CATEGORY_ICONS[bestNode.category] or 136248,
            "proximity"
        )
    end

    if playSoundAlert then
        maybePlayChime(now)
    end

    return {
        node = bestNode,
        dist = bestDist,
        direction = dir,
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
