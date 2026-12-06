---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Social/Presence", {
        {
            name = "GetPlayerPresence persists Battle.net friend links across relogs and detects bounced whispers",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                Mock.LoadTavernKeeperActions(ns)
                ns.Store.Init()

                local guid = "Player-1001-0000BRIG"
                ns.Store.RecordMessage("bedtime", "Borin Ironbrook-Camelot", "Whisper", "Whisper", guid, 951)
                local p = ns.Store.GetPlayer("Borin Ironbrook-Camelot")
                T.assertTrue(p ~= nil, "player stored")

                -- Simulate Battle.net friend seen online on Borin Ironbrook -> persists bnetKey
                local mockBNetInfo = {
                    bnetAccountID = 77,
                    battleTag = "Borin#1234",
                    accountName = "Brig",
                    appearOffline = false,
                    gameAccountInfo = {
                        isOnline = true,
                        playerGuid = guid,
                        characterName = "Borin Ironbrook",
                    },
                }
                _G.BNGetNumFriends = function() return 1 end
                _G.C_BattleNet = {
                    GetFriendAccountInfo = function()
                        return mockBNetInfo
                    end,
                }
                ns.Actions.RefreshFriendsCache()
                T.assertEqual(p.bnetKey, "borin#1234", "bnetKey persisted on TavernKeeperPlayer")
                local onlinePres = ns.Actions.GetPlayerPresence("Borin Ironbrook-Camelot", p)
                T.assertEqual(onlinePres.status, "online", "online while playing this character")
                T.assertTrue(onlinePres.isLive, "presence is live")

                -- Simulate next-day relog while Battle.net friend is offline (fresh Actions module, playerGuid nil)
                local ns2 = Mock.LoadTavernKeeperCore()
                Mock.LoadTavernKeeperActions(ns2)
                ns2.Store.Init()
                mockBNetInfo = {
                    bnetAccountID = 77,
                    battleTag = "Borin#1234",
                    accountName = "Brig",
                    appearOffline = false,
                    gameAccountInfo = { isOnline = false },
                }
                ns2.Actions.RefreshFriendsCache()
                local p2 = ns2.Store.GetPlayer("Borin Ironbrook-Camelot")
                local offlinePres = ns2.Actions.GetPlayerPresence("Borin Ironbrook-Camelot", p2)
                T.assertEqual(offlinePres.status, "offline", "detected offline after relog via persisted bnetKey")
                T.assertTrue(offlinePres.isLive, "persisted BNet offline status is live")
                T.assertFalse(offlinePres.bnetOnline, "Battle.net account is offline")

                -- Simulate Battle.net friend online on an alt -> this character is offline, bnetOnline is true
                mockBNetInfo = {
                    bnetAccountID = 77,
                    battleTag = "Borin#1234",
                    accountName = "Brig",
                    appearOffline = false,
                    gameAccountInfo = {
                        isOnline = true,
                        playerGuid = "Player-1001-0000ALT1",
                        characterName = "Alt Character",
                    },
                }
                ns2.Actions.RefreshFriendsCache()
                local altPres = ns2.Actions.GetPlayerPresence("Borin Ironbrook-Camelot", p2)
                T.assertEqual(altPres.status, "offline", "character is offline while friend is on alt")
                T.assertTrue(altPres.bnetOnline, "Battle.net account flagged online")
                T.assertEqual(altPres.bnetCharacter, "Alt Character", "alt character name captured")

                -- Non-friend bounced whisper marks temporary offline and clears when they speak
                ns2.Store.RecordMessage("hey", "Stranger-Camelot", "General", "General - Durotar", "Player-1001-0000STRG", 952)
                local sp = ns2.Store.GetPlayer("Stranger-Camelot")
                T.assertEqual(ns2.Actions.GetPlayerPresence("Stranger-Camelot", sp).status, "unknown", "stranger starts unknown")
                local matched = ns2.Actions.HandleSystemOfflineMessage("No player named 'Stranger' is currently playing.")
                T.assertTrue(matched, "system offline bounce matched")
                local bouncedPres = ns2.Actions.GetPlayerPresence("Stranger-Camelot", sp)
                T.assertEqual(bouncedPres.status, "offline", "stranger marked offline after bounce")
                T.assertFalse(bouncedPres.isLive, "temporary offline is not live")

                ns2.Store.RecordMessage("im back", "Stranger-Camelot", "General", "General - Durotar", "Player-1001-0000STRG", 953)
                T.assertEqual(ns2.Actions.GetPlayerPresence("Stranger-Camelot", sp).status, "unknown", "speaking clears temporary offline")
            end,
        },
        {
            name = "ResolveBNetSender, FindBNetFriendByName, and SendBNetWhisper resolve friends and validate input",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperActions()
                ns.Store.Init()

                local sentBNet = {}
                local invitedGameAccount = nil
                _G.BNGetNumFriends = function() return 1 end
                _G.C_BattleNet = {
                    GetFriendAccountInfo = function()
                        return {
                            bnetAccountID = 55,
                            battleTag = "Rasta#1935",
                            accountName = "Rasta",
                            gameAccountInfo = { isOnline = true, gameAccountID = 88, clientProgram = "WoWC", characterName = "Rastaman" },
                        }
                    end,
                    InviteFriend = function(gaId)
                        invitedGameAccount = gaId
                    end,
                }
                _G.BNSendWhisper = function(id, msg)
                    table.insert(sentBNet, { id = id, msg = msg })
                end
                ns.Actions.RefreshFriendsCache()

                local key, disp, tag = ns.Actions.ResolveBNetSender(55, "|Kq1|k")
                T.assertEqual(key, "rasta#1935", "resolved lowercased battleTag key")
                T.assertEqual(disp, "Rasta", "resolved clean display name")
                T.assertEqual(tag, "Rasta#1935", "resolved original battleTag")

                local found = ns.Actions.FindBNetFriendByName("Rasta#1935")
                T.assertTrue(found ~= nil and found.bnetAccountID == 55, "FindBNetFriendByName matches battleTag")

                T.assertFalse(ns.Actions.SendBNetWhisper("rasta#1935", "   "), "blank BNet whisper rejected")
                T.assertFalse(ns.Actions.SendBNetWhisper("rasta#1935", "/wave"), "slash BNet whisper rejected")
                T.assertTrue(ns.Actions.SendBNetWhisper("rasta#1935", "hey buddy"), "valid BNet whisper sent")
                T.assertEqual(sentBNet[1].id, 55, "sent to account 55")
                T.assertEqual(sentBNet[1].msg, "hey buddy", "sent trimmed message")

                T.assertTrue(ns.Actions.InviteBNetFriend("rasta#1935", 55), "InviteBNetFriend accepts WoWC clientProgram")
                T.assertEqual(invitedGameAccount, 88, "invited via gameAccountID 88")
            end,
        },
    })
end
