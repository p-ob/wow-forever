---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiAdoptionUIModule
---@diagnostic disable-next-line: missing-fields
local AdoptionUI = {}
ns.AdoptionUI = AdoptionUI

local frame = nil
local nameInput = nil
local speciesRows = {}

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

---@param choice AzerotchiEggChoice
local function adoptChoice(choice)
    local customName = nil
    if nameInput and nameInput.GetText then
        local raw = nameInput:GetText()
        if type(raw) == "string" then
            local trimmed = raw:match("^%s*(.-)%s*$")
            if trimmed and trimmed ~= "" then
                customName = trimmed
            end
        end
    end

    local pet = ns.Store.AdoptEgg(choice, customName)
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
---@param y number
---@param choice AzerotchiEggChoice
---@param title string
---@param subtitle string
---@param isMystery boolean
---@return table row
local function createEggCard(parent, y, choice, title, subtitle, isMystery)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(336, 52)
    btn:SetPoint("TOP", parent, "TOP", 0, y)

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

    local titleFS = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleFS:SetPoint("TOPLEFT", btn, "TOPLEFT", 50, -6)
    titleFS:SetJustifyH("LEFT")
    titleFS:SetText(title)

    local subFS = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subFS:SetPoint("TOPLEFT", titleFS, "BOTTOMLEFT", 0, -3)
    subFS:SetPoint("RIGHT", btn, "RIGHT", -10, 0)
    subFS:SetJustifyH("LEFT")
    subFS:SetText(subtitle)

    local badgeFS = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    badgeFS:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -10, -7)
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
    createDialogChrome(frame, 364, 466, "Adopt a Companion Egg", function()
        AdoptionUI.Hide()
    end)

    local nameLbl = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameLbl:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -44)
    nameLbl:SetText("Optional Name:")

    nameInput = CreateFrame("EditBox", nil, frame)
    nameInput:SetSize(220, 22)
    nameInput:SetPoint("LEFT", nameLbl, "RIGHT", 8, 0)
    if nameInput.SetAutoFocus then nameInput:SetAutoFocus(false) end
    if nameInput.SetMaxLetters then nameInput:SetMaxLetters(20) end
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

    local allSpecies = ns.Species.GetAll()
    local y = -74
    speciesRows = {}
    for i = 1, #allSpecies do
        local sp = allSpecies[i]
        speciesRows[#speciesRows + 1] = createEggCard(frame, y, sp.id, sp.eggName, sp.flavor, false)
        y = y - 56
    end

    local divider = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    divider:SetPoint("TOP", frame, "TOP", 0, y - 4)
    divider:SetText("--- or let Azeroth decide ---")

    createEggCard(
        frame,
        y - 24,
        "mystery",
        "Mystery Egg",
        "Hatches based on how you play (combat, fishing, questing, travel).",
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

function AdoptionUI.Show()
    if not frame then
        AdoptionUI.Init()
    end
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
