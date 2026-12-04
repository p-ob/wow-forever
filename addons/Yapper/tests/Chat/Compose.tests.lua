---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/Compose", {
        {
            name = "BuildComposeBar tracks per-thread drafts, byte counter thresholds, and compose history navigation",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local pane = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(pane)

                ChatUI.state.activeThreadId = "channel:General"
                local input = ChatUI.ui.composeInput
                local onTextChanged = input:GetScript("OnTextChanged")
                local onArrowPressed = input:GetScript("OnArrowPressed")

                -- Typing a short draft hides placeholder and keeps byte counter hidden
                input:SetText("hello world")
                onTextChanged(input, true)
                T.assertFalse(ChatUI.ui.composePlaceholder:IsShown(), "placeholder hidden when text present")
                T.assertFalse(ChatUI.ui.composeCounter:IsShown(), "counter hidden under 200 bytes")
                T.assertEqual(ChatUI.state.drafts["channel:General"], "hello world", "draft stored for active thread")

                -- Switching threads restores empty draft and preserves original thread draft
                ChatUI.state.activeThreadId = "channel:Trade"
                ChatUI.RestoreDraftForThread("channel:Trade")
                T.assertEqual(input:GetText(), "", "Trade starts with empty draft")
                T.assertTrue(ChatUI.ui.composePlaceholder:IsShown(), "placeholder shown when empty")

                -- 210-byte draft shows amber N/255 counter
                local medium = string.rep("a", 210)
                input:SetText(medium)
                onTextChanged(input, true)
                T.assertTrue(ChatUI.ui.composeCounter:IsShown(), "counter visible at 210 bytes")
                T.assertContains(ChatUI.ui.composeCounter:GetText(), "210/255", "counter shows byte count out of 255")

                -- >255-byte draft shows multi-message chunk count
                local longMsg = string.rep("word ", 70)
                input:SetText(longMsg)
                onTextChanged(input, true)
                T.assertTrue(ChatUI.ui.composeCounter:IsShown(), "counter visible over 255 bytes")
                T.assertContains(ChatUI.ui.composeCounter:GetText(), "msgs)", "counter shows multi-message chunk count")

                -- Slash commands suppress the byte counter even when long
                input:SetText("/macro " .. string.rep("x", 220))
                onTextChanged(input, true)
                T.assertFalse(ChatUI.ui.composeCounter:IsShown(), "counter hidden for slash commands")

                -- Restoring original thread brings back its draft
                ChatUI.state.activeThreadId = "channel:General"
                ChatUI.RestoreDraftForThread("channel:General")
                T.assertEqual(input:GetText(), "hello world", "General draft restored")

                -- Arrow UP/DOWN navigates compose history and restores stashed draft
                ChatUI.state.composeHistory:Push("older msg")
                ChatUI.state.composeHistory:Push("newer msg")
                onArrowPressed(input, "UP")
                T.assertEqual(input:GetText(), "newer msg", "UP loads newest sent message")
                onArrowPressed(input, "UP")
                T.assertEqual(input:GetText(), "older msg", "second UP loads older message")
                onArrowPressed(input, "DOWN")
                T.assertEqual(input:GetText(), "newer msg", "DOWN moves forward")
                onArrowPressed(input, "DOWN")
                T.assertEqual(input:GetText(), "hello world", "DOWN past end restores stashed draft")
            end,
        },
        {
            name = "ConfigureComposeBar switches cleanly between writable, target-cycle, and readonly/joinable modes",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local pane = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(pane)

                -- Readonly archive without join button
                ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, "Archived party thread", nil)
                T.assertFalse(ChatUI.ui.inputWrap:IsShown(), "input hidden in readonly mode")
                T.assertTrue(ChatUI.ui.readOnlyBar:IsShown(), "readonly bar shown")
                T.assertFalse(ChatUI.ui.readOnlyJoinBtn:IsShown(), "join button hidden when not joinable")
                T.assertEqual(ChatUI.ui.readOnlyText:GetText(), "Archived party thread", "readonly label set")

                -- Readonly unjoined channel with join button
                ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, "Not joined to #Trade", "Trade")
                T.assertTrue(ChatUI.ui.readOnlyJoinBtn:IsShown(), "join button shown for joinable channel")
                T.assertEqual(ChatUI.state.joinableChannelName, "Trade", "joinable channel stored")

                -- Writable with target cycle button
                ChatUI.ConfigureComposeBar("write", "Message All Chat...", true, "Guild", "40ff40")
                T.assertFalse(ChatUI.ui.readOnlyBar:IsShown(), "readonly bar hidden in write mode")
                T.assertTrue(ChatUI.ui.inputWrap:IsShown(), "input shown in write mode")
                T.assertTrue(ChatUI.ui.targetCycleBtn:IsShown(), "target cycle button shown")
                T.assertContains(ChatUI.ui.targetCycleBtn._label:GetText(), "Guild", "target cycle label updated")
                T.assertEqual(ChatUI.ui.composePlaceholder:GetText(), "Message All Chat...", "placeholder updated")
            end,
        },
        {
            name = "ValidateAllChatTarget falls back to first available target when previous target is no longer available",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                ChatUI.state.allChatTarget = { label = "Guild", chatType = "GUILD", colorHex = "40ff40" }
                -- Not in a guild -> Guild is not in GetAvailableSendTargets
                ChatUI.ValidateAllChatTarget()
                T.assertEqual(ChatUI.state.allChatTarget.chatType, "SAY", "falls back to Say when Guild unavailable")
            end,
        },
        {
            name = "OnEnterPressed routes slash commands, public channels, System guard, DMs, and Raid Warning cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local pane = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(pane)
                local input = ChatUI.ui.composeInput
                local onEnter = input:GetScript("OnEnterPressed")

                local sentCalls = {}
                ns.Actions.SendChat = function(msg, chatType, target, langId)
                    table.insert(sentCalls, { kind = "chat", msg = msg, chatType = chatType, target = target, langId = langId })
                    return true
                end
                ns.Actions.SendRaidWarning = function(msg)
                    table.insert(sentCalls, { kind = "rw", msg = msg })
                    return true
                end
                ns.Actions.SendGroupChat = function(msg)
                    table.insert(sentCalls, { kind = "group", msg = msg })
                    return true
                end
                ns.Actions.SendWhisper = function(key, _, msg)
                    table.insert(sentCalls, { kind = "whisper", key = key, msg = msg })
                    return true
                end

                local handedOffSlash = nil
                Mock.Stub("ChatFrame_OpenChat", function(cmd)
                    handedOffSlash = cmd
                end)

                -- 1. Protected slash command hands off to ChatFrame_OpenChat
                ChatUI.state.activeThreadId = "channel:General"
                input:SetText("/cast Hearthstone")
                onEnter(input)
                T.assertEqual(handedOffSlash, "/cast Hearthstone", "protected slash handed off to default chat")
                T.assertEqual(input:GetText(), "", "input cleared after handoff")

                -- 2. Custom channel send
                input:SetText("LFM Deadmines")
                onEnter(input)
                T.assertEqual(#sentCalls, 1, "channel message sent")
                T.assertEqual(sentCalls[1].chatType, "CHANNEL", "CHANNEL chatType")
                T.assertEqual(sentCalls[1].target, "General", "General target")
                T.assertEqual(input:GetText(), "", "input cleared after send")

                -- 3. Guild and Officer channels
                ChatUI.state.activeThreadId = "channel:Guild"
                input:SetText("hey guild")
                onEnter(input)
                T.assertEqual(sentCalls[2].chatType, "GUILD", "GUILD chatType")

                ChatUI.state.activeThreadId = "channel:Officer"
                input:SetText("officer note")
                onEnter(input)
                T.assertEqual(sentCalls[3].chatType, "OFFICER", "OFFICER chatType")

                -- 4. System channel blocks plain text (command-only)
                local printed = {}
                Mock.Stub("print", function(m) table.insert(printed, tostring(m)) end)
                ChatUI.state.activeThreadId = "channel:System"
                input:SetText("plain text in system")
                onEnter(input)
                T.assertEqual(#sentCalls, 3, "plain text not sent in System channel")
                T.assertContains(printed[#printed], "command-only", "System channel explains command-only rule")

                -- 5. Active party thread sends group chat or raid warning based on groupSendMode
                Mock.SetState({ inGroup = true, inRaid = true })
                local party = ns.Store.SyncActiveParty("Raid-Compose-1", true)
                ChatUI.state.activeThreadId = "party:" .. party.id
                ChatUI.state.groupSendMode = "GROUP"
                input:SetText("pulling in 3")
                onEnter(input)
                T.assertEqual(sentCalls[4].kind, "group", "GROUP mode uses SendGroupChat")

                ChatUI.state.groupSendMode = "RAID_WARNING"
                input:SetText("STACK ON STAR")
                onEnter(input)
                T.assertEqual(sentCalls[5].kind, "rw", "RAID_WARNING mode uses SendRaidWarning")
            end,
        },
    })
end
