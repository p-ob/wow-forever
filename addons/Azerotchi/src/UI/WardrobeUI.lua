---@type string, AzerotchiNS
local _, ns = ...

local C = ns.C
local STAGE = C.STAGE
local STAT = C.STAT

---@type AzerotchiWardrobeUIModule
---@diagnostic disable-next-line: missing-fields
local WardrobeUI = {}
ns.WardrobeUI = WardrobeUI

local BAG_COLS = 5
local BAG_ROWS = 5
local BAG_SLOTS = BAG_COLS * BAG_ROWS
local SLOT_SIZE = 54
local SLOT_GAP = 6
local RIGHT_X = 270
local RIGHT_W = 312
local GROWTH_BAR_MAX_W = RIGHT_W - 22
local GRID_Y = -50
local GRID_H = (BAG_ROWS * SLOT_SIZE) + ((BAG_ROWS - 1) * SLOT_GAP)

local ROTATION_ANGLES = { "front", "right", "back", "left" }
local PREVIEW_FRAME_SEC = 0.36
-- Rendered paperdoll preview sprite size; worn gear is projected from the 64px reference (#469)
local PREVIEW_SPRITE_PX = 96
---@type AzerotchiPaperdollPlacement
---@diagnostic disable-next-line: missing-fields
local previewPlacement = {}

local WELLNESS_BAR_DEFS = {
    { key = "fullness", label = "Fullness", icon = "snack", r = 0.95, g = 0.66, b = 0.26 },
    { key = "mood",     label = "Mood",     icon = "heart", r = 0.94, g = 0.42, b = 0.56 },
    { key = "energy",   label = "Energy",   icon = "zzz",   r = 0.36, g = 0.80, b = 0.96 },
}

local ADVENTURE_STAT_DEFS = {
    { key = STAT.QUESTS,    label = "Quests" },
    { key = STAT.DUNGEONS,  label = "Dungeons" },
    { key = STAT.FISH,      label = "Fish Caught" },
    { key = STAT.CAMPFIRES, label = "Campfires" },
    { key = STAT.SNACKS,    label = "Snacks Fed" },
    { key = STAT.BOOPS,     label = "Pets & Boops" },
    { key = STAT.CRAFTS,    label = "Items Crafted" },
    { key = STAT.GATHERS,   label = "Nodes Gathered" },
}

local frame = nil
local sectionTitleFS = nil
local wellnessTabBtn = nil
local bagTabBtn = nil

-- Left-pane Paperdoll preview & equipment slots
local previewStage = nil ---@type any
local previewBgTex = nil ---@type any
local previewSkyRenderer = nil ---@type AzerotchiSkyRendererInstance?
local previewPetTex = nil ---@type any
local previewCosTex = nil ---@type any
local previewNameFS = nil ---@type any
local previewMoodFS = nil ---@type any
local rotateLeftBtn = nil ---@type any
local rotateRightBtn = nil ---@type any
local previewAngleIdx = 1 ---@type integer
local previewAnimAccum = 0 ---@type number
local previewAnimFrame = 1 ---@type integer
local previewLastPetId = nil ---@type string?
local casualSlot = nil ---@type any
local combatSlot = nil ---@type any
local toyBoxCard = nil ---@type any
local toyBoxCountFS = nil ---@type any
local toyBoxSlots = {} ---@type table[]

-- Right-pane Sub-Tab 1: Wellness & Stats
local wellnessContainer = nil ---@type any
local needsMoodFS = nil ---@type any
local wellnessBars = {} ---@type table[]
local overlayIcons = {} ---@type { tex: any, id: AzerotchiOverlayId, flipX?: boolean }[]
local buffPill = nil ---@type any
local buffIconTex = nil ---@type any
local buffTextFS = nil ---@type any
local growthTitleFS = nil ---@type any
local growthPctFS = nil ---@type any
local growthBarFill = nil ---@type any
local growthLeftFS = nil ---@type any
local growthRightFS = nil ---@type any
local statValueFS = {} ---@type table<string, any>

-- Right-pane Sub-Tab 2: Scrollable Owned Gear Bag
local bagContainer = nil ---@type any
local bagSlots = {} ---@type table[]
local bagScrollBar = nil ---@type any
local bagUpdateThumb = nil ---@type (fun(total: integer, visibleRows: integer, offset: integer))?
local ownedCountFS = nil ---@type any
local autoCombatBtn = nil ---@type any
local noneCombatBtn = nil ---@type any
local emptyStateFS = nil ---@type any
local browseMilestonesBtn = nil ---@type any

local currentRightTab = "wellness" ---@type "wellness"|"bag"
local currentMode = "casual" ---@type "casual"|"combat"
local scrollRowOffset = 0 ---@type integer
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

---@param n? number
---@return string
local function formatNum(n)
    if ns.Milestones and ns.Milestones.FormatNumber then
        return ns.Milestones.FormatNumber(n or 0)
    end
    return tostring(math.floor(tonumber(n) or 0))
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

---@return integer
local function getTotalBagRows()
    if #ownedList == 0 then
        return 0
    end
    return math.ceil(#ownedList / BAG_COLS)
end

---@return integer
local function getMaxScrollRowOffset()
    return math.max(0, getTotalBagRows() - BAG_ROWS)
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
    local unlockText = "Unlocked by: " .. def.name
    if def.desc and def.desc ~= "" then
        unlockText = unlockText .. " — " .. def.desc
    end
    GameTooltip:AddLine(unlockText, 0.72, 0.82, 0.96, true)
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
        if mouseButton == "RightButton" then
            if ns.Sound then ns.Sound.Play("equip", { manual = true }) end
            onRightClick()
            WardrobeUI.Refresh()
            return
        end
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        currentRightTab = "bag"
        WardrobeUI.SetMode(mode)
    end)

    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        local pet = ns.Store.GetActivePet()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if mode == "casual" then
            GameTooltip:SetText("Casual Slot", 1, 0.88, 0.45)
            local eqId = pet and ns.Store.GetEquippedCosmetic(pet) or nil
            local msDef = eqId and ns.Milestones and ns.Milestones.GetByCosmetic and ns.Milestones.GetByCosmetic(eqId) or nil
            if msDef and msDef.cosmetic then
                local rar = getDefRarity(msDef)
                GameTooltip:AddLine("Equipped: |c" .. rar.hex .. msDef.cosmetic.name .. "|r", 1, 1, 1, true)
                local unlockText = "Unlocked by: " .. msDef.name
                if msDef.desc and msDef.desc ~= "" then
                    unlockText = unlockText .. " — " .. msDef.desc
                end
                GameTooltip:AddLine(unlockText, 0.72, 0.82, 0.96, true)
            end
            GameTooltip:AddLine("Right-click to unequip.", 0.85, 0.85, 0.85, true)
        else
            GameTooltip:SetText("Combat Slot", 1, 0.88, 0.45)
            local cosDef = resolveActiveCombatPreview(pet)
            local msDef = cosDef and ns.Milestones and ns.Milestones.GetByCosmetic and ns.Milestones.GetByCosmetic(cosDef.id) or nil
            if msDef and msDef.cosmetic then
                local rar = getDefRarity(msDef)
                GameTooltip:AddLine("Active: |c" .. rar.hex .. msDef.cosmetic.name .. "|r", 1, 1, 1, true)
                local unlockText = "Unlocked by: " .. msDef.name
                if msDef.desc and msDef.desc ~= "" then
                    unlockText = unlockText .. " — " .. msDef.desc
                end
                GameTooltip:AddLine(unlockText, 0.72, 0.82, 0.96, true)
            end
            GameTooltip:AddLine("Right-click to reset to Auto.", 0.85, 0.85, 0.85, true)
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
---@param x number
---@param y number
local function createToyBoxCard(parent, x, y)
    local card = CreateFrame("Frame", nil, parent)
    card:SetSize(234, 54)
    card:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    ns.ThemeUI.ApplyCardChrome(card, false)

    local hdrFS = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hdrFS:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -5)
    hdrFS:SetJustifyH("LEFT")
    hdrFS:SetText("Toy Box")

    local cntFS = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cntFS:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, -5)
    cntFS:SetJustifyH("RIGHT")
    cntFS:SetText("0 / 6")

    local catalog = (ns.Assets and ns.Assets.TOY_CATALOG) or {}
    local slots = {}
    local sockSize = 28
    local gap = 10
    local startX = 8
    for i = 1, #catalog do
        local toyDef = catalog[i]
        local btn = CreateFrame("Button", nil, card)
        btn:SetSize(sockSize, sockSize)
        btn:SetPoint("TOPLEFT", card, "TOPLEFT", startX + (i - 1) * (sockSize + gap), -20)

        local sockBorder = btn:CreateTexture(nil, "BORDER")
        sockBorder:SetAllPoints(btn)
        sockBorder:SetColorTexture(0.36, 0.28, 0.16, 0.85)

        local sockBg = btn:CreateTexture(nil, "ARTWORK")
        sockBg:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
        sockBg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
        sockBg:SetColorTexture(0.07, 0.06, 0.05, 0.96)

        local hl = btn:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(sockBg)
        hl:SetColorTexture(0.96, 0.80, 0.38, 0.18)

        local icon = btn:CreateTexture(nil, "OVERLAY")
        icon:SetSize(22, 22)
        icon:SetPoint("CENTER", btn, "CENTER", 0, 0)

        local slotEntry = {
            btn = btn,
            border = sockBorder,
            bg = sockBg,
            icon = icon,
            toyDef = toyDef,
        }

        btn:SetScript("OnClick", function()
            local msDef = ns.Milestones and ns.Milestones.GetByToy and ns.Milestones.GetByToy(toyDef.id) or nil
            if msDef and ns.MilestonesUI and ns.MilestonesUI.FocusMilestone then
                if ns.Sound then ns.Sound.Play("button", { manual = true }) end
                ns.MilestonesUI.FocusMilestone(msDef.id)
            end
        end)
        btn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            local unlocked = ns.Store and ns.Store.IsToyUnlocked and ns.Store.IsToyUnlocked(toyDef.id) or false
            local msDef = ns.Milestones and ns.Milestones.GetByToy and ns.Milestones.GetByToy(toyDef.id) or nil
            local rar = getDefRarity(msDef)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if unlocked then
                GameTooltip:SetText(toyDef.name, rar.r, rar.g, rar.b)
                local where = toyDef.roamAllowed and "Shell & Perches" or "Shell Diorama"
                GameTooltip:AddLine(rar.name .. " Companion Toy • " .. where, 0.85, 0.78, 0.58, true)
                GameTooltip:AddLine(toyDef.desc, 0.92, 0.90, 0.86, true)
                if msDef then
                    local unlockText = "Unlocked by: " .. msDef.name
                    if msDef.desc and msDef.desc ~= "" then
                        unlockText = unlockText .. " — " .. msDef.desc
                    end
                    GameTooltip:AddLine(unlockText, 0.72, 0.82, 0.96, true)
                end
                GameTooltip:AddLine("Your companion plays with unlocked toys on its own and during visits.", 0.48, 0.90, 0.56, true)
            else
                GameTooltip:SetText(toyDef.name .. " (Locked)", 0.72, 0.68, 0.64)
                GameTooltip:AddLine(rar.name .. " Companion Toy", 0.78, 0.72, 0.60, true)
                GameTooltip:AddLine(toyDef.desc, 0.76, 0.74, 0.70, true)
                if msDef then
                    GameTooltip:AddLine("Unlock: " .. msDef.name .. " — " .. (msDef.desc or ""), 0.96, 0.84, 0.52, true)
                end
                GameTooltip:AddLine("Click to view in Milestones", 0.40, 0.85, 0.94, true)
            end
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)

        slots[i] = slotEntry
    end

    return card, cntFS, slots
end

---@param parent any
---@param iconId AzerotchiOverlayId
---@param tipTitle string
---@param onClick fun()
---@return any
local function createSubTabButton(parent, iconId, tipTitle, onClick)
    local P = ns.ThemeUI.PALETTE
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(28, 28)

    local border = btn:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints(btn)
    border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.92)

    local bg = btn:CreateTexture(nil, "BORDER")
    bg:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    bg:SetColorTexture(P.tabInactiveBg[1], P.tabInactiveBg[2], P.tabInactiveBg[3], P.tabInactiveBg[4])

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(bg)
    hl:SetColorTexture(0.96, 0.80, 0.38, 0.22)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
    local tex, u1, u2, v1, v2, oFilter = ns.Assets.GetOverlayTexCoords(iconId)
    if tex then
        icon:SetTexture(tex, "CLAMP", "CLAMP", oFilter or "NEAREST")
        icon:SetTexCoord(u1, u2, v1, v2)
    end
    overlayIcons[#overlayIcons + 1] = { tex = icon, id = iconId }

    btn._border = border
    btn._bg = bg
    btn._icon = icon
    btn.SetTabActive = function(self, active)
        if active then
            self._border:SetColorTexture(0.95, 0.80, 0.34, 1.0)
            self._bg:SetColorTexture(P.tabActiveBg[1], P.tabActiveBg[2], P.tabActiveBg[3], P.tabActiveBg[4])
            if self._icon and self._icon.SetAlpha then self._icon:SetAlpha(1.0) end
        else
            self._border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.90)
            self._bg:SetColorTexture(P.tabInactiveBg[1], P.tabInactiveBg[2], P.tabInactiveBg[3], P.tabInactiveBg[4])
            if self._icon and self._icon.SetAlpha then self._icon:SetAlpha(0.62) end
        end
    end

    btn:SetScript("OnClick", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        onClick()
    end)
    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(tipTitle, 1, 0.88, 0.45)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    return btn
end

---@param parent any
---@param index integer
local function createBagSlot(parent, index)
    local col = (index - 1) % BAG_COLS
    local row = math.floor((index - 1) / BAG_COLS)
    local x = col * (SLOT_SIZE + SLOT_GAP)
    local y = -row * (SLOT_SIZE + SLOT_GAP)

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
        if ns.Sound then ns.Sound.Play("equip", { manual = true }) end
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

---@param parent any
local function buildWellnessPane(parent)
    local host = CreateFrame("Frame", nil, parent)
    host:SetSize(RIGHT_W, 354)
    host:SetPoint("TOPLEFT", parent, "TOPLEFT", RIGHT_X, GRID_Y)

    -- 1. Current Needs & Active Buff card
    local needsCard = CreateFrame("Frame", nil, host)
    needsCard:SetSize(RIGHT_W, 128)
    needsCard:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    ns.ThemeUI.ApplyCardChrome(needsCard, false)

    local needsHdr = needsCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    needsHdr:SetPoint("TOPLEFT", needsCard, "TOPLEFT", 10, -8)
    needsHdr:SetText("Current Needs")

    needsMoodFS = needsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    needsMoodFS:SetPoint("TOPRIGHT", needsCard, "TOPRIGHT", -10, -8)
    needsMoodFS:SetJustifyH("RIGHT")
    needsMoodFS:SetText("")

    wellnessBars = {}
    local barTrackW = RIGHT_W - 124
    for i = 1, #WELLNESS_BAR_DEFS do
        local def = WELLNESS_BAR_DEFS[i]
        local rowY = -28 - (i - 1) * 22

        local ic = needsCard:CreateTexture(nil, "ARTWORK")
        ic:SetSize(15, 15)
        ic:SetPoint("TOPLEFT", needsCard, "TOPLEFT", 10, rowY)
        local oTex, u1, u2, v1, v2, oFilter = ns.Assets.GetOverlayTexCoords(def.icon)
        if oTex then
            ic:SetTexture(oTex, "CLAMP", "CLAMP", oFilter or "NEAREST")
            ic:SetTexCoord(u1, u2, v1, v2)
        end
        overlayIcons[#overlayIcons + 1] = { tex = ic, id = def.icon }

        local lbl = needsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lbl:SetPoint("LEFT", ic, "RIGHT", 6, 0)
        lbl:SetJustifyH("LEFT")
        lbl:SetText(def.label)

        local bBorder = needsCard:CreateTexture(nil, "BACKGROUND")
        bBorder:SetSize(barTrackW, 11)
        bBorder:SetPoint("LEFT", ic, "RIGHT", 62, 0)
        bBorder:SetColorTexture(0.46, 0.34, 0.16, 0.94)

        local bBg = needsCard:CreateTexture(nil, "BORDER")
        bBg:SetPoint("TOPLEFT", bBorder, "TOPLEFT", 1, -1)
        bBg:SetPoint("BOTTOMRIGHT", bBorder, "BOTTOMRIGHT", -1, 1)
        bBg:SetColorTexture(0.06, 0.05, 0.04, 0.96)

        local bFill = needsCard:CreateTexture(nil, "ARTWORK")
        bFill:SetPoint("TOPLEFT", bBg, "TOPLEFT", 0, 0)
        bFill:SetPoint("BOTTOMLEFT", bBg, "BOTTOMLEFT", 0, 0)
        bFill:SetWidth(barTrackW - 2)
        bFill:SetColorTexture(def.r, def.g, def.b, 0.95)

        local bSheen = needsCard:CreateTexture(nil, "OVERLAY")
        bSheen:SetPoint("TOPLEFT", bFill, "TOPLEFT", 0, 0)
        bSheen:SetPoint("TOPRIGHT", bFill, "TOPRIGHT", 0, 0)
        bSheen:SetHeight(2)
        bSheen:SetColorTexture(1, 1, 1, 0.22)

        local pctFS = needsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        pctFS:SetPoint("TOPRIGHT", needsCard, "TOPRIGHT", -10, rowY - 1)
        pctFS:SetJustifyH("RIGHT")
        pctFS:SetText("100%")

        wellnessBars[i] = {
            def = def,
            fill = bFill,
            pctFS = pctFS,
            maxW = barTrackW - 2,
        }
    end

    buffPill = CreateFrame("Frame", nil, needsCard)
    buffPill:SetSize(RIGHT_W - 20, 22)
    buffPill:SetPoint("BOTTOMLEFT", needsCard, "BOTTOMLEFT", 10, 8)
    local buffBorder = buffPill:CreateTexture(nil, "BACKGROUND")
    buffBorder:SetAllPoints(buffPill)
    buffBorder:SetColorTexture(0.76, 0.50, 0.18, 0.55)
    local buffBg = buffPill:CreateTexture(nil, "BORDER")
    buffBg:SetPoint("TOPLEFT", buffPill, "TOPLEFT", 1, -1)
    buffBg:SetPoint("BOTTOMRIGHT", buffPill, "BOTTOMRIGHT", -1, 1)
    buffBg:SetColorTexture(0.18, 0.12, 0.06, 0.86)

    buffIconTex = buffPill:CreateTexture(nil, "ARTWORK")
    buffIconTex:SetSize(13, 13)
    buffIconTex:SetPoint("LEFT", buffPill, "LEFT", 6, 0)

    buffTextFS = buffPill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    buffTextFS:SetPoint("LEFT", buffIconTex, "RIGHT", 6, 0)
    buffTextFS:SetPoint("RIGHT", buffPill, "RIGHT", -6, 0)
    buffTextFS:SetJustifyH("LEFT")
    buffTextFS:SetText("")
    buffPill:Hide()

    -- 2. Growth Progress card
    local growthCard = CreateFrame("Frame", nil, host)
    growthCard:SetSize(RIGHT_W, 60)
    growthCard:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -138)
    growthCard:EnableMouse(true)
    ns.ThemeUI.ApplyCardChrome(growthCard, false)
    growthCard:SetScript("OnEnter", function(self)
        local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
        if not GameTooltip or not pet or not ns.Sim then
            return
        end
        local hasAffinity = ns.Sim.HasRacialAffinity and ns.Sim.HasRacialAffinity(pet) or false
        local now = ns.Store.Now()
        local hasCamp = ns.Sim.IsIncubating(pet, now) or ns.Sim.IsCampfireRested(pet, now)
        if not hasAffinity and not hasCamp then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Growth XP Bonuses", 1, 0.88, 0.45)
        if hasAffinity then
            GameTooltip:AddLine("Racial Affinity: +20% Growth XP (1.2x)", 0.58, 0.90, 0.62, true)
        end
        if ns.Sim.IsIncubating(pet, now) then
            GameTooltip:AddLine("Toasty Egg: 2.0x Incubation XP", 1, 0.72, 0.25, true)
        elseif ns.Sim.IsCampfireRested(pet, now) then
            GameTooltip:AddLine("Campfire Rested: 2.0x Growth XP", 1, 0.72, 0.25, true)
        end
        local mult = ns.Sim.GetGrowthXPMultiplier(pet, now)
        GameTooltip:AddLine(string.format("Total Multiplier: %.1fx Growth XP", mult), 0.90, 0.93, 0.98, true)
        GameTooltip:Show()
    end)
    growthCard:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    growthTitleFS = growthCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    growthTitleFS:SetPoint("TOPLEFT", growthCard, "TOPLEFT", 10, -8)
    growthTitleFS:SetText("Growth")
    parent._growthCard = growthCard
    parent._growthTitleFS = growthTitleFS

    growthPctFS = growthCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    growthPctFS:SetPoint("TOPRIGHT", growthCard, "TOPRIGHT", -10, -8)
    growthPctFS:SetJustifyH("RIGHT")
    growthPctFS:SetText("")

    local xpBorder = growthCard:CreateTexture(nil, "BACKGROUND")
    xpBorder:SetSize(RIGHT_W - 20, 10)
    xpBorder:SetPoint("TOPLEFT", growthCard, "TOPLEFT", 10, -26)
    xpBorder:SetColorTexture(0.46, 0.34, 0.16, 0.94)

    local xpBg = growthCard:CreateTexture(nil, "BORDER")
    xpBg:SetPoint("TOPLEFT", xpBorder, "TOPLEFT", 1, -1)
    xpBg:SetPoint("BOTTOMRIGHT", xpBorder, "BOTTOMRIGHT", -1, 1)
    xpBg:SetColorTexture(0.06, 0.05, 0.04, 0.96)

    growthBarFill = growthCard:CreateTexture(nil, "ARTWORK")
    growthBarFill:SetPoint("TOPLEFT", xpBg, "TOPLEFT", 0, 0)
    growthBarFill:SetPoint("BOTTOMLEFT", xpBg, "BOTTOMLEFT", 0, 0)
    growthBarFill:SetWidth(2)
    growthBarFill:SetColorTexture(0.42, 0.83, 0.98, 0.95)

    growthLeftFS = growthCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    growthLeftFS:SetPoint("BOTTOMLEFT", growthCard, "BOTTOMLEFT", 10, 7)
    growthLeftFS:SetJustifyH("LEFT")
    growthLeftFS:SetText("")

    growthRightFS = growthCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    growthRightFS:SetPoint("BOTTOMRIGHT", growthCard, "BOTTOMRIGHT", -10, 7)
    growthRightFS:SetJustifyH("RIGHT")
    growthRightFS:SetText("")

    -- 3. Adventure Summary card
    local statsCard = CreateFrame("Frame", nil, host)
    statsCard:SetSize(RIGHT_W, 144)
    statsCard:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -208)
    ns.ThemeUI.ApplyCardChrome(statsCard, false)

    local statsHdr = statsCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    statsHdr:SetPoint("TOPLEFT", statsCard, "TOPLEFT", 10, -8)
    statsHdr:SetText("Adventure Summary")

    local lifetimeFS = statsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lifetimeFS:SetPoint("TOPRIGHT", statsCard, "TOPRIGHT", -10, -8)
    lifetimeFS:SetJustifyH("RIGHT")
    lifetimeFS:SetText("|cff9d8c78Lifetime|r")

    statValueFS = {}
    local colW = 138
    for i = 1, #ADVENTURE_STAT_DEFS do
        local sd = ADVENTURE_STAT_DEFS[i]
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        local sx = 10 + col * (colW + 16)
        local sy = -30 - row * 26

        local sLbl = statsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sLbl:SetPoint("TOPLEFT", statsCard, "TOPLEFT", sx, sy)
        sLbl:SetJustifyH("LEFT")
        sLbl:SetText("|cffc7b89e" .. sd.label .. "|r")

        local sVal = statsCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        sVal:SetPoint("TOPRIGHT", statsCard, "TOPLEFT", sx + colW, sy)
        sVal:SetJustifyH("RIGHT")
        sVal:SetText("0")

        local sep = statsCard:CreateTexture(nil, "ARTWORK")
        sep:SetSize(colW, 1)
        sep:SetPoint("TOPLEFT", statsCard, "TOPLEFT", sx, sy - 16)
        sep:SetColorTexture(0.43, 0.32, 0.15, 0.26)

        statValueFS[sd.key] = sVal
    end

    return host
end

---@param parent any
local function buildBagPane(parent)
    local host = CreateFrame("Frame", nil, parent)
    host:SetSize(RIGHT_W, 354)
    host:SetPoint("TOPLEFT", parent, "TOPLEFT", RIGHT_X, GRID_Y)
    host:EnableMouse(true)
    if host.EnableMouseWheel then
        host:EnableMouseWheel(true)
        host:SetScript("OnMouseWheel", function(_, delta)
            if delta > 0 then
                WardrobeUI.SetScrollOffset(scrollRowOffset - 1)
            elseif delta < 0 then
                WardrobeUI.SetScrollOffset(scrollRowOffset + 1)
            end
        end)
    end

    bagSlots = {}
    for i = 1, BAG_SLOTS do
        bagSlots[i] = createBagSlot(host, i)
    end

    local sb, _, updateThumb = ns.ThemeUI.CreateScrollbar(host, {
        width = 12,
        height = GRID_H,
        getOffset = function() return scrollRowOffset end,
        setOffset = function(v) WardrobeUI.SetScrollOffset(v) end,
        getMaxOffset = getMaxScrollRowOffset,
    })
    sb:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
    bagScrollBar = sb
    bagUpdateThumb = updateThumb

    ownedCountFS = host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ownedCountFS:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -(GRID_H + 12))
    ownedCountFS:SetJustifyH("LEFT")
    ownedCountFS:SetText("0 Owned")

    autoCombatBtn = ns.ThemeUI.CreateButton(host, 138, 22, "* Auto (Match Gear)", "primary", function()
        local pet = ns.Store.GetActivePet()
        if not pet then return end
        if ns.Sound then ns.Sound.Play("equip", { manual = true }) end
        ns.Store.SetEquippedCombatCosmetic("auto", pet)
        WardrobeUI.Refresh()
    end)
    autoCombatBtn:SetPoint("TOPRIGHT", host, "TOPRIGHT", -76, -(GRID_H + 6))
    autoCombatBtn:Hide()

    noneCombatBtn = ns.ThemeUI.CreateButton(host, 70, 22, "None", "default", function()
        local pet = ns.Store.GetActivePet()
        if not pet then return end
        if ns.Sound then ns.Sound.Play("equip", { manual = true }) end
        ns.Store.SetEquippedCombatCosmetic("none", pet)
        WardrobeUI.Refresh()
    end)
    noneCombatBtn:SetPoint("LEFT", autoCombatBtn, "RIGHT", 6, 0)
    noneCombatBtn:Hide()

    emptyStateFS = host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyStateFS:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -(GRID_H + 36))
    emptyStateFS:SetJustifyH("LEFT")
    emptyStateFS:SetText("|cff9d8c78No gear unlocked yet.|r")
    emptyStateFS:Hide()

    browseMilestonesBtn = ns.ThemeUI.CreateButton(host, 134, 22, "Browse Milestones", "default", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        if ns.HubUI then
            ns.HubUI.SetActiveTab("milestones")
        elseif ns.MilestonesUI then
            ns.MilestonesUI.Show()
        end
    end)
    browseMilestonesBtn:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, -(GRID_H + 32))
    browseMilestonesBtn:Hide()

    return host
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
    stageFrame:SetSize(234, 226)
    stageFrame:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    stageFrame:SetScript("OnClick", function()
        local pet = ns.Store.GetActivePet()
        if pet and pet.stage ~= STAGE.EGG then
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
        previewSkyRenderer = ns.SkyRenderer.Create(stageFrame, previewBgTex, 230, 222)
    end

    previewPetTex = stageFrame:CreateTexture(nil, "ARTWORK")
    previewPetTex:SetSize(PREVIEW_SPRITE_PX, PREVIEW_SPRITE_PX)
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
    previewNameFS:SetPoint("RIGHT", plateBg, "RIGHT", -60, 0)
    previewNameFS:SetJustifyH("LEFT")
    if previewNameFS.SetWordWrap then
        previewNameFS:SetWordWrap(false)
    end
    previewNameFS:SetText("No Companion")

    previewMoodFS = stageFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    previewMoodFS:SetPoint("RIGHT", plateBg, "RIGHT", -8, 0)
    previewMoodFS:SetJustifyH("RIGHT")
    previewMoodFS:SetText("")

    local function createRotateButton(flipX, delta)
        local btn = ns.ThemeUI.CreateButton(stageFrame, 22, 22, "", "default", function()
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            WardrobeUI.RotatePreview(delta)
        end)
        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetSize(16, 16)
        icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
        local oTex, u1, u2, v1, v2, oFilter = ns.Assets.GetOverlayTexCoords("rotate_arrow", flipX)
        if oTex then
            icon:SetTexture(oTex, "CLAMP", "CLAMP", oFilter or "NEAREST")
            icon:SetTexCoord(u1, u2, v1, v2)
        end
        overlayIcons[#overlayIcons + 1] = { tex = icon, id = "rotate_arrow", flipX = flipX }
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

    -- Clickable Paperdoll Equipment Slots (Casual & Combat) + Passive Toy Box Showcase (#324)
    casualSlot = createPaperdollSlot(f, 12, -244, "Casual Slot", "casual", function()
        local pet = ns.Store.GetActivePet()
        if pet then ns.Store.SetEquippedCosmetic(nil, pet) end
    end)
    combatSlot = createPaperdollSlot(f, 12, -296, "Combat Slot", "combat", function()
        local pet = ns.Store.GetActivePet()
        if pet then ns.Store.SetEquippedCombatCosmetic("auto", pet) end
    end)
    toyBoxCard, toyBoxCountFS, toyBoxSlots = createToyBoxCard(f, 12, -348)
    f._casualSlot = casualSlot
    f._combatSlot = combatSlot
    f._casualIconBtn = casualSlot.btn
    f._combatIconBtn = combatSlot.btn
    f._toyBoxCard = toyBoxCard
    f._toyBoxCountFS = toyBoxCountFS
    f._toyBoxSlots = toyBoxSlots

    -- ===== RIGHT PANE HEADER + ICON SUB-TABS =====
    sectionTitleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    sectionTitleFS:SetPoint("TOPLEFT", f, "TOPLEFT", RIGHT_X, -15)
    sectionTitleFS:SetText("Wellness & Status")

    bagTabBtn = createSubTabButton(f, "gear_tank", "Owned Gear", function()
        WardrobeUI.SetRightTab("bag")
    end)
    bagTabBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -8)

    wellnessTabBtn = createSubTabButton(f, "heart", "Wellness & Status", function()
        WardrobeUI.SetRightTab("wellness")
    end)
    wellnessTabBtn:SetPoint("RIGHT", bagTabBtn, "LEFT", -6, 0)

    local subDivider = f:CreateTexture(nil, "ARTWORK")
    subDivider:SetSize(RIGHT_W, 1)
    subDivider:SetPoint("TOPLEFT", f, "TOPLEFT", RIGHT_X, -42)
    subDivider:SetColorTexture(0.46, 0.34, 0.16, 0.72)

    f._wellnessTabBtn = wellnessTabBtn
    f._bagTabBtn = bagTabBtn

    wellnessContainer = buildWellnessPane(f)
    bagContainer = buildBagPane(f)
    f._wellnessContainer = wellnessContainer
    f._bagContainer = bagContainer
    f._growthPctFS = growthPctFS
    f._growthLeftFS = growthLeftFS
    f._growthRightFS = growthRightFS
    f._bagSlots = bagSlots
    f._bagScrollBar = bagScrollBar
    f._wellnessBars = wellnessBars
    f._buffPill = buffPill
    f._buffTextFS = buffTextFS
    f._statValueFS = statValueFS
    f._autoCombatBtn = autoCombatBtn
    f._noneCombatBtn = noneCombatBtn

    local skyTintAccum = 0
    local statusRefreshAccum = 0
    local hadTimedStatus = false
    local displayedPreviewBg = nil
    local function syncPreviewBackdrop(bgId)
        if previewBgTex and bgId ~= displayedPreviewBg then
            displayedPreviewBg = bgId
            local bTex, u1, u2, v1, v2, bFilter = ns.Assets.GetBackdropTexCoords(bgId)
            previewBgTex:SetTexture(bTex, "CLAMP", "CLAMP", bFilter or "NEAREST")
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

    local lastTimedKey = nil
    f:SetScript("OnUpdate", function(_, dt)
        local step = dt or 0
        if f:IsShown() then
            local isCombat = (currentMode == "combat")
            local bgId = isCombat and "dungeon" or ((ns.ShellUI and ns.ShellUI.GetBackdrop and ns.ShellUI.GetBackdrop()) or "forest")
            syncPreviewBackdrop(bgId)
            if previewSkyRenderer then
                previewSkyRenderer:Step(step, bgId)
            else
                skyTintAccum = skyTintAccum + step
                if skyTintAccum >= 0.25 then
                    skyTintAccum = 0
                    applyPreviewBackdropTint()
                end
            end
            WardrobeUI.StepPreview(step)
            statusRefreshAccum = statusRefreshAccum + step
            if statusRefreshAccum >= 1.0 then
                statusRefreshAccum = 0
                local activePet = ns.Store.GetActivePet()
                local now = ns.Store.Now()
                local isAnnoyed = activePet ~= nil and ns.Sim.IsAnnoyed(activePet, now)
                local restedMin = (activePet ~= nil and ns.Sim.IsCampfireRested(activePet, now))
                    and math.ceil(math.max(0, (activePet.campfireRestedUntil or 0) - now) / 60)
                    or 0
                local incubMin = (activePet ~= nil and ns.Sim.IsIncubating(activePet, now))
                    and math.ceil(math.max(0, (activePet.warmedUntil or 0) - now) / 60)
                    or 0
                local timedKey = (isAnnoyed and 1 or 0) + restedMin * 2 + incubMin * 256
                local hasTimed = isAnnoyed or restedMin > 0 or incubMin > 0
                if isAnnoyed or (lastTimedKey ~= nil and timedKey ~= lastTimedKey) or (not hasTimed and hadTimedStatus) then
                    hadTimedStatus = hasTimed
                    lastTimedKey = timedKey
                    WardrobeUI.Refresh()
                else
                    hadTimedStatus = hasTimed
                    lastTimedKey = timedKey
                end
            end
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
    if not pet or pet.stage == STAGE.EGG then
        previewAngleIdx = 1
        return
    end
    local step = delta or 1
    local count = #ROTATION_ANGLES
    previewAngleIdx = ((previewAngleIdx - 1 + step) % count) + 1
    WardrobeUI.Refresh()
end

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
        if pet.stage == STAGE.EGG then
            local eTex, u1, u2, v1, v2, eFilter = ns.Assets.GetEggTexCoords(pet.species, previewAnimFrame)
            previewPetTex:SetTexture(eTex, "CLAMP", "CLAMP", eFilter or "NEAREST")
            previewPetTex:SetTexCoord(u1, u2, v1, v2)
        else
            local sp = (pet.species == "mystery") and "gryphon" or pet.species
            ---@cast sp AzerotchiSpeciesId
            local st = (pet.stage == STAGE.ADULT) and "adult" or "baby"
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
            local pTex, u1, u2, v1, v2, pFilter = ns.Assets.GetPetTexCoords(sp, st, animRow, previewAnimFrame, flipX)
            previewPetTex:SetTexture(pTex, "CLAMP", "CLAMP", pFilter or "NEAREST")
            previewPetTex:SetTexCoord(u1, u2, v1, v2)
        end
        previewPetTex:Show()
    else
        local eTex, u1, u2, v1, v2, eFilter = ns.Assets.GetEggTexCoords("mystery", previewAnimFrame)
        previewPetTex:SetTexture(eTex, "CLAMP", "CLAMP", eFilter or "NEAREST")
        previewPetTex:SetTexCoord(u1, u2, v1, v2)
        previewPetTex:Show()
    end

    local canRotate = (pet ~= nil and pet.stage ~= STAGE.EGG)
    if rotateLeftBtn then
        if canRotate then rotateLeftBtn:Show() else rotateLeftBtn:Hide() end
    end
    if rotateRightBtn then
        if canRotate then rotateRightBtn:Show() else rotateRightBtn:Hide() end
    end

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
        if pet and pet.stage ~= STAGE.EGG and activeCos then
            ---@type "front"|"side"|"back"
            local cosView = "front"
            local cosFlip = false
            if angle == "right" then
                cosView = "side"
                cosFlip = false
            elseif angle == "left" then
                cosView = "side"
                cosFlip = true
            elseif angle == "back" then
                cosView = "back"
                cosFlip = false
            end
            local cTex, u1, u2, v1, v2, cFilter = ns.Assets.GetCosmeticTexCoords(activeCos.id, cosView, cosFlip)
            if cTex then
                local sp = (pet.species == "mystery") and "gryphon" or pet.species
                ---@cast sp AzerotchiSpeciesId
                ---@type AzerotchiAnimRow
                local previewAnimRow = (angle == "right" or angle == "left") and "walk_side" or ((angle == "back") and "idle_back" or "idle")
                local rDef = activeCos.combatReaction and ns.Assets.REACTIONS and ns.Assets.REACTIONS[activeCos.combatReaction] or nil
                -- Unified paperdoll layout projected linearly onto the 96px preview (#469)
                local placed
                if rDef then
                    placed = ns.Paperdoll.PlaceWornOverlay(rDef, rDef.overlay, sp, pet.stage, previewAnimRow, previewAnimFrame, cosFlip, previewPlacement)
                else
                    placed = ns.Paperdoll.PlaceCosmetic(activeCos, sp, pet.stage, previewAnimRow, previewAnimFrame, cosFlip, cosView == "side", previewPlacement)
                end
                ns.Paperdoll.Apply(previewCosTex, previewPetTex, PREVIEW_SPRITE_PX, placed, 0, 0, 32)
                previewCosTex:SetTexture(cTex, "CLAMP", "CLAMP", cFilter or "LINEAR")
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

---@param tab "wellness"|"bag"
function WardrobeUI.SetRightTab(tab)
    currentRightTab = (tab == "bag") and "bag" or "wellness"
    WardrobeUI.Refresh()
end

---@return "wellness"|"bag"
function WardrobeUI.GetRightTab()
    return currentRightTab
end

---@param mode "casual"|"combat"
function WardrobeUI.SetMode(mode)
    local nextMode = (mode == "combat") and "combat" or "casual"
    if nextMode ~= currentMode then
        scrollRowOffset = 0
    end
    currentMode = nextMode
    WardrobeUI.Refresh()
end

---@return "casual"|"combat"
function WardrobeUI.GetMode()
    return currentMode
end

---@param offset integer
function WardrobeUI.SetScrollOffset(offset)
    local maxOff = getMaxScrollRowOffset()
    local nextOff = math.floor(tonumber(offset) or 0)
    if nextOff < 0 then
        nextOff = 0
    elseif nextOff > maxOff then
        nextOff = maxOff
    end
    scrollRowOffset = nextOff
    WardrobeUI.Refresh()
end

---@return integer
function WardrobeUI.GetScrollOffset()
    return scrollRowOffset
end

---@param _page integer
function WardrobeUI.SetPage(_page)
    WardrobeUI.Refresh()
end

---@return integer
function WardrobeUI.GetPage()
    return 1
end

---@param pet? AzerotchiPet
local function refreshWellnessPane(pet)
    local now = ns.Store.Now()
    if not pet then
        if needsMoodFS then needsMoodFS:SetText("|cff888888No Companion|r") end
        for i = 1, #wellnessBars do
            local wb = wellnessBars[i]
            wb.fill:SetWidth(1)
            wb.fill:SetColorTexture(0.25, 0.28, 0.36, 0.6)
            wb.pctFS:SetText("—")
        end
        if buffPill then buffPill:Hide() end
        if growthTitleFS then growthTitleFS:SetText("Growth") end
        if growthPctFS then growthPctFS:SetText("") end
        if growthBarFill then growthBarFill:SetWidth(1) end
        if growthLeftFS then growthLeftFS:SetText("") end
        if growthRightFS then growthRightFS:SetText("") end
        for i = 1, #ADVENTURE_STAT_DEFS do
            local fs = statValueFS[ADVENTURE_STAT_DEFS[i].key]
            if fs then fs:SetText("0") end
        end
        return
    end

    local isEgg = (pet.stage == STAGE.EGG)
    if needsMoodFS then
        if isEgg then
            needsMoodFS:SetText("|cff8ecae6Egg|r")
        else
            local mood = ns.Sim.GetMoodState(pet)
            local moodCap = string.upper(string.sub(mood, 1, 1)) .. string.sub(mood, 2)
            local minNeed = math.min(pet.fullness or 100, pet.mood or 100, pet.energy or 100)
            local colorHex = (pet.isGrumpy or minNeed <= 25) and "fff25a5a" or (minNeed <= 55 and "fff5c84c" or "ff6ee87a")
            needsMoodFS:SetText("|c" .. colorHex .. moodCap .. "|r")
        end
    end

    for i = 1, #wellnessBars do
        local wb = wellnessBars[i]
        local def = wb.def
        local val = isEgg and 100 or math.floor(ns.Sim.Clamp(pet[def.key] or 0, 0, 100) + 0.5)
        if isEgg then
            wb.fill:SetWidth(math.max(2, wb.maxW))
            wb.fill:SetColorTexture(0.38, 0.56, 0.68, 0.55)
            wb.pctFS:SetText("|cff9d8c78—|r")
        else
            wb.fill:SetWidth(math.max(2, math.floor(wb.maxW * (val / 100))))
            if val <= 25 then
                wb.fill:SetColorTexture(0.95, 0.32, 0.34, 0.96)
            else
                wb.fill:SetColorTexture(def.r, def.g, def.b, 0.96)
            end
            wb.pctFS:SetText(tostring(val) .. "%")
        end
    end

    -- Active Buffs / Status pill (collect all coexisting states so care-blocking states are never hidden)
    if buffPill and buffIconTex and buffTextFS then
        local buffIconId = nil
        local parts = {}
        if isEgg then
            if ns.Sim.IsIncubating(pet, now) then
                local remMin = math.max(1, math.ceil(ns.Sim.GetIncubationRemaining(pet, now) / 60))
                buffIconId = "campfire"
                parts[#parts + 1] = string.format("|cffffb84dToasty Egg|r (%dm)", remMin)
            end
        else
            if ns.Sim.IsCampfireRested(pet, now) then
                local remMin = math.max(1, math.ceil(ns.Sim.GetCampfireRestedRemaining(pet, now) / 60))
                buffIconId = buffIconId or "campfire"
                parts[#parts + 1] = string.format("|cffffb84dCampfire Rested|r (%dm)", remMin)
            end
            if ns.Sim.IsAnnoyed(pet, now) then
                local rem = math.max(1, math.ceil(ns.Sim.GetAnnoyedRemaining(pet, now)))
                buffIconId = buffIconId or "grumpy"
                parts[#parts + 1] = string.format("|cffff7870Annoyed|r (%ds)", rem)
            end
            if ns.Sim.IsStuffed(pet) then
                buffIconId = buffIconId or "snack"
                parts[#parts + 1] = "|cfff5c84cStuffed|r"
            end
        end
        if #parts > 0 and buffIconId then
            local bTex, u1, u2, v1, v2, bFilter = ns.Assets.GetOverlayTexCoords(buffIconId)
            if bTex then
                buffIconTex:SetTexture(bTex, "CLAMP", "CLAMP", bFilter or "NEAREST")
                buffIconTex:SetTexCoord(u1, u2, v1, v2)
            end
            buffTextFS:SetText(table.concat(parts, "  •  "))
            buffPill:Show()
        else
            buffPill:Hide()
        end
    end

    -- Growth progress card
    local hasAffinity = ns.Sim.HasRacialAffinity and ns.Sim.HasRacialAffinity(pet) or false
    local affinitySuffix = hasAffinity and " |cffffd166(+20% XP)|r" or ""
    local prog, target = ns.Sim.GetStageProgress(pet)
    local ratio = (target > 0) and ns.Sim.Clamp(prog / target, 0, 1) or 1
    local pct = math.floor(ratio * 100 + 0.5)
    local shownProg = math.floor(prog)
    local remaining = math.max(0, math.floor(target) - shownProg)
    if pet.stage == STAGE.EGG then
        if growthTitleFS then growthTitleFS:SetText("Egg Incubation" .. affinitySuffix) end
        if growthPctFS then growthPctFS:SetText("|cff8ecae6" .. tostring(pct) .. "%|r") end
        if growthLeftFS then growthLeftFS:SetText(formatNum(shownProg) .. " / " .. formatNum(target) .. " XP") end
        if growthRightFS then growthRightFS:SetText(formatNum(remaining) .. " XP to Hatch") end
    elseif pet.stage == STAGE.BABY then
        local totalXP = math.floor(pet.growthXP or 0)
        if growthTitleFS then growthTitleFS:SetText("Growth to Adult" .. affinitySuffix) end
        if growthPctFS then growthPctFS:SetText("|cff9aa8b8" .. formatNum(totalXP) .. " Total XP|r  •  |cff8ecae6" .. tostring(pct) .. "%|r") end
        if growthLeftFS then growthLeftFS:SetText(formatNum(shownProg) .. " / " .. formatNum(target) .. " XP") end
        if growthRightFS then growthRightFS:SetText(formatNum(remaining) .. " XP to Adult") end
    else
        if growthTitleFS then growthTitleFS:SetText("Adult Companion" .. affinitySuffix) end
        if growthPctFS then growthPctFS:SetText("|cff6ee87aMax|r") end
        if growthLeftFS then growthLeftFS:SetText(formatNum(pet.growthXP or 0) .. " Lifetime XP") end
        if growthRightFS then growthRightFS:SetText("") end
    end
    if growthBarFill then
        growthBarFill:SetWidth(math.max(2, math.floor(GROWTH_BAR_MAX_W * ratio)))
        if isEgg and ns.Sim.IsIncubating(pet, now) then
            growthBarFill:SetColorTexture(1.0, 0.72, 0.25, 0.96)
        elseif pet.stage == STAGE.ADULT then
            growthBarFill:SetColorTexture(0.42, 0.88, 0.56, 0.95)
        else
            growthBarFill:SetColorTexture(0.42, 0.83, 0.98, 0.95)
        end
    end

    -- Lifetime Adventure & Care Stats
    local stats = pet.stats or {}
    for i = 1, #ADVENTURE_STAT_DEFS do
        local key = ADVENTURE_STAT_DEFS[i].key
        local fs = statValueFS[key]
        if fs then
            fs:SetText(formatNum(stats[key] or 0))
        end
    end
end

function WardrobeUI.Refresh()
    if not frame then
        return
    end
    local P = ns.ThemeUI.PALETTE
    local isBagTab = (currentRightTab == "bag")
    local isCombat = (currentMode == "combat")
    local isCasual = not isCombat

    local pet = ns.Store.GetActivePet()
    local curPetId = pet and pet.id or nil
    if curPetId ~= previewLastPetId then
        previewLastPetId = curPetId
        previewAngleIdx = 1
        previewAnimFrame = 1
    end
    if not pet or pet.stage == STAGE.EGG then
        previewAngleIdx = 1
    end
    local casualEqId = pet and ns.Store.GetEquippedCosmetic(pet) or nil
    local casualCosDef = casualEqId and ns.Milestones.GetCosmeticDef(casualEqId) or nil
    local combatCosDef, combatLabel = resolveActiveCombatPreview(pet)
    local combatChoice = ns.Store.GetEquippedCombatCosmetic(pet)

    -- Refresh static overlay icons (subtabs, wellness icons, rotate arrows) for live Art Style toggles
    if ns.Assets and ns.Assets.GetOverlayTexCoords then
        for i = 1, #overlayIcons do
            local oi = overlayIcons[i]
            local oTex, u1, u2, v1, v2, oFilter = ns.Assets.GetOverlayTexCoords(oi.id, oi.flipX)
            if oTex then
                oi.tex:SetTexture(oTex, "CLAMP", "CLAMP", oFilter or "NEAREST")
                oi.tex:SetTexCoord(u1, u2, v1, v2)
            end
        end
    end

    -- Refresh live preview stage backdrop
    if previewBgTex then
        local bgId = isCombat and "dungeon" or ((ns.ShellUI and ns.ShellUI.GetBackdrop and ns.ShellUI.GetBackdrop()) or "forest")
        local bTex, u1, u2, v1, v2, bFilter = ns.Assets.GetBackdropTexCoords(bgId)
        previewBgTex:SetTexture(bTex, "CLAMP", "CLAMP", bFilter or "NEAREST")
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
            local stageLabel = (pet.stage == STAGE.ADULT) and "Adult" or ((pet.stage == STAGE.BABY) and "Baby" or "Egg")
            previewNameFS:SetText(pet.name .. " • " .. stageLabel)
        else
            previewNameFS:SetText("|cff9d8c78No Companion|r")
        end
    end
    if previewMoodFS then
        if pet and pet.stage ~= STAGE.EGG then
            local mood = ns.Sim.GetMoodState(pet)
            local moodCap = string.upper(string.sub(mood, 1, 1)) .. string.sub(mood, 2)
            local minNeed = math.min(pet.fullness or 100, pet.mood or 100, pet.energy or 100)
            local colorHex = (pet.isGrumpy or minNeed <= 25) and "fff25a5a" or (minNeed <= 55 and "fff5c84c" or "ff6ee87a")
            previewMoodFS:SetText("|c" .. colorHex .. moodCap .. "|r")
        else
            previewMoodFS:SetText("")
        end
    end

    -- Refresh Paperdoll Casual & Combat equipment sockets
    local function syncPaperdollSlot(slot, selected, cosDef, fallbackText)
        if not slot then return end
        if selected then
            ns.ThemeUI.SetCardFill(slot.bg, P.cardActiveBg[1], P.cardActiveBg[2], P.cardActiveBg[3], P.cardActiveBg[4])
            slot.border:SetColorTexture(0.95, 0.80, 0.34, 1.0)
        else
            ns.ThemeUI.SetCardFill(slot.bg, P.cardBg[1], P.cardBg[2], P.cardBg[3], P.cardBg[4])
            slot.border:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 0.88)
        end
        if cosDef then
            local msDef = ns.Milestones.GetByCosmetic(cosDef.id)
            local rar = getDefRarity(msDef)
            local cTex, u1, u2, v1, v2, cFilter = ns.Assets.GetCosmeticTexCoords(cosDef.id)
            if cTex then
                slot.icon:SetTexture(cTex, "CLAMP", "CLAMP", cFilter or "NEAREST")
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

    syncPaperdollSlot(casualSlot, isBagTab and isCasual, casualCosDef, "|cff888888Empty|r")
    local combatFallback = (combatChoice == "none") and "|cff888888None|r" or ("|cff6ee87a" .. combatLabel .. "|r")
    syncPaperdollSlot(combatSlot, isBagTab and isCombat, combatCosDef, combatFallback)

    -- Refresh passive Toy Box collection sockets (#324)
    if toyBoxCountFS and ns.Store and ns.Store.GetUnlockedToyCount then
        local uToys, tToys = ns.Store.GetUnlockedToyCount()
        toyBoxCountFS:SetText("|cffd6c8b0" .. tostring(uToys) .. " / " .. tostring(tToys) .. "|r")
    end
    for i = 1, #toyBoxSlots do
        local ts = toyBoxSlots[i]
        local tDef = ts.toyDef
        local unlocked = (ns.Store and ns.Store.IsToyUnlocked and ns.Store.IsToyUnlocked(tDef.id)) or false
        local msDef = (ns.Milestones and ns.Milestones.GetByToy and ns.Milestones.GetByToy(tDef.id)) or nil
        local rar = getDefRarity(msDef)
        local tTex, tu1, tu2, tv1, tv2, tFilter = ns.Assets.GetToyTexCoords(tDef.id, false, false)
        if tTex then
            ts.icon:SetTexture(tTex, "CLAMP", "CLAMP", tFilter or "LINEAR")
            ts.icon:SetTexCoord(tu1, tu2, tv1, tv2)
            ts.icon:Show()
        else
            ts.icon:Hide()
        end
        if unlocked then
            ts.border:SetColorTexture(rar.r, rar.g, rar.b, 0.94)
            if ts.icon.SetDesaturated then ts.icon:SetDesaturated(false) end
            if ts.icon.SetVertexColor then ts.icon:SetVertexColor(1, 1, 1, 1) end
            if ts.icon.SetAlpha then ts.icon:SetAlpha(1.0) end
        else
            ts.border:SetColorTexture(0.32, 0.25, 0.15, 0.72)
            if ts.icon.SetDesaturated then ts.icon:SetDesaturated(true) end
            if ts.icon.SetVertexColor then ts.icon:SetVertexColor(0.42, 0.40, 0.38, 1) end
            if ts.icon.SetAlpha then ts.icon:SetAlpha(0.50) end
        end
    end

    -- Sync Right-Pane Sub-Tab Buttons & Visibility
    if wellnessTabBtn and wellnessTabBtn.SetTabActive then
        wellnessTabBtn:SetTabActive(not isBagTab)
    end
    if bagTabBtn and bagTabBtn.SetTabActive then
        bagTabBtn:SetTabActive(isBagTab)
    end
    if sectionTitleFS then
        if not isBagTab then
            sectionTitleFS:SetText("Wellness & Status")
        else
            sectionTitleFS:SetText(isCombat and "Owned Gear — Combat" or "Owned Gear — Casual")
        end
    end
    if wellnessContainer then
        if isBagTab then wellnessContainer:Hide() else wellnessContainer:Show() end
    end
    if bagContainer then
        if isBagTab then bagContainer:Show() else bagContainer:Hide() end
    end

    -- Always keep both models synced so tests & live events stay accurate
    refreshWellnessPane(pet)

    ownedList = buildOwnedBagList(currentMode)
    local maxScroll = getMaxScrollRowOffset()
    if scrollRowOffset > maxScroll then
        scrollRowOffset = maxScroll
    elseif scrollRowOffset < 0 then
        scrollRowOffset = 0
    end

    if ownedCountFS then
        ownedCountFS:SetText("|cffd6c8b0" .. tostring(#ownedList) .. " Owned|r")
        ownedCountFS:Show()
    end

    if bagUpdateThumb then
        bagUpdateThumb(math.max(BAG_ROWS, getTotalBagRows()), BAG_ROWS, scrollRowOffset)
    end
    if bagScrollBar then
        if getTotalBagRows() > BAG_ROWS then
            bagScrollBar:Show()
        else
            bagScrollBar:Hide()
        end
    end

    local startIdx = scrollRowOffset * BAG_COLS
    for i = 1, BAG_SLOTS do
        local slot = bagSlots[i]
        local def = ownedList[startIdx + i]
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

            local cTex, u1, u2, v1, v2, cFilter = ns.Assets.GetCosmeticTexCoords(def.cosmetic.id)
            if cTex then
                slot.icon:SetTexture(cTex, "CLAMP", "CLAMP", cFilter or "NEAREST")
                slot.icon:SetTexCoord(u1, u2, v1, v2)
                slot.icon:Show()
            else
                slot.icon:Hide()
            end

            if isWearing then
                slot.border:SetColorTexture(0.98, 0.84, 0.34, 1.0)
                ns.ThemeUI.SetCardFill(slot.bg, P.cardActiveBg[1], P.cardActiveBg[2], P.cardActiveBg[3], P.cardActiveBg[4])
                slot.badgeFS:SetText("|cff6ee87aE|r")
            elseif isAutoActive then
                slot.border:SetColorTexture(0.42, 0.88, 0.50, 1.0)
                ns.ThemeUI.SetCardFill(slot.bg, P.cardActiveBg[1], P.cardActiveBg[2], P.cardActiveBg[3], P.cardActiveBg[4])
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
