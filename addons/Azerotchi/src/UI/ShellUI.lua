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
---@type AzerotchiCareDisabledReasonConst?
local lastCareDisabledReason = nil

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
-- Ambient shell-only companion visit state & choreographed prop textures (#436).
-- Grouped in one table to stay well below Lua 5.1's 60-upvalue-per-function limit.
local visit = {
    PORTAL_SECONDS = 0.75,
    DISMISS_WAVE_SECONDS = 0.35,
    DISMISS_PORTAL_SECONDS = 0.70,
    DISMISS_TOTAL = 1.05,
    REACTION_PRIORITY = 23,
    ---@type any
    screen = nil,
    ---@type any
    portalTex = nil,
    ---@type any
    petTex = nil,
    ---@type any
    cosmeticTex = nil,
    ---@type any
    overlayTex = nil,
    ---@type any
    hitBtn = nil,
    ---@type any
    hostBubbleBg = nil,
    ---@type any
    hostBubbleIcon = nil,
    ---@type any
    visitorBubbleBg = nil,
    ---@type any
    visitorBubbleIcon = nil,
    ---@type any
    sharedPropTex = nil,
    ---@type any
    fx1Tex = nil,
    ---@type any
    fx2Tex = nil,
    ---@type any
    discoCordTex = nil,
    ---@type any
    discoBallTex = nil,
    ---@type { tex: any, overlayId: AzerotchiOverlayId, size: number, flipX: boolean, r: number, g: number, b: number, bx: number, by: number, phase: number, spdX: number, spdY: number, kind: "note"|"sparkle" }[]
    discoFlecks = {},
    ---@type AzerotchiAnimatorInstance?
    animator = nil,
    ---@type { cameo: AzerotchiPlaydateCameo, elapsed: number, sceneStarted: boolean, exitStarted: boolean, dismissing: boolean, dismissElapsed: number, lastBeatIdx: integer, rpsPhase: integer, bothReplyPlayed?: boolean, midVoicePlayed?: boolean, rpsReveal1Played?: boolean, rpsReveal2Played?: boolean, rpsReplyPlayed?: boolean, hostSparHelm?: AzerotchiCosmeticDef, visitorSparHelm?: AzerotchiCosmeticDef }?
    active = nil,
    ---@type AzerotchiSoloToySession?
    soloSession = nil,
    ---@type table?
    soloCtx = nil,
}

function visit.hideProps()
    if visit.portalTex then visit.portalTex:Hide() end
    if visit.hostBubbleBg then visit.hostBubbleBg:Hide() end
    if visit.hostBubbleIcon then visit.hostBubbleIcon:Hide() end
    if visit.visitorBubbleBg then visit.visitorBubbleBg:Hide() end
    if visit.visitorBubbleIcon then visit.visitorBubbleIcon:Hide() end
    if visit.sharedPropTex then visit.sharedPropTex:Hide() end
    if visit.fx1Tex then visit.fx1Tex:Hide() end
    if visit.fx2Tex then visit.fx2Tex:Hide() end
    if visit.discoCordTex then visit.discoCordTex:Hide() end
    if visit.discoBallTex then visit.discoBallTex:Hide() end
    for i = 1, #visit.discoFlecks do
        local fl = visit.discoFlecks[i]
        if fl and fl.tex then fl.tex:Hide() end
    end
end

---@param side "host"|"visitor"
---@param iconId? AzerotchiOverlayId
---@param popLocal? number
function visit.showBubble(side, iconId, popLocal)
    local isVis = (side == "visitor")
    local bg = isVis and visit.visitorBubbleBg or visit.hostBubbleBg
    local ic = isVis and visit.visitorBubbleIcon or visit.hostBubbleIcon
    if not bg or not ic or not visit.screen or not iconId then
        if bg then bg:Hide() end
        if ic then ic:Hide() end
        return
    end
    local scale = 1.0
    if popLocal ~= nil and popLocal >= 0 and popLocal < 0.16 then
        local u = popLocal / 0.16
        if u < 0.65 then
            scale = 0.72 + (1.08 - 0.72) * (u / 0.65)
        else
            scale = 1.08 - (1.08 - 1.0) * ((u - 0.65) / 0.35)
        end
    end
    local bx = isVis and 24 or -24
    local bTex, bu1, bu2, bv1, bv2, bFilter = ns.Assets.GetOverlayTexCoords("chat_bubble", isVis)
    if bTex then
        bg:SetTexture(bTex, "CLAMP", "CLAMP", bFilter or "LINEAR")
        bg:SetTexCoord(bu1, bu2, bv1, bv2)
        bg:SetSize(math.floor(32 * scale + 0.5), math.floor(30 * scale + 0.5))
        bg:ClearAllPoints()
        bg:SetPoint("CENTER", visit.screen, "CENTER", bx, 34)
        bg:Show()
    else
        bg:Hide()
    end
    local iTex, iu1, iu2, iv1, iv2, iFilter = ns.Assets.GetOverlayTexCoords(iconId, false)
    if iTex then
        ic:SetTexture(iTex, "CLAMP", "CLAMP", iFilter or "LINEAR")
        ic:SetTexCoord(iu1, iu2, iv1, iv2)
        local isz = math.floor(15 * scale + 0.5)
        ic:SetSize(isz, isz)
        ic:ClearAllPoints()
        ic:SetPoint("CENTER", visit.screen, "CENTER", bx, 36)
        ic:Show()
    else
        ic:Hide()
    end
end

---@param tex any
---@param overlayId AzerotchiOverlayId
---@param x number
---@param y number
function visit.showCornerOverlay(tex, overlayId, x, y)
    if not tex or not visit.screen then
        return
    end
    local oTex, ou1, ou2, ov1, ov2, oFilter = ns.Assets.GetOverlayTexCoords(overlayId, false)
    if not oTex then
        tex:Hide()
        return
    end
    tex:SetTexture(oTex, "CLAMP", "CLAMP", oFilter or "LINEAR")
    tex:SetTexCoord(ou1, ou2, ov1, ov2)
    tex:SetSize(22, 22)
    if tex.SetVertexColor then tex:SetVertexColor(1, 1, 1, 1) end
    if tex.SetAlpha then tex:SetAlpha(1) end
    tex:ClearAllPoints()
    tex:SetPoint("CENTER", visit.screen, "CENTER", x, y)
    tex:Show()
end

---@param elapsed number
---@param x number
---@param y number
---@param sz number
---@param alpha number
function visit.showPortal(elapsed, x, y, sz, alpha)
    if not visit.portalTex or not visit.screen then
        return
    end
    local pFrame = (math.floor(elapsed * 10) % 2 == 0) and "portal_1" or "portal_2"
    local pTex, pu1, pu2, pv1, pv2, pFilter = ns.Assets.GetOverlayTexCoords(pFrame)
    if pTex then
        visit.portalTex:SetTexture(pTex, "CLAMP", "CLAMP", pFilter or "NEAREST")
        visit.portalTex:SetTexCoord(pu1, pu2, pv1, pv2)
    end
    local rounded = math.max(16, math.floor(sz + 0.5))
    visit.portalTex:SetSize(rounded, rounded)
    if visit.portalTex.SetAlpha then
        visit.portalTex:SetAlpha(alpha)
    end
    visit.portalTex:ClearAllPoints()
    visit.portalTex:SetPoint("CENTER", visit.screen, "CENTER", x, y)
    visit.portalTex:Show()
end

---@param dt number
---@param activePet AzerotchiPet
---@return number hostBaseX
---@return number hostBaseY
---@return boolean suppressHostOverlay
function visit.step(dt, activePet)
    local va = visit.active
    local vAnim = visit.animator
    local screen = visit.screen
    if not va or not vAnim or not visit.petTex or not screen then
        return 0, 4, false
    end
    if ns.Hooks and ns.Hooks.GetPersistentReaction and ns.Playdate and ns.Playdate.IsBusyReaction then
        local persistent = ns.Hooks.GetPersistentReaction()
        if persistent and ns.Playdate.IsBusyReaction(persistent) then
            ns.Playdate.CancelActiveCameo()
            return 0, 4, false
        end
    end

    local cameo = va.cameo
    local scene = cameo.scene
    local isSharedPropScene = (scene == "snack" or scene == "campfire")
    local isToyScene = (scene == "toy")
    local baseHostX = (isSharedPropScene or isToyScene) and -28 or -26
    local baseVisitorX = (isSharedPropScene or isToyScene) and 28 or 26
    local hostX = 0
    local visitorX = baseVisitorX
    local hostExtraX = 0
    local hostExtraY = 0
    local visExtraX = 0
    local visExtraY = 0
    local visAlpha = 1.0
    va.hostSparHelm = nil
    va.visitorSparHelm = nil

    -- Hide transient props each frame and re-enable only what the current beat needs.
    visit.hideProps()
    if overlayTex then overlayTex:Hide() end
    if visit.overlayTex then visit.overlayTex:Hide() end

    if va.dismissing then
        if visit.hitBtn then visit.hitBtn:Hide() end
        va.dismissElapsed = va.dismissElapsed + (dt or 0)
        local de = va.dismissElapsed
        if de >= visit.DISMISS_TOTAL then
            ShellUI.StopVisitorCameo()
            if ns.Playdate and ns.Playdate.OnCameoFinished then
                ns.Playdate.OnCameoFinished()
            end
            return 0, 4, false
        end
        if animator then animator:SetFacing(1) end
        vAnim:SetFacing(-1)
        if de < visit.DISMISS_WAVE_SECONDS then
            hostX = -26
            visitorX = 26
            visAlpha = 1.0
        else
            local k = math.max(0, math.min(1, (de - visit.DISMISS_WAVE_SECONDS) / visit.DISMISS_PORTAL_SECONDS))
            hostX = -26 * (1 - k)
            visitorX = 26
            visAlpha = 1.0 - (0.90 * k)
            local pSz = (k < 0.35) and (44 + (54 - 44) * (k / 0.35)) or (54 - (54 - 18) * ((k - 0.35) / 0.65))
            visit.showPortal(de, visitorX, 4, pSz, math.max(0.25, 0.95 * (1 - k * 0.6)))
        end
    else
        va.elapsed = va.elapsed + (dt or 0)
        local e = va.elapsed
        local dur = cameo.duration or 7.6
        local tr = visit.PORTAL_SECONDS
        local midStart = tr
        local midEnd = dur - tr
        local midDur = math.max(1.0, midEnd - midStart)

        if e >= dur then
            ShellUI.StopVisitorCameo()
            if ns.Playdate and ns.Playdate.OnCameoFinished then
                ns.Playdate.OnCameoFinished()
            end
            return 0, 4, false
        end

        if visit.hitBtn then
            if e < midEnd then
                visit.hitBtn:ClearAllPoints()
                visit.hitBtn:SetPoint("CENTER", screen, "CENTER", baseVisitorX, 4)
                visit.hitBtn:Show()
            else
                visit.hitBtn:Hide()
            end
        end

        if e < tr then
            local k = math.max(0, math.min(1, e / tr))
            hostX = baseHostX * k
            visitorX = baseVisitorX
            visAlpha = 0.15 + (0.85 * k)
            if animator then animator:SetFacing(1) end
            vAnim:SetFacing(-1)
            local pSz = (k < 0.55) and (18 + (54 - 18) * (k / 0.55)) or (54 - (54 - 44) * ((k - 0.55) / 0.45))
            visit.showPortal(e, visitorX, 4, pSz, 0.95)
        elseif e < midEnd then
            local me = e - midStart
            hostX = baseHostX
            visitorX = baseVisitorX
            visAlpha = 1.0
            if animator then animator:SetFacing(1) end
            vAnim:SetFacing(-1)

            if scene == "chat" then
                va.sceneStarted = true
                local beats = cameo.chatBeats
                if beats and #beats > 0 then
                    local beatDur = midDur / #beats
                    local beatIdx = math.min(#beats, math.floor(me / beatDur) + 1)
                    local beatLocal = me - ((beatIdx - 1) * beatDur)
                    local beat = beats[beatIdx]
                    local hopY = (beatLocal < 0.26) and (math.sin((beatLocal / 0.26) * math.pi) * 3) or 0
                    local visitorPet = --[[@as AzerotchiPet]] {
                        species = cameo.unknownSpecies and "gryphon" or cameo.species,
                        stage = cameo.stage or "adult",
                    }
                    if beatIdx ~= va.lastBeatIdx then
                        va.lastBeatIdx = beatIdx
                        va.bothReplyPlayed = false
                        if ns.Sound and ns.Sound.PlayVoice then
                            local mood = (beatIdx == #beats) and "happy" or "hop"
                            if beat.speaker == "visitor" then
                                ns.Sound.PlayVoice(mood, { pet = visitorPet, paired = true })
                            else
                                ns.Sound.PlayVoice(mood, { pet = activePet, paired = true })
                            end
                        end
                    elseif beat.speaker == "both" and not va.bothReplyPlayed and beatLocal >= 0.22 then
                        va.bothReplyPlayed = true
                        if ns.Sound and ns.Sound.PlayVoice then
                            local mood = (beatIdx == #beats) and "happy" or "hop"
                            ns.Sound.PlayVoice(mood, { pet = visitorPet, paired = true })
                        end
                    end
                    if beat.speaker == "host" then
                        visit.showBubble("host", beat.icon, beatLocal)
                        hostExtraY = hopY
                    elseif beat.speaker == "visitor" then
                        visit.showBubble("visitor", beat.icon, beatLocal)
                        visExtraY = hopY
                    else
                        visit.showBubble("host", beat.icon, beatLocal)
                        visit.showBubble("visitor", beat.icon, beatLocal)
                        hostExtraY = hopY
                        visExtraY = hopY
                    end
                end
            elseif scene == "rps" then
                local plan = cameo.rpsPlan
                if plan then
                    local visitorPet = --[[@as AzerotchiPet]] {
                        species = cameo.unknownSpecies and "gryphon" or cameo.species,
                        stage = cameo.stage or "adult",
                    }
                    local outcomeStart = plan.tiedFirst and 5.35 or 4.45
                    if not plan.tiedFirst then
                        if e < 2.25 then
                            local bPhase = (e - 0.75) % 0.50
                            local bounce = (bPhase < 0.24) and (math.sin((bPhase / 0.24) * math.pi) * 5) or 0
                            hostExtraY = bounce
                            visExtraY = bounce
                        elseif e < 4.45 then
                            if not va.rpsReveal1Played then
                                va.rpsReveal1Played = true
                                if ns.Sound and ns.Sound.PlayVoice then
                                    ns.Sound.PlayVoice("hop", { pet = activePet, paired = true })
                                end
                            end
                            cameo.rpsRevealed = true
                            local pop = e - 2.25
                            visit.showBubble("host", plan.hostMove1, pop)
                            visit.showBubble("visitor", plan.visitorMove1, pop)
                        end
                    else
                        if e < 1.85 then
                            local bPhase = (e - 0.75) % (1.10 / 3)
                            local bounce = (bPhase < 0.20) and (math.sin((bPhase / 0.20) * math.pi) * 5) or 0
                            hostExtraY = bounce
                            visExtraY = bounce
                        elseif e < 3.05 then
                            if not va.rpsReveal1Played then
                                va.rpsReveal1Played = true
                                if ns.Sound and ns.Sound.PlayVoice then
                                    ns.Sound.PlayVoice("hop", { pet = activePet, paired = true })
                                end
                            end
                            local pop = e - 1.85
                            visit.showBubble("host", plan.hostMove1, pop)
                            visit.showBubble("visitor", plan.visitorMove1, pop)
                        elseif e < 4.05 then
                            local bPhase = (e - 3.05) % (1.00 / 3)
                            local bounce = (bPhase < 0.19) and (math.sin((bPhase / 0.19) * math.pi) * 5) or 0
                            hostExtraY = bounce
                            visExtraY = bounce
                        elseif e < 5.35 then
                            if not va.rpsReveal2Played then
                                va.rpsReveal2Played = true
                                if ns.Sound and ns.Sound.PlayVoice then
                                    ns.Sound.PlayVoice("hop", { pet = visitorPet, paired = true })
                                end
                            end
                            cameo.rpsRevealed = true
                            local pop = e - 4.05
                            visit.showBubble("host", plan.hostMove2 or plan.hostMove1, pop)
                            visit.showBubble("visitor", plan.visitorMove2 or plan.visitorMove1, pop)
                        end
                    end

                    if e >= outcomeStart then
                        cameo.rpsRevealed = true
                        local outElapsed = e - outcomeStart
                        local outRem = math.max(0.5, midEnd - outcomeStart)
                        local joyBounce = math.abs(math.sin(outElapsed * 8.0)) * 5
                        if va.rpsPhase ~= 2 then
                            va.rpsPhase = 2
                            if plan.outcome == "win" then
                                if animator then animator:TriggerReaction("happy", outRem, visit.REACTION_PRIORITY) end
                                vAnim:ClearReaction()
                                vAnim:SetBaseState("idle")
                                if ns.Sound and ns.Sound.PlayVoice then
                                    ns.Sound.PlayVoice("happy", { pet = activePet, paired = true })
                                end
                            elseif plan.outcome == "loss" then
                                if animator then
                                    animator:ClearReaction()
                                    animator:SetBaseState("idle")
                                end
                                vAnim:TriggerReaction("happy", outRem, visit.REACTION_PRIORITY)
                                if ns.Sound and ns.Sound.PlayVoice then
                                    ns.Sound.PlayVoice("happy", { pet = visitorPet, paired = true })
                                end
                            else
                                if animator then animator:TriggerReaction("happy", outRem, visit.REACTION_PRIORITY) end
                                vAnim:TriggerReaction("happy", outRem, visit.REACTION_PRIORITY)
                                if ns.Sound and ns.Sound.PlayVoice then
                                    ns.Sound.PlayVoice("happy", { pet = activePet, paired = true })
                                end
                            end
                        elseif not va.rpsReplyPlayed and outElapsed >= 0.25 then
                            va.rpsReplyPlayed = true
                            if ns.Sound and ns.Sound.PlayVoice then
                                if plan.outcome == "win" then
                                    ns.Sound.PlayVoice("sad", { pet = visitorPet, paired = true, cooldownKey = "playdate_rps_reply", cooldownSec = 4 })
                                elseif plan.outcome == "loss" then
                                    ns.Sound.PlayVoice("sad", { pet = activePet, paired = true, cooldownKey = "playdate_rps_reply", cooldownSec = 4 })
                                else
                                    ns.Sound.PlayVoice("happy", { pet = visitorPet, paired = true, cooldownKey = "playdate_rps_reply", cooldownSec = 4 })
                                end
                            end
                        end
                        if plan.outcome == "win" then
                            hostExtraY = joyBounce
                            visExtraX = 2
                            visit.showCornerOverlay(overlayTex, "sparkle", baseHostX + 20, 26)
                        elseif plan.outcome == "loss" then
                            visExtraY = joyBounce
                            hostExtraX = -2
                            visit.showCornerOverlay(visit.overlayTex, "sparkle", baseVisitorX - 20, 26)
                        else
                            hostExtraY = joyBounce
                            visExtraY = joyBounce
                            visit.showCornerOverlay(overlayTex, "heart", baseHostX + 20, 26)
                            visit.showCornerOverlay(visit.overlayTex, "heart", baseVisitorX - 20, 26)
                        end
                    end
                end
            elseif scene == "dance" then
                if not va.sceneStarted then
                    va.sceneStarted = true
                    if animator then animator:TriggerReaction("dance", midDur, visit.REACTION_PRIORITY) end
                    vAnim:TriggerReaction("dance", midDur, visit.REACTION_PRIORITY)
                    if ns.Sound and ns.Sound.Play then
                        ns.Sound.Play("dance", { paired = true, cooldownKey = "playdate_dance", cooldownSec = 8 })
                    end
                elseif not va.midVoicePlayed and me >= 2.2 then
                    va.midVoicePlayed = true
                    if ns.Sound and ns.Sound.PlayVoice then
                        local visitorPet = --[[@as AzerotchiPet]] {
                            species = cameo.unknownSpecies and "gryphon" or cameo.species,
                            stage = cameo.stage or "adult",
                        }
                        ns.Sound.PlayVoice("happy", { pet = visitorPet, paired = true, cooldownKey = "playdate_dance_voice", cooldownSec = 8 })
                    end
                end
                local dropFrac = 1.0
                if me < 0.35 then
                    dropFrac = math.max(0, math.min(1, me / 0.35))
                elseif me > (midDur - 0.35) then
                    dropFrac = math.max(0, math.min(1, (midDur - me) / 0.35))
                end
                local centerY = -20 * dropFrac
                local ballSz = math.floor(26 + math.sin(me * 7.0) * 1.0 + 0.5)
                if visit.discoBallTex then
                    local dTex, du1, du2, dv1, dv2, dFilter = ns.Assets.GetOverlayTexCoords("disco_ball", false)
                    if dTex then
                        visit.discoBallTex:SetTexture(dTex, "CLAMP", "CLAMP", dFilter or "LINEAR")
                        visit.discoBallTex:SetTexCoord(du1, du2, dv1, dv2)
                    end
                    visit.discoBallTex:SetSize(ballSz, ballSz)
                    visit.discoBallTex:ClearAllPoints()
                    visit.discoBallTex:SetPoint("CENTER", screen, "TOP", 0, centerY)
                    visit.discoBallTex:Show()
                end
                if visit.discoCordTex then
                    local cordH = math.max(2, math.floor(-centerY - (ballSz * 0.40) + 0.5))
                    visit.discoCordTex:SetSize(2, cordH)
                    visit.discoCordTex:ClearAllPoints()
                    visit.discoCordTex:SetPoint("TOP", screen, "TOP", 0, 0)
                    visit.discoCordTex:Show()
                end
                if dropFrac > 0.35 then
                    for i = 1, #visit.discoFlecks do
                        local fl = visit.discoFlecks[i]
                        if fl and fl.tex then
                            local oTex, ou1, ou2, ov1, ov2, oFilter = ns.Assets.GetOverlayTexCoords(fl.overlayId, fl.flipX)
                            if oTex then
                                fl.tex:SetTexture(oTex, "CLAMP", "CLAMP", oFilter or "LINEAR")
                                fl.tex:SetTexCoord(ou1, ou2, ov1, ov2)
                            end
                            if fl.tex.SetVertexColor then
                                fl.tex:SetVertexColor(fl.r, fl.g, fl.b, 1)
                            end
                            local fx, fy, fa, fsz
                            if fl.kind == "sparkle" then
                                local pulse = 0.5 + 0.5 * math.sin(me * fl.spdY + fl.phase)
                                fx = fl.bx + math.sin(me * fl.spdX + fl.phase) * 2.5
                                fy = fl.by + math.cos(me * fl.spdX + fl.phase) * 2.0
                                fa = (0.25 + 0.70 * pulse) * dropFrac
                                fsz = math.max(8, math.floor(fl.size * (0.82 + 0.26 * pulse) + 0.5))
                            else
                                local cycle = ((me * fl.spdY) + fl.phase) % 1.0
                                local env = 1.0
                                if cycle < 0.20 then
                                    env = cycle / 0.20
                                elseif cycle > 0.72 then
                                    env = (1.0 - cycle) / 0.28
                                end
                                fx = fl.bx + math.sin(cycle * math.pi * 2 + fl.phase * 4.0) * 4.5
                                fy = fl.by + (cycle * 18.0)
                                fa = math.max(0.05, 0.92 * env * dropFrac)
                                fsz = math.max(10, math.floor(fl.size * (0.88 + 0.16 * env) + 0.5))
                            end
                            fl.tex:SetSize(fsz, fsz)
                            fl.tex:ClearAllPoints()
                            fl.tex:SetPoint("CENTER", screen, "CENTER", fx, fy)
                            if fl.tex.SetAlpha then fl.tex:SetAlpha(fa) end
                            fl.tex:Show()
                        end
                    end
                end
            elseif isToyScene and ns.Toys and ns.Toys.StepVisitToyScene then
                local tctx = visit.toyCtx
                if not tctx then
                    tctx = { reactionPriority = visit.REACTION_PRIORITY }
                    visit.toyCtx = tctx
                end
                tctx.va = va
                tctx.screen = screen
                tctx.sharedPropTex = visit.sharedPropTex
                tctx.fx1Tex = visit.fx1Tex
                tctx.fx2Tex = visit.fx2Tex
                hostExtraX, hostExtraY, visExtraX, visExtraY = ns.Toys.StepVisitToyScene(
                    me, midDur, cameo, activePet, animator, vAnim, tctx
                )
            elseif isSharedPropScene then
                if not va.sceneStarted then
                    va.sceneStarted = true
                    if animator then animator:TriggerReaction(cameo.hostReaction or "eat", midDur, visit.REACTION_PRIORITY) end
                    vAnim:TriggerReaction(cameo.visitorReaction or "eat", midDur, visit.REACTION_PRIORITY)
                    if ns.Sound then
                        if scene == "campfire" and ns.Sound.Play then
                            ns.Sound.Play("campfire", { paired = true, cooldownKey = "playdate_campfire", cooldownSec = 8 })
                        elseif scene == "snack" and ns.Sound.PlayVoice then
                            ns.Sound.PlayVoice("eat", { pet = activePet, paired = true, cooldownKey = "playdate_snack_host", cooldownSec = 6 })
                        end
                    end
                elseif scene == "snack" and not va.midVoicePlayed and me >= 1.4 then
                    va.midVoicePlayed = true
                    if ns.Sound and ns.Sound.PlayVoice then
                        local visitorPet = --[[@as AzerotchiPet]] {
                            species = cameo.unknownSpecies and "gryphon" or cameo.species,
                            stage = cameo.stage or "adult",
                        }
                        ns.Sound.PlayVoice("eat", { pet = visitorPet, paired = true, cooldownKey = "playdate_snack_vis", cooldownSec = 6 })
                    end
                end
                if visit.sharedPropTex then
                    local propId = (scene == "campfire") and "campfire" or "food_bowl"
                    local pTex, pu1, pu2, pv1, pv2, pFilter = ns.Assets.GetOverlayTexCoords(propId, false)
                    if pTex then
                        visit.sharedPropTex:SetTexture(pTex, "CLAMP", "CLAMP", pFilter or "LINEAR")
                        visit.sharedPropTex:SetTexCoord(pu1, pu2, pv1, pv2)
                    end
                    local pSz = (scene == "campfire") and 30 or 26
                    local pY = (scene == "campfire") and -12 or -16
                    visit.sharedPropTex:SetSize(pSz, pSz)
                    visit.sharedPropTex:ClearAllPoints()
                    visit.sharedPropTex:SetPoint("CENTER", screen, "CENTER", 0, pY)
                    visit.sharedPropTex:Show()
                end
            else
                if not va.sceneStarted then
                    va.sceneStarted = true
                    if animator then animator:TriggerReaction(cameo.hostReaction or "wave", midDur, visit.REACTION_PRIORITY) end
                    vAnim:TriggerReaction(cameo.visitorReaction or "wave", midDur, visit.REACTION_PRIORITY)
                end
            end
        else
            local k = math.max(0, math.min(1, (e - midEnd) / tr))
            hostX = baseHostX * (1 - k)
            visitorX = baseVisitorX
            visAlpha = 1.0 - (0.90 * k)
            if not va.exitStarted then
                va.exitStarted = true
                if ns.Sound and ns.Sound.Play then
                    ns.Sound.Play("portal_in", { paired = true, cooldownKey = "portal_in" })
                end
                vAnim:ClearReaction()
                vAnim:SetFacing(-1)
                vAnim:InvalidateTextureCache()
                if animator and animator:GetCurrentReactionId() == cameo.hostReaction then
                    animator:ClearReaction()
                end
            end
            local pSz = (k < 0.35) and (44 + (54 - 44) * (k / 0.35)) or (54 - (54 - 18) * ((k - 0.35) / 0.65))
            visit.showPortal(e, visitorX, 4, pSz, math.max(0.25, 0.95 * (1 - k * 0.6)))
        end
    end

    vAnim:Advance(dt or 0)
    local vCurId = vAnim:GetCurrentReactionId()
    local vDef = ns.Assets.REACTIONS[vCurId]
    local visBaseX = visitorX + visExtraX - ((isSharedPropScene and vDef and vDef.petOffsetX) or 0)
    local visSnap = vAnim:ApplyToTextures(
        visit.petTex,
        nil,
        screen,
        visBaseX,
        4 + visExtraY,
        visitorX + 14,
        24,
        22,
        visit.cosmeticTex,
        56
    )
    if isSharedPropScene and visSnap and (visSnap.reactionId == "eat" or visSnap.reactionId == "campfire") then
        -- Animator forces work_side/sit_side to face right; mirror the visitor toward the shared prop.
        visit.petTex:SetTexCoord(visSnap.u2, visSnap.u1, visSnap.v1, visSnap.v2)
        if visit.cosmeticTex and visSnap.cosmeticTexture then
            visit.cosmeticTex:SetTexCoord(visSnap.cu2, visSnap.cu1, visSnap.cv1, visSnap.cv2)
            local mirrorOffsetX = visSnap.offsetX - ns.Paperdoll.Project(visSnap.cosmeticX, 56)
            local cosY = 4 + visExtraY + visSnap.offsetY + ns.Paperdoll.Project(visSnap.cosmeticY, 56)
            visit.cosmeticTex:ClearAllPoints()
            visit.cosmeticTex:SetPoint("CENTER", screen, "CENTER", visBaseX + mirrorOffsetX, cosY)
        end
    end
    visit.petTex:Show()
    if visit.petTex.SetAlpha then visit.petTex:SetAlpha(visAlpha) end
    if visit.cosmeticTex and visit.cosmeticTex.SetAlpha then visit.cosmeticTex:SetAlpha(visAlpha) end
    if va.visitorSparHelm and ns.Toys and ns.Toys.ApplyVisitSparringHelms then
        ns.Toys.ApplyVisitSparringHelms(
            va, screen, nil, nil, nil, 0, 0,
            visit.cosmeticTex, vAnim, visSnap, visBaseX, 4 + visExtraY, visAlpha
        )
    end

    local hCurId = animator and animator:GetCurrentReactionId() or nil
    local hDef = hCurId and ns.Assets.REACTIONS[hCurId] or nil
    local hostBaseX = hostX + hostExtraX - ((isSharedPropScene and hDef and hDef.petOffsetX) or 0)
    return hostBaseX, 4 + hostExtraY, true
end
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
    ---@type { kind: "hatch"|"evolve", petId: string, species: AzerotchiSpeciesId, eggSpecies: AzerotchiEggChoice, elapsed: number, revealed: boolean, crackTick1: boolean, crackTick2: boolean, evolveSoundPlayed: boolean, voicePlayed: boolean }?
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

    -- Start the seamless 5s evolution track at Beat 1 so its 1.5s swell peaks right at Beat 2 reveal (#511).
    if cs.kind == "evolve" and (not cs.evolveSoundPlayed) and e >= 0.02 then
        cs.evolveSoundPlayed = true
        if ns.Sound then
            ns.Sound.PlayReaction("evolve", { milestone = true })
        end
    end

    -- Process the one-shot reveal threshold before selecting the render beat so frame hitches
    -- jumping across Beat 2 still perform the stage reveal, invalidate cached textures, and play fanfare.
    local revealAt = ceremony.BEAT1_END + (ceremony.BEAT2_END - ceremony.BEAT1_END) * 0.25
    if (not cs.revealed) and e >= revealAt then
        cs.revealed = true
        animator:InvalidateTextureCache()
        animator:SyncFromPet(activePet)
        animator:TriggerReaction(cs.kind, 3.0, 65)
        if ns.Sound and not (cs.kind == "evolve" and cs.evolveSoundPlayed) then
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
                if ns.Sound then ns.Sound.Play("egg_crack", { manual = true }) end
            elseif not cs.crackTick2 and e >= 0.90 then
                cs.crackTick2 = true
                if ns.Sound then ns.Sound.Play("egg_crack", { manual = true }) end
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
        if ShellUI.Refresh then
            ShellUI.Refresh()
        end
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

---@param owner any
---@param anchorFrame? any
local function beginShellTooltip(owner, anchorFrame)
    if not GameTooltip or not owner then
        return false
    end
    if GameTooltip.ClearAllPoints and GameTooltip.SetPoint and anchorFrame then
        GameTooltip:SetOwner(owner, "ANCHOR_NONE")
    else
        GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    end
    return true
end

---@param anchorFrame any
local function finishShellTooltip(anchorFrame)
    if not GameTooltip then
        return
    end
    GameTooltip:Show()
    if not anchorFrame or not GameTooltip.ClearAllPoints or not GameTooltip.SetPoint then
        return
    end

    local EDGE_PAD = 12
    local GAP = 4
    local DEFAULT_W = 260
    local DEFAULT_H = 160
    local SHELL_BOTTOM_PAD = 14
    local SHELL_SIDE_PAD = 36

    local uiW = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 0
    local uiH = (UIParent and UIParent.GetHeight and UIParent:GetHeight()) or 0
    local uiScale = (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
    if type(uiScale) ~= "number" or uiScale <= 0 then
        uiScale = 1
    end

    local left = anchorFrame.GetLeft and anchorFrame:GetLeft() or nil
    local right = anchorFrame.GetRight and anchorFrame:GetRight() or nil
    local top = anchorFrame.GetTop and anchorFrame:GetTop() or nil
    local bottom = anchorFrame.GetBottom and anchorFrame:GetBottom() or nil

    if not (left and right and top and bottom and uiW > 0 and uiH > 0) then
        GameTooltip:ClearAllPoints()
        GameTooltip:SetPoint("BOTTOM", anchorFrame, "TOP", 0, GAP)
        return
    end

    local frameScale = (anchorFrame.GetEffectiveScale and anchorFrame:GetEffectiveScale()) or uiScale
    if type(frameScale) ~= "number" or frameScale <= 0 then
        frameScale = uiScale
    end
    local scaleRatio = frameScale / uiScale

    local tipScale = (GameTooltip.GetEffectiveScale and GameTooltip:GetEffectiveScale()) or uiScale
    if type(tipScale) ~= "number" or tipScale <= 0 then
        tipScale = uiScale
    end
    local tipScaleRatio = tipScale / uiScale

    local leftX = left * scaleRatio
    local rightX = right * scaleRatio
    local topY = top * scaleRatio
    local bottomY = bottom * scaleRatio

    local isShell = (anchorFrame == shellFrame)
    local bottomPad = isShell and (SHELL_BOTTOM_PAD * scaleRatio) or 0
    local sidePad = isShell and (SHELL_SIDE_PAD * scaleRatio) or 0

    local rawTipW = (GameTooltip.GetWidth and GameTooltip:GetWidth()) or 0
    local rawTipH = (GameTooltip.GetHeight and GameTooltip:GetHeight()) or 0
    local tipW = ((type(rawTipW) == "number" and rawTipW > 0) and rawTipW or DEFAULT_W) * tipScaleRatio
    local tipH = ((type(rawTipH) == "number" and rawTipH > 0) and rawTipH or DEFAULT_H) * tipScaleRatio

    local spaceAbove = uiH - topY
    local spaceBelow = bottomY + bottomPad
    local neededH = tipH + GAP + EDGE_PAD

    local function clampHorizontalOffset()
        local centerX = (leftX + rightX) * 0.5
        local halfW = tipW * 0.5
        local xOff = 0
        if centerX + halfW > uiW - EDGE_PAD then
            xOff = (uiW - EDGE_PAD) - (centerX + halfW)
        elseif centerX - halfW < EDGE_PAD then
            xOff = EDGE_PAD - (centerX - halfW)
        end
        return math.floor((xOff / tipScaleRatio) + 0.5)
    end

    local function clampVerticalOffset()
        local centerY = (topY + bottomY) * 0.5
        local halfH = tipH * 0.5
        local yOff = 0
        if centerY + halfH > uiH - EDGE_PAD then
            yOff = (uiH - EDGE_PAD) - (centerY + halfH)
        elseif centerY - halfH < EDGE_PAD then
            yOff = EDGE_PAD - (centerY - halfH)
        end
        return math.floor((yOff / tipScaleRatio) + 0.5)
    end

    GameTooltip:ClearAllPoints()
    if spaceAbove >= neededH then
        GameTooltip:SetPoint("BOTTOM", anchorFrame, "TOP", clampHorizontalOffset(), math.floor((GAP / tipScaleRatio) + 0.5))
    elseif spaceBelow >= neededH then
        local yOff = (bottomPad - GAP) / tipScaleRatio
        GameTooltip:SetPoint("TOP", anchorFrame, "BOTTOM", clampHorizontalOffset(), math.floor(yOff + 0.5))
    else
        local spaceLeft = leftX + sidePad
        local spaceRight = uiW - (rightX - sidePad)
        local neededW = tipW + GAP + EDGE_PAD
        if spaceLeft >= neededW and (spaceLeft >= spaceRight or spaceRight < neededW) then
            local xOff = (sidePad - GAP) / tipScaleRatio
            GameTooltip:SetPoint("RIGHT", anchorFrame, "LEFT", math.floor(xOff + 0.5), clampVerticalOffset())
        elseif spaceRight >= neededW then
            local xOff = (-sidePad + GAP) / tipScaleRatio
            GameTooltip:SetPoint("LEFT", anchorFrame, "RIGHT", math.floor(xOff + 0.5), clampVerticalOffset())
        else
            -- Neither vertical nor horizontal side has enough room to clear the frame:
            -- clamp explicitly inside UIParent bounds on the side with more space so text is never clipped.
            local maxX = math.max(EDGE_PAD, uiW - tipW - EDGE_PAD)
            local maxY = math.max(EDGE_PAD, uiH - tipH - EDGE_PAD)
            local targetX = (spaceLeft >= spaceRight) and EDGE_PAD or maxX
            local desiredY = ((topY + bottomY) * 0.5) - (tipH * 0.5)
            local targetY = math.min(maxY, math.max(EDGE_PAD, desiredY))
            GameTooltip:SetPoint(
                "BOTTOMLEFT",
                UIParent,
                "BOTTOMLEFT",
                math.floor((targetX / tipScaleRatio) + 0.5),
                math.floor((targetY / tipScaleRatio) + 0.5)
            )
        end
    end
end

---@param frame any
---@param title string
---@param lines string[]
local function bindTooltip(frame, title, lines)
    if not frame or not frame.SetScript then
        return
    end
    frame:SetScript("OnEnter", function(self)
        if not beginShellTooltip(self, self) then
            return
        end
        GameTooltip:SetText(title, 1, 0.88, 0.45)
        for i = 1, #lines do
            GameTooltip:AddLine(lines[i], 0.9, 0.93, 0.98, true)
        end
        finishShellTooltip(self)
    end)
    frame:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

---@param owner any
local function showJewelTooltip(owner)
    local anchor = shellFrame or owner
    if not beginShellTooltip(owner, anchor) then
        return
    end
    local pet = ns.Store.GetActivePet()
    if not pet then
        GameTooltip:SetText("Azerotchi", 1, 0.88, 0.45)
        GameTooltip:AddLine("No active companion.", 0.9, 0.93, 0.98, true)
        finishShellTooltip(anchor)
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
    finishShellTooltip(anchor)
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

local DISABLED_TOOLTIPS = {
    [DISABLED_REASON.EGG]      = { "Egg Stage", "Keep adventuring (or cozy up by a campfire) to help %s hatch." },
    [DISABLED_REASON.ROAMING]  = { "Out Roaming", "Right-click %s to call them home for shell care." },
    [DISABLED_REASON.DEAD]     = { "Spirit Form", "%s waits quietly while you're a spirit." },
    [DISABLED_REASON.COMBAT]   = { "In Combat", "%s is peeking nervously from behind the glass!" },
    [DISABLED_REASON.FLIGHT]   = { "In Flight", "%s is holding on tight up in the clouds!" },
    [DISABLED_REASON.BOAT]     = { "At Sea", "%s is busy watching the waves go by." },
    [DISABLED_REASON.SWIMMING] = { "Swimming", "%s is paddling along — no snacks underwater!" },
    [DISABLED_REASON.FALLING]  = { "Falling", "%s is flailing wildly — hang on!" },
    [DISABLED_REASON.TELEPORT] = { "Teleporting", "%s is swirling through the Twisting Nether!" },
    [DISABLED_REASON.CEREMONY] = { "Busy", "%s is having a big moment right now!" },
}

---@param pet? AzerotchiPet
---@return AzerotchiCareDisabledReasonConst?
local function resolveCareDisabledReason(pet)
    if not pet then
        return nil
    end
    if pet.stage == STAGE.EGG then
        return DISABLED_REASON.EGG
    end
    local isRoaming = roamHidden or (ns.RoamUI and ns.RoamUI.IsUncontained and ns.RoamUI.IsUncontained()) or false
    if isRoaming then
        return DISABLED_REASON.ROAMING
    end
    if ceremony.state ~= nil then
        return DISABLED_REASON.CEREMONY
    end
    local hookReason = ns.Hooks and ns.Hooks.GetCareDisabledReason and ns.Hooks.GetCareDisabledReason() or nil
    if hookReason then
        return hookReason
    end
    return nil
end

---@param btn any
local function showCareButtonTooltip(btn)
    local anchor = shellFrame or btn
    if not beginShellTooltip(btn, anchor) then
        return
    end
    local pet = ns.Store.GetActivePet()
    local rawName = (pet and type(pet.name) == "string" and pet.name ~= "") and pet.name or nil
    local petName = rawName or "Your companion"
    if btn._disabled then
        local info = (btn._disabledReason and DISABLED_TOOLTIPS[btn._disabledReason])
            or DISABLED_TOOLTIPS[DISABLED_REASON.EGG]
        GameTooltip:SetText(info[1], 1, 0.88, 0.45)
        if info[2] then
            local subject = (btn._disabledReason == DISABLED_REASON.EGG) and (rawName or "your egg") or petName
            GameTooltip:AddLine(string.format(info[2], subject), 0.9, 0.93, 0.98, true)
        end
    else
        GameTooltip:SetText(btn._tooltipTitle or "", 1, 0.88, 0.45)
        GameTooltip:AddLine(btn._tooltipBody or "", 0.9, 0.93, 0.98, true)
        if pet then
            local now = ns.Store.Now()
            if ns.Sim.IsAnnoyed(pet, now) then
                local rem = math.max(1, math.ceil(ns.Sim.GetAnnoyedRemaining(pet, now)))
                GameTooltip:AddLine(string.format("%s needs a moment! (%ds)", petName, rem), 1.0, 0.55, 0.52, true)
            elseif btn._action == CARE.FEED then
                local cd = ns.Sim.GetFeedActionCooldown(pet, now)
                if cd > 0 then
                    GameTooltip:AddLine(string.format("Cooldown: %ds", math.max(1, math.ceil(cd))), 0.95, 0.78, 0.40, true)
                elseif ns.Sim.IsStuffed(pet) then
                    GameTooltip:AddLine(petName .. " is too full for another bite!", 0.95, 0.78, 0.40, true)
                end
            end
        end
    end
    finishShellTooltip(anchor)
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
    local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
    local rawName = (pet and type(pet.name) == "string" and pet.name ~= "") and pet.name or nil
    local petName = rawName or "Your companion"
    if ns.RoamUI.IsUncontained() then
        ns.RoamUI.Contain("manual")
        ns.Print("Called " .. petName .. " back into its shell.")
    else
        local ok, reason = ns.RoamUI.LetOut(true)
        if not ok then
            if reason == "contained_only" then
                ns.Print("Contained Mode Only is enabled in AddOn Settings.")
            elseif reason == "instance" then
                ns.Print(petName .. " is too nervous to leave its shell in a dungeon.")
            elseif reason == "combat" then
                ns.Print(petName .. " is too afraid to leave its shell during combat!")
            elseif reason == "dead" then
                ns.Print(petName .. " stays curled up in its shell while you are a spirit.")
            elseif reason == "cinematic" then
                ns.Print(petName .. " stays cozy inside its shell during cinematics.")
            elseif reason == "obstructed" then
                ns.Print(petName .. " couldn't find an open spot to perch — close a window and try again!")
            elseif reason == "egg" then
                ns.Print((rawName or "Your egg") .. " needs to hatch before it can roam outside!")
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
        local scale = (frame.GetScale and frame:GetScale()) or 1.0
        if type(scale) ~= "number" or scale <= 0 then
            scale = 1.0
        end
        local settings = ns.Store.GetSettings()
        settings.point = point
        settings.relPoint = relPoint
        settings.x = x * scale
        settings.y = y * scale
        settings.positionNormalized = true
    end
end

local function applySavedPosition(frame)
    local settings = ns.Store.GetSettings()
    frame:ClearAllPoints()
    if settings.point and settings.x and settings.y then
        if settings.positionNormalized ~= true then
            -- One-time migration for legacy raw frame offsets: badgeFrame was saved at 1.0,
            -- while shellFrame was saved in its scaled coordinate space.
            local legacyScale = (settings.minimized == true)
                and 1.0
                or ns.Sim.Clamp(settings.shellScale or 1.0, 0.6, 1.6)
            settings.x = settings.x * legacyScale
            settings.y = settings.y * legacyScale
            settings.positionNormalized = true
        end
        local scale = (frame.GetScale and frame:GetScale()) or 1.0
        if type(scale) ~= "number" or scale <= 0 then
            scale = 1.0
        end
        frame:SetPoint(settings.point, UIParent, settings.relPoint or settings.point, settings.x / scale, settings.y / scale)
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
    local anchor = shellFrame or owner
    if not beginShellTooltip(owner, anchor) then
        return
    end
    local pet = ns.Store.GetActivePet()
    if not pet then
        GameTooltip:SetText("Azerotchi", 1, 0.88, 0.45)
        GameTooltip:AddLine("No active companion. Left-click to adopt an egg.", 0.9, 0.93, 0.98, true)
        finishShellTooltip(anchor)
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
    finishShellTooltip(anchor)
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

    -- Secondary visiting companion slot & choreographed props for ambient shell visits (#436)
    visit.screen = screen
    visit.portalTex = screen:CreateTexture(nil, "ARTWORK", nil, -1)
    visit.portalTex:SetSize(52, 52)
    visit.portalTex:SetPoint("CENTER", screen, "CENTER", 26, 4)
    visit.portalTex:Hide()

    visit.petTex = screen:CreateTexture(nil, "ARTWORK", nil, 0)
    visit.petTex:SetSize(56, 56)
    visit.petTex:SetPoint("CENTER", screen, "CENTER", 26, 4)
    visit.petTex:Hide()

    visit.cosmeticTex = screen:CreateTexture(nil, "OVERLAY", nil, 0)
    visit.cosmeticTex:SetSize(24, 24)
    visit.cosmeticTex:SetPoint("CENTER", screen, "CENTER", 26, 4)
    visit.cosmeticTex:Hide()

    visit.overlayTex = screen:CreateTexture(nil, "OVERLAY", nil, 1)
    visit.overlayTex:SetSize(22, 22)
    visit.overlayTex:SetPoint("CENTER", screen, "CENTER", 26, 24)
    visit.overlayTex:Hide()

    visit.sharedPropTex = screen:CreateTexture(nil, "ARTWORK", nil, 1)
    visit.sharedPropTex:SetSize(30, 30)
    visit.sharedPropTex:SetPoint("CENTER", screen, "CENTER", 0, -12)
    visit.sharedPropTex:Hide()

    visit.fx1Tex = screen:CreateTexture(nil, "OVERLAY", nil, 2)
    visit.fx1Tex:SetSize(18, 18)
    visit.fx1Tex:SetPoint("CENTER", screen, "CENTER", 0, 12)
    visit.fx1Tex:Hide()

    visit.fx2Tex = screen:CreateTexture(nil, "OVERLAY", nil, 2)
    visit.fx2Tex:SetSize(16, 16)
    visit.fx2Tex:SetPoint("CENTER", screen, "CENTER", 0, 18)
    visit.fx2Tex:Hide()

    visit.soloCtx = {
        screen = screen,
        petTex = petTex,
        cosmeticTex = cosmeticTex,
        overlayTex = overlayTex,
        propTex = visit.sharedPropTex,
        fx1Tex = visit.fx1Tex,
        fx2Tex = visit.fx2Tex,
    }

    visit.discoCordTex = screen:CreateTexture(nil, "OVERLAY", nil, 2)
    visit.discoCordTex:SetSize(2, 10)
    visit.discoCordTex:SetPoint("TOP", screen, "TOP", 0, 0)
    visit.discoCordTex:SetColorTexture(0.82, 0.66, 0.30, 0.90)
    visit.discoCordTex:Hide()

    visit.discoBallTex = screen:CreateTexture(nil, "OVERLAY", nil, 3)
    visit.discoBallTex:SetSize(26, 26)
    visit.discoBallTex:SetPoint("CENTER", screen, "TOP", 0, -20)
    visit.discoBallTex:Hide()

    local fleckDefs = {
        { kind = "note",    overlayId = "music",   size = 18, flipX = false, r = 1.00, g = 0.96, b = 0.80, bx = -38, by = 4,  phase = 0.00, spdX = 1.8, spdY = 0.56 },
        { kind = "note",    overlayId = "music",   size = 17, flipX = true,  r = 0.68, g = 0.98, b = 1.00, bx = -16, by = 8,  phase = 0.48, spdX = 2.1, spdY = 0.50 },
        { kind = "note",    overlayId = "music",   size = 18, flipX = false, r = 1.00, g = 0.74, b = 0.90, bx = 16,  by = 6,  phase = 0.24, spdX = 1.9, spdY = 0.54 },
        { kind = "note",    overlayId = "music",   size = 17, flipX = true,  r = 0.74, g = 1.00, b = 0.84, bx = 38,  by = 8,  phase = 0.73, spdX = 2.0, spdY = 0.52 },
        { kind = "sparkle", overlayId = "sparkle", size = 14, flipX = false, r = 0.86, g = 0.97, b = 1.00, bx = -16, by = 27, phase = 0.40, spdX = 2.2, spdY = 6.20 },
        { kind = "sparkle", overlayId = "sparkle", size = 13, flipX = true,  r = 1.00, g = 0.96, b = 0.78, bx = 16,  by = 24, phase = 2.50, spdX = 2.4, spdY = 5.80 },
    }
    visit.discoFlecks = {}
    local discoFleckTexList = {}
    for i = 1, #fleckDefs do
        local fd = fleckDefs[i]
        local flTex = screen:CreateTexture(nil, "OVERLAY", nil, 2)
        flTex:SetSize(fd.size, fd.size)
        local oTex, ou1, ou2, ov1, ov2, oFilter = ns.Assets.GetOverlayTexCoords(fd.overlayId, fd.flipX)
        if oTex then
            flTex:SetTexture(oTex, "CLAMP", "CLAMP", oFilter or "LINEAR")
            flTex:SetTexCoord(ou1, ou2, ov1, ov2)
        end
        if flTex.SetVertexColor then
            flTex:SetVertexColor(fd.r, fd.g, fd.b, 1)
        end
        flTex:Hide()
        visit.discoFlecks[i] = {
            tex = flTex,
            kind = fd.kind,
            overlayId = fd.overlayId,
            size = fd.size,
            flipX = fd.flipX,
            r = fd.r,
            g = fd.g,
            b = fd.b,
            bx = fd.bx,
            by = fd.by,
            phase = fd.phase,
            spdX = fd.spdX,
            spdY = fd.spdY,
        }
        discoFleckTexList[i] = flTex
    end

    visit.hostBubbleBg = screen:CreateTexture(nil, "OVERLAY", nil, 3)
    visit.hostBubbleBg:SetSize(32, 30)
    visit.hostBubbleBg:SetPoint("CENTER", screen, "CENTER", -24, 34)
    visit.hostBubbleBg:Hide()

    visit.hostBubbleIcon = screen:CreateTexture(nil, "OVERLAY", nil, 4)
    visit.hostBubbleIcon:SetSize(15, 15)
    visit.hostBubbleIcon:SetPoint("CENTER", screen, "CENTER", -24, 36)
    visit.hostBubbleIcon:Hide()

    visit.visitorBubbleBg = screen:CreateTexture(nil, "OVERLAY", nil, 3)
    visit.visitorBubbleBg:SetSize(32, 30)
    visit.visitorBubbleBg:SetPoint("CENTER", screen, "CENTER", 24, 34)
    visit.visitorBubbleBg:Hide()

    visit.visitorBubbleIcon = screen:CreateTexture(nil, "OVERLAY", nil, 4)
    visit.visitorBubbleIcon:SetSize(15, 15)
    visit.visitorBubbleIcon:SetPoint("CENTER", screen, "CENTER", 24, 36)
    visit.visitorBubbleIcon:Hide()

    local hitBtn = CreateFrame("Button", nil, screen)
    hitBtn:SetSize(56, 56)
    hitBtn:SetPoint("CENTER", screen, "CENTER", 26, 4)
    if hitBtn.RegisterForClicks then
        hitBtn:RegisterForClicks("RightButtonUp")
    end
    hitBtn:SetScript("OnEnter", function(self)
        if not visit.active then
            return
        end
        local anchor = shellFrame or self
        if not beginShellTooltip(self, anchor) then
            return
        end
        local cameo = visit.active.cameo
        local stageText = (cameo.stage == STAGE.BABY and "Baby") or "Adult"
        local spInfo = (not cameo.unknownSpecies and cameo.species ~= "mystery" and ns.Species and ns.Species.Get)
            and ns.Species.Get(cameo.species)
            or nil
        local spLabel = (spInfo and spInfo.name) or "Mystery Companion"
        GameTooltip:SetText(cameo.petName, 1, 0.88, 0.45)
        GameTooltip:AddLine(cameo.ownerName .. "'s " .. stageText .. " " .. spLabel, 0.9, 0.93, 0.98, true)
        GameTooltip:AddLine("Right-click to send home", 0.58, 0.86, 0.62, true)
        finishShellTooltip(anchor)
    end)
    hitBtn:SetScript("OnLeave", function(self)
        if GameTooltip and (not GameTooltip.IsOwned or GameTooltip:IsOwned(self)) then
            GameTooltip:Hide()
        end
    end)
    hitBtn:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            if GameTooltip and (not GameTooltip.IsOwned or GameTooltip:IsOwned(self)) then
                GameTooltip:Hide()
            end
            if ns.Playdate and ns.Playdate.SendVisitorHome then
                ns.Playdate.SendVisitorHome()
            end
        end
    end)
    hitBtn:Hide()
    visit.hitBtn = hitBtn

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
    f._visitorPortalTex = visit.portalTex
    f._visitorPetTex = visit.petTex
    f._visitorCosmeticTex = visit.cosmeticTex
    f._visitorOverlayTex = visit.overlayTex
    f._visitorHitBtn = visit.hitBtn
    f._hostBubbleBgTex = visit.hostBubbleBg
    f._hostBubbleIconTex = visit.hostBubbleIcon
    f._visitorBubbleBgTex = visit.visitorBubbleBg
    f._visitorBubbleIconTex = visit.visitorBubbleIcon
    f._sharedPropTex = visit.sharedPropTex
    f._toyPropTex = visit.sharedPropTex
    f._toyFx1Tex = visit.fx1Tex
    f._toyFx2Tex = visit.fx2Tex
    f._discoCordTex = visit.discoCordTex
    f._discoBallTex = visit.discoBallTex
    f._discoFlecks = discoFleckTexList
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
        local isSparklerToy = (visit.soloSession and visit.soloSession.toyId == "arcane_sparkler")
            or (visit.active and visit.active.cameo and visit.active.cameo.scene == "toy" and visit.active.cameo.toyId == "arcane_sparkler")
        local isFestive = isSparklerToy
            or (reactionId == "level_up" or reactionId == "dungeon_clear" or reactionId == "boss_kill" or reactionId == "quest_complete" or reactionId == "hatch" or reactionId == "evolve")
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
    local lastLongBuffState = nil
    -- Live animation stepper (advances animator even while roaming so timed reactions expire instead of freezing)
    f:SetScript("OnUpdate", function(_, dt)
        if not animator then
            return
        end
        local prevReaction = animator.activeReaction
        animator:Advance(dt)
        local reactionChanged = (animator.activeReaction ~= prevReaction)
        if reactionChanged then
            local curDisabled = resolveCareDisabledReason(ns.Store.GetActivePet())
            if curDisabled ~= lastCareDisabledReason then
                ShellUI.Refresh()
            end
        end
        statusRefreshAccum = statusRefreshAccum + (dt or 0)
        if statusRefreshAccum >= 1.0 then
            statusRefreshAccum = 0
            local active = ns.Store.GetActivePet()
            local now = ns.Store.Now()
            local hasShortThrottle = active ~= nil
                and (ns.Sim.IsAnnoyed(active, now) or ns.Sim.GetFeedActionCooldown(active, now) > 0)
            local longBuffState = 0
            if active then
                if ns.Sim.IsIncubating(active, now) then longBuffState = longBuffState + 1 end
                if ns.Sim.IsCampfireRested(active, now) then longBuffState = longBuffState + 2 end
            end
            local longBuffChanged = (lastLongBuffState ~= nil and longBuffState ~= lastLongBuffState)
            lastLongBuffState = longBuffState
            local disabledChanged = (resolveCareDisabledReason(active) ~= lastCareDisabledReason)
            if hasShortThrottle or hadCareThrottle or longBuffChanged or disabledChanged then
                hadCareThrottle = hasShortThrottle
                ShellUI.Refresh()
            end
            if ns.Playdate and ns.Playdate.Tick then
                ns.Playdate.Tick(1.0, now)
            end
            if not roamHidden and ns.Toys and ns.Toys.Tick then
                ns.Toys.Tick(1.0, now)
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
            if visit.active then
                if ns.Playdate and ns.Playdate.CancelActiveCameo then
                    ns.Playdate.CancelActiveCameo()
                else
                    ShellUI.StopVisitorCameo()
                end
            end
            if visit.soloSession then
                if ns.Toys and ns.Toys.CancelSoloPlay then
                    ns.Toys.CancelSoloPlay()
                else
                    ShellUI.StopSoloToyPlay()
                end
            end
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
            local hostY = 4
            local suppressHostOverlay = false
            local handledCeremony, ceremonySnap = ceremony.step(dt or 0, activePet, screen)
            if handledCeremony then
                snap = ceremonySnap
            elseif visit.soloSession and ns.Toys and ns.Toys.StepSoloShell and visit.soloCtx then
                local handledSolo = ns.Toys.StepSoloShell(dt or 0, activePet, animator, visit.soloCtx)
                if handledSolo then
                    snap = animator:GetRenderSnapshot()
                else
                    snap = animator:ApplyToTextures(petTex, overlayTex, screen, 0, 4, 38, 26, 26, cosmeticTex)
                end
            else
                if visit.active then
                    hostX, hostY, suppressHostOverlay = visit.step(dt or 0, activePet)
                end
                if not roamHidden then
                    ---@type any
                    local hostOv = nil
                    if not suppressHostOverlay then
                        hostOv = overlayTex
                    end
                    snap = animator:ApplyToTextures(petTex, hostOv, screen, hostX, hostY, hostX + 38, 26, 26, cosmeticTex)
                    if visit.active and visit.active.hostSparHelm and ns.Toys and ns.Toys.ApplyVisitSparringHelms then
                        ns.Toys.ApplyVisitSparringHelms(
                            visit.active, screen, cosmeticTex, animator, snap, hostX, hostY,
                            nil, visit.animator, nil, 0, 0, 1
                        )
                    end
                else
                    stepTumbleweed(dt)
                end
            end
        elseif shellPortal then
            if tumbleweedTex then tumbleweedTex:Hide() end
        else
            stepTumbleweed(dt)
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
        if visit.soloSession and ns.Toys and ns.Toys.CancelSoloPlay then
            ns.Toys.CancelSoloPlay()
        end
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
        applySavedPosition(shellFrame)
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
    if shellFrame and petTex and not roamHidden
        and not ceremony.state and not visit.soloSession and not visit.active
    then
        snap = animator:ApplyToTextures(petTex, overlayTex, visit.screen, 0, 4, 38, 26, 26, cosmeticTex)
    end
    syncDisplayedBackdrop(snap)
    if shellFrame then
        local curDisabled = resolveCareDisabledReason(ns.Store.GetActivePet())
        if curDisabled ~= lastCareDisabledReason then
            ShellUI.Refresh()
        end
    end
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
    if visit.soloSession and ns.Toys and ns.Toys.CancelSoloPlay then
        ns.Toys.CancelSoloPlay()
    end
    ShellUI.ApplyCombatState()
    ShellUI.Refresh()
end

function ShellUI.OnCombatEnd()
    inCombatState = false
    ShellUI.ApplyCombatState()
    ShellUI.Refresh()
end

---@param minimized boolean
function ShellUI.SetMinimized(minimized)
    local settings = ns.Store.GetSettings()
    settings.minimized = minimized == true
    if settings.minimized then
        ceremony.cancel(true)
        if visit.soloSession and ns.Toys and ns.Toys.CancelSoloPlay then
            ns.Toys.CancelSoloPlay()
        end
        if visit.active then
            if ns.Playdate and ns.Playdate.CancelActiveCameo then
                ns.Playdate.CancelActiveCameo()
            else
                ShellUI.StopVisitorCameo()
            end
        end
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
    if visit.soloSession and ns.Toys and ns.Toys.CancelSoloPlay then
        ns.Toys.CancelSoloPlay()
    end
    if visit.active then
        if ns.Playdate and ns.Playdate.CancelActiveCameo then
            ns.Playdate.CancelActiveCameo()
        else
            ShellUI.StopVisitorCameo()
        end
    end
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
    if visit.soloSession and ns.Toys and ns.Toys.CancelSoloPlay then
        ns.Toys.CancelSoloPlay()
    end
    if visit.active then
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
        evolveSoundPlayed = false,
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
    ShellUI.Refresh()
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
        if visit.soloSession and ns.Toys and ns.Toys.CancelSoloPlay then
            ns.Toys.CancelSoloPlay()
        end
    end
    if roamHidden and visit.active then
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
        lastCareDisabledReason = nil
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
            if not roamHidden and not visit.soloSession and not visit.active then
                local snap = animator:ApplyToTextures(petTex, overlayTex, nil, 0, 4, 38, 26, nil, cosmeticTex)
                syncDisplayedBackdrop(snap)
            elseif roamHidden then
                syncDisplayedBackdrop(nil)
            end
        end
    else
        renderedPetId = pet.id
    end

    local now = ns.Store.Now()
    local disabledReason = resolveCareDisabledReason(pet)
    local isCareDisabled = (disabledReason ~= nil)
    lastCareDisabledReason = disabledReason
    local isIncubating = ns.Sim.IsIncubating(pet, now)
    local isAnnoyed = ns.Sim.IsAnnoyed(pet, now)
    local feedBlocked = (not isCareDisabled) and (isAnnoyed or ns.Sim.GetFeedActionCooldown(pet, now) > 0 or ns.Sim.IsStuffed(pet))

    for i = 1, #careButtons do
        local btn = careButtons[i]
        btn._disabled = isCareDisabled
        btn._disabledReason = disabledReason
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

---@return boolean
function ShellUI.CanHostVisit()
    if not shellFrame or userHidden or inCombatState then
        return false
    end
    if type(shellFrame.IsShown) == "function" and not shellFrame:IsShown() then
        return false
    end
    if type(shellFrame.IsVisible) == "function" and not shellFrame:IsVisible() then
        return false
    end
    local settings = ns.Store and ns.Store.GetSettings and ns.Store.GetSettings() or nil
    if settings and settings.minimized == true then
        return false
    end
    if ShellUI.IsPowerOnActive() or ShellUI.IsCeremonyActive() then
        return false
    end
    if ns.Hooks and ns.Hooks.IsDead and ns.Hooks.IsDead() == true then
        return false
    end
    return true
end

---@param cameo AzerotchiPlaydateCameo
function ShellUI.StartVisitorCameo(cameo)
    if not shellFrame or type(cameo) ~= "table" then
        return
    end
    ShellUI.StopSoloToyPlay()
    visit.hideProps()
    visit.animator = ns.Animator.Create({
        species = cameo.species,
        stage = cameo.stage,
        facing = -1,
    })
    visit.animator.useCosmeticOverride = true
    visit.animator.equippedCosmetic = cameo.cosmetic
    visit.active = {
        cameo = cameo,
        elapsed = 0,
        sceneStarted = false,
        exitStarted = false,
        dismissing = false,
        dismissElapsed = 0,
        lastBeatIdx = 0,
        rpsPhase = 0,
        bothReplyPlayed = false,
        midVoicePlayed = false,
        rpsReveal1Played = false,
        rpsReveal2Played = false,
        rpsReplyPlayed = false,
    }
    local baseVisitorX = (cameo.scene == "snack" or cameo.scene == "campfire" or cameo.scene == "toy") and 28 or 26
    visit.showPortal(0, baseVisitorX, 4, 18, 0.95)
    if visit.petTex then
        if visit.petTex.SetAlpha then visit.petTex:SetAlpha(0.15) end
        visit.petTex:Show()
    end
    if visit.hitBtn and visit.screen then
        visit.hitBtn:ClearAllPoints()
        visit.hitBtn:SetPoint("CENTER", visit.screen, "CENTER", baseVisitorX, 4)
        visit.hitBtn:Show()
    end
end

function ShellUI.DismissVisitorCameo()
    local va = visit.active
    if not va or va.dismissing then
        return
    end
    va.dismissing = true
    va.dismissElapsed = 0
    visit.hideProps()
    if visit.hitBtn then
        visit.hitBtn:Hide()
    end
    if visit.animator then
        visit.animator:ClearReaction()
        visit.animator:SetFacing(-1)
        visit.animator:TriggerReaction("wave", visit.DISMISS_WAVE_SECONDS, 40)
    end
    if animator then
        if animator:GetCurrentReactionId() == va.cameo.hostReaction then
            animator:ClearReaction()
        end
        animator:SetFacing(1)
    end
end

function ShellUI.StopVisitorCameo()
    visit.active = nil
    visit.animator = nil
    visit.hideProps()
    if visit.hitBtn then
        visit.hitBtn:Hide()
    end
    if visit.petTex then
        visit.petTex:Hide()
        if visit.petTex.SetAlpha then visit.petTex:SetAlpha(1) end
    end
    if visit.cosmeticTex then
        visit.cosmeticTex:Hide()
        if visit.cosmeticTex.SetAlpha then visit.cosmeticTex:SetAlpha(1) end
    end
    if visit.overlayTex then
        visit.overlayTex:Hide()
    end
    if animator then
        animator:InvalidateTextureCache()
    end
end

---@return boolean
function ShellUI.IsVisitorCameoActive()
    return visit.active ~= nil
end

---@param session AzerotchiSoloToySession
function ShellUI.StartSoloToyPlay(session)
    if not shellFrame or type(session) ~= "table" or visit.active then
        return
    end
    visit.hideProps()
    visit.soloSession = session
end

function ShellUI.StopSoloToyPlay()
    local hadSolo = visit.soloSession ~= nil
    visit.soloSession = nil
    if not visit.active then
        visit.hideProps()
    end
    if hadSolo and animator then
        animator:SetFacing(1)
        local soloPrio = (ns.Toys and ns.Toys.SOLO_REACTION_PRIORITY) or 19
        if animator.activeReaction ~= nil and animator.reactionPriority == soloPrio then
            animator:ClearReaction()
        end
        animator:InvalidateTextureCache()
        local active = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
        if active then
            animator:SyncFromPet(active)
            if not roamHidden and petTex and visit.screen and not visit.active then
                animator:ApplyToTextures(petTex, overlayTex, visit.screen, 0, 4, 38, 26, 26, cosmeticTex)
            end
        end
    end
end

---@return boolean
function ShellUI.IsSoloToyActive()
    return visit.soloSession ~= nil
end
