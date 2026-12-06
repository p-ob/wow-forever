---@type string, TavernKeeperNS
local _, ns = ...

local Theme = ns.Theme
local Util = ns.Util
local Store = ns.Store
local Actions = ns.Actions
local Widgets = ns.Widgets

ns.UI = ns.UI or {}
local UI = ns.UI

---@class TavernKeeperSocialView
local SocialView = {}
UI.SocialView = SocialView

local ROW_HEIGHT = 38
local HEADER_HEIGHT = 22
local SIMPLE_ROW_HEIGHT = 28

local STATUS_META = {
    online = { label = "Online", hex = "40e87a", r = 0.25, g = 0.91, b = 0.48 },
    afk = { label = "AFK", hex = "f0b840", r = 0.94, g = 0.72, b = 0.25 },
    dnd = { label = "DND", hex = "f05454", r = 0.94, g = 0.33, b = 0.33 },
    offline = { label = "Offline", hex = "808896", r = 0.50, g = 0.53, b = 0.59 },
}

local ui = {
    bodyFrame = nil,
    mainFrame = nil,
    subTabButtons = {},
    statusBtn = nil,
    broadcastRow = nil,
    broadcastInput = nil,
    broadcastPlaceholder = nil,
    addFriendBtn = nil,
    searchRow = nil,
    searchBox = nil,
    offlineToggleBtn = nil,
    guildHeaderRow = nil,
    guildTitleText = nil,
    guildMotdText = nil,
    guildInviteBtn = nil,
    guildSearchRow = nil,
    guildSearchBox = nil,
    guildOfflineToggleBtn = nil,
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
    guildRowPool = {},
    inviteRowPool = {},
    ignoreRowPool = {},
}

local state = {
    subTab = "friends", -- "friends" | "guild" | "requests" | "ignore"
    searchQuery = "",
    showOffline = true,
    guildSearchQuery = "",
    guildShowOffline = false,
    lastGuildMotd = nil,
    lastContentHeight = 1,
    lastBroadcastSynced = nil,
    confirmRemoveKey = nil,
    optimisticStatus = nil,
    optimisticStatusUntil = 0,
    optimisticStatusToken = 0,
}

---@param entry TavernKeeperFriendRosterEntry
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

---@param entry TavernKeeperFriendRosterEntry
local function openDMForFriend(entry)
    if not entry then
        return
    end
    if entry.isBNet and entry.bnetKey then
        if UI.ChatWindow and UI.ChatWindow.OpenBNetDM then
            UI.ChatWindow.OpenBNetDM(entry.bnetKey)
        end
    elseif entry.playerKey then
        if UI.ChatWindow and UI.ChatWindow.OpenDM then
            UI.ChatWindow.OpenDM(entry.playerKey)
        end
    end
end

---@param entry TavernKeeperFriendRosterEntry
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

---@param entry TavernKeeperFriendRosterEntry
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

---@param entry TavernKeeperGuildRosterEntry
---@param needle string
---@return boolean
local function guildMatchesSearch(entry, needle)
    if needle == "" then
        return true
    end
    if entry.nameLower and entry.nameLower:find(needle, 1, true) then
        return true
    end
    if entry.class and entry.class:lower():find(needle, 1, true) then
        return true
    end
    if entry.rankName and entry.rankName:lower():find(needle, 1, true) then
        return true
    end
    if entry.zone and entry.zone:lower():find(needle, 1, true) then
        return true
    end
    if entry.publicNote and entry.publicNote:lower():find(needle, 1, true) then
        return true
    end
    if entry.officerNote and entry.officerNote:lower():find(needle, 1, true) then
        return true
    end
    return false
end

---@param entry TavernKeeperGuildRosterEntry
local function openDMForGuildMember(entry)
    if not entry or entry.isSelf or not entry.key then
        return
    end
    if UI.ChatWindow and UI.ChatWindow.OpenDM then
        UI.ChatWindow.OpenDM(entry.key)
    end
end

---@param entry TavernKeeperGuildRosterEntry
local function inviteGuildMemberToParty(entry)
    if not entry or entry.isSelf or not entry.isOnline or not entry.key then
        return
    end
    if Actions.InvitePlayer then
        local p = Store.GetPlayer(entry.key)
        Actions.InvitePlayer(entry.key, p)
    end
end

local function showInviteToGuildPrompt()
    Widgets.ShowPromptDialog("Invite Player to Guild", "", "Invite", function(text)
        if Actions.InviteToGuild and Actions.InviteToGuild(text) then
            Util.Print("Sent guild invite to " .. Util.Trim(text) .. ".")
        end
    end)
end

---@param entry TavernKeeperGuildRosterEntry
---@param roster? TavernKeeperGuildRosterSnapshot
local function showGuildContextMenu(entry, roster)
    if not entry then
        return
    end
    ---@type TavernKeeperContextMenuItem[]
    local items = {}

    if not entry.isSelf then
        table.insert(items, {
            label = "Direct Message",
            color = Theme.GOLD_HIGHLIGHT,
            onClick = function()
                openDMForGuildMember(entry)
            end,
        })
        if entry.isOnline then
            table.insert(items, {
                label = "Invite to Party",
                onClick = function()
                    inviteGuildMemberToParty(entry)
                end,
            })
        end
    end

    if entry.key then
        table.insert(items, {
            label = "View Profile",
            onClick = function()
                if UI.DetailDrawer and UI.DetailDrawer.ShowPlayer then
                    UI.DetailDrawer.ShowPlayer(entry.key, nil, "", ui.mainFrame)
                end
            end,
        })
        if not entry.isSelf and Actions.LookupWho then
            table.insert(items, {
                label = "/who Lookup",
                onClick = function()
                    Actions.LookupWho(entry.name)
                end,
            })
        end
        if not entry.isSelf and Actions.GetFriendInfo then
            local fStatus = Actions.GetFriendInfo(entry.key, entry.guid and { guid = entry.guid } or Store.GetPlayer(entry.key))
            if not (fStatus and fStatus.isFriend) and Actions.AddFriend then
                table.insert(items, {
                    label = "Add Friend",
                    onClick = function()
                        Actions.AddFriend(entry.name)
                        SocialView.Refresh()
                    end,
                })
            end
        end
    end

    if roster and entry.guid then
        local hasNoteActions = roster.canEditPublicNote or roster.canEditOfficerNote
        if hasNoteActions and #items > 0 then
            table.insert(items, { isDivider = true })
        end
        if roster.canEditPublicNote then
            table.insert(items, {
                label = entry.publicNote and "Edit Public Note" or "Set Public Note",
                onClick = function()
                    Widgets.ShowPromptDialog("Public Note: " .. entry.name, entry.publicNote or "", "Save", function(newNote)
                        if Actions.SetGuildMemberNote and Actions.SetGuildMemberNote(entry.guid, newNote, true) then
                            if Actions.RequestGuildRoster then
                                Actions.RequestGuildRoster()
                            end
                            SocialView.Refresh()
                        end
                    end)
                end,
            })
        end
        if roster.canEditOfficerNote then
            table.insert(items, {
                label = entry.officerNote and "Edit Officer Note" or "Set Officer Note",
                onClick = function()
                    Widgets.ShowPromptDialog("Officer Note: " .. entry.name, entry.officerNote or "", "Save", function(newNote)
                        if Actions.SetGuildMemberNote and Actions.SetGuildMemberNote(entry.guid, newNote, false) then
                            if Actions.RequestGuildRoster then
                                Actions.RequestGuildRoster()
                            end
                            SocialView.Refresh()
                        end
                    end)
                end,
            })
        end
    end

    if not entry.isSelf and entry.key and Actions.ToggleIgnore then
        table.insert(items, { isDivider = true })
        local isIgnored = Actions.IsIgnored and Actions.IsIgnored(entry.key) or false
        table.insert(items, {
            label = isIgnored and "Unignore" or "Ignore",
            color = isIgnored and Theme.SUCCESS or Theme.DANGER,
            onClick = function()
                Actions.ToggleIgnore(entry.key)
                SocialView.Refresh()
            end,
        })
    end

    local heading = Util.ColorizeName(entry.name, entry.class)
    if entry.rankName then
        heading = heading .. "  |cff9c8f78(" .. entry.rankName .. ")|r"
    end
    Widgets.ShowContextMenu(heading, items)
end

---@param entry TavernKeeperFriendRosterEntry
local function showFriendContextMenu(entry)
    if not entry then
        return
    end
    ---@type TavernKeeperContextMenuItem[]
    local items = {
        {
            label = "Direct Message",
            color = Theme.GOLD_HIGHLIGHT,
            onClick = function()
                openDMForFriend(entry)
            end,
        },
    }

    if entry.isOnline and entry.isInWoW then
        table.insert(items, {
            label = "Invite to Party",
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
    end, { anchor = anchorBtn })
end

local function getMaxScroll()
    if not ui.scrollFrame then
        return 0
    end
    local viewH = ui.scrollFrame:GetHeight() or 1
    return math.max(0, state.lastContentHeight - viewH)
end

local function updateScrollbar()
    if not ui.scrollFrame or not ui.scrollTrack then
        return
    end
    local viewH = math.max(1, ui.scrollFrame:GetHeight() or 1)
    local cur = ui.scrollFrame:GetVerticalScroll() or 0
    Widgets.UpdateScrollbar(ui.scrollTrack, viewH, state.lastContentHeight, cur)
end

---@param idx integer
local function getOrCreateHeader(idx)
    local h = ui.headerPool[idx]
    if h then
        return h
    end
    h = CreateFrame("Frame", nil, ui.scrollChild)
    h:SetHeight(HEADER_HEIGHT)
    local bg = h:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(h)
    bg:SetColorTexture(0.14, 0.11, 0.08, 0.65)
    local label = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", h, "LEFT", 8, 0)
    label:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    h._label = label
    ui.headerPool[idx] = h
    return h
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
            openDMForFriend(row._entry)
        end
    end)
    dmBtn:SetSize(36, 20)
    dmBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row._dmBtn = dmBtn

    local invBtn = Widgets.CreateActionButton(row, "Inv", function()
        if row._entry then
            inviteFriendToParty(row._entry)
        end
    end)
    invBtn:SetSize(34, 20)
    invBtn:SetPoint("RIGHT", dmBtn, "LEFT", -4, 0)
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
            GameTooltip:AddLine("Left-click: Direct Message · Right-click: Options", 0.45, 0.82, 0.65)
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
            openDMForFriend(self._entry)
        end
    end)

    ui.friendRowPool[idx] = row
    return row
end

---@param idx integer
local function getOrCreateGuildRow(idx)
    local row = ui.guildRowPool[idx]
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
            openDMForGuildMember(row._entry)
        end
    end)
    dmBtn:SetSize(36, 20)
    dmBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row._dmBtn = dmBtn

    local invBtn = Widgets.CreateActionButton(row, "Inv", function()
        if row._entry then
            inviteGuildMemberToParty(row._entry)
        end
    end)
    invBtn:SetSize(34, 20)
    invBtn:SetPoint("RIGHT", dmBtn, "LEFT", -4, 0)
    row._invBtn = invBtn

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
            GameTooltip:AddLine(Util.ColorizeName(e.name, e.class), 1, 1, 1)
            if e.rankName then
                GameTooltip:AddLine("Rank: " .. e.rankName, 0.85, 0.78, 0.58)
            end
            if e.level then
                local lvlLine = "Level " .. tostring(e.level)
                if e.zone then
                    lvlLine = lvlLine .. "  ·  " .. e.zone
                end
                GameTooltip:AddLine(lvlLine, 0.80, 0.84, 0.90)
            elseif e.zone then
                GameTooltip:AddLine("Zone: " .. e.zone, 0.80, 0.84, 0.90)
            end
            if e.publicNote then
                GameTooltip:AddLine("Note: " .. e.publicNote, 0.95, 0.82, 0.42, true)
            end
            if e.officerNote then
                GameTooltip:AddLine("Officer Note: " .. e.officerNote, 0.54, 0.72, 1.0, true)
            end
            GameTooltip:AddLine(" ")
            if e.isSelf then
                GameTooltip:AddLine("Right-click: Options", 0.45, 0.82, 0.65)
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
            showGuildContextMenu(self._entry, self._roster)
        elseif not self._entry.isSelf then
            Util.PlayUISound("select")
            openDMForGuildMember(self._entry)
        end
    end)

    ui.guildRowPool[idx] = row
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
    for i = 1, #ui.guildRowPool do
        ui.guildRowPool[i]._entry = nil
        ui.guildRowPool[i]._roster = nil
        ui.guildRowPool[i]:Hide()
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

---@param entry TavernKeeperFriendRosterEntry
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

---@param entry TavernKeeperGuildRosterEntry
---@return string
local function formatGuildSubtitle(entry)
    local parts = {}
    if entry.level then
        table.insert(parts, "Lv " .. tostring(entry.level))
    end
    if entry.isOnline then
        if entry.zone then
            table.insert(parts, entry.zone)
        end
    else
        table.insert(parts, "Offline")
    end
    local base = table.concat(parts, " · ")
    local notes = {}
    if entry.publicNote then
        table.insert(notes, "|cffe6c873[" .. entry.publicNote .. "]|r")
    end
    if entry.officerNote then
        table.insert(notes, "|cff7aa2ff[" .. entry.officerNote .. "]|r")
    end
    if #notes > 0 then
        local noteStr = table.concat(notes, " ")
        return (base ~= "") and (base .. "  " .. noteStr) or noteStr
    end
    return base
end

local function updateLayoutAnchors()
    if not ui.listPanel or not ui.broadcastRow or not ui.searchRow or not ui.ignoreRow then
        return
    end
    local isFriends = (state.subTab == "friends")
    local isGuild = (state.subTab == "guild")
    local isIgnore = (state.subTab == "ignore")
    ui.broadcastRow:SetShown(isFriends)
    ui.searchRow:SetShown(isFriends)
    if ui.guildHeaderRow then
        ui.guildHeaderRow:SetShown(isGuild)
    end
    if ui.guildSearchRow then
        ui.guildSearchRow:SetShown(isGuild)
    end
    ui.ignoreRow:SetShown(isIgnore)

    ui.listPanel:ClearAllPoints()
    if isFriends then
        ui.listPanel:SetPoint("TOPLEFT", ui.searchRow, "BOTTOMLEFT", 0, -6)
    elseif isGuild and ui.guildSearchRow then
        ui.listPanel:SetPoint("TOPLEFT", ui.guildSearchRow, "BOTTOMLEFT", 0, -6)
    elseif isIgnore then
        ui.listPanel:SetPoint("TOPLEFT", ui.ignoreRow, "BOTTOMLEFT", 0, -6)
    else
        ui.listPanel:SetPoint("TOPLEFT", ui.subTabBar, "BOTTOMLEFT", 0, -6)
    end
    ui.listPanel:SetPoint("BOTTOMRIGHT", ui.bodyFrame, "BOTTOMRIGHT", 0, 22)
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

    local friendsOnlineCount, friendsTotalCount, inviteCount
    if roster then
        friendsOnlineCount = roster.onlineCount
        friendsTotalCount = roster.totalCount
        local _, _, pendingInv = Actions.GetFriendsSummaryCounts()
        inviteCount = pendingInv
    else
        friendsOnlineCount, friendsTotalCount, inviteCount = Actions.GetFriendsSummaryCounts()
        if invites then
            inviteCount = #invites
        end
    end
    local guildOnlineCount, guildTotalCount, inGuild
    if guildRoster then
        guildOnlineCount = guildRoster.onlineCount
        guildTotalCount = guildRoster.totalCount
        inGuild = guildRoster.inGuild
    elseif Actions.GetGuildSummaryCounts then
        guildOnlineCount, guildTotalCount, inGuild = Actions.GetGuildSummaryCounts()
    else
        guildOnlineCount, guildTotalCount, inGuild = 0, 0, false
    end
    local ignoreCount = ignores and #ignores or (Actions.GetIgnoreCount and Actions.GetIgnoreCount() or 0)

    -- Update sub-tab labels & active state
    Widgets.SetTabActive(ui.subTabButtons.friends, state.subTab == "friends", string.format("Friends (%d)", friendsOnlineCount))
    Widgets.SetTabActive(
        ui.subTabButtons.guild,
        state.subTab == "guild",
        inGuild and string.format("Guild (%d)", guildOnlineCount) or "Guild"
    )
    Widgets.SetTabActive(
        ui.subTabButtons.requests,
        state.subTab == "requests",
        inviteCount > 0 and string.format("Requests |cffffd100(%d)|r", inviteCount) or "Requests (0)"
    )
    Widgets.SetTabActive(ui.subTabButtons.ignore, state.subTab == "ignore", string.format("Ignore (%d)", ignoreCount))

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
        ui.statusBtn._label:SetText("   " .. meta.label)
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
    if ui.guildOfflineToggleBtn and ui.guildOfflineToggleBtn._label then
        ui.guildOfflineToggleBtn._label:SetText(state.guildShowOffline and "Hide Offline" or "Show Offline")
    end

    updateLayoutAnchors()
    hideAllPools()

    local contentW = math.max(220, (ui.scrollFrame:GetWidth() or 360) - 4)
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

                local canInvite = e.isOnline and e.isInWoW and ((e.isBNet and e.gameAccountID ~= nil) or (not e.isBNet and e.playerKey ~= nil))
                local isPinned = e.isPinned and true or false
                local anchorKey = (canInvite and 2 or 0) + (isPinned and 1 or 0)
                if row._lastAnchorKey ~= anchorKey then
                    row._lastAnchorKey = anchorKey
                    row._invBtn:SetShown(canInvite)
                    ---@type Region
                    local rightAnchor = canInvite and row._invBtn or row._dmBtn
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
        if not guildRoster or not guildRoster.inGuild then
            state.lastGuildMotd = nil
            if ui.guildTitleText then
                ui.guildTitleText:SetText("|cff8c96a6Not in a guild|r")
            end
            if ui.guildMotdText then
                ui.guildMotdText:SetText("")
            end
            if ui.guildInviteBtn then
                ui.guildInviteBtn:Hide()
            end
            ui.emptyText:SetText("You are not currently in a guild.")
            ui.emptyText:Show()
            ui.footerText:SetText("No guild")
            ui.hintText:SetText("")
        else
            state.lastGuildMotd = guildRoster.motd
            if ui.guildTitleText then
                local gTitle = guildRoster.guildName and ("|cffffd100<" .. guildRoster.guildName .. ">|r") or "|cffffd100Guild|r"
                local counts = string.format("  |cff55e68a%d|r|cff8c96a6/%d online|r", guildRoster.onlineCount, guildRoster.totalCount)
                ui.guildTitleText:SetText(gTitle .. counts)
            end
            if ui.guildMotdText then
                if guildRoster.motd and guildRoster.motd ~= "" then
                    ui.guildMotdText:SetText("|cff80ff80MOTD:|r " .. guildRoster.motd)
                else
                    ui.guildMotdText:SetText("|cff6e6658No guild message of the day|r")
                end
            end
            if ui.guildInviteBtn then
                ui.guildInviteBtn:SetShown(guildRoster.canInvite and true or false)
            end

            local needle = Util.Trim(state.guildSearchQuery):lower()
            local matchedOnline = {}
            for i = 1, #guildRoster.online do
                if guildMatchesSearch(guildRoster.online[i], needle) then
                    table.insert(matchedOnline, guildRoster.online[i])
                end
            end
            local matchedOffline = {}
            if state.guildShowOffline or needle ~= "" then
                for i = 1, #guildRoster.offline do
                    if guildMatchesSearch(guildRoster.offline[i], needle) then
                        table.insert(matchedOffline, guildRoster.offline[i])
                    end
                end
            end

            local headerIdx = 0
            local rowIdx = 0

            local function renderGuildGroup(title, list)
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
                    local row = getOrCreateGuildRow(rowIdx)
                    row._entry = e
                    row._roster = guildRoster
                    row._altRow = (i % 2 == 0)
                    row._bg:SetColorTexture(row._altRow and 0.11 or 0.08, row._altRow and 0.09 or 0.07, row._altRow and 0.07 or 0.05, 0.55)
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", ui.scrollChild, "TOPLEFT", 0, -yOffset)
                    row:SetWidth(contentW)

                    local stKey = (not e.isOnline) and "offline" or (e.isDND and "dnd" or (e.isAFK and "afk" or "online"))
                    local meta = STATUS_META[stKey]
                    row._dot:SetColorTexture(meta.r, meta.g, meta.b, 1.0)
                    Widgets.SetClassIcon(row._icon, e.class)

                    local titleStr = e.isOnline
                        and Util.ColorizeName(e.name, e.class)
                        or ("|cff8c96a6" .. e.name .. "|r")
                    if e.isOnline and e.isDND then
                        titleStr = titleStr .. " |cfff05454[DND]|r"
                    elseif e.isOnline and e.isAFK then
                        titleStr = titleStr .. " |cfff0b840[AFK]|r"
                    end
                    if e.rankName then
                        titleStr = titleStr .. "  |cff9c8f78· " .. e.rankName .. "|r"
                    end
                    row._nameText:SetText(titleStr)
                    row._subText:SetText(formatGuildSubtitle(e))

                    local showDM = not e.isSelf
                    local showInv = (not e.isSelf) and e.isOnline
                    local anchorKey = (showDM and 2 or 0) + (showInv and 1 or 0)
                    if row._lastAnchorKey ~= anchorKey then
                        row._lastAnchorKey = anchorKey
                        row._dmBtn:SetShown(showDM)
                        row._invBtn:SetShown(showInv)
                        row._nameText:ClearAllPoints()
                        row._nameText:SetPoint("TOPLEFT", row._icon, "TOPRIGHT", 6, -4)
                        row._subText:ClearAllPoints()
                        row._subText:SetPoint("TOPLEFT", row._nameText, "BOTTOMLEFT", 0, -2)
                        if showInv then
                            row._nameText:SetPoint("RIGHT", row._invBtn, "LEFT", -6, 0)
                            row._subText:SetPoint("RIGHT", row._invBtn, "LEFT", -6, 0)
                        elseif showDM then
                            row._nameText:SetPoint("RIGHT", row._dmBtn, "LEFT", -6, 0)
                            row._subText:SetPoint("RIGHT", row._dmBtn, "LEFT", -6, 0)
                        else
                            row._nameText:SetPoint("RIGHT", row, "RIGHT", -8, 0)
                            row._subText:SetPoint("RIGHT", row, "RIGHT", -8, 0)
                        end
                    end

                    row:Show()
                    yOffset = yOffset + ROW_HEIGHT
                end
            end

            renderGuildGroup("ONLINE (" .. #matchedOnline .. ")", matchedOnline)
            renderGuildGroup("OFFLINE (" .. #matchedOffline .. ")", matchedOffline)

            if rowIdx == 0 then
                ui.emptyText:SetText(needle ~= "" and ("No guild members match '" .. Util.Trim(state.guildSearchQuery) .. "'.") or "No online guild members right now.")
                ui.emptyText:Show()
            else
                ui.emptyText:Hide()
            end
            ui.footerText:SetText(string.format("%d online · %d guild members", guildRoster.onlineCount, guildRoster.totalCount))
            ui.hintText:SetText("Click to DM · Right-click for options")
        end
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

    state.lastContentHeight = math.max(1, yOffset)
    ui.scrollChild:SetHeight(state.lastContentHeight)
    local maxScroll = getMaxScroll()
    if ui.scrollFrame:GetVerticalScroll() > maxScroll then
        ui.scrollFrame:SetVerticalScroll(maxScroll)
    end
    updateScrollbar()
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
    if ui.guildSearchBox and ui.guildSearchBox.editBox then
        ui.guildSearchBox.editBox:ClearFocus()
    end
end

function SocialView.OnSizeChanged()
    if not ui.bodyFrame or not ui.bodyFrame:IsShown() or not ui.scrollFrame or not ui.scrollChild then
        return
    end
    local contentW = math.max(220, (ui.scrollFrame:GetWidth() or 360) - 4)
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
    for i = 1, #ui.guildRowPool do
        local r = ui.guildRowPool[i]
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
    updateScrollbar()
end

---@param container Frame
---@param mainFrame Frame
function SocialView.Mount(container, mainFrame)
    if ui.bodyFrame then
        return
    end
    ui.bodyFrame = container
    ui.mainFrame = mainFrame

    -- Top bar: sub-tabs + presence status picker
    local subTabBar = CreateFrame("Frame", nil, container)
    subTabBar:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)
    subTabBar:SetPoint("TOPRIGHT", container, "TOPRIGHT", 0, 0)
    subTabBar:SetHeight(24)
    ui.subTabBar = subTabBar

    local subDefs = {
        { key = "friends", label = "Friends", width = 86 },
        { key = "guild", label = "Guild", width = 74 },
        { key = "requests", label = "Requests", width = 78 },
        { key = "ignore", label = "Ignore", width = 62 },
    }
    local prevTab = nil
    for i = 1, #subDefs do
        local def = subDefs[i]
        local btn = Widgets.CreateTabButton(subTabBar, def.label, function()
            SocialView.SetSubTab(def.key)
        end, { width = def.width, height = 22 })
        if prevTab then
            btn:SetPoint("LEFT", prevTab, "RIGHT", 4, 0)
        else
            btn:SetPoint("LEFT", subTabBar, "LEFT", 0, 0)
        end
        ui.subTabButtons[def.key] = btn
        prevTab = btn
    end

    local ACTION_BTN_WIDTH = 86

    local statusBtn = Widgets.CreateActionButton(subTabBar, "   Online", function(self)
        showStatusMenu(self)
    end)
    statusBtn:SetSize(ACTION_BTN_WIDTH, 22)
    statusBtn:SetPoint("RIGHT", subTabBar, "RIGHT", 0, 0)
    local statusDot = statusBtn:CreateTexture(nil, "OVERLAY")
    statusDot:SetSize(8, 8)
    statusDot:SetPoint("LEFT", statusBtn, "LEFT", 10, 0)
    statusDot:SetColorTexture(STATUS_META.online.r, STATUS_META.online.g, STATUS_META.online.b, 1.0)
    ui.statusDot = statusDot
    Widgets.AttachTooltip(statusBtn, "Presence Status", "Switch your Battle.net status (Online, AFK, DND, or Appear Offline).")
    ui.statusBtn = statusBtn

    -- Row 2 (Friends): Broadcast input + Add Friend button
    local broadcastRow = CreateFrame("Frame", nil, container)
    broadcastRow:SetPoint("TOPLEFT", subTabBar, "BOTTOMLEFT", 0, -6)
    broadcastRow:SetPoint("TOPRIGHT", subTabBar, "BOTTOMRIGHT", 0, -6)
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

    -- Row 3 (Friends): Search + Offline toggle
    local searchRow = CreateFrame("Frame", nil, container)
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

    -- Row 2 (Guild): Guild info + MOTD banner + optional Invite button
    local guildHeaderRow = CreateFrame("Frame", nil, container)
    guildHeaderRow:SetPoint("TOPLEFT", subTabBar, "BOTTOMLEFT", 0, -6)
    guildHeaderRow:SetPoint("TOPRIGHT", subTabBar, "BOTTOMRIGHT", 0, -6)
    guildHeaderRow:SetHeight(34)
    Widgets.StylePanel(guildHeaderRow, Theme.ROW_BG, Theme.BORDER_SUBTLE)
    guildHeaderRow:EnableMouse(true)
    guildHeaderRow:Hide()
    Widgets.AttachTooltip(
        guildHeaderRow,
        "Guild Message of the Day",
        function()
            return state.lastGuildMotd or ""
        end,
        "ANCHOR_BOTTOM"
    )
    ui.guildHeaderRow = guildHeaderRow

    local guildInviteBtn = Widgets.CreateActionButton(guildHeaderRow, "   Invite", showInviteToGuildPrompt)
    guildInviteBtn:SetSize(ACTION_BTN_WIDTH, 22)
    guildInviteBtn:SetPoint("RIGHT", guildHeaderRow, "RIGHT", -5, 0)
    local guildInvIcon = guildInviteBtn:CreateTexture(nil, "OVERLAY")
    guildInvIcon:SetSize(11, 11)
    guildInvIcon:SetPoint("LEFT", guildInviteBtn, "LEFT", 14, 0)
    guildInvIcon:SetTexture("Interface\\PaperDollInfoFrame\\Character-Plus")
    if guildInvIcon.SetDesaturated then
        guildInvIcon:SetDesaturated(true)
    end
    if guildInvIcon.SetVertexColor then
        guildInvIcon:SetVertexColor(1.0, 0.84, 0.20, 1.0)
    end
    guildInviteBtn:Hide()
    Widgets.AttachTooltip(guildInviteBtn, "Invite to Guild", "Invite a player by character name to join your guild.")
    ui.guildInviteBtn = guildInviteBtn

    local guildTitleText = guildHeaderRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    guildTitleText:SetPoint("TOPLEFT", guildHeaderRow, "TOPLEFT", 8, -4)
    guildTitleText:SetPoint("RIGHT", guildInviteBtn, "LEFT", -6, 0)
    guildTitleText:SetJustifyH("LEFT")
    guildTitleText:SetWordWrap(false)
    ui.guildTitleText = guildTitleText

    local guildMotdText = guildHeaderRow:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    guildMotdText:SetPoint("TOPLEFT", guildTitleText, "BOTTOMLEFT", 0, -2)
    guildMotdText:SetPoint("RIGHT", guildInviteBtn, "LEFT", -6, 0)
    guildMotdText:SetJustifyH("LEFT")
    guildMotdText:SetWordWrap(false)
    ui.guildMotdText = guildMotdText

    -- Row 3 (Guild): Search + Offline toggle
    local guildSearchRow = CreateFrame("Frame", nil, container)
    guildSearchRow:SetPoint("TOPLEFT", guildHeaderRow, "BOTTOMLEFT", 0, -6)
    guildSearchRow:SetPoint("TOPRIGHT", guildHeaderRow, "BOTTOMRIGHT", 0, -6)
    guildSearchRow:SetHeight(24)
    guildSearchRow:Hide()
    ui.guildSearchRow = guildSearchRow

    local guildOfflineToggleBtn = Widgets.CreateActionButton(guildSearchRow, "Show Offline", function()
        state.guildShowOffline = not state.guildShowOffline
        SocialView.Refresh()
    end)
    guildOfflineToggleBtn:SetSize(ACTION_BTN_WIDTH, 24)
    guildOfflineToggleBtn:SetPoint("RIGHT", guildSearchRow, "RIGHT", 0, 0)
    ui.guildOfflineToggleBtn = guildOfflineToggleBtn

    ui.guildSearchBox = Widgets.CreateSearchBox(guildSearchRow, "Search guild member, rank, zone, note...", function(text)
        state.guildSearchQuery = text or ""
        SocialView.Refresh()
    end)
    ui.guildSearchBox:SetPoint("TOPLEFT", guildSearchRow, "TOPLEFT", 0, 0)
    ui.guildSearchBox:SetPoint("BOTTOMRIGHT", guildOfflineToggleBtn, "BOTTOMLEFT", -6, 0)

    -- Row 2 (Ignore): Add Ignore input + button
    local ignoreRow = CreateFrame("Frame", nil, container)
    ignoreRow:SetPoint("TOPLEFT", subTabBar, "BOTTOMLEFT", 0, -6)
    ignoreRow:SetPoint("TOPRIGHT", subTabBar, "BOTTOMRIGHT", 0, -6)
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
    local listPanel = CreateFrame("Frame", nil, container)
    Widgets.StylePanel(listPanel, Theme.PANEL_BG, Theme.BORDER_SUBTLE)
    ui.listPanel = listPanel

    local scrollFrame = CreateFrame("ScrollFrame", nil, listPanel)
    scrollFrame:SetPoint("TOPLEFT", listPanel, "TOPLEFT", 4, -4)
    scrollFrame:SetPoint("BOTTOMRIGHT", listPanel, "BOTTOMRIGHT", -16, 4)
    scrollFrame:EnableMouseWheel(true)
    ui.scrollFrame = scrollFrame

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(300, 1)
    scrollFrame:SetScrollChild(scrollChild)
    ui.scrollChild = scrollChild

    ui.scrollTrack = Widgets.CreateScrollbar(listPanel, 10, function(fraction)
        local maxScroll = getMaxScroll()
        scrollFrame:SetVerticalScroll(math.floor((fraction * maxScroll) + 0.5))
        updateScrollbar()
    end)
    ui.scrollTrack:SetPoint("TOPRIGHT", listPanel, "TOPRIGHT", -3, -4)
    ui.scrollTrack:SetPoint("BOTTOMRIGHT", listPanel, "BOTTOMRIGHT", -3, 4)

    scrollFrame:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = getMaxScroll()
        local cur = self:GetVerticalScroll() or 0
        local nextVal = math.max(0, math.min(maxScroll, cur - (delta * ROW_HEIGHT * 2)))
        self:SetVerticalScroll(nextVal)
        updateScrollbar()
    end)

    ui.emptyText = listPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.emptyText:SetPoint("CENTER", scrollFrame, "CENTER", 0, 0)
    ui.emptyText:SetJustifyH("CENTER")
    ui.emptyText:Hide()

    -- Footer bar
    ui.footerText = container:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.footerText:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", 2, 3)
    ui.footerText:SetJustifyH("LEFT")

    ui.hintText = container:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.hintText:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -2, 3)
    ui.hintText:SetJustifyH("RIGHT")

    updateLayoutAnchors()
end
