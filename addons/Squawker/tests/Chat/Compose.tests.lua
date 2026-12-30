---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/Compose", {
        {
            name = "BuildComposeBar tracks per-thread drafts, byte counter thresholds, and compose history navigation",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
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
                local ns = Mock.LoadSquawkerChatUI()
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
                local ns = Mock.LoadSquawkerChatUI()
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
                local ns = Mock.LoadSquawkerChatUI()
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
        {
            name = "GetWhisperAutocompleteCandidates orders party/raid, online friends/guildmates, recent DMs, and recent chatters with prefix matching and deduplication",
            fn = function()
                Mock.Reset()
                Mock.SetState({ realm = "Camelot", playerName = "Alself", playerGuid = "Player-1001-0000SELF" })
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                -- Tier 1: Active party members (including self, cross-realm, and a player who also appears in friends & DMs)
                Mock.SetState({ inGroup = true, inRaid = false })
                local party = ns.Store.SyncActiveParty("Party-AC-1", true)
                party.members["Alself-Camelot"] = { key = "Alself-Camelot", name = "Alself", guid = "Player-1001-0000SELF" }
                party.members["Alice-Camelot"] = { key = "Alice-Camelot", name = "Alice" }
                party.members["Alaric-Camelot"] = { key = "Alaric-Camelot", name = "Alaric" }
                party.members["Alphonse-OtherRealm"] = { key = "Alphonse-OtherRealm", name = "Alphonse-OtherRealm" }
                party.members["Algone-Camelot"] = { key = "Algone-Camelot", name = "Algone", left = true }

                -- Tier 2a: Character friends (online + offline + duplicate of party member Alice)
                local charFriends = {
                    { name = "Albert", connected = true },
                    { name = "Alice", connected = true },
                    { name = "Alina", connected = false },
                    { name = "Bob", connected = true },
                }
                Mock.Stub("C_FriendList", {
                    GetNumFriends = function() return #charFriends end,
                    GetFriendInfoByIndex = function(i) return charFriends[i] end,
                })

                -- Tier 2b: Guild roster (online + offline + self)
                local guildRows = {
                    { "Alfred-Camelot", "Member", 1, 60, "Mage", "Stormwind", "", "", true, 0, "MAGE" },
                    { "Aloysius-Camelot", "Member", 1, 60, "Warrior", "Stormwind", "", "", false, 0, "WARRIOR" },
                    { "Alself-Camelot", "Leader", 0, 60, "Paladin", "Stormwind", "", "", true, 0, "PALADIN" },
                }
                Mock.Stub("IsInGuild", function() return true end)
                Mock.Stub("GetNumGuildMembers", function() return #guildRows, 2 end)
                Mock.Stub("GetGuildRosterInfo", function(i)
                    local r = guildRows[i]
                    if r then
                        return unpack(r)
                    end
                end)
                ns.Actions.RefreshGuildCache()

                -- Tier 3a & 3b: Recent DM partners (plus BNet DM & archived recycled-name key which should be skipped) and recent chatters
                local mockNow = 1000
                Mock.Stub("time", function() return mockNow end)
                ns.Store.RecordMessage("older chatter", "Alistair-Camelot", "General", "General", "Player-1001-0000C001", 2001)
                mockNow = 1005
                ns.Store.RecordMessage("old pinned dm", "Alpin-Camelot", "Whisper", "Whisper", "Player-1001-0000C006", 2007)
                ns.Store.SetDMPinned("Alpin-Camelot", true)
                mockNow = 1010
                ns.Store.RecordMessage("hey there", "Alice-Camelot", "Whisper", "Whisper", "Player-1001-0000C002", 2002)
                mockNow = 1020
                ns.Store.RecordMessage("newer chatter", "Alan-Camelot", "General", "General", "Player-1001-0000C003", 2003)
                mockNow = 1030
                ns.Store.RecordMessage("surname chatter", "Alvar Thornfield-Camelot", "General", "General", "Player-1001-0000C004", 2004)
                mockNow = 1040
                ns.Store.RecordMessage("dm ping", "Alex-Camelot", "Whisper", "Whisper", "Player-1001-0000C005", 2005)
                ns.Store.RecordBNetMessage("alexbnet#1234", "AlexBNet", "AlexBNet#1234", 42, "bnet hi", false, 2006)
                -- Simulate an archived recycled-name record in Store ("<Name>-<Realm>#<GUID>")
                local db = ns.Store.GetDB()
                db.players["Alarchived-Camelot#DEAD"] = { name = "Alarchived", lastSeen = 1050, messages = {} }
                table.insert(ns.Store.GetChronologicalFeed(), { t = 1050, c = 1, m = "archived", playerKey = "Alarchived-Camelot#DEAD" })

                local matches = ChatUI.GetWhisperAutocompleteCandidates("al")
                local expected = {
                    "Alaric",              -- Tier 1 (party, alphabetical)
                    "Alice",               -- Tier 1 (party, deduplicated from friends & DMs)
                    "Alphonse-OtherRealm", -- Tier 1 (party, cross-realm preserved)
                    "Albert",              -- Tier 2a (online character friend; offline Alina skipped)
                    "Alfred",              -- Tier 2b (online guildmate; offline Aloysius & self skipped)
                    "Alex",                -- Tier 3a (newer unpinned DM sorts before older pinned DM; BNet DM skipped)
                    "Alpin",               -- Tier 3a (older pinned DM)
                    "Alvar",               -- Tier 3b (most recent chatter, surname stripped to whisper token; archived #DEAD skipped)
                    "Alan",                -- Tier 3b (older chatter)
                    "Alistair",            -- Tier 3b (oldest chatter)
                }
                T.assertEqual(#matches, #expected, "exact candidate count excluding self, offline, left, BNet, and non-matching")
                for i = 1, #expected do
                    T.assertEqual(matches[i], expected[i], "priority slot " .. i .. " matches " .. expected[i])
                end

                -- Case-insensitive prefix filtering
                local crossMatches = ChatUI.GetWhisperAutocompleteCandidates("ALPHONSE-O")
                T.assertEqual(#crossMatches, 1, "cross-realm prefix matches case-insensitively")
                T.assertEqual(crossMatches[1], "Alphonse-OtherRealm", "cross-realm target returned")

                local bobMatches = ChatUI.GetWhisperAutocompleteCandidates("bo")
                T.assertEqual(#bobMatches, 1, "matches non-al friend")
                T.assertEqual(bobMatches[1], "Bob", "Bob matched")

                T.assertEqual(#ChatUI.GetWhisperAutocompleteCandidates("zzz"), 0, "unmatched prefix returns empty list")
            end,
        },
        {
            name = "OnTabPressed autocompletes and cycles /w, /whisper, /tell, and /t targets forward and backward, and falls back to target cycling otherwise",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local pane = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(pane)
                ChatUI.ui.inputWrap:Show()

                -- Seed 3 matching players in priority order: Alice (party), Albert (friend), Alex (recent chatter)
                Mock.SetState({ inGroup = true })
                local party = ns.Store.SyncActiveParty("Party-Tab-1", true)
                party.members["Alice-Camelot"] = { key = "Alice-Camelot", name = "Alice" }

                Mock.Stub("C_FriendList", {
                    GetNumFriends = function() return 1 end,
                    GetFriendInfoByIndex = function() return { name = "Albert", connected = true } end,
                })
                ns.Store.RecordMessage("hi", "Alex-Camelot", "General", "General", "Player-1001-0000D001", 3001)

                local input = ChatUI.ui.composeInput
                local onTab = input:GetScript("OnTabPressed")
                local onTextChanged = input:GetScript("OnTextChanged")

                local shiftDown = false
                Mock.Stub("IsShiftKeyDown", function() return shiftDown end)

                ChatUI.state.activeThreadId = "all"
                ChatUI.state.allChatTarget = { label = "Say", chatType = "SAY", colorHex = "f0f0f0" }

                -- 1. /w al + repeated Tab cycles Alice -> Albert -> Alex -> Alice, without changing All Chat target
                input:SetText("/w al")
                onTab(input)
                T.assertEqual(input:GetText(), "/w Alice ", "first Tab completes highest-priority match with trailing space")
                T.assertEqual(ChatUI.state.allChatTarget.chatType, "SAY", "All Chat target unchanged during whisper completion")

                onTab(input)
                T.assertEqual(input:GetText(), "/w Albert ", "second Tab cycles to online friend")

                onTab(input)
                T.assertEqual(input:GetText(), "/w Alex ", "third Tab cycles to recent chatter")

                onTab(input)
                T.assertEqual(input:GetText(), "/w Alice ", "fourth Tab wraps around to first match")

                -- 2. Shift+Tab cycles backward
                shiftDown = true
                onTab(input)
                T.assertEqual(input:GetText(), "/w Alex ", "Shift+Tab wraps backward to last match")
                onTab(input)
                T.assertEqual(input:GetText(), "/w Albert ", "second Shift+Tab steps backward")
                shiftDown = false

                -- 3. /whisper, /tell, and /t preserve their typed command prefix
                input:SetText("/whisper al")
                onTextChanged(input, true)
                onTab(input)
                T.assertEqual(input:GetText(), "/whisper Alice ", "/whisper prefix preserved")

                input:SetText("/tell al")
                onTextChanged(input, true)
                onTab(input)
                T.assertEqual(input:GetText(), "/tell Alice ", "/tell prefix preserved")

                input:SetText("/t al")
                onTextChanged(input, true)
                onTab(input)
                T.assertEqual(input:GetText(), "/t Alice ", "/t prefix preserved")

                -- 4. Fallback to CycleComposeTarget when NOT completing a whisper target:
                --    a) Normal message
                input:SetText("hello world")
                onTextChanged(input, true)
                onTab(input)
                T.assertEqual(ChatUI.state.allChatTarget.chatType, "YELL", "normal text falls back to All Chat target cycling (Say -> Yell)")
                T.assertEqual(input:GetText(), "hello world", "normal text left untouched")

                --    b) Whisper message body already started (Yell -> Party since inGroup = true)
                input:SetText("/w Alice hello")
                onTextChanged(input, true)
                onTab(input)
                T.assertEqual(ChatUI.state.allChatTarget.chatType, "PARTY", "completed whisper with message body falls back to target cycling (Yell -> Party)")
                T.assertEqual(input:GetText(), "/w Alice hello", "whisper message body left untouched")

                --    c) Non-whisper slash command (Party -> Say)
                input:SetText("/say al")
                onTextChanged(input, true)
                onTab(input)
                T.assertEqual(ChatUI.state.allChatTarget.chatType, "SAY", "non-whisper slash command falls back to target cycling (Party -> Say)")
                T.assertEqual(input:GetText(), "/say al", "non-whisper slash command left untouched")

                --    d) Whisper prefix with no matching player (Say -> Yell)
                input:SetText("/w zzz")
                onTextChanged(input, true)
                onTab(input)
                T.assertEqual(ChatUI.state.allChatTarget.chatType, "YELL", "unmatched whisper prefix falls back to target cycling (Say -> Yell)")
                T.assertEqual(input:GetText(), "/w zzz", "unmatched whisper text left untouched")
            end,
        },
        {
            name = "Bare channel-switch shorthands (/g, /2, /y, /rw, /w <name>) switch compose target or open DM cleanly without losing focus or drafts",
            fn = function()
                Mock.Reset()
                Mock.SetState({ inGroup = true, inRaid = true })
                _G.UnitIsGroupLeader = function() return true end
                _G.IsInGuild = function() return true end
                _G.GetChannelList = function()
                    return 1, "General - Orgrimmar", false, 2, "Trade - City", false
                end
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()

                local ChatUI = ns._ChatUI
                local openedDM, selectedThread, blizzFallback = nil, nil, nil
                ns.UI.ChatWindow.OpenDM = function(key) openedDM = key end
                ns.UI.ChatWindow.Refresh = function() end
                ChatUI.SelectThread = function(tid)
                    -- Mirror real SelectThread draft save/restore semantics
                    ChatUI.state.drafts[ChatUI.state.activeThreadId] = ChatUI.ui.composeInput:GetText()
                    selectedThread = tid
                    ChatUI.state.activeThreadId = tid
                    ChatUI.ui.composeInput:SetText(ChatUI.state.drafts[tid] or "")
                end
                _G.ChatFrame_OpenChat = function(txt) blizzFallback = txt end

                local parent = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(parent)
                local input = ChatUI.ui.composeInput
                local onEnter = input:GetScript("OnEnterPressed")
                local clearFocusCount = 0
                local origClearFocus = input.ClearFocus
                input.ClearFocus = function(self)
                    clearFocusCount = clearFocusCount + 1
                    if origClearFocus then origClearFocus(self) end
                end

                -- 1. Bare /g inside All Chat switches sticky allChatTarget to GUILD & keeps focus
                ChatUI.state.activeThreadId = "all"
                ChatUI.state.allChatTarget = { label = "Say", chatType = "SAY", colorHex = "ffffff" }
                input:SetText("/g")
                onEnter(input)
                T.assertEqual(ChatUI.state.allChatTarget.chatType, "GUILD", "bare /g switches All Chat send target to GUILD")
                T.assertEqual(input:GetText(), "", "compose input cleared after bare /g")
                T.assertEqual(clearFocusCount, 0, "bare /g keeps compose focus")
                T.assertNil(blizzFallback, "did not fall through to Blizzard chat")

                -- 2. Bare /2 inside All Chat selects Trade (channel #2), not General (#1)
                input:SetText("/2")
                onEnter(input)
                T.assertEqual(ChatUI.state.allChatTarget.chatType, "CHANNEL", "bare /2 switches All Chat to CHANNEL")
                T.assertEqual(ChatUI.state.allChatTarget.target, "Trade", "bare /2 specifically selects Trade")

                -- 3. Bare /y outside All Chat sets localSubMode, clears source draft, and preserves destination draft
                ChatUI.state.activeThreadId = "channel:General"
                ChatUI.state.drafts["channel:Local"] = "unsent local draft"
                input:SetText("/y")
                onEnter(input)
                T.assertEqual(selectedThread, "channel:Local", "bare /y selects #Local")
                T.assertEqual(ChatUI.state.localSubMode, "YELL", "bare /y sets localSubMode to YELL")
                T.assertNil(ChatUI.state.drafts["channel:General"], "source thread draft cleared (no leftover /y)")
                T.assertEqual(input:GetText(), "unsent local draft", "destination thread draft preserved")
                T.assertEqual(clearFocusCount, 0, "bare /y keeps compose focus")

                -- 4. Bare /2 outside All Chat jumps directly to #Trade
                input:SetText("/2")
                onEnter(input)
                T.assertEqual(selectedThread, "channel:Trade", "bare /2 outside All Chat selects #Trade")

                -- 5. Bare /rw in a raid as leader switches groupSendMode to RAID_WARNING
                ns.Store.SyncActiveParty("Raid-1")
                input:SetText("/rw")
                onEnter(input)
                T.assertEqual(ChatUI.state.groupSendMode, "RAID_WARNING", "bare /rw sets groupSendMode to RAID_WARNING")

                -- 6. Bare /w Alice opens Alice's DM thread
                ns.Store.RecordMessage("hi", "Alice-Camelot", "Whisper", "Whisper", "Player-1001-0001", 1)
                input:SetText("/w Alice")
                onEnter(input)
                T.assertEqual(openedDM, "Alice-Camelot", "bare /w Alice opens Alice DM thread")
                T.assertNil(blizzFallback, "bare /w did not fall through to Blizzard chat")

                _G.ChatFrame_OpenChat = nil
                _G.IsInGuild = nil
                _G.GetChannelList = nil
            end,
        },
        {
            name = "Normal keystrokes under 200 bytes do not re-anchor composeInput and focus skips sidebar rebuild when unread is 0",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local sidebarRenders = 0
                ChatUI.RenderSidebar = function() sidebarRenders = sidebarRenders + 1 end
                ChatUI.NotifyExternalBadges = function() end
                ChatUI.ClearUnreadForActiveView = function()
                    ns.Store.ClearUnread(ChatUI.state.activeThreadId)
                end

                local pane = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(pane)
                local input = ChatUI.ui.composeInput
                local onTextChanged = input:GetScript("OnTextChanged")
                local onFocusGained = input:GetScript("OnEditFocusGained")

                local setPointCalls = 0
                local origSetPoint = input.SetPoint
                input.SetPoint = function(self, ...)
                    setPointCalls = setPointCalls + 1
                    return origSetPoint(self, ...)
                end

                -- Normal typing under 200 bytes should never re-anchor the EditBox
                for _, s in ipairs({ "h", "he", "hel", "hell", "hello guild!" }) do
                    input:SetText(s)
                    onTextChanged(input, true)
                end
                T.assertEqual(setPointCalls, 0, "no SetPoint calls during normal typing under 200 bytes")

                -- Crossing 200 bytes shows counter and adjusts inset once
                input:SetText(string.rep("a", 210))
                onTextChanged(input, true)
                T.assertEqual(setPointCalls, 1, "SetPoint called once when counter appears")

                -- Focusing with 0 unread skips RenderSidebar
                onFocusGained(input)
                T.assertEqual(sidebarRenders, 0, "OnEditFocusGained skips RenderSidebar when no unread cleared")

                -- Focusing with unread present clears it and rebuilds sidebar
                ChatUI.state.activeThreadId = "channel:Guild"
                ns.Store.IncrementUnread("channel:Guild")
                onFocusGained(input)
                T.assertEqual(sidebarRenders, 1, "OnEditFocusGained rebuilds sidebar when unread was cleared")
            end,
        },
        {
            name = "OpenLocalModeMenu language callbacks store non-default language and reset default language to nil",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                ns.Actions.GetKnownLanguages = function()
                    return {
                        { id = 7, name = "Common", isDefault = true },
                        { id = 6, name = "Dwarvish", isDefault = false },
                    }
                end

                ---@type any
                local capturedItems = nil
                ns.Widgets.ShowContextMenu = function(_, items)
                    capturedItems = items
                end

                ChatUI.OpenLocalModeMenu()
                T.assertTrue(type(capturedItems) == "table", "OpenLocalModeMenu opened context menu")

                ---@type any
                local commonItem = nil
                ---@type any
                local dwarvishItem = nil
                for _, item in ipairs(capturedItems) do
                    if type(item.label) == "string" then
                        if item.label:find("Common", 1, true) then
                            commonItem = item
                        elseif item.label:find("Dwarvish", 1, true) then
                            dwarvishItem = item
                        end
                    end
                end
                T.assertTrue(commonItem ~= nil and type(commonItem.onClick) == "function", "default language menu item present")
                T.assertTrue(dwarvishItem ~= nil and type(dwarvishItem.onClick) == "function", "non-default language menu item present")

                -- Selecting a non-default language stores its ID and name
                dwarvishItem.onClick()
                T.assertEqual(ChatUI.state.spokenLanguageId, 6, "non-default spokenLanguageId stored")
                T.assertEqual(ChatUI.state.spokenLanguageName, "Dwarvish", "non-default spokenLanguageName stored")

                -- Selecting the default language resets both stored fields to nil
                commonItem.onClick()
                T.assertEqual(ChatUI.state.spokenLanguageId, nil, "default spokenLanguageId reset to nil")
                T.assertEqual(ChatUI.state.spokenLanguageName, nil, "default spokenLanguageName reset to nil")
            end,
        },
        {
            name = "Slash-sent messages invoke AddPendingSend, SendSpellLinks, and SendReplyLink with expanded tokens",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI
                local pane = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(pane)

                _G.UnitName = function(unit)
                    if unit == "target" then return "Ragnaros" end
                    return nil
                end
                _G.C_ChatInfo = {
                    InChatMessagingLockdown = function() return false end,
                    SendChatMessage = function() end,
                }

                local pendingCalls, spellCalls, replyCalls = {}, {}, {}
                ChatUI.AddPendingSend = function(threadId, text, channelName)
                    table.insert(pendingCalls, { threadId = threadId, text = text, channelName = channelName })
                end
                ns.Interactions = {
                    SendSpellLinks = function(threadId, text, opts)
                        table.insert(spellCalls, { threadId = threadId, text = text, opts = opts })
                    end,
                    SendReplyLink = function(threadId, text, replyTarget, opts)
                        table.insert(replyCalls, { threadId = threadId, text = text, replyTarget = replyTarget, opts = opts })
                    end,
                }

                ChatUI.state.activeThreadId = "channel:Guild"
                ChatUI.state.replyTarget = {
                    threadId = "channel:Guild",
                    senderName = "Borin",
                    snippet = "what spell?",
                    fp = "fp-123",
                }

                local input = ChatUI.ui.composeInput
                local onEnter = input:GetScript("OnEnterPressed")
                local spellMsg = "/g cast |cff71d5ff|Hspell:133:0|h[Fireball]|h|r on %t"
                input:SetText(spellMsg)
                onEnter(input)

                T.assertEqual(#pendingCalls, 1, "slash-sent /g calls AddPendingSend")
                T.assertEqual(pendingCalls[1].threadId, "channel:Guild", "pending send targets channel:Guild")
                T.assertContains(pendingCalls[1].text, "on Ragnaros", "pending send uses expanded %t text")
                T.assertEqual(#spellCalls, 1, "slash-sent /g with spell link calls SendSpellLinks")
                T.assertEqual(spellCalls[1].threadId, "channel:Guild", "SendSpellLinks targets channel:Guild")
                T.assertEqual(#replyCalls, 1, "slash-sent /g matching replyTarget calls SendReplyLink")
                T.assertEqual(replyCalls[1].opts.chatType, "GUILD", "passes explicit slash chatType to interaction routing")
                T.assertNil(ChatUI.state.replyTarget, "replyTarget cleared after slash-sent reply")

                -- HandleDeferredSendFailure removes pending echoes and restores remainder to compose box
                local removedCalls = {}
                ChatUI.RemovePendingSends = function(tid, chunks)
                    table.insert(removedCalls, { tid = tid, chunks = chunks })
                end
                ChatUI.HandleDeferredSendFailure("channel:Guild", { "part three" }, "/g")
                T.assertEqual(#removedCalls, 1, "deferred failure removes unsent pending echoes")
                T.assertEqual(input:GetText(), "/g part three", "deferred failure restores remainder with slash prefix")
            end,
        },
        {
            name = "GetAutocompleteSuggestions and popover support @mentions, slash commands/emotes, dynamic SlashCmdList, and Battle.net friends",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local pane = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(pane)
                ChatUI.ui.inputWrap:Show()

                -- Seed party member, online BNet friend, and dynamic addon slash command
                Mock.SetState({ inGroup = true })
                local party = ns.Store.SyncActiveParty("Party-AC-1", true)
                party.members["Borin-Camelot"] = { key = "Borin-Camelot", name = "Borin" }
                party.members["Bram-Camelot"] = { key = "Bram-Camelot", name = "Bram" }

                Mock.Stub("BNGetNumFriends", function() return 1 end)
                Mock.Stub("C_BattleNet", {
                    GetFriendAccountInfo = function()
                        return {
                            bnetAccountID = 77,
                            accountName = "Elara",
                            battleTag = "Elara#1234",
                            gameAccountInfo = {
                                isOnline = true,
                                clientProgram = "WoW",
                                characterName = "Elaria",
                                realmName = "Camelot",
                                gameAccountID = 7701,
                            },
                        }
                    end,
                })
                _G["SLASH_TESTADDON1"] = "/testcmd"
                _G.SlashCmdList = _G.SlashCmdList or {}
                _G.SlashCmdList["TESTADDON"] = function() end

                -- 1. @mention suggestions & boundary guard
                local mentionItems, mentionMode = ChatUI.GetAutocompleteSuggestions("hey @bo")
                T.assertEqual(mentionMode, "mention", "detects @mention after whitespace")
                T.assertEqual(#mentionItems, 1, "filters @mention candidates by prefix")
                T.assertEqual(mentionItems[1].label, "@Borin", "formats @mention label")
                T.assertEqual(mentionItems[1].insertText, "hey @Borin ", "preserves preceding message text with trailing space")

                local emailItems, emailMode = ChatUI.GetAutocompleteSuggestions("mail user@bo")
                T.assertNil(emailMode, "ignores @ inside non-whitespace word (e.g. email)")
                T.assertEqual(#emailItems, 0, "no suggestions for mid-word @")

                -- 2. Slash commands, /squawk subcommands, emotes, and dynamic SlashCmdList
                local invItems, invMode = ChatUI.GetAutocompleteSuggestions("/in")
                T.assertEqual(invMode, "slash", "detects slash command prefix")
                T.assertTrue(#invItems >= 2, "matches /inv and /invite")
                T.assertEqual(invItems[1].label, "/inv", "curated /inv appears first")
                T.assertEqual(invItems[1].insertText, "/inv ", "argument-taking command includes trailing space")

                local subItems, subMode = ChatUI.GetAutocompleteSuggestions("/squawk se")
                T.assertEqual(subMode, "slash_sub", "detects /squawk subcommand")
                T.assertEqual(#subItems, 1, "matches /squawk settings")
                T.assertEqual(subItems[1].insertText, "/squawk settings", "subcommand insertText omits trailing space")

                local dynItems = ChatUI.GetAutocompleteSuggestions("/testc")
                T.assertEqual(#dynItems, 1, "discovers dynamically registered SlashCmdList command")
                T.assertEqual(dynItems[1].label, "/testcmd", "dynamic command label matches")

                -- Single-letter slash does not pop up on live typing unless allowSingleSlash is true
                local liveSingle = ChatUI.GetAutocompleteSuggestions("/d", false)
                T.assertEqual(#liveSingle, 0, "1-letter slash suppressed on live typing")
                local tabSingle = ChatUI.GetAutocompleteSuggestions("/d", true)
                T.assertTrue(#tabSingle >= 1, "1-letter slash allowed when explicitly triggered via Tab")

                -- 3. Online same-WoW Battle.net friend offers BOTH their WoW character whisper and Battle.net DM in /w
                local whisperItems, whisperMode = ChatUI.GetAutocompleteSuggestions("/w el")
                T.assertEqual(whisperMode, "whisper", "detects /w context")
                T.assertEqual(#whisperItems, 2, "matches both WoW character whisper and Battle.net friend")
                T.assertEqual(whisperItems[1].kind, "whisper", "in-game character whisper appears first")
                T.assertEqual(whisperItems[1].label, "Elaria", "in-game character label matches")
                T.assertEqual(whisperItems[1].insertText, "/w Elaria ", "character whisper inserts /w target")
                T.assertEqual(whisperItems[2].kind, "bnet", "marks Battle.net suggestion kind")
                T.assertEqual(whisperItems[2].bnetKey, "elara#1234", "captures bnetKey")
                T.assertContains(whisperItems[2].subtext or "", "Battle.net", "subtext labels Battle.net")

                local openedBNetKey = nil
                ns.UI.ChatWindow.OpenBNetDM = function(key) openedBNetKey = key end

                local input = ChatUI.ui.composeInput
                local onTextChanged = input:GetScript("OnTextChanged")
                local onEnter = input:GetScript("OnEnterPressed")
                local onTab = input:GetScript("OnTabPressed")
                local onArrow = input:GetScript("OnArrowPressed")
                local onEscape = input:GetScript("OnEscapePressed")
                local acUI = ChatUI._GetAutocompleteUI()

                -- Live typing /w el opens popover; Enter selects the in-game WoW character whisper
                input:SetText("/w el")
                onTextChanged(input, true)
                T.assertTrue(acUI.popup:IsShown(), "popover opens on live typing /w el")
                onEnter(input)
                T.assertEqual(input:GetText(), "/w Elaria ", "Enter on first suggestion inserts character whisper")
                T.assertNil(openedBNetKey, "selecting character whisper does not open Battle.net DM")
                T.assertFalse(acUI.popup:IsShown(), "popover hides after selection")

                -- Arrow DOWN selects the Battle.net friend entry and Enter opens Battle.net DM
                input:SetText("/w el")
                onTextChanged(input, true)
                onArrow(input, "DOWN")
                onEnter(input)
                T.assertEqual(openedBNetKey, "elara#1234", "Enter on Battle.net suggestion opens BNet DM")
                T.assertEqual(input:GetText(), "", "compose input cleared after opening BNet DM")
                T.assertFalse(acUI.popup:IsShown(), "popover hides after selection")

                -- 4. Keyboard navigation (DOWN/UP) + Enter on @mention keeps focus and inserts mention
                input:SetText("hi @b")
                onTextChanged(input, true)
                T.assertTrue(acUI.popup:IsShown(), "popover opens for @b")
                T.assertEqual(acUI.state.selectedIndex, 1, "first candidate selected by default")
                onArrow(input, "DOWN")
                T.assertEqual(acUI.state.selectedIndex, 2, "DOWN advances selection inside popover")
                onEnter(input)
                T.assertEqual(input:GetText(), "hi @Bram ", "Enter inserts selected @mention")
                T.assertFalse(acUI.popup:IsShown(), "popover hides after @mention completion")

                -- 5. Escape hides popover without clearing focus or reply target
                local clearFocusCount = 0
                local origClearFocus = input.ClearFocus
                input.ClearFocus = function(self)
                    clearFocusCount = clearFocusCount + 1
                    if origClearFocus then origClearFocus(self) end
                end
                input:SetText("/in")
                onTextChanged(input, true)
                T.assertTrue(acUI.popup:IsShown(), "popover opens for /in")
                onEscape(input)
                T.assertFalse(acUI.popup:IsShown(), "Escape dismisses popover")
                T.assertEqual(clearFocusCount, 0, "Escape keeps compose focus when dismissing popover")

                -- 6. Tab completes slash command even after Escape dismissed the popover
                onTab(input)
                T.assertEqual(input:GetText(), "/inv ", "Tab completes /in to /inv ")

                -- 7. Exact complete command (/dance) sends immediately on Enter rather than re-inserting
                local executedCmd = nil
                ns.Actions.ExecuteSlashCommand = function(cmd)
                    executedCmd = cmd
                    return true
                end
                input:SetText("/dance")
                onTextChanged(input, true)
                onEnter(input)
                T.assertEqual(executedCmd, "/dance", "exact complete command sends directly on Enter")

                -- 8. Exact addon command (/dan) is preferred as initial selection over curated /dance
                _G["SLASH_DANADDON1"] = "/dan"
                _G.SlashCmdList["DANADDON"] = function() end
                executedCmd = nil
                input:SetText("/dan")
                onTextChanged(input, true)
                T.assertTrue(acUI.popup:IsShown(), "popover opens for /dan")
                T.assertEqual(acUI.state.items[acUI.state.selectedIndex].label, "/dan", "exact addon command selected over prefix-matching curated /dance")
                onEnter(input)
                T.assertEqual(executedCmd, "/dan", "Enter executes exact /dan instead of replacing with /dance")

                -- 9. Non-empty programmatic SetText dismisses open autocomplete popup
                input:SetText("hi @b")
                onTextChanged(input, true)
                T.assertTrue(acUI.popup:IsShown(), "popover opens for @b before programmatic edit")
                input:SetText("unsent remainder chunk")
                onTextChanged(input, false)
                T.assertFalse(acUI.popup:IsShown(), "non-empty programmatic edit hides stale autocomplete popup")

                -- 10. Battle.net-only /w completes via Tab even after Escape dismisses the popup
                openedBNetKey = nil
                input:SetText("/w elara")
                onTextChanged(input, true)
                T.assertTrue(acUI.popup:IsShown(), "popover opens for /w elara")
                onEscape(input)
                T.assertFalse(acUI.popup:IsShown(), "Escape dismisses /w elara popover")
                onTab(input)
                T.assertEqual(openedBNetKey, "elara#1234", "Tab fallback still opens Battle.net DM after Escape")

                -- 11. OnEditFocusLost invalidates cache; consecutive live prefix edits share one GetDMThreads snapshot
                local onFocusLost = input:GetScript("OnEditFocusLost")
                onFocusLost(input)
                local dmCalls = 0
                local origGetDMThreads = ns.Store.GetDMThreads
                ns.Store.GetDMThreads = function()
                    dmCalls = dmCalls + 1
                    return origGetDMThreads()
                end
                input:SetText("/w e")
                onTextChanged(input, true)
                input:SetText("/w el")
                onTextChanged(input, true)
                input:SetText("/w ela")
                onTextChanged(input, true)
                T.assertEqual(dmCalls, 1, "live prefix narrowing shares one GetDMThreads snapshot across keystrokes")
                ns.Store.GetDMThreads = origGetDMThreads

                -- 12. Arrow-key selection in /w popover followed by Tab applies the selected candidate (not matches[1])
                input:SetText("/w ")
                onTextChanged(input, true)
                T.assertTrue(acUI.popup:IsShown() and #acUI.state.items >= 2, "popover opens with multiple /w candidates")
                local onArrow = input:GetScript("OnArrowPressed")
                onArrow(input, "DOWN")
                local secondItem = acUI.state.items[acUI.state.selectedIndex]
                T.assertTrue(secondItem ~= nil and acUI.state.selectedIndex == 2, "Down arrow moves selection to 2nd candidate")
                onTab(input)
                if secondItem.kind == "bnet" then
                    T.assertEqual(openedBNetKey, secondItem.bnetKey, "Tab applies arrow-selected Battle.net candidate")
                else
                    T.assertEqual(input:GetText(), secondItem.insertText, "Tab applies arrow-selected whisper candidate instead of matches[1]")
                end

                -- 13. HandleDeferredSendFailure restores text into composeThreadId while clearing pending sends on pendingThreadId
                local removedPendingThread, removedPendingChunks = nil, nil
                local origRemovePending = ns._ChatUI.RemovePendingSends
                ns._ChatUI.RemovePendingSends = function(tid, chunks)
                    removedPendingThread = tid
                    removedPendingChunks = chunks
                end
                ns._ChatUI.state.activeThreadId = "all"
                ns._ChatUI.state.drafts["all"] = nil
                ns._ChatUI.state.drafts["channel:Guild"] = nil
                input:SetText("")
                ns._ChatUI.HandleDeferredSendFailure("channel:Guild", { "part3" }, "/g", "all")
                T.assertEqual(removedPendingThread, "channel:Guild", "pending sends removed from destination thread")
                T.assertEqual(removedPendingChunks and removedPendingChunks[1], "part3", "failed chunk passed to RemovePendingSends")
                T.assertNil(ns._ChatUI.state.drafts["channel:Guild"], "destination thread draft not polluted with /g remainder")
                T.assertEqual(ns._ChatUI.state.drafts["all"], "/g part3", "remainder restored into active compose thread draft")
                T.assertEqual(input:GetText(), "/g part3", "remainder restored into active compose input box")
                ns._ChatUI.RemovePendingSends = origRemovePending

                -- 14. Prefix-less All Chat send binds an explicit routing prefix (e.g. /g) so changing target to Say before a deferred failure never misroutes
                local boundThread, boundPrefix, boundComposeThread = nil, nil, nil
                local origBind = ns.Actions.BindDeferredSendContext
                local origSendChat = ns.Actions.SendChat
                ns.Actions.BindDeferredSendContext = function(tid, pfx, ctid)
                    boundThread, boundPrefix, boundComposeThread = tid, pfx, ctid
                end
                ns.Actions.SendChat = function()
                    return true, nil
                end
                ns._ChatUI.state.activeThreadId = "all"
                ns._ChatUI.state.allChatTarget = { chatType = "GUILD", label = "Guild" }
                ns._ChatUI.ValidateAllChatTarget = function() end
                input:SetText("prefixless guild message")
                onEnter(input)
                T.assertEqual(boundThread, "channel:Guild", "prefix-less All Chat Guild send binds destination pending thread")
                T.assertEqual(boundPrefix, "/g", "prefix-less All Chat Guild send preserves explicit /g routing prefix")
                T.assertEqual(boundComposeThread, "all", "prefix-less All Chat Guild send binds All Chat compose thread")
                ns.Actions.BindDeferredSendContext = origBind
                ns.Actions.SendChat = origSendChat

                -- Clean up dynamic globals
                _G["SLASH_TESTADDON1"] = nil
                _G.SlashCmdList["TESTADDON"] = nil
                _G["SLASH_DANADDON1"] = nil
                _G.SlashCmdList["DANADDON"] = nil
            end,
        },
        {
            name = "Protected SecureCmdList commands are not injected into ChatFrame_OpenChat",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerFull()
                ns.Store.Init()
                ns.UI.MainWindow.Init()
                ns.UI.MainWindow.Show()

                local ChatUI = ns._ChatUI
                local input = ChatUI.ui.composeInput
                local onEnter = input:GetScript("OnEnterPressed")
                local openChatCalls = 0
                local printedMsgs = {}
                Mock.Stub("ChatFrame_OpenChat", function() openChatCalls = openChatCalls + 1 end)
                Mock.Stub("print", function(m) table.insert(printedMsgs, tostring(m)) end)
                _G.hash_SecureCmdList = { ["/CAST"] = function() end }

                ChatUI.state.activeThreadId = "channel:General"
                input:SetText("/cast Fireball")
                input:SetFocus()
                onEnter(input)

                T.assertEqual(openChatCalls, 0, "protected /cast does not hand off via ChatFrame_OpenChat")
                T.assertEqual(input:GetText(), "", "compose input cleared after protected command notice")
                T.assertFalse(input:HasFocus(), "compose focus released after protected command notice")
                T.assertContains(printedMsgs[#printedMsgs] or "", "protected command", "prints clear protected command hint")

                _G.hash_SecureCmdList = nil
            end,
        },
    })
end
