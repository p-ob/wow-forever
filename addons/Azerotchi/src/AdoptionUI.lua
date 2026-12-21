---@type string, AzerotchiNS
local _, ns = ...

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
local scrollThumb = nil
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
            out[#out + 1] = {
                choice = sp.id,
                title = sp.eggName,
                speciesName = sp.name,
                subtitle = sp.flavor,
                raceLabel = formatAffinityRaces(sp),
                faction = sp.faction,
                isMystery = false,
                isAffinity = false,
            }
        end
    end
    out[#out + 1] = {
        choice = "mystery",
        title = "Mystery Egg",
        speciesName = "Mystery Companion",
        subtitle = "Hatches into a surprise companion based on how you play.",
        raceLabel = "Playstyle",
        faction = nil,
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
    if type(msg) == "string" and msg ~= "" then
        nameErrorFS:SetText(msg)
        if nameErrorFS.SetTextColor then
            nameErrorFS:SetTextColor(1.0, 0.42, 0.38, 1.0)
        end
    else
        nameErrorFS:SetText("")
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
    ns.Print("Adopted " .. pet.name .. "! Keep adventuring to help your egg hatch.")
end

local function showRowTooltip(row)
    ---@type table?
    local it = row and row.item or nil
    if not GameTooltip or not it or not row.button then
        return
    end
    GameTooltip:SetOwner(row.button, "ANCHOR_RIGHT")
    GameTooltip:SetText(it.title, 1, 0.88, 0.45)
    if it.isMystery then
        GameTooltip:AddLine("Affinity: Dynamic (based on combat, questing, fishing & travel)", 0.78, 0.68, 0.96, true)
    elseif it.isAffinity then
        GameTooltip:AddLine("Affinity Race: " .. it.raceLabel .. " (Your Racial Affinity!)", 1, 0.84, 0.35, true)
    else
        local fText = it.faction and (" — " .. it.faction) or ""
        GameTooltip:AddLine("Affinity Race: " .. it.raceLabel .. fText, 0.80, 0.84, 0.90, true)
    end
    GameTooltip:AddLine(it.subtitle, 0.92, 0.90, 0.86, true)
    if row.choice == selectedChoice then
        GameTooltip:AddLine("|cff6ee87aSelected — click Adopt below to claim this egg.|r", 1, 1, 1, true)
    else
        GameTooltip:AddLine("|cff6ee87aClick to select this egg.|r", 1, 1, 1, true)
    end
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

    local iconSocket = btn:CreateTexture(nil, "BORDER")
    iconSocket:SetSize(38, 38)
    iconSocket:SetPoint("LEFT", btn, "LEFT", 8, 0)
    iconSocket:SetColorTexture(0.055, 0.045, 0.038, 0.96)

    local icon = btn:CreateTexture(nil, "ARTWORK")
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
    local scrollBar = CreateFrame("Button", nil, frame)
    scrollBar:SetSize(12, scrollTrackH)
    scrollBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 16 + ROW_W + 6, LIST_TOP_Y)
    scrollBar:EnableMouse(true)

    local track = scrollBar:CreateTexture(nil, "BORDER")
    track:SetAllPoints(scrollBar)
    track:SetColorTexture(0.08, 0.07, 0.06, 0.94)

    scrollThumb = scrollBar:CreateTexture(nil, "ARTWORK")
    scrollThumb:SetSize(8, 80)
    scrollThumb:SetPoint("TOP", scrollBar, "TOP", 0, 0)
    scrollThumb:SetColorTexture(0.62, 0.47, 0.22, 0.95)
    frame._scrollTrack = scrollBar

    local isDraggingScroll = false
    local dragGrabOffset = nil
    local function getCursorY()
        if type(GetCursorPosition) ~= "function" then
            return nil
        end
        local scale = (scrollBar.GetEffectiveScale and scrollBar:GetEffectiveScale()) or 1
        if scale <= 0 then
            scale = 1
        end
        local _, cy = GetCursorPosition()
        return cy / scale
    end
    local function updateScrollFromCursor()
        local maxOffset = math.max(0, #orderedChoices - VISIBLE_ROWS)
        if maxOffset == 0 then
            return
        end
        if not scrollBar.GetTop or not scrollBar.GetBottom then
            return
        end
        local cy = getCursorY()
        if not cy then
            return
        end
        local top = scrollBar:GetTop()
        local bottom = scrollBar:GetBottom()
        if not top or not bottom or top <= bottom then
            return
        end
        local thumbH = (scrollThumb.GetHeight and scrollThumb:GetHeight()) or 80
        local grab = dragGrabOffset or (thumbH * 0.5)
        local travel = (top - bottom) - thumbH
        local frac = 0
        if travel > 0 then
            local targetThumbTop = cy + grab
            frac = (top - targetThumbTop) / travel
        else
            frac = (top - cy) / (top - bottom)
        end
        if frac < 0 then
            frac = 0
        elseif frac > 1 then
            frac = 1
        end
        local targetOffset = math.floor(frac * maxOffset + 0.5)
        if targetOffset ~= scrollOffset then
            AdoptionUI.SetScrollOffset(targetOffset)
        end
    end

    scrollBar:SetScript("OnEnter", function()
        if scrollThumb then
            scrollThumb:SetColorTexture(0.78, 0.60, 0.30, 1.0)
        end
    end)
    scrollBar:SetScript("OnLeave", function()
        if not isDraggingScroll and scrollThumb then
            scrollThumb:SetColorTexture(0.62, 0.47, 0.22, 0.95)
        end
    end)
    scrollBar:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" then
            return
        end
        isDraggingScroll = true
        if scrollThumb then
            scrollThumb:SetColorTexture(0.86, 0.68, 0.34, 1.0)
        end
        local cy = getCursorY()
        local tTop = scrollThumb and scrollThumb.GetTop and scrollThumb:GetTop() or nil
        local tBot = scrollThumb and scrollThumb.GetBottom and scrollThumb:GetBottom() or nil
        if cy and tTop and tBot and cy <= tTop and cy >= tBot then
            -- Grabbed inside the thumb: preserve exact cursor offset so the thumb never jumps
            dragGrabOffset = tTop - cy
        else
            -- Clicked on the empty track: center the thumb on the clicked point
            local thumbH = (scrollThumb and scrollThumb.GetHeight and scrollThumb:GetHeight()) or 80
            dragGrabOffset = thumbH * 0.5
            updateScrollFromCursor()
        end
        scrollBar:SetScript("OnUpdate", function()
            if isDraggingScroll then
                updateScrollFromCursor()
            end
        end)
    end)
    local function stopScrollDrag()
        if not isDraggingScroll then
            return
        end
        isDraggingScroll = false
        dragGrabOffset = nil
        scrollBar:SetScript("OnUpdate", nil)
        if scrollThumb then
            scrollThumb:SetColorTexture(0.62, 0.47, 0.22, 0.95)
        end
    end
    scrollBar:SetScript("OnMouseUp", stopScrollDrag)
    scrollBar:SetScript("OnHide", stopScrollDrag)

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

            local eTex, u1, u2, v1, v2 = ns.Assets.GetEggTexCoords(item.choice, 4)
            row.icon:SetTexture(eTex, "CLAMP", "CLAMP", "NEAREST")
            row.icon:SetTexCoord(u1, u2, v1, v2)

            row.titleFS:SetText(isSelected and ("|cffffe270" .. item.title .. "|r") or item.title)
            row.subFS:SetText("|cffd6c8b0" .. item.subtitle .. "|r")

            if item.isMystery then
                row.badge:SetText("|cffc2a6ffPlaystyle|r")
                row.bg:SetColorTexture(P.cardMysteryBg[1], P.cardMysteryBg[2], P.cardMysteryBg[3], P.cardMysteryBg[4])
                if isSelected then
                    row.border:SetColorTexture(0.95, 0.80, 0.34, 1.0)
                else
                    row.border:SetColorTexture(0.56, 0.36, 0.72, 0.95)
                end
            else
                if item.isAffinity then
                    row.badge:SetText("|cffffd166* " .. item.raceLabel .. " (Affinity)|r")
                else
                    local raceColor = (item.raceLabel == "Any Race") and "|cff8ea8b8" or "|cffb8a484"
                    row.badge:SetText(raceColor .. item.raceLabel .. "|r")
                end
                if isSelected then
                    row.bg:SetColorTexture(P.cardActiveBg[1], P.cardActiveBg[2], P.cardActiveBg[3], P.cardActiveBg[4])
                    row.border:SetColorTexture(0.95, 0.80, 0.34, 1.0)
                else
                    row.bg:SetColorTexture(P.cardBg[1], P.cardBg[2], P.cardBg[3], P.cardBg[4])
                    row.border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], P.bronzeSubtle[4])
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
        local btnLabel = "Adopt " .. selectedItem.title
        if adoptBtn._txt then
            adoptBtn._txt:SetText(btnLabel)
        elseif adoptBtn.SetText then
            adoptBtn:SetText(btnLabel)
        end
    end

    if scrollThumb and frame._scrollTrack then
        local ratio = (total > 0) and math.min(1, VISIBLE_ROWS / total) or 1
        local thumbH = math.max(24, math.floor(scrollTrackH * ratio + 0.5))
        local travel = math.max(0, scrollTrackH - thumbH)
        local frac = (maxOffset > 0) and (scrollOffset / maxOffset) or 0
        local topY = -math.floor(travel * frac + 0.5)
        scrollThumb:SetSize(8, thumbH)
        scrollThumb:ClearAllPoints()
        scrollThumb:SetPoint("TOP", frame._scrollTrack, "TOP", 0, topY)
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
    AdoptionUI.Init()
    scrollOffset = 0
    selectedChoice = getPlayerAffinity()
    setNameError(nil)
    AdoptionUI.Refresh()
    if frame then
        frame:Show()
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
