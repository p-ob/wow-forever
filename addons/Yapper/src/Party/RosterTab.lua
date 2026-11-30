---@type string, YapperNS
local _, ns = ...

local Theme = ns.Theme
local Util = ns.Util
local Store = ns.Store
local Actions = ns.Actions
local Widgets = ns.Widgets
local PartyWindow = ns.UI.PartyWindow --[[@as YapperPartyWindow]]
local PartyUI = ns._PartyUI
local ui = PartyUI.ui
local state = PartyUI.state

local MEMBER_CARD_HEIGHT = 48
local COMPACT_CARD_HEIGHT = 24
local GROUP_HEADER_HEIGHT = 18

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

    local memberGuid = member.guid or (mp and mp.guid)
    local voiceState = (party.active and not member.left and Actions.GetMemberVoiceState)
        and Actions.GetMemberVoiceState(memberGuid)
        or nil
    if party.active and not member.left and not isSelf and voiceState and voiceState.inVoice and Actions.ToggleVoiceMemberMuted then
        table.insert(items, { isDivider = true })
        table.insert(items, {
            label = voiceState.isMuted and "Unmute in Voice" or "Mute in Voice",
            color = voiceState.isMuted and Theme.GOLD_HIGHLIGHT or nil,
            onClick = function()
                Actions.ToggleVoiceMemberMuted(memberGuid)
                PartyWindow.Refresh()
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
            color = Theme.GOLD_HIGHLIGHT,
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
    Widgets.SetColor(hoverBg, Theme.ROW_HOVER)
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
    Widgets.SetFontSize(nameText, 12)
    nameText:SetPoint("TOPLEFT", portraitFrame, "TOPRIGHT", 7, -1)
    nameText:SetPoint("RIGHT", readyText, "LEFT", -4, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    card.nameText = nameText

    local subText = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Widgets.SetFontSize(subText, 11)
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
            local tipGuid = m.guid or (mp and mp.guid)
            local tipVoice = (self.party and self.party.active and not m.left and Actions.GetMemberVoiceState)
                and Actions.GetMemberVoiceState(tipGuid)
                or nil
            if tipVoice and tipVoice.inVoice then
                if tipVoice.isSpeaking then
                    GameTooltip:AddLine("Voice: Speaking", 0.25, 1.00, 0.35)
                elseif tipVoice.isMuted then
                    GameTooltip:AddLine("Voice: Muted", 1.00, 0.35, 0.35)
                else
                    GameTooltip:AddLine("Voice: Connected", 0.32, 0.78, 1.00)
                end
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

---@param index integer
---@return Frame
local function getOrCreateSubgroupHeader(index)
    state.rosterHeaderPool = state.rosterHeaderPool or {}
    local hdr = state.rosterHeaderPool[index]
    if hdr then
        return hdr
    end
    hdr = CreateFrame("Frame", nil, ui.rosterChild)
    hdr:SetHeight(GROUP_HEADER_HEIGHT)
    local label = hdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", hdr, "LEFT", 4, 0)
    label:SetPoint("RIGHT", hdr, "RIGHT", -4, 0)
    label:SetJustifyH("LEFT")
    label:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    hdr._label = label
    state.rosterHeaderPool[index] = hdr
    return hdr
end

---@param body Frame
---@return Frame rosterWrap
function PartyUI.BuildRosterPane(body)
    local rosterWrap = CreateFrame("Frame", nil, body)
    rosterWrap:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    rosterWrap:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
    rosterWrap:SetWidth(PartyUI.ROSTER_WIDTH)
    Widgets.StylePanel(rosterWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    local rosterHeader = rosterWrap:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rosterHeader:SetPoint("TOPLEFT", rosterWrap, "TOPLEFT", 8, -6)
    rosterHeader:SetText("MEMBERS")
    rosterHeader:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])

    ui.rosterScroll, ui.rosterChild, ui.rosterTrack, ui.updateRosterScroll = Widgets.CreateScrollPane(rosterWrap, {
        left = 4,
        top = -22,
        right = -10,
        bottom = 4,
        trackWidth = 5,
        childWidth = PartyUI.ROSTER_WIDTH - 16,
        wheelStep = 36,
    })

    ui.rosterEmpty = rosterWrap:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.rosterEmpty:SetPoint("CENTER", ui.rosterScroll, "CENTER", 0, 0)
    ui.rosterEmpty:SetText("No party members")
    ui.rosterEmpty:Hide()

    return rosterWrap
end

---@param party YapperPartyThread?
function PartyUI.RenderRoster(party)
    if not ui.rosterChild then
        return
    end
    if not party then
        for i = 1, #state.rosterPool do
            state.rosterPool[i]:Hide()
        end
        for i = 1, #(state.rosterHeaderPool or {}) do
            state.rosterHeaderPool[i]:Hide()
        end
        ui.rosterEmpty:Show()
        state.rosterContentHeight = 1
        ui.rosterChild:SetHeight(1)
        ui.updateRosterScroll(1)
        return
    end

    local members = Store.GetSortedPartyMembers(party, true)
    if #members == 0 then
        for i = 1, #state.rosterPool do
            state.rosterPool[i]:Hide()
        end
        for i = 1, #(state.rosterHeaderPool or {}) do
            state.rosterHeaderPool[i]:Hide()
        end
        ui.rosterEmpty:Show()
        state.rosterContentHeight = 1
        ui.rosterChild:SetHeight(1)
        ui.updateRosterScroll(1)
        return
    end

    ui.rosterEmpty:Hide()
    local contentW = math.max(150, (ui.rosterScroll:GetWidth() or (PartyUI.ROSTER_WIDTH - 14)) - 2)
    ui.rosterChild:SetWidth(contentW)

    local isCompact = party.isRaid and true or false
    local cardH = isCompact and COMPACT_CARD_HEIGHT or MEMBER_CARD_HEIGHT
    local cardGap = isCompact and 2 or 3
    local headerIdx = 0
    local lastGroupKey = nil

    local yOffset = 2
    for i = 1, #members do
        local m = members[i]
        local isDeparted = (party.active and m.left) and true or false

        if isCompact then
            local gKey = isDeparted and "left" or (m.subgroup and tostring(m.subgroup) or "other")
            if gKey ~= lastGroupKey then
                lastGroupKey = gKey
                headerIdx = headerIdx + 1
                local hdr = getOrCreateSubgroupHeader(headerIdx)
                hdr:ClearAllPoints()
                hdr:SetPoint("TOPLEFT", ui.rosterChild, "TOPLEFT", 0, -yOffset)
                hdr:SetWidth(contentW)
                if gKey == "left" then
                    hdr._label:SetText("|cff7c8798DEPARTED|r")
                elseif gKey == "other" then
                    hdr._label:SetText("RAID MEMBERS")
                else
                    hdr._label:SetText("GROUP " .. gKey)
                end
                hdr:Show()
                yOffset = yOffset + GROUP_HEADER_HEIGHT + 1
            end
        end

        local card = getOrCreateMemberCard(i)
        local mp = Store.GetPlayer(m.key)
        local isSelf = Util.IsSelfPlayer(m.key, mp)
        local friendInfo = (not isSelf) and Actions.GetFriendInfo(m.key, mp) or nil
        local isOffline = (not isDeparted) and party.active and ((m.offline == true) or (friendInfo and friendInfo.online == false))

        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", ui.rosterChild, "TOPLEFT", 0, -yOffset)
        card:SetWidth(contentW)
        card:SetHeight(cardH)
        card.member = m
        card.party = party

        if isCompact then
            card.portraitFrame:SetSize(16, 16)
            card.portraitFrame:ClearAllPoints()
            card.portraitFrame:SetPoint("LEFT", card, "LEFT", 5, 0)
            card.nameText:ClearAllPoints()
            card.nameText:SetPoint("LEFT", card.portraitFrame, "RIGHT", 6, 0)
            card.nameText:SetPoint("RIGHT", card.readyText, "LEFT", -4, 0)
            card.subText:Hide()
        else
            card.portraitFrame:SetSize(32, 32)
            card.portraitFrame:ClearAllPoints()
            card.portraitFrame:SetPoint("LEFT", card, "LEFT", 7, 0)
            card.nameText:ClearAllPoints()
            card.nameText:SetPoint("TOPLEFT", card.portraitFrame, "TOPRIGHT", 7, -1)
            card.nameText:SetPoint("RIGHT", card.readyText, "LEFT", -4, 0)
            card.subText:Show()
        end

        local race = m.race or (mp and mp.race)
        local sex = m.sex or (mp and mp.sex)
        local cls = m.class or (mp and mp.class)
        Widgets.SetRacePortrait(card.portrait, race, sex, cls)
        if card.portrait.SetDesaturated then
            card.portrait:SetDesaturated((isOffline or isDeparted) and true or false)
        end

        local mGuid = m.guid or (mp and mp.guid)
        local voiceState = (party.active and not isDeparted and Actions.GetMemberVoiceState)
            and Actions.GetMemberVoiceState(mGuid)
            or nil

        local r, g, b = Util.GetClassRGB(cls)
        local borderAlpha = (isOffline or isDeparted) and 0.35 or 0.85
        if voiceState and voiceState.isSpeaking then
            r, g, b, borderAlpha = 0.25, 1.00, 0.35, 1.0
        end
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
        elseif voiceState and voiceState.isSpeaking then
            card.readyText:SetText("|cff40ff40SPK|r")
        elseif voiceState and voiceState.isMuted then
            card.readyText:SetText("|cffff5555MUTE|r")
        elseif voiceState and voiceState.inVoice then
            card.readyText:SetText("|cff52c8ffVC|r")
        else
            card.readyText:SetText("")
        end

        card:Show()
        yOffset = yOffset + cardH + cardGap
    end

    for i = #members + 1, #state.rosterPool do
        state.rosterPool[i].member = nil
        state.rosterPool[i].party = nil
        state.rosterPool[i]:Hide()
    end
    for i = headerIdx + 1, #(state.rosterHeaderPool or {}) do
        state.rosterHeaderPool[i]:Hide()
    end

    state.rosterContentHeight = math.max(1, yOffset + 2)
    ui.rosterChild:SetHeight(state.rosterContentHeight)
    local maxScroll = ui.updateRosterScroll(state.rosterContentHeight)
    if (ui.rosterScroll:GetVerticalScroll() or 0) > maxScroll then
        ui.rosterScroll:SetVerticalScroll(maxScroll)
        ui.updateRosterScroll(state.rosterContentHeight)
    end
end
