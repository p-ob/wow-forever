---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/Party/Stats", {
        {
            name = "Metrics, formatting, and C_DamageMeter availability status",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()

                local metrics = ns.Actions.GetPartyStatMetrics()
                T.assertTrue(#metrics >= 8, "exposes all core combat stat metrics")
                T.assertEqual(ns.Actions.GetPartyStatMetric("damage").label, "Damage", "damage metric")
                T.assertEqual(ns.Actions.GetPartyStatMetric("unknown").key, "damage", "falls back to damage")
                T.assertEqual(ns.Actions.CyclePartyStatMetric("damage"), "healing", "cycles damage -> healing")
                T.assertEqual(ns.Actions.CyclePartyStatMetric("deaths"), "damage", "cycles deaths -> damage")

                T.assertEqual(ns.Actions.FormatStatAmount(950), "950", "formats <1k")
                T.assertEqual(ns.Actions.FormatStatAmount(1520), "1.52k", "formats 1k..10k")
                T.assertEqual(ns.Actions.FormatStatAmount(45230), "45.2k", "formats 10k+")
                T.assertEqual(ns.Actions.FormatStatAmount(1250000), "1.25M", "formats millions")
                T.assertEqual(ns.Actions.FormatStatDuration(45), "45s", "formats seconds")
                T.assertEqual(ns.Actions.FormatStatDuration(134), "2m 14s", "formats minutes+seconds")

                -- Without C_DamageMeter
                local s0 = ns.Actions.GetDamageMeterStatus()
                T.assertFalse(s0.supported, "unsupported without C_DamageMeter")

                -- With C_DamageMeter available and CVar off
                local cvarVal = false
                local resetCalled = false
                _G.C_DamageMeter = {
                    IsDamageMeterAvailable = function() return true, "" end,
                    GetCombatSessionFromType = function() return nil end,
                    ResetAllCombatSessions = function() resetCalled = true end,
                }
                _G.C_CVar = {
                    GetCVarBool = function(name)
                        if name == "damageMeterEnabled" then return cvarVal end
                        return false
                    end,
                    SetCVar = function(name, val)
                        if name == "damageMeterEnabled" then cvarVal = (val == "1" or val == true) end
                    end,
                }

                local s1 = ns.Actions.GetDamageMeterStatus()
                T.assertTrue(s1.supported, "supported with C_DamageMeter")
                T.assertTrue(s1.available, "available true")
                T.assertFalse(s1.enabled, "cvar initially false")
                T.assertTrue(s1.canEnable, "can enable via C_CVar")

                T.assertTrue(ns.Actions.EnableDamageMeter(), "enables damageMeterEnabled CVar")
                T.assertTrue(cvarVal, "CVar flipped to true")

                T.assertTrue(ns.Actions.ResetDamageMeter(), "resets sessions")
                T.assertTrue(resetCalled, "ResetAllCombatSessions called")
            end,
        },
        {
            name = "Reads sessions, sources, spell breakdowns, and builds party chat reports",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                _G.Enum = {
                    DamageMeterType = {
                        DamageDone = 0,
                        HealingDone = 2,
                        Deaths = 9,
                    },
                    DamageMeterSessionType = {
                        Overall = 0,
                        Current = 1,
                    },
                }

                _G.C_Spell = {
                    GetSpellName = function(id)
                        if id == 133 then return "Fireball" end
                        if id == 2136 then return "Fire Blast" end
                        return nil
                    end,
                    GetSpellTexture = function(id)
                        return 100000 + id
                    end,
                }

                _G.C_DamageMeter = {
                    IsDamageMeterAvailable = function() return true, "" end,
                    GetAvailableCombatSessions = function()
                        return {
                            { sessionID = 1, name = "Trash Pull 1", durationSeconds = 32 },
                            { sessionID = 2, name = "Edwin VanCleef", durationSeconds = 95 },
                        }
                    end,
                    GetCombatSessionFromType = function(sessionType, meterType)
                        return {
                            maxAmount = 45200,
                            totalAmount = 75200,
                            durationSeconds = 120,
                            combatSources = {
                                {
                                    sourceGUID = "Player-1001-0000AAAA",
                                    name = "Aria Thornfield-Camelot",
                                    classFilename = "MAGE",
                                    specIconID = 135810,
                                    totalAmount = 45200,
                                    amountPerSecond = 376.6,
                                    isLocalPlayer = true,
                                },
                                {
                                    sourceGUID = "Player-1001-0000BBBB",
                                    name = "Borin Ironbrook-Camelot",
                                    classFilename = "HUNTER",
                                    specIconID = 132164,
                                    totalAmount = 30000,
                                    amountPerSecond = 250,
                                    isLocalPlayer = false,
                                },
                                {
                                    sourceGUID = "Player-1001-0000CCCC",
                                    name = "Zero Guy",
                                    classFilename = "PRIEST",
                                    totalAmount = 0,
                                    amountPerSecond = 0,
                                },
                            },
                        }
                    end,
                    GetCombatSessionSourceFromType = function(sessionType, meterType, guid)
                        return {
                            maxAmount = 30000,
                            totalAmount = 45200,
                            combatSpells = {
                                { spellID = 133, totalAmount = 30000, amountPerSecond = 250, overkillAmount = 1200, isAvoidable = false, isDeadly = false },
                                { spellID = 2136, totalAmount = 15200, amountPerSecond = 126.6, overkillAmount = 0, isAvoidable = true, isDeadly = false },
                            },
                        }
                    end,
                }

                local sessions = ns.Actions.GetDamageMeterSessions()
                T.assertEqual(#sessions, 4, "Overall + Current + 2 recorded fights")
                T.assertEqual(sessions[3].label, "Edwin VanCleef", "most recent fight ordered first")
                T.assertEqual(sessions[3].key, "id:2", "fight key formatted")

                local overall = ns.Actions.ResolveDamageMeterSession("overall")
                local data = ns.Actions.GetDamageMeterSessionData(overall, "damage")
                T.assertTrue(data ~= nil, "session data returned")
                T.assertFalse(data.hasSecrets, "non-secret data")
                T.assertEqual(#data.sources, 2, "zero-damage entry filtered out")
                T.assertEqual(data.sources[1].rank, 1, "rank 1")
                T.assertEqual(data.sources[1].classFilename, "MAGE", "class preserved")
                T.assertEqual(data.sources[1].specIconID, 135810, "spec icon preserved")

                local spells = ns.Actions.GetDamageMeterSourceSpells(overall, "damage", data.sources[1])
                T.assertEqual(#spells, 2, "2 spells returned")
                T.assertEqual(spells[1].name, "Fireball", "resolved spell name via C_Spell")
                T.assertEqual(spells[1].icon, 100133, "resolved spell texture")
                T.assertEqual(spells[1].overkillAmount, 1200, "overkill preserved")
                T.assertTrue(spells[2].isAvoidable, "avoidable flag preserved")

                local lines, err = ns.Actions.BuildDamageMeterReportLines(data, 5)
                T.assertNil(err, "no report error")
                T.assertEqual(#lines, 3, "header + 2 player lines")
                T.assertTrue(lines[1]:find("Damage", 1, true) ~= nil, "header contains metric label")
                T.assertTrue(lines[2]:find("Aria Thornfield", 1, true) ~= nil, "realm stripped in report")
                T.assertTrue(lines[2]:find("45.2k", 1, true) ~= nil, "amount formatted in report")
            end,
        },
        {
            name = "Handles 12.0 secret values without arithmetic/comparison errors and blocks secret chat reports",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()

                local secretTag = { __secret = true }
                local function makeSecret(val)
                    return setmetatable({ v = val }, {
                        __index = secretTag,
                        __lt = function() error("attempt to compare secret value") end,
                        __le = function() error("attempt to compare secret value") end,
                        __add = function() error("attempt to perform arithmetic on secret value") end,
                        __div = function() error("attempt to perform arithmetic on secret value") end,
                    })
                end

                _G.issecretvalue = function(v)
                    return type(v) == "table" and getmetatable(v) ~= nil and v.__secret == true
                end

                local secMax = makeSecret(50000)
                local secAmt = makeSecret(50000)
                local secRate = makeSecret(400)
                local secName = makeSecret("Aria")
                local secGuid = makeSecret("Player-1001-SECRET")

                _G.C_DamageMeter = {
                    IsDamageMeterAvailable = function() return true, "" end,
                    GetCombatSessionFromType = function()
                        return {
                            maxAmount = secMax,
                            totalAmount = secMax,
                            combatSources = {
                                {
                                    sourceGUID = secGuid,
                                    name = secName,
                                    classFilename = "MAGE",
                                    totalAmount = secAmt,
                                    amountPerSecond = secRate,
                                    isLocalPlayer = true,
                                },
                            },
                        }
                    end,
                }

                local overall = ns.Actions.ResolveDamageMeterSession("overall")
                local data = ns.Actions.GetDamageMeterSessionData(overall, "damage")
                T.assertTrue(data ~= nil, "secret session returned safely")
                T.assertTrue(data.hasSecrets, "flagged hasSecrets")
                T.assertTrue(data.maxIsSecret, "flagged maxIsSecret")
                T.assertEqual(#data.sources, 1, "secret source kept for native StatusBar display")
                T.assertTrue(data.sources[1].amountIsSecret, "amountIsSecret flagged")
                T.assertTrue(data.sources[1].nameIsSecret, "nameIsSecret flagged")
                T.assertEqual(data.sources[1].totalAmount, secAmt, "raw secret amount passed through")
                T.assertEqual(data.sources[1].name, secName, "raw secret name passed through")

                local lines, err = ns.Actions.BuildDamageMeterReportLines(data, 5)
                T.assertEqual(#lines, 0, "refuses to build chat report from secret values")
                T.assertTrue(type(err) == "string" and err ~= "", "returns user-friendly secret restriction message")
            end,
        },
        {
            name = "Scopes stats per party, snapshots on archive, and preserves archived scoreboards",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local resetCount = 0
                local sessionData = {
                    maxAmount = 32000,
                    totalAmount = 50000,
                    durationSeconds = 85,
                    combatSources = {
                        {
                            sourceGUID = "Player-1001-0000AAAA",
                            name = "Aria Thornfield-Camelot",
                            classFilename = "MAGE",
                            specIconID = 135810,
                            totalAmount = 32000,
                            amountPerSecond = 376.5,
                            isLocalPlayer = true,
                        },
                        {
                            sourceGUID = "Player-1001-0000BBBB",
                            name = "Borin Ironbrook-Camelot",
                            classFilename = "HUNTER",
                            totalAmount = 18000,
                            amountPerSecond = 211.7,
                            isLocalPlayer = false,
                        },
                    },
                }

                _G.Enum = {
                    DamageMeterType = { DamageDone = 0, HealingDone = 2, Absorbs = 4, Interrupts = 5, Dispels = 6, DamageTaken = 7, AvoidableDamageTaken = 8, Deaths = 9 },
                    DamageMeterSessionType = { Overall = 0, Current = 1 },
                }
                _G.C_Spell = {
                    GetSpellName = function(id) return id == 133 and "Fireball" or nil end,
                    GetSpellTexture = function(id) return 100000 + id end,
                }
                _G.C_DamageMeter = {
                    IsDamageMeterAvailable = function() return true, "" end,
                    GetCombatSessionFromType = function(_, meterType)
                        if meterType == 0 then
                            return sessionData
                        end
                        return nil
                    end,
                    GetCombatSessionSourceFromType = function(_, meterType)
                        if meterType == 0 and sessionData then
                            return {
                                maxAmount = 32000,
                                totalAmount = 32000,
                                combatSpells = {
                                    { spellID = 133, totalAmount = 32000, amountPerSecond = 376.5 },
                                },
                            }
                        end
                        return nil
                    end,
                    ResetAllCombatSessions = function()
                        resetCount = resetCount + 1
                        sessionData = nil
                    end,
                }

                -- Join Party A (new party)
                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                local partyA, isNewA = ns.Store.SyncActiveParty("Party-A")
                T.assertTrue(partyA ~= nil, "party A created")
                T.assertTrue(isNewA, "party A flagged as new")

                -- Re-syncing same party (e.g. /reload) does NOT flag as new
                local sameA, isNewReload = ns.Store.SyncActiveParty("Party-A")
                T.assertEqual(sameA.id, partyA.id, "same party preserved")
                T.assertFalse(isNewReload, "reload sync is not a new party")

                -- Leave Party A (with no chat or loot, only combat stats!) -> archived with snapshot
                ns.Store.ArchiveActiveParty()
                local archivedA = ns.Store.GetPartyById(partyA.id)
                T.assertTrue(archivedA ~= nil, "party A kept in archive because it has stats")
                T.assertFalse(archivedA.active, "party A marked archived")

                local archData = ns.Actions.GetArchivedPartyStatsData(archivedA, "damage")
                T.assertTrue(archData ~= nil, "archived stats data readable")
                T.assertEqual(#archData.sources, 2, "both party A members preserved")
                T.assertEqual(archData.sources[1].totalAmount, 32000, "party A top damage preserved")
                local archSpells = ns.Actions.GetArchivedSourceSpells(archData.sources[1])
                T.assertEqual(#archSpells, 1, "archived top spell preserved")
                T.assertEqual(archSpells[1].name, "Fireball", "archived spell name preserved")

                -- Join Party B -> new party resets C_DamageMeter so Party A doesn't leak in
                Mock.SetState({ inGroup = true, zoneName = "Shadowfang Keep" })
                local partyB, isNewB = ns.Store.SyncActiveParty("Party-B")
                T.assertTrue(isNewB, "party B flagged as new")
                ns.Actions.ResetDamageMeter()
                T.assertEqual(resetCount, 1, "C_DamageMeter reset for Party B")

                -- Party A's archived snapshot is completely untouched
                local stillA = ns.Actions.GetArchivedPartyStatsData(archivedA, "damage")
                T.assertEqual(stillA.sources[1].totalAmount, 32000, "party A snapshot unaffected by Party B reset")
            end,
        },
        {
            name = "ApplyBlizzardDamageMeterVisibility keeps damageMeterEnabled on while hiding Blizzard widget and respecting Edit Mode",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local cvarVal = "0"
                _G.C_CVar = {
                    GetCVarBool = function(name)
                        if name == "damageMeterEnabled" then
                            return cvarVal == "1"
                        end
                        return false
                    end,
                    SetCVar = function(name, val)
                        if name == "damageMeterEnabled" then
                            cvarVal = tostring(val)
                        end
                    end,
                }

                local function makeMockDMFrame(children)
                    local f = {
                        _alpha = 1,
                        _mouse = true,
                        _wheel = true,
                        _shown = true,
                    }
                    function f:SetAlpha(a) self._alpha = a end
                    function f:GetAlpha() return self._alpha end
                    function f:EnableMouse(m) self._mouse = m and true or false end
                    function f:EnableMouseWheel(w) self._wheel = w and true or false end
                    function f:Show() self._shown = true end
                    function f:Hide() self._shown = false end
                    function f:IsShown() return self._shown end
                    function f:GetChildren()
                        if children then
                            return unpack(children)
                        end
                    end
                    return f
                end

                local dmChild = makeMockDMFrame()
                local dmRoot = makeMockDMFrame({ dmChild })
                local dmWin1Bar = makeMockDMFrame()
                local dmWin1 = makeMockDMFrame({ dmWin1Bar })
                _G.DamageMeter = dmRoot
                _G.DamageMeterSessionWindow1 = dmWin1

                local editMode = makeMockDMFrame()
                editMode:Hide()
                _G.EditModeManagerFrame = editMode

                -- Default is false: leaves widget untouched
                T.assertFalse(ns.Store.GetHideBlizzardDamageMeter(), "hideBlizzardDamageMeter defaults to false")
                ns.Actions.ApplyBlizzardDamageMeterVisibility()
                T.assertEqual(cvarVal, "0", "CVar unchanged when setting is off")
                T.assertEqual(dmRoot:GetAlpha(), 1, "DamageMeter alpha stays 1 when setting is off")

                -- Turning on enables CVar and hides root, window, and children
                ns.Store.SetHideBlizzardDamageMeter(true)
                ns.Actions.ApplyBlizzardDamageMeterVisibility()
                T.assertEqual(cvarVal, "1", "damageMeterEnabled forced on so Squawker keeps recording")
                T.assertEqual(dmRoot:GetAlpha(), 0, "DamageMeter alpha set to 0")
                T.assertEqual(dmChild:GetAlpha(), 0, "DamageMeter child alpha set to 0")
                T.assertEqual(dmWin1:GetAlpha(), 0, "DamageMeterSessionWindow1 alpha set to 0")
                T.assertEqual(dmWin1Bar:GetAlpha(), 0, "DamageMeterSessionWindow1 child alpha set to 0")
                T.assertFalse(dmRoot._mouse, "DamageMeter mouse disabled while hidden")
                T.assertFalse(dmWin1._mouse, "DamageMeterSessionWindow1 mouse disabled while hidden")
                T.assertFalse(dmWin1._wheel, "DamageMeterSessionWindow1 wheel disabled while hidden")

                -- Opening Edit Mode temporarily restores visibility
                editMode:Show()
                ns.Actions.ApplyBlizzardDamageMeterVisibility()
                T.assertEqual(dmRoot:GetAlpha(), 1, "DamageMeter visible during Edit Mode")
                T.assertEqual(dmWin1:GetAlpha(), 1, "DamageMeterSessionWindow1 visible during Edit Mode")
                T.assertTrue(dmRoot._mouse, "DamageMeter mouse enabled during Edit Mode")

                -- Closing Edit Mode re-hides it
                editMode:Hide()
                ns.Actions.ApplyBlizzardDamageMeterVisibility()
                T.assertEqual(dmRoot:GetAlpha(), 0, "DamageMeter hidden again after Edit Mode")
                T.assertEqual(dmWin1:GetAlpha(), 0, "DamageMeterSessionWindow1 hidden again after Edit Mode")

                -- Turning off setting restores widget visibility
                ns.Store.SetHideBlizzardDamageMeter(false)
                ns.Actions.ApplyBlizzardDamageMeterVisibility()
                T.assertEqual(dmRoot:GetAlpha(), 1, "DamageMeter alpha restored when setting turned off")
                T.assertEqual(dmWin1:GetAlpha(), 1, "DamageMeterSessionWindow1 alpha restored when setting turned off")
                T.assertTrue(dmRoot._mouse, "DamageMeter mouse restored when setting turned off")

                -- During combat lockdown, sets alpha only and defers EnableMouse/child walk until combat ends
                local inCombat = true
                _G.InCombatLockdown = function() return inCombat end
                ns.Store.SetHideBlizzardDamageMeter(true)
                ns.Actions.ApplyBlizzardDamageMeterVisibility()
                T.assertEqual(dmRoot:GetAlpha(), 0, "DamageMeter alpha still hidden during combat")
                T.assertTrue(dmRoot._mouse, "DamageMeter EnableMouse deferred during combat")
                T.assertEqual(dmChild:GetAlpha(), 1, "child tree walk skipped during combat")

                inCombat = false
                ns.Actions.FlushDeferredDamageMeterVisibility()
                T.assertFalse(dmRoot._mouse, "DamageMeter EnableMouse applied after combat")
                T.assertEqual(dmChild:GetAlpha(), 0, "child tree hidden after combat")

                -- Disabling hiding during combat restores mouse/children once combat ends
                inCombat = true
                ns.Store.SetHideBlizzardDamageMeter(false)
                ns.Actions.ApplyBlizzardDamageMeterVisibility()
                T.assertEqual(dmRoot:GetAlpha(), 1, "DamageMeter alpha restored during combat")
                T.assertFalse(dmRoot._mouse, "DamageMeter EnableMouse restore deferred during combat")

                inCombat = false
                ns.Actions.FlushDeferredDamageMeterVisibility()
                T.assertTrue(dmRoot._mouse, "DamageMeter EnableMouse restored after combat")
                T.assertEqual(dmChild:GetAlpha(), 1, "child tree alpha restored after combat")

                _G.InCombatLockdown = nil
                _G.DamageMeter = nil
                _G.DamageMeterSessionWindow1 = nil
                _G.EditModeManagerFrame = nil
            end,
        },
        {
            name = "Preserves per-fight archived encounter splits with a session cap and exposes them to the session picker",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                _G.Enum = {
                    DamageMeterType = { DamageDone = 0, HealingDone = 2, Absorbs = 4, Interrupts = 5, Dispels = 6, DamageTaken = 7, AvoidableDamageTaken = 8, Deaths = 9 },
                    DamageMeterSessionType = { Overall = 0, Current = 1 },
                }
                _G.C_Spell = {
                    GetSpellName = function(id)
                        if id == 133 then return "Fireball" end
                        if id == 2136 then return "Fire Blast" end
                        return "Spell #" .. tostring(id)
                    end,
                    GetSpellTexture = function(id) return 100000 + id end,
                }

                -- Build 18 sessions to also verify the 15-session SavedVariables cap
                local available = {}
                for i = 1, 18 do
                    table.insert(available, {
                        sessionID = i,
                        name = (i == 18) and "Edwin VanCleef" or ((i == 17) and "Mr. Smite" or ("Trash Pull " .. i)),
                        durationSeconds = 20 + i,
                    })
                end

                _G.C_DamageMeter = {
                    IsDamageMeterAvailable = function() return true, "" end,
                    GetAvailableCombatSessions = function() return available end,
                    GetCombatSessionFromType = function(_, meterType)
                        if meterType ~= 0 then return nil end
                        return {
                            maxAmount = 50000,
                            totalAmount = 80000,
                            durationSeconds = 400,
                            combatSources = {
                                {
                                    sourceGUID = "Player-1001-0000AAAA",
                                    name = "Aria Thornfield-Camelot",
                                    classFilename = "MAGE",
                                    totalAmount = 50000,
                                    amountPerSecond = 125,
                                    isLocalPlayer = true,
                                },
                            },
                        }
                    end,
                    GetCombatSessionFromID = function(sessionID, meterType)
                        if meterType ~= 0 then return nil end
                        return {
                            maxAmount = sessionID * 1000,
                            totalAmount = sessionID * 1500,
                            durationSeconds = 20 + sessionID,
                            combatSources = {
                                {
                                    sourceGUID = "Player-1001-0000AAAA",
                                    name = "Aria Thornfield-Camelot",
                                    classFilename = "MAGE",
                                    totalAmount = sessionID * 1000,
                                    amountPerSecond = 100,
                                    isLocalPlayer = true,
                                },
                            },
                        }
                    end,
                    GetCombatSessionSourceFromType = function(_, meterType)
                        if meterType ~= 0 then return nil end
                        return {
                            maxAmount = 50000,
                            totalAmount = 50000,
                            combatSpells = { { spellID = 133, totalAmount = 50000, amountPerSecond = 125 } },
                        }
                    end,
                    GetCombatSessionSourceFromID = function(sessionID, meterType)
                        if meterType ~= 0 then return nil end
                        return {
                            maxAmount = sessionID * 1000,
                            totalAmount = sessionID * 1000,
                            combatSpells = { { spellID = 2136, totalAmount = sessionID * 1000, amountPerSecond = 100 } },
                        }
                    end,
                }

                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                local party = ns.Store.SyncActiveParty("Party-SPLITS")
                ns.Store.ArchiveActiveParty()
                local archived = ns.Store.GetPartyById(party.id)
                T.assertTrue(archived ~= nil, "party archived")

                -- Overall + 15 capped encounter splits (most recent first)
                local sessions = ns.Actions.GetArchivedPartyStatSessions(archived)
                T.assertEqual(#sessions, 16, "Run Overall + 15 capped encounter splits")
                T.assertEqual(sessions[1].key, "archived", "first option is Run Overall")
                T.assertEqual(sessions[2].label, "Edwin VanCleef", "most recent boss split preserved first")
                T.assertEqual(sessions[2].key, "id:18", "boss split key preserved")
                T.assertEqual(sessions[3].label, "Mr. Smite", "second most recent boss split preserved")

                -- Overall data still works by default
                local overallData = ns.Actions.GetArchivedPartyStatsData(archived, "damage")
                T.assertTrue(overallData ~= nil and overallData.isArchived, "overall data flagged as archived")
                T.assertEqual(overallData.sources[1].totalAmount, 50000, "overall damage preserved")

                -- Per-boss split data & spell breakdown work when selected by sessionKey
                local bossData = ns.Actions.GetArchivedPartyStatsData(archived, "damage", "id:18")
                T.assertTrue(bossData ~= nil and bossData.isArchived, "boss split flagged as archived")
                T.assertEqual(bossData.session.label, "Edwin VanCleef", "boss session label preserved")
                T.assertEqual(bossData.sources[1].totalAmount, 18000, "boss split damage preserved")
                local bossSpells = ns.Actions.GetArchivedSourceSpells(bossData.sources[1])
                T.assertEqual(#bossSpells, 1, "boss split spell breakdown preserved")
                T.assertEqual(bossSpells[1].name, "Fire Blast", "boss split spell name preserved")

                -- Unknown sessionKey gracefully falls back to Run Overall
                local fallbackData = ns.Actions.GetArchivedPartyStatsData(archived, "damage", "id:999")
                T.assertEqual(fallbackData.session.key, "archived", "unknown split falls back to Run Overall")
                T.assertEqual(fallbackData.sources[1].totalAmount, 50000, "fallback returns Overall damage")
            end,
        },
        {
            name = "SnapshotActivePartyStats caches unchanged historical splits across post-combat snapshots",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                _G.Enum = {
                    DamageMeterType = { DamageDone = 0, HealingDone = 2, Absorbs = 4, Interrupts = 5, Dispels = 6, DamageTaken = 7, AvoidableDamageTaken = 8, Deaths = 9 },
                    DamageMeterSessionType = { Overall = 0, Current = 1 },
                }

                local available = {
                    { sessionID = 1, name = "Pull 1", durationSeconds = 30 },
                    { sessionID = 2, name = "Boss 1", durationSeconds = 90 },
                }
                local queriedById = {}

                _G.C_DamageMeter = {
                    IsDamageMeterAvailable = function() return true, "" end,
                    GetAvailableCombatSessions = function() return available end,
                    GetCombatSessionFromType = function(_, meterType)
                        if meterType ~= 0 then return nil end
                        return {
                            maxAmount = 20000,
                            totalAmount = 20000,
                            durationSeconds = 120,
                            combatSources = {
                                { sourceGUID = "Player-1001-0000AAAA", name = "Aria", classFilename = "MAGE", totalAmount = 20000, amountPerSecond = 166, isLocalPlayer = true },
                            },
                        }
                    end,
                    GetCombatSessionFromID = function(sessionID, meterType)
                        if meterType == 0 then
                            queriedById[sessionID] = (queriedById[sessionID] or 0) + 1
                            return {
                                maxAmount = sessionID * 1000,
                                totalAmount = sessionID * 1000,
                                durationSeconds = 30 * sessionID,
                                combatSources = {
                                    { sourceGUID = "Player-1001-0000AAAA", name = "Aria", classFilename = "MAGE", totalAmount = sessionID * 1000, amountPerSecond = 100, isLocalPlayer = true },
                                },
                            }
                        end
                        return nil
                    end,
                }

                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                local party = ns.Store.SyncActiveParty("Party-CACHE")

                -- First snapshot queries both session 1 and session 2
                T.assertTrue(ns.Actions.SnapshotActivePartyStats(party), "initial snapshot saved")
                T.assertEqual(queriedById[1], 1, "session 1 queried once initially")
                T.assertEqual(queriedById[2], 1, "session 2 queried once initially")

                -- New fight (session 3) completes -> second snapshot only queries newest session 3, reusing 1 & 2
                table.insert(available, { sessionID = 3, name = "Boss 2", durationSeconds = 110 })
                T.assertTrue(ns.Actions.SnapshotActivePartyStats(party), "second snapshot saved")
                T.assertEqual(queriedById[1], 1, "historical session 1 reused from cache without re-querying")
                T.assertEqual(queriedById[2], 1, "historical session 2 reused from cache without re-querying")
                T.assertEqual(queriedById[3], 1, "new session 3 queried once")
                T.assertEqual(#party.stats.sessions, 3, "all 3 sessions preserved")
            end,
        },
        {
            name = "GetDeathRecapSpellRows and SnapshotActivePartyStats extract, guard secrets, and archive death recaps (#205)",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local recapEvents = {
                    [42] = {
                        {
                            event = "SPELL_DAMAGE",
                            spellId = 18392,
                            spellName = "Fireball",
                            sourceName = "Onyxia",
                            amount = 3800,
                            overkill = 450,
                            currentHP = 0,
                            timestamp = 100.5,
                        },
                        {
                            event = "SWING_DAMAGE",
                            sourceName = "Onyxia",
                            amount = 1400,
                            currentHP = 3350,
                            timestamp = 99.1,
                        },
                        {
                            event = "ENVIRONMENTAL_DAMAGE",
                            environmentalType = "LAVA",
                            amount = 600,
                            currentHP = 4750,
                            timestamp = 97.5,
                        },
                    },
                    [99] = {
                        {
                            event = "SPELL_DAMAGE",
                            spellId = 18392,
                            spellName = "__SECRET__",
                            sourceName = "__SECRET__",
                            amount = "__SECRET__",
                            timestamp = 200.0,
                        },
                    },
                }

                _G.C_DeathRecap = {
                    HasRecapEvents = function(id) return recapEvents[id] ~= nil end,
                    GetRecapEvents = function(id) return recapEvents[id] or {} end,
                    GetRecapMaxHealth = function(id) return id == 42 and 5400 or nil end,
                }
                _G.issecretvalue = function(v)
                    return v == "__SECRET__"
                end

                local rows = ns.Actions.GetDeathRecapSpellRows(42, 8)
                T.assertEqual(#rows, 3, "extracted 3 death recap events")
                T.assertTrue(rows[1].isDeathRecap, "row 1 marked isDeathRecap")
                T.assertTrue(rows[1].isDeadly, "killing blow marked isDeadly")
                T.assertEqual(rows[1].name, "Fireball", "spell name preserved")
                T.assertEqual(rows[1].sourceName, "Onyxia", "attacker sourceName preserved")
                T.assertEqual(rows[1].totalAmount, 3800, "damage amount preserved")
                T.assertEqual(rows[1].overkillAmount, 450, "overkill preserved")
                T.assertEqual(rows[1].currentHP, 0, "remaining HP preserved")
                T.assertEqual(rows[1].maxHealth, 5400, "maxHealth preserved")
                T.assertEqual(rows[1].relativeTime, 0, "killing blow relativeTime is 0")

                T.assertEqual(rows[2].name, "Melee", "SWING_DAMAGE labeled Melee")
                T.assertFalse(rows[2].isDeadly, "non-fatal hit not marked deadly")
                T.assertTrue(math.abs(rows[2].relativeTime - (-1.4)) < 0.01, "relativeTime computed vs killing blow")

                T.assertEqual(rows[3].name, "Lava", "ENVIRONMENTAL_DAMAGE formatted cleanly")

                -- Secret fields do not throw and preserve amountIsSecret
                local secretRows = ns.Actions.GetDeathRecapSpellRows(99, 8)
                T.assertEqual(#secretRows, 1, "secret recap event handled safely")
                T.assertTrue(secretRows[1].amountIsSecret, "flags secret damage amount")
                T.assertNil(secretRows[1].sourceName, "drops secret sourceName")

                -- GetDamageMeterSourceSpells routes Deaths metric with deathRecapID through C_DeathRecap
                -- and SnapshotActivePartyStats + GetArchivedSourceSpells preserves recap rows across archival
                _G.Enum = {
                    DamageMeterType = { DamageDone = 0, Deaths = 9 },
                    DamageMeterSessionType = { Overall = 0, Current = 1 },
                }
                _G.C_DamageMeter = {
                    IsDamageMeterAvailable = function() return true, "" end,
                    GetAvailableCombatSessions = function() return {} end,
                    GetCombatSessionFromType = function(_, meterType)
                        if meterType == 9 then
                            return {
                                maxAmount = 1,
                                totalAmount = 1,
                                durationSeconds = 120,
                                combatSources = {
                                    {
                                        sourceGUID = "Player-1001-0000DEAD",
                                        name = "Borin",
                                        classFilename = "WARRIOR",
                                        totalAmount = 1,
                                        deathRecapID = 42,
                                        deathTimeSeconds = 85,
                                    },
                                },
                            }
                        end
                        return nil
                    end,
                }

                Mock.SetState({ inGroup = true, zoneName = "Onyxia's Lair" })
                local party = ns.Store.SyncActiveParty("Party-RECAP")
                T.assertTrue(ns.Actions.SnapshotActivePartyStats(party), "snapshot captured deaths metric with recap")
                local archData = ns.Actions.GetArchivedPartyStatsData(party, "deaths")
                T.assertNotNil(archData, "archived deaths data present")
                T.assertEqual(#archData.sources, 1, "1 archived death source")
                local archSpells = ns.Actions.GetArchivedSourceSpells(archData.sources[1])
                T.assertEqual(#archSpells, 3, "archived death recap rows preserved")
                T.assertTrue(archSpells[1].isDeathRecap, "archived row retains isDeathRecap")
                T.assertEqual(archSpells[1].sourceName, "Onyxia", "archived row retains sourceName")
                T.assertEqual(archSpells[1].overkillAmount, 450, "archived row retains overkillAmount")

                _G.C_DeathRecap = nil
                _G.C_DamageMeter = nil
                _G.Enum = nil
                _G.issecretvalue = nil
            end,
        },
    })
end
