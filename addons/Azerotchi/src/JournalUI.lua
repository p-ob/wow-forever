---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiJournalUIModule
---@diagnostic disable-next-line: missing-fields
local JournalUI = {}
ns.JournalUI = JournalUI

local VISIBLE_ROWS = 7
local ROW_HEIGHT = 36
local ROW_GAP = 4

local KIND_COLORS = {
    milestone = { 0.95, 0.78, 0.28 },
    mood = { 0.94, 0.45, 0.56 },
    care = { 0.38, 0.84, 0.52 },
    world = { 0.42, 0.76, 0.96 },
}

local FILTER_DEFS = {
    { id = "all", label = "All", width = 56 },
    { id = "milestone", label = "Milestones", width = 90 },
    { id = "mood_care", label = "Mood & Care", width = 104 },
    { id = "world", label = "World", width = 66 },
}

local frame = nil
local petIcon = nil
local titleFS = nil
local subFS = nil
local emptyLabel = nil
local filterButtons = {}
local entryRows = {}
local scrollLabel = nil
local newerBtn = nil
local olderBtn = nil
local clearBtn = nil

---@type string?
local viewingPetId = nil
---@type AzerotchiLogFilter
local activeFilter = "all"
local scrollOffset = 0

---@param entryAt number
---@param now? number
---@return string
function JournalUI.FormatRelativeTime(entryAt, now)
    local ts = now or ns.Store.Now()
    local diff = ts - (entryAt or ts)
    if diff < 0 then
        diff = 0
    end
    if diff < 60 then
        return "Just now"
    elseif diff < 3600 then
        return tostring(math.floor(diff / 60)) .. "m ago"
    elseif diff < 86400 then
        return tostring(math.floor(diff / 3600)) .. "h ago"
    elseif diff < 172800 then
        return "Yesterday"
    end
    return tostring(math.floor(diff / 86400)) .. "d ago"
end

---@return AzerotchiPet?
local function resolvePet()
    if viewingPetId then
        local p = ns.Store.GetPet(viewingPetId)
        if p then
            return p
        end
    end
    local active = ns.Store.GetActivePet()
    if active then
        viewingPetId = active.id
    else
        viewingPetId = nil
    end
    return active
end

---@param parent any
---@param index integer
---@return table
local function createEntryRow(parent, index)
    local y = -76 - ((index - 1) * (ROW_HEIGHT + ROW_GAP))
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(392, ROW_HEIGHT)
    row:SetPoint("TOP", parent, "TOP", 0, y)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    bg:SetColorTexture(0.13, 0.19, 0.31, 0.90)

    local accent = row:CreateTexture(nil, "ARTWORK")
    accent:SetSize(4, ROW_HEIGHT - 4)
    accent:SetPoint("LEFT", row, "LEFT", 2, 0)
    accent:SetColorTexture(0.95, 0.78, 0.28, 1)

    local timeFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    timeFS:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -5)
    timeFS:SetJustifyH("RIGHT")

    local textFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    textFS:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -5)
    textFS:SetPoint("RIGHT", timeFS, "LEFT", -8, 0)
    textFS:SetJustifyH("LEFT")

    local reasonFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    reasonFS:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 12, 4)
    reasonFS:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    reasonFS:SetJustifyH("LEFT")

    row:Hide()
    return {
        frame = row,
        bg = bg,
        accent = accent,
        textFS = textFS,
        reasonFS = reasonFS,
        timeFS = timeFS,
    }
end

function JournalUI.Init()
    if frame then
        return
    end
    frame = CreateFrame("Frame", "AzerotchiJournalFrame", UIParent)
    frame:SetSize(420, 396)
    frame:SetPoint("CENTER", UIParent, "CENTER", 20, 20)
    if frame.SetFrameStrata then
        frame:SetFrameStrata("DIALOG")
    end
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    if frame.EnableMouseWheel then
        frame:EnableMouseWheel(true)
        frame:SetScript("OnMouseWheel", function(_, delta)
            if delta > 0 then
                JournalUI.SetScrollOffset(scrollOffset - 1)
            elseif delta < 0 then
                JournalUI.SetScrollOffset(scrollOffset + 1)
            end
        end)
    end
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if self.StartMoving then self:StartMoving() end
    end)
    frame:SetScript("OnDragStop", function(self)
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
    end)

    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "AzerotchiJournalFrame")
    end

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
    headerBg:SetHeight(40)
    headerBg:SetColorTexture(0.16, 0.24, 0.39, 0.96)

    petIcon = frame:CreateTexture(nil, "OVERLAY")
    petIcon:SetSize(28, 28)
    petIcon:SetPoint("LEFT", headerBg, "LEFT", 10, 0)

    titleFS = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleFS:SetPoint("TOPLEFT", petIcon, "TOPRIGHT", 8, -1)
    titleFS:SetJustifyH("LEFT")
    titleFS:SetText("Pet Journal")

    subFS = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subFS:SetPoint("BOTTOMLEFT", petIcon, "BOTTOMRIGHT", 8, 0)
    subFS:SetJustifyH("LEFT")

    local closeBtn = CreateFrame("Button", nil, frame)
    closeBtn:SetSize(22, 22)
    closeBtn:SetPoint("RIGHT", headerBg, "RIGHT", -8, 0)
    local closeTxt = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    closeTxt:SetPoint("CENTER", closeBtn, "CENTER", 0, 0)
    closeTxt:SetText("X")
    closeBtn:SetScript("OnClick", function()
        JournalUI.Hide()
    end)

    -- Filter pills row
    filterButtons = {}
    local curX = 14
    for i = 1, #FILTER_DEFS do
        local def = FILTER_DEFS[i]
        local btn = CreateFrame("Button", nil, frame)
        btn:SetSize(def.width, 22)
        btn:SetPoint("TOPLEFT", frame, "TOPLEFT", curX, -48)
        curX = curX + def.width + 6

        local bg = btn:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(btn)
        bg:SetColorTexture(0.14, 0.21, 0.34, 0.92)

        local hl = btn:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(btn)
        hl:SetColorTexture(0.95, 0.82, 0.42, 0.18)

        local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        txt:SetPoint("CENTER", btn, "CENTER", 0, 0)
        txt:SetText(def.label)

        btn:SetScript("OnClick", function()
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            JournalUI.SetFilter(def.id)
        end)

        filterButtons[def.id] = { btn = btn, bg = bg, txt = txt }
    end

    emptyLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyLabel:SetPoint("TOP", frame, "TOP", 0, -140)
    emptyLabel:SetText("No journal entries yet. Go adventure with your companion!")

    entryRows = {}
    for i = 1, VISIBLE_ROWS do
        entryRows[i] = createEntryRow(frame, i)
    end

    -- Footer controls: Clear Log + scroll indicator + Newer/Older buttons
    clearBtn = CreateFrame("Button", nil, frame)
    clearBtn:SetSize(78, 22)
    clearBtn:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 12)
    local clearBg = clearBtn:CreateTexture(nil, "BACKGROUND")
    clearBg:SetAllPoints(clearBtn)
    clearBg:SetColorTexture(0.36, 0.17, 0.22, 0.95)
    local clearHl = clearBtn:CreateTexture(nil, "HIGHLIGHT")
    clearHl:SetAllPoints(clearBtn)
    clearHl:SetColorTexture(1, 0.55, 0.55, 0.18)
    local clearTxt = clearBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    clearTxt:SetPoint("CENTER", clearBtn, "CENTER", 0, 0)
    clearTxt:SetText("Clear Log")
    clearBtn:SetScript("OnClick", function()
        local pet = resolvePet()
        if pet then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            ns.Store.ClearLog(pet)
            scrollOffset = 0
            JournalUI.Refresh()
        end
    end)

    scrollLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    scrollLabel:SetPoint("BOTTOM", frame, "BOTTOM", -10, 17)

    olderBtn = CreateFrame("Button", nil, frame)
    olderBtn:SetSize(64, 22)
    olderBtn:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 12)
    local olderBg = olderBtn:CreateTexture(nil, "BACKGROUND")
    olderBg:SetAllPoints(olderBtn)
    olderBg:SetColorTexture(0.16, 0.24, 0.39, 0.95)
    local olderTxt = olderBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    olderTxt:SetPoint("CENTER", olderBtn, "CENTER", 0, 0)
    olderTxt:SetText("Older >")
    olderBtn:SetScript("OnClick", function()
        JournalUI.SetScrollOffset(scrollOffset + VISIBLE_ROWS)
    end)

    newerBtn = CreateFrame("Button", nil, frame)
    newerBtn:SetSize(68, 22)
    newerBtn:SetPoint("RIGHT", olderBtn, "LEFT", -6, 0)
    local newerBg = newerBtn:CreateTexture(nil, "BACKGROUND")
    newerBg:SetAllPoints(newerBtn)
    newerBg:SetColorTexture(0.16, 0.24, 0.39, 0.95)
    local newerTxt = newerBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    newerTxt:SetPoint("CENTER", newerBtn, "CENTER", 0, 0)
    newerTxt:SetText("< Newer")
    newerBtn:SetScript("OnClick", function()
        JournalUI.SetScrollOffset(scrollOffset - VISIBLE_ROWS)
    end)

    frame:Hide()
end

---@param filter AzerotchiLogFilter
function JournalUI.SetFilter(filter)
    activeFilter = filter or "all"
    scrollOffset = 0
    JournalUI.Refresh()
end

---@return AzerotchiLogFilter
function JournalUI.GetFilter()
    return activeFilter
end

---@return string?
function JournalUI.GetPetId()
    return viewingPetId
end

---@param offset integer
function JournalUI.SetScrollOffset(offset)
    local pet = resolvePet()
    local entries = ns.Store.GetLog(pet, activeFilter)
    local maxOffset = math.max(0, #entries - VISIBLE_ROWS)
    if offset < 0 then
        offset = 0
    elseif offset > maxOffset then
        offset = maxOffset
    end
    scrollOffset = offset
    JournalUI.Refresh()
end

---@return integer
function JournalUI.GetScrollOffset()
    return scrollOffset
end

function JournalUI.Refresh()
    if not frame then
        return
    end
    local pet = resolvePet()

    for id, fb in pairs(filterButtons) do
        if id == activeFilter then
            fb.bg:SetColorTexture(0.28, 0.42, 0.64, 0.98)
        else
            fb.bg:SetColorTexture(0.14, 0.21, 0.34, 0.90)
        end
    end

    if not pet then
        if titleFS then titleFS:SetText("Pet Journal") end
        if subFS then subFS:SetText("No active companion") end
        if petIcon then petIcon:Hide() end
        if emptyLabel then
            emptyLabel:SetText("Adopt a companion to start their journal!")
            emptyLabel:Show()
        end
        for i = 1, VISIBLE_ROWS do
            entryRows[i].frame:Hide()
        end
        if scrollLabel then scrollLabel:SetText("") end
        if newerBtn then newerBtn:Hide() end
        if olderBtn then olderBtn:Hide() end
        if clearBtn then clearBtn:Hide() end
        return
    end

    local entries = ns.Store.GetLog(pet, activeFilter)
    local totalAll = (type(pet.log) == "table") and #pet.log or 0
    local maxOffset = math.max(0, #entries - VISIBLE_ROWS)
    if scrollOffset > maxOffset then
        scrollOffset = maxOffset
    elseif scrollOffset < 0 then
        scrollOffset = 0
    end

    local info = ns.Species.Get(pet.species)
    local spName = (pet.species == "mystery") and "Mystery Egg" or ((info and info.name) or tostring(pet.species))
    if titleFS then
        titleFS:SetText(pet.name .. "'s Journal")
    end
    if subFS then
        local countLabel = (totalAll == 1) and "1 entry" or (tostring(totalAll) .. " entries")
        local stageLabel = (pet.stage == "egg") and "Egg" or ((pet.stage == "adult") and "Adult" or "Baby")
        subFS:SetText("|cff9bb4d4" .. spName .. " • " .. stageLabel .. " • " .. countLabel .. "|r")
    end

    if petIcon then
        if pet.stage == "egg" then
            local eTex, u1, u2, v1, v2 = ns.Assets.GetEggTexCoords(pet.species, 1)
            petIcon:SetTexture(eTex, "CLAMP", "CLAMP", "NEAREST")
            petIcon:SetTexCoord(u1, u2, v1, v2)
        else
            local sp = (pet.species == "mystery") and "gryphon" or pet.species
            ---@cast sp AzerotchiSpeciesId
            local st = (pet.stage == "adult") and "adult" or "baby"
            local pTex, u1, u2, v1, v2 = ns.Assets.GetPetTexCoords(sp, st, "idle", 1, false)
            petIcon:SetTexture(pTex, "CLAMP", "CLAMP", "NEAREST")
            petIcon:SetTexCoord(u1, u2, v1, v2)
        end
        petIcon:Show()
    end

    if emptyLabel then
        if #entries == 0 then
            if activeFilter == "all" then
                emptyLabel:SetText("No journal entries yet. Go adventure with your companion!")
            else
                emptyLabel:SetText("No entries in this category yet.")
            end
            emptyLabel:Show()
        else
            emptyLabel:Hide()
        end
    end

    local now = ns.Store.Now()
    for i = 1, VISIBLE_ROWS do
        local row = entryRows[i]
        local entry = entries[scrollOffset + i]
        if entry then
            local col = KIND_COLORS[entry.kind] or KIND_COLORS.world
            row.accent:SetColorTexture(col[1], col[2], col[3], 1)
            row.textFS:SetText(entry.text)
            if entry.reason and entry.reason ~= "" then
                row.reasonFS:SetText("|cff9bb4d4" .. entry.reason .. "|r")
                row.reasonFS:Show()
            else
                row.reasonFS:SetText("")
                row.reasonFS:Hide()
            end
            row.timeFS:SetText("|cffb9a87a" .. JournalUI.FormatRelativeTime(entry.at, now) .. "|r")
            row.frame:Show()
        else
            row.frame:Hide()
        end
    end

    if clearBtn then
        if totalAll > 0 then
            clearBtn:Show()
        else
            clearBtn:Hide()
        end
    end

    if #entries > VISIBLE_ROWS then
        local firstIdx = scrollOffset + 1
        local lastIdx = math.min(#entries, scrollOffset + VISIBLE_ROWS)
        if scrollLabel then
            scrollLabel:SetText("|cff9bb4d4" .. tostring(firstIdx) .. "-" .. tostring(lastIdx) .. " of " .. tostring(#entries) .. "|r")
        end
        if newerBtn then
            if scrollOffset > 0 then newerBtn:Show() else newerBtn:Hide() end
        end
        if olderBtn then
            if scrollOffset < maxOffset then olderBtn:Show() else olderBtn:Hide() end
        end
    else
        if scrollLabel then
            scrollLabel:SetText("")
        end
        if newerBtn then newerBtn:Hide() end
        if olderBtn then olderBtn:Hide() end
    end
end

---@param petId? string
function JournalUI.Show(petId)
    if not frame then
        JournalUI.Init()
    end
    if petId then
        viewingPetId = petId
    else
        local active = ns.Store.GetActivePet()
        viewingPetId = active and active.id or nil
    end
    scrollOffset = 0
    JournalUI.Refresh()
    if frame then
        frame:Show()
        if frame.Raise then
            frame:Raise()
        end
    end
end

function JournalUI.Hide()
    if frame then
        frame:Hide()
    end
end

---@param petId? string
function JournalUI.Toggle(petId)
    if not frame then
        JournalUI.Init()
    end
    if frame and frame:IsShown() and (not petId or petId == viewingPetId) then
        JournalUI.Hide()
    else
        JournalUI.Show(petId)
    end
end

---@return boolean
function JournalUI.IsShown()
    return frame ~= nil and frame:IsShown() == true
end
