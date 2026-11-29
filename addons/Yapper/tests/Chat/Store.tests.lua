---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/Store", {
        {
            name = "Per-character scoping isolates DMs while sharing public channels across alts",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                local mainGuid = Mock.GetState().playerGuid
                Mock.SetGuidInfo("Player-1001-0000CCCC", "Priest", "PRIEST", "Undead", "Scourge", 3, "Mira Lightwell", "Camelot")

                -- Main character receives whisper, sends whisper, and sees Trade
                ns.Store.RecordMessage("hey main", "Mira Lightwell-Camelot", "Whisper", "Whisper", "Player-1001-0000CCCC", 301)
                ns.Store.RecordMessage("[To Mira Lightwell] yo!", "Aria Thornfield-Camelot", "Whisper", "Whisper", mainGuid, 302, "Mira Lightwell-Camelot")
                ns.Store.RecordMessage("WTS Lionheart", "Mira Lightwell-Camelot", "Trade", "Trade - City", "Player-1001-0000CCCC", 303)

                T.assertEqual(#ns.Store.GetDMThreads(), 1, "main sees 1 DM thread")
                T.assertEqual(#ns.Store.GetDMConversation("Mira Lightwell-Camelot"), 2, "main sees 2-way DM")

                -- Switch to Alt character on same account/YapperDB
                Mock.SetState({
                    playerName = "Altchar",
                    playerFullName = "Altchar",
                    playerGuid = "Player-1001-0000ALT1",
                })
                local altNS = Mock.LoadYapperCore()
                altNS.Store.Init()

                T.assertEqual(#altNS.Store.GetDMThreads(), 0, "alt does not see main DMs")
                T.assertEqual(#altNS.Store.GetDMConversation("Mira Lightwell-Camelot"), 0, "alt DM conversation isolated")

                -- Public Trade history IS shared across alts
                local tradeId = altNS.Store.GetChannelId("Trade")
                local tradeFeed = altNS.Store.GetFeed("all", tradeId)
                T.assertEqual(#tradeFeed, 1, "alt still sees shared public Trade history")
            end,
        },
        {
            name = "GetFeed folds consecutive duplicate messages within spam window",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                ns.Store.RecordMessage("WTS Boost", "Spammer-Camelot", "Trade", "Trade - City", "Player-1001-0000SPAM", 401)
                Mock.SetState({ now = Mock.GetState().now + 30 })
                ns.Store.RecordMessage("WTS Boost", "Spammer-Camelot", "Trade", "Trade - City", "Player-1001-0000SPAM", 402)
                Mock.SetState({ now = Mock.GetState().now + 30 })
                ns.Store.RecordMessage("WTS Boost", "Spammer-Camelot", "Trade", "Trade - City", "Player-1001-0000SPAM", 403)

                local feed = ns.Store.GetFeed("all", ns.Store.GetChannelId("Trade"))
                T.assertEqual(#feed, 1, "3 duplicates folded into 1 row")
                T.assertEqual(feed[1].repeatCount, 3, "repeatCount is 3")

                -- Turning foldSpam off shows all 3 messages separately
                ns.Store.SetChatFoldSpam(false)
                local unfolded = ns.Store.GetFeed("all", ns.Store.GetChannelId("Trade"))
                T.assertEqual(#unfolded, 3, "unfolded shows all 3 messages")
            end,
        },
        {
            name = "Battle.net whispers persist across alts, strip kstrings, sort in DM list, and support dismissal",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                -- Record incoming and outgoing BNet whispers (passing an ephemeral |K12|k RealID kstring as displayName)
                local ok1, tid1, isSelf1 = ns.Store.RecordBNetMessage("alex#1234", "|K12|k", "Alex#1234", 42, "yo dungeon?", false, 701)
                T.assertTrue(ok1, "incoming BNet whisper recorded")
                T.assertEqual(tid1, "bnet:alex#1234", "BNet threadId format")
                T.assertFalse(isSelf1, "incoming is not self")

                -- Duplicate lineID is ignored
                local dupOk = ns.Store.RecordBNetMessage("alex#1234", "|K12|k", "Alex#1234", 42, "yo dungeon?", false, 701)
                T.assertFalse(dupOk, "duplicate BNet lineID skipped")

                Mock.SetState({ now = Mock.GetState().now + 5 })
                local ok2, tid2, isSelf2 = ns.Store.RecordBNetMessage("alex#1234", "Alex", "Alex#1234", 42, "omw!", true, 702)
                T.assertTrue(ok2, "outgoing BNet whisper recorded")
                T.assertEqual(tid2, "bnet:alex#1234", "same BNet thread")
                T.assertTrue(isSelf2, "outgoing marked self")

                -- Persisted thread name avoids saving |K...|k kstrings
                local thread = ns.Store.GetBNetThread("alex#1234")
                T.assertTrue(thread ~= nil, "BNet thread persisted")
                T.assertEqual(thread.name, "Alex", "clean display name persisted")

                local conv = ns.Store.GetBNetConversation("alex#1234")
                T.assertEqual(#conv, 2, "two-way BNet conversation")
                T.assertFalse(conv[1].isOutgoing, "first message incoming")
                T.assertTrue(conv[2].isOutgoing, "second message outgoing")

                -- Appears in unified GetDMThreads even without any character whispers
                ns.Store.IncrementUnread("bnet:alex#1234")
                local dms = ns.Store.GetDMThreads()
                T.assertEqual(#dms, 1, "BNet thread appears in GetDMThreads")
                T.assertTrue(dms[1].isBNet == true, "flagged isBNet")
                T.assertEqual(dms[1].unread, 1, "unread badge count")

                -- Dismissing hides thread and clears BNet unread, then new whisper restores it
                ns.Store.DismissDM("bnet:alex#1234")
                T.assertEqual(#ns.Store.GetDMThreads(), 0, "dismissed BNet DM hidden")
                T.assertEqual(ns.Store.GetUnread("bnet:alex#1234"), 0, "BNet unread cleared on dismiss")

                Mock.SetState({ now = Mock.GetState().now + 5 })
                ns.Store.RecordBNetMessage("alex#1234", "Alex", "Alex#1234", 42, "inviting now", false, 703)
                T.assertEqual(#ns.Store.GetDMThreads(), 1, "BNet DM restored on new whisper")

                -- Account-wide: switching alts still shows Battle.net DM threads
                Mock.SetState({
                    playerName = "Altchar",
                    playerFullName = "Altchar",
                    playerGuid = "Player-1001-0000ALT9",
                })
                local altNS = Mock.LoadYapperCore()
                altNS.Store.Init()
                T.assertEqual(#altNS.Store.GetDMThreads(), 1, "alt sees account-wide BNet DM thread")
                T.assertEqual(#altNS.Store.GetBNetConversation("alex#1234"), 3, "alt sees full BNet conversation")
            end,
        },
        {
            name = "ClearAllChatVisibleUnread clears unmuted channels, DMs, and parties while preserving BNet and muted channels",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                ns.Store.ToggleChatChannelMuted("Trade (Services)")
                ns.Store.IncrementUnread("channel:General")
                ns.Store.IncrementUnread("channel:Trade")
                ns.Store.IncrementUnread("channel:Trade (Services)")
                ns.Store.IncrementUnread("dm:Borin Ironbrook-Camelot")
                ns.Store.IncrementUnread("party:123")
                ns.Store.IncrementUnread("bnet:alex#1234")

                ns.Store.ClearAllChatVisibleUnread()

                T.assertEqual(ns.Store.GetUnread("channel:General"), 0, "unmuted General cleared")
                T.assertEqual(ns.Store.GetUnread("channel:Trade"), 0, "unmuted Trade cleared")
                T.assertEqual(ns.Store.GetUnread("dm:Borin Ironbrook-Camelot"), 0, "character DM cleared")
                T.assertEqual(ns.Store.GetUnread("party:123"), 0, "party cleared")
                T.assertEqual(ns.Store.GetUnread("channel:Trade (Services)"), 1, "chat-muted channel preserved")
                T.assertEqual(ns.Store.GetUnread("bnet:alex#1234"), 1, "BNet DM preserved")
                T.assertFalse(ns.Store.IsChannelMuted("Trade (Services)"), "chat mute does not affect Analytics mute")
            end,
        },
    })
end
