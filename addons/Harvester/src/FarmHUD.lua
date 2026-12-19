local _, ns = ...
---@type string, HarvesterNS

local FarmHUD = {}
ns.FarmHUD = FarmHUD

local Safe = POBCore.Safe

local enabled = false
local compassFrame = nil

---@type { parent: any, points: table[], scale: number, alpha: number, mouseEnabled: boolean, ignoreRotate?: boolean, drawGroundTextures?: boolean }?
local savedMinimapState = nil

local function getMinimap()
    return _G.Minimap
end

local function ensureCompassFrame()
    if compassFrame then
        return compassFrame
    end
    local f = CreateFrame("Frame", "HarvesterFarmHUDCompass", UIParent)
    f:SetSize(260, 260)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:SetFrameStrata("LOW")
    f:EnableMouse(false)

    local dirs = {
        { text = "N", point = "TOP", x = 0, y = 14 },
        { text = "S", point = "BOTTOM", x = 0, y = -14 },
        { text = "W", point = "LEFT", x = -14, y = 0 },
        { text = "E", point = "RIGHT", x = 14, y = 0 },
    }
    for i = 1, #dirs do
        local d = dirs[i]
        local fs = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        fs:SetPoint("CENTER", f, d.point, d.x, d.y)
        fs:SetText(d.text)
        fs:SetTextColor(1, 0.88, 0.35, 0.85)
    end

    f:Hide()
    compassFrame = f
    return f
end

function FarmHUD.Enable()
    if enabled then
        return true
    end
    local minimap = getMinimap()
    if not minimap then
        return false
    end

    local points = {}
    local numPoints = minimap.GetNumPoints and minimap:GetNumPoints() or 0
    for i = 1, numPoints do
        local p, relTo, relP, x, y = minimap:GetPoint(i)
        points[i] = { p, relTo, relP, x, y }
    end

    local wasMouseEnabled = true
    if minimap.IsMouseEnabled then
        wasMouseEnabled = minimap:IsMouseEnabled() == true
    end
    local prevIgnoreRotate = nil
    if C_Minimap and C_Minimap.IsRotateMinimapIgnored and C_Minimap.SetIgnoreRotateMinimap then
        prevIgnoreRotate = Safe.TryBool(C_Minimap.IsRotateMinimapIgnored) == true
        Safe.TryCall(C_Minimap.SetIgnoreRotateMinimap, true)
    end

    local db = ns.Store.GetDB()
    local prevDrawGround = nil
    local hidTerrain = false
    if db.farmHudHideTerrain ~= false and C_Minimap and C_Minimap.GetDrawGroundTextures and C_Minimap.SetDrawGroundTextures then
        prevDrawGround = Safe.TryBool(C_Minimap.GetDrawGroundTextures) == true
        local okHide = Safe.TryCall(C_Minimap.SetDrawGroundTextures, false)
        if okHide then
            hidTerrain = true
        end
    end

    savedMinimapState = {
        parent = minimap:GetParent(),
        points = points,
        scale = minimap:GetScale() or 1,
        alpha = minimap:GetAlpha() or 1,
        mouseEnabled = wasMouseEnabled,
        ignoreRotate = prevIgnoreRotate,
        drawGroundTextures = prevDrawGround,
    }

    minimap:SetParent(UIParent)
    minimap:ClearAllPoints()
    minimap:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    minimap:SetScale(db.farmHudScale or 1.8)
    local targetAlpha = hidTerrain and (db.farmHudDotAlpha or 0.85) or (db.farmHudAlpha or 0.25)
    minimap:SetAlpha(targetAlpha)
    if minimap.EnableMouse then
        minimap:EnableMouse(false)
    end

    local compass = ensureCompassFrame()
    local size = (minimap:GetWidth() or 140) * (db.farmHudScale or 1.8)
    compass:SetSize(size, size)
    compass:Show()

    enabled = true
    return true
end

function FarmHUD.Disable()
    if not enabled then
        return false
    end
    local minimap = getMinimap()
    if minimap and savedMinimapState then
        minimap:SetParent(savedMinimapState.parent or UIParent)
        minimap:ClearAllPoints()
        for i = 1, #savedMinimapState.points do
            local pt = savedMinimapState.points[i]
            minimap:SetPoint(pt[1], pt[2], pt[3], pt[4], pt[5])
        end
        minimap:SetScale(savedMinimapState.scale)
        minimap:SetAlpha(savedMinimapState.alpha)
        if minimap.EnableMouse then
            minimap:EnableMouse(savedMinimapState.mouseEnabled)
        end
        if savedMinimapState.ignoreRotate ~= nil then
            Safe.TryCall(C_Minimap and C_Minimap.SetIgnoreRotateMinimap, savedMinimapState.ignoreRotate)
        end
        if savedMinimapState.drawGroundTextures ~= nil then
            Safe.TryCall(C_Minimap and C_Minimap.SetDrawGroundTextures, savedMinimapState.drawGroundTextures)
        end
    end
    savedMinimapState = nil

    if compassFrame then
        compassFrame:Hide()
    end

    enabled = false
    return true
end

function FarmHUD.Toggle()
    if enabled then
        FarmHUD.Disable()
    else
        FarmHUD.Enable()
    end
    return enabled
end

function FarmHUD.IsEnabled()
    return enabled
end

function FarmHUD.Init()
    -- FarmHUD initializes lazily when toggled via /hv hud.
end
