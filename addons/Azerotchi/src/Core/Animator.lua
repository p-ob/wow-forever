---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiAnimatorModule
---@diagnostic disable-next-line: missing-fields
local Animator = {}
ns.Animator = Animator

local PI = math.pi
local IDLE_DWELL_MIN = 4.5
local IDLE_DWELL_MAX = 9.0

---@return number
local function nextIdleDwell()
    return IDLE_DWELL_MIN + math.random() * (IDLE_DWELL_MAX - IDLE_DWELL_MIN)
end

---@param self AzerotchiAnimatorInstance
---@return boolean
local function isIdleVariantEligible(self)
    if ns.Hooks and ns.Hooks.IsInCombat and ns.Hooks.IsInCombat() then
        return false
    end
    return self.activeReaction == nil
        and self.stage ~= "egg"
        and (self.baseState == "idle" or self.baseState == "happy")
end

---@param lastAnim? AzerotchiAnimRow
---@return { anim: AzerotchiAnimRow, fps: number }?
local function pickIdleVariant(lastAnim)
    local variants = ns.Assets and ns.Assets.IDLE_VARIANTS or nil
    if type(variants) ~= "table" or #variants == 0 then
        return nil
    end
    if #variants == 1 then
        return variants[1]
    end
    local idx = math.random(1, #variants)
    if variants[idx].anim == lastAnim then
        idx = (idx % #variants) + 1
    end
    return variants[idx]
end

---@param moodState AzerotchiMoodState
---@return AzerotchiReactionId
local function moodToBaseState(moodState)
    if moodState == "grumpy" then
        return "grumpy"
    elseif moodState == "sleepy" then
        return "sleep"
    elseif moodState == "happy" then
        return "happy"
    end
    return "idle"
end

---@param motion AzerotchiMotionType
---@param elapsed number
---@param frameIndex integer
---@return number offsetX
---@return number offsetY
---@return boolean danceFlip
---@return number overlayOffsetY
local function computeMotion(motion, elapsed, frameIndex)
    local offsetX = 0
    local offsetY = 0
    local danceFlip = false
    local overlayOffsetY = math.sin(elapsed * 3.5) * 2.5

    if motion == "hop" then
        offsetY = math.abs(math.sin(elapsed * PI * 2.5)) * 7
    elseif motion == "victory_jump" then
        offsetY = math.abs(math.sin(elapsed * PI * 3.2)) * 11
        overlayOffsetY = math.sin(elapsed * 6.0) * 4
    elseif motion == "shiver" then
        offsetX = ((frameIndex % 2 == 0) and -2.5 or 2.5)
    elseif motion == "chomp" then
        offsetY = (frameIndex % 2 == 1) and -1.5 or 0.5
        overlayOffsetY = 0
    elseif motion == "bob" then
        offsetY = math.sin(elapsed * PI * 2.0) * 3
    elseif motion == "breathe" then
        offsetY = math.sin(elapsed * PI * 0.8) * 1
        overlayOffsetY = (elapsed * 4) % 8
    elseif motion == "dance" then
        offsetX = math.sin(elapsed * PI * 2.0) * 4
        offsetY = math.abs(math.sin(elapsed * PI * 4.0)) * 5
        danceFlip = (math.floor(elapsed * 2) % 2) == 1
    elseif motion == "soar" then
        offsetX = math.sin(elapsed * 2.2) * 14.0
        offsetY = math.sin(elapsed * 4.4) * 5.0 + 6.0
        overlayOffsetY = math.sin(elapsed * 4.4) * 1.5
    elseif motion == "swim_float" then
        offsetX = math.sin(elapsed * 1.5) * 9.0
        offsetY = math.sin(elapsed * 2.4) * 5.0
        overlayOffsetY = math.sin(elapsed * 3.0) * 1.5
    elseif motion == "tiptoe" then
        offsetX = math.sin(elapsed * PI * 1.2) * 2.0
        offsetY = -2.0 + math.abs(math.sin(elapsed * PI * 1.2)) * 1.5
        overlayOffsetY = math.sin(elapsed * 2.5) * 1.5
    elseif motion == "swirl" then
        offsetX = math.cos(elapsed * PI * 2.5) * 3.5
        offsetY = math.sin(elapsed * PI * 2.5) * 3.5 + 2.0
        overlayOffsetY = math.sin(elapsed * 5.0) * 3.0
    elseif motion == "float" then
        offsetX = math.sin(elapsed * PI * 0.7) * 3.0
        offsetY = math.sin(elapsed * PI * 1.1) * 4.5 + 3.0
        overlayOffsetY = math.sin(elapsed * 2.2) * 3.0
    end

    return offsetX, offsetY, danceFlip, overlayOffsetY
end

---Creates a new stateful sprite animator instance.
---@param opts? { species?: AzerotchiEggChoice, stage?: AzerotchiStage, baseState?: AzerotchiReactionId, facing?: integer }
---@return AzerotchiAnimatorInstance
function Animator.Create(opts)
    opts = opts or {}

    ---@type AzerotchiAnimatorInstance
    ---@diagnostic disable-next-line: missing-fields
    local inst = {
        species = opts.species or "gryphon",
        stage = opts.stage or "baby",
        baseState = opts.baseState or "idle",
        activeReaction = nil,
        reactionRemaining = 0,
        reactionPriority = -1,
        facing = (opts.facing == -1) and -1 or 1,
        elapsed = 0,
        frameIndex = 1,
        offsetX = 0,
        offsetY = 0,
        overlayOffsetY = 0,
        danceFlip = false,
        idleVariant = nil,
        idleDwellRemaining = nextIdleDwell(),
        lastIdleVariant = nil,
    }

    ---@param pet AzerotchiPet
    function inst:SyncFromPet(pet)
        self.species = pet.species
        self.stage = pet.stage
        self.baseState = moodToBaseState(ns.Sim.GetMoodState(pet))
    end

    ---@param state AzerotchiReactionId
    function inst:SetBaseState(state)
        if ns.Assets.REACTIONS[state] then
            if self.baseState ~= state then
                self.baseState = state
                if state ~= "idle" and state ~= "happy" then
                    self.idleVariant = nil
                end
            end
        end
    end

    ---@param dir integer
    function inst:SetFacing(dir)
        self.facing = (dir == -1) and -1 or 1
    end

    ---@param reactionId AzerotchiReactionId
    ---@param durationOverride? number
    ---@param priorityOverride? integer
    ---@return boolean
    function inst:TriggerReaction(reactionId, durationOverride, priorityOverride)
        local def = ns.Assets.REACTIONS[reactionId]
        if not def then
            return false
        end
        local prio = (priorityOverride ~= nil) and priorityOverride or def.priority
        -- Respect priority so minor events don't interrupt major celebrations or death reactions.
        if self.activeReaction and prio < self.reactionPriority then
            return false
        end
        self.activeReaction = reactionId
        self.reactionPriority = prio
        if durationOverride ~= nil then
            self.reactionRemaining = durationOverride
        else
            self.reactionRemaining = def.duration or 0
        end
        self.elapsed = 0
        self.frameIndex = 1
        self.offsetX = 0
        self.offsetY = 0
        self.overlayOffsetY = 0
        self.danceFlip = false
        self.idleVariant = nil
        return true
    end

    function inst:ClearReaction()
        self.activeReaction = nil
        self.reactionRemaining = 0
        self.reactionPriority = -1
        self.elapsed = 0
        self.frameIndex = 1
        self.offsetX = 0
        self.offsetY = 0
        self.overlayOffsetY = 0
        self.danceFlip = false
        self.idleVariant = nil
    end

    ---@return AzerotchiReactionId
    function inst:GetCurrentReactionId()
        if self.activeReaction then
            return self.activeReaction
        end
        return self.baseState
    end

    ---@return AzerotchiAnimRow?
    function inst:GetActiveIdleAnim()
        if self.idleVariant and isIdleVariantEligible(self) then
            return self.idleVariant.anim
        end
        return nil
    end

    ---@type table<any, table>
    local texStateCache = {}
    ---@type AzerotchiRenderSnapshot
    ---@diagnostic disable-next-line: missing-fields
    local applySnap = {}

    ---Advances internal timers and idle-variant scheduling without allocating a snapshot table.
    ---@param dt number
    function inst:Advance(dt)
        if dt and dt > 0 then
            if self.activeReaction and self.reactionRemaining > 0 then
                self.idleVariant = nil
                self.reactionRemaining = self.reactionRemaining - dt
                if self.reactionRemaining <= 0 then
                    local excess = -self.reactionRemaining
                    self:ClearReaction()
                    self.elapsed = excess
                else
                    self.elapsed = self.elapsed + dt
                end
            else
                self.elapsed = self.elapsed + dt
                if not isIdleVariantEligible(self) then
                    self.idleVariant = nil
                elseif self.idleVariant then
                    self.idleVariant.elapsed = self.idleVariant.elapsed + dt
                    if self.idleVariant.elapsed >= self.idleVariant.duration then
                        -- Return cleanly to neutral idle frame 1 (matches variant's neutral frame 4)
                        self.idleVariant = nil
                        self.elapsed = 0
                        self.idleDwellRemaining = nextIdleDwell()
                    end
                else
                    self.idleDwellRemaining = (self.idleDwellRemaining or IDLE_DWELL_MIN) - dt
                    local idleDef = ns.Assets.REACTIONS.idle
                    local baseFps = (idleDef and idleDef.fps and idleDef.fps > 0) and idleDef.fps or 3
                    local atCycleBoundary = (math.floor(self.elapsed * baseFps) % 4) == 0
                    if self.idleDwellRemaining <= 0 and atCycleBoundary then
                        local chosen = pickIdleVariant(self.lastIdleVariant)
                        if chosen then
                            self.lastIdleVariant = chosen.anim
                            self.idleVariant = {
                                anim = chosen.anim,
                                fps = chosen.fps,
                                elapsed = 0,
                                duration = 4 / chosen.fps,
                            }
                        else
                            self.idleDwellRemaining = nextIdleDwell()
                        end
                    end
                end
            end
        end
    end

    ---@param dt number
    ---@return AzerotchiRenderSnapshot
    function inst:Step(dt)
        self:Advance(dt)
        return self:GetRenderSnapshot()
    end

    ---@param out AzerotchiRenderSnapshot
    ---@return AzerotchiRenderSnapshot
    local function fillRenderSnapshot(self, out)
        local reactionId = self:GetCurrentReactionId()
        local def = ns.Assets.REACTIONS[reactionId] or ns.Assets.REACTIONS.idle
        local fps = def.fps > 0 and def.fps or 3
        local motion = def.motion
        if reactionId == "dance" and self.stage ~= "egg" and ns.Species and ns.Species.Get then
            local spInfo = ns.Species.Get(self.species)
            if spInfo then
                if spInfo.danceFps and spInfo.danceFps > 0 then
                    fps = spInfo.danceFps
                end
                if spInfo.danceMotion then
                    motion = spInfo.danceMotion
                end
            end
        end
        local activeAnim = def.anim
        local frameIndex, ox, oy, dFlip, ovY
        local eligibleIdle = isIdleVariantEligible(self)
        if self.idleVariant and eligibleIdle then
            activeAnim = self.idleVariant.anim
            local vStep = math.floor(self.idleVariant.elapsed * self.idleVariant.fps)
            frameIndex = math.min(3, math.max(0, vStep)) + 1
            ox, oy, dFlip, ovY = 0, 0, false, math.sin(self.elapsed * 3.5) * 2.5
        elseif eligibleIdle and self.baseState == "happy" then
            -- Dwell on neutral idle pose (keeping happy's sparkle overlay) so entering/exiting
            -- idle variants from happy mood has zero pose or bobbing snap (#395).
            local idleDef = ns.Assets.REACTIONS.idle
            local idleFps = (idleDef and idleDef.fps and idleDef.fps > 0) and idleDef.fps or 3
            activeAnim = "idle"
            frameIndex = (math.floor(self.elapsed * idleFps) % 4) + 1
            ox, oy, dFlip, ovY = 0, 0, false, math.sin(self.elapsed * 3.5) * 2.5
        else
            local rawStep = math.floor(self.elapsed * fps)
            frameIndex = def.noLoop and (math.min(3, math.max(0, rawStep)) + 1) or ((rawStep % 4) + 1)
            ox, oy, dFlip, ovY = computeMotion(motion, self.elapsed, frameIndex)
        end

        self.frameIndex = frameIndex
        self.offsetX = ox
        self.offsetY = oy
        self.danceFlip = dFlip
        self.overlayOffsetY = ovY

        local flipX = (self.facing == -1)
        if dFlip then
            flipX = not flipX
        end
        -- Right-facing side-profile scenes & worn travel profiles always face right so props/goggles/bowls stay aligned without mutating saved roaming facing.
        if def.anim == "work_side" or def.anim == "sit_side" or def.anim == "fly_side" then
            flipX = false
        end

        local tex, u1, u2, v1, v2, petFilter
        if self.stage == "egg" then
            tex, u1, u2, v1, v2, petFilter = ns.Assets.GetEggTexCoords(self.species, frameIndex)
        else
            local sp = (self.species == "mystery") and "gryphon" or self.species
            ---@cast sp AzerotchiSpeciesId
            local st = (self.stage == "adult") and "adult" or "baby"
            tex, u1, u2, v1, v2, petFilter = ns.Assets.GetPetTexCoords(sp, st, activeAnim, frameIndex, flipX)
        end

        ---@type AzerotchiOverlayId|AzerotchiCosmeticId|nil
        local activeOverlayId = def.overlay
        if def.overlayAlt and frameIndex >= 3 then
            activeOverlayId = def.overlayAlt
        end

        local overlayMode = def.overlayMode or "corner"
        local overlayX = def.overlayX or 0
        local overlayY = def.overlayY or 0
        local overlaySize = def.overlaySize
        local ovTex, ou1, ou2, ov1, ov2, ovFilter = nil, 0, 1, 0, 1, "NEAREST"

        local isSideRow = (def.anim == "walk_side" or def.anim == "sit_side" or def.anim == "work_side" or def.anim == "fly_side")
        local isCombatReaction = (type(reactionId) == "string" and string.sub(reactionId, 1, 7) == "combat_")

        -- Pinned cross-slot combat cosmetic override (e.g. wearing Conqueror's Crown or Champion's Halo in combat, #319)
        local appliedCombatCosmetic = false
        if self.stage ~= "egg" and isCombatReaction then
            local combatChoice = ns.Store and ns.Store.GetEquippedCombatCosmetic and ns.Store.GetEquippedCombatCosmetic() or "auto"
            if combatChoice ~= "auto" and combatChoice ~= "none" then
                local cosDef = ns.Milestones and ns.Milestones.GetCosmeticDef and ns.Milestones.GetCosmeticDef(combatChoice) or nil
                if cosDef and not cosDef.combatReaction and ns.Assets and ns.Assets.GetCosmeticTexCoords then
                    local cTex, cu1, cu2, cv1, cv2, cFilter = ns.Assets.GetCosmeticTexCoords(cosDef.id, isSideRow, flipX)
                    if cTex then
                        activeOverlayId = cosDef.id
                        ovTex, ou1, ou2, ov1, ov2, ovFilter = cTex, cu1, cu2, cv1, cv2, (cFilter or "NEAREST")
                        overlayMode = "worn"
                        if ns.Assets.GetCosmeticPlacement then
                            overlayX, overlayY, overlaySize = ns.Assets.GetCosmeticPlacement(cosDef, isSideRow)
                        else
                            overlayX = isSideRow and (cosDef.sideOverlayX or 2) or (cosDef.overlayX or 0)
                            overlayY = isSideRow and (cosDef.sideOverlayY or cosDef.overlayY or 0) or (cosDef.overlayY or 0)
                            overlaySize = cosDef.overlaySize
                        end
                        appliedCombatCosmetic = true
                    end
                end
            end
        end

        if not appliedCombatCosmetic and activeOverlayId then
            ovTex, ou1, ou2, ov1, ov2, ovFilter = ns.Assets.GetOverlayTexCoords(activeOverlayId, overlayMode == "worn" and flipX or false)
        end

        -- Stage- and pose-aware headwear anchoring so worn helms, swim masks, and flight goggles
        -- sit snugly on both Baby and Adult silhouettes (#371).
        -- Excludes "boat" (hull sits under the companion, not on the head).
        if overlayMode == "worn" and self.stage ~= "egg" and reactionId ~= "boat"
            and ns.Assets and ns.Assets.GetWornHeadAnchor
        then
            local anchor = ns.Assets.GetWornHeadAnchor(self.stage, def.anim, self.species)
            local frameBobY, frameShiftX = 0, 0
            if ns.Assets.GetSpriteFrameHeadBobY then
                local dy, dx = ns.Assets.GetSpriteFrameHeadBobY(def.anim, frameIndex, self.species, self.stage)
                frameBobY = dy or 0
                frameShiftX = dx or 0
            end
            overlayX = math.floor(overlayX + anchor.dx + frameShiftX + 0.5)
            overlayY = math.floor(overlayY + anchor.dy + frameBobY + 0.5)
            if overlaySize then
                overlaySize = math.floor(overlaySize * anchor.scale + 0.5)
            end
        end

        if overlayMode == "worn" and flipX then
            overlayX = -overlayX
        end

        -- Dedicated worn casual cosmetic layer (#380): renders independently of reaction flares
        -- (heart, sparkle, scared, zzz, music, etc.) and scene props (campfire, food/water bowls,
        -- crafting/gathering benches), yielding only to eggs, combat, and dedicated headwear
        -- reactions (swimming snorkel mask, flight aviator goggles).
        ---@type AzerotchiCosmeticId?
        local cosmeticId = nil
        local cosTex, cu1, cu2, cv1, cv2, cosFilter = nil, 0, 1, 0, 1, "NEAREST"
        local cosmeticX, cosmeticY = 0, 0
        local cosmeticSize = nil
        local inCombat = (ns.Hooks and ns.Hooks.IsInCombat and ns.Hooks.IsInCombat()) or isCombatReaction
        if self.stage ~= "egg" and not inCombat and not def.hideCosmetic and reactionId ~= "swimming" and reactionId ~= "flight" then
            local equippedId
            if self.useCosmeticOverride then
                equippedId = self.equippedCosmetic
            else
                equippedId = ns.Store and ns.Store.GetEquippedCosmetic and ns.Store.GetEquippedCosmetic() or nil
            end
            local cosDef = equippedId and ns.Milestones and ns.Milestones.GetCosmeticDef and ns.Milestones.GetCosmeticDef(equippedId) or nil
            if cosDef and ns.Assets and ns.Assets.GetCosmeticTexCoords then
                local cosView = (def.anim == "idle_back") and "back" or isSideRow
                local cTex, uA, uB, vA, vB, cFilter = ns.Assets.GetCosmeticTexCoords(cosDef.id, cosView, flipX)
                if cTex then
                    cosmeticId = cosDef.id
                    cosTex, cu1, cu2, cv1, cv2, cosFilter = cTex, uA, uB, vA, vB, (cFilter or "NEAREST")
                    if ns.Assets.GetCosmeticPlacement then
                        cosmeticX, cosmeticY, cosmeticSize = ns.Assets.GetCosmeticPlacement(cosDef, isSideRow)
                    else
                        cosmeticX = isSideRow and (cosDef.sideOverlayX or 2) or (cosDef.overlayX or 0)
                        cosmeticY = isSideRow and (cosDef.sideOverlayY or cosDef.overlayY or 0) or (cosDef.overlayY or 0)
                        cosmeticSize = cosDef.overlaySize
                    end
                    if ns.Assets.GetWornHeadAnchor then
                        -- Neckwear (tavern_scarf) should not inherit tall-head species headwear offsets (e.g. Murloc dorsal fin, #414)
                        local anchorSpecies = (cosDef.id == "tavern_scarf") and nil or self.species
                        local anchor = ns.Assets.GetWornHeadAnchor(self.stage, activeAnim, anchorSpecies)
                        local frameBobY, frameShiftX = 0, 0
                        if ns.Assets.GetSpriteFrameHeadBobY then
                            local dy, dx = ns.Assets.GetSpriteFrameHeadBobY(activeAnim, frameIndex, self.species, self.stage)
                            frameBobY = dy or 0
                            frameShiftX = dx or 0
                        end
                        cosmeticX = math.floor(cosmeticX + anchor.dx + frameShiftX + 0.5)
                        cosmeticY = math.floor(cosmeticY + anchor.dy + frameBobY + 0.5)
                        if cosmeticSize then
                            cosmeticSize = math.floor(cosmeticSize * anchor.scale + 0.5)
                        end
                    end
                    if flipX then
                        cosmeticX = -cosmeticX
                    end
                end
            end
        end

        local ovAlpha = 1.0
        if self.activeReaction and self.reactionRemaining > 0 and self.reactionRemaining < 0.4 then
            ovAlpha = ns.Sim.Clamp(self.reactionRemaining / 0.4, 0, 1)
        end

        local isEgg = (self.stage == "egg")
        out.reactionId = reactionId
        out.frameIndex = frameIndex
        out.texture = tex
        out.petFilter = petFilter or "NEAREST"
        out.u1 = u1
        out.u2 = u2
        out.v1 = v1
        out.v2 = v2
        out.offsetX = ox + (def.petOffsetX or 0)
        out.offsetY = oy + (def.petOffsetY or 0)
        out.tint = (isEgg and def.eggTint) or def.tint
        out.petDesaturated = (isEgg and def.eggDesaturated == true) or false
        out.petAlpha = def.petAlpha or 1.0
        out.backdrop = def.backdrop
        out.overlayId = activeOverlayId
        out.overlayTexture = ovTex
        out.overlayFilter = ovFilter or "NEAREST"
        out.ou1 = ou1
        out.ou2 = ou2
        out.ov1 = ov1
        out.ov2 = ov2
        out.overlayMode = overlayMode
        out.overlayX = overlayX
        out.overlayY = overlayY
        out.overlaySize = overlaySize
        out.overlayOffsetY = ovY
        out.overlayAlpha = ovAlpha
        out.overlayTint = def.overlayTint
        out.cosmeticId = cosmeticId
        out.cosmeticTexture = cosTex
        out.cosmeticFilter = cosFilter or "NEAREST"
        out.cu1 = cu1
        out.cu2 = cu2
        out.cv1 = cv1
        out.cv2 = cv2
        out.cosmeticX = cosmeticX
        out.cosmeticY = cosmeticY
        out.cosmeticSize = cosmeticSize
        out.cosmeticAlpha = 1.0
        return out
    end

    ---@return AzerotchiRenderSnapshot
    function inst:GetRenderSnapshot()
        ---@type AzerotchiRenderSnapshot
        ---@diagnostic disable-next-line: missing-fields
        local snap = {}
        return fillRenderSnapshot(self, snap)
    end

    ---@param tex any
    ---@return table
    local function getTexState(tex)
        local st = texStateCache[tex]
        if not st then
            st = {}
            texStateCache[tex] = st
        end
        return st
    end

    ---Applies the current animation frame and offsets directly to WoW Texture regions,
    ---skipping redundant C++ SetTexture/SetTexCoord/SetVertexColor/SetPoint calls when unchanged.
    ---@param petTex any
    ---@param overlayTex? any
    ---@param anchorFrame? any
    ---@param baseX? number
    ---@param baseY? number
    ---@param overlayBaseX? number
    ---@param overlayBaseY? number
    ---@param defaultOverlaySize? number
    ---@param cosmeticTex? any
    ---@return AzerotchiRenderSnapshot
    function inst:ApplyToTextures(petTex, overlayTex, anchorFrame, baseX, baseY, overlayBaseX, overlayBaseY, defaultOverlaySize, cosmeticTex)
        local snap = fillRenderSnapshot(self, applySnap)
        local bx = baseX or 0
        local by = baseY or 0
        local petAlpha = snap.petAlpha or 1
        local tintR = snap.tint and snap.tint[1] or 1
        local tintG = snap.tint and snap.tint[2] or 1
        local tintB = snap.tint and snap.tint[3] or 1

        if petTex then
            local st = getTexState(petTex)
            local petFilter = snap.petFilter or "NEAREST"
            if st.tex ~= snap.texture or st.filter ~= petFilter then
                st.tex = snap.texture
                st.filter = petFilter
                petTex:SetTexture(snap.texture, "CLAMP", "CLAMP", petFilter)
            end
            if st.u1 ~= snap.u1 or st.u2 ~= snap.u2 or st.v1 ~= snap.v1 or st.v2 ~= snap.v2 then
                st.u1, st.u2, st.v1, st.v2 = snap.u1, snap.u2, snap.v1, snap.v2
                petTex:SetTexCoord(snap.u1, snap.u2, snap.v1, snap.v2)
            end
            if petTex.SetDesaturated then
                local desat = (snap.petDesaturated == true)
                if st.desat ~= desat then
                    st.desat = desat
                    petTex:SetDesaturated(desat)
                end
            end
            if petTex.SetVertexColor then
                if st.r ~= tintR or st.g ~= tintG or st.b ~= tintB or st.a ~= petAlpha then
                    st.r, st.g, st.b, st.a = tintR, tintG, tintB, petAlpha
                    petTex:SetVertexColor(tintR, tintG, tintB, petAlpha)
                end
            end
            if anchorFrame then
                local px = bx + snap.offsetX
                local py = by + snap.offsetY
                if st.anchor ~= anchorFrame or st.px ~= px or st.py ~= py then
                    st.anchor, st.px, st.py = anchorFrame, px, py
                    petTex:ClearAllPoints()
                    petTex:SetPoint("CENTER", anchorFrame, "CENTER", px, py)
                end
            end
        end

        if cosmeticTex then
            if snap.cosmeticTexture then
                local st = getTexState(cosmeticTex)
                local cosFilter = snap.cosmeticFilter or "NEAREST"
                if st.tex ~= snap.cosmeticTexture or st.filter ~= cosFilter then
                    st.tex = snap.cosmeticTexture
                    st.filter = cosFilter
                    cosmeticTex:SetTexture(snap.cosmeticTexture, "CLAMP", "CLAMP", cosFilter)
                end
                if st.u1 ~= snap.cu1 or st.u2 ~= snap.cu2 or st.v1 ~= snap.cv1 or st.v2 ~= snap.cv2 then
                    st.u1, st.u2, st.v1, st.v2 = snap.cu1, snap.cu2, snap.cv1, snap.cv2
                    cosmeticTex:SetTexCoord(snap.cu1, snap.cu2, snap.cv1, snap.cv2)
                end
                if cosmeticTex.SetSize then
                    local csz = snap.cosmeticSize or defaultOverlaySize or 26
                    if st.sz ~= csz then
                        st.sz = csz
                        cosmeticTex:SetSize(csz, csz)
                    end
                end
                if cosmeticTex.SetVertexColor then
                    if st.r ~= tintR or st.g ~= tintG or st.b ~= tintB or st.a ~= petAlpha then
                        st.r, st.g, st.b, st.a = tintR, tintG, tintB, petAlpha
                        cosmeticTex:SetVertexColor(tintR, tintG, tintB, petAlpha)
                    end
                end
                if anchorFrame then
                    local px = bx + snap.offsetX + snap.cosmeticX
                    local py = by + snap.offsetY + snap.cosmeticY
                    if st.anchor ~= anchorFrame or st.px ~= px or st.py ~= py then
                        st.anchor, st.px, st.py = anchorFrame, px, py
                        cosmeticTex:ClearAllPoints()
                        cosmeticTex:SetPoint("CENTER", anchorFrame, "CENTER", px, py)
                    end
                end
                if not cosmeticTex.IsShown or not cosmeticTex:IsShown() then
                    cosmeticTex:Show()
                end
            else
                if not cosmeticTex.IsShown or cosmeticTex:IsShown() then
                    cosmeticTex:Hide()
                end
            end
        end

        if overlayTex then
            if snap.overlayTexture then
                local st = getTexState(overlayTex)
                local ovFilter = snap.overlayFilter or "NEAREST"
                if st.tex ~= snap.overlayTexture or st.filter ~= ovFilter then
                    st.tex = snap.overlayTexture
                    st.filter = ovFilter
                    overlayTex:SetTexture(snap.overlayTexture, "CLAMP", "CLAMP", ovFilter)
                end
                if st.u1 ~= snap.ou1 or st.u2 ~= snap.ou2 or st.v1 ~= snap.ov1 or st.v2 ~= snap.ov2 then
                    st.u1, st.u2, st.v1, st.v2 = snap.ou1, snap.ou2, snap.ov1, snap.ov2
                    overlayTex:SetTexCoord(snap.ou1, snap.ou2, snap.ov1, snap.ov2)
                end
                if overlayTex.SetSize then
                    local sz = snap.overlaySize or defaultOverlaySize or 26
                    if st.sz ~= sz then
                        st.sz = sz
                        overlayTex:SetSize(sz, sz)
                    end
                end
                if overlayTex.SetVertexColor then
                    local orR = snap.overlayTint and snap.overlayTint[1] or 1
                    local orG = snap.overlayTint and snap.overlayTint[2] or 1
                    local orB = snap.overlayTint and snap.overlayTint[3] or 1
                    if st.r ~= orR or st.g ~= orG or st.b ~= orB then
                        st.r, st.g, st.b = orR, orG, orB
                        overlayTex:SetVertexColor(orR, orG, orB, 1)
                    end
                end
                if overlayTex.SetAlpha then
                    if st.alpha ~= snap.overlayAlpha then
                        st.alpha = snap.overlayAlpha
                        overlayTex:SetAlpha(snap.overlayAlpha)
                    end
                end
                if anchorFrame then
                    local ox, oy
                    if snap.overlayMode == "worn" then
                        ox = bx + snap.offsetX + snap.overlayX
                        oy = by + snap.offsetY + snap.overlayY
                    elseif snap.overlayMode == "scene" then
                        ox = snap.overlayX
                        oy = snap.overlayY + (snap.overlayOffsetY * 0.25)
                    else
                        ox = (overlayBaseX or 20) + snap.offsetX
                        oy = (overlayBaseY or 20) + snap.offsetY + snap.overlayOffsetY
                    end
                    if st.anchor ~= anchorFrame or st.px ~= ox or st.py ~= oy then
                        st.anchor, st.px, st.py = anchorFrame, ox, oy
                        overlayTex:ClearAllPoints()
                        overlayTex:SetPoint("CENTER", anchorFrame, "CENTER", ox, oy)
                    end
                end
                if not overlayTex.IsShown or not overlayTex:IsShown() then
                    overlayTex:Show()
                end
            else
                if not overlayTex.IsShown or overlayTex:IsShown() then
                    overlayTex:Hide()
                end
            end
        end
        return snap
    end

    return inst
end
