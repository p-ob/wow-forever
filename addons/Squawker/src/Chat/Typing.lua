---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store
local Comm = ns.Comm

---@class SquawkerTyping
local Typing = {}
ns.Typing = Typing

Typing.HEARTBEAT_INTERVAL = 3.5
Typing.EXPIRE_SECONDS = 6.0

---@type { channel: string, target: string|integer|nil, key: string, lastSentAt: number }?
local activeOutgoing = nil

---@type table<string, table<string, SquawkerTypingEntry>>
local typersByThread = {}

---@type (fun(threadId: string))[]
local listeners = {}

local expiryTimerScheduled = false
local expiryTimerToken = 0

---@return number
local function nowSec()
    if GetTime then
        local ok, t = pcall(GetTime)
        if ok and not Util.HasSecret(t) and type(t) == "number" then
            return t
        end
    end
    return time and time() or 0
end

---@param threadId string
local function notifyListeners(threadId)
    for i = 1, #listeners do
        pcall(listeners[i], threadId)
    end
end

---Returns true when outgoing typing indicators are enabled in Settings (opt-out; default true).
---@return boolean
function Typing.IsEnabled()
    if Store and Store.GetSendTypingIndicators then
        return Store.GetSendTypingIndicators()
    end
    return true
end

---Registers a listener notified whenever a thread's active typers change.
---@param fn fun(threadId: string)
function Typing.RegisterListener(fn)
    if type(fn) ~= "function" then
        return
    end
    for i = 1, #listeners do
        if listeners[i] == fn then
            return
        end
    end
    table.insert(listeners, fn)
end

---@param threadId string
---@return string kind, string val
local function parseThreadId(threadId)
    if type(threadId) ~= "string" or threadId == "" or threadId == "all" then
        return "all", ""
    end
    local kind, val = threadId:match("^([^:]+):(.*)$")
    if kind and val then
        return kind, val
    end
    return "all", ""
end

---@param allChatTarget? { chatType?: string }
---@return string?
local function resolveAllChatThreadId(allChatTarget)
    if type(allChatTarget) ~= "table" then
        return nil
    end
    local ct = allChatTarget.chatType
    if ct == "GUILD" then
        return "channel:Guild"
    elseif ct == "OFFICER" then
        return "channel:Officer"
    elseif ct == "PARTY" or ct == "RAID" or ct == "INSTANCE_CHAT" then
        local instCat = _G["LE_PARTY_CATEGORY_INSTANCE"] or (Enum and Enum.PartyCategory and Enum.PartyCategory.Instance) or 2
        local homeCat = _G["LE_PARTY_CATEGORY_HOME"] or (Enum and Enum.PartyCategory and Enum.PartyCategory.Home) or 1
        local cat = (ct == "INSTANCE_CHAT") and instCat or homeCat
        local party = (Store and Store.GetActiveParty) and (Store.GetActiveParty(cat) or Store.GetActiveParty()) or nil
        if party and party.active and party.id then
            return "party:" .. party.id
        end
    end
    return nil
end

---Resolves the addon comm channel & target for an outgoing typing indicator on `threadId`.
---@param threadId? string
---@param opts? { allChatTarget?: { chatType?: string } }
---@return "WHISPER"|"PARTY"|"RAID"|"INSTANCE_CHAT"|"GUILD"|"OFFICER"|"BNET"|nil channel, string|integer|nil target
function Typing.ResolveOutgoingTarget(threadId, opts)
    local kind, val = parseThreadId(threadId)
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
        local instCat = _G["LE_PARTY_CATEGORY_INSTANCE"] or (Enum and Enum.PartyCategory and Enum.PartyCategory.Instance) or 2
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
            local activeChan = Comm and Comm.GetActiveGroupChannel and Comm.GetActiveGroupChannel() or nil
            if activeChan then
                return ct, nil
            end
            return nil, nil
        end
    end

    return nil, nil
end

---Stops any active outgoing typing state, optionally sending an explicit stop packet.
---@param skipSend? boolean
function Typing.NotifyStopped(skipSend)
    if not activeOutgoing then
        return
    end
    local prev = activeOutgoing
    activeOutgoing = nil
    if not skipSend and Comm and Comm.Send then
        Comm.Send("TYP", "0", prev.channel, prev.target)
    end
end

---Called when the user edits text in a compose input. Emits throttled typing heartbeats
---or an explicit stop signal if the input was cleared or starts with `/`.
---@param threadId? string
---@param text? string
---@param opts? { allChatTarget?: { chatType?: string } }
function Typing.NotifyTextChanged(threadId, text, opts)
    if not Typing.IsEnabled() then
        Typing.NotifyStopped()
        return
    end
    local trimmed = (type(text) == "string") and Util.Trim(text) or ""
    if trimmed == "" or trimmed:sub(1, 1) == "/" then
        Typing.NotifyStopped()
        return
    end

    local channel, target = Typing.ResolveOutgoingTarget(threadId, opts)
    if not channel then
        Typing.NotifyStopped()
        return
    end

    local ctxKey = channel .. "|" .. tostring(target or "")
    local now = nowSec()
    if activeOutgoing and activeOutgoing.key ~= ctxKey then
        Typing.NotifyStopped()
    end

    if not activeOutgoing or (now - activeOutgoing.lastSentAt) >= Typing.HEARTBEAT_INTERVAL then
        local sent = Comm and Comm.Send and Comm.Send("TYP", "1", channel, target) or false
        if sent then
            activeOutgoing = {
                channel = channel,
                target = target,
                key = ctxKey,
                lastSentAt = now,
            }
        end
    end
end

---Called when the user toggles the "Share typing indicator" setting.
---@param enabled boolean
function Typing.OnSettingChanged(enabled)
    if not enabled then
        Typing.NotifyStopped()
    end
end

---@param now number
---@return string[] changedThreads, number? soonestExpiry
local function pruneExpired(now)
    ---@type string[]
    local changed = {}
    local soonest = nil
    for threadId, map in pairs(typersByThread) do
        local removedAny = false
        local remaining = 0
        for senderKey, entry in pairs(map) do
            if entry.expiresAt <= now then
                map[senderKey] = nil
                removedAny = true
            else
                remaining = remaining + 1
                if not soonest or entry.expiresAt < soonest then
                    soonest = entry.expiresAt
                end
            end
        end
        if remaining == 0 then
            typersByThread[threadId] = nil
        end
        if removedAny then
            table.insert(changed, threadId)
        end
    end
    return changed, soonest
end

local scheduleExpiryCheck

scheduleExpiryCheck = function()
    local now = nowSec()
    local changed, soonest = pruneExpired(now)
    for i = 1, #changed do
        notifyListeners(changed[i])
    end
    if not (C_Timer and C_Timer.After) then
        return
    end
    if not soonest then
        expiryTimerScheduled = false
        return
    end
    if expiryTimerScheduled then
        return
    end
    expiryTimerScheduled = true
    expiryTimerToken = expiryTimerToken + 1
    local token = expiryTimerToken
    local delay = math.max(0.2, (soonest - now) + 0.05)
    C_Timer.After(delay, function()
        if token ~= expiryTimerToken then
            return
        end
        expiryTimerScheduled = false
        local changed, nextSoonest = pruneExpired(nowSec())
        for i = 1, #changed do
            notifyListeners(changed[i])
        end
        if nextSoonest then
            scheduleExpiryCheck()
        end
    end)
end

---@param channel string
---@param sender SquawkerCommSender
---@return string? threadId
local function resolveIncomingThreadId(channel, sender)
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
        local instCat = _G["LE_PARTY_CATEGORY_INSTANCE"] or (Enum and Enum.PartyCategory and Enum.PartyCategory.Instance) or 2
        local homeCat = _G["LE_PARTY_CATEGORY_HOME"] or (Enum and Enum.PartyCategory and Enum.PartyCategory.Home) or 1
        local cat = (channel == "INSTANCE_CHAT") and instCat or homeCat
        local party = (Store and Store.GetActiveParty) and (Store.GetActiveParty(cat) or Store.GetActiveParty()) or nil
        if party and party.active and party.id then
            return "party:" .. party.id
        end
        return nil
    end
    return nil
end

---@param sender SquawkerCommSender
---@return string senderLookupKey, string displayName, string? classToken
local function resolveSenderDisplay(sender)
    if sender.isBNet then
        local lookup = ("bnet:" .. (sender.bnetKey or tostring(sender.gameAccountID or ""))):lower()
        return lookup, sender.name or "Battle.net Friend", nil
    end
    local p = Store and Store.GetPlayer and Store.GetPlayer(sender.key) or nil
    local displayName = (p and p.name) or sender.name or Util.StripRealm(sender.key)
    local classToken = p and p.class or nil
    return sender.key:lower(), displayName, classToken
end

---@param payload string
---@param sender SquawkerCommSender
---@param channel string
local function onIncomingTypingPacket(payload, sender, channel)
    local threadId = resolveIncomingThreadId(channel, sender)
    if not threadId then
        return
    end
    local senderLookup, displayName, classToken = resolveSenderDisplay(sender)

    if payload == "0" then
        local map = typersByThread[threadId]
        if map and map[senderLookup] then
            map[senderLookup] = nil
            if next(map) == nil then
                typersByThread[threadId] = nil
            end
            notifyListeners(threadId)
        end
        return
    end

    if payload ~= "1" then
        return
    end

    local now = nowSec()
    local map = typersByThread[threadId]
    if not map then
        map = {}
        typersByThread[threadId] = map
    end
    local wasNew = (map[senderLookup] == nil)
    map[senderLookup] = {
        key = sender.isBNet and ("bnet:" .. (sender.bnetKey or "")) or sender.key,
        name = displayName,
        class = classToken,
        expiresAt = now + Typing.EXPIRE_SECONDS,
    }
    scheduleExpiryCheck()
    if wasNew then
        notifyListeners(threadId)
    end
end

if Comm and Comm.RegisterHandler then
    Comm.RegisterHandler("TYP", onIncomingTypingPacket)
end

---Immediately clears a sender's typing indicator on `threadId` (e.g., when their message arrives).
---@param threadId? string
---@param senderKey? string Player name/key or bnetKey
function Typing.ClearSender(threadId, senderKey)
    if type(threadId) ~= "string" or threadId == "" or type(senderKey) ~= "string" or senderKey == "" then
        return
    end
    local map = typersByThread[threadId]
    if not map then
        return
    end
    local removed = false
    local lowerRaw = senderKey:lower()
    if map[lowerRaw] then
        map[lowerRaw] = nil
        removed = true
    elseif map["bnet:" .. lowerRaw] then
        map["bnet:" .. lowerRaw] = nil
        removed = true
    else
        local normKey = Util.NormalizePlayer(senderKey):lower()
        if map[normKey] then
            map[normKey] = nil
            removed = true
        end
    end
    if removed then
        if next(map) == nil then
            typersByThread[threadId] = nil
        end
        notifyListeners(threadId)
    end
end

---@param a SquawkerTypingEntry
---@param b SquawkerTypingEntry
---@return boolean
local function compareTyperAsc(a, b)
    return (a.name or ""):lower() < (b.name or ""):lower()
end

---Returns the currently active (non-expired) typers for `threadId`.
---@param threadId? string
---@param opts? { allChatTarget?: { chatType?: string } }
---@return SquawkerTypingEntry[]
function Typing.GetTypers(threadId, opts)
    local targetThread = threadId
    if targetThread == "all" and opts and opts.allChatTarget then
        targetThread = resolveAllChatThreadId(opts.allChatTarget)
    end
    if type(targetThread) ~= "string" or targetThread == "" then
        return {}
    end
    local map = typersByThread[targetThread]
    if not map then
        return {}
    end
    local now = nowSec()
    ---@type SquawkerTypingEntry[]
    local active = {}
    local anyExpired = false
    for k, entry in pairs(map) do
        if entry.expiresAt <= now then
            map[k] = nil
            anyExpired = true
        else
            table.insert(active, entry)
        end
    end
    if anyExpired and next(map) == nil then
        typersByThread[targetThread] = nil
    end
    table.sort(active, compareTyperAsc)
    return active
end

---Formats the typing status line for `threadId`, or returns nil when nobody is typing.
---@param threadId? string
---@param opts? { allChatTarget?: { chatType?: string } }
---@return string?
function Typing.FormatForThread(threadId, opts)
    local active = Typing.GetTypers(threadId, opts)
    local n = #active
    if n == 0 then
        return nil
    end
    if n == 1 then
        return (active[1].name or "Someone") .. " is typing..."
    elseif n == 2 then
        return (active[1].name or "Someone") .. " and " .. (active[2].name or "Someone") .. " are typing..."
    end
    return "Several people are typing..."
end

---Resets session typing state (intended for unit tests).
function Typing.ResetState()
    activeOutgoing = nil
    typersByThread = {}
    expiryTimerScheduled = false
    expiryTimerToken = expiryTimerToken + 1
end
