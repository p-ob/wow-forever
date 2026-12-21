---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiMenagerieUIModule
---@diagnostic disable-next-line: missing-fields
local MenagerieUI = {}
ns.MenagerieUI = MenagerieUI

local PAGE_SIZE = 5
local frame = nil
local petRows = {}
local emptyLabel = nil
local pageBar = nil
local prevBtn = nil
local nextBtn = nil
local pageLabel = nil
local currentPage = 1

---@param parent any
---@param y number
---@return table
local function createPetRow(parent, y)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(348, 40)
    row:SetPoint("TOP", parent, "TOP", 0, y)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    bg:SetColorTexture(0.14, 0.21, 0.34, 0.88)

    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(row)
    hl:SetColorTexture(0.95, 0.82, 0.42, 0.20)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(30, 30)
    icon:SetPoint("LEFT", row, "LEFT", 6, 0)

    local nameFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nameFS:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -2)
    nameFS:SetJustifyH("LEFT")

    local subFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subFS:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 8, 2)
    subFS:SetJustifyH("LEFT")

    local statusFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    statusFS:SetPoint("RIGHT", row, "RIGHT", -58, 0)
    statusFS:SetJustifyH("RIGHT")

    local logBtn = CreateFrame("Button", nil, row)
    logBtn:SetSize(44, 22)
    logBtn:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    local logBg = logBtn:CreateTexture(nil, "BACKGROUND")
    logBg:SetAllPoints(logBtn)
    logBg:SetColorTexture(0.20, 0.30, 0.48, 0.96)
    local logHl = logBtn:CreateTexture(nil, "HIGHLIGHT")
    logHl:SetAllPoints(logBtn)
    logHl:SetColorTexture(0.95, 0.82, 0.42, 0.22)
    local logTxt = logBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    logTxt:SetPoint("CENTER", logBtn, "CENTER", 0, 0)
    logTxt:SetText("Log")

    local entry = {
        frame = row,
        bg = bg,
        icon = icon,
        nameFS = nameFS,
        subFS = subFS,
        statusFS = statusFS,
        logBtn = logBtn,
        petId = nil,
    }

    logBtn:SetScript("OnClick", function()
        if entry.petId and ns.JournalUI then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            ns.JournalUI.Show(entry.petId)
        end
    end)

    row:SetScript("OnClick", function()
        if not entry.petId then
            return
        end
        if ns.Store.SetActivePet(entry.petId) then
            if ns.ShellUI then
                ns.ShellUI.Show()
                ns.ShellUI.Refresh()
            end
            if ns.RoamUI then
                ns.RoamUI.Refresh()
            end
            MenagerieUI.Refresh()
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
    frame:SetSize(376, 330)
    frame:SetPoint("CENTER", UIParent, "CENTER", -220, 20)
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

    local outer = frame:CreateTexture(nil, "BACKGROUND")
    outer:SetAllPoints(frame)
    outer:SetColorTexture(0.85, 0.64, 0.23, 0.96)

    local inner = frame:CreateTexture(nil, "BORDER")
    inner:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2)
    inner:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
    inner:SetColorTexture(0.10, 0.14, 0.23, 0.97)

    local headerBg = frame:CreateTexture(nil, "ARTWORK")
    headerBg:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2)
    headerBg:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
    headerBg:SetHeight(30)
    headerBg:SetColorTexture(0.16, 0.24, 0.39, 0.96)

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", headerBg, "LEFT", 12, 0)
    title:SetText("Azerotchi Menagerie")

    local closeBtn = CreateFrame("Button", nil, frame)
    closeBtn:SetSize(22, 22)
    closeBtn:SetPoint("RIGHT", headerBg, "RIGHT", -6, 0)
    local closeTxt = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    closeTxt:SetPoint("CENTER", closeBtn, "CENTER", 0, 0)
    closeTxt:SetText("X")
    closeBtn:SetScript("OnClick", function()
        MenagerieUI.Hide()
    end)

    emptyLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyLabel:SetPoint("TOP", frame, "TOP", 0, -56)
    emptyLabel:SetText("Your Menagerie is empty. Adopt an egg below!")

    petRows = {}
    for i = 1, PAGE_SIZE do
        petRows[i] = createPetRow(frame, -40 - ((i - 1) * 44))
    end

    -- Pagination controls (shown automatically when more than PAGE_SIZE pets exist)
    pageBar = CreateFrame("Frame", nil, frame)
    pageBar:SetSize(348, 22)
    pageBar:SetPoint("BOTTOM", frame, "BOTTOM", 0, 48)

    prevBtn = CreateFrame("Button", nil, pageBar)
    prevBtn:SetSize(64, 20)
    prevBtn:SetPoint("LEFT", pageBar, "LEFT", 0, 0)
    local prevBg = prevBtn:CreateTexture(nil, "BACKGROUND")
    prevBg:SetAllPoints(prevBtn)
    prevBg:SetColorTexture(0.16, 0.24, 0.39, 0.95)
    local prevTxt = prevBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    prevTxt:SetPoint("CENTER", prevBtn, "CENTER", 0, 0)
    prevTxt:SetText("< Prev")
    prevBtn:SetScript("OnClick", function()
        MenagerieUI.SetPage(currentPage - 1)
    end)

    nextBtn = CreateFrame("Button", nil, pageBar)
    nextBtn:SetSize(64, 20)
    nextBtn:SetPoint("RIGHT", pageBar, "RIGHT", 0, 0)
    local nextBg = nextBtn:CreateTexture(nil, "BACKGROUND")
    nextBg:SetAllPoints(nextBtn)
    nextBg:SetColorTexture(0.16, 0.24, 0.39, 0.95)
    local nextTxt = nextBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nextTxt:SetPoint("CENTER", nextBtn, "CENTER", 0, 0)
    nextTxt:SetText("Next >")
    nextBtn:SetScript("OnClick", function()
        MenagerieUI.SetPage(currentPage + 1)
    end)

    pageLabel = pageBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pageLabel:SetPoint("CENTER", pageBar, "CENTER", 0, 0)
    pageLabel:SetText("Page 1 / 1")
    pageBar:Hide()

    -- Bottom action bar: Adopt New Egg + Native Settings
    local adoptBtn = CreateFrame("Button", nil, frame)
    adoptBtn:SetSize(166, 26)
    adoptBtn:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 14)
    local adoptBg = adoptBtn:CreateTexture(nil, "BACKGROUND")
    adoptBg:SetAllPoints(adoptBtn)
    adoptBg:SetColorTexture(0.24, 0.42, 0.30, 0.96)
    local adoptTxt = adoptBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    adoptTxt:SetPoint("CENTER", adoptBtn, "CENTER", 0, 0)
    adoptTxt:SetText("+ Adopt New Egg")
    adoptBtn:SetScript("OnClick", function()
        if ns.AdoptionUI then
            ns.AdoptionUI.Show()
        end
    end)

    local settingsBtn = CreateFrame("Button", nil, frame)
    settingsBtn:SetSize(166, 26)
    settingsBtn:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 14)
    local settingsBg = settingsBtn:CreateTexture(nil, "BACKGROUND")
    settingsBg:SetAllPoints(settingsBtn)
    settingsBg:SetColorTexture(0.18, 0.26, 0.42, 0.96)
    local settingsTxt = settingsBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    settingsTxt:SetPoint("CENTER", settingsBtn, "CENTER", 0, 0)
    settingsTxt:SetText("AddOn Settings")
    settingsBtn:SetScript("OnClick", function()
        if ns.SettingsUI then
            ns.SettingsUI.Open()
        end
    end)

    frame:Hide()
end

---@param page integer
function MenagerieUI.SetPage(page)
    local pets = ns.Store.ListPets()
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
    local pets = ns.Store.ListPets()
    local activeId = ns.Store.GetActivePetId()
    local totalPages = math.max(1, math.ceil(#pets / PAGE_SIZE))
    if currentPage > totalPages then
        currentPage = totalPages
    elseif currentPage < 1 then
        currentPage = 1
    end

    if emptyLabel then
        if #pets == 0 then
            emptyLabel:Show()
        else
            emptyLabel:Hide()
        end
    end

    local startIdx = (currentPage - 1) * PAGE_SIZE
    for i = 1, PAGE_SIZE do
        local row = petRows[i]
        local pet = pets[startIdx + i]
        if pet then
            row.petId = pet.id
            local info = ns.Species.Get(pet.species)
            local spName = (pet.species == "mystery") and "Mystery Egg" or ((info and info.name) or tostring(pet.species))
            row.nameFS:SetText(pet.name)
            row.subFS:SetText(spName .. " • " .. pet.stage .. " • " .. ns.Sim.GetMoodState(pet))
            if pet.id == activeId then
                row.statusFS:SetText("[Active]")
                row.bg:SetColorTexture(0.20, 0.31, 0.48, 0.95)
            else
                row.statusFS:SetText("(Paused)")
                row.bg:SetColorTexture(0.14, 0.21, 0.34, 0.88)
            end

            if pet.stage == "egg" then
                local eTex, u1, u2, v1, v2 = ns.Assets.GetEggTexCoords(pet.species, 1)
                row.icon:SetTexture(eTex)
                row.icon:SetTexCoord(u1, u2, v1, v2)
            else
                local sp = (pet.species == "mystery") and "gryphon" or pet.species
                ---@cast sp AzerotchiSpeciesId
                local st = (pet.stage == "adult") and "adult" or "baby"
                local pTex, u1, u2, v1, v2 = ns.Assets.GetPetTexCoords(sp, st, "idle", 1, false)
                row.icon:SetTexture(pTex)
                row.icon:SetTexCoord(u1, u2, v1, v2)
            end
            row.frame:Show()
        else
            row.petId = nil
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
    if frame then
        frame:Show()
    end
end

function MenagerieUI.Hide()
    if frame then
        frame:Hide()
    end
end

function MenagerieUI.Toggle()
    if not frame then
        MenagerieUI.Init()
    end
    if frame and frame:IsShown() then
        MenagerieUI.Hide()
    else
        MenagerieUI.Show()
    end
end

---@return boolean
function MenagerieUI.IsShown()
    return frame ~= nil and frame:IsShown() == true
end
