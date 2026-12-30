---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/Actions", {
        {
            name = "GetJoinedChannelInfo and GetAvailableSendTargets resolve sharded channels and skip disabled/hidden ones",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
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
                local ns = Mock.LoadSquawkerActions()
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
                local ns = Mock.LoadSquawkerActions()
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
                local ns = Mock.LoadSquawkerActions()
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
                local ns = Mock.LoadSquawkerActions()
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
        {
            name = "ExecuteSlashCommand handles /roll, /me, shorthands, utilities, emotes, and SlashCmdList, returning false for protected commands",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local rolls, sent, emotes, reloaded, played, slashCalls = {}, {}, {}, 0, 0, {}
                local lockdown = false
                _G.RandomRoll = function(lo, hi) table.insert(rolls, { lo = lo, hi = hi }) end
                _G.C_ChatInfo = {
                    InChatMessagingLockdown = function() return lockdown end,
                    SendChatMessage = function(msg, ctype, _, target)
                        table.insert(sent, { msg = msg, ctype = ctype, target = target })
                    end,
                }
                _G.DoEmote = function(token, target) table.insert(emotes, { token = token, target = target }) end
                _G.C_UI = { Reload = function() reloaded = reloaded + 1 end }
                _G.RequestTimePlayed = function() played = played + 1 end
                _G.EMOTE1_TOKEN = "DANCE"
                _G.EMOTE1_CMD1 = "/dance"
                _G.hash_EmoteTokenList = { ["/WAVE"] = "WAVE" }
                _G.SlashCmdList = {
                    MYADDON = function(msg) table.insert(slashCalls, msg) end,
                }
                _G.SLASH_MYADDON1 = "/myaddon"
                _G.SLASH_MYADDON2 = "/ma"
                local origPrint = _G.print
                _G.print = function() end

                -- /roll variants
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/roll"), "/roll handled")
                T.assertEqual(rolls[1].lo, 1, "default min 1")
                T.assertEqual(rolls[1].hi, 100, "default max 100")

                T.assertTrue(ns.Actions.ExecuteSlashCommand("/roll 50"), "/roll 50 handled")
                T.assertEqual(rolls[2].lo, 1, "single arg min 1")
                T.assertEqual(rolls[2].hi, 50, "single arg max 50")

                T.assertTrue(ns.Actions.ExecuteSlashCommand("/roll 10 20"), "/roll 10 20 handled")
                T.assertEqual(rolls[3].lo, 10, "range space min 10")
                T.assertEqual(rolls[3].hi, 20, "range space max 20")

                T.assertTrue(ns.Actions.ExecuteSlashCommand("/rnd 5-15"), "/rnd 5-15 handled")
                T.assertEqual(rolls[4].lo, 5, "range dash min 5")
                T.assertEqual(rolls[4].hi, 15, "range dash max 15")

                -- /me & lockdown
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/me waves hello"), "/me handled")
                T.assertEqual(sent[1].ctype, "EMOTE", "/me sends EMOTE")
                T.assertEqual(sent[1].msg, "waves hello", "/me text preserved")
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/me"), "empty /me consumed without error")
                T.assertEqual(#sent, 1, "empty /me sends nothing")

                lockdown = true
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/me blocked"), "locked /me handled without handoff")
                T.assertEqual(#sent, 1, "locked /me sends nothing")
                lockdown = false

                -- Chat shorthands
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/s hi there"), "/s handled")
                T.assertEqual(sent[2].ctype, "SAY", "/s routes to SAY")
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/w Borin inv pls"), "/w handled")
                T.assertEqual(sent[3].ctype, "WHISPER", "/w routes to WHISPER")
                T.assertEqual(sent[3].target, "Borin", "/w target parsed")
                T.assertEqual(sent[3].msg, "inv pls", "/w message parsed")
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/2 WTS Linen Cloth"), "/2 handled")
                T.assertEqual(sent[4].ctype, "CHANNEL", "/2 routes to CHANNEL")
                T.assertEqual(sent[4].target, "2", "/2 targets channel 2")
                T.assertEqual(sent[4].msg, "WTS Linen Cloth", "/2 message parsed")
                _G.ChatEdit_GetLastTellTarget = function() return "Borin-Camelot" end
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/r on my way"), "/r handled")
                T.assertEqual(sent[5].ctype, "WHISPER", "/r routes to WHISPER")
                T.assertEqual(sent[5].target, "Borin-Camelot", "/r replies to last tell target")
                T.assertEqual(sent[5].msg, "on my way", "/r message parsed")
                _G.ChatEdit_GetLastTellTarget = nil
                T.assertFalse(ns.Actions.ExecuteSlashCommand("/s"), "bare /s falls back to Blizzard")

                -- Utilities
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/afk grabbing coffee"), "/afk handled")
                T.assertEqual(sent[6].ctype, "AFK", "/afk sends AFK")
                T.assertEqual(sent[6].msg, "grabbing coffee", "/afk message preserved")
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/dnd"), "/dnd bare handled")
                T.assertEqual(sent[7].ctype, "DND", "/dnd sends DND")
                T.assertEqual(sent[7].msg, "", "bare /dnd sends empty message")
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/rl"), "/rl handled")
                T.assertEqual(reloaded, 1, "C_UI.Reload called")
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/played"), "/played handled")
                T.assertEqual(played, 1, "RequestTimePlayed called")

                -- Built-in emotes (hash table + EMOTE*_CMD* fallback)
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/wave Thrall"), "/wave via hash_EmoteTokenList")
                T.assertEqual(emotes[1].token, "WAVE", "WAVE token")
                T.assertEqual(emotes[1].target, "Thrall", "emote target preserved")
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/dance"), "/dance via EMOTE*_CMD* fallback")
                T.assertEqual(emotes[2].token, "DANCE", "DANCE token")
                T.assertNil(emotes[2].target, "no target when omitted")

                -- Addon SlashCmdList
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/ma status"), "addon SlashCmdList alias handled")
                T.assertEqual(slashCalls[1], "status", "args passed to SlashCmdList handler")

                -- Protected / unknown commands return false for Blizzard handoff
                T.assertFalse(ns.Actions.ExecuteSlashCommand("/cast Fireball"), "protected /cast not handled natively")
                T.assertFalse(ns.Actions.ExecuteSlashCommand("hello"), "non-slash returns false")

                _G.RandomRoll = nil
                _G.DoEmote = nil
                _G.C_UI = nil
                _G.RequestTimePlayed = nil
                _G.EMOTE1_TOKEN = nil
                _G.EMOTE1_CMD1 = nil
                _G.hash_EmoteTokenList = nil
                _G.SlashCmdList = nil
                _G.SLASH_MYADDON1 = nil
                _G.SLASH_MYADDON2 = nil
                _G.print = origPrint
            end,
        },
        {
            name = "Language helpers resolve known/default languages and SendChat passes languageID for SAY/YELL",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local sent = {}
                _G.GetDefaultLanguage = function() return "Common", 7 end
                _G.GetNumLanguages = function() return 2 end
                _G.GetLanguageByIndex = function(i)
                    if i == 1 then return "Common", 7 end
                    if i == 2 then return "Darnassian", 2 end
                end
                _G.C_ChatInfo = {
                    InChatMessagingLockdown = function() return false end,
                    CanPlayerSpeakLanguage = function(id) return id == 7 or id == 2 end,
                    SendChatMessage = function(msg, ctype, langId, target)
                        table.insert(sent, { msg = msg, ctype = ctype, langId = langId, target = target })
                    end,
                }

                local langs = ns.Actions.GetKnownLanguages()
                T.assertEqual(#langs, 2, "2 known languages")
                T.assertTrue(langs[1].isDefault, "Common marked default")
                T.assertFalse(langs[2].isDefault, "Darnassian non-default")
                T.assertTrue(ns.Actions.IsDefaultLanguage(7, "Common"), "Common is default")
                T.assertFalse(ns.Actions.IsDefaultLanguage(2, "Darnassian"), "Darnassian is not default")
                T.assertTrue(ns.Actions.CanUnderstandLanguage(2, "Darnassian"), "understands Darnassian")
                T.assertFalse(ns.Actions.CanUnderstandLanguage(1, "Orcish"), "does not understand Orcish")

                T.assertTrue(ns.Actions.SendChat("Ishnu-alah", "SAY", nil, 2), "SAY sent with Darnassian")
                T.assertEqual(sent[1].langId, 2, "SAY forwards languageID")
                T.assertTrue(ns.Actions.SendChat("Raid time", "GUILD", nil, 2), "GUILD ignores languageID")
                T.assertNil(sent[2].langId, "GUILD sends nil languageID")

                -- Long message >255 bytes auto-splits across multiple SendChatMessage calls with same languageID
                local longMsg = string.rep("hello ", 55) -- 330 bytes
                local beforeCount = #sent
                T.assertTrue(ns.Actions.SendChat(longMsg, "SAY", nil, 2), "long SAY succeeds")
                T.assertEqual(#sent - beforeCount, 2, "330-byte message split into 2 sends")
                T.assertTrue(#sent[beforeCount + 1].msg <= 255 and #sent[beforeCount + 2].msg <= 255, "each chunk <= 255 bytes")
                T.assertEqual(sent[beforeCount + 1].langId, 2, "chunk 1 preserves languageID")
                T.assertEqual(sent[beforeCount + 2].langId, 2, "chunk 2 preserves languageID")

                _G.GetDefaultLanguage = nil
                _G.GetNumLanguages = nil
                _G.GetLanguageByIndex = nil
            end,
        },
        {
            name = "JoinChannel, LeaveChannel, /join, /leave, and GetOnlineGuildMembers work cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local joined, left = {}, {}
                _G.JoinPermanentChannel = function(name, pass)
                    table.insert(joined, { name = name, pass = pass })
                end
                _G.LeaveChannelByName = function(name)
                    table.insert(left, name)
                end
                _G.GetChannelList = function()
                    return 4, "world", false, 5, "LookingForGroup 52", false
                end
                local origPrint = _G.print
                _G.print = function() end

                T.assertTrue(ns.Actions.ExecuteSlashCommand("/join healerchat secretpw"), "/join with password handled")
                T.assertEqual(joined[1].name, "healerchat", "channel name parsed")
                T.assertEqual(joined[1].pass, "secretpw", "password forwarded")

                T.assertTrue(ns.Actions.ExecuteSlashCommand("/leave 4"), "/leave by index handled")
                T.assertEqual(left[1], "world", "resolved channel index 4 -> world")

                T.assertTrue(ns.Actions.LeaveChannel("LFG"), "LeaveChannel resolves alias/sharded channel")
                T.assertEqual(left[2], "LookingForGroup 52", "leaves raw sharded channel name")

                -- Online guild members sorted alphabetically with class/level/zone
                _G.IsInGuild = function() return true end
                _G.GetNumGuildMembers = function() return 3, 2 end
                _G.GetGuildRosterInfo = function(i)
                    if i == 1 then return "Zed-Camelot", "Officer", 1, 60, "Rogue", "Orgrimmar", "", "", true, 0, "ROGUE", nil, nil, nil, nil, nil, "Player-1001-0001" end
                    if i == 2 then return "Offlineguy-Camelot", "Member", 3, 45, "Mage", "Dalaran", "", "", false, 0, "MAGE", nil, nil, nil, nil, nil, "Player-1001-0002" end
                    if i == 3 then return "Aria-Camelot", "Raider", 2, 60, "Priest", "Ironforge", "", "", true, 0, "PRIEST", nil, nil, nil, nil, nil, "Player-1001-0003" end
                end
                ns.Actions.RefreshGuildCache()
                local online = ns.Actions.GetOnlineGuildMembers()
                T.assertEqual(#online, 2, "only online guild members included")
                T.assertEqual(online[1].name, "Aria", "sorted alphabetically (Aria first)")
                T.assertEqual(online[1].class, "PRIEST", "class preserved")
                T.assertEqual(online[1].level, 60, "level preserved")
                T.assertEqual(online[1].zone, "Ironforge", "zone preserved")
                T.assertEqual(online[2].name, "Zed", "Zed second")

                _G.JoinPermanentChannel = nil
                _G.LeaveChannelByName = nil
                _G.GetGuildRosterInfo = nil
                _G.GetNumGuildMembers = nil
                _G.print = origPrint
            end,
        },
        {
            name = "/r routes Battle.net whispers, ignores pinned DM order, and SlashCmdList handlers are pcall-protected",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local sentChat, sentBNet = {}, {}
                _G.C_ChatInfo = {
                    InChatMessagingLockdown = function() return false end,
                    SendChatMessage = function(msg, ctype, _, target)
                        table.insert(sentChat, { msg = msg, ctype = ctype, target = target })
                    end,
                }
                local origSendBNet = ns.Actions.SendBNetWhisper
                ns.Actions.SendBNetWhisper = function(bnetKey, msg, fallbackAccountID)
                    table.insert(sentBNet, { key = bnetKey, msg = msg, accountID = fallbackAccountID })
                    return true
                end

                -- Record older pinned character DM and newer Battle.net DM
                ns.Store.RecordMessage("old hi", "Alice-Camelot", "Whisper", "Whisper", "Player-1001-0001", 10)
                ns.Store.SetDMPinned("Alice-Camelot", true)
                Mock.AdvanceTime(1000)
                ns.Store.RecordBNetMessage("alex#1234", "Alex", "Alex#1234", 42, "bnet hi", false, 1)

                -- /r without ChatEdit_GetLastTellTarget replies to most recent DM (BNet), not pinned Alice
                _G.ChatEdit_GetLastTellTarget = function() return "" end
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/r omw!"), "/r handled")
                T.assertEqual(#sentBNet, 1, "sent via SendBNetWhisper instead of character WHISPER")
                T.assertEqual(sentBNet[1].key, "alex#1234", "targeted most recent BNet DM")
                T.assertEqual(sentBNet[1].msg, "omw!", "forwarded reply text")
                T.assertEqual(sentBNet[1].accountID, 42, "forwarded fallback bnetAccountID")
                T.assertEqual(#sentChat, 0, "did not send character whisper to pinned DM")

                -- Throwing third-party SlashCmdList handler is safely caught and surfaced via geterrorhandler
                local reportedErr = nil
                local origGetErr = _G.geterrorhandler
                _G.geterrorhandler = function()
                    return function(err) reportedErr = tostring(err) end
                end
                _G.SlashCmdList = {
                    BROKEN = function() error("boom") end,
                }
                _G.SLASH_BROKEN1 = "/broken"
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/broken test"), "throwing slash handler caught cleanly")
                T.assertContains(reportedErr or "", "boom", "error forwarded to geterrorhandler")

                -- IsProtectedSlashCommand detects both hash_SecureCmdList and SecureCmdList aliases
                _G.hash_SecureCmdList = { ["/CAST"] = function() end }
                _G.SecureCmdList = { USE = function() end }
                _G.SLASH_USE1 = "/use"
                local p1, c1 = ns.Actions.IsProtectedSlashCommand("/cast Fireball")
                T.assertTrue(p1, "detects /cast via hash_SecureCmdList")
                T.assertEqual(c1, "/cast", "returns normalized /cast")
                local p2, c2 = ns.Actions.IsProtectedSlashCommand("  /USE Hearthstone")
                T.assertTrue(p2, "detects /use via SecureCmdList")
                T.assertEqual(c2, "/use", "returns normalized /use")
                local p3 = ns.Actions.IsProtectedSlashCommand("/broken test")
                T.assertFalse(p3, "non-protected SlashCmdList command returns false")
                local p4 = ns.Actions.IsProtectedSlashCommand("plain message")
                T.assertFalse(p4, "plain text returns false")

                ns.Actions.SendBNetWhisper = origSendBNet
                _G.geterrorhandler = origGetErr
                _G.ChatEdit_GetLastTellTarget = nil
                _G.SlashCmdList = nil
                _G.SLASH_BROKEN1 = nil
                _G.hash_SecureCmdList = nil
                _G.SecureCmdList = nil
                _G.SLASH_USE1 = nil
            end,
        },
        {
            name = "/bg shorthand, leading slash after shorthand, partial multi-chunk remainder, and native /inv & /who",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local sent, invited, whoSent = {}, {}, {}
                local failOnCall = nil
                local callCount = 0
                _G.C_ChatInfo = {
                    InChatMessagingLockdown = function() return false end,
                    SendChatMessage = function(msg, ctype, _, target)
                        callCount = callCount + 1
                        if failOnCall and callCount == failOnCall then
                            error("throttled")
                        end
                        table.insert(sent, { msg = msg, ctype = ctype, target = target })
                    end,
                }
                _G.C_PartyInfo = {
                    InviteUnit = function(target) table.insert(invited, target) end,
                }
                _G.C_FriendList = {
                    SetWhoToUi = function() end,
                    SendWho = function(q) table.insert(whoSent, q) end,
                }
                local origPrint = _G.print
                _G.print = function() end

                T.assertTrue(ns.Actions.ExecuteSlashCommand("/bg inc farm"), "/bg shorthand handled")
                T.assertEqual(sent[1].ctype, "INSTANCE_CHAT", "/bg maps to INSTANCE_CHAT")
                T.assertEqual(sent[1].msg, "inc farm", "/bg message body")

                -- Leading slash allowed after explicit shorthand, still blocked on direct SendChat
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/g /r/wow is cool"), "leading slash allowed after /g")
                T.assertEqual(sent[2].ctype, "GUILD", "sent to GUILD")
                T.assertEqual(sent[2].msg, "/r/wow is cool", "leading slash preserved")
                T.assertFalse(ns.Actions.SendChat("/r/wow is cool", "GUILD"), "direct SendChat still rejects leading slash")

                -- Native /inv and /who
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/inv Borin"), "/inv handled natively")
                T.assertEqual(invited[1], "Borin", "invited Borin")
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/who 60 mage"), "/who handled natively")
                T.assertEqual(whoSent[1], "60 mage", "sent /who query")

                -- Partial multi-chunk failure returns unsent remainder (both direct and via slash shorthand)
                callCount = 0
                failOnCall = 2
                local longMsg = string.rep("hello ", 55)
                local okSent, remainder = ns.Actions.SendChat(longMsg, "SAY")
                T.assertTrue(okSent, "partial send reports sent=true")
                T.assertTrue(type(remainder) == "string" and #remainder > 0, "returns unsent remainder on chunk 2 failure")

                callCount = 0
                failOnCall = 2
                local okSlash, slashRemainder = ns.Actions.ExecuteSlashCommand("/w Alice " .. longMsg)
                T.assertTrue(okSlash, "partial shorthand send handled")
                T.assertTrue(type(slashRemainder) == "string" and slashRemainder:sub(1, 9) == "/w Alice ", "preserves /w target prefix on partial shorthand failure")

                _G.print = origPrint
            end,
        },
        {
            name = "SendChat expands %t/%f, paces 3+ chunks on non-hardware channels, and /me splits long emotes",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local sent = {}
                local timers = {}
                local lockdown = false
                _G.UnitName = function(unit)
                    if unit == "target" then return "Onyxia" end
                    if unit == "focus" then return "Whelp" end
                    return nil
                end
                _G.C_ChatInfo = {
                    InChatMessagingLockdown = function() return lockdown end,
                    SendChatMessage = function(msg, ctype, _, target)
                        table.insert(sent, { msg = msg, ctype = ctype, target = target })
                    end,
                }
                _G.C_Timer = {
                    After = function(delay, fn)
                        table.insert(timers, { delay = delay, fn = fn })
                    end,
                }

                -- Token expansion on SendChat and /me
                T.assertTrue(ns.Actions.SendChat("nuke %t, cc %f", "GUILD"), "SendChat succeeds with tokens")
                T.assertEqual(sent[1].msg, "nuke Onyxia, cc Whelp", "SendChat expanded %t and %f")

                local handledEmote = ns.Actions.ExecuteSlashCommand("/me points at %t")
                T.assertTrue(handledEmote, "/me handled")
                T.assertEqual(sent[2].ctype, "EMOTE", "/me sends EMOTE")
                T.assertEqual(sent[2].msg, "points at Onyxia", "/me expanded %t")

                -- Long /me splits into multiple chunks
                sent = {}
                local longEmote = string.rep("waves ", 55)
                T.assertTrue(ns.Actions.ExecuteSlashCommand("/me " .. longEmote), "long /me handled")
                T.assertTrue(#sent >= 2, "long /me split into multiple EMOTE chunks")

                -- 3+ chunk GUILD message sends 2 immediately and paces chunk 3+ via C_Timer.After
                sent = {}
                timers = {}
                local veryLong = string.rep("chunkword ", 65) -- ~650 bytes -> 3 chunks
                T.assertTrue(ns.Actions.SendChat(veryLong, "GUILD"), "3-chunk GUILD send succeeds")
                T.assertEqual(#sent, 2, "first 2 chunks sent synchronously")
                T.assertEqual(#timers, 1, "3rd chunk scheduled via C_Timer.After")
                timers[1].fn()
                T.assertEqual(#sent, 3, "3rd chunk delivered when timer fires")

                -- Hardware-protected SAY still sends all chunks synchronously (no C_Timer)
                sent = {}
                timers = {}
                T.assertTrue(ns.Actions.SendChat(veryLong, "SAY"), "3-chunk SAY send succeeds")
                T.assertEqual(#sent, 3, "SAY sends all chunks synchronously inside hardware event")
                T.assertEqual(#timers, 0, "SAY does not defer chunks to C_Timer")

                -- ExecuteSlashCommand returns slashMeta with expanded text and resolved threadId
                sent = {}
                local okSlash, rem, meta = ns.Actions.ExecuteSlashCommand("/g pulling %t now")
                T.assertTrue(okSlash, "/g handled")
                T.assertNil(rem, "no remainder")
                T.assertNotNil(meta, "returns slashMeta for /g")
                T.assertEqual(meta.text, "pulling Onyxia now", "slashMeta.text is expanded")
                T.assertEqual(meta.threadId, "channel:Guild", "slashMeta.threadId resolves to channel:Guild")
                T.assertEqual(meta.channelName, "Guild", "slashMeta.channelName resolves to Guild")

                -- Serialized paced queue preserves A1, A2, A3, B order when B is sent before A3 timer fires
                sent = {}
                timers = {}
                local msgA = string.rep("alpha ", 95) -- 3 chunks
                T.assertTrue(ns.Actions.SendChat(msgA, "GUILD"), "3-chunk msgA sent")
                T.assertEqual(#sent, 2, "A1 and A2 sent immediately")
                T.assertTrue(ns.Actions.SendChat("msgB followup", "GUILD"), "msgB queued behind A3")
                T.assertEqual(#sent, 2, "msgB does not jump ahead of A3")
                T.assertEqual(#timers, 1, "single sequential drain timer active")
                timers[1].fn()
                T.assertEqual(#sent, 3, "A3 delivered before msgB")
                T.assertTrue(sent[3].msg:find("alpha", 1, true) ~= nil, "3rd delivered chunk is A3")
                T.assertEqual(#timers, 2, "next drain timer scheduled for msgB")
                timers[2].fn()
                T.assertEqual(#sent, 4, "msgB delivered after A3")
                T.assertEqual(sent[4].msg, "msgB followup", "4th delivered chunk is msgB")

                -- Deferred failure (lockdown before timer fires) reports failed chunks and clears queue
                sent = {}
                timers = {}
                ---@type any
                local failedReport = nil
                ns.UI = ns.UI or {}
                ns.UI.ChatWindow = ns.UI.ChatWindow or {}
                ns.UI.ChatWindow.HandleDeferredSendFailure = function(tid, chunks, prefix)
                    failedReport = { threadId = tid, chunks = chunks, prefix = prefix }
                end
                T.assertTrue(ns.Actions.SendChat(msgA, "GUILD"), "3-chunk msgA sent before lockdown")
                ns.Actions.BindDeferredSendContext("channel:Guild", "/g")
                lockdown = true
                timers[1].fn()
                T.assertNotNil(failedReport, "deferred lockdown failure invokes HandleDeferredSendFailure")
                T.assertEqual(failedReport.threadId, "channel:Guild", "reports bound threadId")
                T.assertEqual(failedReport.prefix, "/g", "reports bound slash prefix")
                T.assertEqual(#failedReport.chunks, 1, "reports undelivered 3rd chunk")
                lockdown = false

                -- Home vs Instance group category resolution for /p, /ra, /rw, /i
                local origGetActive = ns.Store.GetActiveParty
                ns.Store.GetActiveParty = function(cat)
                    if cat == 2 then
                        return { id = "inst-1", active = true, category = 2 }
                    elseif cat == 1 then
                        return { id = "home-1", active = true, category = 1, isRaid = true }
                    end
                    return { id = "inst-1", active = true, category = 2 }
                end
                local _, _, pMeta = ns.Actions.ExecuteSlashCommand("/p subgroup call")
                T.assertEqual(pMeta.threadId, "party:home-1", "/p targets home party even when instance group exists")
                T.assertEqual(pMeta.chatType, "PARTY", "/p preserves chatType PARTY")
                local _, _, iMeta = ns.Actions.ExecuteSlashCommand("/bg inc stables")
                T.assertEqual(iMeta.threadId, "party:inst-1", "/bg targets instance party")
                ns.Store.GetActiveParty = origGetActive

                -- Case-insensitive canonical DM key resolution via Store.FindPlayerByName
                ns.Store.RecordMessage("hey", "Borin-Camelot", "Whisper", "Whisper", "Player-1-0001", 901)
                local _, _, wMeta = ns.Actions.ExecuteSlashCommand("/w borin hello")
                T.assertEqual(wMeta.threadId, "dm:Borin-Camelot", "/w borin resolves canonical stored dm:Borin-Camelot key")

                _G.C_Timer = nil
            end,
        },
    })
end
