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
local ROW_H = 52
local ROW_GAP = 5
local LIST_TOP_Y = -58
local SCROLL_TRACK_H = (VISIBLE_ROWS * ROW_H) + ((VISIBLE_ROWS - 1) * ROW_GAP)

local frame = nil
local countFS = nil
local statsFS = nil
local emptyFS = nil
local filterBtns = {}
local rows = {}
local updateScrollThumb = nil
local tooltipHooked = false
local eventsWired = false

---@type "all"|"friends"|"group"|"guild"|"guestbook"
local scopeFilter = "all"
local scrollOffset = 0
---@type { peer?: AzerotchiPeerInfo, gbEntry?: AzerotchiGuestbookEntry, isGuestbook: boolean }[]
local filteredItems = {}

---@param stage AzerotchiStage
---@param species AzerotchiEggChoice
---@param unknownSpecies? boolean
---@return string stageText, string spLabel
local function describeCompanion(stage, species, unknownSpecies)
    local stageText = (stage == STAGE.EGG and "Egg")
        or (stage == STAGE.BABY and "Baby")
        or "Adult"
    local spLabel = "Mystery Companion"
    if not unknownSpecies and species ~= "mystery" and ns.Species and ns.Species.Get then
        local sp = ns.Species.Get(species)
        if sp and sp.name then
            spLabel = sp.name
        end
    end
    return stageText, spLabel
end

---@param peer AzerotchiPeerInfo
---@return string stageText, string spLabel
local function describePeerCompanion(peer)
    return describeCompanion(peer.stage, peer.species, peer.unknownSpecies)
end

---@param peer AzerotchiPeerInfo
---@return string
local function formatScopeLabel(peer)
    local parts = {}
    if peer.inFriends then
        parts[#parts + 1] = "Friend"
    end
    if peer.inGroup then
        parts[#parts + 1] = (peer.channel == "RAID") and "Raid" or "Party"
    end
    if peer.inGuild then
        parts[#parts + 1] = "Guild"
    end
    if #parts > 0 then
        return table.concat(parts, " & ")
    end
    if peer.channel == "RAID" then
        return "Raid"
    elseif peer.channel == "PARTY" then
        return "Party"
    elseif peer.channel == "GUILD" then
        return "Guild"
    elseif peer.channel == "BNET" or peer.channel == "WHISPER" then
        return "Friend"
    end
    return "Nearby"
end

---@param scene? AzerotchiPlaydateScene
---@param outcome? AzerotchiRpsOutcome
---@param toyId? AzerotchiToyId
---@return string
local function formatLastScene(scene, outcome, toyId)
    if scene == "chat" then
        return "Icon Chat"
    elseif scene == "rps" then
        if outcome == "win" then
            return "RPS (Won!)"
        elseif outcome == "loss" then
            return "RPS (Lost)"
        elseif outcome == "tie" then
            return "RPS (Tie)"
        end
        return "RPS"
    elseif scene == "dance" then
        return "Disco Party"
    elseif scene == "snack" then
        return "Shared Snack"
    elseif scene == "campfire" then
        return "Campfire"
    elseif scene == "toy" then
        local tDef = toyId and ns.Assets and ns.Assets.GetToyDef and ns.Assets.GetToyDef(toyId) or nil
        return (tDef and tDef.name) or "Toy Play"
    end
    return "Visit"
end

---@param peer AzerotchiPeerInfo
---@return boolean
local function matchesScope(peer)
    if scopeFilter == "all" then
        return true
    elseif scopeFilter == "friends" then
        return peer.inFriends == true
    elseif scopeFilter == "group" then
        return peer.inGroup == true
    elseif scopeFilter == "guild" then
        return peer.inGuild == true
    end
    return true
end

---@param entry table
---@param stage AzerotchiStage
---@param species AzerotchiEggChoice
---@param unknownSpecies? boolean
local function applyCompanionIcon(entry, stage, species, unknownSpecies)
    if not entry.icon or not ns.Assets then
        return
    end
    if stage == STAGE.EGG or unknownSpecies or species == "mystery" then
        local sp = (unknownSpecies and "mystery") or species
        local tex, u1, u2, v1, v2, eFilter = ns.Assets.GetEggTexCoords(sp, 1)
        if tex then
            entry.icon:SetTexture(tex, "CLAMP", "CLAMP", eFilter or "NEAREST")
            entry.icon:SetTexCoord(u1, u2, v1, v2)
            entry.icon:Show()
        end
    else
        local st = (stage == STAGE.ADULT) and "adult" or "baby"
        ---@type AzerotchiSpeciesId
        local spId = species --[[@as AzerotchiSpeciesId]]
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
    iconSocketBorder:SetSize(38, 38)
    iconSocketBorder:SetPoint("LEFT", row, "LEFT", 7, 0)
    iconSocketBorder:SetColorTexture(0.45, 0.36, 0.22, 0.85)

    local iconSocket = row:CreateTexture(nil, "ARTWORK")
    iconSocket:SetSize(34, 34)
    iconSocket:SetPoint("CENTER", iconSocketBorder, "CENTER", 0, 0)
    iconSocket:SetColorTexture(0.06, 0.05, 0.04, 0.96)

    local icon = row:CreateTexture(nil, "OVERLAY")
    icon:SetSize(30, 30)
    icon:SetPoint("CENTER", iconSocket, "CENTER", 0, 0)

    local nameFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nameFS:SetPoint("TOPLEFT", iconSocketBorder, "TOPRIGHT", 10, -2)
    nameFS:SetPoint("RIGHT", row, "RIGHT", -186, 0)
    nameFS:SetJustifyH("LEFT")

    local subFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subFS:SetPoint("TOPLEFT", nameFS, "BOTTOMLEFT", 0, -4)
    subFS:SetPoint("RIGHT", row, "RIGHT", -186, 0)
    subFS:SetJustifyH("LEFT")

    local rightTopFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rightTopFS:SetPoint("TOPLEFT", row, "TOPRIGHT", -182, -10)
    rightTopFS:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, -10)
    rightTopFS:SetJustifyH("RIGHT")

    local rightSubFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rightSubFS:SetPoint("TOPLEFT", rightTopFS, "BOTTOMLEFT", 0, -4)
    rightSubFS:SetPoint("TOPRIGHT", rightTopFS, "BOTTOMRIGHT", 0, -4)
    rightSubFS:SetJustifyH("RIGHT")

    local entry = {
        frame = row,
        bg = bg,
        border = border,
        iconSocketBorder = iconSocketBorder,
        icon = icon,
        nameFS = nameFS,
        subFS = subFS,
        rightTopFS = rightTopFS,
        rightSubFS = rightSubFS,
        ---@type AzerotchiPeerInfo?
        peer = nil,
    }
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
        { id = "all", label = "Nearby", w = 62 },
        { id = "friends", label = "Friends", w = 64 },
        { id = "group", label = "Party", w = 54 },
        { id = "guild", label = "Guild", w = 54 },
        { id = "guestbook", label = "Guestbook", w = 82 },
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
        curX = curX + fd.w + 5
        filterBtns[fd.id] = b
    end

    countFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countFS:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -15)
    countFS:SetJustifyH("RIGHT")
    countFS:SetText("0 Online")

    statsFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statsFS:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -39)
    statsFS:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -39)
    statsFS:SetJustifyH("LEFT")
    statsFS:SetText("Visits: 0  •  Playmates: 0  •  RPS Wins: 0  •  Disco: 0  •  Chats: 0")

    emptyFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyFS:SetPoint("CENTER", f, "CENTER", 0, -24)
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
        getMaxOffset = function() return math.max(0, #filteredItems - VISIBLE_ROWS) end,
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
    f._statsFS = statsFS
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
        ns.Events.On(EV.ON_PLAYDATE_COMPLETE, function()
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

---@param scope "all"|"friends"|"group"|"guild"|"guestbook"
function PlaymatesUI.SetScopeFilter(scope)
    if scope == "friends" or scope == "group" or scope == "guild" or scope == "guestbook" then
        scopeFilter = scope
    else
        scopeFilter = "all"
    end
    scrollOffset = 0
    PlaymatesUI.Refresh()
    if ns.HubUI and ns.HubUI.IsShown and ns.HubUI.IsShown() then
        ns.HubUI.RefreshHeader()
    end
end

---@return "all"|"friends"|"group"|"guild"|"guestbook"
function PlaymatesUI.GetScopeFilter()
    return scopeFilter
end

---@param offset integer
function PlaymatesUI.SetScrollOffset(offset)
    local maxOffset = math.max(0, #filteredItems - VISIBLE_ROWS)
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

    if statsFS then
        local activePet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
        local s = (activePet and activePet.stats) or nil
        local playdates = (s and s.playdates) or 0
        local unique = (ns.Store and ns.Store.GetUniquePlaymateCount and ns.Store.GetUniquePlaymateCount()) or 0
        local rpsWins = (s and s.socialRpsWins) or 0
        local dances = (s and s.socialDances) or 0
        local chats = (s and s.socialChats) or 0
        local toys = (s and s.socialToys) or 0
        statsFS:SetText(
            "|cffd6c8b0Visits:|r |cffffe270" .. tostring(playdates) .. "|r"
            .. "  |cff7f6e58•|r  |cffd6c8b0Playmates:|r |cffffe270" .. tostring(unique) .. "|r"
            .. "  |cff7f6e58•|r  |cffd6c8b0Toys:|r |cffffe270" .. tostring(toys) .. "|r"
            .. "  |cff7f6e58•|r  |cffd6c8b0RPS Wins:|r |cffffe270" .. tostring(rpsWins) .. "|r"
            .. "  |cff7f6e58•|r  |cffd6c8b0Disco:|r |cffffe270" .. tostring(dances) .. "|r"
            .. "  |cff7f6e58•|r  |cffd6c8b0Chats:|r |cffffe270" .. tostring(chats) .. "|r"
        )
    end

    filteredItems = {}
    if scopeFilter == "guestbook" then
        local gbEntries = (ns.Store and ns.Store.GetGuestbookEntries and ns.Store.GetGuestbookEntries()) or {}
        for i = 1, #gbEntries do
            local gb = gbEntries[i]
            local livePeer = (ns.Comm and ns.Comm.GetPeer and ns.Comm.GetPeer(gb.ownerKey)) or nil
            filteredItems[#filteredItems + 1] = {
                peer = livePeer,
                gbEntry = gb,
                isGuestbook = true,
            }
        end
    else
        local allPeers = (ns.Comm and ns.Comm.ListPeers and ns.Comm.ListPeers()) or {}
        for i = 1, #allPeers do
            local p = allPeers[i]
            if matchesScope(p) then
                local gb = (ns.Store and ns.Store.GetGuestbookEntry and ns.Store.GetGuestbookEntry(p.ownerKey)) or nil
                filteredItems[#filteredItems + 1] = {
                    peer = p,
                    gbEntry = gb,
                    isGuestbook = false,
                }
            end
        end
    end

    local total = #filteredItems
    if countFS then
        if scopeFilter == "guestbook" then
            countFS:SetText("|cffd6c8b0" .. tostring(total) .. (total == 1 and " Visitor|r" or " Visitors|r"))
        else
            countFS:SetText("|cffd6c8b0" .. tostring(total) .. " Online|r")
        end
    end

    local maxOffset = math.max(0, total - VISIBLE_ROWS)
    if scrollOffset > maxOffset then
        scrollOffset = maxOffset
    elseif scrollOffset < 0 then
        scrollOffset = 0
    end

    if emptyFS then
        if total == 0 then
            if scopeFilter == "guestbook" then
                emptyFS:SetText("|cff9d8c78Your guestbook is empty.\nCompanions who visit your shell will sign in here!|r")
            else
                local mode = ns.Comm and ns.Comm.GetSocialMode and ns.Comm.GetSocialMode() or "all"
                if mode == "off" then
                    emptyFS:SetText("|cff9d8c78Social & Playdates is turned Off in Settings.|r")
                else
                    emptyFS:SetText("|cff9d8c78No online playmates spotted yet.\nFriends, party & guildmates running Azerotchi appear here automatically!|r")
                end
            end
            emptyFS:Show()
        else
            emptyFS:Hide()
        end
    end

    for i = 1, VISIBLE_ROWS do
        local entry = rows[i]
        local item = filteredItems[scrollOffset + i]
        if item then
            local peer = item.peer
            local gb = item.gbEntry
            entry.peer = peer

            local petName = (peer and peer.petName) or (gb and gb.petName) or "Companion"
            local ownerName = (peer and peer.ownerName) or (gb and gb.ownerName) or ""
            local stage = (peer and peer.stage) or (gb and gb.stage) or STAGE.ADULT
            local species = (peer and peer.species) or (gb and gb.species) or "mystery"
            local unknownSpecies = (peer and peer.unknownSpecies) or (gb and gb.unknownSpecies) or false

            applyCompanionIcon(entry, stage, species, unknownSpecies)
            local stageText, spLabel = describeCompanion(stage, species, unknownSpecies)
            local tags = ""
            if item.isGuestbook and peer then
                tags = tags .. "  |cff6be088[Online]|r"
            end
            if peer and peer.atCampfire then
                tags = tags .. "  |cffffa94d[Campfire]|r"
            end
            entry.nameFS:SetText("|cffffe270" .. petName .. "|r |cff9d8c78—|r |cffe6dcc8" .. ownerName .. "|r" .. tags)

            local scopeText = peer and formatScopeLabel(peer) or "Offline"
            local detailText = stageText .. " " .. spLabel .. " • " .. scopeText
            if unknownSpecies then
                detailText = detailText .. " • Update Azerotchi to see species"
            end
            entry.subFS:SetText("|cffb8a484" .. detailText .. "|r")

            if gb then
                local vc = gb.visitCount or 1
                entry.rightTopFS:SetText("|cffffd166Visited " .. tostring(vc) .. "x|r")
                entry.rightSubFS:SetText("|cffb8a484Last: " .. formatLastScene(gb.lastScene, gb.lastOutcome, gb.lastToyId) .. "|r")
            elseif stage == STAGE.EGG then
                entry.rightTopFS:SetText("|cff8ab8e6Incubating Egg|r")
                entry.rightSubFS:SetText("|cff9d8c78Will visit when hatched|r")
            else
                entry.rightTopFS:SetText("|cffd6c8b0Nearby Companion|r")
                entry.rightSubFS:SetText("|cff9d8c78Hatched visits happen passively|r")
            end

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
    filteredItems = {}
end
