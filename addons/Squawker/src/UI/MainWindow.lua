---@type string, SquawkerNS
local _, ns = ...

local Config = ns.Config
local Layout = ns.Layout
local Theme = ns.Theme
local Store = ns.Store
local Util = ns.Util
local Widgets = ns.Widgets

ns.UI = ns.UI or {}
local UI = ns.UI

---@class SquawkerMainWindow
local MainWindow = {}
UI.MainWindow = MainWindow

-- Grouped into two tables so MainWindow stays well under Lua 5.1's 60-upvalue limit
---@type table<string, any>
local ui = {
    navButtons = {},
    panes = {},
}

local state = {
    activeTab = "chat",       -- "chat" | "social" | "analytics" | "settings"
    previousTab = "chat",     -- "chat" | "social" | "analytics"
    isCollapsed = false,
    expandedWidth = Layout.CHAT_WIDTH,
    expandedHeight = Layout.CHAT_HEIGHT,
    syncingEscProxy = false,
    applyingCollapse = false,
    isDragging = false,
    isResizing = false,
    resizingViaEdge = false,
    inCombat = false,
    resizeTimerPending = false,
    pendingResizeW = nil,
    pendingResizeH = nil,
    combatAutoCollapsed = false,
    fadeActive = true,
    fadeIdleElapsed = 0,
    fadePollAccum = 0,
    currentAlpha = 1.0,
    chatTabBlinking = false,
    chatBlinkElapsed = 0,
    closeBtnShown = nil,
    layoutVersion = 0,
    tabLayoutVersion = {},
}

local NAV_TAB_WIDTH = 78
local RESIZE_THROTTLE_SECONDS = 0.06
local IDLE_FADE_DELAY = 0.6
local FADE_OUT_SPEED = 1.8
local FADE_POLL_INTERVAL = 0.08

---@param tab string
---@return table?
local function getViewModule(tab)
    if tab == "chat" then
        return UI.ChatWindow
    elseif tab == "social" then
        return UI.SocialView
    elseif tab == "analytics" then
        return UI.AnalyticsView
    elseif tab == "settings" then
        return UI.SettingsView
    end
    return nil
end

local function anchorToBottomLeft()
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

local function updateNavVisuals()
    local tabs = { "chat", "social", "analytics" }
    for i = 1, #tabs do
        local key = tabs[i]
        Widgets.SetTabActive(ui.navButtons[key], state.activeTab == key)
    end

    if ui.settingsBtn then
        local settingsActive = (state.activeTab == "settings")
        Widgets.SetColor(ui.settingsBtn._bg, settingsActive and Theme.TAB_ACTIVE or { 0.10, 0.08, 0.06, 0.65 })
        if ui.settingsBtn._accent then
            ui.settingsBtn._accent:SetShown(settingsActive)
        end
    end
end

local lastChatUnread = nil
local lastFriendsOnline = nil
local lastFriendsInvites = nil

local function syncChatTabBlink()
    local chatBtn = ui.navButtons.chat
    if not chatBtn or not chatBtn._alertGlow then
        state.chatTabBlinking = false
        return
    end
    local isVisible = ui.frame and (ui.frame.IsVisible and ui.frame:IsVisible() or ui.frame:IsShown())
    local shouldBlink = (isVisible and state.isCollapsed
        and Store.HasPriorityUnread and Store.HasPriorityUnread()) and true or false
    if shouldBlink == state.chatTabBlinking then
        return
    end
    state.chatTabBlinking = shouldBlink
    if shouldBlink then
        state.chatBlinkElapsed = 0
        chatBtn._alertGlow:SetAlpha(0.55)
        chatBtn._alertGlow:Show()
        chatBtn:SetScript("OnUpdate", function(_, dt)
            state.chatBlinkElapsed = (state.chatBlinkElapsed or 0) + (dt or 0)
            local wave = 0.5 + 0.5 * math.sin(state.chatBlinkElapsed * 4.5)
            chatBtn._alertGlow:SetAlpha(0.10 + (0.50 * wave))
        end)
    else
        chatBtn:SetScript("OnUpdate", nil)
        chatBtn._alertGlow:SetAlpha(0)
        chatBtn._alertGlow:Hide()
    end
end

---@return boolean
function MainWindow.IsChatTabBlinking()
    return state.chatTabBlinking and true or false
end

function MainWindow.UpdateUnreadBadge()
    if not ui.frame or not (ui.frame.IsVisible and ui.frame:IsVisible() or ui.frame:IsShown()) then
        syncChatTabBlink()
        return
    end
    local chatBtn = ui.navButtons.chat
    if chatBtn and chatBtn._label then
        local unread = Store.GetTotalUnread()
        if unread ~= lastChatUnread then
            lastChatUnread = unread
            if unread > 0 then
                local countStr = (unread > 99) and "99+" or tostring(unread)
                chatBtn._label:SetText("Chat |cffffd100(" .. countStr .. ")|r")
            else
                chatBtn._label:SetText("Chat")
            end
        end
    end

    syncChatTabBlink()

    local socialBtn = ui.navButtons.social
    if socialBtn and socialBtn._label and ns.Actions and ns.Actions.GetFriendsSummaryCounts then
        local onlineCount, _, pendingInvites = ns.Actions.GetFriendsSummaryCounts()
        if onlineCount ~= lastFriendsOnline or pendingInvites ~= lastFriendsInvites then
            lastFriendsOnline = onlineCount
            lastFriendsInvites = pendingInvites
            if pendingInvites > 0 then
                socialBtn._label:SetText("Social |cffffd100(" .. tostring(pendingInvites) .. "!)|r")
            elseif onlineCount > 0 then
                socialBtn._label:SetText("Social |cff55e68a(" .. tostring(onlineCount) .. ")|r")
            else
                socialBtn._label:SetText("Social")
            end
        end
    end
end

---@param tab? string
local function notifyDeactivate(tab)
    Widgets.HideContextMenu()
    local mod = tab and getViewModule(tab) or nil
    if mod and mod.OnDeactivate then
        mod.OnDeactivate()
    end
end

---@param tab? string
local function notifyActivate(tab)
    local mod = tab and getViewModule(tab) or nil
    if mod and mod.OnActivate then
        mod.OnActivate()
    elseif mod and mod.Refresh then
        mod.Refresh()
    end
    if tab and mod and mod.OnSizeChanged and state.tabLayoutVersion[tab] ~= state.layoutVersion then
        state.tabLayoutVersion[tab] = state.layoutVersion
        mod.OnSizeChanged(state.expandedWidth, state.expandedHeight)
    end
end

---@return boolean
local function isInCombat()
    if state.inCombat then
        return true
    end
    return (InCombatLockdown and InCombatLockdown()) and true or false
end

local function syncResizeHandles()
    local locked = Store.GetWindowLocked and Store.GetWindowLocked() or false
    local showGrip = (not state.isCollapsed) and (not locked)
    local showEdges = showGrip and (not isInCombat())
    if ui.resizeHandle then
        ui.resizeHandle:SetShown(showGrip)
    end
    if ui.resizeEdges then
        ui.resizeEdges:SetShown(showEdges)
    end
end

---@param collapsed boolean
---@param skipPersist? boolean
---@param skipSound? boolean
---@param isCombatAuto? boolean
local function applyCollapsedState(collapsed, skipPersist, skipSound, isCombatAuto)
    state.isCollapsed = collapsed and true or false
    if not isCombatAuto then
        state.combatAutoCollapsed = false
    end
    if not ui.frame then
        return
    end

    if not skipPersist then
        anchorToBottomLeft()
        Store.SetChatWindowCollapsed(state.isCollapsed)
    elseif isCombatAuto and ui.frame:IsShown() then
        anchorToBottomLeft()
    end

    state.applyingCollapse = true
    if state.isCollapsed then
        notifyDeactivate(state.activeTab)
        if ui.body then
            ui.body:Hide()
        end
        syncResizeHandles()
        ui.frame:SetHeight(Layout.TITLE_HEIGHT + 8)
    else
        ui.frame:SetHeight(state.expandedHeight or Layout.CHAT_HEIGHT)
        if ui.body then
            ui.body:Show()
        end
        syncResizeHandles()
    end
    state.applyingCollapse = false

    if ui.collapseBtn and ui.collapseBtn._label then
        ui.collapseBtn._label:SetText(state.isCollapsed and "+" or "-")
    end
    MainWindow.UpdateUnreadBadge()
    syncEscProxy()

    if not state.isCollapsed and (not skipPersist or isCombatAuto) and ui.frame:IsShown() then
        notifyActivate(state.activeTab)
    end
    if not skipPersist and not skipSound and ui.frame:IsShown() then
        Util.PlayUISound(state.isCollapsed and "close" or "open")
    end
end

---@param tab "chat"|"social"|"analytics"|"settings"
function MainWindow.SetTab(tab)
    if tab ~= "chat" and tab ~= "social" and tab ~= "analytics" and tab ~= "settings" then
        tab = "chat"
    end
    local prev = state.activeTab
    if prev ~= tab then
        notifyDeactivate(prev)
        if prev == "chat" or prev == "social" or prev == "analytics" then
            state.previousTab = prev
        end
        state.activeTab = tab
        if tab == "chat" or tab == "social" or tab == "analytics" then
            Store.SetMainActiveTab(tab)
        end
    end

    for key, pane in pairs(ui.panes) do
        pane:SetShown(key == state.activeTab)
    end
    updateNavVisuals()
    MainWindow.UpdateUnreadBadge()

    if ui.frame and ui.frame:IsShown() and not state.isCollapsed then
        notifyActivate(state.activeTab)
    end
end

---@param tab "chat"|"social"|"analytics"|"settings"
function MainWindow.OpenTab(tab)
    if not ui.frame then
        return
    end
    local wasShown = ui.frame:IsShown()
    if not wasShown then
        ui.frame:Show()
        Store.SetChatWindowShown(true)
        Util.PlayUISound("open")
    end
    local wasCollapsed = state.isCollapsed
    MainWindow.SetTab(tab)
    if wasCollapsed then
        applyCollapsedState(false, false, not wasShown)
    end
    MainWindow.SyncCloseButton()
    if UI.ChatWindow and UI.ChatWindow.SyncEnterBinding then
        UI.ChatWindow.SyncEnterBinding()
    end
    MainWindow.ApplyOpacity()
    syncEscProxy()
end

function MainWindow.OpenWelcome()
    if UI.WelcomeView and UI.WelcomeView.Show then
        UI.WelcomeView.Show()
    end
end

---@param tab "chat"|"social"|"analytics"|"settings"
function MainWindow.ToggleTab(tab)
    if not ui.frame then
        return
    end
    if ui.frame:IsShown() and not state.isCollapsed and state.activeTab == tab then
        if tab == "settings" then
            MainWindow.SetTab(state.previousTab or "chat")
        else
            MainWindow.Hide()
        end
        return
    end
    MainWindow.OpenTab(tab)
end

---@return Frame?
function MainWindow.GetFrame()
    return ui.frame
end

---@return Button? resizeHandle, table? resizeEdges
function MainWindow.GetResizeControls()
    return ui.resizeHandle, ui.resizeEdges
end

---@return SquawkerStyledButton? closeBtn, SquawkerStyledButton? collapseBtn, SquawkerStyledButton? settingsBtn, Frame? titleBar
function MainWindow.GetTitleControls()
    return ui.closeBtn, ui.collapseBtn, ui.settingsBtn, ui.titleBar
end

---@return "chat"|"social"|"analytics"|"settings"
function MainWindow.GetActiveTab()
    return state.activeTab
end

---@return boolean
function MainWindow.IsShown()
    return ui.frame and ui.frame:IsShown() or false
end

---@return boolean
function MainWindow.IsCollapsed()
    return state.isCollapsed and true or false
end

---@param tab "chat"|"social"|"analytics"|"settings"
---@return boolean
function MainWindow.IsTabVisible(tab)
    return (ui.frame and ui.frame:IsShown() and not state.isCollapsed and state.activeTab == tab) and true or false
end

---@param collapsed boolean
function MainWindow.SetCollapsed(collapsed)
    applyCollapsedState(collapsed)
end

function MainWindow.ToggleCollapse()
    if not ui.frame then
        return
    end
    if not ui.frame:IsShown() then
        MainWindow.Show()
        if state.isCollapsed then
            applyCollapsedState(false, false, true)
        end
        return
    end
    applyCollapsedState(not state.isCollapsed)
end

---@param tab? "chat"|"social"|"analytics"|"settings"
function MainWindow.Show(tab)
    if not ui.frame then
        return
    end
    local wasShown = ui.frame:IsShown()
    if tab then
        MainWindow.SetTab(tab)
    end
    ui.frame:Show()
    Store.SetChatWindowShown(true)
    if not wasShown then
        Util.PlayUISound("open")
    end
    MainWindow.SyncCloseButton()
    if UI.ChatWindow and UI.ChatWindow.SyncEnterBinding then
        UI.ChatWindow.SyncEnterBinding()
    end
    MainWindow.ApplyOpacity()
    syncEscProxy()
    if not state.isCollapsed then
        notifyActivate(state.activeTab)
    else
        MainWindow.UpdateUnreadBadge()
    end
end

function MainWindow.Hide()
    if not ui.frame then
        return
    end
    local wasShown = ui.frame:IsShown()
    state.combatAutoCollapsed = false
    notifyDeactivate(state.activeTab)
    ui.frame:Hide()
    Store.SetChatWindowShown(false)
    if wasShown then
        Util.PlayUISound("close")
    end
    if UI.ChatWindow and UI.ChatWindow.SyncEnterBinding then
        UI.ChatWindow.SyncEnterBinding()
    end
    syncEscProxy()
end

function MainWindow.Toggle()
    if not ui.frame then
        return
    end
    if ui.frame:IsShown() then
        MainWindow.Hide()
    else
        MainWindow.Show()
    end
end

---@return boolean
local function isKeyboardFocusInsideMain()
    if GetCurrentKeyBoardFocus then
        local focus = GetCurrentKeyBoardFocus()
        while focus do
            if focus == ui.frame then
                return true
            end
            focus = focus.GetParent and focus:GetParent() or nil
        end
    end
    if UI.ChatWindow and UI.ChatWindow.HasInputFocus and UI.ChatWindow.HasInputFocus() then
        return true
    end
    return false
end

---@return boolean
local function isWindowInteractive()
    if state.isDragging or state.isResizing then
        return true
    end
    if ui.frame and ui.frame.IsMouseOver and ui.frame:IsMouseOver() then
        return true
    end
    if Widgets.IsContextMenuShown and Widgets.IsContextMenuShown() then
        return true
    end
    if UI.AnalyticsView and UI.AnalyticsView.IsChannelDropdownShown and UI.AnalyticsView.IsChannelDropdownShown() then
        return true
    end
    if isKeyboardFocusInsideMain() then
        return true
    end
    return false
end

---@param elapsed? number
---@param immediate? boolean
function MainWindow.UpdateFade(elapsed, immediate)
    if not ui.frame then
        return
    end
    local activeAlpha = Store.GetWindowOpacity()
    local idleAlpha = Store.GetIdleOpacity and Store.GetIdleOpacity() or nil
    if not idleAlpha then
        state.fadeActive = true
        state.fadeIdleElapsed = 0
        state.currentAlpha = activeAlpha
        ui.frame:SetAlpha(activeAlpha)
        return
    end

    local interactive = isWindowInteractive()
    if interactive then
        state.fadeActive = true
        state.fadeIdleElapsed = 0
        if state.currentAlpha ~= activeAlpha then
            state.currentAlpha = activeAlpha
            ui.frame:SetAlpha(activeAlpha)
        end
        return
    end

    local targetAlpha = activeAlpha
    local dt = (type(elapsed) == "number" and elapsed > 0) and elapsed or 0
    state.fadeIdleElapsed = (state.fadeIdleElapsed or 0) + dt
    if immediate or state.fadeIdleElapsed >= IDLE_FADE_DELAY then
        state.fadeActive = false
        targetAlpha = math.min(activeAlpha, idleAlpha)
    end

    local cur = (type(state.currentAlpha) == "number") and state.currentAlpha or activeAlpha
    if immediate or not elapsed or elapsed <= 0 then
        state.currentAlpha = targetAlpha
        ui.frame:SetAlpha(targetAlpha)
        return
    end

    local diff = targetAlpha - cur
    if math.abs(diff) <= 0.005 then
        if cur ~= targetAlpha then
            state.currentAlpha = targetAlpha
            ui.frame:SetAlpha(targetAlpha)
        end
        return
    end

    local step = FADE_OUT_SPEED * elapsed
    cur = math.max(targetAlpha, cur - step)
    state.currentAlpha = cur
    ui.frame:SetAlpha(cur)
end

local function onFadeUpdate(_, elapsed)
    local dt = (type(elapsed) == "number" and elapsed > 0) and elapsed or 0
    local activeAlpha = Store.GetWindowOpacity()
    local idleAlpha = Store.GetIdleOpacity and Store.GetIdleOpacity() or nil
    if not idleAlpha then
        MainWindow.UpdateFade(0, true)
        if ui.frame then
            ui.frame:SetScript("OnUpdate", nil)
        end
        return
    end
    -- Detect renewed interaction immediately (no polling throttle) so hover/focus snaps to active opacity on the first frame.
    if (not state.fadeActive or (state.currentAlpha or activeAlpha) < activeAlpha) and isWindowInteractive() then
        state.fadePollAccum = 0
        MainWindow.UpdateFade(0, true)
        return
    end
    local targetSteady = state.fadeActive and activeAlpha or math.min(activeAlpha, idleAlpha)
    local isTransitioning = math.abs((state.currentAlpha or activeAlpha) - targetSteady) > 0.005
    if not isTransitioning then
        state.fadePollAccum = (state.fadePollAccum or 0) + dt
        if state.fadePollAccum < FADE_POLL_INTERVAL then
            return
        end
        local stepDt = state.fadePollAccum
        state.fadePollAccum = 0
        MainWindow.UpdateFade(stepDt, false)
    else
        state.fadePollAccum = 0
        MainWindow.UpdateFade(dt, false)
    end
end

local function syncFadeUpdater()
    if not ui.frame then
        return
    end
    local hasIdleFade = (Store.GetIdleOpacity and Store.GetIdleOpacity() ~= nil) and true or false
    if hasIdleFade and ui.frame:IsShown() then
        ui.frame:SetScript("OnUpdate", onFadeUpdate)
    else
        ui.frame:SetScript("OnUpdate", nil)
    end
end

function MainWindow.NotifyInteraction()
    if not ui.frame or not ui.frame:IsShown() then
        return
    end
    if Store.GetIdleOpacity and Store.GetIdleOpacity() then
        state.fadeActive = true
        state.fadeIdleElapsed = 0
        local activeAlpha = Store.GetWindowOpacity()
        state.currentAlpha = activeAlpha
        ui.frame:SetAlpha(activeAlpha)
    end
end

function MainWindow.ApplyOpacity()
    local alpha = Store.GetWindowOpacity()
    if ui.frame then
        syncFadeUpdater()
        if Store.GetIdleOpacity and Store.GetIdleOpacity() then
            MainWindow.UpdateFade(0, true)
        else
            state.currentAlpha = alpha
            ui.frame:SetAlpha(alpha)
        end
    end
    if UI.DetailDrawer and UI.DetailDrawer.ApplyOpacity then
        UI.DetailDrawer.ApplyOpacity()
    end
end

function MainWindow.OnCombatStarted()
    state.inCombat = true
    if state.isResizing and state.resizingViaEdge and ui.frame then
        ui.frame:StopMovingOrSizing()
        if ui.onResizeStop then
            ui.onResizeStop()
        else
            state.isResizing = false
            state.resizingViaEdge = false
        end
    end
    syncResizeHandles()
    if not (Store.GetAutoCollapseInCombat and Store.GetAutoCollapseInCombat()) then
        return
    end
    if ui.frame and ui.frame:IsShown() and not state.isCollapsed then
        state.combatAutoCollapsed = true
        applyCollapsedState(true, true, true, true)
    end
end

function MainWindow.OnCombatEnded()
    state.inCombat = false
    if state.combatAutoCollapsed then
        state.combatAutoCollapsed = false
        if ui.frame and ui.frame:IsShown() and state.isCollapsed then
            applyCollapsedState(false, true, true, true)
            return
        end
    end
    syncResizeHandles()
end

function MainWindow.ApplyLockState()
    local locked = Store.GetWindowLocked and Store.GetWindowLocked() or false
    if ui.frame then
        ui.frame:SetMovable(not locked)
        ui.frame:SetResizable(not locked)
    end
    syncResizeHandles()
end

function MainWindow.SyncCloseButton()
    if not ui.closeBtn or not ui.collapseBtn or not ui.titleBar then
        return
    end
    local hideBlizz = (Store.GetHideBlizzardChat and Store.GetHideBlizzardChat()) and true or false
    local shouldShow = not hideBlizz
    if state.closeBtnShown == shouldShow then
        return
    end
    state.closeBtnShown = shouldShow
    if not shouldShow and GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(ui.closeBtn) then
        GameTooltip:Hide()
    end
    ui.closeBtn:SetShown(shouldShow)
    ui.collapseBtn:ClearAllPoints()
    if shouldShow then
        ui.collapseBtn:SetPoint("RIGHT", ui.closeBtn, "LEFT", -2, 0)
    else
        ui.collapseBtn:SetPoint("RIGHT", ui.titleBar, "RIGHT", -4, 0)
    end
    if ui.layoutTitleBar then
        ui.layoutTitleBar(state.expandedWidth)
    end
end

---@param opts? { fullChat?: boolean }
function MainWindow.Refresh(opts)
    local isChatOnly = (opts ~= nil and opts.fullChat == false)
    MainWindow.SyncCloseButton()
    if UI.MinimapButton and UI.MinimapButton.UpdateUnreadBadge then
        UI.MinimapButton.UpdateUnreadBadge()
    end
    if UI.DetailDrawer and UI.DetailDrawer.Refresh then
        UI.DetailDrawer.Refresh(opts)
    end
    if not ui.frame or not ui.frame:IsShown() then
        return
    end
    MainWindow.UpdateUnreadBadge()
    if state.isCollapsed then
        return
    end
    local mod = getViewModule(state.activeTab)
    if not mod then
        return
    end
    if isChatOnly then
        if state.activeTab == "chat" and mod.RefreshPending then
            mod.RefreshPending()
        elseif state.activeTab == "analytics" and mod.Refresh then
            mod.Refresh(opts)
        end
        return
    end
    if mod.Refresh then
        mod.Refresh(opts)
    end
end

---@param parent Frame
---@param key "chat"|"social"|"analytics"
---@param labelText string
---@param width number
---@return SquawkerTabButton
local function createNavTab(parent, key, labelText, width)
    local btn = Widgets.CreateTabButton(parent, labelText, function()
        local wasCollapsed = state.isCollapsed
        MainWindow.SetTab(key)
        if wasCollapsed then
            applyCollapsedState(false)
        end
    end, { width = width, height = 20, fontObject = "GameFontNormalSmall" })

    ui.navButtons[key] = btn
    return btn
end

---@param parent Frame
local function buildTitleBar(parent)
    local titleBar = Widgets.CreateHeaderBar(parent, Layout.TITLE_HEIGHT)
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    titleBar:SetScript("OnDragStart", function()
        if Store.GetWindowLocked and Store.GetWindowLocked() then
            return
        end
        state.isDragging = true
        ui.frame:StartMoving()
    end)
    titleBar:SetScript("OnDragStop", function()
        if not state.isDragging then
            return
        end
        state.isDragging = false
        ui.frame:StopMovingOrSizing()
        anchorToBottomLeft()
        if UI.DetailDrawer and UI.DetailDrawer.Reposition then
            UI.DetailDrawer.Reposition()
        end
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

    local brandText = titleBar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    brandText:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    brandText:SetText("Squawker")
    brandText:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    ui.titleBar = titleBar
    ui.brandText = brandText

    local chatTab = createNavTab(titleBar, "chat", "Chat", NAV_TAB_WIDTH)
    chatTab:SetPoint("LEFT", brandText, "RIGHT", 12, 0)
    local alertGlow = chatTab:CreateTexture(nil, "OVERLAY")
    alertGlow:SetAllPoints(chatTab)
    alertGlow:SetColorTexture(1.00, 0.78, 0.18, 0.55)
    alertGlow:SetAlpha(0)
    alertGlow:Hide()
    chatTab._alertGlow = alertGlow
    Widgets.AttachTooltip(chatTab, "Squawker Chat", "Channels, Direct Messages, and Live/Archived Party threads.")

    local socialTab = createNavTab(titleBar, "social", "Social", 88)
    socialTab:SetPoint("LEFT", chatTab, "RIGHT", 4, 0)
    Widgets.AttachTooltip(
        socialTab,
        "Squawker Social",
        function()
            local parts = {}
            if ns.Actions and ns.Actions.GetFriendsSummaryCounts then
                local onlineF = ns.Actions.GetFriendsSummaryCounts()
                table.insert(parts, tostring(onlineF) .. " friends online")
            end
            if ns.Actions and ns.Actions.GetGuildSummaryCounts then
                local onlineG, _, inGuild = ns.Actions.GetGuildSummaryCounts()
                if inGuild then
                    table.insert(parts, tostring(onlineG) .. " guildmates online")
                end
            end
            local base = "Character & Battle.net friends, Guild roster, presence status, friend requests, and ignore list."
            if #parts > 0 then
                return base .. "\n|cff55e68a" .. table.concat(parts, " · ") .. "|r"
            end
            return base
        end
    )

    local analyticsTab = createNavTab(titleBar, "analytics", "Analytics", NAV_TAB_WIDTH)
    analyticsTab:SetPoint("LEFT", socialTab, "RIGHT", 4, 0)
    Widgets.AttachTooltip(analyticsTab, "Squawker Analytics", "Chat leaderboards, zone activity, and Alliance vs. Horde split.")

    local closeBtn = Widgets.CreateCloseButton(titleBar, function()
        if Store.GetHideBlizzardChat and Store.GetHideBlizzardChat() then
            return
        end
        MainWindow.Hide()
    end)
    closeBtn:SetPoint("RIGHT", titleBar, "RIGHT", -4, 0)
    Widgets.AttachTooltip(closeBtn, "Close Squawker", "Hides Squawker. Reopen anytime via /squawk or the minimap button.")
    ui.closeBtn = closeBtn

    local collapseBtn = Widgets.CreateTitleButton(titleBar, "-", Theme.CONTROL_HOVER, function()
        applyCollapsedState(not state.isCollapsed)
    end, false)
    collapseBtn:SetPoint("RIGHT", closeBtn, "LEFT", -2, 0)
    Widgets.AttachTooltip(
        collapseBtn,
        function()
            return state.isCollapsed and "Expand Squawker" or "Minimize Squawker"
        end,
        "Collapses Squawker downward to a compact bar (or press Esc, or double-click the title bar)."
    )
    ui.collapseBtn = collapseBtn

    local settingsBtn = Widgets.CreateTitleIconButton(titleBar, "Interface\\Buttons\\UI-OptionsButton", Theme.CONTROL_HOVER, function()
        if state.isCollapsed then
            MainWindow.SetTab("settings")
            applyCollapsedState(false)
        elseif state.activeTab == "settings" then
            MainWindow.SetTab(state.previousTab or "chat")
        else
            MainWindow.SetTab("settings")
        end
    end, "tab")
    settingsBtn:SetPoint("RIGHT", collapseBtn, "LEFT", -4, 0)
    local settingsAccent = settingsBtn:CreateTexture(nil, "ARTWORK")
    settingsAccent:SetPoint("BOTTOMLEFT", settingsBtn, "BOTTOMLEFT", 1, 1)
    settingsAccent:SetPoint("BOTTOMRIGHT", settingsBtn, "BOTTOMRIGHT", -1, 1)
    settingsAccent:SetHeight(2)
    Widgets.SetColor(settingsAccent, Theme.ACCENT)
    settingsAccent:Hide()
    settingsBtn._accent = settingsAccent
    settingsBtn:SetScript("OnLeave", function(self)
        local active = (state.activeTab == "settings")
        Widgets.SetColor(self._bg, active and Theme.TAB_ACTIVE or { 0.10, 0.08, 0.06, 0.65 })
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    Widgets.AttachTooltip(settingsBtn, "Squawker Settings", "Toggle font size, Enter capture, opacity, and storage settings (/squawk settings).")
    ui.settingsBtn = settingsBtn
end

---Computes resize bounds clamped dynamically to the active viewport (including Offhand / multi-monitor spans).
---@return integer minW, integer minH, integer maxW, integer maxH
function MainWindow.GetDynamicResizeBounds()
    local minW = Layout.MIN_CHAT_WIDTH
    local minH = Layout.MIN_CHAT_HEIGHT
    local maxW = Layout.MAX_CHAT_WIDTH
    local maxH = Layout.MAX_CHAT_HEIGHT

    local viewW, viewH = nil, nil
    if UIParent and UIParent.GetWidth and UIParent.GetHeight then
        local uiW = UIParent:GetWidth()
        local uiH = UIParent:GetHeight()
        if type(uiW) == "number" and uiW > 0 then
            viewW = uiW
        end
        if type(uiH) == "number" and uiH > 0 then
            viewH = uiH
        end
    end

    if type(GetPhysicalScreenSize) == "function" then
        local physW, physH = GetPhysicalScreenSize()
        local scale = (ui.frame and ui.frame.GetEffectiveScale and ui.frame:GetEffectiveScale())
            or (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale())
            or 1
        if type(scale) ~= "number" or scale <= 0 then
            scale = 1
        end
        if type(physW) == "number" and physW > 0 then
            local spanW = physW / scale
            viewW = viewW and math.max(viewW, spanW) or spanW
        end
        if type(physH) == "number" and physH > 0 then
            local spanH = physH / scale
            viewH = viewH and math.max(viewH, spanH) or spanH
        end
    end

    if viewW then
        maxW = math.max(minW, math.min(maxW, math.floor(viewW - 16)))
    end
    if viewH then
        maxH = math.max(minH, math.min(maxH, math.floor(viewH - 16)))
    end

    return minW, minH, maxW, maxH
end

function MainWindow.SyncResizeBounds()
    if not ui.frame then
        return
    end
    local minW, minH, maxW, maxH = MainWindow.GetDynamicResizeBounds()
    if ui.frame.SetResizeBounds then
        ui.frame:SetResizeBounds(minW, minH, maxW, maxH)
    end
    local curW = state.expandedWidth or Layout.CHAT_WIDTH
    local curH = state.expandedHeight or Layout.CHAT_HEIGHT
    local clampedW = math.max(minW, math.min(maxW, curW))
    local clampedH = math.max(minH, math.min(maxH, curH))
    if clampedW ~= curW or clampedH ~= curH then
        state.expandedWidth = clampedW
        state.expandedHeight = clampedH
        if state.isCollapsed then
            ui.frame:SetWidth(clampedW)
            state.layoutVersion = (state.layoutVersion or 0) + 1
            if ui.layoutTitleBar then
                ui.layoutTitleBar(clampedW)
            end
        else
            ui.frame:SetSize(clampedW, clampedH)
        end
    end
end

function MainWindow.Init()
    if ui.frame then
        return
    end

    local cfg = Store.GetChatWindowConfig()
    local minW, minH, maxW, maxH = MainWindow.GetDynamicResizeBounds()
    local initW = math.max(minW, math.min(maxW, cfg.width or Layout.CHAT_WIDTH))
    local initH = math.max(minH, math.min(maxH, cfg.height or Layout.CHAT_HEIGHT))
    state.expandedWidth = initW
    state.expandedHeight = initH
    state.inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
    state.activeTab = Store.GetMainActiveTab()
    state.previousTab = state.activeTab

    local frame = Widgets.CreateWowFrame("SquawkerMainFrame", UIParent, Theme.BORDER)
    frame:SetSize(initW, initH)
    frame:SetFrameStrata("MEDIUM")
    frame:SetMovable(true)
    frame:SetResizable(true)
    if frame.SetResizeBounds then
        frame:SetResizeBounds(minW, minH, maxW, maxH)
    end
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetPoint(
        cfg.point or "CENTER",
        UIParent,
        cfg.relativePoint or "CENTER",
        cfg.x or 0,
        cfg.y or 0
    )
    ui.frame = frame

    buildTitleBar(frame)

    -- Invisible UISpecialFrames proxy shown only while Main is open & expanded:
    -- pressing Escape collapses Main downward from any tab; a second Escape opens WoW's Game Menu.
    ui.escProxy = CreateFrame("Frame", "SquawkerMainEscProxy", UIParent)
    ui.escProxy:SetSize(1, 1)
    ui.escProxy:Hide()
    ui.escProxy:SetScript("OnHide", function()
        if state.syncingEscProxy then
            return
        end
        if UIParent and UIParent.IsShown and not UIParent:IsShown() then
            return
        end
        if Widgets.IsContextMenuShown and Widgets.IsContextMenuShown() then
            Widgets.HideContextMenu()
            if C_Timer and C_Timer.After then
                C_Timer.After(0, syncEscProxy)
            else
                syncEscProxy()
            end
            return
        end
        if UI.AnalyticsView and UI.AnalyticsView.IsChannelDropdownShown and UI.AnalyticsView.IsChannelDropdownShown() then
            UI.AnalyticsView.HideChannelDropdown()
            if C_Timer and C_Timer.After then
                C_Timer.After(0, syncEscProxy)
            else
                syncEscProxy()
            end
            return
        end
        if ui.frame and ui.frame:IsShown() and not state.isCollapsed then
            applyCollapsedState(true)
        end
    end)
    Widgets.RegisterEscClosable("SquawkerMainEscProxy")

    -- Shared body container
    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -(Layout.TITLE_HEIGHT + 8))
    body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, 12)
    ui.body = body

    local chatPane = CreateFrame("Frame", nil, body)
    chatPane:SetAllPoints(body)
    ui.panes.chat = chatPane

    local socialPane = CreateFrame("Frame", nil, body)
    socialPane:SetAllPoints(body)
    socialPane:Hide()
    ui.panes.social = socialPane

    local analyticsPane = CreateFrame("Frame", nil, body)
    analyticsPane:SetAllPoints(body)
    analyticsPane:Hide()
    ui.panes.analytics = analyticsPane

    local settingsPane = CreateFrame("Frame", nil, body)
    settingsPane:SetAllPoints(body)
    settingsPane:Hide()
    ui.panes.settings = settingsPane

    -- Create standalone Player Profile card anchored to Main when first opened
    if UI.DetailDrawer and UI.DetailDrawer.Create then
        UI.DetailDrawer.Create(frame, function()
            if UI.AnalyticsView and UI.AnalyticsView.RefreshRows then
                UI.AnalyticsView.RefreshRows()
            end
        end)
        if UI.DetailDrawer.SyncHeight then
            UI.DetailDrawer.SyncHeight(initH)
        end
    end

    -- Mount the views into Main's body container
    if UI.ChatWindow and UI.ChatWindow.Mount then
        UI.ChatWindow.Mount(chatPane, frame)
    end
    if UI.SocialView and UI.SocialView.Mount then
        UI.SocialView.Mount(socialPane, frame)
    end
    if UI.AnalyticsView and UI.AnalyticsView.Mount then
        UI.AnalyticsView.Mount(analyticsPane, frame)
    end
    if UI.SettingsView and UI.SettingsView.Mount then
        UI.SettingsView.Mount(settingsPane)
    end
    if UI.WelcomeView and UI.WelcomeView.Init then
        UI.WelcomeView.Init()
    end

    local function layoutTitleBar(frameW)
        local chatBtn = ui.navButtons.chat
        local socialBtn = ui.navButtons.social
        local analyticsBtn = ui.navButtons.analytics
        if not chatBtn or not socialBtn or not analyticsBtn or not ui.brandText then
            return
        end
        local w = (type(frameW) == "number" and frameW > 0) and frameW or Widgets.GetMeasuredWidth(ui.frame, Layout.CHAT_WIDTH)
        local headerW = w - 8
        local brandW = (ui.brandText.GetStringWidth and ui.brandText:GetStringWidth()) or 62
        if brandW <= 0 then
            brandW = 62
        end
        local leftUsed = 7 + 16 + 6 + math.ceil(brandW)
        local rightUsed = (state.closeBtnShown == false) and 54 or 76
        local leadGap = (headerW < 450) and 6 or 12
        local tabGap = (headerW < 450) and 3 or 4
        local availW = math.max(150, headerW - leftUsed - leadGap - rightUsed - (tabGap * 2))
        local baseTotal = NAV_TAB_WIDTH + 88 + NAV_TAB_WIDTH
        local scale = math.min(1, availW / baseTotal)

        chatBtn:SetWidth(math.max(48, math.floor(NAV_TAB_WIDTH * scale + 0.5)))
        socialBtn:SetWidth(math.max(54, math.floor(88 * scale + 0.5)))
        analyticsBtn:SetWidth(math.max(48, math.floor(NAV_TAB_WIDTH * scale + 0.5)))

        chatBtn:ClearAllPoints()
        chatBtn:SetPoint("LEFT", ui.brandText, "RIGHT", leadGap, 0)
        socialBtn:ClearAllPoints()
        socialBtn:SetPoint("LEFT", chatBtn, "RIGHT", tabGap, 0)
        analyticsBtn:ClearAllPoints()
        analyticsBtn:SetPoint("LEFT", socialBtn, "RIGHT", tabGap, 0)
    end
    ui.layoutTitleBar = layoutTitleBar

    local function applyResizeLayout(w, h)
        if not ui.frame then
            return
        end
        layoutTitleBar(w)
        if state.isCollapsed or state.applyingCollapse then
            return
        end
        state.layoutVersion = (state.layoutVersion or 0) + 1
        if ui.frame:IsShown() then
            local mod = getViewModule(state.activeTab)
            if mod and mod.OnSizeChanged then
                state.tabLayoutVersion[state.activeTab] = state.layoutVersion
                mod.OnSizeChanged(w, h)
            end
        end
        if UI.DetailDrawer and UI.DetailDrawer.IsShown and UI.DetailDrawer.IsShown() then
            if UI.DetailDrawer.SyncHeight then
                UI.DetailDrawer.SyncHeight(h)
            end
            if UI.DetailDrawer.Reposition then
                UI.DetailDrawer.Reposition()
            end
        end
    end

    local function onResizeStart(viaEdge)
        state.isResizing = true
        state.resizingViaEdge = viaEdge and true or false
        if UI.AnalyticsView and UI.AnalyticsView.HideDropdown then
            UI.AnalyticsView.HideDropdown()
        end
    end
    local function onResizeStop()
        state.isResizing = false
        state.resizingViaEdge = false
        state.pendingResizeW = nil
        state.pendingResizeH = nil
        if not ui.frame or state.isCollapsed then
            return
        end
        local w, h = ui.frame:GetSize()
        state.expandedWidth = w
        state.expandedHeight = h
        Store.SaveChatWindowSize(w, h)
        anchorToBottomLeft()
        applyResizeLayout(w, h)
        if UI.DetailDrawer then
            if UI.DetailDrawer.SyncHeight then
                UI.DetailDrawer.SyncHeight(h)
            end
            if UI.DetailDrawer.Reposition then
                UI.DetailDrawer.Reposition()
            end
        end
    end
    ui.onResizeStop = onResizeStop

    -- Bottom-right resize grip + all-edges/corners resize handles
    ui.resizeHandle = Widgets.CreateResizeHandle(frame, function()
        onResizeStart(false)
    end, onResizeStop)
    if Widgets.CreateResizeEdges then
        ui.resizeEdges = Widgets.CreateResizeEdges(frame, function()
            onResizeStart(true)
        end, onResizeStop)
    end

    frame:SetScript("OnSizeChanged", function(_, w, h)
        if state.isCollapsed or state.applyingCollapse then
            return
        end
        state.expandedWidth = w
        state.expandedHeight = h
        if state.isResizing and C_Timer and C_Timer.After then
            state.pendingResizeW = w
            state.pendingResizeH = h
            if not state.resizeTimerPending then
                state.resizeTimerPending = true
                C_Timer.After(RESIZE_THROTTLE_SECONDS, function()
                    state.resizeTimerPending = false
                    local pw, ph = state.pendingResizeW, state.pendingResizeH
                    state.pendingResizeW = nil
                    state.pendingResizeH = nil
                    if pw and ph then
                        applyResizeLayout(pw, ph)
                    end
                end)
            end
            return
        end
        applyResizeLayout(w, h)
    end)

    frame:SetScript("OnShow", function()
        syncFadeUpdater()
        syncChatTabBlink()
        if Store.GetIdleOpacity and Store.GetIdleOpacity() then
            MainWindow.UpdateFade(0, true)
        end
    end)

    frame:SetScript("OnHide", function()
        frame:SetScript("OnUpdate", nil)
        notifyDeactivate(state.activeTab)
        if UIParent and UIParent.IsShown and not UIParent:IsShown() then
            return
        end
        state.combatAutoCollapsed = false
        syncChatTabBlink()
        Store.SetChatWindowShown(false)
        if UI.ChatWindow and UI.ChatWindow.SyncEnterBinding then
            UI.ChatWindow.SyncEnterBinding()
        end
        syncEscProxy()
    end)

    for key, pane in pairs(ui.panes) do
        pane:SetShown(key == state.activeTab)
    end
    updateNavVisuals()

    applyCollapsedState(cfg.collapsed and true or false, true)

    -- Preserve open state if either Chat or legacy Analytics window was shown before upgrade
    local legacyCfg = Store.GetWindowConfig and Store.GetWindowConfig() or nil
    local startShown = (cfg.shown and true or false) or (legacyCfg and legacyCfg.shown and true or false)
    if startShown then
        frame:Show()
        if not state.isCollapsed then
            notifyActivate(state.activeTab)
        end
    else
        frame:Hide()
    end

    MainWindow.ApplyOpacity()
    MainWindow.ApplyLockState()
    MainWindow.SyncCloseButton()
    layoutTitleBar(initW)
    MainWindow.UpdateUnreadBadge()
    if UI.ChatWindow and UI.ChatWindow.SyncEnterBinding then
        UI.ChatWindow.SyncEnterBinding()
    end
    syncEscProxy()
end

function MainWindow.ApplySavedPosition()
    if not ui.frame then
        return
    end
    local cfg = Store.GetChatWindowConfig()
    local w = math.max(Layout.MIN_CHAT_WIDTH, math.min(Layout.MAX_CHAT_WIDTH, cfg.width or Layout.CHAT_WIDTH))
    local h = math.max(Layout.MIN_CHAT_HEIGHT, math.min(Layout.MAX_CHAT_HEIGHT, cfg.height or Layout.CHAT_HEIGHT))
    state.expandedWidth = w
    state.expandedHeight = h
    if not state.isCollapsed then
        ui.frame:SetSize(w, h)
    else
        ui.frame:SetWidth(w)
    end
    if ui.layoutTitleBar then
        ui.layoutTitleBar(w)
    end
    ui.frame:ClearAllPoints()
    ui.frame:SetPoint(
        cfg.point or "CENTER",
        UIParent,
        cfg.relativePoint or "CENTER",
        cfg.x or 0,
        cfg.y or 0
    )
end

function MainWindow.ResetLayout()
    if Store.ResetWindowLayout then
        Store.ResetWindowLayout()
    end
    if ui.frame then
        local wasCollapsed = state.isCollapsed
        state.expandedWidth = Layout.CHAT_WIDTH
        state.expandedHeight = Layout.CHAT_HEIGHT
        applyCollapsedState(false, true)
        MainWindow.ApplyLockState()
        ui.frame:SetSize(Layout.CHAT_WIDTH, Layout.CHAT_HEIGHT)
        ui.frame:ClearAllPoints()
        ui.frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        if wasCollapsed and ui.frame:IsShown() then
            notifyActivate(state.activeTab)
        end
    end
    if UI.DetailDrawer and UI.DetailDrawer.ResetPosition then
        UI.DetailDrawer.ResetPosition(ui.frame)
    end
    if UI.MinimapButton and UI.MinimapButton.ResetPosition then
        UI.MinimapButton.ResetPosition()
    end
end

-- Top-level ns.UI convenience aliases (preserves compatibility across modules & tests)
UI.Init = MainWindow.Init
UI.Show = MainWindow.Show
UI.Hide = MainWindow.Hide
UI.Toggle = MainWindow.Toggle
UI.ToggleCollapse = MainWindow.ToggleCollapse
UI.Refresh = MainWindow.Refresh
UI.ApplyOpacity = MainWindow.ApplyOpacity
UI.UpdateChatUnreadBadge = MainWindow.UpdateUnreadBadge

---@param playerKey string
function UI.OpenPlayerProfile(playerKey)
    if type(playerKey) ~= "string" or playerKey == "" then
        return
    end
    local anchor = (ui.frame and ui.frame:IsShown()) and ui.frame or nil
    if UI.DetailDrawer and UI.DetailDrawer.ShowPlayer then
        UI.DetailDrawer.ShowPlayer(playerKey, nil, "", anchor)
    end
    if MainWindow.IsTabVisible("analytics") and UI.AnalyticsView and UI.AnalyticsView.RefreshRows then
        UI.AnalyticsView.RefreshRows()
    end
end

function UI.ClearSelection()
    if UI.DetailDrawer and UI.DetailDrawer.Hide then
        UI.DetailDrawer.Hide()
    end
    if UI.AnalyticsView and UI.AnalyticsView.RefreshRows then
        UI.AnalyticsView.RefreshRows()
    end
end

function UI.ResetFilters()
    if UI.AnalyticsView and UI.AnalyticsView.ResetFilters then
        UI.AnalyticsView.ResetFilters()
    end
    if UI.DetailDrawer and UI.DetailDrawer.Hide then
        UI.DetailDrawer.Hide()
    end
end
