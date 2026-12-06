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

                local calls = { toggle = 0, settingsToggle = 0 }
                ns.UI = {
                    Toggle = function() calls.toggle = calls.toggle + 1 end,
                    SettingsWindow = {
                        Toggle = function() calls.settingsToggle = calls.settingsToggle + 1 end,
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

                run("help")
                run("?")
                run("boguscmd")

                _G.print = origPrint
                local joined = table.concat(printed, "\n")
                T.assertTrue(joined:find("/squawk settings", 1, true) ~= nil, "help output lists /squawk settings")
                T.assertTrue(joined:find("Unknown command 'boguscmd'", 1, true) ~= nil, "unknown command prints hint")
            end,
        },
    })
end
