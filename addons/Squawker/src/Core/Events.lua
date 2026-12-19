---@type string, SquawkerNS
local addonName, ns = ...

local Config = ns.Config
local Util = ns.Util
local Store = ns.Store

local refreshPending = false
local refreshFullChat = false
local readyCheckGeneration = 0
local statsSnapshotPending = false
local lastStatsSnapshotAt = 0
local STATS_SNAPSHOT_COOLDOWN_SECONDS = 30
local GUILD_REFRESH_THROTTLE_SECONDS = 2.0
local lastGuildMotdText = nil

local sharedRefreshOpts = { fullChat = false }

local function runScheduledPartyStatsSnapshot()
    statsSnapshotPending = false
    lastStatsSnapshotAt = time and time() or 0
    if ns.Actions and ns.Actions.SnapshotActivePartyStats then
        ns.Actions.SnapshotActivePartyStats()
    end
end

local function schedulePartyStatsSnapshot()
    if statsSnapshotPending then
        return
    end
    local now = time and time() or 0
    if C_Timer and C_Timer.After and lastStatsSnapshotAt > 0 and (now - lastStatsSnapshotAt) < STATS_SNAPSHOT_COOLDOWN_SECONDS then
        return
    end
    statsSnapshotPending = true
    if C_Timer and C_Timer.After then
        C_Timer.After(2.0, runScheduledPartyStatsSnapshot)
    else
        runScheduledPartyStatsSnapshot()
    end
end

local function runScheduledUIRefresh()
    local fullChat = refreshFullChat
    refreshPending = false
    refreshFullChat = false
    if ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.Refresh then
        sharedRefreshOpts.fullChat = fullChat
        ns.UI.MainWindow.Refresh(sharedRefreshOpts)
        return
    end
    if ns.UI and ns.UI.Refresh then
        ns.UI.Refresh()
    end
    if ns.UI and ns.UI.ChatWindow then
        if fullChat and ns.UI.ChatWindow.Refresh then
            ns.UI.ChatWindow.Refresh()
        elseif ns.UI.ChatWindow.RefreshPending then
            ns.UI.ChatWindow.RefreshPending()
        elseif ns.UI.ChatWindow.Refresh then
            ns.UI.ChatWindow.Refresh()
        end
    end
    if ns.UI and ns.UI.SettingsWindow and ns.UI.SettingsWindow.Refresh then
        ns.UI.SettingsWindow.Refresh()
    end
end

---@param chatMsgOnly? boolean
local function scheduleUIRefresh(chatMsgOnly)
    if not chatMsgOnly then
        refreshFullChat = true
    end
    if refreshPending then
        return
    end
    refreshPending = true
    if C_Timer and C_Timer.After then
        C_Timer.After(Config.REFRESH_THROTTLE_SECONDS, runScheduledUIRefresh)
    else
        runScheduledUIRefresh()
    end
end

local loginGroupHydrationPending = false
local loginGroupHydrationToken = 0
local whatsNewDeferredForCombat = false

local function isInAnyGroup()
    return ((IsInRaid and IsInRaid()) or (IsInGroup and IsInGroup())) and true or false
end

local function syncPartyGuarded()
    if isInAnyGroup() then
        loginGroupHydrationPending = false
        Store.SyncActiveParty()
    elseif not loginGroupHydrationPending then
        Store.SyncActiveParty()
    end
end

local partySyncDebouncer = Util.CreateDebouncer(Config.REFRESH_THROTTLE_SECONDS, function()
    syncPartyGuarded()
    scheduleUIRefresh()
end)

local lastGuildStateSig = nil

local function buildGuildStateSig()
    local parts = {}
    if ns.Actions and ns.Actions.GetGuildHeaderInfo then
        local gName, gOnline, gTotal, gMotd = ns.Actions.GetGuildHeaderInfo()
        table.insert(parts, tostring(gName or ""))
        table.insert(parts, tostring(gOnline or 0))
        table.insert(parts, tostring(gTotal or 0))
        table.insert(parts, tostring(gMotd or ""))
    end
    if ns.Actions and ns.Actions.CanSpeakInOfficerChat then
        table.insert(parts, ns.Actions.CanSpeakInOfficerChat() and "1" or "0")
    end
    if ns.Actions and ns.Actions.GetOnlineGuildMembers then
        local members = ns.Actions.GetOnlineGuildMembers()
        for i = 1, #members do
            local m = members[i]
            if m and m.key then
                table.insert(parts, m.key)
            end
        end
    end
    return table.concat(parts, "\31")
end

local guildRefreshDebouncer = Util.CreateDebouncer(GUILD_REFRESH_THROTTLE_SECONDS, function()
    if ns.Actions and ns.Actions.RefreshGuildCache then
        ns.Actions.RefreshGuildCache()
    end
    local socialVisible = ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.IsTabVisible and ns.UI.MainWindow.IsTabVisible("social")
    local sig = buildGuildStateSig()
    if socialVisible or sig ~= lastGuildStateSig then
        lastGuildStateSig = sig
        scheduleUIRefresh()
    end
end)

local function schedulePartySync()
    partySyncDebouncer.Trigger()
end

local guildBankSyncDebouncer = Util.CreateDebouncer(0.35, function()
    if ns.Actions and ns.Actions.CaptureGuildBankSnapshot then
        ns.Actions.CaptureGuildBankSnapshot()
    end
    scheduleUIRefresh()
end)

local function scheduleGuildCacheRefresh()
    guildRefreshDebouncer.Trigger()
end

local function scheduleGuildBankSync()
    guildBankSyncDebouncer.Trigger()
end

---@param recorded boolean
---@param threadId? string
---@param isSelf? boolean
---@param rawText? string
---@param immediate? boolean
local function handleRecordedMessage(recorded, threadId, isSelf, rawText, immediate)
    if not recorded then
        return
    end
    if threadId and ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.OnNewMessage then
        ns.UI.ChatWindow.OnNewMessage(threadId, isSelf, rawText)
    end
    if threadId == "channel:Guild" or threadId == "channel:Officer" then
        if isSelf and ns.UI and ns.UI.GuildChatTab and ns.UI.GuildChatTab.ConsumePendingSend then
            ns.UI.GuildChatTab.ConsumePendingSend(threadId:sub(9), rawText)
        end
        if ns.UI and ns.UI.GuildView and ns.UI.GuildView.IsViewingGuildChat and ns.UI.GuildView.IsViewingGuildChat() then
            ns.UI.GuildView.OnGuildChatMessage()
        elseif ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.IsTabVisible and ns.UI.MainWindow.IsTabVisible("social") then
            scheduleUIRefresh(false)
        end
    end
    if isSelf and immediate ~= false then
        if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.Refresh then
            ns.UI.ChatWindow.Refresh()
        end
        return
    end
    scheduleUIRefresh(true)
end

---@return string?
local function getCurrentZoneName()
    local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or nil
    return Util.SafeString(zone)
end

---@param channelLabel string
---@param text any
---@param playerName any
---@param languageName any
---@param languageID any
---@param lineID any
---@param guid any
---@param subtype? string
local function recordLocalChat(channelLabel, text, playerName, languageName, languageID, lineID, guid, subtype)
    if Util.HasSecret(text, playerName, languageName, languageID, lineID, guid) then
        return
    end
    local zone = getCurrentZoneName()
    local baseName = zone and (channelLabel .. " - " .. zone) or channelLabel
    local langTag = nil
    local langUnknown = false
    if type(languageName) == "string" and languageName ~= "" then
        local isDefault = ns.Actions and ns.Actions.IsDefaultLanguage and ns.Actions.IsDefaultLanguage(languageID, languageName) or false
        if not isDefault then
            langTag = languageName
            if ns.Actions and ns.Actions.CanUnderstandLanguage then
                langUnknown = not ns.Actions.CanUnderstandLanguage(languageID, languageName)
            end
        end
    end
    local recorded, threadId, _, isSelf = Store.RecordMessage(text, playerName, baseName, baseName, guid, lineID, nil, subtype, langTag, langUnknown)
    handleRecordedMessage(recorded, threadId, isSelf, text)
end

---@param text string
---@param senderName? string
---@param mode string
---@return string
local function formatNpcOrBossText(text, senderName, mode)
    local cleanName = (type(senderName) == "string") and Util.Trim(senderName) or ""
    if mode == "emote" then
        if cleanName ~= "" and text:find("%s", 1, true) then
            local safeName = cleanName:gsub("%%", "%%%%")
            local replaced = text:gsub("%%s", safeName)
            return replaced
        elseif cleanName ~= "" then
            return cleanName .. " " .. text
        end
        return text
    end
    if cleanName ~= "" then
        if mode == "whisper" or mode == "whispers" then
            return cleanName .. " whispers: " .. text
        elseif mode == "yells" then
            return cleanName .. " yells: " .. text
        end
        return cleanName .. " says: " .. text
    end
    return text
end

-- ============================================================================
-- Event Tables
-- ============================================================================

---@type table<string, string>
local SIMPLE_CHAT_EVENTS = {
    CHAT_MSG_WHISPER = "Whisper",
    CHAT_MSG_PARTY = "Party",
    CHAT_MSG_PARTY_LEADER = "Party",
    CHAT_MSG_INSTANCE_CHAT = "Instance",
    CHAT_MSG_INSTANCE_CHAT_LEADER = "Instance",
    CHAT_MSG_RAID = "Raid",
    CHAT_MSG_RAID_LEADER = "Raid",
    CHAT_MSG_RAID_WARNING = "Raid",
    CHAT_MSG_GUILD = "Guild",
    CHAT_MSG_OFFICER = "Officer",
}

---@type table<string, string>
local GROUP_CHAT_SUBTYPES = {
    CHAT_MSG_RAID_WARNING = "RaidWarning",
}

---@type table<string, string>
local LOCAL_CHAT_EVENTS = {
    CHAT_MSG_SAY = "Local",
    CHAT_MSG_YELL = "Local",
}

---@type table<string, string>
local LOCAL_CHAT_SUBTYPES = {
    CHAT_MSG_YELL = "Yell",
}

---@type table<string, SquawkerSystemMessageKind>
local SYSTEM_CHAT_EVENTS = {
    CHAT_MSG_SKILL = "skill",
    CHAT_MSG_EMOTE = "emote",
    CHAT_MSG_TEXT_EMOTE = "text_emote",
    CHAT_MSG_TRADESKILLS = "tradeskill",
    CHAT_MSG_OPENING = "tradeskill",
    CHAT_MSG_RESTRICTED = "warning",
    CHAT_MSG_FILTERED = "warning",
    CHAT_MSG_COLLECTED_APPEARANCE = "loot",
    CHAT_MSG_PET_INFO = "system",
}

---@type table<string, SquawkerCombatMessageKind>
local COMBAT_CHAT_EVENTS = {
    CHAT_MSG_COMBAT_XP_GAIN = "xp",
    CHAT_MSG_COMBAT_HONOR_GAIN = "honor",
    CHAT_MSG_COMBAT_FACTION_CHANGE = "rep",
    CHAT_MSG_MONEY = "money",
    CHAT_MSG_CURRENCY = "currency",
    CHAT_MSG_COMBAT_MISC_INFO = "misc",
}

---@type table<string, string>
local BOSS_CHAT_EVENTS = {
    CHAT_MSG_RAID_BOSS_EMOTE = "emote",
    CHAT_MSG_RAID_BOSS_WHISPER = "whisper",
}

---@type table<string, string>
local BG_SYSTEM_EVENTS = {
    CHAT_MSG_BG_SYSTEM_ALLIANCE = "4a9eff",
    CHAT_MSG_BG_SYSTEM_HORDE = "ff4d4d",
    CHAT_MSG_BG_SYSTEM_NEUTRAL = "ffd100",
}

---@type table<string, string>
local NPC_CHAT_EVENTS = {
    CHAT_MSG_MONSTER_SAY = "says",
    CHAT_MSG_MONSTER_YELL = "yells",
    CHAT_MSG_MONSTER_EMOTE = "emote",
    CHAT_MSG_MONSTER_WHISPER = "whispers",
    CHAT_MSG_MONSTER_PARTY = "says",
}

---@type string[]
local FRIENDS_EVENTS = {
    "FRIENDLIST_UPDATE",
    "IGNORELIST_UPDATE",
    "BN_FRIEND_INFO_CHANGED",
    "BN_FRIEND_LIST_SIZE_CHANGED",
    "BN_FRIEND_ACCOUNT_ONLINE",
    "BN_FRIEND_ACCOUNT_OFFLINE",
    "BN_FRIEND_INVITE_ADDED",
    "BN_FRIEND_INVITE_LIST_INITIALIZED",
    "BN_FRIEND_INVITE_REMOVED",
    "BN_CUSTOM_MESSAGE_CHANGED",
    "BN_INFO_CHANGED",
}

---@type string[]
local PARTY_SYNC_EVENTS = {
    "GROUP_ROSTER_UPDATE",
    "PARTY_LEADER_CHANGED",
    "RAID_TARGET_UPDATE",
    "UNIT_CONNECTION",
    "ZONE_CHANGED_NEW_AREA",
    "PLAYER_ROLES_ASSIGNED",
}

---@type string[]
local CHANNEL_WINDOW_EVENTS = {
    "CHANNEL_UI_UPDATE",
    "UPDATE_CHAT_WINDOWS",
    "UPDATE_FLOATING_CHAT_WINDOWS",
}

---@type string[]
local LANGUAGE_EVENTS = {
    "LANGUAGE_LIST_CHANGED",
    "ALTERNATIVE_DEFAULT_LANGUAGE_CHANGED",
    "CAN_PLAYER_SPEAK_LANGUAGE_CHANGED",
}

---@type string[]
local DAMAGE_METER_EVENTS = {
    "DAMAGE_METER_COMBAT_SESSION_UPDATED",
    "DAMAGE_METER_CURRENT_SESSION_UPDATED",
    "DAMAGE_METER_RESET",
}

local QUEST_SESSION_EVENTS = {
    "QUEST_SESSION_CREATED",
    "QUEST_SESSION_DESTROYED",
    "QUEST_SESSION_JOINED",
    "QUEST_SESSION_LEFT",
    "QUEST_SESSION_ENABLED_STATE_CHANGED",
}

---@type string[]
local VOICE_EVENTS = {
    "VOICE_CHAT_CHANNEL_JOINED",
    "VOICE_CHAT_CHANNEL_ACTIVATED",
    "VOICE_CHAT_CHANNEL_DEACTIVATED",
    "VOICE_CHAT_CHANNEL_REMOVED",
    "VOICE_CHAT_CHANNEL_MEMBER_ADDED",
    "VOICE_CHAT_CHANNEL_MEMBER_REMOVED",
    "VOICE_CHAT_CHANNEL_MEMBER_ACTIVE_STATE_CHANGED",
    "VOICE_CHAT_CHANNEL_MEMBER_GUID_UPDATED",
    "VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED",
    "VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ALL_CHANGED",
    "VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ME_CHANGED",
    "VOICE_CHAT_CHANNEL_MEMBER_SILENCED_CHANGED",
    "VOICE_CHAT_MUTED_CHANGED",
    "VOICE_CHAT_DEAFENED_CHANGED",
    "VOICE_CHAT_SILENCED_CHANGED",
    "VOICE_CHAT_PENDING_CHANNEL_JOIN_STATE",
    "VOICE_CHAT_LOGIN",
    "VOICE_CHAT_LOGOUT",
    "VOICE_CHAT_CONNECTION_SUCCESS",
}

-- ============================================================================
-- Named Event Handlers
-- ============================================================================

---@type table<string, fun(event: string, ...: any)>
local HANDLERS = {}

function HANDLERS.ADDON_LOADED(_, loadedName)
    if loadedName == "Blizzard_DamageMeter" then
        if ns.Actions and ns.Actions.ApplyBlizzardDamageMeterVisibility then
            ns.Actions.ApplyBlizzardDamageMeterVisibility()
        end
        return
    end
    if loadedName ~= addonName then
        return
    end
    Store.Init()
    if ns.Comm and ns.Comm.Init then
        ns.Comm.Init()
    end
    if ns.Comm and ns.Comm.RegisterPresenceListener then
        ns.Comm.RegisterPresenceListener(function()
            scheduleUIRefresh(false)
        end)
    end
    if ns.GuildBankSync and ns.GuildBankSync.RegisterListener then
        ns.GuildBankSync.RegisterListener(function()
            scheduleUIRefresh(false)
        end)
    end
    if ns.PartyBackfill and ns.PartyBackfill.RegisterListener then
        ns.PartyBackfill.RegisterListener(function()
            scheduleUIRefresh(false)
        end)
    end
    if ns.Actions and ns.Actions.RefreshFriendsCache then
        ns.Actions.RefreshFriendsCache()
    end
    if ns.Actions and ns.Actions.RefreshGuildCache then
        ns.Actions.RefreshGuildCache()
    end
    if ns.Actions and ns.Actions.SyncVoiceState then
        ns.Actions.SyncVoiceState()
    end
    if ns.Actions and ns.Actions.InstallDefaultChatCapture then
        ns.Actions.InstallDefaultChatCapture()
    end
    if ns.UI and ns.UI.Init then
        ns.UI.Init()
    end
    if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.Init then
        ns.UI.ChatWindow.Init()
    end
    if ns.UI and ns.UI.MinimapButton and ns.UI.MinimapButton.Init then
        ns.UI.MinimapButton.Init()
    end
    if ns.UI and ns.UI.SettingsWindow and ns.UI.SettingsWindow.Init then
        ns.UI.SettingsWindow.Init()
    end
    if ns.FocusGuard and ns.FocusGuard.Init then
        ns.FocusGuard.Init()
    end
end

function HANDLERS.PLAYER_ENTERING_WORLD(_, isInitialLogin, isReloadingUi)
    if Store.MigrateLegacyPerCharSettings then
        Store.MigrateLegacyPerCharSettings()
    end
    if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.RestorePerCharLastThread then
        ns.UI.ChatWindow.RestorePerCharLastThread()
    end
    if isInitialLogin and not isReloadingUi then
        Store.RecordSessionStart()
    end
    if Store.HasSeenWelcome and not Store.HasSeenWelcome() then
        local function openWelcomeIfUnseen()
            if Store.HasSeenWelcome and not Store.HasSeenWelcome() then
                if ns.UI and ns.UI.WelcomeView and ns.UI.WelcomeView.Show then
                    ns.UI.WelcomeView.Show()
                elseif ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.OpenWelcome then
                    ns.UI.MainWindow.OpenWelcome()
                end
            end
        end
        if C_Timer and C_Timer.After then
            C_Timer.After(0.5, openWelcomeIfUnseen)
        else
            openWelcomeIfUnseen()
        end
    elseif ns.WhatsNew and ns.WhatsNew.ShouldShowOnLogin then
        local function openWhatsNewIfDue()
            if ns.UI and ns.UI.WelcomeView and ns.UI.WelcomeView.IsShown and ns.UI.WelcomeView.IsShown() then
                return
            end
            local shouldShow, release = ns.WhatsNew.ShouldShowOnLogin()
            if not shouldShow or not release then
                return
            end
            if InCombatLockdown and InCombatLockdown() then
                whatsNewDeferredForCombat = true
                return
            end
            whatsNewDeferredForCombat = false
            if ns.UI and ns.UI.WhatsNewView and ns.UI.WhatsNewView.Show then
                ns.UI.WhatsNewView.Show(release.version)
            end
        end
        if C_Timer and C_Timer.After then
            C_Timer.After(0.5, openWhatsNewIfDue)
        else
            openWhatsNewIfDue()
        end
    end
    if isInitialLogin and not isReloadingUi and not isInAnyGroup() and C_Timer and C_Timer.After then
        -- On initial login, WoW can hydrate group state slightly after PLAYER_ENTERING_WORLD.
        -- Guard all party sync paths briefly before archiving a saved active party.
        loginGroupHydrationPending = true
        loginGroupHydrationToken = loginGroupHydrationToken + 1
        local token = loginGroupHydrationToken
        C_Timer.After(2.0, function()
            if loginGroupHydrationToken ~= token then
                return
            end
            loginGroupHydrationPending = false
            Store.SyncActiveParty()
            scheduleUIRefresh()
        end)
    else
        loginGroupHydrationPending = false
        Store.SyncActiveParty()
    end
    if C_FriendList and C_FriendList.ShowFriends then
        C_FriendList.ShowFriends()
    end
    if IsInGuild and IsInGuild() and C_GuildInfo and C_GuildInfo.GuildRoster then
        C_GuildInfo.GuildRoster()
    end
    if ns.Actions and ns.Actions.RefreshFriendsCache then
        ns.Actions.RefreshFriendsCache()
    end
    if ns.Actions and ns.Actions.RefreshGuildCache then
        ns.Actions.RefreshGuildCache()
    end
    if ns.Actions and ns.Actions.SyncVoiceState then
        ns.Actions.SyncVoiceState()
    end
    if ns.Actions and ns.Actions.InstallDefaultChatCapture then
        ns.Actions.InstallDefaultChatCapture()
    end
    if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.SyncEnterBinding then
        ns.UI.ChatWindow.SyncEnterBinding()
    end
    if ns._ChatUI and ns._ChatUI.RecordLiveZone then
        ns._ChatUI.RecordLiveZone(getCurrentZoneName())
    end
    if ns.FocusGuard and ns.FocusGuard.InvalidateBindings then
        ns.FocusGuard.InvalidateBindings()
    end
    if ns.FocusGuard and ns.FocusGuard.Init then
        ns.FocusGuard.Init()
    end
    if ns.Actions and ns.Actions.ApplyBlizzardChatVisibility then
        ns.Actions.ApplyBlizzardChatVisibility()
        if C_Timer and C_Timer.After then
            C_Timer.After(0.5, function()
                ns.Actions.ApplyBlizzardChatVisibility()
            end)
        end
    end
    if ns.Actions and ns.Actions.ApplyBlizzardDamageMeterVisibility then
        ns.Actions.ApplyBlizzardDamageMeterVisibility()
        if C_Timer and C_Timer.After then
            C_Timer.After(0.5, function()
                ns.Actions.ApplyBlizzardDamageMeterVisibility()
            end)
        end
    end
    if ns.Comm and ns.Comm.AnnounceSessionChannels then
        if C_Timer and C_Timer.After then
            C_Timer.After(2.5, function()
                ns.Comm.AnnounceSessionChannels()
                if ns.GuildBankSync and ns.GuildBankSync.OnLogin then
                    ns.GuildBankSync.OnLogin()
                end
            end)
        else
            ns.Comm.AnnounceSessionChannels()
            if ns.GuildBankSync and ns.GuildBankSync.OnLogin then
                ns.GuildBankSync.OnLogin()
            end
        end
    end
    if (isInitialLogin or isReloadingUi) and ns.PartyBackfill and ns.PartyBackfill.ScheduleRequest then
        -- Group state can hydrate after PLAYER_ENTERING_WORLD; ScheduleRequest re-checks the group when it fires.
        ns.PartyBackfill.ScheduleRequest(isReloadingUi and "reload" or "login", 5)
    end
    scheduleUIRefresh()
end

local function onFriendsEvent(event, friendId)
    if (event == "BN_FRIEND_ACCOUNT_ONLINE" or event == "BN_FRIEND_ACCOUNT_OFFLINE")
        and Store.GetFriendAlertsEnabled and Store.GetFriendAlertsEnabled()
        and Store.RecordSystemMessage
    then
        if not Util.HasSecret(friendId) and type(friendId) == "number" and C_BattleNet and C_BattleNet.GetAccountInfoByID then
            local okInfo, info = pcall(C_BattleNet.GetAccountInfoByID, friendId)
            if okInfo and type(info) == "table" then
                local accName = Util.SafeString(info.accountName)
                local tag = Util.SafeString(info.battleTag)
                local rawName = (accName and not accName:find("|K", 1, true))
                    and accName
                    or (tag and (tag:match("^([^#]+)") or tag) or nil)
                if rawName then
                    local verb = (event == "BN_FRIEND_ACCOUNT_ONLINE") and "has come online." or "has gone offline."
                    Store.RecordSystemMessage("system", "|cff52c8ff" .. rawName .. "|r " .. verb)
                end
            end
        end
    end
    if ns.Actions and ns.Actions.ScheduleFriendsCacheRefresh then
        ns.Actions.ScheduleFriendsCacheRefresh(scheduleUIRefresh)
    else
        scheduleUIRefresh()
    end
end

function HANDLERS.PLAYER_FLAGS_CHANGED(_, unit)
    if not Util.HasSecret(unit) and unit == "player" then
        scheduleUIRefresh()
    end
end

function HANDLERS.GUILD_ROSTER_UPDATE()
    scheduleGuildCacheRefresh()
end

function HANDLERS.GUILD_EVENT_LOG_UPDATE()
    scheduleUIRefresh()
end

function HANDLERS.GUILDBANKFRAME_OPENED()
    if ns.Actions and ns.Actions.SetAtGuildBank then
        ns.Actions.SetAtGuildBank(true)
    end
    if ns.Actions and ns.Actions.QueryAllGuildBankTabs then
        ns.Actions.QueryAllGuildBankTabs()
    end
    scheduleGuildBankSync()
end

function HANDLERS.GUILDBANKFRAME_CLOSED()
    if ns.Actions and ns.Actions.CaptureGuildBankSnapshot then
        ns.Actions.CaptureGuildBankSnapshot()
    end
    if ns.Actions and ns.Actions.SetAtGuildBank then
        ns.Actions.SetAtGuildBank(false)
    end
    if ns.GuildBankSync and ns.GuildBankSync.BroadcastSnapshot then
        ns.GuildBankSync.BroadcastSnapshot(true)
    end
    scheduleUIRefresh()
end

local function onGuildBankDataChanged()
    if ns.Actions and ns.Actions.IsAtGuildBank and ns.Actions.IsAtGuildBank() then
        scheduleGuildBankSync()
    end
end
HANDLERS.GUILDBANKBAGSLOTS_CHANGED = onGuildBankDataChanged
HANDLERS.GUILDBANK_UPDATE_TABS = onGuildBankDataChanged
HANDLERS.GUILDBANK_UPDATE_MONEY = onGuildBankDataChanged
HANDLERS.GUILDBANKLOG_UPDATE = onGuildBankDataChanged

function HANDLERS.GUILD_MOTD(_, motdText)
    if not Util.HasSecret(motdText) and type(motdText) == "string" then
        local trimmed = Util.Trim(motdText)
        if trimmed ~= lastGuildMotdText then
            lastGuildMotdText = trimmed
            if trimmed ~= "" and Store.RecordGuildNotice then
                local recorded, threadId = Store.RecordGuildNotice("motd", trimmed)
                handleRecordedMessage(recorded, threadId, true, nil, false)
            end
        end
    end
    scheduleGuildCacheRefresh()
end

function HANDLERS.CHAT_MSG_GUILD_ACHIEVEMENT(_, text, playerName, _, _, _, _, _, _, _, _, lineID, guid)
    if not Util.HasSecret(text, playerName, lineID, guid) and type(text) == "string" and text ~= "" then
        local cleanName = (type(playerName) == "string") and Util.Trim(playerName) or ""
        local formatted = text
        if cleanName ~= "" and text:find("%s", 1, true) then
            local _, shortName = Util.NormalizePlayer(cleanName)
            local safeName = (shortName or cleanName):gsub("%%", "%%%%")
            local replaced = text:gsub("%%s", safeName)
            formatted = replaced
        end
        if Store.RecordGuildNotice then
            local recorded, threadId = Store.RecordGuildNotice("achievement", formatted, playerName, guid, lineID)
            handleRecordedMessage(recorded, threadId, true, nil, false)
        end
    end
end

function HANDLERS.CHAT_MSG_ACHIEVEMENT(_, text, playerName, _, _, _, _, _, _, _, _, lineID, guid)
    if not Util.HasSecret(text, playerName, lineID, guid) and type(text) == "string" and text ~= "" then
        local cleanName = (type(playerName) == "string") and Util.Trim(playerName) or ""
        local formatted = text
        if cleanName ~= "" and text:find("%s", 1, true) then
            local _, shortName = Util.NormalizePlayer(cleanName)
            local safeName = (shortName or cleanName):gsub("%%", "%%%%")
            local replaced = text:gsub("%%s", safeName)
            formatted = replaced
        end
        local recorded, threadId, isSelf = Store.RecordSystemMessage("achievement", formatted, playerName, guid, lineID)
        handleRecordedMessage(recorded, threadId, isSelf, nil, false)
    end
end

function HANDLERS.CHAT_MSG_IGNORED(_, text, playerName, _, _, _, _, _, _, _, _, lineID, guid)
    if Util.HasSecret(text, playerName, lineID, guid) then
        return
    end
    local cleanName = (type(playerName) == "string") and Util.Trim(playerName) or ""
    local shortName = nil
    if cleanName ~= "" then
        local _, s = Util.NormalizePlayer(cleanName)
        shortName = s
    end
    local display = shortName or cleanName
    local msgText = (type(text) == "string" and Util.Trim(text) ~= "" and Util.Trim(text) ~= cleanName)
        and Util.Trim(text)
        or (display ~= "" and (display .. " is ignoring you.") or "That player is ignoring you.")
    local recorded, threadId, isSelf = Store.RecordSystemMessage("warning", msgText, "", nil, lineID)
    handleRecordedMessage(recorded, threadId, isSelf, nil, false)
end

function HANDLERS.CHAT_MSG_BN_WHISPER_PLAYER_OFFLINE(_, text, playerName, _, _, _, _, _, _, _, _, lineID)
    if Util.HasSecret(text, playerName, lineID) then
        return
    end
    local cleanName = (type(playerName) == "string") and Util.Trim(playerName) or ""
    local msgText = (type(text) == "string" and Util.Trim(text) ~= "")
        and Util.Trim(text)
        or (cleanName ~= "" and (cleanName .. " is offline on Battle.net.") or "That Battle.net friend is currently offline.")
    local recorded, threadId, isSelf = Store.RecordSystemMessage("warning", msgText, "", nil, lineID)
    handleRecordedMessage(recorded, threadId, isSelf, nil, false)
end

function HANDLERS.PLAYER_LEVEL_UP(_, level, hpDelta, powerDelta, _, _, strDelta, agiDelta, staDelta, intDelta, spiDelta)
    if Util.HasSecret(level, hpDelta, powerDelta, strDelta, agiDelta, staDelta, intDelta, spiDelta)
        or type(level) ~= "number"
    then
        return
    end
    local gains = {}
    if type(hpDelta) == "number" and hpDelta > 0 then table.insert(gains, "+" .. hpDelta .. " HP") end
    if type(powerDelta) == "number" and powerDelta > 0 then table.insert(gains, "+" .. powerDelta .. " MP") end
    if type(strDelta) == "number" and strDelta > 0 then table.insert(gains, "+" .. strDelta .. " Str") end
    if type(agiDelta) == "number" and agiDelta > 0 then table.insert(gains, "+" .. agiDelta .. " Agi") end
    if type(staDelta) == "number" and staDelta > 0 then table.insert(gains, "+" .. staDelta .. " Sta") end
    if type(intDelta) == "number" and intDelta > 0 then table.insert(gains, "+" .. intDelta .. " Int") end
    if type(spiDelta) == "number" and spiDelta > 0 then table.insert(gains, "+" .. spiDelta .. " Spi") end
    local suffix = (#gains > 0) and (" (" .. table.concat(gains, ", ") .. ")") or ""
    local msg = string.format("Congratulations! You reached level %d!%s", level, suffix)
    local recorded, threadId, isSelf = Store.RecordSystemMessage("level", msg, "", nil, nil)
    handleRecordedMessage(recorded, threadId, isSelf)
    if ns.Ding and ns.Ding.OnPlayerLevelUp then
        ns.Ding.OnPlayerLevelUp(level)
    end
end

function HANDLERS.CHAT_MSG_SYSTEM(_, text, _, _, _, _, _, _, _, _, _, lineID)
    if Util.HasSecret(text, lineID) or type(text) ~= "string" or text == "" then
        return
    end
    local handled = false
    if ns.Actions and ns.Actions.HandleSystemOfflineMessage and ns.Actions.HandleSystemOfflineMessage(text) then
        handled = true
    end
    local inGroupRoll = Store.RecordPartyRollChat and Store.RecordPartyRollChat(text) or false
    if inGroupRoll then
        handled = true
    elseif not text:find("have reached level", 1, true) then
        local recorded, threadId, isSelf = Store.RecordSystemMessage("system", text, "", nil, lineID)
        if recorded then
            handleRecordedMessage(recorded, threadId, isSelf)
            handled = false
        end
    end
    if handled then
        scheduleUIRefresh()
    end
end

function HANDLERS.UPDATE_CHAT_COLOR()
    if Store.GetSyncBlizzardChannelColors and Store.GetSyncBlizzardChannelColors() then
        scheduleUIRefresh()
    end
end

function HANDLERS.PLAYER_REGEN_DISABLED()
    if ns.FocusGuard and ns.FocusGuard.OnCombatStarted then
        ns.FocusGuard.OnCombatStarted()
    end
    if ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.OnCombatStarted then
        ns.UI.MainWindow.OnCombatStarted()
    end
    if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.OnCombatStarted then
        ns.UI.ChatWindow.OnCombatStarted()
    end
end

function HANDLERS.PLAYER_REGEN_ENABLED()
    if ns.Actions and ns.Actions.RestoreDeferredWhoEvent then
        ns.Actions.RestoreDeferredWhoEvent()
    end
    if ns.Actions and ns.Actions.FlushDeferredBlizzardChatVisibility then
        ns.Actions.FlushDeferredBlizzardChatVisibility()
    end
    if ns.Actions and ns.Actions.FlushDeferredDamageMeterVisibility then
        ns.Actions.FlushDeferredDamageMeterVisibility()
    end
    if ns.Comm and ns.Comm.FlushDeferred then
        ns.Comm.FlushDeferred()
    end
    if whatsNewDeferredForCombat then
        whatsNewDeferredForCombat = false
        if ns.WhatsNew and ns.WhatsNew.ShouldShowOnLogin then
            local welcomeOpen = ns.UI and ns.UI.WelcomeView and ns.UI.WelcomeView.IsShown and ns.UI.WelcomeView.IsShown()
            if not welcomeOpen then
                local shouldShow, release = ns.WhatsNew.ShouldShowOnLogin()
                if shouldShow and release and ns.UI and ns.UI.WhatsNewView and ns.UI.WhatsNewView.Show then
                    ns.UI.WhatsNewView.Show(release.version)
                end
            end
        end
    end
    schedulePartyStatsSnapshot()
    if ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.OnCombatEnded then
        ns.UI.MainWindow.OnCombatEnded()
    end
    if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.OnCombatEnded then
        ns.UI.ChatWindow.OnCombatEnded()
    end
    if ns.UI and ns.UI.ChatWindow and (
        (ns.UI.ChatWindow.IsViewingPartyStats and ns.UI.ChatWindow.IsViewingPartyStats())
        or (ns.UI.ChatWindow.IsViewingPartyAwards and ns.UI.ChatWindow.IsViewingPartyAwards())
    ) then
        scheduleUIRefresh()
    end
end

function HANDLERS.GLOBAL_MOUSE_DOWN()
    if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.OnGlobalMouseDown then
        ns.UI.ChatWindow.OnGlobalMouseDown()
    end
end

function HANDLERS.GROUP_JOINED(_, category, partyGUID)
    loginGroupHydrationPending = false
    if Util.HasSecret(category) or type(category) ~= "number" then
        category = nil
    end
    if Util.HasSecret(partyGUID) then
        partyGUID = nil
    end
    local active, isNewParty = Store.SyncActiveParty(partyGUID, false, category)
    local preferredActive = Store.GetActiveParty and Store.GetActiveParty() or nil
    if isNewParty and active and active == preferredActive and ns.Actions and ns.Actions.ResetDamageMeter then
        ns.Actions.ResetDamageMeter(active.id)
    end
    if ns.Actions and ns.Actions.SyncVoiceState then
        ns.Actions.SyncVoiceState()
    end
    if active and ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.OnPartyJoined then
        ns.UI.ChatWindow.OnPartyJoined(active)
    end
    if ns.Actions and ns.Actions.CheckPartyLootAlert then
        ns.Actions.CheckPartyLootAlert(false)
    end
    if ns.Comm and ns.Comm.GetActiveGroupChannel and ns.Comm.AnnouncePresence then
        local groupChan = ns.Comm.GetActiveGroupChannel()
        if groupChan then
            ns.Comm.AnnouncePresence(groupChan)
        end
    end
    if ns.PartyBackfill and ns.PartyBackfill.ScheduleRequest then
        ns.PartyBackfill.ScheduleRequest("join", 4)
    end
    scheduleUIRefresh()
end

function HANDLERS.GROUP_LEFT(_, category)
    loginGroupHydrationPending = false
    if Util.HasSecret(category) or type(category) ~= "number" then
        category = nil
    end
    Store.ArchiveActiveParty(category)
    local remaining = Store.GetActiveParty and Store.GetActiveParty() or nil
    if not remaining then
        readyCheckGeneration = readyCheckGeneration + 1
        Store.ClearReadyCheck()
        if ns.Actions and ns.Actions.ResetPartyLootAlert then
            ns.Actions.ResetPartyLootAlert()
        end
        if ns.Actions and ns.Actions.ClearVoiceState then
            ns.Actions.ClearVoiceState()
        end
    else
        if ns.Actions and ns.Actions.SyncVoiceState then
            ns.Actions.SyncVoiceState()
        end
        if ns.Actions and ns.Actions.CheckPartyLootAlert then
            ns.Actions.CheckPartyLootAlert(false)
        end
    end
    scheduleUIRefresh()
end

function HANDLERS.LEAVE_PARTY_CONFIRMATION(_, reason)
    if ns.Actions and ns.Actions.HandleLeavePartyConfirmation then
        ns.Actions.HandleLeavePartyConfirmation(reason)
    end
end

function HANDLERS.PARTY_LOOT_METHOD_CHANGED()
    syncPartyGuarded()
    if ns.Actions and ns.Actions.CheckPartyLootAlert then
        ns.Actions.CheckPartyLootAlert(true)
    end
    scheduleUIRefresh()
end

function HANDLERS.READY_CHECK(_, initiator)
    readyCheckGeneration = readyCheckGeneration + 1
    Store.StartReadyCheck()
    if not Util.HasSecret(initiator) and type(initiator) == "string" and initiator ~= "" then
        Store.SetMemberReadyState(initiator, true)
    end
    scheduleUIRefresh()
end

function HANDLERS.READY_CHECK_CONFIRM(_, unitTarget, isReady)
    if not Util.HasSecret(unitTarget, isReady) and type(unitTarget) == "string" then
        Store.SetMemberReadyState(unitTarget, isReady and true or false)
    end
    scheduleUIRefresh()
end

function HANDLERS.READY_CHECK_FINISHED()
    local finishedGen = readyCheckGeneration
    if C_Timer and C_Timer.After then
        C_Timer.After(6, function()
            if readyCheckGeneration == finishedGen then
                Store.ClearReadyCheck()
                scheduleUIRefresh()
            end
        end)
    else
        Store.ClearReadyCheck()
    end
    scheduleUIRefresh()
end

function HANDLERS.CHAT_MSG_LOOT(_, text, _, _, _, _, _, _, _, _, _, lineID)
    if Util.HasSecret(text) or type(text) ~= "string" then
        return
    end
    local safeLineID = (not Util.HasSecret(lineID)) and lineID or nil
    local updated = Store.RecordPartyLootChat(text) and true or false
    local recorded, threadId, isSelf = Store.RecordCombatMessage("loot", text, safeLineID)
    if recorded then
        handleRecordedMessage(recorded, threadId, isSelf, nil, false)
    elseif updated then
        scheduleUIRefresh()
    end
end

function HANDLERS.START_LOOT_ROLL(_, rollID)
    if not Util.HasSecret(rollID) and type(rollID) == "number" then
        if Store.RecordPartyLootRollStart(rollID) then
            scheduleUIRefresh()
        end
    end
end

function HANDLERS.LOOT_HISTORY_UPDATE_DROP(_, encounterID, lootListKey)
    if not Util.HasSecret(encounterID, lootListKey)
        and type(encounterID) == "number"
        and type(lootListKey) == "number"
    then
        if Store.SyncEncounterLootDrop(encounterID, lootListKey) then
            scheduleUIRefresh()
        end
    end
end

function HANDLERS.LOOT_HISTORY_UPDATE_ENCOUNTER(_, encounterID)
    if Util.HasSecret(encounterID)
        or type(encounterID) ~= "number"
        or not (C_LootHistory and C_LootHistory.GetSortedDropsForEncounter)
    then
        return
    end
    local ok, drops = pcall(C_LootHistory.GetSortedDropsForEncounter, encounterID)
    if not ok or type(drops) ~= "table" then
        return
    end
    local anyUpdated = false
    for i = 1, #drops do
        local d = drops[i]
        if type(d) == "table" then
            local listKey = rawget(d, "lootListKey")
            if not Util.HasSecret(listKey) then
                if listKey == nil then
                    listKey = rawget(d, "lootListID")
                end
                if not Util.HasSecret(listKey) and type(listKey) == "number" and Store.SyncEncounterLootDrop(encounterID, listKey) then
                    anyUpdated = true
                end
            end
        end
    end
    if anyUpdated then
        scheduleUIRefresh()
    end
end

function HANDLERS.UPDATE_BINDINGS()
    if ns.FocusGuard and ns.FocusGuard.InvalidateBindings then
        ns.FocusGuard.InvalidateBindings()
    end
    if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.SyncEnterBinding then
        ns.UI.ChatWindow.SyncEnterBinding()
    end
end

local function onCameraControlStarted()
    if ns.FocusGuard and ns.FocusGuard.OnCameraOrWorldControl then
        ns.FocusGuard.OnCameraOrWorldControl()
    end
end
HANDLERS.PLAYER_STARTED_LOOKING = onCameraControlStarted
HANDLERS.PLAYER_STARTED_TURNING = onCameraControlStarted

function HANDLERS.PLAYER_STARTED_MOVING()
    if ns.FocusGuard and ns.FocusGuard.OnPlayerStartedMoving then
        ns.FocusGuard.OnPlayerStartedMoving()
    end
end

function HANDLERS.CVAR_UPDATE(_, cvarName)
    if not Util.HasSecret(cvarName) and type(cvarName) == "string" then
        local norm = cvarName:lower():gsub("_", "")
        if norm == "damagemeterenabled" and ns.Actions and ns.Actions.ApplyBlizzardDamageMeterVisibility then
            ns.Actions.ApplyBlizzardDamageMeterVisibility()
        end
        if norm == "showtimestamps" or norm == "damagemeterenabled" then
            scheduleUIRefresh()
        end
    end
end

function HANDLERS.UNIT_FLAGS(_, unit)
    if not Util.HasSecret(unit)
        and type(unit) == "string"
        and (unit == "player" or unit:sub(1, 5) == "party" or unit:sub(1, 4) == "raid")
    then
        if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.IsViewingPartyRoster and ns.UI.ChatWindow.IsViewingPartyRoster() then
            schedulePartySync()
        end
    end
end

function HANDLERS.UNIT_AURA(_, unitTarget, updateInfo)
    if ns.AutoThank and ns.AutoThank.OnUnitAura then
        ns.AutoThank.OnUnitAura(unitTarget, updateInfo)
    end
end

function HANDLERS.UNIT_SPELLCAST_SENT(_, unitTarget, target, castGUID, spellID)
    if ns.AutoThank and ns.AutoThank.OnUnitSpellcastSent then
        ns.AutoThank.OnUnitSpellcastSent(unitTarget, target, castGUID, spellID)
    end
end

function HANDLERS.UNIT_SPELLCAST_SUCCEEDED(_, unitTarget, castGUID)
    if ns.AutoThank and ns.AutoThank.OnUnitSpellcastSucceeded then
        ns.AutoThank.OnUnitSpellcastSucceeded(unitTarget, castGUID)
    end
end

local function onUnitSpellcastFailed(_, unitTarget, castGUID)
    if ns.AutoThank and ns.AutoThank.OnUnitSpellcastFailed then
        ns.AutoThank.OnUnitSpellcastFailed(unitTarget, castGUID)
    end
end
HANDLERS.UNIT_SPELLCAST_FAILED = onUnitSpellcastFailed
HANDLERS.UNIT_SPELLCAST_INTERRUPTED = onUnitSpellcastFailed

function HANDLERS.RESURRECT_REQUEST(_, inviter)
    if ns.AutoThank and ns.AutoThank.OnResurrectRequest then
        ns.AutoThank.OnResurrectRequest(inviter)
    end
end

local function onPlayerAlive()
    if ns.AutoThank and ns.AutoThank.OnPlayerAlive then
        ns.AutoThank.OnPlayerAlive()
    end
end
HANDLERS.PLAYER_ALIVE = onPlayerAlive
HANDLERS.PLAYER_UNGHOST = onPlayerAlive

function HANDLERS.COMBAT_TEXT_UPDATE(_, combatTextType)
    if ns.AutoThank and ns.AutoThank.OnCombatTextUpdate then
        ns.AutoThank.OnCombatTextUpdate(combatTextType)
    end
end

function HANDLERS.CHAT_MSG_CHANNEL(_, text, playerName, _, channelName, _, _, _, _, channelBaseName, _, lineID, guid)
    if Util.HasSecret(text, playerName, channelName, channelBaseName, lineID, guid) then
        return
    end
    local hasBase = type(channelBaseName) == "string" and Util.Trim(channelBaseName) ~= ""
    local hasFull = type(channelName) == "string" and Util.Trim(channelName) ~= ""
    if not hasBase and not hasFull then
        return
    end
    if type(playerName) ~= "string" or Util.Trim(playerName) == "" then
        if type(text) == "string" and Util.Trim(text) ~= "" and Store.RecordChannelAlert then
            local normChannel, zoneName = Util.ParseChannelInfo(channelBaseName, channelName)
            if type(normChannel) == "string" and normChannel ~= "" and not Util.IsHiddenAddonChannel(normChannel) then
                local recorded, threadId, isSelf = Store.RecordChannelAlert(normChannel, text, zoneName, lineID)
                handleRecordedMessage(recorded, threadId, isSelf, text)
            end
        end
        return
    end
    local recorded, threadId, _, isSelf = Store.RecordMessage(text, playerName, channelBaseName, channelName, guid, lineID)
    handleRecordedMessage(recorded, threadId, isSelf, text)
end

function HANDLERS.CHAT_MSG_WHISPER_INFORM(_, text, targetName, _, _, _, _, _, _, _, _, lineID)
    local selfFullName, myGuid = Util.GetSelfIdentity()
    if Util.HasSecret(text, targetName, lineID) or type(text) ~= "string" then
        return
    end
    local existingSelfKey = Store.FindPlayerByGUID(myGuid)
    if existingSelfKey then
        selfFullName = existingSelfKey
    end
    if type(selfFullName) ~= "string" or selfFullName == "" then
        return
    end

    local selfKey = Util.NormalizePlayer(selfFullName)
    local targetDisplay = targetName
    local targetKeyNormalized = nil
    if type(targetName) == "string" and targetName ~= "" then
        local targetKey, shortTarget = Util.NormalizePlayer(targetName)
        if targetKey:lower() == selfKey:lower() then
            return
        end
        local resolvedKey = Store.FindPlayerByName and Store.FindPlayerByName(targetKey) or nil
        if not resolvedKey then
            resolvedKey = Store.FindPlayerByName and Store.FindPlayerByName(shortTarget) or nil
        end
        targetKeyNormalized = resolvedKey or targetKey
        targetDisplay = shortTarget
    end

    local formatted = (type(targetDisplay) == "string" and targetDisplay ~= "")
        and ("[To " .. targetDisplay .. "] " .. text)
        or text

    local recorded, threadId, _, isSelf = Store.RecordMessage(formatted, selfFullName, "Whisper", "Whisper", myGuid, lineID, targetKeyNormalized)
    handleRecordedMessage(recorded, threadId, isSelf, text)
end

local function onStatusReplyEvent(event, text, playerName, _, _, _, _, _, _, _, _, lineID, guid)
    if Util.HasSecret(text, playerName, lineID, guid) then
        return
    end
    local kind = (event == "CHAT_MSG_AFK") and "AFK" or "DND"
    local recorded, threadId = Store.RecordDMStatusReply(kind, playerName, text, guid, lineID)
    handleRecordedMessage(recorded, threadId, true)
end
HANDLERS.CHAT_MSG_AFK = onStatusReplyEvent
HANDLERS.CHAT_MSG_DND = onStatusReplyEvent

local function onBNetWhisperEvent(event, text, playerName, _, _, _, _, _, _, _, _, lineID, _, bnSenderID)
    if Util.HasSecret(text, playerName, lineID, bnSenderID) then
        return
    end
    if type(text) ~= "string" or type(bnSenderID) ~= "number" or bnSenderID <= 0 then
        return
    end
    local bnetKey, displayName, battleTag = ns.Actions.ResolveBNetSender(bnSenderID, playerName)
    local isOutgoing = (event == "CHAT_MSG_BN_WHISPER_INFORM")
    local recorded, threadId, isSelf = Store.RecordBNetMessage(bnetKey, displayName, battleTag, bnSenderID, text, isOutgoing, lineID)
    if not isOutgoing and threadId and ns.Typing and ns.Typing.ClearSender then
        ns.Typing.ClearSender(threadId, bnetKey)
    end
    if not isOutgoing and ns.WhisperInvite and ns.WhisperInvite.OnBNetWhisper then
        ns.WhisperInvite.OnBNetWhisper(text, bnetKey, displayName, bnSenderID)
    end
    handleRecordedMessage(recorded, threadId, isSelf, text)
end
HANDLERS.CHAT_MSG_BN_WHISPER = onBNetWhisperEvent
HANDLERS.CHAT_MSG_BN_WHISPER_INFORM = onBNetWhisperEvent

function HANDLERS.WHO_LIST_UPDATE()
    if ns.Actions and ns.Actions.OnWhoListUpdate then
        ns.Actions.OnWhoListUpdate()
    end
end

-- Group-bound family handlers
local function onChannelWindowEvent()
    if ns.Actions and ns.Actions.ApplyBlizzardChatVisibility then
        ns.Actions.ApplyBlizzardChatVisibility()
    end
    scheduleUIRefresh()
end

local function onLanguageEvent()
    scheduleUIRefresh()
end

local function onDamageMeterEvent()
    if not (InCombatLockdown and InCombatLockdown())
        and Store.GetHideBlizzardDamageMeter and Store.GetHideBlizzardDamageMeter()
        and ns.Actions and ns.Actions.ApplyBlizzardDamageMeterVisibility
    then
        ns.Actions.ApplyBlizzardDamageMeterVisibility()
    end
    if ns.UI and ns.UI.ChatWindow and (
        (ns.UI.ChatWindow.IsViewingPartyStats and ns.UI.ChatWindow.IsViewingPartyStats())
        or (ns.UI.ChatWindow.IsViewingPartyAwards and ns.UI.ChatWindow.IsViewingPartyAwards())
    ) then
        scheduleUIRefresh()
    end
end

local function onVoiceEvent(event, ...)
    if ns.Actions and ns.Actions.OnVoiceEvent then
        ns.Actions.OnVoiceEvent(event, ...)
    end
    if event == "VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED" then
        if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.IsViewingPartyRoster and ns.UI.ChatWindow.IsViewingPartyRoster() then
            scheduleUIRefresh()
        end
    else
        scheduleUIRefresh()
    end
end

local NOTABLE_CHANNEL_NOTICES = {
    YOU_JOINED = { kind = "system", verb = "Joined channel" },
    YOU_LEFT = { kind = "system", verb = "Left channel" },
    WRONG_PASSWORD = { kind = "warning", verb = "Wrong password for channel" },
    BANNED = { kind = "warning", verb = "You are banned from channel" },
    NOT_MEMBER = { kind = "warning", verb = "You are not a member of channel" },
    THROTTLED = { kind = "warning", verb = "Your messages are being throttled in channel" },
    INVALID_NAME = { kind = "warning", verb = "Invalid channel name" },
    MUTED = { kind = "warning", verb = "You do not have permission to speak in channel" },
}

function HANDLERS.CHAT_MSG_CHANNEL_NOTICE(_, noticeType, _, _, channelString, _, _, _, channelNumber, channelName)
    if not Util.HasSecret(noticeType, channelString, channelNumber, channelName) and type(noticeType) == "string" then
        local info = NOTABLE_CHANNEL_NOTICES[noticeType]
        if info then
            local normChannel = Util.NormalizeChannelName(channelName, channelString)
            if not Util.IsHiddenAddonChannel(normChannel) then
                local label = (type(channelString) == "string" and Util.Trim(channelString) ~= "")
                    and Util.Trim(channelString)
                    or ((type(channelName) == "string" and Util.Trim(channelName) ~= "") and Util.Trim(channelName) or "")
                local msgText = (label ~= "") and (info.verb .. ": " .. label) or info.verb
                local recorded, threadId, isSelf = Store.RecordSystemMessage(info.kind, msgText, "", nil, nil)
                handleRecordedMessage(recorded, threadId, isSelf, nil, false)
            end
        end
    end
    onChannelWindowEvent()
end

for i = 1, #FRIENDS_EVENTS do HANDLERS[FRIENDS_EVENTS[i]] = onFriendsEvent end
for i = 1, #PARTY_SYNC_EVENTS do HANDLERS[PARTY_SYNC_EVENTS[i]] = schedulePartySync end
HANDLERS.UNIT_NAME_UPDATE = function(_, unitTarget)
    if Util.HasSecret(unitTarget) or type(unitTarget) ~= "string" then
        return
    end
    if not (unitTarget:match("^party%d+$") or unitTarget:match("^raid%d+$")) then
        return
    end
    if isInAnyGroup() then
        schedulePartySync()
    end
end
HANDLERS.UNIT_PHASE = function(_, unitTarget)
    if Util.HasSecret(unitTarget) or type(unitTarget) ~= "string" then
        return
    end
    if not (unitTarget == "player" or unitTarget:match("^party%d+$") or unitTarget:match("^raid%d+$")) then
        return
    end
    if isInAnyGroup() then
        schedulePartySync()
    end
end
for i = 1, #QUEST_SESSION_EVENTS do HANDLERS[QUEST_SESSION_EVENTS[i]] = schedulePartySync end
HANDLERS.ZONE_CHANGED_NEW_AREA = function()
    if ns._ChatUI and ns._ChatUI.RecordLiveZone then
        ns._ChatUI.RecordLiveZone(getCurrentZoneName())
    end
    schedulePartySync()
    scheduleUIRefresh()
end
for i = 1, #CHANNEL_WINDOW_EVENTS do HANDLERS[CHANNEL_WINDOW_EVENTS[i]] = onChannelWindowEvent end
for i = 1, #LANGUAGE_EVENTS do HANDLERS[LANGUAGE_EVENTS[i]] = onLanguageEvent end
for i = 1, #DAMAGE_METER_EVENTS do HANDLERS[DAMAGE_METER_EVENTS[i]] = onDamageMeterEvent end
for i = 1, #VOICE_EVENTS do HANDLERS[VOICE_EVENTS[i]] = onVoiceEvent end

for ev, chan in pairs(SIMPLE_CHAT_EVENTS) do
    local subtype = GROUP_CHAT_SUBTYPES[ev]
    HANDLERS[ev] = function(_, text, playerName, _, _, _, _, _, _, _, _, lineID, guid)
        if Util.HasSecret(text, playerName, lineID, guid) then
            return
        end
        if ev == "CHAT_MSG_RAID_WARNING" and (type(playerName) ~= "string" or Util.Trim(playerName) == "") then
            if type(text) == "string" and Util.Trim(text) ~= "" and not Store.IsDuplicateLineID(lineID) then
                if Store.GetActiveParty and Store.GetActiveParty() and Store.RecordPartySystemMessage then
                    local threadId = Store.RecordPartySystemMessage("|cffff4800[Raid Warning]|r " .. text, "RaidWarning")
                    handleRecordedMessage(threadId ~= nil, threadId, true, nil, false)
                else
                    local recorded, threadId, isSelf = Store.RecordSystemMessage("warning", text, "", nil, nil)
                    handleRecordedMessage(recorded, threadId, isSelf, nil, false)
                end
            end
            return
        end
        local recorded, threadId, _, isSelf = Store.RecordMessage(text, playerName, chan, chan, guid, lineID, nil, subtype)
        if not isSelf and threadId and ns.Typing and ns.Typing.ClearSender then
            ns.Typing.ClearSender(threadId, playerName)
        end
        if ev == "CHAT_MSG_WHISPER" and not isSelf and ns.WhisperInvite and ns.WhisperInvite.OnWhisper then
            ns.WhisperInvite.OnWhisper(text, playerName, guid)
        end
        handleRecordedMessage(recorded, threadId, isSelf, text)
    end
end

for ev, label in pairs(LOCAL_CHAT_EVENTS) do
    local subtype = LOCAL_CHAT_SUBTYPES[ev]
    HANDLERS[ev] = function(_, text, playerName, languageName, _, _, _, _, _, _, languageID, lineID, guid)
        recordLocalChat(label, text, playerName, languageName, languageID, lineID, guid, subtype)
    end
end

local SELF_TRADESKILL_GLOBALS = {
    "TRADESKILL_LOG_FIRSTPERSON",
    "LOOT_ITEM_CREATED_SELF",
    "LOOT_ITEM_CREATED_SELF_MULTIPLE",
    "OPEN_LOCK_SELF",
    "SPELLPERFORMGOSELF",
    "SPELLPERFORMGOSELFTARGETTED",
    "SPELLCASTGOSELF",
    "SPELLCASTGOSELFTARGETTED",
}

---@param text? string
---@param playerName? string
---@param guid? string
---@return boolean
local function isSelfTradeskillOrOpening(text, playerName, guid)
    if type(guid) == "string" and guid ~= "" then
        local selfGuid = Util.GetSelfGUID()
        if selfGuid then
            return guid == selfGuid
        end
    end
    if type(playerName) == "string" and playerName ~= "" then
        local normKey = Util.NormalizePlayer(playerName)
        return Util.IsSelfPlayer(normKey)
    end
    if type(text) ~= "string" or text == "" then
        return false
    end
    if Util.MatchGlobalString then
        for i = 1, #SELF_TRADESKILL_GLOBALS do
            if Util.MatchGlobalString(text, SELF_TRADESKILL_GLOBALS[i]) then
                return true
            end
        end
    end
    if text:match("^You create:?%s+") or text:match("^You perform%s+") or text:match("^You cast%s+") then
        return true
    end
    return false
end

for ev, kind in pairs(SYSTEM_CHAT_EVENTS) do
    HANDLERS[ev] = function(_, text, playerName, _, _, _, _, _, _, _, _, lineID, guid)
        if Util.HasSecret(text, playerName, lineID, guid) then
            return
        end
        if kind == "tradeskill" and not isSelfTradeskillOrOpening(text, playerName, guid) then
            return
        end
        local recorded, threadId, isSelf = Store.RecordSystemMessage(kind, text, playerName, guid, lineID)
        handleRecordedMessage(recorded, threadId, isSelf, nil, false)
    end
end

for ev, kind in pairs(COMBAT_CHAT_EVENTS) do
    HANDLERS[ev] = function(_, text, _, _, _, _, _, _, _, _, _, lineID)
        if Util.HasSecret(text, lineID) then
            return
        end
        local recorded, threadId, isSelf = Store.RecordCombatMessage(kind, text, lineID)
        handleRecordedMessage(recorded, threadId, isSelf, nil, false)
    end
end

for ev, mode in pairs(BOSS_CHAT_EVENTS) do
    HANDLERS[ev] = function(_, text, senderName, _, _, _, _, _, _, _, _, lineID, guid)
        if Util.HasSecret(text, senderName, lineID, guid) then
            return
        end
        if type(text) == "string" and text ~= "" and not Store.IsDuplicateLineID(lineID) then
            local formatted = formatNpcOrBossText(text, senderName, mode)
            if Store.GetActiveParty and Store.GetActiveParty() and Store.RecordPartySystemMessage then
                local threadId = Store.RecordPartySystemMessage("|cffffaa33" .. formatted .. "|r", "BossEmote")
                handleRecordedMessage(threadId ~= nil, threadId, true, nil, false)
            else
                local recorded, threadId, isSelf = Store.RecordSystemMessage("boss", formatted, "", nil, nil)
                handleRecordedMessage(recorded, threadId, isSelf, nil, false)
            end
        end
    end
end

for ev, hex in pairs(BG_SYSTEM_EVENTS) do
    HANDLERS[ev] = function(_, text, _, _, _, _, _, _, _, _, _, lineID)
        if Util.HasSecret(text, lineID) then
            return
        end
        if type(text) == "string" and text ~= "" and not Store.IsDuplicateLineID(lineID) then
            local colored = "|cff" .. hex .. text .. "|r"
            if Store.GetActiveParty and Store.GetActiveParty() and Store.RecordPartySystemMessage then
                local threadId = Store.RecordPartySystemMessage(colored, "BGAlert")
                handleRecordedMessage(threadId ~= nil, threadId, true, nil, false)
            else
                local recorded, threadId, isSelf = Store.RecordSystemMessage("bg", colored, "", nil, nil)
                handleRecordedMessage(recorded, threadId, isSelf, nil, false)
            end
        end
    end
end

for ev, mode in pairs(NPC_CHAT_EVENTS) do
    HANDLERS[ev] = function(_, text, senderName, _, _, _, _, _, _, _, _, lineID, guid)
        if not (Store.GetCaptureNpcChat and Store.GetCaptureNpcChat()) then
            return
        end
        if Util.HasSecret(text, senderName, lineID, guid) then
            return
        end
        if type(text) == "string" and text ~= "" then
            local formatted = formatNpcOrBossText(text, senderName, mode)
            local recorded, threadId, isSelf = Store.RecordSystemMessage("npc", formatted, "", nil, lineID)
            handleRecordedMessage(recorded, threadId, isSelf)
        end
    end
end

HANDLERS.CHAT_MSG_TARGETICONS = function(_, text, _, _, _, _, _, _, _, _, _, lineID)
    if Util.HasSecret(text, lineID) or type(text) ~= "string" or Util.Trim(text) == "" then
        return
    end
    if Store.IsDuplicateLineID(lineID) then
        return
    end
    if Store.GetActiveParty and Store.GetActiveParty() and Store.RecordPartySystemMessage then
        local threadId = Store.RecordPartySystemMessage("|cffffd100" .. text .. "|r", "LootAlert")
        handleRecordedMessage(threadId ~= nil, threadId, true, nil, false)
    else
        local recorded, threadId, isSelf = Store.RecordSystemMessage("system", text, "", nil, nil)
        handleRecordedMessage(recorded, threadId, isSelf, nil, false)
    end
end

HANDLERS.CHAT_MSG_PING = function(_, text, _, _, _, _, _, _, _, _, _, lineID)
    if Util.HasSecret(text, lineID) or type(text) ~= "string" or Util.Trim(text) == "" then
        return
    end
    if Store.IsDuplicateLineID(lineID) then
        return
    end
    if Store.GetActiveParty and Store.GetActiveParty() and Store.RecordPartySystemMessage then
        local threadId = Store.RecordPartySystemMessage("|cff7ec8e3" .. text .. "|r", "BGAlert")
        handleRecordedMessage(threadId ~= nil, threadId, true, nil, false)
    else
        local recorded, threadId, isSelf = Store.RecordSystemMessage("system", text, "", nil, nil)
        handleRecordedMessage(recorded, threadId, isSelf, nil, false)
    end
end

HANDLERS.CHAT_MSG_GUILD_ITEM_LOOTED = function(_, text, playerName, _, _, _, _, _, _, _, _, lineID, guid)
    if Util.HasSecret(text, playerName, lineID, guid) or type(text) ~= "string" or Util.Trim(text) == "" then
        return
    end
    local cleanName = (type(playerName) == "string") and Util.Trim(playerName) or ""
    local formatted = text
    if cleanName ~= "" and text:find("%s", 1, true) then
        local _, shortName = Util.NormalizePlayer(cleanName)
        local safeName = (shortName or cleanName):gsub("%%", "%%%%")
        formatted = (text:gsub("%%s", safeName))
    end
    local recorded, threadId, isSelf = Store.RecordSystemMessage("loot", formatted, playerName, guid, lineID)
    handleRecordedMessage(recorded, threadId, isSelf, nil, false)
end

HANDLERS.QUEST_DETAIL = function()
    if ns.Actions and ns.Actions.HandleQuestDetail then
        ns.Actions.HandleQuestDetail()
    end
end

HANDLERS.QUEST_ACCEPT_CONFIRM = function(_, name, questTitle)
    if Util.HasSecret(name, questTitle) then
        return
    end
    if ns.Actions and ns.Actions.HandleQuestAcceptConfirm then
        ns.Actions.HandleQuestAcceptConfirm(name, questTitle)
    end
end

HANDLERS.UI_INFO_MESSAGE = function(_, _, message)
    if Util.HasSecret(message) then
        return
    end
    if ns.Actions and ns.Actions.HandleQuestPushInfoMessage then
        ns.Actions.HandleQuestPushInfoMessage(message)
    end
end

-- ============================================================================
-- Frame Registration & Dispatch
-- ============================================================================

function HANDLERS.CHAT_MSG_ADDON(_, prefix, text, channel, sender)
    if ns.Comm and ns.Comm.OnAddonMessage then
        ns.Comm.OnAddonMessage(prefix, text, channel, sender)
    end
end

function HANDLERS.BN_CHAT_MSG_ADDON(_, prefix, text, channel, senderID)
    if ns.Comm and ns.Comm.OnBNetAddonMessage then
        ns.Comm.OnBNetAddonMessage(prefix, text, channel, senderID)
    end
end

local function onDisplayBoundsChanged()
    if ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.SyncResizeBounds then
        ns.UI.MainWindow.SyncResizeBounds()
    end
end
HANDLERS.DISPLAY_SIZE_CHANGED = onDisplayBoundsChanged
HANDLERS.UI_SCALE_CHANGED = onDisplayBoundsChanged

local SAFE_REGISTER_EVENTS = {
    DISPLAY_SIZE_CHANGED = true,
    UI_SCALE_CHANGED = true,
    GUILD_MOTD = true,
    GUILD_EVENT_LOG_UPDATE = true,
    GUILDBANKFRAME_OPENED = true,
    GUILDBANKFRAME_CLOSED = true,
    GUILDBANKBAGSLOTS_CHANGED = true,
    GUILDBANK_UPDATE_TABS = true,
    GUILDBANK_UPDATE_MONEY = true,
    GUILDBANKLOG_UPDATE = true,
    CHAT_MSG_GUILD_ACHIEVEMENT = true,
    CHAT_MSG_GUILD_ITEM_LOOTED = true,
    CHAT_MSG_COLLECTED_APPEARANCE = true,
    CHAT_MSG_PET_INFO = true,
    CHAT_MSG_TARGETICONS = true,
    CHAT_MSG_PING = true,
    UNIT_FLAGS = true,
    PLAYER_ROLES_ASSIGNED = true,
    LANGUAGE_LIST_CHANGED = true,
    ALTERNATIVE_DEFAULT_LANGUAGE_CHANGED = true,
    CAN_PLAYER_SPEAK_LANGUAGE_CHANGED = true,
    DAMAGE_METER_COMBAT_SESSION_UPDATED = true,
    DAMAGE_METER_CURRENT_SESSION_UPDATED = true,
    DAMAGE_METER_RESET = true,
    LEAVE_PARTY_CONFIRMATION = true,
    QUEST_DETAIL = true,
    QUEST_ACCEPT_CONFIRM = true,
    UI_INFO_MESSAGE = true,
    CHAT_MSG_ADDON = true,
    BN_CHAT_MSG_ADDON = true,
    PLAYER_STARTED_LOOKING = true,
    PLAYER_STARTED_TURNING = true,
    PLAYER_STARTED_MOVING = true,
    RESURRECT_REQUEST = true,
    PLAYER_ALIVE = true,
    PLAYER_UNGHOST = true,
    COMBAT_TEXT_UPDATE = true,
    UNIT_PHASE = true,
}
for i = 1, #QUEST_SESSION_EVENTS do SAFE_REGISTER_EVENTS[QUEST_SESSION_EVENTS[i]] = true end
for ev in pairs(BOSS_CHAT_EVENTS) do SAFE_REGISTER_EVENTS[ev] = true end
for ev in pairs(BG_SYSTEM_EVENTS) do SAFE_REGISTER_EVENTS[ev] = true end
for ev in pairs(NPC_CHAT_EVENTS) do SAFE_REGISTER_EVENTS[ev] = true end

local eventFrame = CreateFrame("Frame")
for ev in pairs(HANDLERS) do
    if SAFE_REGISTER_EVENTS[ev] then
        pcall(eventFrame.RegisterEvent, eventFrame, ev)
    else
        eventFrame:RegisterEvent(ev)
    end
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local handler = HANDLERS[event]
    if handler then
        handler(event, ...)
    end
end)
