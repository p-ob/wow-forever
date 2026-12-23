---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiMenagerieUIModule
---@diagnostic disable-next-line: missing-fields
local MenagerieUI = {}
ns.MenagerieUI = MenagerieUI

local PAGE_SIZE = 4
local MAX_PLAYPEN_ACTORS = 10
local PANEL_W = 480
local PANEL_H = 524
local ROW_W = 452
local PLAYPEN_W = 452
local PLAYPEN_H = 132

---@type any
local frame = nil
---@type any
local countFS = nil
---@type any
local playpenFrame = nil
---@type any
local playpenBgTex = nil
---@type any
local playpenCountFS = nil
---@type table[]
local playpenActors = {}
---@type number
local playpenTintAccum = 0
---@type AzerotchiSkyRendererInstance?
local playpenSkyRenderer = nil

---@type any
local activeCard = nil
---@type any
local activeIcon = nil
---@type any
local activeNameFS = nil
---@type any
local activeSubFS = nil
---@type any
local activeEmptyFS = nil
---@type any
local activeLogBtn = nil
---@type any
local activeRenameBtn = nil
---@type any
local activeDaycareBtn = nil
---@type any
local renameFrame = nil
---@type any
local renameInput = nil
---@type any
local renameErrorFS = nil
---@type string?
local renameTargetId = nil
---@type string?
local activePetId = nil

---@type table[]
local petRows = {}
---@type any
local emptyLabel = nil
---@type any
local pageBar = nil
---@type any
local prevBtn = nil
---@type any
local nextBtn = nil
---@type any
local pageLabel = nil
---@type any
local daycareAdoptBtn = nil
---@type integer
local currentPage = 1

---@param tex any
---@param pet AzerotchiPet
---@param state? string
---@param frameIdx? integer
---@param flipX? boolean
local function applyPetSprite(tex, pet, state, frameIdx, flipX)
    if pet.stage == "egg" then
        local eTex, u1, u2, v1, v2, eFilter = ns.Assets.GetEggTexCoords(pet.species, frameIdx or 1)
        tex:SetTexture(eTex, "CLAMP", "CLAMP", eFilter or "NEAREST")
        tex:SetTexCoord(u1, u2, v1, v2)
    else
        local sp = (pet.species == "mystery") and "gryphon" or pet.species
        ---@cast sp AzerotchiSpeciesId
        local st = (pet.stage == "adult") and "adult" or "baby"
        local pTex, u1, u2, v1, v2, pFilter = ns.Assets.GetPetTexCoords(sp, st, state or "idle", frameIdx or 1, false)
        tex:SetTexture(pTex, "CLAMP", "CLAMP", pFilter or "NEAREST")
        if flipX then
            tex:SetTexCoord(u2, u1, v1, v2)
        else
            tex:SetTexCoord(u1, u2, v1, v2)
        end
    end
end

---@param pet AzerotchiPet
---@return string
local function formatPetSubline(pet)
    local info = ns.Species.Get(pet.species)
    local spName = (pet.species == "mystery") and "Mystery Egg" or ((info and info.name) or tostring(pet.species))
    local stageLabel = pet.stage:sub(1, 1):upper() .. pet.stage:sub(2)
    return spName .. " • " .. stageLabel .. " • " .. ns.Sim.GetMoodState(pet)
end

---@param charKey? string
---@return string
local function shortCharName(charKey)
    if type(charKey) == "string" and charKey ~= "" then
        return charKey:match("^([^%-]+)") or charKey
    end
    return "Alt"
end

---@param petId string
local function activateOwnCompanion(petId)
    if ns.Store.SetActivePet(petId) then
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        if ns.ShellUI then
            ns.ShellUI.Show()
            ns.ShellUI.Refresh()
        end
        if ns.RoamUI then
            ns.RoamUI.Refresh()
        end
        MenagerieUI.Refresh()
    end
end

---Applies live outdoor lighting tint to the dedicated widescreen Daycare playpen meadow.
local function applyPlaypenBackdropTint()
    if not playpenBgTex then
        return
    end
    local bTex, u1, u2, v1, v2, bFilter = ns.Assets.GetDaycarePlaypenTexCoords()
    playpenBgTex:SetTexture(bTex, "CLAMP", "CLAMP", bFilter or "NEAREST")
    playpenBgTex:SetTexCoord(u1, u2, v1, v2)
    if playpenBgTex.SetVertexColor then
        if ns.Environment and ns.Environment.GetBackdropAtmosphere then
            local r, g, b = ns.Environment.GetBackdropAtmosphere("forest")
            playpenBgTex:SetVertexColor(r, g, b, 1)
        else
            playpenBgTex:SetVertexColor(1, 1, 1, 1)
        end
    end
end

---@param actor table
local function showPlaypenActorTooltip(actor)
    if not GameTooltip or not actor or not actor.pet then
        return
    end
    local pet = actor.pet
    local isMine = (pet.ownerChar == ns.Store.GetCharKey())
    local info = ns.Species.Get(pet.species)
    local spName = (pet.species == "mystery") and "Mystery Egg" or ((info and info.name) or tostring(pet.species))
    local stageLabel = pet.stage:sub(1, 1):upper() .. pet.stage:sub(2)

    GameTooltip:SetOwner(actor.btn, "ANCHOR_RIGHT")
    if isMine then
        GameTooltip:SetText(pet.name, 1.0, 0.88, 0.45)
    else
        GameTooltip:SetText(pet.name, 0.56, 0.78, 0.96)
    end
    GameTooltip:AddLine(spName .. " • " .. stageLabel .. " • " .. ns.Sim.GetMoodState(pet), 0.92, 0.90, 0.86, true)
    if isMine then
        GameTooltip:AddLine("In Daycare", 0.45, 0.90, 0.50, true)
    else
        GameTooltip:AddLine("Visiting from " .. shortCharName(pet.ownerChar), 0.60, 0.78, 0.95, true)
    end
    GameTooltip:Show()
end

---@param parent any
---@param index integer
---@return table
local function createPlaypenActor(parent, index)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(44, 44)
    btn:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 20 + (index - 1) * 40, 12)

    local tex = btn:CreateTexture(nil, "ARTWORK")
    tex:SetSize(38, 38)
    tex:SetPoint("BOTTOM", btn, "BOTTOM", 0, 2)

    local cosTex = btn:CreateTexture(nil, "OVERLAY")
    cosTex:SetSize(22, 22)
    cosTex:SetPoint("CENTER", tex, "CENTER", 0, 10)
    cosTex:Hide()

    local actor = {
        btn = btn,
        tex = tex,
        cosTex = cosTex,
        pet = nil,
        petId = nil,
        isMine = false,
        x = 24 + (index - 1) * 40,
        baseY = 10 + ((index % 3) * 11),
        hopY = 0,
        dir = (index % 2 == 0) and 1 or -1,
        behavior = (index % 3 == 0) and "nap" or ((index % 2 == 0) and "wander" or "hop"),
        behaviorTimer = 2.0 + (index * 0.7),
        animAccum = 0,
        animFrame = 1,
    }

    btn:SetScript("OnEnter", function()
        showPlaypenActorTooltip(actor)
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    btn:SetScript("OnClick", function()
        if actor.petId and actor.isMine then
            activateOwnCompanion(actor.petId)
        end
    end)

    btn:Hide()
    return actor
end

---@param actor table
local function updatePlaypenActorVisual(actor)
    if not actor.pet then
        return
    end
    local pet = actor.pet
    local isEgg = (pet.stage == "egg")
    local state = "idle"
    local flipX = false
    if not isEgg then
        if actor.behavior == "nap" then
            state = "sleep"
        elseif actor.behavior == "hop" then
            state = "happy"
        else
            state = "walk_side"
            flipX = (actor.dir < 0)
        end
    end
    applyPetSprite(actor.tex, pet, state, actor.animFrame, flipX)

    -- Render worn casual cosmetic hat if equipped and unlocked, using shared pose/stage anchors
    -- scaled to the 38px playpen sprite (38 / 64 vs 64px shell) so hats follow sleep/happy/walk_side frames.
    local eqId = (not isEgg) and pet.equippedCosmetic or nil
    if eqId and ns.Store.IsCosmeticUnlocked(eqId) and ns.Milestones and ns.Milestones.GetCosmeticDef then
        local cDef = ns.Milestones.GetCosmeticDef(eqId)
        local isSide = (state == "walk_side")
        local cTex, u1, u2, v1, v2, cFilter = ns.Assets.GetCosmeticTexCoords(eqId, isSide, flipX)
        if cDef and cTex then
            local playpenScale = 38 / 64
            local anchor = ns.Assets.GetWornHeadAnchor and ns.Assets.GetWornHeadAnchor(pet.stage, state, pet.species)
                or { dx = 0, dy = 0, scale = 1.0 }
            local frameBobY, frameShiftX = 0, 0
            if ns.Assets.GetSpriteFrameHeadBobY then
                local dy, dx = ns.Assets.GetSpriteFrameHeadBobY(state, actor.animFrame, pet.species, pet.stage)
                frameBobY = dy or 0
                frameShiftX = dx or 0
            end
            local baseX, baseY, baseSize
            if ns.Assets.GetCosmeticPlacement then
                baseX, baseY, baseSize = ns.Assets.GetCosmeticPlacement(cDef, isSide)
            else
                baseX = isSide and (cDef.sideOverlayX or 4) or (cDef.overlayX or 0)
                baseY = isSide and (cDef.sideOverlayY or cDef.overlayY or 16) or (cDef.overlayY or 16)
                baseSize = cDef.overlaySize
            end
            local rawX = baseX + anchor.dx + frameShiftX
            local rawY = baseY + anchor.dy + frameBobY
            local rawSize = (baseSize or 30) * anchor.scale
            local sz = math.max(12, math.floor(rawSize * playpenScale + 0.5))
            local ox = math.floor(rawX * playpenScale + 0.5)
            if flipX then ox = -ox end
            local oy = math.floor(rawY * playpenScale + 0.5)
            actor.cosTex:SetSize(sz, sz)
            actor.cosTex:ClearAllPoints()
            actor.cosTex:SetPoint("CENTER", actor.tex, "CENTER", ox, oy)
            actor.cosTex:SetTexture(cTex, "CLAMP", "CLAMP", cFilter or "NEAREST")
            actor.cosTex:SetTexCoord(u1, u2, v1, v2)
            actor.cosTex:Show()
        else
            actor.cosTex:Hide()
        end
    else
        actor.cosTex:Hide()
    end

    actor.btn:ClearAllPoints()
    actor.btn:SetPoint("BOTTOMLEFT", playpenFrame, "BOTTOMLEFT", math.floor(actor.x + 0.5), math.floor(actor.baseY + actor.hopY + 0.5))
end

---Advances the animated shared playpen (wandering, hopping, napping) by `dt` seconds.
---@param dt number
function MenagerieUI.StepPlaypen(dt)
    if not frame or not playpenFrame or type(dt) ~= "number" or dt <= 0 then
        return
    end
    if dt > 0.25 then
        dt = 0.25
    end
    playpenTintAccum = playpenTintAccum + dt
    if playpenTintAccum >= 30 then
        playpenTintAccum = 0
        applyPlaypenBackdropTint()
    end
    if playpenSkyRenderer then
        playpenSkyRenderer:Step(dt, "daycare")
    end

    local minX = 10
    local maxX = PLAYPEN_W - 54
    for i = 1, #playpenActors do
        local a = playpenActors[i]
        if a.pet then
            a.animAccum = a.animAccum + dt
            if a.animAccum >= 0.42 then
                a.animAccum = a.animAccum - 0.42
                a.animFrame = (a.animFrame % 4) + 1
            end

            a.behaviorTimer = a.behaviorTimer - dt
            if a.behaviorTimer <= 0 then
                if a.pet.stage == "egg" then
                    a.behavior = (a.behavior == "hop") and "idle" or "hop"
                    a.behaviorTimer = 2.4 + ((i * 0.45) % 2.0)
                else
                    if a.behavior == "wander" then
                        a.behavior = "hop"
                        a.behaviorTimer = 1.6
                    elseif a.behavior == "hop" then
                        a.behavior = "nap"
                        a.behaviorTimer = 3.2
                    else
                        a.behavior = "wander"
                        a.dir = (a.x > (PLAYPEN_W * 0.5)) and -1 or 1
                        a.behaviorTimer = 3.0 + ((i * 0.5) % 2.2)
                    end
                end
            end

            if a.behavior == "wander" and a.pet.stage ~= "egg" then
                a.x = a.x + (a.dir * 24 * dt)
                if a.x <= minX then
                    a.x = minX
                    a.dir = 1
                elseif a.x >= maxX then
                    a.x = maxX
                    a.dir = -1
                end
                a.hopY = math.abs(math.sin(a.animAccum * math.pi * 2.4)) * 3
            elseif a.behavior == "hop" then
                a.hopY = math.abs(math.sin(a.animAccum * math.pi * 2.4)) * 9
            else
                a.hopY = 0
            end

            updatePlaypenActorVisual(a)
        end
    end
end

---@param parent any
---@param y number
---@return table
local function createPetRow(parent, y)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(ROW_W, 40)
    row:SetPoint("TOP", parent, "TOP", 0, y)

    local bg, border = ns.ThemeUI.ApplyCardChrome(row, false)

    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(bg)
    hl:SetColorTexture(0.96, 0.80, 0.38, 0.14)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(28, 28)
    icon:SetPoint("LEFT", row, "LEFT", 7, 0)

    local nameFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nameFS:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -1)
    nameFS:SetJustifyH("LEFT")

    local subFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subFS:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 8, 1)
    subFS:SetJustifyH("LEFT")

    local statusFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    statusFS:SetPoint("RIGHT", row, "RIGHT", -158, 0)
    statusFS:SetJustifyH("RIGHT")

    ---@type table
    local entry = {
        frame = row,
        bg = bg,
        border = border,
        icon = icon,
        nameFS = nameFS,
        subFS = subFS,
        statusFS = statusFS,
        actionBtn = nil,
        logBtn = nil,
        releaseBtn = nil,
        petId = nil,
        petSnap = nil,
        isMine = false,
    }

    local releaseBtn = ns.ThemeUI.CreateButton(row, 22, 22, "×", "danger", function()
        if entry.petId and entry.isMine and ns.AdoptionUI and ns.AdoptionUI.PromptRelease then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            local livePet = ns.Store.GetPet(entry.petId)
            if livePet then
                ns.AdoptionUI.PromptRelease({ adoptAfter = false, pet = livePet })
            end
        end
    end)
    releaseBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    releaseBtn:SetScript("OnEnter", function(self)
        local snap = entry.petSnap
        if GameTooltip and snap then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Let " .. tostring(snap.name) .. " Go...", 1.0, 0.45, 0.40)
            GameTooltip:AddLine("Release this companion.", 0.88, 0.88, 0.88, true)
            GameTooltip:Show()
        end
    end)
    releaseBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    entry.releaseBtn = releaseBtn

    local logBtn = ns.ThemeUI.CreateButton(row, 38, 22, "Log", "default", function()
        if entry.petId and ns.JournalUI then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            ns.JournalUI.Show(entry.petId)
        end
    end)
    logBtn:SetPoint("RIGHT", releaseBtn, "LEFT", -4, 0)
    entry.logBtn = logBtn

    local actionBtn = ns.ThemeUI.CreateButton(row, 78, 22, "Bring Out", "primary", function()
        if entry.petId and entry.isMine then
            activateOwnCompanion(entry.petId)
        end
    end)
    actionBtn:SetPoint("RIGHT", logBtn, "LEFT", -4, 0)
    entry.actionBtn = actionBtn

    row:SetScript("OnClick", function()
        if entry.petId and entry.isMine then
            activateOwnCompanion(entry.petId)
        end
    end)

    row:Hide()
    return entry
end

function MenagerieUI.Init()
    if frame then
        return
    end
    frame = CreateFrame("Frame", "AzerotchiMenagerieFrame", UIParent)
    frame:SetSize(PANEL_W, PANEL_H)
    frame:SetPoint("CENTER", UIParent, "CENTER", -180, 10)
    if frame.SetFrameStrata then frame:SetFrameStrata("DIALOG") end
    if frame.SetToplevel then frame:SetToplevel(true) end
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if self.StartMoving then self:StartMoving() end
    end)
    frame:SetScript("OnDragStop", function(self)
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
    end)

    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "AzerotchiMenagerieFrame")
    end

    local headerBg = ns.ThemeUI.ApplyPanelChrome(frame, { headerHeight = 34, rivets = true })

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("LEFT", headerBg, "LEFT", 12, 0)
    title:SetText("Companion Daycare")

    countFS = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countFS:SetPoint("LEFT", title, "RIGHT", 10, 0)
    countFS:SetText("")

    ns.ThemeUI.CreateCloseButton(frame, headerBg, function()
        MenagerieUI.Hide()
    end)

    -- ===== SECTION 1: SHARED ACCOUNT-WIDE ANIMATED PLAYPEN =====
    playpenFrame = CreateFrame("Frame", nil, frame)
    playpenFrame:SetSize(PLAYPEN_W, PLAYPEN_H)
    playpenFrame:SetPoint("TOP", frame, "TOP", 0, -44)

    local penBorder = playpenFrame:CreateTexture(nil, "BACKGROUND")
    penBorder:SetAllPoints(playpenFrame)
    penBorder:SetColorTexture(0.62, 0.47, 0.22, 0.94)

    playpenBgTex = playpenFrame:CreateTexture(nil, "BORDER")
    playpenBgTex:SetPoint("TOPLEFT", playpenFrame, "TOPLEFT", 2, -2)
    playpenBgTex:SetPoint("BOTTOMRIGHT", playpenFrame, "BOTTOMRIGHT", -2, 2)
    applyPlaypenBackdropTint()

    if ns.SkyRenderer and ns.SkyRenderer.Create then
        playpenSkyRenderer = ns.SkyRenderer.Create(playpenFrame, playpenBgTex, PLAYPEN_W - 4, PLAYPEN_H - 4, {
            mode = "daycare",
            topInset = 20,
        })
        playpenSkyRenderer:Apply("daycare")
    end

    local penBanner = playpenFrame:CreateTexture(nil, "ARTWORK")
    penBanner:SetPoint("TOPLEFT", playpenFrame, "TOPLEFT", 2, -2)
    penBanner:SetPoint("TOPRIGHT", playpenFrame, "TOPRIGHT", -2, -2)
    penBanner:SetHeight(20)
    penBanner:SetColorTexture(0.06, 0.055, 0.05, 0.72)

    local penTitleFS = playpenFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    penTitleFS:SetPoint("LEFT", penBanner, "LEFT", 8, 0)
    penTitleFS:SetText("Shared Daycare Playpen")

    playpenCountFS = playpenFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    playpenCountFS:SetPoint("RIGHT", penBanner, "RIGHT", -8, 0)
    playpenCountFS:SetJustifyH("RIGHT")
    playpenCountFS:SetText("")

    playpenActors = {}
    for i = 1, MAX_PLAYPEN_ACTORS do
        playpenActors[i] = createPlaypenActor(playpenFrame, i)
    end
    frame._playpenFrame = playpenFrame
    frame._playpenActors = playpenActors
    frame._playpenSkyRenderer = playpenSkyRenderer

    frame:SetScript("OnUpdate", function(_, elapsed)
        if frame and frame:IsShown() then
            MenagerieUI.StepPlaypen(elapsed)
        end
    end)

    -- ===== SECTION 2: CURRENT CHARACTER'S ACTIVE COMPANION =====
    local activeHdr = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    activeHdr:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -184)
    activeHdr:SetText("Your Active Companion")

    activeCard = CreateFrame("Frame", nil, frame)
    activeCard:SetSize(ROW_W, 48)
    activeCard:SetPoint("TOP", frame, "TOP", 0, -200)
    local aBg, aBorder = ns.ThemeUI.ApplyCardChrome(activeCard, true)
    activeCard._bg = aBg
    activeCard._border = aBorder

    activeIcon = activeCard:CreateTexture(nil, "ARTWORK")
    activeIcon:SetSize(34, 34)
    activeIcon:SetPoint("LEFT", activeCard, "LEFT", 8, 0)

    activeNameFS = activeCard:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    activeNameFS:SetPoint("TOPLEFT", activeIcon, "TOPRIGHT", 10, -3)
    activeNameFS:SetJustifyH("LEFT")

    activeSubFS = activeCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    activeSubFS:SetPoint("BOTTOMLEFT", activeIcon, "BOTTOMRIGHT", 10, 3)
    activeSubFS:SetJustifyH("LEFT")

    activeEmptyFS = activeCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    activeEmptyFS:SetPoint("LEFT", activeCard, "LEFT", 12, 0)
    activeEmptyFS:SetPoint("RIGHT", activeCard, "RIGHT", -12, 0)
    activeEmptyFS:SetJustifyH("CENTER")
    activeEmptyFS:SetText("|cff9d8c78No active companion — bring one out below or adopt a new egg!|r")
    activeEmptyFS:Hide()

    activeDaycareBtn = ns.ThemeUI.CreateButton(activeCard, 108, 22, "Send to Daycare", "default", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        local ok, pet = ns.Store.SendToDaycare()
        if ok and pet then
            ns.Print(pet.name .. " is now relaxing in Companion Daycare.")
            MenagerieUI.Refresh()
        end
    end)
    activeDaycareBtn:SetPoint("RIGHT", activeCard, "RIGHT", -8, 0)

    local function openRenameDialog(petId)
        local pet = petId and ns.Store.GetPet(petId) or nil
        if not pet or not ns.Store.IsOwnedBy(pet) then
            return
        end
        if not renameFrame then
            local rf = CreateFrame("Frame", "AzerotchiRenameFrame", UIParent)
            rf:SetSize(310, 146)
            rf:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
            if rf.SetFrameStrata then rf:SetFrameStrata("DIALOG") end
            if rf.SetToplevel then rf:SetToplevel(true) end
            rf:SetMovable(true)
            rf:EnableMouse(true)
            rf:SetClampedToScreen(true)
            rf:RegisterForDrag("LeftButton")
            rf:SetScript("OnDragStart", function(self) if self.StartMoving then self:StartMoving() end end)
            rf:SetScript("OnDragStop", function(self) if self.StopMovingOrSizing then self:StopMovingOrSizing() end end)
            if type(UISpecialFrames) == "table" then
                table.insert(UISpecialFrames, "AzerotchiRenameFrame")
            end
            local rHdr = ns.ThemeUI.ApplyPanelChrome(rf, { headerHeight = 30, rivets = true })
            local rTitle = rf:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            rTitle:SetPoint("LEFT", rHdr, "LEFT", 12, 0)
            rTitle:SetText("Rename Companion")
            ns.ThemeUI.CreateCloseButton(rf, rHdr, function() rf:Hide() end)

            local inputBg = rf:CreateTexture(nil, "ARTWORK")
            inputBg:SetPoint("TOPLEFT", rf, "TOPLEFT", 16, -46)
            inputBg:SetPoint("TOPRIGHT", rf, "TOPRIGHT", -16, -46)
            inputBg:SetHeight(26)
            inputBg:SetColorTexture(0.06, 0.07, 0.10, 0.95)

            renameInput = CreateFrame("EditBox", nil, rf)
            renameInput:SetPoint("TOPLEFT", rf, "TOPLEFT", 22, -48)
            renameInput:SetPoint("TOPRIGHT", rf, "TOPRIGHT", -22, -48)
            renameInput:SetHeight(22)
            if renameInput.SetAutoFocus then renameInput:SetAutoFocus(false) end
            if renameInput.SetMaxLetters then renameInput:SetMaxLetters(ns.Store.MAX_NAME_LENGTH or 24) end
            if renameInput.SetFontObject then renameInput:SetFontObject("GameFontHighlight") end

            renameErrorFS = rf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            renameErrorFS:SetPoint("TOPLEFT", rf, "TOPLEFT", 16, -78)
            renameErrorFS:SetPoint("TOPRIGHT", rf, "TOPRIGHT", -16, -78)
            renameErrorFS:SetJustifyH("LEFT")
            renameErrorFS:SetText("")

            local function submitRename()
                if not renameTargetId then return end
                local raw = renameInput and renameInput:GetText() or ""
                local ok, resOrCode, errMsg = ns.Store.RenamePet(renameTargetId, raw)
                if ok then
                    if ns.Sound then ns.Sound.Play("button", { manual = true }) end
                    rf:Hide()
                    local updated = ns.Store.GetPet(renameTargetId)
                    if updated and ns.OnPetUpdated then
                        ns.OnPetUpdated(updated, nil)
                    end
                    MenagerieUI.Refresh()
                    if ns.HubUI and ns.HubUI.IsShown() then ns.HubUI.Refresh() end
                else
                    renameErrorFS:SetText("|cffff6b6b" .. tostring(errMsg or resOrCode or "Invalid name.") .. "|r")
                end
            end

            renameInput:SetScript("OnEnterPressed", submitRename)
            renameInput:SetScript("OnEscapePressed", function() rf:Hide() end)

            local saveBtn = ns.ThemeUI.CreateButton(rf, 108, 24, "Save Name", "primary", submitRename)
            saveBtn:SetPoint("BOTTOMRIGHT", rf, "BOTTOMRIGHT", -16, 14)

            local cancelBtn = ns.ThemeUI.CreateButton(rf, 84, 24, "Cancel", "default", function()
                if ns.Sound then ns.Sound.Play("button", { manual = true }) end
                rf:Hide()
            end)
            cancelBtn:SetPoint("RIGHT", saveBtn, "LEFT", -8, 0)

            rf._input = renameInput
            rf._saveBtn = saveBtn
            renameFrame = rf
        end
        renameTargetId = pet.id
        if renameErrorFS then renameErrorFS:SetText("") end
        if renameInput then
            renameInput:SetText(pet.name or "")
        end
        renameFrame:Show()
        if renameFrame.Raise then renameFrame:Raise() end
        if renameInput and renameInput.SetFocus then
            renameInput:SetFocus()
        end
    end

    activeLogBtn = ns.ThemeUI.CreateButton(activeCard, 40, 22, "Log", "default", function()
        if activePetId and ns.JournalUI then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            ns.JournalUI.Show(activePetId)
        end
    end)
    activeLogBtn:SetPoint("RIGHT", activeDaycareBtn, "LEFT", -6, 0)

    activeRenameBtn = ns.ThemeUI.CreateButton(activeCard, 56, 22, "Rename", "default", function()
        if activePetId then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            openRenameDialog(activePetId)
        end
    end)
    activeRenameBtn:SetPoint("RIGHT", activeLogBtn, "LEFT", -6, 0)

    -- Bound active name & subline labels before the Rename/Log/Daycare action buttons so long names truncate cleanly.
    activeNameFS:SetPoint("RIGHT", activeRenameBtn, "LEFT", -8, 0)
    if activeNameFS.SetWordWrap then activeNameFS:SetWordWrap(false) end
    activeSubFS:SetPoint("RIGHT", activeRenameBtn, "LEFT", -8, 0)
    if activeSubFS.SetWordWrap then activeSubFS:SetWordWrap(false) end

    frame._activeCard = activeCard
    frame._activeRenameBtn = activeRenameBtn
    frame._activeDaycareBtn = activeDaycareBtn

    -- ===== SECTION 3: DAYCARE ROSTER & ALT VISITORS =====
    local daycareHdr = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    daycareHdr:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -258)
    daycareHdr:SetText("Daycare Roster & Visitors")

    emptyLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyLabel:SetPoint("TOP", frame, "TOP", 0, -324)
    emptyLabel:SetText("|cff9d8c78All quiet in Daycare! Adopt another egg below to grow your roster.|r")

    petRows = {}
    for i = 1, PAGE_SIZE do
        petRows[i] = createPetRow(frame, -276 - ((i - 1) * 44))
    end
    frame._petRows = petRows

    -- Pagination controls (shown automatically when more than PAGE_SIZE roster entries exist)
    pageBar = CreateFrame("Frame", nil, frame)
    pageBar:SetSize(ROW_W, 22)
    pageBar:SetPoint("BOTTOM", frame, "BOTTOM", 0, 48)

    prevBtn = ns.ThemeUI.CreateButton(pageBar, 64, 20, "< Prev", "default", function()
        MenagerieUI.SetPage(currentPage - 1)
    end)
    prevBtn:SetPoint("LEFT", pageBar, "LEFT", 0, 0)

    nextBtn = ns.ThemeUI.CreateButton(pageBar, 64, 20, "Next >", "default", function()
        MenagerieUI.SetPage(currentPage + 1)
    end)
    nextBtn:SetPoint("RIGHT", pageBar, "RIGHT", 0, 0)

    pageLabel = pageBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pageLabel:SetPoint("CENTER", pageBar, "CENTER", 0, 0)
    pageLabel:SetText("Page 1 / 1")
    pageBar:Hide()

    -- Bottom action bar: Adopt New Egg
    daycareAdoptBtn = ns.ThemeUI.CreateButton(frame, ROW_W, 26, "+ Adopt New Egg", "primary", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        if ns.AdoptionUI then
            ns.AdoptionUI.Show()
        end
    end)
    daycareAdoptBtn:SetPoint("BOTTOM", frame, "BOTTOM", 0, 14)
    if daycareAdoptBtn.SetMotionScriptsWhileDisabled then
        daycareAdoptBtn:SetMotionScriptsWhileDisabled(true)
    end
    daycareAdoptBtn:SetScript("OnEnter", function(self)
        local maxPerChar = ns.Store.MAX_PETS_PER_CHAR or 3
        if GameTooltip and #ns.Store.ListPets() >= maxPerChar then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("Companion Slots Full (" .. tostring(maxPerChar) .. " / " .. tostring(maxPerChar) .. ")", 1.0, 0.50, 0.42)
            GameTooltip:AddLine("Let a companion go in Daycare to adopt a new egg.", 0.90, 0.90, 0.90, true)
            GameTooltip:Show()
        end
    end)
    daycareAdoptBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    frame._adoptBtn = daycareAdoptBtn

    frame:Hide()
end

---Returns every companion on the account except the currently logged-in character's Active
---companion (this character's resting Daycare pets plus all offline alts' companions).
---@return AzerotchiPet[]
local function getSharedPlaypenPets()
    local all = ns.Store.ListAccountPets()
    local charKey = ns.Store.GetCharKey()
    local activeId = ns.Store.GetActivePetId()
    ---@type AzerotchiPet[]
    local ownResting = {}
    ---@type AzerotchiPet[]
    local altVisitors = {}
    for i = 1, #all do
        local p = all[i]
        if p.id ~= activeId then
            if p.ownerChar == charKey then
                ownResting[#ownResting + 1] = p
            else
                altVisitors[#altVisitors + 1] = p
            end
        end
    end
    for i = 1, #altVisitors do
        ownResting[#ownResting + 1] = altVisitors[i]
    end
    return ownResting
end

---Returns the Daycare roster list: current character's resting pets first, then read-only alt visitors.
---@return AzerotchiPet[]
local function getDaycareRosterList()
    local all = ns.Store.ListAccountPets()
    local charKey = ns.Store.GetCharKey()
    local activeId = ns.Store.GetActivePetId()
    ---@type AzerotchiPet[]
    local ownDaycare = {}
    ---@type AzerotchiPet[]
    local altVisitors = {}
    for i = 1, #all do
        local p = all[i]
        if p.id ~= activeId then
            if p.ownerChar == charKey then
                ownDaycare[#ownDaycare + 1] = p
            else
                altVisitors[#altVisitors + 1] = p
            end
        end
    end
    for i = 1, #altVisitors do
        ownDaycare[#ownDaycare + 1] = altVisitors[i]
    end
    return ownDaycare
end

---@param page integer
function MenagerieUI.SetPage(page)
    local pets = getDaycareRosterList()
    local totalPages = math.max(1, math.ceil(#pets / PAGE_SIZE))
    if page < 1 then
        page = 1
    elseif page > totalPages then
        page = totalPages
    end
    currentPage = page
    MenagerieUI.Refresh()
end

---@return integer
function MenagerieUI.GetPage()
    return currentPage
end

function MenagerieUI.Refresh()
    if not frame then
        return
    end
    local P = ns.ThemeUI.PALETTE
    local charKey = ns.Store.GetCharKey()
    local activePet = ns.Store.GetActivePet()
    local playpenPets = getSharedPlaypenPets()
    local roster = getDaycareRosterList()

    local ownPets = ns.Store.ListPets()
    local maxPerChar = ns.Store.MAX_PETS_PER_CHAR or 3
    if countFS then
        local ownN = #ownPets
        local slotText = tostring(ownN) .. " / " .. tostring(maxPerChar) .. " Companions"
        if ownN >= maxPerChar then
            countFS:SetText("|cffffb347(" .. slotText .. ")|r")
        else
            countFS:SetText("|cff9d8c78(" .. slotText .. ")|r")
        end
    end
    if daycareAdoptBtn then
        local isFull = (#ownPets >= maxPerChar)
        if isFull then
            if daycareAdoptBtn._txt then
                daycareAdoptBtn._txt:SetText("Slots Full (" .. tostring(#ownPets) .. " / " .. tostring(maxPerChar) .. ")")
            end
            if daycareAdoptBtn.Disable then daycareAdoptBtn:Disable() end
            if daycareAdoptBtn.SetAlpha then daycareAdoptBtn:SetAlpha(0.55) end
        else
            if daycareAdoptBtn._txt then
                daycareAdoptBtn._txt:SetText("+ Adopt New Egg")
            end
            if daycareAdoptBtn.Enable then daycareAdoptBtn:Enable() end
            if daycareAdoptBtn.SetAlpha then daycareAdoptBtn:SetAlpha(1.0) end
        end
    end

    -- Refresh Shared Account-Wide Playpen Stage
    applyPlaypenBackdropTint()
    if playpenCountFS then
        local rn = #playpenPets
        if rn == 0 then
            playpenCountFS:SetText("|cff9d8c78Empty yard|r")
        else
            playpenCountFS:SetText("|cff6ee87a" .. tostring(rn) .. " resting|r")
        end
    end
    -- Grow playpen actor pool dynamically so every non-active account companion is rendered
    while #playpenActors < #playpenPets do
        playpenActors[#playpenActors + 1] = createPlaypenActor(playpenFrame, #playpenActors + 1)
    end
    local shownPlaypen = #playpenPets
    local spacing = (shownPlaypen > 1) and math.floor((PLAYPEN_W - 76) / (shownPlaypen - 1)) or 0
    for i = 1, #playpenActors do
        local a = playpenActors[i]
        local p = playpenPets[i]
        if p then
            local changed = (a.petId ~= p.id)
            a.pet = p
            a.petId = p.id
            a.isMine = (p.ownerChar == charKey)
            if changed then
                if shownPlaypen == 1 then
                    a.x = math.floor((PLAYPEN_W - 44) * 0.5)
                else
                    a.x = 16 + ((i - 1) * spacing)
                end
                a.baseY = 10 + (((i - 1) % 3) * 10)
                a.hopY = 0
                a.dir = (i % 2 == 0) and 1 or -1
                a.behavior = (p.stage == "egg") and "idle" or ((i % 3 == 0) and "nap" or ((i % 2 == 0) and "wander" or "hop"))
                a.behaviorTimer = 1.8 + (i * 0.6)
            end
            updatePlaypenActorVisual(a)
            a.btn:Show()
        else
            a.pet = nil
            a.petId = nil
            a.isMine = false
            a.btn:Hide()
        end
    end

    -- Refresh Active Companion card
    if activePet then
        activePetId = activePet.id
        applyPetSprite(activeIcon, activePet)
        activeIcon:Show()
        activeNameFS:SetText(activePet.name .. "  |cffffd166[Active]|r")
        activeNameFS:Show()
        activeSubFS:SetText(formatPetSubline(activePet))
        activeSubFS:Show()
        activeLogBtn:Show()
        activeRenameBtn:Show()
        activeDaycareBtn:Show()
        activeEmptyFS:Hide()
        if activeCard and activeCard._bg and activeCard._border then
            ns.ThemeUI.SetCardFill(activeCard._bg, P.cardActiveBg[1], P.cardActiveBg[2], P.cardActiveBg[3], P.cardActiveBg[4])
            activeCard._border:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 0.95)
        end
    else
        activePetId = nil
        activeIcon:Hide()
        activeNameFS:Hide()
        activeSubFS:Hide()
        activeLogBtn:Hide()
        activeRenameBtn:Hide()
        activeDaycareBtn:Hide()
        activeEmptyFS:Show()
        if activeCard and activeCard._bg and activeCard._border then
            ns.ThemeUI.SetCardFill(activeCard._bg, P.cardBg[1], P.cardBg[2], P.cardBg[3], 0.72)
            activeCard._border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.75)
        end
    end

    local totalPages = math.max(1, math.ceil(#roster / PAGE_SIZE))
    if currentPage > totalPages then
        currentPage = totalPages
    elseif currentPage < 1 then
        currentPage = 1
    end

    if emptyLabel then
        if #roster == 0 then
            emptyLabel:SetText("|cff9d8c78No companions in Daycare.|r")
            emptyLabel:Show()
        else
            emptyLabel:Hide()
        end
    end

    local startIdx = (currentPage - 1) * PAGE_SIZE
    for i = 1, PAGE_SIZE do
        local row = petRows[i]
        local pet = roster[startIdx + i]
        if pet then
            local isMine = (pet.ownerChar == charKey)
            row.petId = pet.id
            row.petSnap = pet
            row.isMine = isMine
            row.nameFS:SetText(pet.name)
            row.subFS:SetText(formatPetSubline(pet))

            if isMine then
                row.statusFS:SetText("|cff6ee87aIn Daycare|r")
                row.statusFS:ClearAllPoints()
                row.statusFS:SetPoint("RIGHT", row.frame, "RIGHT", -158, 0)
                row.actionBtn:Show()
                row.releaseBtn:Show()
                row.logBtn:ClearAllPoints()
                row.logBtn:SetPoint("RIGHT", row.releaseBtn, "LEFT", -4, 0)
                ns.ThemeUI.SetCardFill(row.bg, P.cardBg[1], P.cardBg[2], P.cardBg[3], P.cardBg[4])
                row.border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], P.bronzeSubtle[4])
            else
                local altName = shortCharName(pet.ownerChar)
                local altActive = (ns.Store.GetPetActiveChar(pet.id) ~= nil)
                row.statusFS:SetText(altActive and ("|cff8899aaWith " .. altName .. "|r") or ("|cff88bbeeVisitor (" .. altName .. ")|r"))
                row.statusFS:ClearAllPoints()
                row.statusFS:SetPoint("RIGHT", row.frame, "RIGHT", -56, 0)
                row.actionBtn:Hide()
                row.releaseBtn:Hide()
                row.logBtn:ClearAllPoints()
                row.logBtn:SetPoint("RIGHT", row.frame, "RIGHT", -8, 0)
                ns.ThemeUI.SetCardFill(row.bg, P.cardBg[1], P.cardBg[2], P.cardBg[3], 0.72)
                row.border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.65)
            end

            applyPetSprite(row.icon, pet)
            row.frame:Show()
        else
            row.petId = nil
            row.petSnap = nil
            row.isMine = false
            row.frame:Hide()
        end
    end

    if pageBar then
        if totalPages > 1 then
            if pageLabel then
                pageLabel:SetText("Page " .. tostring(currentPage) .. " / " .. tostring(totalPages))
            end
            pageBar:Show()
        else
            pageBar:Hide()
        end
    end
end

function MenagerieUI.Show()
    if not frame then
        MenagerieUI.Init()
    end
    MenagerieUI.Refresh()
    frame:Show()
    if frame.Raise then frame:Raise() end
end

function MenagerieUI.Hide()
    if playpenSkyRenderer then
        playpenSkyRenderer:HideAll()
    end
    if frame then
        frame:Hide()
    end
end

function MenagerieUI.Toggle()
    if not frame then
        MenagerieUI.Init()
    end
    if frame:IsShown() then
        MenagerieUI.Hide()
    else
        MenagerieUI.Show()
    end
end

---@return boolean
function MenagerieUI.IsShown()
    return frame ~= nil and frame:IsShown() == true
end
