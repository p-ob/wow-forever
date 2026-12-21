---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiAdoptionUIModule
---@diagnostic disable-next-line: missing-fields
local AdoptionUI = {}
ns.AdoptionUI = AdoptionUI

local frame = nil
local nameInput = nil
local nameErrorFS = nil
local speciesRows = {}

local releaseFrame = nil
local releaseTitleFS = nil
local releaseBodyFS = nil
local releaseKeepBtn = nil
local releaseConfirmBtn = nil
local releaseState = { petId = nil, adoptAfter = false }

---@param parent any
---@param w number
---@param h number
---@param titleText string
---@param onClose fun()
---@return any
local function createDialogChrome(parent, w, h, titleText, onClose)
    parent:SetSize(w, h)
    parent:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    parent:SetMovable(true)
    parent:EnableMouse(true)
    parent:SetClampedToScreen(true)
    parent:RegisterForDrag("LeftButton")
    parent:SetScript("OnDragStart", function(self)
        if self.StartMoving then self:StartMoving() end
    end)
    parent:SetScript("OnDragStop", function(self)
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
    end)

    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "AzerotchiAdoptionFrame")
    end

    local headerBg = ns.ThemeUI.ApplyPanelChrome(parent, { headerHeight = 32, rivets = true })

    local title = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", headerBg, "LEFT", 12, 0)
    title:SetText(titleText)

    ns.ThemeUI.CreateCloseButton(parent, headerBg, onClose)

    return headerBg
end

---@return AzerotchiSpeciesId
local function getPlayerAffinity()
    local raceFile = nil
    if type(UnitRace) == "function" then
        raceFile = select(2, UnitRace("player"))
    end
    local faction = nil
    if type(UnitFactionGroup) == "function" then
        faction = UnitFactionGroup("player")
    end
    return ns.Species.GetAffinity(raceFile, faction)
end

---@param msg? string
local function setNameError(msg)
    if not nameErrorFS then
        return
    end
    if type(msg) == "string" and msg ~= "" then
        nameErrorFS:SetText(msg)
        if nameErrorFS.SetTextColor then
            nameErrorFS:SetTextColor(1.0, 0.42, 0.38, 1.0)
        end
    else
        nameErrorFS:SetText("")
    end
end

---@param choice AzerotchiEggChoice
local function adoptChoice(choice)
    local rawName = (nameInput and nameInput.GetText) and nameInput:GetText() or ""
    local pet, err, errMsg = ns.Store.AdoptEgg(choice, rawName)
    if not pet then
        if err == "already_has_pet" then
            setNameError(nil)
            AdoptionUI.Hide()
            AdoptionUI.PromptRelease({ adoptAfter = true })
        else
            setNameError(errMsg or "Give your companion a name first!")
            if nameInput and nameInput.SetFocus then
                nameInput:SetFocus()
            end
        end
        return
    end
    setNameError(nil)
    if nameInput and nameInput.SetText then
        nameInput:SetText("")
    end
    AdoptionUI.Hide()
    if ns.ShellUI then
        ns.ShellUI.Show()
        ns.ShellUI.TriggerReaction("hatch", 3.0)
        ns.ShellUI.Refresh()
    end
    if ns.MenagerieUI and ns.MenagerieUI.IsShown() then
        ns.MenagerieUI.Refresh()
    end
    ns.Print("Adopted " .. pet.name .. "! Keep adventuring to help your egg hatch.")
end

---@param parent any
---@param x number
---@param y number
---@param choice AzerotchiEggChoice
---@param title string
---@param subtitle string
---@param isMystery boolean
---@return table row
local function createEggCard(parent, x, y, choice, title, subtitle, isMystery)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(258, 52)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)

    local bg = ns.ThemeUI.ApplyCardChrome(btn, isMystery)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(bg)
    hl:SetColorTexture(0.96, 0.80, 0.38, 0.18)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(34, 34)
    icon:SetPoint("LEFT", btn, "LEFT", 8, 0)
    local eTex, u1, u2, v1, v2 = ns.Assets.GetEggTexCoords(choice, 4)
    icon:SetTexture(eTex, "CLAMP", "CLAMP", "NEAREST")
    icon:SetTexCoord(u1, u2, v1, v2)

    local titleFS = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    titleFS:SetPoint("TOPLEFT", btn, "TOPLEFT", 48, -7)
    titleFS:SetPoint("RIGHT", btn, "RIGHT", -56, 0)
    titleFS:SetJustifyH("LEFT")
    titleFS:SetText(title)

    local subFS = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subFS:SetPoint("TOPLEFT", titleFS, "BOTTOMLEFT", 0, -3)
    subFS:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
    subFS:SetJustifyH("LEFT")
    subFS:SetText(subtitle)

    local badgeFS = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    badgeFS:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -8, -7)
    badgeFS:SetJustifyH("RIGHT")
    badgeFS:SetText("")

    btn:SetScript("OnClick", function()
        adoptChoice(choice)
    end)

    return {
        choice = choice,
        button = btn,
        badge = badgeFS,
    }
end

function AdoptionUI.Init()
    if frame then
        return
    end
    frame = CreateFrame("Frame", "AzerotchiAdoptionFrame", UIParent)
    createDialogChrome(frame, 560, 452, "Adopt a Companion Egg", function()
        AdoptionUI.Hide()
    end)

    local nameLbl = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameLbl:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -44)
    nameLbl:SetText("Companion Name:")

    nameInput = CreateFrame("EditBox", nil, frame)
    nameInput:SetSize(240, 22)
    nameInput:SetPoint("LEFT", nameLbl, "RIGHT", 8, 0)
    if nameInput.SetAutoFocus then nameInput:SetAutoFocus(false) end
    if nameInput.SetMaxLetters then nameInput:SetMaxLetters(ns.Store.MAX_NAME_LENGTH or 20) end
    if nameInput.SetFontObject then nameInput:SetFontObject("GameFontHighlightSmall") end
    local inputBorder = nameInput:CreateTexture(nil, "BACKGROUND")
    inputBorder:SetAllPoints(nameInput)
    inputBorder:SetColorTexture(0.42, 0.31, 0.15, 0.92)
    local inputBg = nameInput:CreateTexture(nil, "BORDER")
    inputBg:SetPoint("TOPLEFT", nameInput, "TOPLEFT", 1, -1)
    inputBg:SetPoint("BOTTOMRIGHT", nameInput, "BOTTOMRIGHT", -1, 1)
    inputBg:SetColorTexture(0.055, 0.045, 0.038, 0.97)
    nameInput:SetScript("OnEscapePressed", function(self)
        if self.ClearFocus then self:ClearFocus() end
    end)
    nameInput:SetScript("OnTextChanged", function()
        setNameError(nil)
    end)
    frame._nameInput = nameInput

    nameErrorFS = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    nameErrorFS:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -69)
    nameErrorFS:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -16, -69)
    nameErrorFS:SetJustifyH("LEFT")
    nameErrorFS:SetText("")
    frame._nameErrorFS = nameErrorFS

    -- 2-column x 6-row grid: 11 species + Mystery Egg (12 cards total)
    local allSpecies = ns.Species.GetAll()
    speciesRows = {}
    local colX = { 16, 286 }
    local startY = -90
    local rowStep = 58
    for i = 1, #allSpecies do
        local sp = allSpecies[i]
        local col = ((i - 1) % 2) + 1
        local row = math.floor((i - 1) / 2)
        speciesRows[#speciesRows + 1] = createEggCard(frame, colX[col], startY - (row * rowStep), sp.id, sp.eggName, sp.flavor, false)
    end
    frame._speciesRows = speciesRows

    local mIdx = #allSpecies + 1
    local mCol = ((mIdx - 1) % 2) + 1
    local mRow = math.floor((mIdx - 1) / 2)
    createEggCard(
        frame,
        colX[mCol],
        startY - (mRow * rowStep),
        "mystery",
        "Mystery Egg",
        "Hatches based on how you play.",
        true
    )

    frame:Hide()
end

function AdoptionUI.Refresh()
    if not frame then
        return
    end
    local affinity = getPlayerAffinity()
    for i = 1, #speciesRows do
        local row = speciesRows[i]
        if row.choice == affinity then
            row.badge:SetText("* Affinity")
        else
            row.badge:SetText("")
        end
    end
end

local function buildReleaseConfirmFrame()
    local f = CreateFrame("Frame", "AzerotchiReleaseConfirmFrame", UIParent)
    f:SetSize(336, 178)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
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
        table.insert(UISpecialFrames, "AzerotchiReleaseConfirmFrame")
    end

    local headerBg = ns.ThemeUI.ApplyPanelChrome(f, { headerHeight = 32, rivets = true })
    ns.ThemeUI.CreateCloseButton(f, headerBg, function()
        AdoptionUI.HideReleasePrompt()
    end)

    releaseTitleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    releaseTitleFS:SetPoint("LEFT", headerBg, "LEFT", 12, 0)
    releaseTitleFS:SetText("Let Companion Go?")

    releaseBodyFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    releaseBodyFS:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -46)
    releaseBodyFS:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -46)
    releaseBodyFS:SetJustifyH("LEFT")
    releaseBodyFS:SetText("")

    releaseKeepBtn = ns.ThemeUI.CreateButton(f, 146, 26, "Keep Companion", "default", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        AdoptionUI.HideReleasePrompt()
    end)
    releaseKeepBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 14)
    f._keepBtn = releaseKeepBtn

    releaseConfirmBtn = ns.ThemeUI.CreateButton(f, 146, 26, "Let Go", "danger", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        local targetId = releaseState.petId
        local shouldAdopt = releaseState.adoptAfter == true
        AdoptionUI.HideReleasePrompt()
        local ok, released = ns.Store.ReleasePet(targetId)
        if ok and released then
            ns.Print(released.name .. " bounded off into the wilds of Azeroth. Safe travels, little friend!")
            if shouldAdopt and #ns.Store.ListPets() == 0 then
                AdoptionUI.Show()
            end
        end
    end)
    releaseConfirmBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 14)
    f._confirmBtn = releaseConfirmBtn

    f:Hide()
    return f
end

---@param opts? { adoptAfter?: boolean, pet?: AzerotchiPet }
function AdoptionUI.PromptRelease(opts)
    opts = opts or {}
    local pet = opts.pet or ns.Store.GetActivePet()
    if not pet then
        if opts.adoptAfter then
            AdoptionUI.Show()
        end
        return
    end
    if not releaseFrame then
        releaseFrame = buildReleaseConfirmFrame()
    end
    releaseState.petId = pet.id
    releaseState.adoptAfter = opts.adoptAfter == true

    local spInfo = ns.Species.Get(pet.species)
    local spName = (pet.species == "mystery") and "Mystery Egg" or ((spInfo and spInfo.name) or tostring(pet.species))
    if releaseTitleFS then
        releaseTitleFS:SetText("Let " .. pet.name .. " Go?")
    end
    if releaseBodyFS then
        local body = pet.name .. " (" .. tostring(pet.stage) .. " " .. spName .. ") will wander free into the wilds of Azeroth."
        if releaseState.adoptAfter then
            body = body .. "\n\nEach character raises one companion at a time. Letting " .. pet.name .. " go lets you adopt a brand-new egg right away."
        else
            body = body .. "\n\nAre you sure you want to let " .. pet.name .. " go? This cannot be undone."
        end
        releaseBodyFS:SetText(body)
    end
    if releaseKeepBtn and releaseKeepBtn._txt then
        releaseKeepBtn._txt:SetText("Keep " .. pet.name)
    end
    if releaseConfirmBtn and releaseConfirmBtn._txt then
        releaseConfirmBtn._txt:SetText("Let " .. pet.name .. " Go")
    end
    releaseFrame:Show()
end

function AdoptionUI.HideReleasePrompt()
    if releaseFrame then
        releaseFrame:Hide()
    end
end

---@return boolean
function AdoptionUI.IsReleasePromptShown()
    return releaseFrame ~= nil and releaseFrame:IsShown() == true
end

function AdoptionUI.Show()
    local owned = ns.Store.ListPets()
    local existing = ns.Store.GetActivePet() or owned[1]
    if existing then
        AdoptionUI.PromptRelease({ adoptAfter = true, pet = existing })
        return
    end
    if not frame then
        AdoptionUI.Init()
    end
    setNameError(nil)
    AdoptionUI.Refresh()
    if frame then
        frame:Show()
    end
end

function AdoptionUI.Hide()
    if frame then
        frame:Hide()
    end
end

---@return boolean
function AdoptionUI.IsShown()
    return frame ~= nil and frame:IsShown() == true
end
