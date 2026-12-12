---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

local function setupChatInfoMock()
    local sent = {}
    local bnetSent = {}
    local registered = {}
    local lockdown = false
    local outgoingRestricted = false

    _G.C_ChatInfo = {
        RegisterAddonMessagePrefix = function(prefix)
            registered[prefix] = true
            return 0
        end,
        IsAddonMessagePrefixRegistered = function(prefix)
            return registered[prefix] == true
        end,
        SendAddonMessage = function(prefix, message, chatType, target)
            table.insert(sent, {
                prefix = prefix,
                message = message,
                chatType = chatType,
                target = target,
            })
            return 0
        end,
        InChatMessagingLockdown = function()
            return lockdown
        end,
        AreOutgoingAddonChatMessagesRestricted = function()
            return outgoingRestricted
        end,
    }

    _G.C_BattleNet = {
        SendGameData = function(gameAccountID, prefix, data)
            table.insert(bnetSent, {
                gameAccountID = gameAccountID,
                prefix = prefix,
                data = data,
            })
            return 0
        end,
    }

    return {
        sent = sent,
        bnetSent = bnetSent,
        registered = registered,
        setLockdown = function(v) lockdown = v end,
        setOutgoingRestricted = function(v) outgoingRestricted = v end,
    }
end

return function(T)
    T.suite("Core/Comm", {
        {
            name = "Init registers prefix and single/multi-part framing respects 255-byte limit and reassembles out-of-order chunks",
            fn = function()
                Mock.Reset()
                local api = setupChatInfoMock()
                local ns = Mock.LoadSquawkerCore()
                local Comm = ns.Comm
                Comm.ResetState()

                T.assertTrue(Comm.Init(), "Init registers prefix")
                T.assertTrue(api.registered[Comm.PREFIX], "SQWK prefix registered")

                -- Single frame encode/decode
                local sFrames = Comm.EncodeFrames("PING", "hello|world")
                T.assertEqual(#sFrames, 1, "short payload fits in single frame")
                T.assertTrue(#sFrames[1] <= Comm.MAX_WIRE_BYTES, "single frame fits 255 bytes")
                local sDec = Comm.DecodeFrame(sFrames[1])
                T.assertNotNil(sDec, "single frame decoded")
                T.assertEqual(sDec.kind, "S", "kind is S")
                T.assertEqual(sDec.version, Comm.PROTOCOL_VERSION, "protocol version matches")
                T.assertEqual(sDec.msgType, "PING", "msgType matches")
                T.assertEqual(sDec.payload, "hello|world", "payload with pipe preserved")

                -- Multi-part chunking & out-of-order reassembly
                local bigPayload = string.rep("abcdefghij", 65) -- 650 bytes -> 3 chunks
                local mFrames = Comm.EncodeFrames("SYNC", bigPayload, "42")
                T.assertTrue(#mFrames >= 3, "650-byte payload splits into >= 3 chunks")
                for i = 1, #mFrames do
                    T.assertTrue(#mFrames[i] <= Comm.MAX_WIRE_BYTES, "chunk " .. i .. " <= 255 bytes")
                end

                local received = {}
                Comm.RegisterHandler("SYNC", function(payload, sender, channel, version)
                    table.insert(received, {
                        payload = payload,
                        senderKey = sender.key,
                        channel = channel,
                        version = version,
                    })
                end)

                -- Deliver chunks out of order (3, 1, duplicate 1, 2)
                Comm.OnAddonMessage(Comm.PREFIX, mFrames[3], "GUILD", "Borin-Camelot")
                T.assertEqual(#received, 0, "not dispatched after chunk 3 alone")
                Comm.OnAddonMessage(Comm.PREFIX, mFrames[1], "GUILD", "Borin-Camelot")
                Comm.OnAddonMessage(Comm.PREFIX, mFrames[1], "GUILD", "Borin-Camelot")
                T.assertEqual(#received, 0, "duplicate chunk 1 does not complete transfer")
                Comm.OnAddonMessage(Comm.PREFIX, mFrames[2], "GUILD", "Borin-Camelot")
                T.assertEqual(#received, 1, "dispatched once all chunks arrive")
                T.assertEqual(received[1].payload, bigPayload, "reassembled payload matches exactly")
                T.assertEqual(received[1].channel, "GUILD", "channel propagated")
                T.assertEqual(received[1].senderKey, "Borin-Camelot", "sender normalized")

                -- Malformed frames ignored cleanly
                T.assertNil(Comm.DecodeFrame("garbage"), "malformed frame returns nil")
                T.assertNil(Comm.DecodeFrame("M1|id|5|3|TYP|x"), "idx > total rejected")
                local tooBig = string.rep("x", Comm.MAX_CHUNKS * Comm.MAX_WIRE_BYTES)
                local nilFrames, err = Comm.EncodeFrames("SYNC", tooBig)
                T.assertNil(nilFrames, "oversized payload rejected")
                T.assertEqual(err, "too_large", "oversized error returned")
            end,
        },
        {
            name = "Lockdown gating drops non-essential sends, queues deferred sends, and flushes on FlushDeferred",
            fn = function()
                Mock.Reset()
                local api = setupChatInfoMock()
                local ns = Mock.LoadSquawkerCore()
                local Comm = ns.Comm
                Comm.ResetState()
                Comm.Init()

                api.setLockdown(true)
                local okDrop, reasonDrop = Comm.Send("TYP", "1", "PARTY")
                T.assertFalse(okDrop, "typing packet dropped during lockdown")
                T.assertEqual(reasonDrop, "lockdown", "reason is lockdown")
                T.assertEqual(#api.sent, 0, "no packet sent during lockdown")

                local okDef, reasonDef = Comm.Send("SYNC", "meta", "GUILD", nil, { defer = true })
                T.assertFalse(okDef, "deferred packet not sent immediately")
                T.assertEqual(reasonDef, "deferred", "reason is deferred")

                api.setLockdown(false)
                api.setOutgoingRestricted(true)
                Comm.FlushDeferred()
                T.assertEqual(#api.sent, 0, "still blocked while outgoing addon chat restricted")

                api.setOutgoingRestricted(false)
                Comm.FlushDeferred()
                T.assertEqual(#api.sent, 1, "deferred packet flushed after lockdown ends")
                T.assertEqual(api.sent[1].chatType, "GUILD", "flushed packet sent to GUILD")
            end,
        },
        {
            name = "Throttling enforces per-key minInterval and token bucket rate limits bursts",
            fn = function()
                Mock.Reset()
                local api = setupChatInfoMock()
                local ns = Mock.LoadSquawkerCore()
                local Comm = ns.Comm
                Comm.ResetState()
                Comm.Init()

                local ok1 = Comm.Send("PING", "a", "GUILD", nil, { throttleKey = "k1", minInterval = 5 })
                local ok2, r2 = Comm.Send("PING", "b", "GUILD", nil, { throttleKey = "k1", minInterval = 5 })
                T.assertTrue(ok1, "first throttled send succeeds")
                T.assertFalse(ok2, "second send within minInterval blocked")
                T.assertEqual(r2, "throttled", "reason is throttled")

                Mock.SetState({ now = Mock.GetState().now + 6 })
                local ok3 = Comm.Send("PING", "c", "GUILD", nil, { throttleKey = "k1", minInterval = 5 })
                T.assertTrue(ok3, "send succeeds after minInterval elapses")

                -- Exhaust token bucket
                local limited = false
                for i = 1, 20 do
                    local ok, reason = Comm.Send("PING", tostring(i), "GUILD")
                    if not ok and reason == "rate_limited" then
                        limited = true
                        break
                    end
                end
                T.assertTrue(limited, "token bucket rate limits excessive burst")
            end,
        },
        {
            name = "Self-messages and secret values are ignored, BNet game data routes cleanly, and peer presence tracks peers",
            fn = function()
                Mock.Reset()
                local api = setupChatInfoMock()
                local ns = Mock.LoadSquawkerActions()
                local Comm = ns.Comm
                Comm.ResetState()
                Comm.Init()

                local got = {}
                Comm.RegisterHandler("ECHO", function(payload, sender, channel)
                    table.insert(got, { payload = payload, sender = sender, channel = channel })
                end)

                -- Self-message ignored
                Comm.OnAddonMessage(Comm.PREFIX, "S1|ECHO|hi", "PARTY", "Aria Thornfield-Camelot")
                T.assertEqual(#got, 0, "self addon message ignored")

                -- Secret value ignored safely
                Comm.OnAddonMessage(Comm.PREFIX, Mock.SECRET, "PARTY", "Borin-Camelot")
                Comm.OnBNetAddonMessage(Comm.PREFIX, Mock.SECRET, "WHISPER", 555)
                T.assertEqual(#got, 0, "secret addon messages dropped")

                -- Passive peer discovery on normal message
                T.assertFalse(Comm.IsPeerKnown("Borin-Camelot"), "Borin unknown initially")
                Comm.OnAddonMessage(Comm.PREFIX, "S1|ECHO|hi", "PARTY", "Borin-Camelot")
                T.assertEqual(#got, 1, "remote message delivered")
                T.assertTrue(Comm.IsPeerKnown("Borin-Camelot"), "Borin discovered passively")
                T.assertTrue(Comm.IsPeerKnown("Borin"), "short name lookup resolves peer")

                -- HELLO over WHISPER replies with throttled ACK
                Comm.OnAddonMessage(Comm.PREFIX, "S1|HELLO|1.2.0", "WHISPER", "Elara-Camelot")
                local peer = Comm.GetPeerInfo("Elara-Camelot")
                T.assertNotNil(peer, "Elara recorded from HELLO")
                T.assertEqual(peer.addonVersion, "1.2.0", "addonVersion stored")
                T.assertEqual(#api.sent, 1, "ACK sent in reply to WHISPER HELLO")
                T.assertEqual(api.sent[1].chatType, "WHISPER", "ACK sent over WHISPER")
                T.assertEqual(api.sent[1].target, "Elara-Camelot", "ACK targeted at Elara")

                -- Battle.net send & receive
                local okBN = Comm.Send("ECHO", "hello-bn", "BNET", 9001)
                T.assertTrue(okBN, "BNET send succeeds")
                T.assertEqual(#api.bnetSent, 1, "C_BattleNet.SendGameData invoked")
                T.assertEqual(api.bnetSent[1].gameAccountID, 9001, "gameAccountID passed")

                Comm.OnBNetAddonMessage(Comm.PREFIX, "S1|HELLO|1.2.0", "WHISPER", 9001)
                T.assertEqual(#api.bnetSent, 2, "BNET HELLO triggers BNET ACK")
                T.assertTrue(Comm.IsPeerKnown("bnet:ga:9001"), "BNet peer recorded")
            end,
        },
    })
end
