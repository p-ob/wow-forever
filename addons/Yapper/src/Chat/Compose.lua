---@type string, YapperNS
local _, ns = ...

local Theme = ns.Theme
local Util = ns.Util
local Store = ns.Store
local Actions = ns.Actions
local Widgets = ns.Widgets
local ChatWindow = ns.UI.ChatWindow --[[@as YapperChatWindow]]
local ChatUI = ns._ChatUI
local ui = ChatUI.ui
local state = ChatUI.state

---@param hex? string
---@return YapperRGBA
local function hexToRGBA(hex)
    if type(hex) == "string" and #hex == 6 then
        local r = tonumber(hex:sub(1, 2), 16)
        local g = tonumber(hex:sub(3, 4), 16)
        local b = tonumber(hex:sub(5, 6), 16)
        if r and g and b then
            return { r / 255, g / 255, b / 255, 1.0 }
        end
    end
    return Theme.TEXT_PARCHMENT
end

---@return integer? langId, string? langName, boolean isNonDefault
function ChatUI.GetActiveSpokenLanguage()
    if not Actions.GetKnownLanguages then
        return nil, nil, false
    end
    local langs = Actions.GetKnownLanguages()
    if #langs <= 1 then
        state.spokenLanguageId = nil
        state.spokenLanguageName = nil
        local only = langs[1]
        return only and only.id or nil, only and only.name or nil, false
    end
    if state.spokenLanguageId then
        for i = 1, #langs do
            local l = langs[i]
            if l.id == state.spokenLanguageId then
                state.spokenLanguageName = l.name
                return l.id, l.name, not l.isDefault
            end
        end
        -- Selected language is no longer known (e.g. buff expired)
        state.spokenLanguageId = nil
        state.spokenLanguageName = nil
    end
    for i = 1, #langs do
        if langs[i].isDefault then
            return langs[i].id, langs[i].name, false
        end
    end
    return langs[1].id, langs[1].name, false
end

---@param items YapperContextMenuItem[]
local function appendLanguageMenuItems(items)
    if not Actions.GetKnownLanguages then
        return
    end
    local langs = Actions.GetKnownLanguages()
    if #langs <= 1 then
        return
    end
    local activeId = ChatUI.GetActiveSpokenLanguage()
    table.insert(items, { isDivider = true })
    for i = 1, #langs do
        local l = langs[i]
        local isSelected = (activeId == l.id) or (activeId == nil and l.isDefault)
        table.insert(items, {
            label = (isSelected and "* " or "   ") .. "Language: " .. l.name,
            color = isSelected and Theme.GOLD or Theme.TEXT_MUTED,
            onClick = function()
                state.spokenLanguageId = l.isDefault and nil or l.id
                state.spokenLanguageName = l.isDefault and nil or l.name
                ChatWindow.Refresh()
                if ui.composeInput and ui.inputWrap and ui.inputWrap:IsShown() then
                    ui.composeInput:SetFocus()
                end
            end,
        })
    end
end

function ChatUI.OpenLocalModeMenu()
    local langs = Actions.GetKnownLanguages and Actions.GetKnownLanguages() or {}
    if #langs <= 1 then
        state.localSubMode = (state.localSubMode == "SAY") and "YELL" or "SAY"
        if ChatUI.RenderActiveConversation then
            ChatUI.RenderActiveConversation()
        end
        return
    end
    ---@type YapperContextMenuItem[]
    local items = {
        {
            label = (state.localSubMode == "SAY" and "* " or "   ") .. "Say",
            color = hexToRGBA("f0f0f0"),
            onClick = function()
                state.localSubMode = "SAY"
                ChatWindow.Refresh()
                if ui.composeInput and ui.inputWrap and ui.inputWrap:IsShown() then
                    ui.composeInput:SetFocus()
                end
            end,
        },
        {
            label = (state.localSubMode == "YELL" and "* " or "   ") .. "Yell",
            color = hexToRGBA("ff4c4c"),
            onClick = function()
                state.localSubMode = "YELL"
                ChatWindow.Refresh()
                if ui.composeInput and ui.inputWrap and ui.inputWrap:IsShown() then
                    ui.composeInput:SetFocus()
                end
            end,
        },
    }
    appendLanguageMenuItems(items)
    Widgets.ShowContextMenu("Local Chat", items, { anchor = ui.targetCycleBtn, upward = true })
end

function ChatUI.OpenAllChatTargetMenu()
    local targets = Actions.GetAvailableSendTargets()
    if #targets == 0 then
        return
    end
    ---@type YapperContextMenuItem[]
    local items = {}
    for i = 1, #targets do
        local t = targets[i]
        local isSelected = (t.label == state.allChatTarget.label and t.chatType == state.allChatTarget.chatType)
        local chHex = ns.CHANNEL_COLORS[t.label] or t.colorHex or Util.GetChannelColor(t.label)
        table.insert(items, {
            label = (isSelected and "* " or "   ") .. t.label,
            color = hexToRGBA(chHex),
            onClick = function()
                state.allChatTarget = t
                ChatWindow.Refresh()
                if ui.composeInput and ui.inputWrap and ui.inputWrap:IsShown() then
                    ui.composeInput:SetFocus()
                end
            end,
        })
    end
    appendLanguageMenuItems(items)
    Widgets.ShowContextMenu("Send To", items, { anchor = ui.targetCycleBtn, upward = true })
end

function ChatUI.SaveCurrentDraft()
    if not ui.composeInput or not state.activeThreadId then
        return
    end
    local text = ui.composeInput:GetText() or ""
    state.drafts[state.activeThreadId] = (text ~= "") and text or nil
end

local COMPOSE_MAX_BYTES = 1000
local COMPOSE_COUNTER_THRESHOLD = 200

---@param text? string
local function updateComposeCounter(text)
    if not ui.composeCounter or not ui.composeInput or not ui.inputWrap then
        return
    end
    local s = type(text) == "string" and text or ""
    local len = #s
    local isSlash = Util.Trim(s):sub(1, 1) == "/"
    if len < COMPOSE_COUNTER_THRESHOLD or isSlash then
        ui.composeCounter:Hide()
        ui.composeInput:SetPoint("BOTTOMRIGHT", ui.inputWrap, "BOTTOMRIGHT", -7, 1)
        return
    end

    local label
    if len <= 255 then
        label = string.format("|cffe0b868%d/255|r", len)
    else
        local chunks = Util.SplitChatMessage and Util.SplitChatMessage(s, 255) or {}
        local nChunks = math.max(2, #chunks)
        local hex = (len >= 900) and "ff6655" or "7ec8e3"
        label = string.format("|cff%s%d (%d msgs)|r", hex, len, nChunks)
    end
    ui.composeCounter:SetText(label)
    ui.composeCounter:Show()
    local w = ui.composeCounter.GetStringWidth and math.ceil(ui.composeCounter:GetStringWidth() or 54) or 54
    ui.composeInput:SetPoint("BOTTOMRIGHT", ui.inputWrap, "BOTTOMRIGHT", -(w + 12), 1)
end

---@param threadId string
function ChatUI.RestoreDraftForThread(threadId)
    if not ui.composeInput then
        return
    end
    local draft = state.drafts[threadId] or ""
    state.composeHistory:Reset()
    ui.composeInput:SetText(draft)
    ui.composeInput:SetCursorPosition(#draft)
    if ui.composePlaceholder then
        ui.composePlaceholder:SetShown(draft == "")
    end
    updateComposeCounter(draft)
end

---@param direction integer -- -1 for UP (older), +1 for DOWN (newer)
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
    updateComposeCounter(nextText)
    ChatUI.SaveCurrentDraft()
end

function ChatUI.ConfigureComposeBar(mode, placeholderText, showCycleBtn, cycleLabel, cycleColorHex, readOnlyMessage, joinChannelName)
    if mode == "readonly" then
        ui.composeInput:ClearFocus()
        ui.inputWrap:Hide()
        ui.targetCycleBtn:Hide()
        ui.readOnlyBar:Show()
        ui.readOnlyText:SetText(readOnlyMessage or "Read-only archive")
        state.joinableChannelName = joinChannelName
        if ui.readOnlyJoinBtn then
            local canJoin = type(joinChannelName) == "string" and joinChannelName ~= ""
            ui.readOnlyJoinBtn:SetShown(canJoin)
            ui.readOnlyText:ClearAllPoints()
            ui.readOnlyText:SetPoint("LEFT", ui.readOnlyBar, "LEFT", 8, 0)
            if canJoin then
                ui.readOnlyText:SetPoint("RIGHT", ui.readOnlyJoinBtn, "LEFT", -6, 0)
                ui.readOnlyText:SetJustifyH("LEFT")
            else
                ui.readOnlyText:SetPoint("RIGHT", ui.readOnlyBar, "RIGHT", -8, 0)
                ui.readOnlyText:SetJustifyH("CENTER")
            end
        end
        return
    end

    state.joinableChannelName = nil
    if ui.readOnlyJoinBtn then
        ui.readOnlyJoinBtn:Hide()
    end
    ui.readOnlyBar:Hide()
    ui.inputWrap:Show()
    ui.composePlaceholder:SetText(placeholderText or "Type a message...")
    ui.composePlaceholder:SetShown((ui.composeInput:GetText() or "") == "")

    if showCycleBtn then
        ui.targetCycleBtn:Show()
        if ui.targetCycleBtn._label then
            ui.targetCycleBtn._label:SetText("|cff" .. (cycleColorHex or "f0f0f0") .. (cycleLabel or "Say") .. "|r")
        end
        ui.inputWrap:ClearAllPoints()
        ui.inputWrap:SetPoint("TOPLEFT", ui.targetCycleBtn, "TOPRIGHT", 4, 0)
        ui.inputWrap:SetPoint("BOTTOMRIGHT", ui.composeBar, "BOTTOMRIGHT", 0, 0)
    else
        ui.targetCycleBtn:Hide()
        ui.inputWrap:ClearAllPoints()
        ui.inputWrap:SetPoint("TOPLEFT", ui.composeBar, "TOPLEFT", 0, 0)
        ui.inputWrap:SetPoint("BOTTOMRIGHT", ui.composeBar, "BOTTOMRIGHT", 0, 0)
    end
end

function ChatUI.ValidateAllChatTarget()
    if not Actions.GetAvailableSendTargets then
        return
    end
    local targets = Actions.GetAvailableSendTargets()
    if not targets or #targets == 0 then
        return
    end
    local cur = state.allChatTarget
    if cur then
        for i = 1, #targets do
            local t = targets[i]
            if t.chatType == cur.chatType and t.target == cur.target then
                state.allChatTarget = t
                return
            end
        end
    end
    state.allChatTarget = targets[1]
end

---Cycles the active compose target (Tab / Shift+Tab):
--- - All Chat: cycles available send targets
--- - Local: toggles Say / Yell
--- - Raid (leader/assistant): toggles Group / Raid Warning
--- - DM / Battle.net DM: cycles recent DM threads
---@param reverse? boolean
---@return boolean cycled
function ChatUI.CycleComposeTarget(reverse)
    local kind, val = ChatUI.ParseThreadId(state.activeThreadId)
    local step = reverse and -1 or 1

    if kind == "all" then
        if not Actions.GetAvailableSendTargets then
            return false
        end
        local targets = Actions.GetAvailableSendTargets()
        if not targets or #targets < 2 then
            return false
        end
        local cur = state.allChatTarget
        local idx = 1
        if cur then
            for i = 1, #targets do
                local t = targets[i]
                if t.chatType == cur.chatType and t.target == cur.target then
                    idx = i
                    break
                end
            end
        end
        local nextIdx = ((idx - 1 + step) % #targets) + 1
        state.allChatTarget = targets[nextIdx]
        if ChatWindow.Refresh then
            ChatWindow.Refresh()
        end
        if ui.composeInput and ui.inputWrap and ui.inputWrap:IsShown() then
            ui.composeInput:SetFocus()
        end
        return true
    elseif kind == "channel" and val == "Local" then
        state.localSubMode = (state.localSubMode == "SAY") and "YELL" or "SAY"
        if ChatUI.RenderActiveConversation then
            ChatUI.RenderActiveConversation()
        end
        if ui.composeInput and ui.inputWrap and ui.inputWrap:IsShown() then
            ui.composeInput:SetFocus()
        end
        return true
    elseif kind == "party" then
        if not (Actions.CanSendRaidWarning and Actions.CanSendRaidWarning()) then
            return false
        end
        state.groupSendMode = (state.groupSendMode == "RAID_WARNING") and "GROUP" or "RAID_WARNING"
        if ChatUI.RenderActiveConversation then
            ChatUI.RenderActiveConversation()
        end
        if ui.composeInput and ui.inputWrap and ui.inputWrap:IsShown() then
            ui.composeInput:SetFocus()
        end
        return true
    elseif kind == "dm" or kind == "bnet" then
        if not Store.GetDMThreads then
            return false
        end
        local dms = Store.GetDMThreads()
        if not dms or #dms < 2 then
            return false
        end
        local threadIds = {}
        local idx = 1
        for i = 1, #dms do
            local dm = dms[i]
            local tid = dm.isBNet and ("bnet:" .. (dm.bnetKey or dm.playerKey)) or ("dm:" .. dm.playerKey)
            threadIds[i] = tid
            if tid == state.activeThreadId then
                idx = i
            end
        end
        local nextIdx = ((idx - 1 + step) % #threadIds) + 1
        ChatUI.SelectThread(threadIds[nextIdx])
        if ui.composeInput and ui.inputWrap and ui.inputWrap:IsShown() then
            ui.composeInput:SetFocus()
        end
        return true
    end
    return false
end

local function sendFromComposeBox()
    local text = ui.composeInput:GetText() or ""
    local trimmed = Util.Trim(text)
    if trimmed == "" then
        return false
    end
    if trimmed:sub(1, 1) == "/" then
        if Actions.ExecuteSlashCommand and Actions.ExecuteSlashCommand(trimmed) then
            state.composeHistory:Push(text)
            state.composeHistory:Reset()
            state.drafts[state.activeThreadId] = nil
            ui.composeInput:SetText("")
            state.pinnedToBottom = true
            return false
        end
        if ChatFrame_OpenChat then
            ui.composeInput:SetText("")
            ui.composeInput:ClearFocus()
            state.drafts[state.activeThreadId] = nil
            ChatFrame_OpenChat(trimmed)
            return true
        end
        Util.Print("Slash command must be entered in WoW's default chat box.")
        return false
    end

    local kind, val = ChatUI.ParseThreadId(state.activeThreadId)
    local sent = false

    if kind == "all" then
        ChatUI.ValidateAllChatTarget()
        if state.allChatTarget.chatType == "RAID_WARNING" then
            sent = Actions.SendRaidWarning(text)
        else
            local langId = nil
            if state.allChatTarget.chatType == "SAY" or state.allChatTarget.chatType == "YELL" then
                langId = ChatUI.GetActiveSpokenLanguage()
            end
            sent = Actions.SendChat(text, state.allChatTarget.chatType, state.allChatTarget.target, langId)
        end
    elseif kind == "dm" then
        local partner = Store.GetPlayer(val)
        if Actions.GetPlayerPresence(val, partner).status == "offline" then
            Util.Print(((partner and partner.name) or val) .. " is currently offline.")
            return false
        end
        sent = Actions.SendWhisper(val, partner, text)
    elseif kind == "bnet" then
        local thread = Store.GetBNetThread(val)
        local bnInfo = Actions.GetBNetFriendInfo(val, thread and thread.lastAccountID or nil)
        if bnInfo and not bnInfo.isOnline then
            Util.Print((bnInfo.displayName or val) .. " is currently offline on Battle.net.")
            return false
        end
        sent = Actions.SendBNetWhisper(val, text, thread and thread.lastAccountID or nil)
    elseif kind == "party" then
        local party = Store.GetPartyById(val)
        if party and party.active then
            if state.groupSendMode == "RAID_WARNING" then
                sent = Actions.SendRaidWarning(text)
            else
                sent = Actions.SendGroupChat(text)
            end
        end
    elseif kind == "channel" then
        if val == "Local" then
            local langId = ChatUI.GetActiveSpokenLanguage()
            sent = Actions.SendChat(text, state.localSubMode, nil, langId)
        elseif val == "Guild" then
            sent = Actions.SendChat(text, "GUILD")
        elseif val == "Officer" then
            sent = Actions.SendChat(text, "OFFICER")
        elseif val == "System" then
            Util.Print("System channel is command-only — start with / (e.g. /roll, /me, /dance).")
            return false
        else
            sent = Actions.SendChat(text, "CHANNEL", val)
        end
    end

    if sent then
        state.composeHistory:Push(text)
        state.composeHistory:Reset()
        state.drafts[state.activeThreadId] = nil
        ui.composeInput:SetText("")
        state.pinnedToBottom = true
    end
end

---@param rightPane Frame
function ChatUI.BuildComposeBar(rightPane)
    local composeH = ChatUI.COMPOSE_HEIGHT

    ui.composeBar = CreateFrame("Frame", nil, rightPane)
    ui.composeBar:SetPoint("BOTTOMLEFT", rightPane, "BOTTOMLEFT", 0, 0)
    ui.composeBar:SetPoint("BOTTOMRIGHT", rightPane, "BOTTOMRIGHT", 0, 0)
    ui.composeBar:SetHeight(composeH)

    ui.targetCycleBtn = Widgets.CreateActionButton(ui.composeBar, "Say", function()
        local kind, val = ChatUI.ParseThreadId(state.activeThreadId)
        if kind == "channel" and val == "Local" then
            ChatUI.OpenLocalModeMenu()
        elseif kind == "party" then
            state.groupSendMode = (state.groupSendMode == "RAID_WARNING") and "GROUP" or "RAID_WARNING"
            ChatUI.RenderActiveConversation()
        else
            ChatUI.OpenAllChatTargetMenu()
        end
    end)
    ui.targetCycleBtn:SetSize(64, composeH)
    ui.targetCycleBtn:SetPoint("LEFT", ui.composeBar, "LEFT", 0, 0)
    Widgets.AttachTooltip(ui.targetCycleBtn, "Send Target", "Click to switch where your message sends (Say/Yell, Raid/Raid Warning, or the All Chat channel).")

    ui.inputWrap = CreateFrame("Frame", nil, ui.composeBar)
    ui.inputWrap:SetPoint("TOPLEFT", ui.composeBar, "TOPLEFT", 0, 0)
    ui.inputWrap:SetPoint("BOTTOMRIGHT", ui.composeBar, "BOTTOMRIGHT", 0, 0)
    Widgets.StylePanel(ui.inputWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    ui.composeInput = CreateFrame("EditBox", nil, ui.inputWrap)
    ui.composeInput:SetPoint("TOPLEFT", ui.inputWrap, "TOPLEFT", 7, -1)
    ui.composeInput:SetPoint("BOTTOMRIGHT", ui.inputWrap, "BOTTOMRIGHT", -7, 1)
    ui.composeInput:SetFontObject("GameFontHighlight")
    Widgets.SetFontSize(ui.composeInput, Store.GetChatFontSize())
    ui.composeInput:SetAutoFocus(false)
    ui.composeInput:SetMaxLetters(COMPOSE_MAX_BYTES)
    if ui.composeInput.SetAltArrowKeyMode then
        ui.composeInput:SetAltArrowKeyMode(false)
    end

    ui.composeCounter = ui.inputWrap:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.composeCounter:SetPoint("RIGHT", ui.inputWrap, "RIGHT", -6, 0)
    ui.composeCounter:SetJustifyH("RIGHT")
    ui.composeCounter:SetWordWrap(false)
    ui.composeCounter:Hide()

    ui.composePlaceholder = ui.inputWrap:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    Widgets.SetFontSize(ui.composePlaceholder, Store.GetChatFontSize())
    ui.composePlaceholder:SetPoint("LEFT", ui.composeInput, "LEFT", 0, 0)
    ui.composePlaceholder:SetPoint("RIGHT", ui.composeInput, "RIGHT", 0, 0)
    ui.composePlaceholder:SetJustifyH("LEFT")
    ui.composePlaceholder:SetWordWrap(false)
    ui.composePlaceholder:SetTextColor(0.56, 0.50, 0.40)

    ui.composeInput:SetScript("OnTextChanged", function(self, userInput)
        local text = self:GetText() or ""
        if userInput then
            state.composeHistory:Reset()
            state.drafts[state.activeThreadId] = (text ~= "") and text or nil
        end
        ui.composePlaceholder:SetShown(text == "")
        updateComposeCounter(text)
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
    ui.composeInput:SetScript("OnTabPressed", function()
        ChatUI.CycleComposeTarget(IsShiftKeyDown and IsShiftKeyDown() or false)
    end)
    ui.composeInput:SetScript("OnEnterPressed", function(self)
        state.lastComposeEnterTime = GetTime()
        local handedOff = sendFromComposeBox()
        if not handedOff then
            self:ClearFocus()
        end
    end)
    ui.composeInput:SetScript("OnEditFocusGained", function()
        state.isFocused = true
        ChatUI.ClearUnreadForActiveView()
        ChatUI.NotifyExternalBadges()
        ChatUI.RenderSidebar()
        Widgets.SetColor(ui.inputWrap._bg, Theme.CONTROL_HOVER)
    end)
    ui.composeInput:SetScript("OnEditFocusLost", function()
        Widgets.SetColor(ui.inputWrap._bg, Theme.CONTROL_BG)
    end)

    ui.readOnlyBar = CreateFrame("Frame", nil, ui.composeBar)
    ui.readOnlyBar:SetAllPoints(ui.composeBar)
    Widgets.StylePanel(ui.readOnlyBar, Theme.TAB_IDLE, Theme.BORDER_SUBTLE)
    ui.readOnlyBar:Hide()

    ui.readOnlyJoinBtn = Widgets.CreateActionButton(ui.readOnlyBar, "Join", function()
        if state.joinableChannelName then
            Actions.JoinChannel(state.joinableChannelName)
        end
    end)
    ui.readOnlyJoinBtn:SetSize(52, composeH - 6)
    ui.readOnlyJoinBtn:SetPoint("RIGHT", ui.readOnlyBar, "RIGHT", -4, 0)
    ui.readOnlyJoinBtn:Hide()
    Widgets.AttachTooltip(ui.readOnlyJoinBtn, "Join Channel", "Rejoins this channel in WoW so you can send and receive live messages.")

    ui.readOnlyText = ui.readOnlyBar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.readOnlyText:SetPoint("LEFT", ui.readOnlyBar, "LEFT", 8, 0)
    ui.readOnlyText:SetPoint("RIGHT", ui.readOnlyBar, "RIGHT", -8, 0)
    ui.readOnlyText:SetJustifyH("CENTER")
    ui.readOnlyText:SetWordWrap(false)
end
