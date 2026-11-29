---@diagnostic disable-next-line: undefined-global
local Mock = require("wow_mock")

return function(T)
    T.suite("Store", {
        {
            name = "Excludes current player from Yap Meter queries and ignores hidden addon channels",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                local selfGuid = Mock.GetState().playerGuid
                Mock.SetGuidInfo("Player-1001-0000BBBB", "Hunter", "HUNTER", "Orc", "Orc", 2, "Borin Ironbrook", "Camelot")

                ns.Store.RecordMessage("my own message", "Aria Thornfield-Camelot", "General", "General - Durotar", selfGuid, 101)
                ns.Store.RecordMessage("hello world", "Borin Ironbrook-Camelot", "General", "General - Durotar", "Player-1001-0000BBBB", 102)
                local hiddenRecorded = ns.Store.RecordMessage("sync payload", "Borin Ironbrook-Camelot", "CKH1L1244289Z1441", "CKH1L1244289Z1441", "Player-1001-0000BBBB", 103)
                T.assertFalse(hiddenRecorded, "hidden addon channel skipped")

                local entries, total = ns.Store.GetLeaderboard("all")
                T.assertEqual(#entries, 1, "only other player in leaderboard")
                T.assertEqual(total, 1, "grand total excludes self")
                T.assertEqual(entries[1].name, "Borin Ironbrook", "other player name")

                local zones, zTotal = ns.Store.GetZonesBreakdown("all")
                T.assertEqual(#zones, 1, "zone recorded")
                T.assertEqual(zTotal, 1, "zone total excludes self")

                local foundKey = ns.Store.FindPlayer("Aria")
                T.assertNil(foundKey, "FindPlayer excludes self")
            end,
        },
        {
            name = "Party lifecycle creates, upgrades dungeon title, dedupes surnames, and archives",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                Mock.SetState({ inGroup = true, zoneName = "Thousand Needles" })
                Mock.SetUnit("party1", { name = "Borin Ironbrook", class = "HUNTER", guid = "Player-1001-0000BBBB" })
                Mock.SetGuidInfo("Player-1001-0000BBBB", "Hunter", "HUNTER", "Orc", "Orc", 2, "Borin Ironbrook", "Camelot")

                -- Sync before chat (UnitName("player") returns "Aria" without surname)
                local active = ns.Store.SyncActiveParty("Party-123")
                T.assertTrue(active ~= nil, "active party created")
                T.assertEqual(active.title, "Thousand Needles", "initial zone title")

                -- Now send party message with full surname "Aria Thornfield-Camelot"
                local ok, tid = ns.Store.RecordMessage("ready to pull", "Aria Thornfield-Camelot", "Party", "Party", Mock.GetState().playerGuid, 201)
                T.assertTrue(ok, "party msg recorded")
                T.assertEqual(tid, "party:" .. active.id, "mapped to party thread")

                -- Ensure "Aria" and "Aria Thornfield" were deduped into 1 member (+ Borin = 2 total)
                local memberCount = 0
                for _, m in pairs(active.members) do
                    memberCount = memberCount + 1
                    if m.guid == Mock.GetState().playerGuid then
                        T.assertEqual(m.name, "Aria Thornfield", "surname preserved in party roster")
                    end
                end
                T.assertEqual(memberCount, 2, "deduped party member count")

                -- Zone into a dungeon -> title upgrades automatically
                Mock.SetState({ inInstance = true, instanceType = "party", instanceName = "Razorfen Kraul" })
                ns.Store.SyncActiveParty()
                T.assertEqual(active.title, "Razorfen Kraul", "upgraded to dungeon name")

                -- Third member joins, then leaves while group stays active -> marked left=true
                Mock.SetUnit("party2", { name = "Willyum", class = "MAGE", guid = "Player-1001-0000WILL" })
                ns.Store.SyncActiveParty()
                T.assertTrue(active.members["Willyum-Camelot"] ~= nil, "Willyum added to roster")
                T.assertNil(active.members["Willyum-Camelot"].left, "Willyum active while in group")

                Mock.SetUnit("party2", nil)
                ns.Store.SyncActiveParty()
                T.assertTrue(active.members["Willyum-Camelot"].left == true, "Willyum marked left after leaving live group")
                T.assertNil(active.members["Borin Ironbrook-Camelot"].left, "Borin still active")

                -- Borin disconnects -> marked offline=true, then reconnects -> cleared
                Mock.SetUnit("party1", { name = "Borin Ironbrook", class = "HUNTER", guid = "Player-1001-0000BBBB", connected = false })
                ns.Store.SyncActiveParty()
                T.assertTrue(active.members["Borin Ironbrook-Camelot"].offline == true, "Borin marked offline when disconnected")

                Mock.SetUnit("party1", { name = "Borin Ironbrook", class = "HUNTER", guid = "Player-1001-0000BBBB", connected = true })
                ns.Store.SyncActiveParty()
                T.assertNil(active.members["Borin Ironbrook-Camelot"].offline, "Borin offline cleared on reconnect")

                -- Leave group -> archives party
                Mock.SetState({ inGroup = false, inInstance = false, instanceType = "none" })
                ns.Store.ArchiveActiveParty()
                T.assertNil(ns.Store.GetActiveParty(), "no active party after leaving")
                local archived = ns.Store.GetArchivedParties()
                T.assertEqual(#archived, 1, "1 archived party")
                T.assertEqual(archived[1].title, "Razorfen Kraul", "archived title preserved")

                -- Silent party (0 messages) is discarded on leave
                Mock.SetState({ inGroup = true, zoneName = "Orgrimmar" })
                ns.Store.SyncActiveParty("Party-456")
                Mock.SetState({ inGroup = false })
                ns.Store.ArchiveActiveParty()
                T.assertEqual(#ns.Store.GetArchivedParties(), 1, "silent party not archived")
            end,
        },
        {
            name = "Per-character scoping isolates DMs and Past Parties while sharing public channels",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                local mainGuid = Mock.GetState().playerGuid
                Mock.SetGuidInfo("Player-1001-0000CCCC", "Priest", "PRIEST", "Undead", "Scourge", 3, "Mira Lightwell", "Camelot")

                -- Main character receives whisper, sends whisper, runs a party, and sees Trade
                ns.Store.RecordMessage("hey main", "Mira Lightwell-Camelot", "Whisper", "Whisper", "Player-1001-0000CCCC", 301)
                ns.Store.RecordMessage("[To Mira Lightwell] yo!", "Aria Thornfield-Camelot", "Whisper", "Whisper", mainGuid, 302, "Mira Lightwell-Camelot")
                ns.Store.RecordMessage("WTS Lionheart", "Mira Lightwell-Camelot", "Trade", "Trade - City", "Player-1001-0000CCCC", 303)

                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                ns.Store.RecordMessage("pulling", "Mira Lightwell-Camelot", "Party", "Party", "Player-1001-0000CCCC", 304)
                Mock.SetState({ inGroup = false })
                ns.Store.ArchiveActiveParty()

                T.assertEqual(#ns.Store.GetDMThreads(), 1, "main sees 1 DM thread")
                T.assertEqual(#ns.Store.GetDMConversation("Mira Lightwell-Camelot"), 2, "main sees 2-way DM")
                T.assertEqual(#ns.Store.GetArchivedParties(), 1, "main sees 1 archived party")

                -- Switch to Alt character on same account/YapperDB
                Mock.SetState({
                    playerName = "Altchar",
                    playerFullName = "Altchar",
                    playerGuid = "Player-1001-0000ALT1",
                })
                local altNS = Mock.LoadYapperCore()
                altNS.Store.Init()

                T.assertEqual(#altNS.Store.GetDMThreads(), 0, "alt does not see main DMs")
                T.assertEqual(#altNS.Store.GetDMConversation("Mira Lightwell-Camelot"), 0, "alt DM conversation isolated")
                T.assertEqual(#altNS.Store.GetArchivedParties(), 0, "alt does not see main archived parties")

                -- Public Trade history IS shared across alts
                local tradeId = altNS.Store.GetChannelId("Trade")
                local tradeFeed = altNS.Store.GetFeed("all", tradeId)
                T.assertEqual(#tradeFeed, 1, "alt still sees shared public Trade history")
            end,
        },
        {
            name = "DismissDM hides DM per character without deleting history and restores on new whisper or UndismissDM",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                Mock.SetGuidInfo("Player-1001-0000DDDD", "Mage", "MAGE", "Troll", "Troll", 2, "Frostbolt", "Camelot")
                ns.Store.RecordMessage("want water?", "Frostbolt-Camelot", "Whisper", "Whisper", "Player-1001-0000DDDD", 501)
                ns.Store.IncrementUnread("dm:Frostbolt-Camelot")

                T.assertEqual(#ns.Store.GetDMThreads(), 1, "DM visible before dismiss")
                T.assertEqual(ns.Store.GetUnread("dm:Frostbolt-Camelot"), 1, "unread counted before dismiss")

                -- Dismissing hides from sidebar & clears unread, while keeping saved conversation history
                ns.Store.DismissDM("Frostbolt-Camelot")
                T.assertEqual(#ns.Store.GetDMThreads(), 0, "DM hidden after dismiss")
                T.assertEqual(ns.Store.GetUnread("dm:Frostbolt-Camelot"), 0, "unread cleared on dismiss")
                T.assertEqual(#ns.Store.GetDMConversation("Frostbolt-Camelot"), 1, "history preserved after dismiss")

                -- Reopening via UndismissDM brings it right back
                ns.Store.UndismissDM("Frostbolt-Camelot")
                T.assertEqual(#ns.Store.GetDMThreads(), 1, "DM restored after UndismissDM")

                -- Dismiss again, then receive a new whisper -> automatically reappears
                ns.Store.DismissDM("Frostbolt-Camelot")
                T.assertEqual(#ns.Store.GetDMThreads(), 0, "DM hidden again")
                ns.Store.RecordMessage("still need water?", "Frostbolt-Camelot", "Whisper", "Whisper", "Player-1001-0000DDDD", 502)
                T.assertEqual(#ns.Store.GetDMThreads(), 1, "DM auto-restored on new whisper")
                T.assertEqual(#ns.Store.GetDMConversation("Frostbolt-Camelot"), 2, "both messages present")

                -- Dismiss is scoped per character (alt's own whisper with Frostbolt stays visible)
                ns.Store.DismissDM("Frostbolt-Camelot")
                Mock.SetState({
                    playerName = "Altchar",
                    playerFullName = "Altchar",
                    playerGuid = "Player-1001-0000ALT2",
                })
                local altNS = Mock.LoadYapperCore()
                altNS.Store.Init()
                altNS.Store.RecordMessage("hey alt", "Frostbolt-Camelot", "Whisper", "Whisper", "Player-1001-0000DDDD", 503)
                T.assertEqual(#altNS.Store.GetDMThreads(), 1, "alt DM unaffected by main character dismissal")
            end,
        },
        {
            name = "Pinned DMs stay at the top regardless of recency, sorted by recency among pins, per character",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                Mock.SetGuidInfo("Player-1001-0000BRIG", "Warrior", "WARRIOR", "Dwarf", "Dwarf", 2, "Brigadier Brownbottom", "Camelot")
                Mock.SetGuidInfo("Player-1001-0000MOOV", "Shaman", "SHAMAN", "Tauren", "Tauren", 2, "Moo Voltage", "Camelot")
                Mock.SetGuidInfo("Player-1001-0000ZED1", "Rogue", "ROGUE", "Human", "Human", 2, "Zed", "Camelot")
                -- RecordMessage stamps messages with time(), which the mock freezes; advance the clock per whisper
                local baseNow = Mock.GetState().now
                local function whisperAt(offset, text, sender, guid, lineID)
                    Mock.SetState({ now = baseNow + offset })
                    ns.Store.RecordMessage(text, sender, "Whisper", "Whisper", guid, lineID)
                end
                whisperAt(1, "hello", "Brigadier Brownbottom-Camelot", "Player-1001-0000BRIG", 601)
                whisperAt(2, "hi", "Zed-Camelot", "Player-1001-0000ZED1", 602)
                whisperAt(3, "moo", "Moo Voltage-Camelot", "Player-1001-0000MOOV", 603)

                local dms = ns.Store.GetDMThreads()
                T.assertEqual(dms[1].name, "Moo Voltage", "most recent first before pinning")
                T.assertEqual(dms[1].isPinned, false, "not pinned by default")

                ns.Store.SetDMPinned("Brigadier Brownbottom-Camelot", true)
                T.assertEqual(ns.Store.IsDMPinned("Brigadier Brownbottom-Camelot"), true, "pin recorded")
                dms = ns.Store.GetDMThreads()
                T.assertEqual(dms[1].name, "Brigadier Brownbottom", "pinned DM on top despite older message")
                T.assertEqual(dms[1].isPinned, true, "summary flagged as pinned")
                T.assertEqual(dms[2].name, "Moo Voltage", "unpinned still sorted by recency")
                T.assertEqual(dms[3].name, "Zed", "oldest unpinned last")

                -- Second pin: pins sort among themselves by most recent message
                ns.Store.ToggleDMPinned("Moo Voltage-Camelot")
                dms = ns.Store.GetDMThreads()
                T.assertEqual(dms[1].name, "Moo Voltage", "more recent pin first")
                T.assertEqual(dms[2].name, "Brigadier Brownbottom", "older pin second")

                -- New whisper from an older pin bumps it to the top of the pinned group
                whisperAt(4, "hello again", "Brigadier Brownbottom-Camelot", "Player-1001-0000BRIG", 650)
                dms = ns.Store.GetDMThreads()
                T.assertEqual(dms[1].name, "Brigadier Brownbottom", "pin re-sorted by recency")
                T.assertEqual(dms[2].name, "Moo Voltage", "other pin second")

                -- New whisper from an unpinned partner doesn't jump above pins
                whisperAt(5, "yo", "Zed-Camelot", "Player-1001-0000ZED1", 700)
                dms = ns.Store.GetDMThreads()
                T.assertEqual(dms[3].name, "Zed", "unpinned stays below pins")

                -- Unpin via toggle
                T.assertEqual(ns.Store.ToggleDMPinned("Brigadier Brownbottom-Camelot"), false, "toggle returns new state")
                dms = ns.Store.GetDMThreads()
                T.assertEqual(dms[1].name, "Moo Voltage", "remaining pin on top")
                T.assertEqual(dms[2].name, "Zed", "most recent unpinned next")

                -- Closing a pinned DM also unpins it
                ns.Store.DismissDM("Moo Voltage-Camelot")
                T.assertEqual(ns.Store.IsDMPinned("Moo Voltage-Camelot"), false, "dismiss clears pin")

                -- Pins are per character
                ns.Store.SetDMPinned("Zed-Camelot", true)
                Mock.SetState({
                    playerName = "Altchar",
                    playerFullName = "Altchar",
                    playerGuid = "Player-1001-0000ALT3",
                })
                local altNS = Mock.LoadYapperCore()
                altNS.Store.Init()
                T.assertEqual(altNS.Store.IsDMPinned("Zed-Camelot"), false, "alt does not inherit main's pins")
            end,
        },
        {
            name = "GetFeed folds consecutive duplicate messages within spam window",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                ns.Store.RecordMessage("WTS Boost", "Spammer-Camelot", "Trade", "Trade - City", "Player-1001-0000SPAM", 401)
                Mock.SetState({ now = Mock.GetState().now + 30 })
                ns.Store.RecordMessage("WTS Boost", "Spammer-Camelot", "Trade", "Trade - City", "Player-1001-0000SPAM", 402)
                Mock.SetState({ now = Mock.GetState().now + 30 })
                ns.Store.RecordMessage("WTS Boost", "Spammer-Camelot", "Trade", "Trade - City", "Player-1001-0000SPAM", 403)

                local feed = ns.Store.GetFeed("all", ns.Store.GetChannelId("Trade"))
                T.assertEqual(#feed, 1, "3 duplicates folded into 1 row")
                T.assertEqual(feed[1].repeatCount, 3, "repeatCount is 3")

                -- Turning foldSpam off shows all 3 messages separately
                ns.Store.SetChatFoldSpam(false)
                local unfolded = ns.Store.GetFeed("all", ns.Store.GetChannelId("Trade"))
                T.assertEqual(#unfolded, 3, "unfolded shows all 3 messages")
            end,
        },
        {
            name = "Settings getters/setters clamp values and retention pruning enforces caps",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                -- Opacity clamping
                ns.Store.SetWindowOpacity(0.2)
                T.assertEqual(ns.Store.GetWindowOpacity(), 0.65, "opacity clamped to min 0.65")
                ns.Store.SetWindowOpacity(1.5)
                T.assertEqual(ns.Store.GetWindowOpacity(), 1.0, "opacity clamped to max 1.0")
                ns.Store.SetWindowOpacity(0.85)
                T.assertEqual(ns.Store.GetWindowOpacity(), 0.85, "opacity stored accurately")

                -- Whisper sound & Hide Blizzard Chat toggles
                T.assertFalse(ns.Store.GetChatWhisperSound(), "whisper sound off by default")
                ns.Store.SetChatWhisperSound(true)
                T.assertTrue(ns.Store.GetChatWhisperSound(), "whisper sound enabled")
                T.assertFalse(ns.Store.GetHideBlizzardChat(), "hide blizzard chat off by default")
                ns.Store.SetHideBlizzardChat(true)
                T.assertTrue(ns.Store.GetHideBlizzardChat(), "hide blizzard chat enabled")

                -- Retention cap pruning & DM eviction protection
                ns.Store.RecordMessage("secret dm", "Chatter-Camelot", "Whisper", "Whisper", "Player-1001-0000CHAT", 599)
                for i = 1, 25 do
                    Mock.SetState({ now = Mock.GetState().now + 1 })
                    ns.Store.RecordMessage("msg " .. i, "Chatter-Camelot", "General", "General - Durotar", "Player-1001-0000CHAT", 600 + i)
                end
                local totalBefore, _, _, playerCount = ns.Store.GetStorageSummary()
                T.assertEqual(totalBefore, 26, "26 messages recorded")
                T.assertEqual(playerCount, 1, "1 player stored")

                ns.Store.SetRetentionLimits(20, 1000)
                local totalAfter, maxPer, maxTotal = ns.Store.GetStorageSummary()
                T.assertEqual(maxPer, 20, "per-player cap updated")
                T.assertEqual(maxTotal, 1000, "global cap updated")
                T.assertEqual(totalAfter, 20, "excess public messages pruned to new cap")

                -- Verify the older Whisper survived per-player eviction ahead of public General spam
                local dmConv = ns.Store.GetDMConversation("Chatter-Camelot")
                T.assertEqual(#dmConv, 1, "whisper preserved during public-chat pruning")
                T.assertEqual(dmConv[1].m, "secret dm", "whisper content intact")
            end,
        },
        {
            name = "Battle.net whispers persist across alts, strip kstrings, sort in DM list, and support dismissal",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                -- Record incoming and outgoing BNet whispers (passing an ephemeral |K12|k RealID kstring as displayName)
                local ok1, tid1, isSelf1 = ns.Store.RecordBNetMessage("alex#1234", "|K12|k", "Alex#1234", 42, "yo dungeon?", false, 701)
                T.assertTrue(ok1, "incoming BNet whisper recorded")
                T.assertEqual(tid1, "bnet:alex#1234", "BNet threadId format")
                T.assertFalse(isSelf1, "incoming is not self")

                -- Duplicate lineID is ignored
                local dupOk = ns.Store.RecordBNetMessage("alex#1234", "|K12|k", "Alex#1234", 42, "yo dungeon?", false, 701)
                T.assertFalse(dupOk, "duplicate BNet lineID skipped")

                Mock.SetState({ now = Mock.GetState().now + 5 })
                local ok2, tid2, isSelf2 = ns.Store.RecordBNetMessage("alex#1234", "Alex", "Alex#1234", 42, "omw!", true, 702)
                T.assertTrue(ok2, "outgoing BNet whisper recorded")
                T.assertEqual(tid2, "bnet:alex#1234", "same BNet thread")
                T.assertTrue(isSelf2, "outgoing marked self")

                -- Persisted thread name avoids saving |K...|k kstrings
                local thread = ns.Store.GetBNetThread("alex#1234")
                T.assertTrue(thread ~= nil, "BNet thread persisted")
                T.assertEqual(thread.name, "Alex", "clean display name persisted")

                local conv = ns.Store.GetBNetConversation("alex#1234")
                T.assertEqual(#conv, 2, "two-way BNet conversation")
                T.assertFalse(conv[1].isOutgoing, "first message incoming")
                T.assertTrue(conv[2].isOutgoing, "second message outgoing")

                -- Appears in unified GetDMThreads even without any character whispers
                ns.Store.IncrementUnread("bnet:alex#1234")
                local dms = ns.Store.GetDMThreads()
                T.assertEqual(#dms, 1, "BNet thread appears in GetDMThreads")
                T.assertTrue(dms[1].isBNet == true, "flagged isBNet")
                T.assertEqual(dms[1].unread, 1, "unread badge count")

                -- Dismissing hides thread and clears BNet unread, then new whisper restores it
                ns.Store.DismissDM("bnet:alex#1234")
                T.assertEqual(#ns.Store.GetDMThreads(), 0, "dismissed BNet DM hidden")
                T.assertEqual(ns.Store.GetUnread("bnet:alex#1234"), 0, "BNet unread cleared on dismiss")

                Mock.SetState({ now = Mock.GetState().now + 5 })
                ns.Store.RecordBNetMessage("alex#1234", "Alex", "Alex#1234", 42, "inviting now", false, 703)
                T.assertEqual(#ns.Store.GetDMThreads(), 1, "BNet DM restored on new whisper")

                -- Account-wide: switching alts still shows Battle.net DM threads
                Mock.SetState({
                    playerName = "Altchar",
                    playerFullName = "Altchar",
                    playerGuid = "Player-1001-0000ALT9",
                })
                local altNS = Mock.LoadYapperCore()
                altNS.Store.Init()
                T.assertEqual(#altNS.Store.GetDMThreads(), 1, "alt sees account-wide BNet DM thread")
                T.assertEqual(#altNS.Store.GetBNetConversation("alex#1234"), 3, "alt sees full BNet conversation")
            end,
        },
        {
            name = "Session breaks detect strictly recorded login boundaries",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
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
            name = "Party loot parses Need/Greed/Pass rolls, dedupes won+received, filters quality, and tracks ready check",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                Mock.SetUnit("party1", { name = "Borin Ironbrook", class = "HUNTER", guid = "Player-1001-0000BBBB" })
                Mock.SetGuidInfo("Player-1001-0000BBBB", "Hunter", "HUNTER", "Orc", "Orc", 2, "Borin Ironbrook", "Camelot")
                local active = ns.Store.SyncActiveParty("Party-LOOT")
                T.assertTrue(active ~= nil, "active party created")

                local blueItem = "|cff0070dd|Hitem:5194::::::::20:::::::|h[Taskmaster Axe]|h|r"
                local grayItem = "|cff9d9d9d|Hitem:1234::::::::10:::::::|h[Broken Fang]|h|r"

                -- Simulate full group loot roll sequence
                T.assertTrue(ns.Store.RecordPartyLootChat("You have selected Need for: " .. blueItem), "recorded need select")
                T.assertTrue(ns.Store.RecordPartyLootChat("Borin Ironbrook has selected Greed for: " .. blueItem), "recorded greed select")
                T.assertTrue(ns.Store.RecordPartyLootChat("Need Roll - 88 for " .. blueItem .. " by Aria Thornfield"), "recorded need roll")
                T.assertTrue(ns.Store.RecordPartyLootChat("Greed Roll - 42 for " .. blueItem .. " by Borin Ironbrook"), "recorded greed roll")
                T.assertTrue(ns.Store.RecordPartyLootChat("You won: " .. blueItem), "recorded winner")
                -- Immediate redundant "You receive loot:" echo should be deduplicated
                T.assertFalse(ns.Store.RecordPartyLootChat("You receive loot: " .. blueItem .. "."), "deduped receive loot echo")

                -- Direct gray loot
                T.assertTrue(ns.Store.RecordPartyLootChat("Borin Ironbrook receives loot: " .. grayItem .. "x2."), "recorded direct gray loot")

                -- Quality filtering (Uncommon+ = 2 default)
                local uncommonPlus = ns.Store.GetPartyLoot(active.id, 2)
                T.assertEqual(#uncommonPlus, 1, "Uncommon+ filter returns 1 blue drop")
                T.assertEqual(uncommonPlus[1].itemName, "Taskmaster Axe", "item name parsed")
                T.assertEqual(uncommonPlus[1].quality, 3, "rare quality parsed from hex")
                T.assertEqual(uncommonPlus[1].winnerRollType, "need", "winner roll type")
                T.assertEqual(uncommonPlus[1].winnerRoll, 88, "winner roll value")
                T.assertEqual(#uncommonPlus[1].rolls, 2, "2 participant rolls recorded")
                T.assertTrue(uncommonPlus[1].rolls[1].isWinner == true, "winner sorted first")
                T.assertEqual(uncommonPlus[1].rolls[2].roll, 42, "second roll preserved")

                local allLoot = ns.Store.GetPartyLoot(active.id, 0)
                T.assertEqual(#allLoot, 2, "All Loot filter returns both blue and gray drops")
                T.assertEqual(allLoot[1].quantity, 2, "stack quantity parsed on gray drop")

                -- Ready check tracking
                ns.Store.StartReadyCheck()
                T.assertTrue(ns.Store.IsReadyCheckActive(), "ready check active")
                ns.Store.SetMemberReadyState("party1", true)
                T.assertEqual(ns.Store.GetMemberReadyState("Borin Ironbrook-Camelot"), "ready", "party1 marked ready")
                ns.Store.ClearReadyCheck()
                T.assertNil(ns.Store.GetMemberReadyState("Borin Ironbrook-Camelot"), "ready state cleared")
            end,
        },
        {
            name = "ClearAllChatVisibleUnread clears unmuted channels, DMs, and parties while preserving BNet and muted channels",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                ns.Store.ToggleChatChannelMuted("Trade (Services)")
                ns.Store.IncrementUnread("channel:General")
                ns.Store.IncrementUnread("channel:Trade")
                ns.Store.IncrementUnread("channel:Trade (Services)")
                ns.Store.IncrementUnread("dm:Borin Ironbrook-Camelot")
                ns.Store.IncrementUnread("party:123")
                ns.Store.IncrementUnread("bnet:alex#1234")

                ns.Store.ClearAllChatVisibleUnread()

                T.assertEqual(ns.Store.GetUnread("channel:General"), 0, "unmuted General cleared")
                T.assertEqual(ns.Store.GetUnread("channel:Trade"), 0, "unmuted Trade cleared")
                T.assertEqual(ns.Store.GetUnread("dm:Borin Ironbrook-Camelot"), 0, "character DM cleared")
                T.assertEqual(ns.Store.GetUnread("party:123"), 0, "party cleared")
                T.assertEqual(ns.Store.GetUnread("channel:Trade (Services)"), 1, "chat-muted channel preserved")
                T.assertEqual(ns.Store.GetUnread("bnet:alex#1234"), 1, "BNet DM preserved")
                T.assertFalse(ns.Store.IsChannelMuted("Trade (Services)"), "chat mute does not affect Analytics mute")
            end,
        },
        {
            name = "Store.Init normalizes legacy sharded LookingForGroup channels into LFG",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                YapperDB = {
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
                T.assertEqual(ns.Store.GetChatWindowConfig().lastThreadId, "channel:LFG", "lastThreadId migrated to channel:LFG")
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
            name = "Actions.GetPlayerPresence persists Battle.net friend links across relogs and detects bounced whispers",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                Mock.LoadModule("addons/Yapper/src/Actions.lua", "Yapper", ns)
                ns.Store.Init()

                local guid = "Player-1001-0000BRIG"
                ns.Store.RecordMessage("bedtime", "Borin Ironbrook-Camelot", "Whisper", "Whisper", guid, 951)
                local p = ns.Store.GetPlayer("Borin Ironbrook-Camelot")
                T.assertTrue(p ~= nil, "player stored")

                -- Simulate Battle.net friend seen online on Borin Ironbrook -> persists bnetKey
                local mockBNetInfo = {
                    bnetAccountID = 77,
                    battleTag = "Borin#1234",
                    accountName = "Brig",
                    appearOffline = false,
                    gameAccountInfo = {
                        isOnline = true,
                        playerGuid = guid,
                        characterName = "Borin Ironbrook",
                    },
                }
                _G.BNGetNumFriends = function() return 1 end
                _G.C_BattleNet = {
                    GetFriendAccountInfo = function()
                        return mockBNetInfo
                    end,
                }
                ns.Actions.RefreshFriendsCache()
                T.assertEqual(p.bnetKey, "borin#1234", "bnetKey persisted on YapperPlayer")
                local onlinePres = ns.Actions.GetPlayerPresence("Borin Ironbrook-Camelot", p)
                T.assertEqual(onlinePres.status, "online", "online while playing this character")
                T.assertTrue(onlinePres.isLive, "presence is live")

                -- Simulate next-day relog while Battle.net friend is offline (fresh Actions module, playerGuid nil)
                local ns2 = Mock.LoadYapperCore()
                Mock.LoadModule("addons/Yapper/src/Actions.lua", "Yapper", ns2)
                ns2.Store.Init()
                mockBNetInfo = {
                    bnetAccountID = 77,
                    battleTag = "Borin#1234",
                    accountName = "Brig",
                    appearOffline = false,
                    gameAccountInfo = { isOnline = false },
                }
                ns2.Actions.RefreshFriendsCache()
                local p2 = ns2.Store.GetPlayer("Borin Ironbrook-Camelot")
                local offlinePres = ns2.Actions.GetPlayerPresence("Borin Ironbrook-Camelot", p2)
                T.assertEqual(offlinePres.status, "offline", "detected offline after relog via persisted bnetKey")
                T.assertTrue(offlinePres.isLive, "persisted BNet offline status is live")
                T.assertFalse(offlinePres.bnetOnline, "Battle.net account is offline")

                -- Simulate Battle.net friend online on an alt -> this character is offline, bnetOnline is true
                mockBNetInfo = {
                    bnetAccountID = 77,
                    battleTag = "Borin#1234",
                    accountName = "Brig",
                    appearOffline = false,
                    gameAccountInfo = {
                        isOnline = true,
                        playerGuid = "Player-1001-0000ALT1",
                        characterName = "Alt Character",
                    },
                }
                ns2.Actions.RefreshFriendsCache()
                local altPres = ns2.Actions.GetPlayerPresence("Borin Ironbrook-Camelot", p2)
                T.assertEqual(altPres.status, "offline", "character is offline while friend is on alt")
                T.assertTrue(altPres.bnetOnline, "Battle.net account flagged online")
                T.assertEqual(altPres.bnetCharacter, "Alt Character", "alt character name captured")

                -- Non-friend bounced whisper marks temporary offline and clears when they speak
                ns2.Store.RecordMessage("hey", "Stranger-Camelot", "General", "General - Durotar", "Player-1001-0000STRG", 952)
                local sp = ns2.Store.GetPlayer("Stranger-Camelot")
                T.assertEqual(ns2.Actions.GetPlayerPresence("Stranger-Camelot", sp).status, "unknown", "stranger starts unknown")
                local matched = ns2.Actions.HandleSystemOfflineMessage("No player named 'Stranger' is currently playing.")
                T.assertTrue(matched, "system offline bounce matched")
                local bouncedPres = ns2.Actions.GetPlayerPresence("Stranger-Camelot", sp)
                T.assertEqual(bouncedPres.status, "offline", "stranger marked offline after bounce")
                T.assertFalse(bouncedPres.isLive, "temporary offline is not live")

                ns2.Store.RecordMessage("im back", "Stranger-Camelot", "General", "General - Durotar", "Player-1001-0000STRG", 953)
                T.assertEqual(ns2.Actions.GetPlayerPresence("Stranger-Camelot", sp).status, "unknown", "speaking clears temporary offline")
            end,
        },
        {
            name = "Character rename migrates playerKey, DM history, unread counts, and prevents recycled-name GUID collision",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadYapperCore()
                ns.Store.Init()

                local selfGuid = Mock.GetState().playerGuid
                local guidA = "Player-1001-0000RENA"
                local guidB = "Player-1001-0000RENB"

                -- Incoming and outgoing whispers under old full surname
                ns.Store.RecordMessage("hey before rename", "Old First-Camelot", "Whisper", "Whisper", guidA, 1001)
                ns.Store.RecordMessage("[To Old First] reply before rename", "Aria Thornfield-Camelot", "Whisper", "Whisper", selfGuid, 1002, "Old First-Camelot")
                ns.Store.IncrementUnread("dm:Old First-Camelot")
                ns.Store.SetLastChatThread("dm:Old First-Camelot")

                -- First-word-only UnitName truncation does NOT trigger a false rename
                ns.Store.RecordMessage("still me", "Old-Camelot", "General", "General - Durotar", guidA, 1003)
                T.assertTrue(ns.Store.GetPlayer("Old First-Camelot") ~= nil, "surname-dropped variant preserves full key")
                T.assertEqual(ns.Store.GetPlayer("Old First-Camelot").name, "Old First", "surname preserved")

                -- Genuine rename from multi-word "Old First" to single-word "Renamed" (same GUID)
                ns.Store.RecordMessage("new name who dis", "Renamed-Camelot", "Whisper", "Whisper", guidA, 1004)
                T.assertNil(ns.Store.GetPlayer("Old First-Camelot"), "old key migrated away")
                local renamed = ns.Store.GetPlayer("Renamed-Camelot")
                T.assertTrue(renamed ~= nil, "player re-keyed to Renamed-Camelot")
                T.assertEqual(renamed.name, "Renamed", "display name updated even from multi-word to single-word")
                T.assertEqual(renamed.previousNames and renamed.previousNames[1], "Old First", "previous name recorded")
                T.assertEqual(ns.Store.GetUnread("dm:Old First-Camelot"), 0, "old DM unread cleared")
                T.assertEqual(ns.Store.GetUnread("dm:Renamed-Camelot"), 1, "unread migrated to new DM thread")
                T.assertEqual(ns.Store.GetChatWindowConfig().lastThreadId, "dm:Renamed-Camelot", "lastThreadId migrated")

                -- Both old incoming/outgoing and new incoming whispers stay in ONE unified DM conversation
                local dms = ns.Store.GetDMThreads()
                T.assertEqual(#dms, 1, "single unified DM thread after rename")
                T.assertEqual(dms[1].playerKey, "Renamed-Camelot", "DM thread uses new key")
                local conv = ns.Store.GetDMConversation("Renamed-Camelot")
                T.assertEqual(#conv, 3, "all 3 whispers (old in, old out, new in) preserved together")

                -- Another character later claims a freed name ("Claimed-Camelot") with a DIFFERENT GUID
                ns.Store.RecordMessage("original owner", "Claimed-Camelot", "General", "General - Durotar", guidA, 1005)
                -- Simulate original owner under Claimed-Camelot first, then brand-new GUID B claims "Claimed-Camelot"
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
    })
end
