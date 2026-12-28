---@type string, SquawkerNS
local _, ns = ...

local Theme = ns.Theme
local Util = ns.Util
local Store = ns.Store
local Actions = ns.Actions
local Widgets = ns.Widgets
local ChatWindow = ns.UI.ChatWindow --[[@as SquawkerChatWindow]]
local ChatUI = ns._ChatUI
local ui = ChatUI.ui
local state = ChatUI.state

local MAX_RENDERED_MESSAGES = 140
local PENDING_SEND_TTL = 5.0

local function pruneExpiredPendingSends()
    local list = state.pendingSends
    if type(list) ~= "table" or #list == 0 then
        return false
    end
    local now = GetTime and GetTime() or 0
    local removed = false
    for i = #list, 1, -1 do
        local p = list[i]
        if not p or (now > 0 and (now - (p.sentAt or 0)) >= PENDING_SEND_TTL) then
            table.remove(list, i)
            removed = true
        end
    end
    return removed
end

local schedulePendingPrune

schedulePendingPrune = function(delay)
    if not (C_Timer and C_Timer.After) or state.pendingPruneTimer then
        return
    end
    state.pendingPruneTimer = true
    C_Timer.After(delay or (PENDING_SEND_TTL + 0.1), function()
        state.pendingPruneTimer = false
        local removed = pruneExpiredPendingSends()
        if removed and ChatUI.RenderActiveConversation then
            ChatUI.RenderActiveConversation()
        end
        local list = state.pendingSends
        if type(list) == "table" and #list > 0 then
            local now = GetTime and GetTime() or 0
            local earliest = nil
            for i = 1, #list do
                local t = list[i].sentAt or 0
                if not earliest or t < earliest then
                    earliest = t
                end
            end
            local remaining = (earliest and now > 0) and math.max(0.1, (PENDING_SEND_TTL - (now - earliest)) + 0.1) or (PENDING_SEND_TTL + 0.1)
            schedulePendingPrune(remaining)
        end
    end)
end

---@param threadId string
---@param text string
---@param channelName? string
---@param langName? string
function ChatUI.AddPendingSend(threadId, text, channelName, langName)
    if type(threadId) ~= "string" or threadId == "" or type(text) ~= "string" then
        return
    end
    local clean = Util.Trim(text)
    if clean == "" then
        return
    end
    state.pendingSends = state.pendingSends or {}
    pruneExpiredPendingSends()
    table.insert(state.pendingSends, {
        threadId = threadId,
        text = clean,
        channelName = channelName,
        lang = langName,
        sentAt = GetTime and GetTime() or 0,
        timestamp = time and time() or 0,
    })
    schedulePendingPrune(PENDING_SEND_TTL + 0.1)
end

---@param threadId? string
---@param texts string[]
function ChatUI.RemovePendingSends(threadId, texts)
    if type(state.pendingSends) ~= "table" or #state.pendingSends == 0 or type(texts) ~= "table" or #texts == 0 then
        return
    end
    local removed = false
    for ti = 1, #texts do
        local needle = Util.Trim(texts[ti] or "")
        if needle ~= "" then
            for i = #state.pendingSends, 1, -1 do
                local p = state.pendingSends[i]
                if (not threadId or p.threadId == threadId) and p.text == needle then
                    table.remove(state.pendingSends, i)
                    removed = true
                    break
                end
            end
        end
    end
    if removed and ui.msgScroll and ChatUI.RenderActiveConversation then
        ChatUI.RenderActiveConversation()
    end
end

---@param text string
---@return string
local function normalizeLinkStrippedText(text)
    local unlinked = text:gsub("|H[^|]+|h%[(.-)%]|h", "%1")
    return Util.Trim(Util.StripChatFormatting(unlinked))
end

---@param threadId string
---@param rawText? string
---@return boolean consumed
function ChatUI.ConsumePendingSend(threadId, rawText)
    local list = state.pendingSends
    if type(list) ~= "table" or #list == 0 or type(rawText) ~= "string" then
        return false
    end
    pruneExpiredPendingSends()
    local needle = Util.Trim(rawText)
    if needle == "" then
        return false
    end
    for i = 1, #list do
        local p = list[i]
        if p.threadId == threadId and p.text == needle then
            table.remove(list, i)
            return true
        end
    end
    local strippedNeedle = Util.Trim(Util.StripChatFormatting(needle))
    local unlinkedNeedle = normalizeLinkStrippedText(needle)
    if strippedNeedle ~= "" or unlinkedNeedle ~= "" then
        for i = 1, #list do
            local p = list[i]
            if p.threadId == threadId then
                if strippedNeedle ~= "" and Util.Trim(Util.StripChatFormatting(p.text)) == strippedNeedle then
                    table.remove(list, i)
                    return true
                end
                if unlinkedNeedle ~= "" and normalizeLinkStrippedText(p.text) == unlinkedNeedle then
                    table.remove(list, i)
                    return true
                end
            end
        end
    end
    return false
end

---@return string coloredSelfName, string displayName, string? classToken
local function resolveSelfSenderInfo()
    local selfFull, selfGuid = nil, nil
    if Util.GetSelfIdentity then
        selfFull, selfGuid = Util.GetSelfIdentity()
    end
    local normKey, shortName = Util.NormalizePlayer(selfFull or "You")
    local displayName = shortName or "You"
    local classToken = nil

    if selfGuid and Store.FindPlayerByGUID then
        local _, stored = Store.FindPlayerByGUID(selfGuid)
        if stored then
            if type(stored.name) == "string" and stored.name ~= "" then
                displayName = (Store.PickBestDisplayName and Store.PickBestDisplayName(displayName, stored.name)) or stored.name
            end
            classToken = stored.class
        end
    end
    if not classToken and Store.GetPlayer then
        local byKey = Store.GetPlayer(normKey)
        if byKey then
            if type(byKey.name) == "string" and byKey.name ~= "" then
                displayName = (Store.PickBestDisplayName and Store.PickBestDisplayName(displayName, byKey.name)) or byKey.name
            end
            classToken = byKey.class
        end
    end
    if selfGuid and GetPlayerInfoByGUID then
        local ok, _, engClass, _, _, _, infoName = pcall(GetPlayerInfoByGUID, selfGuid)
        if ok and not Util.HasSecret(engClass, infoName) then
            if type(infoName) == "string" and infoName ~= "" then
                displayName = (Store.PickBestDisplayName and Store.PickBestDisplayName(displayName, infoName)) or infoName
            end
            if not classToken and type(engClass) == "string" and engClass ~= "" then
                classToken = engClass
            end
        end
    end
    if not classToken and UnitClass then
        local okC, _, cls = pcall(UnitClass, "player")
        if okC and not Util.HasSecret(cls) and type(cls) == "string" and cls ~= "" then
            classToken = cls
        end
    end
    return Util.ColorizeName(displayName, classToken), displayName, classToken
end

---@param channelName? string
---@return boolean
local function isLocationScopedChannel(channelName)
    return (type(channelName) == "string"
        and ns.ZONE_SCOPED_CHANNELS and ns.ZONE_SCOPED_CHANNELS[channelName]
        and not (ns.CITY_ONLY_CHANNELS and ns.CITY_ONLY_CHANNELS[channelName]))
        and true or false
end

---@param channelName string
---@return string
local function formatZonedChannelTooltipLine(channelName)
    local chColor = Util.GetChannelColor(channelName)
    if channelName == "Local" then
        return "• |cff" .. chColor .. "Local|r |cff8c96a6(Say / Yell)|r"
    end
    if ns.CITY_ONLY_CHANNELS and ns.CITY_ONLY_CHANNELS[channelName] then
        return "• |cff" .. chColor .. "#" .. channelName .. "|r |cff8c96a6(city)|r"
    end
    return "• |cff" .. chColor .. "#" .. channelName .. "|r"
end

---@param zoneName string
---@param channelCount integer
---@param timestamp? integer
---@return string
local function buildZoneDividerLabel(zoneName, channelCount, timestamp)
    local label = "Entered " .. zoneName
    if channelCount > 1 then
        label = label .. " · " .. tostring(channelCount) .. " channels"
    end
    if timestamp then
        label = label .. " · " .. Util.FormatMessageTimestamp(timestamp)
    end
    return label
end

---@param zoneName string
---@param channels string[]
---@param isLive boolean
---@return string title, string[] lines
local function buildZoneDividerTooltip(zoneName, channels, isLive)
    local title = "Entered " .. zoneName
    local heading = isLive
        and ("Active zoned chats in " .. zoneName .. ":")
        or ("Zoned chats seen in " .. zoneName .. ":")
    local tooltipLines = { heading }
    for i = 1, #channels do
        table.insert(tooltipLines, formatZonedChannelTooltipLine(channels[i]))
    end
    return title, tooltipLines
end

local ALL_CHAT_LOCATION_CHANNEL_ORDER = { "General", "LocalDefense", "Local" }
local ALL_CHAT_CITY_CHANNEL_ORDER = { "Trade", "Services", "Trade (Services)", "Trade (Local)" }

---@return string? liveZone, string[]? liveChannels
local function getLiveAllChatZoneInfo()
    local isMuted = Store.IsChatChannelMuted
    ---@type string[]
    local channels = {}
    local seen = {}
    local fallbackZone = nil

    local function considerLocationChannel(chName)
        if seen[chName] or not isLocationScopedChannel(chName) then
            return
        end
        seen[chName] = true
        if isMuted and isMuted(chName) then
            return
        end
        if chName == "Local" then
            table.insert(channels, chName)
        elseif Actions.GetJoinedChannelInfo then
            local info = Actions.GetJoinedChannelInfo(chName)
            if info then
                table.insert(channels, chName)
                if not fallbackZone and type(info.zone) == "string" and info.zone ~= "" then
                    fallbackZone = info.zone
                end
            end
        end
    end

    for i = 1, #ALL_CHAT_LOCATION_CHANNEL_ORDER do
        considerLocationChannel(ALL_CHAT_LOCATION_CHANNEL_ORDER[i])
    end
    if ns.ZONE_SCOPED_CHANNELS then
        for chName in pairs(ns.ZONE_SCOPED_CHANNELS) do
            considerLocationChannel(chName)
        end
    end

    if #channels == 0 then
        return nil, nil
    end

    local currentZone = Util.SafeString((GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or nil)
    local liveZone = currentZone or fallbackZone
    if not liveZone or liveZone == "" then
        return nil, nil
    end

    -- Include currently joined, unmuted city channels when inside a capital city
    local citySeen = {}
    local function considerCityChannel(chName)
        if citySeen[chName] or not (ns.CITY_ONLY_CHANNELS and ns.CITY_ONLY_CHANNELS[chName]) then
            return
        end
        citySeen[chName] = true
        if isMuted and isMuted(chName) then
            return
        end
        if Actions.GetJoinedChannelInfo and Actions.GetJoinedChannelInfo(chName) then
            table.insert(channels, chName)
        end
    end

    for i = 1, #ALL_CHAT_CITY_CHANNEL_ORDER do
        considerCityChannel(ALL_CHAT_CITY_CHANNEL_ORDER[i])
    end
    if ns.CITY_ONLY_CHANNELS then
        for chName in pairs(ns.CITY_ONLY_CHANNELS) do
            considerCityChannel(chName)
        end
    end

    return liveZone, channels
end
ChatUI.GetLiveAllChatZoneInfo = getLiveAllChatZoneInfo

---@param rendered SquawkerRenderedLine[]
---@param kind string
---@param val string
---@param liveZone? string
---@param entryZoneSuffix? string
local function appendPendingLines(rendered, kind, val, liveZone, entryZoneSuffix)
    local list = state.pendingSends
    if type(list) ~= "table" or #list == 0 then
        return
    end
    pruneExpiredPendingSends()
    if #list == 0 then
        return
    end

    local selfName = resolveSelfSenderInfo()
    local syncColors = Store.GetSyncBlizzardChannelColors and Store.GetSyncBlizzardChannelColors() or false

    for i = 1, #list do
        local p = list[i]
        local matches = false
        if kind == "all" then
            if p.threadId:sub(1, 8) == "channel:" then
                matches = not (Store.IsChatChannelMuted and Store.IsChatChannelMuted(p.threadId:sub(9)))
            elseif p.threadId:sub(1, 3) == "dm:" or p.threadId:sub(1, 6) == "party:" then
                matches = true
            end
        elseif kind == "channel" then
            matches = (p.threadId == ("channel:" .. val))
        elseif kind == "dm" then
            matches = (p.threadId == ("dm:" .. val))
        elseif kind == "bnet" then
            matches = (p.threadId == ("bnet:" .. val))
        elseif kind == "party" then
            matches = (p.threadId == ("party:" .. val))
        end

        if matches then
            local tsPrefix = Util.FormatChatTimestampPrefix(p.timestamp)
            local formatted = Util.FormatChatText(p.text)
            local langPrefix = (type(p.lang) == "string" and p.lang ~= "") and ("|cff76d6b8[" .. p.lang .. "]|r ") or ""
            local line
            if kind == "dm" then
                local whisperOutHex = syncColors and Util.GetChannelColor("WhisperInform") or "ffb3ff"
                local senderTag = "|cff" .. whisperOutHex .. "You|r"
                line = syncColors
                    and string.format("%s%s: |cff%s%s|r", tsPrefix, senderTag, whisperOutHex, formatted)
                    or string.format("%s%s: %s", tsPrefix, senderTag, formatted)
            elseif kind == "bnet" then
                local bnetOutHex = syncColors and Util.GetChannelColor("BNetWhisperInform") or "82d8ff"
                local senderTag = "|cff" .. bnetOutHex .. "You|r"
                line = syncColors
                    and string.format("%s%s: |cff%s%s|r", tsPrefix, senderTag, bnetOutHex, formatted)
                    or string.format("%s%s: %s", tsPrefix, senderTag, formatted)
            elseif kind == "party" then
                local tag = Util.FormatGroupChatTag(p.channelName)
                line = string.format("%s%s%s: %s", tsPrefix, tag, selfName, formatted)
            elseif kind == "all" then
                local isYell = (p.channelName == "Yell")
                local chName = isYell and "Yell"
                    or ((p.channelName == "Say" and "Local")
                    or (p.channelName == "RaidWarning" and "Raid")
                    or p.channelName
                    or (p.threadId:sub(1, 8) == "channel:" and p.threadId:sub(9) or "Chat"))
                local chColor = Util.GetChannelColor(chName)
                local toPrefix = ""
                if p.threadId:sub(1, 3) == "dm:" then
                    local dmKey = p.threadId:sub(4)
                    local dmPlayer = Store.GetPlayer and Store.GetPlayer(dmKey) or nil
                    local rawTarget = Util.ResolveTargetName(dmKey, dmPlayer)
                    local _, shortTarget = Util.NormalizePlayer(rawTarget)
                    if type(shortTarget) == "string" and shortTarget ~= "" then
                        toPrefix = "[To " .. shortTarget .. "] "
                    end
                end
                local bodyText = (isYell and chColor) and ("|cff" .. chColor .. formatted .. "|r") or (toPrefix .. formatted)
                line = string.format("%s|cff%s[%s]|r %s: %s%s", tsPrefix, chColor, chName, selfName, langPrefix, bodyText)
            else
                local isYell = (val == "Local" and p.channelName == "Yell")
                local yellHex = isYell and Util.GetChannelColor("Yell") or nil
                local zLabel = (type(entryZoneSuffix) == "string" and entryZoneSuffix ~= "") and entryZoneSuffix or liveZone
                local zoneSuffix = (type(zLabel) == "string" and zLabel ~= "") and ("|cff7c8798(" .. zLabel .. ")|r ") or ""
                local yellPrefix = (isYell and yellHex) and ("|cff" .. yellHex .. "[Yell]|r ") or ""
                local bodyText = (isYell and yellHex) and ("|cff" .. yellHex .. formatted .. "|r") or formatted
                line = string.format("%s%s%s%s: %s%s", tsPrefix, zoneSuffix, yellPrefix, selfName, langPrefix, bodyText)
            end
            local pendingZone = nil
            local pendingZoneChannel = nil
            if kind == "channel" then
                pendingZone = liveZone
            elseif kind == "all" and p.threadId:sub(1, 8) == "channel:" then
                local pendingCh = p.threadId:sub(9)
                if isLocationScopedChannel(pendingCh) then
                    pendingZone = liveZone
                    pendingZoneChannel = pendingCh
                end
            end
            local isPendingBNet = (p.threadId:sub(1, 5) == "bnet:")
            table.insert(rendered, {
                line = line,
                isMatch = false,
                timestamp = p.timestamp,
                zone = pendingZone,
                zoneChannel = pendingZoneChannel,
                senderName = "You",
                rawText = p.text,
                isBNet = isPendingBNet and true or nil,
                bnetKey = isPendingBNet and p.threadId:sub(6) or nil,
                isOutgoing = true,
            })
        end
    end
end

---@class SquawkerReactionPill: Button
---@field bg Texture
---@field icon Texture
---@field countText FontString
---@field reactionId? string
---@field reactionLabel? string
---@field actors? string[]
---@field hintText? string
---@field _onToggle? fun(reactionId: string)
---@field rowRef? SquawkerChatMsgRow

---@class SquawkerChatMsgRow: Button
---@field text FontString
---@field highlight Texture
---@field hoverBg Texture
---@field divider Texture
---@field sessionLeftLine Texture
---@field sessionRightLine Texture
---@field sessionLabel FontString
---@field replyBar Frame
---@field replyAccent Texture
---@field replyText FontString
---@field reactionBar Frame
---@field reactionPills SquawkerReactionPill[]
---@field isSessionBreak? boolean
---@field isFilteredSummary? boolean
---@field dividerTooltipTitle? string
---@field dividerTooltipLines? string[]
---@field senderKey? string
---@field dingId? string
---@field sourceThreadId? string
---@field senderName? string
---@field rawText? string
---@field filteredBy? string
---@field isBNet? boolean
---@field bnetKey? string
---@field isOutgoing? boolean
---@field msgRef? SquawkerMessage|SquawkerPartyMessage|SquawkerBNetMessage
---@field msgId? string
---@field msgCandidateIds? string[]
---@field msgTimestamp? integer
---@field canInteract? boolean
---@field _hasReplyBar? boolean
---@field _hasReactionBar? boolean
---@field _hoveringLink? boolean
---@field _lastLinkClick? number

---@class SquawkerRenderedLine
---@field line string
---@field isMatch boolean
---@field isSessionBreak? boolean
---@field dividerTone? "session" | "shard" | "zone"
---@field dividerTooltipTitle? string
---@field dividerTooltipLines? string[]
---@field timestamp? integer
---@field eventSeq? integer
---@field shard? string
---@field zone? string
---@field zoneChannel? string
---@field senderKey? string
---@field dingId? string
---@field sourceThreadId? string
---@field senderName? string
---@field rawText? string
---@field repeatCount? integer
---@field filteredBy? string
---@field isFilteredSummary? boolean
---@field isNotice? boolean
---@field isBNet? boolean
---@field bnetKey? string
---@field isOutgoing? boolean
---@field msgRef? SquawkerMessage|SquawkerPartyMessage|SquawkerBNetMessage

---@class SquawkerRowInteractionSnapshot
---@field threadId string
---@field msgId string
---@field candidateIds? string[]
---@field senderName string
---@field snippet string

---@param row SquawkerChatMsgRow
---@return string
local function resolveReplySenderName(row)
    local senderLabel = row.senderName
    if senderLabel and senderLabel ~= "" and senderLabel ~= "You" then
        return senderLabel
    end
    if row.isBNet and BNGetInfo then
        local ok, _, battleTag = pcall(BNGetInfo)
        if ok and not Util.HasSecret(battleTag) and type(battleTag) == "string" and battleTag ~= "" then
            local shortTag = battleTag:match("^([^#]+)")
            if shortTag and shortTag ~= "" then
                return shortTag
            end
        end
    end
    if row.senderKey and row.senderKey ~= "" then
        local sp = Store.GetPlayer(row.senderKey)
        if sp and type(sp.name) == "string" and sp.name ~= "" then
            return sp.name
        end
        return Util.StripRealm(row.senderKey)
    end
    local selfFull = Util.GetSelfIdentity and Util.GetSelfIdentity() or nil
    if type(selfFull) == "string" and selfFull ~= "" then
        return Util.StripRealm(selfFull)
    end
    return "Someone"
end

---@param row SquawkerChatMsgRow
---@return SquawkerRowInteractionSnapshot?
local function captureRowInteraction(row)
    local targetThreadId = (row and row.sourceThreadId) or state.activeThreadId
    if not row or not row.canInteract or not row.msgId or not targetThreadId or targetThreadId == "all" then
        return nil
    end
    local rawText = row.rawText
    if not rawText and row.msgRef then
        rawText = tostring(row.msgRef.m or "")
    end
    local cleanSnippet = Util.StripChatFormatting(tostring(rawText or ""):gsub("^%[To [^%]]+%]%s*", ""))
    cleanSnippet = Util.Trim(cleanSnippet:gsub("%s+", " "))
    local cids = nil
    if type(row.msgCandidateIds) == "table" then
        cids = {}
        for i = 1, #row.msgCandidateIds do
            cids[i] = row.msgCandidateIds[i]
        end
    end
    return {
        threadId = targetThreadId,
        msgId = row.msgId,
        candidateIds = cids,
        senderName = resolveReplySenderName(row),
        snippet = cleanSnippet,
    }
end

---@param snap? SquawkerRowInteractionSnapshot
local function startReplyFromSnapshot(snap)
    if not snap or not ChatUI.SetReplyTarget then
        return
    end
    if state.activeThreadId == "all" and snap.threadId and snap.threadId ~= "all" then
        if snap.threadId:sub(1, 3) == "dm:" or snap.threadId:sub(1, 5) == "bnet:" then
            if ChatUI.SelectThread then
                ChatUI.SelectThread(snap.threadId)
            end
        elseif snap.threadId == "channel:Guild" then
            state.allChatTarget = { chatType = "GUILD", label = "Guild" }
            ChatWindow.Refresh()
        elseif snap.threadId == "channel:Officer" then
            state.allChatTarget = { chatType = "OFFICER", label = "Officer" }
            ChatWindow.Refresh()
        elseif snap.threadId:sub(1, 6) == "party:" then
            local partyId = snap.threadId:sub(7)
            local party = Store.GetPartyById and Store.GetPartyById(partyId) or nil
            if party and party.active then
                local _, instCat = Util.GetPartyCategories()
                local ct = (party.category == instCat) and "INSTANCE_CHAT" or (party.isRaid and "RAID" or "PARTY")
                local lbl = (ct == "INSTANCE_CHAT") and "Instance" or (ct == "RAID" and "Raid" or "Party")
                state.allChatTarget = { chatType = ct, label = lbl }
                ChatWindow.Refresh()
            end
        end
    end
    ChatUI.SetReplyTarget({
        threadId = snap.threadId,
        msgId = snap.msgId,
        senderName = snap.senderName,
        snippet = snap.snippet,
    })
    if ChatUI.FocusComposeInput then
        ChatUI.FocusComposeInput()
    end
end

---@param snap? SquawkerRowInteractionSnapshot
---@param anchor? Frame
local function openReactionPickerForSnapshot(snap, anchor)
    local Interactions = ns.Interactions
    if not Interactions or not snap then
        return
    end
    ---@type SquawkerContextMenuItem[]
    local items = {}
    for i = 1, #Interactions.REACTIONS do
        local def = Interactions.REACTIONS[i]
        table.insert(items, {
            label = "|T" .. def.icon .. ":14:14:0:0|t  " .. def.label,
            onClick = function()
                Interactions.ToggleReaction(snap.threadId, snap.msgId, def.id, {
                    candidateIds = snap.candidateIds,
                })
            end,
        })
    end
    Widgets.ShowContextMenu("React to Message", items, anchor and { anchor = anchor } or nil)
end

---@param items SquawkerContextMenuItem[]
---@param row SquawkerChatMsgRow
local function prependInteractionMenuItems(items, row)
    local snap = (ns.Interactions and row) and captureRowInteraction(row) or nil
    if not snap then
        return
    end
    table.insert(items, 1, { isDivider = true })
    table.insert(items, 1, {
        label = "React...",
        color = Theme.TEXT_GOLD,
        onClick = function()
            openReactionPickerForSnapshot(snap)
        end,
    })
    table.insert(items, 1, {
        label = "Reply",
        color = Theme.GOLD_HIGHLIGHT,
        onClick = function()
            startReplyFromSnapshot(snap)
        end,
    })
end

---@param row SquawkerChatMsgRow
local function openMessageContextMenu(row)
    local rawText = row.rawText
    if not rawText and row.msgRef then
        rawText = tostring(row.msgRef.m or "")
    end
    local cleanCopy = Util.StripChatFormatting(tostring(rawText or ""):gsub("^%[To [^%]]+%]%s*", ""))

    if row.isBNet then
        local heading = "|cff52c8ff" .. (row.senderName or "Battle.net") .. "|r"
        ---@type SquawkerContextMenuItem[]
        local items = {
            {
                label = "Copy Message",
                onClick = function()
                    if ns.UI and ns.UI.CopyDialog then
                        ns.UI.CopyDialog.Show(cleanCopy, "Copy Message (Ctrl+C)")
                    end
                end,
            },
        }
        prependInteractionMenuItems(items, row)
        Widgets.ShowContextMenu(heading, items)
        return
    end

    local senderKey = row.senderKey
    if not senderKey then
        if cleanCopy == "" then
            return
        end
        local activeKind, activeVal = ChatUI.ParseThreadId(state.activeThreadId)
        local isRewards = (activeKind == "channel" and activeVal == "Combat")
        local chanColor = Util.GetChannelColor(isRewards and "Combat" or "System")
        local chanLabel = isRewards and "Rewards" or "System"
        local heading = "|cff" .. chanColor .. "#" .. chanLabel .. "|r"
        ---@type SquawkerContextMenuItem[]
        local items = {
            {
                label = "Copy Message",
                onClick = function()
                    if ns.UI and ns.UI.CopyDialog then
                        ns.UI.CopyDialog.Show(cleanCopy, "Copy Message (Ctrl+C)")
                    end
                end,
            },
        }
        prependInteractionMenuItems(items, row)
        Widgets.ShowContextMenu(heading, items)
        return
    end
    local p = Store.GetPlayer(senderKey)
    local displayName = row.senderName or (p and p.name) or senderKey
    local isSelf = Util.IsSelfPlayer(senderKey, p)
    local heading = Util.ColorizeName(displayName, p and p.class or nil)

    ---@type SquawkerContextMenuItem[]
    local items = {
        {
            label = "Copy Message",
            onClick = function()
                if ns.UI and ns.UI.CopyDialog then
                    ns.UI.CopyDialog.Show(cleanCopy, "Copy Message (Ctrl+C)")
                end
            end,
        },
    }
    prependInteractionMenuItems(items, row)

    ChatUI.AppendPlayerMenuItems(items, senderKey, {
        displayName = row.senderName or senderKey,
        player = p,
        includeDM = (state.activeThreadId ~= ("dm:" .. senderKey)),
    })

    if not isSelf and Store.AddFilterKeyword and Widgets.ShowPromptDialog then
        table.insert(items, {
            label = "Filter Phrase...",
            onClick = function()
                Widgets.ShowPromptDialog("Filter Phrase in Public Chat", "", "Add Filter", function(phrase)
                    if Store.AddFilterKeyword(phrase) then
                        ChatWindow.Refresh()
                        if ns.UI and ns.UI.SettingsWindow and ns.UI.SettingsWindow.Refresh then
                            ns.UI.SettingsWindow.Refresh()
                        end
                    end
                end)
            end,
        })
    end

    table.insert(items, { isDivider = true })
    table.insert(items, {
        label = "Echo to Blizzard Chat (Report)",
        onClick = function()
            Actions.EchoChatLink(senderKey, Store.GetPlayer(senderKey), row.msgRef --[[@as SquawkerMessage?]])
        end,
    })

    Widgets.ShowContextMenu(heading, items)
end

---@param index integer
---@return SquawkerChatMsgRow
local function getOrCreateMsgRow(index)
    local row = state.msgPool[index]
    if row then
        return row
    end

    row = CreateFrame("Button", nil, ui.msgChild) --[[@as SquawkerChatMsgRow]]
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local highlight = row:CreateTexture(nil, "BACKGROUND")
    highlight:SetAllPoints(row)
    Widgets.SetColor(highlight, Theme.ROW_MATCH)
    highlight:Hide()
    row.highlight = highlight

    local hoverBg = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    hoverBg:SetAllPoints(row)
    Widgets.SetColor(hoverBg, Theme.ROW_HOVER)
    hoverBg:Hide()
    row.hoverBg = hoverBg

    local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    Widgets.ApplyChatFont(text, Store.GetChatFontSize())
    text:SetPoint("TOPLEFT", row, "TOPLEFT", 4, -3)
    text:SetPoint("TOPRIGHT", row, "TOPRIGHT", -4, -3)
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    text:SetWordWrap(true)
    row.text = text

    local divider = row:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 4, 0)
    divider:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, 0)
    divider:SetHeight(1)
    Widgets.SetColor(divider, Theme.DIVIDER)
    row.divider = divider

    local sessionLabel = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sessionLabel:SetPoint("CENTER", row, "CENTER", 0, 0)
    sessionLabel:SetJustifyH("CENTER")
    sessionLabel:SetTextColor(0.82, 0.71, 0.45)
    sessionLabel:Hide()
    row.sessionLabel = sessionLabel

    local sessionLeftLine = row:CreateTexture(nil, "ARTWORK")
    sessionLeftLine:SetHeight(1)
    sessionLeftLine:SetPoint("LEFT", row, "LEFT", 8, 0)
    sessionLeftLine:SetPoint("RIGHT", sessionLabel, "LEFT", -8, 0)
    sessionLeftLine:SetColorTexture(0.70, 0.56, 0.28, 0.55)
    sessionLeftLine:Hide()
    row.sessionLeftLine = sessionLeftLine

    local sessionRightLine = row:CreateTexture(nil, "ARTWORK")
    sessionRightLine:SetHeight(1)
    sessionRightLine:SetPoint("LEFT", sessionLabel, "RIGHT", 8, 0)
    sessionRightLine:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    sessionRightLine:SetColorTexture(0.70, 0.56, 0.28, 0.55)
    sessionRightLine:Hide()
    row.sessionRightLine = sessionRightLine

    local replyBar = CreateFrame("Frame", nil, row)
    replyBar:SetPoint("TOPLEFT", row, "TOPLEFT", 6, -3)
    replyBar:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -3)
    replyBar:SetHeight(14)
    local replyAccent = replyBar:CreateTexture(nil, "ARTWORK")
    replyAccent:SetWidth(2)
    replyAccent:SetPoint("TOPLEFT", replyBar, "TOPLEFT", 0, -1)
    replyAccent:SetPoint("BOTTOMLEFT", replyBar, "BOTTOMLEFT", 0, 1)
    Widgets.SetColor(replyAccent, Theme.ACCENT)
    local replyText = replyBar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    replyText:SetPoint("LEFT", replyAccent, "RIGHT", 5, 0)
    replyText:SetPoint("RIGHT", replyBar, "RIGHT", 0, 0)
    replyText:SetJustifyH("LEFT")
    replyText:SetWordWrap(false)
    replyBar:Hide()
    row.replyBar = replyBar
    row.replyAccent = replyAccent
    row.replyText = replyText

    local reactionBar = CreateFrame("Frame", nil, row)
    reactionBar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 6, 3)
    reactionBar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -6, 3)
    reactionBar:SetHeight(17)
    reactionBar:Hide()
    row.reactionBar = reactionBar
    row.reactionPills = {}

    row:SetScript("OnEnter", function(self)
        if self.isSessionBreak then
            if self.dividerTooltipLines and #self.dividerTooltipLines > 0 and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
                if self.dividerTooltipTitle then
                    GameTooltip:AddLine(self.dividerTooltipTitle, 0.56, 0.88, 0.66)
                end
                for i = 1, #self.dividerTooltipLines do
                    local tipLine = self.dividerTooltipLines[i]
                    if i == 1 then
                        GameTooltip:AddLine(tipLine, 0.78, 0.82, 0.86)
                    else
                        GameTooltip:AddLine(tipLine, 1, 1, 1)
                    end
                end
                GameTooltip:Show()
            end
            return
        end
        self.hoverBg:Show()
    end)
    row:SetScript("OnLeave", function(self)
        self._hoveringLink = false
        self.hoverBg:Hide()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    Widgets.AttachChatHyperlinks(row, {
        onPlayerEnter = function(self, pKey)
            if not GameTooltip then
                return
            end
            local p = Store.GetPlayer(pKey)
            local friendInfo = Actions.GetFriendInfo(pKey, p)
            local heading = Util.ColorizeName((p and p.name) or pKey, p and p.class)
            if friendInfo then
                heading = heading .. " " .. Actions.FormatFriendTag(friendInfo)
            end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(heading, 1, 1, 1)
            if friendInfo and friendInfo.note then
                GameTooltip:AddLine("Note: " .. friendInfo.note, 0.92, 0.86, 0.72, true)
            end
            if p then
                GameTooltip:AddLine(Util.FormatPlayerSubtitle(p), 0.88, 0.84, 0.72)
                GameTooltip:AddDoubleLine("All-Time:", tostring(p.total or 0) .. " msgs", 0.72, 0.76, 0.82, 1, 1, 1)
            end
            GameTooltip:AddLine("Click: Open DM  ·  Shift-click: Profile  ·  Right-click: Options", 0.45, 0.82, 0.65)
            GameTooltip:Show()
        end,
        onPlayerClick = function(self, pKey, button)
            if button == "RightButton" then
                openMessageContextMenu(self --[[@as SquawkerChatMsgRow]])
                return
            end
            if IsShiftKeyDown and IsShiftKeyDown() then
                if ns.UI and ns.UI.OpenPlayerProfile then
                    ns.UI.OpenPlayerProfile(pKey)
                end
            else
                local p = Store.GetPlayer(pKey)
                if Util.IsSelfPlayer(pKey, p) then
                    if ns.UI and ns.UI.OpenPlayerProfile then
                        ns.UI.OpenPlayerProfile(pKey)
                    end
                else
                    ChatWindow.OpenDM(pKey)
                end
            end
        end,
    })
    row:SetScript("OnClick", function(self, button)
        if self._lastLinkClick and (GetTime() - self._lastLinkClick) < 0.1 then
            return
        end
        if button == "LeftButton" and self.isFilteredSummary then
            if state.activeThreadId then
                state.showFilteredInThread[state.activeThreadId] = true
                ChatUI.RenderActiveConversation()
            end
            return
        end
        if button == "RightButton" and (self.senderKey or self.isBNet or self.rawText) then
            openMessageContextMenu(self --[[@as SquawkerChatMsgRow]])
        end
    end)

    state.msgPool[index] = row
    return row
end

---@param entry SquawkerRenderedLine?
---@param boundaryTs? integer
---@param boundarySeq? integer
---@return boolean
local function isEntryAfterBoundary(entry, boundaryTs, boundarySeq)
    if not entry or not boundaryTs or not entry.timestamp then
        return false
    end
    local curTs = entry.timestamp
    if curTs > boundaryTs then
        return true
    end
    if curTs == boundaryTs and boundarySeq and entry.eventSeq then
        return entry.eventSeq > boundarySeq
    end
    return false
end

---@param entry SquawkerRenderedLine?
---@param liveZoneEnteredAt? integer
---@param liveZoneEnteredSeq? integer
---@param liveZoneHistory? SquawkerLiveZoneEntry[]
---@return integer
local function zoneBoundaryBucket(entry, liveZoneEnteredAt, liveZoneEnteredSeq, liveZoneHistory)
    if not entry or not entry.timestamp then
        return 0
    end
    if type(liveZoneHistory) == "table" and #liveZoneHistory > 0 then
        local bucket = 0
        for idx = 1, #liveZoneHistory do
            local zEntry = liveZoneHistory[idx]
            if zEntry and zEntry.enteredAt and isEntryAfterBoundary(entry, zEntry.enteredAt, zEntry.enteredSeq) then
                bucket = idx
            end
        end
        return bucket
    end
    if liveZoneEnteredAt and isEntryAfterBoundary(entry, liveZoneEnteredAt, liveZoneEnteredSeq) then
        return 1
    end
    return 0
end

---Applies display-only content filtering ("collapse" | "dim" | "hide") to rendered lines
---without touching stored messages or Analytics.
---@param lines SquawkerRenderedLine[]
---@param mode? "collapse"|"dim"|"hide"
---@param revealFiltered? boolean
---@param liveZoneEnteredAt? integer
---@param liveZoneEnteredSeq? integer
---@param liveZoneHistory? SquawkerLiveZoneEntry[]
---@return SquawkerRenderedLine[] outLines, integer filteredCount
function ChatUI.ApplyContentFilter(lines, mode, revealFiltered, liveZoneEnteredAt, liveZoneEnteredSeq, liveZoneHistory)
    local total = #lines
    if total == 0 then
        return lines, 0
    end
    local filteredCount = 0
    for i = 1, total do
        if lines[i].filteredBy then
            filteredCount = filteredCount + (lines[i].repeatCount or 1)
        end
    end
    if filteredCount == 0 then
        return lines, 0
    end

    local effectiveMode = (mode == "dim" or mode == "hide" or mode == "collapse") and mode or "collapse"
    ---@type SquawkerRenderedLine[]
    local out = {}

    if revealFiltered then
        for i = 1, total do
            local entry = lines[i]
            if entry.filteredBy then
                local copy = {}
                for k, v in pairs(entry) do
                    copy[k] = v
                end
                copy.line = entry.line .. " |cff7c8492[filtered: " .. entry.filteredBy .. "]|r"
                table.insert(out, copy)
            else
                table.insert(out, entry)
            end
        end
        return out, filteredCount
    end

    if effectiveMode == "dim" then
        for i = 1, total do
            local entry = lines[i]
            if entry.filteredBy then
                local copy = {}
                for k, v in pairs(entry) do
                    copy[k] = v
                end
                local decolored = Util.StripColorFormatting(entry.line)
                copy.line = "|cff6e7480" .. decolored .. " [filtered: " .. entry.filteredBy .. "]|r"
                copy.isMatch = false
                table.insert(out, copy)
            else
                table.insert(out, entry)
            end
        end
        return out, filteredCount
    end

    if effectiveMode == "hide" then
        for i = 1, total do
            if not lines[i].filteredBy then
                table.insert(out, lines[i])
            end
        end
        return out, filteredCount
    end

    -- Default: "collapse" consecutive filtered messages into one compact clickable summary row
    local i = 1
    while i <= total do
        local entry = lines[i]
        if not entry.filteredBy then
            table.insert(out, entry)
            i = i + 1
        else
            local runCount = 0
            local keywords = {}
            local seenKw = {}
            local prevTs = nil
            local runEventSeq = nil
            local runShard = nil
            local runZone = nil
            local runZoneChannel = nil
            local hasZoneBoundaries = (liveZoneEnteredAt ~= nil) or (type(liveZoneHistory) == "table" and #liveZoneHistory > 0)
            local runZoneBucket = hasZoneBoundaries and zoneBoundaryBucket(entry, liveZoneEnteredAt, liveZoneEnteredSeq, liveZoneHistory) or 0
            while i <= total and lines[i].filteredBy do
                local cur = lines[i]
                local curTs = cur.timestamp
                if runCount > 0 and hasZoneBoundaries and zoneBoundaryBucket(cur, liveZoneEnteredAt, liveZoneEnteredSeq, liveZoneHistory) ~= runZoneBucket then
                    break
                end
                if prevTs and curTs and Store.FindSessionBreak and Store.FindSessionBreak(prevTs, curTs) then
                    break
                end
                if cur.shard and runShard and cur.shard ~= runShard then
                    break
                end
                if cur.zone and runZone and cur.zone ~= runZone then
                    break
                end
                local kw = cur.filteredBy
                runCount = runCount + (cur.repeatCount or 1)
                if curTs then
                    prevTs = curTs
                end
                if cur.eventSeq then
                    runEventSeq = cur.eventSeq
                end
                if cur.shard then
                    runShard = cur.shard
                end
                if cur.zone then
                    runZone = cur.zone
                end
                if cur.zoneChannel and not runZoneChannel then
                    runZoneChannel = cur.zoneChannel
                end
                if kw then
                    local kwLower = kw:lower()
                    if not seenKw[kwLower] and #keywords < 3 then
                        seenKw[kwLower] = true
                        table.insert(keywords, kw)
                    end
                end
                i = i + 1
            end
            local noun = (runCount == 1) and "filtered message" or "filtered messages"
            local kwLabel = (#keywords > 0) and (" (" .. table.concat(keywords, ", ") .. ")") or ""
            table.insert(out, {
                line = string.format("|cff7c8492— %d %s%s · Click to show —|r", runCount, noun, kwLabel),
                isMatch = false,
                isFilteredSummary = true,
                timestamp = prevTs,
                eventSeq = runEventSeq,
                shard = runShard,
                zone = runZone,
                zoneChannel = runZoneChannel,
            })
        end
    end
    return out, filteredCount
end

---@param lines SquawkerRenderedLine[]
---@param includeCurrentFooter? boolean
---@param liveShard? string
---@param liveZone? string
---@param liveZoneChannels? string[]
---@param liveZoneEnteredAt? integer
---@param liveZoneEnteredSeq? integer
---@param liveZoneHistory? SquawkerLiveZoneEntry[]
---@return SquawkerRenderedLine[]
function ChatUI.BuildDisplayLines(lines, includeCurrentFooter, liveShard, liveZone, liveZoneChannels, liveZoneEnteredAt, liveZoneEnteredSeq, liveZoneHistory)
    local useChannelSummary = (type(liveZoneChannels) == "table")
    ---@type { zone: string, enteredAt?: integer, enteredSeq?: integer, channels?: string[], isCurrent: boolean }[]
    local zoneTransitions = {}
    if type(liveZoneHistory) == "table" and #liveZoneHistory > 0 then
        for idx = 1, #liveZoneHistory do
            local zEntry = liveZoneHistory[idx]
            if zEntry and type(zEntry.zone) == "string" and zEntry.zone ~= "" then
                table.insert(zoneTransitions, {
                    zone = zEntry.zone,
                    enteredAt = zEntry.enteredAt,
                    enteredSeq = zEntry.enteredSeq,
                    channels = useChannelSummary and zEntry.channels or nil,
                    isCurrent = false,
                })
            end
        end
        if liveZone and liveZone ~= "" then
            local lastTrans = zoneTransitions[#zoneTransitions]
            if lastTrans and lastTrans.zone == liveZone then
                lastTrans.isCurrent = true
                if useChannelSummary then
                    lastTrans.channels = liveZoneChannels
                end
                if not lastTrans.enteredAt and liveZoneEnteredAt then
                    lastTrans.enteredAt = liveZoneEnteredAt
                    lastTrans.enteredSeq = liveZoneEnteredSeq
                end
            else
                table.insert(zoneTransitions, {
                    zone = liveZone,
                    enteredAt = liveZoneEnteredAt,
                    enteredSeq = liveZoneEnteredSeq,
                    channels = useChannelSummary and liveZoneChannels or nil,
                    isCurrent = true,
                })
            end
        elseif #zoneTransitions > 0 then
            zoneTransitions[#zoneTransitions].isCurrent = true
        end
    elseif liveZone and liveZone ~= "" then
        table.insert(zoneTransitions, {
            zone = liveZone,
            enteredAt = liveZoneEnteredAt,
            enteredSeq = liveZoneEnteredSeq,
            channels = useChannelSummary and liveZoneChannels or nil,
            isCurrent = true,
        })
    end

    ---@param trans { zone: string, enteredAt?: integer, enteredSeq?: integer, channels?: string[], isCurrent: boolean }
    ---@return SquawkerRenderedLine
    local function makeLiveZoneDivider(trans)
        local channels = trans.channels
        local chCount = (type(channels) == "table") and #channels or 0
        local tipTitle, tipLines = nil, nil
        if chCount > 0 and channels then
            tipTitle, tipLines = buildZoneDividerTooltip(trans.zone, channels, trans.isCurrent)
        end
        local labelTs = (not trans.isCurrent) and trans.enteredAt or nil
        return {
            line = buildZoneDividerLabel(trans.zone, chCount, labelTs),
            isMatch = false,
            isSessionBreak = true,
            dividerTone = "zone",
            dividerTooltipTitle = tipTitle,
            dividerTooltipLines = tipLines,
        }
    end

    local MIN_ZONE_DWELL_SECONDS = 10
    ---@type table<SquawkerRenderedLine, { zone: string, enteredAt?: integer, prevZone?: string }>
    local dividerMeta = {}

    ---@param targetLines SquawkerRenderedLine[]
    ---@param trans { zone: string, enteredAt?: integer, enteredSeq?: integer, channels?: string[], isCurrent: boolean }
    ---@param currentPrevZone? string
    ---@return string? nextPrevZone, SquawkerRenderedLine? activeDiv
    local function appendLiveZoneDivider(targetLines, trans, currentPrevZone)
        local prevDiv = targetLines[#targetLines]
        local prevMeta = prevDiv and dividerMeta[prevDiv] or nil
        if prevMeta and prevMeta.enteredAt and trans.enteredAt
            and (trans.enteredAt - prevMeta.enteredAt) < MIN_ZONE_DWELL_SECONDS
        then
            table.remove(targetLines)
            dividerMeta[prevDiv] = nil
            currentPrevZone = prevMeta.prevZone
        end

        if trans.zone == currentPrevZone then
            local tail = targetLines[#targetLines]
            local tailMeta = tail and dividerMeta[tail] or nil
            if trans.isCurrent and tail and tailMeta and tailMeta.zone == trans.zone then
                local updated = makeLiveZoneDivider(trans)
                targetLines[#targetLines] = updated
                dividerMeta[tail] = nil
                dividerMeta[updated] = {
                    zone = trans.zone,
                    enteredAt = tailMeta.enteredAt,
                    prevZone = tailMeta.prevZone,
                }
                return currentPrevZone, updated
            end
            return currentPrevZone, nil
        end

        local liveDiv = makeLiveZoneDivider(trans)
        table.insert(targetLines, liveDiv)
        dividerMeta[liveDiv] = {
            zone = trans.zone,
            enteredAt = trans.enteredAt,
            prevZone = currentPrevZone,
        }
        return trans.zone, liveDiv
    end

    local totalCount = #lines
    if totalCount == 0 then
        if #zoneTransitions > 0 then
            ---@type SquawkerRenderedLine[]
            local emptyDisplay = {}
            local lastEmptyZone = nil
            for tIdx = 1, #zoneTransitions do
                lastEmptyZone = appendLiveZoneDivider(emptyDisplay, zoneTransitions[tIdx], lastEmptyZone)
            end
            return emptyDisplay
        end
        return {}
    end

    local startIdx = math.max(1, totalCount - MAX_RENDERED_MESSAGES + 1)

    -- Insert horizontal session, shard-transition, and zone-transition dividers
    ---@type SquawkerRenderedLine[]
    local displayLines = {}
    local prevTs = nil
    local prevShard = nil
    local prevZone = nil
    local nextTransIdx = 1
    local totalTrans = #zoneTransitions
    local firstEntry = lines[startIdx]
    while nextTransIdx <= totalTrans do
        local trans = zoneTransitions[nextTransIdx]
        if trans.enteredAt and isEntryAfterBoundary(firstEntry, trans.enteredAt, trans.enteredSeq) then
            if trans.isCurrent and startIdx == 1 then
                break
            end
            nextTransIdx = nextTransIdx + 1
        else
            break
        end
    end
    ---@type SquawkerRenderedLine?
    local currentZoneDivider = nil
    local currentZoneName = nil
    local currentZoneTs = nil
    ---@type string[]?
    local currentZoneChannels = nil
    ---@type table<string, boolean>?
    local currentZoneChannelSeen = nil

    local function recordZoneChannel(chName)
        if not currentZoneDivider or not currentZoneName or not currentZoneChannels or not currentZoneChannelSeen then
            return
        end
        if type(chName) ~= "string" or chName == "" or currentZoneChannelSeen[chName] then
            return
        end
        currentZoneChannelSeen[chName] = true
        table.insert(currentZoneChannels, chName)
        currentZoneDivider.line = buildZoneDividerLabel(currentZoneName, #currentZoneChannels, currentZoneTs)
        currentZoneDivider.dividerTooltipTitle, currentZoneDivider.dividerTooltipLines =
            buildZoneDividerTooltip(currentZoneName, currentZoneChannels, false)
    end

    for i = startIdx, totalCount do
        local entry = lines[i]
        local curTs = entry.timestamp
        if prevTs and curTs then
            local breakTs = Store.FindSessionBreak(prevTs, curTs)
            if breakTs then
                table.insert(displayLines, {
                    line = "New Session · " .. Util.FormatMessageTimestamp(breakTs),
                    isMatch = false,
                    isSessionBreak = true,
                    dividerTone = "session",
                })
            end
        end
        while nextTransIdx <= totalTrans do
            local trans = zoneTransitions[nextTransIdx]
            if not (trans.enteredAt and isEntryAfterBoundary(entry, trans.enteredAt, trans.enteredSeq)) then
                break
            end
            nextTransIdx = nextTransIdx + 1
            local allowBeforeFirst = (startIdx == 1 and i == startIdx and trans.isCurrent and entry.zone == nil)
            if prevZone ~= nil or prevTs ~= nil or allowBeforeFirst then
                local nextPrev, liveDiv = appendLiveZoneDivider(displayLines, trans, prevZone)
                prevZone = nextPrev
                if liveDiv then
                    currentZoneDivider = liveDiv
                    currentZoneName = trans.zone
                    currentZoneTs = (not trans.isCurrent) and trans.enteredAt or nil
                    currentZoneChannels = {}
                    currentZoneChannelSeen = {}
                    if type(trans.channels) == "table" then
                        for c = 1, #trans.channels do
                            currentZoneChannelSeen[trans.channels[c]] = true
                            table.insert(currentZoneChannels, trans.channels[c])
                        end
                    end
                end
            end
        end
        if entry.zone and entry.zone ~= prevZone and (prevZone ~= nil or prevTs ~= nil) then
            ---@type SquawkerRenderedLine
            local zoneDivider = {
                line = buildZoneDividerLabel(entry.zone, 0, curTs),
                isMatch = false,
                isSessionBreak = true,
                dividerTone = "zone",
            }
            table.insert(displayLines, zoneDivider)
            currentZoneDivider = zoneDivider
            currentZoneName = entry.zone
            currentZoneTs = curTs
            currentZoneChannels = {}
            currentZoneChannelSeen = {}
            recordZoneChannel(entry.zoneChannel)
        elseif entry.zone and entry.zone == prevZone and entry.zoneChannel then
            recordZoneChannel(entry.zoneChannel)
        end
        if entry.shard and entry.shard ~= prevShard and (prevShard ~= nil or prevTs ~= nil) then
            local shardLabel = Util.FormatShardLabel(entry.shard)
            if shardLabel then
                local suffix = curTs and (" · " .. Util.FormatMessageTimestamp(curTs)) or ""
                table.insert(displayLines, {
                    line = "Joined " .. shardLabel .. suffix,
                    isMatch = false,
                    isSessionBreak = true,
                    dividerTone = "shard",
                })
            end
        end
        table.insert(displayLines, entry)
        if curTs then
            prevTs = curTs
        end
        if entry.zone then
            prevZone = entry.zone
        end
        if entry.shard then
            prevShard = entry.shard
        end
    end

    if includeCurrentFooter and prevTs then
        local sessions = Store.GetSessionStarts()
        local latestSession = sessions[#sessions]
        if latestSession and prevTs < latestSession then
            table.insert(displayLines, {
                line = "New Session · " .. Util.FormatMessageTimestamp(latestSession),
                isMatch = false,
                isSessionBreak = true,
                dividerTone = "session",
            })
        end
    end

    while nextTransIdx <= totalTrans do
        local trans = zoneTransitions[nextTransIdx]
        nextTransIdx = nextTransIdx + 1
        prevZone = appendLiveZoneDivider(displayLines, trans, prevZone)
    end

    if liveShard and liveShard ~= "" and liveShard ~= prevShard then
        local liveShardLabel = Util.FormatShardLabel(liveShard)
        if liveShardLabel then
            table.insert(displayLines, {
                line = "Joined " .. liveShardLabel,
                isMatch = false,
                isSessionBreak = true,
                dividerTone = "shard",
            })
        end
    end

    return displayLines
end

---@param row SquawkerChatMsgRow
---@param summaries SquawkerReactionSummary[]
---@return boolean shown
local function renderRowReactions(row, summaries)
    return Widgets.RenderReactionPills(row.reactionBar, row.reactionPills, summaries, function(reactionId)
        local Interactions = ns.Interactions
        local targetThreadId = row.sourceThreadId or state.activeThreadId
        if Interactions and row.msgId and targetThreadId and targetThreadId ~= "all" then
            Interactions.ToggleReaction(targetThreadId, row.msgId, reactionId, {
                candidateIds = row.msgCandidateIds,
            })
        end
    end)
end

---@param lines SquawkerRenderedLine[]
---@param emptyMessage string
---@param includeCurrentFooter? boolean
---@param liveShard? string
---@param liveZone? string
---@param liveZoneChannels? string[]
---@param liveZoneEnteredAt? integer
---@param liveZoneEnteredSeq? integer
---@param liveZoneHistory? SquawkerLiveZoneEntry[]
local function renderMessageLines(lines, emptyMessage, includeCurrentFooter, liveShard, liveZone, liveZoneChannels, liveZoneEnteredAt, liveZoneEnteredSeq, liveZoneHistory)
    local contentWidth = math.max(180, Widgets.GetMeasuredWidth(ui.msgScroll, 340) - 4)
    ui.msgChild:SetWidth(contentWidth)

    local displayLines = ChatUI.BuildDisplayLines(lines, includeCurrentFooter, liveShard, liveZone, liveZoneChannels, liveZoneEnteredAt, liveZoneEnteredSeq, liveZoneHistory)
    local displayCount = #displayLines

    if displayCount == 0 then
        ui.msgEmpty:SetText(emptyMessage)
        ui.msgEmpty:Show()
        for i = 1, #state.msgPool do
            state.msgPool[i]:Hide()
        end
        state.msgDisplayCount = 0
        state.lastMsgContentWidth = contentWidth
        state.msgContentHeight = 1
        ui.msgChild:SetHeight(1)
        ui.msgScroll:SetVerticalScroll(0)
        ui.updateMsgScroll(1)
        return
    end

    ui.msgEmpty:Hide()
    local yOffset = 2
    local poolIdx = 0
    local fontSize = Store.GetChatFontSize()
    local Interactions = ns.Interactions
    local activeThreadId = state.activeThreadId
    local isAllChat = (activeThreadId == "all")
    local activeSupportsInteractions = (Interactions and activeThreadId and not isAllChat)
        and Interactions.SupportsThread(activeThreadId)
        or false

    for i = 1, displayCount do
        poolIdx = poolIdx + 1
        local entry = displayLines[i]
        local nextEntry = displayLines[i + 1]
        local row = getOrCreateMsgRow(poolIdx)

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", ui.msgChild, "TOPLEFT", 0, -yOffset)
        row:SetWidth(contentWidth)

        if entry.isSessionBreak then
            local hasDividerTooltip = (type(entry.dividerTooltipLines) == "table" and #entry.dividerTooltipLines > 0) and true or false
            row:EnableMouse(hasDividerTooltip)
            row.isSessionBreak = true
            row.isFilteredSummary = nil
            row.dividerTooltipTitle = hasDividerTooltip and entry.dividerTooltipTitle or nil
            row.dividerTooltipLines = hasDividerTooltip and entry.dividerTooltipLines or nil
            row.senderKey = nil
            row.senderName = nil
            row.rawText = nil
            row.isBNet = nil
            row.bnetKey = nil
            row.msgRef = nil
            row.msgId = nil
            row.msgCandidateIds = nil
            row.msgTimestamp = nil
            row.sourceThreadId = nil
            row.canInteract = nil
            row._hasReplyBar = nil
            row._hasReactionBar = nil
            row.replyBar:Hide()
            row.reactionBar:Hide()
            row.text:Hide()
            row.highlight:Hide()
            row.hoverBg:Hide()
            row.divider:Hide()
            if entry.dividerTone == "shard" then
                row.sessionLabel:SetTextColor(0.56, 0.84, 0.94)
                row.sessionLeftLine:SetColorTexture(0.36, 0.68, 0.78, 0.55)
                row.sessionRightLine:SetColorTexture(0.36, 0.68, 0.78, 0.55)
            elseif entry.dividerTone == "zone" then
                row.sessionLabel:SetTextColor(0.56, 0.88, 0.66)
                row.sessionLeftLine:SetColorTexture(0.34, 0.66, 0.44, 0.55)
                row.sessionRightLine:SetColorTexture(0.34, 0.66, 0.44, 0.55)
            else
                row.sessionLabel:SetTextColor(0.82, 0.71, 0.45)
                row.sessionLeftLine:SetColorTexture(0.70, 0.56, 0.28, 0.55)
                row.sessionRightLine:SetColorTexture(0.70, 0.56, 0.28, 0.55)
            end
            row.sessionLabel:SetText(entry.line)
            row.sessionLabel:Show()
            row.sessionLeftLine:Show()
            row.sessionRightLine:Show()

            local breakHeight = 22
            row:SetHeight(breakHeight)
            row:Show()
            yOffset = yOffset + breakHeight
        else
            row:EnableMouse(true)
            row.isSessionBreak = nil
            row.isFilteredSummary = entry.isFilteredSummary and true or nil
            row.dividerTooltipTitle = nil
            row.dividerTooltipLines = nil
            row.sessionLabel:Hide()
            row.sessionLeftLine:Hide()
            row.sessionRightLine:Hide()
            row.text:Show()
            Widgets.ApplyChatFont(row.text, fontSize)
            row.text:SetWidth(contentWidth - 8)
            row.highlight:SetShown(entry.isMatch)
            row.senderKey = entry.senderKey
            row.senderName = entry.senderName
            row.rawText = entry.rawText
            row.isBNet = entry.isBNet
            row.bnetKey = entry.bnetKey
            row.msgRef = entry.msgRef
            row.msgTimestamp = entry.timestamp

            local displayLine = entry.line
            local hasReplyBar = false
            local hasReactionBar = false
            local rowCandidates = nil
            row.msgId = nil
            row.msgCandidateIds = nil
            row.canInteract = false

            local rowThreadId = isAllChat and entry.sourceThreadId or activeThreadId
            local rowSupportsInteractions = false
            if Interactions and type(rowThreadId) == "string" and rowThreadId ~= "" and rowThreadId ~= "all" then
                if isAllChat then
                    rowSupportsInteractions = Interactions.SupportsThread(rowThreadId)
                else
                    rowSupportsInteractions = activeSupportsInteractions
                end
            end
            row.sourceThreadId = rowThreadId

            if rowSupportsInteractions and Interactions and type(entry.dingId) == "string" and entry.dingId ~= "" then
                row.canInteract = true
                row.msgId = entry.dingId
                row.msgCandidateIds = { entry.dingId }
                local isSelfDing = (type(entry.senderKey) == "string" and entry.senderKey ~= "")
                    and Util.IsSelfPlayer
                    and Util.IsSelfPlayer(entry.senderKey, Store.GetPlayer and Store.GetPlayer(entry.senderKey) or nil)
                local summaries = Interactions.GetReactionsForId
                    and Interactions.GetReactionsForId(rowThreadId, entry.dingId, not isSelfDing)
                    or {}
                hasReactionBar = renderRowReactions(row, summaries)
                row.replyBar:Hide()
            elseif rowSupportsInteractions and Interactions and not entry.isFilteredSummary and not entry.isNotice and type(entry.rawText) == "string" and entry.rawText ~= "" then
                local isBNetRow = (entry.isBNet or (rowThreadId and rowThreadId:sub(1, 5) == "bnet:")) and true or false
                local hashSender
                if isBNetRow then
                    local msgIsOutgoing = entry.isOutgoing
                        or (type(entry.msgRef) == "table" and entry.msgRef.isOutgoing)
                        or (entry.senderName == "You")
                    if msgIsOutgoing then
                        hashSender = Interactions.GetSelfBNetKey and Interactions.GetSelfBNetKey() or nil
                    else
                        hashSender = entry.bnetKey or (rowThreadId and rowThreadId:sub(6)) or nil
                    end
                else
                    hashSender = entry.senderKey or (Util.GetSelfIdentity and Util.GetSelfIdentity() or nil)
                end
                local idOpts = { isBNet = isBNetRow }
                local candidates = Interactions.GetCandidateMessageIds(hashSender, entry.timestamp, entry.rawText, idOpts)
                if #candidates > 0 then
                    rowCandidates = candidates
                    idOpts.candidates = candidates
                    row.canInteract = true
                    row.msgCandidateIds = candidates
                    local summaries, canonicalId = Interactions.GetReactionsForMessage(rowThreadId, hashSender, entry.timestamp, entry.rawText, idOpts)
                    row.msgId = canonicalId or candidates[1]
                    hasReactionBar = renderRowReactions(row, summaries)

                    local replyRef = Interactions.GetReplyForMessage(rowThreadId, hashSender, entry.timestamp, entry.rawText, idOpts)
                    if replyRef then
                        local snippetPart = (replyRef.targetSnippet and replyRef.targetSnippet ~= "")
                            and (": " .. replyRef.targetSnippet)
                            or ""
                        row.replyText:SetText("|cff9a8f7cReplying to |r|cffd4c29a" .. (replyRef.targetSender or "Someone") .. "|r|cff9a8f7c" .. snippetPart .. "|r")
                        row.replyBar:Show()
                        hasReplyBar = true
                    else
                        row.replyBar:Hide()
                    end
                else
                    row.replyBar:Hide()
                    renderRowReactions(row, {})
                end
            else
                row.replyBar:Hide()
                renderRowReactions(row, {})
            end

            local enrichThreadId = entry.sourceThreadId or activeThreadId
            if Interactions and Interactions.GetSpellLinksForMessage and Interactions.ApplySpellLinksToText
                and (not Interactions.HasSpellLinksForThread or Interactions.HasSpellLinksForThread(enrichThreadId))
                and type(enrichThreadId) == "string" and enrichThreadId ~= "" and enrichThreadId ~= "all"
                and not entry.isFilteredSummary and not entry.isNotice
                and type(entry.rawText) == "string" and entry.rawText ~= ""
            then
                local isBNetEnrich = (entry.isBNet or (enrichThreadId:sub(1, 5) == "bnet:")) and true or false
                local spellLinks
                if rowCandidates and enrichThreadId == activeThreadId then
                    spellLinks = Interactions.GetSpellLinksForMessage(enrichThreadId, nil, entry.timestamp, entry.rawText, { isBNet = isBNetEnrich, candidates = rowCandidates })
                else
                    local enrichSender
                    if isBNetEnrich then
                        local msgIsOutgoing = entry.isOutgoing
                            or (type(entry.msgRef) == "table" and entry.msgRef.isOutgoing)
                            or (entry.senderName == "You")
                        enrichSender = msgIsOutgoing
                            and (Interactions.GetSelfBNetKey and Interactions.GetSelfBNetKey() or nil)
                            or (entry.bnetKey or enrichThreadId:sub(6))
                    else
                        enrichSender = entry.senderKey or (Util.GetSelfIdentity and Util.GetSelfIdentity() or nil)
                    end
                    spellLinks = Interactions.GetSpellLinksForMessage(enrichThreadId, enrichSender, entry.timestamp, entry.rawText, { isBNet = isBNetEnrich })
                end
                if spellLinks and #spellLinks > 0 then
                    displayLine = Interactions.ApplySpellLinksToText(displayLine, spellLinks)
                end
            end

            row.text:SetText(displayLine)

            row._hasReplyBar = hasReplyBar
            row._hasReactionBar = hasReactionBar
            local textTopY = hasReplyBar and -19 or -3
            row.text:ClearAllPoints()
            row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 4, textTopY)
            row.text:SetPoint("TOPRIGHT", row, "TOPRIGHT", -4, textTopY)

            local textHeight = row.text:GetStringHeight()
            if not textHeight or textHeight < fontSize then
                textHeight = fontSize + 2
            end
            local rowHeight = math.ceil(textHeight) + 8 + (hasReplyBar and 16 or 0) + (hasReactionBar and 20 or 0)
            row:SetHeight(rowHeight)
            row.divider:SetShown(i < displayCount and not (nextEntry and nextEntry.isSessionBreak))
            row:Show()

            yOffset = yOffset + rowHeight
        end
    end

    for i = poolIdx + 1, #state.msgPool do
        state.msgPool[i].isSessionBreak = nil
        state.msgPool[i].isFilteredSummary = nil
        state.msgPool[i].dividerTooltipTitle = nil
        state.msgPool[i].dividerTooltipLines = nil
        state.msgPool[i].senderKey = nil
        state.msgPool[i].senderName = nil
        state.msgPool[i].rawText = nil
        state.msgPool[i].isBNet = nil
        state.msgPool[i].bnetKey = nil
        state.msgPool[i].msgRef = nil
        state.msgPool[i].msgId = nil
        state.msgPool[i].msgCandidateIds = nil
        state.msgPool[i].msgTimestamp = nil
        state.msgPool[i].canInteract = nil
        state.msgPool[i]._hasReplyBar = nil
        state.msgPool[i]._hasReactionBar = nil
        state.msgPool[i].replyBar:Hide()
        state.msgPool[i].reactionBar:Hide()
        state.msgPool[i]:Hide()
    end

    state.msgDisplayCount = poolIdx
    state.lastMsgContentWidth = contentWidth
    state.msgContentHeight = math.max(1, yOffset + 2)
    ui.msgChild:SetHeight(state.msgContentHeight)
    local maxScroll = math.max(0, state.msgContentHeight - (ui.msgScroll:GetHeight() or 1))
    if state.pinnedToBottom then
        ui.msgScroll:SetVerticalScroll(maxScroll)
    elseif (ui.msgScroll:GetVerticalScroll() or 0) > maxScroll then
        ui.msgScroll:SetVerticalScroll(maxScroll)
    end
    ui.updateMsgScroll(state.msgContentHeight)
end

function ChatUI.ReflowMessages()
    if not ui.msgScroll or not ui.msgChild or not ui.updateMsgScroll then
        return
    end
    if ui.msgWrap and not ui.msgWrap:IsShown() then
        return
    end

    local contentWidth = math.max(180, Widgets.GetMeasuredWidth(ui.msgScroll, 340) - 4)
    local prevWidth = state.lastMsgContentWidth or 0
    local displayCount = state.msgDisplayCount or 0

    if displayCount == 0 or math.abs(contentWidth - prevWidth) < 1 then
        if displayCount == 0 then
            state.lastMsgContentWidth = contentWidth
            ui.msgChild:SetWidth(contentWidth)
        end
        local contentHeight = state.msgContentHeight or 1
        local maxScroll = math.max(0, contentHeight - (ui.msgScroll:GetHeight() or 1))
        if state.pinnedToBottom then
            ui.msgScroll:SetVerticalScroll(maxScroll)
        elseif (ui.msgScroll:GetVerticalScroll() or 0) > maxScroll then
            ui.msgScroll:SetVerticalScroll(maxScroll)
        end
        ui.updateMsgScroll(contentHeight)
        return
    end

    state.lastMsgContentWidth = contentWidth
    ui.msgChild:SetWidth(contentWidth)

    local yOffset = 2
    local fontSize = Store.GetChatFontSize()
    for i = 1, displayCount do
        local row = state.msgPool[i]
        if row then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", ui.msgChild, "TOPLEFT", 0, -yOffset)
            row:SetWidth(contentWidth)
            if row.isSessionBreak then
                yOffset = yOffset + 22
            else
                row.text:SetWidth(contentWidth - 8)
                local textHeight = row.text:GetStringHeight()
                if not textHeight or textHeight < fontSize then
                    textHeight = fontSize + 2
                end
                local rowHeight = math.ceil(textHeight) + 8 + (row._hasReplyBar and 16 or 0) + (row._hasReactionBar and 20 or 0)
                row:SetHeight(rowHeight)
                yOffset = yOffset + rowHeight
            end
        end
    end

    state.msgContentHeight = math.max(1, yOffset + 2)
    ui.msgChild:SetHeight(state.msgContentHeight)
    local maxScroll = math.max(0, state.msgContentHeight - (ui.msgScroll:GetHeight() or 1))
    if state.pinnedToBottom then
        ui.msgScroll:SetVerticalScroll(maxScroll)
    elseif (ui.msgScroll:GetVerticalScroll() or 0) > maxScroll then
        ui.msgScroll:SetVerticalScroll(maxScroll)
    end
    ui.updateMsgScroll(state.msgContentHeight)
end

---@param hasSub boolean
---@param rightAnchor? Frame
---@param rightRelTop? FramePoint
local function anchorThreadTitle(hasSub, rightAnchor, rightRelTop)
    if not ui.threadTitle or not ui.threadHeader then
        return
    end
    local rAnchor = rightAnchor or ui._threadTitleRightAnchor or ui.threadSearchBox
    local rRelTop = rightRelTop or ui._threadTitleRightRelTop or "TOPLEFT"
    local rRelMid = (rRelTop == "TOPRIGHT") and "RIGHT" or "LEFT"
    local rTopY = (rRelTop == "TOPRIGHT") and -8 or -3
    ui.threadTitle:ClearAllPoints()
    if ui.sidebarToggleBtn then
        if hasSub then
            ui.threadTitle:SetPoint("TOPLEFT", ui.sidebarToggleBtn, "TOPRIGHT", 6, -3)
            ui.threadTitle:SetPoint("TOPRIGHT", rAnchor, rRelTop, -8, rTopY)
        else
            ui.threadTitle:SetPoint("LEFT", ui.sidebarToggleBtn, "RIGHT", 6, 0)
            ui.threadTitle:SetPoint("RIGHT", rAnchor, rRelMid, -8, 0)
        end
    else
        if hasSub then
            ui.threadTitle:SetPoint("TOPLEFT", ui.threadHeader, "TOPLEFT", 8, -8)
            ui.threadTitle:SetPoint("TOPRIGHT", rAnchor, rRelTop, -8, rTopY)
        else
            ui.threadTitle:SetPoint("LEFT", ui.threadHeader, "LEFT", 8, 0)
            ui.threadTitle:SetPoint("RIGHT", rAnchor, rRelMid, -8, 0)
        end
    end
end

---@param subText? string
local function setThreadHeaderSub(subText)
    local hasSub = (type(subText) == "string" and subText ~= "")
    if ui.threadHeader then
        ui.threadHeader:SetHeight(hasSub and ChatUI.HEADER_HEIGHT or ChatUI.COMPACT_HEADER_HEIGHT)
    end
    if ui.threadSubWrap then
        ui.threadSubWrap:SetShown(hasSub)
    end
    if ui.threadSub then
        ui.threadSub:SetText(hasSub and subText or "")
    end
    anchorThreadTitle(hasSub)
    if ChatUI.UpdateThreadSearchBoxWidth then
        ChatUI.UpdateThreadSearchBoxWidth()
    end
end

local SYSTEM_SKILL_COLOR = "7aa2ff"
local SYSTEM_EMOTE_COLOR = "ff8040"

---@param entry SquawkerSystemMessage
---@param includeChannelTag boolean
---@param searchQuery string
---@return SquawkerRenderedLine
local function formatSystemLine(entry, includeChannelTag, searchQuery)
    local tsPrefix = Util.FormatChatTimestampPrefix(entry.t)
    local tag = ""
    if includeChannelTag then
        local chColor = Util.GetChannelColor("System")
        tag = "|cff" .. chColor .. "[System]|r "
    end

    local rawBody = tostring(entry.m or "")
    local linkified = Util.FormatChatText(rawBody)
    local posQuery = Util.ParseSearchQuery(searchQuery)
    local msgText, isMatch = Util.HighlightText(linkified, posQuery, "ffd84d")

    local line
    if entry.kind == "skill" then
        line = string.format("%s%s|cff%s%s|r", tsPrefix, tag, SYSTEM_SKILL_COLOR, msgText)
    elseif entry.kind == "level" then
        line = string.format("%s%s|cffffd100%s|r", tsPrefix, tag, msgText)
    elseif entry.kind == "rep" then
        line = string.format("%s%s|cff80a8ff%s|r", tsPrefix, tag, msgText)
    elseif entry.kind == "loot" then
        line = string.format("%s%s|cff40ff60%s|r", tsPrefix, tag, msgText)
    elseif entry.kind == "money" then
        line = string.format("%s%s|cffffd100%s|r", tsPrefix, tag, msgText)
    elseif entry.kind == "system" then
        line = string.format("%s%s|cfffff569%s|r", tsPrefix, tag, msgText)
    elseif entry.kind == "addon" then
        line = string.format("%s%s|cffd6dce6%s|r", tsPrefix, tag, msgText)
    elseif entry.kind == "boss" then
        line = string.format("%s%s|cffff9900[Boss]|r %s", tsPrefix, tag, msgText)
    elseif entry.kind == "bg" then
        line = string.format("%s%s|cff7ec8e3[BG]|r %s", tsPrefix, tag, msgText)
    elseif entry.kind == "npc" then
        line = string.format("%s%s|cfffff299%s|r", tsPrefix, tag, msgText)
    elseif entry.kind == "tradeskill" then
        line = string.format("%s%s|cff9ec5ff%s|r", tsPrefix, tag, msgText)
    elseif entry.kind == "achievement" then
        line = string.format("%s%s|cffffd100[Achievement]|r |cffffe580%s|r", tsPrefix, tag, msgText)
    elseif entry.kind == "warning" then
        line = string.format("%s%s|cffff6b6b%s|r", tsPrefix, tag, msgText)
    elseif entry.kind == "defense" then
        local chName = entry.channel or "LocalDefense"
        local defColor = Util.GetChannelColor(chName)
        local defTag = includeChannelTag and ("|cff" .. defColor .. "[" .. chName .. "]|r ") or ""
        line = string.format("%s%s|cff%s%s|r", tsPrefix, defTag, defColor, msgText)
    elseif entry.kind == "emote" and entry.senderKey and entry.senderKey ~= "" then
        local p = Store.GetPlayer(entry.senderKey)
        local displayName = entry.senderName or (p and p.name) or entry.senderKey
        local classFile = entry.senderClass or (p and p.class) or nil
        local coloredSender = Util.ColorizeName(displayName, classFile)
        local isSelf = Util.IsSelfPlayer(entry.senderKey, p)
        local senderDisplay = isSelf
            and coloredSender
            or string.format("|Hsquawkerplayer:%s|h%s|h", entry.senderKey, coloredSender)
        line = string.format("%s%s%s |cff%s%s|r", tsPrefix, tag, senderDisplay, SYSTEM_EMOTE_COLOR, msgText)
    else
        line = string.format("%s%s|cff%s%s|r", tsPrefix, tag, SYSTEM_EMOTE_COLOR, msgText)
    end

    return {
        line = line,
        isMatch = isMatch,
        timestamp = entry.t,
        eventSeq = Util.GetEventSeq(entry),
        zone = entry.zone,
        zoneChannel = entry.channel,
        senderKey = entry.senderKey,
        senderName = entry.senderName,
        rawText = rawBody,
        isNotice = (entry.kind == "defense") and true or nil,
    }
end

local COMBAT_KIND_COLORS = {
    xp = "b880ff",
    honor = "ffaa40",
    rep = "7aa2ff",
    money = "ffd100",
    currency = "4fd1c5",
    loot = "40ff60",
    misc = "c8bfa8",
}

---Two-pointer tail merge of up to `limit` items from two timestamp-sorted arrays.
---@param listA any[]
---@param listB any[]
---@param limit integer
---@param formatA fun(item: any): SquawkerRenderedLine
---@param formatB fun(item: any): SquawkerRenderedLine
---@param out SquawkerRenderedLine[]
local function tailMergeFormatted(listA, listB, limit, formatA, formatB, out)
    local ai = #listA
    local bi = #listB
    local mergedRev = {}
    while #mergedRev < limit and (ai >= 1 or bi >= 1) do
        if bi < 1 then
            table.insert(mergedRev, { isB = false, item = listA[ai] })
            ai = ai - 1
        elseif ai < 1 then
            table.insert(mergedRev, { isB = true, item = listB[bi] })
            bi = bi - 1
        else
            local itemA = listA[ai]
            local itemB = listB[bi]
            local tA = itemA.t or 0
            local tB = itemB.t or 0
            local pickB
            if tB ~= tA then
                pickB = (tB > tA)
            else
                local seqA = Util.GetEventSeq(itemA.msg or itemA) or 0
                local seqB = Util.GetEventSeq(itemB.msg or itemB) or 0
                pickB = (seqB >= seqA)
            end
            if pickB then
                table.insert(mergedRev, { isB = true, item = itemB })
                bi = bi - 1
            else
                table.insert(mergedRev, { isB = false, item = itemA })
                ai = ai - 1
            end
        end
    end
    for i = #mergedRev, 1, -1 do
        local m = mergedRev[i]
        table.insert(out, m.isB and formatB(m.item) or formatA(m.item))
    end
end

function ChatUI.RenderActiveConversation()
    local kind, val = ChatUI.ParseThreadId(state.activeThreadId)

    if kind == "party" and not Store.GetPartyById(val) then
        state.activeThreadId = "all"
        kind, val = "all", ""
    end

    local isDM = (kind == "dm")
    local isBNet = (kind == "bnet")
    local bnetProfileKey = nil
    local bnetCanWho = false
    local bnetOppositeFaction = false
    if isBNet then
        local thread = Store.GetBNetThread(val)
        local bnInfo = Actions.GetBNetFriendInfo(val, thread and thread.lastAccountID or nil)
        bnetOppositeFaction = (bnInfo and Actions.IsBNetFriendOppositeFaction)
            and Actions.IsBNetFriendOppositeFaction(bnInfo)
            or false
        if bnInfo and Actions.ResolveBNetFriendPlayerKey then
            local pKey, isLocalRealm = Actions.ResolveBNetFriendPlayerKey(bnInfo)
            bnetProfileKey = pKey
            bnetCanWho = (pKey ~= nil) and isLocalRealm and (not bnetOppositeFaction)
        end
    end
    local showDMProfileBtn = isDM or (isBNet and bnetProfileKey ~= nil)
    local showDMWhoBtn = isDM or (isBNet and bnetCanWho)
    local showDMWhisperBtn = isBNet and (bnetProfileKey ~= nil)
    local isParty = (kind == "party")
    local activeParty = isParty and Store.GetPartyById(val) or nil
    local isLiveParty = (activeParty and activeParty.active) and true or false
    local canManageParty = isLiveParty and Actions.CanManageGroup and Actions.CanManageGroup() or false
    local showPartyVoice = isLiveParty and Actions.IsVoiceAvailable and Actions.IsVoiceAvailable() or false
    local inPartyVoice = showPartyVoice and Actions.IsInPartyVoice and Actions.IsInPartyVoice() or false
    local voicePending = showPartyVoice and (not inPartyVoice) and Actions.IsVoiceJoinPending and Actions.IsVoiceJoinPending() or false
    local voiceMuted = inPartyVoice and Actions.IsVoiceMuted and Actions.IsVoiceMuted() or false
    local voiceDeaf = inPartyVoice and Actions.IsVoiceDeafened and Actions.IsVoiceDeafened() or false

    ui.dmProfileBtn:SetShown(showDMProfileBtn)
    ui.dmWhoBtn:SetShown(showDMWhoBtn)
    if ui.dmWhisperBtn then
        ui.dmWhisperBtn:SetShown(showDMWhisperBtn)
        if showDMWhisperBtn then
            Widgets.SetActionButtonEnabled(ui.dmWhisperBtn, not bnetOppositeFaction)
            ui.dmWhisperBtn:ClearAllPoints()
            local whisperRightAnchor = (showDMWhoBtn and ui.dmWhoBtn) or ui.dmProfileBtn
            ui.dmWhisperBtn:SetPoint("RIGHT", whisperRightAnchor, "LEFT", -4, 0)
        end
    end
    if ui.partyActionsBtn then
        ui.partyActionsBtn:SetShown(isLiveParty)
        if ui.partyActionsBtn._label then
            if inPartyVoice then
                ui.partyActionsBtn._label:SetText("|cff40ff40Group|r")
            elseif voicePending then
                ui.partyActionsBtn._label:SetText("|cffffd100Group|r")
            else
                ui.partyActionsBtn._label:SetText("Group")
            end
        end
    end
    if ui.partyVoiceMuteBtn then
        ui.partyVoiceMuteBtn:SetShown(inPartyVoice)
        if ui.partyVoiceMuteBtn._label then
            ui.partyVoiceMuteBtn._label:SetText(voiceMuted and "|cffff5555Muted|r" or "Mute")
        end
    end
    if ui.partyVoiceDeafBtn then
        ui.partyVoiceDeafBtn:SetShown(inPartyVoice)
        if ui.partyVoiceDeafBtn._label then
            ui.partyVoiceDeafBtn._label:SetText(voiceDeaf and "|cffff5555Deaf|r" or "Deaf")
        end
    end

    local partyAnchor = nil
    if isParty then
        if inPartyVoice and ui.partyVoiceDeafBtn then
            partyAnchor = ui.partyVoiceDeafBtn
        elseif isLiveParty and ui.partyActionsBtn then
            partyAnchor = ui.partyActionsBtn
        end
    end

    local isPartyChat = isParty and (state.partySubTab == "chat")
    local hasSearchQuery = type(state.threadSearchQuery) == "string" and state.threadSearchQuery ~= ""
    if isParty and not isPartyChat and not hasSearchQuery then
        state.partySearchOpen = false
    end
    local showPartySearchBtn = isPartyChat and (not state.partySearchOpen) and (not hasSearchQuery)
    local showThreadSearch = (not isParty) or (isPartyChat and (state.partySearchOpen or hasSearchQuery))
    ui._compactHeaderSearch = false

    if ui.partySearchBtn then
        ui.partySearchBtn:SetShown(showPartySearchBtn)
        if showPartySearchBtn and ui.threadHeader then
            ui.partySearchBtn:ClearAllPoints()
            if partyAnchor then
                ui.partySearchBtn:SetPoint("RIGHT", partyAnchor, "LEFT", -4, 0)
            else
                ui.partySearchBtn:SetPoint("TOPRIGHT", ui.threadHeader, "TOPRIGHT", -6, -5)
            end
        end
    end

    ui.threadSearchBox._alwaysShowClear = isPartyChat and state.partySearchOpen and true or false
    if ui.threadSearchBox.clearBtn then
        ui.threadSearchBox.clearBtn:SetShown(hasSearchQuery or ui.threadSearchBox._alwaysShowClear)
    end
    ui.threadSearchBox:SetShown(showThreadSearch)
    if showThreadSearch and ui.threadSearchBox and ui.threadHeader then
        ui.threadSearchBox:ClearAllPoints()
        if showDMWhisperBtn and ui.dmWhisperBtn then
            ui.threadSearchBox:SetPoint("RIGHT", ui.dmWhisperBtn, "LEFT", -6, 0)
        elseif showDMWhoBtn and ui.dmWhoBtn then
            ui.threadSearchBox:SetPoint("RIGHT", ui.dmWhoBtn, "LEFT", -6, 0)
        elseif showDMProfileBtn and ui.dmProfileBtn then
            ui.threadSearchBox:SetPoint("RIGHT", ui.dmProfileBtn, "LEFT", -6, 0)
        elseif isParty then
            if partyAnchor then
                ui.threadSearchBox:SetPoint("RIGHT", partyAnchor, "LEFT", -6, 0)
            else
                ui.threadSearchBox:SetPoint("TOPRIGHT", ui.threadHeader, "TOPRIGHT", -6, -5)
            end
        else
            ui.threadSearchBox:SetPoint("TOPRIGHT", ui.threadHeader, "TOPRIGHT", -6, -5)
        end
    end
    if ui.filteredToggleBtn then
        ui.filteredToggleBtn:Hide()
    end
    if ui.guildRosterBtn then
        ui.guildRosterBtn:Hide()
    end
    ChatUI.UpdateThreadSearchBoxWidth()

    if ChatUI.UpdatePartyTabBar then
        ChatUI.UpdatePartyTabBar(isParty, activeParty, isLiveParty, canManageParty)
    end

    if ChatUI.UpdateConversationPaneLayout then
        ChatUI.UpdateConversationPaneLayout()
    end

    if ui.msgWrap then
        ui.msgWrap:SetShown((not isParty) or (state.partySubTab == "chat"))
    end
    if ui.partyRosterPane then
        ui.partyRosterPane:SetShown(isParty and (state.partySubTab == "roster"))
    end
    if ui.partyLootPane then
        ui.partyLootPane:SetShown(isParty and (state.partySubTab == "loot"))
    end
    if ui.partyStatsPane then
        ui.partyStatsPane:SetShown(isParty and (state.partySubTab == "stats"))
    end
    if ui.partyAwardsPane then
        ui.partyAwardsPane:SetShown(isParty and (state.partySubTab == "awards"))
    end

    if ui.threadTitle then
        local rightAnchor = ui.threadSearchBox
        local rightRelPoint = "TOPLEFT"
        if isParty and not showThreadSearch then
            if showPartySearchBtn and ui.partySearchBtn then
                rightAnchor = ui.partySearchBtn
            elseif partyAnchor then
                rightAnchor = partyAnchor
            else
                rightAnchor = ui.threadHeader
                rightRelPoint = "TOPRIGHT"
            end
        end
        ui._threadTitleRightAnchor = rightAnchor
        ui._threadTitleRightRelTop = rightRelPoint
        anchorThreadTitle(true, rightAnchor, rightRelPoint)
    end

    ---@type SquawkerRenderedLine[]
    local rendered = {}

    if kind == "party" then
        local party = Store.GetPartyById(val)
        if not party then
            return
        end
        local groupType = party.isRaid and "Raid" or "Party"
        if party.active then
            local lootBadge = Actions.FormatLootWarningBadge and Actions.FormatLootWarningBadge() or nil
            local lootSuffix = lootBadge and ("  " .. lootBadge) or ""
            ui.threadTitle:SetText(string.format("|cff40ff40[LIVE]|r %s  ·  |cffffd100%s|r%s", groupType, party.title or groupType, lootSuffix))
            local canRaidWarn = (party.isRaid and Actions.CanSendRaidWarning()) and true or false
            if not canRaidWarn then
                state.groupSendMode = "GROUP"
            end
            local isRaidWarn = canRaidWarn and state.groupSendMode == "RAID_WARNING"
            ChatUI.ConfigureComposeBar(
                "input",
                isRaidWarn and "Raid Warning (Enter to send)..." or ("Message " .. groupType .. " (Enter to send)..."),
                canRaidWarn,
                isRaidWarn and "RW" or groupType,
                isRaidWarn and Util.GetChannelColor("RaidWarning") or Util.GetChannelColor(groupType)
            )
        else
            local ts = ChatUI.FormatPartyTimestamp(party.endedAt or party.startedAt)
            ui.threadTitle:SetText(string.format("|cff9aa4b4Archived %s|r  ·  |cfff2e6cc%s|r  |cff7c8798(%s)|r", groupType, party.title or groupType, ts))
            ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, "Archived party — click a member above to start a whisper")
        end

        local members = Store.GetSortedPartyMembers(party, false)
        if #members > 0 then
            local parts = {}
            for i = 1, math.min(#members, 12) do
                local m = members[i]
                local mp = Store.GetPlayer(m.key)
                local firstName = (type(m.name) == "string" and m.name:match("^%S+")) or m.name
                local colored = Util.ColorizeName(firstName, m.class)
                local mGuid = m.guid or (mp and mp.guid)
                local vs = (party.active and Actions.GetMemberVoiceState) and Actions.GetMemberVoiceState(mGuid) or nil
                local voicePip = (vs and vs.isSpeaking) and "|cff40ff40[SPK]|r " or ""
                if Util.IsSelfPlayer(m.key, mp) then
                    parts[i] = voicePip .. colored .. " |cff7c8798(You)|r"
                else
                    local friendInfo = Actions.GetFriendInfo(m.key, mp)
                    local fPip = Actions.FormatFriendPip(friendInfo)
                    local isOffline = party.active and ((m.offline == true) or (friendInfo and friendInfo.online == false))
                    if isOffline then
                        parts[i] = fPip .. string.format("|Hsquawkerdm:%s|h|cff7c8798%s (Offline)|r|h", m.key, firstName)
                    else
                        parts[i] = voicePip .. fPip .. string.format("|Hsquawkerdm:%s|h%s|h", m.key, colored)
                    end
                end
            end
            local tail = (#members > 12) and (" |cff7c8798+" .. (#members - 12) .. " more|r") or ""
            setThreadHeaderSub("|cff8c96a6Members:|r " .. table.concat(parts, " |cff5e6775·|r ") .. tail)
        else
            setThreadHeaderSub("|cff8c96a6No party members recorded yet|r")
        end

        if state.partySubTab == "roster" then
            if ChatUI.RenderPartyRoster then
                ChatUI.RenderPartyRoster(party)
            end
            return
        elseif state.partySubTab == "loot" then
            if ChatUI.RenderPartyLoot then
                ChatUI.RenderPartyLoot(party)
            end
            return
        elseif state.partySubTab == "stats" then
            if ChatUI.RenderPartyStats then
                ChatUI.RenderPartyStats(party)
            end
            return
        elseif state.partySubTab == "awards" then
            if ChatUI.RenderPartyAwards then
                ChatUI.RenderPartyAwards(party)
            end
            return
        end

        local posPartyQuery, excludePartyTerms = Util.ParseSearchQuery(state.threadSearchQuery)
        local partyNeedle = posPartyQuery:lower()
        local hasPartyFilter = (partyNeedle ~= "") or (#excludePartyTerms > 0)
        local msgs = party.messages or {}
        local startIdx = hasPartyFilter and 1 or math.max(1, #msgs - MAX_RENDERED_MESSAGES + 1)
        for i = startIdx, #msgs do
            local m = msgs[i]
            local body = tostring(m.m or "")
            local matchesSearch = (not hasPartyFilter)
                or Util.MatchesSearchQuery((body .. " " .. (m.senderName or "")):lower(), partyNeedle, excludePartyTerms)
            if matchesSearch then
                local tsPrefix = Util.FormatChatTimestampPrefix(m.t)
                local sp = Store.GetPlayer(m.senderKey)
                local coloredSender = Util.ColorizeName(m.senderName or m.senderKey, m.senderClass)
                local isSelf = Util.IsSelfPlayer(m.senderKey, sp)
                local fPip = (not isSelf) and Actions.FormatFriendPip(Actions.GetFriendInfo(m.senderKey, sp)) or ""
                local senderLink = isSelf
                    and coloredSender
                    or (fPip .. string.format("|Hsquawkerplayer:%s|h%s|h", m.senderKey, coloredSender))
                local linkified = Util.FormatChatText(body)
                local msgText, isHighlight
                if posPartyQuery ~= "" then
                    msgText, isHighlight = Util.HighlightText(linkified, posPartyQuery, "ffd84d")
                elseif not isSelf and m.senderKey ~= "" and Store.GetActiveAlertKeywords and Util.HighlightAlertKeywords then
                    local keywords, selfName = Store.GetActiveAlertKeywords()
                    msgText, isHighlight = Util.HighlightAlertKeywords(linkified, keywords, selfName, "ffaa33")
                else
                    msgText, isHighlight = linkified, false
                end
                local tag = Util.FormatGroupChatTag(m.chatType)
                if m.backfilled then
                    -- Faint marker for messages shared by a groupmate after a mid-run join or /reload
                    tag = "|cff6f7a8a~|r " .. tag
                end
                local line
                ---@type string?
                local rowSenderKey = m.senderKey
                if m.chatType == "Ding" then
                    if rowSenderKey == "" then
                        rowSenderKey = nil
                    end
                    line = string.format("%s|cffffd100[Ding!]|r %s", tsPrefix, msgText)
                elseif rowSenderKey == "" then
                    rowSenderKey = nil
                    line = string.format("%s%s%s", tsPrefix, tag, msgText)
                else
                    line = string.format("%s%s%s: %s", tsPrefix, tag, senderLink, msgText)
                end
                table.insert(rendered, {
                    line = line,
                    isMatch = isHighlight,
                    timestamp = m.t,
                    senderKey = rowSenderKey,
                    senderName = m.senderName or m.senderKey,
                    rawText = body,
                    msgRef = m,
                    dingId = m.dingId,
                })
            end
        end

        if ns.Ding and ns.Ding.FilterDuplicateNormalChatRows then
            ns.Ding.FilterDuplicateNormalChatRows(rendered)
        end

        local emptyMsg = party.active
            and "No messages in this party yet.\nType below to chat with your group!"
            or "No messages match your filter in this archived party."
        if party.active then
            appendPendingLines(rendered, "party", party.id)
        end
        renderMessageLines(rendered, emptyMsg, party.active and true or false)
        return
    end

    if kind == "dm" then
        local partner = Store.GetPlayer(val)
        local _, fallbackName = Util.NormalizePlayer(val)
        local partnerName = (partner and partner.name) or fallbackName
        local presence = Actions.GetPlayerPresence(val, partner)
        local friendInfo = presence.friendInfo or Actions.GetFriendInfo(val, partner)
        local isOffline = (presence.status == "offline")

        local dmTitle = Util.ColorizeName(partnerName, partner and partner.class or nil)
        if friendInfo then
            dmTitle = dmTitle .. " " .. Actions.FormatFriendTag(friendInfo)
        end
        if isOffline then
            dmTitle = dmTitle .. " |cff8c96a6(Offline)|r"
        end
        ui.threadTitle:SetText(dmTitle)

        if partner then
            local sub = Util.FormatPlayerSubtitle(partner)
            if partner.guild and partner.guild ~= "" then
                sub = sub .. "  |cff6fd68a<" .. partner.guild .. ">|r"
            end
            if partner.lastArea and partner.lastArea ~= "" then
                sub = sub .. "  |cff8c96a6· " .. partner.lastArea .. "|r"
            end
            if isOffline and presence.bnetOnline then
                local bnLabel = (presence.bnetCharacter and presence.bnetCharacter ~= "")
                    and ("Playing " .. presence.bnetCharacter)
                    or "Online on Battle.net"
                sub = sub .. "  |cff52c8ff· " .. bnLabel .. "|r"
            end
            if ns.Comm and ns.Comm.IsPeerKnown and ns.Comm.IsPeerKnown(val) then
                sub = sub .. "  |cff7ec8e3· Squawker|r"
            end
            setThreadHeaderSub(sub)
        else
            local baseSub = "|cff8c96a6Direct Message (Whisper)|r"
            if ns.Comm and ns.Comm.IsPeerKnown and ns.Comm.IsPeerKnown(val) then
                baseSub = baseSub .. "  |cff7ec8e3· Squawker|r"
            end
            setThreadHeaderSub(baseSub)
        end
        if ui.dmWhoBtn and ui.dmWhoBtn._label then
            ui.dmWhoBtn._label:SetText(Actions.IsWhoPending() and "..." or "/who")
        end
        Widgets.SetActionButtonEnabled(ui.dmWhoBtn, (not isOffline) or (not presence.isLive))

        if isOffline then
            local offlineMsg = partnerName .. " is currently offline"
            if presence.bnetOnline then
                offlineMsg = partnerName .. " is offline (" .. ((presence.bnetCharacter and presence.bnetCharacter ~= "") and ("playing " .. presence.bnetCharacter) or "online on Battle.net") .. ")"
            end
            ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, offlineMsg)
        else
            ChatUI.ConfigureComposeBar("input", "Whisper " .. partnerName .. " (Enter to send)...", false)
        end

        local syncColors = Store.GetSyncBlizzardChannelColors and Store.GetSyncBlizzardChannelColors() or false
        local whisperInHex = syncColors and Util.GetChannelColor("Whisper") or nil
        local whisperOutHex = syncColors and Util.GetChannelColor("WhisperInform") or "ffb3ff"
        local posDMQuery, excludeDMTerms = Util.ParseSearchQuery(state.threadSearchQuery)
        local dmNeedle = posDMQuery:lower()
        local hasDMFilter = (dmNeedle ~= "") or (#excludeDMTerms > 0)
        local dmMsgs = Store.GetDMConversation(val)
        local dmStart = hasDMFilter and 1 or math.max(1, #dmMsgs - MAX_RENDERED_MESSAGES + 1)
        for i = dmStart, #dmMsgs do
            local m = dmMsgs[i]
            local rawBody = tostring(m.m or "")
            local matchesDM = (not hasDMFilter) or Util.MatchesSearchQuery(rawBody:lower(), dmNeedle, excludeDMTerms)
            if matchesDM then
                local tsPrefix = Util.FormatChatTimestampPrefix(m.t)
                local linkified = Util.FormatChatText(rawBody)
                local msgText, isMatch = Util.HighlightText(linkified, posDMQuery, "ffd84d")
                local senderDisplay = m.isOutgoing
                    and ("|cff" .. whisperOutHex .. "You|r")
                    or string.format("|Hsquawkerplayer:%s|h%s|h", m.senderKey, Util.ColorizeName(m.senderName, m.senderClass))
                local line
                if m.statusKind == "AFK" or m.statusKind == "DND" then
                    line = string.format("%s|cff9a9aa6<%s>|r %s: |cff9a9aa6%s|r", tsPrefix, m.statusKind, senderDisplay, msgText)
                elseif syncColors then
                    local bodyHex = m.isOutgoing and whisperOutHex or whisperInHex
                    line = string.format("%s%s: |cff%s%s|r", tsPrefix, senderDisplay, bodyHex, msgText)
                else
                    line = string.format("%s%s: %s", tsPrefix, senderDisplay, msgText)
                end
                table.insert(rendered, {
                    line = line,
                    isMatch = isMatch,
                    timestamp = m.t,
                    senderKey = m.senderKey,
                    senderName = m.isOutgoing and "You" or m.senderName,
                    rawText = rawBody,
                    msgRef = m.msg,
                })
            end
        end

        appendPendingLines(rendered, "dm", val)
        renderMessageLines(rendered, "No whispers with " .. partnerName .. " yet.\nType below to start a private conversation.", true)
        return
    end

    if kind == "bnet" then
        local thread = Store.GetBNetThread(val)
        local bnInfo = Actions.GetBNetFriendInfo(val, thread and thread.lastAccountID or nil)
        local displayName = (bnInfo and bnInfo.displayName) or (thread and thread.name) or val
        local battleTag = (bnInfo and bnInfo.battleTag) or (thread and thread.battleTag) or nil

        local bnTitle = Actions.GetBNetIconMarkup(14) .. " |cff52c8ff" .. displayName .. "|r"
        if bnInfo and not bnInfo.isOnline then
            bnTitle = bnTitle .. " |cff8c96a6(Offline)|r"
        end
        ui.threadTitle:SetText(bnTitle)

        local subParts = {}
        if battleTag then
            table.insert(subParts, "|cff7ec8f2" .. battleTag .. "|r")
        end
        if bnInfo then
            if bnInfo.isOnline then
                if bnInfo.characterName and bnInfo.characterName ~= "" then
                    local charStr = Util.ColorizeName(bnInfo.characterName, bnInfo.classFilename)
                    if bnInfo.areaName and bnInfo.areaName ~= "" then
                        charStr = charStr .. " |cff8c96a6(" .. bnInfo.areaName .. ")|r"
                    end
                    table.insert(subParts, charStr)
                elseif bnInfo.richPresence and bnInfo.richPresence ~= "" then
                    table.insert(subParts, "|cff8c96a6" .. bnInfo.richPresence .. "|r")
                else
                    table.insert(subParts, "|cff55e68aOnline|r")
                end
            else
                table.insert(subParts, "|cff8c96a6Offline|r")
            end
            if bnInfo.note and bnInfo.note ~= "" then
                table.insert(subParts, "|cffd8ccb4" .. bnInfo.note .. "|r")
            end
        else
            table.insert(subParts, "|cff8c96a6Battle.net Whisper|r")
        end
        if ns.Comm and ns.Comm.IsPeerKnown and ns.Comm.IsPeerKnown("bnet:" .. val) then
            table.insert(subParts, "|cff7ec8e3Squawker|r")
        end
        setThreadHeaderSub(table.concat(subParts, "  |cff5e6775·|r "))

        if showDMWhoBtn and ui.dmWhoBtn then
            if ui.dmWhoBtn._label then
                ui.dmWhoBtn._label:SetText(Actions.IsWhoPending() and "..." or "/who")
            end
            Widgets.SetActionButtonEnabled(ui.dmWhoBtn, true)
        end

        if bnInfo and not bnInfo.isOnline then
            ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, displayName .. " is currently offline on Battle.net")
        else
            ChatUI.ConfigureComposeBar("input", "Battle.net whisper " .. displayName .. " (Enter to send)...", false)
        end

        local syncColors = Store.GetSyncBlizzardChannelColors and Store.GetSyncBlizzardChannelColors() or false
        local bnetInHex = syncColors and Util.GetChannelColor("BNetWhisper") or "52c8ff"
        local bnetOutHex = syncColors and Util.GetChannelColor("BNetWhisperInform") or "82d8ff"
        local posBNetQuery, excludeBNetTerms = Util.ParseSearchQuery(state.threadSearchQuery)
        local bnetNeedle = posBNetQuery:lower()
        local hasBNetFilter = (bnetNeedle ~= "") or (#excludeBNetTerms > 0)
        local bnMsgs = Store.GetBNetConversation(val)
        local bnStartIdx = hasBNetFilter and 1 or math.max(1, #bnMsgs - MAX_RENDERED_MESSAGES + 1)
        for i = bnStartIdx, #bnMsgs do
            local m = bnMsgs[i]
            local body = tostring(m.m or "")
            local matchesSearch = (not hasBNetFilter) or Util.MatchesSearchQuery(body:lower(), bnetNeedle, excludeBNetTerms)
            if matchesSearch then
                local tsPrefix = Util.FormatChatTimestampPrefix(m.t)
                local linkified = Util.FormatChatText(body)
                local msgText, isHighlight = Util.HighlightText(linkified, posBNetQuery, "ffd84d")
                local senderDisplay = m.isOutgoing
                    and ("|cff" .. bnetOutHex .. "You|r")
                    or ("|cff" .. bnetInHex .. displayName .. "|r")
                local line = syncColors
                    and string.format("%s%s: |cff%s%s|r", tsPrefix, senderDisplay, m.isOutgoing and bnetOutHex or bnetInHex, msgText)
                    or string.format("%s%s: %s", tsPrefix, senderDisplay, msgText)
                table.insert(rendered, {
                    line = line,
                    isMatch = isHighlight,
                    timestamp = m.t,
                    senderName = m.isOutgoing and "You" or displayName,
                    rawText = body,
                    isBNet = true,
                    bnetKey = val,
                    msgRef = m,
                })
            end
        end

        appendPendingLines(rendered, "bnet", val)
        renderMessageLines(rendered, "No Battle.net whispers with " .. displayName .. " yet.\nType below to send a message.", true)
        return
    end

    -- Channel or All Chat
    if kind == "channel" and val == "System" then
        local chanColor = Util.GetChannelColor("System")
        ui.threadTitle:SetText("|cff" .. chanColor .. "#|r System")
        setThreadHeaderSub("|cff8c96a6Level ups, skills, emotes, /roll & system notices|r")
        ChatUI.ConfigureComposeBar("input", "Type /roll, /me, or /command...", false)

        local sysMsgs = Store.GetSystemMessages(state.threadSearchQuery)
        local sysStart = math.max(1, #sysMsgs - MAX_RENDERED_MESSAGES + 1)
        for i = sysStart, #sysMsgs do
            local s = sysMsgs[i]
            table.insert(rendered, formatSystemLine(s, s.kind == "defense", state.threadSearchQuery))
        end

        renderMessageLines(rendered, "No system messages recorded yet.\nLevel ups, skill ups, emotes, /roll results, and system notices will appear here.", true)
        return
    end

    if kind == "channel" and val == "Combat" then
        local chanColor = Util.GetChannelColor("Combat")
        ui.threadTitle:SetText("|cff" .. chanColor .. "#|r Rewards")
        setThreadHeaderSub("|cff8c96a6XP, loot, money, rep & honor|r")
        ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, "Rewards & progression feed (read-only)")

        local combatMsgs = Store.GetCombatMessages(state.threadSearchQuery)
        local posCombatQuery = Util.ParseSearchQuery(state.threadSearchQuery)
        local combatStart = math.max(1, #combatMsgs - MAX_RENDERED_MESSAGES + 1)
        for i = combatStart, #combatMsgs do
            local cm = combatMsgs[i]
            local tsPrefix = Util.FormatChatTimestampPrefix(cm.t)
            local rawBody = tostring(cm.m or "")
            local linkified = Util.FormatChatText(rawBody)
            local msgText, isMatch = Util.HighlightText(linkified, posCombatQuery, "ffd84d")
            local hex = COMBAT_KIND_COLORS[cm.kind] or "c8bfa8"
            table.insert(rendered, {
                line = string.format("%s|cff%s%s|r", tsPrefix, hex, msgText),
                isMatch = isMatch,
                timestamp = cm.t,
                rawText = rawBody,
            })
        end

        renderMessageLines(rendered, "No rewards recorded yet.\nXP, loot, money, reputation, and honor will appear here.", true)
        return
    end

    local channelId = nil
    local liveChannelShard = nil
    local liveChannelZone = nil
    ---@type string[]?
    local liveChannelZoneList = nil
    local isLocationScoped = false
    if kind == "channel" then
        channelId = Store.GetChannelId(val)
        local chanColor = Util.GetChannelColor(val)
        local joinedInfo = (val ~= "Local" and val ~= "Guild" and val ~= "Officer" and val ~= "System")
            and Actions.GetJoinedChannelInfo(val)
            or nil
        isLocationScoped = isLocationScopedChannel(val)
        if isLocationScoped then
            local currentZone = Util.SafeString((GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or nil)
            if val == "Local" then
                liveChannelZone = currentZone
            elseif joinedInfo then
                liveChannelZone = (joinedInfo.zone and joinedInfo.zone ~= "") and joinedInfo.zone or currentZone
            end
        end
        liveChannelShard = joinedInfo and joinedInfo.shard or nil
        local headerZoneSuffix = liveChannelZone and ("  |cff88d8a0· " .. liveChannelZone .. "|r") or ""
        local headerShardLabel = Util.FormatShardLabel(liveChannelShard)
        local headerShardSuffix = headerShardLabel and ("  |cff72b8cc· " .. headerShardLabel .. "|r") or ""
        ui.threadTitle:SetText("|cff" .. chanColor .. "#|r " .. val .. headerZoneSuffix .. headerShardSuffix)

        if val == "Local" then
            local isYell = (state.localSubMode == "YELL")
            local langName, isNonDefaultLang = nil, false
            if ChatUI.GetActiveSpokenLanguage then
                local _, lName, nonDef = ChatUI.GetActiveSpokenLanguage()
                langName, isNonDefaultLang = lName, nonDef
            end
            local langSuffix = (isNonDefaultLang and langName) and (" in " .. langName) or ""
            local locVerb = isYell and "Yell" or "Say"
            local locWhere = liveChannelZone and (" in " .. liveChannelZone) or " nearby"
            ChatUI.ConfigureComposeBar(
                "input",
                locVerb .. locWhere .. langSuffix .. " (Enter to send)...",
                true,
                locVerb,
                Util.GetChannelColor(locVerb)
            )
            setThreadHeaderSub(nil)
        else
            local joined = ChatUI.IsChannelCurrentlyJoined(val)
            local guildSub = nil
            if (val == "Guild" or val == "Officer") and Actions.GetGuildHeaderInfo then
                local gName, gOnline, gTotal, gMotd = Actions.GetGuildHeaderInfo()
                local gParts = {}
                if gName then
                    table.insert(gParts, "|cff40ff40<" .. gName .. ">|r")
                end
                if gTotal and gTotal > 0 then
                    table.insert(gParts, string.format("|cff9aa4b4%d/%d online|r", gOnline or 0, gTotal))
                end
                if gMotd and val == "Guild" then
                    local shortMotd = (#gMotd > 80) and (gMotd:sub(1, 77) .. "...") or gMotd
                    table.insert(gParts, "|cffd8ccb4" .. shortMotd .. "|r")
                end
                if #gParts > 0 then
                    guildSub = table.concat(gParts, "  |cff5e6775·|r ")
                end
                if val == "Guild" and ui.guildRosterBtn and gOnline and gOnline > 0 then
                    ui.guildRosterBtn:Show()
                    if ui.guildRosterBtn._label then
                        ui.guildRosterBtn._label:SetText("|cff40ff40Online (" .. gOnline .. ")|r")
                    end
                    ui._threadTitleRightAnchor = ui.guildRosterBtn
                    ui._threadTitleRightRelTop = "TOPLEFT"
                end
            end
            if joined then
                local targetLabel = liveChannelZone and (val .. " - " .. liveChannelZone) or val
                ChatUI.ConfigureComposeBar("input", "Message #" .. targetLabel .. " (Enter to send)...", false)
                setThreadHeaderSub(guildSub or (ns.CITY_ONLY_CHANNELS[val] and "|cff8c96a6Capital city channel|r" or nil))
            elseif ns.CITY_ONLY_CHANNELS[val] then
                ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, "Capital city channel (read-only outside cities) · Click any name to whisper")
                setThreadHeaderSub("|cff8c96a6Capital city channel · Read-only outside cities|r")
            elseif val == "Officer" and IsInGuild and IsInGuild() then
                ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, "Officer chat requires guild officer permissions")
                setThreadHeaderSub(guildSub)
            elseif val == "Guild" or val == "Officer" then
                ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, "You are not currently in a guild")
                setThreadHeaderSub(nil)
            else
                ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, "Not joined in #" .. val .. " (viewing saved history)", val)
                setThreadHeaderSub(nil)
            end
        end
    else
        if ChatUI.ValidateAllChatTarget then
            ChatUI.ValidateAllChatTarget()
        end
        ui.threadTitle:SetText("All Chat")
        setThreadHeaderSub(nil)
        local allLangSuffix = ""
        if (state.allChatTarget.chatType == "SAY" or state.allChatTarget.chatType == "YELL") and ChatUI.GetActiveSpokenLanguage then
            local _, langName, isNonDefaultLang = ChatUI.GetActiveSpokenLanguage()
            if isNonDefaultLang and langName then
                allLangSuffix = " in " .. langName
            end
        end
        ChatUI.ConfigureComposeBar(
            "input",
            "Message " .. state.allChatTarget.label .. allLangSuffix .. " (Enter to send)...",
            true,
            state.allChatTarget.label,
            state.allChatTarget.colorHex
        )
        liveChannelZone, liveChannelZoneList = getLiveAllChatZoneInfo()
    end

    local feedItems = {}
    if kind == "all" or channelId then
        feedItems = Store.GetFeed("all", channelId, nil, nil, state.threadSearchQuery, MAX_RENDERED_MESSAGES)
    end

    local posSearchQuery = Util.ParseSearchQuery(state.threadSearchQuery)
    local filterKeywords = Store.GetFilterKeywords and Store.GetFilterKeywords() or {}
    local hasContentFilter = #filterKeywords > 0
    local alertKeywords, alertSelfName = nil, nil
    if posSearchQuery == "" and Store.GetActiveAlertKeywords and Util.HighlightAlertKeywords then
        alertKeywords, alertSelfName = Store.GetActiveAlertKeywords()
    end

    local function formatFeedEntry(item)
        local p = Store.GetPlayer(item.playerKey)
        local displayName = (p and p.name) or item.playerKey
        local classFile = p and p.class or nil
        local tsPrefix = Util.FormatChatTimestampPrefix(item.t)
        local coloredSender = Util.ColorizeName(displayName, classFile)
        local isSelf = Util.IsSelfPlayer(item.playerKey, p)
        local fPip = (not isSelf) and Actions.FormatFriendPip(Actions.GetFriendInfo(item.playerKey, p)) or ""
        local senderLink = isSelf
            and coloredSender
            or (fPip .. string.format("|Hsquawkerplayer:%s|h%s|h", item.playerKey, coloredSender))
        local rawBody = tostring(item.m or "")
        local chName = Store.GetChannelName(item.c)
        local filteredBy = nil
        if hasContentFilter
            and not isSelf
            and Store.IsFilterablePublicChannel
            and Store.IsFilterablePublicChannel(chName)
            and Util.MatchAlertKeyword
        then
            filteredBy = Util.MatchAlertKeyword(rawBody, filterKeywords, nil)
        end
        local rawMsg = Util.FormatChatText(rawBody)
        local msgText, isMatch
        if posSearchQuery ~= "" then
            msgText, isMatch = Util.HighlightText(rawMsg, posSearchQuery, "ffd84d")
        elseif not isSelf and not filteredBy and (alertKeywords or alertSelfName) and Util.HighlightAlertKeywords then
            msgText, isMatch = Util.HighlightAlertKeywords(rawMsg, alertKeywords, alertSelfName, "ffaa33")
        else
            msgText, isMatch = rawMsg, false
        end
        local repeatSuffix = (item.repeatCount and item.repeatCount > 1)
            and (" |cffffd100(x" .. item.repeatCount .. ")|r")
            or ""

        local langPrefix = ""
        local msgLang = item.msg and item.msg.lang or nil
        if type(msgLang) == "string" and msgLang ~= "" then
            if item.msg and item.msg.langUnknown then
                langPrefix = "|cff9a9aa6[" .. msgLang .. "]|r "
                msgText = "|cff9a9aa6" .. msgText .. "|r"
            else
                langPrefix = "|cff76d6b8[" .. msgLang .. "]|r "
            end
        end

        local isYell = (chName == "Local" and item.msg and item.msg.sub == "Yell")
        local yellHex = isYell and Util.GetChannelColor("Yell") or nil
        if isYell and yellHex and not (item.msg and item.msg.langUnknown) then
            msgText = "|cff" .. yellHex .. msgText .. "|r"
        end

        local line
        if kind == "all" then
            local tagName = isYell and "Yell" or chName
            local chColor = isYell and yellHex or Util.GetChannelColor(chName)
            line = string.format("%s|cff%s[%s]|r %s: %s%s%s", tsPrefix, chColor, tagName, senderLink, langPrefix, msgText, repeatSuffix)
        else
            local zoneSuffix = ""
            if item.z then
                local zName = Store.GetZoneName(item.z)
                if zName then
                    zoneSuffix = "|cff7c8798(" .. zName .. ")|r "
                end
            end
            local yellPrefix = (isYell and yellHex) and ("|cff" .. yellHex .. "[Yell]|r ") or ""
            line = string.format("%s%s%s%s: %s%s%s", tsPrefix, zoneSuffix, yellPrefix, senderLink, langPrefix, msgText, repeatSuffix)
        end

        local itemIsLocationScoped = (kind == "all") and isLocationScopedChannel(chName) or isLocationScoped
        local entryZone = (itemIsLocationScoped and item.z) and Store.GetZoneName(item.z) or nil
        local sourceThreadId = nil
        if kind == "all" then
            if chName == "Guild" or chName == "Officer" then
                sourceThreadId = "channel:" .. chName
            elseif chName == "Whisper" then
                local dmPartner = isSelf and item.to or item.playerKey
                if type(dmPartner) == "string" and dmPartner ~= "" then
                    sourceThreadId = "dm:" .. dmPartner
                end
            elseif chName == "Party" or chName == "Raid" or chName == "Instance" then
                local recordedPartyThread = (type(item.msg) == "table" and type(item.msg.pt) == "string" and item.msg.pt ~= "")
                    and item.msg.pt
                    or nil
                if recordedPartyThread then
                    sourceThreadId = recordedPartyThread
                end
            end
        end

        return {
            line = line,
            isMatch = isMatch,
            filteredBy = filteredBy,
            repeatCount = item.repeatCount,
            timestamp = item.t,
            eventSeq = Util.GetEventSeq(item.msg),
            shard = (kind == "channel") and item.sh or nil,
            zone = entryZone,
            zoneChannel = (kind == "all" and entryZone) and chName or nil,
            senderKey = item.playerKey,
            senderName = displayName,
            rawText = rawBody,
            msgRef = item.msg,
            sourceThreadId = sourceThreadId,
        }
    end

    if kind == "all" then
        local sysMuted = Store.IsChatChannelMuted("System")
        local rawSys = Store.GetSystemMessages(state.threadSearchQuery)
        local bnetMsgs = Store.GetAllBNetMessages and Store.GetAllBNetMessages(state.threadSearchQuery, MAX_RENDERED_MESSAGES) or {}
        local syncColors = Store.GetSyncBlizzardChannelColors and Store.GetSyncBlizzardChannelColors() or false
        local bnetInHex = syncColors and Util.GetChannelColor("BNetWhisper") or "52c8ff"
        local bnetOutHex = syncColors and Util.GetChannelColor("BNetWhisperInform") or "82d8ff"
        local posBNetQuery = Util.ParseSearchQuery(state.threadSearchQuery)

        -- Keep at most the newest MAX_RENDERED_MESSAGES unmuted system/defense entries
        ---@type SquawkerSystemMessage[]
        local revSys = {}
        for i = #rawSys, 1, -1 do
            local s = rawSys[i]
            local include = false
            if s.kind == "defense" then
                include = not Store.IsChatChannelMuted(s.channel or "LocalDefense")
            elseif not sysMuted then
                include = true
            end
            if include then
                revSys[#revSys + 1] = s
                if #revSys >= MAX_RENDERED_MESSAGES then
                    break
                end
            end
        end

        -- Tail-merge the two already-sorted lists (revSys is newest-first, bnetMsgs is oldest-first)
        -- in O(MAX_RENDERED_MESSAGES) without re-sorting full histories
        ---@type table[]
        local extraItems = {}
        local si = 1
        local sn = #revSys
        local bi = #bnetMsgs
        local revMerged = {}
        while #revMerged < MAX_RENDERED_MESSAGES and (si <= sn or bi >= 1) do
            local pickBNet = false
            if bi >= 1 and si <= sn then
                local s = revSys[si]
                local bm = bnetMsgs[bi]
                local st = s.t or 0
                local bt = bm.t or 0
                if bt > st then
                    pickBNet = true
                elseif bt == st then
                    pickBNet = (Util.GetEventSeq(bm.msg) or 0) >= (Util.GetEventSeq(s) or 0)
                end
            elseif bi >= 1 then
                pickBNet = true
            end
            if pickBNet then
                local bm = bnetMsgs[bi]
                revMerged[#revMerged + 1] = { _extraKind = "bnet", t = bm.t or 0, msg = bm.msg, bnet = bm }
                bi = bi - 1
            else
                local s = revSys[si]
                revMerged[#revMerged + 1] = { _extraKind = "sys", t = s.t or 0, msg = s, sys = s }
                si = si + 1
            end
        end
        for i = #revMerged, 1, -1 do
            extraItems[#extraItems + 1] = revMerged[i]
        end

        local function formatExtraItem(ex)
            if ex._extraKind == "bnet" then
                local bm = ex.bnet
                local tsPrefix = Util.FormatChatTimestampPrefix(bm.t)
                local body = tostring(bm.m or "")
                local linkified = Util.FormatChatText(body)
                local msgText, isHighlight = Util.HighlightText(linkified, posBNetQuery, "ffd84d")
                local tag = "|cff" .. bnetInHex .. "[BNet]|r "
                local senderDisplay = bm.isOutgoing
                    and ("|cff" .. bnetOutHex .. "To " .. bm.displayName .. "|r")
                    or ("|cff" .. bnetInHex .. bm.displayName .. "|r")
                local line = syncColors
                    and string.format("%s%s%s: |cff%s%s|r", tsPrefix, tag, senderDisplay, bm.isOutgoing and bnetOutHex or bnetInHex, msgText)
                    or string.format("%s%s%s: %s", tsPrefix, tag, senderDisplay, msgText)
                return {
                    line = line,
                    isMatch = isHighlight,
                    timestamp = bm.t,
                    eventSeq = Util.GetEventSeq(bm.msg),
                    senderName = bm.isOutgoing and "You" or bm.displayName,
                    rawText = body,
                    isBNet = true,
                    bnetKey = bm.bnetKey,
                    isOutgoing = bm.isOutgoing,
                    msgRef = bm.msg,
                    sourceThreadId = "bnet:" .. bm.bnetKey,
                }
            end
            return formatSystemLine(ex.sys, true, state.threadSearchQuery)
        end

        if #extraItems > 0 then
            tailMergeFormatted(feedItems, extraItems, MAX_RENDERED_MESSAGES, formatFeedEntry, formatExtraItem, rendered)
        else
            local feedStart = math.max(1, #feedItems - MAX_RENDERED_MESSAGES + 1)
            for i = feedStart, #feedItems do
                table.insert(rendered, formatFeedEntry(feedItems[i]))
            end
        end
    elseif kind == "channel" and val == "Guild" and Store.GetGuildNotices then
        local notices = Store.GetGuildNotices(state.threadSearchQuery)
        if #notices > 0 then
            local function formatGuildNotice(n)
                local tsPrefix = Util.FormatChatTimestampPrefix(n.t)
                local rawBody = tostring(n.m or "")
                local linkified = Util.FormatChatText(rawBody)
                local msgText, isMatch = Util.HighlightText(linkified, posSearchQuery, "ffd84d")
                local line
                local isDing = (n.kind == "ding")
                if n.kind == "motd" then
                    line = string.format("%s|cff80ff80[MOTD]|r |cffd8ccb4%s|r", tsPrefix, msgText)
                elseif isDing then
                    line = string.format("%s|cffffd100[Ding!]|r %s", tsPrefix, msgText)
                else
                    line = string.format("%s|cffffd100[Achievement]|r |cffffe580%s|r", tsPrefix, msgText)
                end
                return {
                    line = line,
                    isMatch = isMatch,
                    timestamp = n.t,
                    senderKey = n.senderKey,
                    senderName = n.senderName,
                    rawText = rawBody,
                    isNotice = not isDing,
                    dingId = isDing and n.dingId or nil,
                }
            end
            tailMergeFormatted(feedItems, notices, MAX_RENDERED_MESSAGES, formatFeedEntry, formatGuildNotice, rendered)
            if ns.Ding and ns.Ding.FilterDuplicateNormalChatRows then
                ns.Ding.FilterDuplicateNormalChatRows(rendered)
            end
        else
            local feedStart = math.max(1, #feedItems - MAX_RENDERED_MESSAGES + 1)
            for i = feedStart, #feedItems do
                table.insert(rendered, formatFeedEntry(feedItems[i]))
            end
        end
    elseif kind == "channel" and Store.GetChannelAlerts then
        local alerts = Store.GetChannelAlerts(val, state.threadSearchQuery)
        if #alerts > 0 then
            tailMergeFormatted(feedItems, alerts, MAX_RENDERED_MESSAGES, formatFeedEntry, function(s)
                return formatSystemLine(s, false, state.threadSearchQuery)
            end, rendered)
        else
            local feedStart = math.max(1, #feedItems - MAX_RENDERED_MESSAGES + 1)
            for i = feedStart, #feedItems do
                table.insert(rendered, formatFeedEntry(feedItems[i]))
            end
        end
    else
        local feedStart = math.max(1, #feedItems - MAX_RENDERED_MESSAGES + 1)
        for i = feedStart, #feedItems do
            table.insert(rendered, formatFeedEntry(feedItems[i]))
        end
    end

    local liveZoneEnteredAt = nil
    local liveZoneEnteredSeq = nil
    local liveZoneHistory = nil
    if liveChannelZone and liveChannelZone ~= "" then
        if ChatUI.RecordLiveZone then
            ChatUI.RecordLiveZone(liveChannelZone, nil, liveChannelZoneList)
        end
        if state.liveZoneName == liveChannelZone then
            liveZoneEnteredAt = state.liveZoneEnteredAt
            liveZoneEnteredSeq = state.liveZoneEnteredSeq
        end
        liveZoneHistory = state.liveZoneHistory
    end

    local revealFiltered = state.showFilteredInThread and state.showFilteredInThread[state.activeThreadId] or false
    local filterMode = Store.GetFilterMode and Store.GetFilterMode() or "collapse"
    local filteredCount = 0
    rendered, filteredCount = ChatUI.ApplyContentFilter(rendered, filterMode, revealFiltered, liveZoneEnteredAt, liveZoneEnteredSeq, liveZoneHistory)

    if ui.filteredToggleBtn then
        if filteredCount > 0 then
            ui.filteredToggleBtn:Show()
            if ui.filteredToggleBtn._label then
                if revealFiltered then
                    ui.filteredToggleBtn._label:SetText("|cffffd100Hide (" .. filteredCount .. ")|r")
                else
                    ui.filteredToggleBtn._label:SetText("|cff9aa4b4" .. filteredCount .. " filtered|r")
                end
            end
            ui._threadTitleRightAnchor = ui.filteredToggleBtn
            ui._threadTitleRightRelTop = "TOPLEFT"
        else
            ui.filteredToggleBtn:Hide()
            if not (ui.guildRosterBtn and ui.guildRosterBtn:IsShown()) then
                ui._threadTitleRightAnchor = ui.threadSearchBox
                ui._threadTitleRightRelTop = "TOPLEFT"
            end
        end
        if ui.threadTitle and ui.threadHeader then
            local hasSub = (ui.threadSubWrap and ui.threadSubWrap:IsShown()) and true or false
            anchorThreadTitle(hasSub, ui._threadTitleRightAnchor or ui.threadSearchBox, "TOPLEFT")
        end
    end
    ChatUI.UpdateThreadSearchBoxWidth()

    local emptyMsg = (kind == "channel")
        and ("No saved messages in #" .. val .. " yet.")
        or "No messages recorded yet."
    local pendingZoneLabel = liveChannelZone
    if not pendingZoneLabel and kind == "channel" then
        local jInfo = (val ~= "Local" and val ~= "Guild" and val ~= "Officer" and val ~= "System")
            and Actions.GetJoinedChannelInfo(val)
            or nil
        if jInfo and type(jInfo.zone) == "string" and jInfo.zone ~= "" then
            pendingZoneLabel = jInfo.zone
        end
    end
    appendPendingLines(rendered, kind, val, liveChannelZone, pendingZoneLabel)
    renderMessageLines(rendered, emptyMsg, true, liveChannelShard, liveChannelZone, liveChannelZoneList, liveZoneEnteredAt, liveZoneEnteredSeq, liveZoneHistory)
end

function ChatUI.UpdateThreadSearchBoxWidth()
    if not ui.threadSearchBox or not ui.threadHeader then
        return
    end
    local headerW = ui.threadHeader:GetWidth() or 0
    if headerW <= 0 then
        ui.threadSearchBox:SetWidth(180)
        return
    end
    local leftChromeW = 8
    if ui.sidebarToggleBtn and ui.sidebarToggleBtn:IsShown() then
        leftChromeW = 6 + (ui.sidebarToggleBtn:GetWidth() or 22) + 6
    end
    local extraBtnW = 0
    local hasRightNeighbor = false
    if ui.filteredToggleBtn and ui.filteredToggleBtn:IsShown() then
        extraBtnW = extraBtnW + (ui.filteredToggleBtn:GetWidth() or 74) + 4
    elseif ui.guildRosterBtn and ui.guildRosterBtn:IsShown() then
        extraBtnW = extraBtnW + (ui.guildRosterBtn:GetWidth() or 74) + 4
    end
    if ui.dmProfileBtn and ui.dmProfileBtn:IsShown() then
        extraBtnW = extraBtnW + (ui.dmProfileBtn:GetWidth() or 54) + 4
        hasRightNeighbor = true
    end
    if ui.dmWhoBtn and ui.dmWhoBtn:IsShown() then
        extraBtnW = extraBtnW + (ui.dmWhoBtn:GetWidth() or 42) + 4
        hasRightNeighbor = true
    end
    if ui.dmWhisperBtn and ui.dmWhisperBtn:IsShown() then
        extraBtnW = extraBtnW + (ui.dmWhisperBtn:GetWidth() or 56) + 4
        hasRightNeighbor = true
    end
    if ui.partyActionsBtn and ui.partyActionsBtn:IsShown() then
        extraBtnW = extraBtnW + (ui.partyActionsBtn:GetWidth() or 74) + 4
        hasRightNeighbor = true
    end
    if ui.partyVoiceMuteBtn and ui.partyVoiceMuteBtn:IsShown() then
        extraBtnW = extraBtnW + (ui.partyVoiceMuteBtn:GetWidth() or 44) + 4
        hasRightNeighbor = true
    end
    if ui.partyVoiceDeafBtn and ui.partyVoiceDeafBtn:IsShown() then
        extraBtnW = extraBtnW + (ui.partyVoiceDeafBtn:GetWidth() or 40) + 4
        hasRightNeighbor = true
    end
    local rightChromeW = 6 + extraBtnW + (hasRightNeighbor and 2 or 0)
    local titleGap = 8
    local availW = headerW - leftChromeW - titleGap - rightChromeW

    local measuredTitleW = 0
    if ui.threadTitle then
        if ui.threadTitle.GetUnboundedStringWidth then
            measuredTitleW = ui.threadTitle:GetUnboundedStringWidth() or 0
        elseif ui.threadTitle.GetStringWidth then
            measuredTitleW = ui.threadTitle:GetStringWidth() or 0
        end
    end
    local minTitleW = (measuredTitleW > 0)
        and math.max(96, math.ceil(measuredTitleW) + 4)
        or (hasRightNeighbor and 160 or 110)

    local MIN_USABLE_SEARCH_WIDTH = 72
    local COMPACT_SEARCH_THRESHOLD = 128
    local kind = ChatUI.ParseThreadId and ChatUI.ParseThreadId(state.activeThreadId) or "all"
    local isPartyThread = (kind == "party")
    local hasQuery = type(state.threadSearchQuery) == "string" and state.threadSearchQuery ~= ""
    local searchFocused = (ui.threadSearchBox.editBox and ui.threadSearchBox.editBox.HasFocus and ui.threadSearchBox.editBox:HasFocus()) and true or false

    if not isPartyThread and ui.partySearchBtn then
        if availW < COMPACT_SEARCH_THRESHOLD and not state.partySearchOpen and not hasQuery and not searchFocused then
            ui._compactHeaderSearch = true
            ui.threadSearchBox:Hide()
            ui.partySearchBtn:ClearAllPoints()
            if (kind == "dm" or kind == "bnet") and ui.dmWhisperBtn and ui.dmWhisperBtn:IsShown() then
                ui.partySearchBtn:SetPoint("RIGHT", ui.dmWhisperBtn, "LEFT", -4, 0)
            elseif (kind == "dm" or kind == "bnet") and ui.dmWhoBtn and ui.dmWhoBtn:IsShown() then
                ui.partySearchBtn:SetPoint("RIGHT", ui.dmWhoBtn, "LEFT", -4, 0)
            elseif (kind == "dm" or kind == "bnet") and ui.dmProfileBtn and ui.dmProfileBtn:IsShown() then
                ui.partySearchBtn:SetPoint("RIGHT", ui.dmProfileBtn, "LEFT", -4, 0)
            else
                ui.partySearchBtn:SetPoint("TOPRIGHT", ui.threadHeader, "TOPRIGHT", -6, -5)
            end
            ui.partySearchBtn:Show()
            if ui.threadTitle then
                local hasSub = (ui.threadSubWrap and ui.threadSubWrap:IsShown()) and true or false
                ui._threadTitleRightAnchor = ui.partySearchBtn
                ui._threadTitleRightRelTop = "TOPLEFT"
                anchorThreadTitle(hasSub, ui.partySearchBtn, "TOPLEFT")
            end
            return
        elseif ui._compactHeaderSearch then
            ui._compactHeaderSearch = false
            ui.partySearchBtn:Hide()
            ui.threadSearchBox:Show()
            if ui.threadTitle then
                local hasSub = (ui.threadSubWrap and ui.threadSubWrap:IsShown()) and true or false
                local rightAnchor = (ui.filteredToggleBtn and ui.filteredToggleBtn:IsShown()) and ui.filteredToggleBtn
                    or ((ui.guildRosterBtn and ui.guildRosterBtn:IsShown()) and ui.guildRosterBtn)
                    or ui.threadSearchBox
                ui._threadTitleRightAnchor = rightAnchor
                ui._threadTitleRightRelTop = "TOPLEFT"
                anchorThreadTitle(hasSub, rightAnchor, "TOPLEFT")
            end
        end
    end

    local hardMax = math.max(MIN_USABLE_SEARCH_WIDTH, math.floor(availW - 80))
    local softMax = math.floor(availW - minTitleW)
    local target = math.floor(headerW * 0.36)
    local desired = math.max(96, math.min(240, softMax, target))
    local width = math.max(MIN_USABLE_SEARCH_WIDTH, math.min(hardMax, desired))
    ui.threadSearchBox:SetWidth(width)
end

---@param rightPane Frame
function ChatUI.BuildConversationPane(rightPane)
    local threadHeader = CreateFrame("Frame", nil, rightPane)
    threadHeader:SetPoint("TOPLEFT", rightPane, "TOPLEFT", 0, 0)
    threadHeader:SetPoint("TOPRIGHT", rightPane, "TOPRIGHT", 0, 0)
    threadHeader:SetHeight(ChatUI.HEADER_HEIGHT)
    Widgets.StylePanel(threadHeader, Theme.HEADER_BG, Theme.BORDER_SUBTLE)
    ui.threadHeader = threadHeader

    local sidebarToggleBtn = CreateFrame("Button", nil, threadHeader) --[[@as SquawkerStyledButton]]
    sidebarToggleBtn:SetSize(22, 20)
    sidebarToggleBtn:SetPoint("TOPLEFT", threadHeader, "TOPLEFT", 6, -5)
    Widgets.StylePanel(sidebarToggleBtn, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    local toggleIcon = Widgets.CreateChevronTexture(sidebarToggleBtn, 10, "left")
    toggleIcon:SetPoint("CENTER", sidebarToggleBtn, "CENTER", -1, 1)
    if toggleIcon.SetVertexColor then
        toggleIcon:SetVertexColor(0.84, 0.72, 0.44, 0.95)
    end
    sidebarToggleBtn._icon = toggleIcon

    local toggleUnread = sidebarToggleBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    toggleUnread:SetPoint("LEFT", toggleIcon, "RIGHT", 3, 0)
    toggleUnread:SetJustifyH("LEFT")
    toggleUnread:SetTextColor(1.0, 0.84, 0.25)
    toggleUnread:Hide()
    sidebarToggleBtn._unreadLabel = toggleUnread

    sidebarToggleBtn:SetScript("OnEnter", function(self)
        Widgets.SetColor(self._bg, Theme.CONTROL_HOVER)
        if self._icon and self._icon.SetVertexColor then
            self._icon:SetVertexColor(1.0, 0.90, 0.54, 1.0)
        end
    end)
    sidebarToggleBtn:SetScript("OnLeave", function(self)
        Widgets.SetColor(self._bg, Theme.CONTROL_BG)
        if self._icon and self._icon.SetVertexColor then
            self._icon:SetVertexColor(0.84, 0.72, 0.44, 0.95)
        end
    end)
    sidebarToggleBtn:SetScript("OnClick", function()
        Util.PlayUISound("click")
        if ChatWindow.ToggleSidebar then
            ChatWindow.ToggleSidebar()
        end
    end)
    Widgets.AttachTooltip(
        sidebarToggleBtn,
        function()
            local collapsed = Store.GetChatSidebarCollapsed and Store.GetChatSidebarCollapsed() or false
            return collapsed and "Expand Sidebar" or "Collapse Sidebar"
        end,
        function()
            local collapsed = Store.GetChatSidebarCollapsed and Store.GetChatSidebarCollapsed() or false
            if not collapsed then
                return "Hides the left channel/DM sidebar to give the conversation pane full width."
            end
            local totalUnread = Store.GetTotalUnread and Store.GetTotalUnread() or 0
            local activeUnread = (state.activeThreadId and Store.GetUnread) and Store.GetUnread(state.activeThreadId) or 0
            local otherUnread = math.max(0, totalUnread - activeUnread)
            if otherUnread > 0 then
                return "Shows the left channel/DM sidebar (" .. tostring(otherUnread) .. " unread in other threads)."
            end
            return "Shows the left channel/DM sidebar."
        end
    )
    ui.sidebarToggleBtn = sidebarToggleBtn

    ui.threadSearchBox = Widgets.CreateSearchBox(threadHeader, "Filter (-exclude)...", function(text)
        state.threadSearchQuery = text
        ChatUI.RenderActiveConversation()
    end, 0.15)
    ui.threadSearchBox:SetSize(180, 20)
    ui.threadSearchBox:SetPoint("TOPRIGHT", threadHeader, "TOPRIGHT", -6, -5)
    if ui.threadSearchBox.editBox and ui.threadSearchBox.editBox.HookScript then
        ui.threadSearchBox.editBox:HookScript("OnEditFocusLost", function(self)
            if state.partySearchOpen and (self:GetText() or "") == "" and (state.threadSearchQuery or "") == "" then
                state.partySearchOpen = false
                ChatUI.RenderActiveConversation()
            end
        end)
    end
    if ui.threadSearchBox.clearBtn and ui.threadSearchBox.clearBtn.HookScript then
        ui.threadSearchBox.clearBtn:HookScript("OnClick", function()
            if state.partySearchOpen then
                state.threadSearchQuery = ""
                state.partySearchOpen = false
                ChatUI.RenderActiveConversation()
            end
        end)
    end

    local partySearchBtn = CreateFrame("Button", nil, threadHeader) --[[@as SquawkerStyledButton]]
    partySearchBtn:SetSize(22, 20)
    partySearchBtn:SetPoint("TOPRIGHT", threadHeader, "TOPRIGHT", -6, -5)
    Widgets.StylePanel(partySearchBtn, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)
    local partySearchIcon = partySearchBtn:CreateTexture(nil, "ARTWORK")
    partySearchIcon:SetSize(11, 11)
    partySearchIcon:SetPoint("CENTER", partySearchBtn, "CENTER", 0, 0)
    partySearchIcon:SetTexture(Theme.SEARCH_ICON_TEXTURE)
    partySearchIcon:SetVertexColor(0.84, 0.72, 0.44, 0.92)
    partySearchBtn._icon = partySearchIcon
    partySearchBtn:SetScript("OnEnter", function(self)
        Widgets.SetColor(self._bg, Theme.CONTROL_HOVER)
        if self._icon and self._icon.SetVertexColor then
            self._icon:SetVertexColor(1.0, 0.88, 0.40, 1.0)
        end
    end)
    partySearchBtn:SetScript("OnLeave", function(self)
        Widgets.SetColor(self._bg, Theme.CONTROL_BG)
        if self._icon and self._icon.SetVertexColor then
            self._icon:SetVertexColor(0.84, 0.72, 0.44, 0.92)
        end
    end)
    partySearchBtn:SetScript("OnClick", function()
        Util.PlayUISound("click")
        state.partySearchOpen = true
        ChatUI.RenderActiveConversation()
        if ui.threadSearchBox and ui.threadSearchBox.editBox then
            ui.threadSearchBox.editBox:SetFocus()
        end
    end)
    partySearchBtn:Hide()
    Widgets.AttachTooltip(partySearchBtn, "Filter Party Chat", "Click to search or filter messages in this party (use -word to exclude).")
    ui.partySearchBtn = partySearchBtn

    ui.filteredToggleBtn = Widgets.CreateActionButton(threadHeader, "0 filtered", function()
        local tid = state.activeThreadId
        if not tid then
            return
        end
        state.showFilteredInThread = state.showFilteredInThread or {}
        state.showFilteredInThread[tid] = not state.showFilteredInThread[tid]
        ChatUI.RenderActiveConversation()
    end)
    ui.filteredToggleBtn:SetSize(74, 20)
    ui.filteredToggleBtn:SetPoint("RIGHT", ui.threadSearchBox, "LEFT", -4, 0)
    ui.filteredToggleBtn:Hide()
    Widgets.AttachTooltip(ui.filteredToggleBtn, "Filtered Messages", "Click to temporarily show or re-hide messages matched by your Chat filter keywords in this thread.")

    local GUILD_ROSTER_PAGE_SIZE = 20
    local function openGuildRosterMenu(page)
        local members = Actions.GetOnlineGuildMembers and Actions.GetOnlineGuildMembers() or {}
        local total = #members
        if total == 0 then
            return
        end
        local totalPages = math.max(1, math.ceil(total / GUILD_ROSTER_PAGE_SIZE))
        local curPage = math.max(1, math.min(totalPages, tonumber(page) or 1))
        local startIdx = ((curPage - 1) * GUILD_ROSTER_PAGE_SIZE) + 1
        local endIdx = math.min(total, startIdx + GUILD_ROSTER_PAGE_SIZE - 1)

        ---@type SquawkerContextMenuItem[]
        local items = {}
        for i = startIdx, endIdx do
            local m = members[i]
            local isSelf = Util.IsSelfPlayer(m.key, nil)
            local nameStr = Util.ColorizeName(m.name, m.class)
            local metaParts = {}
            if m.level then
                table.insert(metaParts, tostring(m.level))
            end
            if m.zone then
                table.insert(metaParts, m.zone)
            end
            local metaSuffix = (#metaParts > 0) and ("  |cff8c96a6" .. table.concat(metaParts, " · ") .. "|r") or ""
            table.insert(items, {
                label = nameStr .. metaSuffix,
                disabled = isSelf,
                onClick = function()
                    if not isSelf then
                        ChatWindow.OpenDM(m.key)
                    end
                end,
            })
        end
        if totalPages > 1 then
            table.insert(items, { isDivider = true })
            if curPage > 1 then
                table.insert(items, {
                    label = string.format("< Previous (%d/%d)", curPage - 1, totalPages),
                    color = Theme.TEXT_GOLD,
                    onClick = function()
                        openGuildRosterMenu(curPage - 1)
                    end,
                })
            end
            if curPage < totalPages then
                table.insert(items, {
                    label = string.format("Next (%d/%d) >", curPage + 1, totalPages),
                    color = Theme.TEXT_GOLD,
                    onClick = function()
                        openGuildRosterMenu(curPage + 1)
                    end,
                })
            end
        end
        if ns.UI and ns.UI.MainWindow and ns.UI.SocialView then
            table.insert(items, { isDivider = true })
            table.insert(items, {
                label = "Open Guild Roster...",
                color = Theme.TEXT_GOLD,
                onClick = function()
                    ns.UI.MainWindow.OpenTab("social")
                    if ns.UI.SocialView.SetSubTab then
                        ns.UI.SocialView.SetSubTab("guild")
                    end
                end,
            })
        end
        local heading = (totalPages > 1)
            and string.format("Guild Online (%d-%d of %d)", startIdx, endIdx, total)
            or ("Guild Online (" .. total .. ")")
        Widgets.ShowContextMenu(heading, items, { anchor = ui.guildRosterBtn })
    end

    ui.guildRosterBtn = Widgets.CreateActionButton(threadHeader, "Online", function()
        openGuildRosterMenu(1)
    end)
    ui.guildRosterBtn:SetSize(74, 20)
    ui.guildRosterBtn:SetPoint("RIGHT", ui.threadSearchBox, "LEFT", -4, 0)
    ui.guildRosterBtn:Hide()
    Widgets.AttachTooltip(ui.guildRosterBtn, "Online Guild Members", "Click to view online guild members and jump straight into a DM.")

    ui.dmProfileBtn = Widgets.CreateActionButton(threadHeader, "Profile", function()
        local kind, val = ChatUI.ParseThreadId(state.activeThreadId)
        if kind == "dm" and ns.UI and ns.UI.OpenPlayerProfile then
            ns.UI.OpenPlayerProfile(val)
        elseif kind == "bnet" and ns.UI and ns.UI.OpenPlayerProfile and Actions.ResolveBNetFriendPlayerKey then
            local thread = Store.GetBNetThread(val)
            local bnInfo = Actions.GetBNetFriendInfo(val, thread and thread.lastAccountID or nil)
            local profileKey = Actions.ResolveBNetFriendPlayerKey(bnInfo)
            if profileKey and profileKey ~= "" then
                ns.UI.OpenPlayerProfile(profileKey)
            end
        end
    end)
    ui.dmProfileBtn:SetSize(54, 22)
    ui.dmProfileBtn:SetPoint("TOPRIGHT", threadHeader, "TOPRIGHT", -6, -4)
    ui.dmProfileBtn:Hide()
    Widgets.AttachTooltip(ui.dmProfileBtn, "Player Profile", "Open this player's standalone profile & history window.")

    ui.dmWhoBtn = Widgets.CreateActionButton(threadHeader, "/who", function()
        local kind, val = ChatUI.ParseThreadId(state.activeThreadId)
        if kind == "dm" then
            local started = Actions.LookupWho(val, Store.GetPlayer(val), function()
                ChatWindow.Refresh()
            end)
            if started and ui.dmWhoBtn._label then
                ui.dmWhoBtn._label:SetText("...")
            end
        elseif kind == "bnet" and Actions.ResolveBNetFriendPlayerKey then
            local thread = Store.GetBNetThread(val)
            local bnInfo = Actions.GetBNetFriendInfo(val, thread and thread.lastAccountID or nil)
            local profileKey, isLocalRealm = Actions.ResolveBNetFriendPlayerKey(bnInfo)
            if profileKey and profileKey ~= "" and isLocalRealm then
                local started = Actions.LookupWho(profileKey, Store.GetPlayer(profileKey), function()
                    ChatWindow.Refresh()
                end)
                if started and ui.dmWhoBtn._label then
                    ui.dmWhoBtn._label:SetText("...")
                end
            end
        end
    end)
    ui.dmWhoBtn:SetSize(42, 22)
    ui.dmWhoBtn:SetPoint("RIGHT", ui.dmProfileBtn, "LEFT", -4, 0)
    ui.dmWhoBtn:Hide()
    Widgets.AttachTooltip(ui.dmWhoBtn, "Live /who", function()
        local kind, val = ChatUI.ParseThreadId(state.activeThreadId)
        if kind == "dm" then
            local pr = Actions.GetPlayerPresence(val, Store.GetPlayer(val))
            if pr.status == "offline" and pr.isLive then
                return "Unavailable while this character is offline."
            end
        end
        return "Query this player's level, guild, and current zone."
    end)

    ui.dmWhisperBtn = Widgets.CreateActionButton(threadHeader, "Whisper", function()
        local kind, val = ChatUI.ParseThreadId(state.activeThreadId)
        if kind == "bnet" and ChatWindow.OpenDM and Actions.ResolveBNetFriendPlayerKey then
            local thread = Store.GetBNetThread(val)
            local bnInfo = Actions.GetBNetFriendInfo(val, thread and thread.lastAccountID or nil)
            if bnInfo and Actions.IsBNetFriendOppositeFaction and Actions.IsBNetFriendOppositeFaction(bnInfo) then
                return
            end
            local profileKey = Actions.ResolveBNetFriendPlayerKey(bnInfo)
            if profileKey and profileKey ~= "" then
                ChatWindow.OpenDM(profileKey)
            end
        end
    end)
    ui.dmWhisperBtn:SetSize(56, 22)
    ui.dmWhisperBtn:SetPoint("RIGHT", ui.dmWhoBtn, "LEFT", -4, 0)
    ui.dmWhisperBtn:Hide()
    Widgets.AttachTooltip(ui.dmWhisperBtn, "Whisper Character", function()
        local kind, val = ChatUI.ParseThreadId(state.activeThreadId)
        if kind == "bnet" then
            local thread = Store.GetBNetThread(val)
            local bnInfo = Actions.GetBNetFriendInfo(val, thread and thread.lastAccountID or nil)
            if bnInfo and Actions.IsBNetFriendOppositeFaction and Actions.IsBNetFriendOppositeFaction(bnInfo) then
                return "Cannot whisper an opposite-faction character in-game (use Battle.net DM instead)."
            end
            if bnInfo and type(bnInfo.characterName) == "string" and bnInfo.characterName ~= "" then
                return "Open an in-game character whisper DM with " .. bnInfo.characterName .. "."
            end
        end
        return "Open an in-game character whisper DM with this friend's WoW character."
    end)

    local function getViewedActiveParty()
        if type(state.activeThreadId) ~= "string" then
            return nil
        end
        local tKind, tVal = ChatUI.ParseThreadId(state.activeThreadId)
        if tKind == "party" and tVal ~= "" then
            local viewedParty = Store.GetPartyById and Store.GetPartyById(tVal) or nil
            if viewedParty and viewedParty.active then
                return viewedParty
            end
        end
        return nil
    end

    local function resetPartyRunNow()
        state.confirmPartyReset = false
        state.expandedPartyLoot = {}
        state.expandedPartyStats = {}
        state.partyStatsSessionKey = "overall"
        state.lastPartyAwardsResult = nil
        local viewedParty = getViewedActiveParty()
        if Actions.ResetPartyRun then
            Actions.ResetPartyRun(viewedParty and viewedParty.id or nil)
        end
        ChatWindow.Refresh()
    end

    local function leaveViewedPartyNow()
        state.confirmPartyLeave = false
        local viewedParty = getViewedActiveParty()
        local leaveCategory = (viewedParty and type(viewedParty.category) == "number") and viewedParty.category or nil
        Actions.LeaveGroup(leaveCategory)
    end

    local function openPartyActionsMenu()
        Widgets.ShowContextMenu("Group Actions", ChatUI.BuildPartyActionsMenuItems(), {
            anchor = ui.partyActionsBtn,
            alignRight = true,
        })
    end

    ---@param includeBack? boolean
    ---@return SquawkerContextMenuItem[]
    function ChatUI.BuildPartyPullMenuItems(includeBack)
        ---@type SquawkerContextMenuItem[]
        local items = {}
        if includeBack then
            table.insert(items, {
                label = "< Back to Group Actions",
                color = Theme.TEXT_GOLD,
                onClick = openPartyActionsMenu,
            })
            table.insert(items, { isDivider = true })
        end
        table.insert(items, { label = "Pull in 5s", onClick = function() Actions.DoPullCountdown(5) end })
        table.insert(items, { label = "Pull in 10s", onClick = function() Actions.DoPullCountdown(10) end })
        table.insert(items, { label = "Pull in 15s", onClick = function() Actions.DoPullCountdown(15) end })
        table.insert(items, { isDivider = true })
        table.insert(items, { label = "Cancel Countdown", color = Theme.DANGER, onClick = function() Actions.DoPullCountdown(0) end })
        return items
    end

    local PARTY_QUESTS_PAGE_SIZE = 15

    ---@param q SquawkerShareableQuest
    ---@return string
    local function formatQuestMenuLabel(q)
        local prefix = ""
        if type(q.level) == "number" and q.level > 0 then
            local hex = "ffd100"
            if GetQuestDifficultyColor then
                local okC, c = pcall(GetQuestDifficultyColor, q.level)
                if okC and type(c) == "table" and not Util.HasSecret(c.r, c.g, c.b)
                    and type(c.r) == "number" and type(c.g) == "number" and type(c.b) == "number"
                then
                    local r = math.max(0, math.min(255, math.floor(c.r * 255 + 0.5)))
                    local g = math.max(0, math.min(255, math.floor(c.g * 255 + 0.5)))
                    local b = math.max(0, math.min(255, math.floor(c.b * 255 + 0.5)))
                    hex = string.format("%02x%02x%02x", r, g, b)
                end
            end
            local tag = (type(q.tagSuffix) == "string" and q.tagSuffix ~= "") and q.tagSuffix or ""
            prefix = string.format("|cff%s[%d%s]|r ", hex, math.floor(q.level), tag)
        end
        return prefix .. q.title .. (q.isOnMap and "  |cff7c8798(Here)|r" or "")
    end

    local openPartyQuestsMenu

    ---@param includeBack? boolean
    ---@param page? integer
    ---@param onPageChange? fun(nextPage: integer)
    ---@return SquawkerContextMenuItem[] items, string heading
    function ChatUI.BuildPartyQuestsMenuItems(includeBack, page, onPageChange)
        local quests = Actions.GetShareableQuests and Actions.GetShareableQuests() or {}
        local total = #quests
        local autoAccept = Store.GetAutoAcceptSharedQuests and Store.GetAutoAcceptSharedQuests() or false
        local autoAcceptItem = {
            label = (autoAccept and "[x] " or "[ ] ") .. "Auto-accept Shared Quests",
            onClick = function()
                if Store.SetAutoAcceptSharedQuests then
                    Store.SetAutoAcceptSharedQuests(not autoAccept)
                    if ns.UI and ns.UI.SettingsWindow and ns.UI.SettingsWindow.Refresh then
                        ns.UI.SettingsWindow.Refresh()
                    end
                end
            end,
        }

        ---@type SquawkerContextMenuItem[]
        local items = {}
        if includeBack then
            table.insert(items, {
                label = "< Back to Group Actions",
                color = Theme.TEXT_GOLD,
                onClick = openPartyActionsMenu,
            })
            table.insert(items, { isDivider = true })
        end

        if total == 0 then
            table.insert(items, { label = "No shareable quests in your quest log", disabled = true })
            table.insert(items, { isDivider = true })
            table.insert(items, autoAcceptItem)
            return items, "Share Quests"
        end

        local onMapCount = 0
        for i = 1, total do
            if quests[i].isOnMap then
                onMapCount = onMapCount + 1
            end
        end
        table.insert(items, {
            label = "Share All Shareable Quests (" .. total .. ")",
            color = Theme.GOLD_HIGHLIGHT,
            onClick = function()
                if Actions.ShareAllQuestsWithParty then
                    Actions.ShareAllQuestsWithParty(false)
                end
            end,
        })
        if onMapCount > 0 and onMapCount < total then
            table.insert(items, {
                label = "Share Current Zone Quests (" .. onMapCount .. ")",
                onClick = function()
                    if Actions.ShareAllQuestsWithParty then
                        Actions.ShareAllQuestsWithParty(true)
                    end
                end,
            })
        end
        table.insert(items, { isDivider = true })

        local totalPages = math.max(1, math.ceil(total / PARTY_QUESTS_PAGE_SIZE))
        local curPage = math.max(1, math.min(totalPages, tonumber(page) or 1))
        local startIdx = ((curPage - 1) * PARTY_QUESTS_PAGE_SIZE) + 1
        local endIdx = math.min(total, startIdx + PARTY_QUESTS_PAGE_SIZE - 1)

        for i = startIdx, endIdx do
            local q = quests[i]
            table.insert(items, {
                label = formatQuestMenuLabel(q),
                onClick = function()
                    if Actions.ShareQuestWithParty then
                        Actions.ShareQuestWithParty(q.questID, q.title)
                    end
                end,
            })
        end

        if totalPages > 1 then
            local switchPage = onPageChange or openPartyQuestsMenu
            table.insert(items, { isDivider = true })
            if curPage > 1 then
                table.insert(items, {
                    label = string.format("< Previous (%d/%d)", curPage - 1, totalPages),
                    color = Theme.TEXT_GOLD,
                    onClick = function()
                        if switchPage then
                            switchPage(curPage - 1)
                        end
                    end,
                })
            end
            if curPage < totalPages then
                table.insert(items, {
                    label = string.format("Next (%d/%d) >", curPage + 1, totalPages),
                    color = Theme.TEXT_GOLD,
                    onClick = function()
                        if switchPage then
                            switchPage(curPage + 1)
                        end
                    end,
                })
            end
        end

        table.insert(items, { isDivider = true })
        table.insert(items, autoAcceptItem)
        local heading = (totalPages > 1)
            and string.format("Share Quests (%d-%d of %d)", startIdx, endIdx, total)
            or ("Share Quests (" .. total .. ")")
        return items, heading
    end

    ---@param page? integer
    openPartyQuestsMenu = function(page)
        local questItems, heading = ChatUI.BuildPartyQuestsMenuItems(true, page, openPartyQuestsMenu)
        Widgets.ShowContextMenu(heading, questItems, {
            anchor = ui.partyActionsBtn,
            alignRight = true,
        })
    end

    ---@return SquawkerContextMenuItem[]
    function ChatUI.BuildPartyActionsMenuItems()
        local viewedParty = getViewedActiveParty()
        local isRaid = (viewedParty and viewedParty.isRaid) and true or false
        local canManage = Actions.CanManageGroup and Actions.CanManageGroup() or false
        local quests = Actions.GetShareableQuests and Actions.GetShareableQuests() or {}
        local voiceAvailable = Actions.IsVoiceAvailable and Actions.IsVoiceAvailable() or false
        local inVoice = voiceAvailable and Actions.IsInPartyVoice and Actions.IsInPartyVoice() or false
        local voicePending = voiceAvailable and (not inVoice) and Actions.IsVoiceJoinPending and Actions.IsVoiceJoinPending() or false
        local voiceMuted = inVoice and Actions.IsVoiceMuted and Actions.IsVoiceMuted() or false
        local voiceDeaf = inVoice and Actions.IsVoiceDeafened and Actions.IsVoiceDeafened() or false
        local resetInst = Actions.IsResetOnNewInstanceEnabled and Actions.IsResetOnNewInstanceEnabled() or false

        ---@type SquawkerContextMenuItem[]
        local items = {}

        if canManage then
            if Actions.DoReadyCheck then
                table.insert(items, {
                    label = "Start Ready Check",
                    color = Theme.GOLD_HIGHLIGHT,
                    onClick = function()
                        Actions.DoReadyCheck()
                    end,
                })
            end
            if Actions.DoPullCountdown then
                table.insert(items, {
                    label = "Pull Countdown (10s)",
                    onClick = function()
                        Actions.DoPullCountdown(10)
                    end,
                })
                table.insert(items, {
                    label = "Pull Timer Options >",
                    onClick = function()
                        Widgets.ShowContextMenu("Pull Countdown", ChatUI.BuildPartyPullMenuItems(true), {
                            anchor = ui.partyActionsBtn,
                            alignRight = true,
                        })
                    end,
                })
            end
            if Actions.DoRolePoll then
                table.insert(items, {
                    label = "Start Role Poll",
                    onClick = function()
                        Actions.DoRolePoll()
                    end,
                })
            end
            if #items > 0 then
                table.insert(items, { isDivider = true })
            end
        end

        table.insert(items, {
            label = (#quests > 0) and ("Share Quests (" .. #quests .. ") >") or "Share Quests >",
            onClick = function()
                openPartyQuestsMenu(1)
            end,
        })
        local syncState = Actions.GetPartySyncState and Actions.GetPartySyncState() or nil
        if syncState then
            if syncState.exists then
                if syncState.canStop and Actions.StopPartySync then
                    table.insert(items, {
                        label = "|cff40ff40Stop Party Sync|r",
                        onClick = function()
                            Actions.StopPartySync()
                        end,
                    })
                else
                    table.insert(items, {
                        label = "|cff40ff40Party Sync Active|r",
                        disabled = true,
                    })
                end
            elseif syncState.canStart and Actions.StartPartySync then
                table.insert(items, {
                    label = "Start Party Sync",
                    color = Theme.GOLD_HIGHLIGHT,
                    onClick = function()
                        Actions.StartPartySync()
                    end,
                })
            end
        end
        table.insert(items, { isDivider = true })

        if voiceAvailable then
            if inVoice then
                local count = Actions.GetPartyVoiceMemberCount and Actions.GetPartyVoiceMemberCount() or 0
                local suffix = count > 0 and (" (" .. count .. ")") or ""
                table.insert(items, {
                    label = "|cff40ff40Leave Party Voice" .. suffix .. "|r",
                    onClick = function()
                        if Actions.TogglePartyVoice then
                            Actions.TogglePartyVoice()
                        end
                    end,
                })
                table.insert(items, {
                    label = voiceMuted and "Unmute Microphone" or "Mute Microphone",
                    onClick = function()
                        if Actions.ToggleVoiceMuted then
                            Actions.ToggleVoiceMuted()
                        end
                    end,
                })
                table.insert(items, {
                    label = voiceDeaf and "Undeafen Voice" or "Deafen Voice",
                    onClick = function()
                        if Actions.ToggleVoiceDeafened then
                            Actions.ToggleVoiceDeafened()
                        end
                    end,
                })
            elseif voicePending then
                table.insert(items, {
                    label = "|cffffd100Connecting to Voice...|r",
                    disabled = true,
                })
            else
                table.insert(items, {
                    label = "Join Party Voice",
                    onClick = function()
                        if Actions.TogglePartyVoice then
                            Actions.TogglePartyVoice()
                        end
                    end,
                })
            end
            table.insert(items, { isDivider = true })
        end

        table.insert(items, {
            label = "Reset Whole Run (Stats, Loot & Awards)",
            color = Theme.GOLD_HIGHLIGHT,
            onClick = resetPartyRunNow,
        })
        table.insert(items, {
            label = "Reset Combat Stats Only",
            onClick = function()
                state.confirmPartyReset = false
                state.expandedPartyStats = {}
                state.partyStatsSessionKey = "overall"
                state.lastPartyAwardsResult = nil
                local vp = getViewedActiveParty()
                if Actions.ResetDamageMeter then
                    Actions.ResetDamageMeter(vp and vp.id or nil)
                end
                ChatWindow.Refresh()
            end,
        })
        table.insert(items, {
            label = "Reset Loot Only",
            onClick = function()
                state.confirmPartyReset = false
                state.expandedPartyLoot = {}
                state.lastPartyAwardsResult = nil
                local vp = getViewedActiveParty()
                if Store.ClearPartyLoot then
                    Store.ClearPartyLoot(vp and vp.id or nil)
                end
                ChatWindow.Refresh()
            end,
        })
        table.insert(items, {
            label = (resetInst and "[x] " or "[ ] ") .. "Auto-reset on New Instance",
            onClick = function()
                if Actions.SetResetOnNewInstanceEnabled then
                    Actions.SetResetOnNewInstanceEnabled(not resetInst)
                end
            end,
        })
        table.insert(items, { isDivider = true })
        table.insert(items, {
            label = isRaid and "Leave Raid" or "Leave Party",
            color = Theme.DANGER,
            onClick = leaveViewedPartyNow,
        })
        return items
    end

    ui.partyActionsBtn = Widgets.CreateActionButton(threadHeader, "Group", openPartyActionsMenu)
    ui.partyActionsBtn:SetSize(74, 20)
    ui.partyActionsBtn:SetPoint("TOPRIGHT", threadHeader, "TOPRIGHT", -6, -5)
    Widgets.AttachDropdownChevron(ui.partyActionsBtn)
    ui.partyActionsBtn:Hide()
    Widgets.AttachTooltip(ui.partyActionsBtn, "Group Actions", "Ready check, pull timer, quest sharing, party voice, run resets, or leave group.")

    ui.partyVoiceMuteBtn = Widgets.CreateActionButton(threadHeader, "Mute", function()
        if Actions.ToggleVoiceMuted then
            Actions.ToggleVoiceMuted()
        end
    end)
    ui.partyVoiceMuteBtn:SetSize(44, 20)
    ui.partyVoiceMuteBtn:SetPoint("RIGHT", ui.partyActionsBtn, "LEFT", -4, 0)
    ui.partyVoiceMuteBtn:Hide()
    Widgets.AttachTooltip(ui.partyVoiceMuteBtn, function()
        return (Actions.IsVoiceMuted and Actions.IsVoiceMuted()) and "Unmute Microphone" or "Mute Microphone"
    end, "Toggle your microphone mute state in Blizzard Voice Chat.")

    ui.partyVoiceDeafBtn = Widgets.CreateActionButton(threadHeader, "Deaf", function()
        if Actions.ToggleVoiceDeafened then
            Actions.ToggleVoiceDeafened()
        end
    end)
    ui.partyVoiceDeafBtn:SetSize(40, 20)
    ui.partyVoiceDeafBtn:SetPoint("RIGHT", ui.partyVoiceMuteBtn, "LEFT", -4, 0)
    ui.partyVoiceDeafBtn:Hide()
    Widgets.AttachTooltip(ui.partyVoiceDeafBtn, function()
        return (Actions.IsVoiceDeafened and Actions.IsVoiceDeafened()) and "Undeafen Voice" or "Deafen Voice"
    end, "Mute both your microphone and incoming party voice audio.")

    ui.threadTitle = threadHeader:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ui.threadTitle:SetPoint("TOPLEFT", sidebarToggleBtn, "TOPRIGHT", 6, -3)
    ui.threadTitle:SetPoint("TOPRIGHT", ui.threadSearchBox, "TOPLEFT", -8, -3)
    ui.threadTitle:SetJustifyH("LEFT")
    ui.threadTitle:SetWordWrap(false)

    ui.threadSubWrap = CreateFrame("Frame", nil, threadHeader)
    ui.threadSubWrap:SetPoint("BOTTOMLEFT", threadHeader, "BOTTOMLEFT", 8, 4)
    ui.threadSubWrap:SetPoint("BOTTOMRIGHT", threadHeader, "BOTTOMRIGHT", -8, 4)
    ui.threadSubWrap:SetHeight(16)
    if ui.threadSubWrap.SetHyperlinksEnabled then
        ui.threadSubWrap:SetHyperlinksEnabled(true)
    end
    ui.threadSubWrap:SetScript("OnHyperlinkClick", function(_, linkData)
        if type(linkData) == "string" and linkData:sub(1, #"squawkerdm:") == "squawkerdm:" then
            local pKey = linkData:sub(#"squawkerdm:" + 1)
            if IsShiftKeyDown and IsShiftKeyDown() then
                if ns.UI and ns.UI.OpenPlayerProfile then
                    ns.UI.OpenPlayerProfile(pKey)
                end
            else
                local p = Store.GetPlayer(pKey)
                if Util.IsSelfPlayer(pKey, p) then
                    if ns.UI and ns.UI.OpenPlayerProfile then
                        ns.UI.OpenPlayerProfile(pKey)
                    end
                else
                    ChatWindow.OpenDM(pKey)
                end
            end
        end
    end)
    ui.threadSubWrap:SetScript("OnHyperlinkEnter", function(self, linkData)
        if type(linkData) == "string" and linkData:sub(1, #"squawkerdm:") == "squawkerdm:" and GameTooltip then
            local pKey = linkData:sub(#"squawkerdm:" + 1)
            local p = Store.GetPlayer(pKey)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
            GameTooltip:AddLine(Util.ColorizeName((p and p.name) or pKey, p and p.class), 1, 1, 1)
            GameTooltip:AddLine("Click: Whisper (DM)  ·  Shift-click: Profile", 0.45, 0.82, 0.65)
            GameTooltip:Show()
        end
    end)
    ui.threadSubWrap:SetScript("OnHyperlinkLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    ui.threadSub = ui.threadSubWrap:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    Widgets.ApplyChatFont(ui.threadSub, math.max(11, math.min(14, Store.GetChatFontSize() - 1)))
    ui.threadSub:SetAllPoints(ui.threadSubWrap)
    ui.threadSub:SetJustifyH("LEFT")
    ui.threadSub:SetWordWrap(false)

    -- Bottom Compose Bar
    ChatUI.BuildComposeBar(rightPane)

    -- Dismissible Blizzard General Chat Config Warning Banner
    local configBanner = CreateFrame("Frame", nil, rightPane)
    configBanner:SetPoint("TOPLEFT", threadHeader, "BOTTOMLEFT", 0, -4)
    configBanner:SetPoint("TOPRIGHT", threadHeader, "BOTTOMRIGHT", 0, -4)
    configBanner:SetHeight(24)
    Widgets.StylePanel(configBanner, { 0.24, 0.16, 0.05, 0.92 }, Theme.BORDER_GOLD)
    configBanner:Hide()
    ui.configBanner = configBanner

    local bannerCloseBtn = Widgets.CreateCloseButton(configBanner, function()
        state.dismissedConfigWarning = true
        ChatUI.UpdateConfigWarningBanner()
    end, "close")
    bannerCloseBtn:SetPoint("RIGHT", configBanner, "RIGHT", -3, 0)
    Widgets.AttachTooltip(bannerCloseBtn, "Dismiss Warning", "Hides this notice for the current session (also checkable in Squawker Settings).")

    local bannerFixBtn = Widgets.CreateActionButton(configBanner, "Fix", function()
        Actions.FixBlizzardChatConfig()
    end)
    bannerFixBtn:SetSize(40, 18)
    bannerFixBtn:SetPoint("RIGHT", bannerCloseBtn, "LEFT", -4, 0)
    Widgets.AttachTooltip(bannerFixBtn, "Restore Blizzard Chat Settings", "Re-enables missing channels and message types on Blizzard's General tab so Squawker can capture all chat. To hide duplicate Blizzard chat, use 'Hide Blizzard default chat frame' in Squawker Settings.")

    ui.configBannerText = configBanner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.configBannerText:SetPoint("LEFT", configBanner, "LEFT", 7, 0)
    ui.configBannerText:SetPoint("RIGHT", bannerFixBtn, "LEFT", -6, 0)
    ui.configBannerText:SetJustifyH("LEFT")
    ui.configBannerText:SetWordWrap(false)

    -- Party Sub-tab Bar (built by Chat/Party/PartyBar.lua)
    if ChatUI.BuildPartyTabBar then
        ChatUI.BuildPartyTabBar(rightPane, threadHeader)
    end

    -- Scrollable Message Stream
    local msgWrap = CreateFrame("Frame", nil, rightPane)
    msgWrap:SetPoint("TOPLEFT", threadHeader, "BOTTOMLEFT", 0, -5)
    msgWrap:SetPoint("BOTTOMRIGHT", ui.composeBar, "TOPRIGHT", 0, 16)
    Widgets.StylePanel(msgWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)
    ui.msgWrap = msgWrap

    ui.msgScroll, ui.msgChild, ui.msgTrack, ui.updateMsgScroll = Widgets.CreateScrollPane(msgWrap, {
        trackWidth = 6,
        right = -10,
        childWidth = 340,
        wheelStep = 40,
        onWheel = function()
            state.isFocused = true
            ChatUI.ClearUnreadForActiveView()
            ChatUI.NotifyExternalBadges()
        end,
        onScroll = function(cur, maxScroll)
            state.pinnedToBottom = (maxScroll <= 2) or (cur >= (maxScroll - 6))
            if ui.jumpBottomBtn then
                ui.jumpBottomBtn:SetShown(not state.pinnedToBottom and maxScroll > 20)
            end
        end,
    })

    ui.jumpBottomBtn = Widgets.CreateActionButton(msgWrap, "v Latest", function()
        state.pinnedToBottom = true
        local maxScroll = ui.updateMsgScroll(state.msgContentHeight)
        ui.msgScroll:SetVerticalScroll(maxScroll)
        ui.updateMsgScroll(state.msgContentHeight)
    end)
    ui.jumpBottomBtn:SetSize(64, 19)
    ui.jumpBottomBtn:SetPoint("BOTTOMRIGHT", ui.msgScroll, "BOTTOMRIGHT", -4, 4)
    ui.jumpBottomBtn:SetFrameLevel((ui.msgScroll:GetFrameLevel() or 1) + 6)
    ui.jumpBottomBtn:Hide()

    ui.msgEmpty = msgWrap:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.msgEmpty:SetPoint("CENTER", ui.msgScroll, "CENTER", 0, 0)
    ui.msgEmpty:SetPoint("LEFT", ui.msgScroll, "LEFT", 16, 0)
    ui.msgEmpty:SetPoint("RIGHT", ui.msgScroll, "RIGHT", -16, 0)
    ui.msgEmpty:SetJustifyH("CENTER")
    ui.msgEmpty:Hide()

    if ChatUI.BuildPartyRosterPane then
        ChatUI.BuildPartyRosterPane(rightPane)
    end
    if ChatUI.BuildPartyLootPane then
        ChatUI.BuildPartyLootPane(rightPane)
    end
    if ChatUI.BuildPartyStatsPane then
        ChatUI.BuildPartyStatsPane(rightPane)
    end
    if ChatUI.BuildPartyAwardsPane then
        ChatUI.BuildPartyAwardsPane(rightPane)
    end
end

if ns.Interactions and ns.Interactions.RegisterListener then
    ns.Interactions.RegisterListener(function(changedThreadId)
        if not ui.msgScroll or not ui.msgWrap or not ui.msgWrap:IsShown() then
            return
        end
        if (changedThreadId == state.activeThreadId or state.activeThreadId == "all") and ChatUI.RenderActiveConversation then
            ChatUI.RenderActiveConversation()
        end
    end)
end
