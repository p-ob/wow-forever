---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiRoamUIModule
---@diagnostic disable-next-line: missing-fields
local RoamUI = {}
ns.RoamUI = RoamUI

local ROAM_MIN_X = -260
local ROAM_MAX_X = 260
local ROAM_Y = 34
local WALK_SPEED = 36

local REACTION_BUBBLES = {
    eat = "*munch*",
    drink = "*sip*",
    death = "Eek!!",
    sick = "*cough*",
    falling = "Waaah!",
    dungeon_clear = "Victory!!",
    boss_kill = "We did it!",
    boss_pull = "Go get 'em!",
    quest_complete = "Quest done!",
    level_up = "Ding!!",
    thanks = "Thanks!",
    wave = "Hiya!",
    dance = "*boogie*",
    pet_boop = "*happy*",
    fishing = "Ooh, fish!",
    swimming = "*splash*",
    hatch = "Hello!",
    evolve = "All grown!",
}

local roamFrame = nil
local petTex = nil
local overlayTex = nil
local bubbleFrame = nil
local bubbleText = nil
local animator = nil
local renderedPetId = nil

local state = {
    initialized = false,
    uncontained = false,
    calmSince = nil,
    posX = 0,
    facing = 1,
    walking = true,
    phaseRemaining = 4.0,
    bubbleRemaining = 0,
}

---@return boolean allowed
---@return string? reason
function RoamUI.CanLeaveShell()
    local pet = ns.Store.GetActivePet()
    if not pet then
        return false, "no_pet"
    end
    if pet.stage == "egg" then
        return false, "egg"
    end
    local settings = ns.Store.GetSettings()
    if settings.containedOnly then
        return false, "contained_only"
    end
    if ns.Hooks and ns.Hooks.IsInstanceContainmentActive() then
        return false, "instance"
    end
    if settings.autoContainInCombat and ns.Hooks and ns.Hooks.IsInCombat() then
        return false, "combat"
    end
    return true, nil
end

---@return boolean
function RoamUI.IsUncontained()
    return state.uncontained == true
end

---@return number?
function RoamUI.GetCalmSince()
    return state.calmSince
end

---@param now? number
---@return number remainingSeconds
function RoamUI.GetCalmRemaining(now)
    if state.uncontained then
        return 0
    end
    if not state.calmSince then
        local settings = ns.Store.GetSettings()
        return settings.calmCooldownSec or 180
    end
    local ts = now or ns.Store.Now()
    local cooldown = ns.Store.GetSettings().calmCooldownSec or 180
    local elapsed = ts - state.calmSince
    if elapsed >= cooldown then
        return 0
    end
    return cooldown - elapsed
end

---@param text? string
---@param duration? number
function RoamUI.ShowBubble(text, duration)
    if not bubbleFrame or not bubbleText then
        return
    end
    if type(text) ~= "string" or text == "" then
        state.bubbleRemaining = 0
        bubbleFrame:Hide()
        return
    end
    bubbleText:SetText(text)
    state.bubbleRemaining = duration or 3.0
    bubbleFrame:Show()
end

local function syncShellVisibility()
    if ns.ShellUI and ns.ShellUI.SetRoamHidden then
        ns.ShellUI.SetRoamHidden(state.uncontained)
    end
end

local function buildRoamFrame()
    local f = CreateFrame("Button", "AzerotchiRoamFrame", UIParent)
    f:SetSize(64, 64)
    f:SetPoint("BOTTOM", UIParent, "BOTTOM", state.posX, ROAM_Y)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    if f.RegisterForClicks then
        f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end

    petTex = f:CreateTexture(nil, "ARTWORK")
    petTex:SetSize(64, 64)
    petTex:SetPoint("CENTER", f, "CENTER", 0, 0)

    overlayTex = f:CreateTexture(nil, "OVERLAY")
    overlayTex:SetSize(28, 28)
    overlayTex:SetPoint("TOPRIGHT", f, "TOPRIGHT", 6, 10)
    overlayTex:Hide()

    bubbleFrame = CreateFrame("Frame", "AzerotchiRoamBubble", f)
    bubbleFrame:SetSize(96, 22)
    bubbleFrame:SetPoint("BOTTOM", f, "TOP", 0, 4)

    local bBorder = bubbleFrame:CreateTexture(nil, "BACKGROUND")
    bBorder:SetAllPoints(bubbleFrame)
    bBorder:SetColorTexture(0.85, 0.64, 0.23, 0.95)

    local bInner = bubbleFrame:CreateTexture(nil, "BORDER")
    bInner:SetPoint("TOPLEFT", bubbleFrame, "TOPLEFT", 1, -1)
    bInner:SetPoint("BOTTOMRIGHT", bubbleFrame, "BOTTOMRIGHT", -1, 1)
    bInner:SetColorTexture(0.10, 0.14, 0.23, 0.96)

    bubbleText = bubbleFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bubbleText:SetPoint("CENTER", bubbleFrame, "CENTER", 0, 0)
    bubbleText:SetText("")
    bubbleFrame:Hide()

    f:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            RoamUI.Contain("manual")
            return
        end
        local pet = ns.Store.GetActivePet()
        if not pet then
            return
        end
        local now = ns.Store.Now()
        local tickRes = ns.Store.TickActivePet(now)
        if ns.OnPetUpdated then ns.OnPetUpdated(pet, tickRes) end
        ns.Sim.Pet(pet, now)
        RoamUI.TriggerReaction("pet_boop")
        if ns.OnPetUpdated then ns.OnPetUpdated(pet, nil) end
    end)

    f:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        local pet = ns.Store.GetActivePet()
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(pet and pet.name or "Azerotchi", 1, 0.88, 0.45)
        GameTooltip:AddLine("Left-click: Pet / Boop", 0.9, 0.93, 0.98)
        GameTooltip:AddLine("Right-click: Return to shell", 0.9, 0.93, 0.98)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    f:SetScript("OnUpdate", function(_, dt)
        RoamUI.Step(dt)
    end)

    f:Hide()
    return f
end

function RoamUI.Init()
    if state.initialized then
        return
    end
    state.initialized = true
    animator = ns.Animator.Create({ species = "gryphon", stage = "baby", baseState = "walk" })
    roamFrame = buildRoamFrame()
    state.calmSince = ns.Store.Now()
    RoamUI.Refresh()
end

---Releases the companion from its shell into Uncontained roaming mode (if allowed).
---@param manual? boolean
---@return boolean released
---@return string? blockedReason
function RoamUI.LetOut(manual)
    if not state.initialized then
        RoamUI.Init()
    end
    local allowed, reason = RoamUI.CanLeaveShell()
    if not allowed then
        return false, reason
    end
    if state.uncontained then
        return true, nil
    end

    state.uncontained = true
    state.walking = true
    state.phaseRemaining = 4.0
    if roamFrame then
        roamFrame:ClearAllPoints()
        roamFrame:SetPoint("BOTTOM", UIParent, "BOTTOM", state.posX, ROAM_Y)
        roamFrame:Show()
    end
    RoamUI.Refresh()
    syncShellVisibility()
    if manual then
        RoamUI.TriggerReaction("wave", 2.5)
    end
    return true, nil
end

---Recalls the companion back into its shell.
---@param reason? string
---@param now? number
function RoamUI.Contain(reason, now)
    local wasOut = state.uncontained
    state.uncontained = false
    state.bubbleRemaining = 0
    if animator then
        animator:ClearReaction()
    end
    if bubbleFrame then
        bubbleFrame:Hide()
    end
    if roamFrame then
        roamFrame:Hide()
    end
    if reason == "combat" then
        state.calmSince = nil
    elseif reason == "manual" or reason == "instance" or reason == "setting" then
        state.calmSince = now or ns.Store.Now()
    end
    if wasOut then
        syncShellVisibility()
    end
end

---@param now? number
function RoamUI.OnCombatStart(now)
    state.calmSince = nil
    local settings = ns.Store.GetSettings()
    if settings.autoContainInCombat and state.uncontained then
        RoamUI.Contain("combat", now)
    end
end

---@param now? number
function RoamUI.OnCombatEnd(now)
    -- Start the anti-yo-yo calm timer from the moment combat ends.
    state.calmSince = now or ns.Store.Now()
end

---@param now? number
function RoamUI.OnInstanceStateChanged(now)
    if ns.Hooks and ns.Hooks.IsInstanceContainmentActive() then
        if state.uncontained then
            RoamUI.Contain("instance", now)
        end
        state.calmSince = nil
    elseif not state.calmSince and not (ns.Hooks and ns.Hooks.IsInCombat()) then
        state.calmSince = now or ns.Store.Now()
    end
end

---@param now? number
function RoamUI.OnInstanceClear(now)
    -- Dungeon fully cleared! Pop out to celebrate unless Contained Mode Only is enabled.
    state.calmSince = now or ns.Store.Now()
    local ok = RoamUI.LetOut(false)
    if ok then
        RoamUI.TriggerReaction("dungeon_clear", 6.0)
    end
end

---Checks the anti-yo-yo calm cooldown and releases the pet automatically once calm enough.
---@param now? number
---@return boolean released
function RoamUI.CheckCalmTimer(now)
    if state.uncontained then
        return false
    end
    if not state.calmSince then
        return false
    end
    local allowed = RoamUI.CanLeaveShell()
    if not allowed then
        return false
    end
    if RoamUI.GetCalmRemaining(now) <= 0 then
        local ok = RoamUI.LetOut(false)
        if ok then
            RoamUI.ShowBubble("Stretch time!", 2.5)
        end
        return ok
    end
    return false
end

---@param reactionId AzerotchiReactionId
---@param durationOverride? number
function RoamUI.TriggerReaction(reactionId, durationOverride)
    if not state.uncontained or not animator then
        return
    end
    local accepted = animator:TriggerReaction(reactionId, durationOverride)
    if accepted then
        local text = REACTION_BUBBLES[reactionId]
        if text then
            RoamUI.ShowBubble(text, (durationOverride and durationOverride > 0) and durationOverride or 3.0)
        end
        animator:ApplyToTextures(petTex, overlayTex, roamFrame, 0, 0, 22, 24)
    end
end

---@param expectedReaction AzerotchiReactionId
function RoamUI.ClearReactionIf(expectedReaction)
    if animator and animator:GetCurrentReactionId() == expectedReaction then
        animator:ClearReaction()
        RoamUI.ShowBubble(nil)
    end
end

---@param dt number
function RoamUI.Step(dt)
    if not state.uncontained or not animator or not roamFrame then
        return
    end
    local pet = ns.Store.GetActivePet()
    if not pet or pet.stage == "egg" then
        RoamUI.Contain("egg")
        return
    end

    if state.bubbleRemaining > 0 then
        state.bubbleRemaining = state.bubbleRemaining - dt
        if state.bubbleRemaining <= 0 then
            state.bubbleRemaining = 0
            if bubbleFrame then bubbleFrame:Hide() end
        end
    end

    local hasReaction = animator.activeReaction ~= nil
    if not hasReaction then
        state.phaseRemaining = state.phaseRemaining - dt
        if state.phaseRemaining <= 0 then
            state.walking = not state.walking
            if state.walking then
                state.phaseRemaining = 4.5
                animator:SetBaseState("walk")
            else
                state.phaseRemaining = 3.0
                animator:SyncFromPet(pet)
            end
        end

        if state.walking then
            state.posX = state.posX + (state.facing * WALK_SPEED * dt)
            if state.posX >= ROAM_MAX_X then
                state.posX = ROAM_MAX_X
                state.facing = -1
            elseif state.posX <= ROAM_MIN_X then
                state.posX = ROAM_MIN_X
                state.facing = 1
            end
            animator:SetFacing(state.facing)
            animator:SetBaseState("walk")
            roamFrame:ClearAllPoints()
            roamFrame:SetPoint("BOTTOM", UIParent, "BOTTOM", state.posX, ROAM_Y)
        end
    end

    animator:Step(dt)
    animator:ApplyToTextures(petTex, overlayTex, roamFrame, 0, 0, 22, 24)
end

function RoamUI.Refresh()
    if not state.initialized then
        return
    end
    local pet = ns.Store.GetActivePet()
    if not pet or pet.stage == "egg" then
        if state.uncontained then
            RoamUI.Contain("egg")
        end
        renderedPetId = nil
        return
    end

    if animator then
        if renderedPetId ~= pet.id then
            animator:ClearReaction()
            renderedPetId = pet.id
        end
        animator:SyncFromPet(pet)
        if state.walking and not animator.activeReaction then
            animator:SetBaseState("walk")
        end
        if state.uncontained then
            animator:ApplyToTextures(petTex, overlayTex, roamFrame, 0, 0, 22, 24)
        end
    end
end

---@return AzerotchiAnimatorInstance?
function RoamUI.GetAnimator()
    return animator
end

---@return number
function RoamUI.GetPosX()
    return state.posX
end
