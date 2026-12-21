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

    local bg, border = ns.ThemeUI.ApplyCardChrome(row, false)

    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(bg)
    hl:SetColorTexture(0.96, 0.80, 0.38, 0.16)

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

    local entry = {
        frame = row,
        bg = bg,
        border = border,
        icon = icon,
        nameFS = nameFS,
        subFS = subFS,
        statusFS = statusFS,
        logBtn = nil,
        petId = nil,
    }

    local logBtn = ns.ThemeUI.CreateButton(row, 44, 22, "Log", "default", function()
        if entry.petId and ns.JournalUI then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            ns.JournalUI.Show(entry.petId)
        end
    end)
    logBtn:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    entry.logBtn = logBtn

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
    frame:SetSize(376, 338)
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

    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "AzerotchiMenagerieFrame")
    end

    local headerBg = ns.ThemeUI.ApplyPanelChrome(frame, { headerHeight = 32, rivets = true })

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", headerBg, "LEFT", 12, 0)
    title:SetText("Azerotchi Menagerie")

    ns.ThemeUI.CreateCloseButton(frame, headerBg, function()
        MenagerieUI.Hide()
    end)

    local sceneryBtn = ns.ThemeUI.CreateButton(frame, 64, 20, "Scenery", "default", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        if ns.BackdropUI then ns.BackdropUI.Toggle() end
    end)
    sceneryBtn:SetPoint("RIGHT", headerBg, "RIGHT", -32, 0)

    local wardrobeBtn = ns.ThemeUI.CreateButton(frame, 70, 20, "Wardrobe", "default", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        if ns.WardrobeUI then ns.WardrobeUI.Toggle() end
    end)
    wardrobeBtn:SetPoint("RIGHT", sceneryBtn, "LEFT", -6, 0)

    emptyLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyLabel:SetPoint("TOP", frame, "TOP", 0, -60)
    emptyLabel:SetText("Your Menagerie is empty. Adopt an egg below!")

    petRows = {}
    for i = 1, PAGE_SIZE do
        petRows[i] = createPetRow(frame, -46 - ((i - 1) * 44))
    end

    -- Pagination controls (shown automatically when more than PAGE_SIZE pets exist)
    pageBar = CreateFrame("Frame", nil, frame)
    pageBar:SetSize(348, 22)
    pageBar:SetPoint("BOTTOM", frame, "BOTTOM", 0, 50)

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

    -- Bottom action bar: Adopt New Egg + Native Settings
    local adoptBtn = ns.ThemeUI.CreateButton(frame, 166, 26, "+ Adopt New Egg", "primary", function()
        if ns.AdoptionUI then
            ns.AdoptionUI.Show()
        end
    end)
    adoptBtn:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 14)

    local settingsBtn = ns.ThemeUI.CreateButton(frame, 166, 26, "AddOn Settings", "default", function()
        if ns.SettingsUI then
            ns.SettingsUI.Open()
        end
    end)
    settingsBtn:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 14)

    frame:Hide()
end

local function getMenagerieDisplayList()
    local own = ns.Store.ListPets()
    local all = ns.Store.ListAccountPets()
    local charKey = ns.Store.GetCharKey()
    ---@type AzerotchiPet[]
    local out = {}
    for i = 1, #own do
        out[#out + 1] = own[i]
    end
    for i = 1, #all do
        if all[i].ownerChar ~= charKey then
            out[#out + 1] = all[i]
        end
    end
    return out
end

---@param page integer
function MenagerieUI.SetPage(page)
    local pets = getMenagerieDisplayList()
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
    local pets = getMenagerieDisplayList()
    local activeId = ns.Store.GetActivePetId()
    local charKey = ns.Store.GetCharKey()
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
            local isMine = (pet.ownerChar == charKey)
            row.nameFS:SetText(pet.name)
            row.subFS:SetText(spName .. " • " .. pet.stage .. " • " .. ns.Sim.GetMoodState(pet))
            local P = ns.ThemeUI.PALETTE
            if isMine and pet.id == activeId then
                row.statusFS:SetText("|cffffd166[Active]|r")
                row.bg:SetColorTexture(P.cardActiveBg[1], P.cardActiveBg[2], P.cardActiveBg[3], P.cardActiveBg[4])
                row.border:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 0.95)
            elseif isMine then
                row.statusFS:SetText("|cff9d8c78(Paused)|r")
                row.bg:SetColorTexture(P.cardBg[1], P.cardBg[2], P.cardBg[3], P.cardBg[4])
                row.border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], P.bronzeSubtle[4])
            else
                local ownerShort = (type(pet.ownerChar) == "string" and pet.ownerChar:match("^([^%-]+)")) or "Alt"
                row.statusFS:SetText("|cff8899aa(" .. ownerShort .. ")|r")
                row.bg:SetColorTexture(P.cardBg[1], P.cardBg[2], P.cardBg[3], 0.72)
                row.border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.65)
            end

            if pet.stage == "egg" then
                local eTex, u1, u2, v1, v2 = ns.Assets.GetEggTexCoords(pet.species, 1)
                row.icon:SetTexture(eTex, "CLAMP", "CLAMP", "NEAREST")
                row.icon:SetTexCoord(u1, u2, v1, v2)
            else
                local sp = (pet.species == "mystery") and "gryphon" or pet.species
                ---@cast sp AzerotchiSpeciesId
                local st = (pet.stage == "adult") and "adult" or "baby"
                local pTex, u1, u2, v1, v2 = ns.Assets.GetPetTexCoords(sp, st, "idle", 1, false)
                row.icon:SetTexture(pTex, "CLAMP", "CLAMP", "NEAREST")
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
