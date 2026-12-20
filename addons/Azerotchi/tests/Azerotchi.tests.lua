---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field, undefined-field
local Mock = require("wow_mock")

local function loadAzerotchi(opts)
    opts = opts or {}
    local now = opts.now or 1700000000
    local printed = {}
    local tickerCount = 0

    _G.AzerotchiDB = nil
    _G.SlashCmdList = {}
    _G.DEFAULT_CHAT_FRAME = {
        AddMessage = function(_, msg)
            printed[#printed + 1] = tostring(msg)
        end,
    }
    _G.GetServerTime = function()
        return now
    end
    _G.UnitName = function()
        return opts.playerName or "Aeloria"
    end
    _G.GetRealmName = function()
        return opts.realmName or "Forever"
    end
    _G.UnitRace = function()
        return opts.raceName or "Night Elf", opts.raceFile or "NightElf"
    end
    _G.UnitFactionGroup = function()
        return opts.faction or "Alliance"
    end
    _G.IsResting = function()
        return opts.resting == true
    end
    _G.C_Timer = {
        NewTicker = function(_, fn)
            tickerCount = tickerCount + 1
            return { fn = fn, Cancel = function() end }
        end,
    }

    local eventFrame = nil
    _G.CreateFrame = function()
        local f = {
            events = {},
            scripts = {},
            RegisterEvent = function(self, ev)
                self.events[ev] = true
            end,
            SetScript = function(self, name, fn)
                self.scripts[name] = fn
            end,
        }
        eventFrame = f
        return f
    end

    local ns = {}
    Mock.LoadModule("addons/Azerotchi/src/Species.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Sim.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Store.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Commands.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Init.lua", "Azerotchi", ns)

    -- Trigger ADDON_LOADED so Store & Commands initialize as in-game.
    eventFrame.scripts.OnEvent(eventFrame, "ADDON_LOADED", "Azerotchi")

    local env = {
        setNow = function(t) now = t end,
        getNow = function() return now end,
        printed = printed,
        eventFrame = eventFrame,
        getTickerCount = function() return tickerCount end,
    }
    return ns, env
end

return function(T)
    T.suite("Azerotchi Species & Mystery Resolution", {
        {
            name = "registers all 5 starter WoW species in deterministic order",
            fn = function()
                local ns = loadAzerotchi()
                local all = ns.Species.GetAll()
                T.assertEqual(#all, 5, "5 starter species")
                T.assertEqual(all[1].id, "gryphon", "gryphon first")
                T.assertEqual(all[2].id, "wyvern", "wyvern second")
                T.assertEqual(all[3].id, "moonkin", "moonkin third")
                T.assertEqual(all[4].id, "whelpling", "whelpling fourth")
                T.assertEqual(all[5].id, "murloc", "murloc fifth")
                T.assertTrue(ns.Species.IsValid("murloc"), "murloc valid")
                T.assertFalse(ns.Species.IsValid("unknown"), "unknown invalid")
            end,
        },
        {
            name = "recommends species affinity by race and faction",
            fn = function()
                local ns = loadAzerotchi()
                T.assertEqual(ns.Species.GetAffinity("Dwarf", "Alliance"), "gryphon", "Dwarf -> gryphon")
                T.assertEqual(ns.Species.GetAffinity("Orc", "Horde"), "wyvern", "Orc -> wyvern")
                T.assertEqual(ns.Species.GetAffinity("NightElf", "Alliance"), "moonkin", "NightElf -> moonkin")
                T.assertEqual(ns.Species.GetAffinity("UnknownRace", "Horde"), "wyvern", "Horde fallback -> wyvern")
                T.assertEqual(ns.Species.GetAffinity("UnknownRace", "Alliance"), "gryphon", "Alliance fallback -> gryphon")
                T.assertEqual(ns.Species.GetAffinity(nil, nil), "whelpling", "neutral fallback -> whelpling")
            end,
        },
        {
            name = "resolves Mystery Egg species from playstyle weights",
            fn = function()
                local ns = loadAzerotchi()
                T.assertEqual(
                    ns.Species.ResolveMystery({ combat = 80, fishing = 10, questing = 20, travel = 5 }, "Alliance"),
                    "whelpling",
                    "combat -> whelpling"
                )
                T.assertEqual(
                    ns.Species.ResolveMystery({ combat = 5, fishing = 60, questing = 10, travel = 0 }, "Horde"),
                    "murloc",
                    "fishing -> murloc"
                )
                T.assertEqual(
                    ns.Species.ResolveMystery({ combat = 0, fishing = 0, questing = 50, travel = 10 }, "Alliance"),
                    "moonkin",
                    "questing -> moonkin"
                )
                T.assertEqual(
                    ns.Species.ResolveMystery({ combat = 0, fishing = 0, questing = 0, travel = 40 }, "Horde"),
                    "wyvern",
                    "travel + Horde -> wyvern"
                )
                T.assertEqual(
                    ns.Species.ResolveMystery({ combat = 0, fishing = 0, questing = 0, travel = 40 }, "Alliance"),
                    "gryphon",
                    "travel + Alliance -> gryphon"
                )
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
            name = "grows from Egg -> Baby -> Adult and hatches Mystery Egg by playstyle",
            fn = function()
                local ns = loadAzerotchi()
                local pet = ns.Sim.CreatePet({ id = "pet-1", name = "Spark", species = "mystery", now = 1000 })
                T.assertEqual(pet.stage, "egg", "starts as egg")
                T.assertTrue(pet.hatchedFromMystery, "tracks mystery origin")

                local r1 = ns.Sim.AddGrowthXP(pet, 60, "fishing", 1100, "Alliance")
                T.assertFalse(r1.hatched, "not hatched yet at 60 XP")
                T.assertEqual(pet.stage, "egg", "still egg")

                local r2 = ns.Sim.AddGrowthXP(pet, 45, "fishing", 1200, "Alliance")
                T.assertTrue(r2.hatched, "hatches at >= 100 XP")
                T.assertEqual(pet.stage, "baby", "now baby")
                T.assertEqual(pet.species, "murloc", "mystery egg hatched into murloc from fishing weight")
                T.assertEqual(pet.hatchedAt, 1200, "records hatchedAt timestamp")

                local r3 = ns.Sim.AddGrowthXP(pet, 250, "combat", 1500, "Alliance")
                T.assertTrue(r3.evolved, "evolves to adult at >= 350 XP")
                T.assertEqual(pet.stage, "adult", "now adult")
                T.assertEqual(pet.species, "murloc", "keeps hatched species")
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

    T.suite("Azerotchi Account-Wide Menagerie & Per-Character Store", {
        {
            name = "tracks separate active pets per character and pauses inactive pets with zero decay",
            fn = function()
                local ns, env = loadAzerotchi({ now = 10000 })
                local p1 = ns.Store.AdoptEgg("gryphon", "Sky", 10000, "Arthas-Forever")
                local p2 = ns.Store.AdoptEgg("wyvern", "Fang", 10000, "Thrall-Forever")
                p1.stage = "baby"
                p2.stage = "baby"

                T.assertEqual(ns.Store.GetActivePet("Arthas-Forever").id, p1.id, "Arthas has Sky")
                T.assertEqual(ns.Store.GetActivePet("Thrall-Forever").id, p2.id, "Thrall has Fang")
                T.assertEqual(#ns.Store.ListPets(), 2, "account-wide Menagerie holds both pets")

                -- Advance 4 hours and tick ONLY Arthas's active pet.
                env.setNow(10000 + 4 * 3600)
                ns.Store.TickActivePet(env.getNow(), { charKey = "Arthas-Forever", resting = false })

                T.assertTrue(p1.fullness < 100, "active pet decayed over 4 hours")
                T.assertEqual(p2.fullness, 100, "inactive pet paused with zero fullness decay")
                T.assertEqual(p2.mood, 100, "inactive pet paused with zero mood decay")

                -- Switching Arthas to Fang stamps Fang's lastTickAt so Fang experiences zero phantom decay.
                local ok = ns.Store.SetActivePet(p2.id, env.getNow(), "Arthas-Forever")
                T.assertTrue(ok, "switched active pet")
                ns.Store.TickActivePet(env.getNow(), { charKey = "Arthas-Forever" })
                T.assertEqual(p2.fullness, 100, "newly switched pet has zero phantom decay")
            end,
        },
        {
            name = "supports toggling Shared Account Pet mode across characters",
            fn = function()
                local ns = loadAzerotchi({ now = 5000 })
                local p1 = ns.Store.AdoptEgg("whelpling", "Ember", 5000, "Jaina-Forever")

                ns.Store.SetSharedMode(true, 5000, "Jaina-Forever")
                T.assertTrue(ns.Store.GetSettings().sharedPet, "shared mode enabled")
                T.assertEqual(ns.Store.GetActivePet("Uther-Forever").id, p1.id, "other alt shares Ember")

                ns.Store.SetSharedMode(false, 5000, "Uther-Forever")
                T.assertFalse(ns.Store.GetSettings().sharedPet, "shared mode disabled")
                T.assertEqual(ns.Store.GetActivePet("Uther-Forever"), nil, "Uther has no per-char pet yet")
                T.assertEqual(ns.Store.GetActivePet("Jaina-Forever").id, p1.id, "Jaina still has Ember")
            end,
        },
    })

    T.suite("Azerotchi Slash Commands", {
        {
            name = "adopts, feeds, pets, naps, lists, and switches companions via /tchi",
            fn = function()
                local ns, env = loadAzerotchi({ now = 20000 })
                ns.Commands.Handle("adopt gryphon Pip")
                local active = ns.Store.GetActivePet()
                T.assertTrue(active ~= nil, "pet adopted")
                T.assertEqual(active.name, "Pip", "uses custom name")
                T.assertEqual(active.species, "gryphon", "uses chosen species")

                active.fullness = 50
                active.mood = 50
                active.energy = 50
                ns.Commands.Handle("feed")
                T.assertTrue(active.fullness > 50, "feed increased fullness")
                ns.Commands.Handle("pet")
                T.assertTrue(active.mood > 50, "pet increased mood")
                ns.Commands.Handle("nap")
                T.assertTrue(active.energy > 50, "nap increased energy")

                ns.Commands.Handle("adopt mystery")
                T.assertEqual(#ns.Store.ListPets(), 2, "second pet adopted")
                ns.Commands.Handle("switch " .. active.id)
                T.assertEqual(ns.Store.GetActivePet().id, active.id, "switched back to Pip")

                ns.Commands.Handle("status")
                T.assertTrue(#env.printed > 0, "printed status output")
            end,
        },
    })
end
