---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Comm = ns.Comm

---@class SquawkerInteractions
local Interactions = {}
ns.Interactions = Interactions

Interactions.BUCKET_SECONDS = 15
Interactions.MAX_TRACKED_MESSAGES = 400
Interactions.MAX_REPLY_SENDER_LEN = 32
Interactions.MAX_REPLY_SNIPPET_LEN = 90

---@type SquawkerReactionDef[]
Interactions.REACTIONS = {
    { id = "gratz", label = "Gratz!", icon = "Interface\\GroupFrame\\UI-Group-LeaderIcon" },
    { id = "check", label = "Yes", icon = "Interface\\RaidFrame\\ReadyCheck-Ready" },
    { id = "fire", label = "Hype", icon = "Interface\\Icons\\Spell_Fire_Fire" },
    { id = "cheers", label = "Cheers", icon = "Interface\\Icons\\INV_Drink_05" },
    { id = "loot", label = "Loot", icon = "Interface\\Icons\\INV_Misc_Coin_01" },
    { id = "gg", label = "GG", icon = "Interface\\Icons\\Ability_DualWield" },
    { id = "star", label = "Star", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1" },
    { id = "skull", label = "Skull", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8" },
    { id = "diamond", label = "Diamond", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_3" },
    { id = "triangle", label = "Triangle", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_4" },
    { id = "question", label = "Question", icon = "Interface\\RaidFrame\\ReadyCheck-Waiting" },
    { id = "cross", label = "No", icon = "Interface\\RaidFrame\\ReadyCheck-NotReady" },
}

---@type table<string, SquawkerReactionDef>
Interactions.REACTION_BY_ID = {}
for i = 1, #Interactions.REACTIONS do
    local def = Interactions.REACTIONS[i]
    Interactions.REACTION_BY_ID[def.id] = def
end

---@type table<string, table<string, table<string, table<string, SquawkerReactionActor>>>>
-- reactionsByThread[threadId][msgId][reactionId][actorLookupKey] = { key, name, isSelf }
local reactionsByThread = {}

---@type table<string, table<string, SquawkerReplyRef>>
-- repliesByThread[threadId][replyMsgId] = { targetMsgId, targetSender, targetSnippet }
local repliesByThread = {}

---@type table<string, table<string, SquawkerSpellLinkRef[]>>
-- spellLinksByThread[threadId][msgId] = { { spellID, label }, ... }
local spellLinksByThread = {}

local MAX_SPELL_LINKS_PER_MSG = 5
local MAX_SPELL_LABEL_LEN = 64

---@type { kind: "rxn"|"rpl"|"spl", threadId: string, msgId: string }[]
local trackedOrder = {}
---@type table<string, boolean>
local trackedSet = {}

local emitter = Util.CreateEventEmitter()
local notifyListeners = emitter.Notify

---Registers a listener notified whenever a thread's reactions or reply links change.
---@param fn fun(threadId: string)
function Interactions.RegisterListener(fn)
    emitter.Register(fn)
end

---@param kind "rxn"|"rpl"|"spl"
---@param threadId string
---@param msgId string
local function trackEntry(kind, threadId, msgId)
    local key = kind .. "|" .. threadId .. "|" .. msgId
    if trackedSet[key] then
        return
    end
    trackedSet[key] = true
    table.insert(trackedOrder, { kind = kind, threadId = threadId, msgId = msgId })
    while #trackedOrder > Interactions.MAX_TRACKED_MESSAGES do
        local oldest = table.remove(trackedOrder, 1)
        if oldest then
            local oldKey = oldest.kind .. "|" .. oldest.threadId .. "|" .. oldest.msgId
            trackedSet[oldKey] = nil
            if oldest.kind == "rxn" then
                local tMap = reactionsByThread[oldest.threadId]
                if tMap then
                    tMap[oldest.msgId] = nil
                    if next(tMap) == nil then
                        reactionsByThread[oldest.threadId] = nil
                    end
                end
            elseif oldest.kind == "rpl" then
                local tMap = repliesByThread[oldest.threadId]
                if tMap then
                    tMap[oldest.msgId] = nil
                    if next(tMap) == nil then
                        repliesByThread[oldest.threadId] = nil
                    end
                end
            else
                local tMap = spellLinksByThread[oldest.threadId]
                if tMap then
                    tMap[oldest.msgId] = nil
                    if next(tMap) == nil then
                        spellLinksByThread[oldest.threadId] = nil
                    end
                end
            end
        end
    end
end

---@param str string
---@return string
local function hashTextHex(str)
    local h = 5381
    for i = 1, #str do
        h = (h * 33 + string.byte(str, i)) % 2147483647
    end
    return string.format("%08x", h)
end

---@param rawText? string
---@return string
local function normalizeTextForHash(rawText)
    if type(rawText) ~= "string" then
        return ""
    end
    local stripped = Util.StripChatFormatting(rawText:gsub("^%[To [^%]]+%]%s*", ""))
    local trimmed = Util.Trim(stripped):gsub("%s+", " ")
    return trimmed
end

---Returns the local player's lowercased BattleTag when available via `BNGetInfo()`.
---@return string?
function Interactions.GetSelfBNetKey()
    if BNGetInfo then
        local ok, _, battleTag = pcall(BNGetInfo)
        if ok and not Util.HasSecret(battleTag) and type(battleTag) == "string" and battleTag ~= "" then
            return battleTag:lower()
        end
    end
    return nil
end

---@param senderKey? string
---@param isBNet? boolean
---@return string
local function normalizeSenderSlug(senderKey, isBNet)
    if isBNet then
        if type(senderKey) == "string" and senderKey ~= "" then
            local clean = senderKey:lower():gsub("^bnet:", ""):gsub("[:|%s]+", "")
            if clean ~= "" then
                return "bn-" .. clean:sub(1, 24)
            end
        end
        return "bnet"
    end
    if type(senderKey) ~= "string" or senderKey == "" then
        return "unknown"
    end
    local short = Util.StripRealm(senderKey):lower()
    short = short:gsub("[:|%s]+", "")
    if short == "" then
        return "unknown"
    end
    return short:sub(1, 24)
end

---Computes a deterministic, compact fingerprint for a message at a specific 15-second bucket.
---@param senderKey? string
---@param timestamp? integer
---@param rawText? string
---@param opts? { isBNet?: boolean, bucketOffset?: integer }
---@return string?
function Interactions.ComputeMessageId(senderKey, timestamp, rawText, opts)
    local normText = normalizeTextForHash(rawText)
    if normText == "" then
        return nil
    end
    local isBNet = (opts and opts.isBNet) and true or false
    local slug = normalizeSenderSlug(senderKey, isBNet)
    local ts = (type(timestamp) == "number" and timestamp > 0) and timestamp or 0
    local bucket = math.floor(ts / Interactions.BUCKET_SECONDS) + ((opts and opts.bucketOffset) or 0)
    if bucket < 0 then
        bucket = 0
    end
    return slug .. ":" .. tostring(bucket) .. ":" .. hashTextHex(normText)
end

---Returns candidate fingerprints covering +/- 1 time bucket (30s total skew tolerance).
---@param senderKey? string
---@param timestamp? integer
---@param rawText? string
---@param opts? { isBNet?: boolean }
---@return string[]
function Interactions.GetCandidateMessageIds(senderKey, timestamp, rawText, opts)
    local isBNet = (opts and opts.isBNet) and true or false
    local primary = Interactions.ComputeMessageId(senderKey, timestamp, rawText, { isBNet = isBNet, bucketOffset = 0 })
    if not primary then
        return {}
    end
    ---@type string[]
    local out = { primary }
    local seen = { [primary] = true }
    local prev = Interactions.ComputeMessageId(senderKey, timestamp, rawText, { isBNet = isBNet, bucketOffset = -1 })
    if prev and not seen[prev] then
        seen[prev] = true
        table.insert(out, prev)
    end
    local nextId = Interactions.ComputeMessageId(senderKey, timestamp, rawText, { isBNet = isBNet, bucketOffset = 1 })
    if nextId and not seen[nextId] then
        seen[nextId] = true
        table.insert(out, nextId)
    end
    return out
end

---@param text? string
---@param maxLen integer
---@return string
local function sanitizeWireField(text, maxLen)
    if type(text) ~= "string" then
        return ""
    end
    local clean = Util.StripChatFormatting(text)
    clean = clean:gsub("[|\r\n\t]+", " ")
    clean = Util.Trim(clean:gsub("%s+", " "))
    if #clean > maxLen then
        clean = clean:sub(1, maxLen - 3) .. "..."
    end
    return clean
end

---@return string lookupKey, string displayName
local function getSelfActor()
    local selfFull = Util.GetSelfIdentity and Util.GetSelfIdentity() or nil
    if type(selfFull) == "string" and selfFull ~= "" then
        local normKey, shortName = Util.NormalizePlayer(selfFull)
        return normKey:lower(), shortName
    end
    return "self", "You"
end

---Resolves the addon comm channel & target for an outgoing reaction or reply on `threadId`.
---@param threadId? string
---@param opts? { allChatTarget?: { chatType?: string } }
---@return "WHISPER"|"PARTY"|"RAID"|"INSTANCE_CHAT"|"GUILD"|"OFFICER"|"BNET"|nil channel, string|integer|nil target
function Interactions.ResolveOutgoingTarget(threadId, opts)
    return Comm.ResolveThreadOutgoingTarget(threadId, opts)
end

---Returns true when `threadId` supports out-of-band Squawker reactions and inline replies.
---@param threadId? string
---@param opts? { allChatTarget?: { chatType?: string } }
---@return boolean
function Interactions.SupportsThread(threadId, opts)
    local chan = Interactions.ResolveOutgoingTarget(threadId, opts)
    return chan ~= nil
end

---@param threadId string
---@param msgId string
---@param reactionId string
---@param op "+"|"-"
---@param actorLookup string
---@param actorName string
---@param isSelf boolean
---@return boolean changed
local function applyReaction(threadId, msgId, reactionId, op, actorLookup, actorName, isSelf)
    if not Interactions.REACTION_BY_ID[reactionId] then
        return false
    end
    if op == "+" then
        local tMap = reactionsByThread[threadId]
        if not tMap then
            tMap = {}
            reactionsByThread[threadId] = tMap
        end
        local mMap = tMap[msgId]
        if not mMap then
            mMap = {}
            tMap[msgId] = mMap
            trackEntry("rxn", threadId, msgId)
        end
        local rMap = mMap[reactionId]
        if not rMap then
            rMap = {}
            mMap[reactionId] = rMap
        end
        local existed = (rMap[actorLookup] ~= nil)
        rMap[actorLookup] = {
            key = actorLookup,
            name = actorName,
            isSelf = isSelf,
        }
        return not existed
    elseif op == "-" then
        local tMap = reactionsByThread[threadId]
        local mMap = tMap and tMap[msgId] or nil
        local rMap = mMap and mMap[reactionId] or nil
        if not rMap or not rMap[actorLookup] then
            return false
        end
        rMap[actorLookup] = nil
        if next(rMap) == nil then
            mMap[reactionId] = nil
        end
        if next(mMap) == nil then
            tMap[msgId] = nil
        end
        if next(tMap) == nil then
            reactionsByThread[threadId] = nil
        end
        return true
    end
    return false
end

---Toggles the local player's reaction on a message and broadcasts the change over `ns.Comm`.
---Commits local state only after `Comm.Send` accepts the packet so local UI stays in sync with peers.
---@param threadId string
---@param msgId string
---@param reactionId string
---@param opts? { allChatTarget?: { chatType?: string }, candidateIds?: string[] }
---@return boolean added, boolean sent
function Interactions.ToggleReaction(threadId, msgId, reactionId, opts)
    if type(threadId) ~= "string" or threadId == "" or type(msgId) ~= "string" or msgId == "" then
        return false, false
    end
    if not Interactions.REACTION_BY_ID[reactionId] then
        return false, false
    end

    local channel, target = Interactions.ResolveOutgoingTarget(threadId, opts)
    if not channel or not (Comm and Comm.Send) then
        return false, false
    end

    local selfLookup, selfName = getSelfActor()

    -- Collect deduplicated candidate IDs (always including msgId)
    ---@type string[]
    local candidates = {}
    local seen = {}
    if opts and type(opts.candidateIds) == "table" then
        for i = 1, #opts.candidateIds do
            local cid = opts.candidateIds[i]
            if type(cid) == "string" and cid ~= "" and not seen[cid] then
                seen[cid] = true
                table.insert(candidates, cid)
            end
        end
    end
    if not seen[msgId] then
        table.insert(candidates, 1, msgId)
    end

    local tMap = reactionsByThread[threadId]

    -- Check self membership across ALL candidate IDs so an adjacent-bucket self-reaction
    -- is cleanly removed instead of adding a duplicate on another bucket.
    ---@type string[]
    local existingSelfIds = {}
    if tMap then
        for i = 1, #candidates do
            local cid = candidates[i]
            local mMap = tMap[cid]
            local rMap = mMap and mMap[reactionId] or nil
            if rMap and rMap[selfLookup] ~= nil then
                table.insert(existingSelfIds, cid)
            end
        end
    end

    if #existingSelfIds > 0 then
        local anySent = false
        local anyChanged = false
        for i = 1, #existingSelfIds do
            local cid = existingSelfIds[i]
            local payload = "-|" .. reactionId .. "|" .. cid
            if Comm.Send("RXN", payload, channel, target) then
                anySent = true
                if applyReaction(threadId, cid, reactionId, "-", selfLookup, selfName, true) then
                    anyChanged = true
                end
            end
        end
        if anyChanged then
            notifyListeners(threadId)
        end
        return false, anySent
    end

    -- Adding a reaction: if a peer already reacted under an adjacent candidate ID, reuse
    -- that exact ID so counts merge cleanly across clock skew.
    local effectiveMsgId = msgId
    if tMap then
        for i = 1, #candidates do
            local cid = candidates[i]
            if tMap[cid] then
                effectiveMsgId = cid
                break
            end
        end
    end

    local payload = "+|" .. reactionId .. "|" .. effectiveMsgId
    local sent = Comm.Send("RXN", payload, channel, target) and true or false
    if not sent then
        return false, false
    end
    applyReaction(threadId, effectiveMsgId, reactionId, "+", selfLookup, selfName, true)
    notifyListeners(threadId)
    return true, true
end

---@param merged table<string, table<string, SquawkerReactionActor>>
---@return SquawkerReactionSummary[]
local function buildReactionSummaries(merged)
    ---@type SquawkerReactionSummary[]
    local out = {}
    for i = 1, #Interactions.REACTIONS do
        local def = Interactions.REACTIONS[i]
        local actorsMap = merged[def.id]
        if actorsMap then
            ---@type string[]
            local names = {}
            local reactedBySelf = false
            for _, actor in pairs(actorsMap) do
                table.insert(names, actor.name or "Someone")
                if actor.isSelf then
                    reactedBySelf = true
                end
            end
            if #names > 0 then
                table.sort(names, function(a, b)
                    return a:lower() < b:lower()
                end)
                table.insert(out, {
                    id = def.id,
                    label = def.label,
                    icon = def.icon,
                    count = #names,
                    reactedBySelf = reactedBySelf,
                    actors = names,
                })
            end
        end
    end
    return out
end

---Returns aggregated reactions for a specific deterministic message ID (e.g. Ding milestone cards).
---@param threadId string
---@param msgId string
---@param includeGratzStarter? boolean
---@return SquawkerReactionSummary[]
function Interactions.GetReactionsForId(threadId, msgId, includeGratzStarter)
    ---@type table<string, table<string, SquawkerReactionActor>>
    local merged = {}
    if type(threadId) == "string" and threadId ~= "" and type(msgId) == "string" and msgId ~= "" then
        local tMap = reactionsByThread[threadId]
        local mMap = tMap and tMap[msgId] or nil
        if mMap then
            for reactionId, rMap in pairs(mMap) do
                if Interactions.REACTION_BY_ID[reactionId] then
                    merged[reactionId] = rMap
                end
            end
        end
    end

    local out = buildReactionSummaries(merged)
    local isDingId = (type(msgId) == "string" and msgId:sub(1, 5) == "ding:")
    if includeGratzStarter or isDingId then
        local gratzDef = Interactions.REACTION_BY_ID["gratz"]
        if gratzDef then
            local foundGratz = nil
            for i = 1, #out do
                if out[i].id == "gratz" then
                    foundGratz = out[i]
                    break
                end
            end
            if foundGratz then
                foundGratz.displayText = "Gratz " .. tostring(foundGratz.count)
            elseif includeGratzStarter then
                table.insert(out, 1, {
                    id = gratzDef.id,
                    label = gratzDef.label,
                    icon = gratzDef.icon,
                    count = 0,
                    displayText = "Gratz",
                    hintText = "Click to congratulate!",
                    reactedBySelf = false,
                    actors = {},
                })
            end
        end
    end
    return out
end

---Returns aggregated reaction pills for a message (checking +/- 1 bucket for clock skew).
---@param threadId? string
---@param senderKey? string
---@param timestamp? integer
---@param rawText? string
---@param opts? { isBNet?: boolean, candidates?: string[] }
---@return SquawkerReactionSummary[] summaries, string? canonicalMsgId
function Interactions.GetReactionsForMessage(threadId, senderKey, timestamp, rawText, opts)
    if type(threadId) ~= "string" or threadId == "" then
        return {}, nil
    end
    local candidates = (opts and type(opts.candidates) == "table")
        and opts.candidates
        or Interactions.GetCandidateMessageIds(senderKey, timestamp, rawText, opts)
    if #candidates == 0 then
        return {}, nil
    end
    local tMap = reactionsByThread[threadId]
    if not tMap then
        return {}, candidates[1]
    end

    local matchedId = candidates[1]
    ---@type table<string, table<string, SquawkerReactionActor>>
    local merged = {}
    local foundAny = false
    for i = 1, #candidates do
        local cid = candidates[i]
        local mMap = tMap[cid]
        if mMap then
            if not foundAny then
                matchedId = cid
                foundAny = true
            end
            for reactionId, rMap in pairs(mMap) do
                if Interactions.REACTION_BY_ID[reactionId] then
                    local bucket = merged[reactionId]
                    if not bucket then
                        bucket = {}
                        merged[reactionId] = bucket
                    end
                    for actorKey, actor in pairs(rMap) do
                        bucket[actorKey] = actor
                    end
                end
            end
        end
    end

    if not foundAny then
        return {}, matchedId
    end

    return buildReactionSummaries(merged), matchedId
end

---@param threadId string
---@param replyMsgId string
---@param ref SquawkerReplyRef
local function storeReplyRef(threadId, replyMsgId, ref)
    local tMap = repliesByThread[threadId]
    if not tMap then
        tMap = {}
        repliesByThread[threadId] = tMap
    end
    local isNew = (tMap[replyMsgId] == nil)
    tMap[replyMsgId] = ref
    if isNew then
        trackEntry("rpl", threadId, replyMsgId)
    end
end

---Records and broadcasts an out-of-band inline reply link for a chat message just sent.
---@param threadId string
---@param sentText string
---@param targetRef SquawkerReplyTarget
---@param opts? { timestamp?: integer, allChatTarget?: { chatType?: string }, chatType?: string }
---@return boolean sent, string? replyMsgId
function Interactions.SendReplyLink(threadId, sentText, targetRef, opts)
    if type(threadId) ~= "string" or threadId == "" or type(sentText) ~= "string" or type(targetRef) ~= "table" then
        return false, nil
    end
    local kind = Comm.ParseThreadId(threadId)
    local isBNet = (kind == "bnet")
    local selfSenderKey = isBNet
        and Interactions.GetSelfBNetKey()
        or (Util.GetSelfIdentity and Util.GetSelfIdentity() or "You")
    local ts = (opts and type(opts.timestamp) == "number") and opts.timestamp or (time and time() or 0)
    local replyMsgId = Interactions.ComputeMessageId(selfSenderKey, ts, sentText, { isBNet = isBNet })
    if not replyMsgId then
        return false, nil
    end

    local targetMsgId = sanitizeWireField(targetRef.msgId or "", 64)
    local targetSender = sanitizeWireField(targetRef.senderName or "Someone", Interactions.MAX_REPLY_SENDER_LEN)
    local targetSnippet = sanitizeWireField(targetRef.snippet or "", Interactions.MAX_REPLY_SNIPPET_LEN)
    if targetSender == "" then
        targetSender = "Someone"
    end

    storeReplyRef(threadId, replyMsgId, {
        targetMsgId = targetMsgId,
        targetSender = targetSender,
        targetSnippet = targetSnippet,
    })
    notifyListeners(threadId)

    local channel, target = Interactions.ResolveOutgoingTarget(threadId, opts)
    local sent = false
    if channel and Comm and Comm.Send then
        local payload = replyMsgId .. "|" .. targetMsgId .. "|" .. targetSender .. "|" .. targetSnippet
        sent = Comm.Send("RPL", payload, channel, target) and true or false
    end
    return sent, replyMsgId
end

---Looks up inline reply metadata for a rendered message (checking +/- 1 bucket for clock skew).
---@param threadId? string
---@param senderKey? string
---@param timestamp? integer
---@param rawText? string
---@param opts? { isBNet?: boolean, candidates?: string[] }
---@return SquawkerReplyRef?
function Interactions.GetReplyForMessage(threadId, senderKey, timestamp, rawText, opts)
    if type(threadId) ~= "string" or threadId == "" then
        return nil
    end
    local tMap = repliesByThread[threadId]
    if not tMap then
        return nil
    end
    local candidates = (opts and type(opts.candidates) == "table")
        and opts.candidates
        or Interactions.GetCandidateMessageIds(senderKey, timestamp, rawText, opts)
    for i = 1, #candidates do
        local ref = tMap[candidates[i]]
        if ref then
            return ref
        end
    end
    return nil
end

---@param payload string
---@param sender SquawkerCommSender
---@param channel string
local function onIncomingReaction(payload, sender, channel)
    if type(payload) ~= "string" or payload == "" then
        return
    end
    local op, reactionId, msgId = payload:match("^([+-])|([^|]+)|(.+)$")
    if not op or not reactionId or not msgId or msgId == "" then
        return
    end
    if not Interactions.REACTION_BY_ID[reactionId] then
        return
    end
    local threadId = Comm.ResolveIncomingThreadId(channel, sender)
    if not threadId then
        return
    end
    local actorLookup, actorName = Comm.ResolveSenderDisplay(sender)
    if applyReaction(threadId, msgId, reactionId, op, actorLookup, actorName, false) then
        notifyListeners(threadId)
    end
end

---@param payload string
---@param sender SquawkerCommSender
---@param channel string
local function onIncomingReply(payload, sender, channel)
    if type(payload) ~= "string" or payload == "" then
        return
    end
    local replyMsgId, targetMsgId, targetSender, targetSnippet = payload:match("^([^|]+)|([^|]*)|([^|]+)|(.*)$")
    if not replyMsgId or replyMsgId == "" or not targetSender or targetSender == "" then
        return
    end
    local threadId = Comm.ResolveIncomingThreadId(channel, sender)
    if not threadId then
        return
    end
    -- Authenticate that the reply's fingerprint author matches the authenticated addon-message sender
    local authorSlug = replyMsgId:match("^([^:]+):")
    if not authorSlug or authorSlug == "" then
        return
    end
    if sender.isBNet then
        local expectedSlug = normalizeSenderSlug(sender.bnetKey, true)
        if authorSlug ~= expectedSlug and authorSlug ~= "bnet" then
            return
        end
    else
        local expectedSlug = normalizeSenderSlug(sender.key, false)
        if authorSlug ~= expectedSlug then
            return
        end
    end
    storeReplyRef(threadId, replyMsgId, {
        targetMsgId = targetMsgId or "",
        targetSender = sanitizeWireField(targetSender, Interactions.MAX_REPLY_SENDER_LEN),
        targetSnippet = sanitizeWireField(targetSnippet or "", Interactions.MAX_REPLY_SNIPPET_LEN),
    })
    notifyListeners(threadId)
end

---@param threadId string
---@param msgId string
---@param links SquawkerSpellLinkRef[]
local function storeSpellLinks(threadId, msgId, links)
    local tMap = spellLinksByThread[threadId]
    if not tMap then
        tMap = {}
        spellLinksByThread[threadId] = tMap
    end
    local isNew = (tMap[msgId] == nil)
    tMap[msgId] = links
    if isNew then
        trackEntry("spl", threadId, msgId)
    end
end

---Extracts spell hyperlinks (`|Hspell:<id>...|h[<label>]|h`) from outgoing chat text.
---@param rawText? string
---@return SquawkerSpellLinkRef[]
function Interactions.ExtractSpellLinks(rawText)
    ---@type SquawkerSpellLinkRef[]
    local out = {}
    if type(rawText) ~= "string" or rawText == "" or not rawText:find("|Hspell:", 1, true) then
        return out
    end
    local seen = {}
    for idStr, label in rawText:gmatch("|Hspell:(%d+)[^|]*|h%[(.-)%]|h") do
        local spellID = tonumber(idStr)
        local cleanLabel = sanitizeWireField(label, MAX_SPELL_LABEL_LEN)
        if spellID and spellID > 0 and cleanLabel ~= "" then
            spellID = math.floor(spellID)
            local key = tostring(spellID) .. ":" .. cleanLabel
            if not seen[key] then
                seen[key] = true
                table.insert(out, { spellID = spellID, label = cleanLabel })
                if #out >= MAX_SPELL_LINKS_PER_MSG then
                    break
                end
            end
        end
    end
    return out
end

---Records and broadcasts out-of-band spell link metadata for a chat message just sent,
---so Squawker peers (and your own echo) still render clickable spell tooltips when WoW strips `|Hspell:` links.
---@param threadId string
---@param sentText string
---@param opts? { timestamp?: integer, allChatTarget?: { chatType?: string }, chatType?: string }
---@return boolean sent, string? msgId
function Interactions.SendSpellLinks(threadId, sentText, opts)
    if type(threadId) ~= "string" or threadId == "" or type(sentText) ~= "string" or sentText == "" then
        return false, nil
    end
    local links = Interactions.ExtractSpellLinks(sentText)
    if #links == 0 then
        return false, nil
    end

    local kind = Comm.ParseThreadId(threadId)
    local isBNet = (kind == "bnet")
    local selfSenderKey = isBNet
        and Interactions.GetSelfBNetKey()
        or (Util.GetSelfIdentity and Util.GetSelfIdentity() or "You")
    local ts = (opts and type(opts.timestamp) == "number") and opts.timestamp or (time and time() or 0)
    -- Strip brackets only from spell links (server preserves brackets on item/quest links).
    local echoedText = sentText:gsub("|Hspell:[^|]+|h%[(.-)%]|h", "%1")
    local msgId = Interactions.ComputeMessageId(selfSenderKey, ts, echoedText, { isBNet = isBNet })
    if not msgId then
        return false, nil
    end

    storeSpellLinks(threadId, msgId, links)
    notifyListeners(threadId)

    local channel, target = Interactions.ResolveOutgoingTarget(threadId, opts)
    local sent = false
    if channel and Comm and Comm.Send then
        local esc = Comm.EscapeWire
        local pairParts = {}
        for i = 1, #links do
            local l = links[i]
            table.insert(pairParts, tostring(l.spellID) .. "~" .. esc(l.label, "[%%|~;]"))
        end
        local payload = msgId .. "|" .. table.concat(pairParts, ";")
        sent = Comm.Send("SPL", payload, channel, target) and true or false
    end
    return sent, msgId
end

---Returns true when any out-of-band spell link metadata is stored for the given thread.
---@param threadId? string
---@return boolean
function Interactions.HasSpellLinksForThread(threadId)
    return (type(threadId) == "string" and threadId ~= "" and spellLinksByThread[threadId] ~= nil) and true or false
end

---Looks up out-of-band spell link metadata for a rendered message (checking +/- 1 bucket for clock skew).
---@param threadId? string
---@param senderKey? string
---@param timestamp? integer
---@param rawText? string
---@param opts? { isBNet?: boolean, candidates?: string[] }
---@return SquawkerSpellLinkRef[]?
function Interactions.GetSpellLinksForMessage(threadId, senderKey, timestamp, rawText, opts)
    if type(threadId) ~= "string" or threadId == "" or type(rawText) ~= "string" or rawText == "" then
        return nil
    end
    local tMap = spellLinksByThread[threadId]
    if not tMap then
        return nil
    end
    local candidates = (opts and type(opts.candidates) == "table")
        and opts.candidates
        or Interactions.GetCandidateMessageIds(senderKey, timestamp, rawText, opts)
    for i = 1, #candidates do
        local links = tMap[candidates[i]]
        if links then
            return links
        end
    end
    return nil
end

---@param text string
---@return string
local function escapeLuaPattern(text)
    return (text:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"))
end

---@param a SquawkerSpellLinkRef
---@param b SquawkerSpellLinkRef
---@return boolean
local function compareSpellLinksByLabelDesc(a, b)
    local la = (a and type(a.label) == "string") and #a.label or 0
    local lb = (b and type(b.label) == "string") and #b.label or 0
    return la > lb
end

---Re-injects clickable WoW spell hyperlinks into a formatted chat line when the server stripped them.
---@param formattedText string
---@param links? SquawkerSpellLinkRef[]
---@return string
function Interactions.ApplySpellLinksToText(formattedText, links)
    if type(formattedText) ~= "string" or formattedText == "" or type(links) ~= "table" or #links == 0 then
        return formattedText
    end
    if formattedText:find("|Hspell:", 1, true) then
        return formattedText
    end
    -- Process longer labels first so e.g. "Greater Heal" is linked before "Heal".
    local ordered = links
    if #links > 1 then
        ---@type SquawkerSpellLinkRef[]
        ordered = {}
        for i = 1, #links do
            ordered[i] = links[i]
        end
        table.sort(ordered, compareSpellLinksByLabelDesc)
    end
    -- Split around any existing hyperlinks so we never modify text inside another |H...|h link
    local result = formattedText
    for i = 1, #ordered do
        local l = ordered[i]
        if l and type(l.spellID) == "number" and l.spellID > 0 and type(l.label) == "string" and l.label ~= "" then
            local pat = "(%[?)" .. escapeLuaPattern(l.label) .. "(%]?)"
            local replacementLink = string.format("|cff71d5ff|Hspell:%d|h[%s]|h|r", l.spellID, l.label)
            local function replaceMatch(openB, closeB)
                if openB == "[" and closeB == "]" then
                    return replacementLink
                end
                return openB .. replacementLink .. closeB
            end
            local out = {}
            local pos = 1
            local len = #result
            while pos <= len do
                local hStart = result:find("|H", pos, true)
                if not hStart then
                    table.insert(out, (result:sub(pos):gsub(pat, replaceMatch)))
                    break
                end
                if hStart > pos then
                    table.insert(out, (result:sub(pos, hStart - 1):gsub(pat, replaceMatch)))
                end
                local hEnd = result:find("|h", hStart + 2, true)
                local linkClose = hEnd and result:find("|h", hEnd + 2, true) or nil
                if linkClose then
                    table.insert(out, result:sub(hStart, linkClose + 1))
                    pos = linkClose + 2
                else
                    table.insert(out, result:sub(hStart))
                    break
                end
            end
            result = table.concat(out)
        end
    end
    return result
end

---@param payload string
---@param sender SquawkerCommSender
---@param channel string
local function onIncomingSpellLinks(payload, sender, channel)
    if type(payload) ~= "string" or payload == "" then
        return
    end
    local msgId, rest = payload:match("^([^|]+)|(.+)$")
    if not msgId or msgId == "" or not rest or rest == "" then
        return
    end
    local threadId = Comm.ResolveIncomingThreadId(channel, sender)
    if not threadId then
        return
    end
    local authorSlug = msgId:match("^([^:]+):")
    if not authorSlug or authorSlug == "" then
        return
    end
    if sender.isBNet then
        local expectedSlug = normalizeSenderSlug(sender.bnetKey, true)
        if authorSlug ~= expectedSlug and authorSlug ~= "bnet" then
            return
        end
    else
        local expectedSlug = normalizeSenderSlug(sender.key, false)
        if authorSlug ~= expectedSlug then
            return
        end
    end

    local split = Comm and Comm.SplitPlain
    local unesc = Comm and Comm.UnescapeWire
    if not split or not unesc then
        return
    end
    local parts = split(rest, ";")
    ---@type SquawkerSpellLinkRef[]
    local links = {}
    for i = 1, math.min(#parts, MAX_SPELL_LINKS_PER_MSG) do
        local idStr, escLabel = parts[i]:match("^(%d+)~(.+)$")
        local spellID = idStr and tonumber(idStr) or nil
        local label = escLabel and sanitizeWireField(unesc(escLabel), MAX_SPELL_LABEL_LEN) or ""
        if spellID and spellID > 0 and label ~= "" then
            table.insert(links, { spellID = math.floor(spellID), label = label })
        end
    end
    if #links == 0 then
        return
    end
    storeSpellLinks(threadId, msgId, links)
    notifyListeners(threadId)
end

if Comm and Comm.RegisterHandler then
    Comm.RegisterHandler("RXN", onIncomingReaction)
    Comm.RegisterHandler("RPL", onIncomingReply)
    Comm.RegisterHandler("SPL", onIncomingSpellLinks)
end

---Resets session reaction and reply state (intended for unit tests).
function Interactions.ResetState()
    reactionsByThread = {}
    repliesByThread = {}
    spellLinksByThread = {}
    trackedOrder = {}
    trackedSet = {}
end
