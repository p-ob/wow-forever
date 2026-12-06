---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/Party/Voice", {
        {
            name = "Gates availability on C_VoiceChat.IsEnabled and CanPlayerUseVoiceChat",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperActions()

                T.assertFalse(ns.Actions.IsVoiceAvailable(), "unavailable without C_VoiceChat")
                T.assertFalse(ns.Actions.IsInPartyVoice(), "not in party voice when unavailable")
                T.assertFalse(ns.Actions.JoinPartyVoice(), "cannot join when unavailable")

                local enabled = true
                local canUse = false
                _G.C_VoiceChat = {
                    IsEnabled = function() return enabled end,
                    CanPlayerUseVoiceChat = function() return canUse end,
                }

                T.assertFalse(ns.Actions.IsVoiceAvailable(), "blocked when CanPlayerUseVoiceChat is false")
                canUse = true
                T.assertTrue(ns.Actions.IsVoiceAvailable(), "available when enabled and allowed")
                enabled = false
                T.assertFalse(ns.Actions.IsVoiceAvailable(), "blocked when disabled")
            end,
        },
        {
            name = "Joins, activates, leaves, mutes, and deafens home vs instance party voice channels",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperActions()

                _G.Enum = {
                    ChatChannelType = {
                        Private_Party = 2,
                        Public_Party = 3,
                    },
                }

                local log = {}
                local channels = {}
                local activeChannelID = nil
                local muted = false
                local deafened = false
                local pendingType = nil

                _G.C_VoiceChat = {
                    IsEnabled = function() return true end,
                    CanPlayerUseVoiceChat = function() return true end,
                    GetChannelForChannelType = function(chType) return channels[chType] end,
                    GetActiveChannelID = function() return activeChannelID end,
                    GetChannel = function(id)
                        for _, ch in pairs(channels) do
                            if ch.channelID == id then
                                return ch
                            end
                        end
                        return nil
                    end,
                    IsChannelJoinPending = function(chType) return pendingType == chType end,
                    RequestJoinChannelByChannelType = function(chType, autoActivate)
                        table.insert(log, "join:" .. tostring(chType) .. ":" .. tostring(autoActivate))
                        pendingType = chType
                    end,
                    ActivateChannel = function(id)
                        table.insert(log, "activate:" .. tostring(id))
                        activeChannelID = id
                        for _, ch in pairs(channels) do
                            if ch.channelID == id then
                                ch.isActive = true
                            end
                        end
                    end,
                    DeactivateChannel = function(id)
                        table.insert(log, "deactivate:" .. tostring(id))
                        if activeChannelID == id then
                            activeChannelID = nil
                        end
                        for _, ch in pairs(channels) do
                            if ch.channelID == id then
                                ch.isActive = false
                            end
                        end
                    end,
                    IsMuted = function() return muted end,
                    IsDeafened = function() return deafened end,
                    ToggleMuted = function()
                        muted = not muted
                        table.insert(log, "mute:" .. tostring(muted))
                    end,
                    ToggleDeafened = function()
                        deafened = not deafened
                        table.insert(log, "deaf:" .. tostring(deafened))
                    end,
                }

                -- Solo player cannot join party voice
                Mock.SetState({ inGroup = false, inRaid = false, inInstanceGroup = false })
                T.assertFalse(ns.Actions.JoinPartyVoice(), "cannot join voice while solo")

                -- Home party requests Private_Party (2)
                Mock.SetState({ inGroup = true, inRaid = false, inInstanceGroup = false })
                T.assertTrue(ns.Actions.TogglePartyVoice(), "requests join for home party")
                T.assertEqual(log[1], "join:2:true", "requested Private_Party with autoActivate")
                T.assertTrue(ns.Actions.IsVoiceJoinPending(), "reports join pending")

                -- Once channel exists (inactive), Join activates it; Toggle leaves via DeactivateChannel
                pendingType = nil
                channels[2] = { channelID = 42, channelType = 2, isActive = false, members = {} }
                T.assertFalse(ns.Actions.IsInPartyVoice(), "inactive channel is not active voice")
                T.assertTrue(ns.Actions.JoinPartyVoice(), "activates discovered channel")
                T.assertEqual(log[2], "activate:42", "ActivateChannel called")
                T.assertTrue(ns.Actions.IsInPartyVoice(), "now in party voice")

                T.assertTrue(ns.Actions.ToggleVoiceMuted(), "toggles mute")
                T.assertTrue(ns.Actions.IsVoiceMuted(), "muted is true")
                T.assertTrue(ns.Actions.ToggleVoiceDeafened(), "toggles deafen")
                T.assertTrue(ns.Actions.IsVoiceDeafened(), "deafened is true")

                T.assertTrue(ns.Actions.TogglePartyVoice(), "leaves active party voice")
                T.assertEqual(log[#log], "deactivate:42", "DeactivateChannel called")
                T.assertFalse(ns.Actions.IsInPartyVoice(), "no longer in party voice")

                -- Instance group prefers Public_Party (3)
                channels = {}
                Mock.SetState({ inGroup = true, inInstanceGroup = true })
                T.assertTrue(ns.Actions.JoinPartyVoice(), "requests join for instance group")
                T.assertEqual(log[#log], "join:3:true", "requested Public_Party for instance group")
            end,
        },
        {
            name = "Tracks speaking/muted members, toggles per-member mute, and clears on leave",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperActions()

                local guidA = "Player-1001-0000AAAA"
                local guidB = "Player-1001-0000BBBB"
                local mutedForMe = {}
                local channel = {
                    channelID = 77,
                    channelType = 2,
                    isActive = true,
                    members = {
                        { memberID = 1, isActive = true, isSpeaking = false, isMutedForAll = false, isSilenced = false },
                        { memberID = 2, isActive = true, isSpeaking = true, isMutedForAll = false, isSilenced = false },
                    },
                }

                _G.PlayerLocation = {
                    CreateFromVoiceID = function(_, memberID, channelID)
                        return { memberID = memberID, channelID = channelID }
                    end,
                }
                _G.C_VoiceChat = {
                    IsEnabled = function() return true end,
                    CanPlayerUseVoiceChat = function() return true end,
                    GetChannelForChannelType = function(chType)
                        if chType == 2 then
                            return channel
                        end
                        return nil
                    end,
                    GetActiveChannelID = function() return 77 end,
                    GetMemberGUID = function(memberID, channelID)
                        if channelID == 77 then
                            if memberID == 1 then return guidA end
                            if memberID == 2 then return guidB end
                        end
                        return nil
                    end,
                    IsMemberMuted = function(loc)
                        return mutedForMe[loc.memberID] and true or false
                    end,
                    ToggleMemberMuted = function(loc)
                        mutedForMe[loc.memberID] = not mutedForMe[loc.memberID]
                    end,
                }

                Mock.SetState({ inGroup = true })
                ns.Actions.SyncVoiceState()

                T.assertEqual(ns.Actions.GetPartyVoiceMemberCount(), 2, "two members in party voice")
                local stA = ns.Actions.GetMemberVoiceState(guidA)
                local stB = ns.Actions.GetMemberVoiceState(guidB)
                T.assertTrue(stA and stA.inVoice and (not stA.isSpeaking) and (not stA.isMuted), "member A connected idle")
                T.assertTrue(stB and stB.inVoice and stB.isSpeaking and (not stB.isMuted), "member B speaking")

                -- Incremental speaking update via event
                ns.Actions.OnVoiceEvent("VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED", 1, 77, true)
                ns.Actions.OnVoiceEvent("VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED", 2, 77, false)
                T.assertTrue(ns.Actions.GetMemberVoiceState(guidA).isSpeaking, "member A now speaking")
                T.assertFalse(ns.Actions.GetMemberVoiceState(guidB).isSpeaking, "member B stopped speaking")

                -- Per-member mute toggle via PlayerLocation
                T.assertTrue(ns.Actions.ToggleVoiceMemberMuted(guidB), "toggles member B muted")
                T.assertTrue(ns.Actions.GetMemberVoiceState(guidB).isMuted, "member B marked muted")
                T.assertTrue(ns.Actions.ToggleVoiceMemberMuted(guidB), "unmutes member B")
                T.assertFalse(ns.Actions.GetMemberVoiceState(guidB).isMuted, "member B unmuted")

                -- Clear on group leave
                ns.Actions.ClearVoiceState()
                T.assertEqual(ns.Actions.GetPartyVoiceMemberCount(), 0, "cleared member count")
                T.assertNil(ns.Actions.GetMemberVoiceState(guidA), "member A cleared")
            end,
        },
    })
end
