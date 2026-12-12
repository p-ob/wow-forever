---@type string, SquawkerNS
local _, ns = ...

local Theme = ns.Theme
local Store = ns.Store
local Actions = ns.Actions
local Widgets = ns.Widgets
local ChatUI = ns._ChatUI
local ui = ChatUI.ui
local state = ChatUI.state
local ChatWindow = ns.UI.ChatWindow --[[@as SquawkerChatWindow]]

---@param rightPane Frame
---@param threadHeader Frame
function ChatUI.BuildPartyTabBar(rightPane, threadHeader)
    local partyTabBar = CreateFrame("Frame", nil, rightPane)
    partyTabBar:SetPoint("TOPLEFT", threadHeader, "BOTTOMLEFT", 0, -4)
    partyTabBar:SetPoint("TOPRIGHT", threadHeader, "BOTTOMRIGHT", 0, -4)
    partyTabBar:SetHeight(24)
    partyTabBar:Hide()
    ui.partyTabBar = partyTabBar

    ---@param subTab "chat"|"roster"|"loot"|"stats"|"awards"
    local function selectPartySubTab(subTab)
        state.partySubTab = subTab
        if subTab == "chat" then
            ChatUI.ClearUnreadForActiveView()
            ChatUI.NotifyExternalBadges()
        end
        ChatWindow.Refresh()
    end

    ---@param label string
    ---@param subTab "chat"|"roster"|"loot"|"stats"|"awards"
    ---@return SquawkerTabButton
    local function createPartySubTab(label, subTab)
        return Widgets.CreateTabButton(partyTabBar, label, function()
            selectPartySubTab(subTab)
        end)
    end

    ui.partyChatTab = createPartySubTab("Chat", "chat")
    ui.partyChatTab:SetSize(52, 22)
    ui.partyChatTab:SetPoint("LEFT", partyTabBar, "LEFT", 0, 0)

    ui.partyRosterTab = createPartySubTab("Roster", "roster")
    ui.partyRosterTab:SetSize(80, 22)
    ui.partyRosterTab:SetPoint("LEFT", ui.partyChatTab, "RIGHT", 4, 0)

    ui.partyLootTab = createPartySubTab("Loot", "loot")
    ui.partyLootTab:SetSize(70, 22)
    ui.partyLootTab:SetPoint("LEFT", ui.partyRosterTab, "RIGHT", 4, 0)

    ui.partyStatsTab = createPartySubTab("Stats", "stats")
    ui.partyStatsTab:SetSize(52, 22)
    ui.partyStatsTab:SetPoint("LEFT", ui.partyLootTab, "RIGHT", 4, 0)

    ui.partyAwardsTab = createPartySubTab("Awards", "awards")
    ui.partyAwardsTab:SetSize(60, 22)
    ui.partyAwardsTab:SetPoint("LEFT", ui.partyStatsTab, "RIGHT", 4, 0)

    ui.partyAwardsAnnounceBtn = Widgets.CreateActionButton(partyTabBar, "Announce", function(_, button)
        local kind, val = ChatUI.ParseThreadId(state.activeThreadId)
        local party = (kind == "party") and Store.GetPartyById(val) or nil
        if not party then
            return
        end
        local isArchived = (not party.active) and true or false
        local res = state.lastPartyAwardsResult or (Actions.ComputePartyAwards and Actions.ComputePartyAwards(party))
        if isArchived or button == "RightButton" then
            local lines, err = Actions.BuildPartyAwardsReportLines(party, res)
            if err or #lines == 0 then
                ns.Util.Print(err or "No awards to copy.")
                return
            end
            if ns.UI and ns.UI.CopyDialog then
                ns.UI.CopyDialog.Show(table.concat(lines, "\n"), "Copy Party Awards (Ctrl+C)")
            end
        else
            local sent, err = Actions.ReportPartyAwardsToParty(party, res)
            if not sent and err then
                ns.Util.Print(err)
            end
        end
    end)
    ui.partyAwardsAnnounceBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    ui.partyAwardsAnnounceBtn:SetSize(68, 22)
    ui.partyAwardsAnnounceBtn:SetPoint("RIGHT", partyTabBar, "RIGHT", 0, 0)
    ui.partyAwardsAnnounceBtn:Hide()
    Widgets.AttachTooltip(ui.partyAwardsAnnounceBtn, "Announce Awards", "Left-click: post MVP & top awards to party/raid chat  ·  Right-click: copy recap.")

    ui.partyStatsMetricBtn = Widgets.CreateActionButton(partyTabBar, "Damage", function(_, button)
        if button == "RightButton" and Actions.GetPartyStatMetrics then
            local metrics = Actions.GetPartyStatMetrics()
            local curKey = state.partyStatsMetricKey or "damage"
            local options = {}
            for i = 1, #metrics do
                local m = metrics[i]
                table.insert(options, {
                    value = m.key,
                    label = "|cff" .. m.hex .. m.label .. "|r",
                })
            end
            Widgets.ShowSelectMenu("Combat Metric", options, curKey, function(key)
                state.partyStatsMetricKey = key
                state.expandedPartyStats = {}
                ChatWindow.Refresh()
            end)
        elseif Actions.CyclePartyStatMetric then
            state.partyStatsMetricKey = Actions.CyclePartyStatMetric(state.partyStatsMetricKey)
            state.expandedPartyStats = {}
            ChatWindow.Refresh()
        end
    end)
    ui.partyStatsMetricBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    ui.partyStatsMetricBtn:SetSize(104, 22)
    ui.partyStatsMetricBtn:SetPoint("RIGHT", partyTabBar, "RIGHT", 0, 0)
    ui.partyStatsMetricBtn:Hide()
    Widgets.AttachTooltip(ui.partyStatsMetricBtn, "Combat Stat Metric", "Left-click: cycle metric  ·  Right-click: choose metric directly.")

    ui.partyLootFilterBtn = Widgets.CreateActionButton(partyTabBar, "Uncommon+", function()
        local filters = ChatUI.PARTY_LOOT_FILTERS or {}
        if #filters > 0 then
            state.partyLootFilterIndex = (state.partyLootFilterIndex % #filters) + 1
            ChatWindow.Refresh()
        end
    end)
    ui.partyLootFilterBtn:SetSize(88, 22)
    ui.partyLootFilterBtn:SetPoint("RIGHT", partyTabBar, "RIGHT", 0, 0)
    ui.partyLootFilterBtn:Hide()
    Widgets.AttachTooltip(ui.partyLootFilterBtn, "Loot Quality Filter", "Cycle between Uncommon+ (default), Rare+, and Epic+.")

    ui.partyPullBtn = Widgets.CreateActionButton(partyTabBar, "Pull", function(_, button)
        if button == "RightButton" then
            Widgets.ShowContextMenu("Pull Countdown", {
                { label = "Pull in 5s", onClick = function() Actions.DoPullCountdown(5) end },
                { label = "Pull in 10s", onClick = function() Actions.DoPullCountdown(10) end },
                { label = "Pull in 15s", onClick = function() Actions.DoPullCountdown(15) end },
                { isDivider = true },
                { label = "Cancel Countdown", color = Theme.DANGER, onClick = function() Actions.DoPullCountdown(0) end },
            })
        else
            Actions.DoPullCountdown(10)
        end
    end)
    ui.partyPullBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    ui.partyPullBtn:SetSize(42, 22)
    ui.partyPullBtn:SetPoint("RIGHT", partyTabBar, "RIGHT", 0, 0)
    ui.partyPullBtn:Hide()
    Widgets.AttachTooltip(ui.partyPullBtn, "Pull Timer", "Left-click: 10s countdown  ·  Right-click: 5s / 10s / 15s / Cancel.")

    ui.partyReadyBtn = Widgets.CreateActionButton(partyTabBar, "Ready", function(_, button)
        if button == "RightButton" then
            Widgets.ShowContextMenu("Group Check", {
                { label = "Start Ready Check", onClick = function() Actions.DoReadyCheck() end },
                { label = "Start Role Poll", onClick = function() Actions.DoRolePoll() end },
            }, { anchor = ui.partyReadyBtn })
        else
            Actions.DoReadyCheck()
        end
    end)
    ui.partyReadyBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    ui.partyReadyBtn:SetSize(48, 22)
    ui.partyReadyBtn:SetPoint("RIGHT", ui.partyPullBtn, "LEFT", -4, 0)
    ui.partyReadyBtn:Hide()
    Widgets.AttachTooltip(ui.partyReadyBtn, "Ready Check & Role Poll", "Left-click: start a ready check  ·  Right-click: Ready Check or Role Poll.")

    ui.partyQuestsBtn = Widgets.CreateActionButton(partyTabBar, "Quests", function()
        local quests = Actions.GetShareableQuests and Actions.GetShareableQuests() or {}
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
        if #quests == 0 then
            Widgets.ShowContextMenu("Share Quests", {
                { label = "No shareable quests in your quest log", disabled = true },
                { isDivider = true },
                autoAcceptItem,
            }, { anchor = ui.partyQuestsBtn })
            return
        end
        local onMapCount = 0
        for i = 1, #quests do
            if quests[i].isOnMap then
                onMapCount = onMapCount + 1
            end
        end
        ---@type SquawkerContextMenuItem[]
        local items = {
            {
                label = "Share All Shareable Quests (" .. #quests .. ")",
                color = Theme.GOLD_HIGHLIGHT,
                onClick = function()
                    if Actions.ShareAllQuestsWithParty then
                        Actions.ShareAllQuestsWithParty(false)
                    end
                end,
            },
        }
        if onMapCount > 0 and onMapCount < #quests then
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
        for i = 1, math.min(#quests, 15) do
            local q = quests[i]
            table.insert(items, {
                label = q.title .. (q.isOnMap and "  |cff7c8798(Here)|r" or ""),
                onClick = function()
                    if Actions.ShareQuestWithParty then
                        Actions.ShareQuestWithParty(q.questID, q.title)
                    end
                end,
            })
        end
        table.insert(items, { isDivider = true })
        table.insert(items, autoAcceptItem)
        Widgets.ShowContextMenu("Share Quests", items, { anchor = ui.partyQuestsBtn })
    end)
    ui.partyQuestsBtn:SetSize(52, 22)
    ui.partyQuestsBtn:SetPoint("RIGHT", ui.partyReadyBtn, "LEFT", -4, 0)
    ui.partyQuestsBtn:Hide()
    Widgets.AttachTooltip(ui.partyQuestsBtn, "Share Quests", "Share all shareable quests or pick an individual quest to share with your group.")

    -- Compact dropdown tab selector used only when narrow width + right-side action buttons cannot fit all 5 tabs
    ui.partyCompactTabBtn = Widgets.CreateActionButton(partyTabBar, "Chat", function()
        local activeMembers = state._partyTabMemberCount or 0
        local lootCount = state._partyTabLootCount or 0
        local curSub = state.partySubTab or "chat"
        local opts = {
            { value = "chat", label = "Chat" },
            { value = "roster", label = activeMembers > 0 and ("Roster (" .. activeMembers .. ")") or "Roster" },
            { value = "loot", label = lootCount > 0 and ("Loot (" .. lootCount .. ")") or "Loot" },
            { value = "stats", label = "Stats" },
            { value = "awards", label = "Awards" },
        }
        Widgets.ShowSelectMenu("Party View", opts, curSub, function(val)
            selectPartySubTab(val)
        end, { anchor = ui.partyCompactTabBtn })
    end)
    ui.partyCompactTabBtn:SetSize(78, 22)
    ui.partyCompactTabBtn:SetPoint("LEFT", partyTabBar, "LEFT", 0, 0)
    Widgets.AttachDropdownChevron(ui.partyCompactTabBtn)
    ui.partyCompactTabBtn:Hide()
    Widgets.AttachTooltip(ui.partyCompactTabBtn, "Party View", "Switch between Party Chat, Roster, Loot, Stats, and Awards.")

    partyTabBar:SetScript("OnSizeChanged", function()
        if ChatUI.LayoutPartyTabBar then
            ChatUI.LayoutPartyTabBar()
        end
    end)
end

---Updates the party Chat tab label and blink for unread party messages received while on another sub-tab.
---@param isChatSub boolean
local function syncPartyChatTab(isChatSub)
    local tab = ui.partyChatTab
    if not tab then
        return
    end
    local unread = (not isChatSub and state.activeThreadId) and Store.GetUnread(state.activeThreadId) or 0
    local label = "Chat"
    if unread > 0 and (tab:GetWidth() or 0) >= 50 then
        label = "Chat " .. (unread > 9 and "9+" or tostring(unread))
    end
    Widgets.SetTabActive(tab, isChatSub, label)

    if not tab._unreadGlow then
        local glow = tab:CreateTexture(nil, "OVERLAY")
        glow:SetAllPoints(tab)
        glow:SetColorTexture(1.00, 0.78, 0.18, 0.55)
        glow:Hide()
        tab._unreadGlow = glow
    end
    local blinking = unread > 0
    if blinking == (tab._unreadBlinking or false) then
        return
    end
    tab._unreadBlinking = blinking
    if blinking then
        local elapsed = 0
        tab._unreadGlow:Show()
        tab:SetScript("OnUpdate", function(_, dt)
            elapsed = elapsed + (dt or 0)
            tab._unreadGlow:SetAlpha(0.10 + (0.50 * (0.5 + 0.5 * math.sin(elapsed * 4.5))))
        end)
    else
        tab:SetScript("OnUpdate", nil)
        tab._unreadGlow:Hide()
    end
end

local BASE_TAB_WIDTHS = { 52, 80, 70, 52, 60 }
local BASE_TAB_SUM = 52 + 80 + 70 + 52 + 60

---Responsively sizes the 5 party sub-tabs so they never overlap right-side action buttons at narrow widths.
function ChatUI.LayoutPartyTabBar()
    if not ui.partyTabBar or not ui.partyChatTab then
        return
    end
    local barW = ui.partyTabBar:GetWidth() or 0
    if barW <= 0 then
        return
    end

    local isStatsSub = (state.partySubTab == "stats")
    if ui.partyStatsMetricBtn and isStatsSub then
        local metricW = (barW < 430) and 86 or 104
        ui.partyStatsMetricBtn:SetWidth(metricW)
    end

    local rightW = 0
    local rightButtons = {
        ui.partyAwardsAnnounceBtn,
        ui.partyStatsMetricBtn,
        ui.partyLootFilterBtn,
        ui.partyPullBtn,
        ui.partyReadyBtn,
        ui.partyQuestsBtn,
    }
    local shownRight = 0
    for i = 1, #rightButtons do
        local btn = rightButtons[i]
        if btn and btn:IsShown() then
            rightW = rightW + (btn:GetWidth() or 0)
            shownRight = shownRight + 1
        end
    end
    if shownRight > 1 then
        rightW = rightW + (shownRight - 1) * 4
    end

    local tabs = {
        ui.partyChatTab,
        ui.partyRosterTab,
        ui.partyLootTab,
        ui.partyStatsTab,
        ui.partyAwardsTab,
    }

    local MIN_EXPANDED_TABS_WIDTH = 168
    local availW = math.max(1, barW - rightW - (rightW > 0 and 6 or 0))
    local subTab = state.partySubTab or "chat"
    local activeMembers = state._partyTabMemberCount or 0
    local lootCount = state._partyTabLootCount or 0

    if availW < MIN_EXPANDED_TABS_WIDTH and ui.partyCompactTabBtn then
        for i = 1, #tabs do
            if tabs[i] then
                tabs[i]:Hide()
            end
        end
        local compactW = math.min(110, availW)
        ui.partyCompactTabBtn:SetWidth(compactW)
        local compactLabels = {
            chat = "Chat",
            roster = (activeMembers > 0 and compactW >= 88) and ("Roster (" .. activeMembers .. ")") or "Roster",
            loot = (lootCount > 0 and compactW >= 78) and ("Loot (" .. lootCount .. ")") or "Loot",
            stats = "Stats",
            awards = "Awards",
        }
        if ui.partyCompactTabBtn._label then
            ui.partyCompactTabBtn._label:SetText(compactLabels[subTab] or "Chat")
        end
        ui.partyCompactTabBtn:Show()
        syncPartyChatTab(subTab == "chat")
        return
    end

    if ui.partyCompactTabBtn then
        ui.partyCompactTabBtn:Hide()
    end

    local gap = (availW >= (BASE_TAB_SUM + 16)) and 4 or 2
    local usableW = math.max(#tabs * 32, availW - (gap * (#tabs - 1)))
    local scale = math.min(1, usableW / BASE_TAB_SUM)
    local usedW = 0

    for i = 1, #tabs do
        local tab = tabs[i]
        if tab then
            tab:Show()
            local remainingBudget = math.max(1, usableW - usedW - ((#tabs - i) * 32))
            local w = math.min(remainingBudget, math.max(32, math.floor((BASE_TAB_WIDTHS[i] * scale) + 0.5)))
            usedW = usedW + w
            tab:SetWidth(w)
            tab:ClearAllPoints()
            if i == 1 then
                tab:SetPoint("LEFT", ui.partyTabBar, "LEFT", 0, 0)
            else
                tab:SetPoint("LEFT", tabs[i - 1], "RIGHT", gap, 0)
            end
        end
    end

    -- Hide "(N)" count suffixes when Roster/Loot tabs are compressed so labels stay legible
    local rosterW = ui.partyRosterTab and (ui.partyRosterTab:GetWidth() or 80) or 80
    local lootW = ui.partyLootTab and (ui.partyLootTab:GetWidth() or 70) or 70
    local rosterLabel = (activeMembers > 0 and rosterW >= 68) and ("Roster (" .. activeMembers .. ")") or "Roster"
    local lootLabel = (lootCount > 0 and lootW >= 58) and ("Loot (" .. lootCount .. ")") or "Loot"
    syncPartyChatTab(subTab == "chat")
    Widgets.SetTabActive(ui.partyRosterTab, subTab == "roster", rosterLabel)
    Widgets.SetTabActive(ui.partyLootTab, subTab == "loot", lootLabel)
end

---@param isParty boolean
---@param activeParty? SquawkerPartyThread
---@param isLiveParty boolean
---@param canManageParty boolean
function ChatUI.UpdatePartyTabBar(isParty, activeParty, isLiveParty, canManageParty)
    if not ui.partyTabBar then
        return
    end
    ui.partyTabBar:SetShown(isParty)
    if not isParty or not activeParty then
        return
    end

    local subTab = state.partySubTab or "chat"
    local isChatSub = (subTab == "chat")
    local isRosterSub = (subTab == "roster")
    local isLootSub = (subTab == "loot")
    local isStatsSub = (subTab == "stats")
    local isAwardsSub = (subTab == "awards")

    local activeMembers = 0
    for _, m in pairs(activeParty.members or {}) do
        if not (activeParty.active and m.left) then
            activeMembers = activeMembers + 1
        end
    end
    local filters = ChatUI.PARTY_LOOT_FILTERS or {}
    local filter = filters[state.partyLootFilterIndex] or filters[1]
    local lootCount = (filter and Store.GetPartyLoot) and #Store.GetPartyLoot(activeParty.id, filter.minQ) or 0
    state._partyTabMemberCount = activeMembers
    state._partyTabLootCount = lootCount

    syncPartyChatTab(isChatSub)
    Widgets.SetTabActive(ui.partyRosterTab, isRosterSub, activeMembers > 0 and ("Roster (" .. activeMembers .. ")") or "Roster")
    Widgets.SetTabActive(ui.partyLootTab, isLootSub, lootCount > 0 and ("Loot (" .. lootCount .. ")") or "Loot")
    Widgets.SetTabActive(ui.partyStatsTab, isStatsSub, "Stats")
    Widgets.SetTabActive(ui.partyAwardsTab, isAwardsSub, "Awards")

    if ui.partyAwardsAnnounceBtn then
        ui.partyAwardsAnnounceBtn:SetShown(isAwardsSub)
        if isAwardsSub and ui.partyAwardsAnnounceBtn._label then
            ui.partyAwardsAnnounceBtn._label:SetText(isLiveParty and "|cffffd100Announce|r" or "Copy")
        end
    end
    if ui.partyLootFilterBtn then
        ui.partyLootFilterBtn:SetShown(isLootSub)
        if filter and ui.partyLootFilterBtn._label then
            ui.partyLootFilterBtn._label:SetText("|cff" .. filter.hex .. filter.label .. "|r")
        end
    end
    if ui.partyStatsMetricBtn then
        ui.partyStatsMetricBtn:SetShown(isStatsSub)
        if isStatsSub and Actions.GetPartyStatMetric and ui.partyStatsMetricBtn._label then
            local metric = Actions.GetPartyStatMetric(state.partyStatsMetricKey)
            ui.partyStatsMetricBtn._label:SetText("|cff" .. metric.hex .. metric.label .. "|r")
        end
    end
    local showGroupActions = (not isLootSub) and (not isStatsSub) and (not isAwardsSub)
    if ui.partyReadyBtn then
        ui.partyReadyBtn:SetShown(showGroupActions and canManageParty)
    end
    if ui.partyPullBtn then
        ui.partyPullBtn:SetShown(showGroupActions and canManageParty)
    end
    if ui.partyQuestsBtn then
        local showQuests = showGroupActions and isLiveParty
        ui.partyQuestsBtn:SetShown(showQuests)
        if showQuests then
            ui.partyQuestsBtn:ClearAllPoints()
            if canManageParty and ui.partyReadyBtn then
                ui.partyQuestsBtn:SetPoint("RIGHT", ui.partyReadyBtn, "LEFT", -4, 0)
            else
                ui.partyQuestsBtn:SetPoint("RIGHT", ui.partyTabBar, "RIGHT", 0, 0)
            end
        end
    end

    if ChatUI.LayoutPartyTabBar then
        ChatUI.LayoutPartyTabBar()
    end
end
