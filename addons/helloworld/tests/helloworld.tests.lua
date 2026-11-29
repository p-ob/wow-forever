---@diagnostic disable-next-line: undefined-global
local Mock = require("wow_mock")

return function(T)
    T.suite("helloworld", {
        {
            name = "Compiles and registers /hw slash command",
            fn = function()
                Mock.Reset()
                local printed = {}
                _G.print = function(msg)
                    table.insert(printed, tostring(msg))
                end
                _G.SlashCmdList = {}
                _G.CreateFrame = function()
                    return {
                        RegisterEvent = function() end,
                        SetScript = function() end,
                    }
                end

                Mock.LoadModule("addons/helloworld/src/helloworld.lua", "helloworld", {})
                T.assertEqual(_G["SLASH_HELLOWORLD1"], "/hw", "/hw slash command registered")
                T.assertTrue(type(_G.SlashCmdList["HELLOWORLD"]) == "function", "slash handler registered")

                _G.SlashCmdList["HELLOWORLD"]("Forever")
                T.assertTrue(#printed >= 1, "slash command prints greeting")
            end,
        },
    })
end
