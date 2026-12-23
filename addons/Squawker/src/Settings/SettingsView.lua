---@type string, SquawkerNS
local _, ns = ...

local Theme = ns.Theme
local Util = ns.Util
local Store = ns.Store
local Widgets = ns.Widgets

ns.UI = ns.UI or {}
---@class SquawkerSettingsWindow
local SettingsWindow = {}
ns.UI.SettingsWindow = SettingsWindow
ns.UI.SettingsView = SettingsWindow

local MAX_CONTENT_WIDTH = 560
local BLIZZ_WARNING_HEIGHT = 26
local FONT_STEPS = { 11, 12, 13, 14, 16, 18 }
local OPACITY_STEPS = { 0.70, 0.80, 0.85, 0.90, 0.95, 1.00 }
local IDLE_OPACITY_STEPS = { 0, 0.20, 0.30, 0.40, 0.50, 0.60, 0.70, 0.80, 0.90 }
local MAX_TOTAL_STEPS = { 2500, 5000, 10000, 25000, 50000 }
local MAX_PER_PLAYER_STEPS = { 50, 100, 200, 500, 1000 }

local TIMESTAMP_OPTIONS = {
    { value = "wow", label = "WoW Default" },
    { isDivider = true },
    { value = "none", label = "None" },
    { value = "%I:%M", label = "03:27  (12h)" },
    { value = "%I:%M:%S", label = "03:27:32  (12h + sec)" },
    { value = "%I:%M %p", label = "03:27 PM  (12h AM/PM)" },
    { value = "%I:%M:%S %p", label = "03:27:32 PM  (12h AM/PM + sec)" },
    { value = "%H:%M", label = "15:27  (24h)" },
    { value = "%H:%M:%S", label = "15:27:32  (24h + sec)" },
}

local FILTER_MODE_OPTIONS = {
    { value = "collapse", label = "Collapse" },
    { value = "dim", label = "Dim" },
    { value = "hide", label = "Hide" },
}

local CHAT_LAYOUT_OPTIONS = {
    { value = "auto", label = "Auto (Responsive)" },
    { value = "horizontal", label = "Horizontal (Side-by-Side)" },
    { value = "vertical", label = "Vertical (Stacked)" },
}

---@return string
local function formatChatLayoutLabel()
    local cur = Store.GetChatLayoutMode and Store.GetChatLayoutMode() or "auto"
    for i = 1, #CHAT_LAYOUT_OPTIONS do
        if CHAT_LAYOUT_OPTIONS[i].value == cur then
            return CHAT_LAYOUT_OPTIONS[i].label
        end
    end
    return "Auto (Responsive)"
end

local function openChatLayoutMenu(anchor)
    local cur = Store.GetChatLayoutMode and Store.GetChatLayoutMode() or "auto"
    Widgets.ShowSelectMenu("Chat Layout Mode", CHAT_LAYOUT_OPTIONS, cur, function(val)
        if Store.SetChatLayoutMode then
            Store.SetChatLayoutMode(val)
        end
        SettingsWindow.Refresh()
        if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.ApplyLayout then
            ns.UI.ChatWindow.ApplyLayout()
        end
    end, { anchor = anchor })
end

local WHISPER_INVITE_SCOPE_OPTIONS = {
    { value = "both", label = "Friends & Guild" },
    { value = "guild", label = "Guildmates Only" },
    { value = "friends", label = "Friends Only" },
}

---@return string
local function formatWhisperInviteScopeLabel()
    local cur = Store.GetWhisperInviteScope and Store.GetWhisperInviteScope() or "both"
    for i = 1, #WHISPER_INVITE_SCOPE_OPTIONS do
        if WHISPER_INVITE_SCOPE_OPTIONS[i].value == cur then
            return WHISPER_INVITE_SCOPE_OPTIONS[i].label
        end
    end
    return "Friends & Guild"
end

local function openWhisperInviteScopeMenu(anchor)
    local cur = Store.GetWhisperInviteScope and Store.GetWhisperInviteScope() or "both"
    Widgets.ShowSelectMenu("Whisper-Invite Allowed", WHISPER_INVITE_SCOPE_OPTIONS, cur, function(val)
        if Store.SetWhisperInviteScope then
            Store.SetWhisperInviteScope(val)
        end
        SettingsWindow.Refresh()
    end, { anchor = anchor })
end

---@return string
local function formatFilterModeLabel()
    local cur = Store.GetFilterMode and Store.GetFilterMode() or "collapse"
    for i = 1, #FILTER_MODE_OPTIONS do
        if FILTER_MODE_OPTIONS[i].value == cur then
            return FILTER_MODE_OPTIONS[i].label
        end
    end
    return "Collapse"
end

local function openFilterModeMenu(anchor)
    local cur = Store.GetFilterMode and Store.GetFilterMode() or "collapse"
    Widgets.ShowSelectMenu("Filter Display Mode", FILTER_MODE_OPTIONS, cur, function(val)
        Store.SetFilterMode(val)
        SettingsWindow.Refresh()
        if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.Refresh then
            ns.UI.ChatWindow.Refresh()
        end
    end, { anchor = anchor })
end

---@return string
local function formatFontFamilyLabel()
    local cur = Store.GetChatFontFamily and Store.GetChatFontFamily() or "default"
    local fonts = Util.GetAvailableChatFonts and Util.GetAvailableChatFonts() or (ns.CHAT_FONTS or {})
    for i = 1, #fonts do
        if fonts[i].key == cur then
            return fonts[i].label
        end
    end
    return "WoW Default (Friz Quadrata)"
end

local FONT_MENU_PAGE_SIZE = 18

local function openFontFamilyMenu(anchor, page)
    local cur = Store.GetChatFontFamily and Store.GetChatFontFamily() or "default"
    local fonts = Util.GetAvailableChatFonts and Util.GetAvailableChatFonts() or (ns.CHAT_FONTS or {})
    local total = #fonts
    if total <= FONT_MENU_PAGE_SIZE then
        local options = {}
        for i = 1, total do
            options[i] = { value = fonts[i].key, label = fonts[i].label }
        end
        Widgets.ShowSelectMenu("Chat Font Family", options, cur, function(val)
            Store.SetChatFontFamily(val)
            if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.ApplyTypography then
                ns.UI.ChatWindow.ApplyTypography()
            end
            SettingsWindow.Refresh()
        end, { anchor = anchor })
        return
    end

    local totalPages = math.ceil(total / FONT_MENU_PAGE_SIZE)
    local curPage = math.max(1, math.min(totalPages, tonumber(page) or 1))
    local startIdx = ((curPage - 1) * FONT_MENU_PAGE_SIZE) + 1
    local endIdx = math.min(total, startIdx + FONT_MENU_PAGE_SIZE - 1)
    ---@type SquawkerContextMenuItem[]
    local items = {}
    for i = startIdx, endIdx do
        local f = fonts[i]
        local isSelected = (f.key == cur)
        table.insert(items, {
            label = (isSelected and "* " or "   ") .. f.label,
            color = isSelected and Theme.TEXT_GOLD or Theme.TEXT_PARCHMENT,
            onClick = function()
                Store.SetChatFontFamily(f.key)
                if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.ApplyTypography then
                    ns.UI.ChatWindow.ApplyTypography()
                end
                SettingsWindow.Refresh()
            end,
        })
    end
    table.insert(items, { isDivider = true })
    if curPage > 1 then
        table.insert(items, {
            label = "< Previous Page (" .. (curPage - 1) .. "/" .. totalPages .. ")",
            color = Theme.TEXT_GOLD,
            onClick = function()
                openFontFamilyMenu(anchor, curPage - 1)
            end,
        })
    end
    if curPage < totalPages then
        table.insert(items, {
            label = "Next Page (" .. (curPage + 1) .. "/" .. totalPages .. ") >",
            color = Theme.TEXT_GOLD,
            onClick = function()
                openFontFamilyMenu(anchor, curPage + 1)
            end,
        })
    end
    Widgets.ShowContextMenu("Chat Font Family (" .. curPage .. "/" .. totalPages .. ")", items, { anchor = anchor })
end

---@return string
local function formatFontStyleLabel()
    local cur = Store.GetChatFontStyle and Store.GetChatFontStyle() or "none"
    local styles = ns.CHAT_FONT_STYLES or {}
    for i = 1, #styles do
        if styles[i].value == cur then
            return styles[i].label
        end
    end
    return "None"
end

local function openFontStyleMenu(anchor)
    local cur = Store.GetChatFontStyle and Store.GetChatFontStyle() or "none"
    Widgets.ShowSelectMenu("Text Outline / Shadow", ns.CHAT_FONT_STYLES or {}, cur, function(val)
        Store.SetChatFontStyle(val)
        if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.ApplyTypography then
            ns.UI.ChatWindow.ApplyTypography()
        end
        SettingsWindow.Refresh()
    end, { anchor = anchor })
end

local ui = {}
local state = {
    confirmResetAll = false,
    confirmToken = 0,
    lastBlizzWarningShown = nil,
    panel = nil,
    panels = {},
    subPages = {},
    categoryID = nil,
    registered = false,
}

---@param list number[]
---@param current number
---@param delta integer
---@return number
local function stepValue(list, current, delta)
    if #list == 0 then
        return current
    end
    if current > list[#list] then
        return delta > 0 and current or list[#list]
    end
    if current < list[1] then
        return delta < 0 and current or list[1]
    end
    local bestIdx = 1
    local bestDiff = math.huge
    for i = 1, #list do
        local d = math.abs(list[i] - current)
        if d < bestDiff then
            bestDiff = d
            bestIdx = i
        end
    end
    local nextIdx = math.max(1, math.min(#list, bestIdx + delta))
    return list[nextIdx]
end

local function applyAllWindowOpacity()
    if ns.UI and ns.UI.ApplyOpacity then
        ns.UI.ApplyOpacity()
    end
    if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.ApplyOpacity then
        ns.UI.ChatWindow.ApplyOpacity()
    end
end

local createSectionHeader = Widgets.CreateSectionHeader

---@param parent Frame
---@param yOffset number
---@param label string
---@param tooltipTitle string
---@param tooltipBody string
---@param onToggle fun(checked: boolean)
---@return table rowCtrl, number nextY
local function createCheckboxRow(parent, yOffset, label, tooltipTitle, tooltipBody, onToggle)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, -yOffset)
    btn:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -14, -yOffset)
    btn:SetHeight(24)

    local hover = btn:CreateTexture(nil, "BACKGROUND")
    hover:SetAllPoints(btn)
    hover:SetColorTexture(0.75, 0.62, 0.35, 0.10)
    hover:Hide()

    local box = CreateFrame("Frame", nil, btn)
    box:SetSize(14, 14)
    box:SetPoint("LEFT", btn, "LEFT", 2, 0)
    Widgets.StylePanel(box, Theme.CONTROL_BG, Theme.BORDER)

    local check = box:CreateTexture(nil, "OVERLAY")
    check:SetPoint("TOPLEFT", box, "TOPLEFT", 3, -3)
    check:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3)
    Widgets.SetColor(check, Theme.ACCENT)
    check:Hide()

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", box, "RIGHT", 8, 0)
    fs:SetPoint("RIGHT", btn, "RIGHT", -4, 0)
    fs:SetJustifyH("LEFT")
    fs:SetText(label)
    fs:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])

    local ctrl = {
        checked = false,
        setChecked = function(val)
            check:SetShown(val and true or false)
        end,
    }

    btn:SetScript("OnEnter", function()
        hover:Show()
    end)
    btn:SetScript("OnLeave", function()
        hover:Hide()
    end)
    btn:SetScript("OnClick", function()
        ctrl.checked = not ctrl.checked
        ctrl.setChecked(ctrl.checked)
        onToggle(ctrl.checked)
        Util.PlayUISound(ctrl.checked and "checkOn" or "checkOff")
    end)
    Widgets.AttachTooltip(btn, tooltipTitle, tooltipBody, "ANCHOR_RIGHT")

    return ctrl, yOffset + 25
end

---@param parent Frame
---@param yOffset number
---@param label string
---@param tooltipTitle string
---@param tooltipBody string
---@param onStep fun(delta: integer)
---@return table rowCtrl, number nextY
local function createStepperRow(parent, yOffset, label, tooltipTitle, tooltipBody, onStep)
    local row = CreateFrame("Frame", nil, parent)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, -yOffset)
    row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -14, -yOffset)
    row:SetHeight(24)
    row:EnableMouse(true)
    Widgets.AttachTooltip(row, tooltipTitle, tooltipBody, "ANCHOR_RIGHT")

    local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", row, "LEFT", 2, 0)
    fs:SetText(label)
    fs:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])

    local plusBtn = Widgets.CreateTitleButton(row, "+", Theme.CONTROL_HOVER, function()
        onStep(1)
    end)
    plusBtn:SetPoint("RIGHT", row, "RIGHT", 0, 0)

    local valueBox = CreateFrame("Frame", nil, row)
    valueBox:SetSize(64, 20)
    valueBox:SetPoint("RIGHT", plusBtn, "LEFT", -3, 0)
    Widgets.StylePanel(valueBox, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    local valueFS = valueBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valueFS:SetAllPoints(valueBox)
    valueFS:SetJustifyH("CENTER")
    valueFS:SetTextColor(1, 0.94, 0.78)

    local minusBtn = Widgets.CreateTitleButton(row, "-", Theme.CONTROL_HOVER, function()
        onStep(-1)
    end)
    minusBtn:SetPoint("RIGHT", valueBox, "LEFT", -3, 0)

    local ctrl = {
        setValue = function(text)
            valueFS:SetText(text)
        end,
    }

    return ctrl, yOffset + 27
end

---@param parent Frame
---@param yOffset number
---@param label string
---@param tooltipTitle string
---@param tooltipBody string
---@param onClick fun()
---@return table rowCtrl, number nextY
local function createDropdownRow(parent, yOffset, label, tooltipTitle, tooltipBody, onClick)
    local row = CreateFrame("Frame", nil, parent)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, -yOffset)
    row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -14, -yOffset)
    row:SetHeight(24)

    local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", row, "LEFT", 2, 0)
    fs:SetText(label)
    fs:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])

    local btn = CreateFrame("Button", nil, row)
    btn:SetSize(164, 21)
    btn:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    Widgets.StylePanel(btn, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    local chevron = Widgets.CreateChevronTexture(btn, 10, "down")
    chevron:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
    if chevron.SetVertexColor then
        chevron:SetVertexColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3], 0.92)
    end

    local valueFS = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valueFS:SetPoint("LEFT", btn, "LEFT", 7, 0)
    valueFS:SetPoint("RIGHT", chevron, "LEFT", -4, 0)
    valueFS:SetJustifyH("LEFT")
    valueFS:SetWordWrap(false)
    valueFS:SetTextColor(1, 0.94, 0.78)

    btn:SetScript("OnEnter", function()
        Widgets.SetColor(btn._bg, Theme.CONTROL_HOVER)
    end)
    btn:SetScript("OnLeave", function()
        Widgets.SetColor(btn._bg, Theme.CONTROL_BG)
    end)
    btn:SetScript("OnClick", onClick)
    Widgets.AttachTooltip(btn, tooltipTitle, tooltipBody, "ANCHOR_RIGHT")

    local ctrl = {
        setValue = function(text)
            valueFS:SetText(text)
        end,
    }
    return ctrl, yOffset + 30
end

local function formatTimestampButtonLabel()
    local mode = Store.GetChatTimestampMode()
    if mode == "wow" then
        local wowFmt = Util.GetWoWChatTimestampFormat()
        if wowFmt then
            local sample = Util.FormatMessageTimestamp(time())
            return "WoW Default (" .. sample .. ")"
        end
        return "WoW Default (None)"
    end
    if mode == "none" then
        return "None"
    end
    for i = 1, #TIMESTAMP_OPTIONS do
        local opt = TIMESTAMP_OPTIONS[i]
        if opt.value == mode then
            return opt.label:gsub("%s+%([^%)]+%)$", "")
        end
    end
    return Util.FormatMessageTimestamp(time())
end

local function openTimestampMenu(anchor)
    local current = Store.GetChatTimestampMode()
    local wowFmt = Util.GetWoWChatTimestampFormat()
    local wowSuffix = " (None)"
    if wowFmt then
        local ok, sample = pcall(date, Util.Trim(wowFmt), time())
        if ok and type(sample) == "string" and sample ~= "" then
            wowSuffix = " (" .. Util.Trim(sample) .. ")"
        end
    end

    local options = {}
    for i = 1, #TIMESTAMP_OPTIONS do
        local opt = TIMESTAMP_OPTIONS[i]
        if opt.isDivider then
            table.insert(options, { isDivider = true })
        else
            table.insert(options, {
                value = opt.value,
                label = (opt.value == "wow") and ("WoW Default" .. wowSuffix) or opt.label,
            })
        end
    end
    Widgets.ShowSelectMenu("Chat Timestamps", options, current, function(optVal)
        Store.SetChatTimestampMode(optVal)
        SettingsWindow.Refresh()
        if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.Refresh then
            ns.UI.ChatWindow.Refresh()
        end
        if ns.UI and ns.UI.Refresh then
            ns.UI.Refresh()
        end
    end, { anchor = anchor })
end

local function formatAlertSoundButtonLabel()
    local current = Store.GetChatAlertSound()
    local opt = ns.AlertSounds and ns.AlertSounds.BY_KEY and ns.AlertSounds.BY_KEY[current] or nil
    return opt and opt.label or "Off"
end

local function openAlertSoundMenu(anchor)
    local current = Store.GetChatAlertSound()
    local rawOptions = (ns.AlertSounds and ns.AlertSounds.OPTIONS) or {}
    local options = {}
    for i = 1, #rawOptions do
        local opt = rawOptions[i]
        table.insert(options, { value = opt.value, label = opt.label })
        if opt.value == "none" then
            table.insert(options, { isDivider = true })
        end
    end
    Widgets.ShowSelectMenu("DM & Party Alert Sound", options, current, function(optVal)
        Store.SetChatAlertSound(optVal)
        SettingsWindow.Refresh()
        if optVal ~= "none" then
            Util.PlayAlertSound(optVal)
        end
    end, { anchor = anchor })
end

local function resetConfirmState()
    state.confirmResetAll = false
    if ui.resetAllBtn and ui.resetAllBtn._label then
        ui.resetAllBtn._label:SetText("Reset All Data")
        ui.resetAllBtn._label:SetTextColor(1, 0.82, 0)
    end
end

---@param panel? Frame
---@return boolean
local function isPanelVisible(panel)
    if not panel then
        return false
    end
    if type(panel.IsVisible) == "function" then
        return panel:IsVisible() and true or false
    end
    return panel:IsShown() and true or false
end

local function anyPanelShown()
    if isPanelVisible(state.panel) then
        return true
    end
    for i = 1, #state.panels do
        if isPanelVisible(state.panels[i]) then
            return true
        end
    end
    return false
end

function SettingsWindow.Refresh()
    if not state.panel then
        return
    end
    if not anyPanelShown() then
        return
    end

    if ui.fontStepper then
        ui.fontStepper.setValue(Store.GetChatFontSize() .. "pt")
    end
    if ui.fontFamilyDropdown then
        ui.fontFamilyDropdown.setValue(formatFontFamilyLabel())
    end
    if ui.fontStyleDropdown then
        ui.fontStyleDropdown.setValue(formatFontStyleLabel())
    end
    if ui.syncBlizzColorsCheck then
        ui.syncBlizzColorsCheck.checked = Store.GetSyncBlizzardChannelColors()
        ui.syncBlizzColorsCheck.setChecked(ui.syncBlizzColorsCheck.checked)
    end
    if ui.enterCheck then
        ui.enterCheck.checked = Store.GetChatCaptureEnter()
        ui.enterCheck.setChecked(ui.enterCheck.checked)
    end
    if ui.focusGuardCheck then
        ui.focusGuardCheck.checked = (not Store.GetAutoReleaseFocusOnMove) or Store.GetAutoReleaseFocusOnMove()
        ui.focusGuardCheck.setChecked(ui.focusGuardCheck.checked)
    end
    if ui.foldSpamCheck then
        ui.foldSpamCheck.checked = Store.GetChatFoldSpam()
        ui.foldSpamCheck.setChecked(ui.foldSpamCheck.checked)
    end
    if ui.npcChatCheck then
        ui.npcChatCheck.checked = Store.GetCaptureNpcChat()
        ui.npcChatCheck.setChecked(ui.npcChatCheck.checked)
    end
    if ui.typingIndicatorCheck then
        ui.typingIndicatorCheck.checked = Store.GetSendTypingIndicators and Store.GetSendTypingIndicators() or false
        ui.typingIndicatorCheck.setChecked(ui.typingIndicatorCheck.checked)
    end
    if ui.autoThankBuffsCheck then
        ui.autoThankBuffsCheck.checked = Store.GetAutoThankStrangerBuffs and Store.GetAutoThankStrangerBuffs() or false
        ui.autoThankBuffsCheck.setChecked(ui.autoThankBuffsCheck.checked)
    end
    if ui.shareDingCheck then
        ui.shareDingCheck.checked = (Store.GetShareDingMilestones == nil) or Store.GetShareDingMilestones()
        ui.shareDingCheck.setChecked(ui.shareDingCheck.checked)
    end
    if ui.dingNormalChatCheck then
        ui.dingNormalChatCheck.checked = Store.GetDingNormalChat and Store.GetDingNormalChat() or false
        ui.dingNormalChatCheck.setChecked(ui.dingNormalChatCheck.checked)
    end
    if ui.whisperInviteCheck then
        ui.whisperInviteCheck.checked = Store.GetWhisperInviteEnabled and Store.GetWhisperInviteEnabled() or false
        ui.whisperInviteCheck.setChecked(ui.whisperInviteCheck.checked)
    end
    if ui.whisperInviteScopeDropdown then
        ui.whisperInviteScopeDropdown.setValue(formatWhisperInviteScopeLabel())
    end
    if ui.whisperInviteKeywordsInput and ui.whisperInviteKeywordsInput.editBox and not ui.whisperInviteKeywordsInput.editBox:HasFocus() then
        local invText = Store.GetWhisperInviteKeywordsText and Store.GetWhisperInviteKeywordsText() or ""
        ui.whisperInviteKeywordsInput.editBox:SetText(invText)
        if ui.whisperInviteKeywordsInput.placeholder then
            ui.whisperInviteKeywordsInput.placeholder:SetShown(invText == "")
        end
    end
    if ui.mentionsCheck then
        ui.mentionsCheck.checked = Store.GetHighlightMentions()
        ui.mentionsCheck.setChecked(ui.mentionsCheck.checked)
    end
    if ui.keywordSoundCheck then
        ui.keywordSoundCheck.checked = Store.GetKeywordAlertSound()
        ui.keywordSoundCheck.setChecked(ui.keywordSoundCheck.checked)
    end
    if ui.keywordInput and ui.keywordInput.editBox and not ui.keywordInput.editBox:HasFocus() then
        local kwText = Store.GetKeywordAlertsText()
        ui.keywordInput.editBox:SetText(kwText)
        if ui.keywordInput.placeholder then
            ui.keywordInput.placeholder:SetShown(kwText == "")
        end
    end
    if ui.filterModeDropdown then
        ui.filterModeDropdown.setValue(formatFilterModeLabel())
    end
    if ui.chatLayoutDropdown then
        ui.chatLayoutDropdown.setValue(formatChatLayoutLabel())
    end
    if ui.filterKeywordInput and ui.filterKeywordInput.editBox and not ui.filterKeywordInput.editBox:HasFocus() then
        local fkText = Store.GetFilterKeywordsText()
        ui.filterKeywordInput.editBox:SetText(fkText)
        if ui.filterKeywordInput.placeholder then
            ui.filterKeywordInput.placeholder:SetShown(fkText == "")
        end
    end
    if ui.alertSoundDropdown then
        ui.alertSoundDropdown.setValue(formatAlertSoundButtonLabel())
    end
    if ui.timestampDropdown then
        ui.timestampDropdown.setValue(formatTimestampButtonLabel())
    end

    if ui.minimapCheck then
        local miniCfg = Store.GetMinimapConfig()
        ui.minimapCheck.checked = not (miniCfg and miniCfg.hidden)
        ui.minimapCheck.setChecked(ui.minimapCheck.checked)
    end
    if ui.uiSoundsCheck then
        ui.uiSoundsCheck.checked = Store.GetUISoundsEnabled()
        ui.uiSoundsCheck.setChecked(ui.uiSoundsCheck.checked)
    end
    if ui.friendAlertsCheck and Store.GetFriendAlertsEnabled then
        ui.friendAlertsCheck.checked = Store.GetFriendAlertsEnabled()
        ui.friendAlertsCheck.setChecked(ui.friendAlertsCheck.checked)
    end
    if ui.lockWindowCheck then
        ui.lockWindowCheck.checked = Store.GetWindowLocked()
        ui.lockWindowCheck.setChecked(ui.lockWindowCheck.checked)
    end
    if ui.autoCollapseCombatCheck then
        ui.autoCollapseCombatCheck.checked = Store.GetAutoCollapseInCombat()
        ui.autoCollapseCombatCheck.setChecked(ui.autoCollapseCombatCheck.checked)
    end
    if ui.hideBlizzCheck then
        ui.hideBlizzCheck.checked = Store.GetHideBlizzardChat()
        ui.hideBlizzCheck.setChecked(ui.hideBlizzCheck.checked)
    end
    if ui.hideBlizzDamageMeterCheck then
        ui.hideBlizzDamageMeterCheck.checked = Store.GetHideBlizzardDamageMeter()
        ui.hideBlizzDamageMeterCheck.setChecked(ui.hideBlizzDamageMeterCheck.checked)
    end
    if ui.autoAcceptSharedQuestsCheck then
        ui.autoAcceptSharedQuestsCheck.checked = Store.GetAutoAcceptSharedQuests()
        ui.autoAcceptSharedQuestsCheck.setChecked(ui.autoAcceptSharedQuestsCheck.checked)
    end
    if ui.autoResetInstanceCheck then
        local resetInst = ns.Actions and ns.Actions.IsResetOnNewInstanceEnabled and ns.Actions.IsResetOnNewInstanceEnabled() or false
        ui.autoResetInstanceCheck.checked = resetInst
        ui.autoResetInstanceCheck.setChecked(resetInst)
    end
    local showBlizzWarning = false
    if ui.blizzRow and ui.blizzChatStatus and ns.Actions and ns.Actions.AuditBlizzardChatConfig then
        local audit = ns.Actions.AuditBlizzardChatConfig()
        if audit.hasIssues then
            showBlizzWarning = true
            ui.blizzChatStatus:SetText("|cffffb84d! " .. audit.summary .. "|r")
            ui.blizzRow._auditSummary = audit.summary
            ui.blizzRow:Show()
            if ui.blizzChatFixBtn then
                ui.blizzChatFixBtn:Show()
            end
        else
            ui.blizzRow._auditSummary = nil
            ui.blizzRow:Hide()
            if ui.blizzChatFixBtn then
                ui.blizzChatFixBtn:Hide()
            end
        end
    end
    if ui.lowerContent and ui.lowerContentBaseY and ui.blizzBody and state.lastBlizzWarningShown ~= showBlizzWarning then
        state.lastBlizzWarningShown = showBlizzWarning
        local extra = showBlizzWarning and BLIZZ_WARNING_HEIGHT or 0
        ui.lowerContent:ClearAllPoints()
        ui.lowerContent:SetPoint("TOPLEFT", ui.blizzBody, "TOPLEFT", 0, -(ui.lowerContentBaseY + extra))
        ui.lowerContent:SetPoint("BOTTOMRIGHT", ui.blizzBody, "BOTTOMRIGHT", 0, 0)
    end
    if ui.opacityStepper then
        local pct = math.floor((Store.GetWindowOpacity() * 100) + 0.5)
        ui.opacityStepper.setValue(pct .. "%")
    end
    if ui.idleOpacityStepper then
        local idleAlpha = Store.GetIdleOpacity and Store.GetIdleOpacity() or nil
        if idleAlpha then
            local pct = math.floor((idleAlpha * 100) + 0.5)
            ui.idleOpacityStepper.setValue(pct .. "%")
        else
            ui.idleOpacityStepper.setValue("Off")
        end
    end
    if ui.showWhatsNewCheck then
        ui.showWhatsNewCheck.checked = (not Store.ShouldShowWhatsNew) or Store.ShouldShowWhatsNew()
        ui.showWhatsNewCheck.setChecked(ui.showWhatsNewCheck.checked)
    end

    local total, maxPer, maxTotal, playerCount, archivedCount = Store.GetStorageSummary()
    if ui.storageStats then
        ui.storageStats:SetText(string.format(
            "|cffc8bfa8Saved:|r %d / %d msgs  ·  %d players  ·  %d past parties",
            total,
            maxTotal,
            playerCount,
            archivedCount
        ))
    end
    if ui.maxTotalStepper then
        ui.maxTotalStepper.setValue(tostring(maxTotal))
    end
    if ui.maxPerPlayerStepper then
        ui.maxPerPlayerStepper.setValue(tostring(maxPer))
    end
end

local function restoreEscProxyIfOptionsClosed()
    if anyPanelShown() then
        return
    end
    ---@type any
    local sp = _G["SettingsPanel"]
    if sp and sp.IsShown and sp:IsShown() then
        return
    end
    ---@type any
    local iof = _G["InterfaceOptionsFrame"]
    if iof and iof.IsShown and iof:IsShown() then
        return
    end
    local mw = ns.UI and ns.UI.MainWindow or nil
    if mw and mw.SyncEscProxy then
        mw.SyncEscProxy()
    end
end

local function ensureOptionsHideHooked()
    ---@type any
    local sp = _G["SettingsPanel"]
    if sp and not state.hookedSettingsPanelHide and type(sp.HookScript) == "function" then
        state.hookedSettingsPanelHide = true
        sp:HookScript("OnHide", function()
            if C_Timer and C_Timer.After then
                C_Timer.After(0, restoreEscProxyIfOptionsClosed)
            else
                restoreEscProxyIfOptionsClosed()
            end
        end)
    end
    ---@type any
    local iof = _G["InterfaceOptionsFrame"]
    if iof and not state.hookedInterfaceOptionsHide and type(iof.HookScript) == "function" then
        state.hookedInterfaceOptionsHide = true
        iof:HookScript("OnHide", function()
            if C_Timer and C_Timer.After then
                C_Timer.After(0, restoreEscProxyIfOptionsClosed)
            else
                restoreEscProxyIfOptionsClosed()
            end
        end)
    end
end

function SettingsWindow.Open()
    if InCombatLockdown and InCombatLockdown() then
        Util.Print("Cannot open Squawker Settings during combat. Try again after combat.")
        return
    end
    SettingsWindow.Init()
    ensureOptionsHideHooked()
    SettingsWindow.Refresh()

    local mw = ns.UI and ns.UI.MainWindow or nil
    if mw and mw.SetSuppressEscCollapse then
        mw.SetSuppressEscCollapse(true)
    end

    local opened = false
    ---@type any
    local blizzSettings = _G["Settings"]
    if state.categoryID and type(blizzSettings) == "table" and type(blizzSettings.OpenToCategory) == "function" then
        opened = pcall(blizzSettings.OpenToCategory, state.categoryID) and true or false
    elseif state.panel and type(_G["InterfaceOptionsFrame_OpenToCategory"]) == "function" then
        opened = pcall(_G["InterfaceOptionsFrame_OpenToCategory"], state.panel) and true or false
    end

    if mw and mw.SetSuppressEscCollapse then
        mw.SetSuppressEscCollapse(false)
    end

    if opened then
        return
    end
    if mw and mw.SyncEscProxy then
        mw.SyncEscProxy()
    end
    Util.Print("Open Esc -> Options -> AddOns -> Squawker to configure settings.")
end

function SettingsWindow.Show()
    SettingsWindow.Open()
end

function SettingsWindow.Hide()
    Widgets.HideContextMenu()
    resetConfirmState()
end

function SettingsWindow.Toggle()
    SettingsWindow.Open()
end

function SettingsWindow.OnActivate()
    ensureOptionsHideHooked()
    resetConfirmState()
    SettingsWindow.Refresh()
end

function SettingsWindow.OnDeactivate()
    Widgets.HideContextMenu()
    resetConfirmState()
    if C_Timer and C_Timer.After then
        C_Timer.After(0, restoreEscProxyIfOptionsClosed)
    else
        restoreEscProxyIfOptionsClosed()
    end
end

function SettingsWindow.OnSizeChanged()
end

---@return Frame?
function SettingsWindow.GetPanel()
    return state.panel
end

---@return any
function SettingsWindow.GetCategoryID()
    return state.categoryID
end

---@return { key: string, name: string, panel: Frame, categoryID: any }[]
function SettingsWindow.GetSubcategories()
    return state.subPages
end

function SettingsWindow.ResetForTest()
    ui = {}
    state.confirmResetAll = false
    state.confirmToken = 0
    state.lastBlizzWarningShown = nil
    state.panel = nil
    state.panels = {}
    state.subPages = {}
    state.categoryID = nil
    state.registered = false
end

local function extractCategoryID(category)
    if type(category) ~= "table" then
        return nil
    end
    if type(category.GetID) == "function" then
        return category:GetID()
    end
    return category.ID
end

local function registerCanvasCategories()
    if state.registered or not state.panel then
        return
    end
    ---@type any
    local blizzSettings = _G["Settings"]
    if type(blizzSettings) == "table"
        and type(blizzSettings.RegisterCanvasLayoutCategory) == "function"
        and type(blizzSettings.RegisterAddOnCategory) == "function"
    then
        local ok, rootCategory = pcall(blizzSettings.RegisterCanvasLayoutCategory, state.panel, "Squawker", "Squawker")
        if ok and rootCategory then
            pcall(blizzSettings.RegisterAddOnCategory, rootCategory)
            state.categoryID = extractCategoryID(rootCategory)
            if type(blizzSettings.RegisterCanvasLayoutSubcategory) == "function" then
                for i = 1, #state.subPages do
                    local sub = state.subPages[i]
                    local subOk, subCat = pcall(blizzSettings.RegisterCanvasLayoutSubcategory, rootCategory, sub.panel, sub.name, sub.name)
                    if subOk and subCat then
                        sub.categoryID = extractCategoryID(subCat)
                    end
                end
            end
            state.registered = true
        end
    elseif type(_G["InterfaceOptions_AddCategory"]) == "function" then
        pcall(_G["InterfaceOptions_AddCategory"], state.panel)
        for i = 1, #state.subPages do
            pcall(_G["InterfaceOptions_AddCategory"], state.subPages[i].panel)
        end
        state.registered = true
    end
end

---@param globalName string
---@param displayName string
---@param subtitleText string
---@param parentName? string
---@return Frame canvas, Frame body
local function createSettingsPage(globalName, displayName, subtitleText, parentName)
    ---@type any
    local canvas = CreateFrame("Frame", globalName, _G.UIParent)
    canvas:Hide()
    canvas.name = displayName
    if parentName then
        canvas.parent = parentName
    end

    local title = canvas:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", canvas, "TOPLEFT", 16, -14)
    title:SetText(parentName and ("Squawker — " .. displayName) or displayName)

    local subtitle = canvas:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    subtitle:SetText(subtitleText)

    local body = CreateFrame("Frame", nil, canvas)
    body:SetPoint("TOPLEFT", canvas, "TOPLEFT", 4, -56)
    body:SetSize(MAX_CONTENT_WIDTH, 520)

    canvas:SetScript("OnShow", function()
        SettingsWindow.OnActivate()
    end)
    canvas:SetScript("OnHide", function()
        SettingsWindow.OnDeactivate()
    end)

    state.panels[#state.panels + 1] = canvas
    return canvas, body
end

---@param frame Frame
local function buildAppearancePage(frame)
    local y = 4

    -- Section 1: Appearance & Window
    y = createSectionHeader(frame, y, "APPEARANCE & WINDOW")

    ui.chatLayoutDropdown, y = createDropdownRow(
        frame,
        y,
        "Chat Layout Mode",
        "Responsive Chat Layout",
        "Auto switches between Side-by-Side (landscape) and Stacked (tall portrait) layouts based on window proportions — ideal for secondary or portrait monitors.",
        openChatLayoutMenu
    )

    ui.fontStepper, y = createStepperRow(
        frame,
        y,
        "Chat Font Size",
        "Chat Font Size",
        "Adjusts message stream, sidebar, and compose input text size (11pt – 18pt).",
        function(delta)
            local nextVal = stepValue(FONT_STEPS, Store.GetChatFontSize(), delta)
            Store.SetChatFontSize(nextVal)
            if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.ApplyTypography then
                ns.UI.ChatWindow.ApplyTypography()
            end
            SettingsWindow.Refresh()
        end
    )

    ui.fontFamilyDropdown, y = createDropdownRow(
        frame,
        y,
        "Font Family",
        "Chat Font Family",
        "Choose a built-in WoW font (or LibSharedMedia-3.0 font if installed) for Squawker's chat stream, sidebar, and compose input.",
        openFontFamilyMenu
    )

    ui.fontStyleDropdown, y = createDropdownRow(
        frame,
        y,
        "Text Outline / Shadow",
        "Text Outline / Shadow",
        "Adds a drop shadow or crisp outline to chat text to improve readability over bright zones or at lower window opacity.",
        openFontStyleMenu
    )

    ui.timestampDropdown, y = createDropdownRow(
        frame,
        y,
        "Chat Timestamps",
        "Chat Timestamps",
        "Choose whether Squawker follows WoW's native Chat Timestamps setting or uses a custom override format.",
        openTimestampMenu
    )

    ui.syncBlizzColorsCheck, y = createCheckboxRow(
        frame,
        y + 2,
        "Sync channel colors with Blizzard",
        "Sync Blizzard Channel Colors",
        "Pulls channel, group, and whisper colors from WoW's ChatTypeInfo settings (falling back to Squawker defaults) across All Chat, channels, and DMs.",
        function(checked)
            Store.SetSyncBlizzardChannelColors(checked)
            if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.Refresh then
                ns.UI.ChatWindow.Refresh()
            end
        end
    )

    ui.opacityStepper, y = createStepperRow(
        frame,
        y + 2,
        "Window Opacity",
        "Window Opacity",
        "Adjusts the active transparency of Squawker (70% – 100%).",
        function(delta)
            local nextVal = stepValue(OPACITY_STEPS, Store.GetWindowOpacity(), delta)
            Store.SetWindowOpacity(nextVal)
            applyAllWindowOpacity()
            SettingsWindow.Refresh()
        end
    )

    ui.idleOpacityStepper, y = createStepperRow(
        frame,
        y,
        "Idle / Unfocused Opacity",
        "Idle / Unfocused Opacity",
        "Smoothly fades Squawker to this opacity (Off, or 20% – 90%) when the mouse is away and no Squawker input is focused, brightening immediately on hover or focus.",
        function(delta)
            local cur = (Store.GetIdleOpacity and Store.GetIdleOpacity()) or 0
            local nextVal = stepValue(IDLE_OPACITY_STEPS, cur, delta)
            Store.SetIdleOpacity(nextVal > 0 and nextVal or nil)
            applyAllWindowOpacity()
            SettingsWindow.Refresh()
        end
    )

    ui.lockWindowCheck, y = createCheckboxRow(
        frame,
        y,
        "Lock window position & size",
        "Lock Window",
        "Prevents dragging or resizing the Squawker window so you don't accidentally move it during combat.",
        function(checked)
            Store.SetWindowLocked(checked)
            if ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.ApplyLockState then
                ns.UI.MainWindow.ApplyLockState()
            end
        end
    )

    ui.autoCollapseCombatCheck, y = createCheckboxRow(
        frame,
        y,
        "Auto-collapse window in combat",
        "Auto-Collapse in Combat",
        "Automatically minimizes Squawker downward to its compact title bar when entering combat, and restores it when leaving combat.",
        function(checked)
            Store.SetAutoCollapseInCombat(checked)
        end
    )

    ui.minimapCheck, y = createCheckboxRow(
        frame,
        y,
        "Show minimap launcher button",
        "Minimap Button",
        "Toggles the draggable Squawker icon around your minimap.",
        function(checked)
            if ns.UI and ns.UI.MinimapButton then
                if checked then
                    ns.UI.MinimapButton.Show()
                else
                    ns.UI.MinimapButton.Hide()
                end
            else
                Store.SetMinimapHidden(not checked)
            end
        end
    )

    y = y + 4
    local resetLayoutBtn = Widgets.CreateActionButton(frame, "Reset Window Layout", function()
        if ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.ResetLayout then
            ns.UI.MainWindow.ResetLayout()
        elseif Store.ResetWindowLayout then
            Store.ResetWindowLayout()
        end
        SettingsWindow.Refresh()
        Util.Print("Window position and size reset to defaults.")
    end)
    resetLayoutBtn:SetHeight(24)
    resetLayoutBtn:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -y)
    resetLayoutBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -y)
    Widgets.AttachTooltip(
        resetLayoutBtn,
        "Reset Window Position & Size",
        "Recenters Squawker to its default size and position, unlocks the window, and resets the Player Profile popup position (keeps all saved chat history and settings)."
    )
    ui.resetLayoutBtn = resetLayoutBtn
end

---@param frame Frame
local function buildChatFiltersPage(frame)
    local y = 4

    -- Section 2: Chat & Input
    y = createSectionHeader(frame, y, "CHAT & INPUT")

    ui.enterCheck, y = createCheckboxRow(
        frame,
        y,
        "Capture Enter, / & Reply keys for Squawker Chat",
        "Capture Enter, / & Reply Keys",
        "When enabled and Squawker is open, pressing Enter expands Squawker if minimized (and focuses its input when expanded), pressing / opens Squawker's input pre-filled with /, and pressing your Reply keybind (default R) jumps straight to your last whisper.",
        function(checked)
            Store.SetChatCaptureEnter(checked)
            if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.SyncEnterBinding then
                ns.UI.ChatWindow.SyncEnterBinding()
            end
        end
    )

    ui.focusGuardCheck, y = createCheckboxRow(
        frame,
        y,
        "Release chat input focus when moving",
        "Release Chat Focus When Moving",
        "Automatically exits Squawker's chat box and rewinds accidental movement keys (such as WASD + Space, held movement keys, or clicking and steering in the 3D world) when you try to move your character.",
        function(checked)
            if Store.SetAutoReleaseFocusOnMove then
                Store.SetAutoReleaseFocusOnMove(checked)
            end
        end
    )

    ui.npcChatCheck, y = createCheckboxRow(
        frame,
        y,
        "Capture NPC dialogue in #System",
        "Capture NPC Dialogue",
        "Records NPC say, yell, emote, and whisper lines into #System (useful when Blizzard's default chat frame is hidden).",
        function(checked)
            Store.SetCaptureNpcChat(checked)
        end
    )

    ui.typingIndicatorCheck, y = createCheckboxRow(
        frame,
        y,
        "Share typing indicator with Squawker users",
        "Typing Indicators",
        "Lets other Squawker users see when you are actively typing in whispers, Battle.net DMs, Party/Raid, or Guild chat. Turn off to opt out.",
        function(checked)
            Store.SetSendTypingIndicators(checked)
            if ns.Typing and ns.Typing.OnSettingChanged then
                ns.Typing.OnSettingChanged(checked)
            end
        end
    )

    -- Section 4: Spam & Filters
    y = createSectionHeader(frame, y + 6, "SPAM & FILTERS")

    ui.foldSpamCheck, y = createCheckboxRow(
        frame,
        y,
        "Fold consecutive duplicate spam (x2, x3...)",
        "Fold Duplicate Spam",
        "Collapses back-to-back identical messages from the same player within 2 minutes into a single line with a repeat counter.",
        function(checked)
            Store.SetChatFoldSpam(checked)
            if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.Refresh then
                ns.UI.ChatWindow.Refresh()
            end
        end
    )

    ui.filterModeDropdown, y = createDropdownRow(
        frame,
        y + 2,
        "Filter Display Mode",
        "Spam / Topic Filter Mode",
        "Controls how public-channel messages matching your Filter Keywords appear in Chat: Collapse into a clickable summary row, Dim in place, or Hide. Analytics is never affected.",
        openFilterModeMenu
    )

    local filterRow = CreateFrame("Frame", nil, frame)
    filterRow:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -(y + 2))
    filterRow:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -(y + 2))
    filterRow:SetHeight(24)

    local filterLabel = filterRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    filterLabel:SetPoint("LEFT", filterRow, "LEFT", 2, 0)
    filterLabel:SetWidth(94)
    filterLabel:SetJustifyH("LEFT")
    filterLabel:SetText("Filter Keywords")
    filterLabel:SetTextColor(0.86, 0.80, 0.68)

    local function saveFilterKeywords()
        if not ui.filterKeywordInput or not ui.filterKeywordInput.editBox then
            return
        end
        Store.SetFilterKeywords(ui.filterKeywordInput.editBox:GetText() or "")
        local normalized = Store.GetFilterKeywordsText()
        ui.filterKeywordInput.editBox:SetText(normalized)
        if ui.filterKeywordInput.placeholder then
            ui.filterKeywordInput.placeholder:SetShown(normalized == "")
        end
        if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.Refresh then
            ns.UI.ChatWindow.Refresh()
        end
    end

    local filterSaveBtn = Widgets.CreateActionButton(filterRow, "Save", function()
        saveFilterKeywords()
        if ui.filterKeywordInput and ui.filterKeywordInput.editBox then
            ui.filterKeywordInput.editBox:ClearFocus()
        end
    end)
    filterSaveBtn:SetSize(46, 22)
    filterSaveBtn:SetPoint("RIGHT", filterRow, "RIGHT", 0, 0)

    ui.filterKeywordInput = Widgets.CreateTextInput(filterRow, {
        placeholder = "e.g. boost, gdkp, wts carry",
        maxLetters = 200,
        onEnter = function()
            saveFilterKeywords()
            if ui.filterKeywordInput and ui.filterKeywordInput.editBox then
                ui.filterKeywordInput.editBox:ClearFocus()
            end
        end,
        onBlur = saveFilterKeywords,
    })
    ui.filterKeywordInput:SetHeight(22)
    ui.filterKeywordInput:SetPoint("LEFT", filterLabel, "RIGHT", 6, 0)
    ui.filterKeywordInput:SetPoint("RIGHT", filterSaveBtn, "LEFT", -4, 0)
    Widgets.AttachTooltip(
        filterRow,
        "Public Chat Filter Keywords",
        "Comma-separated keywords/phrases to collapse, dim, or hide in public channels (General, Trade, LFG, Local, custom). Never filters DMs, Guild, or Party chat, and never affects Analytics."
    )
end

---@param frame Frame
local function buildAlertsPage(frame)
    local y = 4

    -- Section 3: Alerts & Sounds
    y = createSectionHeader(frame, y, "ALERTS & SOUNDS")

    ui.alertSoundDropdown, y = createDropdownRow(
        frame,
        y,
        "DM & Party Sound",
        "DM & Party Alert Sound",
        "Plays an alert sound when an incoming Direct Message or Party message arrives while you are not actively reading that thread. Selecting a sound plays a preview.",
        openAlertSoundMenu
    )

    ui.uiSoundsCheck, y = createCheckboxRow(
        frame,
        y + 2,
        "Play UI interaction sounds",
        "UI Interaction Sounds",
        "Plays subtle WoW interface sounds when opening Squawker, switching tabs, selecting chat threads, or clicking buttons and menus (uses WoW's SFX volume).",
        function(checked)
            Store.SetUISoundsEnabled(checked)
        end
    )

    ui.mentionsCheck, y = createCheckboxRow(
        frame,
        y,
        "Highlight mentions of your character name",
        "Mention Highlighting",
        "Highlights incoming chat messages that mention your character's name.",
        function(checked)
            Store.SetHighlightMentions(checked)
            if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.Refresh then
                ns.UI.ChatWindow.Refresh()
            end
        end
    )

    ui.keywordSoundCheck, y = createCheckboxRow(
        frame,
        y,
        "Play alert sound on mention / keyword match",
        "Mention & Keyword Alert Sound",
        "Plays your selected alert sound (throttled to once every 3 seconds) when a message matches your character name or watchlist keywords.",
        function(checked)
            Store.SetKeywordAlertSound(checked)
        end
    )

    -- Keyword Watchlist input row
    local kwRow = CreateFrame("Frame", nil, frame)
    kwRow:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -(y + 2))
    kwRow:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -(y + 2))
    kwRow:SetHeight(24)

    local kwLabel = kwRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    kwLabel:SetPoint("LEFT", kwRow, "LEFT", 2, 0)
    kwLabel:SetWidth(94)
    kwLabel:SetJustifyH("LEFT")
    kwLabel:SetText("Watch Keywords")
    kwLabel:SetTextColor(0.86, 0.80, 0.68)

    local function saveKeywords()
        if not ui.keywordInput or not ui.keywordInput.editBox then
            return
        end
        Store.SetKeywordAlerts(ui.keywordInput.editBox:GetText() or "")
        local normalized = Store.GetKeywordAlertsText()
        ui.keywordInput.editBox:SetText(normalized)
        if ui.keywordInput.placeholder then
            ui.keywordInput.placeholder:SetShown(normalized == "")
        end
        if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.Refresh then
            ns.UI.ChatWindow.Refresh()
        end
    end

    local kwSaveBtn = Widgets.CreateActionButton(kwRow, "Save", function()
        saveKeywords()
        if ui.keywordInput and ui.keywordInput.editBox then
            ui.keywordInput.editBox:ClearFocus()
        end
    end)
    kwSaveBtn:SetSize(46, 22)
    kwSaveBtn:SetPoint("RIGHT", kwRow, "RIGHT", 0, 0)

    ui.keywordInput = Widgets.CreateTextInput(kwRow, {
        placeholder = "e.g. BWL, tank, enchant, port",
        maxLetters = 200,
        onEnter = function()
            saveKeywords()
            if ui.keywordInput and ui.keywordInput.editBox then
                ui.keywordInput.editBox:ClearFocus()
            end
        end,
        onBlur = saveKeywords,
    })
    ui.keywordInput:SetHeight(22)
    ui.keywordInput:SetPoint("LEFT", kwLabel, "RIGHT", 6, 0)
    ui.keywordInput:SetPoint("RIGHT", kwSaveBtn, "LEFT", -4, 0)
    Widgets.AttachTooltip(
        kwRow,
        "Keyword Watchlist",
        "Comma-separated keywords to highlight (and optionally ping) in Trade, LFG, Guild, and Party chat (e.g. BWL, tank, port)."
    )
    y = y + 30

    ui.friendAlertsCheck, y = createCheckboxRow(
        frame,
        y,
        "Show Battle.net friend online/offline notices",
        "Battle.net Friend Alerts",
        "Posts a subtle line in #System when a Battle.net friend logs online or offline.",
        function(checked)
            if Store.SetFriendAlertsEnabled then
                Store.SetFriendAlertsEnabled(checked)
            end
        end
    )
end

---@param frame Frame
local function buildSocialPartyPage(frame)
    local y = 4

    -- Section 5: Social & Party
    y = createSectionHeader(frame, y, "SOCIAL & PARTY")

    ui.autoAcceptSharedQuestsCheck, y = createCheckboxRow(
        frame,
        y,
        "Auto-accept quests shared by party",
        "Auto-Accept Shared Quests",
        "Automatically accepts quests shared by party or raid members (including escort quest confirmations). Hold Shift when a quest arrives to bypass.",
        function(checked)
            Store.SetAutoAcceptSharedQuests(checked)
        end
    )

    ui.autoResetInstanceCheck, y = createCheckboxRow(
        frame,
        y,
        "Auto-reset party stats on new instance",
        "Auto-Reset on New Instance",
        "Automatically clears combat stats when entering a new dungeon or raid instance.",
        function(checked)
            if ns.Actions and ns.Actions.SetResetOnNewInstanceEnabled then
                ns.Actions.SetResetOnNewInstanceEnabled(checked)
            end
        end
    )

    ui.autoThankBuffsCheck, y = createCheckboxRow(
        frame,
        y,
        "Auto-thank strangers who buff, heal, or rez you",
        "Auto-Thank Strangers",
        "Automatically performs a /thank emote after a short random delay when a player outside your party, raid, guild, and friends list buffs, heals, or resurrects you (60s cooldown per player).",
        function(checked)
            if Store.SetAutoThankStrangerBuffs then
                Store.SetAutoThankStrangerBuffs(checked)
            end
        end
    )

    ui.shareDingCheck, y = createCheckboxRow(
        frame,
        y,
        "Share level-up Ding cards with Squawker users",
        "Squawker Ding Cards",
        "Shows a level-up milestone card with a one-click Gratz reaction in Guild and Party chat for other Squawker users without adding noise to standard chat.",
        function(checked)
            if Store.SetShareDingMilestones then
                Store.SetShareDingMilestones(checked)
            end
        end
    )

    ui.dingNormalChatCheck, y = createCheckboxRow(
        frame,
        y,
        "Also announce level-ups in normal Guild/Party chat",
        "Announce Ding in Standard Chat",
        "Optionally posts a standard 'Ding! Level N!' message to Guild and/or Party chat whenever you level up.",
        function(checked)
            if Store.SetDingNormalChat then
                Store.SetDingNormalChat(checked)
            end
        end
    )

    ui.whisperInviteCheck, y = createCheckboxRow(
        frame,
        y,
        "Auto-invite on whisper keyword",
        "Whisper-to-Invite",
        "Automatically invites allowed players to your party or raid when they whisper an exact invite keyword (when you are ungrouped, group leader, or raid assistant).",
        function(checked)
            if Store.SetWhisperInviteEnabled then
                Store.SetWhisperInviteEnabled(checked)
            end
        end
    )

    ui.whisperInviteScopeDropdown, y = createDropdownRow(
        frame,
        y + 2,
        "Whisper-Invite Allowed",
        "Whisper-Invite Scope",
        "Choose who can trigger Whisper-to-Invite: Friends (character & Battle.net) and Guildmates, Guildmates only, or Friends only.",
        openWhisperInviteScopeMenu
    )

    local invRow = CreateFrame("Frame", nil, frame)
    invRow:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -(y + 2))
    invRow:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -(y + 2))
    invRow:SetHeight(24)

    local invLabel = invRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    invLabel:SetPoint("LEFT", invRow, "LEFT", 2, 0)
    invLabel:SetWidth(94)
    invLabel:SetJustifyH("LEFT")
    invLabel:SetText("Invite Keywords")
    invLabel:SetTextColor(0.86, 0.80, 0.68)

    local function saveWhisperInviteKeywords()
        if not ui.whisperInviteKeywordsInput or not ui.whisperInviteKeywordsInput.editBox then
            return
        end
        if Store.SetWhisperInviteKeywords then
            Store.SetWhisperInviteKeywords(ui.whisperInviteKeywordsInput.editBox:GetText() or "")
        end
        local normalized = Store.GetWhisperInviteKeywordsText and Store.GetWhisperInviteKeywordsText() or ""
        ui.whisperInviteKeywordsInput.editBox:SetText(normalized)
        if ui.whisperInviteKeywordsInput.placeholder then
            ui.whisperInviteKeywordsInput.placeholder:SetShown(normalized == "")
        end
    end

    local invSaveBtn = Widgets.CreateActionButton(invRow, "Save", function()
        saveWhisperInviteKeywords()
        if ui.whisperInviteKeywordsInput and ui.whisperInviteKeywordsInput.editBox then
            ui.whisperInviteKeywordsInput.editBox:ClearFocus()
        end
    end)
    invSaveBtn:SetSize(46, 22)
    invSaveBtn:SetPoint("RIGHT", invRow, "RIGHT", 0, 0)

    ui.whisperInviteKeywordsInput = Widgets.CreateTextInput(invRow, {
        placeholder = "e.g. inv, invite, +1",
        maxLetters = 120,
        onEnter = function()
            saveWhisperInviteKeywords()
            if ui.whisperInviteKeywordsInput and ui.whisperInviteKeywordsInput.editBox then
                ui.whisperInviteKeywordsInput.editBox:ClearFocus()
            end
        end,
        onBlur = saveWhisperInviteKeywords,
    })
    ui.whisperInviteKeywordsInput:SetHeight(22)
    ui.whisperInviteKeywordsInput:SetPoint("LEFT", invLabel, "RIGHT", 6, 0)
    ui.whisperInviteKeywordsInput:SetPoint("RIGHT", invSaveBtn, "LEFT", -4, 0)
    Widgets.AttachTooltip(
        invRow,
        "Whisper-to-Invite Keywords",
        "Comma-separated exact whisper words that trigger an automatic party invite (default: inv, invite, +1)."
    )
end

---@param frame Frame
local function buildBlizzardUIPage(frame)
    ui.blizzBody = frame
    local y = 4

    -- Section 6: Blizzard UI
    y = createSectionHeader(frame, y, "BLIZZARD UI")

    ui.hideBlizzCheck, y = createCheckboxRow(
        frame,
        y,
        "Hide Blizzard default chat frame",
        "Hide Blizzard Chat Frame",
        "Makes WoW's default chat frames invisible and click-through while keeping all chat channels subscribed for Squawker, and hides Squawker's title-bar close button so you don't accidentally close your only chat window.",
        function(checked)
            Store.SetHideBlizzardChat(checked)
            if ns.Actions and ns.Actions.ApplyBlizzardChatVisibility then
                ns.Actions.ApplyBlizzardChatVisibility()
            end
        end
    )

    local blizzRow = CreateFrame("Frame", nil, frame)
    blizzRow:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -y)
    blizzRow:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -y)
    blizzRow:SetHeight(22)
    blizzRow:EnableMouse(true)
    blizzRow:Hide()
    Widgets.AttachTooltip(
        blizzRow,
        "Blizzard General Chat Warning",
        function()
            return blizzRow._auditSummary
        end,
        "ANCHOR_RIGHT"
    )
    ui.blizzRow = blizzRow

    ui.blizzChatFixBtn = Widgets.CreateActionButton(blizzRow, "Fix", function()
        if ns.Actions and ns.Actions.FixBlizzardChatConfig then
            ns.Actions.FixBlizzardChatConfig()
            SettingsWindow.Refresh()
        end
    end)
    ui.blizzChatFixBtn:SetSize(42, 20)
    ui.blizzChatFixBtn:SetPoint("RIGHT", blizzRow, "RIGHT", 0, 0)
    ui.blizzChatFixBtn:Hide()
    Widgets.AttachTooltip(ui.blizzChatFixBtn, "Restore Blizzard Chat Config", "Re-enables missing channels & message types on Blizzard's General tab so Squawker receives everything.")

    ui.blizzChatStatus = blizzRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.blizzChatStatus:SetPoint("LEFT", blizzRow, "LEFT", 2, 0)
    ui.blizzChatStatus:SetPoint("RIGHT", ui.blizzChatFixBtn, "LEFT", -6, 0)
    ui.blizzChatStatus:SetJustifyH("LEFT")
    ui.blizzChatStatus:SetWordWrap(false)

    local lowerContent = CreateFrame("Frame", nil, frame)
    lowerContent:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -y)
    lowerContent:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    ui.lowerContent = lowerContent
    ui.lowerContentBaseY = y

    local ly = 0

    ui.hideBlizzDamageMeterCheck, ly = createCheckboxRow(
        lowerContent,
        ly,
        "Hide Blizzard Damage Meter (keep recording)",
        "Hide Blizzard Damage Meter",
        "Ensures WoW's built-in Damage Meter stays enabled for Squawker Party Stats while keeping Blizzard's on-screen widget invisible and click-through (temporarily visible in Edit Mode).",
        function(checked)
            Store.SetHideBlizzardDamageMeter(checked)
            if ns.Actions and ns.Actions.ApplyBlizzardDamageMeterVisibility then
                ns.Actions.ApplyBlizzardDamageMeterVisibility()
            end
        end
    )
end

---@param frame Frame
local function buildDataUpdatesPage(frame)
    local ly = 4
    local btnWidth = math.floor((MAX_CONTENT_WIDTH - 28 - 8) / 2)

    -- Section 7: Storage & Data
    ly = createSectionHeader(frame, ly, "STORAGE & DATA")

    ui.storageStats = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.storageStats:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -ly)
    ui.storageStats:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -16, -ly)
    ui.storageStats:SetJustifyH("LEFT")
    ui.storageStats:SetWordWrap(false)
    ly = ly + 20

    ui.maxTotalStepper, ly = createStepperRow(
        frame,
        ly,
        "Max Saved Messages (Total)",
        "Global Message Cap",
        "Maximum saved messages kept across all players before oldest entries are pruned.",
        function(delta)
            local _, _, curTotal = Store.GetRetentionStats()
            local nextVal = stepValue(MAX_TOTAL_STEPS, curTotal, delta)
            Store.SetRetentionLimits(nil, nextVal)
            SettingsWindow.Refresh()
        end
    )

    ui.maxPerPlayerStepper, ly = createStepperRow(
        frame,
        ly,
        "Max Saved Messages (Per Player)",
        "Per-Player Message Cap",
        "Maximum recent messages stored per player dossier.",
        function(delta)
            local _, curPer = Store.GetRetentionStats()
            local nextVal = stepValue(MAX_PER_PLAYER_STEPS, curPer, delta)
            Store.SetRetentionLimits(nextVal, nil)
            SettingsWindow.Refresh()
        end
    )

    -- Reset buttons row
    ly = ly + 8

    local resetSessionBtn = Widgets.CreateActionButton(frame, "Reset Session", function()
        Store.ResetSession()
        if ns.UI and ns.UI.Refresh then
            ns.UI.Refresh()
        end
        SettingsWindow.Refresh()
        Util.Print("Session counters cleared.")
    end)
    resetSessionBtn:SetSize(btnWidth, 24)
    resetSessionBtn:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -ly)
    Widgets.AttachTooltip(resetSessionBtn, "Reset Session", "Clears only the current Session counters while keeping all saved history intact.")
    ui.resetSessionBtn = resetSessionBtn

    ui.resetAllBtn = Widgets.CreateActionButton(frame, "Reset All Data", function()
        if not state.confirmResetAll then
            state.confirmResetAll = true
            state.confirmToken = state.confirmToken + 1
            local token = state.confirmToken
            if ui.resetAllBtn._label then
                ui.resetAllBtn._label:SetText("Click Again to Wipe")
                ui.resetAllBtn._label:SetTextColor(1.0, 0.35, 0.32)
            end
            if C_Timer and C_Timer.After then
                C_Timer.After(4, function()
                    if state.confirmResetAll and state.confirmToken == token then
                        resetConfirmState()
                    end
                end)
            end
            return
        end

        resetConfirmState()
        Store.ResetAll()
        if ns.UI and ns.UI.ResetFilters then
            ns.UI.ResetFilters()
        end
        if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.ResetState then
            ns.UI.ChatWindow.ResetState()
        end
        if ns.UI and ns.UI.Refresh then
            ns.UI.Refresh()
        end
        if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.Refresh then
            ns.UI.ChatWindow.Refresh()
        end
        SettingsWindow.Refresh()
        Util.Print("All saved Squawker data wiped.")
    end)
    ui.resetAllBtn:SetSize(btnWidth, 24)
    ui.resetAllBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -ly)
    Widgets.AttachTooltip(ui.resetAllBtn, "Reset All Data", "Permanently wipes all saved players, messages, DMs, and past parties from SquawkerDB (requires two clicks).")
    ly = ly + 30

    -- Section 8: Setup & Updates
    ly = createSectionHeader(frame, ly + 4, "SETUP & UPDATES")

    ui.showWhatsNewCheck, ly = createCheckboxRow(
        frame,
        ly,
        "Show 'What's New' dialog on updates",
        "Show What's New on Updates",
        "Automatically opens a brief release-highlights dialog once after updating Squawker to a new version.",
        function(val)
            if Store.SetShowWhatsNew then
                Store.SetShowWhatsNew(val)
            end
            if ns.UI and ns.UI.WhatsNewView and ns.UI.WhatsNewView.Refresh then
                ns.UI.WhatsNewView.Refresh()
            end
            SettingsWindow.Refresh()
        end
    )

    ly = ly + 4
    local showWelcomeBtn = Widgets.CreateActionButton(frame, "Show Welcome", function()
        if ns.UI and ns.UI.WelcomeView and ns.UI.WelcomeView.Show then
            ns.UI.WelcomeView.Show()
        elseif ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.OpenWelcome then
            ns.UI.MainWindow.OpenWelcome()
        end
    end)
    showWelcomeBtn:SetSize(btnWidth, 24)
    showWelcomeBtn:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -ly)
    Widgets.AttachTooltip(
        showWelcomeBtn,
        "Show Welcome Screen",
        "Re-opens the Squawker Welcome & Quick Setup screen."
    )
    ui.showWelcomeBtn = showWelcomeBtn

    local whatsNewBtn = Widgets.CreateActionButton(frame, "What's New", function()
        if ns.UI and ns.UI.WhatsNewView and ns.UI.WhatsNewView.Show then
            ns.UI.WhatsNewView.Show()
        end
    end)
    whatsNewBtn:SetSize(btnWidth, 24)
    whatsNewBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -ly)
    Widgets.AttachTooltip(
        whatsNewBtn,
        "What's New",
        "Opens the release highlights dialog showing recent Squawker updates."
    )
    ui.whatsNewBtn = whatsNewBtn
end

function SettingsWindow.Init()
    if state.panel then
        registerCanvasCategories()
        return
    end

    local rootPanel, rootBody = createSettingsPage(
        "SquawkerOptionsPanel",
        "Squawker",
        "Window layout, typography, opacity, and minimap launcher (/squawk settings)."
    )
    state.panel = rootPanel
    buildAppearancePage(rootBody)

    local subDefs = {
        {
            key = "chat",
            globalName = "SquawkerOptionsChatPanel",
            name = "Chat & Filters",
            subtitle = "Key capture, movement focus guard, NPC chat, spam folding, and public channel filters.",
            build = buildChatFiltersPage,
        },
        {
            key = "alerts",
            globalName = "SquawkerOptionsAlertsPanel",
            name = "Alerts & Sounds",
            subtitle = "DM and Party alert sounds, UI sounds, mention highlights, keyword watchlist, and friend notices.",
            build = buildAlertsPage,
        },
        {
            key = "social",
            globalName = "SquawkerOptionsSocialPanel",
            name = "Social & Party",
            subtitle = "Shared quests, instance stat resets, auto-thank, Ding milestones, and whisper-to-invite.",
            build = buildSocialPartyPage,
        },
        {
            key = "blizzard",
            globalName = "SquawkerOptionsBlizzardPanel",
            name = "Blizzard UI",
            subtitle = "Default Blizzard chat frame visibility, General chat health check, and Damage Meter integration.",
            build = buildBlizzardUIPage,
        },
        {
            key = "data",
            globalName = "SquawkerOptionsDataPanel",
            name = "Data & Updates",
            subtitle = "Saved message retention limits, session/data reset, Welcome setup, and release highlights.",
            build = buildDataUpdatesPage,
        },
    }

    for i = 1, #subDefs do
        local def = subDefs[i]
        local subPanel, subBody = createSettingsPage(def.globalName, def.name, def.subtitle, "Squawker")
        def.build(subBody)
        state.subPages[#state.subPages + 1] = {
            key = def.key,
            name = def.name,
            panel = subPanel,
            categoryID = nil,
        }
    end

    registerCanvasCategories()
    SettingsWindow.Refresh()
end
