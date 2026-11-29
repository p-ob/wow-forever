---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/Window", {
        {
            name = "ParseThreadId parses all, channel, dm, bnet, party, and invalid thread IDs",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperChatUI()
                local ChatUI = ns._ChatUI

                local k1, v1 = ChatUI.ParseThreadId("all")
                T.assertEqual(k1, "all", "all kind")
                T.assertEqual(v1, "", "all value")

                local k2, v2 = ChatUI.ParseThreadId("channel:Trade (Services)")
                T.assertEqual(k2, "channel", "channel kind")
                T.assertEqual(v2, "Trade (Services)", "channel value preserves spaces/parens")

                local k3, v3 = ChatUI.ParseThreadId("dm:Borin Ironbrook-Camelot")
                T.assertEqual(k3, "dm", "dm kind")
                T.assertEqual(v3, "Borin Ironbrook-Camelot", "dm playerKey")

                local k4, v4 = ChatUI.ParseThreadId("bnet:alex#1234")
                T.assertEqual(k4, "bnet", "bnet kind")
                T.assertEqual(v4, "alex#1234", "bnet key")

                local k5, v5 = ChatUI.ParseThreadId("party:42")
                T.assertEqual(k5, "party", "party kind")
                T.assertEqual(v5, "42", "party id")

                local k6, v6 = ChatUI.ParseThreadId(nil)
                T.assertEqual(k6, "all", "nil falls back to all")
                T.assertEqual(v6, "", "nil value empty")
            end,
        },
        {
            name = "IsPartyExpanded defaults active parties open and archived parties collapsed, and IsChannelCurrentlyJoined checks live status",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                T.assertTrue(ChatUI.IsPartyExpanded({ id = "p1", active = true }), "active party defaults expanded")
                T.assertFalse(ChatUI.IsPartyExpanded({ id = "p2", active = false }), "archived party defaults collapsed")

                -- Explicit override takes precedence
                ChatUI.state.expandedParties["p1"] = false
                ChatUI.state.expandedParties["p2"] = true
                T.assertFalse(ChatUI.IsPartyExpanded({ id = "p1", active = true }), "override collapses active party")
                T.assertTrue(ChatUI.IsPartyExpanded({ id = "p2", active = false }), "override expands archived party")

                -- IsChannelCurrentlyJoined
                _G.IsInGuild = function() return true end
                _G.GetChannelList = function()
                    return 5, "LookingForGroup 52", false
                end
                T.assertTrue(ChatUI.IsChannelCurrentlyJoined("Local"), "Local always joined")
                T.assertTrue(ChatUI.IsChannelCurrentlyJoined("Guild"), "Guild joined when in guild")
                T.assertTrue(ChatUI.IsChannelCurrentlyJoined("LFG"), "LFG joined via sharded LookingForGroup")
                T.assertFalse(ChatUI.IsChannelCurrentlyJoined("Trade"), "unjoined Trade returns false")
            end,
        },
    })
end
