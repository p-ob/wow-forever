---@type string, SquawkerNS
local _, ns = ...

local Theme = ns.Theme
local Util = ns.Util
local Store = ns.Store
local Safe = POBCore.Safe
local Actions = ns.Actions
local Widgets = ns.Widgets
local ChatWindow = ns.UI.ChatWindow --[[@as SquawkerChatWindow]]
local ChatUI = ns._ChatUI
local ui = ChatUI.ui
local state = ChatUI.state

local MEMBER_CARD_HEIGHT = 48
local COMPACT_CARD_HEIGHT = 24
local GROUP_HEADER_HEIGHT = 18

local LOOT_THRESHOLDS = {
    { id = 2, label = "Uncommon+", color = { 0.12, 1.00, 0.00, 1.0 } },
    { id = 3, label = "Rare+", color = { 0.00, 0.44, 0.87, 1.0 } },
    { id = 4, label = "Epic+", color = { 0.64, 0.21, 0.93, 1.0 } },
    { id = 5, label = "Legendary", color = { 1.00, 0.50, 0.00, 1.0 } },
}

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

local cachedLeaderIcon ---@type string?
local function getLeaderIcon()
    if cachedLeaderIcon then
        return cachedLeaderIcon
    end
    if C_Texture and C_Texture.GetAtlasInfo then
        local candidates = {
            "UI-HUD-UnitFrame-Player-Group-LeaderIcon",
            "groupfinder-icon-leader",
            "UI-Group-LeaderIcon",
        }
        for i = 1, #candidates do
            local ok, info = pcall(C_Texture.GetAtlasInfo, candidates[i])
            if ok and info and info.width and info.height and info.width > 0 and info.height > 0 then
                local h = 13
                local w = math.floor((info.width / info.height) * h + 0.5)
                cachedLeaderIcon = string.format("|A:%s:%d:%d:0:-1|a ", candidates[i], h, w)
                return cachedLeaderIcon
            end
        end
    end
    cachedLeaderIcon = "|TInterface\\GroupFrame\\UI-Group-LeaderIcon:16:16:0:-1|t "
    return cachedLeaderIcon
end

local ROLE_LABEL = {
    TANK = "Tank",
    HEALER = "Healer",
    DAMAGER = "Damage",
}

---@param classToken? string
---@param localized? string
---@return string?
local function formatClassLabel(classToken, localized)
    if type(localized) == "string" and localized ~= "" then
        return localized
    end
    if type(classToken) ~= "string" or classToken == "" then
        return nil
    end
    local locMale = _G["LOCALIZED_CLASS_NAMES_MALE"]
    if locMale and locMale[classToken] then
        return locMale[classToken]
    end
    return classToken:sub(1, 1):upper() .. classToken:sub(2):lower()
end

---@class SquawkerPartyMemberCard: Button
---@field bg Texture
---@field hoverBg Texture
---@field portraitFrame Frame
---@field portrait Texture
---@field portraitBorders Texture[]
---@field nameText FontString
---@field subText FontString
---@field readyText FontString
---@field member? SquawkerPartyMember
---@field party? SquawkerPartyThread
---@field _lastCompact? boolean

---@param party SquawkerPartyThread
---@param member SquawkerPartyMember
local function openMemberContextMenu(party, member)
    local mp = Store.GetPlayer(member.key)
    local isSelf = Util.IsSelfPlayer(member.key, mp)
    local displayName = member.name or member.key
    local heading = Util.ColorizeName(displayName, member.class)

    ---@type SquawkerContextMenuItem[]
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
                    ChatWindow.Refresh()
                end)
            end,
        })
        table.insert(items, {
            label = "Inspect Character",
            onClick = function()
                Actions.InspectPlayer(member.key, Store.GetPlayer(member.key))
            end,
        })
        if Actions.IsCharacterFriend and Actions.AddFriend and Actions.RemoveCharacterFriend then
            local isCharFriend = Actions.IsCharacterFriend(member.key, mp)
            table.insert(items, {
                label = isCharFriend and "Remove Friend" or "Add Friend",
                onClick = function()
                    if isCharFriend then
                        Actions.RemoveCharacterFriend(member.key)
                    else
                        Actions.AddFriend(member.key)
                    end
                    ChatWindow.Refresh()
                end,
            })
        end
    end

    local memberGuid = member.guid or (mp and mp.guid)
    local phaseInfo = (party.active and not member.left and not isSelf and member.phaseReason ~= nil and Actions.GetPhaseReasonInfo)
        and Actions.GetPhaseReasonInfo(member.phaseReason)
        or nil
    if phaseInfo then
        local syncState = Actions.GetPartySyncState and Actions.GetPartySyncState() or nil
        local addedPhaseDivider = false
        local function ensurePhaseDivider()
            if not addedPhaseDivider then
                table.insert(items, { isDivider = true })
                addedPhaseDivider = true
            end
        end
        if (member.phaseReason == 0 or member.phaseReason == 3) and syncState and syncState.canStart and not syncState.exists and Actions.StartPartySync then
            ensurePhaseDivider()
            table.insert(items, {
                label = "Start Party Sync (Align Phase)",
                color = Theme.GOLD_HIGHLIGHT,
                onClick = function()
                    Actions.StartPartySync()
                end,
            })
        elseif (member.phaseReason == 0 or member.phaseReason == 3) and syncState and syncState.exists and syncState.canStop and Actions.StopPartySync then
            ensurePhaseDivider()
            table.insert(items, {
                label = "Stop Party Sync",
                onClick = function()
                    Actions.StopPartySync()
                end,
            })
        end
        if member.phaseReason == 1 and Actions.IsSelfGroupLeader and Actions.IsSelfGroupLeader(party and party.category or nil) and Actions.PromoteMemberToLeader then
            ensurePhaseDivider()
            table.insert(items, {
                label = "Promote to Leader (Join Their Shard)",
                color = Theme.GOLD_HIGHLIGHT,
                onClick = function()
                    Actions.PromoteMemberToLeader(member.key, displayName, member.guid, party and party.category or nil)
                end,
            })
        end
    end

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
                ChatWindow.Refresh()
            end,
        })
    end

    if party.active and not member.left and (isSelf or Actions.CanManageGroup()) and Actions.SetPartyRole then
        table.insert(items, { isDivider = true })
        local roleOpts = {
            { id = "TANK", label = "Role: Tank", color = { 0.32, 0.72, 1.00, 1.0 } },
            { id = "HEALER", label = "Role: Healer", color = { 0.25, 1.00, 0.50, 1.0 } },
            { id = "DAMAGER", label = "Role: Damage", color = { 1.00, 0.42, 0.32, 1.0 } },
        }
        for i = 1, #roleOpts do
            local ro = roleOpts[i]
            local isCurrent = (member.role == ro.id)
            table.insert(items, {
                label = (isCurrent and "* " or "   ") .. ro.label,
                color = ro.color,
                onClick = function()
                    Actions.SetPartyRole(isCurrent and "NONE" or ro.id, member.key, displayName, member.guid)
                    Store.SyncActiveParty()
                    ChatWindow.Refresh()
                end,
            })
        end
        if member.role then
            table.insert(items, {
                label = "Clear Role",
                onClick = function()
                    Actions.SetPartyRole("NONE", member.key, displayName, member.guid)
                    Store.SyncActiveParty()
                    ChatWindow.Refresh()
                end,
            })
        end
    end

    if party.active and not member.left and Actions.CanManageGroup() then
        table.insert(items, { isDivider = true })
        for i = 1, #RAID_MARKERS do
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

    local partyCat = party and party.category or nil
    if party.active and not member.left and not isSelf and Actions.IsSelfGroupLeader(partyCat) then
        table.insert(items, { isDivider = true })
        table.insert(items, {
            label = "Promote to Leader",
            color = Theme.GOLD_HIGHLIGHT,
            onClick = function()
                Actions.PromoteMemberToLeader(member.key, displayName, member.guid, partyCat)
            end,
        })
        if party.isRaid then
            table.insert(items, {
                label = member.isAssistant and "Demote Assistant" or "Promote to Assistant",
                onClick = function()
                    Actions.SetMemberAssistant(member.key, displayName, member.guid, not member.isAssistant, partyCat)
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

    if party.active and not member.left and not isSelf and Actions.UninviteMember then
        local canKick = Actions.IsSelfGroupLeader(partyCat)
            or (party.isRaid and Actions.CanManageGroup(partyCat) and not member.isLeader and not member.isAssistant)
        if canKick then
            table.insert(items, { isDivider = true })
            table.insert(items, {
                label = party.isRaid and "Remove from Raid" or "Remove from Party",
                color = Theme.DANGER,
                onClick = function()
                    Actions.UninviteMember(member.key, displayName, member.guid, nil, partyCat)
                end,
            })
        end
    end

    Widgets.ShowContextMenu(heading, items)
end

---@param index integer
---@return SquawkerPartyMemberCard
local function getOrCreateMemberCard(index)
    local card = state.partyRosterPool[index]
    if card then
        return card
    end

    card = CreateFrame("Button", nil, ui.partyRosterChild) --[[@as SquawkerPartyMemberCard]]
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
                heading = getLeaderIcon() .. heading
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
                local clsText = formatClassLabel(m.class, nil)
                GameTooltip:AddLine("Lvl " .. m.level .. (clsText and (" " .. clsText) or ""), 0.88, 0.84, 0.72)
            end
            if m.role and ROLE_LABEL[m.role] then
                GameTooltip:AddLine("Role: " .. ROLE_LABEL[m.role], 0.72, 0.84, 0.96)
            end
            if self.party and self.party.active and not m.left then
                if m.isGhost then
                    GameTooltip:AddLine("Status: Ghost", 0.72, 0.76, 0.84)
                elseif m.isDead then
                    GameTooltip:AddLine("Status: Dead", 1.00, 0.35, 0.35)
                end
                if m.zone and m.zone ~= "" then
                    GameTooltip:AddLine("Zone: " .. m.zone, 0.88, 0.84, 0.72)
                end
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

    state.partyRosterPool[index] = card
    return card
end

---@class SquawkerPartyRosterHeader: Frame
---@field _label FontString

---@param index integer
---@return SquawkerPartyRosterHeader
local function getOrCreateSubgroupHeader(index)
    state.partyRosterHeaderPool = state.partyRosterHeaderPool or {}
    local hdr = state.partyRosterHeaderPool[index]
    if hdr then
        return hdr
    end
    hdr = CreateFrame("Frame", nil, ui.partyRosterChild)
    hdr:SetHeight(GROUP_HEADER_HEIGHT)
    local label = hdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", hdr, "LEFT", 4, 0)
    label:SetPoint("RIGHT", hdr, "RIGHT", -4, 0)
    label:SetJustifyH("LEFT")
    label:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    hdr._label = label
    state.partyRosterHeaderPool[index] = hdr
    return hdr
end

---@param rightPane Frame
function ChatUI.BuildPartyRosterPane(rightPane)
    local rosterPane = CreateFrame("Frame", nil, rightPane)
    rosterPane:Hide()
    ui.partyRosterPane = rosterPane

    local openPartyRulesMenu

    ---@param party? SquawkerPartyThread
    ---@return SquawkerContextMenuItem[]
    function ChatUI.BuildPartyRulesMenuItems(party)
        local curId, _, curThresh = Actions.GetPartyLootSettings()
        local opts = Actions.GetAvailableLootMethodOptions()
        ---@type SquawkerContextMenuItem[]
        local items = {}

        for i = 1, #opts do
            local o = opts[i]
            local selected = (o.id == curId)
            table.insert(items, {
                label = (selected and "* " or "   ") .. "Loot: " .. o.label,
                color = selected and Theme.TEXT_GOLD or nil,
                onClick = function()
                    Actions.SetPartyLootMethod(o.id)
                end,
            })
        end

        table.insert(items, { isDivider = true })
        for i = 1, #LOOT_THRESHOLDS do
            local t = LOOT_THRESHOLDS[i]
            local selected = (t.id == curThresh)
            table.insert(items, {
                label = (selected and "* " or "   ") .. "Threshold: " .. t.label,
                color = t.color,
                onClick = function()
                    Actions.SetPartyLootThreshold(t.id)
                end,
            })
        end

        table.insert(items, { isDivider = true })
        local isRaid = (party and party.isRaid) and true or false
        table.insert(items, {
            label = isRaid and "Convert to Party" or "Convert to Raid",
            onClick = function()
                Actions.ToggleRaidConversion()
            end,
        })
        local function armResetInstancesConfirm()
            state.confirmPartyReset = true
            state.confirmPartyResetToken = (state.confirmPartyResetToken or 0) + 1
            local token = state.confirmPartyResetToken
            if C_Timer and C_Timer.After then
                C_Timer.After(4, function()
                    if state.confirmPartyReset and state.confirmPartyResetToken == token then
                        state.confirmPartyReset = false
                        if Widgets.IsContextMenuShown and Widgets.IsContextMenuShown("Group Rules") and openPartyRulesMenu then
                            openPartyRulesMenu()
                        end
                    end
                end)
            end
            if openPartyRulesMenu then
                openPartyRulesMenu()
            end
        end

        if state.confirmPartyReset then
            local armedToken = state.confirmPartyResetToken
            table.insert(items, {
                label = "Confirm: Reset All Instances",
                color = Theme.DANGER,
                onClick = function()
                    if not state.confirmPartyReset or state.confirmPartyResetToken ~= armedToken then
                        armResetInstancesConfirm()
                        return
                    end
                    state.confirmPartyReset = false
                    Actions.ResetAllInstances()
                    ChatWindow.Refresh()
                end,
            })
        else
            table.insert(items, {
                label = "Reset All Instances...",
                onClick = armResetInstancesConfirm,
            })
        end

        return items
    end

    openPartyRulesMenu = function()
        local kind, val = ChatUI.ParseThreadId(state.activeThreadId)
        local p = (kind == "party") and Store.GetPartyById(val) or nil
        Widgets.ShowContextMenu("Group Rules", ChatUI.BuildPartyRulesMenuItems(p), {
            anchor = ui.partyRulesBtn,
            alignRight = true,
        })
    end

    -- Single-row management bar (visible when live party & CanManageGroup; includes Rules menu for group leader)
    local inviteBar = CreateFrame("Frame", nil, rosterPane)
    inviteBar:SetPoint("TOPLEFT", rosterPane, "TOPLEFT", 0, 0)
    inviteBar:SetPoint("TOPRIGHT", rosterPane, "TOPRIGHT", 0, 0)
    inviteBar:SetHeight(24)
    inviteBar:Hide()
    ui.partyInviteBar = inviteBar

    ui.partyRulesBtn = Widgets.CreateActionButton(inviteBar, "Rules", function()
        state.confirmPartyReset = false
        openPartyRulesMenu()
    end)
    ui.partyRulesBtn:SetSize(70, 22)
    ui.partyRulesBtn:SetPoint("RIGHT", inviteBar, "RIGHT", 0, 0)
    Widgets.AttachDropdownChevron(ui.partyRulesBtn)
    ui.partyRulesBtn:Hide()
    Widgets.AttachTooltip(ui.partyRulesBtn, "Group Rules", function()
        local _, methodLabel, _, threshLabel, threshHex = Actions.GetPartyLootSettings()
        return string.format(
            "Loot: %s  ·  |cff%s%s|r\nChange loot method, threshold, raid conversion, or reset instances.",
            methodLabel,
            threshHex,
            threshLabel
        )
    end)

    ui.partyInviteBtn = Widgets.CreateActionButton(inviteBar, "Invite", function()
        local name = Util.Trim(ui.partyInviteInput:GetText() or "")
        if name ~= "" then
            Actions.InvitePlayer(name)
            ui.partyInviteInput:SetText("")
            ui.partyInviteInput:ClearFocus()
            ui.partyInvitePlaceholder:Show()
        end
    end)
    ui.partyInviteBtn:SetSize(52, 22)
    ui.partyInviteBtn:SetPoint("RIGHT", inviteBar, "RIGHT", 0, 0)

    local invWrap = CreateFrame("Frame", nil, inviteBar)
    invWrap:SetPoint("TOPLEFT", inviteBar, "TOPLEFT", 0, -1)
    invWrap:SetPoint("BOTTOMRIGHT", ui.partyInviteBtn, "BOTTOMLEFT", -4, 1)
    Widgets.StylePanel(invWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    ui.partyInviteInput = CreateFrame("EditBox", nil, invWrap)
    ui.partyInviteInput:SetPoint("TOPLEFT", invWrap, "TOPLEFT", 6, -1)
    ui.partyInviteInput:SetPoint("BOTTOMRIGHT", invWrap, "BOTTOMRIGHT", -6, 1)
    ui.partyInviteInput:SetFontObject("GameFontHighlightSmall")
    ui.partyInviteInput:SetAutoFocus(false)
    ui.partyInviteInput:SetMaxLetters(48)

    ui.partyInvitePlaceholder = invWrap:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.partyInvitePlaceholder:SetPoint("LEFT", ui.partyInviteInput, "LEFT", 0, 0)
    ui.partyInvitePlaceholder:SetText("Invite player...")
    ui.partyInvitePlaceholder:SetTextColor(0.56, 0.50, 0.40)

    ui.partyInviteInput:SetScript("OnTextChanged", function(self)
        ui.partyInvitePlaceholder:SetShown((self:GetText() or "") == "")
    end)
    ui.partyInviteInput:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    ui.partyInviteInput:SetScript("OnEnterPressed", function(self)
        state.lastComposeEnterTime = GetTime()
        local name = Util.Trim(self:GetText() or "")
        if name ~= "" then
            Actions.InvitePlayer(name)
            self:SetText("")
            ui.partyInvitePlaceholder:Show()
        end
        self:ClearFocus()
    end)

    -- Archived party bar (visible only on archived parties with reinvite candidates)
    local archivedBar = CreateFrame("Frame", nil, rosterPane)
    archivedBar:SetPoint("TOPLEFT", rosterPane, "TOPLEFT", 0, 0)
    archivedBar:SetPoint("TOPRIGHT", rosterPane, "TOPRIGHT", 0, 0)
    archivedBar:SetHeight(26)
    Widgets.StylePanel(archivedBar, Theme.TAB_IDLE, Theme.BORDER_SUBTLE)
    archivedBar:Hide()
    ui.partyArchivedBar = archivedBar

    ui.partyReinviteBtn = Widgets.CreateActionButton(archivedBar, "Re-invite Party", function()
        local kind, val = ChatUI.ParseThreadId(state.activeThreadId)
        local p = (kind == "party") and Store.GetPartyById(val) or nil
        if not p or p.active then
            return
        end
        if not state.confirmPartyReinvite then
            state.confirmPartyReinvite = true
            state.confirmPartyReinviteToken = (state.confirmPartyReinviteToken or 0) + 1
            local token = state.confirmPartyReinviteToken
            ChatWindow.Refresh()
            if C_Timer and C_Timer.After then
                C_Timer.After(4, function()
                    if state.confirmPartyReinvite and state.confirmPartyReinviteToken == token then
                        state.confirmPartyReinvite = false
                        ChatWindow.Refresh()
                    end
                end)
            end
            return
        end
        state.confirmPartyReinvite = false
        if Actions.ReinvitePartyMembers then
            Actions.ReinvitePartyMembers(p)
        end
        ChatWindow.Refresh()
    end)
    ui.partyReinviteBtn:SetSize(156, 20)
    ui.partyReinviteBtn:SetPoint("LEFT", archivedBar, "LEFT", 4, 0)
    Widgets.AttachTooltip(ui.partyReinviteBtn, "Re-invite Past Party", "Click twice to invite everyone from this archived run (excludes yourself and current group members).")

    local archivedHint = archivedBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Widgets.SetFontSize(archivedHint, 10)
    archivedHint:SetPoint("LEFT", ui.partyReinviteBtn, "RIGHT", 8, 0)
    archivedHint:SetPoint("RIGHT", archivedBar, "RIGHT", -6, 0)
    archivedHint:SetJustifyH("LEFT")
    archivedHint:SetWordWrap(false)
    archivedHint:SetTextColor(0.68, 0.65, 0.58)
    ui.partyArchivedHint = archivedHint

    -- Scrollable member list
    local rosterWrap = CreateFrame("Frame", nil, rosterPane)
    rosterWrap:SetPoint("TOPLEFT", rosterPane, "TOPLEFT", 0, 0)
    rosterWrap:SetPoint("BOTTOMRIGHT", rosterPane, "BOTTOMRIGHT", 0, 0)
    Widgets.StylePanel(rosterWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)
    ui.partyRosterWrap = rosterWrap

    ui.partyRosterScroll, ui.partyRosterChild, ui.partyRosterTrack, ui.updatePartyRosterScroll = Widgets.CreateScrollPane(rosterWrap, {
        left = 4,
        top = -4,
        right = -10,
        bottom = 4,
        trackWidth = 5,
        childWidth = 340,
        wheelStep = 36,
    })

    ui.partyRosterEmpty = rosterWrap:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.partyRosterEmpty:SetPoint("CENTER", ui.partyRosterScroll, "CENTER", 0, 0)
    ui.partyRosterEmpty:SetText("No party members")
    ui.partyRosterEmpty:Hide()
end

---@param party SquawkerPartyThread?
function ChatUI.RenderPartyRoster(party)
    if not ui.partyRosterChild then
        return
    end

    local isLive = (party and party.active) and true or false
    local partyCat = party and party.category or nil
    local isLeader = isLive and Actions.IsSelfGroupLeader(partyCat)
    local canManage = isLive and Actions.CanManageGroup(partyCat)

    ui.partyInviteBar:SetShown(canManage)
    if ui.partyRulesBtn then
        ui.partyRulesBtn:SetShown(isLeader)
    end
    if canManage and ui.partyInviteBtn then
        ui.partyInviteBtn:ClearAllPoints()
        if isLeader and ui.partyRulesBtn then
            ui.partyInviteBtn:SetPoint("RIGHT", ui.partyRulesBtn, "LEFT", -4, 0)
        else
            ui.partyInviteBtn:SetPoint("RIGHT", ui.partyInviteBar, "RIGHT", 0, 0)
        end
    end

    local reinviteCandidates = (party and not isLive and Actions.GetReinviteCandidates)
        and Actions.GetReinviteCandidates(party)
        or {}
    local showArchivedBar = (party and not isLive and #reinviteCandidates > 0) and true or false
    if ui.partyArchivedBar then
        ui.partyArchivedBar:SetShown(showArchivedBar)
        if showArchivedBar and ui.partyReinviteBtn and ui.partyReinviteBtn._label then
            local n = #reinviteCandidates
            if state.confirmPartyReinvite then
                ui.partyReinviteBtn._label:SetText("|cffffd100Confirm Invite (" .. n .. ")?|r")
            else
                ui.partyReinviteBtn._label:SetText("Re-invite Party (" .. n .. ")")
            end
        end
        if showArchivedBar and ui.partyArchivedHint then
            ui.partyArchivedHint:SetText(state.confirmPartyReinvite and "Click again to send invites" or "Archived run roster")
        end
    end

    ui.partyRosterWrap:ClearAllPoints()
    if canManage then
        ui.partyRosterWrap:SetPoint("TOPLEFT", ui.partyInviteBar, "BOTTOMLEFT", 0, -4)
    elseif showArchivedBar and ui.partyArchivedBar then
        ui.partyRosterWrap:SetPoint("TOPLEFT", ui.partyArchivedBar, "BOTTOMLEFT", 0, -4)
    else
        ui.partyRosterWrap:SetPoint("TOPLEFT", ui.partyRosterPane, "TOPLEFT", 0, 0)
    end
    ui.partyRosterWrap:SetPoint("BOTTOMRIGHT", ui.partyRosterPane, "BOTTOMRIGHT", 0, 0)

    if not party then
        for i = 1, #state.partyRosterPool do
            state.partyRosterPool[i]:Hide()
        end
        for i = 1, #(state.partyRosterHeaderPool or {}) do
            state.partyRosterHeaderPool[i]:Hide()
        end
        ui.partyRosterEmpty:Show()
        state.partyRosterContentHeight = 1
        ui.partyRosterChild:SetHeight(1)
        ui.updatePartyRosterScroll(1)
        return
    end

    local members = Store.GetSortedPartyMembers(party, true)
    if #members == 0 then
        for i = 1, #state.partyRosterPool do
            state.partyRosterPool[i]:Hide()
        end
        for i = 1, #(state.partyRosterHeaderPool or {}) do
            state.partyRosterHeaderPool[i]:Hide()
        end
        ui.partyRosterEmpty:Show()
        state.partyRosterContentHeight = 1
        ui.partyRosterChild:SetHeight(1)
        ui.updatePartyRosterScroll(1)
        return
    end

    ui.partyRosterEmpty:Hide()
    local contentW = math.max(180, Widgets.GetMeasuredWidth(ui.partyRosterScroll, 340) - 2)
    ui.partyRosterChild:SetWidth(contentW)

    local isCompact = party.isRaid and true or false
    local cardH = isCompact and COMPACT_CARD_HEIGHT or MEMBER_CARD_HEIGHT
    local cardGap = isCompact and 2 or 3
    local headerIdx = 0
    local lastGroupKey = nil

    local selfZone = nil
    if isLive then
        selfZone = Safe.TryString(GetRealZoneText) or Safe.TryString(GetZoneText)
    end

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
                hdr:SetPoint("TOPLEFT", ui.partyRosterChild, "TOPLEFT", 0, -yOffset)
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
        card:SetPoint("TOPLEFT", ui.partyRosterChild, "TOPLEFT", 0, -yOffset)
        card:SetWidth(contentW)
        card:SetHeight(cardH)
        card.member = m
        card.party = party

        if card._lastCompact ~= isCompact then
            card._lastCompact = isCompact
            if isCompact then
                card.portraitFrame:SetSize(16, 16)
                card.portraitFrame:ClearAllPoints()
                card.portraitFrame:SetPoint("LEFT", card, "LEFT", 5, 0)
                card.readyText:ClearAllPoints()
                card.readyText:SetPoint("RIGHT", card, "RIGHT", -6, 0)
                card.nameText:ClearAllPoints()
                card.nameText:SetPoint("LEFT", card.portraitFrame, "RIGHT", 6, 0)
                card.nameText:SetPoint("RIGHT", card.readyText, "LEFT", -4, 0)
                card.subText:Hide()
            else
                card.portraitFrame:SetSize(32, 32)
                card.portraitFrame:ClearAllPoints()
                card.portraitFrame:SetPoint("LEFT", card, "LEFT", 7, 0)
                card.readyText:ClearAllPoints()
                card.readyText:SetPoint("TOPRIGHT", card, "TOPRIGHT", -6, -7)
                card.nameText:ClearAllPoints()
                card.nameText:SetPoint("TOPLEFT", card.portraitFrame, "TOPRIGHT", 7, -1)
                card.nameText:SetPoint("RIGHT", card.readyText, "LEFT", -4, 0)
                card.subText:Show()
            end
        end

        local isDeadOrGhost = (not isDeparted) and (not isOffline) and party.active and ((m.isDead == true) or (m.isGhost == true))

        local race = m.race or (mp and mp.race)
        local sex = m.sex or (mp and mp.sex)
        local cls = m.class or (mp and mp.class)
        Widgets.SetRacePortrait(card.portrait, race, sex, cls)
        if card.portrait.SetDesaturated then
            card.portrait:SetDesaturated((isOffline or isDeparted or isDeadOrGhost) and true or false)
        end

        local mGuid = m.guid or (mp and mp.guid)
        local voiceState = (party.active and not isDeparted and Actions.GetMemberVoiceState)
            and Actions.GetMemberVoiceState(mGuid)
            or nil

        local r, g, b = Util.GetClassRGB(cls)
        local borderAlpha = (isOffline or isDeparted or isDeadOrGhost) and 0.35 or 0.85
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
        if not m.isLeader and m.isAssistant then
            prefix = prefix .. "|cffc0d0ff[A]|r "
        end
        if m.role and Widgets.FormatRoleIcon then
            local roleIcon = Widgets.FormatRoleIcon(m.role, 14)
            if roleIcon ~= "" then
                prefix = prefix .. roleIcon .. " "
            end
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
            card:SetAlpha(isDeadOrGhost and 0.78 or 1.0)
        end

        if not isCompact then
            local subParts = {}
            local lvl = m.level or (mp and mp.level)
            if lvl and lvl > 0 then
                table.insert(subParts, "Lvl " .. lvl)
            end
            local classLabel = formatClassLabel(cls, mp and mp.localizedClass or nil)
            if classLabel and classLabel ~= "" then
                table.insert(subParts, classLabel)
            end
            if party.active and not isDeparted and not isOffline and m.zone and m.zone ~= "" then
                local diffZone = (selfZone ~= nil) and (m.zone ~= selfZone)
                if diffZone then
                    table.insert(subParts, "|cffffc252" .. m.zone .. "|r")
                else
                    table.insert(subParts, "|cffb8b0a0" .. m.zone .. "|r")
                end
            elseif mp and mp.guild and mp.guild ~= "" then
                table.insert(subParts, "|cff6fd68a<" .. mp.guild .. ">|r")
            end
            local phaseInfo = (party.active and not isDeparted and not isOffline and m.phaseReason ~= nil and Actions.GetPhaseReasonInfo)
                and Actions.GetPhaseReasonInfo(m.phaseReason)
                or nil
            if phaseInfo then
                table.insert(subParts, "|cffc59bff" .. phaseInfo.label .. "|r")
            end
            if #subParts == 0 then
                table.insert(subParts, party.active and "In group" or "Party member")
            end
            card.subText:SetText("|cff8c96a6" .. table.concat(subParts, " · ") .. "|r")
        end

        local phaseTagInfo = (party.active and not isDeparted and not isOffline and m.phaseReason ~= nil and Actions.GetPhaseReasonInfo)
            and Actions.GetPhaseReasonInfo(m.phaseReason)
            or nil
        local rState = party.active and Store.GetMemberReadyState(m.key) or nil
        local statusTag = nil
        if rState == "ready" then
            statusTag = "|cff40ff40OK|r"
        elseif rState == "notready" then
            statusTag = "|cffff4d4dX|r"
        elseif rState == "waiting" then
            statusTag = "|cffffd100...|r"
        elseif isDeadOrGhost then
            statusTag = m.isGhost and "|cff9aa4b4GHOST|r" or "|cffff4d4dDEAD|r"
        elseif voiceState and voiceState.isSpeaking then
            statusTag = "|cff40ff40SPK|r"
        elseif voiceState and voiceState.isMuted then
            statusTag = "|cffff5555MUTE|r"
        elseif phaseTagInfo then
            statusTag = "|cffc59bff" .. phaseTagInfo.tag .. "|r"
        elseif voiceState and voiceState.inVoice then
            statusTag = "|cff52c8ffVC|r"
        end
        local leaderSuffix = (m.isLeader and not isDeparted) and getLeaderIcon():gsub("%s+$", "") or nil
        if statusTag and leaderSuffix then
            card.readyText:SetText(statusTag .. "  " .. leaderSuffix)
        elseif statusTag then
            card.readyText:SetText(statusTag)
        elseif leaderSuffix then
            card.readyText:SetText(leaderSuffix)
        else
            card.readyText:SetText("")
        end

        card:Show()
        yOffset = yOffset + cardH + cardGap
    end

    for i = #members + 1, #state.partyRosterPool do
        state.partyRosterPool[i].member = nil
        state.partyRosterPool[i].party = nil
        state.partyRosterPool[i]:Hide()
    end
    for i = headerIdx + 1, #(state.partyRosterHeaderPool or {}) do
        state.partyRosterHeaderPool[i]:Hide()
    end

    state.partyRosterContentHeight = math.max(1, yOffset + 2)
    ui.partyRosterChild:SetHeight(state.partyRosterContentHeight)
    local maxScroll = ui.updatePartyRosterScroll(state.partyRosterContentHeight)
    if (ui.partyRosterScroll:GetVerticalScroll() or 0) > maxScroll then
        ui.partyRosterScroll:SetVerticalScroll(maxScroll)
        ui.updatePartyRosterScroll(state.partyRosterContentHeight)
    end
end
