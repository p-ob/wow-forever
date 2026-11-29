---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Party/Actions", {
        {
            name = "Enforces leader/assistant permissions, loot settings, and instance resets",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperActions()
                ns.Store.Init()

                local isLeader = false
                local isAssist = false
                local setMethodCalls = {}
                local setThreshCalls = {}
                local resetCalls = 0
                _G.UnitIsGroupLeader = function() return isLeader end
                _G.UnitIsGroupAssistant = function() return isAssist end
                _G.C_PartyInfo = {
                    GetLootMethod = function() return 2 end,
                    SetLootMethod = function(m, master)
                        table.insert(setMethodCalls, { m = m, master = master })
                        return true
                    end,
                }
                _G.GetLootThreshold = function() return 3 end
                _G.SetLootThreshold = function(t) table.insert(setThreshCalls, t) end
                _G.ResetInstances = function() resetCalls = resetCalls + 1 end

                -- Non-leader cannot manage group or change loot method/threshold
                Mock.SetState({ inGroup = true, inRaid = false, inInstance = false })
                T.assertFalse(ns.Actions.IsSelfGroupLeader(), "not leader")
                T.assertFalse(ns.Actions.CanManageGroup(), "cannot manage")
                T.assertFalse(ns.Actions.SetPartyLootMethod(3), "non-leader blocked from loot method")
                T.assertFalse(ns.Actions.SetPartyLootThreshold(4), "non-leader blocked from loot threshold")
                T.assertFalse(ns.Actions.ResetAllInstances(), "non-leader blocked from reset")

                -- Raid assistant can manage (ready check / markers) but is not leader
                Mock.SetState({ inRaid = true })
                isAssist = true
                T.assertFalse(ns.Actions.IsSelfGroupLeader(), "assist is not leader")
                T.assertTrue(ns.Actions.CanManageGroup(), "raid assist can manage")

                -- Leader can change loot method (Master Looter defaults to self), threshold, and reset outside instance
                isLeader = true
                local mId, mLabel, tId, tLabel = ns.Actions.GetPartyLootSettings()
                T.assertEqual(mId, 2, "method id")
                T.assertEqual(mLabel, "Master Looter", "method label")
                T.assertEqual(tId, 3, "threshold id")
                T.assertEqual(tLabel, "Rare+", "threshold label")

                T.assertTrue(ns.Actions.SetPartyLootMethod(2), "leader sets master looter")
                T.assertEqual(setMethodCalls[1].master, "Aria", "master looter defaults to player")
                T.assertTrue(ns.Actions.SetPartyLootThreshold(4), "leader sets threshold")
                T.assertEqual(setThreshCalls[1], 4, "threshold passed to SetLootThreshold")

                Mock.SetState({ inInstance = true })
                T.assertFalse(ns.Actions.ResetAllInstances(), "blocked while inside instance")
                Mock.SetState({ inInstance = false })
                T.assertTrue(ns.Actions.ResetAllInstances(), "reset succeeds outside instance")
                T.assertEqual(resetCalls, 1, "ResetInstances invoked once")
            end,
        },
        {
            name = "Promote, assistant, raid markers, ready check, pull countdown, and raid conversion respect permissions",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperActions()
                ns.Store.Init()

                local isLeader = true
                local isAssist = false
                local log = {}
                _G.UnitIsGroupLeader = function() return isLeader end
                _G.UnitIsGroupAssistant = function() return isAssist end
                _G.C_PartyInfo = {
                    PromoteToLeader = function(t) table.insert(log, "leader:" .. t) end,
                    PromoteToAssistant = function(t) table.insert(log, "assist+:" .. t) end,
                    DemoteAssistant = function(t) table.insert(log, "assist-:" .. t) end,
                    DoReadyCheck = function() table.insert(log, "readycheck") end,
                    DoCountdown = function(s) table.insert(log, "pull:" .. s) end,
                    ConvertToRaid = function() table.insert(log, "toRaid") end,
                    ConvertToParty = function() table.insert(log, "toParty") end,
                }
                _G.SetRaidTarget = function(unit, idx) table.insert(log, "mark:" .. unit .. ":" .. idx) end

                Mock.SetState({ inGroup = true, inRaid = false })
                Mock.SetUnit("party1", { name = "Borin", class = "HUNTER", guid = "Player-1001-0000BBBB" })

                -- Party -> Raid conversion
                T.assertTrue(ns.Actions.ToggleRaidConversion(), "converts party to raid")
                T.assertEqual(log[1], "toRaid", "ConvertToRaid called")

                -- Assistant promotion only allowed in raid
                T.assertFalse(ns.Actions.SetMemberAssistant("Borin-Camelot", "Borin", "Player-1001-0000BBBB", true), "cannot set assist outside raid")
                Mock.SetState({ inRaid = true })
                Mock.SetUnit("raid1", { name = "Borin", class = "HUNTER", guid = "Player-1001-0000BBBB" })
                T.assertTrue(ns.Actions.SetMemberAssistant("Borin-Camelot", "Borin", "Player-1001-0000BBBB", true), "promotes assistant in raid")
                T.assertTrue(ns.Actions.SetMemberAssistant("Borin-Camelot", "Borin", "Player-1001-0000BBBB", false), "demotes assistant in raid")
                T.assertTrue(ns.Actions.ToggleRaidConversion(), "converts raid to party")

                -- Raid marker, ready check, pull countdown, leader promote
                T.assertTrue(ns.Actions.SetMemberRaidMarker("Borin-Camelot", "Borin", "Player-1001-0000BBBB", 8), "sets skull marker")
                T.assertTrue(ns.Actions.DoReadyCheck(), "starts ready check")
                T.assertTrue(ns.Actions.DoPullCountdown(10), "starts 10s pull countdown")
                T.assertTrue(ns.Actions.PromoteMemberToLeader("Borin-Camelot", "Borin", "Player-1001-0000BBBB"), "promotes member to leader")

                local joined = table.concat(log, ",")
                T.assertTrue(joined:find("assist+:Borin", 1, true) ~= nil, "PromoteToAssistant invoked")
                T.assertTrue(joined:find("assist-:Borin", 1, true) ~= nil, "DemoteAssistant invoked")
                T.assertTrue(joined:find("toParty", 1, true) ~= nil, "ConvertToParty invoked")
                T.assertTrue(joined:find("mark:raid1:8", 1, true) ~= nil, "SetRaidTarget invoked on raid1")
                T.assertTrue(joined:find("readycheck", 1, true) ~= nil, "DoReadyCheck invoked")
                T.assertTrue(joined:find("pull:10", 1, true) ~= nil, "DoCountdown invoked")
                T.assertTrue(joined:find("leader:Borin", 1, true) ~= nil, "PromoteToLeader invoked")

                -- Non-leader/non-assist blocked from ready check & pull
                isLeader = false
                T.assertFalse(ns.Actions.DoReadyCheck(), "non-manager blocked from ready check")
                T.assertFalse(ns.Actions.DoPullCountdown(5), "non-manager blocked from pull timer")
            end,
        },
    })
end
