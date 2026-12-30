---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

---Simulates physical focus gain on an EditBox (setting _focused and firing OnEditFocusGained).
---@param eb table
local function focusBox(eb)
    eb:SetFocus()
    local fn = eb:GetScript("OnEditFocusGained")
    if fn then
        fn(eb)
    end
end

---Simulates pressing a key down (`OnKeyDown`) and inserting its printable character (`OnTextChanged(self, true)`).
---@param eb table
---@param keyToken string
---@param printableChar? string
local function pressKeyDown(eb, keyToken, printableChar)
    local onKeyDown = eb:GetScript("OnKeyDown")
    if onKeyDown then
        onKeyDown(eb, keyToken)
    end
    if printableChar and eb:HasFocus() then
        eb._text = (eb._text or "") .. printableChar
        eb._cursorPos = #eb._text
        local onTextChanged = eb:GetScript("OnTextChanged")
        if onTextChanged then
            onTextChanged(eb, true)
        end
    end
end

---Simulates OS character auto-repeat (`OnTextChanged(self, true)` while a key remains physically held).
---@param eb table
---@param printableChar string
local function repeatChar(eb, printableChar)
    if not eb:HasFocus() then
        return
    end
    eb._text = (eb._text or "") .. printableChar
    eb._cursorPos = #eb._text
    local onTextChanged = eb:GetScript("OnTextChanged")
    if onTextChanged then
        onTextChanged(eb, true)
    end
end

---Simulates releasing a physical key (`OnKeyUp`).
---@param eb table
---@param keyToken string
local function releaseKey(eb, keyToken)
    local onKeyUp = eb:GetScript("OnKeyUp")
    if onKeyUp then
        onKeyUp(eb, keyToken)
    end
end

---Simulates a clean normal typing tap of `char` (~0.06s hold).
---@param eb table
---@param char string
local function tapProseChar(eb, char)
    local keyToken = (char == " ") and "SPACE" or char:upper()
    pressKeyDown(eb, keyToken, char)
    Mock.AdvanceTime(0.06, true)
    releaseKey(eb, keyToken)
end

---Types a full string with normal human tap timings (~0.06s hold, 0.02s gap).
---@param eb table
---@param str string
local function typeNormally(eb, str)
    for i = 1, #str do
        tapProseChar(eb, str:sub(i, i))
        Mock.AdvanceTime(0.02, true)
    end
end

return function(T)
    T.suite("Chat/FocusGuard", {
        {
            name = "WorldFrame click, camera look/turn, and idle movement release focus while preserving Shift-click link insertion and autorun typing",
            fn = function()
                Mock.Reset()
                local worldFrame = CreateFrame("Frame", "WorldFrame")
                Mock.Stub("WorldFrame", worldFrame)

                local chatLinkModified = false
                Mock.Stub("IsModifiedClick", function(action)
                    return action == "CHATLINK" and chatLinkModified
                end)

                local ns = Mock.LoadSquawkerChatUI()
                Mock.LoadModule("addons/Squawker/src/Core/Events.lua", "Squawker", ns)
                Mock.FireEvent("ADDON_LOADED", "Squawker")

                T.assertTrue(ns.Store.GetAutoReleaseFocusOnMove(), "autoReleaseFocusOnMove defaults to true")

                local ChatUI = ns._ChatUI
                local pane = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(pane)
                local compose = ChatUI.ui.composeInput
                local search = ns.Widgets.CreateSearchBox(pane, "Filter...", function() end, 0)

                -- 1. Shift-clicking to link an item/quest does NOT drop compose focus
                focusBox(compose)
                chatLinkModified = true
                local onWorldMouseDown = worldFrame:GetScript("OnMouseDown")
                T.assertTrue(type(onWorldMouseDown) == "function", "WorldFrame OnMouseDown hooked")
                onWorldMouseDown(worldFrame, "LeftButton")
                T.assertTrue(compose:HasFocus(), "Shift-click CHATLINK preserves compose focus")
                chatLinkModified = false

                -- 2. Normal click in the 3D world releases focus on compose and search boxes
                onWorldMouseDown(worldFrame, "RightButton")
                T.assertFalse(compose:HasFocus(), "WorldFrame click releases compose focus")

                focusBox(search.editBox)
                onWorldMouseDown(worldFrame, "LeftButton")
                T.assertFalse(search.editBox:HasFocus(), "WorldFrame click releases search input focus")

                -- 3. Camera look / turn events release focus immediately
                focusBox(compose)
                Mock.FireEvent("PLAYER_STARTED_LOOKING")
                T.assertFalse(compose:HasFocus(), "PLAYER_STARTED_LOOKING releases compose focus")

                focusBox(compose)
                Mock.FireEvent("PLAYER_STARTED_TURNING")
                T.assertFalse(compose:HasFocus(), "PLAYER_STARTED_TURNING releases compose focus")

                -- 4. PLAYER_STARTED_MOVING releases idle focus, but preserves focus while actively typing prose (e.g. autorunning)
                focusBox(compose)
                Mock.FireEvent("PLAYER_STARTED_MOVING")
                T.assertFalse(compose:HasFocus(), "PLAYER_STARTED_MOVING releases idle compose focus")

                focusBox(compose)
                typeNormally(compose, "hi")
                Mock.FireEvent("PLAYER_STARTED_MOVING")
                T.assertTrue(compose:HasFocus(), "PLAYER_STARTED_MOVING preserves focus right after prose input")

                Mock.AdvanceTime(1.0, true)
                Mock.FireEvent("PLAYER_STARTED_MOVING")
                T.assertFalse(compose:HasFocus(), "PLAYER_STARTED_MOVING releases focus once prose typing is idle")
            end,
        },
        {
            name = "Mouselook + movement key immediately unfocuses and rewinds without damaging an existing draft",
            fn = function()
                Mock.Reset()
                local mouselooking = false
                local rightDown = false
                Mock.Stub("IsMouselooking", function() return mouselooking end)
                Mock.Stub("IsMouseButtonDown", function(btn) return btn == "RightButton" and rightDown end)

                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI
                local pane = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(pane)
                ChatUI.state.activeThreadId = "channel:General"
                local compose = ChatUI.ui.composeInput

                focusBox(compose)
                typeNormally(compose, "ready")
                T.assertEqual(compose:GetText(), "ready", "draft typed")

                mouselooking = true
                pressKeyDown(compose, "W", "w")
                T.assertFalse(compose:HasFocus(), "mouselook + W unfocuses immediately on first keypress")
                T.assertEqual(compose:GetText(), "ready", "draft preserved without stray 'w'")
                T.assertEqual(ChatUI.state.drafts["channel:General"], "ready", "saved thread draft preserved")

                -- RightMouseButton held works identically
                mouselooking = false
                rightDown = true
                focusBox(compose)
                pressKeyDown(compose, "SPACE", " ")
                T.assertFalse(compose:HasFocus(), "RightButton + SPACE unfocuses immediately")
                T.assertEqual(compose:GetText(), "ready", "draft preserved without stray space")
            end,
        },
        {
            name = "Two-key movement rollover never drops focus, while sustained held movement keys rewind, preserve drafts, and stop typing indicators",
            fn = function()
                Mock.Reset()
                local stoppedCount = 0
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                ns.Typing.NotifyStopped = function()
                    stoppedCount = stoppedCount + 1
                end

                local ChatUI = ns._ChatUI
                local pane = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(pane)
                ChatUI.state.activeThreadId = "channel:General"
                local compose = ChatUI.ui.composeInput

                -- 1. Overlapping W + D keypresses (no sustained single-key hold) never drop focus
                focusBox(compose)
                pressKeyDown(compose, "W", "w")
                Mock.AdvanceTime(0.05, true)
                pressKeyDown(compose, "D", "d")
                Mock.AdvanceTime(0.24, true)
                releaseKey(compose, "W")
                releaseKey(compose, "D")
                T.assertTrue(compose:HasFocus(), "2-key W+D overlap does not trigger chord unfocus")
                T.assertEqual(compose:GetText(), "wd", "'wd' preserved")

                -- 2. Holding a single movement key ('W') past hold threshold unfocuses, rewinds, and stops typing indicator
                compose:SetText("")
                focusBox(compose)
                pressKeyDown(compose, "W", "w")
                Mock.AdvanceTime(0.20, true)
                repeatChar(compose, "w")
                Mock.AdvanceTime(0.28, true)
                T.assertFalse(compose:HasFocus(), "holding W past 450ms unfocuses compose box")
                T.assertEqual(compose:GetText(), "", "accidental 'ww' cleared from compose box")
                T.assertNil(ChatUI.state.drafts["channel:General"], "accidental draft cleared")
                T.assertTrue(ChatUI.ui.composePlaceholder:IsShown(), "placeholder restored after rollback")
                T.assertTrue(stoppedCount >= 1, "typing indicator stopped on auto-release")

                -- 3. Pre-existing draft ending in a movement letter ("wait for mana") + idle pause + held W preserves draft
                focusBox(compose)
                typeNormally(compose, "wait for mana")
                T.assertEqual(compose:GetText(), "wait for mana", "draft ending in 'a' committed")
                Mock.AdvanceTime(1.2, true)

                pressKeyDown(compose, "W", "w")
                Mock.AdvanceTime(0.48, true)
                T.assertFalse(compose:HasFocus(), "held W after idle draft unfocuses")
                T.assertEqual(compose:GetText(), "wait for mana", "only accidental 'w' rewound; 'wait for mana' preserved intact")
                T.assertEqual(ChatUI.state.drafts["channel:General"], "wait for mana", "stored draft preserved intact")
            end,
        },
        {
            name = "Sustained single movement key hold and 4+ auto-repeats unfocus and rewind (including GuildChatTab and Caps Lock without Shift)",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerFull()
                ns.Store.Init()

                local ChatUI = ns._ChatUI
                local pane = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(pane)
                ChatUI.state.activeThreadId = "channel:General"
                local compose = ChatUI.ui.composeInput

                -- 1. Holding W past hold timer (~0.45s) unfocuses and erases 'ww'
                focusBox(compose)
                pressKeyDown(compose, "W", "w")
                Mock.AdvanceTime(0.20, true)
                repeatChar(compose, "w")
                T.assertTrue(compose:HasFocus(), "still focused at 200ms with only 2 repeats")

                Mock.AdvanceTime(0.28, true)
                T.assertFalse(compose:HasFocus(), "holding W past 450ms unfocuses compose box")
                T.assertEqual(compose:GetText(), "", "held 'ww' rewound to empty")

                -- 2. 4+ OS auto-repeats (even with Caps Lock uppercase 'WWWW' when Shift is NOT held)
                Mock.Stub("IsShiftKeyDown", function() return false end)
                focusBox(compose)
                pressKeyDown(compose, "W", "W")
                Mock.AdvanceTime(0.05, true)
                repeatChar(compose, "W")
                Mock.AdvanceTime(0.05, true)
                repeatChar(compose, "W")
                T.assertTrue(compose:HasFocus(), "3 repeats ('WWW') does not unfocus yet")
                Mock.AdvanceTime(0.05, true)
                repeatChar(compose, "W")
                T.assertFalse(compose:HasFocus(), "4th repeat ('WWWW' without Shift) unfocuses")
                T.assertEqual(compose:GetText(), "", "Caps Lock 'WWWW' rewound to empty")

                -- 3. GuildChatTab compose input also rolls back and releases focus
                local guildParent = CreateFrame("Frame", nil, UIParent)
                local mainFrame = CreateFrame("Frame", nil, UIParent)
                ns.UI.GuildChatTab.Mount(guildParent, mainFrame)
                -- Locate GuildChatTab's registered EditBox via current focus
                ---@type any
                local foundGuildBox = nil
                for i = 1, #guildParent._children do
                    local child = guildParent._children[i]
                    if child._children then
                        for j = 1, #child._children do
                            local sub = child._children[j]
                            if sub.editBox then
                                foundGuildBox = sub.editBox
                            end
                        end
                    end
                end
                T.assertTrue(foundGuildBox ~= nil, "GuildChatTab compose EditBox found")
                focusBox(foundGuildBox)
                typeNormally(foundGuildBox, "gg")
                Mock.AdvanceTime(1.0, true)
                pressKeyDown(foundGuildBox, "A", "a")
                Mock.AdvanceTime(0.48, true)
                T.assertFalse(foundGuildBox:HasFocus(), "GuildChatTab compose unfocused on held A key")
                T.assertEqual(foundGuildBox:GetText(), "gg", "GuildChatTab draft 'gg' preserved")
            end,
        },
        {
            name = "Fast rollover prose ('saw ', 'was ', 'www.site', 'awwww', Shift+'WWWW', '/w ') never false-triggers, and custom ESDF bindings + disable toggle are respected",
            fn = function()
                Mock.Reset()
                local shiftDown = false
                Mock.Stub("IsShiftKeyDown", function() return shiftDown end)

                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI
                local pane = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(pane)
                local compose = ChatUI.ui.composeInput

                -- 1. Fast 120 WPM rollover typing of "saw was add we " (40ms overlap between keys, 70ms total hold per key)
                focusBox(compose)
                pressKeyDown(compose, "S", "s")
                Mock.AdvanceTime(0.03, true)
                pressKeyDown(compose, "A", "a")
                Mock.AdvanceTime(0.04, true)
                releaseKey(compose, "S")
                pressKeyDown(compose, "W", "w")
                Mock.AdvanceTime(0.03, true)
                releaseKey(compose, "A")
                pressKeyDown(compose, "SPACE", " ")
                Mock.AdvanceTime(0.04, true)
                releaseKey(compose, "W")
                Mock.AdvanceTime(0.04, true)
                releaseKey(compose, "SPACE")
                Mock.AdvanceTime(0.30, true)
                T.assertTrue(compose:HasFocus(), "fast rollover typing of 'saw ' does not unfocus")
                T.assertEqual(compose:GetText(), "saw ", "'saw ' preserved")

                -- 2. Typing URL starting with 3 w's ("www.wow.com")
                compose:SetText("")
                typeNormally(compose, "www.wow.com")
                Mock.AdvanceTime(0.4, true)
                T.assertTrue(compose:HasFocus(), "'www.wow.com' does not unfocus")
                T.assertEqual(compose:GetText(), "www.wow.com", "URL text intact")

                -- 3. Typing "awwww" (tapping 'a', releasing, then holding 'w' for repeats)
                compose:SetText("")
                tapProseChar(compose, "a")
                Mock.AdvanceTime(0.05, true)
                pressKeyDown(compose, "W", "w")
                Mock.AdvanceTime(0.15, true)
                repeatChar(compose, "w")
                Mock.AdvanceTime(0.10, true)
                repeatChar(compose, "w")
                Mock.AdvanceTime(0.10, true)
                repeatChar(compose, "w")
                Mock.AdvanceTime(0.10, true)
                releaseKey(compose, "W")
                T.assertTrue(compose:HasFocus(), "'awwww' does not false-trigger")
                T.assertEqual(compose:GetText(), "awwww", "'awwww' text intact")

                -- 4. Holding Shift to type uppercase "WWWW"
                compose:SetText("")
                shiftDown = true
                pressKeyDown(compose, "W", "W")
                repeatChar(compose, "W")
                repeatChar(compose, "W")
                repeatChar(compose, "W")
                Mock.AdvanceTime(0.45, true)
                releaseKey(compose, "W")
                shiftDown = false
                T.assertTrue(compose:HasFocus(), "Shift+'WWWW' does not false-trigger")
                T.assertEqual(compose:GetText(), "WWWW", "'WWWW' text intact")

                -- 5. Slash command "/w " with chorded w + space does not unfocus
                compose:SetText("")
                tapProseChar(compose, "/")
                pressKeyDown(compose, "W", "w")
                Mock.AdvanceTime(0.05, true)
                pressKeyDown(compose, "SPACE", " ")
                Mock.AdvanceTime(0.20, true)
                releaseKey(compose, "W")
                releaseKey(compose, "SPACE")
                T.assertTrue(compose:HasFocus(), "'/w ' chord does not unfocus slash command")
                T.assertEqual(compose:GetText(), "/w ", "'/w ' text intact")

                -- 6. Custom ESDF keybinds via GetBindingKey + InvalidateBindings
                local esdf = {
                    MOVEFORWARD = "E",
                    MOVEBACKWARD = "D",
                    STRAFELEFT = "S",
                    STRAFERIGHT = "F",
                    JUMP = "SPACE",
                }
                Mock.Stub("GetBindingKey", function(action)
                    return esdf[action]
                end)
                ns.FocusGuard.InvalidateBindings()

                compose:SetText("")
                -- 'W' is no longer a movement key for ESDF players, so holding W ("wwww") stays focused
                pressKeyDown(compose, "W", "w")
                repeatChar(compose, "w")
                repeatChar(compose, "w")
                repeatChar(compose, "w")
                Mock.AdvanceTime(0.45, true)
                releaseKey(compose, "W")
                T.assertTrue(compose:HasFocus(), "ESDF player holding W is not unfocused")
                T.assertEqual(compose:GetText(), "wwww", "ESDF 'wwww' preserved")

                -- Meanwhile holding E unfocuses and rolls back for ESDF players
                compose:SetText("")
                Mock.AdvanceTime(1.0, true)
                pressKeyDown(compose, "E", "e")
                Mock.AdvanceTime(0.48, true)
                T.assertFalse(compose:HasFocus(), "ESDF held E unfocuses")
                T.assertEqual(compose:GetText(), "", "ESDF 'e' rolled back")

                -- 7. Disabling setting turns off both keyboard and world release
                ns.Store.SetAutoReleaseFocusOnMove(false)
                T.assertFalse(ns.Store.GetAutoReleaseFocusOnMove(), "setting disabled")
                focusBox(compose)
                pressKeyDown(compose, "E", "e")
                Mock.AdvanceTime(0.50, true)
                ns.FocusGuard.OnWorldMouseDown("LeftButton")
                T.assertTrue(compose:HasFocus(), "disabled FocusGuard never unfocuses")
                T.assertEqual(compose:GetText(), "e", "disabled FocusGuard never alters text")
            end,
        },
        {
            name = "Idle movement-letter drafts survive world clicks, brief rollover overlaps with a lingering first key do not misfire, repeated slash OnKeyDown is exempt, and non-printable live bindings do not reinstate WASD",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI
                local pane = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(pane)
                ChatUI.state.activeThreadId = "channel:General"
                local compose = ChatUI.ui.composeInput

                -- 1. Tapping "was " (all default movement letters), releasing all keys, waiting >= 0.6s,
                --    and clicking the 3D world releases focus WITHOUT erasing the committed "was " draft.
                focusBox(compose)
                typeNormally(compose, "was ")
                T.assertEqual(compose:GetText(), "was ", "'was ' typed cleanly")
                Mock.AdvanceTime(1.0, true)
                ns.FocusGuard.OnWorldMouseDown("LeftButton")
                T.assertFalse(compose:HasFocus(), "world click releases focus")
                T.assertEqual(compose:GetText(), "was ", "idle 'was ' draft preserved on world click")
                T.assertEqual(ChatUI.state.drafts["channel:General"], "was ", "stored thread draft preserved")

                -- 2. Brief rollover overlap (W down at 0ms, D down at 30ms, D up at 70ms, W held to 180ms)
                --    must NOT fire the chord timer at 150ms once fewer than 2 movement keys remain held.
                compose:SetText("")
                focusBox(compose)
                pressKeyDown(compose, "W", "w")
                Mock.AdvanceTime(0.03, true)
                pressKeyDown(compose, "D", "d")
                Mock.AdvanceTime(0.04, true)
                releaseKey(compose, "D")
                Mock.AdvanceTime(0.11, true) -- t = 0.18s (> 0.15s chord threshold, < 0.36s single-key threshold)
                T.assertTrue(compose:HasFocus(), "releasing second rollover key before chord threshold prevents chord release")
                T.assertEqual(compose:GetText(), "wd", "'wd' preserved")
                releaseKey(compose, "W")

                -- 3. Repeated OnKeyDown events past the hold threshold on a slash command ("/ww...") stay exempt.
                compose:SetText("")
                focusBox(compose)
                tapProseChar(compose, "/")
                pressKeyDown(compose, "W", "w")
                Mock.AdvanceTime(0.20, true)
                pressKeyDown(compose, "W", "w")
                Mock.AdvanceTime(0.25, true) -- total hold 0.45s (> 0.36s hold threshold)
                pressKeyDown(compose, "W", "w")
                releaseKey(compose, "W")
                T.assertTrue(compose:HasFocus(), "repeated OnKeyDown on slash command stays focused")
                T.assertEqual(compose:GetText(), "/www", "slash command text preserved")

                -- 4. Live bindings using only non-printable / modified keys (arrows + NUMPAD0) do NOT reinstate WASD defaults.
                local arrowBinds = {
                    MOVEFORWARD = "UP",
                    MOVEBACKWARD = "DOWN",
                    TURNLEFT = "LEFT",
                    TURNRIGHT = "RIGHT",
                    JUMP = "NUMPAD0",
                    TOGGLEAUTORUN = "SHIFT-SPACE",
                }
                Mock.Stub("GetBindingKey", function(action)
                    return arrowBinds[action]
                end)
                ns.FocusGuard.InvalidateBindings()

                compose:SetText("")
                focusBox(compose)
                pressKeyDown(compose, "W", "w")
                repeatChar(compose, "w")
                repeatChar(compose, "w")
                repeatChar(compose, "w")
                Mock.AdvanceTime(0.45, true)
                releaseKey(compose, "W")
                T.assertTrue(compose:HasFocus(), "arrow-key player holding W is not unfocused")
                T.assertEqual(compose:GetText(), "wwww", "arrow-key player 'wwww' preserved")
            end,
        },
        {
            name = "Fast typing with missed OnKeyUp, mid-sentence movement-letter rollover, and Shift overlap never drops focus",
            fn = function()
                Mock.Reset()
                local shiftDown = false
                Mock.Stub("IsShiftKeyDown", function() return shiftDown end)

                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI
                local pane = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(pane)
                local compose = ChatUI.ui.composeInput

                -- 1. Missed OnKeyUp for 'e' followed by fast prose and another movement key ('d' / 'space')
                focusBox(compose)
                pressKeyDown(compose, "T", "t")
                releaseKey(compose, "T")
                pressKeyDown(compose, "H", "h")
                releaseKey(compose, "H")
                pressKeyDown(compose, "E", "e") -- intentionally omit releaseKey("E") to simulate missed OnKeyUp
                Mock.AdvanceTime(0.20, true)
                pressKeyDown(compose, "SPACE", " ")
                Mock.AdvanceTime(0.25, true)
                releaseKey(compose, "SPACE")
                T.assertTrue(compose:HasFocus(), "missed OnKeyUp during active prose never drops focus")
                T.assertEqual(compose:GetText(), "the ", "'the ' preserved intact")

                -- 2. Rapid mid-sentence typing with heavy W/A/S/D/E/Q/SPACE rollover overlaps (even 200ms+ overlaps)
                compose:SetText("")
                focusBox(compose)
                tapProseChar(compose, "i")
                pressKeyDown(compose, "SPACE", " ")
                Mock.AdvanceTime(0.03, true)
                pressKeyDown(compose, "W", "w")
                Mock.AdvanceTime(0.03, true)
                pressKeyDown(compose, "A", "a")
                Mock.AdvanceTime(0.03, true)
                pressKeyDown(compose, "S", "s")
                Mock.AdvanceTime(0.25, true)
                releaseKey(compose, "SPACE")
                releaseKey(compose, "W")
                releaseKey(compose, "A")
                releaseKey(compose, "S")
                T.assertTrue(compose:HasFocus(), "mid-sentence 'i was' with overlapping movement keys stays focused")
                T.assertEqual(compose:GetText(), "i was", "'i was' text preserved")

                -- 3. Missed OnKeyUp across Shift key while typing fast capitals
                compose:SetText("")
                focusBox(compose)
                pressKeyDown(compose, "A", "a") -- missed releaseKey("A")
                Mock.AdvanceTime(0.05, true)
                shiftDown = true
                pressKeyDown(compose, "I", "I")
                releaseKey(compose, "I")
                shiftDown = false
                Mock.AdvanceTime(1.0, true) -- even after prose window expires, stale 'A' was cleared by Shift/I
                pressKeyDown(compose, "D", "d")
                Mock.AdvanceTime(0.05, true)
                releaseKey(compose, "D")
                T.assertTrue(compose:HasFocus(), "Shift/non-movement key cleared lingering 'A' so later 'd' does not form phantom chord")
                T.assertEqual(compose:GetText(), "aId", "'aId' text preserved")

                -- 4. Rapidly tapping 'W' 6 times in a row (releasing each tap, not holding) never drops focus
                compose:SetText("")
                focusBox(compose)
                for _ = 1, 6 do
                    tapProseChar(compose, "w")
                    Mock.AdvanceTime(0.02, true)
                end
                T.assertTrue(compose:HasFocus(), "rapidly tapping 'w' 6 times does not trigger held-key FocusGuard")
                T.assertEqual(compose:GetText(), "wwwwww", "all 6 tapped 'w' characters preserved")

                -- 5. Typing prose ending in movement letters ("i was") and immediately clicking the world preserves the full draft
                compose:SetText("")
                ChatUI.state.activeThreadId = "channel:General"
                focusBox(compose)
                typeNormally(compose, "i was")
                ns.FocusGuard.OnWorldMouseDown("LeftButton")
                T.assertFalse(compose:HasFocus(), "immediate world click releases focus")
                T.assertEqual(compose:GetText(), "i was", "clean taps during active prose committed before world click")
                T.assertEqual(ChatUI.state.drafts["channel:General"], "i was", "saved thread draft preserves 'i was'")
            end,
        },
        {
            name = "OnCombatStarted releases focus on empty, idle, or worldOnly inputs while preserving active mid-sentence typing",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI
                local pane = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(pane)
                local compose = ChatUI.ui.composeInput

                -- 1. Empty focused compose box releases focus immediately on combat start
                compose:SetText("")
                focusBox(compose)
                ns.FocusGuard.OnCombatStarted()
                T.assertFalse(compose:HasFocus(), "empty compose box loses focus when combat starts")

                -- 2. Actively typing prose (< 1s ago) keeps focus when combat starts
                compose:SetText("")
                focusBox(compose)
                typeNormally(compose, "inc left")
                Mock.AdvanceTime(0.30, true)
                ns.FocusGuard.OnCombatStarted()
                T.assertTrue(compose:HasFocus(), "actively typing compose box keeps focus on combat start")
                T.assertEqual(compose:GetText(), "inc left", "active draft preserved")

                -- 3. Idle compose draft (>= 1s since last keystroke) releases focus on combat start and preserves draft
                Mock.AdvanceTime(1.10, true)
                ns.FocusGuard.OnCombatStarted()
                T.assertFalse(compose:HasFocus(), "idle compose box releases focus on combat start")
                T.assertEqual(compose:GetText(), "inc left", "idle draft text preserved after combat focus release")

                -- 4. worldOnly search box releases focus on combat start while keeping its text
                local searchBox = CreateFrame("EditBox", nil, UIParent)
                ns.FocusGuard.Register(searchBox, { worldOnly = true })
                searchBox:SetText("warrior")
                searchBox:SetFocus()
                ns.FocusGuard.OnCombatStarted()
                T.assertFalse(searchBox:HasFocus(), "worldOnly search box releases focus on combat start")
                T.assertEqual(searchBox:GetText(), "warrior", "search box text preserved")
            end,
        },
    })
end
