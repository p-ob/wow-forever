---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    local function setupEnv()
        Mock.Reset()
        local ns = Mock.LoadSquawkerActions()
        ns.Store.Init()
        ns.Comm.ResetState()
        ns.Interactions.ResetState()
        ns.Ding.ResetState()
        ns.Ding.Init()

        local addonSent = {}
        _G.C_ChatInfo = _G.C_ChatInfo or {}
        _G.C_ChatInfo.RegisterAddonMessagePrefix = function() return true end
        _G.C_ChatInfo.SendAddonMessage = function(prefix, text, channel, target)
            table.insert(addonSent, { prefix = prefix, text = text, channel = channel, target = target })
            return 0
        end

        local normalChatSent = {}
        _G.C_ChatInfo.SendChatMessage = function(text, channel)
            table.insert(normalChatSent, { text = text, channel = channel })
        end
        _G.C_ChatInfo.InChatMessagingLockdown = function() return false end
        _G.C_ChatInfo.AreOutgoingAddonChatMessagesRestricted = function() return false end
        ns.Comm.Init()

        _G.GetRealZoneText = function() return "Stranglethorn Vale" end
        _G.UnitClass = function() return "Mage", "MAGE" end
        _G.IsInGuild = function() return true end
        _G.IsInGroup = function() return false end
        _G.IsInRaid = function() return false end

        return {
            ns = ns,
            addonSent = addonSent,
            normalChatSent = normalChatSent,
        }
    end

    T.suite("Social/Ding", {
        {
            name = "Broadcasts Squawker-only Ding card by default and supports opt-in normal chat announce",
            fn = function()
                local env = setupEnv()
                local ns = env.ns

                T.assertTrue(ns.Store.GetShareDingMilestones(), "Squawker Ding cards enabled by default")
                T.assertFalse(ns.Store.GetDingNormalChat(), "Normal chat ding disabled by default")

                T.assertTrue(ns.Ding.OnPlayerLevelUp(40), "level 40 triggers Ding card")
                T.assertEqual(#env.normalChatSent, 0, "does not spam normal chat by default")
                T.assertTrue(#env.addonSent >= 1, "broadcasts DING over Comm to GUILD")
                T.assertEqual(env.addonSent[1].channel, "GUILD", "sent to GUILD channel")

                local notices = ns.Store.GetGuildNotices()
                T.assertEqual(#notices, 1, "recorded local guild ding notice")
                T.assertEqual(notices[1].kind, "ding", "notice kind is ding")
                T.assertEqual(notices[1].level, 40, "notice stores level")
                T.assertTrue(type(notices[1].dingId) == "string" and notices[1].dingId ~= "", "notice has deterministic dingId")

                -- Duplicate level event in same session is ignored
                T.assertFalse(ns.Ding.OnPlayerLevelUp(40), "duplicate level 40 ignored")

                -- Opt-in normal chat announce
                ns.Store.SetDingNormalChat(true)
                T.assertTrue(ns.Ding.OnPlayerLevelUp(41), "level 41 announces with normal chat enabled")
                T.assertEqual(#env.normalChatSent, 1, "sent normal chat ding when opted in")
                T.assertEqual(env.normalChatSent[1].channel, "GUILD", "normal chat ding sent to GUILD")
                T.assertTrue(env.normalChatSent[1].text:find("Level 41", 1, true) ~= nil, "normal chat text includes level")
            end,
        },
        {
            name = "Receives peer Ding over Comm, deduplicates, and supports one-click Gratz reaction pill",
            fn = function()
                local env = setupEnv()
                local ns = env.ns

                local dingId = "ding:alice:60:12345"
                local payload = dingId .. "|60|PALADIN|Eastern Plaguelands"
                local sender = { key = "Alice", name = "Alice", rawSender = "Alice-Camelot", isBNet = false }

                ns.Ding.OnCommDing(payload, sender, "GUILD")
                -- Duplicate ignored
                ns.Ding.OnCommDing(payload, sender, "GUILD")

                local notices = ns.Store.GetGuildNotices()
                T.assertEqual(#notices, 1, "recorded one peer ding notice")
                T.assertEqual(notices[1].kind, "ding", "peer notice kind is ding")
                T.assertEqual(notices[1].dingId, dingId, "preserved peer dingId")
                T.assertTrue(notices[1].m:find("60", 1, true) ~= nil, "milestone text includes level 60")

                -- Starter Gratz pill appears even with 0 reactions for peers
                local starter = ns.Interactions.GetReactionsForId("channel:Guild", dingId, true)
                T.assertEqual(#starter, 1, "starter Gratz pill present")
                T.assertEqual(starter[1].id, "gratz", "starter pill is gratz")
                T.assertEqual(starter[1].count, 0, "starter pill starts at 0")
                T.assertEqual(starter[1].displayText, "Gratz", "starter pill text is Gratz")

                -- Own ding card omits 0-count starter Gratz prompt
                local selfBefore = ns.Interactions.GetReactionsForId("channel:Guild", dingId, false)
                T.assertEqual(#selfBefore, 0, "no 0-count starter Gratz pill on own ding")

                -- Clicking Gratz toggles reaction and updates count
                local added, sent = ns.Interactions.ToggleReaction("channel:Guild", dingId, "gratz")
                T.assertTrue(added and sent, "toggled gratz reaction and broadcast over Comm")

                local after = ns.Interactions.GetReactionsForId("channel:Guild", dingId, true)
                T.assertEqual(after[1].count, 1, "gratz count incremented to 1")
                T.assertEqual(after[1].displayText, "Gratz 1", "pill label updates to Gratz 1")
                T.assertTrue(after[1].reactedBySelf, "marked reactedBySelf")

                -- Existing Gratz tally still renders with "Gratz N" label even without starter prompt
                local selfAfter = ns.Interactions.GetReactionsForId("channel:Guild", dingId, false)
                T.assertEqual(#selfAfter, 1, "shows Gratz tally once others react")
                T.assertEqual(selfAfter[1].displayText, "Gratz 1", "formats existing Gratz count as Gratz 1")

                -- Richer reaction palette has all 12 icons
                T.assertEqual(#ns.Interactions.REACTIONS, 12, "expanded reaction palette has 12 icons")
                T.assertTrue(ns.Interactions.REACTION_BY_ID["gratz"] ~= nil, "gratz icon exists")
                T.assertTrue(ns.Interactions.REACTION_BY_ID["fire"] ~= nil, "fire icon exists")
                T.assertTrue(ns.Interactions.REACTION_BY_ID["cheers"] ~= nil, "cheers icon exists")
                T.assertTrue(ns.Interactions.REACTION_BY_ID["loot"] ~= nil, "loot icon exists")
                T.assertTrue(ns.Interactions.REACTION_BY_ID["gg"] ~= nil, "gg icon exists")

                -- PartyBackfill preserves dingId across encode/decode and merge
                local encoded = ns.PartyBackfill.EncodeMessage({
                    t = 1700000000,
                    senderKey = "Alice-Camelot",
                    senderName = "Alice",
                    senderClass = "PALADIN",
                    chatType = "Ding",
                    m = "Alice reached Level 60!",
                    dingId = dingId,
                })
                local decoded = ns.PartyBackfill.DecodeMessage(encoded)
                T.assertNotNil(decoded, "decoded ding backfill message")
                T.assertEqual(decoded.dingId, dingId, "backfill preserves dingId")
                local fakeThread = { id = "p1", messages = {} }
                local mergedCount = ns.Store.MergeBackfilledPartyMessages(fakeThread, { decoded })
                T.assertEqual(mergedCount, 1, "merged backfilled ding message")
                T.assertEqual(fakeThread.messages[1].dingId, dingId, "merged party message retains dingId")

                -- Peer payload sanitizes WoW escape pipes in zone and invalid class tokens
                local dirtyPayload = "ding:bob:40:12345|40|bad_class|Stormwind%7CTInterface\\\\Icons\\\\Foo%7Ct"
                ns.Ding.OnCommDing(dirtyPayload, { key = "Bob", name = "Bob", rawSender = "Bob-Camelot", isBNet = false }, "GUILD")
                local noticesAfter = ns.Store.GetGuildNotices()
                T.assertEqual(#noticesAfter, 2, "recorded sanitized peer ding notice")
                T.assertTrue(noticesAfter[2].m:find("|T", 1, true) == nil, "stripped WoW escape pipe from peer zone")
                T.assertNil(noticesAfter[2].classToken, "rejected invalid classToken from peer payload")
            end,
        },
        {
            name = "Deduplicates companion normal-chat Ding echoes when a matching Ding card is present",
            fn = function()
                local env = setupEnv()
                local ns = env.ns

                T.assertEqual(ns.Ding.ParseNormalChatLevel("Ding! Level 18 in The Barrens!"), 18, "parses level with zone")
                T.assertEqual(ns.Ding.ParseNormalChatLevel("Ding! Level 60!"), 60, "parses level without zone")
                T.assertNil(ns.Ding.ParseNormalChatLevel("Ding! Level 18, come help with RFC!"), "ignores custom chat text")
                T.assertNil(ns.Ding.ParseNormalChatLevel("Gratz on Ding! Level 18!"), "ignores gratz replies")

                -- Build index from both explicit level (guild notice) and dingId-only (backfilled party ding)
                _G.GetNormalizedRealmName = function() return "Camelot" end
                local cards = {
                    {
                        kind = "ding",
                        t = 1700000100,
                        senderKey = "Longbottom Pipeweed",
                        level = 18,
                        dingId = "ding:longbottompipeweed:18:28333335",
                    },
                    {
                        chatType = "Ding",
                        t = 1700000200,
                        senderKey = "Alice-Camelot",
                        dingId = "ding:alice:60:28333336",
                    },
                    {
                        kind = "motd",
                        t = 1700000100,
                        senderKey = "Longbottom Pipeweed",
                        m = "Welcome!",
                    },
                }

                local idx = ns.Ding.BuildEchoIndex(cards, function(c)
                    return c.kind == "ding" or c.chatType == "Ding"
                end)
                T.assertNotNil(idx, "built echo index from ding cards")

                -- Exact timestamp, before card, and after card within 15s window
                T.assertTrue(
                    ns.Ding.IsDuplicateNormalChat(idx, "Longbottom Pipeweed", 1700000100, "Ding! Level 18 in The Barrens!"),
                    "matches same-second normal chat ding with surname"
                )
                T.assertTrue(
                    ns.Ding.IsDuplicateNormalChat(idx, "Longbottom Pipeweed-Camelot", 1700000095, "Ding! Level 18 in The Barrens!"),
                    "matches normal chat arriving before deferred comm card on local realm"
                )
                T.assertTrue(
                    ns.Ding.IsDuplicateNormalChat(idx, "Alice", 1700000210, "Ding! Level 60!"),
                    "matches backfilled ding card via dingId level fallback on local realm"
                )

                -- Different realm with the same character name must NOT be conflated
                T.assertFalse(
                    ns.Ding.IsDuplicateNormalChat(idx, "Alice-OtherRealm", 1700000200, "Ding! Level 60!"),
                    "does not suppress same-name player from another realm"
                )

                -- Non-matching cases stay visible
                T.assertFalse(
                    ns.Ding.IsDuplicateNormalChat(idx, "Longbottom Pipeweed", 1700000120, "Ding! Level 18 in The Barrens!"),
                    "does not suppress outside 15s window"
                )
                T.assertFalse(
                    ns.Ding.IsDuplicateNormalChat(idx, "Longbottom Pipeweed", 1700000100, "Ding! Level 19 in The Barrens!"),
                    "does not suppress different level"
                )
                T.assertFalse(
                    ns.Ding.IsDuplicateNormalChat(idx, "Bob", 1700000100, "Ding! Level 18 in The Barrens!"),
                    "does not suppress different player"
                )
                T.assertFalse(
                    ns.Ding.IsDuplicateNormalChat(idx, "Longbottom Pipeweed", 1700000100, "kk"),
                    "does not suppress normal chat messages"
                )
                T.assertFalse(
                    ns.Ding.IsDuplicateNormalChat(nil, "Longbottom Pipeweed", 1700000100, "Ding! Level 18 in The Barrens!"),
                    "does not suppress when no ding cards exist"
                )

                -- Post-filter helper only suppresses echoes whose card survived into the final rendered rows
                local renderedWithCard = {
                    { timestamp = 1700000100, senderKey = "Longbottom Pipeweed-Camelot", rawText = "Longbottom Pipeweed reached Level 18 in The Barrens!", dingId = "ding:longbottompipeweed:18:28333335" },
                    { timestamp = 1700000100, senderKey = "Longbottom Pipeweed-Camelot", rawText = "Ding! Level 18 in The Barrens!" },
                    { timestamp = 1700000102, senderKey = "Alice-OtherRealm", rawText = "Ding! Level 18 in The Barrens!" },
                }
                ns.Ding.FilterDuplicateNormalChatRows(renderedWithCard)
                T.assertEqual(#renderedWithCard, 2, "removed duplicate echo while keeping Ding card and other player's line")
                T.assertEqual(renderedWithCard[1].dingId, "ding:longbottompipeweed:18:28333335", "kept Ding card")
                T.assertEqual(renderedWithCard[2].senderKey, "Alice-OtherRealm", "kept unrelated player's ding")

                local renderedWithoutCard = {
                    { timestamp = 1700000100, senderKey = "Longbottom Pipeweed-Camelot", rawText = "Ding! Level 18 in The Barrens!" },
                }
                ns.Ding.FilterDuplicateNormalChatRows(renderedWithoutCard)
                T.assertEqual(#renderedWithoutCard, 1, "kept echo when its Ding card did not survive search/render limit")
            end,
        },
    })
end
