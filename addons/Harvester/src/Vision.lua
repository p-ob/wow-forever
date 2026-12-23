local _, ns = ...
---@type string, HarvesterNS

local Vision = {}
ns.Vision = Vision

local Safe = POBCore.Safe

local SOUND_COOLDOWN_SEC = 2.0
local CALLOUT_DURATION_SEC = 2.0
local PROXIMITY_RING_DURATION_SEC = 4.0
local FADE_OUT_SEC = 0.40
local PROXIMITY_CHECK_INTERVAL = 0.5
local WORLD_SETTLE_SEC = 1.5
local COMPASS_UPDATE_INTERVAL = 0.05
local NODE_ALERT_COOLDOWN_SEC = 120.0
local ARROW_OVERLAP_RAD = math.rad(35)
local RING_ORBIT_RADIUS = 98
local RING_ICON_RADIUS = 68
local RING_LABEL_RADIUS = 126
local ARROW_TEXTURE = "Interface\\Minimap\\MinimapArrow"
local GLOW_TEXTURE = "Interface\\Cooldown\\star4"

-- Core Forever (12.0 engine) CVars that add floating icons and outlines to nearby harvestable objects.
-- Entries with minValue only raise the CVar if the player's current numeric value is lower.
local CORE_CVARS = {
    { name = "SoftTargetInteract", value = "3" },
    { name = "SoftTargetIconGameObject", value = "1" },
    { name = "SoftTargetIconInteract", value = "0" },
    { name = "SoftTargetLowPriorityIcons", value = "1" },
    { name = "SoftTargetInteractArc", value = "2" },
    { name = "SoftTargetInteractRange", value = "45" },
    { name = "SoftTargetWithLocked", value = "2", minValue = 2 },
    { name = "SoftTargetInteractOnlyInRange", value = "0" },
    { name = "SoftTargetInteractRangeIsHard", value = "0" },
    { name = "Outline", value = "2", minValue = 2 },
    { name = "graphicsOutlineMode", value = "2", minValue = 2 },
}

-- Temporary CVar applied ONLY while soft-targeting a matching harvestable node,
-- and restored immediately when soft-interact leaves the node (so NPCs/quest givers stay untouched).
local NODE_BOOST_CVARS = {
    { name = "SoftTargetNameplateInteract", value = "1" },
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
---@type table<string, string>
local savedNodeBoostCVars = {}
local calloutFrame = nil
local proximityRingFrame = nil
local nodeHighlightFrame = nil
local proximityTicker = nil
local proximityElapsed = 0
local worldReady = false
local worldSettleRemaining = 0
local compassElapsed = 0
---@type HarvesterCategory?
local activeCalloutCategory = nil
---@type { category: HarvesterCategory, icon: integer }?
local activeHighlight = nil
local highlightPulse = 0
---@type { mapID: integer, nodes: HarvesterNode[], nodesById: table<integer, boolean> }?
local activeProximityCluster = nil
local calloutToken = 0
local proximityToken = 0
local calloutAge = 0
local ringAge = 0
local lastAlertTarget = nil
local lastSoundAt = -999
local inCombat = false
---@type table<integer, number>
local alertedNodes = {}

local function isPlayerInCombat()
    if inCombat then
        return true
    end
    return Safe.TryBool(UnitAffectingCombat, "player") == true
        or Safe.TryBool(InCombatLockdown) == true
end

local function isPlayerGhost()
    return Safe.TryBool(UnitIsGhost, "player") == true
end

local function isPlayerFlyingOrOnTaxi()
    return Safe.TryBool(UnitOnTaxi, "player") == true
        or Safe.TryBool(IsFlying) == true
        or Safe.TryBool(HasFullControl) == false
end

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

local function applyNodeBoostCVars()
    if not enabled or isPlayerInCombat() then
        return
    end
    for i = 1, #NODE_BOOST_CVARS do
        local spec = NODE_BOOST_CVARS[i]
        if savedNodeBoostCVars[spec.name] == nil then
            local cur = getCVar(spec.name)
            if cur ~= nil then
                local shouldApply = true
                if spec.minValue ~= nil then
                    local curNum = tonumber(cur)
                    if curNum and curNum >= spec.minValue then
                        shouldApply = false
                    end
                end
                if shouldApply and cur ~= spec.value then
                    savedNodeBoostCVars[spec.name] = cur
                    setCVar(spec.name, spec.value)
                end
            end
        end
    end
end

local function restoreNodeBoostCVars()
    for name, prev in pairs(savedNodeBoostCVars) do
        setCVar(name, prev)
        savedNodeBoostCVars[name] = nil
    end
end

---@param cat HarvesterCategory
local function getGatherHintText(cat)
    local key = Safe.TryString(GetBindingKey, "INTERACTTARGET")
    if key and key ~= "" then
        return string.format("Press %s when in range", key)
    end
    return (ns.Catalog.CATEGORY_LABELS[cat] or "Resource") .. " Nearby"
end

local function createFramedIcon(parent, size)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(size, size)

    local outer = holder:CreateTexture(nil, "BACKGROUND", nil, -2)
    outer:SetPoint("TOPLEFT", holder, "TOPLEFT", -2, 2)
    outer:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 2, -2)
    outer:SetColorTexture(0, 0, 0, 0.85)

    local rim = holder:CreateTexture(nil, "BACKGROUND", nil, -1)
    rim:SetPoint("TOPLEFT", holder, "TOPLEFT", -1, 1)
    rim:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 1, -1)
    rim:SetColorTexture(1, 0.85, 0.3, 0.9)

    local tex = holder:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints(holder)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    holder._rim = rim
    holder._tex = tex
    return holder
end

local function ensureCalloutFrame()
    if calloutFrame then
        return calloutFrame
    end

    local f = CreateFrame("Frame", "HarvesterVisionCallout", UIParent)
    f:SetSize(220, 72)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, -175)
    f:SetFrameStrata("MEDIUM")
    f:EnableMouse(false)

    local iconHolder = createFramedIcon(f, 32)
    iconHolder:SetPoint("TOP", f, "TOP", 0, -2)
    f._iconHolder = iconHolder
    f._icon = iconHolder._tex

    local nameText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    nameText:SetPoint("TOP", iconHolder, "BOTTOM", 0, -6)
    nameText:SetJustifyH("CENTER")
    if type(nameText.SetShadowOffset) == "function" then
        nameText:SetShadowOffset(1, -1)
    end
    if type(nameText.SetShadowColor) == "function" then
        nameText:SetShadowColor(0, 0, 0, 1)
    end
    f._nameText = nameText

    local subText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subText:SetPoint("TOP", nameText, "BOTTOM", 0, -2)
    subText:SetJustifyH("CENTER")
    subText:SetTextColor(0.92, 0.89, 0.80)
    if type(subText.SetShadowOffset) == "function" then
        subText:SetShadowOffset(1, -1)
    end
    if type(subText.SetShadowColor) == "function" then
        subText:SetShadowColor(0, 0, 0, 1)
    end
    f._subText = subText

    f:SetScript("OnUpdate", function(self, elapsed)
        calloutAge = calloutAge + (elapsed or 0)
        local fadeStart = CALLOUT_DURATION_SEC - FADE_OUT_SEC
        if calloutAge >= fadeStart and self.SetAlpha then
            local rem = math.max(0, CALLOUT_DURATION_SEC - calloutAge)
            self:SetAlpha(rem / FADE_OUT_SEC)
        end
    end)

    f:Hide()
    calloutFrame = f
    return f
end

local function acquireRingMarker(f, index)
    local pool = f._markers
    local marker = pool[index]
    if marker then
        return marker
    end

    local arrow = f:CreateTexture(nil, "OVERLAY")
    arrow:SetSize(26, 26)
    arrow:SetTexture(ARROW_TEXTURE)
    arrow:Hide()

    local iconHolder = createFramedIcon(f, 24)
    iconHolder:Hide()

    local label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if type(label.SetShadowOffset) == "function" then
        label:SetShadowOffset(1, -1)
    end
    if type(label.SetShadowColor) == "function" then
        label:SetShadowColor(0, 0, 0, 1)
    end
    label:SetJustifyH("CENTER")
    label:Hide()

    marker = {
        arrow = arrow,
        iconHolder = iconHolder,
        icon = iconHolder._tex,
        label = label,
    }
    pool[index] = marker
    return marker
end

local function ensureProximityRingFrame()
    if proximityRingFrame then
        return proximityRingFrame
    end

    local f = CreateFrame("Frame", "HarvesterProximityRing", UIParent)
    f:SetSize(320, 320)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:SetFrameStrata("MEDIUM")
    f:EnableMouse(false)
    f._markers = {}

    f:SetScript("OnUpdate", function(self, elapsed)
        if not activeProximityCluster then
            return
        end
        local dt = elapsed or 0
        ringAge = ringAge + dt
        local fadeStart = PROXIMITY_RING_DURATION_SEC - FADE_OUT_SEC
        if ringAge >= fadeStart and self.SetAlpha then
            local rem = math.max(0, PROXIMITY_RING_DURATION_SEC - ringAge)
            self:SetAlpha(rem / FADE_OUT_SEC)
        end
        compassElapsed = compassElapsed + dt
        if compassElapsed >= COMPASS_UPDATE_INTERVAL then
            compassElapsed = 0
            Vision.UpdateProximityCompass()
        end
    end)

    f:Hide()
    proximityRingFrame = f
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
    calloutAge = 0
    activeCalloutCategory = nil
    if calloutFrame then
        if calloutFrame.SetAlpha then
            calloutFrame:SetAlpha(1)
        end
        calloutFrame:Hide()
    end
end

local function getSafeNamePlateForUnit(unit)
    if not C_NamePlate or not C_NamePlate.GetNamePlateForUnit then
        return nil
    end
    local ok, plate = Safe.TryCall(C_NamePlate.GetNamePlateForUnit, unit)
    if not ok or type(plate) ~= "table" then
        return nil
    end
    if plate.IsForbidden then
        local okForb, isForb = Safe.TryCall(plate.IsForbidden, plate)
        if not okForb or isForb then
            return nil
        end
    end
    return plate
end

local function getSafeSoftInteractPlate()
    return getSafeNamePlateForUnit("softinteract")
end

local function dismissNodeHighlight(keepPending)
    if not keepPending then
        activeHighlight = nil
        restoreNodeBoostCVars()
    end
    highlightPulse = 0
    if nodeHighlightFrame then
        nodeHighlightFrame._anchorPlate = nil
        nodeHighlightFrame._anchorUnit = nil
        nodeHighlightFrame:ClearAllPoints()
        nodeHighlightFrame:Hide()
    end
end

local function ensureNodeHighlightFrame()
    if nodeHighlightFrame then
        return nodeHighlightFrame
    end

    local f = CreateFrame("Frame", "HarvesterNodeHighlight", UIParent)
    f:SetSize(116, 116)
    f:SetFrameStrata("HIGH")
    f:EnableMouse(false)

    local glow = f:CreateTexture(nil, "BACKGROUND")
    glow:SetSize(100, 100)
    glow:SetPoint("CENTER", f, "CENTER", 0, 0)
    glow:SetTexture(GLOW_TEXTURE)
    if type(glow.SetBlendMode) == "function" then
        glow:SetBlendMode("ADD")
    end
    f._glow = glow

    local iconHolder = createFramedIcon(f, 34)
    iconHolder:SetPoint("CENTER", f, "CENTER", 0, 0)
    f._iconHolder = iconHolder
    f._icon = iconHolder._tex

    local arrow = f:CreateTexture(nil, "OVERLAY")
    arrow:SetSize(48, 48)
    arrow:SetTexture(ARROW_TEXTURE)
    if type(arrow.SetRotation) == "function" then
        arrow:SetRotation(math.pi)
    end
    arrow:SetPoint("BOTTOM", iconHolder, "TOP", 0, 2)
    f._arrow = arrow

    f:SetScript("OnUpdate", function(self, elapsed)
        local plate = self._anchorPlate
        if not plate or (plate.IsShown and not plate:IsShown()) then
            dismissNodeHighlight(true)
            return
        end
        highlightPulse = highlightPulse + (elapsed or 0)
        local wave = 0.5 + 0.5 * math.sin(highlightPulse * 5.0)
        local glowSize = 84 + wave * 32
        self._glow:SetSize(glowSize, glowSize)
        if type(self._glow.SetAlpha) == "function" then
            self._glow:SetAlpha(0.45 + wave * 0.50)
        end
        local bob = 2 + math.sin(highlightPulse * 6.0) * 4
        self._arrow:ClearAllPoints()
        self._arrow:SetPoint("BOTTOM", self._iconHolder, "TOP", 0, bob)
    end)

    f:Hide()
    nodeHighlightFrame = f
    return f
end

---@param category HarvesterCategory
---@param icon integer
---@param unitHint? string
---@return boolean
local function attachNodeHighlight(category, icon, unitHint)
    activeHighlight = { category = category, icon = icon }
    applyNodeBoostCVars()
    local plate = getSafeSoftInteractPlate()
    if not plate then
        if nodeHighlightFrame then
            nodeHighlightFrame._anchorPlate = nil
            nodeHighlightFrame._anchorUnit = nil
            nodeHighlightFrame:ClearAllPoints()
            nodeHighlightFrame:Hide()
        end
        return false
    end

    local f = ensureNodeHighlightFrame()
    local c = ns.Catalog.CATEGORY_COLORS[category] or { r = 1, g = 0.85, b = 0.3 }
    f._anchorPlate = plate
    local token = nil
    if type(unitHint) == "string" and unitHint ~= "" and getSafeNamePlateForUnit(unitHint) == plate then
        token = unitHint
    elseif type(plate.namePlateUnitToken) == "string" and plate.namePlateUnitToken ~= "" then
        token = plate.namePlateUnitToken
    end
    f._anchorUnit = token
    local anchorTarget = plate
    local offsetY = 34
    if type(plate.UnitFrame) == "table" and type(plate.UnitFrame.SoftTargetFrame) == "table" then
        local stf = plate.UnitFrame.SoftTargetFrame
        local okForb, isForb = true, false
        if stf.IsForbidden then
            okForb, isForb = Safe.TryCall(stf.IsForbidden, stf)
        end
        if okForb and not isForb then
            anchorTarget = stf
            offsetY = 0
        end
    end
    f:ClearAllPoints()
    f:SetPoint("CENTER", anchorTarget, "CENTER", 0, offsetY)
    f._glow:SetVertexColor(c.r, c.g, c.b, 0.85)
    f._arrow:SetVertexColor(c.r, c.g, c.b, 1.0)
    f._iconHolder._rim:SetColorTexture(c.r, c.g, c.b, 0.95)
    f._icon:SetTexture(icon or ns.Catalog.CATEGORY_ICONS[category] or 136248)
    highlightPulse = 0
    f:Show()
    return true
end

local function dismissProximityRing()
    proximityToken = proximityToken + 1
    ringAge = 0
    activeProximityCluster = nil
    compassElapsed = 0
    if proximityRingFrame then
        if proximityRingFrame.SetAlpha then
            proximityRingFrame:SetAlpha(1)
        end
        if proximityRingFrame._markers then
            for i = 1, #proximityRingFrame._markers do
                local m = proximityRingFrame._markers[i]
                m.arrow:Hide()
                m.iconHolder:Hide()
                m.label:Hide()
            end
        end
        proximityRingFrame:Hide()
    end
end

local function showCalloutBanner(cat, titleText, subText, iconId)
    local f = ensureCalloutFrame()
    local color = ns.Catalog.CATEGORY_COLORS[cat] or { r = 1, g = 0.85, b = 0.3 }
    f._icon:SetTexture(iconId or ns.Catalog.CATEGORY_ICONS[cat] or 136248)
    if f._iconHolder and f._iconHolder._rim then
        f._iconHolder._rim:SetColorTexture(color.r, color.g, color.b, 0.90)
    end
    f._nameText:SetText(titleText)
    f._nameText:SetTextColor(color.r, color.g, color.b)
    f._subText:SetText(subText)
    activeCalloutCategory = cat
    calloutAge = 0
    if f.SetAlpha then
        f:SetAlpha(1)
    end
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

local function showProximityRing()
    local f = ensureProximityRingFrame()
    ringAge = 0
    if f.SetAlpha then
        f:SetAlpha(1)
    end
    f:Show()

    proximityToken = proximityToken + 1
    local token = proximityToken
    if C_Timer and C_Timer.After then
        Safe.TryCall(C_Timer.After, PROXIMITY_RING_DURATION_SEC, function()
            if token == proximityToken then
                dismissProximityRing()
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
    dismissNodeHighlight()
end

function Vision.HideProximityRing()
    dismissProximityRing()
end

local function clearSoftInteractBanner()
    lastAlertTarget = nil
    dismissBanner()
    dismissNodeHighlight()
end

function Vision.ResetProximityAlerts()
    for k in pairs(alertedNodes) do
        alertedNodes[k] = nil
    end
end

function Vision.OnCombatStart()
    inCombat = true
    -- Refund cooldowns for spots currently shown on the ring so they come right back
    -- after combat ends if the player is still nearby.
    if activeProximityCluster and activeProximityCluster.nodes then
        for i = 1, #activeProximityCluster.nodes do
            local id = activeProximityCluster.nodes[i].id
            if id then
                alertedNodes[id] = nil
            end
        end
    end
    dismissProximityRing()
end

function Vision.OnCombatEnd()
    inCombat = false
    Vision.CheckProximityAlert()
end

function Vision.OnGhostStateChanged()
    if isPlayerGhost() then
        -- Refund cooldowns for spots currently shown on the ring so they can alert
        -- normally once the player recovers their body.
        if activeProximityCluster and activeProximityCluster.nodes then
            for i = 1, #activeProximityCluster.nodes do
                local id = activeProximityCluster.nodes[i].id
                if id then
                    alertedNodes[id] = nil
                end
            end
        end
        clearSoftInteractBanner()
        dismissProximityRing()
    else
        Vision.CheckProximityAlert()
    end
end

function Vision.OnTaxiStateChanged()
    if isPlayerFlyingOrOnTaxi() then
        -- Refund cooldowns for spots currently shown on the ring so they can alert
        -- normally once the player lands from the flight path.
        if activeProximityCluster and activeProximityCluster.nodes then
            for i = 1, #activeProximityCluster.nodes do
                local id = activeProximityCluster.nodes[i].id
                if id then
                    alertedNodes[id] = nil
                end
            end
        end
        clearSoftInteractBanner()
        dismissProximityRing()
    else
        Vision.CheckProximityAlert()
    end
end

function Vision.OnEnteringWorld()
    worldReady = true
    worldSettleRemaining = WORLD_SETTLE_SEC
    proximityElapsed = 0
    if isPlayerGhost() or isPlayerFlyingOrOnTaxi() then
        clearSoftInteractBanner()
        dismissProximityRing()
    end
end

---@param unit string?
---@param spellID integer?
function Vision.OnSpellCastSent(unit, spellID)
    if ns.Util.IsSecret(unit) or ns.Util.IsSecret(spellID) then
        return
    end
    if unit ~= "player" then
        return
    end
    if ns.Catalog.CategoryFromSpell(spellID) then
        if calloutFrame and calloutFrame:IsShown() then
            dismissBanner()
        end
        if proximityRingFrame and proximityRingFrame:IsShown() then
            dismissProximityRing()
        end
        dismissNodeHighlight()
    end
end

---@param unit any
function Vision.OnNamePlateAdded(unit)
    if ns.Util.IsSecret(unit) or type(unit) ~= "string" or unit == "" then
        return
    end
    if not activeHighlight then
        return
    end
    local db = ns.Store.GetDB()
    if db.visionCallout == false or not ns.Professions.ShouldShowCategory(activeHighlight.category, db) then
        dismissNodeHighlight()
        return
    end
    local plate = getSafeSoftInteractPlate()
    if not plate then
        return
    end
    if nodeHighlightFrame and nodeHighlightFrame:IsShown() and nodeHighlightFrame._anchorPlate == plate then
        if not nodeHighlightFrame._anchorUnit and getSafeNamePlateForUnit(unit) == plate then
            nodeHighlightFrame._anchorUnit = unit
        end
        return
    end
    attachNodeHighlight(activeHighlight.category, activeHighlight.icon, unit)
end

---@param unit any
function Vision.OnNamePlateRemoved(unit)
    if ns.Util.IsSecret(unit) or type(unit) ~= "string" or unit == "" then
        return
    end
    if not nodeHighlightFrame or not nodeHighlightFrame:IsShown() then
        return
    end
    local anchor = nodeHighlightFrame._anchorPlate
    local matchesUnit = (unit == "softinteract")
        or (nodeHighlightFrame._anchorUnit ~= nil and nodeHighlightFrame._anchorUnit == unit)
        or (anchor ~= nil and getSafeNamePlateForUnit(unit) == anchor)
        or (anchor ~= nil and getSafeSoftInteractPlate() ~= anchor)
    if matchesUnit then
        dismissNodeHighlight(true)
    end
end

function Vision.Refresh()
    local db = ns.Store.GetDB()
    if calloutFrame and calloutFrame:IsShown() then
        if db.visionCallout == false then
            dismissBanner()
        elseif activeCalloutCategory and not ns.Professions.ShouldShowCategory(activeCalloutCategory, db) then
            Vision.HideCallout()
        end
    end
    if activeHighlight or (nodeHighlightFrame and nodeHighlightFrame:IsShown()) then
        if db.visionCallout == false or (activeHighlight and not ns.Professions.ShouldShowCategory(activeHighlight.category, db)) then
            dismissNodeHighlight()
        end
    end
    if proximityRingFrame and proximityRingFrame:IsShown() then
        if db.visionCallout == false or db.proximityAlert == false then
            dismissProximityRing()
        else
            Vision.UpdateProximityCompass()
        end
    end
end

function Vision.GetCalloutFrame()
    return calloutFrame
end

function Vision.GetProximityRingFrame()
    return proximityRingFrame
end

function Vision.GetNodeHighlightFrame()
    return nodeHighlightFrame
end

local function restoreAllCVars()
    restoreNodeBoostCVars()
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
    Vision.HideProximityRing()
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
    Vision.HideProximityRing()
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
    if isPlayerGhost() or isPlayerFlyingOrOnTaxi() then
        clearSoftInteractBanner()
        return nil
    end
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
        local resolvedIcon = icon or ns.Catalog.CATEGORY_ICONS[cat] or 136248
        if isNewTarget then
            dismissProximityRing()
            showCalloutBanner(
                cat,
                resolvedName,
                getGatherHintText(cat),
                resolvedIcon
            )
            attachNodeHighlight(cat, resolvedIcon)
        elseif not nodeHighlightFrame or not nodeHighlightFrame:IsShown() then
            attachNodeHighlight(cat, resolvedIcon)
        end
    else
        if calloutFrame then
            dismissBanner()
        end
        dismissNodeHighlight()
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

    -- Updating a group's circular mean can pull it within ARROW_OVERLAP_RAD of another group;
    -- iteratively merge the closest overlapping pair until all remaining arrows are separated.
    while #groups > 1 do
        local mergeA, mergeB, bestDiff = nil, nil, nil
        for i = 1, #groups - 1 do
            for j = i + 1, #groups do
                local diff = math.abs(ns.Util.NormalizeAngle(groups[i].angle - groups[j].angle))
                if diff <= ARROW_OVERLAP_RAD and (not bestDiff or diff < bestDiff) then
                    bestDiff = diff
                    mergeA, mergeB = i, j
                end
            end
        end
        if not mergeA or not mergeB then
            break
        end
        -- Groups are ordered by minDist ascending, so mergeB always folds into closer mergeA.
        local dst = groups[mergeA]
        local src = groups[mergeB]
        dst.count = dst.count + src.count
        for k = 1, #src.nodes do
            dst.nodes[#dst.nodes + 1] = src.nodes[k]
        end
        dst.sumSin = dst.sumSin + src.sumSin
        dst.sumCos = dst.sumCos + src.sumCos
        dst.angle = math.atan2(dst.sumSin, dst.sumCos)
        if src.minDist < dst.minDist then
            dst.minDist = src.minDist
            dst.primary = src.primary
        end
        table.remove(groups, mergeB)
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

---@param mapID integer?
---@param px number?
---@param py number?
---@return HarvesterCompassArrow[]?
function Vision.UpdateProximityCompass(mapID, px, py)
    if isPlayerInCombat() or isPlayerGhost() or isPlayerFlyingOrOnTaxi() then
        dismissProximityRing()
        return nil
    end
    if not activeProximityCluster or not proximityRingFrame or not proximityRingFrame:IsShown() then
        return nil
    end

    if not mapID or not px or not py then
        mapID, px, py = getPlayerMapAndPos()
        if not mapID or not px or not py then
            return nil
        end
    end

    if mapID ~= activeProximityCluster.mapID then
        dismissProximityRing()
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
        dismissProximityRing()
        return nil
    end

    activeProximityCluster.nodes = liveNodes
    activeProximityCluster.nodesById = liveById

    local facing = Safe.TryNumber(GetPlayerFacing) or 0
    local arrows = Vision.ClusterArrows(mapID, px, py, liveNodes, facing, db.relativeArrows ~= false)
    if #arrows == 0 then
        dismissProximityRing()
        return nil
    end

    for i = 1, #arrows do
        local g = arrows[i]
        local marker = acquireRingMarker(proximityRingFrame, i)
        local sinA = math.sin(g.angle)
        local cosA = math.cos(g.angle)

        local ax = -sinA * RING_ORBIT_RADIUS
        local ay = cosA * RING_ORBIT_RADIUS
        marker.arrow:ClearAllPoints()
        marker.arrow:SetPoint("CENTER", proximityRingFrame, "CENTER", ax, ay)
        if marker.arrow.SetRotation then
            marker.arrow:SetRotation(g.angle)
        end
        local sz = (g.count > 1) and 30 or 26
        marker.arrow:SetSize(sz, sz)
        local ac = ns.Catalog.CATEGORY_COLORS[g.primary.category] or { r = 1, g = 0.85, b = 0.25 }
        marker.arrow:SetVertexColor(ac.r, ac.g, ac.b, 0.95)
        marker.arrow:Show()

        local ix = -sinA * RING_ICON_RADIUS
        local iy = cosA * RING_ICON_RADIUS
        marker.iconHolder:ClearAllPoints()
        marker.iconHolder:SetPoint("CENTER", proximityRingFrame, "CENTER", ix, iy)
        marker.iconHolder._rim:SetColorTexture(ac.r, ac.g, ac.b, 0.90)
        marker.icon:SetTexture(g.primary.icon or ns.Catalog.CATEGORY_ICONS[g.primary.category] or 136248)
        marker.iconHolder:Show()

        local distStr = ns.Util.FormatYards(g.minDist)
        if g.count > 1 then
            distStr = string.format("%s (%d)", distStr, g.count)
        end
        local lx = -sinA * RING_LABEL_RADIUS
        local ly = cosA * RING_LABEL_RADIUS
        marker.label:ClearAllPoints()
        marker.label:SetPoint("CENTER", proximityRingFrame, "CENTER", lx, ly)
        marker.label:SetText(distStr)
        if g.minDist <= 35 then
            marker.label:SetTextColor(0.3, 1.0, 0.45)
        else
            marker.label:SetTextColor(0.95, 0.92, 0.82)
        end
        marker.label:Show()
    end

    for i = #arrows + 1, #proximityRingFrame._markers do
        local m = proximityRingFrame._markers[i]
        m.arrow:Hide()
        m.iconHolder:Hide()
        m.label:Hide()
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
    if isPlayerInCombat() or isPlayerGhost() or isPlayerFlyingOrOnTaxi() then
        if proximityRingFrame and proximityRingFrame:IsShown() then
            dismissProximityRing()
        end
        return nil
    end

    local showVisual = (db.visionCallout ~= false)
    local playSoundAlert = (db.visionSound ~= false)
    if not showVisual and not playSoundAlert then
        return nil
    end

    -- Live soft-interact callouts always take priority over recorded-spot alerts.
    if calloutFrame and calloutFrame:IsShown() then
        return nil
    end

    if not mapID or not px or not py then
        mapID, px, py = getPlayerMapAndPos()
        if not mapID or not px or not py then
            return nil
        end
    end

    local isActiveProximity = (
        proximityRingFrame ~= nil
        and proximityRingFrame:IsShown()
        and activeProximityCluster ~= nil
        and activeProximityCluster.mapID == mapID
    )

    local now = Safe.TryNumber(GetTime) or 0
    -- In sound-only mode, defer announcing another cluster until the chime cooldown has elapsed
    -- so we never consume a spot's 120s cooldown without actually notifying the player.
    if not isActiveProximity and not showVisual and (now - lastSoundAt) < SOUND_COOLDOWN_SEC then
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

    -- If proximity arrows are already showing for this zone, silently fold newly entered
    -- cluster nodes into them (updating arrows and counts live without playing another chime).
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

    if showVisual then
        local nodesById = {}
        for i = 1, #newNodes do
            nodesById[newNodes[i].id] = true
        end
        activeProximityCluster = {
            mapID = mapID,
            nodes = newNodes,
            nodesById = nodesById,
        }
        showProximityRing()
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
            if not worldReady then
                return
            end
            local dt = elapsed or 0
            if worldSettleRemaining > 0 then
                worldSettleRemaining = worldSettleRemaining - dt
                return
            end
            proximityElapsed = proximityElapsed + dt
            if proximityElapsed >= PROXIMITY_CHECK_INTERVAL then
                proximityElapsed = 0
                Vision.CheckProximityAlert()
            end
        end)
        proximityTicker = f
    end
end
