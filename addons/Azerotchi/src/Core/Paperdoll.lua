---@type string, AzerotchiNS
local _, ns = ...

-- Unified wearable paperdoll layout engine (#469).
--
-- Every surface that draws a companion with worn gear (ShellUI 64px, RoamUI 64px, Playdate
-- visitor cameos 56px, WardrobeUI 96px, MenagerieUI Daycare 38px) resolves placement through
-- this one module, in 64px *reference* units (Y-up, relative to the sprite center), and then
-- projects linearly onto its own rendered sprite size. Placement can therefore never diverge
-- between surfaces.
--
-- Three placement modes, picked per item + species:
--   * "socket": Storybook species with a baked rig (Assets.STORYBOOK_RIGS) wearing Storybook
--     art stamped to the canonical contact rim. The item's rim lands exactly on the rig socket
--     (crown / eyes / neck / hull) for the current stage, pose, and frame. No per-item offsets.
--   * "rig": Storybook species with a rig wearing legacy-authored art (Classic Pixel fallback
--     cells with overlayX / overlayY). Offsets stay relative to the rig's crown socket.
--   * "legacy": Classic Pixel mode or unmigrated species. Exactly the pre-#469 math
--     (WORN_HEAD_ANCHORS + Species.headAnchor + per-frame head bob), so pixel output is unchanged.
-- Hull gear authored for pixel art (the rowboat) never follows the head ("static").

---@type AzerotchiPaperdollModule
---@diagnostic disable-next-line: missing-fields
local Paperdoll = {}
ns.Paperdoll = Paperdoll

local floor = math.floor

---Reference sprite size (px) that all authored offsets, sockets, and sizes are expressed in.
Paperdoll.REFERENCE_PX = 64

---@type AzerotchiSocketId[]
Paperdoll.SOCKETS = { "crown", "eyes", "neck", "hull" }

-- Canonical contact-rim line per socket, as a fraction of the item cell height from the TOP.
-- art/process_storybook_cosmetics.ps1 stamps every Storybook wearable cell so that its rim sits
-- on this line ($CANONICAL_RIM there MUST match; a unit test cross-checks both files):
--   crown: bottom contact rim / brim of hats, crowns, helms, halos
--   eyes:  vertical center of the lens / strap line of goggles, snorkels, loupes
--   neck:  vertical center of scarves and collars
--   hull:  top rim (gunwale) of hulls and ground-level worn props
---@type table<AzerotchiSocketId, number>
Paperdoll.CANONICAL_RIM = { crown = 0.78, eyes = 0.50, neck = 0.50, hull = 0.35 }

-- Legacy (Classic Pixel authored) socket seat baselines in 64px reference units (Y-up from sprite center).
-- Used both to seat pixel fallback art on a Storybook rig's crown socket ("rig" mode) and to convert
-- canonical-rim Storybook wearables/overlays onto unrigged pixel companions in Storybook mode ("legacy" mode).
Paperdoll.LEGACY_CROWN_BASELINE_Y = 12.5
Paperdoll.LEGACY_EYES_BASELINE_Y = 6.5
Paperdoll.LEGACY_SIDE_EYES_X = 4.0
Paperdoll.LEGACY_NECK_BASELINE_Y = -16.0
Paperdoll.LEGACY_HULL_BASELINE_Y = -23.0

---@type table<string, boolean>
local SIDE_ANIM_ROW = { walk_side = true, sit_side = true, work_side = true, fly_side = true }

---@type table<string, boolean>
local VALID_SOCKET = { crown = true, eyes = true, neck = true, hull = true }

---@param socket? string
---@return AzerotchiSocketId
function Paperdoll.NormalizeSocket(socket)
    if socket and VALID_SOCKET[socket] then
        ---@cast socket AzerotchiSocketId
        return socket
    end
    return "crown"
end

---Socket a wearable cosmetic or worn reaction overlay attaches to (defaults to "crown").
---@param def? { socket?: AzerotchiSocketId }
---@return AzerotchiSocketId
function Paperdoll.GetSocket(def)
    return Paperdoll.NormalizeSocket(def and def.socket or nil)
end

---Returns the baked Storybook rig for a species when Storybook art is active for it.
---@param speciesId? AzerotchiEggChoice
---@return AzerotchiStorybookRig?
function Paperdoll.GetRig(speciesId)
    if not speciesId or speciesId == "mystery" then
        return nil
    end
    local Assets = ns.Assets
    if not (Assets and Assets.IsStorybookEnabled and Assets.IsStorybookEnabled()) then
        return nil
    end
    ---@cast speciesId AzerotchiSpeciesId
    local pet = Assets.STORYBOOK_PETS and Assets.STORYBOOK_PETS[speciesId] or nil
    if not (pet and pet.texture) then
        return nil
    end
    local rig = Assets.STORYBOOK_RIGS and Assets.STORYBOOK_RIGS[speciesId] or nil
    if type(rig) ~= "table" or type(rig.sockets) ~= "table" then
        return nil
    end
    return rig
end

---Returns a rig socket in reference px (Y-up, relative to the sprite center) plus the stage's
---wearable scale, or nil when the species has no active Storybook rig.
---@param speciesId? AzerotchiEggChoice
---@param stage? AzerotchiStage
---@param animRow? AzerotchiAnimRow
---@param frameIndex? integer
---@param socket? AzerotchiSocketId
---@return number? x
---@return number? y
---@return number? scale
function Paperdoll.GetSocketPoint(speciesId, stage, animRow, frameIndex, socket)
    local rig = Paperdoll.GetRig(speciesId)
    if not rig then
        return nil, nil, nil
    end
    local stKey = (stage == "baby") and "baby" or "adult"
    local stageSockets = rig.sockets[stKey]
    if type(stageSockets) ~= "table" then
        return nil, nil, nil
    end
    local rowFrames = stageSockets[animRow or "idle"] or stageSockets.idle
    if type(rowFrames) ~= "table" then
        return nil, nil, nil
    end
    local frame = rowFrames[(((frameIndex or 1) - 1) % 4) + 1] or rowFrames[1]
    local p = frame and frame[Paperdoll.NormalizeSocket(socket)] or nil
    if type(p) ~= "table" then
        return nil, nil, nil
    end
    local scale = (rig.stageScale and rig.stageScale[stKey]) or ((stKey == "baby") and 0.85 or 1.0)
    local ref = Paperdoll.REFERENCE_PX
    return p[1] * ref, p[2] * ref, scale
end

---Core layout: resolves a worn item's placement in reference px (64px sprite, Y-up, centered).
---@param req AzerotchiPaperdollRequest
---@param out? AzerotchiPaperdollPlacement
---@return AzerotchiPaperdollPlacement
function Paperdoll.Compute(req, out)
    ---@type AzerotchiPaperdollPlacement
    ---@diagnostic disable-next-line: missing-fields
    out = out or {}
    local socket = Paperdoll.NormalizeSocket(req.socket)
    local baseX = req.baseX or 0
    local baseY = req.baseY or 0
    local baseSize = req.baseSize
    local x, y, size = baseX, baseY, baseSize
    local mode = "static"

    if req.anchored ~= false and req.stage ~= "egg" then
        local sx, sy, sScale = nil, nil, nil
        if req.canonical then
            sx, sy, sScale = Paperdoll.GetSocketPoint(req.species, req.stage, req.animRow, req.frameIndex, socket)
        end
        if sx and sy and sScale then
            -- Canonical Storybook art: land the stamped contact rim exactly on the rig socket.
            mode = "socket"
            size = (baseSize or req.defaultSize or 26) * sScale
            x = sx
            y = sy + (Paperdoll.CANONICAL_RIM[socket] - 0.5) * size
        elseif socket == "hull" then
            if req.canonical then
                -- Canonical Storybook hull art (e.g. rowboat floor stamped at CANONICAL_RIM.hull) on an
                -- unrigged pixel companion: land the stamped floor on the legacy paw/hull baseline (#468).
                local effSize = baseSize or req.defaultSize or 52
                y = floor(Paperdoll.LEGACY_HULL_BASELINE_Y + (Paperdoll.CANONICAL_RIM.hull - 0.5) * effSize + 0.5)
            end
        else
            local cx, cy, cScale = Paperdoll.GetSocketPoint(req.species, req.stage, req.animRow, req.frameIndex, "crown")
            if cx and cy and cScale then
                -- Legacy-authored art on a Storybook rig: keep crown-relative authored offsets.
                mode = "rig"
                x = cx + baseX
                y = cy + baseY - Paperdoll.LEGACY_CROWN_BASELINE_Y
                size = baseSize and (baseSize * cScale) or nil
            else
                -- Classic Pixel / unmigrated species: exact pre-#469 anchoring math for pixel art, or
                -- canonical-to-legacy attachment conversion when wearing canonical-rim Storybook art.
                mode = "legacy"
                local Assets = ns.Assets
                -- Neckwear never inherits tall-head species headwear offsets (e.g. Murloc dorsal fin, #414)
                local anchorSpecies = (socket == "neck") and nil or req.species
                local anchor = (Assets and Assets.GetWornHeadAnchor) and Assets.GetWornHeadAnchor(req.stage, req.animRow, anchorSpecies)
                    or { dx = 0, dy = 0, scale = 1.0 }
                local bobY, shiftX = 0, 0
                if Assets and Assets.GetSpriteFrameHeadBobY then
                    local dy, dx = Assets.GetSpriteFrameHeadBobY(req.animRow, req.frameIndex, req.species, req.stage)
                    bobY = dy or 0
                    shiftX = dx or 0
                end
                size = baseSize and floor(baseSize * anchor.scale + 0.5) or nil
                if req.canonical then
                    local effSize = size or floor((req.defaultSize or 26) * anchor.scale + 0.5)
                    local isSideRow = (req.animRow ~= nil and SIDE_ANIM_ROW[req.animRow] == true)
                    local seatX = baseX
                    local seatY
                    if socket == "eyes" then
                        seatX = isSideRow and Paperdoll.LEGACY_SIDE_EYES_X or 0
                        seatY = Paperdoll.LEGACY_EYES_BASELINE_Y
                    elseif socket == "neck" then
                        seatY = (baseY ~= 0) and baseY or Paperdoll.LEGACY_NECK_BASELINE_Y
                    else
                        seatX = isSideRow and 2 or 0
                        seatY = Paperdoll.LEGACY_CROWN_BASELINE_Y
                    end
                    x = floor(seatX + anchor.dx + shiftX + 0.5)
                    y = floor(seatY + anchor.dy + bobY + (Paperdoll.CANONICAL_RIM[socket] - 0.5) * effSize + 0.5)
                else
                    x = floor(baseX + anchor.dx + shiftX + 0.5)
                    y = floor(baseY + anchor.dy + bobY + 0.5)
                end
            end
        end
    end

    if req.flipX then
        x = -x
    end
    out.x = x
    out.y = y
    out.size = size
    out.socket = socket
    out.mode = mode
    return out
end

---Projects a reference-px value onto a rendered sprite size (linear, rounded to whole px).
---@param v number
---@param spriteSizePx? number
---@return number
function Paperdoll.Project(v, spriteSizePx)
    local ref = Paperdoll.REFERENCE_PX
    local k = (spriteSizePx or ref) / ref
    return floor((v or 0) * k + 0.5)
end

---Sizes and centers `region` on `anchor` at a placement projected to `spriteSizePx`.
---`originX` / `originY` add a screen-space offset (e.g. pet motion) after projection;
---`defaultSize` (reference px) is used when the placement carries no explicit size.
---@param region any
---@param anchor any
---@param spriteSizePx number
---@param placement AzerotchiPaperdollPlacement
---@param originX? number
---@param originY? number
---@param defaultSize? number
---@return number x
---@return number y
---@return number? size
function Paperdoll.Apply(region, anchor, spriteSizePx, placement, originX, originY, defaultSize)
    local x = (originX or 0) + Paperdoll.Project(placement.x, spriteSizePx)
    local y = (originY or 0) + Paperdoll.Project(placement.y, spriteSizePx)
    local refSize = placement.size or defaultSize
    local size = refSize and Paperdoll.Project(refSize, spriteSizePx) or nil
    if region then
        if size and region.SetSize then
            region:SetSize(size, size)
        end
        region:ClearAllPoints()
        region:SetPoint("CENTER", anchor, "CENTER", x, y)
    end
    return x, y, size
end

---Whether a Storybook atlas entry is stamped to the canonical contact rim.
---@param entry? { texture?: string, canonicalRim?: boolean }
---@return boolean
local function isCanonicalEntry(entry)
    return (entry ~= nil and entry.texture ~= nil and entry.canonicalRim == true) or false
end

---Resolves authored base placement, socket, and canonical-rim stamping for a wearable cosmetic.
---@param cosDef AzerotchiCosmeticDef
---@param isSide? boolean
---@return number baseX
---@return number baseY
---@return number? baseSize
---@return AzerotchiSocketId socket
---@return boolean canonical
function Paperdoll.ResolveCosmetic(cosDef, isSide)
    local Assets = ns.Assets
    local bx, by, bs
    if Assets and Assets.GetCosmeticPlacement then
        bx, by, bs = Assets.GetCosmeticPlacement(cosDef, isSide)
    else
        bx = isSide and (cosDef.sideOverlayX or 2) or (cosDef.overlayX or 0)
        by = isSide and (cosDef.sideOverlayY or cosDef.overlayY or 0) or (cosDef.overlayY or 0)
        bs = cosDef.overlaySize
    end
    local canonical = false
    if Assets and Assets.IsStorybookEnabled and Assets.IsStorybookEnabled() and cosDef.id then
        canonical = isCanonicalEntry(Assets.STORYBOOK_COSMETICS and Assets.STORYBOOK_COSMETICS[cosDef.id] or nil)
    end
    return bx, by, bs, Paperdoll.GetSocket(cosDef), canonical
end

---Resolves authored base placement, socket, and canonical-rim stamping for a worn reaction overlay
---(combat helms, swim snorkel, flight goggles, rowboat hull, holiday hats).
---@param def AzerotchiReactionDef
---@param overlayId? AzerotchiOverlayId|AzerotchiCosmeticId
---@return number baseX
---@return number baseY
---@return number? baseSize
---@return AzerotchiSocketId socket
---@return boolean canonical
function Paperdoll.ResolveWornOverlay(def, overlayId)
    local Assets = ns.Assets
    local canonical = false
    local size = def.overlaySize
    if overlayId and Assets and Assets.IsStorybookEnabled and Assets.IsStorybookEnabled() then
        ---@cast overlayId AzerotchiOverlayId
        local sb = Assets.STORYBOOK_OVERLAYS and Assets.STORYBOOK_OVERLAYS[overlayId] or nil
        canonical = isCanonicalEntry(sb)
        if sb and sb.overlaySize ~= nil then
            size = sb.overlaySize
        end
    end
    return def.overlayX or 0, def.overlayY or 0, size, Paperdoll.GetSocket(def), canonical
end

---@type AzerotchiPaperdollRequest
---@diagnostic disable-next-line: missing-fields
local scratchReq = {}

---@param species? AzerotchiEggChoice
---@param stage? AzerotchiStage
---@param animRow? AzerotchiAnimRow
---@param frameIndex? integer
---@param flipX? boolean
---@param baseX number
---@param baseY number
---@param baseSize? number
---@param socket AzerotchiSocketId
---@param canonical boolean
---@param anchored boolean
---@param out? AzerotchiPaperdollPlacement
---@return AzerotchiPaperdollPlacement
local function computeWith(species, stage, animRow, frameIndex, flipX, baseX, baseY, baseSize, socket, canonical, anchored, out)
    local req = scratchReq
    req.species = species
    req.stage = stage
    req.animRow = animRow
    req.frameIndex = frameIndex
    req.flipX = flipX == true
    req.baseX = baseX
    req.baseY = baseY
    req.baseSize = baseSize
    req.socket = socket
    req.canonical = canonical
    req.anchored = anchored
    req.defaultSize = nil
    return Paperdoll.Compute(req, out)
end

---Places a wearable cosmetic on a companion pose (reference px).
---@param cosDef AzerotchiCosmeticDef
---@param species? AzerotchiEggChoice
---@param stage? AzerotchiStage
---@param animRow? AzerotchiAnimRow
---@param frameIndex? integer
---@param flipX? boolean
---@param isSide? boolean
---@param out? AzerotchiPaperdollPlacement
---@return AzerotchiPaperdollPlacement
function Paperdoll.PlaceCosmetic(cosDef, species, stage, animRow, frameIndex, flipX, isSide, out)
    local bx, by, bs, socket, canonical = Paperdoll.ResolveCosmetic(cosDef, isSide)
    return computeWith(species, stage, animRow, frameIndex, flipX, bx, by, bs, socket, canonical, true, out)
end

---Places a worn reaction overlay on a companion pose (reference px). Legacy-authored hull gear
---(rowboat) stays static under the companion instead of following the head.
---@param def AzerotchiReactionDef
---@param overlayId? AzerotchiOverlayId|AzerotchiCosmeticId
---@param species? AzerotchiEggChoice
---@param stage? AzerotchiStage
---@param animRow? AzerotchiAnimRow
---@param frameIndex? integer
---@param flipX? boolean
---@param out? AzerotchiPaperdollPlacement
---@return AzerotchiPaperdollPlacement
function Paperdoll.PlaceWornOverlay(def, overlayId, species, stage, animRow, frameIndex, flipX, out)
    local bx, by, bs, socket, canonical = Paperdoll.ResolveWornOverlay(def, overlayId)
    return computeWith(species, stage, animRow, frameIndex, flipX, bx, by, bs, socket, canonical, true, out)
end
