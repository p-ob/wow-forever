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
    _G.GetTime = function()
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
    local namedFrames = {}
    local function makeMockTex()
        return {
            shown = true,
            alpha = 1,
            SetAllPoints = function() end,
            SetPoint = function() end,
            ClearAllPoints = function() end,
            SetSize = function() end,
            SetWidth = function() end,
            SetHeight = function() end,
            SetTexture = function(self, t) self.texture = t end,
            SetTexCoord = function(self, u1, u2, v1, v2) self.uv = { u1, u2, v1, v2 } end,
            SetColorTexture = function(self, r, g, b, a) self.color = { r, g, b, a } end,
            SetVertexColor = function(self, r, g, b, a) self.vertexColor = { r, g, b, a or 1 } end,
            SetBlendMode = function() end,
            SetAlpha = function(self, a) self.alpha = a end,
            Show = function(self) self.shown = true end,
            Hide = function(self) self.shown = false end,
            SetShown = function(self, v) self.shown = v == true end,
            IsShown = function(self) return self.shown end,
        }
    end
    local function makeMockFS()
        return {
            text = "",
            shown = true,
            SetPoint = function() end,
            ClearAllPoints = function() end,
            SetJustifyH = function() end,
            SetText = function(self, t) self.text = tostring(t or "") end,
            Show = function(self) self.shown = true end,
            Hide = function(self) self.shown = false end,
            IsShown = function(self) return self.shown end,
        }
    end
    _G.UIParent = {}
    _G.GameTooltip = {
        SetOwner = function() end,
        SetText = function() end,
        AddLine = function() end,
        AddDoubleLine = function() end,
        Show = function() end,
        Hide = function() end,
    }
    _G.CreateFrame = function(_, name)
        local f = {
            name = name,
            shown = true,
            scale = 1,
            alpha = 1,
            mouseEnabled = true,
            moving = false,
            frameLevel = 1,
            text = "",
            events = {},
            scripts = {},
            RegisterEvent = function(self, ev) self.events[ev] = true end,
            SetScript = function(self, s, fn) self.scripts[s] = fn end,
            SetSize = function() end,
            SetWidth = function() end,
            SetHeight = function() end,
            SetScale = function(self, sc) self.scale = sc end,
            SetAlpha = function(self, a) self.alpha = a end,
            SetFrameStrata = function() end,
            SetFrameLevel = function(self, lvl) self.frameLevel = lvl end,
            GetFrameLevel = function(self) return self.frameLevel end,
            SetAllPoints = function() end,
            SetPoint = function() end,
            ClearAllPoints = function() end,
            GetPoint = function() return "CENTER", _G.UIParent, "CENTER", 0, 0 end,
            SetMovable = function() end,
            EnableMouse = function(self, v) self.mouseEnabled = v == true end,
            StartMoving = function(self) self.moving = true end,
            StopMovingOrSizing = function(self) self.moving = false end,
            SetClampedToScreen = function() end,
            RegisterForDrag = function() end,
            RegisterForClicks = function(self, ...) self.clickButtons = { ... } end,
            SetAutoFocus = function() end,
            SetMaxLetters = function() end,
            SetFontObject = function() end,
            GetText = function(self) return self.text end,
            SetText = function(self, t) self.text = tostring(t or "") end,
            ClearFocus = function() end,
            Show = function(self) self.shown = true end,
            Hide = function(self) self.shown = false end,
            SetShown = function(self, v) self.shown = v == true end,
            IsShown = function(self) return self.shown end,
            CreateTexture = function() return makeMockTex() end,
            CreateFontString = function() return makeMockFS() end,
        }
        if name then
            namedFrames[name] = f
            _G[name] = f
        end
        eventFrame = f
        return f
    end

    local ns = {}
    Mock.LoadModule("libs/POBCore/Safe.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Events.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Species.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Sim.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Assets.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Environment.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Animator.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Sound.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Store.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Milestones.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/ThemeUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/SkyRenderer.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/ShellUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/MinimapButton.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/RoamUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/AdoptionUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/WelcomeUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/MenagerieUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/JournalUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/BackdropUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/WardrobeUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/SettingsUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Biomes.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Loadout.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Professions.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Hooks.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Commands.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Init.lua", "Azerotchi", ns)

    -- Trigger ADDON_LOADED so Store & Commands initialize as in-game.
    eventFrame.scripts.OnEvent(eventFrame, "ADDON_LOADED", "Azerotchi")

    local env = {
        setNow = function(t) now = t end,
        getNow = function() return now end,
        printed = printed,
        eventFrame = eventFrame,
        frames = namedFrames,
        getTickerCount = function() return tickerCount end,
    }
    return ns, env
end

return function(T)
    T.suite("Azerotchi Species & Mystery Resolution", {
        {
            name = "registers all 11 WoW: Forever species in deterministic order",
            fn = function()
                local ns = loadAzerotchi()
                local all = ns.Species.GetAll()
                T.assertEqual(#all, 11, "11 companion species (9 race-matched + 2 neutral)")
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
                for i = 1, #all do
                    local sp = all[i]
                    T.assertTrue(ns.Species.IsValid(sp.id), sp.id .. " valid")
                    T.assertNotNil(ns.Assets.TEXTURES.pets[sp.id], sp.id .. " has pet texture")
                    T.assertNotNil(ns.Assets.EGG_ROWS[sp.id], sp.id .. " has egg row")
                    local vPath = ns.Sound.GetVoicePath({ species = sp.id, stage = "baby" }, "happy")
                    T.assertTrue(string.find(vPath, "Species\\" .. sp.id .. "\\voice_happy.mp3", 1, true) ~= nil, sp.id .. " voice path resolves")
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
                -- All 6 expanded species are reachable via balanced hybrid playstyles (secondary >= 50% of primary)
                T.assertEqual(
                    ns.Species.ResolveMystery({ combat = 60, fishing = 0, questing = 0, travel = 40 }, "Horde"),
                    "wolf",
                    "combat+travel hybrid -> wolf"
                )
                T.assertEqual(
                    ns.Species.ResolveMystery({ combat = 60, fishing = 0, questing = 45, travel = 0 }, "Horde"),
                    "raptor",
                    "combat+questing hybrid -> raptor"
                )
                T.assertEqual(
                    ns.Species.ResolveMystery({ combat = 50, fishing = 40, questing = 0, travel = 0 }, "Horde"),
                    "duskbat",
                    "combat+fishing hybrid -> duskbat"
                )
                T.assertEqual(
                    ns.Species.ResolveMystery({ combat = 0, fishing = 0, questing = 50, travel = 40 }, "Alliance"),
                    "galestrider",
                    "questing+travel hybrid -> galestrider"
                )
                T.assertEqual(
                    ns.Species.ResolveMystery({ combat = 0, fishing = 40, questing = 60, travel = 0 }, "Alliance"),
                    "clockwork",
                    "questing+fishing hybrid -> clockwork"
                )
                T.assertEqual(
                    ns.Species.ResolveMystery({ combat = 0, fishing = 35, questing = 0, travel = 50 }, "Alliance"),
                    "ram",
                    "travel+fishing hybrid -> ram"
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

                local r1 = ns.Sim.AddGrowthXP(pet, ns.Sim.STAGE_BABY_XP - 100, "fishing", 1100, "Alliance")
                T.assertFalse(r1.hatched, "not hatched yet below STAGE_BABY_XP")
                T.assertEqual(pet.stage, "egg", "still egg")

                local r2 = ns.Sim.AddGrowthXP(pet, 120, "fishing", 1200, "Alliance")
                T.assertTrue(r2.hatched, "hatches at >= STAGE_BABY_XP")
                T.assertEqual(pet.stage, "baby", "now baby")
                T.assertEqual(pet.species, "murloc", "mystery egg hatched into murloc from fishing weight")
                T.assertEqual(pet.hatchedAt, 1200, "records hatchedAt timestamp")

                local r3 = ns.Sim.AddGrowthXP(pet, ns.Sim.STAGE_ADULT_XP - ns.Sim.STAGE_BABY_XP, "combat", 1500, "Alliance")
                T.assertTrue(r3.evolved, "evolves to adult at >= STAGE_ADULT_XP")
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

    T.suite("Azerotchi Character-Bound Menagerie & Account Metadata Store", {
        {
            name = "binds companions to ownerChar, rejects cross-character activation, and pauses inactive pets with zero decay",
            fn = function()
                local ns, env = loadAzerotchi({ now = 10000 })
                local p1 = ns.Store.AdoptEgg("gryphon", "Sky", 10000, "Arthas-Forever")
                local p2 = ns.Store.AdoptEgg("wyvern", "Fang", 10000, "Thrall-Forever")
                p1.stage = "baby"
                p2.stage = "baby"

                -- Single companion per character: adopting a second pet without releasing is rejected
                local blocked, err = ns.Store.AdoptEgg("murloc", "Bloop", 10000, "Arthas-Forever")
                T.assertEqual(blocked, nil, "cannot adopt second pet on same character without releasing")
                T.assertEqual(err, "already_has_pet", "rejection reason is already_has_pet")

                T.assertEqual(p1.ownerChar, "Arthas-Forever", "Sky bound to Arthas")
                T.assertEqual(p2.ownerChar, "Thrall-Forever", "Fang bound to Thrall")
                T.assertEqual(ns.Store.GetActivePet("Arthas-Forever").id, p1.id, "Arthas active pet is Sky")
                T.assertEqual(ns.Store.GetActivePet("Thrall-Forever").id, p2.id, "Thrall active pet is Fang")
                T.assertEqual(#ns.Store.ListPets("Arthas-Forever"), 1, "Arthas sees only his 1 companion")
                T.assertEqual(#ns.Store.ListPets("Thrall-Forever"), 1, "Thrall sees only his 1 companion")
                T.assertEqual(#ns.Store.ListAccountPets(), 2, "account-wide read-only roster holds both pets with ownerChar metadata")

                -- Cross-character activation is rejected
                T.assertFalse(ns.Store.SetActivePet(p2.id, env.getNow(), "Arthas-Forever"), "Arthas cannot activate Thrall's companion")

                -- Advance 4 hours and tick ONLY Arthas's active pet (Sky).
                env.setNow(10000 + 4 * 3600)
                ns.Store.TickActivePet(env.getNow(), { charKey = "Arthas-Forever", resting = false })

                T.assertTrue(p1.fullness < 100, "active pet decayed over 4 hours")
                T.assertEqual(p2.fullness, 100, "Thrall's pet has zero fullness decay")
                T.assertEqual(p2.mood, 100, "Thrall's pet has zero mood decay")
            end,
        },
        {
            name = "returns detached read-only deep copies from ListAccountPets and clears dangling activeByChar pointers",
            fn = function()
                local ns = loadAzerotchi({ now = 5000, playerName = "Jaina", realmName = "Forever" })
                local p1 = ns.Store.AdoptEgg("whelpling", "Ember", 5000, "Arthas-Forever")
                local db = ns.Store.GetDB()
                db.activeByChar["Uther-Forever"] = p1.id -- invalid cross-character pointer

                ns.Store.Init(5000)

                T.assertEqual(ns.Store.GetActivePet("Arthas-Forever").id, p1.id, "Arthas retains Ember")
                T.assertEqual(ns.Store.GetActivePet("Uther-Forever"), nil, "invalid cross-character pointer cleared cleanly")

                -- Detached deep copies in ListAccountPets cannot mutate stored records
                local snap = ns.Store.ListAccountPets()
                snap[1].ownerChar = "Hacker-Forever"
                snap[1].weights.combat = 9999
                T.assertEqual(db.pets[p1.id].ownerChar, "Arthas-Forever", "mutating ListAccountPets snapshot does not alter persisted ownerChar")
                T.assertTrue(db.pets[p1.id].weights.combat ~= 9999, "mutating nested weights in snapshot does not alter persisted pet")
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
            name = "enforces single companion per character with cozy release confirmation, memorial record, and /tchi release (#295)",
            fn = function()
                local ns, env = loadAzerotchi({ now = 15000 })
                local p1 = ns.Store.AdoptEgg("gryphon", "Pip", 15000, "Aeloria-Forever")
                local altPet = ns.Store.AdoptEgg("wyvern", "Cinder", 15000, "Thrall-Forever")
                p1.stage = "adult"

                -- Opening AdoptionUI while a companion exists prompts release confirmation instead of opening egg picker
                ns.AdoptionUI.Show()
                T.assertTrue(ns.AdoptionUI.IsReleasePromptShown(), "AdoptionUI prompts release confirmation when pet exists")
                T.assertFalse(ns.AdoptionUI.IsShown(), "Egg picker stays hidden until release is confirmed")

                -- Clicking Keep preserves the companion and closes the prompt without opening egg picker
                local confirmFrame = env.frames["AzerotchiReleaseConfirmFrame"]
                T.assertNotNil(confirmFrame and confirmFrame._keepBtn and confirmFrame._confirmBtn, "release confirmation buttons wired")
                confirmFrame._keepBtn.scripts.OnClick(confirmFrame._keepBtn)
                T.assertFalse(ns.AdoptionUI.IsReleasePromptShown(), "Keep closes release prompt")
                T.assertFalse(ns.AdoptionUI.IsShown(), "Keep does not open egg picker")
                T.assertEqual(ns.Store.GetActivePet("Aeloria-Forever").id, p1.id, "Keep preserves existing companion")

                -- Cannot release or clear journal log of another character's companion
                T.assertFalse((ns.Store.ReleasePet(altPet.id, 15010, "Aeloria-Forever")), "cannot release another character's pet")
                T.assertFalse(ns.Store.ClearLog(altPet, "Aeloria-Forever"), "cannot clear journal log of another character's pet")
                T.assertTrue(#ns.Store.GetLog(altPet) > 0, "alt companion's journal log remains intact")

                -- Clicking Let Go on adoptAfter prompt releases companion, emits OnPetReleased, records memorial, and opens egg picker
                local releasedSeen = nil
                ns.Events.On("OnPetReleased", function(p) releasedSeen = p.id end)
                ns.AdoptionUI.Show()
                confirmFrame._confirmBtn.scripts.OnClick(confirmFrame._confirmBtn)
                T.assertFalse(ns.AdoptionUI.IsReleasePromptShown(), "Let Go closes release prompt")
                T.assertEqual(releasedSeen, p1.id, "OnPetReleased emitted on confirm click")
                T.assertEqual(ns.Store.GetActivePet("Aeloria-Forever"), nil, "character now has no active companion")
                T.assertEqual(#ns.Store.ListReleasedPets(), 1, "memorial entry recorded in releasedPets")
                T.assertEqual(ns.Store.ListReleasedPets()[1].name, "Pip", "memorial remembers Pip")
                T.assertTrue(ns.AdoptionUI.IsShown(), "adoptAfter opens egg picker right after release confirmation")
                ns.AdoptionUI.Hide()

                -- Legacy multi-pet character: releasing active pet while another owned pet remains still blocks adoption until all are released
                local p2 = ns.Store.AdoptEgg("murloc", "Murky", 15030, "Aeloria-Forever")
                T.assertNotNil(p2, "can adopt new egg after releasing previous companion")
                local db = ns.Store.GetDB()
                local legacyExtra = ns.Sim.CreatePet({ id = "pet-legacy", name = "Oldie", species = "moonkin", now = 14000 })
                legacyExtra.ownerChar = "Aeloria-Forever"
                legacyExtra.paused = true
                db.pets["pet-legacy"] = legacyExtra
                db.petOrder[#db.petOrder + 1] = "pet-legacy"
                ns.Store.ReleasePet(p2.id, 15040, "Aeloria-Forever")
                local blockedLegacy, legacyErr = ns.Store.AdoptEgg("whelpling", "Ember", 15045, "Aeloria-Forever")
                T.assertEqual(blockedLegacy, nil, "cannot adopt while another legacy owned companion remains")
                T.assertEqual(legacyErr, "already_has_pet", "legacy extra companion triggers already_has_pet")
                ns.Store.ReleasePet("pet-legacy", 15050, "Aeloria-Forever")
                T.assertNotNil(ns.Store.AdoptEgg("whelpling", "Ember", 15055, "Aeloria-Forever"), "adopting succeeds once all owned pets are released")
            end,
        },
    })

    T.suite("Azerotchi Slash Commands", {
        {
            name = "forwards pre-care tick hatch announcement during /tchi feed",
            fn = function()
                local ns, env = loadAzerotchi({ now = 20000 })
                local pet = ns.Store.AdoptEgg("gryphon", "Pip", 20000)
                pet.growthXP = ns.Sim.STAGE_BABY_XP - 5

                -- 1 hour later, passive growth crosses STAGE_BABY_XP during pre-care tick.
                env.setNow(20000 + 3600)
                ns.Commands.Handle("feed")

                T.assertEqual(pet.stage, "baby", "pet hatched during pre-care tick")
                local sawHatchMsg = false
                for i = 1, #env.printed do
                    if string.find(env.printed[i], "hatched into a baby", 1, true) then
                        sawHatchMsg = true
                    end
                end
                T.assertTrue(sawHatchMsg, "announced hatch from pre-care tick")
            end,
        },
        {
            name = "adopts, feeds, pets, naps, lists, and switches companions via /tchi",
            fn = function()
                local ns, env = loadAzerotchi({ now = 20000 })
                ns.Commands.Handle("adopt gryphon Pip")
                local active = ns.Store.GetActivePet()
                T.assertTrue(active ~= nil, "pet adopted")
                T.assertEqual(active.name, "Pip", "uses custom name")
                T.assertEqual(active.species, "gryphon", "uses chosen species")

                active.stage = "baby"
                active.fullness = 50
                active.mood = 50
                active.energy = 50
                ns.Commands.Handle("feed")
                T.assertTrue(active.fullness > 50, "feed increased fullness")
                env.setNow(20005)
                ns.Commands.Handle("pet")
                T.assertTrue(active.mood > 50, "pet increased mood")
                env.setNow(20010)
                ns.Commands.Handle("nap")
                T.assertTrue(active.energy > 50, "nap increased energy")

                -- Second adopt while pet exists is blocked until released
                ns.Commands.Handle("adopt mystery Spark")
                T.assertEqual(#ns.Store.ListPets(), 1, "second adopt blocked while companion exists")
                ns.Commands.Handle("release confirm")
                T.assertEqual(ns.Store.GetActivePet(), nil, "/tchi release confirm releases companion")
                ns.Commands.Handle("adopt mystery")
                T.assertEqual(#ns.Store.ListPets(), 0, "/tchi adopt without a name is rejected")
                ns.Commands.Handle("adopt mystery Spark")
                T.assertEqual(#ns.Store.ListPets(), 1, "can adopt mystery egg with a name after release")

                ns.Commands.Handle("status")
                T.assertTrue(#env.printed > 0, "printed status output")
            end,
        },
    })

    T.suite("Azerotchi Assets & Sprite Animator", {
        {
            name = "computes exact UV texcoords for eggs, baby/adult pets, flipX, overlays, and backdrops",
            fn = function()
                local ns = loadAzerotchi()

                -- Egg coords: mystery is row 5 (of 16), frame 2 is col 1 (of 4)
                local eTex, eu1, eu2, ev1, ev2 = ns.Assets.GetEggTexCoords("mystery", 2)
                T.assertEqual(eTex, ns.Assets.TEXTURES.eggs, "uses eggs texture")
                T.assertEqual(eu1, 0.25, "egg u1")
                T.assertEqual(eu2, 0.50, "egg u2")
                T.assertEqual(ev1, 5 / 16, "egg v1")
                T.assertEqual(ev2, 6 / 16, "egg v2")

                local _, _, _, gv1, gv2 = ns.Assets.GetEggTexCoords("galestrider", 4)
                T.assertEqual(gv1, 11 / 16, "galestrider egg v1")
                T.assertEqual(gv2, 12 / 16, "galestrider egg v2")

                -- Baby vs Adult pet coords + flipX mirroring
                local bTex, bu1, bu2, bv1, bv2 = ns.Assets.GetPetTexCoords("murloc", "baby", "happy", 1, false)
                T.assertEqual(bTex, ns.Assets.TEXTURES.pets.murloc, "uses murloc texture")
                T.assertEqual(bu1, 0, "baby col 0 u1")
                T.assertEqual(bu2, 1 / 8, "baby col 0 u2")
                T.assertEqual(bv1, 1 / 16, "happy row 1 v1")
                T.assertEqual(bv2, 2 / 16, "happy row 1 v2")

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

                -- Trigger death reaction (priority 50, shiver motion, scared overlay)
                T.assertTrue(anim:TriggerReaction("death", 2.0), "triggered death reaction")
                local s1 = anim:Step(0.25)
                T.assertEqual(s1.reactionId, "death", "active reaction is death")
                T.assertEqual(s1.overlayId, "scared", "uses scared overlay")
                T.assertTrue(s1.offsetX ~= 0, "shiver produces horizontal shake offset")

                -- Lower-priority fishing reaction cannot interrupt death
                T.assertFalse(anim:TriggerReaction("fishing"), "lower-priority reaction blocked")
                -- Higher-priority dungeon_clear CAN override
                T.assertTrue(anim:TriggerReaction("dungeon_clear", 1.0), "higher-priority dungeon_clear overrides")
                local s2 = anim:Step(0.2)
                T.assertEqual(s2.reactionId, "dungeon_clear", "active reaction is dungeon_clear")
                T.assertEqual(s2.overlayId, "confetti", "uses confetti overlay")
                T.assertTrue(s2.offsetY > 0, "victory_jump produces vertical hop")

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
    })

    T.suite("Azerotchi Contained Mode UI, Adoption Picker & Menagerie", {
        {
            name = "opens Welcome onboarding wizard on fresh install, keeps empty shell clean, and toggles shell/badge cleanly (#306)",
            fn = function()
                local ns, env = loadAzerotchi({ now = 30000 })
                env.eventFrame.scripts.OnEvent(env.eventFrame, "PLAYER_LOGIN")

                -- Brand-new install opens WelcomeUI cleanly without stacking the raw egg picker or shell underneath
                T.assertTrue(ns.WelcomeUI.IsShown(), "Welcome onboarding wizard opens on first login")
                T.assertFalse(ns.AdoptionUI.IsShown(), "raw AdoptionUI does not stack behind WelcomeUI")
                T.assertFalse(env.frames.AzerotchiShellFrame:IsShown(), "shell stays hidden while WelcomeUI is open")
                T.assertFalse(ns.Store.GetSettings().welcomeSeen, "welcomeSeen remains false until dismissed/accepted")

                -- Combat start/end while WelcomeUI is open must NOT pop the shell up underneath
                ns.ShellUI.OnCombatStart()
                T.assertFalse(env.frames.AzerotchiShellFrame:IsShown(), "combat start keeps shell hidden beneath WelcomeUI")
                ns.ShellUI.OnCombatEnd()
                T.assertFalse(env.frames.AzerotchiShellFrame:IsShown(), "combat end keeps shell hidden beneath WelcomeUI")

                -- Pressing Escape (OnHide) marks welcomeSeen and reveals the clean empty shell
                local welcomeFrame = env.frames.AzerotchiWelcomeFrame
                T.assertNotNil(welcomeFrame and welcomeFrame._laterBtn and welcomeFrame._adoptBtn, "WelcomeUI buttons wired")
                welcomeFrame:Hide()
                welcomeFrame.scripts.OnHide(welcomeFrame)
                T.assertTrue(ns.Store.GetSettings().welcomeSeen, "Escape dismissal persists welcomeSeen")
                T.assertTrue(env.frames.AzerotchiShellFrame:IsShown(), "Escape dismissal reveals clean empty shell")

                -- Re-open WelcomeUI and click "Maybe Later"
                ns.ShellUI.Hide()
                ns.Store.GetSettings().welcomeSeen = false
                ns.WelcomeUI.Show()
                welcomeFrame._laterBtn.scripts.OnClick(welcomeFrame._laterBtn)
                T.assertFalse(ns.WelcomeUI.IsShown(), "WelcomeUI hides on Maybe Later")
                T.assertTrue(ns.Store.GetSettings().welcomeSeen, "welcomeSeen persisted")

                local shell = env.frames.AzerotchiShellFrame
                T.assertTrue(shell:IsShown(), "empty shell frame visible")
                T.assertFalse(env.frames.AzerotchiBadgeFrame:IsShown(), "badge hidden while shell expanded")
                T.assertFalse(shell._petTex.shown, "empty shell hides petTex (no fake Mystery Egg)")
                T.assertFalse(shell._overlayTex.shown, "empty shell hides overlayTex")
                T.assertTrue(shell._emptyAdoptBtn:IsShown(), "empty shell displays clickable Adopt an Egg button")
                T.assertTrue(shell._tumbleweedTex.shown, "empty shell rolls a tumbleweed across the viewport")

                -- Combat Fade click-through disables mouse on the empty Adopt button too
                ns.Store.GetSettings().combatShellMode = "fade"
                ns.ShellUI.OnCombatStart()
                T.assertFalse(shell._emptyAdoptBtn.mouseEnabled, "empty Adopt button respects combat Fade click-through")
                ns.ShellUI.OnCombatEnd()
                T.assertTrue(shell._emptyAdoptBtn.mouseEnabled, "empty Adopt button restores mouse after combat")
                ns.Store.GetSettings().combatShellMode = "stay"

                -- Stepping OnUpdate while empty keeps petTex & overlayTex hidden and animates tumbleweed
                shell.scripts.OnUpdate(shell, 0.2)
                T.assertFalse(shell._petTex.shown, "OnUpdate keeps petTex hidden when no pet exists")
                T.assertTrue(shell._tumbleweedTex.shown, "OnUpdate animates tumbleweed while empty")

                -- Clicking empty shell's Adopt button opens AdoptionUI
                shell._emptyAdoptBtn.scripts.OnClick(shell._emptyAdoptBtn)
                T.assertTrue(ns.AdoptionUI.IsShown(), "Adopt button on empty shell opens AdoptionUI")
                ns.AdoptionUI.Hide()

                -- Re-showing WelcomeUI with shell hidden and clicking "Adopt Your First Egg" shows shell + opens AdoptionUI
                ns.ShellUI.Hide()
                ns.WelcomeUI.Show()
                welcomeFrame._adoptBtn.scripts.OnClick(welcomeFrame._adoptBtn)
                T.assertFalse(ns.WelcomeUI.IsShown(), "WelcomeUI hides on Adopt CTA")
                T.assertTrue(ns.AdoptionUI.IsShown(), "Adopt Your First Egg opens AdoptionUI")
                T.assertTrue(shell:IsShown(), "empty shell shown so canceling picker still leaves adoption accessible")
                ns.AdoptionUI.Hide()

                -- Adopting a pet hides the empty prompt & tumbleweed and shows the pet sprite
                ns.Store.AdoptEgg("gryphon", "Pip", 30010)
                ns.ShellUI.Refresh()
                T.assertFalse(shell._emptyAdoptBtn:IsShown(), "empty prompt hides once companion is adopted")
                T.assertFalse(shell._tumbleweedTex.shown, "tumbleweed hides once companion is adopted")
                T.assertTrue(shell._petTex.shown, "petTex shows once companion is adopted")

                -- Minimize swaps shell -> badge and persists setting
                ns.Commands.Handle("mini")
                T.assertTrue(ns.Store.GetSettings().minimized, "persisted minimized=true")
                T.assertFalse(env.frames.AzerotchiShellFrame:IsShown(), "shell hidden when minimized")
                T.assertTrue(env.frames.AzerotchiBadgeFrame:IsShown(), "badge shown when minimized")

                -- Restore shell
                ns.Commands.Handle("mini")
                T.assertFalse(ns.Store.GetSettings().minimized, "persisted minimized=false")
                T.assertTrue(env.frames.AzerotchiShellFrame:IsShown(), "shell restored")

                -- Menagerie toggle
                ns.Commands.Handle("menagerie")
                T.assertTrue(ns.MenagerieUI.IsShown(), "menagerie opened via /tchi menagerie")
                ns.Commands.Handle("menagerie")
                T.assertFalse(ns.MenagerieUI.IsShown(), "menagerie closed on second toggle")
            end,
        },
        {
            name = "syncs shell backdrop, reaction triggers, and refresh without error",
            fn = function()
                local ns, env = loadAzerotchi({ now = 40000 })
                ns.Store.AdoptEgg("gryphon", "Pip", 40000)
                env.eventFrame.scripts.OnEvent(env.eventFrame, "PLAYER_LOGIN")

                T.assertFalse(ns.AdoptionUI.IsShown(), "skips adoption picker when active pet exists")
                ns.ShellUI.SetBackdrop("dungeon")
                T.assertEqual(ns.ShellUI.GetBackdrop(), "dungeon", "updated shell backdrop")
                ns.ShellUI.TriggerReaction("dungeon_clear", 3.0)
                local anim = ns.ShellUI.GetAnimator()
                T.assertEqual(anim:GetCurrentReactionId(), "dungeon_clear", "shell animator playing dungeon_clear")
            end,
        },
        {
            name = "mounts SettingsUI into native Blizzard Options -> AddOns and opens via /tchi settings",
            fn = function()
                local registeredName = nil
                local openedCategoryId = nil
                _G.Settings = {
                    RegisterCanvasLayoutCategory = function(panel, name)
                        registeredName = name
                        return { GetID = function() return 42 end, panel = panel }
                    end,
                    RegisterAddOnCategory = function() end,
                    OpenToCategory = function(id)
                        openedCategoryId = id
                    end,
                }
                local ns, env = loadAzerotchi({ now = 50000 })
                env.eventFrame.scripts.OnEvent(env.eventFrame, "PLAYER_LOGIN")

                T.assertEqual(registeredName, "Azerotchi", "registered Azerotchi native settings category")
                T.assertEqual(ns.SettingsUI.GetCategoryID(), 42, "stored category ID")

                ns.Commands.Handle("settings")
                T.assertEqual(openedCategoryId, 42, "/tchi settings opens native AddOn category")
                _G.Settings = nil
            end,
        },
        {
            name = "paginates Menagerie beyond 5 pets and clears transient reactions when switching or emptying",
            fn = function()
                local ns, env = loadAzerotchi({ now = 60000 })
                -- Adopt 1 pet on the current character + 6 companions on alts to exercise Account Family pagination
                ns.Store.AdoptEgg("gryphon", "Pet1", 60000)
                for i = 2, 7 do
                    ns.Store.AdoptEgg("gryphon", "Pet" .. tostring(i), 60000, "Alt" .. tostring(i) .. "-Forever")
                end
                env.eventFrame.scripts.OnEvent(env.eventFrame, "PLAYER_LOGIN")

                -- Pagination reaches page 2 and clamps out-of-range pages
                ns.MenagerieUI.Show()
                T.assertEqual(ns.MenagerieUI.GetPage(), 1, "starts on page 1")
                ns.MenagerieUI.SetPage(2)
                T.assertEqual(ns.MenagerieUI.GetPage(), 2, "navigates to page 2 for pets 6-7")
                ns.MenagerieUI.SetPage(99)
                T.assertEqual(ns.MenagerieUI.GetPage(), 2, "clamps to max page")

                -- Active reaction clears when releasing/replacing companion
                ns.ShellUI.TriggerReaction("evolve", 5.0)
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "evolve", "playing evolve")
                ns.Store.ReleasePet(nil, 60010)
                ns.ShellUI.Refresh()
                T.assertTrue(ns.ShellUI.GetAnimator():GetCurrentReactionId() ~= "evolve", "cleared outgoing reaction on release")

                -- Switching to a brand-new alt with no pet resets empty shell cleanly
                _G.UnitName = function() return "NewAlt" end
                ns.Store.Init(60020)
                ns.ShellUI.Refresh()
                T.assertEqual(ns.ShellUI.GetAnimator().species, "mystery", "empty state resets to generic mystery egg")
            end,
        },
    })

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

                -- Emotes (/thanks and /dance) only mirror player's own emotes
                ns.ShellUI.GetAnimator():ClearReaction()
                ns.Hooks.HandleEvent("CHAT_MSG_TEXT_EMOTE", "Thrall thanks you.")
                T.assertEqual(ns.ShellUI.GetAnimator().activeReaction, nil, "ignores other players' emotes")
                ns.Hooks.HandleEvent("CHAT_MSG_TEXT_EMOTE", "You thank Thrall.")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "thanks", "mirrors /thanks")

                env.setNow(200010)
                ns.Hooks.HandleEvent("CHAT_MSG_TEXT_EMOTE", "You burst into dance.")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "dance", "mirrors /dance")

                -- Loot: ignores other players' fish AND ignores substring false positives like Steel Lockbox
                ns.ShellUI.GetAnimator():ClearReaction()
                ns.Hooks.HandleEvent("CHAT_MSG_LOOT", "Thrall receives loot: [Raw Brilliant Smallfish].")
                ns.Hooks.HandleEvent("CHAT_MSG_LOOT", "You receive loot: [Steel Lockbox].")
                T.assertEqual(pet.weights.fishing, 0, "ignores other players' loot and Steel Lockbox")

                -- Self fish loot awards fishing weight and triggers fishing reaction
                ns.Hooks.HandleEvent("CHAT_MSG_LOOT", "You receive loot: [Raw Brilliant Smallfish].")
                T.assertTrue(pet.weights.fishing > 0, "self fish loot adds fishing Mystery Egg weight")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "fishing", "triggers fishing reaction")

                -- Quest turn-in awards questing XP and quest_complete celebration
                ns.Hooks.HandleEvent("QUEST_TURNED_IN", 101, 500, 100)
                T.assertTrue(pet.weights.questing >= 22, "quest turn-in adds questing weight")
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "quest_complete", "triggers quest_complete")

                -- Falling movement check: short jump ignored, sustained unprotected fall triggers falling
                ns.ShellUI.GetAnimator():ClearReaction()
                _G.IsFalling = function() return true end
                ns.Hooks.PollMovement(200020)
                T.assertEqual(ns.ShellUI.GetAnimator().activeReaction, nil, "initial jump poll does not trigger falling")
                ns.Hooks.PollMovement(200022)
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

    T.suite("Azerotchi Uncontained Mode (Free-Range Roaming & Calm Timer)", {
        {
            name = "enforces anti-yo-yo calm cooldown after combat and supports manual /tchi roam",
            fn = function()
                local ns, env = loadAzerotchi({ now = 400000 })
                local pet = ns.Store.AdoptEgg("gryphon", "Pip", 400000)
                env.eventFrame.scripts.OnEvent(env.eventFrame, "PLAYER_LOGIN")

                -- Eggs cannot roam outside the shell
                local okEgg, reasonEgg = ns.RoamUI.LetOut(true)
                T.assertFalse(okEgg, "egg blocked from roaming")
                T.assertEqual(reasonEgg, "egg", "reason is egg")

                -- Once hatched, manual /tchi roam lets pet out immediately
                pet.stage = "baby"
                ns.Commands.Handle("roam")
                T.assertTrue(ns.RoamUI.IsUncontained(), "pet roaming after /tchi roam")

                -- Entering combat zips pet back into shell
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                T.assertFalse(ns.RoamUI.IsUncontained(), "auto-contained on combat pull")
                T.assertEqual(ns.RoamUI.GetCalmSince(), nil, "calm timer cleared during combat")

                -- Leaving combat starts 180s calm cooldown
                env.setNow(400030)
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                T.assertEqual(ns.RoamUI.GetCalmSince(), 400030, "calm timer started on combat end")

                -- 60s later: still contained (no yo-yoing between pulls!)
                T.assertFalse(ns.RoamUI.CheckCalmTimer(400090), "stays contained before calm cooldown expires")
                T.assertFalse(ns.RoamUI.IsUncontained(), "still contained at +60s")

                -- Another pull resets calm timer
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                env.setNow(400120)
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                T.assertFalse(ns.RoamUI.CheckCalmTimer(400250), "still contained after reset (+130s < 180s)")

                -- After full 180s of uninterrupted calm, pet wanders back out automatically
                T.assertTrue(ns.RoamUI.CheckCalmTimer(400305), "auto-releases after uninterrupted calm")
                T.assertTrue(ns.RoamUI.IsUncontained(), "now roaming freely")

                -- Walking Step moves posX along screen edge
                local x0 = ns.RoamUI.GetPosX()
                ns.RoamUI.Step(1.0)
                T.assertTrue(ns.RoamUI.GetPosX() ~= x0, "roaming pet walks horizontally along screen edge")

                -- Contained Mode Only blocks roaming and recalls pet immediately
                ns.Store.GetSettings().containedOnly = true
                ns.RoamUI.Contain("setting")
                local okOnly, reasonOnly = ns.RoamUI.LetOut(true)
                T.assertFalse(okOnly, "containedOnly blocks LetOut")
                T.assertEqual(reasonOnly, "contained_only", "reason is contained_only")
            end,
        },
        {
            name = "stays strictly contained inside dungeons and pops out to celebrate on dungeon clear",
            fn = function()
                local ns, env = loadAzerotchi({ now = 500000 })
                local pet = ns.Store.AdoptEgg("whelpling", "Ember", 500000)
                pet.stage = "adult"
                env.eventFrame.scripts.OnEvent(env.eventFrame, "PLAYER_LOGIN")

                -- Roaming outside before entering dungeon
                T.assertTrue(ns.RoamUI.LetOut(true), "roaming outside")
                T.assertTrue(ns.RoamUI.IsUncontained(), "is uncontained")

                -- Enter dungeon -> immediately recalled and blocked from leaving
                _G.IsInInstance = function() return true, "party" end
                _G.GetInstanceInfo = function() return "The Deadmines", "party", 1, "Normal", 5, 0, false, 36 end
                ns.Hooks.HandleEvent("PLAYER_ENTERING_WORLD")
                T.assertFalse(ns.RoamUI.IsUncontained(), "recalled on entering dungeon")
                local okInst, reasonInst = ns.RoamUI.LetOut(true)
                T.assertFalse(okInst, "cannot leave shell inside uncleared dungeon")
                T.assertEqual(reasonInst, "instance", "reason is instance")

                -- Dungeon cleared -> pops out to celebrate with dungeon_clear!
                ns.Hooks.HandleEvent("LFG_COMPLETION_REWARD")
                T.assertTrue(ns.RoamUI.IsUncontained(), "pops out to celebrate on dungeon clear")
                T.assertEqual(ns.RoamUI.GetAnimator():GetCurrentReactionId(), "dungeon_clear", "playing dungeon_clear celebration")

                _G.IsInInstance = nil
                _G.GetInstanceInfo = nil
            end,
        },
        {
            name = "discovers multiple visible UI perches (Action Bar, Chat Frame) and hops cleanly between them",
            fn = function()
                local ns, env = loadAzerotchi({ now = 600000 })
                local pet = ns.Store.AdoptEgg("murloc", "Bloop", 600000)
                pet.stage = "baby"
                env.eventFrame.scripts.OnEvent(env.eventFrame, "PLAYER_LOGIN")

                -- Mock visible MainActionBar and SquawkerMainFrame (isolate from other suites' globals)
                local prevPlayer, prevCluster, prevMinimap = _G.PlayerFrame, _G.MinimapCluster, _G.Minimap
                _G.PlayerFrame = nil
                _G.MinimapCluster = nil
                _G.Minimap = nil
                _G.MainActionBar = {
                    IsShown = function() return true end,
                    GetLeft = function() return 400 end,
                    GetRight = function() return 880 end,
                    GetTop = function() return 90 end,
                    GetEffectiveScale = function() return 1.0 end,
                }
                _G.SquawkerMainFrame = {
                    IsShown = function() return true end,
                    GetLeft = function() return 20 end,
                    GetRight = function() return 360 end,
                    GetTop = function() return 260 end,
                    GetEffectiveScale = function() return 1.0 end,
                }

                local perches = ns.RoamUI.DiscoverPerches()
                T.assertEqual(#perches, 3, "discovered actionbar + chat + bottom fallback")
                T.assertEqual(perches[1].id, "actionbar", "actionbar perch discovered")
                T.assertEqual(perches[2].id, "chat", "chat perch discovered")

                T.assertTrue(ns.RoamUI.LetOut(false), "released onto first perch")
                T.assertEqual(ns.RoamUI.GetCurrentPerchId(), "actionbar", "starts perched on action bar")

                -- Parabolic hop over to Chat Frame
                T.assertTrue(ns.RoamUI.HopToPerch("chat"), "initiated hop to chat frame")
                ns.RoamUI.Step(0.35)
                ns.RoamUI.Step(0.40)
                T.assertEqual(ns.RoamUI.GetCurrentPerchId(), "chat", "landed cleanly on top of chat frame")

                _G.MainActionBar = nil
                _G.SquawkerMainFrame = nil
                _G.PlayerFrame = prevPlayer
                _G.MinimapCluster = prevCluster
                _G.Minimap = prevMinimap
            end,
        },
        {
            name = "handles combat reload, queued dungeon clear, persistent sick sync, and roaming evolution",
            fn = function()
                local ns, env = loadAzerotchi({ now = 700000 })
                local pet = ns.Store.AdoptEgg("gryphon", "Pip", 700000)
                pet.stage = "baby"
                pet.growthXP = ns.Sim.STAGE_ADULT_XP - 10
                env.eventFrame.scripts.OnEvent(env.eventFrame, "PLAYER_LOGIN")

                -- /reload mid-combat: InCombatLockdown() blocks LetOut even without PLAYER_REGEN_DISABLED
                _G.InCombatLockdown = function() return true end
                local okReload, reasonReload = ns.RoamUI.LetOut(true)
                T.assertFalse(okReload, "blocks roam when InCombatLockdown is true")
                T.assertEqual(reasonReload, "combat", "reason is combat")

                -- Dungeon clear while still in combat queues celebration until combat ends
                _G.IsInInstance = function() return true, "party" end
                _G.GetInstanceInfo = function() return "The Deadmines", "party", 1, "Normal", 5, 0, false, 36 end
                ns.Hooks.HandleEvent("PLAYER_ENTERING_WORLD")
                ns.Hooks.HandleEvent("LFG_COMPLETION_REWARD")
                T.assertFalse(ns.RoamUI.IsUncontained(), "waits for combat to drop before popping out")

                _G.InCombatLockdown = function() return false end
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                T.assertTrue(ns.RoamUI.IsUncontained(), "immediately pops out once combat drops")
                T.assertEqual(ns.RoamUI.GetAnimator():GetCurrentReactionId(), "dungeon_clear", "plays queued dungeon_clear")

                -- Evolving while roaming triggers evolve on RoamUI animator
                ns.RoamUI.GetAnimator():ClearReaction()
                pet.stage = "baby"
                pet.growthXP = ns.Sim.STAGE_ADULT_XP - 10
                local res = ns.Sim.AddGrowthXP(pet, 20, "questing", 700010, "Alliance")
                ns.OnPetUpdated(pet, res)
                T.assertEqual(pet.stage, "adult", "evolved to adult")
                T.assertEqual(ns.RoamUI.GetAnimator():GetCurrentReactionId(), "evolve", "roaming animator plays evolve")

                -- Persistent sick state acquired inside shell syncs when letting pet out
                ns.RoamUI.Contain("manual")
                _G.C_Secrets = { ShouldAurasBeSecret = function() return false end }
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function() return nil end,
                    GetDebuffDataByIndex = function(_, i)
                        if i == 1 then return { name = "Poison", dispelName = "Poison" } end
                        return nil
                    end,
                }
                ns.Hooks.HandleEvent("UNIT_AURA", "player")
                T.assertTrue(ns.RoamUI.LetOut(true), "let out while sick")
                T.assertEqual(ns.RoamUI.GetAnimator():GetCurrentReactionId(), "sick", "synced persistent sick reaction onto RoamUI")

                _G.InCombatLockdown = nil
                _G.IsInInstance = nil
                _G.GetInstanceInfo = nil
                _G.C_Secrets = nil
                _G.C_UnitAuras = nil
            end,
        },
    })

    T.suite("Azerotchi Cozy SFX & Species Voices", {
        {
            name = "resolves per-species mood voices and respects mute, channel, combat-quiet, and throttle",
            fn = function()
                local ns, env = loadAzerotchi({ now = 800000 })
                local pet = ns.Store.AdoptEgg("murloc", "Bloop", 800000)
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

                -- Duplicate identical milestone fanfares within the coalescing window are suppressed (e.g. hatch + level_up)
                T.assertFalse(ns.Sound.PlayReaction("hatch", { now = 800020.2 }), "coalesces duplicate fanfare milestone within window")
                T.assertTrue(ns.Sound.PlayReaction("hatch", { now = 800022.0 }), "allows milestone again after coalescing window")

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
                T.assertEqual(pet.energy, 66, "settling by campfire gently boosts energy")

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
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "swimming", "swimming sets unified underwater snorkel reaction")
                swim, submerge = false, true
                ns.Hooks.PollMovement(950075)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "swimming", "submerged also triggers unified underwater snorkel reaction")
                swim, submerge, stealth = false, false, true
                ns.Hooks.PollMovement(950080)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "stealth", "IsStealthed sets persistent stealth tiptoe")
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
                T.assertTrue(ov1 >= 4 / 16 and ov2 <= 5 / 16, "lifering maps into row 4 of 4x16 overlay sheet")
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
                ns.Sim.AddGrowthXP(pet, 22, "questing", 980200, "Horde")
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
                pet.weights.fishing = 50
                local hatchRes = ns.Sim.AddGrowthXP(pet, ns.Sim.STAGE_BABY_XP, "fishing", 1001000, "Alliance")
                ns.OnPetUpdated(pet, hatchRes)
                local logAfterHatch = ns.Store.GetLog(pet, "milestone")
                T.assertEqual(#logAfterHatch, 1, "hatch logged as milestone")
                T.assertTrue(string.find(logAfterHatch[1].reason or "", "fishing", 1, true) ~= nil, "Mystery hatch logs dominant playstyle")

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
                T.assertEqual(milestones[1].reason, "Cleared The Deadmines", "dungeon clear records instance name")
                T.assertEqual(milestones[2].reason, "Defeated Hogger", "boss kill records encounter name")
                T.assertEqual(milestones[3].reason, "Reached Level 12", "level up records player level")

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

                -- Mystery Egg tie-break & zero-weight fallback match ResolveMystery exactly
                local spZero, catZero = ns.Species.ResolveMystery({ combat = 0, fishing = 0, questing = 0, travel = 0 }, "Alliance")
                T.assertEqual(spZero, "gryphon", "zero weights fall back to Alliance gryphon")
                T.assertEqual(catZero, nil, "zero weights return nil playstyle")
                local spTie, catTie = ns.Species.ResolveMystery({ combat = 0, fishing = 10, questing = 0, travel = 10 }, "Alliance")
                T.assertEqual(spTie, "ram", "tied travel & fishing resolve to travel+fishing hybrid ram")
                T.assertEqual(catTie, "travel", "tied travel & fishing report travel")

                -- Zero-weight hatch logs faction affinity reason via PLAYER_LOGOUT tick
                ns.Store.ClearLog(petA)
                petA.growthXP = ns.Sim.STAGE_BABY_XP - 1
                petA.lastTickAt = 1010000
                env.setNow(1013600)
                env.eventFrame.scripts.OnEvent(env.eventFrame, "PLAYER_LOGOUT")
                local logoutMilestones = ns.Store.GetLog(petA, "milestone")
                T.assertEqual(#logoutMilestones, 1, "logout tick records hatch milestone")
                T.assertEqual(logoutMilestones[1].reason, "Mystery Egg (faction affinity)", "zero-weight Mystery hatch logs faction affinity")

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

                -- /tchi nap recovers grumpiness and logs both care highlight and recovery transition via shared PerformCareAction
                petB.stage = "baby"
                petB.fullness = 80
                petB.mood = 38
                petB.energy = 50
                petB.isGrumpy = true
                env.setNow(1015000)
                ns.Commands.Handle("nap")
                local careAndMood = ns.Store.GetLog(petB, "mood_care")
                T.assertEqual(careAndMood[1].text, "Cheered up!", "/tchi nap logs grumpy recovery")
                T.assertEqual(careAndMood[2].text, "Took a cozy nap", "/tchi nap logs care highlight")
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

                -- Sustained unprotected fall (>= 1.2s) DOES trigger falling panic
                ns.Hooks.PollMovement(1020003.0)
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "falling", "sustained 1.5s unprotected fall triggers falling")

                -- Popping Slow Fall / Skyborne graceful fall mid-fall clears panic and switches to happy flight goggles
                local buffs = { { name = "Graceful Fall", spellId = 99999 } }
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function(_, idx) return buffs[idx] end,
                    GetDebuffDataByIndex = function() return nil end,
                }
                ns.Hooks.CheckPlayerAuras(1020003.5)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "flight", "airborne graceful fall switches to flight goggles")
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

                -- Regression: sub-second GetTime() detects a 1.3s continuous fall even when integer GetServerTime() only advances by 1s
                falling = true
                simTime = 110.05
                ns.Hooks.PollMovement()
                T.assertEqual(ns.ShellUI.GetAnimator().activeReaction, nil, "initial fall poll starts GetTime clock")
                simTime = 111.40 -- 1.35s later, integer server time only moved 110 -> 111 (delta 1)
                ns.Hooks.PollMovement()
                T.assertEqual(ns.ShellUI.GetAnimator():GetCurrentReactionId(), "falling", "1.35s fall triggers panic via GetTime() even when integer server time delta is 1")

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
                unsubA = ns.Events.On("OnFalling", handlerA)
                ns.Events.On("OnFalling", handlerA) -- idempotent duplicate
                local unsubB = ns.Events.On("OnFalling", handlerB)
                T.assertEqual(ns.Events.Count("OnFalling"), 2, "idempotent On registers each handler once")

                ns.Events.Emit("OnFalling", "first")
                T.assertEqual(#log, 2, "re-entrant Off during Emit does not skip handlerB")
                T.assertEqual(log[1], "A:first", "handlerA ran first")
                T.assertEqual(log[2], "B:first", "handlerB ran second")

                ns.Events.Emit("OnFalling", "second")
                T.assertEqual(#log, 3, "handlerA stayed unsubscribed on next emit")
                T.assertEqual(log[3], "B:second", "only handlerB received second emit")
                unsubB()
                T.assertEqual(ns.Events.Count("OnFalling"), 0, "unsubB removes final listener")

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
                ns.Hooks.PollMovement(1030022, 101.5)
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
                local pet = ns.Store.AdoptEgg("murloc", "Murky", 1040000)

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
                T.assertTrue(string.find(ns.Sound.GetVoicePath(pet, "annoyed"), "Species\\murloc\\voice_annoyed.mp3", 1, true) ~= nil, "annoyed voice resolves to species-specific clip")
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
                    T.assertTrue(u2 > u1 and v2 > v1 and v1 >= 8 / 16 and v2 <= 10 / 16, cid .. " maps into rows 8-9 of 4x16 sheet")
                    anim:TriggerReaction(cid, 0)
                    local snap1 = anim:Step(0.05) -- frame 1 (wind-up)
                    T.assertEqual(snap1.overlayId, cid, cid .. " wind-up uses base workshop prop")
                    T.assertEqual(snap1.overlayMode, "scene", cid .. " uses scene overlay mode")
                    T.assertEqual(snap1.overlayOffsetY, 0, cid .. " workshop prop stays grounded")
                    T.assertEqual(snap1.v1, 8 / 16, cid .. " pet renders side-profile work_side row 8")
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
                local pet = ns.Store.AdoptEgg("whelpling", "Spark", 1070000)
                ns.ShellUI.Init()
                ns.ShellUI.Show()

                -- 1. Side-profile rows (walk_side=9, sit_side=10, fly_side=11) & facing semantics
                local anim = ns.Animator.Create({ species = "whelpling", stage = "baby", facing = -1 })
                anim:SetBaseState("walk")
                local walkSnap = anim:Step(0.05)
                T.assertEqual(walkSnap.v1, 9 / 16, "walk uses walk_side row 9")
                T.assertTrue(walkSnap.u1 > walkSnap.u2, "walk_side flips horizontally when facing == -1")

                anim:TriggerReaction("campfire", 0)
                local campSnap = anim:Step(0.05)
                T.assertEqual(campSnap.v1, 10 / 16, "campfire uses sit_side row 10")
                T.assertTrue(campSnap.u2 > campSnap.u1, "sit_side forces right-facing UVs toward campfire")
                T.assertEqual(anim.facing, -1, "saved roaming facing preserved")
                anim:ClearReaction()

                anim:TriggerReaction("flight", 0)
                local flySnap = anim:Step(0.05)
                T.assertEqual(flySnap.v1, 11 / 16, "flight uses fly_side row 11")
                T.assertTrue(flySnap.u2 > flySnap.u1, "fly_side forces right-facing UVs to match aviator goggles")
                anim:ClearReaction()

                anim:TriggerReaction("swimming", 0)
                local swimSnap = anim:Step(0.05)
                T.assertEqual(swimSnap.v1, 11 / 16, "swimming uses fly_side row 11")
                anim:ClearReaction()

                anim:TriggerReaction("eat")
                local eatSnap = anim:Step(0.05)
                T.assertEqual(eatSnap.v1, 8 / 16, "eat dining scene uses side-profile work_side row 8")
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
                    T.assertEqual(s1.v1, 8 / 16, gid .. " uses side-profile work_side row 8")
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

                -- 1. All 9 collectible backdrops exist in 4x4 backdrops.tga; starter forest is pre-unlocked
                T.assertEqual(#ns.Assets.BACKDROP_CATALOG, 9, "9 collectible travel backdrops")
                local d0, total = ns.Store.GetDiscoveredBackdropCount()
                T.assertEqual(d0, 1, "starts with 1 unlocked backdrop (forest)")
                T.assertEqual(total, 9, "9 total collectible backdrops")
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
                ns2.Store.AdoptEgg("whelpling", "Cinder", 1081005)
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

                -- 5. Hatched pet wears non-blocking Santa hat while idle/happy/walking, and preserves grumpy/sleepy moods
                pet.stage = "baby"
                pet.fullness = 60
                pet.energy = 60
                pet.mood = 60
                ns.ShellUI.Refresh()
                local idleSnap = ns.ShellUI.GetAnimator():GetRenderSnapshot()
                T.assertEqual(idleSnap.reactionId, "idle", "baseState remains idle (non-blocking)")
                T.assertEqual(idleSnap.overlayId, "holiday_winter_hat", "idle hatched pet wears Santa hat")
                T.assertEqual(idleSnap.overlayMode, "worn", "Santa hat renders in worn mode")

                pet.fullness = 90
                pet.energy = 90
                pet.mood = 90
                ns.ShellUI.Refresh()
                local happySnap = ns.ShellUI.GetAnimator():GetRenderSnapshot()
                T.assertEqual(happySnap.reactionId, "happy", "happy mood animation is preserved")
                T.assertEqual(happySnap.overlayId, "holiday_winter_hat", "happy pet still wears Santa hat")

                pet.isGrumpy = true
                ns.ShellUI.Refresh()
                local grumpySnap = ns.ShellUI.GetAnimator():GetRenderSnapshot()
                T.assertEqual(grumpySnap.reactionId, "grumpy", "grumpy mood animation is preserved during Winter Veil")
                T.assertEqual(grumpySnap.overlayId, "grumpy", "grumpy overlay is preserved instead of Santa hat")

                pet.isGrumpy = false
                pet.energy = 10
                ns.ShellUI.Refresh()
                local sleepySnap = ns.ShellUI.GetAnimator():GetRenderSnapshot()
                T.assertEqual(sleepySnap.reactionId, "sleep", "sleepy mood animation is preserved during Winter Veil")
                T.assertEqual(sleepySnap.overlayId, "zzz", "zzz overlay is preserved instead of Santa hat")

                -- Restore content mood for reaction/roaming checks
                pet.fullness = 60
                pet.energy = 60
                pet.mood = 60
                ns.ShellUI.Refresh()

                -- 6. Higher-priority scenes (campfire, combat with or without combat gear) override/suppress the hat
                local buffs = { { name = "Cozy Fire", spellId = 7353 } }
                _G.C_UnitAuras = {
                    GetBuffDataByIndex = function(_, idx) return buffs[idx] end,
                    GetDebuffDataByIndex = function() return nil end,
                }
                ns.Hooks.CheckPlayerAuras(1090005, 500.0)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), "campfire", "campfire overrides Winter Veil hat")
                T.assertEqual(ns.ShellUI.GetAnimator():GetRenderSnapshot().overlayId, "campfire", "campfire overlay replaces Santa hat")
                buffs = {}
                ns.Hooks.CheckPlayerAuras(1090010, 505.0)
                T.assertEqual(ns.Hooks.GetPersistentReaction(), nil, "campfire clears cleanly")
                T.assertEqual(ns.ShellUI.GetAnimator():GetRenderSnapshot().overlayId, "holiday_winter_hat", "Winter Veil hat restores after campfire ends")

                ns.Store.GetSettings().combatGearEnabled = false
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                T.assertEqual(ns.ShellUI.GetAnimator():GetRenderSnapshot().overlayId, nil, "combat suppresses Santa hat even when combat gear is off")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                T.assertEqual(ns.ShellUI.GetAnimator():GetRenderSnapshot().overlayId, "holiday_winter_hat", "Winter Veil hat restores after combat")

                -- 7. Roaming is NOT blocked during Winter Veil (pet walks and wears hat while walking)
                ns.RoamUI.Init()
                local letOutOk = ns.RoamUI.LetOut(true)
                T.assertTrue(letOutOk, "pet can roam during Winter Veil")
                -- Let the brief LetOut greeting wave expire, then step into normal walking
                ns.RoamUI.Step(3.5)
                ns.RoamUI.Step(0.5)
                local roamSnap = ns.RoamUI.GetAnimator():GetRenderSnapshot()
                T.assertEqual(ns.RoamUI.GetAnimator().activeReaction, nil, "holiday hat does not block RoamUI with an activeReaction")
                T.assertEqual(roamSnap.reactionId, "walk", "roaming pet walks freely during Winter Veil")
                T.assertEqual(roamSnap.overlayId, "holiday_winter_hat", "roaming pet wears Santa hat while walking")
                ns.RoamUI.Contain("manual")

                -- 8. Calendar rollover past Jan 2 immediately removes the hat without stale caching
                ns.Store.GetSettings().holidayMode = "auto"
                local simCal = { month = 12, monthDay = 25 }
                _G.C_DateAndTime = { GetCurrentCalendarTime = function() return simCal end }
                T.assertEqual(ns.ShellUI.GetAnimator():GetRenderSnapshot().overlayId, "holiday_winter_hat", "Dec 25 in Auto mode shows Santa hat")
                simCal = { month = 1, monthDay = 3 }
                T.assertEqual(ns.ShellUI.GetAnimator():GetRenderSnapshot().overlayId, nil, "Jan 3 calendar rollover removes Santa hat immediately")

                -- Turning holidayMode off clears the hat cleanly
                simCal = { month = 12, monthDay = 25 }
                ns.Store.GetSettings().holidayMode = "off"
                T.assertEqual(ns.ShellUI.GetAnimator():GetRenderSnapshot().overlayId, nil, "off mode clears Winter Veil hat immediately")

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
                T.assertEqual(#ns.Milestones.CATALOG, 16, "16 total milestones registered (10 casual/any + 6 combat)")
                local uCount, tCount = ns.Store.GetUnlockedMilestoneCount()
                T.assertEqual(uCount, 0, "starts with 0 unlocked milestones")
                T.assertEqual(tCount, 16, "total milestone count is 16")

                for i = 1, #ns.Milestones.CATALOG do
                    local def = ns.Milestones.CATALOG[i]
                    local tex, u1, u2, v1, v2 = ns.Assets.GetCosmeticTexCoords(def.cosmetic.id)
                    local expectedTex = def.cosmetic.overlayId and ns.Assets.TEXTURES.overlays or ns.Assets.TEXTURES.cosmetics
                    T.assertEqual(tex, expectedTex, "cosmetic texture points to expected atlas for " .. def.id)
                    T.assertTrue(u2 > u1 and v2 > v1, "valid UV bounds for " .. def.cosmetic.id)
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

                -- Growth milestone (All Grown Up)
                pet.stage = "adult"
                ns.Events.Emit("OnPetEvolved", pet, 1200)
                T.assertTrue(ns.Store.IsMilestoneUnlocked("all_grown_up"), "All Grown Up unlocked on adult evolution")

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
                local altPet = ns.Store.AdoptEgg("murloc", "Puddles", 2000, "Jaina-Forever")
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

                -- Animator renders cosmetic from cosmetics.tga on idle
                local anim = ns.Animator.Create()
                anim:SyncFromPet(pet)
                anim:SetBaseState("idle")
                local snap = anim:GetRenderSnapshot()
                T.assertEqual(snap.overlayTexture, ns.Assets.TEXTURES.cosmetics, "idle renders equipped cosmetic from cosmetics.tga")
                T.assertEqual(snap.overlayId, "dungeon_crown", "snapshot overlayId reports equipped cosmetic")
                T.assertEqual(snap.overlayMode, "worn", "equipped cosmetic uses worn overlayMode")

                -- Equipped cosmetic takes precedence over live Winter Veil holiday hat
                ns.Store.GetSettings().holidayMode = "winter_veil"
                local holidaySnap = anim:GetRenderSnapshot()
                T.assertEqual(holidaySnap.overlayTexture, ns.Assets.TEXTURES.cosmetics, "equipped cosmetic overrides live holiday hat")

                -- Combat reaction overrides equipped cosmetic
                anim:TriggerReaction("combat_tank", 5, 10)
                local combatSnap = anim:GetRenderSnapshot()
                T.assertEqual(combatSnap.overlayId, "gear_tank", "combat outfit overrides cosmetic during combat")
                anim:ClearReaction()

                -- Unhatched eggs do not wear cosmetics
                pet.stage = "egg"
                anim:SyncFromPet(pet)
                anim:SetBaseState("idle")
                local eggSnap = anim:GetRenderSnapshot()
                T.assertEqual(eggSnap.overlayTexture, nil, "eggs do not render equipped cosmetics")
                pet.stage = "adult"
                anim:SyncFromPet(pet)

                -- WardrobeUI toggle via slash command, live progress refresh & pagination
                ns.Milestones.EvaluateAll(pet, 1150) -- settle adult milestone before spying on non-unlock refresh
                T.assertFalse(ns.WardrobeUI.IsShown(), "WardrobeUI hidden initially")
                ns.Commands.Handle("wardrobe")
                T.assertTrue(ns.WardrobeUI.IsShown(), "/tchi wardrobe opens WardrobeUI")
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

                T.assertEqual(ns.WardrobeUI.GetPage(), 1, "starts on page 1")
                ns.WardrobeUI.SetPage(2)
                T.assertEqual(ns.WardrobeUI.GetPage(), 2, "navigates to page 2 for 10 casual cosmetics (5/view)")
                ns.WardrobeUI.SetPage(99)
                T.assertEqual(ns.WardrobeUI.GetPage(), 2, "clamps page to max page")

                -- Unequip clears cosmetic cleanly
                T.assertTrue(ns.Store.SetEquippedCosmetic(nil, pet), "can unequip cosmetic")
                T.assertEqual(ns.Store.GetEquippedCosmetic(pet), nil, "equipped cosmetic cleared")
                ns.Commands.Handle("wardrobe")
                T.assertFalse(ns.WardrobeUI.IsShown(), "/tchi wardrobe toggles WardrobeUI closed")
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
                T.assertEqual(ns.AdoptionUI.GetScrollOffset(), 6, "scroll offset clamps to total - visible (12 - 6)")
                T.assertEqual(adoptFrame._speciesRows[6].choice, "mystery", "last scrolled row is Mystery Egg")
                T.assertTrue(string.find(adoptFrame._speciesRows[6].badge.text or "", "Playstyle", 1, true) ~= nil, "Mystery Egg shows Playstyle badge")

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
                T.assertEqual(played[#played], ns.Sound.FILES.portal_out, "LetOut plays portal_out.mp3")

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

                -- WardrobeUI mode switching via icon toggle buttons & scrolling
                ns.WardrobeUI.Show()
                local wf = _G.AzerotchiWardrobeFrame
                T.assertEqual(ns.WardrobeUI.GetMode(), "casual", "WardrobeUI defaults to casual mode")
                wf._combatIconBtn.scripts.OnClick(wf._combatIconBtn)
                T.assertEqual(ns.WardrobeUI.GetMode(), "combat", "combat icon button switches to combat mode")
                ns.WardrobeUI.SetScrollOffset(99)
                T.assertEqual(ns.WardrobeUI.GetScrollOffset(), 5, "combat list (10 items - 5 visible) clamps scroll offset to 5")
                wf._casualIconBtn.scripts.OnClick(wf._casualIconBtn)
                T.assertEqual(ns.WardrobeUI.GetMode(), "casual", "casual icon button switches back to casual mode")
                T.assertEqual(ns.WardrobeUI.GetScrollOffset(), 0, "mode switch resets scroll offset to 0")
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

                _G.Enum = prevEnum
                _G.C_Weather = prevWeather
                _G.C_DateAndTime = prevDateAndTime
                _G.issecretvalue = prevIsSecret
            end,
        },
    })
end
