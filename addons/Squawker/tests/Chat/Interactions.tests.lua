---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

local function setupCommAPIs()
    local sent = {}
    local bnetSent = {}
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
    _G.C_BattleNet = {
        SendGameData = function(gameAccountID, prefix, data)
            table.insert(bnetSent, { gameAccountID = gameAccountID, prefix = prefix, data = data })
            return 0
        end,
    }

    return {
        sent = sent,
        bnetSent = bnetSent,
        setLockdown = function(v) lockdown = v end,
    }
end

return function(T)
    T.suite("Chat/Interactions", {
        {
            name = "ComputeMessageId is deterministic across realm suffixes, formatting, and +/- 15s clock skew",
            fn = function()
                Mock.Reset()
                setupCommAPIs()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                ns.Interactions.ResetState()

                local id1 = ns.Interactions.ComputeMessageId("Thrall-Camelot", 1700000010, "Anyone up for SM?")
                local id2 = ns.Interactions.ComputeMessageId("Thrall", 1700000014, "  Anyone   up for SM? ")
                local id3 = ns.Interactions.ComputeMessageId("Thrall-Camelot", 1700000010, "[To Jaina] |cff00ff00Anyone up for SM?|r")
                T.assertTrue(id1 ~= nil and id1 ~= "", "fingerprint generated")
                T.assertEqual(id1, id2, "realm suffix and whitespace normalize identically")
                T.assertEqual(id1, id3, "chat formatting and [To X] prefix normalize identically")

                -- BNet messages distinguish sender BattleTags so Alice and Bob saying "gg!" do not collide
                local bnAlice1 = ns.Interactions.ComputeMessageId("Alice#1234", 1700000010, "gg!", { isBNet = true })
                local bnAlice2 = ns.Interactions.ComputeMessageId("alice#1234", 1700000010, "gg!", { isBNet = true })
                local bnBob = ns.Interactions.ComputeMessageId("Bob#5678", 1700000010, "gg!", { isBNet = true })
                T.assertEqual(bnAlice1, bnAlice2, "BNet BattleTag normalizes case-insensitively")
                T.assertTrue(bnAlice1 ~= bnBob, "different BNet participants produce distinct fingerprints")

                -- Candidate IDs include +/- 1 bucket for clock skew tolerance
                local candidates = ns.Interactions.GetCandidateMessageIds("Thrall-Camelot", 1700000015, "Anyone up for SM?")
                T.assertEqual(#candidates, 3, "returns 3 candidate bucket IDs")
                local foundPrev = false
                for i = 1, #candidates do
                    if candidates[i] == id1 then
                        foundPrev = true
                    end
                end
                T.assertTrue(foundPrev, "adjacent bucket (1700000010 vs 1700000015) is matched")
            end,
        },
        {
            name = "ToggleReaction updates local counts, broadcasts RXN +/- packets, and merges with remote peers",
            fn = function()
                Mock.Reset()
                local api = setupCommAPIs()
                _G.IsInGuild = function() return true end
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                ns.Comm.ResetState()
                ns.Interactions.ResetState()

                local notifications = {}
                ns.Interactions.RegisterListener(function(tid)
                    table.insert(notifications, tid)
                end)

                local msgTs = 1700000100
                local msgId = ns.Interactions.ComputeMessageId("Thrall-Camelot", msgTs, "Pulling in 5!")

                -- Peer reacts with "check"
                ns.Comm.OnAddonMessage("SQWK", "S1|RXN|+|check|" .. msgId, "GUILD", "Jaina-Camelot")
                local sums = ns.Interactions.GetReactionsForMessage("channel:Guild", "Thrall-Camelot", msgTs, "Pulling in 5!")
                T.assertEqual(#sums, 1, "one reaction pill after peer reacts")
                T.assertEqual(sums[1].id, "check", "reaction id is check")
                T.assertEqual(sums[1].count, 1, "count is 1")
                T.assertFalse(sums[1].reactedBySelf, "self has not reacted yet")
                T.assertEqual(sums[1].actors[1], "Jaina", "actor list contains Jaina")

                -- Local player toggles "check" on -> count becomes 2 and broadcasts RXN|+
                local added, sent = ns.Interactions.ToggleReaction("channel:Guild", msgId, "check")
                T.assertTrue(added, "reaction added")
                T.assertTrue(sent, "RXN packet broadcast")
                T.assertEqual(#api.sent, 1, "one addon message sent")
                T.assertEqual(api.sent[1].message, "S1|RXN|+|check|" .. msgId, "wire format matches")
                T.assertEqual(api.sent[1].chatType, "GUILD", "sent over GUILD")

                sums = ns.Interactions.GetReactionsForMessage("channel:Guild", "Thrall-Camelot", msgTs, "Pulling in 5!")
                T.assertEqual(sums[1].count, 2, "count merged to 2")
                T.assertTrue(sums[1].reactedBySelf, "reactedBySelf is true")

                -- Local player toggles "check" off -> count drops to 1 and broadcasts RXN|-
                local added2, sent2 = ns.Interactions.ToggleReaction("channel:Guild", msgId, "check")
                T.assertFalse(added2, "reaction removed")
                T.assertTrue(sent2, "removal packet broadcast")
                T.assertEqual(api.sent[2].message, "S1|RXN|-|check|" .. msgId, "remove wire format matches")

                sums = ns.Interactions.GetReactionsForMessage("channel:Guild", "Thrall-Camelot", msgTs, "Pulling in 5!")
                T.assertEqual(sums[1].count, 1, "count back to 1")
                T.assertFalse(sums[1].reactedBySelf, "reactedBySelf cleared")

                -- Remote peer removes their reaction -> pill disappears completely
                ns.Comm.OnAddonMessage("SQWK", "S1|RXN|-|check|" .. msgId, "GUILD", "Jaina-Camelot")
                sums = ns.Interactions.GetReactionsForMessage("channel:Guild", "Thrall-Camelot", msgTs, "Pulling in 5!")
                T.assertEqual(#sums, 0, "all reactions removed")
                T.assertTrue(#notifications >= 4, "listeners notified on each change")
            end,
        },
        {
            name = "Clock-skewed peer reaction merges cleanly when local player +1s the same message",
            fn = function()
                Mock.Reset()
                local api = setupCommAPIs()
                _G.IsInGuild = function() return true end
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                ns.Comm.ResetState()
                ns.Interactions.ResetState()

                -- Peer's clock is in bucket N (ts = 1700000010), local clock is in bucket N+1 (ts = 1700000016)
                local peerMsgId = ns.Interactions.ComputeMessageId("Thrall-Camelot", 1700000010, "Ready check!")
                ns.Comm.OnAddonMessage("SQWK", "S1|RXN|+|star|" .. peerMsgId, "GUILD", "Jaina-Camelot")

                local candidates = ns.Interactions.GetCandidateMessageIds("Thrall-Camelot", 1700000016, "Ready check!")
                local sums, canonicalId = ns.Interactions.GetReactionsForMessage("channel:Guild", "Thrall-Camelot", 1700000016, "Ready check!")
                T.assertEqual(#sums, 1, "found peer reaction across bucket boundary")
                T.assertEqual(canonicalId, peerMsgId, "canonicalId adopts peer's exact msgId")

                -- Toggling uses canonicalId so both peers stay in sync
                ns.Interactions.ToggleReaction("channel:Guild", candidates[1], "star", { candidateIds = candidates })
                T.assertEqual(api.sent[1].message, "S1|RXN|+|star|" .. peerMsgId, "broadcast reused peer's msgId")
                local sums2 = ns.Interactions.GetReactionsForMessage("channel:Guild", "Thrall-Camelot", 1700000016, "Ready check!")
                T.assertEqual(sums2[1].count, 2, "counts merged to 2 across clock skew")
            end,
        },
        {
            name = "SendReplyLink broadcasts clean out-of-band RPL packet and peers resolve reply header",
            fn = function()
                Mock.Reset()
                local api = setupCommAPIs()
                _G.IsInGuild = function() return true end
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                ns.Comm.ResetState()
                ns.Interactions.ResetState()

                local targetId = ns.Interactions.ComputeMessageId("Thrall-Camelot", 1700000200, "Anyone need UBRS?")
                local sent, replyId = ns.Interactions.SendReplyLink("channel:Guild", "Count me in!", {
                    threadId = "channel:Guild",
                    msgId = targetId,
                    senderName = "Thrall|Boss",
                    snippet = "Anyone need\nUBRS? | pipe",
                }, { timestamp = 1700000205 })

                T.assertTrue(sent, "RPL packet sent")
                T.assertTrue(replyId ~= nil, "replyId returned")
                T.assertEqual(#api.sent, 1, "one addon packet sent")
                T.assertTrue(api.sent[1].message:find("^S1|RPL|") ~= nil, "RPL frame prefix")

                -- Sanitized locally and retrievable for the outgoing message
                local selfFull = ns.Util.GetSelfIdentity()
                local localRef = ns.Interactions.GetReplyForMessage("channel:Guild", selfFull, 1700000205, "Count me in!")
                T.assertTrue(localRef ~= nil, "local reply metadata stored")
                T.assertEqual(localRef.targetSender, "Thrall Boss", "pipe stripped from sender")
                T.assertEqual(localRef.targetSnippet, "Anyone need UBRS? pipe", "newline and pipe sanitized")

                -- Simulate remote peer Jaina sending an RPL packet for her reply
                local jainaReplyId = ns.Interactions.ComputeMessageId("Jaina-Camelot", 1700000210, "I can tank!")
                ns.Comm.OnAddonMessage("SQWK", "S1|RPL|" .. jainaReplyId .. "|" .. targetId .. "|Thrall Boss|Anyone need UBRS? pipe", "GUILD", "Jaina-Camelot")
                local remoteRef = ns.Interactions.GetReplyForMessage("channel:Guild", "Jaina-Camelot", 1700000212, "I can tank!")
                T.assertTrue(remoteRef ~= nil, "peer resolved reply header")
                T.assertEqual(remoteRef.targetSender, "Thrall Boss", "peer sees target sender")
                T.assertEqual(remoteRef.targetSnippet, "Anyone need UBRS? pipe", "peer sees target snippet")
            end,
        },
        {
            name = "Unsupported public channels and unknown reaction IDs are ignored safely",
            fn = function()
                Mock.Reset()
                local api = setupCommAPIs()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                ns.Comm.ResetState()
                ns.Interactions.ResetState()

                T.assertFalse(ns.Interactions.SupportsThread("channel:General"), "General does not support addon comms")
                T.assertFalse(ns.Interactions.SupportsThread("channel:Trade"), "Trade does not support addon comms")
                T.assertTrue(ns.Interactions.SupportsThread("dm:Jaina-Camelot"), "DM supports addon comms")

                -- Malformed / unknown reaction IDs are ignored
                ns.Comm.OnAddonMessage("SQWK", "S1|RXN|+|invalid_emoji|thrall:100:abcd1234", "WHISPER", "Jaina-Camelot")
                local sums = ns.Interactions.GetReactionsForMessage("dm:Jaina-Camelot", "Thrall", 1500, "test")
                T.assertEqual(#sums, 0, "unknown reaction ID ignored")

                -- Public channel ToggleReaction does not attempt to send addon comm
                local _, sent = ns.Interactions.ToggleReaction("channel:General", "thrall:100:abcd1234", "check")
                T.assertFalse(sent, "no addon packet sent on General")
                T.assertEqual(#api.sent, 0, "zero packets sent")
            end,
        },
        {
            name = "Lockdown rejects reaction commit, multi-bucket self-removal works, and forged RPLs are dropped",
            fn = function()
                Mock.Reset()
                local api = setupCommAPIs()
                _G.IsInGuild = function() return true end
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                ns.Comm.ResetState()
                ns.Interactions.ResetState()

                -- 1. Lockdown prevents local reaction commit when Comm.Send rejects
                api.setLockdown(true)
                local msgId = ns.Interactions.ComputeMessageId("Thrall-Camelot", 1700000300, "Boss pull!")
                local addedLocked, sentLocked = ns.Interactions.ToggleReaction("channel:Guild", msgId, "check")
                T.assertFalse(addedLocked, "reaction not committed during lockdown")
                T.assertFalse(sentLocked, "packet rejected during lockdown")
                local sumsLocked = ns.Interactions.GetReactionsForMessage("channel:Guild", "Thrall-Camelot", 1700000300, "Boss pull!")
                T.assertEqual(#sumsLocked, 0, "no stale local pill after rejected send")
                api.setLockdown(false)

                -- 2. Self-reaction on adjacent bucket is cleanly removed even when peer populates primary bucket
                local adjId = ns.Interactions.ComputeMessageId("Thrall-Camelot", 1700000300, "Boss pull!", { bucketOffset = -1 })
                local primaryId = ns.Interactions.ComputeMessageId("Thrall-Camelot", 1700000300, "Boss pull!", { bucketOffset = 0 })
                ns.Interactions.ToggleReaction("channel:Guild", adjId, "star")
                ns.Comm.OnAddonMessage("SQWK", "S1|RXN|+|star|" .. primaryId, "GUILD", "Jaina-Camelot")
                local cids = ns.Interactions.GetCandidateMessageIds("Thrall-Camelot", 1700000300, "Boss pull!")
                local sumsBefore = ns.Interactions.GetReactionsForMessage("channel:Guild", "Thrall-Camelot", 1700000300, "Boss pull!")
                T.assertEqual(sumsBefore[1].count, 2, "merged count is 2 across buckets")
                T.assertTrue(sumsBefore[1].reactedBySelf, "self reacted before toggle")

                local addedAfter, sentAfter = ns.Interactions.ToggleReaction("channel:Guild", primaryId, "star", { candidateIds = cids })
                T.assertFalse(addedAfter, "toggle removed self-reaction instead of duplicating")
                T.assertTrue(sentAfter, "removal sent")
                local sumsAfter = ns.Interactions.GetReactionsForMessage("channel:Guild", "Thrall-Camelot", 1700000300, "Boss pull!")
                T.assertEqual(sumsAfter[1].count, 1, "only peer reaction remains")
                T.assertFalse(sumsAfter[1].reactedBySelf, "self reaction cleared")

                -- 3. Forged RPL from Uther targeting Thrall's message is ignored
                local thrallMsgId = ns.Interactions.ComputeMessageId("Thrall-Camelot", 1700000400, "Real message")
                ns.Comm.OnAddonMessage("SQWK", "S1|RPL|" .. thrallMsgId .. "|abc:1:12345678|Spoof|Fake quote", "GUILD", "Uther-Camelot")
                local forged = ns.Interactions.GetReplyForMessage("channel:Guild", "Thrall-Camelot", 1700000400, "Real message")
                T.assertTrue(forged == nil, "forged RPL from non-author sender rejected")
            end,
        },
        {
            name = "Out-of-band SPL spell link enrichment round-trips over Comm, rejects spoofs, and re-injects clickable spell links",
            fn = function()
                Mock.Reset()
                local commEnv = setupCommAPIs()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                ns.Comm.ResetState()
                ns.Comm.Init()
                ns.Interactions.ResetState()
                _G.IsInGuild = function() return true end

                local ts = 1700000500
                local outgoing = "Pop |cff71d5ff|Hspell:20925:0|h[Holy Shield (Rank 1)]|h|r on pull!"
                local serverEcho = "Pop Holy Shield (Rank 1) on pull!"

                local sent, msgId = ns.Interactions.SendSpellLinks("channel:Guild", outgoing, { timestamp = ts })
                T.assertTrue(sent, "broadcasts SPL packet over GUILD")
                T.assertNotNil(msgId, "returns deterministic msgId")
                T.assertEqual(#commEnv.sent, 1, "one SPL addon frame sent")
                T.assertContains(commEnv.sent[1].message, "S1|SPL|", "uses SPL wire frame")

                -- Self echo matches immediately and enriches plain server text back into clickable spell link
                local selfKey = ns.Util.GetSelfIdentity()
                local selfLinks = ns.Interactions.GetSpellLinksForMessage("channel:Guild", selfKey, ts, serverEcho)
                T.assertNotNil(selfLinks, "self spell links found for plain server echo")
                T.assertEqual(#selfLinks, 1, "one spell link extracted")
                T.assertEqual(selfLinks[1].spellID, 20925, "spellID preserved")
                T.assertEqual(selfLinks[1].label, "Holy Shield (Rank 1)", "label preserved")

                local enriched = ns.Interactions.ApplySpellLinksToText("Rawand: Pop Holy Shield (Rank 1) on pull!", selfLinks)
                T.assertEqual(
                    enriched,
                    "Rawand: Pop |cff71d5ff|Hspell:20925|h[Holy Shield (Rank 1)]|h|r on pull!",
                    "re-injects clickable spell hyperlink cleanly"
                )

                -- Peer SPL from Jaina is accepted; forged SPL from Uther targeting Jaina is rejected
                local peerEcho = "Try Frostbolt (Rank 6) here"
                local jainaMsgId = ns.Interactions.ComputeMessageId("Jaina-Camelot", ts, peerEcho)
                ns.Comm.OnAddonMessage("SQWK", "S1|SPL|" .. jainaMsgId .. "|99999~Fake Spell", "GUILD", "Uther-Camelot")
                T.assertNil(ns.Interactions.GetSpellLinksForMessage("channel:Guild", "Jaina-Camelot", ts, peerEcho), "forged SPL from wrong sender rejected")

                ns.Comm.OnAddonMessage("SQWK", "S1|SPL|" .. jainaMsgId .. "|116~Frostbolt (Rank 6)", "GUILD", "Jaina-Camelot")
                local peerLinks = ns.Interactions.GetSpellLinksForMessage("channel:Guild", "Jaina-Camelot", ts, peerEcho)
                T.assertNotNil(peerLinks, "authentic peer SPL stored")
                T.assertEqual(peerLinks[1].spellID, 116, "peer spellID decoded")
                T.assertEqual(peerLinks[1].label, "Frostbolt (Rank 6)", "peer spell label decoded")

                -- Mixed spell + item link preserves item link brackets in hash so lookup matches server echo
                local mixedOut = "Use |cff71d5ff|Hspell:116:0|h[Frostbolt]|h|r with |cffffffff|Hitem:118::::::::1:::::::|h[Minor Healing Potion]|h|r"
                local mixedEcho = "Use Frostbolt with |cffffffff|Hitem:118::::::::1:::::::|h[Minor Healing Potion]|h|r"
                local sentMixed = ns.Interactions.SendSpellLinks("channel:Guild", mixedOut, { timestamp = ts + 60 })
                T.assertTrue(sentMixed, "broadcasts SPL for mixed spell+item message")
                local mixedLinks = ns.Interactions.GetSpellLinksForMessage("channel:Guild", selfKey, ts + 60, mixedEcho)
                T.assertNotNil(mixedLinks, "mixed spell+item message resolves SPL despite item link brackets")

                -- Longer spell labels are linked before shorter substrings ("Greater Heal" before "Heal")
                local overlapEnriched = ns.Interactions.ApplySpellLinksToText("Cast Heal or Greater Heal!", {
                    { spellID = 2054, label = "Heal" },
                    { spellID = 2060, label = "Greater Heal" },
                })
                T.assertEqual(
                    overlapEnriched,
                    "Cast |cff71d5ff|Hspell:2054|h[Heal]|h|r or |cff71d5ff|Hspell:2060|h[Greater Heal]|h|r!",
                    "links Greater Heal and Heal independently without clobbering"
                )

                -- Already-bracketed spell labels (e.g. Battle.net echoes) do not get double-bracketed
                local bracketedEnriched = ns.Interactions.ApplySpellLinksToText("Try [Fireball] now!", {
                    { spellID = 133, label = "Fireball" },
                })
                T.assertEqual(
                    bracketedEnriched,
                    "Try |cff71d5ff|Hspell:133|h[Fireball]|h|r now!",
                    "replaces bracketed spell label without double brackets"
                )

                -- Thread-level quick check returns true for Guild and false for empty threads
                T.assertTrue(ns.Interactions.HasSpellLinksForThread("channel:Guild"), "HasSpellLinksForThread true for Guild")
                T.assertFalse(ns.Interactions.HasSpellLinksForThread("channel:Officer"), "HasSpellLinksForThread false for empty thread")
            end,
        },
    })
end
