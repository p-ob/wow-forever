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
local COMPOSE_MAX_BYTES = 1000
local COMPOSE_COUNTER_THRESHOLD = 200

local ui = {
    container = nil,
    mainFrame = nil,
    topBar = nil,
    guildBtn = nil,
    officerBtn = nil,
    searchBox = nil,
    feedPanel = nil,
    scrollFrame = nil,
    scrollChild = nil,
    scrollTrack = nil,
    jumpBtn = nil,
    emptyText = nil,
    composeRow = nil,
    insertBtn = nil,
    composeInput = nil,
    composeCounter = nil,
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
    searchQuery = "",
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

---@param text string
---@return string
local function normalizeLinkStrippedText(text)
    local unlinked = text:gsub("|H[^|]+|h%[(.-)%]|h", "%1")
    return Util.Trim(Util.StripChatFormatting(unlinked))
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
    local strippedNeedle = Util.Trim(Util.StripChatFormatting(needle))
    local unlinkedNeedle = normalizeLinkStrippedText(needle)
    if strippedNeedle ~= "" or unlinkedNeedle ~= "" then
        for i = 1, #list do
            local p = list[i]
            if p.channel == channelName then
                if strippedNeedle ~= "" and Util.Trim(Util.StripChatFormatting(p.text)) == strippedNeedle then
                    table.remove(list, i)
                    return true
                end
                if unlinkedNeedle ~= "" and normalizeLinkStrippedText(p.text) == unlinkedNeedle then
                    table.remove(list, i)
                    return true
                end
            end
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
    if ui.updateScroll then
        ui.updateScroll(state.lastContentHeight)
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
---@field _highlight? Texture
---@field _text FontString
---@field _reactionBar Frame
---@field _reactionPills SquawkerGuildReactionPill[]
---@field _playerKey? string
---@field _senderName? string
---@field _rawText? string
---@field _msgRef? SquawkerMessage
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
    local rawText = row and row._rawText or nil
    local msgRef = row and row._msgRef or nil
    local cleanCopy = Util.StripChatFormatting(tostring(rawText or ""))
    local playerKey = row and row._playerKey or nil
    local displayName = row and row._senderName or nil
    if not playerKey or playerKey == "" then
        if cleanCopy == "" then
            return
        end
        ---@type SquawkerContextMenuItem[]
        local noticeItems = {
            {
                label = "Copy Message",
                onClick = function()
                    if UI.CopyDialog then
                        UI.CopyDialog.Show(cleanCopy, "Copy Message (Ctrl+C)")
                    end
                end,
            },
        }
        Widgets.ShowContextMenu(state.channel .. " Notice", noticeItems)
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

    if cleanCopy ~= "" then
        table.insert(items, {
            label = "Copy Message",
            onClick = function()
                if UI.CopyDialog then
                    UI.CopyDialog.Show(cleanCopy, "Copy Message (Ctrl+C)")
                end
            end,
        })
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
    if Actions.EchoChatLink then
        table.insert(items, { isDivider = true })
        table.insert(items, {
            label = "Echo to Blizzard Chat (Report)",
            onClick = function()
                Actions.EchoChatLink(playerKey, Store.GetPlayer(playerKey), msgRef)
            end,
        })
    end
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

    local highlight = row:CreateTexture(nil, "BACKGROUND")
    highlight:SetAllPoints(row)
    Widgets.SetColor(highlight, Theme.ROW_MATCH)
    highlight:Hide()
    row._highlight = highlight

    local bg = row:CreateTexture(nil, "BACKGROUND", nil, 1)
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

    Widgets.AttachChatHyperlinks(row)
    row:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" and (self._playerKey or (type(self._rawText) == "string" and self._rawText ~= "")) then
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
        ui.linePool[i]._msgRef = nil
        ui.linePool[i]._msgId = nil
        ui.linePool[i]._msgCandidateIds = nil
        if ui.linePool[i]._highlight then
            ui.linePool[i]._highlight:Hide()
        end
        if ui.linePool[i]._reactionBar then
            ui.linePool[i]._reactionBar:Hide()
        end
        ui.linePool[i]:Hide()
    end
end

---@param text? string
local function updateComposeCounter(text)
    if not ui.composeCounter or not ui.composeInput then
        return
    end
    local s = type(text) == "string" and text or ""
    local len = #s
    local eb = ui.composeInput.editBox
    if len < COMPOSE_COUNTER_THRESHOLD then
        if ui.composeCounter:IsShown() then
            ui.composeCounter:Hide()
            if eb and state.lastComposeRightInset ~= 8 then
                state.lastComposeRightInset = 8
                eb:ClearAllPoints()
                eb:SetPoint("TOPLEFT", ui.composeInput, "TOPLEFT", 8, 0)
                eb:SetPoint("BOTTOMRIGHT", ui.composeInput, "BOTTOMRIGHT", -8, 0)
            end
        end
        return
    end
    if len <= 255 then
        ui.composeCounter:SetText(string.format("%d/255", len))
        ui.composeCounter:SetTextColor(0.95, 0.72, 0.30)
    else
        local chunks = Util.SplitChatMessage and Util.SplitChatMessage(s, 255) or { s }
        local n = math.max(2, #chunks)
        ui.composeCounter:SetText(string.format("%d/255 (%d msgs)", len, n))
        ui.composeCounter:SetTextColor(0.95, 0.80, 0.42)
    end
    ui.composeCounter:Show()
    if eb then
        local cw = (ui.composeCounter.GetStringWidth and ui.composeCounter:GetStringWidth()) or 48
        if cw < 36 then
            cw = 48
        end
        local rightInset = math.ceil(cw) + 12
        if state.lastComposeRightInset ~= rightInset then
            state.lastComposeRightInset = rightInset
            eb:ClearAllPoints()
            eb:SetPoint("TOPLEFT", ui.composeInput, "TOPLEFT", 8, 0)
            eb:SetPoint("BOTTOMRIGHT", ui.composeInput, "BOTTOMRIGHT", -rightInset, 0)
        end
    end
end

---@param isOpen boolean
local function updateInsertButtonState(isOpen)
    if not ui.insertBtn then
        return
    end
    if isOpen then
        if ui.insertBtn._bg then
            Widgets.SetColor(ui.insertBtn._bg, Theme.TAB_ACTIVE)
        end
        Widgets.SetBorderColor(ui.insertBtn, Theme.BORDER_GOLD)
        if ui.insertBtn._label then
            ui.insertBtn._label:SetTextColor(1, 0.90, 0.56)
        end
    else
        if ui.insertBtn._bg then
            Widgets.SetColor(ui.insertBtn._bg, Theme.CONTROL_BG)
        end
        Widgets.SetBorderColor(ui.insertBtn, Theme.BORDER_SUBTLE)
        if ui.insertBtn._label then
            ui.insertBtn._label:SetTextColor(0.92, 0.86, 0.74)
        end
    end
end

---@param text string
---@param keepFocus? boolean
---@return boolean inserted
local function insertTextIntoGuildCompose(text, keepFocus)
    if type(text) ~= "string" or text == "" or not ui.composeInput or not ui.composeInput.editBox then
        return false
    end
    local eb = ui.composeInput.editBox
    local current = eb:GetText() or ""
    if #current + #text + 1 > COMPOSE_MAX_BYTES then
        Util.Print("Message is too long to insert that link.")
        return false
    end
    local needsSpace = (current ~= "" and not current:match("%s$") and not text:match("^%s"))
    local nextText = needsSpace and (current .. " " .. text) or (current .. text)
    eb:SetText(nextText)
    if eb.SetCursorPosition then
        eb:SetCursorPosition(#nextText)
    end
    state.drafts[state.channel] = nextText
    updateComposeCounter(nextText)
    if keepFocus ~= false then
        eb:SetFocus()
    end
    return true
end

---@param row SquawkerGuildChatRow
---@param summaries SquawkerReactionSummary[]
---@return boolean shown
local function renderGuildRowReactions(row, summaries)
    return Widgets.RenderReactionPills(row._reactionBar, row._reactionPills, summaries, function(reactionId)
        local Interactions = ns.Interactions
        if Interactions and row._msgId then
            Interactions.ToggleReaction("channel:" .. state.channel, row._msgId, reactionId, {
                candidateIds = row._msgCandidateIds,
            })
        end
    end)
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
        local expanded = Util.ExpandChatTokens and Util.ExpandChatTokens(trimmed) or trimmed
        local chunks = (#expanded > 255 and Util.SplitChatMessage) and Util.SplitChatMessage(expanded, 255) or { expanded }
        local threadId = "channel:" .. state.channel
        if state.replyTarget and state.replyTarget.threadId == threadId and ns.Interactions and ns.Interactions.SendReplyLink then
            ns.Interactions.SendReplyLink(threadId, chunks[1] or expanded, state.replyTarget, { timestamp = nowEpoch })
            setReplyTarget(nil)
        end
        local sentChunkCount = #chunks
        if type(unsentRemainder) == "string" and unsentRemainder ~= "" and Util.SplitChatMessage then
            local remChunks = Util.SplitChatMessage(unsentRemainder, 255)
            sentChunkCount = math.max(1, #chunks - #remChunks)
        end
        if ns.Interactions and ns.Interactions.SendSpellLinks then
            for ci = 1, sentChunkCount do
                local chunkText = chunks[ci]
                if type(chunkText) == "string" and chunkText:find("|Hspell:", 1, true) then
                    ns.Interactions.SendSpellLinks(threadId, chunkText, { timestamp = nowEpoch })
                end
            end
        end
        state.composeHistory:Push(trimmed)
        state.composeHistory:Reset()
        if type(unsentRemainder) == "string" and unsentRemainder ~= "" then
            state.drafts[state.channel] = unsentRemainder
            ui.composeInput:SetText(unsentRemainder)
            updateComposeCounter(unsentRemainder)
        else
            state.drafts[state.channel] = ""
            ui.composeInput:SetText("")
            updateComposeCounter("")
        end
        state.pinnedToBottom = true
        prunePendingGuildSends()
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
    if ns._ChatUI and ns._ChatUI.CloseInsertPicker then
        ns._ChatUI.CloseInsertPicker()
    end
    setReplyTarget(nil)
    state.channel = channel
    state.pinnedToBottom = true
    if ui.composeInput then
        local restored = state.drafts[channel] or ""
        ui.composeInput:SetText(restored)
        updateComposeCounter(restored)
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
        ui.topBar:Show()
    end
    if ui.officerBtn then
        ui.officerBtn:SetShown(canOfficer)
    end
    if ui.feedPanel and ui.composeRow then
        ui.feedPanel:ClearAllPoints()
        if ui.topBar then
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
    local posSearchQuery, excludeSearchTerms = Util.ParseSearchQuery(state.searchQuery)
    local searchNeedle = posSearchQuery:lower()
    local hasSearchFilter = (searchNeedle ~= "") or (#excludeSearchTerms > 0)
    local alertKeywords, alertSelfName = nil, nil
    if not hasSearchFilter and Store.GetActiveAlertKeywords and Util.HighlightAlertKeywords then
        alertKeywords, alertSelfName = Store.GetActiveAlertKeywords()
    end
    local feedItems = channelId and Store.GetFeed and Store.GetFeed("all", channelId, nil, nil, hasSearchFilter and state.searchQuery or nil, MAX_RENDERED_LINES) or {}
    local guildNotices = (state.channel == "Guild" and Store.GetGuildNotices)
        and Store.GetGuildNotices(hasSearchFilter and state.searchQuery or nil)
        or nil
    local Ding = ns.Ding
    local guildDingIndex = (guildNotices and #guildNotices > 0 and Ding and Ding.BuildEchoIndex)
        and Ding.BuildEchoIndex(guildNotices, function(n) return n.kind == "ding" end)
        or nil

    ---@type { t: integer, text: string, rawText?: string, playerKey?: string, senderName?: string, dingId?: string, isMatch?: boolean, msgRef?: SquawkerMessage }[]
    local lines = {}
    local chanHex = Util.GetChannelColor and Util.GetChannelColor(state.channel) or "40ff40"

    for i = 1, #feedItems do
        local item = feedItems[i]
        if not (guildDingIndex and Ding and Ding.IsDuplicateNormalChat and Ding.IsDuplicateNormalChat(guildDingIndex, item.playerKey, item.t, item.m)) then
            local p = Store.GetPlayer and Store.GetPlayer(item.playerKey) or nil
            local isSelf = Util.IsSelfPlayer and Util.IsSelfPlayer(item.playerKey, p) or false
            local senderName = (p and p.name) or Util.StripRealm(item.playerKey or "")
            local senderClass = p and p.class or nil
            local ts = Util.FormatMessageTimestamp and Util.FormatMessageTimestamp(item.t) or ""
            local tsPrefix = (ts ~= "") and ("|cff7c7568" .. ts .. "|r ") or ""
            local rawBody = Util.FormatChatText and Util.FormatChatText(item.m or "") or (item.m or "")
            local body, isMatch
            if posSearchQuery ~= "" and Util.HighlightText then
                body, isMatch = Util.HighlightText(rawBody, posSearchQuery, "ffd84d")
            elseif not isSelf and (alertKeywords or alertSelfName) and Util.HighlightAlertKeywords then
                body, isMatch = Util.HighlightAlertKeywords(rawBody, alertKeywords, alertSelfName, "ffaa33")
            else
                body, isMatch = rawBody, false
            end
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
                isMatch = isMatch,
                msgRef = item.msg,
            })
        end
    end

    if guildNotices then
        for i = 1, #guildNotices do
            local n = guildNotices[i]
            local ts = Util.FormatMessageTimestamp and Util.FormatMessageTimestamp(n.t) or ""
            local tsPrefix = (ts ~= "") and ("|cff7c7568" .. ts .. "|r ") or ""
            local rawBody = Util.FormatChatText and Util.FormatChatText(n.m or "") or (n.m or "")
            local body, isMatch = rawBody, false
            if posSearchQuery ~= "" and Util.HighlightText then
                body, isMatch = Util.HighlightText(rawBody, posSearchQuery, "ffd84d")
            end
            local formatted
            local isDing = (n.kind == "ding")
            if n.kind == "motd" then
                formatted = tsPrefix .. "|cff80ff80[MOTD]|r " .. body
            elseif isDing then
                formatted = tsPrefix .. "|cffffd100[Ding!]|r " .. body
            else
                formatted = tsPrefix .. "|cffffd100[Guild]|r " .. body
            end
            table.insert(lines, {
                t = n.t or 0,
                text = formatted,
                rawText = n.m or "",
                playerKey = n.senderKey,
                senderName = n.senderName,
                dingId = isDing and n.dingId or nil,
                isMatch = isMatch,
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
    if #state.pendingSends > 0 and not hasSearchFilter then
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
        row._msgRef = entry.msgRef
        row._msgId = nil
        row._msgCandidateIds = nil
        if row._highlight then
            row._highlight:SetShown(entry.isMatch and true or false)
        end

        local displayText = entry.text
        local hasReactionBar = false
        if Interactions and type(entry.dingId) == "string" and entry.dingId ~= "" then
            row._msgId = entry.dingId
            row._msgCandidateIds = { entry.dingId }
            local isSelfDing = (type(entry.playerKey) == "string" and entry.playerKey ~= "")
                and Util.IsSelfPlayer
                and Util.IsSelfPlayer(entry.playerKey, Store.GetPlayer and Store.GetPlayer(entry.playerKey) or nil)
            local summaries = Interactions.GetReactionsForId
                and Interactions.GetReactionsForId(threadId, entry.dingId, not isSelfDing)
                or {}
            hasReactionBar = renderGuildRowReactions(row, summaries)
        elseif Interactions and type(entry.rawText) == "string" and entry.rawText ~= "" then
            local candidates = Interactions.GetCandidateMessageIds(entry.playerKey, entry.t, entry.rawText)
            if #candidates > 0 then
                local lookupOpts = { candidates = candidates }
                row._msgCandidateIds = candidates
                local summaries, canonicalId = Interactions.GetReactionsForMessage(threadId, entry.playerKey, entry.t, entry.rawText, lookupOpts)
                row._msgId = canonicalId or candidates[1]
                hasReactionBar = renderGuildRowReactions(row, summaries)
                if Interactions.GetSpellLinksForMessage and Interactions.ApplySpellLinksToText
                    and (not Interactions.HasSpellLinksForThread or Interactions.HasSpellLinksForThread(threadId))
                then
                    local spellLinks = Interactions.GetSpellLinksForMessage(threadId, entry.playerKey, entry.t, entry.rawText, lookupOpts)
                    if spellLinks and #spellLinks > 0 then
                        displayText = Interactions.ApplySpellLinksToText(displayText, spellLinks)
                    end
                end
                local replyRef = Interactions.GetReplyForMessage(threadId, entry.playerKey, entry.t, entry.rawText, lookupOpts)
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
        if hasSearchFilter then
            ui.emptyText:SetText("No " .. state.channel .. " messages match \"" .. tostring(state.searchQuery) .. "\".")
        else
            ui.emptyText:SetText(
                state.channel == "Officer"
                    and "No Officer chat messages yet.\nType below to send a message."
                    or "No Guild chat messages yet.\nType below to say hello!"
            )
        end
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
    if ns._ChatUI and ns._ChatUI.CloseInsertPicker then
        ns._ChatUI.CloseInsertPicker()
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

    -- Top bar: Guild / Officer channel toggle + in-thread search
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

    local searchBox = Widgets.CreateSearchBox(topBar, "Filter chat...", function(q)
        state.searchQuery = Util.Trim(q or "")
        GuildChatTab.Refresh()
    end)
    searchBox:SetSize(160, 20)
    searchBox:SetPoint("RIGHT", topBar, "RIGHT", 0, 0)
    ui.searchBox = searchBox

    -- Bottom compose row
    local composeRow = CreateFrame("Frame", nil, container)
    composeRow:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", 0, 0)
    composeRow:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 0, 0)
    composeRow:SetHeight(COMPOSE_HEIGHT)
    ui.composeRow = composeRow

    local insertBtn = Widgets.CreateActionButton(composeRow, "+", function()
        if ns._ChatUI and ns._ChatUI.ToggleInsertPicker then
            ns._ChatUI.ToggleInsertPicker(ui.insertBtn, {
                onInsert = insertTextIntoGuildCompose,
                onStateChange = updateInsertButtonState,
                onFocusAfterClose = function()
                    if ui.composeInput and ui.composeInput.editBox then
                        ui.composeInput.editBox:SetFocus()
                    end
                end,
                anchorPoint = "BOTTOMLEFT",
                anchorRelPoint = "TOPLEFT",
            })
        end
    end)
    insertBtn:SetSize(26, COMPOSE_HEIGHT)
    insertBtn:SetPoint("LEFT", composeRow, "LEFT", 0, 0)
    Widgets.AttachTooltip(insertBtn, "Insert Link", "Insert quests, bag items, equipped gear, abilities, location, or map pin.")
    ui.insertBtn = insertBtn

    local sendBtn = Widgets.CreateActionButton(composeRow, "Send", sendCurrentMessage)
    sendBtn:SetSize(58, COMPOSE_HEIGHT)
    sendBtn:SetPoint("RIGHT", composeRow, "RIGHT", 0, 0)
    ui.sendBtn = sendBtn

    local composeInput = Widgets.CreateTextInput(composeRow, {
        placeholder = "Message Guild chat...",
        maxLetters = COMPOSE_MAX_BYTES,
        onEnter = function()
            sendCurrentMessage()
        end,
        onChanged = function(txt, userInput)
            updateComposeCounter(txt)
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
    composeInput:SetPoint("TOPLEFT", insertBtn, "TOPRIGHT", 4, 0)
    composeInput:SetPoint("BOTTOMRIGHT", sendBtn, "BOTTOMLEFT", -4, 0)

    local composeCounter = composeInput:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Widgets.SetFontSize(composeCounter, 10)
    composeCounter:SetPoint("RIGHT", composeInput, "RIGHT", -6, 0)
    composeCounter:SetJustifyH("RIGHT")
    composeCounter:Hide()
    ui.composeCounter = composeCounter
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
                updateComposeCounter(restoredText)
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

    local scrollFrame, scrollChild, scrollTrack, updateScroll = Widgets.CreateScrollPane(feedPanel, {
        left = 4,
        top = -4,
        right = -16,
        bottom = 4,
        trackWidth = 10,
        trackRight = -3,
        childWidth = 300,
        wheelStep = 36,
        onScroll = function(cur, maxScroll)
            state.pinnedToBottom = (maxScroll - cur) <= 8
            if ui.jumpBtn then
                ui.jumpBtn:SetShown(maxScroll > 20 and (maxScroll - cur) > 24)
            end
        end,
    })
    ui.scrollFrame = scrollFrame
    ui.scrollChild = scrollChild
    ui.scrollTrack = scrollTrack
    ui.updateScroll = updateScroll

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
