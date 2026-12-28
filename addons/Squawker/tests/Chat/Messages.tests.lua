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
            name = "BuildDisplayLines collapses All Chat zoned channels into one divider with hover tooltip",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local base = 1795900000
                local input = {
                    { line = "g1", isMatch = false, timestamp = base + 10, zone = "Orgrimmar", zoneChannel = "General" },
                    { line = "guild1", isMatch = false, timestamp = base + 20 },
                    { line = "l1", isMatch = false, timestamp = base + 30, zone = "Thousand Needles", zoneChannel = "Local" },
                    { line = "guild2", isMatch = false, timestamp = base + 40 },
                    { line = "g2", isMatch = false, timestamp = base + 50, zone = "Thousand Needles", zoneChannel = "General" },
                    { line = "l2", isMatch = false, timestamp = base + 60, zone = "Thousand Needles", zoneChannel = "Local" },
                }

                local out = ChatUI.BuildDisplayLines(input, false, nil, "Tanaris", { "General", "LocalDefense", "Local" })
                T.assertEqual(#out, 8, "6 messages + 1 collapsed Thousand Needles divider + 1 Tanaris live footer")

                local histDiv = out[3]
                T.assertTrue(histDiv.isSessionBreak and histDiv.dividerTone == "zone", "historical zone divider inserted once")
                T.assertTrue(histDiv.line:find("Entered Thousand Needles · 2 channels", 1, true) ~= nil, "historical divider collapses 2 distinct channels")
                T.assertEqual(histDiv.dividerTooltipTitle, "Entered Thousand Needles", "historical tooltip title")
                T.assertEqual(#histDiv.dividerTooltipLines, 3, "heading + 2 unique channels in historical tooltip")
                T.assertTrue(histDiv.dividerTooltipLines[2]:find("Local", 1, true) ~= nil, "historical tooltip includes Local")
                T.assertTrue(histDiv.dividerTooltipLines[3]:find("#General", 1, true) ~= nil, "historical tooltip includes General")

                local liveDiv = out[8]
                T.assertTrue(liveDiv.isSessionBreak and liveDiv.dividerTone == "zone", "live zone footer inserted")
                T.assertEqual(liveDiv.line, "Entered Tanaris · 3 channels", "live footer shows 3-channel count")
                T.assertEqual(liveDiv.dividerTooltipTitle, "Entered Tanaris", "live tooltip title")
                T.assertEqual(#liveDiv.dividerTooltipLines, 4, "heading + 3 channels in live tooltip")

                -- Single-channel live footer keeps concise label without '· 1 channels' while keeping tooltip
                local singleLive = ChatUI.BuildDisplayLines({}, false, nil, "Tanaris", { "Local" })
                T.assertEqual(#singleLive, 1, "empty history with 1 live channel")
                T.assertEqual(singleLive[1].line, "Entered Tanaris", "single-channel live footer omits count")
                T.assertEqual(#singleLive[1].dividerTooltipLines, 2, "single-channel live footer still includes tooltip")

                -- Live zone divider anchors chronologically at liveZoneEnteredAt so newer global/system
                -- messages (with no entry.zone) render below it instead of pushing it to the bottom
                local enteredAt = base + 30
                local mixedInput = {
                    { line = "sys before", isMatch = false, timestamp = base + 10 },
                    { line = "lfg after", isMatch = false, timestamp = base + 50 },
                    { line = "zoned after", isMatch = false, timestamp = base + 60, zone = "Arathi Highlands", zoneChannel = "General" },
                }
                local anchored = ChatUI.BuildDisplayLines(mixedInput, false, nil, "Arathi Highlands", { "General", "LocalDefense", "Local" }, enteredAt)
                T.assertEqual(#anchored, 4, "3 messages + 1 anchored live zone divider (no duplicate on later zoned msg)")
                T.assertEqual(anchored[1].line, "sys before", "message before zone entry stays above divider")
                T.assertTrue(anchored[2].isSessionBreak and anchored[2].dividerTone == "zone", "live zone divider placed chronologically")
                T.assertEqual(anchored[2].line, "Entered Arathi Highlands · 3 channels", "live zone divider preserves channel count")
                T.assertEqual(anchored[3].line, "lfg after", "global message after zone entry renders below divider")
                T.assertEqual(anchored[4].line, "zoned after", "subsequent zoned message renders below divider without duplicating it")

                -- Same-second tie-breaking via eventSeq preserves exact order relative to zone entry
                local sameSecInput = {
                    { line = "same-sec before", isMatch = false, timestamp = enteredAt, eventSeq = 10 },
                    { line = "same-sec after", isMatch = false, timestamp = enteredAt, eventSeq = 12 },
                }
                local sameSecOut = ChatUI.BuildDisplayLines(sameSecInput, false, nil, "Arathi Highlands", { "General" }, enteredAt, 11)
                T.assertEqual(#sameSecOut, 3, "same-second pre-entry + divider + post-entry")
                T.assertEqual(sameSecOut[1].line, "same-sec before", "same-second message with lower seq stays above divider")
                T.assertTrue(sameSecOut[2].isSessionBreak and sameSecOut[2].dividerTone == "zone", "divider placed between same-second messages")
                T.assertEqual(sameSecOut[3].line, "same-sec after", "same-second message with higher seq renders below divider")

                -- Returning to a zone matching prevZone (e.g. silent border bounce) suppresses a redundant repeat divider
                local returnInput = {
                    { line = "old arathi msg", isMatch = false, timestamp = base + 5, zone = "Arathi Highlands", zoneChannel = "General" },
                    { line = "lfg after return", isMatch = false, timestamp = base + 50 },
                }
                local returnOut = ChatUI.BuildDisplayLines(returnInput, false, nil, "Arathi Highlands", { "General", "Local" }, enteredAt, 20)
                T.assertEqual(#returnOut, 2, "no redundant repeat divider when prevZone already matches liveZone")
                T.assertEqual(returnOut[1].line, "old arathi msg", "historical message stays first")
                T.assertEqual(returnOut[2].line, "lfg after return", "subsequent global message renders without duplicate zone divider")

                -- ApplyContentFilter splits collapsed filtered runs across the live zone entry boundary
                local filteredSplitInput = {
                    { line = "spam before", isMatch = false, timestamp = enteredAt - 10, filteredBy = "boost" },
                    { line = "spam after", isMatch = false, timestamp = enteredAt + 10, filteredBy = "boost" },
                }
                local splitCollapsed = ChatUI.ApplyContentFilter(filteredSplitInput, "collapse", false, enteredAt, 11)
                T.assertEqual(#splitCollapsed, 2, "filtered run splits at liveZoneEnteredAt boundary")
                local splitDisplay = ChatUI.BuildDisplayLines(splitCollapsed, false, nil, "Arathi Highlands", { "General" }, enteredAt, 11)
                T.assertEqual(#splitDisplay, 3, "pre-entry filtered summary + zone divider + post-entry filtered summary")
                T.assertTrue(splitDisplay[1].isFilteredSummary, "pre-entry filtered summary stays above divider")
                T.assertTrue(splitDisplay[2].isSessionBreak and splitDisplay[2].dividerTone == "zone", "zone divider placed between split filtered runs")
                T.assertTrue(splitDisplay[3].isFilteredSummary, "post-entry filtered summary stays below divider")
            end,
        },
        {
            name = "RenderActiveConversation shows collapsed All Chat zone dividers, ignores city channels, and respects muted zoned channels",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local rightPane = CreateFrame("Frame", nil, UIParent)
                rightPane:SetSize(560, 420)
                ChatUI.BuildComposeBar(rightPane)
                ChatUI.BuildConversationPane(rightPane)

                Mock.SetState({ zoneName = "Tanaris" })
                Mock.Stub("GetChannelList", function()
                    return 1, "General - Tanaris", false,
                        3, "LocalDefense - Tanaris", false
                end)
                ns.Store.RecordMessage("hello org", "Thrall-Camelot", "General", "General - Orgrimmar", "Player-1001-00001111", 101)
                ns.Store.RecordMessage("wts enchants", "Goblin-Camelot", "Trade", "Trade - City", "Player-1001-00002222", 102)
                ns.Store.RecordMessage("guild chat", "Rexxar-Camelot", "Guild", "Guild", "Player-1001-00003333", 103)
                ns.Store.RecordMessage("say needles", "Cairne-Camelot", "Local", "Local - Thousand Needles", "Player-1001-00004444", 104)
                ns.Store.RecordMessage("gen needles", "Voljin-Camelot", "General", "General - Thousand Needles", "Player-1001-00005555", 105)

                ChatUI.state.activeThreadId = "all"
                ChatUI.RenderActiveConversation()

                local zoneDividers = {}
                for i = 1, ChatUI.state.msgDisplayCount do
                    local row = ChatUI.state.msgPool[i]
                    if row and row:IsShown() and row.isSessionBreak and row.dividerTooltipTitle then
                        table.insert(zoneDividers, row)
                    end
                end
                T.assertEqual(#zoneDividers, 2, "All Chat shows Thousand Needles transition + Tanaris live footer (no bogus City divider)")
                T.assertTrue(zoneDividers[1].sessionLabel:GetText():find("Entered Thousand Needles · 2 channels", 1, true) ~= nil, "Thousand Needles divider collapses Local + General")
                T.assertEqual(#zoneDividers[1].dividerTooltipLines, 3, "Thousand Needles tooltip has heading + 2 channels")
                T.assertEqual(zoneDividers[2].sessionLabel:GetText(), "Entered Tanaris · 3 channels", "Tanaris live footer lists General, LocalDefense, and Local")
                T.assertEqual(#zoneDividers[2].dividerTooltipLines, 4, "Tanaris live footer tooltip has heading + 3 channels")

                -- Trigger OnEnter on the hoverable divider to confirm it populates GameTooltip without showing message hoverBg
                local onEnter = zoneDividers[1]:GetScript("OnEnter")
                T.assertTrue(type(onEnter) == "function", "divider row has OnEnter handler")
                onEnter(zoneDividers[1])
                T.assertFalse(zoneDividers[1].hoverBg:IsShown(), "hovering a zone divider does not show message hoverBg")
                local onLeave = zoneDividers[1]:GetScript("OnLeave")
                if onLeave then
                    onLeave(zoneDividers[1])
                end

                -- Muting all location-scoped channels suppresses the live All Chat zone footer
                ns.Store.ToggleChatChannelMuted("Local")
                ns.Store.ToggleChatChannelMuted("General")
                ns.Store.ToggleChatChannelMuted("LocalDefense")
                ChatUI.RenderActiveConversation()

                local hasTanarisFooter = false
                for i = 1, ChatUI.state.msgDisplayCount do
                    local row = ChatUI.state.msgPool[i]
                    if row and row:IsShown() and row.isSessionBreak and row.sessionLabel:GetText():find("Entered Tanaris", 1, true) then
                        hasTanarisFooter = true
                    end
                end
                T.assertFalse(hasTanarisFooter, "live zone footer is suppressed when all location-scoped channels are muted")
            end,
        },
        {
            name = "BuildDisplayLines and RenderActiveConversation preserve previous Entered zone dividers across multi-zone travel",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local base = 1795900000
                local channels3 = { "General", "LocalDefense", "Local" }
                local history = {
                    { zone = "Searing Gorge", enteredAt = base + 20, enteredSeq = 2, channels = channels3 },
                    { zone = "Burning Steppes", enteredAt = base + 30, enteredSeq = 3, channels = channels3 },
                    { zone = "Redridge Mountains", enteredAt = base + 50, enteredSeq = 5, channels = channels3 },
                }
                local lines = {
                    { line = "lfg 1", isMatch = false, timestamp = base + 10, eventSeq = 1 },
                    { line = "lfg 2", isMatch = false, timestamp = base + 40, eventSeq = 4 },
                }

                local out = ChatUI.BuildDisplayLines(lines, false, nil, "Redridge Mountains", channels3, base + 50, 5, history)
                T.assertEqual(#out, 5, "2 global messages + 3 chronological Entered zone dividers")
                T.assertEqual(out[1].line, "lfg 1", "message before travel stays first")
                T.assertTrue(out[2].isSessionBreak and out[2].dividerTone == "zone", "Searing Gorge divider preserved")
                T.assertTrue(out[2].line:find("Entered Searing Gorge · 3 channels", 1, true) ~= nil, "Searing Gorge label keeps channel count")
                T.assertTrue(out[3].isSessionBreak and out[3].dividerTone == "zone", "Burning Steppes divider preserved")
                T.assertTrue(out[3].line:find("Entered Burning Steppes · 3 channels", 1, true) ~= nil, "Burning Steppes label keeps channel count")
                T.assertEqual(out[4].line, "lfg 2", "LFG message after Burning Steppes stays below Burning Steppes")
                T.assertTrue(out[5].isSessionBreak and out[5].dividerTone == "zone", "Redridge Mountains live divider at bottom")
                T.assertEqual(out[5].line, "Entered Redridge Mountains · 3 channels", "current live zone omits timestamp")

                -- Filtered runs split across multiple zone-history boundaries
                local filtered = {
                    { line = "spam 1", isMatch = false, timestamp = base + 15, eventSeq = 1, filteredBy = "wts" },
                    { line = "spam 2", isMatch = false, timestamp = base + 25, eventSeq = 2, filteredBy = "wts" },
                    { line = "spam 3", isMatch = false, timestamp = base + 35, eventSeq = 4, filteredBy = "wts" },
                }
                local split = ChatUI.ApplyContentFilter(filtered, "collapse", false, base + 50, 5, history)
                T.assertEqual(#split, 3, "filtered run splits across every zone transition boundary")

                -- Active zone entered with empty history stays anchored above subsequent global messages
                local freshHistory = {
                    { zone = "Tanaris", enteredAt = base + 10, enteredSeq = 1, channels = channels3 },
                }
                local postEntryGlobals = {
                    { line = "guild 1", isMatch = false, timestamp = base + 20, eventSeq = 2 },
                    { line = "lfg 1", isMatch = false, timestamp = base + 30, eventSeq = 3 },
                }
                local freshOut = ChatUI.BuildDisplayLines(postEntryGlobals, false, nil, "Tanaris", channels3, base + 10, 1, freshHistory)
                T.assertEqual(#freshOut, 3, "active zone divider preserved above first post-entry global messages")
                T.assertEqual(freshOut[1].line, "Entered Tanaris · 3 channels", "active zone divider placed before first post-entry message")
                T.assertEqual(freshOut[2].line, "guild 1", "first global message stays below active zone divider")
                T.assertEqual(freshOut[3].line, "lfg 1", "later global message stays below active zone divider")

                -- Stale transitions older than the oldest visible message do not leak to the top or bottom
                local staleHistory = {
                    { zone = "Badlands", enteredAt = base + 1, enteredSeq = 1, channels = channels3 },
                    { zone = "Searing Gorge", enteredAt = base + 2, enteredSeq = 2, channels = channels3 },
                    { zone = "Burning Steppes", enteredAt = base + 30, enteredSeq = 3, channels = channels3 },
                }
                local windowLines = {
                    { line = "lfg a", isMatch = false, timestamp = base + 20, eventSeq = 2 },
                    { line = "lfg b", isMatch = false, timestamp = base + 40, eventSeq = 4 },
                }
                local windowOut = ChatUI.BuildDisplayLines(windowLines, false, nil, "Burning Steppes", channels3, base + 30, 3, staleHistory)
                T.assertEqual(#windowOut, 3, "only in-window Burning Steppes divider is emitted")
                T.assertEqual(windowOut[1].line, "lfg a", "oldest visible message stays first")
                T.assertEqual(windowOut[2].line, "Entered Burning Steppes · 3 channels", "in-window transition placed between messages")
                T.assertEqual(windowOut[3].line, "lfg b", "newest message stays last")

                -- End-to-end RecordLiveZone + RenderActiveConversation keeps all passed zones in All Chat
                local rightPane = CreateFrame("Frame", nil, UIParent)
                rightPane:SetSize(560, 420)
                ChatUI.BuildComposeBar(rightPane)
                ChatUI.BuildConversationPane(rightPane)

                local function setZone(zoneName)
                    Mock.SetState({ zoneName = zoneName })
                    Mock.Stub("GetChannelList", function()
                        return 1, "General - " .. zoneName, false,
                            3, "LocalDefense - " .. zoneName, false
                    end)
                end

                setZone("Badlands")
                ns.Store.RecordMessage("WYB Summon to LHC", "Scruffy-Camelot", "LookingForGroup", "LookingForGroup", "Player-1001-00001111", 201)
                local travelStart = time()
                setZone("Searing Gorge")
                ChatUI.RecordLiveZone("Searing Gorge", travelStart)
                setZone("Burning Steppes")
                ChatUI.RecordLiveZone("Burning Steppes", travelStart + 20)
                ns.Store.RecordMessage("WTB TB SUMM", "Quick-Camelot", "LookingForGroup", "LookingForGroup", "Player-1001-00002222", 202)
                setZone("Redridge Mountains")
                ChatUI.RecordLiveZone("Redridge Mountains", travelStart + 40)

                ChatUI.state.activeThreadId = "all"
                ChatUI.RenderActiveConversation()

                local dividerLabels = {}
                for i = 1, ChatUI.state.msgDisplayCount do
                    local row = ChatUI.state.msgPool[i]
                    if row and row:IsShown() and row.isSessionBreak and row.dividerTooltipTitle then
                        table.insert(dividerLabels, row.sessionLabel:GetText())
                    end
                end
                T.assertEqual(#dividerLabels, 3, "all 3 passed zones with >=10s dwell remain visible in All Chat")
                T.assertTrue(dividerLabels[1]:find("Entered Searing Gorge", 1, true) ~= nil, "1st divider is Searing Gorge")
                T.assertTrue(dividerLabels[2]:find("Entered Burning Steppes", 1, true) ~= nil, "2nd divider is Burning Steppes")
                T.assertEqual(dividerLabels[3], "Entered Redridge Mountains · 3 channels", "3rd divider is current Redridge Mountains")

                -- Rapid border ping-ponging (<10s dwell without messages) collapses cleanly
                local flightHistory = {
                    { zone = "Deadwind Pass", enteredAt = base + 100, enteredSeq = 1, channels = channels3 },
                    { zone = "Duskwood", enteredAt = base + 125, enteredSeq = 3, channels = channels3 },
                    { zone = "Elwynn Forest", enteredAt = base + 147, enteredSeq = 4, channels = channels3 },
                    { zone = "Duskwood", enteredAt = base + 148, enteredSeq = 5, channels = channels3 },
                    { zone = "Elwynn Forest", enteredAt = base + 149, enteredSeq = 6, channels = channels3 },
                    { zone = "Duskwood", enteredAt = base + 150, enteredSeq = 7, channels = channels3 },
                    { zone = "Elwynn Forest", enteredAt = base + 151, enteredSeq = 8, channels = channels3 },
                    { zone = "Redridge Mountains", enteredAt = base + 153, enteredSeq = 9, channels = channels3 },
                }
                local flightLines = {
                    { line = "msg before", timestamp = base + 90, eventSeq = 0, isMatch = false },
                    { line = "lfg in deadwind", timestamp = base + 118, eventSeq = 2, isMatch = false },
                }
                local flightOut = ChatUI.BuildDisplayLines(flightLines, false, nil, "Redridge Mountains", channels3, base + 153, 9, flightHistory)
                T.assertEqual(#flightOut, 5, "collapses all <10s Elwynn/Duskwood bounces down to real travel milestones")
                T.assertEqual(flightOut[1].line, "msg before", "msg before")
                T.assertTrue(flightOut[2].line:find("Entered Deadwind Pass", 1, true) ~= nil, "Deadwind Pass kept (message followed)")
                T.assertEqual(flightOut[3].line, "lfg in deadwind", "LFG message preserved")
                T.assertTrue(flightOut[4].line:find("Entered Duskwood", 1, true) ~= nil, "Duskwood kept (>=10s dwell)")
                T.assertEqual(flightOut[5].line, "Entered Redridge Mountains · 3 channels", "Redridge Mountains is live footer without Elwynn bounce spam")

                -- Ping-ponging back into the same zone as the current zone updates the existing divider instead of duplicating it
                local bounceBackHistory = {
                    { zone = "Duskwood", enteredAt = base + 200, enteredSeq = 1, channels = channels3 },
                    { zone = "Elwynn Forest", enteredAt = base + 220, enteredSeq = 2, channels = channels3 },
                    { zone = "Duskwood", enteredAt = base + 222, enteredSeq = 3, channels = channels3 },
                }
                local bounceOut = ChatUI.BuildDisplayLines({}, false, nil, "Duskwood", channels3, base + 222, 3, bounceBackHistory)
                T.assertEqual(#bounceOut, 1, "returning to Duskwood after 2s bounce does not duplicate divider")
                T.assertEqual(bounceOut[1].line, "Entered Duskwood · 3 channels", "existing Duskwood divider promoted to live footer")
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

                -- On Chat/Roster (no right-side tab bar buttons), all 5 sub-tabs stay expanded even at 234px
                ChatUI.state.partySubTab = "chat"
                ChatUI.ui.partyTabBar:SetWidth(234)
                ChatUI.LayoutPartyTabBar()
                T.assertFalse(ChatUI.ui.partyCompactTabBtn:IsShown(), "234px Chat PartyBar keeps 5 tabs expanded without extra buttons")
                T.assertTrue(ChatUI.ui.partyChatTab:IsShown(), "234px Chat PartyBar shows individual tabs")

                -- PartyBar switches to compact selector when right-side sub-tab action button leaves < 168px (e.g. Stats at 234px)
                ChatUI.state.partySubTab = "stats"
                ChatUI.ui.partyStatsMetricBtn:Show()
                ChatUI.LayoutPartyTabBar()

                T.assertTrue(ChatUI.ui.partyCompactTabBtn:IsShown(), "narrow Stats PartyBar shows compact tab selector")
                T.assertFalse(ChatUI.ui.partyChatTab:IsShown(), "narrow Stats PartyBar hides cramped individual tabs")
                T.assertTrue(ChatUI.ui.partyCompactTabBtn:GetWidth() <= 145, "compact selector fits within available width budget")

                -- Widening restores all 5 tabs cleanly
                ChatUI.ui.partyTabBar:SetWidth(420)
                ChatUI.LayoutPartyTabBar()
                T.assertFalse(ChatUI.ui.partyCompactTabBtn:IsShown(), "wide PartyBar hides compact selector")
                T.assertTrue(ChatUI.ui.partyChatTab:IsShown(), "wide PartyBar restores individual tabs")
            end,
        },
        {
            name = "Compact Group menu and single-row Roster Rules menu expose leader checks, quests, loot rules, and two-step instance reset",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                Mock.LoadModule("addons/Squawker/src/Chat/Party/RosterTab.lua", "Squawker", ns)
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local isLeader = false
                local isAssist = false
                local actionLog = {}
                ns.Actions.IsSelfGroupLeader = function() return isLeader end
                ns.Actions.CanManageGroup = function() return isLeader or isAssist end
                ns.Actions.DoReadyCheck = function() table.insert(actionLog, "ready") return true end
                ns.Actions.DoPullCountdown = function(sec) table.insert(actionLog, "pull:" .. tostring(sec)) return true end
                ns.Actions.DoRolePoll = function() table.insert(actionLog, "rolepoll") return true end
                ns.Actions.GetShareableQuests = function()
                    return {
                        { questID = 101, title = "The Defias Brotherhood", isOnMap = true },
                        { questID = 102, title = "Goretusk Liver Pie", isOnMap = false },
                    }
                end
                ns.Actions.ShareAllQuestsWithParty = function(zoneOnly)
                    table.insert(actionLog, zoneOnly and "share:zone" or "share:all")
                end
                ns.Actions.GetPartyLootSettings = function() return 3, "Group Loot", 2, "Uncommon+", "1eff00", nil end
                ns.Actions.GetAvailableLootMethodOptions = function()
                    return {
                        { id = 3, label = "Group Loot" },
                        { id = 2, label = "Master Looter" },
                    }
                end
                ns.Actions.SetPartyLootMethod = function(id) table.insert(actionLog, "method:" .. tostring(id)) return true end
                ns.Actions.SetPartyLootThreshold = function(id) table.insert(actionLog, "thresh:" .. tostring(id)) return true end
                ns.Actions.ToggleRaidConversion = function() table.insert(actionLog, "convert") return true end
                ns.Actions.ResetAllInstances = function() table.insert(actionLog, "resetinst") return true end

                local rightPane = CreateFrame("Frame", nil, UIParent)
                rightPane:SetSize(374, 420)
                ChatUI.BuildConversationPane(rightPane)

                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                local party = ns.Store.SyncActiveParty("Party-COMPACT-1", true)
                ChatUI.state.activeThreadId = "party:" .. party.id

                local function findItem(items, needle)
                    for i = 1, #items do
                        if type(items[i].label) == "string" and items[i].label:find(needle, 1, true) then
                            return items[i]
                        end
                    end
                    return nil
                end

                -- 1. Regular member: Group menu has Share Quests (2) but no Ready/Pull/Role Poll; Roster management bar is hidden
                local memberItems = ChatUI.BuildPartyActionsMenuItems()
                T.assertNil(findItem(memberItems, "Start Ready Check"), "non-leader Group menu hides Ready Check")
                T.assertNil(findItem(memberItems, "Pull Countdown"), "non-leader Group menu hides Pull Countdown")
                T.assertNotNil(findItem(memberItems, "Share Quests (2)"), "Group menu shows shareable quest count")

                ChatUI.state.partySubTab = "roster"
                ChatUI.RenderPartyRoster(party)
                T.assertFalse(ChatUI.ui.partyInviteBar:IsShown(), "regular member hides Roster management bar")

                -- 2. Raid assistant: Roster bar shows Invite but hides leader-only Rules button; Group menu unlocks Ready/Pull/Role Poll
                isAssist = true
                ChatUI.RenderPartyRoster(party)
                T.assertTrue(ChatUI.ui.partyInviteBar:IsShown(), "raid assistant sees single-row Invite bar")
                T.assertFalse(ChatUI.ui.partyRulesBtn:IsShown(), "raid assistant hides leader-only Rules button")

                local assistItems = ChatUI.BuildPartyActionsMenuItems()
                local readyItem = findItem(assistItems, "Start Ready Check")
                local pull10Item = findItem(assistItems, "Pull Countdown (10s)")
                local roleItem = findItem(assistItems, "Start Role Poll")
                T.assertNotNil(readyItem, "manager Group menu includes Start Ready Check")
                T.assertNotNil(pull10Item, "manager Group menu includes 1-click Pull Countdown (10s)")
                T.assertNotNil(roleItem, "manager Group menu includes Start Role Poll")
                readyItem.onClick()
                pull10Item.onClick()
                roleItem.onClick()

                local pullSubItems = ChatUI.BuildPartyPullMenuItems(true)
                T.assertNotNil(findItem(pullSubItems, "< Back to Group Actions"), "Pull submenu includes Back navigation")
                findItem(pullSubItems, "Cancel Countdown").onClick()

                local questSubItems = ChatUI.BuildPartyQuestsMenuItems(true)
                T.assertNotNil(findItem(questSubItems, "< Back to Group Actions"), "Quests submenu includes Back navigation")
                findItem(questSubItems, "Share All Shareable Quests (2)").onClick()
                findItem(questSubItems, "Share Current Zone Quests (1)").onClick()

                -- Pagination & native-style level callouts when >15 shareable quests exist
                local origGetQuests = ns.Actions.GetShareableQuests
                local origDiffColor = _G.GetQuestDifficultyColor
                _G.GetQuestDifficultyColor = function(lvl)
                    if lvl >= 42 then return { r = 1.0, g = 0.5, b = 0.25 } end
                    return { r = 1.0, g = 1.0, b = 0.0 }
                end
                ns.Actions.GetShareableQuests = function()
                    local list = {}
                    for idx = 1, 27 do
                        table.insert(list, {
                            questID = 200 + idx,
                            title = "Quest " .. idx,
                            isOnMap = (idx == 1),
                            level = (idx == 1) and 37 or ((idx == 27) and 42 or 40),
                            tagSuffix = (idx <= 5) and "+" or nil,
                        })
                    end
                    return list
                end
                local page1Items, page1Heading = ChatUI.BuildPartyQuestsMenuItems(true, 1)
                T.assertEqual(page1Heading, "Share Quests (1-15 of 27)", "page 1 heading shows 1-15 of 27")
                T.assertNotNil(findItem(page1Items, "|cffffff00[37+]|r Quest 1  |cff7c8798(Here)|r"), "page 1 shows difficulty-colored [37+] tag")
                T.assertNotNil(findItem(page1Items, "Next (2/2) >"), "page 1 includes Next page control")
                T.assertNil(findItem(page1Items, "< Previous (0/2)"), "page 1 omits Previous control")

                local page2Items, page2Heading = ChatUI.BuildPartyQuestsMenuItems(true, 2)
                T.assertEqual(page2Heading, "Share Quests (16-27 of 27)", "page 2 heading shows 16-27 of 27")
                T.assertNotNil(findItem(page2Items, "|cffff8040[42]|r Quest 27"), "page 2 shows remaining quests up to #27 with level color")
                T.assertNotNil(findItem(page2Items, "< Previous (1/2)"), "page 2 includes Previous control")
                T.assertNil(findItem(page2Items, "Next (3/2) >"), "page 2 omits Next control")

                ns.Actions.GetShareableQuests = origGetQuests
                _G.GetQuestDifficultyColor = origDiffColor

                -- Party Sync item appears in Group menu when available or active
                local origGetSync = ns.Actions.GetPartySyncState
                local origStartSync = ns.Actions.StartPartySync
                local origStopSync = ns.Actions.StopPartySync
                ns.Actions.GetPartySyncState = function()
                    return { exists = false, joined = false, canStart = true, canStop = false, pending = false }
                end
                ns.Actions.StartPartySync = function() table.insert(actionLog, "sync:start") return true end
                ns.Actions.StopPartySync = function() table.insert(actionLog, "sync:stop") return true end
                local syncStartItems = ChatUI.BuildPartyActionsMenuItems()
                local startSyncBtn = findItem(syncStartItems, "Start Party Sync")
                T.assertNotNil(startSyncBtn, "Group menu shows Start Party Sync when available")
                startSyncBtn.onClick()
                T.assertEqual(actionLog[#actionLog], "sync:start", "clicking Start Party Sync invokes StartPartySync")

                ns.Actions.GetPartySyncState = function()
                    return { exists = true, joined = true, canStart = false, canStop = true, pending = false }
                end
                local syncStopItems = ChatUI.BuildPartyActionsMenuItems()
                local stopSyncBtn = findItem(syncStopItems, "|cff40ff40Stop Party Sync|r")
                T.assertNotNil(stopSyncBtn, "Group menu shows Stop Party Sync when active")
                stopSyncBtn.onClick()
                T.assertEqual(actionLog[#actionLog], "sync:stop", "clicking Stop Party Sync invokes StopPartySync")

                ns.Actions.GetPartySyncState = origGetSync
                ns.Actions.StartPartySync = origStartSync
                ns.Actions.StopPartySync = origStopSync

                -- 3. Group leader: Roster bar shows both Invite and Rules dropdown; Rules menu supports loot/convert and two-step Reset Instances
                isLeader = true
                ChatUI.RenderPartyRoster(party)
                T.assertTrue(ChatUI.ui.partyInviteBar:IsShown(), "group leader sees single-row management bar")
                T.assertTrue(ChatUI.ui.partyRulesBtn:IsShown(), "group leader sees Rules dropdown on Invite row")

                local rulesItems = ChatUI.BuildPartyRulesMenuItems(party)
                T.assertNotNil(findItem(rulesItems, "* Loot: Group Loot"), "Rules menu marks active Loot Method")
                findItem(rulesItems, "Loot: Master Looter").onClick()
                findItem(rulesItems, "Threshold: Rare+").onClick()
                findItem(rulesItems, "Convert to Raid").onClick()

                -- First click on Reset All Instances arms confirmation without resetting yet
                local resetStep1 = findItem(rulesItems, "Reset All Instances...")
                T.assertNotNil(resetStep1, "Rules menu shows initial Reset All Instances...")
                resetStep1.onClick()
                T.assertTrue(ChatUI.state.confirmPartyReset, "first click arms confirmPartyReset")

                -- If the 4s timeout expires while the Confirm item callback is retained, clicking it re-arms instead of resetting
                local staleConfirm = findItem(ChatUI.BuildPartyRulesMenuItems(party), "Confirm: Reset All Instances")
                T.assertNotNil(staleConfirm, "Confirm item built while armed")
                Mock.FlushTimers()
                T.assertFalse(ChatUI.state.confirmPartyReset, "4s timeout clears confirmPartyReset")
                staleConfirm.onClick()
                T.assertTrue(ChatUI.state.confirmPartyReset, "expired Confirm click re-arms confirmation instead of resetting")
                T.assertNil( table.concat(actionLog, ","):find("resetinst", 1, true), "expired Confirm click did not invoke ResetAllInstances")

                local rulesConfirm = ChatUI.BuildPartyRulesMenuItems(party)
                local resetStep2 = findItem(rulesConfirm, "Confirm: Reset All Instances")
                T.assertNotNil(resetStep2, "re-opened Rules menu shows Confirm: Reset All Instances")
                resetStep2.onClick()
                T.assertFalse(ChatUI.state.confirmPartyReset, "second click clears confirmPartyReset")

                T.assertEqual(
                    table.concat(actionLog, ","),
                    "ready,pull:10,rolepoll,pull:0,share:all,share:zone,sync:start,sync:stop,method:2,thresh:3,convert,resetinst",
                    "all Group and Rules menu actions dispatched in order"
                )
            end,
        },
        {
            name = "All Chat includes Battle.net DMs and enables per-row reactions and inline replies (#206, #207)",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                Mock.SetState({ inGuild = true })
                _G.IsInGuild = function() return true end
                ns.Actions.GetBNetFriendInfo = function(key)
                    if key == "elara#1234" then
                        return {
                            bnetKey = "elara#1234",
                            bnetAccountID = 77,
                            displayName = "Elara",
                            isOnline = true,
                            gameAccountID = 8801,
                        }
                    end
                    return nil
                end

                local parent = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(parent)
                ChatUI.BuildConversationPane(parent)

                ns.Store.RecordMessage("guild hello", "Borin-Camelot", "Guild", "Guild", "Player-1001-0000BBBB", 701)
                ns.Store.RecordBNetMessage("elara#1234", "Elara", "elara#1234", 77, "bnet hello", false, 702)

                ChatUI.state.activeThreadId = "all"
                ChatUI.RenderActiveConversation()

                ---@type any
                local foundGuild = nil
                ---@type any
                local foundBNet = nil
                for i = 1, #ChatUI.state.msgPool do
                    local row = ChatUI.state.msgPool[i]
                    if row and row:IsShown() then
                        if row.rawText == "guild hello" then
                            foundGuild = row
                        elseif row.rawText == "bnet hello" then
                            foundBNet = row
                        end
                    end
                end

                T.assertNotNil(foundGuild, "All Chat renders Guild message")
                T.assertTrue(foundGuild.canInteract == true, "Guild row in All Chat supports reactions and replies")
                T.assertEqual(foundGuild.sourceThreadId, "channel:Guild", "Guild row tracks sourceThreadId")

                T.assertNotNil(foundBNet, "All Chat renders Battle.net DM message")
                T.assertTrue(foundBNet.isBNet == true, "BNet row flagged isBNet")
                T.assertTrue(foundBNet.canInteract == true, "BNet row in All Chat supports reactions and replies")
                T.assertEqual(foundBNet.sourceThreadId, "bnet:elara#1234", "BNet row tracks sourceThreadId")

                -- Old party messages from an archived group do not become interactive in a new group
                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                local p1 = ns.Store.SyncActiveParty("Party-OLD")
                ns.Store.RecordMessage("old group msg", "Borin-Camelot", "Party", "Party", "Player-1001-0000BBBB", 703)
                Mock.SetState({ inGroup = false })
                ns.Store.ArchiveActiveParty()
                Mock.SetState({ inGroup = true, zoneName = "Stockade" })
                local p2 = ns.Store.SyncActiveParty("Party-NEW")
                T.assertTrue(p1.id ~= p2.id, "new party has distinct ID")
                ChatUI.RenderActiveConversation()
                ---@type any
                local foundOldParty = nil
                for i = 1, #ChatUI.state.msgPool do
                    local row = ChatUI.state.msgPool[i]
                    if row and row:IsShown() and row.rawText == "old group msg" then
                        foundOldParty = row
                    end
                end
                T.assertNotNil(foundOldParty, "old party message rendered in All Chat")
                T.assertEqual(foundOldParty.sourceThreadId, "party:" .. p1.id, "old party message keeps original party threadId")
                T.assertFalse(foundOldParty.canInteract, "archived party message is not interactive in new group")

                -- Cross-realm / non-WoW BNet friend eligibility
                local keyOtherRealm, isLocalOther = ns.Actions.ResolveBNetFriendPlayerKey({
                    bnetKey = "other#1",
                    bnetAccountID = 90,
                    displayName = "Other",
                    isOnline = true,
                    clientProgram = "WoW",
                    characterName = "Borin",
                    realmName = "Stormrage",
                })
                T.assertEqual(keyOtherRealm, "Borin-Stormrage", "cross-realm BNet friend preserves remote realm in key")
                T.assertFalse(isLocalOther, "cross-realm BNet friend is marked non-local for /who")
                T.assertFalse(ns.Actions.IsBNetFriendInSameWoW({
                    bnetKey = "ow#1",
                    bnetAccountID = 91,
                    displayName = "OWFriend",
                    isOnline = true,
                    clientProgram = "Pro",
                    characterName = "Tracer",
                }), "non-WoW BNet friend is not eligible for WoW invite/profile")
            end,
        },
        {
            name = "Battle.net DM header exposes in-game character Whisper button and hydrates BNet character info",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                Mock.FireEvent("PLAYER_ENTERING_WORLD", true, false)

                Mock.Stub("BNGetNumFriends", function() return 1 end)
                Mock.Stub("C_BattleNet", {
                    GetFriendAccountInfo = function()
                        return {
                            bnetAccountID = 88,
                            accountName = "rastarockit",
                            battleTag = "rastarockit#1234",
                            gameAccountInfo = {
                                isOnline = true,
                                clientProgram = "WoW",
                                characterName = "Rastamag",
                                realmName = "Camelot",
                                characterLevel = 42,
                                className = "Mage",
                                areaName = "Stranglethorn Vale",
                                playerGuid = "Player-1001-0000CCCC",
                                gameAccountID = 8801,
                            },
                        }
                    end,
                })
                ns.Actions.RefreshFriendsCache()

                local foundBN = ns.Actions.FindOnlineBNetFriendByCharacter("Rastamag-Camelot")
                T.assertNotNil(foundBN, "finds online BNet friend by WoW character key")
                T.assertEqual(foundBN.bnetKey, "rastarockit#1234", "matches expected bnetKey")

                local hydrated = ns.Actions.HydratePlayerInfo("Rastamag-Camelot")
                T.assertNotNil(hydrated, "hydrates BNet friend's WoW character")
                T.assertEqual(hydrated.class, "MAGE", "hydrates class from online BNet info")
                T.assertEqual(hydrated.level, 42, "hydrates level from online BNet info")
                T.assertEqual(hydrated.lastArea, "Stranglethorn Vale", "hydrates zone from online BNet info")

                ns.Store.RecordBNetMessage("rastarockit#1234", "rastarockit", "rastarockit#1234", 88, "yo", false, 900)
                local ChatUI = ns._ChatUI
                ChatUI.state.activeThreadId = "bnet:rastarockit#1234"
                ChatUI.RenderActiveConversation()

                T.assertTrue(ChatUI.ui.dmWhisperBtn:IsShown(), "BNet DM header shows Whisper button when friend is in same WoW")
                local openedCharKey = nil
                local origOpenDM = ns.UI.ChatWindow.OpenDM
                ns.UI.ChatWindow.OpenDM = function(k) openedCharKey = k end
                ChatUI.ui.dmWhisperBtn:GetScript("OnClick")(ChatUI.ui.dmWhisperBtn)
                ns.UI.ChatWindow.OpenDM = origOpenDM
                T.assertEqual(openedCharKey, "Rastamag-Camelot", "clicking Whisper button opens in-game character DM")

                -- Offline BNet friend hides the Whisper button
                Mock.Stub("BNGetNumFriends", function() return 0 end)
                ns.Actions.RefreshFriendsCache()
                ChatUI.RenderActiveConversation()
                T.assertFalse(ChatUI.ui.dmWhisperBtn:IsShown(), "BNet DM header hides Whisper button when friend is offline")

                -- Renamed BNet character migrates existing history instead of overwriting GUID mapping
                ns.Store.RecordMessage("old whisper", "OldRasta-Camelot", "Whisper", nil, "Player-1001-0000DDDD", 901)
                Mock.Stub("BNGetNumFriends", function() return 1 end)
                Mock.Stub("C_BattleNet", {
                    GetFriendAccountInfo = function()
                        return {
                            bnetAccountID = 89,
                            accountName = "rastarockit",
                            battleTag = "rastarockit#1234",
                            gameAccountInfo = {
                                isOnline = true,
                                clientProgram = "WoW",
                                characterName = "NewRasta",
                                realmName = "Camelot",
                                characterLevel = 45,
                                className = "Mage",
                                playerGuid = "Player-1001-0000DDDD",
                                gameAccountID = 8901,
                            },
                        }
                    end,
                })
                ns.Actions.RefreshFriendsCache()
                local migrated = ns.Actions.HydratePlayerInfo("NewRasta-Camelot")
                T.assertNotNil(migrated, "hydrates renamed BNet character")
                T.assertEqual(migrated.guid, "Player-1001-0000DDDD", "preserves GUID after rename reconciliation")
                T.assertEqual(migrated.total, 1, "migrates prior message count from old character key")
                T.assertNil(ns.Store.GetPlayer("OldRasta-Camelot"), "removes superseded character key after rename")

                -- Reused character name archives previous character instead of keeping old GUID
                ns.Store.RecordMessage("previous owner", "Reused-Camelot", "Say", "Elwynn", "Player-1001-00001111", 902)
                Mock.Stub("C_BattleNet", {
                    GetFriendAccountInfo = function()
                        return {
                            bnetAccountID = 90,
                            accountName = "newfriend",
                            battleTag = "newfriend#5678",
                            gameAccountInfo = {
                                isOnline = true,
                                clientProgram = "WoW",
                                characterName = "Reused",
                                realmName = "Camelot",
                                characterLevel = 30,
                                className = "Warrior",
                                playerGuid = "Player-1001-00002222",
                                gameAccountID = 9001,
                            },
                        }
                    end,
                })
                ns.Actions.RefreshFriendsCache()
                local reused = ns.Actions.HydratePlayerInfo("Reused-Camelot")
                T.assertNotNil(reused, "hydrates new owner of reused character name")
                T.assertEqual(reused.guid, "Player-1001-00002222", "assigns online BNet friend's GUID to active record")
                T.assertEqual(reused.total, 0, "starts clean record for new character")
                T.assertNotNil(ns.Store.GetPlayer("Reused-Camelot#001111"), "archives previous character record by GUID suffix")

                -- GUID-less cross-realm BNet character still persists BNet link and reports online presence
                Mock.Stub("C_BattleNet", {
                    GetFriendAccountInfo = function()
                        return {
                            bnetAccountID = 91,
                            accountName = "xrealmfriend",
                            battleTag = "xrealm#9999",
                            gameAccountInfo = {
                                isOnline = true,
                                clientProgram = "WoW",
                                characterName = "XRealmChar",
                                realmName = "Stormrage",
                                characterLevel = 50,
                                className = "Priest",
                                gameAccountID = 9101,
                            },
                        }
                    end,
                })
                ns.Actions.RefreshFriendsCache()
                local xrealm = ns.Actions.HydratePlayerInfo("XRealmChar-Stormrage")
                T.assertNotNil(xrealm, "hydrates GUID-less cross-realm BNet character")
                T.assertEqual(xrealm.bnetKey, "xrealm#9999", "persists bnetKey even without playerGuid")
                local xrealmPresence = ns.Actions.GetPlayerPresence("XRealmChar-Stormrage", xrealm)
                T.assertEqual(xrealmPresence.status, "online", "cross-realm GUID-less BNet character reports online presence")

                -- Opposite-faction BNet friend disables Invite to Party & in-game Whisper (unless cross-faction parties allowed)
                Mock.Stub("UnitFactionGroup", function() return "Horde", "Horde" end)
                local inviteCalls = 0
                Mock.Stub("C_BattleNet", {
                    GetFriendAccountInfo = function()
                        return {
                            bnetAccountID = 92,
                            accountName = "allyfriend",
                            battleTag = "allyfriend#4321",
                            gameAccountInfo = {
                                isOnline = true,
                                clientProgram = "WoW",
                                characterName = "AllyPaladin",
                                realmName = "Camelot",
                                factionName = "Alliance",
                                characterLevel = 60,
                                className = "Paladin",
                                gameAccountID = 9201,
                            },
                        }
                    end,
                    InviteFriend = function()
                        inviteCalls = inviteCalls + 1
                    end,
                })
                Mock.Stub("C_PartyInfo", {
                    CanFormCrossFactionParties = function() return false end,
                })
                ns.Actions.RefreshFriendsCache()

                local allyInfo = ns.Actions.GetBNetFriendInfo("allyfriend#4321")
                T.assertTrue(ns.Actions.IsBNetFriendOppositeFaction(allyInfo), "detects opposite-faction BNet friend")
                local canInv, invReason = ns.Actions.CanInviteBNetFriend(allyInfo)
                T.assertFalse(canInv, "blocks invite to opposite-faction BNet friend when cross-faction parties disallowed")
                T.assertEqual(invReason, "Opposite faction", "reports opposite faction reason")
                T.assertFalse(ns.Actions.InviteBNetFriend("allyfriend#4321", 92), "InviteBNetFriend refuses opposite-faction friend")
                T.assertEqual(inviteCalls, 0, "does not invoke C_BattleNet.InviteFriend for opposite-faction friend")

                local roster = ns.Actions.GetFriendsRoster()
                T.assertEqual(#roster.online, 1, "includes opposite-faction BNet friend in online roster")
                T.assertTrue(roster.online[1].isOppositeFaction, "marks roster entry as opposite faction")
                T.assertFalse(roster.online[1].canInvite, "marks roster entry as non-invitable")

                ns.Store.RecordBNetMessage("allyfriend#4321", "allyfriend", "allyfriend#4321", 92, "hey", false, 903)
                ChatUI.state.activeThreadId = "bnet:allyfriend#4321"
                ChatUI.RenderActiveConversation()
                T.assertTrue(ChatUI.ui.dmWhisperBtn:IsShown(), "keeps Whisper button visible for opposite-faction BNet friend")
                T.assertFalse(ChatUI.ui.dmWhisperBtn:IsEnabled(), "disables Whisper button for opposite-faction BNet friend")
                T.assertFalse(ChatUI.ui.dmWhoBtn:IsShown(), "hides /who button for opposite-faction BNet friend")

                -- Even when the opposite-faction character already has saved history/DM records, /w still omits it
                ns.Store.RecordMessage("earlier whisper", "AllyPaladin-Camelot", "Whisper", nil, "Player-1001-0000EEEE", 904)
                local allyWhisperSuggestions = ChatUI.GetAutocompleteSuggestions("/w ally")
                T.assertEqual(#allyWhisperSuggestions, 1, "/w autocomplete omits opposite-faction WoW character even with saved DM history")
                T.assertEqual(allyWhisperSuggestions[1].kind, "bnet", "/w autocomplete still offers Battle.net DM")

                -- Cross-faction party support re-enables invites automatically
                Mock.Stub("C_PartyInfo", {
                    CanFormCrossFactionParties = function() return true end,
                })
                T.assertTrue(ns.Actions.CanInviteBNetFriend(allyInfo), "allows invite when CanFormCrossFactionParties is true")
            end,
        },
        {
            name = "Self Ding cards suppress 0-count Gratz starter in Chat and Guild Chat while showing peer Gratz tallies",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerFull()
                Mock.Stub("IsInGuild", function() return true end)
                Mock.Stub("GetGuildInfo", function() return "Knights of Camelot" end)
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                Mock.FireEvent("PLAYER_ENTERING_WORLD", true, false)
                Mock.FlushTimers()

                local selfFullName, selfGuid = ns.Util.GetSelfIdentity()
                local selfKey, selfShort = ns.Util.NormalizePlayer(selfFullName or "Aria-Camelot")
                local selfDingId = ns.Ding.BuildDingId(selfKey, 25, 1700000100)
                local peerDingId = "ding:borinironbrook-camelot:26:28333335"

                ns.Store.RecordGuildNotice("ding", ns.Ding.FormatMilestoneText(selfShort, "MAGE", 25, "Westfall"), selfFullName, selfGuid, nil, {
                    dingId = selfDingId,
                    senderKey = selfKey,
                    senderName = selfShort,
                })
                ns.Store.RecordGuildNotice("ding", ns.Ding.FormatMilestoneText("Borin Ironbrook", "HUNTER", 26, "Westfall"), "Borin Ironbrook-Camelot", "Player-1001-0000BBBB", nil, {
                    dingId = peerDingId,
                    senderKey = "Borin Ironbrook-Camelot",
                    senderName = "Borin Ironbrook",
                })

                local ChatUI = ns._ChatUI
                ChatUI.state.activeThreadId = "channel:Guild"
                ChatUI.RenderActiveConversation()

                local function findChatRow(msgId)
                    for i = 1, #ChatUI.state.msgPool do
                        local row = ChatUI.state.msgPool[i]
                        if row and row:IsShown() and row.msgId == msgId then
                            return row
                        end
                    end
                    return nil
                end

                local mainFrame = ns.UI.MainWindow and ns.UI.MainWindow.GetFrame and ns.UI.MainWindow.GetFrame() or UIParent
                ns.UI.GuildChatTab.SetChannel("Guild")
                ns.UI.GuildChatTab.Refresh()

                local function findGuildRow(frame, msgId)
                    if not frame then
                        return nil
                    end
                    if frame._msgId == msgId and frame:IsShown() then
                        return frame
                    end
                    if frame.GetChildren then
                        local children = { frame:GetChildren() }
                        for i = 1, #children do
                            local hit = findGuildRow(children[i], msgId)
                            if hit then
                                return hit
                            end
                        end
                    end
                    return nil
                end

                -- 1. Before any reactions: self card hides 0-count Gratz starter; peer card shows "Gratz"
                local selfChatRow = findChatRow(selfDingId)
                local peerChatRow = findChatRow(peerDingId)
                T.assertNotNil(selfChatRow, "Chat renders self Ding row")
                T.assertNotNil(peerChatRow, "Chat renders peer Ding row")
                T.assertFalse(selfChatRow.reactionBar:IsShown(), "Chat hides 0-count Gratz starter on self Ding")
                T.assertTrue(peerChatRow.reactionBar:IsShown(), "Chat shows Gratz starter on peer Ding")
                T.assertEqual(peerChatRow.reactionPills[1].countText:GetText(), "Gratz", "Chat peer starter text is Gratz")

                local selfGuildRow = findGuildRow(mainFrame, selfDingId)
                local peerGuildRow = findGuildRow(mainFrame, peerDingId)
                T.assertNotNil(selfGuildRow, "GuildChatTab renders self Ding row")
                T.assertNotNil(peerGuildRow, "GuildChatTab renders peer Ding row")
                T.assertFalse(selfGuildRow._reactionBar:IsShown(), "GuildChatTab hides 0-count Gratz starter on self Ding")
                T.assertTrue(peerGuildRow._reactionBar:IsShown(), "GuildChatTab shows Gratz starter on peer Ding")
                T.assertEqual(peerGuildRow._reactionPills[1].countText:GetText(), "Gratz", "GuildChatTab peer starter text is Gratz")

                -- 2. After a peer reacts Gratz to the self Ding: both renderers show "Gratz 1"
                ns.Comm.OnAddonMessage("SQWK", "S1|RXN|+|gratz|" .. selfDingId, "GUILD", "Borin Ironbrook-Camelot")
                ChatUI.RenderActiveConversation()
                ns.UI.GuildChatTab.Refresh()

                local selfChatAfter = findChatRow(selfDingId)
                T.assertNotNil(selfChatAfter, "Chat still renders self Ding row after peer Gratz")
                T.assertTrue(selfChatAfter.reactionBar:IsShown(), "Chat shows Gratz tally on self Ding after peer reacts")
                T.assertEqual(selfChatAfter.reactionPills[1].countText:GetText(), "Gratz 1", "Chat self Ding tally label is Gratz 1")

                local selfGuildAfter = findGuildRow(mainFrame, selfDingId)
                T.assertNotNil(selfGuildAfter, "GuildChatTab still renders self Ding row after peer Gratz")
                T.assertTrue(selfGuildAfter._reactionBar:IsShown(), "GuildChatTab shows Gratz tally on self Ding after peer reacts")
                T.assertEqual(selfGuildAfter._reactionPills[1].countText:GetText(), "Gratz 1", "GuildChatTab self Ding tally label is Gratz 1")
            end,
        },
    })
end
