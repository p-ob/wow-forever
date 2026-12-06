---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/BlizzardChat", {
        {
            name = "Audits missing groups, fixes them, and toggles visibility cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperActions()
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

                local audit = ns.Actions.AuditBlizzardChatConfig()
                T.assertTrue(audit.hasIssues, "audit flags missing groups and General")
                T.assertEqual(#audit.missingChannels, 1, "missing General channel")
                T.assertEqual(audit.missingChannels[1], "General", "General flagged")

                local fixed = ns.Actions.FixBlizzardChatConfig()
                T.assertTrue(fixed, "FixBlizzardChatConfig applied fixes")
                T.assertTrue(addedMsgs["PARTY"] and addedMsgs["PARTY_LEADER"], "party groups restored")
                T.assertTrue(addedMsgs["RAID"] and addedMsgs["RAID_LEADER"] and addedMsgs["RAID_WARNING"], "raid and raid warning groups restored")
                T.assertTrue(addedMsgs["INSTANCE_CHAT"] and addedMsgs["INSTANCE_CHAT_LEADER"], "instance groups restored")
                T.assertTrue(addedMsgs["WHISPER_INFORM"], "whisper groups restored")
                T.assertTrue(addedChans["General"], "General channel re-added")

                -- Audit flags missing Raid/Raid Warning even when Party is already enabled
                _G.GetChatWindowMessages = function()
                    return "SAY", "YELL", "WHISPER", "BN_WHISPER", "PARTY", "INSTANCE_CHAT", "GUILD", "LOOT"
                end
                _G.GetChannelList = function()
                    return 1, "General - Orgrimmar", false
                end
                local raidAudit = ns.Actions.AuditBlizzardChatConfig()
                T.assertTrue(raidAudit.hasIssues, "audit flags missing Raid and Raid Warning independently of Party")
                T.assertEqual(#raidAudit.missingMessageGroups, 2, "two raid groups missing")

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
            name = "Intercepts Friends/Social WHISPER and BN_WHISPER into TavernKeeper Chat",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperActions()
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

                -- 4. Skipped when TavernKeeper Chat is closed, not hiding Blizzard chat, and not capturing Enter
                chatShown = false
                ns.Store.SetHideBlizzardChat(false)
                ns.Store.SetChatCaptureEnter(false)
                T.assertFalse(ns.Actions.HandleBlizzardWhisperActivate(makeEditBox("WHISPER", "Borin", "")), "skipped when TavernKeeper Chat inactive")
            end,
        },
        {
            name = "HandleDefaultChatAddMessage captures addon print output into #System only when Blizzard chat is hidden",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperActions()
                ns.Store.Init()

                -- Ignored while Blizzard chat is visible
                ns.Store.SetHideBlizzardChat(false)
                T.assertFalse(ns.Actions.HandleDefaultChatAddMessage("[DBM] Pull in 5s", nil), "skipped when Blizzard chat visible")
                T.assertEqual(#ns.Store.GetSystemMessages(), 0, "no system message when visible")

                -- Captures addon/print lines (chatID == nil) when hidden and notifies ChatWindow so #System updates live
                local notifiedThread, notifiedSelf = nil, nil
                ns.UI = ns.UI or {}
                ns.UI.ChatWindow = {
                    OnNewMessage = function(tid, isSelf)
                        notifiedThread = tid
                        notifiedSelf = isSelf
                    end,
                }
                ns.Store.SetHideBlizzardChat(true)
                T.assertTrue(ns.Actions.HandleDefaultChatAddMessage("[DBM] Pull in 5s", nil), "captures addon print when hidden")
                T.assertEqual(notifiedThread, "channel:System", "marks #System dirty via OnNewMessage")
                T.assertTrue(notifiedSelf, "passes isSelf=true so addon prints don't trigger unread badges")

                -- Skips Blizzard CHAT_MSG_* lines that carry a numeric chatID
                T.assertFalse(ns.Actions.HandleDefaultChatAddMessage("Player says: hi", 1), "skips native chatID lines")

                -- Skips EchoChatLink self-echoes
                ns.Actions._echoingToBlizzard = true
                T.assertFalse(ns.Actions.HandleDefaultChatAddMessage("echoed line", nil), "skips EchoChatLink")
                ns.Actions._echoingToBlizzard = false

                -- Skips secret values
                _G.hasanysecretvalues = function(v) return v == "SECRET" end
                T.assertFalse(ns.Actions.HandleDefaultChatAddMessage("SECRET", nil), "skips secret value")
                _G.hasanysecretvalues = nil

                local sys = ns.Store.GetSystemMessages()
                T.assertEqual(#sys, 1, "only the addon print was captured")
                T.assertEqual(sys[1].kind, "addon", "stored with addon kind")
                T.assertEqual(sys[1].m, "[DBM] Pull in 5s", "message text preserved")
            end,
        },
        {
            name = "ApplyBlizzardChatVisibility defers EnableMouse and SetHyperlinksEnabled during combat lockdown",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperActions()
                ns.Store.Init()

                local cf1 = {
                    _alpha = 1,
                    _mouse = true,
                    _links = true,
                    SetAlpha = function(self, a) self._alpha = a end,
                    EnableMouse = function(self, v) self._mouse = v end,
                    SetHyperlinksEnabled = function(self, v) self._links = v end,
                }
                _G.NUM_CHAT_WINDOWS = 1
                _G.ChatFrame1 = cf1

                local inCombat = true
                _G.InCombatLockdown = function() return inCombat end
                ns.Store.SetHideBlizzardChat(true)
                ns.Actions.ApplyBlizzardChatVisibility()
                T.assertEqual(cf1._alpha, 0, "alpha set to 0 during combat")
                T.assertTrue(cf1._mouse, "EnableMouse deferred during combat")
                T.assertTrue(cf1._links, "SetHyperlinksEnabled deferred during combat")

                inCombat = false
                ns.Actions.FlushDeferredBlizzardChatVisibility()
                T.assertFalse(cf1._mouse, "EnableMouse applied after combat")
                T.assertFalse(cf1._links, "SetHyperlinksEnabled applied after combat")

                _G.InCombatLockdown = nil
                _G.NUM_CHAT_WINDOWS = nil
                _G.ChatFrame1 = nil
            end,
        },
    })
end
