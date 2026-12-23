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

Playdate.INVITE_TTL_SECONDS = 15
Playdate.ACTION_COOLDOWN_SECONDS = 10
Playdate.SOCIAL_INTERACTION_COOLDOWN_SECONDS = 30
Playdate.JOURNAL_DEDUPE_SECONDS = 300
Playdate.REMOTE_BOOP_MOOD_GAIN = 4
Playdate.REMOTE_TREAT_FULLNESS_GAIN = 5
Playdate.REMOTE_TREAT_MOOD_GAIN = 3

---@type table<AzerotchiPlaydateScene, { duration: number, hostReaction: AzerotchiReactionId, visitorReaction: AzerotchiReactionId, label: string }>
Playdate.SCENES = {
    wave = {
        duration = 6.0,
        hostReaction = "wave",
        visitorReaction = "wave",
        label = "waved hello",
    },
    snack = {
        duration = 6.5,
        hostReaction = "eat",
        visitorReaction = "eat",
        label = "shared a snack",
    },
    dance = {
        duration = 7.0,
        hostReaction = "dance",
        visitorReaction = "dance",
        label = "danced together",
    },
    campfire = {
        duration = 7.5,
        hostReaction = "campfire",
        visitorReaction = "campfire",
        label = "relaxed by the campfire",
    },
}

local BUSY_REACTIONS = {
    death = true,
    death_faint = true,
    evolve = true,
    hatch = true,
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
    pendingInvite = nil,
    activeCameo = nil,
    activeHostPet = nil,
    activePeer = nil,
    outgoingInvites = {},
    lastActionByPeer = {},
    lastBoopByPeer = {},
    lastTreatByPeer = {},
    lastInboundBoopByPeer = {},
    lastInboundTreatByPeer = {},
}

---@param scene any
---@param peer? AzerotchiPeerInfo
---@param hostPet? AzerotchiPet
---@return AzerotchiPlaydateScene
local function resolveScene(scene, peer, hostPet)
    local chosen = "wave"
    if type(scene) == "string" and Playdate.SCENES[scene] then
        chosen = scene
    else
        local hostAtCamp = ns.Hooks and ns.Hooks.IsAtCampfire and ns.Hooks.IsAtCampfire() or false
        if hostAtCamp and peer and peer.atCampfire then
            chosen = "campfire"
        end
    end
    -- Apply gentle egg restriction when EITHER participant is an Egg so both clients stay in sync.
    local hostIsEgg = hostPet and hostPet.stage == STAGE.EGG
    local peerIsEgg = peer and peer.stage == STAGE.EGG
    if (hostIsEgg or peerIsEgg) and chosen ~= "wave" and chosen ~= "campfire" then
        chosen = "wave"
    end
    return chosen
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

---@return boolean
function Playdate.CanStartPlaydate()
    if isCombatBlocked() then
        return false
    end
    local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
    if not pet then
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
    return true
end

---@param peer AzerotchiPeerInfo
---@return string
local function formatPeerDesc(peer)
    local stageText = (peer.stage == STAGE.EGG and "Egg")
        or (peer.stage == STAGE.BABY and "Baby")
        or "Adult"
    local spInfo = (peer.species ~= "mystery") and ns.Species and ns.Species.Get and ns.Species.Get(peer.species) or nil
    local spLabel = (spInfo and spInfo.name) or "Mystery Companion"
    return peer.petName .. " (" .. peer.ownerName .. "'s " .. stageText .. " " .. spLabel .. ")"
end

---@param now? number
---@return AzerotchiPeerInfo?
function Playdate.GetTargetPeer(now)
    if not (ns.Comm and ns.Comm.GetPeer) then
        return nil
    end
    if type(UnitIsPlayer) == "function" and UnitIsPlayer("target") ~= true then
        return nil
    end
    if type(UnitName) ~= "function" then
        return nil
    end
    local n, r = UnitName("target")
    if Safe.IsSecret(n) or type(n) ~= "string" or n == "" then
        return nil
    end
    local realm = (not Safe.IsSecret(r) and type(r) == "string" and r ~= "") and r or nil
    if realm then
        local peer = ns.Comm.GetPeer(n .. "-" .. realm, now)
        if peer then
            return peer
        end
    end
    return ns.Comm.GetPeer(n, now)
end

---@return AzerotchiPlaydateInvite?
function Playdate.GetPendingInvite()
    if not state.pendingInvite then
        return nil
    end
    local now = (ns.Store and ns.Store.Now and ns.Store.Now()) or 0
    if now > (state.pendingInvite.expiresAt or 0) then
        state.pendingInvite = nil
        if ns.ShellUI and ns.ShellUI.RefreshPlaydatePrompt then
            ns.ShellUI.RefreshPlaydatePrompt()
        end
        return nil
    end
    return state.pendingInvite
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
    if ns.ShellUI and ns.ShellUI.StopVisitorCameo then
        ns.ShellUI.StopVisitorCameo()
    end
    if ns.RoamUI and ns.RoamUI.StopVisitorCameo then
        ns.RoamUI.StopVisitorCameo()
    end
    clearOwnedHostReaction(ownedReaction)
end

function Playdate.DismissPendingInvite()
    state.pendingInvite = nil
    if ns.ShellUI and ns.ShellUI.RefreshPlaydatePrompt then
        ns.ShellUI.RefreshPlaydatePrompt()
    end
end

---@param peer AzerotchiPeerInfo
---@param scene? AzerotchiPlaydateScene
---@param now? number
---@return boolean started
function Playdate.StartLocalCameo(peer, scene, now)
    if type(peer) ~= "table" or not Playdate.CanStartPlaydate() then
        return false
    end
    local pet = ns.Store.GetActivePet()
    if not pet then
        return false
    end
    local ts = now or ns.Store.Now()
    local chosenScene = resolveScene(scene, peer, pet)
    local cfg = Playdate.SCENES[chosenScene] or Playdate.SCENES.wave

    local cameo = {
        ownerKey = peer.ownerKey,
        ownerName = peer.ownerName,
        species = peer.species,
        unknownSpecies = peer.unknownSpecies == true,
        stage = peer.stage,
        petName = peer.petName,
        cosmetic = peer.cosmetic,
        scene = chosenScene,
        duration = cfg.duration,
        hostReaction = cfg.hostReaction,
        visitorReaction = cfg.visitorReaction,
        startedAt = ts,
    }
    state.activeCameo = cameo
    state.activeHostPet = pet
    state.activePeer = peer

    local roaming = ns.RoamUI and ns.RoamUI.IsUncontained and ns.RoamUI.IsUncontained() or false
    if roaming and ns.RoamUI and ns.RoamUI.StartVisitorCameo then
        -- Campfire is a shell-only diorama scene; fall back to wave on roaming perches.
        if cameo.scene == "campfire" then
            cameo.scene = "wave"
            cameo.hostReaction = "wave"
            cameo.visitorReaction = "wave"
        end
        ns.RoamUI.StartVisitorCameo(cameo)
    elseif ns.ShellUI and ns.ShellUI.StartVisitorCameo then
        ns.ShellUI.StartVisitorCameo(cameo)
    end

    if ns.Sound and ns.Sound.Play then
        ns.Sound.Play("button", { now = ts })
    end
    return true
end

---@param ownerKey string
---@param now? number
---@return boolean sent
function Playdate.BoopPeer(ownerKey, now)
    if not ns.Comm or not ownerKey or ownerKey == "" then
        return false
    end
    local ts = now or ns.Store.Now()
    local peer = ns.Comm.GetPeer and ns.Comm.GetPeer(ownerKey, ts) or nil
    if not peer then
        return false
    end
    local lastAt = state.lastBoopByPeer[ownerKey] or -9999
    if (ts - lastAt) < Playdate.SOCIAL_INTERACTION_COOLDOWN_SECONDS then
        return false
    end
    local sent = ns.Comm.SendPacket("WHISPER", "BOOP", {}, ownerKey, ts)
    if sent then
        state.lastBoopByPeer[ownerKey] = ts
        local hostPet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
        if ns.Events then
            ns.Events.Emit(EV.ON_SOCIAL_BOOP_SENT, hostPet, peer, ts)
        end
    end
    return sent
end

---@param ownerKey string
---@param now? number
---@return boolean sent
function Playdate.TreatPeer(ownerKey, now)
    if not ns.Comm or not ownerKey or ownerKey == "" then
        return false
    end
    local ts = now or ns.Store.Now()
    local peer = ns.Comm.GetPeer and ns.Comm.GetPeer(ownerKey, ts) or nil
    if not peer then
        return false
    end
    local lastAt = state.lastTreatByPeer[ownerKey] or -9999
    if (ts - lastAt) < Playdate.SOCIAL_INTERACTION_COOLDOWN_SECONDS then
        return false
    end
    local sent = ns.Comm.SendPacket("WHISPER", "TREAT", {}, ownerKey, ts)
    if sent then
        state.lastTreatByPeer[ownerKey] = ts
        local hostPet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
        if ns.Events then
            ns.Events.Emit(EV.ON_SOCIAL_TREAT_SENT, hostPet, peer, ts)
        end
    end
    return sent
end

---@param ownerKey string
---@param now? number
---@return boolean sent
function Playdate.WavePeer(ownerKey, now)
    if not ns.Comm or not ownerKey or ownerKey == "" then
        return false
    end
    local ts = now or ns.Store.Now()
    local lastAt = state.lastActionByPeer[ownerKey] or -9999
    if (ts - lastAt) < Playdate.ACTION_COOLDOWN_SECONDS then
        return false
    end
    local sent = ns.Comm.SendPacket("WHISPER", "WAVE", { "wave" }, ownerKey, ts)
    if sent then
        state.lastActionByPeer[ownerKey] = ts
        local peer = ns.Comm.GetPeer(ownerKey, ts)
        if peer then
            Playdate.StartLocalCameo(peer, "wave", ts)
        end
    end
    return sent
end

---@param now? number
---@return boolean sent
function Playdate.WaveTarget(now)
    local peer = Playdate.GetTargetPeer(now)
    if not peer then
        return false
    end
    return Playdate.WavePeer(peer.ownerKey, now)
end

---@param ownerKey string
---@param scene? AzerotchiPlaydateScene
---@param now? number
---@return boolean sent
function Playdate.InvitePeer(ownerKey, scene, now)
    if not ns.Comm or not ownerKey or ownerKey == "" then
        return false
    end
    local ts = now or ns.Store.Now()
    local lastAt = state.lastActionByPeer[ownerKey] or -9999
    if (ts - lastAt) < Playdate.ACTION_COOLDOWN_SECONDS then
        return false
    end
    local peer = ns.Comm.GetPeer(ownerKey, ts)
    local hostPet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
    local chosen = resolveScene(scene, peer, hostPet)
    local sent = ns.Comm.SendPacket("WHISPER", "PLAYDATE_INV", { chosen }, ownerKey, ts)
    if sent then
        state.lastActionByPeer[ownerKey] = ts
        state.outgoingInvites[ownerKey] = {
            scene = chosen,
            expiresAt = ts + Playdate.INVITE_TTL_SECONDS,
        }
    end
    return sent
end

---@param now? number
---@return boolean accepted
function Playdate.AcceptPendingInvite(now)
    local inv = Playdate.GetPendingInvite()
    if not inv then
        return false
    end
    if not Playdate.CanStartPlaydate() then
        return false
    end
    local ts = now or ns.Store.Now()
    local peer = ns.Comm and ns.Comm.GetPeer and ns.Comm.GetPeer(inv.ownerKey, ts) or nil
    if not peer then
        Playdate.DismissPendingInvite()
        return false
    end

    local hostPet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
    local chosen = resolveScene(inv.scene, peer, hostPet)
    local sent = false
    if inv.kind == "wave" then
        sent = ns.Comm.SendPacket("WHISPER", "WAVE", { "wave" }, inv.ownerKey, ts, { force = true })
    else
        sent = ns.Comm.SendPacket("WHISPER", "PLAYDATE_ACC", { chosen }, inv.ownerKey, ts, { force = true })
    end
    if not sent then
        return false
    end

    state.pendingInvite = nil
    if ns.ShellUI and ns.ShellUI.RefreshPlaydatePrompt then
        ns.ShellUI.RefreshPlaydatePrompt()
    end
    return Playdate.StartLocalCameo(peer, (inv.kind == "wave") and "wave" or chosen, ts)
end

---@param ownerKey string
---@param kind "wave"|"invite"
---@param scene AzerotchiPlaydateScene
---@param ts number
local function setPendingPrompt(ownerKey, kind, scene, ts)
    local peer = ns.Comm and ns.Comm.GetPeer and ns.Comm.GetPeer(ownerKey, ts) or nil
    if not peer then
        return
    end
    state.pendingInvite = {
        ownerKey = ownerKey,
        ownerName = peer.ownerName,
        petName = peer.petName,
        kind = kind,
        scene = scene,
        peer = peer,
        receivedAt = ts,
        expiresAt = ts + Playdate.INVITE_TTL_SECONDS,
    }
    if ns.ShellUI and ns.ShellUI.RefreshPlaydatePrompt then
        ns.ShellUI.RefreshPlaydatePrompt()
    end
end

---@param ownerKey string
---@param fields string[]
---@param _ string
---@param ts number
local function onWaveMessage(ownerKey, fields, _, ts)
    local peer = ns.Comm and ns.Comm.GetPeer and ns.Comm.GetPeer(ownerKey, ts) or nil
    if not peer then
        return
    end
    local hostPet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
    local scene = resolveScene(fields and fields[1], peer, hostPet)
    if Playdate.CanStartPlaydate() and not state.activeCameo then
        Playdate.StartLocalCameo(peer, scene, ts)
    end
    if not isCombatBlocked() then
        setPendingPrompt(ownerKey, "wave", "wave", ts)
    end
end

---@param ownerKey string
---@param fields string[]
---@param _ string
---@param ts number
local function onInviteMessage(ownerKey, fields, _, ts)
    local peer = ns.Comm and ns.Comm.GetPeer and ns.Comm.GetPeer(ownerKey, ts) or nil
    if not peer or isCombatBlocked() then
        return
    end
    local hostPet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
    local scene = resolveScene(fields and fields[1], peer, hostPet)
    setPendingPrompt(ownerKey, "invite", scene, ts)
end

---@param ownerKey string
---@param fields string[]
---@param _ string
---@param ts number
local function onAcceptMessage(ownerKey, fields, _, ts)
    local outgoing = state.outgoingInvites[ownerKey]
    if not outgoing or ts > (outgoing.expiresAt or 0) then
        state.outgoingInvites[ownerKey] = nil
        return
    end
    state.outgoingInvites[ownerKey] = nil

    local peer = ns.Comm and ns.Comm.GetPeer and ns.Comm.GetPeer(ownerKey, ts) or nil
    if not peer then
        return
    end
    local hostPet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
    local scene = resolveScene((fields and fields[1]) or outgoing.scene, peer, hostPet)
    Playdate.StartLocalCameo(peer, scene, ts)
end

---@param ownerKey string
---@param kind "boop"|"treat"
---@param ts number
local function handleInboundSocialInteraction(ownerKey, kind, ts)
    local peer = ns.Comm and ns.Comm.GetPeer and ns.Comm.GetPeer(ownerKey, ts) or nil
    if not peer or isCombatBlocked() then
        return
    end
    local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
    if not pet then
        return
    end

    local cdMap = (kind == "treat") and state.lastInboundTreatByPeer or state.lastInboundBoopByPeer
    local lastAt = cdMap[ownerKey] or -9999
    if (ts - lastAt) < Playdate.SOCIAL_INTERACTION_COOLDOWN_SECONDS then
        return
    end
    cdMap[ownerKey] = ts

    -- Cozy zero-XP stat bump for hatched companions only (never exploitable for leveling).
    if pet.stage ~= STAGE.EGG then
        if kind == "treat" then
            pet.fullness = math.min(100, math.max(0, (pet.fullness or 0) + Playdate.REMOTE_TREAT_FULLNESS_GAIN))
            pet.mood = math.min(100, math.max(0, (pet.mood or 0) + Playdate.REMOTE_TREAT_MOOD_GAIN))
        else
            pet.mood = math.min(100, math.max(0, (pet.mood or 0) + Playdate.REMOTE_BOOP_MOOD_GAIN))
        end
        if ns.OnPetUpdated then
            ns.OnPetUpdated(pet)
        end
        if Playdate.CanStartPlaydate() and not state.activeCameo then
            local reactId = (kind == "treat") and "eat" or "pet_boop"
            if ns.Events then
                ns.Events.Emit(EV.ON_REACTION, reactId)
            end
            if ns.Sound and ns.Sound.PlayVoice then
                ns.Sound.PlayVoice((kind == "treat") and "eat" or "happy", { pet = pet, now = ts })
            end
        end
    end

    if ns.Print then
        if kind == "treat" then
            ns.Print(peer.ownerName .. " sent " .. pet.name .. " a treat!")
        else
            ns.Print(peer.ownerName .. " booped " .. pet.name .. "!")
        end
    end

    if ns.Store and ns.Store.AddLog then
        local title = (kind == "treat")
            and ("Treat from " .. peer.ownerName .. "!")
            or ("Booped by " .. peer.ownerName .. "!")
        local detail = (kind == "treat")
            and (peer.ownerName .. " shared a cozy treat with " .. pet.name)
            or (peer.ownerName .. " sent a friendly boop to " .. pet.name)
        ns.Store.AddLog(pet, LOG_CAT.WORLD, title, detail, ts, Playdate.JOURNAL_DEDUPE_SECONDS)
    end

    if ns.Events then
        ns.Events.Emit(EV.ON_SOCIAL_INTERACTION_RECEIVED, pet, peer, kind, ts)
    end
end

---@param ownerKey string
---@param _ string[]
---@param __ string
---@param ts number
local function onBoopMessage(ownerKey, _, __, ts)
    handleInboundSocialInteraction(ownerKey, "boop", ts)
end

---@param ownerKey string
---@param _ string[]
---@param __ string
---@param ts number
local function onTreatMessage(ownerKey, _, __, ts)
    handleInboundSocialInteraction(ownerKey, "treat", ts)
end

function Playdate.Init()
    if state.initialized then
        return
    end
    state.initialized = true

    if ns.Comm and ns.Comm.RegisterMessageHandler then
        ns.Comm.RegisterMessageHandler("WAVE", onWaveMessage)
        ns.Comm.RegisterMessageHandler("PLAYDATE_INV", onInviteMessage)
        ns.Comm.RegisterMessageHandler("PLAYDATE_ACC", onAcceptMessage)
        ns.Comm.RegisterMessageHandler("BOOP", onBoopMessage)
        ns.Comm.RegisterMessageHandler("TREAT", onTreatMessage)
    end

    if ns.Events then
        local function cancelOnBusy()
            Playdate.CancelActiveCameo()
            Playdate.DismissPendingInvite()
        end
        ns.Events.On(EV.ON_COMBAT_START, cancelOnBusy)
        ns.Events.On(EV.ON_DEATH, cancelOnBusy)
        ns.Events.On(EV.ON_CRAFTING, cancelOnBusy)
        ns.Events.On(EV.ON_GATHERING, cancelOnBusy)
        ns.Events.On(EV.ON_PET_HATCHED, cancelOnBusy)
        ns.Events.On(EV.ON_PET_EVOLVED, cancelOnBusy)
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
    local cfg = Playdate.SCENES[cameo.scene] or Playdate.SCENES.wave
    if ns.Store and ns.Store.AddLog then
        local peerDesc = formatPeerDesc(peer)
        local title = (cameo.scene == "wave")
            and ("Waved at " .. peer.petName .. "!")
            or ("Playdate with " .. peer.petName .. "!")
        local detail = (cfg.label:sub(1, 1):upper() .. cfg.label:sub(2)) .. " with " .. peerDesc
        ns.Store.AddLog(hostPet, LOG_CAT.WORLD, title, detail, ts, Playdate.JOURNAL_DEDUPE_SECONDS)
    end
    if ns.Events then
        ns.Events.Emit(EV.ON_PLAYDATE_COMPLETE, hostPet, peer, cameo.scene, ts)
    end
end

function Playdate.ResetStateForTest()
    state.pendingInvite = nil
    state.activeCameo = nil
    state.activeHostPet = nil
    state.activePeer = nil
    state.outgoingInvites = {}
    state.lastActionByPeer = {}
    state.lastBoopByPeer = {}
    state.lastTreatByPeer = {}
    state.lastInboundBoopByPeer = {}
    state.lastInboundTreatByPeer = {}
end
