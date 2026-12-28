---@type string, SquawkerNS
local _, ns = ...

local Layout = ns.Layout
local Theme = ns.Theme
local Util = ns.Util
local Store = ns.Store
local Actions = ns.Actions
local Widgets = ns.Widgets

ns.UI = ns.UI or {}
local UI = ns.UI

---@class SquawkerSocialView
local SocialView = {}
UI.SocialView = SocialView

local ROW_HEIGHT = 38
local HEADER_HEIGHT = 22
local SIMPLE_ROW_HEIGHT = 28
local SIDEBAR_ROW_HEIGHT = 24
local SIDEBAR_HEADER_HEIGHT = 20
local SIDEBAR_HEADER_COLOR = { 0.659, 0.553, 0.337 } -- #a88d56 (matches Chat sidebar headers)
local SIDEBAR_HEADER_DIM_COLOR = { 0.48, 0.44, 0.36 }
local SIDEBAR_TEXT_COLOR = { 0.831, 0.784, 0.690 } -- #d4c8b0 (matches Chat sidebar rows)
local SIDEBAR_TEXT_DIM_COLOR = { 0.541, 0.506, 0.447 } -- #8a8172 (matches Chat dimmed rows)
local SIDEBAR_COUNT_COLOR = { 0.58, 0.53, 0.45 }
local SIDEBAR_COUNT_ACTIVE_COLOR = { 0.88, 0.82, 0.70 }

local STATUS_META = ns.SOCIAL_STATUS_META

local ui = {
    bodyFrame = nil,
    mainFrame = nil,
    sidebarPanel = nil,
    sidebarScroll = nil,
    sidebarScrollChild = nil,
    sidebarTrack = nil,
    updateSidebarScroll = nil,
    sidebarHeaders = {},
    contentArea = nil,
    sidebarItems = {},
    guildSectionHeader = nil,
    statusBtn = nil,
    statusDot = nil,
    broadcastRow = nil,
    broadcastInput = nil,
    broadcastPlaceholder = nil,
    addFriendBtn = nil,
    searchRow = nil,
    searchBox = nil,
    offlineToggleBtn = nil,
    guildPane = nil,
    ignoreRow = nil,
    ignoreInput = nil,
    ignorePlaceholder = nil,
    listPanel = nil,
    scrollFrame = nil,
    scrollChild = nil,
    scrollTrack = nil,
    emptyText = nil,
    footerText = nil,
    hintText = nil,
    headerPool = {},
    friendRowPool = {},
    inviteRowPool = {},
    ignoreRowPool = {},
}

local state = {
    subTab = "friends", -- "friends" | "guild" | "requests" | "ignore"
    searchQuery = "",
    showOffline = true,
    lastContentHeight = 1,
    sidebarContentHeight = 1,
    lastBroadcastSynced = nil,
    confirmRemoveKey = nil,
    optimisticStatus = nil,
    optimisticStatusUntil = 0,
    optimisticStatusToken = 0,
}

---@param entry SquawkerFriendRosterEntry
---@param needle string
---@return boolean
local function friendMatchesSearch(entry, needle)
    if needle == "" then
        return true
    end
    if entry.displayName and entry.displayName:lower():find(needle, 1, true) then
        return true
    end
    if entry.battleTag and entry.battleTag:lower():find(needle, 1, true) then
        return true
    end
    if entry.characterName and entry.characterName:lower():find(needle, 1, true) then
        return true
    end
    if entry.area and entry.area:lower():find(needle, 1, true) then
        return true
    end
    if entry.richPresence and entry.richPresence:lower():find(needle, 1, true) then
        return true
    end
    if entry.note and entry.note:lower():find(needle, 1, true) then
        return true
    end
    if entry.clientProgram and entry.clientProgram:lower():find(needle, 1, true) then
        return true
    end
    return false
end

---@param entry SquawkerFriendRosterEntry
local function openCharacterWhisperForFriend(entry)
    if not entry or not entry.playerKey then
        return
    end
    local targetKey = (Store.FindPlayerByName and Store.FindPlayerByName(entry.playerKey)) or entry.playerKey
    if UI.ChatWindow and UI.ChatWindow.OpenDM then
        UI.ChatWindow.OpenDM(targetKey)
    end
end

---@param entry SquawkerFriendRosterEntry
local function openDMForFriend(entry)
    if not entry then
        return
    end
    if entry.isBNet and entry.bnetKey then
        if UI.ChatWindow and UI.ChatWindow.OpenBNetDM then
            UI.ChatWindow.OpenBNetDM(entry.bnetKey)
        end
    elseif entry.playerKey then
        openCharacterWhisperForFriend(entry)
    end
end

---@param entry SquawkerFriendRosterEntry
local function inviteFriendToParty(entry)
    if not entry or not entry.isOnline then
        return
    end
    if entry.isBNet and entry.bnetKey and Actions.InviteBNetFriend then
        Actions.InviteBNetFriend(entry.bnetKey, entry.bnetAccountID)
    elseif entry.playerKey and Actions.InvitePlayer then
        local p = Store.GetPlayer(entry.playerKey)
        Actions.InvitePlayer(entry.playerKey, p)
    end
end

---@param entry SquawkerFriendRosterEntry
local function openNotePrompt(entry)
    if not entry then
        return
    end
    local heading = "Friend Note: " .. (entry.displayName or "Friend")
    Widgets.ShowPromptDialog(heading, entry.note or "", "Save", function(newNote)
        if entry.isBNet and entry.bnetAccountID then
            Actions.SetBNetFriendNote(entry.bnetAccountID, newNote)
        elseif entry.playerKey then
            Actions.SetCharacterFriendNote(entry.playerKey, newNote)
        end
        SocialView.Refresh()
    end)
end

---@param entry SquawkerFriendRosterEntry
local function showFriendContextMenu(entry)
    if not entry then
        return
    end
    local canWhisperChar = (entry.isBNet and entry.isOnline and entry.isInWoW and type(entry.playerKey) == "string" and entry.playerKey ~= "") and true or false
    ---@type SquawkerContextMenuItem[]
    local items = {
        {
            label = canWhisperChar and "Battle.net DM" or "Direct Message",
            color = Theme.GOLD_HIGHLIGHT,
            onClick = function()
                openDMForFriend(entry)
            end,
        },
    }

    if canWhisperChar then
        local charLabel = entry.characterName or Util.StripRealm(entry.playerKey)
        local oppositeFaction = entry.isOppositeFaction and true or false
        table.insert(items, {
            label = oppositeFaction and ("Whisper " .. charLabel .. " (Opposite Faction)") or ("Whisper " .. charLabel),
            color = Theme.GOLD_HIGHLIGHT,
            disabled = oppositeFaction,
            onClick = function()
                openCharacterWhisperForFriend(entry)
            end,
        })
    end

    if entry.isOnline and entry.isInWoW then
        local inviteBlocked = (entry.isBNet and entry.canInvite == false) and true or false
        table.insert(items, {
            label = inviteBlocked and "Invite to Party (Opposite Faction)" or "Invite to Party",
            disabled = inviteBlocked,
            onClick = function()
                inviteFriendToParty(entry)
            end,
        })
    end

    if entry.playerKey then
        table.insert(items, {
            label = "View Profile",
            onClick = function()
                if UI.DetailDrawer and UI.DetailDrawer.ShowPlayer then
                    UI.DetailDrawer.ShowPlayer(entry.playerKey, nil, "", ui.mainFrame)
                end
            end,
        })
    end

    table.insert(items, {
        label = entry.isPinned and "Unpin" or "Pin to Top",
        onClick = function()
            if Store.ToggleFriendPinned then
                Store.ToggleFriendPinned(entry.key)
            end
            SocialView.Refresh()
        end,
    })

    table.insert(items, {
        label = entry.note and "Edit Friend Note" or "Set Friend Note",
        onClick = function()
            openNotePrompt(entry)
        end,
    })

    table.insert(items, { isDivider = true })

    local isConfirming = (state.confirmRemoveKey == entry.key)
    table.insert(items, {
        label = isConfirming and "Confirm Remove Friend" or "Remove Friend",
        color = Theme.DANGER,
        onClick = function()
            if state.confirmRemoveKey ~= entry.key then
                state.confirmRemoveKey = entry.key
                Util.Print("Right-click " .. entry.displayName .. " and choose 'Confirm Remove Friend' to remove.")
                return
            end
            state.confirmRemoveKey = nil
            if entry.isBNet and entry.bnetAccountID then
                Actions.RemoveBNetFriend(entry.bnetAccountID)
            elseif entry.playerKey then
                Actions.RemoveCharacterFriend(entry.playerKey)
            end
            SocialView.Refresh()
        end,
    })

    local heading = entry.displayName
    if entry.battleTag then
        heading = heading .. "  |cff52c8ff" .. entry.battleTag .. "|r"
    end
    Widgets.ShowContextMenu(heading, items)
end

local function showAddFriendPrompt()
    Widgets.ShowPromptDialog("Add Friend (Name or BattleTag#1234)", "", "Add", function(text)
        local ok = Actions.AddFriend(text)
        if ok then
            SocialView.Refresh()
        end
    end)
end

local function showStatusMenu(anchorBtn)
    local curStatus = Actions.GetSelfPresenceStatus()
    if state.optimisticStatus and (GetTime and GetTime() or 0) < (state.optimisticStatusUntil or 0) then
        curStatus = state.optimisticStatus
    end
    local order = { "online", "afk", "dnd", "offline" }
    local options = {}
    for i = 1, #order do
        local key = order[i]
        local meta = STATUS_META[key]
        table.insert(options, {
            value = key,
            label = "|cff" .. meta.hex .. meta.label .. "|r",
        })
    end
    Widgets.ShowSelectMenu("Presence Status", options, curStatus, function(key)
        if Actions.SetSelfPresenceStatus(key) then
            state.optimisticStatus = key
            state.optimisticStatusUntil = (GetTime and GetTime() or 0) + 2.5
            state.optimisticStatusToken = (state.optimisticStatusToken or 0) + 1
            local token = state.optimisticStatusToken
            if C_Timer and C_Timer.After then
                C_Timer.After(2.6, function()
                    if token == state.optimisticStatusToken and state.optimisticStatus then
                        state.optimisticStatus = nil
                        state.optimisticStatusUntil = 0
                        SocialView.Refresh()
                    end
                end)
            end
        end
        SocialView.Refresh()
    end, { anchor = anchorBtn, upward = true })
end

local function updateSidebarScrollLayout()
    if not ui.sidebarScroll or not ui.sidebarScrollChild then
        return
    end
    if ui.updateSidebarScroll then
        Widgets.ApplyScrollHeight(ui.sidebarScroll, ui.sidebarScrollChild, ui.updateSidebarScroll, state.sidebarContentHeight or 1)
    else
        local viewH = ui.sidebarScroll:GetHeight() or 1
        local maxScroll = math.max(0, (state.sidebarContentHeight or 1) - viewH)
        if (ui.sidebarScroll:GetVerticalScroll() or 0) > maxScroll then
            ui.sidebarScroll:SetVerticalScroll(maxScroll)
        end
    end
    if ui.sidebarPanel then
        local showTrack = (ui.sidebarTrack and ui.sidebarTrack:IsShown()) and true or false
        local rightInset = showTrack and -7 or -2
        ui.sidebarScroll:ClearAllPoints()
        ui.sidebarScroll:SetPoint("TOPLEFT", ui.sidebarPanel, "TOPLEFT", 2, -2)
        ui.sidebarScroll:SetPoint("BOTTOMRIGHT", ui.sidebarPanel, "BOTTOMRIGHT", rightInset, 36)
        local panelW = Widgets.GetMeasuredWidth(ui.sidebarPanel, Widgets.ComputeHorizontalSidebarWidth())
        ui.sidebarScrollChild:SetWidth(math.max(100, panelW - (showTrack and 9 or 4)))
    end
end

---@param frameW? number
local function syncSidebarWidth(frameW)
    if not ui.sidebarPanel then
        return
    end
    local bodyW = (type(frameW) == "number" and frameW > 20)
        and (frameW - 20)
        or Widgets.GetMeasuredWidth(ui.bodyFrame, (Layout and Layout.CHAT_WIDTH or 560) - 20)
    local sidebarW = Widgets.ComputeHorizontalSidebarWidth(bodyW)
    ui.sidebarPanel:SetWidth(sidebarW)
    updateSidebarScrollLayout()
end

local function applyScrollHeight(height)
    state.lastContentHeight = math.max(1, height or 1)
    if ui.scrollFrame and ui.scrollChild and ui.updateScroll then
        Widgets.ApplyScrollHeight(ui.scrollFrame, ui.scrollChild, ui.updateScroll, state.lastContentHeight)
    end
end

---@param idx integer
local function getOrCreateHeader(idx)
    return Widgets.GetOrCreateGroupHeader(ui.headerPool, ui.scrollChild, idx, HEADER_HEIGHT)
end

---@param idx integer
local function getOrCreateFriendRow(idx)
    local row = ui.friendRowPool[idx]
    if row then
        return row
    end
    row = CreateFrame("Button", nil, ui.scrollChild)
    row:SetHeight(ROW_HEIGHT)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    row._bg = bg

    local div = row:CreateTexture(nil, "ARTWORK")
    div:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 6, 0)
    div:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -6, 0)
    div:SetHeight(1)
    Widgets.SetColor(div, Theme.BORDER_SUBTLE)
    div:SetAlpha(0.45)

    local dot = row:CreateTexture(nil, "OVERLAY")
    dot:SetSize(8, 8)
    dot:SetPoint("LEFT", row, "LEFT", 8, 0)
    dot:SetTexture("Interface\\COMMON\\Indicator-Green")
    row._dot = dot

    local icon = row:CreateTexture(nil, "OVERLAY")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", dot, "RIGHT", 6, 0)
    row._icon = icon

    local dmBtn = Widgets.CreateActionButton(row, "DM", function()
        if row._entry then
            local e = row._entry
            if e.isBNet and e.isOnline and e.isInWoW and e.playerKey and not e.isOppositeFaction and IsShiftKeyDown and IsShiftKeyDown() then
                openCharacterWhisperForFriend(e)
            else
                openDMForFriend(e)
            end
        end
    end)
    dmBtn:SetSize(36, 20)
    dmBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row._dmBtn = dmBtn

    local invBtn = Widgets.CreateActionButton(row, "Inv", function()
        if row._entry then
            local e = row._entry
            if e.isBNet and e.canInvite == false then
                return
            end
            inviteFriendToParty(e)
        end
    end)
    invBtn:SetSize(34, 20)
    invBtn:SetPoint("RIGHT", dmBtn, "LEFT", -4, 0)
    Widgets.AttachTooltip(invBtn, "Invite to Party", function()
        local e = row._entry
        if e and e.isBNet and e.canInvite == false then
            return "Cannot invite an opposite-faction character to your party."
        end
        return "Invite this friend to your party."
    end)
    row._invBtn = invBtn

    local pinIcon = row:CreateTexture(nil, "OVERLAY")
    pinIcon:SetSize(12, 12)
    pinIcon:SetTexture(ns.Config.PIN_ICON_PATH)
    pinIcon:Hide()
    row._pinIcon = pinIcon

    local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("TOPLEFT", icon, "TOPRIGHT", 6, -4)
    nameText:SetPoint("RIGHT", invBtn, "LEFT", -6, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    row._nameText = nameText

    local subText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    subText:SetPoint("TOPLEFT", nameText, "BOTTOMLEFT", 0, -2)
    subText:SetPoint("RIGHT", invBtn, "LEFT", -6, 0)
    subText:SetJustifyH("LEFT")
    subText:SetWordWrap(false)
    row._subText = subText

    row:SetScript("OnEnter", function(self)
        Widgets.SetColor(self._bg, Theme.CONTROL_HOVER)
        if GameTooltip and self._entry then
            local e = self._entry
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            local head = e.isBNet and ("|cff52c8ff" .. e.displayName .. "|r") or Util.ColorizeName(e.displayName, e.class)
            GameTooltip:AddLine(head, 1, 1, 1)
            if e.battleTag then
                GameTooltip:AddLine(e.battleTag, 0.55, 0.78, 0.95)
            end
            if e.characterName then
                local charLine = Util.ColorizeName(e.characterName, e.class)
                if e.level then
                    charLine = charLine .. "  |cffd4c7a8Lv " .. tostring(e.level) .. "|r"
                end
                if e.realmName then
                    charLine = charLine .. "  |cff8c96a6- " .. e.realmName .. "|r"
                end
                GameTooltip:AddLine(charLine, 1, 1, 1)
            end
            if e.area then
                GameTooltip:AddLine("Zone: " .. e.area, 0.80, 0.84, 0.90)
            elseif e.richPresence then
                GameTooltip:AddLine(e.richPresence, 0.80, 0.84, 0.90, true)
            end
            if e.note then
                GameTooltip:AddLine("Note: " .. e.note, 0.95, 0.82, 0.42, true)
            end
            if e.isPinned then
                GameTooltip:AddDoubleLine("Pinned:", "|cffffd133Yes|r", 0.72, 0.76, 0.82, 1, 1, 1)
            end
            GameTooltip:AddLine(" ")
            if e.isBNet and e.isOnline and e.isInWoW and e.playerKey and not e.isOppositeFaction then
                local charLabel = e.characterName or Util.StripRealm(e.playerKey)
                GameTooltip:AddLine("Left-click: Battle.net DM · Shift-click: Whisper " .. charLabel .. " · Right-click: Options", 0.45, 0.82, 0.65)
            else
                GameTooltip:AddLine("Left-click: Direct Message · Right-click: Options", 0.45, 0.82, 0.65)
            end
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function(self)
        local alt = self._altRow
        self._bg:SetColorTexture(alt and 0.11 or 0.08, alt and 0.09 or 0.07, alt and 0.07 or 0.05, 0.55)
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    row:SetScript("OnClick", function(self, button)
        if not self._entry then
            return
        end
        if button == "RightButton" then
            Util.PlayUISound("click")
            showFriendContextMenu(self._entry)
        else
            Util.PlayUISound("select")
            local e = self._entry
            if e.isBNet and e.isOnline and e.isInWoW and e.playerKey and not e.isOppositeFaction and IsShiftKeyDown and IsShiftKeyDown() then
                openCharacterWhisperForFriend(e)
            else
                openDMForFriend(e)
            end
        end
    end)

    ui.friendRowPool[idx] = row
    return row
end

---@param idx integer
local function getOrCreateInviteRow(idx)
    local row = ui.inviteRowPool[idx]
    if row then
        return row
    end
    row = CreateFrame("Frame", nil, ui.scrollChild)
    row:SetHeight(SIMPLE_ROW_HEIGHT)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    bg:SetColorTexture(0.12, 0.10, 0.08, 0.65)

    local declineBtn = Widgets.CreateActionButton(row, "Decline", function()
        if row._invite then
            Actions.DeclineFriendInvite(row._invite.inviteID)
            SocialView.Refresh()
        end
    end)
    declineBtn:SetSize(58, 20)
    declineBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    if declineBtn._label then
        declineBtn._label:SetTextColor(Theme.DANGER[1], Theme.DANGER[2], Theme.DANGER[3])
    end

    local acceptBtn = Widgets.CreateActionButton(row, "Accept", function()
        if row._invite then
            Actions.AcceptFriendInvite(row._invite.inviteID)
            SocialView.Refresh()
        end
    end)
    acceptBtn:SetSize(58, 20)
    acceptBtn:SetPoint("RIGHT", declineBtn, "LEFT", -4, 0)
    if acceptBtn._label then
        acceptBtn._label:SetTextColor(Theme.SUCCESS[1], Theme.SUCCESS[2], Theme.SUCCESS[3])
    end

    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", row, "LEFT", 10, 0)
    label:SetPoint("RIGHT", acceptBtn, "LEFT", -8, 0)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    row._label = label

    ui.inviteRowPool[idx] = row
    return row
end

---@param idx integer
local function getOrCreateIgnoreRow(idx)
    local row = ui.ignoreRowPool[idx]
    if row then
        return row
    end
    row = CreateFrame("Frame", nil, ui.scrollChild)
    row:SetHeight(SIMPLE_ROW_HEIGHT)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    bg:SetColorTexture(0.11, 0.09, 0.07, 0.55)

    local unignoreBtn = Widgets.CreateActionButton(row, "Unignore", function()
        if row._ignore then
            Actions.RemoveIgnore(row._ignore.name)
            SocialView.Refresh()
        end
    end)
    unignoreBtn:SetSize(68, 20)
    unignoreBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)

    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", row, "LEFT", 10, 0)
    label:SetPoint("RIGHT", unignoreBtn, "LEFT", -8, 0)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    row._label = label

    ui.ignoreRowPool[idx] = row
    return row
end

local function hideAllPools()
    for i = 1, #ui.headerPool do
        ui.headerPool[i]:Hide()
    end
    for i = 1, #ui.friendRowPool do
        ui.friendRowPool[i]._entry = nil
        ui.friendRowPool[i]:Hide()
    end
    for i = 1, #ui.inviteRowPool do
        ui.inviteRowPool[i]._invite = nil
        ui.inviteRowPool[i]:Hide()
    end
    for i = 1, #ui.ignoreRowPool do
        ui.ignoreRowPool[i]._ignore = nil
        ui.ignoreRowPool[i]:Hide()
    end
end

local CLIENT_PROGRAM_NAMES = {
    BSAp = "Battle.net App",
    App = "Battle.net App",
    WoW = "World of Warcraft",
    WoWC = "World of Warcraft",
    D4 = "Diablo IV",
    Fen = "Diablo IV",
    D3 = "Diablo III",
    OSI = "Diablo II: Resurrected",
    ANBS = "Diablo Immortal",
    Pro = "Overwatch",
    WTCG = "Hearthstone",
    Hero = "Heroes of the Storm",
    S2 = "StarCraft II",
    S1 = "StarCraft",
    W3 = "Warcraft III",
    RTRO = "Blizzard Arcade",
}

---@param entry SquawkerFriendRosterEntry
---@return string
local function formatFriendSubtitle(entry)
    local parts = {}
    if entry.isOnline then
        if entry.isBNet then
            if entry.isInWoW then
                if entry.level then
                    table.insert(parts, "Lv " .. tostring(entry.level))
                end
                if entry.area then
                    table.insert(parts, entry.area)
                elseif entry.richPresence then
                    table.insert(parts, entry.richPresence)
                end
                if entry.realmName then
                    table.insert(parts, entry.realmName)
                end
            else
                if entry.richPresence then
                    table.insert(parts, entry.richPresence)
                elseif entry.clientProgram then
                    table.insert(parts, CLIENT_PROGRAM_NAMES[entry.clientProgram] or entry.clientProgram)
                else
                    table.insert(parts, "Online on Battle.net")
                end
            end
        else
            if entry.level then
                table.insert(parts, "Lv " .. tostring(entry.level))
            end
            if entry.area then
                table.insert(parts, entry.area)
            end
        end
    else
        table.insert(parts, entry.isBNet and "Offline (Battle.net)" or "Offline")
    end

    local base = table.concat(parts, " · ")
    if entry.note then
        if base ~= "" then
            return base .. "  |cffe6c873[" .. entry.note .. "]|r"
        end
        return "|cffe6c873[" .. entry.note .. "]|r"
    end
    return base
end

---@class SquawkerSocialSidebarButton: Button
---@field _isActive? boolean
---@field _dimmed? boolean
---@field _bg? Texture
---@field _accent? Texture
---@field _unreadPip? Texture
---@field _label? FontString
---@field _countText? FontString
---@field _badgeFrame? Frame
---@field _badgeBg? Texture
---@field _badge? FontString

---@param btn? SquawkerSocialSidebarButton
---@param isActive boolean
---@param countValue? integer
---@param highlightBadge? boolean
---@param dimmed? boolean
---@param sideFontSz? integer
local function updateSidebarItemVisual(btn, isActive, countValue, highlightBadge, dimmed, sideFontSz)
    if not btn then
        return
    end
    local isAlert = (highlightBadge and type(countValue) == "number" and countValue > 0) and true or false
    local hasCount = (type(countValue) == "number")
    btn._isActive = isActive
    btn._dimmed = dimmed and true or false
    if btn._accent then
        btn._accent:SetShown(isActive)
    end
    if btn._unreadPip then
        btn._unreadPip:SetShown(isAlert and not isActive)
    end
    if btn._bg then
        if isActive then
            Widgets.SetColor(btn._bg, Theme.ROW_ACTIVE)
        else
            btn._bg:SetColorTexture(0, 0, 0, 0)
        end
    end
    if btn._label then
        Widgets.ApplyChatFont(btn._label, sideFontSz or Widgets.GetSidebarFontSize())
        if isActive then
            btn._label:SetTextColor(1.0, 1.0, 1.0)
            btn._label:SetAlpha(1.0)
        elseif dimmed then
            btn._label:SetTextColor(SIDEBAR_TEXT_DIM_COLOR[1], SIDEBAR_TEXT_DIM_COLOR[2], SIDEBAR_TEXT_DIM_COLOR[3])
            btn._label:SetAlpha(0.62)
        else
            btn._label:SetTextColor(SIDEBAR_TEXT_COLOR[1], SIDEBAR_TEXT_COLOR[2], SIDEBAR_TEXT_COLOR[3])
            btn._label:SetAlpha(1.0)
        end
    end
    if isAlert and btn._badgeFrame and btn._badgeBg and btn._badge then
        Widgets.ApplyChatFont(btn._badge, 10)
        Widgets.ApplySidebarPillBadge(btn._badgeFrame, btn._badgeBg, btn._badge, countValue, "channel")
        btn._badgeFrame:Show()
        if btn._countText then
            btn._countText:Hide()
        end
        if btn._label then
            btn._label:ClearAllPoints()
            btn._label:SetPoint("LEFT", btn, "LEFT", 10, 0)
            btn._label:SetPoint("RIGHT", btn._badgeFrame, "LEFT", -4, 0)
        end
    else
        if btn._badgeFrame then
            btn._badgeFrame:Hide()
        end
        if hasCount and btn._countText then
            Widgets.ApplyChatFont(btn._countText, 10)
            btn._countText:SetText(tostring(countValue))
            if isActive then
                btn._countText:SetTextColor(SIDEBAR_COUNT_ACTIVE_COLOR[1], SIDEBAR_COUNT_ACTIVE_COLOR[2], SIDEBAR_COUNT_ACTIVE_COLOR[3])
            else
                btn._countText:SetTextColor(SIDEBAR_COUNT_COLOR[1], SIDEBAR_COUNT_COLOR[2], SIDEBAR_COUNT_COLOR[3])
            end
            btn._countText:SetAlpha(dimmed and 0.62 or 1.0)
            btn._countText:Show()
            if btn._label then
                btn._label:ClearAllPoints()
                btn._label:SetPoint("LEFT", btn, "LEFT", 10, 0)
                btn._label:SetPoint("RIGHT", btn._countText, "LEFT", -6, 0)
            end
        else
            if btn._countText then
                btn._countText:Hide()
            end
            if btn._label then
                btn._label:ClearAllPoints()
                btn._label:SetPoint("LEFT", btn, "LEFT", 10, 0)
                btn._label:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
            end
        end
    end
end

local function updateLayoutAnchors()
    if not ui.listPanel or not ui.broadcastRow or not ui.searchRow or not ui.ignoreRow or not ui.contentArea then
        return
    end
    local isFriends = (state.subTab == "friends")
    local isGuild = (state.subTab == "guild")
    local isIgnore = (state.subTab == "ignore")
    ui.broadcastRow:SetShown(isFriends)
    ui.searchRow:SetShown(isFriends)
    ui.ignoreRow:SetShown(isIgnore)
    ui.listPanel:SetShown(not isGuild)
    if ui.guildPane then
        ui.guildPane:SetShown(isGuild)
    end

    if not isGuild then
        ui.listPanel:ClearAllPoints()
        if isFriends then
            ui.listPanel:SetPoint("TOPLEFT", ui.searchRow, "BOTTOMLEFT", 0, -6)
        elseif isIgnore then
            ui.listPanel:SetPoint("TOPLEFT", ui.ignoreRow, "BOTTOMLEFT", 0, -6)
        else
            ui.listPanel:SetPoint("TOPLEFT", ui.contentArea, "TOPLEFT", 0, 0)
        end
        ui.listPanel:SetPoint("BOTTOMRIGHT", ui.contentArea, "BOTTOMRIGHT", 0, 0)
    end
end

---@param subTab "friends"|"guild"|"requests"|"ignore"
function SocialView.SetSubTab(subTab)
    if subTab ~= "friends" and subTab ~= "guild" and subTab ~= "requests" and subTab ~= "ignore" then
        subTab = "friends"
    end
    state.subTab = subTab
    state.confirmRemoveKey = nil
    if ui.scrollFrame then
        ui.scrollFrame:SetVerticalScroll(0)
    end
    if subTab == "guild" and Actions.RequestGuildRoster then
        Actions.RequestGuildRoster()
    end
    SocialView.Refresh()
end

---@return "friends"|"guild"|"requests"|"ignore"
function SocialView.GetSubTab()
    return state.subTab
end

function SocialView.Refresh()
    if not ui.bodyFrame or not ui.bodyFrame:IsShown() then
        return
    end
    if UI.MainWindow and not UI.MainWindow.IsTabVisible("social") then
        return
    end

    local roster = (state.subTab == "friends") and Actions.GetFriendsRoster() or nil
    local guildRoster = (state.subTab == "guild" and Actions.GetGuildRoster) and Actions.GetGuildRoster() or nil
    local invites = (state.subTab == "requests") and Actions.GetFriendInvites() or nil
    local ignores = (state.subTab == "ignore") and Actions.GetIgnoreList() or nil
    local selfStatus, broadcastText, bnetConnected = Actions.GetSelfPresenceStatus()

    local friendsOnlineCount, inviteCount
    if roster then
        friendsOnlineCount = roster.onlineCount
        local _, _, pendingInv = Actions.GetFriendsSummaryCounts()
        inviteCount = pendingInv
    else
        local _
        friendsOnlineCount, _, inviteCount = Actions.GetFriendsSummaryCounts()
        if invites then
            inviteCount = #invites
        end
    end
    local guildOnlineCount, inGuild
    if guildRoster then
        guildOnlineCount = guildRoster.onlineCount
        inGuild = guildRoster.inGuild
    elseif Actions.GetGuildSummaryCounts then
        local _
        guildOnlineCount, _, inGuild = Actions.GetGuildSummaryCounts()
    else
        guildOnlineCount, inGuild = 0, false
    end
    local ignoreCount = ignores and #ignores or (Actions.GetIgnoreCount and Actions.GetIgnoreCount() or 0)

    -- Update left sidebar items & active state
    local activeGuildTab = (UI.GuildView and UI.GuildView.GetGuildTab and UI.GuildView.GetGuildTab()) or "roster"
    local unreadGuild = 0
    if Store.GetUnread then
        unreadGuild = (Store.GetUnread("channel:Guild") or 0) + (Store.GetUnread("channel:Officer") or 0)
    end
    local sideFontSz = Widgets.GetSidebarFontSize()
    for i = 1, #ui.sidebarHeaders do
        Widgets.ApplyChatFont(ui.sidebarHeaders[i], 10)
    end
    if ui.guildSectionHeader then
        local c = inGuild and SIDEBAR_HEADER_COLOR or SIDEBAR_HEADER_DIM_COLOR
        ui.guildSectionHeader:SetTextColor(c[1], c[2], c[3])
    end

    updateSidebarItemVisual(ui.sidebarItems["friends"], state.subTab == "friends", (friendsOnlineCount > 0) and friendsOnlineCount or nil, false, false, sideFontSz)
    updateSidebarItemVisual(
        ui.sidebarItems["requests"],
        state.subTab == "requests",
        (inviteCount > 0) and inviteCount or nil,
        inviteCount > 0,
        false,
        sideFontSz
    )
    updateSidebarItemVisual(ui.sidebarItems["ignore"], state.subTab == "ignore", (ignoreCount > 0) and ignoreCount or nil, false, false, sideFontSz)
    updateSidebarItemVisual(
        ui.sidebarItems["guild:roster"],
        state.subTab == "guild" and activeGuildTab == "roster",
        (inGuild and guildOnlineCount > 0) and guildOnlineCount or nil,
        false,
        not inGuild,
        sideFontSz
    )
    updateSidebarItemVisual(
        ui.sidebarItems["guild:chat"],
        state.subTab == "guild" and activeGuildTab == "chat",
        (inGuild and unreadGuild > 0) and unreadGuild or nil,
        unreadGuild > 0,
        not inGuild,
        sideFontSz
    )
    updateSidebarItemVisual(
        ui.sidebarItems["guild:bank"],
        state.subTab == "guild" and activeGuildTab == "bank",
        nil,
        false,
        not inGuild,
        sideFontSz
    )
    updateSidebarItemVisual(
        ui.sidebarItems["guild:info"],
        state.subTab == "guild" and activeGuildTab == "info",
        nil,
        false,
        not inGuild,
        sideFontSz
    )

    -- Status button (optimistically reflects a just-selected status while Battle.net confirms)
    local displayStatus = selfStatus
    if state.optimisticStatus then
        local now = GetTime and GetTime() or 0
        if selfStatus == state.optimisticStatus or now >= (state.optimisticStatusUntil or 0) then
            state.optimisticStatus = nil
            state.optimisticStatusUntil = 0
        else
            displayStatus = state.optimisticStatus
        end
    end
    if ui.statusBtn and ui.statusBtn._label then
        local meta = STATUS_META[displayStatus] or STATUS_META.online
        Widgets.ApplyChatFont(ui.statusBtn._label, sideFontSz)
        ui.statusBtn._label:SetText(meta.label)
        if ui.statusDot then
            ui.statusDot:SetColorTexture(meta.r, meta.g, meta.b, 1.0)
        end
    end

    -- Sync broadcast text when not actively editing
    if ui.broadcastInput and not ui.broadcastInput:HasFocus() and state.lastBroadcastSynced ~= broadcastText then
        state.lastBroadcastSynced = broadcastText
        ui.broadcastInput:SetText(broadcastText)
    end
    if ui.broadcastInput then
        ui.broadcastInput:SetEnabled(bnetConnected)
    end

    if ui.offlineToggleBtn and ui.offlineToggleBtn._label then
        ui.offlineToggleBtn._label:SetText(state.showOffline and "Hide Offline" or "Show Offline")
    end

    updateLayoutAnchors()
    hideAllPools()

    local contentW = math.max(180, Widgets.GetMeasuredWidth(ui.scrollFrame, 360) - 4)
    ui.scrollChild:SetWidth(contentW)
    local yOffset = 0

    if state.subTab == "friends" and roster then
        local needle = Util.Trim(state.searchQuery):lower()
        local matchedOnline = {}
        for i = 1, #roster.online do
            if friendMatchesSearch(roster.online[i], needle) then
                table.insert(matchedOnline, roster.online[i])
            end
        end
        local matchedOffline = {}
        if state.showOffline or needle ~= "" then
            for i = 1, #roster.offline do
                if friendMatchesSearch(roster.offline[i], needle) then
                    table.insert(matchedOffline, roster.offline[i])
                end
            end
        end

        local headerIdx = 0
        local rowIdx = 0

        local function renderGroup(title, list)
            if #list == 0 then
                return
            end
            headerIdx = headerIdx + 1
            local h = getOrCreateHeader(headerIdx)
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", ui.scrollChild, "TOPLEFT", 0, -yOffset)
            h:SetWidth(contentW)
            h._label:SetText(title)
            h:Show()
            yOffset = yOffset + HEADER_HEIGHT

            for i = 1, #list do
                local e = list[i]
                rowIdx = rowIdx + 1
                local row = getOrCreateFriendRow(rowIdx)
                row._entry = e
                row._altRow = (i % 2 == 0)
                row._bg:SetColorTexture(row._altRow and 0.11 or 0.08, row._altRow and 0.09 or 0.07, row._altRow and 0.07 or 0.05, 0.55)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", ui.scrollChild, "TOPLEFT", 0, -yOffset)
                row:SetWidth(contentW)

                local stKey = (not e.isOnline) and "offline" or (e.isDND and "dnd" or (e.isAFK and "afk" or "online"))
                local meta = STATUS_META[stKey]
                row._dot:SetColorTexture(meta.r, meta.g, meta.b, 1.0)

                if e.isBNet then
                    Widgets.SetFriendIcon(row._icon, true)
                elseif e.class then
                    Widgets.SetClassIcon(row._icon, e.class)
                else
                    Widgets.SetFriendIcon(row._icon, false)
                end

                local titleStr
                if e.isBNet then
                    titleStr = "|cff52c8ff" .. e.displayName .. "|r"
                    if e.isOnline and e.characterName then
                        titleStr = titleStr .. "  (" .. Util.ColorizeName(e.characterName, e.class) .. ")"
                    end
                else
                    titleStr = e.isOnline and Util.ColorizeName(e.displayName, e.class) or ("|cff8c96a6" .. e.displayName .. "|r")
                end
                if e.isOnline and e.isDND then
                    titleStr = titleStr .. " |cfff05454[DND]|r"
                elseif e.isOnline and e.isAFK then
                    titleStr = titleStr .. " |cfff0b840[AFK]|r"
                end
                row._nameText:SetText(titleStr)
                row._subText:SetText(formatFriendSubtitle(e))

                local showInvite = e.isOnline and e.isInWoW and ((e.isBNet and e.gameAccountID ~= nil) or (not e.isBNet and e.playerKey ~= nil))
                local inviteEnabled = showInvite and not (e.isBNet and e.canInvite == false)
                Widgets.SetActionButtonEnabled(row._invBtn, inviteEnabled)
                local isPinned = e.isPinned and true or false
                local anchorKey = (showInvite and 2 or 0) + (isPinned and 1 or 0)
                if row._lastAnchorKey ~= anchorKey then
                    row._lastAnchorKey = anchorKey
                    row._invBtn:SetShown(showInvite)
                    ---@type Region
                    local rightAnchor = showInvite and row._invBtn or row._dmBtn
                    if row._pinIcon then
                        row._pinIcon:ClearAllPoints()
                        row._pinIcon:SetPoint("RIGHT", rightAnchor, "LEFT", -6, 0)
                        row._pinIcon:SetShown(isPinned)
                        if isPinned then
                            rightAnchor = row._pinIcon
                        end
                    end
                    row._nameText:ClearAllPoints()
                    row._nameText:SetPoint("TOPLEFT", row._icon, "TOPRIGHT", 6, -4)
                    row._nameText:SetPoint("RIGHT", rightAnchor, "LEFT", -6, 0)
                    row._subText:ClearAllPoints()
                    row._subText:SetPoint("TOPLEFT", row._nameText, "BOTTOMLEFT", 0, -2)
                    row._subText:SetPoint("RIGHT", rightAnchor, "LEFT", -6, 0)
                end

                row:Show()
                yOffset = yOffset + ROW_HEIGHT
            end
        end

        renderGroup("ONLINE (" .. #matchedOnline .. ")", matchedOnline)
        renderGroup("OFFLINE (" .. #matchedOffline .. ")", matchedOffline)

        if rowIdx == 0 then
            ui.emptyText:SetText(needle ~= "" and ("No friends match '" .. Util.Trim(state.searchQuery) .. "'.") or "No friends found yet.\nClick '+ Add' above to add a character or BattleTag.")
            ui.emptyText:Show()
        else
            ui.emptyText:Hide()
        end
        ui.footerText:SetText(string.format("%d online · %d total friends", roster.onlineCount, roster.totalCount))
        ui.hintText:SetText("Click to DM · Right-click for options")
    elseif state.subTab == "guild" then
        if UI.GuildView and UI.GuildView.Refresh then
            local footer, hint = UI.GuildView.Refresh(guildRoster)
            ui.footerText:SetText(footer or "")
            ui.hintText:SetText(hint or "")
        end
        return
    elseif state.subTab == "requests" and invites then
        for i = 1, #invites do
            local inv = invites[i]
            local row = getOrCreateInviteRow(i)
            row._invite = inv
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", ui.scrollChild, "TOPLEFT", 0, -yOffset)
            row:SetWidth(contentW)
            local tagSuffix = inv.isBattleTag and "  |cff52c8ff(BattleTag)|r" or "  |cff8c96a6(Battle.net)|r"
            row._label:SetText(inv.accountName .. tagSuffix)
            row:Show()
            yOffset = yOffset + SIMPLE_ROW_HEIGHT + 2
        end
        if #invites == 0 then
            ui.emptyText:SetText("No pending friend requests.")
            ui.emptyText:Show()
        else
            ui.emptyText:Hide()
        end
        ui.footerText:SetText(string.format("%d pending request%s", #invites, #invites == 1 and "" or "s"))
        ui.hintText:SetText("Accept or decline incoming Battle.net invites")
    elseif ignores then
        for i = 1, #ignores do
            local ig = ignores[i]
            local row = getOrCreateIgnoreRow(i)
            row._ignore = ig
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", ui.scrollChild, "TOPLEFT", 0, -yOffset)
            row:SetWidth(contentW)
            row._label:SetText(ig.name)
            row:Show()
            yOffset = yOffset + SIMPLE_ROW_HEIGHT + 2
        end
        if #ignores == 0 then
            ui.emptyText:SetText("Your ignore list is empty.")
            ui.emptyText:Show()
        else
            ui.emptyText:Hide()
        end
        ui.footerText:SetText(string.format("%d ignored player%s", #ignores, #ignores == 1 and "" or "s"))
        ui.hintText:SetText("Blocked players cannot whisper or invite you")
    end

    applyScrollHeight(yOffset)
end

function SocialView.OnActivate()
    if Actions.RefreshFriendsCache then
        Actions.RefreshFriendsCache()
    end
    if Actions.RequestGuildRoster then
        Actions.RequestGuildRoster()
    end
    if Actions.RefreshGuildCache then
        Actions.RefreshGuildCache()
    end
    if state.subTab == "guild" and UI.GuildView and UI.GuildView.OnActivate then
        UI.GuildView.OnActivate()
    end
    syncSidebarWidth()
    SocialView.Refresh()
end

function SocialView.OnDeactivate()
    if ui.broadcastInput then
        ui.broadcastInput:ClearFocus()
    end
    if ui.ignoreInput then
        ui.ignoreInput:ClearFocus()
    end
    if ui.searchBox and ui.searchBox.editBox then
        ui.searchBox.editBox:ClearFocus()
    end
    if UI.GuildView and UI.GuildView.OnDeactivate then
        UI.GuildView.OnDeactivate()
    end
end

---@param frameW? number
---@param _frameH? number
function SocialView.OnSizeChanged(frameW, _frameH)
    if not ui.bodyFrame or not ui.bodyFrame:IsShown() then
        return
    end
    syncSidebarWidth(frameW)
    if state.subTab == "guild" then
        if UI.GuildView and UI.GuildView.OnSizeChanged then
            UI.GuildView.OnSizeChanged()
        end
        return
    end
    if not ui.scrollFrame or not ui.scrollChild then
        return
    end
    local contentW = math.max(180, Widgets.GetMeasuredWidth(ui.scrollFrame, 360) - 4)
    ui.scrollChild:SetWidth(contentW)
    for i = 1, #ui.headerPool do
        local h = ui.headerPool[i]
        if h:IsShown() then
            h:SetWidth(contentW)
        end
    end
    for i = 1, #ui.friendRowPool do
        local r = ui.friendRowPool[i]
        if r:IsShown() then
            r:SetWidth(contentW)
        end
    end
    for i = 1, #ui.inviteRowPool do
        local r = ui.inviteRowPool[i]
        if r:IsShown() then
            r:SetWidth(contentW)
        end
    end
    for i = 1, #ui.ignoreRowPool do
        local r = ui.ignoreRowPool[i]
        if r:IsShown() then
            r:SetWidth(contentW)
        end
    end
    applyScrollHeight(state.lastContentHeight)
end

---@param container Frame
---@param mainFrame Frame
function SocialView.Mount(container, mainFrame)
    if ui.bodyFrame then
        return
    end
    ui.bodyFrame = container
    ui.mainFrame = mainFrame

    -- Left sidebar rail: full-height scrollable People + Guild navigation above bottom presence status picker
    local initialSidebarW = Widgets.ComputeHorizontalSidebarWidth()
    local sidebarPanel = CreateFrame("Frame", nil, container)
    sidebarPanel:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)
    sidebarPanel:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", 0, 0)
    sidebarPanel:SetWidth(initialSidebarW)
    Widgets.StylePanel(sidebarPanel, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)
    ui.sidebarPanel = sidebarPanel

    local sidebarScroll, sidebarScrollChild, sidebarTrack, updateSidebarScroll = Widgets.CreateScrollPane(sidebarPanel, {
        top = -2,
        bottom = 36,
        trackWidth = 4,
        right = -7,
        childWidth = initialSidebarW - 10,
        wheelStep = SIDEBAR_ROW_HEIGHT,
    })
    ui.sidebarScroll = sidebarScroll
    ui.sidebarScrollChild = sidebarScrollChild
    ui.sidebarTrack = sidebarTrack
    ui.updateSidebarScroll = updateSidebarScroll

    local sideY = 2
    local sideFontSz = Widgets.GetSidebarFontSize()
    local function addSectionHeader(title)
        local hdr = sidebarScrollChild:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        Widgets.ApplyChatFont(hdr, 10)
        hdr:SetPoint("TOPLEFT", sidebarScrollChild, "TOPLEFT", 10, -sideY)
        hdr:SetPoint("TOPRIGHT", sidebarScrollChild, "TOPRIGHT", -6, -sideY)
        hdr:SetHeight(SIDEBAR_HEADER_HEIGHT)
        hdr:SetJustifyH("LEFT")
        hdr:SetText(title)
        hdr:SetTextColor(SIDEBAR_HEADER_COLOR[1], SIDEBAR_HEADER_COLOR[2], SIDEBAR_HEADER_COLOR[3])
        table.insert(ui.sidebarHeaders, hdr)
        sideY = sideY + SIDEBAR_HEADER_HEIGHT
        return hdr
    end

    local function addSidebarItem(key, labelText, onClick)
        local btn = CreateFrame("Button", nil, sidebarScrollChild) --[[@as SquawkerSocialSidebarButton]]
        btn:SetPoint("TOPLEFT", sidebarScrollChild, "TOPLEFT", 0, -sideY)
        btn:SetPoint("TOPRIGHT", sidebarScrollChild, "TOPRIGHT", 0, -sideY)
        btn:SetHeight(SIDEBAR_ROW_HEIGHT)

        local bg = btn:CreateTexture(nil, "BACKGROUND")
        bg:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -1)
        bg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 1)
        bg:SetColorTexture(0, 0, 0, 0)
        btn._bg = bg

        local accent = btn:CreateTexture(nil, "OVERLAY")
        accent:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -3)
        accent:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 2, 3)
        accent:SetWidth(2)
        Widgets.SetColor(accent, Theme.ACCENT)
        accent:Hide()
        btn._accent = accent

        local unreadPip = btn:CreateTexture(nil, "OVERLAY")
        unreadPip:SetSize(2, 10)
        unreadPip:SetPoint("LEFT", btn, "LEFT", 2, 0)
        unreadPip:SetColorTexture(1.0, 0.80, 0.18, 0.95)
        unreadPip:Hide()
        btn._unreadPip = unreadPip

        local badgeFrame = CreateFrame("Frame", nil, btn)
        badgeFrame:SetHeight(15)
        badgeFrame:SetWidth(18)
        badgeFrame:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
        local badgeBg = badgeFrame:CreateTexture(nil, "BACKGROUND")
        badgeBg:SetAllPoints(badgeFrame)
        badgeBg:SetColorTexture(0.48, 0.32, 0.08, 0.88)
        badgeFrame:Hide()
        btn._badgeFrame = badgeFrame
        btn._badgeBg = badgeBg

        local badge = badgeFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        Widgets.ApplyChatFont(badge, 10)
        badge:SetPoint("CENTER", badgeFrame, "CENTER", 0, 0)
        badge:SetJustifyH("CENTER")
        badge:SetTextColor(1.00, 0.88, 0.56)
        btn._badge = badge

        local countText = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        Widgets.ApplyChatFont(countText, 10)
        countText:SetPoint("RIGHT", btn, "RIGHT", -7, 0)
        countText:SetJustifyH("RIGHT")
        countText:Hide()
        btn._countText = countText

        local lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        Widgets.ApplyChatFont(lbl, sideFontSz)
        lbl:SetPoint("LEFT", btn, "LEFT", 10, 0)
        lbl:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
        lbl:SetJustifyH("LEFT")
        lbl:SetWordWrap(false)
        lbl:SetText(labelText)
        btn._label = lbl

        btn:SetScript("OnEnter", function(self)
            if not self._isActive and self._bg then
                Widgets.SetColor(self._bg, Theme.ROW_SIDEBAR_HOVER)
            end
        end)
        btn:SetScript("OnLeave", function(self)
            if not self._isActive and self._bg then
                self._bg:SetColorTexture(0, 0, 0, 0)
            end
        end)
        btn:SetScript("OnClick", function()
            Util.PlayUISound("select")
            onClick()
        end)

        ui.sidebarItems[key] = btn
        sideY = sideY + SIDEBAR_ROW_HEIGHT
        return btn
    end

    addSectionHeader("PEOPLE")
    addSidebarItem("friends", "Friends", function()
        SocialView.SetSubTab("friends")
    end)
    addSidebarItem("requests", "Requests", function()
        SocialView.SetSubTab("requests")
    end)
    addSidebarItem("ignore", "Ignore", function()
        SocialView.SetSubTab("ignore")
    end)

    sideY = sideY + 9
    local sideDiv = sidebarScrollChild:CreateTexture(nil, "ARTWORK")
    sideDiv:SetPoint("TOPLEFT", sidebarScrollChild, "TOPLEFT", 8, -(sideY - 2))
    sideDiv:SetPoint("TOPRIGHT", sidebarScrollChild, "TOPRIGHT", -8, -(sideY - 2))
    sideDiv:SetHeight(1)
    Widgets.SetColor(sideDiv, Theme.DIVIDER)

    ui.guildSectionHeader = addSectionHeader("GUILD")
    local guildNavDefs = {
        { key = "roster", label = "Roster" },
        { key = "chat", label = "Chat" },
        { key = "bank", label = "Bank" },
        { key = "info", label = "Info" },
    }
    for i = 1, #guildNavDefs do
        local def = guildNavDefs[i]
        addSidebarItem("guild:" .. def.key, def.label, function()
            local wasGuild = (state.subTab == "guild")
            state.subTab = "guild"
            state.confirmRemoveKey = nil
            if not wasGuild and Actions.RequestGuildRoster then
                Actions.RequestGuildRoster()
            end
            if UI.GuildView and UI.GuildView.SetGuildTab then
                UI.GuildView.SetGuildTab(def.key)
            else
                SocialView.Refresh()
            end
        end)
    end

    state.sidebarContentHeight = math.max(1, sideY + 4)
    sidebarScrollChild:SetHeight(state.sidebarContentHeight)
    updateSidebarScrollLayout()

    -- Bottom of sidebar: flat presence status picker matching the dark sidebar rail
    local statusDiv = sidebarPanel:CreateTexture(nil, "ARTWORK")
    statusDiv:SetPoint("BOTTOMLEFT", sidebarPanel, "BOTTOMLEFT", 8, 34)
    statusDiv:SetPoint("BOTTOMRIGHT", sidebarPanel, "BOTTOMRIGHT", -8, 34)
    statusDiv:SetHeight(1)
    Widgets.SetColor(statusDiv, Theme.DIVIDER)

    local statusBtn = CreateFrame("Button", nil, sidebarPanel) --[[@as SquawkerStyledButton]]
    statusBtn:SetPoint("BOTTOMLEFT", sidebarPanel, "BOTTOMLEFT", 6, 5)
    statusBtn:SetPoint("BOTTOMRIGHT", sidebarPanel, "BOTTOMRIGHT", -6, 5)
    statusBtn:SetHeight(24)
    Widgets.StylePanel(statusBtn, Theme.TAB_IDLE, Theme.BORDER_SUBTLE)

    local statusDot = statusBtn:CreateTexture(nil, "OVERLAY")
    statusDot:SetSize(7, 7)
    statusDot:SetPoint("LEFT", statusBtn, "LEFT", 9, 0)
    statusDot:SetColorTexture(STATUS_META.online.r, STATUS_META.online.g, STATUS_META.online.b, 1.0)
    if statusBtn.CreateMaskTexture then
        local dotMask = statusBtn:CreateMaskTexture()
        dotMask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        dotMask:SetAllPoints(statusDot)
        statusDot:AddMaskTexture(dotMask)
    end
    ui.statusDot = statusDot

    local statusChevron = Widgets.CreateChevronTexture(statusBtn, 9, "up")
    statusChevron:SetPoint("RIGHT", statusBtn, "RIGHT", -7, 0)
    if statusChevron.SetVertexColor then
        statusChevron:SetVertexColor(0.76, 0.64, 0.38, 0.90)
    end
    statusBtn._chevron = statusChevron

    local statusLbl = statusBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    Widgets.ApplyChatFont(statusLbl, sideFontSz)
    statusLbl:SetPoint("LEFT", statusDot, "RIGHT", 6, 0)
    statusLbl:SetPoint("RIGHT", statusChevron, "LEFT", -4, 0)
    statusLbl:SetJustifyH("LEFT")
    statusLbl:SetWordWrap(false)
    statusLbl:SetText("Online")
    statusLbl:SetTextColor(SIDEBAR_TEXT_COLOR[1], SIDEBAR_TEXT_COLOR[2], SIDEBAR_TEXT_COLOR[3])
    statusBtn._label = statusLbl

    statusBtn:SetScript("OnEnter", function(self)
        if self._bg then
            Widgets.SetColor(self._bg, Theme.TAB_HOVER)
        end
        Widgets.SetBorderColor(self, Theme.BORDER)
        if self._label then
            self._label:SetTextColor(1.0, 1.0, 1.0)
        end
        if self._chevron and self._chevron.SetVertexColor then
            self._chevron:SetVertexColor(1.0, 0.88, 0.44, 1.0)
        end
    end)
    statusBtn:SetScript("OnLeave", function(self)
        if self._bg then
            Widgets.SetColor(self._bg, Theme.TAB_IDLE)
        end
        Widgets.SetBorderColor(self, Theme.BORDER_SUBTLE)
        if self._label then
            self._label:SetTextColor(SIDEBAR_TEXT_COLOR[1], SIDEBAR_TEXT_COLOR[2], SIDEBAR_TEXT_COLOR[3])
        end
        if self._chevron and self._chevron.SetVertexColor then
            self._chevron:SetVertexColor(0.76, 0.64, 0.38, 0.90)
        end
    end)
    statusBtn:SetScript("OnClick", function(self)
        Util.PlayUISound("click")
        showStatusMenu(self)
    end)
    Widgets.AttachTooltip(statusBtn, "Presence Status", "Switch your Battle.net status (Online, AFK, DND, or Appear Offline).")
    ui.statusBtn = statusBtn

    -- Right content area
    local contentArea = CreateFrame("Frame", nil, container)
    contentArea:SetPoint("TOPLEFT", sidebarPanel, "TOPRIGHT", 6, 0)
    contentArea:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 0, 22)
    ui.contentArea = contentArea

    local ACTION_BTN_WIDTH = 86

    -- Row 1 (Friends): Broadcast input + Add Friend button
    local broadcastRow = CreateFrame("Frame", nil, contentArea)
    broadcastRow:SetPoint("TOPLEFT", contentArea, "TOPLEFT", 0, 0)
    broadcastRow:SetPoint("TOPRIGHT", contentArea, "TOPRIGHT", 0, 0)
    broadcastRow:SetHeight(24)
    ui.broadcastRow = broadcastRow

    local addFriendBtn = Widgets.CreateActionButton(broadcastRow, "   Add", showAddFriendPrompt)
    addFriendBtn:SetSize(ACTION_BTN_WIDTH, 24)
    addFriendBtn:SetPoint("RIGHT", broadcastRow, "RIGHT", 0, 0)
    local addFriendIcon = addFriendBtn:CreateTexture(nil, "OVERLAY")
    addFriendIcon:SetSize(11, 11)
    addFriendIcon:SetPoint("LEFT", addFriendBtn, "LEFT", 20, 0)
    addFriendIcon:SetTexture("Interface\\PaperDollInfoFrame\\Character-Plus")
    if addFriendIcon.SetDesaturated then
        addFriendIcon:SetDesaturated(true)
    end
    if addFriendIcon.SetVertexColor then
        addFriendIcon:SetVertexColor(1.0, 0.84, 0.20, 1.0)
    end
    Widgets.AttachTooltip(addFriendBtn, "Add Friend", "Add a character friend by name or send a Battle.net friend request via BattleTag#1234.")
    ui.addFriendBtn = addFriendBtn

    local broadcastInput = Widgets.CreateTextInput(broadcastRow, {
        placeholder = "Broadcast message to Battle.net friends (Enter to save)...",
        maxLetters = 127,
        onEnter = function(txt, editBox)
            Actions.SetBroadcastMessage(txt)
            state.lastBroadcastSynced = Util.Trim(txt)
            editBox:ClearFocus()
            SocialView.Refresh()
        end,
    })
    broadcastInput:SetPoint("TOPLEFT", broadcastRow, "TOPLEFT", 0, 0)
    broadcastInput:SetPoint("BOTTOMRIGHT", addFriendBtn, "BOTTOMLEFT", -6, 0)
    ui.broadcastInput = broadcastInput

    -- Row 2 (Friends): Search + Offline toggle
    local searchRow = CreateFrame("Frame", nil, contentArea)
    searchRow:SetPoint("TOPLEFT", broadcastRow, "BOTTOMLEFT", 0, -6)
    searchRow:SetPoint("TOPRIGHT", broadcastRow, "BOTTOMRIGHT", 0, -6)
    searchRow:SetHeight(24)
    ui.searchRow = searchRow

    local offlineToggleBtn = Widgets.CreateActionButton(searchRow, "Hide Offline", function()
        state.showOffline = not state.showOffline
        SocialView.Refresh()
    end)
    offlineToggleBtn:SetSize(ACTION_BTN_WIDTH, 24)
    offlineToggleBtn:SetPoint("RIGHT", searchRow, "RIGHT", 0, 0)
    ui.offlineToggleBtn = offlineToggleBtn

    ui.searchBox = Widgets.CreateSearchBox(searchRow, "Search friends, BattleTag, zone, note...", function(text)
        state.searchQuery = text or ""
        SocialView.Refresh()
    end)
    ui.searchBox:SetPoint("TOPLEFT", searchRow, "TOPLEFT", 0, 0)
    ui.searchBox:SetPoint("BOTTOMRIGHT", offlineToggleBtn, "BOTTOMLEFT", -6, 0)

    -- Guild Hub Pane (delegated to GuildView)
    local guildPane = CreateFrame("Frame", nil, contentArea)
    guildPane:SetAllPoints(contentArea)
    guildPane:Hide()
    ui.guildPane = guildPane
    if UI.GuildView and UI.GuildView.Mount then
        UI.GuildView.Mount(guildPane, mainFrame)
    end

    -- Row 1 (Ignore): Add Ignore input + button
    local ignoreRow = CreateFrame("Frame", nil, contentArea)
    ignoreRow:SetPoint("TOPLEFT", contentArea, "TOPLEFT", 0, 0)
    ignoreRow:SetPoint("TOPRIGHT", contentArea, "TOPRIGHT", 0, 0)
    ignoreRow:SetHeight(24)
    ignoreRow:Hide()
    ui.ignoreRow = ignoreRow

    local addIgnoreBtn = Widgets.CreateActionButton(ignoreRow, "Ignore", function()
        local name = ui.ignoreInput and ui.ignoreInput:GetText() or ""
        if Actions.AddIgnoreByName(name) then
            ui.ignoreInput:SetText("")
            ui.ignoreInput:ClearFocus()
            SocialView.Refresh()
        end
    end)
    addIgnoreBtn:SetSize(ACTION_BTN_WIDTH, 24)
    addIgnoreBtn:SetPoint("RIGHT", ignoreRow, "RIGHT", 0, 0)

    local ignoreInput = Widgets.CreateTextInput(ignoreRow, {
        placeholder = "Enter player name to ignore...",
        maxLetters = 64,
        onEnter = function(txt, editBox)
            if Actions.AddIgnoreByName(txt) then
                ui.ignoreInput:SetText("")
                editBox:ClearFocus()
                SocialView.Refresh()
            end
        end,
    })
    ignoreInput:SetPoint("TOPLEFT", ignoreRow, "TOPLEFT", 0, 0)
    ignoreInput:SetPoint("BOTTOMRIGHT", addIgnoreBtn, "BOTTOMLEFT", -6, 0)
    ui.ignoreInput = ignoreInput

    -- List panel + scroll frame
    local listPanel = CreateFrame("Frame", nil, contentArea)
    Widgets.StylePanel(listPanel, Theme.PANEL_BG, Theme.BORDER_SUBTLE)
    ui.listPanel = listPanel

    local scrollFrame, scrollChild, scrollTrack, updateScroll = Widgets.CreateScrollPane(listPanel, {
        left = 4,
        top = -4,
        right = -16,
        bottom = 4,
        trackWidth = 10,
        trackRight = -3,
        childWidth = 300,
        wheelStep = ROW_HEIGHT * 2,
    })
    ui.scrollFrame = scrollFrame
    ui.scrollChild = scrollChild
    ui.scrollTrack = scrollTrack
    ui.updateScroll = updateScroll

    ui.emptyText = listPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.emptyText:SetPoint("CENTER", scrollFrame, "CENTER", 0, 0)
    ui.emptyText:SetJustifyH("CENTER")
    ui.emptyText:Hide()

    -- Footer bar (aligned under the right content pane so the left sidebar spans full height like Chat)
    ui.hintText = container:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.hintText:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -2, 3)
    ui.hintText:SetJustifyH("RIGHT")
    ui.hintText:SetWordWrap(false)

    ui.footerText = container:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.footerText:SetPoint("BOTTOMLEFT", sidebarPanel, "BOTTOMRIGHT", 8, 3)
    ui.footerText:SetPoint("RIGHT", ui.hintText, "LEFT", -8, 0)
    ui.footerText:SetJustifyH("LEFT")
    ui.footerText:SetWordWrap(false)

    updateLayoutAnchors()
end
