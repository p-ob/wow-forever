---@diagnostic disable: undefined-global, undefined-field, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("POBUI", {
        {
            name = "Theme and Widgets populate global POBUI table and respect version guards",
            fn = function()
                Mock.Reset()
                _G.POBUI = nil

                Mock.LoadModule("libs/POBUI/Theme.lua", "TestAddonA", {})
                Mock.LoadModule("libs/POBUI/Widgets.lua", "TestAddonA", {})

                T.assertNotNil(_G.POBUI, "global POBUI table created")
                T.assertNotNil(_G.POBUI.Theme, "POBUI.Theme populated")
                T.assertNotNil(_G.POBUI.Widgets, "POBUI.Widgets populated")
                T.assertEqual(_G.POBUI.Theme.PANEL_BG_TEXTURE, "Interface\\FrameGeneral\\UI-Background-Rock", "rock backdrop texture")
                T.assertEqual(_G.POBUI.Theme.HEADER_BG_TEXTURE, "Interface\\FrameGeneral\\UI-Background-Marble", "marble header texture")

                -- Simulate a newer version already loaded: loading Theme/Widgets again must not overwrite it.
                local themeRef = _G.POBUI.Theme
                local widgetsRef = _G.POBUI.Widgets
                _G.POBUI._themeVersion = 999
                _G.POBUI._widgetsVersion = 999
                themeRef.PANEL_BG_TEXTURE = "CustomNewerTexture"
                widgetsRef._sentinel = "newer"

                Mock.LoadModule("libs/POBUI/Theme.lua", "TestAddonB", {})
                Mock.LoadModule("libs/POBUI/Widgets.lua", "TestAddonB", {})

                T.assertEqual(_G.POBUI.Theme, themeRef, "Theme table reference preserved")
                T.assertEqual(_G.POBUI.Widgets, widgetsRef, "Widgets table reference preserved")
                T.assertEqual(_G.POBUI.Theme.PANEL_BG_TEXTURE, "CustomNewerTexture", "newer Theme version not overwritten")
                T.assertEqual(_G.POBUI.Widgets._sentinel, "newer", "newer Widgets version not overwritten")

                -- Simulate an older version loaded first: loading current version upgrades in-place
                -- while preserving both top-level and nested table identities.
                local panelBgRef = _G.POBUI.Theme.PANEL_BG
                local soundsRef = _G.POBUI.Theme.UI_SOUNDS
                panelBgRef[1] = 0.01
                _G.POBUI._themeVersion = 0
                Mock.LoadModule("libs/POBUI/Theme.lua", "TestAddonC", {})
                T.assertEqual(_G.POBUI.Theme, themeRef, "in-place upgrade preserves Theme reference")
                T.assertEqual(_G.POBUI.Theme.PANEL_BG, panelBgRef, "in-place upgrade preserves nested palette table identity")
                T.assertEqual(_G.POBUI.Theme.UI_SOUNDS, soundsRef, "in-place upgrade preserves nested UI_SOUNDS table identity")
                T.assertEqual(panelBgRef[1], 0.18, "in-place upgrade updates nested palette values")
                T.assertEqual(_G.POBUI.Theme.PANEL_BG_TEXTURE, "Interface\\FrameGeneral\\UI-Background-Rock", "older Theme upgraded")
            end,
        },
        {
            name = "Window chrome, buttons, tabs, search box, copy dialog, and context menu work cleanly",
            fn = function()
                Mock.Reset()
                _G.POBUI = nil
                Mock.LoadModule("libs/POBUI/Theme.lua", "TestAddon", {})
                Mock.LoadModule("libs/POBUI/Widgets.lua", "TestAddon", {})

                local W = _G.POBUI.Widgets
                local frame = W.CreateWowFrame("POBUITestWindow", UIParent)
                T.assertNotNil(frame, "CreateWowFrame returns frame")

                local closed = 0
                local header = W.CreateWindowHeader(frame, {
                    title = "Test Window",
                    icon = "Interface\\Icons\\INV_Misc_QuestionMark",
                    summary = true,
                    onClose = function() closed = closed + 1 end,
                })
                T.assertEqual(header._title:GetText(), "Test Window", "header title set")
                T.assertNotNil(header._icon, "header icon created")
                T.assertNotNil(header._summary, "header summary created")
                T.assertNotNil(header._closeBtn, "header close button created")
                header._closeBtn:GetScript("OnClick")(header._closeBtn)
                T.assertEqual(closed, 1, "close button invokes onClose")

                -- RegisterEscClosable deduplicates
                _G.UISpecialFrames = {}
                W.RegisterEscClosable("POBUITestWindow")
                W.RegisterEscClosable("POBUITestWindow")
                T.assertEqual(#_G.UISpecialFrames, 1, "UISpecialFrames deduplicated")

                -- Styled button & dropdown button play click sound by default (and honor sound = false)
                local played = {}
                _G.PlaySound = function(soundId)
                    table.insert(played, soundId)
                end
                _G.SOUNDKIT = nil

                local clicked = 0
                local btn = W.CreateStyledButton(frame, "Click Me", 80, 22, function() clicked = clicked + 1 end)
                T.assertEqual(btn._label:GetText(), "Click Me", "styled button label")
                btn:GetScript("OnClick")(btn)
                T.assertEqual(clicked, 1, "styled button click fires")
                T.assertEqual(#played, 1, "styled button plays default click sound")
                T.assertEqual(played[1], _G.POBUI.Theme.UI_SOUNDS.click.fallbackId, "uses click sound")

                local drop = W.CreateDropdownButton(frame, 120, function() clicked = clicked + 1 end, { label = "All" })
                T.assertNotNil(drop._chevron, "dropdown button attaches chevron")
                T.assertEqual(drop._label:GetText(), "All", "dropdown button label")
                drop:GetScript("OnClick")(drop)
                T.assertEqual(#played, 2, "dropdown button plays default click sound")

                local quietBtn = W.CreateStyledButton(frame, "Quiet", 60, 22, function() clicked = clicked + 1 end, { sound = false })
                quietBtn:GetScript("OnClick")(quietBtn)
                T.assertEqual(#played, 2, "opts.sound = false suppresses click sound")
                _G.PlaySound = nil

                -- Tab button active state
                local tab = W.CreateTabButton(frame, "Overview", function() end, { sound = false })
                T.assertFalse(tab._isActive, "tab starts inactive")
                W.SetTabActive(tab, true, "Overview (3)")
                T.assertTrue(tab._isActive, "tab marked active")
                T.assertEqual(tab._label:GetText(), "Overview (3)", "tab label updated")

                -- Search box
                local lastQuery = nil
                local search = W.CreateSearchBox(frame, "Find...", function(text) lastQuery = text end, 0)
                search.editBox:SetText("copper")
                search.editBox:GetScript("OnTextChanged")(search.editBox)
                T.assertEqual(lastQuery, "copper", "search box delivers query")
                search:Clear()
                T.assertEqual(search:GetText(), "", "search box clears")

                -- Copy dialog
                local copyDlg = W.CreateCopyDialog({ name = "POBUITestCopyDialog", playSound = function() end })
                copyDlg.Show("https://example.com", "Copy URL")
                T.assertNotNil(_G["POBUITestCopyDialog"], "copy dialog frame created")
                T.assertTrue(_G["POBUITestCopyDialog"]:IsShown(), "copy dialog shown")
                copyDlg.Hide()
                T.assertFalse(_G["POBUITestCopyDialog"]:IsShown(), "copy dialog hidden")

                -- Context menu controller
                local selected = nil
                local menu = W.CreateContextMenuController({ namePrefix = "POBUITestMenu", playSound = function() end })
                menu.ShowSelect("Pick One", {
                    { value = "a", label = "Alpha" },
                    { value = "b", label = "Beta" },
                }, "a", function(val) selected = val end)
                T.assertTrue(menu.IsShown("Pick One"), "context menu shown with title")
                menu.Hide()
                T.assertFalse(menu.IsShown(), "context menu hidden")
                T.assertNil(selected, "nothing selected on hide")
            end,
        },
        {
            name = "runner isolates _G and package.loaded from sibling test files",
            fn = function()
                T.assertNil(_G.__POB_RUNNER_ISOLATION_SENTINEL, "global leaked by previous test file was cleared")
                T.assertNil(package.loaded["__pob_runner_isolation_mod"], "package.loaded leaked by previous test file was cleared")
            end,
        },
    })
end
