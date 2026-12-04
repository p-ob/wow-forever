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
    })
end
