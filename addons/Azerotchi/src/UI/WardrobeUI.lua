---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiWardrobeUIModule
---@diagnostic disable-next-line: missing-fields
local WardrobeUI = {}
ns.WardrobeUI = WardrobeUI

local VISIBLE_ROWS = 5
local ROW_W = 344
local ROW_H = 60
local ROW_GAP = 7
local LIST_TOP_Y = -74
local SCROLL_TRACK_H = (VISIBLE_ROWS * ROW_H) + ((VISIBLE_ROWS - 1) * ROW_GAP)

local frame = nil
local titleFS = nil
local countFS = nil
local casualIconBtn = nil
local combatIconBtn = nil
local shellIconBtn = nil
local modeLabelFS = nil
local sectionTitleFS = nil

-- Live preview stage elements
local previewBgTex = nil
local previewPetTex = nil
local previewCosTex = nil
local previewShellTex = nil
local previewNameFS = nil
local summaryCasualValFS = nil
local summaryCombatValFS = nil
local summaryShellValFS = nil

-- Left-pane slot action buttons
local removeCasualBtn = nil
local autoCombatBtn = nil
local noneCombatBtn = nil
local resetShellBtn = nil

-- Right-pane scrollable list elements
local rows = {}
local updateScrollThumb = nil
local currentMode = "casual" ---@type "casual"|"combat"|"shell"
local scrollOffset = 0
local activeList = {} ---@type AzerotchiMilestoneDef[]

---@param record AzerotchiMilestoneRecord
---@return string[]
local function formatEarners(record)
    local list = {}
    if type(record) ~= "table" or type(record.earnedBy) ~= "table" then
        return list
    end
    for k, info in pairs(record.earnedBy) do
        local rawChar = (type(info) == "table" and type(info.charKey) == "string" and info.charKey) or tostring(k)
        local shortChar = rawChar:match("^([^%-]+)") or rawChar
        local petName = (type(info) == "table" and info.petName) or "Companion"
        local earnedAt = (type(info) == "table" and tonumber(info.earnedAt)) or 0
        list[#list + 1] = {
            text = shortChar .. " (" .. petName .. ")",
            at = earnedAt,
        }
    end
    table.sort(list, function(a, b)
        if a.at ~= b.at then
            return a.at < b.at
        end
        return a.text < b.text
    end)
    local out = {}
    for i = 1, #list do
        out[i] = list[i].text
    end
    return out
end

---@param def AzerotchiMilestoneDef
---@return boolean
local function isDefUnlocked(def)
    return ns.Store.IsMilestoneUnlocked(def.id)
end

---@param pet? AzerotchiPet
---@return AzerotchiCosmeticDef?
---@return string label
local function resolveActiveCombatPreview(pet)
    local choice = ns.Store.GetEquippedCombatCosmetic(pet)
    if choice == "none" then
        return nil, "None"
    end
    if choice == "auto" then
        local loadout = ns.Hooks and ns.Hooks.GetCombatLoadout and ns.Hooks.GetCombatLoadout() or "combat_twohand"
        local cDef = ns.Milestones and ns.Milestones.GetCombatByReaction and ns.Milestones.GetCombatByReaction(loadout) or nil
        if cDef and ns.Store.IsCosmeticUnlocked(cDef.id) then
            return cDef, "Auto (" .. cDef.name .. ")"
        end
        return nil, "Auto (Match Gear)"
    end
    local cDef = ns.Milestones.GetCosmeticDef(choice)
    return cDef, (cDef and cDef.name) or tostring(choice)
end

---@param rar AzerotchiRarityDef
---@return string
local function mutedRarityHex(rar)
    local r = math.floor(((rar.r * 0.55) + 0.24) * 255 + 0.5)
    local g = math.floor(((rar.g * 0.55) + 0.24) * 255 + 0.5)
    local b = math.floor(((rar.b * 0.55) + 0.24) * 255 + 0.5)
    return string.format("ff%02x%02x%02x", math.min(255, r), math.min(255, g), math.min(255, b))
end

---@param def AzerotchiMilestoneDef
---@return AzerotchiRarityDef
local function getDefRarity(def)
    if ns.Milestones and ns.Milestones.GetRarityDef then
        return ns.Milestones.GetRarityDef(def)
    end
    return { id = "common", name = "Common", rank = 2, hex = "ffffffff", r = 1, g = 1, b = 1 }
end

---@param n integer
---@return string
local function formatNum(n)
    if ns.Milestones and ns.Milestones.FormatNumber then
        return ns.Milestones.FormatNumber(n)
    end
    return tostring(n)
end

local function showRowTooltip(entry)
    ---@type AzerotchiMilestoneDef?
    local def = entry and entry.def or nil
    if not GameTooltip or not def or not entry.btn then
        return
    end
    local pet = ns.Store.GetActivePet()
    local unlocked = isDefUnlocked(def)
    local cur, target = ns.Milestones.GetProgress(def, pet)
    local rar = getDefRarity(def)

    GameTooltip:SetOwner(entry.btn, "ANCHOR_RIGHT")
    GameTooltip:SetText(def.cosmetic.name, rar.r, rar.g, rar.b)
    GameTooltip:AddLine("Milestone: " .. def.name .. " (" .. rar.name .. " • " .. def.category .. ")", 0.96, 0.84, 0.52, true)
    GameTooltip:AddLine(def.desc, 0.9, 0.9, 0.9, true)
    if unlocked then
        if currentMode == "casual" then
            local eq = pet and ns.Store.GetEquippedCosmetic(pet) or nil
            if eq == def.cosmetic.id then
                GameTooltip:AddLine("|cff6ee87aCurrently worn out of combat. Click to take off.|r", 1, 1, 1, true)
            elseif pet and pet.stage == "egg" then
                GameTooltip:AddLine("|cffffd166Unlocked! Hatch your egg to wear cosmetics.|r", 1, 1, 1, true)
            elseif pet then
                GameTooltip:AddLine("|cff6ee87aUnlocked! Click to wear out of combat.|r", 1, 1, 1, true)
            else
                GameTooltip:AddLine("|cff6ee87aUnlocked account-wide! Adopt a companion to wear it.|r", 1, 1, 1, true)
            end
        elseif currentMode == "shell" then
            local targetFinish = def.cosmetic.shellFinishId or "bronze"
            local curFinish = ns.Store.GetEquippedShellFinish(pet)
            if curFinish == targetFinish then
                GameTooltip:AddLine("|cff6ee87aCurrently equipped shell finish. Click to reset to Heirloom Bronze.|r", 1, 1, 1, true)
            elseif pet then
                GameTooltip:AddLine("|cff6ee87aUnlocked! Click to apply this shell finish.|r", 1, 1, 1, true)
            else
                GameTooltip:AddLine("|cff6ee87aUnlocked account-wide! Adopt a companion to apply it.|r", 1, 1, 1, true)
            end
        else
            local cChoice = ns.Store.GetEquippedCombatCosmetic(pet)
            if cChoice == def.cosmetic.id then
                GameTooltip:AddLine("|cff6ee87aPinned for combat. Click to switch back to Auto.|r", 1, 1, 1, true)
            elseif pet then
                GameTooltip:AddLine("|cff6ee87aUnlocked! Click to equip as your In-Combat battle gear.|r", 1, 1, 1, true)
            else
                GameTooltip:AddLine("|cff6ee87aUnlocked account-wide! Adopt a companion to equip it.|r", 1, 1, 1, true)
            end
        end
        local record = ns.Store.GetMilestoneRecord(def.id)
        local earners = record and formatEarners(record) or {}
        if #earners > 0 then
            GameTooltip:AddLine("Earned by: " .. table.concat(earners, ", "), 0.72, 0.82, 0.96, true)
        end
    else
        GameTooltip:AddLine("Progress: " .. formatNum(cur) .. " / " .. formatNum(target), 0.78, 0.78, 0.78, true)
        GameTooltip:AddLine("|cffaaaaaaLocked — complete this milestone to unlock account-wide.|r", 1, 1, 1, true)
    end
    GameTooltip:Show()
end

local function createIconToggle(parent, x, y, overlayId, tooltipTitle, tooltipDesc, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(30, 30)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)

    local border = btn:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints(btn)
    border:SetColorTexture(0.40, 0.30, 0.15, 0.92)

    local bg = btn:CreateTexture(nil, "BORDER")
    bg:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
    bg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
    bg:SetColorTexture(0.13, 0.105, 0.086, 0.94)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(bg)
    hl:SetColorTexture(0.96, 0.80, 0.38, 0.22)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
    local oTex, u1, u2, v1, v2 = ns.Assets.GetOverlayTexCoords(overlayId)
    if oTex then
        icon:SetTexture(oTex, "CLAMP", "CLAMP", "NEAREST")
        icon:SetTexCoord(u1, u2, v1, v2)
    end

    btn._border = border
    btn._bg = bg
    btn._icon = icon

    btn:SetScript("OnClick", onClick)
    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(tooltipTitle, 1, 0.88, 0.45)
        GameTooltip:AddLine(tooltipDesc, 0.9, 0.9, 0.9, true)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    return btn
end

local function createListRow(parent, slotIndex)
    local rx = 224
    local y = LIST_TOP_Y - ((slotIndex - 1) * (ROW_H + ROW_GAP))

    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(ROW_W, ROW_H)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", rx, y)

    local bg, border = ns.ThemeUI.ApplyCardChrome(btn, false)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(bg)
    hl:SetColorTexture(0.96, 0.80, 0.38, 0.14)

    local iconSocketBorder = btn:CreateTexture(nil, "BORDER")
    iconSocketBorder:SetSize(44, 44)
    iconSocketBorder:SetPoint("LEFT", btn, "LEFT", 7, 0)
    iconSocketBorder:SetColorTexture(0.45, 0.36, 0.22, 0.85)

    local iconSocket = btn:CreateTexture(nil, "ARTWORK")
    iconSocket:SetSize(40, 40)
    iconSocket:SetPoint("CENTER", iconSocketBorder, "CENTER", 0, 0)
    iconSocket:SetColorTexture(0.06, 0.05, 0.04, 0.96)

    local icon = btn:CreateTexture(nil, "OVERLAY")
    icon:SetSize(36, 36)
    icon:SetPoint("CENTER", iconSocket, "CENTER", 0, 0)

    local nameFS = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nameFS:SetPoint("TOPLEFT", iconSocket, "TOPRIGHT", 10, -1)
    nameFS:SetPoint("RIGHT", btn, "RIGHT", -86, 0)
    nameFS:SetJustifyH("LEFT")

    local statusFS = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    statusFS:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -10, -10)
    statusFS:SetJustifyH("RIGHT")

    local subFS = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subFS:SetPoint("TOPLEFT", nameFS, "BOTTOMLEFT", 0, -2)
    subFS:SetPoint("RIGHT", btn, "RIGHT", -10, 0)
    subFS:SetJustifyH("LEFT")

    local barBg = btn:CreateTexture(nil, "BORDER")
    barBg:SetSize(ROW_W - 72, 8)
    barBg:SetPoint("BOTTOMLEFT", iconSocket, "BOTTOMRIGHT", 10, 2)
    barBg:SetColorTexture(0.09, 0.08, 0.07, 1)

    local barFill = btn:CreateTexture(nil, "ARTWORK")
    barFill:SetSize(1, 8)
    barFill:SetPoint("LEFT", barBg, "LEFT", 0, 0)
    barFill:SetColorTexture(0.84, 0.66, 0.24, 1)

    local entry = {
        btn = btn,
        bg = bg,
        border = border,
        iconSocketBorder = iconSocketBorder,
        icon = icon,
        nameFS = nameFS,
        subFS = subFS,
        statusFS = statusFS,
        barBg = barBg,
        barFill = barFill,
        barMaxW = ROW_W - 72,
        def = nil,
    }

    btn:SetScript("OnClick", function()
        local def = entry.def
        if not def or not isDefUnlocked(def) then
            return
        end
        local pet = ns.Store.GetActivePet()
        if not pet then
            return
        end
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        if currentMode == "casual" then
            local curEq = ns.Store.GetEquippedCosmetic(pet)
            if curEq == def.cosmetic.id then
                ns.Store.SetEquippedCosmetic(nil, pet)
            else
                ns.Store.SetEquippedCosmetic(def.cosmetic.id, pet)
            end
        elseif currentMode == "shell" then
            local targetFinish = def.cosmetic.shellFinishId or "bronze"
            local curFinish = ns.Store.GetEquippedShellFinish(pet)
            if curFinish == targetFinish then
                ns.Store.SetEquippedShellFinish("bronze", pet)
            else
                ns.Store.SetEquippedShellFinish(targetFinish, pet)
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
        showRowTooltip(entry)
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    btn:Hide()
    return entry
end

local function buildFrame()
    local f = CreateFrame("Frame", "AzerotchiWardrobeFrame", UIParent)
    f:SetSize(590, 422)
    f:SetPoint("CENTER", UIParent, "CENTER", 30, 20)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if self.StartMoving then self:StartMoving() end
    end)
    f:SetScript("OnDragStop", function(self)
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
    end)

    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "AzerotchiWardrobeFrame")
    end

    local headerBg = ns.ThemeUI.ApplyPanelChrome(f, { headerHeight = 34, rivets = true })
    ns.ThemeUI.CreateCloseButton(f, headerBg, function()
        WardrobeUI.Hide()
    end)

    titleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    titleFS:SetPoint("LEFT", headerBg, "LEFT", 12, 0)
    titleFS:SetText("Companion Wardrobe")

    countFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countFS:SetPoint("RIGHT", headerBg, "RIGHT", -34, 0)
    countFS:SetJustifyH("RIGHT")
    countFS:SetText("0 / 22 Unlocked")

    -- ===== LEFT PANE: ICON TOGGLES, LIVE PREVIEW & SLOT CONTROLS =====
    casualIconBtn = createIconToggle(
        f, 14, -46, "campfire",
        "Out of Combat (Casual)",
        "Customize your companion's everyday hat or keepsake.",
        function()
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            WardrobeUI.SetMode("casual")
        end
    )
    combatIconBtn = createIconToggle(
        f, 48, -46, "gear_tank",
        "In Combat (Battle Gear)",
        "Choose Auto (Match Player Gear), None, or equip unlocked battle gear.",
        function()
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            WardrobeUI.SetMode("combat")
        end
    )
    shellIconBtn = createIconToggle(
        f, 82, -46, "badge_egg",
        "Shell Finishes",
        "Customize your heirloom locket finish with unlocked Azerothian materials.",
        function()
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            WardrobeUI.SetMode("shell")
        end
    )
    f._casualIconBtn = casualIconBtn
    f._combatIconBtn = combatIconBtn
    f._shellIconBtn = shellIconBtn

    modeLabelFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    modeLabelFS:SetPoint("LEFT", shellIconBtn, "RIGHT", 8, 0)
    modeLabelFS:SetText("Out of Combat")

    -- Live Companion Preview Stage (196 x 160)
    local stageFrame = CreateFrame("Frame", nil, f)
    stageFrame:SetSize(196, 160)
    stageFrame:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -84)

    local stageBorder = stageFrame:CreateTexture(nil, "BACKGROUND")
    stageBorder:SetAllPoints(stageFrame)
    stageBorder:SetColorTexture(0.66, 0.50, 0.22, 0.96)

    previewBgTex = stageFrame:CreateTexture(nil, "BORDER")
    previewBgTex:SetPoint("TOPLEFT", stageFrame, "TOPLEFT", 2, -2)
    previewBgTex:SetPoint("BOTTOMRIGHT", stageFrame, "BOTTOMRIGHT", -2, 2)

    previewPetTex = stageFrame:CreateTexture(nil, "ARTWORK")
    previewPetTex:SetSize(76, 76)
    previewPetTex:SetPoint("CENTER", stageFrame, "CENTER", 0, 4)

    previewCosTex = stageFrame:CreateTexture(nil, "OVERLAY")
    previewCosTex:SetSize(44, 44)
    previewCosTex:SetPoint("CENTER", stageFrame, "CENTER", 0, 32)
    previewCosTex:Hide()

    previewShellTex = stageFrame:CreateTexture(nil, "OVERLAY")
    previewShellTex:SetSize(134, 134)
    previewShellTex:SetPoint("CENTER", stageFrame, "CENTER", 0, 8)
    previewShellTex:Hide()
    f._previewShellTex = previewShellTex

    local plateBg = stageFrame:CreateTexture(nil, "ARTWORK")
    plateBg:SetPoint("BOTTOMLEFT", stageFrame, "BOTTOMLEFT", 2, 2)
    plateBg:SetPoint("BOTTOMRIGHT", stageFrame, "BOTTOMRIGHT", -2, 2)
    plateBg:SetHeight(20)
    plateBg:SetColorTexture(0.06, 0.07, 0.10, 0.82)

    previewNameFS = stageFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    previewNameFS:SetPoint("LEFT", plateBg, "LEFT", 8, 0)
    previewNameFS:SetPoint("RIGHT", plateBg, "RIGHT", -8, 0)
    previewNameFS:SetJustifyH("LEFT")
    previewNameFS:SetText("No Companion")

    -- Equipped Summary Card
    local summary = CreateFrame("Frame", nil, f)
    summary:SetSize(196, 88)
    summary:SetPoint("TOPLEFT", stageFrame, "BOTTOMLEFT", 0, -8)
    ns.ThemeUI.ApplyCardChrome(summary, false)

    local sCasLbl = summary:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sCasLbl:SetPoint("TOPLEFT", summary, "TOPLEFT", 8, -6)
    sCasLbl:SetText("|cff9d8c78Casual:|r")

    summaryCasualValFS = summary:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    summaryCasualValFS:SetPoint("TOPLEFT", summary, "TOPLEFT", 54, -6)
    summaryCasualValFS:SetPoint("TOPRIGHT", summary, "TOPRIGHT", -8, -6)
    summaryCasualValFS:SetJustifyH("LEFT")

    local sComLbl = summary:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sComLbl:SetPoint("TOPLEFT", summary, "TOPLEFT", 8, -32)
    sComLbl:SetText("|cff9d8c78Combat:|r")

    summaryCombatValFS = summary:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    summaryCombatValFS:SetPoint("TOPLEFT", summary, "TOPLEFT", 58, -32)
    summaryCombatValFS:SetPoint("TOPRIGHT", summary, "TOPRIGHT", -8, -32)
    summaryCombatValFS:SetJustifyH("LEFT")

    local sShLbl = summary:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sShLbl:SetPoint("TOPLEFT", summary, "TOPLEFT", 8, -58)
    sShLbl:SetText("|cff9d8c78Shell:|r")

    summaryShellValFS = summary:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    summaryShellValFS:SetPoint("TOPLEFT", summary, "TOPLEFT", 48, -58)
    summaryShellValFS:SetPoint("TOPRIGHT", summary, "TOPRIGHT", -8, -58)
    summaryShellValFS:SetJustifyH("LEFT")

    -- Slot Quick Buttons
    removeCasualBtn = ns.ThemeUI.CreateButton(f, 196, 26, "Take Off Cosmetic", "default", function()
        local pet = ns.Store.GetActivePet()
        if not pet then return end
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        ns.Store.SetEquippedCosmetic(nil, pet)
        WardrobeUI.Refresh()
    end)
    removeCasualBtn:SetPoint("TOPLEFT", summary, "BOTTOMLEFT", 0, -10)

    autoCombatBtn = ns.ThemeUI.CreateButton(f, 196, 26, "* Auto (Match Gear)", "primary", function()
        local pet = ns.Store.GetActivePet()
        if not pet then return end
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        ns.Store.SetEquippedCombatCosmetic("auto", pet)
        WardrobeUI.Refresh()
    end)
    autoCombatBtn:SetPoint("TOPLEFT", summary, "BOTTOMLEFT", 0, -10)
    autoCombatBtn:Hide()

    noneCombatBtn = ns.ThemeUI.CreateButton(f, 196, 24, "None (No Battle Gear)", "default", function()
        local pet = ns.Store.GetActivePet()
        if not pet then return end
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        ns.Store.SetEquippedCombatCosmetic("none", pet)
        WardrobeUI.Refresh()
    end)
    noneCombatBtn:SetPoint("TOPLEFT", autoCombatBtn, "BOTTOMLEFT", 0, -6)
    noneCombatBtn:Hide()

    resetShellBtn = ns.ThemeUI.CreateButton(f, 196, 26, "Reset to Heirloom Bronze", "default", function()
        local pet = ns.Store.GetActivePet()
        if not pet then return end
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        ns.Store.SetEquippedShellFinish("bronze", pet)
        WardrobeUI.Refresh()
    end)
    resetShellBtn:SetPoint("TOPLEFT", summary, "BOTTOMLEFT", 0, -10)
    resetShellBtn:Hide()

    f._removeCasualBtn = removeCasualBtn
    f._autoCombatBtn = autoCombatBtn
    f._noneCombatBtn = noneCombatBtn
    f._resetShellBtn = resetShellBtn

    -- ===== RIGHT PANE: SCROLLABLE COSMETICS & SHELL FINISHES LIST =====
    sectionTitleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    sectionTitleFS:SetPoint("TOPLEFT", f, "TOPLEFT", 224, -50)
    sectionTitleFS:SetText("Casual Cosmetics")

    local allMilestonesBtn = ns.ThemeUI.CreateButton(f, 108, 22, "All Milestones", "default", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        if ns.MilestonesUI then ns.MilestonesUI.Show() end
    end)
    allMilestonesBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -46)
    f._allMilestonesBtn = allMilestonesBtn

    rows = {}
    for i = 1, VISIBLE_ROWS do
        rows[i] = createListRow(f, i)
    end
    f._rows = rows

    -- Interactive clickable + draggable vertical scrollbar
    local scrollBar
    scrollBar, _, updateScrollThumb = ns.ThemeUI.CreateScrollbar(f, {
        width = 12,
        height = SCROLL_TRACK_H,
        getMaxOffset = function() return math.max(0, #activeList - VISIBLE_ROWS) end,
        getOffset = function() return scrollOffset end,
        setOffset = function(v) WardrobeUI.SetScrollOffset(v) end,
    })
    scrollBar:SetPoint("TOPLEFT", f, "TOPLEFT", 224 + ROW_W + 6, LIST_TOP_Y)
    f._scrollTrack = scrollBar

    if f.EnableMouseWheel then
        f:EnableMouseWheel(true)
    end
    f:SetScript("OnMouseWheel", function(_, delta)
        if delta > 0 then
            WardrobeUI.SetScrollOffset(scrollOffset - 1)
        elseif delta < 0 then
            WardrobeUI.SetScrollOffset(scrollOffset + 1)
        end
    end)

    local skyTintAccum = 0
    local function applyPreviewBackdropTint()
        if not previewBgTex or not previewBgTex.SetVertexColor then
            return
        end
        local isCombat = (currentMode == "combat")
        local bgId = isCombat and "dungeon" or ((ns.ShellUI and ns.ShellUI.GetBackdrop and ns.ShellUI.GetBackdrop()) or "forest")
        if (not isCombat) and ns.Environment then
            local r, g, b = ns.Environment.GetBackdropAtmosphere(bgId)
            previewBgTex:SetVertexColor(r, g, b, 1)
        else
            previewBgTex:SetVertexColor(1, 1, 1, 1)
        end
    end

    f:SetScript("OnUpdate", function(_, dt)
        skyTintAccum = skyTintAccum + (dt or 0)
        if skyTintAccum >= 0.25 then
            skyTintAccum = 0
            applyPreviewBackdropTint()
        end
    end)

    f._previewBgTex = previewBgTex
    f:Hide()
    return f
end

function WardrobeUI.Init()
    if frame then
        return
    end
    frame = buildFrame()
    if ns.Events and ns.Events.On then
        ns.Events.On("OnMilestoneUnlocked", function()
            if WardrobeUI.IsShown() then
                WardrobeUI.Refresh()
            end
        end)
        ns.Events.On("OnCosmeticChanged", function()
            if WardrobeUI.IsShown() then
                WardrobeUI.Refresh()
            end
        end)
    end
end

---@param mode "casual"|"combat"|"shell"
function WardrobeUI.SetMode(mode)
    local nextMode = "casual"
    if mode == "combat" then
        nextMode = "combat"
    elseif mode == "shell" then
        nextMode = "shell"
    end
    if currentMode ~= nextMode then
        currentMode = nextMode
        scrollOffset = 0
    end
    WardrobeUI.Refresh()
end

---@return "casual"|"combat"|"shell"
function WardrobeUI.GetMode()
    return currentMode
end

---@param offset integer
function WardrobeUI.SetScrollOffset(offset)
    local maxOffset = math.max(0, #activeList - VISIBLE_ROWS)
    if offset < 0 then
        offset = 0
    elseif offset > maxOffset then
        offset = maxOffset
    end
    scrollOffset = offset
    WardrobeUI.Refresh()
end

---@return integer
function WardrobeUI.GetScrollOffset()
    return scrollOffset
end

---Backwards-compatible page setter mapped onto scroll offset.
---@param page integer
function WardrobeUI.SetPage(page)
    local totalPages = math.max(1, math.ceil(#activeList / VISIBLE_ROWS))
    if page < 1 then page = 1 elseif page > totalPages then page = totalPages end
    WardrobeUI.SetScrollOffset((page - 1) * VISIBLE_ROWS)
end

---@return integer
function WardrobeUI.GetPage()
    return math.floor(scrollOffset / VISIBLE_ROWS) + 1
end

function WardrobeUI.Refresh()
    if not frame then
        return
    end
    local isCombat = (currentMode == "combat")
    local isShell = (currentMode == "shell")
    local isCasual = (currentMode == "casual")
    local unlockedCount, totalCount = 0, 0
    local catalog = (ns.Milestones and ns.Milestones.CATALOG) or {}
    for i = 1, #catalog do
        local def = catalog[i]
        if def and def.cosmetic then
            local isUnlocked = ns.Store.IsMilestoneUnlocked(def.id)
            if isUnlocked then
                totalCount = totalCount + 1
                unlockedCount = unlockedCount + 1
            elseif not def.hidden then
                totalCount = totalCount + 1
            end
        end
    end
    if countFS then
        countFS:SetText("|cffd6c8b0" .. tostring(unlockedCount) .. " / " .. tostring(totalCount) .. " Unlocked|r")
    end

    -- Update icon toggle visual states
    local P = ns.ThemeUI.PALETTE
    local function styleToggle(btn, active, activeBg)
        if not btn then return end
        if active then
            btn._border:SetColorTexture(0.95, 0.80, 0.34, 1.0)
            btn._bg:SetColorTexture(activeBg[1], activeBg[2], activeBg[3], activeBg[4])
            if btn._icon.SetAlpha then btn._icon:SetAlpha(1.0) end
        else
            btn._border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.9)
            btn._bg:SetColorTexture(P.tabInactiveBg[1], P.tabInactiveBg[2], P.tabInactiveBg[3], P.tabInactiveBg[4])
            if btn._icon.SetAlpha then btn._icon:SetAlpha(0.55) end
        end
    end
    styleToggle(casualIconBtn, isCasual, P.tabActiveBg)
    styleToggle(combatIconBtn, isCombat, P.btnPrimaryBg)
    styleToggle(shellIconBtn, isShell, P.tabActiveBg)

    if modeLabelFS then
        if isCombat then
            modeLabelFS:SetText("|cffffa866In Combat|r")
        elseif isShell then
            modeLabelFS:SetText("|cff92d2ffShell Finish|r")
        else
            modeLabelFS:SetText("|cffffe270Out of Combat|r")
        end
    end
    if sectionTitleFS then
        if isCombat then
            sectionTitleFS:SetText("Combat Outfits")
        elseif isShell then
            sectionTitleFS:SetText("Shell Finishes")
        else
            sectionTitleFS:SetText("Casual Cosmetics")
        end
    end

    -- Refresh live preview stage & summary
    local pet = ns.Store.GetActivePet()
    local casualEqId = pet and ns.Store.GetEquippedCosmetic(pet) or nil
    local casualCosDef = casualEqId and ns.Milestones.GetCosmeticDef(casualEqId) or nil
    local combatCosDef, combatLabel = resolveActiveCombatPreview(pet)
    local combatChoice = ns.Store.GetEquippedCombatCosmetic(pet)
    local shellFinishId = ns.Store.GetEquippedShellFinish(pet)
    local shellFinishDef = ns.Assets.GetShellFinishDef(shellFinishId)

    if previewBgTex then
        local bgId = isCombat and "dungeon" or ((ns.ShellUI and ns.ShellUI.GetBackdrop and ns.ShellUI.GetBackdrop()) or "forest")
        local bTex, u1, u2, v1, v2 = ns.Assets.GetBackdropTexCoords(bgId)
        previewBgTex:SetTexture(bTex, "CLAMP", "CLAMP", "NEAREST")
        previewBgTex:SetTexCoord(u1, u2, v1, v2)
        if previewBgTex.SetVertexColor then
            if (not isCombat) and ns.Environment then
                local r, g, b = ns.Environment.GetBackdropAtmosphere(bgId)
                previewBgTex:SetVertexColor(r, g, b, 1)
            else
                previewBgTex:SetVertexColor(1, 1, 1, 1)
            end
        end
    end
    if previewPetTex then
        if pet then
            if pet.stage == "egg" then
                local eTex, u1, u2, v1, v2 = ns.Assets.GetEggTexCoords(pet.species, 4)
                previewPetTex:SetTexture(eTex, "CLAMP", "CLAMP", "NEAREST")
                previewPetTex:SetTexCoord(u1, u2, v1, v2)
            else
                local sp = ns.Species.IsValid(pet.species) and pet.species or "gryphon"
                ---@cast sp AzerotchiSpeciesId
                local st = (pet.stage == "adult") and "adult" or "baby"
                local pTex, u1, u2, v1, v2 = ns.Assets.GetPetTexCoords(sp, st, "idle", 1, false)
                previewPetTex:SetTexture(pTex, "CLAMP", "CLAMP", "NEAREST")
                previewPetTex:SetTexCoord(u1, u2, v1, v2)
            end
            previewPetTex:Show()
        else
            previewPetTex:Hide()
        end
    end
    if previewCosTex then
        local activeCos = nil
        if isCombat then
            activeCos = combatCosDef
        else
            activeCos = casualCosDef
        end
        if pet and pet.stage ~= "egg" and activeCos then
            local cTex, u1, u2, v1, v2 = ns.Assets.GetCosmeticTexCoords(activeCos.id)
            if cTex then
                previewCosTex:SetTexture(cTex, "CLAMP", "CLAMP", "NEAREST")
                previewCosTex:SetTexCoord(u1, u2, v1, v2)
                local scaleRatio = 76 / 56
                local ox = math.floor((activeCos.overlayX or 0) * scaleRatio + 0.5)
                local oy = math.floor((activeCos.overlayY or 20) * scaleRatio + 0.5)
                local sz = math.floor((activeCos.overlaySize or 34) * scaleRatio + 0.5)
                previewCosTex:SetSize(sz, sz)
                previewCosTex:ClearAllPoints()
                previewCosTex:SetPoint("CENTER", previewPetTex, "CENTER", ox, oy)
                previewCosTex:Show()
            else
                previewCosTex:Hide()
            end
        else
            previewCosTex:Hide()
        end
    end
    if previewShellTex then
        if isShell then
            previewShellTex:SetTexture(shellFinishDef.texture)
            previewShellTex:Show()
            if previewPetTex then previewPetTex:Hide() end
            if previewCosTex then previewCosTex:Hide() end
        else
            previewShellTex:Hide()
        end
    end
    if previewNameFS then
        if isShell then
            previewNameFS:SetText("|cffffe270" .. shellFinishDef.name .. "|r")
        elseif pet then
            local stageLabel = (pet.stage == "adult") and "Adult" or ((pet.stage == "baby") and "Baby" or "Egg")
            previewNameFS:SetText(pet.name .. " • " .. stageLabel)
        else
            previewNameFS:SetText("|cff9d8c78No Companion Adopted|r")
        end
    end

    if summaryCasualValFS then
        if casualCosDef then
            local casMs = ns.Milestones.GetByCosmetic(casualCosDef.id)
            local casRar = casMs and getDefRarity(casMs) or nil
            local hex = (casRar and casRar.hex) or "ffffe270"
            summaryCasualValFS:SetText("|c" .. hex .. casualCosDef.name .. "|r")
        else
            summaryCasualValFS:SetText("|cff888888None|r")
        end
    end
    if summaryCombatValFS then
        if combatChoice == "none" then
            summaryCombatValFS:SetText("|cff888888None|r")
        elseif combatChoice == "auto" then
            summaryCombatValFS:SetText("|cff6ee87a" .. combatLabel .. "|r")
        else
            local comMs = combatCosDef and ns.Milestones.GetByCosmetic(combatCosDef.id) or nil
            local comRar = comMs and getDefRarity(comMs) or nil
            local hex = (comRar and comRar.hex) or "ffffe270"
            summaryCombatValFS:SetText("|c" .. hex .. combatLabel .. "|r")
        end
    end
    if summaryShellValFS then
        local shMs = shellFinishDef.cosmeticId and ns.Milestones.GetByCosmetic(shellFinishDef.cosmeticId) or nil
        local shRar = shMs and getDefRarity(shMs) or nil
        local hex = (shRar and shRar.hex) or "ffffe270"
        summaryShellValFS:SetText("|c" .. hex .. shellFinishDef.name .. "|r")
    end

    -- Toggle left-pane action buttons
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
            local noneLabel = (combatChoice == "none") and "|cffffe270* None (No Battle Gear)|r" or "None (No Battle Gear)"
            if noneCombatBtn._txt then noneCombatBtn._txt:SetText(noneLabel) end
        else
            autoCombatBtn:Hide()
            noneCombatBtn:Hide()
        end
    end
    if resetShellBtn then
        if isShell then
            resetShellBtn:Show()
            if shellFinishId ~= "bronze" and resetShellBtn.Enable then
                resetShellBtn:Enable()
                resetShellBtn:SetAlpha(1.0)
            elseif resetShellBtn.Disable then
                resetShellBtn:Disable()
                resetShellBtn:SetAlpha(0.50)
            end
        else
            resetShellBtn:Hide()
        end
    end

    -- Populate right-pane list for active slot (hide locked hidden/secret milestones)
    local rawList = ns.Milestones and ns.Milestones.ListForSlot and ns.Milestones.ListForSlot(currentMode) or {}
    activeList = {}
    for i = 1, #rawList do
        local def = rawList[i]
        if (not def.hidden) or isDefUnlocked(def) then
            activeList[#activeList + 1] = def
        end
    end
    local total = #activeList
    local maxOffset = math.max(0, total - VISIBLE_ROWS)
    if scrollOffset > maxOffset then
        scrollOffset = maxOffset
    elseif scrollOffset < 0 then
        scrollOffset = 0
    end

    for i = 1, VISIBLE_ROWS do
        local entry = rows[i]
        local def = activeList[scrollOffset + i]
        if def then
            entry.def = def
            local unlocked = isDefUnlocked(def)
            local isWearing = false
            local isAutoActive = false
            if isCasual then
                isWearing = (casualEqId ~= nil and casualEqId == def.cosmetic.id)
            elseif isShell then
                isWearing = (def.cosmetic.shellFinishId ~= nil and shellFinishId == def.cosmetic.shellFinishId)
            else
                if combatChoice == def.cosmetic.id then
                    isWearing = true
                elseif combatChoice == "auto" and combatCosDef and combatCosDef.id == def.cosmetic.id then
                    isAutoActive = true
                end
            end

            local cur, target = ns.Milestones.GetProgress(def, pet)
            local ratio = unlocked and 1 or ((target > 0) and math.min(1, cur / target) or 0)

            local cTex, u1, u2, v1, v2 = ns.Assets.GetCosmeticTexCoords(def.cosmetic.id)
            if cTex then
                entry.icon:SetTexture(cTex, "CLAMP", "CLAMP", "NEAREST")
                entry.icon:SetTexCoord(u1, u2, v1, v2)
            end

            local rar = getDefRarity(def)
            if unlocked then
                if entry.icon.SetVertexColor then entry.icon:SetVertexColor(1, 1, 1, 1) end
                entry.icon:SetAlpha(1.0)
                if entry.iconSocketBorder then
                    entry.iconSocketBorder:SetColorTexture(rar.r, rar.g, rar.b, 0.95)
                end
                local highlighted = isWearing or isAutoActive
                entry.nameFS:SetText("|c" .. rar.hex .. def.cosmetic.name .. "|r")
                entry.subFS:SetText("|cffb8a484" .. def.name .. " • " .. def.category .. "|r")
                if isWearing then
                    entry.statusFS:SetText("|cff6ee87a[Wearing]|r")
                elseif isAutoActive then
                    entry.statusFS:SetText("|cff6ee87a[Auto]|r")
                else
                    entry.statusFS:SetText("|cffffd166Unlocked|r")
                end
                entry.barFill:SetSize(math.max(2, math.floor(entry.barMaxW * ratio + 0.5)), 8)
                entry.barFill:SetColorTexture(highlighted and 0.36 or rar.r, highlighted and 0.82 or rar.g, highlighted and 0.42 or rar.b, 0.95)
                if highlighted then
                    entry.bg:SetColorTexture(P.cardActiveBg[1], P.cardActiveBg[2], P.cardActiveBg[3], P.cardActiveBg[4])
                    entry.border:SetColorTexture(0.95, 0.80, 0.34, 1.0)
                else
                    entry.bg:SetColorTexture(P.cardBg[1], P.cardBg[2], P.cardBg[3], P.cardBg[4])
                    entry.border:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 0.88)
                end
            else
                if entry.icon.SetVertexColor then entry.icon:SetVertexColor(0.18, 0.18, 0.20, 1) end
                entry.icon:SetAlpha(0.60)
                if entry.iconSocketBorder then
                    entry.iconSocketBorder:SetColorTexture(rar.r * 0.55, rar.g * 0.55, rar.b * 0.55, 0.72)
                end
                entry.nameFS:SetText("|c" .. mutedRarityHex(rar) .. def.cosmetic.name .. "|r")
                entry.subFS:SetText("|cff777777" .. def.name .. " • " .. rar.name .. "|r")
                entry.statusFS:SetText("|cffaaaaaa" .. formatNum(cur) .. " / " .. formatNum(target) .. "|r")
                entry.barFill:SetSize(math.max(2, math.floor(entry.barMaxW * ratio + 0.5)), 8)
                entry.barFill:SetColorTexture(rar.r * 0.75, rar.g * 0.75, rar.b * 0.75, 0.85)
                entry.bg:SetColorTexture(P.cardBg[1], P.cardBg[2], P.cardBg[3], 0.78)
                entry.border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.75)
            end
            entry.btn:Show()
        else
            entry.def = nil
            entry.btn:Hide()
        end
    end

    if updateScrollThumb then
        updateScrollThumb(total, VISIBLE_ROWS, scrollOffset)
    end

    -- Refresh owned row tooltip after scrolling or clicking
    if GameTooltip and GameTooltip.IsShown and GameTooltip:IsShown() and GameTooltip.IsOwned then
        for i = 1, VISIBLE_ROWS do
            local entry = rows[i]
            if entry and entry.btn and GameTooltip:IsOwned(entry.btn) then
                if entry.def then
                    showRowTooltip(entry)
                else
                    GameTooltip:Hide()
                end
                break
            end
        end
    end
end

function WardrobeUI.Show()
    WardrobeUI.Init()
    WardrobeUI.Refresh()
    if frame then
        frame:Show()
    end
end

function WardrobeUI.Hide()
    if frame then
        frame:Hide()
    end
end

function WardrobeUI.Toggle()
    if WardrobeUI.IsShown() then
        WardrobeUI.Hide()
    else
        WardrobeUI.Show()
    end
end

---@return boolean
function WardrobeUI.IsShown()
    return (frame and frame.IsShown and frame:IsShown()) and true or false
end
