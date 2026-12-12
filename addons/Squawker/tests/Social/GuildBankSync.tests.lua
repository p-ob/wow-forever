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

local function setupGuildRosterMock(members, localRankIndex)
    Mock.Stub("IsInGuild", function() return true end)
    Mock.Stub("GetGuildInfo", function() return "Knights of Camelot", "Member", localRankIndex or 2 end)
    _G.GetNumGuildMembers = function() return #members end
    _G.GetGuildRosterInfo = function(idx)
        local m = members[idx]
        if not m then
            return nil
        end
        return m.name, m.rankName or "Member", m.rankIndex or 2, 60, "Warrior", "Stormwind", "", "", true, 0, "WARRIOR"
    end
end

local function makeSampleSnapshot(guildKey, updatedAt, money, tab1Count, tab2CanView, selfGuid, selfRank)
    local snap = {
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
        charPermissions = {},
    }
    if selfGuid then
        snap.charPermissions[selfGuid] = {
            rankIndex = selfRank or 2,
            tabs = {
                [1] = true,
                [2] = tab2CanView and true or false,
            },
        }
    end
    return snap
end

return function(T)
    T.suite("Social/GuildBankSync", {
        {
            name = "Per-character/rank permissions isolate alts, staleness rejects future skew, and ComputeNeededParts filters tabs",
            fn = function()
                Mock.Reset()
                setupCommMock()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                local Sync = ns.GuildBankSync
                Sync.ResetState()

                local selfGuid = ns.Util.GetSelfGUID()
                setupGuildRosterMock({ { name = "Aria-Camelot", rankIndex = 2 } }, 2)

                local now = Mock.GetState().now
                -- Officer alt visited vault earlier (different GUID) -> lower-rank current char must NOT inherit canView=true
                local officerSnap = makeSampleSnapshot("Knights of Camelot@Camelot", now - 600, 100000, 5, true, "Player-1001-OFFICER", 1)
                _G.GetGuildBankTabInfo = nil
                T.assertFalse(Sync.CanLocalPlayerViewTab(1, officerSnap), "does not inherit tab 1 permission from another character")
                T.assertFalse(Sync.CanLocalPlayerViewTab(2, officerSnap), "does not inherit restricted tab 2 permission from officer alt")

                -- Current character's own verified permissions at matching rank ARE respected
                local localSnap = makeSampleSnapshot("Knights of Camelot@Camelot", now - 600, 100000, 5, false, selfGuid, 2)
                Sync.EnsureHashes(localSnap)
                T.assertTrue(Sync.CanLocalPlayerViewTab(1, localSnap), "uses current character's verified tab 1 permission")
                T.assertFalse(Sync.CanLocalPlayerViewTab(2, localSnap), "uses current character's verified tab 2=false")

                -- Rank change invalidates cached per-character permission (fail closed)
                setupGuildRosterMock({ { name = "Aria-Camelot", rankIndex = 4 } }, 4)
                T.assertFalse(Sync.CanLocalPlayerViewTab(1, localSnap), "fails closed when character rank changed")
                setupGuildRosterMock({ { name = "Aria-Camelot", rankIndex = 2 } }, 2)

                -- Staleness checks
                T.assertFalse(Sync.IsRemoteNewer(localSnap, now - 600), "equal timestamp is not newer")
                T.assertFalse(Sync.IsRemoteNewer(localSnap, now - 700), "older timestamp is not newer")
                T.assertFalse(Sync.IsRemoteNewer(localSnap, now + 9999), "far-future timestamp rejected")
                T.assertTrue(Sync.IsRemoteNewer(localSnap, now - 60), "newer timestamp accepted")

                -- ComputeNeededParts selects only changed viewable tabs
                local remoteSnap = makeSampleSnapshot("Knights of Camelot@Camelot", now - 60, 100000, 20, true, "Player-1001-OFFICER", 1)
                local meta = Sync.DecodeMeta(Sync.EncodeMeta(remoteSnap))
                local needed = Sync.ComputeNeededParts(localSnap, meta)
                T.assertNotNil(needed, "needed parts returned")
                T.assertFalse(needed.needMoney, "unchanged money & log not requested")
                T.assertEqual(#needed.tabs, 1, "only 1 tab requested")
                T.assertEqual(needed.tabs[1], 1, "tab 1 requested while restricted tab 2 skipped")

                -- Sender refuses to encode non-viewable tab
                T.assertNil(Sync.EncodeTabTransfer(localSnap, 2), "sender refuses to encode tab with canView=false")
            end,
        },
        {
            name = "Chunked sync authenticates guildmates, commits updatedAt only when complete, and rejects outsiders",
            fn = function()
                Mock.Reset()
                local api = setupCommMock()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                ns.Comm.ResetState()
                ns.Comm.Init()
                local Sync = ns.GuildBankSync
                Sync.ResetState()

                local selfGuid = ns.Util.GetSelfGUID()
                setupGuildRosterMock({
                    { name = "Aria-Camelot", rankIndex = 2 },
                    { name = "Borin-Camelot", rankIndex = 1 },
                }, 2)

                local guildKey = "Knights of Camelot@Camelot"
                local now = Mock.GetState().now

                local localSnap = makeSampleSnapshot(guildKey, now - 300, 100000, 5, false, selfGuid, 2)
                Sync.EnsureHashes(localSnap)
                ns.Store.SaveGuildBankSnapshot(guildKey, localSnap)

                local listenerCount = 0
                Sync.RegisterListener(function()
                    listenerCount = listenerCount + 1
                end)

                local borinSnap = makeSampleSnapshot(guildKey, now - 10, 250000, 42, true, "Player-1001-BORIN", 1)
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
                T.assertEqual(#api.sent, 0, "GBR request is jittered via C_Timer.After")
                Mock.FlushTimers()
                T.assertEqual(#api.sent, 1, "GBR request sent after jitter")
                T.assertTrue(api.sent[1].message:find("~M,1$", 1) ~= nil, "GBR requests M and tab 1 only")

                -- Unsolicited GBT from an outsider (not in guild roster) is rejected
                local spoofMoney = ns.Comm.EncodeFrames("GBT", Sync.EncodeMoneyTransfer(borinSnap), "sp1")
                for i = 1, #spoofMoney do
                    ns.Comm.OnAddonMessage(ns.Comm.PREFIX, spoofMoney[i], "WHISPER", "RandomOutsider-Camelot")
                end
                T.assertEqual(ns.Store.GetGuildBankSnapshot(guildKey).money, 100000, "outsider GBT rejected")

                -- Deliver Borin's M transfer first -> updatedAt must NOT advance yet while tab 1 is still pending
                local moneyFrames = ns.Comm.EncodeFrames("GBT", Sync.EncodeMoneyTransfer(borinSnap), "m1")
                for i = 1, #moneyFrames do
                    ns.Comm.OnAddonMessage(ns.Comm.PREFIX, moneyFrames[i], "WHISPER", "Borin-Camelot")
                end
                local partial = ns.Store.GetGuildBankSnapshot(guildKey)
                T.assertEqual(partial.money, 250000, "gold balance updated on M transfer")
                T.assertEqual(partial.updatedAt, now - 300, "updatedAt held at previous value until pending tab 1 arrives")

                -- Deliver Borin's chunked tab 1 transfer -> now updatedAt commits!
                local tab1Frames = ns.Comm.EncodeFrames("GBT", Sync.EncodeTabTransfer(borinSnap, 1), "t1")
                T.assertTrue(#tab1Frames >= 2, "tab 1 transfer spans multiple 255-byte chunks")
                for i = 1, #tab1Frames do
                    ns.Comm.OnAddonMessage(ns.Comm.PREFIX, tab1Frames[i], "WHISPER", "Borin-Camelot")
                end

                -- Unsolicited tab 2 from Borin is also ignored (not requested & not viewable)
                local tab2Frames = ns.Comm.EncodeFrames("GBT", Sync.EncodeTabTransfer(borinSnap, 2), "t2")
                for i = 1, #tab2Frames do
                    ns.Comm.OnAddonMessage(ns.Comm.PREFIX, tab2Frames[i], "WHISPER", "Borin-Camelot")
                end

                local updated = ns.Store.GetGuildBankSnapshot(guildKey)
                T.assertEqual(updated.updatedAt, now - 10, "updatedAt committed once all requested parts arrived")
                T.assertEqual(updated.syncedBy, "Borin", "syncedBy attributed to Borin")
                T.assertEqual(#updated.tabs[1].items, 8, "all 8 items in tab 1 synced across chunks")
                T.assertEqual(updated.tabs[1].items[1].count, 42, "updated stack count applied")
                T.assertFalse(updated.tabs[2].canView, "tab 2 remains non-viewable")
                T.assertEqual(#updated.tabs[2].items, 0, "unsolicited restricted tab 2 rejected")
                T.assertTrue(listenerCount >= 2, "sync listeners notified")
            end,
        },
        {
            name = "Broadcaster enforces requester guild membership/rank permissions and coverage-aware polite suppression",
            fn = function()
                Mock.Reset()
                local api = setupCommMock()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()
                ns.Comm.ResetState()
                ns.Comm.Init()
                local Sync = ns.GuildBankSync
                Sync.ResetState()

                local selfGuid = ns.Util.GetSelfGUID()
                -- Local player is Officer (rank 1) with access to both tabs; Elara is Member (rank 2, tab 1 only)
                setupGuildRosterMock({
                    { name = "Aria-Camelot", rankIndex = 1 },
                    { name = "Elara-Camelot", rankIndex = 2 },
                    { name = "Toren-Camelot", rankIndex = 2 },
                }, 1)
                _G.GuildControlSetRank = function(r) _G._testSelectedRank = r end
                _G.GetGuildBankTabPermissions = function(tabIdx)
                    -- Rank 3 (1-based for rankIndex 2) can only view tab 1, not tab 2
                    if _G._testSelectedRank == 3 then
                        return tabIdx == 1
                    end
                    return true
                end

                local guildKey = "Knights of Camelot@Camelot"
                local now = Mock.GetState().now
                local officerSnap = makeSampleSnapshot(guildKey, now - 20, 123456, 7, true, selfGuid, 1)
                Sync.EnsureHashes(officerSnap)
                ns.Store.SaveGuildBankSnapshot(guildKey, officerSnap)

                -- Coverage-aware suppression: a non-officer's GBM lacking tab 2 does NOT suppress an officer's reply
                local probeWire = ns.Comm.EncodeFrames("GBQ", guildKey .. "~" .. tostring(now - 500))[1]
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, probeWire, "GUILD", "Elara-Camelot")
                local nonOfficerSnap = makeSampleSnapshot(guildKey, now - 20, 123456, 7, false, "Player-1001-TOREN", 2)
                local partialMetaWire = ns.Comm.EncodeFrames("GBM", Sync.EncodeMeta(nonOfficerSnap))[1]
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, partialMetaWire, "GUILD", "Toren-Camelot")
                Mock.FlushTimers()
                T.assertEqual(#api.sent, 1, "officer GBM reply not suppressed by peer lacking tab 2")

                -- Outsider GBR is rejected completely
                local beforeOutsider = #api.sent
                local outsiderReq = ns.Comm.EncodeFrames("GBR", guildKey .. "~" .. tostring(now - 20) .. "~M,1,2")[1]
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, outsiderReq, "WHISPER", "Stranger-Camelot")
                Mock.FlushTimers()
                T.assertEqual(#api.sent, beforeOutsider, "outsider GBR ignored")

                -- Guildmate Elara (rank 2) requests M, 1, 2 -> receives M and tab 1 ONLY (tab 2 blocked by sender rank check!)
                local beforeElara = #api.sent
                local elaraReq = ns.Comm.EncodeFrames("GBR", guildKey .. "~" .. tostring(now - 20) .. "~M,1,2")[1]
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, elaraReq, "WHISPER", "Elara-Camelot")
                Mock.FlushTimers()
                T.assertTrue(#api.sent > beforeElara, "Elara served permitted parts")
                for i = beforeElara + 1, #api.sent do
                    T.assertFalse(api.sent[i].message:find("Arcanite Bar", 1, true) ~= nil, "restricted tab 2 items never transmitted to lower-rank guildmate")
                    T.assertFalse(api.sent[i].message:find("~2~Officer Vault~", 1, true) ~= nil, "restricted tab 2 transfer never transmitted to lower-rank guildmate")
                end

                -- Repeat GBR within cooldown ignored
                local afterElara = #api.sent
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, elaraReq, "WHISPER", "Elara-Camelot")
                Mock.FlushTimers()
                T.assertEqual(#api.sent, afterElara, "repeat GBR within cooldown ignored")

                _G.GuildControlSetRank = nil
                _G.GetGuildBankTabPermissions = nil
                _G._testSelectedRank = nil
            end,
        },
        {
            name = "Transient GBR lockdown retries cleanly and GuildView bank tab activation triggers catch-up probe",
            fn = function()
                Mock.Reset()
                local api = setupCommMock()
                local ns = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                ns.Comm.ResetState()
                ns.Comm.Init()
                ns.GuildBankSync.ResetState()

                local selfGuid = ns.Util.GetSelfGUID()
                setupGuildRosterMock({
                    { name = "Aria-Camelot", rankIndex = 2 },
                    { name = "Borin-Camelot", rankIndex = 1 },
                }, 2)

                local guildKey = "Knights of Camelot@Camelot"
                local now = Mock.GetState().now
                local localSnap = makeSampleSnapshot(guildKey, now - 300, 100000, 5, false, selfGuid, 2)
                ns.GuildBankSync.EnsureHashes(localSnap)
                ns.Store.SaveGuildBankSnapshot(guildKey, localSnap)

                -- Trigger GBR while in combat lockdown -> retains pendingRequest and retries once lockdown clears
                api.setLockdown(true)
                local borinSnap = makeSampleSnapshot(guildKey, now - 10, 200000, 9, false, "Player-1001-BORIN", 1)
                local metaWire = ns.Comm.EncodeFrames("GBM", ns.GuildBankSync.EncodeMeta(borinSnap))[1]
                ns.Comm.OnAddonMessage(ns.Comm.PREFIX, metaWire, "GUILD", "Borin-Camelot")
                -- First timer attempt hits lockdown and schedules retry
                local timers = Mock.GetState().timers
                if timers and #timers > 0 then
                    local first = table.remove(timers, 1)
                    first.fn()
                end
                T.assertEqual(#api.sent, 0, "GBR blocked during lockdown")
                api.setLockdown(false)
                Mock.FlushTimers()
                T.assertEqual(#api.sent, 1, "GBR retried and sent once lockdown cleared")

                -- Opening Guild Bank tab via GuildView.SetGuildTab("bank") dispatches OnActivate -> sends GBQ probe
                local beforeProbe = #api.sent
                ns.UI.GuildView.SetGuildTab("bank")
                T.assertEqual(#api.sent, beforeProbe + 1, "GuildView.SetGuildTab('bank') triggers GBQ catch-up probe")
                T.assertTrue(api.sent[#api.sent].message:find("S1|GBQ|", 1, true) ~= nil, "sent packet is GBQ")
            end,
        },
    })
end
