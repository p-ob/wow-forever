---@type string, AzerotchiNS
local _, ns = ...

local C = ns.C
local EV = C.EVENT
local STAGE = C.STAGE
local LOG_CAT = C.LOG_CATEGORY
local Safe = POBCore.Safe

---@type AzerotchiPlaydateModule
---@diagnostic disable-next-line: missing-fields
local Playdate = {}
ns.Playdate = Playdate

Playdate.VISIT_MIN_INTERVAL_SECONDS = 480
Playdate.VISIT_MAX_INTERVAL_SECONDS = 960
Playdate.CAMPFIRE_VISIT_MIN_SECONDS = 180
Playdate.CAMPFIRE_VISIT_MAX_SECONDS = 360
Playdate.RETRY_DELAY_SECONDS = 45
Playdate.INBOUND_VISIT_COOLDOWN_SECONDS = 90
Playdate.POST_VISIT_COOLDOWN_SECONDS = 45
Playdate.JOURNAL_DEDUPE_SECONDS = 300
Playdate.VISIT_MOOD_GAIN = 3
Playdate.SNACK_FULLNESS_GAIN = 3

---@type table<AzerotchiPlaydateScene, { duration: number, hostReaction: AzerotchiReactionId, visitorReaction: AzerotchiReactionId, label: string }>
Playdate.SCENES = {
    chat = {
        duration = 7.6,
        hostReaction = "happy",
        visitorReaction = "happy",
        label = "had an icon chat",
    },
    rps = {
        duration = 7.8,
        hostReaction = "happy",
        visitorReaction = "happy",
        label = "played Rock, Paper, Scissors",
    },
    dance = {
        duration = 8.0,
        hostReaction = "dance",
        visitorReaction = "dance",
        label = "threw a disco dance party",
    },
    snack = {
        duration = 7.0,
        hostReaction = "eat",
        visitorReaction = "eat",
        label = "shared a snack",
    },
    campfire = {
        duration = 7.8,
        hostReaction = "campfire",
        visitorReaction = "campfire",
        label = "relaxed by the campfire",
    },
    toy = {
        duration = 7.8,
        hostReaction = "happy",
        visitorReaction = "happy",
        label = "played with toys",
    },
}

---@type AzerotchiOverlayId[]
local CHAT_ICONS = {
    "campfire",
    "snack",
    "fish",
    "heart",
    "music",
    "helm",
    "sparkle",
    "star",
    "coin",
}

---@type AzerotchiOverlayId[]
local RPS_MOVES = {
    "rps_rock",
    "rps_paper",
    "rps_scissors",
}

---@type AzerotchiPlaydateScene[]
local STANDARD_SCENES = {
    "chat",
    "rps",
    "dance",
    "snack",
    "toy",
}

local BUSY_REACTIONS = {
    death = true,
    death_faint = true,
    evolve = true,
    hatch = true,
    flight = true,
    boat = true,
    swimming = true,
    sick = true,
    teleport = true,
    hearthstone = true,
    sleep = true,
    sleep_mirror = true,
    afk_nap = true,
    eat = true,
    drink = true,
    falling = true,
    dungeon_clear = true,
    level_up = true,
    craft_smith = true,
    craft_tailor = true,
    craft_alchemy = true,
    craft_cooking = true,
    craft_engineer = true,
    craft_enchant = true,
    gather_mining = true,
    gather_herb = true,
    gather_skinning = true,
}

local state = {
    initialized = false,
    activeCameo = nil,
    activeHostPet = nil,
    activePeer = nil,
    nextVisitAt = nil,
    lastVisitEndedAt = nil,
    lastInboundVisitByPeer = {},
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

---@param a AzerotchiOverlayId
---@param b AzerotchiOverlayId
---@return AzerotchiRpsOutcome
local function scoreRps(a, b)
    if a == b then
        return "tie"
    end
    if (a == "rps_rock" and b == "rps_scissors")
        or (a == "rps_paper" and b == "rps_rock")
        or (a == "rps_scissors" and b == "rps_paper")
    then
        return "win"
    end
    return "loss"
end

---@return boolean
local function isCombatBlocked()
    if type(InCombatLockdown) == "function" and InCombatLockdown() == true then
        return true
    end
    if type(IsEncounterInProgress) == "function" and IsEncounterInProgress() == true then
        return true
    end
    if ns.Hooks and ns.Hooks.IsInCombat and ns.Hooks.IsInCombat() then
        return true
    end
    return false
end

---@param stage? AzerotchiStage
---@return boolean
function Playdate.IsStageEligible(stage)
    return stage == STAGE.BABY or stage == STAGE.ADULT
end

---@param reactionId? string
---@return boolean
function Playdate.IsBusyReaction(reactionId)
    return type(reactionId) == "string" and BUSY_REACTIONS[reactionId] == true
end

---@param now? number
---@return AzerotchiPeerInfo[]
function Playdate.GetEligiblePeers(now)
    if not (ns.Comm and ns.Comm.ListPeers) then
        return {}
    end
    local peers = ns.Comm.ListPeers(now)
    ---@type AzerotchiPeerInfo[]
    local out = {}
    local isSelfFn = (ns.Comm and ns.Comm.IsSelfOwnerKey) or nil
    for i = 1, #peers do
        local peer = peers[i]
        if peer and Playdate.IsStageEligible(peer.stage) and not (isSelfFn and isSelfFn(peer.ownerKey)) then
            out[#out + 1] = peer
        end
    end
    return out
end

---@return boolean
function Playdate.CanStartPlaydate()
    if ns.Comm and ns.Comm.GetSocialMode and ns.Comm.GetSocialMode() == "off" then
        return false
    end
    if isCombatBlocked() then
        return false
    end
    local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
    if not pet or not Playdate.IsStageEligible(pet.stage) then
        return false
    end
    if state.activeCameo ~= nil then
        return false
    end
    local persistent = ns.Hooks and ns.Hooks.GetPersistentReaction and ns.Hooks.GetPersistentReaction() or nil
    if persistent and BUSY_REACTIONS[persistent] then
        return false
    end
    local anim = ns.ShellUI and ns.ShellUI.GetAnimator and ns.ShellUI.GetAnimator() or nil
    local curReact = anim and anim.GetCurrentReactionId and anim:GetCurrentReactionId() or nil
    if curReact and BUSY_REACTIONS[curReact] then
        return false
    end
    if ns.ShellUI and ns.ShellUI.CanHostVisit and not ns.ShellUI.CanHostVisit() then
        return false
    end
    if ns.RoamUI and ns.RoamUI.IsCeremonyActive and ns.RoamUI.IsCeremonyActive() then
        return false
    end
    return true
end

---Builds deterministic, symmetric cameo choreography so both peers agree on chat icons, RPS outcome, and shared toy.
---@param scene AzerotchiPlaydateScene
---@param seed number
---@param isInboundSync? boolean
---@param toyOverride? AzerotchiToyId
---@return { seed: integer, toyId?: AzerotchiToyId, chatBeats?: AzerotchiChatBeat[], rpsPlan?: AzerotchiRpsPlan }
function Playdate.BuildCameoPlan(scene, seed, isInboundSync, toyOverride)
    local nextInt, clamped = makeSeededRng(seed)
    local inbound = (isInboundSync == true)

    if scene == "toy" then
        ---@type AzerotchiToyId
        local chosenToy = "yarn_ball"
        if toyOverride and ns.Toys and ns.Toys.IsValid and ns.Toys.IsValid(toyOverride) then
            chosenToy = toyOverride
        else
            local unlocked = (ns.Store and ns.Store.GetUnlockedToys and ns.Store.GetUnlockedToys()) or {}
            if #unlocked > 0 then
                chosenToy = unlocked[nextInt(#unlocked)].id
            else
                local catalog = (ns.Assets and ns.Assets.TOY_CATALOG) or {}
                if #catalog > 0 then
                    chosenToy = catalog[nextInt(#catalog)].id
                end
            end
        end
        return { seed = clamped, toyId = chosenToy }
    end

    if scene == "chat" then
        local idx1 = nextInt(#CHAT_ICONS)
        local idx2 = nextInt(#CHAT_ICONS)
        if idx2 == idx1 then
            idx2 = (idx2 % #CHAT_ICONS) + 1
        end
        local idx3 = nextInt(#CHAT_ICONS)
        if idx3 == idx2 then
            idx3 = (idx3 % #CHAT_ICONS) + 1
        end
        ---@type AzerotchiChatBeat[]
        local beats = {
            { speaker = inbound and "visitor" or "host", icon = CHAT_ICONS[idx1] },
            { speaker = inbound and "host" or "visitor", icon = CHAT_ICONS[idx2] },
            { speaker = inbound and "visitor" or "host", icon = CHAT_ICONS[idx3] },
            { speaker = "both", icon = "heart" },
        }
        return { seed = clamped, chatBeats = beats }
    end

    if scene == "rps" then
        local initMove = RPS_MOVES[nextInt(#RPS_MOVES)]
        local peerMove = RPS_MOVES[nextInt(#RPS_MOVES)]
        local tiedFirst = (initMove == peerMove)
        local hostMove1 = inbound and peerMove or initMove
        local visitorMove1 = inbound and initMove or peerMove
        ---@type AzerotchiOverlayId?
        local hostMove2 = nil
        ---@type AzerotchiOverlayId?
        local visitorMove2 = nil
        local finalHost = hostMove1
        local finalVisitor = visitorMove1
        if tiedFirst then
            local initMove2 = RPS_MOVES[nextInt(#RPS_MOVES)]
            local peerMove2 = RPS_MOVES[nextInt(#RPS_MOVES)]
            hostMove2 = inbound and peerMove2 or initMove2
            visitorMove2 = inbound and initMove2 or peerMove2
            finalHost = hostMove2
            finalVisitor = visitorMove2
        end
        ---@type AzerotchiRpsPlan
        local rpsPlan = {
            tiedFirst = tiedFirst,
            hostMove1 = hostMove1,
            visitorMove1 = visitorMove1,
            hostMove2 = hostMove2,
            visitorMove2 = visitorMove2,
            outcome = scoreRps(finalHost, finalVisitor),
        }
        return { seed = clamped, rpsPlan = rpsPlan }
    end

    return { seed = clamped }
end

---@param now number
---@param seedOverride? number
local function scheduleNextVisit(now, seedOverride)
    local atCamp = (ns.Hooks and ns.Hooks.IsAtCampfire and ns.Hooks.IsAtCampfire()) == true
    local minSec = atCamp and Playdate.CAMPFIRE_VISIT_MIN_SECONDS or Playdate.VISIT_MIN_INTERVAL_SECONDS
    local maxSec = atCamp and Playdate.CAMPFIRE_VISIT_MAX_SECONDS or Playdate.VISIT_MAX_INTERVAL_SECONDS
    local span = math.max(1, maxSec - minSec + 1)
    local delay
    if seedOverride ~= nil then
        local nextInt = makeSeededRng(seedOverride)
        delay = minSec + (nextInt(span) - 1)
    else
        delay = math.random(minSec, maxSec)
    end
    state.nextVisitAt = now + delay
end

---@return number?
function Playdate.GetNextVisitAt()
    return state.nextVisitAt
end

---@param ts? number
function Playdate.SetNextVisitAtForTest(ts)
    state.nextVisitAt = ts
end

---@param peer AzerotchiPeerInfo
---@return string
local function formatPeerDesc(peer)
    local stageText = (peer.stage == STAGE.BABY and "Baby") or "Adult"
    local spInfo = (peer.species ~= "mystery") and ns.Species and ns.Species.Get and ns.Species.Get(peer.species) or nil
    local spLabel = (spInfo and spInfo.name) or "Mystery Companion"
    return peer.petName .. " (" .. peer.ownerName .. "'s " .. stageText .. " " .. spLabel .. ")"
end

---@return AzerotchiPlaydateCameo?
function Playdate.GetActiveCameo()
    return state.activeCameo
end

---@param ownedReaction? AzerotchiReactionId
local function clearOwnedHostReaction(ownedReaction)
    if not ownedReaction then
        return
    end
    local shellAnim = ns.ShellUI and ns.ShellUI.GetAnimator and ns.ShellUI.GetAnimator() or nil
    if shellAnim and shellAnim.GetCurrentReactionId and shellAnim:GetCurrentReactionId() == ownedReaction then
        shellAnim:ClearReaction()
    end
    local roamAnim = ns.RoamUI and ns.RoamUI.GetAnimator and ns.RoamUI.GetAnimator() or nil
    if roamAnim and roamAnim.GetCurrentReactionId and roamAnim:GetCurrentReactionId() == ownedReaction then
        roamAnim:ClearReaction()
    end
    if ns.Hooks and ns.Hooks.SyncPersistentReaction then
        ns.Hooks.SyncPersistentReaction()
    end
end

function Playdate.CancelActiveCameo()
    local prev = state.activeCameo
    local ownedReaction = prev and prev.hostReaction or nil
    state.activeCameo = nil
    state.activeHostPet = nil
    state.activePeer = nil
    if prev then
        local ts = (ns.Store and ns.Store.Now and ns.Store.Now()) or 0
        if not state.nextVisitAt or state.nextVisitAt < ts + Playdate.RETRY_DELAY_SECONDS then
            state.nextVisitAt = ts + Playdate.RETRY_DELAY_SECONDS
        end
    end
    if ns.ShellUI and ns.ShellUI.StopVisitorCameo then
        ns.ShellUI.StopVisitorCameo()
    end
    clearOwnedHostReaction(ownedReaction)
end

---@param peer AzerotchiPeerInfo
---@param opts? { scene?: AzerotchiPlaydateScene, toyId?: AzerotchiToyId, seed?: integer, now?: number, syncPeer?: boolean, isInboundSync?: boolean }
---@return boolean started
function Playdate.StartVisit(peer, opts)
    if type(peer) ~= "table" or not Playdate.IsStageEligible(peer.stage) then
        return false
    end
    if not Playdate.CanStartPlaydate() then
        return false
    end
    local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
    if not pet then
        return false
    end
    if ns.Toys and ns.Toys.CancelSoloPlay then
        ns.Toys.CancelSoloPlay()
    end

    local ts = (opts and opts.now) or (ns.Store and ns.Store.Now and ns.Store.Now()) or 0
    local rawSeed = (opts and type(opts.seed) == "number") and opts.seed or math.random(1, 2147483646)
    local nextInt, clampedSeed = makeSeededRng(rawSeed)
    local isInboundSync = (opts and opts.isInboundSync == true) or false

    ---@type AzerotchiPlaydateScene
    local chosenScene
    if opts and type(opts.scene) == "string" and Playdate.SCENES[opts.scene] then
        chosenScene = opts.scene
    else
        local hostAtCamp = (ns.Hooks and ns.Hooks.IsAtCampfire and ns.Hooks.IsAtCampfire()) == true
        if hostAtCamp and nextInt(100) <= 65 then
            chosenScene = "campfire"
        else
            chosenScene = STANDARD_SCENES[nextInt(#STANDARD_SCENES)]
        end
    end

    local cfg = Playdate.SCENES[chosenScene] or Playdate.SCENES.chat
    local plan = Playdate.BuildCameoPlan(chosenScene, clampedSeed, isInboundSync, opts and opts.toyId or nil)

    local wasRoaming = (ns.RoamUI and ns.RoamUI.IsUncontained and ns.RoamUI.IsUncontained()) == true
    if wasRoaming and ns.RoamUI and ns.RoamUI.Contain then
        ns.RoamUI.Contain(C.CONTAIN_REASON.VISIT, ts)
    end

    local hostReaction = cfg.hostReaction
    local visitorReaction = cfg.visitorReaction
    if chosenScene == "toy" and ns.Toys and ns.Toys.GetVisitReaction then
        local toyReaction = ns.Toys.GetVisitReaction(plan.toyId)
        hostReaction = toyReaction
        visitorReaction = toyReaction
    end

    ---@type AzerotchiPlaydateCameo
    local cameo = {
        ownerKey = peer.ownerKey,
        ownerName = peer.ownerName,
        species = peer.species,
        unknownSpecies = peer.unknownSpecies == true,
        stage = peer.stage,
        petName = peer.petName,
        cosmetic = peer.cosmetic,
        scene = chosenScene,
        seed = plan.seed,
        toyId = plan.toyId,
        duration = cfg.duration,
        hostReaction = hostReaction,
        visitorReaction = visitorReaction,
        startedAt = ts,
        resumeRoamAfter = wasRoaming,
        chatBeats = plan.chatBeats,
        rpsPlan = plan.rpsPlan,
    }
    state.activeCameo = cameo
    state.activeHostPet = pet
    state.activePeer = peer

    if ns.ShellUI and ns.ShellUI.StartVisitorCameo then
        ns.ShellUI.StartVisitorCameo(cameo)
    end
    if ns.Sound and ns.Sound.Play then
        ns.Sound.Play("playdate_arrive", { cooldownKey = "playdate_arrive" })
    end

    local shouldSync = (opts == nil) or (opts.syncPeer ~= false and not isInboundSync)
    if shouldSync and ns.Comm and ns.Comm.SendPeerPacket then
        local syncFields = plan.toyId
            and { chosenScene, tostring(plan.seed), plan.toyId }
            or { chosenScene, tostring(plan.seed) }
        ns.Comm.SendPeerPacket(peer.ownerKey, "VISIT_SYNC", syncFields, ts)
    end
    return true
end

---@param peer AzerotchiPeerInfo
---@param scene? AzerotchiPlaydateScene
---@param now? number
---@param toyId? AzerotchiToyId
---@return boolean started
function Playdate.StartLocalCameo(peer, scene, now, toyId)
    return Playdate.StartVisit(peer, {
        scene = scene,
        toyId = toyId,
        now = now,
        syncPeer = false,
    })
end

---@param now? number
---@return boolean dismissed
function Playdate.SendVisitorHome(now)
    if not state.activeCameo then
        return false
    end
    local ts = now or (ns.Store and ns.Store.Now and ns.Store.Now()) or 0
    state.activeCameo.dismissedEarly = true
    if ns.Sound and ns.Sound.Play then
        ns.Sound.Play("portal_in", { manual = true, cooldownKey = "portal_in" })
    end
    if ns.ShellUI and ns.ShellUI.DismissVisitorCameo then
        ns.ShellUI.DismissVisitorCameo()
    else
        Playdate.OnCameoFinished(ts)
    end
    return true
end

---@param now? number
---@param seedOverride? number
---@return boolean started
function Playdate.TriggerRandomVisit(now, seedOverride)
    local ts = now or (ns.Store and ns.Store.Now and ns.Store.Now()) or 0
    if not Playdate.CanStartPlaydate() then
        return false
    end
    local eligible = Playdate.GetEligiblePeers(ts)
    if #eligible == 0 then
        return false
    end
    local rawSeed = (type(seedOverride) == "number") and seedOverride or math.random(1, 2147483646)
    local nextInt, clampedSeed = makeSeededRng(rawSeed)
    local peer = eligible[nextInt(#eligible)]
    return Playdate.StartVisit(peer, {
        seed = clampedSeed,
        now = ts,
    })
end

---@param _dt? number
---@param now? number
function Playdate.Tick(_dt, now)
    if state.activeCameo ~= nil then
        return
    end
    if ns.Comm and ns.Comm.GetSocialMode and ns.Comm.GetSocialMode() == "off" then
        return
    end
    local ts = now or (ns.Store and ns.Store.Now and ns.Store.Now()) or 0
    if state.nextVisitAt == nil then
        scheduleNextVisit(ts)
        return
    end
    if ts < state.nextVisitAt then
        return
    end
    if state.lastVisitEndedAt and (ts - state.lastVisitEndedAt) < Playdate.POST_VISIT_COOLDOWN_SECONDS then
        state.nextVisitAt = state.lastVisitEndedAt + Playdate.POST_VISIT_COOLDOWN_SECONDS
        return
    end
    if not Playdate.CanStartPlaydate() then
        state.nextVisitAt = ts + Playdate.RETRY_DELAY_SECONDS
        return
    end
    if not Playdate.TriggerRandomVisit(ts) then
        state.nextVisitAt = ts + Playdate.RETRY_DELAY_SECONDS
    end
end

---@param ownerKey string
---@param fields string[]
---@param _ string
---@param ts number
local function onVisitSyncMessage(ownerKey, fields, _, ts)
    if Safe.IsSecret(ownerKey) or type(ownerKey) ~= "string" or ownerKey == "" then
        return
    end
    local peer = ns.Comm and ns.Comm.GetPeer and ns.Comm.GetPeer(ownerKey, ts) or nil
    if not peer or not Playdate.IsStageEligible(peer.stage) then
        return
    end
    if not Playdate.CanStartPlaydate() then
        return
    end
    if state.lastVisitEndedAt and (ts - state.lastVisitEndedAt) < Playdate.POST_VISIT_COOLDOWN_SECONDS then
        return
    end
    local lowerKey = string.lower(ownerKey)
    local lastIn = state.lastInboundVisitByPeer[lowerKey] or -9999
    if (ts - lastIn) < Playdate.INBOUND_VISIT_COOLDOWN_SECONDS then
        return
    end

    local rawScene = fields and fields[1] or nil
    local rawSeed = fields and fields[2] or nil
    local rawToyId = fields and fields[3] or nil
    if Safe.IsSecret(rawScene) or Safe.IsSecret(rawSeed) or Safe.IsSecret(rawToyId) then
        return
    end
    if type(rawScene) ~= "string" or not Playdate.SCENES[rawScene] then
        return
    end
    local seedNum = tonumber(rawSeed)
    if not seedNum or seedNum ~= seedNum or seedNum == math.huge or seedNum == -math.huge then
        return
    end
    ---@type AzerotchiToyId?
    local syncedToyId = nil
    if rawScene == "toy" and type(rawToyId) == "string" and ns.Toys and ns.Toys.IsValid and ns.Toys.IsValid(rawToyId) then
        syncedToyId = rawToyId
    end

    local started = Playdate.StartVisit(peer, {
        scene = rawScene,
        toyId = syncedToyId,
        seed = math.floor(seedNum),
        now = ts,
        syncPeer = false,
        isInboundSync = true,
    })
    if started then
        state.lastInboundVisitByPeer[lowerKey] = ts
    end
end

function Playdate.Init()
    if state.initialized then
        return
    end
    state.initialized = true

    if ns.Comm and ns.Comm.RegisterMessageHandler then
        ns.Comm.RegisterMessageHandler("VISIT_SYNC", onVisitSyncMessage)
    end

    if ns.Events then
        local function cancelOnBusy()
            Playdate.CancelActiveCameo()
        end
        ns.Events.On(EV.ON_COMBAT_START, cancelOnBusy)
        ns.Events.On(EV.ON_DEATH, cancelOnBusy)
        ns.Events.On(EV.ON_CRAFTING, cancelOnBusy)
        ns.Events.On(EV.ON_GATHERING, cancelOnBusy)
        ns.Events.On(EV.ON_FLIGHT_START, cancelOnBusy)
        ns.Events.On(EV.ON_TRANSPORT_ZONE, cancelOnBusy)
        ns.Events.On(EV.ON_SWIM_START, cancelOnBusy)
        ns.Events.On(EV.ON_HEARTHSTONE, cancelOnBusy)
        ns.Events.On(EV.ON_SLEEP, cancelOnBusy)
        ns.Events.On(EV.ON_EATING, cancelOnBusy)
        ns.Events.On(EV.ON_DRINKING, cancelOnBusy)
        ns.Events.On(EV.ON_FALLING, cancelOnBusy)
        ns.Events.On(EV.ON_SICK_CHANGED, function(_, isSick)
            if isSick == true then
                Playdate.CancelActiveCameo()
            end
        end)
        ns.Events.On(EV.ON_REACTION, function(reactId)
            if Playdate.IsBusyReaction(reactId) then
                Playdate.CancelActiveCameo()
            end
        end)
        ns.Events.On(EV.ON_CARE, function(_, action)
            if action == C.CARE.FEED or action == C.CARE.NAP then
                Playdate.CancelActiveCameo()
            end
        end)
        ns.Events.On(EV.ON_PET_HATCHED, cancelOnBusy)
        ns.Events.On(EV.ON_PET_EVOLVED, cancelOnBusy)
        ns.Events.On(EV.ON_ACTIVE_PET_CHANGED, cancelOnBusy)
        ns.Events.On(EV.ON_PET_RELEASED, function(releasedPet)
            if not state.activeCameo then
                return
            end
            local active = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
            if not active or not state.activeHostPet or (type(releasedPet) == "table" and releasedPet.id == state.activeHostPet.id) or active.id ~= state.activeHostPet.id then
                Playdate.CancelActiveCameo()
            end
        end)
    end
end

---@param now? number
function Playdate.OnCameoFinished(now)
    local cameo = state.activeCameo
    local hostPet = state.activeHostPet
    local peer = state.activePeer
    state.activeCameo = nil
    state.activeHostPet = nil
    state.activePeer = nil
    if not cameo or not hostPet or not peer then
        return
    end
    local ts = now or (ns.Store and ns.Store.Now and ns.Store.Now()) or cameo.startedAt
    state.lastVisitEndedAt = ts

    -- Cozy zero-XP stat bump for hatched companions (never exploitable for leveling).
    hostPet.mood = math.min(100, math.max(0, (hostPet.mood or 0) + Playdate.VISIT_MOOD_GAIN))
    if cameo.scene == "snack" then
        hostPet.fullness = math.min(100, math.max(0, (hostPet.fullness or 0) + Playdate.SNACK_FULLNESS_GAIN))
    end
    local res = (ns.Sim and ns.Sim.AddGrowthXP) and ns.Sim.AddGrowthXP(hostPet, 0, ts) or nil
    if ns.OnPetUpdated then
        ns.OnPetUpdated(hostPet, res)
    end

    -- Only credit an RPS game/outcome once the deciding moves were actually revealed (or on natural completion in headless tests).
    local rpsCompleted = (cameo.scene == "rps") and (cameo.rpsRevealed == true or cameo.dismissedEarly ~= true)
    local rpsOutcome = (rpsCompleted and cameo.rpsPlan and cameo.rpsPlan.outcome) or nil
    local cfg = Playdate.SCENES[cameo.scene] or Playdate.SCENES.chat
    local toyDef = (cameo.scene == "toy" and cameo.toyId and ns.Assets and ns.Assets.GetToyDef)
        and ns.Assets.GetToyDef(cameo.toyId)
        or nil
    if ns.Store and ns.Store.AddLog then
        local peerDesc = formatPeerDesc(peer)
        local title = "Visit from " .. peer.petName .. "!"
        local baseLabel = (cameo.scene == "rps" and not rpsCompleted)
            and "visited briefly"
            or ((toyDef and toyDef.visitLabel) or cfg.label)
        local detail = (baseLabel:sub(1, 1):upper() .. baseLabel:sub(2)) .. " with " .. peerDesc
        if cameo.scene == "rps" and rpsOutcome then
            if rpsOutcome == "win" then
                detail = detail .. " (Won!)"
            elseif rpsOutcome == "loss" then
                detail = detail .. " (Lost!)"
            else
                detail = detail .. " (Tie!)"
            end
        end
        ns.Store.AddLog(hostPet, LOG_CAT.WORLD, title, detail, ts, Playdate.JOURNAL_DEDUPE_SECONDS)
    end

    if ns.Events then
        ns.Events.Emit(EV.ON_PLAYDATE_COMPLETE, hostPet, peer, cameo.scene, ts, rpsOutcome, cameo.toyId)
    end

    scheduleNextVisit(ts)

    if cameo.resumeRoamAfter and ns.RoamUI and ns.RoamUI.CanLeaveShell and ns.RoamUI.CanLeaveShell() then
        ns.RoamUI.LetOut(false)
    end
end

function Playdate.ResetStateForTest()
    state.activeCameo = nil
    state.activeHostPet = nil
    state.activePeer = nil
    state.nextVisitAt = nil
    state.lastVisitEndedAt = nil
    state.lastInboundVisitByPeer = {}
end
