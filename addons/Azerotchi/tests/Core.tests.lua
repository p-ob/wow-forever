---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field, undefined-field
local Helper = dofile("addons/Azerotchi/tests/TestHelper.lua")
local loadAzerotchi = Helper.loadAzerotchi

return function(T)
    T.suite("Azerotchi Species & Mystery Resolution", {
        {
            name = "registers all 16 WoW: Forever species (11 starters + 4 boss + 1 social) in deterministic order",
            fn = function()
                local ns = loadAzerotchi()
                local all = ns.Species.GetAll()
                T.assertEqual(#all, 16, "16 companion species (9 race-matched + 2 neutral + 4 boss + 1 social)")
                T.assertEqual(all[1].id, "gryphon", "gryphon first")
                T.assertEqual(all[2].id, "ram", "ram second")
                T.assertEqual(all[3].id, "moonkin", "moonkin third")
                T.assertEqual(all[4].id, "clockwork", "clockwork fourth")
                T.assertEqual(all[5].id, "wolf", "wolf fifth")
                T.assertEqual(all[6].id, "wyvern", "wyvern sixth")
                T.assertEqual(all[7].id, "raptor", "raptor seventh")
                T.assertEqual(all[8].id, "duskbat", "duskbat eighth")
                T.assertEqual(all[9].id, "galestrider", "galestrider ninth")
                T.assertEqual(all[10].id, "whelpling", "whelpling tenth")
                T.assertEqual(all[11].id, "murloc", "murloc eleventh")
                T.assertEqual(all[12].id, "gnoll", "gnoll twelfth")
                T.assertEqual(all[13].id, "corehound", "corehound thirteenth")
                T.assertEqual(all[14].id, "onyxian", "onyxian fourteenth")
                T.assertEqual(all[15].id, "firelord", "firelord fifteenth")
                T.assertEqual(all[16].id, "pug", "pug sixteenth")
                for i = 1, #all do
                    local sp = all[i]
                    T.assertTrue(ns.Species.IsValid(sp.id), sp.id .. " valid")
                    T.assertNotNil(ns.Assets.TEXTURES.pets[sp.id], sp.id .. " has pet texture")
                    T.assertNotNil(ns.Assets.EGG_ROWS[sp.id], sp.id .. " has egg row")
                    local vPath = ns.Sound.GetVoicePath({ species = sp.id, stage = "baby" }, "happy")
                    local voiceDir = sp.voiceSpecies or sp.id
                    T.assertTrue(string.find(vPath, "Species\\" .. voiceDir .. "\\voice_happy.mp3", 1, true) ~= nil, sp.id .. " voice path resolves")
                end
                T.assertFalse(ns.Species.IsValid("unknown"), "unknown invalid")
            end,
        },
        {
            name = "recommends 1:1 species affinity for all 9 WoW: Forever playable races and faction fallbacks",
            fn = function()
                local ns = loadAzerotchi()
                T.assertEqual(ns.Species.GetAffinity("Human", "Alliance"), "gryphon", "Human -> gryphon")
                T.assertEqual(ns.Species.GetAffinity("Dwarf", "Alliance"), "ram", "Dwarf -> ram")
                T.assertEqual(ns.Species.GetAffinity("NightElf", "Alliance"), "moonkin", "NightElf -> moonkin")
                T.assertEqual(ns.Species.GetAffinity("Gnome", "Alliance"), "clockwork", "Gnome -> clockwork")
                T.assertEqual(ns.Species.GetAffinity("Orc", "Horde"), "wolf", "Orc -> wolf")
                T.assertEqual(ns.Species.GetAffinity("Tauren", "Horde"), "wyvern", "Tauren -> wyvern")
                T.assertEqual(ns.Species.GetAffinity("Troll", "Horde"), "raptor", "Troll -> raptor")
                T.assertEqual(ns.Species.GetAffinity("Scourge", "Horde"), "duskbat", "Scourge -> duskbat")
                T.assertEqual(ns.Species.GetAffinity("Skyborne", "Alliance"), "galestrider", "Skyborne (Alliance) -> galestrider")
                T.assertEqual(ns.Species.GetAffinity("Skyborne", "Horde"), "galestrider", "Skyborne (Horde) -> galestrider")
                T.assertEqual(ns.Species.GetAffinity("UnknownRace", "Horde"), "wyvern", "Horde fallback -> wyvern")
                T.assertEqual(ns.Species.GetAffinity("UnknownRace", "Alliance"), "gryphon", "Alliance fallback -> gryphon")
                T.assertEqual(ns.Species.GetAffinity(nil, nil), "galestrider", "neutral fallback -> galestrider")
            end,
        },
        {
            name = "resolves Mystery Egg uniformly at random across all 9 starter species (#331, #339, #392)",
            fn = function()
                local ns = loadAzerotchi()
                local prevRandom = math.random
                local ok, err = pcall(function()
                    local starters = {}
                    for i = 1, #ns.Species.ORDER do
                        local sp = ns.Species.LIST[ns.Species.ORDER[i]]
                        if sp and not sp.unlockMilestoneId then
                            starters[#starters + 1] = sp.id
                        end
                    end
                    T.assertEqual(#starters, 9, "9 starter species in Mystery Egg pool")
                    for i = 1, #starters do
                        math.random = function(low, high)
                            T.assertEqual(low, 1, "random lower bound is 1")
                            T.assertEqual(high, #starters, "random upper bound covers starter species roster")
                            return i
                        end
                        T.assertEqual(ns.Species.ResolveMystery(), starters[i], "index " .. i .. " resolves to " .. starters[i])
                    end
                end)
                math.random = prevRandom
                if not ok then error(err) end
            end,
        },
        {
            name = "locks Whelpling (all_grown_up) and Murloc (salty_sidekick) until unlocked while preserving existing owners (#392)",
            fn = function()
                local ns, env = loadAzerotchi({ now = 12000 })
                ns.AdoptionUI.Init()
                ns.MilestonesUI.Init()

                T.assertFalse(ns.Store.IsSpeciesUnlocked("whelpling"), "whelpling starts locked")
                T.assertFalse(ns.Store.IsSpeciesUnlocked("murloc"), "murloc starts locked")
                local wBlocked, wErr = ns.Store.AdoptEgg("whelpling", "Ember", 12000)
                local mBlocked, mErr = ns.Store.AdoptEgg("murloc", "Murky", 12000)
                T.assertEqual(wBlocked, nil, "cannot adopt locked whelpling")
                T.assertEqual(wErr, "species_locked", "whelpling rejection reason is species_locked")
                T.assertEqual(mBlocked, nil, "cannot adopt locked murloc")
                T.assertEqual(mErr, "species_locked", "murloc rejection reason is species_locked")

                -- AdoptionUI tooltip calls locked Whelpling "Rare Companion (Locked)" (not Boss Companion) and Hogger "Rare Boss Companion (Locked)"
                ns.AdoptionUI.Show()
                local af = _G.AzerotchiAdoptionFrame
                local tipLines = {}
                _G.GameTooltip = {
                    SetOwner = function() tipLines = {} end,
                    SetText = function(_, txt) tipLines[#tipLines + 1] = txt end,
                    AddLine = function(_, txt) tipLines[#tipLines + 1] = txt end,
                    Show = function() end,
                    Hide = function() end,
                }
                local function inspectAdoptionTooltip(speciesId)
                    for offset = 0, 12 do
                        ns.AdoptionUI.SetScrollOffset(offset)
                        for i = 1, #af._speciesRows do
                            local r = af._speciesRows[i]
                            if r.choice == speciesId then
                                r.button.scripts.OnEnter(r.button)
                                return table.concat(tipLines, "\n")
                            end
                        end
                    end
                    return ""
                end
                local whelpTip = inspectAdoptionTooltip("whelpling")
                T.assertTrue(string.find(whelpTip, "Rare Companion (Locked)", 1, true) ~= nil, "locked whelpling tooltip uses Rare Companion label")
                T.assertTrue(string.find(whelpTip, "Boss Companion", 1, true) == nil, "locked whelpling tooltip does not claim Boss Companion")
                local gnollTip = inspectAdoptionTooltip("gnoll")
                T.assertTrue(string.find(gnollTip, "Rare Boss Companion (Locked)", 1, true) ~= nil, "locked boss companion tooltip preserves Boss Companion label")

                -- Earning all_grown_up via EvaluateAll announces both Wardrobe cosmetic and Adoption companion separately
                local starter = ns.Store.AdoptEgg("gryphon", "Sky", 12000)
                starter.stage = "adult"
                for i = #env.printed, 1, -1 do env.printed[i] = nil end
                ns.Milestones.EvaluateAll(starter, 12010)
                T.assertTrue(ns.Store.IsSpeciesUnlocked("whelpling"), "all_grown_up unlocks whelpling")
                T.assertFalse(ns.Store.IsSpeciesUnlocked("murloc"), "murloc still locked until salty_sidekick")
                local joinedPrint = table.concat(env.printed, "\n")
                T.assertTrue(string.find(joinedPrint, "Golden Laurel Wreath|r in Wardrobe", 1, true) ~= nil, "all_grown_up chat places cosmetic in Wardrobe")
                T.assertTrue(string.find(joinedPrint, "Whelpling|r in Adoption", 1, true) ~= nil, "all_grown_up chat places Whelpling in Adoption")

                -- MilestonesUI row and tooltip show both cosmetic and companion rewards for all_grown_up
                ns.MilestonesUI.Show()
                local mf = _G.AzerotchiMilestonesFrame
                local foundAllGrownUp = false
                for i = 1, #mf._rows do
                    local row = mf._rows[i]
                    if row.def and row.def.id == "all_grown_up" then
                        foundAllGrownUp = true
                        local subTxt = row.subFS.text or ""
                        T.assertTrue(string.find(subTxt, "Golden Laurel Wreath", 1, true) ~= nil, "MilestonesUI row shows cosmetic reward")
                        T.assertTrue(string.find(subTxt, "Whelpling", 1, true) ~= nil, "MilestonesUI row shows companion reward")
                        row.btn.scripts.OnEnter(row.btn)
                        local mTip = table.concat(tipLines, "\n")
                        T.assertTrue(string.find(mTip, "Wardrobe Cosmetic Reward:", 1, true) ~= nil, "MilestonesUI tooltip shows Wardrobe Cosmetic Reward")
                        T.assertTrue(string.find(mTip, "Companion Reward:", 1, true) ~= nil, "MilestonesUI tooltip shows Companion Reward")
                        break
                    end
                end
                T.assertTrue(foundAllGrownUp, "all_grown_up visible in MilestonesUI")

                local whelp = ns.Store.AdoptEgg("whelpling", "Ember", 12015)
                T.assertNotNil(whelp, "can adopt whelpling once unlocked")

                ns.Store.UnlockMilestone("salty_sidekick", starter, 12020)
                T.assertTrue(ns.Store.IsSpeciesUnlocked("murloc"), "salty_sidekick unlocks murloc")
                local murloc = ns.Store.AdoptEgg("murloc", "Murky", 12025)
                T.assertNotNil(murloc, "can adopt murloc once unlocked")

                -- Gotta Hatch 'Em All targets the 9 playable-race starter species
                local menagerieDef = ns.Milestones.Get("full_menagerie")
                T.assertEqual(menagerieDef and menagerieDef.target, 9, "full_menagerie targets 9 starter species")
            end,
        },
        {
            name = "locks Perky Pug until playdate_buddy is unlocked and provides dance/egg UVs (#440)",
            fn = function()
                local ns = loadAzerotchi({ now = 15000 })
                T.assertFalse(ns.Store.IsSpeciesUnlocked("pug"), "Perky Pug starts locked")
                local blocked, err = ns.Store.AdoptEgg("pug", "Biscuit", 15000)
                T.assertEqual(blocked, nil, "cannot adopt locked Perky Pug")
                T.assertEqual(err, "species_locked", "Perky Pug rejection reason is species_locked")

                local starter = ns.Store.AdoptEgg("gryphon", "Pip", 15005)
                -- Existing solo dance milestone (social_butterfly) must NOT unlock Perky Pug
                ns.Store.UnlockMilestone("social_butterfly", starter, 15008)
                T.assertFalse(ns.Store.IsSpeciesUnlocked("pug"), "solo dance milestone social_butterfly does not unlock Perky Pug")

                ns.Store.UnlockMilestone("playdate_buddy", starter, 15010)
                T.assertTrue(ns.Store.IsSpeciesUnlocked("pug"), "playdate_buddy unlocks Perky Pug")

                local pug = ns.Store.AdoptEgg("pug", "Biscuit", 15015)
                T.assertNotNil(pug, "can adopt Perky Pug once unlocked")
                T.assertEqual(pug.species, "pug", "adopted pet species is pug")
                T.assertTrue(string.find(ns.Sound.GetVoicePath({ species = "pug", stage = "baby" }, "happy"), "pug\\voice_happy.mp3", 1, true) ~= nil, "Perky Pug resolves its own dedicated voice pack")

                local dy, dx = ns.Assets.GetSpriteFrameHeadBobY("dance", 2, "pug")
                T.assertEqual(dy, 6, "pug dance frame 2 head bob dy")
                T.assertEqual(dx, -2, "pug dance frame 2 head bob dx")
            end,
        },
    })

    T.suite("Azerotchi Core Simulation", {
        {
            name = "caps offline decay gently and never kills a pet even after 30 days",
            fn = function()
                local ns = loadAzerotchi()
                local start = 1000000
                local pet = ns.Sim.CreatePet({ id = "pet-1", name = "Pip", species = "gryphon", now = start })
                pet.stage = "baby"

                local thirtyDaysLater = start + (30 * 24 * 3600)
                local res = ns.Sim.TickPet(pet, thirtyDaysLater)

                T.assertEqual(res.cappedElapsed, ns.Sim.MAX_OFFLINE_SECONDS, "caps elapsed at MAX_OFFLINE_SECONDS")
                T.assertTrue(pet.fullness > 50, "fullness gently decayed, not zeroed")
                T.assertTrue(pet.energy > 50, "energy gently decayed, not zeroed")
                T.assertTrue(pet.mood > 50, "mood gently decayed, not zeroed")
                T.assertFalse(pet.isGrumpy, "single capped break does not force grumpy from 100%")
            end,
        },
        {
            name = "enters grumpy state when neglected and recovers once cared for (no death)",
            fn = function()
                local ns = loadAzerotchi()
                local pet = ns.Sim.CreatePet({ id = "pet-1", name = "Bloop", species = "murloc", now = 1000 })
                pet.stage = "baby"
                pet.fullness = 20
                pet.mood = 30

                local res = ns.Sim.TickPet(pet, 1060)
                T.assertTrue(pet.isGrumpy, "becomes grumpy when fullness <= 25")
                T.assertTrue(res.becameGrumpy, "reports becameGrumpy transition")
                T.assertEqual(ns.Sim.GetMoodState(pet), "grumpy", "mood state reports grumpy")

                -- Feeding & petting restores above exit threshold (40).
                ns.Sim.Feed(pet, 30, 1100)
                ns.Sim.Pet(pet, 1100)
                T.assertFalse(pet.isGrumpy, "recovers from grumpy after care")
                T.assertTrue(ns.Sim.GetMoodState(pet) ~= "grumpy", "no longer grumpy")
            end,
        },
        {
            name = "grows from Egg -> Baby -> Adult and hatches Mystery Egg randomly (#331)",
            fn = function()
                local ns = loadAzerotchi()
                local pet = ns.Sim.CreatePet({ id = "pet-1", name = "Spark", species = "mystery", now = 1000 })
                T.assertEqual(pet.stage, "egg", "starts as egg")
                T.assertTrue(pet.hatchedFromMystery, "tracks mystery origin")

                local r1 = ns.Sim.AddGrowthXP(pet, ns.Sim.STAGE_BABY_XP - 100, 1100)
                T.assertFalse(r1.hatched, "not hatched yet below STAGE_BABY_XP")
                T.assertEqual(pet.stage, "egg", "still egg")

                local r2 = ns.Sim.AddGrowthXP(pet, 120, 1200)
                T.assertTrue(r2.hatched, "hatches at >= STAGE_BABY_XP")
                T.assertEqual(pet.stage, "baby", "now baby")
                T.assertTrue(ns.Species.IsValid(pet.species), "mystery egg hatched into a valid random species")
                T.assertEqual(pet.hatchedAt, 1200, "records hatchedAt timestamp")

                local hatchedSpecies = pet.species
                local r3 = ns.Sim.AddGrowthXP(pet, ns.Sim.STAGE_ADULT_XP - ns.Sim.STAGE_BABY_XP, 1500)
                T.assertTrue(r3.evolved, "evolves to adult at >= STAGE_ADULT_XP")
                T.assertEqual(pet.stage, "adult", "now adult")
                T.assertEqual(pet.species, hatchedSpecies, "keeps hatched species")
                T.assertEqual(pet.adultAt, 1500, "records adultAt timestamp")
            end,
        },
        {
            name = "recharges energy when resting in an inn or city",
            fn = function()
                local ns = loadAzerotchi()
                local pet = ns.Sim.CreatePet({ id = "pet-1", name = "Hoot", species = "moonkin", now = 1000 })
                pet.stage = "baby"
                pet.energy = 40

                ns.Sim.TickPet(pet, 1000 + 3600, { resting = true })
                T.assertTrue(pet.energy > 60, "resting regenerates energy")
            end,
        },
    })

    T.suite("Azerotchi Character-Bound Menagerie & Account Metadata Store", {
        {
            name = "binds companions to ownerChar, rejects cross-character activation, and pauses inactive pets with zero decay",
            fn = function()
                local ns, env = loadAzerotchi({ now = 10000 })
                local p1 = ns.Store.AdoptEgg("gryphon", "Sky", 10000, "Arthas-Forever")
                local p2 = ns.Store.AdoptEgg("wyvern", "Fang", 10000, "Thrall-Forever")
                p1.stage = "baby"
                p2.stage = "baby"

                -- Adopting a second egg on the same character automatically sends the first to Daycare (paused, zero decay)
                local p3, err = ns.Store.AdoptEgg("moonkin", "Bloop", 10000, "Arthas-Forever")
                T.assertNotNil(p3, "can adopt second pet on same character without releasing first")
                T.assertEqual(err, nil, "no error when checking first pet into Daycare")
                T.assertTrue(p1.paused, "first pet checked into Daycare and paused")
                T.assertTrue(ns.Store.IsPetInDaycare(p1.id), "Sky is resting in Daycare")
                T.assertEqual(ns.Store.GetActivePet("Arthas-Forever").id, p3.id, "Arthas active pet is now Bloop")
                T.assertEqual(#ns.Store.ListPets("Arthas-Forever"), 2, "Arthas owns both Sky (Daycare) and Bloop (Active)")
                T.assertEqual(#ns.Store.ListPets("Thrall-Forever"), 1, "Thrall sees only his 1 companion")
                T.assertEqual(#ns.Store.ListAccountPets(), 3, "account-wide read-only roster holds all 3 pets with ownerChar metadata")

                -- Switch back to Sky so we can verify active decay vs paused zero decay
                T.assertTrue(ns.Store.SetActivePet(p1.id, 10000, "Arthas-Forever"), "Arthas brings Sky back out from Daycare")
                T.assertEqual(p1.ownerChar, "Arthas-Forever", "Sky bound to Arthas")
                T.assertEqual(p2.ownerChar, "Thrall-Forever", "Fang bound to Thrall")
                T.assertEqual(ns.Store.GetActivePet("Arthas-Forever").id, p1.id, "Arthas active pet is Sky")
                T.assertEqual(ns.Store.GetActivePet("Thrall-Forever").id, p2.id, "Thrall active pet is Fang")

                -- Cross-character activation is strictly rejected (character-bound ownership)
                T.assertFalse(ns.Store.SetActivePet(p2.id, env.getNow(), "Arthas-Forever"), "Arthas cannot activate Thrall's companion")

                -- Advance 4 hours and tick ONLY Arthas's active pet (Sky).
                env.setNow(10000 + 4 * 3600)
                ns.Store.TickActivePet(env.getNow(), { charKey = "Arthas-Forever", resting = false })

                T.assertTrue(p1.fullness < 100, "active pet decayed over 4 hours")
                T.assertEqual(p3.fullness, 100, "Bloop in Daycare has zero fullness decay")
                T.assertEqual(p2.fullness, 100, "Thrall's pet has zero fullness decay")
                T.assertEqual(p2.mood, 100, "Thrall's pet has zero mood decay")
            end,
        },
        {
            name = "returns detached read-only deep copies from ListAccountPets and clears dangling activeByChar pointers",
            fn = function()
                local ns = loadAzerotchi({ now = 5000, playerName = "Jaina", realmName = "Forever" })
                local p1 = ns.Store.AdoptEgg("galestrider", "Ember", 5000, "Arthas-Forever")
                local db = ns.Store.GetDB()
                db.activeByChar["Uther-Forever"] = p1.id -- invalid cross-character pointer

                ns.Store.Init(5000)

                T.assertEqual(ns.Store.GetActivePet("Arthas-Forever").id, p1.id, "Arthas retains Ember")
                T.assertEqual(ns.Store.GetActivePet("Uther-Forever"), nil, "invalid cross-character pointer cleared cleanly")

                -- Detached deep copies in ListAccountPets cannot mutate stored records
                local snap = ns.Store.ListAccountPets()
                snap[1].ownerChar = "Hacker-Forever"
                snap[1].log[#snap[1].log + 1] = { ts = 9999, kind = "world", text = "Mutated" }
                T.assertEqual(db.pets[p1.id].ownerChar, "Arthas-Forever", "mutating ListAccountPets snapshot does not alter persisted ownerChar")
                T.assertTrue(#db.pets[p1.id].log ~= #snap[1].log, "mutating nested log in snapshot does not alter persisted pet")
            end,
        },
        {
            name = "handles secret UnitName safely without branching before issecretvalue",
            fn = function()
                local ns = loadAzerotchi({ playerName = "Aeloria", realmName = "Forever" })
                -- Prime cached char key out of combat.
                T.assertEqual(ns.Store.GetCharKey(), "Aeloria-Forever", "caches normal char key")

                local secretToken = {}
                _G.issecretvalue = function(v)
                    return v == secretToken
                end
                _G.UnitName = function()
                    return secretToken
                end
                T.assertEqual(ns.Store.GetCharKey(), "Aeloria-Forever", "falls back to cached char key when secret")
            end,
        },
        {
            name = "resumes paused pets on login with zero decay while preserving offline decay for last active pet",
            fn = function()
                local ns, env = loadAzerotchi({ now = 10000 })
                local pA = ns.Store.AdoptEgg("gryphon", "Sky", 10000, "CharA-Forever")
                local pB = ns.Store.AdoptEgg("wyvern", "Fang", 10000, "CharB-Forever")
                pA.stage = "baby"
                pB.stage = "baby"

                -- CharB plays for 3 hours (parking Sky on CharA).
                ns.Store.ActivateSessionPet(10000, "CharB-Forever")
                env.setNow(10000 + 3 * 3600)
                ns.Store.TickActivePet(env.getNow(), { charKey = "CharB-Forever" })
                pA.paused = true

                -- CharA logs in after another 2 hours: Sky was paused, so zero decay on resume!
                env.setNow(10000 + 5 * 3600)
                local resumed = ns.Store.ActivateSessionPet(env.getNow(), "CharA-Forever")
                T.assertEqual(resumed.id, pA.id, "resumed Sky for CharA")
                ns.Store.TickActivePet(env.getNow(), { charKey = "CharA-Forever" })
                T.assertEqual(pA.fullness, 100, "paused pet incurs zero decay on login resume")

                -- Now CharA logs out and logs back in 2 hours later: Sky WAS the last active pet, so offline decay applies.
                env.setNow(env.getNow() + 2 * 3600)
                ns.Store.ActivateSessionPet(env.getNow(), "CharA-Forever")
                ns.Store.TickActivePet(env.getNow(), { charKey = "CharA-Forever" })
                T.assertTrue(pA.fullness < 100, "last active pet accrues legitimate offline decay on relog")
            end,
        },
        {
            name = "ticks outgoing legacy pet on switch and does not reset lastTickAt when re-selecting active pet",
            fn = function()
                local ns, env = loadAzerotchi({ now = 10000 })
                local p1 = ns.Store.AdoptEgg("gryphon", "Sky", 10000, "CharA-Forever")
                -- Simulate a legacy character with a second pet already in SavedVariables
                local db = ns.Store.GetDB()
                local p2 = ns.Sim.CreatePet({ id = "pet-2", name = "Bloop", species = "murloc", now = 10000 })
                p2.ownerChar = "CharA-Forever"
                p2.paused = false
                db.pets["pet-2"] = p2
                db.petOrder[#db.petOrder + 1] = "pet-2"
                db.activeByChar["CharA-Forever"] = "pet-2"
                p1.paused = true
                p1.stage = "baby"
                p2.stage = "baby"
                p2.growthXP = ns.Sim.STAGE_ADULT_XP - 10

                -- Re-selecting the already-active pet after 1 hour must NOT wipe lastTickAt.
                env.setNow(10000 + 3600)
                ns.Store.SetActivePet(p2.id, env.getNow(), "CharA-Forever")
                T.assertEqual(p2.lastTickAt, 10000, "re-selecting active pet preserves lastTickAt")

                -- Switching to p1 ticks outgoing p2 first (which evolves p2 to adult!) and pauses p2.
                ns.Store.SetActivePet(p1.id, env.getNow(), "CharA-Forever")
                T.assertEqual(p2.stage, "adult", "outgoing pet ticked and evolved before switch")
                T.assertTrue(p2.paused, "outgoing pet marked paused")
                T.assertFalse(p1.paused, "newly active pet unpaused")
            end,
        },
        {
            name = "checks previous companion into Daycare on adoption, restores stats on rest, preserves XP/Wardrobe/Journal, and keeps optional release confirmation (#352)",
            fn = function()
                local ns, env = loadAzerotchi({ now = 15000 })
                local p1 = ns.Store.AdoptEgg("gryphon", "Pip", 15000, "Aeloria-Forever")
                local altPet = ns.Store.AdoptEgg("wyvern", "Cinder", 15000, "Thrall-Forever")
                p1.stage = "adult"
                p1.growthXP = 750
                p1.fullness = 50
                p1.energy = 60
                p1.mood = 55
                ns.Store.UnlockMilestone(ns.Milestones.GetByCosmetic("dungeon_crown").id, p1, 15001)
                ns.Store.SetEquippedCosmetic("dungeon_crown", p1)
                ns.Store.AddLog(p1, "world", "Cleared Deadmines", "Dungeon", 15002)
                local origLogCount = #ns.Store.GetLog(p1)

                -- Opening AdoptionUI while a companion exists opens the Egg Picker directly with a friendly Daycare notice
                ns.AdoptionUI.Show()
                T.assertTrue(ns.AdoptionUI.IsShown(), "AdoptionUI opens egg picker directly when pet exists")
                T.assertFalse(ns.AdoptionUI.IsReleasePromptShown(), "no forced dismissal prompt when adopting a new egg")
                local af = env.frames["AzerotchiAdoptionFrame"]
                T.assertTrue(string.find(af._nameErrorFS.text or "", "relax in Daycare", 1, true) ~= nil, "shows friendly Daycare notice in AdoptionUI")
                ns.AdoptionUI.Hide()

                -- Adopting a second egg checks Pip into Daycare without releasing her
                local p2 = ns.Store.AdoptEgg("moonkin", "Murky", 15010, "Aeloria-Forever")
                T.assertNotNil(p2, "second egg adopted cleanly")
                T.assertTrue(p1.paused, "Pip paused in Daycare")
                T.assertTrue(ns.Store.IsPetInDaycare(p1.id), "Pip is in Daycare")
                T.assertEqual(ns.Store.GetActivePet("Aeloria-Forever").id, p2.id, "Murky is now active")
                local savedXP = p1.growthXP

                -- After 2 hours in Daycare, bringing Pip back out gently restores stats while preserving XP, Wardrobe, and Journal
                T.assertTrue(ns.Store.SetActivePet(p1.id, 15010 + 7200, "Aeloria-Forever"), "brings Pip back out from Daycare")
                T.assertEqual(p1.growthXP, savedXP, "XP preserved across Daycare swap")
                T.assertEqual(ns.Store.GetEquippedCosmetic(p1), "dungeon_crown", "Wardrobe look preserved across Daycare swap")
                T.assertTrue(#ns.Store.GetLog(p1) >= origLogCount, "Journal log preserved across Daycare swap")
                T.assertTrue(p1.fullness > 50 and p1.energy > 60 and p1.mood > 55, "stats gently restored after resting in Daycare")
                T.assertTrue(p2.paused and ns.Store.IsPetInDaycare(p2.id), "Murky checked into Daycare")

                -- SendToDaycare rests active companion cleanly
                local sentOk = ns.Store.SendToDaycare(nil, 15010 + 7210, "Aeloria-Forever")
                T.assertTrue(sentOk, "SendToDaycare succeeds")
                T.assertEqual(ns.Store.GetActivePet("Aeloria-Forever"), nil, "no active companion after SendToDaycare")
                T.assertTrue(ns.Store.IsPetInDaycare(p1.id), "Pip resting in Daycare")

                -- Character-bound ownership: cannot activate, release, or clear journal log of another character's companion
                T.assertFalse(ns.Store.SetActivePet(altPet.id, 15010 + 7220, "Aeloria-Forever"), "cannot activate another character's pet")
                T.assertFalse((ns.Store.ReleasePet(altPet.id, 15010 + 7220, "Aeloria-Forever")), "cannot release another character's pet")
                T.assertFalse(ns.Store.ClearLog(altPet, "Aeloria-Forever"), "cannot clear journal log of another character's pet")
                T.assertTrue(#ns.Store.GetLog(altPet) > 0, "alt companion's journal log remains intact")

                -- Optional explicit release confirmation still works for your own companion (even while in Daycare)
                local releasedSeen = nil
                ns.Events.On("OnPetReleased", function(p) releasedSeen = p.id end)
                ns.AdoptionUI.PromptRelease({ adoptAfter = false, pet = p1 })
                T.assertTrue(ns.AdoptionUI.IsReleasePromptShown(), "PromptRelease opens confirmation modal")
                local confirmFrame = env.frames["AzerotchiReleaseConfirmFrame"]
                T.assertNotNil(confirmFrame and confirmFrame._keepBtn and confirmFrame._confirmBtn, "release confirmation buttons wired")
                confirmFrame._keepBtn.scripts.OnClick(confirmFrame._keepBtn)
                T.assertFalse(ns.AdoptionUI.IsReleasePromptShown(), "Keep closes release prompt")
                T.assertNotNil(ns.Store.GetPet(p1.id), "Keep preserves companion in Daycare")

                ns.AdoptionUI.PromptRelease({ adoptAfter = false, pet = p1 })
                confirmFrame._confirmBtn.scripts.OnClick(confirmFrame._confirmBtn)
                T.assertFalse(ns.AdoptionUI.IsReleasePromptShown(), "Let Go closes release prompt")
                T.assertEqual(releasedSeen, p1.id, "OnPetReleased emitted on confirm click")
                T.assertEqual(ns.Store.GetPet(p1.id), nil, "Pip removed after explicit release")
                T.assertEqual(#ns.Store.ListReleasedPets(), 1, "memorial entry recorded in releasedPets")
                T.assertEqual(ns.Store.ListReleasedPets()[1].name, "Pip", "memorial remembers Pip")
            end,
        },
        {
            name = "caps each character at 3 companions (1 Active + 2 Daycare) while keeping alts independent (#362)",
            fn = function()
                local ns, env = loadAzerotchi({ now = 25000, playerName = "Aeloria", realmName = "Forever" })
                T.assertEqual(ns.Store.MAX_PETS_PER_CHAR, 3, "MAX_PETS_PER_CHAR is 3")

                local a1 = ns.Store.AdoptEgg("gryphon", "Sky", 25000, "Aeloria-Forever")
                local a2 = ns.Store.AdoptEgg("ram", "Wooly", 25010, "Aeloria-Forever")
                local a3 = ns.Store.AdoptEgg("galestrider", "Ember", 25020, "Aeloria-Forever")
                T.assertNotNil(a1 and a2 and a3, "character can adopt 3 companions (1 Active + 2 Daycare)")
                T.assertEqual(#ns.Store.ListPets("Aeloria-Forever"), 3, "Aeloria has 3 companions")
                T.assertTrue(ns.Store.IsPetInDaycare(a1.id) and ns.Store.IsPetInDaycare(a2.id), "first 2 rest in Daycare")
                T.assertEqual(ns.Store.GetActivePet("Aeloria-Forever").id, a3.id, "3rd companion is Active")

                -- Adopting a 4th on the same character is rejected cleanly with "full"
                local blocked, err, errMsg = ns.Store.AdoptEgg("wolf", "Fang", 25030, "Aeloria-Forever")
                T.assertEqual(blocked, nil, "4th companion on same character rejected")
                T.assertEqual(err, "full", "rejection reason is 'full'")
                T.assertTrue(type(errMsg) == "string" and string.find(errMsg, "3 companions", 1, true) ~= nil, "clear error message")
                T.assertEqual(#ns.Store.ListPets("Aeloria-Forever"), 3, "roster unchanged at 3")
                T.assertEqual(ns.Store.GetActivePet("Aeloria-Forever").id, a3.id, "active pet untouched on rejection")

                -- AdoptionUI shows full notice and disables Adopt button when at 3/3
                ns.AdoptionUI.Show()
                local af = env.frames["AzerotchiAdoptionFrame"]
                T.assertTrue(string.find(af._nameErrorFS.text or "", "3 / 3", 1, true) ~= nil, "AdoptionUI shows 3/3 full warning")
                T.assertTrue(string.find(af._adoptBtn._txt.text or "", "Slots Full", 1, true) ~= nil, "Adopt button shows Slots Full")
                ns.AdoptionUI.Hide()

                -- Daycare header reflects 3 / 3 Companions
                ns.MenagerieUI.Show()
                local mf = env.frames["AzerotchiMenagerieFrame"]
                T.assertTrue(string.find(mf._adoptBtn._txt.text or "", "Slots Full", 1, true) ~= nil, "Daycare Adopt button shows Slots Full")
                ns.MenagerieUI.Hide()

                -- A different character on the same account independently gets their own 3 slots
                local b1 = ns.Store.AdoptEgg("wolf", "Fang", 25040, "Thrall-Forever")
                local b2 = ns.Store.AdoptEgg("wyvern", "Zephyr", 25050, "Thrall-Forever")
                local b3 = ns.Store.AdoptEgg("raptor", "Snap", 25060, "Thrall-Forever")
                T.assertNotNil(b1 and b2 and b3, "alt character independently gets 3 slots")
                T.assertEqual(#ns.Store.ListPets("Thrall-Forever"), 3, "Thrall has 3 companions")
                T.assertEqual(#ns.Store.ListAccountPets(), 6, "account-wide total is uncapped (6 across 2 characters)")
                local b4, bErr = ns.Store.AdoptEgg("moonkin", "Hooty", 25070, "Thrall-Forever")
                T.assertEqual(b4, nil, "alt is also capped at 3")
                T.assertEqual(bErr, "full", "alt 4th adoption returns 'full'")

                -- Releasing 1 companion while AdoptionUI is open live-refreshes the Adopt button and notice
                ns.AdoptionUI.Show()
                T.assertTrue((ns.Store.ReleasePet(a1.id, 25080, "Aeloria-Forever")), "released 1 Daycare companion")
                T.assertEqual(#ns.Store.ListPets("Aeloria-Forever"), 2, "Aeloria now at 2/3")
                T.assertTrue(string.find(af._adoptBtn._txt.text or "", "Adopt ", 1, true) ~= nil, "open AdoptionUI live-refreshes Adopt button on OnPetReleased")
                ns.AdoptionUI.Hide()
                local a4 = ns.Store.AdoptEgg("moonkin", "Hooty", 25090, "Aeloria-Forever")
                T.assertNotNil(a4, "adopting succeeds once a slot is freed")
                T.assertEqual(#ns.Store.ListPets("Aeloria-Forever"), 3, "Aeloria back at 3/3")
            end,
        },
    })

    T.suite("Azerotchi Slash Commands", {
        {
            name = "exposes only essential /tchi commands (show, hide, status, settings, help) and rejects culled subcommands (#393)",
            fn = function()
                local ns, env = loadAzerotchi({ now = 20000 })
                ns.ShellUI.Init()
                ns.SettingsUI.Init()

                -- /tchi and /tchi show bring back the shell; /tchi hide hides it
                ns.Commands.Handle("hide")
                T.assertFalse(ns.ShellUI.IsShown(), "/tchi hide hides the shell")
                ns.Commands.Handle("")
                T.assertTrue(ns.ShellUI.IsShown(), "bare /tchi shows the shell")
                ns.Commands.Handle("hide")
                ns.Commands.Handle("show")
                T.assertTrue(ns.ShellUI.IsShown(), "/tchi show shows the shell")

                local function clearPrinted()
                    for i = #env.printed, 1, -1 do
                        env.printed[i] = nil
                    end
                end

                -- /tchi status prints friendly UI hint when no companion is adopted, and live stats when adopted
                clearPrinted()
                ns.Commands.Handle("status")
                T.assertTrue(
                    #env.printed >= 1
                        and string.find(env.printed[1], "/tchi show", 1, true) ~= nil
                        and string.find(env.printed[1], "Adopt an Egg", 1, true) ~= nil,
                    "empty status tells player how to show the shell and click Adopt an Egg"
                )

                local pet = ns.Store.AdoptEgg("gryphon", "Pip", 20000)
                pet.growthXP = ns.Sim.STAGE_BABY_XP - 5
                env.setNow(20000 + 3600)
                clearPrinted()
                ns.Commands.Handle("status")
                T.assertEqual(pet.stage, "baby", "/tchi status ticks active pet before printing")
                local sawStatus = false
                for i = 1, #env.printed do
                    if string.find(env.printed[i], "Pip", 1, true) and string.find(env.printed[i], "Fullness:", 1, true) then
                        sawStatus = true
                    end
                end
                T.assertTrue(sawStatus, "/tchi status prints companion summary")

                -- /tchi help prints concise help
                clearPrinted()
                ns.Commands.Handle("help")
                T.assertTrue(#env.printed >= 4 and #env.printed <= 8, "/tchi help is concise")

                -- Removed UI-duplicating subcommands print Unknown command instead of mutating state
                local removed = { "adopt gryphon X", "feed", "pet", "nap", "dance", "roam", "contain", "mini", "wardrobe", "milestones", "daycare", "rename Foo", "release", "list", "switch Pip" }
                for i = 1, #removed do
                    clearPrinted()
                    ns.Commands.Handle(removed[i])
                    T.assertTrue(
                        #env.printed == 1 and string.find(env.printed[1], "Unknown command", 1, true) ~= nil,
                        "culled command '" .. removed[i] .. "' reports Unknown command"
                    )
                end
            end,
        },
    })

    T.suite("Azerotchi Assets & Sprite Animator", {
        {
            name = "computes exact UV texcoords for eggs, baby/adult pets, flipX, overlays, and backdrops",
            fn = function()
                local ns = loadAzerotchi()

                -- Egg coords: mystery is row 5 (of 32), frame 2 is col 1 (of 4)
                local eTex, eu1, eu2, ev1, ev2 = ns.Assets.GetEggTexCoords("mystery", 2)
                T.assertEqual(eTex, ns.Assets.TEXTURES.eggs, "uses eggs texture")
                T.assertEqual(eu1, 0.25, "egg u1")
                T.assertEqual(eu2, 0.50, "egg u2")
                T.assertEqual(ev1, 5 / 32, "egg v1")
                T.assertEqual(ev2, 6 / 32, "egg v2")

                local _, _, _, gv1, gv2 = ns.Assets.GetEggTexCoords("galestrider", 4)
                T.assertEqual(gv1, 11 / 32, "galestrider egg v1")
                T.assertEqual(gv2, 12 / 32, "galestrider egg v2")

                local _, _, _, pv1, pv2 = ns.Assets.GetEggTexCoords("pug", 1)
                T.assertEqual(pv1, 16 / 32, "pug egg v1")
                T.assertEqual(pv2, 17 / 32, "pug egg v2")

                -- Baby vs Adult pet coords + flipX mirroring
                local bTex, bu1, bu2, bv1, bv2 = ns.Assets.GetPetTexCoords("murloc", "baby", "happy", 1, false)
                T.assertEqual(bTex, ns.Assets.TEXTURES.pets.murloc, "uses murloc texture")
                T.assertEqual(bu1, 0, "baby col 0 u1")
                T.assertEqual(bu2, 1 / 8, "baby col 0 u2")
                T.assertEqual(bv1, 1 / ns.Assets.ANIM_ROW_COUNT, "happy row 1 v1")
                T.assertEqual(bv2, 2 / ns.Assets.ANIM_ROW_COUNT, "happy row 1 v2")

                local _, au1, au2 = ns.Assets.GetPetTexCoords("murloc", "adult", "happy", 1, true)
                T.assertEqual(au1, 5 / 8, "adult flipped u1 swapped")
                T.assertEqual(au2, 4 / 8, "adult flipped u2 swapped")

                -- Overlays & backdrops
                local oTex, ou1, ou2, ov1, ov2 = ns.Assets.GetOverlayTexCoords("confetti")
                T.assertEqual(oTex, ns.Assets.TEXTURES.overlays, "uses overlays texture")
                T.assertEqual(ou1, 0.25, "confetti col 1 u1")
                T.assertEqual(ou2, 0.50, "confetti col 1 u2")
                T.assertEqual(ov1, 2 / 16, "confetti row 2 v1")
                T.assertEqual(ov2, 3 / 16, "confetti row 2 v2")

                local bgTex, bgu1, bgu2, bgv1, bgv2 = ns.Assets.GetBackdropTexCoords("dungeon")
                T.assertEqual(bgTex, ns.Assets.TEXTURES.backdrops, "uses backdrops texture")
                T.assertEqual(bgu1, 1 / 4, "dungeon col 1")
                T.assertEqual(bgu2, 2 / 4, "dungeon col 1 end")
                T.assertEqual(bgv1, 1 / 4, "dungeon row 1")
                T.assertEqual(bgv2, 2 / 4, "dungeon row 1 end")
            end,
        },
        {
            name = "plays expressive one-shot reactions with priority and returns to base mood state",
            fn = function()
                local ns = loadAzerotchi()
                local anim = ns.Animator.Create({ species = "whelpling", stage = "adult", baseState = "idle" })

                -- Trigger death reaction (priority 50, float motion, spirit_wisp overlay, graveyard backdrop)
                T.assertTrue(anim:TriggerReaction("death", 2.0), "triggered death reaction")
                local s1 = anim:Step(0.25)
                T.assertEqual(s1.reactionId, "death", "active reaction is death")
                T.assertEqual(s1.overlayId, "spirit_wisp", "uses spirit_wisp overlay")
                T.assertEqual(s1.backdrop, "graveyard", "uses graveyard backdrop")
                T.assertTrue(s1.petAlpha < 1.0, "spirit form uses translucent petAlpha")
                T.assertTrue(s1.offsetX ~= 0, "float produces gentle horizontal drift")

                -- Lower-priority fishing & celebration reactions cannot interrupt Spirit death (priority 80)
                T.assertFalse(anim:TriggerReaction("fishing"), "lower-priority reaction blocked")
                T.assertFalse(anim:TriggerReaction("dungeon_clear", 1.0), "celebration cannot replace Spirit death")
                -- Higher-priority death_faint (priority 85) CAN override
                T.assertTrue(anim:TriggerReaction("death_faint", 1.0), "higher-priority death_faint overrides")
                local s2 = anim:Step(0.2)
                T.assertEqual(s2.reactionId, "death_faint", "active reaction is death_faint")

                -- After remaining duration expires, automatically returns to baseState
                local s3 = anim:Step(1.0)
                T.assertEqual(s3.reactionId, "idle", "returned to base idle state after expiry")
            end,
        },
        {
            name = "applies texcoords and motion offsets cleanly to WoW Texture regions",
            fn = function()
                local ns = loadAzerotchi()
                local anim = ns.Animator.Create({ species = "gryphon", stage = "baby", baseState = "idle" })
                anim:TriggerReaction("eat", 2.0)
                anim:Step(0.2)

                local petCalls = { tex = nil, uv = nil, pt = nil }
                local ovCalls = { tex = nil, shown = false, alpha = 0 }
                local petTex = {
                    SetTexture = function(_, t) petCalls.tex = t end,
                    SetTexCoord = function(_, u1, u2, v1, v2) petCalls.uv = { u1, u2, v1, v2 } end,
                    ClearAllPoints = function() end,
                    SetPoint = function(_, p, _, _, x, y) petCalls.pt = { p, x, y } end,
                }
                local ovTex = {
                    SetTexture = function(_, t) ovCalls.tex = t end,
                    SetTexCoord = function() end,
                    SetAlpha = function(_, a) ovCalls.alpha = a end,
                    ClearAllPoints = function() end,
                    SetPoint = function() end,
                    Show = function() ovCalls.shown = true end,
                    Hide = function() ovCalls.shown = false end,
                }

                anim:ApplyToTextures(petTex, ovTex, {}, 0, 0, 18, 18)
                T.assertEqual(petCalls.tex, ns.Assets.TEXTURES.pets.gryphon, "applied gryphon texture")
                T.assertTrue(petCalls.uv ~= nil, "applied pet texcoords")
                T.assertEqual(ovCalls.tex, ns.Assets.TEXTURES.overlays, "applied overlay texture")
                T.assertTrue(ovCalls.shown, "showed snack overlay during eat reaction")
                T.assertTrue(ovCalls.alpha > 0, "overlay visible alpha")
            end,
        },
        {
            name = "preserves excess dt across reaction expiry and immediately clears stale motion on state change",
            fn = function()
                local ns = loadAzerotchi()

                -- Excess dt preservation: 1s reaction + Step(2) matches Step(1) twice
                local a1 = ns.Animator.Create({ species = "moonkin", stage = "adult", baseState = "idle" })
                a1:TriggerReaction("eat", 1.0)
                local snapBig = a1:Step(2.0)

                local a2 = ns.Animator.Create({ species = "moonkin", stage = "adult", baseState = "idle" })
                a2:TriggerReaction("eat", 1.0)
                a2:Step(1.0)
                local snapSplit = a2:Step(1.0)

                T.assertEqual(snapBig.reactionId, "idle", "big step returned to idle")
                T.assertEqual(snapBig.frameIndex, snapSplit.frameIndex, "big step and split steps land on same idle frame")

                -- Immediate snapshot refresh after ClearReaction without another Step
                local a3 = ns.Animator.Create({ species = "gryphon", stage = "baby", baseState = "idle" })
                a3:TriggerReaction("dance", 5.0)
                local dancing = a3:Step(0.6)
                T.assertTrue(dancing.offsetX ~= 0 or dancing.offsetY ~= 0 or dancing.u1 > dancing.u2, "dance has motion/flip")

                a3:ClearReaction()
                local cleared = a3:GetRenderSnapshot()
                T.assertEqual(cleared.reactionId, "idle", "immediately reports idle")
                T.assertEqual(cleared.offsetX, 0, "no stale dance offsetX")
                T.assertEqual(cleared.offsetY, 0, "no stale dance offsetY")
                T.assertTrue(cleared.u1 < cleared.u2, "no stale dance flipX")
            end,
        },
        {
            name = "resolves side-profile cosmetic sprites, head-anchor offsets & facing flips on walk_side (#356)",
            fn = function()
                local ns = loadAzerotchi({ now = 5000 })
                ns.Store.Init(5000)
                local pet = ns.Store.AdoptEgg("ram", "Fluffy", 5000)
                pet.stage = "adult"
                ns.Store.UnlockMilestone("merrymaker", pet, 5001)
                ns.Store.SetEquippedCosmetic("winter_hat")

                -- Front-facing idle uses front cell 0 (row 0 -> v1 = 0) with cosmeticX = 0
                local anim = ns.Animator.Create({ species = "ram", stage = "adult", baseState = "idle" })
                local frontSnap = anim:GetRenderSnapshot()
                T.assertEqual(frontSnap.cosmeticId, "winter_hat", "front idle renders winter_hat")
                T.assertEqual(frontSnap.cv1, 0, "front idle uses front-facing cell 0 (row 0)")
                T.assertTrue(frontSnap.cu1 < frontSnap.cu2, "front idle UVs are unflipped")
                T.assertEqual(frontSnap.cosmeticX, 0, "front idle cosmeticX is centered at 0")

                -- Right-facing walk_side uses side-profile cell 32 (row 8 -> v1 = 8/16 = 0.5) & +2px forward anchor
                anim:SetBaseState("walk")
                anim:SetFacing(1)
                local rightSnap = anim:GetRenderSnapshot()
                T.assertEqual(rightSnap.cosmeticId, "winter_hat", "walk_side renders winter_hat")
                T.assertEqual(rightSnap.cv1, 8 / 16, "walk_side resolves side-profile cell 32 (row 8)")
                T.assertTrue(rightSnap.cu1 < rightSnap.cu2, "facing right keeps side-profile UVs unflipped")
                T.assertEqual(rightSnap.cosmeticX, 2, "facing right shifts worn hat +2px onto side-profile head")

                -- Left-facing walk_side mirrors UVs (cu1 > cu2) and negates cosmeticX to -2px
                anim:SetFacing(-1)
                local leftSnap = anim:GetRenderSnapshot()
                T.assertEqual(leftSnap.cv1, 8 / 16, "facing left still uses side-profile cell 32")
                T.assertTrue(leftSnap.cu1 > leftSnap.cu2, "facing left mirrors cosmetic UVs horizontally")
                T.assertEqual(leftSnap.cosmeticX, -2, "facing left shifts worn hat -2px onto left-facing head")
            end,
        },
        {
            name = "cycles 4 varied idle animations smoothly at cycle boundaries and yields immediately to reactions (#395)",
            fn = function()
                local ns = loadAzerotchi()
                local variants = ns.Assets.IDLE_VARIANTS
                T.assertTrue(type(variants) == "table" and #variants >= 3, "at least 3 varied idle animations registered")

                -- Every idle variant row maps to valid UVs and head-bob offsets
                for i = 1, #variants do
                    local v = variants[i]
                    local row = ns.Assets.ANIM_ROWS[v.anim]
                    T.assertTrue(type(row) == "number" and row >= 16, v.anim .. " has dedicated sprite row")
                    local tex, _, _, v1, v2 = ns.Assets.GetPetTexCoords("galestrider", "adult", v.anim, 1, false)
                    T.assertNotNil(tex, v.anim .. " resolves texture")
                    T.assertEqual(v1, row / ns.Assets.ANIM_ROW_COUNT, v.anim .. " v1 matches row")
                    T.assertEqual(v2, (row + 1) / ns.Assets.ANIM_ROW_COUNT, v.anim .. " v2 matches row")
                end

                local anim = ns.Animator.Create({ species = "galestrider", stage = "adult", baseState = "idle" })
                T.assertEqual(anim:GetActiveIdleAnim(), nil, "starts in neutral idle")

                -- Dwell remaining > 0 stays in neutral idle even at cycle boundary
                anim.idleDwellRemaining = 2.0
                anim:Step(0.5)
                T.assertEqual(anim:GetActiveIdleAnim(), nil, "stays neutral while dwell remains")

                -- Once dwell expires, waits for neutral cycle boundary (frame 1) before starting an idle variant
                anim.idleDwellRemaining = 0.05
                local firstVariant = nil
                for _ = 1, 30 do
                    anim:Step(0.1)
                    if anim:GetActiveIdleAnim() then
                        firstVariant = anim:GetActiveIdleAnim()
                        break
                    end
                end
                T.assertNotNil(firstVariant, "triggers an idle variant smoothly at cycle boundary")
                local snap = anim:GetRenderSnapshot()
                local expectedRow = ns.Assets.ANIM_ROWS[firstVariant]
                T.assertEqual(snap.v1, expectedRow / ns.Assets.ANIM_ROW_COUNT, "renders active idle variant row")

                -- Letting the variant finish returns cleanly to neutral idle frame 1
                anim:Step(3.0)
                T.assertEqual(anim:GetActiveIdleAnim(), nil, "returns cleanly to neutral idle after variant completes")
                T.assertEqual(anim:GetRenderSnapshot().v1, 0, "back on neutral idle row 0")

                -- Next idle variant never repeats the exact same variant back-to-back
                anim.idleDwellRemaining = 0.05
                local secondVariant = nil
                for _ = 1, 30 do
                    anim:Step(0.1)
                    if anim:GetActiveIdleAnim() then
                        secondVariant = anim:GetActiveIdleAnim()
                        break
                    end
                end
                T.assertNotNil(secondVariant, "triggers a second idle variant")
                T.assertTrue(secondVariant ~= firstVariant, "does not repeat the same idle variant twice in a row")

                -- Triggering a reaction interrupts the idle variant immediately
                T.assertTrue(anim:TriggerReaction("pet_boop", 2.0), "reaction interrupts idle variant")
                T.assertEqual(anim:GetActiveIdleAnim(), nil, "active idle variant cleared on reaction")

                -- Eggs never trigger hatched idle variants
                local eggAnim = ns.Animator.Create({ species = "gryphon", stage = "egg", baseState = "idle" })
                eggAnim.idleDwellRemaining = 0
                for _ = 1, 20 do
                    eggAnim:Step(0.2)
                    T.assertEqual(eggAnim:GetActiveIdleAnim(), nil, "egg stays on egg sprite without idle variants")
                end

                -- Happy baseState dwells on neutral idle (preserving sparkle overlay, zero bob snap) and transitions smoothly
                local happyAnim = ns.Animator.Create({ species = "galestrider", stage = "adult", baseState = "happy" })
                happyAnim.idleDwellRemaining = 2.0
                local hDwell = happyAnim:Step(0.2)
                T.assertEqual(hDwell.reactionId, "happy", "happy mood identity preserved")
                T.assertEqual(hDwell.overlayId, "sparkle", "happy sparkle overlay preserved during dwell")
                T.assertEqual(hDwell.v1, 0, "happy dwell renders neutral idle row 0 for seamless transitions")
                T.assertEqual(hDwell.offsetY, 0, "happy dwell has zero bobbing snap before/after idle variant")
                happyAnim.idleDwellRemaining = 0.05
                local hVariant = nil
                for _ = 1, 30 do
                    happyAnim:Step(0.1)
                    if happyAnim:GetActiveIdleAnim() then
                        hVariant = happyAnim:GetActiveIdleAnim()
                        break
                    end
                end
                T.assertNotNil(hVariant, "happy baseState smoothly enters an idle variant")
                happyAnim:Step(3.0)
                T.assertEqual(happyAnim:GetActiveIdleAnim(), nil, "happy baseState returns smoothly to dwell after variant")
                T.assertEqual(happyAnim:GetRenderSnapshot().v1, 0, "happy returns to neutral row 0 without snapping")

                -- Combat immediately suppresses/clears idle variants even when no combat reaction is active
                local origIsInCombat = ns.Hooks.IsInCombat
                ns.Hooks.IsInCombat = function() return true end
                happyAnim.idleDwellRemaining = 0
                for _ = 1, 15 do
                    happyAnim:Step(0.2)
                    T.assertEqual(happyAnim:GetActiveIdleAnim(), nil, "combat suppresses idle variants even without combat gear")
                end
                ns.Hooks.IsInCombat = origIsInCombat
            end,
        },
        {
            name = "Constants tables define unique non-empty values that resolve to real milestones and rarities (#412)",
            fn = function()
                local ns = loadAzerotchi()
                local C = ns.C
                T.assertNotNil(C, "ns.C constants table loaded")

                local groups = {
                    "EVENT", "STAGE", "MOOD", "CARE", "CARE_BLOCK",
                    "CARE_DISABLED_REASON", "CONTAIN_REASON", "SLOT",
                    "HUB_TAB", "RARITY", "MILESTONE_CATEGORY", "MILESTONE_ID",
                    "LOG_CATEGORY", "STAT",
                }
                for _, gName in ipairs(groups) do
                    local tbl = C[gName]
                    T.assertEqual(type(tbl), "table", "C." .. gName .. " is a table")
                    local seen = {}
                    local count = 0
                    for k, v in pairs(tbl) do
                        count = count + 1
                        T.assertEqual(type(v), "string", "C." .. gName .. "." .. k .. " is a string")
                        T.assertTrue(v ~= "", "C." .. gName .. "." .. k .. " is non-empty")
                        T.assertFalse(seen[v], "C." .. gName .. " has no duplicate value '" .. v .. "'")
                        seen[v] = true
                    end
                    T.assertTrue(count > 0, "C." .. gName .. " is non-empty")
                end

                for k, id in pairs(C.MILESTONE_ID) do
                    T.assertNotNil(ns.Milestones.Get(id), "C.MILESTONE_ID." .. k .. " ('" .. id .. "') resolves to a real milestone")
                end
                for k, r in pairs(C.RARITY) do
                    T.assertNotNil(ns.Milestones.RARITIES[r], "C.RARITY." .. k .. " ('" .. r .. "') resolves to a real rarity")
                end

                -- Guard persisted SavedVariables milestone IDs & stat keys against accidental renames
                T.assertEqual(C.MILESTONE_ID.ALL_GROWN_UP, "all_grown_up", "all_grown_up persisted ID")
                T.assertEqual(C.MILESTONE_ID.SALTY_SIDEKICK, "salty_sidekick", "salty_sidekick persisted ID")
                T.assertEqual(C.MILESTONE_ID.DING_60, "ding_60", "ding_60 persisted ID")
                T.assertEqual(C.MILESTONE_ID.FULL_MENAGERIE, "full_menagerie", "full_menagerie persisted ID")
                T.assertEqual(C.MILESTONE_ID.MENAGERIE_KEEPER, "menagerie_keeper", "menagerie_keeper persisted ID")
                T.assertEqual(C.MILESTONE_ID.BOSS_HOGGER, "boss_hogger", "boss_hogger persisted ID")
                T.assertEqual(C.MILESTONE_ID.BOSS_COREHOUND, "boss_corehound", "boss_corehound persisted ID")
                T.assertEqual(C.MILESTONE_ID.BOSS_ONYXIA, "boss_onyxia", "boss_onyxia persisted ID")
                T.assertEqual(C.MILESTONE_ID.BOSS_RAGNAROS, "boss_ragnaros", "boss_ragnaros persisted ID")
                T.assertEqual(C.STAT.BOSS_HOGGER, "boss_hogger", "boss_hogger persisted stat key")
                T.assertEqual(C.STAT.BOSS_COREHOUND, "boss_corehound", "boss_corehound persisted stat key")
                T.assertEqual(C.STAT.BOSS_ONYXIA, "boss_onyxia", "boss_onyxia persisted stat key")
                T.assertEqual(C.STAT.BOSS_RAGNAROS, "boss_ragnaros", "boss_ragnaros persisted stat key")
                T.assertEqual(C.STAT.QUESTS, "quests", "quests persisted stat key")
                T.assertEqual(C.STAT.DUNGEONS, "dungeons", "dungeons persisted stat key")
                T.assertEqual(C.STAT.FISH, "fish", "fish persisted stat key")
            end,
        },
        {
            name = "Performance guards: Animator dirty-checking, anchor memoization, and Events fast path",
            fn = function()
                local ns = loadAzerotchi()
                local anim = ns.Animator.Create({ species = "gryphon", stage = "adult", baseState = "idle" })
                local counts = { tex = 0, uv = 0, pt = 0, vc = 0 }
                local petTex = {
                    SetTexture = function() counts.tex = counts.tex + 1 end,
                    SetTexCoord = function() counts.uv = counts.uv + 1 end,
                    SetDesaturated = function() end,
                    SetVertexColor = function() counts.vc = counts.vc + 1 end,
                    ClearAllPoints = function() end,
                    SetPoint = function() counts.pt = counts.pt + 1 end,
                }
                local anchor = {}

                anim:ApplyToTextures(petTex, nil, anchor, 0, 4)
                T.assertEqual(counts.tex, 1, "initial apply sets texture once")
                T.assertEqual(counts.uv, 1, "initial apply sets texcoords once")
                T.assertEqual(counts.pt, 1, "initial apply sets point once")
                T.assertEqual(counts.vc, 1, "initial apply sets vertex color once")

                -- Advance by a sub-frame delta (3 FPS idle -> 0.016s stays on frame 1 with motion=none)
                anim:Advance(0.016)
                anim:ApplyToTextures(petTex, nil, anchor, 0, 4)
                T.assertEqual(counts.tex, 1, "unchanged frame skips SetTexture")
                T.assertEqual(counts.uv, 1, "unchanged frame skips SetTexCoord")
                T.assertEqual(counts.pt, 1, "unchanged position skips SetPoint")
                T.assertEqual(counts.vc, 1, "unchanged tint skips SetVertexColor")

                -- Advance into frame 2 (> 0.34s at 3 FPS) -> texcoords update while texture & point stay cached
                anim:Advance(0.35)
                anim:ApplyToTextures(petTex, nil, anchor, 0, 4)
                T.assertEqual(counts.tex, 1, "same sprite sheet still skips SetTexture")
                T.assertEqual(counts.uv, 2, "frame advance updates SetTexCoord")
                T.assertEqual(counts.pt, 1, "static idle still skips SetPoint")

                -- Worn head anchor memoization returns the same cached table
                local a1 = ns.Assets.GetWornHeadAnchor("adult", "idle", "gryphon")
                local a2 = ns.Assets.GetWornHeadAnchor("adult", "idle", "gryphon")
                T.assertTrue(a1 == a2, "GetWornHeadAnchor memoizes repeated lookups")

                -- Events single-subscriber fast path
                ns.Events.Clear("PerfTestEvent")
                local received = nil
                ns.Events.On("PerfTestEvent", function(a, b) received = a .. ":" .. tostring(b) end)
                ns.Events.Emit("PerfTestEvent", "ok", 42)
                T.assertEqual(received, "ok:42", "single-subscriber Emit delivers all arguments")
                ns.Events.Clear("PerfTestEvent")
            end,
        },
        {
            name = "Storybook artStyle toggle, per-asset fallback, LINEAR UV gutter insets, and live UI refresh (#461)",
            fn = function()
                local ns, env = loadAzerotchi({ now = 25000 })
                local settings = ns.Store.GetSettings()
                T.assertEqual(settings.artStyle, "pixel", "artStyle defaults to pixel")
                T.assertEqual(ns.Store.GetArtStyle(), "pixel", "Store.GetArtStyle defaults to pixel")
                T.assertFalse(ns.Assets.IsStorybookEnabled(), "Storybook disabled by default")
                T.assertFalse(ns.Store.SetArtStyle("invalid"), "rejects invalid artStyle")

                -- Register mock migrated Storybook assets for one species/backdrop/cosmetic/egg/overlay + playpen
                ns.Assets.STORYBOOK_PETS.gryphon = {
                    texture = "Interface\\AddOns\\Azerotchi\\Species\\gryphon\\sprite_storybook.tga",
                    cols = 8,
                    rows = 20,
                    cellWidth = 128,
                    cellHeight = 128,
                    gutterPx = 2,
                    stageHeadAnchor = {
                        adult = { front = { dx = 2, dy = 5, scale = 1.1 } },
                        baby = { front = { dx = 1, dy = 3, scale = 0.9 } },
                    },
                    frameHeadBob = {
                        adult = {
                            idle = { { 0, 0 }, { 3, -1 }, { 3, 1 }, { 0, 0 } },
                        },
                    },
                }
                ns.Assets.STORYBOOK_BACKDROPS.forest = {
                    texture = "Interface\\AddOns\\Azerotchi\\Textures\\backdrops_storybook.tga",
                    col = 0,
                    row = 0,
                    cols = 4,
                    rows = 4,
                    texWidth = 1024,
                    texHeight = 1024,
                    gutterPx = 2,
                }
                ns.Assets.STORYBOOK_COSMETICS.dungeon_crown = {
                    texture = "Interface\\AddOns\\Azerotchi\\Textures\\cosmetics_storybook.tga",
                    cell = 0,
                    sideCell = 1,
                    backCell = 2,
                    cols = 4,
                    rows = 4,
                    cellWidth = 64,
                    cellHeight = 64,
                    gutterPx = 2,
                }
                ns.Assets.STORYBOOK_EGGS.gryphon = {
                    texture = "Interface\\AddOns\\Azerotchi\\Textures\\eggs_storybook.tga",
                    row = 0,
                    cols = 4,
                    rows = 1,
                    cellWidth = 128,
                    cellHeight = 128,
                    gutterPx = 2,
                }
                ns.Assets.STORYBOOK_OVERLAYS.sparkle = {
                    texture = "Interface\\AddOns\\Azerotchi\\Textures\\overlays_storybook.tga",
                    cell = 0,
                    cols = 4,
                    rows = 4,
                    cellWidth = 64,
                    cellHeight = 64,
                    gutterPx = 2,
                }
                ns.Assets.STORYBOOK_DAYCARE_PLAYPEN = {
                    texture = "Interface\\AddOns\\Azerotchi\\Textures\\daycare_playpen_storybook.tga",
                    u1 = 0,
                    u2 = 448 / 512,
                    v1 = 0,
                    v2 = 1,
                }

                -- While artStyle == "pixel", even migrated entries resolve to pixel + NEAREST
                local pxTex, pxU1, pxU2, pxV1, pxV2, pxFilter = ns.Assets.GetPetTexCoords("gryphon", "adult", "idle", 1, false)
                T.assertEqual(pxTex, ns.Assets.TEXTURES.pets.gryphon, "pixel mode uses pixel pet sheet")
                T.assertEqual(pxFilter, "NEAREST", "pixel mode uses NEAREST filter")
                T.assertEqual(pxU1, 4 / 8, "pixel mode uses exact unpadded u1")
                T.assertEqual(pxU2, 5 / 8, "pixel mode uses exact unpadded u2")
                T.assertEqual(pxV1, 0, "pixel mode uses exact unpadded v1")
                T.assertEqual(pxV2, 1 / 32, "pixel mode uses exact unpadded v2")

                -- Temporarily clear murloc in this isolated unit test to exercise unmigrated pet fallback
                ns.Assets.STORYBOOK_PETS.murloc = nil
                ns.Assets.STORYBOOK_RIGS.murloc = nil

                -- Adopt an adult gryphon (migrated) and an alt murloc (unmigrated) + unlock dungeon_crown
                local gryph = ns.Store.AdoptEgg("gryphon", "Aurelia", 25000, "Aeloria-Forever")
                gryph.stage = "adult"
                ns.Store.UnlockMilestone("dungeon_delver", gryph, 25001, "Aeloria-Forever")
                ns.Store.SetEquippedCosmetic("dungeon_crown", gryph)

                ns.Store.UnlockMilestone("salty_sidekick", gryph, 25002, "Aeloria-Forever")
                local murloc = ns.Store.AdoptEgg("murloc", "Murky", 25003, "Alt-Forever")
                murloc.stage = "adult"

                -- Open ShellUI, AdoptionUI, MenagerieUI, BackdropUI, SettingsUI
                ns.ShellUI.Init()
                ns.ShellUI.Show()
                ns.ShellUI.Refresh()
                ns.AdoptionUI.Init()
                ns.AdoptionUI.Show()
                ns.MenagerieUI.Init()
                ns.MenagerieUI.Show()
                ns.BackdropUI.Init()
                ns.BackdropUI.SetPanelVisible(true)
                ns.BackdropUI.Refresh()
                ns.SettingsUI.Init()

                local shell = env.frames.AzerotchiShellFrame
                T.assertEqual(shell._petTex.filterMode, "NEAREST", "ShellUI starts in NEAREST mode")

                -- Click the "Storybook" pill in SettingsUI
                local panel = ns.SettingsUI.GetPanel()
                T.assertNotNil(panel and panel._artStyleButtons and #panel._artStyleButtons == 2, "SettingsUI renders 2 artStyle pills")
                local sbBtn = panel._artStyleButtons[2]
                T.assertEqual(sbBtn.value, "storybook", "second pill is storybook")
                sbBtn.btn.scripts.OnClick(sbBtn.btn)

                T.assertEqual(ns.Store.GetArtStyle(), "storybook", "clicking Storybook pill updates artStyle")
                T.assertTrue(ns.Assets.IsStorybookEnabled(), "Storybook enabled after toggle")

                -- Migrated pet resolves Storybook texture, LINEAR filter, and 2px bleed-free UV gutter inset
                local sbTex, sbU1, sbU2, sbV1, sbV2, sbFilter = ns.Assets.GetPetTexCoords("gryphon", "adult", "idle", 1, false)
                T.assertEqual(sbTex, ns.Assets.STORYBOOK_PETS.gryphon.texture, "migrated pet uses Storybook sheet")
                T.assertEqual(sbFilter, "LINEAR", "migrated pet uses LINEAR filter")
                local eps = 1e-6
                T.assertTrue(math.abs(sbU1 - (4 / 8 + 2 / 1024)) < eps, "Storybook pet u1 has 2px gutter inset")
                T.assertTrue(math.abs(sbU2 - (5 / 8 - 2 / 1024)) < eps, "Storybook pet u2 has 2px gutter inset")
                T.assertTrue(math.abs(sbV1 - (0 + 2 / 2560)) < eps, "Storybook pet v1 has 2px gutter inset")
                T.assertTrue(math.abs(sbV2 - (1 / 20 - 2 / 2560)) < eps, "Storybook pet v2 has 2px gutter inset")

                -- flipX swaps gutter-inset UVs cleanly
                local _, flU1, flU2, _, _, flFilter = ns.Assets.GetPetTexCoords("gryphon", "adult", "idle", 1, true)
                T.assertEqual(flU1, sbU2, "flipped u1 equals unflipped u2")
                T.assertEqual(flU2, sbU1, "flipped u2 equals unflipped u1")
                T.assertEqual(flFilter, "LINEAR", "flipped Storybook pet stays LINEAR")

                -- Unmigrated pet falls back seamlessly to pixel + NEAREST
                local fbTex, _, _, _, _, fbFilter = ns.Assets.GetPetTexCoords("murloc", "adult", "idle", 1, false)
                T.assertEqual(fbTex, ns.Assets.TEXTURES.pets.murloc, "unmigrated murloc falls back to pixel sheet")
                T.assertEqual(fbFilter, "NEAREST", "unmigrated murloc falls back to NEAREST filter")

                -- Migrated vs unmigrated backdrops, cosmetics, eggs, overlays, and playpen
                local bgTex, _, _, _, _, bgFilter = ns.Assets.GetBackdropTexCoords("forest")
                T.assertEqual(bgTex, ns.Assets.STORYBOOK_BACKDROPS.forest.texture, "migrated forest uses Storybook backdrop")
                T.assertEqual(bgFilter, "LINEAR", "migrated forest uses LINEAR filter")
                local innTex, _, _, _, _, innFilter = ns.Assets.GetBackdropTexCoords("inn")
                T.assertEqual(innTex, ns.Assets.STORYBOOK_BACKDROPS.inn.texture, "migrated inn uses Storybook backdrop")
                T.assertEqual(innFilter, "LINEAR", "migrated inn uses LINEAR filter")
                -- Temporarily remove snow from STORYBOOK_BACKDROPS to exercise unmigrated backdrop fallback
                local savedSnow = ns.Assets.STORYBOOK_BACKDROPS.snow
                ns.Assets.STORYBOOK_BACKDROPS.snow = nil
                local fbBgTex, _, _, _, _, fbBgFilter = ns.Assets.GetBackdropTexCoords("snow")
                ns.Assets.STORYBOOK_BACKDROPS.snow = savedSnow
                T.assertEqual(fbBgTex, ns.Assets.TEXTURES.backdrops, "unmigrated snow falls back to pixel backdrops")
                T.assertEqual(fbBgFilter, "NEAREST", "unmigrated snow falls back to NEAREST filter")

                local cosTex, _, _, _, _, cosFilter = ns.Assets.GetCosmeticTexCoords("dungeon_crown", "side", false)
                T.assertEqual(cosTex, ns.Assets.STORYBOOK_COSMETICS.dungeon_crown.texture, "migrated cosmetic uses Storybook sheet")
                T.assertEqual(cosFilter, "LINEAR", "migrated cosmetic uses LINEAR filter")
                local savedWinterHat = ns.Assets.STORYBOOK_COSMETICS.winter_hat
                ns.Assets.STORYBOOK_COSMETICS.winter_hat = nil
                local fbCosTex, _, _, _, _, fbCosFilter = ns.Assets.GetCosmeticTexCoords("winter_hat", "front", false)
                ns.Assets.STORYBOOK_COSMETICS.winter_hat = savedWinterHat
                T.assertEqual(fbCosTex, ns.Assets.TEXTURES.cosmetics, "unmigrated cosmetic falls back to pixel sheet")
                T.assertEqual(fbCosFilter, "NEAREST", "unmigrated cosmetic falls back to NEAREST filter")

                local eggTex, _, _, _, _, eggFilter = ns.Assets.GetEggTexCoords("gryphon", 1)
                T.assertEqual(eggTex, ns.Assets.STORYBOOK_EGGS.gryphon.texture, "migrated egg uses Storybook sheet")
                T.assertEqual(eggFilter, "LINEAR", "migrated egg uses LINEAR filter")
                local savedMurlocEgg = ns.Assets.STORYBOOK_EGGS.murloc
                ns.Assets.STORYBOOK_EGGS.murloc = nil
                local fbEggTex, _, _, _, _, fbEggFilter = ns.Assets.GetEggTexCoords("murloc", 1)
                ns.Assets.STORYBOOK_EGGS.murloc = savedMurlocEgg
                T.assertEqual(fbEggTex, ns.Assets.TEXTURES.eggs, "unmigrated egg falls back to pixel sheet")
                T.assertEqual(fbEggFilter, "NEAREST", "unmigrated egg falls back to NEAREST filter")

                local ovTex, _, _, _, _, ovFilter = ns.Assets.GetOverlayTexCoords("sparkle")
                T.assertEqual(ovTex, ns.Assets.STORYBOOK_OVERLAYS.sparkle.texture, "migrated overlay uses Storybook sheet")
                T.assertEqual(ovFilter, "LINEAR", "migrated overlay uses LINEAR filter")
                local savedHeart = ns.Assets.STORYBOOK_OVERLAYS.heart
                ns.Assets.STORYBOOK_OVERLAYS.heart = nil
                local fbOvTex, _, _, _, _, fbOvFilter = ns.Assets.GetOverlayTexCoords("heart")
                ns.Assets.STORYBOOK_OVERLAYS.heart = savedHeart
                T.assertEqual(fbOvTex, ns.Assets.TEXTURES.overlays, "unmigrated overlay falls back to pixel sheet")
                T.assertEqual(fbOvFilter, "NEAREST", "unmigrated overlay falls back to NEAREST filter")

                local ppTex, _, _, _, _, ppFilter = ns.Assets.GetDaycarePlaypenTexCoords()
                T.assertEqual(ppTex, ns.Assets.STORYBOOK_DAYCARE_PLAYPEN.texture, "Storybook daycare playpen resolves")
                T.assertEqual(ppFilter, "LINEAR", "Storybook daycare playpen uses LINEAR")

                -- Storybook head anchor & frame head-bob override pixel values for migrated species only
                local sbAnchor = ns.Assets.GetWornHeadAnchor("adult", "idle", "gryphon")
                T.assertEqual(sbAnchor.dx, 2, "Storybook gryphon head anchor dx")
                T.assertEqual(sbAnchor.dy, 5, "Storybook gryphon head anchor dy")
                local sbBobY, sbBobX = ns.Assets.GetSpriteFrameHeadBobY("idle", 2, "gryphon", "adult")
                T.assertEqual(sbBobY, 3, "Storybook gryphon idle frame 2 head bob dy")
                T.assertEqual(sbBobX, -1, "Storybook gryphon idle frame 2 head bob dx")

                -- Live UI refresh applied LINEAR to migrated ShellUI pet + cosmetic and NEAREST to unmigrated Daycare murloc
                T.assertEqual(shell._petTex.texture, ns.Assets.STORYBOOK_PETS.gryphon.texture, "ShellUI live-refreshed to Storybook pet")
                T.assertEqual(shell._petTex.filterMode, "LINEAR", "ShellUI petTex switched to LINEAR")
                T.assertEqual(shell._cosmeticTex.texture, ns.Assets.STORYBOOK_COSMETICS.dungeon_crown.texture, "ShellUI cosmetic live-refreshed")
                T.assertEqual(shell._cosmeticTex.filterMode, "LINEAR", "ShellUI cosmeticTex switched to LINEAR")

                -- Mixed scene in Daycare: murloc actor stays NEAREST while playpen is LINEAR
                local mf = env.frames.AzerotchiMenagerieFrame
                local murlocActor = nil
                for i = 1, #mf._playpenActors do
                    if mf._playpenActors[i].petId == murloc.id then
                        murlocActor = mf._playpenActors[i]
                        break
                    end
                end
                T.assertNotNil(murlocActor, "unmigrated murloc visible in Daycare playpen")
                T.assertEqual(murlocActor.tex.filterMode, "NEAREST", "unmigrated Daycare actor stays NEAREST in Storybook mode")

                -- Toggle back to Classic Pixel via SettingsUI pill and verify live revert
                local pxBtn = panel._artStyleButtons[1]
                pxBtn.btn.scripts.OnClick(pxBtn.btn)
                T.assertEqual(ns.Store.GetArtStyle(), "pixel", "reverted to pixel mode")
                T.assertEqual(shell._petTex.texture, ns.Assets.TEXTURES.pets.gryphon, "ShellUI reverted to pixel pet")
                T.assertEqual(shell._petTex.filterMode, "NEAREST", "ShellUI petTex reverted to NEAREST")
                T.assertEqual(shell._cosmeticTex.filterMode, "NEAREST", "ShellUI cosmeticTex reverted to NEAREST")

                -- Verify review fixes:
                -- 1) Starter combat cosmetic in STORYBOOK_COSMETICS takes precedence over def.overlayId
                ns.Assets.STORYBOOK_COSMETICS.gear_tank = {
                    texture = "Interface\\AddOns\\Azerotchi\\Textures\\cosmetics_combat_storybook.tga",
                    cell = 0,
                    cols = 4,
                    rows = 4,
                    cellWidth = 64,
                    cellHeight = 64,
                    gutterPx = 2,
                }
                -- 2) Storybook pet with absolute = true sleep anchor does not double-add legacy -18px offset
                ns.Assets.STORYBOOK_PETS.gryphon.stageHeadAnchor.adult.sleep = { dx = 1, dy = -12, scale = 1.0, absolute = true }
                -- 3) Storybook pet without headAnchor falls back to Species.headAnchor (murloc front dy = +3)
                ns.Assets.STORYBOOK_PETS.murloc = {
                    texture = "Interface\\AddOns\\Azerotchi\\Species\\murloc\\sprite_storybook.tga",
                }
                -- 4) Migrated overlay refreshes HubUI tab icons and WardrobeUI static icons live
                ns.Assets.STORYBOOK_OVERLAYS.rotate_arrow = {
                    texture = "Interface\\AddOns\\Azerotchi\\Textures\\overlays_storybook.tga",
                    cell = 1,
                    cols = 4,
                    rows = 4,
                    cellWidth = 64,
                    cellHeight = 64,
                    gutterPx = 2,
                }
                ns.HubUI.Show("wardrobe")
                local wf = env.frames.AzerotchiWardrobeFrame
                T.assertEqual(wf._rotateLeftBtn._icon.filterMode, "NEAREST", "Wardrobe rotate icon starts NEAREST")

                ns.Store.SetArtStyle("storybook")
                local gtTex, _, _, _, _, gtFilter = ns.Assets.GetCosmeticTexCoords("gear_tank", "front", false)
                T.assertEqual(gtTex, ns.Assets.STORYBOOK_COSMETICS.gear_tank.texture, "starter combat cosmetic resolves STORYBOOK_COSMETICS before overlayId")
                T.assertEqual(gtFilter, "LINEAR", "starter combat cosmetic uses LINEAR")

                local sleepAnchor = ns.Assets.GetWornHeadAnchor("adult", "sleep", "gryphon")
                T.assertEqual(sleepAnchor.dx, 1, "absolute Storybook sleep anchor dx")
                T.assertEqual(sleepAnchor.dy, -12, "absolute Storybook sleep anchor dy without legacy -18 double-shift")

                local murlocSbAnchor = ns.Assets.GetWornHeadAnchor("adult", "idle", "murloc")
                T.assertEqual(murlocSbAnchor.dy, 3, "Storybook pet without headAnchor falls back to Species.headAnchor (+3)")

                T.assertEqual(wf._rotateLeftBtn._icon.texture, ns.Assets.STORYBOOK_OVERLAYS.rotate_arrow.texture, "WardrobeUI.Refresh updates static overlay icons live")
                T.assertEqual(wf._rotateLeftBtn._icon.filterMode, "LINEAR", "WardrobeUI rotate icon switched to LINEAR")
            end,
        },
        {
            name = "Phase 1B Storybook vertical slice ships gryphon, forest/inn backdrops, and dungeon_crown/tavern_scarf out of the box (#461)",
            fn = function()
                local ns = loadAzerotchi({ now = 26000 })
                ns.Store.SetArtStyle("storybook")

                -- Stormwind Gryphon Baby + Adult
                local gTex, _, _, _, _, gFilter = ns.Assets.GetPetTexCoords("gryphon", "adult", "idle", 1, false)
                T.assertTrue(string.find(gTex, "Species\\gryphon\\sprite_storybook.tga", 1, true) ~= nil, "gryphon resolves shipped Storybook sheet")
                T.assertEqual(gFilter, "LINEAR", "gryphon uses LINEAR filtering")

                -- Wearable placement comes from the baked rig sockets (#469), not absolute per-pose deltas
                T.assertNotNil(ns.Paperdoll.GetRig("gryphon"), "gryphon ships a baked Storybook rig")
                local bcx, bcy, bScale = ns.Paperdoll.GetSocketPoint("gryphon", "baby", "idle", 1, "crown")
                local _, acy, aScale = ns.Paperdoll.GetSocketPoint("gryphon", "adult", "idle", 1, "crown")
                T.assertEqual(bcx, 0, "gryphon baby idle crown socket is centered")
                T.assertTrue(acy > bcy, "adult crown sits higher than baby crown")
                T.assertEqual(bScale, 0.9237, "baby wearable scale matches chibi head proportion")
                T.assertEqual(aScale, 1, "adult wearable scale")
                local _, sleepCy = ns.Paperdoll.GetSocketPoint("gryphon", "adult", "sleep", 1, "crown")
                T.assertTrue(sleepCy < acy - 4, "sleep pose lowers the crown socket")

                local scarfDef = ns.Milestones.GetCosmeticDef("tavern_scarf")
                local _, _, ssz, sSocket, sCanonical = ns.Paperdoll.ResolveCosmetic(scarfDef, false)
                T.assertEqual(sSocket, "neck", "Storybook tavern_scarf attaches to the neck socket")
                T.assertTrue(sCanonical, "Storybook tavern_scarf art is stamped to the canonical rim")
                T.assertEqual(ssz, 31, "Storybook tavern_scarf overlaySize")
                local gryphScarf = ns.Paperdoll.PlaceCosmetic(scarfDef, "gryphon", "adult", "idle", 1, false, false, {})
                T.assertEqual(gryphScarf.mode, "socket", "rigged gryphon places tavern_scarf via the neck socket")
                for _, p4Id in ipairs({ "ram", "clockwork", "wolf", "pug", "wyvern", "moonkin", "duskbat", "galestrider", "raptor", "murloc", "gnoll", "whelpling", "onyxian", "corehound", "firelord" }) do
                    local pTex, _, _, _, _, pFilter = ns.Assets.GetPetTexCoords(p4Id, "adult", "idle", 1, false)
                    T.assertTrue(string.find(pTex, "Species\\" .. p4Id .. "\\sprite_storybook.tga", 1, true) ~= nil, p4Id .. " resolves shipped Storybook sheet")
                    T.assertEqual(pFilter, "LINEAR", p4Id .. " uses LINEAR filtering")
                    local pScarf = ns.Paperdoll.PlaceCosmetic(scarfDef, p4Id, "adult", "idle", 1, false, false, {})
                    T.assertEqual(pScarf.mode, "socket", p4Id .. " places tavern_scarf via the neck socket")
                end
                local savedChPet = ns.Assets.STORYBOOK_PETS.corehound
                ns.Assets.STORYBOOK_PETS.corehound = nil
                local chTex, _, _, _, _, chFilter = ns.Assets.GetPetTexCoords("corehound", "adult", "idle", 1, false)
                T.assertEqual(chTex, ns.Assets.TEXTURES.pets.corehound, "simulated unmigrated species falls back to pixel sheet")
                T.assertEqual(chFilter, "NEAREST", "simulated unmigrated species uses NEAREST filtering")
                ns.Assets.STORYBOOK_PETS.corehound = savedChPet
                local savedRapRig = ns.Assets.STORYBOOK_RIGS.raptor
                ns.Assets.STORYBOOK_RIGS.raptor = nil
                local rapScarf = ns.Paperdoll.PlaceCosmetic(scarfDef, "raptor", "adult", "idle", 1, false, false, {})
                T.assertEqual(rapScarf.mode, "legacy", "unmigrated species falls back to legacy placement")
                T.assertEqual(rapScarf.y, -16, "unmigrated species retains Storybook tavern_scarf -16 front neck fallback")
                local rapScarfSide = ns.Paperdoll.PlaceCosmetic(scarfDef, "raptor", "adult", "walk_side", 1, false, true, {})
                T.assertEqual(rapScarfSide.x, 4, "unmigrated species retains Storybook tavern_scarf +4 side X fallback")
                T.assertEqual(rapScarfSide.y, -13, "unmigrated species retains Storybook tavern_scarf -13 side Y fallback")
                ns.Assets.STORYBOOK_RIGS.raptor = savedRapRig

                -- WardrobeUI left-facing preview mirrors the complete rounded anchor offset symmetrically
                local g = ns.Store.AdoptEgg("gryphon", "Aurelia", 26000)
                g.stage = "adult"
                ns.Store.UnlockMilestone("dungeon_delver", g, 26001)
                ns.Store.SetEquippedCosmetic("dungeon_crown", g)
                ns.HubUI.Show("wardrobe")
                local wf = _G.AzerotchiWardrobeFrame
                ns.WardrobeUI.RotatePreview(1) -- right
                local rightX = wf._previewCosTex.point[4]
                ns.WardrobeUI.RotatePreview(2) -- left
                local leftX = wf._previewCosTex.point[4]
                T.assertTrue(rightX > 0, "right-facing Storybook gryphon crown shifts right")
                T.assertEqual(leftX, -rightX, "left-facing Storybook gryphon crown mirrors anchor offset symmetrically")

                -- All 14 Storybook backdrops + 2x HiDPI Daycare Playpen resolve to LINEAR out of the box (Phase 2)
                for bgId in pairs(ns.Assets.BACKDROP_CELLS) do
                    local bTex, _, _, _, _, bFilter = ns.Assets.GetBackdropTexCoords(bgId)
                    T.assertTrue(string.find(bTex, "Textures\\backdrops_storybook.tga", 1, true) ~= nil, bgId .. " resolves Storybook backdrops atlas")
                    T.assertEqual(bFilter, "LINEAR", bgId .. " uses LINEAR filtering")
                end
                local dcTex, dcU1, dcU2, dcV1, dcV2, dcFilter = ns.Assets.GetDaycarePlaypenTexCoords()
                T.assertTrue(string.find(dcTex, "Textures\\daycare_playpen_storybook.tga", 1, true) ~= nil, "Daycare Playpen resolves Storybook 2x texture")
                T.assertEqual(dcFilter, "LINEAR", "Daycare Playpen uses LINEAR filtering")
                T.assertEqual(dcU1, 0, "Daycare Playpen u1")
                T.assertEqual(dcU2, 448 / 512, "Daycare Playpen u2")
                T.assertEqual(dcV1, 0, "Daycare Playpen v1")
                T.assertEqual(dcV2, 1, "Daycare Playpen v2")

                -- Phase 3 (#461): all 17 eggs, all 20 wearables (14 casual + 6 combat helms across front/side/back), and all 63 overlays
                local eggCount = 0
                for eggId in pairs(ns.Assets.EGG_ROWS) do
                    eggCount = eggCount + 1
                    local eTex, _, _, _, _, eFilter = ns.Assets.GetEggTexCoords(eggId, 1)
                    T.assertTrue(string.find(eTex, "Textures\\eggs_storybook.tga", 1, true) ~= nil, eggId .. " resolves Storybook eggs atlas")
                    T.assertEqual(eFilter, "LINEAR", eggId .. " egg uses LINEAR filtering")
                end
                T.assertEqual(eggCount, 17, "all 17 companion eggs migrated")

                local ovCount = 0
                for ovId in pairs(ns.Assets.OVERLAY_CELLS) do
                    ovCount = ovCount + 1
                    local oTex, _, _, _, _, oFilter = ns.Assets.GetOverlayTexCoords(ovId)
                    T.assertTrue(string.find(oTex, "Textures\\overlays_storybook.tga", 1, true) ~= nil, ovId .. " resolves Storybook overlays atlas")
                    T.assertEqual(oFilter, "LINEAR", ovId .. " overlay uses LINEAR filtering")
                end
                T.assertEqual(ovCount, 63, "all 63 overlays migrated")

                local allWearables = {
                    "dungeon_crown", "tavern_scarf", "winter_hat", "laurel_wreath",
                    "champion_halo", "explorer_goggles", "adventurer_cap", "angler_hat",
                    "artisan_loupe", "kobold_candle", "elder_starlight", "legend_solar_crown",
                    "paper_partyhat", "brewfest_hat", "gear_tank", "gear_healer",
                    "gear_caster", "gear_hunter", "gear_dualwield", "gear_twohand",
                }
                for _, cosId in ipairs(allWearables) do
                    T.assertTrue(ns.Assets.STORYBOOK_COSMETICS[cosId].canonicalRim == true, cosId .. " marked canonicalRim")
                    local fTex, fu1, _, _, _, fFilter = ns.Assets.GetCosmeticTexCoords(cosId, "front", false)
                    local sTex, su1, _, _, _, sFilter = ns.Assets.GetCosmeticTexCoords(cosId, "side", false)
                    local bTex, bu1, _, _, _, bFilter = ns.Assets.GetCosmeticTexCoords(cosId, "back", false)
                    T.assertTrue(string.find(fTex, "Textures\\cosmetics_storybook.tga", 1, true) ~= nil, cosId .. " front texture")
                    T.assertEqual(fTex, sTex, cosId .. " side shares Storybook cosmetics atlas")
                    T.assertEqual(fTex, bTex, cosId .. " back shares Storybook cosmetics atlas")
                    T.assertEqual(fFilter, "LINEAR", cosId .. " front LINEAR")
                    T.assertEqual(sFilter, "LINEAR", cosId .. " side LINEAR")
                    T.assertEqual(bFilter, "LINEAR", cosId .. " back LINEAR")
                    T.assertTrue(fu1 ~= su1 and su1 ~= bu1, cosId .. " has distinct front, side, and back cells")
                end
            end,
        },
    })

end
