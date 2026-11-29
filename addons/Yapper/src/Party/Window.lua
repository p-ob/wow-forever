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
---@class YapperPartyWindow
local PartyWindow = {}
ns.UI.PartyWindow = PartyWindow

local DEFAULT_WIDTH = 690
local DEFAULT_HEIGHT = 480
local MIN_WIDTH = 560
local MIN_HEIGHT = 380
local MAX_WIDTH = 980
local MAX_HEIGHT = 760
local ROSTER_WIDTH = 228

local QUALITY_FILTERS = {
    { minQ = 2, label = "Uncommon+", hex = "1eff00" },
    { minQ = 3, label = "Rare+", hex = "0070dd" },
    { minQ = 0, label = "All Loot", hex = "e8dcc4" },
}

local LOOT_THRESHOLDS = {
    { id = 2, label = "Uncommon+", color = { 0.12, 1.00, 0.00, 1.0 } },
    { id = 3, label = "Rare+", color = { 0.00, 0.44, 0.87, 1.0 } },
    { id = 4, label = "Epic+", color = { 0.64, 0.21, 0.93, 1.0 } },
    { id = 5, label = "Legendary", color = { 1.00, 0.50, 0.00, 1.0 } },
}

---@type table<string, any>
local ui = {}

local state = {
    partyId = nil,
    activeTab = "chat", -- "chat" | "loot"
    groupSendMode = "GROUP", -- "GROUP" | "RAID_WARNING" (live raid compose toggle)
    lootFilterIndex = 1, -- defaults to Uncommon+
    expandedLoot = {},
    chatSearchQuery = "",
    pinnedToBottom = true,
    rosterPool = {},
    chatPool = {},
    lootPool = {},
    rosterContentHeight = 1,
    chatContentHeight = 1,
    lootContentHeight = 1,
    composeHistory = Widgets.CreateComposeHistory(25),
    confirmLeave = false,
    confirmLeaveToken = 0,
    confirmReset = false,
    confirmResetToken = 0,
}

---@diagnostic disable-next-line: missing-fields
local PartyUI = {
    ui = ui,
    state = state,
    ROSTER_WIDTH = ROSTER_WIDTH,
    QUALITY_FILTERS = QUALITY_FILTERS,
} --[[@as YapperPartyInternal]]
ns._PartyUI = PartyUI

---@return YapperPartyThread?
function PartyUI.ResolveActiveParty()
    if state.partyId then
        local byId = Store.GetPartyById(state.partyId)
        if byId then
            return byId
        end
        state.partyId = nil
    end
    local live = Store.GetActiveParty()
    if live then
        state.partyId = live.id
        return live
    end
    local archived = Store.GetArchivedParties()
    if #archived > 0 then
        state.partyId = archived[1].id
        return archived[1]
    end
    return nil
end

local function updateTabVisuals(party)
    local isChat = (state.activeTab == "chat")
    local msgCount = (party and party.messages and #party.messages) or 0
    local filter = QUALITY_FILTERS[state.lootFilterIndex] or QUALITY_FILTERS[1]
    local lootCount = party and #Store.GetPartyLoot(party.id, filter.minQ) or 0

    ui.chatTab._label:SetText(msgCount > 0 and ("Chat (" .. msgCount .. ")") or "Chat")
    ui.lootTab._label:SetText(lootCount > 0 and ("Loot (" .. lootCount .. ")") or "Loot")

    Widgets.SetColor(ui.chatTab._bg, isChat and Theme.TAB_ACTIVE or Theme.TAB_IDLE)
    ui.chatTab._accent:SetShown(isChat)
    ui.chatTab._label:SetTextColor(isChat and 1 or 0.74, isChat and 0.94 or 0.70, isChat and 0.78 or 0.60)

    Widgets.SetColor(ui.lootTab._bg, (not isChat) and Theme.TAB_ACTIVE or Theme.TAB_IDLE)
    ui.lootTab._accent:SetShown(not isChat)
    ui.lootTab._label:SetTextColor((not isChat) and 1 or 0.74, (not isChat) and 0.94 or 0.70, (not isChat) and 0.78 or 0.60)

    ui.chatSearchBox:SetShown(isChat)
    ui.lootFilterBtn:SetShown(not isChat)
    if ui.lootFilterBtn._label then
        ui.lootFilterBtn._label:SetText("|cff" .. filter.hex .. filter.label .. "|r")
    end

    ui.chatPane:SetShown(isChat)
    ui.lootPane:SetShown(not isChat)
end

---@param party YapperPartyThread?
local function updateHeaderAndLeaderBar(party)
    local isLive = (party and party.active) and true or false
    local isLeader = isLive and Actions.IsSelfGroupLeader()
    local canManage = isLive and Actions.CanManageGroup()

    if not party then
        ui.statusTitle:SetText("|cff8c96a6No Active Party|r")
        ui.statusSub:SetText("|cff6e6658Join a party or open a Past Party from Yapper - Chat.|r")
    else
        local groupType = party.isRaid and "Raid" or "Party"
        local activeCount = 0
        for _, m in pairs(party.members or {}) do
            if not (party.active and m.left) then
                activeCount = activeCount + 1
            end
        end
        if isLive then
            local methodId, methodLabel, _, threshLabel, threshHex, mlName = Actions.GetPartyLootSettings()
            ui.statusTitle:SetText(string.format("|cff40ff40[LIVE]|r %s  ·  |cffffd100%s|r  |cff8c96a6(%d)|r", groupType, party.title or groupType, activeCount))
            local methodColor = (methodId == 2 and "ff4d4d") or (methodId == 0 and "ffb84d") or "f2e6cc"
            local mlSuffix = (methodId == 2 and mlName) and (" · " .. mlName) or ""
            ui.statusSub:SetText(string.format("|cff9aa4b4Loot:|r |cff%s%s%s|r  |cff5e6775(|r|cff%s%s|r|cff5e6775)|r", methodColor, methodLabel, mlSuffix, threshHex, threshLabel))
        else
            local ts = Util.FormatMessageTimestamp(party.endedAt or party.startedAt)
            ui.statusTitle:SetText(string.format("|cff9aa4b4Archived %s|r  ·  |cfff2e6cc%s|r  |cff7c8798(%s)|r", groupType, party.title or groupType, ts))
            local lootCount = (party.loot and #party.loot) or 0
            ui.statusSub:SetText(string.format("|cff8c96a6%d members  ·  %d msgs  ·  %d drops recorded|r", activeCount, #(party.messages or {}), lootCount))
        end
    end

    ui.readyBtn:SetShown(canManage)
    ui.pullBtn:SetShown(canManage)
    ui.leaveBtn:SetShown(isLive)
    if ui.leaveBtn._label then
        ui.leaveBtn._label:SetText(state.confirmLeave and "|cffff5555Confirm?|r" or "Leave")
    end

    local showVoice = isLive and Actions.IsVoiceAvailable and Actions.IsVoiceAvailable()
    local inVoice = showVoice and Actions.IsInPartyVoice and Actions.IsInPartyVoice() or false
    local voicePending = showVoice and (not inVoice) and Actions.IsVoiceJoinPending and Actions.IsVoiceJoinPending() or false
    local voiceMuted = inVoice and Actions.IsVoiceMuted and Actions.IsVoiceMuted() or false
    local voiceDeaf = inVoice and Actions.IsVoiceDeafened and Actions.IsVoiceDeafened() or false

    local anchorRight = canManage and ui.readyBtn or ui.leaveBtn
    if ui.voiceBtn then
        ui.voiceBtn:SetShown(showVoice and true or false)
        ui.voiceMuteBtn:SetShown(inVoice)
        ui.voiceDeafBtn:SetShown(inVoice)
        if showVoice then
            ui.voiceBtn:ClearAllPoints()
            ui.voiceBtn:SetPoint("RIGHT", anchorRight, "LEFT", -4, 0)
            if ui.voiceBtn._label then
                if inVoice then
                    ui.voiceBtn._label:SetText("|cff40ff40Voice|r")
                elseif voicePending then
                    ui.voiceBtn._label:SetText("|cffffd100...|r")
                else
                    ui.voiceBtn._label:SetText("Voice")
                end
            end
            anchorRight = ui.voiceBtn
            if inVoice then
                ui.voiceMuteBtn:ClearAllPoints()
                ui.voiceMuteBtn:SetPoint("RIGHT", ui.voiceBtn, "LEFT", -4, 0)
                if ui.voiceMuteBtn._label then
                    ui.voiceMuteBtn._label:SetText(voiceMuted and "|cffff5555Muted|r" or "Mute")
                end
                ui.voiceDeafBtn:ClearAllPoints()
                ui.voiceDeafBtn:SetPoint("RIGHT", ui.voiceMuteBtn, "LEFT", -4, 0)
                if ui.voiceDeafBtn._label then
                    ui.voiceDeafBtn._label:SetText(voiceDeaf and "|cffff5555Deaf|r" or "Deaf")
                end
                anchorRight = ui.voiceDeafBtn
            end
        end
    end

    ui.statusTitle:ClearAllPoints()
    ui.statusTitle:SetPoint("TOPLEFT", ui.topBar, "TOPLEFT", 10, -6)
    ui.statusSub:ClearAllPoints()
    ui.statusSub:SetPoint("BOTTOMLEFT", ui.topBar, "BOTTOMLEFT", 10, 6)
    if isLive and anchorRight then
        ui.statusTitle:SetPoint("RIGHT", anchorRight, "LEFT", -8, 0)
        ui.statusSub:SetPoint("RIGHT", anchorRight, "LEFT", -8, 0)
    else
        ui.statusTitle:SetPoint("RIGHT", ui.topBar, "RIGHT", -10, 0)
        ui.statusSub:SetPoint("RIGHT", ui.topBar, "RIGHT", -10, 0)
    end

    ui.leaderBar:SetShown(isLeader)
    if isLeader then
        local _, methodLabel, _, threshLabel, threshHex = Actions.GetPartyLootSettings()
        if ui.lootMethodBtn._label then
            ui.lootMethodBtn._label:SetText(methodLabel .. " v")
        end
        if ui.lootThreshBtn._label then
            ui.lootThreshBtn._label:SetText("|cff" .. threshHex .. threshLabel .. "|r v")
        end
        if ui.convertBtn._label then
            ui.convertBtn._label:SetText((party and party.isRaid) and "To Party" or "To Raid")
        end
        if ui.resetInstBtn._label then
            ui.resetInstBtn._label:SetText(state.confirmReset and "|cffff5555Confirm?|r" or "Reset Inst")
        end
        ui.body:ClearAllPoints()
        ui.body:SetPoint("TOPLEFT", ui.leaderBar, "BOTTOMLEFT", 0, -6)
        ui.body:SetPoint("BOTTOMRIGHT", ui.frame, "BOTTOMRIGHT", -10, 12)
    else
        ui.body:ClearAllPoints()
        ui.body:SetPoint("TOPLEFT", ui.topBar, "BOTTOMLEFT", 0, -6)
        ui.body:SetPoint("BOTTOMRIGHT", ui.frame, "BOTTOMRIGHT", -10, 12)
    end
end

function PartyWindow.ApplyOpacity()
    if ui.frame then
        ui.frame:SetAlpha(Store.GetWindowOpacity())
    end
end

function PartyWindow.Refresh()
    if not ui.frame or not ui.frame:IsShown() then
        return
    end
    local party = PartyUI.ResolveActiveParty()
    updateHeaderAndLeaderBar(party)
    updateTabVisuals(party)
    PartyUI.RenderRoster(party)
    if state.activeTab == "chat" then
        PartyUI.RenderChatTab(party)
    else
        PartyUI.RenderLootTab(party)
    end
end

---@param partyId? string
---@param initialTab? "chat"|"loot"
function PartyWindow.Open(partyId, initialTab)
    if not ui.frame then
        PartyWindow.Init()
    end
    if not ui.frame then
        return
    end
    if type(partyId) == "string" and partyId ~= "" then
        state.partyId = partyId
    else
        local live = Store.GetActiveParty()
        if live then
            state.partyId = live.id
        end
    end
    if initialTab == "chat" or initialTab == "loot" then
        state.activeTab = initialTab
    end
    state.pinnedToBottom = true
    state.confirmLeave = false
    state.confirmReset = false
    ui.frame:Show()
    PartyWindow.Refresh()
end

function PartyWindow.Hide()
    if ui.frame then
        Widgets.HideContextMenu()
        if ui.composeInput then
            ui.composeInput:ClearFocus()
        end
        if ui.inviteInput then
            ui.inviteInput:ClearFocus()
        end
        ui.frame:Hide()
    end
end

function PartyWindow.Toggle()
    if ui.frame and ui.frame:IsShown() then
        PartyWindow.Hide()
    else
        PartyWindow.Open()
    end
end

local function buildTitleBar(frame)
    local titleBar = Widgets.CreateHeaderBar(frame, Layout.TITLE_HEIGHT)
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    titleBar:SetScript("OnDragStart", function()
        frame:StartMoving()
    end)
    titleBar:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
    end)

    local icon = titleBar:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", titleBar, "LEFT", 7, 0)
    icon:SetTexture(Config.ICON_PATH)

    local titleText = titleBar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleText:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    titleText:SetText("Yapper - Party")
    titleText:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])

    local closeBtn = Widgets.CreateCloseButton(titleBar, function()
        PartyWindow.Hide()
    end)
    closeBtn:SetPoint("RIGHT", titleBar, "RIGHT", -4, 0)

    local chatBtn = Widgets.CreateActionButton(titleBar, "Chat", function()
        if ns.UI and ns.UI.ChatWindow then
            ns.UI.ChatWindow.Show()
        end
    end)
    chatBtn:SetSize(46, 19)
    chatBtn:SetPoint("RIGHT", closeBtn, "LEFT", -4, 0)
    Widgets.AttachTooltip(chatBtn, "Yapper - Chat", "Open the full Yapper - Chat window.")
end

local function buildTopAndLeaderBars(frame)
    local topBar = CreateFrame("Frame", nil, frame)
    topBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -(Layout.TITLE_HEIGHT + 8))
    topBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10, -(Layout.TITLE_HEIGHT + 8))
    topBar:SetHeight(42)
    Widgets.StylePanel(topBar, Theme.HEADER_BG, Theme.BORDER_SUBTLE)
    ui.topBar = topBar

    ui.leaveBtn = Widgets.CreateActionButton(topBar, "Leave", function()
        if not state.confirmLeave then
            state.confirmLeave = true
            state.confirmLeaveToken = state.confirmLeaveToken + 1
            local token = state.confirmLeaveToken
            PartyWindow.Refresh()
            if C_Timer and C_Timer.After then
                C_Timer.After(4, function()
                    if state.confirmLeave and state.confirmLeaveToken == token then
                        state.confirmLeave = false
                        PartyWindow.Refresh()
                    end
                end)
            end
            return
        end
        state.confirmLeave = false
        Actions.LeaveGroup()
    end)
    ui.leaveBtn:SetSize(64, 22)
    ui.leaveBtn:SetPoint("RIGHT", topBar, "RIGHT", -8, 0)
    Widgets.AttachTooltip(ui.leaveBtn, "Leave Party", "Click twice to leave your current group.")

    ui.pullBtn = Widgets.CreateActionButton(topBar, "Pull 10s", function()
        Actions.DoPullCountdown(10)
    end)
    ui.pullBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    ui.pullBtn:SetScript("OnClick", function(_, button)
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
    ui.pullBtn:SetSize(62, 22)
    ui.pullBtn:SetPoint("RIGHT", ui.leaveBtn, "LEFT", -4, 0)
    Widgets.AttachTooltip(ui.pullBtn, "Pull Timer", "Left-click: 10s countdown  ·  Right-click: 5s / 10s / 15s / Cancel.")

    ui.readyBtn = Widgets.CreateActionButton(topBar, "Ready", function()
        Actions.DoReadyCheck()
    end)
    ui.readyBtn:SetSize(54, 22)
    ui.readyBtn:SetPoint("RIGHT", ui.pullBtn, "LEFT", -4, 0)
    Widgets.AttachTooltip(ui.readyBtn, "Ready Check", "Start a group ready check and display live responses on member cards.")

    ui.voiceBtn = Widgets.CreateActionButton(topBar, "Voice", function()
        if Actions.TogglePartyVoice then
            Actions.TogglePartyVoice()
        end
    end)
    ui.voiceBtn:SetSize(48, 22)
    ui.voiceBtn:SetPoint("RIGHT", ui.readyBtn, "LEFT", -4, 0)
    ui.voiceBtn:Hide()
    Widgets.AttachTooltip(ui.voiceBtn, function()
        if Actions.IsInPartyVoice and Actions.IsInPartyVoice() then
            return "Party Voice (Connected)"
        end
        return "Join Party Voice"
    end, function()
        if Actions.IsInPartyVoice and Actions.IsInPartyVoice() then
            local count = Actions.GetPartyVoiceMemberCount and Actions.GetPartyVoiceMemberCount() or 0
            local suffix = count > 0 and (" (" .. count .. " in channel)") or ""
            return "Click to leave your party's Blizzard Voice channel" .. suffix .. "."
        end
        return "Join your active party or raid's Blizzard Voice channel."
    end)

    ui.voiceMuteBtn = Widgets.CreateActionButton(topBar, "Mute", function()
        if Actions.ToggleVoiceMuted then
            Actions.ToggleVoiceMuted()
        end
    end)
    ui.voiceMuteBtn:SetSize(46, 22)
    ui.voiceMuteBtn:SetPoint("RIGHT", ui.voiceBtn, "LEFT", -4, 0)
    ui.voiceMuteBtn:Hide()
    Widgets.AttachTooltip(ui.voiceMuteBtn, function()
        return (Actions.IsVoiceMuted and Actions.IsVoiceMuted()) and "Unmute Microphone" or "Mute Microphone"
    end, "Toggle your microphone mute state in Blizzard Voice Chat.")

    ui.voiceDeafBtn = Widgets.CreateActionButton(topBar, "Deaf", function()
        if Actions.ToggleVoiceDeafened then
            Actions.ToggleVoiceDeafened()
        end
    end)
    ui.voiceDeafBtn:SetSize(44, 22)
    ui.voiceDeafBtn:SetPoint("RIGHT", ui.voiceMuteBtn, "LEFT", -4, 0)
    ui.voiceDeafBtn:Hide()
    Widgets.AttachTooltip(ui.voiceDeafBtn, function()
        return (Actions.IsVoiceDeafened and Actions.IsVoiceDeafened()) and "Undeafen Voice" or "Deafen Voice"
    end, "Mute both your microphone and incoming party voice audio.")

    ui.statusTitle = topBar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ui.statusTitle:SetPoint("TOPLEFT", topBar, "TOPLEFT", 10, -6)
    ui.statusTitle:SetPoint("RIGHT", ui.readyBtn, "LEFT", -8, 0)
    ui.statusTitle:SetJustifyH("LEFT")
    ui.statusTitle:SetWordWrap(false)

    ui.statusSub = topBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.statusSub:SetPoint("BOTTOMLEFT", topBar, "BOTTOMLEFT", 10, 6)
    ui.statusSub:SetPoint("RIGHT", ui.readyBtn, "LEFT", -8, 0)
    ui.statusSub:SetJustifyH("LEFT")
    ui.statusSub:SetWordWrap(false)

    -- Leader Settings Bar
    local leaderBar = CreateFrame("Frame", nil, frame)
    leaderBar:SetPoint("TOPLEFT", topBar, "BOTTOMLEFT", 0, -4)
    leaderBar:SetPoint("TOPRIGHT", topBar, "BOTTOMRIGHT", 0, -4)
    leaderBar:SetHeight(30)
    Widgets.StylePanel(leaderBar, Theme.TAB_IDLE, Theme.BORDER_SUBTLE)
    leaderBar:Hide()
    ui.leaderBar = leaderBar

    local leaderTag = leaderBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    leaderTag:SetPoint("LEFT", leaderBar, "LEFT", 8, 0)
    leaderTag:SetText("|cffffd100Leader:|r")

    ui.lootMethodBtn = Widgets.CreateActionButton(leaderBar, "Group Loot v", function()
        local curId = Actions.GetPartyLootSettings()
        local opts = Actions.GetAvailableLootMethodOptions()
        ---@type YapperContextMenuItem[]
        local items = {}
        for i = 1, #opts do
            local o = opts[i]
            table.insert(items, {
                label = (o.id == curId and "* " or "   ") .. o.label,
                onClick = function()
                    Actions.SetPartyLootMethod(o.id)
                end,
            })
        end
        Widgets.ShowContextMenu("Loot Method", items, { anchor = ui.lootMethodBtn })
    end)
    ui.lootMethodBtn:SetSize(112, 22)
    ui.lootMethodBtn:SetPoint("LEFT", leaderTag, "RIGHT", 6, 0)
    Widgets.AttachTooltip(ui.lootMethodBtn, "Loot Method", "Change the party loot distribution method.")

    ui.lootThreshBtn = Widgets.CreateActionButton(leaderBar, "Uncommon+ v", function()
        local _, _, curThresh = Actions.GetPartyLootSettings()
        ---@type YapperContextMenuItem[]
        local items = {}
        for i = 1, #LOOT_THRESHOLDS do
            local t = LOOT_THRESHOLDS[i]
            table.insert(items, {
                label = (t.id == curThresh and "* " or "   ") .. t.label,
                color = t.color,
                onClick = function()
                    Actions.SetPartyLootThreshold(t.id)
                end,
            })
        end
        Widgets.ShowContextMenu("Loot Threshold", items, { anchor = ui.lootThreshBtn })
    end)
    ui.lootThreshBtn:SetSize(96, 22)
    ui.lootThreshBtn:SetPoint("LEFT", ui.lootMethodBtn, "RIGHT", 4, 0)
    Widgets.AttachTooltip(ui.lootThreshBtn, "Loot Threshold", "Minimum item quality that triggers group loot rolls.")

    ui.convertBtn = Widgets.CreateActionButton(leaderBar, "To Raid", function()
        Actions.ToggleRaidConversion()
    end)
    ui.convertBtn:SetSize(64, 22)
    ui.convertBtn:SetPoint("LEFT", ui.lootThreshBtn, "RIGHT", 4, 0)
    Widgets.AttachTooltip(ui.convertBtn, "Convert Group", "Convert between a 5-player Party and a Raid group.")

    ui.resetInstBtn = Widgets.CreateActionButton(leaderBar, "Reset Inst", function()
        if not state.confirmReset then
            state.confirmReset = true
            state.confirmResetToken = state.confirmResetToken + 1
            local token = state.confirmResetToken
            PartyWindow.Refresh()
            if C_Timer and C_Timer.After then
                C_Timer.After(4, function()
                    if state.confirmReset and state.confirmResetToken == token then
                        state.confirmReset = false
                        PartyWindow.Refresh()
                    end
                end)
            end
            return
        end
        state.confirmReset = false
        Actions.ResetAllInstances()
        PartyWindow.Refresh()
    end)
    ui.resetInstBtn:SetSize(72, 22)
    ui.resetInstBtn:SetPoint("LEFT", ui.convertBtn, "RIGHT", 4, 0)
    Widgets.AttachTooltip(ui.resetInstBtn, "Reset Instances", "Click twice to reset all dungeon instances (must be outside the instance).")

    ui.inviteBtn = Widgets.CreateActionButton(leaderBar, "Invite", function()
        local name = Util.Trim(ui.inviteInput:GetText() or "")
        if name ~= "" then
            Actions.InvitePlayer(name)
            ui.inviteInput:SetText("")
            ui.inviteInput:ClearFocus()
            ui.invitePlaceholder:Show()
        end
    end)
    ui.inviteBtn:SetSize(48, 22)
    ui.inviteBtn:SetPoint("RIGHT", leaderBar, "RIGHT", -6, 0)

    local invWrap = CreateFrame("Frame", nil, leaderBar)
    invWrap:SetPoint("LEFT", ui.resetInstBtn, "RIGHT", 8, 0)
    invWrap:SetPoint("RIGHT", ui.inviteBtn, "LEFT", -4, 0)
    invWrap:SetHeight(22)
    Widgets.StylePanel(invWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    ui.inviteInput = CreateFrame("EditBox", nil, invWrap)
    ui.inviteInput:SetPoint("TOPLEFT", invWrap, "TOPLEFT", 6, -1)
    ui.inviteInput:SetPoint("BOTTOMRIGHT", invWrap, "BOTTOMRIGHT", -6, 1)
    ui.inviteInput:SetFontObject("GameFontHighlightSmall")
    ui.inviteInput:SetAutoFocus(false)
    ui.inviteInput:SetMaxLetters(48)

    ui.invitePlaceholder = invWrap:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.invitePlaceholder:SetPoint("LEFT", ui.inviteInput, "LEFT", 0, 0)
    ui.invitePlaceholder:SetText("Invite player...")
    ui.invitePlaceholder:SetTextColor(0.56, 0.50, 0.40)

    ui.inviteInput:SetScript("OnTextChanged", function(self)
        ui.invitePlaceholder:SetShown((self:GetText() or "") == "")
    end)
    ui.inviteInput:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    ui.inviteInput:SetScript("OnEnterPressed", function(self)
        local name = Util.Trim(self:GetText() or "")
        if name ~= "" then
            Actions.InvitePlayer(name)
            self:SetText("")
            ui.invitePlaceholder:Show()
        end
        self:ClearFocus()
    end)
end

local function buildBody(frame)
    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", ui.topBar, "BOTTOMLEFT", 0, -6)
    body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, 12)
    ui.body = body

    local rosterWrap = PartyUI.BuildRosterPane(body)

    -- Right Column: Tabbed Chat | Loot
    local rightPane = CreateFrame("Frame", nil, body)
    rightPane:SetPoint("TOPLEFT", rosterWrap, "TOPRIGHT", 6, 0)
    rightPane:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)

    local tabBar = CreateFrame("Frame", nil, rightPane)
    tabBar:SetPoint("TOPLEFT", rightPane, "TOPLEFT", 0, 0)
    tabBar:SetPoint("TOPRIGHT", rightPane, "TOPRIGHT", 0, 0)
    tabBar:SetHeight(26)

    ---@param tabParent Frame
    ---@param label string
    ---@param onClick fun()
    ---@return YapperTabButton
    local function createPartyTabButton(tabParent, label, onClick)
        local btn = CreateFrame("Button", nil, tabParent) --[[@as YapperTabButton]]
        local bg = btn:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(btn)
        Widgets.SetColor(bg, Theme.TAB_IDLE)
        btn._bg = bg

        Widgets.AddBorder(btn, Theme.BORDER_SUBTLE)

        local accent = btn:CreateTexture(nil, "OVERLAY")
        accent:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 1, 1)
        accent:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
        accent:SetHeight(2)
        Widgets.SetColor(accent, Theme.ACCENT)
        accent:Hide()
        btn._accent = accent

        local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetAllPoints(btn)
        fs:SetJustifyH("CENTER")
        fs:SetText(label)
        btn._label = fs

        btn:SetScript("OnClick", onClick)
        return btn
    end

    ui.chatTab = createPartyTabButton(tabBar, "Chat", function()
        state.activeTab = "chat"
        PartyWindow.Refresh()
    end)
    ui.chatTab:SetSize(96, 24)
    ui.chatTab:SetPoint("LEFT", tabBar, "LEFT", 0, 0)

    ui.lootTab = createPartyTabButton(tabBar, "Loot", function()
        state.activeTab = "loot"
        PartyWindow.Refresh()
    end)
    ui.lootTab:SetSize(96, 24)
    ui.lootTab:SetPoint("LEFT", ui.chatTab, "RIGHT", 4, 0)

    ui.chatSearchBox = Widgets.CreateSearchBox(tabBar, "Filter chat...", function(text)
        state.chatSearchQuery = text
        PartyWindow.Refresh()
    end)
    ui.chatSearchBox:SetSize(134, 22)
    ui.chatSearchBox:SetPoint("RIGHT", tabBar, "RIGHT", 0, 0)

    ui.lootFilterBtn = Widgets.CreateActionButton(tabBar, "Uncommon+", function()
        state.lootFilterIndex = (state.lootFilterIndex % #QUALITY_FILTERS) + 1
        PartyWindow.Refresh()
    end)
    ui.lootFilterBtn:SetSize(94, 22)
    ui.lootFilterBtn:SetPoint("RIGHT", tabBar, "RIGHT", 0, 0)
    ui.lootFilterBtn:Hide()
    Widgets.AttachTooltip(ui.lootFilterBtn, "Loot Quality Filter", "Cycle between Uncommon+ (default), Rare+, and All Loot.")

    PartyUI.BuildChatPane(rightPane, tabBar)
    PartyUI.BuildLootPane(rightPane, tabBar)
end

function PartyWindow.Init()
    if ui.frame then
        return
    end

    local frame = Widgets.CreateWowFrame("YapperPartyFrame", UIParent, Theme.BORDER)
    frame:SetSize(DEFAULT_WIDTH, DEFAULT_HEIGHT)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    frame:SetFrameStrata("MEDIUM")
    frame:SetMovable(true)
    frame:SetResizable(true)
    if frame.SetResizeBounds then
        frame:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT)
    end
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    ui.frame = frame

    buildTitleBar(frame)
    buildTopAndLeaderBars(frame)
    buildBody(frame)

    Widgets.CreateResizeHandle(frame, nil, function()
        PartyWindow.Refresh()
    end)
    frame:SetScript("OnSizeChanged", function()
        if frame:IsShown() then
            PartyWindow.Refresh()
        end
    end)

    frame:Hide()
    Widgets.RegisterEscClosable("YapperPartyFrame")
    PartyWindow.ApplyOpacity()

    if ui.composeInput then
        Widgets.RegisterLinkInsertTarget(ui.composeInput, function()
            return (ui.frame and ui.frame:IsShown()) and true or false
        end, function()
            if ui.composePlaceholder then
                ui.composePlaceholder:Hide()
            end
        end)
    end
end

---@param partyId string
---@return boolean
function PartyWindow.IsViewingPartyChat(partyId)
    if not ui.frame or not ui.frame:IsShown() or state.activeTab ~= "chat" then
        return false
    end
    local party = PartyUI.ResolveActiveParty()
    return (party and party.id == partyId) and true or false
end
