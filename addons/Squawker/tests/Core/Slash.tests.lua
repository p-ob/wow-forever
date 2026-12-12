---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Core/Slash", {
        {
            name = "Slash commands route window toggle, settings aliases, help, and unknown commands cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                local calls = { toggle = 0, settingsToggle = 0, reset = 0, whatsNew = 0 }
                ns.UI = {
                    Toggle = function() calls.toggle = calls.toggle + 1 end,
                    SettingsWindow = {
                        Toggle = function() calls.settingsToggle = calls.settingsToggle + 1 end,
                    },
                    WhatsNewView = {
                        Show = function() calls.whatsNew = calls.whatsNew + 1 end,
                    },
                    MainWindow = {
                        ResetLayout = function() calls.reset = calls.reset + 1 end,
                    },
                }

                Mock.LoadModule("addons/Squawker/src/Core/Slash.lua", "Squawker", ns)
                T.assertEqual(_G["SLASH_SQUAWKER1"], "/squawk", "registers /squawk")

                local printed = {}
                local origPrint = _G.print
                _G.print = function(msg) table.insert(printed, tostring(msg)) end

                local run = SlashCmdList["SQUAWKER"]
                run("")
                run("   ")
                T.assertEqual(calls.toggle, 2, "empty /squawk toggles main UI")

                run("settings")
                run("options")
                run("config")
                run("SETTINGS")
                T.assertEqual(calls.settingsToggle, 4, "settings/options/config aliases all toggle settings")

                run("reset")
                T.assertEqual(calls.reset, 1, "/squawk reset invokes MainWindow.ResetLayout")

                run("whatsnew")
                run("changelog")
                T.assertEqual(calls.whatsNew, 2, "whatsnew and changelog aliases open WhatsNewView")

                run("help")
                run("?")
                run("boguscmd")

                _G.print = origPrint
                local joined = table.concat(printed, "\n")
                T.assertTrue(joined:find("/squawk settings", 1, true) ~= nil, "help output lists /squawk settings")
                T.assertTrue(joined:find("/squawk whatsnew", 1, true) ~= nil, "help output lists /squawk whatsnew")
                T.assertTrue(joined:find("/squawk reset", 1, true) ~= nil, "help output lists /squawk reset")
                T.assertTrue(joined:find("Unknown command 'boguscmd'", 1, true) ~= nil, "unknown command prints hint")
            end,
        },
        {
            name = "MainWindow.ResetLayout reactivates active tab when expanding a visible collapsed window without showing hidden windows",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerFull()
                ns.Store.Init()
                ns.UI.MainWindow.Init()

                local activated = 0
                local origOnActivate = ns.UI.ChatWindow.OnActivate
                ns.UI.ChatWindow.OnActivate = function()
                    activated = activated + 1
                    origOnActivate()
                end

                local frame = ns.UI.MainWindow.GetFrame()
                frame:Show()
                ns.UI.MainWindow.ToggleCollapse()
                T.assertTrue(ns.UI.MainWindow.IsCollapsed(), "window collapsed")

                activated = 0
                ns.UI.MainWindow.ResetLayout()
                T.assertFalse(ns.UI.MainWindow.IsCollapsed(), "ResetLayout expands collapsed window")
                T.assertEqual(activated, 1, "ResetLayout reactivates active tab when window is shown")

                -- Hidden collapsed window stays hidden and does not activate
                ns.UI.MainWindow.ToggleCollapse()
                frame:Hide()
                activated = 0
                ns.UI.MainWindow.ResetLayout()
                T.assertFalse(frame:IsShown(), "ResetLayout preserves hidden visibility")
                T.assertEqual(activated, 0, "ResetLayout does not activate tab while hidden")

                ns.UI.ChatWindow.OnActivate = origOnActivate
            end,
        },
    })
end
