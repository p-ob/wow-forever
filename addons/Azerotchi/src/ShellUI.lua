---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiShellUIModule
---@diagnostic disable-next-line: missing-fields
local ShellUI = {}
ns.ShellUI = ShellUI

local SHELL_SIZE = 256
local SCREEN_W = 120
local SCREEN_H = 94
local SCREEN_OFFSET_Y = 1 -- aligns cleanly with shell.tga cavity (y: 80..174 of 256)

local shellFrame = nil
local badgeFrame = nil
local animator = nil
local currentBackdrop = "forest"
local renderedPetId = nil
local roamHidden = false

local screenBgTex = nil
local petTex = nil
local overlayTex = nil
local nameText = nil
local stageText = nil
local growthBarFill = nil
local pipFullness = nil
local pipEnergy = nil
local pipMood = nil
local badgeIconTex = nil
local badgeLabel = nil

---@param value number
---@return number r, number g, number b
local function needColor(value)
    if value <= 25 then
        return 0.95, 0.35, 0.35
    elseif value <= 55 then
        return 0.96, 0.78, 0.28
    end
    return 0.42, 0.88, 0.56
end

---@param pet AzerotchiPet
---@return string
local function stageLabel(pet)
    if pet.stage == "egg" then
        return "Egg"
    elseif pet.stage == "baby" then
        return "Baby"
    end
    return "Adult"
end

---@param frame any
---@param title string
---@param lines string[]
local function bindTooltip(frame, title, lines)
    if not frame or not frame.SetScript then
        return
    end
    frame:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(title, 1, 0.88, 0.45)
        for i = 1, #lines do
            GameTooltip:AddLine(lines[i], 0.9, 0.93, 0.98, true)
        end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

---@param parent any
---@param x number
---@param y number
---@param label string
---@param r number
---@param g number
---@param b number
---@return any fillTex
local function createNeedPip(parent, x, y, label, r, g, b)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(28, 10)
    holder:SetPoint("CENTER", parent, "CENTER", x, y)

    local bg = holder:CreateTexture(nil, "ARTWORK")
    bg:SetAllPoints(holder)
    bg:SetColorTexture(0.08, 0.10, 0.16, 0.85)

    local fill = holder:CreateTexture(nil, "OVERLAY")
    fill:SetPoint("TOPLEFT", holder, "TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 1, 1)
    fill:SetWidth(26)
    fill:SetColorTexture(r, g, b, 0.95)

    bindTooltip(holder, label, { "Gently reflects your companion's care and adventures." })
    return fill
end

---@param parent any
---@param x number
---@param y number
---@param size number
---@param tooltipTitle string
---@param tooltipBody string
---@param onClick fun(self: any, button?: string)
---@return any
local function createShellButton(parent, x, y, size, tooltipTitle, tooltipBody, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(size, size)
    btn:SetPoint("CENTER", parent, "CENTER", x, y)
    if btn.RegisterForClicks then
        btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(btn)
    hl:SetColorTexture(1, 0.95, 0.65, 0.25)

    btn:SetScript("OnClick", onClick)
    bindTooltip(btn, tooltipTitle, { tooltipBody })
    return btn
end

---@param parent any
---@param x number
---@param y number
---@param glyph string
---@param tooltipTitle string
---@param onClick fun()
---@return any
local function createRimButton(parent, x, y, glyph, tooltipTitle, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(20, 20)
    btn:SetPoint("CENTER", parent, "CENTER", x, y)

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(btn)
    bg:SetColorTexture(0.12, 0.18, 0.30, 0.92)

    local border = btn:CreateTexture(nil, "BORDER")
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 1, -1)
    border:SetColorTexture(0.85, 0.64, 0.23, 0.9)

    local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    txt:SetPoint("CENTER", btn, "CENTER", 0, 0)
    txt:SetText(glyph)

    btn:SetScript("OnClick", onClick)
    bindTooltip(btn, tooltipTitle, { "Click to open." })
    return btn
end

local function savePosition(frame)
    if not frame or not frame.GetPoint then
        return
    end
    local point, _, relPoint, x, y = frame:GetPoint(1)
    if point then
        local settings = ns.Store.GetSettings()
        settings.point = point
        settings.relPoint = relPoint
        settings.x = x
        settings.y = y
    end
end

local function applySavedPosition(frame)
    local settings = ns.Store.GetSettings()
    frame:ClearAllPoints()
    if settings.point and settings.x and settings.y then
        frame:SetPoint(settings.point, UIParent, settings.relPoint or settings.point, settings.x, settings.y)
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 320, -40)
    end
end

local function makeDraggable(frame)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if self.StartMoving then
            self:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function(self)
        if self.StopMovingOrSizing then
            self:StopMovingOrSizing()
        end
        savePosition(self)
    end)
end

local function buildBadgeFrame()
    local f = CreateFrame("Button", "AzerotchiBadgeFrame", UIParent)
    f:SetSize(164, 34)
    applySavedPosition(f)
    makeDraggable(f)

    local border = f:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints(f)
    border:SetColorTexture(0.85, 0.64, 0.23, 0.95)

    local inner = f:CreateTexture(nil, "BORDER")
    inner:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2)
    inner:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
    inner:SetColorTexture(0.11, 0.16, 0.26, 0.95)

    badgeIconTex = f:CreateTexture(nil, "ARTWORK")
    badgeIconTex:SetSize(24, 24)
    badgeIconTex:SetPoint("LEFT", f, "LEFT", 6, 0)
    local oTex, ou1, ou2, ov1, ov2 = ns.Assets.GetOverlayTexCoords("badge_egg")
    if oTex then
        badgeIconTex:SetTexture(oTex)
        badgeIconTex:SetTexCoord(ou1, ou2, ov1, ov2)
    end

    badgeLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    badgeLabel:SetPoint("LEFT", badgeIconTex, "RIGHT", 6, 0)
    badgeLabel:SetPoint("RIGHT", f, "RIGHT", -8, 0)
    badgeLabel:SetJustifyH("LEFT")
    badgeLabel:SetText("Azerotchi")

    f:SetScript("OnClick", function()
        ShellUI.SetMinimized(false)
    end)
    bindTooltip(f, "Azerotchi (Minimized)", { "Click to expand your companion shell.", "Drag to reposition." })

    f:Hide()
    return f
end

local function buildShellFrame()
    local f = CreateFrame("Frame", "AzerotchiShellFrame", UIParent)
    f:SetSize(SHELL_SIZE, SHELL_SIZE)
    applySavedPosition(f)
    makeDraggable(f)

    local shellTex = f:CreateTexture(nil, "BACKGROUND")
    shellTex:SetAllPoints(f)
    shellTex:SetTexture(ns.Assets.TEXTURES.shell)

    -- Recessed pixel screen container
    local screen = CreateFrame("Frame", nil, f)
    screen:SetSize(SCREEN_W, SCREEN_H)
    screen:SetPoint("CENTER", f, "CENTER", 0, SCREEN_OFFSET_Y)

    screenBgTex = screen:CreateTexture(nil, "BACKGROUND")
    screenBgTex:SetAllPoints(screen)

    petTex = screen:CreateTexture(nil, "ARTWORK")
    petTex:SetSize(56, 56)
    petTex:SetPoint("CENTER", screen, "CENTER", 0, 2)

    overlayTex = screen:CreateTexture(nil, "OVERLAY")
    overlayTex:SetSize(26, 26)
    overlayTex:SetPoint("TOPRIGHT", screen, "TOPRIGHT", -4, -4)
    overlayTex:Hide()

    -- Bottom screen nameplate & growth bar
    local plateBg = screen:CreateTexture(nil, "ARTWORK")
    plateBg:SetPoint("BOTTOMLEFT", screen, "BOTTOMLEFT", 0, 0)
    plateBg:SetPoint("BOTTOMRIGHT", screen, "BOTTOMRIGHT", 0, 0)
    plateBg:SetHeight(18)
    plateBg:SetColorTexture(0.06, 0.08, 0.13, 0.78)

    nameText = screen:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("BOTTOMLEFT", screen, "BOTTOMLEFT", 4, 4)
    nameText:SetJustifyH("LEFT")
    nameText:SetText("No Pet")

    stageText = screen:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    stageText:SetPoint("BOTTOMRIGHT", screen, "BOTTOMRIGHT", -4, 4)
    stageText:SetJustifyH("RIGHT")
    stageText:SetText("")

    growthBarFill = screen:CreateTexture(nil, "OVERLAY")
    growthBarFill:SetPoint("BOTTOMLEFT", screen, "BOTTOMLEFT", 0, 0)
    growthBarFill:SetHeight(2)
    growthBarFill:SetWidth(1)
    growthBarFill:SetColorTexture(0.45, 0.85, 0.98, 0.95)

    -- Upper arc need pips (Fullness, Energy, Mood)
    pipFullness = createNeedPip(f, -34, 62, "Fullness", 0.96, 0.68, 0.28)
    pipEnergy = createNeedPip(f, 0, 66, "Energy", 0.36, 0.82, 0.98)
    pipMood = createNeedPip(f, 34, 62, "Mood", 0.95, 0.42, 0.58)

    -- 3 curved Tamagotchi buttons aligned over shell.tga golden buttons
    createShellButton(f, -40, -78, 28, "Snack", "Toss your companion a tasty treat (+Fullness).", function()
        local pet = ns.Store.GetActivePet()
        if not pet then
            if ns.AdoptionUI then ns.AdoptionUI.Show() end
            return
        end
        local now = ns.Store.Now()
        local tickRes = ns.Store.TickActivePet(now)
        if ns.OnPetUpdated then ns.OnPetUpdated(pet, tickRes) end
        ns.Sim.Feed(pet, nil, now)
        ShellUI.TriggerReaction("eat")
        if ns.RoamUI then ns.RoamUI.TriggerReaction("eat") end
        if ns.Sound then ns.Sound.PlayReaction("eat", { manual = true }) end
        if ns.OnPetUpdated then
            ns.OnPetUpdated(pet, nil)
        else
            ShellUI.Refresh()
        end
    end)

    createShellButton(f, 0, -86, 28, "Pet / Boop", "Give your companion a gentle boop (+Mood).", function()
        local pet = ns.Store.GetActivePet()
        if not pet then
            if ns.AdoptionUI then ns.AdoptionUI.Show() end
            return
        end
        local now = ns.Store.Now()
        local tickRes = ns.Store.TickActivePet(now)
        if ns.OnPetUpdated then ns.OnPetUpdated(pet, tickRes) end
        ns.Sim.Pet(pet, now)
        ShellUI.TriggerReaction("pet_boop")
        if ns.RoamUI then ns.RoamUI.TriggerReaction("pet_boop") end
        if ns.Sound then ns.Sound.PlayReaction("pet_boop", { manual = true }) end
        if ns.OnPetUpdated then
            ns.OnPetUpdated(pet, nil)
        else
            ShellUI.Refresh()
        end
    end)

    createShellButton(f, 40, -78, 28, "Nap / Menagerie", "Left-click: Tuck in for a nap (+Energy).\nRight-click: Open Menagerie & Settings.", function(_, button)
        if button == "RightButton" then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            if ns.MenagerieUI then ns.MenagerieUI.Toggle() end
            return
        end
        local pet = ns.Store.GetActivePet()
        if not pet then
            if ns.AdoptionUI then ns.AdoptionUI.Show() end
            return
        end
        local now = ns.Store.Now()
        local tickRes = ns.Store.TickActivePet(now)
        if ns.OnPetUpdated then ns.OnPetUpdated(pet, tickRes) end
        ns.Sim.Nap(pet, nil, now)
        ShellUI.TriggerReaction("sleep", 3.5)
        if ns.RoamUI then ns.RoamUI.TriggerReaction("sleep", 3.5) end
        if ns.Sound then ns.Sound.PlayReaction("sleep", { manual = true }) end
        if ns.OnPetUpdated then
            ns.OnPetUpdated(pet, nil)
        else
            ShellUI.Refresh()
        end
    end)

    -- Rim utility buttons (Menagerie left, Minimize right, Let Out / Call Home lower-right rim)
    createRimButton(f, -66, 60, "M", "Menagerie", function()
        if ns.MenagerieUI then
            ns.MenagerieUI.Toggle()
        end
    end)
    createRimButton(f, 66, 60, "-", "Minimize to Badge", function()
        ShellUI.SetMinimized(true)
    end)
    createRimButton(f, 76, 36, "U", "Let Out / Call Home (Uncontained Mode)", function()
        if not ns.RoamUI then
            return
        end
        if ns.RoamUI.IsUncontained() then
            ns.RoamUI.Contain("manual")
            ns.Print("Called your companion back into its shell.")
        else
            local ok, reason = ns.RoamUI.LetOut(true)
            if not ok then
                if reason == "contained_only" then
                    ns.Print("Contained Mode Only is enabled in AddOn Settings.")
                elseif reason == "instance" then
                    ns.Print("Your companion stays safely inside its shell until the dungeon is cleared.")
                elseif reason == "combat" then
                    ns.Print("Your companion stays inside its shell during combat.")
                elseif reason == "egg" then
                    ns.Print("Your egg needs to hatch before it can roam outside!")
                end
            end
        end
    end)

    -- Live animation stepper (advances animator even while roaming so timed reactions expire instead of freezing)
    f:SetScript("OnUpdate", function(_, dt)
        if not animator then
            return
        end
        animator:Step(dt)
        if not roamHidden then
            animator:ApplyToTextures(petTex, overlayTex, screen, 0, 4, 38, 26)
        end
    end)

    f:Hide()
    return f
end

function ShellUI.Init()
    if shellFrame then
        return
    end
    animator = ns.Animator.Create({ species = "gryphon", stage = "egg", baseState = "idle" })
    shellFrame = buildShellFrame()
    badgeFrame = buildBadgeFrame()
    ShellUI.SetBackdrop("forest")
    ShellUI.ApplyScale()
    ShellUI.Refresh()
end

---@param backdropId AzerotchiBackdropId
function ShellUI.SetBackdrop(backdropId)
    currentBackdrop = backdropId or "forest"
    if not screenBgTex then
        return
    end
    local tex, u1, u2, v1, v2 = ns.Assets.GetBackdropTexCoords(currentBackdrop)
    screenBgTex:SetTexture(tex)
    screenBgTex:SetTexCoord(u1, u2, v1, v2)
end

---@return AzerotchiBackdropId
function ShellUI.GetBackdrop()
    return currentBackdrop
end

function ShellUI.ApplyScale()
    local settings = ns.Store.GetSettings()
    local scale = ns.Sim.Clamp(settings.shellScale or 1.0, 0.6, 1.6)
    if shellFrame and shellFrame.SetScale then
        shellFrame:SetScale(scale)
    end
end

---@param reactionId AzerotchiReactionId
---@param durationOverride? number
function ShellUI.TriggerReaction(reactionId, durationOverride)
    if not animator then
        return
    end
    animator:TriggerReaction(reactionId, durationOverride)
    if shellFrame and petTex and not roamHidden then
        animator:ApplyToTextures(petTex, overlayTex, nil, 0, 4, 38, 26)
    end
end

---@return AzerotchiAnimatorInstance?
function ShellUI.GetAnimator()
    return animator
end

---@param minimized boolean
function ShellUI.SetMinimized(minimized)
    local settings = ns.Store.GetSettings()
    settings.minimized = minimized == true
    if not shellFrame or not badgeFrame then
        return
    end
    if settings.minimized then
        shellFrame:Hide()
        applySavedPosition(badgeFrame)
        badgeFrame:Show()
    else
        badgeFrame:Hide()
        applySavedPosition(shellFrame)
        shellFrame:Show()
    end
    ShellUI.Refresh()
end

function ShellUI.Show()
    if not shellFrame then
        ShellUI.Init()
    end
    local settings = ns.Store.GetSettings()
    if settings.minimized then
        if badgeFrame then badgeFrame:Show() end
        if shellFrame then shellFrame:Hide() end
    else
        if shellFrame then shellFrame:Show() end
        if badgeFrame then badgeFrame:Hide() end
    end
    ShellUI.Refresh()
end

function ShellUI.Hide()
    if shellFrame then shellFrame:Hide() end
    if badgeFrame then badgeFrame:Hide() end
end

function ShellUI.Toggle()
    if not shellFrame then
        ShellUI.Init()
    end
    local anyShown = (shellFrame and shellFrame:IsShown()) or (badgeFrame and badgeFrame:IsShown())
    if anyShown then
        ShellUI.Hide()
    else
        ShellUI.Show()
    end
end

---@param hidden boolean
function ShellUI.SetRoamHidden(hidden)
    roamHidden = hidden == true
    if petTex then
        if roamHidden then
            petTex:Hide()
        else
            petTex:Show()
        end
    end
    if overlayTex and roamHidden then
        overlayTex:Hide()
    end
    ShellUI.Refresh()
end

function ShellUI.Refresh()
    if not shellFrame then
        return
    end
    local pet = ns.Store.GetActivePet()
    if not pet then
        renderedPetId = nil
        if nameText then nameText:SetText("Adopt an Egg!") end
        if stageText then stageText:SetText("") end
        if badgeLabel then badgeLabel:SetText("Adopt an Egg") end
        if badgeIconTex then
            local oTex, ou1, ou2, ov1, ov2 = ns.Assets.GetOverlayTexCoords("badge_egg")
            if oTex then
                badgeIconTex:SetTexture(oTex)
                badgeIconTex:SetTexCoord(ou1, ou2, ov1, ov2)
            end
        end
        if growthBarFill then growthBarFill:SetWidth(1) end
        if pipFullness then
            pipFullness:SetColorTexture(0.25, 0.28, 0.36, 0.6)
            pipFullness:SetWidth(1)
        end
        if pipEnergy then
            pipEnergy:SetColorTexture(0.25, 0.28, 0.36, 0.6)
            pipEnergy:SetWidth(1)
        end
        if pipMood then
            pipMood:SetColorTexture(0.25, 0.28, 0.36, 0.6)
            pipMood:SetWidth(1)
        end
        if animator then
            animator:ClearReaction()
            animator.species = "mystery"
            animator.stage = "egg"
            animator:SetBaseState("idle")
            animator:ApplyToTextures(petTex, overlayTex, nil, 0, 4, 38, 26)
        end
        return
    end

    if animator then
        if renderedPetId ~= pet.id then
            animator:ClearReaction()
            renderedPetId = pet.id
        end
        animator:SyncFromPet(pet)
        if not roamHidden then
            animator:ApplyToTextures(petTex, overlayTex, nil, 0, 4, 38, 26)
        end
    else
        renderedPetId = pet.id
    end

    if nameText then
        nameText:SetText(pet.name)
    end
    if stageText then
        stageText:SetText(roamHidden and "Roaming" or stageLabel(pet))
    end

    local prog, target = ns.Sim.GetStageProgress(pet)
    local ratio = (target > 0) and ns.Sim.Clamp(prog / target, 0, 1) or 1
    if growthBarFill then
        growthBarFill:SetWidth(math.max(2, math.floor(SCREEN_W * ratio)))
    end

    if pipFullness then
        local r, g, b = needColor(pet.fullness)
        pipFullness:SetColorTexture(r, g, b, 0.95)
        pipFullness:SetWidth(math.max(2, math.floor(26 * (pet.fullness / 100))))
    end
    if pipEnergy then
        local r, g, b = needColor(pet.energy)
        pipEnergy:SetColorTexture(r, g, b, 0.95)
        pipEnergy:SetWidth(math.max(2, math.floor(26 * (pet.energy / 100))))
    end
    if pipMood then
        local r, g, b = needColor(pet.mood)
        pipMood:SetColorTexture(r, g, b, 0.95)
        pipMood:SetWidth(math.max(2, math.floor(26 * (pet.mood / 100))))
    end

    if badgeLabel then
        local mood = ns.Sim.GetMoodState(pet)
        badgeLabel:SetText(pet.name .. " • " .. mood)
    end
    if badgeIconTex then
        if pet.stage == "egg" then
            local eTex, eu1, eu2, ev1, ev2 = ns.Assets.GetEggTexCoords(pet.species, 1)
            badgeIconTex:SetTexture(eTex)
            badgeIconTex:SetTexCoord(eu1, eu2, ev1, ev2)
        else
            local sp = (pet.species == "mystery") and "gryphon" or pet.species
            ---@cast sp AzerotchiSpeciesId
            local st = (pet.stage == "adult") and "adult" or "baby"
            local pTex, pu1, pu2, pv1, pv2 = ns.Assets.GetPetTexCoords(sp, st, "idle", 1, false)
            badgeIconTex:SetTexture(pTex)
            badgeIconTex:SetTexCoord(pu1, pu2, pv1, pv2)
        end
    end
end
