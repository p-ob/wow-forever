---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiMilestonesUIModule
---@diagnostic disable-next-line: missing-fields
local MilestonesUI = {}
ns.MilestonesUI = MilestonesUI

local VISIBLE_ROWS = 6
local ROW_W = 304
local ROW_H = 54
local ROW_GAP = 6
local LIST_TOP_Y = -42
local SCROLL_TRACK_H = (VISIBLE_ROWS * ROW_H) + ((VISIBLE_ROWS - 1) * ROW_GAP)
local DETAIL_X = 14 + ROW_W + 6 + 12 + 10
local DETAIL_W = 594 - DETAIL_X - 14 -- 234px
local DETAIL_H = SCROLL_TRACK_H

local RARITY_CYCLE = { "all", "poor", "common", "uncommon", "rare", "epic", "legendary" }

local frame = nil
local countFS = nil
local statusBtns = {}
local rarityBtn = nil
local emptyFS = nil
local rows = {}
local updateScrollThumb = nil
local detailPane = nil

---@type "all"|"unlocked"|"in_progress"
local statusFilter = "all"
---@type "all"|AzerotchiMilestoneRarity
local rarityFilter = "all"
local scrollOffset = 0
---@type AzerotchiMilestoneDef[]
local filteredList = {}
---@type string?
local selectedMilestoneId = nil
---@type string?
local highlightedMilestoneId = nil
local highlightToken = 0
local HIGHLIGHT_DURATION_SEC = 3.5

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
---@return AzerotchiRarityDef
local function getDefRarity(def)
    if ns.Milestones and ns.Milestones.GetRarityDef then
        return ns.Milestones.GetRarityDef(def)
    end
    return { id = "common", name = "Common", rank = 2, hex = "ffffffff", r = 1, g = 1, b = 1 }
end

---@param rar AzerotchiRarityDef
---@return string
local function mutedRarityHex(rar)
    local r = math.floor(((rar.r * 0.55) + 0.24) * 255 + 0.5)
    local g = math.floor(((rar.g * 0.55) + 0.24) * 255 + 0.5)
    local b = math.floor(((rar.b * 0.55) + 0.24) * 255 + 0.5)
    return string.format("ff%02x%02x%02x", math.min(255, r), math.min(255, g), math.min(255, b))
end

---@param n integer
---@return string
local function formatNum(n)
    if ns.Milestones and ns.Milestones.FormatNumber then
        return ns.Milestones.FormatNumber(n)
    end
    return tostring(n)
end

---@param ts? number
---@return string?
local function formatEarnedDate(ts)
    if type(ts) ~= "number" or ts <= 0 or type(date) ~= "function" then
        return nil
    end
    local ok, str = pcall(date, "%Y-%m-%d", ts)
    if ok and type(str) == "string" and str ~= "" then
        return str
    end
    return nil
end

local function showRowTooltip(entry)
    ---@type AzerotchiMilestoneDef?
    local def = entry and entry.def or nil
    if not GameTooltip or not def or not entry.btn then
        return
    end
    local pet = ns.Store.GetActivePet()
    local unlocked = ns.Store.IsMilestoneUnlocked(def.id)
    local cur, target = ns.Milestones.GetProgress(def, pet)
    local rar = getDefRarity(def)

    GameTooltip:SetOwner(entry.btn, "ANCHOR_RIGHT")
    if def.hidden and not unlocked then
        GameTooltip:SetText("Hidden Milestone", rar.r, rar.g, rar.b)
        GameTooltip:AddLine(rar.name, 0.96, 0.84, 0.52, true)
        GameTooltip:AddLine("This milestone is hidden. Keep playing to unlock.", 0.82, 0.80, 0.86, true)
        GameTooltip:Show()
        return
    end

    GameTooltip:SetText(def.name, rar.r, rar.g, rar.b)
    GameTooltip:AddLine(rar.name .. " • " .. def.category, 0.96, 0.84, 0.52, true)
    GameTooltip:AddLine(def.desc, 0.9, 0.9, 0.9, true)
    if def.cosmetic then
        local rewardKind = (def.cosmetic.slot == "shell") and "Shell Finish" or "Wardrobe Cosmetic"
        GameTooltip:AddLine(rewardKind .. " Reward: |c" .. rar.hex .. def.cosmetic.name .. "|r", 0.96, 0.86, 0.58, true)
    end
    if def.rewardSpeciesId and ns.Species and ns.Species.Get then
        local sp = ns.Species.Get(def.rewardSpeciesId)
        if sp then
            GameTooltip:AddLine("Companion Reward: |c" .. rar.hex .. sp.name .. "|r", 0.96, 0.86, 0.58, true)
        end
    end
    if def.rewardToyId and ns.Assets and ns.Assets.GetToyDef then
        local toy = ns.Assets.GetToyDef(def.rewardToyId)
        if toy then
            GameTooltip:AddLine("Toy Reward: |c" .. rar.hex .. toy.name .. "|r", 0.96, 0.86, 0.58, true)
        end
    end
    if def.rewardBackdropId and ns.Assets and ns.Assets.GetBackdropInfo then
        local bg = ns.Assets.GetBackdropInfo(def.rewardBackdropId)
        if bg then
            GameTooltip:AddLine("Scenery Reward: |c" .. rar.hex .. bg.name .. "|r", 0.96, 0.86, 0.58, true)
        end
    end
    if unlocked then
        GameTooltip:AddLine("|cff6ee87aEarned account-wide!|r", 1, 1, 1, true)
        local record = ns.Store.GetMilestoneRecord(def.id)
        local earners = record and formatEarners(record) or {}
        if #earners > 0 then
            GameTooltip:AddLine("Earned by: " .. table.concat(earners, ", "), 0.72, 0.82, 0.96, true)
        end
    else
        GameTooltip:AddLine("Progress: " .. formatNum(cur) .. " / " .. formatNum(target), 0.78, 0.78, 0.78, true)
    end
    GameTooltip:Show()
end

local function createRow(parent, slotIndex)
    local y = LIST_TOP_Y - ((slotIndex - 1) * (ROW_H + ROW_GAP))
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(ROW_W, ROW_H)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, y)

    local bg, border = ns.ThemeUI.ApplyCardChrome(btn, false)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(bg)
    hl:SetColorTexture(0.96, 0.80, 0.38, 0.10)

    local focusGlow = btn:CreateTexture(nil, "ARTWORK")
    focusGlow:SetAllPoints(bg)
    focusGlow:SetColorTexture(0.96, 0.80, 0.38, 0.14)
    focusGlow:Hide()

    local iconSocketBorder = btn:CreateTexture(nil, "BORDER")
    iconSocketBorder:SetSize(38, 38)
    iconSocketBorder:SetPoint("LEFT", btn, "LEFT", 7, 0)
    iconSocketBorder:SetColorTexture(0.45, 0.36, 0.22, 0.85)

    local iconSocket = btn:CreateTexture(nil, "ARTWORK")
    iconSocket:SetSize(34, 34)
    iconSocket:SetPoint("CENTER", iconSocketBorder, "CENTER", 0, 0)
    iconSocket:SetColorTexture(0.06, 0.05, 0.04, 0.96)

    local icon = btn:CreateTexture(nil, "OVERLAY")
    icon:SetSize(30, 30)
    icon:SetPoint("CENTER", iconSocket, "CENTER", 0, 0)

    local nameFS = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nameFS:SetPoint("TOPLEFT", iconSocketBorder, "TOPRIGHT", 8, -1)
    nameFS:SetPoint("RIGHT", btn, "RIGHT", -62, 0)
    nameFS:SetJustifyH("LEFT")
    if nameFS.SetWordWrap then nameFS:SetWordWrap(false) end

    local statusFS = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    statusFS:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -8, -8)
    statusFS:SetJustifyH("RIGHT")

    local subFS = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subFS:SetPoint("TOPLEFT", nameFS, "BOTTOMLEFT", 0, -2)
    subFS:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
    subFS:SetJustifyH("LEFT")
    if subFS.SetWordWrap then subFS:SetWordWrap(false) end

    local barBg = btn:CreateTexture(nil, "BORDER")
    barBg:SetSize(ROW_W - 62, 6)
    barBg:SetPoint("BOTTOMLEFT", iconSocketBorder, "BOTTOMRIGHT", 8, 2)
    barBg:SetColorTexture(0.09, 0.08, 0.07, 1)

    local barFill = btn:CreateTexture(nil, "ARTWORK")
    barFill:SetSize(1, 6)
    barFill:SetPoint("LEFT", barBg, "LEFT", 0, 0)
    barFill:SetColorTexture(0.84, 0.66, 0.24, 1)

    local entry = {
        btn = btn,
        bg = bg,
        border = border,
        focusGlow = focusGlow,
        iconSocketBorder = iconSocketBorder,
        icon = icon,
        nameFS = nameFS,
        subFS = subFS,
        statusFS = statusFS,
        barBg = barBg,
        barFill = barFill,
        barMaxW = ROW_W - 62,
        ---@type AzerotchiMilestoneDef?
        def = nil,
    }

    btn:SetScript("OnClick", function()
        if entry.def then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            MilestonesUI.SelectMilestone(entry.def.id)
        end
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

local function createDetailPane(parent)
    local card = CreateFrame("Frame", nil, parent)
    card:SetSize(DETAIL_W, DETAIL_H)
    card:SetPoint("TOPLEFT", parent, "TOPLEFT", DETAIL_X, LIST_TOP_Y)
    local bg, border = ns.ThemeUI.ApplyCardChrome(card, false)

    -- Subtle header wash behind icon + title
    local headerBg = card:CreateTexture(nil, "ARTWORK")
    headerBg:SetPoint("TOPLEFT", card, "TOPLEFT", 2, -2)
    headerBg:SetPoint("TOPRIGHT", card, "TOPRIGHT", -2, -2)
    headerBg:SetHeight(112)
    ns.ThemeUI.ApplyVerticalGradient(headerBg, { 0.16, 0.125, 0.095, 0.85 }, { 0.09, 0.075, 0.06, 0.25 })

    local iconBorder = card:CreateTexture(nil, "BORDER")
    iconBorder:SetSize(52, 52)
    iconBorder:SetPoint("TOP", card, "TOP", 0, -14)
    iconBorder:SetColorTexture(0.75, 0.58, 0.26, 0.92)

    local iconBg = card:CreateTexture(nil, "ARTWORK")
    iconBg:SetSize(48, 48)
    iconBg:SetPoint("CENTER", iconBorder, "CENTER", 0, 0)
    iconBg:SetColorTexture(0.06, 0.05, 0.04, 0.98)

    local icon = card:CreateTexture(nil, "OVERLAY")
    icon:SetSize(42, 42)
    icon:SetPoint("CENTER", iconBg, "CENTER", 0, 0)

    local titleFS = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleFS:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -72)
    titleFS:SetPoint("TOPRIGHT", card, "TOPRIGHT", -12, -72)
    titleFS:SetJustifyH("CENTER")

    local metaFS = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    metaFS:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -94)
    metaFS:SetPoint("TOPRIGHT", card, "TOPRIGHT", -12, -94)
    metaFS:SetJustifyH("CENTER")

    local divider = card:CreateTexture(nil, "BORDER")
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -114)
    divider:SetPoint("TOPRIGHT", card, "TOPRIGHT", -12, -114)
    divider:SetColorTexture(0.45, 0.36, 0.22, 0.55)

    local descFS = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    descFS:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -124)
    descFS:SetPoint("TOPRIGHT", card, "TOPRIGHT", -14, -124)
    descFS:SetJustifyH("LEFT")

    -- Progress block
    local progLabelFS = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    progLabelFS:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -162)
    progLabelFS:SetJustifyH("LEFT")
    progLabelFS:SetText("|cffb8a484Progress|r")

    local progValFS = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    progValFS:SetPoint("TOPRIGHT", card, "TOPRIGHT", -14, -162)
    progValFS:SetJustifyH("RIGHT")

    local progBarMaxW = DETAIL_W - 28
    local progBarBg = card:CreateTexture(nil, "BORDER")
    progBarBg:SetSize(progBarMaxW, 10)
    progBarBg:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -178)
    progBarBg:SetColorTexture(0.08, 0.07, 0.06, 1)

    local progBarFill = card:CreateTexture(nil, "ARTWORK")
    progBarFill:SetSize(2, 10)
    progBarFill:SetPoint("LEFT", progBarBg, "LEFT", 0, 0)
    progBarFill:SetColorTexture(0.84, 0.66, 0.24, 1)

    -- Reward sub-card (shown only when milestone grants a cosmetic, shell finish, or species)
    local rewardCard = CreateFrame("Frame", nil, card)
    rewardCard:SetSize(DETAIL_W - 24, 78)
    rewardCard:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -198)
    local rBg, rBorder = ns.ThemeUI.ApplyCardChrome(rewardCard, false)
    ns.ThemeUI.SetCardFill(rBg, 0.09, 0.075, 0.06, 0.85)
    rBorder:SetColorTexture(0.55, 0.43, 0.24, 0.65)

    local rewardHdrFS = rewardCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rewardHdrFS:SetPoint("TOPLEFT", rewardCard, "TOPLEFT", 10, -8)
    rewardHdrFS:SetText("|cffffd166Reward|r")

    local rewardTextFS = rewardCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rewardTextFS:SetPoint("TOPLEFT", rewardCard, "TOPLEFT", 10, -24)
    rewardTextFS:SetPoint("TOPRIGHT", rewardCard, "TOPRIGHT", -10, -24)
    rewardTextFS:SetJustifyH("LEFT")

    local rewardActionTarget = nil
    local rewardBtn = ns.ThemeUI.CreateButton(rewardCard, DETAIL_W - 44, 22, "Open in Wardrobe", "default", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        if rewardActionTarget == "wardrobe" or rewardActionTarget == "toybox" then
            if ns.HubUI and ns.HubUI.Show then
                ns.HubUI.Show("wardrobe")
            elseif ns.WardrobeUI and ns.WardrobeUI.Show then
                ns.WardrobeUI.Show()
            end
        elseif rewardActionTarget == "backdrop" then
            if ns.HubUI and ns.HubUI.Show then
                ns.HubUI.Show("shell")
            elseif ns.BackdropUI and ns.BackdropUI.Show then
                ns.BackdropUI.Show()
            end
        elseif rewardActionTarget == "adoption" then
            if ns.AdoptionUI and ns.AdoptionUI.Show then
                ns.AdoptionUI.Show()
            end
        end
    end)
    rewardBtn:SetPoint("BOTTOM", rewardCard, "BOTTOM", 0, 8)
    rewardBtn:Hide()

    -- Earned metadata block at bottom
    local earnedDateFS = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    earnedDateFS:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -292)
    earnedDateFS:SetPoint("TOPRIGHT", card, "TOPRIGHT", -14, -292)
    earnedDateFS:SetJustifyH("LEFT")

    local earnersHitBtn = CreateFrame("Button", nil, card)
    earnersHitBtn:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -308)
    earnersHitBtn:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -14, 8)
    earnersHitBtn:EnableMouse(true)

    local earnersFS = earnersHitBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    earnersFS:SetPoint("TOPLEFT", earnersHitBtn, "TOPLEFT", 0, 0)
    earnersFS:SetPoint("BOTTOMRIGHT", earnersHitBtn, "BOTTOMRIGHT", 0, 0)
    earnersFS:SetJustifyH("LEFT")
    if earnersFS.SetJustifyV then earnersFS:SetJustifyV("TOP") end

    ---@type string[]
    local fullEarnersList = {}
    earnersHitBtn:SetScript("OnEnter", function()
        if not GameTooltip or #fullEarnersList == 0 then
            return
        end
        GameTooltip:SetOwner(earnersHitBtn, "ANCHOR_RIGHT")
        GameTooltip:SetText("Earned By (" .. tostring(#fullEarnersList) .. ")", 0.96, 0.84, 0.52)
        for i = 1, #fullEarnersList do
            GameTooltip:AddLine(fullEarnersList[i], 0.82, 0.88, 0.98, true)
        end
        GameTooltip:Show()
    end)
    earnersHitBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    earnersHitBtn:Hide()

    local emptyDetailFS = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyDetailFS:SetPoint("CENTER", card, "CENTER", 0, 0)
    emptyDetailFS:SetText("|cff9d8c78Select a milestone\nto view details.|r")
    emptyDetailFS:Hide()

    return {
        frame = card,
        bg = bg,
        border = border,
        headerBg = headerBg,
        iconBorder = iconBorder,
        iconBg = iconBg,
        icon = icon,
        titleFS = titleFS,
        metaFS = metaFS,
        divider = divider,
        descFS = descFS,
        progLabelFS = progLabelFS,
        progValFS = progValFS,
        progBarBg = progBarBg,
        progBarFill = progBarFill,
        progBarMaxW = progBarMaxW,
        rewardCard = rewardCard,
        rewardHdrFS = rewardHdrFS,
        rewardTextFS = rewardTextFS,
        rewardBtn = rewardBtn,
        setRewardAction = function(target, label)
            rewardActionTarget = target
            if target and label then
                if rewardBtn._txt then rewardBtn._txt:SetText(label) end
                rewardBtn:Show()
            else
                rewardBtn:Hide()
            end
        end,
        earnedDateFS = earnedDateFS,
        earnersHitBtn = earnersHitBtn,
        earnersFS = earnersFS,
        setFullEarners = function(list)
            fullEarnersList = list or {}
        end,
        emptyDetailFS = emptyDetailFS,
    }
end

local function refreshDetailPane(def, pet)
    if not detailPane then
        return
    end
    local d = detailPane
    local P = ns.ThemeUI.PALETTE

    if not def then
        d.iconBorder:Hide()
        d.iconBg:Hide()
        d.icon:Hide()
        d.titleFS:Hide()
        d.metaFS:Hide()
        d.divider:Hide()
        d.descFS:Hide()
        d.progLabelFS:Hide()
        d.progValFS:Hide()
        d.progBarBg:Hide()
        d.progBarFill:Hide()
        d.rewardCard:Hide()
        d.earnedDateFS:Hide()
        d.earnersHitBtn:Hide()
        d.setFullEarners(nil)
        d.emptyDetailFS:Show()
        d.border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.80)
        return
    end

    d.emptyDetailFS:Hide()
    d.iconBorder:Show()
    d.iconBg:Show()
    d.icon:Show()
    d.titleFS:Show()
    d.metaFS:Show()
    d.divider:Show()
    d.descFS:Show()
    d.progLabelFS:Show()
    d.progValFS:Show()
    d.progBarBg:Show()
    d.progBarFill:Show()

    local unlocked = ns.Store.IsMilestoneUnlocked(def.id)
    local rar = getDefRarity(def)
    local cur, target = ns.Milestones.GetProgress(def, pet)
    local ratio = unlocked and 1 or ((target > 0) and math.min(1, cur / target) or 0)

    if def.hidden and not unlocked then
        local lockTex, lu1, lu2, lv1, lv2, lFilter = ns.Assets.GetOverlayTexCoords("lock_closed")
        if lockTex then
            d.icon:SetTexture(lockTex, "CLAMP", "CLAMP", lFilter or "NEAREST")
            d.icon:SetTexCoord(lu1, lu2, lv1, lv2)
        end
        if d.icon.SetVertexColor then d.icon:SetVertexColor(0.84, 0.82, 0.88, 1) end
        d.icon:SetAlpha(0.90)
        d.iconBorder:SetColorTexture(rar.r * 0.65, rar.g * 0.65, rar.b * 0.65, 0.85)
        d.border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.85)
        d.titleFS:SetText("|c" .. mutedRarityHex(rar) .. "Hidden Milestone|r")
        d.metaFS:SetText("|c" .. mutedRarityHex(rar) .. rar.name .. "|r • |cff8a8296Hidden|r")
        d.descFS:SetText("|cff9a92a8This milestone is hidden. Keep playing with your companion across Azeroth to discover it!|r")
        d.progValFS:SetText("|cff8a8296???|r")
        d.progBarFill:SetSize(2, 10)
        d.progBarFill:SetColorTexture(rar.r * 0.35, rar.g * 0.35, rar.b * 0.35, 0.38)
        d.rewardCard:Hide()
        d.setRewardAction(nil, nil)
        d.earnedDateFS:Hide()
        d.earnersHitBtn:Hide()
        d.setFullEarners(nil)
        return
    end

    local tex, u1, u2, v1, v2, iconFilter = ns.Milestones.GetIconTexCoords(def)
    if tex then
        local filter = iconFilter or ((tex == ns.Assets.TEXTURES.milestoneIcons or (def.cosmetic and def.cosmetic.shellFinishId)) and "LINEAR" or "NEAREST")
        d.icon:SetTexture(tex, "CLAMP", "CLAMP", filter)
        d.icon:SetTexCoord(u1, u2, v1, v2)
    end

    local metaTags = { rar.name, def.category }
    if def.hidden then
        metaTags[#metaTags + 1] = "Hidden"
    end

    if unlocked then
        if d.icon.SetVertexColor then d.icon:SetVertexColor(1, 1, 1, 1) end
        d.icon:SetAlpha(1.0)
        d.iconBorder:SetColorTexture(rar.r, rar.g, rar.b, 0.98)
        d.border:SetColorTexture(rar.r * 0.78, rar.g * 0.78, rar.b * 0.78, 0.90)
        d.titleFS:SetText("|c" .. rar.hex .. def.name .. "|r")
        d.metaFS:SetText("|cffb8a484" .. table.concat(metaTags, " • ") .. "|r")
        d.descFS:SetText("|cffeae2d6" .. (def.desc or "") .. "|r")
        d.progValFS:SetText("|cff6ee87a" .. formatNum(target) .. " / " .. formatNum(target) .. " (Earned)|r")
        d.progBarFill:SetSize(d.progBarMaxW, 10)
        d.progBarFill:SetColorTexture(rar.r, rar.g, rar.b, 0.95)
    else
        if d.icon.SetVertexColor then d.icon:SetVertexColor(0.32, 0.32, 0.35, 1) end
        d.icon:SetAlpha(0.75)
        d.iconBorder:SetColorTexture(rar.r * 0.55, rar.g * 0.55, rar.b * 0.55, 0.78)
        d.border:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 0.85)
        d.titleFS:SetText("|c" .. mutedRarityHex(rar) .. def.name .. "|r")
        d.metaFS:SetText("|cff9d8c78" .. table.concat(metaTags, " • ") .. "|r")
        d.descFS:SetText("|cffc4b8a6" .. (def.desc or "") .. "|r")
        d.progValFS:SetText("|cffd6c8b0" .. formatNum(cur) .. " / " .. formatNum(target) .. "|r")
        d.progBarFill:SetSize(math.max(2, math.floor(d.progBarMaxW * ratio + 0.5)), 10)
        d.progBarFill:SetColorTexture(rar.r * 0.75, rar.g * 0.75, rar.b * 0.75, 0.85)
    end

    -- Reward sub-card
    local rewardLines = {}
    local actionTarget = nil
    local actionLabel = nil
    if def.cosmetic then
        local isShell = (def.cosmetic.slot == "shell")
        local kind = isShell and "Shell" or "Cosmetic"
        rewardLines[#rewardLines + 1] = kind .. ": |c" .. rar.hex .. def.cosmetic.name .. "|r"
        if unlocked then
            actionTarget = isShell and "backdrop" or "wardrobe"
            actionLabel = isShell and "Open in Scenery" or "Open in Wardrobe"
        end
    end
    if def.rewardSpeciesId and ns.Species and ns.Species.Get then
        local sp = ns.Species.Get(def.rewardSpeciesId)
        if sp then
            rewardLines[#rewardLines + 1] = "Companion: |c" .. rar.hex .. sp.name .. "|r"
            if unlocked and not actionTarget then
                actionTarget = "adoption"
                actionLabel = "Open in Adoption"
            end
        end
    end
    if def.rewardToyId and ns.Assets and ns.Assets.GetToyDef then
        local toy = ns.Assets.GetToyDef(def.rewardToyId)
        if toy then
            rewardLines[#rewardLines + 1] = "Toy: |c" .. rar.hex .. toy.name .. "|r"
            if unlocked and not actionTarget then
                actionTarget = "toybox"
                actionLabel = "View in Toy Box"
            end
        end
    end
    if def.rewardBackdropId and ns.Assets and ns.Assets.GetBackdropInfo then
        local bg = ns.Assets.GetBackdropInfo(def.rewardBackdropId)
        if bg then
            rewardLines[#rewardLines + 1] = "Scenery: |c" .. rar.hex .. bg.name .. "|r"
            if unlocked and not actionTarget then
                actionTarget = "backdrop"
                actionLabel = "Open in Scenery"
            end
        end
    end

    local rewardCardH = 0
    if #rewardLines > 0 then
        d.rewardTextFS:SetText(table.concat(rewardLines, "\n"))
        if #rewardLines >= 2 then
            rewardCardH = actionTarget and 96 or 68
        else
            rewardCardH = actionTarget and 78 or 54
        end
        d.rewardCard:SetHeight(rewardCardH)
        d.setRewardAction(actionTarget, actionLabel)
        d.rewardCard:Show()
    else
        d.setRewardAction(nil, nil)
        d.rewardCard:Hide()
    end

    -- Earned date & earners list
    local earnedAnchorY = (#rewardLines > 0) and (-198 - rewardCardH - 10) or -204
    if unlocked then
        local record = ns.Store.GetMilestoneRecord(def.id)
        local dateStr = record and formatEarnedDate(record.unlockedAt) or nil
        d.earnedDateFS:ClearAllPoints()
        d.earnedDateFS:SetPoint("TOPLEFT", d.frame, "TOPLEFT", 14, earnedAnchorY)
        d.earnedDateFS:SetPoint("TOPRIGHT", d.frame, "TOPRIGHT", -14, earnedAnchorY)
        d.earnedDateFS:SetText(dateStr and ("|cff6ee87aEarned " .. dateStr .. "|r") or "|cff6ee87aEarned account-wide!|r")
        d.earnedDateFS:Show()

        local earners = record and formatEarners(record) or {}
        if #earners > 0 then
            local maxPreview = (#rewardLines > 0) and 2 or 4
            local previewText
            if #earners > maxPreview then
                local shown = {}
                for i = 1, maxPreview do
                    shown[i] = earners[i]
                end
                previewText = table.concat(shown, ", ") .. " |cffb8a484(+" .. tostring(#earners - maxPreview) .. " more)|r"
            else
                previewText = table.concat(earners, ", ")
            end
            d.setFullEarners(earners)
            d.earnersHitBtn:ClearAllPoints()
            d.earnersHitBtn:SetPoint("TOPLEFT", d.frame, "TOPLEFT", 14, earnedAnchorY - 16)
            d.earnersHitBtn:SetPoint("BOTTOMRIGHT", d.frame, "BOTTOMRIGHT", -14, 8)
            d.earnersFS:SetText("|cff88b4e6Earned by:|r " .. previewText)
            d.earnersHitBtn:Show()
        else
            d.setFullEarners(nil)
            d.earnersHitBtn:Hide()
        end
    else
        d.earnedDateFS:Hide()
        d.setFullEarners(nil)
        d.earnersHitBtn:Hide()
    end
end

local function buildFrame(parent)
    local host = parent or (ns.HubUI and ns.HubUI.GetContentHost and ns.HubUI.GetContentHost()) or UIParent
    local f = CreateFrame("Frame", "AzerotchiMilestonesFrame", host)
    if host ~= UIParent then
        f:SetAllPoints(host)
    else
        f:SetSize(594, 410)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    f:EnableMouse(true)

    -- Filter bar: Status tabs + Rarity cycle button + earned count
    local statusDefs = {
        { id = "all", label = "All", w = 46 },
        { id = "unlocked", label = "Earned", w = 64 },
        { id = "in_progress", label = "Locked", w = 64 },
    }
    statusBtns = {}
    local curX = 14
    for i = 1, #statusDefs do
        local sd = statusDefs[i]
        local b = ns.ThemeUI.CreateButton(f, sd.w, 24, sd.label, "tab", function()
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            MilestonesUI.SetStatusFilter(sd.id)
        end)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", curX, -10)
        curX = curX + sd.w + 6
        statusBtns[sd.id] = b
    end

    rarityBtn = ns.ThemeUI.CreateButton(f, 130, 24, "Rarity: All", "default", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        local nextIdx = 1
        for i = 1, #RARITY_CYCLE do
            if RARITY_CYCLE[i] == rarityFilter then
                nextIdx = (i % #RARITY_CYCLE) + 1
                break
            end
        end
        MilestonesUI.SetRarityFilter(RARITY_CYCLE[nextIdx])
    end)
    rarityBtn:SetPoint("TOPLEFT", f, "TOPLEFT", curX + 2, -10)

    countFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countFS:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -15)
    countFS:SetJustifyH("RIGHT")
    countFS:SetText("0 / 46 Earned")

    emptyFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyFS:SetPoint("CENTER", f, "TOPLEFT", 14 + (ROW_W * 0.5), LIST_TOP_Y - (SCROLL_TRACK_H * 0.5))
    emptyFS:SetText("|cff9d8c78No milestones match this filter.|r")
    emptyFS:Hide()

    rows = {}
    for i = 1, VISIBLE_ROWS do
        rows[i] = createRow(f, i)
    end

    local scrollBar
    scrollBar, _, updateScrollThumb = ns.ThemeUI.CreateScrollbar(f, {
        width = 12,
        height = SCROLL_TRACK_H,
        getMaxOffset = function() return math.max(0, #filteredList - VISIBLE_ROWS) end,
        getOffset = function() return scrollOffset end,
        setOffset = function(v) MilestonesUI.SetScrollOffset(v) end,
    })
    scrollBar:SetPoint("TOPLEFT", f, "TOPLEFT", 14 + ROW_W + 6, LIST_TOP_Y)

    detailPane = createDetailPane(f)

    if f.EnableMouseWheel then
        f:EnableMouseWheel(true)
    end
    f:SetScript("OnMouseWheel", function(_, delta)
        if delta > 0 then
            MilestonesUI.SetScrollOffset(scrollOffset - 1)
        elseif delta < 0 then
            MilestonesUI.SetScrollOffset(scrollOffset + 1)
        end
    end)

    f._rows = rows
    f._detailPane = detailPane
    f._statusBtns = statusBtns
    f._rarityBtn = rarityBtn
    f._countFS = countFS
    f._scrollTrack = scrollBar
    f:Hide()
    return f
end

---@param parent? any
function MilestonesUI.Init(parent)
    if frame then
        return
    end
    frame = buildFrame(parent)
end

---@param shown boolean
function MilestonesUI.SetPanelVisible(shown)
    if not frame then
        return
    end
    if shown then
        frame:Show()
    else
        highlightedMilestoneId = nil
        frame:Hide()
    end
end

---@param filter "all"|"unlocked"|"in_progress"
function MilestonesUI.SetStatusFilter(filter)
    if filter == "unlocked" or filter == "in_progress" then
        statusFilter = filter
    else
        statusFilter = "all"
    end
    highlightedMilestoneId = nil
    scrollOffset = 0
    MilestonesUI.Refresh()
end

---@return "all"|"unlocked"|"in_progress"
function MilestonesUI.GetStatusFilter()
    return statusFilter
end

---@param rarity "all"|AzerotchiMilestoneRarity
function MilestonesUI.SetRarityFilter(rarity)
    if rarity == "all" or (ns.Milestones and ns.Milestones.RARITIES and ns.Milestones.RARITIES[rarity]) then
        rarityFilter = rarity
    else
        rarityFilter = "all"
    end
    highlightedMilestoneId = nil
    scrollOffset = 0
    MilestonesUI.Refresh()
end

---@return "all"|AzerotchiMilestoneRarity
function MilestonesUI.GetRarityFilter()
    return rarityFilter
end

---@param offset integer
function MilestonesUI.SetScrollOffset(offset)
    local maxOffset = math.max(0, #filteredList - VISIBLE_ROWS)
    if offset < 0 then
        offset = 0
    elseif offset > maxOffset then
        offset = maxOffset
    end
    scrollOffset = offset
    MilestonesUI.Refresh()
end

---@return integer
function MilestonesUI.GetScrollOffset()
    return scrollOffset
end

---@param milestoneId? string
function MilestonesUI.SelectMilestone(milestoneId)
    if type(milestoneId) == "string" and ns.Milestones and ns.Milestones.Get and ns.Milestones.Get(milestoneId) then
        selectedMilestoneId = milestoneId
    else
        selectedMilestoneId = nil
    end
    highlightedMilestoneId = nil
    MilestonesUI.Refresh()
end

---@return string?
function MilestonesUI.GetSelectedMilestoneId()
    return selectedMilestoneId
end

function MilestonesUI.Refresh()
    if not frame then
        return
    end
    local pet = ns.Store.GetActivePet()
    local unlockedCount, totalCount = ns.Store.GetUnlockedMilestoneCount()
    if countFS then
        countFS:SetText("|cffd6c8b0" .. tostring(unlockedCount) .. " / " .. tostring(totalCount) .. " Earned|r")
    end

    for id, btn in pairs(statusBtns) do
        if btn and btn.SetTabActive then
            btn:SetTabActive(id == statusFilter)
        end
    end
    if rarityBtn and rarityBtn._txt then
        if rarityFilter == "all" then
            rarityBtn._txt:SetText("Rarity: All")
        else
            local rar = ns.Milestones.GetRarityDef(rarityFilter)
            rarityBtn._txt:SetText("Rarity: |c" .. rar.hex .. rar.name .. "|r")
        end
    end

    filteredList = {}
    local sortMeta = {}
    local catalog = (ns.Milestones and ns.Milestones.CATALOG) or {}
    for i = 1, #catalog do
        local def = catalog[i]
        local unlocked = ns.Store.IsMilestoneUnlocked(def.id)
        local passStatus = (statusFilter == "all")
            or (statusFilter == "unlocked" and unlocked)
            or (statusFilter == "in_progress" and not unlocked)
        local rar = getDefRarity(def)
        local passRarity = (rarityFilter == "all") or (rar.id == rarityFilter)
        if passStatus and passRarity then
            local rec = unlocked and ns.Store.GetMilestoneRecord(def.id) or nil
            local unlockedAt = (type(rec) == "table" and tonumber(rec.unlockedAt)) or 0
            sortMeta[def] = {
                bucket = unlocked and 1 or (def.hidden and 3 or 2),
                rank = rar.rank or 0,
                unlockedAt = unlockedAt,
                idx = i,
            }
            filteredList[#filteredList + 1] = def
        end
    end
    table.sort(filteredList, function(a, b)
        local ma, mb = sortMeta[a], sortMeta[b]
        if ma.bucket ~= mb.bucket then
            return ma.bucket < mb.bucket
        end
        if ma.rank ~= mb.rank then
            return ma.rank < mb.rank
        end
        if ma.unlockedAt ~= mb.unlockedAt then
            return ma.unlockedAt > mb.unlockedAt
        end
        return ma.idx < mb.idx
    end)

    local total = #filteredList
    local maxOffset = math.max(0, total - VISIBLE_ROWS)
    if scrollOffset > maxOffset then
        scrollOffset = maxOffset
    elseif scrollOffset < 0 then
        scrollOffset = 0
    end

    -- Keep detail pane synced to a valid milestone in the current filtered list
    local selectedDef = nil
    if selectedMilestoneId then
        for i = 1, total do
            if filteredList[i].id == selectedMilestoneId then
                selectedDef = filteredList[i]
                break
            end
        end
    end
    if not selectedDef and total > 0 then
        selectedDef = filteredList[1]
        selectedMilestoneId = selectedDef.id
    elseif total == 0 then
        selectedMilestoneId = nil
    end

    if emptyFS then
        if total == 0 then emptyFS:Show() else emptyFS:Hide() end
    end

    local P = ns.ThemeUI.PALETTE
    for i = 1, VISIBLE_ROWS do
        local entry = rows[i]
        local def = filteredList[scrollOffset + i]
        if def then
            entry.def = def
            local unlocked = ns.Store.IsMilestoneUnlocked(def.id)
            local rar = getDefRarity(def)
            local cur, target = ns.Milestones.GetProgress(def, pet)
            local ratio = unlocked and 1 or ((target > 0) and math.min(1, cur / target) or 0)
            local isHighlighted = (highlightedMilestoneId ~= nil and def.id == highlightedMilestoneId)
            local isSelected = (selectedMilestoneId ~= nil and def.id == selectedMilestoneId)

            local tex, u1, u2, v1, v2, iconFilter = ns.Milestones.GetIconTexCoords(def)
            if tex then
                local filter = iconFilter or ((tex == ns.Assets.TEXTURES.milestoneIcons or (def.cosmetic and def.cosmetic.shellFinishId)) and "LINEAR" or "NEAREST")
                entry.icon:SetTexture(tex, "CLAMP", "CLAMP", filter)
                entry.icon:SetTexCoord(u1, u2, v1, v2)
            end

            local rewardBits = {}
            if def.cosmetic then
                rewardBits[#rewardBits + 1] = "|cffffd166Reward: " .. def.cosmetic.name .. "|r"
            end
            if def.rewardSpeciesId and ns.Species and ns.Species.Get then
                local sp = ns.Species.Get(def.rewardSpeciesId)
                if sp then
                    rewardBits[#rewardBits + 1] = "|cffffd166Companion: " .. sp.name .. "|r"
                end
            end
            if def.rewardToyId and ns.Assets and ns.Assets.GetToyDef then
                local toy = ns.Assets.GetToyDef(def.rewardToyId)
                if toy then
                    rewardBits[#rewardBits + 1] = "|cffffd166Toy: " .. toy.name .. "|r"
                end
            end
            local rewardTag = (#rewardBits > 0) and (" • " .. table.concat(rewardBits, " • ")) or ""

            if def.hidden and not unlocked then
                local lockTex, lu1, lu2, lv1, lv2, lFilter = ns.Assets.GetOverlayTexCoords("lock_closed")
                if lockTex then
                    entry.icon:SetTexture(lockTex, "CLAMP", "CLAMP", lFilter or "NEAREST")
                    entry.icon:SetTexCoord(lu1, lu2, lv1, lv2)
                end
                if entry.icon.SetVertexColor then entry.icon:SetVertexColor(0.84, 0.82, 0.88, 1) end
                entry.icon:SetAlpha(0.88)
                entry.iconSocketBorder:SetColorTexture(rar.r * 0.65, rar.g * 0.65, rar.b * 0.65, 0.82)
                entry.nameFS:SetText("|c" .. mutedRarityHex(rar) .. "Hidden Milestone|r")
                entry.subFS:SetText("|c" .. mutedRarityHex(rar) .. rar.name .. "|r • |cff8a8296This milestone is hidden. Keep playing to unlock.|r")
                entry.statusFS:SetText("|cff8a8296Hidden|r")
                entry.barFill:SetSize(1, 6)
                entry.barFill:SetColorTexture(rar.r * 0.35, rar.g * 0.35, rar.b * 0.35, 0.35)
                ns.ThemeUI.SetCardFill(entry.bg, P.cardBg[1], P.cardBg[2], P.cardBg[3], 0.72)
                entry.border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.70)
            elseif unlocked then
                if entry.icon.SetVertexColor then entry.icon:SetVertexColor(1, 1, 1, 1) end
                entry.icon:SetAlpha(1.0)
                entry.iconSocketBorder:SetColorTexture(rar.r, rar.g, rar.b, 0.95)
                entry.nameFS:SetText("|c" .. rar.hex .. def.name .. "|r")
                entry.subFS:SetText("|cffb8a484" .. rar.name .. " • " .. def.category .. "|r" .. rewardTag)
                entry.statusFS:SetText("|cff6ee87aEarned|r")
                entry.barFill:SetSize(math.max(2, math.floor(entry.barMaxW * ratio + 0.5)), 6)
                entry.barFill:SetColorTexture(rar.r, rar.g, rar.b, 0.95)
                ns.ThemeUI.SetCardFill(entry.bg, P.cardBg[1], P.cardBg[2], P.cardBg[3], P.cardBg[4])
                entry.border:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 0.88)
            else
                if entry.icon.SetVertexColor then entry.icon:SetVertexColor(0.24, 0.24, 0.26, 1) end
                entry.icon:SetAlpha(0.65)
                entry.iconSocketBorder:SetColorTexture(rar.r * 0.55, rar.g * 0.55, rar.b * 0.55, 0.72)
                entry.nameFS:SetText("|c" .. mutedRarityHex(rar) .. def.name .. "|r")
                entry.subFS:SetText("|cff777777" .. rar.name .. " • " .. def.category .. "|r" .. rewardTag)
                entry.statusFS:SetText("|cffaaaaaa" .. formatNum(cur) .. " / " .. formatNum(target) .. "|r")
                entry.barFill:SetSize(math.max(2, math.floor(entry.barMaxW * ratio + 0.5)), 6)
                entry.barFill:SetColorTexture(rar.r * 0.75, rar.g * 0.75, rar.b * 0.75, 0.85)
                ns.ThemeUI.SetCardFill(entry.bg, P.cardBg[1], P.cardBg[2], P.cardBg[3], 0.78)
                entry.border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.75)
            end

            if entry.focusGlow then
                if isHighlighted then
                    entry.focusGlow:SetColorTexture(rar.r, rar.g, rar.b, 0.18)
                    entry.focusGlow:Show()
                    entry.border:SetColorTexture(rar.r, rar.g, rar.b, 1.0)
                elseif isSelected then
                    entry.focusGlow:SetColorTexture(0.96, 0.80, 0.38, 0.09)
                    entry.focusGlow:Show()
                    entry.border:SetColorTexture(rar.r * 0.88, rar.g * 0.88, rar.b * 0.88, 0.95)
                else
                    entry.focusGlow:Hide()
                end
            end
            entry.btn:Show()
        else
            entry.def = nil
            if entry.focusGlow then
                entry.focusGlow:Hide()
            end
            entry.btn:Hide()
        end
    end

    refreshDetailPane(selectedDef, pet)

    if updateScrollThumb then
        updateScrollThumb(total, VISIBLE_ROWS, scrollOffset)
    end

    -- Rebuild or hide any active tooltip owned by a row whose milestone changed after re-sorting/filtering
    if GameTooltip and GameTooltip.IsShown and GameTooltip:IsShown() then
        for i = 1, VISIBLE_ROWS do
            local entry = rows[i]
            if entry and entry.btn and GameTooltip.IsOwned and GameTooltip:IsOwned(entry.btn) then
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

---@return string?
function MilestonesUI.GetHighlightedMilestoneId()
    return highlightedMilestoneId
end

---Opens the Milestones tab, resets filters if needed, scrolls directly to `milestoneId`,
---selects it in the right-hand detail pane, and temporarily highlights its row.
---@param milestoneId string
---@return boolean found
function MilestonesUI.FocusMilestone(milestoneId)
    if type(milestoneId) ~= "string" or not (ns.Milestones and ns.Milestones.Get and ns.Milestones.Get(milestoneId)) then
        MilestonesUI.Show()
        return false
    end

    MilestonesUI.Show()

    local foundIdx = nil
    for i = 1, #filteredList do
        if filteredList[i].id == milestoneId then
            foundIdx = i
            break
        end
    end

    if not foundIdx then
        statusFilter = "all"
        rarityFilter = "all"
        scrollOffset = 0
        MilestonesUI.Refresh()
        for i = 1, #filteredList do
            if filteredList[i].id == milestoneId then
                foundIdx = i
                break
            end
        end
    end

    if not foundIdx then
        return false
    end

    local maxOffset = math.max(0, #filteredList - VISIBLE_ROWS)
    local targetOffset = math.max(0, math.min(maxOffset, foundIdx - 2))
    scrollOffset = targetOffset
    selectedMilestoneId = milestoneId
    highlightedMilestoneId = milestoneId
    highlightToken = highlightToken + 1
    local token = highlightToken
    MilestonesUI.Refresh()

    if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
        C_Timer.After(HIGHLIGHT_DURATION_SEC, function()
            if highlightToken == token and highlightedMilestoneId == milestoneId then
                highlightedMilestoneId = nil
                if MilestonesUI.IsShown() then
                    MilestonesUI.Refresh()
                end
            end
        end)
    end

    return true
end

function MilestonesUI.Show()
    if ns.HubUI then
        ns.HubUI.Show("milestones")
        return
    end
    MilestonesUI.Init()
    MilestonesUI.Refresh()
    if frame then
        frame:Show()
        if frame.Raise then frame:Raise() end
    end
end

function MilestonesUI.Hide()
    if ns.HubUI then
        ns.HubUI.Hide()
        return
    end
    if frame then
        frame:Hide()
    end
end

function MilestonesUI.Toggle()
    if ns.HubUI then
        ns.HubUI.Toggle("milestones")
        return
    end
    if MilestonesUI.IsShown() then
        MilestonesUI.Hide()
    else
        MilestonesUI.Show()
    end
end

---@return boolean
function MilestonesUI.IsShown()
    if ns.HubUI then
        return ns.HubUI.IsShown() and ns.HubUI.GetActiveTab() == "milestones"
    end
    return (frame and frame.IsShown and frame:IsShown()) and true or false
end
