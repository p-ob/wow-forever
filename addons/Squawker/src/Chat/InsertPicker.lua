---@type string, SquawkerNS
local _, ns = ...

local Theme = ns.Theme
local Util = ns.Util
local Safe = POBCore.Safe
local Widgets = ns.Widgets
local ChatUI = ns._ChatUI
local ui = ChatUI.ui

local PICKER_WIDTH = 368
local PICKER_HEIGHT = 324
local ROW_HEIGHT = 24
local ROW_STEP = 25
local ROW_IDLE_BG = { 0, 0, 0, 0 }
local DEFAULT_HINT_TEXT = "Shift-click: multi"

local TAB_ORDER = { "quests", "bags", "equipped", "abilities" }
local TAB_LABELS = {
    quests = "Quests",
    bags = "Bags",
    equipped = "Equipped",
    abilities = "Abilities",
}

local QUALITY_HEX = {
    [0] = "9d9d9d",
    [1] = "ffffff",
    [2] = "1eff00",
    [3] = "0070dd",
    [4] = "a335ee",
    [5] = "ff8000",
    [6] = "e6cc80",
    [7] = "00ccff",
}

local EQUIP_SLOT_NAMES = {
    [1] = "Head",
    [2] = "Neck",
    [3] = "Shoulder",
    [4] = "Shirt",
    [5] = "Chest",
    [6] = "Waist",
    [7] = "Legs",
    [8] = "Feet",
    [9] = "Wrist",
    [10] = "Hands",
    [11] = "Finger 1",
    [12] = "Finger 2",
    [13] = "Trinket 1",
    [14] = "Trinket 2",
    [15] = "Back",
    [16] = "Main Hand",
    [17] = "Off Hand",
    [18] = "Ranged",
    [19] = "Tabard",
}

local picker = {
    catcher = nil,
    frame = nil,
    searchBox = nil,
    closeBtn = nil,
    tabs = {},
    scroll = nil,
    scrollChild = nil,
    scrollTrack = nil,
    updateScroll = nil,
    emptyText = nil,
    footer = nil,
    locationBtn = nil,
    waypointBtn = nil,
    hintFS = nil,
    hintToken = 0,
    rowPool = {},
    activeTab = "quests",
    query = "",
    filtered = {},
    selectedIndex = 1,
    tabCounts = { quests = 0, bags = 0, equipped = 0, abilities = 0 },
}

---@param link string
---@return string?
local function extractLinkName(link)
    if type(link) ~= "string" then
        return nil
    end
    local bracketed = link:match("|h%[(.-)%]|h")
    if bracketed and bracketed ~= "" then
        return bracketed
    end
    local plain = link:match("|h(.-)|h")
    if plain and plain ~= "" then
        return plain
    end
    return nil
end

---@param link? string
---@param quality? integer
---@return string
local function resolveItemHex(link, quality)
    if type(link) == "string" then
        local hex = link:match("|cff([%da-fA-F][%da-fA-F][%da-fA-F][%da-fA-F][%da-fA-F][%da-fA-F])")
        if hex then
            return hex:lower()
        end
    end
    if type(quality) == "number" and QUALITY_HEX[quality] then
        return QUALITY_HEX[quality]
    end
    return "ffffff"
end

---@param a SquawkerInsertPickerEntry
---@param b SquawkerInsertPickerEntry
---@return boolean
local function compareBagEntries(a, b)
    local qa = a.quality or -1
    local qb = b.quality or -1
    if qa ~= qb then
        return qa > qb
    end
    return a.nameLower < b.nameLower
end

---Resolves whatever is currently held on the WoW cursor into a chat-insertable hyperlink, if supported.
---@return string? link
function ChatUI.ResolveCursorLink()
    local ok, infoType, arg1, arg2, arg3 = Safe.TryCall(GetCursorInfo)
    if not ok or type(infoType) ~= "string" then
        return nil
    end

    if infoType == "item" then
        if type(arg2) == "string" and arg2 ~= "" then
            return arg2
        end
        if type(arg1) == "number" and C_Item then
            local okInfo, _, link = Safe.TryCall(C_Item.GetItemInfo, arg1)
            if okInfo and type(link) == "string" and link ~= "" then
                return link
            end
        end
        return nil
    elseif infoType == "spell" then
        local spellID = (type(arg3) == "number" and arg3 > 0) and arg3 or nil
        if spellID and C_Spell then
            local link = Safe.TryString(C_Spell.GetSpellLink, spellID)
            if link then
                return link
            end
        end
        if type(arg1) == "number" and arg1 > 0 and C_SpellBook then
            local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
            local link = Safe.TryString(C_SpellBook.GetSpellBookItemLink, arg1, bank)
            if link then
                return link
            end
        end
        return nil
    elseif infoType == "merchant" then
        if type(arg1) == "number" then
            return Safe.TryString(GetMerchantItemLink, arg1)
        end
        return nil
    elseif infoType == "mount" then
        if type(arg1) == "number" and C_MountJournal and C_Spell then
            local okM, _, spellID = Safe.TryCall(C_MountJournal.GetMountInfoByID, arg1)
            if okM and type(spellID) == "number" and spellID > 0 then
                return Safe.TryString(C_Spell.GetSpellLink, spellID)
            end
        end
        return nil
    end

    return nil
end

---@return boolean
function ChatUI.HasInsertableCursor()
    return ChatUI.ResolveCursorLink() ~= nil
end

---Formats the player's current zone and map coordinates for sharing in chat.
---@return string? locationText
function ChatUI.BuildLocationLinkText()
    local zone = Safe.TryString(GetRealZoneText) or Safe.TryString(GetZoneText)
    local subZone = Safe.TryString(GetSubZoneText)

    local coordsText = nil
    if C_Map then
        local mapID = Safe.TryNumber(C_Map.GetBestMapForUnit, "player")
        if mapID and mapID > 0 then
            if not zone then
                local okInfo, mapInfo = Safe.TryCall(C_Map.GetMapInfo, mapID)
                if okInfo and type(mapInfo) == "table" and not Safe.IsSecret(mapInfo.name) and type(mapInfo.name) == "string" and mapInfo.name ~= "" then
                    zone = mapInfo.name
                end
            end
            local okPos, pos = Safe.TryCall(C_Map.GetPlayerMapPosition, mapID, "player")
            if okPos and type(pos) == "table" then
                local okXY, x, y = Safe.TryCall(pos.GetXY, pos)
                if okXY and type(x) == "number" and type(y) == "number" and (x > 0 or y > 0) then
                    coordsText = string.format("(%.1f, %.1f)", x * 100, y * 100)
                end
            end
        end
    end

    local place = nil
    if subZone and zone and subZone ~= zone then
        place = subZone .. ", " .. zone
    else
        place = zone or subZone
    end

    if place and coordsText then
        return place .. " " .. coordsText
    elseif place then
        return place
    elseif coordsText then
        return coordsText
    end
    return nil
end

---Returns the player's active map pin hyperlink, if one is currently set.
---@return string? waypointLink
function ChatUI.GetUserWaypointLinkText()
    if not (C_Map and C_Map.HasUserWaypoint and C_Map.GetUserWaypointHyperlink) then
        return nil
    end
    local okHas, hasPin = pcall(C_Map.HasUserWaypoint)
    if not okHas or Util.HasSecret(hasPin) or not hasPin then
        return nil
    end
    local okLink, link = pcall(C_Map.GetUserWaypointHyperlink)
    if okLink and not Util.HasSecret(link) and type(link) == "string" and link ~= "" then
        return link
    end
    return nil
end

---@return SquawkerInsertPickerEntry[]
local function collectQuestEntries()
    ---@type SquawkerInsertPickerEntry[]
    local entries = {}
    if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo) then
        return entries
    end
    local getQuestLink = _G["GetQuestLink"]
    if type(getQuestLink) ~= "function" then
        return entries
    end

    local okNum, numEntries = pcall(C_QuestLog.GetNumQuestLogEntries)
    if not okNum or Util.HasSecret(numEntries) or type(numEntries) ~= "number" or numEntries <= 0 then
        return entries
    end

    local currentHeader = ""
    for i = 1, numEntries do
        local okInfo, info = pcall(C_QuestLog.GetInfo, i)
        if okInfo and type(info) == "table" then
            if info.isHeader then
                if not Util.HasSecret(info.title) and type(info.title) == "string" then
                    currentHeader = info.title
                end
            elseif not info.isHidden and not Util.HasSecret(info.questID) and type(info.questID) == "number" and info.questID > 0 then
                local okLink, qLink = pcall(getQuestLink, info.questID)
                if okLink and not Util.HasSecret(qLink) and type(qLink) == "string" and qLink ~= "" then
                    local title = (not Util.HasSecret(info.title) and type(info.title) == "string" and info.title ~= "")
                        and info.title
                        or extractLinkName(qLink)
                        or ("Quest #" .. info.questID)
                    local level = (not Util.HasSecret(info.level) and type(info.level) == "number" and info.level > 0) and info.level or nil
                    local isComplete = false
                    if C_QuestLog.IsComplete then
                        local okComp, comp = pcall(C_QuestLog.IsComplete, info.questID)
                        if okComp and not Util.HasSecret(comp) and comp then
                            isComplete = true
                        end
                    end
                    local parts = {}
                    if level then
                        table.insert(parts, "[" .. level .. "]")
                    end
                    if currentHeader ~= "" then
                        table.insert(parts, currentHeader)
                    end
                    if isComplete then
                        table.insert(parts, "Ready")
                    end
                    local subtext = table.concat(parts, " ")
                    table.insert(entries, {
                        id = "quest:" .. info.questID,
                        name = title,
                        nameLower = title:lower(),
                        subtext = subtext,
                        subtextLower = subtext:lower(),
                        link = qLink,
                        icon = isComplete and "Interface\\GossipFrame\\ActiveQuestIcon" or "Interface\\GossipFrame\\AvailableQuestIcon",
                        isQuestIcon = true,
                        category = "quests",
                        colorHex = isComplete and "66dd88" or "ffd200",
                    })
                end
            end
        end
    end

    return entries
end

---@return SquawkerInsertPickerEntry[]
local function collectBagEntries()
    ---@type SquawkerInsertPickerEntry[]
    local entries = {}
    if not (C_Container and C_Container.GetContainerNumSlots) then
        return entries
    end

    local firstBag = tonumber(_G["BACKPACK_CONTAINER"]) or 0
    local lastBag = tonumber(_G["NUM_BAG_SLOTS"]) or 4
    ---@type table<string, SquawkerInsertPickerEntry>
    local byLink = {}

    for bag = firstBag, lastBag do
        local okSlots, numSlots = pcall(C_Container.GetContainerNumSlots, bag)
        if okSlots and not Util.HasSecret(numSlots) and type(numSlots) == "number" and numSlots > 0 then
            for slot = 1, numSlots do
                local info = nil
                if C_Container.GetContainerItemInfo then
                    local okInfo, itemInfo = pcall(C_Container.GetContainerItemInfo, bag, slot)
                    if okInfo and type(itemInfo) == "table" then
                        info = itemInfo
                    end
                end
                local link = info and info.hyperlink or nil
                if (Util.HasSecret(link) or type(link) ~= "string" or link == "") and C_Container.GetContainerItemLink then
                    local okL, rawLink = pcall(C_Container.GetContainerItemLink, bag, slot)
                    if okL and not Util.HasSecret(rawLink) and type(rawLink) == "string" and rawLink ~= "" then
                        link = rawLink
                    else
                        link = nil
                    end
                end
                if type(link) == "string" and link ~= "" and not Util.HasSecret(link) then
                    local stackCount = (info and not Util.HasSecret(info.stackCount) and type(info.stackCount) == "number" and info.stackCount > 0)
                        and info.stackCount or 1
                    local existing = byLink[link]
                    if existing then
                        existing.count = (existing.count or 1) + stackCount
                        existing.subtext = "x" .. existing.count
                        existing.subtextLower = existing.subtext:lower()
                    else
                        local itemName = (info and not Util.HasSecret(info.itemName) and type(info.itemName) == "string" and info.itemName ~= "")
                            and info.itemName
                            or extractLinkName(link)
                            or "Item"
                        local quality = (info and not Util.HasSecret(info.quality) and type(info.quality) == "number") and info.quality or nil
                        local icon = (info and not Util.HasSecret(info.iconFileID)) and info.iconFileID or nil
                        local sub = (stackCount > 1) and ("x" .. stackCount) or ""
                        ---@type SquawkerInsertPickerEntry
                        local entry = {
                            id = "bag:" .. bag .. ":" .. slot,
                            name = itemName,
                            nameLower = itemName:lower(),
                            subtext = sub,
                            subtextLower = sub:lower(),
                            link = link,
                            icon = icon,
                            category = "bags",
                            quality = quality,
                            count = stackCount,
                            colorHex = resolveItemHex(link, quality),
                        }
                        byLink[link] = entry
                        table.insert(entries, entry)
                    end
                end
            end
        end
    end

    table.sort(entries, compareBagEntries)
    return entries
end

---@return SquawkerInsertPickerEntry[]
local function collectEquippedEntries()
    ---@type SquawkerInsertPickerEntry[]
    local entries = {}
    if type(GetInventoryItemLink) ~= "function" then
        return entries
    end

    local firstSlot = tonumber(_G["INVSLOT_FIRST_EQUIPPED"]) or 1
    local lastSlot = tonumber(_G["INVSLOT_LAST_EQUIPPED"]) or 19
    for slot = firstSlot, lastSlot do
        local okLink, link = pcall(GetInventoryItemLink, "player", slot)
        if okLink and not Util.HasSecret(link) and type(link) == "string" and link ~= "" then
            local name = extractLinkName(link) or ("Slot " .. slot)
            local icon = nil
            if type(GetInventoryItemTexture) == "function" then
                local okTex, tex = pcall(GetInventoryItemTexture, "player", slot)
                if okTex and not Util.HasSecret(tex) then
                    icon = tex
                end
            end
            local slotLabel = EQUIP_SLOT_NAMES[slot] or ("Slot " .. slot)
            table.insert(entries, {
                id = "equip:" .. slot,
                name = name,
                nameLower = name:lower(),
                subtext = slotLabel,
                subtextLower = slotLabel:lower(),
                link = link,
                icon = icon,
                category = "equipped",
                colorHex = resolveItemHex(link, nil),
            })
        end
    end

    return entries
end

---@param a SquawkerInsertPickerEntry
---@param b SquawkerInsertPickerEntry
---@return boolean
local function compareAbilityEntries(a, b)
    if a.nameLower ~= b.nameLower then
        return a.nameLower < b.nameLower
    end
    return (a.subtextLower or "") < (b.subtextLower or "")
end

---@return SquawkerInsertPickerEntry[]
local function collectAbilityEntries()
    ---@type SquawkerInsertPickerEntry[]
    local entries = {}
    if not C_SpellBook then
        return entries
    end

    local playerBank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
    local petBank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet) or 1
    local spellType = (Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell) or 1
    local petActionType = (Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.PetAction) or 4
    ---@type table<string, boolean>
    local seenLinks = {}

    ---@param slot integer
    ---@param bank integer
    ---@param groupLabel? string
    local function addSpellSlot(slot, bank, groupLabel)
        if not C_SpellBook.GetSpellBookItemInfo then
            return
        end
        local okInfo, info = pcall(C_SpellBook.GetSpellBookItemInfo, slot, bank)
        if not okInfo or type(info) ~= "table" then
            return
        end
        local itemType = Util.SafeNumber(info.itemType)
        if itemType ~= nil and itemType ~= spellType and itemType ~= petActionType then
            return
        end
        if not Util.HasSecret(info.isOffSpec) and info.isOffSpec then
            return
        end

        local spellID = Util.SafeNumber(info.spellID) or Util.SafeNumber(info.actionID)
        local link = nil
        if C_SpellBook.GetSpellBookItemLink then
            link = Safe.TryString(C_SpellBook.GetSpellBookItemLink, slot, bank)
        end
        if (not link or link == "") and spellID and spellID > 0 and C_Spell and C_Spell.GetSpellLink then
            link = Safe.TryString(C_Spell.GetSpellLink, spellID)
        end
        if type(link) ~= "string" or link == "" or seenLinks[link] then
            return
        end
        seenLinks[link] = true

        local spellName = Util.SafeString(info.name) or extractLinkName(link) or (spellID and ("Spell #" .. spellID)) or "Ability"
        local subName = Util.SafeString(info.subName)
        local icon = (not Util.HasSecret(info.iconID)) and info.iconID or nil
        if not icon and C_SpellBook.GetSpellBookItemTexture then
            local okTex, tex = pcall(C_SpellBook.GetSpellBookItemTexture, slot, bank)
            if okTex and not Util.HasSecret(tex) then
                icon = tex
            end
        end

        local subParts = {}
        if subName and subName ~= "" then
            table.insert(subParts, subName)
        end
        if type(groupLabel) == "string" and groupLabel ~= "" then
            table.insert(subParts, groupLabel)
        end
        local subtext = table.concat(subParts, " · ")

        local hex = resolveItemHex(link, nil)
        table.insert(entries, {
            id = "ability:" .. tostring(bank) .. ":" .. tostring(slot),
            name = spellName,
            nameLower = spellName:lower(),
            subtext = subtext,
            subtextLower = subtext:lower(),
            link = link,
            icon = icon,
            category = "abilities",
            colorHex = (hex ~= "ffffff") and hex or "71d5ff",
        })
    end

    if C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookSkillLineInfo then
        local okLines, numLines = pcall(C_SpellBook.GetNumSpellBookSkillLines)
        if okLines and not Util.HasSecret(numLines) and type(numLines) == "number" and numLines > 0 then
            for lineIdx = 1, numLines do
                local okLine, lineInfo = pcall(C_SpellBook.GetSpellBookSkillLineInfo, lineIdx)
                if okLine and type(lineInfo) == "table" then
                    local shouldHide = (not Util.HasSecret(lineInfo.shouldHide)) and lineInfo.shouldHide
                    local offSpecID = Util.SafeNumber(lineInfo.offSpecID)
                    if not shouldHide and (not offSpecID or offSpecID == 0) then
                        local lineName = Util.SafeString(lineInfo.name)
                        local offset = Util.SafeNumber(lineInfo.itemIndexOffset) or 0
                        local count = Util.SafeNumber(lineInfo.numSpellBookItems) or 0
                        for i = 1, count do
                            addSpellSlot(offset + i, playerBank, lineName)
                        end
                    end
                end
            end
        end
    end

    if C_SpellBook.HasPetSpells then
        local okPet, numPetSpells = pcall(C_SpellBook.HasPetSpells)
        if okPet and not Util.HasSecret(numPetSpells) and type(numPetSpells) == "number" and numPetSpells > 0 then
            for slot = 1, numPetSpells do
                addSpellSlot(slot, petBank, "Pet")
            end
        end
    end

    table.sort(entries, compareAbilityEntries)
    return entries
end

---@param all SquawkerInsertPickerEntry[]
---@param query? string
---@return SquawkerInsertPickerEntry[]
local function filterPickerEntries(all, query)
    local q = (type(query) == "string") and Util.Trim(query):lower() or ""
    if q == "" then
        return all
    end

    ---@type SquawkerInsertPickerEntry[]
    local filtered = {}
    for i = 1, #all do
        local e = all[i]
        if e.nameLower:find(q, 1, true) or (e.subtextLower ~= "" and e.subtextLower:find(q, 1, true)) then
            table.insert(filtered, e)
        end
    end
    return filtered
end

---@param tabKey "quests"|"bags"|"equipped"|"abilities"
---@return SquawkerInsertPickerEntry[]
local function collectEntriesForTab(tabKey)
    if tabKey == "bags" then
        return collectBagEntries()
    elseif tabKey == "equipped" then
        return collectEquippedEntries()
    elseif tabKey == "abilities" then
        return collectAbilityEntries()
    end
    return collectQuestEntries()
end

---Collects and filters insertable links for the given picker tab ("quests" | "bags" | "equipped" | "abilities" | "all").
---@param tabKey "quests"|"bags"|"equipped"|"abilities"|"all"
---@param query? string
---@return SquawkerInsertPickerEntry[]
function ChatUI.GetInsertPickerEntries(tabKey, query)
    local all
    if tabKey == "all" then
        all = {}
        local groups = { collectQuestEntries(), collectBagEntries(), collectEquippedEntries(), collectAbilityEntries() }
        for g = 1, #groups do
            local list = groups[g]
            for i = 1, #list do
                table.insert(all, list[i])
            end
        end
    else
        all = collectEntriesForTab(tabKey)
    end

    return filterPickerEntries(all, query)
end

---@param message string
local function flashPickerFeedback(message)
    if not picker.hintFS then
        return
    end
    picker.hintToken = (picker.hintToken or 0) + 1
    local token = picker.hintToken
    picker.hintFS:SetText("|cff73e68f" .. message .. "|r")
    if C_Timer and C_Timer.After then
        C_Timer.After(1.2, function()
            if picker.hintToken == token and picker.hintFS then
                picker.hintFS:SetText(DEFAULT_HINT_TEXT)
            end
        end)
    end
end

---@param entry SquawkerInsertPickerEntry
---@param keepOpen? boolean
local function selectPickerEntry(entry, keepOpen)
    if not entry or type(entry.link) ~= "string" or entry.link == "" then
        return
    end
    local insertFn = (picker.activeOpts and picker.activeOpts.onInsert) or ChatUI.InsertTextIntoCompose
    local inserted = insertFn and insertFn(entry.link, not keepOpen) or false
    if inserted then
        if keepOpen then
            flashPickerFeedback("Added to chat")
        else
            ChatUI.CloseInsertPicker()
        end
    end
end

---@class SquawkerInsertPickerRow : Button
---@field _bg Texture
---@field _icon Texture
---@field _subFS FontString
---@field _nameFS FontString
---@field _entry? SquawkerInsertPickerEntry
---@field _rowIndex? integer

local function updateRowHighlights()
    local count = #picker.filtered
    for i = 1, count do
        local row = picker.rowPool[i]
        if row and row._bg then
            if i == picker.selectedIndex then
                Widgets.SetColor(row._bg, Theme.ROW_ACTIVE)
            else
                Widgets.SetColor(row._bg, ROW_IDLE_BG)
            end
        end
    end
end

local function scrollSelectedRowIntoView()
    if not picker.scroll or not picker.selectedIndex or #picker.filtered == 0 then
        return
    end
    local viewH = Widgets.GetMeasuredHeight(picker.scroll, 180)
    local cur = picker.scroll.GetVerticalScroll and (picker.scroll:GetVerticalScroll() or 0) or 0
    local rowTop = (picker.selectedIndex - 1) * ROW_STEP
    local rowBottom = rowTop + ROW_HEIGHT
    local nextScroll = cur
    if rowTop < cur then
        nextScroll = rowTop
    elseif rowBottom > cur + viewH then
        nextScroll = rowBottom - viewH
    end
    if nextScroll ~= cur then
        local contentH = math.max(1, #picker.filtered * ROW_STEP)
        local maxScroll = math.max(0, contentH - viewH)
        nextScroll = math.max(0, math.min(maxScroll, nextScroll))
        picker.scroll:SetVerticalScroll(nextScroll)
        if picker.updateScroll then
            picker.updateScroll(contentH)
        end
    end
end

---@param delta integer
local function movePickerSelection(delta)
    local count = #picker.filtered
    if count == 0 then
        picker.selectedIndex = nil
        return
    end
    local cur = picker.selectedIndex or 1
    picker.selectedIndex = ((cur - 1 + delta) % count) + 1
    updateRowHighlights()
    scrollSelectedRowIntoView()
end

---@param index integer
---@return SquawkerInsertPickerRow
local function acquirePickerRow(index)
    local row = picker.rowPool[index]
    if row then
        return row
    end

    row = CreateFrame("Button", nil, picker.scrollChild) --[[@as SquawkerInsertPickerRow]]
    row:SetHeight(ROW_HEIGHT)
    row:RegisterForClicks("LeftButtonUp")

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    Widgets.SetColor(bg, ROW_IDLE_BG)
    row._bg = bg

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", row, "LEFT", 6, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row._icon = icon

    local subFS = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    subFS:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    subFS:SetJustifyH("RIGHT")
    subFS:SetWordWrap(false)
    row._subFS = subFS

    local nameFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameFS:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    nameFS:SetPoint("RIGHT", subFS, "LEFT", -6, 0)
    nameFS:SetJustifyH("LEFT")
    nameFS:SetWordWrap(false)
    row._nameFS = nameFS

    row:SetScript("OnEnter", function(self)
        if self._rowIndex then
            picker.selectedIndex = self._rowIndex
            updateRowHighlights()
        else
            Widgets.SetColor(self._bg, Theme.ROW_HOVER)
        end
        if self._entry and self._entry.link and GameTooltip and GameTooltip.SetOwner and GameTooltip.SetHyperlink then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, self._entry.link)
            if ok then
                GameTooltip:Show()
            else
                GameTooltip:Hide()
            end
        end
    end)
    row:SetScript("OnLeave", function(self)
        if self._rowIndex == picker.selectedIndex then
            Widgets.SetColor(self._bg, Theme.ROW_ACTIVE)
        else
            Widgets.SetColor(self._bg, ROW_IDLE_BG)
        end
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    row:SetScript("OnClick", function(self)
        if not self._entry then
            return
        end
        local keepOpen = (IsShiftKeyDown and IsShiftKeyDown()) and true or false
        selectPickerEntry(self._entry, keepOpen)
    end)

    picker.rowPool[index] = row
    return row
end

local function updateFooterButtons()
    if picker.locationBtn then
        local locText = ChatUI.BuildLocationLinkText()
        Widgets.SetActionButtonEnabled(picker.locationBtn, locText ~= nil)
    end
    if picker.waypointBtn then
        local pinLink = ChatUI.GetUserWaypointLinkText()
        picker.waypointBtn:SetShown(pinLink ~= nil)
    end
end

local function refreshPickerCache()
    ---@type table<string, SquawkerInsertPickerEntry[]>
    local cache = {}
    for i = 1, #TAB_ORDER do
        local key = TAB_ORDER[i]
        cache[key] = collectEntriesForTab(key)
    end
    picker.rawEntriesByTab = cache
end

---@param autoSwitchTab? boolean
local function renderPickerList(autoSwitchTab)
    if not picker.frame or not picker.scrollChild then
        return
    end

    if not picker.rawEntriesByTab then
        refreshPickerCache()
    end

    ---@type table<string, SquawkerInsertPickerEntry[]>
    local entriesByTab = {}
    for i = 1, #TAB_ORDER do
        local key = TAB_ORDER[i]
        local list = filterPickerEntries(picker.rawEntriesByTab[key] or {}, picker.query)
        entriesByTab[key] = list
        picker.tabCounts[key] = #list
    end

    if autoSwitchTab and #(entriesByTab[picker.activeTab] or {}) == 0 then
        for i = 1, #TAB_ORDER do
            local key = TAB_ORDER[i]
            if #(entriesByTab[key] or {}) > 0 then
                picker.activeTab = key
                break
            end
        end
    end

    for i = 1, #TAB_ORDER do
        local key = TAB_ORDER[i]
        local btn = picker.tabs[key]
        if btn then
            local count = picker.tabCounts[key] or 0
            local label = string.format("%s (%d)", TAB_LABELS[key], count)
            Widgets.SetTabActive(btn, picker.activeTab == key, label)
        end
    end

    local entries = entriesByTab[picker.activeTab] or {}
    picker.filtered = entries
    picker.selectedIndex = (#entries > 0) and 1 or nil

    local viewW = Widgets.GetMeasuredWidth(picker.scroll, PICKER_WIDTH - 24)
    picker.scrollChild:SetWidth(viewW)

    for i = 1, #entries do
        local entry = entries[i]
        local row = acquirePickerRow(i)
        row._entry = entry
        row._rowIndex = i
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", picker.scrollChild, "TOPLEFT", 0, -((i - 1) * ROW_STEP))
        row:SetPoint("TOPRIGHT", picker.scrollChild, "TOPRIGHT", 0, -((i - 1) * ROW_STEP))
        if entry.icon then
            row._icon:SetTexture(entry.icon)
        else
            row._icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        end
        if entry.isQuestIcon then
            row._icon:SetTexCoord(0, 1, 0, 1)
        else
            row._icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        row._icon:Show()
        row._nameFS:SetText("|cff" .. (entry.colorHex or "ffffff") .. entry.name .. "|r")
        row._subFS:SetText(entry.subtext or "")
        row:Show()
    end

    for i = #entries + 1, #picker.rowPool do
        picker.rowPool[i]._entry = nil
        picker.rowPool[i]._rowIndex = nil
        picker.rowPool[i]:Hide()
    end

    updateRowHighlights()

    if picker.emptyText then
        if #entries == 0 then
            if picker.query ~= "" then
                picker.emptyText:SetText("No matches for \"" .. picker.query .. "\".")
            elseif picker.activeTab == "quests" then
                picker.emptyText:SetText("No active quests in your Quest Log.")
            elseif picker.activeTab == "bags" then
                picker.emptyText:SetText("No linkable items found in your bags.")
            elseif picker.activeTab == "abilities" then
                picker.emptyText:SetText("No abilities found in your Spellbook.")
            else
                picker.emptyText:SetText("No equipped items found.")
            end
            picker.emptyText:Show()
        else
            picker.emptyText:Hide()
        end
    end

    local contentH = math.max(1, #entries * ROW_STEP)
    picker.scroll:SetVerticalScroll(0)
    Widgets.ApplyScrollHeight(picker.scroll, picker.scrollChild, picker.updateScroll, contentH)
    updateFooterButtons()
end

---@param reverse? boolean
local function cyclePickerTab(reverse)
    local idx = 1
    for i = 1, #TAB_ORDER do
        if TAB_ORDER[i] == picker.activeTab then
            idx = i
            break
        end
    end
    local step = reverse and -1 or 1
    local nextIdx = ((idx - 1 + step) % #TAB_ORDER) + 1
    picker.activeTab = TAB_ORDER[nextIdx]
    renderPickerList()
end

local function ensurePickerFrame()
    if picker.frame then
        return
    end

    local catcher = CreateFrame("Button", "SquawkerInsertPickerCatcher", UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("TOOLTIP")
    catcher:SetFrameLevel(88)
    catcher:EnableMouse(true)
    catcher:EnableMouseWheel(true)
    catcher:RegisterForClicks("AnyDown", "AnyUp")
    catcher:SetScript("OnMouseDown", function()
        ChatUI.CloseInsertPicker()
    end)
    catcher:SetScript("OnMouseWheel", function()
        ChatUI.CloseInsertPicker()
    end)
    catcher:Hide()
    picker.catcher = catcher

    local frame = CreateFrame("Frame", "SquawkerInsertPickerFrame", UIParent)
    frame:SetSize(PICKER_WIDTH, PICKER_HEIGHT)
    frame:SetFrameStrata("TOOLTIP")
    frame:SetFrameLevel(94)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function() end)
    Widgets.StylePanel(frame, Theme.PANEL_BG, Theme.BORDER_GOLD)
    frame:Hide()
    picker.frame = frame

    -- Top row: search box + close button
    local closeBtn = Widgets.CreateCloseButton(frame, function()
        local focusFn = (picker.activeOpts and picker.activeOpts.onFocusAfterClose) or ChatUI.FocusComposeInput
        ChatUI.CloseInsertPicker()
        if focusFn then
            focusFn()
        end
    end)
    closeBtn:SetSize(22, 22)
    closeBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -6)
    picker.closeBtn = closeBtn

    local searchBox = Widgets.CreateSearchBox(frame, "Filter quests, items, or abilities...", function(val)
        picker.query = val or ""
        renderPickerList(picker.query ~= "")
    end, 0)
    searchBox:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -6)
    searchBox:SetPoint("TOPRIGHT", closeBtn, "TOPLEFT", -4, 0)
    searchBox:SetHeight(22)
    if searchBox.editBox then
        if searchBox.editBox.SetAltArrowKeyMode then
            searchBox.editBox:SetAltArrowKeyMode(false)
        end
        searchBox.editBox:SetScript("OnEscapePressed", function()
            local focusFn = (picker.activeOpts and picker.activeOpts.onFocusAfterClose) or ChatUI.FocusComposeInput
            ChatUI.CloseInsertPicker()
            if focusFn then
                focusFn()
            end
        end)
        searchBox.editBox:SetScript("OnArrowPressed", function(_, key)
            if key == "DOWN" then
                movePickerSelection(1)
            elseif key == "UP" then
                movePickerSelection(-1)
            end
        end)
        searchBox.editBox:SetScript("OnEnterPressed", function()
            local idx = picker.selectedIndex or 1
            local target = picker.filtered[idx] or picker.filtered[1]
            if target then
                local keepOpen = (IsShiftKeyDown and IsShiftKeyDown()) and true or false
                selectPickerEntry(target, keepOpen)
            end
        end)
        searchBox.editBox:SetScript("OnTabPressed", function()
            local reverse = (IsShiftKeyDown and IsShiftKeyDown()) and true or false
            cyclePickerTab(reverse)
        end)
    end
    if searchBox.clearBtn and searchBox.editBox then
        searchBox.clearBtn:SetScript("OnClick", function()
            searchBox.editBox:SetText("")
            if ChatUI.IsInsertPickerShown() then
                searchBox.editBox:SetFocus()
            end
        end)
    end
    picker.searchBox = searchBox

    -- Tab bar: Quests | Bags | Equipped | Abilities
    local tabBar = CreateFrame("Frame", nil, frame)
    tabBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -32)
    tabBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -32)
    tabBar:SetHeight(22)

    local tabW = math.floor((PICKER_WIDTH - 16 - (4 * (#TAB_ORDER - 1))) / #TAB_ORDER)
    for i = 1, #TAB_ORDER do
        local key = TAB_ORDER[i]
        local btn = Widgets.CreateTabButton(tabBar, TAB_LABELS[key], function()
            picker.activeTab = key
            renderPickerList()
            if picker.searchBox and picker.searchBox.editBox then
                picker.searchBox.editBox:SetFocus()
            end
        end)
        btn:SetSize(tabW, 22)
        btn:SetPoint("LEFT", tabBar, "LEFT", (i - 1) * (tabW + 4), 0)
        picker.tabs[key] = btn
    end

    -- Footer: Location + Map Pin quick insert
    local footer = CreateFrame("Frame", nil, frame)
    footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 8, 7)
    footer:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -8, 7)
    footer:SetHeight(24)
    picker.footer = footer

    local footerDiv = frame:CreateTexture(nil, "ARTWORK")
    footerDiv:SetHeight(1)
    footerDiv:SetPoint("BOTTOMLEFT", footer, "TOPLEFT", 0, 4)
    footerDiv:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", 0, 4)
    Widgets.SetColor(footerDiv, Theme.BORDER_SUBTLE)

    local locBtn = Widgets.CreateActionButton(footer, "Location", function()
        local locText = ChatUI.BuildLocationLinkText()
        local insertFn = (picker.activeOpts and picker.activeOpts.onInsert) or ChatUI.InsertTextIntoCompose
        if locText and insertFn then
            local keepOpen = (IsShiftKeyDown and IsShiftKeyDown()) and true or false
            local ok = insertFn(locText, not keepOpen)
            if ok then
                if keepOpen then
                    flashPickerFeedback("Added location")
                else
                    ChatUI.CloseInsertPicker()
                end
            end
        end
    end)
    locBtn:SetSize(84, 22)
    locBtn:SetPoint("LEFT", footer, "LEFT", 0, 0)
    locBtn:SetScript("OnEnter", function(self)
        if GameTooltip and GameTooltip.SetOwner then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Share Current Location", 1, 0.82, 0)
            local preview = ChatUI.BuildLocationLinkText()
            if preview then
                GameTooltip:AddLine(preview, 0.9, 0.88, 0.82, true)
            else
                GameTooltip:AddLine("Location unavailable here.", 0.7, 0.7, 0.7, true)
            end
            GameTooltip:Show()
        end
    end)
    locBtn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    picker.locationBtn = locBtn

    local pinBtn = Widgets.CreateActionButton(footer, "Map Pin", function()
        local pinLink = ChatUI.GetUserWaypointLinkText()
        local insertFn = (picker.activeOpts and picker.activeOpts.onInsert) or ChatUI.InsertTextIntoCompose
        if pinLink and insertFn then
            local keepOpen = (IsShiftKeyDown and IsShiftKeyDown()) and true or false
            local ok = insertFn(pinLink, not keepOpen)
            if ok then
                if keepOpen then
                    flashPickerFeedback("Added map pin")
                else
                    ChatUI.CloseInsertPicker()
                end
            end
        end
    end)
    pinBtn:SetSize(74, 22)
    pinBtn:SetPoint("LEFT", locBtn, "RIGHT", 4, 0)
    Widgets.AttachTooltip(pinBtn, "Insert Map Pin", "Inserts your active world map waypoint link into chat.", "ANCHOR_TOP")
    pinBtn:Hide()
    picker.waypointBtn = pinBtn

    local hintFS = footer:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hintFS:SetPoint("RIGHT", footer, "RIGHT", -2, 0)
    hintFS:SetJustifyH("RIGHT")
    hintFS:SetWordWrap(false)
    hintFS:SetText(DEFAULT_HINT_TEXT)
    picker.hintFS = hintFS

    -- Scrollable list body
    local listWrap = CreateFrame("Frame", nil, frame)
    listWrap:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, -5)
    listWrap:SetPoint("BOTTOMRIGHT", footerDiv, "TOPRIGHT", 0, 5)
    Widgets.StylePanel(listWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    local scroll, scrollChild, scrollTrack, updateScroll = Widgets.CreateScrollPane(listWrap, {
        left = 2,
        top = -2,
        right = -10,
        bottom = 2,
        childWidth = PICKER_WIDTH - 28,
        wheelStep = ROW_STEP * 2,
    })
    picker.scroll = scroll
    picker.scrollChild = scrollChild
    picker.scrollTrack = scrollTrack
    picker.updateScroll = updateScroll

    local emptyText = listWrap:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    emptyText:SetPoint("CENTER", listWrap, "CENTER", 0, 0)
    emptyText:SetWidth(PICKER_WIDTH - 36)
    emptyText:SetJustifyH("CENTER")
    emptyText:SetWordWrap(true)
    emptyText:Hide()
    picker.emptyText = emptyText
end

---@return boolean
function ChatUI.IsInsertPickerShown()
    return (picker.frame and picker.frame:IsShown()) and true or false
end

---@return boolean
function ChatUI.HasInsertPickerFocus()
    return (picker.frame and picker.frame:IsShown()
        and picker.searchBox and picker.searchBox.editBox
        and picker.searchBox.editBox.HasFocus and picker.searchBox.editBox:HasFocus()) and true or false
end

function ChatUI.CloseInsertPicker()
    if not ChatUI.IsInsertPickerShown() then
        picker.rawEntriesByTab = nil
        picker.activeOpts = nil
        return
    end
    local prevOpts = picker.activeOpts
    picker.activeOpts = nil
    picker.rawEntriesByTab = nil
    if picker.searchBox and picker.searchBox.editBox then
        picker.searchBox.editBox:ClearFocus()
    end
    if picker.frame then
        picker.frame:Hide()
    end
    if picker.catcher then
        picker.catcher:Hide()
    end
    if prevOpts and prevOpts.onStateChange then
        prevOpts.onStateChange(false)
    elseif ChatUI.UpdateInsertButtonState then
        ChatUI.UpdateInsertButtonState(false)
    end
    if GameTooltip then
        GameTooltip:Hide()
    end
end

---@param anchor? Frame
---@param opts? SquawkerInsertPickerOpts
function ChatUI.OpenInsertPicker(anchor, opts)
    if Widgets.IsContextMenuShown and Widgets.IsContextMenuShown() then
        Widgets.HideContextMenu()
    end
    if ChatUI.IsInsertPickerShown() then
        ChatUI.CloseInsertPicker()
    end
    ensurePickerFrame()

    picker.activeOpts = opts
    picker.query = ""
    refreshPickerCache()
    if picker.searchBox then
        picker.searchBox:Clear()
    end
    if picker.hintFS then
        picker.hintToken = (picker.hintToken or 0) + 1
        picker.hintFS:SetText(DEFAULT_HINT_TEXT)
    end

    local anchorFrame = anchor or ui.insertBtn or ui.composeBar
    local pt = (opts and opts.anchorPoint) or "BOTTOMRIGHT"
    local relPt = (opts and opts.anchorRelPoint) or "TOPRIGHT"
    picker.frame:ClearAllPoints()
    if anchorFrame then
        picker.frame:SetPoint(pt, anchorFrame, relPt, 0, 4)
    else
        picker.frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end

    picker.catcher:Show()
    picker.frame:Show()
    if opts and opts.onStateChange then
        opts.onStateChange(true)
    elseif ChatUI.UpdateInsertButtonState then
        ChatUI.UpdateInsertButtonState(true)
    end
    renderPickerList(true)

    if picker.searchBox and picker.searchBox.editBox then
        picker.searchBox.editBox:SetFocus()
    end
end

---@param anchor? Frame
---@param opts? SquawkerInsertPickerOpts
function ChatUI.ToggleInsertPicker(anchor, opts)
    if ChatUI.IsInsertPickerShown() then
        local focusFn = (picker.activeOpts and picker.activeOpts.onFocusAfterClose) or ChatUI.FocusComposeInput
        ChatUI.CloseInsertPicker()
        if focusFn then
            focusFn()
        end
    else
        ChatUI.OpenInsertPicker(anchor, opts)
    end
end

---Exposed for unit tests.
---@return table
function ChatUI._GetInsertPickerUI()
    return picker
end
