---@type string, YapperNS
local _, ns = ...

local Theme = ns.Theme
local Store = ns.Store
local Actions = ns.Actions
local Widgets = ns.Widgets
local ChatUI = ns._ChatUI
local ui = ChatUI.ui
local state = ChatUI.state
local ChatWindow = ns.UI.ChatWindow

---@param rightPane Frame
---@param threadHeader Frame
function ChatUI.BuildPartyTabBar(rightPane, threadHeader)
    local partyTabBar = CreateFrame("Frame", nil, rightPane)
    partyTabBar:SetPoint("TOPLEFT", threadHeader, "BOTTOMLEFT", 0, -4)
    partyTabBar:SetPoint("TOPRIGHT", threadHeader, "BOTTOMRIGHT", 0, -4)
    partyTabBar:SetHeight(24)
    partyTabBar:Hide()
    ui.partyTabBar = partyTabBar

    ---@param label string
    ---@param subTab "chat"|"roster"|"loot"|"stats"
    ---@return YapperTabButton
    local function createPartySubTab(label, subTab)
        return Widgets.CreateTabButton(partyTabBar, label, function()
            state.partySubTab = subTab
            ChatWindow.Refresh()
        end)
    end

    ui.partyChatTab = createPartySubTab("Chat", "chat")
    ui.partyChatTab:SetSize(58, 22)
    ui.partyChatTab:SetPoint("LEFT", partyTabBar, "LEFT", 0, 0)

    ui.partyRosterTab = createPartySubTab("Roster", "roster")
    ui.partyRosterTab:SetSize(84, 22)
    ui.partyRosterTab:SetPoint("LEFT", ui.partyChatTab, "RIGHT", 4, 0)

    ui.partyLootTab = createPartySubTab("Loot", "loot")
    ui.partyLootTab:SetSize(74, 22)
    ui.partyLootTab:SetPoint("LEFT", ui.partyRosterTab, "RIGHT", 4, 0)

    ui.partyStatsTab = createPartySubTab("Stats", "stats")
    ui.partyStatsTab:SetSize(56, 22)
    ui.partyStatsTab:SetPoint("LEFT", ui.partyLootTab, "RIGHT", 4, 0)

    ui.partyStatsMetricBtn = Widgets.CreateActionButton(partyTabBar, "Damage", function() end)
    ui.partyStatsMetricBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    ui.partyStatsMetricBtn:SetScript("OnClick", function(_, button)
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
    Widgets.AttachTooltip(ui.partyLootFilterBtn, "Loot Quality Filter", "Cycle between Uncommon+ (default), Rare+, and All Loot.")

    ui.partyPullBtn = Widgets.CreateActionButton(partyTabBar, "Pull", function() end)
    ui.partyPullBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    ui.partyPullBtn:SetScript("OnClick", function(_, button)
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
    ui.partyPullBtn:SetSize(42, 22)
    ui.partyPullBtn:SetPoint("RIGHT", partyTabBar, "RIGHT", 0, 0)
    ui.partyPullBtn:Hide()
    Widgets.AttachTooltip(ui.partyPullBtn, "Pull Timer", "Left-click: 10s countdown  ·  Right-click: 5s / 10s / 15s / Cancel.")

    ui.partyReadyBtn = Widgets.CreateActionButton(partyTabBar, "Ready", function()
        Actions.DoReadyCheck()
    end)
    ui.partyReadyBtn:SetSize(48, 22)
    ui.partyReadyBtn:SetPoint("RIGHT", ui.partyPullBtn, "LEFT", -4, 0)
    ui.partyReadyBtn:Hide()
    Widgets.AttachTooltip(ui.partyReadyBtn, "Ready Check", "Start a group ready check and display live responses on Roster cards.")

    ui.partyQuestsBtn = Widgets.CreateActionButton(partyTabBar, "Quests", function()
        local quests = Actions.GetShareableQuests and Actions.GetShareableQuests() or {}
        if #quests == 0 then
            Widgets.ShowContextMenu("Share Quests", {
                { label = "No shareable quests in your quest log", disabled = true },
            }, { anchor = ui.partyQuestsBtn })
            return
        end
        local onMapCount = 0
        for i = 1, #quests do
            if quests[i].isOnMap then
                onMapCount = onMapCount + 1
            end
        end
        ---@type YapperContextMenuItem[]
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
        Widgets.ShowContextMenu("Share Quests", items, { anchor = ui.partyQuestsBtn })
    end)
    ui.partyQuestsBtn:SetSize(52, 22)
    ui.partyQuestsBtn:SetPoint("RIGHT", ui.partyReadyBtn, "LEFT", -4, 0)
    ui.partyQuestsBtn:Hide()
    Widgets.AttachTooltip(ui.partyQuestsBtn, "Share Quests", "Share all shareable quests or pick an individual quest to share with your group.")
end

---@param isParty boolean
---@param activeParty? YapperPartyThread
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

    local activeMembers = 0
    for _, m in pairs(activeParty.members or {}) do
        if not (activeParty.active and m.left) then
            activeMembers = activeMembers + 1
        end
    end
    local filters = ChatUI.PARTY_LOOT_FILTERS or {}
    local filter = filters[state.partyLootFilterIndex] or filters[1]
    local lootCount = (filter and Store.GetPartyLoot) and #Store.GetPartyLoot(activeParty.id, filter.minQ) or 0

    Widgets.SetTabActive(ui.partyChatTab, isChatSub, "Chat")
    Widgets.SetTabActive(ui.partyRosterTab, isRosterSub, activeMembers > 0 and ("Roster (" .. activeMembers .. ")") or "Roster")
    Widgets.SetTabActive(ui.partyLootTab, isLootSub, lootCount > 0 and ("Loot (" .. lootCount .. ")") or "Loot")
    Widgets.SetTabActive(ui.partyStatsTab, isStatsSub, "Stats")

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
    if ui.partyReadyBtn then
        ui.partyReadyBtn:SetShown((not isLootSub) and (not isStatsSub) and canManageParty)
    end
    if ui.partyPullBtn then
        ui.partyPullBtn:SetShown((not isLootSub) and (not isStatsSub) and canManageParty)
    end
    if ui.partyQuestsBtn then
        local showQuests = (not isLootSub) and (not isStatsSub) and isLiveParty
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
end
