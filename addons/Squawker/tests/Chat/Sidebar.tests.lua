---@diagnostic disable: undefined-global, undefined-field, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/Sidebar", {
        {
            name = "BuildSidebarEntries orders live group, regular channels, trade channels, and hidden channel toggle",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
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
                local ns = Mock.LoadSquawkerChatUI()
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
                local ns = Mock.LoadSquawkerChatUI()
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
        {
            name = "Sidebar context menus expose Mark All as Read, New Direct Message, and View Combat Stats",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local lastHeading, lastItems = nil, nil
                ns.Widgets.ShowContextMenu = function(heading, items)
                    lastHeading = heading
                    lastItems = items
                end

                local promptCallback = nil
                ns.Widgets.ShowPromptDialog = function(_, _, _, onSubmit)
                    promptCallback = onSubmit
                end

                local openedDM = nil
                ns.UI.ChatWindow.OpenDM = function(playerKey)
                    openedDM = playerKey
                end

                local openedPartyId, openedPartyTab = nil, nil
                ns.UI.ChatWindow.OpenParty = function(partyId, subTab)
                    openedPartyId = partyId
                    openedPartyTab = subTab
                end

                -- 1. All Chat context menu: disabled when 0 unread, enabled & clears all unread when > 0
                ChatUI.OpenSidebarContextMenu({ kind = "all", label = "All Chat", threadId = "all" })
                T.assertEqual(lastHeading, "All Chat", "All Chat menu heading")
                T.assertEqual(#lastItems, 1, "All Chat menu has Mark All as Read item")
                T.assertTrue(lastItems[1].disabled == true, "Mark All as Read disabled when 0 unread")

                ns.Store.IncrementUnread("channel:Trade")
                ns.Store.IncrementUnread("bnet:pal#1234")
                ChatUI.OpenSidebarContextMenu({ kind = "all", label = "All Chat", threadId = "all" })
                T.assertFalse(lastItems[1].disabled == true, "Mark All as Read enabled when unread > 0")
                T.assertTrue(lastItems[1].label:find("2", 1, true) ~= nil, "Mark All as Read shows unread count")
                lastItems[1].onClick()
                T.assertEqual(ns.Store.GetTotalUnread(), 0, "Mark All as Read clears all unread counts")

                -- 2. DIRECT MESSAGES header menu includes New Direct Message...
                ChatUI.OpenSidebarContextMenu({ kind = "header", label = "DIRECT MESSAGES", sectionKey = "dms", isCollapsed = false })
                local newDMItem = nil
                for i = 1, #lastItems do
                    if lastItems[i].label == "New Direct Message..." then
                        newDMItem = lastItems[i]
                        break
                    end
                end
                T.assertNotNil(newDMItem, "DIRECT MESSAGES header has New Direct Message... action")
                newDMItem.onClick()
                T.assertNotNil(promptCallback, "New Direct Message opens prompt dialog")
                promptCallback("  Thrall  ")
                T.assertEqual(openedDM, "Thrall-Camelot", "New Direct Message normalizes and opens DM")

                -- Case-insensitive lookup resolves existing stored player key instead of creating a duplicate
                ns.Store.RecordMessage("lok'tar", "Thrall-Camelot", "Whisper", "Whisper", "Player-1001-0000THRL", 950)
                openedDM = nil
                promptCallback("thrall")
                T.assertEqual(openedDM, "Thrall-Camelot", "New Direct Message resolves existing player key case-insensitively")

                -- 3. Party menu includes View Combat Stats
                ChatUI.OpenSidebarContextMenu({
                    kind = "party",
                    label = "Deadmines",
                    threadId = "party:p1",
                    party = { id = "p1", title = "Deadmines", active = true },
                })
                local statsItem = nil
                for i = 1, #lastItems do
                    if lastItems[i].label == "View Combat Stats" then
                        statsItem = lastItems[i]
                        break
                    end
                end
                T.assertNotNil(statsItem, "Party menu includes View Combat Stats")
                statsItem.onClick()
                T.assertEqual(openedPartyId, "p1", "View Combat Stats opens matching party id")
                T.assertEqual(openedPartyTab, "stats", "View Combat Stats opens stats sub-tab")
            end,
        },
        {
            name = "Sidebar channel hover tooltip shows active zone for zoned and city channels",
            fn = function()
                Mock.Reset()
                Mock.SetState({ zoneName = "Orgrimmar" })
                Mock.Stub("GetChannelList", function()
                    return 1, "General - Orgrimmar", false,
                        2, "Trade - City", false,
                        4, "World", false
                end)
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local sidebarPane = CreateFrame("Frame", nil, UIParent)
                sidebarPane:SetSize(180, 360)
                ChatUI.BuildSidebar(sidebarPane)
                ChatUI.RenderSidebar()

                local tipLines = {}
                local origAddLine = GameTooltip.AddLine
                GameTooltip.AddLine = function(_, text)
                    table.insert(tipLines, tostring(text or ""))
                end

                local function hoverChannel(chName)
                    tipLines = {}
                    for i = 1, #ChatUI.state.sidebarPool do
                        local row = ChatUI.state.sidebarPool[i]
                        if row and row:IsShown() and row.entry and row.entry.kind == "channel" and row.entry.channelName == chName then
                            local onEnter = row:GetScript("OnEnter")
                            onEnter(row)
                            return true
                        end
                    end
                    return false
                end

                local function hasTip(needle)
                    for i = 1, #tipLines do
                        if tipLines[i]:find(needle, 1, true) then
                            return true
                        end
                    end
                    return false
                end

                T.assertTrue(hoverChannel("General"), "found General row in sidebar")
                T.assertTrue(hasTip("Active zone · Orgrimmar"), "General tooltip shows active zone")

                T.assertTrue(hoverChannel("Local"), "found Local row in sidebar")
                T.assertTrue(hasTip("Active zone · Orgrimmar (Say / Yell)"), "Local tooltip shows active zone and Say/Yell")

                T.assertTrue(hoverChannel("Trade"), "found Trade row in sidebar")
                T.assertTrue(hasTip("Active city channel · Orgrimmar"), "Trade tooltip shows active city zone")

                T.assertTrue(hoverChannel("World"), "found World row in sidebar")
                T.assertTrue(hasTip("Active channel"), "non-zoned channel shows Active channel status")

                GameTooltip.AddLine = origAddLine
            end,
        },
    })
end
