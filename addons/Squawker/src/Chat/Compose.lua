---@type string, SquawkerNS
local _, ns = ...

local Theme = ns.Theme
local Util = ns.Util
local Store = ns.Store
local Actions = ns.Actions
local Widgets = ns.Widgets
local ChatWindow = ns.UI.ChatWindow --[[@as SquawkerChatWindow]]
local ChatUI = ns._ChatUI
local ui = ChatUI.ui
local state = ChatUI.state

---@param hex? string
---@return SquawkerRGBA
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

---@param items SquawkerContextMenuItem[]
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
            color = isSelected and Theme.TEXT_GOLD or Theme.TEXT_MUTED,
            onClick = function()
                if l.isDefault then
                    state.spokenLanguageId = nil
                    state.spokenLanguageName = nil
                else
                    state.spokenLanguageId = l.id
                    state.spokenLanguageName = l.name
                end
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
    ---@type SquawkerContextMenuItem[]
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
    ---@type SquawkerContextMenuItem[]
    local items = {}
    for i = 1, #targets do
        local t = targets[i]
        local isSelected = (t.label == state.allChatTarget.label and t.chatType == state.allChatTarget.chatType)
        local chHex = t.colorHex or Util.GetChannelColor(t.label)
        table.insert(items, {
            label = (isSelected and "* " or "   ") .. t.label,
            color = hexToRGBA(chHex),
            onClick = function()
                state.allChatTarget = t
                if ChatUI.UpdateReplyBanner then
                    ChatUI.UpdateReplyBanner()
                end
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
    local hideCounter = (len < COMPOSE_COUNTER_THRESHOLD) or (s:find("^%s*/") ~= nil)
    if hideCounter then
        if ui.composeCounterShown ~= false then
            ui.composeCounterShown = false
            ui.composeCounter:Hide()
        end
        if ui.composeRightInset ~= -7 then
            ui.composeRightInset = -7
            ui.composeInput:SetPoint("BOTTOMRIGHT", ui.inputWrap, "BOTTOMRIGHT", -7, 1)
        end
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
    if ui.composeCounterShown ~= true then
        ui.composeCounterShown = true
        ui.composeCounter:Show()
    end
    local w = ui.composeCounter.GetStringWidth and math.ceil(ui.composeCounter:GetStringWidth() or 54) or 54
    local rightInset = -(w + 12)
    if ui.composeRightInset ~= rightInset then
        ui.composeRightInset = rightInset
        ui.composeInput:SetPoint("BOTTOMRIGHT", ui.inputWrap, "BOTTOMRIGHT", rightInset, 1)
    end
end

---@param threadId string
function ChatUI.RestoreDraftForThread(threadId)
    if not ui.composeInput then
        return
    end
    local draft = state.drafts[threadId] or ""
    state.composeHistory:Reset()
    state.whisperAutocomplete = nil
    if ChatUI.HideAutocompletePopup then
        ChatUI.HideAutocompletePopup()
    end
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
    state.whisperAutocomplete = nil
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
        if ChatUI.HideAutocompletePopup then
            ChatUI.HideAutocompletePopup()
        end
        if ChatUI.CloseInsertPicker then
            ChatUI.CloseInsertPicker()
        end
        ui.composeInput:ClearFocus()
        ui.inputWrap:Hide()
        ui.targetCycleBtn:Hide()
        if ui.insertBtn then
            ui.insertBtn:Hide()
        end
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
    if ui.insertBtn then
        ui.insertBtn:Show()
    end
    ui.composePlaceholder:SetText(placeholderText or "Type a message...")
    ui.composePlaceholder:SetShown((ui.composeInput:GetText() or "") == "")

    local rightAnchor = ui.insertBtn or ui.composeBar
    local rightPoint = ui.insertBtn and "BOTTOMLEFT" or "BOTTOMRIGHT"
    local rightOffsetX = ui.insertBtn and -4 or 0

    if showCycleBtn then
        ui.targetCycleBtn:Show()
        if ui.targetCycleBtn._label then
            ui.targetCycleBtn._label:SetText("|cff" .. (cycleColorHex or "f0f0f0") .. (cycleLabel or "Say") .. "|r")
        end
        ui.inputWrap:ClearAllPoints()
        ui.inputWrap:SetPoint("TOPLEFT", ui.targetCycleBtn, "TOPRIGHT", 4, 0)
        ui.inputWrap:SetPoint("BOTTOMRIGHT", rightAnchor, rightPoint, rightOffsetX, 0)
    else
        ui.targetCycleBtn:Hide()
        ui.inputWrap:ClearAllPoints()
        ui.inputWrap:SetPoint("TOPLEFT", ui.composeBar, "TOPLEFT", 0, 0)
        ui.inputWrap:SetPoint("BOTTOMRIGHT", rightAnchor, rightPoint, rightOffsetX, 0)
    end
end

---Inserts a hyperlink or text snippet into the compose input with smart spacing.
---@param text string
---@param keepFocus? boolean
---@return boolean inserted
function ChatUI.InsertTextIntoCompose(text, keepFocus)
    if type(text) ~= "string" or text == "" then
        return false
    end
    if not ui.composeInput or not ui.inputWrap or not ui.inputWrap:IsShown() then
        return false
    end

    local existing = ui.composeInput:GetText() or ""
    local hasFocus = ui.composeInput.HasFocus and ui.composeInput:HasFocus() or false
    local pos = #existing
    if hasFocus and ui.composeInput.GetCursorPosition then
        local curPos = ui.composeInput:GetCursorPosition()
        if type(curPos) == "number" and curPos >= 0 and curPos <= #existing then
            pos = curPos
        end
    elseif ui.composeInput.SetCursorPosition then
        ui.composeInput:SetCursorPosition(#existing)
    end

    local before = existing:sub(1, pos)
    local after = existing:sub(pos + 1)
    local prefix = (before ~= "" and not before:match("%s$")) and " " or ""
    local suffix = (after == "" or not after:match("^%s")) and " " or ""
    local toInsert = prefix .. text .. suffix

    if ui.composeInput.Insert then
        ui.composeInput:Insert(toInsert)
    else
        local combined = before .. toInsert .. after
        ui.composeInput:SetText(combined)
        if ui.composeInput.SetCursorPosition then
            ui.composeInput:SetCursorPosition(#before + #toInsert)
        end
    end

    local updated = ui.composeInput:GetText() or ""
    state.composeHistory:Reset()
    state.whisperAutocomplete = nil
    state.drafts[state.activeThreadId] = (updated ~= "") and updated or nil
    if ui.composePlaceholder then
        ui.composePlaceholder:SetShown(updated == "")
    end
    updateComposeCounter(updated)
    if keepFocus ~= false then
        ui.composeInput:SetFocus()
    end
    return true
end

---Handles dropping an item, spell, merchant item, or mount onto the compose bar.
---@return boolean handled
function ChatUI.HandleComposeCursorDrop()
    if ui.inputWrap then
        Widgets.SetBorderColor(ui.inputWrap, Theme.BORDER_SUBTLE)
    end
    if not ui.inputWrap or not ui.inputWrap:IsShown() then
        return false
    end
    local link = ChatUI.ResolveCursorLink and ChatUI.ResolveCursorLink() or nil
    if not link then
        return false
    end
    local inserted = ChatUI.InsertTextIntoCompose(link, true)
    if inserted and type(ClearCursor) == "function" then
        pcall(ClearCursor)
    end
    return inserted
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
                if ChatUI.UpdateReplyBanner then
                    ChatUI.UpdateReplyBanner()
                end
                return
            end
        end
    end
    state.allChatTarget = targets[1]
    if ChatUI.UpdateReplyBanner then
        ChatUI.UpdateReplyBanner()
    end
end

local WHISPER_COMMANDS = {
    w = true,
    whisper = true,
    t = true,
    tell = true,
}

---@param text? string
---@return string? cmdPrefix, string? partialName
local function parseWhisperAutocompleteInput(text)
    if type(text) ~= "string" then
        return nil, nil
    end
    local leading, rawCmd, spaces, partial = text:match("^(%s*/)(%a+)(%s+)(%S*)$")
    if not rawCmd or not WHISPER_COMMANDS[rawCmd:lower()] then
        return nil, nil
    end
    return leading .. rawCmd .. spaces, partial or ""
end

---@param rawName? string
---@param playerKey? string
---@param player? SquawkerPlayer|SquawkerPartyMember|SquawkerGuildMember
---@return string?
local function formatWhisperTargetName(rawName, playerKey, player)
    local source = (type(rawName) == "string" and rawName ~= "") and rawName or playerKey
    if type(source) ~= "string" or source == "" or Util.HasSecret(source) then
        return nil
    end
    -- Archived recycled-name records in Store use "<Name>-<Realm>#<GUID>" keys and are not addressable characters.
    if source:find("#", 1, true) or (type(playerKey) == "string" and playerKey:find("#", 1, true)) then
        return nil
    end
    local normKey, display = Util.NormalizePlayer(source)
    local checkKey = (type(playerKey) == "string" and playerKey ~= "") and playerKey or normKey
    if Util.IsSelfPlayer and Util.IsSelfPlayer(checkKey, player) then
        return nil
    end
    -- /w <target> <message> splits target on whitespace, so strip WoW: Forever surnames
    -- while preserving any cross-realm "-Realm" suffix.
    local token = display
    if token:find("%s") then
        local first, realmSuffix = token:match("^(%S+)%s+.-(%-[^%s]+)$")
        if first and realmSuffix then
            token = first .. realmSuffix
        else
            token = token:match("^(%S+)") or token
        end
    end
    if token == "" then
        return nil
    end
    return token
end

---@param a string
---@param b string
---@return boolean
local function compareNamesAsc(a, b)
    return a:lower() < b:lower()
end

---@param a { token: string, lastSeen: integer }
---@param b { token: string, lastSeen: integer }
---@return boolean
local function compareRecentChatterDesc(a, b)
    if a.lastSeen ~= b.lastSeen then
        return a.lastSeen > b.lastSeen
    end
    return a.token:lower() < b.token:lower()
end

---@param a SquawkerDMThreadSummary
---@param b SquawkerDMThreadSummary
---@return boolean
local function compareDMRecencyDesc(a, b)
    local ta = a.lastTime or 0
    local tb = b.lastTime or 0
    if ta ~= tb then
        return ta > tb
    end
    return (a.playerKey or a.name or ""):lower() < (b.playerKey or b.name or ""):lower()
end

---Collects deduplicated player whisper targets matching `prefix` (case-insensitive) in priority order:
--- 1. Current party / raid members
--- 2. Online character friends & online guildmates
--- 3. Recent DM partners and recent chatters in Store
---@param prefix? string
---@param preloadedDMs? SquawkerDMThreadSummary[]
---@return string[]
function ChatUI.GetWhisperAutocompleteCandidates(prefix, preloadedDMs)
    local needle = (type(prefix) == "string") and prefix:lower() or ""
    local needleLen = #needle
    ---@type string[]
    local results = {}
    ---@type table<string, boolean>
    local seen = {}
    local selfFaction = UnitFactionGroup and POBCore.Safe.TryString(UnitFactionGroup, "player") or nil
    if selfFaction ~= "Alliance" and selfFaction ~= "Horde" then
        selfFaction = nil
    end

    local function isOppositeFactionRecord(player)
        if not selfFaction or type(player) ~= "table" then
            return false
        end
        local f = player.faction
        return (f == "Alliance" or f == "Horde") and (f ~= selfFaction)
    end

    local function matchesPrefix(token)
        if needleLen == 0 then
            return true
        end
        return token:lower():sub(1, needleLen) == needle
    end

    local function addCandidate(rawName, playerKey, player)
        if isOppositeFactionRecord(player) then
            return
        end
        local token = formatWhisperTargetName(rawName, playerKey, player)
        if not token then
            return
        end
        local key = token:lower()
        if seen[key] or not matchesPrefix(token) then
            return
        end
        seen[key] = true
        table.insert(results, token)
    end

    local function collectIntoBatch(batch, rawName, playerKey, player)
        if isOppositeFactionRecord(player) then
            return
        end
        local token = formatWhisperTargetName(rawName, playerKey, player)
        if not token then
            return
        end
        local key = token:lower()
        if seen[key] or not matchesPrefix(token) then
            return
        end
        table.insert(batch, token)
    end

    local function flushSortedBatch(batch)
        if #batch == 0 then
            return
        end
        table.sort(batch, compareNamesAsc)
        for i = 1, #batch do
            local token = batch[i]
            local key = token:lower()
            if not seen[key] then
                seen[key] = true
                table.insert(results, token)
            end
        end
    end

    -- 1. Current party / raid members
    local partyBatch = {}
    local activeParty = Store.GetActiveParty and Store.GetActiveParty() or nil
    if activeParty and activeParty.active and type(activeParty.members) == "table" then
        for memberKey, member in pairs(activeParty.members) do
            if type(member) == "table" and not member.left then
                collectIntoBatch(partyBatch, member.key or member.name or memberKey, member.key or memberKey, member)
            end
        end
    end
    local function collectUnit(unit)
        if UnitIsUnit and UnitIsUnit(unit, "player") then
            return
        end
        local uName, uRealm = nil, nil
        if UnitFullName then
            local ok, n, r = pcall(UnitFullName, unit)
            if ok then
                uName, uRealm = n, r
            end
        elseif UnitName then
            local ok, n, r = pcall(UnitName, unit)
            if ok then
                uName, uRealm = n, r
            end
        end
        if Util.HasSecret(uName, uRealm) or type(uName) ~= "string" or uName == "" then
            return
        end
        local full = (type(uRealm) == "string" and uRealm ~= "")
            and (uName .. "-" .. uRealm:gsub("%s+", ""))
            or uName
        collectIntoBatch(partyBatch, full)
    end
    if IsInRaid and IsInRaid() then
        local count = (GetNumGroupMembers and GetNumGroupMembers()) or 0
        for i = 1, count do
            collectUnit("raid" .. i)
        end
    elseif IsInGroup and IsInGroup() then
        local count = (GetNumSubgroupMembers and GetNumSubgroupMembers())
            or math.max(0, ((GetNumGroupMembers and GetNumGroupMembers()) or 0) - 1)
        for i = 1, count do
            collectUnit("party" .. i)
        end
    end
    flushSortedBatch(partyBatch)

    -- 2a. Online character friends & online Battle.net friends in the same WoW flavor
    local friendsBatch = {}
    if C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex then
        local okNum, numFriends = pcall(C_FriendList.GetNumFriends)
        if okNum and type(numFriends) == "number" and numFriends > 0 then
            for i = 1, numFriends do
                local okInfo, info = pcall(C_FriendList.GetFriendInfoByIndex, i)
                if okInfo and type(info) == "table" and Util.SafeBool(info.connected) then
                    local fName = Util.SafeString(info.name)
                    if fName then
                        collectIntoBatch(friendsBatch, fName)
                    end
                end
            end
        end
    end
    if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendAccountInfo and Actions.ExtractBNetFriendInfo then
        local okNum, numBN = pcall(BNGetNumFriends)
        if okNum and type(numBN) == "number" and numBN > 0 then
            for i = 1, numBN do
                local okInfo, bn = pcall(C_BattleNet.GetFriendAccountInfo, i)
                if okInfo and bn then
                    local info = Actions.ExtractBNetFriendInfo(bn, i)
                    if info and Actions.IsBNetFriendInSameWoW and Actions.IsBNetFriendInSameWoW(info) then
                        local charTarget = (Actions.ResolveBNetFriendPlayerKey and Actions.ResolveBNetFriendPlayerKey(info))
                            or info.characterName
                        local isOpposite = (Actions.IsBNetFriendOppositeFaction ~= nil)
                            and Actions.IsBNetFriendOppositeFaction(info)
                            or false
                        if type(charTarget) == "string" and charTarget ~= "" then
                            if isOpposite then
                                local oppToken = formatWhisperTargetName(charTarget)
                                if oppToken then
                                    seen[oppToken:lower()] = true
                                end
                            else
                                collectIntoBatch(friendsBatch, charTarget)
                            end
                        end
                    end
                end
            end
        end
    end
    flushSortedBatch(friendsBatch)

    -- 2b. Online guildmates
    local guildBatch = {}
    local cachedGuild = Actions.GetOnlineGuildMembers and Actions.GetOnlineGuildMembers() or nil
    if type(cachedGuild) == "table" and #cachedGuild > 0 then
        for i = 1, #cachedGuild do
            local gm = cachedGuild[i]
            if type(gm) == "table" then
                collectIntoBatch(guildBatch, gm.key or gm.name, gm.key, gm)
            end
        end
    elseif IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo then
        local okNum, total = pcall(GetNumGuildMembers)
        if okNum and type(total) == "number" and total > 0 then
            for i = 1, total do
                local okRow, fullName, _, _, _, _, _, _, _, online = pcall(GetGuildRosterInfo, i)
                if okRow and not Util.HasSecret(fullName, online) and online and type(fullName) == "string" and fullName ~= "" then
                    collectIntoBatch(guildBatch, fullName)
                end
            end
        end
    end
    flushSortedBatch(guildBatch)

    -- 3a. Recent DM partners (character DMs, sorted strictly by recency rather than sidebar pin order)
    local dms = (type(preloadedDMs) == "table") and preloadedDMs or (Store.GetDMThreads and Store.GetDMThreads() or nil)
    if type(dms) == "table" then
            ---@type SquawkerDMThreadSummary[]
            local charDMs = {}
            for i = 1, #dms do
                local dm = dms[i]
                if type(dm) == "table" and not dm.isBNet then
                    table.insert(charDMs, dm)
                end
            end
            table.sort(charDMs, compareDMRecencyDesc)
            for i = 1, #charDMs do
                local dm = charDMs[i]
                local p = Store.GetPlayer and Store.GetPlayer(dm.playerKey) or nil
                addCandidate(dm.playerKey or dm.name, dm.playerKey, p)
            end
    end

    -- 3b. Recent chatters in Store (most recent first)
    local feed = Store.GetChronologicalFeed and Store.GetChronologicalFeed() or nil
    if type(feed) == "table" then
        for i = #feed, 1, -1 do
            local item = feed[i]
            if type(item) == "table" and type(item.playerKey) == "string" then
                local p = Store.GetPlayer and Store.GetPlayer(item.playerKey) or nil
                addCandidate(item.playerKey, item.playerKey, p)
            end
        end
    end

    local db = Store.GetDB and Store.GetDB() or nil
    if db and type(db.players) == "table" then
        local extra = {}
        for playerKey, p in pairs(db.players) do
            if type(p) == "table" and not isOppositeFactionRecord(p) then
                local token = formatWhisperTargetName(playerKey, playerKey, p)
                if token then
                    local key = token:lower()
                    if not seen[key] and matchesPrefix(token) then
                        table.insert(extra, { token = token, lastSeen = p.lastSeen or 0 })
                    end
                end
            end
        end
        if #extra > 0 then
            table.sort(extra, compareRecentChatterDesc)
            for i = 1, #extra do
                local token = extra[i].token
                local key = token:lower()
                if not seen[key] then
                    seen[key] = true
                    table.insert(results, token)
                end
            end
        end
    end

    return results
end

---Attempts to autocomplete or cycle a `/w`, `/whisper`, `/tell`, or `/t` recipient in the compose box.
---Returns true if a whisper target was completed/cycled, or false to fall back to target cycling.
---@param reverse? boolean
---@return boolean completed
function ChatUI.AutocompleteWhisperTarget(reverse)
    if not ui.composeInput then
        return false
    end
    local currentText = ui.composeInput:GetText() or ""
    local session = state.whisperAutocomplete
    local step = reverse and -1 or 1

    local cmdPrefix, matches, nextIdx
    if session and session.lastText == currentText and type(session.matches) == "table" and #session.matches > 0 then
        cmdPrefix = session.commandPrefix
        matches = session.matches
        nextIdx = ((session.index - 1 + step) % #matches) + 1
    else
        local parsedCmd, partial = parseWhisperAutocompleteInput(currentText)
        if not parsedCmd then
            state.whisperAutocomplete = nil
            return false
        end
        matches = ChatUI.GetWhisperAutocompleteCandidates(partial)
        if #matches == 0 then
            state.whisperAutocomplete = nil
            return false
        end
        cmdPrefix = parsedCmd
        nextIdx = reverse and #matches or 1
    end

    local nextText = cmdPrefix .. matches[nextIdx] .. " "
    state.whisperAutocomplete = {
        commandPrefix = cmdPrefix,
        matches = matches,
        index = nextIdx,
        lastText = nextText,
    }
    ui.composeInput:SetText(nextText)
    ui.composeInput:SetCursorPosition(#nextText)
    if ui.composePlaceholder then
        ui.composePlaceholder:SetShown(nextText == "")
    end
    updateComposeCounter(nextText)
    ChatUI.SaveCurrentDraft()
    if ui.inputWrap and ui.inputWrap:IsShown() then
        ui.composeInput:SetFocus()
    end
    if ChatUI.HideAutocompletePopup then
        ChatUI.HideAutocompletePopup()
    end
    return true
end

local MAX_AUTOCOMPLETE_ROWS = 6
local AUTOCOMPLETE_ROW_HEIGHT = 22
local AUTOCOMPLETE_POPUP_WIDTH = 280
local AUTOCOMPLETE_PADDING = 4

---@type { cmd: string, desc: string, addSpace: boolean }[]
local AUTOCOMPLETE_SLASH_COMMANDS = {
    -- Chat channels
    { cmd = "/s", desc = "Say", addSpace = true },
    { cmd = "/say", desc = "Say", addSpace = true },
    { cmd = "/y", desc = "Yell", addSpace = true },
    { cmd = "/yell", desc = "Yell", addSpace = true },
    { cmd = "/p", desc = "Party chat", addSpace = true },
    { cmd = "/party", desc = "Party chat", addSpace = true },
    { cmd = "/ra", desc = "Raid chat", addSpace = true },
    { cmd = "/raid", desc = "Raid chat", addSpace = true },
    { cmd = "/rw", desc = "Raid Warning", addSpace = true },
    { cmd = "/i", desc = "Instance chat", addSpace = true },
    { cmd = "/bg", desc = "Battleground chat", addSpace = true },
    { cmd = "/g", desc = "Guild chat", addSpace = true },
    { cmd = "/guild", desc = "Guild chat", addSpace = true },
    { cmd = "/o", desc = "Officer chat", addSpace = true },
    { cmd = "/officer", desc = "Officer chat", addSpace = true },
    { cmd = "/w", desc = "Whisper player", addSpace = true },
    { cmd = "/whisper", desc = "Whisper player", addSpace = true },
    { cmd = "/r", desc = "Reply to whisper", addSpace = false },
    { cmd = "/me", desc = "Custom emote", addSpace = true },
    -- Common utility commands
    { cmd = "/inv", desc = "Invite to group", addSpace = true },
    { cmd = "/invite", desc = "Invite to group", addSpace = true },
    { cmd = "/who", desc = "Search players", addSpace = true },
    { cmd = "/roll", desc = "Roll random number", addSpace = false },
    { cmd = "/join", desc = "Join chat channel", addSpace = true },
    { cmd = "/leave", desc = "Leave chat channel", addSpace = true },
    { cmd = "/afk", desc = "Toggle AFK", addSpace = false },
    { cmd = "/dnd", desc = "Toggle Do Not Disturb", addSpace = false },
    { cmd = "/played", desc = "Show time played", addSpace = false },
    { cmd = "/reload", desc = "Reload UI", addSpace = false },
    -- Squawker commands
    { cmd = "/squawk", desc = "Toggle Squawker", addSpace = false },
    { cmd = "/squawk settings", desc = "Open Squawker settings", addSpace = false },
    { cmd = "/squawk whatsnew", desc = "Open What's New", addSpace = false },
    { cmd = "/squawk reset", desc = "Reset window layout", addSpace = false },
    { cmd = "/squawk help", desc = "Show Squawker help", addSpace = false },
    -- Common emotes
    { cmd = "/dance", desc = "Emote", addSpace = false },
    { cmd = "/wave", desc = "Emote", addSpace = false },
    { cmd = "/cheer", desc = "Emote", addSpace = false },
    { cmd = "/thank", desc = "Emote", addSpace = false },
    { cmd = "/bow", desc = "Emote", addSpace = false },
    { cmd = "/salute", desc = "Emote", addSpace = false },
    { cmd = "/clap", desc = "Emote", addSpace = false },
    { cmd = "/laugh", desc = "Emote", addSpace = false },
    { cmd = "/sit", desc = "Emote", addSpace = false },
    { cmd = "/cry", desc = "Emote", addSpace = false },
    { cmd = "/shrug", desc = "Emote", addSpace = false },
    { cmd = "/hug", desc = "Emote", addSpace = false },
    { cmd = "/bye", desc = "Emote", addSpace = false },
    { cmd = "/grats", desc = "Emote", addSpace = false },
    { cmd = "/point", desc = "Emote", addSpace = false },
    { cmd = "/ready", desc = "Emote", addSpace = false },
}

---@type { name: string, desc: string }[]
local SQUAWK_SUBCOMMANDS = {
    { name = "settings", desc = "Open Squawker settings" },
    { name = "whatsnew", desc = "Open What's New" },
    { name = "reset", desc = "Reset window layout" },
    { name = "help", desc = "Show Squawker help" },
}

local acState = {
    ---@type SquawkerAutocompleteItem[]
    items = {},
    selectedIndex = 1,
    scrollOffset = 0,
    mode = nil,
    userSelected = false,
}

---@param value? string
---@param needle string
---@return boolean
local function startsWithIgnoreCase(value, needle)
    if type(value) ~= "string" or value == "" then
        return false
    end
    if needle == "" then
        return true
    end
    return value:lower():sub(1, #needle) == needle
end

local AUTOCOMPLETE_CACHE_TTL = 2.0

local acCache = nil
local acSlashCache = nil

---@return integer
local function getAutocompleteHistoryVersion()
    local db = Store.GetDB and Store.GetDB() or nil
    return (db and type(db.totalMessages) == "number") and db.totalMessages or 0
end

local function invalidateAutocompleteCache()
    acCache = nil
    acSlashCache = nil
end

---@param useCache boolean
---@return string[]
local function getDynamicSlashCommands(useCache)
    local now = GetTime and GetTime() or 0
    if useCache and acSlashCache and (now - acSlashCache.builtAt) < AUTOCOMPLETE_CACHE_TTL then
        return acSlashCache.cmds
    end
    ---@type string[]
    local cmds = {}
    ---@type table<string, boolean>
    local seen = {}
    if type(_G.SlashCmdList) == "table" then
        for key in pairs(_G.SlashCmdList) do
            if type(key) == "string" then
                for idx = 1, 10 do
                    local alias = _G["SLASH_" .. key .. idx]
                    if type(alias) ~= "string" then
                        break
                    end
                    if alias:sub(1, 1) == "/" then
                        local aliasLower = alias:lower()
                        if not seen[aliasLower] then
                            seen[aliasLower] = true
                            table.insert(cmds, alias)
                        end
                    end
                end
            end
        end
        table.sort(cmds, compareNamesAsc)
    end
    if useCache then
        acSlashCache = { cmds = cmds, builtAt = now }
    end
    return cmds
end

---@param preloadedDMs? SquawkerDMThreadSummary[]
---@return { label: string, subtext: string, bnetKey: string, fields: string[] }[]
local function collectBNetCandidatePool(preloadedDMs)
    ---@type { label: string, subtext: string, bnetKey: string, fields: string[] }[]
    local entries = {}
    ---@type table<string, boolean>
    local seen = {}

    if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendAccountInfo and Actions.ExtractBNetFriendInfo then
        local okNum, numBN = pcall(BNGetNumFriends)
        if okNum and type(numBN) == "number" and numBN > 0 then
            for i = 1, numBN do
                local okInfo, bn = pcall(C_BattleNet.GetFriendAccountInfo, i)
                if okInfo and bn then
                    local info = Actions.ExtractBNetFriendInfo(bn, i)
                    if info and info.isOnline and type(info.bnetKey) == "string" and info.bnetKey ~= "" then
                        local keyLower = info.bnetKey:lower()
                        if not seen[keyLower] then
                            seen[keyLower] = true
                            local subtext = "Battle.net"
                            if type(info.characterName) == "string" and info.characterName ~= ""
                                and info.characterName:lower() ~= info.displayName:lower() then
                                subtext = "Battle.net · " .. info.characterName
                            end
                            local fields = {}
                            if type(info.displayName) == "string" and info.displayName ~= "" then
                                table.insert(fields, info.displayName)
                            end
                            if type(info.characterName) == "string" and info.characterName ~= "" then
                                table.insert(fields, info.characterName)
                            end
                            if type(info.battleTag) == "string" and info.battleTag ~= "" then
                                table.insert(fields, info.battleTag)
                            end
                            if type(info.accountName) == "string" and info.accountName ~= "" then
                                table.insert(fields, info.accountName)
                            end
                            table.insert(entries, {
                                label = info.displayName,
                                subtext = subtext,
                                bnetKey = info.bnetKey,
                                fields = fields,
                            })
                        end
                    end
                end
            end
        end
    end

    table.sort(entries, function(a, b)
        return a.label:lower() < b.label:lower()
    end)

    -- Also include recent Battle.net DM threads not already listed above (reusing shared DM snapshot)
    local dms = (type(preloadedDMs) == "table") and preloadedDMs or (Store.GetDMThreads and Store.GetDMThreads() or nil)
    if type(dms) == "table" then
        ---@type SquawkerDMThreadSummary[]
        local bnetDMs = {}
        for i = 1, #dms do
            local dm = dms[i]
            if type(dm) == "table" and dm.isBNet and type(dm.bnetKey) == "string" and dm.bnetKey ~= "" then
                table.insert(bnetDMs, dm)
            end
        end
        table.sort(bnetDMs, compareDMRecencyDesc)
        for i = 1, #bnetDMs do
            local dm = bnetDMs[i]
            local keyLower = dm.bnetKey:lower()
            if not seen[keyLower] then
                seen[keyLower] = true
                local display = (type(dm.name) == "string" and dm.name ~= "") and dm.name or dm.bnetKey
                table.insert(entries, {
                    label = display,
                    subtext = "Battle.net",
                    bnetKey = dm.bnetKey,
                    fields = { display, dm.bnetKey },
                })
            end
        end
    end

    return entries
end

---@param needBNet boolean
---@param useCache boolean
---@return string[] chars, { label: string, subtext: string, bnetKey: string, fields: string[] }[]? bnet
local function getAutocompleteCandidatePool(needBNet, useCache)
    local now = GetTime and GetTime() or 0
    local histVer = getAutocompleteHistoryVersion()
    if useCache and acCache and acCache.histVer == histVer and (now - acCache.builtAt) < AUTOCOMPLETE_CACHE_TTL then
        if needBNet and acCache.bnet == nil then
            acCache.bnet = collectBNetCandidatePool(acCache.dmThreads)
        end
        return acCache.chars, acCache.bnet
    end

    local dmThreads = Store.GetDMThreads and Store.GetDMThreads() or nil
    local chars = ChatUI.GetWhisperAutocompleteCandidates("", dmThreads)
    local bnet = needBNet and collectBNetCandidatePool(dmThreads) or nil
    if useCache then
        acCache = {
            chars = chars,
            bnet = bnet,
            dmThreads = dmThreads,
            builtAt = now,
            histVer = histVer,
        }
    end
    return chars, bnet
end

---@param text? string
---@param allowSingleSlash? boolean
---@return string? mode, string? prefix, string? query
local function parseAutocompleteContext(text, allowSingleSlash)
    if type(text) ~= "string" or text == "" then
        return nil, nil, nil
    end

    -- 1. /w, /whisper, /t, /tell <partial>
    local whisperCmd, whisperPartial = parseWhisperAutocompleteInput(text)
    if whisperCmd then
        return "whisper", whisperCmd, whisperPartial or ""
    end

    -- 2. @mention at start of message or after whitespace (never mid-word like foo@bar)
    local beforeAt, mentionPartial = text:match("^(.-)@([%w_%-]*)$")
    if beforeAt ~= nil and (beforeAt == "" or beforeAt:sub(-1):match("%s") ~= nil) then
        return "mention", beforeAt .. "@", mentionPartial or ""
    end

    -- 3. /squawk <subcommand>
    local squawkPrefix, squawkSub = text:match("^(%s*/[Ss][Qq][Uu][Aa][Ww][Kk]%s+)(%a*)$")
    if squawkPrefix then
        return "slash_sub", squawkPrefix, squawkSub or ""
    end

    -- 4. /command (2+ letters on live typing, or 0+ letters when explicitly triggered via Tab)
    local slashLead, slashPartial = text:match("^(%s*/)(%a[%w]*)$")
    if slashLead and slashPartial then
        if #slashPartial >= 2 or allowSingleSlash then
            return "slash", slashLead:sub(1, -2), slashPartial
        end
        return nil, nil, nil
    end
    if allowSingleSlash then
        local bareLead = text:match("^(%s*)/$")
        if bareLead ~= nil then
            return "slash", bareLead, ""
        end
    end

    return nil, nil, nil
end

---@param text? string
---@param allowSingleSlash? boolean
---@param useCache? boolean
---@return SquawkerAutocompleteItem[] items, string? mode
local function getAutocompleteSuggestions(text, allowSingleSlash, useCache)
    local mode, prefix, query = parseAutocompleteContext(text, allowSingleSlash)
    if not mode or not prefix or not query then
        return {}, nil
    end

    ---@type SquawkerAutocompleteItem[]
    local items = {}

    if mode == "whisper" then
        local needle = query:lower()
        local chars, bnetPool = getAutocompleteCandidatePool(true, useCache == true)
        for i = 1, #chars do
            local name = chars[i]
            if startsWithIgnoreCase(name, needle) then
                table.insert(items, {
                    kind = "whisper",
                    label = name,
                    insertText = prefix .. name .. " ",
                    subtext = "Whisper",
                })
            end
        end
        if type(bnetPool) == "table" then
            for i = 1, #bnetPool do
                local entry = bnetPool[i]
                local matched = (needle == "")
                if not matched then
                    for fi = 1, #entry.fields do
                        if startsWithIgnoreCase(entry.fields[fi], needle) then
                            matched = true
                            break
                        end
                    end
                end
                if matched then
                    table.insert(items, {
                        kind = "bnet",
                        label = entry.label,
                        insertText = prefix .. entry.label .. " ",
                        subtext = entry.subtext,
                        bnetKey = entry.bnetKey,
                    })
                end
            end
        end
    elseif mode == "mention" then
        local needle = query:lower()
        local chars = getAutocompleteCandidatePool(false, useCache == true)
        for i = 1, #chars do
            local name = chars[i]
            if startsWithIgnoreCase(name, needle) then
                table.insert(items, {
                    kind = "mention",
                    label = "@" .. name,
                    insertText = prefix .. name .. " ",
                    subtext = "Mention",
                })
            end
        end
    elseif mode == "slash_sub" then
        local needle = query:lower()
        for i = 1, #SQUAWK_SUBCOMMANDS do
            local sub = SQUAWK_SUBCOMMANDS[i]
            if startsWithIgnoreCase(sub.name, needle) then
                table.insert(items, {
                    kind = "slash",
                    label = "/squawk " .. sub.name,
                    insertText = prefix .. sub.name,
                    subtext = sub.desc,
                    isExact = (sub.name == needle),
                })
            end
        end
    elseif mode == "slash" then
        local fullNeedle = "/" .. query:lower()
        ---@type table<string, boolean>
        local seen = {}
        for i = 1, #AUTOCOMPLETE_SLASH_COMMANDS do
            local def = AUTOCOMPLETE_SLASH_COMMANDS[i]
            local cmdLower = def.cmd:lower()
            if startsWithIgnoreCase(cmdLower, fullNeedle) then
                seen[cmdLower] = true
                table.insert(items, {
                    kind = "slash",
                    label = def.cmd,
                    insertText = prefix .. def.cmd .. (def.addSpace and " " or ""),
                    subtext = def.desc,
                    isExact = (cmdLower == fullNeedle),
                })
            end
        end
        -- Also discover dynamically registered addon slash commands from SlashCmdList
        local dynamicCmds = getDynamicSlashCommands(useCache == true)
        for i = 1, #dynamicCmds do
            local cmd = dynamicCmds[i]
            local cmdLower = cmd:lower()
            if not seen[cmdLower] and startsWithIgnoreCase(cmdLower, fullNeedle) then
                seen[cmdLower] = true
                table.insert(items, {
                    kind = "slash",
                    label = cmd,
                    insertText = prefix .. cmd,
                    subtext = "Addon command",
                    isExact = (cmdLower == fullNeedle),
                })
            end
        end
    end

    return items, mode
end

---Returns structured autocomplete suggestions for the given compose text.
---@param text? string
---@param allowSingleSlash? boolean
---@return SquawkerAutocompleteItem[] items, string? mode
function ChatUI.GetAutocompleteSuggestions(text, allowSingleSlash)
    return getAutocompleteSuggestions(text, allowSingleSlash, false)
end

local function updateAutocompletePopupAnchor()
    local popup = ui.autocompletePopup
    if not popup or not ui.composeBar then
        return
    end
    local anchor = ui.composeBar
    if ui.typingBar and ui.typingText and ui.typingText:IsShown() then
        anchor = ui.typingBar
    elseif ui.replyBanner and ui.replyBanner:IsShown() then
        anchor = ui.replyBanner
    end
    popup:ClearAllPoints()
    popup:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 3)
end

local function renderAutocompletePopup()
    local popup = ui.autocompletePopup
    if not popup or not popup._rows then
        return
    end
    local items = acState.items
    local total = #items
    if total == 0 then
        popup:Hide()
        return
    end

    if acState.selectedIndex < 1 then
        acState.selectedIndex = total
    elseif acState.selectedIndex > total then
        acState.selectedIndex = 1
    end

    local visibleCount = math.min(total, MAX_AUTOCOMPLETE_ROWS)
    if acState.selectedIndex <= acState.scrollOffset then
        acState.scrollOffset = acState.selectedIndex - 1
    elseif acState.selectedIndex > acState.scrollOffset + visibleCount then
        acState.scrollOffset = acState.selectedIndex - visibleCount
    end
    local maxOffset = math.max(0, total - visibleCount)
    if acState.scrollOffset > maxOffset then
        acState.scrollOffset = maxOffset
    elseif acState.scrollOffset < 0 then
        acState.scrollOffset = 0
    end

    local popupH = (visibleCount * AUTOCOMPLETE_ROW_HEIGHT) + (AUTOCOMPLETE_PADDING * 2)
    popup:SetSize(AUTOCOMPLETE_POPUP_WIDTH, popupH)
    updateAutocompletePopupAnchor()

    for i = 1, MAX_AUTOCOMPLETE_ROWS do
        local row = popup._rows[i]
        local itemIdx = acState.scrollOffset + i
        local item = (i <= visibleCount) and items[itemIdx] or nil
        if item then
            row._itemIndex = itemIdx
            row._label:SetText(item.label)
            if item.kind == "bnet" then
                row._label:SetTextColor(0.32, 0.82, 1.0, 1.0)
                row._subtext:SetTextColor(0.45, 0.78, 0.96, 0.9)
            elseif item.kind == "slash" then
                row._label:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3], 1.0)
                row._subtext:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3], 0.95)
            else
                row._label:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3], 1.0)
                row._subtext:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3], 0.95)
            end
            row._subtext:SetText(item.subtext or "")
            if itemIdx == acState.selectedIndex then
                Widgets.SetColor(row._bg, Theme.TAB_ACTIVE)
            else
                row._bg:SetColorTexture(0, 0, 0, 0)
            end
            row:Show()
        else
            row._itemIndex = nil
            row:Hide()
        end
    end

    popup:Show()
end

function ChatUI.HideAutocompletePopup()
    acState.items = {}
    acState.selectedIndex = 1
    acState.scrollOffset = 0
    acState.mode = nil
    acState.userSelected = false
    acSlashCache = nil
    if ui.autocompletePopup then
        ui.autocompletePopup:Hide()
    end
end

---@param text string
---@param allowSingleSlash? boolean
local function refreshAutocompletePopup(text, allowSingleSlash)
    if not ui.autocompletePopup or not ui.inputWrap or not ui.inputWrap:IsShown() then
        ChatUI.HideAutocompletePopup()
        return
    end
    local items, mode = getAutocompleteSuggestions(text, allowSingleSlash, true)
    if #items == 0 then
        ChatUI.HideAutocompletePopup()
        return
    end
    local initialIndex = 1
    for i = 1, #items do
        if items[i].isExact then
            initialIndex = i
            break
        end
    end
    acState.items = items
    acState.mode = mode
    acState.selectedIndex = initialIndex
    acState.scrollOffset = 0
    acState.userSelected = false
    renderAutocompletePopup()
end

---@param item? SquawkerAutocompleteItem
---@return boolean applied
local function applyAutocompleteItem(item)
    if not item or not ui.composeInput then
        return false
    end
    ChatUI.HideAutocompletePopup()
    state.whisperAutocomplete = nil
    state.composeHistory:Reset()

    if item.kind == "bnet" and item.bnetKey then
        ui.composeInput:SetText("")
        if ui.composePlaceholder then
            ui.composePlaceholder:SetShown(true)
        end
        updateComposeCounter("")
        if state.activeThreadId then
            state.drafts[state.activeThreadId] = nil
        end
        if ChatWindow.OpenBNetDM then
            ChatWindow.OpenBNetDM(item.bnetKey)
        end
        if ui.inputWrap and ui.inputWrap:IsShown() then
            ui.composeInput:SetFocus()
        end
        return true
    end

    local nextText = item.insertText or ""
    ui.composeInput:SetText(nextText)
    if ui.composeInput.SetCursorPosition then
        ui.composeInput:SetCursorPosition(#nextText)
    end
    if ui.composePlaceholder then
        ui.composePlaceholder:SetShown(nextText == "")
    end
    updateComposeCounter(nextText)
    ChatUI.SaveCurrentDraft()
    if ui.inputWrap and ui.inputWrap:IsShown() then
        ui.composeInput:SetFocus()
    end
    return true
end

---@param reverse? boolean
---@return boolean completed
local function autocompleteViaTabFallback(reverse)
    if not ui.composeInput then
        return false
    end
    if ui.autocompletePopup and ui.autocompletePopup:IsShown() and #acState.items > 0 then
        local selected = acState.items[acState.selectedIndex]
        if selected then
            return applyAutocompleteItem(selected)
        end
    end
    local currentText = ui.composeInput:GetText() or ""
    local items = getAutocompleteSuggestions(currentText, true, false)
    if #items == 0 then
        return false
    end
    local targetIdx = reverse and #items or 1
    return applyAutocompleteItem(items[targetIdx])
end

function ChatUI._GetAutocompleteUI()
    return {
        popup = ui.autocompletePopup,
        state = acState,
    }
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
        if ChatUI.UpdateReplyBanner then
            ChatUI.UpdateReplyBanner()
        end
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

local BARE_CHANNEL_TYPES = {
    s = "SAY", say = "SAY",
    y = "YELL", yell = "YELL",
    p = "PARTY", party = "PARTY",
    ra = "RAID", raid = "RAID",
    rw = "RAID_WARNING",
    i = "INSTANCE_CHAT", bg = "INSTANCE_CHAT", instance = "INSTANCE_CHAT",
    g = "GUILD", guild = "GUILD",
    o = "OFFICER", officer = "OFFICER",
}

---@param chanNum integer
---@return string? channelName
local function resolveJoinedChannelNameByIndex(chanNum)
    if not GetChannelList then
        return nil
    end
    local list = { GetChannelList() }
    for i = 1, #list, 3 do
        local idx = list[i]
        local rawName = list[i + 1]
        local disabled = list[i + 2]
        if idx == chanNum and type(rawName) == "string" and not disabled then
            local norm = Util.ParseChannelInfo(rawName, rawName)
            if type(norm) == "string" and norm ~= "" then
                return norm
            end
        end
    end
    return nil
end

---@param trimmed string
---@return boolean handled
local function tryHandleBareChannelSwitch(trimmed)
    local cmd, rest = trimmed:match("^/(%S+)%s*(.-)$")
    if not cmd then
        return false
    end
    cmd = cmd:lower()
    rest = Util.Trim(rest)

    -- Bare /r or /reply jumps straight to the last incoming DM
    if (cmd == "r" or cmd == "reply") and rest == "" then
        if ChatWindow.OpenQuickReply and ChatWindow.OpenQuickReply() then
            return true
        end
        Util.Print("No recent whisper to reply to.")
        return true
    end

    -- Bare /w <player> (no message) opens that player's DM thread
    if (cmd == "w" or cmd == "whisper" or cmd == "t" or cmd == "tell") and rest ~= "" and not rest:find("%s") then
        local normKey, shortName = Util.NormalizePlayer(rest)
        local resolved = (Store.FindPlayerByName and Store.FindPlayerByName(normKey))
            or (Store.FindPlayerByName and Store.FindPlayerByName(shortName))
            or normKey
        if resolved and resolved ~= "" and ChatWindow.OpenDM then
            ChatWindow.OpenDM(resolved)
            return true
        end
        return false
    end

    if rest ~= "" then
        return false
    end

    local desiredChatType = BARE_CHANNEL_TYPES[cmd]
    local desiredChanName = nil
    if not desiredChatType then
        local numStr = cmd:match("^(%d+)$")
        if numStr then
            local n = tonumber(numStr)
            if n and n >= 1 and n <= 20 then
                desiredChanName = resolveJoinedChannelNameByIndex(n)
                if not desiredChanName then
                    return false
                end
                desiredChatType = "CHANNEL"
            end
        end
    end
    if not desiredChatType then
        return false
    end

    -- Inside All Chat: switch sticky send target directly
    local kind = ChatUI.ParseThreadId(state.activeThreadId)
    if kind == "all" and Actions.GetAvailableSendTargets then
        local targets = Actions.GetAvailableSendTargets()
        for i = 1, #targets do
            local t = targets[i]
            local match
            if desiredChatType == "CHANNEL" then
                match = (t.chatType == "CHANNEL" and t.target == desiredChanName)
            else
                match = (t.chatType == desiredChatType)
            end
            if match then
                state.allChatTarget = t
                ChatWindow.Refresh()
                return true
            end
        end
        return false
    end

    -- Outside All Chat: jump to the matching thread
    if desiredChatType == "SAY" or desiredChatType == "YELL" then
        state.localSubMode = desiredChatType
        ChatUI.SelectThread("channel:Local")
        return true
    elseif desiredChatType == "GUILD" then
        if IsInGuild and IsInGuild() then
            ChatUI.SelectThread("channel:Guild")
            return true
        end
        return false
    elseif desiredChatType == "OFFICER" then
        if Actions.CanSpeakInOfficerChat and Actions.CanSpeakInOfficerChat() then
            ChatUI.SelectThread("channel:Officer")
            return true
        end
        return false
    elseif desiredChatType == "PARTY" or desiredChatType == "RAID" or desiredChatType == "RAID_WARNING" or desiredChatType == "INSTANCE_CHAT" then
        local homeCat = _G["LE_PARTY_CATEGORY_HOME"] or (Enum and Enum.PartyCategory and Enum.PartyCategory.Home) or 1
        local instCat = _G["LE_PARTY_CATEGORY_INSTANCE"] or (Enum and Enum.PartyCategory and Enum.PartyCategory.Instance) or 2
        local targetCat = (desiredChatType == "INSTANCE_CHAT") and instCat or homeCat
        local active = Store.GetActiveParty and Store.GetActiveParty(targetCat) or nil
        if active and active.id then
            if desiredChatType == "RAID_WARNING" and Actions.CanSendRaidWarning and Actions.CanSendRaidWarning() then
                state.groupSendMode = "RAID_WARNING"
            else
                state.groupSendMode = "GROUP"
            end
            ChatUI.SelectThread("party:" .. active.id)
            return true
        end
        return false
    elseif desiredChatType == "CHANNEL" and desiredChanName then
        ChatUI.SelectThread("channel:" .. desiredChanName)
        return true
    end

    return false
end

---@param threadId? string
---@param failedChunks string[]
---@param prefix? string
---@param composeThreadId? string
function ChatUI.HandleDeferredSendFailure(threadId, failedChunks, prefix, composeThreadId)
    if type(failedChunks) ~= "table" or #failedChunks == 0 then
        return
    end
    if ChatUI.RemovePendingSends then
        ChatUI.RemovePendingSends(threadId, failedChunks)
    end
    local remainder = table.concat(failedChunks, " ")
    if type(prefix) == "string" and prefix ~= "" then
        remainder = prefix .. " " .. remainder
    end
    local targetThread = composeThreadId or threadId or state.activeThreadId
    if targetThread then
        local existing = state.drafts[targetThread]
        if type(existing) == "string" and Util.Trim(existing) ~= "" then
            state.drafts[targetThread] = existing .. " " .. remainder
        else
            state.drafts[targetThread] = remainder
        end
        if ui.composeInput and state.activeThreadId == targetThread then
            local curText = ui.composeInput:GetText() or ""
            if Util.Trim(curText) == "" then
                ui.composeInput:SetText(state.drafts[targetThread])
            else
                ui.composeInput:SetText(curText .. " " .. remainder)
            end
        end
    end
end

if ns.UI and ns.UI.ChatWindow then
    ns.UI.ChatWindow.HandleDeferredSendFailure = ChatUI.HandleDeferredSendFailure
end

local ALL_CHAT_ROUTING_PREFIX = {
    GUILD = "/g",
    OFFICER = "/o",
    PARTY = "/p",
    RAID = "/ra",
    RAID_WARNING = "/rw",
    INSTANCE_CHAT = "/i",
    SAY = "/s",
    YELL = "/y",
}

---@param target? { chatType?: string, target?: any }
---@return string?
local function resolveAllChatRoutingPrefix(target)
    if type(target) ~= "table" then
        return nil
    end
    local ct = target.chatType
    if type(ct) == "string" and ALL_CHAT_ROUTING_PREFIX[ct] then
        return ALL_CHAT_ROUTING_PREFIX[ct]
    end
    if ct == "CHANNEL" and type(target.target) == "number" and target.target >= 1 then
        return "/" .. tostring(target.target)
    end
    return nil
end

---@param rawInput string
---@param expandedBody string
---@param unsentInput? string
---@param unsentBody? string
---@param pendingThreadId? string
---@param pendingChannelName? string
---@param pendingLangName? string
---@param explicitChatType? string
---@param slashPrefix? string
local function finalizeSentMessage(rawInput, expandedBody, unsentInput, unsentBody, pendingThreadId, pendingChannelName, pendingLangName, explicitChatType, slashPrefix)
    if ns.Typing and ns.Typing.NotifyStopped then
        ns.Typing.NotifyStopped()
    end
    if Actions.BindDeferredSendContext then
        local deferredPrefix = slashPrefix
        if (not deferredPrefix or deferredPrefix == "") and state.activeThreadId == "all" then
            deferredPrefix = resolveAllChatRoutingPrefix(state.allChatTarget)
        end
        Actions.BindDeferredSendContext(pendingThreadId or state.activeThreadId, deferredPrefix, state.activeThreadId)
    end
    local activeReply = state.replyTarget
    local chunks = (#expandedBody > 255 and Util.SplitChatMessage) and Util.SplitChatMessage(expandedBody, 255) or { expandedBody }
    local replyThreadId = pendingThreadId or state.activeThreadId
    local sendTs = time and time() or 0
    local interactionOpts = {
        timestamp = sendTs,
        allChatTarget = state.allChatTarget,
        chatType = explicitChatType,
    }
    if activeReply and activeReply.threadId == replyThreadId and ns.Interactions and ns.Interactions.SendReplyLink then
        ns.Interactions.SendReplyLink(replyThreadId, chunks[1] or expandedBody, activeReply, interactionOpts)
        if ChatUI.ClearReplyTarget then
            ChatUI.ClearReplyTarget()
        end
    end
    local sentChunkCount = #chunks
    if type(unsentBody) == "string" and unsentBody ~= "" and Util.SplitChatMessage then
        local remChunks = Util.SplitChatMessage(unsentBody, 255)
        sentChunkCount = math.max(1, #chunks - #remChunks)
    end
    if replyThreadId and ns.Interactions and ns.Interactions.SendSpellLinks then
        for ci = 1, sentChunkCount do
            local chunkText = chunks[ci]
            if type(chunkText) == "string" and chunkText:find("|Hspell:", 1, true) then
                ns.Interactions.SendSpellLinks(replyThreadId, chunkText, interactionOpts)
            end
        end
    end
    state.composeHistory:Push(rawInput)
    state.composeHistory:Reset()
    state.whisperAutocomplete = nil
    if type(unsentInput) == "string" and unsentInput ~= "" then
        state.drafts[state.activeThreadId] = unsentInput
        ui.composeInput:SetText(unsentInput)
    else
        state.drafts[state.activeThreadId] = nil
        ui.composeInput:SetText("")
    end
    state.pinnedToBottom = true
    if pendingThreadId and ChatUI.AddPendingSend then
        for i = 1, sentChunkCount do
            ChatUI.AddPendingSend(pendingThreadId, chunks[i], pendingChannelName, pendingLangName)
        end
        if ui.msgScroll and ChatUI.RenderActiveConversation then
            ChatUI.RenderActiveConversation()
        end
    end
end

---@return string?
local function resolveAllChatComposeThreadId()
    local ct = state.allChatTarget and state.allChatTarget.chatType or nil
    if ct == "GUILD" then
        return "channel:Guild"
    elseif ct == "OFFICER" then
        return "channel:Officer"
    elseif ct == "PARTY" or ct == "RAID" or ct == "INSTANCE_CHAT" or ct == "RAID_WARNING" then
        local homeCat, instCat = Util.GetPartyCategories()
        local targetCat = (ct == "INSTANCE_CHAT") and instCat or homeCat
        local ap = Store.GetActiveParty and (Store.GetActiveParty(targetCat) or Store.GetActiveParty()) or nil
        if ap and ap.id then
            return "party:" .. ap.id
        end
    end
    return nil
end

local function sendFromComposeBox()
    ChatUI.HideAutocompletePopup()
    local text = ui.composeInput:GetText() or ""
    local trimmed = Util.Trim(text)
    if trimmed == "" then
        return false
    end
    if trimmed:sub(1, 1) == "/" then
        if Actions.ExecuteSlashCommand then
            local handled, unsentSlash, slashMeta = Actions.ExecuteSlashCommand(trimmed)
            if handled then
                if slashMeta and type(slashMeta.text) == "string" and slashMeta.text ~= "" then
                    finalizeSentMessage(
                        text,
                        slashMeta.text,
                        unsentSlash,
                        slashMeta.unsentBody,
                        slashMeta.threadId,
                        slashMeta.channelName,
                        nil,
                        slashMeta.chatType,
                        slashMeta.prefix
                    )
                    return false
                end
                state.composeHistory:Push(text)
                state.composeHistory:Reset()
                state.whisperAutocomplete = nil
                if type(unsentSlash) == "string" and unsentSlash ~= "" then
                    state.drafts[state.activeThreadId] = unsentSlash
                    ui.composeInput:SetText(unsentSlash)
                else
                    state.drafts[state.activeThreadId] = nil
                    ui.composeInput:SetText("")
                end
                state.pinnedToBottom = true
                return false
            end
        end
        local sourceThreadId = state.activeThreadId
        if tryHandleBareChannelSwitch(trimmed) then
            state.whisperAutocomplete = nil
            state.drafts[sourceThreadId] = nil
            if state.activeThreadId == sourceThreadId then
                ui.composeInput:SetText("")
            end
            if ui.composeInput and ui.inputWrap and ui.inputWrap:IsShown() then
                ui.composeInput:SetFocus()
            end
            return true
        end
        if Actions.IsProtectedSlashCommand then
            local isProtected, slashCmd = Actions.IsProtectedSlashCommand(trimmed)
            if isProtected then
                state.whisperAutocomplete = nil
                ui.composeInput:SetText("")
                ui.composeInput:ClearFocus()
                state.drafts[state.activeThreadId] = nil
                Util.Print(string.format("%s is a protected command — run it from a macro or WoW's default chat box.", slashCmd or "That"))
                return true
            end
        end
        if ChatFrame_OpenChat then
            state.whisperAutocomplete = nil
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
    local unsentRemainder = nil
    local pendingThreadId = nil
    local pendingChannelName = nil
    local pendingLangName = nil

    if kind == "all" then
        ChatUI.ValidateAllChatTarget()
        local ct = state.allChatTarget.chatType
        if ct == "RAID_WARNING" then
            sent, unsentRemainder = Actions.SendRaidWarning(text)
            pendingThreadId = resolveAllChatComposeThreadId()
            pendingChannelName = "RaidWarning"
        else
            local langId, langName, isNonDefault = nil, nil, false
            if ct == "SAY" or ct == "YELL" then
                langId, langName, isNonDefault = ChatUI.GetActiveSpokenLanguage()
            end
            sent, unsentRemainder = Actions.SendChat(text, ct, state.allChatTarget.target, langId)
            if isNonDefault and langName then
                pendingLangName = langName
            end
            if ct == "SAY" or ct == "YELL" then
                pendingThreadId = "channel:Local"
                pendingChannelName = (ct == "YELL") and "Yell" or "Local"
            elseif ct == "GUILD" then
                pendingThreadId = "channel:Guild"
                pendingChannelName = "Guild"
            elseif ct == "OFFICER" then
                pendingThreadId = "channel:Officer"
                pendingChannelName = "Officer"
            elseif ct == "PARTY" or ct == "RAID" or ct == "INSTANCE_CHAT" then
                pendingThreadId = resolveAllChatComposeThreadId()
                pendingChannelName = (ct == "RAID") and "Raid" or ((ct == "INSTANCE_CHAT") and "Instance" or "Party")
            elseif ct == "CHANNEL" and state.allChatTarget.label then
                pendingThreadId = "channel:" .. state.allChatTarget.label
                pendingChannelName = state.allChatTarget.label
            end
        end
    elseif kind == "dm" then
        local partner = Store.GetPlayer(val)
        if Actions.GetPlayerPresence(val, partner).status == "offline" then
            Util.Print(((partner and partner.name) or val) .. " is currently offline.")
            return false
        end
        sent, unsentRemainder = Actions.SendWhisper(val, partner, text)
        pendingThreadId = state.activeThreadId
        pendingChannelName = "Whisper"
    elseif kind == "bnet" then
        local thread = Store.GetBNetThread(val)
        local bnInfo = Actions.GetBNetFriendInfo(val, thread and thread.lastAccountID or nil)
        if bnInfo and not bnInfo.isOnline then
            Util.Print((bnInfo.displayName or val) .. " is currently offline on Battle.net.")
            return false
        end
        sent, unsentRemainder = Actions.SendBNetWhisper(val, text, thread and thread.lastAccountID or nil)
        pendingThreadId = state.activeThreadId
        pendingChannelName = "Whisper"
    elseif kind == "party" then
        local party = Store.GetPartyById(val)
        if party and party.active then
            local isRaidWarn = false
            if state.groupSendMode == "RAID_WARNING" then
                sent, unsentRemainder = Actions.SendRaidWarning(text)
                isRaidWarn = true
            else
                sent, unsentRemainder = Actions.SendGroupChat(text, party.category)
            end
            pendingThreadId = state.activeThreadId
            local instCat = _G["LE_PARTY_CATEGORY_INSTANCE"] or (Enum and Enum.PartyCategory and Enum.PartyCategory.Instance) or 2
            pendingChannelName = isRaidWarn and "RaidWarning" or ((party.category == instCat) and "Instance" or (party.isRaid and "Raid" or "Party"))
        end
    elseif kind == "channel" then
        if val == "Local" then
            local langId, langName, isNonDefault = ChatUI.GetActiveSpokenLanguage()
            sent, unsentRemainder = Actions.SendChat(text, state.localSubMode, nil, langId)
            pendingThreadId = "channel:Local"
            pendingChannelName = (state.localSubMode == "YELL") and "Yell" or "Local"
            if isNonDefault and langName then
                pendingLangName = langName
            end
        elseif val == "Guild" then
            sent, unsentRemainder = Actions.SendChat(text, "GUILD")
            pendingThreadId = "channel:Guild"
            pendingChannelName = "Guild"
        elseif val == "Officer" then
            sent, unsentRemainder = Actions.SendChat(text, "OFFICER")
            pendingThreadId = "channel:Officer"
            pendingChannelName = "Officer"
        elseif val == "System" then
            Util.Print("System channel is command-only — start with / (e.g. /roll, /me, /dance).")
            return false
        else
            sent, unsentRemainder = Actions.SendChat(text, "CHANNEL", val)
            pendingThreadId = "channel:" .. val
            pendingChannelName = val
        end
    end

    if sent then
        local expandedText = Util.ExpandChatTokens and Util.ExpandChatTokens(Util.Trim(text)) or Util.Trim(text)
        finalizeSentMessage(text, expandedText, unsentRemainder, unsentRemainder, pendingThreadId, pendingChannelName, pendingLangName)
    end
end

function ChatUI.UpdateReplyBanner()
    if not ui.replyBanner or not ui.replyBannerText then
        return
    end
    local target = state.replyTarget
    local kind = ChatUI.ParseThreadId and ChatUI.ParseThreadId(state.activeThreadId) or nil
    local hideForSubTab = (kind == "party" and state.partySubTab ~= "chat")
    local matchesActive = target ~= nil and (
        target.threadId == state.activeThreadId
        or (state.activeThreadId == "all" and target.threadId == resolveAllChatComposeThreadId())
    )
    if target and not hideForSubTab and matchesActive then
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
    else
        ui.replyBannerText:SetText("")
        ui.replyBanner:Hide()
        if ui.typingBar and ui.composeBar then
            ui.typingBar:ClearAllPoints()
            ui.typingBar:SetPoint("BOTTOMLEFT", ui.composeBar, "TOPLEFT", 4, 1)
            ui.typingBar:SetPoint("BOTTOMRIGHT", ui.composeBar, "TOPRIGHT", -4, 1)
        end
    end
    if ChatUI.UpdateConversationPaneLayout then
        ChatUI.UpdateConversationPaneLayout()
    end
end

---@param target? SquawkerReplyTarget
function ChatUI.SetReplyTarget(target)
    if type(target) ~= "table" or type(target.msgId) ~= "string" or target.msgId == "" then
        ChatUI.ClearReplyTarget()
        return
    end
    state.replyTarget = target
    ChatUI.UpdateReplyBanner()
end

function ChatUI.ClearReplyTarget()
    if not state.replyTarget and (not ui.replyBanner or not ui.replyBanner:IsShown()) then
        return
    end
    state.replyTarget = nil
    ChatUI.UpdateReplyBanner()
end

function ChatUI.UpdateTypingIndicator()
    if not ui.typingText then
        return
    end
    local kind = ChatUI.ParseThreadId and ChatUI.ParseThreadId(state.activeThreadId) or nil
    if kind == "party" and state.partySubTab ~= "chat" then
        ui.typingText:SetText("")
        ui.typingText:Hide()
        return
    end
    local label = (ns.Typing and ns.Typing.FormatForThread)
        and ns.Typing.FormatForThread(state.activeThreadId, { allChatTarget = state.allChatTarget })
        or nil
    if label and label ~= "" then
        ui.typingText:SetText("|cffb4a892" .. label .. "|r")
        ui.typingText:Show()
    else
        ui.typingText:SetText("")
        ui.typingText:Hide()
    end
end

---@param rightPane Frame
function ChatUI.BuildComposeBar(rightPane)
    local composeH = ChatUI.COMPOSE_HEIGHT

    ui.composeBar = CreateFrame("Frame", nil, rightPane)
    ui.composeBar:SetPoint("BOTTOMLEFT", rightPane, "BOTTOMLEFT", 0, 0)
    ui.composeBar:SetPoint("BOTTOMRIGHT", rightPane, "BOTTOMRIGHT", 0, 0)
    ui.composeBar:SetHeight(composeH)

    -- Non-jumping typing status strip reserved between msgWrap and composeBar
    ui.typingBar = CreateFrame("Frame", nil, rightPane)
    ui.typingBar:SetPoint("BOTTOMLEFT", ui.composeBar, "TOPLEFT", 4, 1)
    ui.typingBar:SetPoint("BOTTOMRIGHT", ui.composeBar, "TOPRIGHT", -4, 1)
    ui.typingBar:SetHeight(14)

    ui.typingText = ui.typingBar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.typingText:SetAllPoints(ui.typingBar)
    ui.typingText:SetJustifyH("LEFT")
    ui.typingText:SetWordWrap(false)
    ui.typingText:Hide()

    if ns.Typing and ns.Typing.RegisterListener then
        ns.Typing.RegisterListener(function()
            ChatUI.UpdateTypingIndicator()
        end)
    end

    -- Dismissible reply context banner anchored flush above composeBar
    ui.replyBanner = CreateFrame("Frame", nil, rightPane)
    ui.replyBanner:SetPoint("BOTTOMLEFT", ui.composeBar, "TOPLEFT", 0, 2)
    ui.replyBanner:SetPoint("BOTTOMRIGHT", ui.composeBar, "TOPRIGHT", 0, 2)
    ui.replyBanner:SetHeight(20)
    local replyBg = ui.replyBanner:CreateTexture(nil, "BACKGROUND")
    replyBg:SetAllPoints(ui.replyBanner)
    replyBg:SetColorTexture(0.14, 0.12, 0.08, 0.92)
    Widgets.AddBorder(ui.replyBanner, Theme.BORDER)
    local replyAccent = ui.replyBanner:CreateTexture(nil, "ARTWORK")
    replyAccent:SetWidth(2)
    replyAccent:SetPoint("TOPLEFT", ui.replyBanner, "TOPLEFT", 1, -2)
    replyAccent:SetPoint("BOTTOMLEFT", ui.replyBanner, "BOTTOMLEFT", 1, 2)
    Widgets.SetColor(replyAccent, Theme.ACCENT)

    ui.replyBannerClose = CreateFrame("Button", nil, ui.replyBanner)
    ui.replyBannerClose:SetSize(18, 18)
    ui.replyBannerClose:SetPoint("RIGHT", ui.replyBanner, "RIGHT", -2, 0)
    local replyCloseFS = ui.replyBannerClose:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    replyCloseFS:SetPoint("CENTER", ui.replyBannerClose, "CENTER", 0, 0)
    replyCloseFS:SetText("x")
    replyCloseFS:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
    ui.replyBannerClose:SetScript("OnClick", function()
        Util.PlayUISound("click")
        ChatUI.ClearReplyTarget()
    end)

    ui.replyBannerText = ui.replyBanner:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.replyBannerText:SetPoint("LEFT", replyAccent, "RIGHT", 6, 0)
    ui.replyBannerText:SetPoint("RIGHT", ui.replyBannerClose, "LEFT", -4, 0)
    ui.replyBannerText:SetJustifyH("LEFT")
    ui.replyBannerText:SetWordWrap(false)
    ui.replyBanner:Hide()

    ui.targetCycleBtn = Widgets.CreateActionButton(ui.composeBar, "Say", function()
        local kind, val = ChatUI.ParseThreadId(state.activeThreadId)
        if kind == "channel" and val == "Local" then
            ChatUI.OpenLocalModeMenu()
        elseif kind == "party" then
            if Actions.CanSendRaidWarning and Actions.CanSendRaidWarning() then
                state.groupSendMode = (state.groupSendMode == "RAID_WARNING") and "GROUP" or "RAID_WARNING"
            else
                state.groupSendMode = "GROUP"
            end
            ChatUI.RenderActiveConversation()
        else
            ChatUI.OpenAllChatTargetMenu()
        end
    end)
    ui.targetCycleBtn:SetSize(64, composeH)
    ui.targetCycleBtn:SetPoint("LEFT", ui.composeBar, "LEFT", 0, 0)
    Widgets.AttachTooltip(ui.targetCycleBtn, "Send Target", "Click to switch where your message sends (Say/Yell, Raid/Raid Warning, or the All Chat channel).")

    local insertBtn = CreateFrame("Button", nil, ui.composeBar) --[[@as SquawkerStyledButton]]
    insertBtn:SetSize(composeH, composeH)
    insertBtn:SetPoint("RIGHT", ui.composeBar, "RIGHT", 0, 0)
    Widgets.StylePanel(insertBtn, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    local insertIcon = insertBtn:CreateTexture(nil, "OVERLAY")
    insertIcon:SetSize(15, 15)
    insertIcon:SetPoint("CENTER", insertBtn, "CENTER", 0, 0)
    insertIcon:SetTexture(ns.Config.LINK_ICON_PATH)
    insertIcon:SetVertexColor(0.86, 0.80, 0.66, 0.95)
    insertBtn._icon = insertIcon
    insertBtn._isHovered = false
    insertBtn._isActive = false

    ---@param isOpen? boolean
    function ChatUI.UpdateInsertButtonState(isOpen)
        if not ui.insertBtn then
            return
        end
        if isOpen ~= nil then
            ui.insertBtn._isActive = isOpen and true or false
        end
        local active = ui.insertBtn._isActive
        local hovered = ui.insertBtn._isHovered
        if active then
            Widgets.SetColor(ui.insertBtn._bg, Theme.TAB_ACTIVE)
            Widgets.SetBorderColor(ui.insertBtn, Theme.BORDER_GOLD)
            ui.insertBtn._icon:SetVertexColor(1.0, 0.86, 0.34, 1.0)
        elseif hovered then
            Widgets.SetColor(ui.insertBtn._bg, Theme.CONTROL_HOVER)
            Widgets.SetBorderColor(ui.insertBtn, Theme.BORDER_GOLD)
            ui.insertBtn._icon:SetVertexColor(1.0, 0.92, 0.60, 1.0)
        else
            Widgets.SetColor(ui.insertBtn._bg, Theme.CONTROL_BG)
            Widgets.SetBorderColor(ui.insertBtn, Theme.BORDER_SUBTLE)
            ui.insertBtn._icon:SetVertexColor(0.86, 0.80, 0.66, 0.95)
        end
    end

    insertBtn:SetScript("OnClick", function()
        if Util.PlayUISound then
            Util.PlayUISound("click")
        end
        if ChatUI.ToggleInsertPicker then
            ChatUI.ToggleInsertPicker(ui.insertBtn)
        end
    end)
    insertBtn:SetScript("OnEnter", function(self)
        self._isHovered = true
        ChatUI.UpdateInsertButtonState()
        if GameTooltip and GameTooltip.SetOwner then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Insert Link", 1, 0.82, 0)
            GameTooltip:AddLine("Insert a quest, bag item, equipped item, or your location into chat. You can also drag and drop items or spells onto the chat box.", 0.9, 0.88, 0.82, true)
            GameTooltip:Show()
        end
    end)
    insertBtn:SetScript("OnLeave", function(self)
        self._isHovered = false
        ChatUI.UpdateInsertButtonState()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    ui.insertBtn = insertBtn

    ui.inputWrap = CreateFrame("Frame", nil, ui.composeBar)
    ui.inputWrap:SetPoint("TOPLEFT", ui.composeBar, "TOPLEFT", 0, 0)
    ui.inputWrap:SetPoint("BOTTOMRIGHT", ui.insertBtn, "BOTTOMLEFT", -4, 0)
    ui.inputWrap:EnableMouse(true)
    Widgets.StylePanel(ui.inputWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    local function onComposeDragHoverEnter()
        if ChatUI.HasInsertableCursor and ChatUI.HasInsertableCursor() then
            Widgets.SetBorderColor(ui.inputWrap, Theme.BORDER_GOLD)
        end
    end
    local function onComposeDragHoverLeave()
        Widgets.SetBorderColor(ui.inputWrap, Theme.BORDER_SUBTLE)
    end
    ui.inputWrap:SetScript("OnReceiveDrag", function()
        ChatUI.HandleComposeCursorDrop()
    end)
    ui.inputWrap:SetScript("OnMouseUp", function()
        if ChatUI.HandleComposeCursorDrop() then
            return
        end
        if ui.composeInput then
            ui.composeInput:SetFocus()
        end
    end)
    ui.inputWrap:SetScript("OnEnter", onComposeDragHoverEnter)
    ui.inputWrap:SetScript("OnLeave", onComposeDragHoverLeave)

    ui.composeInput = CreateFrame("EditBox", nil, ui.inputWrap)
    ui.composeInput:SetPoint("TOPLEFT", ui.inputWrap, "TOPLEFT", 7, -1)
    ui.composeInput:SetPoint("BOTTOMRIGHT", ui.inputWrap, "BOTTOMRIGHT", -7, 1)
    ui.composeInput:SetScript("OnReceiveDrag", function()
        ChatUI.HandleComposeCursorDrop()
    end)
    ui.composeInput:SetScript("OnMouseUp", function()
        ChatUI.HandleComposeCursorDrop()
    end)
    ui.composeInput:SetScript("OnEnter", onComposeDragHoverEnter)
    ui.composeInput:SetScript("OnLeave", onComposeDragHoverLeave)
    ui.composeRightInset = -7
    ui.composeCounterShown = false
    ui.composeInput:SetFontObject("GameFontHighlight")
    Widgets.ApplyChatFont(ui.composeInput, Store.GetChatFontSize())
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
    Widgets.ApplyChatFont(ui.composePlaceholder, Store.GetChatFontSize())
    ui.composePlaceholder:SetPoint("LEFT", ui.composeInput, "LEFT", 0, 0)
    ui.composePlaceholder:SetPoint("RIGHT", ui.composeInput, "RIGHT", 0, 0)
    ui.composePlaceholder:SetJustifyH("LEFT")
    ui.composePlaceholder:SetWordWrap(false)
    ui.composePlaceholder:SetTextColor(0.56, 0.50, 0.40)

    ui.composeInput:SetScript("OnTextChanged", function(self, userInput)
        local text = self:GetText() or ""
        if userInput then
            if state.lastSlashFocusTime and (GetTime() - state.lastSlashFocusTime) < 0.08 then
                state.lastSlashFocusTime = nil
                if text == "//" then
                    self:SetText("/")
                    if self.SetCursorPosition then
                        self:SetCursorPosition(1)
                    end
                    text = "/"
                end
            else
                state.lastSlashFocusTime = nil
            end
            state.composeHistory:Reset()
            state.whisperAutocomplete = nil
            state.drafts[state.activeThreadId] = (text ~= "") and text or nil
            if ns.Typing and ns.Typing.NotifyTextChanged then
                ns.Typing.NotifyTextChanged(state.activeThreadId, text, { allChatTarget = state.allChatTarget })
            end
            refreshAutocompletePopup(text, false)
        else
            ChatUI.HideAutocompletePopup()
        end
        ui.composePlaceholder:SetShown(text == "")
        updateComposeCounter(text)
    end)
    ui.composeInput:SetScript("OnArrowPressed", function(_, key)
        if ui.autocompletePopup and ui.autocompletePopup:IsShown() and #acState.items > 0 then
            if key == "UP" then
                acState.selectedIndex = acState.selectedIndex - 1
                acState.userSelected = true
                renderAutocompletePopup()
                return
            elseif key == "DOWN" then
                acState.selectedIndex = acState.selectedIndex + 1
                acState.userSelected = true
                renderAutocompletePopup()
                return
            end
        end
        if key == "UP" then
            stepComposeHistory(-1)
        elseif key == "DOWN" then
            stepComposeHistory(1)
        end
    end)
    ui.composeInput:SetScript("OnEscapePressed", function(self)
        if ui.autocompletePopup and ui.autocompletePopup:IsShown() then
            ChatUI.HideAutocompletePopup()
            return
        end
        if state.replyTarget and ChatUI.ClearReplyTarget then
            ChatUI.ClearReplyTarget()
        end
        self:ClearFocus()
    end)
    ui.composeInput:SetScript("OnTabPressed", function()
        local reverse = IsShiftKeyDown and IsShiftKeyDown() or false
        if ui.autocompletePopup and ui.autocompletePopup:IsShown() and #acState.items > 0 then
            local selected = acState.items[acState.selectedIndex]
            if selected and (selected.kind == "bnet" or acState.userSelected) then
                applyAutocompleteItem(selected)
                return
            end
        end
        if ChatUI.AutocompleteWhisperTarget(reverse) then
            return
        end
        if autocompleteViaTabFallback(reverse) then
            return
        end
        ChatUI.CycleComposeTarget(reverse)
    end)
    ui.composeInput:SetScript("OnEnterPressed", function(self)
        if ui.autocompletePopup and ui.autocompletePopup:IsShown() and #acState.items > 0 then
            local selected = acState.items[acState.selectedIndex]
            local currentText = self:GetText() or ""
            if selected and (
                selected.kind == "bnet"
                or (not selected.isExact and Util.Trim(selected.insertText):lower() ~= Util.Trim(currentText):lower())
            ) then
                applyAutocompleteItem(selected)
                return
            end
            ChatUI.HideAutocompletePopup()
        end
        state.lastComposeEnterTime = GetTime()
        local handedOff = sendFromComposeBox()
        if not handedOff then
            self:ClearFocus()
        end
    end)
    ui.composeInput:SetScript("OnEditFocusGained", function()
        state.isFocused = true
        if ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.NotifyInteraction then
            ns.UI.MainWindow.NotifyInteraction()
        end
        local prevUnread = Store.GetTotalUnread and Store.GetTotalUnread() or 0
        ChatUI.ClearUnreadForActiveView()
        local nextUnread = Store.GetTotalUnread and Store.GetTotalUnread() or 0
        if nextUnread ~= prevUnread then
            ChatUI.NotifyExternalBadges()
            ChatUI.RenderSidebar()
        end
        Widgets.SetColor(ui.inputWrap._bg, Theme.CONTROL_HOVER)
    end)
    ui.composeInput:SetScript("OnEditFocusLost", function()
        state.lastSlashFocusTime = nil
        ChatUI.HideAutocompletePopup()
        invalidateAutocompleteCache()
        Widgets.SetColor(ui.inputWrap._bg, Theme.CONTROL_BG)
        if ns.Typing and ns.Typing.NotifyStopped then
            ns.Typing.NotifyStopped()
        end
    end)

    -- Autocomplete suggestion popover anchored above composeBar / replyBanner / typingBar
    local acPopup = CreateFrame("Frame", nil, rightPane)
    acPopup:SetSize(AUTOCOMPLETE_POPUP_WIDTH, AUTOCOMPLETE_ROW_HEIGHT + (AUTOCOMPLETE_PADDING * 2))
    acPopup:SetPoint("BOTTOMLEFT", ui.composeBar, "TOPLEFT", 0, 3)
    acPopup:EnableMouse(true)
    if acPopup.SetFrameLevel and rightPane.GetFrameLevel then
        acPopup:SetFrameLevel((rightPane:GetFrameLevel() or 10) + 25)
    end
    Widgets.StylePanel(acPopup, Theme.PANEL_BG, Theme.BORDER_GOLD)
    acPopup._rows = {}

    for rowIdx = 1, MAX_AUTOCOMPLETE_ROWS do
        local row = CreateFrame("Button", nil, acPopup)
        row:SetHeight(AUTOCOMPLETE_ROW_HEIGHT)
        row:SetPoint("TOPLEFT", acPopup, "TOPLEFT", AUTOCOMPLETE_PADDING, -(AUTOCOMPLETE_PADDING + (rowIdx - 1) * AUTOCOMPLETE_ROW_HEIGHT))
        row:SetPoint("TOPRIGHT", acPopup, "TOPRIGHT", -AUTOCOMPLETE_PADDING, -(AUTOCOMPLETE_PADDING + (rowIdx - 1) * AUTOCOMPLETE_ROW_HEIGHT))

        local rowBg = row:CreateTexture(nil, "BACKGROUND")
        rowBg:SetAllPoints(row)
        rowBg:SetColorTexture(0, 0, 0, 0)
        row._bg = rowBg

        local subtextFS = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        subtextFS:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        subtextFS:SetJustifyH("RIGHT")
        subtextFS:SetWordWrap(false)
        row._subtext = subtextFS

        local labelFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        labelFS:SetPoint("LEFT", row, "LEFT", 6, 0)
        labelFS:SetPoint("RIGHT", subtextFS, "LEFT", -8, 0)
        labelFS:SetJustifyH("LEFT")
        labelFS:SetWordWrap(false)
        row._label = labelFS

        row:SetScript("OnEnter", function(self)
            if self._itemIndex and acState.items[self._itemIndex] then
                acState.selectedIndex = self._itemIndex
                acState.userSelected = true
                renderAutocompletePopup()
            end
        end)
        row:SetScript("OnMouseDown", function(self)
            if self._itemIndex and acState.items[self._itemIndex] then
                applyAutocompleteItem(acState.items[self._itemIndex])
            end
        end)
        row:Hide()
        acPopup._rows[rowIdx] = row
    end

    acPopup:Hide()
    ui.autocompletePopup = acPopup
    if ns.FocusGuard and ns.FocusGuard.Register then
        ns.FocusGuard.Register(ui.composeInput, {
            worldOnly = false,
            borderFrame = ui.inputWrap,
            onRollback = function(restoredText)
                if state.activeThreadId then
                    state.drafts[state.activeThreadId] = (restoredText ~= "") and restoredText or nil
                end
                if ui.composePlaceholder then
                    ui.composePlaceholder:SetShown(restoredText == "")
                end
                updateComposeCounter(restoredText)
            end,
        })
    end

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
