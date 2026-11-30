---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Core/Slash", {
        {
            name = "Slash commands route window toggles and subcommands accurately",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                local calls = {
                    toggle = 0, show = 0, hide = 0, refresh = 0, resetFilters = 0,
                    chatToggle = 0, chatRefresh = 0, partySubTabs = {},
                    analyticsToggle = 0, settingsToggle = 0, minimapToggle = 0,
                }
                ns.UI = {
                    Toggle = function() calls.toggle = calls.toggle + 1 end,
                    Show = function() calls.show = calls.show + 1 end,
                    Hide = function() calls.hide = calls.hide + 1 end,
                    Refresh = function() calls.refresh = calls.refresh + 1 end,
                    ResetFilters = function() calls.resetFilters = calls.resetFilters + 1 end,
                    MainWindow = {
                        ToggleTab = function(tab)
                            if tab == "analytics" then
                                calls.analyticsToggle = calls.analyticsToggle + 1
                            end
                        end,
                    },
                    ChatWindow = {
                        Toggle = function() calls.chatToggle = calls.chatToggle + 1 end,
                        Refresh = function() calls.chatRefresh = calls.chatRefresh + 1 end,
                        OpenParty = function(_, tab) table.insert(calls.partySubTabs, tab) end,
                    },
                    SettingsWindow = {
                        Toggle = function() calls.settingsToggle = calls.settingsToggle + 1 end,
                    },
                    MinimapButton = {
                        Toggle = function()
                            calls.minimapToggle = calls.minimapToggle + 1
                            return true
                        end,
                    },
                }

                Mock.LoadModule("addons/Yapper/src/Core/Slash.lua", "Yapper", ns)
                T.assertEqual(_G["SLASH_YAPPER1"], "/yap", "registers /yap")
                T.assertEqual(_G["SLASH_YAPPER2"], "/yapper", "registers /yapper")

                local run = SlashCmdList["YAPPER"]
                run("")
                T.assertEqual(calls.toggle, 1, "empty /yap toggles main UI")
                run("show")
                T.assertEqual(calls.show, 1, "/yap show")
                run("hide")
                T.assertEqual(calls.hide, 1, "/yap hide")
                run("chat")
                T.assertEqual(calls.chatToggle, 1, "/yap chat")
                run("analytics")
                run("stats")
                run("meter")
                T.assertEqual(calls.analyticsToggle, 3, "analytics/stats/meter aliases toggle analytics tab")
                run("party")
                T.assertEqual(calls.partySubTabs[1], "roster", "/yap party opens party roster tab")
                run("loot")
                T.assertEqual(calls.partySubTabs[2], "loot", "/yap loot opens party loot tab")
                run("settings")
                run("options")
                run("config")
                T.assertEqual(calls.settingsToggle, 3, "settings/options/config aliases all toggle settings")
                run("minimap")
                T.assertEqual(calls.minimapToggle, 1, "/yap minimap")
            end,
        },
        {
            name = "/yap reset enforces confirmation for reset all and clears session for reset session",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                local refreshed = 0
                local filtersReset = 0
                ns.UI = {
                    Refresh = function() refreshed = refreshed + 1 end,
                    ResetFilters = function() filtersReset = filtersReset + 1 end,
                    ChatWindow = { Refresh = function() end },
                }
                Mock.LoadModule("addons/Yapper/src/Core/Slash.lua", "Yapper", ns)
                local run = SlashCmdList["YAPPER"]

                ns.Store.RecordMessage("hi", "Borin-Camelot", "General", "General - Durotar", "Player-1001-0000BBBB", 1)

                -- Reset session clears session only
                run("reset session")
                T.assertEqual(#ns.Store.GetLeaderboard("session"), 0, "session cleared")
                T.assertEqual(#ns.Store.GetLeaderboard("all"), 1, "all-time intact")
                T.assertEqual(refreshed, 1, "UI refreshed")

                -- Reset all without confirm is blocked
                run("reset all")
                T.assertEqual(#ns.Store.GetLeaderboard("all"), 1, "reset all without confirm does not wipe data")

                -- Reset all confirm wipes everything
                run("reset all confirm")
                T.assertEqual(#ns.Store.GetLeaderboard("all"), 0, "reset all confirm wipes data")
                T.assertEqual(filtersReset, 1, "UI filters reset on wipe")
            end,
        },
        {
            name = "/yap top, factions, zones, who, and unknown commands execute cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()
                ns.UI = { Toggle = function() end }
                Mock.LoadModule("addons/Yapper/src/Core/Slash.lua", "Yapper", ns)

                local printed = {}
                local origPrint = _G.print
                _G.print = function(msg) table.insert(printed, tostring(msg)) end

                Mock.SetGuidInfo("Player-1001-0000BBBB", "Hunter", "HUNTER", "Orc", "Orc", 2, "Borin Ironbrook", "Camelot")
                ns.Store.RecordMessage("hello barrens", "Borin Ironbrook-Camelot", "General", "General - The Barrens", "Player-1001-0000BBBB", 10)

                local run = SlashCmdList["YAPPER"]
                run("top all 5")
                run("factions all")
                run("zones all 3")
                run("who Borin")
                run("who")
                run("boguscmd")

                _G.print = origPrint
                T.assertTrue(#printed >= 4, "slash commands printed output without error")
                local joined = table.concat(printed, "\n")
                T.assertTrue(joined:find("Borin Ironbrook", 1, true) ~= nil, "player name appeared in top/who output")
                T.assertTrue(joined:find("The Barrens", 1, true) ~= nil, "zone appeared in zones output")
                T.assertTrue(joined:find("Horde 100%", 1, true) ~= nil, "faction split reported 100% Horde")
            end,
        },
    })
end
