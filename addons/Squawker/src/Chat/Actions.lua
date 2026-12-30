---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store
local Safe = POBCore.Safe

---@type SquawkerActions
local Actions = ns.Actions or {}
ns.Actions = Actions

---@param lineID? integer
---@return boolean
local function isReportableChatLine(lineID)
    if type(lineID) ~= "number" or lineID <= 0 then
        return false
    end
    if C_ChatInfo and C_ChatInfo.IsValidChatLine then
        return C_ChatInfo.IsValidChatLine(lineID) and true or false
    end
    return true
end

---@class SquawkerSendTarget
---@field label string
---@field chatType string
---@field target? string|integer
---@field colorHex string

---@param channelName string
---@return integer?
local function findJoinedChannelIndex(channelName)
    if not GetChannelList then
        return nil
    end
    local needle = channelName:lower()
    local list = { GetChannelList() }
    for i = 1, #list, 3 do
        local idx = list[i]
        local rawName = list[i + 1]
        local disabled = list[i + 2]
        if type(idx) == "number" and type(rawName) == "string" and not disabled then
            local norm = Util.NormalizeChannelName(rawName, rawName):lower()
            if norm == needle or rawName:lower() == needle then
                return idx
            end
        end
    end
    return nil
end

---@param channelName string
---@return SquawkerJoinedChannelInfo?
function Actions.GetJoinedChannelInfo(channelName)
    if not GetChannelList or type(channelName) ~= "string" or channelName == "" then
        return nil
    end
    local needle = channelName:lower()
    local list = { GetChannelList() }
    for i = 1, #list, 3 do
        local idx = list[i]
        local rawName = list[i + 1]
        local disabled = list[i + 2]
        if type(idx) == "number" and type(rawName) == "string" and not disabled then
            local norm, zone, shard = Util.ParseChannelInfo(rawName, rawName)
            if norm:lower() == needle or rawName:lower() == needle then
                return {
                    index = idx,
                    rawName = rawName,
                    zone = zone,
                    shard = shard,
                }
            end
        end
    end
    return nil
end

---@return SquawkerSendTarget[]
function Actions.GetAvailableSendTargets()
    ---@type SquawkerSendTarget[]
    local targets = {
        { label = "Say", chatType = "SAY", colorHex = Util.GetChannelColor("Say") },
        { label = "Yell", chatType = "YELL", colorHex = Util.GetChannelColor("Yell") },
    }

    local _, instanceCat = Util.GetPartyCategories()
    if IsInGroup and IsInGroup(instanceCat) then
        table.insert(targets, { label = "Instance", chatType = "INSTANCE_CHAT", colorHex = Util.GetChannelColor("Instance") })
    end
    if IsInRaid and IsInRaid() then
        table.insert(targets, { label = "Raid", chatType = "RAID", colorHex = Util.GetChannelColor("Raid") })
        if Actions.CanSendRaidWarning() then
            table.insert(targets, { label = "Raid Warning", chatType = "RAID_WARNING", colorHex = Util.GetChannelColor("RaidWarning") })
        end
    elseif IsInGroup and IsInGroup() then
        table.insert(targets, { label = "Party", chatType = "PARTY", colorHex = Util.GetChannelColor("Party") })
    end
    if IsInGuild and IsInGuild() then
        table.insert(targets, { label = "Guild", chatType = "GUILD", colorHex = Util.GetChannelColor("Guild") })
        if Actions.CanSpeakInOfficerChat and Actions.CanSpeakInOfficerChat() then
            table.insert(targets, { label = "Officer", chatType = "OFFICER", colorHex = Util.GetChannelColor("Officer") })
        end
    end

    if GetChannelList then
        local seen = {}
        local list = { GetChannelList() }
        for i = 1, #list, 3 do
            local idx = list[i]
            local rawName = list[i + 1]
            local disabled = list[i + 2]
            if type(idx) == "number" and type(rawName) == "string" and not disabled then
                local norm = Util.NormalizeChannelName(rawName, rawName)
                if not seen[norm] and not Util.IsHiddenAddonChannel(norm) then
                    seen[norm] = true
                    table.insert(targets, {
                        label = norm,
                        chatType = "CHANNEL",
                        target = norm,
                        colorHex = Util.GetChannelColor(norm),
                    })
                end
            end
        end
    end

    return targets
end

---@return string? name, integer? id
function Actions.GetDefaultLanguage()
    local ok, name, id = Safe.TryCall(GetDefaultLanguage)
    if not ok then
        return nil, nil
    end
    local cleanName = (type(name) == "string" and name ~= "") and name or nil
    local cleanId = (type(id) == "number" and id > 0) and id or nil
    return cleanName, cleanId
end

---@return SquawkerSpokenLanguage[]
function Actions.GetKnownLanguages()
    local defaultName, defaultId = Actions.GetDefaultLanguage()
    ---@type SquawkerSpokenLanguage[]
    local langs = {}
    local seen = {}

    local function addLang(name, id)
        if Util.HasSecret(name, id) or type(name) ~= "string" or name == "" then
            return
        end
        local cleanId = (type(id) == "number" and id > 0) and id or nil
        local key = cleanId and ("id:" .. cleanId) or ("name:" .. name:lower())
        if seen[key] then
            return
        end
        seen[key] = true
        local isDef = false
        if defaultId and cleanId then
            isDef = (cleanId == defaultId)
        elseif defaultName then
            isDef = (name:lower() == defaultName:lower())
        end
        table.insert(langs, {
            name = name,
            id = cleanId,
            isDefault = isDef,
        })
    end

    if GetLanguageByIndex then
        local n = Safe.TryNumber(GetNumLanguages)
        if n and n > 0 then
            for i = 1, n do
                local okL, name, id = Safe.TryCall(GetLanguageByIndex, i)
                if okL then
                    addLang(name, id)
                end
            end
        end
    end

    if #langs == 0 and defaultName then
        addLang(defaultName, defaultId)
    end
    return langs
end

---@param languageID? integer
---@param languageName? string
---@return boolean
function Actions.IsDefaultLanguage(languageID, languageName)
    local defaultName, defaultId = Actions.GetDefaultLanguage()
    if type(languageID) == "number" and languageID > 0 and defaultId then
        return languageID == defaultId
    end
    if type(languageName) == "string" and languageName ~= "" and defaultName then
        return languageName:lower() == defaultName:lower()
    end
    return false
end

---@param languageID? integer
---@param languageName? string
---@return boolean
function Actions.CanUnderstandLanguage(languageID, languageName)
    if Actions.IsDefaultLanguage(languageID, languageName) then
        return true
    end
    if type(languageID) == "number" and languageID > 0 and C_ChatInfo then
        local canSpeak = Safe.TryBool(C_ChatInfo.CanPlayerSpeakLanguage, languageID)
        if canSpeak ~= nil then
            return canSpeak
        end
    end
    local known = Actions.GetKnownLanguages()
    local needle = (type(languageName) == "string" and languageName ~= "") and languageName:lower() or nil
    for i = 1, #known do
        local l = known[i]
        if type(languageID) == "number" and languageID > 0 and l.id == languageID then
            return true
        end
        if needle and l.name and l.name:lower() == needle then
            return true
        end
    end
    return false
end

local PACED_CHAT_TYPES = {
    GUILD = true,
    OFFICER = true,
    PARTY = true,
    RAID = true,
    RAID_WARNING = true,
    INSTANCE_CHAT = true,
    WHISPER = true,
}
local CHUNK_PACE_SECONDS = 0.35

---@class SquawkerDeferredBatch
---@field threadId? string
---@field composeThreadId? string
---@field prefix? string

---@class SquawkerPacedEntry
---@field text string
---@field sendFn fun(chunkText: string): boolean
---@field batch SquawkerDeferredBatch

---@class SquawkerPacedQueue
---@field entries SquawkerPacedEntry[]
---@field timerActive boolean

---@type table<string, SquawkerPacedQueue>
local pacedQueues = {}

---@type SquawkerDeferredBatch?
local lastDeferredBatch = nil

---@param batch SquawkerDeferredBatch
---@param failedChunks string[]
local function notifyDeferredFailure(batch, failedChunks)
    if #failedChunks == 0 then
        return
    end
    Util.Print("Could not send deferred message part(s); remaining text was kept in the input box.")
    if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.HandleDeferredSendFailure then
        ns.UI.ChatWindow.HandleDeferredSendFailure(batch.threadId, failedChunks, batch.prefix, batch.composeThreadId)
    end
end

---@param destKey string
local function scheduleQueueDrain(destKey)
    local q = pacedQueues[destKey]
    if not q or q.timerActive or #q.entries == 0 then
        return
    end
    if not (C_Timer and C_Timer.After) then
        return
    end
    q.timerActive = true
    C_Timer.After(CHUNK_PACE_SECONDS, function()
        local cur = pacedQueues[destKey]
        if not cur then
            return
        end
        cur.timerActive = false
        local item = table.remove(cur.entries, 1)
        if not item then
            pacedQueues[destKey] = nil
            return
        end

        local inLockdown = (C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()) and true or false
        local sentOk = false
        if not inLockdown then
            sentOk = item.sendFn(item.text) and true or false
        end

        if not sentOk then
            ---@type SquawkerDeferredBatch[]
            local batchOrder = { item.batch }
            ---@type table<SquawkerDeferredBatch, string[]>
            local failedByBatch = { [item.batch] = { item.text } }

            if inLockdown then
                while #cur.entries > 0 do
                    local nextItem = table.remove(cur.entries, 1)
                    if not failedByBatch[nextItem.batch] then
                        failedByBatch[nextItem.batch] = {}
                        table.insert(batchOrder, nextItem.batch)
                    end
                    table.insert(failedByBatch[nextItem.batch], nextItem.text)
                end
            else
                local i = 1
                while i <= #cur.entries do
                    if cur.entries[i].batch == item.batch then
                        local sameItem = table.remove(cur.entries, i)
                        table.insert(failedByBatch[item.batch], sameItem.text)
                    else
                        i = i + 1
                    end
                end
            end

            for bi = 1, #batchOrder do
                local b = batchOrder[bi]
                notifyDeferredFailure(b, failedByBatch[b])
            end
        end

        if #cur.entries > 0 then
            scheduleQueueDrain(destKey)
        else
            pacedQueues[destKey] = nil
        end
    end)
end

---@param destKey string
---@return boolean
function Actions.HasPendingPacedSend(destKey)
    local q = pacedQueues[destKey]
    return q ~= nil and #q.entries > 0
end

---@param destKey string
---@param chunks string[]
---@param startIndex integer
---@param sendFn fun(chunkText: string): boolean
function Actions.EnqueuePacedChunks(destKey, chunks, startIndex, sendFn)
    local q = pacedQueues[destKey]
    if not q then
        q = { entries = {}, timerActive = false }
        pacedQueues[destKey] = q
    end
    ---@type SquawkerDeferredBatch
    local batch = { threadId = nil, composeThreadId = nil, prefix = nil }
    lastDeferredBatch = batch
    for i = startIndex, #chunks do
        table.insert(q.entries, {
            text = chunks[i],
            sendFn = sendFn,
            batch = batch,
        })
    end
    scheduleQueueDrain(destKey)
end

---@param threadId? string
---@param prefix? string
---@param composeThreadId? string
function Actions.BindDeferredSendContext(threadId, prefix, composeThreadId)
    if lastDeferredBatch then
        lastDeferredBatch.threadId = threadId
        lastDeferredBatch.composeThreadId = composeThreadId
        lastDeferredBatch.prefix = prefix
        lastDeferredBatch = nil
    end
end

---@param message string
---@param chatType string
---@param target? string|integer
---@param languageID? integer
---@param allowLeadingSlash? boolean
---@return boolean sent, string? unsentRemainder
function Actions.SendChat(message, chatType, target, languageID, allowLeadingSlash)
    lastDeferredBatch = nil
    local trimmed = Util.Trim(message)
    if trimmed == "" then
        return false
    end

    if not allowLeadingSlash and trimmed:sub(1, 1) == "/" then
        Util.Print("Slash commands must be entered in WoW's default chat box.")
        return false
    end

    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        Util.Print("Chat messaging is currently restricted during this encounter.")
        return false
    end

    local resolvedTarget = target
    if chatType == "CHANNEL" and type(target) == "string" then
        local idx = findJoinedChannelIndex(target)
        if not idx then
            Util.Print("You are not currently in channel '" .. target .. "'.")
            return false
        end
        resolvedTarget = tostring(idx)
    end

    local langArg = nil
    if (chatType == "SAY" or chatType == "YELL") and type(languageID) == "number" and languageID > 0 then
        langArg = languageID
    end

    local expanded = Util.ExpandChatTokens and Util.ExpandChatTokens(trimmed) or trimmed

    if C_ChatInfo and C_ChatInfo.SendChatMessage then
        local targetStr = resolvedTarget and tostring(resolvedTarget) or nil
        local destKey = chatType .. ":" .. (targetStr or "")
        local chunks = (#expanded > 255 and Util.SplitChatMessage) and Util.SplitChatMessage(expanded, 255) or { expanded }
        local function sendOne(chunkText)
            if not (C_ChatInfo and C_ChatInfo.SendChatMessage) then
                return false
            end
            local ok = pcall(C_ChatInfo.SendChatMessage, chunkText, chatType, langArg, targetStr)
            return ok and true or false
        end

        -- Serialize behind any already-queued paced chunks for this destination
        if PACED_CHAT_TYPES[chatType] and Actions.HasPendingPacedSend(destKey) and C_Timer and C_Timer.After then
            Actions.EnqueuePacedChunks(destKey, chunks, 1, sendOne)
            return true
        end

        if #chunks == 1 then
            return sendOne(chunks[1])
        end

        local canPace = (#chunks >= 3) and (PACED_CHAT_TYPES[chatType] == true) and (C_Timer ~= nil and C_Timer.After ~= nil)
        local syncLimit = canPace and 2 or #chunks
        local sentCount = 0
        for i = 1, syncLimit do
            if sendOne(chunks[i]) then
                sentCount = sentCount + 1
            else
                break
            end
        end
        if sentCount < syncLimit then
            if sentCount > 0 then
                local remainderParts = {}
                for i = sentCount + 1, #chunks do
                    table.insert(remainderParts, chunks[i])
                end
                Util.Print(string.format("Only sent %d of %d message parts; the remaining text was kept in the input box.", sentCount, #chunks))
                return true, table.concat(remainderParts, " ")
            end
            return false
        end
        if canPace then
            Actions.EnqueuePacedChunks(destKey, chunks, syncLimit + 1, sendOne)
            return true
        end
        return sentCount > 0
    end
    return false
end

local CHAT_SHORTHANDS = {
    s = "SAY",
    say = "SAY",
    y = "YELL",
    yell = "YELL",
    p = "PARTY",
    party = "PARTY",
    ra = "RAID",
    raid = "RAID",
    i = "INSTANCE_CHAT",
    instance = "INSTANCE_CHAT",
    bg = "INSTANCE_CHAT",
    g = "GUILD",
    guild = "GUILD",
    o = "OFFICER",
    officer = "OFFICER",
}

---@type table<string, string>?
local emoteCmdToToken = nil

---@param slashCmd string -- lowercase with leading "/", e.g. "/dance"
---@return string?
local function resolveEmoteToken(slashCmd)
    local upper = slashCmd:upper()
    local hashEmotes = _G["hash_EmoteTokenList"]
    if type(hashEmotes) == "table" then
        local token = hashEmotes[upper] or hashEmotes[slashCmd]
        if type(token) == "string" and token ~= "" then
            return token
        end
    end

    if not emoteCmdToToken then
        emoteCmdToToken = {}
        local maxIdx = tonumber(_G["MAXEMOTEINDEX"]) or 600
        for i = 1, maxIdx do
            local token = _G["EMOTE" .. i .. "_TOKEN"]
            if type(token) == "string" and token ~= "" then
                for j = 1, 6 do
                    local alias = _G["EMOTE" .. i .. "_CMD" .. j]
                    if type(alias) ~= "string" or alias == "" then
                        break
                    end
                    emoteCmdToToken[alias:lower()] = token
                end
            end
        end
    end
    return emoteCmdToToken[slashCmd]
end

---@param slashCmd string -- lowercase with leading "/", e.g. "/squawker"
---@return fun(msg: string, editBox?: any)?
local function resolveSlashHandler(slashCmd)
    local upper = slashCmd:upper()
    local hashSlash = _G["hash_SlashCmdList"]
    if type(hashSlash) == "table" then
        local fn = hashSlash[upper] or hashSlash[slashCmd]
        if type(fn) == "function" then
            return fn
        end
    end

    local list = _G["SlashCmdList"]
    if type(list) == "table" then
        for key, fn in pairs(list) do
            if type(key) == "string" and type(fn) == "function" then
                local i = 1
                while true do
                    local alias = _G["SLASH_" .. key .. i]
                    if type(alias) ~= "string" or alias == "" then
                        break
                    end
                    if alias:lower() == slashCmd then
                        return fn
                    end
                    i = i + 1
                end
            end
        end
    end
    return nil
end

---Returns true if `text` starts with a protected Blizzard SecureCmdList slash command
---(e.g. `/cast`, `/use`, `/target`, `/focus`, `/cancelaura`) that cannot be safely
---injected through Blizzard's chat EditBox from addon code.
---@param text string
---@return boolean isProtected, string? slashCmd
function Actions.IsProtectedSlashCommand(text)
    if type(text) ~= "string" then
        return false, nil
    end
    local rawCmd = Util.Trim(text):match("^/(%S+)")
    if not rawCmd then
        return false, nil
    end
    local slashCmd = "/" .. rawCmd:lower()
    local upper = slashCmd:upper()

    local hashSecure = _G["hash_SecureCmdList"]
    if type(hashSecure) == "table" and (type(hashSecure[upper]) == "function" or type(hashSecure[slashCmd]) == "function") then
        return true, slashCmd
    end

    local secureList = _G["SecureCmdList"]
    if type(secureList) == "table" then
        for key, fn in pairs(secureList) do
            if type(key) == "string" and type(fn) == "function" then
                local i = 1
                while true do
                    local alias = _G["SLASH_" .. key .. i]
                    if type(alias) ~= "string" or alias == "" then
                        break
                    end
                    if alias:lower() == slashCmd then
                        return true, slashCmd
                    end
                    i = i + 1
                end
            end
        end
    end

    return false, slashCmd
end

---Attempts to execute a safe, non-protected slash command natively from Squawker's
---compose input (called on Enter, which is a valid hardware event).
---Returns true if the command was handled natively, or false if it should be
---handed off to Blizzard's default chat EditBox (e.g. protected SecureCmdList commands).
---@param text string
---@return boolean handled
function Actions.ExecuteSlashCommand(text)
    if type(text) ~= "string" then
        return false
    end
    local trimmed = Util.Trim(text)
    if trimmed:sub(1, 1) ~= "/" then
        return false
    end

    local rawCmd, rest = trimmed:match("^/(%S+)%s*(.*)$")
    if not rawCmd then
        return false
    end
    local cmd = rawCmd:lower()
    local slashCmd = "/" .. cmd
    local args = Util.Trim(rest or "")

    -- 1. /roll [max] or /roll [min] [max]
    if cmd == "roll" or cmd == "random" or cmd == "rnd" or cmd == "rand" then
        if not RandomRoll then
            return false
        end
        local lo, hi = 1, 100
        local a, b = args:match("^(%d+)[%s%-]+(%d+)$")
        if a and b then
            lo = tonumber(a) or 1
            hi = tonumber(b) or 100
        else
            local single = args:match("^(%d+)$")
            if single then
                hi = tonumber(single) or 100
            end
        end
        pcall(RandomRoll, lo, hi)
        return true
    end

    -- 2. Custom emote (/me, /e, /em, /emote)
    if cmd == "me" or cmd == "e" or cmd == "em" or cmd == "emote" then
        if args == "" then
            return true
        end
        if not (C_ChatInfo and C_ChatInfo.SendChatMessage) then
            return false
        end
        local _, remainder = Actions.SendChat(args, "EMOTE", nil, nil, true)
        if type(remainder) == "string" and remainder ~= "" then
            return true, "/" .. cmd .. " " .. remainder
        end
        return true
    end

    -- 3. Chat channel shorthands (/s, /y, /p, /ra, /rw, /i, /bg, /g, /o, /w, /r, /1../9)
    ---@param prefix string
    ---@param rawArgs string
    ---@param chatType string
    ---@param target? string|integer
    ---@param remainder? string
    ---@return SquawkerSlashSendMeta
    local function buildSlashMeta(prefix, rawArgs, chatType, target, remainder)
        local expandedArgs = Util.ExpandChatTokens and Util.ExpandChatTokens(Util.Trim(rawArgs)) or Util.Trim(rawArgs)
        local threadId = nil
        local channelName = nil
        local homeCat, instCat = Util.GetPartyCategories()
        if chatType == "GUILD" then
            threadId = "channel:Guild"
            channelName = "Guild"
        elseif chatType == "OFFICER" then
            threadId = "channel:Officer"
            channelName = "Officer"
        elseif chatType == "SAY" or chatType == "YELL" then
            threadId = "channel:Local"
            channelName = (chatType == "YELL") and "Yell" or "Local"
        elseif chatType == "RAID_WARNING" then
            local ap = Store and Store.GetActiveParty and Store.GetActiveParty(homeCat) or nil
            threadId = ap and ("party:" .. ap.id) or nil
            channelName = "RaidWarning"
        elseif chatType == "PARTY" or chatType == "RAID" or chatType == "INSTANCE_CHAT" then
            local targetCat = (chatType == "INSTANCE_CHAT") and instCat or homeCat
            local ap = Store and Store.GetActiveParty and Store.GetActiveParty(targetCat) or nil
            threadId = ap and ("party:" .. ap.id) or nil
            channelName = (chatType == "RAID") and "Raid" or ((chatType == "INSTANCE_CHAT") and "Instance" or "Party")
        elseif chatType == "WHISPER" then
            local dmKey = nil
            if type(target) == "string" and target ~= "" then
                local normKey, shortTarget = Util.NormalizePlayer(target)
                local resolved = Store and Store.FindPlayerByName and Store.FindPlayerByName(normKey) or nil
                if not resolved and shortTarget and shortTarget ~= "" then
                    resolved = Store and Store.FindPlayerByName and Store.FindPlayerByName(shortTarget) or nil
                end
                dmKey = resolved or normKey
            end
            threadId = dmKey and ("dm:" .. dmKey) or nil
            channelName = "Whisper"
        elseif chatType == "BNET" then
            threadId = (type(target) == "string" and target ~= "") and ("bnet:" .. target) or nil
            channelName = "Whisper"
        elseif chatType == "CHANNEL" then
            local chanName = nil
            if type(target) == "number" and GetChannelName then
                local _, rawName = GetChannelName(target)
                if not Util.HasSecret(rawName) and type(rawName) == "string" and rawName ~= "" then
                    chanName = Util.ParseChannelInfo and Util.ParseChannelInfo(rawName, rawName) or rawName
                end
            elseif type(target) == "string" and target ~= "" then
                chanName = Util.ParseChannelInfo and Util.ParseChannelInfo(target, target) or target
            end
            if chanName then
                threadId = "channel:" .. chanName
                channelName = chanName
            end
        end
        return {
            text = expandedArgs,
            unsentBody = (type(remainder) == "string" and remainder ~= "") and remainder or nil,
            prefix = prefix,
            chatType = chatType,
            target = target,
            threadId = threadId,
            channelName = channelName,
        }
    end

    local function withSlashSend(prefix, rawArgs, chatType, target, ok, remainder)
        local meta = ok and buildSlashMeta(prefix, rawArgs, chatType, target, remainder) or nil
        if type(remainder) == "string" and remainder ~= "" then
            return true, prefix .. " " .. remainder, meta
        end
        return true, nil, meta
    end
    if cmd == "rw" and args ~= "" then
        local ok, rem = Actions.SendRaidWarning(args, true)
        return withSlashSend("/" .. cmd, args, "RAID_WARNING", nil, ok, rem)
    end
    if (cmd == "w" or cmd == "whisper" or cmd == "t" or cmd == "tell") and args ~= "" then
        local target, msg = args:match("^(%S+)%s+(.+)$")
        if target and msg then
            local ok, rem = Actions.SendChat(msg, "WHISPER", target, nil, true)
            return withSlashSend("/" .. cmd .. " " .. target, msg, "WHISPER", target, ok, rem)
        end
        return false
    end
    if (cmd == "r" or cmd == "reply") and args ~= "" then
        -- Prefer ChatWindow's tracked last-incoming DM (handles both character & Battle.net DMs)
        if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.ResolveReplyThreadId then
            local threadId = ns.UI.ChatWindow.ResolveReplyThreadId()
            if type(threadId) == "string" then
                local bnetKey = threadId:match("^bnet:(.+)$")
                if bnetKey and bnetKey ~= "" and Actions.SendBNetWhisper then
                    local thread = Store and Store.GetBNetThread and Store.GetBNetThread(bnetKey) or nil
                    local ok, rem = Actions.SendBNetWhisper(bnetKey, args, thread and thread.lastAccountID or nil, true)
                    return withSlashSend("/" .. cmd, args, "BNET", bnetKey, ok, rem)
                end
                local dmKey = threadId:match("^dm:(.+)$")
                if dmKey and dmKey ~= "" then
                    local ok, rem = Actions.SendChat(args, "WHISPER", dmKey, nil, true)
                    return withSlashSend("/" .. cmd, args, "WHISPER", dmKey, ok, rem)
                end
            end
        end
        if ChatEdit_GetLastTellTarget then
            local lastTell = ChatEdit_GetLastTellTarget()
            if not Util.HasSecret(lastTell) and type(lastTell) == "string" and lastTell ~= "" then
                local ok, rem = Actions.SendChat(args, "WHISPER", lastTell, nil, true)
                return withSlashSend("/" .. cmd, args, "WHISPER", lastTell, ok, rem)
            end
        end
        if Store and Store.GetDMThreads then
            local dms = Store.GetDMThreads()
            local best = nil
            if dms then
                for i = 1, #dms do
                    local dm = dms[i]
                    if not best or (dm.lastTime or 0) > (best.lastTime or 0) then
                        best = dm
                    end
                end
            end
            if best then
                if best.isBNet and Actions.SendBNetWhisper then
                    local bKey = best.bnetKey or best.playerKey
                    local ok, rem = Actions.SendBNetWhisper(bKey, args, best.bnetAccountID, true)
                    return withSlashSend("/" .. cmd, args, "BNET", bKey, ok, rem)
                else
                    local wTarget = best.playerKey or best.name
                    local ok, rem = Actions.SendChat(args, "WHISPER", wTarget, nil, true)
                    return withSlashSend("/" .. cmd, args, "WHISPER", wTarget, ok, rem)
                end
            end
        end
        Util.Print("No recent whisper to reply to.")
        return true
    end
    local chanNumStr = cmd:match("^(%d+)$")
    if chanNumStr and args ~= "" then
        local chanNum = tonumber(chanNumStr)
        if chanNum and chanNum >= 1 and chanNum <= 20 then
            local ok, rem = Actions.SendChat(args, "CHANNEL", chanNum, nil, true)
            return withSlashSend("/" .. cmd, args, "CHANNEL", chanNum, ok, rem)
        end
    end
    local shorthandType = CHAT_SHORTHANDS[cmd]
    if shorthandType and args ~= "" then
        local ok, rem = Actions.SendChat(args, shorthandType, nil, nil, true)
        return withSlashSend("/" .. cmd, args, shorthandType, nil, ok, rem)
    end

    -- 4. Safe utility commands (/reload, /rl, /played, /afk, /dnd, /join, /leave, /who, /inv)
    if (cmd == "inv" or cmd == "invite") and args ~= "" then
        if Actions.InvitePlayer then
            Actions.InvitePlayer(args)
            return true
        elseif C_PartyInfo and C_PartyInfo.InviteUnit then
            pcall(C_PartyInfo.InviteUnit, args)
            return true
        end
        return false
    end
    if cmd == "who" and args ~= "" then
        if C_FriendList and C_FriendList.SendWho then
            if C_FriendList.SetWhoToUi then
                pcall(C_FriendList.SetWhoToUi, false)
            end
            pcall(C_FriendList.SendWho, args)
            return true
        end
        return false
    end
    if (cmd == "join" or cmd == "j" or cmd == "channel" or cmd == "chan") and args ~= "" then
        local chanName, password = args:match("^(%S+)%s*(.*)$")
        if chanName and chanName ~= "" then
            return Actions.JoinChannel(chanName, password ~= "" and password or nil)
        end
        return false
    end
    if (cmd == "leave" or cmd == "chatleave" or cmd == "chatexit") and args ~= "" then
        return Actions.LeaveChannel(args)
    end
    if cmd == "afk" or cmd == "away" or cmd == "dnd" or cmd == "busy" then
        if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
            Util.Print("Chat messaging is currently restricted during this encounter.")
            return true
        end
        if C_ChatInfo and C_ChatInfo.SendChatMessage then
            local statusType = (cmd == "afk" or cmd == "away") and "AFK" or "DND"
            pcall(C_ChatInfo.SendChatMessage, args, statusType)
            return true
        end
        return false
    end
    if cmd == "reload" or cmd == "rl" then
        if C_UI and C_UI.Reload then
            C_UI.Reload()
            return true
        elseif ReloadUI then
            ReloadUI()
            return true
        end
        return false
    end
    if cmd == "played" and RequestTimePlayed then
        RequestTimePlayed()
        return true
    end

    -- 5. Built-in emotes (/dance, /wave, /cheer, etc.)
    local emoteToken = resolveEmoteToken(slashCmd)
    if emoteToken and DoEmote then
        pcall(DoEmote, emoteToken, args ~= "" and args or nil)
        return true
    end

    -- 6. Addon & non-protected SlashCmdList handlers (never touches SecureCmdList)
    local handler = resolveSlashHandler(slashCmd)
    if handler then
        local editBox = DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.editBox or nil
        local ok, err = pcall(handler, args, editBox)
        if not ok then
            local getErrHandler = _G["geterrorhandler"]
            local errHandler = (type(getErrHandler) == "function") and getErrHandler() or nil
            if type(errHandler) == "function" then
                pcall(errHandler, err)
            else
                Util.Print(string.format("Slash command %s failed: %s", slashCmd, tostring(err)))
            end
        end
        return true
    end

    return false
end

---@param playerKey string
---@param player? SquawkerPlayer
---@param text string
---@return boolean sent, string? unsentRemainder
function Actions.SendWhisper(playerKey, player, text)
    local recipient = Util.ResolveTargetName(playerKey, player)
    return Actions.SendChat(text, "WHISPER", recipient)
end

---@param text string
---@param category? integer
---@return boolean sent, string? unsentRemainder
function Actions.SendGroupChat(text, category)
    local homeCat, instanceCat = Util.GetPartyCategories()
    if category == instanceCat then
        if IsInGroup and IsInGroup(instanceCat) then
            return Actions.SendChat(text, "INSTANCE_CHAT")
        end
        Util.Print("You are no longer in an active instance group.")
        return false
    elseif category == homeCat then
        if IsInRaid and IsInRaid(homeCat) then
            return Actions.SendChat(text, "RAID")
        elseif IsInGroup and IsInGroup(homeCat) then
            return Actions.SendChat(text, "PARTY")
        end
        Util.Print("You are no longer in an active home group.")
        return false
    end
    if IsInGroup and IsInGroup(instanceCat) then
        return Actions.SendChat(text, "INSTANCE_CHAT")
    elseif IsInRaid and IsInRaid() then
        return Actions.SendChat(text, "RAID")
    elseif IsInGroup and IsInGroup() then
        return Actions.SendChat(text, "PARTY")
    end
    Util.Print("You are no longer in an active group.")
    return false
end

---Raid Warnings require a raid where the player is the leader or an assistant.
---@return boolean
function Actions.CanSendRaidWarning()
    if not (IsInRaid and IsInRaid()) then
        return false
    end
    if UnitIsGroupLeader and Util.SafeBool(UnitIsGroupLeader("player")) then
        return true
    end
    if UnitIsGroupAssistant and Util.SafeBool(UnitIsGroupAssistant("player")) then
        return true
    end
    return false
end

---@param text string
---@param allowLeadingSlash? boolean
---@return boolean sent, string? unsentRemainder
function Actions.SendRaidWarning(text, allowLeadingSlash)
    if not Actions.CanSendRaidWarning() then
        Util.Print("Only the raid leader or an assistant can send a Raid Warning.")
        return false
    end
    return Actions.SendChat(text, "RAID_WARNING", nil, nil, allowLeadingSlash)
end

local JOIN_CHANNEL_ALIASES = {
    LFG = "LookingForGroup",
    ["Trade (Services)"] = "Services",
    ["Trade (Local)"] = "TradeLocal",
}

---@param channelName string
---@param password? string
---@return boolean requested
function Actions.JoinChannel(channelName, password)
    if type(channelName) ~= "string" then
        return false
    end
    local cleanName = Util.Trim(channelName)
    if cleanName == "" then
        return false
    end
    local joinTarget = JOIN_CHANNEL_ALIASES[cleanName] or cleanName
    local pass = (type(password) == "string") and Util.Trim(password) or ""
    if JoinPermanentChannel then
        local frameId = (DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.GetID and DEFAULT_CHAT_FRAME:GetID()) or 1
        JoinPermanentChannel(joinTarget, pass, frameId, false)
    elseif JoinChannelByName then
        JoinChannelByName(joinTarget, pass, (DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.GetID and DEFAULT_CHAT_FRAME:GetID()) or 1, false)
    else
        return false
    end
    Util.Print("Joining channel #" .. cleanName .. "...")
    if C_Timer and C_Timer.After then
        C_Timer.After(0.6, function()
            if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.Refresh then
                ns.UI.ChatWindow.Refresh()
            end
        end)
    end
    return true
end

---@param channelNameOrIndex string|integer
---@return boolean requested
function Actions.LeaveChannel(channelNameOrIndex)
    if not LeaveChannelByName then
        return false
    end
    local raw = Util.Trim(tostring(channelNameOrIndex or ""))
    if raw == "" then
        return false
    end

    local leaveTarget = nil
    local numIdx = tonumber(raw)
    if numIdx and GetChannelList then
        local list = { GetChannelList() }
        for i = 1, #list, 3 do
            if list[i] == numIdx and type(list[i + 1]) == "string" and list[i + 1] ~= "" then
                leaveTarget = list[i + 1]
                break
            end
        end
    end
    if not leaveTarget then
        local info = Actions.GetJoinedChannelInfo and Actions.GetJoinedChannelInfo(raw) or nil
        if info and info.rawName then
            leaveTarget = info.rawName
        else
            leaveTarget = JOIN_CHANNEL_ALIASES[raw] or raw
        end
    end

    pcall(LeaveChannelByName, leaveTarget)
    Util.Print("Leaving channel #" .. raw .. "...")
    if C_Timer and C_Timer.After then
        C_Timer.After(0.6, function()
            if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.Refresh then
                ns.UI.ChatWindow.Refresh()
            end
        end)
    end
    return true
end

---@param playerKey string
---@param player? SquawkerPlayer
---@param msg? SquawkerMessage|SquawkerPartyMessage
function Actions.EchoChatLink(playerKey, player, msg)
    local displayName = (player and player.name) or playerKey
    local classFile = player and player.class or nil
    local colorized = Util.ColorizeName(displayName, classFile)

    local lineID = msg and Store.GetMessageLineID(msg) or nil
    local sourceMsg = msg
    if not lineID then
        local sessionLineID, sessionMsg = Store.GetSessionLineInfo(playerKey)
        lineID = sessionLineID
        if not sourceMsg then
            sourceMsg = sessionMsg
        end
    end

    local hasValidLine = isReportableChatLine(lineID)
    local linkTarget = hasValidLine
        and string.format("player:%s:%d", playerKey, lineID)
        or ("player:" .. playerKey)
    local playerLink = string.format("|H%s|h[%s]|h", linkTarget, colorized)

    Actions._echoingToBlizzard = true
    pcall(function()
        if sourceMsg then
            local ts = Util.FormatMessageTimestamp(sourceMsg.t)
            local chan = (sourceMsg.c and Store.GetChannelName(sourceMsg.c)) or sourceMsg.chatType or "Party"
            local zone = sourceMsg.z and Store.GetZoneName(sourceMsg.z) or nil
            local chanLabel = zone and (chan .. " · " .. zone) or chan
            local chanColor = Util.GetChannelColor(chan)
            local suffix = hasValidLine
                and " |cff88cc88(right-click name to Report)|r"
                or " |cff8c96a6(older session — not reportable)|r"
            Util.Print(string.format(
                "|cff7c8798[%s]|r |cff%s[%s]|r %s: %s%s",
                ts,
                chanColor,
                chanLabel,
                playerLink,
                tostring(sourceMsg.m or ""),
                suffix
            ))
        else
            local suffix = hasValidLine
                and " — right-click name to Report."
                or " (no live chat line from this session to report)."
            Util.Print(playerLink .. suffix)
        end
    end)
    Actions._echoingToBlizzard = false
    if Store.GetHideBlizzardChat and Store.GetHideBlizzardChat() and UIErrorsFrame and UIErrorsFrame.AddMessage then
        ---@diagnostic disable-next-line: redundant-parameter
        UIErrorsFrame:AddMessage("Echoed to Blizzard chat (unhide in Squawker Settings to view/Report).", 1, 0.84, 0.25)
    end
end
