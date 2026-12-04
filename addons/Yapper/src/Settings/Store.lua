---@type string, YapperNS
local _, ns = ...

local Util = ns.Util
local Config = ns.Config
local Store = ns.Store

---@return YapperWindowConfig
function Store.GetWindowConfig()
    local db = Store.GetDB()
    if not db then
        return Store.CreateDefaultWindowConfig()
    end
    return db.config.window
end

---@param point? FramePoint
---@param relativePoint? FramePoint
---@param x? number
---@param y? number
function Store.SaveWindowPosition(point, relativePoint, x, y)
    local db = Store.GetDB()
    if not db then
        return
    end
    local cfg = db.config.window
    cfg.point = point or "CENTER"
    cfg.relativePoint = relativePoint or "CENTER"
    cfg.x = math.floor((x or 0) + 0.5)
    cfg.y = math.floor((y or 0) + 0.5)
end

---@param shown boolean
function Store.SetWindowShown(shown)
    local db = Store.GetDB()
    if not db then
        return
    end
    db.config.window.shown = shown and true or false
end

---@param collapsed boolean
function Store.SetWindowCollapsed(collapsed)
    local db = Store.GetDB()
    if not db then
        return
    end
    db.config.window.collapsed = collapsed and true or false
end

---@param width number
---@param height number
function Store.SaveWindowSize(width, height)
    local db = Store.GetDB()
    if not db then
        return
    end
    db.config.window.width = math.floor((width or ns.Layout.MAIN_WIDTH) + 0.5)
    db.config.window.height = math.floor((height or ns.Layout.MAIN_HEIGHT) + 0.5)
end

---@return YapperChatWindowConfig
function Store.GetChatWindowConfig()
    local db = Store.GetDB()
    if not db then
        return Store.CreateDefaultChatWindowConfig()
    end
    return db.config.chatWindow
end

---@param point? FramePoint
---@param relativePoint? FramePoint
---@param x? number
---@param y? number
function Store.SaveChatWindowPosition(point, relativePoint, x, y)
    local db = Store.GetDB()
    if not db then
        return
    end
    local cfg = db.config.chatWindow
    cfg.point = point or "CENTER"
    cfg.relativePoint = relativePoint or "CENTER"
    cfg.x = math.floor((x or 0) + 0.5)
    cfg.y = math.floor((y or 0) + 0.5)
end

---@return YapperProfileWindowConfig?
function Store.GetProfileWindowPosition()
    local db = Store.GetDB()
    local cfg = db and db.config and db.config.profileWindow or nil
    if type(cfg) ~= "table" or type(cfg.point) ~= "string" or type(cfg.x) ~= "number" or type(cfg.y) ~= "number" then
        return nil
    end
    return cfg
end

---@param point? FramePoint
---@param relativePoint? FramePoint
---@param x? number
---@param y? number
function Store.SaveProfileWindowPosition(point, relativePoint, x, y)
    local db = Store.GetDB()
    if not db then
        return
    end
    db.config.profileWindow = {
        point = point or "TOPLEFT",
        relativePoint = relativePoint or "TOPLEFT",
        x = math.floor((x or 0) + 0.5),
        y = math.floor((y or 0) + 0.5),
    }
end

---@param width number
---@param height number
function Store.SaveChatWindowSize(width, height)
    local db = Store.GetDB()
    if not db then
        return
    end
    db.config.chatWindow.width = math.floor((width or ns.Layout.CHAT_WIDTH) + 0.5)
    db.config.chatWindow.height = math.floor((height or ns.Layout.CHAT_HEIGHT) + 0.5)
end

---@param shown boolean
function Store.SetChatWindowShown(shown)
    local db = Store.GetDB()
    if not db then
        return
    end
    db.config.chatWindow.shown = shown and true or false
end

---@param collapsed boolean
function Store.SetChatWindowCollapsed(collapsed)
    local db = Store.GetDB()
    if not db then
        return
    end
    db.config.chatWindow.collapsed = collapsed and true or false
end

---@param threadId? string
function Store.SetLastChatThread(threadId)
    local db = Store.GetDB()
    if not db then
        return
    end
    db.config.chatWindow.lastThreadId = threadId
end

---@return "chat"|"friends"|"analytics"
function Store.GetMainActiveTab()
    local db = Store.GetDB()
    local tab = db and db.config and db.config.chatWindow and db.config.chatWindow.lastTab or nil
    if tab == "analytics" or tab == "friends" then
        return tab
    end
    return "chat"
end

---@param tab string
function Store.SetMainActiveTab(tab)
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return
    end
    if tab == "chat" or tab == "friends" or tab == "analytics" then
        db.config.chatWindow.lastTab = tab
    end
end

---@return boolean
function Store.GetFriendAlertsEnabled()
    local db = Store.GetDB()
    if not db or not db.config then
        return true
    end
    return db.config.friendAlerts ~= false
end

---@param enabled boolean
function Store.SetFriendAlertsEnabled(enabled)
    local db = Store.GetDB()
    if not db or not db.config then
        return
    end
    db.config.friendAlerts = enabled and true or false
end

---@param friendKey string
---@return boolean
function Store.IsFriendPinned(friendKey)
    local db = Store.GetDB()
    if not db or not db.config or type(db.config.pinnedFriends) ~= "table" or type(friendKey) ~= "string" or friendKey == "" then
        return false
    end
    return db.config.pinnedFriends[friendKey:lower()] and true or false
end

---@param friendKey string
---@return boolean nowPinned
function Store.ToggleFriendPinned(friendKey)
    local db = Store.GetDB()
    if not db or not db.config or type(friendKey) ~= "string" or friendKey == "" then
        return false
    end
    db.config.pinnedFriends = db.config.pinnedFriends or {}
    local k = friendKey:lower()
    if db.config.pinnedFriends[k] then
        db.config.pinnedFriends[k] = nil
        return false
    end
    db.config.pinnedFriends[k] = true
    return true
end

---@return boolean
function Store.GetChatCaptureEnter()
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return true
    end
    return db.config.chatWindow.captureEnter ~= false
end

---@param enabled boolean
function Store.SetChatCaptureEnter(enabled)
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return
    end
    db.config.chatWindow.captureEnter = enabled and true or false
end

---@return boolean
function Store.GetCaptureNpcChat()
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return false
    end
    return db.config.chatWindow.captureNpcChat == true
end

---@param enabled boolean
function Store.SetCaptureNpcChat(enabled)
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return
    end
    db.config.chatWindow.captureNpcChat = enabled and true or false
end

---@return boolean
function Store.GetHighlightMentions()
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return true
    end
    return db.config.chatWindow.highlightMentions ~= false
end

---@param enabled boolean
function Store.SetHighlightMentions(enabled)
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return
    end
    db.config.chatWindow.highlightMentions = enabled and true or false
end

---@return string[]
function Store.GetKeywordAlerts()
    local db = Store.GetDB()
    local list = db and db.config and db.config.chatWindow and db.config.chatWindow.keywordAlerts or nil
    if type(list) ~= "table" then
        return {}
    end
    return list
end

---@return string
function Store.GetKeywordAlertsText()
    local list = Store.GetKeywordAlerts()
    if #list == 0 then
        return ""
    end
    return table.concat(list, ", ")
end

---@param input string|string[]|nil
---@return string[]
function Store.SetKeywordAlerts(input)
    local parsed = Util.ParseKeywordList(input)
    local db = Store.GetDB()
    if db and db.config and db.config.chatWindow then
        db.config.chatWindow.keywordAlerts = parsed
    end
    return parsed
end

---@return boolean
function Store.GetKeywordAlertSound()
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return true
    end
    return db.config.chatWindow.keywordAlertSound ~= false
end

---@param enabled boolean
function Store.SetKeywordAlertSound(enabled)
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return
    end
    db.config.chatWindow.keywordAlertSound = enabled and true or false
end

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

---@return string[]
function Store.GetFilterKeywords()
    local db = Store.GetDB()
    local list = db and db.config and db.config.chatWindow and db.config.chatWindow.filterKeywords or nil
    if type(list) ~= "table" then
        return {}
    end
    return list
end

---@return string
function Store.GetFilterKeywordsText()
    local list = Store.GetFilterKeywords()
    if #list == 0 then
        return ""
    end
    return table.concat(list, ", ")
end

---@param input string|string[]|nil
---@return string[]
function Store.SetFilterKeywords(input)
    local parsed = Util.ParseKeywordList(input)
    local db = Store.GetDB()
    if db and db.config and db.config.chatWindow then
        db.config.chatWindow.filterKeywords = parsed
    end
    return parsed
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
    local db = Store.GetDB()
    local mode = db and db.config and db.config.chatWindow and db.config.chatWindow.filterMode or nil
    if mode == "dim" or mode == "hide" or mode == "collapse" then
        return mode
    end
    return "collapse"
end

---@param mode string
function Store.SetFilterMode(mode)
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return
    end
    if mode ~= "collapse" and mode ~= "dim" and mode ~= "hide" then
        mode = "collapse"
    end
    db.config.chatWindow.filterMode = mode
end

---@return integer
function Store.GetChatFontSize()
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return 13
    end
    local sz = db.config.chatWindow.fontSize
    if type(sz) ~= "number" or sz < 10 or sz > 18 then
        return 13
    end
    return math.floor(sz + 0.5)
end

---@param size integer
function Store.SetChatFontSize(size)
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return
    end
    local clamped = math.max(10, math.min(18, math.floor((size or 13) + 0.5)))
    db.config.chatWindow.fontSize = clamped
end

---@param channelName string
---@return boolean
function Store.IsChatChannelHidden(channelName)
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow or not db.config.chatWindow.hiddenChannels then
        return false
    end
    return db.config.chatWindow.hiddenChannels[channelName] and true or false
end

---@param channelName string
---@return boolean nowHidden
function Store.ToggleChatChannelHidden(channelName)
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow or type(channelName) ~= "string" or channelName == "" then
        return false
    end
    local map = db.config.chatWindow.hiddenChannels
    if type(map) ~= "table" then
        map = {}
        db.config.chatWindow.hiddenChannels = map
    end
    if map[channelName] then
        map[channelName] = nil
        return false
    end
    map[channelName] = true
    return true
end

---@param channelName string
---@return boolean
function Store.IsChatChannelMuted(channelName)
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow or not db.config.chatWindow.mutedChannels or not channelName then
        return false
    end
    return db.config.chatWindow.mutedChannels[channelName] and true or false
end

---@param channelName string
---@return boolean nowMuted
function Store.ToggleChatChannelMuted(channelName)
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow or type(channelName) ~= "string" or channelName == "" then
        return false
    end
    local map = db.config.chatWindow.mutedChannels
    if type(map) ~= "table" then
        map = {}
        db.config.chatWindow.mutedChannels = map
    end
    if map[channelName] then
        map[channelName] = nil
        return false
    end
    map[channelName] = true
    return true
end

---@param sectionKey string
---@return boolean
function Store.IsChatSectionCollapsed(sectionKey)
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow or type(db.config.chatWindow.collapsedSections) ~= "table" or type(sectionKey) ~= "string" then
        return false
    end
    return db.config.chatWindow.collapsedSections[sectionKey] and true or false
end

---@param sectionKey string
---@param collapsed boolean
function Store.SetChatSectionCollapsed(sectionKey, collapsed)
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow or type(sectionKey) ~= "string" or sectionKey == "" then
        return
    end
    local map = db.config.chatWindow.collapsedSections
    if type(map) ~= "table" then
        if not collapsed then
            return
        end
        map = {}
        db.config.chatWindow.collapsedSections = map
    end
    if collapsed then
        map[sectionKey] = true
    else
        map[sectionKey] = nil
    end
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
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow or type(partnerKey) ~= "string" or partnerKey == "" then
        return
    end
    if type(db.config.chatWindow.dismissedDMs) ~= "table" then
        db.config.chatWindow.dismissedDMs = {}
    end
    db.config.chatWindow.dismissedDMs[getDismissedDMKey(partnerKey)] = time()
    -- Closing a DM also unpins it so it doesn't linger as an empty pinned slot
    if type(db.config.chatWindow.pinnedDMs) == "table" then
        db.config.chatWindow.pinnedDMs[getDismissedDMKey(partnerKey)] = nil
    end
    if Store.ClearUnread then
        local unreadKey = (partnerKey:sub(1, 5) == "bnet:") and partnerKey or ("dm:" .. partnerKey)
        Store.ClearUnread(unreadKey)
    end
end

---@param partnerKey string
function Store.UndismissDM(partnerKey)
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow or type(db.config.chatWindow.dismissedDMs) ~= "table" or type(partnerKey) ~= "string" then
        return
    end
    db.config.chatWindow.dismissedDMs[getDismissedDMKey(partnerKey)] = nil
end

---@param partnerKey string
---@return integer?
function Store.GetDMDismissedAt(partnerKey)
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow or type(db.config.chatWindow.dismissedDMs) ~= "table" or type(partnerKey) ~= "string" then
        return nil
    end
    return db.config.chatWindow.dismissedDMs[getDismissedDMKey(partnerKey)]
end

--- Pinned DMs are stored per character as `owner|partnerkey -> pinOrder`.
--- Lower pinOrder = pinned earlier = shown higher in the sidebar.
---@param create boolean
---@return table<string, integer>?
local function getPinnedDMMap(create)
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return nil
    end
    if type(db.config.chatWindow.pinnedDMs) ~= "table" then
        if not create then
            return nil
        end
        db.config.chatWindow.pinnedDMs = {}
    end
    return db.config.chatWindow.pinnedDMs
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

---@return YapperMinimapConfig
function Store.GetMinimapConfig()
    local db = Store.GetDB()
    if not db then
        return { angle = 225, hidden = false }
    end
    return db.config.minimap
end

---@param angle number
function Store.SetMinimapAngle(angle)
    local db = Store.GetDB()
    if not db then
        return
    end
    db.config.minimap.angle = angle
end

---@param hidden boolean
function Store.SetMinimapHidden(hidden)
    local db = Store.GetDB()
    if not db then
        return
    end
    db.config.minimap.hidden = hidden and true or false
end

---@param channelName string
---@return boolean
function Store.IsChannelMuted(channelName)
    local db = Store.GetDB()
    if not db or not channelName then
        return false
    end
    return db.config.mutedChannels[channelName] and true or false
end

---@param channelName string
---@return boolean nowMuted
function Store.ToggleChannelMuted(channelName)
    local db = Store.GetDB()
    if not db or not channelName then
        return false
    end
    if db.config.mutedChannels[channelName] then
        db.config.mutedChannels[channelName] = nil
        return false
    end
    db.config.mutedChannels[channelName] = true
    return true
end

---@return integer
function Store.GetMutedChannelCount()
    local db = Store.GetDB()
    if not db then
        return 0
    end
    local n = 0
    for _, muted in pairs(db.config.mutedChannels) do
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
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return "wow"
    end
    local mode = db.config.chatWindow.timestampFormat
    if type(mode) ~= "string" or mode == "" then
        return "wow"
    end
    return mode
end

---@param mode string
function Store.SetChatTimestampMode(mode)
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return
    end
    if type(mode) ~= "string" or mode == "" then
        db.config.chatWindow.timestampFormat = "wow"
    else
        db.config.chatWindow.timestampFormat = mode
    end
end

---@return boolean
function Store.GetChatFoldSpam()
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return true
    end
    return db.config.chatWindow.foldSpam ~= false
end

---@param enabled boolean
function Store.SetChatFoldSpam(enabled)
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return
    end
    db.config.chatWindow.foldSpam = enabled and true or false
end

---@return string
function Store.GetChatAlertSound()
    local defaultSound = (ns.AlertSounds and ns.AlertSounds.DEFAULT) or "tell"
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return defaultSound
    end
    local val = db.config.chatWindow.alertSound
    local byKey = ns.AlertSounds and ns.AlertSounds.BY_KEY
    if type(val) == "string" and (not byKey or byKey[val]) then
        return val
    end
    return defaultSound
end

---@param soundKey string
function Store.SetChatAlertSound(soundKey)
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return
    end
    local byKey = ns.AlertSounds and ns.AlertSounds.BY_KEY
    local val = (type(soundKey) == "string" and (not byKey or byKey[soundKey])) and soundKey or "none"
    db.config.chatWindow.alertSound = val
    db.config.chatWindow.whisperSound = (val ~= "none")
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

---@return boolean
function Store.GetHideBlizzardChat()
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return false
    end
    return db.config.chatWindow.hideBlizzardChat == true
end

---@param hidden boolean
function Store.SetHideBlizzardChat(hidden)
    local db = Store.GetDB()
    if not db or not db.config or not db.config.chatWindow then
        return
    end
    db.config.chatWindow.hideBlizzardChat = hidden and true or false
end

---@return number
function Store.GetWindowOpacity()
    local db = Store.GetDB()
    if not db or not db.config then
        return 1.0
    end
    local alpha = db.config.windowOpacity
    if type(alpha) ~= "number" or alpha < 0.65 or alpha > 1.0 then
        return 1.0
    end
    return alpha
end

---@param alpha number
function Store.SetWindowOpacity(alpha)
    local db = Store.GetDB()
    if not db or not db.config then
        return
    end
    db.config.windowOpacity = math.max(0.65, math.min(1.0, tonumber(alpha) or 1.0))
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
