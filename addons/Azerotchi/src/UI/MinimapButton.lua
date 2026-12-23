---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiMinimapButtonModule
---@diagnostic disable-next-line: missing-fields
local MinimapButton = {}
ns.MinimapButton = MinimapButton

local DEFAULT_ANGLE = 195

local buttonFrame = nil
local iconTex = nil
local grumpyDot = nil
local isDragging = false

---@param angleDeg number
local function positionAtAngle(angleDeg)
    if not buttonFrame or not Minimap then
        return
    end
    local rad = math.rad(angleDeg)
    local radius = ((Minimap:GetWidth() or 140) * 0.5) + 5
    local x = math.cos(rad) * radius
    local y = math.sin(rad) * radius
    buttonFrame:ClearAllPoints()
    buttonFrame:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function updateDragAngle()
    if not Minimap or not buttonFrame then
        return
    end
    local mx, my = Minimap:GetCenter()
    if not mx or not my then
        return
    end
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    if scale and scale > 0 then
        cx = cx / scale
        cy = cy / scale
    end
    local angleDeg = math.deg(math.atan2(cy - my, cx - mx))
    ns.Store.GetSettings().minimapAngle = angleDeg
    positionAtAngle(angleDeg)
end

---@param self any
local function showTooltip(self)
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("|cff66d9efAzerotchi|r", 1, 1, 1)

    local pet = ns.Store.GetActivePet()
    if pet then
        local spInfo = ns.Species.Get(pet.species)
        local spName = (spInfo and spInfo.name) or (pet.species == "mystery" and "Mystery Egg" or tostring(pet.species))
        local stageText = pet.stage == "egg" and "Egg" or (pet.stage == "adult" and "Adult" or "Baby")
        local mood = ns.Sim.GetMoodState(pet)
        local roaming = ns.RoamUI and ns.RoamUI.IsUncontained()
        GameTooltip:AddDoubleLine(
            pet.name,
            stageText .. " " .. spName,
            1, 0.88, 0.45,
            0.85, 0.90, 0.98
        )
        GameTooltip:AddDoubleLine(
            "Status:",
            roaming and ("Roaming (" .. mood .. ")") or mood,
            0.72, 0.76, 0.82,
            pet.isGrumpy and 0.95 or 0.55, pet.isGrumpy and 0.45 or 0.92, pet.isGrumpy and 0.45 or 0.65
        )
        GameTooltip:AddDoubleLine(
            "Care:",
            string.format("Full %d%%  Energy %d%%  Mood %d%%",
                math.floor(pet.fullness + 0.5),
                math.floor(pet.energy + 0.5),
                math.floor(pet.mood + 0.5)),
            0.72, 0.76, 0.82,
            0.92, 0.94, 0.98
        )
        local prog, target = ns.Sim.GetStageProgress(pet)
        local pct = (target > 0) and math.floor(ns.Sim.Clamp(prog / target, 0, 1) * 100 + 0.5) or 100
        if pet.stage == "egg" then
            local now = ns.Store.Now()
            if ns.Sim.IsIncubating(pet, now) then
                local remMin = math.max(1, math.ceil(ns.Sim.GetIncubationRemaining(pet, now) / 60))
                GameTooltip:AddDoubleLine("Incubating:", string.format("%d%% (2x Toasty • %dm)", pct, remMin), 0.72, 0.76, 0.82, 1.0, 0.72, 0.30)
            else
                GameTooltip:AddDoubleLine("Incubating:", string.format("%d%% (%d / %d XP)", pct, math.floor(prog), target), 0.72, 0.76, 0.82, 0.72, 0.90, 1.0)
            end
        elseif pet.stage == "baby" then
            GameTooltip:AddDoubleLine("Growth:", string.format("%d%% to Adult", pct), 0.72, 0.76, 0.82, 0.72, 0.90, 1.0)
        end
        if pet.stage ~= "egg" then
            local now = ns.Store.Now()
            if ns.Sim.IsCampfireRested(pet, now) then
                local remMin = math.max(1, math.ceil(ns.Sim.GetCampfireRestedRemaining(pet, now) / 60))
                GameTooltip:AddDoubleLine("Buff:", string.format("Campfire Rested (2x XP • %dm)", remMin), 0.72, 0.76, 0.82, 1.0, 0.72, 0.30)
            end
        end
    else
        GameTooltip:AddLine("No active companion.", 0.85, 0.88, 0.95)
    end

    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Left-click: Toggle shell", 0.45, 0.85, 0.65)
    GameTooltip:AddLine("Right-click: Menu", 1.00, 0.85, 0.40)
    GameTooltip:AddLine("Drag: Move", 0.62, 0.68, 0.76)
    GameTooltip:Show()
end

function MinimapButton.Refresh()
    if not buttonFrame then
        return
    end
    local settings = ns.Store.GetSettings()
    positionAtAngle(settings.minimapAngle or DEFAULT_ANGLE)
    buttonFrame:SetShown(settings.showMinimapButton ~= false)

    local pet = ns.Store.GetActivePet()
    if iconTex then
        if not pet then
            local oTex, ou1, ou2, ov1, ov2, oFilter = ns.Assets.GetOverlayTexCoords("badge_egg")
            if oTex then
                iconTex:SetTexture(oTex, "CLAMP", "CLAMP", oFilter or "NEAREST")
                iconTex:SetTexCoord(ou1, ou2, ov1, ov2)
            end
        elseif pet.stage == "egg" then
            local eTex, eu1, eu2, ev1, ev2, eFilter = ns.Assets.GetEggTexCoords(pet.species, 1)
            iconTex:SetTexture(eTex, "CLAMP", "CLAMP", eFilter or "NEAREST")
            iconTex:SetTexCoord(eu1, eu2, ev1, ev2)
        else
            local sp = (pet.species == "mystery") and "gryphon" or pet.species
            ---@cast sp AzerotchiSpeciesId
            local st = (pet.stage == "adult") and "adult" or "baby"
            local pTex, pu1, pu2, pv1, pv2, pFilter = ns.Assets.GetPetTexCoords(sp, st, "idle", 1, false)
            iconTex:SetTexture(pTex, "CLAMP", "CLAMP", pFilter or "NEAREST")
            iconTex:SetTexCoord(pu1, pu2, pv1, pv2)
        end
    end

    if grumpyDot then
        grumpyDot:SetShown(pet ~= nil and pet.isGrumpy == true)
    end
end

---@param shown boolean
function MinimapButton.SetShown(shown)
    ns.Store.GetSettings().showMinimapButton = shown == true
    if buttonFrame then
        buttonFrame:SetShown(shown == true)
    end
end

---@return boolean
function MinimapButton.IsShown()
    return buttonFrame ~= nil and buttonFrame:IsShown() == true
end

function MinimapButton.ResetPosition()
    ns.Store.GetSettings().minimapAngle = DEFAULT_ANGLE
    positionAtAngle(DEFAULT_ANGLE)
end

function MinimapButton.Init()
    if buttonFrame or not Minimap then
        return
    end

    buttonFrame = CreateFrame("Button", "AzerotchiMinimapButton", Minimap)
    buttonFrame:SetSize(31, 31)
    buttonFrame:SetFrameStrata("MEDIUM")
    buttonFrame:SetFrameLevel(8)
    buttonFrame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    buttonFrame:RegisterForDrag("LeftButton")

    local bg = buttonFrame:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20)
    bg:SetPoint("CENTER", buttonFrame, "CENTER", 0, 0)
    bg:SetColorTexture(0.08, 0.12, 0.22, 0.96)

    iconTex = buttonFrame:CreateTexture(nil, "ARTWORK")
    iconTex:SetSize(20, 20)
    iconTex:SetPoint("CENTER", buttonFrame, "CENTER", 0, 0)

    if buttonFrame.CreateMaskTexture then
        local mask = buttonFrame:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(iconTex)
        iconTex:AddMaskTexture(mask)
        bg:AddMaskTexture(mask)
    end

    local border = buttonFrame:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", buttonFrame, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    local highlight = buttonFrame:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(buttonFrame)
    highlight:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    highlight:SetBlendMode("ADD")

    grumpyDot = CreateFrame("Frame", nil, buttonFrame)
    grumpyDot:SetSize(10, 10)
    grumpyDot:SetPoint("TOPRIGHT", buttonFrame, "TOPRIGHT", -1, -1)
    grumpyDot:SetFrameLevel((buttonFrame:GetFrameLevel() or 8) + 2)
    local dotRing = grumpyDot:CreateTexture(nil, "BACKGROUND")
    dotRing:SetAllPoints(grumpyDot)
    dotRing:SetColorTexture(0.08, 0.06, 0.06, 1.0)
    local dotFill = grumpyDot:CreateTexture(nil, "ARTWORK")
    dotFill:SetPoint("TOPLEFT", grumpyDot, "TOPLEFT", 1, -1)
    dotFill:SetPoint("BOTTOMRIGHT", grumpyDot, "BOTTOMRIGHT", -1, 1)
    dotFill:SetColorTexture(0.95, 0.35, 0.35, 1.0)
    grumpyDot:Hide()

    buttonFrame:SetScript("OnEnter", function(self)
        if not isDragging then
            showTooltip(self)
        end
    end)
    buttonFrame:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    buttonFrame:SetScript("OnDragStart", function(self)
        isDragging = true
        if GameTooltip then
            GameTooltip:Hide()
        end
        self:SetScript("OnUpdate", updateDragAngle)
    end)
    buttonFrame:SetScript("OnDragStop", function(self)
        isDragging = false
        self:SetScript("OnUpdate", nil)
    end)
    buttonFrame:SetScript("OnClick", function(self, mouseButton)
        if GameTooltip then
            GameTooltip:Hide()
        end
        if mouseButton == "RightButton" then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            if ns.ShellUI and ns.ShellUI.ToggleContextMenu then
                ns.ShellUI.ToggleContextMenu(self)
            end
        else
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            if ns.ShellUI then
                ns.ShellUI.Toggle()
            end
        end
    end)

    MinimapButton.Refresh()
end
