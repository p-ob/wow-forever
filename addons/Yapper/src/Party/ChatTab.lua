---@type string, YapperNS
local _, ns = ...

local Config = ns.Config
local Theme = ns.Theme
local Util = ns.Util
local Store = ns.Store
local Actions = ns.Actions
local Widgets = ns.Widgets
local PartyUI = ns._PartyUI
local ui = PartyUI.ui
local state = PartyUI.state

-- Render enough rows to show a full raid thread (raids keep more history than 5-player parties)
local MAX_CHAT_LINES = math.max(Config.MAX_RAID_MESSAGES or 300, Config.MAX_PARTY_MESSAGES or 100)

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

---@param direction integer
local function stepComposeHistory(direction)
    if not ui.composeInput then
        return
    end
    local nextText, changed = state.composeHistory:Step(direction, ui.composeInput:GetText() or "")
    if not changed or not nextText then
        return
    end
    ui.composeInput:SetText(nextText)
    ui.composeInput:SetCursorPosition(#nextText)
    if ui.composePlaceholder then
        ui.composePlaceholder:SetShown(nextText == "")
    end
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

    local party = PartyUI.ResolveActiveParty()
    if not party or not party.active then
        Util.Print("You are no longer in an active group.")
        return false
    end

    local sent
    if state.groupSendMode == "RAID_WARNING" then
        sent = Actions.SendRaidWarning(text)
    else
        sent = Actions.SendGroupChat(text)
    end

    if sent then
        state.composeHistory:Push(text)
        state.composeHistory:Reset()
        ui.composeInput:SetText("")
        ui.composePlaceholder:Show()
        state.pinnedToBottom = true
    end
    return false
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
    Widgets.SetColor(highlight, Theme.ROW_MATCH)
    highlight:Hide()
    row.highlight = highlight

    local hoverBg = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    hoverBg:SetAllPoints(row)
    Widgets.SetColor(hoverBg, Theme.ROW_HOVER)
    hoverBg:Hide()
    row.hoverBg = hoverBg

    local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    Widgets.SetFontSize(text, Store.GetChatFontSize())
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

---@param rightPane Frame
---@param tabBar Frame
function PartyUI.BuildChatPane(rightPane, tabBar)
    local chatPane = CreateFrame("Frame", nil, rightPane)
    chatPane:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, -4)
    chatPane:SetPoint("BOTTOMRIGHT", rightPane, "BOTTOMRIGHT", 0, 0)
    ui.chatPane = chatPane

    local composeBar = CreateFrame("Frame", nil, chatPane)
    composeBar:SetPoint("BOTTOMLEFT", chatPane, "BOTTOMLEFT", 0, 0)
    composeBar:SetPoint("BOTTOMRIGHT", chatPane, "BOTTOMRIGHT", 0, 0)
    composeBar:SetHeight(28)
    ui.composeBar = composeBar

    ui.groupModeBtn = Widgets.CreateActionButton(composeBar, "Raid", function()
        state.groupSendMode = (state.groupSendMode == "RAID_WARNING") and "GROUP" or "RAID_WARNING"
        PartyUI.RenderChatTab(PartyUI.ResolveActiveParty())
        if ui.composeInput then
            ui.composeInput:SetFocus()
        end
    end)
    ui.groupModeBtn:SetSize(52, 28)
    ui.groupModeBtn:SetPoint("LEFT", composeBar, "LEFT", 0, 0)
    ui.groupModeBtn:Hide()
    Widgets.AttachTooltip(ui.groupModeBtn, "Raid / Raid Warning", "Click to toggle between normal Raid chat and Raid Warnings (leader or assistant only).")

    ui.composeInputWrap = CreateFrame("Frame", nil, composeBar)
    ui.composeInputWrap:SetAllPoints(composeBar)
    Widgets.StylePanel(ui.composeInputWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    ui.composeInput = CreateFrame("EditBox", nil, ui.composeInputWrap)
    ui.composeInput:SetPoint("TOPLEFT", ui.composeInputWrap, "TOPLEFT", 7, -1)
    ui.composeInput:SetPoint("BOTTOMRIGHT", ui.composeInputWrap, "BOTTOMRIGHT", -7, 1)
    ui.composeInput:SetFontObject("GameFontHighlight")
    Widgets.SetFontSize(ui.composeInput, Store.GetChatFontSize())
    ui.composeInput:SetAutoFocus(false)
    ui.composeInput:SetMaxLetters(255)
    if ui.composeInput.SetAltArrowKeyMode then
        ui.composeInput:SetAltArrowKeyMode(false)
    end

    ui.composePlaceholder = ui.composeInputWrap:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    Widgets.SetFontSize(ui.composePlaceholder, Store.GetChatFontSize())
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
            state.composeHistory:Reset()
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

    ui.chatScroll, ui.chatChild, ui.chatTrack, ui.updateChatScroll = Widgets.CreateScrollPane(chatWrap, {
        trackWidth = 6,
        right = -10,
        childWidth = 380,
        wheelStep = 40,
        onScroll = function(cur, maxScroll)
            state.pinnedToBottom = (maxScroll <= 2) or (cur >= (maxScroll - 6))
            if ui.chatJumpBtn then
                ui.chatJumpBtn:SetShown(not state.pinnedToBottom and maxScroll > 20)
            end
        end,
    })

    ui.chatJumpBtn = Widgets.CreateActionButton(chatWrap, "v Latest", function()
        state.pinnedToBottom = true
        local maxScroll = ui.updateChatScroll(state.chatContentHeight)
        ui.chatScroll:SetVerticalScroll(maxScroll)
        ui.updateChatScroll(state.chatContentHeight)
    end)
    ui.chatJumpBtn:SetSize(64, 19)
    ui.chatJumpBtn:SetPoint("BOTTOMRIGHT", ui.chatScroll, "BOTTOMRIGHT", -4, 4)
    ui.chatJumpBtn:SetFrameLevel((ui.chatScroll:GetFrameLevel() or 1) + 6)
    ui.chatJumpBtn:Hide()

    ui.chatEmpty = chatWrap:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.chatEmpty:SetPoint("CENTER", ui.chatScroll, "CENTER", 0, 0)
    ui.chatEmpty:Hide()
end

---@param party YapperPartyThread?
function PartyUI.RenderChatTab(party)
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
        local canRaidWarn = (party.isRaid and Actions.CanSendRaidWarning()) and true or false
        if not canRaidWarn then
            state.groupSendMode = "GROUP"
        end
        local isRaidWarn = canRaidWarn and state.groupSendMode == "RAID_WARNING"
        ui.groupModeBtn:SetShown(canRaidWarn)
        if ui.groupModeBtn._label then
            local hex = (isRaidWarn and ns.CHANNEL_COLORS.RaidWarning or ns.CHANNEL_COLORS.Raid) or "ff7f00"
            ui.groupModeBtn._label:SetText("|cff" .. hex .. (isRaidWarn and "RW" or "Raid") .. "|r")
        end
        ui.composeInputWrap:ClearAllPoints()
        if canRaidWarn then
            ui.composeInputWrap:SetPoint("TOPLEFT", ui.groupModeBtn, "TOPRIGHT", 4, 0)
            ui.composeInputWrap:SetPoint("BOTTOMRIGHT", ui.composeBar, "BOTTOMRIGHT", 0, 0)
        else
            ui.composeInputWrap:SetAllPoints(ui.composeBar)
        end
        ui.composePlaceholder:SetText(isRaidWarn and "Raid Warning (Enter to send)..." or ("Message " .. gLabel .. " (Enter to send)..."))
        ui.composePlaceholder:SetShown((ui.composeInput:GetText() or "") == "")
    else
        ui.groupModeBtn:Hide()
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
        ui.updateChatScroll(1)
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
        local tag = Util.FormatGroupChatTag(m.chatType)
        local isSystem = (m.senderKey == "")
        local line = isSystem
            and string.format("%s%s%s", tsPrefix, tag, msgText)
            or string.format("%s%s%s: %s", tsPrefix, tag, senderLink, msgText)

        Widgets.SetFontSize(row.text, fontSize)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", ui.chatChild, "TOPLEFT", 0, -yOffset)
        row:SetWidth(contentW)
        row.text:SetWidth(contentW - 8)
        row.text:SetText(line)
        row.highlight:SetShown(isMatch)
        row.senderKey = (not isSystem) and m.senderKey or nil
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
    local maxScroll = math.max(0, state.chatContentHeight - (ui.chatScroll:GetHeight() or 1))
    if state.pinnedToBottom then
        ui.chatScroll:SetVerticalScroll(maxScroll)
    elseif (ui.chatScroll:GetVerticalScroll() or 0) > maxScroll then
        ui.chatScroll:SetVerticalScroll(maxScroll)
    end
    ui.updateChatScroll(state.chatContentHeight)
end
