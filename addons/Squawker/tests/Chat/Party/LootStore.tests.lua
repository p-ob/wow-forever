---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/Party/LootStore", {
        {
            name = "Parses Need/Greed/Pass rolls, dedupes won+received, filters quality, and tracks ready check",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                Mock.SetUnit("party1", { name = "Borin Ironbrook", class = "HUNTER", guid = "Player-1001-0000BBBB" })
                Mock.SetGuidInfo("Player-1001-0000BBBB", "Hunter", "HUNTER", "Orc", "Orc", 2, "Borin Ironbrook", "Camelot")
                local active = ns.Store.SyncActiveParty("Party-LOOT")
                T.assertTrue(active ~= nil, "active party created")

                local blueItem = "|cff0070dd|Hitem:5194::::::::20:::::::|h[Taskmaster Axe]|h|r"
                local greenItem = "|cff1eff00|Hitem:1235::::::::20:::::::|h[Defias Rapier]|h|r"
                local grayItem = "|cff9d9d9d|Hitem:1234::::::::10:::::::|h[Broken Fang]|h|r"

                -- Simulate full group loot roll sequence
                T.assertTrue(ns.Store.RecordPartyLootChat("You have selected Need for: " .. blueItem), "recorded need select")
                T.assertTrue(ns.Store.RecordPartyLootChat("Borin Ironbrook has selected Greed for: " .. blueItem), "recorded greed select")
                T.assertTrue(ns.Store.RecordPartyLootChat("Need Roll - 88 for " .. blueItem .. " by Aria Thornfield"), "recorded need roll")
                T.assertTrue(ns.Store.RecordPartyLootChat("Greed Roll - 42 for " .. blueItem .. " by Borin Ironbrook"), "recorded greed roll")
                T.assertTrue(ns.Store.RecordPartyLootChat("You won: " .. blueItem), "recorded winner")
                -- Immediate redundant "You receive loot:" echo should be deduplicated
                T.assertFalse(ns.Store.RecordPartyLootChat("You receive loot: " .. blueItem .. "."), "deduped receive loot echo")

                -- Direct gray loot is ignored (< Uncommon); green loot is recorded
                T.assertFalse(ns.Store.RecordPartyLootChat("Borin Ironbrook receives loot: " .. grayItem .. "x2."), "ignores direct gray loot")
                T.assertTrue(ns.Store.RecordPartyLootChat("Borin Ironbrook receives loot: " .. greenItem .. "x2."), "recorded direct green loot")

                -- Quality filtering (Uncommon+ = 2, Rare+ = 3)
                local rarePlus = ns.Store.GetPartyLoot(active.id, 3)
                T.assertEqual(#rarePlus, 1, "Rare+ filter returns 1 blue drop")

                -- Loot winner tally
                local rareTally = ns.Store.GetPartyLootTally(active.id, 3)
                T.assertEqual(#rareTally, 1, "1 winner in Rare+ tally")
                T.assertEqual(rareTally[1].count, 1, "winner won 1 item")
                T.assertEqual(rareTally[1].needCount, 1, "winner won 1 via Need")
                local uncommonTally = ns.Store.GetPartyLootTally(active.id, 2)
                T.assertEqual(#uncommonTally, 2, "2 winners in Uncommon+ tally")
                T.assertEqual(rarePlus[1].itemName, "Taskmaster Axe", "item name parsed")
                T.assertEqual(rarePlus[1].quality, 3, "rare quality parsed from hex")
                T.assertEqual(rarePlus[1].winnerRollType, "need", "winner roll type")
                T.assertEqual(rarePlus[1].winnerRoll, 88, "winner roll value")
                T.assertEqual(#rarePlus[1].rolls, 2, "2 participant rolls recorded")
                T.assertTrue(rarePlus[1].rolls[1].isWinner == true, "winner sorted first")
                T.assertEqual(rarePlus[1].rolls[2].roll, 42, "second roll preserved")

                local uncommonPlus = ns.Store.GetPartyLoot(active.id, 2)
                T.assertEqual(#uncommonPlus, 2, "Uncommon+ filter returns both blue and green drops")
                T.assertEqual(uncommonPlus[1].quantity, 2, "stack quantity parsed on green drop")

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
                local ns = Mock.LoadSquawkerCore()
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
                local ns = Mock.LoadSquawkerCore()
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
            name = "Ignores grey/white loot and uses quality-aware pruning to preserve Rare/Epic drops",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                Mock.SetState({ inGroup = true, zoneName = "Razorfen Kraul" })
                local active = ns.Store.SyncActiveParty("Party-RFK")

                local blueLink = "|cff0070dd|Hitem:6687::::::::30:::::::|h[Corpsemaker]|h|r"
                local whiteLink = "|cffffffff|Hitem:2589::::::::30:::::::|h[Linen Cloth]|h|r"
                local greyLink = "|cff9d9d9d|Hitem:2934::::::::30:::::::|h[Ruined Pelt]|h|r"

                T.assertTrue(ns.Store.RecordPartyLootChat("You won: " .. blueLink), "recorded rare boss drop")
                T.assertFalse(ns.Store.RecordPartyLootChat("Borin receives loot: " .. whiteLink), "ignores common white loot")
                T.assertFalse(ns.Store.RecordPartyLootChat("Borin receives loot: " .. greyLink), "ignores poor grey loot")
                T.assertEqual(#active.loot, 1, "only Uncommon+ stored")

                -- Flood with 220 green drops across a long raid; Rare boss drop still survives
                for i = 1, 220 do
                    local greenLink = string.format("|cff1eff00|Hitem:%d::::::::30:::::::|h[Green Drop %d]|h|r", 90000 + i, i)
                    ns.Store.RecordPartyLootChat("Borin receives loot: " .. greenLink)
                end

                local rares = ns.Store.GetPartyLoot(active.id, 3)
                T.assertEqual(#rares, 1, "Rare boss drop survives 220 green drops")
                T.assertEqual(rares[1].itemName, "Corpsemaker", "Corpsemaker preserved")
                T.assertEqual(#active.loot, 200, "list stays bounded at MAX_PARTY_LOOT")
            end,
        },
        {
            name = "SyncEncounterLootDrop checks secret values before comparing itemHyperlink",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                Mock.SetState({ inGroup = true, zoneName = "Molten Core" })
                ns.Store.SyncActiveParty("Raid-MC")

                -- Simulate a 12.0 secret value whose __eq throws if compared before hasanysecretvalues
                local secretLink = setmetatable({}, {
                    __eq = function() error("cannot compare secret value") end,
                })
                _G.hasanysecretvalues = function(v) return v == secretLink end
                _G.C_LootHistory = {
                    GetSortedInfoForDrop = function()
                        return { itemHyperlink = secretLink }
                    end,
                }

                local ok, updated = pcall(ns.Store.SyncEncounterLootDrop, 663, 1)
                T.assertTrue(ok, "does not throw on secret itemHyperlink")
                T.assertFalse(updated, "returns false for secret itemHyperlink")

                _G.hasanysecretvalues = nil
                _G.C_LootHistory = nil
            end,
        },
        {
            name = "RecordPartyLootChat parses localized Blizzard global strings with reordered positional args (#96)",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                local active = ns.Store.SyncActiveParty("Party-LOC-LOOT")
                local itemLink = "|cff0070dd|Hitem:5194::::::::20:::::::|h[Taskmaster Axe]|h|r"

                _G.LOOT_ROLL_NEED = "%s wuerfelt Bedarf auf: %s"
                _G.LOOT_ROLL_ROLLED_NEED = "%3$s wuerfelt Bedarf (%1$d) fuer %2$s"
                _G.LOOT_ROLL_WON = "%1$s gewinnt: %2$s"
                _G.LOOT_ROLL_ALL_PASSED = "Alle passen auf: %s"
                _G.LOOT_ITEM = "%s erhaelt Beute: %s."

                T.assertTrue(ns.Store.RecordPartyLootChat("Borin wuerfelt Bedarf auf: " .. itemLink), "localized Need selection parsed")
                T.assertTrue(ns.Store.RecordPartyLootChat("Borin wuerfelt Bedarf (96) fuer " .. itemLink), "localized reordered Need roll parsed")
                T.assertTrue(ns.Store.RecordPartyLootChat("Borin gewinnt: " .. itemLink), "localized winner parsed")

                local loot = ns.Store.GetPartyLoot(active.id, 2)
                T.assertEqual(#loot, 1, "single loot entry tracked")
                T.assertEqual(loot[1].winnerName, "Borin", "winner resolved from localized LOOT_ROLL_WON")
                T.assertEqual(loot[1].winnerRoll, 96, "winning roll number resolved from reordered %1$d")
                T.assertEqual(loot[1].winnerRollType, "need", "winning roll type is need")

                local itemLink2 = "|cff1eff00|Hitem:5195::::::::20:::::::|h[Green Boots]|h|r"
                T.assertTrue(ns.Store.RecordPartyLootChat("Alle passen auf: " .. itemLink2), "localized all-passed parsed")

                local itemLink3 = "|cff0070dd|Hitem:5196::::::::20:::::::|h[Blue Helm]|h|r"
                T.assertTrue(ns.Store.RecordPartyLootChat("Kaelen erhaelt Beute: " .. itemLink3 .. "."), "localized direct loot receipt parsed")

                local allLoot = ns.Store.GetPartyLoot(active.id, 2)
                T.assertEqual(#allLoot, 3, "all 3 localized loot entries recorded")

                _G.LOOT_ROLL_NEED = nil
                _G.LOOT_ROLL_ROLLED_NEED = nil
                _G.LOOT_ROLL_WON = nil
                _G.LOOT_ROLL_ALL_PASSED = nil
                _G.LOOT_ITEM = nil
            end,
        },
        {
            name = "Deduplicates START_LOOT_ROLL and SyncEncounterLootDrop in both orders, preserves simultaneous copies, and expires stale pending rolls",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                Mock.SetState({ inGroup = true, zoneName = "Scarlet Monastery" })
                local active = ns.Store.SyncActiveParty("Party-ROLL-ENC")

                local capLink = "|cnIQ2:|Hitem:9859::::::::40:1486::1:1:12727:1:28:4522:::::|h[Archer's Cap of the Tiger]|h|r"
                local ringLink = "|cnIQ2:|Hitem:11999::::::::40:::::::|h[Emerald Ring]|h|r"
                local nowTs = time()

                _G.GetLootRollItemLink = function(rollID)
                    if rollID == 9 or rollID == 10 then return capLink end
                    if rollID == 11 then return ringLink end
                    return nil
                end
                _G.C_LootHistory = {
                    GetSortedInfoForDrop = function(_, lootListKey)
                        if lootListKey == 79712001 or lootListKey == 79712002 then
                            return { itemHyperlink = capLink, rollInfos = {} }
                        end
                        if lootListKey == 79712003 then
                            return { itemHyperlink = ringLink, rollInfos = {} }
                        end
                        return nil
                    end,
                }

                -- 1. START_LOOT_ROLL first, then SyncEncounterLootDrop -> single row upgraded to enc: with rollID preserved
                T.assertTrue(ns.Store.RecordPartyLootRollStart(9), "recorded START_LOOT_ROLL #9")
                T.assertTrue(ns.Store.SyncEncounterLootDrop(0, 79712001), "synced matching encounter drop")
                local loot = ns.Store.GetPartyLoot(active.id, 2)
                T.assertEqual(#loot, 1, "merged roll:9 and enc:0:79712001 into 1 row")
                T.assertEqual(loot[1].id, "enc:0:79712001", "adopted encounter drop id")
                T.assertEqual(loot[1].rollID, 9, "preserved rollID on adopted row")
                T.assertTrue(loot[1].pending == true, "still pending while within timeout")

                -- 2. Second genuine copy of the same item stays separate
                T.assertTrue(ns.Store.RecordPartyLootRollStart(10), "recorded second simultaneous copy roll #10")
                T.assertTrue(ns.Store.SyncEncounterLootDrop(0, 79712002), "synced second encounter drop")
                loot = ns.Store.GetPartyLoot(active.id, 2)
                T.assertEqual(#loot, 2, "two simultaneous copies of the same item remain 2 separate rows")

                -- 3. Reverse order: SyncEncounterLootDrop first, then START_LOOT_ROLL -> single row linked via rollID
                T.assertTrue(ns.Store.SyncEncounterLootDrop(0, 79712003), "synced ring encounter drop first")
                T.assertFalse(ns.Store.RecordPartyLootRollStart(11), "START_LOOT_ROLL attaches to existing pending enc: row instead of duplicating")
                loot = ns.Store.GetPartyLoot(active.id, 2)
                T.assertEqual(#loot, 3, "reverse order produced 1 row for ring (3 total)")

                -- 4. Legacy SavedVariables duplicate (roll: + enc: at same timestamp) is pruned and stale pending rolls expire after 240s
                table.insert(active.loot, {
                    id = "roll:99",
                    t = nowTs - 600,
                    itemLink = capLink,
                    itemName = "Archer's Cap of the Tiger",
                    itemID = 9859,
                    quality = 2,
                    rolls = {},
                    pending = true,
                })
                table.insert(active.loot, {
                    id = "enc:0:999999",
                    t = nowTs - 600,
                    itemLink = capLink,
                    itemName = "Archer's Cap of the Tiger",
                    itemID = 9859,
                    quality = 2,
                    rolls = {},
                    pending = true,
                })
                loot = ns.Store.GetPartyLoot(active.id, 2)
                T.assertEqual(#loot, 4, "legacy roll:99 duplicate pruned against enc:0:999999")
                ---@type SquawkerPartyLootItem?
                local expiredRow = nil
                for i = 1, #loot do
                    if loot[i].id == "enc:0:999999" then
                        expiredRow = loot[i]
                        break
                    end
                end
                T.assertTrue(expiredRow ~= nil, "enc:0:999999 row kept")
                T.assertNil(expiredRow.pending, "stale pending flag cleared after 240s")
                T.assertTrue(expiredRow.expired == true, "stale unresolved roll marked expired")

                -- 5. Starting a new roll (#12) for the same item and rendering before its C_LootHistory event does NOT get pruned by enc:0:79712001 (rollID=9)
                _G.GetLootRollItemLink = function(rollID)
                    if rollID == 12 then return capLink end
                    return nil
                end
                T.assertTrue(ns.Store.RecordPartyLootRollStart(12), "recorded separate live roll #12")
                loot = ns.Store.GetPartyLoot(active.id, 2)
                T.assertEqual(#loot, 5, "live roll #12 is not pruned by existing enc row with different rollID")

                -- 6. Adopting a roll row with empty C_LootHistory rollInfos preserves chat-recorded rolls
                local chatRollLink = "|cnIQ2:|Hitem:12001::::::::40:::::::|h[Preserved Cloak]|h|r"
                _G.GetLootRollItemLink = function(rollID)
                    if rollID == 13 then return chatRollLink end
                    return nil
                end
                _G.C_LootHistory = {
                    GetSortedInfoForDrop = function(_, lootListKey)
                        if lootListKey == 79712013 then
                            return { itemHyperlink = chatRollLink, rollInfos = {} }
                        end
                        return nil
                    end,
                }
                T.assertTrue(ns.Store.RecordPartyLootRollStart(13), "recorded START_LOOT_ROLL #13")
                T.assertTrue(ns.Store.RecordPartyLootChat("Greed Roll - 77 for " .. chatRollLink .. " by Borin"), "recorded chat roll before encounter sync")
                T.assertTrue(ns.Store.SyncEncounterLootDrop(0, 79712013), "adopted roll #13 with empty rollInfos")
                loot = ns.Store.GetPartyLoot(active.id, 2)
                ---@type SquawkerPartyLootItem?
                local preserved = nil
                for i = 1, #loot do
                    if loot[i].id == "enc:0:79712013" then
                        preserved = loot[i]
                        break
                    end
                end
                T.assertTrue(preserved ~= nil, "adopted row found")
                T.assertEqual(#preserved.rolls, 1, "chat-recorded roll preserved despite empty rollInfos")
                T.assertEqual(preserved.rolls[1].roll, 77, "preserved roll value intact")

                -- 7. Late winner chat resolves an expired row instead of creating a duplicate
                local lateLink = "|cnIQ2:|Hitem:12002::::::::40:::::::|h[Late Helm]|h|r"
                table.insert(active.loot, {
                    id = "enc:0:79712014",
                    t = nowTs - 300,
                    itemLink = lateLink,
                    itemName = "Late Helm",
                    itemID = 12002,
                    quality = 2,
                    rolls = {},
                    pending = true,
                })
                ns.Store.GetPartyLoot(active.id, 2) -- expires the row
                T.assertTrue(ns.Store.RecordPartyLootChat("Borin won: " .. lateLink), "late winner resolves expired row")
                loot = ns.Store.GetPartyLoot(active.id, 2)
                local lateMatches = 0
                ---@type SquawkerPartyLootItem?
                local lateRow = nil
                for i = 1, #loot do
                    if loot[i].itemID == 12002 then
                        lateMatches = lateMatches + 1
                        lateRow = loot[i]
                    end
                end
                T.assertEqual(lateMatches, 1, "late winner did not duplicate expired row")
                T.assertTrue(lateRow ~= nil and lateRow.winnerName == "Borin", "expired row updated with winner")
                T.assertNil(lateRow.expired, "expired flag cleared once resolved")

                -- 8. Two distinct expired enc: drops of the same item both remain visible (neither prunes the other)
                local twinLink = "|cnIQ2:|Hitem:12003::::::::40:::::::|h[Twin Bracers]|h|r"
                table.insert(active.loot, {
                    id = "enc:0:79712015",
                    t = nowTs - 400,
                    itemLink = twinLink,
                    itemName = "Twin Bracers",
                    itemID = 12003,
                    quality = 2,
                    rolls = {},
                    pending = true,
                })
                table.insert(active.loot, {
                    id = "enc:0:79712016",
                    t = nowTs - 370,
                    itemLink = twinLink,
                    itemName = "Twin Bracers",
                    itemID = 12003,
                    quality = 2,
                    rolls = {},
                    pending = true,
                })
                loot = ns.Store.GetPartyLoot(active.id, 2)
                local twinCount = 0
                for i = 1, #loot do
                    if loot[i].itemID == 12003 then
                        twinCount = twinCount + 1
                        T.assertTrue(loot[i].expired == true, "twin unresolved drop marked expired")
                    end
                end
                T.assertEqual(twinCount, 2, "two distinct unresolved drops both stay visible after expiration")

                _G.GetLootRollItemLink = nil
                _G.C_LootHistory = nil
            end,
        },
        {
            name = "Strips 12.0 |HlootHistory:...|h[Loot]|h: prefix from CHAT_MSG_LOOT roll selections, passes, and winners",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                Mock.SetState({ inGroup = true, zoneName = "Scarlet Monastery" })
                Mock.SetUnit("party1", { name = "Yuna Chainheal", class = "SHAMAN", guid = "Player-1001-0000CCCC" })
                Mock.SetGuidInfo("Player-1001-0000CCCC", "Shaman", "SHAMAN", "Orc", "Orc", 3, "Yuna Chainheal", "Camelot")
                local active = ns.Store.SyncActiveParty("Party-LOOT-HIST-PREFIX")

                local writLink = "|cnIQ3:|Hitem:262889::::::::40:1486:::::::::|h[Sealed Expert's Writ]|h|r"
                local prefix = "|HlootHistory:79726081|h[Loot]|h: "

                T.assertTrue(ns.Store.RecordPartyLootChat(prefix .. "Yuna Chainheal has selected Greed for: " .. writLink), "stripped prefix on selection")
                T.assertTrue(ns.Store.RecordPartyLootChat(prefix .. "You have selected Need for: " .. writLink), "stripped prefix on self selection")
                T.assertTrue(ns.Store.RecordPartyLootChat(prefix .. "You won: " .. writLink), "stripped prefix on self win")

                local loot = ns.Store.GetPartyLoot(active.id, 2)
                T.assertEqual(#loot, 1, "single writ entry recorded")
                T.assertEqual(loot[1].winnerName, "Aria Thornfield", "self winner resolved cleanly without [Loot]: prefix")
                T.assertEqual(loot[1].winnerRollType, "need", "winning roll type matched against self roll")
                local foundYuna = false
                for i = 1, #loot[1].rolls do
                    if loot[1].rolls[i].playerName == "Yuna Chainheal" then
                        foundYuna = true
                    end
                end
                T.assertTrue(foundYuna, "party member roll name stripped of [Loot]: prefix")
            end,
        },
    })
end
