---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields
local Mock = require("wow_mock")

return function(T)
    T.suite("Actions & Helpers", {
        {
            name = "FindUnitToken matches by GUID, full name, and WoW: Forever first-name-only UnitName",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperActions()
                ns.Store.Init()

                Mock.SetState({ inGroup = true })
                Mock.SetUnit("party1", { name = "Borin", class = "HUNTER", guid = "Player-1001-0000BBBB" })
                Mock.SetUnit("target", { name = "Kael Dawn", realm = "TwistingNether", class = "MAGE", guid = "Player-1001-0000CCCC" })

                -- First-name-only match (WoW: Forever UnitName omits surname)
                local u1 = ns.Actions.FindUnitToken("Borin Ironbrook-Camelot", "Borin Ironbrook", nil)
                T.assertEqual(u1, "party1", "matches party1 by first name")

                -- GUID match takes precedence even if name differs
                local u2 = ns.Actions.FindUnitToken("Renamed-Camelot", "Renamed", "Player-1001-0000BBBB")
                T.assertEqual(u2, "party1", "matches party1 by GUID")

                -- Cross-realm target match
                local u3 = ns.Actions.FindUnitToken("Kael Dawn-TwistingNether", "Kael Dawn-TwistingNether", nil)
                T.assertEqual(u3, "target", "matches target across realms")

                -- Missing player returns nil
                T.assertNil(ns.Actions.FindUnitToken("Nobody-Camelot", "Nobody", nil), "unknown player returns nil")
            end,
        },
        {
            name = "LookupWho updates Store on match and marks recently offline on miss",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperActions()
                ns.Store.Init()

                ns.Store.RecordMessage("lfg strat", "Borin Ironbrook-Camelot", "LFG", "LookingForGroup", "Player-1001-0000BBBB", 10)
                local sentQuery = nil
                local whoResults = {}
                _G.C_FriendList = {
                    SendWho = function(q) sentQuery = q end,
                    SetWhoToUi = function() end,
                    GetNumWhoResults = function() return #whoResults end,
                    GetWhoInfo = function(i) return whoResults[i] end,
                }
                _G.DEFAULT_CHAT_FRAME = { AddMessage = function() end }

                -- 1. Successful /who match
                whoResults = {
                    {
                        fullName = "Borin Ironbrook-Camelot",
                        level = 60,
                        fullGuildName = "Knights of Camelot",
                        area = "Stratholme",
                        filename = "HUNTER",
                        classStr = "Hunter",
                        raceStr = "Orc",
                        gender = 2,
                    },
                }
                local cbFound = nil
                local started = ns.Actions.LookupWho("Borin Ironbrook-Camelot", ns.Store.GetPlayer("Borin Ironbrook-Camelot"), function(found)
                    cbFound = found
                end)
                T.assertTrue(started, "lookup started")
                T.assertTrue(ns.Actions.IsWhoPending(), "who marked pending")
                T.assertEqual(sentQuery, 'n-"Borin Ironbrook"', "sent exact name query")

                ns.Actions.OnWhoListUpdate()
                T.assertFalse(ns.Actions.IsWhoPending(), "who cleared after update")
                T.assertTrue(cbFound, "callback received found=true")
                local p = ns.Store.GetPlayer("Borin Ironbrook-Camelot")
                T.assertEqual(p.level, 60, "level stored from /who")
                T.assertEqual(p.guild, "Knights of Camelot", "guild stored from /who")
                T.assertEqual(p.lastArea, "Stratholme", "area stored from /who")

                -- 2. Miss marks player temporarily offline
                whoResults = {}
                cbFound = nil
                ns.Actions.LookupWho("Borin Ironbrook-Camelot", p, function(found)
                    cbFound = found
                end)
                ns.Actions.OnWhoListUpdate()
                T.assertFalse(cbFound, "callback received found=false")
                local pres = ns.Actions.GetPlayerPresence("Borin Ironbrook-Camelot", p)
                T.assertEqual(pres.status, "offline", "miss marks player temporarily offline")
            end,
        },
        {
            name = "Party Actions enforce leader/assistant permissions and loot settings",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperActions()
                ns.Store.Init()

                local isLeader = false
                local isAssist = false
                local setMethodCalls = {}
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
                _G.ResetInstances = function() resetCalls = resetCalls + 1 end
                _G.DEFAULT_CHAT_FRAME = { AddMessage = function() end }

                -- Non-leader cannot manage group or change loot method
                Mock.SetState({ inGroup = true, inRaid = false, inInstance = false })
                T.assertFalse(ns.Actions.IsSelfGroupLeader(), "not leader")
                T.assertFalse(ns.Actions.CanManageGroup(), "cannot manage")
                T.assertFalse(ns.Actions.SetPartyLootMethod(3), "non-leader blocked from loot method")
                T.assertFalse(ns.Actions.ResetAllInstances(), "non-leader blocked from reset")

                -- Raid assistant can manage (ready check / markers) but is not leader
                Mock.SetState({ inRaid = true })
                isAssist = true
                T.assertFalse(ns.Actions.IsSelfGroupLeader(), "assist is not leader")
                T.assertTrue(ns.Actions.CanManageGroup(), "raid assist can manage")

                -- Leader can change loot method (Master Looter defaults to self) and reset outside instance
                isLeader = true
                local mId, mLabel, tId, tLabel = ns.Actions.GetPartyLootSettings()
                T.assertEqual(mId, 2, "method id")
                T.assertEqual(mLabel, "Master Looter", "method label")
                T.assertEqual(tId, 3, "threshold id")
                T.assertEqual(tLabel, "Rare+", "threshold label")

                T.assertTrue(ns.Actions.SetPartyLootMethod(2), "leader sets master looter")
                T.assertEqual(setMethodCalls[1].master, "Aria", "master looter defaults to player")

                Mock.SetState({ inInstance = true })
                T.assertFalse(ns.Actions.ResetAllInstances(), "blocked while inside instance")
                Mock.SetState({ inInstance = false })
                T.assertTrue(ns.Actions.ResetAllInstances(), "reset succeeds outside instance")
                T.assertEqual(resetCalls, 1, "ResetInstances invoked once")
            end,
        },
        {
            name = "Chat Actions resolve joined sharded channels, send targets, and lockdown guards",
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
                _G.DEFAULT_CHAT_FRAME = { AddMessage = function() end, GetID = function() return 1 end }

                local lfgInfo = ns.Actions.GetJoinedChannelInfo("LFG")
                T.assertTrue(lfgInfo ~= nil, "LFG resolved from sharded LookingForGroup 52")
                T.assertEqual(lfgInfo.index, 5, "channel index")
                T.assertEqual(lfgInfo.shard, "52", "shard extracted")
                T.assertNil(ns.Actions.GetJoinedChannelInfo("Trade"), "disabled channel ignored")

                local targets = ns.Actions.GetAvailableSendTargets()
                local labels = {}
                for i = 1, #targets do
                    labels[targets[i].label] = true
                end
                T.assertTrue(labels["Say"] and labels["Party"] and labels["Guild"], "core targets present")
                T.assertTrue(labels["General"] and labels["LFG"], "joined channels present")
                T.assertNil(labels["Trade"], "disabled Trade omitted")
                T.assertNil(labels["CKH1L1244289Z1441"], "hidden addon channel omitted")

                -- SendChat validation & channel index resolution
                T.assertFalse(ns.Actions.SendChat("   ", "SAY"), "blank rejected")
                T.assertFalse(ns.Actions.SendChat("/dance", "SAY"), "slash rejected")
                T.assertTrue(ns.Actions.SendChat("LFM Onyxia", "CHANNEL", "LFG"), "channel message sent")
                T.assertEqual(sent[1].target, "5", "LFG resolved to channel index 5")

                lockdown = true
                T.assertFalse(ns.Actions.SendChat("hello", "SAY"), "blocked during chat lockdown")

                -- JoinChannel alias mapping
                T.assertTrue(ns.Actions.JoinChannel("LFG"), "JoinChannel LFG requested")
                T.assertEqual(joined[1], "LookingForGroup", "LFG maps to LookingForGroup")

                -- SendGroupChat routes PARTY / RAID / INSTANCE_CHAT and rejects when solo
                lockdown = false
                sent = {}
                Mock.SetState({ inGroup = true, inRaid = false })
                T.assertTrue(ns.Actions.SendGroupChat("pulling"), "sends to party")
                T.assertEqual(sent[1].ctype, "PARTY", "routed to PARTY")

                Mock.SetState({ inGroup = true, inRaid = true })
                T.assertTrue(ns.Actions.SendGroupChat("ready"), "sends to raid")
                T.assertEqual(sent[2].ctype, "RAID", "routed to RAID")

                Mock.SetState({ inGroup = false, inRaid = false })
                T.assertFalse(ns.Actions.SendGroupChat("anyone?"), "blocked when solo")

                -- Util.StripRealm
                T.assertEqual(ns.Util.StripRealm("Borin Ironbrook-Camelot"), "Borin Ironbrook", "strips realm suffix")
                T.assertEqual(ns.Util.StripRealm("Borin"), "Borin", "leaves bare name unchanged")
            end,
        },
        {
            name = "BlizzardChat audits missing groups, fixes them, and toggles visibility cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperActions()
                ns.Store.Init()

                Mock.SetState({ inInstance = false })
                _G.IsInGuild = function() return true end
                _G.GetChatWindowMessages = function()
                    return "SAY", "YELL", "LOOT"
                end
                _G.GetChannelList = function()
                    return 5, "LookingForGroup", false
                end
                local addedMsgs = {}
                local addedChans = {}
                _G.AddChatWindowMessages = function(_, grp) addedMsgs[grp] = true end
                _G.AddChatWindowChannel = function(_, ch) addedChans[ch] = true end
                _G.JoinPermanentChannel = function() end
                _G.DEFAULT_CHAT_FRAME = { AddMessage = function() end }

                local audit = ns.Actions.AuditBlizzardChatConfig()
                T.assertTrue(audit.hasIssues, "audit flags missing groups and General")
                T.assertEqual(#audit.missingChannels, 1, "missing General channel")
                T.assertEqual(audit.missingChannels[1], "General", "General flagged")

                local fixed = ns.Actions.FixBlizzardChatConfig()
                T.assertTrue(fixed, "FixBlizzardChatConfig applied fixes")
                T.assertTrue(addedMsgs["PARTY"] and addedMsgs["RAID"] and addedMsgs["WHISPER_INFORM"], "party/raid/whisper groups restored")
                T.assertTrue(addedChans["General"], "General channel re-added")

                -- Visibility toggle
                local cf1State = { alpha = 1, mouse = true, links = true }
                _G.NUM_CHAT_WINDOWS = 1
                _G.ChatFrame1 = {
                    SetAlpha = function(_, a) cf1State.alpha = a end,
                    EnableMouse = function(_, m) cf1State.mouse = m end,
                    SetHyperlinksEnabled = function(_, h) cf1State.links = h end,
                }
                ns.Store.SetHideBlizzardChat(true)
                ns.Actions.ApplyBlizzardChatVisibility()
                T.assertEqual(cf1State.alpha, 0, "hidden chat frame alpha=0")
                T.assertFalse(cf1State.mouse, "hidden chat frame mouse disabled")
                T.assertFalse(cf1State.links, "hidden chat frame hyperlinks disabled")

                ns.Store.SetHideBlizzardChat(false)
                ns.Actions.ApplyBlizzardChatVisibility()
                T.assertEqual(cf1State.alpha, 1, "shown chat frame alpha=1")
                T.assertTrue(cf1State.mouse, "shown chat frame mouse enabled")
                T.assertTrue(cf1State.links, "shown chat frame hyperlinks enabled")
            end,
        },
        {
            name = "BlizzardChat intercepts Friends/Social WHISPER and BN_WHISPER into Yapper Chat",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperActions()
                ns.Store.Init()

                local openedDM = nil
                local openedBNet = nil
                local deactivated = 0
                local chatShown = true
                ns.UI = {
                    ChatWindow = {
                        IsShown = function() return chatShown end,
                        OpenDM = function(k) openedDM = k end,
                        OpenBNetDM = function(k) openedBNet = k end,
                    },
                }
                _G.ChatEdit_DeactivateChat = function() deactivated = deactivated + 1 end
                _G.BNet_GetBNetIDAccount = function(name)
                    if name == "|Kq1|k" then
                        return 42
                    end
                    return nil
                end
                _G.BNGetNumFriends = function() return 1 end
                _G.C_BattleNet = {
                    GetFriendAccountInfo = function()
                        return {
                            bnetAccountID = 42,
                            battleTag = "rastarockit#1935",
                            accountName = "|Kq1|k",
                            gameAccountInfo = { isOnline = true, clientProgram = "App", gameAccountID = 99 },
                        }
                    end,
                }
                ns.Actions.RefreshFriendsCache()

                local function makeEditBox(chatType, tellTarget, text)
                    return {
                        GetAttribute = function(_, attr)
                            if attr == "chatType" then return chatType end
                            if attr == "tellTarget" then return tellTarget end
                            return nil
                        end,
                        GetText = function() return text or "" end,
                    }
                end

                -- 1. Battle.net whisper via kstring resolves via BNet_GetBNetIDAccount
                T.assertTrue(ns.Actions.HandleBlizzardWhisperActivate(makeEditBox("BN_WHISPER", "|Kq1|k", "")), "intercepted BN_WHISPER")
                T.assertEqual(openedBNet, "rastarockit#1935", "opened matching BNet DM")
                T.assertEqual(deactivated, 1, "deactivated Blizzard editBox")

                -- 2. Character whisper resolves via Store/NormalizePlayer
                T.assertTrue(ns.Actions.HandleBlizzardWhisperActivate(makeEditBox("WHISPER", "Borin Ironbrook", "")), "intercepted WHISPER")
                T.assertEqual(openedDM, "Borin Ironbrook-Camelot", "opened normalized character DM")
                T.assertEqual(deactivated, 2, "deactivated Blizzard editBox again")

                -- 3. Non-whisper chatType ignored
                T.assertFalse(ns.Actions.HandleBlizzardWhisperActivate(makeEditBox("SAY", "Borin", "")), "SAY ignored")

                -- 4. Skipped when Yapper Chat is closed, not hiding Blizzard chat, and not capturing Enter
                chatShown = false
                ns.Store.SetHideBlizzardChat(false)
                ns.Store.SetChatCaptureEnter(false)
                T.assertFalse(ns.Actions.HandleBlizzardWhisperActivate(makeEditBox("WHISPER", "Borin", "")), "skipped when Yapper Chat inactive")
            end,
        },
        {
            name = "HydratePlayerInfo populates net-new player from RecentAllies without polluting Yap Meter",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperActions()
                ns.Store.Init()

                Mock.SetGuidInfo("Player-1001-0000DDDD", "Paladin", "PALADIN", "Undead", "Scourge", 2, "Mew Stairmaster", "Camelot")
                _G.C_RecentAllies = {
                    GetRecentAllyByFullName = function(name)
                        if name == "Mew Stairmaster-Camelot" then
                            return {
                                characterData = {
                                    guid = "Player-1001-0000DDDD",
                                    name = "Mew Stairmaster",
                                    fullName = "Mew Stairmaster-Camelot",
                                    level = 34,
                                    classID = 2,
                                    raceID = 5,
                                    sex = 2,
                                },
                                stateData = {
                                    isOnline = true,
                                    currentLocation = "Undercity",
                                },
                            }
                        end
                        return nil
                    end,
                }

                local p = ns.Actions.HydratePlayerInfo("Mew Stairmaster-Camelot")
                T.assertTrue(p ~= nil, "player record created")
                T.assertEqual(p.class, "PALADIN", "class hydrated from GUID")
                T.assertEqual(p.faction, "Horde", "faction derived from race")
                T.assertEqual(p.level, 34, "level hydrated from RecentAllies")
                T.assertEqual(p.lastArea, "Undercity", "zone hydrated from RecentAllies")

                local entries, total = ns.Store.GetLeaderboard("all")
                T.assertEqual(#entries, 0, "zero-message hydrated player excluded from Yap Meter")
                T.assertEqual(total, 0, "grand total remains 0")
            end,
        },
        {
            name = "GetSortedPartyMembers sorts leader/assistant/active/departed and CreateComposeHistory steps cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                Mock.LoadModule("addons/Yapper/src/UI/Widgets.lua", "Yapper", ns)

                local thread = {
                    active = true,
                    members = {
                        ["Zed-Camelot"] = { key = "Zed-Camelot", name = "Zed", isLeader = false },
                        ["Amy-Camelot"] = { key = "Amy-Camelot", name = "Amy", isLeader = true },
                        ["Bob-Camelot"] = { key = "Bob-Camelot", name = "Bob", isAssistant = true },
                        ["Old-Camelot"] = { key = "Old-Camelot", name = "Old", left = true },
                    },
                }

                local activeOnly = ns.Store.GetSortedPartyMembers(thread, false)
                T.assertEqual(#activeOnly, 3, "departed omitted when includeLeft=false")
                T.assertEqual(activeOnly[1].name, "Amy", "leader first")
                T.assertEqual(activeOnly[2].name, "Bob", "assistant second")
                T.assertEqual(activeOnly[3].name, "Zed", "member third")

                local withLeft = ns.Store.GetSortedPartyMembers(thread, true)
                T.assertEqual(#withLeft, 4, "departed included when includeLeft=true")
                T.assertEqual(withLeft[4].name, "Old", "departed sorted last")

                -- ComposeHistory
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

                txt, changed = hist:Step(1, txt)
                T.assertEqual(txt, "third", "step down back to newest")

                txt, changed = hist:Step(1, txt)
                T.assertEqual(txt, "my draft", "step down past newest restores stashed draft")
            end,
        },
    })
end
