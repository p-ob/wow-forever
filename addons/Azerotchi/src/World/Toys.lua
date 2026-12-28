---@type string, AzerotchiNS
local _, ns = ...

local C = ns.C
local EV = C.EVENT
local STAGE = C.STAGE
local LOG_CAT = C.LOG_CATEGORY
local STAT = C.STAT

---@type AzerotchiToysModule
---@diagnostic disable-next-line: missing-fields
local Toys = {}
ns.Toys = Toys

Toys.SOLO_MIN_INTERVAL_SECONDS = 165
Toys.SOLO_MAX_INTERVAL_SECONDS = 330
Toys.RETRY_DELAY_SECONDS = 30
Toys.POST_PLAY_COOLDOWN_SECONDS = 45
Toys.SOLO_DURATION_SECONDS = 6.4
Toys.TOY_MOOD_GAIN = 2
Toys.JOURNAL_DEDUPE_SECONDS = 900
Toys.SOLO_REACTION_PRIORITY = 19

local PI = math.pi
local SOLO_REACTION_PRIORITY = Toys.SOLO_REACTION_PRIORITY

---@type AzerotchiStarterCombatId[]
local COMBAT_HELM_IDS = {
    "gear_tank",
    "gear_healer",
    "gear_caster",
    "gear_hunter",
    "gear_dualwield",
    "gear_twohand",
}

---@type AzerotchiPaperdollPlacement
---@diagnostic disable-next-line: missing-fields
local helmPlacement = {}

local state = {
    initialized = false,
    ---@type AzerotchiSoloToySession?
    activeSession = nil,
    ---@type AzerotchiPet?
    activePet = nil,
    ---@type number?
    nextPlayAt = nil,
    ---@type number?
    lastPlayEndedAt = nil,
    ---@type AzerotchiToyId?
    lastSoloToyId = nil,
}

---@param seed? number
---@return fun(maxVal: integer): integer nextInt
---@return integer clampedSeed
local function makeSeededRng(seed)
    local raw = tonumber(seed)
    if not raw or raw ~= raw or raw == math.huge or raw == -math.huge then
        raw = 1
    end
    local s = math.floor(raw)
    if s < 1 then
        s = ((math.abs(s)) % 2147483646) + 1
    else
        s = ((s - 1) % 2147483646) + 1
    end
    local clamped = s
    ---@param maxVal integer
    ---@return integer
    local function nextInt(maxVal)
        s = (s * 16807) % 2147483647
        return (s % maxVal) + 1
    end
    return nextInt, clamped
end

---@return boolean
local function isCombatOrBusyWorld()
    if type(InCombatLockdown) == "function" and InCombatLockdown() == true then
        return true
    end
    if type(IsEncounterInProgress) == "function" and IsEncounterInProgress() == true then
        return true
    end
    if type(InCinematic) == "function" and InCinematic() == true then
        return true
    end
    if ns.Hooks then
        if ns.Hooks.IsInCombat and ns.Hooks.IsInCombat() then
            return true
        end
        if ns.Hooks.IsDead and ns.Hooks.IsDead() then
            return true
        end
    end
    if type(UnitIsDeadOrGhost) == "function" and UnitIsDeadOrGhost("player") == true then
        return true
    end
    return false
end

---@param toyId? any
---@return boolean
function Toys.IsValid(toyId)
    if POBCore and POBCore.Safe and POBCore.Safe.IsSecret(toyId) then
        return false
    end
    if type(toyId) ~= "string" or not ns.Assets or not ns.Assets.GetToyDef then
        return false
    end
    return ns.Assets.GetToyDef(toyId) ~= nil
end

---Returns the companion reaction played during a 2-companion `"toy"` visit for `toyId`.
---@param toyId? AzerotchiToyId
---@return AzerotchiReactionId
function Toys.GetVisitReaction(toyId)
    if toyId == "target_dummy" then
        return "toy_spar"
    elseif toyId == "arcane_sparkler" then
        return "dance"
    end
    return "happy"
end

---Resolves the combat helm cosmetic a companion should wear while sparring with the Mini Target Dummy.
---@param pet? AzerotchiPet
---@return AzerotchiCosmeticDef?
function Toys.ResolveCombatHelmCosmetic(pet)
    if not ns.Milestones then
        return nil
    end
    local choice = (ns.Store and ns.Store.GetEquippedCombatCosmetic) and ns.Store.GetEquippedCombatCosmetic(pet) or "auto"
    if choice ~= "auto" and choice ~= "none" then
        local explicit = ns.Milestones.GetCosmeticDef and ns.Milestones.GetCosmeticDef(choice) or nil
        if explicit and not explicit.shellFinishId then
            return explicit
        end
    end
    local loadout = (ns.Hooks and ns.Hooks.GetCombatLoadout and ns.Hooks.GetCombatLoadout())
        or (ns.Loadout and ns.Loadout.InspectPlayer and ns.Loadout.InspectPlayer())
        or "combat_twohand"
    local roleDef = ns.Milestones.GetCombatByReaction and ns.Milestones.GetCombatByReaction(loadout) or nil
    if roleDef then
        return roleDef
    end
    return ns.Milestones.GetCosmeticDef and ns.Milestones.GetCosmeticDef("gear_twohand") or nil
end

---Resolves a combat helm for a visiting peer during a 2-companion Mini Target Dummy sparring session.
---@param seed? number
---@param cosmeticId? string
---@return AzerotchiCosmeticDef?
function Toys.ResolveVisitorCombatHelm(seed, cosmeticId)
    if not ns.Milestones or not ns.Milestones.GetCosmeticDef then
        return nil
    end
    if type(cosmeticId) == "string" and cosmeticId ~= "" then
        local existing = ns.Milestones.GetCosmeticDef(cosmeticId)
        if existing and (existing.slot == "combat" or existing.slot == "any") and not existing.shellFinishId then
            return existing
        end
    end
    local nextInt = makeSeededRng(seed or 1)
    local helmId = COMBAT_HELM_IDS[nextInt(#COMBAT_HELM_IDS)]
    return ns.Milestones.GetCosmeticDef(helmId)
end

---@param tex any
---@param anchor any
---@param overlayId AzerotchiOverlayId
---@param x number
---@param y number
---@param w number
---@param h? number
---@param flipX? boolean
---@param alpha? number
---@param r? number
---@param g? number
---@param b? number
local function drawOverlaySprite(tex, anchor, overlayId, x, y, w, h, flipX, alpha, r, g, b)
    if not tex or not anchor or not ns.Assets then
        if tex then tex:Hide() end
        return
    end
    local oTex, u1, u2, v1, v2, filter = ns.Assets.GetOverlayTexCoords(overlayId, flipX == true)
    if not oTex then
        tex:Hide()
        return
    end
    tex:SetTexture(oTex, "CLAMP", "CLAMP", filter or "LINEAR")
    tex:SetTexCoord(u1, u2, v1, v2)
    local rw = math.max(6, math.floor(w + 0.5))
    local rh = math.max(6, math.floor((h or w) + 0.5))
    tex:SetSize(rw, rh)
    if tex.SetVertexColor then
        tex:SetVertexColor(r or 1, g or 1, b or 1, 1)
    end
    if tex.SetAlpha then
        tex:SetAlpha(alpha or 1)
    end
    tex:ClearAllPoints()
    tex:SetPoint("CENTER", anchor, "CENTER", x, y)
    tex:Show()
end

---Stamps a temporary combat helm onto `cosmeticTex` for Target Dummy sparring without mutating saved Wardrobe gear.
---@param cosmeticTex any
---@param anchor any
---@param helmDef? AzerotchiCosmeticDef
---@param species AzerotchiEggChoice
---@param stage AzerotchiStage
---@param animRow AzerotchiAnimRow
---@param frameIndex integer
---@param flipX boolean
---@param baseX number
---@param baseY number
---@param offsetX number
---@param offsetY number
---@param spriteSizePx number
---@param alpha? number
local function applySparringHelm(cosmeticTex, anchor, helmDef, species, stage, animRow, frameIndex, flipX, baseX, baseY, offsetX, offsetY, spriteSizePx, alpha)
    if not cosmeticTex or not anchor or not helmDef or stage == STAGE.EGG or not ns.Assets or not ns.Paperdoll then
        return
    end
    local isSide = (animRow == "walk_side" or animRow == "sit_side" or animRow == "work_side" or animRow == "fly_side")
    local view = (animRow == "idle_back") and "back" or isSide
    local cTex, cu1, cu2, cv1, cv2, cFilter = ns.Assets.GetCosmeticTexCoords(helmDef.id, view, flipX)
    if not cTex then
        return
    end
    local placed = ns.Paperdoll.PlaceCosmetic(helmDef, species, stage, animRow, frameIndex, flipX, isSide, helmPlacement)
    local project = ns.Paperdoll.Project
    local sz = (placed.size and project(placed.size, spriteSizePx)) or 28
    cosmeticTex:SetTexture(cTex, "CLAMP", "CLAMP", cFilter or "LINEAR")
    cosmeticTex:SetTexCoord(cu1, cu2, cv1, cv2)
    cosmeticTex:SetSize(sz, sz)
    if cosmeticTex.SetVertexColor then
        cosmeticTex:SetVertexColor(1, 1, 1, alpha or 1)
    end
    if cosmeticTex.SetAlpha then
        cosmeticTex:SetAlpha(alpha or 1)
    end
    local px = baseX + offsetX + project(placed.x, spriteSizePx)
    local py = baseY + offsetY + project(placed.y, spriteSizePx)
    cosmeticTex:ClearAllPoints()
    cosmeticTex:SetPoint("CENTER", anchor, "CENTER", px, py)
    cosmeticTex:Show()
end

---@param now number
---@param seedOverride? number
local function scheduleNextPlay(now, seedOverride)
    local minSec = Toys.SOLO_MIN_INTERVAL_SECONDS
    local maxSec = Toys.SOLO_MAX_INTERVAL_SECONDS
    local span = math.max(1, maxSec - minSec + 1)
    local delay
    if seedOverride ~= nil then
        local nextInt = makeSeededRng(seedOverride)
        delay = minSec + (nextInt(span) - 1)
    else
        delay = math.random(minSec, maxSec)
    end
    state.nextPlayAt = now + delay
end

---@return number?
function Toys.GetNextPlayAt()
    return state.nextPlayAt
end

---@param ts? number
function Toys.SetNextPlayAtForTest(ts)
    state.nextPlayAt = ts
end

---@return AzerotchiSoloToySession?
function Toys.GetActiveSoloSession()
    return state.activeSession
end

---@return boolean
function Toys.CanStartSoloPlay()
    if state.activeSession ~= nil then
        return false
    end
    if isCombatOrBusyWorld() then
        return false
    end
    local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
    if not pet or (pet.stage ~= STAGE.BABY and pet.stage ~= STAGE.ADULT) then
        return false
    end
    if ns.Sim and ns.Sim.GetMoodState and ns.Sim.GetMoodState(pet) == "sleepy" then
        return false
    end
    if ns.Playdate and ns.Playdate.GetActiveCameo and ns.Playdate.GetActiveCameo() ~= nil then
        return false
    end
    if ns.Hooks and ns.Hooks.GetPersistentReaction and ns.Hooks.GetPersistentReaction() ~= nil then
        return false
    end

    local isRoaming = (ns.RoamUI and ns.RoamUI.IsUncontained and ns.RoamUI.IsUncontained()) == true
    if isRoaming then
        if ns.RoamUI.IsPortalActive and ns.RoamUI.IsPortalActive() then
            return false
        end
        if ns.RoamUI.IsCeremonyActive and ns.RoamUI.IsCeremonyActive() then
            return false
        end
        if ns.RoamUI.IsHopping and ns.RoamUI.IsHopping() then
            return false
        end
        local rAnim = ns.RoamUI.GetAnimator and ns.RoamUI.GetAnimator() or nil
        if rAnim and rAnim.activeReaction ~= nil then
            return false
        end
    else
        if not (ns.ShellUI and ns.ShellUI.CanHostVisit and ns.ShellUI.CanHostVisit()) then
            return false
        end
        if ns.ShellUI.IsPortalActive and ns.ShellUI.IsPortalActive() then
            return false
        end
        local sAnim = ns.ShellUI.GetAnimator and ns.ShellUI.GetAnimator() or nil
        if sAnim and sAnim.activeReaction ~= nil then
            return false
        end
    end

    local unlocked = ns.Store and ns.Store.GetUnlockedToys and ns.Store.GetUnlockedToys({ roamOnly = isRoaming }) or {}
    return #unlocked > 0
end

function Toys.CancelSoloPlay()
    local prev = state.activeSession
    state.activeSession = nil
    state.activePet = nil
    if not prev then
        return
    end
    local ts = (ns.Store and ns.Store.Now and ns.Store.Now()) or 0
    if not state.nextPlayAt or state.nextPlayAt < ts + Toys.RETRY_DELAY_SECONDS then
        state.nextPlayAt = ts + Toys.RETRY_DELAY_SECONDS
    end
    if ns.ShellUI and ns.ShellUI.StopSoloToyPlay then
        ns.ShellUI.StopSoloToyPlay()
    end
    if ns.RoamUI and ns.RoamUI.StopSoloToyPlay then
        ns.RoamUI.StopSoloToyPlay()
    end
    if ns.Hooks and ns.Hooks.SyncPersistentReaction then
        ns.Hooks.SyncPersistentReaction()
    end
end

---@param toyIdOverride? AzerotchiToyId
---@param now? number
---@param seedOverride? number
---@return boolean started
function Toys.StartSoloPlay(toyIdOverride, now, seedOverride)
    if not Toys.CanStartSoloPlay() then
        return false
    end
    local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
    if not pet then
        return false
    end
    local isRoaming = (ns.RoamUI and ns.RoamUI.IsUncontained and ns.RoamUI.IsUncontained()) == true
    local eligible = ns.Store.GetUnlockedToys({ roamOnly = isRoaming })
    if #eligible == 0 then
        return false
    end

    local ts = now or (ns.Store.Now and ns.Store.Now()) or 0
    local rawSeed = (type(seedOverride) == "number") and seedOverride or math.random(1, 2147483646)
    local nextInt, clampedSeed = makeSeededRng(rawSeed)

    ---@type AzerotchiToyDef?
    local chosen = nil
    if toyIdOverride ~= nil then
        for i = 1, #eligible do
            if eligible[i].id == toyIdOverride then
                chosen = eligible[i]
                break
            end
        end
        if not chosen then
            return false
        end
    else
        local idx = nextInt(#eligible)
        if #eligible > 1 and eligible[idx].id == state.lastSoloToyId then
            idx = (idx % #eligible) + 1
        end
        chosen = eligible[idx]
    end

    ---@type AzerotchiSoloToySession
    local session = {
        petId = pet.id,
        toyId = chosen.id,
        target = isRoaming and "roam" or "shell",
        seed = clampedSeed,
        duration = Toys.SOLO_DURATION_SECONDS,
        startedAt = ts,
        elapsed = 0,
    }
    state.activeSession = session
    state.activePet = pet
    state.lastSoloToyId = chosen.id

    if session.target == "roam" then
        if ns.RoamUI and ns.RoamUI.StartSoloToyPlay then
            ns.RoamUI.StartSoloToyPlay(session)
        end
    else
        if ns.ShellUI and ns.ShellUI.StartSoloToyPlay then
            ns.ShellUI.StartSoloToyPlay(session)
        end
    end

    if ns.Sound and ns.Sound.PlayVoice then
        local mood = (chosen.id == "arcane_sparkler" or chosen.id == "murloc_plush") and "happy" or "hop"
        ns.Sound.PlayVoice(mood, { pet = pet, cooldownKey = "toy_play" })
    end
    return true
end

---@param now? number
---@param seedOverride? number
---@return boolean started
function Toys.TriggerRandomSoloPlay(now, seedOverride)
    return Toys.StartSoloPlay(nil, now, seedOverride)
end

---@param now? number
function Toys.OnSoloPlayFinished(now)
    local session = state.activeSession
    local pet = state.activePet
    state.activeSession = nil
    state.activePet = nil
    if ns.ShellUI and ns.ShellUI.StopSoloToyPlay then
        ns.ShellUI.StopSoloToyPlay()
    end
    if ns.RoamUI and ns.RoamUI.StopSoloToyPlay then
        ns.RoamUI.StopSoloToyPlay()
    end
    if not session or not pet then
        return
    end

    local ts = now or (ns.Store and ns.Store.Now and ns.Store.Now()) or (session.startedAt + session.duration)
    state.lastPlayEndedAt = ts

    local fromMood = ns.Sim and ns.Sim.GetMoodState and ns.Sim.GetMoodState(pet) or nil
    local wasGrumpy = pet.isGrumpy == true
    pet.mood = math.min(100, math.max(0, (pet.mood or 0) + Toys.TOY_MOOD_GAIN))
    local res = (ns.Sim and ns.Sim.AddGrowthXP) and ns.Sim.AddGrowthXP(pet, 0, ts) or nil
    if ns.RecordMoodTransition then
        ns.RecordMoodTransition(pet, fromMood, wasGrumpy, ts)
    end
    if ns.Store and ns.Store.IncrementPetStat then
        ns.Store.IncrementPetStat(pet, STAT.TOY_PLAYS, 1)
    end
    local toyDef = ns.Assets and ns.Assets.GetToyDef and ns.Assets.GetToyDef(session.toyId) or nil
    if toyDef and ns.Store and ns.Store.AddLog then
        ns.Store.AddLog(pet, LOG_CAT.CARE, "Played with " .. toyDef.name, "Spontaneous playtime", ts, Toys.JOURNAL_DEDUPE_SECONDS)
    end
    if ns.OnPetUpdated then
        ns.OnPetUpdated(pet, res)
    end
    if ns.Events then
        ns.Events.Emit(EV.ON_TOY_PLAY_COMPLETE, pet, session.toyId, session.target, ts)
    end

    scheduleNextPlay(ts)
end

---@param _dt? number
---@param now? number
function Toys.Tick(_dt, now)
    if state.activeSession ~= nil then
        return
    end
    local ts = now or (ns.Store and ns.Store.Now and ns.Store.Now()) or 0
    if state.nextPlayAt == nil then
        scheduleNextPlay(ts)
        return
    end
    if ts < state.nextPlayAt then
        return
    end
    if state.lastPlayEndedAt and (ts - state.lastPlayEndedAt) < Toys.POST_PLAY_COOLDOWN_SECONDS then
        state.nextPlayAt = state.lastPlayEndedAt + Toys.POST_PLAY_COOLDOWN_SECONDS
        return
    end
    if not Toys.CanStartSoloPlay() then
        state.nextPlayAt = ts + Toys.RETRY_DELAY_SECONDS
        return
    end
    if not Toys.TriggerRandomSoloPlay(ts) then
        state.nextPlayAt = ts + Toys.RETRY_DELAY_SECONDS
    end
end

---Computes per-frame solo toy choreography for either ShellUI (`isRoam == false`) or RoamUI (`isRoam == true`).
---@param session AzerotchiSoloToySession
---@param pet AzerotchiPet
---@param anim AzerotchiAnimatorInstance
---@param anchor any
---@param propTex any
---@param fx1Tex any
---@param fx2Tex any
---@param isRoam boolean
---@return number petOffsetX
---@return number petOffsetY
---@return AzerotchiCosmeticDef? sparringHelm
local function renderSoloChoreography(session, pet, anim, anchor, propTex, fx1Tex, fx2Tex, isRoam)
    if propTex then propTex:Hide() end
    if fx1Tex then fx1Tex:Hide() end
    if fx2Tex then fx2Tex:Hide() end

    local e = session.elapsed
    local rem = math.max(0.2, session.duration - e)
    local fadeAlpha = (rem < 0.35) and math.max(0.15, rem / 0.35) or 1.0
    local toyId = session.toyId
    local petX = 0
    local petY = 0
    ---@type AzerotchiCosmeticDef?
    local sparringHelm = nil

    if toyId == "yarn_ball" then
        local speed = isRoam and 2.5 or 2.15
        local span = isRoam and 22 or 26
        local ballX = math.sin(e * speed) * span
        local velX = math.cos(e * speed)
        local bounceSin = math.abs(math.sin(e * 5.6))
        local groundY = isRoam and -18 or -16
        local ballY = groundY + (bounceSin * 15)
        local squash = (bounceSin < 0.18)
        local bw = squash and 24 or 21
        local bh = squash and 18 or 21
        local ballFlip = (math.floor(e * (5.6 / PI)) % 2) == 1
        drawOverlaySprite(propTex, anchor, "toy_yarn", ballX, ballY, bw, bh, ballFlip, fadeAlpha)

        anim:SetFacing((velX >= 0) and 1 or -1)
        petX = isRoam and (ballX * 0.25) or (ballX * 0.52)
        local nearTurn = math.abs(velX) < 0.38
        if nearTurn then
            if anim:GetCurrentReactionId() ~= "happy" then
                anim:TriggerReaction("happy", 0.55, SOLO_REACTION_PRIORITY)
            end
            petY = bounceSin * 5
        else
            if anim:GetCurrentReactionId() ~= "walk" then
                anim:TriggerReaction("walk", 0.75, SOLO_REACTION_PRIORITY)
            end
        end
    elseif toyId == "target_dummy" then
        -- Stationary straw training post on the right; companion dons combat helm and spars on the left!
        sparringHelm = Toys.ResolveCombatHelmCosmetic(pet)
        anim:SetFacing(1)
        if anim:GetCurrentReactionId() ~= "toy_spar" then
            anim:TriggerReaction("toy_spar", rem, SOLO_REACTION_PRIORITY)
        end

        local cyclePeriod = 1.15
        local strikeIdx = math.floor(e / cyclePeriod) + 1
        local phase = e % cyclePeriod
        local lungeX = 0
        local isHit = false
        local dummyOffsetX = 0
        if phase < 0.20 then
            lungeX = math.sin((phase / 0.20) * (PI * 0.5)) * 10
        elseif phase < 0.50 then
            local k = (phase - 0.20) / 0.30
            lungeX = (1 - k) * 10
            isHit = true
            dummyOffsetX = math.sin(k * PI * 3) * (3.2 * (1 - k))
        else
            local k = (phase - 0.50) / (cyclePeriod - 0.50)
            dummyOffsetX = math.sin(k * PI * 2) * (1.2 * (1 - k))
        end

        if isHit and strikeIdx ~= session.lastFoleyBeat then
            session.lastFoleyBeat = strikeIdx
            if ns.Sound and ns.Sound.Play then
                ns.Sound.Play("toy_dummy_hit", { paired = true, cooldownKey = "toy_dummy_hit" })
            end
        end

        petX = -18 + lungeX
        petY = -1
        local dummyOv = isHit and "toy_dummy_hit" or "toy_dummy"
        drawOverlaySprite(propTex, anchor, dummyOv, 22 + dummyOffsetX, -4, 36, 36, false, fadeAlpha)
        if isHit then
            local k = (phase - 0.20) / 0.30
            drawOverlaySprite(fx1Tex, anchor, "star", 28, 12 + k * 5, 16 * (1 - k * 0.25), nil, false, fadeAlpha * (1 - k * 0.7))
        end
    elseif toyId == "arcane_sparkler" then
        if anim:GetCurrentReactionId() ~= "dance" then
            anim:TriggerReaction("dance", rem, SOLO_REACTION_PRIORITY)
        end
        local sparkBeat = math.floor(e / 3.0) + 1
        if sparkBeat ~= session.lastFoleyBeat then
            session.lastFoleyBeat = sparkBeat
            if ns.Sound and ns.Sound.Play then
                ns.Sound.Play("toy_sparkler", { paired = true, cooldownKey = "toy_sparkler" })
            end
        end
        local snap = anim:GetRenderSnapshot()
        local sparkOv = (math.floor(e * 10) % 2 == 0) and "toy_sparkler" or "toy_sparkler_2"
        local holdLeft = anim.danceFlip == true
        local wandX = (holdLeft and -18 or 18) + snap.offsetX * 0.6
        local wandY = (isRoam and 8 or 11) + math.sin(e * 8.0) * 2.5
        drawOverlaySprite(propTex, anchor, sparkOv, wandX, wandY, 27, 27, holdLeft, fadeAlpha)

        local c1 = (e * 1.4) % 1.0
        local a1 = (c1 < 0.25) and (c1 / 0.25) or ((1 - c1) / 0.75)
        drawOverlaySprite(fx1Tex, anchor, "sparkle", wandX + (holdLeft and -7 or 7), wandY + 8 + c1 * 14, 13, 13, false, fadeAlpha * a1, 1.0, 0.94, 0.62)

        local c2 = ((e * 1.4) + 0.5) % 1.0
        local a2 = (c2 < 0.25) and (c2 / 0.25) or ((1 - c2) / 0.75)
        drawOverlaySprite(fx2Tex, anchor, "star", -wandX * 0.7, (isRoam and 18 or 22) + c2 * 10, 12, 12, true, fadeAlpha * a2, 0.72, 0.94, 1.0)
    elseif toyId == "steam_tonk" then
        -- Triangle-wave patrol left and right with 14 Hz clockwork chassis chug & rising exhaust puff
        local period = 3.2
        local tonkBeat = math.floor(e / period) + 1
        if tonkBeat ~= session.lastFoleyBeat then
            session.lastFoleyBeat = tonkBeat
            if ns.Sound and ns.Sound.Play then
                ns.Sound.Play("toy_tonk", { paired = true, cooldownKey = "toy_tonk" })
            end
        end
        local u = (e % period) / period
        local goingRight = u < 0.5
        local frac = goingRight and (u * 2) or ((1 - u) * 2)
        local span = isRoam and 23 or 26
        local tonkX = -span + frac * (span * 2)
        local chugY = (isRoam and -18 or -15) + math.sin(e * PI * 28) * 0.8
        local tonkFlip = not goingRight
        drawOverlaySprite(propTex, anchor, "toy_tonk", tonkX, chugY, 26, 26, tonkFlip, fadeAlpha)

        local puffCycle = (e * 2.2) % 1.0
        local puffAlpha = (1 - puffCycle) * 0.65 * fadeAlpha
        local exhaustX = tonkX + (goingRight and -11 or 11)
        drawOverlaySprite(fx1Tex, anchor, "spooky_mist", exhaustX, chugY + 8 + puffCycle * 11, 11 + puffCycle * 4, nil, tonkFlip, puffAlpha, 0.95, 0.96, 1.0)

        local dir = goingRight and 1 or -1
        anim:SetFacing(dir)
        local nearTurn = (frac < 0.14 or frac > 0.86)
        if nearTurn then
            if anim:GetCurrentReactionId() ~= "happy" then
                anim:TriggerReaction("happy", 0.50, SOLO_REACTION_PRIORITY)
            end
            petY = math.abs(math.sin(e * 9.0)) * 5
        else
            if anim:GetCurrentReactionId() ~= "walk" then
                anim:TriggerReaction("walk", 0.70, SOLO_REACTION_PRIORITY)
            end
        end
        if not isRoam then
            petX = math.max(-24, math.min(24, tonkX - dir * 15))
        end
    elseif toyId == "paper_zeppelin" then
        local span = isRoam and 26 or 30
        local zepX = math.sin(e * 1.9) * span
        local velX = math.cos(e * 1.9)
        local baseZepY = isRoam and 27 or 23
        local zepY = baseZepY + math.sin(e * 3.8) * 5.5
        local zepFlip = velX < 0
        drawOverlaySprite(propTex, anchor, "toy_zeppelin", zepX, zepY, 25, 25, zepFlip, fadeAlpha)

        local trailX = zepX + (zepFlip and 12 or -12)
        local glintA = (0.35 + 0.55 * (0.5 + 0.5 * math.sin(e * 9.0))) * fadeAlpha
        drawOverlaySprite(fx1Tex, anchor, "sparkle", trailX, zepY - 2, 11, 11, zepFlip, glintA, 1.0, 0.95, 0.75)

        anim:SetFacing((velX >= 0) and 1 or -1)
        local overhead = math.abs(zepX) < 12
        local zepBeat = math.floor((e * 1.9 + PI * 0.5) / PI) + 1
        if overhead and zepBeat ~= session.lastFoleyBeat then
            session.lastFoleyBeat = zepBeat
            if ns.Sound and ns.Sound.Play then
                ns.Sound.Play("toy_zeppelin", { paired = true, cooldownKey = "toy_zeppelin" })
            end
        end
        if overhead then
            if anim:GetCurrentReactionId() ~= "happy" then
                anim:TriggerReaction("happy", 0.55, SOLO_REACTION_PRIORITY)
            end
            petY = math.abs(math.sin(e * 8.0)) * 8
        else
            if anim:GetCurrentReactionId() ~= "idle" then
                anim:ClearReaction()
            end
        end
        if not isRoam then
            petX = zepX * 0.30
        end
    else
        -- murloc_plush: joyful cuddle & vertical toss-and-catch with floating hearts
        if anim:GetCurrentReactionId() ~= "happy" then
            anim:TriggerReaction("happy", rem, SOLO_REACTION_PRIORITY)
        end
        local tossSin = math.sin(e * 4.0)
        local inAir = math.max(0, tossSin)
        local side = (math.floor((e * 4.0 + PI * 0.5) / (2 * PI)) % 2 == 0) and 1 or -1
        anim:SetFacing(side)
        local plushX = side * 14
        local plushY = (isRoam and -10 or -7) + inAir * 22
        drawOverlaySprite(propTex, anchor, "toy_plush", plushX, plushY, 24, 24, side == -1, fadeAlpha)

        local catchPulse = math.max(0, -tossSin)
        if catchPulse > 0.15 then
            local plushBeat = math.floor((e * 4.0) / (2 * PI)) + 1
            if plushBeat ~= session.lastFoleyBeat then
                session.lastFoleyBeat = plushBeat
                if ns.Sound and ns.Sound.Play then
                    ns.Sound.Play("toy_plush", { paired = true, cooldownKey = "toy_plush" })
                end
            end
            drawOverlaySprite(fx1Tex, anchor, "heart", -side * 15, (isRoam and 22 or 24) + catchPulse * 6, 15, 15, false, fadeAlpha * math.min(1, catchPulse * 1.25))
        end
        petY = math.abs(tossSin) * 4
    end

    return petX, petY, sparringHelm
end

---Advances an active solo toy session inside `ShellUI` (`ctx` supplies `{ screen, petTex, cosmeticTex, overlayTex, propTex, fx1Tex, fx2Tex }`).
---@param dt number
---@param pet AzerotchiPet
---@param anim AzerotchiAnimatorInstance
---@param ctx table
---@return boolean handled
---@return number hostX
---@return number hostY
---@return boolean suppressOverlay
function Toys.StepSoloShell(dt, pet, anim, ctx)
    local session = state.activeSession
    if not session or session.target ~= "shell" then
        return false, 0, 4, false
    end
    if pet.id ~= session.petId or isCombatOrBusyWorld()
        or (ns.Hooks and ns.Hooks.GetPersistentReaction and ns.Hooks.GetPersistentReaction() ~= nil)
    then
        Toys.CancelSoloPlay()
        return false, 0, 4, false
    end

    session.elapsed = session.elapsed + (dt or 0)
    if session.elapsed >= session.duration then
        if anim.activeReaction ~= nil and anim.reactionPriority == SOLO_REACTION_PRIORITY then
            anim:ClearReaction()
        end
        Toys.OnSoloPlayFinished()
        return false, 0, 4, false
    end

    local ox, oy, sparringHelm = renderSoloChoreography(
        session, pet, anim, ctx.screen, ctx.propTex, ctx.fx1Tex, ctx.fx2Tex, false
    )
    local baseX = ox
    local baseY = 4 + oy
    local snap = anim:ApplyToTextures(ctx.petTex, nil, ctx.screen, baseX, baseY, baseX + 38, 26, 26, ctx.cosmeticTex)
    if ctx.overlayTex then
        ctx.overlayTex:Hide()
    end
    if sparringHelm and snap then
        local def = ns.Assets.REACTIONS[snap.reactionId] or ns.Assets.REACTIONS.idle
        local activeAnim = anim:GetActiveIdleAnim() or def.anim
        applySparringHelm(
            ctx.cosmeticTex, ctx.screen, sparringHelm,
            anim.species, anim.stage, activeAnim, snap.frameIndex,
            anim.facing == -1, baseX, baseY, snap.offsetX, snap.offsetY, 64, 1.0
        )
    end
    return true, baseX, baseY, true
end

---Advances an active solo toy session on a `RoamUI` perch (`ctx` supplies `{ roamFrame, petTex, cosmeticTex, overlayTex, propTex, fx1Tex, fx2Tex }`).
---@param dt number
---@param pet AzerotchiPet
---@param anim AzerotchiAnimatorInstance
---@param ctx table
---@return boolean handled
function Toys.StepSoloRoam(dt, pet, anim, ctx)
    local session = state.activeSession
    if not session or session.target ~= "roam" then
        return false
    end
    if pet.id ~= session.petId or isCombatOrBusyWorld()
        or (ns.Hooks and ns.Hooks.GetPersistentReaction and ns.Hooks.GetPersistentReaction() ~= nil)
    then
        Toys.CancelSoloPlay()
        return false
    end

    session.elapsed = session.elapsed + (dt or 0)
    if session.elapsed >= session.duration then
        if anim.activeReaction ~= nil and anim.reactionPriority == SOLO_REACTION_PRIORITY then
            anim:ClearReaction()
        end
        Toys.OnSoloPlayFinished()
        return false
    end

    local ox, oy = renderSoloChoreography(
        session, pet, anim, ctx.roamFrame, ctx.propTex, ctx.fx1Tex, ctx.fx2Tex, true
    )
    anim:Advance(dt or 0)
    anim:ApplyToTextures(ctx.petTex, nil, ctx.roamFrame, ox, oy, 22, 24, nil, ctx.cosmeticTex)
    if ctx.overlayTex then
        ctx.overlayTex:Hide()
    end
    return true
end

---Renders a 2-companion `"toy"` visit interaction inside `ShellUI`'s `visit.step` (`me` is mid-scene elapsed, `midDur` is mid-scene duration).
---@param me number
---@param midDur number
---@param cameo AzerotchiPlaydateCameo
---@param activePet AzerotchiPet
---@param hostAnim AzerotchiAnimatorInstance?
---@param visitorAnim AzerotchiAnimatorInstance
---@param ctx table
---@return number hostExtraX
---@return number hostExtraY
---@return number visExtraX
---@return number visExtraY
function Toys.StepVisitToyScene(me, midDur, cameo, activePet, hostAnim, visitorAnim, ctx)
    local toyId = (cameo.toyId and Toys.IsValid(cameo.toyId)) and cameo.toyId or "yarn_ball"
    local screen = ctx.screen
    local propTex = ctx.sharedPropTex
    local fx1Tex = ctx.fx1Tex
    local fx2Tex = ctx.fx2Tex
    local hostExtraX, hostExtraY = 0, 0
    local visExtraX, visExtraY = 0, 0
    local prio = ctx.reactionPriority or 23
    local visitorPet = --[[@as AzerotchiPet]] {
        species = cameo.unknownSpecies and "gryphon" or cameo.species,
        stage = cameo.stage or "adult",
    }

    if toyId == "yarn_ball" then
        if not ctx.va.sceneStarted then
            ctx.va.sceneStarted = true
            if hostAnim then hostAnim:TriggerReaction("happy", midDur, prio) end
            visitorAnim:TriggerReaction("happy", midDur, prio)
        end
        local passDur = 1.45
        local passIdx = math.floor(me / passDur) + 1
        local u = (me % passDur) / passDur
        local leftToRight = (passIdx % 2 == 1)
        local x = leftToRight and (-17 + 34 * u) or (17 - 34 * u)
        local arc = math.sin(u * PI)
        local y = -13 + arc * 19
        local squash = arc < 0.14
        drawOverlaySprite(propTex, screen, "toy_yarn", x, y, squash and 23 or 20, squash and 18 or 20, not leftToRight, 1)

        if passIdx ~= ctx.va.lastBeatIdx then
            ctx.va.lastBeatIdx = passIdx
            if ns.Sound and ns.Sound.PlayVoice then
                if passIdx == 1 then
                    ns.Sound.PlayVoice("hop", { pet = activePet, paired = true, cooldownKey = "playdate_toy_host", cooldownSec = 6 })
                elseif passIdx == 2 then
                    ns.Sound.PlayVoice("hop", { pet = visitorPet, paired = true, cooldownKey = "playdate_toy_vis", cooldownSec = 6 })
                end
            end
        end
        if u < 0.24 then
            local hop = math.sin((u / 0.24) * PI) * 5.5
            if leftToRight then hostExtraY = hop else visExtraY = hop end
        end
    elseif toyId == "target_dummy" then
        -- 2-companion sparring practice: dummy stands centered while Host & Visitor take turns lunging in combat helms!
        if not ctx.va.sceneStarted then
            ctx.va.sceneStarted = true
            if hostAnim then hostAnim:TriggerReaction("toy_spar", midDur, prio) end
            visitorAnim:TriggerReaction("toy_spar", midDur, prio)
        end
        ctx.va.hostSparHelm = Toys.ResolveCombatHelmCosmetic(activePet)
        ctx.va.visitorSparHelm = Toys.ResolveVisitorCombatHelm(cameo.seed, cameo.cosmetic)

        local strikeDur = 1.15
        local strikeIdx = math.floor(me / strikeDur) + 1
        local phase = me % strikeDur
        local hostTurn = (strikeIdx % 2 == 1)
        local isHit = false
        local dummyX = 0

        if strikeIdx ~= ctx.va.lastBeatIdx then
            ctx.va.lastBeatIdx = strikeIdx
            if ns.Sound and ns.Sound.PlayVoice then
                if strikeIdx == 1 then
                    ns.Sound.PlayVoice("grumpy", { pet = activePet, paired = true, cooldownKey = "playdate_toy_host", cooldownSec = 6 })
                elseif strikeIdx == 2 then
                    ns.Sound.PlayVoice("grumpy", { pet = visitorPet, paired = true, cooldownKey = "playdate_toy_vis", cooldownSec = 6 })
                end
            end
        end

        if phase < 0.20 then
            local lunge = math.sin((phase / 0.20) * (PI * 0.5)) * 9
            if hostTurn then hostExtraX = lunge else visExtraX = -lunge end
        elseif phase < 0.50 then
            local k = (phase - 0.20) / 0.30
            local lunge = (1 - k) * 9
            if hostTurn then hostExtraX = lunge else visExtraX = -lunge end
            isHit = true
            if strikeIdx ~= ctx.va.lastFoleyBeat then
                ctx.va.lastFoleyBeat = strikeIdx
                if ns.Sound and ns.Sound.Play then
                    ns.Sound.Play("toy_dummy_hit", { paired = true, cooldownKey = "toy_dummy_hit" })
                end
            end
            local tiltDir = hostTurn and 1 or -1
            dummyX = tiltDir * math.sin(k * PI * 3) * (3.0 * (1 - k))
            drawOverlaySprite(fx1Tex, screen, "star", tiltDir * 7, 13 + k * 5, 15 * (1 - k * 0.25), nil, not hostTurn, 1 - k * 0.65)
        end

        local dummyOv = isHit and "toy_dummy_hit" or "toy_dummy"
        -- toy_dummy_hit leans right; flip horizontally when the right-side visitor strikes it left!
        local flipDummy = isHit and (not hostTurn)
        drawOverlaySprite(propTex, screen, dummyOv, dummyX, -4, 34, 34, flipDummy, 1)
    elseif toyId == "arcane_sparkler" then
        if not ctx.va.sceneStarted then
            ctx.va.sceneStarted = true
            if hostAnim then hostAnim:TriggerReaction("dance", midDur, prio) end
            visitorAnim:TriggerReaction("dance", midDur, prio)
            if ns.Sound and ns.Sound.PlayVoice then
                ns.Sound.PlayVoice("happy", { pet = activePet, paired = true, cooldownKey = "playdate_toy_host", cooldownSec = 6 })
            end
        elseif not ctx.va.midVoicePlayed and me >= 1.6 then
            ctx.va.midVoicePlayed = true
            if ns.Sound and ns.Sound.PlayVoice then
                ns.Sound.PlayVoice("happy", { pet = visitorPet, paired = true, cooldownKey = "playdate_toy_vis", cooldownSec = 6 })
            end
        end
        local sparkBeat = math.floor(me / 2.8) + 1
        if sparkBeat ~= ctx.va.lastFoleyBeat then
            ctx.va.lastFoleyBeat = sparkBeat
            if ns.Sound and ns.Sound.Play then
                ns.Sound.Play("toy_sparkler", { paired = true, cooldownKey = "toy_sparkler" })
            end
        end
        local ov1 = (math.floor(me * 10) % 2 == 0) and "toy_sparkler" or "toy_sparkler_2"
        local ov2 = (math.floor(me * 10) % 2 == 1) and "toy_sparkler" or "toy_sparkler_2"
        local bob1 = math.sin(me * 8.0) * 2.5
        local bob2 = math.cos(me * 8.0) * 2.5
        drawOverlaySprite(propTex, screen, ov1, -10, 11 + bob1, 24, 24, false, 1)
        drawOverlaySprite(fx1Tex, screen, ov2, 10, 11 + bob2, 24, 24, true, 1)

        local c = (me * 1.5) % 1.0
        local a = (c < 0.25) and (c / 0.25) or ((1 - c) / 0.75)
        drawOverlaySprite(fx2Tex, screen, "star", math.sin(me * 3.0) * 8, 22 + c * 14, 14, 14, false, a, 1.0, 0.94, 0.62)
    elseif toyId == "steam_tonk" then
        if not ctx.va.sceneStarted then
            ctx.va.sceneStarted = true
            if hostAnim then hostAnim:TriggerReaction("happy", midDur, prio) end
            visitorAnim:TriggerReaction("happy", midDur, prio)
            if ns.Sound and ns.Sound.PlayVoice then
                ns.Sound.PlayVoice("hop", { pet = activePet, paired = true, cooldownKey = "playdate_toy_host", cooldownSec = 6 })
            end
        end
        local period = 2.6
        local tonkBeat = math.floor(me / period) + 1
        if tonkBeat ~= ctx.va.lastFoleyBeat then
            ctx.va.lastFoleyBeat = tonkBeat
            if ns.Sound and ns.Sound.Play then
                ns.Sound.Play("toy_tonk", { paired = true, cooldownKey = "toy_tonk" })
            end
        end
        local u = (me % period) / period
        local goingRight = u < 0.5
        local frac = goingRight and (u * 2) or ((1 - u) * 2)
        local tonkX = -15 + frac * 30
        local chugY = -15 + math.sin(me * PI * 28) * 0.8
        drawOverlaySprite(propTex, screen, "toy_tonk", tonkX, chugY, 24, 24, not goingRight, 1)

        local puffCycle = (me * 2.4) % 1.0
        drawOverlaySprite(fx1Tex, screen, "spooky_mist", tonkX + (goingRight and -10 or 10), chugY + 7 + puffCycle * 10, 10 + puffCycle * 3, nil, not goingRight, (1 - puffCycle) * 0.6, 0.95, 0.96, 1.0)

        if frac < 0.18 then
            hostExtraY = math.sin((frac / 0.18) * PI) * 5
        elseif frac > 0.82 then
            visExtraY = math.sin(((1 - frac) / 0.18) * PI) * 5
            if not ctx.va.midVoicePlayed then
                ctx.va.midVoicePlayed = true
                if ns.Sound and ns.Sound.PlayVoice then
                    ns.Sound.PlayVoice("happy", { pet = visitorPet, paired = true, cooldownKey = "playdate_toy_vis", cooldownSec = 6 })
                end
            end
        end
    elseif toyId == "paper_zeppelin" then
        if not ctx.va.sceneStarted then
            ctx.va.sceneStarted = true
            if hostAnim then hostAnim:TriggerReaction("happy", midDur, prio) end
            visitorAnim:TriggerReaction("happy", midDur, prio)
        end
        local passDur = 1.65
        local passIdx = math.floor(me / passDur) + 1
        local u = (me % passDur) / passDur
        local leftToRight = (passIdx % 2 == 1)
        local zepX = leftToRight and (-18 + 36 * u) or (18 - 36 * u)
        local zepY = 12 + math.sin(u * PI) * 18
        drawOverlaySprite(propTex, screen, "toy_zeppelin", zepX, zepY, 24, 24, not leftToRight, 1)
        drawOverlaySprite(fx1Tex, screen, "sparkle", zepX + (leftToRight and -11 or 11), zepY - 2, 11, 11, false, 0.75, 1.0, 0.95, 0.75)

        if passIdx ~= ctx.va.lastBeatIdx then
            ctx.va.lastBeatIdx = passIdx
            if ns.Sound and ns.Sound.Play then
                ns.Sound.Play("toy_zeppelin", { paired = true, cooldownKey = "toy_zeppelin" })
            end
            if ns.Sound and ns.Sound.PlayVoice then
                if passIdx == 1 then
                    ns.Sound.PlayVoice("hop", { pet = activePet, paired = true, cooldownKey = "playdate_toy_host", cooldownSec = 6 })
                elseif passIdx == 2 then
                    ns.Sound.PlayVoice("happy", { pet = visitorPet, paired = true, cooldownKey = "playdate_toy_vis", cooldownSec = 6 })
                end
            end
        end
        if u < 0.24 then
            local hop = math.sin((u / 0.24) * PI) * 6
            if leftToRight then hostExtraY = hop else visExtraY = hop end
        end
    else
        -- murloc_plush: gentle back-and-forth cuddle pass with shared hearts
        if not ctx.va.sceneStarted then
            ctx.va.sceneStarted = true
            if hostAnim then hostAnim:TriggerReaction("happy", midDur, prio) end
            visitorAnim:TriggerReaction("happy", midDur, prio)
        end
        local passDur = 1.55
        local passIdx = math.floor(me / passDur) + 1
        local u = (me % passDur) / passDur
        local leftToRight = (passIdx % 2 == 1)
        local px = leftToRight and (-15 + 30 * u) or (15 - 30 * u)
        local py = -10 + math.sin(u * PI) * 18
        drawOverlaySprite(propTex, screen, "toy_plush", px, py, 23, 23, not leftToRight, 1)

        if passIdx ~= ctx.va.lastBeatIdx then
            ctx.va.lastBeatIdx = passIdx
            if ns.Sound and ns.Sound.Play then
                ns.Sound.Play("toy_plush", { paired = true, cooldownKey = "toy_plush" })
            end
            if ns.Sound and ns.Sound.PlayVoice then
                if passIdx == 1 then
                    ns.Sound.PlayVoice("happy", { pet = activePet, paired = true, cooldownKey = "playdate_toy_host", cooldownSec = 6 })
                elseif passIdx == 2 then
                    ns.Sound.PlayVoice("happy", { pet = visitorPet, paired = true, cooldownKey = "playdate_toy_vis", cooldownSec = 6 })
                end
            end
        end
        if u < 0.26 then
            local hop = math.sin((u / 0.26) * PI) * 5
            if leftToRight then
                hostExtraY = hop
                drawOverlaySprite(fx1Tex, screen, "heart", -22, 26 + hop * 0.5, 14, 14, false, 0.9)
            else
                visExtraY = hop
                drawOverlaySprite(fx1Tex, screen, "heart", 22, 26 + hop * 0.5, 14, 14, false, 0.9)
            end
        end
    end

    return hostExtraX, hostExtraY, visExtraX, visExtraY
end

---Applies temporary visitor & host sparring helms after `visit.step` finishes drawing the base companion sprites.
---@param va table
---@param screen any
---@param hostCosmeticTex any
---@param hostAnim AzerotchiAnimatorInstance?
---@param hostSnap AzerotchiRenderSnapshot?
---@param hostBaseX number
---@param hostBaseY number
---@param visCosmeticTex any
---@param visAnim AzerotchiAnimatorInstance
---@param visSnap AzerotchiRenderSnapshot?
---@param visBaseX number
---@param visBaseY number
---@param visAlpha number
function Toys.ApplyVisitSparringHelms(va, screen, hostCosmeticTex, hostAnim, hostSnap, hostBaseX, hostBaseY, visCosmeticTex, visAnim, visSnap, visBaseX, visBaseY, visAlpha)
    if not va or not screen then
        return
    end
    if va.hostSparHelm and hostAnim and hostSnap then
        local hDef = ns.Assets.REACTIONS[hostSnap.reactionId] or ns.Assets.REACTIONS.idle
        local hAnimRow = hostAnim:GetActiveIdleAnim() or hDef.anim
        applySparringHelm(
            hostCosmeticTex, screen, va.hostSparHelm,
            hostAnim.species, hostAnim.stage, hAnimRow, hostSnap.frameIndex,
            hostAnim.facing == -1, hostBaseX, hostBaseY, hostSnap.offsetX, hostSnap.offsetY, 64, 1.0
        )
    end
    if va.visitorSparHelm and visAnim and visSnap then
        local vDef = ns.Assets.REACTIONS[visSnap.reactionId] or ns.Assets.REACTIONS.idle
        local vAnimRow = visAnim:GetActiveIdleAnim() or vDef.anim
        applySparringHelm(
            visCosmeticTex, screen, va.visitorSparHelm,
            visAnim.species, visAnim.stage, vAnimRow, visSnap.frameIndex,
            visAnim.facing == -1, visBaseX, visBaseY, visSnap.offsetX, visSnap.offsetY, 56, visAlpha
        )
    end
end

function Toys.Init()
    if state.initialized then
        return
    end
    state.initialized = true

    if ns.Events then
        local function cancelOnInterrupt()
            Toys.CancelSoloPlay()
        end
        ns.Events.On(EV.ON_COMBAT_START, cancelOnInterrupt)
        ns.Events.On(EV.ON_DEATH, cancelOnInterrupt)
        ns.Events.On(EV.ON_CRAFTING, cancelOnInterrupt)
        ns.Events.On(EV.ON_GATHERING, cancelOnInterrupt)
        ns.Events.On(EV.ON_FLIGHT_START, cancelOnInterrupt)
        ns.Events.On(EV.ON_TRANSPORT_ZONE, cancelOnInterrupt)
        ns.Events.On(EV.ON_SWIM_START, cancelOnInterrupt)
        ns.Events.On(EV.ON_HEARTHSTONE, cancelOnInterrupt)
        ns.Events.On(EV.ON_SLEEP, cancelOnInterrupt)
        ns.Events.On(EV.ON_EATING, cancelOnInterrupt)
        ns.Events.On(EV.ON_DRINKING, cancelOnInterrupt)
        ns.Events.On(EV.ON_CAMPFIRE, cancelOnInterrupt)
        ns.Events.On(EV.ON_FALLING, cancelOnInterrupt)
        ns.Events.On(EV.ON_CARE, cancelOnInterrupt)
        ns.Events.On(EV.ON_SICK_CHANGED, function(_, isSick)
            if isSick == true then
                Toys.CancelSoloPlay()
            end
        end)
        ns.Events.On(EV.ON_REACTION, function(reactId)
            if state.activeSession and reactId ~= "happy" and reactId ~= "walk" and reactId ~= "toy_spar" and reactId ~= "dance" then
                Toys.CancelSoloPlay()
            end
        end)
        ns.Events.On(EV.ON_PET_HATCHED, cancelOnInterrupt)
        ns.Events.On(EV.ON_PET_EVOLVED, cancelOnInterrupt)
        ns.Events.On(EV.ON_ACTIVE_PET_CHANGED, cancelOnInterrupt)
        ns.Events.On(EV.ON_PET_RELEASED, cancelOnInterrupt)
    end
end

function Toys.ResetStateForTest()
    Toys.CancelSoloPlay()
    state.nextPlayAt = nil
    state.lastPlayEndedAt = nil
    state.lastSoloToyId = nil
end
