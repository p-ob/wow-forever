---@type string, YapperNS
local _, ns = ...

local Config = ns.Config
local Layout = ns.Layout
local Theme = ns.Theme
local Util = ns.Util
local Store = ns.Store
local Actions = ns.Actions
local Widgets = ns.Widgets

ns.UI = ns.UI or {}
---@class YapperChatWindow
local ChatWindow = {}
ns.UI.ChatWindow = ChatWindow

local MAX_RENDERED_MESSAGES = 140
local HEADER_HEIGHT = 44
local COMPACT_HEADER_HEIGHT = 28
local COMPOSE_HEIGHT = 28
local SIDEBAR_ROW_HEIGHT = 24
local SIDEBAR_MEMBER_HEIGHT = 20
local SIDEBAR_HEADER_HEIGHT = 18

local EXCLUDED_SIDEBAR_CHANNELS = {
    Whisper = true,
    Party = true,
    Instance = true,
    Raid = true,
}

local PERMANENT_CHANNELS = {
    Guild = true,
    Officer = true,
    General = true,
    LFG = true,
    Local = true,
    LocalDefense = true,
    Trade = true,
    ["Trade (Local)"] = true,
    ["Trade (Services)"] = true,
}

local REGULAR_SORT_ORDER = {
    Guild = 1,
    Officer = 2,
    General = 3,
    LFG = 4,
    Local = 5,
    LocalDefense = 6,
}

local TRADE_SORT_ORDER = {
    ["Trade"] = 1,
    ["Trade (Local)"] = 2,
    ["Trade (Services)"] = 3,
}

---@class YapperChatSidebarEntry
---@field kind "header" | "all" | "channel" | "dm" | "party" | "party_member" | "hidden_toggle" | "hint"
---@field threadId? string
---@field label string
---@field colorHex? string
---@field unread? integer
---@field isLive? boolean
---@field isArchived? boolean
---@field isExpanded? boolean
---@field isJoined? boolean
---@field isHidden? boolean
---@field party? YapperPartyThread
---@field member? YapperPartyMember
---@field dm? YapperDMThreadSummary
---@field channelName? string

---@class YapperChatSidebarRow: Button
---@field bg Texture
---@field accent Texture
---@field unreadDot Texture
---@field treeLine Texture
---@field classIcon Texture
---@field expandBtn Button
---@field expandLabel FontString
---@field badgeFrame Frame
---@field badgeBg Texture
---@field badge FontString
---@field mutedIcon FontString
---@field pinIcon Texture
---@field label FontString
---@field entry? YapperChatSidebarEntry

---@class YapperChatMsgRow: Button
---@field text FontString
---@field highlight Texture
---@field hoverBg Texture
---@field divider Texture
---@field sessionLeftLine Texture
---@field sessionRightLine Texture
---@field sessionLabel FontString
---@field isSessionBreak? boolean
---@field senderKey? string
---@field senderName? string
---@field rawText? string
---@field isBNet? boolean
---@field bnetKey? string
---@field msgRef? YapperMessage|YapperPartyMessage|YapperBNetMessage
---@field _hoveringLink? boolean
---@field _lastLinkClick? number

---@class YapperRenderedLine
---@field line string
---@field isMatch boolean
---@field isSessionBreak? boolean
---@field dividerTone? "session" | "shard"
---@field timestamp? integer
---@field shard? string
---@field senderKey? string
---@field senderName? string
---@field rawText? string
---@field isBNet? boolean
---@field bnetKey? string
---@field msgRef? YapperMessage|YapperPartyMessage|YapperBNetMessage

-- Grouped into two tables so ChatWindow stays well under Lua 5.1's 60-upvalue-per-function limit
local ui = {}

local MAX_SENT_HISTORY = 25

local state = {
    activeThreadId = "all",
    threadSearchQuery = "",
    localSubMode = "SAY",
    allChatTarget = { label = "Say", chatType = "SAY", colorHex = "f0f0f0" },
    expandedParties = {},
    sidebarPool = {},
    msgPool = {},
    sidebarContentHeight = 1,
    msgContentHeight = 1,
    pinnedToBottom = true,
    isCollapsed = false,
    expandedWidth = Layout.CHAT_WIDTH,
    expandedHeight = Layout.CHAT_HEIGHT,
    pendingBindingSync = false,
    syncingEscProxy = false,
    applyingCollapse = false,
    lastComposeEnterTime = 0,
    showHiddenChannels = false,
    joinableChannelName = nil,
    drafts = {},
    sentHistory = {},
    historyIndex = nil,
    historyStash = "",
    insertLinkHooked = false,
    dismissedConfigWarning = false,
    isFocused = false,
}

---@param party YapperPartyThread
---@return boolean
local function isPartyExpanded(party)
    if not party or not party.id then
        return false
    end
    local override = state.expandedParties[party.id]
    if override ~= nil then
        return override
    end
    return party.active and true or false
end

---@param obj FontString|EditBox?
---@param size number
local function setWidgetFontSize(obj, size)
    if not obj or not obj.GetFont then
        return
    end
    local path, _, flags = obj:GetFont()
    if path then
        obj:SetFont(path, size, flags or "")
    end
end

---@param ts? integer
---@return string
local function formatPartyTimestamp(ts)
    if type(ts) ~= "number" or ts <= 0 then
        return ""
    end
    return Util.FormatMessageTimestamp(ts)
end

---@param playerKey string
---@param player? YapperPlayer
---@return boolean
local function isPlayerKnownOffline(playerKey, player)
    return Actions.GetPlayerPresence(playerKey, player).status == "offline"
end

---@param thread YapperPartyThread
---@return YapperPartyMember[]
local function getSortedPartyMembers(thread)
    ---@type YapperPartyMember[]
    local list = {}
    if thread and type(thread.members) == "table" then
        for _, member in pairs(thread.members) do
            if not (thread.active and member.left) then
                table.insert(list, member)
            end
        end
    end
    table.sort(list, function(a, b)
        return (a.name or a.key) < (b.name or b.key)
    end)
    return list
end

---@return string kind, string value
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

local function getMsgMaxScroll()
    local viewHeight = (ui.msgScroll and ui.msgScroll:GetHeight()) or 1
    return math.max(0, state.msgContentHeight - viewHeight)
end

local function updateMsgScrollbar()
    if not ui.msgScroll or not ui.msgTrack then
        return
    end
    local viewHeight = ui.msgScroll:GetHeight() or 1
    local cur = ui.msgScroll:GetVerticalScroll() or 0
    local maxScroll = getMsgMaxScroll()
    state.pinnedToBottom = (maxScroll <= 2) or (cur >= (maxScroll - 6))
    if ui.jumpBottomBtn then
        ui.jumpBottomBtn:SetShown(not state.pinnedToBottom and maxScroll > 20)
    end
    Widgets.UpdateScrollbar(ui.msgTrack, viewHeight, math.max(viewHeight, state.msgContentHeight), cur)
end

local function getSidebarMaxScroll()
    local viewHeight = (ui.sidebarScroll and ui.sidebarScroll:GetHeight()) or 1
    return math.max(0, state.sidebarContentHeight - viewHeight)
end

local function updateSidebarScrollbar()
    if not ui.sidebarScroll or not ui.sidebarTrack then
        return
    end
    local viewHeight = ui.sidebarScroll:GetHeight() or 1
    local cur = ui.sidebarScroll:GetVerticalScroll() or 0
    Widgets.UpdateScrollbar(ui.sidebarTrack, viewHeight, math.max(viewHeight, state.sidebarContentHeight), cur)
end

---@param hex? string
---@return YapperRGBA
local function hexToRGBA(hex)
    if type(hex) == "string" and #hex == 6 then
        local r = tonumber(hex:sub(1, 2), 16)
        local g = tonumber(hex:sub(3, 4), 16)
        local b = tonumber(hex:sub(5, 6), 16)
        if r and g and b then
            return { r / 255, g / 255, b / 255, 1.0 }
        end
    end
    return Theme.TEXT_PARCHMENT
end

local function openAllChatTargetMenu()
    local targets = Actions.GetAvailableSendTargets()
    if #targets == 0 then
        return
    end
    ---@type YapperContextMenuItem[]
    local items = {}
    for i = 1, #targets do
        local t = targets[i]
        local isSelected = (t.label == state.allChatTarget.label and t.chatType == state.allChatTarget.chatType)
        local chHex = ns.CHANNEL_COLORS[t.label] or t.colorHex or Util.GetChannelColor(t.label)
        table.insert(items, {
            label = (isSelected and "* " or "   ") .. t.label,
            color = hexToRGBA(chHex),
            onClick = function()
                state.allChatTarget = t
                ChatWindow.Refresh()
                if ui.composeInput and ui.inputWrap and ui.inputWrap:IsShown() then
                    ui.composeInput:SetFocus()
                end
            end,
        })
    end
    Widgets.ShowContextMenu("Send To", items, { anchor = ui.targetCycleBtn, upward = true })
end

---@param channelName string
---@return boolean
local function isChannelCurrentlyJoined(channelName)
    local lower = channelName:lower()
    if lower == "local" then
        return true
    end
    if lower == "guild" or lower == "officer" then
        return (IsInGuild and IsInGuild()) and true or false
    end
    local targets = Actions.GetAvailableSendTargets()
    for i = 1, #targets do
        if targets[i].label:lower() == lower then
            return true
        end
    end
    return false
end

---@return YapperChatSidebarEntry[]
local function buildSidebarEntries()
    ---@type YapperChatSidebarEntry[]
    local entries = {}

    ---@param party YapperPartyThread
    ---@param isLive boolean
    local function appendPartyMembers(party, isLive)
        local members = getSortedPartyMembers(party)
        local limit = isLive and 40 or 12
        for i = 1, math.min(#members, limit) do
            local m = members[i]
            table.insert(entries, {
                kind = "party_member",
                label = m.name or m.key,
                isLive = isLive,
                isArchived = not isLive,
                party = party,
                member = m,
            })
        end
    end

    -- 1. Active Live Party / Raid
    local activeParty = Store.GetActiveParty()
    if activeParty then
        local tid = "party:" .. activeParty.id
        local prefix = activeParty.isRaid and "Raid" or "Party"
        local label = (activeParty.title and activeParty.title ~= "" and activeParty.title ~= prefix)
            and (prefix .. " · " .. activeParty.title)
            or prefix
        local expanded = isPartyExpanded(activeParty)
        table.insert(entries, { kind = "header", label = "LIVE GROUP" })
        table.insert(entries, {
            kind = "party",
            threadId = tid,
            label = label,
            colorHex = activeParty.isRaid and "ff9c40" or "aaaaff",
            unread = Store.GetUnread(tid),
            isLive = true,
            isExpanded = expanded,
            party = activeParty,
        })
        if expanded then
            appendPartyMembers(activeParty, true)
        end
    end

    -- 2. Channels
    table.insert(entries, { kind = "header", label = "CHANNELS" })
    table.insert(entries, {
        kind = "all",
        threadId = "all",
        label = "All Chat",
        colorHex = "ffd100",
        unread = 0,
    })

    ---@type table<string, boolean>
    local seenChannels = {}
    ---@type string[]
    local channelNames = {}

    local function addChan(name)
        if type(name) ~= "string" or name == "" or EXCLUDED_SIDEBAR_CHANNELS[name] or seenChannels[name] or Util.IsHiddenAddonChannel(name) then
            return
        end
        seenChannels[name] = true
        table.insert(channelNames, name)
    end

    local availableTargets = Actions.GetAvailableSendTargets()
    ---@type table<string, boolean>
    local joinedSet = {
        ["local"] = true,
    }
    if IsInGuild and IsInGuild() then
        joinedSet["guild"] = true
        joinedSet["officer"] = true
        addChan("Guild")
    end
    -- Always include permanent WoW channels so the player can open & post in them anytime
    addChan("General")
    addChan("LFG")
    addChan("Local")
    addChan("LocalDefense")
    addChan("Trade")
    addChan("Trade (Local)")
    addChan("Trade (Services)")

    for _, ch in ipairs(Store.GetChannelsSorted()) do
        addChan(Util.NormalizeChannelName(ch.name, ch.name))
    end
    for _, target in ipairs(availableTargets) do
        joinedSet[target.label:lower()] = true
        if target.chatType == "CHANNEL" then
            addChan(target.label)
        elseif target.chatType == "GUILD" then
            addChan("Guild")
        end
    end

    ---@type string[]
    local regularNames = {}
    ---@type string[]
    local tradeNames = {}
    ---@type string[]
    local hiddenNames = {}

    for i = 1, #channelNames do
        local name = channelNames[i]
        if (not PERMANENT_CHANNELS[name]) and Store.IsChatChannelHidden(name) then
            table.insert(hiddenNames, name)
        elseif ns.CITY_ONLY_CHANNELS[name] then
            table.insert(tradeNames, name)
        else
            table.insert(regularNames, name)
        end
    end

    table.sort(regularNames, function(a, b)
        local oa = REGULAR_SORT_ORDER[a] or 99
        local ob = REGULAR_SORT_ORDER[b] or 99
        if oa ~= ob then
            return oa < ob
        end
        return a < b
    end)

    table.sort(tradeNames, function(a, b)
        local oa = TRADE_SORT_ORDER[a] or 99
        local ob = TRADE_SORT_ORDER[b] or 99
        if oa ~= ob then
            return oa < ob
        end
        return a < b
    end)

    local function appendChannelRow(name, isHidden)
        local tid = "channel:" .. name
        table.insert(entries, {
            kind = "channel",
            threadId = tid,
            channelName = name,
            label = name,
            colorHex = Util.GetChannelColor(name),
            unread = Store.GetUnread(tid),
            isJoined = joinedSet[name:lower()] and true or false,
            isHidden = isHidden,
        })
    end

    for i = 1, #regularNames do
        appendChannelRow(regularNames[i], false)
    end

    if #tradeNames > 0 then
        table.insert(entries, { kind = "header", label = "TRADE" })
        for i = 1, #tradeNames do
            appendChannelRow(tradeNames[i], false)
        end
    end

    if #hiddenNames > 0 then
        if state.showHiddenChannels then
            for i = 1, #hiddenNames do
                appendChannelRow(hiddenNames[i], true)
            end
            table.insert(entries, {
                kind = "hidden_toggle",
                label = string.format("- Hide %d hidden", #hiddenNames),
            })
        else
            table.insert(entries, {
                kind = "hidden_toggle",
                label = string.format("+ %d hidden", #hiddenNames),
            })
        end
    end

    -- 3. Direct Messages (Character Whispers + Battle.net Whispers)
    local dmThreads = Store.GetDMThreads()
    table.insert(entries, { kind = "header", label = "DIRECT MESSAGES" })
    if #dmThreads == 0 then
        table.insert(entries, { kind = "hint", label = "No whispers yet" })
    else
        for i = 1, math.min(#dmThreads, 25) do
            local dm = dmThreads[i]
            local tid = (dm.isBNet and dm.bnetKey) and ("bnet:" .. dm.bnetKey) or ("dm:" .. dm.playerKey)
            table.insert(entries, {
                kind = "dm",
                threadId = tid,
                label = dm.name,
                unread = Store.GetUnread(tid),
                dm = dm,
            })
        end
    end

    -- 4. Past Parties (Archived)
    local archived = Store.GetArchivedParties()
    if #archived > 0 then
        table.insert(entries, { kind = "header", label = "PAST PARTIES" })
        for i = 1, #archived do
            local party = archived[i]
            local tid = "party:" .. party.id
            local ts = formatPartyTimestamp(party.endedAt or party.startedAt)
            local label = (party.title or "Party")
            if ts ~= "" then
                label = label .. " · " .. ts
            end
            local expanded = isPartyExpanded(party)
            table.insert(entries, {
                kind = "party",
                threadId = tid,
                label = label,
                colorHex = "9aa4b4",
                unread = 0,
                isArchived = true,
                isExpanded = expanded,
                party = party,
            })
            if expanded then
                appendPartyMembers(party, false)
            end
        end
    end

    return entries
end

local function saveCurrentDraft()
    if not ui.composeInput or not state.activeThreadId then
        return
    end
    local text = ui.composeInput:GetText() or ""
    state.drafts[state.activeThreadId] = (text ~= "") and text or nil
end

---@param threadId string
local function restoreDraftForThread(threadId)
    if not ui.composeInput then
        return
    end
    local draft = state.drafts[threadId] or ""
    state.historyIndex = nil
    state.historyStash = ""
    ui.composeInput:SetText(draft)
    ui.composeInput:SetCursorPosition(#draft)
    if ui.composePlaceholder then
        ui.composePlaceholder:SetShown(draft == "")
    end
end

---@param text string
local function pushSentHistory(text)
    local trimmed = Util.Trim(text)
    if trimmed == "" then
        return
    end
    local count = #state.sentHistory
    if count > 0 and state.sentHistory[count] == text then
        return
    end
    table.insert(state.sentHistory, text)
    while #state.sentHistory > MAX_SENT_HISTORY do
        table.remove(state.sentHistory, 1)
    end
end

---@param direction integer -- -1 for UP (older), +1 for DOWN (newer)
local function stepComposeHistory(direction)
    if not ui.composeInput or #state.sentHistory == 0 then
        return
    end
    if direction < 0 then
        if state.historyIndex == nil then
            state.historyStash = ui.composeInput:GetText() or ""
            state.historyIndex = #state.sentHistory
        elseif state.historyIndex > 1 then
            state.historyIndex = state.historyIndex - 1
        end
    else
        if state.historyIndex == nil then
            return
        end
        if state.historyIndex < #state.sentHistory then
            state.historyIndex = state.historyIndex + 1
        else
            state.historyIndex = nil
        end
    end

    local nextText = (state.historyIndex and state.sentHistory[state.historyIndex]) or (state.historyStash or "")
    ui.composeInput:SetText(nextText)
    ui.composeInput:SetCursorPosition(#nextText)
    if ui.composePlaceholder then
        ui.composePlaceholder:SetShown(nextText == "")
    end
    saveCurrentDraft()
end

local function isChatFocused()
    if not ui.frame or not ui.frame:IsShown() or state.isCollapsed then
        return false
    end
    if ui.composeInput and ui.composeInput:HasFocus() then
        return true
    end
    if ui.threadSearchBox and ui.threadSearchBox.editBox and ui.threadSearchBox.editBox:HasFocus() then
        return true
    end
    return state.isFocused == true
end

---@param threadId string
---@return boolean
local function isThreadCoveredByActiveView(threadId)
    if state.activeThreadId == threadId then
        return true
    end
    if state.activeThreadId == "all" then
        if threadId:sub(1, 8) == "channel:" then
            local chName = threadId:sub(9)
            return not Store.IsChatChannelMuted(chName)
        end
        if threadId:sub(1, 3) == "dm:" or threadId:sub(1, 6) == "party:" then
            return true
        end
    end
    return false
end

local function clearUnreadForActiveView()
    if state.activeThreadId == "all" then
        Store.ClearAllChatVisibleUnread()
    else
        Store.ClearUnread(state.activeThreadId)
    end
end

local function selectThread(threadId)
    if type(threadId) ~= "string" or threadId == "" then
        threadId = "all"
    end
    state.isFocused = true
    if state.activeThreadId ~= threadId then
        saveCurrentDraft()
        state.activeThreadId = threadId
        state.pinnedToBottom = true
        state.threadSearchQuery = ""
        if ui.threadSearchBox then
            ui.threadSearchBox:Clear()
        end
        restoreDraftForThread(threadId)
        Store.SetLastChatThread(threadId)
    end
    clearUnreadForActiveView()
    ChatWindow.Refresh()
end

---@param e YapperChatSidebarEntry
local function openSidebarContextMenu(e)
    if not e then
        return
    end

    if e.kind == "dm" and e.dm then
        local dm = e.dm --[[@as YapperDMThreadSummary]]
        local dmThreadId = e.threadId
        if dm.isBNet and dm.bnetKey then
            local bnKey = dm.bnetKey
            local bnInfo = Actions.GetBNetFriendInfo(bnKey, dm.bnetAccountID)
            local displayName = (bnInfo and bnInfo.displayName) or dm.name
            local heading = "|cff52c8ff" .. displayName .. "|r |cff52c8ff[BNet]|r"
            ---@type YapperContextMenuItem[]
            local items = {}
            if bnInfo and bnInfo.isOnline and bnInfo.gameAccountID and bnInfo.gameAccountID > 0 then
                table.insert(items, {
                    label = "Invite to Party",
                    onClick = function()
                        Actions.InviteBNetFriend(bnKey, dm.bnetAccountID)
                    end,
                })
            end
            if e.unread and e.unread > 0 and dmThreadId then
                table.insert(items, {
                    label = "Mark as Read",
                    onClick = function()
                        Store.ClearUnread(dmThreadId)
                        ChatWindow.Refresh()
                    end,
                })
            end
            table.insert(items, {
                label = dm.isPinned and "Unpin" or "Pin to Top",
                onClick = function()
                    Store.ToggleDMPinned("bnet:" .. bnKey)
                    ChatWindow.Refresh()
                end,
            })
            if #items > 0 then
                table.insert(items, { isDivider = true })
            end
            table.insert(items, {
                label = "Close DM",
                color = { 0.95, 0.46, 0.42, 1.0 },
                onClick = function()
                    Store.DismissDM("bnet:" .. bnKey)
                    if state.activeThreadId == dmThreadId then
                        selectThread("all")
                        return
                    end
                    ChatWindow.Refresh()
                end,
            })
            Widgets.ShowContextMenu(heading, items)
            return
        end

        local dp = Store.GetPlayer(dm.playerKey)
        local heading = Util.ColorizeName(dm.name, dm.class)
        local presence = Actions.GetPlayerPresence(dm.playerKey, dp)
        local isOffline = (presence.status == "offline")
        local isIgnored = Actions.IsIgnored(dm.playerKey, dp)
        ---@type YapperContextMenuItem[]
        local items = {
            {
                label = "View Profile",
                onClick = function()
                    if ns.UI and ns.UI.OpenPlayerProfile then
                        ns.UI.OpenPlayerProfile(dm.playerKey)
                    end
                end,
            },
            {
                label = (isOffline and presence.isLive) and "/who Lookup (Offline)" or "/who Lookup",
                disabled = isOffline and presence.isLive,
                onClick = function()
                    Actions.LookupWho(dm.playerKey, Store.GetPlayer(dm.playerKey), function()
                        ChatWindow.Refresh()
                    end)
                end,
            },
            {
                label = isOffline and "Invite to Party (Offline)" or "Invite to Party",
                disabled = isOffline,
                onClick = function()
                    Actions.InvitePlayer(dm.playerKey, Store.GetPlayer(dm.playerKey))
                end,
            },
            {
                label = isIgnored and "Unignore Player" or "Ignore Player",
                onClick = function()
                    Actions.ToggleIgnore(dm.playerKey, Store.GetPlayer(dm.playerKey))
                    ChatWindow.Refresh()
                end,
            },
        }
        if e.unread and e.unread > 0 and dmThreadId then
            table.insert(items, {
                label = "Mark as Read",
                onClick = function()
                    Store.ClearUnread(dmThreadId)
                    ChatWindow.Refresh()
                end,
            })
        end
        table.insert(items, {
            label = dm.isPinned and "Unpin" or "Pin to Top",
            onClick = function()
                Store.ToggleDMPinned(dm.playerKey)
                ChatWindow.Refresh()
            end,
        })
        table.insert(items, { isDivider = true })
        table.insert(items, {
            label = "Close DM",
            color = { 0.95, 0.46, 0.42, 1.0 },
            onClick = function()
                Store.DismissDM(dm.playerKey)
                if state.activeThreadId == dmThreadId then
                    state.activeThreadId = "all"
                    Store.SetLastChatThread("all")
                end
                ChatWindow.Refresh()
            end,
        })
        Widgets.ShowContextMenu(heading, items)
        return
    end

    if e.kind == "channel" and e.channelName then
        local chName = e.channelName
        local chThreadId = e.threadId
        local isHidden = e.isHidden and true or false
        local isMuted = Store.IsChatChannelMuted(chName)
        local canJoin = (not e.isJoined)
            and (not ns.CITY_ONLY_CHANNELS[chName])
            and chName ~= "Local"
            and chName ~= "Guild"
            and chName ~= "Officer"

        ---@type YapperContextMenuItem[]
        local items = {}
        if canJoin then
            table.insert(items, {
                label = "Join Channel",
                color = { 0.45, 0.90, 0.56, 1.0 },
                onClick = function()
                    Actions.JoinChannel(chName)
                end,
            })
        end
        if e.unread and e.unread > 0 and chThreadId then
            table.insert(items, {
                label = "Mark as Read",
                onClick = function()
                    Store.ClearUnread(chThreadId)
                    ChatWindow.Refresh()
                end,
            })
        end
        table.insert(items, {
            label = isMuted and "Unmute Channel" or "Mute Channel",
            color = isMuted and { 0.45, 0.90, 0.56, 1.0 } or { 0.95, 0.72, 0.36, 1.0 },
            onClick = function()
                local nowMuted = Store.ToggleChatChannelMuted(chName)
                if nowMuted and chThreadId then
                    Store.ClearUnread(chThreadId)
                end
                ChatWindow.Refresh()
            end,
        })
        if not PERMANENT_CHANNELS[chName] then
            table.insert(items, { isDivider = true })
            table.insert(items, {
                label = isHidden and "Unhide Channel" or "Hide Channel",
                color = isHidden and { 0.45, 0.90, 0.56, 1.0 } or { 0.95, 0.46, 0.42, 1.0 },
                onClick = function()
                    local nowHidden = Store.ToggleChatChannelHidden(chName)
                    if nowHidden and state.activeThreadId == chThreadId and not state.showHiddenChannels then
                        state.activeThreadId = "all"
                        Store.SetLastChatThread("all")
                    end
                    ChatWindow.Refresh()
                end,
            })
        end
        Widgets.ShowContextMenu("#" .. chName, items)
        return
    end

    if e.kind == "party" and e.party then
        local party = e.party --[[@as YapperPartyThread]]
        local partyThreadId = e.threadId
        local expanded = isPartyExpanded(party)
        ---@type YapperContextMenuItem[]
        local items = {
            {
                label = "Open Party Hub",
                color = { 1.00, 0.84, 0.28, 1.0 },
                onClick = function()
                    if ns.UI and ns.UI.PartyWindow then
                        ns.UI.PartyWindow.Open(party.id, "chat")
                    end
                end,
            },
            {
                label = "View Loot & Rolls",
                onClick = function()
                    if ns.UI and ns.UI.PartyWindow then
                        ns.UI.PartyWindow.Open(party.id, "loot")
                    end
                end,
            },
            { isDivider = true },
            {
                label = expanded and "Collapse Members" or "Expand Members",
                onClick = function()
                    state.expandedParties[party.id] = not expanded
                    ChatWindow.Refresh()
                end,
            },
        }
        if e.unread and e.unread > 0 and partyThreadId then
            table.insert(items, {
                label = "Mark as Read",
                onClick = function()
                    Store.ClearUnread(partyThreadId)
                    ChatWindow.Refresh()
                end,
            })
        end
        if e.isArchived then
            table.insert(items, { isDivider = true })
            table.insert(items, {
                label = "Delete from History",
                color = { 0.95, 0.46, 0.42, 1.0 },
                onClick = function()
                    if Store.DeleteArchivedParty(party.id) then
                        state.expandedParties[party.id] = nil
                        if state.activeThreadId == partyThreadId then
                            state.activeThreadId = "all"
                            Store.SetLastChatThread("all")
                        end
                        ChatWindow.Refresh()
                    end
                end,
            })
        end
        Widgets.ShowContextMenu(party.title or (party.isRaid and "Raid" or "Party"), items)
        return
    end

    if e.kind == "party_member" and e.member then
        local member = e.member --[[@as YapperPartyMember]]
        local mp = Store.GetPlayer(member.key)
        if Util.IsSelfPlayer(member.key, mp) then
            return
        end
        local heading = Util.ColorizeName(member.name or member.key, member.class)
        local presence = Actions.GetPlayerPresence(member.key, mp)
        local isOffline = (presence.status == "offline")
        local isIgnored = Actions.IsIgnored(member.key, mp)
        ---@type YapperContextMenuItem[]
        local items = {
            {
                label = isOffline and "Whisper (Offline)" or "Whisper (DM)",
                disabled = isOffline,
                onClick = function()
                    ChatWindow.OpenDM(member.key)
                end,
            },
            {
                label = "View Profile",
                onClick = function()
                    if ns.UI and ns.UI.OpenPlayerProfile then
                        ns.UI.OpenPlayerProfile(member.key)
                    end
                end,
            },
            {
                label = (isOffline and presence.isLive) and "/who Lookup (Offline)" or "/who Lookup",
                disabled = isOffline and presence.isLive,
                onClick = function()
                    Actions.LookupWho(member.key, Store.GetPlayer(member.key), function()
                        ChatWindow.Refresh()
                    end)
                end,
            },
        }
        if e.isArchived then
            table.insert(items, {
                label = isOffline and "Invite to Party (Offline)" or "Invite to Party",
                disabled = isOffline,
                onClick = function()
                    Actions.InvitePlayer(member.key, Store.GetPlayer(member.key))
                end,
            })
        end
        table.insert(items, { isDivider = true })
        table.insert(items, {
            label = isIgnored and "Unignore Player" or "Ignore Player",
            onClick = function()
                Actions.ToggleIgnore(member.key, Store.GetPlayer(member.key))
                ChatWindow.Refresh()
            end,
        })
        Widgets.ShowContextMenu(heading, items)
    end
end

---@param index integer
---@return YapperChatSidebarRow
local function getOrCreateSidebarRow(index)
    local row = state.sidebarPool[index]
    if row then
        return row
    end

    row = CreateFrame("Button", nil, ui.sidebarChild) --[[@as YapperChatSidebarRow]]
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    bg:SetColorTexture(0, 0, 0, 0)
    row.bg = bg

    local accent = row:CreateTexture(nil, "OVERLAY")
    accent:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    accent:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    accent:SetWidth(2)
    Widgets.SetColor(accent, Theme.ACCENT)
    accent:Hide()
    row.accent = accent

    local unreadDot = row:CreateTexture(nil, "OVERLAY")
    unreadDot:SetSize(7, 7)
    unreadDot:SetPoint("LEFT", row, "LEFT", 5, 0)
    unreadDot:SetColorTexture(1.0, 0.80, 0.14, 1.0)
    if row.CreateMaskTexture then
        local dotMask = row:CreateMaskTexture()
        dotMask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        dotMask:SetAllPoints(unreadDot)
        unreadDot:AddMaskTexture(dotMask)
    end
    unreadDot:Hide()
    row.unreadDot = unreadDot

    local treeLine = row:CreateTexture(nil, "ARTWORK")
    treeLine:SetPoint("TOPLEFT", row, "TOPLEFT", 9, 0)
    treeLine:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 9, 0)
    treeLine:SetWidth(1)
    Widgets.SetColor(treeLine, Theme.BORDER_SUBTLE)
    treeLine:Hide()
    row.treeLine = treeLine

    local classIcon = row:CreateTexture(nil, "OVERLAY")
    classIcon:SetSize(12, 12)
    classIcon:SetPoint("LEFT", row, "LEFT", 15, 0)
    classIcon:Hide()
    row.classIcon = classIcon

    local expandBtn = CreateFrame("Button", nil, row)
    expandBtn:SetSize(15, 20)
    expandBtn:SetPoint("LEFT", row, "LEFT", 2, 0)
    local expandLabel = expandBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    expandLabel:SetPoint("CENTER", expandBtn, "CENTER", 0, 0)
    expandLabel:SetText("v")
    expandLabel:SetTextColor(0.82, 0.72, 0.50)
    expandBtn:SetScript("OnEnter", function()
        expandLabel:SetTextColor(1.0, 0.90, 0.50)
    end)
    expandBtn:SetScript("OnLeave", function()
        expandLabel:SetTextColor(0.82, 0.72, 0.50)
    end)
    expandBtn:SetScript("OnClick", function()
        local e = row.entry
        if e and e.kind == "party" and e.party and e.party.id then
            state.expandedParties[e.party.id] = not isPartyExpanded(e.party)
            ChatWindow.Refresh()
        end
    end)
    expandBtn:Hide()
    row.expandBtn = expandBtn
    row.expandLabel = expandLabel

    local badgeFrame = CreateFrame("Frame", nil, row)
    badgeFrame:SetHeight(14)
    badgeFrame:SetWidth(18)
    badgeFrame:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    local badgeBg = badgeFrame:CreateTexture(nil, "BACKGROUND")
    badgeBg:SetAllPoints(badgeFrame)
    badgeBg:SetColorTexture(0.72, 0.46, 0.08, 0.94)
    Widgets.AddBorder(badgeFrame, Theme.BORDER_GOLD)
    badgeFrame:Hide()
    row.badgeFrame = badgeFrame
    row.badgeBg = badgeBg

    local badge = badgeFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    badge:SetPoint("CENTER", badgeFrame, "CENTER", 0, 0)
    badge:SetJustifyH("CENTER")
    badge:SetTextColor(1.0, 0.98, 0.90)
    row.badge = badge

    local mutedIcon = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    mutedIcon:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    mutedIcon:SetJustifyH("RIGHT")
    mutedIcon:SetText("Zz")
    mutedIcon:SetTextColor(0.56, 0.78, 1.00, 0.95)
    mutedIcon:Hide()
    row.mutedIcon = mutedIcon

    -- Gold pushpin marking pinned DMs
    local pinIcon = row:CreateTexture(nil, "OVERLAY")
    pinIcon:SetSize(14, 14)
    pinIcon:SetPoint("RIGHT", row, "RIGHT", -5, 0)
    pinIcon:SetTexture(ns.Config.PIN_ICON_PATH)
    pinIcon:Hide()
    row.pinIcon = pinIcon

    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    setWidgetFontSize(label, math.max(11, math.min(14, Store.GetChatFontSize() - 1)))
    label:SetPoint("LEFT", row, "LEFT", 7, 0)
    label:SetPoint("RIGHT", row, "RIGHT", -5, 0)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    row.label = label

    row:SetScript("OnEnter", function(self)
        local e = self.entry
        if not e or e.kind == "header" or e.kind == "hint" then
            return
        end
        local isSelfMember = (e.kind == "party_member" and e.member)
            and Util.IsSelfPlayer(e.member.key, Store.GetPlayer(e.member.key))
            or false
        if not isSelfMember and e.threadId ~= state.activeThreadId then
            self.bg:SetColorTexture(0.32, 0.24, 0.14, 0.45)
        end
        if GameTooltip then
            if e.kind == "party" and e.party then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                local statusText = e.isLive and "|cff40ff40Live Group|r" or "|cff8c96a6Archived Party|r"
                GameTooltip:AddLine((e.party.title or "Party") .. "  (" .. statusText .. ")", Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
                GameTooltip:AddDoubleLine("Messages:", tostring(e.party.messages and #e.party.messages or 0), 0.72, 0.76, 0.82, 1, 1, 1)
                if e.party.startedAt then
                    GameTooltip:AddDoubleLine("Started:", formatPartyTimestamp(e.party.startedAt), 0.72, 0.76, 0.82, 0.9, 0.9, 0.9)
                end
                local members = getSortedPartyMembers(e.party)
                if #members > 0 then
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine("Members:", 0.55, 0.78, 0.92)
                    for i = 1, math.min(#members, 10) do
                        GameTooltip:AddLine("  " .. Util.ColorizeName(members[i].name, members[i].class), 1, 1, 1)
                    end
                    if #members > 10 then
                        GameTooltip:AddLine("  +" .. (#members - 10) .. " more", 0.65, 0.70, 0.76)
                    end
                end
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Right-click for options", 0.78, 0.72, 0.58)
                GameTooltip:Show()
            elseif e.kind == "dm" and e.dm then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if e.dm.isBNet and e.dm.bnetKey then
                    local bnInfo = Actions.GetBNetFriendInfo(e.dm.bnetKey, e.dm.bnetAccountID)
                    local bnName = (bnInfo and bnInfo.displayName) or e.dm.name
                    GameTooltip:AddLine("|cff52c8ff" .. bnName .. "|r |cff52c8ff[BNet]|r", 1, 1, 1)
                    if bnInfo and bnInfo.battleTag then
                        GameTooltip:AddDoubleLine("BattleTag:", bnInfo.battleTag, 0.72, 0.76, 0.82, 0.72, 0.88, 1.0)
                    elseif e.dm.battleTag then
                        GameTooltip:AddDoubleLine("BattleTag:", e.dm.battleTag, 0.72, 0.76, 0.82, 0.72, 0.88, 1.0)
                    end
                    if bnInfo and bnInfo.isOnline then
                        local statusText = "|cff55e68aOnline|r"
                        if bnInfo.characterName and bnInfo.characterName ~= "" then
                            statusText = "|cff55e68a" .. bnInfo.characterName .. "|r"
                            if bnInfo.areaName and bnInfo.areaName ~= "" then
                                statusText = statusText .. " · " .. bnInfo.areaName
                            end
                        elseif bnInfo.richPresence and bnInfo.richPresence ~= "" then
                            statusText = "|cff55e68a" .. bnInfo.richPresence .. "|r"
                        end
                        GameTooltip:AddDoubleLine("Status:", statusText, 0.72, 0.76, 0.82, 1, 1, 1)
                    elseif bnInfo then
                        GameTooltip:AddDoubleLine("Status:", "|cff8c96a6Offline|r", 0.72, 0.76, 0.82, 1, 1, 1)
                    end
                    if bnInfo and bnInfo.note then
                        GameTooltip:AddDoubleLine("Note:", bnInfo.note, 0.72, 0.76, 0.82, 0.92, 0.86, 0.72)
                    end
                    if e.dm.lastTime and e.dm.lastTime > 0 then
                        GameTooltip:AddDoubleLine("Last Whisper:", Util.FormatRelativeTime(e.dm.lastTime), 0.72, 0.76, 0.82, 0.9, 0.9, 0.9)
                    end
                    if e.dm.isPinned then
                        GameTooltip:AddDoubleLine("Pinned:", "|cffffd133Yes|r", 0.72, 0.76, 0.82, 1, 1, 1)
                    end
                    if e.dm.lastText and e.dm.lastText ~= "" then
                        local preview = (#e.dm.lastText > 64) and (e.dm.lastText:sub(1, 61) .. "...") or e.dm.lastText
                        GameTooltip:AddLine(preview, Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3], true)
                    end
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine("Right-click for options (Invite, Pin, Close DM)", 0.78, 0.72, 0.58)
                    GameTooltip:Show()
                else
                    local dp = Store.GetPlayer(e.dm.playerKey)
                    local friendInfo = Actions.GetFriendInfo(e.dm.playerKey, dp)
                    local dmHeading = Util.ColorizeName(e.dm.name, e.dm.class)
                    if friendInfo then
                        dmHeading = dmHeading .. " " .. Actions.FormatFriendTag(friendInfo)
                    end
                    GameTooltip:AddLine(dmHeading, 1, 1, 1)
                    local isOffline = isPlayerKnownOffline(e.dm.playerKey, dp)
                    if isOffline then
                        GameTooltip:AddDoubleLine("Status:", "|cff8c96a6Offline|r", 0.72, 0.76, 0.82, 1, 1, 1)
                    elseif friendInfo and friendInfo.online then
                        GameTooltip:AddDoubleLine("Status:", "|cff55e68aOnline|r", 0.72, 0.76, 0.82, 1, 1, 1)
                    end
                    if friendInfo and friendInfo.note then
                        GameTooltip:AddDoubleLine("Note:", friendInfo.note, 0.72, 0.76, 0.82, 0.92, 0.86, 0.72)
                    end
                    if e.dm.lastTime and e.dm.lastTime > 0 then
                        GameTooltip:AddDoubleLine("Last Whisper:", Util.FormatRelativeTime(e.dm.lastTime), 0.72, 0.76, 0.82, 0.9, 0.9, 0.9)
                    end
                    if e.dm.isPinned then
                        GameTooltip:AddDoubleLine("Pinned:", "|cffffd133Yes|r", 0.72, 0.76, 0.82, 1, 1, 1)
                    end
                    if e.dm.lastText and e.dm.lastText ~= "" then
                        local preview = (#e.dm.lastText > 64) and (e.dm.lastText:sub(1, 61) .. "...") or e.dm.lastText
                        GameTooltip:AddLine(preview, Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3], true)
                    end
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine("Right-click for options (Profile, /who, Pin, Close DM)", 0.78, 0.72, 0.58)
                    GameTooltip:Show()
                end
            elseif e.kind == "party_member" and e.member then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                local mp = Store.GetPlayer(e.member.key)
                local isSelf = Util.IsSelfPlayer(e.member.key, mp)
                local friendInfo = (not isSelf) and Actions.GetFriendInfo(e.member.key, mp) or nil
                local heading = Util.ColorizeName(e.member.name or e.member.key, e.member.class)
                local isOffline = e.isLive and ((e.member.offline == true) or (friendInfo and friendInfo.online == false))
                if isSelf then
                    heading = heading .. " |cffffd100(You)|r"
                else
                    if friendInfo then
                        heading = heading .. " " .. Actions.FormatFriendTag(friendInfo)
                    end
                    if isOffline then
                        heading = heading .. " |cff8c96a6(Offline)|r"
                    end
                end
                GameTooltip:AddLine(heading, 1, 1, 1)
                if isOffline then
                    GameTooltip:AddDoubleLine("Status:", "|cff8c96a6Offline|r", 0.72, 0.76, 0.82, 1, 1, 1)
                end
                if mp then
                    GameTooltip:AddLine(Util.FormatPlayerSubtitle(mp), 0.88, 0.84, 0.72)
                    if mp.guild and mp.guild ~= "" then
                        GameTooltip:AddLine("<" .. mp.guild .. ">", 0.44, 0.84, 0.54)
                    end
                end
                if friendInfo and friendInfo.note then
                    GameTooltip:AddLine("Note: " .. friendInfo.note, 0.92, 0.86, 0.72, true)
                end
                if not isSelf then
                    GameTooltip:AddLine("Click: Whisper (DM)  ·  Right-click: Options", 0.45, 0.82, 0.65)
                end
                GameTooltip:Show()
            elseif e.kind == "channel" and e.channelName then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine("#" .. e.channelName, Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
                if e.isJoined then
                    local joinedInfo = Actions.GetJoinedChannelInfo(e.channelName)
                    local shardLabel = joinedInfo and Util.FormatShardLabel(joinedInfo.shard) or nil
                    if shardLabel and joinedInfo then
                        GameTooltip:AddLine("Active channel · " .. shardLabel .. " (" .. joinedInfo.rawName .. ")", 0.45, 0.85, 0.88)
                    else
                        GameTooltip:AddLine("Active channel · Ready to send", 0.45, 0.85, 0.55)
                    end
                elseif ns.CITY_ONLY_CHANNELS[e.channelName] then
                    GameTooltip:AddLine("Capital city channel · Read-only outside cities", 0.78, 0.74, 0.62)
                elseif e.channelName == "Guild" or e.channelName == "Officer" then
                    GameTooltip:AddLine("Not currently in a guild", 0.78, 0.74, 0.62)
                else
                    GameTooltip:AddLine("Not currently joined · Viewing saved history", 0.78, 0.74, 0.62)
                end
                if Store.IsChatChannelMuted(e.channelName) then
                    GameTooltip:AddLine("Muted · Hidden from All Chat & unread badges", 0.95, 0.72, 0.36)
                end
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Right-click for options", 0.78, 0.72, 0.58)
                GameTooltip:Show()
            end
        end
    end)
    row:SetScript("OnLeave", function(self)
        local e = self.entry
        if e and e.threadId and e.threadId == state.activeThreadId then
            self.bg:SetColorTexture(0.36, 0.16, 0.10, 0.82)
        elseif e and e.unread and e.unread > 0 then
            self.bg:SetColorTexture(0.34, 0.24, 0.08, 0.34)
        else
            self.bg:SetColorTexture(0, 0, 0, 0)
        end
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    row:SetScript("OnClick", function(self, button)
        local e = self.entry
        if not e then
            return
        end
        if button == "RightButton" then
            openSidebarContextMenu(e)
            return
        end
        if e.kind == "hidden_toggle" then
            state.showHiddenChannels = not state.showHiddenChannels
            ChatWindow.Refresh()
            return
        end
        if e.kind == "party_member" and e.member then
            local mp = Store.GetPlayer(e.member.key)
            if Util.IsSelfPlayer(e.member.key, mp) then
                return
            end
            if IsShiftKeyDown and IsShiftKeyDown() then
                if ns.UI and ns.UI.OpenPlayerProfile then
                    ns.UI.OpenPlayerProfile(e.member.key)
                end
            else
                ChatWindow.OpenDM(e.member.key)
            end
            return
        end
        if not e.threadId then
            return
        end
        if e.kind == "party" and e.party and e.party.id then
            if state.activeThreadId == e.threadId then
                state.expandedParties[e.party.id] = not isPartyExpanded(e.party)
            else
                state.expandedParties[e.party.id] = true
            end
        end
        selectThread(e.threadId)
    end)

    state.sidebarPool[index] = row
    return row
end

local function renderSidebar()
    local entries = buildSidebarEntries()
    local width = math.max(100, (ui.sidebarScroll:GetWidth() or (Layout.CHAT_SIDEBAR_WIDTH - 10)) - 2)
    ui.sidebarChild:SetWidth(width)

    local sideFontSz = math.max(11, math.min(14, Store.GetChatFontSize() - 1))
    local yOffset = 2
    for i = 1, #entries do
        local e = entries[i]
        local row = getOrCreateSidebarRow(i)
        row.entry = e
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", ui.sidebarChild, "TOPLEFT", 0, -yOffset)
        row:SetWidth(width)

        if e.kind == "header" then
            if i > 1 then
                yOffset = yOffset + 4
                row:SetPoint("TOPLEFT", ui.sidebarChild, "TOPLEFT", 0, -yOffset)
            end
            row:SetHeight(SIDEBAR_HEADER_HEIGHT)
            row:EnableMouse(false)
            row.bg:SetColorTexture(0, 0, 0, 0)
            row.accent:Hide()
            row.unreadDot:Hide()
            row.treeLine:Hide()
            row.classIcon:Hide()
            row.expandBtn:Hide()
            row.badgeFrame:Hide()
            row.mutedIcon:Hide()
            row.pinIcon:Hide()
            setWidgetFontSize(row.label, 10)
            row.label:SetAlpha(1.0)
            row.label:ClearAllPoints()
            row.label:SetPoint("LEFT", row, "LEFT", 7, 0)
            row.label:SetPoint("RIGHT", row, "RIGHT", -5, 0)
            row.label:SetText("|cffb09458" .. e.label .. "|r")
            yOffset = yOffset + SIDEBAR_HEADER_HEIGHT
        elseif e.kind == "hint" then
            row:SetHeight(18)
            row:EnableMouse(false)
            row.bg:SetColorTexture(0, 0, 0, 0)
            row.accent:Hide()
            row.unreadDot:Hide()
            row.treeLine:Hide()
            row.classIcon:Hide()
            row.expandBtn:Hide()
            row.badgeFrame:Hide()
            row.mutedIcon:Hide()
            row.pinIcon:Hide()
            setWidgetFontSize(row.label, 11)
            row.label:SetAlpha(1.0)
            row.label:ClearAllPoints()
            row.label:SetPoint("LEFT", row, "LEFT", 7, 0)
            row.label:SetPoint("RIGHT", row, "RIGHT", -5, 0)
            row.label:SetText("|cff6e6658  " .. e.label .. "|r")
            yOffset = yOffset + 18
        elseif e.kind == "hidden_toggle" then
            row:SetHeight(19)
            row:EnableMouse(true)
            row.bg:SetColorTexture(0, 0, 0, 0)
            row.accent:Hide()
            row.unreadDot:Hide()
            row.treeLine:Hide()
            row.classIcon:Hide()
            row.expandBtn:Hide()
            row.badgeFrame:Hide()
            row.mutedIcon:Hide()
            row.pinIcon:Hide()
            setWidgetFontSize(row.label, 11)
            row.label:SetAlpha(0.85)
            row.label:ClearAllPoints()
            row.label:SetPoint("LEFT", row, "LEFT", 9, 0)
            row.label:SetPoint("RIGHT", row, "RIGHT", -5, 0)
            row.label:SetText("|cff8c96a6" .. e.label .. "|r")
            yOffset = yOffset + 19
        elseif e.kind == "party_member" and e.member then
            row:SetHeight(SIDEBAR_MEMBER_HEIGHT)
            row:EnableMouse(true)
            row.bg:SetColorTexture(0, 0, 0, 0)
            row.accent:Hide()
            row.unreadDot:Hide()
            row.badgeFrame:Hide()
            row.mutedIcon:Hide()
            row.pinIcon:Hide()
            row.expandBtn:Hide()
            row.treeLine:Show()
            setWidgetFontSize(row.label, math.max(11, sideFontSz - 1))

            local hasIcon = Widgets.SetClassIcon(row.classIcon, e.member.class)
            row.classIcon:SetShown(hasIcon)
            row.label:ClearAllPoints()
            if hasIcon then
                row.label:SetPoint("LEFT", row.classIcon, "RIGHT", 4, 0)
            else
                row.label:SetPoint("LEFT", row, "LEFT", 16, 0)
            end
            row.label:SetPoint("RIGHT", row, "RIGHT", -5, 0)

            local mp = Store.GetPlayer(e.member.key)
            local isSelf = Util.IsSelfPlayer(e.member.key, mp)
            local friendInfo = (not isSelf) and Actions.GetFriendInfo(e.member.key, mp) or nil
            local isOffline = (not isSelf) and e.isLive and ((e.member.offline == true) or (friendInfo and friendInfo.online == false))
            local fPip = (not isSelf) and Actions.FormatFriendPip(friendInfo) or ""
            local memberName = e.member.name or e.member.key
            local colored = Util.ColorizeName(memberName, e.member.class)
            if row.classIcon.SetDesaturated then
                row.classIcon:SetDesaturated(isOffline and true or false)
            end
            if isSelf then
                row.label:SetText(colored .. " |cff8c96a6(You)|r")
                row.label:SetAlpha(0.68)
                row.classIcon:SetAlpha(0.68)
            elseif isOffline then
                row.label:SetText(fPip .. "|cff8c96a6" .. memberName .. " (Offline)|r")
                row.label:SetAlpha(0.60)
                row.classIcon:SetAlpha(0.50)
            else
                row.label:SetText(fPip .. colored)
                row.label:SetAlpha(e.isArchived and 0.80 or 1.0)
                row.classIcon:SetAlpha(e.isArchived and 0.80 or 1.0)
            end
            yOffset = yOffset + SIDEBAR_MEMBER_HEIGHT
        else
            local isActive = (e.threadId == state.activeThreadId)
            local hasUnread = (e.unread ~= nil) and (e.unread > 0)
            local isPartyRow = (e.kind == "party")
            local isMutedChannel = (e.kind == "channel") and (e.channelName ~= nil) and Store.IsChatChannelMuted(e.channelName) or false
            row:SetHeight(SIDEBAR_ROW_HEIGHT)
            row:EnableMouse(true)
            row.treeLine:Hide()
            row.classIcon:Hide()
            setWidgetFontSize(row.label, sideFontSz)
            row.label:SetAlpha(1.0)
            row.accent:SetShown(isActive)
            if isActive then
                row.bg:SetColorTexture(0.36, 0.16, 0.10, 0.82)
            elseif hasUnread then
                row.bg:SetColorTexture(0.34, 0.24, 0.08, 0.34)
            else
                row.bg:SetColorTexture(0, 0, 0, 0)
            end

            row.expandBtn:SetShown(isPartyRow)
            if isPartyRow then
                row.expandLabel:SetText(e.isExpanded and "v" or ">")
            end

            row.unreadDot:SetShown(hasUnread and not isPartyRow)
            row.badgeFrame:SetShown(hasUnread)
            row.mutedIcon:SetShown(isMutedChannel and not hasUnread)
            local isPinnedDM = (e.kind == "dm") and e.dm ~= nil and e.dm.isPinned == true
            row.pinIcon:ClearAllPoints()
            if hasUnread then
                row.pinIcon:SetPoint("RIGHT", row.badgeFrame, "LEFT", -3, 0)
            else
                row.pinIcon:SetPoint("RIGHT", row, "RIGHT", -5, 0)
            end
            row.pinIcon:SetShown(isPinnedDM)
            if hasUnread then
                if e.kind == "dm" and e.dm and e.dm.isBNet then
                    row.unreadDot:SetColorTexture(0.32, 0.78, 1.00, 1.0)
                    row.badgeBg:SetColorTexture(0.12, 0.44, 0.72, 0.95)
                elseif e.kind == "dm" then
                    row.unreadDot:SetColorTexture(1.00, 0.48, 0.92, 1.0)
                    row.badgeBg:SetColorTexture(0.64, 0.16, 0.52, 0.95)
                elseif e.kind == "party" then
                    row.unreadDot:SetColorTexture(0.58, 0.72, 1.00, 1.0)
                    row.badgeBg:SetColorTexture(0.24, 0.34, 0.72, 0.95)
                else
                    row.unreadDot:SetColorTexture(1.00, 0.80, 0.14, 1.0)
                    row.badgeBg:SetColorTexture(0.72, 0.46, 0.08, 0.94)
                end
                local badgeText = (e.unread > 99) and "99+" or tostring(e.unread)
                row.badge:SetText(badgeText)
                local textW = row.badge:GetStringWidth() or 10
                row.badgeFrame:SetWidth(math.max(17, math.ceil(textW) + 7))
            end

            row.label:ClearAllPoints()
            if isPartyRow then
                row.label:SetPoint("LEFT", row.expandBtn, "RIGHT", 1, 0)
            elseif hasUnread then
                row.label:SetPoint("LEFT", row.unreadDot, "RIGHT", 4, 0)
            else
                row.label:SetPoint("LEFT", row, "LEFT", 7, 0)
            end
            if isPinnedDM then
                row.label:SetPoint("RIGHT", row.pinIcon, "LEFT", -4, 0)
            elseif hasUnread then
                row.label:SetPoint("RIGHT", row.badgeFrame, "LEFT", -4, 0)
            elseif isMutedChannel then
                row.label:SetPoint("RIGHT", row.mutedIcon, "LEFT", -4, 0)
            else
                row.label:SetPoint("RIGHT", row, "RIGHT", -5, 0)
            end

            local displayText = e.label
            if e.kind == "party" and e.isLive then
                displayText = "|cff40ff40*|r |cff" .. (e.colorHex or "aaaaff") .. e.label .. "|r"
            elseif e.kind == "party" and e.isArchived then
                displayText = "|cff8892a0" .. e.label .. "|r"
            elseif e.kind == "channel" then
                local nameColor = hasUnread and "ffffff" or ((e.isJoined and not isMutedChannel) and "dfd4be" or "8f8778")
                local suffix = e.isHidden and " |cff6e6658(hidden)|r" or ""
                displayText = "|cff" .. (e.colorHex or "6eb5d8") .. "#|r |cff" .. nameColor .. e.label .. "|r" .. suffix
                if not isActive and not hasUnread and (not e.isJoined or e.isHidden or isMutedChannel) then
                    row.label:SetAlpha((e.isHidden or isMutedChannel) and 0.56 or 0.62)
                end
            elseif e.kind == "all" then
                displayText = "|cffffd100*|r " .. e.label
            elseif e.kind == "dm" and e.dm then
                if e.dm.isBNet and e.dm.bnetKey then
                    local bnInfo = Actions.GetBNetFriendInfo(e.dm.bnetKey, e.dm.bnetAccountID)
                    local bnName = (bnInfo and bnInfo.displayName) or e.dm.name
                    local isOffline = bnInfo and (not bnInfo.isOnline)
                    if isOffline then
                        displayText = "|cff52c8ff*|r |cff8c96a6" .. bnName .. " (Offline)|r"
                        if not isActive and not hasUnread then
                            row.label:SetAlpha(0.62)
                        end
                    else
                        displayText = "|cff52c8ff*|r |cff52c8ff" .. bnName .. "|r"
                    end
                else
                    local dp = Store.GetPlayer(e.dm.playerKey)
                    local friendInfo = Actions.GetFriendInfo(e.dm.playerKey, dp)
                    local isOffline = isPlayerKnownOffline(e.dm.playerKey, dp)
                    if isOffline then
                        displayText = Actions.FormatFriendPip(friendInfo) .. "|cff8c96a6" .. e.dm.name .. " (Offline)|r"
                        if not isActive and not hasUnread then
                            row.label:SetAlpha(0.62)
                        end
                    else
                        displayText = Actions.FormatFriendPip(friendInfo) .. Util.ColorizeName(e.dm.name, e.dm.class)
                    end
                end
            end
            row.label:SetText(displayText)

            yOffset = yOffset + SIDEBAR_ROW_HEIGHT
        end
        row:Show()
    end

    for i = #entries + 1, #state.sidebarPool do
        state.sidebarPool[i].entry = nil
        state.sidebarPool[i]:Hide()
    end

    state.sidebarContentHeight = math.max(1, yOffset + 4)
    ui.sidebarChild:SetHeight(state.sidebarContentHeight)
    local maxScroll = getSidebarMaxScroll()
    if (ui.sidebarScroll:GetVerticalScroll() or 0) > maxScroll then
        ui.sidebarScroll:SetVerticalScroll(maxScroll)
    end
    updateSidebarScrollbar()
end

---@param row YapperChatMsgRow
local function openMessageContextMenu(row)
    local rawText = row.rawText
    if not rawText and row.msgRef then
        rawText = tostring(row.msgRef.m or "")
    end
    local cleanCopy = Util.StripChatFormatting(tostring(rawText or ""):gsub("^%[To [^%]]+%]%s*", ""))

    if row.isBNet then
        local heading = "|cff52c8ff" .. (row.senderName or "Battle.net") .. "|r"
        ---@type YapperContextMenuItem[]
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
        Widgets.ShowContextMenu(heading, items)
        return
    end

    local senderKey = row.senderKey
    if not senderKey then
        return
    end
    local p = Store.GetPlayer(senderKey)
    local displayName = row.senderName or (p and p.name) or senderKey
    local isSelf = Util.IsSelfPlayer(senderKey, p)
    local heading = Util.ColorizeName(displayName, p and p.class or nil)

    ---@type YapperContextMenuItem[]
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

    local senderPresence = (not isSelf) and Actions.GetPlayerPresence(senderKey, p) or nil
    local senderOffline = (senderPresence ~= nil) and (senderPresence.status == "offline")

    if not isSelf and state.activeThreadId ~= ("dm:" .. senderKey) then
        table.insert(items, {
            label = senderOffline and "Direct Message (Offline)" or "Direct Message (Whisper)",
            disabled = senderOffline,
            onClick = function()
                ChatWindow.OpenDM(senderKey)
            end,
        })
    end

    table.insert(items, {
        label = "View Profile",
        onClick = function()
            if ns.UI and ns.UI.OpenPlayerProfile then
                ns.UI.OpenPlayerProfile(senderKey)
            end
        end,
    })

    if not isSelf then
        local whoDisabled = senderOffline and senderPresence ~= nil and senderPresence.isLive
        table.insert(items, {
            label = whoDisabled and "/who Lookup (Offline)" or "/who Lookup",
            disabled = whoDisabled,
            onClick = function()
                Actions.LookupWho(senderKey, Store.GetPlayer(senderKey), function()
                    ChatWindow.Refresh()
                end)
            end,
        })
    end

    table.insert(items, { isDivider = true })
    table.insert(items, {
        label = "Echo to Blizzard Chat (Report)",
        onClick = function()
            Actions.EchoChatLink(senderKey, Store.GetPlayer(senderKey), row.msgRef --[[@as YapperMessage?]])
        end,
    })

    Widgets.ShowContextMenu(heading, items)
end

---@param index integer
---@return YapperChatMsgRow
local function getOrCreateMsgRow(index)
    local row = state.msgPool[index]
    if row then
        return row
    end

    row = CreateFrame("Button", nil, ui.msgChild) --[[@as YapperChatMsgRow]]
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local highlight = row:CreateTexture(nil, "BACKGROUND")
    highlight:SetAllPoints(row)
    highlight:SetColorTexture(1.00, 0.84, 0.30, 0.12)
    highlight:Hide()
    row.highlight = highlight

    local hoverBg = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    hoverBg:SetAllPoints(row)
    hoverBg:SetColorTexture(0.75, 0.62, 0.35, 0.10)
    hoverBg:Hide()
    row.hoverBg = hoverBg

    local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    setWidgetFontSize(text, Store.GetChatFontSize())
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

    row:SetScript("OnEnter", function(self)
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
            GameTooltip:AddLine("Click: Open DM  ·  Shift-click: Profile", 0.45, 0.82, 0.65)
            GameTooltip:Show()
        end,
        onPlayerClick = function(_, pKey)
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
        if button == "RightButton" and (self.senderKey or self.isBNet) then
            openMessageContextMenu(self)
        end
    end)

    state.msgPool[index] = row
    return row
end

---@param lines YapperRenderedLine[]
---@param emptyMessage string
---@param includeCurrentFooter? boolean
---@param liveShard? string
local function renderMessageLines(lines, emptyMessage, includeCurrentFooter, liveShard)
    local totalCount = #lines
    local contentWidth = math.max(180, (ui.msgScroll:GetWidth() or 340) - 4)
    ui.msgChild:SetWidth(contentWidth)

    if totalCount == 0 then
        ui.msgEmpty:SetText(emptyMessage)
        ui.msgEmpty:Show()
        for i = 1, #state.msgPool do
            state.msgPool[i]:Hide()
        end
        state.msgContentHeight = 1
        ui.msgChild:SetHeight(1)
        ui.msgScroll:SetVerticalScroll(0)
        updateMsgScrollbar()
        return
    end

    ui.msgEmpty:Hide()
    local startIdx = math.max(1, totalCount - MAX_RENDERED_MESSAGES + 1)

    -- Insert horizontal session and shard-transition dividers
    ---@type YapperRenderedLine[]
    local displayLines = {}
    local prevTs = nil
    local prevShard = nil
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

    local displayCount = #displayLines
    local yOffset = 2
    local poolIdx = 0
    local fontSize = Store.GetChatFontSize()

    for i = 1, displayCount do
        poolIdx = poolIdx + 1
        local entry = displayLines[i]
        local nextEntry = displayLines[i + 1]
        local row = getOrCreateMsgRow(poolIdx)

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", ui.msgChild, "TOPLEFT", 0, -yOffset)
        row:SetWidth(contentWidth)

        if entry.isSessionBreak then
            row:EnableMouse(false)
            row.isSessionBreak = true
            row.senderKey = nil
            row.senderName = nil
            row.rawText = nil
            row.isBNet = nil
            row.bnetKey = nil
            row.msgRef = nil
            row.text:Hide()
            row.highlight:Hide()
            row.hoverBg:Hide()
            row.divider:Hide()
            if entry.dividerTone == "shard" then
                row.sessionLabel:SetTextColor(0.56, 0.84, 0.94)
                row.sessionLeftLine:SetColorTexture(0.36, 0.68, 0.78, 0.55)
                row.sessionRightLine:SetColorTexture(0.36, 0.68, 0.78, 0.55)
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
            row.sessionLabel:Hide()
            row.sessionLeftLine:Hide()
            row.sessionRightLine:Hide()
            row.text:Show()
            setWidgetFontSize(row.text, fontSize)
            row.text:SetWidth(contentWidth - 8)
            row.text:SetText(entry.line)
            row.highlight:SetShown(entry.isMatch)
            row.senderKey = entry.senderKey
            row.senderName = entry.senderName
            row.rawText = entry.rawText
            row.isBNet = entry.isBNet
            row.bnetKey = entry.bnetKey
            row.msgRef = entry.msgRef

            local textHeight = row.text:GetStringHeight()
            if not textHeight or textHeight < fontSize then
                textHeight = fontSize + 2
            end
            local rowHeight = math.ceil(textHeight) + 8
            row:SetHeight(rowHeight)
            row.divider:SetShown(i < displayCount and not (nextEntry and nextEntry.isSessionBreak))
            row:Show()

            yOffset = yOffset + rowHeight
        end
    end

    for i = poolIdx + 1, #state.msgPool do
        state.msgPool[i].isSessionBreak = nil
        state.msgPool[i].senderKey = nil
        state.msgPool[i].senderName = nil
        state.msgPool[i].rawText = nil
        state.msgPool[i].isBNet = nil
        state.msgPool[i].bnetKey = nil
        state.msgPool[i].msgRef = nil
        state.msgPool[i]:Hide()
    end

    state.msgContentHeight = math.max(1, yOffset + 2)
    ui.msgChild:SetHeight(state.msgContentHeight)
    local maxScroll = getMsgMaxScroll()
    if state.pinnedToBottom then
        ui.msgScroll:SetVerticalScroll(maxScroll)
    elseif (ui.msgScroll:GetVerticalScroll() or 0) > maxScroll then
        ui.msgScroll:SetVerticalScroll(maxScroll)
    end
    updateMsgScrollbar()
end

local function configureComposeBar(mode, placeholderText, showCycleBtn, cycleLabel, cycleColorHex, readOnlyMessage, joinChannelName)
    if mode == "readonly" then
        ui.composeInput:ClearFocus()
        ui.inputWrap:Hide()
        ui.targetCycleBtn:Hide()
        ui.readOnlyBar:Show()
        ui.readOnlyText:SetText(readOnlyMessage or "Read-only archive")
        state.joinableChannelName = joinChannelName
        if ui.readOnlyJoinBtn then
            local canJoin = type(joinChannelName) == "string" and joinChannelName ~= ""
            ui.readOnlyJoinBtn:SetShown(canJoin)
            ui.readOnlyText:ClearAllPoints()
            ui.readOnlyText:SetPoint("LEFT", ui.readOnlyBar, "LEFT", 8, 0)
            if canJoin then
                ui.readOnlyText:SetPoint("RIGHT", ui.readOnlyJoinBtn, "LEFT", -6, 0)
                ui.readOnlyText:SetJustifyH("LEFT")
            else
                ui.readOnlyText:SetPoint("RIGHT", ui.readOnlyBar, "RIGHT", -8, 0)
                ui.readOnlyText:SetJustifyH("CENTER")
            end
        end
        return
    end

    state.joinableChannelName = nil
    if ui.readOnlyJoinBtn then
        ui.readOnlyJoinBtn:Hide()
    end
    ui.readOnlyBar:Hide()
    ui.inputWrap:Show()
    ui.composePlaceholder:SetText(placeholderText or "Type a message...")
    ui.composePlaceholder:SetShown((ui.composeInput:GetText() or "") == "")

    if showCycleBtn then
        ui.targetCycleBtn:Show()
        if ui.targetCycleBtn._label then
            ui.targetCycleBtn._label:SetText("|cff" .. (cycleColorHex or "f0f0f0") .. (cycleLabel or "Say") .. "|r")
        end
        ui.inputWrap:ClearAllPoints()
        ui.inputWrap:SetPoint("TOPLEFT", ui.targetCycleBtn, "TOPRIGHT", 4, 0)
        ui.inputWrap:SetPoint("BOTTOMRIGHT", ui.composeBar, "BOTTOMRIGHT", 0, 0)
    else
        ui.targetCycleBtn:Hide()
        ui.inputWrap:ClearAllPoints()
        ui.inputWrap:SetPoint("TOPLEFT", ui.composeBar, "TOPLEFT", 0, 0)
        ui.inputWrap:SetPoint("BOTTOMRIGHT", ui.composeBar, "BOTTOMRIGHT", 0, 0)
    end
end

local function sendFromComposeBox()
    local text = ui.composeInput:GetText() or ""
    local trimmed = Util.Trim(text)
    if trimmed == "" then
        return false
    end
    if trimmed:sub(1, 1) == "/" and ChatFrame_OpenChat then
        ui.composeInput:SetText("")
        ui.composeInput:ClearFocus()
        ChatFrame_OpenChat(trimmed)
        return true
    end

    local kind, val = parseThreadId(state.activeThreadId)
    local sent = false

    if kind == "all" then
        sent = Actions.SendChat(text, state.allChatTarget.chatType, state.allChatTarget.target)
    elseif kind == "dm" then
        local partner = Store.GetPlayer(val)
        if Actions.GetPlayerPresence(val, partner).status == "offline" then
            Util.Print(((partner and partner.name) or val) .. " is currently offline.")
            return false
        end
        sent = Actions.SendWhisper(val, partner, text)
    elseif kind == "bnet" then
        local thread = Store.GetBNetThread(val)
        local bnInfo = Actions.GetBNetFriendInfo(val, thread and thread.lastAccountID or nil)
        if bnInfo and not bnInfo.isOnline then
            Util.Print((bnInfo.displayName or val) .. " is currently offline on Battle.net.")
            return false
        end
        sent = Actions.SendBNetWhisper(val, text, thread and thread.lastAccountID or nil)
    elseif kind == "party" then
        local party = Store.GetPartyById(val)
        if party and party.active then
            local instanceCat = LE_PARTY_CATEGORY_INSTANCE or (Enum and Enum.PartyCategory and Enum.PartyCategory.Instance) or 2
            if IsInGroup and IsInGroup(instanceCat) then
                sent = Actions.SendChat(text, "INSTANCE_CHAT")
            elseif IsInRaid and IsInRaid() then
                sent = Actions.SendChat(text, "RAID")
            elseif IsInGroup and IsInGroup() then
                sent = Actions.SendChat(text, "PARTY")
            else
                Util.Print("You are no longer in a group.")
            end
        end
    elseif kind == "channel" then
        if val == "Local" then
            sent = Actions.SendChat(text, state.localSubMode)
        elseif val == "Guild" then
            sent = Actions.SendChat(text, "GUILD")
        elseif val == "Officer" then
            sent = Actions.SendChat(text, "OFFICER")
        else
            sent = Actions.SendChat(text, "CHANNEL", val)
        end
    end

    if sent then
        pushSentHistory(text)
        state.historyIndex = nil
        state.historyStash = ""
        state.drafts[state.activeThreadId] = nil
        ui.composeInput:SetText("")
        state.pinnedToBottom = true
    end
end

---@param subText? string
local function setThreadHeaderSub(subText)
    local hasSub = (type(subText) == "string" and subText ~= "")
    if ui.threadHeader then
        ui.threadHeader:SetHeight(hasSub and HEADER_HEIGHT or COMPACT_HEADER_HEIGHT)
    end
    if ui.threadSubWrap then
        ui.threadSubWrap:SetShown(hasSub)
    end
    if ui.threadSub then
        ui.threadSub:SetText(hasSub and subText or "")
    end
    if ui.threadTitle and ui.threadHeader then
        ui.threadTitle:ClearAllPoints()
        if hasSub then
            ui.threadTitle:SetPoint("TOPLEFT", ui.threadHeader, "TOPLEFT", 8, -6)
            ui.threadTitle:SetPoint("TOPRIGHT", ui.threadSearchBox, "TOPLEFT", -8, -6)
        else
            ui.threadTitle:SetPoint("LEFT", ui.threadHeader, "LEFT", 8, 0)
            ui.threadTitle:SetPoint("RIGHT", ui.threadSearchBox, "LEFT", -8, 0)
        end
    end
end

local function renderActiveConversation()
    local kind, val = parseThreadId(state.activeThreadId)
    local needle = Util.Trim(state.threadSearchQuery):lower()

    if kind == "party" and not Store.GetPartyById(val) then
        state.activeThreadId = "all"
        kind, val = "all", ""
    end

    local isDM = (kind == "dm")
    local isParty = (kind == "party")
    ui.dmProfileBtn:SetShown(isDM)
    ui.dmWhoBtn:SetShown(isDM)
    ui.partyHubBtn:SetShown(isParty)
    ui.partyLootBtn:SetShown(isParty)
    ui.threadSearchBox:SetShown((not isDM) and (not isParty))

    ---@type YapperRenderedLine[]
    local rendered = {}

    if kind == "party" then
        local party = Store.GetPartyById(val)
        if not party then
            return
        end
        local groupType = party.isRaid and "Raid" or "Party"
        if party.active then
            ui.threadTitle:SetText(string.format("|cff40ff40[LIVE]|r %s  ·  |cffffd100%s|r", groupType, party.title or groupType))
            configureComposeBar("input", "Message " .. groupType .. " (Enter to send)...", false)
        else
            local ts = formatPartyTimestamp(party.endedAt or party.startedAt)
            ui.threadTitle:SetText(string.format("|cff9aa4b4Archived %s|r  ·  |cfff2e6cc%s|r  |cff7c8798(%s)|r", groupType, party.title or groupType, ts))
            configureComposeBar("readonly", nil, false, nil, nil, "Archived party — click a member above to start a whisper")
        end

        local members = getSortedPartyMembers(party)
        if #members > 0 then
            local parts = {}
            for i = 1, math.min(#members, 12) do
                local m = members[i]
                local mp = Store.GetPlayer(m.key)
                local colored = Util.ColorizeName(m.name, m.class)
                if Util.IsSelfPlayer(m.key, mp) then
                    parts[i] = colored .. " |cff7c8798(You)|r"
                else
                    local friendInfo = Actions.GetFriendInfo(m.key, mp)
                    local fPip = Actions.FormatFriendPip(friendInfo)
                    local isOffline = party.active and ((m.offline == true) or (friendInfo and friendInfo.online == false))
                    if isOffline then
                        parts[i] = fPip .. string.format("|Hyapperdm:%s|h|cff7c8798%s (Offline)|r|h", m.key, m.name)
                    else
                        parts[i] = fPip .. string.format("|Hyapperdm:%s|h%s|h", m.key, colored)
                    end
                end
            end
            local tail = (#members > 12) and (" |cff7c8798+" .. (#members - 12) .. " more|r") or ""
            setThreadHeaderSub("|cff8c96a6Members:|r " .. table.concat(parts, " |cff5e6775·|r ") .. tail)
        else
            setThreadHeaderSub("|cff8c96a6No party members recorded yet|r")
        end

        local msgs = party.messages or {}
        for i = 1, #msgs do
            local m = msgs[i]
            local body = tostring(m.m or "")
            local matchesSearch = (needle == "")
                or body:lower():find(needle, 1, true)
                or (m.senderName or ""):lower():find(needle, 1, true)
            if matchesSearch then
                local tsPrefix = Util.FormatChatTimestampPrefix(m.t)
                local sp = Store.GetPlayer(m.senderKey)
                local coloredSender = Util.ColorizeName(m.senderName or m.senderKey, m.senderClass)
                local isSelf = Util.IsSelfPlayer(m.senderKey, sp)
                local fPip = (not isSelf) and Actions.FormatFriendPip(Actions.GetFriendInfo(m.senderKey, sp)) or ""
                local senderLink = isSelf
                    and coloredSender
                    or (fPip .. string.format("|Hyapperplayer:%s|h%s|h", m.senderKey, coloredSender))
                local linkified = Util.LinkifyURLs(body)
                local msgText, isHighlight = Util.HighlightText(linkified, state.threadSearchQuery, "ffd84d")
                local tag = (m.chatType == "Instance" or m.chatType == "Raid")
                    and ("|cff" .. (ns.CHANNEL_COLORS[m.chatType] or "ff7f00") .. "[" .. m.chatType .. "]|r ")
                    or ""
                table.insert(rendered, {
                    line = string.format("%s%s%s: %s", tsPrefix, tag, senderLink, msgText),
                    isMatch = isHighlight,
                    timestamp = m.t,
                    senderKey = m.senderKey,
                    senderName = m.senderName or m.senderKey,
                    rawText = body,
                    msgRef = m,
                })
            end
        end

        local emptyMsg = party.active
            and "No messages in this party yet.\nType below to chat with your group!"
            or "No messages match your filter in this archived party."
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
            setThreadHeaderSub(sub)
        else
            setThreadHeaderSub("|cff8c96a6Direct Message (Whisper)|r")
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
            configureComposeBar("readonly", nil, false, nil, nil, offlineMsg)
        else
            configureComposeBar("input", "Whisper " .. partnerName .. " (Enter to send)...", false)
        end

        local dmMsgs = Store.GetDMConversation(val)
        local dmStart = math.max(1, #dmMsgs - MAX_RENDERED_MESSAGES + 1)
        for i = dmStart, #dmMsgs do
            local m = dmMsgs[i]
            local tsPrefix = Util.FormatChatTimestampPrefix(m.t)
            local linkified = Util.LinkifyURLs(m.m)
            local senderDisplay = m.isOutgoing
                and "|cffffb3ffYou|r"
                or string.format("|Hyapperplayer:%s|h%s|h", m.senderKey, Util.ColorizeName(m.senderName, m.senderClass))
            table.insert(rendered, {
                line = string.format("%s%s: %s", tsPrefix, senderDisplay, linkified),
                isMatch = false,
                timestamp = m.t,
                senderKey = m.senderKey,
                senderName = m.isOutgoing and "You" or m.senderName,
                rawText = m.m,
                msgRef = m.msg,
            })
        end

        renderMessageLines(rendered, "No whispers with " .. partnerName .. " yet.\nType below to start a private conversation.", true)
        return
    end

    if kind == "bnet" then
        local thread = Store.GetBNetThread(val)
        local bnInfo = Actions.GetBNetFriendInfo(val, thread and thread.lastAccountID or nil)
        local displayName = (bnInfo and bnInfo.displayName) or (thread and thread.name) or val
        local battleTag = (bnInfo and bnInfo.battleTag) or (thread and thread.battleTag) or nil

        local bnTitle = "|cff52c8ff" .. displayName .. "|r |cff52c8ff[BNet]|r"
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
        setThreadHeaderSub(table.concat(subParts, "  |cff5e6775·|r "))

        if bnInfo and not bnInfo.isOnline then
            configureComposeBar("readonly", nil, false, nil, nil, displayName .. " is currently offline on Battle.net")
        else
            configureComposeBar("input", "Battle.net whisper " .. displayName .. " (Enter to send)...", false)
        end

        local bnMsgs = Store.GetBNetConversation(val)
        for i = 1, #bnMsgs do
            local m = bnMsgs[i]
            local body = tostring(m.m or "")
            local matchesSearch = (needle == "") or body:lower():find(needle, 1, true)
            if matchesSearch then
                local tsPrefix = Util.FormatChatTimestampPrefix(m.t)
                local linkified = Util.LinkifyURLs(body)
                local msgText, isHighlight = Util.HighlightText(linkified, state.threadSearchQuery, "ffd84d")
                local senderDisplay = m.isOutgoing
                    and "|cff82d8ffYou|r"
                    or ("|cff52c8ff" .. displayName .. "|r")
                table.insert(rendered, {
                    line = string.format("%s%s: %s", tsPrefix, senderDisplay, msgText),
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

        renderMessageLines(rendered, "No Battle.net whispers with " .. displayName .. " yet.\nType below to send a message.", true)
        return
    end

    -- Channel or All Chat
    local channelId = nil
    local liveChannelShard = nil
    if kind == "channel" then
        channelId = Store.GetChannelId(val)
        local chanColor = Util.GetChannelColor(val)
        local joinedInfo = (val ~= "Local" and val ~= "Guild" and val ~= "Officer")
            and Actions.GetJoinedChannelInfo(val)
            or nil
        liveChannelShard = joinedInfo and joinedInfo.shard or nil
        local headerShardLabel = Util.FormatShardLabel(liveChannelShard)
        local headerShardSuffix = headerShardLabel and ("  |cff72b8cc· " .. headerShardLabel .. "|r") or ""
        ui.threadTitle:SetText("|cff" .. chanColor .. "#|r " .. val .. headerShardSuffix)

        if val == "Local" then
            local isYell = (state.localSubMode == "YELL")
            configureComposeBar(
                "input",
                isYell and "Yell nearby (Enter to send)..." or "Say nearby (Enter to send)...",
                true,
                isYell and "Yell" or "Say",
                isYell and "ff4c4c" or "f0f0f0"
            )
            setThreadHeaderSub(nil)
        else
            local joined = isChannelCurrentlyJoined(val)
            if joined then
                configureComposeBar("input", "Message #" .. val .. " (Enter to send)...", false)
                setThreadHeaderSub(ns.CITY_ONLY_CHANNELS[val] and "|cff8c96a6Capital city channel|r" or nil)
            elseif ns.CITY_ONLY_CHANNELS[val] then
                configureComposeBar("readonly", nil, false, nil, nil, "Capital city channel (read-only outside cities) · Click any name to whisper")
                setThreadHeaderSub("|cff8c96a6Capital city channel · Read-only outside cities|r")
            elseif val == "Guild" or val == "Officer" then
                configureComposeBar("readonly", nil, false, nil, nil, "You are not currently in a guild")
                setThreadHeaderSub(nil)
            else
                configureComposeBar("readonly", nil, false, nil, nil, "Not joined in #" .. val .. " (viewing saved history)", val)
                setThreadHeaderSub(nil)
            end
        end
    else
        ui.threadTitle:SetText("|cffffd100*|r All Chat")
        setThreadHeaderSub(nil)
        configureComposeBar(
            "input",
            "Message " .. state.allChatTarget.label .. " (Enter to send)...",
            true,
            state.allChatTarget.label,
            state.allChatTarget.colorHex
        )
    end

    local feedItems = {}
    if kind == "all" or channelId then
        feedItems = Store.GetFeed("all", channelId, nil, nil, state.threadSearchQuery)
    end

    local feedStart = math.max(1, #feedItems - MAX_RENDERED_MESSAGES + 1)
    for i = feedStart, #feedItems do
        local item = feedItems[i]
        local p = Store.GetPlayer(item.playerKey)
        local displayName = (p and p.name) or item.playerKey
        local classFile = p and p.class or nil
        local tsPrefix = Util.FormatChatTimestampPrefix(item.t)
        local coloredSender = Util.ColorizeName(displayName, classFile)
        local isSelf = Util.IsSelfPlayer(item.playerKey, p)
        local fPip = (not isSelf) and Actions.FormatFriendPip(Actions.GetFriendInfo(item.playerKey, p)) or ""
        local senderLink = isSelf
            and coloredSender
            or (fPip .. string.format("|Hyapperplayer:%s|h%s|h", item.playerKey, coloredSender))
        local rawMsg = Util.LinkifyURLs(tostring(item.m or ""))
        local msgText, isMatch = Util.HighlightText(rawMsg, state.threadSearchQuery, "ffd84d")
        local repeatSuffix = (item.repeatCount and item.repeatCount > 1)
            and (" |cffffd100(x" .. item.repeatCount .. ")|r")
            or ""

        local line
        if kind == "all" then
            local chName = Store.GetChannelName(item.c)
            local chColor = Util.GetChannelColor(chName)
            line = string.format("%s|cff%s[%s]|r %s: %s%s", tsPrefix, chColor, chName, senderLink, msgText, repeatSuffix)
        else
            local zoneSuffix = ""
            if item.z then
                local zName = Store.GetZoneName(item.z)
                if zName then
                    zoneSuffix = "|cff7c8798(" .. zName .. ")|r "
                end
            end
            line = string.format("%s%s%s: %s%s", tsPrefix, zoneSuffix, senderLink, msgText, repeatSuffix)
        end

        table.insert(rendered, {
            line = line,
            isMatch = isMatch,
            timestamp = item.t,
            shard = (kind == "channel") and item.sh or nil,
            senderKey = item.playerKey,
            senderName = displayName,
            rawText = tostring(item.m or ""),
            msgRef = item.msg,
        })
    end

    local emptyMsg = (kind == "channel")
        and ("No saved messages in #" .. val .. " yet.")
        or "No messages recorded yet."
    renderMessageLines(rendered, emptyMsg, true, liveChannelShard)
end

local function anchorChatToBottomLeft()
    Widgets.AnchorToBottomLeft(ui.frame, Store.SaveChatWindowPosition)
end

local function syncEscProxy()
    if not ui.escProxy then
        return
    end
    local shouldShow = ui.frame and ui.frame:IsShown() and (not state.isCollapsed)
    state.syncingEscProxy = true
    ui.escProxy:SetShown(shouldShow and true or false)
    state.syncingEscProxy = false
end

local function updateChatTitleText()
    if not ui.titleText then
        return
    end
    local unread = Store.GetTotalUnread()
    if state.isCollapsed and unread > 0 then
        local countStr = (unread > 99) and "99+" or tostring(unread)
        ui.titleText:SetText("Yapper - Chat |cffffd100(" .. countStr .. ")|r")
    else
        ui.titleText:SetText("Yapper - Chat")
    end
end

local function notifyExternalBadges()
    updateChatTitleText()
    if ns.UI and ns.UI.UpdateChatUnreadBadge then
        ns.UI.UpdateChatUnreadBadge()
    end
    if ns.UI and ns.UI.MinimapButton and ns.UI.MinimapButton.UpdateUnreadBadge then
        ns.UI.MinimapButton.UpdateUnreadBadge()
    end
end

local function syncEnterBinding()
    if not ui.enterBindingOwner then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        state.pendingBindingSync = true
        return
    end
    state.pendingBindingSync = false
    if ClearOverrideBindings then
        ClearOverrideBindings(ui.enterBindingOwner)
    end

    -- Keep the override active whenever Yapper Chat is open & Enter capture is ON
    -- (minimizing/maximizing is handled dynamically inside enterFocusBtn's OnClick,
    -- avoiding Clear/Set churn and working seamlessly even during combat).
    if ui.frame and ui.frame:IsShown() and Store.GetChatCaptureEnter() and SetOverrideBindingClick then
        local bound = {}
        local function bindKey(key)
            if type(key) ~= "string" or key == "" or key == "/" or bound[key] then
                return
            end
            bound[key] = true
            SetOverrideBindingClick(ui.enterBindingOwner, true, key, "YapperChatEnterFocusBtn", "LeftButton")
        end
        bindKey("ENTER")
        if GetBindingKey then
            local k1, k2 = GetBindingKey("OPENCHAT")
            bindKey(k1)
            bindKey(k2)
        end
    end
end

function ChatWindow.SyncEnterBinding()
    syncEnterBinding()
end

---@param collapsed boolean
---@param skipPersist? boolean
local function applyCollapsedState(collapsed, skipPersist)
    state.isCollapsed = collapsed and true or false
    if not ui.frame then
        return
    end

    if not skipPersist then
        anchorChatToBottomLeft()
        Store.SetChatWindowCollapsed(state.isCollapsed)
    end

    state.applyingCollapse = true
    if state.isCollapsed then
        state.isFocused = false
        Widgets.HideContextMenu()
        if ui.composeInput then
            ui.composeInput:ClearFocus()
        end
        if ui.threadSearchBox and ui.threadSearchBox.editBox then
            ui.threadSearchBox.editBox:ClearFocus()
        end
        if ui.body then
            ui.body:Hide()
        end
        if ui.resizeHandle then
            ui.resizeHandle:Hide()
        end
        ui.frame:SetHeight(Layout.TITLE_HEIGHT + 8)
    else
        ui.frame:SetHeight(state.expandedHeight or Layout.CHAT_HEIGHT)
        if ui.body then
            ui.body:Show()
        end
        if ui.resizeHandle then
            ui.resizeHandle:Show()
        end
    end
    state.applyingCollapse = false

    if ui.collapseBtn and ui.collapseBtn._label then
        ui.collapseBtn._label:SetText(state.isCollapsed and "+" or "-")
    end
    updateChatTitleText()
    syncEscProxy()

    if not state.isCollapsed and not skipPersist then
        state.isFocused = true
        clearUnreadForActiveView()
        ChatWindow.Refresh()
    end
end

function ChatWindow.ApplyTypography()
    local sz = Store.GetChatFontSize()
    local sideSz = math.max(11, math.min(14, sz - 1))
    setWidgetFontSize(ui.composeInput, sz)
    setWidgetFontSize(ui.composePlaceholder, sz)
    setWidgetFontSize(ui.threadSub, sideSz)
    ChatWindow.Refresh()
end

function ChatWindow.ApplyOpacity()
    if ui.frame then
        ui.frame:SetAlpha(Store.GetWindowOpacity())
    end
end

local function updateConfigWarningBanner()
    if not ui.configBanner or not ui.msgWrap or not ui.threadHeader then
        return
    end
    local showBanner = false
    if not state.dismissedConfigWarning and Actions.AuditBlizzardChatConfig then
        local audit = Actions.AuditBlizzardChatConfig()
        if audit.hasIssues then
            showBanner = true
            ui.configBannerText:SetText("|cffffc252! " .. audit.summary .. "|r")
        end
    end

    ui.configBanner:SetShown(showBanner)
    ui.msgWrap:ClearAllPoints()
    if showBanner then
        ui.msgWrap:SetPoint("TOPLEFT", ui.configBanner, "BOTTOMLEFT", 0, -4)
    else
        ui.msgWrap:SetPoint("TOPLEFT", ui.threadHeader, "BOTTOMLEFT", 0, -5)
    end
    ui.msgWrap:SetPoint("BOTTOMRIGHT", ui.composeBar, "TOPRIGHT", 0, 5)
end

function ChatWindow.Refresh()
    if not ui.frame or not ui.frame:IsShown() then
        notifyExternalBadges()
        return
    end
    if state.isCollapsed then
        notifyExternalBadges()
        return
    end
    if isChatFocused() then
        clearUnreadForActiveView()
    end
    notifyExternalBadges()
    updateConfigWarningBanner()
    renderSidebar()
    renderActiveConversation()
end

---@param threadId string
---@param isSelf? boolean
function ChatWindow.OnNewMessage(threadId, isSelf)
    if not threadId or threadId == "" then
        return
    end
    local isVisibleExpanded = ui.frame and ui.frame:IsShown() and (not state.isCollapsed)
    local isMutedChannel = (threadId:sub(1, 8) == "channel:") and Store.IsChatChannelMuted(threadId:sub(9)) or false
    local isActivelyReading = isChatFocused() and isThreadCoveredByActiveView(threadId)
    if not isSelf and not isActivelyReading and not isMutedChannel then
        Store.IncrementUnread(threadId)
        local isDirect = (threadId:sub(1, 3) == "dm:") or (threadId:sub(1, 5) == "bnet:")
        if isDirect and (not isVisibleExpanded) and Store.GetChatWhisperSound() and PlaySound then
            local tellSound = (_G["SOUNDKIT"] and _G["SOUNDKIT"].TELL_MESSAGE) or 3081
            pcall(PlaySound, tellSound, "Master")
        end
    end
    notifyExternalBadges()
end

function ChatWindow.OnGlobalMouseDown()
    if not ui.frame or not ui.frame:IsShown() or state.isCollapsed then
        state.isFocused = false
        return
    end
    local overChat = ui.frame.IsMouseOver and ui.frame:IsMouseOver() or false
    if overChat then
        local hadUnread = Store.GetTotalUnread() > 0
        state.isFocused = true
        clearUnreadForActiveView()
        if hadUnread then
            notifyExternalBadges()
            renderSidebar()
        end
    else
        state.isFocused = false
    end
end

function ChatWindow.OnCombatStarted()
    state.isFocused = false
end

---@param party YapperPartyThread
function ChatWindow.OnPartyJoined(party)
    if not party or not party.id then
        return
    end
    local kind = parseThreadId(state.activeThreadId)
    if kind == "party" then
        state.activeThreadId = "party:" .. party.id
        Store.SetLastChatThread(state.activeThreadId)
        state.pinnedToBottom = true
    end
    ChatWindow.Refresh()
end

function ChatWindow.OnCombatEnded()
    if state.pendingBindingSync then
        syncEnterBinding()
    end
end

---@param playerKey string
function ChatWindow.OpenDM(playerKey)
    if type(playerKey) ~= "string" or playerKey == "" then
        return
    end
    Store.UndismissDM(playerKey)
    ChatWindow.Show()
    if state.isCollapsed then
        applyCollapsedState(false)
    end
    selectThread("dm:" .. playerKey)
    if ui.composeInput and ui.inputWrap:IsShown() then
        ui.composeInput:SetFocus()
    end
end

---@param bnetKey string
function ChatWindow.OpenBNetDM(bnetKey)
    if type(bnetKey) ~= "string" or bnetKey == "" then
        return
    end
    Store.UndismissDM("bnet:" .. bnetKey)
    ChatWindow.Show()
    if state.isCollapsed then
        applyCollapsedState(false)
    end
    selectThread("bnet:" .. bnetKey)
    if ui.composeInput and ui.inputWrap:IsShown() then
        ui.composeInput:SetFocus()
    end
end

function ChatWindow.ToggleCollapse()
    if not ui.frame then
        return
    end
    if not ui.frame:IsShown() then
        ChatWindow.Show()
        if state.isCollapsed then
            applyCollapsedState(false)
        end
        return
    end
    applyCollapsedState(not state.isCollapsed)
end

function ChatWindow.Show()
    if not ui.frame then
        return
    end
    ui.frame:Show()
    state.isFocused = not state.isCollapsed
    Store.SetChatWindowShown(true)
    syncEnterBinding()
    syncEscProxy()
    ChatWindow.Refresh()
end

function ChatWindow.Hide()
    if not ui.frame then
        return
    end
    state.isFocused = false
    Widgets.HideContextMenu()
    if ui.composeInput then
        ui.composeInput:ClearFocus()
    end
    if ui.threadSearchBox and ui.threadSearchBox.editBox then
        ui.threadSearchBox.editBox:ClearFocus()
    end
    ui.frame:Hide()
    Store.SetChatWindowShown(false)
    syncEnterBinding()
    syncEscProxy()
end

function ChatWindow.Toggle()
    if not ui.frame then
        return
    end
    if ui.frame:IsShown() then
        ChatWindow.Hide()
    else
        ChatWindow.Show()
    end
end

---@return boolean
function ChatWindow.IsShown()
    return ui.frame and ui.frame:IsShown() or false
end

local function buildTitleBar(parent)
    local titleBar = Widgets.CreateHeaderBar(parent, Layout.TITLE_HEIGHT)
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    titleBar:SetScript("OnDragStart", function()
        ui.frame:StartMoving()
    end)
    titleBar:SetScript("OnDragStop", function()
        ui.frame:StopMovingOrSizing()
        anchorChatToBottomLeft()
    end)
    titleBar:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then
            return
        end
        local now = GetTime()
        if self._lastClick and (now - self._lastClick) < 0.35 then
            self._lastClick = nil
            applyCollapsedState(not state.isCollapsed)
        else
            self._lastClick = now
        end
    end)

    local icon = titleBar:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", titleBar, "LEFT", 7, 0)
    icon:SetTexture(Config.ICON_PATH)

    local titleText = titleBar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleText:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    titleText:SetText("Yapper - Chat")
    titleText:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    ui.titleText = titleText

    local closeBtn = Widgets.CreateCloseButton(titleBar, function()
        ChatWindow.Hide()
    end)
    closeBtn:SetPoint("RIGHT", titleBar, "RIGHT", -4, 0)
    Widgets.AttachTooltip(closeBtn, "Close Chat", "Hides Yapper - Chat. Reopen anytime via /yap chat or Shift-click minimap.")

    local collapseBtn = Widgets.CreateTitleButton(titleBar, "-", Theme.CONTROL_HOVER, function()
        applyCollapsedState(not state.isCollapsed)
    end)
    collapseBtn:SetPoint("RIGHT", closeBtn, "LEFT", -2, 0)
    Widgets.AttachTooltip(
        collapseBtn,
        function()
            return state.isCollapsed and "Expand Chat" or "Minimize Chat"
        end,
        "Collapses Yapper - Chat downward to a compact bar (or press Esc, or double-click the title bar)."
    )
    ui.collapseBtn = collapseBtn

    local settingsBtn = Widgets.CreateTitleIconButton(titleBar, "Interface\\Buttons\\UI-OptionsButton", Theme.CONTROL_HOVER, function()
        if ns.UI and ns.UI.SettingsWindow then
            ns.UI.SettingsWindow.Toggle()
        end
    end)
    settingsBtn:SetPoint("RIGHT", collapseBtn, "LEFT", -2, 0)
    Widgets.AttachTooltip(settingsBtn, "Yapper Settings", "Open font size, Enter capture, opacity, and storage settings (/yap settings).")

    local analyticsBtn = Widgets.CreateActionButton(titleBar, "Analytics", function()
        if ns.UI and ns.UI.Toggle then
            ns.UI.Toggle()
        end
    end)
    analyticsBtn:SetSize(62, 19)
    analyticsBtn:SetPoint("RIGHT", settingsBtn, "LEFT", -4, 0)
    Widgets.AttachTooltip(analyticsBtn, "Yapper - Analytics", "Toggle the Yapper - Analytics leaderboard & history window (/yap).")
end

local function buildConversationPane(rightPane)
    local threadHeader = CreateFrame("Frame", nil, rightPane)
    threadHeader:SetPoint("TOPLEFT", rightPane, "TOPLEFT", 0, 0)
    threadHeader:SetPoint("TOPRIGHT", rightPane, "TOPRIGHT", 0, 0)
    threadHeader:SetHeight(HEADER_HEIGHT)
    Widgets.StylePanel(threadHeader, Theme.HEADER_BG, Theme.BORDER_SUBTLE)
    ui.threadHeader = threadHeader

    ui.threadSearchBox = Widgets.CreateSearchBox(threadHeader, "Filter thread...", function(text)
        state.threadSearchQuery = text
        renderActiveConversation()
    end)
    ui.threadSearchBox:SetSize(124, 20)
    ui.threadSearchBox:SetPoint("TOPRIGHT", threadHeader, "TOPRIGHT", -6, -4)

    ui.dmProfileBtn = Widgets.CreateActionButton(threadHeader, "Profile", function()
        local kind, val = parseThreadId(state.activeThreadId)
        if kind == "dm" and ns.UI and ns.UI.OpenPlayerProfile then
            ns.UI.OpenPlayerProfile(val)
        end
    end)
    ui.dmProfileBtn:SetSize(54, 20)
    ui.dmProfileBtn:SetPoint("TOPRIGHT", threadHeader, "TOPRIGHT", -6, -4)
    ui.dmProfileBtn:Hide()
    Widgets.AttachTooltip(ui.dmProfileBtn, "Player Profile", "Open this player's standalone profile & history window.")

    ui.dmWhoBtn = Widgets.CreateActionButton(threadHeader, "/who", function()
        local kind, val = parseThreadId(state.activeThreadId)
        if kind == "dm" then
            local started = Actions.LookupWho(val, Store.GetPlayer(val), function()
                ChatWindow.Refresh()
            end)
            if started and ui.dmWhoBtn._label then
                ui.dmWhoBtn._label:SetText("...")
            end
        end
    end)
    ui.dmWhoBtn:SetSize(42, 20)
    ui.dmWhoBtn:SetPoint("RIGHT", ui.dmProfileBtn, "LEFT", -4, 0)
    ui.dmWhoBtn:Hide()
    Widgets.AttachTooltip(ui.dmWhoBtn, "Live /who", function()
        local kind, val = parseThreadId(state.activeThreadId)
        if kind == "dm" then
            local pr = Actions.GetPlayerPresence(val, Store.GetPlayer(val))
            if pr.status == "offline" and pr.isLive then
                return "Unavailable while this character is offline."
            end
        end
        return "Query this player's level, guild, and current zone."
    end)

    ui.partyLootBtn = Widgets.CreateActionButton(threadHeader, "Loot", function()
        local kind, val = parseThreadId(state.activeThreadId)
        if kind == "party" and ns.UI and ns.UI.PartyWindow then
            ns.UI.PartyWindow.Open(val, "loot")
        end
    end)
    ui.partyLootBtn:SetSize(44, 20)
    ui.partyLootBtn:SetPoint("TOPRIGHT", threadHeader, "TOPRIGHT", -6, -4)
    ui.partyLootBtn:Hide()
    Widgets.AttachTooltip(ui.partyLootBtn, "Party Loot & Rolls", "Open this party's loot history and expandable Need/Greed roll breakdown.")

    ui.partyHubBtn = Widgets.CreateActionButton(threadHeader, "Party Hub", function()
        local kind, val = parseThreadId(state.activeThreadId)
        if kind == "party" and ns.UI and ns.UI.PartyWindow then
            ns.UI.PartyWindow.Open(val, "chat")
        end
    end)
    ui.partyHubBtn:SetSize(68, 20)
    ui.partyHubBtn:SetPoint("RIGHT", ui.partyLootBtn, "LEFT", -4, 0)
    ui.partyHubBtn:Hide()
    Widgets.AttachTooltip(ui.partyHubBtn, "Yapper - Party", "Open the dedicated Party dialog with member profile cards, leader settings, chat, and loot.")

    ui.threadTitle = threadHeader:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ui.threadTitle:SetPoint("TOPLEFT", threadHeader, "TOPLEFT", 8, -6)
    ui.threadTitle:SetPoint("TOPRIGHT", ui.threadSearchBox, "TOPLEFT", -8, -6)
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
        if type(linkData) == "string" and linkData:sub(1, #"yapperdm:") == "yapperdm:" then
            local pKey = linkData:sub(#"yapperdm:" + 1)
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
        if type(linkData) == "string" and linkData:sub(1, #"yapperdm:") == "yapperdm:" and GameTooltip then
            local pKey = linkData:sub(#"yapperdm:" + 1)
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
    setWidgetFontSize(ui.threadSub, math.max(11, math.min(14, Store.GetChatFontSize() - 1)))
    ui.threadSub:SetAllPoints(ui.threadSubWrap)
    ui.threadSub:SetJustifyH("LEFT")
    ui.threadSub:SetWordWrap(false)

    -- Bottom Compose Bar
    ui.composeBar = CreateFrame("Frame", nil, rightPane)
    ui.composeBar:SetPoint("BOTTOMLEFT", rightPane, "BOTTOMLEFT", 0, 0)
    ui.composeBar:SetPoint("BOTTOMRIGHT", rightPane, "BOTTOMRIGHT", 0, 0)
    ui.composeBar:SetHeight(COMPOSE_HEIGHT)

    ui.targetCycleBtn = Widgets.CreateActionButton(ui.composeBar, "Say", function()
        local kind, val = parseThreadId(state.activeThreadId)
        if kind == "channel" and val == "Local" then
            state.localSubMode = (state.localSubMode == "SAY") and "YELL" or "SAY"
            renderActiveConversation()
        else
            openAllChatTargetMenu()
        end
    end)
    ui.targetCycleBtn:SetSize(64, COMPOSE_HEIGHT)
    ui.targetCycleBtn:SetPoint("LEFT", ui.composeBar, "LEFT", 0, 0)
    Widgets.AttachTooltip(ui.targetCycleBtn, "Send Target", "Click to pick which channel your message sends to.")

    ui.inputWrap = CreateFrame("Frame", nil, ui.composeBar)
    ui.inputWrap:SetPoint("TOPLEFT", ui.composeBar, "TOPLEFT", 0, 0)
    ui.inputWrap:SetPoint("BOTTOMRIGHT", ui.composeBar, "BOTTOMRIGHT", 0, 0)
    Widgets.StylePanel(ui.inputWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    ui.composeInput = CreateFrame("EditBox", nil, ui.inputWrap)
    ui.composeInput:SetPoint("TOPLEFT", ui.inputWrap, "TOPLEFT", 7, -1)
    ui.composeInput:SetPoint("BOTTOMRIGHT", ui.inputWrap, "BOTTOMRIGHT", -7, 1)
    ui.composeInput:SetFontObject("GameFontHighlight")
    setWidgetFontSize(ui.composeInput, Store.GetChatFontSize())
    ui.composeInput:SetAutoFocus(false)
    ui.composeInput:SetMaxLetters(255)
    if ui.composeInput.SetAltArrowKeyMode then
        ui.composeInput:SetAltArrowKeyMode(false)
    end

    ui.composePlaceholder = ui.inputWrap:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    setWidgetFontSize(ui.composePlaceholder, Store.GetChatFontSize())
    ui.composePlaceholder:SetPoint("LEFT", ui.composeInput, "LEFT", 0, 0)
    ui.composePlaceholder:SetPoint("RIGHT", ui.composeInput, "RIGHT", 0, 0)
    ui.composePlaceholder:SetJustifyH("LEFT")
    ui.composePlaceholder:SetWordWrap(false)
    ui.composePlaceholder:SetTextColor(0.56, 0.50, 0.40)

    ui.composeInput:SetScript("OnTextChanged", function(self, userInput)
        local text = self:GetText() or ""
        if userInput and text:sub(1, 1) == "/" and ChatFrame_OpenChat then
            self:SetText("")
            self:ClearFocus()
            state.drafts[state.activeThreadId] = nil
            ChatFrame_OpenChat(text)
            return
        end
        if userInput then
            state.historyIndex = nil
            state.drafts[state.activeThreadId] = (text ~= "") and text or nil
        end
        ui.composePlaceholder:SetShown(text == "")
    end)
    ui.composeInput:SetScript("OnArrowPressed", function(_, key)
        if key == "UP" then
            stepComposeHistory(-1)
        elseif key == "DOWN" then
            stepComposeHistory(1)
        end
    end)
    ui.composeInput:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    ui.composeInput:SetScript("OnEnterPressed", function(self)
        state.lastComposeEnterTime = GetTime()
        local handedOff = sendFromComposeBox()
        if not handedOff then
            self:ClearFocus()
        end
    end)
    ui.composeInput:SetScript("OnEditFocusGained", function()
        state.isFocused = true
        clearUnreadForActiveView()
        notifyExternalBadges()
        renderSidebar()
        Widgets.SetColor(ui.inputWrap._bg, Theme.CONTROL_HOVER)
    end)
    ui.composeInput:SetScript("OnEditFocusLost", function()
        Widgets.SetColor(ui.inputWrap._bg, Theme.CONTROL_BG)
    end)

    ui.readOnlyBar = CreateFrame("Frame", nil, ui.composeBar)
    ui.readOnlyBar:SetAllPoints(ui.composeBar)
    Widgets.StylePanel(ui.readOnlyBar, Theme.TAB_IDLE, Theme.BORDER_SUBTLE)
    ui.readOnlyBar:Hide()

    ui.readOnlyJoinBtn = Widgets.CreateActionButton(ui.readOnlyBar, "Join", function()
        if state.joinableChannelName then
            Actions.JoinChannel(state.joinableChannelName)
        end
    end)
    ui.readOnlyJoinBtn:SetSize(52, COMPOSE_HEIGHT - 6)
    ui.readOnlyJoinBtn:SetPoint("RIGHT", ui.readOnlyBar, "RIGHT", -4, 0)
    ui.readOnlyJoinBtn:Hide()
    Widgets.AttachTooltip(ui.readOnlyJoinBtn, "Join Channel", "Rejoins this channel in WoW so you can send and receive live messages.")

    ui.readOnlyText = ui.readOnlyBar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.readOnlyText:SetPoint("LEFT", ui.readOnlyBar, "LEFT", 8, 0)
    ui.readOnlyText:SetPoint("RIGHT", ui.readOnlyBar, "RIGHT", -8, 0)
    ui.readOnlyText:SetJustifyH("CENTER")
    ui.readOnlyText:SetWordWrap(false)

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
        updateConfigWarningBanner()
    end)
    bannerCloseBtn:SetPoint("RIGHT", configBanner, "RIGHT", -3, 0)
    Widgets.AttachTooltip(bannerCloseBtn, "Dismiss Warning", "Hides this notice for the current session (also checkable in Yapper Settings).")

    local bannerFixBtn = Widgets.CreateActionButton(configBanner, "Fix", function()
        Actions.FixBlizzardChatConfig()
    end)
    bannerFixBtn:SetSize(40, 18)
    bannerFixBtn:SetPoint("RIGHT", bannerCloseBtn, "LEFT", -4, 0)
    Widgets.AttachTooltip(bannerFixBtn, "Restore Blizzard Chat Settings", "Re-enables missing channels and message types on Blizzard's General tab so Yapper can capture all chat. To hide duplicate Blizzard chat, use 'Hide Blizzard default chat frame' in Yapper Settings.")

    ui.configBannerText = configBanner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.configBannerText:SetPoint("LEFT", configBanner, "LEFT", 7, 0)
    ui.configBannerText:SetPoint("RIGHT", bannerFixBtn, "LEFT", -6, 0)
    ui.configBannerText:SetJustifyH("LEFT")
    ui.configBannerText:SetWordWrap(false)

    -- Scrollable Message Stream
    local msgWrap = CreateFrame("Frame", nil, rightPane)
    msgWrap:SetPoint("TOPLEFT", threadHeader, "BOTTOMLEFT", 0, -5)
    msgWrap:SetPoint("BOTTOMRIGHT", ui.composeBar, "TOPRIGHT", 0, 5)
    Widgets.StylePanel(msgWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)
    ui.msgWrap = msgWrap

    ui.msgScroll = CreateFrame("ScrollFrame", nil, msgWrap)
    ui.msgScroll:SetPoint("TOPLEFT", msgWrap, "TOPLEFT", 2, -2)
    ui.msgScroll:SetPoint("BOTTOMRIGHT", msgWrap, "BOTTOMRIGHT", -10, 2)
    ui.msgScroll:EnableMouseWheel(true)

    ui.msgChild = CreateFrame("Frame", nil, ui.msgScroll)
    ui.msgChild:SetSize(340, 1)
    ui.msgScroll:SetScrollChild(ui.msgChild)

    ui.msgTrack = Widgets.CreateScrollbar(msgWrap, 6, function(ratio)
        ui.msgScroll:SetVerticalScroll(ratio * getMsgMaxScroll())
        updateMsgScrollbar()
    end)
    ui.msgTrack:SetPoint("TOPRIGHT", msgWrap, "TOPRIGHT", -2, -2)
    ui.msgTrack:SetPoint("BOTTOMRIGHT", msgWrap, "BOTTOMRIGHT", -2, 2)

    ui.msgScroll:SetScript("OnMouseWheel", function(self, delta)
        state.isFocused = true
        clearUnreadForActiveView()
        notifyExternalBadges()
        local maxScroll = getMsgMaxScroll()
        if maxScroll <= 0 then
            return
        end
        local nextScroll = math.max(0, math.min(maxScroll, (self:GetVerticalScroll() or 0) - (delta * 40)))
        self:SetVerticalScroll(nextScroll)
        updateMsgScrollbar()
    end)

    ui.jumpBottomBtn = Widgets.CreateActionButton(msgWrap, "v Latest", function()
        state.pinnedToBottom = true
        ui.msgScroll:SetVerticalScroll(getMsgMaxScroll())
        updateMsgScrollbar()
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
end

function ChatWindow.Init()
    if ui.frame then
        return
    end

    local cfg = Store.GetChatWindowConfig()
    local initW = math.max(Layout.MIN_CHAT_WIDTH, math.min(Layout.MAX_CHAT_WIDTH, cfg.width or Layout.CHAT_WIDTH))
    local initH = math.max(Layout.MIN_CHAT_HEIGHT, math.min(Layout.MAX_CHAT_HEIGHT, cfg.height or Layout.CHAT_HEIGHT))
    state.expandedWidth = initW
    state.expandedHeight = initH
    if type(cfg.lastThreadId) == "string" and cfg.lastThreadId ~= "" then
        state.activeThreadId = cfg.lastThreadId
    end

    local frame = Widgets.CreateWowFrame("YapperChatFrame", UIParent, Theme.BORDER)
    frame:SetSize(initW, initH)
    frame:SetFrameStrata("MEDIUM")
    frame:SetMovable(true)
    frame:SetResizable(true)
    if frame.SetResizeBounds then
        frame:SetResizeBounds(Layout.MIN_CHAT_WIDTH, Layout.MIN_CHAT_HEIGHT, Layout.MAX_CHAT_WIDTH, Layout.MAX_CHAT_HEIGHT)
    end
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetPoint(
        cfg.point or "CENTER",
        UIParent,
        cfg.relativePoint or "CENTER",
        cfg.x or 180,
        cfg.y or 0
    )
    ui.frame = frame

    buildTitleBar(frame)

    ui.enterBindingOwner = CreateFrame("Frame", "YapperChatBindingOwner", UIParent)
    ui.enterFocusBtn = CreateFrame("Button", "YapperChatEnterFocusBtn", UIParent)
    ui.enterFocusBtn:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
    ui.enterFocusBtn:SetScript("OnClick", function()
        if state.lastComposeEnterTime and (GetTime() - state.lastComposeEnterTime) < 0.15 then
            return
        end
        if GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus() then
            return
        end
        if ui.frame and ui.frame:IsShown() and Store.GetChatCaptureEnter() then
            local wasCollapsed = state.isCollapsed
            if wasCollapsed then
                applyCollapsedState(false)
            end
            if ui.inputWrap and ui.inputWrap:IsShown() and ui.composeInput then
                ui.composeInput:SetFocus()
                return
            end
            if wasCollapsed then
                return
            end
        end
        if ChatFrame_OpenChat then
            ChatFrame_OpenChat("")
        end
    end)

    -- Invisible UISpecialFrames proxy shown only while Yapper Chat is open & expanded:
    -- pressing Escape minimizes Yapper Chat downward instead of closing it, and a
    -- second Escape passes straight through to WoW's Game Menu.
    ui.escProxy = CreateFrame("Frame", "YapperChatEscProxy", UIParent)
    ui.escProxy:SetSize(1, 1)
    ui.escProxy:Hide()
    ui.escProxy:SetScript("OnHide", function()
        if state.syncingEscProxy then
            return
        end
        if ui.frame and ui.frame:IsShown() and not state.isCollapsed then
            applyCollapsedState(true)
        end
    end)
    Widgets.RegisterEscClosable("YapperChatEscProxy")

    -- Body container
    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -(Layout.TITLE_HEIGHT + 8))
    body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, 12)
    ui.body = body

    -- Left Sidebar
    local sidebarWrap = CreateFrame("Frame", nil, body)
    sidebarWrap:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    sidebarWrap:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
    sidebarWrap:SetWidth(Layout.CHAT_SIDEBAR_WIDTH)
    Widgets.StylePanel(sidebarWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    ui.sidebarScroll = CreateFrame("ScrollFrame", nil, sidebarWrap)
    ui.sidebarScroll:SetPoint("TOPLEFT", sidebarWrap, "TOPLEFT", 2, -2)
    ui.sidebarScroll:SetPoint("BOTTOMRIGHT", sidebarWrap, "BOTTOMRIGHT", -9, 2)
    ui.sidebarScroll:EnableMouseWheel(true)

    ui.sidebarChild = CreateFrame("Frame", nil, ui.sidebarScroll)
    ui.sidebarChild:SetSize(Layout.CHAT_SIDEBAR_WIDTH - 12, 1)
    ui.sidebarScroll:SetScrollChild(ui.sidebarChild)

    ui.sidebarTrack = Widgets.CreateScrollbar(sidebarWrap, 5, function(ratio)
        ui.sidebarScroll:SetVerticalScroll(ratio * getSidebarMaxScroll())
        updateSidebarScrollbar()
    end)
    ui.sidebarTrack:SetPoint("TOPRIGHT", sidebarWrap, "TOPRIGHT", -2, -2)
    ui.sidebarTrack:SetPoint("BOTTOMRIGHT", sidebarWrap, "BOTTOMRIGHT", -2, 2)

    ui.sidebarScroll:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = getSidebarMaxScroll()
        if maxScroll <= 0 then
            return
        end
        local nextScroll = math.max(0, math.min(maxScroll, (self:GetVerticalScroll() or 0) - (delta * 28)))
        self:SetVerticalScroll(nextScroll)
        updateSidebarScrollbar()
    end)

    -- Right Conversation Pane
    local rightPane = CreateFrame("Frame", nil, body)
    rightPane:SetPoint("TOPLEFT", sidebarWrap, "TOPRIGHT", 6, 0)
    rightPane:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
    buildConversationPane(rightPane)

    -- Bottom-right resize grip
    ui.resizeHandle = Widgets.CreateResizeHandle(frame, nil, function()
        if not ui.frame or state.isCollapsed then
            return
        end
        local w, h = ui.frame:GetSize()
        state.expandedWidth = w
        state.expandedHeight = h
        Store.SaveChatWindowSize(w, h)
        anchorChatToBottomLeft()
    end)

    frame:SetScript("OnSizeChanged", function(_, w, h)
        if state.isCollapsed or state.applyingCollapse then
            return
        end
        state.expandedWidth = w
        state.expandedHeight = h
        if frame:IsShown() then
            renderSidebar()
            renderActiveConversation()
        end
    end)

    applyCollapsedState(cfg.collapsed and true or false, true)

    if cfg.shown then
        frame:Show()
        ChatWindow.Refresh()
    else
        frame:Hide()
    end

    frame:SetScript("OnHide", function()
        if ui.composeInput then
            ui.composeInput:ClearFocus()
        end
        if ui.threadSearchBox and ui.threadSearchBox.editBox then
            ui.threadSearchBox.editBox:ClearFocus()
        end
        Store.SetChatWindowShown(false)
        syncEnterBinding()
        syncEscProxy()
    end)
    ChatWindow.ApplyOpacity()
    syncEnterBinding()
    syncEscProxy()

    -- Taint-free Shift-click item/spell/quest link insertion while Yapper's compose box has focus
    if not state.insertLinkHooked and hooksecurefunc and _G["ChatEdit_InsertLink"] then
        state.insertLinkHooked = true
        hooksecurefunc("ChatEdit_InsertLink", function(linkText)
            if hasanysecretvalues and hasanysecretvalues(linkText) then
                return
            end
            if type(linkText) ~= "string" or linkText == "" then
                return
            end
            if ui.frame and ui.frame:IsShown() and (not state.isCollapsed)
                and ui.composeInput and ui.composeInput:HasFocus()
            then
                ui.composeInput:Insert(linkText)
                if ui.composePlaceholder then
                    ui.composePlaceholder:Hide()
                end
                saveCurrentDraft()
            end
        end)
    end
end
