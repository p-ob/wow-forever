---@type string, AzerotchiNS
local _, ns = ...

local C = ns.C
local EV = C.EVENT
local STAGE = C.STAGE
local LOG_CAT = C.LOG_CATEGORY

---@type AzerotchiPlaydateModule
---@diagnostic disable-next-line: missing-fields
local Playdate = {}
ns.Playdate = Playdate

Playdate.INVITE_TTL_SECONDS = 15
Playdate.ACTION_COOLDOWN_SECONDS = 10
Playdate.JOURNAL_DEDUPE_SECONDS = 300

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
    lastActionByPeer = {},
}

---@param scene any
---@return AzerotchiPlaydateScene
local function resolveScene(scene, peer)
    if type(scene) == "string" and Playdate.SCENES[scene] then
        return scene
    end
    local hostAtCamp = ns.Hooks and ns.Hooks.IsAtCampfire and ns.Hooks.IsAtCampfire() or false
    if hostAtCamp and peer and peer.atCampfire then
        return "campfire"
    end
    return "wave"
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

function Playdate.CancelActiveCameo()
    state.activeCameo = nil
    if ns.ShellUI and ns.ShellUI.StopVisitorCameo then
        ns.ShellUI.StopVisitorCameo()
    end
    if ns.RoamUI and ns.RoamUI.StopVisitorCameo then
        ns.RoamUI.StopVisitorCameo()
    end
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
    local chosenScene = resolveScene(scene, peer)
    -- Eggs only play gentle wave/campfire cameos so they never try to dance or snack.
    if pet.stage == STAGE.EGG and chosenScene ~= "wave" and chosenScene ~= "campfire" then
        chosenScene = "wave"
    end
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

    if ns.Store and ns.Store.AddLog then
        local peerDesc = formatPeerDesc(peer)
        local title = (chosenScene == "wave")
            and ("Waved at " .. peer.petName .. "!")
            or ("Playdate with " .. peer.petName .. "!")
        local detail = (cfg.label:sub(1, 1):upper() .. cfg.label:sub(2)) .. " with " .. peerDesc
        ns.Store.AddLog(pet, LOG_CAT.WORLD, title, detail, ts, Playdate.JOURNAL_DEDUPE_SECONDS)
    end

    if ns.Sound and ns.Sound.Play then
        ns.Sound.Play("button", { now = ts })
    end

    if ns.Events then
        ns.Events.Emit(EV.ON_PLAYDATE_COMPLETE, pet, peer, chosenScene, ts)
    end
    return true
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
    local chosen = resolveScene(scene, peer)
    local sent = ns.Comm.SendPacket("WHISPER", "PLAYDATE_INV", { chosen }, ownerKey, ts)
    if sent then
        state.lastActionByPeer[ownerKey] = ts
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
    local ts = now or ns.Store.Now()
    state.pendingInvite = nil
    if ns.ShellUI and ns.ShellUI.RefreshPlaydatePrompt then
        ns.ShellUI.RefreshPlaydatePrompt()
    end

    local peer = ns.Comm and ns.Comm.GetPeer and ns.Comm.GetPeer(inv.ownerKey, ts) or inv.peer
    if not peer then
        return false
    end

    if inv.kind == "wave" then
        if ns.Comm then
            ns.Comm.SendPacket("WHISPER", "WAVE", { "wave" }, inv.ownerKey, ts, { force = true })
        end
        return Playdate.StartLocalCameo(peer, "wave", ts)
    end

    if ns.Comm then
        ns.Comm.SendPacket("WHISPER", "PLAYDATE_ACC", { inv.scene }, inv.ownerKey, ts, { force = true })
    end
    return Playdate.StartLocalCameo(peer, inv.scene, ts)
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
    local scene = resolveScene(fields and fields[1], peer)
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
    local scene = resolveScene(fields and fields[1], peer)
    setPendingPrompt(ownerKey, "invite", scene, ts)
end

---@param ownerKey string
---@param fields string[]
---@param _ string
---@param ts number
local function onAcceptMessage(ownerKey, fields, _, ts)
    local peer = ns.Comm and ns.Comm.GetPeer and ns.Comm.GetPeer(ownerKey, ts) or nil
    if not peer then
        return
    end
    local scene = resolveScene(fields and fields[1], peer)
    Playdate.StartLocalCameo(peer, scene, ts)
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
    end

    if ns.Events then
        ns.Events.On(EV.ON_COMBAT_START, function()
            Playdate.CancelActiveCameo()
            Playdate.DismissPendingInvite()
        end)
        ns.Events.On(EV.ON_DEATH, function()
            Playdate.CancelActiveCameo()
            Playdate.DismissPendingInvite()
        end)
    end
end

function Playdate.OnCameoFinished()
    state.activeCameo = nil
end

function Playdate.ResetStateForTest()
    state.pendingInvite = nil
    state.activeCameo = nil
    state.lastActionByPeer = {}
end
