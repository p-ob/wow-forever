---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/Store", {
        {
            name = "Per-character scoping isolates DMs while sharing public channels across alts",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                local mainGuid = Mock.GetState().playerGuid
                Mock.SetGuidInfo("Player-1001-0000CCCC", "Priest", "PRIEST", "Undead", "Scourge", 3, "Mira Lightwell", "Camelot")

                -- Main character receives whisper, sends whisper, and sees Trade
                ns.Store.RecordMessage("hey main", "Mira Lightwell-Camelot", "Whisper", "Whisper", "Player-1001-0000CCCC", 301)
                ns.Store.RecordMessage("[To Mira Lightwell] yo!", "Aria Thornfield-Camelot", "Whisper", "Whisper", mainGuid, 302, "Mira Lightwell-Camelot")
                ns.Store.RecordMessage("WTS Lionheart", "Mira Lightwell-Camelot", "Trade", "Trade - City", "Player-1001-0000CCCC", 303)

                T.assertEqual(#ns.Store.GetDMThreads(), 1, "main sees 1 DM thread")
                T.assertEqual(#ns.Store.GetDMConversation("Mira Lightwell-Camelot"), 2, "main sees 2-way DM")

                -- Switch to Alt character on same account/SquawkerDB
                Mock.SetState({
                    playerName = "Altchar",
                    playerFullName = "Altchar",
                    playerGuid = "Player-1001-0000ALT1",
                })
                local altNS = Mock.LoadSquawkerCore()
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
                local ns = Mock.LoadSquawkerCore()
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
                local ns = Mock.LoadSquawkerCore()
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
                local altNS = Mock.LoadSquawkerCore()
                altNS.Store.Init()
                T.assertEqual(#altNS.Store.GetDMThreads(), 1, "alt sees account-wide BNet DM thread")
                T.assertEqual(#altNS.Store.GetBNetConversation("alex#1234"), 3, "alt sees full BNet conversation")
            end,
        },
        {
            name = "ClearAllChatVisibleUnread clears unmuted channels, DMs, BNet DMs, and parties while preserving muted channels",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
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
                T.assertEqual(ns.Store.GetUnread("bnet:alex#1234"), 0, "BNet DM cleared when visible in All Chat")
                T.assertEqual(ns.Store.GetUnread("channel:Trade (Services)"), 1, "chat-muted channel preserved")
                T.assertFalse(ns.Store.IsChannelMuted("Trade (Services)"), "chat mute does not affect Analytics mute")

                -- GetAllBNetMessages returns chronological messages across owned BNet threads with search filtering
                ns.Store.RecordBNetMessage("alex#1234", "Alex", "alex#1234", 42, "heading to Onyxia", false, 5001)
                ns.Store.RecordBNetMessage("elara#9999", "Elara", "elara#9999", 43, "need a tank?", false, 5002)
                local allBNet = ns.Store.GetAllBNetMessages()
                T.assertEqual(#allBNet, 2, "returns all owned BNet messages")
                local filteredBNet = ns.Store.GetAllBNetMessages("onyxia")
                T.assertEqual(#filteredBNet, 1, "filters BNet messages by body")
                T.assertEqual(filteredBNet[1].bnetKey, "alex#1234", "matched correct BNet thread")
                local excludedBNet = ns.Store.GetAllBNetMessages("-onyxia")
                T.assertEqual(#excludedBNet, 1, "negative exclusion rejects matching BNet body even when displayName lacks term")
                T.assertEqual(excludedBNet[1].bnetKey, "elara#9999", "only non-excluded BNet message remains")
                T.assertTrue((ns.Util.GetEventSeq(allBNet[1].msg) or 0) > 0, "RecordBNetMessage stamps eventSeq for same-second ordering")
                T.assertTrue((ns.Util.GetEventSeq(allBNet[2].msg) or 0) > (ns.Util.GetEventSeq(allBNet[1].msg) or 0), "later BNet message has higher eventSeq")
            end,
        },
        {
            name = "RecordSystemMessage stores skill ups and emotes per character without polluting Analytics",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                Mock.SetGuidInfo("Player-1001-0000EMOT", "Warrior", "WARRIOR", "Human", "Human", 2, "Garrick", "Camelot")

                local okSkill, tidSkill, selfSkill = ns.Store.RecordSystemMessage("skill", "Your skill in Mining has increased to 125.", "", nil, 801)
                T.assertTrue(okSkill, "skill up recorded")
                T.assertEqual(tidSkill, "channel:System", "routed to channel:System")
                T.assertFalse(selfSkill, "skill up marked non-self for unread tracking")

                -- Duplicate lineID skipped
                local dupOk = ns.Store.RecordSystemMessage("skill", "Your skill in Mining has increased to 125.", "", nil, 801)
                T.assertFalse(dupOk, "duplicate system lineID skipped")

                local okEmote, tidEmote, selfEmote = ns.Store.RecordSystemMessage("emote", "waves excitedly.", "Garrick-Camelot", "Player-1001-0000EMOT", 802)
                T.assertTrue(okEmote, "custom emote recorded")
                T.assertEqual(tidEmote, "channel:System", "emote routed to channel:System")
                T.assertFalse(selfEmote, "other player's emote not self")

                local okTextEmote, _, selfTextEmote = ns.Store.RecordSystemMessage("text_emote", "You dance with joy.", "Aria Thornfield-Camelot", Mock.GetState().playerGuid, 803)
                T.assertTrue(okTextEmote, "text emote recorded")
                T.assertTrue(selfTextEmote, "own emote marked self")

                local msgs = ns.Store.GetSystemMessages()
                T.assertEqual(#msgs, 3, "3 system messages stored")
                T.assertEqual(msgs[1].kind, "skill", "first is skill")
                T.assertNil(msgs[1].senderKey, "skill has no senderKey")
                T.assertEqual(msgs[2].kind, "emote", "second is emote")
                T.assertEqual(msgs[2].senderKey, "Garrick-Camelot", "emote senderKey normalized")
                T.assertEqual(msgs[2].senderClass, "WARRIOR", "emote class resolved from GUID")
                T.assertEqual(msgs[3].kind, "text_emote", "third is text_emote")

                -- Search filtering matches message text or sender name
                T.assertEqual(#ns.Store.GetSystemMessages("mining"), 1, "search matches skill text")
                T.assertEqual(#ns.Store.GetSystemMessages("garrick"), 1, "search matches emote sender")

                -- Must NOT pollute db.players or Analytics leaderboard
                T.assertNil(ns.Store.GetPlayer("Garrick-Camelot"), "emote sender not added to db.players")
                local lb, grandTotal = ns.Store.GetLeaderboard("all")
                T.assertEqual(#lb, 0, "leaderboard unaffected by system messages")
                T.assertEqual(grandTotal, 0, "grandTotal unaffected by system messages")

                -- Per-character scoping: alt does not see main's system messages
                Mock.SetState({
                    playerName = "Altchar",
                    playerFullName = "Altchar",
                    playerGuid = "Player-1001-0000ALT2",
                })
                local altNS = Mock.LoadSquawkerCore()
                altNS.Store.Init()
                T.assertEqual(#altNS.Store.GetSystemMessages(), 0, "alt does not see main's system messages")
            end,
        },
        {
            name = "RecordSystemMessage enforces MAX_SYSTEM_MESSAGES cap",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                local cap = ns.Config.MAX_SYSTEM_MESSAGES
                for i = 1, cap + 15 do
                    ns.Store.RecordSystemMessage("skill", "Skill " .. i, "", nil, 9000 + i)
                end

                local msgs = ns.Store.GetSystemMessages()
                T.assertEqual(#msgs, cap, "capped at MAX_SYSTEM_MESSAGES")
                T.assertEqual(msgs[1].m, "Skill 16", "oldest entries evicted first")
                T.assertEqual(msgs[#msgs].m, "Skill " .. (cap + 15), "newest entry preserved")
            end,
        },
        {
            name = "Guild and Officer messages are scoped per character so alts in different guilds do not mix history",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                ns.Store.RecordMessage("guild raid at 8", "Borin-Camelot", "Guild", "Guild", "Player-1001-0000BBBB", 701)
                ns.Store.RecordMessage("officer loot note", "Borin-Camelot", "Officer", "Officer", "Player-1001-0000BBBB", 702)

                local guildId = ns.Store.GetChannelId("Guild")
                local officerId = ns.Store.GetChannelId("Officer")
                T.assertEqual(#ns.Store.GetFeed("all", guildId), 1, "main sees own Guild message")
                T.assertEqual(#ns.Store.GetFeed("all", officerId), 1, "main sees own Officer message")

                -- Switch to alt character on same realm
                Mock.SetState({ playerName = "Vex", playerFullName = "Vex", playerGuid = "Player-1001-0000ALT2" })
                local altNS = Mock.LoadSquawkerCore()
                altNS.Store.Init()
                T.assertEqual(#altNS.Store.GetFeed("all", guildId), 0, "alt does not see main's Guild messages")
                T.assertEqual(#altNS.Store.GetFeed("all", officerId), 0, "alt does not see main's Officer messages")
            end,
        },
        {
            name = "RecordDMStatusReply merges AFK/DND auto-replies into DM conversation without polluting Analytics",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                local ok1, tid1 = ns.Store.RecordDMStatusReply("AFK", "Borin-Camelot", "grabbing coffee", "Player-1001-0000BBBB", 910)
                T.assertTrue(ok1, "AFK reply recorded")
                T.assertEqual(tid1, "dm:Borin-Camelot", "returns dm thread id")

                -- Duplicate lineID ignored
                local okDup = ns.Store.RecordDMStatusReply("AFK", "Borin-Camelot", "grabbing coffee", "Player-1001-0000BBBB", 910)
                T.assertFalse(okDup, "duplicate lineID ignored")

                -- Empty DND text falls back to default label
                local ok2 = ns.Store.RecordDMStatusReply("DND", "Borin-Camelot", "", "Player-1001-0000BBBB", 911)
                T.assertTrue(ok2, "DND reply recorded")

                local dm = ns.Store.GetDMConversation("Borin-Camelot")
                T.assertEqual(#dm, 2, "both status replies appear in DM conversation")
                T.assertEqual(dm[1].statusKind, "AFK", "first is AFK")
                T.assertEqual(dm[1].m, "grabbing coffee", "AFK text preserved")
                T.assertEqual(dm[2].statusKind, "DND", "second is DND")
                T.assertEqual(dm[2].m, "Do Not Disturb", "empty DND gets default text")

                -- Does not pollute Analytics
                T.assertEqual(#ns.Store.GetLeaderboard("all", "msgs"), 0, "AFK/DND replies do not pollute Analytics")

                -- Cleared on session reset
                ns.Store.ResetSession()
                T.assertEqual(#ns.Store.GetDMConversation("Borin-Camelot"), 0, "status replies clear on session reset")
            end,
        },
        {
            name = "GetFeed supports -word search exclusions while filter keywords never affect Analytics",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                ns.Store.SetFilterKeywords("boost, gdkp")
                ns.Store.RecordMessage("WTS Mara boost cheap!", "Spammer-Camelot", "Trade", "2. Trade - City", "Player-1001-0000SPAM", 981)
                ns.Store.RecordMessage("LF1M tank UBRS", "Tanker-Camelot", "LFG", "4. LookingForGroup", "Player-1001-0000TANK", 982)

                -- Analytics is completely untouched by chat filter keywords
                local board = ns.Store.GetLeaderboard("all", nil, nil, "msgs")
                T.assertEqual(#board, 2, "Analytics still counts filtered public messages")

                -- Ad-hoc -word exclusion in GetFeed
                local filtered = ns.Store.GetFeed("all", nil, nil, nil, "-boost")
                T.assertEqual(#filtered, 1, "-boost excludes boost message from feed")
                T.assertEqual(filtered[1].m, "LF1M tank UBRS", "non-matching message kept")

                local filteredLimited = ns.Store.GetFeed("all", nil, nil, nil, "-boost", 10)
                T.assertEqual(#filteredLimited, 1, "limited reverse-scan GetFeed also respects -boost")

                -- System and Combat message queries also respect -word exclusions
                ns.Store.RecordSystemMessage("system", "You receive loot: [Linen Cloth].", "", nil, 983)
                ns.Store.RecordSystemMessage("system", "Boost spam notice", "", nil, 984)
                local sysFiltered = ns.Store.GetSystemMessages("-boost")
                T.assertEqual(#sysFiltered, 1, "GetSystemMessages excludes -boost without dropping ordinary notices")
                T.assertTrue(sysFiltered[1].m:find("Linen Cloth", 1, true) ~= nil, "ordinary System notice preserved")

                ns.Store.RecordCombatMessage("xp", "Defias Pillager dies, you gain 320 experience.", 985)
                ns.Store.RecordCombatMessage("honor", "You gain 50 honor.", 986)
                local combatFiltered = ns.Store.GetCombatMessages("-honor")
                T.assertEqual(#combatFiltered, 1, "GetCombatMessages excludes -honor")
                T.assertTrue(combatFiltered[1].m:find("320 experience", 1, true) ~= nil, "XP notice preserved")
            end,
        },
        {
            name = "GetAllBNetMessages honors optional limit and preserves chronological order across threads",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                local db = ns.Store.GetDB()
                db.bnetThreads = {
                    ["alice#1111"] = {
                        name = "Alice",
                        messages = {
                            { t = 100, m = "a1", isOutgoing = false },
                            { t = 300, m = "a2", isOutgoing = true },
                            { t = 500, m = "a3", isOutgoing = false },
                        },
                    },
                    ["bob#2222"] = {
                        name = "Bob",
                        messages = {
                            { t = 200, m = "b1", isOutgoing = false },
                            { t = 400, m = "b2", isOutgoing = true },
                        },
                    },
                }

                local limited = ns.Store.GetAllBNetMessages("", 3)
                T.assertEqual(#limited, 3, "limit caps returned Battle.net messages to newest 3")
                T.assertEqual(limited[1].m, "a2", "1st newest-3 message is chronological")
                T.assertEqual(limited[2].m, "b2", "2nd newest-3 message is chronological")
                T.assertEqual(limited[3].m, "a3", "3rd newest-3 message is newest")
            end,
        },
    })
end
