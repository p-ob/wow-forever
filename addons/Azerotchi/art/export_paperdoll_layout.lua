---@diagnostic disable: undefined-global, need-check-nil, undefined-field, inject-field
-- Lua-driven paperdoll QA exporter (#469).
--
-- Loads the real Azerotchi addon Lua (via the unit-test harness), switches to Storybook art, and
-- dumps every wearable placement exactly as the live addon computes it — through ns.Paperdoll
-- for the full pose matrix and through ns.Animator snapshots for worn reaction gear — projected
-- onto the requested sprite size. art/render_paperdoll_qa.ps1 only blits what this file says, so
-- QA sheets can never disagree with in-game placement.
--
-- Usage (from the repository root):
--   lua5.1 addons/Azerotchi/art/export_paperdoll_layout.lua <out.json> [spriteSizePx=96] [species=gryphon] [artStyle=storybook] [rigLuaPath]
package.path = "scripts/lib/?.lua;" .. package.path

local outPath = arg and arg[1] or "paperdoll_layout.json"
local spriteSizePx = tonumber(arg and arg[2] or "") or 96
local speciesId = (arg and arg[3]) or "gryphon"
local artStyle = (arg and arg[4]) or "storybook"
local rigLuaPath = arg and arg[5] or nil

local Mock = require("wow_mock")
local Helper = dofile("addons/Azerotchi/tests/TestHelper.lua")
local ns = Helper.loadAzerotchi({ now = 1700000000 })
ns.Store.SetArtStyle(artStyle)

-- Load an explicit rigLuaPath (e.g. when bake_storybook_sheet.ps1 -OutputDir -Verify audits a freshly
-- baked rig outside src/Species/<id>/) or ensure src/Species/<speciesId>/StorybookRig.lua is loaded.
local candidateRigPath = (rigLuaPath and rigLuaPath ~= "") and rigLuaPath
    or ("addons/Azerotchi/src/Species/" .. speciesId .. "/StorybookRig.lua")
if rigLuaPath and rigLuaPath ~= "" then
    local fh = io.open(rigLuaPath, "r")
    assert(fh, "Requested StorybookRig.lua not found: " .. tostring(rigLuaPath))
    fh:close()
    Mock.LoadModule(rigLuaPath, "Azerotchi", ns)
    -- Ensure Paperdoll.GetRig activates even before the species is added to Assets.STORYBOOK_PETS
    if ns.Assets.STORYBOOK_RIGS[speciesId] and not ns.Assets.STORYBOOK_PETS[speciesId] then
        ns.Assets.STORYBOOK_PETS[speciesId] = {
            texture = "Interface\\AddOns\\Azerotchi\\Species\\" .. speciesId .. "\\sprite_storybook.tga",
            cols = 8,
            rows = 20,
            cellWidth = 128,
            cellHeight = 128,
            gutterPx = 2,
        }
    end
elseif not ns.Assets.STORYBOOK_RIGS[speciesId] then
    local fh = io.open(candidateRigPath, "r")
    if fh then
        fh:close()
        Mock.LoadModule(candidateRigPath, "Azerotchi", ns)
    end
end

local P = ns.Paperdoll
local ROWS = {
    "idle", "happy", "eat", "sleep", "scared", "grumpy", "walk", "emote", "work_side", "walk_side",
    "sit_side", "fly_side", "idle_back", "dance", "death", "spirit", "idle_look", "idle_stretch",
    "idle_fidget", "idle_groom",
}
local SIDE_ROWS = { walk_side = true, sit_side = true, work_side = true, fly_side = true }
local WORN_REACTIONS = { "swimming", "flight", "boat", "combat_tank", "combat_healer", "combat_caster", "combat_hunter", "combat_dualwield", "combat_twohand", "holiday_winter_veil" }

-- ---------------------------------------------------------------------------
-- Minimal deterministic JSON encoder (sorted keys, arrays for sequential tables)
-- ---------------------------------------------------------------------------
local encode
local function isArray(t)
    local n = 0
    for k in pairs(t) do
        if type(k) ~= "number" then
            return false
        end
        n = n + 1
    end
    return n == #t
end
local function encodeString(s)
    return '"' .. s:gsub('[%c"\\]', function(c)
        if c == '"' then return '\\"' end
        if c == "\\" then return "\\\\" end
        return string.format("\\u%04x", c:byte())
    end) .. '"'
end
encode = function(v)
    local tv = type(v)
    if tv == "nil" then
        return "null"
    elseif tv == "boolean" then
        return v and "true" or "false"
    elseif tv == "number" then
        if v ~= v or v == math.huge or v == -math.huge then
            return "null"
        end
        if v == math.floor(v) then
            return string.format("%d", v)
        end
        return string.format("%.4f", v)
    elseif tv == "string" then
        return encodeString(v)
    elseif tv == "table" then
        local parts = {}
        if isArray(v) then
            for i = 1, #v do
                parts[i] = encode(v[i])
            end
            return "[" .. table.concat(parts, ",") .. "]"
        end
        local keys = {}
        for k in pairs(v) do
            keys[#keys + 1] = tostring(k)
        end
        table.sort(keys)
        for i, k in ipairs(keys) do
            parts[i] = encodeString(k) .. ":" .. encode(v[k])
        end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    return "null"
end

local function region(tex, u1, u2, v1, v2, filter)
    if not tex then
        return nil
    end
    return { texture = tex, u1 = u1, u2 = u2, v1 = v1, v2 = v2, filter = filter }
end

local function placement(p)
    return {
        x = P.Project(p.x, spriteSizePx),
        y = P.Project(p.y, spriteSizePx),
        size = p.size and P.Project(p.size, spriteSizePx) or nil,
        refX = p.x,
        refY = p.y,
        refSize = p.size,
        socket = p.socket,
        mode = p.mode,
    }
end

-- Wearables under QA: every Storybook-registered cosmetic (plus a legacy fallback sample if any remain unmigrated).
local items = {}
for id in pairs(ns.Assets.STORYBOOK_COSMETICS) do
    items[#items + 1] = id
end
table.sort(items)
if not ns.Assets.STORYBOOK_COSMETICS.winter_hat then
    items[#items + 1] = "winter_hat"
end

-- 1) Full pose matrix: every stage x row x frame x wearable through ns.Paperdoll
--    Also exports `walk_side_left` (flipX = true on walk_side) so Wardrobe's 4th rotation angle ("left")
--    and left-walking RoamUI perches are verified identically to in-game rendering.
local poses = {}
local EXPORT_ROWS = {}
for i = 1, #ROWS do
    EXPORT_ROWS[#EXPORT_ROWS + 1] = { key = ROWS[i], animRow = ROWS[i], flipX = false }
    if ROWS[i] == "walk_side" then
        EXPORT_ROWS[#EXPORT_ROWS + 1] = { key = "walk_side_left", animRow = "walk_side", flipX = true }
    end
end
for _, stage in ipairs({ "baby", "adult" }) do
    for _, rSpec in ipairs(EXPORT_ROWS) do
        local row = rSpec.animRow
        local rowKey = rSpec.key
        local flipX = rSpec.flipX
        local isSide = SIDE_ROWS[row] == true
        local view = (row == "idle_back") and "back" or isSide
        for f = 1, 4 do
            local pTex, pu1, pu2, pv1, pv2, pFilter = ns.Assets.GetPetTexCoords(speciesId, stage, row, f, flipX)
            local entry = {
                stage = stage,
                row = rowKey,
                animRow = row,
                flipX = flipX,
                frame = f,
                pet = region(pTex, pu1, pu2, pv1, pv2, pFilter),
                sockets = {},
                items = {},
            }
            for _, sid in ipairs(P.SOCKETS) do
                local sx, sy = P.GetSocketPoint(speciesId, stage, row, f, sid)
                if sx then
                    entry.sockets[sid] = { x = P.Project(flipX and -sx or sx, spriteSizePx), y = P.Project(sy, spriteSizePx) }
                end
            end
            for _, id in ipairs(items) do
                local def = ns.Milestones.GetCosmeticDef(id)
                local cTex, cu1, cu2, cv1, cv2, cFilter = ns.Assets.GetCosmeticTexCoords(id, view, flipX)
                if def and cTex then
                    local placed = placement(P.PlaceCosmetic(def, speciesId, stage, row, f, flipX, isSide, {}))
                    placed.id = id
                    placed.region = region(cTex, cu1, cu2, cv1, cv2, cFilter)
                    entry.items[#entry.items + 1] = placed
                end
            end
            poses[#poses + 1] = entry
        end
    end
end

-- 2) Worn reaction gear exactly as the live Animator snapshots it (row, motion, worn overlay)
local reactions = {}
for _, stage in ipairs({ "baby", "adult" }) do
    for _, rid in ipairs(WORN_REACTIONS) do
        local def = ns.Assets.REACTIONS[rid]
        if def then
            for f = 1, 4 do
                local anim = ns.Animator.Create({ species = speciesId, stage = stage, baseState = "idle" })
                anim.useCosmeticOverride = true
                anim.equippedCosmetic = nil
                anim:TriggerReaction(rid, 999)
                local fps = (def.fps and def.fps > 0) and def.fps or 3
                anim.elapsed = (f - 1 + 0.5) / fps
                local snap = anim:GetRenderSnapshot()
                local worn = nil
                if snap.overlayTexture and snap.overlayMode == "worn" then
                    worn = {
                        x = P.Project(snap.overlayX, spriteSizePx),
                        y = P.Project(snap.overlayY, spriteSizePx),
                        size = snap.overlaySize and P.Project(snap.overlaySize, spriteSizePx) or nil,
                        id = snap.overlayId,
                        socket = P.GetSocket(def),
                        region = region(snap.overlayTexture, snap.ou1, snap.ou2, snap.ov1, snap.ov2, snap.overlayFilter),
                    }
                end
                reactions[#reactions + 1] = {
                    stage = stage,
                    reaction = rid,
                    row = def.anim,
                    frame = snap.frameIndex,
                    pet = region(snap.texture, snap.u1, snap.u2, snap.v1, snap.v2, snap.petFilter),
                    offsetX = snap.offsetX,
                    offsetY = snap.offsetY,
                    worn = worn,
                }
            end
        end
    end
end

local doc = {
    generator = "addons/Azerotchi/art/export_paperdoll_layout.lua",
    species = speciesId,
    artStyle = ns.Store.GetArtStyle(),
    spriteSizePx = spriteSizePx,
    referencePx = P.REFERENCE_PX,
    canonicalRim = P.CANONICAL_RIM,
    rigged = P.GetRig(speciesId) ~= nil,
    poses = poses,
    reactions = reactions,
}

local fh = assert(io.open(outPath, "w"))
fh:write(encode(doc))
fh:close()
io.write(string.format("Exported %d pose cells and %d worn reaction cells (%s, %s, %dpx) -> %s\n", #poses, #reactions, speciesId, doc.artStyle, spriteSizePx, outPath))
