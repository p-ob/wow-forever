---@type string, SquawkerNS
local addonName, ns = ...

local Util = ns.Util

---@class SquawkerComm
local Comm = {}
ns.Comm = Comm

Comm.PREFIX = "SQWK"
Comm.PROTOCOL_VERSION = 1
Comm.MAX_WIRE_BYTES = 255
Comm.MAX_CHUNKS = 64

local REASSEMBLY_TTL_SECONDS = 30
local MAX_REASSEMBLY_BUFFERS = 64
local BUCKET_CAPACITY = 12
local BUCKET_REFILL_PER_SEC = 4
local CHUNK_PACE_SECONDS = 0.2
local MAX_DEFERRED_SENDS = 16

local HELLO_COOLDOWN_CHANNEL = 120
local HELLO_COOLDOWN_GROUP = 60
local HELLO_COOLDOWN_DIRECT = 120
local ACK_COOLDOWN_DIRECT = 60
local ACK_COOLDOWN_CHANNEL = 120

local VALID_ADDON_CHANNELS = {
    WHISPER = true,
    PARTY = true,
    RAID = true,
    INSTANCE_CHAT = true,
    GUILD = true,
    OFFICER = true,
}

local initialized = false
local prefixRegistered = false
local nextMsgId = 0

local bucketTokens = BUCKET_CAPACITY
local bucketLastRefill = 0

---@type table<string, fun(payload: string, sender: SquawkerCommSender, channel: string, version: integer)[]>
local handlers = {}
local presenceEmitter = Util.CreateEventEmitter()
---@type table<string, SquawkerPeerInfo>
local knownPeers = {}
---@type table<string, { msgType: string, version: integer, total: integer, received: integer, parts: table<integer, string>, createdAt: number }>
local reassemblyBuffers = {}
---@type table<string, number>
local throttleTimestamps = {}
---@type { msgType: string, payload: string, channel: string, target: string|integer|nil, opts?: SquawkerCommSendOpts }[]
local deferredQueue = {}

local nowSec = Util.NowMono

---@return string
local function getAddonVersion()
    if C_AddOns and C_AddOns.GetAddOnMetadata then
        local ok, ver = pcall(C_AddOns.GetAddOnMetadata, addonName, "Version")
        if ok and not Util.HasSecret(ver) and type(ver) == "string" and ver ~= "" then
            return ver
        end
    end
    return "1.4.2"
end

---@param now number
local function refillBucket(now)
    if bucketLastRefill <= 0 or now < bucketLastRefill then
        bucketLastRefill = now
        bucketTokens = BUCKET_CAPACITY
        return
    end
    local elapsed = now - bucketLastRefill
    if elapsed > 0 then
        bucketTokens = math.min(BUCKET_CAPACITY, bucketTokens + (elapsed * BUCKET_REFILL_PER_SEC))
        bucketLastRefill = now
    end
end

---@param now number
---@return boolean
local function consumeToken(now)
    refillBucket(now)
    if bucketTokens >= 1 then
        bucketTokens = bucketTokens - 1
        return true
    end
    return false
end

---Returns true when WoW: Forever's 12.0 combat/instance messaging lockdown restricts addon comms.
---@return boolean
function Comm.IsMessagingRestricted()
    if C_ChatInfo then
        if C_ChatInfo.InChatMessagingLockdown then
            local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
            if ok and Util.SafeBool(locked) then
                return true
            end
        end
        if C_ChatInfo.AreOutgoingAddonChatMessagesRestricted then
            local ok, restricted = pcall(C_ChatInfo.AreOutgoingAddonChatMessagesRestricted)
            if ok and Util.SafeBool(restricted) then
                return true
            end
        end
    end
    return false
end

---Registers the Squawker addon message prefix with the WoW client.
---@return boolean registered
function Comm.Init()
    if initialized and prefixRegistered then
        return true
    end
    initialized = true
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        local ok, res = pcall(C_ChatInfo.RegisterAddonMessagePrefix, Comm.PREFIX)
        if ok and not Util.HasSecret(res) then
            -- On modern/12.0 clients RegisterAddonMessagePrefix returns an enum (0 == Success) or true
            prefixRegistered = (res == true) or (res == 0)
            if not prefixRegistered and C_ChatInfo.IsAddonMessagePrefixRegistered then
                local okCheck, isReg = pcall(C_ChatInfo.IsAddonMessagePrefixRegistered, Comm.PREFIX)
                if okCheck and Util.SafeBool(isReg) then
                    prefixRegistered = true
                end
            end
        end
    end
    return prefixRegistered
end

---Encodes a `(msgType, payload)` pair into one or more wire frames guaranteed to fit in `MAX_WIRE_BYTES`.
---@param msgType string
---@param payload? string
---@param msgId? string
---@return string[]? frames, string? err
function Comm.EncodeFrames(msgType, payload, msgId)
    if type(msgType) ~= "string" or msgType == "" or msgType:find("|", 1, true) then
        return nil, "invalid_type"
    end
    local body = (type(payload) == "string") and payload or ""
    local singleHeader = "S" .. tostring(Comm.PROTOCOL_VERSION) .. "|" .. msgType .. "|"
    if (#singleHeader + #body) <= Comm.MAX_WIRE_BYTES then
        return { singleHeader .. body }, nil
    end

    local id = (type(msgId) == "string" and msgId ~= "" and not msgId:find("|", 1, true))
        and msgId
        or nil
    if not id then
        nextMsgId = nextMsgId + 1
        id = tostring(nextMsgId)
    end

    -- Conservative worst-case header length for 2-digit index/total ("64|64")
    local basePrefix = "M" .. tostring(Comm.PROTOCOL_VERSION) .. "|" .. id .. "|"
    local tailPrefix = "|" .. msgType .. "|"
    local maxHeaderLen = #basePrefix + 5 + #tailPrefix -- "64|64" is 5 chars
    local chunkSize = Comm.MAX_WIRE_BYTES - maxHeaderLen
    if chunkSize < 16 then
        return nil, "header_too_large"
    end

    local total = math.ceil(#body / chunkSize)
    if total > Comm.MAX_CHUNKS then
        return nil, "too_large"
    end

    ---@type string[]
    local frames = {}
    local totalStr = tostring(total)
    for i = 1, total do
        local startIdx = ((i - 1) * chunkSize) + 1
        local endIdx = math.min(#body, i * chunkSize)
        local slice = body:sub(startIdx, endIdx)
        frames[i] = basePrefix .. tostring(i) .. "|" .. totalStr .. tailPrefix .. slice
    end
    return frames, nil
end

---Decodes a single wire frame into a structured table, or returns nil if malformed.
---@param wire string
---@return SquawkerCommDecodedFrame?
function Comm.DecodeFrame(wire)
    if type(wire) ~= "string" or #wire < 4 then
        return nil
    end
    local kind = wire:sub(1, 1)
    if kind == "S" then
        local verStr, msgType, payload = wire:match("^S(%d+)|([^|]+)|(.*)$")
        local ver = tonumber(verStr)
        if not ver or ver < 1 or not msgType or msgType == "" then
            return nil
        end
        return {
            kind = "S",
            version = ver,
            msgType = msgType,
            payload = payload or "",
        }
    elseif kind == "M" then
        local verStr, msgId, idxStr, totalStr, msgType, payload = wire:match("^M(%d+)|([^|]+)|(%d+)|(%d+)|([^|]+)|(.*)$")
        local ver = tonumber(verStr)
        local idx = tonumber(idxStr)
        local total = tonumber(totalStr)
        if not ver or ver < 1 or not msgId or msgId == "" or not idx or not total then
            return nil
        end
        if total < 2 or total > Comm.MAX_CHUNKS or idx < 1 or idx > total then
            return nil
        end
        if not msgType or msgType == "" then
            return nil
        end
        return {
            kind = "M",
            version = ver,
            msgId = msgId,
            index = idx,
            total = total,
            msgType = msgType,
            payload = payload or "",
        }
    end
    return nil
end

---@param wire string
---@param channel string
---@param target string|integer|nil
---@return boolean sent, string? err
local function sendRawWire(wire, channel, target)
    if channel == "BNET" then
        if type(target) ~= "number" or target <= 0 then
            return false, "invalid_target"
        end
        if C_BattleNet and C_BattleNet.SendGameData then
            local ok, res = pcall(C_BattleNet.SendGameData, target, Comm.PREFIX, wire)
            if not ok then
                return false, "send_error"
            end
            if not Util.HasSecret(res) and type(res) == "number" and res ~= 0 then
                return false, "send_failed"
            end
            return true, nil
        elseif type(_G["BNSendGameData"]) == "function" then
            local ok = pcall(_G["BNSendGameData"], target, Comm.PREFIX, wire)
            if ok then
                return true, nil
            end
            return false, "send_error"
        end
        return false, "unsupported"
    end

    if not VALID_ADDON_CHANNELS[channel] then
        return false, "invalid_channel"
    end
    if channel == "WHISPER" and (type(target) ~= "string" or target == "") then
        return false, "invalid_target"
    end
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then
        return false, "unsupported"
    end
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, Comm.PREFIX, wire, channel, channel == "WHISPER" and target or nil)
    if not ok then
        return false, "send_error"
    end
    if not Util.HasSecret(res) and type(res) == "number" and res ~= 0 then
        return false, "send_failed"
    end
    return true, nil
end

---@param frames string[]
---@param startIndex integer
---@param channel string
---@param target string|integer|nil
local function sendRemainingChunks(frames, startIndex, channel, target)
    if startIndex > #frames then
        return
    end
    if Comm.IsMessagingRestricted() then
        return
    end
    local now = nowSec()
    local idx = startIndex
    while idx <= #frames do
        if not consumeToken(now) then
            if C_Timer and C_Timer.After then
                local nextIdx = idx
                C_Timer.After(CHUNK_PACE_SECONDS, function()
                    sendRemainingChunks(frames, nextIdx, channel, target)
                end)
            end
            return
        end
        sendRawWire(frames[idx], channel, target)
        idx = idx + 1
        if idx <= #frames and C_Timer and C_Timer.After then
            local nextIdx = idx
            C_Timer.After(CHUNK_PACE_SECONDS, function()
                sendRemainingChunks(frames, nextIdx, channel, target)
            end)
            return
        end
    end
end

---Sends a structured addon message over a WoW addon channel or Battle.net game data.
---@param msgType string Short message type token (e.g. "HELLO", "TYP")
---@param payload? string
---@param channel "WHISPER"|"PARTY"|"RAID"|"INSTANCE_CHAT"|"GUILD"|"OFFICER"|"BNET"
---@param target? string|integer Player name for WHISPER, or gameAccountID for BNET
---@param opts? SquawkerCommSendOpts
---@return boolean sent, string? reason
function Comm.Send(msgType, payload, channel, target, opts)
    if not initialized then
        Comm.Init()
    end
    if channel ~= "BNET" and not VALID_ADDON_CHANNELS[channel] then
        return false, "invalid_channel"
    end
    if channel == "WHISPER" and (type(target) ~= "string" or target == "") then
        return false, "invalid_target"
    end
    if channel == "BNET" and (type(target) ~= "number" or target <= 0) then
        return false, "invalid_target"
    end

    if Comm.IsMessagingRestricted() then
        if opts and opts.defer and #deferredQueue < MAX_DEFERRED_SENDS then
            table.insert(deferredQueue, {
                msgType = msgType,
                payload = payload or "",
                channel = channel,
                target = target,
                opts = opts,
            })
            return false, "deferred"
        end
        return false, "lockdown"
    end

    local now = nowSec()
    if opts and type(opts.minInterval) == "number" and opts.minInterval > 0 then
        local tKey = opts.throttleKey or (msgType .. "|" .. channel .. "|" .. tostring(target or ""))
        local lastAt = throttleTimestamps[tKey]
        if lastAt and (now - lastAt) < opts.minInterval then
            return false, "throttled"
        end
        throttleTimestamps[tKey] = now
    end

    local frames, encErr = Comm.EncodeFrames(msgType, payload)
    if not frames or #frames == 0 then
        return false, encErr or "encode_failed"
    end

    if not consumeToken(now) then
        return false, "rate_limited"
    end

    local ok, sendErr = sendRawWire(frames[1], channel, target)
    if not ok then
        return false, sendErr
    end

    if #frames > 1 then
        if C_Timer and C_Timer.After and not (opts and opts.immediate) then
            C_Timer.After(CHUNK_PACE_SECONDS, function()
                sendRemainingChunks(frames, 2, channel, target)
            end)
        else
            for i = 2, #frames do
                if not consumeToken(now) then
                    return false, "rate_limited"
                end
                local chunkOk, chunkErr = sendRawWire(frames[i], channel, target)
                if not chunkOk then
                    return false, chunkErr
                end
            end
        end
    end

    return true, nil
end

local deferredFlushScheduled = false

---Flushes any deferred sends queued during combat messaging lockdown, pacing retries if rate-limited.
function Comm.FlushDeferred()
    if #deferredQueue == 0 or Comm.IsMessagingRestricted() then
        return
    end
    local remaining = {}
    local hitRateLimit = false
    for i = 1, #deferredQueue do
        local item = deferredQueue[i]
        if hitRateLimit or Comm.IsMessagingRestricted() then
            table.insert(remaining, item)
        else
            local sendOpts = nil
            if type(item.opts) == "table" then
                sendOpts = {}
                for k, v in pairs(item.opts) do
                    sendOpts[k] = v
                end
                sendOpts.defer = false
            end
            local ok, reason = Comm.Send(item.msgType, item.payload, item.channel, item.target, sendOpts)
            if not ok and (reason == "rate_limited" or reason == "lockdown") then
                table.insert(remaining, item)
                hitRateLimit = true
            end
        end
    end
    deferredQueue = remaining
    if #deferredQueue > 0 and hitRateLimit and not Comm.IsMessagingRestricted() and C_Timer and C_Timer.After and not deferredFlushScheduled then
        deferredFlushScheduled = true
        C_Timer.After(CHUNK_PACE_SECONDS, function()
            deferredFlushScheduled = false
            Comm.FlushDeferred()
        end)
    end
end

---Registers a handler callback for an incoming message type.
---@param msgType string
---@param fn fun(payload: string, sender: SquawkerCommSender, channel: string, version: integer)
function Comm.RegisterHandler(msgType, fn)
    if type(msgType) ~= "string" or msgType == "" or type(fn) ~= "function" then
        return
    end
    local list = handlers[msgType]
    if not list then
        list = {}
        handlers[msgType] = list
    end
    for i = 1, #list do
        if list[i] == fn then
            return
        end
    end
    table.insert(list, fn)
end

---Registers a listener notified whenever a Squawker peer is newly discovered or updated.
---@param fn fun(peer: SquawkerPeerInfo)
function Comm.RegisterPresenceListener(fn)
    presenceEmitter.Register(fn)
end

---@param key string
---@return string
local function normalizePeerLookupKey(key)
    if type(key) ~= "string" or key == "" then
        return ""
    end
    if key:sub(1, 5) == "bnet:" then
        return key:lower()
    end
    if key:find("#", 1, true) then
        return "bnet:" .. key:lower()
    end
    local normKey = Util.NormalizePlayer(key)
    return normKey:lower()
end

---@param sender SquawkerCommSender
---@param channel string
---@param version integer
---@param addonVersion? string
local function recordPeerPresence(sender, channel, version, addonVersion)
    local pKey = sender.isBNet and ("bnet:" .. (sender.bnetKey or tostring(sender.gameAccountID or "")):lower())
        or sender.key:lower()
    if pKey == "" or pKey == "bnet:" then
        return
    end
    local now = nowSec()
    local existing = knownPeers[pKey]
    local isNew = (existing == nil)
    if not existing then
        existing = {
            key = sender.isBNet and (sender.bnetKey or pKey) or sender.key,
            name = sender.name,
            version = version,
            addonVersion = addonVersion,
            lastSeen = now,
            channels = {},
            isBNet = sender.isBNet and true or false,
            gameAccountID = sender.gameAccountID,
            bnetAccountID = sender.bnetAccountID,
        }
        knownPeers[pKey] = existing
    else
        existing.name = sender.name or existing.name
        existing.version = version or existing.version
        if type(addonVersion) == "string" and addonVersion ~= "" then
            existing.addonVersion = addonVersion
        end
        existing.lastSeen = now
        if sender.gameAccountID then
            existing.gameAccountID = sender.gameAccountID
        end
        if sender.bnetAccountID then
            existing.bnetAccountID = sender.bnetAccountID
        end
    end
    existing.channels[channel] = true

    if isNew then
        presenceEmitter.Notify(existing)
    end
end

---@param key string Player key ("Name-Realm" / "Name"), BattleTag ("name#1234"), or "bnet:<key>"
---@return boolean
function Comm.IsPeerKnown(key)
    local k = normalizePeerLookupKey(key)
    return k ~= "" and knownPeers[k] ~= nil
end

---@param key string
---@return SquawkerPeerInfo?
function Comm.GetPeerInfo(key)
    local k = normalizePeerLookupKey(key)
    if k == "" then
        return nil
    end
    return knownPeers[k]
end

---@param now number
local function pruneStaleReassemblyBuffers(now)
    for k, buf in pairs(reassemblyBuffers) do
        if (now - buf.createdAt) >= REASSEMBLY_TTL_SECONDS then
            reassemblyBuffers[k] = nil
        end
    end
end

local function evictOldestReassemblyBufferIfFull()
    local count = 0
    local oldestKey, oldestAt = nil, nil
    for k, buf in pairs(reassemblyBuffers) do
        count = count + 1
        if not oldestAt or buf.createdAt < oldestAt then
            oldestAt = buf.createdAt
            oldestKey = k
        end
    end
    if count >= MAX_REASSEMBLY_BUFFERS and oldestKey then
        reassemblyBuffers[oldestKey] = nil
    end
end

---@param msgType string
---@param payload string
---@param sender SquawkerCommSender
---@param channel string
---@param version integer
local function dispatchMessage(msgType, payload, sender, channel, version)
    local list = handlers[msgType]
    if not list then
        return
    end
    for i = 1, #list do
        pcall(list[i], payload, sender, channel, version)
    end
end

---@param wire string
---@param sender SquawkerCommSender
---@param channel string
local function processIncomingWire(wire, sender, channel)
    local frame = Comm.DecodeFrame(wire)
    if not frame then
        return
    end

    recordPeerPresence(sender, channel, frame.version, nil)

    if frame.kind == "S" then
        dispatchMessage(frame.msgType, frame.payload, sender, channel, frame.version)
        return
    end

    local now = nowSec()
    pruneStaleReassemblyBuffers(now)
    local senderId = sender.isBNet and ("bnet:" .. tostring(sender.bnetKey or sender.gameAccountID or "")) or sender.key:lower()
    local bufKey = senderId .. "\31" .. channel .. "\31" .. frame.msgId
    local buf = reassemblyBuffers[bufKey]
    if not buf or buf.total ~= frame.total or buf.msgType ~= frame.msgType then
        if not buf then
            evictOldestReassemblyBufferIfFull()
        end
        buf = {
            msgType = frame.msgType,
            version = frame.version,
            total = frame.total,
            received = 0,
            parts = {},
            createdAt = now,
        }
        reassemblyBuffers[bufKey] = buf
    end

    if buf.parts[frame.index] == nil then
        buf.parts[frame.index] = frame.payload
        buf.received = buf.received + 1
    end

    if buf.received >= buf.total then
        reassemblyBuffers[bufKey] = nil
        local assembled = {}
        for i = 1, buf.total do
            assembled[i] = buf.parts[i] or ""
        end
        dispatchMessage(buf.msgType, table.concat(assembled), sender, channel, buf.version)
    end
end

---Resolves a `BN_CHAT_MSG_ADDON` `senderID` (gameAccountID) into a `SquawkerCommSender`.
---@param gameAccountID integer
---@return SquawkerCommSender?
local function resolveBNetGameAccountSender(gameAccountID)
    if type(gameAccountID) ~= "number" or gameAccountID <= 0 then
        return nil
    end

    local bnetKey = nil
    local bnetAccountID = nil
    local displayName = nil

    -- 1. Check Squawker's cached Battle.net friend list first (avoids extra API calls)
    if ns.Actions and ns.Actions.GetBNetFriendByGameAccountID then
        local cached = ns.Actions.GetBNetFriendByGameAccountID(gameAccountID)
        if cached then
            bnetKey = cached.bnetKey
            bnetAccountID = cached.bnetAccountID
            displayName = cached.displayName
        end
    end

    -- 2. Fallback to C_BattleNet.GetGameAccountInfoByID -> GetAccountInfoByGUID
    if not bnetKey and C_BattleNet and C_BattleNet.GetGameAccountInfoByID then
        local ok, ga = pcall(C_BattleNet.GetGameAccountInfoByID, gameAccountID)
        if ok and type(ga) == "table" then
            local charName = Util.SafeString(ga.characterName)
            local playerGuid = Util.SafeString(ga.playerGuid)
            if playerGuid and C_BattleNet.GetAccountInfoByGUID then
                local okAcc, acc = pcall(C_BattleNet.GetAccountInfoByGUID, playerGuid)
                if okAcc and type(acc) == "table" then
                    local accId = Util.SafeNumber(acc.bnetAccountID)
                    local tag = Util.SafeString(acc.battleTag)
                    local accName = Util.SafeString(acc.accountName)
                    if accId and accId > 0 then
                        bnetAccountID = accId
                        if ns.Actions and ns.Actions.GetBNetFriendInfo then
                            local info = ns.Actions.GetBNetFriendInfo(nil, accId)
                            if info then
                                bnetKey = info.bnetKey
                                displayName = info.displayName
                            end
                        end
                    end
                    if not bnetKey and tag then
                        bnetKey = tag:lower()
                    elseif not bnetKey and accId and accId > 0 then
                        bnetKey = "id:" .. tostring(accId)
                    end
                    if not displayName then
                        if accName and not accName:find("|K", 1, true) then
                            displayName = accName
                        elseif tag then
                            displayName = tag:match("^([^#]+)") or tag
                        end
                    end
                end
            end
            if not displayName and charName then
                displayName = charName
            end
        end
    end

    if not bnetKey then
        bnetKey = "ga:" .. tostring(gameAccountID)
    end
    if not displayName then
        displayName = "Battle.net Friend"
    end

    return {
        key = "bnet:" .. bnetKey,
        name = displayName,
        isBNet = true,
        gameAccountID = gameAccountID,
        bnetAccountID = bnetAccountID,
        bnetKey = bnetKey,
        rawSender = tostring(gameAccountID),
    }
end

---Handles WoW's `CHAT_MSG_ADDON` event.
---@param prefix any
---@param text any
---@param channel any
---@param sender any
function Comm.OnAddonMessage(prefix, text, channel, sender)
    if Util.HasSecret(prefix, text, channel, sender) then
        return
    end
    if prefix ~= Comm.PREFIX or type(text) ~= "string" or type(channel) ~= "string" or type(sender) ~= "string" or sender == "" then
        return
    end
    local normKey, shortName = Util.NormalizePlayer(sender)
    if Util.IsSelfPlayer and Util.IsSelfPlayer(normKey) then
        return
    end
    ---@type SquawkerCommSender
    local senderInfo = {
        key = normKey,
        name = shortName,
        isBNet = false,
        rawSender = sender,
    }
    processIncomingWire(text, senderInfo, channel)
end

---Handles WoW's `BN_CHAT_MSG_ADDON` event.
---@param prefix any
---@param text any
---@param channel any
---@param senderID any
function Comm.OnBNetAddonMessage(prefix, text, channel, senderID)
    if Util.HasSecret(prefix, text, channel, senderID) then
        return
    end
    if prefix ~= Comm.PREFIX or type(text) ~= "string" or type(senderID) ~= "number" or senderID <= 0 then
        return
    end
    local senderInfo = resolveBNetGameAccountSender(senderID)
    if not senderInfo then
        return
    end
    processIncomingWire(text, senderInfo, "BNET")
end

---Sends a throttled `HELLO` presence announcement over the given channel.
---@param channel "WHISPER"|"PARTY"|"RAID"|"INSTANCE_CHAT"|"GUILD"|"OFFICER"|"BNET"
---@param target? string|integer
---@return boolean sent, string? reason
function Comm.AnnouncePresence(channel, target)
    local cooldown = HELLO_COOLDOWN_CHANNEL
    if channel == "PARTY" or channel == "RAID" or channel == "INSTANCE_CHAT" then
        cooldown = HELLO_COOLDOWN_GROUP
    elseif channel == "WHISPER" or channel == "BNET" then
        cooldown = HELLO_COOLDOWN_DIRECT
    end
    local tKey = "HELLO|" .. channel .. "|" .. tostring(target or "")
    return Comm.Send("HELLO", getAddonVersion(), channel, target, {
        throttleKey = tKey,
        minInterval = cooldown,
    })
end

---Determines the best active group addon channel ("INSTANCE_CHAT", "RAID", or "PARTY"), or nil if solo.
---@return "INSTANCE_CHAT"|"RAID"|"PARTY"|nil
function Comm.GetActiveGroupChannel()
    local _, instCat = Util.GetPartyCategories()
    if IsInGroup and IsInGroup(instCat) then
        return "INSTANCE_CHAT"
    end
    if IsInRaid and IsInRaid() then
        return "RAID"
    end
    if IsInGroup and IsInGroup() then
        return "PARTY"
    end
    return nil
end

---Escapes wire-protocol delimiter characters as `%XX`.
---@param s? string|number|boolean
---@param pattern? string Optional Lua character-class pattern (defaults to `"[%%~;,\n\r|]"`)
---@return string
function Comm.EscapeWire(s, pattern)
    if s == nil then
        return ""
    end
    return (tostring(s):gsub(pattern or "[%%~;,\n\r|]", function(ch)
        return string.format("%%%02X", string.byte(ch))
    end))
end

---Unescapes `%XX` sequences produced by `Comm.EscapeWire`.
---@param s? string
---@return string
function Comm.UnescapeWire(s)
    if type(s) ~= "string" or s == "" then
        return ""
    end
    return (s:gsub("%%(%x%x)", function(hex)
        return string.char(tonumber(hex, 16) or 63)
    end))
end

---Splits `s` on plain literal separator `sep` (preserving empty segments).
---@param s string
---@param sep string
---@return string[]
function Comm.SplitPlain(s, sep)
    local out = {}
    if type(s) ~= "string" then
        return out
    end
    local start = 1
    while true do
        local idx = s:find(sep, start, true)
        if not idx then
            table.insert(out, s:sub(start))
            break
        end
        table.insert(out, s:sub(start, idx - 1))
        start = idx + #sep
    end
    return out
end

---Sends a list of addon comm payloads sequentially with pacing and rate-limit retries.
---@param msgType string
---@param payloads string[]
---@param channel "WHISPER"|"PARTY"|"RAID"|"INSTANCE_CHAT"|"GUILD"|"OFFICER"|"BNET"
---@param target? string|integer
---@param opts? { pace?: number, framePace?: number, endDelay?: number, maxRetries?: integer, isStillValid?: fun(): boolean }
function Comm.SendPaced(msgType, payloads, channel, target, opts)
    if type(payloads) ~= "table" or #payloads == 0 then
        return
    end
    opts = opts or {}
    local pace = opts.pace or 0.6
    local framePace = opts.framePace or 0
    local endDelay = opts.endDelay or 0
    local maxRetries = opts.maxRetries or 4
    local isStillValid = opts.isStillValid

    local function sendAt(idx, retries)
        if idx > #payloads or (Comm.IsMessagingRestricted and Comm.IsMessagingRestricted()) then
            return
        end
        if isStillValid and not isStillValid() then
            return
        end
        local ok, reason = Comm.Send(msgType, payloads[idx], channel, target)
        if not ok and reason == "rate_limited" and retries < maxRetries then
            if C_Timer and C_Timer.After then
                C_Timer.After(pace, function()
                    sendAt(idx, retries + 1)
                end)
            end
            return
        end
        if idx < #payloads then
            local wait = pace
            if framePace > 0 then
                local frames = Comm.EncodeFrames and Comm.EncodeFrames(msgType, payloads[idx]) or nil
                local frameCount = (type(frames) == "table") and #frames or 1
                wait = (frameCount * framePace) + pace
            end
            if endDelay > 0 and idx + 1 == #payloads then
                wait = wait + endDelay
            end
            if C_Timer and C_Timer.After then
                C_Timer.After(wait, function()
                    sendAt(idx + 1, 0)
                end)
            else
                sendAt(idx + 1, 0)
            end
        end
    end
    sendAt(1, 0)
end

---Splits a thread ID (`"dm:..."`, `"bnet:..."`, `"party:..."`, `"channel:..."`, `"all"`) into `(kind, value)`.
---@param threadId? string
---@return string kind, string val
function Comm.ParseThreadId(threadId)
    if type(threadId) ~= "string" or threadId == "" or threadId == "all" then
        return "all", ""
    end
    local kind, val = threadId:match("^([^:]+):(.*)$")
    if kind and val then
        return kind, val
    end
    return "all", ""
end

---Resolves the addon comm `(channel, target)` for an outgoing packet on `threadId`.
---@param threadId? string
---@param opts? { allChatTarget?: { chatType?: string } }
---@return "WHISPER"|"PARTY"|"RAID"|"INSTANCE_CHAT"|"GUILD"|"OFFICER"|"BNET"|nil channel, string|integer|nil target
function Comm.ResolveThreadOutgoingTarget(threadId, opts)
    local kind, val = Comm.ParseThreadId(threadId)
    local Store = ns.Store
    local Actions = ns.Actions

    if kind == "dm" and val ~= "" then
        local partner = Store and Store.GetPlayer and Store.GetPlayer(val) or nil
        if Actions and Actions.GetPlayerPresence then
            local presence = Actions.GetPlayerPresence(val, partner)
            if presence and presence.status == "offline" then
                return nil, nil
            end
        end
        return "WHISPER", val
    elseif kind == "bnet" and val ~= "" then
        local thread = Store and Store.GetBNetThread and Store.GetBNetThread(val) or nil
        local bnInfo = Actions and Actions.GetBNetFriendInfo and Actions.GetBNetFriendInfo(val, thread and thread.lastAccountID or nil) or nil
        if not bnInfo or not bnInfo.isOnline or type(bnInfo.gameAccountID) ~= "number" or bnInfo.gameAccountID <= 0 then
            return nil, nil
        end
        return "BNET", bnInfo.gameAccountID
    elseif kind == "party" and val ~= "" then
        local party = Store and Store.GetPartyById and Store.GetPartyById(val) or nil
        if not party or not party.active then
            return nil, nil
        end
        local _, instCat = Util.GetPartyCategories()
        if party.category == instCat then
            return "INSTANCE_CHAT", nil
        elseif party.isRaid then
            return "RAID", nil
        end
        return "PARTY", nil
    elseif kind == "channel" then
        if val == "Guild" then
            if IsInGuild and IsInGuild() then
                return "GUILD", nil
            end
            return nil, nil
        elseif val == "Officer" then
            if Actions and Actions.CanSpeakInOfficerChat and Actions.CanSpeakInOfficerChat() then
                return "OFFICER", nil
            end
            return nil, nil
        end
        return nil, nil
    elseif kind == "all" and opts and type(opts.allChatTarget) == "table" then
        local ct = opts.allChatTarget.chatType
        if ct == "GUILD" then
            return (IsInGuild and IsInGuild()) and "GUILD" or nil, nil
        elseif ct == "OFFICER" then
            return (Actions and Actions.CanSpeakInOfficerChat and Actions.CanSpeakInOfficerChat()) and "OFFICER" or nil, nil
        elseif ct == "INSTANCE_CHAT" or ct == "RAID" or ct == "PARTY" then
            local activeChan = Comm.GetActiveGroupChannel()
            if activeChan then
                return ct, nil
            end
            return nil, nil
        end
    end

    return nil, nil
end

---Maps an incoming addon comm `(channel, sender)` back to its local Squawker `threadId`.
---@param channel string
---@param sender SquawkerCommSender
---@return string? threadId
function Comm.ResolveIncomingThreadId(channel, sender)
    local Store = ns.Store
    if channel == "WHISPER" then
        local resolved = (Store and Store.FindPlayerByName and Store.FindPlayerByName(sender.key))
            or (Store and Store.FindPlayerByName and Store.FindPlayerByName(sender.name))
            or sender.key
        return "dm:" .. resolved
    elseif channel == "BNET" then
        if type(sender.bnetKey) == "string" and sender.bnetKey ~= "" then
            return "bnet:" .. sender.bnetKey
        end
        return nil
    elseif channel == "GUILD" then
        return "channel:Guild"
    elseif channel == "OFFICER" then
        return "channel:Officer"
    elseif channel == "PARTY" or channel == "RAID" or channel == "INSTANCE_CHAT" then
        local homeCat, instCat = Util.GetPartyCategories()
        local cat = (channel == "INSTANCE_CHAT") and instCat or homeCat
        local party = (Store and Store.GetActiveParty) and (Store.GetActiveParty(cat) or Store.GetActiveParty()) or nil
        if party and party.active and party.id then
            return "party:" .. party.id
        end
        return nil
    end
    return nil
end

---Resolves `(lookupKey, displayName, classToken)` for an incoming `SquawkerCommSender`.
---@param sender SquawkerCommSender
---@return string senderLookupKey, string displayName, string? classToken
function Comm.ResolveSenderDisplay(sender)
    if sender.isBNet then
        local lookup = ("bnet:" .. (sender.bnetKey or tostring(sender.gameAccountID or ""))):lower()
        return lookup, sender.name or "Battle.net Friend", nil
    end
    local Store = ns.Store
    local p = Store and Store.GetPlayer and Store.GetPlayer(sender.key) or nil
    local displayName = (p and p.name) or sender.name or Util.StripRealm(sender.key)
    local classToken = p and p.class or nil
    return sender.key:lower(), displayName, classToken
end

---Announces presence to the player's current guild and/or active group (throttled).
function Comm.AnnounceSessionChannels()
    if IsInGuild and IsInGuild() then
        Comm.AnnouncePresence("GUILD")
    end
    local groupChan = Comm.GetActiveGroupChannel()
    if groupChan then
        Comm.AnnouncePresence(groupChan)
    end
end

-- Built-in HELLO / ACK handlers for passive + active peer presence
Comm.RegisterHandler("HELLO", function(payload, sender, channel, version)
    recordPeerPresence(sender, channel, version, Util.SafeString(payload))
    if channel == "WHISPER" then
        Comm.Send("ACK", getAddonVersion(), "WHISPER", sender.key, {
            throttleKey = "ACK|WHISPER|" .. sender.key:lower(),
            minInterval = ACK_COOLDOWN_DIRECT,
        })
    elseif channel == "BNET" and sender.gameAccountID then
        Comm.Send("ACK", getAddonVersion(), "BNET", sender.gameAccountID, {
            throttleKey = "ACK|BNET|" .. tostring(sender.gameAccountID),
            minInterval = ACK_COOLDOWN_DIRECT,
        })
    elseif channel == "PARTY" or channel == "RAID" or channel == "INSTANCE_CHAT" or channel == "GUILD" then
        local ackKey = "ACK|" .. channel
        local now = nowSec()
        local lastAt = throttleTimestamps[ackKey]
        if not lastAt or (now - lastAt) >= ACK_COOLDOWN_CHANNEL then
            local function sendChannelAck()
                Comm.Send("ACK", getAddonVersion(), channel, nil, {
                    throttleKey = ackKey,
                    minInterval = ACK_COOLDOWN_CHANNEL,
                })
            end
            if C_Timer and C_Timer.After then
                local jitter = 0.5 + (math.random() * 2.5)
                C_Timer.After(jitter, sendChannelAck)
            else
                sendChannelAck()
            end
        end
    end
end)

Comm.RegisterHandler("ACK", function(payload, sender, channel, version)
    recordPeerPresence(sender, channel, version, Util.SafeString(payload))
end)

---Resets session state (intended for unit tests).
function Comm.ResetState()
    initialized = false
    prefixRegistered = false
    nextMsgId = 0
    bucketTokens = BUCKET_CAPACITY
    bucketLastRefill = 0
    knownPeers = {}
    reassemblyBuffers = {}
    throttleTimestamps = {}
    deferredQueue = {}
    deferredFlushScheduled = false
end
