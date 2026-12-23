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

local state = {
    initialized = false,
    registered = false,
    frame = nil,
    peers = {},
    lastBroadcastByChannel = {},
    lastWhisperByTarget = {},
    lastInboundBySender = {},
    handlers = {},
    wasInGroup = false,
}

---@param v any
---@return boolean
local function isSecret(v)
    return Safe.IsSecret(v)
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

---@param channel string
---@return boolean
local function isChannelAllowedByPrivacy(channel)
    if not ALLOWED_CHANNELS[channel] then
        return false
    end
    local mode = Comm.GetSocialMode()
    if mode == "off" then
        return false
    end
    if mode == "party" and channel == "GUILD" then
        return false
    end
    return true
end

---@return boolean
local function isCombatOrLockdownSuppressed()
    if type(InCombatLockdown) == "function" and InCombatLockdown() == true then
        return true
    end
    if type(IsEncounterInProgress) == "function" and IsEncounterInProgress() == true then
        return true
    end
    if ns.Hooks and ns.Hooks.IsInCombat and ns.Hooks.IsInCombat() then
        return true
    end
    if type(C_ChatInfo) == "table" then
        if type(C_ChatInfo.InChatMessagingLockdown) == "function" and C_ChatInfo.InChatMessagingLockdown() == true then
            return true
        end
        if type(C_ChatInfo.AreOutgoingAddonChatMessagesRestricted) == "function"
            and C_ChatInfo.AreOutgoingAddonChatMessagesRestricted() == true
        then
            return true
        end
    end
    return false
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

---@param ownerKey string
---@return boolean
local function isSelfSender(ownerKey)
    if not ownerKey or ownerKey == "" then
        return true
    end
    local selfKey = ns.Store and ns.Store.GetCharKey and ns.Store.GetCharKey() or nil
    if selfKey and string.lower(ownerKey) == string.lower(selfKey) then
        return true
    end
    local selfName = (type(UnitName) == "function") and UnitName("player") or nil
    if not isSecret(selfName) and type(selfName) == "string" and selfName ~= "" then
        local shortSender = ownerKey:match("^([^%-]+)") or ownerKey
        if string.lower(shortSender) == string.lower(selfName) then
            local selfRealm = (type(GetRealmName) == "function") and GetRealmName() or nil
            local senderRealm = ownerKey:match("^[^%-]+%-(.+)$")
            if not senderRealm or isSecret(selfRealm) or type(selfRealm) ~= "string" or selfRealm == ""
                or string.lower(senderRealm) == string.lower(selfRealm)
            then
                return true
            end
        end
    end
    return false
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

---@param fields string[]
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

---@param peer AzerotchiPeerInfo
---@return AzerotchiPeerInfo
local function copyPeer(peer)
    return {
        ownerKey = peer.ownerKey,
        ownerName = peer.ownerName,
        channel = peer.channel,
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
        if (ts - (peer.lastSeenAt or 0)) > Comm.PEER_TTL_SECONDS then
            state.peers[key] = nil
            removed = removed + 1
        end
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

---@param channel "PARTY"|"RAID"|"GUILD"|"WHISPER"
---@param msgType string
---@param fields? string[]
---@param target? string
---@param now? number
---@param opts? { force?: boolean }
---@return boolean sent
function Comm.SendPacket(channel, msgType, fields, target, now, opts)
    if not isChannelAllowedByPrivacy(channel) then
        return false
    end
    if isCombatOrLockdownSuppressed() then
        return false
    end
    if type(C_ChatInfo) ~= "table" or type(C_ChatInfo.SendAddonMessage) ~= "function" then
        return false
    end

    local ts = now or (ns.Store and ns.Store.Now and ns.Store.Now()) or 0
    local force = type(opts) == "table" and opts.force == true

    if channel == "WHISPER" then
        local normTarget = normalizeOwnerKey(target)
        if not normTarget or isSelfSender(normTarget) then
            return false
        end
        if not force then
            local lastW = state.lastWhisperByTarget[normTarget] or -9999
            if (ts - lastW) < Comm.WHISPER_COOLDOWN_SECONDS then
                return false
            end
        end
        local payload = Comm.EncodePacket(msgType, fields or {})
        if not payload then
            return false
        end
        local ok = pcall(C_ChatInfo.SendAddonMessage, Comm.PREFIX, payload, "WHISPER", target)
        if ok then
            state.lastWhisperByTarget[normTarget] = ts
            return true
        end
        return false
    end

    if not force then
        local lastB = state.lastBroadcastByChannel[channel] or -9999
        if (ts - lastB) < Comm.BROADCAST_COOLDOWN_SECONDS then
            return false
        end
    end

    local payload = Comm.EncodePacket(msgType, fields or {})
    if not payload then
        return false
    end
    local ok = pcall(C_ChatInfo.SendAddonMessage, Comm.PREFIX, payload, channel)
    if ok then
        state.lastBroadcastByChannel[channel] = ts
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
---@return boolean sent
function Comm.BroadcastPresence(channel, now, force)
    local fields = Comm.BuildPresenceFields()
    if not fields then
        return false
    end
    return Comm.SendPacket(channel, "HELLO", fields, nil, now, { force = force == true })
end

---@param now? number
---@param force? boolean
---@return integer sentCount
function Comm.BroadcastAll(now, force)
    if Comm.GetSocialMode() == "off" or isCombatOrLockdownSuppressed() then
        return 0
    end
    local sent = 0
    local inRaid = (type(IsInRaid) == "function" and IsInRaid() == true)
    local inGroup = (type(IsInGroup) == "function" and IsInGroup() == true)
    if inRaid then
        if Comm.BroadcastPresence("RAID", now, force) then
            sent = sent + 1
        end
    elseif inGroup then
        if Comm.BroadcastPresence("PARTY", now, force) then
            sent = sent + 1
        end
    end
    local inGuild = (type(IsInGuild) == "function" and IsInGuild() == true)
    if inGuild and Comm.GetSocialMode() == "all" then
        if Comm.BroadcastPresence("GUILD", now, force) then
            sent = sent + 1
        end
    end
    return sent
end

---@param ownerKey string
---@param fields string[]
---@param channel string
---@param ts number
local function handleHello(ownerKey, fields, channel, ts)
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
    local isNew = (state.peers[ownerKey] == nil)
    local shortOwner = ownerKey:match("^([^%-]+)") or ownerKey
    local peer = {
        ownerKey = ownerKey,
        ownerName = shortOwner,
        channel = channel,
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
    state.peers[ownerKey] = peer
    if ns.Events then
        ns.Events.Emit(EV.ON_PEER_PRESENCE, ownerKey, copyPeer(peer), isNew, ts)
    end
end

---@param prefix any
---@param text any
---@param channel any
---@param sender any
---@param now? number
---@return boolean handled
function Comm.HandleAddonMessage(prefix, text, channel, sender, now)
    if isSecret(prefix) or isSecret(text) or isSecret(channel) or isSecret(sender) then
        return false
    end
    if prefix ~= Comm.PREFIX then
        return false
    end
    if type(channel) ~= "string" or not isChannelAllowedByPrivacy(channel) then
        return false
    end
    local ownerKey = normalizeOwnerKey(sender)
    if not ownerKey or isSelfSender(ownerKey) then
        return false
    end

    local ts = now or (ns.Store and ns.Store.Now and ns.Store.Now()) or 0
    local lastIn = state.lastInboundBySender[ownerKey] or -9999
    if (ts - lastIn) < Comm.INBOUND_PEER_COOLDOWN_SECONDS then
        return false
    end

    local _, msgType, fields = Comm.DecodePacket(text)
    if not msgType or not fields then
        return false
    end

    state.lastInboundBySender[ownerKey] = ts

    if msgType == "HELLO" then
        handleHello(ownerKey, fields, channel, ts)
        return true
    elseif msgType == "BYE" then
        state.peers[ownerKey] = nil
        return true
    end

    local handler = state.handlers[msgType]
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
    if mode == "off" then
        state.peers = {}
        return
    end
    if mode == "party" then
        for key, peer in pairs(state.peers) do
            if peer.channel == "GUILD" then
                state.peers[key] = nil
            end
        end
    end
    Comm.BroadcastAll(nil, false)
end

---@param event string
---@param ... any
function Comm.HandleEvent(event, ...)
    if event == "CHAT_MSG_ADDON" then
        local prefix, text, channel, sender = ...
        Comm.HandleAddonMessage(prefix, text, channel, sender)
    elseif event == "GROUP_ROSTER_UPDATE" then
        local inGroup = (type(IsInGroup) == "function" and IsInGroup() == true)
            or (type(IsInRaid) == "function" and IsInRaid() == true)
        if inGroup and not state.wasInGroup then
            state.wasInGroup = true
            Comm.BroadcastAll(nil, false)
        elseif not inGroup and state.wasInGroup then
            state.wasInGroup = false
            for key, peer in pairs(state.peers) do
                if peer.channel == "PARTY" or peer.channel == "RAID" then
                    state.peers[key] = nil
                end
            end
        end
    end
end

function Comm.Init()
    if state.initialized then
        return
    end
    state.initialized = true

    if type(C_ChatInfo) == "table" and type(C_ChatInfo.RegisterAddonMessagePrefix) == "function" then
        local ok = pcall(C_ChatInfo.RegisterAddonMessagePrefix, Comm.PREFIX)
        state.registered = ok == true
    end

    local f = CreateFrame("Frame")
    f:RegisterEvent("CHAT_MSG_ADDON")
    f:RegisterEvent("GROUP_ROSTER_UPDATE")
    f:SetScript("OnEvent", function(_, event, ...)
        Comm.HandleEvent(event, ...)
    end)
    state.frame = f

    state.wasInGroup = (type(IsInGroup) == "function" and IsInGroup() == true)
        or (type(IsInRaid) == "function" and IsInRaid() == true)

    if ns.Events then
        ns.Events.On(EV.ON_PET_HATCHED, function() Comm.BroadcastAll() end)
        ns.Events.On(EV.ON_PET_EVOLVED, function() Comm.BroadcastAll() end)
        ns.Events.On(EV.ON_COSMETIC_CHANGED, function() Comm.BroadcastAll() end)
    end

    Comm.BroadcastAll(nil, false)
end

function Comm.ResetStateForTest()
    state.peers = {}
    state.lastBroadcastByChannel = {}
    state.lastWhisperByTarget = {}
    state.lastInboundBySender = {}
    state.handlers = {}
    state.wasInGroup = false
end
