---@type string, AzerotchiNS
local _, ns = ...

local C = ns.C
local STAGE = C.STAGE
local CARE = C.CARE
local DISABLED_REASON = C.CARE_DISABLED_REASON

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
local shellInteractives = {}
local careButtons = {}
local contextMenuFrame = nil
local contextMenuBackdrop = nil
local contextMenuRows = {}
---@type AzerotchiAnimatorInstance?
local animator = nil
local currentBackdrop = "forest"
local displayedBackdrop = nil
local renderedPetId = nil
local roamHidden = false
local userHidden = false
local inCombatState = false
local combatFadeAlpha = 0.35

local screenBgTex = nil
---@type any
local screenBgFadeTex = nil
---@type { elapsed: number, duration: number, pendingBg?: AzerotchiBackdropId }?
local backdropFade = nil
local BACKDROP_FADE_DURATION = 0.65
local shellTex = nil
local runeGlowTex = nil
local runePulseClock = 0
local activeRuneColor = { 1.0, 0.72, 0.25 }
local badgeAccentTex = nil
---@type AzerotchiSkyRendererInstance?
local skyRenderer = nil
local petTex = nil
local cosmeticTex = nil
local overlayTex = nil
local visitorPetTex = nil
local visitorCosmeticTex = nil
local visitorOverlayTex = nil
local visitorAnimator = nil
---@type { cameo: AzerotchiPlaydateCameo, elapsed: number, sceneStarted: boolean, exitStarted: boolean }?
local visitorCameo = nil
local CAMEO_TRANSITION_SECONDS = 0.90
local playdatePrompt = nil
local playdatePromptTitle = nil
local playdateAcceptBtn = nil
local tumbleweedTex = nil
local tumbleClock = 0
local portalTex = nil
local shellPortal = nil
local PORTAL_DURATION = 0.55
local powerOffCurtainTex = nil
local powerLogoTex = nil
---@type { elapsed: number, soundPlayed: boolean, wakeTriggered: boolean, isEgg: boolean, ownedReaction?: AzerotchiReactionId }?
local powerOnState = nil
local POWER_ON = {
    LCD_WARM_END = 0.30,
    DROP_END = 1.05,
    CHIME_HOLD_END = 1.60,
    FADE_END = 2.05,
    SLEEP_END = 3.20,
    TOTAL = 4.80,
}

-- Multi-beat Egg -> Baby hatch & Baby -> Adult evolution ceremonies (#463)
-- Grouped in one table to stay well below Lua 5.1's 60-upvalue-per-function limit.
local ceremony = {
    BEAT1_END = 1.50,
    BEAT2_END = 2.00,
    TOTAL = 4.50,
    ---@type any
    screen = nil,
    ---@type any
    flashTex = nil,
    ---@type any
    burstTex = nil,
    ---@type { kind: "hatch"|"evolve", petId: string, species: AzerotchiSpeciesId, eggSpecies: AzerotchiEggChoice, elapsed: number, revealed: boolean, crackTick1: boolean, crackTick2: boolean, voicePlayed: boolean }?
    state = nil,
}

---@param restoreTrueStage? boolean
function ceremony.cancel(restoreTrueStage)
    local prev = ceremony.state
    local hadCeremony = prev ~= nil
    local ownedReaction = (prev and prev.revealed) and prev.kind or nil
    ceremony.state = nil
    if ceremony.flashTex then ceremony.flashTex:Hide() end
    if ceremony.burstTex then ceremony.burstTex:Hide() end
    if petTex then
        petTex:SetSize(64, 64)
        if petTex.SetVertexColor then
            petTex:SetVertexColor(1, 1, 1, 1)
        end
    end
    if hadCeremony and animator then
        animator:InvalidateTextureCache()
        if ownedReaction and animator:GetCurrentReactionId() == ownedReaction then
            animator:ClearReaction()
        end
        if restoreTrueStage then
            local active = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
            if active then
                animator:SyncFromPet(active)
                local persistent = ns.Hooks and ns.Hooks.GetPersistentReaction and ns.Hooks.GetPersistentReaction() or nil
                if persistent then
                    animator:TriggerReaction(persistent, 0)
                end
                if not roamHidden and petTex then
                    animator:ApplyToTextures(petTex, overlayTex, ceremony.screen, 0, 4, 38, 26, 26, cosmeticTex)
                end
            end
        end
    end
end

---@param dt number
---@param activePet AzerotchiPet
---@param screen any
---@return boolean handled
---@return AzerotchiRenderSnapshot? snap
function ceremony.step(dt, activePet, screen)
    local cs = ceremony.state
    if not cs or not animator then
        return false, nil
    end
    local inCombat = inCombatState or (ns.Hooks and ns.Hooks.IsInCombat and ns.Hooks.IsInCombat() == true)
    local isDead = ns.Hooks and ns.Hooks.IsDead and ns.Hooks.IsDead() == true
    if inCombat or isDead or roamHidden or (activePet.id ~= cs.petId) then
        ceremony.cancel(true)
        return false, nil
    end
    cs.elapsed = cs.elapsed + (dt or 0)
    local e = cs.elapsed
    local flashTex = ceremony.flashTex
    local burstTex = ceremony.burstTex
    local snap = nil

    -- Process the one-shot reveal threshold before selecting the render beat so frame hitches
    -- jumping across Beat 2 still perform the stage reveal, invalidate cached textures, and play fanfare.
    local revealAt = ceremony.BEAT1_END + (ceremony.BEAT2_END - ceremony.BEAT1_END) * 0.25
    if (not cs.revealed) and e >= revealAt then
        cs.revealed = true
        animator:InvalidateTextureCache()
        animator:SyncFromPet(activePet)
        animator:TriggerReaction(cs.kind, 3.0, 65)
        if ns.Sound then
            ns.Sound.PlayReaction(cs.kind, { milestone = true })
        end
    end

    if e < ceremony.BEAT1_END then
        local p = math.max(0, math.min(1, e / ceremony.BEAT1_END))
        if cosmeticTex then cosmeticTex:Hide() end
        if overlayTex then overlayTex:Hide() end
        if burstTex then burstTex:Hide() end
        if cs.kind == "hatch" then
            if not cs.crackTick1 and e >= 0.05 then
                cs.crackTick1 = true
                if ns.Sound then ns.Sound.Play("voice_egg", { manual = true }) end
            elseif not cs.crackTick2 and e >= 0.90 then
                cs.crackTick2 = true
                if ns.Sound then ns.Sound.Play("voice_egg", { manual = true }) end
            end
            local eggFrame = (math.floor(e * (4 + p * 8)) % 4) + 1
            local eTex, eu1, eu2, ev1, ev2, eFilter = ns.Assets.GetEggTexCoords(cs.eggSpecies, eggFrame)
            if petTex and eTex then
                petTex:SetTexture(eTex, "CLAMP", "CLAMP", eFilter or "LINEAR")
                petTex:SetTexCoord(eu1, eu2, ev1, ev2)
                petTex:SetSize(64, 64)
                if petTex.SetVertexColor then
                    petTex:SetVertexColor(1, 1 - 0.06 * p, 1 - 0.16 * p, 1)
                end
                local freq = 14 + p * 22
                local amp = 1.5 + p * 4.5
                local shiverX = math.sin(e * freq) * amp
                local hopBurst = 0
                if (e >= 0.30 and e <= 0.48) or (e >= 0.80 and e <= 0.98) or (e >= 1.22 and e <= 1.44) then
                    hopBurst = math.abs(math.sin(e * 22)) * (4 + p * 5)
                end
                petTex:ClearAllPoints()
                petTex:SetPoint("CENTER", screen, "CENTER", shiverX, 4 + hopBurst)
                petTex:Show()
            end
            if flashTex then
                local warmA = (p > 0.65) and ((p - 0.65) / 0.35 * 0.22) or 0
                if warmA > 0.01 then
                    flashTex:SetColorTexture(1.0, 0.94, 0.72, warmA)
                    flashTex:Show()
                else
                    flashTex:Hide()
                end
            end
        else
            -- Baby -> Adult anticipation: classic handheld silhouette pulse between Baby & Adult
            local phase = e * (4 + p * 12)
            local showAdult = (math.floor(phase) % 2 == 1)
            local st = showAdult and "adult" or "baby"
            local pTex, pu1, pu2, pv1, pv2, pFilter = ns.Assets.GetPetTexCoords(cs.species, st, "idle", 1, false)
            if petTex and pTex then
                petTex:SetTexture(pTex, "CLAMP", "CLAMP", pFilter or "LINEAR")
                petTex:SetTexCoord(pu1, pu2, pv1, pv2)
                petTex:SetSize(64, 64)
                if petTex.SetVertexColor then
                    local glow = 0.5 + 0.5 * math.sin(e * 18)
                    petTex:SetVertexColor(1, 0.94 + 0.06 * glow, 0.72 + 0.28 * glow, 1)
                end
                petTex:ClearAllPoints()
                petTex:SetPoint("CENTER", screen, "CENTER", 0, 4 + p * 6)
                petTex:Show()
            end
            if flashTex then
                flashTex:SetColorTexture(1.0, 0.92, 0.60, p * 0.28)
                flashTex:Show()
            end
        end
    elseif e < ceremony.BEAT2_END then
        local p = math.max(0, math.min(1, (e - ceremony.BEAT1_END) / (ceremony.BEAT2_END - ceremony.BEAT1_END)))
        if cs.revealed then
            snap = animator:ApplyToTextures(petTex, overlayTex, screen, 0, 4, 38, 26, 26, cosmeticTex)
        end
        if flashTex then
            local flashA = (p < 0.25) and (0.25 + 0.70 * (p / 0.25)) or (0.95 * (1 - (p - 0.25) / 0.75))
            if cs.kind == "hatch" then
                flashTex:SetColorTexture(1.0, 0.96, 0.80, math.max(0, flashA))
            else
                flashTex:SetColorTexture(1.0, 0.94, 0.65, math.max(0, flashA))
            end
            flashTex:Show()
        end
        if burstTex then
            local burstSz = math.floor(20 + p * 68 + 0.5)
            local burstA = math.max(0, math.sin(p * math.pi))
            burstTex:SetSize(burstSz, burstSz)
            if burstTex.SetAlpha then
                burstTex:SetAlpha(burstA)
            end
            burstTex:Show()
        end
    elseif e < ceremony.TOTAL then
        if flashTex then flashTex:Hide() end
        if burstTex then burstTex:Hide() end
        if (not cs.voicePlayed) and e >= (ceremony.BEAT2_END + 0.15) then
            cs.voicePlayed = true
            if ns.Sound then
                ns.Sound.PlayVoice("happy", { manual = true, pet = activePet })
            end
        end
        snap = animator:ApplyToTextures(petTex, overlayTex, screen, 0, 4, 38, 26, 26, cosmeticTex)
        -- Squash-and-stretch entrance over the first 0.45s of Beat 3
        local b3 = e - ceremony.BEAT2_END
        if petTex then
            if b3 < 0.18 then
                local k = b3 / 0.18
                local w = math.floor(76 - 18 * k + 0.5)
                local h = math.floor(52 + 20 * k + 0.5)
                petTex:SetSize(w, h)
            elseif b3 < 0.45 then
                local k = (b3 - 0.18) / 0.27
                local w = math.floor(58 + 6 * k + 0.5)
                local h = math.floor(72 - 8 * k + 0.5)
                petTex:SetSize(w, h)
            else
                petTex:SetSize(64, 64)
            end
        end
    else
        if flashTex then flashTex:Hide() end
        if burstTex then burstTex:Hide() end
        if petTex then petTex:SetSize(64, 64) end
        ceremony.state = nil
        snap = animator:ApplyToTextures(petTex, overlayTex, screen, 0, 4, 38, 26, 26, cosmeticTex)
    end
    return true, snap
end

---@param restorePersistent? boolean
local function cancelPowerOnSequence(restorePersistent)
    if powerOnState then
        local owned = powerOnState.ownedReaction
        powerOnState = nil
        if owned and animator and animator:GetCurrentReactionId() == owned then
            animator:ClearReaction()
            if restorePersistent and ns.Hooks and ns.Hooks.GetPersistentReaction then
                local persistent = ns.Hooks.GetPersistentReaction()
                if persistent then
                    animator:TriggerReaction(persistent, 0)
                end
            end
        end
    end
    if powerOffCurtainTex then powerOffCurtainTex:Hide() end
    if powerLogoTex then powerLogoTex:Hide() end
end
local emptyAdoptBtn = nil
local nameText = nil
local growthBarFill = nil
local statusJewel = nil
local badgeIconTex = nil
local badgeLabel = nil

local function applyDayNightLighting(backdropId)
    if skyRenderer then
        skyRenderer:Apply(backdropId)
    end
end

local function resolveDisplayedBackdrop(snap)
    if (not roamHidden) and snap and snap.backdrop then
        return snap.backdrop
    end
    -- Keep the Spirit World Graveyard visible in the shell while dead/ghost even if the companion
    -- was already roaming on a perch, without affecting other temporary activity backdrops (#394).
    if ns.Hooks and ns.Hooks.GetPersistentReaction and ns.Hooks.GetPersistentReaction() == "death" then
        local inFaint = animator ~= nil
            and animator:GetCurrentReactionId() == "death_faint"
            and not (ns.Hooks.IsDeathFaintExpired and ns.Hooks.IsDeathFaintExpired())
        if not inFaint then
            return "graveyard"
        end
    end
    return currentBackdrop
end

local function clearBackdropFade()
    backdropFade = nil
    if screenBgFadeTex then
        screenBgFadeTex:Hide()
    end
    if skyRenderer and skyRenderer.SetTransitionAlpha then
        skyRenderer:SetTransitionAlpha(1)
    end
end

---@param wantBg AzerotchiBackdropId
---@param animate? boolean
local function applyDisplayedBackdrop(wantBg, animate)
    if not screenBgTex then
        return
    end
    -- Queue mid-fade target changes instead of discarding the active blend with a visual jump.
    if animate == true and backdropFade and shellFrame and shellFrame:IsShown() then
        if wantBg == displayedBackdrop then
            backdropFade.pendingBg = nil
        else
            backdropFade.pendingBg = wantBg
        end
        return
    end

    local prevBg = displayedBackdrop
    local fadeTex = screenBgFadeTex
    local shouldFade = animate == true
        and fadeTex ~= nil
        and prevBg ~= nil
        and prevBg ~= wantBg
        and shellFrame ~= nil
        and shellFrame:IsShown()

    if shouldFade and fadeTex and prevBg then
        local pTex, pu1, pu2, pv1, pv2, pFilter = ns.Assets.GetBackdropTexCoords(prevBg)
        fadeTex:SetTexture(pTex, "CLAMP", "CLAMP", pFilter or "NEAREST")
        fadeTex:SetTexCoord(pu1, pu2, pv1, pv2)
        if fadeTex.SetVertexColor then
            if ns.Environment and ns.Environment.GetBackdropAtmosphere then
                local pr, pg, pb = ns.Environment.GetBackdropAtmosphere(prevBg)
                fadeTex:SetVertexColor(pr, pg, pb, 1)
            else
                fadeTex:SetVertexColor(1, 1, 1, 1)
            end
        end
        if fadeTex.SetAlpha then
            fadeTex:SetAlpha(1)
        end
        fadeTex:Show()
        backdropFade = { elapsed = 0, duration = BACKDROP_FADE_DURATION, pendingBg = nil }
        if skyRenderer and skyRenderer.SetTransitionAlpha then
            skyRenderer:SetTransitionAlpha(0)
        end
    else
        clearBackdropFade()
    end

    displayedBackdrop = wantBg
    local tex, u1, u2, v1, v2, bFilter = ns.Assets.GetBackdropTexCoords(wantBg)
    screenBgTex:SetTexture(tex, "CLAMP", "CLAMP", bFilter or "NEAREST")
    screenBgTex:SetTexCoord(u1, u2, v1, v2)
    applyDayNightLighting(wantBg)
end

local function syncDisplayedBackdrop(snap)
    local wantBg = resolveDisplayedBackdrop(snap)
    if screenBgTex and (wantBg ~= displayedBackdrop or (backdropFade and backdropFade.pendingBg ~= nil)) then
        applyDisplayedBackdrop(wantBg, true)
    end
end

local function clearShellPortal()
    shellPortal = nil
    if portalTex then
        portalTex:Hide()
    end
    if petTex and petTex.SetAlpha then
        petTex:SetAlpha(1)
    end
    if cosmeticTex and cosmeticTex.SetAlpha then
        cosmeticTex:SetAlpha(1)
    end
    if overlayTex and overlayTex.SetAlpha then
        overlayTex:SetAlpha(1)
    end
end

---@param pet? AzerotchiPet
---@param now? number
---@return "empty"|"egg"|"incubating"|"critical"|"caution"|"thriving" state
---@return number r
---@return number g
---@return number b
local function resolveJewelState(pet, now)
    if not pet then
        return "empty", 0.25, 0.28, 0.36
    end
    if pet.stage == STAGE.EGG then
        if ns.Sim and ns.Sim.IsIncubating and ns.Sim.IsIncubating(pet, now) then
            return "incubating", 1.00, 0.74, 0.28
        end
        return "egg", 0.52, 0.84, 0.98
    end
    local minNeed = math.min(pet.fullness or 100, pet.mood or 100, pet.energy or 100)
    if pet.isGrumpy or minNeed <= 25 then
        return "critical", 0.95, 0.32, 0.34
    elseif minNeed <= 55 then
        return "caution", 0.96, 0.76, 0.26
    end
    return "thriving", 0.32, 0.88, 0.52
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

---@param owner any
local function showJewelTooltip(owner)
    if not GameTooltip or not owner then
        return
    end
    local pet = ns.Store.GetActivePet()
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    if not pet then
        GameTooltip:SetText("Azerotchi", 1, 0.88, 0.45)
        GameTooltip:AddLine("No active companion.", 0.9, 0.93, 0.98, true)
        GameTooltip:Show()
        return
    end
    local now = ns.Store.Now()
    local mood = ns.Sim.GetMoodState(pet)
    local moodCap = string.upper(string.sub(mood, 1, 1)) .. string.sub(mood, 2)
    GameTooltip:SetText(pet.name .. " — " .. (pet.stage == STAGE.EGG and "Egg" or moodCap), 1, 0.88, 0.45)
    if pet.stage == STAGE.EGG then
        local prog, target = ns.Sim.GetStageProgress(pet)
        local pct = (target > 0) and math.floor(ns.Sim.Clamp(prog / target, 0, 1) * 100 + 0.5) or 100
        GameTooltip:AddLine(string.format("Incubating: %d%% (%d / %d XP)", pct, math.floor(prog), target), 0.72, 0.90, 1.0, true)
        if ns.Sim.IsIncubating(pet, now) then
            local remMin = math.max(1, math.ceil(ns.Sim.GetIncubationRemaining(pet, now) / 60))
            GameTooltip:AddLine(string.format("Toasty Egg: 2x hatch speed (%dm)", remMin), 1.0, 0.72, 0.30, true)
        end
    else
        GameTooltip:AddLine(string.format(
            "Fullness: %d%%   Mood: %d%%   Energy: %d%%",
            math.floor((pet.fullness or 0) + 0.5),
            math.floor((pet.mood or 0) + 0.5),
            math.floor((pet.energy or 0) + 0.5)
        ), 0.92, 0.94, 0.98, true)
        if ns.Sim.IsCampfireRested(pet, now) then
            local remMin = math.max(1, math.ceil(ns.Sim.GetCampfireRestedRemaining(pet, now) / 60))
            GameTooltip:AddLine(string.format("Campfire Rested: 2x XP & slower decay (%dm)", remMin), 1.0, 0.72, 0.30, true)
        end
        if ns.Sim.IsStuffed(pet) then
            GameTooltip:AddLine("Stuffed", 0.95, 0.78, 0.40, true)
        end
        if ns.Sim.IsAnnoyed(pet, now) then
            local rem = math.max(1, math.ceil(ns.Sim.GetAnnoyedRemaining(pet, now)))
            GameTooltip:AddLine(string.format("Annoyed (%ds)", rem), 1.0, 0.55, 0.52, true)
        end
    end
    GameTooltip:Show()
end

---@param parent any
---@param x number
---@param y number
---@return any jewelBtn
local function createStatusJewel(parent, x, y)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(22, 11)
    btn:SetPoint("CENTER", parent, "CENTER", x, y)
    if btn.RegisterForClicks then
        btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end

    local border = btn:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints(btn)
    border:SetColorTexture(0.72, 0.54, 0.22, 0.98)

    local bg = btn:CreateTexture(nil, "BORDER")
    bg:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    bg:SetColorTexture(0.09, 0.07, 0.055, 0.96)

    local fill = btn:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
    fill:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
    fill:SetColorTexture(0.32, 0.88, 0.52, 0.98)

    local glint = btn:CreateTexture(nil, "OVERLAY")
    glint:SetSize(12, 2)
    glint:SetPoint("TOPLEFT", fill, "TOPLEFT", 2, -1)
    glint:SetColorTexture(0.92, 1.0, 0.95, 0.78)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(fill)
    hl:SetColorTexture(1, 0.96, 0.72, 0.28)

    btn._border = border
    btn._bg = bg
    btn._fill = fill
    btn._glint = glint
    btn._state = "empty"

    btn:SetScript("OnClick", function(self, button)
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        if button == "RightButton" then
            ShellUI.ToggleContextMenu(shellFrame or self)
            return
        end
        if ns.WardrobeUI and ns.WardrobeUI.SetRightTab then
            ns.WardrobeUI.SetRightTab("wellness")
        end
        if ns.HubUI then
            ns.HubUI.Show("wardrobe")
        end
    end)
    btn:SetScript("OnEnter", function(self)
        showJewelTooltip(self)
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    shellInteractives[#shellInteractives + 1] = btn
    return btn
end

---@param btn any
local function showCareButtonTooltip(btn)
    if not GameTooltip or not btn then
        return
    end
    GameTooltip:SetOwner(btn, "ANCHOR_TOP")
    if btn._disabled then
        if btn._disabledReason == DISABLED_REASON.ROAMING then
            GameTooltip:SetText("Out Roaming", 1, 0.88, 0.45)
            GameTooltip:AddLine("Call your companion home to use shell actions.", 0.9, 0.93, 0.98, true)
        else
            GameTooltip:SetText("Egg Stage", 1, 0.88, 0.45)
            GameTooltip:AddLine("Hatch by questing or adventuring.", 0.9, 0.93, 0.98, true)
        end
    else
        GameTooltip:SetText(btn._tooltipTitle or "", 1, 0.88, 0.45)
        GameTooltip:AddLine(btn._tooltipBody or "", 0.9, 0.93, 0.98, true)
        local pet = ns.Store.GetActivePet()
        if pet then
            local now = ns.Store.Now()
            if ns.Sim.IsAnnoyed(pet, now) then
                local rem = math.max(1, math.ceil(ns.Sim.GetAnnoyedRemaining(pet, now)))
                GameTooltip:AddLine(string.format("Annoyed (%ds)", rem), 1.0, 0.55, 0.52, true)
            elseif btn._action == CARE.FEED then
                local cd = ns.Sim.GetFeedActionCooldown(pet, now)
                if cd > 0 then
                    GameTooltip:AddLine(string.format("Cooldown: %ds", math.max(1, math.ceil(cd))), 0.95, 0.78, 0.40, true)
                elseif ns.Sim.IsStuffed(pet) then
                    GameTooltip:AddLine("Already stuffed.", 0.95, 0.78, 0.40, true)
                end
            end
        end
    end
    GameTooltip:Show()
end

---@param parent any
---@param x number
---@param y number
---@param size number
---@param tooltipTitle string
---@param tooltipBody string
---@param onClick fun(self: any, button?: string)
---@param glyphId? AzerotchiShellButtonGlyph
---@param actionKey? "feed"|"pet"|"nap"
---@return any
local function createShellButton(parent, x, y, size, tooltipTitle, tooltipBody, onClick, glyphId, actionKey)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(size, size)
    btn:SetPoint("CENTER", parent, "CENTER", x, y)
    if btn.RegisterForClicks then
        btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end

    local icon = nil
    if glyphId then
        local gTex, gu1, gu2, gv1, gv2 = ns.Assets.GetShellButtonTexCoords(glyphId)
        if gTex then
            icon = btn:CreateTexture(nil, "ARTWORK")
            icon:SetSize(19, 19)
            icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
            icon:SetTexture(gTex, "CLAMP", "CLAMP", "LINEAR")
            icon:SetTexCoord(gu1, gu2, gv1, gv2)
            if icon.SetVertexColor then
                icon:SetVertexColor(1.00, 0.85, 0.42, 1)
            end
        end
    end

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetSize(size - 2, size - 2)
    hl:SetPoint("CENTER", btn, "CENTER", 0, 0)
    local hTex, hu1, hu2, hv1, hv2 = ns.Assets.GetShellButtonTexCoords("highlight")
    if hTex then
        hl:SetTexture(hTex, "CLAMP", "CLAMP", "LINEAR")
        hl:SetTexCoord(hu1, hu2, hv1, hv2)
        if hl.SetBlendMode then
            hl:SetBlendMode("ADD")
        end
        if hl.SetVertexColor then
            hl:SetVertexColor(1.0, 0.95, 0.65, 0.42)
        end
    else
        hl:SetColorTexture(1, 0.95, 0.65, 0.28)
    end

    btn._icon = icon
    btn._hl = hl
    btn._disabled = false
    btn._action = actionKey
    btn._tooltipTitle = tooltipTitle
    btn._tooltipBody = tooltipBody

    btn:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            ShellUI.ToggleContextMenu(shellFrame or self)
            return
        end
        if self._disabled then
            return
        end
        onClick(self, button)
    end)
    btn:SetScript("OnEnter", function(self)
        showCareButtonTooltip(self)
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    shellInteractives[#shellInteractives + 1] = btn
    careButtons[#careButtons + 1] = btn
    return btn
end

local function toggleRoamAction()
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
                ns.Print("Your companion stays inside its shell during dungeons.")
            elseif reason == "combat" then
                ns.Print("Your companion stays inside its shell during combat.")
            elseif reason == "dead" then
                ns.Print("Your companion stays inside its shell while you are a spirit.")
            elseif reason == "cinematic" then
                ns.Print("Your companion stays inside its shell during cinematics.")
            elseif reason == "egg" then
                ns.Print("Your egg needs to hatch before it can roam outside!")
            end
        end
    end
end

local function ensureContextMenu()
    if contextMenuFrame then
        return contextMenuFrame
    end

    local backdrop = CreateFrame("Button", "AzerotchiContextMenuBackdrop", UIParent)
    backdrop:SetAllPoints(UIParent)
    backdrop:SetFrameStrata("DIALOG")
    backdrop:SetFrameLevel(90)
    if backdrop.RegisterForClicks then
        backdrop:RegisterForClicks("AnyUp")
    end
    backdrop:SetScript("OnClick", function()
        ShellUI.HideContextMenu()
    end)
    backdrop:Hide()
    contextMenuBackdrop = backdrop

    local menu = CreateFrame("Frame", "AzerotchiContextMenu", UIParent)
    menu:SetFrameStrata("DIALOG")
    menu:SetFrameLevel(100)
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)

    local headerBg = ns.ThemeUI.ApplyPanelChrome(menu, { headerHeight = 22, rivets = false })

    local header = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    header:SetPoint("LEFT", headerBg, "LEFT", 8, 0)
    header:SetText("Azerotchi")

    menu:SetScript("OnHide", function()
        if contextMenuBackdrop then
            contextMenuBackdrop:Hide()
        end
    end)

    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "AzerotchiContextMenu")
    end

    menu:Hide()
    contextMenuFrame = menu
    return menu
end

function ShellUI.HideContextMenu()
    if contextMenuFrame then
        contextMenuFrame:Hide()
    end
    if contextMenuBackdrop then
        contextMenuBackdrop:Hide()
    end
end

---@param anchorFrame? any
function ShellUI.ToggleContextMenu(anchorFrame)
    local menu = ensureContextMenu()
    if menu:IsShown() then
        ShellUI.HideContextMenu()
        return
    end

    local settings = ns.Store.GetSettings()
    local isRoaming = ns.RoamUI and ns.RoamUI.IsUncontained()
    local isRequestedShown = not userHidden

    local items = {
        {
            label = "Pet Info",
            action = function()
                if ns.HubUI then ns.HubUI.Show() end
            end,
        },
        {
            label = "Companion Daycare",
            action = function()
                if ns.MenagerieUI then ns.MenagerieUI.Show() end
            end,
        },
        {
            label = isRoaming and "Call Companion Home" or "Let Out to Roam",
            action = function()
                toggleRoamAction()
            end,
        },
        {
            label = settings.minimized and "Expand Shell" or "Minimize to Badge",
            action = function()
                ShellUI.SetMinimized(not settings.minimized)
            end,
        },
        {
            label = "Adopt New Egg",
            action = function()
                if ns.AdoptionUI then
                    ns.AdoptionUI.Show()
                end
            end,
        },
        {
            label = settings.lockPosition and "Unlock Shell Position" or "Lock Shell Position",
            action = function()
                ShellUI.SetLocked(not settings.lockPosition)
            end,
        },
        {
            label = "AddOn Settings",
            action = function()
                if ns.SettingsUI then ns.SettingsUI.Open() end
            end,
        },
        {
            label = isRequestedShown and "Hide Shell" or "Show Shell",
            action = function()
                ShellUI.Toggle()
            end,
        },
    }

    local targetPeer = ns.Playdate and ns.Playdate.GetTargetPeer and ns.Playdate.GetTargetPeer() or nil
    if targetPeer then
        table.insert(items, 3, {
            label = "Playdate with " .. targetPeer.petName,
            action = function()
                if ns.Playdate then
                    ns.Playdate.InvitePeer(targetPeer.ownerKey)
                end
            end,
        })
    end

    local rowH = 22
    local rowGap = 2
    local menuW = 176
    local topOffset = 31
    for i = 1, #items do
        local row = contextMenuRows[i]
        if not row then
            row = ns.ThemeUI.CreateButton(menu, menuW - 14, rowH, "", "default")
            row:SetPoint("TOPLEFT", menu, "TOPLEFT", 7, -(topOffset + (i - 1) * (rowH + rowGap)))
            row._txt:ClearAllPoints()
            row._txt:SetPoint("LEFT", row, "LEFT", 8, 0)
            row._txt:SetJustifyH("LEFT")
            row._label = row._txt
            contextMenuRows[i] = row
        end
        local item = items[i]
        row._label:SetText(item.label)
        row:SetScript("OnClick", function()
            ShellUI.HideContextMenu()
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            item.action()
        end)
        row:Show()
    end
    for i = #items + 1, #contextMenuRows do
        contextMenuRows[i]:Hide()
    end

    menu:SetSize(menuW, topOffset + (#items * (rowH + rowGap)) + 6)
    menu:ClearAllPoints()
    if anchorFrame and anchorFrame.GetPoint then
        local aw = (anchorFrame.GetWidth and anchorFrame:GetWidth()) or 0
        if aw > 100 then
            menu:SetPoint("TOPRIGHT", anchorFrame, "TOPLEFT", 8, -24)
        else
            menu:SetPoint("TOPRIGHT", anchorFrame, "BOTTOMLEFT", -2, 0)
        end
    else
        menu:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end

    if contextMenuBackdrop then
        contextMenuBackdrop:Show()
    end
    menu:Show()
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
        if ShellUI.IsLocked() then
            return
        end
        if self.StartMoving then
            self:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function(self)
        if ShellUI.IsLocked() then
            return
        end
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

    ns.ThemeUI.ApplyPanelChrome(f, { rivets = false })

    badgeAccentTex = f:CreateTexture(nil, "OVERLAY")
    badgeAccentTex:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2)
    badgeAccentTex:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
    badgeAccentTex:SetHeight(2)
    badgeAccentTex:SetColorTexture(0.78, 0.59, 0.23, 0.95)

    badgeIconTex = f:CreateTexture(nil, "ARTWORK")
    badgeIconTex:SetSize(24, 24)
    badgeIconTex:SetPoint("LEFT", f, "LEFT", 7, 0)
    local oTex, ou1, ou2, ov1, ov2, oFilter = ns.Assets.GetOverlayTexCoords("badge_egg")
    if oTex then
        badgeIconTex:SetTexture(oTex, "CLAMP", "CLAMP", oFilter or "NEAREST")
        badgeIconTex:SetTexCoord(ou1, ou2, ov1, ov2)
    end

    badgeLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    badgeLabel:SetPoint("LEFT", badgeIconTex, "RIGHT", 6, 0)
    badgeLabel:SetPoint("RIGHT", f, "RIGHT", -8, 0)
    badgeLabel:SetJustifyH("LEFT")
    badgeLabel:SetText("Azerotchi")

    if f.RegisterForClicks then
        f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    f:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            ShellUI.ToggleContextMenu(self)
            return
        end
        ShellUI.SetMinimized(false)
    end)
    bindTooltip(f, "Azerotchi (Minimized)", {
        "Left-click: Expand • Right-click: Menu",
        "Drag to reposition.",
    })

    f:Hide()
    return f
end

---@param owner any
local function showShellTooltip(owner)
    if not GameTooltip or not owner then
        return
    end
    local pet = ns.Store.GetActivePet()
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    if not pet then
        GameTooltip:SetText("Azerotchi", 1, 0.88, 0.45)
        GameTooltip:AddLine("No active companion. Left-click to adopt an egg.", 0.9, 0.93, 0.98, true)
        GameTooltip:Show()
        return
    end
    local now = ns.Store.Now()
    local spInfo = ns.Species.Get(pet.species)
    local spName = (spInfo and spInfo.name) or (pet.species == "mystery" and "Mystery" or tostring(pet.species))
    GameTooltip:SetText(pet.name .. " (" .. stageLabel(pet) .. " " .. spName .. ")", 1, 0.88, 0.45)
    local prog, target = ns.Sim.GetStageProgress(pet)
    local pct = (target > 0) and math.floor(ns.Sim.Clamp(prog / target, 0, 1) * 100 + 0.5) or 100
    if pet.stage == "egg" then
        local moodFlavor = pct >= 75 and "Wiggling!" or (pct >= 40 and "Warming up." or "Resting.")
        GameTooltip:AddLine(string.format("Incubating: %d%% (%d / %d XP) — %s", pct, math.floor(prog), target, moodFlavor), 0.72, 0.90, 1.0, true)
        if ns.Sim.IsIncubating(pet, now) then
            local remMin = math.max(1, math.ceil(ns.Sim.GetIncubationRemaining(pet, now) / 60))
            GameTooltip:AddLine(string.format("Toasty Egg: 2x hatch speed (%dm remaining)", remMin), 1.0, 0.72, 0.30, true)
        end
    elseif pet.stage == "baby" then
        local totalXP = math.floor(pet.growthXP or 0)
        local xpText = (ns.Milestones and ns.Milestones.FormatNumber)
            and ns.Milestones.FormatNumber(totalXP)
            or tostring(totalXP)
        GameTooltip:AddLine(string.format("Growth to Adult: %d%% (%d / %d XP • %s total)", pct, math.floor(prog), target, xpText), 0.72, 0.90, 1.0, true)
    else
        local xpText = (ns.Milestones and ns.Milestones.FormatNumber)
            and ns.Milestones.FormatNumber(pet.growthXP or 0)
            or tostring(math.floor(pet.growthXP or 0))
        GameTooltip:AddLine("Adult • " .. xpText .. " Lifetime XP", 0.55, 0.92, 0.65, true)
    end
    if pet.stage ~= "egg" then
        GameTooltip:AddLine(string.format(
            "Fullness: %d%%   Mood: %d%%   Energy: %d%%",
            math.floor((pet.fullness or 0) + 0.5),
            math.floor((pet.mood or 0) + 0.5),
            math.floor((pet.energy or 0) + 0.5)
        ), 0.90, 0.93, 0.98, true)
    end
    if pet.stage ~= "egg" and ns.Sim.IsCampfireRested(pet, now) then
        local remMin = math.max(1, math.ceil(ns.Sim.GetCampfireRestedRemaining(pet, now) / 60))
        GameTooltip:AddLine(string.format("Campfire Rested: 2x XP & slower decay (%dm remaining)", remMin), 1.0, 0.72, 0.30, true)
    end
    if ns.Sim.IsAnnoyed(pet, now) then
        local rem = math.max(1, math.ceil(ns.Sim.GetAnnoyedRemaining(pet, now)))
        GameTooltip:AddLine(string.format("Annoyed (%ds)", rem), 1.0, 0.55, 0.52, true)
    end
    GameTooltip:AddLine(ShellUI.IsLocked() and "Right-click: Menu (Locked)" or "Right-click: Menu", 0.62, 0.68, 0.76, true)
    GameTooltip:Show()
end

local function buildShellFrame()
    local f = CreateFrame("Frame", "AzerotchiShellFrame", UIParent)
    f:SetSize(SHELL_SIZE, SHELL_SIZE)
    if f.SetHitRectInsets then
        -- Keep the rectangular drag/tooltip hitbox snugly inside the tapered egg silhouette
        -- so the empty upper corners never block nearby minimap buttons or buffs (child buttons
        -- for the Status Jewel and 3 care actions retain their own independent hitboxes) (#425).
        f:SetHitRectInsets(54, 54, 54, 34)
    end
    applySavedPosition(f)
    makeDraggable(f)
    f:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            ShellUI.ToggleContextMenu(self)
        elseif button == "LeftButton" and not ns.Store.GetActivePet() then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            if ns.AdoptionUI then ns.AdoptionUI.Show() end
        end
    end)
    f:SetScript("OnEnter", function(self)
        showShellTooltip(self)
    end)
    f:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    shellTex = f:CreateTexture(nil, "BACKGROUND")
    shellTex:SetAllPoints(f)
    shellTex:SetTexture(ns.Assets.TEXTURES.shell, "CLAMP", "CLAMP", "LINEAR")
    f._shellTex = shellTex

    runeGlowTex = f:CreateTexture(nil, "BORDER")
    runeGlowTex:SetAllPoints(f)
    runeGlowTex:SetTexture(ns.Assets.TEXTURES.shellRunes, "CLAMP", "CLAMP", "LINEAR")
    if runeGlowTex.SetBlendMode then
        runeGlowTex:SetBlendMode("ADD")
    end
    runeGlowTex:Hide()
    f._runeGlowTex = runeGlowTex

    -- Recessed pixel screen container
    local screen = CreateFrame("Frame", nil, f)
    screen:SetSize(SCREEN_W, SCREEN_H)
    screen:SetPoint("CENTER", f, "CENTER", 0, SCREEN_OFFSET_Y)

    screenBgTex = screen:CreateTexture(nil, "BACKGROUND", nil, 0)
    screenBgTex:SetAllPoints(screen)

    screenBgFadeTex = screen:CreateTexture(nil, "BACKGROUND", nil, 1)
    screenBgFadeTex:SetAllPoints(screen)
    screenBgFadeTex:Hide()

    skyRenderer = ns.SkyRenderer.Create(screen, screenBgTex, SCREEN_W, SCREEN_H)

    petTex = screen:CreateTexture(nil, "ARTWORK")
    petTex:SetSize(64, 64)
    petTex:SetPoint("CENTER", screen, "CENTER", 0, 2)

    portalTex = screen:CreateTexture(nil, "BORDER")
    portalTex:SetSize(52, 52)
    portalTex:SetPoint("CENTER", screen, "CENTER", 0, 4)
    portalTex:Hide()

    cosmeticTex = screen:CreateTexture(nil, "OVERLAY", nil, 0)
    cosmeticTex:SetSize(28, 28)
    cosmeticTex:SetPoint("CENTER", screen, "CENTER", 0, 2)
    cosmeticTex:Hide()

    overlayTex = screen:CreateTexture(nil, "OVERLAY", nil, 1)
    overlayTex:SetSize(26, 26)
    overlayTex:SetPoint("TOPRIGHT", screen, "TOPRIGHT", -4, -4)
    overlayTex:Hide()

    -- Secondary visiting companion slot for two-pet playdate cameos (#433)
    visitorPetTex = screen:CreateTexture(nil, "ARTWORK")
    visitorPetTex:SetSize(56, 56)
    visitorPetTex:SetPoint("CENTER", screen, "CENTER", 58, 4)
    visitorPetTex:Hide()

    visitorCosmeticTex = screen:CreateTexture(nil, "OVERLAY", nil, 0)
    visitorCosmeticTex:SetSize(24, 24)
    visitorCosmeticTex:SetPoint("CENTER", screen, "CENTER", 58, 4)
    visitorCosmeticTex:Hide()

    visitorOverlayTex = screen:CreateTexture(nil, "OVERLAY", nil, 1)
    visitorOverlayTex:SetSize(22, 22)
    visitorOverlayTex:SetPoint("CENTER", screen, "CENTER", 58, 22)
    visitorOverlayTex:Hide()

    -- Subtle recessed LCD inner drop shadow along top and left edges of the 3D bezel (#423)
    local topShadowAlphas = { 0.42, 0.28, 0.16, 0.08 }
    for i = 1, #topShadowAlphas do
        local topSh = screen:CreateTexture(nil, "OVERLAY", nil, 2)
        topSh:SetPoint("TOPLEFT", screen, "TOPLEFT", 0, -(i - 1))
        topSh:SetPoint("TOPRIGHT", screen, "TOPRIGHT", 0, -(i - 1))
        topSh:SetHeight(1)
        topSh:SetColorTexture(0.02, 0.015, 0.03, topShadowAlphas[i])

        local leftSh = screen:CreateTexture(nil, "OVERLAY", nil, 2)
        leftSh:SetPoint("TOPLEFT", screen, "TOPLEFT", i - 1, 0)
        leftSh:SetPoint("BOTTOMLEFT", screen, "BOTTOMLEFT", i - 1, 0)
        leftSh:SetWidth(1)
        leftSh:SetColorTexture(0.02, 0.015, 0.03, topShadowAlphas[i] * 0.85)
    end

    -- Game Boy-inspired retro LCD boot screen & scrolling egg emblem for 4h+ absence login (#396)
    powerOffCurtainTex = screen:CreateTexture(nil, "OVERLAY", nil, 6)
    powerOffCurtainTex:SetAllPoints(screen)
    powerOffCurtainTex:SetColorTexture(0.05, 0.07, 0.06, 0.98)
    powerOffCurtainTex:Hide()

    -- Multi-beat hatch & evolution ceremony flash & starburst overlays (#463)
    ceremony.screen = screen
    ceremony.flashTex = screen:CreateTexture(nil, "OVERLAY", nil, 5)
    ceremony.flashTex:SetAllPoints(screen)
    ceremony.flashTex:SetColorTexture(1.0, 0.96, 0.80, 0.0)
    ceremony.flashTex:Hide()

    ceremony.burstTex = screen:CreateTexture(nil, "OVERLAY", nil, 6)
    ceremony.burstTex:SetSize(32, 32)
    ceremony.burstTex:SetPoint("CENTER", screen, "CENTER", 0, 4)
    ceremony.burstTex:Hide()

    powerLogoTex = screen:CreateTexture(nil, "OVERLAY", nil, 7)
    powerLogoTex:SetSize(34, 34)
    local logoTex, lu1, lu2, lv1, lv2, lFilter = ns.Assets.GetOverlayTexCoords("badge_egg")
    if logoTex then
        powerLogoTex:SetTexture(logoTex, "CLAMP", "CLAMP", lFilter or "NEAREST")
        powerLogoTex:SetTexCoord(lu1, lu2, lv1, lv2)
    end
    powerLogoTex:SetPoint("CENTER", screen, "CENTER", 0, 32)
    powerLogoTex:Hide()

    emptyAdoptBtn = ns.ThemeUI.CreateButton(screen, 102, 22, "Adopt an Egg", "primary", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        if ns.AdoptionUI then ns.AdoptionUI.Show() end
    end)
    emptyAdoptBtn:SetPoint("CENTER", screen, "CENTER", 0, 14)
    emptyAdoptBtn:Hide()
    shellInteractives[#shellInteractives + 1] = emptyAdoptBtn

    tumbleweedTex = screen:CreateTexture(nil, "ARTWORK")
    tumbleweedTex:SetSize(22, 22)
    local twTex, twu1, twu2, twv1, twv2, twFilter = ns.Assets.GetOverlayTexCoords("tumbleweed")
    if twTex then
        tumbleweedTex:SetTexture(twTex, "CLAMP", "CLAMP", twFilter or "NEAREST")
        tumbleweedTex:SetTexCoord(twu1, twu2, twv1, twv2)
    end
    tumbleweedTex:SetPoint("CENTER", screen, "CENTER", -46, -16)
    tumbleweedTex:Hide()

    f._emptyAdoptBtn = emptyAdoptBtn
    f._tumbleweedTex = tumbleweedTex
    f._petTex = petTex
    f._cosmeticTex = cosmeticTex
    f._overlayTex = overlayTex
    f._visitorPetTex = visitorPetTex
    f._visitorCosmeticTex = visitorCosmeticTex
    f._visitorOverlayTex = visitorOverlayTex
    f._powerOffCurtainTex = powerOffCurtainTex
    f._powerLogoTex = powerLogoTex
    f._ceremonyFlashTex = ceremony.flashTex
    f._ceremonyBurstTex = ceremony.burstTex
    f._screenBgTex = screenBgTex
    f._screenBgFadeTex = screenBgFadeTex
    f._skyStars = skyRenderer.stars
    f._skyFireflies = skyRenderer.fireflies
    f._weatherParticles = skyRenderer.weatherParticles

    -- Bottom screen nameplate & growth bar
    local plateBg = screen:CreateTexture(nil, "ARTWORK")
    plateBg:SetPoint("BOTTOMLEFT", screen, "BOTTOMLEFT", 0, 0)
    plateBg:SetPoint("BOTTOMRIGHT", screen, "BOTTOMRIGHT", 0, 0)
    plateBg:SetHeight(18)
    plateBg:SetColorTexture(0.06, 0.08, 0.13, 0.78)

    nameText = screen:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("BOTTOMLEFT", screen, "BOTTOMLEFT", 4, 4)
    nameText:SetPoint("BOTTOMRIGHT", screen, "BOTTOMRIGHT", -4, 4)
    nameText:SetJustifyH("CENTER")
    nameText:SetText("No Pet")
    f._nameText = nameText

    growthBarFill = screen:CreateTexture(nil, "OVERLAY")
    growthBarFill:SetPoint("BOTTOMLEFT", screen, "BOTTOMLEFT", 0, 0)
    growthBarFill:SetHeight(2)
    growthBarFill:SetWidth(1)
    growthBarFill:SetColorTexture(0.45, 0.85, 0.98, 0.95)

    -- Single inlaid Status Jewel at top-center of shell bezel (#421)
    statusJewel = createStatusJewel(f, 0, 65)
    f._statusJewel = statusJewel
    f._growthBarFill = growthBarFill
    f._careButtons = careButtons

    -- Non-intrusive Playdate / Wave Back prompt anchored above the shell (#433)
    playdatePrompt = CreateFrame("Frame", nil, f)
    playdatePrompt:SetSize(224, 48)
    playdatePrompt:SetPoint("BOTTOM", f, "TOP", 0, 4)
    ns.ThemeUI.ApplyCardChrome(playdatePrompt, true)
    playdatePromptTitle = playdatePrompt:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    playdatePromptTitle:SetPoint("TOPLEFT", playdatePrompt, "TOPLEFT", 8, -6)
    playdatePromptTitle:SetPoint("TOPRIGHT", playdatePrompt, "TOPRIGHT", -24, -6)
    playdatePromptTitle:SetJustifyH("LEFT")

    local dismissBtn = ns.ThemeUI.CreateButton(playdatePrompt, 18, 18, "x", "default", function()
        if ns.Playdate then ns.Playdate.DismissPendingInvite() end
    end)
    dismissBtn:SetPoint("TOPRIGHT", playdatePrompt, "TOPRIGHT", -4, -4)

    playdateAcceptBtn = ns.ThemeUI.CreateButton(playdatePrompt, 86, 20, "Wave Back", "primary", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        if ns.Playdate then ns.Playdate.AcceptPendingInvite() end
    end)
    playdateAcceptBtn:SetPoint("BOTTOMRIGHT", playdatePrompt, "BOTTOMRIGHT", -6, 5)
    playdatePrompt:Hide()
    f._playdatePrompt = playdatePrompt
    f._playdatePromptTitle = playdatePromptTitle
    f._playdateAcceptBtn = playdateAcceptBtn

    -- 3 curved Tamagotchi buttons aligned over shell.tga crimson buttons (disabled while Egg)
    createShellButton(f, -40, -78, 28, "Snack", "+Fullness", function()
        local pet = ns.Store.GetActivePet()
        if not pet then
            if ns.AdoptionUI then ns.AdoptionUI.Show() end
            return
        end
        local now = ns.Store.Now()
        local tickRes = ns.Store.TickActivePet(now)
        if ns.OnPetUpdated then ns.OnPetUpdated(pet, tickRes) end
        local res = ns.PerformCareAction(pet, "feed", now)
        if res and res.ok and res.playVisual then
            ShellUI.TriggerReaction("eat")
            if ns.RoamUI then ns.RoamUI.TriggerReaction("eat") end
            if ns.Sound then ns.Sound.PlayReaction("eat", { manual = true }) end
        end
        if ns.OnPetUpdated then
            ns.OnPetUpdated(pet, nil)
        else
            ShellUI.Refresh()
        end
    end, "feed", "feed")

    createShellButton(f, 0, -86, 28, "Pet", "+Mood", function()
        local pet = ns.Store.GetActivePet()
        if not pet then
            if ns.AdoptionUI then ns.AdoptionUI.Show() end
            return
        end
        local now = ns.Store.Now()
        local tickRes = ns.Store.TickActivePet(now)
        if ns.OnPetUpdated then ns.OnPetUpdated(pet, tickRes) end
        local res = ns.PerformCareAction(pet, "pet", now)
        if res and res.ok and res.playVisual then
            ShellUI.TriggerReaction("pet_boop")
            if ns.RoamUI then ns.RoamUI.TriggerReaction("pet_boop") end
            if ns.Sound then ns.Sound.PlayReaction("pet_boop", { manual = true }) end
        end
        if ns.OnPetUpdated then
            ns.OnPetUpdated(pet, nil)
        else
            ShellUI.Refresh()
        end
    end, "pet", "pet")

    createShellButton(f, 40, -78, 28, "Nap", "+Energy", function()
        local pet = ns.Store.GetActivePet()
        if not pet then
            if ns.AdoptionUI then ns.AdoptionUI.Show() end
            return
        end
        local now = ns.Store.Now()
        local tickRes = ns.Store.TickActivePet(now)
        if ns.OnPetUpdated then ns.OnPetUpdated(pet, tickRes) end
        local res = ns.PerformCareAction(pet, "nap", now)
        if res and res.ok and res.playVisual then
            ShellUI.TriggerReaction("sleep", 3.5, 20)
            if ns.RoamUI then ns.RoamUI.TriggerReaction("sleep", 3.5, 20) end
            if ns.Sound then ns.Sound.PlayReaction("sleep", { manual = true }) end
        end
        if ns.OnPetUpdated then
            ns.OnPetUpdated(pet, nil)
        else
            ShellUI.Refresh()
        end
    end, "nap", "nap")

    local lastTumbleId = nil
    local lastTumbleTex = nil
    local lastTumbleRot = nil
    local tumbleShown = false

    local function stepTumbleweed(dtStep)
        if not tumbleweedTex then
            return
        end
        tumbleClock = (tumbleClock + (dtStep or 0)) % 6.0
        if tumbleClock <= 4.2 then
            local frac = tumbleClock / 4.2
            local tx = -54 + (frac * 108)
            local bounce = math.abs(math.sin(tumbleClock * 5.2)) * 6
            local tumbleId = (ns.Assets and ns.Assets.GetTumbleOverlayForBackdrop)
                and ns.Assets.GetTumbleOverlayForBackdrop(displayedBackdrop or currentBackdrop)
                or "tumbleweed"
            local rotStep = math.floor(tumbleClock * 6) % 4
            if tumbleId ~= lastTumbleId or rotStep ~= lastTumbleRot then
                local twTex, twu1, twu2, twv1, twv2, twFilter = ns.Assets.GetOverlayTexCoords(tumbleId)
                if twTex then
                    if twTex ~= lastTumbleTex then
                        lastTumbleTex = twTex
                        tumbleweedTex:SetTexture(twTex, "CLAMP", "CLAMP", twFilter or "NEAREST")
                    end
                    if rotStep == 0 then
                        tumbleweedTex:SetTexCoord(twu1, twu2, twv1, twv2)
                    elseif rotStep == 1 then
                        tumbleweedTex:SetTexCoord(twu2, twu1, twv1, twv2)
                    elseif rotStep == 2 then
                        tumbleweedTex:SetTexCoord(twu2, twu1, twv2, twv1)
                    else
                        tumbleweedTex:SetTexCoord(twu1, twu2, twv2, twv1)
                    end
                    lastTumbleId = tumbleId
                    lastTumbleRot = rotStep
                end
            end
            tumbleweedTex:ClearAllPoints()
            tumbleweedTex:SetPoint("CENTER", screen, "CENTER", tx, -16 + bounce)
            if not tumbleShown or (tumbleweedTex.IsShown and not tumbleweedTex:IsShown()) then
                tumbleShown = true
                tumbleweedTex:Show()
            end
        elseif tumbleShown or (tumbleweedTex.IsShown and tumbleweedTex:IsShown()) then
            tumbleShown = false
            tumbleweedTex:Hide()
        end
    end

    local runeGlowShown = false
    local runeGlowR, runeGlowG, runeGlowB = nil, nil, nil

    local function stepRuneGlow(dtStep, pet)
        if not runeGlowTex then
            return
        end
        if not pet or roamHidden then
            if runeGlowShown or (runeGlowTex.IsShown and runeGlowTex:IsShown()) then
                runeGlowShown = false
                runeGlowTex:Hide()
            end
            return
        end
        local reactionId = animator and animator:GetCurrentReactionId() or nil
        local cs = ceremony.state
        if cs then
            runePulseClock = runePulseClock + (dtStep or 0)
            local e = cs.elapsed
            local r, g, b, alpha
            if e < ceremony.BEAT1_END then
                local p = e / ceremony.BEAT1_END
                local freq = (cs.kind == "evolve") and (4.0 + p * 8.0) or (3.0 + p * 6.0)
                local wave = 0.5 + 0.5 * math.sin(runePulseClock * freq)
                if cs.kind == "evolve" then
                    r, g, b = 1.0, 0.88, 0.45
                    alpha = 0.30 + (0.35 * p) + (0.30 * wave)
                else
                    r, g, b = 1.0, 0.78, 0.30
                    alpha = 0.24 + (0.34 * p) + (0.32 * wave)
                end
            elseif e < ceremony.BEAT2_END then
                r, g, b = 1.0, 0.94, 0.65
                alpha = 0.95
            else
                local wave = 0.5 + 0.5 * math.sin(runePulseClock * 2.6)
                r, g, b = activeRuneColor[1], activeRuneColor[2], activeRuneColor[3]
                alpha = 0.32 + 0.58 * wave
            end
            alpha = math.max(0.15, math.min(0.98, alpha))
            if runeGlowTex.SetVertexColor and (runeGlowR ~= r or runeGlowG ~= g or runeGlowB ~= b) then
                runeGlowR, runeGlowG, runeGlowB = r, g, b
                runeGlowTex:SetVertexColor(r, g, b)
            end
            if runeGlowTex.SetAlpha then
                runeGlowTex:SetAlpha(alpha)
            end
            if not runeGlowShown or (runeGlowTex.IsShown and not runeGlowTex:IsShown()) then
                runeGlowShown = true
                runeGlowTex:Show()
            end
            return
        end
        local isTeleport = (reactionId == "teleport")
        local isFestive = (reactionId == "level_up" or reactionId == "dungeon_clear" or reactionId == "boss_kill" or reactionId == "quest_complete" or reactionId == "hatch" or reactionId == "evolve")
        local isCampfire = false
        if not isFestive and not isTeleport then
            if reactionId == "campfire" then
                isCampfire = true
            elseif ns.Hooks and ns.Hooks.IsAtCampfire and ns.Hooks.IsAtCampfire() then
                isCampfire = (not ns.Hooks.GetPersistentReaction) or (ns.Hooks.GetPersistentReaction() == "campfire")
            elseif pet.stage == STAGE.EGG and type(pet.warmedUntil) == "number" and ns.Sim and ns.Sim.IsIncubating then
                isCampfire = ns.Sim.IsIncubating(pet, ns.Store.Now())
            end
        end
        if isTeleport then
            runePulseClock = runePulseClock + (dtStep or 0)
            -- Brisk arcane violet shimmer while casting/channeling a teleport or portal (#455)
            local wave = 0.5 + 0.5 * math.sin(runePulseClock * 4.2)
            local alpha = 0.34 + 0.58 * wave
            if runeGlowTex.SetVertexColor and (runeGlowR ~= 0.68 or runeGlowG ~= 0.48 or runeGlowB ~= 1.0) then
                runeGlowR, runeGlowG, runeGlowB = 0.68, 0.48, 1.0
                runeGlowTex:SetVertexColor(0.68, 0.48, 1.0)
            end
            if runeGlowTex.SetAlpha then
                runeGlowTex:SetAlpha(alpha)
            end
            if not runeGlowShown or (runeGlowTex.IsShown and not runeGlowTex:IsShown()) then
                runeGlowShown = true
                runeGlowTex:Show()
            end
        elseif isFestive then
            runePulseClock = runePulseClock + (dtStep or 0)
            -- Prolonged arcane swell (~3.0s cycle)
            local wave = 0.5 + 0.5 * math.sin(runePulseClock * 2.1)
            local alpha = 0.28 + 0.60 * wave
            local r, g, b = activeRuneColor[1], activeRuneColor[2], activeRuneColor[3]
            if runeGlowTex.SetVertexColor and (runeGlowR ~= r or runeGlowG ~= g or runeGlowB ~= b) then
                runeGlowR, runeGlowG, runeGlowB = r, g, b
                runeGlowTex:SetVertexColor(r, g, b)
            end
            if runeGlowTex.SetAlpha then
                runeGlowTex:SetAlpha(alpha)
            end
            if not runeGlowShown or (runeGlowTex.IsShown and not runeGlowTex:IsShown()) then
                runeGlowShown = true
                runeGlowTex:Show()
            end
        elseif isCampfire then
            runePulseClock = runePulseClock + (dtStep or 0)
            -- Slow, prolonged hearth-ember breathe (~5.5s cycle) with gentle warmth drift
            local wave = 0.5 + 0.5 * math.sin(runePulseClock * 1.15)
            local drift = 0.05 * math.sin(runePulseClock * 2.7)
            local alpha = math.max(0.16, math.min(0.88, 0.20 + 0.62 * wave + drift))
            if runeGlowTex.SetVertexColor and (runeGlowR ~= 1.0 or runeGlowG ~= 0.62 or runeGlowB ~= 0.20) then
                runeGlowR, runeGlowG, runeGlowB = 1.0, 0.62, 0.20
                runeGlowTex:SetVertexColor(1.0, 0.62, 0.20)
            end
            if runeGlowTex.SetAlpha then
                runeGlowTex:SetAlpha(alpha)
            end
            if not runeGlowShown or (runeGlowTex.IsShown and not runeGlowTex:IsShown()) then
                runeGlowShown = true
                runeGlowTex:Show()
            end
        elseif runeGlowShown or (runeGlowTex.IsShown and runeGlowTex:IsShown()) then
            runeGlowShown = false
            runeGlowTex:Hide()
        end
    end

    local statusRefreshAccum = 0
    local hadCareThrottle = false
    -- Live animation stepper (advances animator even while roaming so timed reactions expire instead of freezing)
    f:SetScript("OnUpdate", function(_, dt)
        if not animator then
            return
        end
        animator:Advance(dt)
        statusRefreshAccum = statusRefreshAccum + (dt or 0)
        if statusRefreshAccum >= 1.0 then
            statusRefreshAccum = 0
            local active = ns.Store.GetActivePet()
            local now = ns.Store.Now()
            local hasThrottle = active ~= nil
                and (ns.Sim.IsAnnoyed(active, now) or ns.Sim.GetFeedActionCooldown(active, now) > 0 or ns.Sim.IsIncubating(active, now) or ns.Sim.IsCampfireRested(active, now))
            if hasThrottle or hadCareThrottle then
                hadCareThrottle = hasThrottle
                ShellUI.Refresh()
            end
        end
        if backdropFade and screenBgFadeTex then
            backdropFade.elapsed = backdropFade.elapsed + (dt or 0)
            local u = math.max(0, math.min(1, backdropFade.elapsed / backdropFade.duration))
            local smooth = u * u * (3 - 2 * u)
            if u >= 1 then
                local nextBg = backdropFade.pendingBg
                clearBackdropFade()
                if nextBg and nextBg ~= displayedBackdrop then
                    applyDisplayedBackdrop(nextBg, true)
                end
            else
                if screenBgFadeTex.SetAlpha then
                    screenBgFadeTex:SetAlpha(1 - smooth)
                end
                if skyRenderer and skyRenderer.SetTransitionAlpha then
                    skyRenderer:SetTransitionAlpha(smooth)
                end
            end
        end
        if skyRenderer then
            skyRenderer:Step(dt or 0, displayedBackdrop or currentBackdrop)
        end
        local activePet = ns.Store.GetActivePet()
        if not activePet then
            cancelPowerOnSequence(false)
            ceremony.cancel(false)
            if petTex then petTex:Hide() end
            if cosmeticTex then cosmeticTex:Hide() end
            if overlayTex then overlayTex:Hide() end
            if runeGlowTex then runeGlowTex:Hide() end
            stepTumbleweed(dt)
            return
        end
        if animator.activeReaction == nil and ns.Hooks and ns.Hooks.GetPersistentReaction then
            local persistent = ns.Hooks.GetPersistentReaction()
            if persistent then
                animator:TriggerReaction(persistent, 0)
            end
        end
        if shellPortal and portalTex then
            shellPortal.elapsed = shellPortal.elapsed + dt
            local t = shellPortal.elapsed / shellPortal.duration
            if t >= 1 then
                shellPortal = nil
                portalTex:Hide()
                if petTex and petTex.SetAlpha then petTex:SetAlpha(1) end
                if cosmeticTex and cosmeticTex.SetAlpha then cosmeticTex:SetAlpha(1) end
                if overlayTex and overlayTex.SetAlpha then overlayTex:SetAlpha(1) end
            else
                local pFrame = (math.floor(shellPortal.elapsed * 10) % 2 == 0) and "portal_1" or "portal_2"
                local pTex, pu1, pu2, pv1, pv2, pFilter = ns.Assets.GetOverlayTexCoords(pFrame)
                if pTex then
                    portalTex:SetTexture(pTex, "CLAMP", "CLAMP", pFilter or "NEAREST")
                    portalTex:SetTexCoord(pu1, pu2, pv1, pv2)
                end
                local scaleFrac = (t < 0.22) and (t / 0.22) or ((t > 0.74) and ((1 - t) / 0.26) or 1.0)
                local sz = math.max(16, math.floor(66 * scaleFrac + 0.5))
                portalTex:SetSize(sz, sz)
                if portalTex.SetAlpha then
                    portalTex:SetAlpha(math.max(0.2, scaleFrac))
                end
                portalTex:Show()
                if shellPortal.dir == "in" then
                    local petAlpha = math.min(1, 0.25 + (t * 0.75))
                    if petTex and petTex.SetAlpha then petTex:SetAlpha(petAlpha) end
                    if cosmeticTex and cosmeticTex.SetAlpha then cosmeticTex:SetAlpha(petAlpha) end
                    if overlayTex and overlayTex.SetAlpha then overlayTex:SetAlpha(petAlpha) end
                end
            end
        end
        local snap = nil
        if not roamHidden then
            if tumbleweedTex then tumbleweedTex:Hide() end
            local hostX = 0
            local handledCeremony, ceremonySnap = ceremony.step(dt or 0, activePet, screen)
            if handledCeremony then
                snap = ceremonySnap
            else
                if visitorCameo and visitorAnimator and visitorPetTex then
                    visitorCameo.elapsed = visitorCameo.elapsed + (dt or 0)
                    local e = visitorCameo.elapsed
                    local dur = visitorCameo.cameo.duration or 6.0
                    local tr = CAMEO_TRANSITION_SECONDS
                    if e >= dur then
                        ShellUI.StopVisitorCameo()
                        if ns.Playdate and ns.Playdate.OnCameoFinished then
                            ns.Playdate.OnCameoFinished()
                        end
                    else
                        local visitorX = 24
                        if e < tr then
                            local k = e / tr
                            hostX = math.floor(-24 * k + 0.5)
                            visitorX = math.floor(58 + (24 - 58) * k + 0.5)
                            visitorAnimator:SetFacing(-1)
                            visitorAnimator:SetBaseState("walk")
                        elseif e < (dur - tr) then
                            hostX = -24
                            visitorX = 24
                            animator:SetFacing(1)
                            visitorAnimator:SetFacing(-1)
                            if not visitorCameo.sceneStarted then
                                visitorCameo.sceneStarted = true
                                local sceneDur = math.max(1.0, dur - (tr * 2))
                                animator:TriggerReaction(visitorCameo.cameo.hostReaction or "wave", sceneDur)
                                visitorAnimator:TriggerReaction(visitorCameo.cameo.visitorReaction or "wave", sceneDur)
                            end
                        else
                            local k = (e - (dur - tr)) / tr
                            hostX = math.floor(-24 * (1 - k) + 0.5)
                            visitorX = math.floor(24 + (58 - 24) * k + 0.5)
                            if not visitorCameo.exitStarted then
                                visitorCameo.exitStarted = true
                                visitorAnimator:ClearReaction()
                                visitorAnimator:SetFacing(1)
                                visitorAnimator:SetBaseState("walk")
                            end
                        end
                        visitorAnimator:Advance(dt or 0)
                        visitorPetTex:Show()
                        -- 56px visitor sprite: project worn gear linearly via Paperdoll (#469)
                        visitorAnimator:ApplyToTextures(visitorPetTex, visitorOverlayTex, screen, visitorX, 4, visitorX + 14, 24, 22, visitorCosmeticTex, 56)
                    end
                end
                snap = animator:ApplyToTextures(petTex, overlayTex, screen, hostX, 4, hostX + 38, 26, 26, cosmeticTex)
            end
        elseif shellPortal then
            if tumbleweedTex then tumbleweedTex:Hide() end
        else
            stepTumbleweed(dt)
        end
        if playdatePrompt and playdatePrompt:IsShown() and ns.Playdate and not ns.Playdate.GetPendingInvite() then
            playdatePrompt:Hide()
        end
        stepRuneGlow(dt, activePet)
        if powerOnState then
            local inCombat = ns.Hooks and ns.Hooks.IsInCombat and ns.Hooks.IsInCombat() or false
            local persistent = ns.Hooks and ns.Hooks.GetPersistentReaction and ns.Hooks.GetPersistentReaction() or nil
            if inCombat or persistent == "death" then
                cancelPowerOnSequence(true)
            else
                powerOnState.elapsed = powerOnState.elapsed + (dt or 0)
                local e = powerOnState.elapsed
                if e < POWER_ON.LCD_WARM_END then
                    -- Dark LCD powers on into classic warm sage Game Boy dot-matrix screen
                    local k = e / POWER_ON.LCD_WARM_END
                    local r = 0.06 + (0.64 - 0.06) * k
                    local g = 0.08 + (0.76 - 0.08) * k
                    local b = 0.06 + (0.50 - 0.06) * k
                    if powerOffCurtainTex then
                        powerOffCurtainTex:SetColorTexture(r, g, b, 0.98)
                        powerOffCurtainTex:Show()
                    end
                    if powerLogoTex then powerLogoTex:Hide() end
                elseif e < POWER_ON.DROP_END then
                    -- Classic Game Boy emblem scroll: crisp dot-matrix egg drops top -> center
                    local frac = (e - POWER_ON.LCD_WARM_END) / (POWER_ON.DROP_END - POWER_ON.LCD_WARM_END)
                    if powerOffCurtainTex then
                        powerOffCurtainTex:SetColorTexture(0.64, 0.76, 0.50, 0.98)
                        powerOffCurtainTex:Show()
                    end
                    if powerLogoTex then
                        local ly = 32 * (1.0 - frac)
                        powerLogoTex:ClearAllPoints()
                        powerLogoTex:SetPoint("CENTER", screen, "CENTER", 0, ly)
                        if powerLogoTex.SetVertexColor then
                            powerLogoTex:SetVertexColor(0.14, 0.24, 0.14, 1.0)
                        end
                        powerLogoTex:Show()
                    end
                elseif e < POWER_ON.CHIME_HOLD_END then
                    -- Emblem lands at center -> BA-DING! chime + crisp LCD highlight flash
                    if not powerOnState.soundPlayed then
                        powerOnState.soundPlayed = true
                        if ns.Sound then ns.Sound.Play("power_on") end
                    end
                    local flash = (e - POWER_ON.DROP_END) < 0.16
                    if powerOffCurtainTex then
                        if flash then
                            powerOffCurtainTex:SetColorTexture(0.84, 0.94, 0.74, 0.98)
                        else
                            powerOffCurtainTex:SetColorTexture(0.64, 0.76, 0.50, 0.98)
                        end
                        powerOffCurtainTex:Show()
                    end
                    if powerLogoTex then
                        powerLogoTex:ClearAllPoints()
                        powerLogoTex:SetPoint("CENTER", screen, "CENTER", 0, 0)
                        if powerLogoTex.SetVertexColor then
                            if flash then
                                powerLogoTex:SetVertexColor(1.0, 0.96, 0.72, 1.0)
                            else
                                powerLogoTex:SetVertexColor(0.14, 0.24, 0.14, 1.0)
                            end
                        end
                        powerLogoTex:Show()
                    end
                elseif e < POWER_ON.FADE_END then
                    -- Smooth fade from retro LCD into full-color Azeroth scene with sleeping companion
                    local frac = (e - POWER_ON.CHIME_HOLD_END) / (POWER_ON.FADE_END - POWER_ON.CHIME_HOLD_END)
                    local a = math.max(0, 1.0 - frac)
                    if powerOffCurtainTex then
                        powerOffCurtainTex:SetColorTexture(0.64, 0.76, 0.50, a * 0.98)
                        powerOffCurtainTex:Show()
                    end
                    if powerLogoTex then
                        if powerLogoTex.SetVertexColor then
                            powerLogoTex:SetVertexColor(0.14, 0.24, 0.14, a)
                        end
                        powerLogoTex:Show()
                    end
                else
                    if powerOffCurtainTex then powerOffCurtainTex:Hide() end
                    if powerLogoTex then powerLogoTex:Hide() end
                    if (not powerOnState.isEgg) and (not powerOnState.wakeTriggered) and e >= POWER_ON.SLEEP_END then
                        powerOnState.wakeTriggered = true
                        powerOnState.ownedReaction = "wave"
                        -- Companion wakes up from slumber with a cheerful wave greeting!
                        animator:TriggerReaction("wave", 2.0, 26)
                        if ns.Sound then ns.Sound.PlayReaction("wave") end
                    end
                    if e >= POWER_ON.TOTAL or (powerOnState.isEgg and e >= POWER_ON.SLEEP_END) then
                        powerOnState = nil
                    end
                end
            end
        end
        -- Always sync displayedBackdrop outside the roamHidden branch (#375, #383):
        -- while roaming, resolve wantBg = currentBackdrop so the empty shell never stays stuck
        -- on a stale underwater/sky/ocean/camp reaction backdrop.
        syncDisplayedBackdrop(snap)
    end)

    f:SetScript("OnHide", function()
        clearShellPortal()
        clearBackdropFade()
        cancelPowerOnSequence(true)
        ceremony.cancel(true)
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
    local snap = animator and animator:GetRenderSnapshot() or nil
    local wantBg = resolveDisplayedBackdrop(snap)
    if wantBg ~= displayedBackdrop then
        applyDisplayedBackdrop(wantBg, displayedBackdrop ~= nil)
    else
        applyDayNightLighting(wantBg)
    end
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
---@param priorityOverride? integer
function ShellUI.TriggerReaction(reactionId, durationOverride, priorityOverride)
    if not animator then
        return
    end
    animator:TriggerReaction(reactionId, durationOverride, priorityOverride)
    local snap = nil
    if shellFrame and petTex and not roamHidden then
        snap = animator:ApplyToTextures(petTex, overlayTex, nil, 0, 4, 38, 26, 26, cosmeticTex)
    end
    syncDisplayedBackdrop(snap)
end

---@return AzerotchiAnimatorInstance?
function ShellUI.GetAnimator()
    return animator
end

---@param clickThrough boolean
local function setClickThrough(clickThrough)
    local enable = not clickThrough
    if shellFrame and shellFrame.EnableMouse then
        shellFrame:EnableMouse(enable)
    end
    for i = 1, #shellInteractives do
        local btn = shellInteractives[i]
        if btn and btn.EnableMouse then
            btn:EnableMouse(enable)
        end
    end
    if badgeFrame and badgeFrame.EnableMouse then
        badgeFrame:EnableMouse(enable)
    end
end

---@param locked boolean
function ShellUI.SetLocked(locked)
    ns.Store.GetSettings().lockPosition = locked == true
end

---@return boolean
function ShellUI.IsLocked()
    return ns.Store.GetSettings().lockPosition == true
end

function ShellUI.ApplyCombatState()
    if not shellFrame or not badgeFrame then
        return
    end
    local settings = ns.Store.GetSettings()
    local mode = settings.combatShellMode or "stay"

    if userHidden then
        if shellFrame then shellFrame:Hide() end
        if badgeFrame then badgeFrame:Hide() end
        return
    end

    local inCombat = inCombatState or (ns.Hooks and ns.Hooks.IsInCombat and ns.Hooks.IsInCombat() == true)
    if inCombat then
        if mode == "hide" then
            ShellUI.HideContextMenu()
            shellFrame:Hide()
            badgeFrame:Hide()
            return
        elseif mode == "minimize" then
            ShellUI.HideContextMenu()
            shellFrame:Hide()
            applySavedPosition(badgeFrame)
            badgeFrame:Show()
            if badgeFrame.SetAlpha then badgeFrame:SetAlpha(1.0) end
            setClickThrough(false)
            return
        elseif mode == "fade" then
            ShellUI.HideContextMenu()
            if settings.minimized then
                shellFrame:Hide()
                applySavedPosition(badgeFrame)
                badgeFrame:Show()
            else
                badgeFrame:Hide()
                applySavedPosition(shellFrame)
                shellFrame:Show()
            end
            if shellFrame.SetAlpha then shellFrame:SetAlpha(combatFadeAlpha) end
            if badgeFrame.SetAlpha then badgeFrame:SetAlpha(combatFadeAlpha) end
            setClickThrough(true)
            return
        end
    end

    -- Normal (out of combat or "stay" mode)
    if shellFrame.SetAlpha then shellFrame:SetAlpha(1.0) end
    if badgeFrame.SetAlpha then badgeFrame:SetAlpha(1.0) end
    setClickThrough(false)
    if settings.minimized then
        shellFrame:Hide()
        applySavedPosition(badgeFrame)
        badgeFrame:Show()
    else
        badgeFrame:Hide()
        applySavedPosition(shellFrame)
        shellFrame:Show()
    end
end

function ShellUI.OnCombatStart()
    inCombatState = true
    ceremony.cancel(true)
    ShellUI.ApplyCombatState()
end

function ShellUI.OnCombatEnd()
    inCombatState = false
    ShellUI.ApplyCombatState()
end

---@param minimized boolean
function ShellUI.SetMinimized(minimized)
    local settings = ns.Store.GetSettings()
    settings.minimized = minimized == true
    if settings.minimized then
        ceremony.cancel(true)
    end
    if not shellFrame or not badgeFrame then
        return
    end
    if not userHidden then
        ShellUI.ApplyCombatState()
    end
    ShellUI.Refresh()
end

function ShellUI.Show()
    if not shellFrame then
        ShellUI.Init()
    end
    userHidden = false
    ShellUI.ApplyCombatState()
    ShellUI.Refresh()
end

function ShellUI.Hide()
    userHidden = true
    clearShellPortal()
    ceremony.cancel(true)
    ShellUI.HideContextMenu()
    if shellFrame then shellFrame:Hide() end
    if badgeFrame then badgeFrame:Hide() end
end

---@return boolean
function ShellUI.IsShown()
    return ((shellFrame and shellFrame:IsShown()) or (badgeFrame and badgeFrame:IsShown())) == true
end

function ShellUI.Toggle()
    if not shellFrame then
        ShellUI.Init()
    end
    if not userHidden then
        ShellUI.Hide()
    else
        ShellUI.Show()
    end
end

---@param direction "out"|"in"
function ShellUI.PlayPortalEffect(direction)
    if not portalTex or not shellFrame or (shellFrame.IsShown and not shellFrame:IsShown()) then
        return
    end
    shellPortal = {
        dir = (direction == "in") and "in" or "out",
        elapsed = 0,
        duration = PORTAL_DURATION,
    }
    local pTex, pu1, pu2, pv1, pv2, pFilter = ns.Assets.GetOverlayTexCoords("portal_1")
    if pTex then
        portalTex:SetTexture(pTex, "CLAMP", "CLAMP", pFilter or "NEAREST")
        portalTex:SetTexCoord(pu1, pu2, pv1, pv2)
    end
    portalTex:SetSize(24, 24)
    if portalTex.SetAlpha then
        portalTex:SetAlpha(0.85)
    end
    if tumbleweedTex then
        tumbleweedTex:Hide()
    end
    portalTex:Show()
end

---@return boolean
function ShellUI.IsPortalActive()
    return shellPortal ~= nil
end

---Starts the nostalgic Tamagotchi-style LCD device power-on & companion wake-up sequence
---when logging into a character after 4+ hours away (#396).
function ShellUI.PlayPowerOnSequence()
    if not shellFrame or not animator or (shellFrame.IsShown and not shellFrame:IsShown()) then
        return
    end
    local pet = ns.Store.GetActivePet()
    if not pet then
        return
    end
    local isEgg = (pet.stage == "egg")
    powerOnState = {
        elapsed = 0,
        soundPlayed = false,
        wakeTriggered = false,
        isEgg = isEgg,
        ownedReaction = (not isEgg) and "sleep" or nil,
    }
    if powerOffCurtainTex then
        powerOffCurtainTex:SetColorTexture(0.05, 0.07, 0.06, 0.98)
        powerOffCurtainTex:Show()
    end
    if powerLogoTex then
        powerLogoTex:Hide()
    end
    if not isEgg then
        -- Reveal the companion curled up asleep as the screen powers on, before waking to greet the player
        animator:TriggerReaction("sleep", POWER_ON.SLEEP_END, 25)
    end
end

---@return boolean
function ShellUI.IsPowerOnActive()
    return powerOnState ~= nil
end

---Starts the multi-beat retro-handheld Hatch (Egg -> Baby) or Evolution (Baby -> Adult) ceremony
---inside the shell viewport (#463). Returns false if the shell is hidden/minimized/roaming/in-combat/dead.
---@param kind "hatch"|"evolve"
---@param pet? AzerotchiPet
---@param opts? { eggSpecies?: AzerotchiEggChoice }
---@return boolean started
function ShellUI.PlayStageCeremony(kind, pet, opts)
    if (kind ~= "hatch" and kind ~= "evolve") or not pet or not shellFrame or not animator then
        return false
    end
    if userHidden or roamHidden or (shellFrame.IsShown and not shellFrame:IsShown()) then
        return false
    end
    local settings = ns.Store and ns.Store.GetSettings and ns.Store.GetSettings() or nil
    if settings and settings.minimized then
        return false
    end
    local inCombat = inCombatState or (ns.Hooks and ns.Hooks.IsInCombat and ns.Hooks.IsInCombat() == true)
    local isDead = ns.Hooks and ns.Hooks.IsDead and ns.Hooks.IsDead() == true
    if inCombat or isDead then
        return false
    end

    cancelPowerOnSequence(false)
    if visitorCameo then
        if ns.Playdate and ns.Playdate.CancelActiveCameo then
            ns.Playdate.CancelActiveCameo()
        else
            ShellUI.StopVisitorCameo()
        end
    end

    local resolvedSp = (pet.species == "mystery") and "gryphon" or pet.species
    ---@cast resolvedSp AzerotchiSpeciesId
    local eggSp = (opts and opts.eggSpecies) or (pet.hatchedFromMystery and "mystery" or pet.species)
    ceremony.state = {
        kind = kind,
        petId = pet.id,
        species = resolvedSp,
        eggSpecies = eggSp,
        elapsed = 0,
        revealed = false,
        crackTick1 = false,
        crackTick2 = false,
        voicePlayed = false,
    }

    if ceremony.flashTex then
        ceremony.flashTex:Hide()
    end
    if ceremony.burstTex then
        local burstId = (kind == "hatch") and "sparkle" or "star"
        local bTex, bu1, bu2, bv1, bv2, bFilter = ns.Assets.GetOverlayTexCoords(burstId)
        if bTex then
            ceremony.burstTex:SetTexture(bTex, "CLAMP", "CLAMP", bFilter or "LINEAR")
            ceremony.burstTex:SetTexCoord(bu1, bu2, bv1, bv2)
        end
        ceremony.burstTex:Hide()
    end
    -- Render initial Beat 1 frame immediately so there is zero single-frame stage flicker
    if petTex then
        if kind == "hatch" then
            local eTex, eu1, eu2, ev1, ev2, eFilter = ns.Assets.GetEggTexCoords(eggSp, 1)
            if eTex then
                petTex:SetTexture(eTex, "CLAMP", "CLAMP", eFilter or "LINEAR")
                petTex:SetTexCoord(eu1, eu2, ev1, ev2)
                petTex:SetSize(64, 64)
                petTex:Show()
            end
        else
            local pTex, pu1, pu2, pv1, pv2, pFilter = ns.Assets.GetPetTexCoords(resolvedSp, "baby", "idle", 1, false)
            if pTex then
                petTex:SetTexture(pTex, "CLAMP", "CLAMP", pFilter or "LINEAR")
                petTex:SetTexCoord(pu1, pu2, pv1, pv2)
                petTex:SetSize(64, 64)
                petTex:Show()
            end
        end
    end
    if cosmeticTex then cosmeticTex:Hide() end
    if overlayTex then overlayTex:Hide() end
    return true
end

---@return boolean
function ShellUI.IsCeremonyActive()
    return ceremony.state ~= nil
end

---@return table?
function ShellUI.GetCeremonyState()
    return ceremony.state
end

---@param hidden boolean
function ShellUI.SetRoamHidden(hidden)
    roamHidden = hidden == true
    if roamHidden then
        ceremony.cancel(true)
    end
    if roamHidden and visitorCameo then
        if ns.Playdate and ns.Playdate.CancelActiveCameo then
            ns.Playdate.CancelActiveCameo()
        else
            ShellUI.StopVisitorCameo()
        end
    end
    if petTex then
        if roamHidden then
            petTex:Hide()
        else
            petTex:Show()
        end
    end
    if cosmeticTex and roamHidden then
        cosmeticTex:Hide()
    end
    if overlayTex and roamHidden then
        overlayTex:Hide()
    end
    if tumbleweedTex then
        if roamHidden then
            tumbleClock = 0
        else
            tumbleweedTex:Hide()
        end
    end
    syncDisplayedBackdrop(animator and animator:GetRenderSnapshot() or nil)
    ShellUI.Refresh()
end

function ShellUI.Refresh()
    if not shellFrame then
        return
    end
    applyDayNightLighting(displayedBackdrop or currentBackdrop)
    local pet = ns.Store.GetActivePet()
    local activeShellDef = nil
    if ns.Assets and ns.Assets.GetShellFinishDef then
        local finishId = (pet and ns.Store.GetEquippedShellFinish) and ns.Store.GetEquippedShellFinish(pet) or "bronze"
        activeShellDef = ns.Assets.GetShellFinishDef(finishId)
        if shellTex then
            shellTex:SetTexture(activeShellDef.texture, "CLAMP", "CLAMP", "LINEAR")
        end
        if activeShellDef.runeGlow then
            activeRuneColor = activeShellDef.runeGlow
        end
        if badgeAccentTex and activeShellDef.badgeBorder then
            badgeAccentTex:SetColorTexture(activeShellDef.badgeBorder[1], activeShellDef.badgeBorder[2], activeShellDef.badgeBorder[3], 0.95)
        end
        if statusJewel then
            if statusJewel._border and activeShellDef.pipBorder then
                statusJewel._border:SetColorTexture(activeShellDef.pipBorder[1], activeShellDef.pipBorder[2], activeShellDef.pipBorder[3], 0.98)
            end
            if statusJewel._bg and activeShellDef.pipBg then
                statusJewel._bg:SetColorTexture(activeShellDef.pipBg[1], activeShellDef.pipBg[2], activeShellDef.pipBg[3], 0.96)
            end
        end
        if activeShellDef.buttonHighlight then
            for i = 1, #careButtons do
                local hl = careButtons[i] and careButtons[i]._hl
                if hl and hl.SetVertexColor then
                    hl:SetVertexColor(activeShellDef.buttonHighlight[1], activeShellDef.buttonHighlight[2], activeShellDef.buttonHighlight[3], 0.42)
                end
            end
        end
        if activeShellDef.buttonIconTint then
            for i = 1, #careButtons do
                local ic = careButtons[i] and careButtons[i]._icon
                if ic and ic.SetVertexColor then
                    ic:SetVertexColor(activeShellDef.buttonIconTint[1], activeShellDef.buttonIconTint[2], activeShellDef.buttonIconTint[3], 1)
                end
            end
        end
    end
    if not pet then
        renderedPetId = nil
        cancelPowerOnSequence(false)
        ceremony.cancel(false)
        syncDisplayedBackdrop(nil)
        for i = 1, #careButtons do
            local btn = careButtons[i]
            btn._disabled = true
            btn._disabledReason = nil
            if btn._icon then
                if btn._icon.SetAlpha then btn._icon:SetAlpha(0.25) end
                if btn._icon.SetDesaturated then btn._icon:SetDesaturated(true) end
            end
            if btn._hl and btn._hl.SetAlpha then btn._hl:SetAlpha(0) end
        end
        if petTex then petTex:Hide() end
        if cosmeticTex then cosmeticTex:Hide() end
        if overlayTex then overlayTex:Hide() end
        clearShellPortal()
        if emptyAdoptBtn then emptyAdoptBtn:Show() end
        if tumbleweedTex then tumbleweedTex:Show() end
        if nameText then nameText:SetText("") end
        if badgeLabel then badgeLabel:SetText("Adopt an Egg") end
        if badgeIconTex then
            local oTex, ou1, ou2, ov1, ov2, oFilter = ns.Assets.GetOverlayTexCoords("badge_egg")
            if oTex then
                badgeIconTex:SetTexture(oTex, "CLAMP", "CLAMP", oFilter or "NEAREST")
                badgeIconTex:SetTexCoord(ou1, ou2, ov1, ov2)
            end
        end
        syncDisplayedBackdrop(nil)
        if growthBarFill then
            growthBarFill:SetWidth(1)
            growthBarFill:Hide()
        end
        if statusJewel then
            local jState, jr, jg, jb = resolveJewelState(nil)
            statusJewel._state = jState
            if statusJewel._fill then
                statusJewel._fill:SetColorTexture(jr, jg, jb, 0.70)
            end
            if statusJewel._glint then
                statusJewel._glint:Hide()
            end
        end
        if animator then
            animator:ClearReaction()
            animator.species = "mystery"
            animator.stage = "egg"
            animator:SetBaseState("idle")
        end
        return
    end

    if emptyAdoptBtn then emptyAdoptBtn:Hide() end
    if tumbleweedTex and not roamHidden then tumbleweedTex:Hide() end
    if petTex and not roamHidden then petTex:Show() end

    if animator then
        if renderedPetId ~= pet.id then
            animator:ClearReaction()
            ceremony.cancel(false)
            renderedPetId = pet.id
        end
        -- Defer visual stage swap during Beat 1 of an active Hatch/Evolution ceremony (#463).
        local deferStageSwap = ceremony.state ~= nil
            and ceremony.state.petId == pet.id
            and not ceremony.state.revealed
        -- If the shell was hidden or minimized past the 1.8s death_faint deadline, snap straight
        -- into persistent Spirit form & Graveyard backdrop upon reopening (#394).
        if animator:GetCurrentReactionId() == "death_faint"
            and ns.Hooks and ns.Hooks.IsDeathFaintExpired and ns.Hooks.IsDeathFaintExpired()
        then
            animator:ClearReaction()
            local persistent = ns.Hooks.GetPersistentReaction and ns.Hooks.GetPersistentReaction() or nil
            if persistent then
                animator:TriggerReaction(persistent, 0)
            end
        end
        if not deferStageSwap then
            animator:SyncFromPet(pet)
            if not roamHidden then
                local snap = animator:ApplyToTextures(petTex, overlayTex, nil, 0, 4, 38, 26, nil, cosmeticTex)
                syncDisplayedBackdrop(snap)
            else
                syncDisplayedBackdrop(nil)
            end
        end
    else
        renderedPetId = pet.id
    end

    local now = ns.Store.Now()
    local isEgg = (pet.stage == STAGE.EGG)
    local isRoaming = roamHidden or (ns.RoamUI and ns.RoamUI.IsUncontained and ns.RoamUI.IsUncontained()) or false
    local isCareDisabled = isEgg or isRoaming
    local isIncubating = ns.Sim.IsIncubating(pet, now)
    local isAnnoyed = ns.Sim.IsAnnoyed(pet, now)
    local feedBlocked = (not isCareDisabled) and (isAnnoyed or ns.Sim.GetFeedActionCooldown(pet, now) > 0 or ns.Sim.IsStuffed(pet))

    for i = 1, #careButtons do
        local btn = careButtons[i]
        btn._disabled = isCareDisabled
        btn._disabledReason = isEgg and DISABLED_REASON.EGG or (isRoaming and DISABLED_REASON.ROAMING or nil)
        local dimmed = isCareDisabled or isAnnoyed or (btn._action == CARE.FEED and feedBlocked)
        if btn._icon then
            if btn._icon.SetAlpha then
                btn._icon:SetAlpha(isCareDisabled and 0.25 or (dimmed and 0.45 or 1.0))
            end
            if btn._icon.SetDesaturated then
                btn._icon:SetDesaturated(dimmed)
            end
        end
        if btn._hl and btn._hl.SetAlpha then
            btn._hl:SetAlpha(isCareDisabled and 0 or 1)
        end
    end

    if nameText then
        nameText:SetText(pet.name)
    end

    local prog, target = ns.Sim.GetStageProgress(pet)
    local ratio = (target > 0) and ns.Sim.Clamp(prog / target, 0, 1) or 1
    if growthBarFill then
        growthBarFill:Show()
        growthBarFill:SetWidth(math.max(2, math.floor(SCREEN_W * ratio)))
        if isIncubating then
            growthBarFill:SetColorTexture(1.0, 0.72, 0.25, 0.98)
        elseif activeShellDef and activeShellDef.growthBar then
            growthBarFill:SetColorTexture(activeShellDef.growthBar[1], activeShellDef.growthBar[2], activeShellDef.growthBar[3], 0.95)
        else
            growthBarFill:SetColorTexture(0.45, 0.85, 0.98, 0.95)
        end
    end

    if statusJewel then
        local jState, jr, jg, jb = resolveJewelState(pet, now)
        statusJewel._state = jState
        if statusJewel._fill then
            statusJewel._fill:SetColorTexture(jr, jg, jb, 0.98)
        end
        if statusJewel._glint then
            statusJewel._glint:Show()
        end
    end

    if badgeLabel then
        local mood = ns.Sim.GetMoodState(pet)
        badgeLabel:SetText(pet.name .. " • " .. mood)
    end
    if badgeIconTex then
        if pet.stage == "egg" then
            local eTex, eu1, eu2, ev1, ev2, eFilter = ns.Assets.GetEggTexCoords(pet.species, 1)
            badgeIconTex:SetTexture(eTex, "CLAMP", "CLAMP", eFilter or "NEAREST")
            badgeIconTex:SetTexCoord(eu1, eu2, ev1, ev2)
        else
            local sp = (pet.species == "mystery") and "gryphon" or pet.species
            ---@cast sp AzerotchiSpeciesId
            local st = (pet.stage == "adult") and "adult" or "baby"
            local pTex, pu1, pu2, pv1, pv2, pFilter = ns.Assets.GetPetTexCoords(sp, st, "idle", 1, false)
            badgeIconTex:SetTexture(pTex, "CLAMP", "CLAMP", pFilter or "NEAREST")
            badgeIconTex:SetTexCoord(pu1, pu2, pv1, pv2)
        end
    end
    if ns.MinimapButton then
        ns.MinimapButton.Refresh()
    end
    -- Keep an actively hovered shell or care button tooltip synced with live cooldown/Annoyed timers.
    if GameTooltip and GameTooltip.IsOwned then
        if shellFrame and GameTooltip:IsOwned(shellFrame) then
            showShellTooltip(shellFrame)
        elseif statusJewel and GameTooltip:IsOwned(statusJewel) then
            showJewelTooltip(statusJewel)
        else
            for i = 1, #careButtons do
                if GameTooltip:IsOwned(careButtons[i]) then
                    showCareButtonTooltip(careButtons[i])
                    break
                end
            end
        end
    end
end

---@param cameo AzerotchiPlaydateCameo
function ShellUI.StartVisitorCameo(cameo)
    if not shellFrame or type(cameo) ~= "table" then
        return
    end
    visitorAnimator = ns.Animator.Create({
        species = cameo.species,
        stage = cameo.stage,
        facing = -1,
    })
    visitorAnimator.useCosmeticOverride = true
    visitorAnimator.equippedCosmetic = cameo.cosmetic
    visitorCameo = {
        cameo = cameo,
        elapsed = 0,
        sceneStarted = false,
        exitStarted = false,
    }
    if visitorPetTex then
        visitorPetTex:Show()
    end
end

function ShellUI.StopVisitorCameo()
    visitorCameo = nil
    visitorAnimator = nil
    if visitorPetTex then visitorPetTex:Hide() end
    if visitorCosmeticTex then visitorCosmeticTex:Hide() end
    if visitorOverlayTex then visitorOverlayTex:Hide() end
end

---@return boolean
function ShellUI.IsVisitorCameoActive()
    return visitorCameo ~= nil
end

function ShellUI.RefreshPlaydatePrompt()
    if not playdatePrompt then
        return
    end
    local inv = ns.Playdate and ns.Playdate.GetPendingInvite and ns.Playdate.GetPendingInvite() or nil
    if not inv or inCombatState then
        playdatePrompt:Hide()
        return
    end
    if playdatePromptTitle then
        if inv.kind == "wave" then
            playdatePromptTitle:SetText("|cffffd166" .. inv.ownerName .. "'s " .. inv.petName .. "|r waved!")
        else
            playdatePromptTitle:SetText("|cffffd166" .. inv.ownerName .. "'s " .. inv.petName .. "|r wants to play!")
        end
    end
    if playdateAcceptBtn and playdateAcceptBtn._txt then
        playdateAcceptBtn._txt:SetText(inv.kind == "wave" and "Wave Back" or "Accept")
    end
    playdatePrompt:Show()
end
