---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Core/Store", {
        {
            name = "RecordMessage deduplicates by lineID, ignores hidden addon channels, and resets cleanly",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                Mock.SetGuidInfo("Player-1001-0000BBBB", "Hunter", "HUNTER", "Orc", "Orc", 2, "Borin Ironbrook", "Camelot")

                local ok1 = ns.Store.RecordMessage("hello world", "Borin Ironbrook-Camelot", "General", "General - Durotar", "Player-1001-0000BBBB", 102)
                T.assertTrue(ok1, "first message recorded")

                local dup = ns.Store.RecordMessage("hello world", "Borin Ironbrook-Camelot", "General", "General - Durotar", "Player-1001-0000BBBB", 102)
                T.assertFalse(dup, "duplicate lineID skipped")

                local hiddenRecorded = ns.Store.RecordMessage("sync payload", "Borin Ironbrook-Camelot", "CKH1L1244289Z1441", "CKH1L1244289Z1441", "Player-1001-0000BBBB", 103)
                T.assertFalse(hiddenRecorded, "hidden addon channel skipped")

                -- ResetSession clears session counters while preserving all-time data
                ns.Store.ResetSession()
                local sessEntries = ns.Store.GetLeaderboard("session")
                local allEntries = ns.Store.GetLeaderboard("all")
                T.assertEqual(#sessEntries, 0, "session cleared")
                T.assertEqual(#allEntries, 1, "all-time preserved after ResetSession")

                -- ResetAll wipes everything
                ns.Store.ResetAll()
                T.assertEqual(#ns.Store.GetLeaderboard("all"), 0, "all-time wiped after ResetAll")
                T.assertNil(ns.Store.GetPlayer("Borin Ironbrook-Camelot"), "player removed after ResetAll")
            end,
        },
        {
            name = "Session breaks detect strictly recorded login boundaries",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                local base = 1795900000
                -- Even a long gap with no recorded login does not fabricate a session break
                T.assertNil(ns.Store.FindSessionBreak(base, base + 900), "15m gap without login is same session")
                T.assertNil(ns.Store.FindSessionBreak(base, base + 8 * 3600), "long gap without login does not fabricate a break")

                -- Recorded login boundary triggers break even for a short relog
                ns.Store.RecordSessionStart(base + 300)
                T.assertEqual(ns.Store.FindSessionBreak(base, base + 600), base + 300, "recorded login timestamp triggers break")

                -- Multiple quiet logins before next message collapse to the latest session start
                ns.Store.RecordSessionStart(base + 500)
                T.assertEqual(ns.Store.FindSessionBreak(base, base + 600), base + 500, "returns latest session start between messages")

                -- Duplicate login timestamps within 60s are deduplicated
                local countBefore = #ns.Store.GetSessionStarts()
                ns.Store.RecordSessionStart(base + 520)
                T.assertEqual(#ns.Store.GetSessionStarts(), countBefore, "duplicate session start within 60s ignored")
            end,
        },
        {
            name = "Store.Init normalizes legacy sharded LookingForGroup channels into LFG",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                SquawkerDB = {
                    version = 6,
                    channels = { "General", "LookingForGroup", "LookingForGroup 52" },
                    channelToId = { General = 1, LookingForGroup = 2, ["LookingForGroup 52"] = 3 },
                    zones = {},
                    zoneToId = {},
                    config = {
                        mutedChannels = { ["LookingForGroup 52"] = true },
                        chatWindow = {
                            lastThreadId = "channel:LookingForGroup 52",
                            mutedChannels = { LookingForGroup = true },
                            hiddenChannels = {},
                            dismissedDMs = {},
                        },
                    },
                    players = {
                        ["Lfgposter-Camelot"] = {
                            name = "Lfgposter",
                            total = 2,
                            chars = 10,
                            words = 2,
                            firstSeen = 100,
                            lastSeen = 200,
                            channels = { [2] = 1, [3] = 1 },
                            daily = { ["2026-11-29"] = { total = 2, words = 2, channels = { [2] = 1, [3] = 1 } } },
                            messages = {
                                { t = 100, c = 2, m = "LFM UBRS" },
                                { t = 200, c = 3, m = "LFM Strat" },
                            },
                        },
                    },
                }

                ns.Store.Init()

                local lfgId = ns.Store.GetChannelId("LFG")
                T.assertTrue(lfgId ~= nil, "LFG channel created")
                T.assertNil(ns.Store.GetChannelId("LookingForGroup"), "legacy LookingForGroup removed")
                T.assertNil(ns.Store.GetChannelId("LookingForGroup 52"), "sharded LookingForGroup 52 removed")

                local feed = ns.Store.GetFeed("all", lfgId)
                T.assertEqual(#feed, 2, "both legacy messages merged under LFG")
                T.assertNil(feed[1].sh, "unsharded legacy message has nil shard")
                T.assertEqual(feed[2].sh, "52", "legacy LookingForGroup 52 message backfills shard 52")
                T.assertEqual(ns.Store.GetLastChatThread(), "channel:LFG", "lastThreadId migrated to channel:LFG")
                T.assertTrue(ns.Store.IsChatChannelMuted("LFG"), "chat mute migrated to LFG")
                T.assertTrue(ns.Store.IsChannelMuted("LFG"), "analytics mute migrated to LFG")

                -- New messages in another shard record their shard independently
                Mock.SetState({ now = Mock.GetState().now + 5 })
                ns.Store.RecordMessage("LFM Scholo", "Lfgposter-Camelot", "LookingForGroup 19", "5. LookingForGroup 19", "Player-1001-0000LFG1", 901)
                local feed2 = ns.Store.GetFeed("all", lfgId)
                T.assertEqual(#feed2, 3, "new sharded message appended to LFG")
                T.assertEqual(feed2[3].sh, "19", "new message stores shard 19")
            end,
        },
        {
            name = "Character rename migrates playerKey, DM history, unread counts, and prevents recycled-name GUID collision",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                local selfGuid = Mock.GetState().playerGuid
                local guidA = "Player-1001-0000RENA"
                local guidB = "Player-1001-0000RENB"

                -- Incoming and outgoing whispers under old full surname
                ns.Store.RecordMessage("hey before rename", "Old First-Camelot", "Whisper", "Whisper", guidA, 1001)
                ns.Store.RecordMessage("[To Old First] reply before rename", "Aria Thornfield-Camelot", "Whisper", "Whisper", selfGuid, 1002, "Old First-Camelot")
                ns.Store.SetLastChatThread("dm:Old First-Camelot")
                ns.Store.DismissDM("Old First-Camelot")
                ns.Store.IncrementUnread("dm:Old First-Camelot")
                T.assertTrue(ns.Store.GetDMDismissedAt("Old First-Camelot") ~= nil, "dismissedDM recorded under old key")

                -- First-word-only UnitName truncation does NOT trigger a false rename
                ns.Store.RecordMessage("still me", "Old-Camelot", "General", "General - Durotar", guidA, 1003)
                T.assertTrue(ns.Store.GetPlayer("Old First-Camelot") ~= nil, "surname-dropped variant preserves full key")
                T.assertEqual(ns.Store.GetPlayer("Old First-Camelot").name, "Old First", "surname preserved")

                -- Genuine rename from multi-word "Old First" to single-word "Renamed" (same GUID)
                -- First test RenamePlayerKey via a General message so DM undismiss doesn't clear dismissedDMs
                ns.Store.RecordMessage("renamed in general", "Renamed-Camelot", "General", "General - Durotar", guidA, 1004)
                T.assertNil(ns.Store.GetDMDismissedAt("Old First-Camelot"), "old dismissedDM key cleared after rename")
                T.assertTrue(ns.Store.GetDMDismissedAt("Renamed-Camelot") ~= nil, "dismissedDM migrated to new key")

                -- Now receive a whisper under the new name (which undismisses the thread)
                ns.Store.RecordMessage("new name who dis", "Renamed-Camelot", "Whisper", "Whisper", guidA, 1005)
                T.assertNil(ns.Store.GetPlayer("Old First-Camelot"), "old key migrated away")
                local renamed = ns.Store.GetPlayer("Renamed-Camelot")
                T.assertTrue(renamed ~= nil, "player re-keyed to Renamed-Camelot")
                T.assertEqual(renamed.name, "Renamed", "display name updated even from multi-word to single-word")
                T.assertEqual(renamed.previousNames and renamed.previousNames[1], "Old First", "previous name recorded")
                T.assertEqual(ns.Store.GetUnread("dm:Old First-Camelot"), 0, "old DM unread cleared")
                T.assertEqual(ns.Store.GetUnread("dm:Renamed-Camelot"), 1, "unread migrated to new DM thread")
                T.assertEqual(ns.Store.GetLastChatThread(), "dm:Renamed-Camelot", "lastThreadId migrated")

                -- Both old incoming/outgoing and new incoming whispers stay in ONE unified DM conversation
                local dms = ns.Store.GetDMThreads()
                T.assertEqual(#dms, 1, "single unified DM thread after rename")
                T.assertEqual(dms[1].playerKey, "Renamed-Camelot", "DM thread uses new key")
                local conv = ns.Store.GetDMConversation("Renamed-Camelot")
                T.assertEqual(#conv, 3, "all 3 whispers (old in, old out, new in) preserved together")

                -- Another character later claims a freed name with a DIFFERENT GUID
                local guidC = "Player-1001-0000RENC"
                ns.Store.RecordMessage("first bob", "Bob-Camelot", "General", "General - Durotar", guidC, 1006)
                ns.Store.RecordMessage("second bob", "Bob-Camelot", "General", "General - Durotar", guidB, 1007)

                local newBob = ns.Store.GetPlayer("Bob-Camelot")
                T.assertTrue(newBob ~= nil, "new Bob stored under Bob-Camelot")
                T.assertEqual(newBob.guid, guidB, "new Bob has GUID B")
                T.assertEqual(newBob.total, 1, "new Bob did not inherit old Bob's count")

                local oldBobKey, oldBob = ns.Store.FindPlayerByGUID(guidC)
                T.assertTrue(oldBob ~= nil and oldBobKey ~= "Bob-Camelot", "old Bob safely preserved under disambiguated key")
                T.assertEqual(oldBob.total, 1, "old Bob's history intact")
            end,
        },
        {
            name = "GetKnownChannelNames omits stale zero-message channels",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                _G.SquawkerDB = {
                    version = 1,
                    nextChannelId = 3,
                    nextZoneId = 1,
                    channels = { [1] = "Channel", [2] = "CustomRoom" },
                    channelMap = { Channel = 1, CustomRoom = 2 },
                    zones = {},
                    zoneMap = {},
                    players = {
                        ["Borin-Camelot"] = {
                            name = "Borin",
                            total = 1,
                            chars = 2,
                            words = 1,
                            channels = { [2] = 1 },
                            daily = {},
                            messages = { { t = time(), c = 2, m = "hi" } },
                        },
                    },
                    totalMessages = 1,
                }
                ns.Store.Init()

                local names = ns.Store.GetKnownChannelNames()
                T.assertEqual(#names, 1, "only non-empty channel returned")
                T.assertEqual(names[1], "CustomRoom", "stale zero-message Channel omitted")
            end,
        },
        {
            name = "PickBestDisplayName ignores Unknown placeholder names and prefers real names",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                T.assertTrue(ns.Store.IsPlaceholderName("Unknown"), "Unknown detected as placeholder")
                T.assertTrue(ns.Store.IsPlaceholderName("Unknown-Camelot"), "Unknown with realm suffix detected as placeholder")
                T.assertFalse(ns.Store.IsPlaceholderName("Downstairs Mixxup"), "real name is not placeholder")

                T.assertEqual(
                    ns.Store.PickBestDisplayName("Downstairs Mixxup", "Unknown"),
                    "Downstairs Mixxup",
                    "Unknown does not clobber existing display name"
                )
                T.assertEqual(
                    ns.Store.PickBestDisplayName("Unknown", "Downstairs Mixxup"),
                    "Downstairs Mixxup",
                    "real name replaces Unknown placeholder"
                )

                local prevUnk = _G.UNKNOWNOBJECT
                _G.UNKNOWNOBJECT = "Unbekannt"
                T.assertEqual(
                    ns.Store.PickBestDisplayName("Downstairs Mixxup", "Unbekannt"),
                    "Downstairs Mixxup",
                    "localized UNKNOWNOBJECT does not clobber existing display name"
                )
                _G.UNKNOWNOBJECT = prevUnk
            end,
        },
        {
            name = "Scopes lastThreadId and whisperInviteEnabled per character with one-time legacy migration",
            fn = function()
                Mock.Reset()
                local guidA = "Player-1001-0000CHRA"
                local guidB = "Player-1001-0000CHRB"
                Mock.SetState({ playerGuid = guidA })

                _G.SquawkerDB = {
                    version = 2,
                    config = {
                        whisperInviteEnabled = true,
                        whisperInviteKeywords = { "inv", "+1" },
                        chatWindow = {
                            lastThreadId = "dm:Alice-Camelot",
                        },
                    },
                }

                local nsA = Mock.LoadSquawkerCore()
                nsA.Store.Init()

                -- Legacy fields are migrated eagerly on Store.Init() before any getter is called,
                -- so switching to an alt without opening Settings or receiving a whisper won't let the alt claim them.
                T.assertNil(_G.SquawkerDB.config.chatWindow.lastThreadId, "clears legacy lastThreadId eagerly on Init")
                T.assertNil(_G.SquawkerDB.config.whisperInviteEnabled, "clears legacy whisperInviteEnabled eagerly on Init")

                -- Log directly onto alt B without ever calling GetLastChatThread/GetWhisperInviteEnabled on main A
                Mock.SetState({ playerGuid = guidB })
                local nsB = Mock.LoadSquawkerCore()
                nsB.Store.Init()

                T.assertNil(nsB.Store.GetLastChatThread(), "alt does not inherit main's lastThreadId")
                T.assertFalse(nsB.Store.GetWhisperInviteEnabled(), "alt does not inherit main's whisperInviteEnabled")
                T.assertEqual(nsB.Store.GetWhisperInviteKeywordsText(), "inv, +1", "whisper-invite keywords remain account-wide")

                -- Verify main A received the migrated values
                Mock.SetState({ playerGuid = guidA })
                local nsA2 = Mock.LoadSquawkerCore()
                nsA2.Store.Init()
                T.assertEqual(nsA2.Store.GetLastChatThread(), "dm:Alice-Camelot", "main retains migrated lastThreadId")
                T.assertTrue(nsA2.Store.GetWhisperInviteEnabled(), "main retains migrated whisperInviteEnabled")

                -- Alt B updates its own thread and keeps whisper invite off; main A stays unaffected
                nsB.Store.SetLastChatThread("channel:Trade")
                nsB.Store.SetWhisperInviteEnabled(false)
                T.assertEqual(nsB.Store.GetLastChatThread(), "channel:Trade", "alt stores its own lastThreadId")
                T.assertEqual(_G.SquawkerDB.config.chatWindow.lastThreadIds[guidA], "dm:Alice-Camelot", "main's lastThreadId stays isolated")
                T.assertTrue(_G.SquawkerDB.config.whisperInviteEnabledByChar[guidA], "main's whisperInviteEnabled stays isolated")
            end,
        },
    })
end
