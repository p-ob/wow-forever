---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Settings/Store", {
        {
            name = "Window, chat, profile, and minimap geometry/state persist accurately",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                ns.Store.Init()

                ns.Store.SaveWindowPosition("TOPLEFT", "TOPLEFT", 12.6, -44.2)
                ns.Store.SaveWindowSize(500.4, 380.7)
                ns.Store.SetWindowShown(true)
                ns.Store.SetWindowCollapsed(true)
                local wcfg = ns.Store.GetWindowConfig()
                T.assertEqual(wcfg.point, "TOPLEFT", "window point")
                T.assertEqual(wcfg.x, 13, "window x rounded")
                T.assertEqual(wcfg.y, -44, "window y rounded")
                T.assertEqual(wcfg.width, 500, "window width rounded")
                T.assertEqual(wcfg.height, 381, "window height rounded")
                T.assertTrue(wcfg.shown, "window shown")
                T.assertTrue(wcfg.collapsed, "window collapsed")

                ns.Store.SaveChatWindowPosition("BOTTOMLEFT", "BOTTOMLEFT", 20, 30)
                ns.Store.SaveChatWindowSize(640, 420)
                ns.Store.SetChatWindowShown(true)
                ns.Store.SetChatWindowCollapsed(false)
                ns.Store.SetChatCaptureEnter(false)
                local ccfg = ns.Store.GetChatWindowConfig()
                T.assertEqual(ccfg.point, "BOTTOMLEFT", "chat point")
                T.assertEqual(ccfg.width, 640, "chat width")
                T.assertFalse(ns.Store.GetChatCaptureEnter(), "captureEnter disabled")

                T.assertEqual(ns.Store.GetMainActiveTab(), "chat", "default main tab is chat")
                ns.Store.SetMainActiveTab("analytics")
                T.assertEqual(ns.Store.GetMainActiveTab(), "analytics", "analytics tab persisted")
                ns.Store.SetMainActiveTab("settings")
                T.assertEqual(ns.Store.GetMainActiveTab(), "analytics", "settings tab not persisted as default")

                T.assertNil(ns.Store.GetProfileWindowPosition(), "profile pos nil initially")
                ns.Store.SaveProfileWindowPosition("CENTER", "CENTER", 10, -20)
                local ppos = ns.Store.GetProfileWindowPosition()
                T.assertTrue(ppos ~= nil and ppos.x == 10 and ppos.y == -20, "profile position saved")

                ns.Store.SetMinimapAngle(135)
                ns.Store.SetMinimapHidden(true)
                local mcfg = ns.Store.GetMinimapConfig()
                T.assertEqual(mcfg.angle, 135, "minimap angle saved")
                T.assertTrue(mcfg.hidden, "minimap hidden saved")
            end,
        },
        {
            name = "Settings getters/setters clamp font size and opacity, and retention pruning enforces caps",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                ns.Store.Init()

                -- Font size clamping (10..18)
                T.assertEqual(ns.Store.GetChatFontSize(), 13, "default font size 13")
                ns.Store.SetChatFontSize(6)
                T.assertEqual(ns.Store.GetChatFontSize(), 10, "font size clamped to min 10")
                ns.Store.SetChatFontSize(28)
                T.assertEqual(ns.Store.GetChatFontSize(), 18, "font size clamped to max 18")
                ns.Store.SetChatFontSize(15)
                T.assertEqual(ns.Store.GetChatFontSize(), 15, "font size stored accurately")

                -- Opacity clamping (0.65..1.0)
                ns.Store.SetWindowOpacity(0.2)
                T.assertEqual(ns.Store.GetWindowOpacity(), 0.65, "opacity clamped to min 0.65")
                ns.Store.SetWindowOpacity(1.5)
                T.assertEqual(ns.Store.GetWindowOpacity(), 1.0, "opacity clamped to max 1.0")
                ns.Store.SetWindowOpacity(0.85)
                T.assertEqual(ns.Store.GetWindowOpacity(), 0.85, "opacity stored accurately")

                -- Channel mute/hide toggles
                T.assertTrue(ns.Store.ToggleChannelMuted("Trade"), "analytics mute on")
                T.assertEqual(ns.Store.GetMutedChannelCount(), 1, "muted count is 1")
                T.assertFalse(ns.Store.ToggleChannelMuted("Trade"), "analytics mute off")
                T.assertEqual(ns.Store.GetMutedChannelCount(), 0, "muted count is 0")

                T.assertTrue(ns.Store.ToggleChatChannelHidden("General"), "chat channel hidden")
                T.assertTrue(ns.Store.IsChatChannelHidden("General"), "IsChatChannelHidden true")
                T.assertFalse(ns.Store.ToggleChatChannelHidden("General"), "chat channel unhidden")

                -- Collapsible chat sidebar sections
                T.assertFalse(ns.Store.IsChatSectionCollapsed("trade"), "section expanded by default")
                T.assertTrue(ns.Store.ToggleChatSectionCollapsed("trade"), "section collapsed via toggle")
                T.assertTrue(ns.Store.IsChatSectionCollapsed("trade"), "IsChatSectionCollapsed true")
                ns.Store.SetChatSectionCollapsed("trade", false)
                T.assertFalse(ns.Store.IsChatSectionCollapsed("trade"), "SetChatSectionCollapsed(false) clears state")

                -- Alert sound & Hide Blizzard Chat settings
                T.assertEqual(ns.Store.GetChatAlertSound(), "tell", "alert sound defaults to tell")
                T.assertTrue(ns.Store.GetChatWhisperSound(), "whisper sound helper true when alert sound is enabled")
                ns.Store.SetChatAlertSound("bnet")
                T.assertEqual(ns.Store.GetChatAlertSound(), "bnet", "alert sound updated to bnet")
                ns.Store.SetChatAlertSound("none")
                T.assertEqual(ns.Store.GetChatAlertSound(), "none", "alert sound disabled")
                T.assertFalse(ns.Store.GetChatWhisperSound(), "whisper sound helper false when alert sound is none")
                ns.Store.SetChatWhisperSound(true)
                T.assertEqual(ns.Store.GetChatAlertSound(), "tell", "SetChatWhisperSound(true) restores default sound")
                T.assertTrue(ns.Store.GetChatWhisperSound(), "whisper sound enabled")
                T.assertFalse(ns.Store.GetHideBlizzardChat(), "hide blizzard chat off by default")
                ns.Store.SetHideBlizzardChat(true)
                T.assertTrue(ns.Store.GetHideBlizzardChat(), "hide blizzard chat enabled")
                T.assertFalse(ns.Store.GetWindowLocked(), "window lock off by default")
                ns.Store.SetWindowLocked(true)
                T.assertTrue(ns.Store.GetWindowLocked(), "window lock enabled")
                ns.Store.SetWindowLocked(false)
                T.assertFalse(ns.Store.GetWindowLocked(), "window lock disabled")

                -- Retention cap pruning & DM eviction protection
                ns.Store.RecordMessage("secret dm", "Chatter-Camelot", "Whisper", "Whisper", "Player-1001-0000CHAT", 599)
                for i = 1, 25 do
                    Mock.SetState({ now = Mock.GetState().now + 1 })
                    ns.Store.RecordMessage("msg " .. i, "Chatter-Camelot", "General", "General - Durotar", "Player-1001-0000CHAT", 600 + i)
                end
                local totalBefore, _, _, playerCount = ns.Store.GetStorageSummary()
                T.assertEqual(totalBefore, 26, "26 messages recorded")
                T.assertEqual(playerCount, 1, "1 player stored")

                ns.Store.SetRetentionLimits(20, 1000)
                local totalAfter, maxPer, maxTotal = ns.Store.GetStorageSummary()
                T.assertEqual(maxPer, 20, "per-player cap updated")
                T.assertEqual(maxTotal, 1000, "global cap updated")
                T.assertEqual(totalAfter, 20, "excess public messages pruned to new cap")

                -- Verify the older Whisper survived per-player eviction ahead of public General spam
                local dmConv = ns.Store.GetDMConversation("Chatter-Camelot")
                T.assertEqual(#dmConv, 1, "whisper preserved during public-chat pruning")
                T.assertEqual(dmConv[1].m, "secret dm", "whisper content intact")
            end,
        },
        {
            name = "DismissDM hides DM per character without deleting history and restores on new whisper or UndismissDM",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                ns.Store.Init()

                Mock.SetGuidInfo("Player-1001-0000DDDD", "Mage", "MAGE", "Troll", "Troll", 2, "Frostbolt", "Camelot")
                ns.Store.RecordMessage("want water?", "Frostbolt-Camelot", "Whisper", "Whisper", "Player-1001-0000DDDD", 501)
                ns.Store.IncrementUnread("dm:Frostbolt-Camelot")

                T.assertEqual(#ns.Store.GetDMThreads(), 1, "DM visible before dismiss")
                T.assertEqual(ns.Store.GetUnread("dm:Frostbolt-Camelot"), 1, "unread counted before dismiss")

                -- Dismissing hides from sidebar & clears unread, while keeping saved conversation history
                ns.Store.DismissDM("Frostbolt-Camelot")
                T.assertEqual(#ns.Store.GetDMThreads(), 0, "DM hidden after dismiss")
                T.assertEqual(ns.Store.GetUnread("dm:Frostbolt-Camelot"), 0, "unread cleared on dismiss")
                T.assertEqual(#ns.Store.GetDMConversation("Frostbolt-Camelot"), 1, "history preserved after dismiss")

                -- Reopening via UndismissDM brings it right back
                ns.Store.UndismissDM("Frostbolt-Camelot")
                T.assertEqual(#ns.Store.GetDMThreads(), 1, "DM restored after UndismissDM")

                -- Dismiss again, then receive a new whisper -> automatically reappears
                ns.Store.DismissDM("Frostbolt-Camelot")
                T.assertEqual(#ns.Store.GetDMThreads(), 0, "DM hidden again")
                ns.Store.RecordMessage("still need water?", "Frostbolt-Camelot", "Whisper", "Whisper", "Player-1001-0000DDDD", 502)
                T.assertEqual(#ns.Store.GetDMThreads(), 1, "DM auto-restored on new whisper")
                T.assertEqual(#ns.Store.GetDMConversation("Frostbolt-Camelot"), 2, "both messages present")

                -- Dismiss is scoped per character (alt's own whisper with Frostbolt stays visible)
                ns.Store.DismissDM("Frostbolt-Camelot")
                Mock.SetState({
                    playerName = "Altchar",
                    playerFullName = "Altchar",
                    playerGuid = "Player-1001-0000ALT2",
                })
                local altNS = Mock.LoadTavernKeeperCore()
                altNS.Store.Init()
                altNS.Store.RecordMessage("hey alt", "Frostbolt-Camelot", "Whisper", "Whisper", "Player-1001-0000DDDD", 503)
                T.assertEqual(#altNS.Store.GetDMThreads(), 1, "alt DM unaffected by main character dismissal")
            end,
        },
        {
            name = "Pinned DMs stay at the top regardless of recency, sorted by recency among pins, per character",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                ns.Store.Init()

                Mock.SetGuidInfo("Player-1001-0000BRIG", "Warrior", "WARRIOR", "Dwarf", "Dwarf", 2, "Brigadier Brownbottom", "Camelot")
                Mock.SetGuidInfo("Player-1001-0000MOOV", "Shaman", "SHAMAN", "Tauren", "Tauren", 2, "Moo Voltage", "Camelot")
                Mock.SetGuidInfo("Player-1001-0000ZED1", "Rogue", "ROGUE", "Human", "Human", 2, "Zed", "Camelot")
                local baseNow = Mock.GetState().now
                local function whisperAt(offset, text, sender, guid, lineID)
                    Mock.SetState({ now = baseNow + offset })
                    ns.Store.RecordMessage(text, sender, "Whisper", "Whisper", guid, lineID)
                end
                whisperAt(1, "hello", "Brigadier Brownbottom-Camelot", "Player-1001-0000BRIG", 601)
                whisperAt(2, "hi", "Zed-Camelot", "Player-1001-0000ZED1", 602)
                whisperAt(3, "moo", "Moo Voltage-Camelot", "Player-1001-0000MOOV", 603)

                local dms = ns.Store.GetDMThreads()
                T.assertEqual(dms[1].name, "Moo Voltage", "most recent first before pinning")
                T.assertEqual(dms[1].isPinned, false, "not pinned by default")

                ns.Store.SetDMPinned("Brigadier Brownbottom-Camelot", true)
                T.assertEqual(ns.Store.IsDMPinned("Brigadier Brownbottom-Camelot"), true, "pin recorded")
                dms = ns.Store.GetDMThreads()
                T.assertEqual(dms[1].name, "Brigadier Brownbottom", "pinned DM on top despite older message")
                T.assertEqual(dms[1].isPinned, true, "summary flagged as pinned")
                T.assertEqual(dms[2].name, "Moo Voltage", "unpinned still sorted by recency")
                T.assertEqual(dms[3].name, "Zed", "oldest unpinned last")

                -- Second pin: pins sort among themselves by most recent message
                ns.Store.ToggleDMPinned("Moo Voltage-Camelot")
                dms = ns.Store.GetDMThreads()
                T.assertEqual(dms[1].name, "Moo Voltage", "more recent pin first")
                T.assertEqual(dms[2].name, "Brigadier Brownbottom", "older pin second")

                -- New whisper from an older pin bumps it to the top of the pinned group
                whisperAt(4, "hello again", "Brigadier Brownbottom-Camelot", "Player-1001-0000BRIG", 650)
                dms = ns.Store.GetDMThreads()
                T.assertEqual(dms[1].name, "Brigadier Brownbottom", "pin re-sorted by recency")
                T.assertEqual(dms[2].name, "Moo Voltage", "other pin second")

                -- New whisper from an unpinned partner doesn't jump above pins
                whisperAt(5, "yo", "Zed-Camelot", "Player-1001-0000ZED1", 700)
                dms = ns.Store.GetDMThreads()
                T.assertEqual(dms[3].name, "Zed", "unpinned stays below pins")

                -- Unpin via toggle
                T.assertEqual(ns.Store.ToggleDMPinned("Brigadier Brownbottom-Camelot"), false, "toggle returns new state")
                dms = ns.Store.GetDMThreads()
                T.assertEqual(dms[1].name, "Moo Voltage", "remaining pin on top")
                T.assertEqual(dms[2].name, "Zed", "most recent unpinned next")

                -- Closing a pinned DM also unpins it
                ns.Store.DismissDM("Moo Voltage-Camelot")
                T.assertEqual(ns.Store.IsDMPinned("Moo Voltage-Camelot"), false, "dismiss clears pin")

                -- Pins are per character
                ns.Store.SetDMPinned("Zed-Camelot", true)
                Mock.SetState({
                    playerName = "Altchar",
                    playerFullName = "Altchar",
                    playerGuid = "Player-1001-0000ALT3",
                })
                local altNS = Mock.LoadTavernKeeperCore()
                altNS.Store.Init()
                T.assertEqual(altNS.Store.IsDMPinned("Zed-Camelot"), false, "alt does not inherit main's pins")
            end,
        },
        {
            name = "NPC chat capture, mention highlighting, and keyword watchlist settings persist cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                ns.Store.Init()

                T.assertFalse(ns.Store.GetCaptureNpcChat(), "NPC chat defaults off")
                ns.Store.SetCaptureNpcChat(true)
                T.assertTrue(ns.Store.GetCaptureNpcChat(), "NPC chat persists on")

                T.assertTrue(ns.Store.GetHighlightMentions(), "mentions default on")
                T.assertTrue(ns.Store.GetKeywordAlertSound(), "keyword sound defaults on")
                ns.Store.SetKeywordAlerts("BWL, tank, port")
                T.assertEqual(ns.Store.GetKeywordAlertsText(), "BWL, tank, port", "keywords formatted as CSV")

                local kws, selfName = ns.Store.GetActiveAlertKeywords()
                T.assertEqual(#kws, 3, "3 active keywords")
                T.assertTrue(type(selfName) == "string" and selfName ~= "", "includes self first name when mentions enabled")

                ns.Store.SetHighlightMentions(false)
                local _, selfOff = ns.Store.GetActiveAlertKeywords()
                T.assertNil(selfOff, "self name omitted when mentions disabled")
            end,
        },
        {
            name = "Public chat filter keywords, display mode, and channel scope persist cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                ns.Store.Init()

                T.assertEqual(ns.Store.GetFilterMode(), "collapse", "default mode is collapse")
                ns.Store.SetFilterMode("dim")
                T.assertEqual(ns.Store.GetFilterMode(), "dim", "dim mode persists")
                ns.Store.SetFilterMode("hide")
                T.assertEqual(ns.Store.GetFilterMode(), "hide", "hide mode persists")
                ns.Store.SetFilterMode("bogus")
                T.assertEqual(ns.Store.GetFilterMode(), "collapse", "invalid mode falls back to collapse")

                ns.Store.SetFilterKeywords("boost, gdkp")
                T.assertEqual(ns.Store.GetFilterKeywordsText(), "boost, gdkp", "filter keywords stored")
                T.assertTrue(ns.Store.AddFilterKeyword("wts carry"), "AddFilterKeyword appends new phrase")
                T.assertFalse(ns.Store.AddFilterKeyword("BOOST"), "AddFilterKeyword deduplicates case-insensitively")
                T.assertEqual(ns.Store.GetFilterKeywordsText(), "boost, gdkp, wts carry", "updated filter list")

                -- Public vs private channel scope
                T.assertTrue(ns.Store.IsFilterablePublicChannel("Trade"), "Trade is filterable")
                T.assertTrue(ns.Store.IsFilterablePublicChannel("Trade (Services)"), "Trade (Services) is filterable")
                T.assertTrue(ns.Store.IsFilterablePublicChannel("LFG"), "LFG is filterable")
                T.assertTrue(ns.Store.IsFilterablePublicChannel("General"), "General is filterable")
                T.assertFalse(ns.Store.IsFilterablePublicChannel("Whisper"), "Whisper never filtered")
                T.assertFalse(ns.Store.IsFilterablePublicChannel("Party"), "Party never filtered")
                T.assertFalse(ns.Store.IsFilterablePublicChannel("Raid"), "Raid never filtered")
                T.assertFalse(ns.Store.IsFilterablePublicChannel("Guild"), "Guild never filtered")
                T.assertFalse(ns.Store.IsFilterablePublicChannel("Officer"), "Officer never filtered")
            end,
        },
        {
            name = "UI interaction sounds setting defaults on and persists across reloads",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                ns.Store.Init()

                T.assertTrue(ns.Store.GetUISoundsEnabled(), "UI sounds enabled by default")
                ns.Store.SetUISoundsEnabled(false)
                T.assertFalse(ns.Store.GetUISoundsEnabled(), "UI sounds persists off")

                -- Reloading keeps the saved false value
                local ns2 = Mock.LoadTavernKeeperCore()
                ns2.Store.Init()
                T.assertFalse(ns2.Store.GetUISoundsEnabled(), "false persists across reload")

                -- Re-enabling persists true
                ns2.Store.SetUISoundsEnabled(true)
                T.assertTrue(ns2.Store.GetUISoundsEnabled(), "UI sounds persists on")
            end,
        },
        {
            name = "Idle opacity, combat auto-collapse, and collapsed sidebar settings default safely and persist across reloads",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                ns.Store.Init()

                T.assertNil(ns.Store.GetIdleOpacity(), "idle opacity defaults off (nil)")
                T.assertFalse(ns.Store.GetAutoCollapseInCombat(), "auto-collapse in combat defaults off")
                T.assertFalse(ns.Store.GetChatSidebarCollapsed(), "chat sidebar defaults expanded")

                -- Idle opacity clamps to [0.20, 0.90] and clears on 0/nil
                ns.Store.SetIdleOpacity(0.10)
                T.assertEqual(ns.Store.GetIdleOpacity(), 0.20, "idle opacity clamps lower bound to 0.20")
                ns.Store.SetIdleOpacity(0.95)
                T.assertEqual(ns.Store.GetIdleOpacity(), 0.90, "idle opacity clamps upper bound to 0.90")
                ns.Store.SetIdleOpacity(0.45)
                T.assertEqual(ns.Store.GetIdleOpacity(), 0.45, "idle opacity stores valid value")

                ns.Store.SetAutoCollapseInCombat(true)
                ns.Store.SetChatSidebarCollapsed(true)

                -- Reloading preserves all saved values
                local ns2 = Mock.LoadTavernKeeperCore()
                ns2.Store.Init()
                T.assertEqual(ns2.Store.GetIdleOpacity(), 0.45, "idle opacity persists across reload")
                T.assertTrue(ns2.Store.GetAutoCollapseInCombat(), "auto-collapse persists across reload")
                T.assertTrue(ns2.Store.GetChatSidebarCollapsed(), "sidebar collapsed persists across reload")

                -- Resetting idle opacity to 0 turns it back off
                ns2.Store.SetIdleOpacity(0)
                T.assertNil(ns2.Store.GetIdleOpacity(), "setting 0 disables idle opacity")
            end,
        },
        {
            name = "Chat font family, text outline/shadow, and Blizzard channel color sync persist with safe defaults",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                ns.Store.Init()

                T.assertEqual(ns.Store.GetChatFontFamily(), "default", "font family defaults to default")
                T.assertEqual(ns.Store.GetChatFontStyle(), "none", "font style defaults to none")
                T.assertFalse(ns.Store.GetSyncBlizzardChannelColors(), "Blizzard channel color sync defaults off")

                ns.Store.SetChatFontFamily("arialn")
                ns.Store.SetChatFontStyle("outline")
                ns.Store.SetSyncBlizzardChannelColors(true)

                local ns2 = Mock.LoadTavernKeeperCore()
                ns2.Store.Init()
                T.assertEqual(ns2.Store.GetChatFontFamily(), "arialn", "font family persists across reload")
                T.assertEqual(ns2.Store.GetChatFontStyle(), "outline", "font style persists across reload")
                T.assertTrue(ns2.Store.GetSyncBlizzardChannelColors(), "channel color sync persists across reload")

                -- Invalid font style falls back to none; blank font family falls back to default
                ns2.Store.SetChatFontStyle("bogus")
                T.assertEqual(ns2.Store.GetChatFontStyle(), "none", "invalid font style falls back to none")
                ns2.Store.SetChatFontFamily("")
                T.assertEqual(ns2.Store.GetChatFontFamily(), "default", "blank font family falls back to default")
            end,
        },
        {
            name = "ResetWindowLayout restores default geometry, unlocks window, and clears profile position without wiping history",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                ns.Store.Init()

                ns.Store.RecordMessage("keep me", "Alice-Camelot", "General", "General", "Player-1001-0001", 1)
                ns.Store.SaveChatWindowPosition("TOPLEFT", "TOPLEFT", 400, -250)
                ns.Store.SaveChatWindowSize(900, 620)
                ns.Store.SetChatWindowCollapsed(true)
                ns.Store.SetWindowLocked(true)
                ns.Store.SaveProfileWindowPosition("TOPLEFT", "TOPLEFT", 120, -80)
                ns.Store.SetMinimapAngle(45)

                ns.Store.ResetWindowLayout()

                local cw = ns.Store.GetChatWindowConfig()
                T.assertEqual(cw.point, "CENTER", "point reset to CENTER")
                T.assertEqual(cw.x, 0, "x reset to 0")
                T.assertEqual(cw.y, 0, "y reset to 0")
                T.assertEqual(cw.width, ns.Layout.CHAT_WIDTH, "width reset to default")
                T.assertEqual(cw.height, ns.Layout.CHAT_HEIGHT, "height reset to default")
                T.assertFalse(cw.collapsed, "collapsed reset to false")
                T.assertFalse(ns.Store.GetWindowLocked(), "window unlocked")
                T.assertNil(ns.Store.GetProfileWindowPosition(), "profile popup position cleared")
                T.assertEqual(ns.Store.GetMinimapConfig().angle, 220, "minimap angle reset to 220")
                T.assertEqual(#ns.Store.GetLeaderboard("all"), 1, "saved chat history preserved")
            end,
        },
        {
            name = "Welcome seen flag defaults false on fresh install, true on existing DB upgrade, and survives ResetAll",
            fn = function()
                -- Fresh install -> welcomeSeen = false
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                ns.Store.Init()
                T.assertFalse(ns.Store.HasSeenWelcome(), "fresh install has not seen welcome")

                ns.Store.SetWelcomeSeen(true)
                T.assertTrue(ns.Store.HasSeenWelcome(), "SetWelcomeSeen(true) updates flag")

                -- Persists across reload
                local ns2 = Mock.LoadTavernKeeperCore()
                ns2.Store.Init()
                T.assertTrue(ns2.Store.HasSeenWelcome(), "welcomeSeen persists across reload")

                -- ResetAll preserves welcomeSeen
                ns2.Store.ResetAll()
                T.assertTrue(ns2.Store.HasSeenWelcome(), "ResetAll keeps welcomeSeen true")

                -- Existing DB upgrading without welcomeSeen key defaults to true
                Mock.Reset()
                _G.TavernKeeperDB = {
                    version = 6,
                    config = {
                        chatWindow = { shown = false },
                    },
                    players = {},
                }
                local ns3 = Mock.LoadTavernKeeperCore()
                ns3.Store.Init()
                T.assertTrue(ns3.Store.HasSeenWelcome(), "existing DB without welcomeSeen upgrades to true")
            end,
        },
        {
            name = "Sidebar section and channel drag-and-drop ordering persists across reloads and resets cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                ns.Store.Init()

                T.assertFalse(ns.Store.HasCustomSidebarOrder(), "default sidebar order is not customized")
                local defOrder = ns.Store.GetChatSectionOrder()
                T.assertEqual(defOrder[1], "world", "default 1st section is world")
                T.assertEqual(defOrder[2], "trade", "default 2nd section is trade")
                T.assertEqual(defOrder[3], "dms", "default 3rd section is dms")
                T.assertEqual(defOrder[4], "past_parties", "default 4th section is past_parties")

                -- Move DMs to top
                local moved = ns.Store.MoveChatSection("dms", 1)
                T.assertEqual(moved[1], "dms", "dms moved to index 1")
                T.assertEqual(moved[2], "world", "world shifted to index 2")
                T.assertTrue(ns.Store.HasCustomSidebarOrder(), "custom section order detected")

                -- Reorder visible channels while an unseen channel ("Officer") occupies slot 2 -> Officer keeps slot 2
                ns.Store.ReorderChatChannel("General", "world", { "Guild", "Officer", "General", "LFG" })
                ns.Store.ReorderChatChannel("LFG", "world", { "Guild", "LFG", "General" })
                local preservedOrder = ns.Store.GetChatChannelOrder("world")
                T.assertEqual(preservedOrder[1], "Guild", "Guild stays at slot 1")
                T.assertEqual(preservedOrder[2], "Officer", "unseen Officer retains its saved slot 2")
                T.assertEqual(preservedOrder[3], "LFG", "LFG placed at slot 3")
                T.assertEqual(preservedOrder[4], "General", "General placed at slot 4")

                -- Reorder channels within world and move Trade into world
                ns.Store.ReorderChatChannel("LFG", "world", { "LFG", "Guild", "General" })
                ns.Store.ReorderChatChannel("Trade", "world", { "Trade", "LFG", "Guild", "General" })
                T.assertEqual(ns.Store.GetChatChannelSection("Trade", "trade"), "world", "Trade moved into world section")
                local worldOrder = ns.Store.GetChatChannelOrder("world")
                T.assertEqual(worldOrder[1], "Trade", "Trade placed first in world")
                T.assertEqual(worldOrder[2], "Officer", "unseen Officer stays at slot 2")
                T.assertEqual(worldOrder[3], "LFG", "LFG placed third in world")

                -- Persists across reload
                local ns2 = Mock.LoadTavernKeeperCore()
                ns2.Store.Init()
                T.assertEqual(ns2.Store.GetChatSectionOrder()[1], "dms", "section order persists across reload")
                T.assertEqual(ns2.Store.GetChatChannelSection("Trade", "trade"), "world", "channel section override persists")
                T.assertEqual(ns2.Store.GetChatChannelOrder("world")[1], "Trade", "channel order persists across reload")

                -- Reset restores defaults
                ns2.Store.ResetChatSidebarOrder()
                T.assertFalse(ns2.Store.HasCustomSidebarOrder(), "reset clears custom flag")
                T.assertEqual(ns2.Store.GetChatSectionOrder()[1], "world", "section order reset to world first")
                T.assertEqual(ns2.Store.GetChatChannelSection("Trade", "trade"), "trade", "Trade returns to default trade section")
            end,
        },
    })
end
