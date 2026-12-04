---@type string, YapperNS
local addonName, ns = ...

local Config = ns.Config
local Util = ns.Util
local Store = ns.Store

local refreshPending = false
local refreshFullChat = false
local partySyncPending = false
local guildRefreshPending = false
local readyCheckGeneration = 0
local statsSnapshotPending = false
local lastStatsSnapshotAt = 0
local STATS_SNAPSHOT_COOLDOWN_SECONDS = 30
local lastGuildMotdText = nil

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

local sharedRefreshOpts = { fullChat = false }
local GUILD_REFRESH_THROTTLE_SECONDS = 2.0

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

local function runScheduledPartySync()
    partySyncPending = false
    Store.SyncActiveParty()
    scheduleUIRefresh()
end

local function schedulePartySync()
    if not (C_Timer and C_Timer.After) then
        Store.SyncActiveParty()
        scheduleUIRefresh()
        return
    end
    if partySyncPending then
        return
    end
    partySyncPending = true
    C_Timer.After(Config.REFRESH_THROTTLE_SECONDS, runScheduledPartySync)
end

local function runScheduledGuildCacheRefresh()
    guildRefreshPending = false
    if ns.Actions and ns.Actions.RefreshGuildCache then
        ns.Actions.RefreshGuildCache()
    end
    scheduleUIRefresh()
end

local function scheduleGuildCacheRefresh()
    if not (C_Timer and C_Timer.After) then
        if ns.Actions and ns.Actions.RefreshGuildCache then
            ns.Actions.RefreshGuildCache()
        end
        scheduleUIRefresh()
        return
    end
    if guildRefreshPending then
        return
    end
    guildRefreshPending = true
    C_Timer.After(GUILD_REFRESH_THROTTLE_SECONDS, runScheduledGuildCacheRefresh)
end

---@param recorded boolean
---@param threadId? string
---@param isSelf? boolean
---@param rawText? string
local function handleRecordedMessage(recorded, threadId, isSelf, rawText)
    if not recorded then
        return
    end
    if threadId and ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.OnNewMessage then
        ns.UI.ChatWindow.OnNewMessage(threadId, isSelf, rawText)
    end
    if isSelf then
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
    if hasanysecretvalues and hasanysecretvalues(zone) then
        return nil
    end
    if type(zone) == "string" and zone ~= "" then
        return zone
    end
    return nil
end

---@param channelLabel string
---@param text any
---@param playerName any
---@param languageName any
---@param languageID any
---@param lineID any
---@param guid any
local function recordLocalChat(channelLabel, text, playerName, languageName, languageID, lineID, guid)
    if hasanysecretvalues and hasanysecretvalues(text, playerName, languageName, languageID, lineID, guid) then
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
    local recorded, threadId, _, isSelf = Store.RecordMessage(text, playerName, baseName, baseName, guid, lineID, nil, nil, langTag, langUnknown)
    handleRecordedMessage(recorded, threadId, isSelf, text)
end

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

-- Group-thread subtypes that keep their base channel for analytics but render distinctly in party/raid threads
---@type table<string, string>
local GROUP_CHAT_SUBTYPES = {
    CHAT_MSG_RAID_WARNING = "RaidWarning",
}

---@type table<string, string>
local LOCAL_CHAT_EVENTS = {
    CHAT_MSG_SAY = "Local",
    CHAT_MSG_YELL = "Local",
}

---@type table<string, YapperSystemMessageKind>
local SYSTEM_CHAT_EVENTS = {
    CHAT_MSG_SKILL = "skill",
    CHAT_MSG_EMOTE = "emote",
    CHAT_MSG_TEXT_EMOTE = "text_emote",
    CHAT_MSG_COMBAT_FACTION_CHANGE = "rep",
    CHAT_MSG_MONEY = "money",
}

---@type table<string, YapperCombatMessageKind>
local COMBAT_CHAT_EVENTS = {
    CHAT_MSG_COMBAT_XP_GAIN = "xp",
    CHAT_MSG_COMBAT_HONOR_GAIN = "honor",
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
}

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

---@type table<string, boolean>
local VOICE_EVENTS = {
    VOICE_CHAT_CHANNEL_JOINED = true,
    VOICE_CHAT_CHANNEL_ACTIVATED = true,
    VOICE_CHAT_CHANNEL_DEACTIVATED = true,
    VOICE_CHAT_CHANNEL_REMOVED = true,
    VOICE_CHAT_CHANNEL_MEMBER_ADDED = true,
    VOICE_CHAT_CHANNEL_MEMBER_REMOVED = true,
    VOICE_CHAT_CHANNEL_MEMBER_ACTIVE_STATE_CHANGED = true,
    VOICE_CHAT_CHANNEL_MEMBER_GUID_UPDATED = true,
    VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED = true,
    VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ALL_CHANGED = true,
    VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ME_CHANGED = true,
    VOICE_CHAT_CHANNEL_MEMBER_SILENCED_CHANGED = true,
    VOICE_CHAT_MUTED_CHANGED = true,
    VOICE_CHAT_DEAFENED_CHANGED = true,
    VOICE_CHAT_SILENCED_CHANGED = true,
    VOICE_CHAT_PENDING_CHANNEL_JOIN_STATE = true,
    VOICE_CHAT_LOGIN = true,
    VOICE_CHAT_LOGOUT = true,
    VOICE_CHAT_CONNECTION_SUCCESS = true,
}

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("PLAYER_LEVEL_UP")
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:RegisterEvent("GLOBAL_MOUSE_DOWN")
eventFrame:RegisterEvent("FRIENDLIST_UPDATE")
eventFrame:RegisterEvent("IGNORELIST_UPDATE")
eventFrame:RegisterEvent("GUILD_ROSTER_UPDATE")
pcall(eventFrame.RegisterEvent, eventFrame, "GUILD_MOTD")
pcall(eventFrame.RegisterEvent, eventFrame, "CHAT_MSG_GUILD_ACHIEVEMENT")
eventFrame:RegisterEvent("CHAT_MSG_SYSTEM")
eventFrame:RegisterEvent("BN_FRIEND_INFO_CHANGED")
eventFrame:RegisterEvent("BN_FRIEND_LIST_SIZE_CHANGED")
eventFrame:RegisterEvent("BN_FRIEND_ACCOUNT_ONLINE")
eventFrame:RegisterEvent("BN_FRIEND_ACCOUNT_OFFLINE")
eventFrame:RegisterEvent("BN_FRIEND_INVITE_ADDED")
eventFrame:RegisterEvent("BN_FRIEND_INVITE_LIST_INITIALIZED")
eventFrame:RegisterEvent("BN_FRIEND_INVITE_REMOVED")
eventFrame:RegisterEvent("BN_CUSTOM_MESSAGE_CHANGED")
eventFrame:RegisterEvent("BN_INFO_CHANGED")
eventFrame:RegisterEvent("GROUP_JOINED")
eventFrame:RegisterEvent("GROUP_LEFT")
eventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
eventFrame:RegisterEvent("PARTY_LEADER_CHANGED")
eventFrame:RegisterEvent("PARTY_LOOT_METHOD_CHANGED")
eventFrame:RegisterEvent("RAID_TARGET_UPDATE")
eventFrame:RegisterEvent("READY_CHECK")
eventFrame:RegisterEvent("READY_CHECK_CONFIRM")
eventFrame:RegisterEvent("READY_CHECK_FINISHED")
eventFrame:RegisterEvent("UNIT_CONNECTION")
pcall(eventFrame.RegisterEvent, eventFrame, "UNIT_FLAGS")
pcall(eventFrame.RegisterEvent, eventFrame, "PLAYER_ROLES_ASSIGNED")
eventFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
eventFrame:RegisterEvent("CHANNEL_UI_UPDATE")
eventFrame:RegisterEvent("CHAT_MSG_CHANNEL_NOTICE")
eventFrame:RegisterEvent("UPDATE_CHAT_WINDOWS")
eventFrame:RegisterEvent("UPDATE_FLOATING_CHAT_WINDOWS")
eventFrame:RegisterEvent("CVAR_UPDATE")
eventFrame:RegisterEvent("UPDATE_BINDINGS")
pcall(eventFrame.RegisterEvent, eventFrame, "LANGUAGE_LIST_CHANGED")
pcall(eventFrame.RegisterEvent, eventFrame, "ALTERNATIVE_DEFAULT_LANGUAGE_CHANGED")
pcall(eventFrame.RegisterEvent, eventFrame, "CAN_PLAYER_SPEAK_LANGUAGE_CHANGED")
eventFrame:RegisterEvent("CHAT_MSG_CHANNEL")
eventFrame:RegisterEvent("CHAT_MSG_WHISPER_INFORM")
eventFrame:RegisterEvent("CHAT_MSG_AFK")
eventFrame:RegisterEvent("CHAT_MSG_DND")
eventFrame:RegisterEvent("CHAT_MSG_BN_WHISPER")
eventFrame:RegisterEvent("CHAT_MSG_BN_WHISPER_INFORM")
eventFrame:RegisterEvent("CHAT_MSG_LOOT")
eventFrame:RegisterEvent("START_LOOT_ROLL")
eventFrame:RegisterEvent("LOOT_HISTORY_UPDATE_DROP")
eventFrame:RegisterEvent("LOOT_HISTORY_UPDATE_ENCOUNTER")
eventFrame:RegisterEvent("WHO_LIST_UPDATE")
for ev in pairs(SIMPLE_CHAT_EVENTS) do
    eventFrame:RegisterEvent(ev)
end
for ev in pairs(LOCAL_CHAT_EVENTS) do
    eventFrame:RegisterEvent(ev)
end
for ev in pairs(SYSTEM_CHAT_EVENTS) do
    eventFrame:RegisterEvent(ev)
end
for ev in pairs(COMBAT_CHAT_EVENTS) do
    eventFrame:RegisterEvent(ev)
end
for ev in pairs(BOSS_CHAT_EVENTS) do
    pcall(eventFrame.RegisterEvent, eventFrame, ev)
end
for ev in pairs(BG_SYSTEM_EVENTS) do
    pcall(eventFrame.RegisterEvent, eventFrame, ev)
end
for ev in pairs(NPC_CHAT_EVENTS) do
    pcall(eventFrame.RegisterEvent, eventFrame, ev)
end
---@type table<string, boolean>
local DAMAGE_METER_EVENTS = {
    DAMAGE_METER_COMBAT_SESSION_UPDATED = true,
    DAMAGE_METER_CURRENT_SESSION_UPDATED = true,
    DAMAGE_METER_RESET = true,
}

for ev in pairs(VOICE_EVENTS) do
    eventFrame:RegisterEvent(ev)
end
for ev in pairs(DAMAGE_METER_EVENTS) do
    pcall(eventFrame.RegisterEvent, eventFrame, ev)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        local loadedName = ...
        if loadedName ~= addonName then
            return
        end
        Store.Init()
        Store.SyncActiveParty()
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
    elseif event == "PLAYER_ENTERING_WORLD" then
        local isInitialLogin, isReloadingUi = ...
        if isInitialLogin and not isReloadingUi then
            Store.RecordSessionStart()
        end
        Store.SyncActiveParty()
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
        if ns.Actions and ns.Actions.ApplyBlizzardChatVisibility then
            ns.Actions.ApplyBlizzardChatVisibility()
            if C_Timer and C_Timer.After then
                C_Timer.After(0.5, function()
                    ns.Actions.ApplyBlizzardChatVisibility()
                end)
            end
        end
        scheduleUIRefresh()
    elseif event == "FRIENDLIST_UPDATE"
        or event == "IGNORELIST_UPDATE"
        or event == "BN_FRIEND_INFO_CHANGED"
        or event == "BN_FRIEND_LIST_SIZE_CHANGED"
        or event == "BN_FRIEND_ACCOUNT_ONLINE"
        or event == "BN_FRIEND_ACCOUNT_OFFLINE"
        or event == "BN_FRIEND_INVITE_ADDED"
        or event == "BN_FRIEND_INVITE_LIST_INITIALIZED"
        or event == "BN_FRIEND_INVITE_REMOVED"
        or event == "BN_CUSTOM_MESSAGE_CHANGED"
        or event == "BN_INFO_CHANGED"
    then
        if (event == "BN_FRIEND_ACCOUNT_ONLINE" or event == "BN_FRIEND_ACCOUNT_OFFLINE")
            and Store.GetFriendAlertsEnabled and Store.GetFriendAlertsEnabled()
            and Store.RecordSystemMessage
        then
            local friendId = ...
            if not Util.HasSecret(friendId) and type(friendId) == "number" and C_BattleNet and C_BattleNet.GetAccountInfoByID then
                local okInfo, info = pcall(C_BattleNet.GetAccountInfoByID, friendId)
                if okInfo and type(info) == "table" then
                    local rawName = (not Util.HasSecret(info.accountName) and type(info.accountName) == "string" and info.accountName ~= "" and not info.accountName:find("|K", 1, true))
                        and info.accountName
                        or ((not Util.HasSecret(info.battleTag) and type(info.battleTag) == "string" and info.battleTag ~= "") and (info.battleTag:match("^([^#]+)") or info.battleTag) or nil)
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
    elseif event == "GUILD_ROSTER_UPDATE" then
        scheduleGuildCacheRefresh()
    elseif event == "GUILD_MOTD" then
        local motdText = ...
        if not (hasanysecretvalues and hasanysecretvalues(motdText)) and type(motdText) == "string" then
            local trimmed = Util.Trim(motdText)
            if trimmed ~= "" and trimmed ~= lastGuildMotdText then
                lastGuildMotdText = trimmed
                if Store.RecordGuildNotice then
                    local recorded, threadId = Store.RecordGuildNotice("motd", trimmed)
                    handleRecordedMessage(recorded, threadId, true)
                end
            end
        end
        scheduleGuildCacheRefresh()
    elseif event == "CHAT_MSG_GUILD_ACHIEVEMENT" then
        local text, playerName, _, _, _, _, _, _, _, _, lineID, guid = ...
        if not (hasanysecretvalues and hasanysecretvalues(text, playerName, lineID, guid)) and type(text) == "string" and text ~= "" then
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
                handleRecordedMessage(recorded, threadId, true)
            end
        end
    elseif event == "PLAYER_LEVEL_UP" then
        local level, hpDelta, powerDelta, _, _, strDelta, agiDelta, staDelta, intDelta, spiDelta = ...
        if not (hasanysecretvalues and hasanysecretvalues(level, hpDelta, powerDelta, strDelta, agiDelta, staDelta, intDelta, spiDelta))
            and type(level) == "number"
        then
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
        end
    elseif event == "CHAT_MSG_SYSTEM" then
        local text, _, _, _, _, _, _, _, _, _, lineID = ...
        if not (hasanysecretvalues and hasanysecretvalues(text, lineID)) and type(text) == "string" and text ~= "" then
            local handled = false
            if ns.Actions and ns.Actions.HandleSystemOfflineMessage and ns.Actions.HandleSystemOfflineMessage(text) then
                handled = true
            end
            local inGroupRoll = Store.RecordPartyRollChat and Store.RecordPartyRollChat(text) or false
            if inGroupRoll then
                handled = true
            else
                -- Avoid duplicating PLAYER_LEVEL_UP banner
                local isLevelDup = text:find("have reached level", 1, true) ~= nil
                if not isLevelDup then
                    local recorded, threadId, isSelf = Store.RecordSystemMessage("system", text, "", nil, lineID)
                    if recorded then
                        handleRecordedMessage(recorded, threadId, isSelf)
                        handled = false -- already scheduled via handleRecordedMessage
                    end
                end
            end
            if handled then
                scheduleUIRefresh()
            end
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.OnCombatStarted then
            ns.UI.ChatWindow.OnCombatStarted()
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if ns.Actions and ns.Actions.RestoreDeferredWhoEvent then
            ns.Actions.RestoreDeferredWhoEvent()
        end
        schedulePartyStatsSnapshot()
        if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.OnCombatEnded then
            ns.UI.ChatWindow.OnCombatEnded()
        end
        if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.IsViewingPartyStats and ns.UI.ChatWindow.IsViewingPartyStats() then
            scheduleUIRefresh()
        end
    elseif event == "GLOBAL_MOUSE_DOWN" then
        if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.OnGlobalMouseDown then
            ns.UI.ChatWindow.OnGlobalMouseDown()
        end
    elseif event == "GROUP_JOINED" then
        local _, partyGUID = ...
        if hasanysecretvalues and hasanysecretvalues(partyGUID) then
            partyGUID = nil
        end
        local active, isNewParty = Store.SyncActiveParty(partyGUID)
        if isNewParty and ns.Actions and ns.Actions.ResetDamageMeter then
            ns.Actions.ResetDamageMeter()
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
        scheduleUIRefresh()
    elseif event == "GROUP_LEFT" then
        readyCheckGeneration = readyCheckGeneration + 1
        Store.ClearReadyCheck()
        Store.ArchiveActiveParty()
        if ns.Actions and ns.Actions.ResetPartyLootAlert then
            ns.Actions.ResetPartyLootAlert()
        end
        if ns.Actions and ns.Actions.ClearVoiceState then
            ns.Actions.ClearVoiceState()
        end
        scheduleUIRefresh()
    elseif event == "PARTY_LOOT_METHOD_CHANGED" then
        Store.SyncActiveParty()
        if ns.Actions and ns.Actions.CheckPartyLootAlert then
            ns.Actions.CheckPartyLootAlert(true)
        end
        scheduleUIRefresh()
    elseif event == "GROUP_ROSTER_UPDATE"
        or event == "PARTY_LEADER_CHANGED"
        or event == "RAID_TARGET_UPDATE"
        or event == "UNIT_CONNECTION"
        or event == "ZONE_CHANGED_NEW_AREA"
    then
        schedulePartySync()
    elseif event == "READY_CHECK" then
        readyCheckGeneration = readyCheckGeneration + 1
        local initiator = ...
        Store.StartReadyCheck()
        if not (hasanysecretvalues and hasanysecretvalues(initiator)) and type(initiator) == "string" and initiator ~= "" then
            Store.SetMemberReadyState(initiator, true)
        end
        scheduleUIRefresh()
    elseif event == "READY_CHECK_CONFIRM" then
        local unitTarget, isReady = ...
        if not (hasanysecretvalues and hasanysecretvalues(unitTarget, isReady)) and type(unitTarget) == "string" then
            Store.SetMemberReadyState(unitTarget, isReady and true or false)
        end
        scheduleUIRefresh()
    elseif event == "READY_CHECK_FINISHED" then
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
    elseif event == "CHAT_MSG_LOOT" then
        local text, _, _, _, _, _, _, _, _, _, lineID = ...
        if not (hasanysecretvalues and hasanysecretvalues(text, lineID)) and type(text) == "string" then
            local updated = false
            if Store.RecordPartyLootChat(text) then
                updated = true
            end
            local recorded, threadId, isSelf = Store.RecordSystemMessage("loot", text, "", nil, lineID)
            if recorded then
                handleRecordedMessage(recorded, threadId, isSelf)
            elseif updated then
                scheduleUIRefresh()
            end
        end
    elseif event == "START_LOOT_ROLL" then
        local rollID = ...
        if not (hasanysecretvalues and hasanysecretvalues(rollID)) and type(rollID) == "number" then
            if Store.RecordPartyLootRollStart(rollID) then
                scheduleUIRefresh()
            end
        end
    elseif event == "LOOT_HISTORY_UPDATE_DROP" then
        local encounterID, lootListKey = ...
        if not (hasanysecretvalues and hasanysecretvalues(encounterID, lootListKey))
            and type(encounterID) == "number"
            and type(lootListKey) == "number"
        then
            if Store.SyncEncounterLootDrop(encounterID, lootListKey) then
                scheduleUIRefresh()
            end
        end
    elseif event == "LOOT_HISTORY_UPDATE_ENCOUNTER" then
        local encounterID = ...
        if not (hasanysecretvalues and hasanysecretvalues(encounterID))
            and type(encounterID) == "number"
            and C_LootHistory
            and C_LootHistory.GetSortedDropsForEncounter
        then
            local ok, drops = pcall(C_LootHistory.GetSortedDropsForEncounter, encounterID)
            if ok and type(drops) == "table" then
                local anyUpdated = false
                for i = 1, #drops do
                    local d = drops[i]
                    local listKey = type(d) == "table" and (rawget(d, "lootListKey") or rawget(d, "lootListID")) or nil
                    if type(listKey) == "number" then
                        if Store.SyncEncounterLootDrop(encounterID, listKey) then
                            anyUpdated = true
                        end
                    end
                end
                if anyUpdated then
                    scheduleUIRefresh()
                end
            end
        end
    elseif event == "CHANNEL_UI_UPDATE"
        or event == "CHAT_MSG_CHANNEL_NOTICE"
        or event == "UPDATE_CHAT_WINDOWS"
        or event == "UPDATE_FLOATING_CHAT_WINDOWS"
    then
        if ns.Actions and ns.Actions.ApplyBlizzardChatVisibility then
            ns.Actions.ApplyBlizzardChatVisibility()
        end
        scheduleUIRefresh()
    elseif event == "LANGUAGE_LIST_CHANGED"
        or event == "ALTERNATIVE_DEFAULT_LANGUAGE_CHANGED"
        or event == "CAN_PLAYER_SPEAK_LANGUAGE_CHANGED"
    then
        scheduleUIRefresh()
    elseif event == "UPDATE_BINDINGS" then
        if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.SyncEnterBinding then
            ns.UI.ChatWindow.SyncEnterBinding()
        end
    elseif event == "CVAR_UPDATE" then
        local cvarName = ...
        if type(cvarName) == "string" then
            local norm = cvarName:lower():gsub("_", "")
            if norm == "showtimestamps" or norm == "damagemeterenabled" then
                scheduleUIRefresh()
            end
        end
    elseif event == "PLAYER_ROLES_ASSIGNED" then
        schedulePartySync()
    elseif event == "UNIT_FLAGS" then
        local unit = ...
        if not (hasanysecretvalues and hasanysecretvalues(unit))
            and type(unit) == "string"
            and (unit == "player" or unit:sub(1, 5) == "party" or unit:sub(1, 4) == "raid")
        then
            if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.IsViewingPartyRoster and ns.UI.ChatWindow.IsViewingPartyRoster() then
                schedulePartySync()
            end
        end
    elseif DAMAGE_METER_EVENTS[event] then
        if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.IsViewingPartyStats and ns.UI.ChatWindow.IsViewingPartyStats() then
            scheduleUIRefresh()
        end
    elseif event == "CHAT_MSG_CHANNEL" then
        local text, playerName, _, channelName, _, _, _, _, channelBaseName, _, lineID, guid = ...

        -- 12.0 / Midnight secret-value safety guard
        if hasanysecretvalues and hasanysecretvalues(text, playerName, channelName, channelBaseName, lineID, guid) then
            return
        end

        local hasBase = type(channelBaseName) == "string" and Util.Trim(channelBaseName) ~= ""
        local hasFull = type(channelName) == "string" and Util.Trim(channelName) ~= ""
        if not hasBase and not hasFull then
            return
        end

        local recorded, threadId, _, isSelf = Store.RecordMessage(text, playerName, channelBaseName, channelName, guid, lineID)
        handleRecordedMessage(recorded, threadId, isSelf, text)
    elseif LOCAL_CHAT_EVENTS[event] then
        local text, playerName, languageName, _, _, _, _, _, _, languageID, lineID, guid = ...
        recordLocalChat(LOCAL_CHAT_EVENTS[event], text, playerName, languageName, languageID, lineID, guid)
    elseif SYSTEM_CHAT_EVENTS[event] then
        local text, playerName, _, _, _, _, _, _, _, _, lineID, guid = ...
        if hasanysecretvalues and hasanysecretvalues(text, playerName, lineID, guid) then
            return
        end
        local recorded, threadId, isSelf = Store.RecordSystemMessage(SYSTEM_CHAT_EVENTS[event], text, playerName, guid, lineID)
        handleRecordedMessage(recorded, threadId, isSelf)
    elseif COMBAT_CHAT_EVENTS[event] then
        local text, _, _, _, _, _, _, _, _, _, lineID = ...
        if hasanysecretvalues and hasanysecretvalues(text, lineID) then
            return
        end
        local recorded, threadId, isSelf = Store.RecordCombatMessage(COMBAT_CHAT_EVENTS[event], text, lineID)
        handleRecordedMessage(recorded, threadId, isSelf)
    elseif BOSS_CHAT_EVENTS[event] then
        local text, senderName, _, _, _, _, _, _, _, _, lineID, guid = ...
        if hasanysecretvalues and hasanysecretvalues(text, senderName, lineID, guid) then
            return
        end
        if type(text) == "string" and text ~= "" and not Store.IsDuplicateLineID(lineID) then
            local formatted = formatNpcOrBossText(text, senderName, BOSS_CHAT_EVENTS[event])
            if Store.GetActiveParty and Store.GetActiveParty() and Store.RecordPartySystemMessage then
                local threadId = Store.RecordPartySystemMessage("|cffffaa33" .. formatted .. "|r", "BossEmote")
                handleRecordedMessage(threadId ~= nil, threadId, true)
            else
                local recorded, threadId, isSelf = Store.RecordSystemMessage("boss", formatted, "", nil, nil)
                handleRecordedMessage(recorded, threadId, isSelf)
            end
        end
    elseif BG_SYSTEM_EVENTS[event] then
        local text, _, _, _, _, _, _, _, _, _, lineID = ...
        if hasanysecretvalues and hasanysecretvalues(text, lineID) then
            return
        end
        if type(text) == "string" and text ~= "" and not Store.IsDuplicateLineID(lineID) then
            local hex = BG_SYSTEM_EVENTS[event]
            local colored = "|cff" .. hex .. text .. "|r"
            if Store.GetActiveParty and Store.GetActiveParty() and Store.RecordPartySystemMessage then
                local threadId = Store.RecordPartySystemMessage(colored, "BGAlert")
                handleRecordedMessage(threadId ~= nil, threadId, true)
            else
                local recorded, threadId, isSelf = Store.RecordSystemMessage("bg", colored, "", nil, nil)
                handleRecordedMessage(recorded, threadId, isSelf)
            end
        end
    elseif NPC_CHAT_EVENTS[event] then
        if not (Store.GetCaptureNpcChat and Store.GetCaptureNpcChat()) then
            return
        end
        local text, senderName, _, _, _, _, _, _, _, _, lineID, guid = ...
        if hasanysecretvalues and hasanysecretvalues(text, senderName, lineID, guid) then
            return
        end
        if type(text) == "string" and text ~= "" then
            local formatted = formatNpcOrBossText(text, senderName, NPC_CHAT_EVENTS[event])
            local recorded, threadId, isSelf = Store.RecordSystemMessage("npc", formatted, "", nil, lineID)
            handleRecordedMessage(recorded, threadId, isSelf)
        end
    elseif SIMPLE_CHAT_EVENTS[event] then
        local text, playerName, _, _, _, _, _, _, _, _, lineID, guid = ...
        if hasanysecretvalues and hasanysecretvalues(text, playerName, lineID, guid) then
            return
        end
        local chan = SIMPLE_CHAT_EVENTS[event]
        local recorded, threadId, _, isSelf = Store.RecordMessage(text, playerName, chan, chan, guid, lineID, nil, GROUP_CHAT_SUBTYPES[event])
        handleRecordedMessage(recorded, threadId, isSelf, text)
    elseif event == "CHAT_MSG_WHISPER_INFORM" then
        local text, targetName, _, _, _, _, _, _, _, _, lineID = ...
        local selfFullName, myGuid = Util.GetSelfIdentity()

        if hasanysecretvalues and hasanysecretvalues(text, targetName, lineID) then
            return
        end
        if type(text) ~= "string" then
            return
        end

        -- Prefer existing stored full name (preserving WoW: Forever surnames) if already recorded by GUID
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
            -- Avoid double-counting if whispering yourself (CHAT_MSG_WHISPER also fires)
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
        handleRecordedMessage(recorded, threadId, isSelf)
    elseif event == "CHAT_MSG_AFK" or event == "CHAT_MSG_DND" then
        local text, playerName, _, _, _, _, _, _, _, _, lineID, guid = ...
        if hasanysecretvalues and hasanysecretvalues(text, playerName, lineID, guid) then
            return
        end
        local kind = (event == "CHAT_MSG_AFK") and "AFK" or "DND"
        local recorded, threadId = Store.RecordDMStatusReply(kind, playerName, text, guid, lineID)
        handleRecordedMessage(recorded, threadId, true)
    elseif event == "CHAT_MSG_BN_WHISPER" or event == "CHAT_MSG_BN_WHISPER_INFORM" then
        local text, playerName, _, _, _, _, _, _, _, _, lineID, _, bnSenderID = ...
        if hasanysecretvalues and hasanysecretvalues(text, playerName, lineID, bnSenderID) then
            return
        end
        if type(text) ~= "string" or type(bnSenderID) ~= "number" or bnSenderID <= 0 then
            return
        end
        local bnetKey, displayName, battleTag = ns.Actions.ResolveBNetSender(bnSenderID, playerName)
        local isOutgoing = (event == "CHAT_MSG_BN_WHISPER_INFORM")
        local recorded, threadId, isSelf = Store.RecordBNetMessage(bnetKey, displayName, battleTag, bnSenderID, text, isOutgoing, lineID)
        handleRecordedMessage(recorded, threadId, isSelf)
    elseif VOICE_EVENTS[event] then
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
    elseif event == "WHO_LIST_UPDATE" then
        if ns.Actions and ns.Actions.OnWhoListUpdate then
            ns.Actions.OnWhoListUpdate()
        end
    end
end)
