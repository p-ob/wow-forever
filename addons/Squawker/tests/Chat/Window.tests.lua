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
    })
end
