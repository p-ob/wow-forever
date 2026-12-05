---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/Party/LootStore", {
        {
            name = "Parses Need/Greed/Pass rolls, dedupes won+received, filters quality, and tracks ready check",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                Mock.SetUnit("party1", { name = "Borin Ironbrook", class = "HUNTER", guid = "Player-1001-0000BBBB" })
                Mock.SetGuidInfo("Player-1001-0000BBBB", "Hunter", "HUNTER", "Orc", "Orc", 2, "Borin Ironbrook", "Camelot")
                local active = ns.Store.SyncActiveParty("Party-LOOT")
                T.assertTrue(active ~= nil, "active party created")

                local blueItem = "|cff0070dd|Hitem:5194::::::::20:::::::|h[Taskmaster Axe]|h|r"
                local grayItem = "|cff9d9d9d|Hitem:1234::::::::10:::::::|h[Broken Fang]|h|r"

                -- Simulate full group loot roll sequence
                T.assertTrue(ns.Store.RecordPartyLootChat("You have selected Need for: " .. blueItem), "recorded need select")
                T.assertTrue(ns.Store.RecordPartyLootChat("Borin Ironbrook has selected Greed for: " .. blueItem), "recorded greed select")
                T.assertTrue(ns.Store.RecordPartyLootChat("Need Roll - 88 for " .. blueItem .. " by Aria Thornfield"), "recorded need roll")
                T.assertTrue(ns.Store.RecordPartyLootChat("Greed Roll - 42 for " .. blueItem .. " by Borin Ironbrook"), "recorded greed roll")
                T.assertTrue(ns.Store.RecordPartyLootChat("You won: " .. blueItem), "recorded winner")
                -- Immediate redundant "You receive loot:" echo should be deduplicated
                T.assertFalse(ns.Store.RecordPartyLootChat("You receive loot: " .. blueItem .. "."), "deduped receive loot echo")

                -- Direct gray loot
                T.assertTrue(ns.Store.RecordPartyLootChat("Borin Ironbrook receives loot: " .. grayItem .. "x2."), "recorded direct gray loot")

                -- Quality filtering (Uncommon+ = 2 default)
                local uncommonPlus = ns.Store.GetPartyLoot(active.id, 2)
                T.assertEqual(#uncommonPlus, 1, "Uncommon+ filter returns 1 blue drop")

                -- Loot winner tally
                local tally = ns.Store.GetPartyLootTally(active.id, 2)
                T.assertEqual(#tally, 1, "1 winner in Uncommon+ tally")
                T.assertEqual(tally[1].count, 1, "winner won 1 item")
                T.assertEqual(tally[1].needCount, 1, "winner won 1 via Need")
                local allTally = ns.Store.GetPartyLootTally(active.id, 0)
                T.assertEqual(#allTally, 2, "2 winners in All Loot tally")
                T.assertEqual(uncommonPlus[1].itemName, "Taskmaster Axe", "item name parsed")
                T.assertEqual(uncommonPlus[1].quality, 3, "rare quality parsed from hex")
                T.assertEqual(uncommonPlus[1].winnerRollType, "need", "winner roll type")
                T.assertEqual(uncommonPlus[1].winnerRoll, 88, "winner roll value")
                T.assertEqual(#uncommonPlus[1].rolls, 2, "2 participant rolls recorded")
                T.assertTrue(uncommonPlus[1].rolls[1].isWinner == true, "winner sorted first")
                T.assertEqual(uncommonPlus[1].rolls[2].roll, 42, "second roll preserved")

                local allLoot = ns.Store.GetPartyLoot(active.id, 0)
                T.assertEqual(#allLoot, 2, "All Loot filter returns both blue and gray drops")
                T.assertEqual(allLoot[1].quantity, 2, "stack quantity parsed on gray drop")

                -- Ready check tracking
                ns.Store.StartReadyCheck()
                T.assertTrue(ns.Store.IsReadyCheckActive(), "ready check active")
                ns.Store.SetMemberReadyState("party1", true)
                T.assertEqual(ns.Store.GetMemberReadyState("Borin Ironbrook-Camelot"), "ready", "party1 marked ready")
                ns.Store.SetMemberReadyState("party1", false)
                T.assertEqual(ns.Store.GetMemberReadyState("Borin Ironbrook-Camelot"), "notready", "party1 marked notready")
                ns.Store.ClearReadyCheck()
                T.assertNil(ns.Store.GetMemberReadyState("Borin Ironbrook-Camelot"), "ready state cleared")
            end,
        },
        {
            name = "Ignores loot chat when not in a party and handles Pass rolls",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                local greenItem = "|cff1eff00|Hitem:2000::::::::15:::::::|h[Green Boots]|h|r"
                -- Solo: no active party -> ignored
                T.assertFalse(ns.Store.RecordPartyLootChat("You receive loot: " .. greenItem .. "."), "solo loot ignored")

                -- In party: Pass roll recorded
                Mock.SetState({ inGroup = true, zoneName = "Wailing Caverns" })
                local active = ns.Store.SyncActiveParty("Party-PASS")
                T.assertTrue(ns.Store.RecordPartyLootChat("You passed on: " .. greenItem), "pass recorded")
                local items = ns.Store.GetPartyLoot(active.id, 2)
                T.assertEqual(#items, 1, "item entry created from pass")
                T.assertEqual(items[1].rolls[1].rollType, "pass", "rollType is pass")
            end,
        },
        {
            name = "Collapses START_LOOT_ROLL and CHAT_MSG_LOOT into a single row even when hyperlink encodings differ",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                Mock.SetState({ inGroup = true, zoneName = "Thousand Needles" })
                local active = ns.Store.SyncActiveParty("Party-DEDUPE")

                -- GetLootRollItemLink often uses different colon fields / |cnIQ2: than CHAT_MSG_LOOT
                local rollLink = "|cnIQ2:|Hitem:10042::::::::28:::::::|h[Dokebi Gloves]|h|r"
                local chatLink = "|cff1eff00|Hitem:10042::::::::30:::::::|h[Dokebi Gloves]|h|r"

                _G.GetLootRollItemLink = function(rollID)
                    if rollID == 7 then return rollLink end
                    return nil
                end

                T.assertTrue(ns.Store.RecordPartyLootRollStart(7), "recorded START_LOOT_ROLL")
                T.assertTrue(ns.Store.RecordPartyLootChat("Greed Roll - 50 for " .. chatLink .. " by Brigadier Brownbottom"), "recorded greed roll")
                T.assertTrue(ns.Store.RecordPartyLootChat("Brigadier Brownbottom won: " .. chatLink), "recorded winner")

                local items = ns.Store.GetPartyLoot(active.id, 2)
                T.assertEqual(#items, 1, "collapsed into 1 row instead of leaving a duplicate Rolling... row")
                T.assertNil(items[1].pending, "row marked resolved")
                T.assertEqual(items[1].winnerName, "Brigadier Brownbottom", "winner preserved")
                T.assertEqual(items[1].winnerRoll, 50, "winning roll preserved")
            end,
        },
        {
            name = "Quality-aware pruning preserves Rare/Uncommon drops when grey/white trash exceeds MAX_PARTY_LOOT",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                Mock.SetState({ inGroup = true, zoneName = "Razorfen Kraul" })
                local active = ns.Store.SyncActiveParty("Party-RFK")

                local blueLink = "|cff0070dd|Hitem:6687::::::::30:::::::|h[Corpsemaker]|h|r"
                T.assertTrue(ns.Store.RecordPartyLootChat("You won: " .. blueLink), "recorded rare boss drop")

                -- Flood with 220 grey/white trash drops across the rest of the dungeon
                for i = 1, 220 do
                    local trashLink = string.format("|cff9d9d9d|Hitem:%d::::::::30:::::::|h[Trash %d]|h|r", 90000 + i, i)
                    ns.Store.RecordPartyLootChat("Borin receives loot: " .. trashLink)
                end

                local rares = ns.Store.GetPartyLoot(active.id, 3)
                T.assertEqual(#rares, 1, "Rare boss drop survives 220 trash drops")
                T.assertEqual(rares[1].itemName, "Corpsemaker", "Corpsemaker preserved")
                T.assertEqual(#active.loot, 200, "list stays bounded at MAX_PARTY_LOOT")
            end,
        },
    })
end
