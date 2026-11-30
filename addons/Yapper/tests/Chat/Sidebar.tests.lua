---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/Sidebar", {
        {
            name = "BuildSidebarEntries orders live group, regular channels, trade channels, and hidden channel toggle",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                Mock.SetUnit("party1", { name = "Borin", class = "HUNTER", guid = "Player-1001-0000BBBB" })
                ns.Store.SyncActiveParty("Party-SIDE")

                _G.IsInGuild = function() return true end
                _G.GetChannelList = function()
                    return 1, "General - Westfall", false,
                        2, "Trade - City", false,
                        5, "LookingForGroup 52", false,
                        6, "CustomChan", false
                end
                ns.Store.ToggleChatChannelHidden("CustomChan")

                local entries = ChatUI.BuildSidebarEntries()

                -- Live group header + active party + 2 expanded members (Aria, Borin)
                T.assertEqual(entries[1].kind, "header", "first entry is LIVE GROUP header")
                T.assertEqual(entries[1].label, "LIVE GROUP", "live group header label")
                T.assertEqual(entries[2].kind, "party", "live party row")
                T.assertTrue(entries[2].isLive, "party flagged live")
                T.assertEqual(entries[3].kind, "party_member", "expanded party member 1")
                T.assertEqual(entries[4].kind, "party_member", "expanded party member 2")

                -- Verify channel ordering and Trade section separation
                local chanOrder = {}
                local hasTradeHeader = false
                local hiddenToggle = nil
                for i = 1, #entries do
                    local e = entries[i]
                    if e.kind == "channel" then
                        table.insert(chanOrder, e.channelName)
                    elseif e.kind == "header" and e.label == "TRADE" then
                        hasTradeHeader = true
                    elseif e.kind == "hidden_toggle" then
                        hiddenToggle = e
                    end
                end
                T.assertTrue(hasTradeHeader, "TRADE section header present")
                T.assertEqual(chanOrder[1], "Guild", "Guild sorted first among regular channels")
                T.assertEqual(chanOrder[2], "General", "General sorted second")
                T.assertEqual(chanOrder[3], "LFG", "LFG sorted third")
                local foundSystem = false
                for i = 1, #entries do
                    if entries[i].kind == "channel" and entries[i].channelName == "System" then
                        foundSystem = (entries[i].isJoined == true)
                    end
                end
                T.assertTrue(foundSystem, "System channel included as permanent active channel")
                T.assertTrue(hiddenToggle ~= nil and hiddenToggle.label == "+ 1 hidden", "hidden custom channel collapsed into toggle")

                -- Expanding hidden channels reveals CustomChan
                ChatUI.state.showHiddenChannels = true
                local expandedEntries = ChatUI.BuildSidebarEntries()
                local foundCustom = false
                for i = 1, #expandedEntries do
                    if expandedEntries[i].kind == "channel" and expandedEntries[i].channelName == "CustomChan" then
                        foundCustom = expandedEntries[i].isHidden == true
                    end
                end
                T.assertTrue(foundCustom, "CustomChan shown as hidden when showHiddenChannels=true")
            end,
        },
        {
            name = "BuildSidebarEntries inserts synthetic net-new active DM below pinned DMs",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                Mock.SetGuidInfo("Player-1001-0000PIN1", "Warrior", "WARRIOR", "Dwarf", "Dwarf", 2, "Pinned Friend", "Camelot")
                ns.Store.RecordMessage("hey", "Pinned Friend-Camelot", "Whisper", "Whisper", "Player-1001-0000PIN1", 10)
                ns.Store.SetDMPinned("Pinned Friend-Camelot", true)

                -- Open a brand-new DM thread with someone we have never whispered before
                ChatUI.state.activeThreadId = "dm:Fresh Target-Camelot"

                local entries = ChatUI.BuildSidebarEntries()
                local dmLabels = {}
                for i = 1, #entries do
                    if entries[i].kind == "dm" then
                        table.insert(dmLabels, entries[i].label)
                    end
                end
                T.assertEqual(#dmLabels, 2, "both pinned DM and synthetic active DM present")
                T.assertEqual(dmLabels[1], "Pinned Friend", "pinned DM stays above synthetic unpinned DM")
                T.assertEqual(dmLabels[2], "Fresh Target", "synthetic net-new DM inserted right below pins")
            end,
        },
        {
            name = "Collapsing sidebar sections hides child rows and aggregates unread counts on the header",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                -- Switch away from All Chat so channels accumulate unread counts
                ChatUI.state.activeThreadId = "channel:General"
                ns.Store.IncrementUnread("channel:Trade")
                ns.Store.IncrementUnread("channel:Trade")
                ns.Store.IncrementUnread("channel:Trade (Services)")

                -- Collapse TRADE section
                ns.Store.SetChatSectionCollapsed("trade", true)

                local entries = ChatUI.BuildSidebarEntries()
                local tradeHeader = nil
                local tradeChildCount = 0
                for i = 1, #entries do
                    local e = entries[i]
                    if e.kind == "header" and e.sectionKey == "trade" then
                        tradeHeader = e
                    elseif e.kind == "channel" and ns.CITY_ONLY_CHANNELS[e.channelName] then
                        tradeChildCount = tradeChildCount + 1
                    end
                end
                T.assertTrue(tradeHeader ~= nil, "TRADE header still present when collapsed")
                T.assertTrue(tradeHeader.isCollapsed == true, "TRADE header flagged collapsed")
                T.assertEqual(tradeHeader.unread, 3, "TRADE header aggregates unread across Trade channels")
                T.assertEqual(tradeChildCount, 0, "Trade channel rows hidden while TRADE is collapsed")

                -- When active thread is inside a collapsed section, header marks hasActiveThread
                ChatUI.state.activeThreadId = "channel:Trade"
                entries = ChatUI.BuildSidebarEntries()
                for i = 1, #entries do
                    if entries[i].kind == "header" and entries[i].sectionKey == "trade" then
                        tradeHeader = entries[i]
                    end
                end
                T.assertTrue(tradeHeader.hasActiveThread == true, "collapsed header tracks active child thread")

                -- When All Chat clears visible unread, aggregated count drops to 0
                ChatUI.state.activeThreadId = "all"
                ChatUI.ClearUnreadForActiveView()
                entries = ChatUI.BuildSidebarEntries()
                for i = 1, #entries do
                    if entries[i].kind == "header" and entries[i].sectionKey == "trade" then
                        tradeHeader = entries[i]
                    end
                end
                T.assertEqual(tradeHeader.unread, 0, "TRADE header unread is 0 when All Chat is active/cleared")

                -- Collapsing DIRECT MESSAGES aggregates BNet + character whisper unread and flags BNet-only
                ns.Store.RecordBNetMessage("pal#1234", "Pal", "Pal#1234", 77, "hey", false, 901)
                ns.Store.IncrementUnread("bnet:pal#1234")
                ns.Store.IncrementUnread("bnet:pal#1234")
                ns.Store.SetChatSectionCollapsed("dms", true)

                entries = ChatUI.BuildSidebarEntries()
                local dmHeader = nil
                local dmRowCount = 0
                for i = 1, #entries do
                    local e = entries[i]
                    if e.kind == "header" and e.sectionKey == "dms" then
                        dmHeader = e
                    elseif e.kind == "dm" then
                        dmRowCount = dmRowCount + 1
                    end
                end
                T.assertTrue(dmHeader ~= nil and dmHeader.isCollapsed == true, "DIRECT MESSAGES header collapsed")
                T.assertEqual(dmHeader.unread, 2, "DIRECT MESSAGES header aggregates BNet unread even when All Chat is active")
                T.assertTrue(dmHeader.isBNetOnlyUnread == true, "DIRECT MESSAGES header detects BNet-only unread")
                T.assertEqual(dmRowCount, 0, "DM rows hidden when DIRECT MESSAGES is collapsed")

                -- Collapsing WORLD keeps All Chat pinned and hides regular channels
                ns.Store.SetChatSectionCollapsed("world", true)
                entries = ChatUI.BuildSidebarEntries()
                local foundAllChat = false
                local worldHeader = nil
                local regularChanCount = 0
                for i = 1, #entries do
                    local e = entries[i]
                    if e.kind == "all" then
                        foundAllChat = true
                    elseif e.kind == "header" and e.sectionKey == "world" then
                        worldHeader = e
                    elseif e.kind == "channel" and not ns.CITY_ONLY_CHANNELS[e.channelName] then
                        regularChanCount = regularChanCount + 1
                    end
                end
                T.assertTrue(foundAllChat, "All Chat stays pinned even when WORLD is collapsed")
                T.assertTrue(worldHeader ~= nil and worldHeader.label == "WORLD" and worldHeader.isCollapsed == true, "WORLD header collapsed")
                T.assertEqual(regularChanCount, 0, "regular channels hidden when WORLD is collapsed")
            end,
        },
    })
end
