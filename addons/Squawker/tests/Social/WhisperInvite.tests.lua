---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    local function setupEnv()
        Mock.Reset()
        local ns = Mock.LoadSquawkerActions()
        ns.Store.Init()
        ns.WhisperInvite.ResetCooldowns()

        local now = 1000
        _G.GetTime = function()
            return now
        end

        local invitedUnits = {}
        _G.C_PartyInfo = _G.C_PartyInfo or {}
        _G.C_PartyInfo.InviteUnit = function(target)
            table.insert(invitedUnits, target)
        end
        _G.C_PartyInfo.CanInvite = function() return true end
        _G.C_PartyInfo.IsPartyFull = function() return false end
        _G.C_PartyInfo.IsGUIDInGroup = function() return false end

        local bnetInvites = {}
        ns.Actions.InviteBNetFriend = function(bnetKey, accountID)
            table.insert(bnetInvites, { bnetKey = bnetKey, accountID = accountID })
            return true
        end
        ns.Actions.GetBNetFriendInfo = function(bnetKey)
            return {
                bnetKey = bnetKey,
                isOnline = true,
                clientProgram = "WoW",
                characterName = "BNetPal-Camelot",
                gameAccountID = 77,
                wowProjectID = _G.WOW_PROJECT_ID,
            }
        end

        return {
            ns = ns,
            invitedUnits = invitedUnits,
            bnetInvites = bnetInvites,
            setNow = function(v) now = v end,
        }
    end

    T.suite("Social/WhisperInvite", {
        {
            name = "Disabled by default; exact keyword matching and scope filtering for character whispers",
            fn = function()
                local env = setupEnv()
                local ns = env.ns

                _G.IsInGuild = function() return true end
                ns.Actions.IsGuildMember = function(key) return key == "Guildie-Camelot" or key == "Guildie" end
                ns.Actions.IsFriend = function(key) return key == "Buddy-Camelot" or key == "Buddy" end

                -- Disabled by default
                T.assertFalse(ns.WhisperInvite.OnWhisper("inv", "Guildie-Camelot", "Player-1-0001"), "disabled by default")

                ns.Store.SetWhisperInviteEnabled(true)

                -- Partial sentence does not trigger
                T.assertFalse(ns.WhisperInvite.OnWhisper("hey can I get an inv?", "Guildie-Camelot", "Player-1-0001"), "non-exact whisper ignored")

                -- Stranger is ignored
                T.assertFalse(ns.WhisperInvite.OnWhisper("inv", "Stranger-Camelot", "Player-1-0009"), "stranger ignored")

                -- Guildmate exact match triggers invite
                T.assertTrue(ns.WhisperInvite.OnWhisper("  INV  ", "Guildie-Camelot", "Player-1-0001"), "guildmate exact keyword triggers")
                T.assertEqual(#env.invitedUnits, 1, "one invite sent")

                -- 15s cooldown blocks immediate repeat
                env.setNow(1005)
                T.assertFalse(ns.WhisperInvite.OnWhisper("+1", "Guildie-Camelot", "Player-1-0001"), "cooldown blocks immediate repeat")

                -- Scope = guild blocks non-guild friend
                ns.Store.SetWhisperInviteScope("guild")
                T.assertFalse(ns.WhisperInvite.OnWhisper("+1", "Buddy-Camelot", "Player-1-0002"), "guild-only scope blocks friend")

                -- Scope = friends allows friend and blocks non-friend guildie after cooldown
                ns.Store.SetWhisperInviteScope("friends")
                T.assertTrue(ns.WhisperInvite.OnWhisper("+1", "Buddy-Camelot", "Player-1-0002"), "friends scope allows friend")
                env.setNow(1030)
                T.assertFalse(ns.WhisperInvite.OnWhisper("inv", "Guildie-Camelot", "Player-1-0001"), "friends-only scope blocks guildmate")

                -- Missing C_PartyInfo.InviteUnit returns false without consuming cooldown
                ns.Store.SetWhisperInviteScope("both")
                local origInviteUnit = _G.C_PartyInfo.InviteUnit
                _G.C_PartyInfo.InviteUnit = nil
                T.assertFalse(ns.WhisperInvite.OnWhisper("inv", "Guildie-Camelot", "Player-1-0001"), "unavailable InviteUnit returns false")
                _G.C_PartyInfo.InviteUnit = origInviteUnit
                T.assertTrue(ns.WhisperInvite.OnWhisper("inv", "Guildie-Camelot", "Player-1-0001"), "cooldown not consumed when InviteUnit was unavailable")
            end,
        },
        {
            name = "Supports Battle.net whispers, custom keywords, and respects party permissions/full state",
            fn = function()
                local env = setupEnv()
                local ns = env.ns

                ns.Store.SetWhisperInviteEnabled(true)
                ns.Store.SetWhisperInviteKeywords("raid, layer")

                T.assertFalse(ns.WhisperInvite.OnBNetWhisper("inv", "alice#1234", "Alice", 10), "old default keyword ignored after override")
                T.assertTrue(ns.WhisperInvite.OnBNetWhisper("layer", "alice#1234", "Alice", 10), "custom keyword invites BNet friend")
                T.assertEqual(#env.bnetInvites, 1, "BNet invite dispatched")

                -- Guild-only scope blocks BNet whispers
                env.setNow(1030)
                ns.Store.SetWhisperInviteScope("guild")
                T.assertFalse(ns.WhisperInvite.OnBNetWhisper("layer", "alice#1234", "Alice", 10), "guild-only blocks BNet whisper")

                -- Full party blocks invite
                ns.Store.SetWhisperInviteScope("both")
                _G.C_PartyInfo.IsPartyFull = function() return true end
                T.assertFalse(ns.WhisperInvite.OnBNetWhisper("raid", "alice#1234", "Alice", 10), "full group blocks invite")

                -- Ignored BNet character is blocked
                _G.C_PartyInfo.IsPartyFull = function() return false end
                env.setNow(1060)
                ns.Actions.GetBNetFriendInfo = function(bnetKey)
                    return {
                        bnetKey = bnetKey,
                        isOnline = true,
                        clientProgram = "WoW",
                        characterName = "IgnoredPal",
                        realmName = "Other Realm",
                        gameAccountID = 88,
                        wowProjectID = _G.WOW_PROJECT_ID,
                    }
                end
                ns.Actions.IsIgnored = function(key) return key == "IgnoredPal-OtherRealm" end
                T.assertFalse(ns.WhisperInvite.OnBNetWhisper("raid", "bob#5678", "Bob", 11), "ignored BNet character is not invited")
            end,
        },
    })
end
