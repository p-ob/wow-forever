---@type string, SquawkerNS
local _, ns = ...

local Theme = ns.Theme
local Layout = ns.Layout
local Util = ns.Util
local Store = ns.Store
local Actions = ns.Actions
local Widgets = ns.Widgets

ns.UI = ns.UI or {}
---@class SquawkerChatWindow
---@field HandleDeferredSendFailure? fun(threadId?: string, failedChunks: string[], prefix?: string, composeThreadId?: string)
local ChatWindow = {}
ns.UI.ChatWindow = ChatWindow

local HEADER_HEIGHT = 46
local COMPACT_HEADER_HEIGHT = 30
local COMPOSE_HEIGHT = 28

-- Grouped into two tables so ChatWindow stays well under Lua 5.1's 60-upvalue-per-function limit
---@type table<string, any>
local ui = {}

local state = {
    activeThreadId = "all",
    partySubTab = "chat", -- "chat" | "roster" | "loot" | "stats" | "awards"
    partyLootFilterIndex = 1,
    partyStatsMetricKey = "damage",
    partyStatsSessionKey = "overall",
    expandedPartyLoot = {},
    expandedPartyStats = {},
    partyRosterPool = {},
    partyRosterHeaderPool = {},
    partyLootPool = {},
    partyStatsPool = {},
    partyAwardsPool = {},
    partyAwardsHeaderPool = {},
    partyRosterContentHeight = 1,
    partyLootContentHeight = 1,
    partyStatsContentHeight = 1,
    partyAwardsContentHeight = 1,
    lastPartyAwardsResult = nil,
    confirmPartyLeave = false,
    confirmPartyLeaveToken = 0,
    confirmPartyReset = false,
    confirmPartyResetToken = 0,
    confirmPartyReinvite = false,
    confirmPartyReinviteToken = 0,
    partySearchOpen = false,
    threadSearchQuery = "",
    localSubMode = "SAY",
    spokenLanguageId = nil,
    spokenLanguageName = nil,
    groupSendMode = "GROUP", -- "GROUP" | "RAID_WARNING" (live raid thread compose toggle)
    allChatTarget = { label = "Say", chatType = "SAY", colorHex = "f0f0f0" },
    expandedParties = {},
    sidebarPool = {},
    msgPool = {},
    sidebarContentHeight = 1,
    msgContentHeight = 1,
    msgDisplayCount = 0,
    lastMsgContentWidth = 0,
    pinnedToBottom = true,
    isCollapsed = false, -- kept for isolated unit tests when MainWindow is not loaded
    pendingBindingSync = false,
    lastComposeEnterTime = 0,
    showHiddenChannels = false,
    joinableChannelName = nil,
    drafts = {},
    composeHistory = Widgets.CreateComposeHistory(25),
    whisperAutocomplete = nil,
    dismissedConfigWarning = false,
    isFocused = false,
    activeViewDirty = true,
    lastIncomingDMThreadId = nil,
    lastKeywordSoundAt = 0,
    showFilteredInThread = {},
    effectiveOrientation = "horizontal",
    liveZoneName = nil,
    liveZoneEnteredAt = nil,
    liveZoneEnteredSeq = nil,
    liveZoneHistory = {},
}

---@diagnostic disable-next-line: missing-fields
local ChatUI = {
    ui = ui,
    state = state,
    HEADER_HEIGHT = HEADER_HEIGHT,
    COMPACT_HEADER_HEIGHT = COMPACT_HEADER_HEIGHT,
    COMPOSE_HEIGHT = COMPOSE_HEIGHT,
} --[[@as SquawkerChatInternal]]
ns._ChatUI = ChatUI

local MAX_LIVE_ZONE_HISTORY = 50

---Records when the player entered `zoneName` so live zone dividers stay chronologically anchored in All Chat
---even when passing through multiple zones without zone-scoped chat messages.
---@param zoneName? string
---@param atTs? integer
---@param channels? string[]
function ChatUI.RecordLiveZone(zoneName, atTs, channels)
    if type(zoneName) ~= "string" or zoneName == "" then
        return
    end
    local effectiveChannels = channels
    if (type(effectiveChannels) ~= "table" or #effectiveChannels == 0) and ChatUI.GetLiveAllChatZoneInfo then
        local detectedZone, detectedChannels = ChatUI.GetLiveAllChatZoneInfo()
        if detectedZone == zoneName and type(detectedChannels) == "table" and #detectedChannels > 0 then
            effectiveChannels = detectedChannels
        end
    end
    local copiedChannels = nil
    if type(effectiveChannels) == "table" and #effectiveChannels > 0 then
        copiedChannels = {}
        for i = 1, #effectiveChannels do
            copiedChannels[i] = effectiveChannels[i]
        end
    end
    state.liveZoneHistory = state.liveZoneHistory or {}
    if state.liveZoneName ~= zoneName then
        local enteredAt = atTs or time()
        local enteredSeq = Util.NextEventSeq()
        state.liveZoneName = zoneName
        state.liveZoneEnteredAt = enteredAt
        state.liveZoneEnteredSeq = enteredSeq
        table.insert(state.liveZoneHistory, {
            zone = zoneName,
            enteredAt = enteredAt,
            enteredSeq = enteredSeq,
            channels = copiedChannels,
        })
        while #state.liveZoneHistory > MAX_LIVE_ZONE_HISTORY do
            table.remove(state.liveZoneHistory, 1)
        end
    elseif copiedChannels and #state.liveZoneHistory > 0 then
        local last = state.liveZoneHistory[#state.liveZoneHistory]
        if last and last.zone == zoneName then
            last.channels = copiedChannels
        end
    end
end

---@return boolean
local function isMainWindowShown()
    local mw = ns.UI and ns.UI.MainWindow
    if mw and mw.GetFrame and mw.GetFrame() then
        return mw.IsShown()
    end
    return (ui.frame and ui.frame:IsShown()) and true or false
end

---@return boolean
local function isChatVisible()
    local mw = ns.UI and ns.UI.MainWindow
    if mw and mw.GetFrame and mw.GetFrame() then
        return mw.IsTabVisible("chat")
    end
    return (ui.frame and ui.frame:IsShown() and not state.isCollapsed) and true or false
end

---@param party SquawkerPartyThread
---@return boolean
function ChatUI.IsPartyExpanded(party)
    if not party or not party.id then
        return false
    end
    local override = state.expandedParties[party.id]
    if override ~= nil then
        return override
    end
    return (party.active and not party.isRaid) and true or false
end

---@param ts? integer
---@return string
function ChatUI.FormatPartyTimestamp(ts)
    if type(ts) ~= "number" or ts <= 0 then
        return ""
    end
    return Util.FormatMessageTimestamp(ts)
end

---@param playerKey string
---@param player? SquawkerPlayer
---@return boolean
function ChatUI.IsPlayerKnownOffline(playerKey, player)
    return Actions.GetPlayerPresence(playerKey, player).status == "offline"
end

---@param threadId? string
---@return string kind, string value
function ChatUI.ParseThreadId(threadId)
    if type(threadId) ~= "string" or threadId == "" or threadId == "all" then
        return "all", ""
    end
    local kind, val = threadId:match("^([^:]+):(.*)$")
    if kind and val then
        return kind, val
    end
    return "all", ""
end

---@param channelName string
---@return boolean
function ChatUI.IsChannelCurrentlyJoined(channelName)
    local lower = channelName:lower()
    if lower == "local" then
        return true
    end
    if lower == "guild" then
        return (IsInGuild and IsInGuild()) and true or false
    end
    if lower == "officer" then
        return (Actions.CanSpeakInOfficerChat and Actions.CanSpeakInOfficerChat()) and true or false
    end
    return Actions.GetJoinedChannelInfo(channelName) ~= nil
end

local function isChatFocused()
    if not isChatVisible() then
        return false
    end
    if ui.composeInput and ui.composeInput:HasFocus() then
        return true
    end
    if ui.threadSearchBox and ui.threadSearchBox.editBox and ui.threadSearchBox.editBox:HasFocus() then
        return true
    end
    if ui.partyInviteInput and ui.partyInviteInput:HasFocus() then
        return true
    end
    if ChatUI.HasInsertPickerFocus and ChatUI.HasInsertPickerFocus() then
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
        if threadId:sub(1, 3) == "dm:" or threadId:sub(1, 5) == "bnet:" or threadId:sub(1, 6) == "party:" then
            return true
        end
    end
    return false
end

function ChatUI.FocusComposeInput()
    if ui.composeInput and ui.inputWrap and ui.inputWrap:IsShown() then
        ui.composeInput:SetFocus()
    end
end

---Appends standard player social actions (DM, Profile, /who, Friend, Invite, Ignore) to a context menu.
---@param items SquawkerContextMenuItem[]
---@param playerKey string
---@param opts? { displayName?: string, player?: SquawkerPlayer, includeDM?: boolean, dmLabel?: string, dmOfflineLabel?: string, includeInvite?: boolean, includeFriend?: boolean, includeIgnore?: boolean, refreshAfter?: boolean }
function ChatUI.AppendPlayerMenuItems(items, playerKey, opts)
    opts = opts or {}
    local p = opts.player or Store.GetPlayer(playerKey)
    local isSelf = Util.IsSelfPlayer(playerKey, p)
    local displayName = opts.displayName or (p and p.name) or Util.StripRealm(playerKey)
    local presence = (not isSelf) and Actions.GetPlayerPresence(playerKey, p) or nil
    local isOffline = (presence ~= nil) and (presence.status == "offline")

    if opts.includeDM and not isSelf then
        table.insert(items, {
            label = isOffline and (opts.dmOfflineLabel or "Direct Message (Offline)") or (opts.dmLabel or "Direct Message (Whisper)"),
            disabled = isOffline,
            onClick = function()
                ChatWindow.OpenDM(playerKey)
            end,
        })
    end

    table.insert(items, {
        label = "View Profile",
        onClick = function()
            if ns.UI and ns.UI.OpenPlayerProfile then
                ns.UI.OpenPlayerProfile(playerKey)
            end
        end,
    })

    if not isSelf then
        local whoDisabled = isOffline and presence ~= nil and presence.isLive
        table.insert(items, {
            label = whoDisabled and "/who Lookup (Offline)" or "/who Lookup",
            disabled = whoDisabled,
            onClick = function()
                Actions.LookupWho(playerKey, Store.GetPlayer(playerKey), function()
                    ChatWindow.Refresh()
                end)
            end,
        })

        if opts.includeFriend ~= false and Actions.IsCharacterFriend and Actions.AddFriend and Actions.RemoveCharacterFriend then
            local sp = Store.GetPlayer(playerKey)
            local isCharFriend = Actions.IsCharacterFriend(playerKey, sp)
            table.insert(items, {
                label = isCharFriend and "Remove Friend" or "Add Friend",
                onClick = function()
                    if isCharFriend then
                        Actions.RemoveCharacterFriend(playerKey)
                    else
                        Actions.AddFriend(playerKey)
                    end
                    ChatWindow.Refresh()
                end,
            })
            if isCharFriend and Actions.SetCharacterFriendNote and Widgets.ShowPromptDialog then
                local fInfo = Actions.GetFriendInfo and Actions.GetFriendInfo(playerKey, sp) or nil
                table.insert(items, {
                    label = "Edit Friend Note",
                    onClick = function()
                        Widgets.ShowPromptDialog("Friend Note: " .. displayName, fInfo and fInfo.note or "", "Save", function(note)
                            Actions.SetCharacterFriendNote(playerKey, note)
                            ChatWindow.Refresh()
                        end)
                    end,
                })
            end
        end

        if opts.includeInvite ~= false and Actions.InvitePlayer then
            table.insert(items, {
                label = isOffline and "Invite to Party (Offline)" or "Invite to Party",
                disabled = isOffline,
                onClick = function()
                    Actions.InvitePlayer(playerKey, Store.GetPlayer(playerKey))
                end,
            })
        end

        if opts.includeIgnore ~= false and Actions.IsIgnored and Actions.ToggleIgnore then
            local sp = Store.GetPlayer(playerKey)
            local isIgnored = Actions.IsIgnored(playerKey, sp)
            table.insert(items, {
                label = isIgnored and "Unignore Player" or "Ignore Player",
                color = isIgnored and Theme.SUCCESS or Theme.DANGER,
                onClick = function()
                    Actions.ToggleIgnore(playerKey, Store.GetPlayer(playerKey))
                    ChatWindow.Refresh()
                end,
            })
        end
    end
end

---True when a party thread is open on a sub-tab other than Chat, so its messages are not being read.
---@return boolean
local function isPartyChatHidden()
    return state.partySubTab ~= "chat"
        and ChatUI.ParseThreadId ~= nil
        and ChatUI.ParseThreadId(state.activeThreadId) == "party"
end

function ChatUI.ClearUnreadForActiveView()
    if isPartyChatHidden() then
        return
    end
    if state.activeThreadId == "all" then
        Store.ClearAllChatVisibleUnread()
    else
        Store.ClearUnread(state.activeThreadId)
    end
end

---@param threadId string
function ChatUI.SelectThread(threadId)
    if type(threadId) ~= "string" or threadId == "" then
        threadId = "all"
    end
    state.needsPerCharThreadRestore = false
    state.isFocused = true
    if state.activeThreadId ~= threadId then
        if ChatUI.CloseInsertPicker then
            ChatUI.CloseInsertPicker()
        end
        if ns.Typing and ns.Typing.NotifyStopped then
            ns.Typing.NotifyStopped()
        end
        if ChatUI.ClearReplyTarget then
            ChatUI.ClearReplyTarget()
        end
        ChatUI.SaveCurrentDraft()
        state.activeThreadId = threadId
        state.partySubTab = "chat"
        state.confirmPartyLeave = false
        state.confirmPartyReset = false
        state.confirmPartyReinvite = false
        state.partySearchOpen = false
        state.pinnedToBottom = true
        state.threadSearchQuery = ""
        if ui.threadSearchBox then
            ui.threadSearchBox:Clear()
        end
        if ui.partyInviteInput then
            ui.partyInviteInput:ClearFocus()
        end
        ChatUI.RestoreDraftForThread(threadId)
        Store.SetLastChatThread(threadId)
        if ns.Comm and ns.Comm.AnnouncePresence then
            local selKind, selVal = ChatUI.ParseThreadId(threadId)
            if selKind == "dm" and selVal ~= "" then
                local partner = Store.GetPlayer and Store.GetPlayer(selVal) or nil
                local presence = Actions.GetPlayerPresence and Actions.GetPlayerPresence(selVal, partner) or nil
                if not presence or presence.status ~= "offline" then
                    ns.Comm.AnnouncePresence("WHISPER", selVal)
                end
            elseif selKind == "bnet" and selVal ~= "" then
                local thread = Store.GetBNetThread and Store.GetBNetThread(selVal) or nil
                local bnInfo = Actions.GetBNetFriendInfo and Actions.GetBNetFriendInfo(selVal, thread and thread.lastAccountID or nil) or nil
                if bnInfo and bnInfo.isOnline and type(bnInfo.gameAccountID) == "number" and bnInfo.gameAccountID > 0 then
                    ns.Comm.AnnouncePresence("BNET", bnInfo.gameAccountID)
                end
            end
        end
    end
    ChatUI.ClearUnreadForActiveView()
    ChatWindow.Refresh()
end

function ChatWindow.ResetState()
    if ChatUI.CloseInsertPicker then
        ChatUI.CloseInsertPicker()
    end
    state.activeThreadId = "all"
    state.partySubTab = "chat"
    state.confirmPartyLeave = false
    state.confirmPartyReset = false
    state.confirmPartyReinvite = false
    state.partySearchOpen = false
    state.pinnedToBottom = true
    state.threadSearchQuery = ""
    state.drafts = {}
    state.whisperAutocomplete = nil
    state.expandedParties = {}
    state.expandedPartyLoot = {}
    state.expandedPartyStats = {}
    state.lastIncomingDMThreadId = nil
    state.showFilteredInThread = {}
    if ui.threadSearchBox then
        ui.threadSearchBox:Clear()
    end
    if ui.composeInput then
        ui.composeInput:SetText("")
    end
    if ChatUI.ApplySidebarCollapsedState then
        ChatUI.ApplySidebarCollapsedState(false, false)
    end
    Store.SetLastChatThread("all")
end

---@return boolean
function ChatWindow.HasInputFocus()
    if ui.composeInput and ui.composeInput.HasFocus and ui.composeInput:HasFocus() then
        return true
    end
    if ui.threadSearchBox and ui.threadSearchBox.editBox and ui.threadSearchBox.editBox.HasFocus and ui.threadSearchBox.editBox:HasFocus() then
        return true
    end
    if ui.partyInviteInput and ui.partyInviteInput.HasFocus and ui.partyInviteInput:HasFocus() then
        return true
    end
    if ChatUI.HasInsertPickerFocus and ChatUI.HasInsertPickerFocus() then
        return true
    end
    return false
end

---@return integer
local function getOtherThreadsUnreadCount()
    local total = Store.GetTotalUnread and Store.GetTotalUnread() or 0
    local active = (state.activeThreadId and Store.GetUnread) and Store.GetUnread(state.activeThreadId) or 0
    return math.max(0, total - active)
end

---Resolves the effective chat pane orientation ("horizontal" or "vertical") from settings and window aspect ratio.
---@param frameW? number
---@param frameH? number
---@return "horizontal"|"vertical"
function ChatUI.ResolveChatOrientation(frameW, frameH)
    local mode = Store.GetChatLayoutMode and Store.GetChatLayoutMode() or "auto"
    if mode == "vertical" or mode == "horizontal" then
        return mode
    end
    local w = (type(frameW) == "number" and frameW > 0) and frameW or Widgets.GetMeasuredWidth(ui.frame, Layout.CHAT_WIDTH)
    local h = (type(frameH) == "number" and frameH > 0) and frameH or Widgets.GetMeasuredHeight(ui.frame, Layout.CHAT_HEIGHT)
    local ratio = Layout.CHAT_VERTICAL_ASPECT_RATIO or 1.15
    if w > 0 and h >= (w * ratio) then
        return "vertical"
    end
    return "horizontal"
end

---Computes the adaptive sidebar dimension (width in horizontal mode, height in vertical mode).
---@param orientation "horizontal"|"vertical"
---@param bodyW? number
---@param bodyH? number
---@return integer
function ChatUI.ComputeSidebarSize(orientation, bodyW, bodyH)
    if orientation == "vertical" then
        local h = (type(bodyH) == "number" and bodyH > 0) and bodyH or Widgets.GetMeasuredHeight(ui.body, Layout.CHAT_HEIGHT - 36)
        local minH = Layout.CHAT_SIDEBAR_VERTICAL_MIN_HEIGHT or 120
        local maxH = Layout.CHAT_SIDEBAR_VERTICAL_MAX_HEIGHT or 260
        local desired = math.max(minH, math.min(maxH, math.floor(h * 0.25 + 0.5)))
        local maxForConversation = math.max(56, h - 166)
        return math.min(desired, maxForConversation)
    end
    local w = (type(bodyW) == "number" and bodyW > 0) and bodyW or Widgets.GetMeasuredWidth(ui.body, Layout.CHAT_WIDTH - 20)
    return Widgets.ComputeHorizontalSidebarWidth(w)
end

function ChatUI.UpdateSidebarToggleButton()
    local btn = ui.sidebarToggleBtn
    if not btn then
        return
    end
    local collapsed = Store.GetChatSidebarCollapsed and Store.GetChatSidebarCollapsed() or false
    local otherUnread = collapsed and getOtherThreadsUnreadCount() or 0
    local orientation = state.effectiveOrientation or "horizontal"
    if btn._lastCollapsed == collapsed and btn._lastOtherUnread == otherUnread and btn._lastOrientation == orientation then
        return
    end
    btn._lastCollapsed = collapsed
    btn._lastOtherUnread = otherUnread
    btn._lastOrientation = orientation

    local expandedDir = (orientation == "vertical") and "up" or "left"
    local collapsedDir = (orientation == "vertical") and "down" or "right"

    if not collapsed then
        btn:SetSize(22, 20)
        if btn._icon then
            Widgets.SetChevronDirection(btn._icon, expandedDir)
            btn._icon:ClearAllPoints()
            btn._icon:SetPoint("CENTER", btn, "CENTER", (orientation == "vertical") and 0 or -1, 1)
        end
        if btn._unreadLabel then
            btn._unreadLabel:SetText("")
            btn._unreadLabel:Hide()
        end
        Widgets.SetBorderColor(btn, Theme.BORDER_SUBTLE)
    elseif otherUnread > 0 then
        local countStr = (otherUnread > 99) and "99+" or tostring(otherUnread)
        btn:SetSize((#countStr >= 3) and 48 or 40, 20)
        if btn._icon then
            Widgets.SetChevronDirection(btn._icon, collapsedDir)
            btn._icon:ClearAllPoints()
            btn._icon:SetPoint("LEFT", btn, "LEFT", 7, 0)
        end
        if btn._unreadLabel then
            btn._unreadLabel:SetText(countStr)
            btn._unreadLabel:Show()
        end
        Widgets.SetBorderColor(btn, Theme.BORDER_GOLD)
    else
        btn:SetSize(22, 20)
        if btn._icon then
            Widgets.SetChevronDirection(btn._icon, collapsedDir)
            btn._icon:ClearAllPoints()
            btn._icon:SetPoint("CENTER", btn, "CENTER", (orientation == "vertical") and 0 or 1, 0)
        end
        if btn._unreadLabel then
            btn._unreadLabel:SetText("")
            btn._unreadLabel:Hide()
        end
        Widgets.SetBorderColor(btn, Theme.BORDER_SUBTLE)
    end
    if ChatUI.UpdateThreadSearchBoxWidth then
        ChatUI.UpdateThreadSearchBoxWidth()
    end
end

---@param collapsed boolean
---@param skipPersist? boolean
---@param frameW? number
---@param frameH? number
---@param isResize? boolean
function ChatUI.ApplySidebarCollapsedState(collapsed, skipPersist, frameW, frameH, isResize)
    local isCollapsed = collapsed and true or false
    if not skipPersist and Store.SetChatSidebarCollapsed then
        Store.SetChatSidebarCollapsed(isCollapsed)
    end
    local prevOrientation = state.effectiveOrientation
    local prevSize = state.lastSidebarSize
    local prevWidth = state.lastSidebarWidth
    local orientation = ChatUI.ResolveChatOrientation(frameW, frameH)
    state.effectiveOrientation = orientation

    local sidebarSize = nil
    local sidebarWidth = nil
    if ui.sidebarWrap then
        ui.sidebarWrap:SetShown(not isCollapsed)
        if not isCollapsed and ui.body then
            local bodyW = (type(frameW) == "number" and frameW > 20) and (frameW - 20) or Widgets.GetMeasuredWidth(ui.body, Layout.CHAT_WIDTH - 20)
            local bodyH = (type(frameH) == "number" and frameH > 46) and (frameH - (Layout.TITLE_HEIGHT + 20)) or Widgets.GetMeasuredHeight(ui.body, Layout.CHAT_HEIGHT - 46)
            sidebarSize = ChatUI.ComputeSidebarSize(orientation, bodyW, bodyH)
            sidebarWidth = (orientation == "vertical") and math.floor(bodyW + 0.5) or sidebarSize
            ui.sidebarWrap:ClearAllPoints()
            if orientation == "vertical" then
                ui.sidebarWrap:SetPoint("TOPLEFT", ui.body, "TOPLEFT", 0, 0)
                ui.sidebarWrap:SetPoint("TOPRIGHT", ui.body, "TOPRIGHT", 0, 0)
                ui.sidebarWrap:SetHeight(sidebarSize)
            else
                ui.sidebarWrap:SetPoint("TOPLEFT", ui.body, "TOPLEFT", 0, 0)
                ui.sidebarWrap:SetPoint("BOTTOMLEFT", ui.body, "BOTTOMLEFT", 0, 0)
                ui.sidebarWrap:SetWidth(sidebarSize)
            end
        end
    end
    state.lastSidebarSize = sidebarSize
    state.lastSidebarWidth = sidebarWidth
    if ui.rightPane and ui.body then
        ui.rightPane:ClearAllPoints()
        if isCollapsed or not ui.sidebarWrap then
            ui.rightPane:SetPoint("TOPLEFT", ui.body, "TOPLEFT", 0, 0)
        elseif orientation == "vertical" then
            ui.rightPane:SetPoint("TOPLEFT", ui.sidebarWrap, "BOTTOMLEFT", 0, -6)
        else
            ui.rightPane:SetPoint("TOPLEFT", ui.sidebarWrap, "TOPRIGHT", 6, 0)
        end
        ui.rightPane:SetPoint("BOTTOMRIGHT", ui.body, "BOTTOMRIGHT", 0, 0)
    end
    ChatUI.UpdateSidebarToggleButton()
    if isChatVisible() then
        if not isCollapsed then
            if ChatUI.UpdateSidebarScrollLayout then
                ChatUI.UpdateSidebarScrollLayout()
            end
            local geometryChanged = (not isResize)
                or (orientation ~= prevOrientation)
                or (sidebarSize ~= prevSize)
                or (sidebarWidth ~= prevWidth)
            if geometryChanged and ChatUI.RenderSidebar then
                ChatUI.RenderSidebar()
            end
        end
        if ChatUI.UpdateThreadSearchBoxWidth then
            ChatUI.UpdateThreadSearchBoxWidth()
        end
        local activeKind = ChatUI.ParseThreadId and ChatUI.ParseThreadId(state.activeThreadId) or nil
        if activeKind == "party" and state.partySubTab ~= "chat" then
            if ChatUI.RenderActiveConversation then
                ChatUI.RenderActiveConversation()
            end
        elseif ChatUI.ReflowMessages then
            ChatUI.ReflowMessages()
        elseif ChatUI.RenderActiveConversation then
            ChatUI.RenderActiveConversation()
        end
    end
end

---@return "horizontal"|"vertical"
function ChatWindow.GetEffectiveOrientation()
    return state.effectiveOrientation or "horizontal"
end

---@param frameW? number
---@param frameH? number
function ChatWindow.ApplyLayout(frameW, frameH)
    ChatUI.ApplySidebarCollapsedState(ChatWindow.IsSidebarCollapsed(), true, frameW, frameH)
end

---@return boolean
function ChatWindow.IsSidebarCollapsed()
    return (Store.GetChatSidebarCollapsed and Store.GetChatSidebarCollapsed()) and true or false
end

function ChatWindow.ToggleSidebar()
    ChatUI.ApplySidebarCollapsedState(not ChatWindow.IsSidebarCollapsed(), false)
end

function ChatUI.NotifyExternalBadges()
    ChatUI.UpdateSidebarToggleButton()
    if ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.UpdateUnreadBadge then
        ns.UI.MainWindow.UpdateUnreadBadge()
    elseif ns.UI and ns.UI.UpdateChatUnreadBadge then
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

    -- Keep the override active whenever Squawker Main is open & Enter capture is ON
    -- (expanding/switching to Chat is handled dynamically inside enterFocusBtn's OnClick,
    -- avoiding Clear/Set churn and working seamlessly even during combat).
    if isMainWindowShown() and Store.GetChatCaptureEnter() and SetOverrideBindingClick then
        local bound = {}
        local function bindKey(key, btnName)
            if type(key) ~= "string" or key == "" or bound[key] then
                return
            end
            bound[key] = true
            SetOverrideBindingClick(ui.enterBindingOwner, true, key, btnName, "LeftButton")
        end
        local function bindFallbackIfUnbound(key, expectedAction, btnName)
            if bound[key] then
                return
            end
            if type(GetBindingAction) == "function" then
                local action = GetBindingAction(key)
                if type(action) == "string" and action ~= "" and action ~= expectedAction then
                    return
                end
            end
            bindKey(key, btnName)
        end
        local k1, k2, s1, s2
        if GetBindingKey then
            k1, k2 = GetBindingKey("OPENCHAT")
            bindKey(k1, "SquawkerChatEnterFocusBtn")
            bindKey(k2, "SquawkerChatEnterFocusBtn")

            s1, s2 = GetBindingKey("OPENCHATSLASH")
            bindKey(s1, "SquawkerChatSlashFocusBtn")
            bindKey(s2, "SquawkerChatSlashFocusBtn")

            local r1, r2 = GetBindingKey("REPLYMESSAGE")
            bindKey(r1, "SquawkerChatReplyFocusBtn")
            bindKey(r2, "SquawkerChatReplyFocusBtn")
        end
        if not k1 and not k2 then
            bindFallbackIfUnbound("ENTER", "OPENCHAT", "SquawkerChatEnterFocusBtn")
        end
        if not s1 and not s2 then
            bindFallbackIfUnbound("/", "OPENCHATSLASH", "SquawkerChatSlashFocusBtn")
        end
    end
end

function ChatWindow.SyncEnterBinding()
    syncEnterBinding()
end

function ChatWindow.ApplyTypography()
    local sz = Store.GetChatFontSize()
    local sideSz = math.max(11, math.min(14, sz - 1))
    Widgets.ApplyChatFont(ui.composeInput, sz)
    Widgets.ApplyChatFont(ui.composePlaceholder, sz)
    Widgets.ApplyChatFont(ui.threadSub, sideSz)
    ChatWindow.Refresh()
end

function ChatWindow.ApplyOpacity()
    if ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.ApplyOpacity then
        ns.UI.MainWindow.ApplyOpacity()
    end
end

local lastLayoutBannerShown = nil
local lastLayoutPartyBarShown = nil
local lastLayoutReplyBannerShown = nil
local lastConfigAuditAt = 0
local lastConfigAuditResult = nil
local CONFIG_AUDIT_TTL_SECONDS = 15

function ChatUI.UpdateConversationPaneLayout(force)
    if not ui.msgWrap or not ui.threadHeader then
        return
    end
    local showBanner = (ui.configBanner and ui.configBanner:IsShown()) and true or false
    local showPartyBar = (ui.partyTabBar and ui.partyTabBar:IsShown()) and true or false
    local showReplyBanner = (ui.replyBanner and ui.replyBanner:IsShown()) and true or false
    if not force
        and showBanner == lastLayoutBannerShown
        and showPartyBar == lastLayoutPartyBarShown
        and showReplyBanner == lastLayoutReplyBannerShown
    then
        return
    end
    lastLayoutBannerShown = showBanner
    lastLayoutPartyBarShown = showPartyBar
    lastLayoutReplyBannerShown = showReplyBanner

    local topAnchor = showBanner and ui.configBanner or ui.threadHeader
    local topGap = showBanner and -4 or -5

    if ui.partyTabBar and showPartyBar then
        ui.partyTabBar:ClearAllPoints()
        ui.partyTabBar:SetPoint("TOPLEFT", topAnchor, "BOTTOMLEFT", 0, topGap)
        ui.partyTabBar:SetPoint("TOPRIGHT", topAnchor, "BOTTOMRIGHT", 0, topGap)
        topAnchor = ui.partyTabBar
        topGap = -4
    end

    local function anchorContentPane(pane, bottomGap)
        if not pane then
            return
        end
        pane:ClearAllPoints()
        pane:SetPoint("TOPLEFT", topAnchor, "BOTTOMLEFT", 0, topGap)
        pane:SetPoint("BOTTOMRIGHT", ui.composeBar, "TOPRIGHT", 0, bottomGap or 5)
    end

    anchorContentPane(ui.msgWrap, showReplyBanner and 38 or 16)
    anchorContentPane(ui.partyRosterPane, 5)
    anchorContentPane(ui.partyLootPane, 5)
    anchorContentPane(ui.partyStatsPane, 5)
    anchorContentPane(ui.partyAwardsPane, 5)
end

function ChatUI.UpdateConfigWarningBanner(forceAudit)
    if not ui.configBanner or not ui.msgWrap or not ui.threadHeader then
        return
    end
    local showBanner = false
    if not state.dismissedConfigWarning and Actions.AuditBlizzardChatConfig then
        local now = time and time() or 0
        if forceAudit or not lastConfigAuditResult or (now - lastConfigAuditAt) >= CONFIG_AUDIT_TTL_SECONDS then
            lastConfigAuditResult = Actions.AuditBlizzardChatConfig()
            lastConfigAuditAt = now
        end
        local audit = lastConfigAuditResult
        if audit and audit.hasIssues then
            showBanner = true
            ui.configBannerText:SetText("|cffffc252! " .. audit.summary .. "|r")
        end
    end

    ui.configBanner:SetShown(showBanner)
    ChatUI.UpdateConversationPaneLayout()
end

function ChatWindow.Refresh()
    state.activeViewDirty = false
    if not isChatVisible() then
        ChatUI.NotifyExternalBadges()
        return
    end
    if isChatFocused() then
        ChatUI.ClearUnreadForActiveView()
    end
    ChatUI.NotifyExternalBadges()
    ChatUI.UpdateConfigWarningBanner()
    ChatUI.RenderSidebar()
    ChatUI.RenderActiveConversation()
    if ChatUI.UpdateTypingIndicator then
        ChatUI.UpdateTypingIndicator()
    end
end

---Refreshes only the sidebar/badges unless the active conversation received a new message.
function ChatWindow.RefreshPending()
    if not isChatVisible() then
        ChatUI.NotifyExternalBadges()
        return
    end
    if state.activeViewDirty then
        ChatWindow.Refresh()
        return
    end
    ChatUI.NotifyExternalBadges()
    ChatUI.RenderSidebar()
end

function ChatWindow.OnActivate()
    state.isFocused = true
    ChatUI.ClearUnreadForActiveView()
    ChatWindow.Refresh()
end

function ChatWindow.OnDeactivate()
    state.isFocused = false
    if ns.Typing and ns.Typing.NotifyStopped then
        ns.Typing.NotifyStopped()
    end
    if ChatUI.CloseInsertPicker then
        ChatUI.CloseInsertPicker()
    end
    if ui.composeInput then
        ui.composeInput:ClearFocus()
    end
    if ui.threadSearchBox and ui.threadSearchBox.editBox then
        ui.threadSearchBox.editBox:ClearFocus()
    end
    if ui.partyInviteInput then
        ui.partyInviteInput:ClearFocus()
    end
end

---@param w? number
---@param h? number
function ChatWindow.OnSizeChanged(w, h)
    ChatUI.ApplySidebarCollapsedState(ChatWindow.IsSidebarCollapsed(), true, w, h, true)
    if not isChatVisible() then
        return
    end
    local activeKind = ChatUI.ParseThreadId and ChatUI.ParseThreadId(state.activeThreadId) or nil
    if activeKind == "party" and ChatUI.LayoutPartyTabBar then
        ChatUI.LayoutPartyTabBar()
    end
end

---@return boolean
function ChatWindow.IsViewingPartyRoster()
    if not isChatVisible() then
        return false
    end
    local kind = ChatUI.ParseThreadId(state.activeThreadId)
    return kind == "party" and (state.partySubTab == "roster")
end

---@return boolean
function ChatWindow.IsViewingPartyStats()
    if not isChatVisible() then
        return false
    end
    local kind = ChatUI.ParseThreadId(state.activeThreadId)
    return kind == "party" and (state.partySubTab == "stats")
end

---@return boolean
function ChatWindow.IsViewingPartyAwards()
    if not isChatVisible() then
        return false
    end
    local kind = ChatUI.ParseThreadId(state.activeThreadId)
    return kind == "party" and (state.partySubTab == "awards")
end

---@param threadId string
---@param isSelf? boolean
---@param rawText? string
function ChatWindow.OnNewMessage(threadId, isSelf, rawText)
    if not threadId or threadId == "" then
        return
    end
    if isSelf and ChatUI.ConsumePendingSend then
        ChatUI.ConsumePendingSend(threadId, rawText)
    end
    local covered = isThreadCoveredByActiveView(threadId)
    if covered then
        state.activeViewDirty = true
    end
    if not isSelf and (threadId:sub(1, 3) == "dm:" or threadId:sub(1, 5) == "bnet:") then
        state.lastIncomingDMThreadId = threadId
    end
    local isMutedChannel = (threadId:sub(1, 8) == "channel:") and Store.IsChatChannelMuted(threadId:sub(9)) or false
    local isActivelyReading = isChatFocused() and covered
        and not (threadId == state.activeThreadId and isPartyChatHidden())
    local playedAlert = false
    if not isSelf and not isActivelyReading and not isMutedChannel then
        Store.IncrementUnread(threadId)
        local isAlertThread = (threadId:sub(1, 3) == "dm:")
            or (threadId:sub(1, 5) == "bnet:")
            or (threadId:sub(1, 6) == "party:")
        if isAlertThread then
            playedAlert = Util.PlayAlertSound(Store.GetChatAlertSound())
        end
    end
    if not isSelf
        and not playedAlert
        and not isMutedChannel
        and type(rawText) == "string"
        and rawText ~= ""
        and Store.GetKeywordAlertSound
        and Store.GetKeywordAlertSound()
        and Store.GetActiveAlertKeywords
        and Util.MatchAlertKeyword
    then
        local keywords, selfName = Store.GetActiveAlertKeywords()
        if Util.MatchAlertKeyword(rawText, keywords, selfName) then
            local now = GetTime and GetTime() or 0
            if (now - (state.lastKeywordSoundAt or 0)) >= 3 then
                state.lastKeywordSoundAt = now
                Util.PlayAlertSound(Store.GetChatAlertSound())
            end
        end
    end
    ChatUI.NotifyExternalBadges()
end

function ChatWindow.OnGlobalMouseDown()
    if not isChatVisible() or not ui.frame then
        state.isFocused = false
        return
    end
    local overChat = ui.frame.IsMouseOver and ui.frame:IsMouseOver() or false
    if overChat then
        local hadUnread = Store.GetTotalUnread() > 0
        state.isFocused = true
        ChatUI.ClearUnreadForActiveView()
        if hadUnread then
            ChatUI.NotifyExternalBadges()
            ChatUI.RenderSidebar()
        end
    else
        state.isFocused = false
    end
end

function ChatWindow.OnCombatStarted()
    state.isFocused = false
end

---@param party SquawkerPartyThread
function ChatWindow.OnPartyJoined(party)
    if not party or not party.id then
        return
    end
    local kind = ChatUI.ParseThreadId(state.activeThreadId)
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

---@param partyId? string
---@param initialSubTab? "chat"|"roster"|"loot"|"stats"|"awards"
function ChatWindow.OpenParty(partyId, initialSubTab)
    local party = nil
    if type(partyId) == "string" and partyId ~= "" then
        party = Store.GetPartyById(partyId)
    end
    if not party then
        party = Store.GetActiveParty()
    end
    if not party then
        local archived = Store.GetArchivedParties()
        if archived and #archived > 0 then
            party = archived[1]
        end
    end

    ChatWindow.Show()
    if not party then
        Util.Print("No active or archived party found.")
        return
    end

    ChatUI.SelectThread("party:" .. party.id)
    if initialSubTab == "chat" or initialSubTab == "roster" or initialSubTab == "loot" or initialSubTab == "stats" or initialSubTab == "awards" then
        state.partySubTab = initialSubTab
        ChatWindow.Refresh()
    end
end

---@param playerKey string
function ChatWindow.OpenDM(playerKey)
    if type(playerKey) ~= "string" or playerKey == "" then
        return
    end
    if Actions.HydratePlayerInfo then
        local _, resolvedKey = Actions.HydratePlayerInfo(playerKey)
        if type(resolvedKey) == "string" and resolvedKey ~= "" then
            playerKey = resolvedKey
        end
    end
    Store.UndismissDM(playerKey)
    ChatWindow.Show()
    ChatUI.SelectThread("dm:" .. playerKey)
    if ui.composeInput and ui.inputWrap and ui.inputWrap:IsShown() then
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
    ChatUI.SelectThread("bnet:" .. bnetKey)
    if ui.composeInput and ui.inputWrap and ui.inputWrap:IsShown() then
        ui.composeInput:SetFocus()
    end
end

---@return string? threadId
function ChatWindow.ResolveReplyThreadId()
    if type(state.lastIncomingDMThreadId) == "string" and state.lastIncomingDMThreadId ~= "" then
        return state.lastIncomingDMThreadId
    end
    if ChatEdit_GetLastTellTarget then
        local lastTell = ChatEdit_GetLastTellTarget()
        if not Util.HasSecret(lastTell) and type(lastTell) == "string" and lastTell ~= "" then
            local normKey, shortName = Util.NormalizePlayer(lastTell)
            local resolved = (Store.FindPlayerByName and Store.FindPlayerByName(normKey))
                or (Store.FindPlayerByName and Store.FindPlayerByName(shortName))
                or normKey
            return "dm:" .. resolved
        end
    end
    if Store.GetDMThreads then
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
            return best.isBNet and ("bnet:" .. (best.bnetKey or best.playerKey)) or ("dm:" .. best.playerKey)
        end
    end
    return nil
end

---@return boolean opened
function ChatWindow.OpenQuickReply()
    local threadId = ChatWindow.ResolveReplyThreadId()
    if not threadId then
        return false
    end
    local kind, val = ChatUI.ParseThreadId(threadId)
    if kind == "bnet" and val ~= "" then
        ChatWindow.OpenBNetDM(val)
        return true
    elseif kind == "dm" and val ~= "" then
        ChatWindow.OpenDM(val)
        return true
    end
    return false
end

---Jumps directly to the next unread conversation thread (prioritizing DMs, then Party/Raid, then Channels),
---expanding/opening Squawker to the Chat tab if needed. Safe to invoke during combat.
---@return boolean jumped, string? threadId
function ChatWindow.JumpToNextUnread()
    if not Store.GetUnreadThreads then
        return false, nil
    end
    local unread = Store.GetUnreadThreads()
    if #unread == 0 then
        return false, nil
    end

    local targetId = unread[1]
    if isChatVisible() and #unread > 1 then
        for i = 1, #unread do
            if unread[i] ~= state.activeThreadId then
                targetId = unread[i]
                break
            end
        end
    end

    local kind, val = ChatUI.ParseThreadId(targetId)
    if kind == "bnet" and val ~= "" then
        Store.UndismissDM("bnet:" .. val)
    elseif kind == "dm" and val ~= "" then
        Store.UndismissDM(val)
    elseif kind == "party" then
        state.partySubTab = "chat"
    end

    -- Select the target thread before showing Chat so OnActivate does not clear All Chat unreads.
    if isChatVisible() then
        ChatUI.SelectThread(targetId)
    else
        ChatUI.SelectThread(targetId)
        ChatWindow.Show()
    end
    return true, targetId
end

function ChatWindow.ToggleCollapse()
    if ns.UI and ns.UI.MainWindow then
        ns.UI.MainWindow.ToggleCollapse()
    end
end

function ChatWindow.Show()
    if ns.UI and ns.UI.MainWindow then
        ns.UI.MainWindow.OpenTab("chat")
    end
end

function ChatWindow.Hide()
    if ns.UI and ns.UI.MainWindow then
        ns.UI.MainWindow.Hide()
    end
end

function ChatWindow.Toggle()
    if ns.UI and ns.UI.MainWindow then
        ns.UI.MainWindow.ToggleTab("chat")
    end
end

---@return boolean
function ChatWindow.IsShown()
    return isMainWindowShown()
end

function ChatWindow.RestorePerCharLastThread()
    if not state.needsPerCharThreadRestore then
        return
    end
    if not (Util.GetSelfGUID and Util.GetSelfGUID()) then
        return
    end
    state.needsPerCharThreadRestore = false
    local lastThreadId = Store.GetLastChatThread and Store.GetLastChatThread() or nil
    if type(lastThreadId) == "string" and lastThreadId ~= "" and lastThreadId ~= state.activeThreadId then
        if ChatUI.SelectThread then
            ChatUI.SelectThread(lastThreadId)
        else
            state.activeThreadId = lastThreadId
        end
    end
end

---@param parentPane Frame
---@param mainFrame Frame
function ChatWindow.Mount(parentPane, mainFrame)
    if ui.body then
        return
    end

    local lastThreadId = Store.GetLastChatThread and Store.GetLastChatThread() or nil
    state.needsPerCharThreadRestore = (Util.GetSelfGUID and Util.GetSelfGUID() == nil) and true or false
    if type(lastThreadId) == "string" and lastThreadId ~= "" then
        state.activeThreadId = lastThreadId
    end

    ui.frame = mainFrame
    ui.body = parentPane

    ui.enterBindingOwner = CreateFrame("Frame", "SquawkerChatBindingOwner", UIParent)
    ui.enterFocusBtn = CreateFrame("Button", "SquawkerChatEnterFocusBtn", UIParent)
    ui.enterFocusBtn:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
    ui.enterFocusBtn:SetScript("OnClick", function(_, _, down)
        if down == false then
            return
        end
        if state.lastComposeEnterTime and (GetTime() - state.lastComposeEnterTime) < 0.15 then
            return
        end
        if GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus() then
            return
        end
        local mw = ns.UI and ns.UI.MainWindow
        if mw and mw.IsShown() and Store.GetChatCaptureEnter() then
            -- First Enter when minimized only expands the window; a second Enter focuses the input.
            if mw.IsCollapsed() then
                mw.OpenTab("chat")
                return
            end
            local wasOtherTab = (mw.GetActiveTab() ~= "chat")
            if wasOtherTab then
                mw.OpenTab("chat")
            end
            if ui.inputWrap and ui.inputWrap:IsShown() and ui.composeInput then
                ui.composeInput:SetFocus()
                return
            end
            if wasOtherTab then
                return
            end
        end
        if ChatFrame_OpenChat then
            ChatFrame_OpenChat("")
        end
    end)

    ui.slashFocusBtn = CreateFrame("Button", "SquawkerChatSlashFocusBtn", UIParent)
    ui.slashFocusBtn:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
    ui.slashFocusBtn:SetScript("OnClick", function(_, _, down)
        if down == false then
            return
        end
        if state.lastComposeEnterTime and (GetTime() - state.lastComposeEnterTime) < 0.15 then
            return
        end
        if GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus() then
            return
        end
        local mw = ns.UI and ns.UI.MainWindow
        if mw and mw.IsShown() and Store.GetChatCaptureEnter() then
            if mw.IsCollapsed() or (mw.GetActiveTab() ~= "chat") then
                mw.OpenTab("chat")
            end
            if ui.inputWrap and ui.inputWrap:IsShown() and ui.composeInput then
                ui.composeInput:SetFocus()
                local cur = ui.composeInput:GetText() or ""
                if cur == "" then
                    state.lastSlashFocusTime = GetTime()
                    ui.composeInput:SetText("/")
                    if ui.composeInput.SetCursorPosition then
                        ui.composeInput:SetCursorPosition(1)
                    end
                    if ui.composePlaceholder then
                        ui.composePlaceholder:Hide()
                    end
                end
                return
            end
        end
        if ChatFrame_OpenChat then
            ChatFrame_OpenChat("/")
        end
    end)

    ui.replyFocusBtn = CreateFrame("Button", "SquawkerChatReplyFocusBtn", UIParent)
    ui.replyFocusBtn:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
    ui.replyFocusBtn:SetScript("OnClick", function(_, _, down)
        if down == false then
            return
        end
        if state.lastComposeEnterTime and (GetTime() - state.lastComposeEnterTime) < 0.15 then
            return
        end
        if GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus() then
            return
        end
        local mw = ns.UI and ns.UI.MainWindow
        if mw and mw.IsShown() and Store.GetChatCaptureEnter() then
            if ChatWindow.OpenQuickReply() then
                return
            end
        end
        if ChatFrame_ReplyTell then
            ChatFrame_ReplyTell()
        end
    end)

    local sidebarWrap = ChatUI.BuildSidebar(parentPane)
    ui.sidebarWrap = sidebarWrap

    -- Right Conversation Pane
    local rightPane = CreateFrame("Frame", nil, parentPane)
    rightPane:SetPoint("TOPLEFT", sidebarWrap, "TOPRIGHT", 6, 0)
    rightPane:SetPoint("BOTTOMRIGHT", parentPane, "BOTTOMRIGHT", 0, 0)
    ui.rightPane = rightPane
    ChatUI.BuildConversationPane(rightPane)
    ChatUI.ApplySidebarCollapsedState(Store.GetChatSidebarCollapsed and Store.GetChatSidebarCollapsed() or false, true)

    -- Intercept Blizzard Social/Friends/Unit "Whisper" actions into Squawker Chat
    if Actions.InstallWhisperIntercept then
        Actions.InstallWhisperIntercept()
    end

    -- Taint-free Shift-click item/spell/quest link insertion while Squawker's compose box has focus
    if ui.composeInput then
        Widgets.RegisterLinkInsertTarget(ui.composeInput, function()
            return isChatVisible()
        end, function()
            if ui.composePlaceholder then
                ui.composePlaceholder:Hide()
            end
            ChatUI.SaveCurrentDraft()
        end)
    end
end

function ChatWindow.Init()
    if ui.body then
        return
    end
    if ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.Init then
        ns.UI.MainWindow.Init()
    end
end
