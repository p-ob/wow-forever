---@type string, SquawkerNS
local _, ns = ...

local Theme = ns.Theme
local Util = ns.Util
local Store = ns.Store
local Actions = ns.Actions
local Widgets = ns.Widgets

ns.UI = ns.UI or {}
local UI = ns.UI

---@class SquawkerGuildChatTab
local GuildChatTab = {}
UI.GuildChatTab = GuildChatTab

local MAX_RENDERED_LINES = 120
local LINE_PAD_Y = 3
local COMPOSE_HEIGHT = 26

local TOOLTIP_LINK_TYPES = {
    item = true,
    spell = true,
    enchant = true,
    quest = true,
    achievement = true,
    talent = true,
    glyph = true,
    currency = true,
}

local ui = {
    container = nil,
    mainFrame = nil,
    topBar = nil,
    guildBtn = nil,
    officerBtn = nil,
    feedPanel = nil,
    scrollFrame = nil,
    scrollChild = nil,
    scrollTrack = nil,
    jumpBtn = nil,
    emptyText = nil,
    composeRow = nil,
    composeInput = nil,
    sendBtn = nil,
    typingBar = nil,
    typingText = nil,
    replyBanner = nil,
    replyBannerText = nil,
    replyBannerClose = nil,
    linePool = {},
}

local state = {
    channel = "Guild", -- "Guild" | "Officer"
    pinnedToBottom = true,
    lastContentHeight = 1,
    composeHistory = Widgets.CreateComposeHistory(25),
    drafts = {},
    pendingSends = {},
    replyTarget = nil,
}

local PENDING_TTL_SECONDS = 5.0
local pendingGuildTimer = false

local function prunePendingGuildSends()
    local list = state.pendingSends
    if #list == 0 then
        return false
    end
    local now = GetTime and GetTime() or 0
    local removed = false
    for i = #list, 1, -1 do
        local p = list[i]
        if not p or (now > 0 and (now - (p.sentAt or 0)) >= PENDING_TTL_SECONDS) then
            table.remove(list, i)
            removed = true
        end
    end
    return removed
end

local function schedulePendingGuildPrune()
    if pendingGuildTimer or not (C_Timer and C_Timer.After) then
        return
    end
    pendingGuildTimer = true
    C_Timer.After(PENDING_TTL_SECONDS + 0.1, function()
        pendingGuildTimer = false
        if prunePendingGuildSends() and ui.container and ui.container:IsShown() then
            GuildChatTab.Refresh()
        end
        if #state.pendingSends > 0 then
            schedulePendingGuildPrune()
        end
    end)
end

---@param channelName string
---@param rawText? string
---@return boolean consumed
function GuildChatTab.ConsumePendingSend(channelName, rawText)
    local list = state.pendingSends
    if #list == 0 or type(rawText) ~= "string" then
        return false
    end
    prunePendingGuildSends()
    local needle = Util.Trim(rawText)
    if needle == "" then
        return false
    end
    for i = 1, #list do
        local p = list[i]
        if p.channel == channelName and p.text == needle then
            table.remove(list, i)
            return true
        end
    end
    return false
end

local function resolveSelfGuildSender()
    local selfFull, selfGuid = nil, nil
    if Util.GetSelfIdentity then
        selfFull, selfGuid = Util.GetSelfIdentity()
    end
    local normKey, shortName = Util.NormalizePlayer(selfFull or "You")
    local displayName = shortName or "You"
    local classToken = nil
    if selfGuid and Store.FindPlayerByGUID then
        local _, stored = Store.FindPlayerByGUID(selfGuid)
        if stored then
            if type(stored.name) == "string" and stored.name ~= "" then
                displayName = (Store.PickBestDisplayName and Store.PickBestDisplayName(displayName, stored.name)) or stored.name
            end
            classToken = stored.class
        end
    end
    if not classToken and Store.GetPlayer then
        local byKey = Store.GetPlayer(normKey)
        if byKey then
            if type(byKey.name) == "string" and byKey.name ~= "" then
                displayName = (Store.PickBestDisplayName and Store.PickBestDisplayName(displayName, byKey.name)) or byKey.name
            end
            classToken = byKey.class
        end
    end
    if selfGuid and GetPlayerInfoByGUID then
        local ok, _, engClass, _, _, _, infoName = pcall(GetPlayerInfoByGUID, selfGuid)
        if ok and not Util.HasSecret(engClass, infoName) then
            if type(infoName) == "string" and infoName ~= "" then
                displayName = (Store.PickBestDisplayName and Store.PickBestDisplayName(displayName, infoName)) or infoName
            end
            if not classToken and type(engClass) == "string" and engClass ~= "" then
                classToken = engClass
            end
        end
    end
    if not classToken and UnitClass then
        local okC, _, cls = pcall(UnitClass, "player")
        if okC and not Util.HasSecret(cls) and type(cls) == "string" and cls ~= "" then
            classToken = cls
        end
    end
    return normKey, displayName, classToken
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
    local maxScroll = getMaxScroll()
    if ui.jumpBtn then
        ui.jumpBtn:SetShown(maxScroll > 20 and (maxScroll - cur) > 24)
    end
end

local function scrollToBottom()
    if not ui.scrollFrame then
        return
    end
    state.pinnedToBottom = true
    ui.scrollFrame:SetVerticalScroll(getMaxScroll())
    updateScrollbar()
end

local function handleHyperlinkClick(link, text, button)
    if type(link) ~= "string" or link == "" then
        return
    end
    local url = link:match("^squawkerurl:(.*)$")
    if url then
        if UI.CopyDialog and UI.CopyDialog.Show then
            UI.CopyDialog.Show(url)
        end
        return
    end
    if IsModifiedClick and IsModifiedClick("CHATLINK") and ui.composeInput and ui.composeInput.editBox and ui.composeInput:HasFocus() then
        ui.composeInput.editBox:Insert(text or link)
        return
    end
    if SetItemRef then
        pcall(SetItemRef, link, text, button)
    end
end

local function handleHyperlinkEnter(self, link)
    if not GameTooltip or type(link) ~= "string" then
        return
    end
    local linkType = link:match("^([^:]+):")
    if linkType and TOOLTIP_LINK_TYPES[linkType] then
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
        pcall(GameTooltip.SetHyperlink, GameTooltip, link)
        GameTooltip:Show()
    end
end

local function handleHyperlinkLeave()
    if GameTooltip then
        GameTooltip:Hide()
    end
end

local function updateReplyBanner()
    if not ui.replyBanner or not ui.replyBannerText or not ui.feedPanel then
        return
    end
    local threadId = "channel:" .. state.channel
    local target = state.replyTarget
    if target and target.threadId == threadId then
        local snippet = (type(target.snippet) == "string" and target.snippet ~= "")
            and (": \"" .. target.snippet .. "\"")
            or ""
        ui.replyBannerText:SetText("|cffb4a892Replying to |r|cffffd466" .. (target.senderName or "Someone") .. "|r|cffb4a892" .. snippet .. "|r")
        ui.replyBanner:Show()
        if ui.typingBar then
            ui.typingBar:ClearAllPoints()
            ui.typingBar:SetPoint("BOTTOMLEFT", ui.replyBanner, "TOPLEFT", 4, 1)
            ui.typingBar:SetPoint("BOTTOMRIGHT", ui.replyBanner, "TOPRIGHT", -4, 1)
        end
        ui.feedPanel:SetPoint("BOTTOMRIGHT", ui.composeRow, "TOPRIGHT", 0, 38)
    else
        ui.replyBannerText:SetText("")
        ui.replyBanner:Hide()
        if ui.typingBar and ui.composeRow then
            ui.typingBar:ClearAllPoints()
            ui.typingBar:SetPoint("BOTTOMLEFT", ui.composeRow, "TOPLEFT", 4, 1)
            ui.typingBar:SetPoint("BOTTOMRIGHT", ui.composeRow, "TOPRIGHT", -4, 1)
        end
        ui.feedPanel:SetPoint("BOTTOMRIGHT", ui.composeRow, "TOPRIGHT", 0, 16)
    end
end

---@param target? SquawkerReplyTarget
local function setReplyTarget(target)
    state.replyTarget = target
    updateReplyBanner()
end

---@class SquawkerGuildReactionPill: Button
---@field bg Texture
---@field icon Texture
---@field countText FontString
---@field reactionId? string
---@field reactionLabel? string
---@field actors? string[]
---@field rowRef? SquawkerGuildChatRow

---@class SquawkerGuildChatRow: Frame
---@field _bg Texture
---@field _text FontString
---@field _reactionBar Frame
---@field _reactionPills SquawkerGuildReactionPill[]
---@field _playerKey? string
---@field _senderName? string
---@field _rawText? string
---@field _msgId? string
---@field _msgCandidateIds? string[]

---@class SquawkerGuildRowSnapshot
---@field threadId string
---@field msgId string
---@field candidateIds? string[]
---@field senderName string
---@field snippet string

---@param row SquawkerGuildChatRow
---@param senderName string
---@return SquawkerGuildRowSnapshot?
local function captureGuildRowSnapshot(row, senderName)
    if not row or not row._msgId then
        return nil
    end
    local cids = nil
    if type(row._msgCandidateIds) == "table" then
        cids = {}
        for i = 1, #row._msgCandidateIds do
            cids[i] = row._msgCandidateIds[i]
        end
    end
    local snippet = Util.StripChatFormatting(tostring(row._rawText or ""))
    snippet = Util.Trim(snippet:gsub("%s+", " "))
    return {
        threadId = "channel:" .. state.channel,
        msgId = row._msgId,
        candidateIds = cids,
        senderName = senderName,
        snippet = snippet,
    }
end

---@param snap SquawkerGuildRowSnapshot
local function openGuildReactionPicker(snap)
    local Interactions = ns.Interactions
    if not Interactions or not snap or not snap.msgId then
        return
    end
    ---@type SquawkerContextMenuItem[]
    local items = {}
    for i = 1, #Interactions.REACTIONS do
        local def = Interactions.REACTIONS[i]
        table.insert(items, {
            label = "|T" .. def.icon .. ":14:14:0:0|t  " .. def.label,
            onClick = function()
                Interactions.ToggleReaction(snap.threadId, snap.msgId, def.id, {
                    candidateIds = snap.candidateIds,
                })
            end,
        })
    end
    Widgets.ShowContextMenu("React to Message", items)
end

---@param row SquawkerGuildChatRow
local function showLineContextMenu(row)
    local playerKey = row and row._playerKey or nil
    local displayName = row and row._senderName or nil
    if not playerKey or playerKey == "" then
        return
    end
    local p = Store.GetPlayer(playerKey)
    local isSelf = Util.IsSelfPlayer(playerKey, p)
    local name = displayName or (p and p.name) or Util.StripRealm(playerKey)
    ---@type SquawkerContextMenuItem[]
    local items = {}

    local snap = (ns.Interactions and ns.Interactions.SupportsThread("channel:" .. state.channel))
        and captureGuildRowSnapshot(row, name)
        or nil
    if snap then
        table.insert(items, {
            label = "Reply",
            color = Theme.GOLD_HIGHLIGHT,
            onClick = function()
                setReplyTarget({
                    threadId = snap.threadId,
                    msgId = snap.msgId,
                    senderName = snap.senderName,
                    snippet = snap.snippet,
                })
                if ui.composeInput and ui.composeInput.editBox then
                    ui.composeInput.editBox:SetFocus()
                end
            end,
        })
        table.insert(items, {
            label = "React...",
            color = Theme.TEXT_GOLD,
            onClick = function()
                openGuildReactionPicker(snap)
            end,
        })
        table.insert(items, { isDivider = true })
    end

    if not isSelf then
        table.insert(items, {
            label = "Direct Message",
            color = Theme.GOLD_HIGHLIGHT,
            onClick = function()
                if UI.ChatWindow and UI.ChatWindow.OpenDM then
                    UI.ChatWindow.OpenDM(playerKey)
                end
            end,
        })
        table.insert(items, {
            label = "Invite to Party",
            onClick = function()
                if Actions.InvitePlayer then
                    Actions.InvitePlayer(playerKey, p)
                end
            end,
        })
    end
    table.insert(items, {
        label = "View Profile",
        onClick = function()
            if UI.DetailDrawer and UI.DetailDrawer.ShowPlayer then
                UI.DetailDrawer.ShowPlayer(playerKey, nil, "", ui.mainFrame)
            end
        end,
    })
    Widgets.ShowContextMenu(Util.ColorizeName(name, p and p.class or nil), items)
end

---@param idx integer
local function getOrCreateLine(idx)
    local row = ui.linePool[idx]
    if row then
        return row
    end
    row = CreateFrame("Frame", nil, ui.scrollChild)
    row:EnableMouse(true)
    if row.SetHyperlinksEnabled then
        row:SetHyperlinksEnabled(true)
    end

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    bg:SetColorTexture(0, 0, 0, 0)
    row._bg = bg

    local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", row, "TOPLEFT", 6, -LINE_PAD_Y)
    fs:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -LINE_PAD_Y)
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    fs:SetWordWrap(true)
    row._text = fs

    local reactionBar = CreateFrame("Frame", nil, row)
    reactionBar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 6, 2)
    reactionBar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -6, 2)
    reactionBar:SetHeight(17)
    reactionBar:Hide()
    row._reactionBar = reactionBar
    row._reactionPills = {}

    row:SetScript("OnHyperlinkClick", function(_, link, text, button)
        handleHyperlinkClick(link, text, button)
    end)
    row:SetScript("OnHyperlinkEnter", handleHyperlinkEnter)
    row:SetScript("OnHyperlinkLeave", handleHyperlinkLeave)
    row:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" and self._playerKey then
            Util.PlayUISound("click")
            showLineContextMenu(self)
        end
    end)
    row:SetScript("OnEnter", function(self)
        if self._playerKey then
            self._bg:SetColorTexture(0.18, 0.14, 0.10, 0.45)
        end
    end)
    row:SetScript("OnLeave", function(self)
        self._bg:SetColorTexture(0, 0, 0, 0)
    end)

    ui.linePool[idx] = row
    return row
end

local function hideLinePool()
    for i = 1, #ui.linePool do
        ui.linePool[i]._playerKey = nil
        ui.linePool[i]._senderName = nil
        ui.linePool[i]._rawText = nil
        ui.linePool[i]._msgId = nil
        ui.linePool[i]._msgCandidateIds = nil
        if ui.linePool[i]._reactionBar then
            ui.linePool[i]._reactionBar:Hide()
        end
        ui.linePool[i]:Hide()
    end
end

---@param row SquawkerGuildChatRow
---@param idx integer
---@return SquawkerGuildReactionPill
local function getOrCreateGuildReactionPill(row, idx)
    local pill = row._reactionPills[idx]
    if pill then
        return pill
    end
    pill = CreateFrame("Button", nil, row._reactionBar) --[[@as SquawkerGuildReactionPill]]
    pill:SetHeight(17)
    pill:RegisterForClicks("LeftButtonUp")

    local bg = pill:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(pill)
    bg:SetColorTexture(0.14, 0.12, 0.09, 0.90)
    pill.bg = bg
    Widgets.AddBorder(pill, Theme.BORDER)

    local icon = pill:CreateTexture(nil, "ARTWORK")
    icon:SetSize(12, 12)
    icon:SetPoint("LEFT", pill, "LEFT", 4, 0)
    pill.icon = icon

    local countText = pill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countText:SetPoint("LEFT", icon, "RIGHT", 3, 0)
    countText:SetJustifyH("LEFT")
    pill.countText = countText

    pill:SetScript("OnClick", function(self)
        local targetRow = self.rowRef
        local Interactions = ns.Interactions
        if Interactions and targetRow and targetRow._msgId and self.reactionId then
            Util.PlayUISound("click")
            Interactions.ToggleReaction("channel:" .. state.channel, targetRow._msgId, self.reactionId, {
                candidateIds = targetRow._msgCandidateIds,
            })
        end
    end)
    pill:SetScript("OnEnter", function(self)
        if GameTooltip and self.reactionLabel then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(self.reactionLabel, 1, 0.9, 0.65)
            if self.actors and #self.actors > 0 then
                GameTooltip:AddLine(table.concat(self.actors, ", "), 0.9, 0.9, 0.9, true)
            end
            GameTooltip:AddLine("Click to toggle", 0.55, 0.85, 0.65)
            GameTooltip:Show()
        end
    end)
    pill:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    row._reactionPills[idx] = pill
    return pill
end

---@param row SquawkerGuildChatRow
---@param summaries SquawkerReactionSummary[]
---@return boolean shown
local function renderGuildRowReactions(row, summaries)
    if type(summaries) ~= "table" or #summaries == 0 then
        row._reactionBar:Hide()
        for i = 1, #row._reactionPills do
            row._reactionPills[i]:Hide()
        end
        return false
    end
    local x = 0
    for i = 1, #summaries do
        local s = summaries[i]
        local pill = getOrCreateGuildReactionPill(row, i)
        pill.rowRef = row
        pill.reactionId = s.id
        pill.reactionLabel = s.label
        pill.actors = s.actors
        pill.icon:SetTexture(s.icon)
        local countStr = tostring(s.count)
        pill.countText:SetText(countStr)
        if s.reactedBySelf then
            pill.bg:SetColorTexture(0.26, 0.20, 0.09, 0.95)
            pill.countText:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
        else
            pill.bg:SetColorTexture(0.13, 0.11, 0.09, 0.90)
            pill.countText:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
        end
        local pillW = 24 + (#countStr * 6)
        pill:SetWidth(pillW)
        pill:ClearAllPoints()
        pill:SetPoint("LEFT", row._reactionBar, "LEFT", x, 0)
        pill:Show()
        x = x + pillW + 4
    end
    for i = #summaries + 1, #row._reactionPills do
        row._reactionPills[i]:Hide()
    end
    row._reactionBar:Show()
    return true
end

local function updateTypingIndicator()
    if not ui.typingText then
        return
    end
    local threadId = "channel:" .. state.channel
    local label = (ns.Typing and ns.Typing.FormatForThread) and ns.Typing.FormatForThread(threadId) or nil
    if label and label ~= "" then
        ui.typingText:SetText("|cffb4a892" .. label .. "|r")
        ui.typingText:Show()
    else
        ui.typingText:SetText("")
        ui.typingText:Hide()
    end
end

local function sendCurrentMessage()
    if not ui.composeInput then
        return
    end
    local text = ui.composeInput:GetText() or ""
    local trimmed = Util.Trim(text)
    if trimmed == "" then
        return
    end
    local chatType = (state.channel == "Officer") and "OFFICER" or "GUILD"
    local sent, unsentRemainder = false, nil
    if Actions.SendChat then
        sent, unsentRemainder = Actions.SendChat(trimmed, chatType)
    end
    if sent then
        if ns.Typing and ns.Typing.NotifyStopped then
            ns.Typing.NotifyStopped()
        end
        local nowEpoch = time and time() or 0
        local chunks = (#trimmed > 255 and Util.SplitChatMessage) and Util.SplitChatMessage(trimmed, 255) or { trimmed }
        local threadId = "channel:" .. state.channel
        if state.replyTarget and state.replyTarget.threadId == threadId and ns.Interactions and ns.Interactions.SendReplyLink then
            ns.Interactions.SendReplyLink(threadId, chunks[1] or trimmed, state.replyTarget, { timestamp = nowEpoch })
            setReplyTarget(nil)
        end
        state.composeHistory:Push(trimmed)
        state.composeHistory:Reset()
        if type(unsentRemainder) == "string" and unsentRemainder ~= "" then
            state.drafts[state.channel] = unsentRemainder
            ui.composeInput:SetText(unsentRemainder)
        else
            state.drafts[state.channel] = ""
            ui.composeInput:SetText("")
        end
        state.pinnedToBottom = true
        prunePendingGuildSends()
        local sentChunkCount = #chunks
        if type(unsentRemainder) == "string" and unsentRemainder ~= "" and Util.SplitChatMessage then
            local remChunks = Util.SplitChatMessage(unsentRemainder, 255)
            sentChunkCount = math.max(1, #chunks - #remChunks)
        end
        local nowMono = GetTime and GetTime() or 0
        for i = 1, sentChunkCount do
            table.insert(state.pendingSends, {
                channel = state.channel,
                text = chunks[i],
                sentAt = nowMono,
                t = nowEpoch,
            })
        end
        schedulePendingGuildPrune()
        GuildChatTab.Refresh()
    end
end

---@param channel "Guild"|"Officer"
function GuildChatTab.SetChannel(channel)
    if channel ~= "Guild" and channel ~= "Officer" then
        channel = "Guild"
    end
    if ui.composeInput then
        state.drafts[state.channel] = ui.composeInput:GetText() or ""
    end
    if ns.Typing and ns.Typing.NotifyStopped then
        ns.Typing.NotifyStopped()
    end
    setReplyTarget(nil)
    state.channel = channel
    state.pinnedToBottom = true
    if ui.composeInput then
        ui.composeInput:SetText(state.drafts[channel] or "")
    end
    if UI.SocialView and UI.SocialView.Refresh then
        UI.SocialView.Refresh()
    end
end

---@return "Guild"|"Officer"
function GuildChatTab.GetChannel()
    return state.channel
end

---@param guildRoster? SquawkerGuildRosterSnapshot
---@return string footerText, string hintText
function GuildChatTab.Refresh(guildRoster)
    if not ui.container then
        return "Guild Chat", ""
    end

    local canOfficer = (guildRoster and guildRoster.canSpeakOfficer)
        or (Actions.CanSpeakInOfficerChat and Actions.CanSpeakInOfficerChat())
        or false
    if not canOfficer and state.channel == "Officer" then
        if ui.composeInput then
            state.drafts["Officer"] = ui.composeInput:GetText() or ""
            ui.composeInput:SetText(state.drafts["Guild"] or "")
        end
        state.channel = "Guild"
    end

    if ui.topBar then
        ui.topBar:SetShown(canOfficer)
    end
    if ui.officerBtn then
        ui.officerBtn:SetShown(canOfficer)
    end
    if ui.feedPanel and ui.composeRow then
        ui.feedPanel:ClearAllPoints()
        if canOfficer and ui.topBar then
            ui.feedPanel:SetPoint("TOPLEFT", ui.topBar, "BOTTOMLEFT", 0, -5)
        else
            ui.feedPanel:SetPoint("TOPLEFT", ui.container, "TOPLEFT", 0, 0)
        end
        ui.feedPanel:SetPoint("BOTTOMRIGHT", ui.composeRow, "TOPRIGHT", 0, 16)
    end

    local guildUnread = Store.GetUnread and Store.GetUnread("channel:Guild") or 0
    local officerUnread = Store.GetUnread and Store.GetUnread("channel:Officer") or 0

    -- Clear unread for the actively viewed guild channel (ancestor-aware)
    local activeThreadId = "channel:" .. state.channel
    local isVis = ui.container and (ui.container.IsVisible and ui.container:IsVisible() or ui.container:IsShown())
    local socialVisible = (not UI.MainWindow) or (not UI.MainWindow.IsTabVisible) or UI.MainWindow.IsTabVisible("social")
    if Store.ClearUnread and isVis and socialVisible then
        local hadUnread = (state.channel == "Guild" and guildUnread > 0) or (state.channel == "Officer" and officerUnread > 0)
        if hadUnread then
            Store.ClearUnread(activeThreadId)
            if state.channel == "Guild" then guildUnread = 0 else officerUnread = 0 end
            if UI.MainWindow and UI.MainWindow.UpdateUnreadBadge then
                UI.MainWindow.UpdateUnreadBadge()
            end
        end
    end

    Widgets.SetTabActive(
        ui.guildBtn,
        state.channel == "Guild",
        guildUnread > 0 and string.format("Guild |cffffd100(%d)|r", guildUnread) or "Guild"
    )
    if ui.officerBtn then
        Widgets.SetTabActive(
            ui.officerBtn,
            state.channel == "Officer",
            officerUnread > 0 and string.format("Officer |cffffd100(%d)|r", officerUnread) or "Officer"
        )
    end

    -- Update compose placeholder
    if ui.composeInput and ui.composeInput.placeholder then
        ui.composeInput.placeholder:SetText(
            state.channel == "Officer" and "Message Officer chat..." or "Message Guild chat..."
        )
    end

    -- Gather messages
    local channelId = Store.GetChannelId and Store.GetChannelId(state.channel) or nil
    local feedItems = channelId and Store.GetFeed and Store.GetFeed("all", channelId, nil, nil, nil, MAX_RENDERED_LINES) or {}

    ---@type { t: integer, text: string, rawText?: string, playerKey?: string, senderName?: string }[]
    local lines = {}
    local chanHex = Util.GetChannelColor and Util.GetChannelColor(state.channel) or "40ff40"

    for i = 1, #feedItems do
        local item = feedItems[i]
        local p = Store.GetPlayer and Store.GetPlayer(item.playerKey) or nil
        local senderName = (p and p.name) or Util.StripRealm(item.playerKey or "")
        local senderClass = p and p.class or nil
        local ts = Util.FormatMessageTimestamp and Util.FormatMessageTimestamp(item.t) or ""
        local tsPrefix = (ts ~= "") and ("|cff7c7568" .. ts .. "|r ") or ""
        local body = Util.FormatChatText and Util.FormatChatText(item.m or "") or (item.m or "")
        local repeatTag = (item.repeatCount and item.repeatCount > 1)
            and (" |cff8c96a6(x" .. tostring(item.repeatCount) .. ")|r")
            or ""
        local formatted = tsPrefix
            .. Util.ColorizeName(senderName, senderClass)
            .. ": |cff" .. chanHex .. body .. "|r"
            .. repeatTag
        table.insert(lines, {
            t = item.t or 0,
            text = formatted,
            rawText = item.m,
            playerKey = item.playerKey,
            senderName = senderName,
        })
    end

    if state.channel == "Guild" and Store.GetGuildNotices then
        local notices = Store.GetGuildNotices()
        for i = 1, #notices do
            local n = notices[i]
            local ts = Util.FormatMessageTimestamp and Util.FormatMessageTimestamp(n.t) or ""
            local tsPrefix = (ts ~= "") and ("|cff7c7568" .. ts .. "|r ") or ""
            local body = Util.FormatChatText and Util.FormatChatText(n.m or "") or (n.m or "")
            local formatted
            if n.kind == "motd" then
                formatted = tsPrefix .. "|cff80ff80[MOTD]|r " .. body
            else
                formatted = tsPrefix .. "|cffffd100[Guild]|r " .. body
            end
            table.insert(lines, {
                t = n.t or 0,
                text = formatted,
                playerKey = n.senderKey,
                senderName = n.senderName,
            })
        end
        table.sort(lines, function(a, b)
            return (a.t or 0) < (b.t or 0)
        end)
        while #lines > MAX_RENDERED_LINES do
            table.remove(lines, 1)
        end
    end

    prunePendingGuildSends()
    if #state.pendingSends > 0 then
        local selfKey, selfName, selfClass = resolveSelfGuildSender()
        for i = 1, #state.pendingSends do
            local pend = state.pendingSends[i]
            if pend.channel == state.channel then
                local ts = Util.FormatMessageTimestamp and Util.FormatMessageTimestamp(pend.t) or ""
                local tsPrefix = (ts ~= "") and ("|cff7c7568" .. ts .. "|r ") or ""
                local body = Util.FormatChatText and Util.FormatChatText(pend.text) or pend.text
                table.insert(lines, {
                    t = pend.t,
                    text = tsPrefix .. Util.ColorizeName(selfName, selfClass) .. ": |cff" .. chanHex .. body .. "|r",
                    rawText = pend.text,
                    playerKey = selfKey,
                    senderName = selfName,
                })
            end
        end
    end

    hideLinePool()
    local contentW = math.max(180, Widgets.GetMeasuredWidth(ui.scrollFrame, 340) - 4)
    ui.scrollChild:SetWidth(contentW)
    local fontSize = (Store.GetChatFontSize and Store.GetChatFontSize()) or 13
    local yOffset = 0

    local Interactions = ns.Interactions
    local threadId = "channel:" .. state.channel
    for i = 1, #lines do
        local entry = lines[i]
        local row = getOrCreateLine(i)
        row._playerKey = entry.playerKey
        row._senderName = entry.senderName
        row._rawText = entry.rawText
        row._msgId = nil
        row._msgCandidateIds = nil

        local displayText = entry.text
        local hasReactionBar = false
        if Interactions and type(entry.rawText) == "string" and entry.rawText ~= "" then
            local candidates = Interactions.GetCandidateMessageIds(entry.playerKey, entry.t, entry.rawText)
            if #candidates > 0 then
                row._msgCandidateIds = candidates
                local summaries, canonicalId = Interactions.GetReactionsForMessage(threadId, entry.playerKey, entry.t, entry.rawText)
                row._msgId = canonicalId or candidates[1]
                hasReactionBar = renderGuildRowReactions(row, summaries)
                local replyRef = Interactions.GetReplyForMessage(threadId, entry.playerKey, entry.t, entry.rawText)
                if replyRef then
                    local snippetPart = (replyRef.targetSnippet and replyRef.targetSnippet ~= "")
                        and (": " .. replyRef.targetSnippet)
                        or ""
                    displayText = "|cff9a8f7c> Replying to |r|cffd4c29a" .. (replyRef.targetSender or "Someone") .. "|r|cff9a8f7c" .. snippetPart .. "|r\n" .. displayText
                end
            else
                renderGuildRowReactions(row, {})
            end
        else
            renderGuildRowReactions(row, {})
        end

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", ui.scrollChild, "TOPLEFT", 0, -yOffset)
        row:SetWidth(contentW)
        Widgets.ApplyChatFont(row._text, fontSize)
        row._text:SetWidth(math.max(120, contentW - 12))
        row._text:SetText(displayText)
        local textH = row._text:GetStringHeight() or (fontSize + 4)
        local rowH = math.max(fontSize + 6, math.ceil(textH) + (LINE_PAD_Y * 2)) + (hasReactionBar and 20 or 0)
        row:SetHeight(rowH)
        row:Show()
        yOffset = yOffset + rowH
    end

    if #lines == 0 then
        ui.emptyText:SetText(
            state.channel == "Officer"
                and "No Officer chat messages yet.\nType below to send a message."
                or "No Guild chat messages yet.\nType below to say hello!"
        )
        ui.emptyText:Show()
    else
        ui.emptyText:Hide()
    end

    state.lastContentHeight = math.max(1, yOffset)
    ui.scrollChild:SetHeight(state.lastContentHeight)
    if state.pinnedToBottom then
        ui.scrollFrame:SetVerticalScroll(getMaxScroll())
    else
        local maxScroll = getMaxScroll()
        if (ui.scrollFrame:GetVerticalScroll() or 0) > maxScroll then
            ui.scrollFrame:SetVerticalScroll(maxScroll)
        end
    end
    updateScrollbar()
    updateTypingIndicator()
    updateReplyBanner()

    return string.format("%s Chat · %d message%s", state.channel, #lines, #lines == 1 and "" or "s"),
        "Enter to send · Right-click sender for options"
end

function GuildChatTab.OnActivate()
    state.pinnedToBottom = true
end

function GuildChatTab.OnDeactivate()
    if ns.Typing and ns.Typing.NotifyStopped then
        ns.Typing.NotifyStopped()
    end
    if ui.composeInput then
        state.drafts[state.channel] = ui.composeInput:GetText() or ""
        ui.composeInput:ClearFocus()
    end
end

function GuildChatTab.OnSizeChanged()
    if not ui.container or not ui.container:IsShown() then
        return
    end
    GuildChatTab.Refresh()
end

---@param container Frame
---@param mainFrame Frame
function GuildChatTab.Mount(container, mainFrame)
    if ui.container then
        return
    end
    ui.container = container
    ui.mainFrame = mainFrame

    -- Top bar: Guild / Officer channel toggle + Open in Chat button
    local topBar = CreateFrame("Frame", nil, container)
    topBar:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)
    topBar:SetPoint("TOPRIGHT", container, "TOPRIGHT", 0, 0)
    topBar:SetHeight(22)
    ui.topBar = topBar

    local guildBtn = Widgets.CreateTabButton(topBar, "Guild", function()
        GuildChatTab.SetChannel("Guild")
    end, { width = 76, height = 20 })
    guildBtn:SetPoint("LEFT", topBar, "LEFT", 0, 0)
    ui.guildBtn = guildBtn

    local officerBtn = Widgets.CreateTabButton(topBar, "Officer", function()
        GuildChatTab.SetChannel("Officer")
    end, { width = 78, height = 20 })
    officerBtn:SetPoint("LEFT", guildBtn, "RIGHT", 4, 0)
    officerBtn:Hide()
    ui.officerBtn = officerBtn
    topBar:Hide()

    -- Bottom compose row
    local composeRow = CreateFrame("Frame", nil, container)
    composeRow:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", 0, 0)
    composeRow:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 0, 0)
    composeRow:SetHeight(COMPOSE_HEIGHT)
    ui.composeRow = composeRow

    local sendBtn = Widgets.CreateActionButton(composeRow, "Send", sendCurrentMessage)
    sendBtn:SetSize(58, COMPOSE_HEIGHT)
    sendBtn:SetPoint("RIGHT", composeRow, "RIGHT", 0, 0)
    ui.sendBtn = sendBtn

    local composeInput = Widgets.CreateTextInput(composeRow, {
        placeholder = "Message Guild chat...",
        maxLetters = 510,
        onEnter = function()
            sendCurrentMessage()
        end,
        onChanged = function(txt, userInput)
            if userInput and ns.Typing and ns.Typing.NotifyTextChanged then
                ns.Typing.NotifyTextChanged("channel:" .. state.channel, txt)
            end
        end,
        onBlur = function()
            if ns.Typing and ns.Typing.NotifyStopped then
                ns.Typing.NotifyStopped()
            end
        end,
    })
    composeInput:SetPoint("TOPLEFT", composeRow, "TOPLEFT", 0, 0)
    composeInput:SetPoint("BOTTOMRIGHT", sendBtn, "BOTTOMLEFT", -4, 0)
    composeInput.editBox:SetScript("OnKeyDown", function(self, key)
        if key == "UP" then
            local nextText, changed = state.composeHistory:Step(-1, self:GetText() or "")
            if changed and nextText then
                self:SetText(nextText)
                if self.SetCursorPosition then
                    self:SetCursorPosition(#nextText)
                end
            end
        elseif key == "DOWN" then
            local nextText, changed = state.composeHistory:Step(1, self:GetText() or "")
            if changed and nextText then
                self:SetText(nextText)
                if self.SetCursorPosition then
                    self:SetCursorPosition(#nextText)
                end
            end
        end
    end)
    composeInput.editBox:SetScript("OnEscapePressed", function(self)
        if state.replyTarget then
            setReplyTarget(nil)
        end
        self:ClearFocus()
    end)
    if Widgets.RegisterLinkInsertTarget then
        Widgets.RegisterLinkInsertTarget(composeInput.editBox, function()
            local isVis = ui.container and (ui.container.IsVisible and ui.container:IsVisible() or ui.container:IsShown())
            return isVis and true or false
        end)
    end
    if ns.FocusGuard and ns.FocusGuard.Register then
        ns.FocusGuard.Register(composeInput.editBox, {
            worldOnly = false,
            borderFrame = composeInput,
            onRollback = function(restoredText)
                state.drafts[state.channel] = restoredText
                if composeInput.placeholder then
                    composeInput.placeholder:SetShown(restoredText == "")
                end
            end,
        })
    end
    ui.composeInput = composeInput

    -- Non-jumping typing status strip reserved between feedPanel and composeRow
    local typingBar = CreateFrame("Frame", nil, container)
    typingBar:SetPoint("BOTTOMLEFT", composeRow, "TOPLEFT", 4, 1)
    typingBar:SetPoint("BOTTOMRIGHT", composeRow, "TOPRIGHT", -4, 1)
    typingBar:SetHeight(14)
    ui.typingBar = typingBar

    local typingText = typingBar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    typingText:SetAllPoints(typingBar)
    typingText:SetJustifyH("LEFT")
    typingText:SetWordWrap(false)
    typingText:Hide()
    ui.typingText = typingText

    if ns.Typing and ns.Typing.RegisterListener then
        ns.Typing.RegisterListener(function(tid)
            if tid == ("channel:" .. state.channel) then
                updateTypingIndicator()
            end
        end)
    end

    local replyBanner = CreateFrame("Frame", nil, container)
    replyBanner:SetPoint("BOTTOMLEFT", composeRow, "TOPLEFT", 0, 2)
    replyBanner:SetPoint("BOTTOMRIGHT", composeRow, "TOPRIGHT", 0, 2)
    replyBanner:SetHeight(20)
    local replyBg = replyBanner:CreateTexture(nil, "BACKGROUND")
    replyBg:SetAllPoints(replyBanner)
    replyBg:SetColorTexture(0.14, 0.12, 0.08, 0.92)
    Widgets.AddBorder(replyBanner, Theme.BORDER)
    local replyClose = CreateFrame("Button", nil, replyBanner)
    replyClose:SetSize(18, 18)
    replyClose:SetPoint("RIGHT", replyBanner, "RIGHT", -2, 0)
    local replyCloseFS = replyClose:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    replyCloseFS:SetPoint("CENTER", replyClose, "CENTER", 0, 0)
    replyCloseFS:SetText("x")
    replyCloseFS:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
    replyClose:SetScript("OnClick", function()
        Util.PlayUISound("click")
        setReplyTarget(nil)
    end)
    local replyBannerText = replyBanner:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    replyBannerText:SetPoint("LEFT", replyBanner, "LEFT", 6, 0)
    replyBannerText:SetPoint("RIGHT", replyClose, "LEFT", -4, 0)
    replyBannerText:SetJustifyH("LEFT")
    replyBannerText:SetWordWrap(false)
    replyBanner:Hide()
    ui.replyBanner = replyBanner
    ui.replyBannerText = replyBannerText
    ui.replyBannerClose = replyClose

    if ns.Interactions and ns.Interactions.RegisterListener then
        ns.Interactions.RegisterListener(function(tid)
            if tid == ("channel:" .. state.channel) and ui.container and ui.container:IsShown() then
                GuildChatTab.Refresh()
            end
        end)
    end

    -- Message feed panel
    local feedPanel = CreateFrame("Frame", nil, container)
    feedPanel:SetPoint("TOPLEFT", topBar, "BOTTOMLEFT", 0, -5)
    feedPanel:SetPoint("BOTTOMRIGHT", composeRow, "TOPRIGHT", 0, 16)
    Widgets.StylePanel(feedPanel, Theme.PANEL_BG, Theme.BORDER_SUBTLE)
    ui.feedPanel = feedPanel

    local scrollFrame = CreateFrame("ScrollFrame", nil, feedPanel)
    scrollFrame:SetPoint("TOPLEFT", feedPanel, "TOPLEFT", 4, -4)
    scrollFrame:SetPoint("BOTTOMRIGHT", feedPanel, "BOTTOMRIGHT", -16, 4)
    scrollFrame:EnableMouseWheel(true)
    ui.scrollFrame = scrollFrame

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(300, 1)
    scrollFrame:SetScrollChild(scrollChild)
    ui.scrollChild = scrollChild

    ui.scrollTrack = Widgets.CreateScrollbar(feedPanel, 10, function(fraction)
        local maxScroll = getMaxScroll()
        local target = math.floor((fraction * maxScroll) + 0.5)
        scrollFrame:SetVerticalScroll(target)
        state.pinnedToBottom = (maxScroll - target) <= 8
        updateScrollbar()
    end)
    ui.scrollTrack:SetPoint("TOPRIGHT", feedPanel, "TOPRIGHT", -3, -4)
    ui.scrollTrack:SetPoint("BOTTOMRIGHT", feedPanel, "BOTTOMRIGHT", -3, 4)

    scrollFrame:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = getMaxScroll()
        local cur = self:GetVerticalScroll() or 0
        local nextVal = math.max(0, math.min(maxScroll, cur - (delta * 36)))
        self:SetVerticalScroll(nextVal)
        state.pinnedToBottom = (maxScroll - nextVal) <= 8
        updateScrollbar()
    end)

    local jumpBtn = Widgets.CreateActionButton(feedPanel, "Latest", scrollToBottom)
    jumpBtn:SetSize(64, 20)
    jumpBtn:SetPoint("BOTTOMRIGHT", feedPanel, "BOTTOMRIGHT", -20, 6)
    jumpBtn:Hide()
    ui.jumpBtn = jumpBtn

    ui.emptyText = feedPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.emptyText:SetPoint("CENTER", scrollFrame, "CENTER", 0, 0)
    ui.emptyText:SetJustifyH("CENTER")
    ui.emptyText:Hide()
end
