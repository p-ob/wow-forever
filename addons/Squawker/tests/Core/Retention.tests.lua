---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Core/Retention", {
        {
            name = "RecountStoredMessages reconciles drifted db.totalMessages across players",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                ns.Store.RecordMessage("msg 1", "Alice-Camelot", "General", "General - Durotar", "Player-1001-0000A1", 1)
                ns.Store.RecordMessage("msg 2", "Alice-Camelot", "General", "General - Durotar", "Player-1001-0000A1", 2)
                ns.Store.RecordMessage("msg 3", "Borin-Camelot", "Trade", "Trade - City", "Player-1001-0000B1", 3)

                local db = ns.Store.GetDB()
                T.assertEqual(db.totalMessages, 3, "initial totalMessages is 3")
                db.totalMessages = 999
                ns.Store.RecountStoredMessages()
                T.assertEqual(db.totalMessages, 3, "RecountStoredMessages restores exact count")
            end,
        },
        {
            name = "PruneOldDailyBuckets retains recent days and drops stale daily entries",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                ns.Store.RecordMessage("recent", "Alice-Camelot", "General", "General - Durotar", "Player-1001-0000A1", 10)
                local alice = ns.Store.GetPlayer("Alice-Camelot")
                local todayKey = ns.Util.GetDayKey(Mock.GetState().now)
                local oldKey = ns.Util.GetDayKey(Mock.GetState().now - (ns.Config.DAILY_RETENTION_DAYS + 5) * 86400)
                alice.daily[oldKey] = { total = 4, words = 10, channels = {} }

                ns.Store.PruneOldDailyBuckets()
                T.assertNotNil(alice.daily[todayKey], "today bucket retained")
                T.assertNil(alice.daily[oldKey], "stale bucket older than retention window pruned")
            end,
        },
        {
            name = "PrunePlayerMessages evicts oldest public messages first and protects whispers until necessary",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                -- Record 2 whispers (oldest) + 3 public messages (newer)
                ns.Store.RecordMessage("dm 1", "Alice-Camelot", "Whisper", "Whisper", "Player-1001-0000A1", 101)
                Mock.AdvanceTime(1)
                ns.Store.RecordMessage("dm 2", "Alice-Camelot", "Whisper", "Whisper", "Player-1001-0000A1", 102)
                Mock.AdvanceTime(1)
                ns.Store.RecordMessage("pub 1", "Alice-Camelot", "General", "General - Durotar", "Player-1001-0000A1", 103)
                Mock.AdvanceTime(1)
                ns.Store.RecordMessage("pub 2", "Alice-Camelot", "General", "General - Durotar", "Player-1001-0000A1", 104)
                Mock.AdvanceTime(1)
                ns.Store.RecordMessage("pub 3", "Alice-Camelot", "General", "General - Durotar", "Player-1001-0000A1", 105)

                local alice = ns.Store.GetPlayer("Alice-Camelot")
                ns.Store.PrunePlayerMessages(alice, 3)

                T.assertEqual(#alice.messages, 3, "capped to 3 messages")
                T.assertEqual(alice.messages[1].m, "dm 1", "oldest whisper protected")
                T.assertEqual(alice.messages[2].m, "dm 2", "second whisper protected")
                T.assertEqual(alice.messages[3].m, "pub 3", "newest public message kept while older pub 1/2 evicted")
                T.assertEqual(ns.Store.GetDB().totalMessages, 3, "db.totalMessages decremented accurately")

                -- Capping below whisper count evicts oldest whisper as fallback
                ns.Store.PrunePlayerMessages(alice, 1)
                T.assertEqual(#alice.messages, 1, "capped to 1 message")
                T.assertEqual(alice.messages[1].m, "dm 2", "newest whisper kept when public messages exhausted")
                T.assertEqual(ns.Store.GetDB().totalMessages, 1, "db.totalMessages updated to 1")
            end,
        },
        {
            name = "PruneGlobalMessageCap incremental path (excess <= 50) evicts oldest public messages across players before whispers",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                -- Alice has an old whisper (t+0) and a newer public message (t+30)
                ns.Store.RecordMessage("old dm", "Alice-Camelot", "Whisper", "Whisper", "Player-1001-0000A1", 201)
                Mock.AdvanceTime(10)
                -- Borin has two older public messages (t+10, t+20)
                ns.Store.RecordMessage("borin pub 1", "Borin-Camelot", "General", "General - Durotar", "Player-1001-0000B1", 202)
                Mock.AdvanceTime(10)
                ns.Store.RecordMessage("borin pub 2", "Borin-Camelot", "General", "General - Durotar", "Player-1001-0000B1", 203)
                Mock.AdvanceTime(10)
                ns.Store.RecordMessage("alice pub 1", "Alice-Camelot", "General", "General - Durotar", "Player-1001-0000A1", 204)

                local db = ns.Store.GetDB()
                db.config.maxTotalMessages = 2
                ns.Store.PruneGlobalMessageCap()

                T.assertEqual(db.totalMessages, 2, "trimmed to global cap of 2")
                local alice = ns.Store.GetPlayer("Alice-Camelot")
                local borin = ns.Store.GetPlayer("Borin-Camelot")
                T.assertEqual(#borin.messages, 0, "Borin's 2 oldest public messages evicted first")
                T.assertEqual(#alice.messages, 2, "Alice retains whisper + newest public message")
                T.assertEqual(alice.messages[1].m, "old dm", "older whisper protected over newer public chatter")
                T.assertEqual(alice.messages[2].m, "alice pub 1", "newest public message retained")
            end,
        },
        {
            name = "PruneGlobalMessageCap bulk path (excess > 50) trims efficiently while protecting whispers",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                -- 5 whispers (oldest timestamps) + 80 public messages across 2 players
                for i = 1, 5 do
                    Mock.AdvanceTime(1)
                    ns.Store.RecordMessage("dm " .. i, "Alice-Camelot", "Whisper", "Whisper", "Player-1001-0000A1", 300 + i)
                end
                for i = 1, 40 do
                    Mock.AdvanceTime(1)
                    ns.Store.RecordMessage("a pub " .. i, "Alice-Camelot", "General", "General - Durotar", "Player-1001-0000A1", 400 + i)
                    Mock.AdvanceTime(1)
                    ns.Store.RecordMessage("b pub " .. i, "Borin-Camelot", "Trade", "Trade - City", "Player-1001-0000B1", 500 + i)
                end

                local db = ns.Store.GetDB()
                T.assertEqual(db.totalMessages, 85, "85 messages stored before bulk prune")

                -- Excess = 85 - 15 = 70 (> 50, hits bulk O(N log N) path)
                db.config.maxTotalMessages = 15
                ns.Store.PruneGlobalMessageCap()

                T.assertEqual(db.totalMessages, 15, "bulk prune trims exactly to 15")
                local dmConv = ns.Store.GetDMConversation("Alice-Camelot")
                T.assertEqual(#dmConv, 5, "all 5 older whispers survived bulk prune")

                -- Verify the remaining 10 public messages are the 10 newest ones (a pub 36..40, b pub 36..40)
                local alice = ns.Store.GetPlayer("Alice-Camelot")
                local borin = ns.Store.GetPlayer("Borin-Camelot")
                T.assertEqual(#alice.messages, 10, "Alice has 5 whispers + 5 newest public")
                T.assertEqual(#borin.messages, 5, "Borin has 5 newest public")
                T.assertEqual(borin.messages[1].m, "b pub 36", "Borin oldest surviving public is #36")
                T.assertEqual(borin.messages[5].m, "b pub 40", "Borin newest surviving public is #40")
            end,
        },
        {
            name = "PruneInactivePlayers removes stale low-count passersby while protecting active, whisper, BNet, and high-count players (#97)",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                local now = Mock.GetState().now
                local staleTs = now - (120 * 86400)
                local db = ns.Store.GetDB()

                -- Stale low-count passerby with 0 stored messages -> should be pruned
                db.players["Passerby-Camelot"] = {
                    name = "Passerby",
                    total = 2,
                    lastSeen = staleTs,
                    channels = {},
                    messages = {},
                }
                -- Stale high-count chatter -> kept for all-time leaderboards
                db.players["Veteran-Camelot"] = {
                    name = "Veteran",
                    total = 25,
                    lastSeen = staleTs,
                    channels = {},
                    messages = {},
                }
                -- Stale low-count player who still has a stored message -> kept
                db.players["HasMsg-Camelot"] = {
                    name = "HasMsg",
                    total = 1,
                    lastSeen = staleTs,
                    channels = {},
                    messages = { { t = staleTs, c = 1, m = "hello" } },
                }
                -- Stale BNet-linked player -> kept
                db.players["BNetPal-Camelot"] = {
                    name = "BNetPal",
                    total = 1,
                    lastSeen = staleTs,
                    bnetKey = "pal#1234",
                    channels = {},
                    messages = {},
                }
                -- Recent low-count player -> kept
                db.players["Recent-Camelot"] = {
                    name = "Recent",
                    total = 1,
                    lastSeen = now - 3600,
                    channels = {},
                    messages = {},
                }
                -- Stale low-count outgoing whisper recipient (referenced via sender m.to) -> kept
                db.channels[1] = "Whisper"
                db.channelToId["Whisper"] = 1
                db.players["Aria-Camelot"] = {
                    name = "Aria",
                    total = 2,
                    lastSeen = now,
                    channels = { [1] = 2 },
                    messages = {
                        { t = staleTs, c = 1, to = "WhisperTarget-Camelot", m = "hey there" },
                        { t = staleTs, c = 1, m = "[To LegacyPal] old dm" },
                    },
                }
                db.players["WhisperTarget-Camelot"] = {
                    name = "WhisperTarget",
                    total = 0,
                    lastSeen = staleTs,
                    channels = {},
                    messages = {},
                }
                db.players["LegacyPal-Camelot"] = {
                    name = "LegacyPal",
                    total = 0,
                    lastSeen = staleTs,
                    channels = {},
                    messages = {},
                }

                local removed = ns.Store.PruneInactivePlayers(90, 3)
                T.assertEqual(removed, 1, "only stale low-count passerby pruned")
                T.assertNil(db.players["Passerby-Camelot"], "Passerby removed")
                T.assertNotNil(db.players["Veteran-Camelot"], "Veteran preserved")
                T.assertNotNil(db.players["HasMsg-Camelot"], "player with stored messages preserved")
                T.assertNotNil(db.players["BNetPal-Camelot"], "BNet-linked player preserved")
                T.assertNotNil(db.players["Recent-Camelot"], "recent player preserved")
                T.assertNotNil(db.players["WhisperTarget-Camelot"], "outgoing m.to whisper recipient preserved")
                T.assertNotNil(db.players["LegacyPal-Camelot"], "legacy [To Name] whisper recipient preserved")
            end,
        },
        {
            name = "playersWithMessages index tracks message-bearing players and clears when emptied (#97)",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                ns.Store.RecordMessage("msg 1", "Alice-Camelot", "General", "General - Durotar", "Player-1001-0000A1", 601)
                Mock.AdvanceTime(1)
                ns.Store.RecordMessage("msg 2", "Borin-Camelot", "General", "General - Durotar", "Player-1001-0000B1", 602)

                local idx = ns.Store.GetPlayersWithMessages()
                T.assertTrue(idx["Alice-Camelot"] == true, "Alice indexed")
                T.assertTrue(idx["Borin-Camelot"] == true, "Borin indexed")

                local db = ns.Store.GetDB()
                db.config.maxTotalMessages = 1
                ns.Store.PruneGlobalMessageCap()

                T.assertNil(idx["Alice-Camelot"], "Alice removed from index once her messages are evicted")
                T.assertTrue(idx["Borin-Camelot"] == true, "Borin remains indexed")
            end,
        },
    })
end
