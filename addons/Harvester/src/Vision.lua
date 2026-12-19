local _, ns = ...
---@type string, HarvesterNS

local Vision = {}
ns.Vision = Vision

local Theme = _G["POBUI"].Theme
local Widgets = _G["POBUI"].Widgets
local Safe = POBCore.Safe

local SOUND_COOLDOWN_SEC = 2.0
local CALLOUT_DURATION_SEC = 2.0

-- Core Forever (12.0 engine) CVars that add floating icons and outlines to nearby harvestable objects.
-- Entries with minValue = true only raise the CVar if the player's current numeric value is lower.
local CORE_CVARS = {
    { name = "SoftTargetInteract", value = "3" },
    { name = "SoftTargetIconGameObject", value = "1" },
    { name = "SoftTargetIconInteract", value = "1" },
    { name = "SoftTargetLowPriorityIcons", value = "1" },
    { name = "SoftTargetInteractArc", value = "2" },
    { name = "SoftTargetInteractRange", value = "45" },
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
---@type HarvesterCategory?
local activeCalloutCategory = nil
local calloutToken = 0
local lastAlertTarget = nil
local lastSoundAt = -999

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
    if calloutFrame then
        calloutFrame:Hide()
    end
end

function Vision.HideCallout()
    lastAlertTarget = nil
    dismissBanner()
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
    if activeCalloutCategory and not ns.Professions.ShouldShowCategory(activeCalloutCategory, db) then
        Vision.HideCallout()
    end
end

function Vision.GetCalloutFrame()
    return calloutFrame
end

function Vision.Enable()
    if enabled then
        return true
    end

    for i = 1, #CORE_CVARS do
        applyCVarSpec(CORE_CVARS[i])
    end

    local db = ns.Store.GetDB()
    if db.visionClutter then
        for i = 1, #CLUTTER_CVARS do
            applyCVarSpec(CLUTTER_CVARS[i])
        end
    end

    enabled = true
    return true
end

function Vision.Disable()
    if not enabled then
        return false
    end

    for name, prev in pairs(savedCVars) do
        setCVar(name, prev)
        savedCVars[name] = nil
    end

    Vision.HideCallout()
    enabled = false
    return true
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
        Vision.HideCallout()
        return nil
    end
    if not newTarget or newTarget == "" then
        Vision.HideCallout()
        return nil
    end

    local db = ns.Store.GetDB()
    local showBanner = (db.visionCallout ~= false)
    local playSoundAlert = (db.visionSound ~= false)
    if not showBanner and not playSoundAlert then
        Vision.HideCallout()
        return nil
    end

    local rawName = Safe.TryString(UnitName, "softinteract")
    if not rawName or rawName == "" then
        Vision.HideCallout()
        return nil
    end

    local cat, resolvedName, icon = resolveSoftInteractNode(rawName)
    if not cat or not resolvedName then
        Vision.HideCallout()
        return nil
    end

    if not ns.Professions.ShouldShowCategory(cat, db) then
        Vision.HideCallout()
        return nil
    end

    local targetKey = tostring(newTarget)
    local isNewTarget = (targetKey ~= lastAlertTarget)

    if showBanner then
        if isNewTarget then
            local f = ensureCalloutFrame()
            local color = ns.Catalog.CATEGORY_COLORS[cat] or { r = 1, g = 0.85, b = 0.3 }
            f._icon:SetTexture(icon or ns.Catalog.CATEGORY_ICONS[cat] or 136248)
            f._nameText:SetText(resolvedName)
            f._nameText:SetTextColor(color.r, color.g, color.b)
            f._subText:SetText((ns.Catalog.CATEGORY_LABELS[cat] or "Resource") .. " Nearby")
            activeCalloutCategory = cat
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
    elseif calloutFrame then
        dismissBanner()
    end

    if playSoundAlert and isNewTarget then
        local now = Safe.TryNumber(GetTime) or 0
        if (now - lastSoundAt) >= SOUND_COOLDOWN_SEC then
            playChime()
            lastSoundAt = now
        end
    end
    lastAlertTarget = targetKey

    return {
        name = resolvedName,
        category = cat,
        icon = icon or ns.Catalog.CATEGORY_ICONS[cat] or 136248,
    }
end

function Vision.Init()
    -- Vision initializes lazily when toggled via /hv vision or the UI button.
end
