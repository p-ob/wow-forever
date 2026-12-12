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

local function makeSampleSnapshot(guildKey, updatedAt, money, tab1Count, tab2CanView)
    return {
        guildKey = guildKey,
        guildName = "Knights of Camelot",
        updatedAt = updatedAt,
        money = money,
        tabs = {
            {
                index = 1,
                name = "Consumables",
                icon = 134830,
                canView = true,
                items = {
                    {
                        slot = 1,
                        itemID = 13444,
                        link = "|cffffffff|Hitem:13444::::::::60:::::::|h[Major Mana Potion]|h|r",
                        name = "Major Mana Potion",
                        quality = 1,
                        icon = 134856,
                        count = tab1Count or 5,
                    },
                },
            },
            {
                index = 2,
                name = "Officer Vault",
                icon = 134400,
                canView = tab2CanView and true or false,
                items = tab2CanView and {
                    {
                        slot = 1,
                        itemID = 12360,
                        link = "|cff1eff00|Hitem:12360::::::::60:::::::|h[Arcanite Bar]|h|r",
                        name = "Arcanite Bar",
                        quality = 2,
                        icon = 134459,
                        count = 10,
                    },
                } or {},
            },
        },
        itemLogs = {
            [1] = {
                {
                    kind = "deposit",
                    playerName = "Borin",
                    itemLink = "|cffffffff|Hitem:13444::::::::60:::::::|h[Major Mana Potion]|h|r",
                    count = 5,
                    ageText = "2m ago",
                },
            },
            [2] = tab2CanView and {
                {
                    kind = "deposit",
                    playerName = "Officer",
                    itemLink = "|cff1eff00|Hitem:12360::::::::60:::::::|h[Arcanite Bar]|h|r",
                    count = 10,
                    ageText = "1h ago",
                },
            } or nil,
        },
        moneyLog = {
            {
                kind = "deposit",
                playerName = "Borin",
                amount = 50000,
                ageText = "3m ago",
            },
        },
    }
end

return function(T)
    T.suite("Social/GuildBankSync", {
        {
            name = "Staleness comparison, revision hashing, and permission filtering select only changed viewable tabs",
            fn = function()
                Mock.Reset()
                setupCommMock()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                local Sync = ns.GuildBankSync
                Sync.ResetState()

                local now = Mock.GetState().now
                local localSnap = makeSampleSnapshot("Knights of Camelot@Camelot", now - 600, 100000, 5, false)
                Sync.EnsureHashes(localSnap)

                -- Older or equal timestamp rejected
                T.assertFalse(Sync.IsRemoteNewer(localSnap, now - 600), "equal timestamp is not newer")
                T.assertFalse(Sync.IsRemoteNewer(localSnap, now - 700), "older timestamp is not newer")
                -- Far-future clock skew (> 5 min) rejected
                T.assertFalse(Sync.IsRemoteNewer(localSnap, now + 9999), "far-future timestamp rejected")
                -- Valid newer timestamp accepted
                T.assertTrue(Sync.IsRemoteNewer(localSnap, now - 60), "newer timestamp accepted")

                -- Remote snapshot where tab 1 changed, tab 2 (officer) also has a hash, money unchanged
                local remoteSnap = makeSampleSnapshot("Knights of Camelot@Camelot", now - 60, 100000, 20, true)
                local meta = Sync.DecodeMeta(Sync.EncodeMeta(remoteSnap))
                T.assertNotNil(meta, "meta notice round-trips cleanly")

                -- Receiver can view tab 1, CANNOT view tab 2
                local needed = Sync.ComputeNeededParts(localSnap, meta, function(tabIdx)
                    return tabIdx == 1
                end)
                T.assertNotNil(needed, "needed parts returned")
                T.assertFalse(needed.needMoney, "unchanged money & log not requested")
                T.assertEqual(#needed.tabs, 1, "only 1 tab requested")
                T.assertEqual(needed.tabs[1], 1, "tab 1 requested while restricted tab 2 skipped")

                -- Fail-closed check when no live API and no prior local snapshot
                _G.GetGuildBankTabInfo = nil
                T.assertFalse(Sync.CanLocalPlayerViewTab(1, nil), "fails closed without live info or prior snapshot")
                T.assertTrue(Sync.CanLocalPlayerViewTab(1, localSnap), "uses prior local snapshot canView=true")
                T.assertFalse(Sync.CanLocalPlayerViewTab(2, localSnap), "uses prior local snapshot canView=false")

                -- Sender refuses to encode non-viewable tab
                T.assertNil(Sync.EncodeTabTransfer(localSnap, 2), "sender refuses to encode tab with canView=false")
            end,
        },
        {
            name = "End-to-end chunked sync negotiation transfers only changed permitted tabs and sets syncedBy",
            fn = function()
                Mock.Reset()
                local api = setupCommMock()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                ns.Comm.ResetState()
                ns.Comm.Init()
                local Sync = ns.GuildBankSync
                Sync.ResetState()

                Mock.Stub("IsInGuild", function() return true end)
                Mock.Stub("GetGuildInfo", function() return "Knights of Camelot" end)

                local guildKey = "Knights of Camelot@Camelot"
                local now = Mock.GetState().now

                -- Local player has older snapshot; can view tab 1, cannot view tab 2
                local localSnap = makeSampleSnapshot(guildKey, now - 300, 100000, 5, false)
                Sync.EnsureHashes(localSnap)
                ns.Store.SaveGuildBankSnapshot(guildKey, localSnap)

                local listenerCount = 0
                Sync.RegisterListener(function()
                    listenerCount = listenerCount + 1
                end)

                -- Broadcaster (Borin) has a newer snapshot with changed gold, updated tab 1, and restricted tab 2
                local borinSnap = makeSampleSnapshot(guildKey, now - 10, 250000, 42, true)
                -- Add enough items to tab 1 to force multi-part chunking over Comm (> 255 bytes)
                for s = 2, 8 do
                    table.insert(borinSnap.tabs[1].items, {
                        slot = s,
                        itemID = 13440 + s,
                        link = "|cffffffff|Hitem:" .. (13440 + s) .. "::::::::60:::::::|h[Elixir of Testing #" .. s .. "]|h|r",
                        name = "Elixir of Testing #" .. s,
                        quality = 1,
                        icon = 134856,
                        count = s,
                    })
                end

                local metaWire = ns.Comm.EncodeFrames("GBM", Sync.EncodeMeta(borinSnap))[1]
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, metaWire, "GUILD", "Borin-Camelot")

                -- Request is jittered (not sent immediately)
                T.assertEqual(#api.sent, 0, "GBR request is jittered via C_Timer.After")
                Mock.FlushTimers()
                T.assertEqual(#api.sent, 1, "GBR request sent after jitter")
                T.assertEqual(api.sent[1].chatType, "WHISPER", "GBR sent over WHISPER to broadcaster")
                T.assertEqual(api.sent[1].target, "Borin-Camelot", "GBR targeted at Borin")
                T.assertTrue(api.sent[1].message:find("~M,1$", 1) ~= nil, "GBR requests M and tab 1 only (not restricted tab 2)")

                -- Now simulate receiving Borin's chunked GBT transfers (money + tab 1 + an unauthorized tab 2 attempt)
                local moneyFrames = ns.Comm.EncodeFrames("GBT", Sync.EncodeMoneyTransfer(borinSnap), "m1")
                for i = 1, #moneyFrames do
                    ns.Comm.OnAddonMessage(ns.Comm.PREFIX, moneyFrames[i], "WHISPER", "Borin-Camelot")
                end

                local tab1Frames = ns.Comm.EncodeFrames("GBT", Sync.EncodeTabTransfer(borinSnap, 1), "t1")
                T.assertTrue(#tab1Frames >= 2, "tab 1 transfer spans multiple 255-byte chunks")
                for i = 1, #tab1Frames do
                    ns.Comm.OnAddonMessage(ns.Comm.PREFIX, tab1Frames[i], "WHISPER", "Borin-Camelot")
                end

                -- Defense-in-depth: even if a peer sends tab 2 unsolicited, receiver drops it because canView=false
                local tab2Frames = ns.Comm.EncodeFrames("GBT", Sync.EncodeTabTransfer(borinSnap, 2), "t2")
                for i = 1, #tab2Frames do
                    ns.Comm.OnAddonMessage(ns.Comm.PREFIX, tab2Frames[i], "WHISPER", "Borin-Camelot")
                end

                local updated = ns.Store.GetGuildBankSnapshot(guildKey)
                T.assertNotNil(updated, "updated snapshot saved")
                T.assertEqual(updated.money, 250000, "gold balance synced")
                T.assertEqual(updated.syncedBy, "Borin", "syncedBy attributed to Borin")
                T.assertEqual(#updated.tabs[1].items, 8, "all 8 items in tab 1 synced across chunks")
                T.assertEqual(updated.tabs[1].items[1].count, 42, "updated stack count applied")
                T.assertFalse(updated.tabs[2].canView, "tab 2 remains non-viewable")
                T.assertEqual(#updated.tabs[2].items, 0, "unsolicited restricted tab 2 items rejected")
                T.assertTrue(listenerCount >= 2, "sync listeners notified")
            end,
        },
        {
            name = "Broadcaster serves GBR with cooldown and GBQ catch-up probe suppresses duplicate replies",
            fn = function()
                Mock.Reset()
                local api = setupCommMock()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                ns.Comm.ResetState()
                ns.Comm.Init()
                local Sync = ns.GuildBankSync
                Sync.ResetState()

                Mock.Stub("IsInGuild", function() return true end)
                Mock.Stub("GetGuildInfo", function() return "Knights of Camelot" end)

                local guildKey = "Knights of Camelot@Camelot"
                local now = Mock.GetState().now
                local snap = makeSampleSnapshot(guildKey, now - 20, 123456, 7, false)
                Sync.EnsureHashes(snap)
                ns.Store.SaveGuildBankSnapshot(guildKey, snap)

                -- Incoming GBQ from a peer with an older snapshot schedules a jittered GBM reply
                local probeWire = ns.Comm.EncodeFrames("GBQ", "Knights of Camelot@Camelot~" .. tostring(now - 500))[1]
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, probeWire, "GUILD", "Elara-Camelot")
                T.assertEqual(#api.sent, 0, "GBM reply is jittered")

                -- Another peer broadcasts an equally fresh GBM first -> suppresses our pending reply
                local peerMetaWire = ns.Comm.EncodeFrames("GBM", Sync.EncodeMeta(snap))[1]
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, peerMetaWire, "GUILD", "Toren-Camelot")
                Mock.FlushTimers()
                T.assertEqual(#api.sent, 0, "pending GBM reply suppressed after peer announced")

                -- Incoming GBR from Elara requesting M and tab 1 -> served over WHISPER
                local reqWire = ns.Comm.EncodeFrames("GBR", "Knights of Camelot@Camelot~" .. tostring(now - 20) .. "~M,1")[1]
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, reqWire, "WHISPER", "Elara-Camelot")
                Mock.FlushTimers()
                local afterFirst = #api.sent
                T.assertTrue(afterFirst >= 2, "M and tab 1 transfers sent to requester")

                -- Immediate repeat GBR from same requester is suppressed by responder cooldown
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, reqWire, "WHISPER", "Elara-Camelot")
                Mock.FlushTimers()
                T.assertEqual(#api.sent, afterFirst, "repeat GBR within cooldown ignored")
            end,
        },
    })
end
