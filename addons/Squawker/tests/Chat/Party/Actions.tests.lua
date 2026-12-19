---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/Party/Actions", {
        {
            name = "Enforces leader/assistant permissions, loot settings, and instance resets",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local isLeader = false
                local isAssist = false
                local setMethodCalls = {}
                local setThreshCalls = {}
                local resetCalls = 0
                _G.UnitIsGroupLeader = function() return isLeader end
                _G.UnitIsGroupAssistant = function() return isAssist end
                _G.C_PartyInfo = {
                    GetLootMethod = function() return 2 end,
                    SetLootMethod = function(m, master)
                        table.insert(setMethodCalls, { m = m, master = master })
                        return true
                    end,
                }
                _G.GetLootThreshold = function() return 3 end
                _G.SetLootThreshold = function(t) table.insert(setThreshCalls, t) end
                _G.ResetInstances = function() resetCalls = resetCalls + 1 end

                -- Non-leader cannot manage group or change loot method/threshold
                Mock.SetState({ inGroup = true, inRaid = false, inInstance = false })
                T.assertFalse(ns.Actions.IsSelfGroupLeader(), "not leader")
                T.assertFalse(ns.Actions.CanManageGroup(), "cannot manage")
                T.assertFalse(ns.Actions.SetPartyLootMethod(3), "non-leader blocked from loot method")
                T.assertFalse(ns.Actions.SetPartyLootThreshold(4), "non-leader blocked from loot threshold")
                T.assertFalse(ns.Actions.ResetAllInstances(), "non-leader blocked from reset")

                -- Raid assistant can manage (ready check / markers) but is not leader
                Mock.SetState({ inRaid = true })
                isAssist = true
                T.assertFalse(ns.Actions.IsSelfGroupLeader(), "assist is not leader")
                T.assertTrue(ns.Actions.CanManageGroup(), "raid assist can manage")

                -- Leader can change loot method (Master Looter defaults to self), threshold, and reset outside instance
                isLeader = true
                local mId, mLabel, tId, tLabel = ns.Actions.GetPartyLootSettings()
                T.assertEqual(mId, 2, "method id")
                T.assertEqual(mLabel, "Master Looter", "method label")
                T.assertEqual(tId, 3, "threshold id")
                T.assertEqual(tLabel, "Rare+", "threshold label")

                T.assertTrue(ns.Actions.SetPartyLootMethod(2), "leader sets master looter")
                T.assertEqual(setMethodCalls[1].master, "Aria", "master looter defaults to player")
                T.assertTrue(ns.Actions.SetPartyLootThreshold(4), "leader sets threshold")
                T.assertEqual(setThreshCalls[1], 4, "threshold passed to SetLootThreshold")

                Mock.SetState({ inInstance = true })
                T.assertFalse(ns.Actions.ResetAllInstances(), "blocked while inside instance")
                Mock.SetState({ inInstance = false })
                T.assertTrue(ns.Actions.ResetAllInstances(), "reset succeeds outside instance")
                T.assertEqual(resetCalls, 1, "ResetInstances invoked once")
            end,
        },
        {
            name = "Promote, assistant, raid markers, ready check, pull countdown, and raid conversion respect permissions",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local isLeader = true
                local isAssist = false
                local log = {}
                _G.UnitIsGroupLeader = function() return isLeader end
                _G.UnitIsGroupAssistant = function() return isAssist end
                _G.C_PartyInfo = {
                    PromoteToLeader = function(t) table.insert(log, "leader:" .. t) end,
                    PromoteToAssistant = function(t) table.insert(log, "assist+:" .. t) end,
                    DemoteAssistant = function(t) table.insert(log, "assist-:" .. t) end,
                    UninviteUnit = function(t, r) table.insert(log, "kick:" .. t .. (r and (":" .. r) or "")) end,
                    DoReadyCheck = function() table.insert(log, "readycheck") end,
                    DoCountdown = function(s) table.insert(log, "pull:" .. s) end,
                    ConvertToRaid = function() table.insert(log, "toRaid") end,
                    ConvertToParty = function() table.insert(log, "toParty") end,
                }
                _G.InitiateRolePoll = function() table.insert(log, "rolepoll") end
                _G.SetRaidTarget = function(unit, idx) table.insert(log, "mark:" .. unit .. ":" .. idx) end

                Mock.SetState({ inGroup = true, inRaid = false })
                Mock.SetUnit("party1", { name = "Borin", class = "HUNTER", guid = "Player-1001-0000BBBB" })

                -- Party -> Raid conversion
                T.assertTrue(ns.Actions.ToggleRaidConversion(), "converts party to raid")
                T.assertEqual(log[1], "toRaid", "ConvertToRaid called")

                -- Assistant promotion only allowed in raid
                T.assertFalse(ns.Actions.SetMemberAssistant("Borin-Camelot", "Borin", "Player-1001-0000BBBB", true), "cannot set assist outside raid")
                Mock.SetState({ inRaid = true })
                Mock.SetUnit("raid1", { name = "Borin", class = "HUNTER", guid = "Player-1001-0000BBBB" })
                T.assertTrue(ns.Actions.SetMemberAssistant("Borin-Camelot", "Borin", "Player-1001-0000BBBB", true), "promotes assistant in raid")
                T.assertTrue(ns.Actions.SetMemberAssistant("Borin-Camelot", "Borin", "Player-1001-0000BBBB", false), "demotes assistant in raid")
                T.assertTrue(ns.Actions.ToggleRaidConversion(), "converts raid to party")

                -- Raid marker, ready check, role poll, pull countdown, uninvite, leader promote
                T.assertTrue(ns.Actions.SetMemberRaidMarker("Borin-Camelot", "Borin", "Player-1001-0000BBBB", 8), "sets skull marker")
                T.assertTrue(ns.Actions.DoReadyCheck(), "starts ready check")
                T.assertTrue(ns.Actions.DoRolePoll(), "starts role poll")
                T.assertTrue(ns.Actions.DoPullCountdown(10), "starts 10s pull countdown")
                T.assertTrue(ns.Actions.UninviteMember("Borin-Camelot", "Borin", "Player-1001-0000BBBB"), "uninvites party member")
                T.assertFalse(ns.Actions.UninviteMember("Aria-Camelot", "Aria", "Player-1001-0000AAAA"), "blocks uninviting self")
                T.assertTrue(ns.Actions.PromoteMemberToLeader("Borin-Camelot", "Borin", "Player-1001-0000BBBB"), "promotes member to leader")

                local joined = table.concat(log, ",")
                T.assertTrue(joined:find("assist+:Borin", 1, true) ~= nil, "PromoteToAssistant invoked")
                T.assertTrue(joined:find("assist-:Borin", 1, true) ~= nil, "DemoteAssistant invoked")
                T.assertTrue(joined:find("toParty", 1, true) ~= nil, "ConvertToParty invoked")
                T.assertTrue(joined:find("mark:raid1:8", 1, true) ~= nil, "SetRaidTarget invoked on raid1")
                T.assertTrue(joined:find("readycheck", 1, true) ~= nil, "DoReadyCheck invoked")
                T.assertTrue(joined:find("rolepoll", 1, true) ~= nil, "InitiateRolePoll invoked")
                T.assertTrue(joined:find("kick:Borin", 1, true) ~= nil, "UninviteUnit invoked")
                T.assertTrue(joined:find("pull:10", 1, true) ~= nil, "DoCountdown invoked")
                T.assertTrue(joined:find("leader:Borin", 1, true) ~= nil, "PromoteToLeader invoked")

                -- Non-leader/non-assist blocked from ready check, role poll, uninvite & pull
                isLeader = false
                T.assertFalse(ns.Actions.DoReadyCheck(), "non-manager blocked from ready check")
                T.assertFalse(ns.Actions.DoRolePoll(), "non-manager blocked from role poll")
                T.assertFalse(ns.Actions.UninviteMember("Borin-Camelot", "Borin", "Player-1001-0000BBBB"), "non-manager blocked from uninvite")
                T.assertFalse(ns.Actions.DoPullCountdown(5), "non-manager blocked from pull timer")

                -- UninviteMember strictly resolves roster tokens by GUID or unambiguous full name (ignores target/mouseover)
                isLeader = true
                local kickLog = {}
                _G.C_PartyInfo.UninviteUnit = function(t) table.insert(kickLog, t) end
                Mock.SetState({ inGroup = true, inRaid = true })
                Mock.SetUnit("raid1", { name = "Borin", realm = "Alpha", class = "HUNTER", guid = "Player-1001-ALPHA" })
                Mock.SetUnit("raid2", { name = "Borin", realm = "Beta", class = "HUNTER", guid = "Player-1001-BETA" })
                Mock.SetUnit("target", { name = "Borin", realm = "Beta", class = "HUNTER", guid = "Player-1001-BETA" })

                T.assertTrue(ns.Actions.UninviteMember("Borin-Alpha", "Borin", "Player-1001-ALPHA"), "resolves exact GUID from raid roster even when targeting another Borin")
                T.assertEqual(kickLog[1], "Borin-Alpha", "kicks Borin-Alpha, not targeted Borin-Beta")

                T.assertFalse(ns.Actions.UninviteMember("Borin-Alpha", "Borin", "Player-1001-MISMATCH"), "rejects mismatched GUID")
                T.assertFalse(ns.Actions.UninviteMember("Borin", "Borin", nil), "rejects ambiguous short name with multiple realm matches")
                T.assertEqual(#kickLog, 1, "no extra uninvites sent on mismatched or ambiguous targets")

                T.assertTrue(ns.Actions.UninviteMember("Borin-Beta", "Borin", nil), "accepts unambiguous full Name-Realm without GUID")
                T.assertEqual(kickLog[2], "Borin-Beta", "kicks exact Borin-Beta")
            end,
        },
        {
            name = "Flags Master Looter and Free for All in badges, system notices, and screen alerts without spamming",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local curMethod, curMlParty, curThresh = 3, nil, 2
                local errorMsgs, playedSounds = {}, {}
                _G.C_PartyInfo = {
                    GetLootMethod = function() return curMethod, curMlParty, nil end,
                }
                _G.GetLootThreshold = function() return curThresh end
                _G.UIErrorsFrame = {
                    AddMessage = function(_, msg) table.insert(errorMsgs, msg) end,
                }
                _G.PlaySound = function(id) table.insert(playedSounds, id) end

                Mock.SetState({ inGroup = true, inRaid = false, zoneName = "Scarlet Monastery" })
                Mock.SetUnit("party1", { name = "Shady", class = "ROGUE", guid = "Player-1001-0000SHAD" })
                local party = ns.Store.SyncActiveParty("Party-ML-1")

                -- Normal Group Loot: no warning badge, no alert
                local badge, risky = ns.Actions.FormatLootWarningBadge()
                T.assertNil(badge, "Group Loot has no warning badge")
                T.assertFalse(risky, "Group Loot is not risky")
                T.assertFalse(ns.Actions.CheckPartyLootAlert(false), "no alert on Group Loot join")
                T.assertEqual(#party.messages, 0, "no system notice on Group Loot")

                -- Leader switches mid-run to Master Looter (party1 = Shady, Rare+)
                curMethod, curMlParty, curThresh = 2, 1, 3
                local _, _, _, _, _, mlName = ns.Actions.GetPartyLootSettings()
                T.assertEqual(mlName, "Shady", "Master Looter name resolved from party1")
                badge, risky = ns.Actions.FormatLootWarningBadge()
                T.assertTrue(risky and badge:find("MASTER LOOT: Shady", 1, true) ~= nil, "Master Looter badge includes looter name")

                T.assertTrue(ns.Actions.CheckPartyLootAlert(true), "alerts on Master Looter switch")
                T.assertEqual(#party.messages, 1, "system warning recorded in party chat")
                T.assertEqual(party.messages[1].chatType, "LootAlert", "uses LootAlert subtype")
                T.assertEqual(party.messages[1].senderKey, "", "system line has empty senderKey (not added to roster)")
                T.assertNil(party.members[""], "system line does not pollute party roster")
                T.assertEqual(#errorMsgs, 1, "UIErrorsFrame warning shown")
                T.assertTrue(errorMsgs[1]:find("Master Looter (Shady)", 1, true) ~= nil, "screen alert names Master Looter")
                T.assertEqual(#playedSounds, 1, "alert sound played")

                -- Re-checking identical state does not spam
                T.assertFalse(ns.Actions.CheckPartyLootAlert(true), "duplicate state suppressed")
                T.assertEqual(#party.messages, 1, "no duplicate chat line")

                -- Switching to Free for All alerts again
                curMethod, curMlParty = 0, nil
                badge, risky = ns.Actions.FormatLootWarningBadge()
                T.assertTrue(risky and badge:find("FREE FOR ALL", 1, true) ~= nil, "Free for All badge formatted")
                T.assertTrue(ns.Actions.CheckPartyLootAlert(true), "alerts on Free for All switch")
                T.assertEqual(#party.messages, 2, "second warning recorded")
                T.assertEqual(#errorMsgs, 2, "second screen warning shown")

                -- Switching back to Group Loot posts reassuring notice without error flash
                curMethod = 3
                T.assertTrue(ns.Actions.CheckPartyLootAlert(true), "reassuring notice on return to Group Loot")
                T.assertEqual(#party.messages, 3, "return-to-safe notice recorded")
                T.assertEqual(#errorMsgs, 2, "no UIErrorsFrame flash when returning to Group Loot")

                ns.Actions.ResetPartyLootAlert()
                _G.UIErrorsFrame = nil
                _G.PlaySound = nil
            end,
        },
        {
            name = "ReinvitePartyMembers filters self/current group and enforces cooldown, and ShareAllQuestsWithParty staggers and throttles",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local now = 100
                _G.GetTime = function() return now end

                local invited = {}
                ns.Actions.InvitePlayer = function(key)
                    table.insert(invited, key)
                end

                local pendingTimers = {}
                _G.C_Timer = {
                    After = function(delay, fn)
                        table.insert(pendingTimers, { delay = delay, fn = fn })
                    end,
                }

                -- Create & archive a party with 2 other members
                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                Mock.SetUnit("party1", { name = "Borin Ironbrook", class = "HUNTER", guid = "Player-1001-0000BBBB" })
                Mock.SetUnit("party2", { name = "Kaelen", class = "PRIEST", guid = "Player-1001-0000CCCC" })
                local p = ns.Store.SyncActiveParty("Party-REINV")
                ns.Store.RecordPartyMessage("Borin Ironbrook-Camelot", "Borin Ironbrook", "HUNTER", "gg!")
                ns.Store.ArchiveActiveParty()
                Mock.SetState({ inGroup = false })

                local cands = ns.Actions.GetReinviteCandidates(p)
                T.assertEqual(#cands, 2, "2 non-self reinvite candidates")

                local n1 = ns.Actions.ReinvitePartyMembers(p)
                T.assertEqual(n1, 2, "scheduled 2 reinvites")
                T.assertEqual(#invited, 1, "first invite sent immediately, second staggered")
                T.assertEqual(#pendingTimers, 1, "stagger timer queued for second invite")
                pendingTimers[1].fn()
                T.assertEqual(#invited, 2, "second invite sent when stagger fires")

                -- Immediate repeat blocked by cooldown
                local n2 = ns.Actions.ReinvitePartyMembers(p)
                T.assertEqual(n2, 0, "cooldown blocks immediate reinvite spam")

                -- Quest sharing
                pendingTimers = {}
                local pushed = {}
                local selectedQuest = 999
                _G.C_QuestLog = {
                    GetNumQuestLogEntries = function() return 3 end,
                    GetInfo = function(idx)
                        if idx == 1 then return { isHeader = true, title = "Deadmines" } end
                        if idx == 2 then return { questID = 101, title = "The Defias Brotherhood", level = 22, suggestedGroup = 5 } end
                        if idx == 3 then return { questID = 102, title = "Red Silk Bandanas", level = 17 } end
                    end,
                    IsPushableQuest = function(id) return id == 101 or id == 102 end,
                    IsOnMap = function(id) return id == 101 end,
                    GetQuestTagInfo = function(id)
                        if id == 101 then return { tagID = 81, tagName = "Dungeon" } end
                        return nil
                    end,
                    GetSelectedQuest = function() return selectedQuest end,
                    SetSelectedQuest = function(id) selectedQuest = id end,
                }
                _G.QuestLogPushQuest = function()
                    table.insert(pushed, selectedQuest)
                end

                local qs = ns.Actions.GetShareableQuests()
                T.assertEqual(#qs, 2, "found 2 shareable quests (header skipped)")
                T.assertTrue(qs[1].isOnMap, "first quest flagged isOnMap")
                T.assertEqual(qs[1].level, 22, "captures quest level")
                T.assertEqual(qs[1].tagSuffix, "D", "captures dungeon tag suffix")
                T.assertEqual(qs[2].level, 17, "captures second quest level")
                T.assertNil(qs[2].tagSuffix, "regular quest has no tag suffix")

                Mock.SetState({ inGroup = true })
                local shared = ns.Actions.ShareAllQuestsWithParty(false)
                T.assertEqual(shared, 2, "sharing 2 quests")
                T.assertEqual(#pushed, 1, "first quest pushed immediately, second staggered")
                pendingTimers[1].fn()
                T.assertEqual(#pushed, 2, "second quest pushed on stagger timer")
                T.assertEqual(selectedQuest, 999, "original selected quest restored")

                -- Immediate repeat blocked by cooldown
                T.assertEqual(ns.Actions.ShareAllQuestsWithParty(false), 0, "cooldown blocks immediate quest-share spam")

                -- Role assignment (self always allowed in group; others require CanManageGroup)
                local roleCalls = {}
                _G.UnitSetRole = function(unit, role)
                    table.insert(roleCalls, unit .. ":" .. role)
                    return true
                end
                T.assertTrue(ns.Actions.SetPartyRole("HEALER"), "self can set own role in group")
                T.assertEqual(roleCalls[1], "player:HEALER", "UnitSetRole called on player")
                T.assertFalse(ns.Actions.SetPartyRole("INVALID"), "rejects invalid role token")
            end,
        },
        {
            name = "ShareAllQuestsWithParty retries quests when a party member reports busy",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local now = 500
                _G.GetTime = function() return now end
                _G.ERR_QUEST_PUSH_BUSY_S = "%s is busy."

                local pendingTimers = {}
                _G.C_Timer = {
                    After = function(delay, fn)
                        table.insert(pendingTimers, { delay = delay, fn = fn })
                    end,
                }

                local pushed = {}
                local selectedQuest = 777
                _G.C_QuestLog = {
                    GetNumQuestLogEntries = function() return 2 end,
                    GetInfo = function(idx)
                        if idx == 1 then return { questID = 201, title = "Quest One" } end
                        if idx == 2 then return { questID = 202, title = "Quest Two" } end
                    end,
                    IsPushableQuest = function() return true end,
                    IsOnMap = function() return true end,
                    GetSelectedQuest = function() return selectedQuest end,
                    SetSelectedQuest = function(id) selectedQuest = id end,
                }
                _G.QuestLogPushQuest = function()
                    table.insert(pushed, selectedQuest)
                end

                Mock.SetState({ inGroup = true })
                local shared = ns.Actions.ShareAllQuestsWithParty(false)
                T.assertEqual(shared, 2, "initial batch reports 2 quests")
                T.assertEqual(#pushed, 1, "first quest pushed immediately")
                T.assertEqual(pushed[1], 201, "pushed quest 201 first")

                -- Second Share All while session is still active is rejected even after cooldown elapses
                now = 510
                T.assertEqual(ns.Actions.ShareAllQuestsWithParty(false), 0, "rejects overlapping Share All while batch is active")

                -- Advance stagger timer to push quest 202, then simulate delayed busy message
                pendingTimers[1].fn()
                T.assertEqual(#pushed, 2, "second quest pushed on stagger timer")
                T.assertEqual(pushed[2], 202, "pushed quest 202 second")
                T.assertEqual(selectedQuest, 777, "selected quest restored after pass")

                local queued = ns.Actions.HandleQuestPushInfoMessage("Bob is busy.")
                T.assertTrue(queued, "busy message conservatively queues ambiguous pushed quests for retry")
                -- Duplicate busy message in same pass does not duplicate retry entries
                T.assertFalse(ns.Actions.HandleQuestPushInfoMessage("Alice is busy."), "duplicate busy in same pass deduplicated")

                -- Settle timer schedules retry timer, which conservatively re-pushes both 201 and 202
                pendingTimers[2].fn()
                T.assertEqual(#pendingTimers, 3, "retry delay timer scheduled after settle")
                pendingTimers[3].fn()
                T.assertEqual(#pushed, 3, "first candidate quest 201 retried")
                T.assertEqual(pushed[3], 201, "retried quest 201 first")
                pendingTimers[4].fn()
                T.assertEqual(#pushed, 4, "second candidate quest 202 retried")
                T.assertEqual(pushed[4], 202, "retried quest 202 second")
                T.assertEqual(selectedQuest, 777, "selected quest restored after retry pass")

                -- Final settle clears session cleanly so a new batch is allowed
                pendingTimers[5].fn()
                now = 520
                T.assertEqual(ns.Actions.ShareAllQuestsWithParty(false), 2, "allows new batch after active session settles")
            end,
        },
        {
            name = "Auto-accept shared quests respects setting, Shift bypass, and party-player check",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local acceptedCount = 0
                local confirmedCount = 0
                local hiddenPopups = {}
                local shiftHeld = false
                local npcIsPlayer = true
                local npcInParty = true

                _G.AcceptQuest = function() acceptedCount = acceptedCount + 1 end
                _G.ConfirmAcceptQuest = function() confirmedCount = confirmedCount + 1 end
                _G.StaticPopup_Hide = function(which) table.insert(hiddenPopups, which) end
                _G.IsShiftKeyDown = function() return shiftHeld end
                _G.QuestGetAutoAccept = function() return false end
                _G.GetTitleText = function() return "The Defias Brotherhood" end
                _G.UnitExists = function(u) return u == "questnpc" end
                _G.UnitIsPlayer = function(u) return u == "questnpc" and npcIsPlayer end
                _G.UnitInParty = function(u) return u == "questnpc" and npcInParty end
                _G.UnitInRaid = function() return false end

                Mock.SetState({ inGroup = true })

                -- Disabled by default
                T.assertFalse(ns.Store.GetAutoAcceptSharedQuests(), "auto-accept disabled by default")
                T.assertFalse(ns.Actions.HandleQuestDetail(), "does not auto-accept when disabled")
                T.assertFalse(ns.Actions.HandleQuestAcceptConfirm("Bob", "Escort Quest"), "does not auto-confirm when disabled")
                T.assertEqual(acceptedCount, 0, "AcceptQuest not called while disabled")

                -- Enable auto-accept
                ns.Store.SetAutoAcceptSharedQuests(true)
                T.assertTrue(ns.Store.GetAutoAcceptSharedQuests(), "auto-accept enabled")

                -- Ignores regular NPC quest givers
                npcIsPlayer = false
                T.assertFalse(ns.Actions.HandleQuestDetail(), "ignores non-player NPC quest offers")
                T.assertEqual(acceptedCount, 0, "AcceptQuest not called for NPC")

                -- Accepts shared quest from a party member
                npcIsPlayer = true
                T.assertTrue(ns.Actions.HandleQuestDetail(), "auto-accepts quest shared by party member")
                T.assertEqual(acceptedCount, 1, "AcceptQuest called once")

                -- Shift bypasses both normal shared quests and escort confirmations
                shiftHeld = true
                T.assertFalse(ns.Actions.HandleQuestDetail(), "Shift bypasses auto-accept on QUEST_DETAIL")
                T.assertFalse(ns.Actions.HandleQuestAcceptConfirm("Bob", "Escort Quest"), "Shift bypasses auto-confirm on QUEST_ACCEPT_CONFIRM")
                T.assertEqual(acceptedCount, 1, "AcceptQuest not called when Shift held")
                T.assertEqual(confirmedCount, 0, "ConfirmAcceptQuest not called when Shift held")

                -- Confirms escort quest when Shift is not held
                shiftHeld = false
                T.assertTrue(ns.Actions.HandleQuestAcceptConfirm("Bob", "Escort Quest"), "auto-confirms escort quest from party")
                T.assertEqual(confirmedCount, 1, "ConfirmAcceptQuest called once")
                T.assertEqual(hiddenPopups[1], "QUEST_ACCEPT", "hides QUEST_ACCEPT static popup")
            end,
        },
        {
            name = "Party Sync state, start/stop actions, and UnitPhaseReason descriptions work cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local startCalls, stopCalls = 0, 0
                local sessionExists, canStart, canStop = false, true, false
                _G.C_QuestSession = {
                    Exists = function() return sessionExists end,
                    HasJoined = function() return sessionExists end,
                    CanStart = function() return canStart end,
                    CanStop = function() return canStop end,
                    HasPendingCommand = function() return false end,
                    RequestSessionStart = function()
                        startCalls = startCalls + 1
                        sessionExists = true
                        canStart = false
                        canStop = true
                    end,
                    RequestSessionStop = function()
                        stopCalls = stopCalls + 1
                        sessionExists = false
                        canStart = true
                        canStop = false
                    end,
                }

                -- Requires being in a group to start
                Mock.SetState({ inGroup = false })
                T.assertFalse(ns.Actions.StartPartySync(), "cannot start Party Sync while solo")
                T.assertEqual(startCalls, 0, "RequestSessionStart not called solo")

                Mock.SetState({ inGroup = true })
                local st1 = ns.Actions.GetPartySyncState()
                T.assertTrue(st1.canStart and not st1.exists, "reports canStart before session")
                T.assertTrue(ns.Actions.StartPartySync(), "starts Party Sync when in group and allowed")
                T.assertEqual(startCalls, 1, "RequestSessionStart called once")

                local st2 = ns.Actions.GetPartySyncState()
                T.assertTrue(st2.exists and st2.canStop, "reports active and canStop after starting")
                T.assertTrue(ns.Actions.StopPartySync(), "stops Party Sync")
                T.assertEqual(stopCalls, 1, "RequestSessionStop called once")

                -- Phase reason lookup
                local questPhase = ns.Actions.GetPhaseReasonInfo(0)
                T.assertNotNil(questPhase, "reason 0 returns quest phasing info")
                T.assertEqual(questPhase.tag, "PHASED", "reason 0 tag is PHASED")
                local shardPhase = ns.Actions.GetPhaseReasonInfo(1)
                T.assertEqual(shardPhase.tag, "SHARD", "reason 1 tag is SHARD")
                T.assertNil(ns.Actions.GetPhaseReasonInfo(nil), "nil reason returns nil")
            end,
        },
        {
            name = "UninviteMember and PromoteMemberToLeader preserve WoW: Forever surnames when UnitName omits them",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                Mock.SetState({ inGroup = true, isLeader = true })
                _G.UnitIsGroupLeader = function(u) return u == "player" end
                _G.GetNumGroupMembers = function() return 2 end

                local kicked, promoted = {}, {}
                local kickedExact, promotedExact = {}, {}
                _G.C_PartyInfo = _G.C_PartyInfo or {}
                _G.C_PartyInfo.UninviteUnit = function(target, _reason, exact)
                    table.insert(kicked, target)
                    table.insert(kickedExact, exact)
                end
                _G.C_PartyInfo.PromoteToLeader = function(target, exact)
                    table.insert(promoted, target)
                    table.insert(promotedExact, exact)
                end

                local targetGuid = "Player-1001-0000BRIG"
                _G.UnitExists = function(u) return u == "player" or u == "party1" end
                _G.UnitGUID = function(u)
                    if u == "party1" then return targetGuid end
                    if u == "player" then return "Player-1001-0000SELF" end
                    return nil
                end
                -- Simulate WoW: Forever first-name-only UnitName() while GetPlayerInfoByGUID has full surname
                _G.UnitName = function(u)
                    if u == "party1" then return "Brigadier", nil end
                    if u == "player" then return "Rawand", nil end
                    return nil
                end
                _G.UnitFullName = nil
                _G.GetPlayerInfoByGUID = function(g)
                    if g == targetGuid then
                        return "Hunter", "HUNTER", "Human", "Human", 2, "Brigadier Brownbottom", "Camelot"
                    end
                    return nil
                end

                T.assertTrue(ns.Actions.UninviteMember("Brigadier Brownbottom-Camelot", "Brigadier Brownbottom", targetGuid), "uninvites surname player by GUID")
                T.assertEqual(kicked[1], "Brigadier Brownbottom", "passes full surname to C_PartyInfo.UninviteUnit instead of first-name-only")
                T.assertTrue(kickedExact[1] == true, "passes exactNameMatch=true to C_PartyInfo.UninviteUnit")

                T.assertTrue(ns.Actions.UninviteMember("Brigadier Brownbottom-Camelot", "Brigadier Brownbottom", nil), "uninvites surname player even without GUID")
                T.assertEqual(kicked[2], "Brigadier Brownbottom", "name fallback resolves full surname")
                T.assertTrue(kickedExact[2] == true, "name fallback also passes exactNameMatch=true")

                T.assertTrue(ns.Actions.PromoteMemberToLeader("Brigadier Brownbottom-Camelot", "Brigadier Brownbottom", targetGuid), "promotes surname player")
                T.assertEqual(promoted[1], "Brigadier Brownbottom", "passes full surname to C_PartyInfo.PromoteToLeader")
                T.assertTrue(promotedExact[1] == true, "passes exactNameMatch=true to C_PartyInfo.PromoteToLeader")

                -- When GetRealmName() is empty on WoW: Forever, do not append -Realm suffix from GetPlayerInfoByGUID
                _G.GetRealmName = function() return "" end
                T.assertTrue(ns.Actions.UninviteMember("Brigadier Brownbottom", "Brigadier Brownbottom", targetGuid), "uninvites when GetRealmName() is empty")
                T.assertEqual(kicked[3], "Brigadier Brownbottom", "omits -Realm suffix when own realm is empty")
                T.assertTrue(kickedExact[3] == true, "still passes exactNameMatch=true when own realm is empty")

                -- Category-scoped IsSelfGroupLeader passes category through to UnitIsGroupLeader
                local seenCat = nil
                _G.UnitIsGroupLeader = function(u, cat)
                    seenCat = cat
                    return u == "player" and cat == 1
                end
                T.assertTrue(ns.Actions.IsSelfGroupLeader(1), "IsSelfGroupLeader honors Home party category")
                T.assertEqual(seenCat, 1, "forwarded category 1 to UnitIsGroupLeader")
                T.assertFalse(ns.Actions.IsSelfGroupLeader(2), "IsSelfGroupLeader returns false for non-leader category")
            end,
        },
    })
end
