---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("UI/Widgets", {
        {
            name = "CreateComposeHistory deduplicates, caps size, steps up/down, and restores stashed draft",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                Mock.LoadModule("addons/Squawker/src/UI/Widgets.lua", "Squawker", ns)

                local hist = ns.Widgets.CreateComposeHistory(2)
                local txt, changed = hist:Step(-1, "draft")
                T.assertFalse(changed, "empty history does not change input")
                T.assertNil(txt, "nil text when unchanged")

                hist:Push("   ") -- ignored
                hist:Push("first")
                hist:Push("first") -- consecutive duplicate ignored
                hist:Push("second")
                hist:Push("third") -- evicts "first" due to maxItems=2

                txt, changed = hist:Step(-1, "my draft")
                T.assertTrue(changed, "step up 1")
                T.assertEqual(txt, "third", "most recent entry")

                txt, changed = hist:Step(-1, txt)
                T.assertTrue(changed, "step up 2")
                T.assertEqual(txt, "second", "older entry")

                -- Stepping past oldest clamps cleanly at the oldest entry
                local txtAtTop = hist:Step(-1, txt)
                T.assertEqual(txtAtTop, "second", "clamped at oldest entry")

                txt, changed = hist:Step(1, txt)
                T.assertTrue(changed, "step down 1")
                T.assertEqual(txt, "third", "step down back to newest")

                txt, changed = hist:Step(1, txt)
                T.assertTrue(changed, "step down 2")
                T.assertEqual(txt, "my draft", "step down past newest restores stashed draft")
            end,
        },
        {
            name = "Buttons and tabs trigger UI interaction sounds unless explicitly disabled",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()
                Mock.LoadModule("addons/Squawker/src/UI/Widgets.lua", "Squawker", ns)

                local played = {}
                _G.PlaySound = function(soundId, channel)
                    table.insert(played, { id = soundId, channel = channel })
                end
                _G.SOUNDKIT = nil

                local parent = CreateFrame("Frame", nil, UIParent)
                local clicked = 0
                local actionBtn = ns.Widgets.CreateActionButton(parent, "Go", function()
                    clicked = clicked + 1
                end)
                actionBtn:GetScript("OnClick")(actionBtn)
                T.assertEqual(clicked, 1, "action button callback ran")
                T.assertEqual(#played, 1, "action button played default click sound")
                T.assertEqual(played[1].id, ns.UISounds.click.fallbackId, "used click sound")

                local tabBtn = ns.Widgets.CreateTabButton(parent, "Chat", function()
                    clicked = clicked + 1
                end)
                tabBtn:GetScript("OnClick")(tabBtn)
                T.assertEqual(#played, 2, "tab button played tab sound")
                T.assertEqual(played[2].id, ns.UISounds.tab.fallbackId, "used tab sound")

                local silentTab = ns.Widgets.CreateTabButton(parent, "QuietTab", function()
                    clicked = clicked + 1
                end, { sound = false })
                silentTab:GetScript("OnClick")(silentTab)
                T.assertEqual(clicked, 3, "silent tab callback still ran")
                T.assertEqual(#played, 2, "opts.sound = false suppressed tab sound")

                local silentBtn = ns.Widgets.CreateActionButton(parent, "Quiet", function()
                    clicked = clicked + 1
                end, false)
                silentBtn:GetScript("OnClick")(silentBtn)
                T.assertEqual(clicked, 4, "silent button callback still ran")
                T.assertEqual(#played, 2, "sound = false suppressed click sound")

                local closeBtn = ns.Widgets.CreateCloseButton(parent, function()
                    clicked = clicked + 1
                end)
                closeBtn:GetScript("OnClick")(closeBtn)
                T.assertEqual(clicked, 5, "close button callback ran")
                T.assertEqual(#played, 2, "close button defaults to silent to avoid double-triggering with window Hide")

                _G.PlaySound = nil
            end,
        },
        {
            name = "Select/context menu intercepts mouse wheel and closes when scrolling outside or scrolling a scroll pane",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()
                Mock.LoadModule("addons/Squawker/src/UI/Widgets.lua", "Squawker", ns)

                local anchor = CreateFrame("Button", nil, UIParent)
                ns.Widgets.ShowSelectMenu("Filter Display Mode", {
                    { value = "collapse", label = "Collapse" },
                    { value = "dim", label = "Dim" },
                }, "collapse", function() end, { anchor = anchor })

                T.assertTrue(ns.Widgets.IsContextMenuShown(), "menu is shown")
                local catcher = _G["SquawkerContextMenuCatcher"]
                local menuFrame = _G["SquawkerContextMenuFrame"]
                T.assertNotNil(catcher, "catcher created")
                T.assertNotNil(menuFrame, "menu frame created")

                -- Scrolling directly over the menu frame consumes wheel without closing it
                local menuWheel = menuFrame:GetScript("OnMouseWheel")
                T.assertNotNil(menuWheel, "menu frame intercepts mouse wheel")
                menuWheel(menuFrame, -1)
                T.assertTrue(ns.Widgets.IsContextMenuShown(), "scrolling over menu keeps it open")

                -- Scrolling outside the menu (on the catcher) dismisses it
                local catcherWheel = catcher:GetScript("OnMouseWheel")
                T.assertNotNil(catcherWheel, "catcher intercepts mouse wheel")
                catcherWheel(catcher, -1)
                T.assertFalse(ns.Widgets.IsContextMenuShown(), "scrolling outside closes menu")

                -- Scrolling a ScrollPane also closes an open menu
                local paneParent = CreateFrame("Frame", nil, UIParent)
                local scroll, _, _, updateScroll = ns.Widgets.CreateScrollPane(paneParent)
                updateScroll(600)
                ns.Widgets.ShowSelectMenu("Filter Display Mode", {
                    { value = "collapse", label = "Collapse" },
                }, "collapse", function() end, { anchor = anchor })
                T.assertTrue(ns.Widgets.IsContextMenuShown(), "menu re-opened")
                scroll:GetScript("OnMouseWheel")(scroll, -1)
                T.assertFalse(ns.Widgets.IsContextMenuShown(), "scrolling a scroll pane closes menu")
            end,
        },
        {
            name = "GetMeasuredWidth/Height fall back cleanly on zero or nil dimensions and UpdateScrollbar guards zero height",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()
                Mock.LoadModule("addons/Squawker/src/UI/Widgets.lua", "Squawker", ns)

                local zeroFrame = CreateFrame("Frame", nil, UIParent)
                zeroFrame:SetSize(0, 0)
                T.assertEqual(ns.Widgets.GetMeasuredWidth(zeroFrame, 340), 340, "0 width falls back to default")
                T.assertEqual(ns.Widgets.GetMeasuredHeight(zeroFrame, 280), 280, "0 height falls back to default")
                T.assertEqual(ns.Widgets.GetMeasuredWidth(nil, 340), 340, "nil frame falls back to default")

                zeroFrame:SetSize(512, 400)
                T.assertEqual(ns.Widgets.GetMeasuredWidth(zeroFrame, 340), 512, "positive width returned")
                T.assertEqual(ns.Widgets.GetMeasuredHeight(zeroFrame, 280), 400, "positive height returned")

                -- UpdateScrollbar should not throw or set negative offset when track height is 0
                local parent = CreateFrame("Frame", nil, UIParent)
                local track = ns.Widgets.CreateScrollbar(parent, 6, function() end)
                track:SetHeight(0)
                ns.Widgets.UpdateScrollbar(track, 200, 600, 100)
                T.assertTrue(track:IsShown(), "track shown when scrollable")
            end,
        },
        {
            name = "Shared sidebar helpers compute adaptive width, clamped font size, and pill badges consistently",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()
                Mock.LoadModule("addons/Squawker/src/UI/Widgets.lua", "Squawker", ns)

                T.assertEqual(ns.Widgets.ComputeHorizontalSidebarWidth(540), ns.Layout.CHAT_SIDEBAR_WIDTH, "standard width uses base sidebar width")
                T.assertEqual(ns.Widgets.ComputeHorizontalSidebarWidth(1000), 200, "wide window scales sidebar to 20%")
                T.assertEqual(ns.Widgets.ComputeHorizontalSidebarWidth(1600), ns.Layout.CHAT_SIDEBAR_MAX_WIDTH, "very wide window clamps to max sidebar width")

                ns.Store.SetChatFontSize(12)
                T.assertEqual(ns.Widgets.GetSidebarFontSize(), 11, "12pt chat font yields 11pt sidebar font")
                ns.Store.SetChatFontSize(18)
                T.assertEqual(ns.Widgets.GetSidebarFontSize(), 14, "large chat font clamps sidebar font to 14pt")

                local badgeFrame = CreateFrame("Frame", nil, UIParent)
                local badgeBg = badgeFrame:CreateTexture(nil, "BACKGROUND")
                local badgeText = badgeFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                ns.Widgets.ApplySidebarPillBadge(badgeFrame, badgeBg, badgeText, 5, "channel")
                T.assertEqual(badgeText:GetText(), "5", "normal count renders directly")
                ns.Widgets.ApplySidebarPillBadge(badgeFrame, badgeBg, badgeText, 120, "channel")
                T.assertEqual(badgeText:GetText(), "99+", "counts over 99 cap at 99+")
            end,
        },
        {
            name = "AttachChatHyperlinks invokes HookScript callbacks and cleans up separate custom tooltips on leave",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                local enterCalls, leaveCalls, itemRefCalls = {}, {}, {}
                local origDCF = _G.DEFAULT_CHAT_FRAME
                local origSetItemRef = _G.SetItemRef
                local origTooltip = _G.GameTooltip
                local origHookSecure = _G.hooksecurefunc
                local gameTooltipShown = false
                local customTooltipShown = false

                _G.GameTooltip = {
                    SetOwner = function() end,
                    AddLine = function() end,
                    Show = function() gameTooltipShown = true end,
                    Hide = function() gameTooltipShown = false end,
                    IsShown = function() return gameTooltipShown end,
                }
                _G.hooksecurefunc = function(tbl, key, fn)
                    if type(tbl) == "table" and type(tbl[key]) == "function" then
                        local prev = tbl[key]
                        tbl[key] = function(...)
                            prev(...)
                            fn(...)
                        end
                    end
                end

                -- Simulate a Blizzard ChatFrame whose GetScript returns ONLY the primary handler,
                -- NOT callbacks appended via HookScript (matching WoW's real C engine behavior).
                local primaryScripts = {
                    OnHyperlinkEnter = function() end,
                    OnHyperlinkLeave = function() end,
                }
                local hookedScripts = { OnHyperlinkEnter = {}, OnHyperlinkLeave = {} }
                _G.DEFAULT_CHAT_FRAME = {
                    GetScript = function(_, name)
                        return primaryScripts[name]
                    end,
                    HookScript = function(_, name, fn)
                        hookedScripts[name][#hookedScripts[name] + 1] = fn
                    end,
                }
                _G.SetItemRef = function(linkData, link, button)
                    itemRefCalls[#itemRefCalls + 1] = { linkData = linkData, link = link, button = button }
                end

                -- Load Widgets AFTER DEFAULT_CHAT_FRAME exists so it installs its HookScript capture,
                -- then have a third-party addon register via HookScript (like Azerotchi does on PLAYER_LOGIN).
                Mock.LoadModule("addons/Squawker/src/UI/Widgets.lua", "Squawker", ns)

                _G.DEFAULT_CHAT_FRAME:HookScript("OnHyperlinkEnter", function(owner, linkData, link)
                    enterCalls[#enterCalls + 1] = { owner = owner, linkData = linkData, link = link }
                    -- Show a separate custom tooltip (leaving GameTooltip hidden)
                    customTooltipShown = true
                end)
                _G.DEFAULT_CHAT_FRAME:HookScript("OnHyperlinkLeave", function(owner, linkData)
                    leaveCalls[#leaveCalls + 1] = { owner = owner, linkData = linkData }
                    customTooltipShown = false
                end)

                local row = CreateFrame("Frame", nil, UIParent)
                ns.Widgets.AttachChatHyperlinks(row)

                local linkData = "addon:Azerotchi:milestone:hitchhiker"
                local fullLink = "|cff1eff00|H" .. linkData .. "|h[Don't Panic]|h|r"
                row:GetScript("OnHyperlinkEnter")(row, linkData, fullLink)
                T.assertEqual(#enterCalls, 1, "invoked HookScript OnHyperlinkEnter callback even when GetScript only returns primary")
                T.assertEqual(enterCalls[1].owner, row, "passed Squawker row as tooltip anchor owner")
                T.assertEqual(enterCalls[1].linkData, linkData, "forwarded linkData intact")
                T.assertTrue(customTooltipShown, "custom non-GameTooltip tooltip is shown")
                T.assertFalse(gameTooltipShown, "GameTooltip remained hidden")

                row:GetScript("OnHyperlinkLeave")(row, linkData, fullLink)
                T.assertEqual(#leaveCalls, 1, "delegated OnHyperlinkLeave still fires when GameTooltip was hidden")
                T.assertFalse(customTooltipShown, "custom tooltip cleaned up on leave")

                row:GetScript("OnHyperlinkClick")(row, linkData, fullLink, "LeftButton")
                T.assertEqual(#itemRefCalls, 1, "custom addon hyperlink click forwards to SetItemRef")
                T.assertEqual(itemRefCalls[1].linkData, linkData, "SetItemRef received addon linkData")

                _G.DEFAULT_CHAT_FRAME = origDCF
                _G.SetItemRef = origSetItemRef
                _G.GameTooltip = origTooltip
                _G.hooksecurefunc = origHookSecure
            end,
        },
    })
end
