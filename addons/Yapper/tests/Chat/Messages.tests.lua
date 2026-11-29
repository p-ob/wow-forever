---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/Messages", {
        {
            name = "BuildDisplayLines inserts session breaks, shard transitions, and current-session/live-shard footers",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local base = 1795900000
                ns.Store.RecordSessionStart(base + 300)
                ns.Store.RecordSessionStart(base + 900)

                local input = {
                    { line = "msg 1", isMatch = false, timestamp = base + 100, shard = "12" },
                    { line = "msg 2", isMatch = false, timestamp = base + 400, shard = "12" },
                    { line = "msg 3", isMatch = false, timestamp = base + 500, shard = "52" },
                }

                local out = ChatUI.BuildDisplayLines(input, true, "88")
                -- Expected sequence:
                -- 1: msg 1
                -- 2: New Session divider (base + 300)
                -- 3: msg 2
                -- 4: Joined Shard 52 divider
                -- 5: msg 3
                -- 6: New Session footer (base + 900)
                -- 7: Joined Shard 88 live footer
                T.assertEqual(#out, 7, "7 total display lines including dividers and footers")
                T.assertEqual(out[1].line, "msg 1", "line 1 is msg 1")
                T.assertTrue(out[2].isSessionBreak and out[2].dividerTone == "session", "line 2 is session break")
                T.assertEqual(out[3].line, "msg 2", "line 3 is msg 2")
                T.assertTrue(out[4].isSessionBreak and out[4].dividerTone == "shard", "line 4 is shard transition")
                T.assertTrue(out[4].line:find("Joined Shard 52", 1, true) ~= nil, "shard 52 label")
                T.assertEqual(out[5].line, "msg 3", "line 5 is msg 3")
                T.assertTrue(out[6].isSessionBreak and out[6].dividerTone == "session", "line 6 is current-session footer")
                T.assertTrue(out[7].isSessionBreak and out[7].dividerTone == "shard", "line 7 is live-shard footer")
                T.assertEqual(out[7].line, "Joined Shard 88", "live shard 88 footer text")
            end,
        },
        {
            name = "BuildDisplayLines handles empty input and caps rendered messages to the most recent 140",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                T.assertEqual(#ChatUI.BuildDisplayLines({}, true, "12"), 0, "empty input returns empty table")

                local many = {}
                local base = 1795900000
                for i = 1, 160 do
                    table.insert(many, { line = "m" .. i, isMatch = false, timestamp = base + i })
                end
                local out = ChatUI.BuildDisplayLines(many, false, nil)
                T.assertEqual(#out, 140, "capped to 140 most recent messages")
                T.assertEqual(out[1].line, "m21", "oldest kept message is #21")
                T.assertEqual(out[140].line, "m160", "newest kept message is #160")
            end,
        },
    })
end
