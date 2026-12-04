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

local MAX_RENDERED_MESSAGES = 140

---@class YapperChatMsgRow: Button
---@field text FontString
---@field highlight Texture
---@field hoverBg Texture
---@field divider Texture
---@field sessionLeftLine Texture
---@field sessionRightLine Texture
---@field sessionLabel FontString
---@field isSessionBreak? boolean
---@field senderKey? string
---@field senderName? string
---@field rawText? string
---@field isBNet? boolean
---@field bnetKey? string
---@field msgRef? YapperMessage|YapperPartyMessage|YapperBNetMessage
---@field _hoveringLink? boolean
---@field _lastLinkClick? number

---@class YapperRenderedLine
---@field line string
---@field isMatch boolean
---@field isSessionBreak? boolean
---@field dividerTone? "session" | "shard"
---@field timestamp? integer
---@field shard? string
---@field senderKey? string
---@field senderName? string
---@field rawText? string
---@field isBNet? boolean
---@field bnetKey? string
---@field msgRef? YapperMessage|YapperPartyMessage|YapperBNetMessage

---@param row YapperChatMsgRow
local function openMessageContextMenu(row)
    local rawText = row.rawText
    if not rawText and row.msgRef then
        rawText = tostring(row.msgRef.m or "")
    end
    local cleanCopy = Util.StripChatFormatting(tostring(rawText or ""):gsub("^%[To [^%]]+%]%s*", ""))

    if row.isBNet then
        local heading = "|cff52c8ff" .. (row.senderName or "Battle.net") .. "|r"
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
        Widgets.ShowContextMenu(heading, items)
        return
    end

    local senderKey = row.senderKey
    if not senderKey then
        if cleanCopy == "" then
            return
        end
        local heading = "|cff" .. (ns.CHANNEL_COLORS.System or "ffdf5d") .. "#System|r"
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
        Widgets.ShowContextMenu(heading, items)
        return
    end
    local p = Store.GetPlayer(senderKey)
    local displayName = row.senderName or (p and p.name) or senderKey
    local isSelf = Util.IsSelfPlayer(senderKey, p)
    local heading = Util.ColorizeName(displayName, p and p.class or nil)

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

    local senderPresence = (not isSelf) and Actions.GetPlayerPresence(senderKey, p) or nil
    local senderOffline = (senderPresence ~= nil) and (senderPresence.status == "offline")

    if not isSelf and state.activeThreadId ~= ("dm:" .. senderKey) then
        table.insert(items, {
            label = senderOffline and "Direct Message (Offline)" or "Direct Message (Whisper)",
            disabled = senderOffline,
            onClick = function()
                ChatWindow.OpenDM(senderKey)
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

    if not isSelf then
        local whoDisabled = senderOffline and senderPresence ~= nil and senderPresence.isLive
        table.insert(items, {
            label = whoDisabled and "/who Lookup (Offline)" or "/who Lookup",
            disabled = whoDisabled,
            onClick = function()
                Actions.LookupWho(senderKey, Store.GetPlayer(senderKey), function()
                    ChatWindow.Refresh()
                end)
            end,
        })
        if Actions.IsCharacterFriend and Actions.AddFriend and Actions.RemoveCharacterFriend then
            local sp = Store.GetPlayer(senderKey)
            local isCharFriend = Actions.IsCharacterFriend(senderKey, sp)
            table.insert(items, {
                label = isCharFriend and "Remove Friend" or "Add Friend",
                onClick = function()
                    if isCharFriend then
                        Actions.RemoveCharacterFriend(senderKey)
                    else
                        Actions.AddFriend(senderKey)
                    end
                    ChatWindow.Refresh()
                end,
            })
            if isCharFriend and Actions.SetCharacterFriendNote and Widgets.ShowPromptDialog then
                local fInfo = Actions.GetFriendInfo and Actions.GetFriendInfo(senderKey, sp) or nil
                table.insert(items, {
                    label = "Edit Friend Note",
                    onClick = function()
                        Widgets.ShowPromptDialog("Friend Note: " .. (row.senderName or senderKey), fInfo and fInfo.note or "", "Save", function(note)
                            Actions.SetCharacterFriendNote(senderKey, note)
                            ChatWindow.Refresh()
                        end)
                    end,
                })
            end
        end
        if Actions.InvitePlayer then
            table.insert(items, {
                label = senderOffline and "Invite to Party (Offline)" or "Invite to Party",
                disabled = senderOffline,
                onClick = function()
                    Actions.InvitePlayer(senderKey, Store.GetPlayer(senderKey))
                end,
            })
        end
        if Actions.IsIgnored and Actions.ToggleIgnore then
            local sp = Store.GetPlayer(senderKey)
            local isIgnored = Actions.IsIgnored(senderKey, sp)
            table.insert(items, {
                label = isIgnored and "Unignore Player" or "Ignore Player",
                color = isIgnored and Theme.SUCCESS or Theme.DANGER,
                onClick = function()
                    Actions.ToggleIgnore(senderKey, Store.GetPlayer(senderKey))
                    ChatWindow.Refresh()
                end,
            })
        end
        if Store.AddFilterKeyword and Widgets.ShowPromptDialog then
            table.insert(items, {
                label = "Filter Phrase...",
                onClick = function()
                    Widgets.ShowPromptDialog("Filter Phrase in Public Chat", "", "Add Filter", function(phrase)
                        if Store.AddFilterKeyword(phrase) then
                            ChatWindow.Refresh()
                            if ns.UI and ns.UI.SettingsWindow and ns.UI.SettingsWindow.Refresh then
                                ns.UI.SettingsWindow.Refresh()
                            end
                        end
                    end)
                end,
            })
        end
    end

    table.insert(items, { isDivider = true })
    table.insert(items, {
        label = "Echo to Blizzard Chat (Report)",
        onClick = function()
            Actions.EchoChatLink(senderKey, Store.GetPlayer(senderKey), row.msgRef --[[@as YapperMessage?]])
        end,
    })

    Widgets.ShowContextMenu(heading, items)
end

---@param index integer
---@return YapperChatMsgRow
local function getOrCreateMsgRow(index)
    local row = state.msgPool[index]
    if row then
        return row
    end

    row = CreateFrame("Button", nil, ui.msgChild) --[[@as YapperChatMsgRow]]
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

    local sessionLabel = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sessionLabel:SetPoint("CENTER", row, "CENTER", 0, 0)
    sessionLabel:SetJustifyH("CENTER")
    sessionLabel:SetTextColor(0.82, 0.71, 0.45)
    sessionLabel:Hide()
    row.sessionLabel = sessionLabel

    local sessionLeftLine = row:CreateTexture(nil, "ARTWORK")
    sessionLeftLine:SetHeight(1)
    sessionLeftLine:SetPoint("LEFT", row, "LEFT", 8, 0)
    sessionLeftLine:SetPoint("RIGHT", sessionLabel, "LEFT", -8, 0)
    sessionLeftLine:SetColorTexture(0.70, 0.56, 0.28, 0.55)
    sessionLeftLine:Hide()
    row.sessionLeftLine = sessionLeftLine

    local sessionRightLine = row:CreateTexture(nil, "ARTWORK")
    sessionRightLine:SetHeight(1)
    sessionRightLine:SetPoint("LEFT", sessionLabel, "RIGHT", 8, 0)
    sessionRightLine:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    sessionRightLine:SetColorTexture(0.70, 0.56, 0.28, 0.55)
    sessionRightLine:Hide()
    row.sessionRightLine = sessionRightLine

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
        onPlayerEnter = function(self, pKey)
            if not GameTooltip then
                return
            end
            local p = Store.GetPlayer(pKey)
            local friendInfo = Actions.GetFriendInfo(pKey, p)
            local heading = Util.ColorizeName((p and p.name) or pKey, p and p.class)
            if friendInfo then
                heading = heading .. " " .. Actions.FormatFriendTag(friendInfo)
            end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(heading, 1, 1, 1)
            if friendInfo and friendInfo.note then
                GameTooltip:AddLine("Note: " .. friendInfo.note, 0.92, 0.86, 0.72, true)
            end
            if p then
                GameTooltip:AddLine(Util.FormatPlayerSubtitle(p), 0.88, 0.84, 0.72)
                GameTooltip:AddDoubleLine("All-Time:", tostring(p.total or 0) .. " msgs", 0.72, 0.76, 0.82, 1, 1, 1)
            end
            GameTooltip:AddLine("Click: Open DM  ·  Shift-click: Profile  ·  Right-click: Options", 0.45, 0.82, 0.65)
            GameTooltip:Show()
        end,
        onPlayerClick = function(self, pKey, button)
            if button == "RightButton" then
                openMessageContextMenu(self)
                return
            end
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
                else
                    ChatWindow.OpenDM(pKey)
                end
            end
        end,
    })
    row:SetScript("OnClick", function(self, button)
        if self._lastLinkClick and (GetTime() - self._lastLinkClick) < 0.1 then
            return
        end
        if button == "LeftButton" and self.isFilteredSummary then
            if state.activeThreadId then
                state.showFilteredInThread[state.activeThreadId] = true
                ChatUI.RenderActiveConversation()
            end
            return
        end
        if button == "RightButton" and (self.senderKey or self.isBNet or self.rawText) then
            openMessageContextMenu(self)
        end
    end)

    state.msgPool[index] = row
    return row
end

---Applies display-only content filtering ("collapse" | "dim" | "hide") to rendered lines
---without touching stored messages or Analytics.
---@param lines YapperRenderedLine[]
---@param mode? "collapse"|"dim"|"hide"
---@param revealFiltered? boolean
---@return YapperRenderedLine[] outLines, integer filteredCount
function ChatUI.ApplyContentFilter(lines, mode, revealFiltered)
    local total = #lines
    if total == 0 then
        return lines, 0
    end
    local filteredCount = 0
    for i = 1, total do
        if lines[i].filteredBy then
            filteredCount = filteredCount + (lines[i].repeatCount or 1)
        end
    end
    if filteredCount == 0 then
        return lines, 0
    end

    local effectiveMode = (mode == "dim" or mode == "hide" or mode == "collapse") and mode or "collapse"
    ---@type YapperRenderedLine[]
    local out = {}

    if revealFiltered then
        for i = 1, total do
            local entry = lines[i]
            if entry.filteredBy then
                local copy = {}
                for k, v in pairs(entry) do
                    copy[k] = v
                end
                copy.line = entry.line .. " |cff7c8492[filtered: " .. entry.filteredBy .. "]|r"
                table.insert(out, copy)
            else
                table.insert(out, entry)
            end
        end
        return out, filteredCount
    end

    if effectiveMode == "dim" then
        for i = 1, total do
            local entry = lines[i]
            if entry.filteredBy then
                local copy = {}
                for k, v in pairs(entry) do
                    copy[k] = v
                end
                local decolored = Util.StripColorFormatting(entry.line)
                copy.line = "|cff6e7480" .. decolored .. " [filtered: " .. entry.filteredBy .. "]|r"
                copy.isMatch = false
                table.insert(out, copy)
            else
                table.insert(out, entry)
            end
        end
        return out, filteredCount
    end

    if effectiveMode == "hide" then
        for i = 1, total do
            if not lines[i].filteredBy then
                table.insert(out, lines[i])
            end
        end
        return out, filteredCount
    end

    -- Default: "collapse" consecutive filtered messages into one compact clickable summary row
    local i = 1
    while i <= total do
        local entry = lines[i]
        if not entry.filteredBy then
            table.insert(out, entry)
            i = i + 1
        else
            local runCount = 0
            local keywords = {}
            local seenKw = {}
            local prevTs = nil
            local runShard = nil
            while i <= total and lines[i].filteredBy do
                local cur = lines[i]
                local curTs = cur.timestamp
                if prevTs and curTs and Store.FindSessionBreak and Store.FindSessionBreak(prevTs, curTs) then
                    break
                end
                if cur.shard and runShard and cur.shard ~= runShard then
                    break
                end
                local kw = cur.filteredBy
                runCount = runCount + (cur.repeatCount or 1)
                if curTs then
                    prevTs = curTs
                end
                if cur.shard then
                    runShard = cur.shard
                end
                local kwLower = kw:lower()
                if not seenKw[kwLower] and #keywords < 3 then
                    seenKw[kwLower] = true
                    table.insert(keywords, kw)
                end
                i = i + 1
            end
            local noun = (runCount == 1) and "filtered message" or "filtered messages"
            local kwLabel = (#keywords > 0) and (" (" .. table.concat(keywords, ", ") .. ")") or ""
            table.insert(out, {
                line = string.format("|cff7c8492— %d %s%s · Click to show —|r", runCount, noun, kwLabel),
                isMatch = false,
                isFilteredSummary = true,
                timestamp = prevTs,
                shard = runShard,
            })
        end
    end
    return out, filteredCount
end

---@param lines YapperRenderedLine[]
---@param includeCurrentFooter? boolean
---@param liveShard? string
---@return YapperRenderedLine[]
function ChatUI.BuildDisplayLines(lines, includeCurrentFooter, liveShard)
    local totalCount = #lines
    if totalCount == 0 then
        return {}
    end

    local startIdx = math.max(1, totalCount - MAX_RENDERED_MESSAGES + 1)

    -- Insert horizontal session and shard-transition dividers
    ---@type YapperRenderedLine[]
    local displayLines = {}
    local prevTs = nil
    local prevShard = nil
    for i = startIdx, totalCount do
        local entry = lines[i]
        local curTs = entry.timestamp
        if prevTs and curTs then
            local breakTs = Store.FindSessionBreak(prevTs, curTs)
            if breakTs then
                table.insert(displayLines, {
                    line = "New Session · " .. Util.FormatMessageTimestamp(breakTs),
                    isMatch = false,
                    isSessionBreak = true,
                    dividerTone = "session",
                })
            end
        end
        if entry.shard and entry.shard ~= prevShard and (prevShard ~= nil or prevTs ~= nil) then
            local shardLabel = Util.FormatShardLabel(entry.shard)
            if shardLabel then
                local suffix = curTs and (" · " .. Util.FormatMessageTimestamp(curTs)) or ""
                table.insert(displayLines, {
                    line = "Joined " .. shardLabel .. suffix,
                    isMatch = false,
                    isSessionBreak = true,
                    dividerTone = "shard",
                })
            end
        end
        table.insert(displayLines, entry)
        if curTs then
            prevTs = curTs
        end
        if entry.shard then
            prevShard = entry.shard
        end
    end

    if includeCurrentFooter and prevTs then
        local sessions = Store.GetSessionStarts()
        local latestSession = sessions[#sessions]
        if latestSession and prevTs < latestSession then
            table.insert(displayLines, {
                line = "New Session · " .. Util.FormatMessageTimestamp(latestSession),
                isMatch = false,
                isSessionBreak = true,
                dividerTone = "session",
            })
        end
    end

    if liveShard and liveShard ~= "" and liveShard ~= prevShard then
        local liveShardLabel = Util.FormatShardLabel(liveShard)
        if liveShardLabel then
            table.insert(displayLines, {
                line = "Joined " .. liveShardLabel,
                isMatch = false,
                isSessionBreak = true,
                dividerTone = "shard",
            })
        end
    end

    return displayLines
end

---@param lines YapperRenderedLine[]
---@param emptyMessage string
---@param includeCurrentFooter? boolean
---@param liveShard? string
local function renderMessageLines(lines, emptyMessage, includeCurrentFooter, liveShard)
    local totalCount = #lines
    local contentWidth = math.max(180, (ui.msgScroll:GetWidth() or 340) - 4)
    ui.msgChild:SetWidth(contentWidth)

    if totalCount == 0 then
        ui.msgEmpty:SetText(emptyMessage)
        ui.msgEmpty:Show()
        for i = 1, #state.msgPool do
            state.msgPool[i]:Hide()
        end
        state.msgDisplayCount = 0
        state.lastMsgContentWidth = contentWidth
        state.msgContentHeight = 1
        ui.msgChild:SetHeight(1)
        ui.msgScroll:SetVerticalScroll(0)
        ui.updateMsgScroll(1)
        return
    end

    ui.msgEmpty:Hide()
    local displayLines = ChatUI.BuildDisplayLines(lines, includeCurrentFooter, liveShard)

    local displayCount = #displayLines
    local yOffset = 2
    local poolIdx = 0
    local fontSize = Store.GetChatFontSize()

    for i = 1, displayCount do
        poolIdx = poolIdx + 1
        local entry = displayLines[i]
        local nextEntry = displayLines[i + 1]
        local row = getOrCreateMsgRow(poolIdx)

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", ui.msgChild, "TOPLEFT", 0, -yOffset)
        row:SetWidth(contentWidth)

        if entry.isSessionBreak then
            row:EnableMouse(false)
            row.isSessionBreak = true
            row.isFilteredSummary = nil
            row.senderKey = nil
            row.senderName = nil
            row.rawText = nil
            row.isBNet = nil
            row.bnetKey = nil
            row.msgRef = nil
            row.text:Hide()
            row.highlight:Hide()
            row.hoverBg:Hide()
            row.divider:Hide()
            if entry.dividerTone == "shard" then
                row.sessionLabel:SetTextColor(0.56, 0.84, 0.94)
                row.sessionLeftLine:SetColorTexture(0.36, 0.68, 0.78, 0.55)
                row.sessionRightLine:SetColorTexture(0.36, 0.68, 0.78, 0.55)
            else
                row.sessionLabel:SetTextColor(0.82, 0.71, 0.45)
                row.sessionLeftLine:SetColorTexture(0.70, 0.56, 0.28, 0.55)
                row.sessionRightLine:SetColorTexture(0.70, 0.56, 0.28, 0.55)
            end
            row.sessionLabel:SetText(entry.line)
            row.sessionLabel:Show()
            row.sessionLeftLine:Show()
            row.sessionRightLine:Show()

            local breakHeight = 22
            row:SetHeight(breakHeight)
            row:Show()
            yOffset = yOffset + breakHeight
        else
            row:EnableMouse(true)
            row.isSessionBreak = nil
            row.isFilteredSummary = entry.isFilteredSummary and true or nil
            row.sessionLabel:Hide()
            row.sessionLeftLine:Hide()
            row.sessionRightLine:Hide()
            row.text:Show()
            Widgets.SetFontSize(row.text, fontSize)
            row.text:SetWidth(contentWidth - 8)
            row.text:SetText(entry.line)
            row.highlight:SetShown(entry.isMatch)
            row.senderKey = entry.senderKey
            row.senderName = entry.senderName
            row.rawText = entry.rawText
            row.isBNet = entry.isBNet
            row.bnetKey = entry.bnetKey
            row.msgRef = entry.msgRef

            local textHeight = row.text:GetStringHeight()
            if not textHeight or textHeight < fontSize then
                textHeight = fontSize + 2
            end
            local rowHeight = math.ceil(textHeight) + 8
            row:SetHeight(rowHeight)
            row.divider:SetShown(i < displayCount and not (nextEntry and nextEntry.isSessionBreak))
            row:Show()

            yOffset = yOffset + rowHeight
        end
    end

    for i = poolIdx + 1, #state.msgPool do
        state.msgPool[i].isSessionBreak = nil
        state.msgPool[i].isFilteredSummary = nil
        state.msgPool[i].senderKey = nil
        state.msgPool[i].senderName = nil
        state.msgPool[i].rawText = nil
        state.msgPool[i].isBNet = nil
        state.msgPool[i].bnetKey = nil
        state.msgPool[i].msgRef = nil
        state.msgPool[i]:Hide()
    end

    state.msgDisplayCount = poolIdx
    state.lastMsgContentWidth = contentWidth
    state.msgContentHeight = math.max(1, yOffset + 2)
    ui.msgChild:SetHeight(state.msgContentHeight)
    local maxScroll = math.max(0, state.msgContentHeight - (ui.msgScroll:GetHeight() or 1))
    if state.pinnedToBottom then
        ui.msgScroll:SetVerticalScroll(maxScroll)
    elseif (ui.msgScroll:GetVerticalScroll() or 0) > maxScroll then
        ui.msgScroll:SetVerticalScroll(maxScroll)
    end
    ui.updateMsgScroll(state.msgContentHeight)
end

function ChatUI.ReflowMessages()
    if not ui.msgScroll or not ui.msgChild or not ui.updateMsgScroll then
        return
    end
    if ui.msgWrap and not ui.msgWrap:IsShown() then
        return
    end

    local contentWidth = math.max(180, (ui.msgScroll:GetWidth() or 340) - 4)
    local prevWidth = state.lastMsgContentWidth or 0
    local displayCount = state.msgDisplayCount or 0

    if displayCount == 0 or math.abs(contentWidth - prevWidth) < 1 then
        if displayCount == 0 then
            state.lastMsgContentWidth = contentWidth
            ui.msgChild:SetWidth(contentWidth)
        end
        local contentHeight = state.msgContentHeight or 1
        local maxScroll = math.max(0, contentHeight - (ui.msgScroll:GetHeight() or 1))
        if state.pinnedToBottom then
            ui.msgScroll:SetVerticalScroll(maxScroll)
        elseif (ui.msgScroll:GetVerticalScroll() or 0) > maxScroll then
            ui.msgScroll:SetVerticalScroll(maxScroll)
        end
        ui.updateMsgScroll(contentHeight)
        return
    end

    state.lastMsgContentWidth = contentWidth
    ui.msgChild:SetWidth(contentWidth)

    local yOffset = 2
    local fontSize = Store.GetChatFontSize()
    for i = 1, displayCount do
        local row = state.msgPool[i]
        if row then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", ui.msgChild, "TOPLEFT", 0, -yOffset)
            row:SetWidth(contentWidth)
            if row.isSessionBreak then
                yOffset = yOffset + 22
            else
                row.text:SetWidth(contentWidth - 8)
                local textHeight = row.text:GetStringHeight()
                if not textHeight or textHeight < fontSize then
                    textHeight = fontSize + 2
                end
                local rowHeight = math.ceil(textHeight) + 8
                row:SetHeight(rowHeight)
                yOffset = yOffset + rowHeight
            end
        end
    end

    state.msgContentHeight = math.max(1, yOffset + 2)
    ui.msgChild:SetHeight(state.msgContentHeight)
    local maxScroll = math.max(0, state.msgContentHeight - (ui.msgScroll:GetHeight() or 1))
    if state.pinnedToBottom then
        ui.msgScroll:SetVerticalScroll(maxScroll)
    elseif (ui.msgScroll:GetVerticalScroll() or 0) > maxScroll then
        ui.msgScroll:SetVerticalScroll(maxScroll)
    end
    ui.updateMsgScroll(state.msgContentHeight)
end

---@param subText? string
local function setThreadHeaderSub(subText)
    local hasSub = (type(subText) == "string" and subText ~= "")
    if ui.threadHeader then
        ui.threadHeader:SetHeight(hasSub and ChatUI.HEADER_HEIGHT or ChatUI.COMPACT_HEADER_HEIGHT)
    end
    if ui.threadSubWrap then
        ui.threadSubWrap:SetShown(hasSub)
    end
    if ui.threadSub then
        ui.threadSub:SetText(hasSub and subText or "")
    end
    if ui.threadTitle and ui.threadHeader then
        local rightAnchor = ui._threadTitleRightAnchor or ui.threadSearchBox
        local rightRelTop = ui._threadTitleRightRelTop or "TOPLEFT"
        local rightRelMid = (rightRelTop == "TOPRIGHT") and "RIGHT" or "LEFT"
        ui.threadTitle:ClearAllPoints()
        if hasSub then
            ui.threadTitle:SetPoint("TOPLEFT", ui.threadHeader, "TOPLEFT", 8, -6)
            ui.threadTitle:SetPoint("TOPRIGHT", rightAnchor, rightRelTop, -8, -6)
        else
            ui.threadTitle:SetPoint("LEFT", ui.threadHeader, "LEFT", 8, 0)
            ui.threadTitle:SetPoint("RIGHT", rightAnchor, rightRelMid, -8, 0)
        end
    end
end

local SYSTEM_SKILL_COLOR = "7aa2ff"
local SYSTEM_EMOTE_COLOR = "ff8040"

---@param entry YapperSystemMessage
---@param includeChannelTag boolean
---@param searchQuery string
---@return YapperRenderedLine
local function formatSystemLine(entry, includeChannelTag, searchQuery)
    local tsPrefix = Util.FormatChatTimestampPrefix(entry.t)
    local tag = ""
    if includeChannelTag then
        local chColor = Util.GetChannelColor("System")
        tag = "|cff" .. chColor .. "[System]|r "
    end

    local rawBody = tostring(entry.m or "")
    local linkified = Util.FormatChatText(rawBody)
    local posQuery = Util.ParseSearchQuery(searchQuery)
    local msgText, isMatch = Util.HighlightText(linkified, posQuery, "ffd84d")

    local line
    if entry.kind == "skill" then
        line = string.format("%s%s|cff%s%s|r", tsPrefix, tag, SYSTEM_SKILL_COLOR, msgText)
    elseif entry.kind == "level" then
        line = string.format("%s%s|cffffd100%s|r", tsPrefix, tag, msgText)
    elseif entry.kind == "rep" then
        line = string.format("%s%s|cff80a8ff%s|r", tsPrefix, tag, msgText)
    elseif entry.kind == "loot" then
        line = string.format("%s%s|cff40ff60%s|r", tsPrefix, tag, msgText)
    elseif entry.kind == "money" then
        line = string.format("%s%s|cffffd100%s|r", tsPrefix, tag, msgText)
    elseif entry.kind == "system" then
        line = string.format("%s%s|cfffff569%s|r", tsPrefix, tag, msgText)
    elseif entry.kind == "addon" then
        line = string.format("%s%s|cffd6dce6%s|r", tsPrefix, tag, msgText)
    elseif entry.kind == "boss" then
        line = string.format("%s%s|cffff9900[Boss]|r %s", tsPrefix, tag, msgText)
    elseif entry.kind == "bg" then
        line = string.format("%s%s|cff7ec8e3[BG]|r %s", tsPrefix, tag, msgText)
    elseif entry.kind == "npc" then
        line = string.format("%s%s|cfffff299%s|r", tsPrefix, tag, msgText)
    elseif entry.kind == "emote" and entry.senderKey and entry.senderKey ~= "" then
        local p = Store.GetPlayer(entry.senderKey)
        local displayName = entry.senderName or (p and p.name) or entry.senderKey
        local classFile = entry.senderClass or (p and p.class) or nil
        local coloredSender = Util.ColorizeName(displayName, classFile)
        local isSelf = Util.IsSelfPlayer(entry.senderKey, p)
        local senderDisplay = isSelf
            and coloredSender
            or string.format("|Hyapperplayer:%s|h%s|h", entry.senderKey, coloredSender)
        line = string.format("%s%s%s |cff%s%s|r", tsPrefix, tag, senderDisplay, SYSTEM_EMOTE_COLOR, msgText)
    else
        line = string.format("%s%s|cff%s%s|r", tsPrefix, tag, SYSTEM_EMOTE_COLOR, msgText)
    end

    return {
        line = line,
        isMatch = isMatch,
        timestamp = entry.t,
        senderKey = entry.senderKey,
        senderName = entry.senderName,
        rawText = rawBody,
    }
end

function ChatUI.RenderActiveConversation()
    local kind, val = ChatUI.ParseThreadId(state.activeThreadId)
    local needle = Util.Trim(state.threadSearchQuery):lower()

    if kind == "party" and not Store.GetPartyById(val) then
        state.activeThreadId = "all"
        kind, val = "all", ""
    end

    local isDM = (kind == "dm")
    local isParty = (kind == "party")
    local activeParty = isParty and Store.GetPartyById(val) or nil
    local isLiveParty = (activeParty and activeParty.active) and true or false
    local canManageParty = isLiveParty and Actions.CanManageGroup and Actions.CanManageGroup() or false
    local showPartyVoice = isLiveParty and Actions.IsVoiceAvailable and Actions.IsVoiceAvailable() or false
    local inPartyVoice = showPartyVoice and Actions.IsInPartyVoice and Actions.IsInPartyVoice() or false
    local voicePending = showPartyVoice and (not inPartyVoice) and Actions.IsVoiceJoinPending and Actions.IsVoiceJoinPending() or false
    local voiceMuted = inPartyVoice and Actions.IsVoiceMuted and Actions.IsVoiceMuted() or false
    local voiceDeaf = inPartyVoice and Actions.IsVoiceDeafened and Actions.IsVoiceDeafened() or false

    ui.dmProfileBtn:SetShown(isDM)
    ui.dmWhoBtn:SetShown(isDM)
    if ui.partyLeaveBtn then
        ui.partyLeaveBtn:SetShown(isLiveParty)
        if ui.partyLeaveBtn._label then
            ui.partyLeaveBtn._label:SetText(state.confirmPartyLeave and "|cffff5555Sure?|r" or "Leave")
        end
    end
    if ui.partyVoiceBtn then
        ui.partyVoiceBtn:SetShown(showPartyVoice)
        if ui.partyVoiceBtn._label then
            if inPartyVoice then
                ui.partyVoiceBtn._label:SetText("|cff40ff40Voice|r")
            elseif voicePending then
                ui.partyVoiceBtn._label:SetText("|cffffd100...|r")
            else
                ui.partyVoiceBtn._label:SetText("Voice")
            end
        end
    end
    if ui.partyVoiceMuteBtn then
        ui.partyVoiceMuteBtn:SetShown(inPartyVoice)
        if ui.partyVoiceMuteBtn._label then
            ui.partyVoiceMuteBtn._label:SetText(voiceMuted and "|cffff5555Muted|r" or "Mute")
        end
    end
    if ui.partyVoiceDeafBtn then
        ui.partyVoiceDeafBtn:SetShown(inPartyVoice)
        if ui.partyVoiceDeafBtn._label then
            ui.partyVoiceDeafBtn._label:SetText(voiceDeaf and "|cffff5555Deaf|r" or "Deaf")
        end
    end
    ui.threadSearchBox:SetShown((not isDM) and (not isParty))
    if ui.filteredToggleBtn then
        ui.filteredToggleBtn:Hide()
    end
    if ui.guildRosterBtn then
        ui.guildRosterBtn:Hide()
    end

    if ui.partyTabBar then
        ui.partyTabBar:SetShown(isParty)
        if isParty and activeParty then
            local subTab = state.partySubTab or "chat"
            local isChatSub = (subTab == "chat")
            local isRosterSub = (subTab == "roster")
            local isLootSub = (subTab == "loot")
            local isStatsSub = (subTab == "stats")

            local activeMembers = 0
            for _, m in pairs(activeParty.members or {}) do
                if not (activeParty.active and m.left) then
                    activeMembers = activeMembers + 1
                end
            end
            local filters = ChatUI.PARTY_LOOT_FILTERS or {}
            local filter = filters[state.partyLootFilterIndex] or filters[1]
            local lootCount = (filter and Store.GetPartyLoot) and #Store.GetPartyLoot(activeParty.id, filter.minQ) or 0

            Widgets.SetTabActive(ui.partyChatTab, isChatSub, "Chat")
            Widgets.SetTabActive(ui.partyRosterTab, isRosterSub, activeMembers > 0 and ("Roster (" .. activeMembers .. ")") or "Roster")
            Widgets.SetTabActive(ui.partyLootTab, isLootSub, lootCount > 0 and ("Loot (" .. lootCount .. ")") or "Loot")
            Widgets.SetTabActive(ui.partyStatsTab, isStatsSub, "Stats")

            if ui.partyLootFilterBtn then
                ui.partyLootFilterBtn:SetShown(isLootSub)
                if filter and ui.partyLootFilterBtn._label then
                    ui.partyLootFilterBtn._label:SetText("|cff" .. filter.hex .. filter.label .. "|r")
                end
            end
            if ui.partyStatsMetricBtn then
                ui.partyStatsMetricBtn:SetShown(isStatsSub)
                if isStatsSub and Actions.GetPartyStatMetric and ui.partyStatsMetricBtn._label then
                    local metric = Actions.GetPartyStatMetric(state.partyStatsMetricKey)
                    ui.partyStatsMetricBtn._label:SetText("|cff" .. metric.hex .. metric.label .. "|r")
                end
            end
            if ui.partyReadyBtn then
                ui.partyReadyBtn:SetShown((not isLootSub) and (not isStatsSub) and canManageParty)
            end
            if ui.partyPullBtn then
                ui.partyPullBtn:SetShown((not isLootSub) and (not isStatsSub) and canManageParty)
            end
            if ui.partyQuestsBtn then
                local showQuests = (not isLootSub) and (not isStatsSub) and isLiveParty
                ui.partyQuestsBtn:SetShown(showQuests)
                if showQuests then
                    ui.partyQuestsBtn:ClearAllPoints()
                    if canManageParty and ui.partyReadyBtn then
                        ui.partyQuestsBtn:SetPoint("RIGHT", ui.partyReadyBtn, "LEFT", -4, 0)
                    else
                        ui.partyQuestsBtn:SetPoint("RIGHT", ui.partyTabBar, "RIGHT", 0, 0)
                    end
                end
            end
        end
    end

    if ChatUI.UpdateConversationPaneLayout then
        ChatUI.UpdateConversationPaneLayout()
    end

    if ui.msgWrap then
        ui.msgWrap:SetShown((not isParty) or (state.partySubTab == "chat"))
    end
    if ui.partyRosterPane then
        ui.partyRosterPane:SetShown(isParty and (state.partySubTab == "roster"))
    end
    if ui.partyLootPane then
        ui.partyLootPane:SetShown(isParty and (state.partySubTab == "loot"))
    end
    if ui.partyStatsPane then
        ui.partyStatsPane:SetShown(isParty and (state.partySubTab == "stats"))
    end

    if ui.threadTitle then
        local rightAnchor = ui.threadSearchBox
        local rightRelPoint = "TOPLEFT"
        if isDM then
            rightAnchor = ui.dmWhoBtn
        elseif isParty then
            if inPartyVoice and ui.partyVoiceDeafBtn then
                rightAnchor = ui.partyVoiceDeafBtn
            elseif showPartyVoice and ui.partyVoiceBtn then
                rightAnchor = ui.partyVoiceBtn
            elseif isLiveParty and ui.partyLeaveBtn then
                rightAnchor = ui.partyLeaveBtn
            else
                rightAnchor = ui.threadHeader
                rightRelPoint = "TOPRIGHT"
            end
        end
        ui._threadTitleRightAnchor = rightAnchor
        ui._threadTitleRightRelTop = rightRelPoint
        ui.threadTitle:ClearAllPoints()
        ui.threadTitle:SetPoint("TOPLEFT", ui.threadHeader, "TOPLEFT", 8, -6)
        ui.threadTitle:SetPoint("TOPRIGHT", rightAnchor, rightRelPoint, -8, -6)
    end

    ---@type YapperRenderedLine[]
    local rendered = {}

    if kind == "party" then
        local party = Store.GetPartyById(val)
        if not party then
            return
        end
        local groupType = party.isRaid and "Raid" or "Party"
        if party.active then
            local lootBadge = Actions.FormatLootWarningBadge and Actions.FormatLootWarningBadge() or nil
            local lootSuffix = lootBadge and ("  " .. lootBadge) or ""
            ui.threadTitle:SetText(string.format("|cff40ff40[LIVE]|r %s  ·  |cffffd100%s|r%s", groupType, party.title or groupType, lootSuffix))
            local canRaidWarn = (party.isRaid and Actions.CanSendRaidWarning()) and true or false
            if not canRaidWarn then
                state.groupSendMode = "GROUP"
            end
            local isRaidWarn = canRaidWarn and state.groupSendMode == "RAID_WARNING"
            ChatUI.ConfigureComposeBar(
                "input",
                isRaidWarn and "Raid Warning (Enter to send)..." or ("Message " .. groupType .. " (Enter to send)..."),
                canRaidWarn,
                isRaidWarn and "RW" or groupType,
                isRaidWarn and ns.CHANNEL_COLORS.RaidWarning or ns.CHANNEL_COLORS[groupType]
            )
        else
            local ts = ChatUI.FormatPartyTimestamp(party.endedAt or party.startedAt)
            ui.threadTitle:SetText(string.format("|cff9aa4b4Archived %s|r  ·  |cfff2e6cc%s|r  |cff7c8798(%s)|r", groupType, party.title or groupType, ts))
            ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, "Archived party — click a member above to start a whisper")
        end

        local members = Store.GetSortedPartyMembers(party, false)
        if #members > 0 then
            local parts = {}
            for i = 1, math.min(#members, 12) do
                local m = members[i]
                local mp = Store.GetPlayer(m.key)
                local firstName = (type(m.name) == "string" and m.name:match("^%S+")) or m.name
                local colored = Util.ColorizeName(firstName, m.class)
                local mGuid = m.guid or (mp and mp.guid)
                local vs = (party.active and Actions.GetMemberVoiceState) and Actions.GetMemberVoiceState(mGuid) or nil
                local voicePip = (vs and vs.isSpeaking) and "|cff40ff40[SPK]|r " or ""
                if Util.IsSelfPlayer(m.key, mp) then
                    parts[i] = voicePip .. colored .. " |cff7c8798(You)|r"
                else
                    local friendInfo = Actions.GetFriendInfo(m.key, mp)
                    local fPip = Actions.FormatFriendPip(friendInfo)
                    local isOffline = party.active and ((m.offline == true) or (friendInfo and friendInfo.online == false))
                    if isOffline then
                        parts[i] = fPip .. string.format("|Hyapperdm:%s|h|cff7c8798%s (Offline)|r|h", m.key, firstName)
                    else
                        parts[i] = voicePip .. fPip .. string.format("|Hyapperdm:%s|h%s|h", m.key, colored)
                    end
                end
            end
            local tail = (#members > 12) and (" |cff7c8798+" .. (#members - 12) .. " more|r") or ""
            setThreadHeaderSub("|cff8c96a6Members:|r " .. table.concat(parts, " |cff5e6775·|r ") .. tail)
        else
            setThreadHeaderSub("|cff8c96a6No party members recorded yet|r")
        end

        if state.partySubTab == "roster" then
            if ChatUI.RenderPartyRoster then
                ChatUI.RenderPartyRoster(party)
            end
            return
        elseif state.partySubTab == "loot" then
            if ChatUI.RenderPartyLoot then
                ChatUI.RenderPartyLoot(party)
            end
            return
        elseif state.partySubTab == "stats" then
            if ChatUI.RenderPartyStats then
                ChatUI.RenderPartyStats(party)
            end
            return
        end

        local msgs = party.messages or {}
        local startIdx = (needle == "") and math.max(1, #msgs - MAX_RENDERED_MESSAGES + 1) or 1
        for i = startIdx, #msgs do
            local m = msgs[i]
            local body = tostring(m.m or "")
            local matchesSearch = (needle == "")
                or body:lower():find(needle, 1, true)
                or (m.senderName or ""):lower():find(needle, 1, true)
            if matchesSearch then
                local tsPrefix = Util.FormatChatTimestampPrefix(m.t)
                local sp = Store.GetPlayer(m.senderKey)
                local coloredSender = Util.ColorizeName(m.senderName or m.senderKey, m.senderClass)
                local isSelf = Util.IsSelfPlayer(m.senderKey, sp)
                local fPip = (not isSelf) and Actions.FormatFriendPip(Actions.GetFriendInfo(m.senderKey, sp)) or ""
                local senderLink = isSelf
                    and coloredSender
                    or (fPip .. string.format("|Hyapperplayer:%s|h%s|h", m.senderKey, coloredSender))
                local linkified = Util.FormatChatText(body)
                local msgText, isHighlight
                if state.threadSearchQuery ~= "" then
                    msgText, isHighlight = Util.HighlightText(linkified, state.threadSearchQuery, "ffd84d")
                elseif not isSelf and m.senderKey ~= "" and Store.GetActiveAlertKeywords and Util.HighlightAlertKeywords then
                    local keywords, selfName = Store.GetActiveAlertKeywords()
                    msgText, isHighlight = Util.HighlightAlertKeywords(linkified, keywords, selfName, "ffaa33")
                else
                    msgText, isHighlight = linkified, false
                end
                local tag = Util.FormatGroupChatTag(m.chatType)
                local line
                local rowSenderKey = m.senderKey
                if rowSenderKey == "" then
                    rowSenderKey = nil
                    line = string.format("%s%s%s", tsPrefix, tag, msgText)
                else
                    line = string.format("%s%s%s: %s", tsPrefix, tag, senderLink, msgText)
                end
                table.insert(rendered, {
                    line = line,
                    isMatch = isHighlight,
                    timestamp = m.t,
                    senderKey = rowSenderKey,
                    senderName = m.senderName or m.senderKey,
                    rawText = body,
                    msgRef = m,
                })
            end
        end

        local emptyMsg = party.active
            and "No messages in this party yet.\nType below to chat with your group!"
            or "No messages match your filter in this archived party."
        renderMessageLines(rendered, emptyMsg, party.active and true or false)
        return
    end

    if kind == "dm" then
        local partner = Store.GetPlayer(val)
        local _, fallbackName = Util.NormalizePlayer(val)
        local partnerName = (partner and partner.name) or fallbackName
        local presence = Actions.GetPlayerPresence(val, partner)
        local friendInfo = presence.friendInfo or Actions.GetFriendInfo(val, partner)
        local isOffline = (presence.status == "offline")

        local dmTitle = Util.ColorizeName(partnerName, partner and partner.class or nil)
        if friendInfo then
            dmTitle = dmTitle .. " " .. Actions.FormatFriendTag(friendInfo)
        end
        if isOffline then
            dmTitle = dmTitle .. " |cff8c96a6(Offline)|r"
        end
        ui.threadTitle:SetText(dmTitle)

        if partner then
            local sub = Util.FormatPlayerSubtitle(partner)
            if partner.guild and partner.guild ~= "" then
                sub = sub .. "  |cff6fd68a<" .. partner.guild .. ">|r"
            end
            if partner.lastArea and partner.lastArea ~= "" then
                sub = sub .. "  |cff8c96a6· " .. partner.lastArea .. "|r"
            end
            if isOffline and presence.bnetOnline then
                local bnLabel = (presence.bnetCharacter and presence.bnetCharacter ~= "")
                    and ("Playing " .. presence.bnetCharacter)
                    or "Online on Battle.net"
                sub = sub .. "  |cff52c8ff· " .. bnLabel .. "|r"
            end
            setThreadHeaderSub(sub)
        else
            setThreadHeaderSub("|cff8c96a6Direct Message (Whisper)|r")
        end
        if ui.dmWhoBtn and ui.dmWhoBtn._label then
            ui.dmWhoBtn._label:SetText(Actions.IsWhoPending() and "..." or "/who")
        end
        Widgets.SetActionButtonEnabled(ui.dmWhoBtn, (not isOffline) or (not presence.isLive))

        if isOffline then
            local offlineMsg = partnerName .. " is currently offline"
            if presence.bnetOnline then
                offlineMsg = partnerName .. " is offline (" .. ((presence.bnetCharacter and presence.bnetCharacter ~= "") and ("playing " .. presence.bnetCharacter) or "online on Battle.net") .. ")"
            end
            ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, offlineMsg)
        else
            ChatUI.ConfigureComposeBar("input", "Whisper " .. partnerName .. " (Enter to send)...", false)
        end

        local dmMsgs = Store.GetDMConversation(val)
        local dmStart = math.max(1, #dmMsgs - MAX_RENDERED_MESSAGES + 1)
        for i = dmStart, #dmMsgs do
            local m = dmMsgs[i]
            local tsPrefix = Util.FormatChatTimestampPrefix(m.t)
            local linkified = Util.FormatChatText(m.m)
            local senderDisplay = m.isOutgoing
                and "|cffffb3ffYou|r"
                or string.format("|Hyapperplayer:%s|h%s|h", m.senderKey, Util.ColorizeName(m.senderName, m.senderClass))
            local line
            if m.statusKind == "AFK" or m.statusKind == "DND" then
                line = string.format("%s|cff9a9aa6<%s>|r %s: |cff9a9aa6%s|r", tsPrefix, m.statusKind, senderDisplay, linkified)
            else
                line = string.format("%s%s: %s", tsPrefix, senderDisplay, linkified)
            end
            table.insert(rendered, {
                line = line,
                isMatch = false,
                timestamp = m.t,
                senderKey = m.senderKey,
                senderName = m.isOutgoing and "You" or m.senderName,
                rawText = m.m,
                msgRef = m.msg,
            })
        end

        renderMessageLines(rendered, "No whispers with " .. partnerName .. " yet.\nType below to start a private conversation.", true)
        return
    end

    if kind == "bnet" then
        local thread = Store.GetBNetThread(val)
        local bnInfo = Actions.GetBNetFriendInfo(val, thread and thread.lastAccountID or nil)
        local displayName = (bnInfo and bnInfo.displayName) or (thread and thread.name) or val
        local battleTag = (bnInfo and bnInfo.battleTag) or (thread and thread.battleTag) or nil

        local bnTitle = Actions.GetBNetIconMarkup(14) .. " |cff52c8ff" .. displayName .. "|r"
        if bnInfo and not bnInfo.isOnline then
            bnTitle = bnTitle .. " |cff8c96a6(Offline)|r"
        end
        ui.threadTitle:SetText(bnTitle)

        local subParts = {}
        if battleTag then
            table.insert(subParts, "|cff7ec8f2" .. battleTag .. "|r")
        end
        if bnInfo then
            if bnInfo.isOnline then
                if bnInfo.characterName and bnInfo.characterName ~= "" then
                    local charStr = Util.ColorizeName(bnInfo.characterName, bnInfo.classFilename)
                    if bnInfo.areaName and bnInfo.areaName ~= "" then
                        charStr = charStr .. " |cff8c96a6(" .. bnInfo.areaName .. ")|r"
                    end
                    table.insert(subParts, charStr)
                elseif bnInfo.richPresence and bnInfo.richPresence ~= "" then
                    table.insert(subParts, "|cff8c96a6" .. bnInfo.richPresence .. "|r")
                else
                    table.insert(subParts, "|cff55e68aOnline|r")
                end
            else
                table.insert(subParts, "|cff8c96a6Offline|r")
            end
            if bnInfo.note and bnInfo.note ~= "" then
                table.insert(subParts, "|cffd8ccb4" .. bnInfo.note .. "|r")
            end
        else
            table.insert(subParts, "|cff8c96a6Battle.net Whisper|r")
        end
        setThreadHeaderSub(table.concat(subParts, "  |cff5e6775·|r "))

        if bnInfo and not bnInfo.isOnline then
            ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, displayName .. " is currently offline on Battle.net")
        else
            ChatUI.ConfigureComposeBar("input", "Battle.net whisper " .. displayName .. " (Enter to send)...", false)
        end

        local bnMsgs = Store.GetBNetConversation(val)
        local bnStartIdx = (needle == "") and math.max(1, #bnMsgs - MAX_RENDERED_MESSAGES + 1) or 1
        for i = bnStartIdx, #bnMsgs do
            local m = bnMsgs[i]
            local body = tostring(m.m or "")
            local matchesSearch = (needle == "") or body:lower():find(needle, 1, true)
            if matchesSearch then
                local tsPrefix = Util.FormatChatTimestampPrefix(m.t)
                local linkified = Util.FormatChatText(body)
                local msgText, isHighlight = Util.HighlightText(linkified, state.threadSearchQuery, "ffd84d")
                local senderDisplay = m.isOutgoing
                    and "|cff82d8ffYou|r"
                    or ("|cff52c8ff" .. displayName .. "|r")
                table.insert(rendered, {
                    line = string.format("%s%s: %s", tsPrefix, senderDisplay, msgText),
                    isMatch = isHighlight,
                    timestamp = m.t,
                    senderName = m.isOutgoing and "You" or displayName,
                    rawText = body,
                    isBNet = true,
                    bnetKey = val,
                    msgRef = m,
                })
            end
        end

        renderMessageLines(rendered, "No Battle.net whispers with " .. displayName .. " yet.\nType below to send a message.", true)
        return
    end

    -- Channel or All Chat
    if kind == "channel" and val == "System" then
        local chanColor = Util.GetChannelColor("System")
        ui.threadTitle:SetText("|cff" .. chanColor .. "#|r System")
        setThreadHeaderSub("|cff8c96a6Loot, money, level ups, skills, rep & emotes|r")
        ChatUI.ConfigureComposeBar("input", "Type /roll, /me, or /command...", false)

        local sysMsgs = Store.GetSystemMessages(state.threadSearchQuery)
        local sysStart = math.max(1, #sysMsgs - MAX_RENDERED_MESSAGES + 1)
        for i = sysStart, #sysMsgs do
            table.insert(rendered, formatSystemLine(sysMsgs[i], false, state.threadSearchQuery))
        end

        renderMessageLines(rendered, "No system messages recorded yet.\nLoot, money, level ups, skill ups, rep, emotes, and /roll results will appear here.", true)
        return
    end

    if kind == "channel" and val == "Combat" then
        local chanColor = Util.GetChannelColor("Combat")
        ui.threadTitle:SetText("|cff" .. chanColor .. "#|r Combat")
        setThreadHeaderSub("|cff8c96a6XP, honor & combat info|r")
        ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, "Combat XP & progression feed (read-only)")

        local COMBAT_KIND_COLORS = {
            xp = "b880ff",
            honor = "ffaa40",
            money = "ffd100",
            loot = "40ff60",
            misc = "c8bfa8",
        }
        local combatMsgs = Store.GetCombatMessages(state.threadSearchQuery)
        local posCombatQuery = Util.ParseSearchQuery(state.threadSearchQuery)
        local combatStart = math.max(1, #combatMsgs - MAX_RENDERED_MESSAGES + 1)
        for i = combatStart, #combatMsgs do
            local cm = combatMsgs[i]
            local tsPrefix = Util.FormatChatTimestampPrefix(cm.t)
            local rawBody = tostring(cm.m or "")
            local linkified = Util.FormatChatText(rawBody)
            local msgText, isMatch = Util.HighlightText(linkified, posCombatQuery, "ffd84d")
            local hex = COMBAT_KIND_COLORS[cm.kind] or "c8bfa8"
            table.insert(rendered, {
                line = string.format("%s|cff%s%s|r", tsPrefix, hex, msgText),
                isMatch = isMatch,
                timestamp = cm.t,
                rawText = rawBody,
            })
        end

        renderMessageLines(rendered, "No combat messages recorded yet.\nXP, honor, and combat info will appear here.", true)
        return
    end

    local channelId = nil
    local liveChannelShard = nil
    if kind == "channel" then
        channelId = Store.GetChannelId(val)
        local chanColor = Util.GetChannelColor(val)
        local joinedInfo = (val ~= "Local" and val ~= "Guild" and val ~= "Officer" and val ~= "System")
            and Actions.GetJoinedChannelInfo(val)
            or nil
        liveChannelShard = joinedInfo and joinedInfo.shard or nil
        local headerShardLabel = Util.FormatShardLabel(liveChannelShard)
        local headerShardSuffix = headerShardLabel and ("  |cff72b8cc· " .. headerShardLabel .. "|r") or ""
        ui.threadTitle:SetText("|cff" .. chanColor .. "#|r " .. val .. headerShardSuffix)

        if val == "Local" then
            local isYell = (state.localSubMode == "YELL")
            local langName, isNonDefaultLang = nil, false
            if ChatUI.GetActiveSpokenLanguage then
                local _, lName, nonDef = ChatUI.GetActiveSpokenLanguage()
                langName, isNonDefaultLang = lName, nonDef
            end
            local langSuffix = (isNonDefaultLang and langName) and (" in " .. langName) or ""
            ChatUI.ConfigureComposeBar(
                "input",
                (isYell and ("Yell nearby" .. langSuffix) or ("Say nearby" .. langSuffix)) .. " (Enter to send)...",
                true,
                isYell and "Yell" or "Say",
                isYell and "ff4c4c" or "f0f0f0"
            )
            setThreadHeaderSub(nil)
        else
            local joined = ChatUI.IsChannelCurrentlyJoined(val)
            local guildSub = nil
            if (val == "Guild" or val == "Officer") and Actions.GetGuildHeaderInfo then
                local gName, gOnline, gTotal, gMotd = Actions.GetGuildHeaderInfo()
                local gParts = {}
                if gName then
                    table.insert(gParts, "|cff40ff40<" .. gName .. ">|r")
                end
                if gTotal and gTotal > 0 then
                    table.insert(gParts, string.format("|cff9aa4b4%d/%d online|r", gOnline or 0, gTotal))
                end
                if gMotd and val == "Guild" then
                    local shortMotd = (#gMotd > 80) and (gMotd:sub(1, 77) .. "...") or gMotd
                    table.insert(gParts, "|cffd8ccb4" .. shortMotd .. "|r")
                end
                if #gParts > 0 then
                    guildSub = table.concat(gParts, "  |cff5e6775·|r ")
                end
                if val == "Guild" and ui.guildRosterBtn and gOnline and gOnline > 0 then
                    ui.guildRosterBtn:Show()
                    if ui.guildRosterBtn._label then
                        ui.guildRosterBtn._label:SetText("|cff40ff40Online (" .. gOnline .. ")|r")
                    end
                    ui._threadTitleRightAnchor = ui.guildRosterBtn
                    ui._threadTitleRightRelTop = "TOPLEFT"
                end
            end
            if joined then
                ChatUI.ConfigureComposeBar("input", "Message #" .. val .. " (Enter to send)...", false)
                setThreadHeaderSub(guildSub or (ns.CITY_ONLY_CHANNELS[val] and "|cff8c96a6Capital city channel|r" or nil))
            elseif ns.CITY_ONLY_CHANNELS[val] then
                ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, "Capital city channel (read-only outside cities) · Click any name to whisper")
                setThreadHeaderSub("|cff8c96a6Capital city channel · Read-only outside cities|r")
            elseif val == "Officer" and IsInGuild and IsInGuild() then
                ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, "Officer chat requires guild officer permissions")
                setThreadHeaderSub(guildSub)
            elseif val == "Guild" or val == "Officer" then
                ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, "You are not currently in a guild")
                setThreadHeaderSub(nil)
            else
                ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, "Not joined in #" .. val .. " (viewing saved history)", val)
                setThreadHeaderSub(nil)
            end
        end
    else
        if ChatUI.ValidateAllChatTarget then
            ChatUI.ValidateAllChatTarget()
        end
        ui.threadTitle:SetText("|cffffd100*|r All Chat")
        setThreadHeaderSub(nil)
        local allLangSuffix = ""
        if (state.allChatTarget.chatType == "SAY" or state.allChatTarget.chatType == "YELL") and ChatUI.GetActiveSpokenLanguage then
            local _, langName, isNonDefaultLang = ChatUI.GetActiveSpokenLanguage()
            if isNonDefaultLang and langName then
                allLangSuffix = " in " .. langName
            end
        end
        ChatUI.ConfigureComposeBar(
            "input",
            "Message " .. state.allChatTarget.label .. allLangSuffix .. " (Enter to send)...",
            true,
            state.allChatTarget.label,
            state.allChatTarget.colorHex
        )
    end

    local feedItems = {}
    if kind == "all" or channelId then
        feedItems = Store.GetFeed("all", channelId, nil, nil, state.threadSearchQuery, MAX_RENDERED_MESSAGES)
    end

    local posSearchQuery = Util.ParseSearchQuery(state.threadSearchQuery)
    local filterKeywords = Store.GetFilterKeywords and Store.GetFilterKeywords() or {}
    local hasContentFilter = #filterKeywords > 0

    local function formatFeedEntry(item)
        local p = Store.GetPlayer(item.playerKey)
        local displayName = (p and p.name) or item.playerKey
        local classFile = p and p.class or nil
        local tsPrefix = Util.FormatChatTimestampPrefix(item.t)
        local coloredSender = Util.ColorizeName(displayName, classFile)
        local isSelf = Util.IsSelfPlayer(item.playerKey, p)
        local fPip = (not isSelf) and Actions.FormatFriendPip(Actions.GetFriendInfo(item.playerKey, p)) or ""
        local senderLink = isSelf
            and coloredSender
            or (fPip .. string.format("|Hyapperplayer:%s|h%s|h", item.playerKey, coloredSender))
        local rawBody = tostring(item.m or "")
        local chName = Store.GetChannelName(item.c)
        local filteredBy = nil
        if hasContentFilter
            and not isSelf
            and Store.IsFilterablePublicChannel
            and Store.IsFilterablePublicChannel(chName)
            and Util.MatchAlertKeyword
        then
            filteredBy = Util.MatchAlertKeyword(rawBody, filterKeywords, nil)
        end
        local rawMsg = Util.FormatChatText(rawBody)
        local msgText, isMatch
        if posSearchQuery ~= "" then
            msgText, isMatch = Util.HighlightText(rawMsg, posSearchQuery, "ffd84d")
        elseif not isSelf and not filteredBy and Store.GetActiveAlertKeywords and Util.HighlightAlertKeywords then
            local keywords, selfName = Store.GetActiveAlertKeywords()
            msgText, isMatch = Util.HighlightAlertKeywords(rawMsg, keywords, selfName, "ffaa33")
        else
            msgText, isMatch = rawMsg, false
        end
        local repeatSuffix = (item.repeatCount and item.repeatCount > 1)
            and (" |cffffd100(x" .. item.repeatCount .. ")|r")
            or ""

        local langPrefix = ""
        local msgLang = item.msg and item.msg.lang or nil
        if type(msgLang) == "string" and msgLang ~= "" then
            if item.msg and item.msg.langUnknown then
                langPrefix = "|cff9a9aa6[" .. msgLang .. "]|r "
                msgText = "|cff9a9aa6" .. msgText .. "|r"
            else
                langPrefix = "|cff76d6b8[" .. msgLang .. "]|r "
            end
        end

        local line
        if kind == "all" then
            local chColor = Util.GetChannelColor(chName)
            line = string.format("%s|cff%s[%s]|r %s: %s%s%s", tsPrefix, chColor, chName, senderLink, langPrefix, msgText, repeatSuffix)
        else
            local zoneSuffix = ""
            if item.z then
                local zName = Store.GetZoneName(item.z)
                if zName then
                    zoneSuffix = "|cff7c8798(" .. zName .. ")|r "
                end
            end
            line = string.format("%s%s%s: %s%s%s", tsPrefix, zoneSuffix, senderLink, langPrefix, msgText, repeatSuffix)
        end

        return {
            line = line,
            isMatch = isMatch,
            filteredBy = filteredBy,
            repeatCount = item.repeatCount,
            timestamp = item.t,
            shard = (kind == "channel") and item.sh or nil,
            senderKey = item.playerKey,
            senderName = displayName,
            rawText = rawBody,
            msgRef = item.msg,
        }
    end

    if kind == "all" and not Store.IsChatChannelMuted("System") then
        local sysMsgs = Store.GetSystemMessages(state.threadSearchQuery)
        if #sysMsgs > 0 then
            -- Two-pointer tail merge of up to MAX_RENDERED_MESSAGES raw entries before formatting
            local fi = #feedItems
            local si = #sysMsgs
            local mergedRev = {}
            while #mergedRev < MAX_RENDERED_MESSAGES and (fi >= 1 or si >= 1) do
                if si < 1 then
                    table.insert(mergedRev, { isSys = false, item = feedItems[fi] })
                    fi = fi - 1
                elseif fi < 1 then
                    table.insert(mergedRev, { isSys = true, item = sysMsgs[si] })
                    si = si - 1
                else
                    local ft = feedItems[fi].t or 0
                    local st = sysMsgs[si].t or 0
                    if st >= ft then
                        table.insert(mergedRev, { isSys = true, item = sysMsgs[si] })
                        si = si - 1
                    else
                        table.insert(mergedRev, { isSys = false, item = feedItems[fi] })
                        fi = fi - 1
                    end
                end
            end
            for i = #mergedRev, 1, -1 do
                local m = mergedRev[i]
                if m.isSys then
                    table.insert(rendered, formatSystemLine(m.item, true, state.threadSearchQuery))
                else
                    table.insert(rendered, formatFeedEntry(m.item))
                end
            end
        else
            local feedStart = math.max(1, #feedItems - MAX_RENDERED_MESSAGES + 1)
            for i = feedStart, #feedItems do
                table.insert(rendered, formatFeedEntry(feedItems[i]))
            end
        end
    elseif kind == "channel" and val == "Guild" and Store.GetGuildNotices then
        local notices = Store.GetGuildNotices(state.threadSearchQuery)
        if #notices > 0 then
            local function formatGuildNotice(n)
                local tsPrefix = Util.FormatChatTimestampPrefix(n.t)
                local rawBody = tostring(n.m or "")
                local linkified = Util.FormatChatText(rawBody)
                local msgText, isMatch = Util.HighlightText(linkified, posSearchQuery, "ffd84d")
                local line
                if n.kind == "motd" then
                    line = string.format("%s|cff80ff80[MOTD]|r |cffd8ccb4%s|r", tsPrefix, msgText)
                else
                    line = string.format("%s|cffffd100[Achievement]|r |cffffe580%s|r", tsPrefix, msgText)
                end
                return {
                    line = line,
                    isMatch = isMatch,
                    timestamp = n.t,
                    senderKey = n.senderKey,
                    senderName = n.senderName,
                    rawText = rawBody,
                }
            end
            local fi = #feedItems
            local ni = #notices
            local mergedRev = {}
            while #mergedRev < MAX_RENDERED_MESSAGES and (fi >= 1 or ni >= 1) do
                if ni < 1 then
                    table.insert(mergedRev, { isNotice = false, item = feedItems[fi] })
                    fi = fi - 1
                elseif fi < 1 then
                    table.insert(mergedRev, { isNotice = true, item = notices[ni] })
                    ni = ni - 1
                else
                    local ft = feedItems[fi].t or 0
                    local nt = notices[ni].t or 0
                    if nt >= ft then
                        table.insert(mergedRev, { isNotice = true, item = notices[ni] })
                        ni = ni - 1
                    else
                        table.insert(mergedRev, { isNotice = false, item = feedItems[fi] })
                        fi = fi - 1
                    end
                end
            end
            for i = #mergedRev, 1, -1 do
                local m = mergedRev[i]
                if m.isNotice then
                    table.insert(rendered, formatGuildNotice(m.item))
                else
                    table.insert(rendered, formatFeedEntry(m.item))
                end
            end
        else
            local feedStart = math.max(1, #feedItems - MAX_RENDERED_MESSAGES + 1)
            for i = feedStart, #feedItems do
                table.insert(rendered, formatFeedEntry(feedItems[i]))
            end
        end
    else
        local feedStart = math.max(1, #feedItems - MAX_RENDERED_MESSAGES + 1)
        for i = feedStart, #feedItems do
            table.insert(rendered, formatFeedEntry(feedItems[i]))
        end
    end

    local revealFiltered = state.showFilteredInThread and state.showFilteredInThread[state.activeThreadId] or false
    local filterMode = Store.GetFilterMode and Store.GetFilterMode() or "collapse"
    local filteredCount = 0
    rendered, filteredCount = ChatUI.ApplyContentFilter(rendered, filterMode, revealFiltered)

    if ui.filteredToggleBtn then
        if filteredCount > 0 then
            ui.filteredToggleBtn:Show()
            if ui.filteredToggleBtn._label then
                if revealFiltered then
                    ui.filteredToggleBtn._label:SetText("|cffffd100Hide (" .. filteredCount .. ")|r")
                else
                    ui.filteredToggleBtn._label:SetText("|cff9aa4b4" .. filteredCount .. " filtered|r")
                end
            end
            ui._threadTitleRightAnchor = ui.filteredToggleBtn
            ui._threadTitleRightRelTop = "TOPLEFT"
        else
            ui.filteredToggleBtn:Hide()
            if not (ui.guildRosterBtn and ui.guildRosterBtn:IsShown()) then
                ui._threadTitleRightAnchor = ui.threadSearchBox
                ui._threadTitleRightRelTop = "TOPLEFT"
            end
        end
        if ui.threadTitle and ui.threadHeader then
            local hasSub = ui.threadSub and ui.threadSub:IsShown() and true or false
            local rightAnchor = ui._threadTitleRightAnchor or ui.threadSearchBox
            ui.threadTitle:ClearAllPoints()
            if hasSub then
                ui.threadTitle:SetPoint("TOPLEFT", ui.threadHeader, "TOPLEFT", 8, -6)
                ui.threadTitle:SetPoint("TOPRIGHT", rightAnchor, "TOPLEFT", -8, -6)
            else
                ui.threadTitle:SetPoint("LEFT", ui.threadHeader, "LEFT", 8, 0)
                ui.threadTitle:SetPoint("RIGHT", rightAnchor, "LEFT", -8, 0)
            end
        end
    end

    local emptyMsg = (kind == "channel")
        and ("No saved messages in #" .. val .. " yet.")
        or "No messages recorded yet."
    renderMessageLines(rendered, emptyMsg, true, liveChannelShard)
end

---@param rightPane Frame
function ChatUI.BuildConversationPane(rightPane)
    local threadHeader = CreateFrame("Frame", nil, rightPane)
    threadHeader:SetPoint("TOPLEFT", rightPane, "TOPLEFT", 0, 0)
    threadHeader:SetPoint("TOPRIGHT", rightPane, "TOPRIGHT", 0, 0)
    threadHeader:SetHeight(ChatUI.HEADER_HEIGHT)
    Widgets.StylePanel(threadHeader, Theme.HEADER_BG, Theme.BORDER_SUBTLE)
    ui.threadHeader = threadHeader

    local threadSearchToken = 0
    ui.threadSearchBox = Widgets.CreateSearchBox(threadHeader, "Filter (-exclude)...", function(text)
        state.threadSearchQuery = text
        if C_Timer and C_Timer.After and text ~= "" then
            threadSearchToken = threadSearchToken + 1
            local token = threadSearchToken
            C_Timer.After(0.15, function()
                if token ~= threadSearchToken then
                    return
                end
                ChatUI.RenderActiveConversation()
            end)
        else
            threadSearchToken = threadSearchToken + 1
            ChatUI.RenderActiveConversation()
        end
    end)
    ui.threadSearchBox:SetSize(124, 20)
    ui.threadSearchBox:SetPoint("TOPRIGHT", threadHeader, "TOPRIGHT", -6, -4)

    ui.filteredToggleBtn = Widgets.CreateActionButton(threadHeader, "0 filtered", function()
        local tid = state.activeThreadId
        if not tid then
            return
        end
        state.showFilteredInThread = state.showFilteredInThread or {}
        state.showFilteredInThread[tid] = not state.showFilteredInThread[tid]
        ChatUI.RenderActiveConversation()
    end)
    ui.filteredToggleBtn:SetSize(74, 20)
    ui.filteredToggleBtn:SetPoint("RIGHT", ui.threadSearchBox, "LEFT", -4, 0)
    ui.filteredToggleBtn:Hide()
    Widgets.AttachTooltip(ui.filteredToggleBtn, "Filtered Messages", "Click to temporarily show or re-hide messages matched by your Chat filter keywords in this thread.")

    local GUILD_ROSTER_PAGE_SIZE = 20
    local function openGuildRosterMenu(page)
        local members = Actions.GetOnlineGuildMembers and Actions.GetOnlineGuildMembers() or {}
        local total = #members
        if total == 0 then
            return
        end
        local totalPages = math.max(1, math.ceil(total / GUILD_ROSTER_PAGE_SIZE))
        local curPage = math.max(1, math.min(totalPages, tonumber(page) or 1))
        local startIdx = ((curPage - 1) * GUILD_ROSTER_PAGE_SIZE) + 1
        local endIdx = math.min(total, startIdx + GUILD_ROSTER_PAGE_SIZE - 1)

        ---@type YapperContextMenuItem[]
        local items = {}
        for i = startIdx, endIdx do
            local m = members[i]
            local isSelf = Util.IsSelfPlayer(m.key, nil)
            local nameStr = Util.ColorizeName(m.name, m.class)
            local metaParts = {}
            if m.level then
                table.insert(metaParts, tostring(m.level))
            end
            if m.zone then
                table.insert(metaParts, m.zone)
            end
            local metaSuffix = (#metaParts > 0) and ("  |cff8c96a6" .. table.concat(metaParts, " · ") .. "|r") or ""
            table.insert(items, {
                label = nameStr .. metaSuffix,
                disabled = isSelf,
                onClick = function()
                    if not isSelf then
                        ChatWindow.OpenDM(m.key)
                    end
                end,
            })
        end
        if totalPages > 1 then
            table.insert(items, { isDivider = true })
            if curPage > 1 then
                table.insert(items, {
                    label = string.format("< Previous (%d/%d)", curPage - 1, totalPages),
                    color = Theme.GOLD,
                    onClick = function()
                        openGuildRosterMenu(curPage - 1)
                    end,
                })
            end
            if curPage < totalPages then
                table.insert(items, {
                    label = string.format("Next (%d/%d) >", curPage + 1, totalPages),
                    color = Theme.GOLD,
                    onClick = function()
                        openGuildRosterMenu(curPage + 1)
                    end,
                })
            end
        end
        local heading = (totalPages > 1)
            and string.format("Guild Online (%d-%d of %d)", startIdx, endIdx, total)
            or ("Guild Online (" .. total .. ")")
        Widgets.ShowContextMenu(heading, items, { anchor = ui.guildRosterBtn })
    end

    ui.guildRosterBtn = Widgets.CreateActionButton(threadHeader, "Online", function()
        openGuildRosterMenu(1)
    end)
    ui.guildRosterBtn:SetSize(74, 20)
    ui.guildRosterBtn:SetPoint("RIGHT", ui.threadSearchBox, "LEFT", -4, 0)
    ui.guildRosterBtn:Hide()
    Widgets.AttachTooltip(ui.guildRosterBtn, "Online Guild Members", "Click to view online guild members and jump straight into a DM.")

    ui.dmProfileBtn = Widgets.CreateActionButton(threadHeader, "Profile", function()
        local kind, val = ChatUI.ParseThreadId(state.activeThreadId)
        if kind == "dm" and ns.UI and ns.UI.OpenPlayerProfile then
            ns.UI.OpenPlayerProfile(val)
        end
    end)
    ui.dmProfileBtn:SetSize(54, 20)
    ui.dmProfileBtn:SetPoint("TOPRIGHT", threadHeader, "TOPRIGHT", -6, -4)
    ui.dmProfileBtn:Hide()
    Widgets.AttachTooltip(ui.dmProfileBtn, "Player Profile", "Open this player's standalone profile & history window.")

    ui.dmWhoBtn = Widgets.CreateActionButton(threadHeader, "/who", function()
        local kind, val = ChatUI.ParseThreadId(state.activeThreadId)
        if kind == "dm" then
            local started = Actions.LookupWho(val, Store.GetPlayer(val), function()
                ChatWindow.Refresh()
            end)
            if started and ui.dmWhoBtn._label then
                ui.dmWhoBtn._label:SetText("...")
            end
        end
    end)
    ui.dmWhoBtn:SetSize(42, 20)
    ui.dmWhoBtn:SetPoint("RIGHT", ui.dmProfileBtn, "LEFT", -4, 0)
    ui.dmWhoBtn:Hide()
    Widgets.AttachTooltip(ui.dmWhoBtn, "Live /who", function()
        local kind, val = ChatUI.ParseThreadId(state.activeThreadId)
        if kind == "dm" then
            local pr = Actions.GetPlayerPresence(val, Store.GetPlayer(val))
            if pr.status == "offline" and pr.isLive then
                return "Unavailable while this character is offline."
            end
        end
        return "Query this player's level, guild, and current zone."
    end)

    ui.partyLeaveBtn = Widgets.CreateActionButton(threadHeader, "Leave", function()
        if not state.confirmPartyLeave then
            state.confirmPartyLeave = true
            state.confirmPartyLeaveToken = (state.confirmPartyLeaveToken or 0) + 1
            local token = state.confirmPartyLeaveToken
            ChatWindow.Refresh()
            if C_Timer and C_Timer.After then
                C_Timer.After(4, function()
                    if state.confirmPartyLeave and state.confirmPartyLeaveToken == token then
                        state.confirmPartyLeave = false
                        ChatWindow.Refresh()
                    end
                end)
            end
            return
        end
        state.confirmPartyLeave = false
        Actions.LeaveGroup()
    end)
    ui.partyLeaveBtn:SetSize(48, 20)
    ui.partyLeaveBtn:SetPoint("TOPRIGHT", threadHeader, "TOPRIGHT", -6, -4)
    ui.partyLeaveBtn:Hide()
    Widgets.AttachTooltip(ui.partyLeaveBtn, "Leave Party", "Click twice to leave your current group.")

    ui.partyVoiceBtn = Widgets.CreateActionButton(threadHeader, "Voice", function()
        if Actions.TogglePartyVoice then
            Actions.TogglePartyVoice()
        end
    end)
    ui.partyVoiceBtn:SetSize(44, 20)
    ui.partyVoiceBtn:SetPoint("RIGHT", ui.partyLeaveBtn, "LEFT", -4, 0)
    ui.partyVoiceBtn:Hide()
    Widgets.AttachTooltip(ui.partyVoiceBtn, function()
        if Actions.IsInPartyVoice and Actions.IsInPartyVoice() then
            return "Party Voice (Connected)"
        end
        return "Join Party Voice"
    end, function()
        if Actions.IsInPartyVoice and Actions.IsInPartyVoice() then
            local count = Actions.GetPartyVoiceMemberCount and Actions.GetPartyVoiceMemberCount() or 0
            local suffix = count > 0 and (" (" .. count .. " in channel)") or ""
            return "Click to leave your party's Blizzard Voice channel" .. suffix .. "."
        end
        return "Join your active party or raid's Blizzard Voice channel."
    end)

    ui.partyVoiceMuteBtn = Widgets.CreateActionButton(threadHeader, "Mute", function()
        if Actions.ToggleVoiceMuted then
            Actions.ToggleVoiceMuted()
        end
    end)
    ui.partyVoiceMuteBtn:SetSize(44, 20)
    ui.partyVoiceMuteBtn:SetPoint("RIGHT", ui.partyVoiceBtn, "LEFT", -4, 0)
    ui.partyVoiceMuteBtn:Hide()
    Widgets.AttachTooltip(ui.partyVoiceMuteBtn, function()
        return (Actions.IsVoiceMuted and Actions.IsVoiceMuted()) and "Unmute Microphone" or "Mute Microphone"
    end, "Toggle your microphone mute state in Blizzard Voice Chat.")

    ui.partyVoiceDeafBtn = Widgets.CreateActionButton(threadHeader, "Deaf", function()
        if Actions.ToggleVoiceDeafened then
            Actions.ToggleVoiceDeafened()
        end
    end)
    ui.partyVoiceDeafBtn:SetSize(40, 20)
    ui.partyVoiceDeafBtn:SetPoint("RIGHT", ui.partyVoiceMuteBtn, "LEFT", -4, 0)
    ui.partyVoiceDeafBtn:Hide()
    Widgets.AttachTooltip(ui.partyVoiceDeafBtn, function()
        return (Actions.IsVoiceDeafened and Actions.IsVoiceDeafened()) and "Undeafen Voice" or "Deafen Voice"
    end, "Mute both your microphone and incoming party voice audio.")

    ui.threadTitle = threadHeader:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ui.threadTitle:SetPoint("TOPLEFT", threadHeader, "TOPLEFT", 8, -6)
    ui.threadTitle:SetPoint("TOPRIGHT", ui.threadSearchBox, "TOPLEFT", -8, -6)
    ui.threadTitle:SetJustifyH("LEFT")
    ui.threadTitle:SetWordWrap(false)

    ui.threadSubWrap = CreateFrame("Frame", nil, threadHeader)
    ui.threadSubWrap:SetPoint("BOTTOMLEFT", threadHeader, "BOTTOMLEFT", 8, 4)
    ui.threadSubWrap:SetPoint("BOTTOMRIGHT", threadHeader, "BOTTOMRIGHT", -8, 4)
    ui.threadSubWrap:SetHeight(16)
    if ui.threadSubWrap.SetHyperlinksEnabled then
        ui.threadSubWrap:SetHyperlinksEnabled(true)
    end
    ui.threadSubWrap:SetScript("OnHyperlinkClick", function(_, linkData)
        if type(linkData) == "string" and linkData:sub(1, #"yapperdm:") == "yapperdm:" then
            local pKey = linkData:sub(#"yapperdm:" + 1)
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
                else
                    ChatWindow.OpenDM(pKey)
                end
            end
        end
    end)
    ui.threadSubWrap:SetScript("OnHyperlinkEnter", function(self, linkData)
        if type(linkData) == "string" and linkData:sub(1, #"yapperdm:") == "yapperdm:" and GameTooltip then
            local pKey = linkData:sub(#"yapperdm:" + 1)
            local p = Store.GetPlayer(pKey)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
            GameTooltip:AddLine(Util.ColorizeName((p and p.name) or pKey, p and p.class), 1, 1, 1)
            GameTooltip:AddLine("Click: Whisper (DM)  ·  Shift-click: Profile", 0.45, 0.82, 0.65)
            GameTooltip:Show()
        end
    end)
    ui.threadSubWrap:SetScript("OnHyperlinkLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    ui.threadSub = ui.threadSubWrap:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    Widgets.SetFontSize(ui.threadSub, math.max(11, math.min(14, Store.GetChatFontSize() - 1)))
    ui.threadSub:SetAllPoints(ui.threadSubWrap)
    ui.threadSub:SetJustifyH("LEFT")
    ui.threadSub:SetWordWrap(false)

    -- Bottom Compose Bar
    ChatUI.BuildComposeBar(rightPane)

    -- Dismissible Blizzard General Chat Config Warning Banner
    local configBanner = CreateFrame("Frame", nil, rightPane)
    configBanner:SetPoint("TOPLEFT", threadHeader, "BOTTOMLEFT", 0, -4)
    configBanner:SetPoint("TOPRIGHT", threadHeader, "BOTTOMRIGHT", 0, -4)
    configBanner:SetHeight(24)
    Widgets.StylePanel(configBanner, { 0.24, 0.16, 0.05, 0.92 }, Theme.BORDER_GOLD)
    configBanner:Hide()
    ui.configBanner = configBanner

    local bannerCloseBtn = Widgets.CreateCloseButton(configBanner, function()
        state.dismissedConfigWarning = true
        ChatUI.UpdateConfigWarningBanner()
    end)
    bannerCloseBtn:SetPoint("RIGHT", configBanner, "RIGHT", -3, 0)
    Widgets.AttachTooltip(bannerCloseBtn, "Dismiss Warning", "Hides this notice for the current session (also checkable in Yapper Settings).")

    local bannerFixBtn = Widgets.CreateActionButton(configBanner, "Fix", function()
        Actions.FixBlizzardChatConfig()
    end)
    bannerFixBtn:SetSize(40, 18)
    bannerFixBtn:SetPoint("RIGHT", bannerCloseBtn, "LEFT", -4, 0)
    Widgets.AttachTooltip(bannerFixBtn, "Restore Blizzard Chat Settings", "Re-enables missing channels and message types on Blizzard's General tab so Yapper can capture all chat. To hide duplicate Blizzard chat, use 'Hide Blizzard default chat frame' in Yapper Settings.")

    ui.configBannerText = configBanner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.configBannerText:SetPoint("LEFT", configBanner, "LEFT", 7, 0)
    ui.configBannerText:SetPoint("RIGHT", bannerFixBtn, "LEFT", -6, 0)
    ui.configBannerText:SetJustifyH("LEFT")
    ui.configBannerText:SetWordWrap(false)

    -- Party Sub-tab Bar (Chat | Roster | Loot | Stats + context controls)
    local partyTabBar = CreateFrame("Frame", nil, rightPane)
    partyTabBar:SetPoint("TOPLEFT", threadHeader, "BOTTOMLEFT", 0, -4)
    partyTabBar:SetPoint("TOPRIGHT", threadHeader, "BOTTOMRIGHT", 0, -4)
    partyTabBar:SetHeight(24)
    partyTabBar:Hide()
    ui.partyTabBar = partyTabBar

    ---@param label string
    ---@param subTab "chat"|"roster"|"loot"|"stats"
    ---@return YapperTabButton
    local function createPartySubTab(label, subTab)
        return Widgets.CreateTabButton(partyTabBar, label, function()
            state.partySubTab = subTab
            ChatWindow.Refresh()
        end)
    end

    ui.partyChatTab = createPartySubTab("Chat", "chat")
    ui.partyChatTab:SetSize(58, 22)
    ui.partyChatTab:SetPoint("LEFT", partyTabBar, "LEFT", 0, 0)

    ui.partyRosterTab = createPartySubTab("Roster", "roster")
    ui.partyRosterTab:SetSize(84, 22)
    ui.partyRosterTab:SetPoint("LEFT", ui.partyChatTab, "RIGHT", 4, 0)

    ui.partyLootTab = createPartySubTab("Loot", "loot")
    ui.partyLootTab:SetSize(74, 22)
    ui.partyLootTab:SetPoint("LEFT", ui.partyRosterTab, "RIGHT", 4, 0)

    ui.partyStatsTab = createPartySubTab("Stats", "stats")
    ui.partyStatsTab:SetSize(56, 22)
    ui.partyStatsTab:SetPoint("LEFT", ui.partyLootTab, "RIGHT", 4, 0)

    ui.partyStatsMetricBtn = Widgets.CreateActionButton(partyTabBar, "Damage", function()
        if Actions.CyclePartyStatMetric then
            state.partyStatsMetricKey = Actions.CyclePartyStatMetric(state.partyStatsMetricKey)
            state.expandedPartyStats = {}
            ChatWindow.Refresh()
        end
    end)
    ui.partyStatsMetricBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    ui.partyStatsMetricBtn:SetScript("OnClick", function(_, button)
        if button == "RightButton" and Actions.GetPartyStatMetrics then
            local metrics = Actions.GetPartyStatMetrics()
            local curKey = state.partyStatsMetricKey or "damage"
            ---@type YapperContextMenuItem[]
            local items = {}
            for i = 1, #metrics do
                local m = metrics[i]
                local active = (m.key == curKey)
                table.insert(items, {
                    label = (active and "* " or "   ") .. "|cff" .. m.hex .. m.label .. "|r",
                    onClick = function()
                        state.partyStatsMetricKey = m.key
                        state.expandedPartyStats = {}
                        ChatWindow.Refresh()
                    end,
                })
            end
            Widgets.ShowContextMenu("Combat Metric", items)
        elseif Actions.CyclePartyStatMetric then
            state.partyStatsMetricKey = Actions.CyclePartyStatMetric(state.partyStatsMetricKey)
            state.expandedPartyStats = {}
            ChatWindow.Refresh()
        end
    end)
    ui.partyStatsMetricBtn:SetSize(104, 22)
    ui.partyStatsMetricBtn:SetPoint("RIGHT", partyTabBar, "RIGHT", 0, 0)
    ui.partyStatsMetricBtn:Hide()
    Widgets.AttachTooltip(ui.partyStatsMetricBtn, "Combat Stat Metric", "Left-click: cycle metric  ·  Right-click: choose metric directly.")

    ui.partyLootFilterBtn = Widgets.CreateActionButton(partyTabBar, "Uncommon+", function()
        local filters = ChatUI.PARTY_LOOT_FILTERS or {}
        if #filters > 0 then
            state.partyLootFilterIndex = (state.partyLootFilterIndex % #filters) + 1
            ChatWindow.Refresh()
        end
    end)
    ui.partyLootFilterBtn:SetSize(88, 22)
    ui.partyLootFilterBtn:SetPoint("RIGHT", partyTabBar, "RIGHT", 0, 0)
    ui.partyLootFilterBtn:Hide()
    Widgets.AttachTooltip(ui.partyLootFilterBtn, "Loot Quality Filter", "Cycle between Uncommon+ (default), Rare+, and All Loot.")

    ui.partyPullBtn = Widgets.CreateActionButton(partyTabBar, "Pull", function()
        Actions.DoPullCountdown(10)
    end)
    ui.partyPullBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    ui.partyPullBtn:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            Widgets.ShowContextMenu("Pull Countdown", {
                { label = "Pull in 5s", onClick = function() Actions.DoPullCountdown(5) end },
                { label = "Pull in 10s", onClick = function() Actions.DoPullCountdown(10) end },
                { label = "Pull in 15s", onClick = function() Actions.DoPullCountdown(15) end },
                { isDivider = true },
                { label = "Cancel Countdown", color = Theme.DANGER, onClick = function() Actions.DoPullCountdown(0) end },
            })
        else
            Actions.DoPullCountdown(10)
        end
    end)
    ui.partyPullBtn:SetSize(42, 22)
    ui.partyPullBtn:SetPoint("RIGHT", partyTabBar, "RIGHT", 0, 0)
    ui.partyPullBtn:Hide()
    Widgets.AttachTooltip(ui.partyPullBtn, "Pull Timer", "Left-click: 10s countdown  ·  Right-click: 5s / 10s / 15s / Cancel.")

    ui.partyReadyBtn = Widgets.CreateActionButton(partyTabBar, "Ready", function()
        Actions.DoReadyCheck()
    end)
    ui.partyReadyBtn:SetSize(48, 22)
    ui.partyReadyBtn:SetPoint("RIGHT", ui.partyPullBtn, "LEFT", -4, 0)
    ui.partyReadyBtn:Hide()
    Widgets.AttachTooltip(ui.partyReadyBtn, "Ready Check", "Start a group ready check and display live responses on Roster cards.")

    ui.partyQuestsBtn = Widgets.CreateActionButton(partyTabBar, "Quests", function()
        local quests = Actions.GetShareableQuests and Actions.GetShareableQuests() or {}
        if #quests == 0 then
            Widgets.ShowContextMenu("Share Quests", {
                { label = "No shareable quests in your quest log", disabled = true },
            }, { anchor = ui.partyQuestsBtn })
            return
        end
        local onMapCount = 0
        for i = 1, #quests do
            if quests[i].isOnMap then
                onMapCount = onMapCount + 1
            end
        end
        ---@type YapperContextMenuItem[]
        local items = {
            {
                label = "Share All Shareable Quests (" .. #quests .. ")",
                color = Theme.GOLD_HIGHLIGHT,
                onClick = function()
                    if Actions.ShareAllQuestsWithParty then
                        Actions.ShareAllQuestsWithParty(false)
                    end
                end,
            },
        }
        if onMapCount > 0 and onMapCount < #quests then
            table.insert(items, {
                label = "Share Current Zone Quests (" .. onMapCount .. ")",
                onClick = function()
                    if Actions.ShareAllQuestsWithParty then
                        Actions.ShareAllQuestsWithParty(true)
                    end
                end,
            })
        end
        table.insert(items, { isDivider = true })
        for i = 1, math.min(#quests, 15) do
            local q = quests[i]
            table.insert(items, {
                label = q.title .. (q.isOnMap and "  |cff7c8798(Here)|r" or ""),
                onClick = function()
                    if Actions.ShareQuestWithParty then
                        Actions.ShareQuestWithParty(q.questID, q.title)
                    end
                end,
            })
        end
        Widgets.ShowContextMenu("Share Quests", items, { anchor = ui.partyQuestsBtn })
    end)
    ui.partyQuestsBtn:SetSize(52, 22)
    ui.partyQuestsBtn:SetPoint("RIGHT", ui.partyReadyBtn, "LEFT", -4, 0)
    ui.partyQuestsBtn:Hide()
    Widgets.AttachTooltip(ui.partyQuestsBtn, "Share Quests", "Share all shareable quests or pick an individual quest to share with your group.")

    -- Scrollable Message Stream
    local msgWrap = CreateFrame("Frame", nil, rightPane)
    msgWrap:SetPoint("TOPLEFT", threadHeader, "BOTTOMLEFT", 0, -5)
    msgWrap:SetPoint("BOTTOMRIGHT", ui.composeBar, "TOPRIGHT", 0, 5)
    Widgets.StylePanel(msgWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)
    ui.msgWrap = msgWrap

    ui.msgScroll, ui.msgChild, ui.msgTrack, ui.updateMsgScroll = Widgets.CreateScrollPane(msgWrap, {
        trackWidth = 6,
        right = -10,
        childWidth = 340,
        wheelStep = 40,
        onWheel = function()
            state.isFocused = true
            ChatUI.ClearUnreadForActiveView()
            ChatUI.NotifyExternalBadges()
        end,
        onScroll = function(cur, maxScroll)
            state.pinnedToBottom = (maxScroll <= 2) or (cur >= (maxScroll - 6))
            if ui.jumpBottomBtn then
                ui.jumpBottomBtn:SetShown(not state.pinnedToBottom and maxScroll > 20)
            end
        end,
    })

    ui.jumpBottomBtn = Widgets.CreateActionButton(msgWrap, "v Latest", function()
        state.pinnedToBottom = true
        local maxScroll = ui.updateMsgScroll(state.msgContentHeight)
        ui.msgScroll:SetVerticalScroll(maxScroll)
        ui.updateMsgScroll(state.msgContentHeight)
    end)
    ui.jumpBottomBtn:SetSize(64, 19)
    ui.jumpBottomBtn:SetPoint("BOTTOMRIGHT", ui.msgScroll, "BOTTOMRIGHT", -4, 4)
    ui.jumpBottomBtn:SetFrameLevel((ui.msgScroll:GetFrameLevel() or 1) + 6)
    ui.jumpBottomBtn:Hide()

    ui.msgEmpty = msgWrap:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.msgEmpty:SetPoint("CENTER", ui.msgScroll, "CENTER", 0, 0)
    ui.msgEmpty:SetPoint("LEFT", ui.msgScroll, "LEFT", 16, 0)
    ui.msgEmpty:SetPoint("RIGHT", ui.msgScroll, "RIGHT", -16, 0)
    ui.msgEmpty:SetJustifyH("CENTER")
    ui.msgEmpty:Hide()

    if ChatUI.BuildPartyRosterPane then
        ChatUI.BuildPartyRosterPane(rightPane)
    end
    if ChatUI.BuildPartyLootPane then
        ChatUI.BuildPartyLootPane(rightPane)
    end
    if ChatUI.BuildPartyStatsPane then
        ChatUI.BuildPartyStatsPane(rightPane)
    end
end
