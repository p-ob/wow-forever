---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiWardrobeUIModule
---@diagnostic disable-next-line: missing-fields
local WardrobeUI = {}
ns.WardrobeUI = WardrobeUI

local BAG_COLS = 5
local BAG_ROWS = 5
local BAG_SLOTS = BAG_COLS * BAG_ROWS
local SLOT_SIZE = 54
local SLOT_GAP = 8
local GRID_X = 270
local GRID_Y = -36

local frame = nil
local sectionTitleFS = nil
local ownedCountFS = nil

local ROTATION_ANGLES = { "front", "right", "back", "left" }
local PREVIEW_FRAME_SEC = 0.36

-- Left-pane Paperdoll preview & equipment slots
local previewStage = nil ---@type any
local previewBgTex = nil ---@type any
local previewSkyRenderer = nil ---@type AzerotchiSkyRendererInstance?
local previewPetTex = nil ---@type any
local previewCosTex = nil ---@type any
local previewNameFS = nil ---@type any
local rotateLeftBtn = nil ---@type any
local rotateRightBtn = nil ---@type any
local previewAngleIdx = 1 ---@type integer
local previewAnimAccum = 0 ---@type number
local previewAnimFrame = 1 ---@type integer
local previewLastPetId = nil ---@type string?
local casualSlot = nil ---@type any
local combatSlot = nil ---@type any
local removeCasualBtn = nil ---@type any
local autoCombatBtn = nil ---@type any
local noneCombatBtn = nil ---@type any

-- Right-pane Bag inventory grid & empty state
local bagSlots = {}
local emptyStateFS = nil
local browseMilestonesBtn = nil

local currentMode = "casual" ---@type "casual"|"combat"
local ownedList = {} ---@type AzerotchiMilestoneDef[]

---@param def AzerotchiMilestoneDef
---@return boolean
local function isDefUnlocked(def)
    if not def then
        return false
    end
    return ns.Store.IsMilestoneUnlocked(def.id)
end

---@param def? AzerotchiMilestoneDef
---@return AzerotchiRarityDef
local function getDefRarity(def)
    if ns.Milestones and ns.Milestones.GetRarityDef then
        return ns.Milestones.GetRarityDef(def)
    end
    return { id = "common", name = "Common", rank = 2, hex = "ffffffff", r = 1, g = 1, b = 1 }
end

---@param def AzerotchiMilestoneDef
---@return string
local function formatSlotLabel(def)
    local slot = def.cosmetic and def.cosmetic.slot or "casual"
    if slot == "any" then
        return "Casual / Combat"
    elseif slot == "combat" then
        return "Combat"
    end
    return "Casual"
end

---@param pet? AzerotchiPet
---@return AzerotchiCosmeticDef? cosDef
---@return string label
local function resolveActiveCombatPreview(pet)
    local choice = ns.Store.GetEquippedCombatCosmetic(pet)
    if choice == "none" then
        return nil, "None"
    end
    if choice == "auto" then
        local roleReaction = (ns.Loadout and ns.Loadout.InspectPlayer and ns.Loadout.InspectPlayer()) or "combat_twohand"
        local def = ns.Milestones and ns.Milestones.GetCombatByReaction and ns.Milestones.GetCombatByReaction(roleReaction) or nil
        if def and ns.Store.IsCosmeticUnlocked(def.id) then
            return def, "Auto (" .. def.name .. ")"
        end
        return nil, "Auto (Match Gear)"
    end
    local def = ns.Milestones and ns.Milestones.GetCosmeticDef and ns.Milestones.GetCosmeticDef(choice) or nil
    if def and ns.Store.IsCosmeticUnlocked(def.id) then
        return def, def.name
    end
    return nil, "Auto (Match Gear)"
end

---@param mode "casual"|"combat"
---@return AzerotchiMilestoneDef[]
local function buildOwnedBagList(mode)
    local raw = (ns.Milestones and ns.Milestones.ListForSlot and ns.Milestones.ListForSlot(mode)) or {}
    local out = {}
    for i = 1, #raw do
        local def = raw[i]
        if def and def.cosmetic and def.cosmetic.slot ~= "shell" and isDefUnlocked(def) then
            out[#out + 1] = def
        end
    end
    table.sort(out, function(a, b)
        local ra = getDefRarity(a).rank or 0
        local rb = getDefRarity(b).rank or 0
        if ra ~= rb then
            return ra > rb
        end
        local na = (a.cosmetic and a.cosmetic.name) or a.name or ""
        local nb = (b.cosmetic and b.cosmetic.name) or b.name or ""
        return na < nb
    end)
    return out
end

---@param slotEntry table
local function showBagSlotTooltip(slotEntry)
    if not GameTooltip or not slotEntry or not slotEntry.def then
        return
    end
    local def = slotEntry.def
    local pet = ns.Store.GetActivePet()
    local rar = getDefRarity(def)
    GameTooltip:SetOwner(slotEntry.btn, "ANCHOR_RIGHT")
    GameTooltip:SetText(def.cosmetic.name, rar.r, rar.g, rar.b)
    GameTooltip:AddLine(rar.name .. " • " .. formatSlotLabel(def), 0.78, 0.72, 0.60)
    GameTooltip:AddLine("Earned from " .. def.name, 0.90, 0.88, 0.84, true)
    if currentMode == "casual" then
        local eq = pet and ns.Store.GetEquippedCosmetic(pet) or nil
        if eq == def.cosmetic.id then
            GameTooltip:AddLine("|cff6ee87aEquipped|r", 1, 1, 1, true)
        end
    else
        local cChoice = ns.Store.GetEquippedCombatCosmetic(pet)
        if cChoice == def.cosmetic.id then
            GameTooltip:AddLine("|cff6ee87aEquipped (Combat)|r", 1, 1, 1, true)
        end
    end
    GameTooltip:Show()
end

---@param parent any
---@param x number
---@param y number
---@param slotTitle string
---@param mode "casual"|"combat"
---@param onRightClick fun()
local function createPaperdollSlot(parent, x, y, slotTitle, mode, onRightClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(234, 46)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    if btn.RegisterForClicks then
        btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end

    local bg, border = ns.ThemeUI.ApplyCardChrome(btn, false)
    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(bg)
    hl:SetColorTexture(0.96, 0.80, 0.38, 0.14)

    local sockBorder = btn:CreateTexture(nil, "BORDER")
    sockBorder:SetSize(36, 36)
    sockBorder:SetPoint("LEFT", btn, "LEFT", 6, 0)
    sockBorder:SetColorTexture(0.45, 0.36, 0.22, 0.88)

    local sockBg = btn:CreateTexture(nil, "ARTWORK")
    sockBg:SetSize(32, 32)
    sockBg:SetPoint("CENTER", sockBorder, "CENTER", 0, 0)
    sockBg:SetColorTexture(0.08, 0.065, 0.055, 0.96)

    local icon = btn:CreateTexture(nil, "OVERLAY")
    icon:SetSize(28, 28)
    icon:SetPoint("CENTER", sockBorder, "CENTER", 0, 0)
    icon:Hide()

    local titleFS = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    titleFS:SetPoint("TOPLEFT", sockBorder, "TOPRIGHT", 8, -2)
    titleFS:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -8, -2)
    titleFS:SetJustifyH("LEFT")
    titleFS:SetText(slotTitle)

    local valFS = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valFS:SetPoint("TOPLEFT", titleFS, "BOTTOMLEFT", 0, -4)
    valFS:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -8, -18)
    valFS:SetJustifyH("LEFT")
    valFS:SetText("|cff888888Empty|r")

    btn:SetScript("OnClick", function(_, mouseButton)
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        if mouseButton == "RightButton" then
            onRightClick()
            WardrobeUI.Refresh()
            return
        end
        WardrobeUI.SetMode(mode)
    end)

    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if mode == "casual" then
            GameTooltip:SetText("Casual Slot", 1, 0.88, 0.45)
            GameTooltip:AddLine("Click: Browse casual gear\nRight-click: Unequip", 0.9, 0.9, 0.9, true)
        else
            GameTooltip:SetText("Combat Slot", 1, 0.88, 0.45)
            GameTooltip:AddLine("Click: Browse combat gear\nRight-click: Reset to Auto", 0.9, 0.9, 0.9, true)
        end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    return {
        btn = btn,
        bg = bg,
        border = border,
        sockBorder = sockBorder,
        icon = icon,
        titleFS = titleFS,
        valFS = valFS,
    }
end

---@param parent any
---@param index integer
local function createBagSlot(parent, index)
    local col = (index - 1) % BAG_COLS
    local row = math.floor((index - 1) / BAG_COLS)
    local x = GRID_X + col * (SLOT_SIZE + SLOT_GAP)
    local y = GRID_Y - row * (SLOT_SIZE + SLOT_GAP)

    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(SLOT_SIZE, SLOT_SIZE)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)

    local border = btn:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints(btn)
    border:SetColorTexture(0.28, 0.22, 0.14, 0.72)

    local bg = btn:CreateTexture(nil, "BORDER")
    bg:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
    bg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
    bg:SetColorTexture(0.08, 0.065, 0.055, 0.92)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(bg)
    hl:SetColorTexture(0.96, 0.80, 0.38, 0.18)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(42, 42)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
    icon:Hide()

    local badgeFS = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    badgeFS:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -4, -3)
    badgeFS:SetJustifyH("RIGHT")
    badgeFS:SetText("")

    local entry = {
        btn = btn,
        border = border,
        bg = bg,
        icon = icon,
        badgeFS = badgeFS,
        def = nil,
    }

    btn:SetScript("OnClick", function()
        local def = entry.def
        if not def or not def.cosmetic then
            return
        end
        local pet = ns.Store.GetActivePet()
        if not pet then
            return
        end
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        if currentMode == "casual" then
            local eq = ns.Store.GetEquippedCosmetic(pet)
            if eq == def.cosmetic.id then
                ns.Store.SetEquippedCosmetic(nil, pet)
            else
                ns.Store.SetEquippedCosmetic(def.cosmetic.id, pet)
            end
        else
            local curCombat = ns.Store.GetEquippedCombatCosmetic(pet)
            if curCombat == def.cosmetic.id then
                ns.Store.SetEquippedCombatCosmetic("auto", pet)
            else
                ns.Store.SetEquippedCombatCosmetic(def.cosmetic.id, pet)
            end
        end
        WardrobeUI.Refresh()
    end)

    btn:SetScript("OnEnter", function()
        showBagSlotTooltip(entry)
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    return entry
end

---@param parent? any
local function buildFrame(parent)
    local host = parent or (ns.HubUI and ns.HubUI.GetContentHost and ns.HubUI.GetContentHost()) or UIParent
    local f = CreateFrame("Frame", "AzerotchiWardrobeFrame", host)
    if host ~= UIParent then
        f:SetAllPoints(host)
    else
        f:SetSize(594, 410)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    f:EnableMouse(true)

    -- ===== LEFT PANE: COMPANION PAPERDOLL (LIVE PREVIEW + EQUIPMENT SLOTS) =====
    local stageFrame = CreateFrame("Button", nil, f)
    stageFrame:SetSize(234, 212)
    stageFrame:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    stageFrame:SetScript("OnClick", function()
        local pet = ns.Store.GetActivePet()
        if pet and pet.stage ~= "egg" then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            WardrobeUI.RotatePreview(1)
        end
    end)
    previewStage = stageFrame

    local stageBorder = stageFrame:CreateTexture(nil, "BACKGROUND")
    stageBorder:SetAllPoints(stageFrame)
    stageBorder:SetColorTexture(0.66, 0.50, 0.22, 0.96)

    previewBgTex = stageFrame:CreateTexture(nil, "BORDER")
    previewBgTex:SetPoint("TOPLEFT", stageFrame, "TOPLEFT", 2, -2)
    previewBgTex:SetPoint("BOTTOMRIGHT", stageFrame, "BOTTOMRIGHT", -2, 2)

    if ns.SkyRenderer and ns.SkyRenderer.Create then
        previewSkyRenderer = ns.SkyRenderer.Create(stageFrame, previewBgTex, 230, 208)
    end

    previewPetTex = stageFrame:CreateTexture(nil, "ARTWORK")
    previewPetTex:SetSize(96, 96)
    previewPetTex:SetPoint("CENTER", stageFrame, "CENTER", 0, 2)

    previewCosTex = stageFrame:CreateTexture(nil, "OVERLAY")
    previewCosTex:SetSize(48, 48)
    previewCosTex:SetPoint("CENTER", stageFrame, "CENTER", 0, 24)
    previewCosTex:Hide()
    f._previewCosTex = previewCosTex

    local plateBg = stageFrame:CreateTexture(nil, "ARTWORK")
    plateBg:SetPoint("BOTTOMLEFT", stageFrame, "BOTTOMLEFT", 2, 2)
    plateBg:SetPoint("BOTTOMRIGHT", stageFrame, "BOTTOMRIGHT", -2, 2)
    plateBg:SetHeight(22)
    plateBg:SetColorTexture(0.06, 0.07, 0.10, 0.84)

    previewNameFS = stageFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    previewNameFS:SetPoint("LEFT", plateBg, "LEFT", 8, 0)
    previewNameFS:SetPoint("RIGHT", plateBg, "RIGHT", -8, 0)
    previewNameFS:SetJustifyH("LEFT")
    previewNameFS:SetText("No Companion")

    -- Dressing Room-style curved rotation arrow controls above nameplate (#365)
    local function createRotateButton(flipX, delta)
        local btn = ns.ThemeUI.CreateButton(stageFrame, 22, 22, "", "default", function()
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            WardrobeUI.RotatePreview(delta)
        end)
        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetSize(16, 16)
        icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
        local oTex, u1, u2, v1, v2 = ns.Assets.GetOverlayTexCoords("rotate_arrow", flipX)
        if oTex then
            icon:SetTexture(oTex, "CLAMP", "CLAMP", "NEAREST")
            icon:SetTexCoord(u1, u2, v1, v2)
        end
        btn._icon = icon
        return btn
    end

    rotateLeftBtn = createRotateButton(false, -1)
    rotateLeftBtn:SetPoint("BOTTOMLEFT", plateBg, "TOPLEFT", 6, 6)

    rotateRightBtn = createRotateButton(true, 1)
    rotateRightBtn:SetPoint("BOTTOMRIGHT", plateBg, "TOPRIGHT", -6, 6)

    f._rotateLeftBtn = rotateLeftBtn
    f._rotateRightBtn = rotateRightBtn
    f._previewPetTex = previewPetTex

    -- Clickable Paperdoll Equipment Slots (Casual & Combat)
    casualSlot = createPaperdollSlot(f, 12, -230, "Casual Slot", "casual", function()
        local pet = ns.Store.GetActivePet()
        if pet then ns.Store.SetEquippedCosmetic(nil, pet) end
    end)
    combatSlot = createPaperdollSlot(f, 12, -282, "Combat Slot", "combat", function()
        local pet = ns.Store.GetActivePet()
        if pet then ns.Store.SetEquippedCombatCosmetic("auto", pet) end
    end)
    f._casualSlot = casualSlot
    f._combatSlot = combatSlot
    f._casualIconBtn = casualSlot.btn
    f._combatIconBtn = combatSlot.btn

    -- Quick slot controls below paperdoll sockets
    removeCasualBtn = ns.ThemeUI.CreateButton(f, 234, 26, "Take Off Cosmetic", "default", function()
        local pet = ns.Store.GetActivePet()
        if not pet then return end
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        ns.Store.SetEquippedCosmetic(nil, pet)
        WardrobeUI.Refresh()
    end)
    removeCasualBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -334)

    autoCombatBtn = ns.ThemeUI.CreateButton(f, 144, 26, "* Auto (Match Gear)", "primary", function()
        local pet = ns.Store.GetActivePet()
        if not pet then return end
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        ns.Store.SetEquippedCombatCosmetic("auto", pet)
        WardrobeUI.Refresh()
    end)
    autoCombatBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -334)
    autoCombatBtn:Hide()

    noneCombatBtn = ns.ThemeUI.CreateButton(f, 84, 26, "None", "default", function()
        local pet = ns.Store.GetActivePet()
        if not pet then return end
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        ns.Store.SetEquippedCombatCosmetic("none", pet)
        WardrobeUI.Refresh()
    end)
    noneCombatBtn:SetPoint("LEFT", autoCombatBtn, "RIGHT", 6, 0)
    noneCombatBtn:Hide()

    f._removeCasualBtn = removeCasualBtn
    f._autoCombatBtn = autoCombatBtn
    f._noneCombatBtn = noneCombatBtn

    -- ===== RIGHT PANE: OWNED ITEMS BAG INVENTORY GRID (5x5) =====
    sectionTitleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    sectionTitleFS:SetPoint("TOPLEFT", f, "TOPLEFT", GRID_X, -12)
    sectionTitleFS:SetText("Owned Gear — Casual")

    ownedCountFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ownedCountFS:SetPoint("TOPRIGHT", f, "TOPRIGHT", -22, -12)
    ownedCountFS:SetJustifyH("RIGHT")
    ownedCountFS:SetText("0 Owned")

    bagSlots = {}
    for i = 1, BAG_SLOTS do
        bagSlots[i] = createBagSlot(f, i)
    end
    f._bagSlots = bagSlots

    emptyStateFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyStateFS:SetPoint("TOPLEFT", f, "TOPLEFT", GRID_X, -346)
    emptyStateFS:SetPoint("TOPRIGHT", f, "TOPRIGHT", -22, -346)
    emptyStateFS:SetJustifyH("LEFT")
    emptyStateFS:SetText("|cff9d8c78No gear unlocked for this slot yet.|r")
    emptyStateFS:Hide()

    browseMilestonesBtn = ns.ThemeUI.CreateButton(f, 134, 22, "Browse Milestones", "default", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        if ns.HubUI then
            ns.HubUI.SetActiveTab("milestones")
        elseif ns.MilestonesUI then
            ns.MilestonesUI.Show()
        end
    end)
    browseMilestonesBtn:SetPoint("TOPLEFT", emptyStateFS, "BOTTOMLEFT", 0, -6)
    browseMilestonesBtn:Hide()

    local skyTintAccum = 0
    local displayedPreviewBg = nil
    local function syncPreviewBackdrop(bgId)
        if previewBgTex and bgId ~= displayedPreviewBg then
            displayedPreviewBg = bgId
            local bTex, u1, u2, v1, v2 = ns.Assets.GetBackdropTexCoords(bgId)
            previewBgTex:SetTexture(bTex, "CLAMP", "CLAMP", "NEAREST")
            previewBgTex:SetTexCoord(u1, u2, v1, v2)
            if previewSkyRenderer then
                previewSkyRenderer:Apply(bgId)
            end
        end
    end

    local function applyPreviewBackdropTint()
        if not previewBgTex or not previewBgTex.SetVertexColor then
            return
        end
        local isCombat = (currentMode == "combat")
        local bgId = isCombat and "dungeon" or ((ns.ShellUI and ns.ShellUI.GetBackdrop and ns.ShellUI.GetBackdrop()) or "forest")
        syncPreviewBackdrop(bgId)
        if previewSkyRenderer then
            previewSkyRenderer:Apply(bgId)
        elseif (not isCombat) and ns.Environment then
            local r, g, b = ns.Environment.GetBackdropAtmosphere(bgId)
            previewBgTex:SetVertexColor(r, g, b, 1)
        else
            previewBgTex:SetVertexColor(1, 1, 1, 1)
        end
    end

    f:SetScript("OnUpdate", function(_, dt)
        local step = dt or 0
        if f:IsShown() then
            local bgId = (currentMode == "combat") and "dungeon" or ((ns.ShellUI and ns.ShellUI.GetBackdrop and ns.ShellUI.GetBackdrop()) or "forest")
            syncPreviewBackdrop(bgId)
            skyTintAccum = skyTintAccum + step
            if skyTintAccum >= 0.25 then
                skyTintAccum = 0
                applyPreviewBackdropTint()
            end
            if previewSkyRenderer then
                previewSkyRenderer:Step(step, bgId)
            end
            WardrobeUI.StepPreview(step)
        end
    end)

    f._previewBgTex = previewBgTex
    f._previewSkyRenderer = previewSkyRenderer
    f:Hide()
    return f
end

---@param parent? any
function WardrobeUI.Init(parent)
    if frame then
        return
    end
    frame = buildFrame(parent)
end

---@param shown boolean
function WardrobeUI.SetPanelVisible(shown)
    if not frame then
        return
    end
    if shown then
        previewAngleIdx = 1
        previewAnimAccum = 0
        previewAnimFrame = 1
        frame:Show()
    else
        if previewSkyRenderer then
            previewSkyRenderer:HideAll()
        end
        frame:Hide()
    end
end

---@return "front"|"right"|"back"|"left"
function WardrobeUI.GetPreviewAngle()
    return ROTATION_ANGLES[previewAngleIdx] or "front"
end

---@param delta? integer
function WardrobeUI.RotatePreview(delta)
    local pet = ns.Store.GetActivePet()
    if not pet or pet.stage == "egg" then
        previewAngleIdx = 1
        return
    end
    local step = delta or 1
    local count = #ROTATION_ANGLES
    previewAngleIdx = ((previewAngleIdx - 1 + step) % count) + 1
    WardrobeUI.Refresh()
end

---Renders the current preview companion + worn cosmetic at the active rotation angle and idle frame.
local function renderPreviewSprite()
    if not previewPetTex then
        return
    end
    local pet = ns.Store.GetActivePet()
    local isCombat = (currentMode == "combat")
    local angle = WardrobeUI.GetPreviewAngle()
    local bobY = (previewAnimFrame == 2 or previewAnimFrame == 4) and 2 or 0

    if previewStage then
        previewPetTex:ClearAllPoints()
        previewPetTex:SetPoint("CENTER", previewStage, "CENTER", 0, 2 + bobY)
    end

    if pet then
        if pet.stage == "egg" then
            local eTex, u1, u2, v1, v2 = ns.Assets.GetEggTexCoords(pet.species, previewAnimFrame)
            previewPetTex:SetTexture(eTex, "CLAMP", "CLAMP", "NEAREST")
            previewPetTex:SetTexCoord(u1, u2, v1, v2)
        else
            local sp = (pet.species == "mystery") and "gryphon" or pet.species
            ---@cast sp AzerotchiSpeciesId
            local st = (pet.stage == "adult") and "adult" or "baby"
            ---@type AzerotchiAnimRow
            local animRow = "idle"
            local flipX = false
            if angle == "right" then
                animRow = "walk_side"
                flipX = false
            elseif angle == "left" then
                animRow = "walk_side"
                flipX = true
            elseif angle == "back" then
                animRow = "idle_back"
                flipX = false
            end
            local pTex, u1, u2, v1, v2 = ns.Assets.GetPetTexCoords(sp, st, animRow, previewAnimFrame, flipX)
            previewPetTex:SetTexture(pTex, "CLAMP", "CLAMP", "NEAREST")
            previewPetTex:SetTexCoord(u1, u2, v1, v2)
        end
        previewPetTex:Show()
    else
        local eTex, u1, u2, v1, v2 = ns.Assets.GetEggTexCoords("mystery", previewAnimFrame)
        previewPetTex:SetTexture(eTex, "CLAMP", "CLAMP", "NEAREST")
        previewPetTex:SetTexCoord(u1, u2, v1, v2)
        previewPetTex:Show()
    end

    -- Hide rotation buttons for eggs or when no pet is active
    local canRotate = (pet ~= nil and pet.stage ~= "egg")
    if rotateLeftBtn then
        if canRotate then rotateLeftBtn:Show() else rotateLeftBtn:Hide() end
    end
    if rotateRightBtn then
        if canRotate then rotateRightBtn:Show() else rotateRightBtn:Hide() end
    end

    -- Snugly seat worn cosmetic on the 96x96 preview companion (rotates & bobs in sync, #354, #365)
    if previewCosTex then
        local casualEqId = pet and ns.Store.GetEquippedCosmetic(pet) or nil
        local casualCosDef = casualEqId and ns.Milestones.GetCosmeticDef(casualEqId) or nil
        local combatCosDef = resolveActiveCombatPreview(pet)
        local activeCos
        if isCombat then
            activeCos = combatCosDef
        else
            activeCos = casualCosDef
        end
        if pet and pet.stage ~= "egg" and activeCos then
            ---@type "front"|"side"|"back"
            local cosView = "front"
            local cosFlip = false
            local sideShiftX = 0
            if angle == "right" then
                cosView = "side"
                cosFlip = false
                sideShiftX = 6
            elseif angle == "left" then
                cosView = "side"
                cosFlip = true
                sideShiftX = -6
            elseif angle == "back" then
                cosView = "back"
                cosFlip = false
            end
            local cTex, u1, u2, v1, v2 = ns.Assets.GetCosmeticTexCoords(activeCos.id, cosView, cosFlip)
            if cTex then
                local sp = (pet.species == "mystery") and "gryphon" or pet.species
                ---@cast sp AzerotchiSpeciesId
                ---@type AzerotchiAnimRow
                local previewAnimRow = (angle == "right" or angle == "left") and "walk_side" or ((angle == "back") and "idle_back" or "idle")
                local anchor = ns.Assets.GetWornHeadAnchor and ns.Assets.GetWornHeadAnchor(pet.stage, previewAnimRow, sp) or { dx = 0, dy = 0, scale = 1.0 }
                local rDef = activeCos.combatReaction and ns.Assets.REACTIONS and ns.Assets.REACTIONS[activeCos.combatReaction] or nil
                local baseSize = (rDef and rDef.overlaySize) or activeCos.overlaySize or 32
                local baseX = (rDef and rDef.overlayX) or activeCos.overlayX or 0
                local baseY = (rDef and rDef.overlayY) or activeCos.overlayY or 16
                local scale = rDef and 1.5 or 1.45
                local sz = math.floor(baseSize * scale * anchor.scale + 0.5)
                previewCosTex:SetSize(sz, sz)
                previewCosTex:ClearAllPoints()
                local frameHeadBobY = 0
                if angle == "front" then
                    if previewAnimFrame == 2 or previewAnimFrame == 3 then
                        frameHeadBobY = 3
                    end
                elseif angle == "right" or angle == "left" then
                    if previewAnimFrame == 2 or previewAnimFrame == 4 then
                        frameHeadBobY = 6
                    end
                elseif angle == "back" then
                    if previewAnimFrame == 2 or previewAnimFrame == 4 then
                        frameHeadBobY = 3
                    end
                end
                local ox = math.floor((baseX + anchor.dx) * scale + 0.5) + sideShiftX
                local oy = rDef
                    and (math.floor((baseY + anchor.dy) * 1.5 + 0.5) + frameHeadBobY)
                    or (2 + math.floor(baseY * 1.15 + anchor.dy * 1.5 + 0.5) + frameHeadBobY)
                previewCosTex:SetPoint("CENTER", previewPetTex, "CENTER", ox, oy)
                previewCosTex:SetTexture(cTex, "CLAMP", "CLAMP", "NEAREST")
                previewCosTex:SetTexCoord(u1, u2, v1, v2)
                previewCosTex:Show()
            else
                previewCosTex:Hide()
            end
        else
            previewCosTex:Hide()
        end
    end
end

---Advances the live idle/bob preview animation by `dt` seconds (#365).
---@param dt number
function WardrobeUI.StepPreview(dt)
    if not frame or type(dt) ~= "number" or dt <= 0 then
        return
    end
    previewAnimAccum = previewAnimAccum + math.min(dt, 0.25)
    if previewAnimAccum >= PREVIEW_FRAME_SEC then
        previewAnimAccum = previewAnimAccum - PREVIEW_FRAME_SEC
        previewAnimFrame = (previewAnimFrame % 4) + 1
        renderPreviewSprite()
    end
end

---@param mode "casual"|"combat"
function WardrobeUI.SetMode(mode)
    local nextMode = (mode == "combat") and "combat" or "casual"
    currentMode = nextMode
    WardrobeUI.Refresh()
end

---@return "casual"|"combat"
function WardrobeUI.GetMode()
    return currentMode
end

---Retained as no-ops for backwards compatibility with callers/tests.
---@param _offset integer
function WardrobeUI.SetScrollOffset(_offset)
    WardrobeUI.Refresh()
end

---@return integer
function WardrobeUI.GetScrollOffset()
    return 0
end

---@param _page integer
function WardrobeUI.SetPage(_page)
    WardrobeUI.Refresh()
end

---@return integer
function WardrobeUI.GetPage()
    return 1
end

function WardrobeUI.Refresh()
    if not frame then
        return
    end
    local P = ns.ThemeUI.PALETTE
    local isCombat = (currentMode == "combat")
    local isCasual = not isCombat

    local pet = ns.Store.GetActivePet()
    local curPetId = pet and pet.id or nil
    if curPetId ~= previewLastPetId then
        previewLastPetId = curPetId
        previewAngleIdx = 1
        previewAnimFrame = 1
    end
    if not pet or pet.stage == "egg" then
        previewAngleIdx = 1
    end
    local casualEqId = pet and ns.Store.GetEquippedCosmetic(pet) or nil
    local casualCosDef = casualEqId and ns.Milestones.GetCosmeticDef(casualEqId) or nil
    local combatCosDef, combatLabel = resolveActiveCombatPreview(pet)
    local combatChoice = ns.Store.GetEquippedCombatCosmetic(pet)

    -- Refresh live preview stage
    if previewBgTex then
        local bgId = isCombat and "dungeon" or ((ns.ShellUI and ns.ShellUI.GetBackdrop and ns.ShellUI.GetBackdrop()) or "forest")
        local bTex, u1, u2, v1, v2 = ns.Assets.GetBackdropTexCoords(bgId)
        previewBgTex:SetTexture(bTex, "CLAMP", "CLAMP", "NEAREST")
        previewBgTex:SetTexCoord(u1, u2, v1, v2)
        if previewSkyRenderer then
            previewSkyRenderer:Apply(bgId)
        elseif previewBgTex.SetVertexColor then
            if (not isCombat) and ns.Environment then
                local r, g, b = ns.Environment.GetBackdropAtmosphere(bgId)
                previewBgTex:SetVertexColor(r, g, b, 1)
            else
                previewBgTex:SetVertexColor(1, 1, 1, 1)
            end
        end
    end

    renderPreviewSprite()

    if previewNameFS then
        if pet then
            local stageLabel = (pet.stage == "adult") and "Adult" or ((pet.stage == "baby") and "Baby" or "Egg")
            previewNameFS:SetText(pet.name .. " • " .. stageLabel)
        else
            previewNameFS:SetText("|cff9d8c78No Companion Adopted|r")
        end
    end

    -- Refresh Paperdoll Casual & Combat equipment sockets
    local function syncPaperdollSlot(slot, selected, cosDef, fallbackText)
        if not slot then return end
        if selected then
            slot.bg:SetColorTexture(P.cardActiveBg[1], P.cardActiveBg[2], P.cardActiveBg[3], P.cardActiveBg[4])
            slot.border:SetColorTexture(0.95, 0.80, 0.34, 1.0)
        else
            slot.bg:SetColorTexture(P.cardBg[1], P.cardBg[2], P.cardBg[3], P.cardBg[4])
            slot.border:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 0.88)
        end
        if cosDef then
            local msDef = ns.Milestones.GetByCosmetic(cosDef.id)
            local rar = getDefRarity(msDef)
            local cTex, u1, u2, v1, v2 = ns.Assets.GetCosmeticTexCoords(cosDef.id)
            if cTex then
                slot.icon:SetTexture(cTex, "CLAMP", "CLAMP", "NEAREST")
                slot.icon:SetTexCoord(u1, u2, v1, v2)
                slot.icon:Show()
            else
                slot.icon:Hide()
            end
            slot.sockBorder:SetColorTexture(rar.r, rar.g, rar.b, 0.96)
            slot.valFS:SetText("|c" .. rar.hex .. cosDef.name .. "|r")
        else
            slot.icon:Hide()
            slot.sockBorder:SetColorTexture(0.36, 0.28, 0.16, 0.85)
            slot.valFS:SetText(fallbackText)
        end
    end

    syncPaperdollSlot(casualSlot, isCasual, casualCosDef, "|cff888888Empty|r")
    local combatFallback = (combatChoice == "none") and "|cff888888None|r" or ("|cff6ee87a" .. combatLabel .. "|r")
    syncPaperdollSlot(combatSlot, isCombat, combatCosDef, combatFallback)

    -- Quick controls below sockets
    if removeCasualBtn then
        if isCasual then
            removeCasualBtn:Show()
            if casualEqId and removeCasualBtn.Enable then
                removeCasualBtn:Enable()
                removeCasualBtn:SetAlpha(1.0)
            elseif removeCasualBtn.Disable then
                removeCasualBtn:Disable()
                removeCasualBtn:SetAlpha(0.50)
            end
        else
            removeCasualBtn:Hide()
        end
    end
    if autoCombatBtn and noneCombatBtn then
        if isCombat then
            autoCombatBtn:Show()
            noneCombatBtn:Show()
            local autoLabel = (combatChoice == "auto") and "|cffffe270* Auto (Match Gear)|r" or "Auto (Match Gear)"
            if autoCombatBtn._txt then autoCombatBtn._txt:SetText(autoLabel) end
            local noneLabel = (combatChoice == "none") and "|cffffe270* None|r" or "None"
            if noneCombatBtn._txt then noneCombatBtn._txt:SetText(noneLabel) end
        else
            autoCombatBtn:Hide()
            noneCombatBtn:Hide()
        end
    end

    -- Right-pane Bag Inventory Grid (owned items only!)
    ownedList = buildOwnedBagList(currentMode)
    if sectionTitleFS then
        sectionTitleFS:SetText(isCombat and "Owned Gear — Combat" or "Owned Gear — Casual")
    end
    if ownedCountFS then
        ownedCountFS:SetText("|cffd6c8b0" .. tostring(#ownedList) .. " Owned|r")
    end

    for i = 1, BAG_SLOTS do
        local slot = bagSlots[i]
        local def = ownedList[i]
        if def and def.cosmetic then
            slot.def = def
            local rar = getDefRarity(def)
            local isWearing = false
            local isAutoActive = false
            if isCasual then
                isWearing = (casualEqId ~= nil and casualEqId == def.cosmetic.id)
            else
                if combatChoice == def.cosmetic.id then
                    isWearing = true
                elseif combatChoice == "auto" and combatCosDef and combatCosDef.id == def.cosmetic.id then
                    isAutoActive = true
                end
            end

            local cTex, u1, u2, v1, v2 = ns.Assets.GetCosmeticTexCoords(def.cosmetic.id)
            if cTex then
                slot.icon:SetTexture(cTex, "CLAMP", "CLAMP", "NEAREST")
                slot.icon:SetTexCoord(u1, u2, v1, v2)
                slot.icon:Show()
            else
                slot.icon:Hide()
            end

            if isWearing then
                slot.border:SetColorTexture(0.98, 0.84, 0.34, 1.0)
                slot.bg:SetColorTexture(P.cardActiveBg[1], P.cardActiveBg[2], P.cardActiveBg[3], P.cardActiveBg[4])
                slot.badgeFS:SetText("|cff6ee87aE|r")
            elseif isAutoActive then
                slot.border:SetColorTexture(0.42, 0.88, 0.50, 1.0)
                slot.bg:SetColorTexture(P.cardActiveBg[1], P.cardActiveBg[2], P.cardActiveBg[3], P.cardActiveBg[4])
                slot.badgeFS:SetText("|cff6ee87aA|r")
            else
                slot.border:SetColorTexture(rar.r, rar.g, rar.b, 0.95)
                slot.bg:SetColorTexture(0.11, 0.09, 0.075, 0.96)
                slot.badgeFS:SetText("")
            end
        else
            slot.def = nil
            slot.icon:Hide()
            slot.badgeFS:SetText("")
            slot.border:SetColorTexture(0.28, 0.22, 0.14, 0.65)
            slot.bg:SetColorTexture(0.07, 0.06, 0.05, 0.88)
        end
    end

    if emptyStateFS and browseMilestonesBtn then
        if #ownedList == 0 then
            emptyStateFS:Show()
            browseMilestonesBtn:Show()
        else
            emptyStateFS:Hide()
            browseMilestonesBtn:Hide()
        end
    end

    -- Refresh owned bag slot tooltip after clicking
    if GameTooltip and GameTooltip.IsShown and GameTooltip:IsShown() and GameTooltip.IsOwned then
        for i = 1, BAG_SLOTS do
            local slot = bagSlots[i]
            if slot and slot.btn and GameTooltip:IsOwned(slot.btn) then
                if slot.def then
                    showBagSlotTooltip(slot)
                else
                    GameTooltip:Hide()
                end
                break
            end
        end
    end
end

function WardrobeUI.Show()
    previewAngleIdx = 1
    previewAnimAccum = 0
    previewAnimFrame = 1
    if ns.HubUI then
        ns.HubUI.Show("wardrobe")
        return
    end
    WardrobeUI.Init()
    WardrobeUI.Refresh()
    if frame then
        frame:Show()
    end
end

function WardrobeUI.Hide()
    if ns.HubUI then
        ns.HubUI.Hide()
        return
    end
    if frame then
        frame:Hide()
    end
end

function WardrobeUI.Toggle()
    if ns.HubUI then
        ns.HubUI.Toggle("wardrobe")
        return
    end
    if WardrobeUI.IsShown() then
        WardrobeUI.Hide()
    else
        WardrobeUI.Show()
    end
end

---@return boolean
function WardrobeUI.IsShown()
    if ns.HubUI then
        return ns.HubUI.IsShown() and ns.HubUI.GetActiveTab() == "wardrobe"
    end
    return (frame and frame.IsShown and frame:IsShown()) and true or false
end
