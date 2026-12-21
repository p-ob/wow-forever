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
    milestone = { 0.96, 0.78, 0.28 },
    mood = { 0.90, 0.42, 0.48 },
    care = { 0.36, 0.80, 0.46 },
    world = { 0.48, 0.76, 0.92 },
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
    local y = -74 - ((index - 1) * (ROW_HEIGHT + ROW_GAP))
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(566, ROW_HEIGHT)
    row:SetPoint("TOP", parent, "TOP", 0, y)

    local bg = ns.ThemeUI.ApplyCardChrome(row, false)

    local accent = row:CreateTexture(nil, "ARTWORK")
    accent:SetSize(3, ROW_HEIGHT - 6)
    accent:SetPoint("LEFT", row, "LEFT", 3, 0)
    accent:SetColorTexture(0.96, 0.78, 0.28, 1)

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

---@param parent? any
function JournalUI.Init(parent)
    if frame then
        return
    end
    local host = parent or (ns.HubUI and ns.HubUI.GetContentHost and ns.HubUI.GetContentHost()) or UIParent
    frame = CreateFrame("Frame", "AzerotchiJournalFrame", host)
    if host ~= UIParent then
        frame:SetAllPoints(host)
    else
        frame:SetSize(594, 410)
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    frame:EnableMouse(true)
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

    petIcon = frame:CreateTexture(nil, "OVERLAY")
    petIcon:SetSize(28, 28)
    petIcon:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -6)

    titleFS = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleFS:SetPoint("TOPLEFT", petIcon, "TOPRIGHT", 8, -1)
    titleFS:SetJustifyH("LEFT")
    titleFS:SetText("Pet Journal")

    subFS = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subFS:SetPoint("BOTTOMLEFT", petIcon, "BOTTOMRIGHT", 8, 0)
    subFS:SetJustifyH("LEFT")
    frame._subFS = subFS

    -- Filter tabs row
    filterButtons = {}
    local curX = 14
    for i = 1, #FILTER_DEFS do
        local def = FILTER_DEFS[i]
        local btn = ns.ThemeUI.CreateButton(frame, def.width, 22, def.label, "tab", function()
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            JournalUI.SetFilter(def.id)
        end)
        btn:SetPoint("TOPLEFT", frame, "TOPLEFT", curX, -42)
        curX = curX + def.width + 6
        filterButtons[def.id] = { btn = btn }
    end

    emptyLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyLabel:SetPoint("TOP", frame, "TOP", 0, -148)
    emptyLabel:SetText("No journal entries yet. Go adventure with your companion!")

    entryRows = {}
    for i = 1, VISIBLE_ROWS do
        entryRows[i] = createEntryRow(frame, i)
    end

    -- Footer controls: Clear Log + scroll indicator + Newer/Older buttons
    clearBtn = ns.ThemeUI.CreateButton(frame, 80, 22, "Clear Log", "danger", function()
        local pet = resolvePet()
        if pet then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            ns.Store.ClearLog(pet)
            scrollOffset = 0
            JournalUI.Refresh()
        end
    end)
    clearBtn:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 10)

    scrollLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    scrollLabel:SetPoint("BOTTOM", frame, "BOTTOM", -10, 15)

    olderBtn = ns.ThemeUI.CreateButton(frame, 66, 22, "Older >", "default", function()
        JournalUI.SetScrollOffset(scrollOffset + VISIBLE_ROWS)
    end)
    olderBtn:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 10)

    newerBtn = ns.ThemeUI.CreateButton(frame, 70, 22, "< Newer", "default", function()
        JournalUI.SetScrollOffset(scrollOffset - VISIBLE_ROWS)
    end)
    newerBtn:SetPoint("RIGHT", olderBtn, "LEFT", -6, 0)

    frame:Hide()
end

---@param shown boolean
function JournalUI.SetPanelVisible(shown)
    if not frame then
        return
    end
    if shown then
        frame:Show()
    else
        frame:Hide()
    end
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
        fb.btn:SetTabActive(id == activeFilter)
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
        if pet.stage == "adult" and (pet.growthXP or 0) > ns.Sim.STAGE_ADULT_XP then
            local xpStr = (ns.Milestones and ns.Milestones.FormatNumber)
                and ns.Milestones.FormatNumber(pet.growthXP)
                or tostring(math.floor(pet.growthXP or 0))
            stageLabel = "Adult (" .. xpStr .. " XP)"
        end
        subFS:SetText("|cffd2bfa0" .. spName .. " • " .. stageLabel .. " • " .. countLabel .. "|r")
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
                row.reasonFS:SetText("|cffcbb89d" .. entry.reason .. "|r")
                row.reasonFS:Show()
            else
                row.reasonFS:SetText("")
                row.reasonFS:Hide()
            end
            row.timeFS:SetText("|cffd9b56c" .. JournalUI.FormatRelativeTime(entry.at, now) .. "|r")
            row.frame:Show()
        else
            row.frame:Hide()
        end
    end

    if clearBtn then
        if totalAll > 0 and ns.Store.IsOwnedBy(pet) then
            clearBtn:Show()
        else
            clearBtn:Hide()
        end
    end

    if #entries > VISIBLE_ROWS then
        local firstIdx = scrollOffset + 1
        local lastIdx = math.min(#entries, scrollOffset + VISIBLE_ROWS)
        if scrollLabel then
            scrollLabel:SetText("|cffcbb89d" .. tostring(firstIdx) .. "-" .. tostring(lastIdx) .. " of " .. tostring(#entries) .. "|r")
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
    if ns.HubUI and ns.HubUI.RefreshHeader then
        ns.HubUI.RefreshHeader()
    end
end

---@param petId? string
function JournalUI.Show(petId)
    if petId then
        viewingPetId = petId
    else
        local active = ns.Store.GetActivePet()
        viewingPetId = active and active.id or nil
    end
    scrollOffset = 0
    if ns.HubUI then
        ns.HubUI.Show("journal")
        return
    end
    if not frame then
        JournalUI.Init()
    end
    JournalUI.Refresh()
    if frame then
        frame:Show()
        if frame.Raise then
            frame:Raise()
        end
    end
end

function JournalUI.Hide()
    if ns.HubUI then
        ns.HubUI.Hide()
        return
    end
    if frame then
        frame:Hide()
    end
end

---@param petId? string
function JournalUI.Toggle(petId)
    if ns.HubUI then
        if JournalUI.IsShown() and (not petId or petId == viewingPetId) then
            ns.HubUI.Hide()
        else
            JournalUI.Show(petId)
        end
        return
    end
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
    if ns.HubUI then
        return ns.HubUI.IsShown() and ns.HubUI.GetActiveTab() == "journal"
    end
    return frame ~= nil and frame:IsShown() == true
end
