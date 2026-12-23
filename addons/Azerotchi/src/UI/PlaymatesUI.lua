---@type string, AzerotchiNS
local _, ns = ...

local C = ns.C
local EV = C.EVENT
local STAGE = C.STAGE
local Safe = POBCore.Safe

---@type AzerotchiPlaymatesUIModule
---@diagnostic disable-next-line: missing-fields
local PlaymatesUI = {}
ns.PlaymatesUI = PlaymatesUI

local VISIBLE_ROWS = 6
local ROW_W = 552
local ROW_H = 54
local ROW_GAP = 6
local LIST_TOP_Y = -42
local SCROLL_TRACK_H = (VISIBLE_ROWS * ROW_H) + ((VISIBLE_ROWS - 1) * ROW_GAP)

local frame = nil
local countFS = nil
local emptyFS = nil
local filterBtns = {}
local rows = {}
local updateScrollThumb = nil
local tooltipHooked = false
local eventsWired = false

---@type "all"|"group"|"guild"
local scopeFilter = "all"
local scrollOffset = 0
---@type AzerotchiPeerInfo[]
local filteredPeers = {}

---@param peer AzerotchiPeerInfo
---@return string stageText, string spLabel
local function describePeerCompanion(peer)
    local stageText = (peer.stage == STAGE.EGG and "Egg")
        or (peer.stage == STAGE.BABY and "Baby")
        or "Adult"
    local spLabel = "Mystery Companion"
    if not peer.unknownSpecies and peer.species ~= "mystery" and ns.Species and ns.Species.Get then
        local sp = ns.Species.Get(peer.species)
        if sp and sp.name then
            spLabel = sp.name
        end
    end
    return stageText, spLabel
end

---@param peer AzerotchiPeerInfo
---@return string
local function formatScopeLabel(peer)
    if peer.inGroup and peer.inGuild then
        return (peer.channel == "RAID") and "Raid & Guild" or "Party & Guild"
    elseif peer.inGroup then
        return (peer.channel == "RAID") and "Raid" or "Party"
    elseif peer.inGuild then
        return "Guild"
    end
    if peer.channel == "RAID" then
        return "Raid"
    elseif peer.channel == "PARTY" then
        return "Party"
    elseif peer.channel == "GUILD" then
        return "Guild"
    end
    return "Nearby"
end

---@param peer AzerotchiPeerInfo
---@return boolean
local function matchesScope(peer)
    if scopeFilter == "all" then
        return true
    elseif scopeFilter == "group" then
        return peer.inGroup == true
    elseif scopeFilter == "guild" then
        return peer.inGuild == true
    end
    return true
end

---@param entry table
local function applyPeerIcon(entry, peer)
    if not entry.icon or not ns.Assets then
        return
    end
    if peer.stage == STAGE.EGG or peer.unknownSpecies or peer.species == "mystery" then
        local sp = (peer.unknownSpecies and "mystery") or peer.species
        local tex, u1, u2, v1, v2, eFilter = ns.Assets.GetEggTexCoords(sp, 1)
        if tex then
            entry.icon:SetTexture(tex, "CLAMP", "CLAMP", eFilter or "NEAREST")
            entry.icon:SetTexCoord(u1, u2, v1, v2)
            entry.icon:Show()
        end
    else
        local st = (peer.stage == STAGE.ADULT) and "adult" or "baby"
        ---@type AzerotchiSpeciesId
        local spId = peer.species --[[@as AzerotchiSpeciesId]]
        local tex, u1, u2, v1, v2, pFilter = ns.Assets.GetPetTexCoords(spId, st, "idle", 1, false)
        if tex then
            entry.icon:SetTexture(tex, "CLAMP", "CLAMP", pFilter or "NEAREST")
            entry.icon:SetTexCoord(u1, u2, v1, v2)
            entry.icon:Show()
        end
    end
end

local function createRow(parent, slotIndex)
    local y = LIST_TOP_Y - ((slotIndex - 1) * (ROW_H + ROW_GAP))
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(ROW_W, ROW_H)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, y)

    local bg, border = ns.ThemeUI.ApplyCardChrome(row, false)

    local iconSocketBorder = row:CreateTexture(nil, "BORDER")
    iconSocketBorder:SetSize(40, 40)
    iconSocketBorder:SetPoint("LEFT", row, "LEFT", 7, 0)
    iconSocketBorder:SetColorTexture(0.45, 0.36, 0.22, 0.85)

    local iconSocket = row:CreateTexture(nil, "ARTWORK")
    iconSocket:SetSize(36, 36)
    iconSocket:SetPoint("CENTER", iconSocketBorder, "CENTER", 0, 0)
    iconSocket:SetColorTexture(0.06, 0.05, 0.04, 0.96)

    local icon = row:CreateTexture(nil, "OVERLAY")
    icon:SetSize(32, 32)
    icon:SetPoint("CENTER", iconSocket, "CENTER", 0, 0)

    local nameFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nameFS:SetPoint("TOPLEFT", iconSocketBorder, "TOPRIGHT", 10, -3)
    nameFS:SetPoint("RIGHT", row, "RIGHT", -232, 0)
    nameFS:SetJustifyH("LEFT")

    local subFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subFS:SetPoint("TOPLEFT", nameFS, "BOTTOMLEFT", 0, -4)
    subFS:SetPoint("RIGHT", row, "RIGHT", -232, 0)
    subFS:SetJustifyH("LEFT")

    local entry = {
        frame = row,
        bg = bg,
        border = border,
        iconSocketBorder = iconSocketBorder,
        icon = icon,
        nameFS = nameFS,
        subFS = subFS,
        ---@type AzerotchiPeerInfo?
        peer = nil,
    }

    local playdateBtn = ns.ThemeUI.CreateButton(row, 66, 22, "Playdate", "primary", function()
        ---@type AzerotchiPeerInfo?
        local peer = entry.peer
        if not peer or not ns.Playdate then return end
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        local sent = ns.Playdate.InvitePeer(peer.ownerKey)
        if sent and ns.Print then
            ns.Print("Invited " .. peer.ownerName .. "'s " .. peer.petName .. " to a playdate!")
        end
    end)
    playdateBtn:SetPoint("RIGHT", row, "RIGHT", -8, 0)

    local waveBtn = ns.ThemeUI.CreateButton(row, 48, 22, "Wave", "default", function()
        ---@type AzerotchiPeerInfo?
        local peer = entry.peer
        if not peer or not ns.Playdate then return end
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        ns.Playdate.WavePeer(peer.ownerKey)
    end)
    waveBtn:SetPoint("RIGHT", playdateBtn, "LEFT", -4, 0)

    local treatBtn = ns.ThemeUI.CreateButton(row, 48, 22, "Treat", "default", function()
        ---@type AzerotchiPeerInfo?
        local peer = entry.peer
        if not peer or not ns.Playdate then return end
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        local sent = ns.Playdate.TreatPeer(peer.ownerKey)
        if sent and ns.Print then
            ns.Print("Sent a treat to " .. peer.ownerName .. "'s " .. peer.petName .. "!")
        end
    end)
    treatBtn:SetPoint("RIGHT", waveBtn, "LEFT", -4, 0)

    local boopBtn = ns.ThemeUI.CreateButton(row, 46, 22, "Boop", "default", function()
        ---@type AzerotchiPeerInfo?
        local peer = entry.peer
        if not peer or not ns.Playdate then return end
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        local sent = ns.Playdate.BoopPeer(peer.ownerKey)
        if sent and ns.Print then
            ns.Print("Booped " .. peer.ownerName .. "'s " .. peer.petName .. "!")
        end
    end)
    boopBtn:SetPoint("RIGHT", treatBtn, "LEFT", -4, 0)

    entry.boopBtn = boopBtn
    entry.treatBtn = treatBtn
    entry.waveBtn = waveBtn
    entry.playdateBtn = playdateBtn
    row:Hide()
    return entry
end

local function buildFrame(parent)
    local host = parent or (ns.HubUI and ns.HubUI.GetContentHost and ns.HubUI.GetContentHost()) or UIParent
    local f = CreateFrame("Frame", "AzerotchiPlaymatesFrame", host)
    if host ~= UIParent then
        f:SetAllPoints(host)
    else
        f:SetSize(594, 410)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    f:EnableMouse(true)

    local filterDefs = {
        { id = "all", label = "All", w = 52 },
        { id = "group", label = "Party", w = 64 },
        { id = "guild", label = "Guild", w = 64 },
    }
    filterBtns = {}
    local curX = 14
    for i = 1, #filterDefs do
        local fd = filterDefs[i]
        local b = ns.ThemeUI.CreateButton(f, fd.w, 24, fd.label, "tab", function()
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            PlaymatesUI.SetScopeFilter(fd.id)
        end)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", curX, -10)
        curX = curX + fd.w + 6
        filterBtns[fd.id] = b
    end

    countFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countFS:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -15)
    countFS:SetJustifyH("RIGHT")
    countFS:SetText("0 Online")

    emptyFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyFS:SetPoint("CENTER", f, "CENTER", 0, -16)
    emptyFS:SetJustifyH("CENTER")
    emptyFS:SetText("|cff9d8c78No online playmates spotted yet.|r")
    emptyFS:Hide()

    rows = {}
    for i = 1, VISIBLE_ROWS do
        rows[i] = createRow(f, i)
    end

    local scrollBar
    scrollBar, _, updateScrollThumb = ns.ThemeUI.CreateScrollbar(f, {
        width = 12,
        height = SCROLL_TRACK_H,
        getMaxOffset = function() return math.max(0, #filteredPeers - VISIBLE_ROWS) end,
        getOffset = function() return scrollOffset end,
        setOffset = function(v) PlaymatesUI.SetScrollOffset(v) end,
    })
    scrollBar:SetPoint("TOPLEFT", f, "TOPLEFT", 14 + ROW_W + 6, LIST_TOP_Y)

    if f.EnableMouseWheel then
        f:EnableMouseWheel(true)
    end
    f:SetScript("OnMouseWheel", function(_, delta)
        if delta > 0 then
            PlaymatesUI.SetScrollOffset(scrollOffset - 1)
        elseif delta < 0 then
            PlaymatesUI.SetScrollOffset(scrollOffset + 1)
        end
    end)

    local pruneAccum = 0
    f:SetScript("OnUpdate", function(_, dt)
        pruneAccum = pruneAccum + (dt or 0)
        if pruneAccum >= 5.0 then
            pruneAccum = 0
            if ns.Comm and ns.Comm.PruneExpiredPeers then
                ns.Comm.PruneExpiredPeers()
            end
        end
    end)

    f._rows = rows
    f._filterBtns = filterBtns
    f._countFS = countFS
    f._emptyFS = emptyFS
    f:Hide()
    return f
end

---Appends a subtle companion discovery line to `GameTooltip` when hovering a known Azerotchi peer (#434).
---@param tooltip any
---@param _data? any
function PlaymatesUI.OnTooltipUnit(tooltip, _data)
    if not tooltip or type(tooltip.AddLine) ~= "function" then
        return
    end
    if type(InCombatLockdown) == "function" and InCombatLockdown() == true then
        return
    end
    if type(IsEncounterInProgress) == "function" and IsEncounterInProgress() == true then
        return
    end
    local settings = ns.Store and ns.Store.GetSettings and ns.Store.GetSettings() or nil
    if settings and settings.showPeerTooltip == false then
        return
    end
    if not (ns.Comm and ns.Comm.GetPeer and ns.Comm.GetSocialMode) then
        return
    end
    if ns.Comm.GetSocialMode() == "off" then
        return
    end

    local unit = nil
    if type(tooltip.GetUnit) == "function" then
        local ok, _, u = pcall(tooltip.GetUnit, tooltip)
        if ok and not Safe.IsSecret(u) and type(u) == "string" and u ~= "" then
            unit = u
        end
    end
    if not unit then
        return
    end
    if type(UnitIsPlayer) == "function" and UnitIsPlayer(unit) ~= true then
        return
    end
    if type(UnitIsUnit) == "function" and UnitIsUnit(unit, "player") == true then
        return
    end
    if type(UnitName) ~= "function" then
        return
    end
    local n, r = UnitName(unit)
    if Safe.IsSecret(n) or type(n) ~= "string" or n == "" then
        return
    end
    local realm = (not Safe.IsSecret(r) and type(r) == "string" and r ~= "") and r or nil
    local peer = nil
    if realm then
        peer = ns.Comm.GetPeer(n .. "-" .. realm)
    else
        peer = ns.Comm.GetPeer(n)
    end
    if not peer then
        return
    end

    local stageText, spLabel = describePeerCompanion(peer)
    tooltip:AddLine("Azerotchi: " .. peer.petName .. " (" .. stageText .. " " .. spLabel .. ")", 0.40, 0.85, 0.94, false)
end

function PlaymatesUI.InitTooltipHook()
    if tooltipHooked then
        return
    end
    tooltipHooked = true

    local processor = _G["TooltipDataProcessor"]
    local enum = _G.Enum
    local unitType = type(enum) == "table" and type(enum.TooltipDataType) == "table" and enum.TooltipDataType.Unit or nil
    if unitType ~= nil and Safe.TryCall(
        type(processor) == "table" and processor.AddTooltipPostCall or nil,
        unitType,
        function(tooltip, data)
            PlaymatesUI.OnTooltipUnit(tooltip, data)
        end
    ) then
        return
    end

    local gt = _G.GameTooltip
    if type(gt) == "table" and type(gt.HookScript) == "function" then
        if type(gt.HasScript) ~= "function" or gt:HasScript("OnTooltipSetUnit") then
            gt:HookScript("OnTooltipSetUnit", function(self)
                PlaymatesUI.OnTooltipUnit(self, nil)
            end)
        end
    end
end

---@param parent? any
function PlaymatesUI.Init(parent)
    PlaymatesUI.InitTooltipHook()
    if not eventsWired and ns.Events then
        eventsWired = true
        ns.Events.On(EV.ON_PEER_PRESENCE, function()
            if PlaymatesUI.IsShown() then
                PlaymatesUI.Refresh()
            end
            if ns.HubUI and ns.HubUI.IsShown and ns.HubUI.IsShown() then
                ns.HubUI.RefreshHeader()
            end
        end)
    end
    if frame then
        return
    end
    frame = buildFrame(parent)
end

---@param shown boolean
function PlaymatesUI.SetPanelVisible(shown)
    if not frame then
        return
    end
    if shown then
        frame:Show()
    else
        frame:Hide()
    end
end

---@param scope "all"|"group"|"guild"
function PlaymatesUI.SetScopeFilter(scope)
    if scope == "group" or scope == "guild" then
        scopeFilter = scope
    else
        scopeFilter = "all"
    end
    scrollOffset = 0
    PlaymatesUI.Refresh()
end

---@return "all"|"group"|"guild"
function PlaymatesUI.GetScopeFilter()
    return scopeFilter
end

---@param offset integer
function PlaymatesUI.SetScrollOffset(offset)
    local maxOffset = math.max(0, #filteredPeers - VISIBLE_ROWS)
    if offset < 0 then
        offset = 0
    elseif offset > maxOffset then
        offset = maxOffset
    end
    scrollOffset = offset
    PlaymatesUI.Refresh()
end

---@return integer
function PlaymatesUI.GetScrollOffset()
    return scrollOffset
end

function PlaymatesUI.Refresh()
    if not frame then
        return
    end
    for id, btn in pairs(filterBtns) do
        if btn and btn.SetTabActive then
            btn:SetTabActive(id == scopeFilter)
        end
    end

    local allPeers = (ns.Comm and ns.Comm.ListPeers and ns.Comm.ListPeers()) or {}
    filteredPeers = {}
    for i = 1, #allPeers do
        if matchesScope(allPeers[i]) then
            filteredPeers[#filteredPeers + 1] = allPeers[i]
        end
    end

    local total = #filteredPeers
    if countFS then
        countFS:SetText("|cffd6c8b0" .. tostring(total) .. " Online|r")
    end

    local maxOffset = math.max(0, total - VISIBLE_ROWS)
    if scrollOffset > maxOffset then
        scrollOffset = maxOffset
    elseif scrollOffset < 0 then
        scrollOffset = 0
    end

    if emptyFS then
        if total == 0 then
            local mode = ns.Comm and ns.Comm.GetSocialMode and ns.Comm.GetSocialMode() or "all"
            if mode == "off" then
                emptyFS:SetText("|cff9d8c78Social & Playdates is turned Off in Settings.|r")
            else
                emptyFS:SetText("|cff9d8c78No online playmates spotted yet.\nParty & guildmates running Azerotchi appear here automatically!|r")
            end
            emptyFS:Show()
        else
            emptyFS:Hide()
        end
    end

    for i = 1, VISIBLE_ROWS do
        local entry = rows[i]
        local peer = filteredPeers[scrollOffset + i]
        if peer then
            entry.peer = peer
            applyPeerIcon(entry, peer)
            local stageText, spLabel = describePeerCompanion(peer)
            local campBit = peer.atCampfire and "  |cffffa94d[Campfire]|r" or ""
            entry.nameFS:SetText("|cffffe270" .. peer.petName .. "|r |cff9d8c78—|r |cffe6dcc8" .. peer.ownerName .. "|r" .. campBit)
            local detailText = stageText .. " " .. spLabel .. " • " .. formatScopeLabel(peer)
            if peer.unknownSpecies then
                detailText = detailText .. " • Update Azerotchi to see species"
            end
            entry.subFS:SetText("|cffb8a484" .. detailText .. "|r")
            entry.frame:Show()
        else
            entry.peer = nil
            entry.frame:Hide()
        end
    end

    if updateScrollThumb then
        updateScrollThumb(total, VISIBLE_ROWS, scrollOffset)
    end
end

function PlaymatesUI.Show()
    if ns.HubUI then
        ns.HubUI.Show("playmates")
        return
    end
    PlaymatesUI.Init()
    PlaymatesUI.Refresh()
    if frame then
        frame:Show()
        if frame.Raise then frame:Raise() end
    end
end

function PlaymatesUI.Hide()
    if ns.HubUI then
        ns.HubUI.Hide()
        return
    end
    if frame then
        frame:Hide()
    end
end

---@return boolean
function PlaymatesUI.IsShown()
    if ns.HubUI then
        return ns.HubUI.IsShown() and ns.HubUI.GetActiveTab() == "playmates"
    end
    return (frame and frame.IsShown and frame:IsShown()) and true or false
end

function PlaymatesUI.ResetForTest()
    tooltipHooked = false
    scopeFilter = "all"
    scrollOffset = 0
    filteredPeers = {}
end
