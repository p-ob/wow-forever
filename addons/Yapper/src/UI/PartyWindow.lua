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
local MEMBER_CARD_HEIGHT = 48
local LOOT_ROW_HEIGHT = 34
local ROLL_ROW_HEIGHT = 20
local MAX_CHAT_LINES = 140
local MAX_SENT_HISTORY = 25

local RAID_MARKERS = {
    { index = 8, label = "Skull", hex = "f2f2f2" },
    { index = 7, label = "Cross", hex = "ff4d4d" },
    { index = 6, label = "Square", hex = "52c8ff" },
    { index = 5, label = "Moon", hex = "c8d8f0" },
    { index = 4, label = "Triangle", hex = "40ff40" },
    { index = 3, label = "Diamond", hex = "d966ff" },
    { index = 2, label = "Circle", hex = "ff9933" },
    { index = 1, label = "Star", hex = "ffe64d" },
}

local MARKER_BADGE = {
    [1] = "|cffffe64d[Star]|r ",
    [2] = "|cffff9933[Circ]|r ",
    [3] = "|cffd966ff[Dia]|r ",
    [4] = "|cff40ff40[Tri]|r ",
    [5] = "|cffc8d8f0[Moon]|r ",
    [6] = "|cff52c8ff[Sq]|r ",
    [7] = "|cffff4d4d[X]|r ",
    [8] = "|cfff2f2f2[Skull]|r ",
}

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

---@class YapperPartyMemberCard: Button
---@field bg Texture
---@field hoverBg Texture
---@field portraitFrame Frame
---@field portrait Texture
---@field portraitBorders Texture[]
---@field nameText FontString
---@field subText FontString
---@field readyText FontString
---@field member? YapperPartyMember
---@field party? YapperPartyThread

---@class YapperPartyChatRow: Button
---@field text FontString
---@field highlight Texture
---@field hoverBg Texture
---@field divider Texture
---@field senderKey? string
---@field senderName? string
---@field rawText? string
---@field msgRef? YapperPartyMessage
---@field _hoveringLink? boolean
---@field _lastLinkClick? number

---@class YapperPartyLootRow: Button
---@field bg Texture
---@field hoverBg Texture
---@field divider Texture
---@field treeLine Texture
---@field expandLabel FontString
---@field icon Texture
---@field itemText FontString
---@field outcomeText FontString
---@field lootItem? YapperPartyLootItem
---@field rollEntry? YapperPartyLootRoll
---@field isRollSubRow? boolean
---@field _hoveringLink? boolean
---@field _lastLinkClick? number

local ui = {}

local state = {
    partyId = nil,
    activeTab = "chat", -- "chat" | "loot"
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
    sentHistory = {},
    historyIndex = nil,
    historyStash = "",
    confirmLeave = false,
    confirmLeaveToken = 0,
    confirmReset = false,
    confirmResetToken = 0,
    insertLinkHooked = false,
}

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

---@return YapperPartyThread?
local function resolveActiveParty()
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

---@param thread YapperPartyThread
---@return YapperPartyMember[]
local function getSortedRoster(thread)
    ---@type YapperPartyMember[]
    local list = {}
    if thread and type(thread.members) == "table" then
        for _, m in pairs(thread.members) do
            table.insert(list, m)
        end
    end
    table.sort(list, function(a, b)
        local aLeft = (thread.active and a.left) and 1 or 0
        local bLeft = (thread.active and b.left) and 1 or 0
        if aLeft ~= bLeft then
            return aLeft < bLeft
        end
        local aLead = a.isLeader and 0 or (a.isAssistant and 1 or 2)
        local bLead = b.isLeader and 0 or (b.isAssistant and 1 or 2)
        if aLead ~= bLead then
            return aLead < bLead
        end
        return (a.name or a.key) < (b.name or b.key)
    end)
    return list
end

local function getScrollMax(scroll, contentHeight)
    local viewH = (scroll and scroll:GetHeight()) or 1
    return math.max(0, (contentHeight or 1) - viewH)
end

local function updateRosterScrollbar()
    if not ui.rosterScroll or not ui.rosterTrack then
        return
    end
    local viewH = ui.rosterScroll:GetHeight() or 1
    local cur = ui.rosterScroll:GetVerticalScroll() or 0
    Widgets.UpdateScrollbar(ui.rosterTrack, viewH, math.max(viewH, state.rosterContentHeight), cur)
end

local function updateChatScrollbar()
    if not ui.chatScroll or not ui.chatTrack then
        return
    end
    local viewH = ui.chatScroll:GetHeight() or 1
    local cur = ui.chatScroll:GetVerticalScroll() or 0
    local maxScroll = getScrollMax(ui.chatScroll, state.chatContentHeight)
    state.pinnedToBottom = (maxScroll <= 2) or (cur >= (maxScroll - 6))
    if ui.chatJumpBtn then
        ui.chatJumpBtn:SetShown(not state.pinnedToBottom and maxScroll > 20)
    end
    Widgets.UpdateScrollbar(ui.chatTrack, viewH, math.max(viewH, state.chatContentHeight), cur)
end

local function updateLootScrollbar()
    if not ui.lootScroll or not ui.lootTrack then
        return
    end
    local viewH = ui.lootScroll:GetHeight() or 1
    local cur = ui.lootScroll:GetVerticalScroll() or 0
    Widgets.UpdateScrollbar(ui.lootTrack, viewH, math.max(viewH, state.lootContentHeight), cur)
end

---@param text string
local function pushSentHistory(text)
    local trimmed = Util.Trim(text)
    if trimmed == "" then
        return
    end
    local n = #state.sentHistory
    if n > 0 and state.sentHistory[n] == text then
        return
    end
    table.insert(state.sentHistory, text)
    while #state.sentHistory > MAX_SENT_HISTORY do
        table.remove(state.sentHistory, 1)
    end
end

---@param direction integer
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
end

---@param party YapperPartyThread
---@param member YapperPartyMember
local function openMemberContextMenu(party, member)
    local mp = Store.GetPlayer(member.key)
    local isSelf = Util.IsSelfPlayer(member.key, mp)
    local displayName = member.name or member.key
    local heading = Util.ColorizeName(displayName, member.class)

    ---@type YapperContextMenuItem[]
    local items = {}

    if not isSelf then
        table.insert(items, {
            label = "Direct Message (Whisper)",
            onClick = function()
                if ns.UI and ns.UI.ChatWindow then
                    ns.UI.ChatWindow.OpenDM(member.key)
                end
            end,
        })
    end

    table.insert(items, {
        label = "View Profile",
        onClick = function()
            if ns.UI and ns.UI.OpenPlayerProfile then
                ns.UI.OpenPlayerProfile(member.key)
            end
        end,
    })

    if not isSelf then
        table.insert(items, {
            label = "/who Lookup",
            onClick = function()
                Actions.LookupWho(member.key, Store.GetPlayer(member.key), function()
                    PartyWindow.Refresh()
                end)
            end,
        })
        table.insert(items, {
            label = "Inspect Character",
            onClick = function()
                Actions.InspectPlayer(member.key, Store.GetPlayer(member.key))
            end,
        })
    end

    if party.active and not member.left and Actions.CanManageGroup() then
        table.insert(items, { isDivider = true })
        for i = 1, 4 do
            local mk = RAID_MARKERS[i]
            local isCurrent = (member.raidTarget == mk.index)
            table.insert(items, {
                label = (isCurrent and "* " or "   ") .. "Mark: " .. mk.label,
                onClick = function()
                    Actions.SetMemberRaidMarker(member.key, displayName, member.guid, isCurrent and 0 or mk.index)
                end,
            })
        end
        if member.raidTarget and member.raidTarget > 0 then
            table.insert(items, {
                label = "Clear Marker",
                onClick = function()
                    Actions.SetMemberRaidMarker(member.key, displayName, member.guid, 0)
                end,
            })
        end
    end

    if party.active and not member.left and not isSelf and Actions.IsSelfGroupLeader() then
        table.insert(items, { isDivider = true })
        table.insert(items, {
            label = "Promote to Leader",
            color = { 1.00, 0.84, 0.28, 1.0 },
            onClick = function()
                Actions.PromoteMemberToLeader(member.key, displayName, member.guid)
            end,
        })
        if party.isRaid then
            table.insert(items, {
                label = member.isAssistant and "Demote Assistant" or "Promote to Assistant",
                onClick = function()
                    Actions.SetMemberAssistant(member.key, displayName, member.guid, not member.isAssistant)
                end,
            })
        end
        local methodId = Actions.GetPartyLootSettings()
        if methodId == 2 then
            table.insert(items, {
                label = "Set as Master Looter",
                onClick = function()
                    Actions.SetPartyLootMethod(2, displayName)
                end,
            })
        end
    end

    Widgets.ShowContextMenu(heading, items)
end

---@param index integer
---@return YapperPartyMemberCard
local function getOrCreateMemberCard(index)
    local card = state.rosterPool[index]
    if card then
        return card
    end

    card = CreateFrame("Button", nil, ui.rosterChild) --[[@as YapperPartyMemberCard]]
    card:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    card:SetHeight(MEMBER_CARD_HEIGHT)

    local bg = card:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(card)
    bg:SetColorTexture(0.09, 0.08, 0.07, 0.72)
    card.bg = bg

    local hoverBg = card:CreateTexture(nil, "BACKGROUND", nil, 1)
    hoverBg:SetAllPoints(card)
    hoverBg:SetColorTexture(0.75, 0.62, 0.35, 0.14)
    hoverBg:Hide()
    card.hoverBg = hoverBg

    Widgets.AddBorder(card, Theme.BORDER_SUBTLE)

    local portraitFrame = CreateFrame("Frame", nil, card)
    portraitFrame:SetSize(32, 32)
    portraitFrame:SetPoint("LEFT", card, "LEFT", 7, 0)
    local pBg = portraitFrame:CreateTexture(nil, "BACKGROUND")
    pBg:SetAllPoints(portraitFrame)
    Widgets.SetColor(pBg, Theme.CONTROL_BG)
    local portrait = portraitFrame:CreateTexture(nil, "ARTWORK")
    portrait:SetPoint("TOPLEFT", portraitFrame, "TOPLEFT", 1, -1)
    portrait:SetPoint("BOTTOMRIGHT", portraitFrame, "BOTTOMRIGHT", -1, 1)
    local borders = Widgets.AddBorder(portraitFrame, Theme.BORDER)
    card.portraitFrame = portraitFrame
    card.portrait = portrait
    card.portraitBorders = borders

    local readyText = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    readyText:SetPoint("TOPRIGHT", card, "TOPRIGHT", -6, -7)
    readyText:SetJustifyH("RIGHT")
    card.readyText = readyText

    local nameText = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    setWidgetFontSize(nameText, 12)
    nameText:SetPoint("TOPLEFT", portraitFrame, "TOPRIGHT", 7, -1)
    nameText:SetPoint("RIGHT", readyText, "LEFT", -4, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    card.nameText = nameText

    local subText = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    setWidgetFontSize(subText, 11)
    subText:SetPoint("BOTTOMLEFT", portraitFrame, "BOTTOMRIGHT", 7, 1)
    subText:SetPoint("RIGHT", card, "RIGHT", -6, 0)
    subText:SetJustifyH("LEFT")
    subText:SetWordWrap(false)
    card.subText = subText

    card:SetScript("OnEnter", function(self)
        self.hoverBg:Show()
        if GameTooltip and self.member then
            local m = self.member
            local mp = Store.GetPlayer(m.key)
            local friendInfo = Actions.GetFriendInfo(m.key, mp)
            local heading = Util.ColorizeName(m.name or m.key, m.class)
            if m.isLeader then
                heading = "|cffffd100*|r " .. heading
            end
            if friendInfo then
                heading = heading .. " " .. Actions.FormatFriendTag(friendInfo)
            end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(heading, 1, 1, 1)
            if mp then
                GameTooltip:AddLine(Util.FormatPlayerSubtitle(mp), 0.88, 0.84, 0.72)
                if mp.guild and mp.guild ~= "" then
                    GameTooltip:AddLine("<" .. mp.guild .. ">", 0.44, 0.84, 0.54)
                end
            elseif m.level and m.level > 0 then
                GameTooltip:AddLine("Lvl " .. m.level .. (m.class and (" " .. m.class) or ""), 0.88, 0.84, 0.72)
            end
            if friendInfo and friendInfo.note then
                GameTooltip:AddLine("Note: " .. friendInfo.note, 0.92, 0.86, 0.72, true)
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Click: Profile  ·  Right-click: Party & Member Actions", 0.45, 0.82, 0.65)
            GameTooltip:Show()
        end
    end)
    card:SetScript("OnLeave", function(self)
        self.hoverBg:Hide()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    card:SetScript("OnClick", function(self, button)
        if not self.member or not self.party then
            return
        end
        if button == "RightButton" then
            openMemberContextMenu(self.party, self.member)
        else
            if ns.UI and ns.UI.OpenPlayerProfile then
                ns.UI.OpenPlayerProfile(self.member.key)
            end
        end
    end)

    state.rosterPool[index] = card
    return card
end

---@param party YapperPartyThread?
local function renderRoster(party)
    if not ui.rosterChild then
        return
    end
    if not party then
        for i = 1, #state.rosterPool do
            state.rosterPool[i]:Hide()
        end
        ui.rosterEmpty:Show()
        state.rosterContentHeight = 1
        ui.rosterChild:SetHeight(1)
        updateRosterScrollbar()
        return
    end

    local members = getSortedRoster(party)
    if #members == 0 then
        for i = 1, #state.rosterPool do
            state.rosterPool[i]:Hide()
        end
        ui.rosterEmpty:Show()
        state.rosterContentHeight = 1
        ui.rosterChild:SetHeight(1)
        updateRosterScrollbar()
        return
    end

    ui.rosterEmpty:Hide()
    local contentW = math.max(150, (ui.rosterScroll:GetWidth() or (ROSTER_WIDTH - 14)) - 2)
    ui.rosterChild:SetWidth(contentW)

    local yOffset = 2
    for i = 1, #members do
        local m = members[i]
        local card = getOrCreateMemberCard(i)
        local mp = Store.GetPlayer(m.key)
        local isSelf = Util.IsSelfPlayer(m.key, mp)
        local friendInfo = (not isSelf) and Actions.GetFriendInfo(m.key, mp) or nil
        local isDeparted = (party.active and m.left) and true or false
        local isOffline = (not isDeparted) and party.active and ((m.offline == true) or (friendInfo and friendInfo.online == false))

        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", ui.rosterChild, "TOPLEFT", 0, -yOffset)
        card:SetWidth(contentW)
        card.member = m
        card.party = party

        local race = m.race or (mp and mp.race)
        local sex = m.sex or (mp and mp.sex)
        local cls = m.class or (mp and mp.class)
        Widgets.SetRacePortrait(card.portrait, race, sex, cls)
        if card.portrait.SetDesaturated then
            card.portrait:SetDesaturated((isOffline or isDeparted) and true or false)
        end

        local r, g, b = Util.GetClassRGB(cls)
        local borderAlpha = (isOffline or isDeparted) and 0.35 or 0.85
        for j = 1, #card.portraitBorders do
            card.portraitBorders[j]:SetColorTexture(r, g, b, borderAlpha)
        end

        local prefix = ""
        if party.active and m.raidTarget and MARKER_BADGE[m.raidTarget] then
            prefix = prefix .. MARKER_BADGE[m.raidTarget]
        end
        if m.isLeader then
            prefix = prefix .. "|cffffd100[L]|r "
        elseif m.isAssistant then
            prefix = prefix .. "|cffc0d0ff[A]|r "
        end
        local fPip = (not isSelf) and Actions.FormatFriendPip(friendInfo) or ""
        local mName = m.name or m.key
        if isDeparted then
            card.nameText:SetText("|cff7c8798" .. mName .. " (Left)|r")
            card:SetAlpha(0.58)
        elseif isOffline then
            card.nameText:SetText(prefix .. fPip .. "|cff8c96a6" .. mName .. " (Offline)|r")
            card:SetAlpha(0.68)
        else
            local youTag = isSelf and " |cff8c96a6(You)|r" or ""
            card.nameText:SetText(prefix .. fPip .. Util.ColorizeName(mName, cls) .. youTag)
            card:SetAlpha(1.0)
        end

        local subParts = {}
        local lvl = m.level or (mp and mp.level)
        if lvl and lvl > 0 then
            table.insert(subParts, "Lvl " .. lvl)
        end
        local classLabel = (mp and mp.localizedClass) or cls
        if classLabel and classLabel ~= "" then
            table.insert(subParts, classLabel)
        end
        if mp and mp.guild and mp.guild ~= "" then
            table.insert(subParts, "|cff6fd68a<" .. mp.guild .. ">|r")
        end
        if #subParts == 0 then
            table.insert(subParts, party.active and "In group" or "Party member")
        end
        card.subText:SetText("|cff8c96a6" .. table.concat(subParts, " · ") .. "|r")

        local rState = party.active and Store.GetMemberReadyState(m.key) or nil
        if rState == "ready" then
            card.readyText:SetText("|cff40ff40OK|r")
        elseif rState == "notready" then
            card.readyText:SetText("|cffff4d4dX|r")
        elseif rState == "waiting" then
            card.readyText:SetText("|cffffd100...|r")
        else
            card.readyText:SetText("")
        end

        card:Show()
        yOffset = yOffset + MEMBER_CARD_HEIGHT + 3
    end

    for i = #members + 1, #state.rosterPool do
        state.rosterPool[i].member = nil
        state.rosterPool[i].party = nil
        state.rosterPool[i]:Hide()
    end

    state.rosterContentHeight = math.max(1, yOffset + 2)
    ui.rosterChild:SetHeight(state.rosterContentHeight)
    local maxScroll = getScrollMax(ui.rosterScroll, state.rosterContentHeight)
    if (ui.rosterScroll:GetVerticalScroll() or 0) > maxScroll then
        ui.rosterScroll:SetVerticalScroll(maxScroll)
    end
    updateRosterScrollbar()
end

---@param row YapperPartyChatRow
local function openPartyChatRowMenu(row)
    local senderKey = row.senderKey
    if not senderKey then
        return
    end
    local p = Store.GetPlayer(senderKey)
    local displayName = row.senderName or (p and p.name) or senderKey
    local isSelf = Util.IsSelfPlayer(senderKey, p)
    local cleanCopy = Util.StripChatFormatting(tostring(row.rawText or ""))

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
    if not isSelf then
        table.insert(items, {
            label = "Direct Message (Whisper)",
            onClick = function()
                if ns.UI and ns.UI.ChatWindow then
                    ns.UI.ChatWindow.OpenDM(senderKey)
                end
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
    table.insert(items, { isDivider = true })
    table.insert(items, {
        label = "Echo to Blizzard Chat (Report)",
        onClick = function()
            Actions.EchoChatLink(senderKey, Store.GetPlayer(senderKey), row.msgRef --[[@as YapperMessage?]])
        end,
    })
    Widgets.ShowContextMenu(Util.ColorizeName(displayName, p and p.class or nil), items)
end

---@param index integer
---@return YapperPartyChatRow
local function getOrCreateChatRow(index)
    local row = state.chatPool[index]
    if row then
        return row
    end

    row = CreateFrame("Button", nil, ui.chatChild) --[[@as YapperPartyChatRow]]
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
                elseif ns.UI and ns.UI.ChatWindow then
                    ns.UI.ChatWindow.OpenDM(pKey)
                end
            end
        end,
    })
    row:SetScript("OnClick", function(self, button)
        if self._lastLinkClick and (GetTime() - self._lastLinkClick) < 0.1 then
            return
        end
        if button == "RightButton" and self.senderKey then
            openPartyChatRowMenu(self)
        end
    end)

    state.chatPool[index] = row
    return row
end

---@param party YapperPartyThread?
local function renderChatTab(party)
    if not ui.chatChild then
        return
    end
    local fontSize = Store.GetChatFontSize()
    local contentW = math.max(180, (ui.chatScroll:GetWidth() or 380) - 4)
    ui.chatChild:SetWidth(contentW)

    if party and party.active then
        ui.composeReadOnly:Hide()
        ui.composeInputWrap:Show()
        local gLabel = party.isRaid and "Raid" or "Party"
        ui.composePlaceholder:SetText("Message " .. gLabel .. " (Enter to send)...")
        ui.composePlaceholder:SetShown((ui.composeInput:GetText() or "") == "")
    else
        ui.composeInput:ClearFocus()
        ui.composeInputWrap:Hide()
        ui.composeReadOnly:Show()
        ui.composeReadOnlyText:SetText(party and "Archived party — read-only chat history" or "Join a party to send group messages")
    end

    local msgs = (party and party.messages) or {}
    local needle = Util.Trim(state.chatSearchQuery):lower()
    local matched = {}
    for i = 1, #msgs do
        local m = msgs[i]
        local body = tostring(m.m or "")
        if needle == "" or body:lower():find(needle, 1, true) or (m.senderName or ""):lower():find(needle, 1, true) then
            table.insert(matched, m)
        end
    end

    if #matched == 0 then
        for i = 1, #state.chatPool do
            state.chatPool[i]:Hide()
        end
        ui.chatEmpty:SetText(party and "No party messages yet." or "You are not currently in a party.")
        ui.chatEmpty:Show()
        state.chatContentHeight = 1
        ui.chatChild:SetHeight(1)
        ui.chatScroll:SetVerticalScroll(0)
        updateChatScrollbar()
        return
    end

    ui.chatEmpty:Hide()
    local startIdx = math.max(1, #matched - MAX_CHAT_LINES + 1)
    local yOffset = 2
    local poolIdx = 0

    for i = startIdx, #matched do
        poolIdx = poolIdx + 1
        local m = matched[i]
        local row = getOrCreateChatRow(poolIdx)
        local tsPrefix = Util.FormatChatTimestampPrefix(m.t)
        local sp = Store.GetPlayer(m.senderKey)
        local coloredSender = Util.ColorizeName(m.senderName or m.senderKey, m.senderClass)
        local isSelf = Util.IsSelfPlayer(m.senderKey, sp)
        local senderLink = isSelf
            and coloredSender
            or string.format("|Hyapperplayer:%s|h%s|h", m.senderKey, coloredSender)
        local body = tostring(m.m or "")
        local linkified = Util.LinkifyURLs(body)
        local msgText, isMatch = Util.HighlightText(linkified, state.chatSearchQuery, "ffd84d")
        local tag = (m.chatType == "Instance" or m.chatType == "Raid")
            and ("|cff" .. (ns.CHANNEL_COLORS[m.chatType] or "ff7f00") .. "[" .. m.chatType .. "]|r ")
            or ""

        setWidgetFontSize(row.text, fontSize)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", ui.chatChild, "TOPLEFT", 0, -yOffset)
        row:SetWidth(contentW)
        row.text:SetWidth(contentW - 8)
        row.text:SetText(string.format("%s%s%s: %s", tsPrefix, tag, senderLink, msgText))
        row.highlight:SetShown(isMatch)
        row.senderKey = m.senderKey
        row.senderName = m.senderName or m.senderKey
        row.rawText = body
        row.msgRef = m

        local textH = row.text:GetStringHeight()
        if not textH or textH < fontSize then
            textH = fontSize + 2
        end
        local rowH = math.ceil(textH) + 8
        row:SetHeight(rowH)
        row.divider:SetShown(i < #matched)
        row:Show()
        yOffset = yOffset + rowH
    end

    for i = poolIdx + 1, #state.chatPool do
        state.chatPool[i].senderKey = nil
        state.chatPool[i].msgRef = nil
        state.chatPool[i]:Hide()
    end

    state.chatContentHeight = math.max(1, yOffset + 2)
    ui.chatChild:SetHeight(state.chatContentHeight)
    local maxScroll = getScrollMax(ui.chatScroll, state.chatContentHeight)
    if state.pinnedToBottom then
        ui.chatScroll:SetVerticalScroll(maxScroll)
    elseif (ui.chatScroll:GetVerticalScroll() or 0) > maxScroll then
        ui.chatScroll:SetVerticalScroll(maxScroll)
    end
    updateChatScrollbar()
end

---@param rollType? string
---@param rollVal? integer
---@return string
local function formatRollBadge(rollType, rollVal)
    local numStr = rollVal and (" " .. tostring(rollVal)) or ""
    if rollType == "need" then
        return "|cff40ff40Need" .. numStr .. "|r"
    elseif rollType == "greed" then
        return "|cffffd100Greed" .. numStr .. "|r"
    elseif rollType == "disenchant" then
        return "|cffc080ffDE" .. numStr .. "|r"
    elseif rollType == "transmog" then
        return "|cffff80ffTmog" .. numStr .. "|r"
    elseif rollType == "pass" then
        return "|cff7c8798Passed|r"
    elseif rollType == "all_passed" then
        return "|cff7c8798All Passed|r"
    end
    return "|cff9aa4b4Looted|r"
end

---@param item YapperPartyLootItem
local function openLootItemContextMenu(item)
    ---@type YapperContextMenuItem[]
    local items = {
        {
            label = "Copy Item Name",
            onClick = function()
                if ns.UI and ns.UI.CopyDialog then
                    ns.UI.CopyDialog.Show(item.itemName or Util.StripChatFormatting(item.itemLink), "Copy Item Name (Ctrl+C)")
                end
            end,
        },
    }
    local party = resolveActiveParty()
    if party and party.active and item.itemLink and item.itemLink ~= "" then
        table.insert(items, {
            label = "Insert Link into Party Chat",
            onClick = function()
                state.activeTab = "chat"
                PartyWindow.Refresh()
                if ui.composeInput and ui.composeInputWrap:IsShown() then
                    ui.composeInput:SetFocus()
                    ui.composeInput:Insert(item.itemLink .. " ")
                    ui.composePlaceholder:Hide()
                end
            end,
        })
    end
    if item.winnerKey then
        table.insert(items, {
            label = "View Winner Profile",
            onClick = function()
                if ns.UI and ns.UI.OpenPlayerProfile then
                    ns.UI.OpenPlayerProfile(item.winnerKey)
                end
            end,
        })
    end
    Widgets.ShowContextMenu(item.itemName or "Loot Item", items)
end

---@param index integer
---@return YapperPartyLootRow
local function getOrCreateLootRow(index)
    local row = state.lootPool[index]
    if row then
        return row
    end

    row = CreateFrame("Button", nil, ui.lootChild) --[[@as YapperPartyLootRow]]
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    bg:SetColorTexture(0, 0, 0, 0)
    row.bg = bg

    local hoverBg = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    hoverBg:SetAllPoints(row)
    hoverBg:SetColorTexture(0.75, 0.62, 0.35, 0.12)
    hoverBg:Hide()
    row.hoverBg = hoverBg

    local treeLine = row:CreateTexture(nil, "ARTWORK")
    treeLine:SetSize(1, ROLL_ROW_HEIGHT)
    treeLine:SetPoint("LEFT", row, "LEFT", 14, 0)
    Widgets.SetColor(treeLine, Theme.BORDER_SUBTLE)
    treeLine:Hide()
    row.treeLine = treeLine

    local expandLabel = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    expandLabel:SetPoint("LEFT", row, "LEFT", 4, 0)
    expandLabel:SetWidth(12)
    expandLabel:SetJustifyH("CENTER")
    expandLabel:SetTextColor(0.84, 0.76, 0.56)
    row.expandLabel = expandLabel

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    icon:SetPoint("LEFT", row, "LEFT", 18, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local outcomeText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    setWidgetFontSize(outcomeText, 11)
    outcomeText:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    outcomeText:SetJustifyH("RIGHT")
    outcomeText:SetWordWrap(false)
    row.outcomeText = outcomeText

    local itemText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    setWidgetFontSize(itemText, 12)
    itemText:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    itemText:SetPoint("RIGHT", outcomeText, "LEFT", -8, 0)
    itemText:SetJustifyH("LEFT")
    itemText:SetWordWrap(false)
    row.itemText = itemText

    local divider = row:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 4, 0)
    divider:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, 0)
    divider:SetHeight(1)
    Widgets.SetColor(divider, Theme.DIVIDER)
    row.divider = divider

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
    Widgets.AttachChatHyperlinks(row)

    row:SetScript("OnClick", function(self, button)
        if self._lastLinkClick and (GetTime() - self._lastLinkClick) < 0.1 then
            return
        end
        if self.isRollSubRow and self.rollEntry then
            if self.rollEntry.playerKey and ns.UI and ns.UI.OpenPlayerProfile then
                ns.UI.OpenPlayerProfile(self.rollEntry.playerKey)
            end
            return
        end
        if not self.lootItem then
            return
        end
        if button == "RightButton" then
            openLootItemContextMenu(self.lootItem)
        elseif self.lootItem.rolls and #self.lootItem.rolls > 0 then
            state.expandedLoot[self.lootItem.id] = not state.expandedLoot[self.lootItem.id]
            PartyWindow.Refresh()
        end
    end)

    state.lootPool[index] = row
    return row
end

---@param party YapperPartyThread?
local function renderLootTab(party)
    if not ui.lootChild then
        return
    end
    local filter = QUALITY_FILTERS[state.lootFilterIndex] or QUALITY_FILTERS[1]
    local items = party and Store.GetPartyLoot(party.id, filter.minQ) or {}

    if #items == 0 then
        for i = 1, #state.lootPool do
            state.lootPool[i]:Hide()
        end
        ui.lootEmpty:SetText(
            party
                and ("No " .. filter.label .. " drops recorded in this run yet.\nClick the quality filter above to view all loot.")
                or "Join a party to track drops and Need/Greed rolls."
        )
        ui.lootEmpty:Show()
        state.lootContentHeight = 1
        ui.lootChild:SetHeight(1)
        ui.lootScroll:SetVerticalScroll(0)
        updateLootScrollbar()
        return
    end

    ui.lootEmpty:Hide()
    local contentW = math.max(180, (ui.lootScroll:GetWidth() or 380) - 4)
    ui.lootChild:SetWidth(contentW)

    local yOffset = 2
    local poolIdx = 0

    for i = 1, #items do
        local item = items[i]
        local rolls = item.rolls or {}
        local hasRolls = #rolls > 0
        local isExpanded = hasRolls and (state.expandedLoot[item.id] == true)

        poolIdx = poolIdx + 1
        local row = getOrCreateLootRow(poolIdx)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", ui.lootChild, "TOPLEFT", 0, -yOffset)
        row:SetWidth(contentW)
        row:SetHeight(LOOT_ROW_HEIGHT)
        row.isRollSubRow = false
        row.lootItem = item
        row.rollEntry = nil

        row.bg:SetColorTexture(isExpanded and 0.22 or 0, isExpanded and 0.16 or 0, isExpanded and 0.10 or 0, isExpanded and 0.45 or 0)
        row.treeLine:Hide()
        row.expandLabel:Show()
        row.expandLabel:SetText(hasRolls and (isExpanded and "v" or ">") or "·")

        local tex = item.icon
        if not tex and item.itemID and C_Item and C_Item.GetItemIconByID then
            tex = C_Item.GetItemIconByID(item.itemID)
        end
        row.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.icon:Show()

        row.itemText:ClearAllPoints()
        row.itemText:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.itemText:SetPoint("RIGHT", row.outcomeText, "LEFT", -8, 0)
        local qtyTag = (item.quantity and item.quantity > 1) and (" |cffb8ae99x" .. item.quantity .. "|r") or ""
        local tsTag = "|cff7c8798[" .. Util.FormatMessageTimestamp(item.t) .. "]|r "
        row.itemText:SetText(tsTag .. (item.itemLink or item.itemName or "Item") .. qtyTag)

        if item.pending then
            local rollCountStr = hasRolls and (" (" .. #rolls .. ")") or ""
            row.outcomeText:SetText("|cffffd100Rolling..." .. rollCountStr .. "|r")
        elseif item.allPassed then
            row.outcomeText:SetText(formatRollBadge("all_passed"))
        elseif item.winnerName then
            local winnerColored = Util.ColorizeName(item.winnerName, item.winnerClass)
            local rollBadge = formatRollBadge(item.winnerRollType, item.winnerRoll)
            row.outcomeText:SetText(winnerColored .. "  " .. rollBadge)
        else
            row.outcomeText:SetText("|cff8c96a6Dropped|r")
        end

        row.divider:SetShown(not isExpanded and i < #items)
        row:Show()
        yOffset = yOffset + LOOT_ROW_HEIGHT

        if isExpanded then
            for j = 1, #rolls do
                local r = rolls[j]
                poolIdx = poolIdx + 1
                local sub = getOrCreateLootRow(poolIdx)
                sub:ClearAllPoints()
                sub:SetPoint("TOPLEFT", ui.lootChild, "TOPLEFT", 0, -yOffset)
                sub:SetWidth(contentW)
                sub:SetHeight(ROLL_ROW_HEIGHT)
                sub.isRollSubRow = true
                sub.lootItem = item
                sub.rollEntry = r

                sub.bg:SetColorTexture(0.08, 0.07, 0.06, 0.55)
                sub.treeLine:Show()
                sub.expandLabel:Hide()
                sub.icon:Hide()

                sub.itemText:ClearAllPoints()
                sub.itemText:SetPoint("LEFT", sub, "LEFT", 24, 0)
                sub.itemText:SetPoint("RIGHT", sub.outcomeText, "LEFT", -8, 0)
                local winStar = r.isWinner and "|cffffd100*|r " or "  "
                sub.itemText:SetText(winStar .. Util.ColorizeName(r.playerName, r.playerClass))
                sub.outcomeText:SetText(formatRollBadge(r.rollType, r.roll))
                sub.divider:SetShown(j == #rolls and i < #items)
                sub:Show()
                yOffset = yOffset + ROLL_ROW_HEIGHT
            end
        end
    end

    for i = poolIdx + 1, #state.lootPool do
        state.lootPool[i].lootItem = nil
        state.lootPool[i].rollEntry = nil
        state.lootPool[i]:Hide()
    end

    state.lootContentHeight = math.max(1, yOffset + 2)
    ui.lootChild:SetHeight(state.lootContentHeight)
    local maxScroll = getScrollMax(ui.lootScroll, state.lootContentHeight)
    if (ui.lootScroll:GetVerticalScroll() or 0) > maxScroll then
        ui.lootScroll:SetVerticalScroll(maxScroll)
    end
    updateLootScrollbar()
end

local function sendFromPartyCompose()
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

    local party = resolveActiveParty()
    if not party or not party.active then
        Util.Print("You are no longer in an active group.")
        return false
    end

    local instanceCat = LE_PARTY_CATEGORY_INSTANCE or (Enum and Enum.PartyCategory and Enum.PartyCategory.Instance) or 2
    local sent = false
    if IsInGroup and IsInGroup(instanceCat) then
        sent = Actions.SendChat(text, "INSTANCE_CHAT")
    elseif IsInRaid and IsInRaid() then
        sent = Actions.SendChat(text, "RAID")
    elseif IsInGroup and IsInGroup() then
        sent = Actions.SendChat(text, "PARTY")
    end

    if sent then
        pushSentHistory(text)
        state.historyIndex = nil
        state.historyStash = ""
        ui.composeInput:SetText("")
        ui.composePlaceholder:Show()
        state.pinnedToBottom = true
    end
    return false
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
            local _, methodLabel, _, threshLabel, threshHex = Actions.GetPartyLootSettings()
            ui.statusTitle:SetText(string.format("|cff40ff40[LIVE]|r %s  ·  |cffffd100%s|r  |cff8c96a6(%d)|r", groupType, party.title or groupType, activeCount))
            ui.statusSub:SetText(string.format("|cff9aa4b4Loot:|r |cfff2e6cc%s|r  |cff5e6775(|r|cff%s%s|r|cff5e6775)|r", methodLabel, threshHex, threshLabel))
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
    local party = resolveActiveParty()
    updateHeaderAndLeaderBar(party)
    updateTabVisuals(party)
    renderRoster(party)
    if state.activeTab == "chat" then
        renderChatTab(party)
    else
        renderLootTab(party)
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
                { label = "Cancel Countdown", color = { 0.95, 0.46, 0.42, 1.0 }, onClick = function() Actions.DoPullCountdown(0) end },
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

    -- Left Column: Member Roster Cards
    local rosterWrap = CreateFrame("Frame", nil, body)
    rosterWrap:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    rosterWrap:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
    rosterWrap:SetWidth(ROSTER_WIDTH)
    Widgets.StylePanel(rosterWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    local rosterHeader = rosterWrap:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rosterHeader:SetPoint("TOPLEFT", rosterWrap, "TOPLEFT", 8, -6)
    rosterHeader:SetText("MEMBERS")
    rosterHeader:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])

    ui.rosterScroll = CreateFrame("ScrollFrame", nil, rosterWrap)
    ui.rosterScroll:SetPoint("TOPLEFT", rosterWrap, "TOPLEFT", 4, -22)
    ui.rosterScroll:SetPoint("BOTTOMRIGHT", rosterWrap, "BOTTOMRIGHT", -10, 4)
    ui.rosterScroll:EnableMouseWheel(true)

    ui.rosterChild = CreateFrame("Frame", nil, ui.rosterScroll)
    ui.rosterChild:SetSize(ROSTER_WIDTH - 16, 1)
    ui.rosterScroll:SetScrollChild(ui.rosterChild)

    ui.rosterTrack = Widgets.CreateScrollbar(rosterWrap, 5, function(ratio)
        ui.rosterScroll:SetVerticalScroll(ratio * getScrollMax(ui.rosterScroll, state.rosterContentHeight))
        updateRosterScrollbar()
    end)
    ui.rosterTrack:SetPoint("TOPRIGHT", rosterWrap, "TOPRIGHT", -2, -22)
    ui.rosterTrack:SetPoint("BOTTOMRIGHT", rosterWrap, "BOTTOMRIGHT", -2, 4)

    ui.rosterScroll:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = getScrollMax(self, state.rosterContentHeight)
        if maxScroll <= 0 then
            return
        end
        local nextScroll = math.max(0, math.min(maxScroll, (self:GetVerticalScroll() or 0) - (delta * 36)))
        self:SetVerticalScroll(nextScroll)
        updateRosterScrollbar()
    end)

    ui.rosterEmpty = rosterWrap:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.rosterEmpty:SetPoint("CENTER", ui.rosterScroll, "CENTER", 0, 0)
    ui.rosterEmpty:SetText("No party members")
    ui.rosterEmpty:Hide()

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

    -- Chat Tab Pane
    local chatPane = CreateFrame("Frame", nil, rightPane)
    chatPane:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, -4)
    chatPane:SetPoint("BOTTOMRIGHT", rightPane, "BOTTOMRIGHT", 0, 0)
    ui.chatPane = chatPane

    local composeBar = CreateFrame("Frame", nil, chatPane)
    composeBar:SetPoint("BOTTOMLEFT", chatPane, "BOTTOMLEFT", 0, 0)
    composeBar:SetPoint("BOTTOMRIGHT", chatPane, "BOTTOMRIGHT", 0, 0)
    composeBar:SetHeight(28)

    ui.composeInputWrap = CreateFrame("Frame", nil, composeBar)
    ui.composeInputWrap:SetAllPoints(composeBar)
    Widgets.StylePanel(ui.composeInputWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    ui.composeInput = CreateFrame("EditBox", nil, ui.composeInputWrap)
    ui.composeInput:SetPoint("TOPLEFT", ui.composeInputWrap, "TOPLEFT", 7, -1)
    ui.composeInput:SetPoint("BOTTOMRIGHT", ui.composeInputWrap, "BOTTOMRIGHT", -7, 1)
    ui.composeInput:SetFontObject("GameFontHighlight")
    setWidgetFontSize(ui.composeInput, Store.GetChatFontSize())
    ui.composeInput:SetAutoFocus(false)
    ui.composeInput:SetMaxLetters(255)
    if ui.composeInput.SetAltArrowKeyMode then
        ui.composeInput:SetAltArrowKeyMode(false)
    end

    ui.composePlaceholder = ui.composeInputWrap:CreateFontString(nil, "OVERLAY", "GameFontDisable")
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
            ChatFrame_OpenChat(text)
            return
        end
        if userInput then
            state.historyIndex = nil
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
        local handedOff = sendFromPartyCompose()
        if not handedOff then
            self:ClearFocus()
        end
    end)

    ui.composeReadOnly = CreateFrame("Frame", nil, composeBar)
    ui.composeReadOnly:SetAllPoints(composeBar)
    Widgets.StylePanel(ui.composeReadOnly, Theme.TAB_IDLE, Theme.BORDER_SUBTLE)
    ui.composeReadOnly:Hide()

    ui.composeReadOnlyText = ui.composeReadOnly:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.composeReadOnlyText:SetPoint("LEFT", ui.composeReadOnly, "LEFT", 8, 0)
    ui.composeReadOnlyText:SetPoint("RIGHT", ui.composeReadOnly, "RIGHT", -8, 0)
    ui.composeReadOnlyText:SetJustifyH("CENTER")

    local chatWrap = CreateFrame("Frame", nil, chatPane)
    chatWrap:SetPoint("TOPLEFT", chatPane, "TOPLEFT", 0, 0)
    chatWrap:SetPoint("BOTTOMRIGHT", composeBar, "TOPRIGHT", 0, 5)
    Widgets.StylePanel(chatWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    ui.chatScroll = CreateFrame("ScrollFrame", nil, chatWrap)
    ui.chatScroll:SetPoint("TOPLEFT", chatWrap, "TOPLEFT", 2, -2)
    ui.chatScroll:SetPoint("BOTTOMRIGHT", chatWrap, "BOTTOMRIGHT", -10, 2)
    ui.chatScroll:EnableMouseWheel(true)

    ui.chatChild = CreateFrame("Frame", nil, ui.chatScroll)
    ui.chatChild:SetSize(380, 1)
    ui.chatScroll:SetScrollChild(ui.chatChild)

    ui.chatTrack = Widgets.CreateScrollbar(chatWrap, 6, function(ratio)
        ui.chatScroll:SetVerticalScroll(ratio * getScrollMax(ui.chatScroll, state.chatContentHeight))
        updateChatScrollbar()
    end)
    ui.chatTrack:SetPoint("TOPRIGHT", chatWrap, "TOPRIGHT", -2, -2)
    ui.chatTrack:SetPoint("BOTTOMRIGHT", chatWrap, "BOTTOMRIGHT", -2, 2)

    ui.chatScroll:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = getScrollMax(self, state.chatContentHeight)
        if maxScroll <= 0 then
            return
        end
        local nextScroll = math.max(0, math.min(maxScroll, (self:GetVerticalScroll() or 0) - (delta * 40)))
        self:SetVerticalScroll(nextScroll)
        updateChatScrollbar()
    end)

    ui.chatJumpBtn = Widgets.CreateActionButton(chatWrap, "v Latest", function()
        state.pinnedToBottom = true
        ui.chatScroll:SetVerticalScroll(getScrollMax(ui.chatScroll, state.chatContentHeight))
        updateChatScrollbar()
    end)
    ui.chatJumpBtn:SetSize(64, 19)
    ui.chatJumpBtn:SetPoint("BOTTOMRIGHT", ui.chatScroll, "BOTTOMRIGHT", -4, 4)
    ui.chatJumpBtn:SetFrameLevel((ui.chatScroll:GetFrameLevel() or 1) + 6)
    ui.chatJumpBtn:Hide()

    ui.chatEmpty = chatWrap:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.chatEmpty:SetPoint("CENTER", ui.chatScroll, "CENTER", 0, 0)
    ui.chatEmpty:Hide()

    -- Loot Tab Pane
    local lootPane = CreateFrame("Frame", nil, rightPane)
    lootPane:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, -4)
    lootPane:SetPoint("BOTTOMRIGHT", rightPane, "BOTTOMRIGHT", 0, 0)
    Widgets.StylePanel(lootPane, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)
    lootPane:Hide()
    ui.lootPane = lootPane

    ui.lootScroll = CreateFrame("ScrollFrame", nil, lootPane)
    ui.lootScroll:SetPoint("TOPLEFT", lootPane, "TOPLEFT", 2, -2)
    ui.lootScroll:SetPoint("BOTTOMRIGHT", lootPane, "BOTTOMRIGHT", -10, 2)
    ui.lootScroll:EnableMouseWheel(true)

    ui.lootChild = CreateFrame("Frame", nil, ui.lootScroll)
    ui.lootChild:SetSize(380, 1)
    ui.lootScroll:SetScrollChild(ui.lootChild)

    ui.lootTrack = Widgets.CreateScrollbar(lootPane, 6, function(ratio)
        ui.lootScroll:SetVerticalScroll(ratio * getScrollMax(ui.lootScroll, state.lootContentHeight))
        updateLootScrollbar()
    end)
    ui.lootTrack:SetPoint("TOPRIGHT", lootPane, "TOPRIGHT", -2, -2)
    ui.lootTrack:SetPoint("BOTTOMRIGHT", lootPane, "BOTTOMRIGHT", -2, 2)

    ui.lootScroll:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = getScrollMax(self, state.lootContentHeight)
        if maxScroll <= 0 then
            return
        end
        local nextScroll = math.max(0, math.min(maxScroll, (self:GetVerticalScroll() or 0) - (delta * 36)))
        self:SetVerticalScroll(nextScroll)
        updateLootScrollbar()
    end)

    ui.lootEmpty = lootPane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.lootEmpty:SetPoint("CENTER", ui.lootScroll, "CENTER", 0, 0)
    ui.lootEmpty:SetPoint("LEFT", ui.lootScroll, "LEFT", 16, 0)
    ui.lootEmpty:SetPoint("RIGHT", ui.lootScroll, "RIGHT", -16, 0)
    ui.lootEmpty:SetJustifyH("CENTER")
    ui.lootEmpty:Hide()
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

    if not state.insertLinkHooked and hooksecurefunc and _G["ChatEdit_InsertLink"] then
        state.insertLinkHooked = true
        hooksecurefunc("ChatEdit_InsertLink", function(linkText)
            if hasanysecretvalues and hasanysecretvalues(linkText) then
                return
            end
            if type(linkText) ~= "string" or linkText == "" then
                return
            end
            if ui.frame and ui.frame:IsShown() and ui.composeInput and ui.composeInput:HasFocus() then
                ui.composeInput:Insert(linkText)
                if ui.composePlaceholder then
                    ui.composePlaceholder:Hide()
                end
            end
        end)
    end
end
