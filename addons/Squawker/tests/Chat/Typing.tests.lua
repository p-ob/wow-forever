---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

local function setupCommAPIs()
    local sent = {}
    local bnetSent = {}
    local lockdown = false

    _G.C_ChatInfo = {
        RegisterAddonMessagePrefix = function() return 0 end,
        IsAddonMessagePrefixRegistered = function() return true end,
        SendAddonMessage = function(prefix, message, chatType, target)
            table.insert(sent, { prefix = prefix, message = message, chatType = chatType, target = target })
            return 0
        end,
        InChatMessagingLockdown = function() return lockdown end,
        AreOutgoingAddonChatMessagesRestricted = function() return false end,
    }
    _G.C_BattleNet = {
        SendGameData = function(gameAccountID, prefix, data)
            table.insert(bnetSent, { gameAccountID = gameAccountID, prefix = prefix, data = data })
            return 0
        end,
    }

    return {
        sent = sent,
        bnetSent = bnetSent,
        setLockdown = function(v) lockdown = v end,
    }
end

return function(T)
    T.suite("Chat/Typing", {
        {
            name = "Outgoing heartbeats throttle, ignore slash commands, stop on clear/blur, and respect opt-out setting",
            fn = function()
                Mock.Reset()
                local api = setupCommAPIs()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                ns.Comm.ResetState()
                ns.Typing.ResetState()

                -- Default opt-out setting is enabled (true)
                T.assertTrue(ns.Store.GetSendTypingIndicators(), "sendTypingIndicators defaults to true")

                -- Typing in a DM sends TYP|1
                ns.Typing.NotifyTextChanged("dm:Borin-Camelot", "h")
                T.assertEqual(#api.sent, 1, "first keystroke emits typing heartbeat")
                T.assertEqual(api.sent[1].message, "S1|TYP|1", "payload is 1")
                T.assertEqual(api.sent[1].chatType, "WHISPER", "sent over WHISPER")
                T.assertEqual(api.sent[1].target, "Borin-Camelot", "targeted at DM partner")

                -- Throttled within HEARTBEAT_INTERVAL (3.5s)
                Mock.SetState({ now = Mock.GetState().now + 1 })
                ns.Typing.NotifyTextChanged("dm:Borin-Camelot", "hello")
                T.assertEqual(#api.sent, 1, "throttled within heartbeat interval")

                -- Re-emits after heartbeat interval elapses
                Mock.SetState({ now = Mock.GetState().now + 4 })
                ns.Typing.NotifyTextChanged("dm:Borin-Camelot", "hello there")
                T.assertEqual(#api.sent, 2, "heartbeat re-emitted after interval")
                T.assertEqual(api.sent[2].message, "S1|TYP|1", "second heartbeat is 1")

                -- Slash command triggers stop signal and does not emit typing
                ns.Typing.NotifyTextChanged("dm:Borin-Camelot", "/who")
                T.assertEqual(#api.sent, 3, "switching to slash command emits stop")
                T.assertEqual(api.sent[3].message, "S1|TYP|0", "stop payload is 0")

                -- Opt-out setting disables sending and stops active typing immediately
                ns.Typing.NotifyTextChanged("dm:Borin-Camelot", "hey")
                T.assertEqual(#api.sent, 4, "resumed typing before opt-out")
                ns.Store.SetSendTypingIndicators(false)
                ns.Typing.OnSettingChanged(false)
                T.assertEqual(#api.sent, 5, "disabling setting sends stop signal")
                T.assertEqual(api.sent[5].message, "S1|TYP|0", "stop payload sent on opt-out")

                ns.Typing.NotifyTextChanged("dm:Borin-Camelot", "still typing")
                T.assertEqual(#api.sent, 5, "no typing packets sent while opted out")

                -- Combat lockdown silently skips outgoing heartbeats
                ns.Store.SetSendTypingIndicators(true)
                api.setLockdown(true)
                ns.Typing.NotifyTextChanged("dm:Borin-Camelot", "in combat")
                T.assertEqual(#api.sent, 5, "silently skipped during combat lockdown")
            end,
        },
        {
            name = "Incoming typing indicators format 1, 2, and 3+ typers, clear on stop/message, and expire automatically",
            fn = function()
                Mock.Reset()
                setupCommAPIs()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                ns.Comm.ResetState()
                ns.Typing.ResetState()

                local notifications = {}
                ns.Typing.RegisterListener(function(tid)
                    table.insert(notifications, tid)
                end)

                -- 1 typer in Guild
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, "S1|TYP|1", "GUILD", "Borin-Camelot")
                T.assertEqual(ns.Typing.FormatForThread("channel:Guild"), "Borin is typing...", "1 typer formatted")
                T.assertEqual(#notifications, 1, "listener notified")

                -- 2 typers in Guild
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, "S1|TYP|1", "GUILD", "Elara-Camelot")
                T.assertEqual(ns.Typing.FormatForThread("channel:Guild"), "Borin and Elara are typing...", "2 typers formatted")

                -- 3 typers in Guild
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, "S1|TYP|1", "GUILD", "Toren-Camelot")
                T.assertEqual(ns.Typing.FormatForThread("channel:Guild"), "Several people are typing...", "3+ typers collapsed")

                -- Explicit stop removes one typer
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, "S1|TYP|0", "GUILD", "Toren-Camelot")
                T.assertEqual(ns.Typing.FormatForThread("channel:Guild"), "Borin and Elara are typing...", "explicit stop removes typer")

                -- ClearSender (simulating incoming message) removes typer immediately
                ns.Typing.ClearSender("channel:Guild", "Borin-Camelot")
                T.assertEqual(ns.Typing.FormatForThread("channel:Guild"), "Elara is typing...", "ClearSender removes typer")

                -- Automatic timeout expiration after EXPIRE_SECONDS
                Mock.SetState({ now = Mock.GetState().now + ns.Typing.EXPIRE_SECONDS + 1 })
                Mock.FlushTimers()
                T.assertNil(ns.Typing.FormatForThread("channel:Guild"), "expired typer cleared automatically")

                -- Listener is notified if a thread expires during another thread's incoming packet before timer fires
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, "S1|TYP|1", "GUILD", "Borin-Camelot")
                notifications = {}
                Mock.SetState({ now = Mock.GetState().now + ns.Typing.EXPIRE_SECONDS + 0.01 })
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, "S1|TYP|1", "WHISPER", "Elara-Camelot")
                local notifiedGuild = false
                for i = 1, #notifications do
                    if notifications[i] == "channel:Guild" then
                        notifiedGuild = true
                    end
                end
                T.assertTrue(notifiedGuild, "expired Guild thread notified when pruned during incoming Whisper packet")
            end,
        },
        {
            name = "Supports Party, Guild, Officer, and Battle.net channels and clears on real chat events",
            fn = function()
                Mock.Reset()
                local api = setupCommAPIs()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                ns.Comm.ResetState()
                ns.Typing.ResetState()
                Mock.LoadModule("addons/Squawker/src/Core/Events.lua", "Squawker", ns)
                Mock.FireEvent("ADDON_LOADED", "Squawker")

                -- Active party
                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                Mock.SetUnit("party1", { name = "Borin", class = "HUNTER", guid = "Player-1001-0000BBBB" })
                Mock.FireEvent("GROUP_JOINED", 1, "Party-TYP-1")
                local party = ns.Store.GetActiveParty()
                T.assertNotNil(party, "active party exists")
                local partyTid = "party:" .. party.id

                -- Outgoing typing in Party
                ns.Typing.NotifyTextChanged(partyTid, "pulling")
                local lastSent = api.sent[#api.sent]
                T.assertEqual(lastSent.chatType, "PARTY", "outgoing party typing uses PARTY")
                T.assertEqual(lastSent.message, "S1|TYP|1", "outgoing party typing sends TYP|1")

                -- Incoming typing in Party cleared immediately by CHAT_MSG_PARTY
                Mock.FireEvent("CHAT_MSG_ADDON", ns.Comm.PREFIX, "S1|TYP|1", "PARTY", "Borin-Camelot")
                T.assertEqual(ns.Typing.FormatForThread(partyTid), "Borin is typing...", "incoming party typer tracked")
                Mock.FireEvent("CHAT_MSG_PARTY", "ready!", "Borin-Camelot", "", "", "", "", 0, 0, "", 0, 501, "Player-1001-0000BBBB")
                T.assertNil(ns.Typing.FormatForThread(partyTid), "CHAT_MSG_PARTY clears typing indicator immediately")

                -- Battle.net outgoing + incoming
                ns.Actions.GetBNetFriendInfo = function()
                    return {
                        bnetKey = "elara#1234",
                        bnetAccountID = 77,
                        displayName = "Elara",
                        isOnline = true,
                        gameAccountID = 8801,
                    }
                end
                ns.Actions.GetBNetFriendByGameAccountID = function(gaId)
                    if gaId == 8801 then
                        return {
                            bnetKey = "elara#1234",
                            bnetAccountID = 77,
                            displayName = "Elara",
                            isOnline = true,
                            gameAccountID = 8801,
                        }
                    end
                    return nil
                end

                ns.Typing.NotifyTextChanged("bnet:elara#1234", "yo")
                T.assertEqual(#api.bnetSent, 1, "BNet typing sent via SendGameData")
                T.assertEqual(api.bnetSent[1].gameAccountID, 8801, "BNet gameAccountID matched")
                T.assertEqual(api.bnetSent[1].data, "S1|TYP|1", "BNet payload is TYP|1")

                Mock.FireEvent("BN_CHAT_MSG_ADDON", ns.Comm.PREFIX, "S1|TYP|1", "WHISPER", 8801)
                T.assertEqual(ns.Typing.FormatForThread("bnet:elara#1234"), "Elara is typing...", "incoming BNet typer tracked")

                -- All Chat aggregates typers across BNet, Guild, Party, and DMs with context label
                T.assertEqual(ns.Typing.FormatForThread("all"), "Elara is typing in Battle.net...", "All Chat shows BNet typer with context")
                Mock.FireEvent("CHAT_MSG_ADDON", ns.Comm.PREFIX, "S1|TYP|1", "GUILD", "Borin-Camelot")
                T.assertEqual(ns.Typing.FormatForThread("all"), "Borin and Elara are typing...", "All Chat combines typers across threads")
                ns.Store.ToggleChatChannelMuted("Guild")
                T.assertEqual(ns.Typing.FormatForThread("all"), "Elara is typing in Battle.net...", "All Chat skips typers from muted channels")
            end,
        },
    })
end
