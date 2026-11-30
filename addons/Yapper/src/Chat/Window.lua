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

local HEADER_HEIGHT = 44
local COMPACT_HEADER_HEIGHT = 28
local COMPOSE_HEIGHT = 28

-- Grouped into two tables so ChatWindow stays well under Lua 5.1's 60-upvalue-per-function limit
---@type table<string, any>
local ui = {}

local state = {
    activeThreadId = "all",
    partySubTab = "chat", -- "chat" | "roster" | "loot"
    partyLootFilterIndex = 1,
    expandedPartyLoot = {},
    partyRosterPool = {},
    partyRosterHeaderPool = {},
    partyLootPool = {},
    partyRosterContentHeight = 1,
    partyLootContentHeight = 1,
    confirmPartyLeave = false,
    confirmPartyLeaveToken = 0,
    confirmPartyReset = false,
    confirmPartyResetToken = 0,
    threadSearchQuery = "",
    localSubMode = "SAY",
    groupSendMode = "GROUP", -- "GROUP" | "RAID_WARNING" (live raid thread compose toggle)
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
    composeHistory = Widgets.CreateComposeHistory(25),
    dismissedConfigWarning = false,
    isFocused = false,
    activeViewDirty = true,
}

---@diagnostic disable-next-line: missing-fields
local ChatUI = {
    ui = ui,
    state = state,
    HEADER_HEIGHT = HEADER_HEIGHT,
    COMPACT_HEADER_HEIGHT = COMPACT_HEADER_HEIGHT,
    COMPOSE_HEIGHT = COMPOSE_HEIGHT,
} --[[@as YapperChatInternal]]
ns._ChatUI = ChatUI

---@param party YapperPartyThread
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
---@param player? YapperPlayer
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
    if not ui.frame or not ui.frame:IsShown() or state.isCollapsed then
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

function ChatUI.ClearUnreadForActiveView()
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
    state.isFocused = true
    if state.activeThreadId ~= threadId then
        ChatUI.SaveCurrentDraft()
        state.activeThreadId = threadId
        state.partySubTab = "chat"
        state.confirmPartyLeave = false
        state.confirmPartyReset = false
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
    end
    ChatUI.ClearUnreadForActiveView()
    ChatWindow.Refresh()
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

function ChatUI.NotifyExternalBadges()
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
        if ui.partyInviteInput then
            ui.partyInviteInput:ClearFocus()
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
        ChatUI.ClearUnreadForActiveView()
        ChatWindow.Refresh()
    end
end

function ChatWindow.ApplyTypography()
    local sz = Store.GetChatFontSize()
    local sideSz = math.max(11, math.min(14, sz - 1))
    Widgets.SetFontSize(ui.composeInput, sz)
    Widgets.SetFontSize(ui.composePlaceholder, sz)
    Widgets.SetFontSize(ui.threadSub, sideSz)
    ChatWindow.Refresh()
end

function ChatWindow.ApplyOpacity()
    if ui.frame then
        ui.frame:SetAlpha(Store.GetWindowOpacity())
    end
end

function ChatUI.UpdateConversationPaneLayout()
    if not ui.msgWrap or not ui.threadHeader then
        return
    end
    local showBanner = (ui.configBanner and ui.configBanner:IsShown()) and true or false
    local showPartyBar = (ui.partyTabBar and ui.partyTabBar:IsShown()) and true or false

    local topAnchor = showBanner and ui.configBanner or ui.threadHeader
    local topGap = showBanner and -4 or -5

    if ui.partyTabBar and showPartyBar then
        ui.partyTabBar:ClearAllPoints()
        ui.partyTabBar:SetPoint("TOPLEFT", topAnchor, "BOTTOMLEFT", 0, topGap)
        ui.partyTabBar:SetPoint("TOPRIGHT", topAnchor, "BOTTOMRIGHT", 0, topGap)
        topAnchor = ui.partyTabBar
        topGap = -4
    end

    local function anchorContentPane(pane)
        if not pane then
            return
        end
        pane:ClearAllPoints()
        pane:SetPoint("TOPLEFT", topAnchor, "BOTTOMLEFT", 0, topGap)
        pane:SetPoint("BOTTOMRIGHT", ui.composeBar, "TOPRIGHT", 0, 5)
    end

    anchorContentPane(ui.msgWrap)
    anchorContentPane(ui.partyRosterPane)
    anchorContentPane(ui.partyLootPane)
end

function ChatUI.UpdateConfigWarningBanner()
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
    ChatUI.UpdateConversationPaneLayout()
end

function ChatWindow.Refresh()
    state.activeViewDirty = false
    if not ui.frame or not ui.frame:IsShown() then
        ChatUI.NotifyExternalBadges()
        return
    end
    if state.isCollapsed then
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
end

---Refreshes only the sidebar/badges unless the active conversation received a new message.
function ChatWindow.RefreshPending()
    if not ui.frame or not ui.frame:IsShown() or state.isCollapsed then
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

---@param threadId string
---@param isSelf? boolean
function ChatWindow.OnNewMessage(threadId, isSelf)
    if not threadId or threadId == "" then
        return
    end
    local covered = isThreadCoveredByActiveView(threadId)
    if covered then
        state.activeViewDirty = true
    end
    local isMutedChannel = (threadId:sub(1, 8) == "channel:") and Store.IsChatChannelMuted(threadId:sub(9)) or false
    local isActivelyReading = isChatFocused() and covered
    if not isSelf and not isActivelyReading and not isMutedChannel then
        Store.IncrementUnread(threadId)
        local isAlertThread = (threadId:sub(1, 3) == "dm:")
            or (threadId:sub(1, 5) == "bnet:")
            or (threadId:sub(1, 6) == "party:")
        if isAlertThread then
            Util.PlayAlertSound(Store.GetChatAlertSound())
        end
    end
    ChatUI.NotifyExternalBadges()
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

---@param party YapperPartyThread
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
---@param initialSubTab? "chat"|"roster"|"loot"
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
    if state.isCollapsed then
        applyCollapsedState(false)
    end
    if not party then
        Util.Print("No active or archived party found.")
        return
    end

    ChatUI.SelectThread("party:" .. party.id)
    if initialSubTab == "chat" or initialSubTab == "roster" or initialSubTab == "loot" then
        state.partySubTab = initialSubTab
        ChatWindow.Refresh()
    end
end

---@param playerKey string
function ChatWindow.OpenDM(playerKey)
    if type(playerKey) ~= "string" or playerKey == "" then
        return
    end
    Store.UndismissDM(playerKey)
    if Actions.HydratePlayerInfo then
        Actions.HydratePlayerInfo(playerKey)
    end
    ChatWindow.Show()
    if state.isCollapsed then
        applyCollapsedState(false)
    end
    ChatUI.SelectThread("dm:" .. playerKey)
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
    ChatUI.SelectThread("bnet:" .. bnetKey)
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
    Widgets.AttachTooltip(closeBtn, "Close Chat",
        "Hides Yapper - Chat. Reopen anytime via /yap chat or Shift-click minimap.")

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

    local settingsBtn = Widgets.CreateTitleIconButton(titleBar, "Interface\\Buttons\\UI-OptionsButton",
        Theme.CONTROL_HOVER, function()
        if ns.UI and ns.UI.SettingsWindow then
            ns.UI.SettingsWindow.Toggle()
        end
    end)
    settingsBtn:SetPoint("RIGHT", collapseBtn, "LEFT", -2, 0)
    Widgets.AttachTooltip(settingsBtn, "Yapper Settings",
        "Open font size, Enter capture, opacity, and storage settings (/yap settings).")

    local analyticsBtn = Widgets.CreateActionButton(titleBar, "Analytics", function()
        if ns.UI and ns.UI.Toggle then
            ns.UI.Toggle()
        end
    end)
    analyticsBtn:SetSize(62, 19)
    analyticsBtn:SetPoint("RIGHT", settingsBtn, "LEFT", -4, 0)
    Widgets.AttachTooltip(analyticsBtn, "Yapper - Analytics",
        "Toggle the Yapper - Analytics leaderboard & history window (/yap).")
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
        frame:SetResizeBounds(Layout.MIN_CHAT_WIDTH, Layout.MIN_CHAT_HEIGHT, Layout.MAX_CHAT_WIDTH,
            Layout.MAX_CHAT_HEIGHT)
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

    local sidebarWrap = ChatUI.BuildSidebar(body)

    -- Right Conversation Pane
    local rightPane = CreateFrame("Frame", nil, body)
    rightPane:SetPoint("TOPLEFT", sidebarWrap, "TOPRIGHT", 6, 0)
    rightPane:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
    ChatUI.BuildConversationPane(rightPane)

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
            ChatUI.RenderSidebar()
            ChatUI.RenderActiveConversation()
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
        if ui.partyInviteInput then
            ui.partyInviteInput:ClearFocus()
        end
        Store.SetChatWindowShown(false)
        syncEnterBinding()
        syncEscProxy()
    end)
    ChatWindow.ApplyOpacity()
    syncEnterBinding()
    syncEscProxy()

    -- Intercept Blizzard Social/Friends/Unit "Whisper" actions into Yapper - Chat
    if Actions.InstallWhisperIntercept then
        Actions.InstallWhisperIntercept()
    end

    -- Taint-free Shift-click item/spell/quest link insertion while Yapper's compose box has focus
    if ui.composeInput then
        Widgets.RegisterLinkInsertTarget(ui.composeInput, function()
            return (ui.frame and ui.frame:IsShown() and not state.isCollapsed) and true or false
        end, function()
            if ui.composePlaceholder then
                ui.composePlaceholder:Hide()
            end
            ChatUI.SaveCurrentDraft()
        end)
    end
end
