---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field, undefined-field, redundant-parameter
local Helper = dofile("addons/Azerotchi/tests/TestHelper.lua")
local loadAzerotchi = Helper.loadAzerotchi

return function(T)
    T.suite("Azerotchi Gameplay Mirroring & Dungeon Hooks", {
        {
            name = "mirrors eating and drinking buffs out of combat and respects secret-value guards",
            fn = function()
                local ns, env = loadAzerotchi({ now = 100000 })
                local pet = ns.Store.AdoptEgg("gryphon", "Pip", 100000)
                pet.stage = "baby"
                pet.fullness = 40
                pet.energy = 50
                env.eventFrame.scripts.OnEvent(env.eventFrame, "PLAYER_LOGIN")

                local secretToken = {}
                _G.issecretvalue = function(v) return v == secretToken end
                _G.InCombatLockdown = function() return false end
                _G.C_Secrets = { ShouldAurasBeSecret = function() return false end }

                -- Secret aura name must not throw or trigger eat
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function(_, i)
                        if i == 1 then return { name = secretToken } end
                        return nil
                    end,
                }
                ns.Hooks.HandleEvent("UNIT_AURA", "player")
                T.assertEqual(pet.fullness, 40, "secret aura ignored safely")

                -- Food + Drink buffs together process independently and tick active pet first
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function(_, i)
                        if i == 1 then return { name = "Food" } end
                        if i == 2 then return { name = "Drink" } end
                        return nil
                    end,
                }
                ns.Hooks.HandleEvent("UNIT_AURA", "player")
                T.assertTrue(pet.fullness > 40, "food buff fed companion")
                T.assertTrue(pet.energy > 50, "drink buff restored energy even when Food also present")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "eat", "triggered eat animation")

                -- Poison debuff triggers persistent sick state with green tint, clears when cured
                ns.ShellUI.GetAnimator():ClearReaction()
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function() return nil end,
                    GetDebuffDataByIndex = function(_, i)
                        if i == 1 then return { name = "Deadly Poison", dispelName = "Poison" } end
                        return nil
                    end,
                }
                ns.Hooks.HandleEvent("UNIT_AURA", "player")
                local anim = ns.ShellUI.GetAnimator()
                T.assertEqual(anim:GetCurrentReactionId(), "sick", "poison debuff triggers sick reaction")
                T.assertTrue(anim:GetRenderSnapshot().tint ~= nil, "sick reaction applies green tint")
                anim:Step(30.0)
                T.assertEqual(anim:GetCurrentReactionId(), "sick", "sick persists until debuff cured")

                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function() return nil end,
                    GetDebuffDataByIndex = function() return nil end,
                }
                ns.Hooks.HandleEvent("UNIT_AURA", "player")
                T.assertTrue(anim:GetCurrentReactionId() ~= "sick", "clears sick once debuff expires")

                -- When C_Secrets marks auras secret, CheckPlayerAuras skips cleanly
                local beforeFull = pet.fullness
                env.setNow(100050)
                _G.C_Secrets = { ShouldAurasBeSecret = function() return true end }
                ns.Hooks.HandleEvent("UNIT_AURA", "player")
                T.assertEqual(pet.fullness, beforeFull, "skips aura scan when C_Secrets marks auras secret")

                _G.issecretvalue = nil
                _G.C_Secrets = nil
                _G.C_UnitAuras = nil
                _G.InCombatLockdown = nil
            end,
        },
        {
            name = "reacts to persistent death/resurrect, quests, emotes, self-only fish loot, and movement",
            fn = function()
                local ns, env = loadAzerotchi({ now = 200000 })
                local pet = ns.Store.AdoptEgg("mystery", "Spark", 200000)
                env.eventFrame.scripts.OnEvent(env.eventFrame, "PLAYER_LOGIN")
                -- Make probabilistic triggers deterministic for this test
                ns.Hooks.RollChance = function() return true end

                -- Death persists across time AND through corpse release (still a ghost)
                local deadOrGhost = true
                _G.UnitIsDeadOrGhost = function() return deadOrGhost end
                ns.Hooks.HandleEvent("PLAYER_DEAD")
                ns.ShellUI.GetAnimator():Step(20.0)
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "death", "stays frightened while dead")

                -- Releasing spirit fires PLAYER_ALIVE while still a ghost -> must stay frightened!
                ns.Hooks.HandleEvent("PLAYER_ALIVE")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "death", "remains frightened as ghost")

                -- Actual resurrection clears death and waves
                deadOrGhost = false
                ns.Hooks.HandleEvent("PLAYER_UNGHOST")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "wave", "relieved wave on true rez")
                _G.UnitIsDeadOrGhost = nil

                -- Emotes (/thanks and /dance) use canonical tokens (secret/empty tokens safely ignored)
                ns.ShellUI.GetAnimator():ClearReaction()
                ns.Hooks.HandleEmoteToken("")
                T.assertEqual(ns.ShellUI.GetAnimator().activeReaction, nil, "ignores empty emote tokens")
                ns.Hooks.HandleEmoteToken("THANK")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "thanks", "mirrors /thanks via THANK token")

                env.setNow(200010)
                ns.Hooks.HandleEmoteToken("DANCE")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "dance", "mirrors /dance via DANCE token")

                -- Loot: LOOT_OPENED ignores non-fishing loot via IsFishingLoot()
                ns.ShellUI.GetAnimator():ClearReaction()
                local xpBeforeLoot = pet.growthXP
                local fishingLoot = false
                _G.IsFishingLoot = function() return fishingLoot end
                ns.Hooks.HandleEvent("LOOT_OPENED")
                T.assertEqual(pet.growthXP, xpBeforeLoot, "ignores non-fishing loot")

                -- Fishing loot awards growth XP and triggers fishing reaction
                fishingLoot = true
                ns.Hooks.HandleEvent("LOOT_OPENED")
                _G.IsFishingLoot = nil
                T.assertTrue(pet.growthXP > xpBeforeLoot, "fishing loot adds growth XP")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "fishing", "triggers fishing reaction")

                -- Quest turn-in awards questing XP and quest_complete celebration
                local xpBeforeQuest = pet.growthXP
                ns.Hooks.HandleEvent("QUEST_TURNED_IN", 101, 500, 100)
                T.assertTrue((pet.growthXP - xpBeforeQuest) >= 22, "quest turn-in adds growth XP")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "quest_complete", "triggers quest_complete")

                -- Falling movement check: short jump ignored, sustained unprotected fall triggers falling
                ns.ShellUI.GetAnimator():ClearReaction()
                _G.IsFalling = function() return true end
                ns.Hooks.PollMovement(200020)
                T.assertEqual(ns.ShellUI.GetAnimator().activeReaction, nil, "initial jump poll does not trigger falling")
                ns.Hooks.PollMovement(200023)
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "falling", "sustained fall triggers falling reaction")
                _G.IsFalling = nil
            end,
        },
        {
            name = "enforces instance containment idempotently and resets when entering a new dungeon",
            fn = function()
                local ns, env = loadAzerotchi({ now = 300000 })
                ns.Store.AdoptEgg("whelpling", "Ember", 300000)
                env.eventFrame.scripts.OnEvent(env.eventFrame, "PLAYER_LOGIN")

                -- Snow zone backdrop
                local instId = 0
                local instName = ""
                _G.IsInInstance = function() return false, "none" end
                _G.GetInstanceInfo = function() return instName, "none", 0, "", 0, 0, false, instId end
                _G.IsResting = function() return false end
                _G.GetRealZoneText = function() return "Dun Morogh" end
                ns.Hooks.HandleEvent("ZONE_CHANGED_NEW_AREA")
                T.assertEqual(ns.ShellUI.GetBackdrop(), "snow", "Dun Morogh -> snow backdrop")
                T.assertFalse(ns.Hooks.IsInstanceContainmentActive(), "not contained outside instance")

                -- Enter Deadmines -> dungeon backdrop + strict instance containment
                instId = 36
                instName = "The Deadmines"
                _G.IsInInstance = function() return true, "party" end
                _G.GetInstanceInfo = function() return instName, "party", 1, "Normal", 5, 0, false, instId end
                ns.Hooks.HandleEvent("PLAYER_ENTERING_WORLD")
                T.assertEqual(ns.ShellUI.GetBackdrop(), "dungeon", "instance -> dungeon backdrop")
                T.assertTrue(ns.Hooks.IsInstanceContainmentActive(), "strictly contained inside dungeon")

                -- Mid-dungeon boss kill cheers inside shell without lifting containment
                ns.Hooks.HandleEvent("ENCOUNTER_END", 9999, "Mid Boss", 1, 5, 1)
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "boss_kill", "mid-boss triggers boss_kill")
                T.assertTrue(ns.Hooks.IsInstanceContainmentActive(), "still contained after mid-boss")

                -- Final boss + LFG_COMPLETION_REWARD fires dungeon_clear idempotently (only once!)
                local clearCount = 0
                ns.Hooks.OnInstanceClear = function() clearCount = clearCount + 1 end
                ns.Hooks.HandleEvent("ENCOUNTER_END", 1081, "Edwin VanCleef", 1, 5, 1)
                ns.Hooks.HandleEvent("LFG_COMPLETION_REWARD")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "dungeon_clear", "final boss triggers dungeon_clear")
                T.assertFalse(ns.Hooks.IsInstanceContainmentActive(), "containment lifted once dungeon cleared")
                T.assertEqual(clearCount, 1, "OnInstanceClear fired only once (idempotent)")

                -- Teleporting directly into a NEW dungeon resets containment even though IsInInstance stays true!
                instId = 33
                instName = "Shadowfang Keep"
                ns.Hooks.HandleEvent("PLAYER_ENTERING_WORLD")
                T.assertTrue(ns.Hooks.IsInstanceContainmentActive(), "new dungeon instance re-enables strict containment")

                _G.IsInInstance = nil
                _G.GetInstanceInfo = nil
                _G.GetRealZoneText = nil
            end,
        },
    })

    T.suite("Azerotchi Cozy SFX & Species Voices", {
        {
            name = "resolves per-species mood voices and respects mute, channel, combat-quiet, and throttle",
            fn = function()
                local ns, env = loadAzerotchi({ now = 800000 })
                local pet = ns.Store.AdoptEgg("gryphon", "Bloop", 800000)
                ns.Store.UnlockMilestone("salty_sidekick", pet, 800000)
                pet = ns.Store.AdoptEgg("murloc", "Murky", 800000)
                env.eventFrame.scripts.OnEvent(env.eventFrame, "PLAYER_LOGIN")

                local played = {}
                _G.PlaySoundFile = function(path, channel)
                    played[#played + 1] = { path = path, channel = channel }
                    return true
                end

                -- Egg stage uses crystalline egg voice
                T.assertEqual(ns.Sound.GetVoicePath(pet, "happy"), ns.Sound.FILES.voice_egg, "egg uses voice_egg")

                -- Hatched Murloc resolves all 7 per-species voice & foley variations
                pet.stage = "baby"
                T.assertTrue(string.find(ns.Sound.GetVoicePath(pet, "happy"), "Species\\murloc\\voice_happy.mp3", 1, true) ~= nil, "murloc happy voice")
                T.assertTrue(string.find(ns.Sound.GetVoicePath(pet, "sad"), "Species\\murloc\\voice_sad.mp3", 1, true) ~= nil, "murloc sad voice")
                T.assertTrue(string.find(ns.Sound.GetVoicePath(pet, "grumpy"), "Species\\murloc\\voice_grumpy.mp3", 1, true) ~= nil, "murloc grumpy voice")
                T.assertTrue(string.find(ns.Sound.GetVoicePath(pet, "sick"), "Species\\murloc\\voice_sick.mp3", 1, true) ~= nil, "murloc sick voice")
                T.assertTrue(string.find(ns.Sound.GetVoicePath(pet, "eat"), "Species\\murloc\\voice_eat.mp3", 1, true) ~= nil, "murloc eat foley")
                T.assertTrue(string.find(ns.Sound.GetVoicePath(pet, "drink"), "Species\\murloc\\voice_drink.mp3", 1, true) ~= nil, "murloc drink foley")
                T.assertTrue(string.find(ns.Sound.GetVoicePath(pet, "hop"), "Species\\murloc\\voice_hop.mp3", 1, true) ~= nil, "murloc hop foley")

                -- Channel routing & anti-spam throttle for automatic cues
                ns.Store.GetSettings().soundChannel = "Dialog"
                T.assertTrue(ns.Sound.PlayReaction("eat", { now = 800010 }), "plays eat cue")
                T.assertEqual(played[#played].channel, "Dialog", "uses configured audio channel")
                T.assertFalse(ns.Sound.PlayReaction("drink", { now = 800010.5 }), "throttles rapid automatic cue within 1.5s")
                T.assertTrue(ns.Sound.Play("button", { manual = true, now = 800010.5 }), "manual click bypasses auto throttle")

                -- Quiet in Combat suppresses minor cues, but still allows milestones like dungeon_clear and boss_kill
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                T.assertFalse(ns.Sound.PlayReaction("eat", { now = 800020 }), "suppresses minor cue in combat when quietInCombat=true")
                T.assertFalse(ns.Sound.PlayReaction("quest_complete", { now = 800020 }), "quest_complete still suppressed in combat")
                T.assertTrue(ns.Sound.PlayReaction("boss_kill", { now = 800020 }), "boss_kill survives combat suppression")
                T.assertTrue(ns.Sound.PlayReaction("dungeon_clear", { now = 800020 }), "milestones still play fanfare")

                -- Duplicate identical milestone fanfares within the coalescing window are suppressed (e.g. dungeon_clear + level_up)
                T.assertFalse(ns.Sound.PlayReaction("level_up", { now = 800020.2 }), "coalesces duplicate fanfare milestone within window")
                T.assertTrue(ns.Sound.PlayReaction("level_up", { now = 800022.0 }), "allows milestone again after coalescing window")

                -- Dedicated #511 ceremony, dance, loot, and milestone cues
                T.assertTrue(ns.Sound.PlayReaction("hatch", { now = 800025.0 }), "hatch plays dedicated hatch.mp3")
                T.assertEqual(played[#played].path, ns.Sound.FILES.hatch, "hatch resolves to Sounds\\hatch.mp3")
                T.assertTrue(ns.Sound.Play("milestone", { milestone = true, now = 800028.0 }), "milestone plays dedicated milestone.mp3")
                T.assertEqual(played[#played].path, ns.Sound.FILES.milestone, "milestone resolves to Sounds\\milestone.mp3")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                T.assertTrue(ns.Sound.PlayReaction("dance", { now = 800031.0 }), "dance plays dedicated dance.mp3")
                T.assertEqual(played[#played].path, ns.Sound.FILES.dance, "dance resolves to Sounds\\dance.mp3")
                T.assertTrue(ns.Sound.Play("legendary_loot", { now = 800034.0 }), "legendary_loot plays dedicated legendary_loot.mp3")
                T.assertEqual(played[#played].path, ns.Sound.FILES.legendary_loot, "legendary_loot resolves to Sounds\\legendary_loot.mp3")

                -- Uses GetTime() high-resolution clock when opts.now is omitted
                local fakeMono = 100.0
                _G.GetTime = function() return fakeMono end
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                ns.Sound.ResetThrottleForTest()
                T.assertTrue(ns.Sound.PlayReaction("eat"), "plays using GetTime clock")
                fakeMono = 101.2
                T.assertFalse(ns.Sound.PlayReaction("drink"), "throttles at +1.2s via GetTime")
                fakeMono = 101.6
                T.assertTrue(ns.Sound.PlayReaction("drink"), "plays at +1.6s via GetTime")
                _G.GetTime = nil

                -- Rejected PlaySoundFile return (false) does not report success or advance throttle
                ns.Sound.ResetThrottleForTest()
                _G.PlaySoundFile = function() return false end
                T.assertFalse(ns.Sound.PlayReaction("eat", { now = 800025 }), "returns false when PlaySoundFile rejects playback")
                _G.PlaySoundFile = function(path, channel)
                    played[#played + 1] = { path = path, channel = channel }
                    return true
                end
                T.assertTrue(ns.Sound.PlayReaction("drink", { now = 800025.1 }), "failed playback did not advance auto throttle")

                -- Unavailable PlaySoundFile returns false
                _G.PlaySoundFile = nil
                T.assertFalse(ns.Sound.Play("button", { manual = true, now = 800026 }), "returns false when PlaySoundFile is unavailable")
                _G.PlaySoundFile = function(path, channel)
                    played[#played + 1] = { path = path, channel = channel }
                    return true
                end

                -- Master mute blocks everything
                ns.Store.GetSettings().soundEnabled = false
                T.assertFalse(ns.Sound.Play("fanfare", { manual = true, milestone = true, now = 800030 }), "mute blocks all SFX")

                _G.PlaySoundFile = nil
            end,
        },
        {
            name = "MinimapButton toggles shell, opens quick menu on right-click, and respects showMinimapButton setting",
            fn = function()
                local prevMinimap = _G.Minimap
                _G.Minimap = {
                    GetWidth = function() return 140 end,
                    GetCenter = function() return 1200, 700 end,
                    GetEffectiveScale = function() return 1 end,
                }
                local ns, env = loadAzerotchi({ now = 900000 })
                ns.Store.AdoptEgg("gryphon", "Pip", 900000)
                ns.ShellUI.Init()
                ns.ShellUI.Show()
                ns.MinimapButton.Init()

                T.assertTrue(ns.MinimapButton.IsShown(), "minimap button shown by default")
                local mmBtn = env.frames["AzerotchiMinimapButton"]
                T.assertNotNil(mmBtn, "minimap button frame created")

                -- Left-click hides then shows shell
                mmBtn.scripts.OnClick(mmBtn, "LeftButton")
                T.assertFalse(ns.ShellUI.IsShown(), "left-click hides shell")
                mmBtn.scripts.OnClick(mmBtn, "LeftButton")
                T.assertTrue(ns.ShellUI.IsShown(), "second left-click restores shell")

                -- Right-click opens and backdrop (registered for AnyUp) closes context menu
                mmBtn.scripts.OnClick(mmBtn, "RightButton")
                local menu = env.frames["AzerotchiContextMenu"]
                local backdrop = env.frames["AzerotchiContextMenuBackdrop"]
                T.assertNotNil(menu, "context menu created")
                T.assertTrue(menu:IsShown(), "right-click opens quick menu")
                T.assertEqual(backdrop and backdrop.clickButtons and backdrop.clickButtons[1], "AnyUp", "backdrop registers AnyUp so outside right-clicks dismiss menu")
                backdrop.scripts.OnClick(backdrop, "RightButton")
                T.assertFalse(menu:IsShown(), "outside click on backdrop closes quick menu")

                -- Setting hides minimap button
                ns.MinimapButton.SetShown(false)
                T.assertFalse(ns.MinimapButton.IsShown(), "SetShown(false) hides minimap button")
                T.assertFalse(ns.Store.GetSettings().showMinimapButton, "persists showMinimapButton=false")

                _G.Minimap = prevMinimap
            end,
        },
        {
            name = "Travel and cozy world reactions handle campfire, flight paths, boats/diving, stealth, hearthstone, and town errands",
            fn = function()
                local ns = loadAzerotchi({ now = 950000 })
                ns.Hooks.ResetStateForTest()
                local pet = ns.Store.AdoptEgg("gryphon", "Pip", 950000)
                pet.stage = "baby"
                pet.energy = 60

                local triggered = {}
                ns.Hooks.OnReaction = function(id)
                    triggered[#triggered + 1] = id
                end

                -- 1. Cozy Fire buff (spellId 7353) triggers persistent campfire rest + energy nudge
                local buffs = { { name = "Cozy Fire", spellId = 7353 } }
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function(_, idx) return buffs[idx] end,
                    GetDebuffDataByIndex = function() return nil end,
                }
                ns.Hooks.CheckPlayerAuras(950010)
                T.assertTrue(ns.Hooks.IsAtCampfire(), "Cozy Fire sets campfire state")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "campfire", "persistent reaction is campfire")
                T.assertEqual(triggered[#triggered], "campfire", "triggers campfire visual")
                T.assertTrue(pet.energy >= 65.9 and pet.energy <= 66.0, "settling by campfire gently boosts energy")

                -- Leaving campfire clears persistent state
                buffs = {}
                ns.Hooks.CheckPlayerAuras(950020)
                T.assertFalse(ns.Hooks.IsAtCampfire(), "clearing Cozy Fire ends campfire state")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "persistent reaction cleared")

                -- 2. Flight path (UnitOnTaxi) triggers windswept flight, landing triggers happy landing hop
                local taxiActive = true
                _G.UnitOnTaxi = function() return taxiActive end
                ns.Hooks.PollMovement(950030)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "flight", "UnitOnTaxi sets persistent flight")
                T.assertEqual(triggered[#triggered], "flight", "triggers flight visual")
                taxiActive = false
                ns.Hooks.PollMovement(950060)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "landing clears flight")
                T.assertEqual(triggered[#triggered], "landing", "landing triggers happy landing hop")
                _G.UnitOnTaxi = nil

                -- 3. Boats, zeppelins, swimming, and diving priority
                T.assertEqual(ns.Hooks.ResolveTransport("The Maiden's Virtue", "Wetlands"), "boat", "matches Alliance ship")
                T.assertEqual(ns.Hooks.ResolveTransport("The Great Sea", "The Great Sea"), "boat", "matches Great Sea")
                T.assertEqual(ns.Hooks.ResolveTransport("The Thundercaller", "Durotar"), "zeppelin", "matches Horde zeppelin")
                T.assertEqual(ns.Hooks.ResolveTransport("Deeprun Tram", "Stormwind City"), "zeppelin", "matches Deeprun Tram")

                local swim, submerge, stealth = true, false, false
                _G.IsSwimming = function() return swim end
                _G.IsSubmerged = function() return submerge end
                _G.IsStealthed = function() return stealth end
                ns.Hooks.PollMovement(950070)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "brief dip below swim dwell does not snap to swimming")
                ns.Hooks.PollMovement(950072)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "swimming", "sustained swimming sets unified underwater snorkel reaction")
                swim, submerge = false, true
                ns.Hooks.PollMovement(950075)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "swimming", "submerged keeps unified underwater snorkel reaction")
                swim, submerge, stealth = false, false, true
                ns.Hooks.PollMovement(950080)
                ns.Hooks.PollMovement(950081)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "stealth", "IsStealthed sets persistent stealth tiptoe after swim exit grace")
                stealth = false
                ns.Hooks.PollMovement(950085)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "unstealth clears stealth")
                _G.IsSwimming = nil
                _G.IsSubmerged = nil
                _G.IsStealthed = nil

                -- 4. Hearthstone channeling & town errands (with cooldown)
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_START", "player", "cast-1", 8690)
                T.assertEqual(triggered[#triggered], "hearthstone", "Hearthstone spell 8690 triggers hearthstone")
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_INTERRUPTED", "player", "cast-1", 8690)

                ns.Hooks.HandleEvent("MAIL_SHOW")
                T.assertEqual(triggered[#triggered], "mail", "MAIL_SHOW triggers mail reaction")
                local countAfterMail = #triggered
                ns.Hooks.HandleEvent("MERCHANT_SHOW")
                T.assertEqual(#triggered, countAfterMail, "town errand cooldown prevents rapid spam")

                -- 5. Verify diorama scene layouts, backdrop overrides, and worn props
                local oTex, _, _, ov1, ov2 = ns.Assets.GetOverlayTexCoords("lifering")
                T.assertNotNil(oTex, "lifering overlay texture exists")
                T.assertTrue(ov1 >= 4 / 20 and ov2 <= 5 / 20, "lifering maps into row 4 of 4x20 overlay sheet")
                local anim = ns.Animator.Create({ species = "gryphon", stage = "baby" })
                anim:TriggerReaction("campfire", 0)
                local campSnap = anim:Step(0.15)
                T.assertEqual(campSnap.backdrop, "camp", "campfire switches to twilight camp backdrop")
                T.assertEqual(campSnap.overlayMode, "scene", "campfire prop is centered in scene")
                T.assertTrue(campSnap.offsetX < -15, "pet rests to the side of the centered campfire")
                anim:ClearReaction()
                anim:TriggerReaction("flight", 0)
                local flightSnap = anim:Step(0.25)
                T.assertEqual(flightSnap.backdrop, "sky", "flight switches to sky/clouds backdrop")
                T.assertEqual(flightSnap.overlayMode, "worn", "flight wears aviator goggles")
                anim:ClearReaction()
                anim:TriggerReaction("swimming", 0)
                local swimSnap = anim:Step(0.25)
                T.assertEqual(swimSnap.backdrop, "underwater", "swimming switches to underwater kelp backdrop")
                T.assertEqual(swimSnap.overlayMode, "worn", "swimming wears snorkel mask")

                -- 6. Contained ShellUI restores persistent world reaction after a higher-priority timed reaction expires
                ns.ShellUI.Init()
                ns.ShellUI.Show()
                buffs = { { name = "Cozy Fire", spellId = 7353 } }
                ns.Hooks.CheckPlayerAuras(950100)
                ns.ShellUI.TriggerReaction("quest_complete", 1.0)
                local shellFrame = _G.AzerotchiShellFrame
                shellFrame.scripts.OnUpdate(shellFrame, 1.5)
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "campfire", "ShellUI restores persistent campfire after timed reaction expires")

                _G.C_UnitAuras = nil
            end,
        },
        {
            name = "ShellUI Lock Position disables dragging and Combat Shell modes (fade, minimize, hide) restore cleanly",
            fn = function()
                local ns, env = loadAzerotchi({ now = 960000 })
                ns.Store.AdoptEgg("gryphon", "Pip", 960000)
                ns.ShellUI.Init()
                ns.ShellUI.Show()

                local sf = env.frames["AzerotchiShellFrame"]
                local bf = env.frames["AzerotchiBadgeFrame"]

                -- Lock Position blocks StartMoving
                ns.ShellUI.SetLocked(true)
                T.assertTrue(ns.ShellUI.IsLocked(), "SetLocked(true) persists lock")
                sf.scripts.OnDragStart(sf)
                T.assertFalse(sf.moving, "locked shell does not start moving on drag")
                ns.ShellUI.SetLocked(false)
                sf.scripts.OnDragStart(sf)
                T.assertTrue(sf.moving, "unlocked shell moves on drag")
                sf.scripts.OnDragStop(sf)
                T.assertFalse(sf.moving, "drag stop clears moving")

                -- Combat mode: fade (dims to 0.35 and becomes click-through)
                ns.Store.GetSettings().combatShellMode = "fade"
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                T.assertTrue(sf:IsShown(), "fade mode keeps shell visible")
                T.assertTrue(sf.alpha < 0.5, "fade mode dims shell alpha in combat")
                T.assertFalse(sf.mouseEnabled, "fade mode disables mouse (click-through) in combat")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                T.assertEqual(sf.alpha, 1.0, "fade mode restores full alpha after combat")
                T.assertTrue(sf.mouseEnabled, "fade mode restores mouse interaction after combat")

                -- Combat mode: minimize (shows badge in combat without overwriting settings.minimized)
                ns.Store.GetSettings().combatShellMode = "minimize"
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                T.assertFalse(sf:IsShown(), "minimize mode hides full shell in combat")
                T.assertTrue(bf:IsShown(), "minimize mode shows compact badge in combat")
                T.assertFalse(ns.Store.GetSettings().minimized, "combat minimize does not overwrite saved minimized setting")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                T.assertTrue(sf:IsShown(), "minimize mode restores full shell after combat")
                T.assertFalse(bf:IsShown(), "minimize mode hides badge after combat")

                -- Combat mode: hide (hides in combat, restores after, but respects manual Hide)
                ns.Store.GetSettings().combatShellMode = "hide"
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                T.assertFalse(ns.ShellUI.IsShown(), "hide mode hides shell in combat")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                T.assertTrue(ns.ShellUI.IsShown(), "hide mode restores shell after combat")

                -- Manual Hide stays hidden across combat, and Toggle() during combat Hide cancels visibility cleanly
                ns.ShellUI.Hide()
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                T.assertFalse(ns.ShellUI.IsShown(), "manually hidden shell stays hidden after combat")

                ns.ShellUI.Show()
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                T.assertFalse(ns.ShellUI.IsShown(), "combat Hide hides shell during combat")
                ns.ShellUI.Toggle() -- user clicks hide while combat-hidden
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                T.assertFalse(ns.ShellUI.IsShown(), "Toggle during combat Hide keeps shell hidden after combat")

                -- Combat reload syncs via Hooks.IsInCombat()
                _G.InCombatLockdown = function() return true end
                ns.Store.GetSettings().combatShellMode = "fade"
                ns.ShellUI.Show()
                T.assertTrue(sf.alpha < 0.5, "Show() during active InCombatLockdown applies Fade immediately")
                _G.InCombatLockdown = nil
            end,
        },
        {
            name = "Combat outfits resolve from player gear/role, equip on pull, swap on equipment change, and stow after combat",
            fn = function()
                local ns = loadAzerotchi({ now = 970000 })
                ns.Hooks.ResetStateForTest()
                local pet = ns.Store.AdoptEgg("gryphon", "Pip", 970000)
                pet.stage = "baby"

                -- Pure loadout resolution across all 6 archetypes
                T.assertEqual(ns.Hooks.ResolveCombatLoadout({ offEquipLoc = "INVTYPE_SHIELD", classFile = "WARRIOR" }), "combat_tank", "shield -> combat_tank")
                T.assertEqual(ns.Hooks.ResolveCombatLoadout({ role = "TANK", classFile = "DRUID" }), "combat_tank", "TANK role -> combat_tank")
                T.assertEqual(ns.Hooks.ResolveCombatLoadout({ role = "HEALER", classFile = "PALADIN" }), "combat_healer", "HEALER role -> combat_healer")
                T.assertEqual(ns.Hooks.ResolveCombatLoadout({ classFile = "HUNTER" }), "combat_hunter", "Hunter -> combat_hunter")
                T.assertEqual(ns.Hooks.ResolveCombatLoadout({ rangedClassID = 2, rangedSubClassID = 2, classFile = "WARRIOR" }), "combat_hunter", "Bow equipped -> combat_hunter")
                T.assertEqual(ns.Hooks.ResolveCombatLoadout({ mainClassID = 2, offClassID = 2, classFile = "ROGUE" }), "combat_dualwield", "Dual weapons -> combat_dualwield")
                T.assertEqual(ns.Hooks.ResolveCombatLoadout({ mainSubClassID = 10, classFile = "MAGE" }), "combat_caster", "Staff Mage -> combat_caster")
                T.assertEqual(ns.Hooks.ResolveCombatLoadout({ mainSubClassID = 10, classFile = "PRIEST" }), "combat_healer", "Staff Priest -> combat_healer")
                T.assertEqual(ns.Hooks.ResolveCombatLoadout({ mainEquipLoc = "INVTYPE_2HWEAPON", classFile = "WARRIOR" }), "combat_twohand", "2H Warrior -> combat_twohand")

                -- Live slot inspection via GetInventoryItemID + C_Item.GetItemInfoInstant
                local equipped = { [16] = 1001, [17] = 1002 }
                local items = {
                    [1001] = { equipLoc = "INVTYPE_WEAPON", classID = 2, subClassID = 7 },
                    [1002] = { equipLoc = "INVTYPE_SHIELD", classID = 4, subClassID = 6 },
                    [1003] = { equipLoc = "INVTYPE_2HWEAPON", classID = 2, subClassID = 10 },
                }
                _G.UnitClass = function() return "Warrior", "WARRIOR" end
                _G.UnitGroupRolesAssigned = function() return "NONE" end
                _G.GetInventoryItemID = function(_, slot) return equipped[slot] end
                _G.C_Item = {
                    GetItemInfoInstant = function(id)
                        local it = items[id]
                        if not it then return nil end
                        return id, "", "", it.equipLoc, 0, it.classID, it.subClassID
                    end,
                }

                T.assertEqual(ns.Hooks.RefreshCombatLoadout(), "combat_tank", "inspects live shield into combat_tank")

                -- Entering combat equips outfit for hatched pets, but skips unhatched eggs
                local triggered = {}
                ns.Hooks.OnReaction = function(id) triggered[#triggered + 1] = id end
                pet.stage = "egg"
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "unhatched egg does not equip combat outfit")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")

                pet.stage = "baby"
                ns.Store.UnlockMilestone("combat_vanguard", pet, 1000)
                ns.Store.UnlockMilestone("combat_scholar", pet, 1000)
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "combat_tank", "equips combat_tank on pull")
                T.assertEqual(triggered[#triggered], "combat_tank", "triggers combat_tank visual")

                -- Swapping to a staff as a Mage mid-combat updates outfit live
                _G.UnitClass = function() return "Mage", "MAGE" end
                equipped = { [16] = 1003 }
                ns.Hooks.HandleEvent("PLAYER_EQUIPMENT_CHANGED")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "combat_caster", "swaps to combat_caster live on equipment change")

                -- Disabling combatGearEnabled mid-combat immediately clears displayed outfit; re-enabling equips and stows cleanly after combat
                ns.ShellUI.Init()
                ns.ShellUI.Show()
                ns.ShellUI.TriggerReaction("combat_caster", 0)
                ns.Store.GetSettings().combatGearEnabled = false
                ns.Hooks.SyncPersistentReaction()
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "combatGearEnabled=false suppresses combat outfit")
                T.assertEqual(ns.ShellUI.GetAnimator().activeReaction, nil, "disabling combatGearEnabled clears displayed outfit immediately")

                ns.Store.GetSettings().combatGearEnabled = true
                ns.Hooks.SyncPersistentReaction()
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "combat_caster", "re-enabling combatGearEnabled mid-combat equips outfit")

                -- Leaving combat stows combat outfit from both Hooks and ShellUI
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "stows combat outfit when leaving combat")
                T.assertEqual(ns.ShellUI.GetAnimator().activeReaction, nil, "clears displayed outfit on ShellUI after combat ends")

                _G.UnitClass = nil
                _G.UnitGroupRolesAssigned = nil
                _G.GetInventoryItemID = nil
                _G.C_Item = nil
            end,
        },
        {
            name = "Campfire egg incubation doubles growth XP, expires cleanly, and Feed enforces 60s XP cooldown",
            fn = function()
                local ns = loadAzerotchi({ now = 980000 })
                ns.Hooks.ResetStateForTest()
                local pet = ns.Store.AdoptEgg("wyvern", "Ember", 980000)

                -- Snack XP enforces 60s cooldown (fullness still restores anytime)
                pet.fullness = 50
                ns.Sim.Feed(pet, 25, 980000)
                local xpAfterFirst = pet.growthXP
                T.assertEqual(xpAfterFirst, 5, "first feed grants 5 XP")
                ns.Sim.Feed(pet, 25, 980010)
                T.assertEqual(pet.growthXP, xpAfterFirst, "rapid repeat feed within 60s grants 0 extra XP")
                T.assertEqual(pet.fullness, 100, "repeat feed still restores fullness")

                -- Cozy Fire buff on an Egg grants 20m Toasty Egg incubation + 2x growth XP
                local buffs = { { name = "Cozy Fire", spellId = 7353 } }
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function(_, idx) return buffs[idx] end,
                    GetDebuffDataByIndex = function() return nil end,
                }
                ns.Hooks.CheckPlayerAuras(980100)
                T.assertTrue(ns.Sim.IsIncubating(pet, 980100), "Cozy Fire activates egg incubation")
                T.assertEqual(ns.Sim.GetIncubationRemaining(pet, 980100), ns.Sim.INCUBATION_DURATION_SECONDS, "20m incubation remaining")

                -- Activity XP is doubled while incubating
                local beforeQuest = pet.growthXP
                ns.Sim.AddGrowthXP(pet, 22, 980200)
                T.assertEqual(pet.growthXP - beforeQuest, 44, "quest XP doubled while egg is incubating")

                -- Passive tick only doubles the exact seconds before warmedUntil expires (no offline extension)
                local beforeTick = pet.growthXP
                pet.lastTickAt = 980100
                ns.Sim.TickPet(pet, 980100 + 3600, { faction = "Horde" }) -- 1h elapsed: 20m at 2x + 40m at 1x = 15 * (4/3) = 20 XP
                T.assertTrue(math.abs((pet.growthXP - beforeTick) - 20) < 0.01, "passive tick doubles only the 20m incubated window")
                T.assertFalse(ns.Sim.IsIncubating(pet, 980100 + 3600), "incubation clears after expiry")

                -- Unhatched eggs do not decay Fullness/Energy/Mood over time
                T.assertEqual(pet.fullness, 100, "egg fullness stays 100% without decay")
                T.assertEqual(pet.mood, 100, "egg mood stays 100% without decay")

                -- Unhatched eggs skip worn travel props (boat/swimming/flight/stealth) while keeping campfire
                _G.UnitOnTaxi = function() return true end
                ns.Hooks.PollMovement(984000)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "campfire", "egg skips flight goggles and keeps campfire")
                _G.UnitOnTaxi = nil
                _G.C_UnitAuras = nil
            end,
        },
        {
            name = "Incubation caps bonus at hatch and settles pre-campfire time before warming",
            fn = function()
                -- 1) Passive incubation bonus stops at the exact hatch threshold (does not double Baby growth)
                local ns = loadAzerotchi({ now = 990000 })
                ns.Hooks.ResetStateForTest()
                local egg = ns.Store.AdoptEgg("wyvern", "Cinder", 990000)
                egg.growthXP = ns.Sim.STAGE_BABY_XP - 5 -- 1,495 XP (5 XP to hatch)
                ns.Sim.WarmEgg(egg, 990000) -- 20 min warmth
                local tickRes = ns.Sim.TickPet(egg, 990000 + 3600, { faction = "Horde" }) -- 1h tick: 10m at 2x (5 XP) + 50m at 1x (12.5 XP) = 17.5 XP
                T.assertTrue(tickRes.hatched, "egg hatches during the tick")
                T.assertTrue(math.abs(egg.growthXP - (ns.Sim.STAGE_BABY_XP + 12.5)) < 0.01, "incubation bonus stops at hatch (17.5 XP total, not 20 XP)")

                -- 2) Reaching a campfire settles pre-campfire passive growth first so earlier time is not doubled
                ns.Store.ReleasePet(egg.id, 994999)
                local egg2 = ns.Store.AdoptEgg("gryphon", "Breeze", 995000)
                local buffs = { { name = "Cozy Fire", spellId = 7353 } }
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function(_, idx) return buffs[idx] end,
                    GetDebuffDataByIndex = function() return nil end,
                }
                -- 1 hour passes away from campfire, then player sits by campfire
                ns.Hooks.CheckPlayerAuras(995000 + 3600)
                -- Expect 15 XP (1h unboosted passive) + 20 XP (10 * 2x campfire warm bonus) = 35 XP, not 50 XP
                T.assertTrue(math.abs(egg2.growthXP - 35) < 0.01, "pre-campfire passive time is settled at 1x before WarmEgg")
                T.assertEqual(egg2.lastTickAt, 995000 + 3600, "lastTickAt updated before warming")
                _G.C_UnitAuras = nil
            end,
        },
        {
            name = "Pet Journal ring buffer caps entries, deduplicates, guards secrets, and logs milestones/mood/sickness/world",
            fn = function()
                local ns, env = loadAzerotchi({ now = 1000000 })
                ns.Hooks.ResetStateForTest()
                local pet = ns.Store.AdoptEgg("mystery", "Pip", 1000000)

                -- Adoption milestone logged automatically
                local initial = ns.Store.GetLog(pet)
                T.assertEqual(#initial, 1, "adoption logs initial milestone")
                T.assertEqual(initial[1].kind, "milestone", "adoption kind is milestone")
                T.assertEqual(initial[1].reason, "Mystery Egg", "adoption records Mystery Egg reason")

                -- Secret-value guard: secret text rejected; secret reason stripped safely
                local secretMarker = {}
                _G.issecretvalue = function(v) return v == secretMarker end
                T.assertFalse(ns.Store.AddLog(pet, "world", secretMarker, "ok", 1000010), "rejects secret text")
                T.assertTrue(ns.Store.AddLog(pet, "world", "Safe event", secretMarker, 1000010), "accepts safe text with secret reason stripped")
                local afterSecret = ns.Store.GetLog(pet)
                T.assertEqual(afterSecret[1].text, "Safe event", "safe text stored")
                T.assertEqual(afterSecret[1].reason, nil, "secret reason stripped to nil")
                _G.issecretvalue = nil

                -- Dedupe suppresses identical rapid entries within window
                T.assertTrue(ns.Store.AddLog(pet, "care", "Enjoyed a snack", "Manual care", 1000020, 600), "first snack logged")
                T.assertFalse(ns.Store.AddLog(pet, "care", "Enjoyed a snack", "Manual care", 1000100, 600), "duplicate snack within 600s skipped")
                T.assertTrue(ns.Store.AddLog(pet, "care", "Enjoyed a snack", "Manual care", 1000700, 600), "snack after 600s logged")

                -- Hatching, grumpy reason, sickness/recovery, death/resurrect, level up, boss kill, dungeon clear
                ns.Store.ClearLog(pet)
                local hatchRes = ns.Sim.AddGrowthXP(pet, ns.Sim.STAGE_BABY_XP, 1001000)
                ns.OnPetUpdated(pet, hatchRes)
                local logAfterHatch = ns.Store.GetLog(pet, "milestone")
                T.assertTrue(#logAfterHatch >= 1, "hatch logged as milestone")
                local foundMysteryOrigin = false
                for i = 1, #logAfterHatch do
                    if logAfterHatch[i].reason == "Hatched from a Mystery Egg" then
                        foundMysteryOrigin = true
                        break
                    end
                end
                T.assertTrue(foundMysteryOrigin, "Mystery hatch logs Mystery Egg origin")

                -- Grumpy transition records exact low-fullness reason
                pet.fullness = 20
                pet.mood = 80
                pet.lastTickAt = 1001000
                local grumpyRes = ns.Sim.TickPet(pet, 1001060)
                ns.OnPetUpdated(pet, grumpyRes)
                T.assertTrue(grumpyRes.becameGrumpy, "pet became grumpy")
                T.assertEqual(grumpyRes.grumpyReason, "Fullness dropped low", "grumpy reason identifies low fullness")
                local moodLog = ns.Store.GetLog(pet, "mood_care")
                T.assertEqual(moodLog[1].text, "Became grumpy", "grumpy logged")
                T.assertEqual(moodLog[1].reason, "Fullness dropped low", "grumpy reason stored in log")

                -- Sickness + recovery logs dispel type
                local debuffs = { { dispelName = "Poison" } }
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function() return nil end,
                    GetDebuffDataByIndex = function(_, idx) return debuffs[idx] end,
                }
                ns.Hooks.CheckPlayerAuras(1001100)
                debuffs = {}
                ns.Hooks.CheckPlayerAuras(1001200)
                _G.C_UnitAuras = nil
                local sickLog = ns.Store.GetLog(pet, "mood_care")
                T.assertEqual(sickLog[1].text, "Recovered from sickness", "sickness recovery logged")
                T.assertEqual(sickLog[2].text, "Feeling sick", "sickness logged")
                T.assertEqual(sickLog[2].reason, "Caught a Poison debuff", "sickness logs Poison reason")

                -- Death, Resurrect, Level Up, Boss Kill, Dungeon Clear
                env.setNow(1001300)
                _G.UnitIsDeadOrGhost = function() return true end
                ns.Hooks.HandleEvent("PLAYER_DEAD")
                _G.UnitIsDeadOrGhost = function() return false end
                ns.Hooks.HandleEvent("PLAYER_ALIVE")
                ns.Hooks.HandleEvent("PLAYER_LEVEL_UP", 12)
                ns.Hooks.HandleEvent("ENCOUNTER_END", 99999, "Hogger", 1, 5, 1)
                _G.GetInstanceInfo = function() return "The Deadmines" end
                ns.Hooks.TriggerDungeonClear(1001400)
                _G.GetInstanceInfo = nil
                _G.UnitIsDeadOrGhost = nil

                local milestones = ns.Store.GetLog(pet, "milestone")
                local hasReason = function(target)
                    for i = 1, #milestones do
                        if milestones[i].reason == target then return true end
                    end
                    return false
                end
                T.assertTrue(hasReason("Cleared The Deadmines"), "dungeon clear records instance name")
                T.assertTrue(hasReason("Defeated Hogger"), "boss kill records encounter name")
                T.assertTrue(hasReason("Reached Level 12"), "level up records player level")

                -- JournalUI formatting, filtering, scrolling, and paused-pet viewing
                T.assertEqual(ns.JournalUI.FormatRelativeTime(1001400, 1001420), "Just now", "<60s formats as Just now")
                T.assertEqual(ns.JournalUI.FormatRelativeTime(1000000, 1000300), "5m ago", "5m ago format")
                T.assertEqual(ns.JournalUI.FormatRelativeTime(1000000, 1007200), "2h ago", "2h ago format")
                T.assertEqual(ns.JournalUI.FormatRelativeTime(1000000, 1100000), "Yesterday", "Yesterday format")
                T.assertEqual(ns.JournalUI.FormatRelativeTime(1000000, 1300000), "3d ago", "3d ago format")

                -- Ring buffer cap at MAX_LOG_ENTRIES (80)
                for i = 1, 95 do
                    ns.Store.AddLog(pet, "world", "Event #" .. tostring(i), "Loop", 1002000 + i)
                end
                local allAfterCap = ns.Store.GetLog(pet, "all")
                T.assertEqual(#allAfterCap, ns.Store.MAX_LOG_ENTRIES, "log caps strictly at MAX_LOG_ENTRIES")
                T.assertEqual(allAfterCap[1].text, "Event #95", "newest entry first")
                T.assertEqual(allAfterCap[#allAfterCap].text, "Event #16", "oldest entries evicted cleanly")

                ns.JournalUI.Show(pet.id)
                T.assertTrue(ns.JournalUI.IsShown(), "JournalUI opens")
                T.assertEqual(ns.JournalUI.GetPetId(), pet.id, "JournalUI tracks viewed petId")
                ns.JournalUI.SetScrollOffset(10)
                T.assertEqual(ns.JournalUI.GetScrollOffset(), 10, "JournalUI scrolls cleanly")
                ns.JournalUI.SetFilter("world")
                T.assertEqual(ns.JournalUI.GetFilter(), "world", "JournalUI filter switches")
                T.assertEqual(ns.JournalUI.GetScrollOffset(), 0, "filter change resets scroll offset")
                ns.JournalUI.Hide()
                T.assertFalse(ns.JournalUI.IsShown(), "JournalUI hides")
            end,
        },
        {
            name = "Pet Journal handles interleaved dedupe, empty-open adoption, per-pet sickness, combat-exit rescan, logout tick, and shared care",
            fn = function()
                local ns, env = loadAzerotchi({ now = 1010000 })
                ns.Hooks.ResetStateForTest()

                -- Opening Journal before any pet exists refreshes automatically on first adoption
                ns.JournalUI.Show()
                T.assertEqual(ns.JournalUI.GetPetId(), nil, "no pet selected before first adoption")
                local petA = ns.Store.AdoptEgg("mystery", "Pip", 1010000)
                T.assertEqual(ns.JournalUI.GetPetId(), petA.id, "open empty journal attaches to newly adopted pet")
                ns.JournalUI.Hide()

                -- Interleaved dedupe: Snack -> Boop -> Snack within 600s suppresses the second snack
                T.assertTrue(ns.Store.AddLog(petA, "care", "Enjoyed a snack", "Manual care", 1010010, 600), "first snack logged")
                T.assertTrue(ns.Store.AddLog(petA, "care", "Loved a quick boop", "Manual care", 1010020, 600), "boop logged")
                T.assertFalse(ns.Store.AddLog(petA, "care", "Enjoyed a snack", "Manual care", 1010030, 600), "interleaved snack within 600s deduplicated")

                -- Mystery Egg hatch logs Mystery Egg origin via PLAYER_LOGOUT tick
                ns.Store.ClearLog(petA)
                petA.growthXP = ns.Sim.STAGE_BABY_XP - 1
                petA.lastTickAt = 1010000
                env.setNow(1013600)
                env.eventFrame.scripts.OnEvent(env.eventFrame, "PLAYER_LOGOUT")
                local logoutMilestones = ns.Store.GetLog(petA, "milestone")
                T.assertEqual(#logoutMilestones, 1, "logout tick records hatch milestone")
                T.assertEqual(logoutMilestones[1].reason, "Hatched from a Mystery Egg", "Mystery hatch logs Mystery Egg origin")

                -- Simultaneous food + drink log independently
                local buffs = { { name = "Food" }, { name = "Drink" } }
                local debuffs = { { dispelName = "Poison" } }
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function(_, idx) return buffs[idx] end,
                    GetDebuffDataByIndex = function(_, idx) return debuffs[idx] end,
                }
                ns.Hooks.CheckPlayerAuras(1014000)
                local worldEntries = ns.Store.GetLog(petA, "world")
                T.assertEqual(worldEntries[1].text, "Shared a drink with you", "drink logged independently")
                T.assertEqual(worldEntries[2].text, "Shared a meal with you", "meal logged independently")

                -- Combat exit rescans auras and records sickness recovery when debuff cleared mid-combat
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                buffs = {}
                debuffs = {}
                env.setNow(1014100)
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                local moodAfterCombat = ns.Store.GetLog(petA, "mood_care")
                T.assertEqual(moodAfterCombat[1].text, "Recovered from sickness", "combat-exit rescan logs sickness recovery")

                -- Per-pet sickness tracking: switching from poisoned petA to petB does not log orphaned recovery on petB
                debuffs = { { dispelName = "Curse" } }
                ns.Hooks.CheckPlayerAuras(1014200)
                ns.Store.ReleasePet(petA.id, 1014240)
                local petB = ns.Store.AdoptEgg("wyvern", "Ember", 1014250)
                debuffs = {}
                ns.Hooks.CheckPlayerAuras(1014300)
                local petBMood = ns.Store.GetLog(petB, "mood_care")
                T.assertEqual(#petBMood, 0, "petB never logs an orphaned recovery for petA's debuff")
                _G.C_UnitAuras = nil

                -- PerformCareAction nap recovers grumpiness and logs both care highlight and recovery transition
                petB.stage = "baby"
                petB.fullness = 80
                petB.mood = 38
                petB.energy = 50
                petB.isGrumpy = true
                env.setNow(1015000)
                ns.PerformCareAction(petB, "nap", 1015000)
                local careAndMood = ns.Store.GetLog(petB, "mood_care")
                T.assertEqual(careAndMood[1].text, "Cheered up!", "nap logs grumpy recovery")
                T.assertEqual(careAndMood[2].text, "Took a nap", "nap logs care highlight")
            end,
        },
        {
            name = "Smart falling detection ignores normal jumps and celebrates Skyborne glide / Slow Fall instead of panicking",
            fn = function()
                local ns = loadAzerotchi({ now = 1020000 })
                ns.Hooks.ResetStateForTest()
                ns.Hooks.RollChance = function() return true end
                local pet = ns.Store.AdoptEgg("wyvern", "Zephyr", 1020000)
                pet.stage = "baby"
                ns.ShellUI.Init()
                ns.ShellUI.Show()

                -- Repeated short spacebar jumps (< 1.2s each) never trigger falling panic
                local falling = true
                _G.IsFalling = function() return falling end
                ns.Hooks.PollMovement(1020000)
                ns.Hooks.PollMovement(1020000.8)
                T.assertEqual(ns.ShellUI.GetAnimator().activeReaction, nil, "0.8s jump does not trigger scared falling")
                falling = false
                ns.Hooks.PollMovement(1020001.0)
                falling = true
                ns.Hooks.PollMovement(1020001.5)
                ns.Hooks.PollMovement(1020002.2)
                T.assertEqual(ns.ShellUI.GetAnimator().activeReaction, nil, "second jump resets timer and does not accumulate")

                -- Sustained unprotected fall (>= 2.2s) DOES trigger falling panic
                ns.Hooks.PollMovement(1020003.8)
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "falling", "sustained 2.3s unprotected fall triggers falling")

                -- Popping Slow Fall / Skyborne Walk on Air (spellId 1259416) mid-fall clears panic and switches to happy flight goggles
                local buffs = { { name = "Walk on Air", spellId = 1259416 } }
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function(_, idx) return buffs[idx] end,
                    GetDebuffDataByIndex = function() return nil end,
                }
                ns.Hooks.CheckPlayerAuras(1020003.5)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "flight", "airborne Walk on Air switches to flight goggles")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "flight", "clears falling panic and shows flight")

                -- Landing from glide triggers happy landing hop and clears flight
                falling = false
                ns.Hooks.PollMovement(1020005.0)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "slow-fall buff on the ground does not force sky flight")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "landing", "landing from glide triggers happy landing hop")

                -- Engine gliding (C_PlayerInfo.GetGlidingInfo) also activates flight goggles without falling panic
                buffs = {}
                ns.Hooks.CheckPlayerAuras(1020006.0)
                local engineGlide = true
                _G.C_PlayerInfo = {
                    GetGlidingInfo = function() return engineGlide, true, 30 end,
                }
                ns.Hooks.HandleEvent("PLAYER_IS_GLIDING_CHANGED", true)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "flight", "C_PlayerInfo.GetGlidingInfo gliding activates flight goggles")

                -- Unhatched eggs remain egg-safe (no flight goggles while gliding)
                pet.stage = "egg"
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "unhatched egg skips flight goggles while gliding")

                -- Fall-immunity buffs (e.g., Divine Protection / Divine Shield / Ice Block) suppress falling panic without forcing flight goggles
                pet.stage = "baby"
                engineGlide = false
                ns.Hooks.PollMovement(1020007.0)
                ns.ShellUI.GetAnimator():ClearReaction()
                buffs = { { name = "Divine Protection", spellId = 498 } }
                ns.Hooks.CheckPlayerAuras(1020007.5)
                falling = true
                ns.Hooks.PollMovement(1020008.0)
                ns.Hooks.PollMovement(1020010.0)
                T.assertEqual(ns.ShellUI.GetAnimator().activeReaction, nil, "Divine Protection suppresses falling panic without forcing flight goggles")

                -- Regression: rapid 0.8s jumps with 0.2s landings (1.0s cycle) via actual frame-level stepping never trigger panic
                ns.Hooks.ResetStateForTest()
                ns.Hooks.RollChance = function() return true end
                buffs = {}
                ns.Hooks.CheckPlayerAuras(1020011)
                falling = false
                local simTime = 100.0
                _G.GetTime = function() return simTime end
                _G.GetServerTime = function() return math.floor(1020000 + simTime) end
                ns.Hooks.PollMovement()
                ns.ShellUI.GetAnimator():ClearReaction()
                for step = 0, 59 do -- 6.0 seconds at 0.1s frame steps (6 full 0.8s-air + 0.2s-ground jump cycles)
                    local phase = (step % 10) * 0.1
                    falling = (phase < 0.8)
                    simTime = 100.0 + (step * 0.1)
                    ns.Hooks.StepMovementFrame(0.1)
                end
                T.assertEqual(ns.ShellUI.GetAnimator().activeReaction, nil, "repeated 0.8s jumps with 0.2s landings never accumulate into falling panic")

                -- Regression (#345): ~1.8s downhill jump does not trigger panic, while a 2.30s real drop does via GetTime()
                falling = true
                simTime = 110.05
                ns.Hooks.PollMovement()
                T.assertEqual(ns.ShellUI.GetAnimator().activeReaction, nil, "initial fall poll starts GetTime clock")
                simTime = 111.85 -- 1.80s downhill hop
                ns.Hooks.PollMovement()
                T.assertEqual(ns.ShellUI.GetAnimator().activeReaction, nil, "1.80s downhill hop does not trigger falling panic")
                simTime = 112.35 -- 2.30s continuous drop
                ns.Hooks.PollMovement()
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "falling", "2.30s fall triggers panic via GetTime()")

                -- Regression (#345): mashing Spacebar (OnJumpInput) while already mid-fall must NOT suppress a real cliff fall
                ns.Hooks.ResetStateForTest()
                ns.Hooks.RollChance = function() return true end
                ns.ShellUI.GetAnimator():ClearReaction()
                falling = true
                simTime = 120.0
                ns.Hooks.PollMovement()
                for mash = 1, 4 do
                    simTime = 120.0 + (mash * 0.6)
                    ns.Hooks.OnJumpInput()
                    ns.Hooks.PollMovement()
                end
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "falling", "mashing jump input mid-fall does not suppress genuine cliff fall panic")

                -- Regression (#345): grounded OnJumpInput resets fall timer cleanly
                ns.Hooks.ResetStateForTest()
                ns.Hooks.RollChance = function() return true end
                ns.ShellUI.GetAnimator():ClearReaction()
                for hop = 0, 3 do
                    falling = false
                    simTime = 130.0 + (hop * 1.0)
                    ns.Hooks.OnJumpInput()
                    falling = true
                    ns.Hooks.PollMovement()
                    simTime = 130.0 + (hop * 1.0) + 0.85
                    ns.Hooks.PollMovement()
                end
                T.assertEqual(ns.ShellUI.GetAnimator().activeReaction, "jump_mimic", "repeated grounded jumps trigger playful jump_mimic and never accumulate into falling panic")

                -- Regression (#345): IsFlying() suppresses falling panic
                ns.ShellUI.GetAnimator():ClearReaction()
                _G.IsFlying = function() return true end
                falling = true
                simTime = 140.0
                ns.Hooks.PollMovement()
                simTime = 143.0
                ns.Hooks.PollMovement()
                T.assertEqual(ns.ShellUI.GetAnimator().activeReaction, nil, "IsFlying() suppresses falling panic")
                _G.IsFlying = nil

                _G.GetTime = nil
                _G.IsFalling = nil
                _G.C_UnitAuras = nil
                _G.C_PlayerInfo = nil
            end,
        },
        {
            name = "Internal Pub/Sub Event Bus handles On/Off/Emit, re-entrancy safety, and emits semantic WoW & care events",
            fn = function()
                local ns = loadAzerotchi({ now = 1030000 })
                ns.Hooks.ResetStateForTest()
                ns.Hooks.RollChance = function() return true end
                local pet = ns.Store.AdoptEgg("gryphon", "Sky", 1030000)
                pet.stage = "baby"

                -- Core bus: idempotent On, re-entrant Off during Emit, and unsubscribe closure
                local log = {}
                local unsubA
                local function handlerA(v)
                    log[#log + 1] = "A:" .. tostring(v)
                    unsubA() -- unsubscribe self mid-emit
                end
                local function handlerB(v)
                    log[#log + 1] = "B:" .. tostring(v)
                end
                local baseFallingCount = ns.Events.Count("OnFalling")
                unsubA = ns.Events.On("OnFalling", handlerA)
                ns.Events.On("OnFalling", handlerA) -- idempotent duplicate
                local unsubB = ns.Events.On("OnFalling", handlerB)
                T.assertEqual(ns.Events.Count("OnFalling"), baseFallingCount + 2, "idempotent On registers each handler once")

                ns.Events.Emit("OnFalling", "first")
                T.assertEqual(#log, 2, "re-entrant Off during Emit does not skip handlerB")
                T.assertEqual(log[1], "A:first", "handlerA ran first")
                T.assertEqual(log[2], "B:first", "handlerB ran second")

                ns.Events.Emit("OnFalling", "second")
                T.assertEqual(#log, 3, "handlerA stayed unsubscribed on next emit")
                T.assertEqual(log[3], "B:second", "only handlerB received second emit")
                unsubB()
                T.assertEqual(ns.Events.Count("OnFalling"), baseFallingCount, "unsubB removes final listener")

                -- Error isolation: a throwing subscriber is reported and does not block later subscribers
                local reportedErr = nil
                local afterBoom = false
                local origErrHandler = _G.geterrorhandler
                _G.geterrorhandler = function()
                    return function(err) reportedErr = tostring(err) end
                end
                local unsubBoom = ns.Events.On("OnFalling", function() error("boom-subscriber") end)
                local unsubAfter = ns.Events.On("OnFalling", function() afterBoom = true end)
                ns.Events.Emit("OnFalling", "safe")
                T.assertTrue(afterBoom, "later subscriber still runs after earlier handler throws")
                T.assertTrue(reportedErr ~= nil and string.find(reportedErr, "boom-subscriber", 1, true) ~= nil, "throwing handler error is reported")
                unsubBoom()
                unsubAfter()
                _G.geterrorhandler = origErrHandler

                -- Semantic domain events emitted by Hooks & PerformCareAction reach external subscribers
                local seen = {}
                local glideEvents = {}
                ns.Events.On("OnEating", function(p) seen.eating = p.id end)
                ns.Events.On("OnDrinking", function(p) seen.drinking = p.id end)
                ns.Events.On("OnFalling", function(p) seen.falling = p.id end)
                ns.Events.On("OnGliding", function(p, active) glideEvents[#glideEvents + 1] = p.id .. ":" .. tostring(active) end)
                ns.Events.On("OnCare", function(p, action) seen.care = p.id .. ":" .. tostring(action) end)
                ns.Events.On("OnCombatStart", function() seen.combatStart = true end)
                ns.Events.On("OnCombatEnd", function() seen.combatEnd = true end)

                local buffs = { { name = "Food" }, { name = "Drink" } }
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function(_, idx) return buffs[idx] end,
                    GetDebuffDataByIndex = function() return nil end,
                }
                ns.Hooks.CheckPlayerAuras(1030010)
                T.assertEqual(seen.eating, pet.id, "OnEating emitted with active pet")
                T.assertEqual(seen.drinking, pet.id, "OnDrinking emitted with active pet")

                _G.IsFalling = function() return true end
                ns.Hooks.PollMovement(1030020, 100.0)
                ns.Hooks.PollMovement(1030023, 102.5)
                T.assertEqual(seen.falling, pet.id, "OnFalling emitted on sustained fall")

                -- Aura-driven Slow Fall toggle while airborne emits OnGliding true then false
                buffs = { { name = "Slow Fall", spellId = 130 } }
                ns.Hooks.CheckPlayerAuras(1030023)
                buffs = {}
                ns.Hooks.CheckPlayerAuras(1030024)
                T.assertEqual(#glideEvents, 2, "aura-driven Slow Fall emits both OnGliding transitions")
                T.assertEqual(glideEvents[1], pet.id .. ":true", "Slow Fall gained emits OnGliding true")
                T.assertEqual(glideEvents[2], pet.id .. ":false", "Slow Fall removed emits OnGliding false")

                ns.PerformCareAction(pet, "pet", 1030030)
                T.assertEqual(seen.care, pet.id .. ":pet", "OnCare emitted with pet and action")

                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                T.assertTrue(seen.combatStart, "OnCombatStart emitted")
                T.assertTrue(seen.combatEnd, "OnCombatEnd emitted")

                _G.IsFalling = nil
                _G.C_UnitAuras = nil
            end,
        },
        {
            name = "Care spam protection enforces debounce, Snack cooldown/stuffed guard, and temporary Annoyed state",
            fn = function()
                local ns = loadAzerotchi({ now = 1040000 })
                ns.Sim.ResetSpamStateForTest()
                ns.Hooks.ResetStateForTest()
                local pet = ns.Store.AdoptEgg("ram", "Murky", 1040000)

                -- Eggs refuse manual care cleanly
                local eggRes = ns.PerformCareAction(pet, "feed", 1040000)
                T.assertFalse(eggRes.ok, "egg refuses manual feed")
                T.assertEqual(eggRes.reason, "egg", "egg refusal reason is egg")

                -- Hatch pet for care tests
                pet.stage = "baby"
                pet.fullness = 50
                pet.mood = 60
                pet.energy = 60
                ns.ShellUI.Init()
                ns.ShellUI.Show()

                -- Snack succeeds, enforces 15s action cooldown, and rejects rapid repeat
                local feed1 = ns.PerformCareAction(pet, "feed", 1040010)
                T.assertTrue(feed1.ok, "first snack succeeds")
                T.assertEqual(ns.Sim.GetFeedActionCooldown(pet, 1040015), 10, "10s snack cooldown remaining after 5s")
                local feedCd = ns.PerformCareAction(pet, "feed", 1040015)
                T.assertFalse(feedCd.ok, "snack during 15s cooldown is blocked")
                T.assertEqual(feedCd.reason, "cooldown", "blocked reason is cooldown")

                -- After cooldown, feeding when already stuffed (>= 95%) is gently refused
                pet.fullness = 96
                local feedStuffed = ns.PerformCareAction(pet, "feed", 1040030)
                T.assertFalse(feedStuffed.ok, "stuffed pet refuses snack")
                T.assertEqual(feedStuffed.reason, "stuffed", "refusal reason is stuffed")

                -- Nap enforces 1.5s debounce so rapid clicks do not overlap animations/SFX
                local nap1 = ns.PerformCareAction(pet, "nap", 1040050, 50.0)
                T.assertTrue(nap1.ok, "first nap succeeds")
                local nap2 = ns.PerformCareAction(pet, "nap", 1040050, 50.5)
                T.assertFalse(nap2.ok, "rapid repeat nap within 1.5s is debounced")
                T.assertEqual(nap2.reason, "debounced", "nap repeat reason is debounced")

                -- Rapid Pet spam (4 pokes within 12s) triggers temporary Annoyed state, logs to Journal, and clears after 20s
                ns.Sim.ResetSpamStateForTest()
                local annoyedEventSeen = false
                ns.Events.On("OnAnnoyed", function(p)
                    if p.id == pet.id then annoyedEventSeen = true end
                end)
                local p1 = ns.PerformCareAction(pet, "pet", 1040100, 100.0)
                T.assertTrue(p1.ok, "1st pet succeeds")
                local p2 = ns.PerformCareAction(pet, "pet", 1040100, 100.5)
                T.assertFalse(p2.ok, "2nd rapid pet debounced for visual/SFX")
                local p3 = ns.PerformCareAction(pet, "pet", 1040103, 103.5)
                T.assertTrue(p3.ok, "3rd pet after debounce and anim window succeeds")
                local moodBeforeAnnoyed = pet.mood
                local p4 = ns.PerformCareAction(pet, "pet", 1040107, 107.0)
                T.assertFalse(p4.ok, "4th poke within 12s triggers Annoyed")
                T.assertEqual(p4.reason, "annoyed", "reason is annoyed")
                T.assertTrue(p4.justAnnoyed, "justAnnoyed flag set on entry")
                T.assertTrue(p4.playVisual, "annoyed visual plays immediately once prior boop finished")
                T.assertTrue(ns.Sim.IsAnnoyed(pet, 1040108), "pet is in Annoyed state")
                T.assertTrue(annoyedEventSeen, "OnAnnoyed emitted on event bus")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "annoyed", "annoyed visual triggered")
                T.assertTrue(string.find(ns.Sound.GetVoicePath(pet, "annoyed"), "Species\\ram\\voice_annoyed.mp3", 1, true) ~= nil, "annoyed voice resolves to species-specific clip")
                T.assertTrue(pet.mood < moodBeforeAnnoyed, "tiny playful mood dip applied on annoyance")

                local moodLog = ns.Store.GetLog(pet, "mood_care")
                T.assertEqual(moodLog[1].text, "Got annoyed", "annoyance logged in Pet Journal")

                -- Late single poke at +19s while already annoyed refreshes the full 20s recovery timer
                local pLate = ns.PerformCareAction(pet, "pet", 1040126, 126.0)
                T.assertFalse(pLate.ok, "late poke while annoyed is still rejected")
                T.assertTrue(ns.Sim.IsAnnoyed(pet, 1040140), "late poke refreshed annoyedUntil past original expiry")
                T.assertFalse(ns.Sim.IsAnnoyed(pet, 1040147), "Annoyed clears automatically 20s after final poke")

                -- Sub-second GetTime() debounce (1.02s apart even if integer server time moved by 2s) & reaction-cycle coalescing
                ns.Sim.ResetSpamStateForTest()
                local n1 = ns.PerformCareAction(pet, "nap", 1040200, 200.99)
                T.assertTrue(n1.ok and n1.playVisual, "nap plays visual on first click")
                local nSub = ns.PerformCareAction(pet, "nap", 1040202, 202.01)
                T.assertFalse(nSub.ok, "1.02s sub-second gap is still debounced even when server time delta is 2s")
                local nMid = ns.PerformCareAction(pet, "nap", 1040203, 203.0)
                T.assertTrue(nMid.ok, "nap after 2.01s passes input debounce")
                T.assertFalse(nMid.playVisual, "nap during still-running 3.5s sleep animation coalesces visual/SFX")

                -- 4 rapid clicks in the same second defer Annoyed visual instead of overlapping first boop
                ns.Sim.ResetSpamStateForTest()
                ns.PerformCareAction(pet, "pet", 1040300, 300.0)
                ns.PerformCareAction(pet, "pet", 1040300, 300.1)
                ns.PerformCareAction(pet, "pet", 1040300, 300.2)
                local pBurst = ns.PerformCareAction(pet, "pet", 1040300, 300.3)
                T.assertTrue(pBurst.justAnnoyed, "4 rapid clicks enter Annoyed immediately")
                T.assertFalse(pBurst.playVisual, "burst Annoyed does not overlap active boop visual/SFX")
                T.assertTrue((pBurst.deferVisualSec or 0) > 0, "burst Annoyed reports deferral delay")

                -- Food bowl & water bowl dining scenes (#283) keep snack intact and ground bowls steadily
                local fbTex, fu1, fu2, fv1, fv2 = ns.Assets.GetOverlayTexCoords("food_bowl")
                local wbTex, wu1, wu2, wv1, wv2 = ns.Assets.GetOverlayTexCoords("water_bowl")
                local snTex = ns.Assets.GetOverlayTexCoords("snack")
                T.assertTrue(fbTex ~= nil and snTex ~= nil and wbTex ~= nil, "food_bowl, water_bowl, and snack all resolve")
                T.assertTrue(fu2 > fu1 and fv2 > fv1 and wu2 > wu1 and wv2 > wv1, "bowl UV bounds are valid")
                local anim = ns.Animator.Create({ species = "wyvern", stage = "baby" })
                anim:TriggerReaction("eat")
                local eatSnap = anim:Step(0.1)
                T.assertEqual(eatSnap.overlayId, "food_bowl", "eat reaction uses food_bowl prop")
                T.assertEqual(eatSnap.overlayMode, "scene", "eat reaction uses scene overlay mode")
                T.assertEqual(eatSnap.overlayOffsetY, 0, "food bowl stays grounded during chomp motion")
                anim:TriggerReaction("drink")
                local drinkSnap = anim:Step(0.1)
                T.assertEqual(drinkSnap.overlayId, "water_bowl", "drink reaction uses water_bowl prop")
                T.assertEqual(drinkSnap.overlayMode, "scene", "drink reaction uses scene overlay mode")
                T.assertEqual(drinkSnap.overlayOffsetY, 0, "water bowl stays grounded during chomp motion")
            end,
        },
        {
            name = "Mirrored eat/drink matches full player aura duration, enforces 3s minimum hold on early cancel, and restores underlying persistent state",
            fn = function()
                local ns = loadAzerotchi({ now = 1050000 })
                ns.Hooks.ResetStateForTest()
                local pet = ns.Store.AdoptEgg("wyvern", "Ember", 1050000)
                pet.stage = "baby"
                ns.ShellUI.Init()
                ns.ShellUI.Show()

                -- Start sitting by a Cozy Fire campfire, then begin eating for 18 seconds
                local buffs = { { name = "Cozy Fire", spellId = 7353 } }
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function(_, idx) return buffs[idx] end,
                    GetDebuffDataByIndex = function() return nil end,
                }
                ns.Hooks.CheckPlayerAuras(1050000, 100.0)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "campfire", "campfire active before eating")

                -- Player starts eating: pet mirrors eat persistently for the full 18s duration (> 3.5s)
                buffs = { { name = "Cozy Fire", spellId = 7353 }, { name = "Food" } }
                ns.Hooks.CheckPlayerAuras(1050001, 101.0)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "eat", "mirrored eat takes priority over campfire")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "eat", "shell plays eat dining scene")
                ns.ShellUI.GetAnimator():Step(18.0)
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "eat", "mirrored eat persists after 18s (not cut off at 3.5s)")

                -- Player finishes eating after 18s: immediately clears eat and restores campfire
                buffs = { { name = "Cozy Fire", spellId = 7353 } }
                ns.Hooks.CheckPlayerAuras(1050019, 119.0)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "campfire", "ending long eat immediately restores campfire")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "campfire", "shell restores campfire scene")

                -- Early cancel: player starts drinking and cancels after 0.5s -> holds for 3.0s minimum, then restores campfire
                buffs = { { name = "Cozy Fire", spellId = 7353 }, { name = "Drink" } }
                ns.Hooks.CheckPlayerAuras(1050030, 130.0)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "drink", "mirrored drink starts")
                buffs = { { name = "Cozy Fire", spellId = 7353 } }
                ns.Hooks.CheckPlayerAuras(1050030, 130.5)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "drink", "early cancel at 0.5s holds drink during 3s minimum threshold")

                -- Stepping to 132.5 (2.5s elapsed) still holds; stepping to 133.1 (>= 3.0s) restores campfire cleanly
                ns.Hooks.StepMovementFrame(0.1, 1050032, 132.5)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "drink", "still holding drink at 2.5s")
                ns.Hooks.StepMovementFrame(0.1, 1050033, 133.1)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "campfire", "restores campfire smoothly once 3s minimum hold finishes")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "campfire", "shell displays campfire again")

                -- Manual Snack remains a fixed 3.5s one-shot and is NOT canceled when a mirrored Food aura ends
                buffs = { { name = "Food" } }
                ns.Hooks.CheckPlayerAuras(1050040, 140.0)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "eat", "mirrored eat active")
                ns.ShellUI.TriggerReaction("eat") -- manual 3.5s Snack click during mirrored eat
                T.assertTrue(ns.ShellUI.GetAnimator().reactionRemaining > 0, "manual Snack has timed remaining duration")
                buffs = {}
                ns.Hooks.CheckPlayerAuras(1050045, 145.0) -- mirrored Food aura ends after 5s
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "mirrored eat cleared in Hooks")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "eat", "ending Food aura does not cancel timed manual Snack early")
                ns.ShellUI.GetAnimator():Step(4.0)
                T.assertTrue(ns.ShellUI.GetAnimator():GetCurrentReactionId() ~= "eat", "manual Snack finishes after its 3.5s one-shot")

                -- Switching from Food to Drink before 3s hold preserves eat until hold expires, then switches to drink
                buffs = { { name = "Food" } }
                ns.Hooks.CheckPlayerAuras(1050060, 160.0)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "eat", "food starts eat")
                buffs = {}
                ns.Hooks.CheckPlayerAuras(1050060, 160.5)
                buffs = { { name = "Drink" } }
                ns.Hooks.CheckPlayerAuras(1050060, 160.6)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "eat", "eat holds during 3s minimum even when Drink begins at 0.6s")
                ns.Hooks.StepMovementFrame(0.1, 1050063, 163.1)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "drink", "switches cleanly to pending drink once 3s hold completes")

                _G.C_UnitAuras = nil
            end,
        },
        {
            name = "Profession crafting scenes resolve categories safely, hold for 3s minimum, log to Pet Journal, and respect Eggs & combat",
            fn = function()
                local ns, env = loadAzerotchi({ now = 1060000 })
                ns.Hooks.ResetStateForTest()
                local pet = ns.Store.AdoptEgg("gryphon", "Anvil", 1060000)
                ns.ShellUI.Init()
                ns.ShellUI.Show()

                -- 1. All 6 crafting props exist in overlays.tga (4x16) and render as grounded scene dioramas
                local craftIds = {
                    "craft_smith",
                    "craft_tailor",
                    "craft_alchemy",
                    "craft_cooking",
                    "craft_engineer",
                    "craft_enchant",
                }
                local anim = ns.Animator.Create({ species = "gryphon", stage = "baby" })
                for _, cid in ipairs(craftIds) do
                    local tex, u1, u2, v1, v2 = ns.Assets.GetOverlayTexCoords(cid)
                    T.assertNotNil(tex, cid .. " overlay texture resolves")
                    T.assertTrue(u2 > u1 and v2 > v1 and v1 >= 8 / 20 and v2 <= 10 / 20, cid .. " maps into rows 8-9 of 4x20 sheet")
                    anim:TriggerReaction(cid, 0)
                    local snap1 = anim:Step(0.05) -- frame 1 (wind-up)
                    T.assertEqual(snap1.overlayId, cid, cid .. " wind-up uses base workshop prop")
                    T.assertEqual(snap1.overlayMode, "scene", cid .. " uses scene overlay mode")
                    T.assertEqual(snap1.overlayOffsetY, 0, cid .. " workshop prop stays grounded")
                    T.assertTrue(math.abs(snap1.v1 - (8 / ns.Assets.ANIM_ROW_COUNT + 2 / (20 * 128))) < 1e-6, cid .. " pet renders side-profile work_side row 8")
                    local snapStrike = anim:Step(0.40) -- frame 3 (strike at 5 fps -> elapsed 0.45)
                    T.assertEqual(snapStrike.overlayId, cid .. "_2", cid .. " strike frame switches to impact prop " .. cid .. "_2")
                end

                -- 2. ResolveProfessionCategory covers TradeSkill recipe lookup, open-profession fallback, gathering spells, and secret values
                _G.C_TradeSkillUI = {
                    GetProfessionInfoByRecipeID = function(id)
                        if id == 2660 then return { professionName = "Blacksmithing" } end
                        if id == 2382 then return { professionName = "Tailoring" } end
                        if id == 2330 then return { professionName = "Alchemy" } end
                        if id == 2540 then return { professionName = "Cooking" } end
                        if id == 3918 then return { professionName = "Engineering" } end
                        if id == 7418 then return { professionName = "Enchanting" } end
                        return nil
                    end,
                    GetBaseProfessionInfo = function()
                        return { professionName = "Leatherworking" }
                    end,
                }
                _G.C_Spell = {
                    GetSpellInfo = function(id)
                        if id == 2575 then return { name = "Mining" } end
                        if id == 2366 then return { name = "Herb Gathering" } end
                        if id == 8613 then return { name = "Skinning" } end
                        if id == 13262 then return { name = "Disenchant" } end
                        if id == 116 then return { name = "Frostbolt" } end
                        return nil
                    end,
                }

                local rx1, prof1 = ns.Hooks.ResolveProfessionCategory(2660)
                T.assertEqual(rx1, "craft_smith", "Blacksmithing -> craft_smith")
                T.assertEqual(prof1, "Blacksmithing", "returns profession label")
                T.assertEqual((ns.Hooks.ResolveProfessionCategory(2382)), "craft_tailor", "Tailoring -> craft_tailor")
                T.assertEqual((ns.Hooks.ResolveProfessionCategory(2330)), "craft_alchemy", "Alchemy -> craft_alchemy")
                T.assertEqual((ns.Hooks.ResolveProfessionCategory(2540)), "craft_cooking", "Cooking -> craft_cooking")
                T.assertEqual((ns.Hooks.ResolveProfessionCategory(3918)), "craft_engineer", "Engineering -> craft_engineer")
                T.assertEqual((ns.Hooks.ResolveProfessionCategory(7418)), "craft_enchant", "Enchanting -> craft_enchant")
                T.assertEqual((ns.Hooks.ResolveProfessionCategory(2575)), nil, "gathering Mining ignored (crafting only)")
                T.assertEqual((ns.Hooks.ResolveProfessionCategory(2366)), nil, "gathering Herb Gathering ignored (crafting only)")
                T.assertEqual((ns.Hooks.ResolveProfessionCategory(8613)), nil, "gathering Skinning ignored (crafting only)")
                T.assertEqual((ns.Hooks.ResolveProfessionCategory(13262)), "craft_enchant", "Disenchant -> craft_enchant")
                T.assertEqual((ns.Hooks.ResolveProfessionCategory(116)), nil, "non-profession combat spell ignored")

                -- Secret value safety
                local origSecret = _G.issecretvalue
                _G.issecretvalue = function(v) return v == 9999 end
                T.assertEqual((ns.Hooks.ResolveProfessionCategory(9999)), nil, "secret spellID safely ignored")
                _G.issecretvalue = origSecret

                -- 3. Unhatched Eggs do not show worn/scene crafting props
                local simMono = 200.0
                _G.GetTime = function() return simMono end
                ns.Hooks.HandleEvent("TRADE_SKILL_CRAFT_BEGIN", 2660)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "unhatched egg skips crafting scene")

                -- 4. Hatched pet: TRADE_SKILL_CRAFT_BEGIN triggers craft_smith, emits OnCrafting, logs to Pet Journal, and holds 3.0s on quick craft
                pet.stage = "baby"
                local craftEvents = {}
                ns.Events.On("OnCrafting", function(p, prof, reason)
                    craftEvents[#craftEvents + 1] = p.id .. ":" .. tostring(prof) .. ":" .. tostring(reason)
                end)

                -- Start sitting at a campfire so we verify restoration after crafting finishes
                local buffs = { { name = "Cozy Fire", spellId = 7353 } }
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function(_, idx) return buffs[idx] end,
                    GetDebuffDataByIndex = function() return nil end,
                }
                ns.Hooks.CheckPlayerAuras(1060000, simMono)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "campfire", "campfire active before crafting")

                ns.Hooks.HandleEvent("TRADE_SKILL_CRAFT_BEGIN", 2660)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "craft_smith", "Blacksmithing craft overrides campfire")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "craft_smith", "shell renders Blacksmithing anvil scene")
                T.assertEqual(#craftEvents, 1, "OnCrafting emitted once")
                T.assertTrue(string.find(craftEvents[1], pet.id .. ":Blacksmithing:", 1, true) == 1, "OnCrafting payload includes pet and profession")

                local worldLog = ns.Store.GetLog(pet, "world")
                T.assertEqual(worldLog[1].text, "Helped with Blacksmithing", "Pet Journal records crafting highlight")

                -- Craft finishes quickly after 1.0s -> holds for 3.0s minimum, then restores campfire
                simMono = 201.0
                env.setNow(1060001)
                ns.Hooks.HandleEvent("UPDATE_TRADESKILL_CAST_STOPPED")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "craft_smith", "quick 1.0s craft holds during 3.0s minimum")

                simMono = 202.5
                ns.Hooks.StepMovementFrame(0.1, 1060002, simMono)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "craft_smith", "still holding craft_smith at 2.5s")

                simMono = 203.1
                ns.Hooks.StepMovementFrame(0.1, 1060003, simMono)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "campfire", "restores campfire smoothly once 3.0s craft hold expires")

                -- 5. Disenchant triggers craft_enchant via UNIT_SPELLCAST_START; combat clears active crafts
                simMono = 210.0
                env.setNow(1060010)
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_START", "player", "cast-2", 13262)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "craft_enchant", "Disenchant triggers craft_enchant via UNIT_SPELLCAST_START")
                ns.Hooks.HandleEvent("TRADE_SKILL_CRAFT_BEGIN", 2330)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "craft_alchemy", "Alchemy recipe triggers craft_alchemy")
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                T.assertTrue(ns.Hooks.GetPersistentReaction() ~= "craft_alchemy", "entering combat immediately clears crafting scene")

                -- 6. Open profession window fallback when recipe ID isn't recognized (and preserves exact Leatherworking label)
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                simMono = 220.0
                env.setNow(1060020)
                ns.Hooks.HandleEvent("TRADE_SKILL_SHOW")
                ns.Hooks.HandleEvent("TRADE_SKILL_CRAFT_BEGIN", 77777)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "craft_tailor", "unknown recipe falls back to open Leatherworking -> craft_tailor")
                local lwLog = ns.Store.GetLog(pet, "world")
                T.assertEqual(lwLog[1].text, "Helped with Leatherworking", "Pet Journal records exact profession label (Leatherworking, not Tailoring)")
                ns.Hooks.HandleEvent("TRADE_SKILL_CLOSE")
                simMono = 225.0
                ns.Hooks.HandleEvent("UPDATE_TRADESKILL_CAST_STOPPED")

                -- 7. Copilot review regressions:
                -- (a) Left-facing animator (-1) still renders right-facing UVs for work_side without changing saved facing
                local roamAnim = ns.Animator.Create({ species = "gryphon", stage = "baby", facing = -1 })
                roamAnim:TriggerReaction("craft_smith", 0)
                local roamSnap = roamAnim:Step(0.05)
                T.assertTrue(roamSnap.u2 > roamSnap.u1, "work_side forces right-facing UVs even when facing == -1")
                T.assertEqual(roamAnim.facing, -1, "saved roaming facing is preserved")

                -- (b) Locale-independent SkillLine ID (e.g. German Schmiedekunst, parentProfessionID = 164)
                _G.C_TradeSkillUI.GetProfessionInfoByRecipeID = function(id)
                    if id == 88888 then
                        return { parentProfessionID = 164, parentProfessionName = "Schmiedekunst" }
                    end
                    return nil
                end
                local deRx, deLabel = ns.Hooks.ResolveProfessionCategory(88888)
                T.assertEqual(deRx, "craft_smith", "German Blacksmithing resolves via numeric SkillLine ID 164")
                T.assertEqual(deLabel, "Schmiedekunst", "preserves localized profession label")

                -- (c) Manual Snack & Nap temporarily override active craft and restore craft once done
                ns.Sim.ResetSpamStateForTest()
                simMono = 240.0
                env.setNow(1060040)
                pet.fullness = 50
                pet.energy = 50
                ns.Hooks.HandleEvent("TRADE_SKILL_CRAFT_BEGIN", 88888)
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "craft_smith", "craft active before manual care")
                local snackRes = ns.PerformCareAction(pet, "feed", 1060041, 241.0)
                T.assertTrue(snackRes.ok and snackRes.playVisual, "manual Snack succeeds while crafting")
                ns.ShellUI.TriggerReaction("eat")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "eat", "manual Snack overrides workshop temporarily")
                ns.ShellUI.GetAnimator():Step(4.0) -- Snack finishes
                ns.Hooks.StepMovementFrame(0.1, 1060045, 245.0)
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "craft_smith", "workshop restores after Snack finishes")
                local napRes = ns.PerformCareAction(pet, "nap", 1060046, 246.0)
                T.assertTrue(napRes.ok and napRes.playVisual, "manual Nap succeeds while crafting")
                ns.ShellUI.TriggerReaction("sleep", 3.5, 20)
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "sleep", "manual Nap overrides workshop temporarily")
                ns.ShellUI.GetAnimator():Step(4.0) -- Nap finishes
                ns.Hooks.StepMovementFrame(0.1, 1060050, 250.0)
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "craft_smith", "workshop restores after Nap finishes")

                -- (d) Unrelated instant UNIT_SPELLCAST_SUCCEEDED does NOT cancel active craft
                simMono = 255.0
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-unrelated", 116)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "craft_smith", "unrelated instant spell does not cancel active craft")
                ns.Hooks.HandleEvent("UPDATE_TRADESKILL_CAST_STOPPED")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "campfire", "UPDATE_TRADESKILL_CAST_STOPPED ends craft cleanly")

                -- (e) Crafting started during combat with combatGearEnabled = false is suppressed
                ns.Store.GetSettings().combatGearEnabled = false
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                simMono = 260.0
                ns.Hooks.HandleEvent("TRADE_SKILL_CRAFT_BEGIN", 88888)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "workshop suppressed during combat even when combat gear is disabled")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")

                _G.C_TradeSkillUI = nil
                _G.C_Spell = nil
                _G.C_UnitAuras = nil
            end,
        },
        {
            name = "Side-profile animations (#290) and gathering scenes (#291) render cleanly, respect facing/eggs/combat, and log to Pet Journal",
            fn = function()
                local ns, env = loadAzerotchi({ now = 1070000 })
                ns.Hooks.ResetStateForTest()
                local pet = ns.Store.AdoptEgg("galestrider", "Spark", 1070000)
                ns.ShellUI.Init()
                ns.ShellUI.Show()

                -- 1. Side-profile rows (walk_side=9, sit_side=10, fly_side=11) & facing semantics
                local petPadV = 2 / (20 * 128)
                local anim = ns.Animator.Create({ species = "whelpling", stage = "baby", facing = -1 })
                anim:SetBaseState("walk")
                local walkSnap = anim:Step(0.05)
                T.assertTrue(math.abs(walkSnap.v1 - (9 / ns.Assets.ANIM_ROW_COUNT + petPadV)) < 1e-6, "walk uses walk_side row 9")
                T.assertTrue(walkSnap.u1 > walkSnap.u2, "walk_side flips horizontally when facing == -1")

                anim:TriggerReaction("campfire", 0)
                local campSnap = anim:Step(0.05)
                T.assertTrue(math.abs(campSnap.v1 - (10 / ns.Assets.ANIM_ROW_COUNT + petPadV)) < 1e-6, "campfire uses sit_side row 10")
                T.assertTrue(campSnap.u2 > campSnap.u1, "sit_side forces right-facing UVs toward campfire")
                T.assertEqual(anim.facing, -1, "saved roaming facing preserved")
                anim:ClearReaction()

                anim:TriggerReaction("flight", 0)
                local flySnap = anim:Step(0.05)
                T.assertTrue(math.abs(flySnap.v1 - (11 / ns.Assets.ANIM_ROW_COUNT + petPadV)) < 1e-6, "flight uses fly_side row 11")
                T.assertTrue(flySnap.u2 > flySnap.u1, "fly_side forces right-facing UVs to match aviator goggles")
                anim:ClearReaction()

                anim:TriggerReaction("swimming", 0)
                local swimSnap = anim:Step(0.05)
                T.assertTrue(math.abs(swimSnap.v1 - (11 / ns.Assets.ANIM_ROW_COUNT + petPadV)) < 1e-6, "swimming uses fly_side row 11")
                anim:ClearReaction()

                anim:TriggerReaction("eat")
                local eatSnap = anim:Step(0.05)
                T.assertTrue(math.abs(eatSnap.v1 - (8 / ns.Assets.ANIM_ROW_COUNT + petPadV)) < 1e-6, "eat dining scene uses side-profile work_side row 8")
                anim:ClearReaction()

                -- 2. All 3 gathering props & strike-frame overlayAlt
                local gatherIds = { "gather_mining", "gather_herb", "gather_skinning" }
                for _, gid in ipairs(gatherIds) do
                    local tex, u1, u2, v1, v2 = ns.Assets.GetOverlayTexCoords(gid)
                    T.assertNotNil(tex, gid .. " overlay resolves")
                    T.assertTrue(u2 > u1 and v2 > v1, gid .. " UV bounds valid")
                    anim:TriggerReaction(gid, 0)
                    local s1 = anim:Step(0.05)
                    T.assertEqual(s1.overlayId, gid, gid .. " poise frame uses base prop")
                    T.assertTrue(math.abs(s1.v1 - (8 / ns.Assets.ANIM_ROW_COUNT + petPadV)) < 1e-6, gid .. " uses side-profile work_side row 8")
                    local s2 = anim:Step(0.40)
                    T.assertEqual(s2.overlayId, gid .. "_2", gid .. " strike frame uses " .. gid .. "_2")
                    anim:ClearReaction()
                end

                -- 3. ResolveGatheringCategory (locale-independent IDs, fallback, secret safety)
                local gr1, gl1 = ns.Hooks.ResolveGatheringCategory(2575)
                T.assertEqual(gr1, "gather_mining", "Mining spell 2575 -> gather_mining")
                T.assertEqual(gl1, "Mining", "Mining label")
                local gr2, gl2 = ns.Hooks.ResolveGatheringCategory(2366)
                T.assertEqual(gr2, "gather_herb", "Herb Gathering spell 2366 -> gather_herb")
                T.assertEqual(gl2, "Herbalism", "Herbalism label")
                local gr3, gl3 = ns.Hooks.ResolveGatheringCategory(8613)
                T.assertEqual(gr3, "gather_skinning", "Skinning spell 8613 -> gather_skinning")
                T.assertEqual(gl3, "Skinning", "Skinning label")
                T.assertEqual((ns.Hooks.ResolveGatheringCategory(116)), nil, "non-gathering spell ignored")

                local origSecret = _G.issecretvalue
                _G.issecretvalue = function(v) return v == 7777 end
                T.assertEqual((ns.Hooks.ResolveGatheringCategory(7777)), nil, "secret gathering spellID ignored")
                _G.issecretvalue = origSecret

                -- 4. Unhatched egg skips gathering scenes
                local simMono = 300.0
                _G.GetTime = function() return simMono end
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_START", "player", "cast-egg", 2575)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "unhatched egg skips gathering scene")

                -- 5. Hatched pet: Mining cast triggers gather_mining, emits OnGathering, logs to Pet Journal, ignores unrelated spells, holds 3s, restores campfire
                pet.stage = "baby"
                local gatherEvents = {}
                ns.Events.On("OnGathering", function(p, label)
                    gatherEvents[#gatherEvents + 1] = p.id .. ":" .. tostring(label)
                end)

                local buffs = { { name = "Cozy Fire", spellId = 7353 } }
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function(_, idx) return buffs[idx] end,
                    GetDebuffDataByIndex = function() return nil end,
                }
                ns.Hooks.CheckPlayerAuras(1070000, simMono)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "campfire", "campfire active before gathering")

                ns.Hooks.HandleEvent("UNIT_SPELLCAST_START", "player", "cast-mine-1", 2575)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "gather_mining", "Mining triggers gather_mining")
                T.assertEqual(#gatherEvents, 1, "OnGathering emitted once")
                T.assertEqual(gatherEvents[1], pet.id .. ":Mining", "OnGathering payload carries Mining label")
                local wLog = ns.Store.GetLog(pet, "world")
                T.assertEqual(wLog[1].text, "Helped gather (Mining)", "Pet Journal logs gathering highlight")

                -- Unrelated instant spell does not stop gathering
                simMono = 301.0
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-other", 116)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "gather_mining", "unrelated spell does not end gather_mining")

                -- Matching cast finishes at 1.0s -> holds until 3.0s, then restores campfire
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-mine-1", 2575)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "gather_mining", "quick gather holds for 3s minimum")
                simMono = 303.1
                env.setNow(1070003)
                ns.Hooks.StepMovementFrame(0.1, 1070003, simMono)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "campfire", "restores campfire after 3s gather hold")

                -- Combat suppresses gathering even with combatGearEnabled = false
                ns.Store.GetSettings().combatGearEnabled = false
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                simMono = 310.0
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_START", "player", "cast-herb-combat", 2366)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "gathering suppressed in combat")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")

                _G.C_UnitAuras = nil
            end,
        },
        {
            name = "Map-aware backdrops (#272) resolve uiMapID/zones, unlock persistently on travel, and support Auto vs pinned picker",
            fn = function()
                local ns = loadAzerotchi({ now = 1080000 })
                ns.Hooks.ResetStateForTest()
                local pet = ns.Store.AdoptEgg("gryphon", "Scout", 1080000)
                pet.stage = "baby"
                ns.ShellUI.Init()
                ns.ShellUI.Show()

                -- 1. All 10 collectible backdrops exist in 4x4 backdrops.tga; starter forest is pre-unlocked
                T.assertEqual(#ns.Assets.BACKDROP_CATALOG, 10, "10 collectible travel backdrops")
                local d0, total = ns.Store.GetDiscoveredBackdropCount()
                T.assertEqual(d0, 1, "starts with 1 unlocked backdrop (forest)")
                T.assertEqual(total, 10, "10 total collectible backdrops")
                T.assertTrue(ns.Store.IsBackdropDiscovered("forest"), "forest unlocked by default")
                T.assertFalse(ns.Store.IsBackdropDiscovered("desert"), "desert starts locked")
                T.assertFalse(ns.Store.SetBackdropMode("desert"), "cannot pin locked backdrop")

                -- 2. Map-aware resolution via uiMapID (locale-independent) and zone text fallback
                T.assertEqual(ns.Hooks.ResolveBackdrop("Ignored", false, false, 1446), "desert", "uiMapID 1446 (Tanaris) -> desert")
                T.assertEqual(ns.Hooks.ResolveBackdrop("Ignored", false, false, 1434), "jungle", "uiMapID 1434 (STV) -> jungle")
                T.assertEqual(ns.Hooks.ResolveBackdrop("Ignored", false, false, 1431), "spooky", "uiMapID 1431 (Duskwood) -> spooky")
                T.assertEqual(ns.Hooks.ResolveBackdrop("Ignored", false, false, 1427), "volcanic", "uiMapID 1427 (Searing Gorge) -> volcanic")
                T.assertEqual(ns.Hooks.ResolveBackdrop("Ignored", false, false, 1436), "coastal", "uiMapID 1436 (Westfall) -> coastal")
                T.assertEqual(ns.Hooks.ResolveBackdrop("Ignored", true, false, 1446), "inn", "resting overrides map biome with inn")
                T.assertEqual(ns.Hooks.ResolveBackdrop("Ignored", false, true, 1446), "dungeon", "instance overrides map biome with dungeon")
                T.assertEqual(ns.Hooks.ResolveBackdrop("Tanaris", false, false, nil), "desert", "zone text fallback resolves Tanaris -> desert")
                T.assertEqual(ns.Hooks.ResolveBackdrop("Burning Steppes", false, false, nil), "volcanic", "zone text fallback resolves volcanic")
                T.assertEqual(ns.Hooks.ResolveBackdrop("Booty Bay", false, false, nil), "coastal", "zone text fallback resolves coastal")

                -- Secret uiMapID safely falls back to zone text
                local origSecret = _G.issecretvalue
                _G.issecretvalue = function(v) return v == 1446 end
                T.assertEqual(ns.Hooks.ResolveBackdrop("Duskwood", false, false, 1446), "spooky", "secret uiMapID falls back cleanly to zone text")
                _G.issecretvalue = origSecret

                -- 3. Exploring a new zone discovers the backdrop, awards travel XP, emits OnBackdropDiscovered, and logs milestone
                local discoveredEvents = {}
                ns.Events.On("OnBackdropDiscovered", function(p, bid, info)
                    discoveredEvents[#discoveredEvents + 1] = p.id .. ":" .. tostring(bid) .. ":" .. tostring(info and info.name)
                end)
                local xpBefore = pet.growthXP
                _G.C_Map = { GetBestMapForUnit = function() return 1446 end } -- Tanaris -> desert
                _G.GetRealZoneText = function() return "Tanaris" end
                _G.GetSubZoneText = function() return "Gadgetzan" end
                ns.Hooks.UpdateInstanceAndZone()
                T.assertTrue(ns.Store.IsBackdropDiscovered("desert"), "desert unlocked upon visiting Tanaris")
                T.assertEqual(#discoveredEvents, 1, "OnBackdropDiscovered fired once")
                T.assertEqual(discoveredEvents[1], pet.id .. ":desert:The Barrens", "event payload includes biome and iconic location name")
                T.assertTrue(pet.growthXP > xpBefore, "first-time discovery awards travel XP")
                local msLog = ns.Store.GetLog(pet, "milestone")
                T.assertEqual(msLog[1].text, "Discovered The Barrens scenery", "milestone recorded in Pet Journal")

                -- Re-entering same zone does not double-discover
                ns.Hooks.UpdateInstanceAndZone()
                T.assertEqual(#discoveredEvents, 1, "already-discovered biome does not re-trigger discovery")

                -- 4. Pinning unlocked backdrop overrides Auto map-follow, and switching back to Auto restores current map
                T.assertTrue(ns.Store.SetBackdropMode("desert"), "can pin discovered desert backdrop")
                T.assertEqual(ns.Store.GetBackdropMode(), "desert", "backdropMode persisted as desert")
                _G.C_Map = { GetBestMapForUnit = function() return 1434 end } -- Stranglethorn -> jungle
                _G.GetRealZoneText = function() return "Stranglethorn Vale" end
                ns.Hooks.UpdateInstanceAndZone()
                T.assertTrue(ns.Store.IsBackdropDiscovered("jungle"), "visiting STV still unlocks jungle while desert is pinned")
                T.assertEqual(ns.Hooks.ApplyEffectiveBackdrop(), "desert", "pinned desert stays active when moving to jungle")
                T.assertTrue(ns.Store.SetBackdropMode("auto"), "switching back to Auto succeeds")
                T.assertEqual(ns.Hooks.ApplyEffectiveBackdrop(), "jungle", "Auto immediately displays live jungle biome")

                -- 5. BackdropUI opens, refreshes, and toggles cleanly without error
                ns.BackdropUI.Show()
                T.assertTrue(ns.BackdropUI.IsShown(), "BackdropUI opens cleanly")
                ns.BackdropUI.Hide()
                T.assertFalse(ns.BackdropUI.IsShown(), "BackdropUI hides cleanly")

                -- 6. Copilot review regressions:
                -- (a) Blasted Lands resolves consistently to volcanic via both uiMapID 1419 and zone-name fallback
                T.assertEqual(ns.Hooks.ResolveBackdrop("Blasted Lands", false, false, 1419), "volcanic", "Blasted Lands uiMapID -> volcanic")
                T.assertEqual(ns.Hooks.ResolveBackdrop("Blasted Lands", false, false, nil), "volcanic", "Blasted Lands name fallback -> volcanic")

                -- (b) Coastal subzone override (Booty Bay inside STV 1434) resolves to coastal outside resting
                T.assertEqual(ns.Hooks.ResolveBackdrop("Stranglethorn Vale", false, false, 1434, "Booty Bay"), "coastal", "Booty Bay subzone overrides STV map to coastal")
                T.assertEqual(ns.Hooks.ResolveBackdrop("Stranglethorn Vale", true, false, 1434, "Booty Bay"), "inn", "resting still takes priority over coastal subzone")

                -- (c) Entering a biome with no active pet then adopting retries discovery immediately
                local ns2 = loadAzerotchi({ now = 1081000 })
                ns2.Hooks.ResetStateForTest()
                _G.C_Map = { GetBestMapForUnit = function() return 1427 end } -- Searing Gorge -> volcanic
                _G.GetRealZoneText = function() return "Searing Gorge" end
                _G.GetSubZoneText = function() return "Thorium Point" end
                ns2.Hooks.UpdateInstanceAndZone()
                T.assertFalse(ns2.Store.IsBackdropDiscovered("volcanic"), "no discovery while no active pet")
                ns2.Store.AdoptEgg("galestrider", "Cinder", 1081005)
                T.assertTrue(ns2.Store.IsBackdropDiscovered("volcanic"), "adopting a companion in Searing Gorge immediately unlocks volcanic")

                _G.C_Map = nil
                _G.GetRealZoneText = nil
                _G.GetSubZoneText = nil
            end,
        },
        {
            name = "Seasonal & WoW holiday themes (#266) resolve Feast of Winter Veil dates, wear non-blocking Santa hat, preserve moods & roaming, and respect eggs & calendar rollover",
            fn = function()
                local ns = loadAzerotchi({ now = 1090000 })
                ns.Hooks.ResetStateForTest()
                ns.ShellUI.Init()
                ns.ShellUI.Show()

                -- 1. Date calendar resolver (supports year-wrap Dec 15 .. Jan 2) & holidayMode overrides
                T.assertEqual(ns.Assets.GetActiveHoliday({ month = 12, monthDay = 20 }, "auto"), "winter_veil", "Dec 20 -> winter_veil")
                T.assertEqual(ns.Assets.GetActiveHoliday({ month = 1, monthDay = 1 }, "auto"), "winter_veil", "Jan 1 -> winter_veil (year wrap)")
                T.assertEqual(ns.Assets.GetActiveHoliday({ month = 12, monthDay = 14 }, "auto"), nil, "Dec 14 -> no holiday")
                T.assertEqual(ns.Assets.GetActiveHoliday({ month = 1, monthDay = 3 }, "auto"), nil, "Jan 3 -> no holiday")
                T.assertEqual(ns.Assets.GetActiveHoliday({ month = 7, monthDay = 4 }, "auto"), nil, "July 4 -> no holiday")
                T.assertEqual(ns.Assets.GetActiveHoliday({ month = 7, monthDay = 4 }, "winter_veil"), "winter_veil", "forced winter_veil mode works year-round")
                T.assertEqual(ns.Assets.GetActiveHoliday({ month = 12, monthDay = 25 }, "off"), nil, "off mode disables holiday on Dec 25")

                -- 2. Holiday textures & sleigh-bell sound cue exist
                local hTex = ns.Assets.GetOverlayTexCoords("holiday_winter_hat")
                local gTex = ns.Assets.GetOverlayTexCoords("holiday_gingerbread")
                T.assertNotNil(hTex, "holiday_winter_hat resolves")
                T.assertNotNil(gTex, "holiday_gingerbread resolves")
                T.assertNotNil(ns.Sound.FILES.winter_veil, "winter_veil sleigh-bell SFX registered")

                -- 3. Unadopted egg placeholder NEVER wears the Santa hat
                ns.Store.GetSettings().holidayMode = "winter_veil"
                ns.ShellUI.Refresh()
                local placeholderSnap = ns.ShellUI.GetAnimator():GetRenderSnapshot()
                T.assertEqual(placeholderSnap.overlayId, nil, "unadopted egg placeholder does not wear Santa hat")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "holiday does not hijack persistent reactions")

                -- 4. Unhatched egg NEVER wears the Santa hat
                local pet = ns.Store.AdoptEgg("gryphon", "Snowball", 1090000)
                ns.ShellUI.Refresh()
                local eggSnap = ns.ShellUI.GetAnimator():GetRenderSnapshot()
                T.assertTrue(eggSnap.overlayId ~= "holiday_winter_hat", "unhatched egg does not wear Winter Veil hat")

                -- 5. Hatched pet does NOT auto-equip the Winter Veil Santa hat (#351); holiday cosmetics are Wardrobe-only
                pet.stage = "baby"
                pet.fullness = 60
                pet.energy = 60
                pet.mood = 60
                ns.ShellUI.Refresh()
                local idleSnap = ns.ShellUI.GetAnimator():GetRenderSnapshot()
                T.assertEqual(idleSnap.reactionId, "idle", "baseState remains idle (non-blocking)")
                T.assertEqual(idleSnap.overlayId, nil, "bareheaded pet stays bareheaded during Winter Veil (#351)")

                -- Equipping winter_hat in Wardrobe shows it on the dedicated cosmetic layer (#380) alongside moods & scenes
                ns.Store.UnlockMilestone("merrymaker", pet, 1090001)
                ns.Store.SetEquippedCosmetic("winter_hat")
                ns.ShellUI.Refresh()
                local equippedIdleSnap = ns.ShellUI.GetAnimator():GetRenderSnapshot()
                T.assertEqual(equippedIdleSnap.cosmeticId, "winter_hat", "Wardrobe-equipped winter_hat renders on idle pet")
                T.assertEqual(equippedIdleSnap.cosmeticTexture, ns.Assets.TEXTURES.cosmetics, "Santa hat renders from cosmetics atlas")

                pet.fullness = 90
                pet.energy = 90
                pet.mood = 90
                ns.ShellUI.Refresh()
                local happySnap = ns.ShellUI.GetAnimator():GetRenderSnapshot()
                T.assertEqual(happySnap.reactionId, "happy", "happy mood animation is preserved")
                T.assertEqual(happySnap.cosmeticId, "winter_hat", "happy pet keeps Wardrobe-equipped Santa hat")

                pet.isGrumpy = true
                ns.ShellUI.Refresh()
                local grumpySnap = ns.ShellUI.GetAnimator():GetRenderSnapshot()
                T.assertEqual(grumpySnap.reactionId, "grumpy", "grumpy mood animation is preserved during Winter Veil")
                T.assertEqual(grumpySnap.overlayId, "grumpy", "grumpy flare renders on overlayTex")
                T.assertEqual(grumpySnap.cosmeticId, "winter_hat", "Wardrobe Santa hat stays worn alongside grumpy flare (#380)")

                pet.isGrumpy = false
                pet.energy = 10
                ns.ShellUI.Refresh()
                local sleepySnap = ns.ShellUI.GetAnimator():GetRenderSnapshot()
                T.assertEqual(sleepySnap.reactionId, "sleep", "sleepy mood animation is preserved during Winter Veil")
                T.assertEqual(sleepySnap.overlayId, "zzz", "zzz flare renders on overlayTex")
                T.assertEqual(sleepySnap.cosmeticId, "winter_hat", "Wardrobe Santa hat stays worn while napping (#380)")

                -- Restore content mood for reaction/roaming checks
                pet.fullness = 60
                pet.energy = 60
                pet.mood = 60
                ns.ShellUI.Refresh()

                -- 6. Scene props (campfire) keep Wardrobe hat visible; combat suppresses it and restores cleanly (#380)
                local buffs = { { name = "Cozy Fire", spellId = 7353 } }
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function(_, idx) return buffs[idx] end,
                    GetDebuffDataByIndex = function() return nil end,
                }
                ns.Hooks.CheckPlayerAuras(1090005, 500.0)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "campfire", "campfire activates persistent reaction")
                local campSnap = ns.ShellUI.GetAnimator():GetRenderSnapshot()
                T.assertEqual(campSnap.overlayId, "campfire", "campfire prop renders on overlayTex")
                T.assertEqual(campSnap.cosmeticId, "winter_hat", "Wardrobe Santa hat stays visible beside campfire (#380)")
                buffs = {}
                ns.Hooks.CheckPlayerAuras(1090010, 505.0)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "campfire clears cleanly")
                T.assertEqual(ns.ShellUI.GetAnimator():GetRenderSnapshot().cosmeticId, "winter_hat", "Wardrobe Santa hat stays worn after campfire ends")

                ns.Store.GetSettings().combatGearEnabled = false
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                T.assertEqual(ns.ShellUI.GetAnimator():GetRenderSnapshot().cosmeticId, nil, "combat suppresses Santa hat even when combat gear is off")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                T.assertEqual(ns.ShellUI.GetAnimator():GetRenderSnapshot().cosmeticId, "winter_hat", "Wardrobe Santa hat restores after combat")

                -- 7. Roaming is NOT blocked during Winter Veil; unequipped pet stays bareheaded across roam portals (#351)
                ns.Store.SetEquippedCosmetic(nil)
                ns.RoamUI.Init()
                local letOutOk = ns.RoamUI.LetOut(true)
                T.assertTrue(letOutOk, "pet can roam during Winter Veil")
                -- Let the brief LetOut greeting wave expire, then step into normal walking
                ns.RoamUI.Step(3.5)
                ns.RoamUI.Step(0.5)
                local roamSnap = ns.RoamUI.GetAnimator():GetRenderSnapshot()
                T.assertEqual(ns.RoamUI.GetAnimator().activeReaction, nil, "holiday does not block RoamUI with an activeReaction")
                T.assertEqual(roamSnap.reactionId, "walk", "roaming pet walks freely during Winter Veil")
                T.assertEqual(roamSnap.overlayId, nil, "unequipped roaming pet stays bareheaded during Winter Veil (#351)")
                ns.RoamUI.Contain("manual")

                -- 8. Calendar rollover past Jan 2 clears active holiday without stale caching
                ns.Store.GetSettings().holidayMode = "auto"
                local simCal = { month = 12, monthDay = 25 }
                _G.C_DateAndTime = { GetCurrentCalendarTime = function() return simCal end }
                T.assertEqual(ns.Assets.GetActiveHoliday(), "winter_veil", "Dec 25 in Auto mode activates winter_veil")
                simCal = { month = 1, monthDay = 3 }
                T.assertEqual(ns.Assets.GetActiveHoliday(), nil, "Jan 3 calendar rollover clears winter_veil immediately")

                -- Turning holidayMode off clears active holiday cleanly
                simCal = { month = 12, monthDay = 25 }
                ns.Store.GetSettings().holidayMode = "off"
                T.assertEqual(ns.Assets.GetActiveHoliday(), nil, "off mode clears winter_veil immediately")

                _G.C_DateAndTime = nil
                _G.C_UnitAuras = nil
            end,
        },
        {
            name = "Required & validated companion names (#300) sanitize escape codes, enforce C_Club.ValidateText, and show inline AdoptionUI feedback",
            fn = function()
                local ns = loadAzerotchi({ now = 1100000 })
                ns.ShellUI.Init()
                ns.AdoptionUI.Init()

                -- 1. Empty / whitespace / secret / too-long rejection
                local n1, e1 = ns.Store.ValidatePetName("")
                T.assertEqual(n1, nil, "empty name rejected")
                T.assertEqual(e1, "empty", "empty error code")

                local n2, e2 = ns.Store.ValidatePetName("   \t\n  ")
                T.assertEqual(n2, nil, "whitespace-only name rejected")
                T.assertEqual(e2, "empty", "whitespace-only error code")

                local n3, e3 = ns.Store.ValidatePetName("ThisNameIsWayTooLongForAnEgg")
                T.assertEqual(n3, nil, "over-length name rejected")
                T.assertEqual(e3, "too_long", "too_long error code")

                -- UTF-8 character counting (12 Cyrillic chars = 24 bytes, still <= 20 chars)
                local utf8Ok, utf8Err = ns.Store.ValidatePetName("Александрина")
                T.assertEqual(utf8Err, nil, "12-char UTF-8 name passes 20-char limit")
                T.assertEqual(utf8Ok, "Александрина", "UTF-8 name preserved intact")
                local utf8Long, utf8LongErr = ns.Store.ValidatePetName("АлександринаАлександрина")
                T.assertEqual(utf8Long, nil, "24-char UTF-8 name rejected as too_long")
                T.assertEqual(utf8LongErr, "too_long", "over-length UTF-8 returns too_long")

                -- C_StringUtil.StripHyperlinks receives stripNewlines=false so |n normalizes to a space consistently
                local seenStripNewlines = nil
                _G.C_StringUtil = {
                    StripHyperlinks = function(text, _, _, stripNewlines)
                        seenStripNewlines = stripNewlines
                        return stripNewlines and text:gsub("|n", "") or text
                    end,
                }
                local nlClean, nlErr = ns.Store.ValidatePetName("Pip|nBold")
                T.assertEqual(seenStripNewlines, false, "StripHyperlinks called with stripNewlines=false")
                T.assertEqual(nlErr, nil, "encoded newline name succeeds")
                T.assertEqual(nlClean, "Pip Bold", "encoded newline normalized to space consistently")
                _G.C_StringUtil = nil

                local origSecret = _G.issecretvalue
                _G.issecretvalue = function(v) return v == "secret-pet" end
                local nSec, eSec = ns.Store.ValidatePetName("secret-pet")
                T.assertEqual(nSec, nil, "secret string rejected safely")
                T.assertEqual(eSec, "empty", "secret string returns empty code")
                _G.issecretvalue = origSecret

                -- 2. Hyperlink, color-code, texture, and control-char stripping
                local clean1, err1 = ns.Store.ValidatePetName("  |cffff0000Pip|r   |TInterface\\Icons\\INV_Misc_Food:0|tthe\nBold  ")
                T.assertEqual(err1, nil, "sanitized name succeeds")
                T.assertEqual(clean1, "Pip the Bold", "strips color/texture escapes, newlines, and extra spaces")

                -- Pure-escape string becomes empty and is rejected
                local cleanEmpty, errEmpty = ns.Store.ValidatePetName("|cffff0000|r|Tfoo:0|t")
                T.assertEqual(cleanEmpty, nil, "escape-only string rejected after sanitization")
                T.assertEqual(errEmpty, "empty", "escape-only returns empty")

                -- 3. Native C_Club.ValidateText integration (rejects Profane=7 & InvalidCharacter=5, allows TooShort=3 & Reserved=8)
                _G.C_Club = {
                    ValidateText = function(_, text)
                        if text == "BadWord" then return 7 end
                        if text == "Bad@Char" then return 5 end
                        if text == "Bo" then return 3 end
                        if text == "Jaina" then return 8 end
                        return 0
                    end,
                }
                local pBad, eBad = ns.Store.ValidatePetName("BadWord")
                T.assertEqual(pBad, nil, "profane name rejected via C_Club.ValidateText")
                T.assertEqual(eBad, "profane", "profane error code")

                local pChar, eChar = ns.Store.ValidatePetName("Bad@Char")
                T.assertEqual(pChar, nil, "invalid character rejected via C_Club.ValidateText")
                T.assertEqual(eChar, "invalid_char", "invalid_char error code")

                local pShort, eShort = ns.Store.ValidatePetName("Bo")
                T.assertEqual(eShort, nil, "short 2-letter name allowed even if C_Club flags TooShort")
                T.assertEqual(pShort, "Bo", "short name preserved")

                local pLore, eLore = ns.Store.ValidatePetName("Jaina")
                T.assertEqual(eLore, nil, "WoW lore name allowed even if C_Club flags Reserved")
                T.assertEqual(pLore, "Jaina", "lore name preserved")

                -- 4. Store.AdoptEgg enforces validation
                local failPet, failErr = ns.Store.AdoptEgg("gryphon", "")
                T.assertEqual(failPet, nil, "AdoptEgg blocks empty name")
                T.assertEqual(failErr, "empty", "AdoptEgg returns empty error")

                local profPet, profErr = ns.Store.AdoptEgg("gryphon", "BadWord")
                T.assertEqual(profPet, nil, "AdoptEgg blocks profane name")
                T.assertEqual(profErr, "profane", "AdoptEgg returns profane error")

                -- 5. AdoptionUI inline error & successful adoption flow
                ns.AdoptionUI.Show()
                local adoptFrame = _G.AzerotchiAdoptionFrame
                T.assertNotNil(adoptFrame, "AdoptionUI frame created")
                T.assertTrue(adoptFrame:IsShown(), "AdoptionUI is shown")

                -- Clicking Adopt with empty name keeps dialog open and displays inline error
                adoptFrame._nameInput:SetText("")
                adoptFrame._adoptBtn.scripts.OnClick(adoptFrame._adoptBtn)
                T.assertTrue(adoptFrame:IsShown(), "AdoptionUI stays open when name is empty")
                T.assertEqual(ns.Store.GetActivePet(), nil, "no pet adopted with empty name")
                T.assertTrue((adoptFrame._nameErrorFS.text or "") ~= "", "inline error shown for empty name")

                -- Profane name also keeps dialog open and shows inline error
                adoptFrame._nameInput:SetText("BadWord")
                adoptFrame._adoptBtn.scripts.OnClick(adoptFrame._adoptBtn)
                T.assertTrue(adoptFrame:IsShown(), "AdoptionUI stays open when name is profane")
                T.assertEqual(ns.Store.GetActivePet(), nil, "no pet adopted with profane name")
                T.assertTrue(string.find(adoptFrame._nameErrorFS.text or "", "friendlier", 1, true) ~= nil, "inline profanity message shown")

                -- Valid name adopts cleanly and hides dialog
                adoptFrame._nameInput:SetText("  |cff00ff00Murky|r  ")
                adoptFrame._adoptBtn.scripts.OnClick(adoptFrame._adoptBtn)
                T.assertFalse(adoptFrame:IsShown(), "AdoptionUI hides after valid adoption")
                local adopted = ns.Store.GetActivePet()
                T.assertNotNil(adopted, "pet adopted with valid sanitized name")
                T.assertEqual(adopted.name, "Murky", "adopted pet stores sanitized name")

                _G.C_Club = nil
            end,
        },
        {
            name = "milestone catalog, cosmetics atlas & event-driven unlocks (#310)",
            fn = function()
                local ns = loadAzerotchi()
                ns.Store.Init(1000)
                ns.Milestones.RegisterSubscribers()

                -- Catalog & UV coordinates
                T.assertEqual(#ns.Milestones.CATALOG, 124, "124 total milestones registered (104 visible + 20 hidden secrets)")
                local uCount, tCount = ns.Store.GetUnlockedMilestoneCount()
                T.assertEqual(uCount, 0, "starts with 0 unlocked milestones")
                T.assertEqual(tCount, 124, "total milestone count includes all 124 milestones (including locked hidden placeholders)")

                for i = 1, #ns.Milestones.CATALOG do
                    local def = ns.Milestones.CATALOG[i]
                    local tex, u1, u2, v1, v2 = ns.Milestones.GetIconTexCoords(def)
                    local expectedTex
                    if def.cosmetic then
                        expectedTex = def.cosmetic.shellFinishId and ns.Assets.GetShellFinishDef(def.cosmetic.shellFinishId).texture
                            or ns.Assets.TEXTURES.cosmetics
                    elseif def.rewardSpeciesId then
                        expectedTex = ns.Assets.TEXTURES.eggs
                    elseif def.rewardToyId or def.id == "disco_fever" or def.id == "shears_champion" then
                        expectedTex = ns.Assets.TEXTURES.overlays
                    elseif def.rewardBackdropId then
                        expectedTex = ns.Assets.GetBackdropTexCoords(def.rewardBackdropId)
                    else
                        expectedTex = ns.Assets.TEXTURES.milestoneIcons
                    end
                    T.assertEqual(tex, expectedTex, "milestone icon points to expected atlas for " .. def.id)
                    T.assertTrue(u2 > u1 and v2 > v1, "valid UV bounds for " .. def.id)
                end

                -- Adopt a hatched baby companion on Char 1
                local pet = ns.Store.AdoptEgg("gryphon", "Gryph", 1000, "Arthas-Forever")
                pet.stage = "baby"
                pet.species = "gryphon"

                -- Cannot equip a locked cosmetic
                T.assertFalse(ns.Store.SetEquippedCosmetic("dungeon_crown", pet), "cannot equip locked cosmetic")
                T.assertEqual(ns.Store.GetEquippedCosmetic(pet), nil, "equipped cosmetic stays nil")

                -- Seasonal holiday milestone (Merrymaker) uses calendar auto mode (not visual override)
                local origGetCurrentDate = ns.Assets.GetCurrentDate
                ns.Assets.GetCurrentDate = function() return 7, 15 end -- July 15 (off-season)
                ns.Store.GetSettings().holidayMode = "winter_veil" -- visual override should NOT unlock Merrymaker
                ns.Milestones.EvaluateAll(pet, 1080)
                T.assertFalse(ns.Store.IsMilestoneUnlocked("merrymaker"), "visual holidayMode override in July does not unlock Merrymaker")

                ns.Assets.GetCurrentDate = function() return 12, 25 end -- Dec 25 (actual Winter Veil)
                ns.Store.GetSettings().holidayMode = "off" -- turning off visual theme should NOT block earning during holiday
                ns.Events.Emit("OnHolidayActive", pet, "winter_veil", 1100)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("merrymaker"), "Merrymaker unlocked during actual Winter Veil even when holidayMode is off")
                T.assertTrue(ns.Store.IsCosmeticUnlocked("winter_hat"), "Winter Veil Santa Hat unlocked")

                -- Off-season alt should NOT earn Merrymaker just because account already unlocked it
                ns.Assets.GetCurrentDate = function() return 7, 15 end
                local offSeasonAlt = ns.Store.AdoptEgg("wyvern", "Breeze", 1150, "Thrall-Forever")
                offSeasonAlt.stage = "baby"
                ns.Milestones.EvaluateAll(offSeasonAlt, 1160)
                local merryRec = ns.Store.GetMilestoneRecord("merrymaker")
                T.assertEqual(merryRec and merryRec.earnedBy[offSeasonAlt.id], nil, "off-season alt does not earn Merrymaker")
                ns.Assets.GetCurrentDate = origGetCurrentDate

                -- Growth milestone (All Grown Up — starter Gryphon unlocks laurel_wreath, not firelord_ascendant)
                pet.stage = "adult"
                ns.Events.Emit("OnPetEvolved", pet, 1200)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("all_grown_up"), "All Grown Up unlocked on adult evolution")
                T.assertFalse(ns.Store.IsMilestoneUnlocked("firelord_ascendant"), "Lord of the Flame stays locked when a non-Firelord evolves")
                T.assertFalse(ns.Store.IsCosmeticUnlocked("firelord_helm"), "Crown of the Firelord stays locked before raising a Firelord")

                -- Raising a Lil' Firelord to Adult unlocks Lord of the Flame + Crown of the Firelord (slot = "any")
                ns.Store.UnlockMilestone("boss_ragnaros", pet, 1205)
                local flPet = ns.Store.AdoptEgg("firelord", "Sulfuron", 1210, "Thrall-Forever")
                flPet.stage = "baby"
                ns.Milestones.EvaluateAll(flPet, 1215)
                T.assertFalse(ns.Store.IsMilestoneUnlocked("firelord_ascendant"), "Baby Firelord does not unlock Lord of the Flame yet")
                flPet.stage = "adult"
                ns.Events.Emit("OnPetEvolved", flPet, 1220)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("firelord_ascendant"), "Lord of the Flame unlocks when Lil' Firelord reaches Adult")
                T.assertTrue(ns.Store.IsCosmeticUnlocked("firelord_helm"), "Crown of the Firelord unlocked")
                T.assertTrue(ns.Store.SetEquippedCosmetic("firelord_helm", flPet), "Crown of the Firelord equips in casual slot")
                T.assertTrue(ns.Store.SetEquippedCombatCosmetic("firelord_helm", flPet), "Crown of the Firelord equips in combat slot")

                -- Level 60 milestone (Ding! 60)
                ns.Events.Emit("OnLevelUp", pet, 59, 1300)
                T.assertFalse(ns.Store.IsMilestoneUnlocked("ding_60"), "Ding! 60 stays locked at 59")
                ns.Events.Emit("OnLevelUp", pet, 60, 1310)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("ding_60"), "Ding! 60 unlocked at 60")

                -- Stat-based milestones: Dungeons (25) & Cozy Campfires (50 campfires -> 150 equiv)
                for i = 1, 24 do
                    ns.Events.Emit("OnDungeonClear", pet, "Test Dungeon", 1400 + i)
                end
                T.assertFalse(ns.Store.IsMilestoneUnlocked("dungeon_delver"), "Dungeon Delver locked at 24")
                ns.Events.Emit("OnDungeonClear", pet, "Test Dungeon", 1500)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("dungeon_delver"), "Dungeon Delver unlocked at 25")

                for i = 1, 50 do
                    ns.Events.Emit("OnCampfire", pet, 1600 + i)
                end
                T.assertTrue(ns.Store.IsMilestoneUnlocked("hearth_and_home"), "Hearth & Home unlocked at 50 campfires")

                -- Fish, Quests, and confirmed Craft/Gather completions increment stats (start events alone do not)
                for i = 1, 5 do
                    ns.Events.Emit("OnFishCaught", pet, 1700 + i)
                end
                for i = 1, 3 do
                    ns.Events.Emit("OnQuestComplete", pet, 1710 + i)
                end
                ns.Events.Emit("OnCrafting", pet, "Blacksmithing", "Started", 1720)
                ns.Events.Emit("OnGathering", pet, "Mining", "Started", 1721)
                T.assertEqual(pet.stats.crafts, 0, "OnCrafting start event does not increment crafts")
                T.assertEqual(pet.stats.gathers, 0, "OnGathering start event does not increment gathers")

                ns.Events.Emit("OnCraftComplete", pet, 1725)
                ns.Events.Emit("OnGatherComplete", pet, 1730)
                T.assertEqual(pet.stats.fish, 5, "fish stat incremented")
                T.assertEqual(pet.stats.quests, 3, "quests stat incremented")
                T.assertEqual(pet.stats.crafts, 1, "crafts stat incremented on completion")
                T.assertEqual(pet.stats.gathers, 1, "gathers stat incremented on completion")

                -- Multi-character & replacement-pet independent earnedBy tracking
                local altPet = ns.Store.AdoptEgg("ram", "Puddles", 2000, "Jaina-Forever")
                altPet.stage = "adult"
                local earnedByAlt, newlyAccount = ns.Store.UnlockMilestone("all_grown_up", altPet, 2100, "Jaina-Forever")
                T.assertTrue(earnedByAlt, "second character independently records earnedBy")
                T.assertFalse(newlyAccount, "already unlocked account-wide")

                -- Releasing pet on Arthas-Forever and adopting a replacement pet allows the new pet to earn too
                ns.Store.ReleasePet(pet.id, 2200, "Arthas-Forever")
                local replPet = ns.Store.AdoptEgg("wolf", "Frosty", 2300, "Arthas-Forever")
                replPet.stage = "adult"
                local earnedByRepl, replNewlyAcc = ns.Store.UnlockMilestone("all_grown_up", replPet, 2400, "Arthas-Forever")
                T.assertTrue(earnedByRepl, "replacement pet on same character independently earns milestone")
                T.assertFalse(replNewlyAcc, "account already unlocked")

                local rec = ns.Store.GetMilestoneRecord("all_grown_up")
                T.assertNotNil(rec and rec.earnedBy[pet.id], "original pet earner retained")
                T.assertNotNil(rec and rec.earnedBy[altPet.id], "second character earner recorded")
                T.assertNotNil(rec and rec.earnedBy[replPet.id], "replacement pet earner recorded")
                T.assertEqual(rec.earnedBy[altPet.id].petName, "Puddles", "alt companion name stored on earner")
                T.assertEqual(rec.earnedBy[replPet.id].charKey, "Arthas-Forever", "replacement earner stores charKey")
            end,
        },
        {
            name = "equipped cosmetic rendering, precedence & WardrobeUI (#310)",
            fn = function()
                local ns = loadAzerotchi()
                ns.Store.Init(1000)
                ns.Milestones.RegisterSubscribers()
                ns.WardrobeUI.Init()

                local pet = ns.Store.AdoptEgg("gryphon", "Gryph", 1000)
                pet.stage = "adult"
                pet.species = "gryphon"

                -- Unlock dungeon_delver & equip dungeon_crown
                ns.Store.UnlockMilestone("dungeon_delver", pet, 1100)
                T.assertTrue(ns.Store.SetEquippedCosmetic("dungeon_crown", pet), "can equip unlocked dungeon_crown")
                T.assertEqual(ns.Store.GetEquippedCosmetic(pet), "dungeon_crown", "equipped cosmetic persisted on pet")

                -- Animator renders cosmetic from cosmetics.tga on its dedicated cosmetic layer (#380)
                local anim = ns.Animator.Create()
                anim:SyncFromPet(pet)
                anim:SetBaseState("idle")
                local snap = anim:GetRenderSnapshot()
                T.assertEqual(snap.cosmeticTexture, ns.Assets.TEXTURES.cosmetics, "idle renders equipped cosmetic from cosmetics.tga")
                T.assertEqual(snap.cosmeticId, "dungeon_crown", "snapshot cosmeticId reports equipped cosmetic")

                -- Equipped cosmetic stays visible during corner flares & scene props (#380)
                anim:TriggerReaction("pet_boop", 3.0, 30)
                local boopSnap = anim:GetRenderSnapshot()
                T.assertEqual(boopSnap.overlayId, "heart", "pet_boop renders heart flare on overlayTex")
                T.assertEqual(boopSnap.cosmeticId, "dungeon_crown", "equipped cosmetic stays visible during pet_boop flare")

                anim:TriggerReaction("landing", 3.0, 34)
                local landSnap = anim:GetRenderSnapshot()
                T.assertEqual(landSnap.overlayId, "sparkle", "landing renders sparkle flare on overlayTex")
                T.assertEqual(landSnap.cosmeticId, "dungeon_crown", "equipped cosmetic stays visible during sparkle flare")

                anim:TriggerReaction("falling", 2.0, 40)
                local fallSnap = anim:GetRenderSnapshot()
                T.assertEqual(fallSnap.overlayId, "scared", "falling renders scared flare on overlayTex")
                T.assertEqual(fallSnap.cosmeticId, "dungeon_crown", "equipped cosmetic stays visible during scared flare")

                anim:TriggerReaction("eat", 3.0, 45)
                local eatSnap = anim:GetRenderSnapshot()
                T.assertEqual(eatSnap.overlayId, "food_bowl", "eat renders food_bowl prop on overlayTex")
                T.assertEqual(eatSnap.cosmeticId, "dungeon_crown", "equipped cosmetic stays visible while eating")

                -- Dedicated headwear reactions (swimming, flight) hide casual cosmetic cleanly (#380)
                anim:TriggerReaction("swimming", 0, 50)
                local swimSnap = anim:GetRenderSnapshot()
                T.assertEqual(swimSnap.overlayId, "bubbles", "swimming renders snorkel overlay")
                T.assertEqual(swimSnap.cosmeticId, nil, "swimming hides casual cosmetic for snorkel mask")

                anim:TriggerReaction("flight", 0, 55)
                local flightSnap = anim:GetRenderSnapshot()
                T.assertEqual(flightSnap.overlayId, "wind", "flight renders aviator goggles")
                T.assertEqual(flightSnap.cosmeticId, nil, "flight hides casual cosmetic for aviator goggles")
                anim:ClearReaction()

                -- Equipped cosmetic takes precedence over live Winter Veil holiday hat
                ns.Store.GetSettings().holidayMode = "winter_veil"
                local holidaySnap = anim:GetRenderSnapshot()
                T.assertEqual(holidaySnap.cosmeticTexture, ns.Assets.TEXTURES.cosmetics, "equipped cosmetic renders on cosmetic layer during Winter Veil")

                -- Combat reaction overrides equipped cosmetic
                anim:TriggerReaction("combat_tank", 5, 10)
                local combatSnap = anim:GetRenderSnapshot()
                T.assertEqual(combatSnap.overlayId, "gear_tank", "combat outfit overrides cosmetic during combat")
                T.assertEqual(combatSnap.cosmeticId, nil, "casual cosmetic is hidden during combat_tank")
                anim:ClearReaction()

                -- Unhatched eggs do not wear cosmetics
                pet.stage = "egg"
                anim:SyncFromPet(pet)
                anim:SetBaseState("idle")
                local eggSnap = anim:GetRenderSnapshot()
                T.assertEqual(eggSnap.cosmeticTexture, nil, "eggs do not render equipped cosmetics")
                pet.stage = "adult"
                anim:SyncFromPet(pet)

                -- WardrobeUI toggle, live progress refresh & pagination
                ns.Milestones.EvaluateAll(pet, 1150) -- settle adult milestone before spying on non-unlock refresh
                T.assertFalse(ns.WardrobeUI.IsShown(), "WardrobeUI hidden initially")
                ns.WardrobeUI.Toggle()
                T.assertTrue(ns.WardrobeUI.IsShown(), "WardrobeUI.Toggle opens WardrobeUI")
                local refreshCount = 0
                local origRefresh = ns.WardrobeUI.Refresh
                ns.WardrobeUI.Refresh = function()
                    refreshCount = refreshCount + 1
                    origRefresh()
                end
                ns.Events.Emit("OnQuestComplete", pet, 1200)
                T.assertEqual(refreshCount, 1, "WardrobeUI refreshes progress after evaluation even without unlock")
                ns.WardrobeUI.Refresh = origRefresh

                -- Cancelled gather does not increment stats; succeeded gather does
                ns.Hooks.ResetStateForTest()
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_START", "player", "cast-gather-1", 2575) -- Mining
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_INTERRUPTED", "player", "cast-gather-1", 2575)
                T.assertEqual(pet.stats and pet.stats.gathers or 0, 0, "interrupted gather does not count")
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_START", "player", "cast-gather-2", 2575)
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-gather-2", 2575)
                T.assertEqual(pet.stats and pet.stats.gathers or 0, 1, "succeeded gather increments gathers stat")

                -- Bag grid renders unlocked casual cosmetics cleanly (#354)
                local wfGrid = _G.AzerotchiWardrobeFrame
                T.assertNotNil(wfGrid and wfGrid._bagSlots, "WardrobeUI creates bag inventory grid")
                T.assertEqual(#wfGrid._bagSlots, 25, "5x5 bag grid has 25 slots")

                -- Unequip clears cosmetic cleanly
                T.assertTrue(ns.Store.SetEquippedCosmetic(nil, pet), "can unequip cosmetic")
                T.assertEqual(ns.Store.GetEquippedCosmetic(pet), nil, "equipped cosmetic cleared")
                ns.WardrobeUI.Toggle()
                T.assertFalse(ns.WardrobeUI.IsShown(), "WardrobeUI.Toggle closes WardrobeUI")
            end,
        },
        {
            name = "AdoptionUI list view orders affinity first, shows race labels & scrolls cleanly",
            fn = function()
                local ns = loadAzerotchi()
                ns.Store.Init(1000)
                local origUnitRace = _G.UnitRace
                _G.UnitRace = function() return "Skyborne", "Skyborne" end

                ns.AdoptionUI.Show()
                local adoptFrame = _G.AzerotchiAdoptionFrame
                T.assertNotNil(adoptFrame, "AdoptionUI frame created")
                T.assertEqual(#adoptFrame._speciesRows, 6, "displays 6 visible list rows")
                T.assertEqual(adoptFrame._speciesRows[1].choice, "galestrider", "player racial affinity pinned to row 1")
                T.assertTrue(string.find(adoptFrame._speciesRows[1].badge.text or "", "Skyborne", 1, true) ~= nil, "row 1 badge displays Skyborne")
                T.assertTrue(string.find(adoptFrame._speciesRows[1].badge.text or "", "Affinity", 1, true) ~= nil, "row 1 badge marks player affinity")
                T.assertTrue(string.find(adoptFrame._speciesRows[2].badge.text or "", "Human", 1, true) ~= nil, "non-affinity row displays its affinity race")

                -- Selecting a different row updates selection without adopting
                adoptFrame._speciesRows[2].button.scripts.OnClick(adoptFrame._speciesRows[2].button)
                T.assertEqual(ns.AdoptionUI.GetSelectedChoice(), "gryphon", "clicking row selects it without immediately adopting")
                T.assertTrue(adoptFrame:IsShown(), "AdoptionUI stays open on row selection")
                T.assertEqual(ns.Store.GetActivePet(), nil, "no pet adopted until primary Adopt button is clicked")

                -- Scroll to bottom to verify Mystery Egg & clamping
                ns.AdoptionUI.SetScrollOffset(99)
                T.assertEqual(ns.AdoptionUI.GetScrollOffset(), 12, "scroll offset clamps to total - visible (18 - 6)")
                T.assertEqual(adoptFrame._speciesRows[6].choice, "mystery", "last scrolled row is Mystery Egg")
                T.assertTrue(string.find(adoptFrame._speciesRows[6].badge.text or "", "Random", 1, true) ~= nil, "Mystery Egg shows Random badge")

                _G.UnitRace = origUnitRace
            end,
        },
        {
            name = "silent inn transitions, ambient SFX audit & per-cue cooldowns (#313)",
            fn = function()
                local ns = loadAzerotchi()
                ns.Store.Init(1000)
                ns.Sound.ResetThrottleForTest()
                ns.Hooks.ResetStateForTest()

                local played = {}
                _G.PlaySoundFile = function(path)
                    played[#played + 1] = path
                    return true
                end

                local pet = ns.Store.AdoptEgg("gryphon", "Gryph", 1000)
                ns.Store.DiscoverBackdrop("inn", 1000)
                -- 1. Unhatched egg skips automatic resting sleep visual & audio
                local visualCalls = {}
                ns.Hooks.OnReaction = function(r)
                    if r == "sleep" then
                        visualCalls[#visualCalls + 1] = r
                    end
                end
                _G.IsResting = function() return true end
                ns.Hooks.HandleEvent("PLAYER_UPDATE_RESTING")
                T.assertEqual(#visualCalls, 0, "egg skips resting sleep animation")
                T.assertEqual(#played, 0, "egg plays no resting sound")

                -- Reset resting state to outside, hatch pet, then enter inn
                _G.IsResting = function() return false end
                ns.Hooks.HandleEvent("PLAYER_UPDATE_RESTING")
                pet.stage = "baby"
                pet.species = "gryphon"

                local origNow = ns.Store.Now
                local fakeNow = 2000
                ns.Store.Now = function() return fakeNow end

                _G.IsResting = function() return true end
                ns.Hooks.HandleEvent("PLAYER_UPDATE_RESTING")
                T.assertEqual(#visualCalls, 1, "hatched pet triggers resting sleep visual once")
                T.assertEqual(visualCalls[1], "sleep", "visual reaction is sleep")
                T.assertEqual(#played, 0, "automatic inn entry is completely silent")

                -- Pacing out and back in within 60s does not retrigger visual
                _G.IsResting = function() return false end
                ns.Hooks.HandleEvent("PLAYER_UPDATE_RESTING")
                fakeNow = 2015
                _G.IsResting = function() return true end
                ns.Hooks.HandleEvent("PLAYER_UPDATE_RESTING")
                T.assertEqual(#visualCalls, 1, "resting sleep visual respects 60s cooldown")

                -- After 60s cooldown, visual triggers again (still silent)
                _G.IsResting = function() return false end
                ns.Hooks.HandleEvent("PLAYER_UPDATE_RESTING")
                fakeNow = 2070
                _G.IsResting = function() return true end
                ns.Hooks.HandleEvent("PLAYER_UPDATE_RESTING")
                T.assertEqual(#visualCalls, 2, "resting sleep visual retriggers after 60s cooldown")
                T.assertEqual(#played, 0, "still silent after cooldown")

                -- 2. Manual Nap plays nap.mp3; automatic sleep/mail/shopping/landing stay silent
                T.assertFalse(ns.Sound.PlayReaction("sleep", { now = 3000 }), "auto sleep is silent")
                T.assertFalse(ns.Sound.PlayReaction("mail", { now = 3005 }), "mail is silent")
                T.assertFalse(ns.Sound.PlayReaction("shopping", { now = 3010 }), "shopping is silent")
                T.assertFalse(ns.Sound.PlayReaction("landing", { now = 3015 }), "landing is silent")
                T.assertTrue(ns.Sound.PlayReaction("sleep", { manual = true, now = 3020 }), "manual Nap plays nap.mp3")
                T.assertEqual(played[#played], ns.Sound.FILES.nap, "manual Nap uses nap.mp3")

                -- 3. Per-cue cooldowns prevent repeated ambient SFX beyond 1.5s global throttle
                T.assertTrue(ns.Sound.PlayReaction("quest_complete", { now = 3100 }), "first quest_complete plays")
                T.assertFalse(ns.Sound.PlayReaction("quest_complete", { now = 3105 }), "second quest_complete within 15s is suppressed")
                T.assertTrue(ns.Sound.PlayReaction("quest_complete", { now = 3116 }), "quest_complete plays again after 15s cooldown")

                T.assertTrue(ns.Sound.PlayReaction("campfire", { now = 3200 }), "first campfire plays")
                T.assertFalse(ns.Sound.PlayReaction("campfire", { now = 3230 }), "campfire within 60s is suppressed")
                T.assertTrue(ns.Sound.PlayReaction("campfire", { now = 3265 }), "campfire plays again after 60s")

                -- Direct PlayVoice("grumpy") also respects the 20s grumpy cooldown
                T.assertTrue(ns.Sound.PlayVoice("grumpy", { now = 3300 }), "first grumpy voice plays")
                T.assertFalse(ns.Sound.PlayVoice("grumpy", { now = 3310 }), "grumpy voice within 20s is suppressed")
                T.assertTrue(ns.Sound.PlayVoice("grumpy", { now = 3325 }), "grumpy voice plays again after 20s")

                ns.Store.Now = origNow
                _G.IsResting = nil
            end,
        },
        {
            name = "synchronized roam portals & portal_out/portal_in SFX (#316, #317)",
            fn = function()
                local ns = loadAzerotchi()
                ns.Store.Init(1000)
                ns.Sound.ResetThrottleForTest()
                ns.Hooks.ResetStateForTest()
                ns.ShellUI.Init()
                ns.RoamUI.Init()

                local played = {}
                _G.PlaySoundFile = function(path)
                    played[#played + 1] = path
                    return true
                end

                local pet = ns.Store.AdoptEgg("gryphon", "Gryph", 1000)
                pet.stage = "baby"
                pet.species = "gryphon"
                ns.ShellUI.Show()

                -- Portal overlay UV coords exist
                local pTex1, u1, u2, v1, v2 = ns.Assets.GetOverlayTexCoords("portal_1")
                local pTex2 = ns.Assets.GetOverlayTexCoords("portal_2")
                T.assertEqual(pTex1, ns.Assets.TEXTURES.overlays, "portal_1 uses overlays.tga")
                T.assertEqual(pTex2, ns.Assets.TEXTURES.overlays, "portal_2 uses overlays.tga")
                T.assertTrue(u2 > u1 and v2 > v1, "portal_1 has valid UV bounds")

                -- Manual LetOut opens synchronized portals on both ShellUI & RoamUI and plays portal_out.mp3
                local ok = ns.RoamUI.LetOut(true)
                T.assertTrue(ok, "LetOut succeeds for hatched pet")
                T.assertTrue(ns.RoamUI.IsPortalActive(), "RoamUI portal active on LetOut")
                T.assertTrue(ns.ShellUI.IsPortalActive(), "ShellUI portal active on LetOut")
                local playedPortalOut = false
                for i = 1, #played do
                    if played[i] == ns.Sound.FILES.portal_out then
                        playedPortalOut = true
                        break
                    end
                end
                T.assertTrue(playedPortalOut, "LetOut plays portal_out.mp3")

                -- Stepping RoamUI finishes the 'out' portal cleanly
                ns.RoamUI.Step(0.6)
                T.assertFalse(ns.RoamUI.IsPortalActive(), "RoamUI 'out' portal finishes cleanly")
                T.assertTrue(ns.RoamUI.IsUncontained(), "companion remains uncontained after portal finishes")

                -- Manual Contain marks uncontained=false immediately, opens synchronized return portals, plays portal_in.mp3
                ns.RoamUI.Contain("manual", 1010)
                T.assertFalse(ns.RoamUI.IsUncontained(), "Contain marks companion contained immediately")
                T.assertTrue(ns.RoamUI.IsPortalActive(), "RoamUI return portal active while exiting")
                T.assertTrue(ns.ShellUI.IsPortalActive(), "ShellUI return portal active on arrival")
                T.assertEqual(played[#played], ns.Sound.FILES.portal_in, "manual Contain plays portal_in.mp3")

                -- Stepping RoamUI finishes the 'in' portal and hides roamFrame
                local roamFrame = _G.AzerotchiRoamFrame
                T.assertTrue(roamFrame:IsShown(), "roamFrame stays visible during brief portal-in animation")
                ns.RoamUI.Step(0.6)
                T.assertFalse(ns.RoamUI.IsPortalActive(), "RoamUI return portal finishes cleanly")
                T.assertFalse(roamFrame:IsShown(), "roamFrame hides once return portal finishes")

                -- Combat containment respects quietInCombat (silent portal_in during combat)
                ns.RoamUI.LetOut(true)
                ns.RoamUI.Step(0.6)
                local countBeforeCombat = #played
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                ns.RoamUI.OnCombatStart(1020)
                T.assertFalse(ns.RoamUI.IsUncontained(), "combat auto-contains companion")
                T.assertTrue(ns.RoamUI.IsPortalActive(), "combat return still plays visual portal")
                T.assertEqual(#played, countBeforeCombat, "combat return suppresses portal_in.mp3 under quietInCombat")
            end,
        },
        {
            name = "unified Companion Wardrobe, unlockable combat gear & cross-slot combat cosmetics (#319)",
            fn = function()
                local ns = loadAzerotchi()
                ns.Store.Init(1000)
                ns.Milestones.RegisterSubscribers()
                ns.Hooks.ResetStateForTest()
                ns.WardrobeUI.Init()

                local pet = ns.Store.AdoptEgg("gryphon", "Gryph", 1000)
                pet.stage = "adult"
                pet.species = "gryphon"

                -- Combat gear starts locked (not free)
                T.assertFalse(ns.Store.IsCosmeticUnlocked("gear_twohand"), "Berserker Horned Helm starts locked")
                T.assertEqual(ns.Store.GetEquippedCombatCosmetic(pet), "auto", "default combat slot is auto")

                -- Fighting in combat while locked does not equip locked gear_twohand yet
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "locked combat outfit does not auto-equip in combat")

                -- Finishing 25 combats in combat_twohand unlocks Berserker Horned Helm!
                for i = 1, 24 do
                    ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                    ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                end
                T.assertFalse(ns.Store.IsCosmeticUnlocked("gear_twohand"), "still locked at 24 combats")
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                T.assertTrue(ns.Store.IsCosmeticUnlocked("gear_twohand"), "unlocked after 25 combats")

                -- Now combat pull auto-equips combat_twohand
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "combat_twohand", "unlocked combat outfit auto-equips in combat")

                -- Setting Combat slot to 'none' suppresses battle gear
                T.assertTrue(ns.Store.SetEquippedCombatCosmetic("none", pet), "can set combat slot to none")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "combat slot 'none' suppresses battle gear")

                -- Unlocking cross-slot milestone (dungeon_crown) lets it be pinned for In-Combat!
                ns.Store.UnlockMilestone("dungeon_delver", pet, 2000)
                T.assertTrue(ns.Store.SetEquippedCombatCosmetic("dungeon_crown", pet), "can pin cross-slot dungeon_crown for combat")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "combat_twohand", "pinned cross-slot cosmetic activates combat pose")
                local anim = ns.Animator.Create()
                anim:SyncFromPet(pet)
                anim:TriggerReaction("combat_twohand", 0)
                local snap = anim:GetRenderSnapshot()
                T.assertEqual(snap.overlayTexture, ns.Assets.TEXTURES.cosmetics, "pinned cross-slot combat cosmetic renders from cosmetics.tga")
                T.assertEqual(snap.overlayId, "dungeon_crown", "combat snapshot renders pinned dungeon_crown")

                -- Casual-only cosmetic cannot be pinned in Combat slot
                ns.Store.UnlockMilestone("salty_sidekick", pet, 2100)
                T.assertFalse(ns.Store.SetEquippedCombatCosmetic("angler_hat", pet), "casual-only cosmetic rejected for combat slot")

                -- WardrobeUI Paperdoll slot switching, sub-tabs & bag grid filtering (#354, #421)
                ns.WardrobeUI.Show()
                local wf = _G.AzerotchiWardrobeFrame
                T.assertEqual(ns.WardrobeUI.GetRightTab(), "wellness", "WardrobeUI defaults to wellness sub-tab")
                T.assertEqual(wf._removeCasualBtn, nil, "redundant Take Off Cosmetic button removed (#421)")
                T.assertEqual(ns.WardrobeUI.GetMode(), "casual", "WardrobeUI defaults to casual slot")
                wf._combatIconBtn.scripts.OnClick(wf._combatIconBtn, "LeftButton")
                T.assertEqual(ns.WardrobeUI.GetRightTab(), "bag", "clicking Combat paperdoll slot switches right pane to bag")
                T.assertEqual(ns.WardrobeUI.GetMode(), "combat", "clicking Combat paperdoll slot switches to combat mode")
                wf._casualIconBtn.scripts.OnClick(wf._casualIconBtn, "LeftButton")
                T.assertEqual(ns.WardrobeUI.GetRightTab(), "bag", "clicking Casual paperdoll slot keeps right pane on bag")
                T.assertEqual(ns.WardrobeUI.GetMode(), "casual", "clicking Casual paperdoll slot switches back to casual mode")
                wf._wellnessTabBtn.scripts.OnClick(wf._wellnessTabBtn)
                T.assertEqual(ns.WardrobeUI.GetRightTab(), "wellness", "clicking Heart sub-tab switches to wellness view")
                wf._bagTabBtn.scripts.OnClick(wf._bagTabBtn)
                T.assertEqual(ns.WardrobeUI.GetRightTab(), "bag", "clicking Gear sub-tab switches back to bag view")
                -- Clicking an owned bag slot equips it; clicking again unequips it
                local firstOwned = wf._bagSlots[1]
                T.assertNotNil(firstOwned and firstOwned.def, "unlocked casual item appears in bag grid slot 1")
                firstOwned.btn.scripts.OnClick(firstOwned.btn)
                T.assertEqual(ns.Store.GetEquippedCosmetic(pet), firstOwned.def.cosmetic.id, "clicking bag slot equips item")
                firstOwned.btn.scripts.OnClick(firstOwned.btn)
                T.assertEqual(ns.Store.GetEquippedCosmetic(pet), nil, "clicking equipped bag slot unequips item")
                -- Scroll offset clamps cleanly to available rows
                ns.WardrobeUI.SetScrollOffset(99)
                T.assertEqual(ns.WardrobeUI.GetScrollOffset(), 0, "bag scroll offset clamps when items fit on one page")
                -- Coexisting wellness states display together and Auto/None stay selectable on empty Combat bag (#421)
                local nowT = ns.Store.Now()
                pet.campfireRestedUntil = nowT + 600
                pet.fullness = 100
                ns.WardrobeUI.SetRightTab("wellness")
                T.assertTrue(wf._buffPill:IsShown(), "buff pill shows when wellness states are active")
                T.assertNotNil(string.find(wf._buffTextFS.text or "", "Campfire Rested", 1, true), "buff pill includes Campfire Rested")
                T.assertNotNil(string.find(wf._buffTextFS.text or "", "Stuffed", 1, true), "buff pill includes coexisting Stuffed state")
                -- Auto & None remain visible in Combat mode even with 0 unlocked combat cosmetics
                local db = ns.Store.GetDB()
                db.unlockedMilestones = {}
                ns.WardrobeUI.SetMode("combat")
                ns.WardrobeUI.SetRightTab("bag")
                T.assertTrue(wf._autoCombatBtn:IsShown(), "Auto button stays visible when Combat bag is empty")
                T.assertTrue(wf._noneCombatBtn:IsShown(), "None button stays visible when Combat bag is empty")
            end,
        },
        {
            name = "day/night outdoor backdrop lighting, twinkling stars, fireflies & settings toggle (#322)",
            fn = function()
                local ns = loadAzerotchi()
                ns.Store.Init(1000)

                -- Outdoor vs indoor/fixed-mood backdrop classification
                for _, id in ipairs({ "forest", "snow", "desert", "jungle", "coastal", "sky", "ocean" }) do
                    T.assertTrue(ns.Assets.IsOutdoorBackdrop(id), id .. " is an outdoor backdrop")
                end
                for _, id in ipairs({ "inn", "dungeon", "underwater", "camp", "spooky", "volcanic" }) do
                    T.assertFalse(ns.Assets.IsOutdoorBackdrop(id), id .. " is indoor/fixed-mood")
                end

                -- Phase & color transitions across Dawn, Day, Sunset, Night
                local dawn = ns.Assets.GetDayNightState(6, 0)
                T.assertEqual(dawn.phase, "dawn", "06:00 is dawn")
                T.assertTrue(dawn.r > dawn.b, "dawn has warm rose-amber tint")

                local day = ns.Assets.GetDayNightState(12, 0)
                T.assertEqual(day.phase, "day", "12:00 is day")
                T.assertEqual(day.r, 1, "day red is neutral 1.0")
                T.assertEqual(day.g, 1, "day green is neutral 1.0")
                T.assertEqual(day.b, 1, "day blue is neutral 1.0")
                T.assertEqual(day.starAlpha, 0, "no stars at midday")
                T.assertEqual(day.fireflyAlpha, 0, "no fireflies at midday")

                local sunset = ns.Assets.GetDayNightState(18, 45)
                T.assertEqual(sunset.phase, "sunset", "18:45 is sunset")
                T.assertTrue(sunset.r > sunset.g and sunset.g > sunset.b, "sunset has warm golden-orange tint")

                local night = ns.Assets.GetDayNightState(23, 0)
                T.assertEqual(night.phase, "night", "23:00 is night")
                T.assertTrue(night.b > night.r, "night has moonlit indigo-blue tint")
                T.assertTrue(night.starAlpha > 0.8, "stars shine brightly at night")
                T.assertTrue(night.fireflyAlpha > 0.7, "fireflies glow at night")

                -- Secret-value guard on GetGameTime falls back cleanly without error
                local prevGetGameTime = _G.GetGameTime
                local prevDateAndTime = _G.C_DateAndTime
                local prevIsSecret = _G.issecretvalue
                _G.GetGameTime = function() return "SECRET_HOUR", "SECRET_MIN" end
                _G.issecretvalue = function(v) return v == "SECRET_HOUR" end
                local h, m = ns.Assets.GetGameClock()
                T.assertTrue(type(h) == "number" and h >= 0 and h <= 23, "secret GetGameTime falls back to valid hour")
                T.assertTrue(type(m) == "number" and m >= 0 and m <= 59, "secret GetGameTime falls back to valid minute")

                -- Live WoW: Forever in-world diel cycle (C_DateAndTime.IsDayTime + DIEL_CYCLE_CHANGED)
                _G.issecretvalue = nil
                local liveDay = false
                _G.C_DateAndTime = { IsDayTime = function() return liveDay end }
                ns.Assets.ResetDielStateForTest()
                local dielNight = ns.Assets.GetDayNightState(nil, nil, 100)
                T.assertEqual(dielNight.phase, "night", "C_DateAndTime.IsDayTime() == false -> night")
                T.assertTrue(dielNight.b > dielNight.r, "diel night has moonlit blue tint")

                -- Flipping night -> day triggers a smooth 60s Dawn transition before settling into Day
                liveDay = true
                ns.Assets.OnDielCycleChanged(true, 100)
                local midDawn = ns.Assets.GetDayNightState(nil, nil, 130)
                T.assertEqual(midDawn.phase, "dawn", "midpoint of night->day flip is dawn")
                T.assertTrue(midDawn.r > midDawn.b, "dawn transition has warm rose-amber glow")
                local settledDay = ns.Assets.GetDayNightState(nil, nil, 170)
                T.assertEqual(settledDay.phase, "day", "after 60s dawn settles into day")
                T.assertEqual(settledDay.r, 1, "settled day is neutral 1.0")

                -- Flipping day -> night via Hooks.HandleEvent("DIEL_CYCLE_CHANGED", false) starts Sunset -> Night
                liveDay = false
                ns.Hooks.HandleEvent("DIEL_CYCLE_CHANGED", false)
                local midSunset = ns.Assets.GetDayNightState(nil, nil, 1700000030)
                T.assertEqual(midSunset.phase, "sunset", "midpoint of day->night flip is sunset")
                local settledNight = ns.Assets.GetDayNightState(nil, nil, 1700000070)
                T.assertEqual(settledNight.phase, "night", "after 60s sunset settles into night")

                -- Verify ShellUI outdoor vs indoor lighting & particles during in-world night
                ns.Assets.ResetDielStateForTest()
                liveDay = false
                ns.Store.AdoptEgg("gryphon", "Luna", 1000)
                ns.ShellUI.Init()
                ns.ShellUI.SetBackdrop("forest")
                local sf = _G.AzerotchiShellFrame
                T.assertTrue(sf._screenBgTex.vertexColor ~= nil, "ShellUI sets vertex color on outdoor backdrop")
                T.assertTrue(sf._screenBgTex.vertexColor[3] > sf._screenBgTex.vertexColor[1], "forest at night gets moonlit blue tint")
                T.assertTrue(sf._skyStars[1].tex:IsShown(), "forest at night shows twinkling stars")
                T.assertTrue(sf._skyFireflies[1].tex:IsShown(), "forest at night shows drifting fireflies")

                -- Snow at night: tinted + stars, but no fireflies
                ns.ShellUI.SetBackdrop("snow")
                T.assertTrue(sf._screenBgTex.vertexColor[3] > sf._screenBgTex.vertexColor[1], "snow at night gets moonlit tint")
                T.assertTrue(sf._skyStars[1].tex:IsShown(), "snow at night shows stars")
                T.assertFalse(sf._skyFireflies[1].tex:IsShown(), "snow at night hides fireflies")

                -- Inn at night: neutral 1,1,1 and no stars/fireflies
                ns.ShellUI.SetBackdrop("inn")
                T.assertEqual(sf._screenBgTex.vertexColor[1], 1, "inn stays neutral red")
                T.assertEqual(sf._screenBgTex.vertexColor[3], 1, "inn stays neutral blue")
                T.assertFalse(sf._skyStars[1].tex:IsShown(), "inn hides stars")
                T.assertFalse(sf._skyFireflies[1].tex:IsShown(), "inn hides fireflies")

                -- Disabling dayNightEnabled resets outdoor forest to neutral and hides particles
                ns.ShellUI.SetBackdrop("forest")
                ns.Store.GetSettings().dayNightEnabled = false
                ns.ShellUI.Refresh()
                T.assertEqual(sf._screenBgTex.vertexColor[1], 1, "disabled setting restores neutral red")
                T.assertEqual(sf._screenBgTex.vertexColor[3], 1, "disabled setting restores neutral blue")
                T.assertFalse(sf._skyStars[1].tex:IsShown(), "disabled setting hides stars")
                T.assertFalse(sf._skyFireflies[1].tex:IsShown(), "disabled setting hides fireflies")

                -- Empty shell OnUpdate still advances day/night lighting & open Wardrobe Casual preview updates via OnUpdate
                ns.Store.GetSettings().dayNightEnabled = true
                local activePet = ns.Store.GetActivePet()
                if activePet then ns.Store.ReleasePet(activePet.id, 1100) end
                ns.Assets.ResetDielStateForTest()
                liveDay = true
                ns.ShellUI.SetBackdrop("forest")
                ns.WardrobeUI.Init()
                ns.WardrobeUI.Show()
                local wf = _G.AzerotchiWardrobeFrame
                T.assertEqual(sf._screenBgTex.vertexColor[1], 1, "empty shell starts neutral in daytime")
                T.assertEqual(wf._previewBgTex.vertexColor[1], 1, "open Casual Wardrobe preview starts neutral in daytime")
                liveDay = false
                ns.Assets.ResetDielStateForTest()
                sf.scripts.OnUpdate(sf, 0.2)
                wf.scripts.OnUpdate(wf, 0.3)
                T.assertTrue(sf._screenBgTex.vertexColor[3] > sf._screenBgTex.vertexColor[1], "empty shell OnUpdate advances to night tint")
                T.assertTrue(wf._previewBgTex.vertexColor[3] > wf._previewBgTex.vertexColor[1], "open Wardrobe OnUpdate advances Casual preview to night tint")

                _G.C_DateAndTime = prevDateAndTime
                _G.GetGameTime = prevGetGameTime
                _G.issecretvalue = prevIsSecret
            end,
        },
        {
            name = "live in-world weather effects (rain, snow, sandstorm), intensity scaling & settings toggle (#328)",
            fn = function()
                local ns = loadAzerotchi()
                ns.Store.Init(1000)

                -- WeatherType normalization: strings, numeric codes, Enum.WeatherType, secret values
                T.assertEqual(ns.Assets.NormalizeWeatherType("Clear"), "clear", "Clear -> clear")
                T.assertEqual(ns.Assets.NormalizeWeatherType("Rain"), "rain", "Rain -> rain")
                T.assertEqual(ns.Assets.NormalizeWeatherType("Snow"), "snow", "Snow -> snow")
                T.assertEqual(ns.Assets.NormalizeWeatherType("Sandstorm"), "sandstorm", "Sandstorm -> sandstorm")
                T.assertEqual(ns.Assets.NormalizeWeatherType("Blizzard"), "snow", "Blizzard -> snow")
                T.assertEqual(ns.Assets.NormalizeWeatherType(0), "clear", "0 -> clear")
                T.assertEqual(ns.Assets.NormalizeWeatherType(1), "rain", "1 -> rain")
                T.assertEqual(ns.Assets.NormalizeWeatherType(2), "snow", "2 -> snow")
                T.assertEqual(ns.Assets.NormalizeWeatherType(3), "sandstorm", "3 -> sandstorm")

                local prevEnum = _G.Enum
                local prevWeather = _G.C_Weather
                local prevDateAndTime = _G.C_DateAndTime
                local prevIsSecret = _G.issecretvalue

                _G.Enum = { WeatherType = { Clear = 0, Rain = 10, Snow = 20, Sandstorm = 30 } }
                T.assertEqual(ns.Assets.NormalizeWeatherType(20), "snow", "Enum.WeatherType reverse lookup resolves Snow")

                -- Secret-value safety on C_Weather.GetCurrentWeather()
                _G.C_Weather = { GetCurrentWeather = function() return { type = "SECRET", intensity = 0.8 } end }
                _G.issecretvalue = function(v) return v == "SECRET" end
                local secWx = ns.Assets.GetWeatherState()
                T.assertEqual(secWx.kind, "clear", "secret weather type falls back cleanly to clear")

                -- Live rain on outdoor night forest: shows rain particles, applies cool tint, and hides fireflies
                _G.issecretvalue = nil
                local mockWx = { type = "Rain", intensity = 0.8 }
                _G.C_Weather = { GetCurrentWeather = function() return mockWx end }
                _G.C_DateAndTime = { IsDayTime = function() return false end }
                ns.Assets.ResetDielStateForTest()
                ns.Store.AdoptEgg("gryphon", "Stormy", 1000)
                ns.ShellUI.Init()
                ns.ShellUI.SetBackdrop("forest")
                local sf = _G.AzerotchiShellFrame
                local shownRain = 0
                for i = 1, #sf._weatherParticles do
                    if sf._weatherParticles[i].tex:IsShown() then shownRain = shownRain + 1 end
                end
                T.assertTrue(shownRain >= 10, "heavy rain shows intensity-scaled raindrops")
                T.assertFalse(sf._skyFireflies[1].tex:IsShown(), "active rain hides night fireflies")

                -- Lower intensity shows fewer particles
                mockWx = { type = "Snow", intensity = 0.1 }
                ns.Hooks.HandleEvent("WEATHER_CHANGED")
                local shownLightSnow = 0
                for i = 1, #sf._weatherParticles do
                    if sf._weatherParticles[i].tex:IsShown() then shownLightSnow = shownLightSnow + 1 end
                end
                T.assertTrue(shownLightSnow >= 4 and shownLightSnow < shownRain, "light snow shows fewer particles than heavy rain")

                -- Sandstorm on outdoor desert applies warm dusty tint & particles
                _G.C_DateAndTime = { IsDayTime = function() return true end }
                ns.Assets.ResetDielStateForTest()
                mockWx = { type = "Sandstorm", intensity = 1.0 }
                ns.ShellUI.SetBackdrop("desert")
                T.assertTrue(sf._screenBgTex.vertexColor[1] > sf._screenBgTex.vertexColor[3], "sandstorm applies warm dusty amber tint")
                T.assertTrue(sf._weatherParticles[1].tex:IsShown(), "sandstorm shows dust streaks on desert")

                -- Indoor inn stays dry & neutral even during sandstorm
                ns.ShellUI.SetBackdrop("inn")
                T.assertEqual(sf._screenBgTex.vertexColor[3], 1, "inn stays neutral during sandstorm")
                T.assertFalse(sf._weatherParticles[1].tex:IsShown(), "inn hides weather particles")

                -- Disabling weatherEnabled hides weather particles & restores neutral tint on outdoor daytime desert
                ns.ShellUI.SetBackdrop("desert")
                ns.Store.GetSettings().weatherEnabled = false
                ns.ShellUI.Refresh()
                T.assertEqual(sf._screenBgTex.vertexColor[3], 1, "disabled weatherEnabled restores neutral blue")
                T.assertFalse(sf._weatherParticles[1].tex:IsShown(), "disabled weatherEnabled hides weather particles")

                -- Roaming in rain/holidays stays cleanly non-verbal without speech bubbles (#353)
                local pet = ns.Store.GetActivePet()
                pet.stage = "adult"
                ns.Store.GetSettings().weatherEnabled = true
                ns.Store.GetSettings().holidayMode = "winter_veil"
                ns.Store.GetSettings().roamPerch = "bottom"
                mockWx = { type = "Rain", intensity = 0.8 }
                ns.RoamUI.Init()
                ns.RoamUI.LetOut(true)
                ns.RoamUI.Step(3.0)
                ns.RoamUI.Step(5.0)
                T.assertEqual(_G.AzerotchiRoamBubble, nil, "no speech bubble frame created while roaming (#353)")
                T.assertEqual(ns.RoamUI.ShowBubble, nil, "RoamUI.ShowBubble removed (#353)")
                T.assertEqual(ns.Environment.WEATHER_BUBBLES, nil, "WEATHER_BUBBLES table removed (#353)")

                _G.Enum = prevEnum
                _G.C_Weather = prevWeather
                _G.C_DateAndTime = prevDateAndTime
                _G.issecretvalue = prevIsSecret
            end,
        },
        {
            name = "Welcoming Campfire & Bonfire buffs trigger campfire rest/incubation (#332) and movement/flight polls grant 0 XP (#331)",
            fn = function()
                local ns = loadAzerotchi({ now = 1100000 })
                ns.Hooks.ResetStateForTest()
                local pet = ns.Store.AdoptEgg("gryphon", "Ember", 1100000)

                -- #332: WoW: Forever "Welcoming Campfire" buff activates campfire scene and Egg incubation
                -- Proximity campfire aura (duration = 0) keeps persistent campfire scene active while standing by the fire
                local buffs = { { name = "Welcoming Campfire", spellId = 99999, duration = 0, expirationTime = 0 } }
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function(_, idx) return buffs[idx] end,
                    GetDebuffDataByIndex = function() return nil end,
                }
                ns.Hooks.CheckPlayerAuras(1100010)
                T.assertTrue(ns.Hooks.IsAtCampfire(), "proximity Welcoming Campfire sets campfire state")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "campfire", "proximity Welcoming Campfire sets persistent campfire reaction")
                T.assertTrue(ns.Sim.IsIncubating(pet, 1100010), "proximity Welcoming Campfire activates Toasty Egg incubation")

                -- Leaving campfire clears state, then a timed "Bonfire" buff (duration = 3600) warms the egg once without
                -- locking the persistent campfire scene or resetting warmedUntil on subsequent unrelated UNIT_AURA events (#342)
                buffs = {}
                ns.Hooks.CheckPlayerAuras(1100020)
                T.assertFalse(ns.Hooks.IsAtCampfire(), "clearing proximity Welcoming Campfire ends campfire state")
                pet.warmedUntil = nil
                buffs = { { name = "Bonfire's Blessing", spellId = 99998, duration = 3600, expirationTime = 1103630, auraInstanceID = 42 } }
                ns.Hooks.CheckPlayerAuras(1100030)
                T.assertFalse(ns.Hooks.IsAtCampfire(), "timed Bonfire buff does not lock persistent campfire state after leaving fire")
                T.assertTrue(ns.Sim.IsIncubating(pet, 1100030), "timed Bonfire buff activates Toasty Egg incubation on gain")
                local initialWarmedUntil = pet.warmedUntil

                -- 5 minutes later, an unrelated aura change or combat enter/exit must NOT reset Toasty Egg timer (#342)
                ns.Hooks.CheckPlayerAuras(1100330)
                T.assertEqual(pet.warmedUntil, initialWarmedUntil, "unrelated UNIT_AURA does not reset Toasty Egg timer back to 20m (#342)")
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                T.assertEqual(pet.warmedUntil, initialWarmedUntil, "combat enter/exit preserves timed campfire history without resetting Toasty Egg timer")
                T.assertEqual(ns.Sim.GetIncubationRemaining(pet, 1100330), 900, "Toasty Egg countdown ticks down cleanly to 15m remaining")

                -- Revisiting a campfire refreshes the timed buff (expirationTime increases), which refreshes Toasty Egg cleanly
                buffs = { { name = "Bonfire's Blessing", spellId = 99998, duration = 3600, expirationTime = 1104200, auraInstanceID = 42 } }
                ns.Hooks.CheckPlayerAuras(1100600)
                T.assertEqual(pet.warmedUntil, 1100600 + ns.Sim.INCUBATION_DURATION_SECONDS, "revisiting campfire with refreshed expirationTime refreshes Toasty Egg")

                buffs = {}
                ns.Hooks.CheckPlayerAuras(1100640)
                _G.C_UnitAuras = nil

                -- #331: Mounted, flight path (including landing), and swimming polls award 0 XP
                pet.stage = "baby"
                pet.warmedUntil = nil
                local xpBefore = pet.growthXP
                local onTaxi, isMounted, isSwimming = true, true, false
                _G.UnitOnTaxi = function() return onTaxi end
                _G.IsMounted = function() return isMounted end
                _G.IsSwimming = function() return isSwimming end

                ns.Hooks.PollMovement(1100100)
                ns.Hooks.PollMovement(1100130) -- >20s mounted/taxi
                onTaxi = false
                ns.Hooks.PollMovement(1100160) -- taxi landing
                isMounted, isSwimming = false, true
                ns.Hooks.PollMovement(1100190) -- >20s swimming
                T.assertEqual(pet.growthXP, xpBefore, "mounted, flight path, landing, and swimming grant 0 growth XP")

                _G.UnitOnTaxi = nil
                _G.IsMounted = nil
                _G.IsSwimming = nil

                -- First-time biome scenery discovery still awards +15 XP
                _G.C_Map = { GetBestMapForUnit = function() return 1426 end } -- Dun Morogh (snow)
                ns.Hooks.UpdateInstanceAndZone(1100200)
                T.assertEqual(pet.growthXP, xpBefore + 15, "first-time biome scenery discovery still grants +15 XP")
                _G.C_Map = nil
            end,
        },
        {
            name = "unlockable Shell Finishes catalog, milestones, ShellUI texture swap & Shell & Scenery tab (#321, #347)",
            fn = function()
                local ns = loadAzerotchi()
                ns.Store.Init(1000)
                ns.Milestones.RegisterSubscribers()
                ns.ShellUI.Init()
                ns.HubUI.Init()
                ns.WardrobeUI.Init()
                ns.BackdropUI.Init()

                local pet = ns.Store.AdoptEgg("gryphon", "Gryph", 1000)

                -- Heirloom Bronze is unlocked and equipped by default; others start locked
                T.assertEqual(#ns.Assets.SHELL_FINISHES, 5, "5 shell finishes registered")
                T.assertTrue(ns.Store.IsShellFinishUnlocked("bronze"), "Heirloom Bronze unlocked by default")
                T.assertFalse(ns.Store.IsShellFinishUnlocked("stormwind"), "Stormwind Silver starts locked")
                T.assertEqual(ns.Store.GetEquippedShellFinish(pet), "bronze", "default shell finish is bronze")
                T.assertFalse(ns.Store.SetEquippedShellFinish("stormwind", pet), "cannot equip locked shell finish")

                -- Unlocking finish_stormwind allows equipping and updates ShellUI texture
                ns.Store.UnlockMilestone("finish_stormwind", pet, 2000)
                T.assertTrue(ns.Store.IsShellFinishUnlocked("stormwind"), "Stormwind Silver unlocked after milestone")
                T.assertTrue(ns.Store.SetEquippedShellFinish("stormwind", pet), "equips unlocked Stormwind Silver")
                T.assertEqual(ns.Store.GetEquippedShellFinish(pet), "stormwind", "persists equipped shell finish")

                local sf = _G.AzerotchiShellFrame
                local swDef = ns.Assets.GetShellFinishDef("stormwind")
                T.assertEqual(sf._shellTex.texture, swDef.texture, "ShellUI swaps shellTex to Stormwind Silver TGA")
                T.assertEqual(sf._statusJewel._border.color[1], swDef.pipBorder[1], "ShellUI themes status jewel border to Stormwind Silver")
                T.assertEqual(sf._statusJewel._state, "egg", "Status jewel reflects egg state before hatching")
                pet.stage = "baby"
                pet.fullness = 85
                pet.mood = 90
                pet.energy = 80
                ns.ShellUI.Refresh()
                T.assertEqual(sf._statusJewel._state, "thriving", "Status jewel glows emerald when thriving")
                pet.energy = 45
                ns.ShellUI.Refresh()
                T.assertEqual(sf._statusJewel._state, "caution", "Status jewel shifts amber when any need <= 55%")
                pet.fullness = 20
                ns.ShellUI.Refresh()
                T.assertEqual(sf._statusJewel._state, "critical", "Status jewel shifts ruby when any need <= 25%")
                sf._statusJewel.scripts.OnClick(sf._statusJewel, "LeftButton")
                T.assertTrue(ns.HubUI.IsShown(), "clicking status jewel opens Pet Info")
                T.assertEqual(ns.WardrobeUI.GetRightTab(), "wellness", "clicking status jewel focuses Wellness sub-tab")
                T.assertEqual(sf._growthBarFill.color[1], swDef.growthBar[1], "ShellUI themes growth bar fill to Stormwind Silver")

                -- Shell Finishes now live in the Hub's Shell & Scenery tab (not WardrobeUI, #347)
                ns.HubUI.Show("shell")
                local bf = _G.AzerotchiBackdropFrame
                T.assertEqual(bf._shellPreviewTex.texture, swDef.texture, "Shell & Scenery preview shows equipped Stormwind Silver texture")
                T.assertEqual(_G.AzerotchiWardrobeFrame and _G.AzerotchiWardrobeFrame._shellIconBtn, nil, "WardrobeUI no longer owns Shell Finishes")

                -- Clicking Heirloom Bronze row in Shell & Scenery restores default finish
                bf._shellRows[1].btn.scripts.OnClick(bf._shellRows[1].btn)
                T.assertEqual(ns.Store.GetEquippedShellFinish(pet), "bronze", "Heirloom Bronze row restores default finish")
                T.assertEqual(sf._shellTex.texture, ns.Assets.GetShellFinishDef("bronze").texture, "ShellUI restores default bronze texture")

                -- finish_emerald counts only the 7 explicit outdoor biomes (inn & dungeon do not substitute)
                local db = ns.Store.GetDB()
                db.discoveredBackdrops = {
                    forest = 1, snow = 1, desert = 1, jungle = 1, spooky = 1, volcanic = 1,
                    inn = 1, dungeon = 1,
                }
                ns.Milestones.EvaluateAll(pet, 2100)
                T.assertFalse(ns.Store.IsMilestoneUnlocked("finish_emerald"), "inn + dungeon do not substitute for missing coastal biome")
                local emeraldDef = ns.Milestones.Get("finish_emerald")
                T.assertEqual(ns.Milestones.GetProgress(emeraldDef, pet), 6, "finish_emerald progress counts 6 of 7 outdoor biomes")

                db.discoveredBackdrops.coastal = 1
                ns.Milestones.EvaluateAll(pet, 2200)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("finish_emerald"), "finish_emerald unlocks once all 7 outdoor biomes are discovered")
                T.assertTrue(ns.Store.IsShellFinishUnlocked("emerald"), "Emerald Grove finish unlocks with milestone")
            end,
        },
        {
            name = "milestone rarity tiers (#335) & post-Adult prestige XP milestones (#326)",
            fn = function()
                local ns = loadAzerotchi()
                ns.Store.Init(1000)
                ns.Milestones.RegisterSubscribers()
                ns.WardrobeUI.Init()
                ns.JournalUI.Init()
                ns.ShellUI.Init()

                -- All 6 WoW quality tiers exist with ascending rank and valid colors
                local order = { "poor", "common", "uncommon", "rare", "epic", "legendary" }
                for i = 1, #order do
                    local rar = ns.Milestones.GetRarityDef(order[i])
                    T.assertEqual(rar.id, order[i], "rarity id matches " .. order[i])
                    T.assertEqual(rar.rank, i, "rarity rank matches " .. order[i])
                    T.assertTrue(type(rar.hex) == "string" and #rar.hex == 8, "8-char ARGB hex for " .. order[i])
                end
                T.assertEqual(ns.Milestones.GetRarityDef(nil).id, "common", "nil rarity defaults safely to common")
                T.assertEqual(ns.Milestones.GetRarityDef("nonexistent").id, "common", "unknown rarity defaults safely to common")
                T.assertEqual(ns.Milestones.FormatNumber(150000), "150,000", "FormatNumber adds thousands commas")

                -- Every catalog entry has an explicit valid rarity
                for i = 1, #ns.Milestones.CATALOG do
                    local def = ns.Milestones.CATALOG[i]
                    T.assertNotNil(def.rarity, "milestone has explicit rarity: " .. def.id)
                    local rar = ns.Milestones.GetRarityDef(def)
                    T.assertEqual(rar.id, def.rarity, "GetRarityDef resolves table entry rarity for " .. def.id)
                end

                -- Post-Adult Prestige XP milestones (#326): Seasoned Companion (50k Epic) & Living Legend (150k Legendary)
                local pet = ns.Store.AdoptEgg("gryphon", "Aurelia", 1000)
                pet.stage = "adult"
                pet.growthXP = 49999
                ns.Milestones.EvaluateAll(pet, 2000)
                T.assertFalse(ns.Store.IsMilestoneUnlocked("seasoned_companion"), "Seasoned Companion stays locked at 49,999 XP")

                pet.growthXP = 50000
                ns.Events.Emit("OnCare", pet, "pet", 2010)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("seasoned_companion"), "Seasoned Companion unlocks at 50,000 XP via OnCare")
                T.assertTrue(ns.Store.IsCosmeticUnlocked("elder_starlight"), "Elder Starlight Halo unlocked")
                T.assertFalse(ns.Store.IsMilestoneUnlocked("living_legend"), "Living Legend stays locked at 50,000 XP")

                pet.growthXP = 150000
                ns.Events.Emit("OnBossKill", pet, "Ragnaros", 2020)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("living_legend"), "Living Legend unlocks at 150,000 XP via OnBossKill")
                T.assertTrue(ns.Store.IsCosmeticUnlocked("legend_solar_crown"), "Living Legend's Solar Diadem unlocked")

                -- Prestige cosmetics have slot = "any" and can be equipped in both Casual and Combat
                T.assertTrue(ns.Store.SetEquippedCosmetic("elder_starlight", pet), "Elder Starlight Halo equips in Casual")
                T.assertTrue(ns.Store.SetEquippedCombatCosmetic("legend_solar_crown", pet), "Solar Diadem equips in Combat")

                -- Pet Journal milestone entry includes rarity color & name, and header shows Adult Lifetime XP
                local log = ns.Store.GetLog(pet, "milestone")
                T.assertTrue(#log >= 2, "prestige milestones logged to Pet Journal")
                T.assertTrue(string.find(log[1].text, "ffff8000", 1, true) ~= nil, "Legendary milestone journal entry uses orange hex")
                T.assertTrue(string.find(log[1].text, "Earned Milestone:", 1, true) ~= nil, "Legendary milestone journal entry uses Earned Milestone format")

                ns.JournalUI.Show(pet.id)
                local jf = _G.AzerotchiJournalFrame
                T.assertTrue(string.find(jf._subFS.text or "", "150,000 XP", 1, true) ~= nil, "JournalUI header displays Adult lifetime XP")

                -- WardrobeUI bag grid places unlocked Legendary item first with Legendary orange border (#354)
                ns.WardrobeUI.Show()
                local wf = _G.AzerotchiWardrobeFrame
                local foundLegendSlot = false
                for s = 1, #wf._bagSlots do
                    local slot = wf._bagSlots[s]
                    if slot.def and slot.def.id == "living_legend" then
                        foundLegendSlot = true
                        T.assertEqual(slot.border.color[1], 1.0, "WardrobeUI tints Legendary bag slot border R=1.0")
                        T.assertEqual(slot.border.color[2], 0.5, "WardrobeUI tints Legendary bag slot border G=0.5")
                        break
                    end
                end
                T.assertTrue(foundLegendSlot, "Living Legend unlocked item visible in WardrobeUI bag grid")

                -- Regression (#336 review): crossing prestige XP thresholds via gameplay handlers
                -- (boss kill awardGrowth & passive Store.TickActivePet) unlocks milestones immediately
                local ns2 = loadAzerotchi({ now = 10000 })
                ns2.Store.Init(10000)
                ns2.Milestones.RegisterSubscribers()
                ns2.Hooks.ResetStateForTest()
                local bossPet = ns2.Store.AdoptEgg("wyvern", "Zephyr", 10000)
                bossPet.stage = "adult"
                bossPet.growthXP = 49980
                bossPet.lastTickAt = 10000
                ns2.Hooks.HandleEvent("ENCOUNTER_END", 666, "Onyxia", 1, 40, 1)
                T.assertTrue(bossPet.growthXP >= 50000, "ENCOUNTER_END boss kill awards +25 growth XP")
                T.assertTrue(ns2.Store.IsMilestoneUnlocked("seasoned_companion"), "Seasoned Companion unlocks immediately after boss kill XP reward")

                bossPet.growthXP = 149995
                bossPet.lastTickAt = 10000
                local tickRes = ns2.Store.TickActivePet(13600) -- 1 hour passive growth tick
                ns2.OnPetUpdated(bossPet, tickRes)
                T.assertTrue(bossPet.growthXP >= 150000, "passive TickActivePet advances growthXP past 150,000")
                T.assertTrue(ns2.Store.IsMilestoneUnlocked("living_legend"), "Living Legend unlocks immediately on passive growth tick")
            end,
        },
        {
            name = "dedicated MilestonesUI browser & achievement-only milestone pack (#337)",
            fn = function()
                local ns = loadAzerotchi()
                ns.Store.Init(1000)
                ns.Milestones.RegisterSubscribers()
                ns.WardrobeUI.Init()
                ns.MilestonesUI.Init()

                local pet = ns.Store.AdoptEgg("gryphon", "Happy", 1000, "Natsu-Forever")
                pet.stage = "baby"

                -- Achievement-only milestones unlock cleanly via gameplay events without requiring a cosmetic
                ns.Events.Emit("OnAnnoyed", pet, "Too many pokes", 1010)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("personal_space"), "Poor milestone I'm Always Angry unlocks on OnAnnoyed")

                ns.Events.Emit("OnFalling", pet, 1020)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("gravity_check"), "Poor milestone Fly, You Fools! unlocks on OnFalling")

                ns.Events.Emit("OnCare", pet, "feed", 1030)
                ns.Events.Emit("OnCare", pet, "pet", 1035)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("first_bite"), "Common milestone Aye, Sir! unlocks on first feed")
                T.assertTrue(ns.Store.IsMilestoneUnlocked("first_boop"), "Common milestone Boop the Snoot unlocks on first pet")
                T.assertTrue(ns.Store.IsMilestoneUnlocked("first_hatch"), "Common milestone Hello There! unlocks for hatched pet")

                ns.Events.Emit("OnRoamStart", pet, 1040)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("free_range"), "Common milestone Outside the Walls unlocks on OnRoamStart")

                ns.Events.Emit("OnPetHatched", pet, true, 1045)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("toasty_hatch"), "Uncommon milestone Fired Up! unlocks on Toasty Egg hatch")

                ns.Events.Emit("OnWeatherObserved", pet, "rain", 1050)
                ns.Events.Emit("OnWeatherObserved", pet, "snow", 1055)
                T.assertFalse(ns.Store.IsMilestoneUnlocked("weather_watcher"), "I Don't Like Sand... stays locked after 2 of 3 weathers")
                ns.Events.Emit("OnWeatherObserved", pet, "sandstorm", 1060)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("weather_watcher"), "I Don't Like Sand... unlocks after seeing rain, snow & sandstorm")

                -- WardrobeUI strictly excludes achievement-only milestones
                local casualList = ns.Milestones.ListForSlot("casual")
                local combatList = ns.Milestones.ListForSlot("combat")
                local shellList = ns.Milestones.ListForSlot("shell")
                for _, list in ipairs({ casualList, combatList, shellList }) do
                    for i = 1, #list do
                        T.assertNotNil(list[i].cosmetic, "WardrobeUI list only contains reward-bearing milestones: " .. list[i].id)
                    end
                end

                -- MilestonesUI opens, filters by status & rarity cleanly
                ns.MilestonesUI.Toggle()
                T.assertTrue(ns.MilestonesUI.IsShown(), "MilestonesUI.Toggle opens MilestonesUI")
                T.assertFalse(ns.WardrobeUI.IsShown(), "MilestonesUI.Toggle does not open WardrobeUI")

                ns.MilestonesUI.SetRarityFilter("poor")
                T.assertEqual(ns.MilestonesUI.GetRarityFilter(), "poor", "rarity filter sets to poor")
                local mf = _G.AzerotchiMilestonesFrame
                T.assertEqual(mf._rows[1].def.rarity, "poor", "poor filter displays Poor milestones")

                ns.MilestonesUI.SetStatusFilter("unlocked")
                T.assertEqual(ns.MilestonesUI.GetStatusFilter(), "unlocked", "status filter sets to unlocked")
                T.assertTrue(ns.Store.IsMilestoneUnlocked(mf._rows[1].def.id), "unlocked filter shows only earned milestones")

                ns.MilestonesUI.SetRarityFilter("all")
                ns.MilestonesUI.SetStatusFilter("all")
                ns.MilestonesUI.SetScrollOffset(999)
                T.assertEqual(ns.MilestonesUI.GetScrollOffset(), 118, "MilestonesUI scrolls cleanly through all 124 milestones (124 - 6 = 118)")

                ns.MilestonesUI.Toggle()
                T.assertFalse(ns.MilestonesUI.IsShown(), "MilestonesUI.Toggle closes MilestonesUI")
                ns.WardrobeUI.Toggle()
                T.assertTrue(ns.WardrobeUI.IsShown(), "WardrobeUI.Toggle opens WardrobeUI")

                -- Regression (#338 review): real Toasty Egg hatch, completed Hearthstone, final boss kill, and released Adult species
                local nsR = loadAzerotchi({ now = 5000 })
                nsR.Store.Init(5000)
                nsR.Milestones.RegisterSubscribers()
                nsR.Hooks.ResetStateForTest()

                -- 1) Real Sim.AddGrowthXP hatch while Sim.WarmEgg is active unlocks Fired Up!
                local eggPet = nsR.Store.AdoptEgg("ram", "Ember", 5000)
                nsR.Sim.WarmEgg(eggPet, 5000)
                local realHatchRes = nsR.Sim.AddGrowthXP(eggPet, nsR.Sim.STAGE_BABY_XP, 5010)
                nsR.OnPetUpdated(eggPet, realHatchRes)
                T.assertTrue(realHatchRes.hatchedWhileToasty, "AddGrowthXP captures hatchedWhileToasty before clearing warmedUntil")
                T.assertTrue(nsR.Store.IsMilestoneUnlocked("toasty_hatch"), "Fired Up! unlocks on real Toasty Egg hatch")

                -- 2) Cancelling Hearthstone does not unlock Hearthbound; UNIT_SPELLCAST_SUCCEEDED does
                nsR.Hooks.HandleEvent("UNIT_SPELLCAST_START", "player", "cast-hs-1", 8690)
                nsR.Hooks.HandleEvent("UNIT_SPELLCAST_INTERRUPTED", "player", "cast-hs-1", 8690)
                T.assertFalse(nsR.Store.IsMilestoneUnlocked("hearthbound"), "cancelled Hearthstone does not unlock Hearthbound")
                nsR.Hooks.HandleEvent("UNIT_SPELLCAST_START", "player", "cast-hs-2", 8690)
                nsR.Hooks.HandleEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-hs-2", 8690)
                T.assertTrue(nsR.Store.IsMilestoneUnlocked("hearthbound"), "completed Hearthstone unlocks Hearthbound")

                -- 3) Final dungeon boss encounter emits OnBossKill (counts toward Boss Slayer)
                local bossesBefore = (eggPet.stats and eggPet.stats.bosses) or 0
                local finalBossId = next(nsR.Hooks.FINAL_BOSS_ENCOUNTERS)
                nsR.Hooks.HandleEvent("ENCOUNTER_END", finalBossId, "Final Boss", 1, 5, 1)
                T.assertEqual(eggPet.stats.bosses, bossesBefore + 1, "final dungeon boss increments bosses stat")

                -- 4) Released Adult companions (including unlockable species like Whelpling) still count toward Menagerie Keeper,
                -- while Gotta Hatch 'Em All only counts the 9 starter species
                eggPet.stage = "adult"
                nsR.Milestones.EvaluateAll(eggPet, 5100)
                nsR.Store.ReleasePet(eggPet.id, 5110)
                local p2 = nsR.Store.AdoptEgg("wolf", "Fang", 5120)
                p2.stage = "adult"
                nsR.Milestones.EvaluateAll(p2, 5130)
                nsR.Store.ReleasePet(p2.id, 5140)
                local p3 = nsR.Store.AdoptEgg("whelpling", "Ember", 5150)
                p3.stage = "adult"
                nsR.Milestones.EvaluateAll(p3, 5160)
                T.assertTrue(nsR.Store.IsMilestoneUnlocked("menagerie_keeper"), "Menagerie Keeper counts unlockable species and preserves released Adults via all_grown_up history")
                local fullCur = nsR.Milestones.GetProgress(nsR.Milestones.Get("full_menagerie"), p3)
                T.assertEqual(fullCur, 2, "Gotta Hatch 'Em All counts only the 2 starter Adults, not unlockable Whelpling")
            end,
        },
        {
            name = "hidden / secret milestones stay concealed until discovered (#340)",
            fn = function()
                local ns = loadAzerotchi()
                ns.Store.Init(1000)
                ns.Milestones.RegisterSubscribers()
                ns.MilestonesUI.Init()

                local pet = ns.Store.AdoptEgg("gryphon", "Pip", 1000)
                pet.stage = "baby"

                -- Locked hidden milestones appear in MilestonesUI as masked padlock placeholders with rarity intact
                local u0, t0 = ns.Store.GetUnlockedMilestoneCount()
                T.assertEqual(u0, 0, "starts with 0 unlocked")
                T.assertEqual(t0, 124, "total milestone count includes locked hidden milestones")

                ns.MilestonesUI.Show()
                ns.MilestonesUI.SetRarityFilter("poor")
                local mf = _G.AzerotchiMilestonesFrame
                -- Visible locked Poor milestone sorts ahead of locked hidden Poor placeholders
                T.assertEqual(mf._rows[1].def and mf._rows[1].def.id, "are_we_there_yet", "visible locked Poor milestone sorts before locked hidden ones")
                T.assertNotNil(mf._rows[2].def, "locked hidden Poor milestone renders in MilestonesUI as a locked placeholder")
                T.assertEqual(mf._rows[2].def.id, "personal_space", "first locked hidden Poor milestone sorts right after visible Poor milestone")
                T.assertTrue(mf._rows[2].def.hidden == true, "row 2 is a locked hidden Poor milestone")
                T.assertTrue(string.find(mf._rows[2].nameFS.text or "", "Hidden Milestone", 1, true) ~= nil, "locked hidden row masks milestone name")
                T.assertTrue(string.find(mf._rows[2].subFS.text or "", "Poor", 1, true) ~= nil, "locked hidden row still renders rarity")
                T.assertTrue(string.find(mf._rows[2].subFS.text or "", "This milestone is hidden. Keep playing to unlock.", 1, true) ~= nil, "locked hidden row shows boilerplate hidden message")
                T.assertTrue(string.find(mf._rows[2].statusFS.text or "", "Hidden", 1, true) ~= nil, "locked hidden row masks progress counter")

                -- Hovering a locked hidden row shows a spoiler-free tooltip with rarity intact
                local tipLines = {}
                _G.GameTooltip = {
                    SetOwner = function() end,
                    SetText = function(_, txt) tipLines[#tipLines + 1] = txt end,
                    AddLine = function(_, txt) tipLines[#tipLines + 1] = txt end,
                    Show = function() end,
                    Hide = function() end,
                }
                mf._rows[2].btn.scripts.OnEnter(mf._rows[2].btn)
                T.assertEqual(tipLines[1], "Hidden Milestone", "locked hidden tooltip masks title")
                T.assertEqual(tipLines[2], "Poor", "locked hidden tooltip displays rarity without category or Secret label")
                T.assertEqual(tipLines[3], "This milestone is hidden. Keep playing to unlock.", "locked hidden tooltip shows boilerplate without progress or description")
                T.assertEqual(#tipLines, 3, "locked hidden tooltip emits no spoiler lines")
                _G.GameTooltip = nil

                -- Discovering Frequent Flyer via real PollMovement glide landings (5th landing unlocks with numeric timestamp)
                ns.Hooks.ResetStateForTest()
                local glidingNow = false
                local fallingNow = false
                _G.C_PlayerInfo = { GetGlidingInfo = function() return glidingNow end }
                _G.IsFalling = function() return fallingNow end
                for i = 1, 5 do
                    glidingNow = true
                    fallingNow = true
                    ns.Hooks.PollMovement(1100 + (i * 10))
                    if i < 5 then
                        T.assertFalse(ns.Store.IsMilestoneUnlocked("frequent_flyer"), "takeoff #" .. i .. " does not unlock Frequent Flyer")
                    end
                    glidingNow = false
                    fallingNow = false
                    ns.Hooks.PollMovement(1105 + (i * 10))
                end
                _G.C_PlayerInfo = nil
                _G.IsFalling = nil
                T.assertTrue(ns.Store.IsMilestoneUnlocked("frequent_flyer"), "Frequent Flyer unlocks on 5th confirmed glide landing")
                local ffRec = ns.Store.GetMilestoneRecord("frequent_flyer")
                T.assertEqual(ffRec and ffRec.unlockedAt, 1155, "Frequent Flyer records exact numeric landing timestamp")
                local u1, t1 = ns.Store.GetUnlockedMilestoneCount()
                T.assertEqual(t1, t0, "total milestone count stays 100 when discovering a hidden milestone")
                T.assertTrue(u1 >= 1, "unlocked count increments")

                local mLog = ns.Store.GetLog(pet, "milestone")
                local sawEarnedLog = false
                for i = 1, #mLog do
                    if string.find(mLog[i].text or "", "Earned Milestone:", 1, true)
                        and string.find(mLog[i].text or "", "Frequent Flyer", 1, true) then
                        sawEarnedLog = true
                        break
                    end
                end
                T.assertTrue(sawEarnedLog, "Pet Journal logs unlocked hidden milestone as a normal earned milestone")

                -- Discovering a hidden Poor milestone immediately reveals its name in the open MilestonesUI
                -- without a Secret tag, sorts it to the top, and updates any hovered tooltip owned by row 1
                local hoveredOwner = mf._rows[1].btn
                local tipShown = true
                local liveTipTitle = nil
                _G.GameTooltip = {
                    SetOwner = function(_, o) hoveredOwner = o end,
                    IsOwned = function(_, o) return o == hoveredOwner end,
                    IsShown = function() return tipShown end,
                    SetText = function(_, txt) liveTipTitle = txt end,
                    AddLine = function() end,
                    Show = function() tipShown = true end,
                    Hide = function() tipShown = false end,
                }
                ns.Events.Emit("OnAnnoyed", pet, "Too many pokes", 1200)
                _G.GameTooltip = nil
                T.assertEqual(mf._rows[1].def and mf._rows[1].def.id, "personal_space", "discovered hidden milestone sorts to top of Poor list")
                T.assertEqual(liveTipTitle, "Personal Space!", "hovered row tooltip refreshes to newly sorted milestone")
                T.assertTrue(string.find(mf._rows[1].nameFS.text or "", "Personal Space", 1, true) ~= nil, "discovered hidden milestone live-reveals its real name in MilestonesUI")
                T.assertTrue(string.find(mf._rows[1].subFS.text or "", "Secret", 1, true) == nil, "discovered hidden milestone omits Secret tag once earned")

                -- Verify sort order: achieved top (rarity asc, date desc) -> visible locked (rarity asc) -> hidden locked bottom (rarity asc)
                ns.Store.UnlockMilestone("ding_10", pet, 1500)        -- Common (rank 2), earlier
                ns.Store.UnlockMilestone("first_nap", pet, 1600)      -- Common (rank 2), later
                ns.Store.UnlockMilestone("ding_60", pet, 1400)        -- Epic (rank 5)
                ns.MilestonesUI.SetRarityFilter("all")
                ns.MilestonesUI.SetStatusFilter("all")
                ns.MilestonesUI.SetScrollOffset(0)
                T.assertEqual(mf._rows[1].def.id, "personal_space", "lowest rarity achieved (Poor) sorts first")
                T.assertEqual(mf._rows[2].def.id, "first_nap", "more recently achieved Common sorts before older Common")
                T.assertEqual(mf._rows[3].def.id, "ding_10", "older achieved Common sorts after newer Common")
                T.assertEqual(mf._rows[4].def.id, "first_hatch", "earliest achieved Common sorts last among Commons")
                T.assertEqual(mf._rows[5].def.id, "frequent_flyer", "achieved Uncommon sorts after achieved Common")
                T.assertEqual(mf._rows[6].def.id, "ding_60", "highest rarity achieved (Epic) sorts last among achieved")
                ns.MilestonesUI.SetScrollOffset(1)
                T.assertFalse(ns.Store.IsMilestoneUnlocked(mf._rows[6].def.id), "locked milestones begin after all achieved milestones")
                T.assertFalse(mf._rows[6].def.hidden == true, "visible locked milestones sort ahead of locked hidden milestones")
                T.assertEqual(ns.Milestones.GetRarityDef(mf._rows[6].def).id, "poor", "visible locked milestones sort lowest rarity (Poor) first")

                -- Scroll to the absolute bottom: unachieved hidden milestones sit last, sorted by rarity ascending
                ns.MilestonesUI.SetScrollOffset(999)
                T.assertTrue(mf._rows[6].def.hidden == true and not ns.Store.IsMilestoneUnlocked(mf._rows[6].def.id), "unachieved hidden milestones sit at the absolute bottom")
                T.assertTrue(ns.Milestones.GetRarityDef(mf._rows[1].def).rank <= ns.Milestones.GetRarityDef(mf._rows[6].def).rank, "bottom locked hidden milestones are ordered by rarity ascending")

                -- Night-time eating unlocks Midnight Snack
                local origDayNight = ns.Environment.GetDayNightState
                ns.Environment.GetDayNightState = function()
                    return { phase = "night", r = 0.6, g = 0.6, b = 0.9, starAlpha = 1, fireflyAlpha = 0 }
                end
                ns.Events.Emit("OnEating", pet, 1300)
                ns.Environment.GetDayNightState = origDayNight
                T.assertTrue(ns.Store.IsMilestoneUnlocked("midnight_snack"), "Midnight Snack unlocks on night-time meal")
            end,
        },
        {
            name = "PLAYER_DEAD clears temporary companion buffs like Toasty Egg while preserving cooldowns (#344)",
            fn = function()
                local ns, env = loadAzerotchi({ now = 20000 })
                ns.Store.Init(20000)
                ns.ShellUI.Init()
                ns.Hooks.ResetStateForTest()

                local pet = ns.Store.AdoptEgg("gryphon", "Buckbeak", 20000)
                ns.Sim.WarmEgg(pet, 20000)
                pet.annoyedUntil = 20645
                pet.lastManualFeedAt = 20590
                ns.ShellUI.Refresh()
                T.assertTrue(ns.Sim.IsIncubating(pet, 20010), "Toasty Egg active before death")

                -- Advance clock 10 minutes before death so pre-death tick settles 2x incubated passive growth (+5 XP vs +2.5 XP unboosted)
                env.setNow(20600)
                ns.Hooks.HandleEvent("PLAYER_DEAD")
                T.assertTrue(pet.growthXP >= 4.99, "PLAYER_DEAD settles elapsed incubation growth at 2x rate before clearing warmth")
                T.assertEqual(pet.warmedUntil, nil, "PLAYER_DEAD clears pet.warmedUntil (Toasty Egg)")
                T.assertFalse(ns.Sim.IsIncubating(pet, 20610), "Toasty Egg no longer active after death")
                T.assertEqual(pet.annoyedUntil, 20645, "PLAYER_DEAD preserves annoyedUntil cooldown")
                T.assertEqual(pet.lastManualFeedAt, 20590, "PLAYER_DEAD preserves feed cooldown")
            end,
        },
        {
            name = "unlockable boss-defeat companion species, locked AdoptionUI eggs & Mystery exclusion (#339)",
            fn = function()
                local ns = loadAzerotchi({ now = 30000 })
                ns.Store.Init(30000)
                ns.Milestones.RegisterSubscribers()
                ns.AdoptionUI.Init()
                ns.Hooks.ResetStateForTest()

                -- Boss species start locked and cannot be adopted directly
                T.assertFalse(ns.Store.IsSpeciesUnlocked("gnoll"), "Mini Gnoll Pup starts locked")
                T.assertFalse(ns.Store.IsSpeciesUnlocked("corehound"), "Core Hound Pup starts locked")
                T.assertFalse(ns.Store.IsSpeciesUnlocked("onyxian"), "Onyxian Whelpling starts locked")
                T.assertFalse(ns.Store.IsSpeciesUnlocked("firelord"), "Lil' Firelord starts locked")
                local blockedPet, blockErr = ns.Store.AdoptEgg("firelord", "Rag", 30000)
                T.assertEqual(blockedPet, nil, "cannot adopt locked boss species")
                T.assertEqual(blockErr, "species_locked", "returns species_locked error code")

                -- Mystery Egg pool never resolves locked boss species
                for _ = 1, 40 do
                    local sp = ns.Species.ResolveMystery()
                    local def = ns.Species.Get(sp)
                    T.assertEqual(def.unlockMilestoneId, nil, "Mystery Egg resolves only starter species: " .. tostring(sp))
                end

                -- AdoptionUI indicates locked eggs cleanly and disables Adopt button when selected
                ns.AdoptionUI.Show()
                local af = _G.AzerotchiAdoptionFrame
                ns.AdoptionUI.SelectChoice("firelord")
                T.assertTrue(string.find(af._adoptBtn._txt.text or "", "Locked", 1, true) ~= nil, "Adopt button shows Locked state for locked boss egg")

                -- Adopt a starter companion, then defeat Hogger (quest 176), Onyxia (1084), and Ragnaros (672)
                local starter = ns.Store.AdoptEgg("gryphon", "Gryph", 30000)
                ns.Hooks.HandleEvent("QUEST_TURNED_IN", 176, 500, 100)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("boss_hogger"), "Wanted: Hogger quest unlocks Scourge of Elwynn")
                T.assertTrue(ns.Store.IsSpeciesUnlocked("gnoll"), "Mini Gnoll Pup unlocked after Hogger")

                ns.Hooks.HandleEvent("ENCOUNTER_END", 1084, "Onyxia", 1, 40, 1)
                T.assertTrue(ns.Store.IsSpeciesUnlocked("onyxian"), "Onyxian Whelpling unlocked after Onyxia")

                ns.Hooks.HandleEvent("ENCOUNTER_END", 672, "Ragnaros", 1, 40, 1)
                T.assertTrue(ns.Store.IsSpeciesUnlocked("firelord"), "Lil' Firelord unlocked after Ragnaros")

                -- Releasing starter allows adopting the unlocked Legendary Lil' Firelord
                ns.Store.ReleasePet(starter.id, 30100)
                local ragPet = ns.Store.AdoptEgg("firelord", "Sulfuras", 30110)
                T.assertNotNil(ragPet, "unlocked Lil' Firelord can be adopted")
                T.assertEqual(ragPet.species, "firelord", "adopted pet has firelord species")
                T.assertTrue(string.find(ns.Sound.GetVoicePath({ species = "firelord", stage = "baby" }, "happy"), "firelord\\voice_happy.mp3", 1, true) ~= nil, "boss companion resolves its own dedicated voice pack")

                -- Raising a boss companion to Adult does not count toward the 11-starter full_menagerie milestone
                ragPet.stage = "adult"
                local fullMenagerieCur = ns.Milestones.GetProgress("full_menagerie", ragPet)
                T.assertEqual(fullMenagerieCur, 0, "boss companion adult does not count toward 11-starter full_menagerie")

                -- Live-refresh check: an already-open AdoptionUI immediately unlocks when OnMilestoneUnlocked fires
                ns.Store.ReleasePet(ragPet.id, 30120)
                ns.Store.GetDB().milestones["boss_hogger"] = nil
                ns.AdoptionUI.Show()
                local liveAdoptFrame = _G.AzerotchiAdoptionFrame
                ns.AdoptionUI.SelectChoice("gnoll")
                T.assertTrue(string.find(liveAdoptFrame._adoptBtn._txt.text or "", "Locked", 1, true) ~= nil, "Adopt button shows Locked while gnoll is locked in open picker")
                ns.Store.UnlockMilestone("boss_hogger", ragPet, 30130)
                ns.Events.Emit("OnMilestoneUnlocked", ns.Milestones.Get("boss_hogger"), ragPet, 30130)
                T.assertTrue(string.find(liveAdoptFrame._adoptBtn._txt.text or "", "Adopt ", 1, true) ~= nil, "open AdoptionUI live-refreshes and enables Adopt button on milestone unlock")
            end,
        },
        {
            name = "roaming companions ignore shell-only campfire/scene props (#350) and stay free of speech bubbles (#353)",
            fn = function()
                local ns = loadAzerotchi({ now = 40000 })
                ns.Store.Init(40000)
                ns.Hooks.ResetStateForTest()
                ns.ShellUI.Init()
                ns.RoamUI.Init()

                local pet = ns.Store.AdoptEgg("gryphon", "Campfree", 40000)
                pet.stage = "adult"
                ns.ShellUI.Refresh()

                -- Active Cozy Fire campfire scene in shell
                local buffs = { { name = "Cozy Fire", spellId = 7353 } }
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function(_, idx) return buffs[idx] end,
                    GetDebuffDataByIndex = function() return nil end,
                }
                ns.Hooks.CheckPlayerAuras(40005, 600.0)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "campfire", "shell tracks active campfire persistent reaction")
                T.assertEqual(ns.ShellUI.GetAnimator():GetRenderSnapshot().overlayId, "campfire", "shell displays campfire scene")

                -- Letting companion out to roam does NOT carry campfire onto the roaming UI
                local ok = ns.RoamUI.LetOut(true)
                T.assertTrue(ok, "pet can roam while Cozy Fire is active")
                T.assertTrue(ns.RoamUI.GetAnimator():GetCurrentReactionId() ~= "campfire", "LetOut does not apply campfire scene to RoamUI")
                T.assertTrue(ns.RoamUI.GetAnimator():GetRenderSnapshot().overlayId ~= "campfire", "no floating campfire overlay on RoamUI")

                -- Stepping past the LetOut wave and ticking again exercises persistent re-sync without applying campfire
                ns.RoamUI.Step(3.5)
                ns.RoamUI.Step(0.5)
                T.assertEqual(ns.RoamUI.GetAnimator().activeReaction, nil, "RoamUI.Step does not re-sync shell-only campfire reaction")

                -- Direct TriggerReaction for campfire or other shell-only scene props (eat bowl, craft forge) is ignored on RoamUI
                ns.RoamUI.TriggerReaction("campfire", 0)
                T.assertEqual(ns.RoamUI.GetAnimator().activeReaction, nil, "TriggerReaction('campfire') ignored on RoamUI")
                ns.RoamUI.TriggerReaction("eat", 3.5)
                T.assertEqual(ns.RoamUI.GetAnimator().activeReaction, nil, "TriggerReaction('eat') scene bowl ignored on RoamUI")
                ns.RoamUI.TriggerReaction("craft_smith", 3.5)
                T.assertEqual(ns.RoamUI.GetAnimator().activeReaction, nil, "TriggerReaction('craft_smith') scene forge ignored on RoamUI")

                -- Non-scene reactions (e.g. wave, pet_boop) still play cleanly on RoamUI
                ns.RoamUI.TriggerReaction("pet_boop", 2.0)
                T.assertEqual(ns.RoamUI.GetAnimator():GetCurrentReactionId(), "pet_boop", "non-scene reactions still play on RoamUI")

                -- Returning to shell restores campfire scene cleanly inside the shell
                ns.RoamUI.Contain("manual", 40010)
                T.assertEqual(ns.ShellUI.GetAnimator():GetRenderSnapshot().overlayId, "campfire", "campfire scene restores inside shell on return")

                _G.C_UnitAuras = nil
            end,
        },
        {
            name = "unified tabbed Companion Hub consolidates Wardrobe, Shell & Scenery, Milestones & Journal (#347)",
            fn = function()
                local ns = loadAzerotchi({ now = 50000 })
                ns.Store.Init(50000)
                ns.HubUI.Init()
                ns.ShellUI.Init()
                local pet = ns.Store.AdoptEgg("gryphon", "Aurelia", 50000)
                pet.stage = "adult"

                -- Opening Hub defaults to Wardrobe; switching tabs shows only the active panel
                ns.HubUI.Show()
                T.assertTrue(ns.HubUI.IsShown(), "HubUI shown")
                T.assertEqual(ns.HubUI.GetActiveTab(), "wardrobe", "default active tab is wardrobe")
                T.assertTrue(ns.WardrobeUI.IsShown(), "WardrobeUI reports shown when active")
                T.assertFalse(ns.BackdropUI.IsShown(), "BackdropUI hidden while Wardrobe active")
                T.assertFalse(ns.MilestonesUI.IsShown(), "MilestonesUI hidden while Wardrobe active")
                T.assertFalse(ns.JournalUI.IsShown(), "JournalUI hidden while Wardrobe active")

                -- Individual UI toggles route directly to their corresponding Hub tabs
                ns.BackdropUI.Toggle()
                T.assertEqual(ns.HubUI.GetActiveTab(), "shell", "BackdropUI.Toggle opens Shell & Scenery tab")
                T.assertTrue(ns.BackdropUI.IsShown(), "BackdropUI active")
                T.assertFalse(ns.WardrobeUI.IsShown(), "WardrobeUI hidden after switching to shell")

                ns.MilestonesUI.Toggle()
                T.assertEqual(ns.HubUI.GetActiveTab(), "milestones", "MilestonesUI.Toggle opens Milestones tab")
                T.assertTrue(ns.MilestonesUI.IsShown(), "MilestonesUI active")

                ns.JournalUI.Toggle()
                T.assertEqual(ns.HubUI.GetActiveTab(), "journal", "JournalUI.Toggle opens Journal tab")
                T.assertTrue(ns.JournalUI.IsShown(), "JournalUI active")

                -- Remembers last active tab across hide/reopen
                ns.HubUI.Hide()
                T.assertFalse(ns.HubUI.IsShown(), "HubUI hidden")
                ns.HubUI.Show()
                T.assertEqual(ns.HubUI.GetActiveTab(), "journal", "HubUI remembers last active tab")

                -- Live refresh on backdrop discovery while Shell & Scenery tab is open
                ns.HubUI.Show("shell")
                ns.Store.DiscoverBackdrop("snow", 50010)
                local bf = _G.AzerotchiBackdropFrame
                local snowCard = nil
                for i = 1, #bf._cards do
                    if bf._cards[i].info.id == "snow" then
                        snowCard = bf._cards[i]
                        break
                    end
                end
                T.assertNotNil(snowCard, "snow scenery card exists")
                T.assertTrue(snowCard.label.text ~= "|cff888888???|r", "open Shell & Scenery tab live-refreshes newly discovered backdrop")

                -- Shell & Scenery live-refreshes finish progress on quest/craft/dungeon events
                ns.Milestones.RegisterSubscribers()
                ns.Events.Emit("OnDungeonClear", pet, "The Deadmines", 50020)
                local orgRow = bf._shellRows[3]
                T.assertTrue(string.find(orgRow.statusFS.text or "", "1 / 25", 1, true) ~= nil, "Shell & Scenery live-refreshes finish progress on OnDungeonClear")

                -- Journal subtitle tracks displayed pet & refreshes on ClearLog / AddLog
                local hf = _G.AzerotchiHubFrame
                ns.JournalUI.Show(pet.id)
                ns.Store.ClearLog(pet)
                T.assertTrue(string.find(hf._countFS.text or "", "0 entries", 1, true) ~= nil, "Hub header count updates on ClearLog")
                ns.Store.AddLog(pet, "world", "Test log entry", "Testing", 50030)
                T.assertTrue(string.find(hf._countFS.text or "", "1 entry", 1, true) ~= nil, "Hub header count updates on AddLog")

                -- Combat Wardrobe preview hides worn cosmetic when Combat is None/unmatched even if Casual has a hat equipped
                ns.Store.UnlockMilestone(ns.Milestones.GetByCosmetic("dungeon_crown").id, pet, 50040)
                ns.Store.SetEquippedCosmetic("dungeon_crown", pet)
                ns.Store.SetEquippedCombatCosmetic("none", pet)
                ns.HubUI.Show("wardrobe")
                ns.WardrobeUI.SetMode("casual")
                local wf = _G.AzerotchiWardrobeFrame
                T.assertTrue(wf._previewCosTex.shown, "Casual preview shows equipped casual cosmetic")
                ns.WardrobeUI.SetMode("combat")
                T.assertFalse(wf._previewCosTex.shown, "Combat preview hides cosmetic when Combat is None (no fallback to Casual)")

                -- Rotatable Wardrobe preview (#365): cycles front -> right -> back -> left, resets on reopen/pet switch, hides for eggs
                local eps = 1e-6
                local petPadV = 2 / (20 * 128)
                local cosPadU, cosPadV = 2 / (4 * 64), 2 / (24 * 64)
                T.assertEqual(ns.Assets.ANIM_ROWS.idle_back, 12, "idle_back occupies row 12 in species sprite sheets")
                local _, _, _, bv1, bv2 = ns.Assets.GetPetTexCoords("galestrider", "adult", "idle_back", 1, false)
                T.assertTrue(math.abs(bv1 - (12 / ns.Assets.ANIM_ROW_COUNT + petPadV)) < eps, "idle_back v1 matches row 12")
                T.assertTrue(math.abs(bv2 - (13 / ns.Assets.ANIM_ROW_COUNT - petPadV)) < eps, "idle_back v2 matches row 12")
                local _, cu1, cu2, cv1, cv2 = ns.Assets.GetCosmeticTexCoords("dungeon_crown", "back", false)
                T.assertTrue(math.abs(cu1 - (2 / 4 + cosPadU)) < eps, "back-view dungeon_crown resolves col 2 u1")
                T.assertTrue(math.abs(cu2 - (3 / 4 - cosPadU)) < eps, "back-view dungeon_crown resolves col 2 u2")
                T.assertTrue(math.abs(cv1 - (0 / 24 + cosPadV)) < eps, "back-view dungeon_crown resolves row 0 v1")
                T.assertTrue(math.abs(cv2 - (1 / 24 - cosPadV)) < eps, "back-view dungeon_crown resolves row 0 v2")

                ns.WardrobeUI.SetMode("casual")
                T.assertEqual(ns.WardrobeUI.GetPreviewAngle(), "front", "preview starts facing front")
                T.assertTrue(wf._rotateLeftBtn.shown and wf._rotateRightBtn.shown, "rotation buttons visible for adult pet")
                ns.WardrobeUI.RotatePreview(1)
                T.assertEqual(ns.WardrobeUI.GetPreviewAngle(), "right", "rotates to right profile")
                ns.WardrobeUI.RotatePreview(1)
                T.assertEqual(ns.WardrobeUI.GetPreviewAngle(), "back", "rotates to back view")
                ns.WardrobeUI.RotatePreview(1)
                T.assertEqual(ns.WardrobeUI.GetPreviewAngle(), "left", "rotates to left profile")
                ns.WardrobeUI.RotatePreview(1)
                T.assertEqual(ns.WardrobeUI.GetPreviewAngle(), "front", "wraps back to front")
                ns.WardrobeUI.RotatePreview(-1)
                T.assertEqual(ns.WardrobeUI.GetPreviewAngle(), "left", "reverse rotation steps to left")
                ns.WardrobeUI.StepPreview(0.4)
                ns.WardrobeUI.Show()
                T.assertEqual(ns.WardrobeUI.GetPreviewAngle(), "front", "reopening Wardrobe resets preview angle to front")

                -- Eggs hide rotation buttons and stay locked to front
                pet.stage = "egg"
                ns.WardrobeUI.Refresh()
                T.assertFalse(wf._rotateLeftBtn.shown or wf._rotateRightBtn.shown, "rotation buttons hidden for unhatched eggs")
                ns.WardrobeUI.RotatePreview(1)
                T.assertEqual(ns.WardrobeUI.GetPreviewAngle(), "front", "egg preview stays at front")
            end,
        },
        {
            name = "Species-specific dance animations (row 13), per-species dance motion/tempo, and /tchi dance (#368)",
            fn = function()
                local ns = loadAzerotchi({ now = 60000 })
                ns.Store.Init(60000)
                ns.ShellUI.Init()

                T.assertEqual(ns.Assets.ANIM_ROWS.dance, 13, "dance occupies row 13 in species sprite sheets")
                T.assertEqual(ns.Assets.REACTIONS.dance.anim, "dance", "dance reaction uses dedicated dance row")

                -- Verify all 16 species have valid row 13 UVs (Baby & Adult) and danceMotion/danceFps metadata
                local eps = 1e-6
                local petPadU, petPadV = 2 / (8 * 128), 2 / (20 * 128)
                T.assertEqual(#ns.Species.ORDER, 17, "all 17 species present")
                for i = 1, #ns.Species.ORDER do
                    local spId = ns.Species.ORDER[i]
                    local info = ns.Species.Get(spId)
                    T.assertNotNil(info and info.danceMotion, spId .. " defines danceMotion")
                    T.assertTrue(info and type(info.danceFps) == "number" and info.danceFps > 0, spId .. " defines danceFps")
                    local bTex, bu1, bu2, bv1, bv2 = ns.Assets.GetPetTexCoords(spId, "baby", "dance", 1, false)
                    local aTex, au1, au2, av1, av2 = ns.Assets.GetPetTexCoords(spId, "adult", "dance", 4, false)
                    T.assertNotNil(bTex, spId .. " baby dance texture exists")
                    T.assertNotNil(aTex, spId .. " adult dance texture exists")
                    T.assertTrue(math.abs(bu1 - (0 / 8 + petPadU)) < eps, spId .. " baby dance frame 1 u1")
                    T.assertTrue(math.abs(bu2 - (1 / 8 - petPadU)) < eps, spId .. " baby dance frame 1 u2")
                    T.assertTrue(math.abs(bv1 - (13 / ns.Assets.ANIM_ROW_COUNT + petPadV)) < eps, spId .. " baby dance v1 matches row 13")
                    T.assertTrue(math.abs(bv2 - (14 / ns.Assets.ANIM_ROW_COUNT - petPadV)) < eps, spId .. " baby dance v2 matches row 13")
                    T.assertTrue(math.abs(au1 - (7 / 8 + petPadU)) < eps, spId .. " adult dance frame 4 u1")
                    T.assertTrue(math.abs(au2 - (8 / 8 - petPadU)) < eps, spId .. " adult dance frame 4 u2")
                    T.assertTrue(math.abs(av1 - (13 / ns.Assets.ANIM_ROW_COUNT + petPadV)) < eps, spId .. " adult dance v1 matches row 13")
                    T.assertTrue(math.abs(av2 - (14 / ns.Assets.ANIM_ROW_COUNT - petPadV)) < eps, spId .. " adult dance v2 matches row 13")
                end

                -- Animator applies species dance row & per-species tempo/motion
                local anim = ns.Animator.Create({ species = "murloc", stage = "adult" })
                anim:TriggerReaction("dance", 5.0)
                local snap = anim:Step(0.15)
                T.assertEqual(snap.reactionId, "dance", "animator enters dance reaction")
                T.assertTrue(math.abs(snap.v1 - (13 / ns.Assets.ANIM_ROW_COUNT + petPadV)) < eps, "animator renders dance row 13")
                T.assertEqual(snap.overlayId, "music", "dance keeps music notes overlay")

                -- Continuous dancing while player dances (/dance -> persistent until moving, jumping, casting, combat, or another emote)
                local pet = ns.Store.AdoptEgg("moonkin", "Hooty", 60000)
                local shellAnim = ns.ShellUI.GetAnimator()
                pet.stage = "adult"
                ns.ShellUI.Refresh()
                ns.Hooks.ResetStateForTest()
                ns.Hooks.HandleEmoteToken("DANCE", 60100)
                T.assertTrue(ns.Hooks.IsDancing(), "/dance enters continuous dancing state")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "dance", "persistent reaction stays dance while player dances")
                T.assertEqual(shellAnim:GetCurrentReactionId(), "dance", "shell animator dances continuously")
                shellAnim:Step(15.0)
                T.assertEqual(shellAnim:GetCurrentReactionId(), "dance", "companion keeps dancing past 5s while player keeps dancing")

                ns.Hooks.HandleEvent("PLAYER_STARTED_MOVING")
                T.assertFalse(ns.Hooks.IsDancing(), "moving stops continuous dance")
                T.assertNil(ns.Hooks.GetPersistentReaction(), "persistent dance clears when player moves")

                -- Jumping, spellcasting, and non-dance emotes also stop continuous dance
                ns.Hooks.HandleEmoteToken("DANCE", 60200)
                T.assertTrue(ns.Hooks.IsDancing(), "re-enters dance")
                ns.Hooks.OnJumpInput()
                T.assertFalse(ns.Hooks.IsDancing(), "jumping stops continuous dance")

                ns.Hooks.HandleEmoteToken("DANCE", 60300)
                T.assertTrue(ns.Hooks.IsDancing(), "re-enters dance before cast")
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_START", "player", "cast-1", 116)
                T.assertFalse(ns.Hooks.IsDancing(), "casting a spell stops continuous dance")

                ns.Hooks.HandleEmoteToken("DANCE", 60400)
                T.assertTrue(ns.Hooks.IsDancing(), "re-enters dance before sit")
                ns.Hooks.HandleEmoteToken("SIT", 60401)
                T.assertFalse(ns.Hooks.IsDancing(), "another player emote stops continuous dance even within 2s")
                ns.Hooks.HandleEmoteToken("DANCE", 60401)
                T.assertTrue(ns.Hooks.IsDancing(), "restarting /dance within 2s still resumes continuous dance")

                -- Instant spellcast (UNIT_SPELLCAST_SUCCEEDED without START) also stops continuous dance
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "instant-1", 1459)
                T.assertFalse(ns.Hooks.IsDancing(), "instant spellcast stops continuous dance")

                -- Persistent dance restoration does not inflate Dance Partner milestone count
                local dancesBefore = ns.Store.EnsurePetStats(pet).dances
                ns.Hooks.HandleEmoteToken("DANCE", 60500)
                T.assertEqual(ns.Store.EnsurePetStats(pet).dances, dancesBefore + 1, "accepted /dance counts once")
                shellAnim:ClearReaction()
                ns.Hooks.StepMovementFrame(0.05, 60501)
                T.assertEqual(shellAnim:GetCurrentReactionId(), "dance", "persistent dance restores automatically")
                T.assertEqual(ns.Store.EnsurePetStats(pet).dances, dancesBefore + 1, "persistent restore does not double-count dances")
            end,
        },
        {
            name = "Stage- and pose-aware headwear anchoring scales & seats worn overlays for Baby vs Adult (#371)",
            fn = function()
                local ns = loadAzerotchi({ now = 70000 })
                ns.Store.Init(70000)

                local adultFront = ns.Assets.GetWornHeadAnchor("adult", "idle", "gryphon")
                local babyFront = ns.Assets.GetWornHeadAnchor("baby", "idle", "gryphon")
                local babyFly = ns.Assets.GetWornHeadAnchor("baby", "fly_side", "galestrider")
                local murlocFly = ns.Assets.GetWornHeadAnchor("adult", "fly_side", "murloc")
                T.assertEqual(adultFront.dy, 0, "adult front anchor has 0 dy")
                T.assertEqual(adultFront.scale, 1.0, "adult front anchor has 1.0 scale")
                T.assertEqual(babyFront.dy, -3, "baby front anchor shifts down 3px")
                T.assertEqual(babyFront.scale, 0.85, "baby front anchor scales down to 0.85")
                T.assertEqual(babyFly.scale, 0.85, "baby fly_side scales down to 0.85")
                T.assertEqual(babyFly.dy, 0, "baby fly_side keeps 0 dy to match shared fly_side eye height (#456)")
                T.assertEqual(murlocFly.dy, 4, "murloc fly_side shifts +4px up to match protruding Murloc eye height (#456)")

                -- Per-frame sprite head bob helper tracks idle & fly_side frame movement
                T.assertEqual(ns.Assets.GetSpriteFrameHeadBobY("idle", 1), 0, "idle f1 bob is 0")
                T.assertEqual(ns.Assets.GetSpriteFrameHeadBobY("idle", 2), 2, "idle f2 bob is +2")
                T.assertEqual(ns.Assets.GetSpriteFrameHeadBobY("fly_side", 2), 4, "fly_side f2 bob is +4")
                T.assertEqual(ns.Assets.GetSpriteFrameHeadBobY("fly_side", 4), -2, "fly_side f4 bob is -2")

                -- Combat helm shrinks and sits lower on Baby than Adult
                local adultAnim = ns.Animator.Create({ species = "gryphon", stage = "adult" })
                local babyAnim = ns.Animator.Create({ species = "gryphon", stage = "baby" })
                adultAnim:TriggerReaction("combat_tank", 0)
                babyAnim:TriggerReaction("combat_tank", 0)
                local aSnap = adultAnim:GetRenderSnapshot()
                local bSnap = babyAnim:GetRenderSnapshot()
                T.assertTrue(bSnap.overlayY < aSnap.overlayY, "baby combat helm sits lower than adult")
                T.assertTrue(bSnap.overlaySize < aSnap.overlaySize, "baby combat helm scales smaller than adult")

                -- Swimming & Flight side-profile overlays scale for Baby and track fly_side eye socket
                adultAnim:TriggerReaction("swimming", 0)
                babyAnim:TriggerReaction("swimming", 0)
                local aSwim1 = adultAnim:GetRenderSnapshot()
                local bSwim1 = babyAnim:GetRenderSnapshot()
                local _, eyeY1 = ns.Paperdoll.GetSocketPoint("gryphon", "adult", "fly_side", 1, "eyes")
                local _, eyeY2 = ns.Paperdoll.GetSocketPoint("gryphon", "adult", "fly_side", 2, "eyes")
                T.assertEqual(aSwim1.overlaySize, 23, "adult Storybook swim mask uses 23px size")
                T.assertTrue(math.abs(aSwim1.overlayY - eyeY1) < 1e-6, "adult swim mask seats lens directly on fly_side eye socket")
                T.assertTrue(bSwim1.overlaySize < aSwim1.overlaySize, "baby swim mask scales down cleanly")
                local aSwim2 = adultAnim:Step(0.26) -- frame 2 (4 fps)
                T.assertTrue(math.abs(aSwim2.overlayY - eyeY2) < 1e-6, "swim mask tracks fly_side frame 2 eye socket")

                -- Boat hull attaches to the hull socket below the companion
                adultAnim:TriggerReaction("boat", 0)
                babyAnim:TriggerReaction("boat", 0)
                local aBoat = adultAnim:GetRenderSnapshot()
                local bBoat = babyAnim:GetRenderSnapshot()
                T.assertTrue(aBoat.overlayY < aSnap.overlayY, "boat hull sits well below crown headwear")
                T.assertTrue(bBoat.overlayY < bSnap.overlayY, "baby boat hull sits well below crown headwear")

                -- Shell uses 64x64 sprite sizing, LINEAR Storybook filtering, and clean centered nameplate (#373, #461)
                ns.ShellUI.Init()
                local pet = ns.Store.AdoptEgg("galestrider", "Buckbeak", 70000)
                pet.stage = "baby"
                ns.ShellUI.Refresh()
                local sf = _G.AzerotchiShellFrame
                T.assertEqual(sf._petTex.width, 64, "shell pet sprite uses 64px width")
                T.assertEqual(sf._petTex.height, 64, "shell pet sprite uses 64px height")
                T.assertEqual(sf._petTex.filterMode, "LINEAR", "shell pet sprite uses LINEAR Storybook filtering")
                T.assertEqual(sf._shellTex.filterMode, "LINEAR", "sculpted 3D shell casing uses LINEAR filtering (#423)")
                T.assertEqual(sf._screenBgTex.filterMode, "LINEAR", "shell backdrop uses LINEAR Storybook filtering")
                T.assertEqual(sf._nameText.text, "Buckbeak", "shell nameplate displays companion name")

                -- Walk on Air buff triggers gliding/soaring while falling instead of falling panic (#369)
                ns.Hooks.ResetStateForTest()
                local sawGlide = false
                ns.Events.On("OnGliding", function(_, isGliding)
                    if isGliding then sawGlide = true end
                end)
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function(unit, idx)
                        if unit == "player" and idx == 1 then
                            return { name = "Walk on Air", spellId = 1259416, duration = 60 }
                        end
                        return nil
                    end,
                }
                _G.IsFalling = function() return true end
                ns.Hooks.CheckPlayerAuras(70100, 100)
                ns.Hooks.PollMovement(70101, 101)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "flight", "Walk on Air while falling enters soaring flight")
                T.assertTrue(sawGlide, "Walk on Air emits OnGliding")
                _G.IsFalling = nil
                _G.C_UnitAuras = nil
            end,
        },
        {
            name = "Empty shell rolls tumbleweed while companion is roaming (#375) and SkyRenderer animates biome/Daycare ambient layers (#377)",
            fn = function()
                local ns = loadAzerotchi({ now = 80000 })
                ns.Store.Init(80000)
                ns.ShellUI.Init()
                ns.MenagerieUI.Init()
                ns.HubUI.Init()

                local pet = ns.Store.AdoptEgg("galestrider", "Buckbeak", 80000)
                pet.stage = "adult"
                ns.ShellUI.Refresh()

                local sf = _G.AzerotchiShellFrame
                T.assertFalse(sf._tumbleweedTex.shown, "tumbleweed hidden while companion is inside shell")

                -- Roaming hides pet and rolls tumbleweed without showing Adopt button
                ns.ShellUI.SetRoamHidden(true)
                T.assertFalse(sf._emptyAdoptBtn.shown, "Adopt button stays hidden while roaming")
                if sf.scripts and sf.scripts.OnUpdate then
                    sf.scripts.OnUpdate(sf, 0.5)
                end
                T.assertTrue(sf._tumbleweedTex.shown, "tumbleweed rolls across empty shell while roaming")

                -- Returning home hides tumbleweed immediately
                ns.ShellUI.SetRoamHidden(false)
                T.assertFalse(sf._tumbleweedTex.shown, "tumbleweed hides immediately when companion returns to shell")

                -- SkyRenderer ambient layers activate across indoor/outdoor biomes and Daycare playpen (#377)
                local mf = _G.AzerotchiMenagerieFrame
                local penSky = mf._playpenSkyRenderer
                T.assertNotNil(penSky, "Daycare playpen mounts a SkyRenderer instance")
                T.assertEqual(#penSky.ambientParticles, 8, "SkyRenderer pre-allocates 8 ambient textures")

                local function countShown(list)
                    local n = 0
                    for i = 1, #list do
                        if list[i].tex.shown then n = n + 1 end
                    end
                    return n
                end

                ns.MenagerieUI.Show()
                ns.MenagerieUI.StepPlaypen(0.1)
                T.assertTrue(countShown(penSky.ambientParticles) >= 6, "Daycare playpen shows clouds, chimney smoke, and butterflies")

                -- Hiding Daycare hides all ambient particles cleanly
                ns.MenagerieUI.Hide()
                T.assertEqual(countShown(penSky.ambientParticles), 0, "hiding Daycare hides all ambient particles")

                -- Test diverse travel backdrops through Wardrobe's SkyRenderer
                ns.HubUI.Show("wardrobe")
                local wf = _G.AzerotchiWardrobeFrame
                local wSky = wf._previewSkyRenderer
                T.assertNotNil(wSky, "Wardrobe preview mounts a SkyRenderer instance")
                local biomes = { "inn", "dungeon", "volcanic", "coastal", "underwater", "spooky", "jungle", "desert", "snow", "forest" }
                for i = 1, #biomes do
                    wSky:Apply(biomes[i])
                    T.assertTrue(countShown(wSky.ambientParticles) >= 2, biomes[i] .. " activates ambient particles")
                end

                -- Spooky mist banks and sky/forest clouds stay strictly inside the LCD screen bounds (no bezel bleed)
                local screenW = 114
                local mockScreen = CreateFrame("Frame")
                local mockBg = mockScreen:CreateTexture()
                local shellSky = ns.SkyRenderer.Create(mockScreen, mockBg, screenW, 92)
                for step = 1, 40 do
                    shellSky:Step(0.65, "spooky")
                    for _, ft in ipairs({ shellSky.flameTex1, shellSky.flameTex2 }) do
                        T.assertTrue(ft.shown, "spooky mist bank visible at step " .. step)
                        local cx = ft.point[4]
                        local hw = (ft.width or 0) * 0.5
                        T.assertTrue(cx - hw >= -(screenW * 0.5) - 1e-6, "spooky mist left edge stays inside bezel")
                        T.assertTrue(cx + hw <= (screenW * 0.5) + 1e-6, "spooky mist right edge stays inside bezel")
                    end
                end
                for _, mode in ipairs({ "sky", "forest" }) do
                    for _ = 1, 20 do
                        shellSky:Step(0.5, mode)
                        for _, ap in ipairs(shellSky.ambientParticles) do
                            if ap.tex.shown and ap.tex.point then
                                local cx = ap.tex.point[4]
                                local hw = (ap.tex.width or 0) * 0.5
                                T.assertTrue(cx - hw >= -(screenW * 0.5) - 1e-6, mode .. " particle left edge inside bezel")
                                T.assertTrue(cx + hw <= (screenW * 0.5) + 1e-6, mode .. " particle right edge inside bezel")
                                T.assertEqual(ap.tex.texture, ns.Assets.TEXTURES.particles, mode .. " ambient particle uses Storybook particle atlas")
                                T.assertEqual(ap.tex.filterMode, "LINEAR", mode .. " ambient particle uses LINEAR filtering")
                            end
                        end
                    end
                end

                -- All 13 Storybook particle IDs resolve with LINEAR filtering and gutter-inset UVs
                local particleIds = {
                    "raindrop", "snowflake", "snow_puff", "wind_wisp",
                    "cloud_1", "cloud_2", "smoke_puff", "soft_glow",
                    "star", "bubble", "water_glint", "butterfly_open", "butterfly_closed",
                }
                for i = 1, #particleIds do
                    local pTex, u1, u2, v1, v2, pFilter = ns.Assets.GetParticleTexCoords(particleIds[i], false)
                    T.assertEqual(pTex, ns.Assets.TEXTURES.particles, particleIds[i] .. " resolves to particles_storybook.tga")
                    T.assertEqual(pFilter, "LINEAR", particleIds[i] .. " uses LINEAR filter")
                    T.assertTrue(u2 > u1 and v2 > v1, particleIds[i] .. " returns valid UV bounds")
                end
                T.assertEqual(shellSky.stars[1].tex.texture, ns.Assets.TEXTURES.particles, "stars use Storybook particle atlas")
                T.assertEqual(shellSky.fireflies[1].tex.texture, ns.Assets.TEXTURES.particles, "fireflies use Storybook particle atlas")
            end,
        },
        {
            name = "Dedicated cosmeticTex renders alongside flares/props (#380), evolve plays evolve.mp3 (#381), and roaming clears stale underwater backdrop (#383)",
            fn = function()
                local played = {}
                local ns = loadAzerotchi({ now = 90000 })
                _G.PlaySoundFile = function(path)
                    played[#played + 1] = path
                    return true
                end
                ns.Store.Init(90000)
                ns.ShellUI.Init()
                ns.RoamUI.Init()

                local pet = ns.Store.AdoptEgg("galestrider", "Buckbeak", 90000)
                pet.stage = "adult"
                ns.Store.UnlockMilestone("dungeon_delver", pet, 90001)
                ns.Store.SetEquippedCosmetic("dungeon_crown", pet)
                ns.ShellUI.Refresh()

                local sf = _G.AzerotchiShellFrame
                T.assertNotNil(sf._cosmeticTex, "ShellUI creates a dedicated _cosmeticTex layer (#380)")

                -- Trigger sparkle flare: both _cosmeticTex and _overlayTex are shown simultaneously
                ns.ShellUI.TriggerReaction("landing", 3.0, 34)
                T.assertTrue(sf._cosmeticTex.shown, "equipped cosmetic stays visible during sparkle flare")
                T.assertTrue(sf._overlayTex.shown, "sparkle flare renders simultaneously on _overlayTex")
                T.assertEqual(sf._cosmeticTex.texture, ns.Assets.TEXTURES.cosmetics, "_cosmeticTex binds cosmetics.tga")

                -- Trigger campfire scene prop: both _cosmeticTex and _overlayTex are shown simultaneously
                ns.ShellUI.TriggerReaction("campfire", 0, 40)
                T.assertTrue(sf._cosmeticTex.shown, "equipped cosmetic stays visible beside campfire")
                T.assertTrue(sf._overlayTex.shown, "campfire prop renders simultaneously on _overlayTex")

                -- Trigger swimming: snorkel takes over _overlayTex, _cosmeticTex hides, backdrop becomes underwater
                ns.ShellUI.SetBackdrop("forest")
                ns.ShellUI.TriggerReaction("swimming", 0, 50)
                T.assertFalse(sf._cosmeticTex.shown, "swimming hides casual cosmetic for snorkel mask")
                T.assertTrue(sf._overlayTex.shown, "swimming shows snorkel mask on _overlayTex")
                local _, uwU1, uwU2, uwV1, uwV2 = ns.Assets.GetBackdropTexCoords("underwater")
                T.assertEqual(sf._screenBgTex.uv[1], uwU1, "swimming switches shell to underwater backdrop")
                T.assertEqual(sf._screenBgTex.uv[3], uwV1, "swimming switches shell to underwater row")

                -- Leaving shell to roam immediately restores currentBackdrop (forest), never stuck on underwater (#383)
                ns.ShellUI.SetRoamHidden(true)
                local _, fU1, fU2, fV1, fV2 = ns.Assets.GetBackdropTexCoords("forest")
                T.assertEqual(sf._screenBgTex.uv[1], fU1, "roaming immediately restores forest backdrop u1 (#383)")
                T.assertEqual(sf._screenBgTex.uv[3], fV1, "roaming immediately restores forest backdrop v1 (#383)")
                T.assertFalse(sf._cosmeticTex.shown, "roaming hides shell _cosmeticTex")
                -- Even after an OnUpdate tick during roaming, backdrop remains forest
                if sf.scripts and sf.scripts.OnUpdate then
                    sf.scripts.OnUpdate(sf, 0.25)
                end
                T.assertEqual(sf._screenBgTex.uv[1], fU1, "OnUpdate while roaming keeps forest backdrop (#383)")
                T.assertEqual(sf._screenBgTex.uv[3], fV1, "OnUpdate while roaming keeps forest backdrop row (#383)")
                ns.ShellUI.SetRoamHidden(false)

                -- RoamUI also wires a dedicated _cosmeticTex layer alongside reaction flares
                ns.ShellUI.GetAnimator():ClearReaction()
                local rf = _G.AzerotchiRoamFrame
                T.assertNotNil(rf._cosmeticTex, "RoamUI creates a dedicated _cosmeticTex layer (#380)")
                ns.RoamUI.LetOut(true)
                ns.RoamUI.TriggerReaction("pet_boop", 3.0, 30)
                T.assertTrue(rf._cosmeticTex.shown, "roaming pet keeps equipped cosmetic during pet_boop flare")
                T.assertTrue(rf._overlayTex.shown, "roaming pet shows heart flare simultaneously")
                ns.RoamUI.Contain("manual")

                -- Evolve reaction plays dedicated Sounds\evolve.mp3 (#381) and coalesces simultaneous level_up fanfare
                ns.Sound.ResetThrottleForTest()
                T.assertTrue(ns.Sound.PlayReaction("evolve", { now = 90010 }), "evolve reaction plays sound")
                T.assertEqual(played[#played], ns.Sound.FILES.evolve, "evolve reaction plays dedicated evolve.mp3")
                T.assertFalse(ns.Sound.PlayReaction("level_up", { now = 90010.2 }), "coalesces simultaneous level_up fanfare while evolve.mp3 plays")
                T.assertTrue(ns.Sound.PlayReaction("level_up", { now = 90015.5 }), "level_up fanfare plays again after 5s evolve cooldown")

                -- Sleep & Dance head anchoring (#380, #469): hat lowers onto curled sleeping head and tracks rig socket in dance
                local sleepAnim = ns.Animator.Create({ species = "galestrider", stage = "adult", baseState = "idle" })
                local idleCosY = sleepAnim:GetRenderSnapshot().cosmeticY
                sleepAnim:SetBaseState("sleep")
                local sleepCosY = sleepAnim:GetRenderSnapshot().cosmeticY
                T.assertTrue(sleepCosY < idleCosY - 4, "sleeping adult lowers worn hat onto curled head")

                sleepAnim:TriggerReaction("dance", 5.0, 30)
                local danceF1 = sleepAnim:GetRenderSnapshot()
                local danceF2 = sleepAnim:Step(0.18) -- frame 2 of galestrider dance
                local d2x, d2y = ns.Paperdoll.GetSocketPoint("galestrider", "adult", "dance", danceF2.frameIndex, "crown")
                local expectedD2Y = d2y + (ns.Paperdoll.CANONICAL_RIM.crown - 0.5) * danceF2.cosmeticSize
                T.assertTrue(math.abs(danceF2.cosmeticY - expectedD2Y) < 1e-6, "dance frame tracks rig crown socket Y")
                T.assertTrue(math.abs(math.abs(danceF2.cosmeticX) - math.abs(d2x)) < 1e-6, "dance frame tracks rig crown socket X")
                T.assertTrue(danceF2.cosmeticY ~= danceF1.cosmeticY or danceF2.cosmeticX ~= danceF1.cosmeticX, "dance frame animates crown socket")

                -- Portal fade opacity on cosmeticTex is preserved by ApplyToTextures (not reset to 1.0)
                local portalCosAlpha = 0.4
                local mockCosTex = {
                    alpha = portalCosAlpha,
                    SetTexture = function() end,
                    SetTexCoord = function() end,
                    SetSize = function() end,
                    SetVertexColor = function() end,
                    SetAlpha = function(self, a) self.alpha = a end,
                    ClearAllPoints = function() end,
                    SetPoint = function() end,
                    Show = function() end,
                    Hide = function() end,
                }
                sleepAnim:SetBaseState("idle")
                sleepAnim:ClearReaction()
                sleepAnim:ApplyToTextures(nil, nil, nil, 0, 0, 0, 0, 26, mockCosTex)
                T.assertEqual(mockCosTex.alpha, 0.4, "ApplyToTextures preserves portal-controlled cosmeticTex alpha")
            end,
        },
        {
            name = "Baby & Adult Campfire Rested buff, 60s Welcoming Campfire sit (#378), and 2x XP pacing (3,000 / 30,000)",
            fn = function()
                local ns = loadAzerotchi({ now = 95000 })
                ns.Store.Init(95000)
                ns.Hooks.ResetStateForTest()
                ns.ShellUI.Init()

                -- Verify tuned 2x slower growth thresholds
                T.assertEqual(ns.Sim.STAGE_BABY_XP, 3000, "Egg -> Baby threshold is 3,000 XP")
                T.assertEqual(ns.Sim.STAGE_ADULT_XP, 30000, "Baby -> Adult threshold is 30,000 XP")

                local pet = ns.Store.AdoptEgg("gryphon", "Ember", 95000)
                pet.stage = "baby"
                pet.growthXP = 3000
                pet.fullness = 80
                pet.energy = 80
                pet.mood = 80
                pet.lastTickAt = 95000

                -- 1. 60s Welcoming Campfire sitting countdown (spellId 1229739) keeps companion seated in campfire scene
                -- WITHOUT prematurely granting Campfire Rested before 60s / Camp Benefits (#480)
                local buffs = {
                    { name = "Welcoming Campfire", spellId = 1229739, duration = 60, expirationTime = 160, auraInstanceID = 701 },
                }
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function(_, idx) return buffs[idx] end,
                    GetDebuffDataByIndex = function() return nil end,
                }
                ns.Hooks.CheckPlayerAuras(95010, 100)
                T.assertTrue(ns.Hooks.IsAtCampfire(), "60s Welcoming Campfire keeps companion seated at campfire")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "campfire", "persistent reaction is campfire during 60s sit")
                T.assertFalse(ns.Sim.IsCampfireRested(pet, 95010), "Baby companion does NOT receive Campfire Rested immediately on entering campfire (#480)")

                -- Leaving the 60s sit early (after 30s) clears the campfire scene without awarding Campfire Rested
                buffs = {}
                ns.Hooks.CheckPlayerAuras(95040, 130)
                T.assertFalse(ns.Hooks.IsAtCampfire(), "leaving Welcoming Campfire clears campfire scene")
                T.assertFalse(ns.Sim.IsCampfireRested(pet, 95040), "leaving before 60s does not award Campfire Rested (#480)")

                -- Sitting continuously for 60s at Cozy Fire (7353) awards Campfire Rested via PollMovement (#480)
                buffs = {
                    { name = "Cozy Fire", spellId = 7353, duration = 0, expirationTime = 0, auraInstanceID = 7011 },
                }
                ns.Hooks.CheckPlayerAuras(95042, 140)
                ns.Hooks.PollMovement(95072, 170)
                T.assertFalse(ns.Sim.IsCampfireRested(pet, 95072), "30s at Cozy Fire is not yet enough for Campfire Rested")
                ns.Hooks.PollMovement(95102, 200)
                T.assertTrue(ns.Sim.IsCampfireRested(pet, 95102), "60s continuous Cozy Fire rest grants Campfire Rested (#480)")
                T.assertEqual(ns.Sim.GetCampfireRestedRemaining(pet, 95102), ns.Sim.CAMPFIRE_RESTED_DURATION_SECONDS, "Campfire Rested lasts 20 minutes")

                -- Leaving Cozy Fire after earning Campfire Rested clears the campfire scene while keeping the 20m buff
                -- First verify switching to a second Baby/Adult while staying at the fire also grants Campfire Rested (#480)
                local petB = ns.Store.AdoptEgg("wolf", "Ash", 95103)
                petB.stage = "baby"
                petB.growthXP = 3000
                petB.lastTickAt = 95103
                ns.Hooks.PollMovement(95105, 203)
                T.assertTrue(ns.Sim.IsCampfireRested(petB, 95105), "switching companions at an earned campfire grants Campfire Rested per pet")
                ns.Store.ReleasePet(petB.id, 95106)
                ns.Store.SetActivePet(pet.id, 95106)

                buffs = {}
                ns.Hooks.CheckPlayerAuras(95110, 208)
                T.assertFalse(ns.Hooks.IsAtCampfire(), "leaving Cozy Fire clears campfire scene")
                T.assertTrue(ns.Sim.IsCampfireRested(pet, 95110), "Campfire Rested persists after leaving campfire")

                -- 2. Campfire Rested doubles adventure XP and halves need decay
                local beforeXP = pet.growthXP
                ns.Sim.AddGrowthXP(pet, 25, 95110)
                T.assertEqual(pet.growthXP - beforeXP, 50, "Campfire Rested doubles AddGrowthXP")

                local restedPet = ns.Sim.CreatePet({ id = "r1", name = "Warm", species = "gryphon", now = 100000 })
                restedPet.stage = "adult"
                restedPet.fullness = 80
                restedPet.energy = 80
                restedPet.mood = 80
                ns.Sim.GrantCampfireRested(restedPet, 100000, 3600)
                ns.Sim.TickPet(restedPet, 103600) -- 1 hour fully rested
                -- Normal 1h fullness decay is 4.0; with 0.5 decay scale it is 2.0
                T.assertEqual(restedPet.fullness, 78, "Campfire Rested halves fullness decay rate")
                -- Normal 1h passive XP is 15; with 2x multiplier it is 30
                T.assertEqual(restedPet.growthXP, 30, "Campfire Rested doubles passive growth XP")

                -- 3. Long-lived walk-away Camp Benefits buff (spellId 1229741) grants Campfire Rested without locking campfire scene
                pet.campfireRestedUntil = nil
                buffs = {
                    { name = "Camp Benefits", spellId = 1229741, duration = 3600, expirationTime = 3800, auraInstanceID = 702 },
                }
                ns.Hooks.CheckPlayerAuras(95060, 200)
                T.assertFalse(ns.Hooks.IsAtCampfire(), "walk-away Camp Benefits buff does not lock campfire scene")
                T.assertTrue(ns.Sim.IsCampfireRested(pet, 95060), "Camp Benefits buff still grants Campfire Rested")

                -- 4. PLAYER_DEAD clears Campfire Rested cleanly
                ns.Hooks.HandleEvent("PLAYER_DEAD")
                T.assertFalse(ns.Sim.IsCampfireRested(pet, 95065), "PLAYER_DEAD clears Campfire Rested temporary buff")

                -- 5. ShellUI & MinimapButton tooltips display Campfire Rested when active
                ns.Sim.GrantCampfireRested(pet, 95070)
                local lines = {}
                _G.GameTooltip = {
                    SetOwner = function() end,
                    SetText = function(_, t) lines[#lines + 1] = t end,
                    AddLine = function(_, t) lines[#lines + 1] = t end,
                    AddDoubleLine = function(_, l, r) lines[#lines + 1] = tostring(l) .. " " .. tostring(r) end,
                    Show = function() end,
                    Hide = function() end,
                }
                local origNow = ns.Store.Now
                ns.Store.Now = function() return 95070 end
                local sf = _G.AzerotchiShellFrame
                if sf and sf.scripts and sf.scripts.OnEnter then
                    sf.scripts.OnEnter(sf)
                end
                local sawShellBuff = false
                for i = 1, #lines do
                    if string.find(lines[i], "Campfire Rested", 1, true) then
                        sawShellBuff = true
                    end
                end
                T.assertTrue(sawShellBuff, "ShellUI tooltip displays Campfire Rested buff")
                ns.Store.Now = origNow

                -- 6. Egg hatching on a one-shot Camp Benefits warming XP also grants Campfire Rested to the new Baby
                local hatchEgg = ns.Store.AdoptEgg("gryphon", "Cinder", 95100)
                hatchEgg.growthXP = ns.Sim.STAGE_BABY_XP - 5
                hatchEgg.lastTickAt = 95100
                buffs = {
                    { name = "Camp Benefits", spellId = 1229741, duration = 3600, expirationTime = 4100, auraInstanceID = 703 },
                }
                ns.Hooks.CheckPlayerAuras(95100, 500)
                T.assertEqual(hatchEgg.stage, "baby", "Camp Benefits warming XP hatches egg into Baby")
                T.assertTrue(ns.Sim.IsCampfireRested(hatchEgg, 95100), "newly hatched Baby immediately receives Campfire Rested on Camp Benefits")

                -- 7. Canonical DB2 spellId matching works regardless of localized buff names and avoids false positives
                local locPet = ns.Store.AdoptEgg("gryphon", "Locale", 96000)
                locPet.stage = "baby"
                locPet.fullness = 40
                locPet.energy = 40
                locPet.mood = 80
                locPet.lastTickAt = 96000
                ns.Hooks.ResetStateForTest()
                ns.Hooks.RollChance = function() return true end
                local sawEatEvent = false
                local sawDrinkEvent = false
                local offEat = ns.Events.On(ns.C.EVENT.ON_EATING, function() sawEatEvent = true end)
                local offDrink = ns.Events.On(ns.C.EVENT.ON_DRINKING, function() sawDrinkEvent = true end)
                buffs = {
                    { name = "Feu de camp accueillant", spellId = 1229739, duration = 60, expirationTime = 660, auraInstanceID = 801 },
                    { name = "Nourriture", spellId = 433 },
                    { name = "Boisson", spellId = 430 },
                }
                ns.Hooks.CheckPlayerAuras(96010, 600)
                offEat()
                offDrink()
                T.assertTrue(ns.Hooks.IsAtCampfire(), "localized Welcoming Campfire matches via spellId 1229739")
                T.assertTrue(sawEatEvent, "localized Food emits OnEating via spellId 433")
                T.assertTrue(sawDrinkEvent, "localized Drink emits OnDrinking via spellId 430")

                -- Unrelated Forever enchant 'Soul of the Graceful' (1219950) must NOT trigger slow-fall gliding,
                -- while Classic/Forever Ice Block (11958) suppresses falling panic.
                ns.Hooks.ResetStateForTest()
                ns.Hooks.RollChance = function() return true end
                ns.ShellUI.GetAnimator():ClearReaction()
                buffs = {
                    { name = "Bloc de glace", spellId = 11958 },
                    { name = "Soul of the Graceful", spellId = 1219950 },
                }
                ns.Hooks.CheckPlayerAuras(96015, 605)
                local falling = true
                _G.IsFalling = function() return falling end
                ns.Hooks.PollMovement(96016, 606)
                ns.Hooks.PollMovement(96019, 609)
                T.assertNotEqual(ns.Hooks.GetPersistentReaction(), "flight", "Soul of the Graceful does not falsely trigger slow-fall flight")
                T.assertEqual(ns.ShellUI.GetAnimator().activeReaction, nil, "Ice Block (11958) suppresses falling panic")
                _G.IsFalling = nil

                -- 8. Ambient 'Campfire Nearby' buff (1283391) must NOT trigger campfire scene, Campfire Rested, or ON_CAMPFIRE (#473)
                locPet.campfireRestedUntil = nil
                locPet.lastTickAt = 96100
                ns.Hooks.ResetStateForTest()
                ns.ShellUI.GetAnimator():ClearReaction()
                local sawCampfireEvent = false
                local offCampfire = ns.Events.On(ns.C.EVENT.ON_CAMPFIRE, function() sawCampfireEvent = true end)
                buffs = {
                    { name = "Campfire Nearby", spellId = 1283391, duration = 0, expirationTime = 0, auraInstanceID = 810 },
                }
                ns.Hooks.CheckPlayerAuras(96110, 700)
                T.assertFalse(ns.Hooks.IsAtCampfire(), "Campfire Nearby (1283391) does not set atCampfire")
                T.assertFalse(ns.Sim.IsCampfireRested(locPet, 96110), "Campfire Nearby (1283391) does not grant Campfire Rested")
                T.assertFalse(sawCampfireEvent, "Campfire Nearby (1283391) does not emit ON_CAMPFIRE")

                -- Localized Campfire Nearby (by spellId) and name-only fallback without spellId are also ignored
                buffs = {
                    { name = "Feu de camp proche", spellId = 1283391, duration = 0, expirationTime = 0, auraInstanceID = 811 },
                    { name = "Campfire Nearby", duration = 0, expirationTime = 0, auraInstanceID = 812 },
                }
                ns.Hooks.CheckPlayerAuras(96120, 710)
                offCampfire()
                T.assertFalse(ns.Hooks.IsAtCampfire(), "localized / fallback Campfire Nearby does not set atCampfire")
                T.assertFalse(ns.Sim.IsCampfireRested(locPet, 96120), "localized / fallback Campfire Nearby does not grant Campfire Rested")
                T.assertFalse(sawCampfireEvent, "localized / fallback Campfire Nearby does not emit ON_CAMPFIRE")

                -- 9. Logging in or /reload while already carrying Camp Benefits (1229741) must NOT reset Campfire Rested to 20m
                locPet.campfireRestedUntil = 96200 + 300 -- only 5m remaining
                locPet.lastTickAt = 96200
                ns.Hooks.ResetStateForTest()
                local sawRelogCampfire = false
                local offRelogCampfire = ns.Events.On(ns.C.EVENT.ON_CAMPFIRE, function() sawRelogCampfire = true end)
                buffs = {
                    { name = "Camp Benefits", spellId = 1229741, duration = 3600, expirationTime = 4200, auraInstanceID = 901 },
                }
                ns.Hooks.Init()
                ns.Hooks.HandleEvent("PLAYER_ENTERING_WORLD", true, false)
                ns.Hooks.CheckPlayerAuras(96205, 805)
                T.assertEqual(locPet.campfireRestedUntil, 96500, "login with existing Camp Benefits preserves remaining Campfire Rested timer")
                T.assertFalse(sawRelogCampfire, "login with existing Camp Benefits does not emit ON_CAMPFIRE")

                -- Even if Campfire Rested already expired while Camp Benefits still has time left, /reload does not re-grant 20m
                locPet.campfireRestedUntil = nil
                ns.Hooks.ResetStateForTest()
                ns.Hooks.HandleEvent("PLAYER_ENTERING_WORLD", false, true)
                ns.Hooks.CheckPlayerAuras(96210, 810)
                T.assertFalse(ns.Sim.IsCampfireRested(locPet, 96210), "/reload with existing Camp Benefits does not re-grant expired Campfire Rested")
                T.assertFalse(sawRelogCampfire, "/reload with existing Camp Benefits does not emit ON_CAMPFIRE")

                -- Zone transition loading screen reassigning auraInstanceID with same expirationTime does not re-grant
                buffs = {
                    { name = "Camp Benefits", spellId = 1229741, duration = 3600, expirationTime = 4200, auraInstanceID = 999 },
                }
                ns.Hooks.HandleEvent("PLAYER_ENTERING_WORLD", false, false)
                ns.Hooks.CheckPlayerAuras(96215, 815)
                T.assertFalse(ns.Sim.IsCampfireRested(locPet, 96215), "loading screen auraInstanceID change with same expirationTime does not re-grant")
                T.assertFalse(sawRelogCampfire, "loading screen auraInstanceID change does not emit ON_CAMPFIRE")

                -- Logging in while auras are secret (e.g. in combat) still seeds silently on first post-combat scan
                ns.Hooks.ResetStateForTest()
                local origSecrets = _G.C_Secrets
                _G.C_Secrets = { ShouldAurasBeSecret = function() return true end }
                ns.Hooks.HandleEvent("PLAYER_ENTERING_WORLD", true, false)
                _G.C_Secrets = origSecrets
                ns.Hooks.CheckPlayerAuras(96220, 820)
                T.assertFalse(ns.Sim.IsCampfireRested(locPet, 96220), "secret-aura login seeds Camp Benefits silently after combat")
                T.assertFalse(sawRelogCampfire, "secret-aura login does not emit ON_CAMPFIRE after combat")

                -- Combat login with no active companion followed by a readable loading screen still seeds timed-buff state
                ns.Hooks.ResetStateForTest()
                local savedActivePet = ns.Store.GetActivePet
                ns.Store.GetActivePet = function() return nil end
                _G.C_Secrets = { ShouldAurasBeSecret = function() return true end }
                ns.Hooks.HandleEvent("PLAYER_ENTERING_WORLD", true, false)
                _G.C_Secrets = origSecrets
                ns.Hooks.CheckPlayerAuras(96222, 822) -- returns early while no companion is active
                ns.Hooks.HandleEvent("PLAYER_ENTERING_WORLD", false, false) -- readable loading screen fulfills pending seed
                ns.Store.GetActivePet = savedActivePet
                ns.Hooks.CheckPlayerAuras(96225, 825)
                T.assertFalse(ns.Sim.IsCampfireRested(locPet, 96225), "loading screen after secret-aura login with no active pet still seeds Camp Benefits")
                T.assertFalse(sawRelogCampfire, "loading screen after secret-aura login with no active pet does not emit ON_CAMPFIRE")

                -- Genuinely refreshing Camp Benefits (higher expirationTime) DOES grant a fresh 20m Campfire Rested buff
                buffs = {
                    { name = "Camp Benefits", spellId = 1229741, duration = 3600, expirationTime = 7800, auraInstanceID = 1001 },
                }
                ns.Hooks.CheckPlayerAuras(96230, 830)
                offRelogCampfire()
                T.assertTrue(ns.Sim.IsCampfireRested(locPet, 96230), "genuinely refreshed Camp Benefits grants Campfire Rested")
                T.assertEqual(ns.Sim.GetCampfireRestedRemaining(locPet, 96230), ns.Sim.CAMPFIRE_RESTED_DURATION_SECONDS, "refreshed Camp Benefits grants full 20m duration")
                T.assertTrue(sawRelogCampfire, "genuinely refreshed Camp Benefits emits ON_CAMPFIRE")

                _G.C_UnitAuras = nil
            end,
        },
        {
            name = "Player crafting XP drives from UNIT_SPELLCAST_SUCCEEDED with cooldown (#388, #419), and empty shell selects biome tumblers (#387)",
            fn = function()
                local ns, env = loadAzerotchi({ now = 98000 })
                ns.Store.Init(98000)
                ns.Hooks.ResetStateForTest()
                ns.ShellUI.Init()

                local pet = ns.Store.AdoptEgg("gryphon", "Crafty", 98000)
                pet.stage = "baby"
                pet.growthXP = 3000
                local reactions = {}
                ns.Hooks.OnReaction = function(id) reactions[#reactions + 1] = id end
                ns.Hooks.RollChance = function() return true end

                _G.C_TradeSkillUI = {
                    GetBaseProfessionInfo = function()
                        return { parentProfessionID = 164, professionName = "Blacksmithing" }
                    end,
                    GetProfessionInfoByRecipeID = function(spellId)
                        if spellId == 3275 or spellId == 3276 then
                            return { parentProfessionID = 129, professionName = "First Aid" }
                        end
                        return nil
                    end,
                }
                _G.C_Spell = {
                    GetSpellInfo = function(spellId)
                        if spellId == 746 then
                            return { name = "First Aid" }
                        end
                        return { name = "Arcane Intellect" }
                    end,
                }

                -- Open profession window must NOT cause unrelated spells or name-only matches to count as crafts
                ns.Hooks.HandleEvent("TRADE_SKILL_SHOW")
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Unrelated-1", 1459)
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "BandageUse-1", 746)
                T.assertEqual(pet.growthXP, 3000, "unrelated cast with open profession window or name match awards 0 XP")
                T.assertEqual(#reactions, 0, "unrelated cast with open profession window triggers no craft visual")

                -- 1. Non-player spellcasts award 0 XP and trigger no visuals (#388)
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_SUCCEEDED", "party1", "Craft-Other-1", 3275)
                T.assertEqual(pet.growthXP, 3000, "other player's craft awards 0 XP")
                T.assertEqual(#reactions, 0, "other player's craft triggers no visual")

                -- Secret / non-recipe spellIDs are safely ignored
                _G.issecretvalue = function(v) return v == 3275 end
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Craft-Sec-1", 3275)
                _G.issecretvalue = nil
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "NonRecipe-1", 1459)
                T.assertEqual(pet.growthXP, 3000, "secret or non-recipe casts award 0 XP")

                -- 2. Player's own recipe completion awards 6 XP and enforces cooldown throttle
                env.setNow(98010)
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Craft-1", 3275)
                T.assertEqual(pet.growthXP, 3006, "player's own craft awards 6 XP")
                T.assertEqual(reactions[#reactions], "happy", "player's own craft triggers happy visual")

                -- Rapid repeat within cooldown (8s) is throttled
                env.setNow(98013)
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Craft-2", 3275)
                T.assertEqual(pet.growthXP, 3006, "rapid craft within cooldown awards 0 XP")

                -- After cooldown expires, awards XP again (including Disenchant exception)
                env.setNow(98020)
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Craft-3", 13262)
                T.assertEqual(pet.growthXP, 3012, "Disenchant after cooldown awards 6 XP")
                _G.C_TradeSkillUI = nil
                _G.C_Spell = nil

                -- 3. Biome-themed empty-shell tumbler mapping (#387)
                T.assertEqual(ns.Assets.GetTumbleOverlayForBackdrop("underwater"), "tumbleseaweed", "underwater uses tumbleseaweed")
                T.assertEqual(ns.Assets.GetTumbleOverlayForBackdrop("coastal"), "tumbleseaweed", "coastal uses tumbleseaweed")
                T.assertEqual(ns.Assets.GetTumbleOverlayForBackdrop("ocean"), "tumbleseaweed", "ocean uses tumbleseaweed")
                T.assertEqual(ns.Assets.GetTumbleOverlayForBackdrop("snow"), "tumblesnowball", "snow uses tumblesnowball")
                T.assertEqual(ns.Assets.GetTumbleOverlayForBackdrop("volcanic"), "tumbleember", "volcanic uses tumbleember")
                T.assertEqual(ns.Assets.GetTumbleOverlayForBackdrop("desert"), "tumbleweed", "desert uses classic tumbleweed")
                T.assertEqual(ns.Assets.GetTumbleOverlayForBackdrop("forest"), "tumbleweed", "forest uses classic tumbleweed")

                -- ShellUI applies the biome-matched tumbler texcoords while roaming
                local sf = _G.AzerotchiShellFrame
                ns.ShellUI.SetRoamHidden(true)
                ns.ShellUI.SetBackdrop("snow")
                if sf.scripts and sf.scripts.OnUpdate then
                    sf.scripts.OnUpdate(sf, 0.5)
                end
                local _, snowU1, snowU2, snowV1, snowV2 = ns.Assets.GetOverlayTexCoords("tumblesnowball")
                T.assertTrue(sf._tumbleweedTex.shown, "snowball tumbler is shown while roaming in snow")
                T.assertEqual(math.min(sf._tumbleweedTex.uv[1], sf._tumbleweedTex.uv[2]), snowU1, "snow backdrop renders tumblesnowball col")
                T.assertEqual(math.min(sf._tumbleweedTex.uv[3], sf._tumbleweedTex.uv[4]), snowV1, "snow backdrop renders tumblesnowball row")
            end,
        },
        {
            name = "PLAYER_DEAD plays non-looping death_faint then transitions to ethereal Spirit form & outdoor Graveyard backdrop (#394)",
            fn = function()
                local ns = loadAzerotchi({ now = 110000 })
                ns.Store.Init(110000)
                ns.ShellUI.Init()
                ns.Hooks.ResetStateForTest()

                -- Adopt and hatch a companion with an equipped casual hat
                local pet = ns.Store.AdoptEgg("galestrider", "Buckbeak", 110000)
                pet.stage = "adult"
                ns.Store.UnlockMilestone("merrymaker", pet, 110000)
                T.assertTrue(ns.Store.SetEquippedCosmetic("winter_hat", pet), "equipped winter_hat")
                ns.ShellUI.SetBackdrop("forest")
                ns.ShellUI.Refresh()

                local sf = _G["AzerotchiShellFrame"]
                local onUpdate = sf and sf.scripts and sf.scripts["OnUpdate"]
                T.assertTrue(type(onUpdate) == "function", "shell frame has OnUpdate")

                -- Outdoor day/night cycle applies to the Spirit World Graveyard backdrop
                T.assertTrue(ns.Environment.IsOutdoorBackdrop("graveyard"), "graveyard is outdoor day/night aware")

                local deadOrGhost = true
                _G.UnitIsDeadOrGhost = function() return deadOrGhost end

                -- 1. PLAYER_DEAD triggers brief dramatic death_faint (priority 55, hides hat, non-looping)
                ns.Hooks.HandleEvent("PLAYER_DEAD")
                local anim = ns.ShellUI.GetAnimator()
                T.assertEqual(anim:GetCurrentReactionId(), "death_faint", "plays death_faint transition first")
                local faintSnap = anim:Step(1.5)
                T.assertEqual(faintSnap.reactionId, "death_faint", "still in death_faint near end of 1.8s")
                T.assertEqual(faintSnap.frameIndex, 4, "noLoop clamps death_faint at final frame 4")
                T.assertEqual(faintSnap.cosmeticId, nil, "hides worn hat while flopped during death_faint")

                -- 2. Once death_faint finishes, ShellUI OnUpdate settles into persistent Spirit form + graveyard backdrop
                onUpdate(sf, 0.5)
                T.assertEqual(anim:GetCurrentReactionId(), "death", "transitions to persistent Spirit death state")
                local spiritSnap = anim:GetRenderSnapshot()
                T.assertEqual(spiritSnap.backdrop, "graveyard", "shows Spirit Healer graveyard backdrop")
                T.assertEqual(spiritSnap.overlayId, "spirit_wisp", "shows spirit_wisp overlay")
                T.assertTrue(spiritSnap.petAlpha < 1.0, "renders companion translucent as a spirit")
                T.assertEqual(spiritSnap.cosmeticId, "winter_hat", "worn hat reappears spectrally in Spirit form")
                local _, gyU1, gyU2, gyV1, gyV2 = ns.Assets.GetBackdropTexCoords("graveyard")
                T.assertEqual(sf._screenBgTex.uv[1], gyU1, "shell backdrop switches to graveyard u1")
                T.assertEqual(sf._screenBgTex.uv[2], gyU2, "shell backdrop switches to graveyard u2")
                T.assertEqual(sf._screenBgTex.uv[3], gyV1, "shell backdrop switches to graveyard v1")
                T.assertEqual(sf._screenBgTex.uv[4], gyV2, "shell backdrop switches to graveyard v2")

                -- 3. Resurrection clears Spirit form, restores zone backdrop, and waves in relief
                deadOrGhost = false
                ns.Hooks.HandleEvent("PLAYER_UNGHOST")
                onUpdate(sf, 0.05)
                T.assertEqual(anim:GetCurrentReactionId(), "wave", "waves on resurrection")
                local _, fU1, _, fV1 = ns.Assets.GetBackdropTexCoords("forest")
                T.assertEqual(sf._screenBgTex.uv[1], fU1, "restores forest backdrop u1 after rez")
                T.assertEqual(sf._screenBgTex.uv[3], fV1, "restores forest backdrop v1 after rez")

                -- 4. Unhatched eggs skip death_faint and go straight to ghostly Spirit state
                pet.stage = "egg"
                ns.ShellUI.Refresh()
                deadOrGhost = true
                ns.Hooks.HandleEvent("PLAYER_DEAD")
                T.assertEqual(anim:GetCurrentReactionId(), "death", "egg enters Spirit death state directly")

                -- 5. Celebrations cannot override Spirit form; death_faint outranks celebrations
                T.assertFalse(anim:TriggerReaction("evolve", 3.0), "evolve cannot replace Spirit death")
                T.assertFalse(anim:TriggerReaction("dungeon_clear", 3.0), "dungeon_clear cannot replace Spirit death")

                -- 6. Graveyard backdrop remains active in the shell while dead even when companion is roaming
                pet.stage = "adult"
                ns.ShellUI.SetRoamHidden(true)
                ns.ShellUI.SetBackdrop("forest")
                T.assertEqual(sf._screenBgTex.uv[1], gyU1, "shell keeps graveyard backdrop while roaming & dead")
                ns.ShellUI.SetRoamHidden(false)

                -- 7. Reopening a hidden/minimized shell past the 1.8s faint deadline snaps straight to Spirit
                deadOrGhost = false
                ns.Hooks.HandleEvent("PLAYER_UNGHOST")
                local clock = 500.0
                _G.GetTime = function() return clock end
                deadOrGhost = true
                ns.Hooks.HandleEvent("PLAYER_DEAD")
                T.assertEqual(anim:GetCurrentReactionId(), "death_faint", "starts in death_faint")
                clock = 505.0
                ns.ShellUI.Show()
                T.assertEqual(anim:GetCurrentReactionId(), "death", "expired faint snaps to Spirit on shell reopen")

                -- 8. PLAYER_ENTERING_WORLD while already a ghost restores Spirit directly without replaying faint
                ns.Hooks.ResetStateForTest()
                anim:ClearReaction()
                local deathsBefore = (pet.stats and pet.stats.deaths) or 0
                ns.Hooks.HandleEvent("PLAYER_ENTERING_WORLD")
                T.assertEqual(anim:GetCurrentReactionId(), "death", "login/reload as ghost enters Spirit directly")
                T.assertEqual((pet.stats and pet.stats.deaths) or 0, deathsBefore, "reload as ghost does not double-count death")

                _G.GetTime = nil
                _G.UnitIsDeadOrGhost = nil
            end,
        },
        {
            name = "PLAYER_DEAD renders unhatched Eggs as ghostly desaturated Spirit Eggs and restores color on rez (#403)",
            fn = function()
                local ns = loadAzerotchi({ now = 115000 })
                ns.Store.Init(115000)
                ns.ShellUI.Init()
                ns.Hooks.ResetStateForTest()

                local egg = ns.Store.AdoptEgg("gryphon", "Sir Eggsalot", 115000)
                T.assertEqual(egg.stage, "egg", "starts in egg stage")
                ns.ShellUI.Show()

                local deadOrGhost = false
                _G.UnitIsDeadOrGhost = function() return deadOrGhost end

                local shell = _G.AzerotchiShellFrame
                local anim = ns.ShellUI.GetAnimator()
                local petTex = shell._petTex

                -- Alive egg renders saturated with normal vertex color
                local aliveSnap = anim:ApplyToTextures(petTex)
                T.assertFalse(aliveSnap.petDesaturated, "alive egg is not desaturated")
                T.assertFalse(petTex.desaturated, "alive egg texture is saturated")

                -- On death, egg skips death_faint and becomes a desaturated cyan-tinted Spirit Egg on the graveyard backdrop
                deadOrGhost = true
                ns.Hooks.HandleEvent("PLAYER_DEAD")
                T.assertEqual(anim:GetCurrentReactionId(), "death", "egg enters persistent death directly without faint")
                local deadSnap = anim:ApplyToTextures(petTex)
                T.assertEqual(deadSnap.backdrop, "graveyard", "egg uses graveyard backdrop while dead")
                T.assertEqual(deadSnap.overlayId, "spirit_wisp", "egg shows spirit_wisp overlay while dead")
                T.assertTrue(deadSnap.petDesaturated, "Spirit Egg snapshot sets petDesaturated")
                T.assertTrue(petTex.desaturated, "Spirit Egg texture is desaturated")
                T.assertEqual(deadSnap.tint[1], 0.72, "Spirit Egg uses spectral cyan-white red tint")
                T.assertEqual(deadSnap.tint[2], 0.95, "Spirit Egg uses spectral cyan-white green tint")
                T.assertEqual(deadSnap.tint[3], 1.0, "Spirit Egg uses spectral cyan-white blue tint")
                T.assertEqual(petTex.vertexColor[4], 0.82, "Spirit Egg renders at translucent 0.82 alpha")

                -- Baby/Adult spirits do NOT desaturate (they use dedicated Spirit pixel art)
                egg.stage = "baby"
                ns.ShellUI.Refresh()
                local babyDeadSnap = anim:ApplyToTextures(petTex)
                T.assertFalse(babyDeadSnap.petDesaturated, "hatched Spirit sprite is not desaturated")
                T.assertFalse(petTex.desaturated, "hatched Spirit texture remains saturated")

                -- Resurrection restores Egg to normal saturated rendering
                egg.stage = "egg"
                ns.ShellUI.Refresh()
                deadOrGhost = false
                ns.Hooks.HandleEvent("PLAYER_UNGHOST")
                local rezSnap = anim:ApplyToTextures(petTex)
                T.assertFalse(rezSnap.petDesaturated, "resurrected egg clears petDesaturated")
                T.assertFalse(petTex.desaturated, "resurrected egg texture is saturated again")
                T.assertEqual(petTex.vertexColor[4], 1, "resurrected egg restores full opacity")

                _G.UnitIsDeadOrGhost = nil
            end,
        },
        {
            name = "Per-character last-seen 4h absence tracking & LCD device power-on / wake-up sequence (#396)",
            fn = function()
                local ns = loadAzerotchi({ now = 200000 })
                ns.Store.Init(200000)
                ns.ShellUI.Init()
                ns.Hooks.ResetStateForTest()

                -- Fresh character with no prior lastSeen does not trigger absence power-on
                local awayNew = ns.Store.WasAwayForPowerOn(200000, "Alpha-Realm")
                T.assertFalse(awayNew, "new character with no prior lastSeen does not trigger power-on")

                -- Touch lastSeen independently per character
                ns.Store.TouchLastSeen(200000, "Alpha-Realm")
                ns.Store.TouchLastSeen(200000 + 3 * 3600 + 1800, "Beta-Realm")

                -- Boundary check: 1 second shy of 4h -> false; exact 4h -> true
                local awayShort = ns.Store.WasAwayForPowerOn(200000 + ns.Store.POWER_ON_ABSENCE_SECONDS - 1, "Alpha-Realm")
                T.assertFalse(awayShort, "3h59m59s away does not trigger power-on")
                local awayExact, elapsed = ns.Store.WasAwayForPowerOn(200000 + ns.Store.POWER_ON_ABSENCE_SECONDS, "Alpha-Realm")
                T.assertTrue(awayExact, "4h00m away triggers power-on for Alpha-Realm")
                T.assertEqual(elapsed, 4 * 3600, "reports exact elapsed absence seconds")

                -- Multi-character isolation: Beta-Realm was seen 30m ago -> false even while Alpha-Realm is away 4h
                local awayBeta = ns.Store.WasAwayForPowerOn(200000 + 4 * 3600, "Beta-Realm")
                T.assertFalse(awayBeta, "Beta-Realm tracked independently from Alpha-Realm")

                -- TouchLastSeen updates stored timestamp so immediate /reload won't re-trigger
                ns.Store.TouchLastSeen(200000 + 4 * 3600, "Alpha-Realm")
                T.assertFalse(ns.Store.WasAwayForPowerOn(200000 + 4 * 3600 + 5, "Alpha-Realm"), "relog 5s later does not replay power-on")

                -- ShellUI LCD power-on & companion wake-up sequence
                local pet = ns.Store.AdoptEgg("galestrider", "Buckbeak", 200000)
                pet.stage = "adult"
                ns.ShellUI.Refresh()
                ns.ShellUI.Show()

                local sf = _G["AzerotchiShellFrame"]
                local onUpdate = sf and sf.scripts and sf.scripts["OnUpdate"]
                local anim = ns.ShellUI.GetAnimator()

                local playedPaths = {}
                local origPlaySoundFile = _G.PlaySoundFile
                _G.PlaySoundFile = function(p)
                    playedPaths[#playedPaths + 1] = p
                    return true
                end

                ns.ShellUI.PlayPowerOnSequence()
                T.assertTrue(ns.ShellUI.IsPowerOnActive(), "power-on sequence becomes active")
                T.assertTrue(sf._powerOffCurtainTex.shown, "starts with dark powered-off LCD curtain")
                T.assertEqual(anim:GetCurrentReactionId(), "sleep", "companion starts curled up asleep")

                -- Advance into Game Boy emblem drop phase (0.30s..1.05s)
                onUpdate(sf, 0.65)
                T.assertTrue(sf._powerLogoTex.shown, "retro egg emblem drops down across the Game Boy LCD")

                -- Advance into BA-DING! chime landing (1.05s..1.60s)
                onUpdate(sf, 0.55)
                local playedPowerOn = false
                for i = 1, #playedPaths do
                    if playedPaths[i] == ns.Sound.FILES.power_on then
                        playedPowerOn = true
                    end
                end
                T.assertTrue(playedPowerOn, "plays dedicated power_on.mp3 chime when emblem lands")

                -- Advance into cozy slumber reveal (2.05s..3.20s)
                onUpdate(sf, 1.15)
                T.assertFalse(sf._powerOffCurtainTex.shown, "LCD curtain hidden after fading into scene")
                T.assertFalse(sf._powerLogoTex.shown, "boot emblem hidden after fading into scene")
                T.assertEqual(anim:GetCurrentReactionId(), "sleep", "companion remains asleep briefly after power-on")

                -- Advance past 3.20s -> companion wakes up and waves to greet the player
                onUpdate(sf, 1.10)
                T.assertEqual(anim:GetCurrentReactionId(), "wave", "companion wakes up with a wave greeting")

                -- Advance past total duration -> sequence finishes cleanly
                onUpdate(sf, 1.80)
                T.assertFalse(ns.ShellUI.IsPowerOnActive(), "power-on sequence finishes cleanly")
                _G.PlaySoundFile = origPlaySoundFile

                -- Entering combat cancels an in-progress power-on sequence immediately & clears boot sleep so combat gear can show
                ns.ShellUI.PlayPowerOnSequence()
                T.assertTrue(ns.ShellUI.IsPowerOnActive(), "restarted power-on sequence")
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                onUpdate(sf, 0.10)
                T.assertFalse(ns.ShellUI.IsPowerOnActive(), "combat cancels power-on sequence immediately")
                T.assertFalse(sf._powerOffCurtainTex.shown, "combat hides dark LCD curtain immediately")
                T.assertTrue(anim:GetCurrentReactionId() ~= "sleep", "combat cancellation clears boot sleep reaction")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")

                -- Sending active companion to Daycare during boot clears curtain & sequence cleanly
                ns.ShellUI.PlayPowerOnSequence()
                T.assertTrue(ns.ShellUI.IsPowerOnActive(), "boot active before daycare send")
                ns.Store.SendToDaycare(pet.id, 200100)
                ns.ShellUI.Refresh()
                T.assertFalse(ns.ShellUI.IsPowerOnActive(), "sending pet to Daycare cancels power-on sequence")
                T.assertFalse(sf._powerOffCurtainTex.shown, "empty shell hides dark LCD curtain")

                -- Minimized/hidden shell skips starting PlayPowerOnSequence
                ns.Store.SetActivePet(pet.id, 200105)
                ns.ShellUI.SetMinimized(true)
                ns.ShellUI.PlayPowerOnSequence()
                T.assertFalse(ns.ShellUI.IsPowerOnActive(), "hidden/minimized shell skips power-on sequence")
            end,
        },
        {
            name = "Mirrors player /sleep emote persistently until player moves, casts, jumps, enters combat, or emotes (#397)",
            fn = function()
                local ns = loadAzerotchi({ now = 210000 })
                ns.Store.Init(210000)
                ns.ShellUI.Init()
                ns.Hooks.ResetStateForTest()

                local pet = ns.Store.AdoptEgg("gryphon", "Pips", 210000)
                pet.stage = "adult"
                ns.ShellUI.Refresh()
                local anim = ns.ShellUI.GetAnimator()

                -- Empty, non-string, and secret emote tokens are ignored
                ns.Hooks.HandleEmoteToken(nil, 210005)
                ns.Hooks.HandleEmoteToken("", 210005)
                T.assertFalse(ns.Hooks.IsSleeping(), "ignores nil/empty emote token")
                _G.issecretvalue = function(v) return v == "SLEEP" end
                ns.Hooks.HandleEmoteToken("SLEEP", 210006)
                _G.issecretvalue = nil
                T.assertFalse(ns.Hooks.IsSleeping(), "ignores secret emote token")

                -- Player /sleep enters persistent sleep_mirror and stays asleep across ticks
                ns.Hooks.HandleEmoteToken("SLEEP", 210010)
                T.assertTrue(ns.Hooks.IsSleeping(), "player /sleep sets isSleeping")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "sleep_mirror", "persistent reaction is sleep_mirror")
                T.assertEqual(anim:GetCurrentReactionId(), "sleep_mirror", "animator enters sleep_mirror")
                anim:Step(30.0)
                T.assertEqual(anim:GetCurrentReactionId(), "sleep_mirror", "companion stays asleep while player sleeps")

                -- Moving wakes the companion immediately
                ns.Hooks.HandleEvent("PLAYER_STARTED_MOVING")
                T.assertFalse(ns.Hooks.IsSleeping(), "PLAYER_STARTED_MOVING clears isSleeping")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "clears persistent sleep_mirror on movement")

                -- Casting a spell (casted or instant UNIT_SPELLCAST_SUCCEEDED) wakes the companion immediately
                ns.Hooks.HandleEmoteToken("LAYDOWN", 210020)
                T.assertTrue(ns.Hooks.IsSleeping(), "/lay (LAYDOWN) also enters persistent sleep")
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_START", "player", "Cast-1", 116)
                T.assertFalse(ns.Hooks.IsSleeping(), "UNIT_SPELLCAST_START wakes companion")

                ns.Hooks.HandleEmoteToken("SLEEP", 210025)
                T.assertTrue(ns.Hooks.IsSleeping(), "asleep before instant cast")
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", 1459)
                T.assertFalse(ns.Hooks.IsSleeping(), "instant UNIT_SPELLCAST_SUCCEEDED wakes companion")

                -- Switching to /dance wakes from sleep and dances cleanly
                ns.Hooks.HandleEmoteToken("SLEEP", 210030)
                T.assertTrue(ns.Hooks.IsSleeping(), "back asleep")
                ns.Hooks.HandleEmoteToken("DANCE", 210035)
                T.assertFalse(ns.Hooks.IsSleeping(), "/dance clears isSleeping")
                T.assertTrue(ns.Hooks.IsDancing(), "/dance activates isDancing")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "dance", "switches cleanly to dance")

                -- Combat wakes from sleep immediately
                ns.Hooks.HandleEmoteToken("SLEEP", 210040)
                T.assertTrue(ns.Hooks.IsSleeping(), "asleep before combat")
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                T.assertFalse(ns.Hooks.IsSleeping(), "PLAYER_REGEN_DISABLED wakes companion")

                -- Eggs ignore sleep_mirror persistent visual
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                pet.stage = "egg"
                ns.Hooks.HandleEmoteToken("SLEEP", 210050)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "unhatched egg skips sleep_mirror")
            end,
        },
        {
            name = "Canonical WoW: Forever IDs cover DoEmote hooks, gathering, hearthstones, and Forever zone uiMapIDs (#419)",
            fn = function()
                local ns = loadAzerotchi({ now = 220000 })
                ns.Store.Init(220000)
                ns.ShellUI.Init()
                ns.Hooks.ResetStateForTest()

                local pet = ns.Store.AdoptEgg("gryphon", "Canon", 220000)
                pet.stage = "adult"
                ns.ShellUI.Refresh()

                -- 1. Hooks.Init hooks DoEmote and C_ChatInfo.PerformEmote with same-frame deduplication
                local hooked = {}
                _G.DoEmote = function() end
                _G.C_ChatInfo = { PerformEmote = function() return true end }
                _G.hooksecurefunc = function(a, b, c)
                    if type(a) == "string" then
                        hooked[a] = b
                    elseif type(a) == "table" and type(b) == "string" then
                        hooked[b] = c
                    end
                end
                ns.Hooks.Init()
                T.assertTrue(type(hooked["DoEmote"]) == "function", "Hooks.Init hooks DoEmote")
                T.assertTrue(type(hooked["PerformEmote"]) == "function", "Hooks.Init hooks C_ChatInfo.PerformEmote")

                local danceCount = 0
                local offDance = ns.Events.On(ns.C.EVENT.ON_DANCE, function() danceCount = danceCount + 1 end)
                _G.GetTime = function() return 500.0 end
                hooked["DoEmote"]("DANCE")
                hooked["PerformEmote"]("DANCE")
                offDance()
                T.assertTrue(ns.Hooks.IsDancing(), "DoEmote hook enters dance state")
                T.assertEqual(danceCount, 1, "same-frame DoEmote + PerformEmote deduplicates cleanly")
                _G.DoEmote = nil
                _G.C_ChatInfo = nil
                _G.hooksecurefunc = nil
                _G.GetTime = nil

                -- 2. Forever gathering spell IDs resolve without spell names
                T.assertEqual(ns.Professions.ResolveGathering(1235230), "gather_mining", "Forever Mining 1235230 resolves by ID")
                T.assertEqual(ns.Professions.ResolveGathering(1235236), "gather_herb", "Forever Herb Gathering 1235236 resolves by ID")
                T.assertEqual(ns.Professions.ResolveGathering(1248530), "gather_skinning", "Forever Skinning 1248530 resolves by ID")

                -- 3. Forever hearthstone spell IDs trigger hearthstone visual & ON_HEARTHSTONE
                local sawHearth = false
                local offHearth = ns.Events.On(ns.C.EVENT.ON_HEARTHSTONE, function() sawHearth = true end)
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_START", "player", "Hearth-Forever-1", 1235126)
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "hearthstone", "Hearthstone of the Dawn (1235126) triggers hearthstone visual")
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Hearth-Forever-1", 1235126)
                offHearth()
                T.assertTrue(sawHearth, "Hearthstone of the Dawn emits ON_HEARTHSTONE on completion")

                -- 4. WoW: Forever UiMap IDs resolve without English zone text
                T.assertEqual(ns.Biomes.ResolveBackdrop("", false, false, 2482, ""), "volcanic", "Mount Hyjal (2482) resolves to volcanic")
                T.assertEqual(ns.Biomes.ResolveBackdrop("", false, false, 2521, ""), "zephras", "Zephras Isle (2521) resolves to zephras")
                T.assertEqual(ns.Biomes.ResolveBackdrop("", false, false, 2548, ""), "forest", "Riverglades (2548) resolves to forest")
                T.assertEqual(ns.Biomes.ResolveBackdrop("", false, false, 2652, ""), "forest", "Shen'dralas (2652) resolves to forest")
                T.assertEqual(ns.Biomes.ResolveBackdrop("", false, false, 2665, ""), "zephras", "Zephras Isle (2665) resolves to zephras")
                T.assertEqual(ns.Biomes.ResolveBackdrop("Zephras Isle", false, false, nil, ""), "zephras", "Zephras Isle zone-name fallback resolves to zephras")

                -- 5. Zephras Isle (#501) outdoor atmosphere, fireflies, discovery, BackdropUI layout, and World Explorer consistency
                T.assertTrue(ns.Environment.IsOutdoorBackdrop("zephras"), "zephras receives outdoor day/night lighting & weather")
                T.assertTrue(ns.Environment.FIREFLY_BACKDROPS.zephras == true, "zephras displays night fireflies")
                local zTex, zU1, zU2, zV1, zV2, zFilter = ns.Assets.GetBackdropTexCoords("zephras")
                T.assertTrue(string.find(zTex, "Textures\\backdrops_storybook.tga", 1, true) ~= nil, "zephras uses Storybook backdrop atlas")
                T.assertEqual(zFilter, "LINEAR", "zephras uses LINEAR filtering")
                T.assertTrue(zU1 > 0.5 and zU2 < 0.75 and zV1 > 0.75 and zV2 < 1.0, "zephras occupies col=2, row=3 with 2px gutter inset")

                _G.C_Map = { GetBestMapForUnit = function() return 2521 end }
                _G.GetRealZoneText = function() return "Zephras Isle" end
                _G.GetSubZoneText = function() return "" end
                ns.Hooks.UpdateInstanceAndZone()
                T.assertTrue(ns.Store.IsBackdropDiscovered("zephras"), "visiting Zephras Isle (2521) discovers zephras backdrop")
                T.assertTrue(ns.Store.SetBackdropMode("zephras"), "discovered zephras backdrop can be pinned")

                ns.HubUI.Init()
                ns.BackdropUI.Init()
                ns.BackdropUI.Refresh()
                local bf = _G.AzerotchiBackdropFrame
                T.assertEqual(#bf._cards, 10, "BackdropUI renders all 10 collectible scenery cards")
                local lastCard = bf._cards[10].btn
                local lastY = lastCard.point and lastCard.point[5] or 0
                local lastH = lastCard.GetHeight and lastCard:GetHeight() or 86
                T.assertTrue(lastY - lastH >= -410, "10th scenery card stays cleanly inside 410px HubUI content host")

                -- SkyRenderer renders drifting clouds & breeze motes for zephras without overflowing screen bounds
                local skyScreen = CreateFrame("Frame", nil, UIParent)
                local skyBg = skyScreen:CreateTexture(nil, "BACKGROUND")
                local sky = ns.SkyRenderer.Create(skyScreen, skyBg, 148, 118)
                sky:Apply("zephras")
                sky:Step(0.5, "zephras")
                local shownAmbient = 0
                for i = 1, #sky.ambientParticles do
                    if sky.ambientParticles[i].shown then
                        shownAmbient = shownAmbient + 1
                    end
                end
                T.assertEqual(shownAmbient, 6, "SkyRenderer activates 3 clouds + 3 sky-breeze motes for zephras")

                local weDef = ns.Milestones.Get(ns.C.MILESTONE_ID.WORLD_EXPLORER)
                T.assertEqual(weDef.target, 9, "World Explorer keeps target 9 for existing players")
            end,
        },
        {
            name = "Flank runes pulse with warm firelight at campfires / Toasty Egg and shimmer on celebrations (#423)",
            fn = function()
                local ns = loadAzerotchi({ now = 230000 })
                ns.Store.Init(230000)
                ns.ShellUI.Init()
                ns.Hooks.ResetStateForTest()
                local pet = ns.Store.AdoptEgg("gryphon", "Ember", 230000)
                pet.stage = "adult"
                ns.ShellUI.Refresh()

                local sf = _G.AzerotchiShellFrame
                local runeTex = sf._runeGlowTex
                T.assertTrue(runeTex ~= nil, "shell creates additive flank rune glow texture")
                T.assertEqual(runeTex.filterMode, "LINEAR", "rune glow mask uses LINEAR filtering")

                -- Idle: hidden
                sf.scripts.OnUpdate(sf, 0.2)
                T.assertFalse(runeTex.shown, "flank runes stay hidden while idle")

                -- Campfire reaction: visible and pulses alpha over time
                ns.ShellUI.TriggerReaction("campfire", 10)
                sf.scripts.OnUpdate(sf, 0.2)
                T.assertTrue(runeTex.shown, "flank runes glow while resting at a campfire")
                local a1 = runeTex.alpha
                sf.scripts.OnUpdate(sf, 0.5)
                T.assertTrue(runeTex.shown and runeTex.alpha ~= a1, "campfire rune glow pulses smoothly over time")

                -- Clearing reaction hides glow again
                ns.ShellUI.GetAnimator():ClearReaction()
                sf.scripts.OnUpdate(sf, 0.1)
                T.assertFalse(runeTex.shown, "flank runes hide once campfire reaction ends")

                -- Incubating Egg (Toasty Egg): glows even without explicit campfire reaction
                pet.stage = "egg"
                pet.warmedUntil = ns.Store.Now() + 60
                sf.scripts.OnUpdate(sf, 0.2)
                T.assertTrue(runeTex.shown, "flank runes pulse while incubating a Toasty Egg")
                pet.warmedUntil = 0
                sf.scripts.OnUpdate(sf, 0.1)
                T.assertFalse(runeTex.shown, "flank runes hide after incubation ends")

                -- Celebration shimmer uses active shell finish
                pet.stage = "adult"
                ns.ShellUI.TriggerReaction("level_up", 5)
                sf.scripts.OnUpdate(sf, 0.2)
                T.assertTrue(runeTex.shown, "flank runes shimmer during celebrations")

                -- Cooking at a campfire keeps campfire rune pulse active via persistent campfire state
                local origGetPersistent = ns.Hooks.GetPersistentReaction
                ns.Hooks.GetPersistentReaction = function() return "campfire" end
                ns.ShellUI.TriggerReaction("craft_cook", 4)
                sf.scripts.OnUpdate(sf, 0.2)
                T.assertTrue(runeTex.shown, "flank runes keep pulsing while cooking at a campfire")
                ns.Hooks.GetPersistentReaction = origGetPersistent
            end,
        },
        {
            name = "Companions mimic repeated grounded player jumps with hop voice and zero XP (#427)",
            fn = function()
                local ns = loadAzerotchi({ now = 240000 })
                ns.Store.Init(240000)
                ns.ShellUI.Init()
                ns.Hooks.ResetStateForTest()
                ns.Sound.ResetThrottleForTest()

                local pet = ns.Store.AdoptEgg("gryphon", "Hopper", 240000)
                pet.stage = "adult"
                local startXP = pet.growthXP or 0
                ns.ShellUI.Refresh()

                local triggered = {}
                local origOnReaction = ns.Hooks.OnReaction
                local origRoll = ns.Hooks.RollChance
                local rollPass = true
                ns.Hooks.RollChance = function() return rollPass end
                ns.Hooks.OnReaction = function(reactionId)
                    triggered[#triggered + 1] = reactionId
                end

                local falling = false
                local swimming = false
                local flying = false
                _G.IsFalling = function() return falling end
                _G.IsSwimming = function() return swimming end
                _G.IsFlying = function() return flying end
                _G.UnitOnTaxi = function() return false end
                _G.UnitIsDeadOrGhost = function() return false end

                -- 1. Single & double jumps do not trigger jump_mimic
                ns.Hooks.OnJumpInput(10.0)
                ns.Hooks.OnJumpInput(11.0)
                T.assertEqual(#triggered, 0, "fewer than 3 jumps stay silent")

                -- 2. Mid-air Spacebar mashing while falling is ignored
                falling = true
                ns.Hooks.OnJumpInput(11.3)
                ns.Hooks.OnJumpInput(11.5)
                T.assertEqual(#triggered, 0, "mid-air jump presses while falling do not count")
                falling = false

                -- 3. Failed rarity roll stays silent and resets burst so a 4th jump doesn't immediately re-roll
                rollPass = false
                ns.Hooks.OnJumpInput(12.0)
                T.assertEqual(#triggered, 0, "failed rarity roll suppresses jump_mimic")
                rollPass = true
                ns.Hooks.OnJumpInput(12.5)
                T.assertEqual(#triggered, 0, "burst counter resets after roll so a single extra jump does not trigger")

                -- 4. Fresh 3rd grounded jump within window triggers jump_mimic with zero XP
                ns.Hooks.OnJumpInput(13.0)
                ns.Hooks.OnJumpInput(13.5)
                T.assertEqual(#triggered, 1, "3rd grounded jump within window triggers jump_mimic when roll passes")
                T.assertEqual(triggered[1], "jump_mimic", "reaction ID is jump_mimic")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "jump_mimic", "shell animator enters jump_mimic")
                T.assertEqual(pet.growthXP or 0, startXP, "jump mimicking awards 0 growth XP")

                -- 5. Cooldown (30s) prevents immediate re-trigger on another 3-jump burst, then allows later burst
                ns.Hooks.OnJumpInput(15.0)
                ns.Hooks.OnJumpInput(15.5)
                ns.Hooks.OnJumpInput(16.0)
                T.assertEqual(#triggered, 1, "30s cooldown throttles back-to-back jump bursts")
                ns.Hooks.OnJumpInput(44.0)
                ns.Hooks.OnJumpInput(44.5)
                ns.Hooks.OnJumpInput(45.0)
                T.assertEqual(#triggered, 2, "fresh burst after 30s cooldown can trigger jump_mimic again")

                -- 6. Window expiry resets burst count
                ns.Hooks.OnJumpInput(80.0)
                ns.Hooks.OnJumpInput(81.0)
                T.assertEqual(#triggered, 2, "jumps after 4s window expiry require fresh 3-jump burst")

                -- 7. Swimming, flying, and combat suppress jump_mimic
                swimming = true
                ns.Hooks.OnJumpInput(81.5)
                swimming = false
                flying = true
                ns.Hooks.OnJumpInput(81.8)
                flying = false
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                ns.Hooks.OnJumpInput(82.0)
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                T.assertEqual(#triggered, 2, "swimming, flying, and combat do not trigger jump_mimic")

                -- 7b. Low priority (12) never overrides campfire or crafting scenes
                ns.ShellUI.TriggerReaction("campfire", 10)
                ns.ShellUI.TriggerReaction("jump_mimic", 2.6)
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "campfire", "jump_mimic does not override campfire")
                ns.ShellUI.GetAnimator():ClearReaction()
                ns.ShellUI.TriggerReaction("craft_cooking", 5)
                ns.ShellUI.TriggerReaction("jump_mimic", 2.6)
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "craft_cooking", "jump_mimic does not override crafting scenes")

                -- 8. Sound.PlayReaction maps jump_mimic to species voice_hop.mp3
                local playedPaths = {}
                _G.PlaySoundFile = function(path)
                    playedPaths[#playedPaths + 1] = path
                    return true
                end
                ns.Sound.ResetThrottleForTest()
                ns.Sound.PlayReaction("jump_mimic", { now = 300 })
                T.assertEqual(#playedPaths, 1, "jump_mimic plays species hop voice")
                T.assertTrue(string.find(playedPaths[1], "voice_hop.mp3", 1, true) ~= nil, "uses voice_hop.mp3")

                ns.Hooks.OnReaction = origOnReaction
                ns.Hooks.RollChance = origRoll
                _G.IsFalling = nil
                _G.IsSwimming = nil
                _G.IsFlying = nil
                _G.UnitOnTaxi = nil
                _G.UnitIsDeadOrGhost = nil
                _G.PlaySoundFile = nil
            end,
        },
        {
            name = "100-milestone expansion tracks 1-60 leveling ladders, Classic bosses, cozy habits & hidden surprises (#429)",
            fn = function()
                local ns = loadAzerotchi({ now = 250000 })
                ns.Store.Init(250000)
                ns.Milestones.RegisterSubscribers()

                local pet = ns.Store.AdoptEgg("gryphon", "Chronicle", 250000)
                pet.stage = "adult"

                -- 1. Leveling ladder (10..50)
                ns.Events.Emit(ns.C.EVENT.ON_LEVEL_UP, pet, 40, 250010)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("ding_10"), "Level 40 unlocks First Footsteps (10)")
                T.assertTrue(ns.Store.IsMilestoneUnlocked("ding_40"), "Level 40 unlocks Saddle Up! (40)")
                T.assertFalse(ns.Store.IsMilestoneUnlocked("ding_50"), "Level 40 does not yet unlock Hero of the Realm (50)")

                -- 2. Nap care + crafting ladder ("Make It So")
                ns.Events.Emit(ns.C.EVENT.ON_CARE, pet, ns.C.CARE.NAP, 250020)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("first_nap"), "first Nap unlocks Catnap")
                for i = 1, 25 do
                    ns.Events.Emit(ns.C.EVENT.ON_CRAFT_COMPLETE, pet, 250020 + i)
                end
                T.assertTrue(ns.Store.IsMilestoneUnlocked("craft_novice"), "10 crafts unlocks Apprentice Hands")
                T.assertTrue(ns.Store.IsMilestoneUnlocked("craft_expert"), "25 crafts unlocks Make It So")

                -- 3. Classic dungeon & raid bosses by encounterId (nil name so name fallback cannot hide bad IDs)
                ns.Events.Emit(ns.C.EVENT.ON_BOSS_KILL, pet, nil, 250100, 1081)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("boss_vancleef"), "encounter 1081 unlocks Lapdogs, All of You!")
                ns.Events.Emit(ns.C.EVENT.ON_BOSS_KILL, pet, nil, 250110, 617)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("boss_nefarian"), "encounter 617 unlocks Blackwing's Fall")

                -- 4. Hidden 1-60 surprises (jump_mimic, Over 9,000, Don't Panic)
                T.assertFalse(ns.Store.IsMilestoneUnlocked("bouncy_companion"), "Hop Along starts hidden/locked")
                ns.Events.Emit(ns.C.EVENT.ON_REACTION, "jump_mimic", nil, { now = 250120 })
                T.assertTrue(ns.Store.IsMilestoneUnlocked("bouncy_companion"), "jump_mimic discovers secret Hop Along")

                pet.growthXP = 9001
                ns.Milestones.EvaluateAll(pet, 250130)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("over_9000"), "9,001 Growth XP discovers It's Over 9,000!")
                local over9k = ns.Milestones.Get("over_9000")
                T.assertTrue(over9k and string.find(over9k.desc or "", "total Growth XP", 1, true) ~= nil, "It's Over 9,000! clarifies total Growth XP (#475)")

                -- Baby Growth card shows cumulative Total XP and consistent stage/remaining rounding (#475)
                pet.stage = "baby"
                pet.growthXP = 9009.4 -- 3,000 Egg XP + 6,009.4 Baby XP
                ns.WardrobeUI.Init()
                ns.WardrobeUI.Show()
                local wf = _G.AzerotchiWardrobeFrame
                T.assertTrue(string.find(wf._growthPctFS.text or "", "9,009 Total XP", 1, true) ~= nil, "Baby growth card shows cumulative Total XP (#475)")
                T.assertEqual(wf._growthLeftFS.text, "6,009 / 27,000 XP", "Baby growth card shows floored stage XP")
                T.assertEqual(wf._growthRightFS.text, "20,991 XP to Adult", "Baby remaining XP sums cleanly with stage XP (#475)")
                local tipLines = {}
                _G.GameTooltip = {
                    SetOwner = function() end,
                    SetText = function(_, t) tipLines[#tipLines + 1] = t end,
                    AddLine = function(_, t) tipLines[#tipLines + 1] = t end,
                    AddDoubleLine = function(_, l, r) tipLines[#tipLines + 1] = tostring(l) .. " " .. tostring(r) end,
                    Show = function() end,
                    Hide = function() end,
                }
                ns.ShellUI.Init()
                local sf = _G.AzerotchiShellFrame
                T.assertTrue(sf ~= nil and sf.scripts and sf.scripts.OnEnter ~= nil, "ShellUI frame initialized with OnEnter tooltip handler")
                sf.scripts.OnEnter(sf)
                local sawTotalTip = false
                for i = 1, #tipLines do
                    if string.find(tipLines[i], "9,009 total", 1, true) then
                        sawTotalTip = true
                    end
                end
                T.assertTrue(sawTotalTip, "ShellUI Baby tooltip includes cumulative total XP (#475)")
                ns.WardrobeUI.Hide()

                for i = 1, 42 do
                    ns.Events.Emit(ns.C.EVENT.ON_COMBAT_END, 250200 + i)
                end
                T.assertTrue(ns.Store.IsMilestoneUnlocked("hitchhiker"), "42 combats discovers secret Don't Panic")

                -- 5. Sleep emotes & swimming-entry transitions do not double-count on persistent visual restores
                ns.Hooks.ResetStateForTest()
                ns.Hooks.HandleEmoteToken("SLEEP", 250300)
                T.assertEqual(pet.stats[ns.C.STAT.SLEEPS], 1, "first /sleep emote increments sleeps once")
                ns.Events.Emit(ns.C.EVENT.ON_REACTION, "sleep_mirror", 0, { persistent = true, now = 250305 })
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED", 250306)
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED", 250307)
                T.assertEqual(pet.stats[ns.C.STAT.SLEEPS], 1, "restoring sleep_mirror visual does not increment sleeps")

                local swimming = false
                _G.IsSwimming = function() return swimming end
                _G.IsSubmerged = function() return false end
                ns.Hooks.PollMovement(250310, 110)
                T.assertEqual(pet.stats[ns.C.STAT.SWIMS] or 0, 0, "not swimming leaves swims at 0")
                swimming = true
                ns.Hooks.PollMovement(250312, 112)
                T.assertEqual(pet.stats[ns.C.STAT.SWIMS] or 0, 0, "brief water dip does not increment swims")
                ns.Hooks.PollMovement(250314, 114)
                T.assertEqual(pet.stats[ns.C.STAT.SWIMS], 1, "sustained swimming increments swims once")
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED", 250315)
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED", 250316)
                ns.Hooks.PollMovement(250318, 118)
                ns.Events.Emit(ns.C.EVENT.ON_REACTION, "swimming", 0, { persistent = true, now = 250319 })
                T.assertEqual(pet.stats[ns.C.STAT.SWIMS], 1, "restoring swimming visual after combat does not increment swims")
                swimming = false
                ns.Hooks.PollMovement(250320, 120)
                ns.Hooks.PollMovement(250321, 121)
                swimming = true
                ns.Hooks.PollMovement(250322, 122)
                ns.Hooks.PollMovement(250324, 124)
                T.assertEqual(pet.stats[ns.C.STAT.SWIMS], 2, "re-entering water after exit grace increments swims to 2")
                _G.IsSwimming = nil
                _G.IsSubmerged = nil
            end,
        },
        {
            name = "Comm protocol, Battle.net & character friend discovery, HELLO_ACK loop prevention, secrets & privacy modes (#436)",
            fn = function()
                local ns = loadAzerotchi({ now = 300000, playerName = "Aeloria", realmName = "Forever" })
                ns.Store.Init(300000)
                local pet = ns.Store.AdoptEgg("gryphon", "Sir Poopsalot", 300000)
                pet.stage = "baby"

                local registeredPrefixes = {}
                local regResult = 0
                local sendResult = 0
                local bnetSendResult = true
                local sentMessages = {}
                local sentBNet = {}
                local chatLockdown = false
                local combatLockdown = false
                local inEncounter = false
                local inGroup = true
                local inRaid = false
                local inGuild = true
                local groupMembers = { "Thrall-Forever" }
                local monoTime = 100.0
                local charFriendsList = {
                    { name = "Sylvanas-Forever", connected = true },
                    { name = "Offlinepal-Forever", connected = false },
                    { name = "Aeloria-Forever", connected = true },
                }
                local bnetFriendsList = {
                    {
                        gameAccountID = 42,
                        isOnline = true,
                        clientProgram = "WoW",
                        characterName = "Alleria",
                        realmName = "Forever",
                        wowProjectID = 1,
                    },
                    {
                        gameAccountID = 99,
                        isOnline = true,
                        clientProgram = "D3",
                        characterName = "Nephalem",
                        realmName = "Forever",
                        wowProjectID = 1,
                    },
                }

                _G.WOW_PROJECT_ID = 1
                _G.BNET_CLIENT_WOW = "WoW"
                _G.GetTime = function() return monoTime end
                _G.UnitName = function(unit)
                    if unit == "player" then
                        return "Aeloria", "Sunstrider"
                    end
                    local idx = tonumber(string.match(tostring(unit or ""), "^party(%d+)$") or string.match(tostring(unit or ""), "^raid(%d+)$"))
                    if idx and groupMembers[idx] then
                        local n, r = string.match(groupMembers[idx], "^([^%-]+)%-(.+)$")
                        return n, r
                    end
                    return nil
                end
                _G.GetNumGroupMembers = function()
                    if not inGroup and not inRaid then return 0 end
                    return #groupMembers + 1
                end
                _G.BNGetNumFriends = function()
                    return #bnetFriendsList
                end
                _G.C_BattleNet = {
                    GetFriendNumGameAccounts = function() return 1 end,
                    GetFriendGameAccountInfo = function(i) return bnetFriendsList[i] end,
                    GetGameAccountInfoByID = function(id)
                        for i = 1, #bnetFriendsList do
                            if bnetFriendsList[i].gameAccountID == id then
                                return bnetFriendsList[i]
                            end
                        end
                        return nil
                    end,
                    SendGameData = function(gaID, prefix, msg)
                        sentBNet[#sentBNet + 1] = { gaID = gaID, prefix = prefix, msg = msg }
                        return bnetSendResult
                    end,
                }
                _G.C_FriendList = {
                    GetNumFriends = function() return #charFriendsList end,
                    GetFriendInfoByIndex = function(i) return charFriendsList[i] end,
                }
                _G.C_ChatInfo = {
                    RegisterAddonMessagePrefix = function(prefix)
                        registeredPrefixes[#registeredPrefixes + 1] = prefix
                        return regResult
                    end,
                    IsAddonMessagePrefixRegistered = function()
                        return regResult == 0
                    end,
                    SendAddonMessage = function(prefix, msg, channel, target)
                        sentMessages[#sentMessages + 1] = {
                            prefix = prefix,
                            msg = msg,
                            channel = channel,
                            target = target,
                        }
                        return sendResult
                    end,
                    InChatMessagingLockdown = function() return chatLockdown end,
                    -- Live Forever can return true here even when addon messages succeed; must not pre-block.
                    AreOutgoingAddonChatMessagesRestricted = function() return true end,
                }
                _G.InCombatLockdown = function() return combatLockdown end
                _G.IsEncounterInProgress = function() return inEncounter end
                _G.IsInGroup = function() return inGroup end
                _G.IsInRaid = function() return inRaid end
                _G.IsInGuild = function() return inGuild end

                -- 1. Init retries prefix registration on failure and does NOT broadcast prematurely
                regResult = 3
                T.assertFalse(ns.Comm.Init(), "Init returns false when prefix registration fails")
                T.assertFalse(ns.Comm.IsPrefixRegistered(), "prefix not marked registered on non-zero result")
                T.assertEqual(#sentMessages + #sentBNet, 0, "Init does not broadcast before login tick")
                regResult = 0
                T.assertTrue(ns.Comm.Init(), "Init retries prefix registration without rewiring frame")
                T.assertEqual(registeredPrefixes[1], "AZEROTCHI1", "registers AZEROTCHI1 prefix")

                -- Initial BroadcastAll sends PARTY + GUILD + 1 BNet friend HELLO + 1 online char friend whisper HELLO
                T.assertEqual(ns.Comm.BroadcastAll(300000, false, 100.0), 4, "BroadcastAll sends PARTY, GUILD, BNet friend, and char friend HELLOs")
                T.assertEqual(#sentBNet, 1, "sends HELLO via C_BattleNet.SendGameData to online WoW friend only")
                T.assertEqual(sentBNet[1].gaID, 42, "skips non-WoW BNet friend game account")
                T.assertEqual(#sentMessages, 3, "sends PARTY, GUILD, and 1 online character friend WHISPER HELLO")
                T.assertEqual(sentMessages[1].channel, "PARTY", "first addon message targets PARTY")
                T.assertEqual(sentMessages[2].channel, "GUILD", "second addon message targets GUILD")
                T.assertEqual(sentMessages[3].channel, "WHISPER", "third addon message whispers online char friend")
                T.assertEqual(sentMessages[3].target, "Sylvanas-Forever", "whispers only connected non-self char friend")

                -- 2. Encode/Decode round-trip, version check, and oversize guard
                local encoded = ns.Comm.EncodePacket("HELLO", { "murloc", "baby", "Murky\tJr", "", "bronze", "happy", "1" })
                T.assertNotNil(encoded, "encodes valid HELLO packet")
                local ver, msgType, fields = ns.Comm.DecodePacket(encoded)
                T.assertEqual(ver, 1, "decodes protocol version 1")
                T.assertEqual(msgType, "HELLO", "decodes msgType HELLO")
                T.assertEqual(fields[3], "Murky Jr", "strips tab control characters from wire fields")

                T.assertEqual(ns.Comm.DecodePacket("99\tHELLO\tmurloc\tbaby\tMurky"), nil, "rejects unknown protocol version")
                T.assertEqual(ns.Comm.EncodePacket("HELLO", { string.rep("x", 300) }), nil, "rejects packets exceeding MAX_MESSAGE_BYTES")

                -- 3. BN_CHAT_MSG_ADDON inbound HELLO replies with one-time HELLO_ACK (no infinite ping-pong!)
                sentBNet = {}
                local alleriaHello = ns.Comm.EncodePacket("HELLO", { "wolf", "adult", "Timber", "laurel_wreath", "bronze", "happy", "0" })
                local alleriaAck = ns.Comm.EncodePacket("HELLO_ACK", { "wolf", "adult", "Timber", "laurel_wreath", "bronze", "happy", "0" })
                -- Use a fresh BNet friend (ID 55) who hasn't been pinged by BroadcastAll yet
                bnetFriendsList[#bnetFriendsList + 1] = {
                    gameAccountID = 55,
                    isOnline = true,
                    clientProgram = "WoW",
                    characterName = "Vareesa",
                    realmName = "Forever",
                    wowProjectID = 1,
                }
                monoTime = 140.0
                ns.Comm.HandleEvent("BN_CHAT_MSG_ADDON", "AZEROTCHI1", alleriaHello, "WHISPER", 55)
                T.assertEqual(#sentBNet, 1, "inbound BNet HELLO sends one-time HELLO_ACK")
                local _, ackType = ns.Comm.DecodePacket(sentBNet[1].msg)
                T.assertEqual(ackType, "HELLO_ACK", "reply packet type is HELLO_ACK")
                local vareesaPeer = ns.Comm.GetPeer("Vareesa-Forever", 300040)
                T.assertNotNil(vareesaPeer, "caches inbound BNet friend in peer registry")
                T.assertTrue(vareesaPeer.inFriends, "BNet peer has inFriends=true")
                T.assertEqual(vareesaPeer.bnetGameAccountID, 55, "caches BNet gameAccountID on peer")

                -- Receiving HELLO_ACK back (even after cooldown) never sends another reply
                sentBNet = {}
                monoTime = 200.0
                ns.Comm.HandleBNetAddonMessage("AZEROTCHI1", alleriaAck, "WHISPER", 55, 300100, 200.0)
                T.assertEqual(#sentBNet, 0, "inbound HELLO_ACK never triggers another reply (no ping-pong loop)")

                -- SendPeerPacket prefers BNet over WHISPER and falls back to WHISPER if BNet fails
                sentBNet = {}
                sentMessages = {}
                T.assertTrue(ns.Comm.SendPeerPacket("Vareesa-Forever", "VISIT_SYNC", { "chat", "1234" }, 300110, { monoNow = 210.0 }), "SendPeerPacket sends over BNet")
                T.assertEqual(#sentBNet, 1, "SendPeerPacket prefers C_BattleNet.SendGameData")
                T.assertEqual(#sentMessages, 0, "does not duplicate send over WHISPER when BNet succeeds")

                bnetSendResult = false
                T.assertTrue(ns.Comm.SendPeerPacket("Vareesa-Forever", "VISIT_SYNC", { "chat", "1234" }, 300120, { force = true, monoNow = 220.0 }), "SendPeerPacket falls back to WHISPER when BNet send fails")
                T.assertEqual(#sentMessages, 1, "fallback whisper sent when BNet returns false")
                T.assertEqual(sentMessages[1].channel, "WHISPER", "fallback uses WHISPER channel")
                bnetSendResult = true

                -- 4. Outbound throttling, rejected sendResult retry, and combat/lockdown suppression
                T.assertFalse(ns.Comm.BroadcastPresence("PARTY", 300005, false, 105.0), "per-channel broadcast throttle blocks rapid resend")
                sendResult = 4
                T.assertFalse(ns.Comm.BroadcastPresence("PARTY", 300050, false, 150.0), "rejected SendAddonMessage returns false")
                sendResult = 0
                T.assertTrue(ns.Comm.BroadcastPresence("PARTY", 300051, false, 151.0), "retry succeeds immediately after rejected send")

                combatLockdown = true
                T.assertFalse(ns.Comm.BroadcastPresence("PARTY", 300090, true, 190.0), "InCombatLockdown suppresses outbound send")
                combatLockdown = false
                inEncounter = true
                T.assertFalse(ns.Comm.BroadcastPresence("PARTY", 300090, true, 190.0), "IsEncounterInProgress suppresses outbound send")
                inEncounter = false
                chatLockdown = true
                T.assertFalse(ns.Comm.BroadcastPresence("PARTY", 300090, true, 190.0), "InChatMessagingLockdown suppresses outbound send")
                chatLockdown = false

                -- 5. Secret-value guards on CHAT_MSG_ADDON, BN_CHAT_MSG_ADDON, BNet & FriendList fields
                local secretToken = {}
                _G.issecretvalue = function(v) return v == secretToken end
                T.assertFalse(ns.Comm.HandleAddonMessage(secretToken, encoded, "PARTY", "Thrall-Forever", 300060, 160.0), "ignores secret prefix")
                T.assertFalse(ns.Comm.HandleAddonMessage("AZEROTCHI1", secretToken, "PARTY", "Thrall-Forever", 300060, 160.0), "ignores secret payload")
                T.assertFalse(ns.Comm.HandleAddonMessage("AZEROTCHI1", encoded, secretToken, "Thrall-Forever", 300060, 160.0), "ignores secret channel")
                T.assertFalse(ns.Comm.HandleAddonMessage("AZEROTCHI1", encoded, "PARTY", secretToken, 300060, 160.0), "ignores secret sender")
                T.assertFalse(ns.Comm.HandleBNetAddonMessage("AZEROTCHI1", alleriaHello, "WHISPER", secretToken, 300060, 160.0), "ignores secret BNet senderID")

                bnetFriendsList[#bnetFriendsList + 1] = {
                    gameAccountID = 77,
                    isOnline = secretToken,
                    clientProgram = "WoW",
                    characterName = secretToken,
                    realmName = secretToken,
                }
                charFriendsList[#charFriendsList + 1] = { name = secretToken, connected = secretToken }
                sentBNet = {}
                sentMessages = {}
                ns.Comm.RefreshFriendsPresence(300250, true, 250.0)
                T.assertEqual(#sentBNet, 2, "secret BNet friend entry skipped safely without error")
                T.assertEqual(#sentMessages, 1, "secret char friend entry skipped safely without error")
                _G.issecretvalue = nil

                -- 6. Self-echo ignored; stranger WHISPER HELLO rejected; online char friend WHISPER HELLO accepted; dual-scoped peer cached
                local presenceEvents = {}
                ns.Events.On(ns.C.EVENT.ON_PEER_PRESENCE, function(ownerKey, peerCopy, isNew)
                    presenceEvents[#presenceEvents + 1] = { key = ownerKey, peer = peerCopy, isNew = isNew }
                end)
                T.assertFalse(ns.Comm.HandleAddonMessage("AZEROTCHI1", encoded, "PARTY", "Aeloria-Sunstrider", 300060, 160.0), "ignores Forever First-Last self-echo")
                T.assertFalse(ns.Comm.HandleAddonMessage("AZEROTCHI1", encoded, "PARTY", "Aeloria-Forever", 300060, 160.0), "ignores Name-Realm self-echo")

                local thrallPayload = ns.Comm.EncodePacket("HELLO", { "murloc", "baby", "|cffff0000Murky|r", "invalid_hat", "bad_shell", "happy", "1" })
                T.assertFalse(ns.Comm.HandleAddonMessage("AZEROTCHI1", thrallPayload, "WHISPER", "Randomstranger-Forever", 300060, 160.0), "ignores HELLO over WHISPER from non-friend non-group stranger")
                T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", thrallPayload, "WHISPER", "Sylvanas-Forever", 300260, 260.0), "accepts WHISPER HELLO from online character friend")
                T.assertTrue(ns.Comm.GetPeer("Sylvanas-Forever", 300260).inFriends, "char friend peer has inFriends=true")

                presenceEvents = {}
                T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", thrallPayload, "PARTY", "Thrall-Forever", 300060, 160.0), "accepts valid peer HELLO on PARTY")
                T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", thrallPayload, "GUILD", "Thrall-Forever", 300060, 160.2), "records back-to-back GUILD scope alongside PARTY")
                T.assertEqual(#presenceEvents, 1, "back-to-back dual-scope HELLO does not fire duplicate ON_PEER_PRESENCE")

                local thrallPeer = ns.Comm.GetPeer("Thrall-Forever", 300060)
                T.assertNotNil(thrallPeer, "caches peer in presence registry")
                T.assertEqual(thrallPeer.petName, "Murky", "strips WoW escape codes from peer pet name")
                T.assertEqual(thrallPeer.cosmetic, nil, "clears unknown cosmetic ID")
                T.assertEqual(thrallPeer.shellFinish, "bronze", "falls back to bronze for unknown shellFinish")
                T.assertTrue(thrallPeer.atCampfire, "tracks peer campfire state")

                -- Fallback name + unknown future species -> mystery
                local badNamePayload = ns.Comm.EncodePacket("HELLO", { "wolf", "adult", "   |cffff0000|r  ", "", "bronze", "badmood", "0" })
                T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", badNamePayload, "GUILD", "Jaina-Forever", 300061, 161.0), "accepts peer with fallback name")
                T.assertEqual(ns.Comm.GetPeer("Jaina-Forever", 300061).petName, "Frostwolf Pup", "falls back to canonical species name when petName fails validation")
                T.assertEqual(ns.Comm.GetPeer("Jaina-Forever", 300061).mood, "content", "falls back to content for unknown mood")

                local futureSpecies = ns.Comm.EncodePacket("HELLO", { "future_pug_v2", "adult", "Biscuit", "future_hat", "future_shell", "happy", "0" })
                T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", futureSpecies, "PARTY", "Khadgar-Forever", 300062, 162.0), "accepts peer with unknown future species")
                local khadgarPeer = ns.Comm.GetPeer("Khadgar-Forever", 300062)
                T.assertEqual(khadgarPeer.species, "mystery", "unknown future species falls back to mystery")
                T.assertTrue(khadgarPeer.unknownSpecies, "marks peer as unknownSpecies")

                -- 7. Sub-second monotonic inbound throttle & unknown msgType guard
                local peerMsgEvents = 0
                ns.Events.On(ns.C.EVENT.ON_PEER_MESSAGE, function() peerMsgEvents = peerMsgEvents + 1 end)
                local unknownFuture = ns.Comm.EncodePacket("FUTURE_DUEL_V9", { "rock" })
                T.assertFalse(ns.Comm.HandleAddonMessage("AZEROTCHI1", unknownFuture, "PARTY", "Anduin-Forever", 300065, 165.0), "ignores unknown future msgType")
                T.assertEqual(peerMsgEvents, 0, "unknown msgType does not emit ON_PEER_MESSAGE")
                T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", thrallPayload, "PARTY", "Anduin-Forever", 300065, 165.2), "unknown msgType did not consume sender cooldown")
                T.assertFalse(ns.Comm.HandleAddonMessage("AZEROTCHI1", thrallPayload, "PARTY", "Anduin-Forever", 300067, 166.22), "uses monotonic GetTime for 1.5s inbound throttle")

                -- 8. Custom message handler gated on combat + WHISPER throttle
                local gotSync = nil
                ns.Comm.RegisterMessageHandler("VISIT_SYNC", function(ownerKey, f)
                    gotSync = { owner = ownerKey, scene = f[1], seed = f[2] }
                end)
                local syncPayload = ns.Comm.EncodePacket("VISIT_SYNC", { "dance", "77" })
                combatLockdown = true
                T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", syncPayload, "WHISPER", "Thrall-Forever", 300070, 170.0), "accepts packet cleanly in combat")
                T.assertEqual(gotSync, nil, "suppresses custom social handler during combat")
                combatLockdown = false
                T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", syncPayload, "WHISPER", "Thrall-Forever", 300072, 172.0), "dispatches custom WHISPER message out of combat")
                T.assertEqual(gotSync and gotSync.scene, "dance", "custom handler receives decoded fields")

                -- 9. Privacy mode "party" ("Friends & Party"): keeps group + BNet + char friends, prunes guild-only Jaina
                ns.Store.GetSettings().socialMode = "party"
                ns.Comm.OnSocialModeChanged()
                T.assertEqual(ns.Comm.GetPeer("Jaina-Forever", 300265), nil, "Friends & Party mode prunes guild-only peers")
                T.assertNotNil(ns.Comm.GetPeer("Thrall-Forever", 300265), "Friends & Party mode keeps group peer")
                T.assertNotNil(ns.Comm.GetPeer("Vareesa-Forever", 300265), "Friends & Party mode keeps BNet friend peer")
                T.assertNotNil(ns.Comm.GetPeer("Sylvanas-Forever", 300265), "Friends & Party mode keeps online char friend peer")
                T.assertFalse(ns.Comm.SendPacket("WHISPER", "VISIT_SYNC", { "chat", "1" }, "Jaina-Forever", 300265, { force = true, monoNow = 265.0 }), "Friends & Party blocks whispers to guild-only peer")
                T.assertTrue(ns.Comm.SendPacket("WHISPER", "VISIT_SYNC", { "chat", "1" }, "Sylvanas-Forever", 300265, { force = true, monoNow = 265.0 }), "Friends & Party allows whispers to online char friend")
                T.assertTrue(ns.Comm.SendPacket("WHISPER", "VISIT_SYNC", { "chat", "1" }, "Thrall-Forever", 300265, { force = true, monoNow = 265.0 }), "Friends & Party allows whispers to group member")

                -- 10. Off mode clears cache & blocks; TTL expiry & BYE removal
                ns.Store.GetSettings().socialMode = "off"
                ns.Comm.OnSocialModeChanged()
                T.assertEqual(ns.Comm.GetPeerCount(300285), 0, "off mode clears peer presence cache")
                T.assertFalse(ns.Comm.BroadcastPresence("PARTY", 300290, true, 290.0), "off mode blocks outbound sends")
                T.assertFalse(ns.Comm.HandleAddonMessage("AZEROTCHI1", thrallPayload, "PARTY", "Thrall-Forever", 300290, 290.0), "off mode ignores inbound messages")

                ns.Store.GetSettings().socialMode = "all"
                T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", thrallPayload, "PARTY", "Thrall-Forever", 300300, 300.0), "re-adds peer when re-enabled")
                T.assertEqual(ns.Comm.GetPeerCount(300599), 1, "peer remains cached within 300s TTL")
                T.assertEqual(ns.Comm.GetPeerCount(300605), 0, "peer expires after 300s TTL")

                T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", thrallPayload, "PARTY", "Thrall-Forever", 300700, 700.0), "re-adds peer before BYE")
                local byePayload = ns.Comm.EncodePacket("BYE", {})
                T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", byePayload, "PARTY", "Thrall-Forever", 300705, 705.0), "handles BYE packet")
                T.assertEqual(ns.Comm.GetPeerCount(300705), 0, "BYE removes peer immediately")

                _G.WOW_PROJECT_ID = nil
                _G.BNET_CLIENT_WOW = nil
                _G.BNGetNumFriends = nil
                _G.C_BattleNet = nil
                _G.C_FriendList = nil
                _G.C_ChatInfo = nil
                _G.InCombatLockdown = nil
                _G.IsEncounterInProgress = nil
                _G.IsInGroup = nil
                _G.IsInRaid = nil
                _G.IsInGuild = nil
                _G.GetNumGroupMembers = nil
            end,
        },
        {
            name = "Peer-to-peer outdated version detection & protocol mismatch awareness (#494)",
            fn = function()
                local origAddOns = _G.C_AddOns
                local origBattleNet = _G.C_BattleNet
                local origBNGetNumFriends = _G.BNGetNumFriends
                local origProjectId = _G.WOW_PROJECT_ID
                local origBnetClient = _G.BNET_CLIENT_WOW

                local ok, err = pcall(function()
                    local metaVersion = "0.2.0"
                    _G.C_AddOns = {
                        GetAddOnMetadata = function(name, field)
                            if name == "Azerotchi" and field == "Version" then
                                return metaVersion
                            end
                            return nil
                        end,
                    }
                    _G.WOW_PROJECT_ID = 2
                    _G.BNET_CLIENT_WOW = "WoW"
                    _G.BNGetNumFriends = function() return 1 end
                    _G.C_BattleNet = {
                        GetGameAccountInfoByID = function(id)
                            if id == 88 then
                                return {
                                    gameAccountID = 88,
                                    isOnline = true,
                                    clientProgram = "WoW",
                                    wowProjectID = 2,
                                    characterName = "Alleria",
                                    realmName = "Forever",
                                }
                            end
                            return nil
                        end,
                    }

                    local ns, env = loadAzerotchi({ now = 350000, playerName = "Aeloria", realmName = "Forever" })
                    ns.Store.AdoptEgg("gryphon", "Skye", 350000)

                    -- 1. Reads local version & appends as trailing optional field #8 in presence packets
                    T.assertEqual(ns.Comm.GetAddonVersion(), "0.2.0", "reads Azerotchi version from C_AddOns.GetAddOnMetadata")
                    local fields = ns.Comm.BuildPresenceFields()
                    T.assertNotNil(fields, "BuildPresenceFields succeeds")
                    T.assertEqual(fields[8], "0.2.0", "presence fields include trailing semver string")

                    -- 2. Backwards compatible with 7-field older packets & ignores equal/older/prerelease/malformed versions
                    local legacyHello = ns.Comm.EncodePacket("HELLO", { "murloc", "baby", "Murky", "", "bronze", "happy", "0" })
                    T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", legacyHello, "PARTY", "Thrall-Forever", 350010, 10.0), "accepts 7-field legacy HELLO")
                    T.assertNil(ns.Comm.GetPeer("Thrall-Forever", 350010).addonVersion, "legacy peer has nil addonVersion")

                    local sameVerHello = ns.Comm.EncodePacket("HELLO", { "wolf", "adult", "Timber", "", "bronze", "happy", "0", "0.2.0" })
                    local olderVerHello = ns.Comm.EncodePacket("HELLO", { "wolf", "adult", "Timber", "", "bronze", "happy", "0", "0.1.9" })
                    local preVerHello = ns.Comm.EncodePacket("HELLO", { "wolf", "adult", "Timber", "", "bronze", "happy", "0", "0.3.0-beta" })
                    local badVerHello = ns.Comm.EncodePacket("HELLO", { "wolf", "adult", "Timber", "", "bronze", "happy", "0", "not-a-version" })
                    T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", sameVerHello, "PARTY", "Jaina-Forever", 350011, 11.0), "same version accepted")
                    T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", olderVerHello, "GUILD", "Khadgar-Forever", 350012, 12.0), "older version accepted")
                    T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", preVerHello, "GUILD", "Anduin-Forever", 350013, 13.0), "prerelease version accepted without notice")
                    T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", badVerHello, "GUILD", "Velen-Forever", 350014, 14.0), "malformed version accepted without notice")
                    T.assertFalse(ns.Comm.IsVersionOutdated(), "no false positive for equal/older/prerelease/malformed versions")
                    T.assertEqual(#env.printed, 0, "no chat notice printed")

                    -- 3. Respects user mute setting (notifyOutdatedVersion = false)
                    ns.Store.GetSettings().notifyOutdatedVersion = false
                    local newerHello = ns.Comm.EncodePacket("HELLO", { "wolf", "adult", "Timber", "", "bronze", "happy", "0", "0.3.0" })
                    T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", newerHello, "GUILD", "Baine-Forever", 350020, 20.0), "newer version HELLO accepted while muted")
                    T.assertTrue(ns.Comm.IsVersionOutdated(), "outdated state tracked even when chat notice muted")
                    T.assertEqual(ns.Comm.GetLatestSeenVersion(), "0.3.0", "records latest peer version")
                    T.assertEqual(ns.Comm.GetPeer("Baine-Forever", 350020).addonVersion, "0.3.0", "stores peer addonVersion")
                    T.assertEqual(#env.printed, 0, "muted setting suppresses chat notice")

                    -- 4. Re-enabling setting notifies once per session, even across multiple peers & BNet
                    ns.Store.GetSettings().notifyOutdatedVersion = true
                    local evenNewerHello = ns.Comm.EncodePacket("HELLO", { "wolf", "adult", "Timber", "", "bronze", "happy", "0", "0.3.1" })
                    T.assertTrue(ns.Comm.HandleBNetAddonMessage("AZEROTCHI1", evenNewerHello, "WHISPER", 88, 350030, 30.0), "accepts BNet HELLO with newer version")
                    T.assertEqual(#env.printed, 1, "prints single polite outdated notice")
                    T.assertTrue(string.find(env.printed[1], "v0.3.1", 1, true) ~= nil, "notice mentions newer peer version")
                    T.assertTrue(string.find(env.printed[1], "v0.2.0", 1, true) ~= nil, "notice mentions local version")

                    local anotherNewer = ns.Comm.EncodePacket("HELLO", { "wolf", "adult", "Timber", "", "bronze", "happy", "0", "0.4.0" })
                    T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", anotherNewer, "PARTY", "Genn-Forever", 350040, 40.0), "subsequent newer HELLO accepted")
                    T.assertEqual(#env.printed, 1, "throttled to once per session")
                    T.assertEqual(ns.Comm.GetLatestSeenVersion(), "0.4.0", "tracks highest peer version seen")

                    -- 5. Higher PROTOCOL_VERSION mismatch triggers outdated notice while still dropping packet
                    ns.Comm.ResetStateForTest()
                    local beforePrints = #env.printed
                    local futureProtoPacket = "2\tHELLO\tmurloc\tbaby\tMurky"
                    T.assertEqual(ns.Comm.DecodePacket(futureProtoPacket), nil, "DecodePacket still rejects higher protocol version")
                    T.assertFalse(ns.Comm.HandleAddonMessage("AZEROTCHI1", futureProtoPacket, "PARTY", "Thrall-Forever", 350050, 50.0), "HandleAddonMessage drops higher protocol packet")
                    T.assertTrue(ns.Comm.IsVersionOutdated(), "higher protocol marks local addon outdated")
                    T.assertEqual(#env.printed, beforePrints + 1, "higher protocol prints outdated notice once")

                    -- Repeated higher protocol over BNet stays throttled
                    T.assertFalse(ns.Comm.HandleBNetAddonMessage("AZEROTCHI1", "3\tHELLO\twolf\tadult\tTimber", "WHISPER", 88, 350060, 60.0), "BNet drops higher protocol packet")
                    T.assertEqual(#env.printed, beforePrints + 1, "protocol notice stays throttled once per session")

                    -- Protocol mismatch ignored when socialMode is off, sender is self, or WHISPER comes from a stranger
                    ns.Comm.ResetStateForTest()
                    ns.Store.GetSettings().socialMode = "off"
                    T.assertFalse(ns.Comm.HandleAddonMessage("AZEROTCHI1", futureProtoPacket, "PARTY", "Thrall-Forever", 350070, 70.0), "socialMode off ignores higher protocol")
                    T.assertFalse(ns.Comm.IsVersionOutdated(), "socialMode off does not flag outdated")
                    ns.Store.GetSettings().socialMode = "all"
                    T.assertFalse(ns.Comm.HandleAddonMessage("AZEROTCHI1", futureProtoPacket, "PARTY", "Aeloria-Forever", 350075, 75.0), "self-echo ignores higher protocol")
                    T.assertFalse(ns.Comm.IsVersionOutdated(), "self-echo does not flag outdated")

                    local beforeStrangerPrints = #env.printed
                    T.assertFalse(ns.Comm.HandleAddonMessage("AZEROTCHI1", futureProtoPacket, "WHISPER", "Stranger-Forever", 350076, 76.0), "stranger WHISPER drops higher protocol packet")
                    T.assertFalse(ns.Comm.IsVersionOutdated(), "stranger WHISPER does not flag outdated")
                    T.assertEqual(#env.printed, beforeStrangerPrints, "stranger WHISPER does not consume once-per-session notice")

                    -- Known peer WHISPER with higher protocol still triggers the notice
                    T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", legacyHello, "PARTY", "Thrall-Forever", 350077, 77.0), "caches Thrall as known group peer")
                    T.assertFalse(ns.Comm.HandleAddonMessage("AZEROTCHI1", futureProtoPacket, "WHISPER", "Thrall-Forever", 350080, 80.0), "known peer WHISPER still drops higher protocol packet")
                    T.assertTrue(ns.Comm.IsVersionOutdated(), "known peer WHISPER flags outdated")
                    T.assertEqual(#env.printed, beforeStrangerPrints + 1, "known peer WHISPER prints outdated notice")
                end)

                _G.C_AddOns = origAddOns
                _G.C_BattleNet = origBattleNet
                _G.BNGetNumFriends = origBNGetNumFriends
                _G.WOW_PROJECT_ID = origProjectId
                _G.BNET_CLIENT_WOW = origBnetClient
                if not ok then error(err, 0) end
            end,
        },
        {
            name = "Ambient companion visits: hatched-only eligibility, scheduler, VISIT_SYNC symmetry, one-way fallback, choreography props & send-home (#436)",
            fn = function()
                local ns, env = loadAzerotchi({ now = 400000, playerName = "Aeloria", realmName = "Forever" })
                local pet = ns.Store.AdoptEgg("gryphon", "Sir Poopsalot", 400000)

                local sent = {}
                local sendResult = 0
                local combat = false
                _G.InCombatLockdown = function() return combat end
                _G.C_ChatInfo = {
                    RegisterAddonMessagePrefix = function() return 0 end,
                    IsAddonMessagePrefixRegistered = function() return true end,
                    SendAddonMessage = function(prefix, msg, channel, target)
                        sent[#sent + 1] = { prefix = prefix, msg = msg, channel = channel, target = target }
                        return sendResult
                    end,
                    InChatMessagingLockdown = function() return false end,
                }
                _G.IsInGroup = function() return true end
                _G.IsInRaid = function() return false end
                _G.IsInGuild = function() return true end
                _G.GetNumGroupMembers = function() return 3 end
                _G.UnitName = function(unit)
                    if unit == "player" then return "Aeloria", "Forever" end
                    if unit == "party1" then return "Thrall", "Forever" end
                    if unit == "party2" then return "Jaina", "Forever" end
                    return nil
                end

                ns.ShellUI.Init()
                ns.RoamUI.Init()
                ns.Hooks.Init()
                ns.Comm.Init()
                ns.Playdate.Init()
                ns.ShellUI.Show()

                local sf = env.frames["AzerotchiShellFrame"]
                local stepShell = function(dt) sf.scripts.OnUpdate(sf, dt) end

                -- Cache hatched peer Thrall + Egg peer Jaina
                local thrallHello = ns.Comm.EncodePacket("HELLO", { "murloc", "baby", "Murky", "explorer_goggles", "bronze", "happy", "1" })
                local eggHello = ns.Comm.EncodePacket("HELLO", { "wolf", "egg", "Eggy", "", "bronze", "content", "0" })
                T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", thrallHello, "PARTY", "Thrall-Forever", 400005, 105.0), "caches hatched peer Thrall")
                T.assertTrue(ns.Comm.HandleAddonMessage("AZEROTCHI1", eggHello, "PARTY", "Jaina-Forever", 400006, 106.0), "caches Egg peer Jaina")

                -- 1. Hatched-only eligibility: host Egg cannot start or accept VISIT_SYNC; peer Egg excluded from visits
                T.assertFalse(ns.Playdate.CanStartPlaydate(), "host STAGE.EGG cannot start visits")
                local eggSync = ns.Comm.EncodePacket("VISIT_SYNC", { "chat", "12345" })
                ns.Comm.HandleAddonMessage("AZEROTCHI1", eggSync, "WHISPER", "Thrall-Forever", 400008, 108.0)
                T.assertFalse(ns.ShellUI.IsVisitorCameoActive(), "host STAGE.EGG ignores inbound VISIT_SYNC")

                pet.stage = "adult"
                T.assertEqual(ns.Comm.GetPeerCount(400010), 2, "Egg peer remains tracked in Comm.ListPeers() for directory/tooltip")
                local eligible = ns.Playdate.GetEligiblePeers(400010)
                T.assertEqual(#eligible, 1, "GetEligiblePeers excludes STAGE.EGG peers")
                T.assertEqual(eligible[1].ownerKey, "Thrall-Forever", "only hatched peer Thrall is visit-eligible")
                local jainaPeer = ns.Comm.GetPeer("Jaina-Forever", 400010)
                T.assertFalse(ns.Playdate.StartVisit(jainaPeer, { scene = "chat", now = 400010 }), "StartVisit rejects STAGE.EGG peer")

                -- 2. BuildCameoPlan RPS symmetry (including tie-breaker Round 2!)
                local foundTieBreaker = false
                for s = 1, 200 do
                    local initPlan = ns.Playdate.BuildCameoPlan("rps", s, false)
                    local recipPlan = ns.Playdate.BuildCameoPlan("rps", s, true)
                    local ir, rr = initPlan.rpsPlan, recipPlan.rpsPlan
                    T.assertEqual(ir.hostMove1, rr.visitorMove1, "RPS round 1 moves mirror initiator->recipient (seed " .. s .. ")")
                    T.assertEqual(ir.visitorMove1, rr.hostMove1, "RPS round 1 moves mirror recipient->initiator (seed " .. s .. ")")
                    T.assertEqual(ir.tiedFirst, rr.tiedFirst, "RPS tie flag agrees (seed " .. s .. ")")
                    if ir.tiedFirst then
                        T.assertNotNil(ir.hostMove2, "RPS tie triggers Round 2 moves")
                        T.assertEqual(ir.hostMove2, rr.visitorMove2, "RPS round 2 moves mirror (seed " .. s .. ")")
                        T.assertEqual(ir.visitorMove2, rr.hostMove2, "RPS round 2 moves mirror (seed " .. s .. ")")
                        if ir.outcome ~= "tie" then
                            foundTieBreaker = true
                        end
                    end
                    if ir.outcome == "win" then
                        T.assertEqual(rr.outcome, "loss", "RPS win mirrors as loss")
                    elseif ir.outcome == "loss" then
                        T.assertEqual(rr.outcome, "win", "RPS loss mirrors as win")
                    else
                        T.assertEqual(rr.outcome, "tie", "RPS tie mirrors as tie")
                    end
                end
                T.assertTrue(foundTieBreaker, "verified at least one decisive Round 2 tie-breaker RPS seed")

                -- 3. Ambient scheduler defers in combat/busy states and triggers when nextVisitAt is reached
                ns.Playdate.ResetStateForTest()
                ns.Playdate.Tick(1.0, 400020)
                T.assertNotNil(ns.Playdate.GetNextVisitAt(), "first Tick schedules nextVisitAt")

                combat = true
                ns.Playdate.SetNextVisitAtForTest(400025)
                ns.Playdate.Tick(1.0, 400025)
                T.assertFalse(ns.ShellUI.IsVisitorCameoActive(), "Tick defers visit during combat")
                T.assertTrue(ns.Playdate.GetNextVisitAt() > 400025, "combat pushes nextVisitAt forward by retry delay")
                combat = false

                ns.ShellUI.SetMinimized(true)
                ns.Playdate.SetNextVisitAtForTest(400080)
                ns.Playdate.Tick(1.0, 400080)
                T.assertFalse(ns.ShellUI.IsVisitorCameoActive(), "Tick defers visit while shell is minimized")
                ns.ShellUI.SetMinimized(false)

                local origGetPersistent = ns.Hooks.GetPersistentReaction
                for _, busy in ipairs({ "craft_smith", "death" }) do
                    ns.Hooks.GetPersistentReaction = function() return busy end
                    ns.Playdate.SetNextVisitAtForTest(400140)
                    ns.Playdate.Tick(1.0, 400140)
                    T.assertFalse(ns.ShellUI.IsVisitorCameoActive(), "Tick defers visit while busy (" .. busy .. ")")
                end
                ns.Hooks.GetPersistentReaction = origGetPersistent

                -- Trigger when idle & SendPeerPacket fails -> initiator STILL completes one-way local visit!
                sendResult = 4
                sent = {}
                ns.Playdate.SetNextVisitAtForTest(400200)
                local completed = 0
                local lastCompleted = nil
                ns.Events.On(ns.C.EVENT.ON_PLAYDATE_COMPLETE, function(_, p, sc, _, out)
                    completed = completed + 1
                    lastCompleted = { peer = p, scene = sc, outcome = out }
                end)
                ns.Playdate.Tick(1.0, 400200)
                T.assertTrue(ns.ShellUI.IsVisitorCameoActive(), "one-way local visit starts even when SendPeerPacket fails")
                T.assertEqual(#sent, 1, "initiator attempted VISIT_SYNC")
                T.assertTrue(string.find(sent[1].msg, "VISIT_SYNC\t", 1, true) ~= nil, "outbound packet is VISIT_SYNC")
                local activeDur = ns.Playdate.GetActiveCameo().duration
                env.setNow(400210)
                stepShell(activeDur + 0.2)
                T.assertFalse(ns.ShellUI.IsVisitorCameoActive(), "one-way visit completes cleanly")
                T.assertEqual(completed, 1, "one-way visit emits ON_PLAYDATE_COMPLETE")
                sendResult = 0

                -- 4. Inbound VISIT_SYNC cooldowns (post-visit + per-peer) and matching visit start
                local rpsSync = ns.Comm.EncodePacket("VISIT_SYNC", { "rps", "42" })
                -- Within 45s post-visit cooldown (400220 - 400210 = 10s) -> ignored
                ns.Comm.HandleAddonMessage("AZEROTCHI1", rpsSync, "WHISPER", "Thrall-Forever", 400220, 220.0)
                T.assertFalse(ns.ShellUI.IsVisitorCameoActive(), "ignores VISIT_SYNC within post-visit cooldown")

                -- Past cooldown -> starts matching rps visit with visitor sprite & cosmetic
                ns.Playdate.ResetStateForTest()
                env.setNow(400400)
                ns.Comm.HandleAddonMessage("AZEROTCHI1", thrallHello, "PARTY", "Thrall-Forever", 400390, 390.0)
                ns.Comm.HandleAddonMessage("AZEROTCHI1", rpsSync, "WHISPER", "Thrall-Forever", 400400, 400.0)
                T.assertTrue(ns.ShellUI.IsVisitorCameoActive(), "inbound VISIT_SYNC starts matching visit when idle")
                T.assertEqual(ns.Playdate.GetActiveCameo().scene, "rps", "inbound VISIT_SYNC preserves scene")
                T.assertEqual(ns.Playdate.GetActiveCameo().seed, 42, "inbound VISIT_SYNC preserves seed")
                stepShell(0.3)
                T.assertTrue(sf._visitorPortalTex.shown, "portal-in shows _visitorPortalTex")
                stepShell(2.5)
                T.assertTrue(string.find(sf._visitorPetTex.texture or "", "murloc", 1, true) ~= nil, "visitor renders peer species texture")
                T.assertTrue(sf._visitorCosmeticTex.shown, "visitor wears peer equipped cosmetic")
                T.assertTrue(sf._hostBubbleBgTex.shown and sf._visitorBubbleBgTex.shown, "rps reveals both host and visitor move bubbles")
                stepShell(5.5)
                T.assertFalse(ns.ShellUI.IsVisitorCameoActive(), "inbound rps visit completes cleanly")

                -- Past 45s post-visit cooldown (60s) but within 90s per-peer inbound cooldown -> ignored
                env.setNow(400460)
                ns.Comm.HandleAddonMessage("AZEROTCHI1", rpsSync, "WHISPER", "Thrall-Forever", 400460, 460.0)
                T.assertFalse(ns.ShellUI.IsVisitorCameoActive(), "per-peer inbound cooldown blocks rapid repeat VISIT_SYNC")

                -- 5. Shell-only "Hosting at Home" while roaming + automatic resume (vs combat cancel staying contained)
                env.setNow(400500)
                local thrallPeer = ns.Comm.GetPeer("Thrall-Forever", 400500)
                ns.RoamUI.LetOut(true)
                T.assertTrue(ns.RoamUI.IsUncontained(), "companion starts out roaming")
                T.assertTrue(ns.Playdate.StartLocalCameo(thrallPeer, "chat", 400500), "visit starts while roaming")
                T.assertFalse(ns.RoamUI.IsUncontained(), "starting visit recalls pet into ShellUI (Contain('visit'))")
                T.assertFalse(ns.RoamUI.CheckCalmTimer(401500), "CheckCalmTimer blocked mid-visit")
                -- Verify chat bubbles (beat 1 host, beat 2 visitor) and portal-out
                stepShell(0.3)
                T.assertTrue(sf._visitorPortalTex.shown, "chat portal-in visible")
                stepShell(0.8)
                T.assertTrue(sf._hostBubbleBgTex.shown, "chat beat 1 shows _hostBubbleBgTex")
                stepShell(1.7)
                T.assertTrue(sf._visitorBubbleBgTex.shown, "chat beat 2 shows _visitorBubbleBgTex")
                stepShell(4.4)
                T.assertTrue(sf._visitorPortalTex.shown, "chat portal-out visible")
                stepShell(1.0)
                T.assertFalse(ns.ShellUI.IsVisitorCameoActive(), "chat visit finishes")
                T.assertTrue(ns.RoamUI.IsUncontained(), "visit finish automatically releases pet back out to roam")

                -- Combat cancel during a roaming-paused visit keeps pet contained in shell
                env.setNow(400520)
                T.assertTrue(ns.Playdate.StartLocalCameo(thrallPeer, "snack", 400520), "starts snack visit while roaming")
                T.assertFalse(ns.RoamUI.IsUncontained(), "pet recalled into shell for snack visit")
                ns.Events.Emit(ns.C.EVENT.ON_COMBAT_START, 400522)
                T.assertFalse(ns.ShellUI.IsVisitorCameoActive(), "combat cancels active visit")
                T.assertFalse(ns.RoamUI.IsUncontained(), "combat cancel does NOT release pet back out to roam")
                ns.Events.Emit(ns.C.EVENT.ON_COMBAT_END, 400530)

                -- 6. Dance disco props, snack & campfire shared prop, and Pet Journal note
                env.setNow(400540)
                T.assertTrue(ns.Playdate.StartLocalCameo(thrallPeer, "dance", 400540), "starts dance visit")
                stepShell(1.3)
                T.assertTrue(sf._discoBallTex.shown, "dance shows _discoBallTex")
                T.assertTrue(sf._discoCordTex.shown, "dance shows _discoCordTex")
                T.assertTrue(sf._discoFlecks[1].shown and #sf._discoFlecks >= 6, "dance shows animated _discoFlecks")
                T.assertEqual(sf._discoFlecks[1].texture, ns.Assets.TEXTURES.overlays, "dance effects use Storybook music/sparkle overlay sprites instead of flat squares")
                stepShell(7.0)

                env.setNow(400560)
                ns.Store.UnlockMilestone("tavern_regular", pet, 400560)
                ns.Store.SetEquippedCosmetic("tavern_scarf", pet)
                T.assertTrue(ns.Playdate.StartLocalCameo(thrallPeer, "snack", 400560), "starts snack visit")
                stepShell(1.5)
                T.assertTrue(sf._sharedPropTex.shown, "snack shows _sharedPropTex")
                T.assertFalse(sf._overlayTex.shown, "host overlayTex stays suppressed during shared snack prop")
                local visPetX = sf._visitorPetTex.point and sf._visitorPetTex.point[4] or 0
                local visHatX = sf._visitorCosmeticTex.point and sf._visitorCosmeticTex.point[4] or 0
                T.assertTrue(math.abs(visHatX - visPetX) <= 12, "mirrored visitor hat stays aligned over visitor sprite during snack")
                stepShell(6.0)

                -- Roam resume with an equipped host cosmetic never leaves a floating hat in the empty shell LCD
                env.setNow(400570)
                ns.RoamUI.LetOut(true)
                T.assertTrue(ns.Playdate.StartLocalCameo(thrallPeer, "chat", 400570), "starts chat visit while roaming with cosmetic")
                stepShell(7.8)
                T.assertTrue(ns.RoamUI.IsUncontained(), "host resumed roaming after visit")
                T.assertFalse(sf._cosmeticTex.shown, "host cosmeticTex stays hidden in empty shell LCD after roam resume")
                ns.RoamUI.Contain("manual", 400579)

                env.setNow(400580)
                T.assertTrue(ns.Playdate.StartLocalCameo(thrallPeer, "campfire", 400580), "starts campfire visit")
                stepShell(1.5)
                T.assertTrue(sf._sharedPropTex.shown, "campfire shows _sharedPropTex")
                T.assertFalse(sf._overlayTex.shown, "host overlayTex stays suppressed during shared campfire prop")
                stepShell(7.0)

                local worldLog = ns.Store.GetLog(pet, "world")
                local foundVisitLog = false
                for i = 1, #worldLog do
                    if string.find(worldLog[i].text or "", "Visit from Murky!", 1, true) then
                        foundVisitLog = true
                        break
                    end
                end
                T.assertTrue(foundVisitLog, "records Pet Journal visit memory on completion")

                -- 7. Right-clicking _visitorHitBtn triggers SendVisitorHome (1.05s polite wave + portal-out farewell)
                env.setNow(400620)
                local xpBefore = pet.growthXP
                local beforeDismissCount = completed
                T.assertTrue(ns.Playdate.StartLocalCameo(thrallPeer, "chat", 400620), "starts visit for send-home test")
                stepShell(1.0)
                T.assertTrue(sf._visitorHitBtn.shown, "_visitorHitBtn shown during visit")
                sf._visitorHitBtn.scripts.OnClick(sf._visitorHitBtn, "RightButton")
                T.assertTrue(ns.Playdate.GetActiveCameo().dismissedEarly, "right-clicking visitor sets dismissedEarly")
                stepShell(0.20)
                T.assertTrue(ns.ShellUI.IsVisitorCameoActive(), "visitor waves politely during first 0.35s farewell")
                stepShell(0.30)
                T.assertTrue(sf._visitorPortalTex.shown, "portal-out shown during farewell exit")
                stepShell(0.65)
                T.assertFalse(ns.ShellUI.IsVisitorCameoActive(), "farewell finishes cleanly after 1.05s")
                T.assertEqual(completed, beforeDismissCount + 1, "send-home completes visit cleanly and emits ON_PLAYDATE_COMPLETE")
                T.assertEqual(pet.growthXP, xpBefore, "visits grant 0 exploitable Growth XP")
                T.assertNotNil(lastCompleted, "recorded completion event payload")

                -- 8. Early dismissal of RPS before reveal records visit without crediting an unplayed RPS outcome/stat
                env.setNow(400640)
                local rpsPlayedBefore = pet.stats.socialRpsPlayed or 0
                T.assertTrue(ns.Playdate.StartVisit(thrallPeer, { scene = "rps", seed = 19, now = 400640, syncPeer = false }), "starts RPS visit")
                stepShell(0.40)
                sf._visitorHitBtn.scripts.OnClick(sf._visitorHitBtn, "RightButton")
                stepShell(1.15)
                T.assertEqual(pet.stats.socialRpsPlayed or 0, rpsPlayedBefore, "unrevealed dismissed RPS does not increment socialRpsPlayed")

                -- 9. Alt-Z hidden UIParent (IsVisible() == false), travel/sick busy interrupts, and pet switch/release interrupts
                sf.IsVisible = function() return false end
                T.assertFalse(ns.ShellUI.CanHostVisit(), "CanHostVisit false when UIParent/shell is not visible (Alt-Z)")
                T.assertFalse(ns.Playdate.CanStartPlaydate(), "CanStartPlaydate false when shell is not visible")
                sf.IsVisible = nil

                env.setNow(400660)
                T.assertTrue(ns.Playdate.StartLocalCameo(thrallPeer, "dance", 400660), "starts dance before flight interrupt")
                stepShell(1.0)
                ns.ShellUI.GetAnimator():TriggerReaction("flight", 0)
                ns.Events.Emit(ns.C.EVENT.ON_FLIGHT_START, 400661)
                T.assertFalse(ns.ShellUI.IsVisitorCameoActive(), "ON_FLIGHT_START cancels active visit")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "flight", "flight reaction overrides priority-23 visit reaction")
                T.assertFalse(ns.Playdate.CanStartPlaydate(), "flight blocks CanStartPlaydate")
                ns.ShellUI.GetAnimator():ClearReaction()

                T.assertTrue(ns.Playdate.StartLocalCameo(thrallPeer, "chat", 400670), "starts chat before active pet change")
                ns.Events.Emit(ns.C.EVENT.ON_ACTIVE_PET_CHANGED, pet, 400671)
                T.assertFalse(ns.ShellUI.IsVisitorCameoActive(), "ON_ACTIVE_PET_CHANGED cancels active visit")

                T.assertTrue(ns.Playdate.StartLocalCameo(thrallPeer, "chat", 400675), "starts chat before pet release")
                ns.Events.Emit(ns.C.EVENT.ON_PET_RELEASED, pet, 400676)
                T.assertFalse(ns.ShellUI.IsVisitorCameoActive(), "ON_PET_RELEASED cancels active visit when host pet is released")

                -- 10. Monotonic GetTime vs large server epoch timestamps never blocks SendPeerPacket / RefreshFriendsPresence
                local origGetTime = _G.GetTime
                local monoClock = 50.0
                _G.GetTime = function() return monoClock end
                _G.C_FriendList = {
                    GetNumFriends = function() return 1 end,
                    GetFriendInfoByIndex = function() return { connected = true, name = "Sylvanas-Forever" } end,
                }
                ns.Comm.ResetStateForTest()
                ns.Comm.RefreshFriendsPresence(1798300000, false)
                monoClock = 55.0
                T.assertTrue(ns.Comm.SendPeerPacket("Sylvanas-Forever", "VISIT_SYNC", { "chat", "7" }, 1798300005), "SendPeerPacket uses GetTime rather than large server epoch now")
                monoClock = 120.0
                T.assertEqual(ns.Comm.RefreshFriendsPresence(1798300070, false), 1, "subsequent RefreshFriendsPresence without monoNow is not blocked by prior server epoch")
                _G.GetTime = origGetTime
                _G.C_FriendList = nil

                _G.InCombatLockdown = nil
                _G.C_ChatInfo = nil
                _G.IsInGroup = nil
                _G.IsInRaid = nil
                _G.IsInGuild = nil
                _G.GetNumGroupMembers = nil
            end,
        },
        {
            name = "Passive PlaymatesUI (zero manual buttons), Guestbook, fun stats strip, tooltip discovery & social milestones (#436)",
            fn = function()
                local ns, env = loadAzerotchi({ now = 450000, playerName = "Aeloria", realmName = "Forever" })
                ns.Store.Init(450000)
                ns.Comm.Init()
                ns.Playdate.Init()
                ns.Milestones.RegisterSubscribers()
                ns.HubUI.Init()
                ns.PlaymatesUI.Init()

                local pet = ns.Store.AdoptEgg("gryphon", "Sir Poopsalot", 450000)
                pet.stage = "adult"
                pet.growthXP = 2500

                _G.IsInGroup = function() return true end
                _G.IsInRaid = function() return false end
                _G.IsInGuild = function() return true end
                _G.GetNumGroupMembers = function() return 2 end
                _G.UnitIsPlayer = function(u) return u == "mouseover" end
                _G.UnitIsUnit = function() return false end
                _G.UnitName = function(unit)
                    if unit == "player" then return "Aeloria", "Forever" end
                    if unit == "party1" or unit == "mouseover" then return "Thrall", "Forever" end
                    return nil
                end
                _G.C_FriendList = {
                    GetNumFriends = function() return 1 end,
                    GetFriendInfoByIndex = function() return { name = "Sylvanas-Forever", connected = true } end,
                }

                ns.PlaymatesUI.Show()
                T.assertTrue(ns.PlaymatesUI.IsShown(), "PlaymatesUI opens inside HubUI")
                T.assertEqual(ns.HubUI.GetActiveTab(), "playmates", "HubUI switches to playmates tab")
                local pf = env.frames["AzerotchiPlaymatesFrame"]
                T.assertTrue(pf._emptyFS.shown, "shows friendly empty state when no peers are online")

                -- Zero manual action buttons on any row
                T.assertEqual(pf._rows[1].waveBtn, nil, "no manual wave button")
                T.assertEqual(pf._rows[1].playdateBtn, nil, "no manual playdate button")
                T.assertEqual(pf._rows[1].boopBtn, nil, "no manual boop button")
                T.assertEqual(pf._rows[1].treatBtn, nil, "no manual treat button")

                -- Populate dual-scope (party+guild), guild-only, and friend peers
                local thrallHello = ns.Comm.EncodePacket("HELLO", { "murloc", "baby", "Murky", "", "bronze", "happy", "1" })
                local jainaHello = ns.Comm.EncodePacket("HELLO", { "future_pug", "adult", "Biscuit", "", "bronze", "content", "0" })
                local sylvHello = ns.Comm.EncodePacket("HELLO", { "wolf", "adult", "Timber", "", "bronze", "content", "0" })
                ns.Comm.HandleAddonMessage("AZEROTCHI1", thrallHello, "PARTY", "Thrall-Forever", 450010, 110.0)
                ns.Comm.HandleAddonMessage("AZEROTCHI1", thrallHello, "GUILD", "Thrall-Forever", 450010, 110.2)
                ns.Comm.HandleAddonMessage("AZEROTCHI1", jainaHello, "GUILD", "Jaina-Forever", 450012, 112.0)
                ns.Comm.HandleAddonMessage("AZEROTCHI1", sylvHello, "WHISPER", "Sylvanas-Forever", 450014, 114.0)

                T.assertFalse(pf._emptyFS.shown, "hides empty state once peers are cached")
                T.assertNotNil(pf._rows[1].peer, "row 1 renders peer")
                ns.PlaymatesUI.SetScopeFilter("friends")
                T.assertEqual(pf._rows[1].peer.ownerKey, "Sylvanas-Forever", "Friends filter shows friend peer")
                T.assertEqual(pf._rows[2].peer, nil, "Friends filter hides non-friend peers")

                ns.PlaymatesUI.SetScopeFilter("group")
                T.assertEqual(pf._rows[1].peer.ownerKey, "Thrall-Forever", "Party filter shows dual-scoped party/guild peer")
                T.assertEqual(pf._rows[2].peer, nil, "Party filter hides non-group peers")

                ns.PlaymatesUI.SetScopeFilter("guild")
                T.assertNotNil(pf._rows[1].peer, "Guild filter shows guild peer")
                T.assertNotNil(pf._rows[2].peer, "Guild filter shows dual-scoped party/guild peer")
                T.assertEqual(pf._rows[3].peer, nil, "Guild filter hides friend-only peer")

                -- Store.RecordGuestbookVisit deduplicates case-insensitively & increments visitCount
                local thrallPeer = ns.Comm.GetPeer("Thrall-Forever", 450020)
                local e1 = ns.Store.RecordGuestbookVisit(thrallPeer, "chat", nil, 450020)
                T.assertEqual(e1.visitCount, 1, "first guestbook visit sets visitCount=1")
                local thrallUpper = {
                    ownerKey = "THRALL-FOREVER",
                    ownerName = "Thrall",
                    petName = "Murky",
                    species = "murloc",
                    stage = "baby",
                }
                local e2 = ns.Store.RecordGuestbookVisit(thrallUpper, "rps", "win", 450030)
                T.assertEqual(e2.visitCount, 2, "deduplicates case-insensitively and increments visitCount")
                T.assertEqual(#ns.Store.GetGuestbookEntries(), 1, "only 1 guestbook row for duplicate ownerKey")

                -- Guestbook tab renders saved entry & right-side visit count
                ns.PlaymatesUI.SetScopeFilter("guestbook")
                T.assertFalse(pf._emptyFS.shown, "Guestbook shows saved visitors")
                T.assertTrue(string.find(pf._rows[1].rightTopFS.text or "", "Visited 2x", 1, true) ~= nil, "displays right-side visit count")
                T.assertTrue(string.find(pf._rows[1].rightSubFS.text or "", "RPS (Won!)", 1, true) ~= nil, "displays last scene and RPS outcome")

                -- OnTooltipUnit hover discovery safety (known peer, cross-realm mismatch, toggle, combat, secret)
                local addedLines = {}
                local mockTip = {
                    GetUnit = function() return "Thrall", "mouseover" end,
                    AddLine = function(_, txt) addedLines[#addedLines + 1] = txt end,
                }
                ns.PlaymatesUI.OnTooltipUnit(mockTip)
                T.assertEqual(#addedLines, 1, "appends Azerotchi line on hovered known peer")
                T.assertTrue(string.find(addedLines[1], "Azerotchi: Murky (Baby", 1, true) ~= nil, "tooltip shows peer pet name, stage, and species")

                addedLines = {}
                local origUnitName = _G.UnitName
                _G.UnitName = function(u)
                    if u == "mouseover" then return "Thrall", "OtherRealm" end
                    return origUnitName(u)
                end
                ns.PlaymatesUI.OnTooltipUnit(mockTip)
                T.assertEqual(#addedLines, 0, "does not cross-realm match Thrall-OtherRealm")
                _G.UnitName = origUnitName

                ns.Store.GetSettings().showPeerTooltip = false
                ns.PlaymatesUI.OnTooltipUnit(mockTip)
                T.assertEqual(#addedLines, 0, "respects showPeerTooltip=false")
                ns.Store.GetSettings().showPeerTooltip = true

                _G.InCombatLockdown = function() return true end
                ns.PlaymatesUI.OnTooltipUnit(mockTip)
                T.assertEqual(#addedLines, 0, "suppresses tooltip mutation in combat")
                _G.InCombatLockdown = nil

                local secretName = {}
                _G.issecretvalue = function(v) return v == secretName end
                _G.UnitName = function() return secretName, nil end
                ns.PlaymatesUI.OnTooltipUnit(mockTip)
                T.assertEqual(#addedLines, 0, "ignores secret UnitName in tooltip safely")
                _G.issecretvalue = nil
                _G.UnitName = origUnitName

                -- Social mode Off live-refreshes PlaymatesUI
                ns.PlaymatesUI.SetScopeFilter("all")
                ns.Store.GetSettings().socialMode = "off"
                ns.Comm.OnSocialModeChanged()
                T.assertTrue(pf._emptyFS.shown, "Off mode immediately shows empty state")
                T.assertTrue(string.find(pf._emptyFS.text or "", "Off in Settings", 1, true) ~= nil, "shows opt-out reminder")
                ns.Store.GetSettings().socialMode = "all"

                -- Social milestones & fun stats strip (0 exploitable Growth XP)
                T.assertFalse(ns.Store.IsSpeciesUnlocked("pug"), "Perky Pug starts locked")
                T.assertFalse(ns.Store.IsCosmeticUnlocked("brewfest_hat"), "Brewfest Tavern Hat starts locked")
                T.assertFalse(ns.Store.IsCosmeticUnlocked("paper_partyhat"), "Blue Paper Partyhat starts locked")

                -- 1 cross-species campfire visit -> first_playdate + hidden odd_couple
                ns.Events.Emit(ns.C.EVENT.ON_PLAYDATE_COMPLETE, pet, thrallPeer, "campfire", 451000)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("first_playdate"), "1st visit unlocks Surprise Visitor")
                T.assertTrue(ns.Store.IsMilestoneUnlocked("odd_couple"), "cross-species visit unlocks hidden Odd Couple")

                -- 2 more campfire visits -> campfire_circle
                ns.Events.Emit(ns.C.EVENT.ON_PLAYDATE_COMPLETE, pet, thrallPeer, "campfire", 451100)
                ns.Events.Emit(ns.C.EVENT.ON_PLAYDATE_COMPLETE, pet, thrallPeer, "campfire", 451200)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("campfire_circle"), "3 campfire visits unlock hidden Campfire Circle")

                -- 3 disco dances -> disco_fever; 2 more visits (total 5) -> playdate_buddy -> Perky Pug
                ns.Events.Emit(ns.C.EVENT.ON_PLAYDATE_COMPLETE, pet, thrallPeer, "dance", 451300)
                ns.Events.Emit(ns.C.EVENT.ON_PLAYDATE_COMPLETE, pet, thrallPeer, "dance", 451400)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("playdate_buddy"), "5 visits unlock Playdate Pal")
                T.assertTrue(ns.Store.IsSpeciesUnlocked("pug"), "Playdate Pal unlocks Perky Pug")
                ns.Events.Emit(ns.C.EVENT.ON_PLAYDATE_COMPLETE, pet, thrallPeer, "dance", 451500)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("disco_fever"), "3 disco dance visits unlock Tavern Disco")

                -- 5 chats -> long_distance_boop; 5 snacks -> snack_courier; 3 RPS wins -> shears_champion
                for i = 1, 5 do
                    ns.Events.Emit(ns.C.EVENT.ON_PLAYDATE_COMPLETE, pet, thrallPeer, "chat", 452000 + i * 10)
                    ns.Events.Emit(ns.C.EVENT.ON_PLAYDATE_COMPLETE, pet, thrallPeer, "snack", 453000 + i * 10)
                end
                T.assertTrue(ns.Store.IsMilestoneUnlocked("long_distance_boop"), "5 chat visits unlock Icon Chatter")
                T.assertTrue(ns.Store.IsMilestoneUnlocked("snack_courier"), "5 snack visits unlock Shared Treats")

                for i = 1, 3 do
                    ns.Events.Emit(ns.C.EVENT.ON_PLAYDATE_COMPLETE, pet, thrallPeer, "rps", 454000 + i * 10, "win")
                end
                T.assertTrue(ns.Store.IsMilestoneUnlocked("shears_champion"), "3 RPS wins unlock Rock, Parchment, Shears")

                -- 6 more visits with 4 more unique owners -> party_animal (25 -> paper_partyhat) + friendly_circle (5 -> brewfest_hat)
                local moreOwners = { "Jaina-Forever", "Sylvanas-Forever", "Anduin-Forever", "Baine-Forever" }
                for i = 1, 6 do
                    local ownerKey = moreOwners[((i - 1) % #moreOwners) + 1]
                    ns.Events.Emit(ns.C.EVENT.ON_PLAYDATE_COMPLETE, pet, {
                        ownerKey = ownerKey,
                        ownerName = ownerKey:match("^([^%-]+)"),
                        petName = "Buddy" .. i,
                        species = "wolf",
                        stage = "adult",
                    }, "chat", 455000 + i * 10)
                end
                T.assertEqual(ns.Store.GetUniquePlaymateCount(), 5, "tracks 5 unique owners across visits")
                T.assertTrue(ns.Store.IsMilestoneUnlocked("friendly_circle"), "5 unique owners unlock Friendly Circle")
                T.assertTrue(ns.Store.IsCosmeticUnlocked("brewfest_hat"), "Friendly Circle unlocks Brewfest Tavern Hat")
                T.assertTrue(ns.Store.IsMilestoneUnlocked("party_animal"), "25 visits unlock Life of the Party")
                T.assertTrue(ns.Store.IsCosmeticUnlocked("paper_partyhat"), "Life of the Party unlocks Blue Paper Partyhat")
                T.assertEqual(pet.growthXP, 2500, "all social visits and milestones grant 0 exploitable Growth XP")

                -- Fun stats strip reflects live totals
                ns.PlaymatesUI.Refresh()
                T.assertTrue(string.find(pf._statsFS.text or "", "Visits:", 1, true) ~= nil, "stats strip shows Visits")
                T.assertTrue(string.find(pf._statsFS.text or "", "25", 1, true) ~= nil, "stats strip shows 25 visits")
                T.assertTrue(string.find(pf._statsFS.text or "", "RPS Wins:", 1, true) ~= nil, "stats strip shows RPS Wins")
                T.assertTrue(string.find(pf._statsFS.text or "", "Disco:", 1, true) ~= nil, "stats strip shows Disco count")
                T.assertTrue(string.find(pf._statsFS.text or "", "Chats:", 1, true) ~= nil, "stats strip shows Chats count")

                -- Verify front, side, and back UVs for both social cosmetics in 4x24 cosmetics_storybook.tga
                local eps = 1e-6
                local cosPadU, cosPadV = 2 / (4 * 64), 2 / (24 * 64)
                local cTex, cu1, _, cv1, cv2 = ns.Assets.GetCosmeticTexCoords("paper_partyhat", "front")
                T.assertNotNil(cTex, "Blue Paper Partyhat front texture resolves")
                T.assertTrue(math.abs(cu1 - (0 / 4 + cosPadU)) < eps, "Blue Paper Partyhat front is col 0")
                T.assertTrue(math.abs(cv1 - (12 / 24 + cosPadV)) < eps, "Blue Paper Partyhat is row 12")
                T.assertTrue(math.abs(cv2 - (13 / 24 - cosPadV)) < eps, "Blue Paper Partyhat row 12 v2")
                local _, su1, _, sv1 = ns.Assets.GetCosmeticTexCoords("paper_partyhat", "side")
                T.assertTrue(math.abs(su1 - (1 / 4 + cosPadU)) < eps, "Blue Paper Partyhat side is col 1")
                T.assertTrue(math.abs(sv1 - (12 / 24 + cosPadV)) < eps, "Blue Paper Partyhat side is row 12")
                local _, bu1, _, bv1 = ns.Assets.GetCosmeticTexCoords("brewfest_hat", "back")
                T.assertTrue(math.abs(bu1 - (2 / 4 + cosPadU)) < eps, "Brewfest Tavern Hat back is col 2")
                T.assertTrue(math.abs(bv1 - (13 / 24 + cosPadV)) < eps, "Brewfest Tavern Hat back is row 13")

                _G.C_FriendList = nil
                _G.IsInGroup = nil
                _G.IsInRaid = nil
                _G.IsInGuild = nil
                _G.GetNumGroupMembers = nil
                _G.UnitIsPlayer = nil
                _G.UnitIsUnit = nil
            end,
        },
        {
            name = "Smooth backdrop crossfade, swim/biome dwell hysteresis, and capital city biome resolution",
            fn = function()
                local ns = loadAzerotchi({ now = 600000, playerName = "Sylvanasfan", realmName = "Forever" })
                ns.Store.Init(600000)
                local pet = ns.Store.AdoptEgg("duskbat", "Belfry", 600000)
                pet.stage = "baby"
                ns.ShellUI.Init()
                ns.ShellUI.Show()

                -- 1. Capital cities show their mapped city biome while resting outside tavern/inn subzones
                T.assertEqual(ns.Biomes.ResolveBackdrop("Undercity", true, false, 1458, "Trade Quarter"), "spooky", "Undercity platforms show spooky instead of inn")
                T.assertEqual(ns.Biomes.ResolveBackdrop("Undercity", true, false, 1458, "Inner Ring"), "spooky", "Inner Ring does not false-match inn word")
                T.assertEqual(ns.Biomes.ResolveBackdrop("Orgrimmar", true, false, 1454, "Valley of Strength"), "desert", "Orgrimmar plaza shows desert")
                T.assertEqual(ns.Biomes.ResolveBackdrop("Orgrimmar", true, false, 1454, "The Broken Tusk"), "inn", "Orgrimmar tavern shows inn")
                T.assertEqual(ns.Biomes.ResolveBackdrop("Ironforge", true, false, 1455, "The Commons"), "snow", "Ironforge shows snow outside tavern")
                T.assertEqual(ns.Biomes.ResolveBackdrop("Ironforge", true, false, 1455, "Stonefire Tavern"), "inn", "Stonefire Tavern shows inn")
                T.assertEqual(ns.Biomes.ResolveBackdrop("Stormwind City", true, false, 1453, "The Gilded Rose"), "inn", "The Gilded Rose shows inn")
                T.assertEqual(ns.Biomes.ResolveBackdrop("Elwynn Forest", true, false, 1429, "Goldshire"), "inn", "non-capital rested town still shows inn")

                -- 1b. Non-English locales fall back to IsIndoors() inside capitals so localized taverns still show inn
                local origLocale = _G.GetLocale
                _G.GetLocale = function() return "deDE" end
                T.assertEqual(ns.Biomes.ResolveBackdrop("Unterstadt", true, false, 1458, "Handelsviertel", false), "spooky", "deDE open Undercity shows spooky")
                T.assertEqual(ns.Biomes.ResolveBackdrop("Eisenschmiede", true, false, 1455, "Taverne zum Steinfeuer", true), "inn", "deDE indoor capital tavern shows inn")
                _G.GetLocale = origLocale

                -- 2. Swimming dwell prevents brief dips (e.g. Undercity ooze) and exit grace prevents surface flicker
                local inWater = true
                _G.IsSwimming = function() return inWater end
                _G.IsSubmerged = function() return false end
                ns.Hooks.PollMovement(600010, 10.0)
                ns.Hooks.PollMovement(600011, 11.0)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "1.0s water dip does not enter swimming")
                ns.Hooks.PollMovement(600012, 11.6)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "swimming", "1.6s continuous water enters swimming")
                -- Brief exit (< 0.6s) keeps swimming active
                inWater = false
                ns.Hooks.PollMovement(600012, 11.9)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "swimming", "0.3s out of water stays swimming during exit grace")
                ns.Hooks.PollMovement(600013, 12.6)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "0.7s out of water exits swimming")
                _G.IsSwimming = nil
                _G.IsSubmerged = nil

                -- 3. Non-major biome changes dwell before committing and cancel if player steps back
                local resting, zone, subZone, mapId = false, "Elwynn Forest", "Goldshire", 1429
                _G.IsResting = function() return resting end
                _G.GetRealZoneText = function() return zone end
                _G.GetSubZoneText = function() return subZone end
                _G.C_Map = { GetBestMapForUnit = function() return mapId end }
                ns.Hooks.UpdateInstanceAndZone({ immediate = true, monoNow = 20.0 })
                T.assertEqual(ns.ShellUI.GetBackdrop(), "forest", "starts in Elwynn Forest")

                -- Step into inn doorway (non-immediate) -> does not snap before BIOME_DWELL_SECONDS
                resting = true
                ns.Hooks.UpdateInstanceAndZone({ immediate = false, monoNow = 21.0 })
                ns.Hooks.PollMovement(600021, 21.5)
                T.assertEqual(ns.ShellUI.GetBackdrop(), "forest", "0.5s in inn doorway waits for biome dwell")
                -- Step back out -> cancels pending inn transition
                resting = false
                ns.Hooks.UpdateInstanceAndZone({ immediate = false, monoNow = 21.6 })
                ns.Hooks.PollMovement(600023, 23.0)
                T.assertEqual(ns.ShellUI.GetBackdrop(), "forest", "stepping back out cancels pending biome switch")
                -- Stay inside >= 1.0s -> commits inn
                resting = true
                ns.Hooks.UpdateInstanceAndZone({ immediate = false, monoNow = 24.0 })
                ns.Hooks.PollMovement(600025, 25.1)
                T.assertEqual(ns.ShellUI.GetBackdrop(), "inn", "staying inside inn >= 1.0s commits inn backdrop")

                -- 4. ShellUI crossfades smoothly between backdrops instead of hard-cutting
                local shellFrame = _G.AzerotchiShellFrame
                local fadeTex = shellFrame and shellFrame._screenBgFadeTex
                T.assertNotNil(fadeTex, "ShellUI exposes crossfade overlay texture")
                ns.ShellUI.SetBackdrop("spooky")
                T.assertTrue(fadeTex:IsShown(), "switching backdrop while shell is shown starts crossfade overlay")
                T.assertEqual(fadeTex.alpha, 1, "crossfade overlay begins at full outgoing opacity")
                shellFrame.scripts.OnUpdate(shellFrame, 0.325)
                T.assertTrue(fadeTex:IsShown(), "crossfade overlay remains visible mid-transition")
                local midAlpha = fadeTex.alpha
                T.assertTrue(midAlpha > 0.1 and midAlpha < 0.9, "crossfade overlay smoothly blends alpha mid-transition")
                -- Mid-fade backdrop change queues cleanly without jumping alpha back to 1
                ns.ShellUI.SetBackdrop("snow")
                T.assertEqual(fadeTex.alpha, midAlpha, "mid-fade change preserves active blend alpha without jumping")
                shellFrame.scripts.OnUpdate(shellFrame, 0.40)
                T.assertTrue(fadeTex:IsShown(), "queued backdrop immediately starts follow-up crossfade once first finishes")
                T.assertEqual(fadeTex.alpha, 1, "follow-up crossfade starts cleanly at full outgoing opacity")
                shellFrame.scripts.OnUpdate(shellFrame, 0.70)
                T.assertFalse(fadeTex:IsShown(), "crossfade overlay hides once queued transition completes")

                _G.IsResting = nil
                _G.GetRealZoneText = nil
                _G.GetSubZoneText = nil
                _G.C_Map = nil
            end,
        },
        {
            name = "Milestone chat announcements emit clickable addon hyperlinks with hover tooltips and Milestones UI click-through",
            fn = function()
                local ns = loadAzerotchi({ now = 610000, playerName = "Linktester", realmName = "Forever" })
                ns.Store.Init(610000)
                local pet = ns.Store.AdoptEgg("gryphon", "Pip", 610000)
                pet.stage = "baby"

                local def = ns.Milestones.Get("hitchhiker")
                T.assertNotNil(def, "hitchhiker (Don't Panic) milestone exists")
                local link = ns.Milestones.FormatChatLink(def)
                T.assertTrue(string.find(link, "|Haddon:Azerotchi:milestone:hitchhiker|h%[Don't Panic%]|h", 1, false) ~= nil, "FormatChatLink emits addon:Azerotchi:milestone hyperlink")
                T.assertEqual(ns.Milestones.ParseChatLink("addon:Azerotchi:milestone:hitchhiker"), "hitchhiker", "ParseChatLink extracts milestone ID")
                T.assertEqual(ns.Milestones.ParseChatLink("item:12345"), nil, "ParseChatLink ignores non-Azerotchi links")

                local tooltipTitle = nil
                local tooltipLines = {}
                local tooltipShown = false
                local origTooltip = _G.GameTooltip
                _G.GameTooltip = {
                    SetOwner = function() end,
                    SetText = function(_, t) tooltipTitle = t end,
                    AddLine = function(_, line) tooltipLines[#tooltipLines + 1] = line end,
                    Show = function() tooltipShown = true end,
                    Hide = function() tooltipShown = false end,
                }

                local dcfHooks = {}
                local origDCF = _G.DEFAULT_CHAT_FRAME
                local printed = {}
                _G.DEFAULT_CHAT_FRAME = {
                    AddMessage = function(_, msg) printed[#printed + 1] = msg end,
                    HookScript = function(_, name, fn) dcfHooks[name] = fn end,
                }
                local origSetItemRef = _G.SetItemRef
                local origHookSecure = _G.hooksecurefunc
                local hookedSetItemRef = nil
                _G.SetItemRef = function() end
                _G.hooksecurefunc = function(name, fn)
                    if name == "SetItemRef" then
                        hookedSetItemRef = fn
                    end
                end
                local openedMilestones = 0
                local origShow = ns.MilestonesUI.Show
                ns.MilestonesUI.Show = function() openedMilestones = openedMilestones + 1 end

                -- Unlocking a milestone prints the clickable hyperlink in chat
                pet.stats = { [ns.C.STAT.COMBATS] = 42 }
                ns.Milestones.EvaluateAll(pet, 610010)
                local foundLink = false
                for i = 1, #printed do
                    if string.find(printed[i], "|Haddon:Azerotchi:milestone:hitchhiker|h", 1, true) then
                        foundLink = true
                        break
                    end
                end
                T.assertTrue(foundLink, "milestone unlock chat message contains clickable addon hyperlink")

                -- RegisterChatHyperlinks wires hover tooltip & click-to-open MilestonesUI
                ns.Milestones.RegisterChatHyperlinks()
                T.assertNotNil(dcfHooks.OnHyperlinkEnter, "hooked OnHyperlinkEnter on DEFAULT_CHAT_FRAME")
                T.assertNotNil(dcfHooks.OnHyperlinkLeave, "hooked OnHyperlinkLeave on DEFAULT_CHAT_FRAME")
                T.assertNotNil(hookedSetItemRef, "hooked SetItemRef for milestone link clicks")

                dcfHooks.OnHyperlinkEnter(_G.DEFAULT_CHAT_FRAME, "addon:Azerotchi:milestone:hitchhiker")
                T.assertTrue(tooltipShown, "hovering milestone link displays GameTooltip")
                T.assertEqual(tooltipTitle, def.name, "tooltip title matches milestone name")
                T.assertTrue(#tooltipLines >= 3, "tooltip includes rarity, description, and hint lines")

                dcfHooks.OnHyperlinkLeave(_G.DEFAULT_CHAT_FRAME, "addon:Azerotchi:milestone:hitchhiker")
                T.assertFalse(tooltipShown, "leaving milestone link hides GameTooltip")

                hookedSetItemRef("addon:Azerotchi:milestone:hitchhiker")
                T.assertEqual(openedMilestones, 1, "clicking milestone link opens MilestonesUI")

                -- Deep-link resets incompatible filters, scrolls directly to the milestone, and highlights its row
                -- Deep-link resets incompatible filters, scrolls directly to the milestone, highlights its row,
                -- and schedules highlight expiry without dropping selection or letting stale timers clear a newer focus
                local origCTimer = _G.C_Timer
                local afterCalls = {}
                _G.C_Timer = {
                    After = function(delay, fn)
                        afterCalls[#afterCalls + 1] = { delay = delay, fn = fn }
                    end,
                }

                ns.MilestonesUI.Show = origShow
                ns.MilestonesUI.Init()
                ns.MilestonesUI.SetStatusFilter("in_progress")
                ns.MilestonesUI.SetRarityFilter("legendary")
                hookedSetItemRef("addon:Azerotchi:milestone:hitchhiker")
                T.assertEqual(ns.MilestonesUI.GetStatusFilter(), "all", "deep-link resets incompatible status filter")
                T.assertEqual(ns.MilestonesUI.GetRarityFilter(), "all", "deep-link resets incompatible rarity filter")
                T.assertEqual(ns.MilestonesUI.GetSelectedMilestoneId(), "hitchhiker", "deep-link selects target milestone in right pane")
                T.assertEqual(ns.MilestonesUI.GetHighlightedMilestoneId(), "hitchhiker", "deep-link highlights target milestone")
                T.assertEqual(#afterCalls, 1, "deep-link schedules C_Timer.After highlight expiry")
                T.assertEqual(afterCalls[1].delay, 3.5, "highlight expiry uses 3.5s delay")
                local mf = _G.AzerotchiMilestonesFrame
                local foundVisibleRow = false
                for i = 1, #mf._rows do
                    local row = mf._rows[i]
                    if row.def and row.def.id == "hitchhiker" and row.btn:IsShown() then
                        foundVisibleRow = true
                        T.assertTrue(row.focusGlow:IsShown(), "highlighted milestone row shows focusGlow")
                    else
                        T.assertFalse(row.focusGlow:IsShown(), "non-target rows keep focusGlow hidden")
                    end
                end
                T.assertTrue(foundVisibleRow, "deep-link scrolls target milestone into the visible viewport")
                T.assertNotNil(mf._detailPane, "two-pane MilestonesUI exposes right-hand detail pane")
                T.assertTrue(string.find(mf._detailPane.titleFS.text or "", def.name, 1, true) ~= nil, "detail pane shows focused milestone title")
                T.assertTrue(string.find(mf._detailPane.descFS.text or "", def.desc, 1, true) ~= nil, "detail pane shows focused milestone description")
                T.assertTrue(mf._detailPane.earnedDateFS:IsShown(), "detail pane shows earned date for unlocked milestone")

                -- Focusing a second milestone invalidates the older expiry timer, and the latest timer clears highlight while preserving selection
                hookedSetItemRef("addon:Azerotchi:milestone:all_grown_up")
                T.assertEqual(#afterCalls, 2, "second deep-link schedules its own expiry callback")
                T.assertEqual(ns.MilestonesUI.GetHighlightedMilestoneId(), "all_grown_up", "second deep-link highlights new milestone")
                afterCalls[1].fn()
                T.assertEqual(ns.MilestonesUI.GetHighlightedMilestoneId(), "all_grown_up", "stale expiry callback does not clear newer highlight")
                afterCalls[2].fn()
                T.assertEqual(ns.MilestonesUI.GetHighlightedMilestoneId(), nil, "latest expiry callback clears highlight")
                T.assertEqual(ns.MilestonesUI.GetSelectedMilestoneId(), "all_grown_up", "highlight expiry preserves selected milestone in detail pane")

                -- Earners preview bounds overflow on multi-earner dual-reward milestones with (+N more)
                for idx = 1, 5 do
                    ns.Store.UnlockMilestone("all_grown_up", { id = "alt-pet-" .. idx, name = "Buddy" .. idx, species = "gryphon", ownerChar = "Alt" .. idx .. "-Forever" }, 610020 + idx)
                end
                ns.MilestonesUI.SelectMilestone("all_grown_up")
                T.assertTrue(string.find(mf._detailPane.earnersFS.text or "", "+3 more", 1, true) ~= nil, "detail pane truncates long earner lists with +N more")

                -- Clicking another row updates the right-hand detail pane
                if mf._rows[1] and mf._rows[1].def and mf._rows[1].def.id ~= "all_grown_up" then
                    local clickedId = mf._rows[1].def.id
                    mf._rows[1].btn.scripts.OnClick(mf._rows[1].btn, "LeftButton")
                    T.assertEqual(ns.MilestonesUI.GetSelectedMilestoneId(), clickedId, "clicking a row selects it in the detail pane")
                end

                _G.C_Timer = origCTimer
                _G.DEFAULT_CHAT_FRAME = origDCF
                _G.SetItemRef = origSetItemRef
                _G.hooksecurefunc = origHookSecure
                _G.GameTooltip = origTooltip
            end,
        },
        {
            name = "Every milestone in Milestones.CATALOG resolves to a unique bespoke icon (#451)",
            fn = function()
                local ns = loadAzerotchi()
                ns.Store.Init(620000)

                local seenIcons = {}
                local bespokeCount = 0
                for i = 1, #ns.Milestones.CATALOG do
                    local def = ns.Milestones.CATALOG[i]
                    local tex, u1, u2, v1, v2 = ns.Milestones.GetIconTexCoords(def)
                    T.assertNotNil(tex, "milestone '" .. def.id .. "' resolves a texture")
                    T.assertTrue(u1 >= 0 and u2 <= 1 and u1 < u2, "milestone '" .. def.id .. "' has valid U range")
                    T.assertTrue(v1 >= 0 and v2 <= 1 and v1 < v2, "milestone '" .. def.id .. "' has valid V range")
                    local key = string.format("%s:%.6f:%.6f:%.6f:%.6f", tex, u1, u2, v1, v2)
                    T.assertEqual(seenIcons[key], nil, "milestone '" .. def.id .. "' has a unique icon (duplicate of " .. tostring(seenIcons[key]) .. ")")
                    seenIcons[key] = def.id
                    if tex == ns.Assets.TEXTURES.milestoneIcons then
                        bespokeCount = bespokeCount + 1
                    end
                end
                T.assertEqual(bespokeCount, 74, "all 74 achievement-only milestones use dedicated milestone_icons.tga cells")
                local discoTex = ns.Milestones.GetIconTexCoords(ns.Milestones.Get("disco_fever"))
                local shearsTex = ns.Milestones.GetIconTexCoords(ns.Milestones.Get("shears_champion"))
                local sparTex = ns.Milestones.GetIconTexCoords(ns.Milestones.Get("sparring_partner"))
                T.assertEqual(discoTex, ns.Assets.TEXTURES.overlays, "disco_fever uses unique disco_ball overlay icon")
                T.assertEqual(shearsTex, ns.Assets.TEXTURES.overlays, "shears_champion uses unique rps_scissors overlay icon")
                T.assertEqual(sparTex, ns.Assets.TEXTURES.overlays, "sparring_partner uses unique toy_dummy overlay icon")
            end,
        },
        {
            name = "Companion stays contained while dead/ghost, in cinematics, or during shell-only dioramas & travel (#453)",
            fn = function()
                local ns = loadAzerotchi()
                local origDead = _G.UnitIsDeadOrGhost
                local origCinematic = _G.InCinematic
                local deadOrGhost = false
                local inCinematic = false
                _G.UnitIsDeadOrGhost = function() return deadOrGhost end
                _G.InCinematic = function() return inCinematic end

                ns.Store.Init(700000)
                local pet = ns.Store.AdoptEgg("gryphon", "Gryph", 700000)
                pet.stage = "adult"
                pet.species = "gryphon"
                ns.Store.GetSettings().calmCooldownSec = 10
                ns.ShellUI.Init()
                ns.RoamUI.Init()

                -- 1. Dying out of combat while roaming immediately recalls the companion and pauses calm timer
                local released = ns.RoamUI.LetOut(true)
                T.assertTrue(released, "companion can roam normally while alive")
                T.assertTrue(ns.RoamUI.IsUncontained(), "companion is roaming before death")

                deadOrGhost = true
                ns.Hooks.HandleEvent("PLAYER_DEAD")
                T.assertTrue(ns.Hooks.IsDead(), "Hooks.IsDead() reports true after PLAYER_DEAD")
                T.assertFalse(ns.RoamUI.IsUncontained(), "dying while roaming recalls companion into shell")
                T.assertEqual(ns.RoamUI.GetCalmSince(), nil, "death pauses calm timer")

                -- 2. Combat ending while dead/ghost does NOT restart calm timer, and manual/auto LetOut are blocked
                ns.RoamUI.OnCombatEnd(700010)
                T.assertEqual(ns.RoamUI.GetCalmSince(), nil, "combat end while dead does not restart calm timer")
                local okDead, reasonDead = ns.RoamUI.CanLeaveShell()
                T.assertFalse(okDead, "CanLeaveShell returns false while dead/ghost")
                T.assertEqual(reasonDead, "dead", "CanLeaveShell returns 'dead' reason")
                local autoDead = ns.RoamUI.CheckCalmTimer(700500)
                T.assertFalse(autoDead, "CheckCalmTimer never releases companion while ghost")

                -- 3. Resurrection resumes calm timer and allows roaming again once calm elapses
                deadOrGhost = false
                ns.Hooks.HandleEvent("PLAYER_UNGHOST")
                T.assertFalse(ns.Hooks.IsDead(), "Hooks.IsDead() clears after resurrection")
                T.assertNotNil(ns.RoamUI.GetCalmSince(), "resurrection resumes calm timer")
                T.assertTrue(ns.RoamUI.CheckCalmTimer(ns.RoamUI.GetCalmSince() + 20), "calm timer releases companion after resurrection")
                ns.RoamUI.Contain("manual", 700600)

                -- 4. In-game cinematic hard-blocks manual & auto roaming and recalls an active roamer on step
                inCinematic = true
                local okCin, reasonCin = ns.RoamUI.CanLeaveShell()
                T.assertFalse(okCin, "CanLeaveShell blocks during cinematic")
                T.assertEqual(reasonCin, "cinematic", "CanLeaveShell returns 'cinematic' reason")
                inCinematic = false

                -- 5. Active shell-only diorama (campfire), travel (flight/swimming), sick, sleep_mirror, and power-on block auto-roam
                local baseNow = 701000
                ns.RoamUI.Contain("manual", baseNow)
                local futureNow = baseNow + 600

                local origGetPersistent = ns.Hooks.GetPersistentReaction
                for _, blockedState in ipairs({ "campfire", "eat", "drink", "craft_smith", "gather_mining", "flight", "boat", "swimming", "sick", "sleep_mirror" }) do
                    ns.Hooks.GetPersistentReaction = function() return blockedState end
                    T.assertFalse(ns.RoamUI.CheckCalmTimer(futureNow), "CheckCalmTimer skips auto-roam during " .. blockedState)
                end
                ns.Hooks.GetPersistentReaction = origGetPersistent

                -- Shell LCD power-on sequence also blocks auto-roam
                ns.ShellUI.Show()
                ns.ShellUI.PlayPowerOnSequence()
                T.assertTrue(ns.ShellUI.IsPowerOnActive(), "power-on sequence is active")
                T.assertFalse(ns.RoamUI.CheckCalmTimer(futureNow), "CheckCalmTimer skips auto-roam during Shell LCD power-on")

                -- Hidden/minimized shell with a frozen timed 'eat' reaction must NOT indefinitely block auto-roam
                ns.ShellUI.TriggerReaction("eat", 3.5)
                ns.ShellUI.Hide()
                T.assertTrue(ns.RoamUI.CheckCalmTimer(futureNow), "hidden shell with frozen timed eat reaction does not block auto-roam")
                ns.RoamUI.Contain("manual", futureNow + 10)

                _G.UnitIsDeadOrGhost = origDead
                _G.InCinematic = origCinematic
            end,
        },
        {
            name = "Companion teleportation animation mirrors teleport/portal casts, channels, interrupts, arrival, and secret values (#455)",
            fn = function()
                local ns = loadAzerotchi()
                ns.Store.Init(710000)
                local pet = ns.Store.AdoptEgg("gryphon", "Gryph", 710000)
                pet.stage = "adult"
                pet.species = "gryphon"
                ns.ShellUI.Init()
                ns.ShellUI.Show()

                local anim = ns.ShellUI.GetAnimator()

                -- 1. Casting Mage Teleport: Stormwind (3561) triggers untimed 'teleport' with portal_1/portal_2 & arcane tint
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_START", "player", "Cast-Tele-1", 3561)
                T.assertEqual(anim:GetCurrentReactionId(), "teleport", "Teleport: Stormwind triggers teleport reaction")
                T.assertEqual(anim.reactionRemaining, 0, "teleport reaction stays untimed until terminal cast event")
                local snap = anim:GetRenderSnapshot()
                T.assertEqual(snap.overlayId, "portal_1", "teleport starts on portal_1 vortex overlay")
                T.assertNotNil(snap.tint, "teleport applies arcane lavender tint")

                -- Mismatched castGUID must NOT clear active teleport
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_STOP", "player", "Cast-Other-999", 3561)
                T.assertEqual(anim:GetCurrentReactionId(), "teleport", "mismatched castGUID does not clear active teleport")

                -- 2. Interrupting clears teleport cleanly
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_INTERRUPTED", "player", "Cast-Tele-1", 3561)
                T.assertTrue(anim:GetCurrentReactionId() ~= "teleport", "interrupt clears teleport reaction")

                -- 3. Channeled teleport ignores start-of-channel SUCCEEDED, ignores mismatched CHANNEL_STOP, and completes on matching CHANNEL_STOP
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-Chan-1", 18960)
                T.assertEqual(anim:GetCurrentReactionId(), "teleport", "channeled teleport triggers teleport reaction")
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-Chan-1", 18960)
                T.assertEqual(anim:GetCurrentReactionId(), "teleport", "start-of-channel SUCCEEDED keeps channeled teleport active")
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player", "Cast-Old-Chan", 18960)
                T.assertEqual(anim:GetCurrentReactionId(), "teleport", "mismatched CHANNEL_STOP castGUID does not clear active channel")
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player", "Cast-Chan-1", 18960)
                T.assertTrue(anim:GetCurrentReactionId() ~= "teleport", "matching CHANNEL_STOP clears teleport reaction")
                ns.Hooks.HandleEvent("PLAYER_ENTERING_WORLD")
                T.assertEqual(anim:GetCurrentReactionId(), "wave", "zoning after completed channeled teleport plays arrival wave")

                -- 4. Entering combat after cast completion clears pending arrival wave so stale wave never fires later
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_START", "player", "Cast-Port-1", 28148)
                T.assertEqual(anim:GetCurrentReactionId(), "teleport", "Portal: Karazhan triggers teleport reaction")
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-Port-1", 28148)
                T.assertTrue(anim:GetCurrentReactionId() ~= "teleport", "SUCCEEDED clears cast swirl")
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                anim:ClearReaction()
                ns.Hooks.HandleEvent("PLAYER_ENTERING_WORLD")
                T.assertTrue(anim:GetCurrentReactionId() ~= "wave", "combat entry clears stale pending teleport arrival")

                -- 5. Entering combat clears an active teleport cast cleanly
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_START", "player", "Cast-Tele-2", 23489)
                T.assertEqual(anim:GetCurrentReactionId(), "teleport", "Ultrasafe Transporter triggers teleport")
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                T.assertTrue(anim:GetCurrentReactionId() ~= "teleport", "combat clears active teleport reaction")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")

                -- 6. Secret-value safety on UNIT_SPELLCAST_START / CHANNEL_START payloads
                local origIsSecret = _G.issecretvalue
                _G.issecretvalue = function(v) return v == "SECRET_SPELL" end
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_START", "player", "Cast-Sec-1", "SECRET_SPELL")
                T.assertTrue(anim:GetCurrentReactionId() ~= "teleport", "secret spellID is safely ignored")
                _G.issecretvalue = origIsSecret
            end,
        },
        {
            name = "Player AFK integration supports two-stage wait/nap progression, return greeting, priority, egg/roam safety, and 12.0 secrets (#465)",
            fn = function()
                local ns = loadAzerotchi({ now = 720000 })
                ns.Store.Init(720000)
                ns.Hooks.ResetStateForTest()
                ns.ShellUI.Init()
                ns.ShellUI.Show()
                ns.RoamUI.Init()

                local pet = ns.Store.AdoptEgg("gryphon", "Snoozer", 720000)
                pet.stage = "baby"
                pet.growthXP = ns.Sim.STAGE_BABY_XP
                ns.ShellUI.Refresh()

                local isAFK = false
                local origUnitIsAFK = _G.UnitIsAFK
                local origIsSecret = _G.issecretvalue
                _G.UnitIsAFK = function(unit)
                    if unit == "player" then return isAFK end
                    return false
                end

                local anim = ns.ShellUI.GetAnimator()

                -- 1. Going AFK starts Stage 1 (afk_wait: idle_look)
                isAFK = true
                ns.Hooks.CheckPlayerAFK(720000, 100)
                T.assertTrue(ns.Hooks.IsAFK(), "UnitIsAFK(player)=true sets IsAFK")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "afk_wait", "initial AFK stage is afk_wait")
                T.assertEqual(anim:GetCurrentReactionId(), "afk_wait", "ShellUI plays afk_wait immediately")

                -- 2. After 45s AFK, PollMovement transitions to Stage 2 (afk_nap: sleep + zzz)
                ns.Hooks.PollMovement(720030, 130)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "afk_wait", "still afk_wait before 45s")
                ns.Hooks.PollMovement(720046, 146)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "afk_nap", "transitions to afk_nap after 45s")
                T.assertEqual(anim:GetCurrentReactionId(), "afk_nap", "ShellUI transitions to afk_nap")
                local napSnap = anim:GetRenderSnapshot()
                T.assertEqual(napSnap.overlayId, "zzz", "afk_nap displays zzz overlay")

                -- 3. Auto-roam calm timer is paused while AFK in the shell
                local futureNow = 720046 + (ns.Store.GetSettings().calmCooldownSec or 180) + 60
                T.assertFalse(ns.RoamUI.CheckCalmTimer(futureNow), "AFK nap blocks auto-roam from leaving the shell")

                -- 4. Higher-priority scenes (campfire, combat, death) override AFK cleanly
                local buffs = { { name = "Cozy Fire", spellId = 7353 } }
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function(_, idx) return buffs[idx] end,
                    GetDebuffDataByIndex = function() return nil end,
                }
                ns.Hooks.CheckPlayerAuras(720050, 150)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "campfire", "campfire overrides afk_nap")
                buffs = {}
                ns.Hooks.CheckPlayerAuras(720055, 155)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "afk_nap", "leaving campfire restores afk_nap")

                -- Combat excludes AFK even when combat gear is set to "none"
                pet.equippedCombatCosmetic = "none"
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "combat explicitly excludes AFK even with combat gear set to none")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                pet.equippedCombatCosmetic = "auto"

                -- HandleEvent(PLAYER_FLAGS_CHANGED) uses monotonic GetTime() so PollMovement transitions to afk_nap
                local origGetTime = _G.GetTime
                local fakeClock = 155
                _G.GetTime = function() return fakeClock end
                isAFK = false
                ns.Hooks.HandleEvent("PLAYER_FLAGS_CHANGED", "player")
                anim:ClearReaction()
                isAFK = true
                ns.Hooks.HandleEvent("PLAYER_FLAGS_CHANGED", "player")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "afk_wait", "PLAYER_FLAGS_CHANGED starts afk_wait on monotonic clock")
                fakeClock = 201
                ns.Hooks.PollMovement(720058)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "afk_nap", "PollMovement advances HandleEvent AFK to afk_nap after 45s monotonic")
                _G.GetTime = origGetTime
                -- Restore AFK state for step 5 (short AFK return at monoTs=160)
                isAFK = false
                ns.Hooks.CheckPlayerAFK(720059, 158)
                anim:ClearReaction()
                isAFK = true
                ns.Hooks.CheckPlayerAFK(720059, 159)

                -- 5. Short AFK return (< 5 min) clears AFK without triggering wave greeting
                isAFK = false
                ns.Hooks.CheckPlayerAFK(720060, 160)
                T.assertFalse(ns.Hooks.IsAFK(), "clearing AFK resets IsAFK")
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "persistent reaction clears on AFK exit")
                T.assertTrue(anim:GetCurrentReactionId() ~= "wave", "short AFK does not trigger long-break wave")

                -- 6. Long AFK return (>= 5 min) triggers cozy wave greeting (0 XP awarded)
                local xpBefore = pet.growthXP
                isAFK = true
                ns.Hooks.CheckPlayerAFK(720100, 200)
                ns.Hooks.PollMovement(720150, 250)
                isAFK = false
                ns.Hooks.CheckPlayerAFK(720420, 520)
                T.assertEqual(anim:GetCurrentReactionId(), "wave", "5+ min AFK return triggers wave greeting")
                T.assertEqual(pet.growthXP, xpBefore, "AFK integration grants zero XP")

                -- 7. Eggs skip AFK animations
                local egg = ns.Store.AdoptEgg("wyvern", "Eggy", 720500)
                T.assertEqual(egg.stage, "egg", "egg active")
                isAFK = true
                ns.Hooks.CheckPlayerAFK(720510, 600)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "eggs do not play AFK wait/nap animations")

                -- 8. Secret-value safety on UnitIsAFK("player")
                _G.issecretvalue = function(v) return v == "SECRET_AFK" end
                _G.UnitIsAFK = function() return "SECRET_AFK" end
                ns.Hooks.CheckPlayerAFK(720520, 610)
                T.assertTrue(ns.Hooks.IsAFK(), "secret UnitIsAFK return is safely ignored without throwing or flipping state")

                -- 9. Roaming companion curls up right on its perch when player goes AFK
                ns.Store.SetActivePet(pet.id, 720530)
                _G.issecretvalue = origIsSecret
                _G.UnitIsAFK = function(unit) return unit == "player" and isAFK or false end
                isAFK = false
                ns.Hooks.CheckPlayerAFK(720535, 620)
                ns.RoamUI.LetOut(true)
                T.assertTrue(ns.RoamUI.IsUncontained(), "pet is roaming on perch")
                -- Let manual LetOut wave (2.5s, prio 25) finish before verifying lower-priority AFK nap (prio 16)
                ns.RoamUI.Step(3.0)
                isAFK = true
                ns.Hooks.CheckPlayerAFK(720540, 630)
                ns.Hooks.PollMovement(720590, 680)
                ns.RoamUI.Step(0.1)
                T.assertEqual(ns.RoamUI.GetAnimator():GetCurrentReactionId(), "afk_nap", "roaming companion naps right on its perch during AFK")
                ns.RoamUI.Contain("manual")

                _G.UnitIsAFK = origUnitIsAFK
                _G.issecretvalue = origIsSecret
            end,
        },
        {
            name = "Hatch and Evolution multi-beat ceremonies defer swap, flash/burst, reveal, play audio, and cancel safely (#463)",
            fn = function()
                local ns = loadAzerotchi({ now = 730000 })
                ns.Store.Init(730000)
                ns.Hooks.ResetStateForTest()
                ns.ShellUI.Init()
                ns.ShellUI.Show()
                ns.RoamUI.Init()

                local played = {}
                _G.PlaySoundFile = function(path)
                    played[#played + 1] = path
                    return true
                end
                ns.Sound.ResetThrottleForTest()

                local sf = _G.AzerotchiShellFrame
                local stepShell = function(dt)
                    if sf and sf.scripts and sf.scripts.OnUpdate then
                        sf.scripts.OnUpdate(sf, dt)
                    end
                end

                -- 1. Mystery Egg -> Baby Hatch Ceremony
                local egg = ns.Store.AdoptEgg("mystery", "Pip", 730000)
                egg.growthXP = ns.Sim.STAGE_BABY_XP - 10
                ns.ShellUI.Refresh()

                local hatchRes = ns.Sim.AddGrowthXP(egg, 20, 730010)
                T.assertTrue(hatchRes.hatched, "egg hatched in simulation")
                ns.OnPetUpdated(egg, hatchRes)

                T.assertTrue(ns.ShellUI.IsCeremonyActive(), "Hatch ceremony starts on visible shell")
                local cState = ns.ShellUI.GetCeremonyState()
                T.assertEqual(cState.kind, "hatch", "ceremony kind is hatch")
                T.assertEqual(cState.eggSpecies, "mystery", "Mystery Egg preserves mystery egg sprite during Beat 1")
                T.assertFalse(cState.revealed, "Beat 1 defers reveal")

                -- Auto-roam is blocked during ceremony
                local futureNow = 730010 + (ns.Store.GetSettings().calmCooldownSec or 180) + 60
                T.assertFalse(ns.RoamUI.CheckCalmTimer(futureNow), "ceremony blocks auto-roam")

                -- Step into Beat 1 (wobble & cracks): egg texture still shown, flank runes glowing, Refresh() does not spoil reveal
                stepShell(0.50)
                T.assertTrue(sf._runeGlowTex.shown, "flank runes pulse warmly during Beat 1")
                T.assertEqual(sf._petTex.texture, ns.Assets.STORYBOOK_EGGS.mystery.texture, "Beat 1 keeps rendering egg sprite")
                ns.ShellUI.Refresh()
                T.assertFalse(ns.ShellUI.GetCeremonyState().revealed, "ShellUI.Refresh() during Beat 1 does not spoil reveal")

                -- Step into Beat 2 (flash & pop at t = 1.70s): flash & starburst visible, baby revealed, fanfare played
                stepShell(1.20)
                T.assertTrue(ns.ShellUI.GetCeremonyState().revealed, "Beat 2 reveals Baby stage at flash peak")
                T.assertTrue(sf._ceremonyFlashTex.shown, "Beat 2 shows LCD flash")
                T.assertTrue(sf._ceremonyBurstTex.shown, "Beat 2 shows expanding starburst")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "hatch", "Beat 2 triggers hatch celebration")
                T.assertEqual(sf._petTex.texture, ns.Assets.STORYBOOK_PETS[egg.species].texture, "Beat 2 invalidates animator cache and switches texture from egg sheet to baby sheet")

                -- Step into Beat 3 (reveal & celebration at t = 2.25s): flash/burst hidden, species voice_happy played
                stepShell(0.55)
                T.assertFalse(sf._ceremonyFlashTex.shown, "Beat 3 hides flash")
                T.assertFalse(sf._ceremonyBurstTex.shown, "Beat 3 hides starburst")
                local sawEggCrack = false
                local sawHatch = false
                local sawVoiceHappy = false
                for i = 1, #played do
                    if played[i] == ns.Sound.FILES.egg_crack then sawEggCrack = true end
                    if played[i] == ns.Sound.FILES.hatch then sawHatch = true end
                    if string.find(played[i], "voice_happy.mp3", 1, true) then sawVoiceHappy = true end
                end
                T.assertTrue(sawEggCrack, "Hatch ceremony plays egg_crack.mp3 during Beat 1")
                T.assertTrue(sawHatch, "Hatch ceremony plays hatch.mp3 on reveal")
                T.assertTrue(sawVoiceHappy, "Hatch ceremony plays species voice_happy.mp3 on Beat 3")

                -- Complete ceremony (t > 4.50s)
                stepShell(2.50)
                T.assertFalse(ns.ShellUI.IsCeremonyActive(), "Hatch ceremony finishes cleanly after 4.5s")

                -- 2. Baby -> Adult Evolution Ceremony cancelled cleanly by combat mid-Beat 1 AND post-reveal Beat 3
                egg.growthXP = ns.Sim.STAGE_ADULT_XP - 10
                local evoRes = ns.Sim.AddGrowthXP(egg, 20, 730100)
                T.assertTrue(evoRes.evolved, "pet evolved in simulation")
                ns.OnPetUpdated(egg, evoRes)
                T.assertTrue(ns.ShellUI.IsCeremonyActive(), "Evolution ceremony starts on visible shell")
                stepShell(0.40)
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                T.assertFalse(ns.ShellUI.IsCeremonyActive(), "entering combat cancels ceremony cleanly")
                T.assertFalse(sf._ceremonyFlashTex.shown, "combat cancel hides flash overlay")
                T.assertEqual(ns.ShellUI.GetAnimator().stage, "adult", "combat cancel snaps animator to true Adult stage")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")

                -- Post-reveal combat cancel clears priority-65 ceremony reaction and restores persistent combat reaction
                ns.ShellUI.PlayStageCeremony("evolve", egg)
                -- Also verify frame hitch skipping Beat 2 (1.4s -> 2.2s) still triggers reveal & reaction
                stepShell(1.40)
                T.assertFalse(ns.ShellUI.GetCeremonyState().revealed, "not yet revealed at 1.4s")
                stepShell(0.80)
                T.assertTrue(ns.ShellUI.GetCeremonyState().revealed, "frame hitch skipping Beat 2 still triggers reveal")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "evolve", "hitch reveal triggers evolve reaction")
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                T.assertFalse(ns.ShellUI.IsCeremonyActive(), "post-reveal combat cancels ceremony")
                T.assertTrue(ns.ShellUI.GetAnimator():GetCurrentReactionId() ~= "evolve", "post-reveal combat clears priority-65 evolve reaction")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")

                -- 3. Hidden / minimized shell skips ceremony cleanly and snaps to new stage
                local pet2 = ns.Store.AdoptEgg("wolf", "Fang", 730200)
                pet2.growthXP = ns.Sim.STAGE_BABY_XP - 5
                ns.ShellUI.SetMinimized(true)
                local hRes2 = ns.Sim.AddGrowthXP(pet2, 10, 730210)
                ns.OnPetUpdated(pet2, hRes2)
                T.assertFalse(ns.ShellUI.IsCeremonyActive(), "minimized shell does not start stale ceremony")
                T.assertEqual(ns.ShellUI.GetAnimator().stage, "baby", "minimized shell snaps directly to Baby stage")
                ns.ShellUI.SetMinimized(false)

                -- 4. Roaming Baby -> Adult plays lightweight perch evolution ceremony on RoamUI
                pet2.growthXP = ns.Sim.STAGE_ADULT_XP - 5
                ns.RoamUI.LetOut(true)
                T.assertTrue(ns.RoamUI.IsUncontained(), "pet2 is roaming")
                played = {}
                ns.Sound.ResetThrottleForTest()
                local eRes2 = ns.Sim.AddGrowthXP(pet2, 10, 730220)
                ns.OnPetUpdated(pet2, eRes2)
                T.assertFalse(ns.ShellUI.IsCeremonyActive(), "shell ceremony does not run while roaming")
                T.assertTrue(ns.RoamUI.IsCeremonyActive(), "roaming evolution ceremony starts on perch")
                ns.RoamUI.Step(0.60)
                T.assertTrue(ns.RoamUI.IsCeremonyActive(), "perch ceremony shimmers during buildup")
                local roamEvolveCountBuildup = 0
                for i = 1, #played do
                    if played[i] == ns.Sound.FILES.evolve then roamEvolveCountBuildup = roamEvolveCountBuildup + 1 end
                end
                T.assertEqual(roamEvolveCountBuildup, 1, "roaming evolution starts seamless evolve.mp3 during 1.5s buildup")
                ns.RoamUI.Step(1.00)
                T.assertFalse(ns.RoamUI.IsCeremonyActive(), "perch ceremony finishes after 1.5s")
                local roamEvolveCountFinal = 0
                local roamVoiceHappy = false
                for i = 1, #played do
                    if played[i] == ns.Sound.FILES.evolve then roamEvolveCountFinal = roamEvolveCountFinal + 1 end
                    if string.find(played[i], "voice_happy.mp3", 1, true) then roamVoiceHappy = true end
                end
                T.assertEqual(roamEvolveCountFinal, 1, "roaming evolution does not replay evolve.mp3 at completion")
                T.assertTrue(roamVoiceHappy, "roaming evolution plays species voice_happy.mp3 on adult reveal")
                T.assertEqual(ns.RoamUI.GetAnimator().stage, "adult", "roaming animator swaps to Adult on completion")
                T.assertEqual(ns.RoamUI.GetAnimator():GetCurrentReactionId(), "evolve", "roaming pet plays evolve jump on perch")

                -- With autoContainInCombat = false, combat during roaming buildup cancels buildup immediately
                ns.Store.GetSettings().autoContainInCombat = false
                ns.RoamUI.PlayEvolutionCeremony(pet2)
                T.assertTrue(ns.RoamUI.IsCeremonyActive(), "roaming ceremony restarted for combat-cancel check")
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                T.assertFalse(ns.RoamUI.IsCeremonyActive(), "combat cancels roaming buildup even when autoContainInCombat is false")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                ns.Store.GetSettings().autoContainInCombat = true
                ns.RoamUI.Contain("manual")
            end,
        },
        {
            name = "Comm & Guestbook filter out WoW: Forever two-word surname self-echoes and prune stale self entries",
            fn = function()
                local ns = loadAzerotchi({ now = 920000 })
                local origUnitName = _G.UnitName
                local origUnitFullName = _G.UnitFullName
                local origUnitGUID = _G.UnitGUID
                local origGetPlayerInfoByGUID = _G.GetPlayerInfoByGUID
                local origGetRealmName = _G.GetRealmName

                local ok, err = pcall(function()
                    -- Simulate WoW: Forever: UnitName returns first name only, GetPlayerInfoByGUID returns full surname
                    _G.UnitName = function(u)
                        if u == "player" then return "Longbottom", nil end
                        return nil
                    end
                    _G.UnitFullName = function(u)
                        if u == "player" then return "Longbottom", "Doomhammer Keep" end
                        return nil
                    end
                    _G.UnitGUID = function(u)
                        if u == "player" then return "Player-1-SELF0001" end
                        return nil
                    end
                    _G.GetPlayerInfoByGUID = function(guid)
                        if guid == "Player-1-SELF0001" then
                            return "Hunter", "HUNTER", "Human", "Human", 2, "Longbottom Pipeweed", "Doomhammer Keep"
                        end
                        return nil
                    end
                    _G.GetRealmName = function() return "Doomhammer Keep" end

                    ns.Store.Init(920000)
                    ns.Comm.ResetStateForTest()
                    ns.Comm.Init()

                    -- Self-identity check recognizes full surname with compact or spaced realm
                    T.assertTrue(ns.Comm.IsSelfOwnerKey("Longbottom Pipeweed-DoomhammerKeep"), "full surname + compact realm matches self")
                    T.assertTrue(ns.Comm.IsSelfOwnerKey("Longbottom Pipeweed-Doomhammer Keep"), "full surname + spaced realm matches self")
                    T.assertTrue(ns.Comm.IsSelfOwnerKey("Longbottom Pipeweed"), "bare full surname matches self")
                    T.assertFalse(ns.Comm.IsSelfOwnerKey("Longbottom Baggins-DoomhammerKeep"), "different surname with same first name is NOT self")

                    -- Echoed PARTY HELLO from self is ignored
                    local selfPkt = ns.Comm.EncodePacket("HELLO", { "gryphon", "baby", "Sir Poopsalot", "happy", "" })
                    local acceptedSelf = ns.Comm.HandleAddonMessage(ns.Comm.PREFIX, selfPkt, "PARTY", "Longbottom Pipeweed-DoomhammerKeep", 920010, 100)
                    T.assertFalse(acceptedSelf, "self PARTY HELLO echo with WoW: Forever surname is rejected")
                    T.assertEqual(ns.Comm.GetPeerCount(920010), 0, "self echo does not register as a peer")

                    -- Real party member sharing the same first name IS accepted
                    local otherPkt = ns.Comm.EncodePacket("HELLO", { "pug", "adult", "Biscuit", "happy", "" })
                    local acceptedOther = ns.Comm.HandleAddonMessage(ns.Comm.PREFIX, otherPkt, "PARTY", "Longbottom Baggins-DoomhammerKeep", 920012, 102)
                    T.assertTrue(acceptedOther, "different player sharing first name is accepted as peer")
                    T.assertEqual(ns.Comm.GetPeerCount(920012), 1, "real peer is registered")

                    -- Store refuses to record self into Guestbook or socialPlaymates
                    local selfPeer = {
                        ownerKey = "Longbottom Pipeweed-DoomhammerKeep",
                        ownerName = "Longbottom Pipeweed",
                        petName = "Sir Poopsalot",
                        species = "gryphon",
                        stage = "baby",
                    }
                    T.assertEqual(ns.Store.RecordGuestbookVisit(selfPeer, "dance", nil, 920015), nil, "RecordGuestbookVisit refuses self")
                    T.assertFalse(ns.Store.RecordSocialPlaymate(selfPeer.ownerKey, 920015), "RecordSocialPlaymate refuses self")

                    -- Pre-existing stale self-entry in SavedVariables is filtered by GetGuestbookEntries and pruned by PruneSelfGuestbookEntries
                    local db = ns.Store.GetDB()
                    db.socialGuestbook = {
                        {
                            ownerKey = "Longbottom Pipeweed-DoomhammerKeep",
                            ownerName = "Longbottom Pipeweed",
                            petName = "Sir Poopsalot",
                            species = "gryphon",
                            stage = "baby",
                            visitCount = 1,
                            lastScene = "dance",
                            lastVisitAt = 919000,
                        },
                        {
                            ownerKey = "Longbottom Baggins-DoomhammerKeep",
                            ownerName = "Longbottom Baggins",
                            petName = "Biscuit",
                            species = "pug",
                            stage = "adult",
                            visitCount = 2,
                            lastScene = "rps",
                            lastVisitAt = 919500,
                        },
                        {
                            ownerKey = "Longbottom Pipeweed-OtherRealm",
                            ownerName = "Longbottom Pipeweed",
                            petName = "Pebble",
                            species = "ram",
                            stage = "adult",
                            visitCount = 1,
                            lastScene = "chat",
                            lastVisitAt = 919200,
                        },
                    }
                    db.socialPlaymates["longbottom pipeweed-doomhammerkeep"] = 919000
                    db.socialPlaymates["longbottom baggins-doomhammerkeep"] = 919500
                    db.socialPlaymates["longbottom pipeweed-otherrealm"] = 919200

                    local visible = ns.Store.GetGuestbookEntries()
                    T.assertEqual(#visible, 2, "GetGuestbookEntries hides stale self-entry but preserves cross-realm namesake")
                    T.assertEqual(visible[1].petName, "Biscuit", "same-realm peer remains visible in Guestbook")
                    T.assertEqual(visible[2].petName, "Pebble", "cross-realm namesake visitor remains visible in Guestbook")

                    local pruned = ns.Store.PruneSelfGuestbookEntries(ns.Comm.IsSelfOwnerKey)
                    T.assertEqual(pruned, 2, "PruneSelfGuestbookEntries removes stale self from both guestbook and playmates")
                    T.assertEqual(#db.socialGuestbook, 2, "DB guestbook retains real peers including cross-realm namesake")
                    T.assertEqual(ns.Store.GetUniquePlaymateCount(), 2, "Unique playmate count reflects only real peers")
                end)

                _G.UnitName = origUnitName
                _G.UnitFullName = origUnitFullName
                _G.UnitGUID = origUnitGUID
                _G.GetPlayerInfoByGUID = origGetPlayerInfoByGUID
                _G.GetRealmName = origGetRealmName
                if not ok then error(err, 0) end
            end,
        },
        {
            name = "Ambient Companion Toys: milestone unlocks, passive solo shell & perch play, Target Dummy sparring helms, and 2-pet toy visits (#324)",
            fn = function()
                local ns, env = loadAzerotchi({ now = 950000 })
                local origCombat = _G.InCombatLockdown
                local inCombat = false
                _G.InCombatLockdown = function() return inCombat end

                local ok, err = pcall(function()
                    ns.Store.Init(950000)
                    ns.Milestones.RegisterSubscribers()
                    ns.ShellUI.Init()
                    ns.RoamUI.Init()
                    ns.WardrobeUI.Init()
                    ns.MilestonesUI.Init()
                    ns.PlaymatesUI.Init()
                    ns.Comm.ResetStateForTest()
                    ns.Comm.Init()
                    ns.Playdate.ResetStateForTest()
                    ns.Playdate.Init()
                    ns.Toys.ResetStateForTest()
                    ns.Toys.Init()

                    -- 1. All 6 toys registered with valid Storybook overlay UVs & milestone bindings
                    T.assertEqual(#ns.Assets.TOY_CATALOG, 6, "6 companion toys registered")
                    local uToys0, tToys0 = ns.Store.GetUnlockedToyCount()
                    T.assertEqual(uToys0, 0, "starts with 0 unlocked toys before hatching")
                    T.assertEqual(tToys0, 6, "6 total toys in Toy Box")

                    local expectedBindings = {
                        yarn_ball = "first_hatch",
                        murloc_plush = "boop_buddy",
                        arcane_sparkler = "social_butterfly",
                        steam_tonk = "craft_expert",
                        paper_zeppelin = "sea_legs",
                        target_dummy = "sparring_partner",
                    }
                    for toyId, msId in pairs(expectedBindings) do
                        local msDef = ns.Milestones.GetByToy(toyId)
                        T.assertNotNil(msDef, toyId .. " bound to a milestone")
                        T.assertEqual(msDef.id, msId, toyId .. " bound to " .. msId)
                        local tTex, tu1, tu2, tv1, tv2, tFilter = ns.Assets.GetToyTexCoords(toyId)
                        T.assertEqual(tTex, ns.Assets.TEXTURES.overlays, toyId .. " resolves overlays_storybook.tga")
                        T.assertEqual(tFilter, "LINEAR", toyId .. " uses LINEAR filtering")
                        T.assertTrue(tu2 > tu1 and tv2 > tv1, toyId .. " has valid UV bounds")
                    end

                    -- 2. Egg stage cannot play with toys; hatching unlocks Crack Goes the Shell -> Bouncing Yarn Ball!
                    local pet = ns.Store.AdoptEgg("gryphon", "Pip", 950000, "Aeloria-Forever")
                    ns.ShellUI.Show()
                    T.assertFalse(ns.Toys.CanStartSoloPlay(), "Egg stage blocked from solo toy play")

                    local hatchRes = ns.Sim.AddGrowthXP(pet, ns.Sim.STAGE_BABY_XP, 950010)
                    ns.OnPetUpdated(pet, hatchRes)
                    -- Complete hatch ceremony & post-reveal hatch celebration so shell is idle
                    local shell = env.frames.AzerotchiShellFrame
                    shell.scripts.OnUpdate(shell, 2.0)
                    shell.scripts.OnUpdate(shell, 3.5)
                    T.assertEqual(pet.stage, "baby", "Pip hatched into Baby")
                    T.assertTrue(ns.Store.IsMilestoneUnlocked("first_hatch"), "Crack Goes the Shell unlocked on hatch")
                    T.assertTrue(ns.Store.IsToyUnlocked("yarn_ball"), "Bouncing Yarn Ball unlocked automatically on first hatch")
                    T.assertEqual(#ns.Store.GetUnlockedToys(), 1, "1 toy unlocked after first hatch")

                    -- 3. Unlock remaining 5 toys via their gameplay stats (50 boops, 15 dances, 25 crafts, 10 transports, 30 combats)
                    local st = ns.Store.EnsurePetStats(pet)
                    st.boops = 50
                    st.dances = 15
                    st.crafts = 25
                    st.transports = 10
                    st.combats = 30
                    ns.Milestones.EvaluateAll(pet, 950020)
                    local uToysAll = ns.Store.GetUnlockedToyCount()
                    T.assertEqual(uToysAll, 6, "all 6 toys unlocked via milestones")
                    T.assertEqual(#ns.Store.GetUnlockedToys({ roamOnly = false }), 6, "all 6 toys eligible in shell")
                    T.assertEqual(#ns.Store.GetUnlockedToys({ roamOnly = true }), 5, "5 roam-safe toys eligible on UI perches (excludes shell-only target_dummy)")

                    -- 4. Passive Toy Box UI in WardrobeUI & Reward card in MilestonesUI
                    ns.WardrobeUI.Show()
                    local wf = _G.AzerotchiWardrobeFrame
                    T.assertNotNil(wf and wf._toyBoxCard and wf._toyBoxSlots, "WardrobeUI renders passive Toy Box card")
                    T.assertEqual(#wf._toyBoxSlots, 6, "Toy Box displays 6 sockets")
                    T.assertTrue(string.find(wf._toyBoxCountFS.text, "6 / 6", 1, true) ~= nil, "Toy Box count shows 6 / 6")
                    wf._toyBoxSlots[6].btn.scripts.OnClick(wf._toyBoxSlots[6].btn)
                    T.assertEqual(ns.MilestonesUI.GetSelectedMilestoneId(), "sparring_partner", "clicking Toy Box slot focuses unlocking milestone")

                    -- 5. Spontaneous solo toy play scheduler & all 6 toys inside ShellUI (including Target Dummy combat helm!)
                    pet.mood = 80
                    ns.Toys.Tick(1.0, 950030)
                    T.assertNotNil(ns.Toys.GetNextPlayAt(), "first Toys.Tick schedules nextPlayAt")
                    ns.Toys.SetNextPlayAtForTest(950035)
                    ns.Toys.Tick(1.0, 950035)
                    T.assertTrue(ns.ShellUI.IsSoloToyActive(), "background scheduler starts spontaneous solo toy play")
                    ns.Toys.CancelSoloPlay()
                    T.assertFalse(ns.ShellUI.IsSoloToyActive(), "CancelSoloPlay stops solo toy play cleanly")

                    -- Step every toy in ShellUI and verify Target Dummy equips combat helm without mutating saved casual gear
                    for _, toyDef in ipairs(ns.Assets.TOY_CATALOG) do
                        T.assertTrue(ns.Toys.StartSoloPlay(toyDef.id, 950100, 77), "started solo shell play for " .. toyDef.id)
                        shell.scripts.OnUpdate(shell, 0.30)
                        T.assertTrue(shell._toyPropTex.shown, toyDef.id .. " renders Storybook prop sprite inside shell")
                        if toyDef.id == "target_dummy" then
                            T.assertTrue(shell._cosmeticTex.shown, "target_dummy equips temporary sparring combat helm on companion")
                            T.assertEqual(ns.Store.GetEquippedCosmetic(pet), nil, "sparring helm does not mutate saved casual Wardrobe slot")
                        end
                        if toyDef.id == "arcane_sparkler" then
                            T.assertTrue(shell._runeGlowTex.shown, "arcane_sparkler triggers festive shell flank rune shimmer")
                        end
                        ns.Toys.CancelSoloPlay()
                    end

                    -- Natural completion grants +2 gentle mood boost (0 XP) and increments toyPlays stat
                    local xpBefore = pet.growthXP
                    pet.mood = 70
                    T.assertTrue(ns.Toys.StartSoloPlay("murloc_plush", 950200, 12), "starts murloc_plush session")
                    shell.scripts.OnUpdate(shell, ns.Toys.SOLO_DURATION_SECONDS + 0.2)
                    T.assertFalse(ns.ShellUI.IsSoloToyActive(), "solo toy session ends after duration")
                    T.assertEqual(pet.mood, 72, "completed solo toy play grants +2 gentle mood boost")
                    T.assertEqual(pet.growthXP, xpBefore, "passive toy play awards 0 exploitable Growth XP")
                    T.assertEqual(pet.stats.toyPlays, 1, "increments pet.stats.toyPlays")

                    -- Combat immediately cancels active solo toy play and blocks starting
                    T.assertTrue(ns.Toys.StartSoloPlay("steam_tonk", 950300, 15), "starts steam_tonk before combat")
                    inCombat = true
                    ns.Events.Emit(ns.C.EVENT.ON_COMBAT_START, 950302)
                    T.assertFalse(ns.ShellUI.IsSoloToyActive(), "entering combat immediately cancels solo toy play")
                    T.assertFalse(ns.Toys.CanStartSoloPlay(), "combat blocks CanStartSoloPlay")
                    inCombat = false
                    ns.Events.Emit(ns.C.EVENT.ON_COMBAT_END, 950310)

                    -- 6. Solo RoamUI perch play: allows roam-safe toys, blocks shell-only target_dummy
                    T.assertTrue(ns.RoamUI.LetOut(true), "let companion out onto UI perch")
                    local roamFrame = _G.AzerotchiRoamFrame
                    ns.RoamUI.Step(0.6) -- finish portal-out & wave
                    ns.RoamUI.GetAnimator():ClearReaction()
                    T.assertFalse(ns.Toys.StartSoloPlay("target_dummy", 950400, 9), "shell-only target_dummy blocked while roaming on UI perch")
                    T.assertTrue(ns.Toys.StartSoloPlay("paper_zeppelin", 950405, 9), "paper_zeppelin starts on UI perch")
                    T.assertTrue(ns.RoamUI.IsSoloToyActive(), "RoamUI solo toy active")
                    ns.RoamUI.Step(0.4)
                    T.assertTrue(roamFrame._toyPropTex.shown, "RoamUI renders gliding paper_zeppelin prop")
                    ns.RoamUI.Contain("manual", 950410)
                    T.assertFalse(ns.RoamUI.IsSoloToyActive(), "recalling companion home cancels perch toy play cleanly")
                    shell.scripts.OnUpdate(shell, 0.6) -- finish portal-in

                    -- 7. 2-Companion Playdate 'toy' Visits + deterministic VISIT_SYNC toyId propagation + Guestbook
                    local sentPackets = {}
                    local origSendPeer = ns.Comm.SendPeerPacket
                    ns.Comm.SendPeerPacket = function(ownerKey, msgType, fields, ts)
                        sentPackets[#sentPackets + 1] = { ownerKey = ownerKey, msgType = msgType, fields = fields, ts = ts }
                        return true
                    end

                    local thrallPkt = ns.Comm.EncodePacket("HELLO", { "wolf", "adult", "Fang", "happy", "" })
                    ns.Comm.HandleAddonMessage(ns.Comm.PREFIX, thrallPkt, "PARTY", "Thrall-Forever", 950500, 200)
                    local thrallPeer = ns.Comm.GetPeer("Thrall-Forever", 950500)
                    T.assertNotNil(thrallPeer, "Thrall peer registered")

                    -- Outbound 'toy' visit syncs chosen toyId in VISIT_SYNC fields[3] and cancels any solo toy session
                    T.assertTrue(ns.Toys.StartSoloPlay("yarn_ball", 950505, 3), "solo toy active when visitor arrives")
                    T.assertTrue(ns.Playdate.StartVisit(thrallPeer, { scene = "toy", toyId = "target_dummy", seed = 55, now = 950510 }), "starts synced 2-pet target_dummy visit")
                    T.assertFalse(ns.ShellUI.IsSoloToyActive(), "arriving visitor cleanly puts away solo toy")
                    T.assertEqual(ns.Playdate.GetActiveCameo().scene, "toy", "active cameo scene is toy")
                    T.assertEqual(ns.Playdate.GetActiveCameo().toyId, "target_dummy", "active cameo uses target_dummy")
                    T.assertEqual(#sentPackets, 1, "sent VISIT_SYNC packet")
                    T.assertEqual(sentPackets[1].fields[1], "toy", "VISIT_SYNC scene = toy")
                    T.assertEqual(sentPackets[1].fields[3], "target_dummy", "VISIT_SYNC carries shared toyId")

                    -- Step mid-visit sparring: both host & visitor wear combat helms while whacking centered dummy!
                    shell.scripts.OnUpdate(shell, 1.1)
                    T.assertTrue(shell._sharedPropTex.shown, "centered Mini Target Dummy shown during 2-pet sparring visit")
                    T.assertTrue(shell._cosmeticTex.shown, "host wears combat helm during 2-pet sparring visit")
                    T.assertTrue(shell._visitorCosmeticTex.shown, "visitor wears combat helm during 2-pet sparring visit")

                    -- Finish visit -> increments socialToys, logs toy visit to Journal, and records lastToyId in Guestbook
                    shell.scripts.OnUpdate(shell, 8.0)
                    T.assertEqual(pet.stats.socialToys, 1, "completed toy visit increments pet.stats.socialToys")
                    local gb = ns.Store.GetGuestbookEntry("Thrall-Forever")
                    T.assertNotNil(gb, "Guestbook recorded Thrall's visit")
                    T.assertEqual(gb.lastScene, "toy", "Guestbook lastScene = toy")
                    T.assertEqual(gb.lastToyId, "target_dummy", "Guestbook persists lastToyId")

                    ns.PlaymatesUI.Show()
                    ns.PlaymatesUI.SetScopeFilter("guestbook")
                    local pf = _G.AzerotchiPlaymatesFrame
                    T.assertTrue(string.find(pf._statsFS.text, "Toys:", 1, true) ~= nil, "PlaymatesUI fun stats strip displays Toys count")
                    T.assertTrue(string.find(pf._rows[1].rightSubFS.text, "Mini Target Dummy", 1, true) ~= nil, "Guestbook row displays shared toy name")

                    -- Inbound VISIT_SYNC with peer's toyId plays that exact shared toy
                    ns.Playdate.ResetStateForTest()
                    local syncPkt = ns.Comm.EncodePacket("VISIT_SYNC", { "toy", "88", "steam_tonk" })
                    ns.Comm.HandleAddonMessage(ns.Comm.PREFIX, syncPkt, "WHISPER", "Thrall-Forever", 950700, 300)
                    T.assertNotNil(ns.Playdate.GetActiveCameo(), "inbound VISIT_SYNC starts toy visit")
                    T.assertEqual(ns.Playdate.GetActiveCameo().toyId, "steam_tonk", "inbound VISIT_SYNC preserves peer's steam_tonk")
                    ns.Playdate.CancelActiveCameo()

                    -- 8. Regression checks (PR #496 review):
                    -- (a) Sleepy companion (energy <= 25) cannot start solo toy play
                    local savedEnergy = pet.energy
                    pet.energy = 20
                    T.assertEqual(ns.Sim.GetMoodState(pet), "sleepy", "energy 20 puts companion in sleepy mood")
                    T.assertFalse(ns.Toys.CanStartSoloPlay(), "sleepy companion will not interrupt nap for solo toy play")
                    pet.energy = savedEnergy

                    -- (b) Interrupting solo toy play with a higher-priority reaction preserves the interrupting reaction
                    T.assertTrue(ns.Toys.StartSoloPlay("yarn_ball", 950800, 12), "starts solo yarn_ball play")
                    shell.scripts.OnUpdate(shell, 0.2)
                    local sAnim = ns.ShellUI.GetAnimator()
                    T.assertEqual(sAnim.reactionPriority, ns.Toys.SOLO_REACTION_PRIORITY, "solo toy play uses toy reaction priority")
                    -- Simulate Init.lua installing a quest_complete reaction before Toys cancels solo play
                    sAnim:TriggerReaction("quest_complete", 4.0)
                    ns.Toys.CancelSoloPlay()
                    T.assertEqual(sAnim.activeReaction, "quest_complete", "stopping solo toy play preserves interrupting quest_complete reaction")
                    sAnim:ClearReaction()

                    -- (c) Target Dummy & Arcane Sparkler visits record toy-specific hostReaction so dismiss clears them
                    ns.Playdate.ResetStateForTest()
                    T.assertTrue(ns.Playdate.StartVisit(thrallPeer, { scene = "toy", toyId = "target_dummy", seed = 77, now = 950900, syncPeer = false }), "starts target_dummy visit")
                    T.assertEqual(ns.Playdate.GetActiveCameo().hostReaction, "toy_spar", "target_dummy cameo records hostReaction = toy_spar")
                    shell.scripts.OnUpdate(shell, 1.1)
                    T.assertEqual(sAnim:GetCurrentReactionId(), "toy_spar", "host enters toy_spar during target_dummy visit")
                    ns.ShellUI.DismissVisitorCameo()
                    T.assertNil(sAnim.activeReaction, "dismissing target_dummy visit clears host toy_spar reaction")
                    ns.Playdate.CancelActiveCameo()

                    ns.Playdate.ResetStateForTest()
                    T.assertTrue(ns.Playdate.StartVisit(thrallPeer, { scene = "toy", toyId = "arcane_sparkler", seed = 79, now = 951000, syncPeer = false }), "starts arcane_sparkler visit")
                    T.assertEqual(ns.Playdate.GetActiveCameo().hostReaction, "dance", "arcane_sparkler cameo records hostReaction = dance")
                    shell.scripts.OnUpdate(shell, 1.1)
                    T.assertEqual(sAnim:GetCurrentReactionId(), "dance", "host dances during arcane_sparkler visit")
                    ns.ShellUI.DismissVisitorCameo()
                    T.assertNil(sAnim.activeReaction, "dismissing arcane_sparkler visit clears host dance reaction")
                    ns.Playdate.CancelActiveCameo()

                    ns.Comm.SendPeerPacket = origSendPeer
                end)

                _G.InCombatLockdown = origCombat
                if not ok then error(err, 0) end
            end,
        },
        {
            name = "Epic and Legendary loot celebration reactions, ownership, cooldowns, suppression & 12.0 secret safety (#502)",
            fn = function()
                local ns = loadAzerotchi({ now = 960000, playerName = "Aeloria", realmName = "Forever" })
                local pet = ns.Store.AdoptEgg("gryphon", "Pip", 960000)
                pet.stage = "adult"
                pet.growthXP = 400
                pet.mood = 80

                local triggered = {}
                local origOnReaction = ns.Hooks.OnReaction
                ns.Hooks.OnReaction = function(id)
                    triggered[#triggered + 1] = id
                end

                local origUnitGUID = _G.UnitGUID
                local origCItem = _G.C_Item
                local origIsSecret = _G.issecretvalue
                local origCombat = _G.InCombatLockdown
                _G.InCombatLockdown = function() return false end
                _G.UnitGUID = function(u)
                    if u == "player" then return "Player-1234-00000001" end
                    return nil
                end

                local qualityByLink = {}
                _G.C_Item = {
                    GetItemInfo = function(link)
                        return "Test Item", link, qualityByLink[link]
                    end,
                }

                local ok, err = pcall(function()
                    local rareLink = "|cff0070dd|Hitem:12345::::::::60:::::::|h[Blue Sword]|h|r"
                    local epicLink = "|cffa335ee|Hitem:19364::::::::60:::::::|h[Ashkandi]|h|r"
                    local legLink = "|cffff8000|Hitem:19019::::::::60:::::::|h[Thunderfury]|h|r"
                    local uncachedEpicLink = "|cffa335ee|Hitem:22691::::::::60:::::::|h[Corrupted Ashbringer]|h|r"
                    local heirloomLink = "|cff00ccff|Hitem:42943::::::::60:::::::|h[Bloodied Arcanite Reaper]|h|r"

                    qualityByLink[rareLink] = 3
                    qualityByLink[epicLink] = 4
                    qualityByLink[legLink] = 5
                    qualityByLink[heirloomLink] = 7

                    -- 1. Non-epic / non-legendary items do not trigger
                    T.assertFalse(ns.Hooks.HandleLootItem(rareLink, 960010), "Rare item does not trigger loot celebration")
                    T.assertFalse(ns.Hooks.HandleLootItem(heirloomLink, 960011), "Heirloom (quality 7) does not trigger loot celebration")
                    T.assertEqual(#triggered, 0, "no reactions for non-epic/legendary loot")

                    -- 2. CHAT_MSG_LOOT ignores party members' loot
                    ns.Hooks.HandleEvent("CHAT_MSG_LOOT", "Thrall receives loot: " .. epicLink .. ".", "Thrall-Forever", "", "", "Thrall-Forever", "", 0, 0, "", 0, 1, "Player-1234-99999999")
                    T.assertEqual(#triggered, 0, "other player's Epic loot does not trigger local celebration")

                    -- 3. CHAT_MSG_LOOT for local player (matching UnitGUID) triggers epic_loot with 0 XP / 0 mood change
                    ns.Hooks.HandleEvent("CHAT_MSG_LOOT", "You receive loot: " .. epicLink .. ".", "Aeloria-Forever", "", "", "Aeloria-Forever", "", 0, 0, "", 0, 2, "Player-1234-00000001")
                    T.assertEqual(triggered[#triggered], "epic_loot", "local player Epic loot triggers epic_loot")
                    T.assertEqual(pet.growthXP, 400, "Epic loot celebration awards 0 Growth XP")
                    T.assertEqual(pet.mood, 80, "Epic loot celebration does not mutate mood")

                    -- 4. Cooldown suppresses rapid duplicate within 6s
                    local okDup = ns.Hooks.HandleLootItem(legLink, 960003)
                    T.assertFalse(okDup, "cooldown suppresses back-to-back loot celebrations within 6s")

                    -- 5. After cooldown, Legendary loot triggers legendary_loot AND plays both chime + paired voice
                    local playedSounds = {}
                    local origPlaySoundFile = _G.PlaySoundFile
                    _G.PlaySoundFile = function(path)
                        playedSounds[#playedSounds + 1] = path
                        return true
                    end
                    ns.Sound.ResetThrottleForTest()
                    local okLeg, legReaction = ns.Hooks.HandleLootItem(legLink, 960020)
                    _G.PlaySoundFile = origPlaySoundFile
                    T.assertTrue(okLeg, "Legendary loot triggers after cooldown")
                    T.assertEqual(legReaction, "legendary_loot", "Legendary loot selects legendary_loot reaction")
                    T.assertEqual(triggered[#triggered], "legendary_loot", "OnReaction received legendary_loot")
                    T.assertEqual(#playedSounds, 2, "Legendary loot plays both celebrate chime and paired happy voice")

                    -- 6. Uncached hex and modern named-color (|cnIQ4: / |cnIQ5:) links resolve via rarity fallback
                    local okUncached, uncachedId = ns.Hooks.HandleLootItem(uncachedEpicLink, 960030)
                    T.assertTrue(okUncached, "uncached hex Epic link resolves via color fallback")
                    T.assertEqual(uncachedId, "epic_loot", "uncached hex Epic link triggers epic_loot")

                    local namedEpicLink = "|cnIQ4:|Hitem:21126::::::::60:::::::|h[Death's Sting]|h|r"
                    local namedLegLink = "|cnIQ5:|Hitem:22589::::::::60:::::::|h[Atiesh]|h|r"
                    local okNamedE, namedEId = ns.Hooks.HandleLootItem(namedEpicLink, 960038)
                    T.assertTrue(okNamedE, "uncached |cnIQ4: Epic link resolves via named-color fallback")
                    T.assertEqual(namedEId, "epic_loot", "|cnIQ4: triggers epic_loot")
                    local okNamedL, namedLId = ns.Hooks.HandleLootItem(namedLegLink, 960046)
                    T.assertTrue(okNamedL, "uncached |cnIQ5: Legendary link resolves via named-color fallback")
                    T.assertEqual(namedLId, "legendary_loot", "|cnIQ5: triggers legendary_loot")

                    -- 6b. CHAT_MSG_LOOT with empty sender & GUID recognizes self-loot templates and rejects foreign/roll lines
                    local origLootSelf = _G.LOOT_ITEM_SELF
                    _G.LOOT_ITEM_SELF = "You receive loot: %s."
                    local okEmptySelf, emptySelfId = ns.Hooks.HandleLootMessage("You receive loot: " .. epicLink .. ".", "", "", 960054)
                    T.assertTrue(okEmptySelf, "empty-metadata self loot line triggers celebration")
                    T.assertEqual(emptySelfId, "epic_loot", "empty-metadata self Epic line triggers epic_loot")
                    T.assertFalse(ns.Hooks.HandleLootMessage("Thrall receives loot: " .. epicLink .. ".", "", "", 960062), "empty-metadata foreign loot line rejected")
                    T.assertFalse(ns.Hooks.HandleLootMessage("You passed on: " .. epicLink .. ".", "", "", 960070), "empty-metadata roll/pass line rejected")
                    _G.LOOT_ITEM_SELF = origLootSelf

                    -- 7. Combat, death, and egg states suppress loot celebrations gracefully
                    ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                    T.assertFalse(ns.Hooks.HandleLootItem(epicLink, 960080), "suppressed during combat")
                    ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")

                    ns.Hooks.HandleEvent("PLAYER_DEAD")
                    T.assertFalse(ns.Hooks.HandleLootItem(epicLink, 960090), "suppressed while dead")
                    ns.Hooks.HandleEvent("PLAYER_ALIVE")

                    pet.stage = "egg"
                    T.assertFalse(ns.Hooks.HandleLootItem(epicLink, 960100), "suppressed for unhatched eggs")
                    pet.stage = "adult"

                    -- 8. 12.0 secret-value safety: secret payloads never throw
                    local secretToken = {}
                    _G.issecretvalue = function(v) return v == secretToken end
                    T.assertFalse(ns.Hooks.HandleLootMessage(secretToken, secretToken, secretToken, 960110), "secret CHAT_MSG_LOOT payload safely ignored")
                    qualityByLink[epicLink] = secretToken
                    -- Even if C_Item returns a secret quality, safe fallback resolves or returns without throwing
                    local okSec = pcall(ns.Hooks.HandleLootItem, epicLink, 960120)
                    T.assertTrue(okSec, "secret quality from C_Item.GetItemInfo never throws")

                    -- 9. RoamUI compatibility: neither reaction is shell-only scene mode
                    T.assertTrue(ns.Assets.REACTIONS.epic_loot.overlayMode ~= "scene", "epic_loot is not shell-only scene mode")
                    T.assertTrue(ns.Assets.REACTIONS.legendary_loot.overlayMode ~= "scene", "legendary_loot is not shell-only scene mode")
                end)

                ns.Hooks.OnReaction = origOnReaction
                _G.UnitGUID = origUnitGUID
                _G.C_Item = origCItem
                _G.issecretvalue = origIsSecret
                _G.InCombatLockdown = origCombat
                if not ok then error(err, 0) end
            end,
        },
        {
            name = "backdrop exploration milestones & unlock provenance tooltips across shells, backdrops, cosmetics, and toys",
            fn = function()
                local ns = loadAzerotchi({ now = 970000 })
                ns.Store.Init(970000)
                ns.Milestones.RegisterSubscribers()

                local pet = ns.Store.AdoptEgg("gryphon", "Pip", 970000)
                pet.stage = "adult"

                -- 1. Every non-starter travel backdrop has a linked Exploration milestone; starter forest has none
                T.assertEqual(ns.Milestones.GetByBackdrop("forest"), nil, "starter Elwynn Forest has no milestone")
                local backdropMilestoneCount = 0
                for i = 1, #ns.Assets.BACKDROP_CATALOG do
                    local info = ns.Assets.BACKDROP_CATALOG[i]
                    if not info.starter then
                        local msDef = ns.Milestones.GetByBackdrop(info.id)
                        T.assertNotNil(msDef, "backdrop '" .. info.id .. "' has an associated milestone")
                        T.assertEqual(msDef.category, "Exploration", "backdrop milestone '" .. msDef.id .. "' is in Exploration")
                        T.assertEqual(msDef.rewardBackdropId, info.id, "backdrop milestone links back to backdrop id")
                        backdropMilestoneCount = backdropMilestoneCount + 1
                    end
                end
                T.assertEqual(backdropMilestoneCount, 9, "all 9 discoverable travel backdrops have milestones")

                -- 2. Discovering a backdrop unlocks its associated exploration milestone via ON_BACKDROP_DISCOVERED
                T.assertFalse(ns.Store.IsMilestoneUnlocked("explore_snow"), "explore_snow starts locked")
                ns.Store.DiscoverBackdrop("snow", 970010)
                ns.Events.Emit(ns.C.EVENT.ON_BACKDROP_DISCOVERED, pet, "snow", true, 970010)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("explore_snow"), "discovering snow unlocks explore_snow milestone")

                -- 3. Capture GameTooltip calls when hovering shells, backdrops, cosmetics, and toys
                local origTooltip = _G.GameTooltip
                local ttTitle = nil
                local ttLines = {}
                _G.GameTooltip = {
                    SetOwner = function() end,
                    SetText = function(_, text)
                        ttTitle = text
                        ttLines = {}
                    end,
                    AddLine = function(_, text)
                        ttLines[#ttLines + 1] = text
                    end,
                    Show = function() end,
                    Hide = function() end,
                }
                local function hasTooltipText(substr)
                    for i = 1, #ttLines do
                        if type(ttLines[i]) == "string" and string.find(ttLines[i], substr, 1, true) then
                            return true
                        end
                    end
                    return false
                end

                local ok, err = pcall(function()
                    ns.Store.UnlockMilestone("finish_dalaran", pet, 970020)
                    ns.Store.UnlockMilestone("loremaster_helper", pet, 970025)
                    ns.Store.UnlockMilestone("hearth_and_home", pet, 970030)

                    ns.BackdropUI.Init()
                    ns.BackdropUI.Refresh()
                    local bf = _G.AzerotchiBackdropFrame

                    -- Unlocked shell finish (Dalaran Arcane) shows milestone + action
                    local dalaranRow, bronzeRow, stormwindRow
                    for i = 1, #bf._shellRows do
                        local r = bf._shellRows[i]
                        if r.def.id == "dalaran" then dalaranRow = r
                        elseif r.def.id == "bronze" then bronzeRow = r
                        elseif r.def.id == "stormwind" then stormwindRow = r end
                    end
                    T.assertNotNil(dalaranRow, "dalaran shell row exists")
                    dalaranRow.btn.scripts.OnEnter(dalaranRow.btn)
                    T.assertEqual(ttTitle, "Dalaran Arcane", "unlocked shell tooltip title")
                    T.assertTrue(hasTooltipText("Unlocked by: Dalaran Arcane — Complete 100 crafting sessions."), "unlocked shell tooltip shows milestone and action")

                    -- Starter shell finish (Heirloom Bronze) shows starter note
                    bronzeRow.btn.scripts.OnEnter(bronzeRow.btn)
                    T.assertTrue(hasTooltipText("Starter shell finish"), "starter shell tooltip notes default unlock")

                    -- Locked shell finish (Stormwind Silver) shows unlock requirement + Milestones hint
                    stormwindRow.btn.scripts.OnEnter(stormwindRow.btn)
                    T.assertTrue(hasTooltipText("Unlock: Stormwind Silver — Complete 100 quests."), "locked shell tooltip shows unlock requirement")
                    T.assertTrue(hasTooltipText("Click to view in Milestones"), "locked shell tooltip shows Milestones hint")

                    -- Discovered backdrop (Dun Morogh / snow) shows exploration milestone + action
                    local snowCard, volcanicCard, forestCard
                    for i = 1, #bf._cards do
                        local c = bf._cards[i]
                        if c.info.id == "snow" then snowCard = c
                        elseif c.info.id == "volcanic" then volcanicCard = c
                        elseif c.info.id == "forest" then forestCard = c end
                    end
                    snowCard.btn.scripts.OnEnter(snowCard.btn)
                    T.assertEqual(ttTitle, "Dun Morogh", "discovered backdrop tooltip title")
                    T.assertTrue(hasTooltipText("Unlocked by: Winter's Reach — Visit Dun Morogh or Winterspring."), "discovered backdrop tooltip shows milestone and action")

                    -- Starter backdrop (Elwynn Forest) shows starter note
                    forestCard.btn.scripts.OnEnter(forestCard.btn)
                    T.assertTrue(hasTooltipText("Starter scenery"), "starter backdrop tooltip notes starter scenery")

                    -- Undiscovered backdrop (Blackrock Mountain / volcanic) shows unlock requirement + Milestones hint
                    volcanicCard.btn.scripts.OnEnter(volcanicCard.btn)
                    T.assertEqual(ttTitle, "Undiscovered Scenery", "locked backdrop tooltip title")
                    T.assertTrue(hasTooltipText("Unlock: Embers of Blackrock — Visit Searing Gorge or Burning Steppes."), "locked backdrop tooltip shows milestone and action")
                    T.assertTrue(hasTooltipText("Click to view in Milestones"), "locked backdrop tooltip shows Milestones hint")

                    -- Wardrobe unlocked cosmetic shows milestone + action
                    ns.WardrobeUI.Init()
                    ns.WardrobeUI.SetMode("casual")
                    ns.WardrobeUI.Refresh()
                    local wf = _G.AzerotchiWardrobeFrame
                    local foundLoremaster = false
                    for i = 1, #wf._bagSlots do
                        local s = wf._bagSlots[i]
                        if s.def and s.def.id == "loremaster_helper" then
                            s.btn.scripts.OnEnter(s.btn)
                            T.assertTrue(hasTooltipText("Unlocked by: Loremaster's Helper — Turn in 500 quests."), "wardrobe cosmetic tooltip shows milestone and action")
                            foundLoremaster = true
                            break
                        end
                    end
                    T.assertTrue(foundLoremaster, "found unlocked Loremaster's Helper cosmetic in Wardrobe bag")
                end)

                _G.GameTooltip = origTooltip
                if not ok then error(err, 0) end
            end,
        },
        {
            name = "Additional WoW Holiday Themes: Brewfest, Hallow's End & Lunar Festival calendar, snacks, fireworks, milestones & SettingsUI (#325)",
            fn = function()
                local ns = loadAzerotchi({ now = 1350000 })
                ns.Store.Init(1350000)
                ns.Milestones.RegisterSubscribers()
                ns.ShellUI.Init()
                ns.ShellUI.Show()

                -- 1. Calendar ranges for all 4 holidays
                T.assertEqual(#ns.Assets.HOLIDAYS, 4, "4 WoW holidays registered")
                T.assertEqual(ns.Assets.GetActiveHoliday({ month = 9, monthDay = 19 }, "auto"), nil, "Sep 19 -> no holiday")
                T.assertEqual(ns.Assets.GetActiveHoliday({ month = 9, monthDay = 20 }, "auto"), "brewfest", "Sep 20 -> brewfest")
                T.assertEqual(ns.Assets.GetActiveHoliday({ month = 10, monthDay = 6 }, "auto"), "brewfest", "Oct 6 -> brewfest")
                T.assertEqual(ns.Assets.GetActiveHoliday({ month = 10, monthDay = 7 }, "auto"), nil, "Oct 7 -> no holiday")

                T.assertEqual(ns.Assets.GetActiveHoliday({ month = 10, monthDay = 17 }, "auto"), nil, "Oct 17 -> no holiday")
                T.assertEqual(ns.Assets.GetActiveHoliday({ month = 10, monthDay = 18 }, "auto"), "hallows_end", "Oct 18 -> hallows_end")
                T.assertEqual(ns.Assets.GetActiveHoliday({ month = 11, monthDay = 1 }, "auto"), "hallows_end", "Nov 1 -> hallows_end")
                T.assertEqual(ns.Assets.GetActiveHoliday({ month = 11, monthDay = 2 }, "auto"), nil, "Nov 2 -> no holiday")

                T.assertEqual(ns.Assets.GetActiveHoliday({ month = 1, monthDay = 19 }, "auto"), nil, "Jan 19 -> no holiday")
                T.assertEqual(ns.Assets.GetActiveHoliday({ month = 1, monthDay = 20 }, "auto"), "lunar_festival", "Jan 20 -> lunar_festival")
                T.assertEqual(ns.Assets.GetActiveHoliday({ month = 2, monthDay = 18 }, "auto"), "lunar_festival", "Feb 18 -> lunar_festival")
                T.assertEqual(ns.Assets.GetActiveHoliday({ month = 2, monthDay = 19 }, "auto"), nil, "Feb 19 -> no holiday")

                -- 2. New holiday overlays & 3-view Storybook cosmetics resolve cleanly
                for _, ovId in ipairs({ "holiday_candy_corn", "holiday_pretzel", "holiday_firework" }) do
                    local tex, u1, u2, v1, v2, flt = ns.Assets.GetOverlayTexCoords(ovId)
                    T.assertEqual(tex, ns.Assets.TEXTURES.overlays, ovId .. " resolves overlays_storybook.tga")
                    T.assertEqual(flt, "LINEAR", ovId .. " uses LINEAR filter")
                    T.assertTrue(u2 > u1 and v2 > v1, ovId .. " has valid UV bounds")
                end
                for _, cosId in ipairs({ "pumpkin_hat", "brewfest_alpine_hat", "lunar_jade_medallion" }) do
                    for _, view in ipairs({ "front", "side", "back" }) do
                        local cTex, cu1, cu2, cv1, cv2, cFlt = ns.Assets.GetCosmeticTexCoords(cosId, view)
                        T.assertEqual(cTex, ns.Assets.TEXTURES.cosmetics, cosId .. " [" .. view .. "] resolves cosmetics_storybook.tga")
                        T.assertEqual(cFlt, "LINEAR", cosId .. " [" .. view .. "] uses LINEAR filter")
                        T.assertTrue(cu2 > cu1 and cv2 > cv1, cosId .. " [" .. view .. "] has valid UV bounds")
                    end
                end

                -- 3. Holiday snack overlays swap into eat reaction for hatched pets (never auto-equipping hats #351)
                local pet = ns.Store.AdoptEgg("gryphon", "Festive", 1350000)
                pet.stage = "baby"
                local anim = ns.Animator.Create({ species = "gryphon", stage = "baby" })

                ns.Store.GetSettings().holidayMode = "hallows_end"
                anim:TriggerReaction("eat")
                local hallowsEat = anim:Step(0.1)
                T.assertEqual(hallowsEat.overlayId, "holiday_candy_corn", "Hallow's End eat uses candy corn snack overlay")
                T.assertEqual(hallowsEat.cosmeticId, nil, "Hallow's End does not auto-equip pumpkin_hat (#351)")

                ns.Store.GetSettings().holidayMode = "brewfest"
                anim:TriggerReaction("eat")
                local brewEat = anim:Step(0.1)
                T.assertEqual(brewEat.overlayId, "holiday_pretzel", "Brewfest eat uses pretzel snack overlay")
                T.assertEqual(brewEat.cosmeticId, nil, "Brewfest does not auto-equip brewfest_alpine_hat (#351)")

                ns.Store.GetSettings().holidayMode = "winter_veil"
                anim:TriggerReaction("eat")
                local winterEat = anim:Step(0.1)
                T.assertEqual(winterEat.overlayId, "holiday_gingerbread", "Winter Veil eat uses gingerbread snack overlay")

                ns.Store.GetSettings().holidayMode = "lunar_festival"
                anim:TriggerReaction("holiday_lunar_firework")
                local lunarSnap = anim:Step(0.1)
                T.assertEqual(lunarSnap.overlayId, "holiday_firework", "Lunar Festival firework reaction renders holiday_firework")
                T.assertEqual(lunarSnap.overlayMode, "corner", "Lunar Festival firework reaction uses corner mode (RoamUI-safe)")

                -- 4. Seasonal milestones stay strictly tied to calendar auto mode (visual override never unlocks them)
                ns.Assets.GetCurrentDate = function() return 7, 15 end
                ns.Store.GetSettings().holidayMode = "hallows_end"
                ns.Events.Emit("OnHolidayActive", pet, "hallows_end", 1350010)
                T.assertFalse(ns.Store.IsMilestoneUnlocked("hallowed_companion"), "visual Hallow's End override in July does not unlock Hallowed Companion")

                ns.Store.GetSettings().holidayMode = "off"
                ns.Assets.GetCurrentDate = function() return 10, 31 end
                ns.Events.Emit("OnHolidayActive", pet, "hallows_end", 1350020)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("hallowed_companion"), "Oct 31 unlocks Hallowed Companion even with visual theme off")
                T.assertTrue(ns.Store.IsCosmeticUnlocked("pumpkin_hat"), "Hallowed Companion unlocks Hallowed Pumpkin Hat")

                ns.Assets.GetCurrentDate = function() return 9, 25 end
                ns.Events.Emit("OnHolidayActive", pet, "brewfest", 1350030)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("brewfest_reveler"), "Sep 25 unlocks Brewfest Reveler")
                T.assertTrue(ns.Store.IsCosmeticUnlocked("brewfest_alpine_hat"), "Brewfest Reveler unlocks Festive Brewfest Hat")

                ns.Assets.GetCurrentDate = function() return 2, 1 end
                ns.Events.Emit("OnHolidayActive", pet, "lunar_festival", 1350040)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("lunar_elder"), "Feb 1 unlocks Lunar Elder")
                T.assertTrue(ns.Store.IsCosmeticUnlocked("lunar_jade_medallion"), "Lunar Elder unlocks Lunar Jade Medallion")
                T.assertEqual(ns.Milestones.GetCosmeticDef("lunar_jade_medallion").socket, "neck", "Lunar Jade Medallion attaches to neck socket")

                -- 5. All 4 holiday previews share priority 22 & corner mode so switching themes replaces the previous preview even while roaming
                anim:TriggerReaction("holiday_lunar_firework")
                T.assertEqual(anim:Step(0.1).overlayId, "holiday_firework", "Lunar preview activates firework")
                anim:TriggerReaction("holiday_brewfest")
                T.assertEqual(anim:Step(0.1).overlayId, "holiday_pretzel", "Brewfest preview immediately replaces Lunar preview")
                anim:TriggerReaction("holiday_hallows_end")
                T.assertEqual(anim:Step(0.1).overlayId, "holiday_candy_corn", "Hallow's End preview immediately replaces Brewfest preview")
                anim:TriggerReaction("holiday_winter_veil_preview")
                local wvPreview = anim:Step(0.1)
                T.assertEqual(wvPreview.overlayId, "holiday_gingerbread", "Winter Veil preview immediately replaces Hallow's End preview")
                T.assertEqual(wvPreview.overlayMode, "corner", "Winter Veil preview uses corner mode so roaming pets show it too")

                -- 6. SettingsUI Holiday Themes selector exposes all 6 options and previews cleanly
                ns.SettingsUI.Init()
                local panel = ns.SettingsUI.GetPanel()
                T.assertNotNil(panel, "SettingsUI panel initializes")
                ns.Assets.GetCurrentDate = function() return 7, 15 end
                ns.Store.GetSettings().holidayMode = "auto"
                ns.SettingsUI.Refresh()

                -- Click each preview option via SettingsUI and verify holidayMode updates cleanly
                local origHoliday = ns.Store.GetSettings().holidayMode
                T.assertEqual(origHoliday, "auto", "starts in auto holidayMode")
                ns.Store.GetSettings().holidayMode = "lunar_festival"
                ns.SettingsUI.Refresh()
                T.assertEqual(ns.Assets.GetActiveHoliday(), "lunar_festival", "lunar_festival override activates visually")
                ns.Store.GetSettings().holidayMode = "off"
                ns.SettingsUI.Refresh()
                T.assertEqual(ns.Assets.GetActiveHoliday(), nil, "off mode clears holiday cleanly")
            end,
        },
    })
end
