---@type string, AzerotchiNS
local _, ns = ...

local C = ns.C
local EV = C.EVENT
local MCAT = C.MILESTONE_CATEGORY

---@type AzerotchiAdoptionUIModule
---@diagnostic disable-next-line: missing-fields
local AdoptionUI = {}
ns.AdoptionUI = AdoptionUI

local VISIBLE_ROWS = 6
local ROW_W = 376
local ROW_H = 52
local ROW_GAP = 6
local LIST_TOP_Y = -98

local RACE_DISPLAY_NAMES = {
    Human = "Human",
    Dwarf = "Dwarf",
    NightElf = "Night Elf",
    Gnome = "Gnome",
    Orc = "Orc",
    Tauren = "Tauren",
    Troll = "Troll",
    Scourge = "Undead",
    Skyborne = "Skyborne",
}

local frame = nil
local nameInput = nil
local namePlaceholderFS = nil
local nameErrorFS = nil
local adoptBtn = nil
local speciesRows = {}
local orderedChoices = {}
local selectedChoice = nil
local scrollOffset = 0
---@type boolean
local milestoneSubscribed = false
local updateScrollThumb = nil
local scrollTrackH = (VISIBLE_ROWS * ROW_H) + ((VISIBLE_ROWS - 1) * ROW_GAP)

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
    if parent.SetFrameStrata then parent:SetFrameStrata("DIALOG") end
    if parent.SetToplevel then parent:SetToplevel(true) end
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

    local headerBg = ns.ThemeUI.ApplyPanelChrome(parent, { headerHeight = 34, rivets = true })

    local title = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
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

---@param sp AzerotchiSpecies
---@return string
local function formatAffinityRaces(sp)
    if type(sp.races) ~= "table" or #sp.races == 0 then
        return "Any Race"
    end
    local names = {}
    for i = 1, #sp.races do
        local token = sp.races[i]
        names[#names + 1] = RACE_DISPLAY_NAMES[token] or token
    end
    return table.concat(names, ", ")
end

---@param affinity AzerotchiSpeciesId
---@return table[]
local function buildOrderedChoices(affinity)
    local allSpecies = ns.Species.GetAll()
    local out = {}
    -- Place the player's racial affinity at the top of the list for instant visibility
    for i = 1, #allSpecies do
        local sp = allSpecies[i]
        if sp.id == affinity then
            out[#out + 1] = {
                choice = sp.id,
                title = sp.eggName,
                speciesName = sp.name,
                subtitle = sp.flavor,
                raceLabel = formatAffinityRaces(sp),
                faction = sp.faction,
                isMystery = false,
                isAffinity = true,
            }
        end
    end
    for i = 1, #allSpecies do
        local sp = allSpecies[i]
        if sp.id ~= affinity then
            local unlocked = (ns.Store and ns.Store.IsSpeciesUnlocked) and ns.Store.IsSpeciesUnlocked(sp.id) or (sp.unlockMilestoneId == nil)
            local unlockDef = (sp.unlockMilestoneId and ns.Milestones and ns.Milestones.Get) and ns.Milestones.Get(sp.unlockMilestoneId) or nil
            out[#out + 1] = {
                choice = sp.id,
                title = sp.eggName,
                speciesName = sp.name,
                subtitle = unlocked and sp.flavor or ("Locked — " .. (sp.unlockHint or "Earn its milestone")),
                raceLabel = formatAffinityRaces(sp),
                faction = sp.faction,
                rarity = sp.rarity,
                unlocked = unlocked,
                unlockHint = sp.unlockHint,
                isBoss = (unlockDef and unlockDef.category == MCAT.BOSSES) and true or false,
                isMystery = false,
                isAffinity = false,
            }
        end
    end
    out[#out + 1] = {
        choice = "mystery",
        title = "Mystery Egg",
        speciesName = "Mystery Companion",
        subtitle = "Hatches into a surprise random starter companion.",
        raceLabel = "Random",
        faction = nil,
        unlocked = true,
        isMystery = true,
        isAffinity = false,
    }
    return out
end

---@param msg? string
local function setNameError(msg)
    if not nameErrorFS then
        return
    end
    local maxPerChar = (ns.Store and ns.Store.MAX_PETS_PER_CHAR) or 3
    local ownCount = (ns.Store and ns.Store.ListPets) and #ns.Store.ListPets() or 0
    local isRosterFull = (ownCount >= maxPerChar)
    if type(msg) == "string" and msg ~= "" then
        nameErrorFS:SetText(msg)
        if nameErrorFS.SetTextColor then
            nameErrorFS:SetTextColor(1.0, 0.42, 0.38, 1.0)
        end
    elseif isRosterFull then
        nameErrorFS:SetText("Your " .. tostring(maxPerChar) .. " / " .. tostring(maxPerChar) .. " companion slots are full. Let one go in Daycare first.")
        if nameErrorFS.SetTextColor then
            nameErrorFS:SetTextColor(1.0, 0.45, 0.40, 1.0)
        end
    else
        local active = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
        if active then
            nameErrorFS:SetText("|cffffd166" .. active.name .. " will relax in Daycare while you raise your new egg.|r")
            if nameErrorFS.SetTextColor then
                nameErrorFS:SetTextColor(1.0, 0.88, 0.45, 1.0)
            end
        else
            nameErrorFS:SetText("")
        end
    end
end

local function syncPlaceholder()
    if not namePlaceholderFS then
        return
    end
    local txt = (nameInput and nameInput.GetText) and nameInput:GetText() or ""
    if txt ~= "" then
        namePlaceholderFS:Hide()
    else
        namePlaceholderFS:Show()
    end
end

---@param choice AzerotchiEggChoice
local function adoptChoice(choice)
    local rawName = (nameInput and nameInput.GetText) and nameInput:GetText() or ""
    local prevActive = ns.Store.GetActivePet()
    local pet, _, errMsg = ns.Store.AdoptEgg(choice, rawName)
    if not pet then
        setNameError(errMsg or "Give your companion a name first!")
        if nameInput and nameInput.SetFocus then
            nameInput:SetFocus()
        end
        return
    end
    setNameError(nil)
    if nameInput and nameInput.SetText then
        nameInput:SetText("")
    end
    syncPlaceholder()
    AdoptionUI.Hide()
    if ns.ShellUI then
        ns.ShellUI.Show()
        ns.ShellUI.TriggerReaction("hatch", 3.0)
        ns.ShellUI.Refresh()
    end
    if ns.MenagerieUI and ns.MenagerieUI.IsShown() then
        ns.MenagerieUI.Refresh()
    end
    if ns.HubUI and ns.HubUI.IsShown and ns.HubUI.IsShown() then
        ns.HubUI.Refresh()
    end
    if prevActive then
        ns.Print("Welcomed " .. pet.name .. "'s egg into your shell! " .. prevActive.name .. " trotted off to snooze in Companion Daycare.")
    else
        ns.Print("Welcomed " .. pet.name .. "'s egg into your shell! Keep adventuring (or cozy up by a campfire) to help it hatch.")
    end
end

local function showRowTooltip(row)
    ---@type table?
    local it = row and row.item or nil
    if not GameTooltip or not it or not row.button then
        return
    end
    local rar = (it.rarity and ns.Milestones and ns.Milestones.GetRarityDef) and ns.Milestones.GetRarityDef(it.rarity) or nil
    GameTooltip:SetOwner(row.button, "ANCHOR_RIGHT")
    if rar then
        GameTooltip:SetText(it.title, rar.r, rar.g, rar.b)
    else
        GameTooltip:SetText(it.title, 1, 0.88, 0.45)
    end
    if it.unlocked == false then
        local kindLabel = it.isBoss and "Boss Companion" or "Companion"
        local tierLabel = rar and (rar.name .. " " .. kindLabel) or ("Unlockable " .. kindLabel)
        GameTooltip:AddLine(tierLabel .. " (Locked)", 0.90, 0.45, 0.42, true)
        GameTooltip:AddLine(it.unlockHint or "Earn its milestone", 0.96, 0.84, 0.52, true)
        GameTooltip:Show()
        return
    end
    if it.isMystery then
        GameTooltip:AddLine("Random Starter Companion", 0.78, 0.68, 0.96, true)
    elseif it.isAffinity then
        GameTooltip:AddLine("Affinity Race: " .. it.raceLabel .. " (Your Racial Affinity!)", 1, 0.84, 0.35, true)
        GameTooltip:AddLine("+20% passive Growth XP bonus while raised by this character.", 0.58, 0.90, 0.62, true)
    elseif rar then
        GameTooltip:AddLine(rar.name .. " Companion — Unlocked!", rar.r, rar.g, rar.b, true)
    else
        local fText = it.faction and (" — " .. it.faction) or ""
        GameTooltip:AddLine("Affinity Race: " .. it.raceLabel .. fText, 0.80, 0.84, 0.90, true)
    end
    GameTooltip:AddLine(it.subtitle, 0.92, 0.90, 0.86, true)
    GameTooltip:Show()
end

---@param parent any
---@param slotIndex integer
---@return table row
local function createListRow(parent, slotIndex)
    local y = LIST_TOP_Y - ((slotIndex - 1) * (ROW_H + ROW_GAP))
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(ROW_W, ROW_H)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y)

    local bg, border = ns.ThemeUI.ApplyCardChrome(btn, false)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(bg)
    hl:SetColorTexture(0.96, 0.80, 0.38, 0.16)

    local iconSocketBorder = btn:CreateTexture(nil, "BORDER")
    iconSocketBorder:SetSize(40, 40)
    iconSocketBorder:SetPoint("LEFT", btn, "LEFT", 7, 0)
    iconSocketBorder:SetColorTexture(0.36, 0.28, 0.16, 0.85)

    local iconSocket = btn:CreateTexture(nil, "ARTWORK")
    iconSocket:SetSize(36, 36)
    iconSocket:SetPoint("CENTER", iconSocketBorder, "CENTER", 0, 0)
    iconSocket:SetColorTexture(0.055, 0.045, 0.038, 0.96)

    local icon = btn:CreateTexture(nil, "OVERLAY")
    icon:SetSize(32, 32)
    icon:SetPoint("CENTER", iconSocket, "CENTER", 0, 0)

    local titleFS = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleFS:SetPoint("TOPLEFT", iconSocket, "TOPRIGHT", 10, -2)
    titleFS:SetPoint("RIGHT", btn, "RIGHT", -124, 0)
    titleFS:SetJustifyH("LEFT")

    local badgeFS = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    badgeFS:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -10, -9)
    badgeFS:SetJustifyH("RIGHT")

    local subFS = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subFS:SetPoint("TOPLEFT", titleFS, "BOTTOMLEFT", 0, -4)
    subFS:SetPoint("RIGHT", btn, "RIGHT", -10, 0)
    subFS:SetJustifyH("LEFT")

    local row = {
        choice = nil,
        item = nil,
        button = btn,
        bg = bg,
        border = border,
        iconSocketBorder = iconSocketBorder,
        icon = icon,
        titleFS = titleFS,
        subFS = subFS,
        badge = badgeFS,
    }

    btn:SetScript("OnClick", function()
        if row.choice then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            AdoptionUI.SelectChoice(row.choice)
        end
    end)

    btn:SetScript("OnEnter", function()
        showRowTooltip(row)
    end)

    btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    return row
end

function AdoptionUI.Init()
    if frame then
        return
    end
    frame = CreateFrame("Frame", "AzerotchiAdoptionFrame", UIParent)
    createDialogChrome(frame, 428, 494, "Adopt a Companion Egg", function()
        AdoptionUI.Hide()
    end)

    local nameLbl = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    nameLbl:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -48)
    nameLbl:SetText("Companion Name:")

    nameInput = CreateFrame("EditBox", nil, frame)
    nameInput:SetSize(286, 24)
    nameInput:SetPoint("LEFT", nameLbl, "RIGHT", 8, 0)
    if nameInput.SetAutoFocus then nameInput:SetAutoFocus(false) end
    if nameInput.SetMaxLetters then nameInput:SetMaxLetters(ns.Store.MAX_NAME_LENGTH or 20) end
    if nameInput.SetFontObject then nameInput:SetFontObject("GameFontHighlight") end
    if nameInput.SetTextInsets then nameInput:SetTextInsets(8, 8, 0, 0) end
    local inputBorder = nameInput:CreateTexture(nil, "BACKGROUND")
    inputBorder:SetAllPoints(nameInput)
    inputBorder:SetColorTexture(0.56, 0.42, 0.20, 0.95)
    local inputBg = nameInput:CreateTexture(nil, "BORDER")
    inputBg:SetPoint("TOPLEFT", nameInput, "TOPLEFT", 1, -1)
    inputBg:SetPoint("BOTTOMRIGHT", nameInput, "BOTTOMRIGHT", -1, 1)
    inputBg:SetColorTexture(0.055, 0.045, 0.038, 0.98)

    namePlaceholderFS = nameInput:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    namePlaceholderFS:SetPoint("LEFT", nameInput, "LEFT", 8, 0)
    namePlaceholderFS:SetText("|cff7f7260Enter a name for your companion...|r")

    nameInput:SetScript("OnEscapePressed", function(self)
        if self.ClearFocus then self:ClearFocus() end
    end)
    nameInput:SetScript("OnEnterPressed", function()
        if selectedChoice then
            adoptChoice(selectedChoice)
        end
    end)
    nameInput:SetScript("OnTextChanged", function()
        setNameError(nil)
        syncPlaceholder()
    end)
    frame._nameInput = nameInput

    nameErrorFS = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    nameErrorFS:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -73)
    nameErrorFS:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -16, -73)
    nameErrorFS:SetJustifyH("LEFT")
    nameErrorFS:SetText("")
    frame._nameErrorFS = nameErrorFS

    local divider = frame:CreateTexture(nil, "ARTWORK")
    divider:SetSize(396, 1)
    divider:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -90)
    divider:SetColorTexture(0.45, 0.34, 0.18, 0.65)

    -- Single-column scrollable list of 6 visible rows (12 eggs total)
    speciesRows = {}
    for i = 1, VISIBLE_ROWS do
        speciesRows[i] = createListRow(frame, i)
    end
    frame._speciesRows = speciesRows

    -- Interactive vertical scrollbar track + draggable thumb
    local scrollBar
    scrollBar, _, updateScrollThumb = ns.ThemeUI.CreateScrollbar(frame, {
        width = 12,
        height = scrollTrackH,
        getMaxOffset = function() return math.max(0, #orderedChoices - VISIBLE_ROWS) end,
        getOffset = function() return scrollOffset end,
        setOffset = function(v) AdoptionUI.SetScrollOffset(v) end,
    })
    scrollBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 16 + ROW_W + 6, LIST_TOP_Y)
    frame._scrollTrack = scrollBar

    if frame.EnableMouseWheel then
        frame:EnableMouseWheel(true)
    end
    frame:SetScript("OnMouseWheel", function(_, delta)
        if delta > 0 then
            AdoptionUI.SetScrollOffset(scrollOffset - 1)
        elseif delta < 0 then
            AdoptionUI.SetScrollOffset(scrollOffset + 1)
        end
    end)

    adoptBtn = ns.ThemeUI.CreateButton(frame, 396, 28, "Adopt Companion Egg", "primary", function()
        if not selectedChoice then
            return
        end
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        adoptChoice(selectedChoice)
    end)
    adoptBtn:SetPoint("BOTTOM", frame, "BOTTOM", 0, 14)
    frame._adoptBtn = adoptBtn

    if not milestoneSubscribed and ns.Events then
        milestoneSubscribed = true
        ns.Events.On(EV.ON_MILESTONE_UNLOCKED, function()
            if frame and frame:IsShown() then
                AdoptionUI.Refresh()
            end
        end)
        ns.Events.On(EV.ON_PET_RELEASED, function()
            if frame and frame:IsShown() then
                setNameError(nil)
                AdoptionUI.Refresh()
            end
        end)
    end

    frame:Hide()
end

---@param choice AzerotchiEggChoice
function AdoptionUI.SelectChoice(choice)
    selectedChoice = choice
    AdoptionUI.Refresh()
end

---@return AzerotchiEggChoice?
function AdoptionUI.GetSelectedChoice()
    return selectedChoice
end

---@param offset integer
function AdoptionUI.SetScrollOffset(offset)
    local maxOffset = math.max(0, #orderedChoices - VISIBLE_ROWS)
    if offset < 0 then
        offset = 0
    elseif offset > maxOffset then
        offset = maxOffset
    end
    scrollOffset = offset
    AdoptionUI.Refresh()
end

---@return integer
function AdoptionUI.GetScrollOffset()
    return scrollOffset
end

function AdoptionUI.Refresh()
    if not frame then
        return
    end
    local affinity = getPlayerAffinity()
    orderedChoices = buildOrderedChoices(affinity)
    if not selectedChoice then
        selectedChoice = affinity
    end
    local total = #orderedChoices
    local maxOffset = math.max(0, total - VISIBLE_ROWS)
    if scrollOffset > maxOffset then
        scrollOffset = maxOffset
    elseif scrollOffset < 0 then
        scrollOffset = 0
    end

    local selectedItem = nil
    for i = 1, total do
        if orderedChoices[i].choice == selectedChoice then
            selectedItem = orderedChoices[i]
            break
        end
    end
    if not selectedItem and total > 0 then
        selectedItem = orderedChoices[1]
        selectedChoice = selectedItem.choice
    end

    local P = ns.ThemeUI.PALETTE
    for i = 1, VISIBLE_ROWS do
        local row = speciesRows[i]
        local item = orderedChoices[scrollOffset + i]
        if item then
            local isSelected = (item.choice == selectedChoice)
            row.choice = item.choice
            row.item = item

            local eTex, u1, u2, v1, v2, eFilter = ns.Assets.GetEggTexCoords(item.choice, 4)
            row.icon:SetTexture(eTex, "CLAMP", "CLAMP", eFilter or "NEAREST")
            row.icon:SetTexCoord(u1, u2, v1, v2)

            local isLocked = (item.unlocked == false)
            local rar = (item.rarity and ns.Milestones and ns.Milestones.GetRarityDef) and ns.Milestones.GetRarityDef(item.rarity) or nil

            if isLocked then
                if row.icon.SetVertexColor then row.icon:SetVertexColor(0.18, 0.18, 0.20, 1) end
                if row.icon.SetAlpha then row.icon:SetAlpha(0.60) end
                if row.iconSocketBorder then
                    if rar then
                        row.iconSocketBorder:SetColorTexture(rar.r * 0.50, rar.g * 0.50, rar.b * 0.50, 0.72)
                    else
                        row.iconSocketBorder:SetColorTexture(0.30, 0.26, 0.22, 0.72)
                    end
                end
                row.titleFS:SetText("|cff8c8c8c" .. item.title .. "|r")
                row.subFS:SetText("|cff9d8c78" .. item.subtitle .. "|r")
                row.badge:SetText("|cffff6b6bLocked|r")
                ns.ThemeUI.SetCardFill(row.bg, P.cardBg[1], P.cardBg[2], P.cardBg[3], 0.76)
                if isSelected then
                    row.border:SetColorTexture(0.76, 0.42, 0.36, 0.95)
                else
                    row.border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.65)
                end
            else
                if row.icon.SetVertexColor then row.icon:SetVertexColor(1, 1, 1, 1) end
                if row.icon.SetAlpha then row.icon:SetAlpha(1.0) end
                if row.iconSocketBorder then
                    if rar then
                        row.iconSocketBorder:SetColorTexture(rar.r, rar.g, rar.b, 0.95)
                    elseif item.isMystery then
                        row.iconSocketBorder:SetColorTexture(0.56, 0.36, 0.72, 0.95)
                    else
                        row.iconSocketBorder:SetColorTexture(0.36, 0.28, 0.16, 0.85)
                    end
                end
                if rar then
                    row.titleFS:SetText("|c" .. rar.hex .. item.title .. "|r")
                else
                    row.titleFS:SetText(isSelected and ("|cffffe270" .. item.title .. "|r") or item.title)
                end
                row.subFS:SetText("|cffd6c8b0" .. item.subtitle .. "|r")

                if item.isMystery then
                    row.badge:SetText("|cffc2a6ffRandom|r")
                    ns.ThemeUI.SetCardFill(row.bg, P.cardMysteryBg[1], P.cardMysteryBg[2], P.cardMysteryBg[3], P.cardMysteryBg[4])
                    if isSelected then
                        row.border:SetColorTexture(0.95, 0.80, 0.34, 1.0)
                    else
                        row.border:SetColorTexture(0.56, 0.36, 0.72, 0.95)
                    end
                else
                    if item.isAffinity then
                        row.badge:SetText("|cffffd166* " .. item.raceLabel .. " (Affinity +20% XP)|r")
                    elseif rar then
                        row.badge:SetText("|c" .. rar.hex .. rar.name .. "|r")
                    else
                        local raceColor = (item.raceLabel == "Any Race") and "|cff8ea8b8" or "|cffb8a484"
                        row.badge:SetText(raceColor .. item.raceLabel .. "|r")
                    end
                    if isSelected then
                        ns.ThemeUI.SetCardFill(row.bg, P.cardActiveBg[1], P.cardActiveBg[2], P.cardActiveBg[3], P.cardActiveBg[4])
                        row.border:SetColorTexture(0.95, 0.80, 0.34, 1.0)
                    else
                        ns.ThemeUI.SetCardFill(row.bg, P.cardBg[1], P.cardBg[2], P.cardBg[3], P.cardBg[4])
                        row.border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], P.bronzeSubtle[4])
                    end
                end
            end
            row.button:Show()
        else
            row.choice = nil
            row.item = nil
            row.button:Hide()
        end
    end

    if adoptBtn and selectedItem then
        local maxPerChar = (ns.Store and ns.Store.MAX_PETS_PER_CHAR) or 3
        local ownCount = (ns.Store and ns.Store.ListPets) and #ns.Store.ListPets() or 0
        if ownCount >= maxPerChar then
            local fullLabel = "Slots Full (" .. tostring(ownCount) .. "/" .. tostring(maxPerChar) .. ") — Release in Daycare"
            if adoptBtn._txt then
                adoptBtn._txt:SetText(fullLabel)
            elseif adoptBtn.SetText then
                adoptBtn:SetText(fullLabel)
            end
            if adoptBtn.Disable then adoptBtn:Disable() end
            if adoptBtn.SetAlpha then adoptBtn:SetAlpha(0.55) end
        elseif selectedItem.unlocked == false then
            local lockLabel = "Locked — " .. (selectedItem.unlockHint or "Earn Milestone")
            if adoptBtn._txt then
                adoptBtn._txt:SetText(lockLabel)
            elseif adoptBtn.SetText then
                adoptBtn:SetText(lockLabel)
            end
            if adoptBtn.Disable then adoptBtn:Disable() end
            if adoptBtn.SetAlpha then adoptBtn:SetAlpha(0.55) end
        else
            local btnLabel = "Adopt " .. selectedItem.title
            if adoptBtn._txt then
                adoptBtn._txt:SetText(btnLabel)
            elseif adoptBtn.SetText then
                adoptBtn:SetText(btnLabel)
            end
            if adoptBtn.Enable then adoptBtn:Enable() end
            if adoptBtn.SetAlpha then adoptBtn:SetAlpha(1.0) end
        end
    end

    if updateScrollThumb then
        updateScrollThumb(total, VISIBLE_ROWS, scrollOffset)
    end

    -- Refresh tooltip if a list row currently owns it (e.g. after mouse-wheel scroll or selection change)
    if GameTooltip and GameTooltip.IsShown and GameTooltip:IsShown() and GameTooltip.IsOwned then
        for i = 1, VISIBLE_ROWS do
            local row = speciesRows[i]
            if row and row.button and GameTooltip:IsOwned(row.button) then
                if row.item then
                    showRowTooltip(row)
                else
                    GameTooltip:Hide()
                end
                break
            end
        end
    end

    syncPlaceholder()
end

local function buildReleaseConfirmFrame()
    local f = CreateFrame("Frame", "AzerotchiReleaseConfirmFrame", UIParent)
    f:SetSize(336, 178)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
    f:SetFrameStrata("DIALOG")
    if f.SetToplevel then f:SetToplevel(true) end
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
            if shouldAdopt then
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
    local owned = ns.Store.ListPets()
    local pet = opts.pet or ns.Store.GetActivePet() or owned[1]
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
    releaseFrame:Show()
    if releaseFrame.Raise then releaseFrame:Raise() end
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
    AdoptionUI.Init()
    scrollOffset = 0
    selectedChoice = getPlayerAffinity()
    setNameError(nil)
    AdoptionUI.Refresh()
    if frame then
        frame:Show()
        if frame.Raise then frame:Raise() end
    end
    if nameInput and nameInput.SetFocus then
        nameInput:SetFocus()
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
