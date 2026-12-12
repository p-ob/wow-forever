---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

local function setupCommMock()
    local sent = {}
    local lockdown = false
    _G.C_ChatInfo = {
        RegisterAddonMessagePrefix = function() return 0 end,
        IsAddonMessagePrefixRegistered = function() return true end,
        SendAddonMessage = function(prefix, message, chatType, target)
            table.insert(sent, { prefix = prefix, message = message, chatType = chatType, target = target })
            return 0
        end,
        InChatMessagingLockdown = function() return lockdown end,
        AreOutgoingAddonChatMessagesRestricted = function() return false end,
    }
    return {
        sent = sent,
        setLockdown = function(v) lockdown = v end,
    }
end

---@param sent table[]
---@param msgType string
---@return table[]
local function filterSent(sent, msgType)
    local out = {}
    local needle = "|" .. msgType .. "|"
    for i = 1, #sent do
        if sent[i].message:find(needle, 1, true) then
            table.insert(out, sent[i])
        end
    end
    return out
end

local function setupGroup(ns)
    Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
    Mock.SetUnit("party1", { name = "Borin", class = "HUNTER", guid = "Player-1001-0000BBBB" })
    Mock.SetUnit("party2", { name = "Elara", class = "MAGE", guid = "Player-1001-0000CCCC" })
    Mock.LoadModule("addons/Squawker/src/Core/Events.lua", "Squawker", ns)
    Mock.FireEvent("ADDON_LOADED", "Squawker")
    ns.Comm.ResetState()
    ns.Comm.Init()
    ns.PartyBackfill.ResetState()
    Mock.FireEvent("GROUP_JOINED", 1, "Party-BF-1")
    local party = ns.Store.GetActiveParty()
    return party
end

return function(T)
    T.suite("Chat/Party/Backfill", {
        {
            name = "Merging shared messages and loot is idempotent, tolerates clock skew, and never overrides local data",
            fn = function()
                Mock.Reset()
                setupCommMock()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                local party = setupGroup(ns)
                T.assertNotNil(party, "active party exists")
                local now = Mock.GetState().now

                ns.Store.RecordPartyMessage("Borin-Camelot", "Borin", "HUNTER", "pull in 5", "Party")
                local localCount = #party.messages

                local incoming = {
                    { t = now - 30, senderKey = "Borin-Camelot", senderName = "Borin", chatType = "Party", m = "pull in 5" }, -- same msg, 30s skew
                    { t = now - 600, senderKey = "Elara-Camelot", senderName = "Elara", chatType = "Party", m = "need mana" },
                    { t = now - 900, senderKey = "", senderName = "", chatType = "BossEmote", m = "Van Cleef yells!" },
                }
                local added = ns.Store.MergeBackfilledPartyMessages(party, incoming)
                T.assertEqual(added, 2, "two new messages merged, skewed duplicate skipped")
                T.assertEqual(#party.messages, localCount + 2, "message count grew by two")
                T.assertEqual(party.messages[1].m, "Van Cleef yells!", "messages sorted chronologically")
                T.assertTrue(party.messages[1].backfilled, "merged message flagged as backfilled")
                T.assertNil(party.messages[#party.messages].backfilled, "local message not flagged")
                T.assertEqual(ns.Store.MergeBackfilledPartyMessages(party, incoming), 0, "repeat merge adds nothing")

                -- Loot: local entry lacks a winner; shared entry fills it in and adds a new drop
                local link = "|cff0070dd|Hitem:5194::::::::20:::::::|h[Taskmaster Axe]|h|r"
                local link2 = "|cffa335ee|Hitem:5191::::::::20:::::::|h[Cruel Barb]|h|r"
                party.loot = {
                    {
                        id = "local-1", t = now - 120, itemLink = link, itemName = "Taskmaster Axe", itemID = 5194, quality = 3,
                        rolls = { { playerName = "Aria", playerKey = "Aria Thornfield-Camelot", rollType = "greed", roll = 40 } },
                        pending = true,
                    },
                }
                local sharedLoot = {
                    {
                        t = now - 100, itemLink = link, winnerName = "Borin", winnerKey = "Borin-Camelot", winnerClass = "HUNTER",
                        winnerRollType = "need", winnerRoll = 88,
                        rolls = {
                            { playerName = "Aria", playerKey = "Aria Thornfield-Camelot", rollType = "pass" }, -- local roll must win
                            { playerName = "Borin", playerKey = "Borin-Camelot", rollType = "need", roll = 88 },
                        },
                    },
                    { t = now - 50, itemLink = link2, winnerName = "Elara", winnerKey = "Elara-Camelot", winnerRollType = "greed", rolls = {} },
                }
                local lootAdded, lootUpdated = ns.Store.MergeBackfilledPartyLoot(party, sharedLoot)
                T.assertEqual(lootAdded, 1, "new drop added")
                T.assertEqual(lootUpdated, 1, "existing drop updated")
                local axe = party.loot[1]
                T.assertEqual(axe.winnerName, "Borin", "missing winner filled in")
                T.assertNil(axe.pending, "pending cleared once winner known")
                T.assertEqual(#axe.rolls, 2, "only the unknown roll was added")
                T.assertEqual(axe.rolls[1].rollType == "greed" and "greed" or axe.rolls[2].rollType, "greed", "local Aria roll kept as greed")
                T.assertTrue(party.loot[2].backfilled, "new drop flagged as backfilled")
                local again1, again2 = ns.Store.MergeBackfilledPartyLoot(party, sharedLoot)
                T.assertEqual(again1 + again2, 0, "repeat loot merge changes nothing")
            end,
        },
        {
            name = "Responder election is deterministic, a claim cancels other responders, and the elected responder sends paced data",
            fn = function()
                Mock.Reset()
                local api = setupCommMock()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                local party = setupGroup(ns)
                local PB = ns.PartyBackfill

                -- Deterministic rank & delay
                local keys = { "Borin-Camelot", "Elara-Camelot", "Aria Thornfield-Camelot" }
                T.assertEqual(PB.ComputeResponderRank("Aria Thornfield-Camelot", "Borin-Camelot", keys), 0, "Aria ranks first after excluding requester")
                T.assertEqual(PB.ComputeResponderRank("Elara-Camelot", "Borin-Camelot", keys), 1, "Elara ranks second")
                T.assertTrue(PB.ComputeResponderDelay(5, true, 0) < PB.ComputeResponderDelay(0, false, 0), "leader always responds before others")

                ns.Store.RecordPartyMessage("Elara-Camelot", "Elara", "MAGE", "ready", "Party")
                for i = 1, 12 do
                    ns.Store.RecordPartyMessage("Elara-Camelot", "Elara", "MAGE", "message number " .. i .. " with some extra padding text", "Party")
                end
                for i = #api.sent, 1, -1 do
                    table.remove(api.sent, i)
                end

                -- Request #1 is claimed by Elara before our timer fires -> we stay silent
                local req1 = ns.Comm.EncodeFrames("PBQ", "aaaa1111~0~0~0")[1]
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, req1, "PARTY", "Borin-Camelot")
                T.assertEqual(#filterSent(api.sent, "PBC"), 0, "no immediate claim (responder delay)")
                local claim = ns.Comm.EncodeFrames("PBC", "aaaa1111")[1]
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, claim, "PARTY", "Elara-Camelot")
                Mock.FlushTimers()
                T.assertEqual(#filterSent(api.sent, "PBC"), 0, "claim by another member cancels our response")
                T.assertEqual(#filterSent(api.sent, "PBD"), 0, "no data sent for a claimed request")

                -- Request from a non-member is ignored
                local reqOutsider = ns.Comm.EncodeFrames("PBQ", "cccc3333~0~0~0")[1]
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, reqOutsider, "PARTY", "Stranger-Camelot")
                Mock.FlushTimers()
                T.assertEqual(#filterSent(api.sent, "PBC"), 0, "outsider request ignored")

                -- Request #2 is unclaimed -> we claim on PARTY and whisper paced data to Borin
                local req2 = ns.Comm.EncodeFrames("PBQ", "bbbb2222~0~0~0")[1]
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, req2, "PARTY", "Borin-Camelot")
                Mock.FlushTimers()
                local claims = filterSent(api.sent, "PBC")
                T.assertEqual(#claims, 1, "claim sent")
                T.assertEqual(claims[1].chatType, "PARTY", "claim sent on group channel")
                local dataFrames = {}
                for i = 1, #api.sent do
                    if api.sent[i].chatType == "WHISPER" then
                        table.insert(dataFrames, api.sent[i])
                    end
                end
                T.assertTrue(#dataFrames >= 3, "multiple data frames whispered (chunked/paced)")
                for i = 1, #dataFrames do
                    T.assertEqual(dataFrames[i].target, "Borin-Camelot", "data whispered only to requester")
                    T.assertTrue(#dataFrames[i].message <= 255, "every frame fits the 255-byte limit")
                end
                T.assertTrue(dataFrames[#dataFrames].message:find("bbbb2222~E", 1, true) ~= nil, "end marker sent last")

                -- Encoded messages round-trip cleanly
                local payloads = PB.BuildResponsePayloads("n1", party, 0, 0, false)
                local first = payloads[1]
                local body = first:sub(#"n1~M~" + 1)
                local rec = PB.DecodeMessage((body:find(",", 1, true)) and body:sub(1, body:find(",", 1, true) - 1) or body)
                T.assertNotNil(rec, "message record decodes")
                T.assertEqual(rec.senderKey, "Elara-Camelot", "sender preserved")
            end,
        },
        {
            name = "Requester accepts data only from the first member responder for its nonce, merges silently, and stores shared stats",
            fn = function()
                Mock.Reset()
                local api = setupCommMock()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                local party = setupGroup(ns)
                local PB = ns.PartyBackfill

                local listenerCalls = 0
                PB.RegisterListener(function()
                    listenerCalls = listenerCalls + 1
                end)

                -- GROUP_JOINED scheduled a "join" request after 4s; advance just past it (not past the 8s retry timeout)
                Mock.AdvanceTime(4.5, true)
                local reqs = filterSent(api.sent, "PBQ")
                T.assertEqual(#reqs, 1, "backfill request sent after joining")
                T.assertEqual(reqs[1].chatType, "PARTY", "request sent on PARTY")
                local nonce, _, _, wantStats = reqs[1].message:match("|PBQ|([^~]+)~([^~]*)~([^~]*)~([^~]*)$")
                T.assertNotNil(nonce, "nonce present")
                T.assertEqual(wantStats, "1", "mid-run join asks for stats")

                local unreadBefore = ns.Store.GetTotalUnread and ns.Store.GetTotalUnread() or 0
                local now = Mock.GetState().now
                local msgA = PB.EncodeMessage({ t = now - 300, senderKey = "Borin-Camelot", senderName = "Borin", chatType = "Party", m = "welcome!" })
                local msgB = PB.EncodeMessage({ t = now - 200, senderKey = "Elara-Camelot", senderName = "Elara", chatType = "Party", m = "boss next" })

                -- Outsider data rejected
                local outsiderFrame = ns.Comm.EncodeFrames("PBD", nonce .. "~M~" .. msgA)[1]
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, outsiderFrame, "WHISPER", "Stranger-Camelot")
                T.assertEqual(#party.messages, 0, "outsider data rejected")

                -- Wrong nonce rejected
                local wrongFrame = ns.Comm.EncodeFrames("PBD", "deadbeef~M~" .. msgA)[1]
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, wrongFrame, "WHISPER", "Borin-Camelot")
                T.assertEqual(#party.messages, 0, "data for an unknown nonce rejected")

                -- Borin's data accepted (multi-part chunked frames)
                local bigBatch = { msgA, msgB }
                for i = 1, 6 do
                    table.insert(bigBatch, PB.EncodeMessage({ t = now - 100 + i, senderKey = "Borin-Camelot", senderName = "Borin", chatType = "Party", m = "long backfilled line " .. i .. " padded to force chunking across frames" }))
                end
                local frames = ns.Comm.EncodeFrames("PBD", nonce .. "~M~" .. table.concat(bigBatch, ","), "bf1")
                T.assertTrue(#frames >= 2, "batch spans multiple frames")
                for i = 1, #frames do
                    ns.Comm.OnAddonMessage(ns.Comm.PREFIX, frames[i], "WHISPER", "Borin-Camelot")
                end
                T.assertEqual(#party.messages, 8, "all chunked messages merged")
                T.assertTrue(party.messages[1].backfilled, "merged messages flagged")
                T.assertTrue(listenerCalls >= 1, "listener notified to refresh UI")
                local unreadAfter = ns.Store.GetTotalUnread and ns.Store.GetTotalUnread() or 0
                T.assertEqual(unreadAfter, unreadBefore, "backfill does not create unread counts")

                -- Another member's data is rejected once Borin is the locked-in responder
                local elaraFrame = ns.Comm.EncodeFrames("PBD", nonce .. "~M~" .. PB.EncodeMessage({ t = now - 50, senderKey = "Elara-Camelot", senderName = "Elara", chatType = "Party", m = "spoof?" }))[1]
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, elaraFrame, "WHISPER", "Elara-Camelot")
                T.assertEqual(#party.messages, 8, "second responder rejected")

                -- Shared stats stored separately from local stats
                local statsPayload = table.concat({
                    nonce, "S", "damage", "5000", "9000", "120",
                    "k1;Borin-Camelot;Borin;HUNTER;;5000;41.6;,k2;Aria Thornfield-Camelot;Aria;PALADIN;;4000;33.3;",
                }, "~")
                local statsFrames = ns.Comm.EncodeFrames("PBD", statsPayload, "st1")
                for i = 1, #statsFrames do
                    ns.Comm.OnAddonMessage(ns.Comm.PREFIX, statsFrames[i], "WHISPER", "Borin-Camelot")
                end
                T.assertNil(party.stats, "local stats untouched")
                T.assertNotNil(party.backfilledStats, "shared stats stored")
                T.assertEqual(party.backfilledStats.sharedBy, "Borin", "shared stats attributed")
                local dmg = party.backfilledStats.metrics.damage
                T.assertEqual(#dmg.sources, 2, "both sources stored")
                T.assertTrue(dmg.sources[2].isLocalPlayer, "local player recomputed on receive")

                -- End marker clears the pending request; later data is rejected
                local endFrame = ns.Comm.EncodeFrames("PBD", nonce .. "~E")[1]
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, endFrame, "WHISPER", "Borin-Camelot")
                T.assertNil(PB.GetPendingRequest(), "pending request cleared after end marker")
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, ns.Comm.EncodeFrames("PBD", nonce .. "~M~" .. PB.EncodeMessage({ t = now, senderKey = "Borin-Camelot", senderName = "Borin", chatType = "Party", m = "late" }))[1], "WHISPER", "Borin-Camelot")
                T.assertEqual(#party.messages, 8, "data after end marker rejected")
            end,
        },
        {
            name = "Loot merge keeps duplicate copies separate one-to-one and never evicts newer local drops at the cap",
            fn = function()
                Mock.Reset()
                setupCommMock()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                local party = setupGroup(ns)
                local now = Mock.GetState().now
                local link = "|cff0070dd|Hitem:5194::::::::20:::::::|h[Taskmaster Axe]|h|r"

                party.loot = {}
                local twoCopies = {
                    { t = now - 100, itemLink = link, winnerName = "Borin", winnerKey = "Borin-Camelot", winnerRollType = "need", rolls = {} },
                    { t = now - 90, itemLink = link, winnerName = "Elara", winnerKey = "Elara-Camelot", winnerRollType = "greed", rolls = {} },
                }
                local added = ns.Store.MergeBackfilledPartyLoot(party, twoCopies)
                T.assertEqual(added, 2, "two copies of the same item won by different players stay separate")
                local again = ns.Store.MergeBackfilledPartyLoot(party, twoCopies)
                T.assertEqual(again, 0, "retrying the same two records stays idempotent")
                T.assertEqual(#party.loot, 2, "still exactly two drops")

                -- A local drop won by someone else is never treated as the shared drop
                party.loot = {
                    { id = "l1", t = now - 100, itemLink = link, itemName = "Taskmaster Axe", itemID = 5194, quality = 3, winnerName = "Aria", winnerKey = "Aria Thornfield-Camelot", rolls = {} },
                }
                local added2 = ns.Store.MergeBackfilledPartyLoot(party, { twoCopies[1] })
                T.assertEqual(added2, 1, "different winner means a different drop")
                local winners = {}
                for i = 1, #party.loot do
                    winners[party.loot[i].winnerName or ""] = true
                end
                T.assertTrue(winners["Borin"] and winners["Aria"], "both drops kept and local winner untouched")

                -- At the 200-drop cap, an older shared drop of equal quality is evicted instead of a newer local one
                party.loot = {}
                for i = 1, 200 do
                    table.insert(party.loot, { id = "l" .. i, t = now - 1000 + i, itemLink = link, itemName = "Taskmaster Axe", itemID = 5194, quality = 3, rolls = {} })
                end
                local newestId = party.loot[200].id
                ns.Store.MergeBackfilledPartyLoot(party, {
                    { t = now - 5000, itemLink = "|cff0070dd|Hitem:5191::::::::20:::::::|h[Cruel Barb]|h|r", winnerName = "Borin", rolls = {} },
                })
                T.assertEqual(#party.loot, 200, "cap respected")
                T.assertEqual(party.loot[200].id, newestId, "newest local drop survives")
                local foundShared = false
                for i = 1, #party.loot do
                    if party.loot[i].backfilled then
                        foundShared = true
                    end
                end
                T.assertFalse(foundShared, "older shared drop was the one evicted")
            end,
        },
        {
            name = "Exact identity, member-only claims, revalidation, empty-response silence, reset, timeout, and pacing",
            fn = function()
                Mock.Reset()
                local api = setupCommMock()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                local party = setupGroup(ns)
                local PB = ns.PartyBackfill

                -- Exact identity: same short name on another realm is not a group member
                T.assertTrue(PB.IsGroupMember("Borin-Camelot", party), "exact grouped identity accepted")
                T.assertFalse(PB.IsGroupMember("Borin-OtherRealm", party), "same short name on another realm rejected")
                T.assertNil(ns.Actions.FindGroupUnitToken("Borin-OtherRealm"), "unit lookup requires exact identity")

                for i = 1, 3 do
                    ns.Store.RecordPartyMessage("Elara-Camelot", "Elara", "MAGE", "history line " .. i, "Party")
                end
                local function clearSent()
                    for i = #api.sent, 1, -1 do
                        table.remove(api.sent, i)
                    end
                end
                clearSent()

                -- A claim from a non-member does not cancel our response
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, ns.Comm.EncodeFrames("PBQ", "aaaa0001~0~0~0")[1], "PARTY", "Borin-Camelot")
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, ns.Comm.EncodeFrames("PBC", "aaaa0001")[1], "PARTY", "Stranger-Camelot")
                Mock.FlushTimers()
                T.assertEqual(#filterSent(api.sent, "PBC"), 1, "non-member claim ignored; we still respond")
                clearSent()
                ns.PartyBackfill.ResetState()

                -- Nothing newer than the requester's watermark: stay silent (no claim, no end-only reply)
                local future = Mock.GetState().now + 10000
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, ns.Comm.EncodeFrames("PBQ", "aaaa0002~" .. future .. "~" .. future .. "~0")[1], "PARTY", "Borin-Camelot")
                Mock.FlushTimers()
                T.assertEqual(#filterSent(api.sent, "PBC"), 0, "no claim when only the end marker would be sent")
                ns.PartyBackfill.ResetState()

                -- Requester leaves during the election delay: cancel instead of whispering their old party's data
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, ns.Comm.EncodeFrames("PBQ", "aaaa0003~0~0~0")[1], "PARTY", "Borin-Camelot")
                Mock.SetUnit("party1", nil)
                for key, m in pairs(party.members) do
                    if key:lower() == "borin-camelot" then
                        m.left = true
                    end
                end
                Mock.FlushTimers()
                T.assertEqual(#filterSent(api.sent, "PBC"), 0, "no claim after requester left the group")
                T.assertEqual(#filterSent(api.sent, "PBD"), 0, "no data whispered to a former member")
            end,
        },
        {
            name = "Requester waits past the longest election delay, run reset blocks stale stats, and new parties bypass cooldown",
            fn = function()
                Mock.Reset()
                local api = setupCommMock()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                local party = setupGroup(ns)
                local PB = ns.PartyBackfill

                Mock.AdvanceTime(4.5, true)
                local reqs = filterSent(api.sent, "PBQ")
                T.assertEqual(#reqs, 1, "join request sent")
                local firstPending = PB.GetPendingRequest()
                T.assertNotNil(firstPending, "request pending")

                -- The slowest possible responder (rank 10+) waits up to 9.4s; the request must still be open
                Mock.AdvanceTime(PB.ComputeResponderDelay(10, false, 0.4) + 0.1, true)
                T.assertEqual(PB.GetPendingRequest(), firstPending, "request not timed out before the slowest responder")
                T.assertEqual(#filterSent(api.sent, "PBQ"), 1, "no premature retry")

                -- Run reset after the request: shared stats from the old run are rejected
                local nonce = firstPending.nonce
                ns.Store.ResetPartyRunData(party.id)
                local statsPayload = nonce .. "~S~damage~5000~9000~120~k1;Borin-Camelot;Borin;HUNTER;;5000;41.6;"
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, ns.Comm.EncodeFrames("PBD", statsPayload)[1], "WHISPER", "Borin-Camelot")
                T.assertNil(party.backfilledStats, "stats from before the reset are not restored")

                -- Leaving and joining a different group within the cooldown still sends a new request
                Mock.FireEvent("GROUP_LEFT", 1)
                Mock.SetState({ inGroup = true })
                Mock.FireEvent("GROUP_JOINED", 1, "Party-BF-2")
                local before = #filterSent(api.sent, "PBQ")
                Mock.AdvanceTime(4.5, true)
                T.assertEqual(#filterSent(api.sent, "PBQ"), before + 1, "new party gets its own catch-up request")
            end,
        },
        {
            name = "Responder waits for every frame of the last data packet before sending the end marker",
            fn = function()
                Mock.Reset()
                local api = setupCommMock()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                setupGroup(ns)
                for i = 1, 16 do
                    ns.Store.RecordPartyMessage("Elara-Camelot", "Elara", "MAGE", "a fairly long history line number " .. i .. " to force multi-frame packets", "Party")
                end
                for i = #api.sent, 1, -1 do
                    table.remove(api.sent, i)
                end

                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, ns.Comm.EncodeFrames("PBQ", "ffff0001~0~0~0")[1], "PARTY", "Borin-Camelot")
                for _ = 1, 400 do
                    Mock.AdvanceTime(0.1, true)
                end

                local endIdx, lastDataIdx = nil, 0
                for i = 1, #api.sent do
                    local s = api.sent[i]
                    if s.chatType == "WHISPER" then
                        if s.message:find("ffff0001~E", 1, true) then
                            endIdx = i
                        else
                            lastDataIdx = i
                        end
                    end
                end
                T.assertNotNil(endIdx, "end marker sent")
                T.assertTrue(lastDataIdx > 0, "data frames sent")
                T.assertTrue(endIdx > lastDataIdx, "end marker arrives after every data frame")
            end,
        },
    })
end
