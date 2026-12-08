---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Analytics/Store", {
        {
            name = "Excludes current player from Yap Meter queries and FindPlayer",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                local selfGuid = Mock.GetState().playerGuid
                Mock.SetGuidInfo("Player-1001-0000BBBB", "Hunter", "HUNTER", "Orc", "Orc", 2, "Borin Ironbrook", "Camelot")

                ns.Store.RecordMessage("my own message", "Aria Thornfield-Camelot", "General", "General - Durotar", selfGuid, 101)
                ns.Store.RecordMessage("hello world", "Borin Ironbrook-Camelot", "General", "General - Durotar", "Player-1001-0000BBBB", 102)

                local entries, total = ns.Store.GetLeaderboard("all")
                T.assertEqual(#entries, 1, "only other player in leaderboard")
                T.assertEqual(total, 1, "grand total excludes self")
                T.assertEqual(entries[1].name, "Borin Ironbrook", "other player name")

                local zones, zTotal = ns.Store.GetZonesBreakdown("all")
                T.assertEqual(#zones, 1, "zone recorded")
                T.assertEqual(zTotal, 1, "zone total excludes self")

                local foundKey = ns.Store.FindPlayer("Aria")
                T.assertNil(foundKey, "FindPlayer excludes self")
            end,
        },
        {
            name = "GetLeaderboard supports sort modes (msgs, words, recent), timeframes, and muted channel exclusion",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                local baseNow = Mock.GetState().now
                Mock.SetGuidInfo("Player-1001-0000AAAA1", "Mage", "MAGE", "Human", "Human", 3, "Verbose", "Camelot")
                Mock.SetGuidInfo("Player-1001-0000BBBB2", "Warrior", "WARRIOR", "Orc", "Orc", 2, "Spammer", "Camelot")

                -- Verbose sends 1 long message (10 words) later
                Mock.SetState({ now = baseNow + 10 })
                ns.Store.RecordMessage("hi", "Spammer-Camelot", "General", "General - Durotar", "Player-1001-0000BBBB2", 1)
                Mock.SetState({ now = baseNow + 20 })
                ns.Store.RecordMessage("yo", "Spammer-Camelot", "Trade", "Trade - City", "Player-1001-0000BBBB2", 2)
                Mock.SetState({ now = baseNow + 30 })
                ns.Store.RecordMessage("one two three four five six seven eight nine ten", "Verbose-Camelot", "General", "General - Elwynn", "Player-1001-0000AAAA1", 3)

                -- Sort by msgs: Spammer (2) > Verbose (1)
                local byMsgs, total = ns.Store.GetLeaderboard("all", nil, nil, "msgs")
                T.assertEqual(total, 3, "grand total 3")
                T.assertEqual(byMsgs[1].name, "Spammer", "msgs sort puts Spammer first")

                -- Sort by words: Verbose (10) > Spammer (2)
                local byWords = ns.Store.GetLeaderboard("all", nil, nil, "words")
                T.assertEqual(byWords[1].name, "Verbose", "words sort puts Verbose first")
                T.assertEqual(byWords[1].periodWords, 10, "periodWords counted accurately")

                -- Sort by recent: Verbose (t+30) > Spammer (t+20)
                local byRecent = ns.Store.GetLeaderboard("all", nil, nil, "recent")
                T.assertEqual(byRecent[1].name, "Verbose", "recent sort puts Verbose first")

                -- Muting Trade reduces Spammer from 2 to 1 in unfiltered leaderboard and GetMessageTotals
                ns.Store.ToggleChannelMuted("Trade")
                local mutedBoard, mutedTotal = ns.Store.GetLeaderboard("all", nil, nil, "msgs")
                T.assertEqual(mutedTotal, 2, "muted Trade excluded from grand total")
                T.assertEqual(mutedBoard[1].count, 1, "Spammer Trade message excluded")
                local sessTotal, allTotal = ns.Store.GetMessageTotals()
                T.assertEqual(sessTotal, 2, "GetMessageTotals session excludes muted Trade")
                T.assertEqual(allTotal, 2, "GetMessageTotals all-time excludes muted Trade")

                -- Explicit channel filter still shows Trade even when muted
                local tradeId = ns.Store.GetChannelId("Trade")
                local tradeBoard, tradeTotal = ns.Store.GetLeaderboard("all", tradeId)
                T.assertEqual(tradeTotal, 1, "explicit channel filter overrides mute")
                T.assertEqual(tradeBoard[1].name, "Spammer", "Spammer shown in Trade filter")
            end,
        },
        {
            name = "Breakdowns, ComputeFactionSplit, GetChannelsSorted, and FindPlayer priority work accurately",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                Mock.SetGuidInfo("Player-1001-0000A1", "Paladin", "PALADIN", "Human", "Human", 2, "Al", "Camelot")
                Mock.SetGuidInfo("Player-1001-0000A2", "Priest", "PRIEST", "Dwarf", "Dwarf", 3, "Alice", "Camelot")
                Mock.SetGuidInfo("Player-1001-0000H1", "Shaman", "SHAMAN", "Orc", "Orc", 2, "Malice", "Camelot")

                ns.Store.RecordMessage("msg1", "Al-Camelot", "General", "General - Elwynn", "Player-1001-0000A1", 11)
                ns.Store.RecordMessage("msg2", "Alice-Camelot", "Trade", "Trade - City", "Player-1001-0000A2", 12)
                ns.Store.RecordMessage("msg3", "Alice-Camelot", "Trade", "Trade - City", "Player-1001-0000A2", 13)
                ns.Store.RecordMessage("msg4", "Malice-Camelot", "General", "General - Durotar", "Player-1001-0000H1", 14)

                -- ComputeFactionSplit: 3 Alliance, 1 Horde
                local entries = ns.Store.GetLeaderboard("all")
                local split = ns.Store.ComputeFactionSplit(entries)
                T.assertEqual(split.alliance, 3, "3 Alliance messages")
                T.assertEqual(split.horde, 1, "1 Horde message")
                T.assertEqual(split.total, 4, "4 total messages")

                -- GetChannelsSorted: General (2) and Trade (2), alphabetical tie-break
                local chans = ns.Store.GetChannelsSorted()
                T.assertEqual(#chans, 2, "2 active channels")
                T.assertEqual(chans[1].name, "General", "General first on tie-break")
                T.assertEqual(chans[2].name, "Trade", "Trade second on tie-break")

                -- Player channel & zone breakdown
                local aliceChans = ns.Store.GetPlayerChannelBreakdown("Alice-Camelot", "all")
                T.assertEqual(#aliceChans, 1, "Alice spoke in 1 channel")
                T.assertEqual(aliceChans[1].name, "Trade", "Alice channel is Trade")
                T.assertEqual(aliceChans[1].count, 2, "Alice sent 2 Trade messages")

                local aliceZones = ns.Store.GetPlayerZoneBreakdown("Alice-Camelot", "all")
                T.assertEqual(aliceZones[1].name, "Capital City", "Alice zone normalized to Capital City")

                -- FindPlayer priority: exact > prefix > substring
                local kExact = ns.Store.FindPlayer("al")
                T.assertEqual(kExact, "Al-Camelot", "exact match wins over prefix Alice")
                local kPrefix = ns.Store.FindPlayer("ali")
                T.assertEqual(kPrefix, "Alice-Camelot", "prefix match wins over substring Malice")
                local kSub = ns.Store.FindPlayer("lic")
                T.assertTrue(kSub == "Alice-Camelot" or kSub == "Malice-Camelot", "substring match finds player")
                T.assertNil(ns.Store.FindPlayer("   "), "blank query returns nil")
            end,
        },
        {
            name = "GetMessageTotals caches results and invalidates on new messages and mute toggles; GetZonesBreakdown excludes muted-only players (#97)",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                ns.Store.RecordMessage("hi stormwind", "Alice-Camelot", "General", "General - Stormwind City", "Player-1001-0000A1", 1)
                ns.Store.RecordMessage("wts mats", "Borin-Camelot", "Trade", "Trade - City", "Player-1001-0000B1", 2)

                local s1, a1 = ns.Store.GetMessageTotals()
                T.assertEqual(s1, 2, "initial sessionTotal=2")
                T.assertEqual(a1, 2, "initial allTotal=2")

                -- Second call returns cached values
                local s2, a2 = ns.Store.GetMessageTotals()
                T.assertEqual(s2, 2, "cached sessionTotal=2")
                T.assertEqual(a2, 2, "cached allTotal=2")

                -- Muting Trade invalidates cache and updates totals + zones breakdown
                ns.Store.ToggleChannelMuted("Trade")
                local s3, a3 = ns.Store.GetMessageTotals()
                T.assertEqual(s3, 1, "sessionTotal drops to 1 after muting Trade")
                T.assertEqual(a3, 1, "allTotal drops to 1 after muting Trade")

                local zones, zTotal = ns.Store.GetZonesBreakdown("all")
                T.assertEqual(zTotal, 1, "GetZonesBreakdown excludes Trade-only muted player")
                T.assertEqual(#zones, 1, "only Stormwind City zone included")

                -- Recording a new unmuted message invalidates cache
                ns.Store.RecordMessage("another general msg", "Alice-Camelot", "General", "General - Stormwind City", "Player-1001-0000A1", 3)
                local s4, a4 = ns.Store.GetMessageTotals()
                T.assertEqual(s4, 2, "sessionTotal invalidated and incremented to 2")
                T.assertEqual(a4, 2, "allTotal invalidated and incremented to 2")

                -- Unmuting Trade invalidates cache again
                ns.Store.ToggleChannelMuted("Trade")
                local s5, a5 = ns.Store.GetMessageTotals()
                T.assertEqual(s5, 3, "sessionTotal restored to 3 after unmuting Trade")
                T.assertEqual(a5, 3, "allTotal restored to 3 after unmuting Trade")
            end,
        },
    })
end
