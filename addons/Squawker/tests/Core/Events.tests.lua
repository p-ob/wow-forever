---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Core/Events", {
        {
            name = "ADDON_LOADED initializes Store/UI only for Squawker and PLAYER_ENTERING_WORLD records session start only on login",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                local calls = { uiInit = 0, chatInit = 0, syncEnter = 0 }
                ns.UI = {
                    Init = function() calls.uiInit = calls.uiInit + 1 end,
                    ChatWindow = {
                        Init = function() calls.chatInit = calls.chatInit + 1 end,
                        SyncEnterBinding = function() calls.syncEnter = calls.syncEnter + 1 end,
                    },
                }
                Mock.LoadModule("addons/Squawker/src/Core/Events.lua", "Squawker", ns)

                -- Unrelated addon ignored
                Mock.FireEvent("ADDON_LOADED", "SomeOtherAddon")
                T.assertEqual(calls.uiInit, 0, "unrelated ADDON_LOADED ignored")

                -- Squawker ADDON_LOADED initializes store and UI
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                T.assertEqual(calls.uiInit, 1, "UI.Init called")
                T.assertEqual(calls.chatInit, 1, "ChatWindow.Init called")
                T.assertTrue(ns.Store.GetDB() ~= nil, "Store initialized")

                -- Reloading UI does NOT record a new session start
                local beforeStarts = #ns.Store.GetSessionStarts()
                Mock.FireEvent("PLAYER_ENTERING_WORLD", false, true)
                T.assertEqual(#ns.Store.GetSessionStarts(), beforeStarts, "reload does not add session start")
                T.assertEqual(calls.syncEnter, 1, "SyncEnterBinding called on PEW")

                -- Initial login DOES record a new session start
                Mock.SetState({ now = Mock.GetState().now + 120 })
                Mock.FireEvent("PLAYER_ENTERING_WORLD", true, false)
                T.assertEqual(#ns.Store.GetSessionStarts(), beforeStarts + 1, "initial login records session start")
            end,
        },
        {
            name = "Chat events record messages, drop secret values safely, and deduplicate self-whispers",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                local newMsgEvents = {}
                ns.UI = {
                    ChatWindow = {
                        OnNewMessage = function(tid, isSelf)
                            table.insert(newMsgEvents, { tid = tid, isSelf = isSelf })
                        end,
                        Refresh = function() end,
                    },
                }
                Mock.LoadModule("addons/Squawker/src/Core/Events.lua", "Squawker", ns)
                Mock.FireEvent("ADDON_LOADED", "Squawker")

                -- Normal channel message
                Mock.FireEvent("CHAT_MSG_CHANNEL", "LFM UBRS", "Borin Ironbrook-Camelot", "", "5. LookingForGroup 52", "", "", 0, 5, "LookingForGroup 52", 0, 101, "Player-1001-0000BBBB")
                local lfgId = ns.Store.GetChannelId("LFG")
                T.assertEqual(#ns.Store.GetFeed("all", lfgId), 1, "channel message recorded")
                T.assertEqual(#newMsgEvents, 1, "ChatWindow notified")

                -- Secret value guard drops message without error
                _G.hasanysecretvalues = function(...)
                    for i = 1, select("#", ...) do
                        if select(i, ...) == "__SECRET__" then
                            return true
                        end
                    end
                    return false
                end
                Mock.FireEvent("CHAT_MSG_CHANNEL", "__SECRET__", "Borin Ironbrook-Camelot", "", "1. General", "", "", 0, 1, "General", 0, 102, "Player-1001-0000BBBB")
                T.assertNil(ns.Store.GetChannelId("General"), "secret channel message skipped")
                _G.hasanysecretvalues = function() return false end

                -- Outgoing whisper recorded as outgoing DM and skips self-whisper
                Mock.FireEvent("CHAT_MSG_WHISPER_INFORM", "omw!", "Borin Ironbrook-Camelot", "", "", "", "", 0, 0, "", 0, 103)
                local conv = ns.Store.GetDMConversation("Borin Ironbrook-Camelot")
                T.assertEqual(#conv, 1, "outgoing whisper recorded")
                T.assertTrue(conv[1].isOutgoing, "whisper marked outgoing")
                T.assertEqual(conv[1].m, "omw!", "DM conversation strips [To ...] prefix")

                -- Self-whisper via WHISPER_INFORM is skipped to avoid double-counting
                Mock.FireEvent("CHAT_MSG_WHISPER_INFORM", "note to self", "Aria Thornfield-Camelot", "", "", "", "", 0, 0, "", 0, 104)
                T.assertEqual(#ns.Store.GetDMThreads(), 1, "self-whisper did not create a DM thread")

                -- Skill level ups and emotes route into channel:System and guard secrets
                Mock.FireEvent("CHAT_MSG_SKILL", "Your skill in Herbalism has increased to 50.", "", "", "", "", "", 0, 0, "", 0, 105, "")
                Mock.FireEvent("CHAT_MSG_EMOTE", "cheers loudly.", "Borin Ironbrook-Camelot", "", "", "", "", 0, 0, "", 0, 106, "Player-1001-0000BBBB")
                Mock.FireEvent("CHAT_MSG_TEXT_EMOTE", "Borin Ironbrook waves at you.", "Borin Ironbrook-Camelot", "", "", "", "", 0, 0, "", 0, 107, "Player-1001-0000BBBB")

                _G.hasanysecretvalues = function(...)
                    for i = 1, select("#", ...) do
                        if select(i, ...) == "__SECRET__" then
                            return true
                        end
                    end
                    return false
                end
                Mock.FireEvent("CHAT_MSG_EMOTE", "__SECRET__", "Borin Ironbrook-Camelot", "", "", "", "", 0, 0, "", 0, 108, "Player-1001-0000BBBB")
                _G.hasanysecretvalues = function() return false end

                local sysMsgs = ns.Store.GetSystemMessages()
                T.assertEqual(#sysMsgs, 3, "skill, emote, and text_emote recorded while secret dropped")
                T.assertEqual(sysMsgs[1].kind, "skill", "CHAT_MSG_SKILL -> skill")
                T.assertEqual(sysMsgs[2].kind, "emote", "CHAT_MSG_EMOTE -> emote")
                T.assertEqual(sysMsgs[3].kind, "text_emote", "CHAT_MSG_TEXT_EMOTE -> text_emote")
                T.assertEqual(newMsgEvents[#newMsgEvents].tid, "channel:System", "ChatWindow notified for channel:System")
            end,
        },
        {
            name = "Battle.net whisper, group lifecycle, ready check, and loot events route cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                local partyJoinedCalled = 0
                ns.UI = {
                    ChatWindow = {
                        OnPartyJoined = function() partyJoinedCalled = partyJoinedCalled + 1 end,
                        OnNewMessage = function() end,
                        Refresh = function() end,
                    },
                }
                _G.BNGetNumFriends = function() return 1 end
                _G.C_BattleNet = {
                    GetFriendAccountInfo = function()
                        return {
                            bnetAccountID = 42,
                            battleTag = "Alex#1234",
                            accountName = "Alex",
                            gameAccountInfo = { isOnline = true },
                        }
                    end,
                }
                Mock.LoadModule("addons/Squawker/src/Core/Events.lua", "Squawker", ns)
                Mock.FireEvent("ADDON_LOADED", "Squawker")

                -- Incoming & outgoing BNet whispers
                Mock.FireEvent("CHAT_MSG_BN_WHISPER", "hey!", "|Kq1|k", "", "", "", "", 0, 0, "", 0, 201, nil, 42)
                Mock.FireEvent("CHAT_MSG_BN_WHISPER_INFORM", "yo!", "|Kq1|k", "", "", "", "", 0, 0, "", 0, 202, nil, 42)
                T.assertEqual(#ns.Store.GetBNetConversation("alex#1234"), 2, "BNet incoming and outgoing recorded")

                -- Group join -> ready check -> loot -> leave
                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                Mock.SetUnit("party1", { name = "Borin", class = "HUNTER", guid = "Player-1001-0000BBBB" })
                Mock.FireEvent("GROUP_JOINED", 1, "Party-EVT-1")
                T.assertEqual(partyJoinedCalled, 1, "OnPartyJoined notified")
                T.assertTrue(ns.Store.GetActiveParty() ~= nil, "active party synced")

                Mock.FireEvent("READY_CHECK", "Aria")
                T.assertTrue(ns.Store.IsReadyCheckActive(), "ready check started")
                Mock.FireEvent("READY_CHECK_CONFIRM", "party1", true)
                T.assertEqual(ns.Store.GetMemberReadyState("Borin-Camelot"), "ready", "party1 confirmed ready")

                local blueItem = "|cff0070dd|Hitem:5194::::::::20:::::::|h[Taskmaster Axe]|h|r"
                Mock.FireEvent("CHAT_MSG_LOOT", "You won: " .. blueItem)
                T.assertEqual(#ns.Store.GetPartyLoot(ns.Store.GetActiveParty().id, 2), 1, "loot recorded from CHAT_MSG_LOOT")

                Mock.SetState({ inGroup = false })
                Mock.FireEvent("GROUP_LEFT")
                T.assertFalse(ns.Store.IsReadyCheckActive(), "ready check cleared on GROUP_LEFT")
                T.assertNil(ns.Store.GetActiveParty(), "active party cleared on GROUP_LEFT")

                -- Incoming CHAT_MSG_RAID_WARNING records RaidWarning subtype on live raid thread
                Mock.SetState({ inGroup = true, inRaid = true, zoneName = "Molten Core" })
                Mock.FireEvent("GROUP_JOINED", 1, "Raid-EVT-1")
                Mock.FireEvent("CHAT_MSG_RAID_WARNING", "Watch the tail!", "Borin-Camelot", "", "", "", "", 0, 0, "", 0, 203, "Player-1001-0000BBBB")
                local raidThread = ns.Store.GetActiveParty()
                T.assertTrue(raidThread ~= nil and #raidThread.messages == 1, "raid warning appended to active raid thread")
                T.assertEqual(raidThread.messages[1].chatType, "RaidWarning", "CHAT_MSG_RAID_WARNING preserves RaidWarning subtype")

                -- /roll results in CHAT_MSG_SYSTEM append as Roll lines in active group chat
                Mock.FireEvent("CHAT_MSG_SYSTEM", "Borin rolls 94 (1-100)")
                T.assertEqual(#raidThread.messages, 2, "roll recorded in active raid thread")
                T.assertEqual(raidThread.messages[2].chatType, "Roll", "roll message uses Roll subtype")
                T.assertTrue(raidThread.messages[2].m:find("94", 1, true) ~= nil, "roll value preserved")
            end,
        },
        {
            name = "PLAYER_LEVEL_UP, reputation, solo /roll, and Combat rewards route to System and Combat channels",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.UI = {
                    ChatWindow = {
                        OnNewMessage = function() end,
                        Refresh = function() end,
                    },
                }
                Mock.LoadModule("addons/Squawker/src/Core/Events.lua", "Squawker", ns)
                Mock.FireEvent("ADDON_LOADED", "Squawker")

                -- Level up + solo /roll -> System
                Mock.FireEvent("PLAYER_LEVEL_UP", 42, 120, 90, 1, 0, 2, 1, 3, 2, 1)
                Mock.FireEvent("CHAT_MSG_SYSTEM", "Congratulations, you have reached level 42!", "", "", "", "", "", 0, 0, "", 0, 801)
                Mock.FireEvent("CHAT_MSG_SYSTEM", "Aria rolls 77 (1-100)", "", "", "", "", "", 0, 0, "", 0, 803)

                local sysMsgs = ns.Store.GetSystemMessages()
                T.assertEqual(#sysMsgs, 2, "level up (deduped) and solo roll recorded in System")
                T.assertEqual(sysMsgs[1].kind, "level", "first entry is level up")
                T.assertTrue(sysMsgs[1].m:find("level 42", 1, true) ~= nil and sysMsgs[1].m:find("+120 HP", 1, true) ~= nil, "level up includes stats")
                T.assertEqual(sysMsgs[2].kind, "system", "solo roll goes to System")

                -- XP, rep, money, and loot -> Rewards (Combat)
                Mock.FireEvent("CHAT_MSG_COMBAT_XP_GAIN", "Defias Pillager dies, you gain 320 experience.", "", "", "", "", "", 0, 0, "", 0, 804)
                Mock.FireEvent("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Stormwind increased by 250.", "", "", "", "", "", 0, 0, "", 0, 802)
                Mock.FireEvent("CHAT_MSG_MONEY", "You loot 4 Silver, 12 Copper", "", "", "", "", "", 0, 0, "", 0, 805)
                Mock.FireEvent("CHAT_MSG_LOOT", "You receive loot: [Linen Cloth].", "", "", "", "", "", 0, 0, "", 0, 806)

                local combatMsgs = ns.Store.GetCombatMessages()
                T.assertEqual(#combatMsgs, 4, "XP, rep, money, and loot recorded in Rewards (Combat)")
                T.assertEqual(combatMsgs[1].kind, "xp", "XP kind")
                T.assertEqual(combatMsgs[2].kind, "rep", "reputation kind")
                T.assertEqual(combatMsgs[3].kind, "money", "money kind")
                T.assertEqual(combatMsgs[4].kind, "loot", "loot kind")
            end,
        },
        {
            name = "Coalesces roster/guild bursts, avoids double refresh via MainWindow, and gates voice speaking redraws",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()

                local timers = {}
                _G.C_Timer = {
                    After = function(_, fn)
                        table.insert(timers, fn)
                    end,
                }
                local function flushTimers()
                    while #timers > 0 do
                        local batch = timers
                        timers = {}
                        for i = 1, #batch do
                            batch[i]()
                        end
                    end
                end

                local calls = {
                    mainRefresh = 0,
                    lastFullChat = nil,
                    chatRefresh = 0,
                    partySync = 0,
                    guildRefresh = 0,
                    voiceEvents = 0,
                }
                local viewingRoster = false

                local origSyncParty = ns.Store.SyncActiveParty
                ns.Store.SyncActiveParty = function(...)
                    calls.partySync = calls.partySync + 1
                    return origSyncParty(...)
                end
                ns.Actions.RefreshGuildCache = function()
                    calls.guildRefresh = calls.guildRefresh + 1
                end
                ns.Actions.OnVoiceEvent = function()
                    calls.voiceEvents = calls.voiceEvents + 1
                end
                ns.UI = {
                    MainWindow = {
                        Refresh = function(opts)
                            calls.mainRefresh = calls.mainRefresh + 1
                            calls.lastFullChat = opts and opts.fullChat
                        end,
                    },
                    ChatWindow = {
                        OnNewMessage = function() end,
                        Refresh = function() calls.chatRefresh = calls.chatRefresh + 1 end,
                        RefreshPending = function() calls.chatRefresh = calls.chatRefresh + 1 end,
                        IsViewingPartyRoster = function() return viewingRoster end,
                    },
                }

                Mock.LoadModule("addons/Squawker/src/Core/Events.lua", "Squawker", ns)
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                calls.partySync = 0
                calls.guildRefresh = 0

                -- Incoming chat message routes once through MainWindow.Refresh({ fullChat = false })
                Mock.FireEvent("CHAT_MSG_CHANNEL", "hello", "Borin Ironbrook-Camelot", "", "1. General", "", "", 0, 1, "General", 0, 901, "Player-1001-0000BBBB")
                flushTimers()
                T.assertEqual(calls.mainRefresh, 1, "MainWindow.Refresh called once")
                T.assertEqual(calls.chatRefresh, 0, "ChatWindow not refreshed a second time directly")
                T.assertFalse(calls.lastFullChat, "chat-only refresh passes fullChat = false")

                -- Burst of GROUP_ROSTER_UPDATE / RAID_TARGET_UPDATE coalesces into a single SyncActiveParty
                Mock.FireEvent("GROUP_ROSTER_UPDATE")
                Mock.FireEvent("RAID_TARGET_UPDATE")
                Mock.FireEvent("GROUP_ROSTER_UPDATE")
                T.assertEqual(calls.partySync, 0, "party sync deferred during burst")
                flushTimers()
                T.assertEqual(calls.partySync, 1, "burst coalesced into one SyncActiveParty")

                -- Burst of GUILD_ROSTER_UPDATE coalesces into a single RefreshGuildCache
                Mock.FireEvent("GUILD_ROSTER_UPDATE")
                Mock.FireEvent("GUILD_ROSTER_UPDATE")
                T.assertEqual(calls.guildRefresh, 0, "guild refresh deferred during burst")
                flushTimers()
                T.assertEqual(calls.guildRefresh, 1, "burst coalesced into one RefreshGuildCache")

                -- Voice speaking state skips UI refresh unless viewing Party Roster
                local refreshBefore = calls.mainRefresh
                Mock.FireEvent("VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED", 1, 1, true)
                flushTimers()
                T.assertEqual(calls.voiceEvents, 1, "voice cache still updated")
                T.assertEqual(calls.mainRefresh, refreshBefore, "no UI refresh when not viewing Party Roster")

                viewingRoster = true
                Mock.FireEvent("VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED", 1, 1, false)
                flushTimers()
                T.assertEqual(calls.mainRefresh, refreshBefore + 1, "UI refreshes when viewing Party Roster")
            end,
        },
        {
            name = "CHAT_MSG_AFK and CHAT_MSG_DND record DM status replies and drop secret values",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                Mock.LoadModule("addons/Squawker/src/Core/Events.lua", "Squawker", ns)
                Mock.FireEvent("ADDON_LOADED", "Squawker")

                Mock.FireEvent("CHAT_MSG_AFK", "brb 5m", "Borin-Camelot", "", "", "", "", 0, 0, "", 0, 951, "Player-1001-0000BBBB")
                Mock.FireEvent("CHAT_MSG_DND", "in raid", "Borin-Camelot", "", "", "", "", 0, 0, "", 0, 952, "Player-1001-0000BBBB")

                -- Secret value dropped safely
                _G.hasanysecretvalues = function(a) return a == "SECRET" end
                Mock.FireEvent("CHAT_MSG_AFK", "SECRET", "Borin-Camelot", "", "", "", "", 0, 0, "", 0, 953, "Player-1001-0000BBBB")
                _G.hasanysecretvalues = nil

                local dm = ns.Store.GetDMConversation("Borin-Camelot")
                T.assertEqual(#dm, 2, "non-secret AFK and DND replies recorded")
                T.assertEqual(dm[1].statusKind, "AFK", "AFK statusKind")
                T.assertEqual(dm[1].m, "brb 5m", "AFK text")
                T.assertEqual(dm[2].statusKind, "DND", "DND statusKind")
                T.assertEqual(dm[2].m, "in raid", "DND text")
            end,
        },
        {
            name = "Raid boss emotes, BG system alerts, and configurable NPC dialogue route cleanly and drop secrets",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                Mock.LoadModule("addons/Squawker/src/Core/Events.lua", "Squawker", ns)
                Mock.FireEvent("ADDON_LOADED", "Squawker")

                -- Solo boss emote -> #System with %s substitution
                Mock.FireEvent("CHAT_MSG_RAID_BOSS_EMOTE", "%s takes a deep breath...", "Onyxia", "", "", "", "", 0, 0, "", 0, 961, nil)
                local sys = ns.Store.GetSystemMessages()
                T.assertEqual(#sys, 1, "solo boss emote goes to #System")
                T.assertEqual(sys[1].kind, "boss", "boss kind")
                T.assertEqual(sys[1].m, "Onyxia takes a deep breath...", "%s substituted with boss name")

                -- NPC dialogue ignored by default, captured when enabled
                Mock.FireEvent("CHAT_MSG_MONSTER_SAY", "Watch yer back!", "Guard Thomas", "", "", "", "", 0, 0, "", 0, 962, nil)
                T.assertEqual(#ns.Store.GetSystemMessages(), 1, "NPC chat ignored when disabled")

                ns.Store.SetCaptureNpcChat(true)
                Mock.FireEvent("CHAT_MSG_MONSTER_SAY", "Watch yer back!", "Guard Thomas", "", "", "", "", 0, 0, "", 0, 963, nil)
                sys = ns.Store.GetSystemMessages()
                T.assertEqual(#sys, 2, "NPC chat captured when enabled")
                T.assertEqual(sys[2].kind, "npc", "npc kind")
                T.assertEqual(sys[2].m, "Guard Thomas says: Watch yer back!", "NPC say formatted")

                -- Active group: boss emote and BG alert route into active party thread
                Mock.SetState({ inGroup = true, numGroupMembers = 2 })
                ns.Store.SyncActiveParty("party-bg-1", true)
                Mock.FireEvent("CHAT_MSG_RAID_BOSS_EMOTE", "%s enrages!", "Ragnaros", "", "", "", "", 0, 0, "", 0, 964, nil)
                Mock.FireEvent("CHAT_MSG_BG_SYSTEM_ALLIANCE", "The Alliance flag was picked up!", "", "", "", "", "", 0, 0, "", 0, 965, nil)

                -- Secret boss emote dropped safely
                _G.hasanysecretvalues = function(a) return a == "SECRET" end
                Mock.FireEvent("CHAT_MSG_RAID_BOSS_EMOTE", "SECRET", "Boss", "", "", "", "", 0, 0, "", 0, 966, nil)
                _G.hasanysecretvalues = nil

                local active = ns.Store.GetActiveParty()
                T.assertEqual(#active.messages, 2, "boss emote and BG alert routed to active group")
                T.assertEqual(active.messages[1].chatType, "BossEmote", "BossEmote chatType")
                T.assertTrue(active.messages[1].m:find("Ragnaros enrages!", 1, true) ~= nil, "boss text preserved")
                T.assertEqual(active.messages[2].chatType, "BGAlert", "BGAlert chatType")
                T.assertTrue(active.messages[2].m:find("Alliance flag", 1, true) ~= nil, "BG text preserved")
            end,
        },
        {
            name = "CHAT_MSG_SAY and CHAT_MSG_YELL tag non-default languages and mark unknown ones",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                Mock.LoadModule("addons/Squawker/src/Core/Events.lua", "Squawker", ns)
                Mock.FireEvent("ADDON_LOADED", "Squawker")

                _G.GetDefaultLanguage = function() return "Common", 7 end
                _G.GetNumLanguages = function() return 2 end
                _G.GetLanguageByIndex = function(i)
                    if i == 1 then return "Common", 7 end
                    if i == 2 then return "Darnassian", 2 end
                end
                _G.C_ChatInfo = {
                    CanPlayerSpeakLanguage = function(id) return id == 7 or id == 2 end,
                }

                -- Default Common -> untagged
                Mock.FireEvent("CHAT_MSG_SAY", "Hello!", "Borin-Camelot", "Common", "", "", "", 0, 0, "", 7, 971, "Player-1001-0000BBBB")
                -- Understood Darnassian -> tagged, langUnknown nil
                Mock.FireEvent("CHAT_MSG_SAY", "Ishnu-alah!", "Elara-Camelot", "Darnassian", "", "", "", 0, 0, "", 2, 972, "Player-1001-0000EEEE")
                -- Unknown Orcish -> tagged, langUnknown true
                Mock.FireEvent("CHAT_MSG_YELL", "Kek!", "Grom-Camelot", "Orcish", "", "", "", 0, 0, "", 1, 973, "Player-1001-0000GGGG")

                local localId = ns.Store.GetChannelId("Local")
                local feed = ns.Store.GetFeed("all", localId)
                T.assertEqual(#feed, 3, "3 local messages recorded")
                T.assertNil(feed[1].msg.lang, "default Common left untagged")
                T.assertNil(feed[1].msg.sub, "SAY leaves subtype nil")
                T.assertEqual(feed[2].msg.lang, "Darnassian", "non-default Darnassian tagged")
                T.assertNil(feed[2].msg.langUnknown, "understood language not marked unknown")
                T.assertEqual(feed[3].msg.lang, "Orcish", "unknown Orcish tagged")
                T.assertTrue(feed[3].msg.langUnknown, "unknown language marked langUnknown")
                T.assertEqual(feed[3].msg.sub, "Yell", "YELL preserves sub = 'Yell'")

                _G.GetDefaultLanguage = nil
                _G.GetNumLanguages = nil
                _G.GetLanguageByIndex = nil
            end,
        },
        {
            name = "GUILD_MOTD and CHAT_MSG_GUILD_ACHIEVEMENT record guild notices without polluting Analytics",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                Mock.LoadModule("addons/Squawker/src/Core/Events.lua", "Squawker", ns)
                Mock.FireEvent("ADDON_LOADED", "Squawker")

                Mock.FireEvent("GUILD_MOTD", "Raid tonight at 8pm!")
                -- Duplicate identical MOTD ignored
                Mock.FireEvent("GUILD_MOTD", "Raid tonight at 8pm!")
                -- Clearing MOTD then restoring previous text records the restored MOTD
                Mock.FireEvent("GUILD_MOTD", "")
                Mock.FireEvent("GUILD_MOTD", "Raid tonight at 8pm!")
                Mock.FireEvent("CHAT_MSG_GUILD_ACHIEVEMENT", "%s has earned the achievement [Level 60]!", "Borin-Camelot", "", "", "", "", 0, 0, "", 0, 991, "Player-1001-0000BBBB")

                -- Secret MOTD dropped safely
                _G.hasanysecretvalues = function(a) return a == "SECRET" end
                Mock.FireEvent("GUILD_MOTD", "SECRET")
                _G.hasanysecretvalues = nil

                local notices = ns.Store.GetGuildNotices()
                T.assertEqual(#notices, 3, "initial MOTD, restored MOTD after clear, and achievement recorded")
                T.assertEqual(notices[1].kind, "motd", "first is motd")
                T.assertEqual(notices[1].m, "Raid tonight at 8pm!", "MOTD text")
                T.assertEqual(notices[2].kind, "motd", "second is restored motd")
                T.assertEqual(notices[3].kind, "achievement", "third is achievement")
                T.assertEqual(notices[3].m, "Borin has earned the achievement [Level 60]!", "%s substituted with player short name")
                T.assertEqual(#ns.Store.GetLeaderboard("all", nil, nil, "msgs"), 0, "guild notices do not pollute Analytics")

                -- Persisted in SquawkerDB across /reload (ResetSession preserves guild notices)
                ns.Store.ResetSession()
                T.assertEqual(#ns.Store.GetGuildNotices(), 3, "guild notices persist in SquawkerDB across session reset")
            end,
        },
        {
            name = "Rejoining WoW while still in a party preserves the existing active party thread instead of archiving on ADDON_LOADED",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                local timers = {}
                _G.C_Timer = {
                    After = function(delay, fn)
                        table.insert(timers, { delay = delay, fn = fn })
                    end,
                }
                local function flushTimers()
                    local q = timers
                    timers = {}
                    for i = 1, #q do
                        q[i].fn()
                    end
                end

                -- Pre-seed SquawkerDB with an active party from before quitting WoW
                _G.SquawkerDB = {
                    parties = {
                        {
                            id = "party-saved-1",
                            ownerGuid = "Player-1001-0000AAAA",
                            partyGUID = "Party-1001-9999",
                            title = "The Deadmines",
                            zone = "The Deadmines",
                            startedAt = 1700000000,
                            active = true,
                            isRaid = false,
                            members = {},
                            messages = { { t = 1700000010, senderKey = "borin", senderName = "Borin", m = "brb relogging" } },
                            loot = {},
                        },
                    },
                }

                -- Simulate fresh WoW login: IsInGroup() is initially false during ADDON_LOADED & PLAYER_ENTERING_WORLD
                local inGroup = false
                _G.IsInGroup = function() return inGroup end
                _G.IsInRaid = function() return false end

                Mock.LoadModule("addons/Squawker/src/Core/Events.lua", "Squawker", ns)
                Mock.FireEvent("ADDON_LOADED", "Squawker")

                local activeAfterLoad = ns.Store.GetActiveParty()
                T.assertNotNil(activeAfterLoad, "ADDON_LOADED must not prematurely archive saved active party")
                T.assertEqual(activeAfterLoad.id, "party-saved-1", "preserved saved active party across ADDON_LOADED")

                Mock.FireEvent("PLAYER_ENTERING_WORLD", true, false)
                T.assertNotNil(ns.Store.GetActiveParty(), "initial login PLAYER_ENTERING_WORLD defers archiving while group state hydrates")

                -- Intervening GROUP_ROSTER_UPDATE (0.1s debouncer) and PARTY_LOOT_METHOD_CHANGED while still hydrating must NOT archive
                Mock.FireEvent("PARTY_LOOT_METHOD_CHANGED")
                Mock.FireEvent("GROUP_ROSTER_UPDATE")
                -- Flush only short (<2s) timers to simulate debouncer firing before the 2s grace timer expires
                local remaining = {}
                for i = 1, #timers do
                    if timers[i].delay < 2.0 then
                        timers[i].fn()
                    else
                        table.insert(remaining, timers[i])
                    end
                end
                timers = remaining
                T.assertNotNil(ns.Store.GetActiveParty(), "intervening roster/loot-method events during grace period do not archive saved party")

                -- Group state arrives from server before the 2s deferred sync fires
                inGroup = true
                Mock.FireEvent("GROUP_JOINED", 1, "Party-1001-9999")
                flushTimers()

                local activeAfterJoin = ns.Store.GetActiveParty()
                T.assertNotNil(activeAfterJoin, "party remains active")
                T.assertEqual(activeAfterJoin.id, "party-saved-1", "reused same party thread instead of creating a new one")
                T.assertEqual(#activeAfterJoin.messages, 1, "retained prior party messages")

                -- Conversely, if player truly left the party while offline, deferred sync archives it cleanly
                inGroup = false
                Mock.FireEvent("PLAYER_ENTERING_WORLD", true, false)
                flushTimers()
                T.assertNil(ns.Store.GetActiveParty(), "archived stale party when still not in group after login hydration")
                T.assertEqual(#ns.Store.GetArchivedParties(), 1, "saved party moved to Past Parties")
            end,
        },
        {
            name = "Currency, ignored, BNet offline, tradeskill, achievement, restricted, and channel notice events are captured",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                Mock.LoadModule("addons/Squawker/src/Core/Events.lua", "Squawker", ns)
                Mock.FireEvent("ADDON_LOADED", "Squawker")

                Mock.FireEvent("CHAT_MSG_CURRENCY", "You receive currency: [Badge of Justice] x2.", "", "", "", "", "", 0, 0, "", 0, 1001, nil)
                local rewards = ns.Store.GetCombatMessages()
                T.assertEqual(#rewards, 1, "currency recorded in #Rewards")
                T.assertEqual(rewards[1].kind, "currency", "currency kind")

                Mock.FireEvent("CHAT_MSG_IGNORED", "", "Grumpy-Camelot", "", "", "", "", 0, 0, "", 0, 1002, nil)
                Mock.FireEvent("CHAT_MSG_BN_WHISPER_PLAYER_OFFLINE", "", "Alex", "", "", "", "", 0, 0, "", 0, 1003, nil)
                Mock.FireEvent("CHAT_MSG_ACHIEVEMENT", "%s has earned [Explorer]!", "Borin-Camelot", "", "", "", "", 0, 0, "", 0, 1004, "Player-1001-0000BBBB")
                Mock.FireEvent("CHAT_MSG_TRADESKILLS", "You create: [Heavy Runecloth Bandage].", "", "", "", "", "", 0, 0, "", 0, 1005, nil)
                Mock.FireEvent("CHAT_MSG_RESTRICTED", "Trial accounts cannot whisper.", "", "", "", "", "", 0, 0, "", 0, 1006, nil)
                Mock.FireEvent("CHAT_MSG_CHANNEL_NOTICE", "WRONG_PASSWORD", "", "", "5. SecretChan", "", "", 0, 5, "SecretChan")

                local sys = ns.Store.GetSystemMessages()
                T.assertEqual(#sys, 6, "6 system messages recorded")
                T.assertEqual(sys[1].kind, "warning", "ignored is warning")
                T.assertTrue(sys[1].m:find("Grumpy is ignoring you", 1, true) ~= nil, "ignored text formatted")
                T.assertEqual(sys[2].kind, "warning", "BNet offline is warning")
                T.assertTrue(sys[2].m:find("Alex is offline on Battle.net", 1, true) ~= nil, "BNet offline text formatted")
                T.assertEqual(sys[3].kind, "achievement", "nearby achievement kind")
                T.assertEqual(sys[3].m, "Borin has earned [Explorer]!", "achievement %s substituted")
                T.assertEqual(sys[4].kind, "tradeskill", "tradeskill kind")
                T.assertEqual(sys[5].kind, "warning", "restricted kind")
                T.assertEqual(sys[6].kind, "warning", "wrong password notice is warning")
                T.assertTrue(sys[6].m:find("5. SecretChan", 1, true) ~= nil, "channel notice includes channel label")
            end,
        },
        {
            name = "CHAT_MSG_CHANNEL_NOTICE suppresses hidden addon sync channels",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                Mock.LoadModule("addons/Squawker/src/Core/Events.lua", "Squawker", ns)
                Mock.FireEvent("ADDON_LOADED", "Squawker")

                -- Hidden hash/addon sync channels should be ignored
                Mock.FireEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_LEFT", "", "", "9. CKH1L12655286Z1443", "", "", 0, 9, "CKH1L12655286Z1443")
                Mock.FireEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_LEFT", "", "", "8. CKH1L2141704Z1443", "", "", 0, 8, "")
                Mock.FireEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_JOINED", "", "", "8. xtensionxtooltip2", "", "", 0, 8, "xtensionxtooltip2")

                -- Normal channels should still be recorded
                Mock.FireEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_JOINED", "", "", "1. General - Desolace", "", "", 0, 1, "General - Desolace")
                Mock.FireEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_LEFT", "", "", "4. World", "", "", 0, 4, "World")

                local sys = ns.Store.GetSystemMessages()
                T.assertEqual(#sys, 2, "only non-hidden channel notices recorded")
                T.assertEqual(sys[1].m, "Joined channel: 1. General - Desolace", "normal join recorded")
                T.assertEqual(sys[2].m, "Left channel: 4. World", "normal leave recorded")
            end,
        },
        {
            name = "CHAT_MSG_TRADESKILLS and CHAT_MSG_OPENING filter out other players' crafts and openings",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                Mock.LoadModule("addons/Squawker/src/Core/Events.lua", "Squawker", ns)
                Mock.FireEvent("ADDON_LOADED", "Squawker")

                -- Nearby players' crafts and openings should be ignored
                Mock.FireEvent("CHAT_MSG_TRADESKILLS", "John Porknugget creates Light Armor Kit.", "", "", "", "", "", 0, 0, "", 0, 2001, nil)
                Mock.FireEvent("CHAT_MSG_TRADESKILLS", "Whooty Wacker creates Cured Thick Hide.", "Whooty Wacker-Camelot", "", "", "", "", 0, 0, "", 0, 2002, "Player-1001-99999999")
                Mock.FireEvent("CHAT_MSG_OPENING", "Sneaky Gobxlin performs Pick Lock on Heavy Junkbox.", "", "", "", "", "", 0, 0, "", 0, 2003, nil)

                -- Local player's own crafts and openings should be recorded
                Mock.FireEvent("CHAT_MSG_TRADESKILLS", "You create Light Armor Kit.", "", "", "", "", "", 0, 0, "", 0, 2004, nil)
                Mock.FireEvent("CHAT_MSG_OPENING", "You perform Pick Lock on Heavy Junkbox.", "", "", "", "", "", 0, 0, "", 0, 2005, nil)

                -- Localized first-person global string should also match
                local prevGlobal = _G["TRADESKILL_LOG_FIRSTPERSON"]
                _G["TRADESKILL_LOG_FIRSTPERSON"] = "Ihr stellt %s her."
                Mock.FireEvent("CHAT_MSG_TRADESKILLS", "Hans stellt Leichtes Ruestungsset her.", "", "", "", "", "", 0, 0, "", 0, 2006, nil)
                Mock.FireEvent("CHAT_MSG_TRADESKILLS", "Ihr stellt Leichtes Ruestungsset her.", "", "", "", "", "", 0, 0, "", 0, 2007, nil)
                _G["TRADESKILL_LOG_FIRSTPERSON"] = prevGlobal

                local sys = ns.Store.GetSystemMessages()
                T.assertEqual(#sys, 3, "only self tradeskill/opening messages recorded")
                T.assertEqual(sys[1].m, "You create Light Armor Kit.", "self craft recorded")
                T.assertEqual(sys[2].m, "You perform Pick Lock on Heavy Junkbox.", "self opening recorded")
                T.assertEqual(sys[3].m, "Ihr stellt Leichtes Ruestungsset her.", "localized self craft recorded")
            end,
        },
        {
            name = "Senderless LocalDefense and WorldDefense CHAT_MSG_CHANNEL alerts are captured without creating players",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                local notifiedThreads = {}
                ns.UI = {
                    ChatWindow = {
                        OnNewMessage = function(threadId)
                            table.insert(notifiedThreads, threadId)
                        end,
                    },
                }
                Mock.LoadModule("addons/Squawker/src/Core/Events.lua", "Squawker", ns)
                Mock.FireEvent("ADDON_LOADED", "Squawker")

                -- Server-generated defense alerts arrive with empty playerName
                Mock.FireEvent("CHAT_MSG_CHANNEL", "The Crossroads is under attack!", "", "", "3. LocalDefense - The Barrens", "", "", 0, 3, "LocalDefense", 0, 2101, "")
                -- Duplicate lineID is ignored
                Mock.FireEvent("CHAT_MSG_CHANNEL", "The Crossroads is under attack!", "", "", "3. LocalDefense - The Barrens", "", "", 0, 3, "LocalDefense", 0, 2101, "")
                -- WorldDefense alert
                Mock.FireEvent("CHAT_MSG_CHANNEL", "Orgrimmar is under attack!", "", "", "4. WorldDefense", "", "", 0, 4, "WorldDefense", 0, 2102, "")
                -- Hidden addon channel with empty sender is ignored
                Mock.FireEvent("CHAT_MSG_CHANNEL", "sync payload", "", "", "8. CKH1L12655286Z1443", "", "", 0, 8, "CKH1L12655286Z1443", 0, 2103, "")

                local localAlerts = ns.Store.GetChannelAlerts("LocalDefense")
                T.assertEqual(#localAlerts, 1, "one LocalDefense alert recorded")
                T.assertEqual(localAlerts[1].kind, "defense", "alert kind is defense")
                T.assertEqual(localAlerts[1].m, "The Crossroads is under attack!", "LocalDefense text preserved")
                T.assertEqual(localAlerts[1].zone, "The Barrens", "LocalDefense zone extracted")

                local worldAlerts = ns.Store.GetChannelAlerts("WorldDefense")
                T.assertEqual(#worldAlerts, 1, "one WorldDefense alert recorded")
                T.assertEqual(worldAlerts[1].m, "Orgrimmar is under attack!", "WorldDefense text preserved")

                local sys = ns.Store.GetSystemMessages()
                T.assertEqual(#sys, 2, "both defense alerts also accessible via systemMessages")
                T.assertEqual(notifiedThreads[1], "channel:LocalDefense", "notifies LocalDefense thread")
                T.assertEqual(notifiedThreads[2], "channel:WorldDefense", "notifies WorldDefense thread")

                -- No bogus player records created in db.players, yet defense channels are discoverable in sidebar
                local db = ns.Store.GetDB()
                T.assertNil(next(db.players), "no player records created for senderless alerts")
                local known = ns.Store.GetKnownChannelNames()
                local knownSet = {}
                for i = 1, #known do
                    knownSet[known[i]] = true
                end
                T.assertTrue(knownSet["WorldDefense"], "WorldDefense included in GetKnownChannelNames from defense alert")
                T.assertTrue(knownSet["LocalDefense"], "LocalDefense included in GetKnownChannelNames from defense alert")
            end,
        },
        {
            name = "Senderless raid warnings and appearance/pet/targeticon/ping/guild-loot events are captured safely",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                Mock.LoadModule("addons/Squawker/src/Core/Events.lua", "Squawker", ns)
                Mock.FireEvent("ADDON_LOADED", "Squawker")

                Mock.FireEvent("CHAT_MSG_RAID_WARNING", "Server restarting in 15 minutes.", "", "", "", "", "", 0, 0, "", 0, 2201, "")
                Mock.FireEvent("CHAT_MSG_COLLECTED_APPEARANCE", "Thunderfury has been added to your appearance collection.", "", "", "", "", "", 0, 0, "", 0, 2202, "")
                Mock.FireEvent("CHAT_MSG_PET_INFO", "Your pet has gained a level!", "", "", "", "", "", 0, 0, "", 0, 2203, "")
                Mock.FireEvent("CHAT_MSG_TARGETICONS", "Thrall sets Skull on Onyxia.", "", "", "", "", "", 0, 0, "", 0, 2204, "")
                Mock.FireEvent("CHAT_MSG_PING", "Thrall pinged Assist.", "", "", "", "", "", 0, 0, "", 0, 2205, "")
                Mock.FireEvent("CHAT_MSG_GUILD_ITEM_LOOTED", "%s has looted [Hand of Rag].", "Thrall-Camelot", "", "", "", "", 0, 0, "", 0, 2206, "Player-1-0001")

                local sys = ns.Store.GetSystemMessages()
                T.assertEqual(#sys, 6, "all 6 system/group events captured")
                T.assertEqual(sys[1].kind, "warning", "senderless raid warning stored as warning")
                T.assertEqual(sys[2].kind, "loot", "collected appearance stored as loot")
                T.assertEqual(sys[3].kind, "system", "pet info stored as system")
                T.assertEqual(sys[4].m, "Thrall sets Skull on Onyxia.", "target icon notice recorded")
                T.assertEqual(sys[5].m, "Thrall pinged Assist.", "ping notice recorded")
                T.assertEqual(sys[6].m, "Thrall has looted [Hand of Rag].", "guild item looted formats sender name")
            end,
        },
    })
end
