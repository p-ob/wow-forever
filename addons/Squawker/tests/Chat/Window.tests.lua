---@diagnostic disable: undefined-global, undefined-field, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/Window", {
        {
            name = "ParseThreadId parses all, channel, dm, bnet, party, and invalid thread IDs",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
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
                local ns = Mock.LoadSquawkerChatUI()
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
        {
            name = "OnNewMessage counts party chat as unread while a non-Chat party sub-tab is open and keeps it until Chat is selected",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI
                local ChatWindow = ns.UI.ChatWindow

                ChatUI.ui.frame = { IsShown = function() return true end }
                ChatUI.state.isCollapsed = false
                ChatUI.state.isFocused = true
                ChatUI.state.activeThreadId = "party:p1"

                ChatUI.state.partySubTab = "chat"
                ChatWindow.OnNewMessage("party:p1", false)
                T.assertEqual(ns.Store.GetUnread("party:p1"), 0, "no unread while reading Chat sub-tab")

                ChatUI.state.partySubTab = "roster"
                ChatWindow.OnNewMessage("party:p1", false)
                ChatWindow.OnNewMessage("party:p1", false)
                T.assertEqual(ns.Store.GetUnread("party:p1"), 2, "unread counted on Roster sub-tab")

                ChatUI.ClearUnreadForActiveView()
                T.assertEqual(ns.Store.GetUnread("party:p1"), 2, "focus/click does not clear unread on Roster sub-tab")

                ChatUI.state.partySubTab = "chat"
                ChatUI.ClearUnreadForActiveView()
                T.assertEqual(ns.Store.GetUnread("party:p1"), 0, "returning to Chat clears unread")
            end,
        },
        {
            name = "OnNewMessage plays alert sound for unread DM, BNet, and Party threads only when not actively reading",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI
                local ChatWindow = ns.UI.ChatWindow

                local played = {}
                _G.SOUNDKIT = { TELL_MESSAGE = 3081, UI_BNET_TOAST = 18019 }
                _G.PlaySound = function(id, channel)
                    table.insert(played, { id = id, channel = channel })
                end

                -- Simulate ChatWindow open and focused on Trade channel
                ChatUI.ui.frame = {
                    IsShown = function() return true end,
                }
                ChatUI.state.isCollapsed = false
                ChatUI.state.isFocused = true
                ChatUI.state.activeThreadId = "channel:Trade"

                -- DM while reading Trade -> plays default sound (TELL_MESSAGE)
                ChatWindow.OnNewMessage("dm:Alice-Camelot", false)
                T.assertEqual(#played, 1, "DM plays sound when viewing another thread")
                T.assertEqual(played[1].id, 3081, "DM uses default TELL_MESSAGE sound")
                T.assertEqual(played[1].channel, "Master", "plays on Master channel")

                -- BNet DM while reading Trade -> plays sound
                ChatWindow.OnNewMessage("bnet:alex#1234", false)
                T.assertEqual(#played, 2, "BNet DM plays sound when viewing another thread")

                -- Party message while reading Trade -> plays sound
                ChatWindow.OnNewMessage("party:p1", false)
                T.assertEqual(#played, 3, "Party message plays sound when viewing another thread")

                -- Public channel message -> never plays sound
                ChatWindow.OnNewMessage("channel:General", false)
                T.assertEqual(#played, 3, "Public channel does not play sound")

                -- Self message -> never plays sound
                ChatWindow.OnNewMessage("party:p1", true)
                T.assertEqual(#played, 3, "Self message does not play sound")

                -- Actively reading the DM thread -> no sound
                ChatUI.state.activeThreadId = "dm:Alice-Camelot"
                ChatWindow.OnNewMessage("dm:Alice-Camelot", false)
                T.assertEqual(#played, 3, "No sound when actively reading that DM thread")

                -- Same DM thread when unfocused -> plays sound
                ChatUI.state.isFocused = false
                ChatWindow.OnNewMessage("dm:Alice-Camelot", false)
                T.assertEqual(#played, 4, "Plays sound when chat window is not focused")

                -- Viewing party thread while focused -> no sound
                ChatUI.state.activeThreadId = "party:p1"
                ChatUI.state.isFocused = true
                ChatWindow.OnNewMessage("party:p1", false)
                T.assertEqual(#played, 4, "No sound when actively viewing party thread in ChatWindow")
                ChatUI.state.isFocused = false

                -- Selecting alternate sound plays that SoundKit ID
                ns.Store.SetChatAlertSound("bnet")
                ChatWindow.OnNewMessage("party:p1", false)
                T.assertEqual(#played, 5, "Alternate sound plays for party message")
                T.assertEqual(played[5].id, 18019, "Uses UI_BNET_TOAST sound")

                -- Setting sound to Off suppresses alerts
                ns.Store.SetChatAlertSound("none")
                ChatWindow.OnNewMessage("dm:Alice-Camelot", false)
                ChatWindow.OnNewMessage("party:p1", false)
                T.assertEqual(#played, 5, "Off setting suppresses DM and Party alert sounds")
            end,
        },
        {
            name = "OnSizeChanged uses lightweight sidebar scroll update and message reflow instead of full rerender",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI
                local ChatWindow = ns.UI.ChatWindow

                ChatUI.ui.frame = {
                    IsShown = function() return true end,
                }
                ChatUI.state.isCollapsed = false

                local calls = {
                    renderSidebar = 0,
                    renderConv = 0,
                    updateSidebarScroll = 0,
                    reflowMessages = 0,
                }
                ChatUI.RenderSidebar = function() calls.renderSidebar = calls.renderSidebar + 1 end
                ChatUI.RenderActiveConversation = function() calls.renderConv = calls.renderConv + 1 end
                ChatUI.UpdateSidebarScrollLayout = function() calls.updateSidebarScroll = calls.updateSidebarScroll + 1 end
                ChatUI.ReflowMessages = function() calls.reflowMessages = calls.reflowMessages + 1 end

                ChatWindow.OnSizeChanged()

                T.assertEqual(calls.renderSidebar, 0, "does not rebuild sidebar on resize")
                T.assertEqual(calls.renderConv, 0, "does not rebuild conversation messages on resize")
                T.assertEqual(calls.updateSidebarScroll, 1, "updates sidebar scrollbar on resize")
                T.assertEqual(calls.reflowMessages, 1, "reflows existing messages on resize")

                -- Party sub-tabs (Roster, Loot, Stats, Awards) must re-render and relayout party tab bar on resize
                local partyBarCalls = 0
                ChatUI.LayoutPartyTabBar = function() partyBarCalls = partyBarCalls + 1 end
                ChatUI.state.activeThreadId = "party:p1"
                ChatUI.state.partySubTab = "roster"
                ChatWindow.OnSizeChanged()

                T.assertEqual(partyBarCalls, 1, "relayouts party tab bar on resize")
                T.assertEqual(calls.renderConv, 1, "re-renders active non-chat party sub-tab on resize")
                T.assertEqual(calls.reflowMessages, 1, "skips ReflowMessages when viewing party roster")
            end,
        },
        {
            name = "CycleComposeTarget cycles All Chat targets, Local Say/Yell, Raid Warning, and DM threads",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local focused = 0
                ChatUI.ui.inputWrap = { IsShown = function() return true end }
                ChatUI.ui.composeInput = {
                    SetFocus = function() focused = focused + 1 end,
                    GetText = function() return "" end,
                    SetText = function() end,
                    SetCursorPosition = function() end,
                    ClearFocus = function() end,
                }
                ChatUI.RenderActiveConversation = function() end
                ChatUI.RenderSidebar = function() end

                -- All Chat: Say -> Yell -> Say (forward & reverse)
                ChatUI.state.activeThreadId = "all"
                ChatUI.state.allChatTarget = { label = "Say", chatType = "SAY", colorHex = "f0f0f0" }
                T.assertTrue(ChatUI.CycleComposeTarget(false), "cycles All Chat forward")
                T.assertEqual(ChatUI.state.allChatTarget.chatType, "YELL", "Say -> Yell")
                T.assertTrue(ChatUI.CycleComposeTarget(true), "cycles All Chat reverse")
                T.assertEqual(ChatUI.state.allChatTarget.chatType, "SAY", "Yell -> Say")

                -- Local: SAY <-> YELL
                ChatUI.state.activeThreadId = "channel:Local"
                ChatUI.state.localSubMode = "SAY"
                T.assertTrue(ChatUI.CycleComposeTarget(false), "cycles Local mode")
                T.assertEqual(ChatUI.state.localSubMode, "YELL", "SAY -> YELL")

                -- Party/Raid: toggles GROUP <-> RAID_WARNING only when permitted
                ChatUI.state.activeThreadId = "party:p1"
                ChatUI.state.groupSendMode = "GROUP"
                ns.Actions.CanSendRaidWarning = function() return false end
                T.assertFalse(ChatUI.CycleComposeTarget(false), "no-op when not raid leader/assistant")
                ns.Actions.CanSendRaidWarning = function() return true end
                T.assertTrue(ChatUI.CycleComposeTarget(false), "toggles Raid Warning for raid leader/assistant")
                T.assertEqual(ChatUI.state.groupSendMode, "RAID_WARNING", "GROUP -> RAID_WARNING")

                -- DM threads: cycles between recent whispers
                ns.Store.RecordMessage("hey", "Alice-Camelot", "Whisper", "Whisper", "Player-1001-0000AAA1", 1001)
                ns.Store.RecordMessage("yo", "Borin-Camelot", "Whisper", "Whisper", "Player-1001-0000BBB2", 1002)
                ChatUI.state.activeThreadId = "dm:Alice-Camelot"
                T.assertTrue(ChatUI.CycleComposeTarget(false), "cycles to next DM thread")
                T.assertEqual(ChatUI.state.activeThreadId, "dm:Borin-Camelot", "switched from Alice to Borin")
                T.assertTrue(focused > 0, "keeps compose input focused")
            end,
        },
        {
            name = "ResolveReplyThreadId and OpenQuickReply jump to last incoming DM or fallback tell target",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatWindow = ns.UI.ChatWindow

                local openedDM, openedBNet = nil, nil
                ChatWindow.OpenDM = function(key) openedDM = key end
                ChatWindow.OpenBNetDM = function(key) openedBNet = key end

                -- Fallback to ChatEdit_GetLastTellTarget when no incoming message recorded yet
                _G.ChatEdit_GetLastTellTarget = function() return "Borin-Camelot" end
                T.assertEqual(ChatWindow.ResolveReplyThreadId(), "dm:Borin-Camelot", "falls back to last tell target")
                T.assertTrue(ChatWindow.OpenQuickReply(), "opens character DM")
                T.assertEqual(openedDM, "Borin-Camelot", "opened Borin DM")
                _G.ChatEdit_GetLastTellTarget = nil

                -- Incoming Battle.net whisper takes precedence
                ChatWindow.OnNewMessage("bnet:alex#1234", false)
                T.assertEqual(ChatWindow.ResolveReplyThreadId(), "bnet:alex#1234", "tracks last incoming BNet DM")
                T.assertTrue(ChatWindow.OpenQuickReply(), "opens BNet DM")
                T.assertEqual(openedBNet, "alex#1234", "opened alex#1234 BNet DM")
            end,
        },
        {
            name = "OnNewMessage plays throttled alert sound on keyword or mention match in public channels",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI
                local ChatWindow = ns.UI.ChatWindow

                local played = 0
                local fakeNow = 100
                _G.GetTime = function() return fakeNow end
                _G.SOUNDKIT = { TELL_MESSAGE = 3081 }
                _G.PlaySound = function() played = played + 1 end

                ns.Store.SetKeywordAlerts("BWL, tank")
                ns.Store.SetKeywordAlertSound(true)
                ChatUI.state.activeThreadId = "all"

                -- Non-matching public message -> silent
                ChatWindow.OnNewMessage("channel:Trade", false, "WTS Linen Cloth")
                T.assertEqual(played, 0, "non-matching Trade message silent")

                -- Matching keyword -> plays sound
                ChatWindow.OnNewMessage("channel:LFG", false, "LFM tank for BWL")
                T.assertEqual(played, 1, "keyword match plays sound")

                -- Throttled within 3s window
                fakeNow = 101
                ChatWindow.OnNewMessage("channel:LFG", false, "LF tank UBRS")
                T.assertEqual(played, 1, "throttled within 3 seconds")

                -- Plays again after cooldown
                fakeNow = 105
                ChatWindow.OnNewMessage("channel:LFG", false, "LF tank UBRS")
                T.assertEqual(played, 2, "plays again after 3s cooldown")

                -- Muted channel or self message never pings
                fakeNow = 110
                ns.Store.ToggleChatChannelMuted("Trade")
                ChatWindow.OnNewMessage("channel:Trade", false, "WTB BWL run")
                ChatWindow.OnNewMessage("channel:LFG", true, "LFM BWL")
                T.assertEqual(played, 2, "muted channel and self messages do not ping")
            end,
        },
        {
            name = "GetActiveSpokenLanguage resolves selected racial language and resets if no longer known",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local knowsDarnassian = true
                _G.GetDefaultLanguage = function() return "Common", 7 end
                _G.GetNumLanguages = function() return knowsDarnassian and 2 or 1 end
                _G.GetLanguageByIndex = function(i)
                    if i == 1 then return "Common", 7 end
                    if i == 2 and knowsDarnassian then return "Darnassian", 2 end
                end

                local id1, name1, nonDef1 = ChatUI.GetActiveSpokenLanguage()
                T.assertEqual(id1, 7, "defaults to Common")
                T.assertEqual(name1, "Common", "default name Common")
                T.assertFalse(nonDef1, "Common is default")

                ChatUI.state.spokenLanguageId = 2
                local id2, name2, nonDef2 = ChatUI.GetActiveSpokenLanguage()
                T.assertEqual(id2, 2, "uses selected Darnassian")
                T.assertEqual(name2, "Darnassian", "selected name Darnassian")
                T.assertTrue(nonDef2, "Darnassian is non-default")

                -- If character loses the extra language, resets cleanly to default
                knowsDarnassian = false
                local id3, name3, nonDef3 = ChatUI.GetActiveSpokenLanguage()
                T.assertEqual(id3, 7, "falls back to Common")
                T.assertEqual(name3, "Common", "fallback name Common")
                T.assertFalse(nonDef3, "not non-default after fallback")

                _G.GetDefaultLanguage = nil
                _G.GetNumLanguages = nil
                _G.GetLanguageByIndex = nil
            end,
        },
        {
            name = "AppendPlayerMenuItems builds player context menu entries with Theme colors cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                ns.Store.RecordMessage("hello", "Borin-Camelot", "General", "General - Durotar", "Player-1001-0000BBBB", 401)
                local items = {}
                ChatUI.AppendPlayerMenuItems(items, "Borin-Camelot", {
                    displayName = "Borin",
                    includeDM = true,
                })

                local labels = {}
                local ignoreItem = nil
                for i = 1, #items do
                    labels[items[i].label] = true
                    if items[i].label == "Ignore Player" then
                        ignoreItem = items[i]
                    end
                end
                T.assertTrue(labels["Direct Message (Whisper)"], "includes DM action")
                T.assertTrue(labels["View Profile"], "includes View Profile action")
                T.assertTrue(labels["/who Lookup"], "includes /who Lookup action")
                T.assertTrue(labels["Invite to Party"], "includes Invite to Party action")
                T.assertTrue(ignoreItem ~= nil, "includes Ignore Player action")
                T.assertEqual(ignoreItem.color, ns.Theme.DANGER, "Ignore Player uses Theme.DANGER")
            end,
        },
        {
            name = "Responsive chat layout switches between horizontal and vertical orientations and scales sidebar width/height",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerFull()
                ns.Store.Init()
                ns.UI.MainWindow.Init()
                local ChatUI = ns._ChatUI
                local ChatWindow = ns.UI.ChatWindow

                -- Default auto mode
                T.assertEqual(ns.Store.GetChatLayoutMode(), "auto", "defaults to auto layout mode")
                T.assertEqual(ChatUI.ResolveChatOrientation(560, 420), "horizontal", "landscape default is horizontal")
                T.assertEqual(ChatUI.ResolveChatOrientation(1600, 900), "horizontal", "wide landscape is horizontal")
                T.assertEqual(ChatUI.ResolveChatOrientation(600, 1200), "vertical", "tall portrait switches to vertical")
                T.assertEqual(ChatUI.ResolveChatOrientation(440, 620), "vertical", "narrow tall window switches to vertical")

                -- Adaptive sidebar sizing
                T.assertEqual(ChatUI.ComputeSidebarSize("horizontal", 540, 380), ns.Layout.CHAT_SIDEBAR_WIDTH, "normal horizontal keeps base sidebar width")
                T.assertEqual(ChatUI.ComputeSidebarSize("horizontal", 1000, 800), 200, "wide horizontal scales sidebar width smoothly")
                T.assertEqual(ChatUI.ComputeSidebarSize("horizontal", 1800, 900), ns.Layout.CHAT_SIDEBAR_MAX_WIDTH, "very wide horizontal caps sidebar width")
                T.assertEqual(ChatUI.ComputeSidebarSize("vertical", 580, 1100), 260, "tall vertical caps stacked sidebar height")
                T.assertEqual(ChatUI.ComputeSidebarSize("vertical", 420, 400), 120, "short vertical respects min stacked height when space allows")
                T.assertEqual(ChatUI.ComputeSidebarSize("vertical", 400, 234), 68, "very short vertical reserves usable conversation height")

                -- Applying vertical layout stacks sidebar on top and flips toggle chevron to up/down
                local mainFrame = ns.UI.MainWindow.GetFrame()
                mainFrame:SetSize(540, 1000)
                ChatWindow.OnSizeChanged(540, 1000)
                T.assertEqual(ChatWindow.GetEffectiveOrientation(), "vertical", "OnSizeChanged switches to vertical on portrait size")
                local p1 = ChatUI.ui.rightPane:GetPoint(1)
                T.assertEqual(p1, "TOPLEFT", "rightPane anchored at TOPLEFT")
                local _, relTo, relPoint = ChatUI.ui.rightPane:GetPoint(1)
                T.assertEqual(relTo, ChatUI.ui.sidebarWrap, "rightPane anchored to sidebarWrap")
                T.assertEqual(relPoint, "BOTTOMLEFT", "rightPane stacked below sidebarWrap in vertical mode")
                T.assertEqual(ChatUI.ui.sidebarToggleBtn._icon._chevronDir, "up", "expanded vertical chevron points up")

                -- Collapsing sidebar in vertical mode flips chevron down and expands rightPane to full body
                ChatWindow.ToggleSidebar()
                T.assertEqual(ChatUI.ui.sidebarToggleBtn._icon._chevronDir, "down", "collapsed vertical chevron points down")
                ChatWindow.ToggleSidebar()

                -- Manual horizontal override forces side-by-side even on portrait dimensions
                ns.Store.SetChatLayoutMode("horizontal")
                ChatWindow.ApplyLayout(540, 1000)
                T.assertEqual(ChatWindow.GetEffectiveOrientation(), "horizontal", "manual horizontal override wins on portrait dimensions")
                local _, hRelTo, hRelPoint = ChatUI.ui.rightPane:GetPoint(1)
                T.assertEqual(hRelTo, ChatUI.ui.sidebarWrap, "rightPane anchored to sidebarWrap in horizontal mode")
                T.assertEqual(hRelPoint, "TOPRIGHT", "rightPane anchored to right of sidebarWrap in horizontal mode")
                T.assertEqual(ChatUI.ui.sidebarToggleBtn._icon._chevronDir, "left", "expanded horizontal chevron points left")

                -- Manual vertical override forces stacked even on wide landscape dimensions
                ns.Store.SetChatLayoutMode("vertical")
                ChatWindow.ApplyLayout(1400, 700)
                T.assertEqual(ChatWindow.GetEffectiveOrientation(), "vertical", "manual vertical override wins on landscape dimensions")

                -- Width-only resize in vertical mode re-renders sidebar so row widths stay in sync
                local renderCalls = 0
                local origRenderSidebar = ChatUI.RenderSidebar
                ChatUI.RenderSidebar = function()
                    renderCalls = renderCalls + 1
                    origRenderSidebar()
                end
                mainFrame:Show()
                mainFrame:SetSize(900, 700)
                ChatWindow.OnSizeChanged(900, 700)
                ChatUI.RenderSidebar = origRenderSidebar
                T.assertEqual(renderCalls, 1, "width-only resize in vertical mode re-renders sidebar")
            end,
        },
        {
            name = "MainWindow dynamic resize bounds adapt to large multi-monitor UIParent and clamp on smaller displays",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerFull()
                ns.Store.Init()

                -- Simulate a large spanned/Offhand UIParent (3200 x 1600)
                UIParent:SetSize(3200, 1600)
                local minW, minH, maxW, maxH = ns.UI.MainWindow.GetDynamicResizeBounds()
                T.assertEqual(minW, ns.Layout.MIN_CHAT_WIDTH, "minW matches constant")
                T.assertEqual(minH, ns.Layout.MIN_CHAT_HEIGHT, "minH matches constant")
                T.assertEqual(maxW, 3184, "maxW dynamically spans UIParent minus margin")
                T.assertEqual(maxH, 1584, "maxH dynamically spans UIParent minus margin")

                ns.Store.SaveChatWindowSize(1800, 1400)
                ns.UI.MainWindow.Init()
                local frame = ns.UI.MainWindow.GetFrame()
                T.assertEqual(frame:GetWidth(), 1800, "restores large width on spanned display")
                T.assertEqual(frame:GetHeight(), 1400, "restores tall height on spanned display")

                -- DetailDrawer height stays capped so tall portrait Squawker does not over-stretch Profile card
                ns.UI.DetailDrawer.SyncHeight(1400)
                T.assertEqual(_G["SquawkerDetailFrame"]:GetHeight(), ns.Layout.MAX_MAIN_HEIGHT, "DetailDrawer height capped at MAX_MAIN_HEIGHT")

                -- Shrinking UIParent clamps window bounds and current frame size cleanly
                UIParent:SetSize(1280, 720)
                ns.UI.MainWindow.SyncResizeBounds()
                T.assertEqual(frame:GetWidth(), 1264, "SyncResizeBounds clamps width to smaller display")
                T.assertEqual(frame:GetHeight(), 704, "SyncResizeBounds clamps height to smaller display")

                -- Shrinking UIParent while collapsed recalculates chat orientation upon expand
                UIParent:SetSize(3200, 1600)
                ns.UI.MainWindow.SyncResizeBounds()
                frame:Show()
                frame:SetSize(560, 1100)
                ns.UI.ChatWindow.OnSizeChanged(560, 1100)
                T.assertEqual(ns.UI.ChatWindow.GetEffectiveOrientation(), "vertical", "portrait before collapse")
                ns.UI.MainWindow.ToggleCollapse()
                T.assertTrue(ns.UI.MainWindow.IsCollapsed(), "collapsed cleanly")
                UIParent:SetSize(1280, 500)
                ns.UI.MainWindow.SyncResizeBounds()
                ns.UI.MainWindow.ToggleCollapse()
                T.assertFalse(ns.UI.MainWindow.IsCollapsed(), "expanded cleanly")
                T.assertEqual(ns.UI.ChatWindow.GetEffectiveOrientation(), "horizontal", "recalculates orientation on expand after collapsed display shrink")

                -- Offhand-style setup: UIParent constrained to primary landscape monitor while physical window spans portrait monitor
                UIParent:SetSize(1366, 768)
                _G.GetPhysicalScreenSize = function() return 4000, 2560 end
                UIParent.GetEffectiveScale = function() return 1.0 end
                local _, _, offW, offH = ns.UI.MainWindow.GetDynamicResizeBounds()
                T.assertEqual(offW, 3984, "maxW uses spanned physical width when larger than UIParent")
                T.assertEqual(offH, 2544, "maxH uses spanned portrait height when larger than UIParent")
                _G.GetPhysicalScreenSize = nil
            end,
        },
        {
            name = "SyncEnterBinding respects rebound keys and MainWindow hides Esc proxy during combat",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerFull()
                ns.Store.Init()
                ns.UI.MainWindow.Init()
                ns.UI.MainWindow.Show()

                -- 1. MainWindow Esc proxy hides during combat even when AutoCollapseInCombat is disabled
                ns.Store.SetAutoCollapseInCombat(false)
                local escProxy = _G["SquawkerMainEscProxy"]
                T.assertNotNil(escProxy, "Esc proxy exists")
                T.assertTrue(escProxy:IsShown(), "Esc proxy shown out of combat while expanded")

                ns.UI.MainWindow.OnCombatStarted()
                T.assertFalse(ns.UI.MainWindow.IsCollapsed(), "window stays expanded when AutoCollapseInCombat is off")
                T.assertFalse(escProxy:IsShown(), "Esc proxy hidden during combat so Escape clears target natively")

                ns.UI.MainWindow.OnCombatEnded()
                T.assertTrue(escProxy:IsShown(), "Esc proxy restored when combat ends")

                -- 2. SyncEnterBinding does not force-override '/' when rebound to a combat action
                local overrides = {}
                _G.ClearOverrideBindings = function() overrides = {} end
                _G.SetOverrideBindingClick = function(_, _, key, btnName)
                    overrides[key] = btnName
                end
                _G.GetBindingKey = function(action)
                    if action == "OPENCHAT" then return "ENTER" end
                    if action == "OPENCHATSLASH" then return nil end
                    if action == "REPLYMESSAGE" then return "R" end
                    return nil
                end
                _G.GetBindingAction = function(key)
                    if key == "/" then return "ACTIONBUTTON7" end
                    return ""
                end

                ns.Store.SetChatCaptureEnter(true)
                ns.UI.ChatWindow.SyncEnterBinding()
                T.assertEqual(overrides["ENTER"], "SquawkerChatEnterFocusBtn", "binds OPENCHAT key")
                T.assertEqual(overrides["R"], "SquawkerChatReplyFocusBtn", "binds REPLYMESSAGE key")
                T.assertNil(overrides["/"], "does not override '/' when bound to a combat action")

                -- 3. When OPENCHATSLASH is explicitly bound to ';', '/' is not also force-bound
                _G.GetBindingKey = function(action)
                    if action == "OPENCHAT" then return "ENTER" end
                    if action == "OPENCHATSLASH" then return ";" end
                    return nil
                end
                _G.GetBindingAction = function() return "" end
                ns.UI.ChatWindow.SyncEnterBinding()
                T.assertEqual(overrides[";"], "SquawkerChatSlashFocusBtn", "binds custom OPENCHATSLASH key")
                T.assertNil(overrides["/"], "does not force-bind '/' when OPENCHATSLASH has an explicit binding")

                _G.ClearOverrideBindings = nil
                _G.SetOverrideBindingClick = nil
                _G.GetBindingKey = nil
                _G.GetBindingAction = nil
            end,
        },
    })
end
