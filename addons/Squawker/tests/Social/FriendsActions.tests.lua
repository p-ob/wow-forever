---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Social/FriendsActions", {
        {
            name = "GetFriendsRoster combines and sorts Battle.net and character friends safely",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local bnFriends = {
                    {
                        bnetAccountID = 10,
                        battleTag = "Zara#1111",
                        accountName = "Zara",
                        appearOffline = false,
                        isAFK = false,
                        isDND = false,
                        note = "Raid lead",
                        gameAccountInfo = {
                            isOnline = true,
                            clientProgram = "WoW",
                            characterName = "Zara",
                            realmName = "Camelot",
                            areaName = "Stormwind City",
                            className = "Mage",
                            characterLevel = 60,
                            gameAccountID = 101,
                            playerGuid = "Player-1001-0000ZARA",
                        },
                    },
                    {
                        bnetAccountID = 11,
                        battleTag = "Alden#2222",
                        accountName = "Alden",
                        appearOffline = false,
                        gameAccountInfo = {
                            isOnline = true,
                            clientProgram = "App",
                            richPresence = "In Battle.net App",
                        },
                    },
                    {
                        bnetAccountID = 12,
                        battleTag = "Mira#3333",
                        accountName = "Mira",
                        appearOffline = false,
                        gameAccountInfo = {
                            isOnline = false,
                        },
                    },
                }

                local charFriends = {
                    {
                        name = "Borin-Camelot",
                        connected = true,
                        className = "Hunter",
                        level = 60,
                        area = "Ironforge",
                        notes = "Good tank",
                        guid = "Player-1001-0000BORI",
                    },
                    {
                        name = "Cael-Camelot",
                        connected = false,
                        guid = "Player-1001-0000CAEL",
                    },
                }

                _G.BNGetNumFriends = function() return #bnFriends, 2 end
                _G.C_BattleNet = {
                    GetFriendAccountInfo = function(idx) return bnFriends[idx] end,
                }
                _G.C_FriendList = {
                    GetNumFriends = function() return #charFriends end,
                    GetNumOnlineFriends = function() return 1 end,
                    GetFriendInfoByIndex = function(idx) return charFriends[idx] end,
                }

                local roster = ns.Actions.GetFriendsRoster()
                T.assertEqual(roster.onlineCount, 3, "3 total online friends")
                T.assertEqual(roster.totalCount, 5, "5 total friends")
                -- WoW BNet first, then WoW Character, then non-WoW BNet
                T.assertEqual(roster.online[1].displayName, "Zara", "WoW BNet friend sorted first")
                T.assertTrue(roster.online[1].isInWoW, "Zara flagged in WoW")
                T.assertEqual(roster.online[2].displayName, "Borin", "WoW character friend sorted second")
                T.assertEqual(roster.online[3].displayName, "Alden", "non-WoW BNet friend sorted third")
                T.assertEqual(#roster.offline, 2, "2 offline friends")
                T.assertEqual(roster.offline[1].displayName, "Mira", "offline BNet friend first")
                T.assertEqual(roster.offline[2].displayName, "Cael", "offline character friend second")

                local onlineC, totalC, pendingInv = ns.Actions.GetFriendsSummaryCounts()
                T.assertEqual(onlineC, 3, "summary online count")
                T.assertEqual(totalC, 5, "summary total count")
                T.assertEqual(pendingInv, 0, "no pending invites")

                -- Pinning a non-WoW online friend and an offline character friend moves them to the top of their sections
                T.assertTrue(ns.Store.ToggleFriendPinned("bnet:alden#2222"), "pinned Alden")
                T.assertTrue(ns.Store.ToggleFriendPinned("char:cael-camelot"), "pinned Cael")
                local pinnedRoster = ns.Actions.GetFriendsRoster()
                T.assertEqual(pinnedRoster.online[1].displayName, "Alden", "pinned friend sorted first in online")
                T.assertTrue(pinnedRoster.online[1].isPinned, "Alden marked isPinned")
                T.assertEqual(pinnedRoster.offline[1].displayName, "Cael", "pinned friend sorted first in offline")
                T.assertFalse(ns.Store.ToggleFriendPinned("bnet:alden#2222"), "unpinned Alden")
            end,
        },
        {
            name = "AddFriend routes BattleTags to BNSendFriendInvite and character names to C_FriendList.AddFriend",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local bnCalls, charCalls, removedChar, removedBN, charNotes, bnNotes = {}, {}, {}, {}, {}, {}
                _G.BNSendFriendInvite = function(target, note)
                    table.insert(bnCalls, { target = target, note = note })
                end
                _G.BNRemoveFriend = function(id)
                    table.insert(removedBN, id)
                end
                _G.BNSetFriendNote = function(id, note)
                    table.insert(bnNotes, { id = id, note = note })
                end
                _G.C_FriendList = {
                    AddFriend = function(name, note)
                        table.insert(charCalls, { name = name, note = note })
                    end,
                    RemoveFriend = function(name)
                        table.insert(removedChar, name)
                        return true
                    end,
                    SetFriendNotes = function(name, note)
                        table.insert(charNotes, { name = name, note = note })
                        return true
                    end,
                }
                local origPrint = _G.print
                _G.print = function() end

                local ok1, kind1 = ns.Actions.AddFriend("Friend#1234", "from dungeon")
                T.assertTrue(ok1, "BattleTag add succeeded")
                T.assertEqual(kind1, "bnet", "BattleTag routed to bnet")
                T.assertEqual(bnCalls[1].target, "Friend#1234", "BattleTag passed cleanly")

                local ok2, kind2 = ns.Actions.AddFriend("Borin", "healer")
                T.assertTrue(ok2, "character add succeeded")
                T.assertEqual(kind2, "character", "character routed to C_FriendList")
                T.assertEqual(charCalls[1].name, "Borin", "character name passed")
                T.assertEqual(charCalls[1].note, "healer", "character note passed")

                T.assertTrue(ns.Actions.RemoveCharacterFriend("Borin-Camelot"), "character remove succeeded")
                T.assertEqual(removedChar[1], "Borin-Camelot", "character remove called")

                T.assertTrue(ns.Actions.RemoveBNetFriend(42), "bnet remove succeeded")
                T.assertEqual(removedBN[1], 42, "bnet remove called")

                T.assertTrue(ns.Actions.SetCharacterFriendNote("Borin", "great tank"), "character note updated")
                T.assertEqual(charNotes[1].note, "great tank", "character note text")

                T.assertTrue(ns.Actions.SetBNetFriendNote(42, "irl friend"), "bnet note updated")
                T.assertEqual(bnNotes[1].note, "irl friend", "bnet note text")

                _G.print = origPrint
            end,
        },
        {
            name = "Friend invites, ignore list, presence status, and broadcast message work cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local accepted, declined, addedIg, removedIg, statusCalls, broadcasts = {}, {}, {}, {}, {}, {}
                _G.BNGetNumFriendInvites = function() return 2 end
                _G.BNAcceptFriendInvite = function(id) table.insert(accepted, id) end
                _G.BNDeclineFriendInvite = function(id) table.insert(declined, id) end
                _G.BNConnected = function() return true end
                local bnState = { afk = true, dnd = false, offline = false }
                _G.BNGetInfo = function()
                    return nil, "Player#1234", 1, "LFM UBRS", bnState.afk, bnState.dnd, true, bnState.offline
                end
                _G.C_BattleNet = {
                    GetFriendInviteInfo = function(i)
                        if i == 1 then
                            return { inviteID = 99, accountName = "Thrall#0001" }
                        end
                        return { inviteID = 100, accountName = "Anduin" }
                    end,
                    SetAppearOffline = function(v) statusCalls.offline = v; bnState.offline = v end,
                    SetAFK = function(v) statusCalls.afk = v; bnState.afk = v end,
                    SetDND = function(v) statusCalls.dnd = v; bnState.dnd = v end,
                    SetCustomMessage = function(msg)
                        table.insert(broadcasts, msg)
                        return true
                    end,
                }
                _G.C_FriendList = {
                    GetNumIgnores = function() return 2 end,
                    GetIgnoreName = function(i) return i == 1 and "Zed" or "Alpha" end,
                    AddIgnore = function(n)
                        table.insert(addedIg, n)
                        return true
                    end,
                    DelIgnore = function(n)
                        table.insert(removedIg, n)
                        return true
                    end,
                }

                local invites = ns.Actions.GetFriendInvites()
                T.assertEqual(#invites, 2, "2 pending invites")
                T.assertEqual(invites[1].inviteID, 99, "invite ID parsed")
                T.assertEqual(invites[1].accountName, "Thrall#0001", "invite name parsed")
                T.assertEqual(invites[1].isBattleTag, true, "BattleTag invite classified as true")
                T.assertEqual(invites[2].inviteID, 100, "second invite ID parsed")
                T.assertEqual(invites[2].accountName, "Anduin", "second invite name parsed")
                T.assertEqual(invites[2].isBattleTag, false, "non-# invite classified as false")

                T.assertTrue(ns.Actions.AcceptFriendInvite(99), "accept invite")
                T.assertEqual(accepted[1], 99, "BNAcceptFriendInvite called")
                T.assertTrue(ns.Actions.DeclineFriendInvite(99), "decline invite")
                T.assertEqual(declined[1], 99, "BNDeclineFriendInvite called")

                local ignores = ns.Actions.GetIgnoreList()
                T.assertEqual(#ignores, 2, "2 ignored players")
                T.assertEqual(ignores[1].name, "Alpha", "ignore list sorted alphabetically")
                T.assertTrue(ns.Actions.AddIgnoreByName("Spammer"), "add ignore")
                T.assertEqual(addedIg[1], "Spammer", "AddIgnore called")
                T.assertTrue(ns.Actions.RemoveIgnore("Spammer"), "remove ignore")
                T.assertEqual(removedIg[1], "Spammer", "DelIgnore called")

                local status, bcast, conn = ns.Actions.GetSelfPresenceStatus()
                T.assertEqual(status, "afk", "parsed AFK status from BNGetInfo")
                T.assertEqual(bcast, "LFM UBRS", "parsed broadcast message")
                T.assertTrue(conn, "bnet connected")

                T.assertTrue(ns.Actions.SetSelfPresenceStatus("dnd"), "set DND status")
                T.assertEqual(statusCalls.dnd, true, "SetDND(true) called")
                T.assertEqual(statusCalls.afk, false, "SetAFK(false) called")
                T.assertEqual(statusCalls.offline, nil, "SetAppearOffline not redundantly called when already online")

                statusCalls = {}
                T.assertTrue(ns.Actions.SetSelfPresenceStatus("offline"), "set Appear Offline status")
                T.assertEqual(statusCalls.offline, true, "SetAppearOffline(true) called")
                T.assertEqual(ns.Actions.GetSelfPresenceStatus(), "offline", "parsed Appear Offline from BNGetInfo slot 8")

                statusCalls = {}
                T.assertTrue(ns.Actions.SetSelfPresenceStatus("online"), "return to Online from Appear Offline + DND")
                T.assertEqual(statusCalls.offline, false, "SetAppearOffline(false) called")
                T.assertEqual(statusCalls.dnd, false, "SetDND(false) called")
                T.assertEqual(statusCalls.afk, nil, "SetAFK not redundantly called when already false")
                T.assertEqual(ns.Actions.GetSelfPresenceStatus(), "online", "parsed Online status")

                -- Rapid Appear Offline -> Online before BNGetInfo reflects the first async RPC
                local delayedCalls = {}
                _G.C_BattleNet.SetAppearOffline = function(v)
                    table.insert(delayedCalls, v)
                    -- Intentionally do NOT mutate bnState.offline yet (simulating async BNet delay)
                end
                T.assertTrue(ns.Actions.SetSelfPresenceStatus("offline"), "rapid offline request")
                T.assertTrue(ns.Actions.SetSelfPresenceStatus("online"), "rapid online reversal before BNet confirms")
                T.assertEqual(#delayedCalls, 2, "both SetAppearOffline(true) and SetAppearOffline(false) sent")
                T.assertEqual(delayedCalls[1], true, "first RPC set offline")
                T.assertEqual(delayedCalls[2], false, "second RPC reversed offline despite stale BNGetInfo")

                T.assertTrue(ns.Actions.SetBroadcastMessage("  Raid at 8pm  "), "set broadcast")
                T.assertEqual(broadcasts[1], "Raid at 8pm", "trimmed broadcast sent")
            end,
        },
    })
end
