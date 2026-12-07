---@type string, SquawkerNS
local _, ns = ...

local Theme = ns.Theme
local Util = ns.Util
local Store = ns.Store
local Actions = ns.Actions
local Widgets = ns.Widgets

ns.UI = ns.UI or {}
local UI = ns.UI

---@class SquawkerGuildView
local GuildView = {}
UI.GuildView = GuildView

local ROW_HEIGHT = 38
local HEADER_HEIGHT = 22
local ACTION_BTN_WIDTH = 86

local STATUS_META = {
    online = { label = "Online", hex = "40e87a", r = 0.25, g = 0.91, b = 0.48 },
    afk = { label = "AFK", hex = "f0b840", r = 0.94, g = 0.72, b = 0.25 },
    dnd = { label = "DND", hex = "f05454", r = 0.94, g = 0.33, b = 0.33 },
    offline = { label = "Offline", hex = "808896", r = 0.50, g = 0.53, b = 0.59 },
}

local SORT_OPTIONS = {
    { value = "rank", label = "Rank" },
    { value = "name", label = "Name" },
    { value = "level", label = "Level" },
    { value = "zone", label = "Zone" },
    { value = "lastOnline", label = "Last Online" },
}

local SORT_LABELS = {
    rank = "Rank",
    name = "Name",
    level = "Level",
    zone = "Zone",
    lastOnline = "Last Online",
}

local ui = {
    container = nil,
    mainFrame = nil,
    headerRow = nil,
    titleText = nil,
    motdText = nil,
    inviteBtn = nil,
    subTabBar = nil,
    subTabButtons = {},
    openInChatBtn = nil,
    rosterPane = nil,
    chatPane = nil,
    bankPane = nil,
    infoPane = nil,
    notInGuildPanel = nil,
    notInGuildText = nil,
    searchRow = nil,
    searchBox = nil,
    sortBtn = nil,
    offlineToggleBtn = nil,
    listPanel = nil,
    scrollFrame = nil,
    scrollChild = nil,
    scrollTrack = nil,
    emptyText = nil,
    headerPool = {},
    rowPool = {},
}

local state = {
    guildTab = "roster", -- "roster" | "chat" | "bank" | "info"
    searchQuery = "",
    showOffline = false,
    sortMode = "rank", -- "rank" | "name" | "level" | "zone" | "lastOnline"
    lastMotd = nil,
    lastContentHeight = 1,
    confirmRemoveKey = nil,
    lastRoster = nil,
}

---@param entry SquawkerGuildRosterEntry
---@param needle string
---@return boolean
local function matchesSearch(entry, needle)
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

---@param a SquawkerGuildRosterEntry
---@param b SquawkerGuildRosterEntry
---@return boolean
local function compareEntries(a, b)
    local mode = state.sortMode
    if mode == "name" then
        return (a.nameLower or "") < (b.nameLower or "")
    elseif mode == "level" then
        local la = a.level or 0
        local lb = b.level or 0
        if la ~= lb then
            return la > lb
        end
    elseif mode == "zone" then
        local za = (a.zone or ""):lower()
        local zb = (b.zone or ""):lower()
        if za ~= zb then
            return za < zb
        end
    elseif mode == "lastOnline" then
        local da = a.isOnline and -1 or (a.lastOnlineDays or 99999)
        local db = b.isOnline and -1 or (b.lastOnlineDays or 99999)
        if da ~= db then
            return da < db
        end
    end
    local ra = a.rankIndex or 99
    local rb = b.rankIndex or 99
    if ra ~= rb then
        return ra < rb
    end
    return (a.nameLower or "") < (b.nameLower or "")
end

---@param entry SquawkerGuildRosterEntry
local function openDMForMember(entry)
    if not entry or entry.isSelf or not entry.key then
        return
    end
    if UI.ChatWindow and UI.ChatWindow.OpenDM then
        UI.ChatWindow.OpenDM(entry.key)
    end
end

---@param entry SquawkerGuildRosterEntry
local function inviteMemberToParty(entry)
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

local function refreshParent()
    if UI.SocialView and UI.SocialView.Refresh then
        UI.SocialView.Refresh()
    end
end

---@param entry SquawkerGuildRosterEntry
---@param roster? SquawkerGuildRosterSnapshot
local function showMemberContextMenu(entry, roster)
    if not entry then
        return
    end
    ---@type SquawkerContextMenuItem[]
    local items = {}

    if not entry.isSelf then
        table.insert(items, {
            label = "Direct Message",
            color = Theme.GOLD_HIGHLIGHT,
            onClick = function()
                openDMForMember(entry)
            end,
        })
        if entry.isOnline then
            table.insert(items, {
                label = "Invite to Party",
                onClick = function()
                    inviteMemberToParty(entry)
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
                        refreshParent()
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
                            refreshParent()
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
                            refreshParent()
                        end
                    end)
                end,
            })
        end
    end

    if roster and not entry.isSelf then
        local hasMgmt = roster.canPromote or roster.canDemote or roster.canRemove
        if hasMgmt then
            table.insert(items, { isDivider = true })
        end
        if roster.canPromote and Actions.PromoteGuildMember then
            table.insert(items, {
                label = "Promote",
                onClick = function()
                    if Actions.PromoteGuildMember(entry.fullName or entry.name) then
                        if Actions.RequestGuildRoster then
                            Actions.RequestGuildRoster()
                        end
                        refreshParent()
                    end
                end,
            })
        end
        if roster.canDemote and Actions.DemoteGuildMember then
            table.insert(items, {
                label = "Demote",
                onClick = function()
                    if Actions.DemoteGuildMember(entry.fullName or entry.name) then
                        if Actions.RequestGuildRoster then
                            Actions.RequestGuildRoster()
                        end
                        refreshParent()
                    end
                end,
            })
        end
        if roster.canRemove and Actions.RemoveGuildMember then
            local isConfirming = (state.confirmRemoveKey == entry.key)
            table.insert(items, {
                label = isConfirming and "Confirm Remove from Guild" or "Remove from Guild",
                color = Theme.DANGER,
                onClick = function()
                    if state.confirmRemoveKey ~= entry.key then
                        state.confirmRemoveKey = entry.key
                        Util.Print("Right-click " .. entry.name .. " and choose 'Confirm Remove from Guild' to kick.")
                        return
                    end
                    state.confirmRemoveKey = nil
                    if Actions.RemoveGuildMember(entry.fullName or entry.name, entry.guid) then
                        if Actions.RequestGuildRoster then
                            Actions.RequestGuildRoster()
                        end
                        refreshParent()
                    end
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
                refreshParent()
            end,
        })
    end

    local heading = Util.ColorizeName(entry.name, entry.class)
    if entry.rankName then
        heading = heading .. "  |cff9c8f78(" .. entry.rankName .. ")|r"
    end
    Widgets.ShowContextMenu(heading, items)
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
local function getOrCreateRow(idx)
    local row = ui.rowPool[idx]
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
            openDMForMember(row._entry)
        end
    end)
    dmBtn:SetSize(36, 20)
    dmBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row._dmBtn = dmBtn

    local invBtn = Widgets.CreateActionButton(row, "Inv", function()
        if row._entry then
            inviteMemberToParty(row._entry)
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
            if not e.isOnline and e.lastOnlineText then
                GameTooltip:AddLine("Last online: " .. e.lastOnlineText, 0.65, 0.68, 0.75)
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
            showMemberContextMenu(self._entry, self._roster)
        elseif not self._entry.isSelf then
            Util.PlayUISound("select")
            openDMForMember(self._entry)
        end
    end)

    ui.rowPool[idx] = row
    return row
end

local function hidePools()
    for i = 1, #ui.headerPool do
        ui.headerPool[i]:Hide()
    end
    for i = 1, #ui.rowPool do
        ui.rowPool[i]._entry = nil
        ui.rowPool[i]._roster = nil
        ui.rowPool[i]:Hide()
    end
end

---@param entry SquawkerGuildRosterEntry
---@return string
local function formatSubtitle(entry)
    local parts = {}
    if entry.level then
        table.insert(parts, "Lv " .. tostring(entry.level))
    end
    if entry.isOnline then
        if entry.zone then
            table.insert(parts, entry.zone)
        end
    else
        if entry.lastOnlineText then
            table.insert(parts, "Offline (" .. entry.lastOnlineText .. ")")
        else
            table.insert(parts, "Offline")
        end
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

---@param tab "roster"|"chat"|"bank"|"info"
function GuildView.SetGuildTab(tab)
    if tab ~= "roster" and tab ~= "chat" and tab ~= "bank" and tab ~= "info" then
        tab = "roster"
    end
    local prev = state.guildTab
    state.guildTab = tab
    state.confirmRemoveKey = nil
    if prev == "chat" and tab ~= "chat" and UI.GuildChatTab and UI.GuildChatTab.OnDeactivate then
        UI.GuildChatTab.OnDeactivate()
    end
    if tab == "roster" then
        if ui.scrollFrame then
            ui.scrollFrame:SetVerticalScroll(0)
        end
        if Actions.RequestGuildRoster then
            Actions.RequestGuildRoster()
        end
    elseif tab == "chat" then
        if UI.GuildChatTab and UI.GuildChatTab.OnActivate then
            UI.GuildChatTab.OnActivate()
        end
    elseif tab == "info" then
        if Actions.RequestGuildEventLog then
            Actions.RequestGuildEventLog()
        end
    end
    refreshParent()
end

---@return "roster"|"chat"|"bank"|"info"
function GuildView.GetGuildTab()
    return state.guildTab
end

---@return boolean
function GuildView.IsViewingGuildChat()
    if state.guildTab ~= "chat" or not ui.container then
        return false
    end
    local isVis = ui.container.IsVisible and ui.container:IsVisible() or ui.container:IsShown()
    if not isVis then
        return false
    end
    if UI.MainWindow and UI.MainWindow.IsTabVisible and not UI.MainWindow.IsTabVisible("social") then
        return false
    end
    return true
end

function GuildView.OnGuildChatMessage()
    if GuildView.IsViewingGuildChat() and UI.GuildChatTab and UI.GuildChatTab.Refresh then
        UI.GuildChatTab.Refresh(state.lastRoster)
    end
end

---@param guildRoster? SquawkerGuildRosterSnapshot
---@return string footerText, string hintText
function GuildView.Refresh(guildRoster)
    if not ui.container then
        return "", ""
    end
    state.lastRoster = guildRoster

    if not guildRoster or not guildRoster.inGuild then
        state.lastMotd = nil
        if ui.headerRow then ui.headerRow:Hide() end
        if ui.subTabBar then ui.subTabBar:Hide() end
        if ui.rosterPane then ui.rosterPane:Hide() end
        if ui.chatPane then ui.chatPane:Hide() end
        if ui.bankPane then ui.bankPane:Hide() end
        if ui.infoPane then ui.infoPane:Hide() end
        if ui.notInGuildPanel then ui.notInGuildPanel:Show() end
        return "No guild", ""
    end

    if ui.notInGuildPanel then ui.notInGuildPanel:Hide() end
    if ui.headerRow then ui.headerRow:Show() end
    if ui.subTabBar then ui.subTabBar:Show() end

    state.lastMotd = guildRoster.motd
    if ui.titleText then
        local gTitle = guildRoster.guildName and ("|cffffd100<" .. guildRoster.guildName .. ">|r") or "|cffffd100Guild|r"
        local counts = string.format("  |cff55e68a%d|r|cff8c96a6/%d online|r", guildRoster.onlineCount, guildRoster.totalCount)
        ui.titleText:SetText(gTitle .. counts)
    end
    if ui.motdText then
        if guildRoster.motd and guildRoster.motd ~= "" then
            ui.motdText:SetText("|cff80ff80MOTD:|r " .. guildRoster.motd)
        else
            ui.motdText:SetText("|cff6e6658No guild message of the day|r")
        end
    end
    if ui.inviteBtn then
        ui.inviteBtn:SetShown(guildRoster.canInvite and true or false)
    end

    -- Update Guild sub-tab buttons
    local unreadGuild = 0
    if Store.GetUnread then
        unreadGuild = (Store.GetUnread("channel:Guild") or 0) + (Store.GetUnread("channel:Officer") or 0)
    end
    Widgets.SetTabActive(ui.subTabButtons.roster, state.guildTab == "roster", "Roster")
    Widgets.SetTabActive(
        ui.subTabButtons.chat,
        state.guildTab == "chat",
        unreadGuild > 0 and string.format("Chat |cffffd100(%d)|r", unreadGuild) or "Chat"
    )
    Widgets.SetTabActive(ui.subTabButtons.bank, state.guildTab == "bank", "Bank")
    Widgets.SetTabActive(ui.subTabButtons.info, state.guildTab == "info", "Info")

    local isRoster = (state.guildTab == "roster")
    local isChat = (state.guildTab == "chat")
    local isBank = (state.guildTab == "bank")
    local isInfo = (state.guildTab == "info")

    if ui.rosterPane then ui.rosterPane:SetShown(isRoster) end
    if ui.chatPane then ui.chatPane:SetShown(isChat) end
    if ui.bankPane then ui.bankPane:SetShown(isBank) end
    if ui.infoPane then ui.infoPane:SetShown(isInfo) end
    if ui.openInChatBtn then ui.openInChatBtn:SetShown(isChat) end

    if isChat then
        if UI.GuildChatTab and UI.GuildChatTab.Refresh then
            return UI.GuildChatTab.Refresh(guildRoster)
        end
        return "Guild Chat", ""
    elseif isBank then
        if UI.GuildBankTab and UI.GuildBankTab.Refresh then
            return UI.GuildBankTab.Refresh(guildRoster)
        end
        return "Guild Bank", ""
    elseif isInfo then
        if UI.GuildInfoTab and UI.GuildInfoTab.Refresh then
            return UI.GuildInfoTab.Refresh(guildRoster)
        end
        return "Guild Info", ""
    end

    -- Roster sub-tab
    if ui.offlineToggleBtn and ui.offlineToggleBtn._label then
        ui.offlineToggleBtn._label:SetText(state.showOffline and "Hide Offline" or "Show Offline")
    end
    if ui.sortBtn and ui.sortBtn._label then
        ui.sortBtn._label:SetText(SORT_LABELS[state.sortMode] or "Rank")
    end

    hidePools()
    local contentW = math.max(220, (ui.scrollFrame:GetWidth() or 360) - 4)
    ui.scrollChild:SetWidth(contentW)
    local yOffset = 0

    local needle = Util.Trim(state.searchQuery):lower()
    local matchedOnline = {}
    for i = 1, #guildRoster.online do
        if matchesSearch(guildRoster.online[i], needle) then
            table.insert(matchedOnline, guildRoster.online[i])
        end
    end
    local matchedOffline = {}
    if state.showOffline or needle ~= "" then
        for i = 1, #guildRoster.offline do
            if matchesSearch(guildRoster.offline[i], needle) then
                table.insert(matchedOffline, guildRoster.offline[i])
            end
        end
    end

    table.sort(matchedOnline, compareEntries)
    table.sort(matchedOffline, compareEntries)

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
            local row = getOrCreateRow(rowIdx)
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
            row._subText:SetText(formatSubtitle(e))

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

    renderGroup("ONLINE (" .. #matchedOnline .. ")", matchedOnline)
    renderGroup("OFFLINE (" .. #matchedOffline .. ")", matchedOffline)

    if rowIdx == 0 then
        ui.emptyText:SetText(needle ~= "" and ("No guild members match '" .. Util.Trim(state.searchQuery) .. "'.") or "No online guild members right now.")
        ui.emptyText:Show()
    else
        ui.emptyText:Hide()
    end

    state.lastContentHeight = math.max(1, yOffset)
    ui.scrollChild:SetHeight(state.lastContentHeight)
    local maxScroll = getMaxScroll()
    if ui.scrollFrame:GetVerticalScroll() > maxScroll then
        ui.scrollFrame:SetVerticalScroll(maxScroll)
    end
    updateScrollbar()

    return string.format("%d online · %d guild members", guildRoster.onlineCount, guildRoster.totalCount),
        "Click to DM · Right-click for options"
end

function GuildView.OnActivate()
    if state.guildTab == "chat" and UI.GuildChatTab and UI.GuildChatTab.OnActivate then
        UI.GuildChatTab.OnActivate()
    elseif state.guildTab == "info" and Actions.RequestGuildEventLog then
        Actions.RequestGuildEventLog()
    end
end

function GuildView.OnDeactivate()
    if ui.searchBox and ui.searchBox.editBox then
        ui.searchBox.editBox:ClearFocus()
    end
    if UI.GuildChatTab and UI.GuildChatTab.OnDeactivate then
        UI.GuildChatTab.OnDeactivate()
    end
    if UI.GuildBankTab and UI.GuildBankTab.OnDeactivate then
        UI.GuildBankTab.OnDeactivate()
    end
end

function GuildView.OnSizeChanged()
    if not ui.container or not ui.container:IsShown() then
        return
    end
    if state.guildTab == "roster" and ui.scrollFrame and ui.scrollChild then
        local contentW = math.max(220, (ui.scrollFrame:GetWidth() or 360) - 4)
        ui.scrollChild:SetWidth(contentW)
        for i = 1, #ui.headerPool do
            if ui.headerPool[i]:IsShown() then
                ui.headerPool[i]:SetWidth(contentW)
            end
        end
        for i = 1, #ui.rowPool do
            if ui.rowPool[i]:IsShown() then
                ui.rowPool[i]:SetWidth(contentW)
            end
        end
        updateScrollbar()
    elseif state.guildTab == "chat" and UI.GuildChatTab and UI.GuildChatTab.OnSizeChanged then
        UI.GuildChatTab.OnSizeChanged()
    elseif state.guildTab == "bank" and UI.GuildBankTab and UI.GuildBankTab.OnSizeChanged then
        UI.GuildBankTab.OnSizeChanged()
    elseif state.guildTab == "info" and UI.GuildInfoTab and UI.GuildInfoTab.OnSizeChanged then
        UI.GuildInfoTab.OnSizeChanged()
    end
end

---@param container Frame
---@param mainFrame Frame
function GuildView.Mount(container, mainFrame)
    if ui.container then
        return
    end
    ui.container = container
    ui.mainFrame = mainFrame

    -- Empty state when not in a guild
    local notInGuildPanel = CreateFrame("Frame", nil, container)
    notInGuildPanel:SetAllPoints(container)
    Widgets.StylePanel(notInGuildPanel, Theme.PANEL_BG, Theme.BORDER_SUBTLE)
    notInGuildPanel:Hide()
    local notInGuildText = notInGuildPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    notInGuildText:SetPoint("CENTER", notInGuildPanel, "CENTER", 0, 0)
    notInGuildText:SetText("You are not currently in a guild.")
    ui.notInGuildPanel = notInGuildPanel
    ui.notInGuildText = notInGuildText

    -- Header banner: Guild Name + counts + MOTD + optional Invite button
    local headerRow = CreateFrame("Frame", nil, container)
    headerRow:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)
    headerRow:SetPoint("TOPRIGHT", container, "TOPRIGHT", 0, 0)
    headerRow:SetHeight(34)
    Widgets.StylePanel(headerRow, Theme.ROW_BG, Theme.BORDER_SUBTLE)
    headerRow:EnableMouse(true)
    Widgets.AttachTooltip(
        headerRow,
        "Guild Message of the Day",
        function()
            return state.lastMotd or ""
        end,
        "ANCHOR_BOTTOM"
    )
    ui.headerRow = headerRow

    local inviteBtn = Widgets.CreateActionButton(headerRow, "   Invite", showInviteToGuildPrompt)
    inviteBtn:SetSize(ACTION_BTN_WIDTH, 22)
    inviteBtn:SetPoint("RIGHT", headerRow, "RIGHT", -5, 0)
    local invIcon = inviteBtn:CreateTexture(nil, "OVERLAY")
    invIcon:SetSize(11, 11)
    invIcon:SetPoint("LEFT", inviteBtn, "LEFT", 14, 0)
    invIcon:SetTexture("Interface\\PaperDollInfoFrame\\Character-Plus")
    if invIcon.SetDesaturated then invIcon:SetDesaturated(true) end
    if invIcon.SetVertexColor then invIcon:SetVertexColor(1.0, 0.84, 0.20, 1.0) end
    inviteBtn:Hide()
    Widgets.AttachTooltip(inviteBtn, "Invite to Guild", "Invite a player by character name to join your guild.")
    ui.inviteBtn = inviteBtn

    local titleText = headerRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    titleText:SetPoint("TOPLEFT", headerRow, "TOPLEFT", 8, -4)
    titleText:SetPoint("RIGHT", inviteBtn, "LEFT", -6, 0)
    titleText:SetJustifyH("LEFT")
    titleText:SetWordWrap(false)
    ui.titleText = titleText

    local motdText = headerRow:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    motdText:SetPoint("TOPLEFT", titleText, "BOTTOMLEFT", 0, -2)
    motdText:SetPoint("RIGHT", inviteBtn, "LEFT", -6, 0)
    motdText:SetJustifyH("LEFT")
    motdText:SetWordWrap(false)
    ui.motdText = motdText

    -- Guild sub-tab bar: Roster | Chat | Bank | Info
    local subTabBar = CreateFrame("Frame", nil, container)
    subTabBar:SetPoint("TOPLEFT", headerRow, "BOTTOMLEFT", 0, -5)
    subTabBar:SetPoint("TOPRIGHT", headerRow, "BOTTOMRIGHT", 0, -5)
    subTabBar:SetHeight(22)
    ui.subTabBar = subTabBar

    local subDefs = {
        { key = "roster", label = "Roster", width = 66 },
        { key = "chat", label = "Chat", width = 68 },
        { key = "bank", label = "Bank", width = 58 },
        { key = "info", label = "Info", width = 56 },
    }
    local prevTab = nil
    for i = 1, #subDefs do
        local def = subDefs[i]
        local btn = Widgets.CreateTabButton(subTabBar, def.label, function()
            GuildView.SetGuildTab(def.key)
        end, { width = def.width, height = 20 })
        if prevTab then
            btn:SetPoint("LEFT", prevTab, "RIGHT", 4, 0)
        else
            btn:SetPoint("LEFT", subTabBar, "LEFT", 0, 0)
        end
        ui.subTabButtons[def.key] = btn
        prevTab = btn
    end

    local openInChatBtn = Widgets.CreateActionButton(subTabBar, "Open in Chat", function()
        local ch = (UI.GuildChatTab and UI.GuildChatTab.GetChannel and UI.GuildChatTab.GetChannel()) or "Guild"
        if ns._ChatUI and ns._ChatUI.SelectThread then
            ns._ChatUI.SelectThread("channel:" .. ch)
        end
        if UI.MainWindow and UI.MainWindow.SetTab then
            UI.MainWindow.SetTab("chat")
        end
    end)
    openInChatBtn:SetSize(92, 20)
    openInChatBtn:SetPoint("RIGHT", subTabBar, "RIGHT", 0, 0)
    openInChatBtn:Hide()
    Widgets.AttachTooltip(openInChatBtn, "Open in Chat Tab", "Jump to this channel in the main Chat view.")
    ui.openInChatBtn = openInChatBtn

    -- Content panes anchored below subTabBar
    local function createPane()
        local p = CreateFrame("Frame", nil, container)
        p:SetPoint("TOPLEFT", subTabBar, "BOTTOMLEFT", 0, -5)
        p:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 0, 0)
        p:Hide()
        return p
    end

    -- 1. Roster Pane
    local rosterPane = createPane()
    ui.rosterPane = rosterPane

    local searchRow = CreateFrame("Frame", nil, rosterPane)
    searchRow:SetPoint("TOPLEFT", rosterPane, "TOPLEFT", 0, 0)
    searchRow:SetPoint("TOPRIGHT", rosterPane, "TOPRIGHT", 0, 0)
    searchRow:SetHeight(24)
    ui.searchRow = searchRow

    local offlineToggleBtn = Widgets.CreateActionButton(searchRow, "Show Offline", function()
        state.showOffline = not state.showOffline
        refreshParent()
    end)
    offlineToggleBtn:SetSize(ACTION_BTN_WIDTH, 24)
    offlineToggleBtn:SetPoint("RIGHT", searchRow, "RIGHT", 0, 0)
    ui.offlineToggleBtn = offlineToggleBtn

    local sortBtn = Widgets.CreateActionButton(searchRow, "Rank", function(self)
        Widgets.ShowSelectMenu("Sort Guild Roster", SORT_OPTIONS, state.sortMode, function(val)
            state.sortMode = val
            refreshParent()
        end, { anchor = self })
    end)
    sortBtn:SetSize(84, 24)
    sortBtn:SetPoint("RIGHT", offlineToggleBtn, "LEFT", -4, 0)
    Widgets.AttachDropdownChevron(sortBtn)
    Widgets.AttachTooltip(sortBtn, "Sort Roster", "Sort guild members by Rank, Name, Level, Zone, or Last Online.")
    ui.sortBtn = sortBtn

    ui.searchBox = Widgets.CreateSearchBox(searchRow, "Search member, rank, zone, note...", function(text)
        state.searchQuery = text or ""
        refreshParent()
    end)
    ui.searchBox:SetPoint("TOPLEFT", searchRow, "TOPLEFT", 0, 0)
    ui.searchBox:SetPoint("BOTTOMRIGHT", sortBtn, "BOTTOMLEFT", -4, 0)

    local listPanel = CreateFrame("Frame", nil, rosterPane)
    listPanel:SetPoint("TOPLEFT", searchRow, "BOTTOMLEFT", 0, -5)
    listPanel:SetPoint("BOTTOMRIGHT", rosterPane, "BOTTOMRIGHT", 0, 0)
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

    -- 2. Chat Pane
    local chatPane = createPane()
    ui.chatPane = chatPane
    if UI.GuildChatTab and UI.GuildChatTab.Mount then
        UI.GuildChatTab.Mount(chatPane, mainFrame)
    end

    -- 3. Bank Pane
    local bankPane = createPane()
    ui.bankPane = bankPane
    if UI.GuildBankTab and UI.GuildBankTab.Mount then
        UI.GuildBankTab.Mount(bankPane, mainFrame)
    end

    -- 4. Info Pane
    local infoPane = createPane()
    ui.infoPane = infoPane
    if UI.GuildInfoTab and UI.GuildInfoTab.Mount then
        UI.GuildInfoTab.Mount(infoPane, mainFrame)
    end
end
