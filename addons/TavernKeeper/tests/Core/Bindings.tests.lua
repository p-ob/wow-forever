---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Core/Bindings", {
        {
            name = "Registers BINDING_HEADER/NAME globals and matches every entry in src/Bindings.xml",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                Mock.LoadModule("addons/TavernKeeper/src/Core/Bindings.lua", "TavernKeeper", ns)

                T.assertEqual(_G["BINDING_HEADER_TAVERNKEEPER"], "TavernKeeper", "registers BINDING_HEADER_TAVERNKEEPER")
                T.assertEqual(_G["BINDING_NAME_TAVERNKEEPER_TOGGLE_WINDOW"], "Toggle TavernKeeper Window", "toggle window label")
                T.assertEqual(_G["BINDING_NAME_TAVERNKEEPER_TOGGLE_COLLAPSE"], "Minimize / Expand TavernKeeper", "toggle collapse label")
                T.assertEqual(_G["BINDING_NAME_TAVERNKEEPER_OPEN_CHAT"], "Open Chat", "open chat label")
                T.assertEqual(_G["BINDING_NAME_TAVERNKEEPER_OPEN_SOCIAL"], "Open Social", "open social label")
                T.assertEqual(_G["BINDING_NAME_TAVERNKEEPER_OPEN_ANALYTICS"], "Open Analytics", "open analytics label")
                T.assertEqual(_G["BINDING_NAME_TAVERNKEEPER_NEXT_UNREAD"], "Jump to Next Unread Thread", "next unread label")

                -- Verify src/Bindings.xml entries align with registered globals and compile as Lua 5.1
                local f = assert(io.open("addons/TavernKeeper/src/Bindings.xml", "r"), "Bindings.xml exists")
                local xml = f:read("*a")
                f:close()

                local count = 0
                for attrs, body in xml:gmatch("<Binding%s+([^>]+)>(.-)</Binding>") do
                    count = count + 1
                    local name = attrs:match('name="([^"]+)"')
                    local category = attrs:match('category="([^"]+)"')
                    local header = attrs:match('header="([^"]+)"')
                    T.assertNotNil(name, "binding has name attribute")
                    T.assertEqual(category, "TavernKeeper", "binding " .. tostring(name) .. " uses TavernKeeper category")
                    T.assertNotNil(_G["BINDING_NAME_" .. name], "BINDING_NAME_" .. name .. " is defined")
                    if header then
                        T.assertNotNil(_G["BINDING_HEADER_" .. header], "BINDING_HEADER_" .. header .. " is defined")
                    end
                    local chunk, err = loadstring(body)
                    T.assertNotNil(chunk, "binding " .. name .. " Lua snippet compiles: " .. tostring(err))
                    -- Safe to execute even before ns.UI is initialized
                    chunk()
                end
                T.assertEqual(count, 6, "Bindings.xml defines all 6 TavernKeeper bindings")
            end,
        },
        {
            name = "Binding entrypoints route to MainWindow and ChatWindow handlers accurately",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                local calls = {
                    toggle = 0,
                    collapse = 0,
                    tabs = {},
                    nextUnread = 0,
                }
                ns.UI = {
                    MainWindow = {
                        Toggle = function() calls.toggle = calls.toggle + 1 end,
                        ToggleCollapse = function() calls.collapse = calls.collapse + 1 end,
                        ToggleTab = function(tab) table.insert(calls.tabs, tab) end,
                    },
                    ChatWindow = {
                        JumpToNextUnread = function()
                            calls.nextUnread = calls.nextUnread + 1
                            return true, "dm:alice-camelot"
                        end,
                    },
                }

                Mock.LoadModule("addons/TavernKeeper/src/Core/Bindings.lua", "TavernKeeper", ns)

                _G["TavernKeeper_ToggleWindow"]()
                _G["TavernKeeper_ToggleCollapse"]()
                _G["TavernKeeper_OpenChat"]()
                _G["TavernKeeper_OpenSocial"]()
                _G["TavernKeeper_OpenAnalytics"]()
                local jumped, tid = _G["TavernKeeper_JumpToNextUnread"]()

                T.assertEqual(calls.toggle, 1, "TavernKeeper_ToggleWindow calls MainWindow.Toggle")
                T.assertEqual(calls.collapse, 1, "TavernKeeper_ToggleCollapse calls MainWindow.ToggleCollapse")
                T.assertEqual(calls.tabs[1], "chat", "TavernKeeper_OpenChat toggles chat tab")
                T.assertEqual(calls.tabs[2], "social", "TavernKeeper_OpenSocial toggles social tab")
                T.assertEqual(calls.tabs[3], "analytics", "TavernKeeper_OpenAnalytics toggles analytics tab")
                T.assertEqual(calls.nextUnread, 1, "TavernKeeper_JumpToNextUnread calls ChatWindow.JumpToNextUnread")
                T.assertTrue(jumped, "returns jumped=true")
                T.assertEqual(tid, "dm:alice-camelot", "returns jumped threadId")
            end,
        },
        {
            name = "All keybindings work safely during combat lockdown without protected override mutations",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperFull()
                Mock.FireEvent("ADDON_LOADED", "TavernKeeper")
                Mock.FireEvent("PLAYER_LOGIN")
                Mock.FireEvent("PLAYER_ENTERING_WORLD", true, false)
                Mock.FlushTimers()

                -- Start hidden and enter combat lockdown
                ns.UI.MainWindow.Hide()
                T.assertFalse(ns.UI.MainWindow.IsShown(), "starts hidden")

                local overrideCalls = 0
                Mock.Stub("InCombatLockdown", function() return true end)
                Mock.Stub("SetOverrideBindingClick", function() overrideCalls = overrideCalls + 1 end)
                Mock.Stub("ClearOverrideBindings", function() overrideCalls = overrideCalls + 1 end)

                -- Toggle open / collapse / expand / tab switches during combat
                _G["TavernKeeper_ToggleWindow"]()
                T.assertTrue(ns.UI.MainWindow.IsShown(), "TavernKeeper_ToggleWindow opens in combat")

                _G["TavernKeeper_ToggleCollapse"]()
                T.assertTrue(ns.UI.MainWindow.IsCollapsed(), "TavernKeeper_ToggleCollapse minimizes in combat")

                _G["TavernKeeper_ToggleCollapse"]()
                T.assertFalse(ns.UI.MainWindow.IsCollapsed(), "TavernKeeper_ToggleCollapse expands in combat")

                _G["TavernKeeper_OpenSocial"]()
                T.assertEqual(ns.UI.MainWindow.GetActiveTab(), "social", "TavernKeeper_OpenSocial switches to social in combat")

                _G["TavernKeeper_OpenAnalytics"]()
                T.assertEqual(ns.UI.MainWindow.GetActiveTab(), "analytics", "TavernKeeper_OpenAnalytics switches to analytics in combat")

                _G["TavernKeeper_OpenChat"]()
                T.assertEqual(ns.UI.MainWindow.GetActiveTab(), "chat", "TavernKeeper_OpenChat switches to chat in combat")

                -- Pressing OpenChat again while already on Chat hides window
                _G["TavernKeeper_OpenChat"]()
                T.assertFalse(ns.UI.MainWindow.IsShown(), "TavernKeeper_OpenChat hides when already viewing chat")

                T.assertEqual(overrideCalls, 0, "no protected override binding APIs called during combat lockdown")
            end,
        },
        {
            name = "JumpToNextUnread prioritizes DMs, Party, then Channels, excludes muted/trimmed entries, and resets party subtab to chat",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperFull()
                Mock.FireEvent("ADDON_LOADED", "TavernKeeper")
                Mock.FireEvent("PLAYER_LOGIN")
                Mock.FireEvent("PLAYER_ENTERING_WORLD", true, false)
                Mock.FlushTimers()

                -- Create a real active party so Store.GetPartyById resolves it
                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                Mock.FireEvent("GROUP_JOINED", 1, "Party-BIND-1")
                Mock.FlushTimers()
                local activeParty = ns.Store.GetActiveParty()
                T.assertNotNil(activeParty, "active party created")
                local partyTid = "party:" .. activeParty.id

                -- Start hidden on "all" thread while in combat
                ns._ChatUI.SelectThread("all")
                ns.UI.MainWindow.Hide()
                Mock.Stub("InCombatLockdown", function() return true end)

                -- Seed unread counts across thread types + a muted channel + a trimmed/nonexistent party
                ns.Store.ToggleChatChannelMuted("Trade")
                ns.Store.IncrementUnread("channel:Trade")
                ns.Store.IncrementUnread("party:Trimmed-Ghost")
                ns.Store.IncrementUnread("channel:General")
                ns.Store.IncrementUnread(partyTid)
                ns.Store.IncrementUnread("dm:elara-camelot")
                ns.Store.IncrementUnread("bnet:friend#1234")

                local ordered = ns.Store.GetUnreadThreads()
                T.assertEqual(#ordered, 4, "GetUnreadThreads excludes muted Trade channel and nonexistent party")
                T.assertEqual(ordered[1], "bnet:friend#1234", "priority 1: bnet DM")
                T.assertEqual(ordered[2], "dm:elara-camelot", "priority 1: char DM")
                T.assertEqual(ordered[3], partyTid, "priority 2: live party")
                T.assertEqual(ordered[4], "channel:General", "priority 3: channel")

                -- First jump opens TavernKeeper to bnet DM and must NOT clear other unreads via All Chat OnActivate
                local ok1, tid1 = _G["TavernKeeper_JumpToNextUnread"]()
                T.assertTrue(ok1, "first jump succeeded")
                T.assertEqual(tid1, "bnet:friend#1234", "jumped to bnet DM first")
                T.assertTrue(ns.UI.MainWindow.IsShown(), "MainWindow opened")
                T.assertEqual(ns.UI.MainWindow.GetActiveTab(), "chat", "opened to chat tab")
                T.assertEqual(ns._ChatUI.state.activeThreadId, "bnet:friend#1234", "selected bnet DM")
                T.assertEqual(ns.Store.GetUnread("bnet:friend#1234"), 0, "cleared bnet DM unread")
                T.assertEqual(ns.Store.GetUnread("dm:elara-camelot"), 1, "preserved char DM unread")
                T.assertEqual(ns.Store.GetUnread(partyTid), 1, "preserved party unread")
                T.assertEqual(ns.Store.GetUnread("channel:General"), 1, "preserved General unread")

                -- Subsequent jumps step cleanly through remaining unread threads
                local ok2, tid2 = _G["TavernKeeper_JumpToNextUnread"]()
                T.assertTrue(ok2, "second jump succeeded")
                T.assertEqual(tid2, "dm:elara-camelot", "jumped to char DM")

                local ok3, tid3 = _G["TavernKeeper_JumpToNextUnread"]()
                T.assertTrue(ok3, "third jump succeeded")
                T.assertEqual(tid3, partyTid, "jumped to live party")

                local ok4, tid4 = _G["TavernKeeper_JumpToNextUnread"]()
                T.assertTrue(ok4, "fourth jump succeeded")
                T.assertEqual(tid4, "channel:General", "jumped to General")

                -- When only muted/stale unreads remain, returns false cleanly
                local ok5, tid5 = _G["TavernKeeper_JumpToNextUnread"]()
                T.assertFalse(ok5, "returns false when no valid unread threads remain")
                T.assertNil(tid5, "returns nil threadId when nothing valid is unread")

                -- If active thread AND another thread are both unread while visible, prefers the other thread
                ns.Store.IncrementUnread("channel:General")
                ns.Store.IncrementUnread("channel:LFG")
                local ok6, tid6 = _G["TavernKeeper_JumpToNextUnread"]()
                T.assertTrue(ok6, "jumped to other unread thread")
                T.assertEqual(tid6, "channel:LFG", "skipped already-active channel:General in favor of channel:LFG")

                -- If current party is open on Roster sub-tab while hidden and receives unread messages,
                -- JumpToNextUnread switches partySubTab back to "chat" to reveal the messages
                ns.Store.ClearAllUnread()
                ns.UI.ChatWindow.OpenParty(activeParty.id, "roster")
                T.assertEqual(ns._ChatUI.state.partySubTab, "roster", "party viewing roster subtab")
                ns.UI.MainWindow.Hide()
                ns.Store.IncrementUnread(partyTid)
                local ok7, tid7 = _G["TavernKeeper_JumpToNextUnread"]()
                T.assertTrue(ok7, "jumped back to current party")
                T.assertEqual(tid7, partyTid, "targeted active party thread")
                T.assertEqual(ns._ChatUI.state.partySubTab, "chat", "switched party subtab from roster back to chat")
                T.assertEqual(ns.Store.GetUnread(partyTid), 0, "cleared party unread")
            end,
        },
    })
end
