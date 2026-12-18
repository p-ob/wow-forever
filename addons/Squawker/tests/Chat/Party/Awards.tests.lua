---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

---@param byMetric table<integer, table>
local function installMockDamageMeter(byMetric)
    _G.Enum = {
        DamageMeterType = {
            DamageDone = 0,
            HealingDone = 2,
            Absorbs = 4,
            Interrupts = 5,
            Dispels = 6,
            DamageTaken = 7,
            AvoidableDamageTaken = 8,
            Deaths = 9,
        },
        DamageMeterSessionType = {
            Overall = 0,
            Current = 1,
        },
    }
    _G.C_DamageMeter = {
        IsDamageMeterAvailable = function() return true, "" end,
        GetAvailableCombatSessions = function() return {} end,
        GetCombatSessionFromType = function(_, meterType)
            return byMetric[meterType]
        end,
    }
end

---@param entries table[]
---@param duration? number
local function makeSession(entries, duration)
    local total = 0
    local maxAmt = 0
    local sources = {}
    for i = 1, #entries do
        local e = entries[i]
        total = total + (e.amt or 0)
        if (e.amt or 0) > maxAmt then
            maxAmt = e.amt or 0
        end
        table.insert(sources, {
            sourceGUID = e.guid,
            name = e.name,
            classFilename = e.class,
            totalAmount = e.amt,
            amountPerSecond = e.rate or 0,
            isLocalPlayer = e.isLocal or false,
        })
    end
    return {
        maxAmount = maxAmt,
        totalAmount = total,
        durationSeconds = duration or 300,
        combatSources = sources,
    }
end

return function(T)
    T.suite("Chat/Party/Awards", {
        {
            name = "Tank can win MVP over a reckless top DPS and roles are inferred when unassigned",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                -- Unassigned roles ("NONE") to verify role inference too
                local party = {
                    id = "party-1",
                    title = "The Deadmines",
                    active = true,
                    members = {
                        ["borin"] = { key = "borin", name = "Borin", class = "WARRIOR", guid = "Player-1-0001" },
                        ["lyra"] = { key = "lyra", name = "Lyra", class = "PRIEST", guid = "Player-1-0002" },
                        ["kael"] = { key = "kael", name = "Kael", class = "MAGE", guid = "Player-1-0003" },
                        ["vex"] = { key = "vex", name = "Vex", class = "ROGUE", guid = "Player-1-0004" },
                    },
                    messages = {},
                    loot = {},
                }

                installMockDamageMeter({
                    [0] = makeSession({
                        { guid = "Player-1-0003", name = "Kael", class = "MAGE", amt = 52000 },
                        { guid = "Player-1-0004", name = "Vex", class = "ROGUE", amt = 34000 },
                        { guid = "Player-1-0001", name = "Borin", class = "WARRIOR", amt = 20000 },
                        { guid = "Player-1-0002", name = "Lyra", class = "PRIEST", amt = 2000 },
                    }, 420),
                    [2] = makeSession({
                        { guid = "Player-1-0002", name = "Lyra", class = "PRIEST", amt = 42000 },
                        { guid = "Player-1-0001", name = "Borin", class = "WARRIOR", amt = 2000 },
                    }, 420),
                    [4] = makeSession({
                        { guid = "Player-1-0002", name = "Lyra", class = "PRIEST", amt = 8000 },
                    }, 420),
                    [7] = makeSession({
                        { guid = "Player-1-0001", name = "Borin", class = "WARRIOR", amt = 65000 },
                        { guid = "Player-1-0003", name = "Kael", class = "MAGE", amt = 22000 },
                        { guid = "Player-1-0004", name = "Vex", class = "ROGUE", amt = 8000 },
                        { guid = "Player-1-0002", name = "Lyra", class = "PRIEST", amt = 5000 },
                    }, 420),
                    [8] = makeSession({
                        { guid = "Player-1-0003", name = "Kael", class = "MAGE", amt = 16000 },
                        { guid = "Player-1-0004", name = "Vex", class = "ROGUE", amt = 2000 },
                    }, 420),
                    [5] = makeSession({
                        { guid = "Player-1-0001", name = "Borin", class = "WARRIOR", amt = 7 },
                        { guid = "Player-1-0004", name = "Vex", class = "ROGUE", amt = 3 },
                    }, 420),
                    [6] = makeSession({
                        { guid = "Player-1-0002", name = "Lyra", class = "PRIEST", amt = 4 },
                    }, 420),
                    [9] = makeSession({
                        { guid = "Player-1-0003", name = "Kael", class = "MAGE", amt = 2 },
                    }, 420),
                })

                local res = ns.Actions.ComputePartyAwards(party)
                T.assertTrue(res.hasCombatData, "has combat data")
                T.assertNotNil(res.mvp, "crowned an MVP")
                T.assertEqual(res.mvp.key, "borin", "clean tank with 7 kicks beats reckless top DPS")
                T.assertEqual(res.mvp.role, "TANK", "inferred tank role")
                T.assertTrue(res.mvp.roleInferred, "marked role as inferred")

                local byKey = {}
                for i = 1, #res.standings do
                    byKey[res.standings[i].key] = res.standings[i]
                end
                T.assertEqual(byKey["lyra"].role, "HEALER", "inferred healer role")
                T.assertEqual(byKey["kael"].role, "DAMAGER", "inferred DPS role")
                T.assertTrue(byKey["lyra"].mvpScore > byKey["kael"].mvpScore, "clean healer beats reckless DPS")
                _G.C_DamageMeter = nil
                _G.Enum = nil
            end,
        },
        {
            name = "Healer with 0 group deaths and dispels can win MVP",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local party = {
                    id = "party-2",
                    title = "Shadowfang Keep",
                    active = true,
                    members = {
                        ["tanky"] = { key = "tanky", name = "Tanky", class = "PALADIN", guid = "Player-1-0011", role = "TANK" },
                        ["healy"] = { key = "healy", name = "Healy", class = "PRIEST", guid = "Player-1-0012", role = "HEALER" },
                        ["dpsa"] = { key = "dpsa", name = "DpsA", class = "MAGE", guid = "Player-1-0013", role = "DAMAGER" },
                        ["dpsb"] = { key = "dpsb", name = "DpsB", class = "HUNTER", guid = "Player-1-0014", role = "DAMAGER" },
                    },
                    messages = {},
                    loot = {},
                }

                installMockDamageMeter({
                    [0] = makeSession({
                        { guid = "Player-1-0013", name = "DpsA", class = "MAGE", amt = 30000 },
                        { guid = "Player-1-0014", name = "DpsB", class = "HUNTER", amt = 30000 },
                        { guid = "Player-1-0011", name = "Tanky", class = "PALADIN", amt = 10000 },
                    }, 360),
                    [2] = makeSession({
                        { guid = "Player-1-0012", name = "Healy", class = "PRIEST", amt = 45000 },
                    }, 360),
                    [4] = makeSession({
                        { guid = "Player-1-0012", name = "Healy", class = "PRIEST", amt = 12000 },
                    }, 360),
                    [7] = makeSession({
                        { guid = "Player-1-0011", name = "Tanky", class = "PALADIN", amt = 32000 },
                        { guid = "Player-1-0013", name = "DpsA", class = "MAGE", amt = 18000 },
                        { guid = "Player-1-0014", name = "DpsB", class = "HUNTER", amt = 15000 },
                    }, 360),
                    [6] = makeSession({
                        { guid = "Player-1-0012", name = "Healy", class = "PRIEST", amt = 9 },
                    }, 360),
                })

                local res = ns.Actions.ComputePartyAwards(party)
                T.assertNotNil(res.mvp, "crowned an MVP")
                T.assertEqual(res.mvp.key, "healy", "healer keeping 0 deaths + 9 dispels wins MVP")
                T.assertEqual(res.mvp.role, "HEALER", "keeps explicit healer role")
                T.assertFalse(res.mvp.roleInferred, "explicit role not marked inferred")
                _G.C_DamageMeter = nil
                _G.Enum = nil
            end,
        },
        {
            name = "Generates combat & cheeky fun awards and formats party chat report",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                -- Archived party using saved party.stats + loot + chat messages
                local party = {
                    id = "party-arch-1",
                    title = "Scarlet Monastery",
                    active = false,
                    members = {
                        ["tank"] = { key = "tank", name = "Bram", class = "WARRIOR", role = "TANK" },
                        ["heal"] = { key = "heal", name = "Sera", class = "PRIEST", role = "HEALER" },
                        ["rogue"] = { key = "rogue", name = "Pip", class = "ROGUE", role = "DAMAGER" },
                    },
                    stats = {
                        durationSeconds = 605,
                        metrics = {
                            damage = {
                                totalAmount = 90000,
                                sources = {
                                    { key = "rogue", playerKey = "rogue", name = "Pip", classFilename = "ROGUE", totalAmount = 60000 },
                                    { key = "tank", playerKey = "tank", name = "Bram", classFilename = "WARRIOR", totalAmount = 25000 },
                                    { key = "heal", playerKey = "heal", name = "Sera", classFilename = "PRIEST", totalAmount = 5000 },
                                },
                            },
                            healing = {
                                totalAmount = 40000,
                                sources = {
                                    { key = "heal", playerKey = "heal", name = "Sera", classFilename = "PRIEST", totalAmount = 40000 },
                                },
                            },
                            damageTaken = {
                                totalAmount = 50000,
                                sources = {
                                    { key = "tank", playerKey = "tank", name = "Bram", classFilename = "WARRIOR", totalAmount = 40000 },
                                    { key = "rogue", playerKey = "rogue", name = "Pip", classFilename = "ROGUE", totalAmount = 10000 },
                                },
                            },
                            avoidable = {
                                totalAmount = 8000,
                                sources = {
                                    { key = "rogue", playerKey = "rogue", name = "Pip", classFilename = "ROGUE", totalAmount = 8000 },
                                },
                            },
                            interrupts = {
                                totalAmount = 5,
                                sources = {
                                    { key = "rogue", playerKey = "rogue", name = "Pip", classFilename = "ROGUE", totalAmount = 5 },
                                },
                            },
                            dispels = {
                                totalAmount = 4,
                                sources = {
                                    { key = "heal", playerKey = "heal", name = "Sera", classFilename = "PRIEST", totalAmount = 4 },
                                },
                            },
                            deaths = {
                                totalAmount = 1,
                                sources = {
                                    { key = "rogue", playerKey = "rogue", name = "Pip", classFilename = "ROGUE", totalAmount = 1 },
                                },
                            },
                        },
                    },
                    loot = {
                        {
                            itemName = "Linen Cloth",
                            quality = 1,
                            winnerKey = "tank",
                            winnerName = "Bram",
                            winnerClass = "WARRIOR",
                            winType = "loot",
                        },
                        {
                            itemName = "Cracked Fang",
                            quality = 0,
                            winnerKey = "tank",
                            winnerName = "Bram",
                            winnerClass = "WARRIOR",
                            winType = "loot",
                        },
                        {
                            itemName = "Linen Cloth",
                            quality = 1,
                            winnerKey = "tank",
                            winnerName = "Bram",
                            winnerClass = "WARRIOR",
                            winType = "loot",
                        },
                        {
                            itemName = "Scarlet Chestpiece",
                            quality = 3,
                            winnerKey = "rogue",
                            winnerName = "Pip",
                            winnerClass = "ROGUE",
                            winType = "need",
                            rolls = {
                                { playerKey = "rogue", playerName = "Pip", playerClass = "ROGUE", roll = 98, rollType = "need", isWinner = true },
                                { playerKey = "tank", playerName = "Bram", playerClass = "WARRIOR", roll = 42, rollType = "need" },
                            },
                        },
                        {
                            itemName = "Whitemane's Chapeau",
                            quality = 2,
                            winnerKey = "rogue",
                            winnerName = "Pip",
                            winnerClass = "ROGUE",
                            winType = "greed",
                            rolls = {
                                { playerKey = "rogue", playerName = "Pip", playerClass = "ROGUE", roll = 77, rollType = "greed", isWinner = true },
                            },
                        },
                    },
                    messages = {
                        { senderKey = "heal", senderName = "Sera", senderClass = "PRIEST", m = "oom sec" },
                        { senderKey = "heal", senderName = "Sera", senderClass = "PRIEST", m = "drinking" },
                        { senderKey = "heal", senderName = "Sera", senderClass = "PRIEST", m = "ready!" },
                        { senderKey = "heal", senderName = "Sera", senderClass = "PRIEST", m = "nice pull" },
                        { kind = "system", senderKey = "tank", m = "Bram joined the party" },
                    },
                }

                local res = ns.Actions.ComputePartyAwards(party)
                T.assertTrue(res.isArchived, "marked archived")
                T.assertTrue(res.hasCombatData, "loaded combat data from party.stats")

                local awardById = {}
                for i = 1, #res.awards do
                    awardById[res.awards[i].id] = res.awards[i]
                end

                T.assertNotNil(awardById["heavy_hitter"], "Heavy Hitter awarded")
                T.assertEqual(awardById["heavy_hitter"].winner.key, "rogue", "Pip is Heavy Hitter")
                T.assertNotNil(awardById["lifesaver"], "Lifesaver awarded")
                T.assertEqual(awardById["lifesaver"].winner.key, "heal", "Sera is Lifesaver")
                T.assertNotNil(awardById["iron_wall"], "Iron Wall awarded")
                T.assertEqual(awardById["iron_wall"].winner.key, "tank", "Bram is Iron Wall")
                T.assertNotNil(awardById["shut_it_down"], "Shut It Down awarded")
                T.assertNotNil(awardById["squeaky_clean"], "Squeaky Clean awarded")
                T.assertNotNil(awardById["untouchable"], "Untouchable awarded")
                T.assertNotNil(awardById["floor_inspector"], "Floor Inspector awarded")
                T.assertEqual(awardById["floor_inspector"].winner.key, "rogue", "Pip is Floor Inspector")
                T.assertNotNil(awardById["fire_enthusiast"], "Fire Enthusiast awarded")
                T.assertEqual(awardById["fire_enthusiast"].winner.key, "rogue", "Pip is Fire Enthusiast")
                T.assertNotNil(awardById["loot_goblin"], "Loot Goblin awarded")
                T.assertEqual(awardById["loot_goblin"].winner.key, "rogue", "Pip is Loot Goblin")
                T.assertNotNil(awardById["lucky_roller"], "Lucky Roller awarded")
                T.assertEqual(awardById["lucky_roller"].winner.key, "rogue", "Pip rolled 98")
                T.assertNotNil(awardById["chief_squawker"], "Chief Squawker awarded")
                T.assertEqual(awardById["chief_squawker"].title, "Chief Squawker", "Chief Squawker title updated")
                T.assertEqual(awardById["chief_squawker"].winner.key, "heal", "Sera is Chief Squawker (4 msgs)")

                local lines, err = ns.Actions.BuildPartyAwardsReportLines(party, res)
                T.assertNil(err, "report builds cleanly")
                T.assertTrue(#lines >= 3, "includes MVP, Combat, and Extras lines")
                T.assertTrue(lines[1]:find("Squawker Awards", 1, true) ~= nil, "header includes Squawker Awards")
                T.assertTrue(lines[1]:find("MVP:", 1, true) ~= nil, "header includes MVP")
                T.assertTrue(lines[2]:find("Combat:", 1, true) ~= nil, "includes combat awards line")
                T.assertTrue(lines[3]:find("Extras:", 1, true) ~= nil, "includes fun awards line")
            end,
        },
        {
            name = "Handles secret combat values gracefully and sends announcements via group chat",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local secretTag = {}
                _G.issecretvalue = function(v) return v == secretTag end

                installMockDamageMeter({
                    [0] = {
                        maxAmount = secretTag,
                        totalAmount = secretTag,
                        combatSources = {
                            { sourceGUID = secretTag, name = secretTag, totalAmount = secretTag },
                        },
                    },
                })

                local party = {
                    id = "party-secret",
                    title = "Molten Core",
                    active = true,
                    members = {},
                    messages = {},
                    loot = {},
                }

                local res = ns.Actions.ComputePartyAwards(party)
                T.assertFalse(res.hasCombatData, "no combat data when secret")
                T.assertTrue(res.hasSecrets, "flags secrets")
                local lines, err = ns.Actions.BuildPartyAwardsReportLines(party, res)
                T.assertEqual(#lines, 0, "no lines when secret")
                T.assertNotNil(err, "returns friendly secret error")

                -- Verify ReportPartyAwardsToParty sends via SendGroupChat
                local sentLines = {}
                ns.Actions.SendGroupChat = function(text)
                    table.insert(sentLines, text)
                    return true
                end
                _G.issecretvalue = nil
                installMockDamageMeter({
                    [0] = makeSession({
                        { guid = "Player-1-0099", name = "Aria", class = "MAGE", amt = 15000 },
                    }, 90),
                })
                local ok, sendErr = ns.Actions.ReportPartyAwardsToParty(party)
                T.assertTrue(ok, "reports awards to group chat")
                T.assertNil(sendErr, "no send error")
                T.assertTrue(#sentLines >= 1, "sent at least one chat line")
                _G.C_DamageMeter = nil
                _G.Enum = nil
                _G.issecretvalue = nil
            end,
        },
        {
            name = "Partial secret metrics defer combat scoring, zero-damage solo DPS gets 0 role points, and non-combat awards remain reportable",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local secretTag = {}
                _G.issecretvalue = function(v) return v == secretTag end

                -- Readable interrupts alongside secret damage must not score partial live data
                installMockDamageMeter({
                    [0] = {
                        maxAmount = secretTag,
                        totalAmount = secretTag,
                        combatSources = {
                            { sourceGUID = secretTag, name = secretTag, totalAmount = secretTag },
                        },
                    },
                    [5] = makeSession({
                        { guid = "Player-1-0099", name = "Aria", class = "MAGE", amt = 4 },
                    }, 90),
                })

                local partyWithChat = {
                    id = "party-partial-secret",
                    title = "Ragefire Chasm",
                    active = true,
                    members = {
                        ["aria"] = { key = "aria", name = "Aria", class = "MAGE", role = "DAMAGER" },
                    },
                    messages = {
                        { senderKey = "aria", senderName = "Aria", senderClass = "MAGE", m = "pulling" },
                        { senderKey = "aria", senderName = "Aria", senderClass = "MAGE", m = "kick next" },
                        { senderKey = "aria", senderName = "Aria", senderClass = "MAGE", m = "nice!" },
                    },
                    loot = {},
                }

                local partialRes = ns.Actions.ComputePartyAwards(partyWithChat)
                T.assertFalse(partialRes.hasCombatData, "does not score partial combat metrics when another metric is secret")
                T.assertTrue(partialRes.hasSecrets, "flags combat restrictions")
                T.assertNil(partialRes.mvp, "no combat MVP while restricted")
                T.assertEqual(#partialRes.awards, 1, "non-combat Chief Squawker award still computed")
                T.assertEqual(partialRes.awards[1].id, "chief_squawker", "Chief Squawker present")

                -- Non-combat awards remain reportable even while combat metrics are secret
                local lines, err = ns.Actions.BuildPartyAwardsReportLines(partyWithChat, partialRes)
                T.assertNil(err, "report succeeds when non-combat awards exist")
                T.assertTrue(#lines >= 2, "report includes header and Extras line")

                -- Solo DPS with 0 damage (only deaths) gets 0 roleScore
                _G.issecretvalue = nil
                installMockDamageMeter({
                    [9] = makeSession({
                        { guid = "Player-1-0099", name = "Aria", class = "MAGE", amt = 1 },
                    }, 90),
                })
                local zeroDpsRes = ns.Actions.ComputePartyAwards(partyWithChat)
                T.assertTrue(zeroDpsRes.hasCombatData, "has combat data from death")
                T.assertEqual(zeroDpsRes.standings[1].roleScore, 0, "solo DPS with 0 damage gets 0 role points")

                _G.C_DamageMeter = nil
                _G.Enum = nil
                _G.issecretvalue = nil
            end,
        },
        {
            name = "Rebalanced scoring keeps Tank/Healer competitive and rewards a large DPS lead over raw kick count",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local party = {
                    id = "party-rfk-balance",
                    title = "Razorfen Kraul",
                    active = true,
                    members = {
                        ["hunter"] = { key = "hunter", name = "Brigadier", class = "HUNTER", guid = "Player-1-0101", role = "DAMAGER" },
                        ["rogue"] = { key = "rogue", name = "Downstairs", class = "ROGUE", guid = "Player-1-0102", role = "DAMAGER" },
                        ["mage"] = { key = "mage", name = "Postpone", class = "MAGE", guid = "Player-1-0103", role = "DAMAGER" },
                        ["tank"] = { key = "tank", name = "Rawand", class = "PALADIN", guid = "Player-1-0104", role = "TANK" },
                        ["healer"] = { key = "healer", name = "Koloss", class = "PRIEST", guid = "Player-1-0105", role = "HEALER" },
                    },
                    messages = {},
                    loot = {},
                }

                installMockDamageMeter({
                    [0] = makeSession({
                        { guid = "Player-1-0101", name = "Brigadier", class = "HUNTER", amt = 158600 },
                        { guid = "Player-1-0102", name = "Downstairs", class = "ROGUE", amt = 131700 },
                        { guid = "Player-1-0103", name = "Postpone", class = "MAGE", amt = 85000 },
                        { guid = "Player-1-0104", name = "Rawand", class = "PALADIN", amt = 62000 },
                        { guid = "Player-1-0105", name = "Koloss", class = "PRIEST", amt = 8000 },
                    }, 900),
                    [2] = makeSession({
                        { guid = "Player-1-0105", name = "Koloss", class = "PRIEST", amt = 48000 },
                        { guid = "Player-1-0104", name = "Rawand", class = "PALADIN", amt = 12000 },
                        { guid = "Player-1-0102", name = "Downstairs", class = "ROGUE", amt = 2100 },
                    }, 900),
                    [7] = makeSession({
                        { guid = "Player-1-0104", name = "Rawand", class = "PALADIN", amt = 54000 },
                        { guid = "Player-1-0102", name = "Downstairs", class = "ROGUE", amt = 9680 },
                        { guid = "Player-1-0103", name = "Postpone", class = "MAGE", amt = 8200 },
                        { guid = "Player-1-0105", name = "Koloss", class = "PRIEST", amt = 4200 },
                        { guid = "Player-1-0101", name = "Brigadier", class = "HUNTER", amt = 3110 },
                    }, 900),
                    [5] = makeSession({
                        { guid = "Player-1-0102", name = "Downstairs", class = "ROGUE", amt = 13 },
                    }, 900),
                })

                local res = ns.Actions.ComputePartyAwards(party)
                local byKey = {}
                for i = 1, #res.standings do
                    byKey[res.standings[i].key] = res.standings[i]
                end

                T.assertTrue(byKey["hunter"].mvpScore > byKey["rogue"].mvpScore, "top DPS (+27k dmg, clean positioning) beats #2 DPS despite 13 kicks")
                T.assertTrue(byKey["hunter"].roleScore >= 58, "top DPS earns >= 58 Role")
                T.assertTrue((byKey["hunter"].roleScore - byKey["rogue"].roleScore) >= 8, "top-relative DPS formula separates #1 and #2 by >= 8 Role pts")
                T.assertEqual(byKey["tank"].executionScore, 15, "tank holding >= 65% aggro earns full 15 Execution")
                T.assertEqual(byKey["hunter"].executionScore, 15, "low-damage-taken DPS earns full 15 Execution")
                T.assertTrue(byKey["tank"].utilityScore >= 4, "tank earns hybrid Utility credit for tank DPS and self-healing")
                T.assertTrue(byKey["tank"].roleScore >= 50, "solo tank soaking ~68% damage earns >= 50 Role")
                T.assertTrue(byKey["healer"].roleScore >= 50, "solo healer with ~77% healing and 0 deaths earns >= 50 Role")
                T.assertTrue(byKey["tank"].mvpScore >= 85, "dominant clean solo tank scores at MVP tier (>= 85)")
                T.assertTrue(byKey["healer"].mvpScore >= 80, "clean solo healer scores at MVP tier (>= 80)")
                for i = 1, #res.standings do
                    local s = res.standings[i]
                    T.assertEqual(s.mvpScore, s.roleScore + s.executionScore + s.utilityScore + s.survivalScore, "mvpScore equals exact sum of displayed pillar scores")
                end
                T.assertNotNil(res.totals, "exposes party-wide run totals")
                T.assertEqual(res.totals.damage, 445300, "sums total party damage")
                T.assertEqual(res.totals.damageTaken, 79190, "sums total party damage taken")
                T.assertEqual(res.totals.effectiveHealing, 62100, "sums total party healing+absorbs")
                T.assertEqual(res.totals.interrupts, 13, "sums total party interrupts")
                T.assertEqual(res.totals.deaths, 0, "sums total party deaths")

                _G.C_DamageMeter = nil
                _G.Enum = nil
            end,
        },
        {
            name = "ComputePartyAwards falls back to party.backfilledStats when local stats are empty",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                _G.C_DamageMeter = nil
                _G.Enum = nil

                local party = {
                    id = "party-backfill",
                    active = true,
                    members = {
                        ["alice"] = { key = "alice", name = "Alice", class = "MAGE", role = "DAMAGER" },
                        ["borin"] = { key = "borin", name = "Borin", class = "WARRIOR", role = "TANK" },
                    },
                    messages = {},
                    loot = {},
                    backfilledStats = {
                        updatedAt = 1000,
                        durationSeconds = 240,
                        sharedBy = "Borin",
                        metrics = {
                            damage = {
                                durationSeconds = 240,
                                maxAmount = 42000,
                                totalAmount = 60000,
                                sources = {
                                    { key = "alice", playerKey = "alice", name = "Alice", classFilename = "MAGE", totalAmount = 42000, amountPerSecond = 175 },
                                    { key = "borin", playerKey = "borin", name = "Borin", classFilename = "WARRIOR", totalAmount = 18000, amountPerSecond = 75 },
                                },
                            },
                            damageTaken = {
                                durationSeconds = 240,
                                maxAmount = 25000,
                                totalAmount = 28000,
                                sources = {
                                    { key = "borin", playerKey = "borin", name = "Borin", classFilename = "WARRIOR", totalAmount = 25000 },
                                    { key = "alice", playerKey = "alice", name = "Alice", classFilename = "MAGE", totalAmount = 3000 },
                                },
                            },
                        },
                    },
                }

                local res = ns.Actions.ComputePartyAwards(party)
                T.assertTrue(res.hasCombatData, "uses backfilledStats when live and local stats are absent")
                T.assertNotNil(res.mvp, "crowns an MVP from backfilledStats")
                T.assertEqual(res.durationSeconds, 240, "uses durationSeconds from backfilledStats")
                T.assertEqual(res.totals.damage, 60000, "sums damage from backfilledStats")

                -- When local party.stats is also present, prefer local stats over backfilledStats
                party.stats = {
                    updatedAt = 1100,
                    durationSeconds = 300,
                    metrics = {
                        damage = {
                            durationSeconds = 300,
                            maxAmount = 90000,
                            totalAmount = 90000,
                            sources = {
                                { key = "alice", playerKey = "alice", name = "Alice", classFilename = "MAGE", totalAmount = 90000, amountPerSecond = 300 },
                            },
                        },
                    },
                }
                local resLocal = ns.Actions.ComputePartyAwards(party)
                T.assertEqual(resLocal.totals.damage, 90000, "prefers local party.stats over backfilledStats when both exist")

                -- ResetDamageMeter clears both local stats and backfilledStats so Awards does not restore stale totals
                local db = ns.Store.GetDB()
                table.insert(db.parties, party)
                ns.Actions.ResetDamageMeter(party.id)
                T.assertNil(party.stats, "ResetDamageMeter clears party.stats")
                T.assertNil(party.backfilledStats, "ResetDamageMeter clears party.backfilledStats")
                local resAfterReset = ns.Actions.ComputePartyAwards(party)
                T.assertFalse(resAfterReset.hasCombatData, "Awards does not restore stale backfilledStats after ResetDamageMeter")
            end,
        },
    })
end
