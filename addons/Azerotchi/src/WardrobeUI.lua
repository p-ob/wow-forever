---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiWardrobeUIModule
---@diagnostic disable-next-line: missing-fields
local WardrobeUI = {}
ns.WardrobeUI = WardrobeUI

local PAGE_SIZE = 8
local COLS = 2
local CARD_W = 206
local CARD_H = 62
local CARD_GAP_X = 12
local CARD_GAP_Y = 8

local frame = nil
local titleFS = nil
local wearingFS = nil
local removeBtn = nil
local cards = {}
local pageBar = nil
local prevBtn = nil
local nextBtn = nil
local pageLabel = nil
local currentPage = 1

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

local function bindCardTooltip(cardEntry)
    cardEntry.btn:SetScript("OnEnter", function(self)
        if not GameTooltip or not cardEntry.def then
            return
        end
        local def = cardEntry.def
        local pet = ns.Store.GetActivePet()
        local unlocked = ns.Store.IsMilestoneUnlocked(def.id)
        local equipped = pet and ns.Store.GetEquippedCosmetic(pet) or nil
        local isWearing = (equipped == def.cosmetic.id)
        local cur, target = ns.Milestones.GetProgress(def, pet)

        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(def.name .. " (" .. def.category .. ")", 1, 0.88, 0.45)
        GameTooltip:AddLine("Cosmetic: " .. def.cosmetic.name, 0.96, 0.84, 0.52, true)
        GameTooltip:AddLine(def.desc, 0.9, 0.9, 0.9, true)
        if unlocked then
            if isWearing then
                GameTooltip:AddLine("|cff6ee87aCurrently worn by " .. (pet and pet.name or "your companion") .. ". Click to take off.|r", 1, 1, 1, true)
            elseif pet and pet.stage == "egg" then
                GameTooltip:AddLine("|cffffd166Unlocked! Hatch your egg to wear cosmetics.|r", 1, 1, 1, true)
            elseif pet then
                GameTooltip:AddLine("|cff6ee87aUnlocked! Click to wear on " .. pet.name .. ".|r", 1, 1, 1, true)
            else
                GameTooltip:AddLine("|cff6ee87aUnlocked account-wide! Adopt a companion to wear it.|r", 1, 1, 1, true)
            end
            local record = ns.Store.GetMilestoneRecord(def.id)
            local earners = record and formatEarners(record) or {}
            if #earners > 0 then
                GameTooltip:AddLine("Earned by: " .. table.concat(earners, ", "), 0.72, 0.82, 0.96, true)
            end
        else
            GameTooltip:AddLine(
                "Progress: " .. tostring(cur) .. " / " .. tostring(target),
                0.78, 0.78, 0.78, true
            )
            GameTooltip:AddLine("|cffaaaaaaLocked — complete this milestone to unlock account-wide.|r", 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    cardEntry.btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

local function createCard(parent, idx)
    local col = (idx - 1) % COLS
    local row = math.floor((idx - 1) / COLS)
    local startX = 16
    local startY = -96

    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(CARD_W, CARD_H)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", startX + col * (CARD_W + CARD_GAP_X), startY - row * (CARD_H + CARD_GAP_Y))

    local bg, border = ns.ThemeUI.ApplyCardChrome(btn, false)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(bg)
    hl:SetColorTexture(0.96, 0.80, 0.38, 0.14)

    local iconFrame = btn:CreateTexture(nil, "BORDER")
    iconFrame:SetSize(42, 42)
    iconFrame:SetPoint("LEFT", btn, "LEFT", 8, 0)
    iconFrame:SetColorTexture(0.06, 0.05, 0.04, 0.95)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(36, 36)
    icon:SetPoint("CENTER", iconFrame, "CENTER", 0, 0)

    local nameFS = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    nameFS:SetPoint("TOPLEFT", iconFrame, "TOPRIGHT", 8, -2)
    nameFS:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -6, -2)
    nameFS:SetJustifyH("LEFT")

    local subFS = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subFS:SetPoint("TOPLEFT", nameFS, "BOTTOMLEFT", 0, -2)
    subFS:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -6, -16)
    subFS:SetJustifyH("LEFT")

    local barBg = btn:CreateTexture(nil, "BORDER")
    barBg:SetSize(140, 8)
    barBg:SetPoint("BOTTOMLEFT", iconFrame, "BOTTOMRIGHT", 8, 3)
    barBg:SetColorTexture(0.10, 0.09, 0.08, 1)

    local barFill = btn:CreateTexture(nil, "ARTWORK")
    barFill:SetSize(1, 8)
    barFill:SetPoint("LEFT", barBg, "LEFT", 0, 0)
    barFill:SetColorTexture(0.84, 0.66, 0.24, 1)

    local progFS = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    progFS:SetPoint("RIGHT", barBg, "RIGHT", 0, 10)
    progFS:SetJustifyH("RIGHT")

    local entry = {
        btn = btn,
        bg = bg,
        border = border,
        icon = icon,
        nameFS = nameFS,
        subFS = subFS,
        barBg = barBg,
        barFill = barFill,
        progFS = progFS,
        def = nil,
    }

    btn:SetScript("OnClick", function()
        local def = entry.def
        if not def then
            return
        end
        if not ns.Store.IsMilestoneUnlocked(def.id) then
            return
        end
        local pet = ns.Store.GetActivePet()
        if not pet then
            return
        end
        if ns.Sound then
            ns.Sound.Play("button", { manual = true })
        end
        local current = ns.Store.GetEquippedCosmetic(pet)
        if current == def.cosmetic.id then
            ns.Store.SetEquippedCosmetic(nil, pet)
        else
            ns.Store.SetEquippedCosmetic(def.cosmetic.id, pet)
        end
        if ns.ShellUI then ns.ShellUI.Refresh() end
        if ns.RoamUI then ns.RoamUI.Refresh() end
        WardrobeUI.Refresh()
    end)

    bindCardTooltip(entry)
    btn:Hide()
    return entry
end

local function buildFrame()
    local f = CreateFrame("Frame", "AzerotchiWardrobeFrame", UIParent)
    f:SetSize(456, 412)
    f:SetPoint("CENTER", UIParent, "CENTER", 40, 20)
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
    titleFS:SetText("Wardrobe & Milestones")

    local subtitleFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitleFS:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -42)
    subtitleFS:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -42)
    subtitleFS:SetJustifyH("LEFT")
    subtitleFS:SetText("Earn account-wide hats & keepsakes by adventuring with your companion.")

    removeBtn = ns.ThemeUI.CreateButton(f, 152, 22, "Take Off Cosmetic", "default", function()
        local pet = ns.Store.GetActivePet()
        if not pet then
            return
        end
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        ns.Store.SetEquippedCosmetic(nil, pet)
        if ns.ShellUI then ns.ShellUI.Refresh() end
        if ns.RoamUI then ns.RoamUI.Refresh() end
        WardrobeUI.Refresh()
    end)
    removeBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -64)

    wearingFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    wearingFS:SetPoint("LEFT", removeBtn, "RIGHT", 10, 0)
    wearingFS:SetPoint("RIGHT", f, "RIGHT", -16, 0)
    wearingFS:SetJustifyH("LEFT")
    wearingFS:SetText("Wearing: None")

    cards = {}
    for i = 1, PAGE_SIZE do
        cards[i] = createCard(f, i)
    end

    pageBar = CreateFrame("Frame", nil, f)
    pageBar:SetSize(424, 24)
    pageBar:SetPoint("BOTTOM", f, "BOTTOM", 0, 14)

    prevBtn = ns.ThemeUI.CreateButton(pageBar, 72, 22, "< Prev", "default", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        WardrobeUI.SetPage(currentPage - 1)
    end)
    prevBtn:SetPoint("LEFT", pageBar, "LEFT", 0, 0)

    nextBtn = ns.ThemeUI.CreateButton(pageBar, 72, 22, "Next >", "default", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        WardrobeUI.SetPage(currentPage + 1)
    end)
    nextBtn:SetPoint("RIGHT", pageBar, "RIGHT", 0, 0)

    pageLabel = pageBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pageLabel:SetPoint("CENTER", pageBar, "CENTER", 0, 0)
    pageLabel:SetText("Page 1 / 1")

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

---@param page integer
function WardrobeUI.SetPage(page)
    local catalog = ns.Milestones and ns.Milestones.CATALOG or {}
    local totalPages = math.max(1, math.ceil(#catalog / PAGE_SIZE))
    if page < 1 then
        page = 1
    elseif page > totalPages then
        page = totalPages
    end
    currentPage = page
    WardrobeUI.Refresh()
end

---@return integer
function WardrobeUI.GetPage()
    return currentPage
end

function WardrobeUI.Refresh()
    if not frame then
        return
    end
    local catalog = ns.Milestones and ns.Milestones.CATALOG or {}
    local unlockedCount, totalCount = ns.Store.GetUnlockedMilestoneCount()
    local totalPages = math.max(1, math.ceil(#catalog / PAGE_SIZE))
    if currentPage > totalPages then
        currentPage = totalPages
    elseif currentPage < 1 then
        currentPage = 1
    end

    if titleFS then
        titleFS:SetText("Wardrobe & Milestones (" .. tostring(unlockedCount) .. " / " .. tostring(totalCount) .. ")")
    end

    local pet = ns.Store.GetActivePet()
    local equipped = pet and ns.Store.GetEquippedCosmetic(pet) or nil
    if wearingFS then
        if not pet then
            wearingFS:SetText("|cff9d8c78Adopt a companion to wear cosmetics.|r")
        elseif equipped then
            local cDef = ns.Milestones.GetCosmeticDef(equipped)
            local cName = (cDef and cDef.name) or tostring(equipped)
            wearingFS:SetText("|cffffe270Wearing:|r " .. cName)
        else
            wearingFS:SetText("|cff9d8c78Wearing: None|r")
        end
    end

    if removeBtn then
        if equipped and removeBtn.Enable then
            removeBtn:Enable()
            removeBtn:SetAlpha(1.0)
        elseif removeBtn.Disable then
            removeBtn:Disable()
            removeBtn:SetAlpha(0.55)
        end
    end

    local P = ns.ThemeUI.PALETTE
    local startIdx = (currentPage - 1) * PAGE_SIZE
    for i = 1, PAGE_SIZE do
        local card = cards[i]
        local def = catalog[startIdx + i]
        if def then
            card.def = def
            local unlocked = ns.Store.IsMilestoneUnlocked(def.id)
            local isWearing = (equipped ~= nil and equipped == def.cosmetic.id)
            local cur, target = ns.Milestones.GetProgress(def, pet)
            local ratio = (target > 0) and math.min(1, cur / target) or 0
            if unlocked then
                ratio = 1
            end

            local cTex, u1, u2, v1, v2 = ns.Assets.GetCosmeticTexCoords(def.cosmetic.id)
            if cTex then
                card.icon:SetTexture(cTex, "CLAMP", "CLAMP", "NEAREST")
                card.icon:SetTexCoord(u1, u2, v1, v2)
            end

            if unlocked then
                if card.icon.SetVertexColor then
                    card.icon:SetVertexColor(1, 1, 1, 1)
                end
                card.icon:SetAlpha(1.0)
                card.nameFS:SetText(isWearing and ("|cffffe270" .. def.name .. "|r") or def.name)
                card.subFS:SetText(def.cosmetic.name)
                card.progFS:SetText(isWearing and "|cff6ee87a[Wearing]|r" or "|cffffd166Unlocked|r")
                card.barFill:SetSize(math.max(1, math.floor(140 * ratio + 0.5)), 8)
                card.barFill:SetColorTexture(isWearing and 0.36 or 0.84, isWearing and 0.82 or 0.66, isWearing and 0.42 or 0.24, 1)
                if isWearing then
                    card.bg:SetColorTexture(P.cardActiveBg[1], P.cardActiveBg[2], P.cardActiveBg[3], P.cardActiveBg[4])
                    card.border:SetColorTexture(0.92, 0.74, 0.28, 1)
                else
                    card.bg:SetColorTexture(P.cardBg[1], P.cardBg[2], P.cardBg[3], P.cardBg[4])
                    card.border:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 0.9)
                end
            else
                if card.icon.SetVertexColor then
                    card.icon:SetVertexColor(0.16, 0.16, 0.18, 1)
                end
                card.icon:SetAlpha(0.6)
                card.nameFS:SetText("|cff999999" .. def.name .. "|r")
                card.subFS:SetText("|cff777777" .. def.category .. "|r")
                card.progFS:SetText("|cffaaaaaa" .. tostring(cur) .. "/" .. tostring(target) .. "|r")
                card.barFill:SetSize(math.max(1, math.floor(140 * ratio + 0.5)), 8)
                card.barFill:SetColorTexture(0.45, 0.58, 0.78, 0.9)
                card.bg:SetColorTexture(P.cardBg[1], P.cardBg[2], P.cardBg[3], 0.78)
                card.border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.75)
            end
            card.btn:Show()
        else
            card.def = nil
            card.btn:Hide()
        end
    end

    if pageBar then
        if totalPages > 1 then
            if pageLabel then
                pageLabel:SetText("Page " .. tostring(currentPage) .. " / " .. tostring(totalPages))
            end
            if prevBtn then
                if currentPage > 1 then
                    if prevBtn.Enable then prevBtn:Enable() end
                    prevBtn:SetAlpha(1.0)
                else
                    if prevBtn.Disable then prevBtn:Disable() end
                    prevBtn:SetAlpha(0.45)
                end
            end
            if nextBtn then
                if currentPage < totalPages then
                    if nextBtn.Enable then nextBtn:Enable() end
                    nextBtn:SetAlpha(1.0)
                else
                    if nextBtn.Disable then nextBtn:Disable() end
                    nextBtn:SetAlpha(0.45)
                end
            end
            pageBar:Show()
        else
            pageBar:Hide()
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
