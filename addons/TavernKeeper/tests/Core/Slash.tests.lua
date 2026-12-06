---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Core/Slash", {
        {
            name = "Slash commands route window toggle, settings aliases, help, and unknown commands cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                ns.Store.Init()

                local calls = { toggle = 0, settingsToggle = 0 }
                ns.UI = {
                    Toggle = function() calls.toggle = calls.toggle + 1 end,
                    SettingsWindow = {
                        Toggle = function() calls.settingsToggle = calls.settingsToggle + 1 end,
                    },
                }

                Mock.LoadModule("addons/TavernKeeper/src/Core/Slash.lua", "TavernKeeper", ns)
                T.assertEqual(_G["SLASH_TAVERNKEEPER1"], "/tk", "registers /tk")

                local printed = {}
                local origPrint = _G.print
                _G.print = function(msg) table.insert(printed, tostring(msg)) end

                local run = SlashCmdList["TAVERNKEEPER"]
                run("")
                run("   ")
                T.assertEqual(calls.toggle, 2, "empty /tk toggles main UI")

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
                T.assertTrue(joined:find("/tk settings", 1, true) ~= nil, "help output lists /tk settings")
                T.assertTrue(joined:find("Unknown command 'boguscmd'", 1, true) ~= nil, "unknown command prints hint")
            end,
        },
    })
end
