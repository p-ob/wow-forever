---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/Messages", {
        {
            name = "BuildDisplayLines inserts session breaks, shard transitions, and current-session/live-shard footers",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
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
            name = "BuildDisplayLines inserts zone-change dividers and live-zone footer without duplicating current zone",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local base = 1795900000
                local input = {
                    { line = "msg 1", isMatch = false, timestamp = base + 100, zone = "Elwynn Forest" },
                    { line = "msg 2", isMatch = false, timestamp = base + 120, zone = "Elwynn Forest" },
                    { line = "msg 3", isMatch = false, timestamp = base + 200, zone = "Westfall" },
                }

                -- Travelling into a new zone ("Redridge Mountains") appends a live zone footer
                local out = ChatUI.BuildDisplayLines(input, false, nil, "Redridge Mountains")
                T.assertEqual(#out, 5, "3 messages + Westfall transition + Redridge live footer")
                T.assertEqual(out[1].line, "msg 1", "line 1 is msg 1")
                T.assertEqual(out[2].line, "msg 2", "line 2 is msg 2")
                T.assertTrue(out[3].isSessionBreak and out[3].dividerTone == "zone", "line 3 is zone transition divider")
                T.assertTrue(out[3].line:find("Entered Westfall", 1, true) ~= nil, "Westfall transition label")
                T.assertEqual(out[4].line, "msg 3", "line 4 is msg 3")
                T.assertTrue(out[5].isSessionBreak and out[5].dividerTone == "zone", "line 5 is live zone footer")
                T.assertEqual(out[5].line, "Entered Redridge Mountains", "live zone footer label")

                -- Staying in the same zone ("Westfall") does not emit a redundant live footer
                local sameZone = ChatUI.BuildDisplayLines(input, false, nil, "Westfall")
                T.assertEqual(#sameZone, 4, "no redundant live footer when already in last message's zone")

                -- Empty history with a liveZone still renders the live Entered divider
                local emptyLive = ChatUI.BuildDisplayLines({}, false, nil, "Westfall")
                T.assertEqual(#emptyLive, 1, "empty history with liveZone renders 1 divider")
                T.assertEqual(emptyLive[1].line, "Entered Westfall", "empty history liveZone divider text")

                -- Collapsed filtered runs split at zone boundaries and preserve zone metadata
                local filteredInput = {
                    { line = "wts boost", isMatch = false, filteredBy = "boost", timestamp = base + 10, zone = "Elwynn Forest" },
                    { line = "wts boost 2", isMatch = false, filteredBy = "boost", timestamp = base + 20, zone = "Westfall" },
                }
                local collapsed = ChatUI.ApplyContentFilter(filteredInput, "collapse", false)
                T.assertEqual(#collapsed, 2, "collapsed filtered runs split across zone boundary")
                T.assertEqual(collapsed[1].zone, "Elwynn Forest", "first summary preserves Elwynn Forest")
                T.assertEqual(collapsed[2].zone, "Westfall", "second summary preserves Westfall")
                local collapsedDisplay = ChatUI.BuildDisplayLines(collapsed, false, nil, "Westfall")
                T.assertEqual(#collapsedDisplay, 3, "transition divider inserted between collapsed runs without redundant Westfall footer")
                T.assertTrue(collapsedDisplay[2].isSessionBreak and collapsedDisplay[2].dividerTone == "zone", "zone divider between collapsed runs")
            end,
        },
        {
            name = "BuildDisplayLines handles empty input and caps rendered messages to the most recent 140",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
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
        {
            name = "ApplyContentFilter handles collapse, dim, hide, and temporary reveal modes cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local lines = {
                    { line = "Normal msg 1", isMatch = false, timestamp = 10 },
                    { line = "|Hsquawkerplayer:Spam-Camelot|h|cffff0000Spam|r|h: WTS Mara boost! |TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:0|t", isMatch = false, filteredBy = "boost", repeatCount = 3, timestamp = 11, shard = "52" },
                    { line = "BWL GDKP LFM!", isMatch = false, filteredBy = "gdkp", repeatCount = 1, timestamp = 12, shard = "52" },
                    { line = "Normal msg 2", isMatch = false, timestamp = 13 },
                }

                -- Collapse mode folds consecutive filtered rows and sums repeatCount
                local collapsed, cCount = ChatUI.ApplyContentFilter(lines, "collapse", false)
                T.assertEqual(cCount, 4, "sums repeatCount (3 + 1 = 4 filtered messages)")
                T.assertEqual(#collapsed, 3, "2 consecutive filtered lines collapsed into 1 summary row")
                T.assertTrue(collapsed[2].isFilteredSummary, "middle row is a clickable filtered summary")
                T.assertTrue(collapsed[2].line:find("4 filtered messages (boost, gdkp)", 1, true) ~= nil, "summary lists summed count and keywords")

                -- Collapse mode splits runs across session breaks and shard transitions
                ns.Store.RecordSessionStart(100)
                local boundaryLines = {
                    { line = "Old boost", isMatch = false, filteredBy = "boost", timestamp = 90, shard = "51" },
                    { line = "New session boost", isMatch = false, filteredBy = "boost", timestamp = 110, shard = "51" },
                    { line = "New shard boost", isMatch = false, filteredBy = "boost", timestamp = 120, shard = "52" },
                }
                local splitCollapsed, sCount = ChatUI.ApplyContentFilter(boundaryLines, "collapse", false)
                T.assertEqual(sCount, 3, "counts all 3 across boundaries")
                T.assertEqual(#splitCollapsed, 3, "splits collapsed runs at session and shard boundaries")

                -- Dim mode strips only colors and preserves hyperlinks and inline textures
                local dimmed, dCount = ChatUI.ApplyContentFilter(lines, "dim", false)
                T.assertEqual(dCount, 4, "dim reports 4 filtered")
                T.assertEqual(#dimmed, 4, "dim preserves all 4 rows")
                T.assertTrue(dimmed[2].line:find("|Hsquawkerplayer:Spam-Camelot|h", 1, true) ~= nil, "dim preserves sender hyperlink")
                T.assertTrue(dimmed[2].line:find("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:0|t", 1, true) ~= nil, "dim preserves inline icon")
                T.assertNil(dimmed[2].line:find("|cffff0000", 1, true), "dim strips original color code")
                T.assertTrue(dimmed[2].line:find("[filtered: boost]", 1, true) ~= nil, "dimmed row tagged")

                -- Hide mode omits filtered lines
                local hidden, hCount = ChatUI.ApplyContentFilter(lines, "hide", false)
                T.assertEqual(hCount, 4, "hide reports 4 filtered")
                T.assertEqual(#hidden, 2, "hide leaves only 2 normal lines")

                -- Temporary reveal shows all lines with [filtered: kw] annotation
                local revealed, rCount = ChatUI.ApplyContentFilter(lines, "hide", true)
                T.assertEqual(rCount, 4, "reveal reports 4 filtered")
                T.assertEqual(#revealed, 4, "reveal shows all 4 rows")
                T.assertTrue(revealed[3].line:find("[filtered: gdkp]", 1, true) ~= nil, "revealed row annotated")
            end,
        },
        {
            name = "BuildConversationPane, RenderActiveConversation, and ReflowMessages render All, Channel, System, DM, and Party threads cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local rightPane = CreateFrame("Frame", nil, UIParent)
                rightPane:SetSize(560, 420)
                ChatUI.BuildComposeBar(rightPane)
                ChatUI.BuildConversationPane(rightPane)

                -- Seed messages across General, System, DM, and active Party
                Mock.SetGuidInfo("Player-1001-0000BBBB", "Hunter", "HUNTER", "Orc", "Orc", 2, "Borin Ironbrook", "Camelot")
                ns.Store.RecordMessage("LFM UBRS need tank", "Borin Ironbrook-Camelot", "General", "General - Orgrimmar", "Player-1001-0000BBBB", 501)
                ns.Store.RecordMessage("hey want to run?", "Borin Ironbrook-Camelot", "Whisper", "Whisper", "Player-1001-0000BBBB", 502)
                ns.Store.RecordSystemMessage("Your skill in Mining has increased to 150.", "skill")
                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                local party = ns.Store.SyncActiveParty("Party-MSG-1", true)
                ns.Store.RecordPartyMessage("ready to pull!", "Borin Ironbrook-Camelot", "Party", "Player-1001-0000BBBB", 503)

                -- Render each thread type and confirm no errors and non-empty display
                local threads = {
                    "all",
                    "channel:General",
                    "channel:System",
                    "dm:Borin Ironbrook-Camelot",
                    "party:" .. party.id,
                }
                for i = 1, #threads do
                    ChatUI.state.activeThreadId = threads[i]
                    ChatUI.RenderActiveConversation()
                    T.assertTrue((ChatUI.state.msgDisplayCount or 0) >= 1, "rendered lines for " .. threads[i])
                end

                -- Search filter highlights matches on rendered rows
                ChatUI.state.activeThreadId = "channel:General"
                ChatUI.state.threadSearchQuery = "ubrs"
                ChatUI.RenderActiveConversation()
                T.assertTrue((ChatUI.state.msgDisplayCount or 0) >= 1, "matching General message rendered")
                T.assertTrue(ChatUI.state.msgPool[1].highlight:IsShown(), "matching row highlight is shown")
                T.assertContains(ChatUI.state.msgPool[1].text:GetText(), "UBRS", "rendered row preserves matched text")

                -- ReflowMessages recalculates layout cleanly on resize
                ChatUI.ui.msgScroll:SetWidth(640)
                ChatUI.ReflowMessages()
                T.assertTrue((ChatUI.state.msgDisplayCount or 0) >= 1, "ReflowMessages keeps rendered rows intact")
                T.assertTrue((ChatUI.state.msgContentHeight or 0) > 1, "ReflowMessages recalculates content height")
            end,
        },
        {
            name = "Party header uses compact Group menu and collapsible filter icon that expands cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local rightPane = CreateFrame("Frame", nil, UIParent)
                rightPane:SetSize(550, 420)
                ChatUI.BuildComposeBar(rightPane)
                ChatUI.BuildConversationPane(rightPane)
                ChatUI.ui.threadHeader:SetWidth(550)

                Mock.SetState({ inGroup = true, zoneName = "Stranglethorn Vale" })
                local party = ns.Store.SyncActiveParty("Party-HDR-1", true)
                ChatUI.state.activeThreadId = "party:" .. party.id
                ChatUI.state.partySubTab = "chat"

                -- Simulate a long live party title ("|cff40ff40[LIVE]|r Party  ·  Stranglethorn Vale")
                ChatUI.ui.threadTitle.GetUnboundedStringWidth = function()
                    return 210
                end
                ChatUI.RenderActiveConversation()

                -- Default state: compact Group menu + search icon button shown; filter box collapsed
                T.assertTrue(ChatUI.ui.partyActionsBtn:IsShown(), "Group actions menu button shown on live party")
                T.assertTrue(ChatUI.ui.partySearchBtn:IsShown(), "compact search icon button shown on party chat by default")
                T.assertFalse(ChatUI.ui.threadSearchBox:IsShown(), "filter input collapsed until search icon is clicked")

                -- Clicking the search icon expands the filter input with plenty of room alongside Group
                ChatUI.ui.partySearchBtn:GetScript("OnClick")(ChatUI.ui.partySearchBtn)
                T.assertFalse(ChatUI.ui.partySearchBtn:IsShown(), "search icon hides while filter input is expanded")
                T.assertTrue(ChatUI.ui.threadSearchBox:IsShown(), "filter input expands when search icon is clicked")
                local searchW = ChatUI.ui.threadSearchBox:GetWidth()
                T.assertEqual(ChatUI.ui.threadSearchBox:GetHeight(), 20, "filter input height matches 20px party header buttons")
                T.assertTrue(searchW >= 140 and searchW <= 240, "expanded filter input has generous width alongside Group button (got " .. tostring(searchW) .. ")")

                -- Longer titles (>240px) reserve their full measured width when the header can fit them
                ChatUI.ui.threadTitle.GetUnboundedStringWidth = function()
                    return 300
                end
                ChatUI.UpdateThreadSearchBoxWidth()
                local longTitleSearchW = ChatUI.ui.threadSearchBox:GetWidth()
                T.assertTrue(longTitleSearchW >= 96 and longTitleSearchW <= 150, "filter input shrinks to fit 300px title without 240px cap (got " .. tostring(longTitleSearchW) .. ")")

                -- Clicking clear button collapses the party filter even when editBox was already blurred
                ChatUI.state.threadSearchQuery = "pull"
                ChatUI.ui.threadSearchBox.editBox:SetText("pull")
                ChatUI.ui.threadSearchBox.editBox:ClearFocus()
                ChatUI.RenderActiveConversation()
                T.assertTrue(ChatUI.ui.threadSearchBox:IsShown(), "filter stays open while query is non-empty")
                ChatUI.ui.threadSearchBox.clearBtn:GetScript("OnClick")(ChatUI.ui.threadSearchBox.clearBtn)
                T.assertFalse(ChatUI.state.partySearchOpen, "clear button collapses partySearchOpen even when blurred")
                T.assertFalse(ChatUI.ui.threadSearchBox:IsShown(), "filter box hides after clear button click")
                T.assertTrue(ChatUI.ui.partySearchBtn:IsShown(), "search icon reappears after clear button click")

                -- When Voice Mute + Deaf are also shown, expanded search box compacts cleanly
                ChatUI.ui.partySearchBtn:GetScript("OnClick")(ChatUI.ui.partySearchBtn)
                ChatUI.ui.partyVoiceMuteBtn:Show()
                ChatUI.ui.partyVoiceDeafBtn:Show()
                ChatUI.UpdateThreadSearchBoxWidth()
                local voiceW = ChatUI.ui.threadSearchBox:GetWidth()
                T.assertTrue(voiceW >= 96 and voiceW <= searchW, "filter input compacts cleanly when Mute/Deaf buttons are visible")
            end,
        },
        {
            name = "Narrow 420px DM header compacts search to icon and never shrinks edit box below usable padding",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local rightPane = CreateFrame("Frame", nil, UIParent)
                rightPane:SetSize(234, 240)
                ChatUI.BuildConversationPane(rightPane)
                ChatUI.ui.threadHeader:SetWidth(234)
                ChatUI.ui.frame = { IsShown = function() return true end }

                ns.Store.RecordMessage("hello", "Alice-Camelot", "Whisper", "Whisper", "Player-1001-0000AAA1", 1001)
                ChatUI.state.activeThreadId = "dm:Alice-Camelot"
                ChatUI.RenderActiveConversation()

                T.assertTrue(ChatUI.ui.partySearchBtn:IsShown(), "narrow DM header compacts search into icon button")
                T.assertFalse(ChatUI.ui.threadSearchBox:IsShown(), "narrow DM header hides full search input until clicked")

                -- Expanding via icon keeps search box >= 72px (above 43px CreateSearchBox insets)
                ChatUI.ui.partySearchBtn:GetScript("OnClick")(ChatUI.ui.partySearchBtn)
                T.assertTrue(ChatUI.ui.threadSearchBox:IsShown(), "clicking icon expands search box")
                T.assertTrue(ChatUI.ui.threadSearchBox:GetWidth() >= 72, "expanded search box retains usable width >= 72px")

                -- PartyBar switches to compact selector when 5 tabs cannot fit alongside Pull/Ready/Quests
                ChatUI.ui.partyTabBar:SetWidth(234)
                ChatUI.ui.partyPullBtn:Show()
                ChatUI.ui.partyReadyBtn:Show()
                ChatUI.ui.partyQuestsBtn:Show()
                ChatUI.LayoutPartyTabBar()

                T.assertTrue(ChatUI.ui.partyCompactTabBtn:IsShown(), "narrow PartyBar shows compact tab selector")
                T.assertFalse(ChatUI.ui.partyChatTab:IsShown(), "narrow PartyBar hides cramped individual tabs")
                T.assertTrue(ChatUI.ui.partyCompactTabBtn:GetWidth() <= 80, "compact selector fits within available width budget")

                -- Widening restores all 5 tabs cleanly
                ChatUI.ui.partyTabBar:SetWidth(420)
                ChatUI.LayoutPartyTabBar()
                T.assertFalse(ChatUI.ui.partyCompactTabBtn:IsShown(), "wide PartyBar hides compact selector")
                T.assertTrue(ChatUI.ui.partyChatTab:IsShown(), "wide PartyBar restores individual tabs")
            end,
        },
    })
end
