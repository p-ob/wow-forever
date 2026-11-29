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
    })
end
