---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Config = ns.Config
local Store = ns.Store

---@return SquawkerConfig?
local function getConfig()
    local db = Store.GetDB()
    return db and db.config or nil
end

---@return SquawkerChatWindowConfig?
local function getChatConfig()
    local cfg = getConfig()
    return cfg and cfg.chatWindow or nil
end

---@param getContainer fun(): table?
---@param field string
---@param defaultVal boolean
---@return fun(): boolean getter, fun(enabled: boolean) setter
local function makeBoolSetting(getContainer, field, defaultVal)
    local function getter()
        local container = getContainer()
        if not container then
            return defaultVal
        end
        if defaultVal then
            return container[field] ~= false
        end
        return container[field] == true
    end
    local function setter(enabled)
        local container = getContainer()
        if not container then
            return
        end
        container[field] = enabled and true or false
    end
    return getter, setter
end

---@param getContainer fun(): table?
---@param mapField string
---@param lowercaseKey? boolean
---@return fun(key: string): boolean isSet, fun(key: string): boolean toggle
local function makeMapToggle(getContainer, mapField, lowercaseKey)
    local function isSet(key)
        local container = getContainer()
        if not container or type(container[mapField]) ~= "table" or type(key) ~= "string" or key == "" then
            return false
        end
        local k = lowercaseKey and key:lower() or key
        return container[mapField][k] and true or false
    end
    local function toggle(key)
        local container = getContainer()
        if not container or type(key) ~= "string" or key == "" then
            return false
        end
        local map = container[mapField]
        if type(map) ~= "table" then
            map = {}
            container[mapField] = map
        end
        local k = lowercaseKey and key:lower() or key
        if map[k] then
            map[k] = nil
            return false
        end
        map[k] = true
        return true
    end
    return isSet, toggle
end

---@param field string
---@return fun(): string[] getList, fun(): string getText, fun(input: string|string[]|nil): string[] setList
local function makeKeywordList(field)
    local function getList()
        local cw = getChatConfig()
        local list = cw and cw[field] or nil
        if type(list) ~= "table" then
            return {}
        end
        return list
    end
    local function getText()
        local list = getList()
        if #list == 0 then
            return ""
        end
        return table.concat(list, ", ")
    end
    local function setList(input)
        local parsed = Util.ParseKeywordList(input)
        local cw = getChatConfig()
        if cw then
            cw[field] = parsed
        end
        return parsed
    end
    return getList, getText, setList
end

---@param target table
---@param defaultPoint FramePoint
---@param point? FramePoint
---@param relativePoint? FramePoint
---@param x? number
---@param y? number
local function applyPosition(target, defaultPoint, point, relativePoint, x, y)
    target.point = point or defaultPoint
    target.relativePoint = relativePoint or defaultPoint
    target.x = math.floor((x or 0) + 0.5)
    target.y = math.floor((y or 0) + 0.5)
end

---@param target table
---@param defaultW number
---@param defaultH number
---@param width? number
---@param height? number
local function applySize(target, defaultW, defaultH, width, height)
    target.width = math.floor((width or defaultW) + 0.5)
    target.height = math.floor((height or defaultH) + 0.5)
end

-- ============================================================================
-- Window & Chat Geometry
-- ============================================================================

---@return SquawkerWindowConfig
function Store.GetWindowConfig()
    local cfg = getConfig()
    if not cfg then
        return Store.CreateDefaultWindowConfig()
    end
    return cfg.window
end

---@param point? FramePoint
---@param relativePoint? FramePoint
---@param x? number
---@param y? number
function Store.SaveWindowPosition(point, relativePoint, x, y)
    local cfg = getConfig()
    if cfg then
        applyPosition(cfg.window, "CENTER", point, relativePoint, x, y)
    end
end

---@param shown boolean
function Store.SetWindowShown(shown)
    local cfg = getConfig()
    if cfg then
        cfg.window.shown = shown and true or false
    end
end

---@param collapsed boolean
function Store.SetWindowCollapsed(collapsed)
    local cfg = getConfig()
    if cfg then
        cfg.window.collapsed = collapsed and true or false
    end
end

---@param width number
---@param height number
function Store.SaveWindowSize(width, height)
    local cfg = getConfig()
    if cfg then
        applySize(cfg.window, ns.Layout.MAIN_WIDTH, ns.Layout.MAIN_HEIGHT, width, height)
    end
end

---@return SquawkerChatWindowConfig
function Store.GetChatWindowConfig()
    local cw = getChatConfig()
    if not cw then
        return Store.CreateDefaultChatWindowConfig()
    end
    return cw
end

---@param point? FramePoint
---@param relativePoint? FramePoint
---@param x? number
---@param y? number
function Store.SaveChatWindowPosition(point, relativePoint, x, y)
    local cw = getChatConfig()
    if cw then
        applyPosition(cw, "CENTER", point, relativePoint, x, y)
    end
end

---@return SquawkerProfileWindowConfig?
function Store.GetProfileWindowPosition()
    local cfg = getConfig()
    local pw = cfg and cfg.profileWindow or nil
    if type(pw) ~= "table" or type(pw.point) ~= "string" or type(pw.x) ~= "number" or type(pw.y) ~= "number" then
        return nil
    end
    return pw
end

---@param point? FramePoint
---@param relativePoint? FramePoint
---@param x? number
---@param y? number
function Store.SaveProfileWindowPosition(point, relativePoint, x, y)
    local cfg = getConfig()
    if not cfg then
        return
    end
    local pw = {}
    applyPosition(pw, "TOPLEFT", point, relativePoint, x, y)
    cfg.profileWindow = pw
end

---@param width number
---@param height number
function Store.SaveChatWindowSize(width, height)
    local cw = getChatConfig()
    if cw then
        applySize(cw, ns.Layout.CHAT_WIDTH, ns.Layout.CHAT_HEIGHT, width, height)
    end
end

---@return "auto"|"horizontal"|"vertical"
function Store.GetChatLayoutMode()
    local cw = getChatConfig()
    local mode = cw and cw.chatLayoutMode or nil
    if mode == "horizontal" or mode == "vertical" then
        return mode
    end
    return "auto"
end

---@param mode? string
function Store.SetChatLayoutMode(mode)
    local cw = getChatConfig()
    if not cw then
        return
    end
    if mode == "horizontal" or mode == "vertical" then
        cw.chatLayoutMode = mode
    else
        cw.chatLayoutMode = "auto"
    end
end

function Store.ResetWindowLayout()
    local cfg = getConfig()
    if not cfg then
        return
    end
    local cw = getChatConfig()
    if cw then
        cw.point = "CENTER"
        cw.relativePoint = "CENTER"
        cw.x = 0
        cw.y = 0
        cw.width = ns.Layout.CHAT_WIDTH
        cw.height = ns.Layout.CHAT_HEIGHT
        cw.collapsed = false
        cw.locked = false
    end
    cfg.profileWindow = nil
    if type(cfg.minimap) == "table" then
        cfg.minimap.angle = 220
    end
end

---@param shown boolean
function Store.SetChatWindowShown(shown)
    local cw = getChatConfig()
    if cw then
        cw.shown = shown and true or false
    end
end

---@param collapsed boolean
function Store.SetChatWindowCollapsed(collapsed)
    local cw = getChatConfig()
    if cw then
        cw.collapsed = collapsed and true or false
    end
end

function Store.MigrateLegacyPerCharSettings()
    local owner = Util.GetSelfGUID()
    if not owner then
        return
    end

    local cfg = getConfig()
    if cfg and cfg.whisperInviteEnabled ~= nil then
        if type(cfg.whisperInviteEnabledByChar) ~= "table" then
            cfg.whisperInviteEnabledByChar = {}
        end
        if cfg.whisperInviteEnabledByChar[owner] == nil then
            cfg.whisperInviteEnabledByChar[owner] = cfg.whisperInviteEnabled == true
        end
        cfg.whisperInviteEnabled = nil
    end

    local cw = getChatConfig()
    if cw and type(cw.lastThreadId) == "string" and cw.lastThreadId ~= "" then
        if type(cw.lastThreadIds) ~= "table" then
            cw.lastThreadIds = {}
        end
        if cw.lastThreadIds[owner] == nil then
            cw.lastThreadIds[owner] = cw.lastThreadId
        end
        cw.lastThreadId = nil
    end
end

---@return string?
function Store.GetLastChatThread()
    local cw = getChatConfig()
    if not cw then
        return nil
    end
    local owner = Util.GetSelfGUID()
    if owner then
        if type(cw.lastThreadIds) == "table" and type(cw.lastThreadIds[owner]) == "string" and cw.lastThreadIds[owner] ~= "" then
            return cw.lastThreadIds[owner]
        end
        if type(cw.lastThreadId) == "string" and cw.lastThreadId ~= "" then
            local migrated = cw.lastThreadId
            if type(cw.lastThreadIds) ~= "table" then
                cw.lastThreadIds = {}
            end
            cw.lastThreadIds[owner] = migrated
            cw.lastThreadId = nil
            return migrated
        end
        return nil
    end
    if type(cw.lastThreadId) == "string" and cw.lastThreadId ~= "" then
        return cw.lastThreadId
    end
    return nil
end

---@param threadId? string
function Store.SetLastChatThread(threadId)
    local cw = getChatConfig()
    if not cw then
        return
    end
    local owner = Util.GetSelfGUID()
    if owner then
        if type(cw.lastThreadIds) ~= "table" then
            cw.lastThreadIds = {}
        end
        cw.lastThreadIds[owner] = (type(threadId) == "string" and threadId ~= "") and threadId or nil
        cw.lastThreadId = nil
        return
    end
    cw.lastThreadId = threadId
end

---@return "chat"|"social"|"analytics"
function Store.GetMainActiveTab()
    local cw = getChatConfig()
    local tab = cw and cw.lastTab or nil
    if tab == "analytics" or tab == "social" then
        return tab
    end
    return "chat"
end

---@param tab string
function Store.SetMainActiveTab(tab)
    local cw = getChatConfig()
    if cw and (tab == "chat" or tab == "social" or tab == "analytics") then
        cw.lastTab = tab
    end
end

-- ============================================================================
-- Boolean Settings & Set-Map Toggles
-- ============================================================================

Store.GetFriendAlertsEnabled, Store.SetFriendAlertsEnabled = makeBoolSetting(getConfig, "friendAlerts", true)
Store.GetAutoAcceptSharedQuests, Store.SetAutoAcceptSharedQuests = makeBoolSetting(getConfig, "autoAcceptSharedQuests", false)
Store.GetAutoThankStrangerBuffs, Store.SetAutoThankStrangerBuffs = makeBoolSetting(getConfig, "autoThankStrangerBuffs", false)
Store.GetShareDingMilestones, Store.SetShareDingMilestones = makeBoolSetting(getConfig, "shareDingMilestones", true)
Store.GetDingNormalChat, Store.SetDingNormalChat = makeBoolSetting(getConfig, "dingNormalChat", false)

---@return boolean
function Store.GetWhisperInviteEnabled()
    local cfg = getConfig()
    if not cfg then
        return false
    end
    local owner = Util.GetSelfGUID()
    if owner then
        if type(cfg.whisperInviteEnabledByChar) == "table" and cfg.whisperInviteEnabledByChar[owner] ~= nil then
            return cfg.whisperInviteEnabledByChar[owner] == true
        end
        if cfg.whisperInviteEnabled ~= nil then
            local migrated = cfg.whisperInviteEnabled == true
            if type(cfg.whisperInviteEnabledByChar) ~= "table" then
                cfg.whisperInviteEnabledByChar = {}
            end
            cfg.whisperInviteEnabledByChar[owner] = migrated
            cfg.whisperInviteEnabled = nil
            return migrated
        end
        return false
    end
    return cfg.whisperInviteEnabled == true
end

---@param enabled boolean
function Store.SetWhisperInviteEnabled(enabled)
    local cfg = getConfig()
    if not cfg then
        return
    end
    local val = enabled and true or false
    local owner = Util.GetSelfGUID()
    if owner then
        if type(cfg.whisperInviteEnabledByChar) ~= "table" then
            cfg.whisperInviteEnabledByChar = {}
        end
        cfg.whisperInviteEnabledByChar[owner] = val
        cfg.whisperInviteEnabled = nil
        return
    end
    cfg.whisperInviteEnabled = val
end

Store.IsFriendPinned, Store.ToggleFriendPinned = makeMapToggle(getConfig, "pinnedFriends", true)

local DEFAULT_WHISPER_INVITE_KEYWORDS = { "inv", "invite", "+1" }

---@return "both"|"guild"|"friends"
function Store.GetWhisperInviteScope()
    local cfg = getConfig()
    local scope = cfg and cfg.whisperInviteScope or nil
    if scope == "guild" or scope == "friends" then
        return scope
    end
    return "both"
end

---@param scope? string
function Store.SetWhisperInviteScope(scope)
    local cfg = getConfig()
    if not cfg then
        return
    end
    if scope == "guild" or scope == "friends" then
        cfg.whisperInviteScope = scope
    else
        cfg.whisperInviteScope = "both"
    end
end

---@return string[]
function Store.GetWhisperInviteKeywords()
    local cfg = getConfig()
    local list = cfg and cfg.whisperInviteKeywords or nil
    if type(list) == "table" then
        return list
    end
    return DEFAULT_WHISPER_INVITE_KEYWORDS
end

---@return string
function Store.GetWhisperInviteKeywordsText()
    local list = Store.GetWhisperInviteKeywords()
    if #list == 0 then
        return ""
    end
    return table.concat(list, ", ")
end

---@param input string|string[]|nil
---@return string[]
function Store.SetWhisperInviteKeywords(input)
    local parsed = Util.ParseKeywordList(input)
    local cfg = getConfig()
    if cfg then
        cfg.whisperInviteKeywords = parsed
    end
    return parsed
end

Store.GetChatCaptureEnter, Store.SetChatCaptureEnter = makeBoolSetting(getChatConfig, "captureEnter", true)
Store.GetAutoReleaseFocusOnMove, Store.SetAutoReleaseFocusOnMove = makeBoolSetting(getChatConfig, "autoReleaseFocusOnMove", true)
Store.GetSendTypingIndicators, Store.SetSendTypingIndicators = makeBoolSetting(getChatConfig, "sendTypingIndicators", true)
Store.GetCaptureNpcChat, Store.SetCaptureNpcChat = makeBoolSetting(getChatConfig, "captureNpcChat", false)
Store.GetHighlightMentions, Store.SetHighlightMentions = makeBoolSetting(getChatConfig, "highlightMentions", true)
Store.GetKeywordAlertSound, Store.SetKeywordAlertSound = makeBoolSetting(getChatConfig, "keywordAlertSound", true)
Store.GetChatFoldSpam, Store.SetChatFoldSpam = makeBoolSetting(getChatConfig, "foldSpam", true)
Store.GetUISoundsEnabled, Store.SetUISoundsEnabled = makeBoolSetting(getChatConfig, "uiSounds", true)
Store.GetHideBlizzardChat, Store.SetHideBlizzardChat = makeBoolSetting(getChatConfig, "hideBlizzardChat", false)
Store.GetHideBlizzardDamageMeter, Store.SetHideBlizzardDamageMeter = makeBoolSetting(getChatConfig, "hideBlizzardDamageMeter", false)
Store.GetWindowLocked, Store.SetWindowLocked = makeBoolSetting(getChatConfig, "locked", false)
Store.GetAutoCollapseInCombat, Store.SetAutoCollapseInCombat = makeBoolSetting(getChatConfig, "autoCollapseInCombat", false)
Store.GetChatSidebarCollapsed, Store.SetChatSidebarCollapsed = makeBoolSetting(getChatConfig, "sidebarCollapsed", false)
Store.GetSyncBlizzardChannelColors, Store.SetSyncBlizzardChannelColors = makeBoolSetting(getChatConfig, "syncBlizzardChannelColors", false)

Store.GetKeywordAlerts, Store.GetKeywordAlertsText, Store.SetKeywordAlerts = makeKeywordList("keywordAlerts")
Store.GetFilterKeywords, Store.GetFilterKeywordsText, Store.SetFilterKeywords = makeKeywordList("filterKeywords")

Store.IsChatChannelHidden, Store.ToggleChatChannelHidden = makeMapToggle(getChatConfig, "hiddenChannels", false)
Store.IsChatChannelMuted, Store.ToggleChatChannelMuted = makeMapToggle(getChatConfig, "mutedChannels", false)
local isChannelMuted, rawToggleChannelMuted = makeMapToggle(getConfig, "mutedChannels", false)
Store.IsChannelMuted = isChannelMuted
---@param key? string
---@return boolean
function Store.ToggleChannelMuted(key)
    local res = rawToggleChannelMuted(key)
    if Store.InvalidateAnalyticsTotalsCache then
        Store.InvalidateAnalyticsTotalsCache()
    end
    return res
end

-- ============================================================================
-- Keywords, Content Filter & Font Size
-- ============================================================================

---@return string[] keywords, string? selfFirstName
function Store.GetActiveAlertKeywords()
    local keywords = Store.GetKeywordAlerts()
    local selfName = Store.GetHighlightMentions() and Util.GetSelfFirstName() or nil
    return keywords, selfName
end

local NON_FILTERABLE_CHANNELS = {
    whisper = true,
    party = true,
    raid = true,
    raidwarning = true,
    instance = true,
    guild = true,
    officer = true,
    system = true,
    combat = true,
}

---@param channelName? string
---@return boolean
function Store.IsFilterablePublicChannel(channelName)
    if type(channelName) ~= "string" or channelName == "" then
        return false
    end
    return not NON_FILTERABLE_CHANNELS[channelName:lower()]
end

---@param phrase string
---@return boolean added
function Store.AddFilterKeyword(phrase)
    local clean = Util.Trim(phrase)
    if #clean < 2 then
        return false
    end
    local current = Store.GetFilterKeywords()
    local combined = {}
    for i = 1, #current do
        combined[i] = current[i]
    end
    table.insert(combined, clean)
    local before = #current
    local updated = Store.SetFilterKeywords(combined)
    return #updated > before
end

---@return "collapse"|"dim"|"hide"
function Store.GetFilterMode()
    local cw = getChatConfig()
    local mode = cw and cw.filterMode or nil
    if mode == "dim" or mode == "hide" or mode == "collapse" then
        return mode
    end
    return "collapse"
end

---@param mode string
function Store.SetFilterMode(mode)
    local cw = getChatConfig()
    if not cw then
        return
    end
    if mode ~= "collapse" and mode ~= "dim" and mode ~= "hide" then
        mode = "collapse"
    end
    cw.filterMode = mode
end

---@return integer
function Store.GetChatFontSize()
    local cw = getChatConfig()
    if not cw then
        return 13
    end
    local sz = cw.fontSize
    if type(sz) ~= "number" or sz < 10 or sz > 18 then
        return 13
    end
    return math.floor(sz + 0.5)
end

---@param size integer
function Store.SetChatFontSize(size)
    local cw = getChatConfig()
    if not cw then
        return
    end
    cw.fontSize = math.max(10, math.min(18, math.floor((size or 13) + 0.5)))
end

---@return string
function Store.GetChatFontFamily()
    local cw = getChatConfig()
    local val = cw and cw.fontFamily or nil
    if type(val) ~= "string" or val == "" then
        return "default"
    end
    return val
end

---@param fontKey? string
function Store.SetChatFontFamily(fontKey)
    local cw = getChatConfig()
    if not cw then
        return
    end
    cw.fontFamily = (type(fontKey) == "string" and fontKey ~= "") and fontKey or "default"
end

---@return "none"|"shadow"|"outline"
function Store.GetChatFontStyle()
    local cw = getChatConfig()
    local val = cw and cw.fontStyle or nil
    if val == "shadow" or val == "outline" or val == "none" then
        return val
    end
    return "none"
end

---@param style? string
function Store.SetChatFontStyle(style)
    local cw = getChatConfig()
    if not cw then
        return
    end
    if style ~= "none" and style ~= "shadow" and style ~= "outline" then
        style = "none"
    end
    cw.fontStyle = style
end

-- ============================================================================
-- Sidebar Sections & Per-Character DM State
-- ============================================================================

---@param sectionKey string
---@return boolean
function Store.IsChatSectionCollapsed(sectionKey)
    local cw = getChatConfig()
    if not cw or type(cw.collapsedSections) ~= "table" or type(sectionKey) ~= "string" then
        return false
    end
    return cw.collapsedSections[sectionKey] and true or false
end

---@param sectionKey string
---@param collapsed boolean
function Store.SetChatSectionCollapsed(sectionKey, collapsed)
    local cw = getChatConfig()
    if not cw or type(sectionKey) ~= "string" or sectionKey == "" then
        return
    end
    local map = cw.collapsedSections
    if type(map) ~= "table" then
        if not collapsed then
            return
        end
        map = {}
        cw.collapsedSections = map
    end
    map[sectionKey] = collapsed and true or nil
end

---@param sectionKey string
---@return boolean nowCollapsed
function Store.ToggleChatSectionCollapsed(sectionKey)
    local nowCollapsed = not Store.IsChatSectionCollapsed(sectionKey)
    Store.SetChatSectionCollapsed(sectionKey, nowCollapsed)
    return nowCollapsed
end

---@param partnerKey string
---@return string
local function getDismissedDMKey(partnerKey)
    local owner = Util.GetSelfGUID() or "default"
    return owner .. "|" .. partnerKey:lower()
end

---@param partnerKey string
function Store.DismissDM(partnerKey)
    local cw = getChatConfig()
    if not cw or type(partnerKey) ~= "string" or partnerKey == "" then
        return
    end
    if type(cw.dismissedDMs) ~= "table" then
        cw.dismissedDMs = {}
    end
    local key = getDismissedDMKey(partnerKey)
    cw.dismissedDMs[key] = time()
    if type(cw.pinnedDMs) == "table" then
        cw.pinnedDMs[key] = nil
    end
    if Store.ClearUnread then
        local unreadKey = (partnerKey:sub(1, 5) == "bnet:") and partnerKey or ("dm:" .. partnerKey)
        Store.ClearUnread(unreadKey)
    end
end

---@param partnerKey string
function Store.UndismissDM(partnerKey)
    local cw = getChatConfig()
    if not cw or type(cw.dismissedDMs) ~= "table" or type(partnerKey) ~= "string" then
        return
    end
    cw.dismissedDMs[getDismissedDMKey(partnerKey)] = nil
end

---@param partnerKey string
---@return integer?
function Store.GetDMDismissedAt(partnerKey)
    local cw = getChatConfig()
    if not cw or type(cw.dismissedDMs) ~= "table" or type(partnerKey) ~= "string" then
        return nil
    end
    return cw.dismissedDMs[getDismissedDMKey(partnerKey)]
end

---@param create boolean
---@return table<string, integer>?
local function getPinnedDMMap(create)
    local cw = getChatConfig()
    if not cw then
        return nil
    end
    if type(cw.pinnedDMs) ~= "table" then
        if not create then
            return nil
        end
        cw.pinnedDMs = {}
    end
    return cw.pinnedDMs
end

---@param partnerKey string Player key, or "bnet:<key>" for Battle.net threads
---@return integer? pinOrder
function Store.GetDMPinOrder(partnerKey)
    if type(partnerKey) ~= "string" or partnerKey == "" then
        return nil
    end
    local map = getPinnedDMMap(false)
    local v = map and map[getDismissedDMKey(partnerKey)]
    return (type(v) == "number") and v or nil
end

---@param partnerKey string
---@return boolean
function Store.IsDMPinned(partnerKey)
    return Store.GetDMPinOrder(partnerKey) ~= nil
end

---@param partnerKey string
---@param pinned boolean
function Store.SetDMPinned(partnerKey, pinned)
    if type(partnerKey) ~= "string" or partnerKey == "" then
        return
    end
    local map = getPinnedDMMap(pinned)
    if not map then
        return
    end
    local key = getDismissedDMKey(partnerKey)
    if not pinned then
        map[key] = nil
        return
    end
    if map[key] then
        return
    end
    local maxOrder = 0
    for _, order in pairs(map) do
        if type(order) == "number" and order > maxOrder then
            maxOrder = order
        end
    end
    map[key] = maxOrder + 1
end

---@param partnerKey string
---@return boolean pinned New pinned state
function Store.ToggleDMPinned(partnerKey)
    local pinned = not Store.IsDMPinned(partnerKey)
    Store.SetDMPinned(partnerKey, pinned)
    return pinned
end

-- ============================================================================
-- Minimap, Muted Channels, Timestamps, Sounds, Opacity & Retention
-- ============================================================================

---@return SquawkerMinimapConfig
function Store.GetMinimapConfig()
    local cfg = getConfig()
    if not cfg then
        return { angle = 225, hidden = false }
    end
    return cfg.minimap
end

---@param angle number
function Store.SetMinimapAngle(angle)
    local cfg = getConfig()
    if cfg then
        cfg.minimap.angle = angle
    end
end

---@param hidden boolean
function Store.SetMinimapHidden(hidden)
    local cfg = getConfig()
    if cfg then
        cfg.minimap.hidden = hidden and true or false
    end
end

---@return integer
function Store.GetMutedChannelCount()
    local cfg = getConfig()
    if not cfg or type(cfg.mutedChannels) ~= "table" then
        return 0
    end
    local n = 0
    for _, muted in pairs(cfg.mutedChannels) do
        if muted then
            n = n + 1
        end
    end
    return n
end

---@return table<integer, boolean>?
function Store.GetMutedChannelIds()
    local db = Store.GetDB()
    if not db or not db.config or not db.config.mutedChannels or not db.channelToId then
        return nil
    end
    ---@type table<integer, boolean>?
    local mutedIds = nil
    for name, muted in pairs(db.config.mutedChannels) do
        if muted then
            local cid = db.channelToId[name]
            if cid then
                mutedIds = mutedIds or {}
                mutedIds[cid] = true
            end
        end
    end
    return mutedIds
end

---@return string
function Store.GetChatTimestampMode()
    local cw = getChatConfig()
    local mode = cw and cw.timestampFormat or nil
    if type(mode) ~= "string" or mode == "" then
        return "wow"
    end
    return mode
end

---@param mode string
function Store.SetChatTimestampMode(mode)
    local cw = getChatConfig()
    if not cw then
        return
    end
    cw.timestampFormat = (type(mode) == "string" and mode ~= "") and mode or "wow"
end

---@return string
function Store.GetChatAlertSound()
    local defaultSound = (ns.AlertSounds and ns.AlertSounds.DEFAULT) or "tell"
    local cw = getChatConfig()
    if not cw then
        return defaultSound
    end
    local val = cw.alertSound
    local byKey = ns.AlertSounds and ns.AlertSounds.BY_KEY
    if type(val) == "string" and (not byKey or byKey[val]) then
        return val
    end
    return defaultSound
end

---@param soundKey string
function Store.SetChatAlertSound(soundKey)
    local cw = getChatConfig()
    if not cw then
        return
    end
    local byKey = ns.AlertSounds and ns.AlertSounds.BY_KEY
    local val = (type(soundKey) == "string" and (not byKey or byKey[soundKey])) and soundKey or "none"
    cw.alertSound = val
    cw.whisperSound = (val ~= "none")
end

---@return boolean
function Store.GetChatWhisperSound()
    return Store.GetChatAlertSound() ~= "none"
end

---@param enabled boolean
function Store.SetChatWhisperSound(enabled)
    local defaultSound = (ns.AlertSounds and ns.AlertSounds.DEFAULT) or "tell"
    if enabled then
        local current = Store.GetChatAlertSound()
        Store.SetChatAlertSound(current ~= "none" and current or defaultSound)
    else
        Store.SetChatAlertSound("none")
    end
end

---@return number
function Store.GetWindowOpacity()
    local cfg = getConfig()
    if not cfg then
        return 1.0
    end
    local alpha = cfg.windowOpacity
    if type(alpha) ~= "number" or alpha < 0.65 or alpha > 1.0 then
        return 1.0
    end
    return alpha
end

---@param alpha number
function Store.SetWindowOpacity(alpha)
    local cfg = getConfig()
    if cfg then
        cfg.windowOpacity = math.max(0.65, math.min(1.0, tonumber(alpha) or 1.0))
    end
end

---@return number?
function Store.GetIdleOpacity()
    local cfg = getConfig()
    if not cfg then
        return nil
    end
    local alpha = cfg.idleOpacity
    if type(alpha) ~= "number" or alpha <= 0 then
        return nil
    end
    if alpha < 0.20 then
        return 0.20
    elseif alpha > 0.90 then
        return 0.90
    end
    return alpha
end

---@param alpha? number
function Store.SetIdleOpacity(alpha)
    local cfg = getConfig()
    if not cfg then
        return
    end
    local num = tonumber(alpha)
    if not num or num <= 0 then
        cfg.idleOpacity = nil
        return
    end
    cfg.idleOpacity = math.max(0.20, math.min(0.90, num))
end

---@param maxPerPlayer? integer
---@param maxTotal? integer
function Store.SetRetentionLimits(maxPerPlayer, maxTotal)
    local db = Store.GetDB()
    if not db or not db.config then
        return
    end
    local prevPerPlayer = db.config.maxMessagesPerPlayer
    local loweredPerPlayer = false
    if type(maxPerPlayer) == "number" then
        local nextPerPlayer = math.max(20, math.min(5000, math.floor(maxPerPlayer + 0.5)))
        db.config.maxMessagesPerPlayer = nextPerPlayer
        loweredPerPlayer = (prevPerPlayer == nil) or (nextPerPlayer < prevPerPlayer)
    end
    if type(maxTotal) == "number" then
        db.config.maxTotalMessages = math.max(1000, math.min(200000, math.floor(maxTotal + 0.5)))
    end
    if loweredPerPlayer then
        for _, p in pairs(db.players) do
            Store.PrunePlayerMessages(p, db.config.maxMessagesPerPlayer)
        end
    end
    if (db.totalMessages or 0) > db.config.maxTotalMessages then
        Store.PruneGlobalMessageCap()
    end
end

---@return integer totalMessages, integer maxPerPlayer, integer maxTotal, integer playerCount, integer archivedParties
function Store.GetStorageSummary()
    local db = Store.GetDB()
    local total, maxPer, maxTotal = Store.GetRetentionStats()
    local playerCount = 0
    if db and type(db.players) == "table" then
        for _ in pairs(db.players) do
            playerCount = playerCount + 1
        end
    end
    local archivedCount = (Store.GetArchivedParties and #Store.GetArchivedParties()) or 0
    return total, maxPer, maxTotal, playerCount, archivedCount
end

---@return integer totalMessages, integer maxPerPlayer, integer maxTotal
function Store.GetRetentionStats()
    local db = Store.GetDB()
    if not db then
        return 0, Config.DEFAULT_MAX_PER_PLAYER, Config.DEFAULT_MAX_TOTAL_MESSAGES
    end
    return db.totalMessages or 0, db.config.maxMessagesPerPlayer, db.config.maxTotalMessages
end

Store.HasSeenWelcome, Store.SetWelcomeSeen = makeBoolSetting(getConfig, "welcomeSeen", true)
Store.ShouldShowWhatsNew, Store.SetShowWhatsNew = makeBoolSetting(getConfig, "showWhatsNew", true)

---@return string?
function Store.GetLastSeenVersion()
    local cfg = getConfig()
    local ver = cfg and cfg.lastSeenVersion or nil
    if type(ver) == "string" and ver ~= "" then
        return ver
    end
    return nil
end

---@param version? string
function Store.SetLastSeenVersion(version)
    local cfg = getConfig()
    if not cfg then
        return
    end
    if type(version) == "string" and version ~= "" then
        cfg.lastSeenVersion = version
    else
        cfg.lastSeenVersion = nil
    end
end

-- ============================================================================
-- Sidebar Section & Channel Ordering (Drag-and-Drop)
-- ============================================================================

local DEFAULT_SECTION_ORDER = { "world", "trade", "dms", "past_parties" }
local VALID_SECTION_KEYS = {
    world = true,
    trade = true,
    dms = true,
    past_parties = true,
}
local VALID_CHANNEL_SECTIONS = {
    world = true,
    trade = true,
}

---@param raw? string[]
---@return string[]
local function normalizeSectionOrder(raw)
    local out = {}
    local seen = {}
    if type(raw) == "table" then
        for i = 1, #raw do
            local k = raw[i]
            if type(k) == "string" and VALID_SECTION_KEYS[k] and not seen[k] then
                seen[k] = true
                table.insert(out, k)
            end
        end
    end
    for i = 1, #DEFAULT_SECTION_ORDER do
        local k = DEFAULT_SECTION_ORDER[i]
        if not seen[k] then
            seen[k] = true
            table.insert(out, k)
        end
    end
    return out
end

---@return string[]
function Store.GetChatSectionOrder()
    local cw = getChatConfig()
    return normalizeSectionOrder(cw and cw.sectionOrder or nil)
end

---@param order string[]
---@return string[]
function Store.SetChatSectionOrder(order)
    local normalized = normalizeSectionOrder(order)
    local cw = getChatConfig()
    if cw then
        cw.sectionOrder = normalized
    end
    return normalized
end

---@param sectionKey string
---@param targetIndex integer
---@return string[]
function Store.MoveChatSection(sectionKey, targetIndex)
    local order = Store.GetChatSectionOrder()
    if not VALID_SECTION_KEYS[sectionKey] then
        return order
    end
    local curIdx = nil
    for i = 1, #order do
        if order[i] == sectionKey then
            curIdx = i
            break
        end
    end
    if not curIdx then
        return order
    end
    table.remove(order, curIdx)
    local dest = math.max(1, math.min(#order + 1, math.floor(tonumber(targetIndex) or 1)))
    table.insert(order, dest, sectionKey)
    return Store.SetChatSectionOrder(order)
end

---@param channelName string
---@param defaultSection "world"|"trade"
---@return "world"|"trade"
function Store.GetChatChannelSection(channelName, defaultSection)
    local cw = getChatConfig()
    if cw and type(cw.channelSections) == "table" and type(channelName) == "string" then
        local override = cw.channelSections[channelName]
        if VALID_CHANNEL_SECTIONS[override] then
            return override
        end
    end
    return defaultSection
end

---@param sectionKey "world"|"trade"
---@return string[]
function Store.GetChatChannelOrder(sectionKey)
    local cw = getChatConfig()
    if cw and type(cw.channelOrder) == "table" and type(cw.channelOrder[sectionKey]) == "table" then
        return cw.channelOrder[sectionKey]
    end
    return {}
end

---@param channelName string
---@param targetSection "world"|"trade"
---@param orderedVisibleNames string[]
function Store.ReorderChatChannel(channelName, targetSection, orderedVisibleNames)
    local cw = getChatConfig()
    if not cw or type(channelName) ~= "string" or channelName == "" or not VALID_CHANNEL_SECTIONS[targetSection] then
        return
    end
    cw.channelSections = (type(cw.channelSections) == "table") and cw.channelSections or {}
    cw.channelSections[channelName] = targetSection

    cw.channelOrder = (type(cw.channelOrder) == "table") and cw.channelOrder or {}
    local otherSection = (targetSection == "world") and "trade" or "world"
    if type(cw.channelOrder[otherSection]) == "table" then
        local cleanedOther = {}
        for i = 1, #cw.channelOrder[otherSection] do
            local n = cw.channelOrder[otherSection][i]
            if n ~= channelName then
                table.insert(cleanedOther, n)
            end
        end
        cw.channelOrder[otherSection] = cleanedOther
    end

    local orderedVisible = {}
    local visibleSet = {}
    if type(orderedVisibleNames) == "table" then
        for i = 1, #orderedVisibleNames do
            local n = orderedVisibleNames[i]
            if type(n) == "string" and n ~= "" and not visibleSet[n] then
                visibleSet[n] = true
                table.insert(orderedVisible, n)
            end
        end
    end
    if not visibleSet[channelName] then
        visibleSet[channelName] = true
        table.insert(orderedVisible, channelName)
    end

    -- Merge reordered visible channels into the slots previously occupied by visible channels,
    -- retaining unseen channels (e.g. Officer on an alt) in their original saved slots.
    local prevList = cw.channelOrder[targetSection]
    local merged = {}
    local mergedSeen = {}
    local visIdx = 1
    if type(prevList) == "table" and #prevList > 0 then
        for i = 1, #prevList do
            local existing = prevList[i]
            if type(existing) == "string" and existing ~= "" and not mergedSeen[existing] then
                if visibleSet[existing] then
                    if visIdx <= #orderedVisible then
                        local nextVis = orderedVisible[visIdx]
                        visIdx = visIdx + 1
                        if not mergedSeen[nextVis] then
                            mergedSeen[nextVis] = true
                            table.insert(merged, nextVis)
                        end
                    end
                else
                    mergedSeen[existing] = true
                    table.insert(merged, existing)
                end
            end
        end
    end
    while visIdx <= #orderedVisible do
        local nextVis = orderedVisible[visIdx]
        visIdx = visIdx + 1
        if not mergedSeen[nextVis] then
            mergedSeen[nextVis] = true
            table.insert(merged, nextVis)
        end
    end
    cw.channelOrder[targetSection] = merged
end

---@return boolean
function Store.HasCustomSidebarOrder()
    local cw = getChatConfig()
    if not cw then
        return false
    end
    if type(cw.channelSections) == "table" and next(cw.channelSections) ~= nil then
        return true
    end
    if type(cw.channelOrder) == "table" and next(cw.channelOrder) ~= nil then
        return true
    end
    if type(cw.sectionOrder) == "table" then
        local order = normalizeSectionOrder(cw.sectionOrder)
        for i = 1, #DEFAULT_SECTION_ORDER do
            if order[i] ~= DEFAULT_SECTION_ORDER[i] then
                return true
            end
        end
    end
    return false
end

function Store.ResetChatSidebarOrder()
    local cw = getChatConfig()
    if not cw then
        return
    end
    cw.sectionOrder = nil
    cw.channelOrder = nil
    cw.channelSections = nil
end
