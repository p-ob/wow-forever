---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/Actions", {
        {
            name = "GetJoinedChannelInfo and GetAvailableSendTargets resolve sharded channels and skip disabled/hidden ones",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperActions()
                ns.Store.Init()

                Mock.SetState({ inGroup = true, inRaid = false })
                _G.IsInGuild = function() return true end
                _G.GetChannelList = function()
                    return 1, "General - Durotar", false,
                        5, "LookingForGroup 52", false,
                        6, "Trade - City", true, -- disabled
                        7, "CKH1L1244289Z1441", false -- hidden addon channel
                end

                local lfgInfo = ns.Actions.GetJoinedChannelInfo("LFG")
                T.assertTrue(lfgInfo ~= nil, "LFG resolved from sharded LookingForGroup 52")
                T.assertEqual(lfgInfo.index, 5, "channel index")
                T.assertEqual(lfgInfo.shard, "52", "shard extracted")
                T.assertNil(ns.Actions.GetJoinedChannelInfo("Trade"), "disabled channel ignored")
                T.assertNil(ns.Actions.GetJoinedChannelInfo(""), "empty channel returns nil")

                local targets = ns.Actions.GetAvailableSendTargets()
                local labels = {}
                for i = 1, #targets do
                    labels[targets[i].label] = true
                end
                T.assertTrue(labels["Say"] and labels["Yell"] and labels["Party"] and labels["Guild"], "core targets present")
                T.assertTrue(labels["General"] and labels["LFG"], "joined channels present")
                T.assertNil(labels["Trade"], "disabled Trade omitted")
                T.assertNil(labels["CKH1L1244289Z1441"], "hidden addon channel omitted")
            end,
        },
        {
            name = "SendChat, SendWhisper, SendGroupChat, and JoinChannel enforce validation, lockdown, and routing",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperActions()
                ns.Store.Init()

                _G.GetChannelList = function()
                    return 5, "LookingForGroup 52", false
                end
                local sent = {}
                local lockdown = false
                _G.C_ChatInfo = {
                    InChatMessagingLockdown = function() return lockdown end,
                    SendChatMessage = function(msg, ctype, _, target)
                        table.insert(sent, { msg = msg, ctype = ctype, target = target })
                    end,
                }
                local joined = {}
                _G.JoinPermanentChannel = function(name) table.insert(joined, name) end

                -- Validation & channel index resolution
                T.assertFalse(ns.Actions.SendChat("   ", "SAY"), "blank rejected")
                T.assertFalse(ns.Actions.SendChat("/dance", "SAY"), "slash rejected")
                T.assertFalse(ns.Actions.SendChat("hello", "CHANNEL", "Trade"), "unjoined channel rejected")
                T.assertTrue(ns.Actions.SendChat("LFM Onyxia", "CHANNEL", "LFG"), "channel message sent")
                T.assertEqual(sent[1].target, "5", "LFG resolved to channel index 5")

                -- SendWhisper prefers display name from player record
                T.assertTrue(ns.Actions.SendWhisper("Borin-Camelot", { name = "Borin Ironbrook" }, "inv pls"), "whisper sent")
                T.assertEqual(sent[2].ctype, "WHISPER", "whisper chatType")
                T.assertEqual(sent[2].target, "Borin Ironbrook", "whisper target uses player.name")

                -- Chat lockdown guard
                lockdown = true
                T.assertFalse(ns.Actions.SendChat("hello", "SAY"), "blocked during chat lockdown")

                -- JoinChannel alias mapping
                T.assertTrue(ns.Actions.JoinChannel("LFG"), "JoinChannel LFG requested")
                T.assertEqual(joined[1], "LookingForGroup", "LFG maps to LookingForGroup")
                T.assertTrue(ns.Actions.JoinChannel("Trade (Services)"), "JoinChannel Trade (Services)")
                T.assertEqual(joined[2], "Services", "Trade (Services) maps to Services")
                T.assertFalse(ns.Actions.JoinChannel(""), "empty channel name rejected")

                -- SendGroupChat routes INSTANCE_CHAT / RAID / PARTY and rejects when solo
                lockdown = false
                sent = {}
                Mock.SetState({ inGroup = true, inRaid = false, inInstanceGroup = false })
                T.assertTrue(ns.Actions.SendGroupChat("pulling"), "sends to party")
                T.assertEqual(sent[1].ctype, "PARTY", "routed to PARTY")

                Mock.SetState({ inGroup = true, inRaid = true, inInstanceGroup = false })
                T.assertTrue(ns.Actions.SendGroupChat("ready"), "sends to raid")
                T.assertEqual(sent[2].ctype, "RAID", "routed to RAID")

                Mock.SetState({ inGroup = true, inRaid = false, inInstanceGroup = true })
                T.assertTrue(ns.Actions.SendGroupChat("bg"), "sends to instance chat")
                T.assertEqual(sent[3].ctype, "INSTANCE_CHAT", "routed to INSTANCE_CHAT")

                Mock.SetState({ inGroup = false, inRaid = false, inInstanceGroup = false })
                T.assertFalse(ns.Actions.SendGroupChat("anyone?"), "blocked when solo")
            end,
        },
        {
            name = "Raid Warning is offered and sent only for raid leaders/assistants",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperActions()
                ns.Store.Init()

                local sent = {}
                _G.C_ChatInfo = {
                    InChatMessagingLockdown = function() return false end,
                    SendChatMessage = function(msg, ctype)
                        table.insert(sent, { msg = msg, ctype = ctype })
                    end,
                }
                local isLeader, isAssist = false, false
                _G.UnitIsGroupLeader = function() return isLeader end
                _G.UnitIsGroupAssistant = function() return isAssist end
                local origPrint = _G.print
                _G.print = function() end

                local function hasRaidWarningTarget()
                    local targets = ns.Actions.GetAvailableSendTargets()
                    for i = 1, #targets do
                        if targets[i].chatType == "RAID_WARNING" then
                            return true
                        end
                    end
                    return false
                end

                -- Party leader (not a raid) cannot raid warn
                Mock.SetState({ inGroup = true, inRaid = false })
                isLeader = true
                T.assertFalse(ns.Actions.CanSendRaidWarning(), "party leader cannot raid warn")
                T.assertFalse(hasRaidWarningTarget(), "no RW target in party")

                -- Plain raid member cannot raid warn
                Mock.SetState({ inGroup = true, inRaid = true })
                isLeader = false
                T.assertFalse(ns.Actions.CanSendRaidWarning(), "raid member cannot raid warn")
                T.assertFalse(hasRaidWarningTarget(), "no RW target for raid member")
                T.assertFalse(ns.Actions.SendRaidWarning("nope"), "SendRaidWarning blocked for raid member")
                T.assertEqual(#sent, 0, "nothing sent without permission")

                -- Raid assistant and raid leader can raid warn
                isAssist = true
                T.assertTrue(ns.Actions.CanSendRaidWarning(), "raid assistant can raid warn")
                isAssist = false
                isLeader = true
                T.assertTrue(ns.Actions.CanSendRaidWarning(), "raid leader can raid warn")
                T.assertTrue(hasRaidWarningTarget(), "RW target offered to raid leader")
                T.assertTrue(ns.Actions.SendRaidWarning("Spread out!"), "raid warning sent")
                T.assertEqual(sent[1].ctype, "RAID_WARNING", "routed to RAID_WARNING")
                T.assertEqual(sent[1].msg, "Spread out!", "message text preserved")

                _G.print = origPrint
            end,
        },
        {
            name = "EchoChatLink builds reportable player link when lineID is valid and fallback link otherwise",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperActions()
                ns.Store.Init()

                local printed = {}
                local origPrint = _G.print
                _G.print = function(msg) table.insert(printed, tostring(msg)) end

                _G.C_ChatInfo = {
                    IsValidChatLine = function(id) return id == 555 end,
                }
                ns.Store.RecordMessage("buy gold", "Spammer-Camelot", "Trade", "Trade - City", "Player-1001-0000SPAM", 555)
                local p = ns.Store.GetPlayer("Spammer-Camelot")
                ns.Actions.EchoChatLink("Spammer-Camelot", p, p.messages[1])

                -- Non-reportable older message (after session reset so no valid session lineID exists)
                ns.Store.ResetSession()
                ns.Actions.EchoChatLink("Spammer-Camelot", p, { t = Mock.GetState().now, c = p.messages[1].c, m = "old msg" })

                _G.print = origPrint
                T.assertEqual(#printed, 2, "two echo lines printed")
                T.assertTrue(printed[1]:find("|Hplayer:Spammer-Camelot:555|h", 1, true) ~= nil, "reportable link includes lineID")
                T.assertTrue(printed[1]:find("right-click name to Report", 1, true) ~= nil, "reportable hint shown")
                T.assertTrue(printed[2]:find("older session", 1, true) ~= nil, "non-reportable hint shown")
            end,
        },
        {
            name = "Officer send target and Guild header info respect C_GuildInfo.IsGuildOfficer and roster cache",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperActions()
                ns.Store.Init()

                local isOfficer = false
                _G.IsInGuild = function() return true end
                _G.GetGuildInfo = function() return "Knights of Camelot" end
                _G.GetNumGuildMembers = function() return 12, 4 end
                _G.GetGuildRosterInfo = function(i)
                    return "Member" .. i .. "-Camelot", nil, nil, nil, nil, nil, nil, nil, (i <= 4), nil, nil, nil, nil, nil, nil, nil, "Player-1001-000" .. i
                end
                _G.C_GuildInfo = {
                    IsGuildOfficer = function() return isOfficer end,
                    GetMOTD = function() return "Raid tonight at 8pm!" end,
                }

                ns.Actions.RefreshGuildCache()
                local gName, gOnline, gTotal, gMotd = ns.Actions.GetGuildHeaderInfo()
                T.assertEqual(gName, "Knights of Camelot", "guild name resolved")
                T.assertEqual(gOnline, 4, "online count resolved")
                T.assertEqual(gTotal, 12, "total guild count resolved")
                T.assertEqual(gMotd, "Raid tonight at 8pm!", "MOTD resolved")

                local function hasOfficerTarget()
                    local targets = ns.Actions.GetAvailableSendTargets()
                    for i = 1, #targets do
                        if targets[i].chatType == "OFFICER" then
                            return true
                        end
                    end
                    return false
                end

                T.assertFalse(ns.Actions.CanSpeakInOfficerChat(), "non-officer cannot speak in officer chat")
                T.assertFalse(hasOfficerTarget(), "Officer omitted for non-officers")

                isOfficer = true
                T.assertTrue(ns.Actions.CanSpeakInOfficerChat(), "officer can speak in officer chat")
                T.assertTrue(hasOfficerTarget(), "Officer included for guild officers")

                _G.GetGuildInfo = nil
                _G.GetNumGuildMembers = nil
                _G.GetGuildRosterInfo = nil
            end,
        },
    })
end
