---@type string, AzerotchiNS
local _, ns = ...

local C = ns.C
local EV = C.EVENT
local STAGE = C.STAGE
local MOOD = C.MOOD
local Safe = POBCore.Safe

---@type AzerotchiCommModule
---@diagnostic disable-next-line: missing-fields
local Comm = {}
ns.Comm = Comm

Comm.PREFIX = "AZEROTCHI1"
Comm.PROTOCOL_VERSION = 1
Comm.PEER_TTL_SECONDS = 300
Comm.HEARTBEAT_INTERVAL_SECONDS = 180
Comm.BROADCAST_COOLDOWN_SECONDS = 15
Comm.WHISPER_COOLDOWN_SECONDS = 3
Comm.INBOUND_PEER_COOLDOWN_SECONDS = 1.5
Comm.MAX_MESSAGE_BYTES = 240

local VALID_STAGES = {
    [STAGE.EGG] = true,
    [STAGE.BABY] = true,
    [STAGE.ADULT] = true,
}

local VALID_MOODS = {
    [MOOD.GRUMPY] = true,
    [MOOD.SLEEPY] = true,
    [MOOD.HUNGRY] = true,
    [MOOD.HAPPY] = true,
    [MOOD.CONTENT] = true,
}

local ALLOWED_CHANNELS = {
    PARTY = true,
    RAID = true,
    GUILD = true,
    WHISPER = true,
}

local PRESENCE_CHANNELS = {
    PARTY = "group",
    RAID = "group",
    GUILD = "guild",
}

local state = {
    frameWired = false,
    registered = false,
    frame = nil,
    heartbeatTicker = nil,
    peers = {},
    lastBroadcastByChannel = {},
    lastWhisperByTarget = {},
    lastInboundBySender = {},
    handlers = {},
    groupChannel = nil,
    groupRoster = {},
}

---@param v any
---@return boolean
local function isSecret(v)
    return Safe.IsSecret(v)
end

---@param now? number
---@return number
local function getMonoNow(now)
    if type(now) == "number" then
        return now
    end
    if type(GetTime) == "function" then
        return GetTime()
    end
    return (ns.Store and ns.Store.Now and ns.Store.Now()) or 0
end

---@return AzerotchiSocialMode
function Comm.GetSocialMode()
    local s = ns.Store and ns.Store.GetSettings and ns.Store.GetSettings() or nil
    local mode = s and s.socialMode or "all"
    if mode == "all" or mode == "party" or mode == "off" then
        return mode
    end
    return "all"
end

---@return boolean
local function isInActiveCombat()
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
local function isOutboundSuppressed()
    if isInActiveCombat() then
        return true
    end
    if type(C_ChatInfo) == "table"
        and type(C_ChatInfo.InChatMessagingLockdown) == "function"
        and C_ChatInfo.InChatMessagingLockdown() == true
    then
        return true
    end
    return false
end

---@return string?
local function getCurrentGroupChannel()
    if type(IsInRaid) == "function" and IsInRaid() == true then
        return "RAID"
    end
    if type(IsInGroup) == "function" and IsInGroup() == true then
        return "PARTY"
    end
    return nil
end

---@param raw any
---@return string?
local function normalizeOwnerKey(raw)
    if isSecret(raw) or type(raw) ~= "string" then
        return nil
    end
    local trimmed = raw:match("^%s*(.-)%s*$") or ""
    if trimmed == "" then
        return nil
    end
    if string.find(trimmed, "-", 1, true) then
        return trimmed
    end
    local realm = (type(GetRealmName) == "function") and GetRealmName() or nil
    if not isSecret(realm) and type(realm) == "string" and realm ~= "" then
        return trimmed .. "-" .. realm
    end
    return trimmed
end

---Normalizes a unit's full chat identity from non-secret `UnitName(unit)` values
---(handling WoW: Forever's `First-Last` surname form as well as `Name-Realm`).
---@param unit string
---@return string[]
local function getUnitChatKeys(unit)
    local keys = {}
    if type(UnitName) ~= "function" then
        return keys
    end
    local n, r = UnitName(unit)
    if isSecret(n) or type(n) ~= "string" or n == "" then
        return keys
    end
    if isSecret(r) or type(r) ~= "string" then
        r = nil
    end
    if r and r ~= "" then
        keys[#keys + 1] = string.lower(n .. "-" .. r)
    end
    local realm = (type(GetRealmName) == "function") and GetRealmName() or nil
    if not isSecret(realm) and type(realm) == "string" and realm ~= "" then
        local realmKey = string.lower(n .. "-" .. realm)
        if keys[1] ~= realmKey then
            keys[#keys + 1] = realmKey
        end
    end
    if #keys == 0 then
        keys[1] = string.lower(n)
    end
    return keys
end

---@param ownerKey string
---@return boolean
local function isSelfSender(ownerKey)
    if not ownerKey or ownerKey == "" then
        return true
    end
    local lowerOwner = string.lower(ownerKey)
    local selfKeys = getUnitChatKeys("player")
    for i = 1, #selfKeys do
        if lowerOwner == selfKeys[i] then
            return true
        end
    end
    return false
end

---Builds a set of lowercase normalized chat keys for all current party/raid members (excluding self).
---@return table<string, boolean>
local function buildCurrentGroupRoster()
    local roster = {}
    local groupChan = getCurrentGroupChannel()
    if not groupChan then
        return roster
    end
    local count = (type(GetNumGroupMembers) == "function" and GetNumGroupMembers()) or 0
    if isSecret(count) or type(count) ~= "number" or count <= 0 then
        return roster
    end
    local prefix = (groupChan == "RAID") and "raid" or "party"
    local maxIdx = (groupChan == "RAID") and count or math.max(0, count - 1)
    for i = 1, maxIdx do
        local keys = getUnitChatKeys(prefix .. tostring(i))
        for j = 1, #keys do
            roster[keys[j]] = true
        end
    end
    return roster
end

---@param ownerKey string
---@return boolean
local function isCurrentGroupMember(ownerKey)
    if not getCurrentGroupChannel() then
        return false
    end
    local lowerOwner = string.lower(ownerKey)
    local roster = buildCurrentGroupRoster()
    if roster[lowerOwner] then
        return true
    end
    local peer = state.peers[ownerKey]
    if peer and peer.scopes and peer.scopes.group ~= nil then
        return true
    end
    return false
end

---@param channel string
---@param ownerKey? string
---@return boolean
local function isChannelAllowedByPrivacy(channel, ownerKey)
    if not ALLOWED_CHANNELS[channel] then
        return false
    end
    local mode = Comm.GetSocialMode()
    if mode == "off" then
        return false
    end
    if mode == "party" then
        if channel == "GUILD" then
            return false
        end
        if channel == "WHISPER" then
            if not ownerKey or not isCurrentGroupMember(ownerKey) then
                return false
            end
        end
    end
    return true
end

---@return boolean
local function ensurePrefixRegistered()
    if state.registered then
        return true
    end
    if type(C_ChatInfo) ~= "table" then
        return false
    end
    if type(C_ChatInfo.IsAddonMessagePrefixRegistered) == "function" then
        local okCheck, already = pcall(C_ChatInfo.IsAddonMessagePrefixRegistered, Comm.PREFIX)
        if okCheck and already == true then
            state.registered = true
            return true
        end
    end
    if type(C_ChatInfo.RegisterAddonMessagePrefix) == "function" then
        local ok, res = pcall(C_ChatInfo.RegisterAddonMessagePrefix, Comm.PREFIX)
        if ok and (res == true or res == 0) then
            state.registered = true
            return true
        end
        if type(C_ChatInfo.IsAddonMessagePrefixRegistered) == "function" then
            local okCheck, nowReg = pcall(C_ChatInfo.IsAddonMessagePrefixRegistered, Comm.PREFIX)
            if okCheck and nowReg == true then
                state.registered = true
                return true
            end
        end
    end
    return false
end

---@return boolean
function Comm.IsPrefixRegistered()
    return state.registered == true
end

---@param s any
---@return string
local function cleanWireField(s)
    if isSecret(s) or type(s) ~= "string" then
        return ""
    end
    local cleaned = s:gsub("[\t\r\n]", " ")
    return cleaned
end

---@param msgType string
---@param fields? string[]
---@return string?
function Comm.EncodePacket(msgType, fields)
    if type(msgType) ~= "string" or msgType == "" then
        return nil
    end
    local parts = { tostring(Comm.PROTOCOL_VERSION), cleanWireField(msgType) }
    if type(fields) == "table" then
        for i = 1, #fields do
            parts[#parts + 1] = cleanWireField(tostring(fields[i] or ""))
        end
    end
    local payload = table.concat(parts, "\t")
    if #payload > Comm.MAX_MESSAGE_BYTES then
        return nil
    end
    return payload
end

---@param payload any
---@return integer? version
---@return string? msgType
---@return string[]? fields
function Comm.DecodePacket(payload)
    if isSecret(payload) or type(payload) ~= "string" or payload == "" or #payload > Comm.MAX_MESSAGE_BYTES then
        return nil, nil, nil
    end
    local parts = {}
    local start = 1
    while true do
        local sep = string.find(payload, "\t", start, true)
        if not sep then
            parts[#parts + 1] = string.sub(payload, start)
            break
        end
        parts[#parts + 1] = string.sub(payload, start, sep - 1)
        start = sep + 1
    end
    if #parts < 2 then
        return nil, nil, nil
    end
    local ver = tonumber(parts[1])
    if ver ~= Comm.PROTOCOL_VERSION then
        return nil, nil, nil
    end
    local msgType = parts[2]
    if type(msgType) ~= "string" or msgType == "" then
        return nil, nil, nil
    end
    local fields = {}
    for i = 3, #parts do
        fields[#fields + 1] = parts[i]
    end
    return ver, msgType, fields
end

---@param rawCosmetic any
---@return string?
local function validateCosmeticId(rawCosmetic)
    if isSecret(rawCosmetic) or type(rawCosmetic) ~= "string" or rawCosmetic == "" then
        return nil
    end
    if ns.Milestones and ns.Milestones.GetCosmeticDef and ns.Milestones.GetCosmeticDef(rawCosmetic) then
        return rawCosmetic
    end
    return nil
end

---@param rawShell any
---@return string
local function validateShellFinish(rawShell)
    if not isSecret(rawShell) and type(rawShell) == "string" and rawShell ~= "" then
        local def = ns.Assets and ns.Assets.GetShellFinishDef and ns.Assets.GetShellFinishDef(rawShell) or nil
        if def and def.id == rawShell then
            return rawShell
        end
    end
    return "bronze"
end

---@param peer table
local function refreshPeerDerivedFields(peer)
    local gTs = peer.scopes and peer.scopes.group or nil
    local uTs = peer.scopes and peer.scopes.guild or nil
    if gTs and uTs then
        peer.lastSeenAt = math.max(gTs, uTs)
        peer.channel = (gTs >= uTs) and (peer.groupChannel or "PARTY") or "GUILD"
    elseif gTs then
        peer.lastSeenAt = gTs
        peer.channel = peer.groupChannel or "PARTY"
    elseif uTs then
        peer.lastSeenAt = uTs
        peer.channel = "GUILD"
    else
        peer.lastSeenAt = 0
    end
end

---@param peer table
---@return AzerotchiPeerInfo
local function copyPeer(peer)
    return {
        ownerKey = peer.ownerKey,
        ownerName = peer.ownerName,
        channel = peer.channel,
        inGroup = (peer.scopes and peer.scopes.group ~= nil) or false,
        inGuild = (peer.scopes and peer.scopes.guild ~= nil) or false,
        species = peer.species,
        unknownSpecies = peer.unknownSpecies == true,
        stage = peer.stage,
        petName = peer.petName,
        cosmetic = peer.cosmetic,
        shellFinish = peer.shellFinish,
        mood = peer.mood,
        atCampfire = peer.atCampfire == true,
        lastSeenAt = peer.lastSeenAt,
    }
end

---@param now? number
---@return integer removed
function Comm.PruneExpiredPeers(now)
    local ts = now or (ns.Store and ns.Store.Now and ns.Store.Now()) or 0
    local removed = 0
    for key, peer in pairs(state.peers) do
        local scopes = peer.scopes
        if scopes then
            if scopes.group and (ts - scopes.group) > Comm.PEER_TTL_SECONDS then
                scopes.group = nil
            end
            if scopes.guild and (ts - scopes.guild) > Comm.PEER_TTL_SECONDS then
                scopes.guild = nil
            end
            if not scopes.group and not scopes.guild then
                state.peers[key] = nil
                removed = removed + 1
            else
                refreshPeerDerivedFields(peer)
            end
        elseif (ts - (peer.lastSeenAt or 0)) > Comm.PEER_TTL_SECONDS then
            state.peers[key] = nil
            removed = removed + 1
        end
    end
    if removed > 0 and ns.Events then
        ns.Events.Emit(EV.ON_PEER_PRESENCE, nil, nil, false, ts)
    end
    return removed
end

---@param ownerKey string
---@param now? number
---@return AzerotchiPeerInfo?
function Comm.GetPeer(ownerKey, now)
    local key = normalizeOwnerKey(ownerKey)
    if not key then
        return nil
    end
    Comm.PruneExpiredPeers(now)
    local peer = state.peers[key]
    return peer and copyPeer(peer) or nil
end

---@param now? number
---@return AzerotchiPeerInfo[]
function Comm.ListPeers(now)
    Comm.PruneExpiredPeers(now)
    local list = {}
    for _, peer in pairs(state.peers) do
        list[#list + 1] = copyPeer(peer)
    end
    table.sort(list, function(a, b)
        if (a.lastSeenAt or 0) ~= (b.lastSeenAt or 0) then
            return (a.lastSeenAt or 0) > (b.lastSeenAt or 0)
        end
        return (a.ownerName or "") < (b.ownerName or "")
    end)
    return list
end

---@param now? number
---@return integer
function Comm.GetPeerCount(now)
    Comm.PruneExpiredPeers(now)
    local n = 0
    for _ in pairs(state.peers) do
        n = n + 1
    end
    return n
end

---@param msgType string
---@param fn fun(ownerKey: string, fields: string[], channel: string, ts: number)
function Comm.RegisterMessageHandler(msgType, fn)
    if type(msgType) == "string" and msgType ~= "" and type(fn) == "function" then
        state.handlers[msgType] = fn
    end
end

---@param ok boolean
---@param res any
---@return boolean
local function isSendSuccess(ok, res)
    if not ok then
        return false
    end
    return (res == true) or (res == 0)
end

---@param channel "PARTY"|"RAID"|"GUILD"|"WHISPER"
---@param msgType string
---@param fields? string[]
---@param target? string
---@param now? number
---@param opts? { force?: boolean, monoNow?: number }
---@return boolean sent
function Comm.SendPacket(channel, msgType, fields, target, now, opts)
    local normTarget = (channel == "WHISPER") and normalizeOwnerKey(target) or nil
    if not isChannelAllowedByPrivacy(channel, normTarget) then
        return false
    end
    if isOutboundSuppressed() then
        return false
    end
    if not ensurePrefixRegistered() then
        return false
    end
    if type(C_ChatInfo) ~= "table" or type(C_ChatInfo.SendAddonMessage) ~= "function" then
        return false
    end

    local mono = getMonoNow((type(opts) == "table" and opts.monoNow) or now)
    local force = type(opts) == "table" and opts.force == true

    if channel == "WHISPER" then
        if not normTarget or isSelfSender(normTarget) then
            return false
        end
        if not force then
            local lastW = state.lastWhisperByTarget[normTarget] or -9999
            if (mono - lastW) < Comm.WHISPER_COOLDOWN_SECONDS then
                return false
            end
        end
        local payload = Comm.EncodePacket(msgType, fields or {})
        if not payload then
            return false
        end
        local ok, res = pcall(C_ChatInfo.SendAddonMessage, Comm.PREFIX, payload, "WHISPER", target)
        if isSendSuccess(ok, res) then
            state.lastWhisperByTarget[normTarget] = mono
            return true
        end
        return false
    end

    if not force then
        local lastB = state.lastBroadcastByChannel[channel] or -9999
        if (mono - lastB) < Comm.BROADCAST_COOLDOWN_SECONDS then
            return false
        end
    end

    local payload = Comm.EncodePacket(msgType, fields or {})
    if not payload then
        return false
    end
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, Comm.PREFIX, payload, channel)
    if isSendSuccess(ok, res) then
        state.lastBroadcastByChannel[channel] = mono
        return true
    end
    return false
end

---@param pet? AzerotchiPet
---@return string[]?
function Comm.BuildPresenceFields(pet)
    local active = pet or (ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet()) or nil
    if not active then
        return nil
    end
    local species = tostring(active.species or "")
    local stage = tostring(active.stage or STAGE.EGG)
    if not VALID_STAGES[stage] then
        return nil
    end
    local petName = cleanWireField(active.name or "")
    local cosmetic = ""
    if ns.Store and ns.Store.GetEquippedCosmetic then
        cosmetic = ns.Store.GetEquippedCosmetic(active) or ""
    end
    local shellFinish = "bronze"
    if ns.Store and ns.Store.GetEquippedShellFinish then
        shellFinish = ns.Store.GetEquippedShellFinish(active) or "bronze"
    end
    local mood = MOOD.CONTENT
    if ns.Sim and ns.Sim.GetMoodState then
        mood = ns.Sim.GetMoodState(active) or MOOD.CONTENT
    end
    local atCampfire = (ns.Hooks and ns.Hooks.IsAtCampfire and ns.Hooks.IsAtCampfire()) and "1" or "0"
    return { species, stage, petName, cosmetic, shellFinish, mood, atCampfire }
end

---@param channel "PARTY"|"RAID"|"GUILD"
---@param now? number
---@param force? boolean
---@param monoNow? number
---@return boolean sent
function Comm.BroadcastPresence(channel, now, force, monoNow)
    local fields = Comm.BuildPresenceFields()
    if not fields then
        return false
    end
    return Comm.SendPacket(channel, "HELLO", fields, nil, now, { force = force == true, monoNow = monoNow })
end

---@param now? number
---@param force? boolean
---@param monoNow? number
---@return integer sentCount
function Comm.BroadcastAll(now, force, monoNow)
    if Comm.GetSocialMode() == "off" or isOutboundSuppressed() then
        return 0
    end
    local sent = 0
    local groupChan = getCurrentGroupChannel()
    if groupChan then
        if Comm.BroadcastPresence(groupChan, now, force, monoNow) then
            sent = sent + 1
        end
    end
    local inGuild = (type(IsInGuild) == "function" and IsInGuild() == true)
    if inGuild and Comm.GetSocialMode() == "all" then
        if Comm.BroadcastPresence("GUILD", now, force, monoNow) then
            sent = sent + 1
        end
    end
    return sent
end

---Best-effort departure notice on logout for permitted presence channels (TTL remains the fallback).
---@param now? number
---@return integer sentCount
function Comm.SendBye(now)
    if Comm.GetSocialMode() == "off" or isOutboundSuppressed() then
        return 0
    end
    local sent = 0
    local groupChan = getCurrentGroupChannel()
    if groupChan then
        if Comm.SendPacket(groupChan, "BYE", {}, nil, now, { force = true }) then
            sent = sent + 1
        end
    end
    local inGuild = (type(IsInGuild) == "function" and IsInGuild() == true)
    if inGuild and Comm.GetSocialMode() == "all" then
        if Comm.SendPacket("GUILD", "BYE", {}, nil, now, { force = true }) then
            sent = sent + 1
        end
    end
    return sent
end

---@param ownerKey string
---@param fields string[]
---@param channel string
---@param ts number
---@param suppressEmit boolean
local function handleHello(ownerKey, fields, channel, ts, suppressEmit)
    local scope = PRESENCE_CHANNELS[channel]
    if not scope then
        return
    end
    local rawSpecies = fields[1]
    local rawStage = fields[2]
    local rawName = fields[3]
    local rawCosmetic = fields[4]
    local rawShell = fields[5]
    local rawMood = fields[6]
    local rawCampfire = fields[7]

    if type(rawSpecies) ~= "string" or rawSpecies == "" then
        return
    end
    if not VALID_STAGES[rawStage] then
        return
    end

    local spInfo = ns.Species and ns.Species.Get and ns.Species.Get(rawSpecies) or nil
    local unknownSpecies = (spInfo == nil)
    local resolvedSpecies = unknownSpecies and "mystery" or rawSpecies
    local fallbackName = (spInfo and spInfo.name) or "Companion"
    local safeName = fallbackName
    if ns.Store and ns.Store.ValidatePetName then
        local valid = ns.Store.ValidatePetName(rawName)
        if type(valid) == "string" and valid ~= "" then
            safeName = valid
        end
    end

    local mood = VALID_MOODS[rawMood] and rawMood or MOOD.CONTENT
    local existing = state.peers[ownerKey]
    local isNew = (existing == nil)
    local scopes = existing and existing.scopes or {}
    scopes[scope] = ts

    local shortOwner = ownerKey:match("^([^%-]+)") or ownerKey
    local peer = {
        ownerKey = ownerKey,
        ownerName = shortOwner,
        channel = channel,
        groupChannel = (scope == "group") and channel or (existing and existing.groupChannel or nil),
        scopes = scopes,
        species = resolvedSpecies,
        unknownSpecies = unknownSpecies,
        stage = rawStage,
        petName = safeName,
        cosmetic = validateCosmeticId(rawCosmetic),
        shellFinish = validateShellFinish(rawShell),
        mood = mood,
        atCampfire = (rawCampfire == "1"),
        lastSeenAt = ts,
    }
    refreshPeerDerivedFields(peer)
    state.peers[ownerKey] = peer
    if not suppressEmit and ns.Events then
        ns.Events.Emit(EV.ON_PEER_PRESENCE, ownerKey, copyPeer(peer), isNew, ts)
    end
end

---@param ownerKey string
---@param channel string
---@param ts? number
local function handleBye(ownerKey, channel, ts)
    local peer = state.peers[ownerKey]
    if not peer then
        return
    end
    local scope = PRESENCE_CHANNELS[channel]
    if scope and peer.scopes then
        peer.scopes[scope] = nil
        if not peer.scopes.group and not peer.scopes.guild then
            state.peers[ownerKey] = nil
        else
            refreshPeerDerivedFields(peer)
        end
    else
        state.peers[ownerKey] = nil
    end
    if ns.Events then
        ns.Events.Emit(EV.ON_PEER_PRESENCE, ownerKey, state.peers[ownerKey] and copyPeer(state.peers[ownerKey]) or nil, false, ts or 0)
    end
end

---@param prefix any
---@param text any
---@param channel any
---@param sender any
---@param now? number
---@param monoNow? number
---@return boolean handled
function Comm.HandleAddonMessage(prefix, text, channel, sender, now, monoNow)
    if isSecret(prefix) or isSecret(text) or isSecret(channel) or isSecret(sender) then
        return false
    end
    if prefix ~= Comm.PREFIX then
        return false
    end
    local ownerKey = normalizeOwnerKey(sender)
    if not ownerKey or isSelfSender(ownerKey) then
        return false
    end
    if type(channel) ~= "string" or not isChannelAllowedByPrivacy(channel, ownerKey) then
        return false
    end

    local _, msgType, fields = Comm.DecodePacket(text)
    if not msgType or not fields then
        return false
    end

    local isHello = (msgType == "HELLO")
    local isBye = (msgType == "BYE")
    local handler = (not isHello and not isBye) and state.handlers[msgType] or nil
    if not isHello and not isBye and not handler then
        -- Unrecognized future message types are silently ignored without consuming sender cooldown.
        return false
    end

    -- Reserve HELLO/BYE presence updates strictly for PARTY, RAID, and permitted GUILD broadcasts.
    if (isHello or isBye) and not PRESENCE_CHANNELS[channel] then
        return false
    end

    local ts = now or (ns.Store and ns.Store.Now and ns.Store.Now()) or 0
    local mono = getMonoNow(monoNow or now)
    local lastIn = state.lastInboundBySender[ownerKey] or -9999
    local withinCooldown = (mono - lastIn) < Comm.INBOUND_PEER_COOLDOWN_SECONDS

    if isHello then
        local scope = PRESENCE_CHANNELS[channel]
        local existing = state.peers[ownerKey]
        -- Allow back-to-back HELLOs across group + guild scopes to record both scopes without duplicate events.
        if withinCooldown then
            if existing and existing.scopes and existing.scopes[scope] == nil then
                handleHello(ownerKey, fields, channel, ts, true)
                return true
            end
            return false
        end
        state.lastInboundBySender[ownerKey] = mono
        handleHello(ownerKey, fields, channel, ts, false)
        return true
    elseif isBye then
        handleBye(ownerKey, channel, ts)
        return true
    end

    if withinCooldown then
        return false
    end
    state.lastInboundBySender[ownerKey] = mono

    -- Suppress non-essential custom social reactions during combat or boss encounters.
    if isInActiveCombat() then
        return true
    end

    if handler then
        handler(ownerKey, fields, channel, ts)
    end
    if ns.Events then
        ns.Events.Emit(EV.ON_PEER_MESSAGE, msgType, ownerKey, fields, channel, ts)
    end
    return true
end

function Comm.OnSocialModeChanged()
    local mode = Comm.GetSocialMode()
    local ts = (ns.Store and ns.Store.Now and ns.Store.Now()) or 0
    if mode == "off" then
        state.peers = {}
        if ns.Events then
            ns.Events.Emit(EV.ON_PEER_PRESENCE, nil, nil, false, ts)
        end
        return
    end
    if mode == "party" then
        for key, peer in pairs(state.peers) do
            if peer.scopes then
                peer.scopes.guild = nil
                if not peer.scopes.group then
                    state.peers[key] = nil
                else
                    refreshPeerDerivedFields(peer)
                end
            elseif peer.channel == "GUILD" then
                state.peers[key] = nil
            end
        end
    end
    if ns.Events then
        ns.Events.Emit(EV.ON_PEER_PRESENCE, nil, nil, false, ts)
    end
    Comm.BroadcastAll(nil, false)
end

---@param now? number
local function reconcileGroupRoster(now)
    local prevChan = state.groupChannel
    local prevRoster = state.groupRoster
    local nextChan = getCurrentGroupChannel()
    local nextRoster = buildCurrentGroupRoster()

    state.groupChannel = nextChan
    state.groupRoster = nextRoster

    -- Prune group sightings for members no longer in the current group (keeping fresh guild sightings).
    local prunedAny = false
    for key, peer in pairs(state.peers) do
        if peer.scopes and peer.scopes.group ~= nil then
            local lowerKey = string.lower(key)
            if not nextChan or not nextRoster[lowerKey] then
                peer.scopes.group = nil
                prunedAny = true
                if not peer.scopes.guild then
                    state.peers[key] = nil
                else
                    refreshPeerDerivedFields(peer)
                end
            end
        end
    end
    if prunedAny and ns.Events then
        ns.Events.Emit(EV.ON_PEER_PRESENCE, nil, nil, false, now or (ns.Store and ns.Store.Now and ns.Store.Now()) or 0)
    end

    if not nextChan then
        return
    end

    local channelChanged = (nextChan ~= prevChan)
    local memberAdded = false
    for memberKey in pairs(nextRoster) do
        if not prevRoster[memberKey] then
            memberAdded = true
            break
        end
    end
    if channelChanged or memberAdded then
        Comm.BroadcastPresence(nextChan, now, false)
    end
end

---@param event string
---@param ... any
function Comm.HandleEvent(event, ...)
    if event == "CHAT_MSG_ADDON" then
        local prefix, text, channel, sender = ...
        Comm.HandleAddonMessage(prefix, text, channel, sender)
    elseif event == "GROUP_ROSTER_UPDATE" then
        reconcileGroupRoster()
    end
end

---@return boolean registered
function Comm.Init()
    local reg = ensurePrefixRegistered()

    if not state.frameWired then
        state.frameWired = true
        local f = CreateFrame("Frame")
        f:RegisterEvent("CHAT_MSG_ADDON")
        f:RegisterEvent("GROUP_ROSTER_UPDATE")
        f:SetScript("OnEvent", function(_, event, ...)
            Comm.HandleEvent(event, ...)
        end)
        state.frame = f

        state.groupChannel = getCurrentGroupChannel()
        state.groupRoster = buildCurrentGroupRoster()

        if ns.Events then
            ns.Events.On(EV.ON_PET_HATCHED, function() Comm.BroadcastAll() end)
            ns.Events.On(EV.ON_PET_EVOLVED, function() Comm.BroadcastAll() end)
            ns.Events.On(EV.ON_COSMETIC_CHANGED, function() Comm.BroadcastAll() end)
            ns.Events.On(EV.ON_ACTIVE_PET_CHANGED, function() Comm.BroadcastAll() end)
        end

        if type(C_Timer) == "table" and type(C_Timer.NewTicker) == "function" then
            state.heartbeatTicker = C_Timer.NewTicker(Comm.HEARTBEAT_INTERVAL_SECONDS, function()
                Comm.BroadcastAll()
            end)
        end
    end

    return reg
end

function Comm.ResetStateForTest()
    state.registered = false
    state.peers = {}
    state.lastBroadcastByChannel = {}
    state.lastWhisperByTarget = {}
    state.lastInboundBySender = {}
    state.handlers = {}
    state.groupChannel = nil
    state.groupRoster = {}
end
