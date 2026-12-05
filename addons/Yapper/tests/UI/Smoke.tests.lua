---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("UI/Smoke", {
        {
            name = "Full Yapper.toc loads cleanly, initializes all views, processes live events, and renders every tab without error",
            fn = function()
                Mock.Reset()
                local ns, loadedFiles = Mock.LoadYapperFull()
                T.assertTrue(#loadedFiles >= 35, "loaded all Lua files from Yapper.toc")
                T.assertNotNil(ns.Store, "Store loaded")
                T.assertNotNil(ns.UI and ns.UI.MainWindow, "MainWindow loaded")
                T.assertNotNil(ns.UI and ns.UI.ChatWindow, "ChatWindow loaded")
                T.assertNotNil(ns.UI and ns.UI.AnalyticsView, "AnalyticsView loaded")
                T.assertNotNil(ns.UI and ns.UI.FriendsView, "FriendsView loaded")
                T.assertNotNil(ns.UI and ns.UI.SettingsView, "SettingsView loaded")
                T.assertNotNil(ns.UI and ns.UI.MinimapButton, "MinimapButton loaded")

                -- Boot lifecycle
                Mock.FireEvent("ADDON_LOADED", "Yapper")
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
                local tabs = { "chat", "friends", "analytics", "settings", "chat" }
                for i = 1, #tabs do
                    ns.UI.MainWindow.SetTab(tabs[i])
                    T.assertEqual(ns.UI.MainWindow.GetActiveTab(), tabs[i], "switched to tab " .. tabs[i])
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

                -- Exercise Chat threads + Party hub sub-tabs (chat, roster, loot, stats)
                ns.UI.ChatWindow.OpenDM("Elara Vance-Camelot")
                local partyTabs = { "chat", "roster", "loot", "stats" }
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
                ns.UI.MinimapButton.UpdateUnreadBadge()
                ns.UI.MinimapButton.Toggle()
                ns.UI.MinimapButton.Toggle()

                -- Exercise slash commands end-to-end
                local runSlash = SlashCmdList["YAPPER"]
                T.assertNotNil(runSlash, "/yap slash command registered")
                runSlash("analytics")
                runSlash("party")
                runSlash("loot")
                runSlash("settings")
                runSlash("chat")
                Mock.FlushTimers()
            end,
        },
        {
            name = "Idle auto-fade opacity and combat auto-collapse work cleanly without corrupting persisted state",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperFull()
                Mock.FireEvent("ADDON_LOADED", "Yapper")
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
                ns.Store.SetRestoreAfterCombat(true)
                Mock.FireEvent("PLAYER_REGEN_DISABLED")
                T.assertTrue(mw.IsCollapsed(), "auto-collapses on entering combat")
                T.assertFalse(ns.Store.GetChatWindowConfig().collapsed, "combat auto-collapse does not overwrite persisted collapsed preference")

                Mock.FireEvent("PLAYER_REGEN_ENABLED")
                T.assertFalse(mw.IsCollapsed(), "restores expanded state on leaving combat")

                -- Respects restoreAfterCombat = false
                ns.Store.SetRestoreAfterCombat(false)
                Mock.FireEvent("PLAYER_REGEN_DISABLED")
                T.assertTrue(mw.IsCollapsed(), "auto-collapses again on combat")
                Mock.FireEvent("PLAYER_REGEN_ENABLED")
                T.assertTrue(mw.IsCollapsed(), "stays collapsed when restoreAfterCombat is off")

                -- Already manually collapsed before combat is not auto-expanded when restoreAfterCombat is on
                ns.Store.SetRestoreAfterCombat(true)
                Mock.FireEvent("PLAYER_REGEN_DISABLED")
                Mock.FireEvent("PLAYER_REGEN_ENABLED")
                T.assertTrue(mw.IsCollapsed(), "remains collapsed if it was already collapsed before combat")
            end,
        },
        {
            name = "Collapsible chat sidebar hides sidebar, expands conversation pane, persists state, and shows other-thread unread badge",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperFull()
                Mock.FireEvent("ADDON_LOADED", "Yapper")
                Mock.FireEvent("PLAYER_LOGIN")

                local mw = ns.UI.MainWindow
                local cw = ns.UI.ChatWindow
                local ui = ns._ChatUI.ui
                mw.Show("chat")

                T.assertFalse(cw.IsSidebarCollapsed(), "sidebar starts expanded")
                T.assertTrue(ui.sidebarWrap:IsShown(), "sidebar frame is shown")
                T.assertEqual(ui.sidebarToggleBtn._label:GetText(), "<", "expanded toggle button shows <")

                -- Collapse sidebar via toggle button click
                local onClick = ui.sidebarToggleBtn:GetScript("OnClick")
                onClick(ui.sidebarToggleBtn, "LeftButton")
                T.assertTrue(cw.IsSidebarCollapsed(), "sidebar marked collapsed")
                T.assertTrue(ns.Store.GetChatSidebarCollapsed(), "collapsed state persisted in Store")
                T.assertFalse(ui.sidebarWrap:IsShown(), "sidebar frame hidden")
                T.assertEqual(ui.sidebarToggleBtn._label:GetText(), ">", "collapsed toggle button shows > when no other unreads")

                -- Incoming unread messages update the collapsed toggle button without leaking border textures
                local initialBorders = ui.sidebarToggleBtn._borders
                ns._ChatUI.state.activeThreadId = "channel:General"
                ns.Store.RecordMessage("ping!", "Alice-Camelot", "Whisper", "Whisper", "Player-1001-0000A111", 9001)
                cw.OnNewMessage("dm:Alice-Camelot", false, "ping!")
                T.assertContains(ui.sidebarToggleBtn._label:GetText(), ">", "collapsed toggle button keeps expand chevron")
                T.assertContains(ui.sidebarToggleBtn._label:GetText(), "1", "collapsed toggle button shows unread count for other thread")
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
                T.assertEqual(ui.sidebarToggleBtn._label:GetText(), "<", "expanded toggle button returns to <")
            end,
        },
    })
end
