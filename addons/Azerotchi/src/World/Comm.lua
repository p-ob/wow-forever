---@type string, AzerotchiNS
local addonName, ns = ...

local C = ns.C
local EV = C.EVENT
local STAGE = C.STAGE
local MOOD = C.MOOD
local Safe = POBCore.Safe
local Version = POBCore.Version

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
Comm.FRIEND_PING_COOLDOWN_SECONDS = 60
Comm.INBOUND_PEER_COOLDOWN_SECONDS = 1.5
Comm.MAX_MESSAGE_BYTES = 240

local HELLO_ACK_COOLDOWN_SECONDS = 30

local versionTracker = Version.CreateTracker({
    addonName = addonName,
    protocolVersion = Comm.PROTOCOL_VERSION,
    shouldNotify = function()
        local s = ns.Store and ns.Store.GetSettings and ns.Store.GetSettings() or nil
        return not s or s.notifyOutdatedVersion ~= false
    end,
    onOutdated = function(info)
        if not ns.Print then
            return
        end
        if info.reason == "version" and info.peerVersion then
            if info.localVersion then
                ns.Print("A newer version of Azerotchi (v" .. info.peerVersion .. ") is available! You are running v" .. info.localVersion .. ".")
            else
                ns.Print("A newer version of Azerotchi (v" .. info.peerVersion .. ") is available!")
            end
        else
            ns.Print("A newer version of Azerotchi is available! Please update to stay compatible with nearby companions.")
        end
    end,
})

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
    BNET = true,
}

local PRESENCE_CHANNELS = {
    PARTY = "group",
    RAID = "group",
    GUILD = "guild",
    WHISPER = "friend",
    BNET = "bnet",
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
    lastFriendPingByTarget = {},
    lastHelloSentToSender = {},
    charFriends = {},
    bnetFriendsByKey = {},
    bnetKeyByGameAccount = {},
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

---@return string?
function Comm.GetAddonVersion()
    return versionTracker:GetLocalVersion()
end

---@return boolean
function Comm.IsVersionOutdated()
    return versionTracker:IsOutdated()
end

---@return string?
function Comm.GetLatestSeenVersion()
    return versionTracker:GetLatestPeerVersion()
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

---@param unit string
---@return string[]
local function getUnitChatKeys(unit)
    return POBCore.Identity.GetUnitChatKeys(unit)
end

---@param ownerKey? string
---@return boolean
local function isSelfSender(ownerKey)
    if isSecret(ownerKey) or type(ownerKey) ~= "string" then
        return true
    end
    local trimmed = ownerKey:match("^%s*(.-)%s*$") or ""
    if trimmed == "" then
        return true
    end
    return POBCore.Identity.IsSelfOwnerKey(trimmed)
end

---Returns true if `ownerKey` identifies the local player character,
---including WoW: Forever full first+last names and spaced/compact realm suffixes.
---@param ownerKey? string
---@return boolean
function Comm.IsSelfOwnerKey(ownerKey)
    return POBCore.Identity.IsSelfOwnerKey(ownerKey)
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
        local unit = prefix .. tostring(i)
        local isSelfUnit = (type(UnitIsUnit) == "function") and (UnitIsUnit(unit, "player") == true)
        if not isSelfUnit then
            local keys = getUnitChatKeys(unit)
            for j = 1, #keys do
                roster[keys[j]] = true
            end
        end
    end
    return roster
end

---@param ownerKey string
---@return string? key
---@return table? peer
local function findPeerByOwnerKey(ownerKey)
    local direct = state.peers[ownerKey]
    if direct then
        return ownerKey, direct
    end
    local lowerOwner = string.lower(ownerKey)
    for k, peer in pairs(state.peers) do
        if string.lower(k) == lowerOwner then
            return k, peer
        end
    end
    return nil, nil
end

---@return table<string, string> byLowerKey
---@return { ownerKey: string, lowerKey: string }[] list
local function scanCharFriends()
    local byLower = {}
    local list = {}
    if type(C_FriendList) ~= "table"
        or type(C_FriendList.GetNumFriends) ~= "function"
        or type(C_FriendList.GetFriendInfoByIndex) ~= "function"
    then
        return byLower, list
    end
    local okNum, numFriends = pcall(C_FriendList.GetNumFriends)
    if not okNum or isSecret(numFriends) or type(numFriends) ~= "number" or numFriends <= 0 then
        return byLower, list
    end
    for i = 1, numFriends do
        local okInfo, info = pcall(C_FriendList.GetFriendInfoByIndex, i)
        if okInfo and not isSecret(info) and type(info) == "table" then
            if not isSecret(info.connected) and info.connected == true
                and not isSecret(info.name) and type(info.name) == "string" and info.name ~= ""
            then
                local ownerKey = normalizeOwnerKey(info.name)
                if ownerKey and not isSelfSender(ownerKey) then
                    local lowerKey = string.lower(ownerKey)
                    if not byLower[lowerKey] then
                        byLower[lowerKey] = ownerKey
                        list[#list + 1] = { ownerKey = ownerKey, lowerKey = lowerKey }
                    end
                end
            end
        end
    end
    return byLower, list
end

---@param ownerKey string
---@param lazyScan? boolean
---@return boolean
local function isOnlineCharFriend(ownerKey, lazyScan)
    local lowerKey = string.lower(ownerKey)
    if state.charFriends[lowerKey] ~= nil then
        return true
    end
    if lazyScan then
        local byLower = scanCharFriends()
        if byLower[lowerKey] ~= nil then
            return true
        end
    end
    return false
end

---@return table<string, number> byLowerKey
---@return table<number, string> keyByGameAccount
---@return { gameAccountID: number, ownerKey: string, lowerKey: string }[] list
local function scanBNetFriends()
    local byKey = {}
    local keyByGa = {}
    local list = {}
    if type(BNGetNumFriends) ~= "function" or type(C_BattleNet) ~= "table" then
        return byKey, keyByGa, list
    end
    local okNum, numFriends = pcall(BNGetNumFriends)
    if not okNum or isSecret(numFriends) or type(numFriends) ~= "number" or numFriends <= 0 then
        return byKey, keyByGa, list
    end
    local rawWowClient = _G["BNET_CLIENT_WOW"]
    local wowClient = (not isSecret(rawWowClient) and type(rawWowClient) == "string") and rawWowClient or "WoW"
    local selfProject = (not isSecret(_G.WOW_PROJECT_ID) and type(_G.WOW_PROJECT_ID) == "number") and _G.WOW_PROJECT_ID or nil

    ---@param ga any
    local function considerGameAccount(ga)
        if isSecret(ga) or type(ga) ~= "table" then
            return
        end
        if isSecret(ga.isOnline) or ga.isOnline ~= true then
            return
        end
        if isSecret(ga.clientProgram) or ga.clientProgram ~= wowClient then
            return
        end
        if isSecret(ga.gameAccountID) or type(ga.gameAccountID) ~= "number" then
            return
        end
        if isSecret(ga.characterName) or type(ga.characterName) ~= "string" or ga.characterName == "" then
            return
        end
        if selfProject ~= nil and not isSecret(ga.wowProjectID) and type(ga.wowProjectID) == "number" then
            if ga.wowProjectID ~= selfProject then
                return
            end
        end
        local realm = (not isSecret(ga.realmName) and type(ga.realmName) == "string" and ga.realmName ~= "") and ga.realmName or nil
        local rawName = realm and (ga.characterName .. "-" .. realm) or ga.characterName
        local ownerKey = normalizeOwnerKey(rawName)
        if not ownerKey or isSelfSender(ownerKey) then
            return
        end
        local lowerKey = string.lower(ownerKey)
        if not byKey[lowerKey] then
            byKey[lowerKey] = ga.gameAccountID
            list[#list + 1] = {
                gameAccountID = ga.gameAccountID,
                ownerKey = ownerKey,
                lowerKey = lowerKey,
            }
        end
        if not keyByGa[ga.gameAccountID] then
            keyByGa[ga.gameAccountID] = ownerKey
        end
    end

    for i = 1, numFriends do
        local numGA = 0
        if type(C_BattleNet.GetFriendNumGameAccounts) == "function" then
            local okGA, n = pcall(C_BattleNet.GetFriendNumGameAccounts, i)
            if okGA and not isSecret(n) and type(n) == "number" and n > 0 then
                numGA = n
            end
        end
        if numGA > 0 and type(C_BattleNet.GetFriendGameAccountInfo) == "function" then
            for j = 1, numGA do
                local okInfo, ga = pcall(C_BattleNet.GetFriendGameAccountInfo, i, j)
                if okInfo then
                    considerGameAccount(ga)
                end
            end
        elseif type(C_BattleNet.GetFriendAccountInfo) == "function" then
            local okAcc, acc = pcall(C_BattleNet.GetFriendAccountInfo, i)
            if okAcc and not isSecret(acc) and type(acc) == "table" then
                considerGameAccount(acc.gameAccountInfo)
            end
        end
    end
    return byKey, keyByGa, list
end

---@param senderID any
---@return string? ownerKey
local function resolveBNetSender(senderID)
    if isSecret(senderID) or type(senderID) ~= "number" then
        return nil
    end
    local rawWowClient = _G["BNET_CLIENT_WOW"]
    local wowClient = (not isSecret(rawWowClient) and type(rawWowClient) == "string") and rawWowClient or "WoW"
    local selfProject = (not isSecret(_G.WOW_PROJECT_ID) and type(_G.WOW_PROJECT_ID) == "number") and _G.WOW_PROJECT_ID or nil
    if type(C_BattleNet) == "table" and type(C_BattleNet.GetGameAccountInfoByID) == "function" then
        local ok, ga = pcall(C_BattleNet.GetGameAccountInfoByID, senderID)
        if ok and not isSecret(ga) and type(ga) == "table" then
            if not isSecret(ga.isOnline) and ga.isOnline == true
                and not isSecret(ga.clientProgram) and ga.clientProgram == wowClient
                and not isSecret(ga.characterName) and type(ga.characterName) == "string" and ga.characterName ~= ""
                and (selfProject == nil or isSecret(ga.wowProjectID) or type(ga.wowProjectID) ~= "number" or ga.wowProjectID == selfProject)
            then
                local realm = (not isSecret(ga.realmName) and type(ga.realmName) == "string" and ga.realmName ~= "") and ga.realmName or nil
                local rawName = realm and (ga.characterName .. "-" .. realm) or ga.characterName
                local ownerKey = normalizeOwnerKey(rawName)
                if ownerKey and not isSelfSender(ownerKey) then
                    local lowerKey = string.lower(ownerKey)
                    state.bnetFriendsByKey[lowerKey] = senderID
                    state.bnetKeyByGameAccount[senderID] = ownerKey
                    return ownerKey
                end
            end
        end
    end
    local cached = state.bnetKeyByGameAccount[senderID]
    if type(cached) == "string" and cached ~= "" and not isSelfSender(cached) then
        return cached
    end
    local byKey, keyByGa = scanBNetFriends()
    state.bnetFriendsByKey = byKey
    state.bnetKeyByGameAccount = keyByGa
    local scanned = keyByGa[senderID]
    if type(scanned) == "string" and scanned ~= "" and not isSelfSender(scanned) then
        return scanned
    end
    return nil
end

---@param ownerKey string
---@return boolean
local function isCurrentGroupMember(ownerKey)
    local curChan = getCurrentGroupChannel()
    if not curChan then
        return false
    end
    local lowerOwner = string.lower(ownerKey)
    if state.groupChannel == curChan and type(state.groupRoster) == "table" and state.groupRoster[lowerOwner] then
        return true
    end
    local roster = buildCurrentGroupRoster()
    state.groupChannel = curChan
    state.groupRoster = roster
    if roster[lowerOwner] then
        return true
    end
    local _, peer = findPeerByOwnerKey(ownerKey)
    if peer and peer.scopes and peer.scopes.group ~= nil then
        return true
    end
    return false
end

---@param ownerKey string
---@return string? scope
local function resolveWhisperPresenceScope(ownerKey)
    if isOnlineCharFriend(ownerKey, true) then
        return "friend"
    end
    if isCurrentGroupMember(ownerKey) then
        return "group"
    end
    local _, peer = findPeerByOwnerKey(ownerKey)
    if peer then
        if peer.scopes then
            if peer.scopes.friend ~= nil then return "friend" end
            if peer.scopes.group ~= nil then return "group" end
            if peer.scopes.bnet ~= nil then return "bnet" end
            if peer.scopes.guild ~= nil then return "guild" end
        elseif peer.channel then
            return PRESENCE_CHANNELS[peer.channel]
        end
    end
    return nil
end

---@param ownerKey string
---@return boolean
local function isWhisperPeerAllowedInPartyMode(ownerKey)
    if isCurrentGroupMember(ownerKey) then
        return true
    end
    local lowerOwner = string.lower(ownerKey)
    if state.bnetFriendsByKey[lowerOwner] ~= nil or isOnlineCharFriend(ownerKey, true) then
        return true
    end
    local _, peer = findPeerByOwnerKey(ownerKey)
    if peer and peer.scopes then
        if peer.scopes.group ~= nil or peer.scopes.friend ~= nil or peer.scopes.bnet ~= nil then
            return true
        end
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
            if not ownerKey or not isWhisperPeerAllowedInPartyMode(ownerKey) then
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

---Inspects the leading protocol version field of a raw wire packet when `DecodePacket`
---rejects it, returning an integer strictly higher than `Comm.PROTOCOL_VERSION` if present.
---@param payload any
---@return integer?
local function peekHigherProtocolVersion(payload)
    if isSecret(payload) or type(payload) ~= "string" or payload == "" or #payload > Comm.MAX_MESSAGE_BYTES then
        return nil
    end
    local sep = string.find(payload, "\t", 1, true)
    if not sep or sep <= 1 then
        return nil
    end
    local verStr = string.sub(payload, 1, sep - 1)
    if not verStr:match("^%d+$") then
        return nil
    end
    local ver = tonumber(verStr)
    if not ver or ver <= Comm.PROTOCOL_VERSION then
        return nil
    end
    local nextSep = string.find(payload, "\t", sep + 1, true)
    local msgType = nextSep and string.sub(payload, sep + 1, nextSep - 1) or string.sub(payload, sep + 1)
    if type(msgType) ~= "string" or msgType == "" then
        return nil
    end
    return ver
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
---@return boolean
local function hasAnyScope(peer)
    local s = peer and peer.scopes
    if not s then
        return false
    end
    return (s.group ~= nil) or (s.bnet ~= nil) or (s.friend ~= nil) or (s.guild ~= nil)
end

---@param peer table
local function refreshPeerDerivedFields(peer)
    local s = peer.scopes
    if not s then
        peer.lastSeenAt = 0
        return
    end
    local bestTs = -1
    local bestChan = peer.channel
    local candidates = {
        { ts = s.group, chan = peer.groupChannel or "PARTY" },
        { ts = s.bnet, chan = "BNET" },
        { ts = s.friend, chan = "WHISPER" },
        { ts = s.guild, chan = "GUILD" },
    }
    for i = 1, #candidates do
        local c = candidates[i]
        if c.ts and c.ts > bestTs then
            bestTs = c.ts
            bestChan = c.chan
        end
    end
    if bestTs >= 0 then
        peer.lastSeenAt = bestTs
        peer.channel = bestChan
    else
        peer.lastSeenAt = 0
    end
end

---@param peer table
---@return AzerotchiPeerInfo
local function copyPeer(peer)
    local s = peer.scopes
    return {
        ownerKey = peer.ownerKey,
        ownerName = peer.ownerName,
        channel = peer.channel,
        inGroup = (s and s.group ~= nil) or false,
        inGuild = (s and s.guild ~= nil) or false,
        inFriends = (s and (s.friend ~= nil or s.bnet ~= nil)) or false,
        bnetGameAccountID = (type(peer.bnetGameAccountID) == "number") and peer.bnetGameAccountID or nil,
        species = peer.species,
        unknownSpecies = peer.unknownSpecies == true,
        stage = peer.stage,
        petName = peer.petName,
        cosmetic = peer.cosmetic,
        shellFinish = peer.shellFinish,
        mood = peer.mood,
        atCampfire = peer.atCampfire == true,
        addonVersion = peer.addonVersion,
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
            if scopes.friend and (ts - scopes.friend) > Comm.PEER_TTL_SECONDS then
                scopes.friend = nil
            end
            if scopes.bnet and (ts - scopes.bnet) > Comm.PEER_TTL_SECONDS then
                scopes.bnet = nil
                peer.bnetGameAccountID = nil
            end
            if not hasAnyScope(peer) then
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
    local _, peer = findPeerByOwnerKey(key)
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

    local mono = getMonoNow(type(opts) == "table" and opts.monoNow or nil)
    local force = type(opts) == "table" and opts.force == true

    if channel == "WHISPER" then
        if not normTarget or isSelfSender(normTarget) then
            return false
        end
        local normLower = string.lower(normTarget)
        if not force then
            local lastW = state.lastWhisperByTarget[normLower] or -9999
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
            state.lastWhisperByTarget[normLower] = mono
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

---@param gameAccountID number
---@param msgType string
---@param fields? string[]
---@return boolean sent
local function sendBNetRaw(gameAccountID, msgType, fields)
    if type(gameAccountID) ~= "number" or Comm.GetSocialMode() == "off" or isOutboundSuppressed() then
        return false
    end
    if type(C_BattleNet) ~= "table" or type(C_BattleNet.SendGameData) ~= "function" then
        return false
    end
    if not ensurePrefixRegistered() then
        return false
    end
    local payload = Comm.EncodePacket(msgType, fields or {})
    if not payload then
        return false
    end
    local ok, res = pcall(C_BattleNet.SendGameData, gameAccountID, Comm.PREFIX, payload)
    return isSendSuccess(ok, res)
end

---@param ownerKey string
---@param msgType string
---@param fields? string[]
---@param now? number
---@param opts? { force?: boolean, monoNow?: number }
---@return boolean sent
function Comm.SendPeerPacket(ownerKey, msgType, fields, now, opts)
    local normKey = normalizeOwnerKey(ownerKey)
    if not normKey or isSelfSender(normKey) then
        return false
    end
    if Comm.GetSocialMode() == "off" or isOutboundSuppressed() then
        return false
    end
    local lowerKey = string.lower(normKey)
    local _, peer = findPeerByOwnerKey(normKey)
    local gaID = (peer and type(peer.bnetGameAccountID) == "number" and peer.bnetGameAccountID)
        or state.bnetFriendsByKey[lowerKey]
        or nil

    local mono = getMonoNow(type(opts) == "table" and opts.monoNow or nil)
    local force = type(opts) == "table" and opts.force == true

    if gaID and type(C_BattleNet) == "table" and type(C_BattleNet.SendGameData) == "function" then
        if not force then
            local lastW = state.lastWhisperByTarget[lowerKey] or -9999
            if (mono - lastW) < Comm.WHISPER_COOLDOWN_SECONDS then
                return false
            end
        end
        if sendBNetRaw(gaID, msgType, fields or {}) then
            state.lastWhisperByTarget[lowerKey] = mono
            return true
        end
    end

    return Comm.SendPacket("WHISPER", msgType, fields, normKey, now, { force = force, monoNow = mono })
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
    local addonVer = Comm.GetAddonVersion() or ""
    return { species, stage, petName, cosmetic, shellFinish, mood, atCampfire, addonVer }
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

---Refreshes online Battle.net and character friend caches, prunes offline friend scopes,
---and sends throttled `"HELLO"` discovery pings out of combat.
---@param now? number
---@param force? boolean
---@param monoNow? number
---@return integer sentCount
function Comm.RefreshFriendsPresence(now, force, monoNow)
    local bnetByKey, bnetKeyByGa, bnetList = scanBNetFriends()
    local charByLower, charList = scanCharFriends()
    state.bnetFriendsByKey = bnetByKey
    state.bnetKeyByGameAccount = bnetKeyByGa
    state.charFriends = charByLower

    local ts = now or (ns.Store and ns.Store.Now and ns.Store.Now()) or 0
    local prunedAny = false
    for key, peer in pairs(state.peers) do
        local lowerKey = string.lower(key)
        local changed = false
        if peer.scopes and peer.scopes.bnet ~= nil and bnetByKey[lowerKey] == nil then
            peer.scopes.bnet = nil
            peer.bnetGameAccountID = nil
            changed = true
        end
        if peer.scopes and peer.scopes.friend ~= nil and charByLower[lowerKey] == nil then
            peer.scopes.friend = nil
            changed = true
        end
        if changed then
            prunedAny = true
            if not hasAnyScope(peer) then
                state.peers[key] = nil
            else
                refreshPeerDerivedFields(peer)
            end
        end
    end
    if prunedAny and ns.Events then
        ns.Events.Emit(EV.ON_PEER_PRESENCE, nil, nil, false, ts)
    end

    if Comm.GetSocialMode() == "off" or isOutboundSuppressed() then
        return 0
    end
    local fields = Comm.BuildPresenceFields()
    if not fields then
        return 0
    end

    local mono = getMonoNow(monoNow)
    local sent = 0
    for i = 1, #bnetList do
        local entry = bnetList[i]
        local pingKey = "bnet:" .. tostring(entry.gameAccountID)
        local lastPing = state.lastFriendPingByTarget[pingKey] or -9999
        if force == true or (mono - lastPing) >= Comm.FRIEND_PING_COOLDOWN_SECONDS then
            if sendBNetRaw(entry.gameAccountID, "HELLO", fields) then
                state.lastFriendPingByTarget[pingKey] = mono
                state.lastHelloSentToSender[entry.lowerKey] = mono
                sent = sent + 1
            end
        end
    end

    local groupRoster = buildCurrentGroupRoster()
    for i = 1, #charList do
        local entry = charList[i]
        if bnetByKey[entry.lowerKey] == nil and not groupRoster[entry.lowerKey] then
            local pingKey = "whisper:" .. entry.lowerKey
            local lastPing = state.lastFriendPingByTarget[pingKey] or -9999
            if force == true or (mono - lastPing) >= Comm.FRIEND_PING_COOLDOWN_SECONDS then
                if Comm.SendPacket("WHISPER", "HELLO", fields, entry.ownerKey, now, { force = force == true, monoNow = mono }) then
                    state.lastFriendPingByTarget[pingKey] = mono
                    state.lastHelloSentToSender[entry.lowerKey] = mono
                    sent = sent + 1
                end
            end
        end
    end

    return sent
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
    sent = sent + Comm.RefreshFriendsPresence(now, force, monoNow)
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
    local groupRoster = buildCurrentGroupRoster()
    local byeBnetSent = {}
    for _, peer in pairs(state.peers) do
        local s = peer.scopes
        local lowerKey = string.lower(peer.ownerKey)
        if s and s.bnet ~= nil and type(peer.bnetGameAccountID) == "number" and not byeBnetSent[peer.bnetGameAccountID] then
            if sendBNetRaw(peer.bnetGameAccountID, "BYE", {}) then
                byeBnetSent[peer.bnetGameAccountID] = true
                sent = sent + 1
            end
        elseif s and s.friend ~= nil and not groupRoster[lowerKey] then
            if Comm.SendPacket("WHISPER", "BYE", {}, peer.ownerKey, now, { force = true }) then
                sent = sent + 1
            end
        end
    end
    return sent
end

---@param ownerKey string
---@param fields string[]
---@param channel string
---@param ts number
---@param suppressEmit boolean
---@param bnetGameAccountID? number
---@param explicitScope? string
local function handleHello(ownerKey, fields, channel, ts, suppressEmit, bnetGameAccountID, explicitScope)
    local scope = explicitScope or PRESENCE_CHANNELS[channel]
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
    local rawVersion = fields[8]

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
    local existingKey, existing = findPeerByOwnerKey(ownerKey)
    local storeKey = existingKey or ownerKey
    local isNew = (existing == nil)
    local scopes = existing and existing.scopes or {}
    scopes[scope] = ts

    local shortOwner = storeKey:match("^([^%-]+)") or storeKey
    local resolvedGaID = (type(bnetGameAccountID) == "number") and bnetGameAccountID
        or (existing and existing.bnetGameAccountID or nil)
    local peer = {
        ownerKey = storeKey,
        ownerName = shortOwner,
        channel = channel,
        groupChannel = (scope == "group" and (channel == "PARTY" or channel == "RAID")) and channel or (existing and existing.groupChannel or nil),
        bnetGameAccountID = resolvedGaID,
        scopes = scopes,
        species = resolvedSpecies,
        unknownSpecies = unknownSpecies,
        stage = rawStage,
        petName = safeName,
        cosmetic = validateCosmeticId(rawCosmetic),
        shellFinish = validateShellFinish(rawShell),
        mood = mood,
        atCampfire = (rawCampfire == "1"),
        addonVersion = Version.Normalize(rawVersion),
        lastSeenAt = ts,
    }
    refreshPeerDerivedFields(peer)
    state.peers[storeKey] = peer
    versionTracker:ObserveVersion(rawVersion, storeKey)
    if not suppressEmit and ns.Events then
        ns.Events.Emit(EV.ON_PEER_PRESENCE, storeKey, copyPeer(peer), isNew, ts)
    end
end

---@param ownerKey string
---@param viaChannel "BNET"|"WHISPER"
---@param bnetGameAccountID? number
---@param ts number
---@param mono number
local function maybeSendHelloAck(ownerKey, viaChannel, bnetGameAccountID, ts, mono)
    if isOutboundSuppressed() then
        return
    end
    local lowerKey = string.lower(ownerKey)
    local lastSent = state.lastHelloSentToSender[lowerKey] or -9999
    if (mono - lastSent) < HELLO_ACK_COOLDOWN_SECONDS then
        return
    end
    local fields = Comm.BuildPresenceFields()
    if not fields then
        return
    end
    local sent = false
    if viaChannel == "BNET" and type(bnetGameAccountID) == "number" then
        sent = sendBNetRaw(bnetGameAccountID, "HELLO_ACK", fields)
    elseif viaChannel == "WHISPER" then
        sent = Comm.SendPacket("WHISPER", "HELLO_ACK", fields, ownerKey, ts, { force = true, monoNow = mono })
    end
    if sent then
        state.lastHelloSentToSender[lowerKey] = mono
    end
end

---@param ownerKey string
---@param channel string
---@param ts? number
---@param explicitScope? string
local function handleBye(ownerKey, channel, ts, explicitScope)
    local storeKey, peer = findPeerByOwnerKey(ownerKey)
    if not storeKey or not peer then
        return
    end
    local scope = explicitScope or PRESENCE_CHANNELS[channel]
    if scope and peer.scopes then
        peer.scopes[scope] = nil
        if scope == "bnet" then
            peer.bnetGameAccountID = nil
        end
        if not hasAnyScope(peer) then
            state.peers[storeKey] = nil
        else
            refreshPeerDerivedFields(peer)
        end
    else
        state.peers[storeKey] = nil
    end
    if ns.Events then
        ns.Events.Emit(EV.ON_PEER_PRESENCE, storeKey, state.peers[storeKey] and copyPeer(state.peers[storeKey]) or nil, false, ts or 0)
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
        local peerProto = peekHigherProtocolVersion(text)
        if peerProto and (channel ~= "WHISPER" or resolveWhisperPresenceScope(ownerKey) ~= nil) then
            versionTracker:ObserveProtocol(peerProto, ownerKey)
        end
        return false
    end

    local isHello = (msgType == "HELLO")
    local isHelloAck = (msgType == "HELLO_ACK")
    local isPresenceHello = isHello or isHelloAck
    local isBye = (msgType == "BYE")
    local handler = (not isPresenceHello and not isBye) and state.handlers[msgType] or nil
    if not isPresenceHello and not isBye and not handler then
        -- Unrecognized future message types are silently ignored without consuming sender cooldown.
        return false
    end

    local scope = PRESENCE_CHANNELS[channel]
    if isPresenceHello or isBye then
        if channel == "WHISPER" then
            scope = resolveWhisperPresenceScope(ownerKey)
            if not scope then
                return false
            end
        elseif not scope then
            return false
        end
    end

    local ts = now or (ns.Store and ns.Store.Now and ns.Store.Now()) or 0
    local mono = getMonoNow(monoNow)
    local lowerKey = string.lower(ownerKey)
    local lastIn = state.lastInboundBySender[lowerKey] or -9999
    local withinCooldown = (mono - lastIn) < Comm.INBOUND_PEER_COOLDOWN_SECONDS

    if isPresenceHello then
        local _, existing = findPeerByOwnerKey(ownerKey)
        -- Allow back-to-back HELLOs across group/guild/friend scopes to record both scopes without duplicate events.
        if withinCooldown then
            if existing and existing.scopes and scope and existing.scopes[scope] == nil then
                handleHello(ownerKey, fields, channel, ts, true, nil, scope)
                return true
            end
            return false
        end
        state.lastInboundBySender[lowerKey] = mono
        handleHello(ownerKey, fields, channel, ts, false, nil, scope)
        if isHello and channel == "WHISPER" then
            maybeSendHelloAck(ownerKey, "WHISPER", nil, ts, mono)
        end
        return true
    elseif isBye then
        handleBye(ownerKey, channel, ts, scope)
        return true
    end

    if withinCooldown then
        return false
    end
    state.lastInboundBySender[lowerKey] = mono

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

---@param prefix any
---@param text any
---@param channel any
---@param senderID any
---@param now? number
---@param monoNow? number
---@return boolean handled
function Comm.HandleBNetAddonMessage(prefix, text, channel, senderID, now, monoNow)
    if isSecret(prefix) or isSecret(text) or isSecret(channel) or isSecret(senderID) then
        return false
    end
    if prefix ~= Comm.PREFIX or type(senderID) ~= "number" then
        return false
    end
    if Comm.GetSocialMode() == "off" then
        return false
    end
    local ownerKey = resolveBNetSender(senderID)
    if not ownerKey or isSelfSender(ownerKey) then
        return false
    end

    local _, msgType, fields = Comm.DecodePacket(text)
    if not msgType or not fields then
        local peerProto = peekHigherProtocolVersion(text)
        if peerProto then
            versionTracker:ObserveProtocol(peerProto, ownerKey)
        end
        return false
    end

    local isHello = (msgType == "HELLO")
    local isHelloAck = (msgType == "HELLO_ACK")
    local isPresenceHello = isHello or isHelloAck
    local isBye = (msgType == "BYE")
    local handler = (not isPresenceHello and not isBye) and state.handlers[msgType] or nil
    if not isPresenceHello and not isBye and not handler then
        return false
    end

    local ts = now or (ns.Store and ns.Store.Now and ns.Store.Now()) or 0
    local mono = getMonoNow(monoNow)
    local lowerKey = string.lower(ownerKey)
    local lastIn = state.lastInboundBySender[lowerKey] or -9999
    local withinCooldown = (mono - lastIn) < Comm.INBOUND_PEER_COOLDOWN_SECONDS

    if isPresenceHello then
        local _, existing = findPeerByOwnerKey(ownerKey)
        if withinCooldown then
            if existing and existing.scopes and existing.scopes.bnet == nil then
                handleHello(ownerKey, fields, "BNET", ts, true, senderID, "bnet")
                return true
            end
            return false
        end
        state.lastInboundBySender[lowerKey] = mono
        handleHello(ownerKey, fields, "BNET", ts, false, senderID, "bnet")
        if isHello then
            maybeSendHelloAck(ownerKey, "BNET", senderID, ts, mono)
        end
        return true
    elseif isBye then
        handleBye(ownerKey, "BNET", ts, "bnet")
        return true
    end

    if withinCooldown then
        return false
    end
    state.lastInboundBySender[lowerKey] = mono

    local _, existing = findPeerByOwnerKey(ownerKey)
    if existing then
        existing.bnetGameAccountID = senderID
    end

    if isInActiveCombat() then
        return true
    end

    if handler then
        handler(ownerKey, fields, "BNET", ts)
    end
    if ns.Events then
        ns.Events.Emit(EV.ON_PEER_MESSAGE, msgType, ownerKey, fields, "BNET", ts)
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
                if not hasAnyScope(peer) then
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

    -- Prune group sightings for members no longer in the current group (keeping fresh guild/friend sightings).
    local prunedAny = false
    for key, peer in pairs(state.peers) do
        if peer.scopes and peer.scopes.group ~= nil then
            local lowerKey = string.lower(key)
            if not nextChan or not nextRoster[lowerKey] then
                peer.scopes.group = nil
                prunedAny = true
                if not hasAnyScope(peer) then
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
    elseif event == "BN_CHAT_MSG_ADDON" then
        local prefix, text, channel, senderID = ...
        Comm.HandleBNetAddonMessage(prefix, text, channel, senderID)
    elseif event == "GROUP_ROSTER_UPDATE" then
        reconcileGroupRoster()
    elseif event == "FRIENDLIST_UPDATE"
        or event == "BN_FRIEND_ACCOUNT_ONLINE"
        or event == "BN_FRIEND_ACCOUNT_OFFLINE"
    then
        Comm.RefreshFriendsPresence()
    elseif event == "BN_FRIEND_INFO_CHANGED" then
        local mono = getMonoNow()
        if not state.lastBNetInfoRefreshAt or (mono - state.lastBNetInfoRefreshAt) >= 2.0 then
            state.lastBNetInfoRefreshAt = mono
            Comm.RefreshFriendsPresence()
        end
    end
end

---@return boolean registered
function Comm.Init()
    local reg = ensurePrefixRegistered()

    if not state.frameWired then
        state.frameWired = true
        local f = CreateFrame("Frame")
        local events = {
            "CHAT_MSG_ADDON",
            "BN_CHAT_MSG_ADDON",
            "GROUP_ROSTER_UPDATE",
            "FRIENDLIST_UPDATE",
            "BN_FRIEND_ACCOUNT_ONLINE",
            "BN_FRIEND_ACCOUNT_OFFLINE",
            "BN_FRIEND_INFO_CHANGED",
        }
        for i = 1, #events do
            pcall(f.RegisterEvent, f, events[i])
        end
        f:SetScript("OnEvent", function(_, event, ...)
            Comm.HandleEvent(event, ...)
        end)
        state.frame = f

        state.groupChannel = getCurrentGroupChannel()
        state.groupRoster = buildCurrentGroupRoster()

        if ns.Store and ns.Store.PruneSelfGuestbookEntries then
            ns.Store.PruneSelfGuestbookEntries(Comm.IsSelfOwnerKey)
        end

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
    state.lastFriendPingByTarget = {}
    state.lastHelloSentToSender = {}
    state.charFriends = {}
    state.bnetFriendsByKey = {}
    state.bnetKeyByGameAccount = {}
    state.handlers = {}
    state.groupChannel = nil
    state.groupRoster = {}
    versionTracker:Reset()
end
