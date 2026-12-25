---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field, undefined-field
local Helper = dofile("addons/Azerotchi/tests/TestHelper.lua")
local loadAzerotchi = Helper.loadAzerotchi

local SPECIES = {
    "gryphon", "ram", "moonkin", "clockwork", "wolf", "wyvern", "raptor", "duskbat",
    "galestrider", "whelpling", "murloc", "gnoll", "corehound", "onyxian", "firelord", "pug",
}
local ROWS = {
    "idle", "happy", "eat", "sleep", "scared", "grumpy", "walk", "emote", "work_side", "walk_side",
    "sit_side", "fly_side", "idle_back", "dance", "death", "spirit", "idle_look", "idle_stretch",
    "idle_fidget", "idle_groom",
}
local SIDE_ROWS = { walk_side = true, sit_side = true, work_side = true, fly_side = true }

-- Verbatim pre-#469 Animator wearable math (Classic Pixel mode) used as the parity oracle.
local function legacyCosmetic(ns, cosDef, species, stage, animRow, frameIndex, flipX, isSide)
    local x, y, size = ns.Assets.GetCosmeticPlacement(cosDef, isSide)
    local anchorSpecies = (cosDef.id == "tavern_scarf") and nil or species
    local anchor = ns.Assets.GetWornHeadAnchor(stage, animRow, anchorSpecies)
    local dy, dx = ns.Assets.GetSpriteFrameHeadBobY(animRow, frameIndex, species, stage)
    x = math.floor(x + anchor.dx + (dx or 0) + 0.5)
    y = math.floor(y + anchor.dy + (dy or 0) + 0.5)
    if size then
        size = math.floor(size * anchor.scale + 0.5)
    end
    if flipX then
        x = -x
    end
    return x, y, size
end

local function legacyWorn(ns, reactionId, species, stage, frameIndex, flipX)
    local def = ns.Assets.REACTIONS[reactionId]
    local x, y, size = def.overlayX or 0, def.overlayY or 0, def.overlaySize
    if stage ~= "egg" and reactionId ~= "boat" then
        local anchor = ns.Assets.GetWornHeadAnchor(stage, def.anim, species)
        local dy, dx = ns.Assets.GetSpriteFrameHeadBobY(def.anim, frameIndex, species, stage)
        x = math.floor(x + anchor.dx + (dx or 0) + 0.5)
        y = math.floor(y + anchor.dy + (dy or 0) + 0.5)
        if size then
            size = math.floor(size * anchor.scale + 0.5)
        end
    end
    if flipX then
        x = -x
    end
    return x, y, size
end

local function casualCosmetics(ns)
    local out = {}
    for _, m in ipairs(ns.Milestones.CATALOG or {}) do
        local c = m.cosmetic
        if c and c.id and not c.combatReaction and not c.shellFinishId then
            out[#out + 1] = ns.Milestones.GetCosmeticDef(c.id)
        end
    end
    return out
end

return function(T)
    T.suite("Azerotchi Unified Paperdoll & Rig Sockets (#469)", {
        {
            name = "Classic Pixel mode wearable placement is byte-for-byte identical to the pre-refactor math",
            fn = function()
                local ns = loadAzerotchi({ now = 30000 })
                T.assertEqual(ns.Store.GetArtStyle(), "pixel", "pixel mode by default")
                local cosmetics = casualCosmetics(ns)
                T.assertTrue(#cosmetics >= 10, "scanned all casual wearable cosmetics")
                local out = {}
                local checked = 0
                for _, sp in ipairs(SPECIES) do
                    for _, st in ipairs({ "baby", "adult" }) do
                        for _, row in ipairs(ROWS) do
                            local isSide = SIDE_ROWS[row] == true
                            for f = 1, 4 do
                                for _, flip in ipairs({ false, true }) do
                                    for _, cosDef in ipairs(cosmetics) do
                                        local ex, ey, es = legacyCosmetic(ns, cosDef, sp, st, row, f, flip, isSide)
                                        local p = ns.Paperdoll.PlaceCosmetic(cosDef, sp, st, row, f, flip, isSide, out)
                                        if p.x ~= ex or p.y ~= ey or p.size ~= es then
                                            error(string.format("%s %s %s f%d flip=%s %s: expected (%s,%s,%s) got (%s,%s,%s)",
                                                sp, st, row, f, tostring(flip), cosDef.id, tostring(ex), tostring(ey), tostring(es),
                                                tostring(p.x), tostring(p.y), tostring(p.size)))
                                        end
                                        T.assertEqual(p.mode, "legacy", "pixel mode uses legacy anchoring")
                                        checked = checked + 1
                                    end
                                end
                            end
                        end
                    end
                end
                T.assertTrue(checked > 10000, "exhaustive pixel parity sweep")

                -- Worn reaction overlays (combat helms, snorkel, goggles, rowboat hull)
                for _, rid in ipairs({ "combat_tank", "combat_healer", "combat_caster", "combat_hunter", "combat_dualwield", "combat_twohand", "swimming", "flight", "boat", "holiday_winter_veil" }) do
                    local def = ns.Assets.REACTIONS[rid]
                    for _, sp in ipairs(SPECIES) do
                        for _, st in ipairs({ "baby", "adult", "egg" }) do
                            for f = 1, 4 do
                                for _, flip in ipairs({ false, true }) do
                                    local ex, ey, es = legacyWorn(ns, rid, sp, st, f, flip)
                                    local p = ns.Paperdoll.PlaceWornOverlay(def, def.overlay, sp, st, def.anim, f, flip, out)
                                    T.assertEqual(p.x, ex, rid .. " " .. sp .. " " .. st .. " x")
                                    T.assertEqual(p.y, ey, rid .. " " .. sp .. " " .. st .. " y")
                                    T.assertEqual(p.size, es, rid .. " " .. sp .. " " .. st .. " size")
                                end
                            end
                        end
                    end
                end
                T.assertEqual(ns.Paperdoll.GetSocket(ns.Assets.REACTIONS.boat), "hull", "rowboat tagged hull")
                T.assertEqual(ns.Paperdoll.GetSocket(ns.Assets.REACTIONS.swimming), "eyes", "snorkel tagged eyes")
                T.assertEqual(ns.Paperdoll.GetSocket(ns.Assets.REACTIONS.flight), "eyes", "goggles tagged eyes")
                T.assertEqual(ns.Paperdoll.GetSocket(ns.Assets.REACTIONS.combat_tank), "crown", "helms default to crown")
            end,
        },
        {
            name = "every Storybook species rig ships 4 normalized sockets in anatomical order with centered front/back axes",
            fn = function()
                local ns = loadAzerotchi({ now = 30100 })
                for _, migratedId in ipairs({ "gryphon", "ram", "clockwork", "wolf", "pug", "wyvern", "moonkin", "duskbat", "galestrider", "raptor", "murloc", "gnoll", "whelpling", "onyxian", "corehound", "firelord" }) do
                    T.assertNotNil(ns.Assets.STORYBOOK_PETS[migratedId], migratedId .. " pet sheet registered in STORYBOOK_PETS")
                    T.assertNotNil(ns.Assets.STORYBOOK_RIGS[migratedId], migratedId .. " rig registered by generated StorybookRig.lua")
                end
                T.assertNil(ns.Paperdoll.GetRig("gryphon"), "rig inactive in Classic Pixel mode")
                local uprightRows = { "idle", "happy", "walk", "work_side", "walk_side", "sit_side", "fly_side", "idle_back" }
                local rigCount = 0
                for spId, rig in pairs(ns.Assets.STORYBOOK_RIGS) do
                    rigCount = rigCount + 1
                    T.assertTrue(type(rig.stageScale) == "table" and rig.stageScale.baby >= 0.78 and rig.stageScale.baby <= 0.96,
                        spId .. " baby stageScale matches chibi head ratio")
                    T.assertEqual(rig.stageScale.adult, 1.0, spId .. " adult stageScale is 1.0")
                    for _, st in ipairs({ "baby", "adult" }) do
                        for _, row in ipairs(ROWS) do
                            local frames = rig.sockets[st][row]
                            T.assertEqual(#frames, 4, spId .. " " .. st .. "/" .. row .. " has 4 frames")
                            for f = 1, 4 do
                                for _, sid in ipairs(ns.Paperdoll.SOCKETS) do
                                    local p = frames[f][sid]
                                    T.assertTrue(type(p) == "table" and math.abs(p[1]) <= 0.5 and math.abs(p[2]) <= 0.5,
                                        spId .. " " .. st .. "/" .. row .. " f" .. f .. " " .. sid .. " normalized")
                                end
                            end
                        end
                        for _, uRow in ipairs(uprightRows) do
                            for f = 1, 4 do
                                local fr = rig.sockets[st][uRow][f]
                                T.assertTrue(fr.crown[2] > fr.eyes[2], spId .. " " .. st .. "/" .. uRow .. " f" .. f .. " crown above eyes")
                                T.assertTrue(fr.eyes[2] > fr.neck[2], spId .. " " .. st .. "/" .. uRow .. " f" .. f .. " eyes above neck")
                                T.assertTrue(fr.neck[2] > fr.hull[2], spId .. " " .. st .. "/" .. uRow .. " f" .. f .. " neck above hull")
                            end
                        end
                        for _, symRow in ipairs({ "idle", "idle_back" }) do
                            local sym = rig.sockets[st][symRow][1]
                            T.assertTrue(math.abs(sym.crown[1]) <= 0.005, spId .. " " .. st .. "/" .. symRow .. " crown centered on X=0")
                            T.assertTrue(math.abs(sym.eyes[1]) <= 0.005, spId .. " " .. st .. "/" .. symRow .. " eyes centered on X=0")
                            T.assertTrue(math.abs(sym.neck[1]) <= 0.005, spId .. " " .. st .. "/" .. symRow .. " neck centered on X=0")
                        end
                        local walk = rig.sockets[st].walk_side[1]
                        T.assertTrue(walk.crown[1] > 0 and walk.eyes[1] > 0, spId .. " " .. st .. " side-profile head sockets sit forward of body center")
                    end
                end
                T.assertEqual(rigCount, 16, "all 16 migrated Storybook species rigs validated")
            end,
        },
        {
            name = "canonical Storybook wearables land their contact rim exactly on the rig socket",
            fn = function()
                local ns = loadAzerotchi({ now = 30200 })
                ns.Store.SetArtStyle("storybook")
                local P = ns.Paperdoll
                local crown = ns.Milestones.GetCosmeticDef("dungeon_crown")
                local scarf = ns.Milestones.GetCosmeticDef("tavern_scarf")
                local out = {}
                for _, st in ipairs({ "baby", "adult" }) do
                    for _, row in ipairs(ROWS) do
                        local isSide = SIDE_ROWS[row] == true
                        for f = 1, 4 do
                            for _, item in ipairs({ { crown, "crown" }, { scarf, "neck" } }) do
                                local p = P.PlaceCosmetic(item[1], "gryphon", st, row, f, false, isSide, out)
                                local sx, sy, sScale = P.GetSocketPoint("gryphon", st, row, f, item[2])
                                T.assertEqual(p.mode, "socket", item[2] .. " uses the rig socket")
                                T.assertEqual(p.socket, item[2], "socket recorded")
                                T.assertEqual(p.x, sx, st .. "/" .. row .. " centered on socket x")
                                local rimY = p.y - (P.CANONICAL_RIM[item[2]] - 0.5) * p.size
                                T.assertTrue(math.abs(rimY - sy) < 1e-9, st .. "/" .. row .. " rim on socket y")
                                local expectedBaseSize = isSide
                                    and (ns.Assets.STORYBOOK_COSMETICS[item[1].id].sideOverlaySize or ns.Assets.STORYBOOK_COSMETICS[item[1].id].overlaySize)
                                    or ns.Assets.STORYBOOK_COSMETICS[item[1].id].overlaySize
                                T.assertTrue(math.abs(p.size - expectedBaseSize * sScale) < 1e-9, "stage-scaled size")
                                -- Sockets never leave the visible sprite (regression: scarf dropping off-screen in sleep)
                                T.assertTrue(math.abs(sx) <= 32 and math.abs(sy) <= 32, st .. "/" .. row .. " " .. item[2] .. " socket on the sprite")
                            end
                        end
                    end
                end

                -- Mirrored facing negates x symmetrically; scarf follows the sleep pose instead of the crown
                local right = P.PlaceCosmetic(crown, "gryphon", "adult", "walk_side", 2, false, true, {})
                local left = P.PlaceCosmetic(crown, "gryphon", "adult", "walk_side", 2, true, true, {})
                T.assertEqual(left.x, -right.x, "left-facing mirrors right-facing exactly")
                local idleScarf = P.PlaceCosmetic(scarf, "gryphon", "adult", "idle", 1, false, false, {})
                local sleepScarf = P.PlaceCosmetic(scarf, "gryphon", "adult", "sleep", 1, false, false, {})
                local _, neckIdle = P.GetSocketPoint("gryphon", "adult", "idle", 1, "neck")
                local _, crownIdle = P.GetSocketPoint("gryphon", "adult", "idle", 1, "crown")
                T.assertTrue(math.abs(idleScarf.y - neckIdle) < 1e-9, "scarf centered on neck socket")
                T.assertTrue(crownIdle - idleScarf.y > 15, "scarf sits well below the crown")
                T.assertTrue(sleepScarf.y < idleScarf.y, "scarf follows the lowered sleep pose")

                -- All 20 Storybook wearables (crown, eyes, neck) + all 10 worn reaction overlays (crown, eyes, hull)
                -- land their canonical contact rim directly on the matching rig socket across every migrated species
                for _, spId in ipairs({ "gryphon", "ram", "clockwork", "wolf", "pug", "wyvern", "moonkin", "duskbat", "galestrider", "raptor", "murloc", "gnoll", "whelpling", "onyxian", "corehound", "firelord" }) do
                    for cosId in pairs(ns.Assets.STORYBOOK_COSMETICS) do
                        local def = ns.Milestones.GetCosmeticDef(cosId)
                        local expectedSocket = P.GetSocket(def)
                        for _, st in ipairs({ "baby", "adult" }) do
                            for _, row in ipairs({ "idle", "walk_side", "fly_side", "idle_back", "sleep" }) do
                                local isSide = SIDE_ROWS[row] == true
                                local p = P.PlaceCosmetic(def, spId, st, row, 1, false, isSide, out)
                                local sx, sy = P.GetSocketPoint(spId, st, row, 1, expectedSocket)
                                T.assertEqual(p.mode, "socket", spId .. " " .. cosId .. " uses rig socket")
                                T.assertEqual(p.socket, expectedSocket, spId .. " " .. cosId .. " socket tag")
                                T.assertEqual(p.x, sx, spId .. " " .. cosId .. " x on socket")
                                local rimY = p.y - (P.CANONICAL_RIM[expectedSocket] - 0.5) * p.size
                                T.assertTrue(math.abs(rimY - sy) < 1e-9, spId .. " " .. cosId .. " rim on socket y")
                            end
                        end
                    end
                    for _, rid in ipairs({ "swimming", "flight", "boat", "combat_tank", "combat_healer", "combat_caster", "combat_hunter", "combat_dualwield", "combat_twohand", "holiday_winter_veil" }) do
                        local rDef = ns.Assets.REACTIONS[rid]
                        local expectedSocket = P.GetSocket(rDef)
                        for _, st in ipairs({ "baby", "adult" }) do
                            local p = P.PlaceWornOverlay(rDef, rDef.overlay, spId, st, rDef.anim, 1, false, out)
                            local sx, sy, sScale = P.GetSocketPoint(spId, st, rDef.anim, 1, expectedSocket)
                            T.assertEqual(p.mode, "socket", spId .. " " .. rid .. " worn overlay uses rig socket")
                            T.assertEqual(p.socket, expectedSocket, spId .. " " .. rid .. " worn overlay socket")
                            T.assertEqual(p.x, sx, spId .. " " .. rid .. " worn overlay x on socket")
                            local rimY = p.y - (P.CANONICAL_RIM[expectedSocket] - 0.5) * p.size
                            T.assertTrue(math.abs(rimY - sy) < 1e-9, spId .. " " .. rid .. " worn overlay rim on socket y")
                            T.assertTrue(math.abs(p.size - ns.Assets.STORYBOOK_OVERLAYS[rDef.overlay].overlaySize * sScale) < 1e-9, spId .. " " .. rid .. " Storybook worn overlay size")
                        end
                    end
                end

                -- Legacy pixel fallback art (simulated unmigrated cosmetic) on the Storybook rig stays crown-relative
                local hat = ns.Milestones.GetCosmeticDef("winter_hat")
                local savedHat = ns.Assets.STORYBOOK_COSMETICS.winter_hat
                ns.Assets.STORYBOOK_COSMETICS.winter_hat = nil
                local hp = P.PlaceCosmetic(hat, "gryphon", "adult", "idle", 1, false, false, {})
                ns.Assets.STORYBOOK_COSMETICS.winter_hat = savedHat
                T.assertEqual(hp.mode, "rig", "pixel fallback art seats on the rig crown")
                T.assertTrue(math.abs(hp.y - (crownIdle + hat.overlayY - P.LEGACY_CROWN_BASELINE_Y)) < 1e-9, "crown-relative legacy offset")

                -- Unmigrated species in Storybook mode convert canonical-rim wearables & worn overlays
                -- onto legacy crown / eyes / neck / hull baselines instead of using raw pixel offsets
                local savedMurlocRig = ns.Assets.STORYBOOK_RIGS.murloc
                local savedRaptorRig = ns.Assets.STORYBOOK_RIGS.raptor
                ns.Assets.STORYBOOK_RIGS.murloc = nil
                ns.Assets.STORYBOOK_RIGS.raptor = nil

                local mp = P.PlaceCosmetic(crown, "murloc", "adult", "idle", 1, false, false, {})
                T.assertEqual(mp.mode, "legacy", "unmigrated murloc uses legacy anchors")
                local murlocCrownY = P.LEGACY_CROWN_BASELINE_Y + 3 -- murloc dorsal-fin headAnchor.front.dy = +3
                local mpRimY = mp.y - (P.CANONICAL_RIM.crown - 0.5) * mp.size
                T.assertTrue(math.abs(mpRimY - murlocCrownY) <= 0.6, "unrigged murloc crown rim lands on legacy crown +3")

                -- Large-quad canonical hat (winter_hat size=48) still seats its 0.78 rim on the crown (not down over the eyes)
                local rapHat = P.PlaceCosmetic(hat, "raptor", "adult", "idle", 1, false, false, {})
                local rapHatRimY = rapHat.y - (P.CANONICAL_RIM.crown - 0.5) * rapHat.size
                T.assertTrue(math.abs(rapHatRimY - P.LEGACY_CROWN_BASELINE_Y) <= 0.6, "unrigged raptor winter_hat rim lands on legacy crown")

                -- Canonical eyewear (explorer_goggles + flight goggles) lands on legacy eyes baseline (not crown)
                local gogDef = ns.Milestones.GetCosmeticDef("explorer_goggles")
                local rapGog = P.PlaceCosmetic(gogDef, "raptor", "adult", "idle", 1, false, false, {})
                T.assertEqual(rapGog.y, math.floor(P.LEGACY_EYES_BASELINE_Y + 0.5), "unrigged raptor goggles sit at eye level")
                local rapFlight = P.PlaceWornOverlay(ns.Assets.REACTIONS.flight, "wind", "raptor", "adult", "fly_side", 1, false, {})
                T.assertEqual(rapFlight.x, P.LEGACY_SIDE_EYES_X, "unrigged raptor flight goggles shift forward on side profile")
                T.assertEqual(rapFlight.y, math.floor(P.LEGACY_EYES_BASELINE_Y + 0.5), "unrigged raptor flight goggles sit at eye level")

                -- Canonical hull (rowboat) lands its stamped 0.35 floor at the companion's paws (-23), not -8.7 across its chest
                local rapBoat = P.PlaceWornOverlay(ns.Assets.REACTIONS.boat, "lifering", "raptor", "adult", "idle", 1, false, {})
                local boatFloorY = rapBoat.y - (P.CANONICAL_RIM.hull - 0.5) * rapBoat.size
                T.assertTrue(math.abs(boatFloorY - P.LEGACY_HULL_BASELINE_Y) <= 0.6, "unrigged raptor boat floor lands at paws")

                ns.Assets.STORYBOOK_RIGS.murloc = savedMurlocRig
                ns.Assets.STORYBOOK_RIGS.raptor = savedRaptorRig
            end,
        },
        {
            name = "every surface projects the same layout linearly (Shell 64, Visitor 56, Wardrobe 96, Daycare 38)",
            fn = function()
                local ns, env = loadAzerotchi({ now = 30300 })
                ns.Store.SetArtStyle("storybook")
                local P = ns.Paperdoll
                T.assertEqual(P.Project(10, 64), 10, "identity at reference size")
                T.assertEqual(P.Project(10, 96), 15, "1.5x at 96px")
                T.assertEqual(P.Project(-10, 38), -6, "38/64 at Daycare size")

                local g = ns.Store.AdoptEgg("gryphon", "Aurelia", 30300)
                g.stage = "adult"
                ns.Store.UnlockMilestone("dungeon_delver", g, 30301)
                ns.Store.SetEquippedCosmetic("dungeon_crown", g)

                -- Shell / Roam host (64px) and Playdate visitor (56px) through Animator.ApplyToTextures
                local anim = ns.Animator.Create({ species = "gryphon", stage = "adult", baseState = "idle" })
                local function mockTex()
                    return {
                        SetTexture = function() end, SetTexCoord = function() end, SetVertexColor = function() end,
                        SetSize = function(self, w) self.size = w end,
                        ClearAllPoints = function() end,
                        SetPoint = function(self, _, _, _, x, y) self.x = x; self.y = y end,
                        Show = function() end, Hide = function() end, IsShown = function() return true end,
                    }
                end
                local hostCos, visCos = mockTex(), mockTex()
                local snap = anim:ApplyToTextures(mockTex(), nil, {}, 0, 0, 0, 0, 26, hostCos)
                local refX, refY, refSize = snap.cosmeticX, snap.cosmeticY, snap.cosmeticSize
                T.assertEqual(hostCos.x, P.Project(refX, 64) + snap.offsetX, "host cosmetic x at 64px")
                T.assertEqual(hostCos.y, P.Project(refY, 64) + snap.offsetY, "host cosmetic y at 64px")
                T.assertEqual(hostCos.size, P.Project(refSize, 64), "host cosmetic size at 64px")
                local vSnap = anim:ApplyToTextures(mockTex(), nil, {}, 0, 0, 0, 0, 22, visCos, 56)
                T.assertEqual(visCos.y, P.Project(vSnap.cosmeticY, 56) + vSnap.offsetY, "visitor cosmetic y scaled to 56px")
                T.assertEqual(visCos.size, P.Project(vSnap.cosmeticSize, 56), "visitor cosmetic size scaled to 56px")
                T.assertTrue(visCos.size < hostCos.size, "56px visitor crown is smaller than the 64px host's")

                -- Wardrobe (96px) front idle (Refresh resets the preview to frame 1) matches the 64px layout x 1.5
                ns.HubUI.Show("wardrobe")
                local wf = env.frames.AzerotchiWardrobeFrame
                ns.WardrobeUI.RotatePreview(0)
                local p = P.PlaceCosmetic(ns.Milestones.GetCosmeticDef("dungeon_crown"), "gryphon", "adult", "idle", 1, false, false, {})
                local wCos = wf._previewCosTex
                T.assertEqual(wCos.point[4], P.Project(p.x, 96), "wardrobe x = 64px layout x 1.5")
                T.assertEqual(wCos.point[5], P.Project(p.y, 96), "wardrobe y = 64px layout x 1.5")
                T.assertEqual(wCos.width, P.Project(p.size, 96), "wardrobe size = 64px layout x 1.5")

                -- Daycare (38px) playpen actor (non-active companions only, so park a crowned gryphon on an alt)
                local alt = ns.Store.AdoptEgg("gryphon", "Wingtip", 30302, "Alt-Forever")
                alt.stage = "adult"
                alt.equippedCosmetic = "dungeon_crown"
                ns.MenagerieUI.Init()
                ns.MenagerieUI.Show()
                local mf = env.frames.AzerotchiMenagerieFrame
                local actor = nil
                for i = 1, #mf._playpenActors do
                    if mf._playpenActors[i].petId == alt.id then
                        actor = mf._playpenActors[i]
                    end
                end
                T.assertNotNil(actor, "gryphon in Daycare playpen")
                -- Same state mapping as MenagerieUI's playpen actors (nap -> sleep, hop -> happy, otherwise walk_side)
                local state = "walk_side"
                if actor.behavior == "nap" then
                    state = "sleep"
                elseif actor.behavior == "hop" then
                    state = "happy"
                end
                local flip = (state == "walk_side") and (actor.dir < 0) or false
                local dp = P.PlaceCosmetic(ns.Milestones.GetCosmeticDef("dungeon_crown"), "gryphon", "adult", state, actor.animFrame, flip, state == "walk_side", {})
                T.assertEqual(actor.cosTex.point[4], P.Project(dp.x, 38), "daycare x = 64px layout x 38/64")
                T.assertEqual(actor.cosTex.point[5], P.Project(dp.y, 38), "daycare y = 64px layout x 38/64")
                T.assertEqual(actor.cosTex.width, P.Project(dp.size, 38), "daycare size = 64px layout x 38/64")
            end,
        },
        {
            name = "Paperdoll.CANONICAL_RIM matches the cosmetics packer's stamped rim lines",
            fn = function()
                local ns = loadAzerotchi({ now = 30400 })
                local fh = io.open("addons/Azerotchi/art/process_storybook_cosmetics.ps1", "r")
                T.assertNotNil(fh, "packer script readable")
                local src = fh:read("*a")
                fh:close()
                local body = src:match("%$CANONICAL_RIM%s*=%s*@{([^}]*)}")
                T.assertNotNil(body, "packer declares $CANONICAL_RIM")
                local seen = 0
                for key, val in body:gmatch("(%a+)%s*=%s*([%d%.]+)") do
                    T.assertEqual(tonumber(val), ns.Paperdoll.CANONICAL_RIM[key], "rim line for " .. key)
                    seen = seen + 1
                end
                T.assertEqual(seen, 4, "all 4 sockets declared by the packer")

                -- Packer manifest sockets agree with the cosmetic defs' socket tags
                for id, socket in src:gmatch('id%s*=%s*"([%w_]+)";[^\n]-socket%s*=%s*"(%a+)"') do
                    local def = ns.Milestones.GetCosmeticDef(id)
                    T.assertEqual(ns.Paperdoll.GetSocket(def), socket, id .. " packer socket matches cosmetic def")
                end
            end,
        },
        {
            name = "Classic Pixel mode preserves legacy Wardrobe preview and Playdate visitor surface output",
            fn = function()
                local ns, env = loadAzerotchi({ now = 30500 })
                T.assertEqual(ns.Store.GetArtStyle(), "pixel", "starts in Classic Pixel mode")

                local g = ns.Store.AdoptEgg("gryphon", "Aurelia", 30500)
                g.stage = "adult"
                ns.Store.UnlockMilestone("merrymaker", g, 30501)
                ns.Store.SetEquippedCosmetic("winter_hat", g)

                -- WardrobeUI 96px preview preserves legacy 1.45 size / 1.15 Y + 2 projection
                ns.HubUI.Show("wardrobe")
                local wf = env.frames.AzerotchiWardrobeFrame
                ns.WardrobeUI.RotatePreview(0)
                local wCos = wf._previewCosTex
                T.assertEqual(wCos.width, 46, "Classic Pixel Wardrobe winter_hat size remains 46px (32 * 1.45)")
                T.assertEqual(wCos.point[4], 0, "Classic Pixel Wardrobe front winter_hat x remains 0")
                T.assertEqual(wCos.point[5], 25, "Classic Pixel Wardrobe front winter_hat y remains 25px (2 + 20 * 1.15)")

                -- Right-facing side view keeps legacy sideShiftX (+6) on top of rounded 1.45 anchor
                ns.WardrobeUI.RotatePreview(1)
                T.assertEqual(wCos.point[4], 9, "Classic Pixel Wardrobe right-facing winter_hat x remains 9px (round(2*1.45)+6)")

                -- Playdate visitor in Classic Pixel mode keeps unscaled 32px size at y=20 (visSize = nil)
                local anim = ns.Animator.Create({ species = "gryphon", stage = "adult", baseState = "idle" })
                local visCos = {
                    SetTexture = function() end, SetTexCoord = function() end, SetVertexColor = function() end,
                    SetSize = function(self, w) self.size = w end,
                    ClearAllPoints = function() end,
                    SetPoint = function(self, _, _, _, x, y) self.x = x; self.y = y end,
                    Show = function() end, Hide = function() end, IsShown = function() return true end,
                }
                local dummyPet = {
                    SetTexture = function() end, SetTexCoord = function() end, SetVertexColor = function() end,
                    ClearAllPoints = function() end, SetPoint = function() end,
                }
                local visSize = ns.Assets.IsStorybookEnabled() and 56 or nil
                anim:ApplyToTextures(dummyPet, nil, {}, 0, 0, 0, 0, 22, visCos, visSize)
                T.assertEqual(visCos.size, 32, "Classic Pixel visitor winter_hat size remains 32px")
                T.assertEqual(visCos.y, 20, "Classic Pixel visitor winter_hat y remains 20px")
            end,
        },
    })
end
