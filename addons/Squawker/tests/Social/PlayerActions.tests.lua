---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Social/PlayerActions", {
        {
            name = "FindUnitToken matches by GUID, full name, and WoW: Forever first-name-only UnitName",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                Mock.SetState({ inGroup = true })
                Mock.SetUnit("party1", { name = "Borin", class = "HUNTER", guid = "Player-1001-0000BBBB" })
                Mock.SetUnit("target", { name = "Kael Dawn", realm = "TwistingNether", class = "MAGE", guid = "Player-1001-0000CCCC" })

                -- First-name-only match (WoW: Forever UnitName omits surname)
                local u1 = ns.Actions.FindUnitToken("Borin Ironbrook-Camelot", "Borin Ironbrook", nil)
                T.assertEqual(u1, "party1", "matches party1 by first name")

                -- GUID match takes precedence even if name differs
                local u2 = ns.Actions.FindUnitToken("Renamed-Camelot", "Renamed", "Player-1001-0000BBBB")
                T.assertEqual(u2, "party1", "matches party1 by GUID")

                -- Cross-realm target match
                local u3 = ns.Actions.FindUnitToken("Kael Dawn-TwistingNether", "Kael Dawn-TwistingNether", nil)
                T.assertEqual(u3, "target", "matches target across realms")

                -- Missing player returns nil
                T.assertNil(ns.Actions.FindUnitToken("Nobody-Camelot", "Nobody", nil), "unknown player returns nil")
            end,
        },
        {
            name = "LookupWho updates Store on match and marks recently offline on miss",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                ns.Store.RecordMessage("lfg strat", "Borin Ironbrook-Camelot", "LFG", "LookingForGroup", "Player-1001-0000BBBB", 10)
                local sentQuery = nil
                local whoResults = {}
                _G.C_FriendList = {
                    SendWho = function(q) sentQuery = q end,
                    SetWhoToUi = function() end,
                    GetNumWhoResults = function() return #whoResults end,
                    GetWhoInfo = function(i) return whoResults[i] end,
                }

                -- 1. Successful /who match
                whoResults = {
                    {
                        fullName = "Borin Ironbrook-Camelot",
                        level = 60,
                        fullGuildName = "Knights of Camelot",
                        area = "Stratholme",
                        filename = "HUNTER",
                        classStr = "Hunter",
                        raceStr = "Orc",
                        gender = 2,
                    },
                }
                local cbFound = nil
                local started = ns.Actions.LookupWho("Borin Ironbrook-Camelot", ns.Store.GetPlayer("Borin Ironbrook-Camelot"), function(found)
                    cbFound = found
                end)
                T.assertTrue(started, "lookup started")
                T.assertTrue(ns.Actions.IsWhoPending(), "who marked pending")
                T.assertEqual(sentQuery, 'n-"Borin Ironbrook"', "sent exact name query")

                ns.Actions.OnWhoListUpdate()
                T.assertFalse(ns.Actions.IsWhoPending(), "who cleared after update")
                T.assertTrue(cbFound, "callback received found=true")
                local p = ns.Store.GetPlayer("Borin Ironbrook-Camelot")
                T.assertEqual(p.level, 60, "level stored from /who")
                T.assertEqual(p.guild, "Knights of Camelot", "guild stored from /who")
                T.assertEqual(p.lastArea, "Stratholme", "area stored from /who")

                -- 2. Miss marks player temporarily offline
                whoResults = {}
                cbFound = nil
                ns.Actions.LookupWho("Borin Ironbrook-Camelot", p, function(found)
                    cbFound = found
                end)
                ns.Actions.OnWhoListUpdate()
                T.assertFalse(cbFound, "callback received found=false")
                local pres = ns.Actions.GetPlayerPresence("Borin Ironbrook-Camelot", p)
                T.assertEqual(pres.status, "offline", "miss marks player temporarily offline")
            end,
        },
        {
            name = "HydratePlayerInfo populates net-new player from RecentAllies, Friends, or live unit without polluting Yap Meter",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                Mock.SetGuidInfo("Player-1001-0000DDDD", "Paladin", "PALADIN", "Undead", "Scourge", 2, "Mew Stairmaster", "Camelot")
                _G.C_RecentAllies = {
                    GetRecentAllyByFullName = function(name)
                        if name == "Mew Stairmaster-Camelot" then
                            return {
                                characterData = {
                                    guid = "Player-1001-0000DDDD",
                                    name = "Mew Stairmaster",
                                    fullName = "Mew Stairmaster-Camelot",
                                    level = 34,
                                    classID = 2,
                                    raceID = 5,
                                    sex = 2,
                                },
                                stateData = {
                                    isOnline = true,
                                    currentLocation = "Undercity",
                                },
                            }
                        end
                        return nil
                    end,
                }

                local p = ns.Actions.HydratePlayerInfo("Mew Stairmaster-Camelot")
                T.assertTrue(p ~= nil, "player record created")
                T.assertEqual(p.class, "PALADIN", "class hydrated from GUID")
                T.assertEqual(p.faction, "Horde", "faction derived from race")
                T.assertEqual(p.level, 34, "level hydrated from RecentAllies")
                T.assertEqual(p.lastArea, "Undercity", "zone hydrated from RecentAllies")

                -- Live unit fallback hydrates class & level
                Mock.SetUnit("target", { name = "Targetguy", class = "MAGE", guid = "Player-1001-0000TARG" })
                _G.UnitLevel = function(u) return u == "target" and 55 or 0 end
                local tp = ns.Actions.HydratePlayerInfo("Targetguy-Camelot")
                T.assertEqual(tp.class, "MAGE", "class hydrated from live target")
                T.assertEqual(tp.level, 55, "level hydrated from live target")

                local entries, total = ns.Store.GetLeaderboard("all")
                T.assertEqual(#entries, 0, "zero-message hydrated players excluded from Yap Meter")
                T.assertEqual(total, 0, "grand total remains 0")
            end,
        },
        {
            name = "InspectPlayer opens PaperDollFrame for self and inspects reachable units",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local toggled = nil
                local inspected = nil
                _G.ToggleCharacter = function(frame) toggled = frame end
                _G.CanInspect = function(unit) return unit == "party1" end
                _G.InspectUnit = function(unit) inspected = unit end

                Mock.SetState({ inGroup = true })
                Mock.SetUnit("party1", { name = "Borin", class = "HUNTER", guid = "Player-1001-0000BBBB" })

                ns.Actions.InspectPlayer("Aria Thornfield-Camelot", { name = "Aria Thornfield", guid = Mock.GetState().playerGuid })
                T.assertEqual(toggled, "PaperDollFrame", "self inspect toggles PaperDollFrame")

                ns.Actions.InspectPlayer("Borin-Camelot", { name = "Borin", guid = "Player-1001-0000BBBB" })
                T.assertEqual(inspected, "party1", "InspectUnit called on party1")
            end,
        },
        {
            name = "Cross-realm whisper, invite, and ignore preserve -Realm suffix while same-realm uses clean name",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local tells, invites, ignores = {}, {}, {}
                _G.ChatFrame_SendTell = function(target) table.insert(tells, target) end
                _G.C_PartyInfo = {
                    InviteUnit = function(target) table.insert(invites, target) end,
                }
                _G.C_FriendList = {
                    IsIgnored = function() return false end,
                    AddIgnore = function(target) table.insert(ignores, target) end,
                }
                local origPrint = _G.print
                _G.print = function() end

                -- Same realm ("Camelot") -> clean name
                ns.Actions.WhisperPlayer("Borin-Camelot", { name = "Borin" })
                ns.Actions.InvitePlayer("Borin-Camelot", { name = "Borin" })
                ns.Actions.ToggleIgnore("Borin-Camelot", { name = "Borin" })
                T.assertEqual(tells[1], "Borin", "same-realm whisper uses clean name")
                T.assertEqual(invites[1], "Borin", "same-realm invite uses clean name")
                T.assertEqual(ignores[1], "Borin", "same-realm ignore uses clean name")

                -- Cross realm ("OtherRealm") -> preserves -OtherRealm
                ns.Actions.WhisperPlayer("Kael-OtherRealm", { name = "Kael" })
                ns.Actions.InvitePlayer("Kael-OtherRealm", { name = "Kael" })
                ns.Actions.ToggleIgnore("Kael-OtherRealm", { name = "Kael" })
                T.assertEqual(tells[2], "Kael-OtherRealm", "cross-realm whisper preserves realm")
                T.assertEqual(invites[2], "Kael-OtherRealm", "cross-realm invite preserves realm")
                T.assertEqual(ignores[2], "Kael-OtherRealm", "cross-realm ignore preserves realm")

                _G.ChatFrame_SendTell = nil
                _G.print = origPrint
            end,
        },
    })
end
