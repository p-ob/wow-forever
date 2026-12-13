---@type string, SquawkerNS
local _, ns = ...

local Theme = ns.Theme
local Util = ns.Util

---@class SquawkerWidgets
local Widgets = {}
ns.Widgets = Widgets

---@param texture Texture
---@param rgba SquawkerRGBA
function Widgets.SetColor(texture, rgba)
    texture:SetColorTexture(rgba[1], rgba[2], rgba[3], rgba[4])
end

---@param frame? Region
---@param fallback number
---@return number
function Widgets.GetMeasuredWidth(frame, fallback)
    local w = frame and frame.GetWidth and frame:GetWidth() or 0
    return (type(w) == "number" and w > 0) and w or fallback
end

---@param frame? Region
---@param fallback number
---@return number
function Widgets.GetMeasuredHeight(frame, fallback)
    local h = frame and frame.GetHeight and frame:GetHeight() or 0
    return (type(h) == "number" and h > 0) and h or fallback
end

local CHEVRON_ROTATIONS = {
    right = 0,
    down = -math.pi * 0.5,
    left = math.pi,
    up = math.pi * 0.5,
}

---@param texture Texture
---@param direction "right"|"down"|"left"|"up"
function Widgets.SetChevronDirection(texture, direction)
    if not texture then
        return
    end
    (texture --[[@as table]])._chevronDir = direction
    if texture.SetRotation then
        texture:SetRotation(CHEVRON_ROTATIONS[direction] or 0)
    end
end

---@param parent Frame
---@param size? number
---@param direction? "right"|"down"|"left"|"up"
---@return Texture
function Widgets.CreateChevronTexture(parent, size, direction)
    local sz = size or 10
    local tex = parent:CreateTexture(nil, "OVERLAY")
    tex:SetSize(sz, sz)
    tex:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    Widgets.SetChevronDirection(tex, direction or "down")
    return tex
end

---@param parent Frame
---@param size? number
---@return Texture
function Widgets.CreateClearIconTexture(parent, size)
    local sz = size or 11
    local tex = parent:CreateTexture(nil, "OVERLAY")
    tex:SetSize(sz, sz)
    tex:SetTexture("Interface\\Buttons\\UI-StopButton")
    return tex
end

---@param btn SquawkerStyledButton
---@return Texture chevron
function Widgets.AttachDropdownChevron(btn)
    local chevron = Widgets.CreateChevronTexture(btn, 9, "down")
    chevron:SetPoint("RIGHT", btn, "RIGHT", -7, -1)
    if chevron.SetVertexColor then
        chevron:SetVertexColor(1.0, 0.84, 0.24, 0.95)
    end
    if btn._label then
        btn._label:ClearAllPoints()
        btn._label:SetPoint("LEFT", btn, "LEFT", 10, 0)
        btn._label:SetPoint("RIGHT", chevron, "LEFT", -4, 0)
        btn._label:SetJustifyH("LEFT")
        btn._label:SetWordWrap(false)
    end
    btn._chevron = chevron
    return chevron
end

---@param obj FontString|EditBox?
---@param size number
function Widgets.SetFontSize(obj, size)
    if not obj or not obj.GetFont then
        return
    end
    local path, curSize, flags = obj:GetFont()
    if path and (type(curSize) ~= "number" or math.abs(curSize - size) >= 0.01) then
        obj:SetFont(path, size, flags or "")
    end
end

---@param obj FontString|EditBox?
---@param size number
---@param fontKey? string
---@param fontStyle? "none"|"shadow"|"outline"
function Widgets.ApplyChatFont(obj, size, fontKey, fontStyle)
    if not obj or not obj.SetFont then
        return
    end
    local resolvedKey = fontKey or (ns.Store and ns.Store.GetChatFontFamily and ns.Store.GetChatFontFamily()) or "default"
    local resolvedStyle = fontStyle or (ns.Store and ns.Store.GetChatFontStyle and ns.Store.GetChatFontStyle()) or "none"
    local path = (Util.ResolveChatFontPath and Util.ResolveChatFontPath(resolvedKey)) or "Fonts\\FRIZQT__.TTF"
    local flags = (resolvedStyle == "outline") and "OUTLINE" or ""

    local needsSetFont = true
    if obj.GetFont then
        local curPath, curSize, curFlags = obj:GetFont()
        if curPath == path
            and type(curSize) == "number" and math.abs(curSize - size) < 0.01
            and (curFlags or "") == flags
        then
            needsSetFont = false
        end
    end
    if needsSetFont then
        obj:SetFont(path, size, flags)
    end

    local objTbl = obj --[[@as table]]
    if objTbl._squawkerFontStyle ~= resolvedStyle then
        objTbl._squawkerFontStyle = resolvedStyle
        if obj.SetShadowOffset then
            if resolvedStyle == "shadow" then
                if obj.SetShadowColor then
                    obj:SetShadowColor(0, 0, 0, 0.95)
                end
                obj:SetShadowOffset(1, -1)
            elseif resolvedStyle == "outline" then
                if obj.SetShadowColor then
                    obj:SetShadowColor(0, 0, 0, 0.85)
                end
                obj:SetShadowOffset(1, -1)
            else
                obj:SetShadowOffset(0, 0)
            end
        end
    end
end

---@class SquawkerComposeHistory
---@field Push fun(self: SquawkerComposeHistory, text: string)
---@field Reset fun(self: SquawkerComposeHistory)
---@field Step fun(self: SquawkerComposeHistory, direction: integer, currentText: string): string?, boolean

---@param maxItems? integer
---@return SquawkerComposeHistory
function Widgets.CreateComposeHistory(maxItems)
    local limit = maxItems or 40
    local items = {}
    ---@type integer?
    local index = nil
    local stash = ""

    ---@diagnostic disable-next-line: missing-fields
    local history = {} --[[@as SquawkerComposeHistory]]

    function history:Push(text)
        local trimmed = Util.Trim(text)
        if trimmed == "" then
            return
        end
        local n = #items
        if n > 0 and items[n] == text then
            return
        end
        table.insert(items, text)
        while #items > limit do
            table.remove(items, 1)
        end
    end

    function history:Reset()
        index = nil
        stash = ""
    end

    function history:Step(direction, currentText)
        if #items == 0 then
            return nil, false
        end
        if direction < 0 then
            if index == nil then
                stash = currentText or ""
                index = #items
            elseif index > 1 then
                index = index - 1
            end
        else
            if index == nil then
                return nil, false
            end
            if index < #items then
                index = index + 1
            else
                index = nil
            end
        end
        local nextText = (index and items[index]) or stash or ""
        return nextText, true
    end

    return history
end

local linkInsertTargets = {}
local linkInsertHooked = false

---Registers an EditBox to receive Shift-clicked item/spell/quest links via a single taint-free hook.
---@param editBox EditBox
---@param isActiveFn fun(): boolean
---@param onInserted? fun(linkText: string)
function Widgets.RegisterLinkInsertTarget(editBox, isActiveFn, onInserted)
    table.insert(linkInsertTargets, {
        editBox = editBox,
        isActive = isActiveFn,
        onInserted = onInserted,
    })
    if linkInsertHooked then
        return
    end
    linkInsertHooked = true

    ---@param linkText any
    local function dispatchLinkInsert(linkText)
        if hasanysecretvalues and hasanysecretvalues(linkText) then
            return
        end
        if type(linkText) ~= "string" or linkText == "" then
            return
        end
        for i = 1, #linkInsertTargets do
            local t = linkInsertTargets[i]
            if t.editBox and t.editBox:HasFocus() and (not t.isActive or t.isActive()) then
                t.editBox:Insert(linkText)
                if t.onInserted then
                    t.onInserted(linkText)
                end
                return
            end
        end
    end

    if hooksecurefunc and _G["ChatEdit_InsertLink"] then
        hooksecurefunc("ChatEdit_InsertLink", dispatchLinkInsert)
    end

    -- Blizzard's Quest Log only calls ChatEdit_InsertLink when ChatEdit_GetActiveWindow() is non-nil.
    -- Post-hook QuestMapLogTitleButton_OnClick so Shift-clicking a quest inserts its link into a focused Squawker EditBox.
    if hooksecurefunc and _G["QuestMapLogTitleButton_OnClick"] then
        hooksecurefunc("QuestMapLogTitleButton_OnClick", function(self, button)
            if button ~= "LeftButton" or not (IsModifiedClick and IsModifiedClick("CHATLINK")) then
                return
            end
            if ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() then
                return
            end
            local hasFocusedTarget = false
            for i = 1, #linkInsertTargets do
                local t = linkInsertTargets[i]
                if t.editBox and t.editBox:HasFocus() and (not t.isActive or t.isActive()) then
                    hasFocusedTarget = true
                    break
                end
            end
            if not hasFocusedTarget then
                return
            end
            local questID = type(self) == "table" and self.questID or nil
            if (type(questID) ~= "number" or questID <= 0) and type(self) == "table" and self.GetID and C_QuestLog and C_QuestLog.GetQuestIDForLogIndex then
                local okId, qid = pcall(C_QuestLog.GetQuestIDForLogIndex, self:GetID())
                if okId and type(qid) == "number" and qid > 0 then
                    questID = qid
                end
            end
            local getQuestLink = _G["GetQuestLink"]
            if type(questID) == "number" and questID > 0 and type(getQuestLink) == "function" then
                local okLink, qLink = pcall(getQuestLink, questID)
                if okLink and type(qLink) == "string" and qLink ~= "" then
                    dispatchLinkInsert(qLink)
                end
            end
        end)
    end
end

---@class SquawkerScrollPaneOpts
---@field left? number
---@field top? number
---@field right? number
---@field bottom? number
---@field trackWidth? number
---@field trackRight? number
---@field trackTop? number
---@field trackBottom? number
---@field childWidth? number
---@field wheelStep? number
---@field onScroll? fun(cur: number, maxScroll: number)
---@field onWheel? fun()

---Creates a ScrollFrame, scroll child, and wired scrollbar track inside `parent`.
---@param parent Frame
---@param opts? SquawkerScrollPaneOpts
---@return ScrollFrame scroll, Frame child, SquawkerScrollbarTrack track, fun(contentHeight: number): number updateFn
function Widgets.CreateScrollPane(parent, opts)
    opts = opts or {}
    local trackW = opts.trackWidth or 6
    local wheelStep = opts.wheelStep or 36
    local currentContentH = 1

    local scroll = CreateFrame("ScrollFrame", nil, parent)
    scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", opts.left or 2, opts.top or -2)
    scroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", opts.right or -(trackW + 4), opts.bottom or 2)
    scroll:EnableMouseWheel(true)

    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(opts.childWidth or 200, 1)
    scroll:SetScrollChild(child)

    ---@type SquawkerScrollbarTrack
    local track

    local function getMaxScroll()
        local viewH = scroll:GetHeight() or 1
        return math.max(0, currentContentH - viewH)
    end

    local function syncTrack()
        local viewH = scroll:GetHeight() or 1
        local cur = scroll:GetVerticalScroll() or 0
        local maxScroll = getMaxScroll()
        Widgets.UpdateScrollbar(track, viewH, math.max(viewH, currentContentH), cur)
        if opts.onScroll then
            opts.onScroll(cur, maxScroll)
        end
        return maxScroll
    end

    track = Widgets.CreateScrollbar(parent, trackW, function(ratio)
        if Widgets.IsContextMenuShown() then
            Widgets.HideContextMenu()
        end
        scroll:SetVerticalScroll(ratio * getMaxScroll())
        syncTrack()
    end)
    track:SetPoint("TOPRIGHT", parent, "TOPRIGHT", opts.trackRight or -2, opts.trackTop or (opts.top or -2))
    track:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", opts.trackRight or -2, opts.trackBottom or (opts.bottom or 2))

    scroll:SetScript("OnMouseWheel", function(self, delta)
        if Widgets.IsContextMenuShown() then
            Widgets.HideContextMenu()
        end
        if opts.onWheel then
            opts.onWheel()
        end
        local maxScroll = getMaxScroll()
        if maxScroll <= 0 then
            return
        end
        local nextScroll = math.max(0, math.min(maxScroll, (self:GetVerticalScroll() or 0) - (delta * wheelStep)))
        self:SetVerticalScroll(nextScroll)
        syncTrack()
    end)

    local function update(contentHeight)
        currentContentH = math.max(1, contentHeight or 1)
        return syncTrack()
    end

    return scroll, child, track, update
end

---Updates a scroll pane's child height, syncs its scrollbar, and clamps vertical scroll.
---@param scroll ScrollFrame
---@param child Frame
---@param updateFn fun(contentHeight: number): number
---@param contentHeight number
---@return number maxScroll
function Widgets.ApplyScrollHeight(scroll, child, updateFn, contentHeight)
    local h = math.max(1, contentHeight or 1)
    child:SetHeight(h)
    local maxScroll = updateFn(h)
    local cur = scroll:GetVerticalScroll() or 0
    if cur > maxScroll then
        scroll:SetVerticalScroll(maxScroll)
        updateFn(h)
    end
    return maxScroll
end

---@param frameName string
function Widgets.RegisterEscClosable(frameName)
    local special = _G["UISpecialFrames"]
    if type(special) ~= "table" or type(frameName) ~= "string" or frameName == "" then
        return
    end
    for i = 1, #special do
        if special[i] == frameName then
            return
        end
    end
    table.insert(special, frameName)
end

---@param frame? Frame
---@param savePosition? fun(point: FramePoint, relativePoint: FramePoint, x: number, y: number)
function Widgets.AnchorToTopLeft(frame, savePosition)
    if not frame or not UIParent then
        return
    end
    local left = frame:GetLeft()
    local top = frame:GetTop()
    local uiTop = UIParent:GetTop()
    if left and top and uiTop then
        local offsetX = math.floor(left + 0.5)
        local offsetY = math.floor((top - uiTop) + 0.5)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", offsetX, offsetY)
        if savePosition then
            savePosition("TOPLEFT", "TOPLEFT", offsetX, offsetY)
        end
    end
end

---@param frame? Frame
---@param savePosition? fun(point: FramePoint, relativePoint: FramePoint, x: number, y: number)
function Widgets.AnchorToBottomLeft(frame, savePosition)
    if not frame or not UIParent then
        return
    end
    local left = frame:GetLeft()
    local bottom = frame:GetBottom()
    if left and bottom then
        local offsetX = math.floor(left + 0.5)
        local offsetY = math.floor(bottom + 0.5)
        frame:ClearAllPoints()
        frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", offsetX, offsetY)
        if savePosition then
            savePosition("BOTTOMLEFT", "BOTTOMLEFT", offsetX, offsetY)
        end
    end
end

local TOOLTIP_LINK_TYPES = {
    item = true,
    spell = true,
    enchant = true,
    quest = true,
    achievement = true,
    talent = true,
    currency = true,
    battlepet = true,
}

---@class SquawkerHyperlinkOptions
---@field onPlayerEnter? fun(row: Frame, playerKey: string)
---@field onPlayerClick? fun(row: Frame, playerKey: string, button: string)
---@field onFallbackLeave? fun(row: Frame)

---Attaches unified WoW item/spell/quest, URL copy, and optional player-link handlers to a message row.
---@param row Frame
---@param opts? SquawkerHyperlinkOptions
function Widgets.AttachChatHyperlinks(row, opts)
    if row.SetHyperlinksEnabled then
        row:SetHyperlinksEnabled(true)
    end
    opts = opts or {}

    row:SetScript("OnHyperlinkEnter", function(self, linkData)
        if type(linkData) ~= "string" then
            return
        end
        local linkType = linkData:match("^([^:]+):")
        if linkType == "squawkerplayer" and opts.onPlayerEnter then
            self._hoveringLink = true
            opts.onPlayerEnter(self, linkData:sub(#"squawkerplayer:" + 1))
        elseif linkType == "squawkerurl" and GameTooltip then
            self._hoveringLink = true
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Copy URL", Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
            GameTooltip:AddLine("Click to open copy dialog.", Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
            GameTooltip:Show()
        elseif linkType == "trade" and GameTooltip then
            self._hoveringLink = true
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Profession Link", Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
            GameTooltip:AddLine("Click to open linked profession recipes.", Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
            GameTooltip:Show()
        elseif linkType and TOOLTIP_LINK_TYPES[linkType] and GameTooltip then
            self._hoveringLink = true
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, linkData)
            if ok then
                GameTooltip:Show()
            else
                self._hoveringLink = false
                if opts.onFallbackLeave then
                    opts.onFallbackLeave(self)
                end
            end
        end
    end)

    row:SetScript("OnHyperlinkLeave", function(self)
        self._hoveringLink = false
        if opts.onFallbackLeave then
            opts.onFallbackLeave(self)
        elseif GameTooltip then
            GameTooltip:Hide()
        end
    end)

    row:SetScript("OnHyperlinkClick", function(self, linkData, link, button)
        self._lastLinkClick = GetTime()
        if type(linkData) ~= "string" then
            return
        end
        local linkType = linkData:match("^([^:]+):")
        if linkType == "squawkerplayer" and opts.onPlayerClick then
            opts.onPlayerClick(self, linkData:sub(#"squawkerplayer:" + 1), button)
        elseif linkType == "squawkerurl" then
            local url = linkData:sub(#"squawkerurl:" + 1)
            if ns.UI and ns.UI.CopyDialog then
                ns.UI.CopyDialog.Show(url, "Copy URL (Ctrl+C)")
            end
        elseif IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
            ChatEdit_InsertLink(link)
        elseif SetItemRef then
            SetItemRef(linkData, link, button)
        end
    end)
end

---@class SquawkerContextMenuItem
---@field label? string
---@field color? SquawkerRGBA
---@field disabled? boolean
---@field isDivider? boolean
---@field onClick? fun()

local contextMenu = {
    catcher = nil,
    frame = nil,
    titleFS = nil,
    titleDiv = nil,
    rows = {},
    dividers = {},
}

function Widgets.HideContextMenu()
    if contextMenu.frame then
        contextMenu.frame:Hide()
    end
    if contextMenu.catcher then
        contextMenu.catcher:Hide()
    end
end

---@param expectedTitle? string
---@return boolean
function Widgets.IsContextMenuShown(expectedTitle)
    local shown = (contextMenu.frame and contextMenu.frame:IsShown()) and true or false
    if not shown or expectedTitle == nil then
        return shown
    end
    return contextMenu.titleFS ~= nil and contextMenu.titleFS:GetText() == expectedTitle
end

local function ensureContextMenu()
    if contextMenu.frame then
        return
    end

    local catcher = CreateFrame("Button", "SquawkerContextMenuCatcher", UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("TOOLTIP")
    catcher:SetFrameLevel(90)
    catcher:EnableMouse(true)
    catcher:EnableMouseWheel(true)
    catcher:RegisterForClicks("AnyDown", "AnyUp")
    catcher:SetScript("OnMouseDown", function()
        Widgets.HideContextMenu()
    end)
    catcher:SetScript("OnMouseWheel", function()
        Widgets.HideContextMenu()
    end)
    catcher:Hide()
    contextMenu.catcher = catcher

    local frame = CreateFrame("Frame", "SquawkerContextMenuFrame", UIParent)
    frame:SetFrameStrata("TOOLTIP")
    frame:SetFrameLevel(95)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function() end)
    Widgets.StylePanel(frame, Theme.PANEL_BG, Theme.BORDER_GOLD)
    frame:Hide()
    contextMenu.frame = frame

    local titleFS = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    titleFS:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -7)
    titleFS:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10, -7)
    titleFS:SetJustifyH("LEFT")
    titleFS:SetWordWrap(false)
    contextMenu.titleFS = titleFS

    local titleDiv = frame:CreateTexture(nil, "ARTWORK")
    titleDiv:SetHeight(1)
    Widgets.SetColor(titleDiv, Theme.BORDER)
    contextMenu.titleDiv = titleDiv
end

---@class SquawkerContextMenuAnchor
---@field anchor? Frame
---@field upward? boolean
---@field alignRight? boolean

---@param title? string
---@param items SquawkerContextMenuItem[]
---@param anchorOpts? SquawkerContextMenuAnchor
function Widgets.ShowContextMenu(title, items, anchorOpts)
    if type(items) ~= "table" or #items == 0 then
        return
    end
    ensureContextMenu()
    if GameTooltip then
        GameTooltip:Hide()
    end

    local frame = contextMenu.frame
    if not frame or not contextMenu.catcher then
        return
    end
    local yOffset = 6
    local maxWidth = 148

    if type(title) == "string" and title ~= "" then
        contextMenu.titleFS:SetText(title)
        contextMenu.titleFS:Show()
        local titleW = (contextMenu.titleFS.GetUnboundedStringWidth and contextMenu.titleFS:GetUnboundedStringWidth())
            or contextMenu.titleFS:GetStringWidth() or 100
        maxWidth = math.max(maxWidth, math.ceil(titleW + 22))
        contextMenu.titleDiv:ClearAllPoints()
        contextMenu.titleDiv:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -24)
        contextMenu.titleDiv:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -24)
        contextMenu.titleDiv:Show()
        yOffset = 28
    else
        contextMenu.titleFS:Hide()
        contextMenu.titleDiv:Hide()
    end

    local rowIdx = 0
    local divIdx = 0
    for i = 1, #items do
        local item = items[i]
        if item.isDivider then
            divIdx = divIdx + 1
            local div = contextMenu.dividers[divIdx]
            if not div then
                div = frame:CreateTexture(nil, "ARTWORK")
                div:SetHeight(1)
                Widgets.SetColor(div, Theme.BORDER_SUBTLE)
                contextMenu.dividers[divIdx] = div
            end
            div:ClearAllPoints()
            div:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -(yOffset + 3))
            div:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -(yOffset + 3))
            div:Show()
            yOffset = yOffset + 7
        else
            rowIdx = rowIdx + 1
            local row = contextMenu.rows[rowIdx]
            if not row then
                row = CreateFrame("Button", nil, frame)
                row:SetHeight(22)
                local bg = row:CreateTexture(nil, "BACKGROUND")
                bg:SetAllPoints(row)
                bg:SetColorTexture(0, 0, 0, 0)
                row._bg = bg
                local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                label:SetPoint("LEFT", row, "LEFT", 10, 0)
                label:SetPoint("RIGHT", row, "RIGHT", -10, 0)
                label:SetJustifyH("LEFT")
                label:SetWordWrap(false)
                row._label = label
                row:SetScript("OnEnter", function(self)
                    if not self._disabled then
                        Widgets.SetColor(self._bg, Theme.CONTROL_HOVER)
                    end
                end)
                row:SetScript("OnLeave", function(self)
                    self._bg:SetColorTexture(0, 0, 0, 0)
                end)
                row:SetScript("OnClick", function(self)
                    if self._disabled then
                        return
                    end
                    local cb = self._onClick
                    Util.PlayUISound("select")
                    Widgets.HideContextMenu()
                    if cb then
                        cb()
                    end
                end)
                contextMenu.rows[rowIdx] = row
            end
            row._bg:SetColorTexture(0, 0, 0, 0)
            row._disabled = item.disabled and true or false
            if item.disabled then
                row._onClick = nil
            else
                row._onClick = item.onClick
            end
            row._label:SetText(item.label or "")
            if item.disabled then
                row._label:SetTextColor(0.50, 0.48, 0.44, 0.85)
            else
                local c = item.color or Theme.TEXT_PARCHMENT
                row._label:SetTextColor(c[1], c[2], c[3], c[4] or 1)
            end
            local labelW = (row._label.GetUnboundedStringWidth and row._label:GetUnboundedStringWidth())
                or row._label:GetStringWidth() or 80
            maxWidth = math.max(maxWidth, math.ceil(labelW + 30))
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -yOffset)
            row:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -3, -yOffset)
            row:Show()
            yOffset = yOffset + 22
        end
    end

    for i = rowIdx + 1, #contextMenu.rows do
        contextMenu.rows[i]._onClick = nil
        contextMenu.rows[i]:Hide()
    end
    for i = divIdx + 1, #contextMenu.dividers do
        contextMenu.dividers[i]:Hide()
    end

    frame:SetSize(maxWidth, yOffset + 5)

    frame:ClearAllPoints()
    if anchorOpts and anchorOpts.anchor then
        if anchorOpts.upward then
            local pt = anchorOpts.alignRight and "BOTTOMRIGHT" or "BOTTOMLEFT"
            local rel = anchorOpts.alignRight and "TOPRIGHT" or "TOPLEFT"
            frame:SetPoint(pt, anchorOpts.anchor, rel, 0, 4)
        else
            local pt = anchorOpts.alignRight and "TOPRIGHT" or "TOPLEFT"
            local rel = anchorOpts.alignRight and "BOTTOMRIGHT" or "BOTTOMLEFT"
            frame:SetPoint(pt, anchorOpts.anchor, rel, 0, -4)
        end
    else
        local cx, cy = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        if scale and scale > 0 then
            cx = cx / scale
            cy = cy / scale
        end
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", math.floor(cx + 4), math.floor(cy - 4))
    end

    contextMenu.catcher:Show()
    frame:Show()
end

---Shows a single-select radio context menu with `"* "` / `"   "` prefixing.
---@param title string
---@param options { value?: any, label?: string, color?: SquawkerRGBA, isDivider?: boolean }[]
---@param currentValue any
---@param onSelect fun(value: any, option: { value?: any, label?: string, color?: SquawkerRGBA, isDivider?: boolean })
---@param anchorOpts? SquawkerContextMenuAnchor
function Widgets.ShowSelectMenu(title, options, currentValue, onSelect, anchorOpts)
    ---@type SquawkerContextMenuItem[]
    local items = {}
    for i = 1, #options do
        local opt = options[i]
        if opt.isDivider then
            table.insert(items, { isDivider = true })
        else
            local selected = (opt.value == currentValue)
            table.insert(items, {
                label = (selected and "* " or "   ") .. (opt.label or ""),
                color = opt.color or (selected and Theme.TEXT_GOLD or Theme.TEXT_PARCHMENT),
                onClick = function()
                    onSelect(opt.value, opt)
                end,
            })
        end
    end
    Widgets.ShowContextMenu(title, items, anchorOpts)
end

---@param frame Frame
---@param title string|fun(): string
---@param description string|fun(): string
---@param anchor? TooltipAnchor
function Widgets.AttachTooltip(frame, title, description, anchor)
    frame:HookScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        local heading = (type(title) == "function") and title() or (title --[[@as string?]])
        local body = (type(description) == "function") and description() or (description --[[@as string?]])
        if not heading or heading == "" then
            return
        end
        GameTooltip:SetOwner(self, anchor or "ANCHOR_TOP")
        GameTooltip:AddLine(heading, Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
        if body and body ~= "" then
            GameTooltip:AddLine(body, Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3], true)
        end
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

---@param frame Frame
---@param color? SquawkerRGBA
---@return Texture[]
function Widgets.AddBorder(frame, color)
    local c = color or Theme.BORDER

    local top = frame:CreateTexture(nil, "BORDER")
    Widgets.SetColor(top, c)
    top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    top:SetHeight(1)

    local bottom = frame:CreateTexture(nil, "BORDER")
    Widgets.SetColor(bottom, c)
    bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(1)

    local left = frame:CreateTexture(nil, "BORDER")
    Widgets.SetColor(left, c)
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -1)
    left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 1)
    left:SetWidth(1)

    local right = frame:CreateTexture(nil, "BORDER")
    Widgets.SetColor(right, c)
    right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -1)
    right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 1)
    right:SetWidth(1)

    return { top, bottom, left, right }
end

---@param frame Frame
---@param bgColor? SquawkerRGBA
---@param borderColor? SquawkerRGBA
---@return Texture
function Widgets.StylePanel(frame, bgColor, borderColor)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(frame)
    Widgets.SetColor(bg, bgColor or Theme.CONTROL_BG)
    ---@cast frame SquawkerStyledFrame
    frame._bg = bg
    frame._borders = Widgets.AddBorder(frame, borderColor or Theme.BORDER_SUBTLE)
    return bg
end

---@param frame Frame
---@param color SquawkerRGBA
function Widgets.SetBorderColor(frame, color)
    ---@cast frame SquawkerStyledFrame
    local borders = frame and frame._borders or nil
    if type(borders) ~= "table" or not color then
        return
    end
    for i = 1, #borders do
        Widgets.SetColor(borders[i], color)
    end
end

---@param name? string
---@param parent Frame
---@param borderColor? SquawkerRGBA
---@return Frame
function Widgets.CreateWowFrame(name, parent, borderColor)
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local frame = CreateFrame("Frame", name, parent, template)

    if frame.SetBackdrop then
        frame:SetBackdrop({
            bgFile = Theme.PANEL_BG_TEXTURE,
            edgeFile = Theme.PANEL_EDGE_TEXTURE,
            tile = true,
            tileSize = 128,
            edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        local bg = Theme.PANEL_BG
        local bc = borderColor or Theme.BORDER
        frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
        frame:SetBackdropBorderColor(bc[1], bc[2], bc[3], bc[4])

        -- Subtle warm dark veil so stone texture stays crisp behind text
        local veil = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
        veil:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3)
        veil:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
        veil:SetColorTexture(0.04, 0.03, 0.02, 0.58)
    else
        Widgets.StylePanel(frame --[[@as Frame]], Theme.PANEL_BG, borderColor or Theme.BORDER)
    end

    return frame --[[@as Frame]]
end

---@param onClick? fun(self: any, ...)
---@param soundKey? string|false
---@return fun(self: any, ...)?
local function wrapClickSound(onClick, soundKey)
    if soundKey == false or not onClick then
        return onClick
    end
    local key = soundKey or "click"
    return function(self, ...)
        Util.PlayUISound(key)
        return onClick(self, ...)
    end
end

---@param parent Frame
---@param symbol string
---@param hoverColor? SquawkerRGBA
---@param onClick fun(self: SquawkerStyledButton, button?: string)
---@param soundKey? string|false
---@return SquawkerStyledButton
function Widgets.CreateTitleButton(parent, symbol, hoverColor, onClick, soundKey)
    local btn = CreateFrame("Button", nil, parent) --[[@as SquawkerStyledButton]]
    btn:SetSize(20, 20)

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(btn)
    bg:SetColorTexture(0.10, 0.08, 0.06, 0.65)
    btn._bg = bg
    Widgets.AddBorder(btn, Theme.BORDER_SUBTLE)

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("CENTER", btn, "CENTER", 0, 0)
    label:SetText(symbol)
    label:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
    btn._label = label

    local hColor = hoverColor or Theme.CONTROL_HOVER
    btn:SetScript("OnEnter", function()
        Widgets.SetColor(bg, hColor)
        label:SetTextColor(1, 0.92, 0.60)
    end)
    btn:SetScript("OnLeave", function()
        bg:SetColorTexture(0.10, 0.08, 0.06, 0.65)
        label:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
    end)
    btn:SetScript("OnClick", wrapClickSound(onClick, soundKey))
    return btn
end

---@param parent Frame
---@param onClick fun()
---@param soundKey? string|false
---@return SquawkerStyledButton
function Widgets.CreateCloseButton(parent, onClick, soundKey)
    ---@type string|false
    local key = false
    if soundKey ~= nil then
        key = soundKey
    end
    return Widgets.CreateTitleButton(parent, "x", Theme.CLOSE_HOVER, onClick, key)
end

---@param parent Frame
---@param texturePath string
---@param hoverColor? SquawkerRGBA
---@param onClick fun(self: SquawkerStyledButton, button?: string)
---@param soundKey? string|false
---@return SquawkerStyledButton
function Widgets.CreateTitleIconButton(parent, texturePath, hoverColor, onClick, soundKey)
    local btn = CreateFrame("Button", nil, parent) --[[@as SquawkerStyledButton]]
    btn:SetSize(20, 20)

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(btn)
    bg:SetColorTexture(0.10, 0.08, 0.06, 0.65)
    btn._bg = bg
    Widgets.AddBorder(btn, Theme.BORDER_SUBTLE)

    local icon = btn:CreateTexture(nil, "OVERLAY")
    icon:SetSize(13, 13)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
    icon:SetTexture(texturePath)
    icon:SetVertexColor(0.86, 0.80, 0.66, 0.95)
    btn._icon = icon

    local hColor = hoverColor or Theme.CONTROL_HOVER
    btn:SetScript("OnEnter", function()
        Widgets.SetColor(bg, hColor)
        icon:SetVertexColor(1.0, 0.92, 0.60, 1.0)
    end)
    btn:SetScript("OnLeave", function()
        bg:SetColorTexture(0.10, 0.08, 0.06, 0.65)
        icon:SetVertexColor(0.86, 0.80, 0.66, 0.95)
    end)
    btn:SetScript("OnClick", wrapClickSound(onClick, soundKey))
    return btn
end

---@param parent Frame
---@param text string
---@param onClick fun(self: SquawkerStyledButton, button?: string)
---@param soundKey? string|false
---@return SquawkerStyledButton
function Widgets.CreateActionButton(parent, text, onClick, soundKey)
    local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate") --[[@as SquawkerStyledButton]]
    btn:SetNormalFontObject("GameFontNormalSmall")
    btn:SetHighlightFontObject("GameFontHighlightSmall")
    btn:SetDisabledFontObject("GameFontDisableSmall")
    if btn.SetMotionScriptsWhileDisabled then
        btn:SetMotionScriptsWhileDisabled(true)
    end
    btn:SetText(text)
    btn._label = btn:GetFontString()
    btn:SetScript("OnClick", wrapClickSound(onClick, soundKey))
    return btn
end

---@param btn? SquawkerTabButton|SquawkerStyledButton
---@param active boolean
---@param labelText? string
function Widgets.SetTabActive(btn, active, labelText)
    if not btn then
        return
    end
    btn._isActive = active and true or false
    if btn._bg then
        Widgets.SetColor(btn._bg, btn._isActive and Theme.TAB_ACTIVE or Theme.TAB_IDLE)
    end
    if btn._accent then
        btn._accent:SetShown(btn._isActive)
    end
    if btn._label then
        if labelText ~= nil then
            btn._label:SetText(labelText)
        end
        if btn._isActive then
            btn._label:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
        else
            btn._label:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
        end
    end
end

---@param parent Frame
---@param labelText string
---@param onClick fun(self: SquawkerTabButton)
---@param opts? { width?: number, height?: number, fontObject?: string, sound?: string|false }
---@return SquawkerTabButton
function Widgets.CreateTabButton(parent, labelText, onClick, opts)
    opts = opts or {}
    local btn = CreateFrame("Button", nil, parent) --[[@as SquawkerTabButton]]
    if opts.width and opts.height then
        btn:SetSize(opts.width, opts.height)
    elseif opts.height then
        btn:SetHeight(opts.height)
    elseif opts.width then
        btn:SetWidth(opts.width)
    end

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

    local label = btn:CreateFontString(nil, "OVERLAY", opts.fontObject or "GameFontHighlightSmall")
    label:SetPoint("LEFT", btn, "LEFT", 2, 0)
    label:SetPoint("RIGHT", btn, "RIGHT", -2, 0)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(false)
    label:SetText(labelText or "")
    label:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
    btn._label = label
    btn._isActive = false

    btn:SetScript("OnEnter", function(self)
        if not self._isActive then
            Widgets.SetColor(self._bg, Theme.TAB_HOVER)
            self._label:SetTextColor(0.95, 0.94, 0.88)
        end
    end)
    btn:SetScript("OnLeave", function(self)
        Widgets.SetTabActive(self, self._isActive)
    end)
    local tabSound = "tab"
    if opts.sound ~= nil then
        tabSound = opts.sound
    end
    btn:SetScript("OnClick", wrapClickSound(onClick, tabSound))

    return btn
end

---@param parent Frame
---@param opts? { placeholder?: string, maxLetters?: integer, onEnter?: fun(text: string, editBox: EditBox), onEscape?: fun(editBox: EditBox), onChanged?: fun(text: string, userInput?: boolean), onBlur?: fun(text: string, editBox: EditBox) }
---@return SquawkerTextInput wrapper
function Widgets.CreateTextInput(parent, opts)
    opts = opts or {}
    local wrap = CreateFrame("Frame", nil, parent) --[[@as SquawkerTextInput]]
    Widgets.StylePanel(wrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    local editBox = CreateFrame("EditBox", nil, wrap)
    editBox:SetPoint("TOPLEFT", wrap, "TOPLEFT", 8, -2)
    editBox:SetPoint("BOTTOMRIGHT", wrap, "BOTTOMRIGHT", -8, 2)
    editBox:SetFontObject("GameFontHighlightSmall")
    editBox:SetAutoFocus(false)
    if opts.maxLetters then
        editBox:SetMaxLetters(opts.maxLetters)
    end

    local placeholderFS = wrap:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    placeholderFS:SetPoint("LEFT", wrap, "LEFT", 8, 0)
    placeholderFS:SetPoint("RIGHT", wrap, "RIGHT", -8, 0)
    placeholderFS:SetJustifyH("LEFT")
    placeholderFS:SetWordWrap(false)
    placeholderFS:SetText(opts.placeholder or "")

    editBox:SetScript("OnTextChanged", function(self, userInput)
        local txt = self:GetText() or ""
        placeholderFS:SetShown(txt == "")
        if opts.onChanged then
            opts.onChanged(txt, userInput)
        end
    end)
    editBox:SetScript("OnEscapePressed", function(self)
        if opts.onEscape then
            opts.onEscape(self)
        else
            self:ClearFocus()
        end
    end)
    editBox:SetScript("OnEnterPressed", function(self)
        if opts.onEnter then
            opts.onEnter(self:GetText() or "", self)
        else
            self:ClearFocus()
        end
    end)
    if opts.onBlur then
        editBox:SetScript("OnEditFocusLost", function(self)
            opts.onBlur(self:GetText() or "", self)
        end)
    end
    if ns.FocusGuard and ns.FocusGuard.Register then
        ns.FocusGuard.Register(editBox, { worldOnly = true })
    end

    wrap.editBox = editBox
    wrap.placeholder = placeholderFS
    function wrap:GetText()
        return editBox:GetText() or ""
    end
    function wrap:SetText(text)
        editBox:SetText(tostring(text or ""))
        placeholderFS:SetShown((editBox:GetText() or "") == "")
    end
    function wrap:SetFocus()
        editBox:SetFocus()
    end
    function wrap:ClearFocus()
        editBox:ClearFocus()
    end
    function wrap:HasFocus()
        return editBox:HasFocus()
    end
    function wrap:SetEnabled(enabled)
        if editBox.SetEnabled then
            editBox:SetEnabled(enabled)
        end
        wrap:SetAlpha(enabled and 1.0 or 0.55)
    end
    function wrap:HighlightText()
        editBox:HighlightText()
    end

    return wrap
end

---@param btn? SquawkerStyledButton
---@param enabled boolean
function Widgets.SetActionButtonEnabled(btn, enabled)
    if not btn then
        return
    end
    if enabled then
        if btn.Enable then
            btn:Enable()
        end
        btn:SetAlpha(1.0)
    else
        if btn.Disable then
            btn:Disable()
        end
        btn:SetAlpha(0.50)
    end
end

---@param parent Frame
---@param placeholder string
---@param onChanged fun(text: string)
---@param debounceSeconds? number
---@return SquawkerSearchBox
function Widgets.CreateSearchBox(parent, placeholder, onChanged, debounceSeconds)
    local box = CreateFrame("Frame", nil, parent) --[[@as SquawkerSearchBox]]
    Widgets.StylePanel(box, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    local searchIcon = box:CreateTexture(nil, "ARTWORK")
    searchIcon:SetSize(11, 11)
    searchIcon:SetPoint("LEFT", box, "LEFT", 6, 0)
    searchIcon:SetTexture(Theme.SEARCH_ICON_TEXTURE)
    searchIcon:SetVertexColor(0.75, 0.66, 0.46, 0.85)

    local clearBtn = CreateFrame("Button", nil, box)
    clearBtn:SetSize(18, 18)
    clearBtn:SetPoint("RIGHT", box, "RIGHT", -2, 0)
    clearBtn:Hide()

    local clearIcon = Widgets.CreateClearIconTexture(clearBtn, 11)
    clearIcon:SetPoint("CENTER", clearBtn, "CENTER", 0, 0)
    if clearIcon.SetVertexColor then
        clearIcon:SetVertexColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3], 0.90)
    end

    clearBtn:SetScript("OnEnter", function()
        if clearIcon.SetVertexColor then
            clearIcon:SetVertexColor(1, 0.85, 0.30, 1.0)
        end
    end)
    clearBtn:SetScript("OnLeave", function()
        if clearIcon.SetVertexColor then
            clearIcon:SetVertexColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3], 0.90)
        end
    end)

    local editBox = CreateFrame("EditBox", nil, box)
    editBox:SetPoint("TOPLEFT", box, "TOPLEFT", 21, -2)
    editBox:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -22, 2)
    editBox:SetFontObject("GameFontHighlightSmall")
    editBox:SetAutoFocus(false)
    editBox:SetMaxLetters(128)

    local placeholderFS = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    placeholderFS:SetPoint("LEFT", editBox, "LEFT", 0, 0)
    placeholderFS:SetPoint("RIGHT", box, "RIGHT", -6, 0)
    placeholderFS:SetJustifyH("LEFT")
    placeholderFS:SetWordWrap(false)
    placeholderFS:SetText(placeholder)
    placeholderFS:SetTextColor(0.56, 0.50, 0.40)

    local function syncVisuals(text)
        local hasText = (text ~= nil and text ~= "")
        placeholderFS:SetShown(not hasText)
        clearBtn:SetShown(hasText or (box._alwaysShowClear == true))
    end

    local delay = (debounceSeconds == nil) and 0.12 or debounceSeconds
    local changeToken = 0
    local lastDelivered = ""

    local function emitChanged(text, immediate)
        changeToken = changeToken + 1
        if immediate or delay <= 0 or text == "" or not (C_Timer and C_Timer.After) then
            if text ~= lastDelivered then
                lastDelivered = text
                onChanged(text)
            end
            return
        end
        local token = changeToken
        C_Timer.After(delay, function()
            if token ~= changeToken then
                return
            end
            if text ~= lastDelivered then
                lastDelivered = text
                onChanged(text)
            end
        end)
    end

    editBox:SetScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        syncVisuals(text)
        emitChanged(text, false)
    end)
    editBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    if ns.FocusGuard and ns.FocusGuard.Register then
        ns.FocusGuard.Register(editBox, { worldOnly = true })
    end
    editBox:SetScript("OnEnterPressed", function(self)
        emitChanged(self:GetText() or "", true)
        self:ClearFocus()
    end)
    editBox:SetScript("OnEditFocusGained", function()
        Widgets.SetBorderColor(box, Theme.BORDER_GOLD)
        searchIcon:SetVertexColor(1.0, 0.82, 0.0, 1.0)
    end)
    editBox:SetScript("OnEditFocusLost", function()
        Widgets.SetBorderColor(box, Theme.BORDER_SUBTLE)
        searchIcon:SetVertexColor(0.75, 0.66, 0.46, 0.85)
    end)

    clearBtn:SetScript("OnClick", function()
        editBox:SetText("")
        editBox:ClearFocus()
    end)

    box.editBox = editBox
    box.placeholder = placeholderFS
    box.clearBtn = clearBtn

    function box:SetPlaceholder(text)
        placeholderFS:SetText(text)
    end

    function box:Clear()
        editBox:SetText("")
        editBox:ClearFocus()
    end

    function box:GetText()
        return editBox:GetText() or ""
    end

    return box
end

---@param parent Frame
---@param height number
---@return Frame
function Widgets.CreateHeaderBar(parent, height)
    local header = CreateFrame("Frame", nil, parent)
    header:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -4)
    header:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -4, -4)
    header:SetHeight(height)

    local bg = header:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(header)
    bg:SetTexture(Theme.HEADER_BG_TEXTURE, "REPEAT", "REPEAT")
    if bg.SetHorizTile then
        bg:SetHorizTile(true)
    end
    if bg.SetVertTile then
        bg:SetVertTile(true)
    end
    bg:SetVertexColor(0.24, 0.19, 0.14, 0.95)

    local tint = header:CreateTexture(nil, "BACKGROUND", nil, 1)
    tint:SetAllPoints(header)
    Widgets.SetColor(tint, Theme.HEADER_BG)

    local sep = header:CreateTexture(nil, "ARTWORK")
    sep:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
    sep:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
    sep:SetHeight(1)
    Widgets.SetColor(sep, Theme.BORDER)

    return header
end

---@param targetFrame Frame
---@param onResizeStart? fun()
---@param onResizeStop? fun()
---@return Button
function Widgets.CreateResizeHandle(targetFrame, onResizeStart, onResizeStop)
    local handle = CreateFrame("Button", nil, targetFrame)
    handle:SetSize(14, 14)
    handle:SetPoint("BOTTOMRIGHT", targetFrame, "BOTTOMRIGHT", -3, 3)
    handle:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    handle:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    handle:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    handle:SetFrameLevel((targetFrame:GetFrameLevel() or 1) + 5)

    handle:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then
            if onResizeStart then
                onResizeStart()
            end
            targetFrame:StartSizing("BOTTOMRIGHT")
        end
    end)
    handle:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then
            targetFrame:StopMovingOrSizing()
            if onResizeStop then
                onResizeStop()
            end
        end
    end)

    Widgets.AttachTooltip(handle, "Resize", "Drag to resize Squawker.")
    return handle
end

---Creates subtle border and corner resize handles on all remaining edges/corners (TOP, BOTTOM, LEFT, RIGHT, TOPLEFT, TOPRIGHT, BOTTOMLEFT)
---so a large window can always be resized even when one edge is off-screen.
---@param targetFrame Frame
---@param onResizeStart? fun()
---@param onResizeStop? fun()
---@return { handles: table<string, Button>, SetShown: fun(self: table, shown: boolean), Hide: fun(self: table), Show: fun(self: table) }
function Widgets.CreateResizeEdges(targetFrame, onResizeStart, onResizeStop)
    local EDGE_THICKNESS = 6
    local CORNER_SIZE = 10
    local level = (targetFrame:GetFrameLevel() or 1) + 4
    local hoverColor = { Theme.BORDER_GOLD[1], Theme.BORDER_GOLD[2], Theme.BORDER_GOLD[3], 0.55 }
    local idleColor = { 0, 0, 0, 0 }

    ---@type table<string, Button>
    local handles = {}
    ---@type table<string, Texture>
    local highlights = {}

    ---@param point FramePoint
    ---@param setupFn fun(btn: Button, hl: Texture)
    local function makeEdge(point, setupFn)
        local btn = CreateFrame("Button", nil, targetFrame)
        btn:SetFrameLevel(level)
        btn:EnableMouse(true)

        local hl = btn:CreateTexture(nil, "OVERLAY")
        Widgets.SetColor(hl, idleColor)
        highlights[point] = hl
        setupFn(btn, hl)

        btn:SetScript("OnEnter", function(self)
            if not self:IsShown() then
                return
            end
            Widgets.SetColor(hl, hoverColor)
        end)
        btn:SetScript("OnLeave", function()
            Widgets.SetColor(hl, idleColor)
        end)
        btn:SetScript("OnMouseDown", function(self, button)
            if button == "LeftButton" and self:IsShown() then
                if onResizeStart then
                    onResizeStart()
                end
                targetFrame:StartSizing(point)
            end
        end)
        btn:SetScript("OnMouseUp", function(_, button)
            if button == "LeftButton" then
                targetFrame:StopMovingOrSizing()
                Widgets.SetColor(hl, idleColor)
                if onResizeStop then
                    onResizeStop()
                end
            end
        end)

        handles[point] = btn
    end

    makeEdge("TOP", function(btn, hl)
        btn:SetPoint("TOPLEFT", targetFrame, "TOPLEFT", CORNER_SIZE, 2)
        btn:SetPoint("TOPRIGHT", targetFrame, "TOPRIGHT", -CORNER_SIZE, 2)
        btn:SetHeight(EDGE_THICKNESS)
        hl:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, -2)
        hl:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, -2)
        hl:SetHeight(2)
    end)
    makeEdge("BOTTOM", function(btn, hl)
        btn:SetPoint("BOTTOMLEFT", targetFrame, "BOTTOMLEFT", CORNER_SIZE, -2)
        btn:SetPoint("BOTTOMRIGHT", targetFrame, "BOTTOMRIGHT", -16, -2)
        btn:SetHeight(EDGE_THICKNESS)
        hl:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 2)
        hl:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 2)
        hl:SetHeight(2)
    end)
    makeEdge("LEFT", function(btn, hl)
        btn:SetPoint("TOPLEFT", targetFrame, "TOPLEFT", -2, -CORNER_SIZE)
        btn:SetPoint("BOTTOMLEFT", targetFrame, "BOTTOMLEFT", -2, CORNER_SIZE)
        btn:SetWidth(EDGE_THICKNESS)
        hl:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, 0)
        hl:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 2, 0)
        hl:SetWidth(2)
    end)
    makeEdge("RIGHT", function(btn, hl)
        btn:SetPoint("TOPRIGHT", targetFrame, "TOPRIGHT", 2, -CORNER_SIZE)
        btn:SetPoint("BOTTOMRIGHT", targetFrame, "BOTTOMRIGHT", 2, 16)
        btn:SetWidth(EDGE_THICKNESS)
        hl:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -2, 0)
        hl:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 0)
        hl:SetWidth(2)
    end)
    makeEdge("TOPLEFT", function(btn, hl)
        btn:SetSize(CORNER_SIZE, CORNER_SIZE)
        btn:SetPoint("TOPLEFT", targetFrame, "TOPLEFT", -2, 2)
        hl:SetAllPoints(btn)
    end)
    makeEdge("TOPRIGHT", function(btn, hl)
        btn:SetSize(8, 8)
        btn:SetPoint("TOPRIGHT", targetFrame, "TOPRIGHT", 2, 2)
        hl:SetAllPoints(btn)
    end)
    makeEdge("BOTTOMLEFT", function(btn, hl)
        btn:SetSize(CORNER_SIZE, CORNER_SIZE)
        btn:SetPoint("BOTTOMLEFT", targetFrame, "BOTTOMLEFT", -2, -2)
        hl:SetAllPoints(btn)
    end)

    local group = { handles = handles }
    function group:SetShown(shown)
        for point, btn in pairs(handles) do
            if not shown and highlights[point] then
                Widgets.SetColor(highlights[point], idleColor)
            end
            btn:SetShown(shown)
        end
    end
    function group:Hide()
        self:SetShown(false)
    end
    function group:Show()
        self:SetShown(true)
    end
    return group
end

---@param parent Frame
---@param width? number
---@param onScroll? fun(ratio: number)
---@return SquawkerScrollbarTrack
function Widgets.CreateScrollbar(parent, width, onScroll)
    local barWidth = width or 6
    ---@type SquawkerScrollbarTrack
    local track = CreateFrame("Frame", nil, parent) --[[@as SquawkerScrollbarTrack]]
    track:SetWidth(barWidth)
    track:EnableMouse(true)
    track:SetHitRectInsets(-4, -2, 0, 0)

    local trackBg = track:CreateTexture(nil, "BACKGROUND")
    trackBg:SetAllPoints(track)
    Widgets.SetColor(trackBg, Theme.SCROLL_TRACK)

    local thumb = track:CreateTexture(nil, "OVERLAY")
    thumb:SetWidth(barWidth)
    Widgets.SetColor(thumb, Theme.SCROLL_THUMB)

    track._thumb = thumb
    track._onScroll = onScroll
    track._dragging = false
    track._dragOffset = 0
    track._lastRatio = nil

    local function applyDragPosition()
        if not track._onScroll then
            return
        end
        local trackTop = track:GetTop()
        local trackHeight = track:GetHeight()
        local thumbHeight = thumb:GetHeight()
        if not trackTop or not trackHeight or not thumbHeight then
            return
        end
        local travel = trackHeight - thumbHeight
        if travel <= 0 then
            if track._lastRatio ~= 0 then
                track._lastRatio = 0
                track._onScroll(0)
            end
            return
        end
        local _, cursorY = GetCursorPosition()
        local scale = track:GetEffectiveScale()
        if scale and scale > 0 then
            cursorY = cursorY / scale
        end
        local desiredThumbTop = cursorY + (track._dragOffset or 0)
        local ratio = math.max(0, math.min(1, (trackTop - desiredThumbTop) / travel))
        if track._lastRatio ~= nil and math.abs(ratio - track._lastRatio) < 1e-4 then
            return
        end
        track._lastRatio = ratio
        track._onScroll(ratio)
    end

    track:SetScript("OnEnter", function()
        Widgets.SetColor(thumb, Theme.SCROLL_THUMB_HOVER)
    end)
    track:SetScript("OnLeave", function()
        if not track._dragging then
            Widgets.SetColor(thumb, Theme.SCROLL_THUMB)
        end
    end)
    track:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or not track._onScroll then
            return
        end
        local _, cursorY = GetCursorPosition()
        local scale = track:GetEffectiveScale()
        if scale and scale > 0 then
            cursorY = cursorY / scale
        end
        local thumbTop = thumb:GetTop()
        local thumbBottom = thumb:GetBottom()
        local thumbHeight = thumb:GetHeight() or 20

        if thumbTop and thumbBottom and cursorY <= thumbTop and cursorY >= thumbBottom then
            track._dragOffset = thumbTop - cursorY
        else
            track._dragOffset = thumbHeight * 0.5
        end

        track._dragging = true
        track._lastRatio = nil
        Widgets.SetColor(thumb, Theme.SCROLL_THUMB_HOVER)
        applyDragPosition()
        track:SetScript("OnUpdate", applyDragPosition)
    end)
    track:SetScript("OnMouseUp", function(_, button)
        if button ~= "LeftButton" then
            return
        end
        track._dragging = false
        track:SetScript("OnUpdate", nil)
        if track:IsMouseOver() then
            Widgets.SetColor(thumb, Theme.SCROLL_THUMB_HOVER)
        else
            Widgets.SetColor(thumb, Theme.SCROLL_THUMB)
        end
    end)
    track:SetScript("OnHide", function()
        track._dragging = false
        track:SetScript("OnUpdate", nil)
        Widgets.SetColor(thumb, Theme.SCROLL_THUMB)
    end)

    track:Hide()
    return track
end

---@param track? SquawkerScrollbarTrack
---@param visibleSpan number
---@param totalSpan number
---@param currentOffset number
function Widgets.UpdateScrollbar(track, visibleSpan, totalSpan, currentOffset)
    if not track or not track._thumb then
        return
    end
    local maxOffset = totalSpan - visibleSpan
    if maxOffset <= 0.5 then
        track:Hide()
        return
    end

    track:Show()
    local trackHeight = track:GetHeight()
    if not trackHeight or trackHeight <= 0 then
        return
    end
    local thumbHeight = math.min(trackHeight, math.max(20, math.floor(trackHeight * (visibleSpan / totalSpan))))
    local ratio = math.max(0, math.min(1, currentOffset / maxOffset))
    local yOffset = math.max(0, math.floor((trackHeight - thumbHeight) * ratio))

    track._thumb:SetHeight(thumbHeight)
    track._thumb:ClearAllPoints()
    track._thumb:SetPoint("TOP", track, "TOP", 0, -yOffset)
end

local atlasExistsCache = {}
local FACTION_ATLAS_CANDIDATES = {
    Alliance = { "alliance_icon_and_flag-dynamicIcon", "MountJournalIcons-Alliance" },
    Horde = { "horde_icon_and_flag-dynamicIcon", "MountJournalIcons-Horde" },
}
local FAVORITE_ATLAS_CANDIDATES = { "auctionhouse-icon-favorite", "PetJournal-FavoritesIcon" }
local BNET_ATLAS_CANDIDATES = { "UI-ChatIcon-Battlenet", "Battlenet-ClientIcon-App" }

---@param atlasName string
---@return boolean
local function atlasExists(atlasName)
    local cached = atlasExistsCache[atlasName]
    if cached ~= nil then
        return cached
    end
    local exists = false
    if C_Texture and C_Texture.GetAtlasExists then
        exists = C_Texture.GetAtlasExists(atlasName) and true or false
    end
    atlasExistsCache[atlasName] = exists
    return exists
end

---@param texture Texture
---@param classFile? string
---@return boolean
function Widgets.SetClassIcon(texture, classFile)
    if not classFile then
        return false
    end
    local atlas = "classicon-" .. classFile:lower()
    if atlasExists(atlas) then
        texture:SetTexCoord(0, 1, 0, 1)
        texture:SetAtlas(atlas, false)
        return true
    end
    local coords = ns.CLASSIC_CLASS_TCOORDS[classFile]
    if coords then
        texture:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
        texture:SetTexCoord(coords[1] + 0.02, coords[2] - 0.02, coords[3] + 0.02, coords[4] - 0.02)
        return true
    end
    return false
end

local ROLE_ATLAS_CANDIDATES = {
    TANK = { "roleicon-tiny-tank", "groupfinder-icon-role-large-tank", "UI-LFG-RoleIcon-Tank-Micro" },
    HEALER = { "roleicon-tiny-healer", "groupfinder-icon-role-large-healer", "UI-LFG-RoleIcon-Healer-Micro" },
    DAMAGER = { "roleicon-tiny-dps", "groupfinder-icon-role-large-dps", "UI-LFG-RoleIcon-DPS-Micro" },
}

-- Pixel coordinates inside Interface\LFGFrame\UI-LFG-ICON-PORTRAITROLES (64x64)
local ROLE_FALLBACK_TEX = {
    TANK = "0:19:22:41",
    HEALER = "20:39:1:20",
    DAMAGER = "20:39:22:41",
}

local roleIconCache = {}

---Returns an inline WoW role icon markup string (`|A:...|a` or `|T...|t`) for TANK/HEALER/DAMAGER.
---@param role? string
---@param size? integer
---@return string
function Widgets.FormatRoleIcon(role, size)
    if role ~= "TANK" and role ~= "HEALER" and role ~= "DAMAGER" then
        return ""
    end
    local sz = size or 14
    local cacheKey = role .. ":" .. tostring(sz)
    local cached = roleIconCache[cacheKey]
    if cached ~= nil then
        return cached
    end

    if C_Texture and C_Texture.GetAtlasInfo then
        local candidates = ROLE_ATLAS_CANDIDATES[role]
        for i = 1, #candidates do
            local ok, info = pcall(C_Texture.GetAtlasInfo, candidates[i])
            if ok and info and info.width and info.height and info.width > 0 and info.height > 0 then
                local w = math.floor((info.width / info.height) * sz + 0.5)
                local markup = string.format("|A:%s:%d:%d:0:-1|a", candidates[i], sz, w)
                roleIconCache[cacheKey] = markup
                return markup
            end
        end
    end

    local coords = ROLE_FALLBACK_TEX[role]
    local markup = string.format("|TInterface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES:%d:%d:0:-1:64:64:%s|t", sz, sz, coords)
    roleIconCache[cacheKey] = markup
    return markup
end

---@param texture Texture
---@param raceFile? string
---@param sex? integer
---@param fallbackClassFile? string
function Widgets.SetRacePortrait(texture, raceFile, sex, fallbackClassFile)
    if raceFile then
        local gender = (sex == 3) and "female" or "male"
        local atlasKey = ns.RACE_ATLAS_KEYS[raceFile] or raceFile:lower()
        local atlas = "raceicon-" .. atlasKey .. "-" .. gender
        if atlasExists(atlas) then
            texture:SetTexCoord(0, 1, 0, 1)
            texture:SetAtlas(atlas, false)
            return
        end

        local genderCoords = ns.CLASSIC_RACE_TCOORDS[gender]
        local coords = genderCoords and genderCoords[raceFile]
        if coords then
            texture:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Races")
            texture:SetTexCoord(coords[1] + 0.005, coords[2] - 0.005, coords[3] + 0.01, coords[4] - 0.01)
            return
        end
    end

    if Widgets.SetClassIcon(texture, fallbackClassFile) then
        return
    end

    texture:SetTexture(ns.Config.ICON_PATH)
    texture:SetTexCoord(0, 1, 0, 1)
end

---@param texture Texture
---@param faction? SquawkerFaction
---@return boolean
function Widgets.SetFactionIcon(texture, faction)
    if not faction then
        return false
    end

    local candidates = FACTION_ATLAS_CANDIDATES[faction]

    if candidates then
        for i = 1, #candidates do
            if atlasExists(candidates[i]) then
                texture:SetTexCoord(0, 1, 0, 1)
                texture:SetAtlas(candidates[i], false)
                return true
            end
        end
    end

    local fallback = ns.FACTION_FALLBACK_ICONS[faction]
    if fallback then
        texture:SetTexture(fallback)
        texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        return true
    end
    return false
end

---@param texture Texture
---@param isBNet? boolean
function Widgets.SetFriendIcon(texture, isBNet)
    if isBNet then
        local bnetCandidates = BNET_ATLAS_CANDIDATES
        for i = 1, #bnetCandidates do
            if atlasExists(bnetCandidates[i]) then
                texture:SetTexCoord(0, 1, 0, 1)
                texture:SetAtlas(bnetCandidates[i], false)
                texture:SetVertexColor(1, 1, 1, 1)
                return
            end
        end
    end
    local candidates = FAVORITE_ATLAS_CANDIDATES
    for i = 1, #candidates do
        if atlasExists(candidates[i]) then
            texture:SetTexCoord(0, 1, 0, 1)
            texture:SetAtlas(candidates[i], false)
            if isBNet then
                texture:SetVertexColor(0.38, 0.82, 1.00, 1.0)
            else
                texture:SetVertexColor(0.38, 0.94, 0.56, 1.0)
            end
            return
        end
    end
    texture:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
    texture:SetTexCoord(0, 1, 0, 1)
    if isBNet then
        texture:SetVertexColor(0.38, 0.82, 1.00, 1.0)
    else
        texture:SetVertexColor(0.38, 0.94, 0.56, 1.0)
    end
end

---Creates a gold section title with a full-width horizontal divider underneath.
---@param parent Frame
---@param yOffset number
---@param title string
---@param insetX? number
---@param lineColor? number[]
---@return number nextY
function Widgets.CreateSectionHeader(parent, yOffset, title, insetX, lineColor)
    local pad = insetX or 14
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", pad, -yOffset)
    fs:SetText(title)
    fs:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])

    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", pad, -(yOffset + 15))
    line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -pad, -(yOffset + 15))
    line:SetHeight(1)
    Widgets.SetColor(line, lineColor or Theme.BORDER_SUBTLE)

    return yOffset + 22
end

---Creates a styled primary or secondary dialog action button (28px tall).
---@param parent Frame
---@param label string
---@param isPrimary boolean
---@param onClick fun()
---@return SquawkerStyledButton
function Widgets.CreateDialogButton(parent, label, isPrimary, onClick)
    local btn = CreateFrame("Button", nil, parent) --[[@as SquawkerStyledButton]]
    btn:SetHeight(28)
    local normalBg = isPrimary and Theme.TAB_ACTIVE or Theme.CONTROL_BG
    local hoverBg = isPrimary and { 0.34, 0.16, 0.10, 0.98 } or Theme.CONTROL_HOVER
    local border = isPrimary and Theme.BORDER_GOLD or Theme.BORDER
    Widgets.StylePanel(btn, normalBg, border)

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
    fs:SetText(label)
    local tc = isPrimary and Theme.TEXT_GOLD or Theme.TEXT_PARCHMENT
    fs:SetTextColor(tc[1], tc[2], tc[3])
    btn._label = fs

    btn:SetScript("OnEnter", function(self)
        Widgets.SetColor(self._bg, hoverBg)
    end)
    btn:SetScript("OnLeave", function(self)
        Widgets.SetColor(self._bg, normalBg)
    end)
    btn:SetScript("OnClick", function()
        Util.PlayUISound("click")
        onClick()
    end)
    return btn
end

---Creates a movable DIALOG-strata modal window with a draggable gold title bar, close button, Esc registration, and close sound.
---@param opts { name: string, width: number, height: number, title?: string, yOffset?: number, onClose: fun() }
---@return Frame frame, Frame header, FontString titleFS
function Widgets.CreateModalDialog(opts)
    local frame = Widgets.CreateWowFrame(opts.name, UIParent, Theme.BORDER_GOLD)
    frame:SetSize(opts.width, opts.height)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, opts.yOffset or 80)
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)

    local header = Widgets.CreateHeaderBar(frame, 24)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() frame:StartMoving() end)
    header:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)

    local titleFS = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleFS:SetPoint("LEFT", header, "LEFT", 8, 0)
    if opts.title then
        titleFS:SetText(opts.title)
    end
    titleFS:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])

    local closeBtn = Widgets.CreateCloseButton(header, opts.onClose)
    closeBtn:SetPoint("RIGHT", header, "RIGHT", -3, 0)

    frame:Hide()
    frame:SetScript("OnHide", function()
        Util.PlayUISound("close")
    end)
    Widgets.RegisterEscClosable(opts.name)
    return frame, header, titleFS
end

local promptDialog = {
    frame = nil,
    titleFS = nil,
    editBox = nil,
    okBtn = nil,
    onSubmit = nil,
}

function Widgets.HidePromptDialog()
    if promptDialog.frame then
        if promptDialog.editBox then
            promptDialog.editBox:ClearFocus()
        end
        promptDialog.onSubmit = nil
        promptDialog.frame:Hide()
    end
end

---@param title string
---@param initialText? string
---@param okLabel? string
---@param onSubmit fun(text: string)
function Widgets.ShowPromptDialog(title, initialText, okLabel, onSubmit)
    if not promptDialog.frame then
        local frame, _, titleFS = Widgets.CreateModalDialog({
            name = "SquawkerPromptDialog",
            width = 320,
            height = 108,
            yOffset = 90,
            onClose = Widgets.HidePromptDialog,
        })
        promptDialog.titleFS = titleFS

        local inputWrap = CreateFrame("Frame", nil, frame)
        inputWrap:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -34)
        inputWrap:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -34)
        inputWrap:SetHeight(24)
        Widgets.StylePanel(inputWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

        local editBox = CreateFrame("EditBox", nil, inputWrap)
        editBox:SetPoint("TOPLEFT", inputWrap, "TOPLEFT", 6, -2)
        editBox:SetPoint("BOTTOMRIGHT", inputWrap, "BOTTOMRIGHT", -6, 2)
        editBox:SetFontObject("GameFontHighlightSmall")
        editBox:SetAutoFocus(false)
        editBox:SetMaxLetters(200)
        editBox:SetScript("OnEscapePressed", Widgets.HidePromptDialog)
        editBox:SetScript("OnEnterPressed", function(self)
            local cb = promptDialog.onSubmit
            local val = self:GetText() or ""
            Widgets.HidePromptDialog()
            if cb then
                cb(val)
            end
        end)
        promptDialog.editBox = editBox

        local cancelBtn = Widgets.CreateActionButton(frame, "Cancel", Widgets.HidePromptDialog, false)
        cancelBtn:SetSize(74, 22)
        cancelBtn:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 12)

        local okBtn = Widgets.CreateActionButton(frame, "Save", function()
            local cb = promptDialog.onSubmit
            local val = promptDialog.editBox and (promptDialog.editBox:GetText() or "") or ""
            Widgets.HidePromptDialog()
            if cb then
                cb(val)
            end
        end, false)
        okBtn:SetSize(74, 22)
        okBtn:SetPoint("RIGHT", cancelBtn, "LEFT", -6, 0)
        promptDialog.okBtn = okBtn
        promptDialog.frame = frame
    end

    promptDialog.onSubmit = onSubmit
    promptDialog.titleFS:SetText(title or "Edit")
    if promptDialog.okBtn and promptDialog.okBtn._label then
        promptDialog.okBtn._label:SetText(okLabel or "Save")
    end
    local wasShown = promptDialog.frame:IsShown()
    promptDialog.frame:Show()
    promptDialog.frame:Raise()
    if not wasShown then
        Util.PlayUISound("open")
    end
    promptDialog.editBox:SetText(tostring(initialText or ""))
    promptDialog.editBox:SetFocus()
    promptDialog.editBox:HighlightText()
end

local multilinePromptDialog = {
    frame = nil,
    titleFS = nil,
    scrollFrame = nil,
    editBox = nil,
    countFS = nil,
    okBtn = nil,
    onSubmit = nil,
    maxLetters = 500,
}

function Widgets.HideMultilinePromptDialog()
    if multilinePromptDialog.frame then
        if multilinePromptDialog.editBox then
            multilinePromptDialog.editBox:ClearFocus()
        end
        multilinePromptDialog.onSubmit = nil
        multilinePromptDialog.frame:Hide()
    end
end

---@param title string
---@param initialText? string
---@param okLabel? string
---@param onSubmit fun(text: string)
---@param maxLetters? integer
function Widgets.ShowMultilinePromptDialog(title, initialText, okLabel, onSubmit, maxLetters)
    local limit = (type(maxLetters) == "number" and maxLetters > 0) and maxLetters or 500
    if not multilinePromptDialog.frame then
        local frame, _, titleFS = Widgets.CreateModalDialog({
            name = "SquawkerMultilinePromptDialog",
            width = 380,
            height = 230,
            yOffset = 60,
            onClose = Widgets.HideMultilinePromptDialog,
        })
        multilinePromptDialog.titleFS = titleFS

        local inputWrap = CreateFrame("Frame", nil, frame)
        inputWrap:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -34)
        inputWrap:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 44)
        Widgets.StylePanel(inputWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

        local scrollFrame = CreateFrame("ScrollFrame", nil, inputWrap)
        scrollFrame:SetPoint("TOPLEFT", inputWrap, "TOPLEFT", 6, -6)
        scrollFrame:SetPoint("BOTTOMRIGHT", inputWrap, "BOTTOMRIGHT", -6, 6)
        scrollFrame:EnableMouseWheel(true)
        multilinePromptDialog.scrollFrame = scrollFrame

        local editBox = CreateFrame("EditBox", nil, scrollFrame)
        editBox:SetWidth(340)
        editBox:SetHeight(140)
        editBox:SetFontObject("GameFontHighlightSmall")
        editBox:SetMultiLine(true)
        editBox:SetAutoFocus(false)
        editBox:SetMaxLetters(limit)
        editBox:SetScript("OnEscapePressed", Widgets.HideMultilinePromptDialog)
        editBox:SetScript("OnTextChanged", function(self)
            local txt = self:GetText() or ""
            if multilinePromptDialog.countFS then
                multilinePromptDialog.countFS:SetText(string.format("%d/%d", #txt, multilinePromptDialog.maxLetters))
            end
        end)
        scrollFrame:SetScrollChild(editBox)
        scrollFrame:SetScript("OnMouseDown", function()
            editBox:SetFocus()
        end)
        scrollFrame:SetScript("OnMouseWheel", function(self, delta)
            local cur = self:GetVerticalScroll() or 0
            local nextVal = math.max(0, cur - (delta * 24))
            self:SetVerticalScroll(nextVal)
        end)
        multilinePromptDialog.editBox = editBox

        local countFS = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        countFS:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 16)
        multilinePromptDialog.countFS = countFS

        local cancelBtn = Widgets.CreateActionButton(frame, "Cancel", Widgets.HideMultilinePromptDialog, false)
        cancelBtn:SetSize(74, 22)
        cancelBtn:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 12)

        local okBtn = Widgets.CreateActionButton(frame, "Save", function()
            local cb = multilinePromptDialog.onSubmit
            local val = multilinePromptDialog.editBox and (multilinePromptDialog.editBox:GetText() or "") or ""
            Widgets.HideMultilinePromptDialog()
            if cb then
                cb(val)
            end
        end, false)
        okBtn:SetSize(74, 22)
        okBtn:SetPoint("RIGHT", cancelBtn, "LEFT", -6, 0)
        multilinePromptDialog.okBtn = okBtn
        multilinePromptDialog.frame = frame
    end

    multilinePromptDialog.maxLetters = limit
    multilinePromptDialog.editBox:SetMaxLetters(limit)
    multilinePromptDialog.onSubmit = onSubmit
    multilinePromptDialog.titleFS:SetText(title or "Edit")
    if multilinePromptDialog.okBtn and multilinePromptDialog.okBtn._label then
        multilinePromptDialog.okBtn._label:SetText(okLabel or "Save")
    end
    local wasShown = multilinePromptDialog.frame:IsShown()
    multilinePromptDialog.frame:Show()
    multilinePromptDialog.frame:Raise()
    if not wasShown then
        Util.PlayUISound("open")
    end
    local initStr = tostring(initialText or "")
    multilinePromptDialog.editBox:SetText(initStr)
    if multilinePromptDialog.countFS then
        multilinePromptDialog.countFS:SetText(string.format("%d/%d", #initStr, limit))
    end
    if multilinePromptDialog.scrollFrame then
        multilinePromptDialog.scrollFrame:SetVerticalScroll(0)
    end
    multilinePromptDialog.editBox:SetFocus()
end

---Renders a row's reaction pills inside `bar`, pooling pill buttons in `pills`.
---@param bar Frame
---@param pills SquawkerReactionPill[]
---@param summaries SquawkerReactionSummary[]?
---@param onToggle fun(reactionId: string)
---@return boolean shown
function Widgets.RenderReactionPills(bar, pills, summaries, onToggle)
    if type(summaries) ~= "table" or #summaries == 0 then
        bar:Hide()
        for i = 1, #pills do
            pills[i]:Hide()
        end
        return false
    end

    local x = 0
    for i = 1, #summaries do
        local s = summaries[i]
        local pill = pills[i]
        if not pill then
            pill = CreateFrame("Button", nil, bar) --[[@as SquawkerReactionPill]]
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
                if self.reactionId and self._onToggle then
                    Util.PlayUISound("click")
                    self._onToggle(self.reactionId)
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
            pills[i] = pill
        end

        pill._onToggle = onToggle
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
        pill:SetPoint("LEFT", bar, "LEFT", x, 0)
        pill:Show()
        x = x + pillW + 4
    end

    for i = #summaries + 1, #pills do
        pills[i]:Hide()
    end

    bar:Show()
    return true
end

---@class SquawkerGroupHeaderFrame: Frame
---@field _label FontString

---Gets or creates a pooled gold-labeled group header frame inside `parent`.
---@param pool SquawkerGroupHeaderFrame[]
---@param parent Frame
---@param idx integer
---@param height? number
---@return SquawkerGroupHeaderFrame
function Widgets.GetOrCreateGroupHeader(pool, parent, idx, height)
    local h = pool[idx]
    if h then
        return h
    end
    h = CreateFrame("Frame", nil, parent) --[[@as SquawkerGroupHeaderFrame]]
    h:SetHeight(height or 22)
    local bg = h:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(h)
    bg:SetColorTexture(0.14, 0.11, 0.08, 0.65)
    local label = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", h, "LEFT", 8, 0)
    label:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    h._label = label
    pool[idx] = h
    return h
end

---Computes the adaptive horizontal sidebar width shared by Chat and Social views.
---@param bodyW? number
---@return integer
function Widgets.ComputeHorizontalSidebarWidth(bodyW)
    local Layout = ns.Layout
    local baseW = (Layout and Layout.CHAT_SIDEBAR_WIDTH) or 160
    local maxW = (Layout and Layout.CHAT_SIDEBAR_MAX_WIDTH) or 240
    local w = (type(bodyW) == "number" and bodyW > 0) and bodyW or ((Layout and Layout.CHAT_WIDTH or 560) - 20)
    if w >= 880 then
        return math.max(baseW, math.min(maxW, math.floor(w * 0.20 + 0.5)))
    end
    return baseW
end

---Returns the font size used for sidebar navigation rows, tracking the user's chat font size.
---@return integer
function Widgets.GetSidebarFontSize()
    local chatSize = (ns.Store and ns.Store.GetChatFontSize and ns.Store.GetChatFontSize()) or 12
    return math.max(11, math.min(14, chatSize - 1))
end

---Styles and sizes a sidebar unread/alert pill badge to match the Chat side nav.
---@param badgeFrame Frame
---@param badgeBg Texture
---@param badge FontString
---@param count integer
---@param kind? "channel"|"dm"|"bnet"|"party"
function Widgets.ApplySidebarPillBadge(badgeFrame, badgeBg, badge, count, kind)
    if kind == "bnet" then
        badgeBg:SetColorTexture(0.10, 0.34, 0.58, 0.90)
        badge:SetTextColor(0.86, 0.95, 1.00)
    elseif kind == "dm" then
        badgeBg:SetColorTexture(0.48, 0.14, 0.40, 0.90)
        badge:SetTextColor(1.00, 0.86, 0.96)
    elseif kind == "party" then
        badgeBg:SetColorTexture(0.20, 0.28, 0.56, 0.90)
        badge:SetTextColor(0.88, 0.92, 1.00)
    else
        badgeBg:SetColorTexture(0.48, 0.32, 0.08, 0.88)
        badge:SetTextColor(1.00, 0.88, 0.56)
    end
    local badgeText = (count > 99) and "99+" or tostring(count)
    badge:SetText(badgeText)
    local textW = badge:GetStringWidth() or 10
    badgeFrame:SetWidth(math.max(18, math.ceil(textW) + 9))
end
