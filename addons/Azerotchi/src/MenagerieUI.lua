---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiMenagerieUIModule
---@diagnostic disable-next-line: missing-fields
local MenagerieUI = {}
ns.MenagerieUI = MenagerieUI

local MAX_VISIBLE_ROWS = 5
local frame = nil
local petRows = {}
local emptyLabel = nil
local chkShared = nil
local chkContainedOnly = nil
local chkAutoContain = nil

---@param parent any
---@param x number
---@param y number
---@param label string
---@param onToggle fun(checked: boolean)
---@return table
local function createToggleRow(parent, x, y, label, onToggle)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(344, 22)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)

    local boxBg = btn:CreateTexture(nil, "BACKGROUND")
    boxBg:SetSize(14, 14)
    boxBg:SetPoint("LEFT", btn, "LEFT", 0, 0)
    boxBg:SetColorTexture(0.06, 0.08, 0.13, 0.95)

    local boxCheck = btn:CreateTexture(nil, "ARTWORK")
    boxCheck:SetSize(10, 10)
    boxCheck:SetPoint("CENTER", boxBg, "CENTER", 0, 0)
    boxCheck:SetColorTexture(0.85, 0.64, 0.23, 0.98)

    local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", boxBg, "RIGHT", 8, 0)
    txt:SetJustifyH("LEFT")
    txt:SetText(label)

    local state = { checked = false, checkTex = boxCheck }
    function state.SetChecked(val)
        state.checked = val == true
        if state.checked then
            boxCheck:Show()
        else
            boxCheck:Hide()
        end
    end

    btn:SetScript("OnClick", function()
        state.SetChecked(not state.checked)
        onToggle(state.checked)
    end)

    return state
end

---@param parent any
---@param y number
---@return table
local function createPetRow(parent, y)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(348, 38)
    row:SetPoint("TOP", parent, "TOP", 0, y)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    bg:SetColorTexture(0.14, 0.21, 0.34, 0.88)

    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(row)
    hl:SetColorTexture(0.95, 0.82, 0.42, 0.20)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(28, 28)
    icon:SetPoint("LEFT", row, "LEFT", 6, 0)

    local nameFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nameFS:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -2)
    nameFS:SetJustifyH("LEFT")

    local subFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subFS:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 8, 2)
    subFS:SetJustifyH("LEFT")

    local statusFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    statusFS:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    statusFS:SetJustifyH("RIGHT")

    local entry = {
        frame = row,
        bg = bg,
        icon = icon,
        nameFS = nameFS,
        subFS = subFS,
        statusFS = statusFS,
        petId = nil,
    }

    row:SetScript("OnClick", function()
        if not entry.petId then
            return
        end
        if ns.Store.SetActivePet(entry.petId) then
            if ns.ShellUI then
                ns.ShellUI.Show()
                ns.ShellUI.Refresh()
            end
            MenagerieUI.Refresh()
        end
    end)

    row:Hide()
    return entry
end

---@param parent any
---@param x number
---@param y number
---@param label string
---@param scaleVal number
local function createScaleButton(parent, x, y, label, scaleVal)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(48, 20)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(btn)
    bg:SetColorTexture(0.16, 0.24, 0.39, 0.95)

    local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("CENTER", btn, "CENTER", 0, 0)
    txt:SetText(label)

    btn:SetScript("OnClick", function()
        ns.Store.GetSettings().shellScale = scaleVal
        if ns.ShellUI then
            ns.ShellUI.ApplyScale()
        end
    end)
end

function MenagerieUI.Init()
    if frame then
        return
    end
    frame = CreateFrame("Frame", "AzerotchiMenagerieFrame", UIParent)
    frame:SetSize(376, 404)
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
    title:SetText("Azerotchi Menagerie & Settings")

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
    for i = 1, MAX_VISIBLE_ROWS do
        petRows[i] = createPetRow(frame, -40 - ((i - 1) * 42))
    end

    -- Adopt New Egg button
    local adoptBtn = CreateFrame("Button", nil, frame)
    adoptBtn:SetSize(150, 24)
    adoptBtn:SetPoint("TOP", frame, "TOP", 0, -254)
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

    -- Settings section
    local settingsHdr = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    settingsHdr:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -290)
    settingsHdr:SetText("Settings")

    chkShared = createToggleRow(frame, 16, -308, "Shared Account Pet (same buddy on all alts)", function(checked)
        ns.Store.SetSharedMode(checked)
        if ns.ShellUI then ns.ShellUI.Refresh() end
        MenagerieUI.Refresh()
    end)

    chkContainedOnly = createToggleRow(frame, 16, -332, "Contained Mode Only (always stay inside shell)", function(checked)
        ns.Store.GetSettings().containedOnly = checked
    end)

    chkAutoContain = createToggleRow(frame, 16, -356, "Auto-Contain in Combat (zip into shell on pull)", function(checked)
        ns.Store.GetSettings().autoContainInCombat = checked
    end)

    local scaleLbl = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    scaleLbl:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -382)
    scaleLbl:SetText("Shell Scale:")
    createScaleButton(frame, 92, -378, "0.8x", 0.8)
    createScaleButton(frame, 146, -378, "1.0x", 1.0)
    createScaleButton(frame, 200, -378, "1.2x", 1.2)

    frame:Hide()
end

function MenagerieUI.Refresh()
    if not frame then
        return
    end
    local pets = ns.Store.ListPets()
    local activeId = ns.Store.GetActivePetId()

    if emptyLabel then
        if #pets == 0 then
            emptyLabel:Show()
        else
            emptyLabel:Hide()
        end
    end

    for i = 1, MAX_VISIBLE_ROWS do
        local row = petRows[i]
        local pet = pets[i]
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

    local settings = ns.Store.GetSettings()
    if chkShared then chkShared.SetChecked(settings.sharedPet) end
    if chkContainedOnly then chkContainedOnly.SetChecked(settings.containedOnly) end
    if chkAutoContain then chkAutoContain.SetChecked(settings.autoContainInCombat) end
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
