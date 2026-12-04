---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("UI/Widgets", {
        {
            name = "CreateComposeHistory deduplicates, caps size, steps up/down, and restores stashed draft",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                Mock.LoadModule("addons/Yapper/src/UI/Widgets.lua", "Yapper", ns)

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
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()
                Mock.LoadModule("addons/Yapper/src/UI/Widgets.lua", "Yapper", ns)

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
    })
end
