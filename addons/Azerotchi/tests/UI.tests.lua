---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field, undefined-field
local Helper = dofile("addons/Azerotchi/tests/TestHelper.lua")
local loadAzerotchi = Helper.loadAzerotchi

return function(T)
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
                ns.ShellUI.SetMinimized(true)
                T.assertTrue(ns.Store.GetSettings().minimized, "persisted minimized=true")
                T.assertFalse(env.frames.AzerotchiShellFrame:IsShown(), "shell hidden when minimized")
                T.assertTrue(env.frames.AzerotchiBadgeFrame:IsShown(), "badge shown when minimized")

                -- Restore shell
                ns.ShellUI.SetMinimized(false)
                T.assertFalse(ns.Store.GetSettings().minimized, "persisted minimized=false")
                T.assertTrue(env.frames.AzerotchiShellFrame:IsShown(), "shell restored")

                -- Menagerie / Daycare toggle
                ns.MenagerieUI.Toggle()
                T.assertTrue(ns.MenagerieUI.IsShown(), "daycare opened via MenagerieUI.Toggle")
                ns.MenagerieUI.Toggle()
                T.assertFalse(ns.MenagerieUI.IsShown(), "daycare closed via MenagerieUI.Toggle")
            end,
        },
        {
            name = "renders shared account-wide Daycare playpen with own resting pets and offline alt pets (excluding only current Active pet) (#352)",
            fn = function()
                local ns, env = loadAzerotchi({ now = 45000, playerName = "Aeloria", realmName = "Forever" })
                -- Current character (Aeloria) adopts 2 pets -> Pip rests in Daycare, Murky is Active
                local pip = ns.Store.AdoptEgg("gryphon", "Pip", 45000, "Aeloria-Forever")
                pip.stage = "adult"
                local murky = ns.Store.AdoptEgg("moonkin", "Murky", 45005, "Aeloria-Forever")
                murky.stage = "baby"
                -- Offline alt (Thrall) has 2 pets -> Fang rests in Daycare, Cinder is Thrall's active pet
                local fang = ns.Store.AdoptEgg("wolf", "Fang", 45000, "Thrall-Forever")
                fang.stage = "adult"
                local cinder = ns.Store.AdoptEgg("raptor", "Cinder", 45005, "Thrall-Forever")
                cinder.stage = "baby"

                ns.MenagerieUI.Show()
                local mf = env.frames["AzerotchiMenagerieFrame"]
                T.assertNotNil(mf and mf._playpenActors, "Daycare playpen actors created")

                -- Collect visible playpen actor IDs: should include Pip (own Daycare) + Fang & Cinder (all offline alt pets), NOT Murky (current Active)
                local seen = {}
                local visibleCount = 0
                for i = 1, #mf._playpenActors do
                    local a = mf._playpenActors[i]
                    if a.btn.shown and a.petId then
                        seen[a.petId] = a
                        visibleCount = visibleCount + 1
                    end
                end
                T.assertEqual(visibleCount, 3, "playpen shows all 3 non-active account companions")
                T.assertNotNil(seen[pip.id], "Aeloria's resting companion Pip appears in playpen")
                T.assertNotNil(seen[fang.id], "Thrall's resting companion Fang appears in playpen")
                T.assertNotNil(seen[cinder.id], "Thrall's offline active companion Cinder appears in playpen")
                T.assertEqual(seen[murky.id], nil, "Aeloria's currently active companion Murky is excluded from playpen")

                -- Stepping playpen animation runs cleanly without error
                ns.MenagerieUI.StepPlaypen(0.5)
                ns.MenagerieUI.StepPlaypen(0.5)

                -- Clicking an alt visitor in the playpen is read-only (does not steal or change active pet)
                seen[cinder.id].btn.scripts.OnClick(seen[cinder.id].btn)
                T.assertEqual(ns.Store.GetActivePet("Aeloria-Forever").id, murky.id, "clicking alt visitor in playpen does not steal it")

                -- Clicking own resting pet in the playpen brings it out
                seen[pip.id].btn.scripts.OnClick(seen[pip.id].btn)
                T.assertEqual(ns.Store.GetActivePet("Aeloria-Forever").id, pip.id, "clicking own pet in playpen brings it out")
            end,
        },
        {
            name = "anchors playpen hats on sleeping Baby/Adult & hopping frames and sets DIALOG/toplevel on dialog windows",
            fn = function()
                local ns, env = loadAzerotchi({ now = 46000, playerName = "Aeloria", realmName = "Forever" })
                -- Adopt 2 companions on alt so both appear in playpen (1 Adult, 1 Baby), both wearing unlocked winter_hat
                local adultPet = ns.Store.AdoptEgg("galestrider", "Buckbeak", 46000, "Alt-Forever")
                adultPet.stage = "adult"
                ns.Store.UnlockMilestone("merrymaker", adultPet, 46001, "Alt-Forever")
                ns.Store.SetEquippedCosmetic("winter_hat", adultPet)

                local babyPet = ns.Store.AdoptEgg("galestrider", "Pip", 46005, "Alt-Forever")
                babyPet.stage = "baby"
                ns.Store.SetEquippedCosmetic("winter_hat", babyPet)

                ns.MenagerieUI.Show()
                local mf = env.frames["AzerotchiMenagerieFrame"]
                local adultActor, babyActor
                for i = 1, #mf._playpenActors do
                    local a = mf._playpenActors[i]
                    if a.petId == adultPet.id then adultActor = a end
                    if a.petId == babyPet.id then babyActor = a end
                end
                T.assertNotNil(adultActor, "adult pet appears in playpen")
                T.assertNotNil(babyActor, "baby pet appears in playpen")

                -- Force both to nap (sleep pose, frame 1): hat must drop onto curled sleeping head (not float at +11px!)
                adultActor.behavior = "nap"
                adultActor.behaviorTimer = 10
                adultActor.animFrame = 1
                adultActor.animAccum = 0
                babyActor.behavior = "nap"
                babyActor.behaviorTimer = 10
                babyActor.animFrame = 1
                babyActor.animAccum = 0
                ns.MenagerieUI.StepPlaypen(0.01)

                local hatDef = ns.Milestones.GetCosmeticDef("winter_hat")
                local expectedAdultSleep = ns.Paperdoll.PlaceCosmetic(hatDef, "galestrider", "adult", "sleep", 1, false, false, {})
                local expectedBabySleep = ns.Paperdoll.PlaceCosmetic(hatDef, "galestrider", "baby", "sleep", 1, false, false, {})
                T.assertTrue(adultActor.cosTex.shown, "sleeping adult shows equipped winter_hat")
                T.assertTrue(babyActor.cosTex.shown, "sleeping baby shows equipped winter_hat")
                T.assertEqual(adultActor.cosTex.width, ns.Paperdoll.Project(expectedAdultSleep.size, 38), "adult playpen hat projects linearly to 38px")
                T.assertEqual(babyActor.cosTex.width, ns.Paperdoll.Project(expectedBabySleep.size, 38), "baby playpen hat projects linearly to 38px")
                T.assertTrue(babyActor.cosTex.width < adultActor.cosTex.width, "baby playpen hat scales smaller than adult")
                local sleepAdultY = adultActor.cosTex.point[5]
                T.assertEqual(sleepAdultY, ns.Paperdoll.Project(expectedAdultSleep.y, 38), "sleeping adult hat tracks sleep crown socket")
                T.assertEqual(babyActor.cosTex.point[5], ns.Paperdoll.Project(expectedBabySleep.y, 38), "sleeping baby hat tracks sleep crown socket")

                -- Hopping (happy pose) tracks rig socket bounce across successive frames 1 -> 2 -> 3
                adultActor.behavior = "hop"
                adultActor.behaviorTimer = 10
                adultActor.animFrame = 1
                adultActor.animAccum = 0
                ns.MenagerieUI.StepPlaypen(0.01)
                local hopY1 = adultActor.cosTex.point[5]
                ns.MenagerieUI.StepPlaypen(0.25)
                ns.MenagerieUI.StepPlaypen(0.20) -- > 0.42s advances to frame 2
                local hopY2 = adultActor.cosTex.point[5]
                ns.MenagerieUI.StepPlaypen(0.25)
                ns.MenagerieUI.StepPlaypen(0.20) -- > 0.42s advances to frame 3
                local hopY3 = adultActor.cosTex.point[5]
                T.assertTrue(sleepAdultY < hopY1, "sleeping adult hat sits lower than upright hopping hat")
                local expectedHop1 = ns.Paperdoll.PlaceCosmetic(hatDef, "galestrider", "adult", "happy", 1, false, false, {})
                local expectedHop2 = ns.Paperdoll.PlaceCosmetic(hatDef, "galestrider", "adult", "happy", 2, false, false, {})
                local expectedHop3 = ns.Paperdoll.PlaceCosmetic(hatDef, "galestrider", "adult", "happy", 3, false, false, {})
                T.assertEqual(hopY1, ns.Paperdoll.Project(expectedHop1.y, 38), "hopping adult frame 1 hat matches happy f1 socket")
                T.assertEqual(hopY2, ns.Paperdoll.Project(expectedHop2.y, 38), "hopping adult frame 2 hat matches happy f2 socket")
                T.assertEqual(hopY3, ns.Paperdoll.Project(expectedHop3.y, 38), "hopping adult frame 3 hat matches happy f3 socket")

                -- Wandering uses walk_side + side-profile hat sprites
                adultActor.behavior = "wander"
                adultActor.behaviorTimer = 10
                adultActor.dir = 1
                adultActor.animFrame = 1
                adultActor.animAccum = 0
                ns.MenagerieUI.StepPlaypen(0.01)
                local _, _, _, sideV1 = ns.Assets.GetCosmeticTexCoords("winter_hat", true, false)
                T.assertEqual(adultActor.cosTex.uv[3], sideV1, "wandering playpen companion uses side-profile hat row")
                T.assertTrue(adultActor.cosTex.point[4] > 0, "right-facing wandering hat shifts forward onto side-profile head")

                -- Companion Rename via Store.RenamePet, /tchi rename, and Daycare Rename dialog
                local ownPet = ns.Store.AdoptEgg("gryphon", "OldName", 46010, "Aeloria-Forever")
                local okAlt = ns.Store.RenamePet(adultPet.id, "Stolen", "Aeloria-Forever", 46011)
                T.assertFalse(okAlt, "cannot rename another character's companion")
                local okOwn, newName = ns.Store.RenamePet(ownPet.id, "Skywing", "Aeloria-Forever", 46012)
                T.assertTrue(okOwn, "can rename own companion")
                T.assertEqual(newName, "Skywing", "RenamePet returns sanitized new name")
                T.assertEqual(ownPet.name, "Skywing", "pet.name updated in store")
                ns.MenagerieUI.Refresh()
                T.assertNotNil(mf._activeRenameBtn, "Daycare active card exposes Rename button")
                mf._activeRenameBtn.scripts.OnClick(mf._activeRenameBtn)
                local rf = env.frames["AzerotchiRenameFrame"]
                T.assertNotNil(rf, "Rename dialog created on click")
                T.assertEqual(rf.frameStrata, "DIALOG", "Rename dialog uses DIALOG strata")
                T.assertTrue(rf.toplevel, "Rename dialog enables SetToplevel(true)")
                rf._input:SetText("Stormbeak")
                rf._saveBtn.scripts.OnClick(rf._saveBtn)
                T.assertEqual(ownPet.name, "Stormbeak", "Rename dialog saves new companion name")

                -- Dialog windows configure DIALOG strata, SetToplevel(true), and Raise() on Show()
                ns.AdoptionUI.Show()
                ns.HubUI.Show()
                ns.WelcomeUI.Show()
                local af = env.frames["AzerotchiAdoptionFrame"]
                local hf = env.frames["AzerotchiHubFrame"]
                local wf = env.frames["AzerotchiWelcomeFrame"]
                T.assertEqual(mf.frameStrata, "DIALOG", "MenagerieUI uses DIALOG strata")
                T.assertTrue(mf.toplevel, "MenagerieUI enables SetToplevel(true)")
                T.assertTrue(mf.raiseCount >= 1, "MenagerieUI calls Raise() on Show()")
                T.assertEqual(af.frameStrata, "DIALOG", "AdoptionUI uses DIALOG strata")
                T.assertTrue(af.toplevel, "AdoptionUI enables SetToplevel(true)")
                T.assertTrue(af.raiseCount >= 1, "AdoptionUI calls Raise() on Show()")
                T.assertEqual(hf.frameStrata, "DIALOG", "HubUI uses DIALOG strata")
                T.assertTrue(hf.toplevel, "HubUI enables SetToplevel(true)")
                T.assertTrue(hf.raiseCount >= 1, "HubUI calls Raise() on Show()")
                T.assertEqual(wf.frameStrata, "DIALOG", "WelcomeUI uses DIALOG strata")
                T.assertTrue(wf.toplevel, "WelcomeUI enables SetToplevel(true)")
                T.assertTrue(wf.raiseCount >= 1, "WelcomeUI calls Raise() on Show()")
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

                -- Once hatched, manual RoamUI.LetOut lets pet out immediately
                pet.stage = "baby"
                ns.RoamUI.LetOut(true)
                T.assertTrue(ns.RoamUI.IsUncontained(), "pet roaming after LetOut(true)")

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
                local pet = ns.Store.AdoptEgg("galestrider", "Ember", 500000)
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
                local pet = ns.Store.AdoptEgg("ram", "Bloop", 600000)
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
            name = "avoids overlapping UI frames, keeps bottom fallback out of multi-perch rotation, and auto-dodges newly opened panels",
            fn = function()
                local ns, env = loadAzerotchi({ now = 610000 })
                local pet = ns.Store.AdoptEgg("moonkin", "Hoot", 610000)
                pet.stage = "baby"
                env.eventFrame.scripts.OnEvent(env.eventFrame, "PLAYER_LOGIN")

                local prevPlayer, prevCluster, prevMinimap = _G.PlayerFrame, _G.MinimapCluster, _G.Minimap
                local prevMainActionBar, prevChat = _G.MainActionBar, _G.SquawkerMainFrame
                local prevGetChildren = _G.UIParent and _G.UIParent.GetChildren or nil
                _G.PlayerFrame = nil
                _G.MinimapCluster = nil
                _G.Minimap = nil

                local actionBar = {
                    IsVisible = function() return true end,
                    GetLeft = function() return 200 end,
                    GetRight = function() return 1000 end,
                    GetBottom = function() return 0 end,
                    GetTop = function() return 54 end,
                    GetEffectiveScale = function() return 1.0 end,
                    GetNumRegions = function() return 2 end,
                }
                local chatFrame = {
                    IsVisible = function() return true end,
                    GetLeft = function() return 20 end,
                    GetRight = function() return 340 end,
                    GetBottom = function() return 120 end,
                    GetTop = function() return 280 end,
                    GetEffectiveScale = function() return 1.0 end,
                    GetNumRegions = function() return 2 end,
                }
                -- Addon bar sitting directly above the left/center of the action bar (like a cast/meter bar)
                local addonBar = {
                    IsVisible = function() return true end,
                    GetLeft = function() return 200 end,
                    GetRight = function() return 620 end,
                    GetBottom = function() return 60 end,
                    GetTop = function() return 92 end,
                    GetEffectiveScale = function() return 1.0 end,
                    GetNumRegions = function() return 1 end,
                }
                -- Tooltip and full-screen container should be ignored and never block perches
                local tooltipFrame = {
                    IsVisible = function() return true end,
                    GetName = function() return "GameTooltip" end,
                    GetFrameStrata = function() return "TOOLTIP" end,
                    GetLeft = function() return 0 end,
                    GetRight = function() return 1280 end,
                    GetBottom = function() return 0 end,
                    GetTop = function() return 400 end,
                    GetEffectiveScale = function() return 1.0 end,
                    GetNumRegions = function() return 2 end,
                }
                local fullOverlay = {
                    IsVisible = function() return true end,
                    GetLeft = function() return 0 end,
                    GetRight = function() return 1280 end,
                    GetBottom = function() return 0 end,
                    GetTop = function() return 720 end,
                    GetEffectiveScale = function() return 1.0 end,
                    GetNumRegions = function() return 1 end,
                }
                local blockingPanel = {
                    shown = false,
                    IsVisible = function(self) return self.shown end,
                    GetLeft = function() return 180 end,
                    GetRight = function() return 1050 end,
                    GetBottom = function() return 40 end,
                    GetTop = function() return 220 end,
                    GetEffectiveScale = function() return 1.0 end,
                    GetNumRegions = function() return 3 end,
                }

                _G.MainActionBar = actionBar
                _G.SquawkerMainFrame = chatFrame
                _G.UIParent.GetChildren = function()
                    return actionBar, chatFrame, addonBar, tooltipFrame, fullOverlay, blockingPanel
                end

                -- 1. Action bar perch carves out the [200..620] addon bar (+28px pet half-width -> 648..976)
                local perches = ns.RoamUI.DiscoverPerches()
                T.assertEqual(perches[1].id, "actionbar", "actionbar perch discovered with partial clearance")
                T.assertTrue(perches[1].minX >= 648, "carved actionbar minX clears addon bar (" .. tostring(perches[1].minX) .. ")")
                T.assertTrue(perches[1].maxX <= 976, "actionbar maxX stays inside bar bounds")
                T.assertEqual(perches[2].id, "chat", "chat perch unaffected by tooltip/fullscreen overlay")

                -- 2. Roam frame uses MEDIUM strata (below tooltips/dialogs)
                T.assertTrue(ns.RoamUI.LetOut(false), "released onto actionbar")
                local roamFrame = _G.AzerotchiRoamFrame
                T.assertEqual(roamFrame.frameStrata, "MEDIUM", "roam frame uses MEDIUM strata")
                T.assertEqual(ns.RoamUI.GetCurrentPerchId(), "actionbar", "starts on actionbar")
                T.assertTrue(ns.RoamUI.GetPosX() >= 648, "pet spawns on the unobstructed right segment")

                -- 3. Multi-perch hops never drop onto bottom fallback when real perches exist
                for _ = 1, 6 do
                    ns.RoamUI.HopToPerch()
                    ns.RoamUI.Step(0.70)
                    T.assertTrue(ns.RoamUI.GetCurrentPerchId() ~= "bottom", "multi-perch never hops to bottom fallback")
                end

                -- 4. Opening a panel over the actionbar triggers an automatic hop away on perchSync
                ns.RoamUI.HopToPerch("actionbar")
                ns.RoamUI.Step(0.70)
                T.assertEqual(ns.RoamUI.GetCurrentPerchId(), "actionbar", "back on actionbar before panel opens")
                blockingPanel.shown = true
                ns.RoamUI.Step(0.55)
                T.assertTrue(ns.RoamUI.IsHopping(), "pet immediately hops away when panel covers current perch")
                ns.RoamUI.Step(0.70)
                T.assertEqual(ns.RoamUI.GetCurrentPerchId(), "chat", "auto-dodged onto unobstructed chat perch")

                -- 5. Unreadable GetBottom() on an obstacle is rejected (never invents a rect down to y=0)
                local brokenBottomFrame = {
                    IsVisible = function() return true end,
                    GetLeft = function() return 0 end,
                    GetRight = function() return 400 end,
                    GetBottom = function() error("secret") end,
                    GetTop = function() return 500 end,
                    GetEffectiveScale = function() return 1.0 end,
                    GetNumRegions = function() return 1 end,
                }
                _G.UIParent.GetChildren = function()
                    return actionBar, chatFrame, brokenBottomFrame
                end
                local perchesWithBroken = ns.RoamUI.DiscoverPerches()
                T.assertEqual(perchesWithBroken[2].id, "chat", "broken GetBottom obstacle is rejected and does not block chat")

                -- 6. Visible descendants extending past their parent's bounds (e.g. Hub tabs) and
                --    children inside skipped full-screen containers are detected as obstacles
                local overflowingTab = {
                    IsVisible = function() return true end,
                    GetLeft = function() return 620 end,
                    GetRight = function() return 656 end,
                    GetBottom = function() return 60 end,
                    GetTop = function() return 96 end,
                    GetEffectiveScale = function() return 1.0 end,
                    GetNumRegions = function() return 1 end,
                }
                addonBar.GetChildren = function()
                    return overflowingTab
                end
                local childInsideFullOverlay = {
                    IsVisible = function() return true end,
                    GetLeft = function() return 20 end,
                    GetRight = function() return 340 end,
                    GetBottom = function() return 285 end,
                    GetTop = function() return 360 end,
                    GetEffectiveScale = function() return 1.0 end,
                    GetNumRegions = function() return 1 end,
                }
                fullOverlay.GetChildren = function()
                    return childInsideFullOverlay
                end
                _G.UIParent.GetChildren = function()
                    return actionBar, chatFrame, addonBar, fullOverlay
                end
                local perchesWithChildren = ns.RoamUI.DiscoverPerches()
                T.assertEqual(perchesWithChildren[1].id, "actionbar", "actionbar still has clear right span")
                T.assertTrue(
                    perchesWithChildren[1].minX >= 684,
                    "overflowing child tab extends carved exclusion (" .. tostring(perchesWithChildren[1].minX) .. ")"
                )
                T.assertEqual(perchesWithChildren[2].id, "bottom", "chat blocked by visible child inside full-screen container")

                -- 7. When all real perches AND the entire bottom band are obstructed, recall back to shell
                local totalBlocker = {
                    IsVisible = function() return true end,
                    GetLeft = function() return 0 end,
                    GetRight = function() return 1280 end,
                    GetBottom = function() return 20 end,
                    GetTop = function() return 400 end,
                    GetEffectiveScale = function() return 1.0 end,
                    GetNumRegions = function() return 2 end,
                }
                _G.UIParent.GetChildren = function()
                    return actionBar, chatFrame, totalBlocker
                end
                ns.RoamUI.Step(0.55)
                T.assertFalse(ns.RoamUI.IsUncontained(), "recalls companion to shell when no unobstructed perch exists")
                local okBlocked, reasonBlocked = ns.RoamUI.LetOut(false)
                T.assertFalse(okBlocked, "LetOut refuses when every perch is obstructed")
                T.assertEqual(reasonBlocked, "obstructed", "LetOut reports obstructed reason")

                _G.MainActionBar = prevMainActionBar
                _G.SquawkerMainFrame = prevChat
                _G.PlayerFrame = prevPlayer
                _G.MinimapCluster = prevCluster
                _G.Minimap = prevMinimap
                _G.UIParent.GetChildren = prevGetChildren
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

                -- Evolving while roaming plays the perch evolution ceremony, then triggers evolve on RoamUI animator (#463)
                ns.RoamUI.GetAnimator():ClearReaction()
                pet.stage = "baby"
                pet.growthXP = ns.Sim.STAGE_ADULT_XP - 10
                local res = ns.Sim.AddGrowthXP(pet, 20, 700010)
                ns.OnPetUpdated(pet, res)
                T.assertEqual(pet.stage, "adult", "evolved to adult")
                T.assertTrue(ns.RoamUI.IsCeremonyActive(), "roaming evolution starts perch ceremony")
                ns.RoamUI.Step(1.6)
                T.assertFalse(ns.RoamUI.IsCeremonyActive(), "perch ceremony completes after 1.5s")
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
        {
            name = "disables shell care buttons while roaming while keeping direct roaming pet/annoy clicks active (#410)",
            fn = function()
                local ns = loadAzerotchi({ now = 750000 })
                ns.Store.Init(750000)
                ns.ShellUI.Init()
                ns.RoamUI.Init()

                local pet = ns.Store.AdoptEgg("gryphon", "Sir Roamsalot", 750000)
                pet.stage = "baby"
                pet.fullness = 60
                pet.mood = 60
                pet.energy = 60
                ns.ShellUI.Show()
                ns.ShellUI.Refresh()

                local shell = _G.AzerotchiShellFrame
                local btns = shell._careButtons
                T.assertEqual(#btns, 3, "shell exposes 3 care buttons")
                for i = 1, #btns do
                    T.assertFalse(btns[i]._disabled, "care button " .. i .. " enabled while contained")
                end

                -- Let companion out to roam -> all 3 shell care buttons disable and ignore clicks
                T.assertTrue(ns.RoamUI.LetOut(true), "let companion out to roam")
                local tipLines = {}
                _G.GameTooltip = {
                    SetOwner = function() tipLines = {} end,
                    SetText = function(_, txt) tipLines[#tipLines + 1] = txt end,
                    AddLine = function(_, txt) tipLines[#tipLines + 1] = txt end,
                    Show = function() end,
                    Hide = function() end,
                }
                for i = 1, #btns do
                    T.assertTrue(btns[i]._disabled, "care button " .. i .. " disabled while roaming")
                    T.assertEqual(btns[i]._disabledReason, "roaming", "disabled reason is roaming")
                    btns[i].scripts.OnEnter(btns[i])
                    local tip = table.concat(tipLines, "\n")
                    T.assertTrue(string.find(tip, "Out Roaming", 1, true) ~= nil, "disabled roaming button tooltip explains Out Roaming")
                    btns[i].scripts.OnClick(btns[i], "LeftButton")
                end
                T.assertEqual(pet.fullness, 60, "disabled shell Snack does not feed roaming pet")
                T.assertEqual(pet.mood, 60, "disabled shell Pet does not pet roaming pet")
                T.assertEqual(pet.energy, 60, "disabled shell Nap does not nap roaming pet")

                -- Direct left-clicking the roaming companion still pets (and annoys!) them
                local roamFrame = _G.AzerotchiRoamFrame
                roamFrame.scripts.OnClick(roamFrame, "LeftButton")
                T.assertTrue(pet.mood > 60, "direct click on roaming companion still boosts mood")
                -- Rapidly clicking the roaming companion still triggers Annoyed
                for _ = 1, 5 do
                    roamFrame.scripts.OnClick(roamFrame, "LeftButton")
                end
                T.assertTrue(ns.Sim.IsAnnoyed(pet, ns.Store.Now()), "rapid clicks on roaming companion still trigger Annoyed")

                -- Calling companion home re-enables shell care buttons
                ns.RoamUI.Contain("manual")
                for i = 1, #btns do
                    T.assertFalse(btns[i]._disabled, "care button " .. i .. " re-enabled once companion returns to shell")
                end

                _G.GameTooltip = nil
            end,
        },
        {
            name = "disables shell care buttons and blocks care actions while flying or in comparable busy states",
            fn = function()
                local ns = loadAzerotchi({ now = 760000 })
                ns.Store.Init(760000)
                ns.ShellUI.Init()
                ns.Hooks.Init()
                ns.Hooks.ResetStateForTest()

                local pet = ns.Store.AdoptEgg("gryphon", "Sir Poopsalot", 760000)
                pet.stage = "baby"
                pet.fullness = 60
                pet.mood = 60
                pet.energy = 60
                ns.Store.GetSettings().combatShellMode = "stay"
                ns.Store.SetEquippedCombatCosmetic(pet, "none")
                ns.ShellUI.Show()
                ns.ShellUI.Refresh()

                local shell = _G.AzerotchiShellFrame
                local btns = shell._careButtons
                local tipLines = {}
                _G.GameTooltip = {
                    SetOwner = function() tipLines = {} end,
                    SetText = function(_, txt) tipLines[#tipLines + 1] = txt end,
                    AddLine = function(_, txt) tipLines[#tipLines + 1] = txt end,
                    Show = function() end,
                    Hide = function() end,
                }

                local function assertButtonsDisabled(expectedReason, expectedTitle)
                    for i = 1, #btns do
                        T.assertTrue(btns[i]._disabled, "care button " .. i .. " disabled for " .. expectedReason)
                        T.assertEqual(btns[i]._disabledReason, expectedReason, "disabled reason is " .. expectedReason)
                        btns[i].scripts.OnEnter(btns[i])
                        T.assertEqual(#tipLines, 2, "busy tooltip includes whimsical companion line for " .. expectedReason)
                        T.assertEqual(tipLines[1], expectedTitle, "tooltip title matches " .. expectedTitle)
                        T.assertTrue(tipLines[2]:find(pet.name, 1, true) ~= nil, "busy tooltip names companion for " .. expectedReason)
                    end
                end

                local function assertButtonsEnabled(ctx)
                    for i = 1, #btns do
                        T.assertFalse(btns[i]._disabled, "care button " .. i .. " enabled (" .. ctx .. ")")
                        T.assertEqual(btns[i]._disabledReason, nil, "no disabled reason (" .. ctx .. ")")
                    end
                end

                assertButtonsEnabled("baseline idle")

                -- 1. Flight path (UnitOnTaxi) disables all care buttons and blocks clicks / PerformCareAction
                _G.UnitOnTaxi = function() return true end
                ns.Hooks.PollMovement(760001, 1.0)
                assertButtonsDisabled("flight", "In Flight")
                for i = 1, #btns do
                    btns[i].scripts.OnClick(btns[i], "LeftButton")
                end
                T.assertEqual(pet.fullness, 60, "disabled Snack ignored in flight")
                T.assertEqual(pet.mood, 60, "disabled Pet ignored in flight")
                T.assertEqual(pet.energy, 60, "disabled Nap ignored in flight")
                local flightCare = ns.PerformCareAction(pet, "pet", 760001)
                T.assertFalse(flightCare.ok, "PerformCareAction blocked in flight")
                T.assertEqual(flightCare.reason, "busy", "PerformCareAction reason is busy")
                T.assertEqual(flightCare.disabledReason, "flight", "PerformCareAction disabledReason is flight")

                -- Landing re-enables care buttons immediately
                _G.UnitOnTaxi = function() return false end
                ns.Hooks.PollMovement(760002, 2.0)
                assertButtonsEnabled("landed from taxi")

                -- 2. Direct flying mount (IsFlying)
                _G.IsFlying = function() return true end
                ns.ShellUI.Refresh()
                assertButtonsDisabled("flight", "In Flight")
                _G.IsFlying = function() return false end
                ns.ShellUI.Refresh()
                assertButtonsEnabled("landed from flying mount")

                -- 3. Boat transit
                _G.GetSubZoneText = function() return "The Maiden's Virtue" end
                _G.GetZoneText = function() return "The Great Sea" end
                ns.Hooks.UpdateInstanceAndZone({ immediate = true, monoNow = 3.0 })
                assertButtonsDisabled("boat", "At Sea")
                _G.GetSubZoneText = function() return "Goldshire" end
                _G.GetZoneText = function() return "Elwynn Forest" end
                ns.Hooks.UpdateInstanceAndZone({ immediate = true, monoNow = 4.0 })
                assertButtonsEnabled("left boat")

                -- 4. Swimming (after enter threshold)
                _G.IsSwimming = function() return true end
                ns.Hooks.PollMovement(760005, 5.0)
                ns.Hooks.PollMovement(760007, 7.0)
                assertButtonsDisabled("swimming", "Swimming")
                _G.IsSwimming = function() return false end
                ns.Hooks.PollMovement(760008, 8.0)
                ns.Hooks.PollMovement(760009, 9.0)
                assertButtonsEnabled("exited water")

                -- 5. Combat (even with combat cosmetic = "none" and stay mode)
                ns.Hooks.HandleEvent("PLAYER_REGEN_DISABLED")
                assertButtonsDisabled("combat", "In Combat")
                ns.Hooks.HandleEvent("PLAYER_REGEN_ENABLED")
                assertButtonsEnabled("left combat")

                -- 6. Dead / Spirit form
                _G.UnitIsDeadOrGhost = function() return true end
                ns.Hooks.HandleEvent("PLAYER_DEAD")
                assertButtonsDisabled("dead", "Spirit Form")
                _G.UnitIsDeadOrGhost = function() return false end
                ns.Hooks.HandleEvent("PLAYER_UNGHOST")
                assertButtonsEnabled("resurrected")

                -- 7. Hearthstone / Teleport casting
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_START", "player", "cast-1", 8690)
                assertButtonsDisabled("teleport", "Teleporting")
                ns.Hooks.HandleEvent("UNIT_SPELLCAST_STOP", "player", "cast-1", 8690)
                assertButtonsEnabled("stopped hearthstone")

                -- 8. Short jump does NOT disable care buttons, sustained fall DOES, and landing re-enables immediately
                _G.IsFalling = function() return true end
                ns.Hooks.PollMovement(760020, 20.0)
                assertButtonsEnabled("short jump")
                ns.Hooks.PollMovement(760023, 23.0)
                assertButtonsDisabled("falling", "Falling")
                -- Landing detected on StepMovementFrame clears isFalling even if next poll is a short jump
                _G.IsFalling = function() return false end
                ns.Hooks.StepMovementFrame(0.05, 760024, 24.0)
                assertButtonsEnabled("landed from fall via StepMovementFrame")
                _G.IsFalling = function() return true end
                ns.Hooks.PollMovement(760024, 24.1)
                assertButtonsEnabled("subsequent short jump stays enabled")
                _G.IsFalling = function() return false end
                ns.Hooks.PollMovement(760025, 25.0)
                assertButtonsEnabled("landed from short jump")

                -- 9. Active stage ceremonies (shell & roaming) disable care buttons and block PerformCareAction
                T.assertTrue(ns.ShellUI.PlayStageCeremony("evolve", pet), "started shell evolve ceremony")
                assertButtonsDisabled("ceremony", "Busy")
                local shellCeremonyCare = ns.PerformCareAction(pet, "pet", 760026)
                T.assertFalse(shellCeremonyCare.ok, "PerformCareAction blocked during shell ceremony")
                T.assertEqual(shellCeremonyCare.reason, "busy", "shell ceremony block reason is busy")
                T.assertEqual(shellCeremonyCare.disabledReason, "ceremony", "shell ceremony disabledReason is ceremony")

                ns.RoamUI.Init()
                T.assertTrue(ns.RoamUI.LetOut(true), "let out companion for roaming ceremony check")
                T.assertTrue(ns.RoamUI.PlayEvolutionCeremony(pet), "started roaming evolve ceremony")
                local roamCeremonyCare = ns.PerformCareAction(pet, "pet", 760027)
                T.assertFalse(roamCeremonyCare.ok, "PerformCareAction blocked during roaming ceremony")
                T.assertEqual(roamCeremonyCare.reason, "busy", "roaming ceremony block reason is busy")
                T.assertEqual(roamCeremonyCare.disabledReason, "ceremony", "roaming ceremony disabledReason is ceremony")
                ns.RoamUI.Contain("manual")

                _G.UnitOnTaxi = nil
                _G.IsFlying = nil
                _G.IsSwimming = nil
                _G.IsFalling = nil
                _G.UnitIsDeadOrGhost = nil
                _G.GetSubZoneText = nil
                _G.GetZoneText = nil
                _G.GameTooltip = nil
            end,
        },
        {
            name = "shell care buttons use embossed metallic atlas and tint per shell finish",
            fn = function()
                local ns = loadAzerotchi({ now = 800000 })
                ns.Store.Init(800000)
                ns.ShellUI.Init()

                local pet = ns.Store.AdoptEgg("gryphon", "Sir Gleamsalot", 800000)
                pet.stage = "baby"
                ns.ShellUI.Show()

                local shell = _G.AzerotchiShellFrame
                local btns = shell._careButtons
                T.assertEqual(#btns, 3, "shell exposes 3 care buttons")

                for _, fin in ipairs(ns.Assets.SHELL_FINISHES) do
                    if fin.cosmeticId then
                        local ms = ns.Milestones.GetByCosmetic(fin.cosmeticId)
                        if ms then
                            ns.Store.UnlockMilestone(ms.id, pet, 800000)
                        end
                    end
                    T.assertTrue(ns.Store.SetEquippedShellFinish(fin.id), "equipped shell finish " .. fin.id)
                    ns.ShellUI.Refresh()

                    for i = 1, #btns do
                        local ic = btns[i]._icon
                        local hl = btns[i]._hl
                        T.assertEqual(ic.texture, ns.Assets.TEXTURES.shellButtons, fin.id .. " button " .. i .. " uses shell_buttons.tga")
                        T.assertEqual(ic.vertexColor[1], fin.buttonIconTint[1], fin.id .. " button " .. i .. " icon tint R")
                        T.assertEqual(ic.vertexColor[2], fin.buttonIconTint[2], fin.id .. " button " .. i .. " icon tint G")
                        T.assertEqual(ic.vertexColor[3], fin.buttonIconTint[3], fin.id .. " button " .. i .. " icon tint B")
                        T.assertEqual(hl.texture, ns.Assets.TEXTURES.shellButtons, fin.id .. " button " .. i .. " uses circular highlight texture")
                        T.assertEqual(hl.vertexColor[1], fin.buttonHighlight[1], fin.id .. " button " .. i .. " highlight tint R")
                    end
                end
            end,
        },
        {
            name = "minimap button ring is concentric and crops Egg/Baby/Adult portraits centered inside cell bounds (#477)",
            fn = function()
                local ns, env = loadAzerotchi({ now = 810000 })
                local prevMinimap = _G.Minimap
                local mockMinimap = _G.CreateFrame("Frame", "Minimap", _G.UIParent)
                mockMinimap:SetSize(140, 140)
                mockMinimap.GetWidth = function(self) return self.width or 140 end
                _G.Minimap = mockMinimap
                local ok, err = pcall(function()
                    ns.Store.Init(810000)
                    ns.MinimapButton.Init()

                    local mb = env.frames.AzerotchiMinimapButton
                    T.assertNotNil(mb, "minimap button created")
                    T.assertEqual(mb._border.point[1], "TOPLEFT", "tracking border anchored TOPLEFT")
                    T.assertEqual(mb._border.point[4], -1, "tracking border shifted -1px X to center gold ring on 31x31 button")
                    T.assertEqual(mb._border.point[5], 1, "tracking border shifted +1px Y to center gold ring on 31x31 button")
                    T.assertEqual(mb._bg.width, 21, "masked background fills inner gold bezel cleanly")
                    T.assertEqual(mb._iconTex.width, 21, "portrait icon matches masked background size")

                    -- Egg stage crops cleanly inside egg cell bounds
                    local pet = ns.Store.AdoptEgg("gryphon", "Pipsqueak", 810000)
                    ns.MinimapButton.Refresh()
                    local _, eu1, eu2, ev1, ev2 = ns.Assets.GetEggTexCoords("gryphon", 1)
                    local eggTC = mb._iconTex.uv
                    T.assertEqual(mb._iconTex.filterMode, "LINEAR", "minimap egg uses LINEAR filtering")
                    T.assertTrue(eggTC[1] > eu1 and eggTC[2] < eu2, "egg portrait trims outer horizontal padding")
                    T.assertTrue(eggTC[3] > ev1 and eggTC[4] <= ev2, "egg portrait stays inside bleed-free cell V bounds")

                    -- Baby stage zooms & centers on the lower-seated Baby Gryphon silhouette (trimming empty upper headroom)
                    pet.stage = "baby"
                    ns.MinimapButton.Refresh()
                    local _, bu1, bu2, bv1, bv2 = ns.Assets.GetPetTexCoords("gryphon", "baby", "idle", 1, false)
                    local babyTC = mb._iconTex.uv
                    T.assertEqual(mb._iconTex.filterMode, "LINEAR", "minimap baby uses LINEAR filtering")
                    T.assertTrue(babyTC[1] > bu1 and babyTC[2] < bu2, "baby portrait trims horizontal whitespace")
                    T.assertTrue(babyTC[3] > bv1 + 0.30 * (bv2 - bv1), "baby portrait trims empty upper headroom so sprite sits centered")
                    T.assertTrue(babyTC[4] <= bv2, "baby portrait never bleeds past bottom cell gutter")
                    local babyUFrac = (babyTC[2] - babyTC[1]) / (bu2 - bu1)
                    local babyVFrac = (babyTC[4] - babyTC[3]) / (bv2 - bv1)
                    T.assertTrue(math.abs(babyUFrac - babyVFrac) < 1e-6, "baby portrait crop preserves exact 1:1 square aspect ratio")

                    -- Adult stage uses a wider crop than Baby while still trimming empty headroom
                    pet.stage = "adult"
                    ns.MinimapButton.Refresh()
                    local _, au1, au2, av1, av2 = ns.Assets.GetPetTexCoords("gryphon", "adult", "idle", 1, false)
                    local adultTC = mb._iconTex.uv
                    local adultVFrac = (adultTC[4] - adultTC[3]) / (av2 - av1)
                    T.assertTrue(adultTC[3] > av1 and adultTC[4] <= av2, "adult portrait stays inside bleed-free cell V bounds")
                    T.assertTrue(adultVFrac > babyVFrac, "adult portrait crop accommodates taller Adult silhouette than Baby")
                end)
                _G.Minimap = prevMinimap
                if not ok then error(err, 0) end
            end,
        },
        {
            name = "ThemeUI.CreateScrollbar click-and-drag, track jump, release guards, mouse wheel & JournalUI scrollbar (#491)",
            fn = function()
                local ns = loadAzerotchi({ now = 900000 })
                local origCursor = _G.GetCursorPosition
                local origMouseDown = _G.IsMouseButtonDown
                local curX, curY = 500, 380
                local leftDown = true
                _G.GetCursorPosition = function() return curX, curY end
                _G.IsMouseButtonDown = function(btn) return btn == "LeftButton" and leftDown end

                local ok, err = pcall(function()
                    local offset = 0
                    local maxOffset = 20
                    local parent = CreateFrame("Frame", "TestScrollHost", UIParent)
                    local hitInsets = nil
                    local origCreateFrame = _G.CreateFrame
                    _G.CreateFrame = function(ft, name, p)
                        local f = origCreateFrame(ft, name, p)
                        f.SetHitRectInsets = function(_, l, r, t, b) hitInsets = { l, r, t, b } end
                        f.EnableMouseWheel = function(self, v) self.wheelEnabled = v end
                        f.GetTop = function() return 400 end
                        f.GetBottom = function() return 200 end
                        f.GetEffectiveScale = function() return 1 end
                        f.IsMouseOver = function() return false end
                        return f
                    end

                    local sb, thumb, updateThumb = ns.ThemeUI.CreateScrollbar(parent, {
                        width = 12,
                        height = 200,
                        getMaxOffset = function() return maxOffset end,
                        getOffset = function() return offset end,
                        setOffset = function(v) offset = v end,
                    })
                    _G.CreateFrame = origCreateFrame

                    T.assertNotNil(hitInsets, "scrollbar applies generous hit-rect insets")
                    T.assertTrue(hitInsets[1] < 0 and hitInsets[2] < 0, "horizontal hit padding widens grab zone")
                    T.assertTrue(sb.wheelEnabled == true, "scrollbar enables mouse wheel forwarding")

                    -- Track height 200, total 25, visible 5 -> ratio 0.2 -> thumbH = 40, travel = 160
                    updateThumb(25, 5, 0)
                    thumb.GetTop = function() return 400 + (thumb.point and thumb.point[5] or 0) end
                    thumb.GetBottom = function() return thumb.GetTop() - (thumb.height or 40) end
                    thumb.GetHeight = function() return thumb.height or 40 end

                    -- 1. Grabbing the thumb preserves grab offset (no jump) and drags smoothly even when X drifts far off track
                    curX, curY = 500, 380 -- middle of thumb (top=400, bot=360 -> grabOffset=20)
                    leftDown = true
                    sb.scripts.OnMouseDown(sb, "LeftButton")
                    T.assertTrue(sb._isDragging(), "OnMouseDown starts drag")
                    T.assertEqual(offset, 0, "clicking thumb does not jump offset")

                    -- Drift cursor horizontally off track (curX=900) while moving Y down by 80px -> 50% of 160 travel -> offset 10
                    curX, curY = 900, 300
                    sb.scripts.OnUpdate(sb, 0.016)
                    T.assertEqual(offset, 10, "dragging thumb halfway scrolls to offset 10 even with horizontal cursor drift")

                    -- Drag past bottom clamps cleanly to maxOffset (20)
                    curY = 100
                    sb.scripts.OnUpdate(sb, 0.016)
                    T.assertEqual(offset, 20, "dragging below track clamps to maxOffset")

                    -- Drag past top clamps cleanly to 0
                    curY = 520
                    sb.scripts.OnUpdate(sb, 0.016)
                    T.assertEqual(offset, 0, "dragging above track clamps to 0")

                    -- 2. Releasing LeftButton outside the frame stops drag via IsMouseButtonDown guard in OnUpdate
                    leftDown = false
                    sb.scripts.OnUpdate(sb, 0.016)
                    T.assertFalse(sb._isDragging(), "OnUpdate IsMouseButtonDown guard ends drag when LeftButton released")
                    T.assertEqual(sb.scripts.OnUpdate, nil, "ending drag detaches OnUpdate script")

                    -- 3. Clicking on track below thumb jumps immediately and continues dragging while held
                    updateThumb(25, 5, 0)
                    leftDown = true
                    curY = 220 -- near bottom of track (top=400, bottom=200, thumbH=40 -> frac=(400-(220+20))/160=1.0 -> offset=20)
                    sb.scripts.OnMouseDown(sb, "LeftButton")
                    T.assertEqual(offset, 20, "clicking bottom of track jumps straight to maxOffset")
                    T.assertTrue(sb._isDragging(), "track click transitions into active drag")
                    sb.scripts.OnHide(sb)
                    T.assertFalse(sb._isDragging(), "OnHide cleanly cancels drag")

                    -- 4. Direct OnMouseWheel on scrollbar scrolls & clamps
                    offset = 2
                    sb.scripts.OnMouseWheel(sb, -1)
                    T.assertEqual(offset, 3, "wheel down increments offset")
                    sb.scripts.OnMouseWheel(sb, 1)
                    T.assertEqual(offset, 2, "wheel up decrements offset")

                    -- 5. JournalUI uses ThemeUI.CreateScrollbar (no Newer/Older pagination buttons)
                    ns.Store.Init(900000)
                    local pet = ns.Store.AdoptEgg("gryphon", "Skybeak", 900000)
                    for i = 1, 15 do
                        ns.Store.AddLog(pet, "world", "Entry " .. tostring(i), "Detail", 900000 + i * 10, 0)
                    end
                    ns.JournalUI.Init()
                    ns.JournalUI.Show(pet.id)
                    local jf = _G.AzerotchiJournalFrame
                    T.assertNotNil(jf and jf._scrollBar, "JournalUI mounts draggable ThemeUI scrollbar")
                    jf._scrollBar.scripts.OnMouseWheel(jf._scrollBar, -1)
                    T.assertEqual(ns.JournalUI.GetScrollOffset(), 1, "JournalUI scrollbar wheel scrolls journal entries")
                    ns.JournalUI.Hide()
                end)

                _G.GetCursorPosition = origCursor
                _G.IsMouseButtonDown = origMouseDown
                if not ok then error(err, 0) end
            end,
        },
        {
            name = "Racial affinity UI indicators in AdoptionUI and Pet Info (WardrobeUI) (#492)",
            fn = function()
                local ns = loadAzerotchi({ now = 910000, raceFile = "NightElf", faction = "Alliance" })
                ns.Store.Init(910000)
                ns.HubUI.Init()
                ns.WardrobeUI.Init()
                ns.AdoptionUI.Init()

                -- AdoptionUI surfaces +20% XP on affinity row badge and tooltip
                ns.AdoptionUI.Show()
                local af = _G.AzerotchiAdoptionFrame
                local tipLines = {}
                local origTip = _G.GameTooltip
                _G.GameTooltip = {
                    SetOwner = function() tipLines = {} end,
                    SetText = function(_, t) tipLines[#tipLines + 1] = tostring(t or "") end,
                    AddLine = function(_, t) tipLines[#tipLines + 1] = tostring(t or "") end,
                    Show = function() end,
                    Hide = function() end,
                }
                local ok, err = pcall(function()
                    local firstRow = af and af._rows and af._rows[1] or nil
                    if firstRow and firstRow.badge then
                        T.assertTrue(string.find(firstRow.badge.text or "", "+20% XP", 1, true) ~= nil, "AdoptionUI affinity row badge shows +20% XP")
                    end
                    if firstRow and firstRow.button and firstRow.button.scripts.OnEnter then
                        firstRow.button.scripts.OnEnter(firstRow.button)
                        local joined = table.concat(tipLines, "\n")
                        T.assertTrue(string.find(joined, "+20% passive Growth XP", 1, true) ~= nil, "AdoptionUI affinity tooltip notes +20% Growth XP")
                    end
                    ns.AdoptionUI.Hide()

                    -- Pet Info (WardrobeUI) shows subtle (+20% XP) only for matching affinity pet
                    local nonAff = ns.Store.AdoptEgg("gryphon", "Gryph", 910000)
                    ns.WardrobeUI.Show()
                    local wf = _G.AzerotchiWardrobeFrame
                    T.assertNotNil(wf and wf._growthTitleFS, "WardrobeUI exposes growth title")
                    T.assertTrue(string.find(wf._growthTitleFS.text or "", "+20% XP", 1, true) == nil, "non-affinity pet omits +20% XP indicator")

                    local affPet = ns.Store.AdoptEgg("moonkin", "Hoot", 910010)
                    ns.WardrobeUI.Refresh()
                    T.assertTrue(string.find(wf._growthTitleFS.text or "", "+20% XP", 1, true) ~= nil, "matching affinity pet shows (+20% XP) in Pet Info")

                    -- Hovering growthCard shows stacked multiplier when Toasty Egg is active
                    ns.Sim.WarmEgg(affPet, 910010, 1200)
                    wf._growthCard.scripts.OnEnter(wf._growthCard)
                    local growthTip = table.concat(tipLines, "\n")
                    T.assertTrue(string.find(growthTip, "Racial Affinity: +20%", 1, true) ~= nil, "Growth card tooltip lists Racial Affinity bonus")
                    T.assertTrue(string.find(growthTip, "2.4x Growth XP", 1, true) ~= nil, "Growth card tooltip shows stacked 2.4x multiplier")
                    ns.WardrobeUI.Hide()
                    T.assertNotNil(nonAff, "nonAff pet reference kept")
                end)
                _G.GameTooltip = origTip
                if not ok then error(err, 0) end
            end,
        },
        {
            name = "SettingsUI wraps options in a scrollable ScrollFrame with ThemeUI scrollbar, mouse wheel, resize clamping & auto-hide (#500)",
            fn = function()
                local ns = loadAzerotchi({ now = 920000 })
                ns.Store.Init(920000)

                local viewH = 520
                local viewW = 600
                local origCreateFrame = _G.CreateFrame
                _G.CreateFrame = function(ft, name, p)
                    local f = origCreateFrame(ft, name, p)
                    f.frameType = ft
                    f.width = 0
                    f.height = 0
                    f.verticalScroll = 0
                    f.SetSize = function(self, w, h) self.width = w; self.height = h end
                    f.SetWidth = function(self, w) self.width = w end
                    f.SetHeight = function(self, h) self.height = h end
                    f.GetWidth = function(self)
                        if self.frameType == "ScrollFrame" then return viewW end
                        return self.width
                    end
                    f.GetHeight = function(self)
                        if self.frameType == "ScrollFrame" then return viewH end
                        return self.height
                    end
                    f.EnableMouseWheel = function(self, v) self.wheelEnabled = (v == true) end
                    f.SetScrollChild = function(self, child) self.scrollChild = child end
                    f.SetVerticalScroll = function(self, v) self.verticalScroll = v end
                    f.GetVerticalScroll = function(self) return self.verticalScroll end
                    return f
                end

                local ok, err = pcall(function()
                    ns.SettingsUI.Init()
                    local panel = ns.SettingsUI.GetPanel()
                    T.assertNotNil(panel, "SettingsUI builds panel")
                    T.assertNotNil(panel._scrollFrame, "SettingsUI mounts ScrollFrame")
                    T.assertNotNil(panel._scrollChild, "SettingsUI creates scrollChild")
                    T.assertNotNil(panel._scrollBar, "SettingsUI mounts ThemeUI scrollbar")
                    T.assertEqual(panel._scrollFrame.scrollChild, panel._scrollChild, "ScrollFrame attaches scrollChild")
                    T.assertTrue(panel._scrollFrame.wheelEnabled, "ScrollFrame enables mouse wheel")

                    local contentH = ns.SettingsUI.GetContentHeight()
                    T.assertTrue(contentH > viewH, "options content taller than standard 520px viewport triggers scroll")
                    T.assertEqual(panel._scrollChild.height, contentH, "scrollChild height matches measured contentHeight")
                    T.assertTrue(panel._scrollBar:IsShown(), "scrollbar is visible when content exceeds viewport height")
                    T.assertEqual(ns.SettingsUI.GetScrollOffset(), 0, "initial scroll offset starts at 0")

                    -- Mouse wheel down on ScrollFrame scrolls by 36px step
                    panel._scrollFrame.scripts.OnMouseWheel(panel._scrollFrame, -1)
                    T.assertEqual(ns.SettingsUI.GetScrollOffset(), 36, "wheel down advances scroll offset by 36px")
                    T.assertEqual(panel._scrollFrame:GetVerticalScroll(), 36, "ScrollFrame vertical scroll tracks offset")

                    -- Mouse wheel up clamps cleanly at 0
                    panel._scrollFrame.scripts.OnMouseWheel(panel._scrollFrame, 1)
                    panel._scrollFrame.scripts.OnMouseWheel(panel._scrollFrame, 1)
                    T.assertEqual(ns.SettingsUI.GetScrollOffset(), 0, "wheel up clamps at top (0)")

                    -- SetScrollOffset clamps to exact maxScroll so bottom controls are reachable without overshoot
                    local expectedMax = contentH - viewH
                    ns.SettingsUI.SetScrollOffset(9999)
                    T.assertEqual(ns.SettingsUI.GetScrollOffset(), expectedMax, "SetScrollOffset clamps cleanly to maxScroll")
                    T.assertEqual(panel._scrollFrame:GetVerticalScroll(), expectedMax, "ScrollFrame reaches exact bottom")

                    -- Scrollbar wheel up steps back from bottom
                    panel._scrollBar.scripts.OnMouseWheel(panel._scrollBar, 1)
                    T.assertEqual(ns.SettingsUI.GetScrollOffset(), expectedMax - 36, "scrollbar mouse wheel scrolls content")

                    -- Scrollbar height follows the dynamically anchored viewport height
                    panel._scrollBar.GetHeight = function() return viewH end

                    -- Resizing to a shorter still-overflowing viewport recalculates thumb height & bottom travel from live track height
                    viewH = 400
                    panel._scrollFrame.scripts.OnSizeChanged(panel._scrollFrame)
                    ns.SettingsUI.SetScrollOffset(9999)
                    local expectedThumbH = math.min(viewH, math.max(24, math.floor(viewH * (viewH / contentH) + 0.5)))
                    local expectedBottomY = -(viewH - expectedThumbH)
                    T.assertEqual(panel._scrollBar._thumb.height, expectedThumbH, "thumb height adapts to resized live scrollbar track height")
                    T.assertEqual(panel._scrollBar._thumb.point[5], expectedBottomY, "thumb bottom position tracks resized scrollbar travel")

                    -- Resizing viewport taller than contentH auto-hides scrollbar, resets scroll to 0, and syncs child width
                    viewH = contentH + 80
                    viewW = 680
                    panel._scrollFrame.scripts.OnSizeChanged(panel._scrollFrame)
                    T.assertEqual(ns.SettingsUI.GetScrollOffset(), 0, "tall viewport clamps scroll offset back to 0")
                    T.assertFalse(panel._scrollBar:IsShown(), "scrollbar hides automatically when all options fit")
                    T.assertEqual(panel._scrollChild.width, 680, "scrollChild width tracks wider Options canvas")

                    -- Shrinking viewport back and showing panel reveals scrollbar again
                    viewH = 520
                    panel.scripts.OnShow(panel)
                    T.assertTrue(panel._scrollBar:IsShown(), "OnShow reveals scrollbar again when viewport overflows")
                end)

                _G.CreateFrame = origCreateFrame
                if not ok then error(err, 0) end
            end,
        },
        {
            name = "Daycare playpen ambient pet-to-pet greetings, unlocked toy play, egg safety & Hide cleanup (#503)",
            fn = function()
                local ns, env = loadAzerotchi({ now = 62000, playerName = "Aeloria", realmName = "Forever" })
                -- Own resting pet (Pip) + active pet (Bramble) on Aeloria; Fang + StarEgg on Alt
                local p1 = ns.Store.AdoptEgg("gryphon", "Pip", 62000, "Aeloria-Forever")
                p1.stage = "adult"
                p1.growthXP = 500
                local activePet = ns.Store.AdoptEgg("ram", "Bramble", 62001, "Aeloria-Forever")
                activePet.stage = "baby"
                local p2 = ns.Store.AdoptEgg("wolf", "Fang", 62002, "Thrall-Forever")
                p2.stage = "baby"
                p2.growthXP = 250
                local eggPet = ns.Store.AdoptEgg("moonkin", "StarEgg", 62003, "Thrall-Forever")
                eggPet.stage = "egg"
                ns.Store.UnlockMilestone("merrymaker", p1, 62004)
                ns.Store.SetEquippedCosmetic("winter_hat", p1)
                ns.Store.SetEquippedCosmetic("winter_hat", p2)

                ns.MenagerieUI.Show()
                local mf = env.frames["AzerotchiMenagerieFrame"]
                local idxPip, idxFang, idxEgg
                for i = 1, #mf._playpenActors do
                    local a = mf._playpenActors[i]
                    if a.petId == p1.id then idxPip = i
                    elseif a.petId == p2.id then idxFang = i
                    elseif a.petId == eggPet.id then idxEgg = i
                    end
                end
                T.assertNotNil(idxPip, "Pip present in playpen")
                T.assertNotNil(idxFang, "Fang present in playpen")
                T.assertNotNil(idxEgg, "StarEgg present in playpen")

                local aPip = mf._playpenActors[idxPip]
                local aFang = mf._playpenActors[idxFang]
                local aEgg = mf._playpenActors[idxEgg]

                -- 1. Egg safety: eggs cannot greet or play with toys
                T.assertFalse(ns.MenagerieUI.TriggerPlaypenGreeting(idxPip, idxEgg, "heart"), "egg cannot participate in playpen greeting")
                T.assertFalse(aEgg.bubbleTex.shown, "egg bubbleTex stays hidden")

                -- 2. Peer-to-peer greeting between hatched companions (including rendered facing & side-profile cosmetics)
                local xpBefore1, xpBefore2 = p1.growthXP, p2.growthXP
                aPip.x = 80
                aFang.x = 120
                T.assertTrue(ns.MenagerieUI.TriggerPlaypenGreeting(idxPip, idxFang, "heart"), "hatched pair starts greeting")
                T.assertEqual(aPip.behavior, "greet", "Pip enters greet behavior")
                T.assertEqual(aFang.behavior, "greet", "Fang enters greet behavior")
                T.assertEqual(aPip.dir, 1, "Pip turns right toward Fang")
                T.assertEqual(aFang.dir, -1, "Fang turns left toward Pip")
                T.assertTrue(aPip.tex.uv[1] < aPip.tex.uv[2], "Pip renders right-facing side sprite toward Fang")
                T.assertTrue(aFang.tex.uv[1] > aFang.tex.uv[2], "Fang renders left-facing flipped side sprite toward Pip")
                local _, _, _, sideHatV1 = ns.Assets.GetCosmeticTexCoords("winter_hat", true, false)
                T.assertEqual(aPip.cosTex.uv[3], sideHatV1, "right-facing greeting pet uses side-profile hat")
                T.assertEqual(aFang.cosTex.uv[3], sideHatV1, "left-facing greeting pet uses side-profile hat")
                T.assertTrue(aPip.bubbleTex.shown, "Pip shows floating icon bubble")
                T.assertTrue(aFang.bubbleTex.shown, "Fang shows floating icon bubble")

                -- Greeting expires cleanly after 2.4s with 0 Growth XP mutation
                for _ = 1, 11 do
                    ns.MenagerieUI.StepPlaypen(0.24)
                end
                T.assertEqual(aPip.behavior, "wander", "Pip returns to wander after greeting")
                T.assertEqual(aFang.behavior, "wander", "Fang returns to wander after greeting")
                T.assertFalse(aPip.bubbleTex.shown, "Pip bubble hides after greeting")
                T.assertFalse(aFang.bubbleTex.shown, "Fang bubble hides after greeting")
                T.assertEqual(p1.growthXP, xpBefore1, "playpen greeting awards 0 Growth XP")
                T.assertEqual(p2.growthXP, xpBefore2, "playpen greeting awards 0 Growth XP to partner")

                -- 3. Toy play requires an unlocked toy and refuses eggs
                T.assertFalse(ns.MenagerieUI.TriggerPlaypenToy(idxPip, "target_dummy"), "locked toy cannot start in playpen")
                ns.Store.UnlockMilestone("sparring_partner", p1, 62010) -- unlocks target_dummy
                T.assertFalse(ns.MenagerieUI.TriggerPlaypenToy(idxEgg, "target_dummy"), "egg cannot play with unlocked toy")
                T.assertTrue(ns.MenagerieUI.TriggerPlaypenToy(idxPip, "target_dummy"), "hatched pet starts unlocked target_dummy play")
                T.assertEqual(aPip.behavior, "toy", "Pip enters toy behavior")
                T.assertEqual(aPip.activeToyId, "target_dummy", "Pip tracks activeToyId")
                T.assertTrue(aPip.toyTex.shown, "Pip shows toyTex")

                -- Hover tooltip reflects active toy play
                local tipLines = {}
                local origAddLine = _G.GameTooltip.AddLine
                _G.GameTooltip.AddLine = function(_, text)
                    tipLines[#tipLines + 1] = text
                end
                aPip.btn.scripts.OnEnter(aPip.btn)
                _G.GameTooltip.AddLine = origAddLine
                local foundToyTip = false
                for _, line in ipairs(tipLines) do
                    if type(line) == "string" and line:find("Playing with Mini Target Dummy", 1, true) then
                        foundToyTip = true
                    end
                end
                T.assertTrue(foundToyTip, "playpen tooltip shows active toy name")

                -- Stepping advances toy play and expires cleanly after 4.2s with 0 Growth XP
                for _ = 1, 20 do
                    ns.MenagerieUI.StepPlaypen(0.24)
                end
                T.assertEqual(aPip.behavior, "wander", "Pip returns to wander after toy play")
                T.assertFalse(aPip.toyTex.shown, "toyTex hides after toy play ends")
                T.assertEqual(p1.growthXP, xpBefore1, "playpen toy play awards 0 Growth XP")

                -- 4. Proximity auto-greeting in StepPlaypen
                local origRandom = math.random
                math.random = function(a, b)
                    if a and b then return a end
                    return 0.01
                end
                local okProx, errProx = pcall(function()
                    aPip.behavior = "wander"
                    aPip.behaviorTimer = 10
                    aPip.socialCooldown = 0
                    aPip.x = 100
                    aPip.baseY = 14
                    aFang.behavior = "wander"
                    aFang.behaviorTimer = 10
                    aFang.socialCooldown = 0
                    aFang.x = 128
                    aFang.baseY = 14
                    ns.MenagerieUI.StepPlaypen(0.1)
                    T.assertEqual(aPip.behavior, "greet", "nearby wandering pair auto-starts greeting")
                    T.assertEqual(aFang.behavior, "greet", "partner joins auto-greeting")
                    T.assertTrue(aPip.bubbleTex.shown and aFang.bubbleTex.shown, "both show icon bubbles on proximity greet")
                end)
                math.random = origRandom
                if not okProx then error(errProx, 0) end

                -- 5. Refresh cancels orphaned greeting when partner leaves playpen
                T.assertTrue(ns.MenagerieUI.TriggerPlaypenGreeting(idxPip, idxFang, "star"), "start greeting before partner leaves")
                T.assertTrue(aFang.bubbleTex.shown, "Fang bubble shown while greeting Pip")
                ns.Store.SetActivePet(p1.id) -- Pip leaves playpen, Bramble enters
                ns.MenagerieUI.Refresh()
                local fangAfter = nil
                for i = 1, #mf._playpenActors do
                    if mf._playpenActors[i].petId == p2.id then
                        fangAfter = mf._playpenActors[i]
                        break
                    end
                end
                T.assertNotNil(fangAfter, "Fang remains in playpen after Pip leaves")
                T.assertTrue(fangAfter.behavior ~= "greet", "orphaned greeting cancelled on Refresh")
                T.assertEqual(fangAfter.greetPartnerId, nil, "orphaned greetPartnerId cleared on Refresh")
                T.assertFalse(fangAfter.bubbleTex.shown, "orphaned bubbleTex hidden on Refresh")

                -- Restore Pip to playpen for hide tests
                ns.Store.SetActivePet(activePet.id)
                ns.MenagerieUI.Refresh()
                for i = 1, #mf._playpenActors do
                    local a = mf._playpenActors[i]
                    if a.petId == p1.id then idxPip = i; aPip = a
                    elseif a.petId == p2.id then idxFang = i; aFang = a
                    end
                end

                -- 6. Direct frame Hide() (e.g. Escape via UISpecialFrames) cleans up via OnHide
                T.assertTrue(ns.MenagerieUI.TriggerPlaypenToy(idxPip, "target_dummy"), "start toy before direct frame Hide")
                T.assertTrue(aPip.toyTex.shown, "toyTex visible prior to direct frame Hide")
                T.assertNotNil(mf.scripts.OnHide, "MenagerieFrame registers OnHide cleanup handler")
                mf:Hide()
                if mf.scripts.OnHide then mf.scripts.OnHide(mf) end
                T.assertFalse(aPip.toyTex.shown, "direct frame OnHide hides active toyTex")
                T.assertEqual(aPip.activeToyId, nil, "direct frame OnHide clears activeToyId")

                -- 7. MenagerieUI.Hide() also cleans up active greeting & toy textures immediately
                ns.MenagerieUI.Show()
                T.assertTrue(ns.MenagerieUI.TriggerPlaypenGreeting(idxPip, idxFang, "heart"), "start greeting before MenagerieUI.Hide")
                T.assertTrue(aFang.bubbleTex.shown, "bubbleTex visible prior to MenagerieUI.Hide")
                ns.MenagerieUI.Hide()
                T.assertFalse(aPip.bubbleTex.shown, "MenagerieUI.Hide() hides Pip bubbleTex")
                T.assertFalse(aFang.bubbleTex.shown, "MenagerieUI.Hide() hides Fang bubbleTex")
                T.assertEqual(aFang.greetIcon, nil, "MenagerieUI.Hide() clears greetIcon")
            end,
        },
        {
            name = "audit regressions: SkyRenderer non-negative star alpha and MinimapButton OnHide drag cleanup",
            fn = function()
                local ns, env = loadAzerotchi({ now = 30000 })
                -- 1. SkyRenderer stars never pass negative alpha to SetAlpha across a full twinkle cycle at night
                local origDayNight = ns.Environment.GetDayNightState
                ns.Environment.GetDayNightState = function()
                    return {
                        phase = "night",
                        r = 0.55,
                        g = 0.62,
                        b = 0.85,
                        starAlpha = 0.9,
                        fireflyAlpha = 0,
                    }
                end
                local host = CreateFrame("Frame", nil, UIParent)
                host:SetSize(160, 120)
                local bgTex = host:CreateTexture(nil, "BACKGROUND")
                local minAlpha = 1.0
                local alphaSamples = 0
                local origCreateTex = host.CreateTexture
                host.CreateTexture = function(self, ...)
                    local tex = origCreateTex(self, ...)
                    local origSetAlpha = tex.SetAlpha
                    tex.SetAlpha = function(t, a)
                        if type(a) == "number" then
                            alphaSamples = alphaSamples + 1
                            if a < minAlpha then
                                minAlpha = a
                            end
                        end
                        if origSetAlpha then origSetAlpha(t, a) end
                    end
                    return tex
                end
                local sr = ns.SkyRenderer.Create(host, bgTex, 160, 120)
                sr:Apply("forest")
                for _ = 1, 100 do
                    sr:Step(0.1, "forest")
                end
                ns.Environment.GetDayNightState = origDayNight
                T.assertTrue(alphaSamples > 0, "SkyRenderer star alpha was actually sampled at night")
                T.assertTrue(minAlpha >= 0, "SkyRenderer star alpha never drops below 0 (min=" .. tostring(minAlpha) .. ")")

                -- 2. MinimapButton OnHide resets drag state and clears OnUpdate if hidden mid-drag
                local origMinimap = _G.Minimap
                if not _G.Minimap then
                    local mm = CreateFrame("Frame", "Minimap", UIParent)
                    mm.GetWidth = function() return 140 end
                    mm.GetHeight = function() return 140 end
                    _G.Minimap = mm
                end
                local okInit, errInit = pcall(ns.MinimapButton.Init)
                _G.Minimap = origMinimap
                if not okInit then error(errInit, 0) end
                local btn = env.frames.AzerotchiMinimapButton
                T.assertNotNil(btn, "MinimapButton exists")
                if btn.scripts.OnDragStart then btn.scripts.OnDragStart(btn) end
                T.assertNotNil(btn.scripts.OnUpdate, "OnDragStart attaches OnUpdate")
                if btn.scripts.OnHide then btn.scripts.OnHide(btn) end
                T.assertEqual(btn.scripts.OnUpdate, nil, "OnHide clears OnUpdate when hidden mid-drag")
            end,
        },
        {
            name = "playdate audio pass (#514): visitor species voices, scene cues, toys, and exit portal",
            fn = function()
                local ns, env = loadAzerotchi({ now = 40000 })
                local pet = ns.Store.AdoptEgg("gryphon", "Pip", 40000)
                pet.stage = "adult"
                ns.Store.SetActivePet(pet.id)
                ns.ShellUI.Init()
                ns.ShellUI.Show()

                local played = {}
                local clock = 100.0
                _G.GetTime = function() return clock end
                _G.PlaySoundFile = function(path)
                    played[#played + 1] = { path = path, at = clock }
                    return true
                end

                local shellFrame = env.frames.AzerotchiShellFrame
                local onUpdate = shellFrame and shellFrame.scripts and shellFrame.scripts.OnUpdate
                T.assertNotNil(onUpdate, "ShellUI attaches OnUpdate")

                local function stepSeconds(totalSec, dt)
                    dt = dt or 0.1
                    local steps = math.floor(totalSec / dt + 0.5)
                    for _ = 1, steps do
                        clock = clock + dt
                        onUpdate(shellFrame, dt)
                    end
                end

                local function findSound(substr, startIdx)
                    for i = (startIdx or 1), #played do
                        if string.find(played[i].path, substr, 1, true) then
                            return i, played[i]
                        end
                    end
                    return nil, nil
                end

                local function hasSound(substr)
                    return findSound(substr) ~= nil
                end

                local peer = {
                    ownerKey = "Friend-Realm",
                    ownerName = "Friend",
                    species = "moonkin",
                    stage = "adult",
                    petName = "Hoot",
                }

                -- 1. Chat playdate: welcoming playdate_arrive + host & visitor species voices + natural portal_in on exit
                played = {}
                ns.Sound.ResetThrottleForTest()
                ns.Playdate.StartLocalCameo(peer, "chat", 40000)
                T.assertTrue(hasSound("playdate_arrive.mp3"), "chat playdate plays playdate_arrive on arrival")
                stepSeconds(7.8, 0.1)
                T.assertTrue(hasSound("Species\\gryphon\\voice_hop.mp3"), "chat playdate plays host hop voice")
                T.assertTrue(hasSound("Species\\moonkin\\voice_hop.mp3"), "chat playdate plays visitor species hop voice")
                T.assertTrue(hasSound("Species\\gryphon\\voice_happy.mp3"), "chat playdate plays host happy voice on final beat")
                T.assertTrue(hasSound("Species\\moonkin\\voice_happy.mp3"), "chat playdate plays visitor happy voice on final beat")
                T.assertTrue(hasSound("portal_in.mp3"), "chat playdate plays portal_in on natural departure")

                -- 2. Campfire playdate: plays campfire.mp3
                played = {}
                ns.Sound.ResetThrottleForTest()
                T.assertTrue(ns.Playdate.StartLocalCameo(peer, "campfire", 40100), "campfire playdate starts")
                stepSeconds(1.2, 0.1)
                T.assertTrue(hasSound("campfire.mp3"), "campfire playdate plays campfire.mp3")
                ns.Playdate.CancelActiveCameo()

                -- 3. Dance playdate: plays dance.mp3 + visitor happy voice
                played = {}
                ns.Sound.ResetThrottleForTest()
                T.assertTrue(ns.Playdate.StartLocalCameo(peer, "dance", 40200), "dance playdate starts")
                stepSeconds(3.5, 0.1)
                T.assertTrue(hasSound("dance.mp3"), "dance playdate plays dance.mp3")
                T.assertTrue(hasSound("Species\\moonkin\\voice_happy.mp3"), "dance playdate plays visitor happy voice")
                ns.Playdate.CancelActiveCameo()

                -- 4. Snack playdate: plays both host and visitor eat voices
                played = {}
                ns.Sound.ResetThrottleForTest()
                T.assertTrue(ns.Playdate.StartLocalCameo(peer, "snack", 40300), "snack playdate starts")
                stepSeconds(2.5, 0.1)
                T.assertTrue(hasSound("Species\\gryphon\\voice_eat.mp3"), "snack playdate plays host eat voice")
                T.assertTrue(hasSound("Species\\moonkin\\voice_eat.mp3"), "snack playdate plays visitor eat voice")
                ns.Playdate.CancelActiveCameo()

                -- 5. RPS playdate: deterministic win, loss, tie, and Round 2 tie-breaker with exact species, order, and 0.25s stagger
                local rpsCases = {
                    { label = "win", wantOutcome = "win", wantTiedFirst = false, primary = "Species\\gryphon\\voice_happy.mp3", reply = "Species\\moonkin\\voice_sad.mp3" },
                    { label = "loss", wantOutcome = "loss", wantTiedFirst = false, primary = "Species\\moonkin\\voice_happy.mp3", reply = "Species\\gryphon\\voice_sad.mp3" },
                    { label = "tie (Round 2 tie-breaker)", wantOutcome = "tie", wantTiedFirst = true, primary = "Species\\gryphon\\voice_happy.mp3", reply = "Species\\moonkin\\voice_happy.mp3" },
                    { label = "win after Round 2 tie-breaker", wantOutcome = "win", wantTiedFirst = true, primary = "Species\\gryphon\\voice_happy.mp3", reply = "Species\\moonkin\\voice_sad.mp3" },
                }
                for caseIdx = 1, #rpsCases do
                    local rc = rpsCases[caseIdx]
                    local matchedSeed = nil
                    for s = 1, 500 do
                        local p = ns.Playdate.BuildCameoPlan("rps", s, false)
                        if p.rpsPlan and p.rpsPlan.outcome == rc.wantOutcome and p.rpsPlan.tiedFirst == rc.wantTiedFirst then
                            matchedSeed = s
                            break
                        end
                    end
                    T.assertNotNil(matchedSeed, "found deterministic RPS seed for " .. rc.label)

                    played = {}
                    ns.Sound.ResetThrottleForTest()
                    T.assertTrue(
                        ns.Playdate.StartVisit(peer, { scene = "rps", seed = matchedSeed, syncPeer = false, now = 40400 + caseIdx * 20 }),
                        "rps playdate (" .. rc.label .. ") starts"
                    )
                    stepSeconds(6.5, 0.05)

                    local r1Idx = findSound("Species\\gryphon\\voice_hop.mp3")
                    T.assertNotNil(r1Idx, "rps (" .. rc.label .. ") plays host Round 1 reveal hop")

                    local afterRevealIdx = r1Idx + 1
                    if rc.wantTiedFirst then
                        local r2Idx = findSound("Species\\moonkin\\voice_hop.mp3", afterRevealIdx)
                        T.assertNotNil(r2Idx, "rps (" .. rc.label .. ") plays visitor Round 2 reveal hop after Round 1")
                        afterRevealIdx = r2Idx + 1
                    else
                        T.assertEqual(findSound("Species\\moonkin\\voice_hop.mp3"), nil, "rps (" .. rc.label .. ") skips Round 2 hop when not tied")
                    end

                    local primIdx, primEvt = findSound(rc.primary, afterRevealIdx)
                    T.assertNotNil(primIdx, "rps (" .. rc.label .. ") plays primary outcome voice " .. rc.primary)

                    local repIdx, repEvt = findSound(rc.reply, primIdx + 1)
                    T.assertNotNil(repIdx, "rps (" .. rc.label .. ") plays reply voice " .. rc.reply .. " after primary")
                    local stagger = repEvt.at - primEvt.at
                    T.assertTrue(stagger >= 0.249 and stagger <= 0.36, "rps (" .. rc.label .. ") staggers reply by ~0.25s (got " .. tostring(stagger) .. "s)")

                    ns.Playdate.CancelActiveCameo()
                end

                -- 6. All 6 toy playdates play both host and visitor species voices + bespoke toy foley (#512)
                local toys = {
                    { id = "yarn_ball", foley = nil },
                    { id = "target_dummy", foley = "toy_dummy_hit.mp3" },
                    { id = "arcane_sparkler", foley = "toy_sparkler.mp3" },
                    { id = "steam_tonk", foley = "toy_tonk.mp3" },
                    { id = "paper_zeppelin", foley = "toy_zeppelin.mp3" },
                    { id = "murloc_plush", foley = "toy_plush.mp3" },
                }
                for i = 1, #toys do
                    local toyId = toys[i].id
                    local wantFoley = toys[i].foley
                    played = {}
                    ns.Sound.ResetThrottleForTest()
                    T.assertTrue(ns.Playdate.StartLocalCameo(peer, "toy", 40500 + i * 100, toyId), "toy playdate (" .. toyId .. ") starts")
                    stepSeconds(3.5, 0.1)
                    T.assertTrue(hasSound("Species\\gryphon\\voice_"), "toy playdate (" .. toyId .. ") plays host species voice")
                    T.assertTrue(hasSound("Species\\moonkin\\voice_"), "toy playdate (" .. toyId .. ") plays visitor species voice")
                    if wantFoley then
                        T.assertTrue(hasSound(wantFoley), "toy playdate (" .. toyId .. ") plays bespoke foley " .. wantFoley)
                    end
                    ns.Playdate.CancelActiveCameo()
                end

                -- 7. Solo toy sessions play bespoke foley for all 5 foley toys (#512)
                for i = 1, #toys do
                    local toyId = toys[i].id
                    local wantFoley = toys[i].foley
                    if wantFoley then
                        local toyMs = ns.Milestones and ns.Milestones.GetByToy and ns.Milestones.GetByToy(toyId) or nil
                        if toyMs then
                            ns.Store.UnlockMilestone(toyMs.id, pet, 41000)
                        end
                        played = {}
                        ns.Sound.ResetThrottleForTest()
                        T.assertTrue(ns.Toys.StartSoloPlay(toyId, 41000 + i * 100, 123), "solo toy (" .. toyId .. ") starts")
                        stepSeconds(2.5, 0.1)
                        T.assertTrue(hasSound(wantFoley), "solo toy (" .. toyId .. ") plays bespoke foley " .. wantFoley)
                        ns.Toys.CancelSoloPlay()
                    end
                end

                -- 8. UI, Travel & World Polish SFX (#513): discover, hearthstone, fishing_catch cooldowns, equip, adopt
                played = {}
                ns.Sound.ResetThrottleForTest()
                T.assertTrue(ns.Sound.PlayReaction("hearthstone", { now = 42000 }), "hearthstone reaction plays hearthstone.mp3")
                T.assertTrue(hasSound("hearthstone.mp3"), "hearthstone resolves to hearthstone.mp3")
                T.assertFalse(ns.Sound.PlayReaction("hearthstone", { now = 42005 }), "hearthstone respects 15s cooldown")
                T.assertTrue(ns.Sound.PlayReaction("hearthstone", { now = 42016 }), "hearthstone plays again after 15s")

                played = {}
                ns.Sound.ResetThrottleForTest()
                T.assertTrue(ns.Sound.PlayReaction("fishing", { now = 42100 }), "fishing reaction plays fishing_catch.mp3")
                T.assertTrue(hasSound("fishing_catch.mp3"), "fishing resolves to fishing_catch.mp3")
                T.assertFalse(ns.Sound.PlayReaction("fishing", { now = 42110 }), "fishing_catch respects 25s cooldown")
                T.assertTrue(ns.Sound.PlayReaction("fishing", { now = 42126 }), "fishing_catch plays again after 25s")

                played = {}
                ns.Sound.ResetThrottleForTest()
                ns.Events.Emit(ns.C.EVENT.ON_BACKDROP_DISCOVERED, pet, "snow", { name = "Dun Morogh" }, 42200)
                T.assertTrue(hasSound("discover.mp3"), "ON_BACKDROP_DISCOVERED plays discover.mp3")

                played = {}
                ns.Sound.ResetThrottleForTest()
                ns.AdoptionUI.Show()
                ns.AdoptionUI.SelectChoice("wyvern")
                local adoptFrame = _G.AzerotchiAdoptionFrame
                adoptFrame._nameInput:SetText("Cinder")
                adoptFrame._adoptBtn.scripts.OnClick(adoptFrame._adoptBtn)
                T.assertTrue(hasSound("adopt.mp3"), "adopting an egg plays adopt.mp3")

                played = {}
                ns.Sound.ResetThrottleForTest()
                ns.BackdropUI.Init()
                local backdropFrame = _G.AzerotchiBackdropFrame
                local bronzeRow = backdropFrame and backdropFrame._shellRows and backdropFrame._shellRows[1]
                T.assertNotNil(bronzeRow, "BackdropUI bronze shell row exists")
                bronzeRow.btn.scripts.OnClick(bronzeRow.btn)
                T.assertTrue(hasSound("equip.mp3"), "switching shell finish plays equip.mp3")

                -- 9. Sound.PlayVoice forwards paired=true even when mood is in CUE_COOLDOWNS
                played = {}
                ns.Sound.ResetThrottleForTest()
                T.assertTrue(ns.Sound.Play("portal_out", { now = 500 }), "initial portal_out plays")
                T.assertTrue(ns.Sound.PlayVoice("grumpy", { pet = pet, paired = true, now = 500.5 }), "paired grumpy voice bypasses global 1.5s throttle")
            end,
        },
        {
            name = "ShellUI smart tooltip positioning avoids screen edges and shell overlap",
            fn = function()
                local ns, env = loadAzerotchi({ now = 45000 })
                local pet = ns.Store.AdoptEgg("gryphon", "Sir Poopsalot", 45000)
                pet.stage = "baby"
                ns.Store.SetActivePet(pet.id)
                ns.ShellUI.Init()
                ns.ShellUI.Show()

                local shellFrame = env.frames.AzerotchiShellFrame
                local badgeFrame = env.frames.AzerotchiBadgeFrame
                T.assertNotNil(shellFrame, "shellFrame exists")
                T.assertNotNil(badgeFrame, "badgeFrame exists")

                local uiW, uiH = 1920, 1080
                _G.UIParent.GetWidth = function() return uiW end
                _G.UIParent.GetHeight = function() return uiH end
                _G.UIParent.GetEffectiveScale = function() return 1.0 end

                local tipOwner, tipAnchor, tipPoint = nil, nil, nil
                local tipW, tipH = 260, 150
                local origTooltip = _G.GameTooltip
                _G.GameTooltip = {
                    SetOwner = function(_, owner, anchor)
                        tipOwner = owner
                        tipAnchor = anchor
                    end,
                    IsOwned = function(_, owner) return tipOwner == owner end,
                    SetText = function() end,
                    AddLine = function() end,
                    Show = function() end,
                    Hide = function() end,
                    GetWidth = function() return tipW end,
                    GetHeight = function() return tipH end,
                    GetEffectiveScale = function() return 1.0 end,
                    ClearAllPoints = function() tipPoint = nil end,
                    SetPoint = function(_, point, relTo, relPoint, x, y)
                        tipPoint = { point = point, relTo = relTo, relPoint = relPoint, x = x, y = y }
                    end,
                }

                local function setRect(frame, left, bottom, size, scale)
                    scale = scale or 1.0
                    local w = size
                    local h = (frame == badgeFrame) and 34 or size
                    frame.GetLeft = function() return left end
                    frame.GetRight = function() return left + w end
                    frame.GetBottom = function() return bottom end
                    frame.GetTop = function() return bottom + h end
                    frame.GetEffectiveScale = function() return scale end
                end

                -- 1. Plenty of space above shell -> places cleanly above
                setRect(shellFrame, 800, 400, 256, 1.0)
                shellFrame.scripts.OnEnter(shellFrame)
                T.assertEqual(tipOwner, shellFrame, "owner is shellFrame")
                T.assertEqual(tipAnchor, "ANCHOR_NONE", "uses ANCHOR_NONE for custom placement")
                T.assertNotNil(tipPoint, "SetPoint was called")
                T.assertEqual(tipPoint.point, "BOTTOM", "tooltip BOTTOM anchored when room above")
                T.assertEqual(tipPoint.relTo, shellFrame, "anchored relative to shellFrame")
                T.assertEqual(tipPoint.relPoint, "TOP", "anchored to shellFrame TOP")
                T.assertEqual(tipPoint.x, 0, "centered horizontally when away from side edges")
                T.assertEqual(tipPoint.y, 4, "4px gap above shell")

                -- 2. Shell near top of screen (like buff bar area) -> flips below shell
                setRect(shellFrame, 1200, 740, 256, 1.0) -- top = 996, spaceAbove = 84 < 166
                shellFrame.scripts.OnEnter(shellFrame)
                T.assertEqual(tipPoint.point, "TOP", "flips to TOP->BOTTOM when near top edge")
                T.assertEqual(tipPoint.relPoint, "BOTTOM", "anchored below shellFrame")
                T.assertEqual(tipPoint.x, 0, "no horizontal shift needed away from right edge")
                T.assertEqual(tipPoint.y, 10, "tucks into shell bottom transparent margin (14 - 4)")

                -- 3. Shell near top-right corner -> flips below AND clamps left inside right edge
                setRect(shellFrame, 1700, 780, 256, 1.0) -- centerX = 1828, halfW = 130 -> 1958 > 1908
                shellFrame.scripts.OnEnter(shellFrame)
                T.assertEqual(tipPoint.point, "TOP", "flips below in top-right corner")
                T.assertEqual(tipPoint.relPoint, "BOTTOM", "anchored to shellFrame BOTTOM")
                T.assertTrue(tipPoint.x < 0, "shifts tooltip left to stay inside right screen edge")

                -- 4. Shell near top-left corner -> flips below AND clamps right inside left edge
                setRect(shellFrame, -20, 780, 256, 1.0) -- centerX = 108, halfW = 130 -> -22 < 12
                shellFrame.scripts.OnEnter(shellFrame)
                T.assertEqual(tipPoint.point, "TOP", "flips below in top-left corner")
                T.assertTrue(tipPoint.x > 0, "shifts tooltip right to stay inside left screen edge")

                -- 5. Scaled shell (1.5x) near top edge -> converts effective scale properly
                -- Local top = 660 -> UIParent top = 990 (spaceAbove = 90 < 166)
                setRect(shellFrame, 600, 404, 256, 1.5)
                shellFrame.scripts.OnEnter(shellFrame)
                T.assertEqual(tipPoint.point, "TOP", "scaled shell near top flips below")
                T.assertEqual(tipPoint.relPoint, "BOTTOM", "anchored below scaled shell")
                T.assertEqual(tipPoint.y, 17, "bottom margin scales with shellScale (14*1.5 - 4 = 17)")

                -- 6. Very short viewport where neither above nor below fits -> falls back to side
                uiH = 320
                setRect(shellFrame, 1200, 32, 256, 1.0) -- spaceAbove = 32, spaceBelow = 46 -> left has more room
                shellFrame.scripts.OnEnter(shellFrame)
                T.assertEqual(tipPoint.point, "RIGHT", "falls back to left side when more room on left")
                T.assertEqual(tipPoint.relPoint, "LEFT", "anchored to shellFrame LEFT")
                T.assertEqual(tipPoint.x, 32, "tucks into shell left transparent margin (36 - 4)")

                setRect(shellFrame, 80, 32, 256, 1.0) -- right has more room
                shellFrame.scripts.OnEnter(shellFrame)
                T.assertEqual(tipPoint.point, "LEFT", "falls back to right side when more room on right")
                T.assertEqual(tipPoint.relPoint, "RIGHT", "anchored to shellFrame RIGHT")
                T.assertEqual(tipPoint.x, -32, "tucks into shell right transparent margin (-36 + 4)")

                -- 6b. Cramped viewport where neither vertical nor side placement fits -> clamps inside UIParent
                uiW, uiH = 600, 320
                setRect(shellFrame, 172, 32, 256, 1.0) -- spaceLeft = 208, spaceRight = 208, neededW = 276
                shellFrame.scripts.OnEnter(shellFrame)
                T.assertEqual(tipPoint.point, "BOTTOMLEFT", "uses screen-bounded fallback when neither side fits")
                T.assertEqual(tipPoint.relTo, _G.UIParent, "anchored to UIParent when cramped")
                T.assertEqual(tipPoint.x, 12, "clamped inside left edge (EDGE_PAD)")
                T.assertTrue(tipPoint.y >= 12 and (tipPoint.y + tipH) <= (uiH - 12), "clamped vertically inside viewport")

                setRect(shellFrame, 140, 32, 256, 1.0) -- spaceLeft = 176 < spaceRight = 240 < 276 -> right edge clamp
                shellFrame.scripts.OnEnter(shellFrame)
                T.assertEqual(tipPoint.point, "BOTTOMLEFT", "uses screen-bounded fallback on right-leaning cramped viewport")
                T.assertEqual(tipPoint.relTo, _G.UIParent, "anchored to UIParent on right-leaning cramped viewport")
                T.assertEqual(tipPoint.x, uiW - tipW - 12, "clamped inside right edge without overflowing")

                -- 7. Minimized badge near top edge flips cleanly below without shell padding
                uiW, uiH = 1920, 1080
                setRect(badgeFrame, 800, 1020, 164, 1.0) -- top = 1054, spaceAbove = 26
                badgeFrame.scripts.OnEnter(badgeFrame)
                T.assertEqual(tipOwner, badgeFrame, "owner is badgeFrame")
                T.assertEqual(tipPoint.point, "TOP", "badge tooltip flips below near top edge")
                T.assertEqual(tipPoint.relTo, badgeFrame, "anchored to badgeFrame")
                T.assertEqual(tipPoint.relPoint, "BOTTOM", "anchored to badgeFrame BOTTOM")
                T.assertEqual(tipPoint.y, -4, "badge uses 0 transparent padding (-4 gap)")

                -- 8. Child care button anchors relative to shellFrame while keeping button as owner
                setRect(shellFrame, 1200, 740, 256, 1.0)
                local careBtn = shellFrame._careButtons and shellFrame._careButtons[1]
                if careBtn and careBtn.scripts and careBtn.scripts.OnEnter then
                    careBtn.scripts.OnEnter(careBtn)
                    T.assertEqual(tipOwner, careBtn, "care button stays tooltip owner for IsOwned")
                    T.assertEqual(tipPoint.relTo, shellFrame, "care button tooltip anchors clear of shellFrame")
                    T.assertEqual(tipPoint.point, "TOP", "care button tooltip flips below when shell is near top")
                end

                _G.GameTooltip = origTooltip
            end,
        },
    })

end
