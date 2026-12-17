---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    local function setupEnv()
        Mock.Reset()
        local ns = Mock.LoadSquawkerActions()
        ns.Store.Init()
        ns.AutoThank.ResetCooldowns()

        local emotes = {}
        _G.DoEmote = function(token, target)
            table.insert(emotes, { token = token, target = target })
        end

        local timers = {}
        _G.C_Timer = {
            After = function(delay, fn)
                table.insert(timers, { delay = delay, fn = fn })
            end,
        }

        local now = 1000
        _G.GetTime = function()
            return now
        end

        local casterGuids = {}
        _G.C_UnitAuras = {
            GetAuraCasterGUID = function(unit, instanceID)
                if unit == "player" then
                    return casterGuids[instanceID]
                end
                return nil
            end,
        }

        local playerInfoByGuid = {}
        _G.GetPlayerInfoByGUID = function(guid)
            local info = playerInfoByGuid[guid]
            if not info then
                return nil
            end
            return info.locClass or "Priest", info.class or "PRIEST", info.locRace or "Human", info.race or "Human", 2, info.name, info.realm or "Camelot", info.level or 60
        end

        local function flushTimers()
            local pending = {}
            for i = 1, #timers do
                pending[i] = timers[i]
                timers[i] = nil
            end
            for i = 1, #pending do
                pending[i].fn()
            end
        end

        return {
            ns = ns,
            emotes = emotes,
            timers = timers,
            flushTimers = flushTimers,
            setNow = function(v) now = v end,
            casterGuids = casterGuids,
            playerInfoByGuid = playerInfoByGuid,
        }
    end

    T.suite("Social/AutoThank", {
        {
            name = "Disabled by default; thanks stranger buffs with surname and enforces 60s per-player cooldown",
            fn = function()
                local env = setupEnv()
                local ns = env.ns
                local strangerGuid = "Player-1001-0000STR1"
                env.casterGuids[101] = strangerGuid
                env.casterGuids[102] = strangerGuid
                env.casterGuids[103] = strangerGuid
                env.playerInfoByGuid[strangerGuid] = { name = "Daddy Hunty", realm = "Camelot" }

                -- Setting defaults to false
                T.assertFalse(ns.Store.GetAutoThankStrangerBuffs(), "autoThankStrangerBuffs defaults to false")
                local didThank = ns.AutoThank.OnUnitAura("player", {
                    addedAuras = { { auraInstanceID = 101, isHelpful = true, isHarmful = false, isFromPlayerOrPlayerPet = true } },
                })
                T.assertFalse(didThank, "does not thank when setting is disabled")
                env.flushTimers()
                T.assertEqual(#env.emotes, 0, "no emote sent when disabled")

                -- Enable setting
                ns.Store.SetAutoThankStrangerBuffs(true)
                T.assertTrue(ns.Store.GetAutoThankStrangerBuffs(), "autoThankStrangerBuffs enabled")

                -- Stranger casts buff with nil sourceUnit (resolved via GetAuraCasterGUID + GetPlayerInfoByGUID)
                local ok1 = ns.AutoThank.OnUnitAura("player", {
                    addedAuras = { { auraInstanceID = 101, isHelpful = true, isHarmful = false, isFromPlayerOrPlayerPet = true } },
                })
                T.assertTrue(ok1, "scheduled thank for stranger buff")
                T.assertEqual(#env.emotes, 0, "emote delayed via C_Timer.After")
                T.assertEqual(#env.timers, 1, "one timer scheduled")
                T.assertTrue(env.timers[1].delay >= 2.0 and env.timers[1].delay <= 4.5, "delay is randomized within 2.0-4.5s window")
                env.flushTimers()
                T.assertEqual(#env.emotes, 1, "one emote sent after delay")
                T.assertEqual(env.emotes[1].token, "THANK", "uses THANK emote token")
                T.assertEqual(env.emotes[1].target, "Daddy Hunty", "preserves WoW: Forever surname")

                -- Second buff from same stranger within 60s is deduplicated
                env.setNow(1005)
                local ok2 = ns.AutoThank.OnUnitAura("player", {
                    addedAuras = { { auraInstanceID = 102, isHelpful = true, isHarmful = false, isFromPlayerOrPlayerPet = true } },
                })
                T.assertFalse(ok2, "second buff within cooldown is skipped")
                env.flushTimers()
                T.assertEqual(#env.emotes, 1, "no duplicate emote within cooldown")

                -- After 60s cooldown expires, thanks again
                env.setNow(1065)
                local ok3 = ns.AutoThank.OnUnitAura("player", {
                    addedAuras = { { auraInstanceID = 103, isHelpful = true, isHarmful = false, isFromPlayerOrPlayerPet = true } },
                })
                T.assertTrue(ok3, "thanks again after cooldown expires")
                env.flushTimers()
                T.assertEqual(#env.emotes, 2, "second emote sent after cooldown")
            end,
        },
        {
            name = "Skips self, debuffs, NPCs, full updates, party/raid, guild, friends, and ignored players",
            fn = function()
                local env = setupEnv()
                local ns = env.ns
                ns.Store.SetAutoThankStrangerBuffs(true)

                local selfGuid = ns.Util.GetSelfGUID()
                local npcGuid = "Creature-0-1001-0-0-1234-00000001"
                local partyGuid = "Player-1001-0000PRT1"
                local guildGuid = "Player-1001-0000GLD1"
                local friendGuid = "Player-1001-0000FRD1"
                local bnetGuid = "Player-1001-0000BNT1"
                local ignoredGuid = "Player-1001-0000IGN1"
                local strangerGuid = "Player-1001-0000STR2"
                local xrealmGuildTwinGuid = "Player-2002-0000GLD9"
                local xrealmFriendTwinGuid = "Player-2002-0000FRD9"

                env.playerInfoByGuid[partyGuid] = { name = "Party Pal", realm = "Camelot" }
                env.playerInfoByGuid[guildGuid] = { name = "Guild Buddy", realm = "Camelot" }
                env.playerInfoByGuid[friendGuid] = { name = "Char Friend", realm = "Camelot" }
                env.playerInfoByGuid[bnetGuid] = { name = "BNet Friend", realm = "Camelot" }
                env.playerInfoByGuid[ignoredGuid] = { name = "Ignored Guy", realm = "Camelot" }
                env.playerInfoByGuid[strangerGuid] = { name = "Kind Mage", realm = "OtherRealm" }
                env.playerInfoByGuid[xrealmGuildTwinGuid] = { name = "Guild Buddy", realm = "OtherRealm" }
                env.playerInfoByGuid[xrealmFriendTwinGuid] = { name = "Char Friend", realm = "OtherRealm" }

                env.casterGuids[1] = selfGuid
                env.casterGuids[2] = strangerGuid
                env.casterGuids[3] = npcGuid
                env.casterGuids[4] = partyGuid
                env.casterGuids[5] = guildGuid
                env.casterGuids[6] = friendGuid
                env.casterGuids[7] = bnetGuid
                env.casterGuids[8] = ignoredGuid
                env.casterGuids[9] = strangerGuid
                env.casterGuids[10] = xrealmGuildTwinGuid
                env.casterGuids[11] = xrealmFriendTwinGuid

                -- Group membership via live party1 GUID
                _G.IsInGroup = function() return true end
                _G.IsInRaid = function() return false end
                local origUnitGUID = _G.UnitGUID
                _G.UnitGUID = function(u)
                    if u == "party1" then return partyGuid end
                    return origUnitGUID(u)
                end

                -- Guild membership via guild roster cache
                _G.IsInGuild = function() return true end
                _G.GetNumGuildMembers = function() return 1, 1 end
                _G.GetGuildRosterInfo = function(i)
                    if i == 1 then
                        return "Guild Buddy-Camelot", "Member", 2, 60, "Priest", "Stormwind", "", "", true, 0, "PRIEST", 0, 0, false, false, 0, guildGuid
                    end
                end
                ns.Actions.RefreshGuildCache()

                -- Character friend, Battle.net friend, and ignored player
                _G.C_FriendList = {
                    GetNumFriends = function() return 1 end,
                    GetFriendInfoByIndex = function(i)
                        if i == 1 then
                            return { name = "Char Friend-Camelot", guid = friendGuid, connected = true }
                        end
                    end,
                    IsFriend = function(g) return g == friendGuid end,
                    IsIgnoredByGuid = function(g) return g == ignoredGuid end,
                }
                ns.Actions.RefreshFriendsCache()
                _G.C_BattleNet = {
                    GetAccountInfoByGUID = function(g)
                        if g == bnetGuid then
                            return { bnetAccountID = 42 }
                        end
                        return nil
                    end,
                }

                -- 1. isFullUpdate skipped
                T.assertFalse(ns.AutoThank.OnUnitAura("player", {
                    isFullUpdate = true,
                    addedAuras = { { auraInstanceID = 9, isHelpful = true } },
                }), "isFullUpdate ignored")

                -- 2. Non-player unit target skipped
                T.assertFalse(ns.AutoThank.OnUnitAura("target", {
                    addedAuras = { { auraInstanceID = 9, isHelpful = true } },
                }), "non-player unitTarget ignored")

                -- 3. Self buff skipped
                T.assertFalse(ns.AutoThank.OnUnitAura("player", {
                    addedAuras = { { auraInstanceID = 1, isHelpful = true } },
                }), "self GUID ignored")

                -- 4. Debuff skipped
                T.assertFalse(ns.AutoThank.OnUnitAura("player", {
                    addedAuras = { { auraInstanceID = 2, isHelpful = false, isHarmful = true } },
                }), "debuff ignored")

                -- 5. NPC buff skipped
                T.assertFalse(ns.AutoThank.OnUnitAura("player", {
                    addedAuras = { { auraInstanceID = 3, isHelpful = true } },
                }), "NPC creature GUID ignored")

                -- 6. Party member skipped
                T.assertFalse(ns.AutoThank.OnUnitAura("player", {
                    addedAuras = { { auraInstanceID = 4, isHelpful = true } },
                }), "party member ignored")

                -- 7. Guild member skipped
                T.assertFalse(ns.AutoThank.OnUnitAura("player", {
                    addedAuras = { { auraInstanceID = 5, isHelpful = true } },
                }), "guild member ignored")

                -- 8. Character friend skipped
                T.assertFalse(ns.AutoThank.OnUnitAura("player", {
                    addedAuras = { { auraInstanceID = 6, isHelpful = true } },
                }), "character friend ignored")

                -- 9. Battle.net friend skipped
                T.assertFalse(ns.AutoThank.OnUnitAura("player", {
                    addedAuras = { { auraInstanceID = 7, isHelpful = true } },
                }), "Battle.net friend ignored")

                -- 10. Ignored player skipped
                T.assertFalse(ns.AutoThank.OnUnitAura("player", {
                    addedAuras = { { auraInstanceID = 8, isHelpful = true } },
                }), "ignored player ignored")

                -- 11. Cross-realm stranger IS thanked with Name-Realm
                T.assertTrue(ns.AutoThank.OnUnitAura("player", {
                    addedAuras = { { auraInstanceID = 9, isHelpful = true, isFromPlayerOrPlayerPet = true } },
                }), "true stranger triggers thank")

                -- 12. Cross-realm strangers sharing names with a cached guildmate or friend are NOT falsely excluded
                T.assertFalse(ns.Actions.IsGuildMember("Guild Buddy-OtherRealm", xrealmGuildTwinGuid), "cross-realm guild namesake is not a guild member")
                T.assertTrue(ns.AutoThank.OnUnitAura("player", {
                    addedAuras = { { auraInstanceID = 10, isHelpful = true, isFromPlayerOrPlayerPet = true } },
                }), "cross-realm guild namesake is still thanked")
                T.assertTrue(ns.AutoThank.OnUnitAura("player", {
                    addedAuras = { { auraInstanceID = 11, isHelpful = true, isFromPlayerOrPlayerPet = true } },
                }), "cross-realm friend namesake is still thanked")

                env.flushTimers()
                T.assertEqual(#env.emotes, 3, "only the three true strangers were thanked")
                T.assertEqual(env.emotes[1].target, "Kind Mage-OtherRealm", "cross-realm stranger includes realm suffix")
                T.assertEqual(env.emotes[2].target, "Guild Buddy-OtherRealm", "cross-realm guild namesake thanked")
                T.assertEqual(env.emotes[3].target, "Char Friend-OtherRealm", "cross-realm friend namesake thanked")
            end,
        },
        {
            name = "Guards 12.0 secret values, AFK/dead state, chat lockdown, and routes via Core/Events UNIT_AURA",
            fn = function()
                local env = setupEnv()
                local ns = env.ns
                ns.Store.SetAutoThankStrangerBuffs(true)
                Mock.LoadModule("addons/Squawker/src/Core/Events.lua", "Squawker", ns)

                local strangerGuid = "Player-1001-0000STR3"
                env.casterGuids[201] = strangerGuid
                env.playerInfoByGuid[strangerGuid] = { name = "Helpful Priest", realm = "Camelot" }

                -- Secret auras gate
                _G.C_Secrets = { ShouldAurasBeSecret = function() return true end }
                T.assertFalse(ns.AutoThank.OnUnitAura("player", {
                    addedAuras = { { auraInstanceID = 201, isHelpful = true } },
                }), "skipped when ShouldAurasBeSecret is true")
                _G.C_Secrets = { ShouldAurasBeSecret = function() return false end }

                -- Secret field guard
                _G.hasanysecretvalues = function(...)
                    for i = 1, select("#", ...) do
                        if select(i, ...) == "__SECRET__" then
                            return true
                        end
                    end
                    return false
                end
                T.assertFalse(ns.AutoThank.OnUnitAura("player", {
                    addedAuras = { { auraInstanceID = 201, isHelpful = "__SECRET__" } },
                }), "secret aura field dropped safely")
                _G.hasanysecretvalues = function() return false end

                -- Dead/AFK guard
                _G.UnitIsAFK = function() return true end
                T.assertFalse(ns.AutoThank.OnUnitAura("player", {
                    addedAuras = { { auraInstanceID = 201, isHelpful = true } },
                }), "skipped while AFK")
                _G.UnitIsAFK = function() return false end

                -- Event routing via UNIT_AURA
                Mock.FireEvent("UNIT_AURA", "player", {
                    addedAuras = { { auraInstanceID = 201, isHelpful = true, isHarmful = false, isFromPlayerOrPlayerPet = true } },
                })
                env.flushTimers()
                T.assertEqual(#env.emotes, 1, "UNIT_AURA routed to AutoThank and fired DoEmote")
                T.assertEqual(env.emotes[1].token, "THANK", "THANK emote fired via UNIT_AURA")
                T.assertEqual(env.emotes[1].target, "Helpful Priest", "target name passed to DoEmote")
            end,
        },
        {
            name = "Skips reciprocal buffs within 15s after player buffed the stranger, but ignores failed or harmful casts",
            fn = function()
                local env = setupEnv()
                local ns = env.ns
                ns.Store.SetAutoThankStrangerBuffs(true)
                Mock.LoadModule("addons/Squawker/src/Core/Events.lua", "Squawker", ns)

                local priestGuid = "Player-1001-0000REC1"
                local mageGuid = "Player-2002-0000REC2"
                local druidGuid = "Player-1001-0000REC3"
                env.playerInfoByGuid[priestGuid] = { name = "Kind Priest", realm = "Camelot" }
                env.playerInfoByGuid[mageGuid] = { name = "Frost Mage", realm = "OtherRealm" }
                env.playerInfoByGuid[druidGuid] = { name = "Road Druid", realm = "Camelot" }
                env.casterGuids[301] = priestGuid
                env.casterGuids[302] = priestGuid
                env.casterGuids[303] = mageGuid
                env.casterGuids[304] = druidGuid
                env.casterGuids[305] = druidGuid

                _G.C_Spell = {
                    IsSpellHelpful = function(spellID)
                        return spellID ~= 9999
                    end,
                }

                -- 1. Player buffs Kind Priest (same realm), then Kind Priest buffs back 4s later -> suppressed
                Mock.FireEvent("UNIT_SPELLCAST_SENT", "player", "Kind Priest", "Cast-1", 1243)
                Mock.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 1243)
                env.setNow(1004)
                Mock.FireEvent("UNIT_AURA", "player", {
                    addedAuras = { { auraInstanceID = 301, isHelpful = true, isHarmful = false } },
                })
                env.flushTimers()
                T.assertEqual(#env.emotes, 0, "reciprocal buff within 15s does not trigger /thank")

                -- 2. Buffing Kind Priest does not suppress thanking a different stranger (cross-realm Frost Mage)
                Mock.FireEvent("UNIT_AURA", "player", {
                    addedAuras = { { auraInstanceID = 303, isHelpful = true, isHarmful = false } },
                })
                env.flushTimers()
                T.assertEqual(#env.emotes, 1, "other stranger still thanked")
                T.assertEqual(env.emotes[1].target, "Frost Mage-OtherRealm", "thanked unrelated cross-realm stranger")

                -- 3. Failed or harmful casts on Road Druid do not suppress thanking them
                Mock.FireEvent("UNIT_SPELLCAST_SENT", "player", "Road Druid", "Cast-2", 1243)
                Mock.FireEvent("UNIT_SPELLCAST_FAILED", "player", "Cast-2", 1243)
                Mock.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", 1243)
                Mock.FireEvent("UNIT_SPELLCAST_SENT", "player", "Road Druid", "Cast-3", 9999)
                Mock.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3", 9999)
                env.setNow(1006)
                Mock.FireEvent("UNIT_AURA", "player", {
                    addedAuras = { { auraInstanceID = 304, isHelpful = true, isHarmful = false } },
                })
                env.flushTimers()
                T.assertEqual(#env.emotes, 2, "failed/harmful casts do not suppress /thank")
                T.assertEqual(env.emotes[2].target, "Road Druid", "Road Druid thanked after failed/harmful casts")

                -- 4. Buffing a pet/NPC sharing a stranger's name does NOT suppress thanking that stranger
                local origUnitFullName = _G.UnitFullName
                local origUnitName = _G.UnitName
                local origUnitIsPlayer = _G.UnitIsPlayer
                local origUnitGUID = _G.UnitGUID
                _G.UnitFullName = function(unit)
                    if unit == "target" then
                        return "Kind Priest", nil
                    end
                    return origUnitFullName and origUnitFullName(unit) or nil
                end
                _G.UnitName = _G.UnitFullName
                _G.UnitIsPlayer = function(unit)
                    if unit == "target" then
                        return false
                    end
                    return origUnitIsPlayer and origUnitIsPlayer(unit) or false
                end
                _G.UnitGUID = function(unit)
                    if unit == "target" then
                        return "Pet-0-1001-0-0-1234-00000001"
                    end
                    return origUnitGUID and origUnitGUID(unit) or nil
                end

                env.setNow(1020)
                T.assertFalse(ns.AutoThank.OnUnitSpellcastSent("player", "Kind Priest", "Cast-Pet", 1243), "buff on pet/NPC target is not tracked")
                Mock.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-Pet", 1243)

                _G.UnitFullName = origUnitFullName
                _G.UnitName = origUnitName
                _G.UnitIsPlayer = origUnitIsPlayer
                _G.UnitGUID = origUnitGUID

                -- 5. After 15s reciprocal window expires (and despite pet buff), Kind Priest buffing again IS thanked
                Mock.FireEvent("UNIT_AURA", "player", {
                    addedAuras = { { auraInstanceID = 302, isHelpful = true, isHarmful = false } },
                })
                env.flushTimers()
                T.assertEqual(#env.emotes, 3, "thanked once 15s reciprocal window expires and pet cast ignored")
                T.assertEqual(env.emotes[3].target, "Kind Priest", "Kind Priest thanked after window expiry")

                -- 6. Secret values in spellcast events are ignored safely
                _G.hasanysecretvalues = function(...)
                    for i = 1, select("#", ...) do
                        if select(i, ...) == "__SECRET__" then
                            return true
                        end
                    end
                    return false
                end
                T.assertFalse(ns.AutoThank.OnUnitSpellcastSent("player", "__SECRET__", "Cast-4", 1243), "secret target ignored")
                T.assertFalse(ns.AutoThank.OnUnitSpellcastSucceeded("player", "__SECRET__"), "secret castGUID ignored")
                _G.hasanysecretvalues = function() return false end
            end,
        },
        {
            name = "Thanks stranger resurrections once accepted and alive, respecting TTL and stranger filter",
            fn = function()
                local env = setupEnv()
                local ns = env.ns
                ns.Store.SetAutoThankStrangerBuffs(true)

                -- Player is dead when rez arrives
                _G.UnitIsDeadOrGhost = function(unit) return unit == "player" end
                T.assertTrue(ns.AutoThank.OnResurrectRequest("Kind Healer-Camelot"), "tracks stranger rez while dead")
                -- Still dead: OnPlayerAlive does not fire emote yet
                T.assertFalse(ns.AutoThank.OnPlayerAlive(), "does not thank while still dead")

                -- Player accepts rez and comes back to life
                _G.UnitIsDeadOrGhost = function() return false end
                env.setNow(1008)
                T.assertTrue(ns.AutoThank.OnPlayerAlive(), "schedules thank once alive")
                env.flushTimers()
                T.assertEqual(#env.emotes, 1, "sent one /thank after rez")
                T.assertEqual(env.emotes[1].token, "THANK", "used THANK emote")
                T.assertEqual(env.emotes[1].target, "Kind Healer", "stripped own realm for emote target")

                -- Pending rez is cleared after thanking
                T.assertFalse(ns.AutoThank.OnPlayerAlive(), "second OnPlayerAlive does not double-thank")

                -- Expired rez (>65s) is ignored
                _G.UnitIsDeadOrGhost = function(unit) return unit == "player" end
                env.setNow(2000)
                T.assertTrue(ns.AutoThank.OnResurrectRequest("Other Priest"), "tracks second rez")
                _G.UnitIsDeadOrGhost = function() return false end
                env.setNow(2070)
                T.assertFalse(ns.AutoThank.OnPlayerAlive(), "expired rez does not thank")
                T.assertEqual(#env.emotes, 1, "no extra emote on expired rez")

                -- Newer non-stranger rez clears prior pending stranger rez
                _G.UnitIsDeadOrGhost = function(unit) return unit == "player" end
                _G.IsInGuild = function() return true end
                ns.Actions.IsGuildMember = function(key) return key == "Guild Res" or key == "Guild Res-Camelot" end
                env.setNow(2100)
                T.assertTrue(ns.AutoThank.OnResurrectRequest("First Stranger"), "tracks first stranger rez")
                T.assertFalse(ns.AutoThank.OnResurrectRequest("Guild Res-Camelot"), "guildmate rez is skipped and clears pending")
                _G.UnitIsDeadOrGhost = function() return false end
                env.setNow(2105)
                T.assertFalse(ns.AutoThank.OnPlayerAlive(), "stale stranger is not thanked after guildmate rez")
                T.assertEqual(#env.emotes, 1, "no emote sent for cleared stranger rez")
            end,
        },
        {
            name = "Thanks stranger heals via COMBAT_TEXT_UPDATE and shares 60s per-player cooldown",
            fn = function()
                local env = setupEnv()
                local ns = env.ns
                ns.Store.SetAutoThankStrangerBuffs(true)

                local healCaster = "Passing Druid-Camelot"
                _G.C_CombatText = {
                    GetCurrentEventInfo = function()
                        return healCaster, 420
                    end,
                }

                T.assertFalse(ns.AutoThank.OnCombatTextUpdate("DAMAGE"), "ignores non-heal combat text")
                T.assertTrue(ns.AutoThank.OnCombatTextUpdate("HEAL"), "thanks stranger heal")
                env.flushTimers()
                T.assertEqual(#env.emotes, 1, "sent /thank for stranger heal")
                T.assertEqual(env.emotes[1].target, "Passing Druid", "thanked Passing Druid")

                -- HoT tick or second heal within 60s cooldown is suppressed
                env.setNow(1010)
                T.assertFalse(ns.AutoThank.OnCombatTextUpdate("PERIODIC_HEAL"), "cooldown suppresses repeated heal thanks")

                -- After 60s cooldown, thanks again
                env.setNow(1065)
                T.assertTrue(ns.AutoThank.OnCombatTextUpdate("HEAL_CRIT"), "thanks again after 60s cooldown")
                env.flushTimers()
                T.assertEqual(#env.emotes, 2, "sent second /thank after cooldown")

                -- Guildmate heal is ignored
                _G.IsInGuild = function() return true end
                ns.Actions.IsGuildMember = function(key) return key == "Guildie Healer-Camelot" or key == "Guildie Healer" end
                healCaster = "Guildie Healer-Camelot"
                T.assertFalse(ns.AutoThank.OnCombatTextUpdate("HEAL"), "ignores guildmate heal")
            end,
        },
    })
end
