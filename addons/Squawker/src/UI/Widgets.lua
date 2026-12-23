---@type string, SquawkerNS
local _, ns = ...

local Theme = ns.Theme
local Util = ns.Util
local Safe = POBCore.Safe
local Shared = _G["POBUI"].Widgets

---@class SquawkerWidgets: POBUIWidgets
local Widgets = setmetatable({}, { __index = Shared })
ns.Widgets = Widgets

-- Squawker-configured shared context menu & prompt dialogs
local contextMenu = Shared.CreateContextMenuController({
    namePrefix = "SquawkerContextMenu",
    playSound = Util.PlayUISound,
})
Widgets.ShowContextMenu = contextMenu.Show
Widgets.ShowSelectMenu = contextMenu.ShowSelect
Widgets.HideContextMenu = contextMenu.Hide
Widgets.IsContextMenuShown = contextMenu.IsShown

local promptDialog = Shared.CreatePromptDialog({
    name = "SquawkerPromptDialog",
    playSound = Util.PlayUISound,
})
Widgets.ShowPromptDialog = promptDialog.Show
Widgets.HidePromptDialog = promptDialog.Hide

local multilinePromptDialog = Shared.CreateMultilinePromptDialog({
    name = "SquawkerMultilinePromptDialog",
    playSound = Util.PlayUISound,
})
Widgets.ShowMultilinePromptDialog = multilinePromptDialog.Show
Widgets.HideMultilinePromptDialog = multilinePromptDialog.Hide

---@param editBox EditBox
local function registerFocusGuard(editBox)
    if ns.FocusGuard and ns.FocusGuard.Register then
        ns.FocusGuard.Register(editBox, { worldOnly = true })
    end
end

---@param parent Frame
---@param opts? SquawkerScrollPaneOpts
---@return ScrollFrame scroll, Frame child, SquawkerScrollbarTrack track, fun(contentHeight: number): number updateFn
function Widgets.CreateScrollPane(parent, opts)
    local merged = {}
    if opts then
        for k, v in pairs(opts) do
            merged[k] = v
        end
    end
    local prevBefore = merged.onBeforeScroll
    merged.onBeforeScroll = function()
        if Widgets.IsContextMenuShown() then
            Widgets.HideContextMenu()
        end
        if prevBefore then
            prevBefore()
        end
    end
    return Shared.CreateScrollPane(parent, merged)
end

---@param parent Frame
---@param symbol string
---@param hoverColor? SquawkerRGBA
---@param onClick fun(self: SquawkerStyledButton, button?: string)
---@param soundKey? string|false
---@return SquawkerStyledButton
function Widgets.CreateTitleButton(parent, symbol, hoverColor, onClick, soundKey)
    return Shared.CreateTitleButton(parent, symbol, hoverColor, onClick, soundKey, Util.PlayUISound) --[[@as SquawkerStyledButton]]
end

---@param parent Frame
---@param onClick fun()
---@param soundKey? string|false
---@return SquawkerStyledButton
function Widgets.CreateCloseButton(parent, onClick, soundKey)
    return Shared.CreateCloseButton(parent, onClick, soundKey, Util.PlayUISound) --[[@as SquawkerStyledButton]]
end

---@param parent Frame
---@param texturePath string
---@param hoverColor? SquawkerRGBA
---@param onClick fun(self: SquawkerStyledButton, button?: string)
---@param soundKey? string|false
---@return SquawkerStyledButton
function Widgets.CreateTitleIconButton(parent, texturePath, hoverColor, onClick, soundKey)
    return Shared.CreateTitleIconButton(parent, texturePath, hoverColor, onClick, soundKey, Util.PlayUISound) --[[@as SquawkerStyledButton]]
end

---@param parent Frame
---@param text string
---@param onClick fun(self: SquawkerStyledButton, button?: string)
---@param soundKey? string|false
---@return SquawkerStyledButton
function Widgets.CreateActionButton(parent, text, onClick, soundKey)
    return Shared.CreateActionButton(parent, text, onClick, soundKey, Util.PlayUISound) --[[@as SquawkerStyledButton]]
end

---@param parent Frame
---@param labelText string
---@param onClick fun(self: SquawkerTabButton)
---@param opts? { width?: number, height?: number, fontObject?: string, sound?: string|false }
---@return SquawkerTabButton
function Widgets.CreateTabButton(parent, labelText, onClick, opts)
    local merged = { playSound = Util.PlayUISound }
    if opts then
        for k, v in pairs(opts) do
            merged[k] = v
        end
    end
    return Shared.CreateTabButton(parent, labelText, onClick, merged) --[[@as SquawkerTabButton]]
end

---@param parent Frame
---@param opts? { placeholder?: string, maxLetters?: integer, onEnter?: fun(text: string, editBox: EditBox), onEscape?: fun(editBox: EditBox), onChanged?: fun(text: string, userInput?: boolean), onBlur?: fun(text: string, editBox: EditBox) }
---@return SquawkerTextInput wrapper
function Widgets.CreateTextInput(parent, opts)
    local merged = { registerFocusGuard = registerFocusGuard }
    if opts then
        for k, v in pairs(opts) do
            merged[k] = v
        end
    end
    return Shared.CreateTextInput(parent, merged)
end

---@param parent Frame
---@param placeholder string
---@param onChanged fun(text: string)
---@param debounceSeconds? number
---@return SquawkerSearchBox
function Widgets.CreateSearchBox(parent, placeholder, onChanged, debounceSeconds)
    return Shared.CreateSearchBox(parent, placeholder, onChanged, debounceSeconds, {
        registerFocusGuard = registerFocusGuard,
    })
end

---@param targetFrame Frame
---@param onResizeStart? fun()
---@param onResizeStop? fun()
---@return Button
function Widgets.CreateResizeHandle(targetFrame, onResizeStart, onResizeStop)
    return Shared.CreateResizeHandle(targetFrame, onResizeStart, onResizeStop, "Drag to resize Squawker.")
end

---@param parent Frame
---@param label string
---@param isPrimary boolean
---@param onClick fun()
---@return SquawkerStyledButton
function Widgets.CreateDialogButton(parent, label, isPrimary, onClick)
    return Shared.CreateDialogButton(parent, label, isPrimary, onClick, Util.PlayUISound) --[[@as SquawkerStyledButton]]
end

---@param opts { name: string, width: number, height: number, title?: string, yOffset?: number, onClose: fun() }
---@return Frame frame, Frame header, FontString titleFS
function Widgets.CreateModalDialog(opts)
    local merged = { playSound = Util.PlayUISound }
    for k, v in pairs(opts) do
        merged[k] = v
    end
    return Shared.CreateModalDialog(merged)
end

-- Squawker-specific widgets below (chat fonts, compose history, link insertion, hyperlinks, race/class/faction icons, reactions, sidebar)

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
        if Safe.IsSecret(linkText) or type(linkText) ~= "string" or linkText == "" then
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

local hookedDCF = nil
local capturedEnterHooks = {}
local capturedLeaveHooks = {}

---Captures `DEFAULT_CHAT_FRAME:HookScript("OnHyperlinkEnter"|"OnHyperlinkLeave", fn)` callbacks
---so Squawker can invoke both the primary script and any post-hooks registered by other addons.
---@return any dcf
local function ensureDefaultChatHyperlinkCapture()
    local dcf = _G["DEFAULT_CHAT_FRAME"]
    if not dcf or dcf == hookedDCF then
        return dcf
    end
    hookedDCF = dcf
    capturedEnterHooks = {}
    capturedLeaveHooks = {}
    if type(hooksecurefunc) == "function" and type(dcf.HookScript) == "function" then
        hooksecurefunc(dcf, "HookScript", function(_, scriptName, fn)
            if type(fn) ~= "function" then
                return
            end
            if scriptName == "OnHyperlinkEnter" then
                capturedEnterHooks[#capturedEnterHooks + 1] = fn
            elseif scriptName == "OnHyperlinkLeave" then
                capturedLeaveHooks[#capturedLeaveHooks + 1] = fn
            end
        end)
    end
    return dcf
end

ensureDefaultChatHyperlinkCapture()

---@param scriptName "OnHyperlinkEnter"|"OnHyperlinkLeave"
---@param owner Frame
---@param linkData any
---@param link any
---@param region any
---@return boolean dispatched
local function dispatchDefaultChatHyperlink(scriptName, owner, linkData, link, region)
    local dcf = ensureDefaultChatHyperlinkCapture()
    local ranAny = false
    local primary = dcf and dcf.GetScript and dcf:GetScript(scriptName)
    if type(primary) == "function" then
        if pcall(primary, owner, linkData, link, region) then
            ranAny = true
        end
    end
    local hooks = (scriptName == "OnHyperlinkEnter") and capturedEnterHooks or capturedLeaveHooks
    for i = 1, #hooks do
        if hooks[i] ~= primary then
            if pcall(hooks[i], owner, linkData, link, region) then
                ranAny = true
            end
        end
    end
    local reg = _G["EventRegistry"]
    if type(reg) == "table" and type(reg.TriggerEvent) == "function" then
        if pcall(reg.TriggerEvent, reg, scriptName, owner, linkData, link, region) then
            ranAny = true
        end
    end
    return ranAny
end

---Attaches unified WoW item/spell/quest, URL copy, and optional player-link handlers to a message row.
---@param row Frame
---@param opts? SquawkerHyperlinkOptions
function Widgets.AttachChatHyperlinks(row, opts)
    if row.SetHyperlinksEnabled then
        row:SetHyperlinksEnabled(true)
    end
    opts = opts or {}

    row:SetScript("OnHyperlinkEnter", function(self, linkData, link, region)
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
        elseif linkData ~= "" then
            -- Delegate custom/addon hyperlinks (e.g. |Haddon:...|h) natively to DEFAULT_CHAT_FRAME's
            -- primary and HookScript handlers (plus EventRegistry) so any addon's chat hover tooltips
            -- (whether using GameTooltip or a custom tooltip frame) work seamlessly in Squawker.
            if dispatchDefaultChatHyperlink("OnHyperlinkEnter", self, linkData, link, region) then
                self._hoveringLink = true
                self._delegatedHyperlink = true
            end
        end
    end)

    row:SetScript("OnHyperlinkLeave", function(self, linkData, link, region)
        self._hoveringLink = false
        if self._delegatedHyperlink then
            self._delegatedHyperlink = false
            dispatchDefaultChatHyperlink("OnHyperlinkLeave", self, linkData, link, region)
        end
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
        elseif linkType ~= "addon" and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
            ChatEdit_InsertLink(link)
        elseif SetItemRef then
            SetItemRef(linkData, link, button)
        end
    end)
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
                    GameTooltip:AddLine(self.hintText or "Click to toggle", 0.55, 0.85, 0.65)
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
        pill.hintText = s.hintText
        pill.icon:SetTexture(s.icon)
        local countStr = (type(s.displayText) == "string" and s.displayText ~= "") and s.displayText or tostring(s.count)
        pill.countText:SetText(countStr)
        if s.reactedBySelf then
            pill.bg:SetColorTexture(0.26, 0.20, 0.09, 0.95)
            pill.countText:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
        else
            pill.bg:SetColorTexture(0.13, 0.11, 0.09, 0.90)
            pill.countText:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
        end
        local textW = (pill.countText.GetStringWidth and pill.countText:GetStringWidth()) or 0
        local pillW = math.max(24 + (#countStr * 6), math.ceil(textW) + 24)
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
