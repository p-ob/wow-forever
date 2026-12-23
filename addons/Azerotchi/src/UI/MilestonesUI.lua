---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiMilestonesUIModule
---@diagnostic disable-next-line: missing-fields
local MilestonesUI = {}
ns.MilestonesUI = MilestonesUI

local VISIBLE_ROWS = 6
local ROW_W = 552
local ROW_H = 54
local ROW_GAP = 6
local LIST_TOP_Y = -42
local SCROLL_TRACK_H = (VISIBLE_ROWS * ROW_H) + ((VISIBLE_ROWS - 1) * ROW_GAP)

local RARITY_CYCLE = { "all", "poor", "common", "uncommon", "rare", "epic", "legendary" }

local frame = nil
local countFS = nil
local statusBtns = {}
local rarityBtn = nil
local emptyFS = nil
local rows = {}
local updateScrollThumb = nil

---@type "all"|"unlocked"|"in_progress"
local statusFilter = "all"
---@type "all"|AzerotchiMilestoneRarity
local rarityFilter = "all"
local scrollOffset = 0
---@type AzerotchiMilestoneDef[]
local filteredList = {}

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

    local iconSocketBorder = btn:CreateTexture(nil, "BORDER")
    iconSocketBorder:SetSize(40, 40)
    iconSocketBorder:SetPoint("LEFT", btn, "LEFT", 7, 0)
    iconSocketBorder:SetColorTexture(0.45, 0.36, 0.22, 0.85)

    local iconSocket = btn:CreateTexture(nil, "ARTWORK")
    iconSocket:SetSize(36, 36)
    iconSocket:SetPoint("CENTER", iconSocketBorder, "CENTER", 0, 0)
    iconSocket:SetColorTexture(0.06, 0.05, 0.04, 0.96)

    local icon = btn:CreateTexture(nil, "OVERLAY")
    icon:SetSize(32, 32)
    icon:SetPoint("CENTER", iconSocket, "CENTER", 0, 0)

    local nameFS = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nameFS:SetPoint("TOPLEFT", iconSocketBorder, "TOPRIGHT", 10, -1)
    nameFS:SetPoint("RIGHT", btn, "RIGHT", -96, 0)
    nameFS:SetJustifyH("LEFT")

    local statusFS = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    statusFS:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -10, -8)
    statusFS:SetJustifyH("RIGHT")

    local subFS = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subFS:SetPoint("TOPLEFT", nameFS, "BOTTOMLEFT", 0, -2)
    subFS:SetPoint("RIGHT", btn, "RIGHT", -10, 0)
    subFS:SetJustifyH("LEFT")

    local barBg = btn:CreateTexture(nil, "BORDER")
    barBg:SetSize(ROW_W - 68, 7)
    barBg:SetPoint("BOTTOMLEFT", iconSocketBorder, "BOTTOMRIGHT", 10, 2)
    barBg:SetColorTexture(0.09, 0.08, 0.07, 1)

    local barFill = btn:CreateTexture(nil, "ARTWORK")
    barFill:SetSize(1, 7)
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
        barMaxW = ROW_W - 68,
        def = nil,
    }

    btn:SetScript("OnEnter", function()
        showRowTooltip(entry)
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    btn:Hide()
    return entry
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
        { id = "all", label = "All", w = 52 },
        { id = "unlocked", label = "Earned", w = 68 },
        { id = "in_progress", label = "Locked", w = 68 },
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

    rarityBtn = ns.ThemeUI.CreateButton(f, 134, 24, "Rarity: All", "default", function()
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
    rarityBtn:SetPoint("TOPLEFT", f, "TOPLEFT", curX + 4, -10)

    countFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countFS:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -15)
    countFS:SetJustifyH("RIGHT")
    countFS:SetText("0 / 46 Earned")

    emptyFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyFS:SetPoint("CENTER", f, "CENTER", 0, -20)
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

            local tex, u1, u2, v1, v2 = ns.Milestones.GetIconTexCoords(def)
            if tex then
                entry.icon:SetTexture(tex, "CLAMP", "CLAMP", "NEAREST")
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
            local rewardTag = (#rewardBits > 0) and (" • " .. table.concat(rewardBits, " • ")) or ""

            if def.hidden and not unlocked then
                local lockTex, lu1, lu2, lv1, lv2 = ns.Assets.GetOverlayTexCoords("lock_closed")
                if lockTex then
                    entry.icon:SetTexture(lockTex, "CLAMP", "CLAMP", "NEAREST")
                    entry.icon:SetTexCoord(lu1, lu2, lv1, lv2)
                end
                if entry.icon.SetVertexColor then entry.icon:SetVertexColor(0.84, 0.82, 0.88, 1) end
                entry.icon:SetAlpha(0.88)
                entry.iconSocketBorder:SetColorTexture(rar.r * 0.65, rar.g * 0.65, rar.b * 0.65, 0.82)
                entry.nameFS:SetText("|c" .. mutedRarityHex(rar) .. "Hidden Milestone|r")
                entry.subFS:SetText("|c" .. mutedRarityHex(rar) .. rar.name .. "|r • |cff8a8296This milestone is hidden. Keep playing to unlock.|r")
                entry.statusFS:SetText("|cff8a8296Hidden|r")
                entry.barFill:SetSize(1, 7)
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
                entry.barFill:SetSize(math.max(2, math.floor(entry.barMaxW * ratio + 0.5)), 7)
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
                entry.barFill:SetSize(math.max(2, math.floor(entry.barMaxW * ratio + 0.5)), 7)
                entry.barFill:SetColorTexture(rar.r * 0.75, rar.g * 0.75, rar.b * 0.75, 0.85)
                ns.ThemeUI.SetCardFill(entry.bg, P.cardBg[1], P.cardBg[2], P.cardBg[3], 0.78)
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
