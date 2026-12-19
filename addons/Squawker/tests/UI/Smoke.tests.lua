---@diagnostic disable: undefined-global, undefined-field, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("UI/Smoke", {
        {
            name = "Full Squawker.toc loads cleanly, initializes all views, processes live events, and renders every tab without error",
            fn = function()
                Mock.Reset()
                local ns, loadedFiles = Mock.LoadSquawkerFull()
                T.assertTrue(#loadedFiles >= 35, "loaded all Lua files from Squawker.toc")
                T.assertNotNil(ns.Store, "Store loaded")
                T.assertNotNil(ns.UI and ns.UI.MainWindow, "MainWindow loaded")
                T.assertNotNil(ns.UI and ns.UI.ChatWindow, "ChatWindow loaded")
                T.assertNotNil(ns.UI and ns.UI.AnalyticsView, "AnalyticsView loaded")
                T.assertNotNil(ns.UI and ns.UI.SocialView, "SocialView loaded")
                T.assertNotNil(ns.UI and ns.UI.SettingsView, "SettingsView loaded")
                T.assertNotNil(ns.UI and ns.UI.MinimapButton, "MinimapButton loaded")

                -- Boot lifecycle
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                Mock.FireEvent("PLAYER_ENTERING_WORLD", true, false)
                Mock.FlushTimers()

                -- Seed realistic live traffic (public, DM, guild, system, combat, party, loot, and a secret payload)
                Mock.SetGuidInfo("Player-1001-0000BBBB", "Hunter", "HUNTER", "Orc", "Orc", 2, "Borin Ironbrook", "Camelot")
                Mock.SetGuidInfo("Player-1001-0000CCCC", "Mage", "MAGE", "Human", "Human", 3, "Elara Vance", "Camelot")
                Mock.Stub("IsInGuild", function() return true end)
                Mock.Stub("GetGuildInfo", function() return "Knights of Camelot" end)

                Mock.FireEvent("CHAT_MSG_CHANNEL", "LFM UBRS need tank https://example.com", "Borin Ironbrook-Camelot", "", "5. LookingForGroup 52", "", "", 0, 5, "LookingForGroup 52", 0, 1001, "Player-1001-0000BBBB")
                Mock.FireEvent("CHAT_MSG_CHANNEL", Mock.SECRET, "Borin Ironbrook-Camelot", "", "1. General", "", "", 0, 1, "General", 0, 1002, "Player-1001-0000BBBB")
                Mock.FireEvent("CHAT_MSG_WHISPER", "got room for a mage?", "Elara Vance-Camelot", "", "", "", "", 0, 0, "", 0, 1003, "Player-1001-0000CCCC")
                Mock.FireEvent("CHAT_MSG_GUILD", "raid invites in 10m", "Borin Ironbrook-Camelot", "", "", "", "", 0, 0, "", 0, 1004, "Player-1001-0000BBBB")
                Mock.FireEvent("GUILD_MOTD", "Raid tonight at 8pm!")
                Mock.FireEvent("CHAT_MSG_SKILL", "Your skill in Herbalism has increased to 75.", "", "", "", "", "", 0, 0, "", 0, 1005, "")
                Mock.FireEvent("CHAT_MSG_COMBAT_XP_GAIN", "Defias Pillager dies, you gain 250 experience.", "", "", "", "", "", 0, 0, "", 0, 1006, "")

                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                Mock.SetUnit("party1", { name = "Borin", class = "HUNTER", guid = "Player-1001-0000BBBB" })
                Mock.FireEvent("GROUP_JOINED", 1, "Party-SMOKE-1")
                Mock.FireEvent("CHAT_MSG_PARTY", "omw to entrance", "Borin Ironbrook-Camelot", "", "", "", "", 0, 0, "", 0, 1007, "Player-1001-0000BBBB")
                Mock.FireEvent("READY_CHECK", "Aria")
                Mock.FireEvent("READY_CHECK_CONFIRM", "party1", true)
                Mock.FireEvent("CHAT_MSG_LOOT", "You won: |cff0070dd|Hitem:5194::::::::20:::::::|h[Taskmaster Axe]|h|r")
                Mock.FlushTimers()

                local activeParty = ns.Store.GetActiveParty()
                T.assertNotNil(activeParty, "active party created from GROUP_JOINED")
                T.assertNil(ns.Store.GetChannelId("General"), "Mock.SECRET channel message dropped safely")

                -- Show main window and exercise every primary tab
                ns.UI.MainWindow.Show()
                T.assertTrue(ns.UI.MainWindow.IsShown(), "MainWindow is shown")
                local tabs = { "chat", "social", "analytics", "chat" }
                for i = 1, #tabs do
                    ns.UI.MainWindow.SetTab(tabs[i])
                    T.assertEqual(ns.UI.MainWindow.GetActiveTab(), tabs[i], "switched to tab " .. tabs[i])
                    if tabs[i] == "social" and ns.UI.SocialView and ns.UI.SocialView.SetSubTab then
                        local subTabs = { "friends", "guild", "requests", "ignore", "friends" }
                        for j = 1, #subTabs do
                            ns.UI.SocialView.SetSubTab(subTabs[j])
                            T.assertEqual(ns.UI.SocialView.GetSubTab(), subTabs[j], "switched to social sub-tab " .. subTabs[j])
                            if subTabs[j] == "guild" and ns.UI.GuildView and ns.UI.GuildView.SetGuildTab then
                                local guildTabs = { "roster", "chat", "bank", "info", "roster" }
                                for k = 1, #guildTabs do
                                    ns.UI.GuildView.SetGuildTab(guildTabs[k])
                                    T.assertEqual(ns.UI.GuildView.GetGuildTab(), guildTabs[k], "switched to guild sub-tab " .. guildTabs[k])
                                    ns.UI.SocialView.Refresh()
                                end
                            end
                        end
                    end
                    ns.UI.MainWindow.Refresh({ fullChat = true })
                    Mock.FlushTimers()
                end
                ns.UI.MainWindow.ToggleCollapse()
                T.assertTrue(ns.UI.MainWindow.IsCollapsed(), "MainWindow collapses cleanly")
                ns.UI.MainWindow.ToggleCollapse()
                T.assertFalse(ns.UI.MainWindow.IsCollapsed(), "MainWindow expands cleanly")

                -- Exercise Lock Window toggle across collapse/expand
                ns.Store.SetWindowLocked(true)
                ns.UI.MainWindow.ApplyLockState()
                local mainFrame = ns.UI.MainWindow.GetFrame()
                T.assertFalse(mainFrame:IsMovable(), "MainWindow is not movable when locked")
                T.assertFalse(mainFrame:IsResizable(), "MainWindow is not resizable when locked")
                ns.UI.MainWindow.ToggleCollapse()
                ns.UI.MainWindow.ToggleCollapse()
                T.assertFalse(mainFrame:IsResizable(), "MainWindow remains locked after expand")
                ns.Store.SetWindowLocked(false)
                ns.UI.MainWindow.ApplyLockState()
                T.assertTrue(mainFrame:IsMovable(), "MainWindow movable restored when unlocked")
                T.assertTrue(mainFrame:IsResizable(), "MainWindow resizable restored when unlocked")

                -- Exercise Chat threads + Party hub sub-tabs (chat, roster, loot, stats, awards)
                ns.UI.ChatWindow.OpenDM("Elara Vance-Camelot")
                local partyTabs = { "chat", "roster", "loot", "stats", "awards" }
                for i = 1, #partyTabs do
                    ns.UI.ChatWindow.OpenParty(activeParty.id, partyTabs[i])
                    Mock.FlushTimers()
                end

                -- Exercise DetailDrawer, CopyDialog, and MinimapButton
                if ns.UI.DetailDrawer and ns.UI.DetailDrawer.Show then
                    ns.UI.DetailDrawer.Show("Borin Ironbrook-Camelot")
                    ns.UI.DetailDrawer.Hide()
                end
                if ns.UI.CopyDialog and ns.UI.CopyDialog.Show then
                    ns.UI.CopyDialog.Show("https://example.com")
                    ns.UI.CopyDialog.Hide()
                end
                if ns.UI.WhatsNewView and ns.UI.WhatsNewView.Show then
                    ns.UI.WhatsNewView.Show()
                    T.assertTrue(ns.UI.WhatsNewView.IsShown(), "WhatsNewView opens cleanly")
                    ns.UI.WhatsNewView.Hide()
                end
                ns.UI.MinimapButton.UpdateUnreadBadge()
                ns.UI.MinimapButton.Toggle()
                ns.UI.MinimapButton.Toggle()

                -- Exercise slash commands end-to-end
                local runSlash = SlashCmdList["SQUAWKER"]
                T.assertNotNil(runSlash, "/squawk slash command registered")
                runSlash("")
                runSlash("settings")
                runSlash("help")
                Mock.FlushTimers()
            end,
        },
        {
            name = "Idle auto-fade opacity and combat auto-collapse work cleanly without corrupting persisted state",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                Mock.FireEvent("PLAYER_LOGIN")

                local mw = ns.UI.MainWindow
                mw.Show("chat")
                local mainFrame = mw.GetFrame()
                T.assertNotNil(mainFrame, "MainWindow frame exists")

                -- 1. Idle opacity Off: no OnUpdate fade loop, stays at WindowOpacity
                ns.Store.SetWindowOpacity(0.90)
                ns.Store.SetIdleOpacity(nil)
                mw.ApplyOpacity()
                T.assertEqual(mainFrame:GetAlpha(), 0.90, "active opacity applied when idle fade is off")
                T.assertNil(mainFrame:GetScript("OnUpdate"), "no OnUpdate script when idle fade is off")

                -- 2. Idle opacity On (40%): fades when unhovered/unfocused, restores on hover or compose focus
                local hovered = false
                mainFrame.IsMouseOver = function() return hovered end
                ns.Store.SetIdleOpacity(0.40)
                mw.ApplyOpacity()
                T.assertNotNil(mainFrame:GetScript("OnUpdate"), "OnUpdate attached when idle fade is enabled")
                T.assertEqual(mainFrame:GetAlpha(), 0.40, "fades to idle opacity when unhovered and unfocused")

                -- Hover restores active opacity immediately on the first OnUpdate tick (no 80ms throttle or slow fade-in)
                hovered = true
                local onUpdate = mainFrame:GetScript("OnUpdate")
                onUpdate(mainFrame, 0.016)
                T.assertEqual(mainFrame:GetAlpha(), 0.90, "restores active opacity immediately on hover")

                hovered = false
                mw.UpdateFade(0, true)
                T.assertEqual(mainFrame:GetAlpha(), 0.40, "returns to idle opacity when mouse leaves")

                -- Focusing compose input restores full active opacity immediately even while unhovered
                local composeInput = ns._ChatUI.ui.composeInput
                composeInput:SetFocus()
                onUpdate(mainFrame, 0.016)
                T.assertEqual(mainFrame:GetAlpha(), 0.90, "restores active opacity immediately when compose input is focused")
                composeInput:ClearFocus()

                -- Simulating Alt+Z (OnHide then OnShow without MainWindow.Show) reattaches the fade updater
                local onHide = mainFrame:GetScript("OnHide")
                local onShow = mainFrame:GetScript("OnShow")
                onHide(mainFrame)
                T.assertNil(mainFrame:GetScript("OnUpdate"), "OnUpdate detached on hide")
                onShow(mainFrame)
                T.assertNotNil(mainFrame:GetScript("OnUpdate"), "OnUpdate reattached on show")

                -- Turning idle opacity back off removes OnUpdate and restores active opacity
                ns.Store.SetIdleOpacity(nil)
                mw.ApplyOpacity()
                T.assertNil(mainFrame:GetScript("OnUpdate"), "OnUpdate removed when idle fade disabled")
                T.assertEqual(mainFrame:GetAlpha(), 0.90, "active opacity restored when idle fade disabled")

                -- 3. Auto-collapse in combat
                T.assertFalse(mw.IsCollapsed(), "starts expanded")
                Mock.FireEvent("PLAYER_REGEN_DISABLED")
                T.assertFalse(mw.IsCollapsed(), "stays expanded when auto-collapse is disabled")

                ns.Store.SetAutoCollapseInCombat(true)
                Mock.FireEvent("PLAYER_REGEN_DISABLED")
                T.assertTrue(mw.IsCollapsed(), "auto-collapses on entering combat")
                T.assertFalse(ns.Store.GetChatWindowConfig().collapsed, "combat auto-collapse does not overwrite persisted collapsed preference")

                Mock.FireEvent("PLAYER_REGEN_ENABLED")
                T.assertFalse(mw.IsCollapsed(), "restores expanded state on leaving combat")

                -- Already manually collapsed before combat is not auto-expanded when leaving combat
                mw.SetCollapsed(true)
                T.assertTrue(mw.IsCollapsed(), "manually collapsed before combat")
                Mock.FireEvent("PLAYER_REGEN_DISABLED")
                Mock.FireEvent("PLAYER_REGEN_ENABLED")
                T.assertTrue(mw.IsCollapsed(), "remains collapsed if it was already collapsed before combat")
            end,
        },
        {
            name = "Collapsible chat sidebar hides sidebar, expands conversation pane, persists state, and shows other-thread unread badge",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                Mock.FireEvent("PLAYER_LOGIN")

                local mw = ns.UI.MainWindow
                local cw = ns.UI.ChatWindow
                local ui = ns._ChatUI.ui
                mw.Show("chat")

                T.assertFalse(cw.IsSidebarCollapsed(), "sidebar starts expanded")
                T.assertTrue(ui.sidebarWrap:IsShown(), "sidebar frame is shown")
                T.assertEqual(ui.sidebarToggleBtn._icon._chevronDir, "left", "expanded toggle button shows left chevron")

                -- Collapse sidebar via toggle button click
                local onClick = ui.sidebarToggleBtn:GetScript("OnClick")
                onClick(ui.sidebarToggleBtn, "LeftButton")
                T.assertTrue(cw.IsSidebarCollapsed(), "sidebar marked collapsed")
                T.assertTrue(ns.Store.GetChatSidebarCollapsed(), "collapsed state persisted in Store")
                T.assertFalse(ui.sidebarWrap:IsShown(), "sidebar frame hidden")
                T.assertEqual(ui.sidebarToggleBtn._icon._chevronDir, "right", "collapsed toggle button shows right chevron when no other unreads")
                T.assertFalse(ui.sidebarToggleBtn._unreadLabel:IsShown(), "collapsed toggle button hides unread label when 0 other unreads")

                -- Incoming unread messages update the collapsed toggle button without leaking border textures
                local initialBorders = ui.sidebarToggleBtn._borders
                ns._ChatUI.state.activeThreadId = "channel:General"
                ns.Store.RecordMessage("ping!", "Alice-Camelot", "Whisper", "Whisper", "Player-1001-0000A111", 9001)
                cw.OnNewMessage("dm:Alice-Camelot", false, "ping!")
                T.assertEqual(ui.sidebarToggleBtn._icon._chevronDir, "right", "collapsed toggle button keeps expand chevron")
                T.assertTrue(ui.sidebarToggleBtn._unreadLabel:IsShown(), "collapsed toggle button shows unread label for other thread")
                T.assertEqual(ui.sidebarToggleBtn._unreadLabel:GetText(), "1", "collapsed toggle button shows unread count for other thread")
                T.assertEqual(ui.sidebarToggleBtn._borders, initialBorders, "recolors cached border textures instead of creating new ones")

                -- Toggling sidebar while viewing a party subtab re-renders the active party subtab
                Mock.SetState({ inGroup = true })
                local activeParty = ns.Store.SyncActiveParty("Party-Sidebar-1", true)
                cw.OpenParty(activeParty.id, "roster")
                local renderCalls = 0
                local origRender = ns._ChatUI.RenderActiveConversation
                ns._ChatUI.RenderActiveConversation = function()
                    renderCalls = renderCalls + 1
                    return origRender()
                end
                onClick(ui.sidebarToggleBtn, "LeftButton")
                ns._ChatUI.RenderActiveConversation = origRender
                T.assertTrue(renderCalls >= 1, "re-renders active party subtab when toggling sidebar")
                T.assertFalse(cw.IsSidebarCollapsed(), "sidebar marked expanded")
                T.assertFalse(ns.Store.GetChatSidebarCollapsed(), "expanded state persisted in Store")
                T.assertTrue(ui.sidebarWrap:IsShown(), "sidebar frame shown again")
                T.assertEqual(ui.sidebarToggleBtn._icon._chevronDir, "left", "expanded toggle button returns to left chevron")
                T.assertFalse(ui.sidebarToggleBtn._unreadLabel:IsShown(), "expanded toggle button hides unread label")
            end,
        },
        {
            name = "Font family, outline/shadow, and Blizzard ChatTypeInfo color sync apply live across chat stream, sidebar, compose, and DMs",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                Mock.FireEvent("PLAYER_LOGIN")

                local mw = ns.UI.MainWindow
                local cw = ns.UI.ChatWindow
                local ui = ns._ChatUI.ui
                mw.Show("chat")

                -- Seed messages in General and DM so stream + sidebar rows exist
                ns.Store.RecordMessage("hello general", "Alice-Camelot", "General", "General - Elwynn Forest", "Player-1001-0000A111", 9101)
                ns.Store.RecordMessage("secret whisper", "Alice-Camelot", "Whisper", "Whisper", "Player-1001-0000A111", 9102)
                cw.Refresh()

                -- 1. Built-in font family + outline updates stream, sidebar, and compose live
                ns.Store.SetChatFontFamily("arialn")
                ns.Store.SetChatFontStyle("outline")
                cw.ApplyTypography()

                local pPath, _, pFlags = ui.composePlaceholder:GetFont()
                T.assertEqual(pPath, "Fonts\\ARIALN.TTF", "compose placeholder updated to Arial Narrow")
                T.assertEqual(pFlags, "OUTLINE", "compose placeholder received OUTLINE flag")

                local msgRow = ns._ChatUI.state.msgPool[1]
                T.assertNotNil(msgRow, "chat message row rendered")
                local mPath, _, mFlags = msgRow.text:GetFont()
                T.assertEqual(mPath, "Fonts\\ARIALN.TTF", "chat message row updated to Arial Narrow")
                T.assertEqual(mFlags, "OUTLINE", "chat message row received OUTLINE flag")

                local sideRow = ns._ChatUI.state.sidebarPool[1]
                T.assertNotNil(sideRow, "sidebar row rendered")
                local sPath, _, sFlags = sideRow.label:GetFont()
                T.assertEqual(sPath, "Fonts\\ARIALN.TTF", "sidebar row updated to Arial Narrow")
                T.assertEqual(sFlags, "OUTLINE", "sidebar row received OUTLINE flag")

                -- Optional LibSharedMedia-3.0 font resolution
                Mock.Stub("LibStub", function(name)
                    if name == "LibSharedMedia-3.0" then
                        return {
                            List = function(_, mediaType)
                                if mediaType == "font" then return { "CustomPixel" } end
                                return {}
                            end,
                            Fetch = function(_, mediaType, key)
                                if mediaType == "font" and key == "CustomPixel" then
                                    return "Interface\\AddOns\\Fonts\\Pixel.ttf"
                                end
                            end,
                        }
                    end
                end)
                local fonts = ns.Util.GetAvailableChatFonts()
                local foundLSM = false
                for i = 1, #fonts do
                    if fonts[i].key == "lsm:CustomPixel" then
                        foundLSM = true
                    end
                end
                T.assertTrue(foundLSM, "LibSharedMedia-3.0 fonts surfaced when available")
                ns.Store.SetChatFontFamily("lsm:CustomPixel")
                ns.Store.SetChatFontStyle("shadow")
                cw.ApplyTypography()
                local lsmPath, _, lsmFlags = msgRow.text:GetFont()
                T.assertEqual(lsmPath, "Interface\\AddOns\\Fonts\\Pixel.ttf", "LSM font path applied live")
                T.assertEqual(lsmFlags, "", "shadow style clears OUTLINE flag")

                -- 2. Blizzard ChatTypeInfo channel color sync across All Chat, channels, and DMs
                Mock.Stub("GetChannelList", function()
                    return 1, "General - Elwynn Forest", false
                end)
                Mock.Stub("ChatTypeInfo", {
                    GUILD = { r = 0.0, g = 0.5, b = 1.0 },
                    WHISPER = { r = 1.0, g = 0.2, b = 0.4 },
                    WHISPER_INFORM = { r = 0.2, g = 1.0, b = 0.6 },
                    CHANNEL = { r = 0.9, g = 0.9, b = 0.9 },
                    CHANNEL1 = { r = 0.1, g = 0.9, b = 0.2 },
                })

                -- Off by default -> uses Squawker's built-in ns.CHANNEL_COLORS
                ns.Store.SetSyncBlizzardChannelColors(false)
                T.assertEqual(ns.Util.GetChannelColor("Guild"), ns.CHANNEL_COLORS.Guild, "uses Squawker Guild color when sync off")
                T.assertEqual(ns.Util.GetChannelColor("General"), ns.CHANNEL_COLORS.General, "uses Squawker General color when sync off")

                -- Enabled -> reflects ChatTypeInfo for Guild, numbered General (CHANNEL1), and Whisper DMs
                ns.Store.SetSyncBlizzardChannelColors(true)
                T.assertEqual(ns.Util.GetChannelColor("Guild"), "0080ff", "syncs Guild color from ChatTypeInfo")
                T.assertEqual(ns.Util.GetChannelColor("General"), "1ae633", "syncs numbered General color from ChatTypeInfo.CHANNEL1")
                T.assertEqual(ns.Util.GetChannelColor("Whisper"), "ff3366", "syncs Whisper color from ChatTypeInfo")
                T.assertEqual(ns.Util.GetChannelColor("WhisperInform"), "33ff99", "syncs outgoing Whisper color from ChatTypeInfo")
                -- Non-joined channels & synthetic tags (e.g. Roll) must not inherit generic ChatTypeInfo.CHANNEL
                T.assertEqual(ns.Util.GetChannelColor("Officer"), ns.CHANNEL_COLORS.Officer, "falls back to Squawker color when ChatTypeInfo entry missing")
                T.assertEqual(ns.Util.GetChannelColor("Roll"), ns.CHANNEL_COLORS.Roll, "Roll tag keeps Squawker default even when ChatTypeInfo.CHANNEL exists")
                T.assertEqual(ns.Util.GetChannelColor("Trade"), ns.CHANNEL_COLORS.Trade, "unjoined Trade channel keeps Squawker default even when ChatTypeInfo.CHANNEL exists")

                -- DM view applies synced whisper color to rendered whisper lines, and UPDATE_CHAT_COLOR refreshes cleanly
                cw.OpenDM("Alice-Camelot")
                local dmRow = ns._ChatUI.state.msgPool[1]
                T.assertNotNil(dmRow, "DM row rendered")
                T.assertContains(dmRow.text:GetText(), "|cffff3366", "DM message reflects synced ChatTypeInfo.WHISPER color")

                _G.ChatTypeInfo.WHISPER = { r = 0.4, g = 0.6, b = 1.0 }
                Mock.FireEvent("UPDATE_CHAT_COLOR", "WHISPER", 0.4, 0.6, 1.0)
                Mock.FlushTimers()
                T.assertContains(dmRow.text:GetText(), "|cff6699ff", "UPDATE_CHAT_COLOR repaints active DM with updated whisper color")
            end,
        },
        {
            name = "Fresh install opens standalone Welcome dialog, Recommended preset applies cleanly, and existing installs skip it",
            fn = function()
                -- 1. Fresh install defers standalone Welcome dialog until 0.5s after PLAYER_ENTERING_WORLD
                Mock.Reset()
                local ns = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                local mw = ns.UI.MainWindow
                local wv = ns.UI.WelcomeView
                T.assertFalse(wv.IsShown(), "Welcome stays hidden during ADDON_LOADED")
                T.assertFalse(mw.IsShown(), "MainWindow stays hidden during ADDON_LOADED")

                Mock.FireEvent("PLAYER_ENTERING_WORLD", true, false)
                Mock.AdvanceTime(0.25, true)
                T.assertFalse(wv.IsShown(), "Welcome stays hidden before 0.5s delay elapses")
                Mock.AdvanceTime(0.30, true)

                T.assertTrue(wv.IsShown(), "fresh install opens standalone Welcome dialog after 0.5s delay")
                T.assertFalse(mw.IsShown(), "MainWindow stays hidden while Welcome dialog is open")
                T.assertFalse(ns.Store.HasSeenWelcome(), "welcomeSeen remains false until dismissed")

                -- 2. Apply Recommended Settings preset (minimap visible, bottom-left dock, hide Blizzard chat & Damage Meter)
                ns.Store.SetMinimapHidden(true)
                wv.ApplyRecommendedSettings()
                T.assertFalse(ns.Store.GetMinimapConfig().hidden, "recommended preset enables minimap button")
                local cwCfg = ns.Store.GetChatWindowConfig()
                T.assertEqual(cwCfg.point, "BOTTOMLEFT", "recommended preset docks main window to BOTTOMLEFT")
                T.assertEqual(cwCfg.relativePoint, "BOTTOMLEFT", "recommended preset relativePoint is BOTTOMLEFT")
                T.assertTrue(ns.Store.GetHideBlizzardChat(), "recommended preset hides Blizzard default chat")
                local recCloseBtn = mw.GetTitleControls()
                T.assertFalse(recCloseBtn:IsShown(), "recommended preset hides MainWindow close button alongside Blizzard chat")
                T.assertTrue(ns.Store.GetHideBlizzardDamageMeter(), "recommended preset hides Blizzard Damage Meter")
                T.assertTrue(ns.Store.GetChatCaptureEnter(), "recommended preset enables Enter/Slash/Reply capture")

                -- 3. Pressing Esc (hiding SquawkerWelcomeFrame) dismisses Welcome and marks seen
                local welcomeFrame = _G["SquawkerWelcomeFrame"]
                T.assertNotNil(welcomeFrame, "SquawkerWelcomeFrame exists")
                welcomeFrame:Hide()
                Mock.FlushTimers()
                T.assertFalse(wv.IsShown(), "Esc hides standalone Welcome dialog")
                T.assertTrue(ns.Store.HasSeenWelcome(), "Esc marks welcomeSeen = true")

                -- 4. Re-opening Welcome via OpenWelcome and completing via WelcomeView.Complete
                local openedCategoryID = nil
                Mock.Stub("Settings", {
                    RegisterCanvasLayoutCategory = function(panel, name)
                        return { name = name, GetID = function() return 77 end }
                    end,
                    RegisterAddOnCategory = function() end,
                    OpenToCategory = function(id)
                        openedCategoryID = id
                    end,
                })
                mw.OpenWelcome()
                T.assertTrue(wv.IsShown(), "OpenWelcome opens standalone Welcome dialog")
                wv.Complete("settings")
                T.assertFalse(wv.IsShown(), "Complete closes Welcome dialog")
                T.assertTrue(mw.IsShown(), "Complete opens MainWindow")
                T.assertEqual(mw.GetActiveTab(), "chat", "Complete('settings') keeps MainWindow on chat tab")
                T.assertEqual(openedCategoryID, 77, "Complete('settings') opens native Blizzard Options -> AddOns -> Squawker")
                T.assertTrue(ns.Store.HasSeenWelcome(), "Complete keeps welcomeSeen = true")

                -- 5. Existing DB on boot does not auto-open Welcome
                Mock.Reset()
                _G.SquawkerDB = {
                    version = 6,
                    config = {
                        chatWindow = { shown = false },
                    },
                    players = {},
                }
                local ns2 = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                Mock.FireEvent("PLAYER_ENTERING_WORLD", true, false)
                Mock.FlushTimers()
                T.assertFalse(ns2.UI.WelcomeView.IsShown(), "existing install does not auto-open Welcome dialog")
                T.assertFalse(ns2.UI.MainWindow.IsShown(), "existing install respects shown=false and does not auto-open")
                T.assertEqual(ns2.UI.MainWindow.GetActiveTab(), "chat", "existing install stays on chat tab")

                -- 6. Marking welcomeSeen before the 0.5s callback fires suppresses auto-open
                Mock.Reset()
                local ns3 = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                Mock.FireEvent("PLAYER_ENTERING_WORLD", true, false)
                ns3.Store.SetWelcomeSeen(true)
                Mock.AdvanceTime(0.60, true)
                T.assertFalse(ns3.UI.WelcomeView.IsShown(), "marking welcomeSeen before delay prevents Welcome auto-open")
            end,
        },
        {
            name = "Pressing Enter to expand collapsed window then / does not double-enter slash",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                Mock.FireEvent("PLAYER_ENTERING_WORLD", true, false)
                Mock.FlushTimers()

                local mw = ns.UI.MainWindow
                mw.OpenTab("chat")
                mw.ToggleCollapse()
                T.assertTrue(mw.IsCollapsed(), "starts collapsed")

                local enterBtn = _G["SquawkerChatEnterFocusBtn"]
                local slashBtn = _G["SquawkerChatSlashFocusBtn"]
                local compose = ns._ChatUI.ui.composeInput
                T.assertNotNil(enterBtn, "SquawkerChatEnterFocusBtn exists")
                T.assertNotNil(slashBtn, "SquawkerChatSlashFocusBtn exists")
                T.assertNotNil(compose, "composeInput exists")

                -- 1. First Enter expands collapsed window without focusing compose
                enterBtn:GetScript("OnClick")(enterBtn, "LeftButton", true)
                T.assertFalse(mw.IsCollapsed(), "Enter expands collapsed window")

                -- 2. Pressing / triggers slashFocusBtn (sets "/") followed by same-frame WM_CHAR "/" ("//")
                slashBtn:GetScript("OnClick")(slashBtn, "LeftButton", true)
                T.assertEqual(compose:GetText(), "/", "slashFocusBtn pre-fills single slash")

                compose:SetText("//")
                compose:GetScript("OnTextChanged")(compose, true)
                T.assertEqual(compose:GetText(), "/", "same-frame duplicate WM_CHAR slash collapsed back to single slash")

                -- 3. Typing a deliberate second slash afterward is preserved
                compose:SetText("//")
                compose:GetScript("OnTextChanged")(compose, true)
                T.assertEqual(compose:GetText(), "//", "subsequent intentional double slash is preserved")
            end,
        },
        {
            name = "Zone-scoped channels display live zone in header, compose bar, and zone-change dividers on travel",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                Mock.FireEvent("PLAYER_ENTERING_WORLD", true, false)
                Mock.FlushTimers()

                local curZone = "Elwynn Forest"
                Mock.Stub("GetRealZoneText", function() return curZone end)
                Mock.Stub("GetZoneText", function() return curZone end)
                Mock.Stub("GetChannelList", function()
                    return 1, "General - " .. curZone, false
                end)

                Mock.FireEvent("CHAT_MSG_CHANNEL", "Hogger up?", "Borin-Camelot", "", "1. General - Elwynn Forest", "", "", 0, 1, "General - Elwynn Forest", 0, 2001, "Player-1001-0000BBBB")
                Mock.FlushTimers()

                ns.UI.MainWindow.OpenTab("chat")
                ns._ChatUI.SelectThread("channel:General")
                Mock.FlushTimers()

                T.assertContains(ns._ChatUI.ui.threadTitle:GetText(), "Elwynn Forest", "header shows current General zone")
                T.assertContains(ns._ChatUI.ui.composePlaceholder:GetText(), "General - Elwynn Forest", "compose placeholder shows current General zone")

                -- Travel into Westfall -> header, compose placeholder, and live zone divider update immediately
                curZone = "Westfall"
                Mock.FireEvent("ZONE_CHANGED_NEW_AREA")
                Mock.FlushTimers()

                T.assertContains(ns._ChatUI.ui.threadTitle:GetText(), "Westfall", "header updates to Westfall on travel")
                T.assertContains(ns._ChatUI.ui.composePlaceholder:GetText(), "General - Westfall", "compose placeholder updates to Westfall")
                local lastDivider = ns._ChatUI.state.msgPool[2]
                T.assertNotNil(lastDivider, "live zone divider rendered at bottom of stream")
                T.assertTrue(lastDivider.isSessionBreak, "live zone row is a divider")
                T.assertEqual(lastDivider.sessionLabel:GetText(), "Entered Westfall", "live zone divider announces Entered Westfall")
            end,
        },
        {
            name = "Collapsed Chat tab blinks on unread priority messages (DM, Party, Guild) until marked as read",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                Mock.FireEvent("PLAYER_ENTERING_WORLD", true, false)
                Mock.FlushTimers()

                local mw = ns.UI.MainWindow
                mw.OpenTab("chat")
                mw.ToggleCollapse()
                T.assertTrue(mw.IsCollapsed(), "starts collapsed")
                T.assertFalse(mw.IsChatTabBlinking(), "not blinking with no unreads")

                -- Non-priority public channel (General) does not trigger blink
                Mock.FireEvent("CHAT_MSG_CHANNEL", "LFM Hogger", "Borin-Camelot", "", "1. General", "", "", 0, 1, "General", 0, 3001, "Player-1001-0000BBBB")
                Mock.FlushTimers()
                T.assertFalse(ns.Store.HasPriorityUnread(), "General unread is not priority")
                T.assertFalse(mw.IsChatTabBlinking(), "General message does not blink Chat tab")

                -- Priority Guild message while collapsed starts blinking
                Mock.FireEvent("CHAT_MSG_GUILD", "inv for UBRS?", "Borin-Camelot", "", "", "", "", 0, 0, "", 0, 3002, "Player-1001-0000BBBB")
                Mock.FlushTimers()
                T.assertTrue(ns.Store.HasPriorityUnread(), "Guild unread is priority")
                T.assertTrue(mw.IsChatTabBlinking(), "Guild message blinks collapsed Chat tab")

                -- Marking Guild as read stops blinking
                ns.Store.ClearUnread("channel:Guild")
                mw.UpdateUnreadBadge()
                T.assertFalse(ns.Store.HasPriorityUnread(), "priority unread cleared")
                T.assertFalse(mw.IsChatTabBlinking(), "marking read stops blink")

                -- Priority DM starts blinking; expanding stops blink; collapsing again without reading resumes blink
                Mock.FireEvent("CHAT_MSG_WHISPER", "hey got a sec?", "Elara-Camelot", "", "", "", "", 0, 0, "", 0, 3003, "Player-1001-0000CCCC")
                Mock.FlushTimers()
                T.assertTrue(mw.IsChatTabBlinking(), "DM blinks collapsed Chat tab")

                mw.OpenTab("social")
                T.assertFalse(mw.IsChatTabBlinking(), "expanding stops blink")

                mw.ToggleCollapse()
                T.assertTrue(mw.IsChatTabBlinking(), "re-collapsing with unread DM resumes blink")

                -- Clearing via ClearAllUnread stops blink
                ns.Store.ClearAllUnread()
                mw.UpdateUnreadBadge()
                T.assertFalse(mw.IsChatTabBlinking(), "ClearAllUnread stops blink")
            end,
        },
        {
            name = "Sidebar BuildSidebarEntries honors custom section order and cross-section channel ordering",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                Mock.FireEvent("PLAYER_ENTERING_WORLD", true, false)
                Mock.FlushTimers()

                ns.Store.MoveChatSection("dms", 1)
                ns.Store.ReorderChatChannel("Trade", "world", { "Trade", "LFG", "General" })

                local entries = ns._ChatUI.BuildSidebarEntries()
                -- First entry is All Chat (pinned), then DIRECT MESSAGES header before WORLD header
                T.assertEqual(entries[1].kind, "all", "All Chat remains pinned at index 1")
                local dmsHeaderIdx, worldHeaderIdx, tradeRowIdx, lfgRowIdx = nil, nil, nil, nil
                for i = 1, #entries do
                    local e = entries[i]
                    if e.kind == "header" and e.sectionKey == "dms" then
                        dmsHeaderIdx = i
                    elseif e.kind == "header" and e.sectionKey == "world" then
                        worldHeaderIdx = i
                    elseif e.kind == "channel" and e.channelName == "Trade" then
                        tradeRowIdx = i
                        T.assertEqual(e.channelSection, "world", "Trade row tagged in world section")
                    elseif e.kind == "channel" and e.channelName == "LFG" then
                        lfgRowIdx = i
                    end
                end
                T.assertNotNil(dmsHeaderIdx, "DIRECT MESSAGES header present")
                T.assertNotNil(worldHeaderIdx, "WORLD header present")
                T.assertTrue(dmsHeaderIdx < worldHeaderIdx, "DIRECT MESSAGES ordered above WORLD")
                T.assertNotNil(tradeRowIdx, "Trade channel present")
                T.assertNotNil(lfgRowIdx, "LFG channel present")
                T.assertTrue(tradeRowIdx > worldHeaderIdx and tradeRowIdx < lfgRowIdx, "Trade ordered before LFG inside WORLD")
            end,
        },
        {
            name = "Optimistic local echo renders sent messages immediately and reconciles without duplicates on server echo",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                Mock.FireEvent("PLAYER_ENTERING_WORLD", true, false)
                Mock.FlushTimers()

                Mock.Stub("IsInGuild", function() return true end)
                Mock.Stub("C_ChatInfo", {
                    SendChatMessage = function() end,
                    InChatMessagingLockdown = function() return false end,
                })

                ns.UI.MainWindow.OpenTab("chat")
                ns._ChatUI.SelectThread("channel:Guild")
                Mock.FlushTimers()

                -- Send a guild message -> renders immediately before server echo arrives
                local input = ns._ChatUI.ui.composeInput
                input:SetText("hello guild instant!")
                input:GetScript("OnEnterPressed")(input)

                T.assertEqual(#ns._ChatUI.state.pendingSends, 1, "1 pending send queued")
                local row1 = ns._ChatUI.state.msgPool[1]
                T.assertNotNil(row1, "pending message rendered immediately")
                local pendingGuildText = row1.text:GetText()
                T.assertContains(pendingGuildText, "hello guild instant!", "pending message text visible immediately")
                T.assertFalse(pendingGuildText:find("b5aea0", 1, true) ~= nil, "pending message does not use dim placeholder color")

                -- Server echo arrives -> pending entry consumed, line text/colors stay identical (zero color flash)
                Mock.FireEvent("CHAT_MSG_GUILD", "hello guild instant!", "Aria Thornfield-Camelot", "", "", "", "", 0, 0, "", 0, 4001, Mock.GetState().playerGuid)
                Mock.FlushTimers()

                T.assertEqual(#ns._ChatUI.state.pendingSends, 0, "pending send reconciled and cleared on server echo")
                T.assertEqual(ns._ChatUI.state.msgDisplayCount, 1, "only 1 message rendered after server confirmation (no duplicate)")
                T.assertEqual(ns._ChatUI.state.msgPool[1].text:GetText(), pendingGuildText, "confirmed guild line matches optimistic line identically")

                -- Local Yell optimistic echo includes zone prefix, [Yell] tag, and red yell color immediately
                Mock.SetState({ zoneName = "Stormwind City" })
                ns._ChatUI.SelectThread("channel:Local")
                ns._ChatUI.state.localSubMode = "YELL"
                ns.UI.ChatWindow.Refresh()
                input:SetText("FOR THE ALLIANCE!")
                input:GetScript("OnEnterPressed")(input)
                local pendingYellText = ns._ChatUI.state.msgPool[1].text:GetText()
                T.assertContains(pendingYellText, "(Stormwind City)", "pending Yell includes live zone prefix")
                T.assertContains(pendingYellText, "[Yell]", "pending Yell includes [Yell] tag")
                Mock.FireEvent("CHAT_MSG_YELL", "FOR THE ALLIANCE!", "Aria Thornfield-Camelot", "", "", "", "", 0, 0, "", 0, 4002, Mock.GetState().playerGuid)
                Mock.FlushTimers()
                T.assertEqual(ns._ChatUI.state.msgPool[1].text:GetText(), pendingYellText, "confirmed Yell line matches optimistic line identically")

                -- Outgoing DM optimistic echo matches final 'You' color immediately
                Mock.SetGuidInfo("Player-1001-0000BBBB", "Hunter", "HUNTER", "Orc", "Orc", 2, "Borin Ironbrook", "Camelot")
                Mock.FireEvent("CHAT_MSG_WHISPER", "hey!", "Borin Ironbrook-Camelot", "", "", "", "", 0, 0, "", 0, 4003, "Player-1001-0000BBBB")
                Mock.FlushTimers()
                ns.UI.ChatWindow.OpenDM("Borin Ironbrook-Camelot")
                input:SetText("right back at ya")
                input:GetScript("OnEnterPressed")(input)
                local pendingDMRow = ns._ChatUI.state.msgPool[2]
                local pendingDMText = pendingDMRow.text:GetText()
                T.assertContains(pendingDMText, "|cffffb3ffYou|r: right back at ya", "pending DM uses final WhisperInform color")
                Mock.FireEvent("CHAT_MSG_WHISPER_INFORM", "right back at ya", "Borin Ironbrook-Camelot", "", "", "", "", 0, 0, "", 0, 4004)
                Mock.FlushTimers()
                T.assertEqual(ns._ChatUI.state.msgPool[2].text:GetText(), pendingDMText, "confirmed DM line matches optimistic line identically")

                -- Switching to All Chat while a DM is pending renders the exact [To <Name>] recipient prefix
                ns.UI.ChatWindow.OpenDM("Borin Ironbrook-Camelot")
                input:SetText("see you in stormwind")
                input:GetScript("OnEnterPressed")(input)
                ns._ChatUI.SelectThread("all")
                local allPendingText = ns._ChatUI.state.msgPool[ns._ChatUI.state.msgDisplayCount].text:GetText()
                T.assertContains(allPendingText, "[To Borin Ironbrook] see you in stormwind", "All Chat pending DM uses resolved surname")
                Mock.FireEvent("CHAT_MSG_WHISPER_INFORM", "see you in stormwind", "Borin Ironbrook", "", "", "", "", 0, 0, "", 0, 4005)
                Mock.FlushTimers()
                local allConfirmedText = ns._ChatUI.state.msgPool[ns._ChatUI.state.msgDisplayCount].text:GetText()
                T.assertEqual(allConfirmedText, allPendingText, "All Chat confirmed DM matches optimistic line identically")

                -- Battle.net whisper with WoW item hyperlink reconciles when BNet strips escape codes
                Mock.Stub("BNSendWhisper", function() end)
                Mock.Stub("C_BattleNet", {
                    GetAccountInfoByID = function(id)
                        if id == 77 then
                            return { bnetAccountID = 77, accountName = "rastarockit", battleTag = "rastarockit#1234" }
                        end
                        return nil
                    end,
                })
                ns.Store.RecordBNetMessage("rastarockit#1234", "rastarockit", "rastarockit#1234", 77, "yes", false, 4006)
                ns._ChatUI.SelectThread("bnet:rastarockit#1234")
                input:SetText("|cff1eff00|Hitem:14174::::::::60:::::::|h[Glyphed Bracers]|h|r you want?")
                input:GetScript("OnEnterPressed")(input)
                T.assertEqual(#ns._ChatUI.state.pendingSends, 1, "BNet item-link message queued as pending")
                Mock.FireEvent("CHAT_MSG_BN_WHISPER_INFORM", "[Glyphed Bracers] you want?", "rastarockit", "", "", "", "", 0, 0, "", 0, 4007, nil, 77)
                Mock.FlushTimers()
                T.assertEqual(#ns._ChatUI.state.pendingSends, 0, "BNet plain-text echo consumes pending item-link message")
                T.assertEqual(ns._ChatUI.state.msgDisplayCount, 2, "BNet thread shows 2 messages (no duplicate optimistic row)")
            end,
        },
        {
            name = "Party member deduplication merges duplicate self and same-name realm variants",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()
                Mock.SetState({ inGroup = true, zoneName = "Desolace" })
                local active = ns.Store.SyncActiveParty("Party-DEDUPE-1", true)
                T.assertNotNil(active, "party created")

                -- Simulate two entries with the same full display name (e.g. realm-suffix / missing-GUID variants)
                active.members["Rawand Wriggling"] = {
                    key = "Rawand Wriggling",
                    name = "Rawand Wriggling",
                    class = "PALADIN",
                }
                active.members["Rawand Wriggling-Camelot"] = {
                    key = "Rawand Wriggling-Camelot",
                    name = "Rawand Wriggling",
                    class = "PALADIN",
                    guid = Mock.GetState().playerGuid,
                }

                ns.Store.CleanupPartyMembers()
                local sorted = ns.Store.GetSortedPartyMembers(active, true)
                local rawandCount = 0
                for i = 1, #sorted do
                    if sorted[i].name == "Rawand Wriggling" then
                        rawandCount = rawandCount + 1
                    end
                end
                T.assertEqual(rawandCount, 1, "duplicate Rawand Wriggling entries merged into 1")
            end,
        },
        {
            name = "Party Stats shows out-of-zone hint when live party members are in another zone",
            fn = function()
                Mock.Reset()
                Mock.Stub("C_DamageMeter", {
                    IsDamageMeterAvailable = function() return true, "" end,
                    GetAvailableCombatSessions = function() return {} end,
                    GetCombatSessionFromType = function() return nil end,
                    GetCombatSessionFromID = function() return nil end,
                })
                Mock.Stub("C_CVar", {
                    GetCVarBool = function(name)
                        return name == "damageMeterEnabled"
                    end,
                })
                local ns = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                Mock.FireEvent("PLAYER_LOGIN")
                Mock.SetState({ inGroup = true, zoneName = "Desolace" })

                ns.UI.MainWindow.Show("chat")
                local active = ns.Store.SyncActiveParty("Party-ZONE-HINT-1", true)
                T.assertNotNil(active, "live party created")

                -- Add 1 online member in another zone, 1 offline member in another zone, 1 departed member in another zone
                active.members["Bob-Camelot"] = {
                    key = "Bob-Camelot",
                    name = "Bob",
                    class = "WARRIOR",
                    zone = "Ironforge",
                }
                active.members["Cara-Camelot"] = {
                    key = "Cara-Camelot",
                    name = "Cara",
                    class = "PRIEST",
                    zone = "Stormwind City",
                    offline = true,
                }
                active.members["Dan-Camelot"] = {
                    key = "Dan-Camelot",
                    name = "Dan",
                    class = "MAGE",
                    zone = "Darnassus",
                    left = true,
                }

                -- 1. Empty state includes out-of-zone hint counting only online, non-departed away members
                ns._ChatUI.RenderPartyStats(active)
                local ui = ns._ChatUI.ui
                T.assertTrue(ui.partyStatsEmpty:IsShown(), "empty state shown when no combat data")
                T.assertContains(ui.partyStatsEmpty:GetText(), "1 party member is in another zone", "empty state shows out-of-zone hint for 1 away member")

                -- 2. Non-empty state shows footer range note below stat rows
                local origGetData = ns.Actions.GetDamageMeterSessionData
                ns.Actions.GetDamageMeterSessionData = function()
                    return {
                        metric = ns.Actions.GetPartyStatMetric("damage"),
                        totalAmount = 12000,
                        durationSeconds = 30,
                        sources = {
                            {
                                name = "Aria Thornfield",
                                classFilename = "MAGE",
                                totalAmount = 12000,
                                amountPerSecond = 400,
                                isLocalPlayer = true,
                            },
                        },
                    }
                end

                ns._ChatUI.RenderPartyStats(active)
                T.assertNotNil(ui.partyStatsRangeNote, "range note created below stat rows")
                T.assertTrue(ui.partyStatsRangeNote:IsShown(), "range note shown when member is out of zone")
                T.assertContains(ui.partyStatsRangeNote:GetText(), "1 party member is in another zone", "range note reports 1 away member")

                -- 3. Same zone hides the range note
                active.members["Bob-Camelot"].zone = "Desolace"
                ns._ChatUI.RenderPartyStats(active)
                T.assertFalse(ui.partyStatsRangeNote:IsShown(), "range note hidden when all online members are in same zone")

                ns.Actions.GetDamageMeterSessionData = origGetData
            end,
        },
        {
            name = "Party header Reset clears combat stats, loot, and awards cutoff while preserving chat history",
            fn = function()
                Mock.Reset()
                local meterResetCalls = 0
                Mock.Stub("C_DamageMeter", {
                    IsDamageMeterAvailable = function() return true, "" end,
                    GetAvailableCombatSessions = function() return {} end,
                    GetCombatSessionFromType = function() return nil end,
                    GetCombatSessionFromID = function() return nil end,
                    ResetAllCombatSessions = function() meterResetCalls = meterResetCalls + 1 end,
                })
                Mock.Stub("C_CVar", {
                    GetCVarBool = function(name)
                        return name == "damageMeterEnabled"
                    end,
                })

                local ns = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                Mock.FireEvent("PLAYER_LOGIN")
                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })

                ns.UI.MainWindow.Show("chat")
                local active = ns.Store.SyncActiveParty("Party-RESET-RUN-1", true)
                T.assertNotNil(active, "live party created")
                ns._ChatUI.SelectThread("party:" .. active.id)

                -- Seed chat message, loot item, and saved stats snapshot before reset
                ns.Store.RecordPartyMessage("Bob-Camelot", "Bob", "WARRIOR", "ready to pull!", "PARTY")
                active.loot = {
                    {
                        id = 1,
                        itemLink = "|cff0070dd|Hitem:5191::::::::18:::::::|h[Cruel Barb]|h|r",
                        itemName = "Cruel Barb",
                        quality = 3,
                        winnerKey = "Bob-Camelot",
                        winnerName = "Bob",
                        winnerClass = "WARRIOR",
                    },
                }
                active.stats = { capturedAt = time(), metrics = {} }

                local beforeAwards = ns.Actions.ComputePartyAwards(active)
                T.assertEqual(beforeAwards.totals.messageCount, 1, "pre-reset message counted in awards")
                T.assertEqual(beforeAwards.totals.lootCount, 1, "pre-reset loot counted in awards")

                -- Group actions menu button is shown on live party and includes Reset Whole Run
                local actionsBtn = ns._ChatUI.ui.partyActionsBtn
                T.assertNotNil(actionsBtn, "party header Group actions button exists")
                T.assertTrue(actionsBtn:IsShown(), "party header Group actions button shown on live party")
                local menuItems = ns._ChatUI.BuildPartyActionsMenuItems()
                local resetItem = nil
                for i = 1, #menuItems do
                    if type(menuItems[i].label) == "string" and menuItems[i].label:find("Reset Whole Run", 1, true) then
                        resetItem = menuItems[i]
                        break
                    end
                end
                T.assertNotNil(resetItem, "Group actions menu includes Reset Whole Run")
                T.assertEqual(meterResetCalls, 0, "meter not reset before clicking Reset Whole Run")
                T.assertEqual(#active.loot, 1, "loot not cleared before clicking Reset Whole Run")

                -- Triggering Reset Whole Run resets stats, loot, and awards cutoff while keeping chat log
                resetItem.onClick()
                T.assertEqual(meterResetCalls, 1, "C_DamageMeter.ResetAllCombatSessions called")
                T.assertEqual(#active.loot, 0, "party loot cleared")
                T.assertNil(active.stats, "saved party stats snapshot cleared")
                T.assertEqual(#active.messages, 1, "party chat history preserved")

                local afterAwards = ns.Actions.ComputePartyAwards(active)
                T.assertEqual(afterAwards.totals.messageCount, 0, "pre-reset chat messages excluded from awards")
                T.assertEqual(afterAwards.totals.lootCount, 0, "loot count zero after reset")

                -- New message sent after reset IS counted in awards
                ns.Store.RecordPartyMessage("Bob-Camelot", "Bob", "WARRIOR", "new run let's go!", "PARTY")
                local postAwards = ns.Actions.ComputePartyAwards(active)
                T.assertEqual(postAwards.totals.messageCount, 1, "post-reset message counted in awards")
                T.assertEqual(#active.messages, 2, "chat log holds both pre- and post-reset messages")
            end,
        },
        {
            name = "Combat locks all-edge resize handles while keeping the bottom-right resize icon active",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                Mock.FireEvent("PLAYER_LOGIN")

                local mw = ns.UI.MainWindow
                mw.Show("chat")
                local mainFrame = mw.GetFrame()
                local resizeHandle, resizeEdges = mw.GetResizeControls()
                T.assertNotNil(resizeHandle, "bottom-right resize icon handle exists")
                T.assertNotNil(resizeEdges, "all-edge resize handle group exists")

                local function assertAllEdgesShown(expected, msg)
                    for point, btn in pairs(resizeEdges.handles) do
                        T.assertEqual(btn:IsShown(), expected, msg .. " (" .. point .. ")")
                    end
                end

                -- Out of combat (unlocked, expanded): both bottom-right icon and all edge handles are shown
                T.assertTrue(resizeHandle:IsShown(), "bottom-right resize icon shown out of combat")
                assertAllEdgesShown(true, "edge resize handles shown out of combat")

                -- Entering combat hides all edge/corner handles, keeps bottom-right icon shown and frame resizable
                Mock.FireEvent("PLAYER_REGEN_DISABLED")
                T.assertTrue(resizeHandle:IsShown(), "bottom-right resize icon stays shown in combat")
                T.assertTrue(mainFrame:IsResizable(), "main frame remains resizable in combat for bottom-right icon")
                assertAllEdgesShown(false, "edge resize handles hidden in combat")

                -- Collapse/expand and ApplyLockState while in combat keep edge handles hidden
                mw.ToggleCollapse()
                T.assertFalse(resizeHandle:IsShown(), "bottom-right resize icon hidden while collapsed")
                assertAllEdgesShown(false, "edge resize handles hidden while collapsed")
                mw.ToggleCollapse()
                T.assertTrue(resizeHandle:IsShown(), "bottom-right resize icon restored on expand in combat")
                assertAllEdgesShown(false, "edge resize handles remain hidden after expand in combat")

                mw.ApplyLockState()
                T.assertTrue(resizeHandle:IsShown(), "bottom-right resize icon stays shown after ApplyLockState in combat")
                assertAllEdgesShown(false, "edge resize handles stay hidden after ApplyLockState in combat")

                -- Leaving combat restores all edge/corner resize handles
                Mock.FireEvent("PLAYER_REGEN_ENABLED")
                T.assertTrue(resizeHandle:IsShown(), "bottom-right resize icon shown after combat")
                assertAllEdgesShown(true, "edge resize handles restored after combat")

                -- Mid-drag edge resize is cleanly stopped when combat starts
                local stopCalls = 0
                local origStop = mainFrame.StopMovingOrSizing
                mainFrame.StopMovingOrSizing = function(self)
                    stopCalls = stopCalls + 1
                    if origStop then
                        origStop(self)
                    end
                end

                local topEdge = resizeEdges.handles.TOP
                topEdge:GetScript("OnMouseDown")(topEdge, "LeftButton")
                Mock.FireEvent("PLAYER_REGEN_DISABLED")
                T.assertEqual(stopCalls, 1, "active edge resize stopped when combat starts")
                assertAllEdgesShown(false, "edge resize handles hidden after cancelling mid-drag on combat start")
                Mock.FireEvent("PLAYER_REGEN_ENABLED")

                -- Mid-drag bottom-right icon resize is NOT interrupted when combat starts
                resizeHandle:GetScript("OnMouseDown")(resizeHandle, "LeftButton")
                Mock.FireEvent("PLAYER_REGEN_DISABLED")
                T.assertEqual(stopCalls, 1, "bottom-right icon resize is not interrupted by combat start")
                T.assertTrue(resizeHandle:IsShown(), "bottom-right icon stays shown during combat resize")
                resizeHandle:GetScript("OnMouseUp")(resizeHandle, "LeftButton")
                T.assertEqual(stopCalls, 2, "bottom-right icon resize stops normally on mouse up")
                Mock.FireEvent("PLAYER_REGEN_ENABLED")

                -- Explicit Window Lock still hides both bottom-right icon and edge handles
                ns.Store.SetWindowLocked(true)
                mw.ApplyLockState()
                T.assertFalse(resizeHandle:IsShown(), "bottom-right icon hidden when window is locked")
                assertAllEdgesShown(false, "edge resize handles hidden when window is locked")
                Mock.FireEvent("PLAYER_REGEN_DISABLED")
                Mock.FireEvent("PLAYER_REGEN_ENABLED")
                T.assertFalse(resizeHandle:IsShown(), "bottom-right icon stays hidden after combat while locked")
                assertAllEdgesShown(false, "edge resize handles stay hidden after combat while locked")

                -- Fresh initialization mid-combat (/reload in combat): InCombatLockdown() alone locks edge handles
                Mock.Reset()
                local inCombatLockdown = true
                Mock.Stub("InCombatLockdown", function()
                    return inCombatLockdown
                end)
                local nsReload = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                Mock.FireEvent("PLAYER_LOGIN")

                local mwReload = nsReload.UI.MainWindow
                mwReload.Show("chat")
                local reloadGrip, reloadEdges = mwReload.GetResizeControls()
                T.assertTrue(reloadGrip:IsShown(), "bottom-right icon available after /reload in combat")
                for point, btn in pairs(reloadEdges.handles) do
                    T.assertFalse(btn:IsShown(), "edge resize handle hidden after /reload in combat (" .. point .. ")")
                end

                inCombatLockdown = false
                Mock.FireEvent("PLAYER_REGEN_ENABLED")
                T.assertTrue(reloadGrip:IsShown(), "bottom-right icon remains shown after combat ends post-reload")
                for point, btn in pairs(reloadEdges.handles) do
                    T.assertTrue(btn:IsShown(), "edge resize handle restored on PLAYER_REGEN_ENABLED post-reload (" .. point .. ")")
                end
            end,
        },
        {
            name = "Title-bar close button hides and collapse button shifts flush right when Blizzard chat is hidden",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                Mock.FireEvent("PLAYER_LOGIN")

                local mw = ns.UI.MainWindow
                mw.Show("chat")
                local mainFrame = mw.GetFrame()
                local closeBtn, collapseBtn, settingsBtn, titleBar = mw.GetTitleControls()
                T.assertNotNil(closeBtn, "title-bar close button exists")
                T.assertNotNil(collapseBtn, "title-bar collapse button exists")
                T.assertNotNil(settingsBtn, "title-bar settings button exists")
                T.assertNotNil(titleBar, "titleBar exists")

                -- 1. Blizzard chat visible (default): close button is shown and collapse anchors to close button
                T.assertFalse(ns.Store.GetHideBlizzardChat(), "Blizzard chat visible by default")
                T.assertTrue(closeBtn:IsShown(), "close button shown when Blizzard chat is visible")
                local pt1, rel1, relPt1, x1, y1 = collapseBtn:GetPoint(1)
                T.assertEqual(pt1, "RIGHT", "collapse button point is RIGHT")
                T.assertEqual(rel1, closeBtn, "collapse button anchors to closeBtn when shown")
                T.assertEqual(relPt1, "LEFT", "collapse button relativePoint is LEFT of closeBtn")
                T.assertEqual(x1, -2, "collapse button x offset from closeBtn is -2")
                T.assertEqual(y1, 0, "collapse button y offset is 0")

                -- Narrow resize baseline with close button visible
                mainFrame:SetSize(360, 300)
                mainFrame:GetScript("OnSizeChanged")(mainFrame, 360, 300)
                local chatTab = nil
                for _, child in ipairs({ titleBar:GetChildren() }) do
                    if child._label and tostring(child._label:GetText()):find("^Chat") then
                        chatTab = child
                        break
                    end
                end
                T.assertNotNil(chatTab, "Chat nav tab found on title bar")
                local widthWithClose = chatTab:GetWidth()

                -- Clicking closeBtn hides MainWindow normally while Blizzard chat is visible
                closeBtn:GetScript("OnClick")(closeBtn, "LeftButton")
                T.assertFalse(mw.IsShown(), "clicking close button hides MainWindow when Blizzard chat is visible")
                mw.Show("chat")
                T.assertTrue(mw.IsShown(), "MainWindow reopened")

                -- 2. Hiding Blizzard chat hides close button, shifts collapse flush to titleBar right, and reclaims title bar width
                ns.Store.SetHideBlizzardChat(true)
                ns.Actions.ApplyBlizzardChatVisibility()
                T.assertFalse(closeBtn:IsShown(), "close button hidden when Blizzard chat is hidden")
                local pt2, rel2, relPt2, x2, y2 = collapseBtn:GetPoint(1)
                T.assertEqual(pt2, "RIGHT", "collapse button point remains RIGHT")
                T.assertEqual(rel2, titleBar, "collapse button re-anchors directly to titleBar")
                T.assertEqual(relPt2, "RIGHT", "collapse button relativePoint is titleBar RIGHT")
                T.assertEqual(x2, -4, "collapse button x offset from titleBar right edge is -4")
                T.assertEqual(y2, 0, "collapse button y offset remains 0")

                local sPt, sRel, sRelPt, sX = settingsBtn:GetPoint(1)
                T.assertEqual(sPt, "RIGHT", "settings button point is RIGHT")
                T.assertEqual(sRel, collapseBtn, "settings button stays anchored to collapseBtn")
                T.assertEqual(sRelPt, "LEFT", "settings button stays to the LEFT of collapseBtn")
                T.assertEqual(sX, -4, "settings button keeps -4 gap from collapseBtn")
                T.assertTrue(chatTab:GetWidth() > widthWithClose, "nav tabs reclaim width on narrow title bar when close button is hidden")

                -- Guarded OnClick will not close MainWindow while Blizzard chat is hidden
                closeBtn:GetScript("OnClick")(closeBtn, "LeftButton")
                T.assertTrue(mw.IsShown(), "closeBtn OnClick is a no-op while Blizzard chat is hidden")

                -- 3. Showing Blizzard chat again restores close button and re-anchors collapse button
                ns.Store.SetHideBlizzardChat(false)
                ns.Actions.ApplyBlizzardChatVisibility()
                T.assertTrue(closeBtn:IsShown(), "close button restored when Blizzard chat is unhidden")
                local pt3, rel3, relPt3, x3 = collapseBtn:GetPoint(1)
                T.assertEqual(pt3, "RIGHT", "collapse button point restored")
                T.assertEqual(rel3, closeBtn, "collapse button re-anchored to closeBtn")
                T.assertEqual(relPt3, "LEFT", "collapse button relativePoint restored to LEFT")
                T.assertEqual(x3, -2, "collapse button x offset restored to -2")

                -- 4. SavedVariables boot with hideBlizzardChat = true starts with close button hidden
                Mock.Reset()
                _G.SquawkerDB = {
                    version = 6,
                    config = {
                        welcomeSeen = true,
                        chatWindow = {
                            shown = true,
                            hideBlizzardChat = true,
                        },
                    },
                    players = {},
                }
                local nsBoot = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                Mock.FireEvent("PLAYER_LOGIN")
                local bootClose, bootCollapse, _, bootTitleBar = nsBoot.UI.MainWindow.GetTitleControls()
                T.assertFalse(bootClose:IsShown(), "close button starts hidden on login when hideBlizzardChat is saved true")
                local _, bootRel, bootRelPt, bootX = bootCollapse:GetPoint(1)
                T.assertEqual(bootRel, bootTitleBar, "collapse button starts anchored to titleBar on login")
                T.assertEqual(bootRelPt, "RIGHT", "collapse button relativePoint is RIGHT on login")
                T.assertEqual(bootX, -4, "collapse button x offset is -4 on login")
            end,
        },
        {
            name = "SettingsView mounts directly into native Blizzard Options -> AddOns canvas with subcategories and wires /squawk settings and header gear button",
            fn = function()
                Mock.Reset()
                local registeredPanel = nil
                local addedCategory = nil
                local registeredSubs = {}
                local openedCategoryID = nil
                local nextSubID = 100
                Mock.Stub("Settings", {
                    RegisterCanvasLayoutCategory = function(panel, name)
                        registeredPanel = panel
                        return {
                            name = name,
                            GetID = function() return 88 end,
                        }
                    end,
                    RegisterCanvasLayoutSubcategory = function(parentCat, panel, name)
                        nextSubID = nextSubID + 1
                        local id = nextSubID
                        registeredSubs[#registeredSubs + 1] = { parent = parentCat, panel = panel, name = name, id = id }
                        return {
                            name = name,
                            GetID = function() return id end,
                        }
                    end,
                    RegisterAddOnCategory = function(cat)
                        addedCategory = cat
                    end,
                    OpenToCategory = function(id)
                        openedCategoryID = id
                    end,
                })

                local ns = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")

                T.assertNotNil(registeredPanel, "registers SquawkerOptionsPanel canvas with Blizzard Settings")
                T.assertNotNil(addedCategory, "adds Squawker category to Blizzard AddOns")
                T.assertEqual(ns.UI.SettingsView.GetCategoryID(), 88, "captures Squawker category ID")
                T.assertEqual(ns.UI.SettingsView.GetPanel(), registeredPanel, "GetPanel returns registered canvas")

                -- Registers 5 subcategories under the root Squawker category
                local subs = ns.UI.SettingsView.GetSubcategories()
                T.assertEqual(#registeredSubs, 5, "registers 5 subcategories via Settings.RegisterCanvasLayoutSubcategory")
                T.assertEqual(#subs, 5, "GetSubcategories exposes all 5 subcategories")
                local expectedNames = { "Chat & Filters", "Alerts & Sounds", "Social & Party", "Blizzard UI", "Data & Updates" }
                for i = 1, #expectedNames do
                    T.assertEqual(registeredSubs[i].name, expectedNames[i], "subcategory " .. i .. " name matches")
                    T.assertEqual(registeredSubs[i].parent, addedCategory, "subcategory " .. i .. " attaches to root Squawker category")
                    T.assertEqual(subs[i].categoryID, registeredSubs[i].id, "subcategory " .. i .. " captures category ID")
                end

                -- /squawk settings opens Blizzard Options directly to Squawker
                SlashCmdList["SQUAWKER"]("settings")
                T.assertEqual(openedCategoryID, 88, "/squawk settings opens Blizzard Options -> AddOns -> Squawker")

                -- Title-bar gear button also opens Blizzard Options directly to Squawker
                openedCategoryID = nil
                local _, _, settingsBtn = ns.UI.MainWindow.GetTitleControls()
                T.assertNotNil(settingsBtn, "title-bar gear button exists")
                settingsBtn:GetScript("OnClick")(settingsBtn, "LeftButton")
                T.assertEqual(openedCategoryID, 88, "title-bar gear button opens Blizzard Options -> AddOns -> Squawker")

                -- Settings canvas panels start hidden until Blizzard Options shows them
                local rootPanel = ns.UI.SettingsWindow.GetPanel()
                T.assertNotNil(rootPanel, "root settings canvas exists")
                T.assertFalse(rootPanel:IsShown(), "root settings canvas starts hidden on creation")
                for i = 1, #subs do
                    T.assertFalse(subs[i].panel:IsShown(), "subcategory canvas " .. i .. " starts hidden on creation")
                end

                -- Opening Blizzard Settings (which hides UISpecialFrames like SquawkerMainEscProxy) must NOT collapse Squawker,
                -- and closing Blizzard SettingsPanel restores SquawkerMainEscProxy even after switching to another Options category
                ns.UI.MainWindow.Show("chat")
                T.assertFalse(ns.UI.MainWindow.IsCollapsed(), "MainWindow starts expanded before opening Settings")
                local escProxy = _G["SquawkerMainEscProxy"]
                T.assertNotNil(escProxy, "SquawkerMainEscProxy exists")
                local origSettingsPanel = _G["SettingsPanel"]
                local fakeSettingsPanel = CreateFrame("Frame", "FakeSettingsPanel", UIParent)
                fakeSettingsPanel:Hide()
                _G["SettingsPanel"] = fakeSettingsPanel
                local origOpenToCategory = _G.Settings.OpenToCategory
                _G.Settings.OpenToCategory = function(catID)
                    openedCategoryID = catID
                    fakeSettingsPanel:Show()
                    if escProxy and escProxy:IsShown() then
                        escProxy:Hide()
                    end
                end
                openedCategoryID = nil
                settingsBtn:GetScript("OnClick")(settingsBtn, "LeftButton")
                T.assertEqual(openedCategoryID, 88, "Settings.OpenToCategory called")
                T.assertFalse(ns.UI.MainWindow.IsCollapsed(), "opening Blizzard Settings does not collapse Squawker")
                T.assertFalse(escProxy:IsShown(), "escProxy stays hidden while SettingsPanel is open")
                -- Simulate switching away from Squawker category while SettingsPanel remains open, then closing SettingsPanel
                ns.UI.SettingsWindow.OnDeactivate()
                Mock.FlushTimers()
                T.assertFalse(escProxy:IsShown(), "escProxy remains hidden while SettingsPanel is still open on another category")
                fakeSettingsPanel:Hide()
                Mock.FlushTimers()
                T.assertTrue(escProxy:IsShown(), "closing SettingsPanel restores escProxy so Escape-to-collapse still works")
                _G.Settings.OpenToCategory = origOpenToCategory
                _G["SettingsPanel"] = origSettingsPanel

                -- Opening Settings is blocked cleanly during combat lockdown
                openedCategoryID = nil
                local origInCombatLockdown = _G.InCombatLockdown
                _G.InCombatLockdown = function() return true end
                ns.UI.SettingsWindow.Open()
                T.assertNil(openedCategoryID, "Settings.OpenToCategory is not called during combat lockdown")
                _G.InCombatLockdown = origInCombatLockdown
            end,
        },
    })
end
