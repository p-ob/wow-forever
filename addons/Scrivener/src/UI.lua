---@type string, ScrivenerNS
local _, ns = ...

---@type ScrivenerUIModule
---@diagnostic disable-next-line: missing-fields
local UI = {}
ns.UI = UI

local FRAME_NAME = "ScrivenerMainFrame"
local FRAME_W = 620
local FRAME_H = 500
local HEADER_H = 34
local TOOLBAR_H = 34
local FOOTER_H = 32
local SIDEBAR_W = 148
local ROW_H = 24
local CARD_H = 56
local DEED_H = 52
local CARD_GAP = 8

local CHAPTERS = {
    {
        id = "highlights",
        title = "Highlights",
        desc = "Headline totals, Chronicle Notes, and top hangouts.",
        icon = "Interface\\AddOns\\Scrivener\\icon.tga",
        crop = false,
    },
    {
        id = "ledger",
        title = "Career Ledger",
        desc = "Detailed stats across Movement, Combat, Economy, and World.",
        icon = "Interface\\Icons\\INV_Misc_Note_01",
        crop = true,
    },
    {
        id = "deeds",
        title = "Deeds & Milestones",
        desc = "Tiered Bronze, Silver, Gold, and Mythic wax-seal achievements.",
        icon = "Interface\\Icons\\INV_Crown_01",
        crop = true,
    },
    {
        id = "chronicle",
        title = "The Chronicle",
        desc = "Auto-recorded adventure timeline and personal notes.",
        icon = "Interface\\Icons\\INV_Misc_Book_09",
        crop = true,
    },
    {
        id = "roster",
        title = "Alts Roster",
        desc = "Side-by-side leaderboard of all your tracked characters.",
        icon = "Interface\\Icons\\INV_Helmet_03",
        crop = true,
    },
}

local LEDGER_CATEGORIES = {
    { id = "movement", label = "Movement & Habits" },
    { id = "combat", label = "Combat & Survival" },
    { id = "economy", label = "Economy & Loot" },
    { id = "world", label = "World & Quests" },
}

local LEDGER_CAT_SET = {
    movement = true,
    combat = true,
    economy = true,
    world = true,
}

local CHRONICLE_KIND_COLORS = {
    level = { 1.00, 0.84, 0.28, 1.0 },
    boss = { 0.96, 0.45, 0.24, 1.0 },
    loot = { 0.72, 0.35, 0.96, 1.0 },
    death = { 0.88, 0.28, 0.28, 1.0 },
    close_call = { 0.96, 0.72, 0.22, 1.0 },
    dungeon = { 0.35, 0.74, 0.98, 1.0 },
    deed = { 1.00, 0.86, 0.34, 1.0 },
    note = { 0.40, 0.86, 0.58, 1.0 },
}

local CHRONICLE_KIND_LABELS = {
    level = "Level",
    boss = "Boss",
    loot = "Loot",
    death = "Death",
    close_call = "Close Call",
    dungeon = "Dungeon",
    deed = "Deed",
    note = "Note",
}

local SCOPES = {
    { id = "session", label = "Session" },
    { id = "character", label = "Character" },
    { id = "account", label = "Account" },
}

local HIGHLIGHT_KEYS = {
    "jumps_total",
    "kills_total",
    "deaths_total",
    "time_tracked",
    "gold_earned",
    "quests_completed",
}

---@type Frame?
local mainFrame = nil
---@type POBUIWindowHeader?
local headerBar = nil
---@type table<string, POBUITabButton>
local scopeButtons = {}
---@type table<string, POBUIStyledButton>
local chapterButtons = {}
---@type Frame?
local ledgerSidebar = nil
---@type table<string, POBUIStyledButton>
local sidebarButtons = {}
---@type POBUISearchBox?
local searchBox = nil
---@type ScrollFrame?
local scrollFrame = nil
---@type Frame?
local scrollChild = nil
---@type (fun(contentHeight: number): number)?
local updateScrollHeight = nil
---@type string
local lastLedgerCategory = "movement"
---@type POBUIPromptDialog?
local noteDialog = nil
---@type POBUIStyledButton?
local penNoteBtn = nil
---@type POBUIStyledButton?
local deedToastBtn = nil
---@type POBUIStyledButton?
local rosterSortBtn = nil
---@type FontString?
local rosterSortLabel = nil

---@class ScrivenerCardFrame: Frame
---@field _value FontString
---@field _label FontString

---@class ScrivenerFactFrame: Frame
---@field _accent Texture
---@field _text FontString

---@class ScrivenerDeedCardFrame: Frame
---@field _accent Texture
---@field _title FontString
---@field _right FontString
---@field _pips Texture[]
---@field _barBg Texture
---@field _barFill Texture
---@field _tooltipTitle? string
---@field _tooltipLines? { left: string, right: string }[]

---@class ScrivenerRowFrame: Frame
---@field _bg Texture
---@field _label FontString
---@field _value FontString
---@field _altBg? boolean
---@field _tooltipTitle? string
---@field _tooltipDesc? string
---@field _tooltipLines? { left: string, right: string }[]

local searchQuery = ""
---@type ScrivenerRowFrame[]
local rowPool = {}
---@type POBUIGroupHeaderFrame[]
local headerPool = {}
---@type ScrivenerCardFrame[]
local cardPool = {}
---@type ScrivenerFactFrame[]
local factPool = {}
---@type ScrivenerDeedCardFrame[]
local deedPool = {}

---@param pool Frame[]
local function hideAllPool(pool)
    for i = 1, #pool do
        pool[i]:Hide()
    end
end

---@param parent Frame
---@param idx integer
---@return ScrivenerCardFrame
local function getOrCreateCard(parent, idx)
    local card = cardPool[idx]
    if card then
        card:Show()
        return card
    end
    local Theme = POBUI.Theme
    local W = POBUI.Widgets
    ---@type ScrivenerCardFrame
    ---@diagnostic disable-next-line: assign-type-mismatch
    card = CreateFrame("Frame", nil, parent)
    card:SetHeight(CARD_H)
    W.StylePanel(card, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    local valueText = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    valueText:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -9)
    valueText:SetPoint("TOPRIGHT", card, "TOPRIGHT", -10, -9)
    valueText:SetJustifyH("LEFT")
    valueText:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    card._value = valueText

    local labelText = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    labelText:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 10, 8)
    labelText:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -10, 8)
    labelText:SetJustifyH("LEFT")
    labelText:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
    card._label = labelText

    cardPool[idx] = card
    return card
end

---@param parent Frame
---@param idx integer
---@return ScrivenerFactFrame
local function getOrCreateFact(parent, idx)
    local box = factPool[idx]
    if box then
        box:Show()
        return box
    end
    local Theme = POBUI.Theme
    local W = POBUI.Widgets
    ---@type ScrivenerFactFrame
    ---@diagnostic disable-next-line: assign-type-mismatch
    box = CreateFrame("Frame", nil, parent)
    W.StylePanel(box, Theme.ROW_BG, Theme.BORDER_SUBTLE)

    local accent = box:CreateTexture(nil, "ARTWORK")
    accent:SetWidth(3)
    accent:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
    accent:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 0, 0)
    W.SetColor(accent, Theme.ACCENT)
    box._accent = accent

    local text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT", box, "TOPLEFT", 12, -7)
    text:SetPoint("TOPRIGHT", box, "TOPRIGHT", -10, -7)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    text:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
    box._text = text

    factPool[idx] = box
    return box
end

---@param parent Frame
---@param idx integer
---@return ScrivenerDeedCardFrame
local function getOrCreateDeedCard(parent, idx)
    local card = deedPool[idx]
    if card then
        card:Show()
        return card
    end
    local Theme = POBUI.Theme
    local W = POBUI.Widgets
    ---@type ScrivenerDeedCardFrame
    ---@diagnostic disable-next-line: assign-type-mismatch
    card = CreateFrame("Frame", nil, parent)
    card:SetHeight(DEED_H)
    card:EnableMouse(true)
    W.StylePanel(card, Theme.ROW_BG, Theme.BORDER_SUBTLE)

    local accent = card:CreateTexture(nil, "ARTWORK")
    accent:SetWidth(4)
    accent:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -1)
    accent:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 1, 1)
    W.SetColor(accent, Theme.BORDER_SUBTLE)
    card._accent = accent

    local title = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    title:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -8)
    title:SetPoint("TOPRIGHT", card, "TOPRIGHT", -170, -8)
    title:SetJustifyH("LEFT")
    card._title = title

    local right = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    right:SetPoint("TOPRIGHT", card, "TOPRIGHT", -10, -8)
    right:SetWidth(155)
    right:SetJustifyH("RIGHT")
    right:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    card._right = right

    local pips = {}
    for i = 1, 4 do
        local pip = card:CreateTexture(nil, "ARTWORK")
        pip:SetSize(12, 8)
        pip:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 12 + (i - 1) * 16, 10)
        W.SetColor(pip, Theme.CONTROL_BG)
        pips[i] = pip
    end
    card._pips = pips

    local barBg = card:CreateTexture(nil, "BACKGROUND", nil, 2)
    barBg:SetHeight(8)
    barBg:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 84, 10)
    barBg:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -10, 10)
    W.SetColor(barBg, Theme.CONTROL_BG)
    card._barBg = barBg

    local barFill = card:CreateTexture(nil, "ARTWORK")
    barFill:SetHeight(8)
    barFill:SetPoint("TOPLEFT", barBg, "TOPLEFT", 0, 0)
    barFill:SetWidth(1)
    W.SetColor(barFill, Theme.ACCENT)
    card._barFill = barFill

    card:SetScript("OnEnter", function(self)
        if self._tooltipTitle and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self._tooltipTitle, 1, 0.85, 0.35)
            if self._tooltipLines then
                for i = 1, #self._tooltipLines do
                    local pair = self._tooltipLines[i]
                    GameTooltip:AddDoubleLine(pair.left, pair.right, 0.82, 0.85, 0.90, 0.95, 0.90, 0.65)
                end
            end
            GameTooltip:Show()
        end
    end)
    card:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    deedPool[idx] = card
    return card
end

---@param parent Frame
---@param idx integer
---@return ScrivenerRowFrame
local function getOrCreateRow(parent, idx)
    local row = rowPool[idx]
    if row then
        row:Show()
        return row
    end
    local Theme = POBUI.Theme
    local W = POBUI.Widgets
    ---@type ScrivenerRowFrame
    ---@diagnostic disable-next-line: assign-type-mismatch
    row = CreateFrame("Frame", nil, parent)
    row:SetHeight(ROW_H)
    row:EnableMouse(true)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    W.SetColor(bg, Theme.ROW_BG)
    row._bg = bg

    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", row, "LEFT", 10, 0)
    label:SetPoint("RIGHT", row, "RIGHT", -220, 0)
    label:SetJustifyH("LEFT")
    label:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
    row._label = label

    local value = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    value:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    value:SetWidth(210)
    value:SetJustifyH("RIGHT")
    value:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    row._value = value

    row:SetScript("OnEnter", function(self)
        W.SetColor(self._bg, Theme.ROW_HOVER)
        if self._tooltipTitle and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self._tooltipTitle, 1, 0.85, 0.35)
            if self._tooltipDesc and self._tooltipDesc ~= "" then
                GameTooltip:AddLine(self._tooltipDesc, 0.85, 0.88, 0.92, true)
            end
            if self._tooltipLines then
                for i = 1, #self._tooltipLines do
                    local pair = self._tooltipLines[i]
                    GameTooltip:AddDoubleLine(pair.left, pair.right, 0.72, 0.76, 0.82, 0.95, 0.92, 0.78)
                end
            end
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function(self)
        W.SetColor(self._bg, self._altBg and Theme.CONTROL_BG or Theme.ROW_BG)
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    rowPool[idx] = row
    return row
end

---@param y number
---@param title string
---@param headerIdx integer
---@return number nextY, integer nextHeaderIdx
local function placeGroupHeader(y, title, headerIdx)
    local hdr = POBUI.Widgets.GetOrCreateGroupHeader(headerPool, scrollChild, headerIdx, 22)
    hdr:ClearAllPoints()
    hdr:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, -y)
    hdr:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", 0, -y)
    hdr._label:SetText(title)
    hdr:Show()
    return y + 24, headerIdx + 1
end

---@param y number
---@param label string
---@param valueStr string
---@param desc string?
---@param rowIdx integer
---@return number nextY, integer nextRowIdx
local function placeRow(y, label, valueStr, desc, rowIdx)
    local row = getOrCreateRow(scrollChild, rowIdx)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, -y)
    row:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", 0, -y)
    local alt = (rowIdx % 2) == 0
    row._altBg = alt
    POBUI.Widgets.SetColor(row._bg, alt and POBUI.Theme.CONTROL_BG or POBUI.Theme.ROW_BG)
    row._label:SetText(label)
    row._value:SetText(valueStr)
    row._tooltipTitle = label
    row._tooltipDesc = desc
    row._tooltipLines = nil
    return y + ROW_H + 2, rowIdx + 1
end

---@param classFile? string
---@param text string
---@return string
local function colorizeByClass(classFile, text)
    if type(classFile) == "string" and classFile ~= "" then
        if C_ClassColor and type(C_ClassColor.GetClassColor) == "function" then
            local ok, c = pcall(C_ClassColor.GetClassColor, classFile)
            if ok and c and type(c.WrapTextInColorCode) == "function" then
                return c:WrapTextInColorCode(text)
            end
        end
        local raidColors = _G["RAID_CLASS_COLORS"]
        if type(raidColors) == "table" and raidColors[classFile] then
            local c = raidColors[classFile]
            if c.colorStr then
                return "|c" .. c.colorStr .. text .. "|r"
            end
        end
    end
    return "|cffe6c27a" .. text .. "|r"
end

---@param ts number
---@return string
local function formatTimestamp(ts)
    if type(date) == "function" and type(ts) == "number" and ts > 0 then
        return tostring(date("%b %d %H:%M", ts))
    end
    return ""
end

---@param y number
---@param title string
---@param entries { key: string, value: number }[]
---@param formatType ScrivenerFormatType
---@param headerIdx integer
---@param rowIdx integer
---@return number nextY, integer nextHeaderIdx, integer nextRowIdx
local function renderTopMapSection(y, title, entries, formatType, headerIdx, rowIdx)
    if #entries == 0 then
        return y, headerIdx, rowIdx
    end
    y = y + 8
    y, headerIdx = placeGroupHeader(y, title, headerIdx)
    for i = 1, #entries do
        local e = entries[i]
        y, rowIdx = placeRow(
            y,
            string.format("%d. %s", i, e.key),
            ns.Catalog.FormatValue(formatType, e.value),
            nil,
            rowIdx
        )
    end
    return y, headerIdx, rowIdx
end

---@param y number
---@param runsMap table<string, number>?
---@param timeMap table<string, number>?
---@param limit integer
---@param headerIdx integer
---@param rowIdx integer
---@return number nextY, integer nextHeaderIdx, integer nextRowIdx
local function renderDungeonTimeSection(y, runsMap, timeMap, limit, headerIdx, rowIdx)
    local seen = {}
    local list = {}
    local function ensureEntry(name)
        if not seen[name] then
            local entry = { key = name, runs = 0, secs = 0 }
            seen[name] = entry
            list[#list + 1] = entry
        end
        return seen[name]
    end
    if type(runsMap) == "table" then
        for name, runs in pairs(runsMap) do
            if type(runs) == "number" and runs > 0 then
                ensureEntry(name).runs = runs
            end
        end
    end
    if type(timeMap) == "table" then
        for name, secs in pairs(timeMap) do
            if type(secs) == "number" and secs > 0 then
                ensureEntry(name).secs = secs
            end
        end
    end
    if #list == 0 then
        return y, headerIdx, rowIdx
    end
    table.sort(list, function(a, b)
        if a.secs ~= b.secs then
            return a.secs > b.secs
        end
        if a.runs ~= b.runs then
            return a.runs > b.runs
        end
        return a.key < b.key
    end)

    y = y + 8
    y, headerIdx = placeGroupHeader(y, "Top Dungeons by Time", headerIdx)
    local count = math.min(#list, limit)
    for i = 1, count do
        local e = list[i]
        local parts = {}
        if e.runs > 0 then
            parts[#parts + 1] = string.format("%s %s", ns.Catalog.FormatCount(e.runs), e.runs == 1 and "run" or "runs")
        end
        if e.secs > 0 then
            parts[#parts + 1] = ns.Catalog.FormatDuration(e.secs)
        end
        y, rowIdx = placeRow(y, string.format("%d. %s", i, e.key), table.concat(parts, " • "), nil, rowIdx)
    end
    return y, headerIdx, rowIdx
end

---@param y number
---@param title string
---@param entries { key: string, value: number }[]
---@param headerIdx integer
---@param rowIdx integer
---@return number nextY, integer nextHeaderIdx, integer nextRowIdx
local function renderXpMapSection(y, title, entries, headerIdx, rowIdx)
    if #entries == 0 then
        return y, headerIdx, rowIdx
    end
    y = y + 8
    y, headerIdx = placeGroupHeader(y, title, headerIdx)
    for i = 1, #entries do
        local e = entries[i]
        y, rowIdx = placeRow(
            y,
            string.format("%d. %s", i, e.key),
            ns.Catalog.FormatCount(e.value) .. " XP",
            nil,
            rowIdx
        )
    end
    return y, headerIdx, rowIdx
end

---@param category ScrivenerCategoryId
---@return string
local function getChapterForCategory(category)
    if LEDGER_CAT_SET[category] then
        return "ledger"
    end
    return category
end

local function updateHeaderSummary()
    if not headerBar then
        return
    end
    local settings = ns.Store.GetSettings()
    local chapterId = getChapterForCategory(settings.activeCategory)
    local chapterTitle = "Highlights"
    for i = 1, #CHAPTERS do
        if CHAPTERS[i].id == chapterId then
            chapterTitle = CHAPTERS[i].title
            break
        end
    end
    if headerBar._title then
        headerBar._title:SetText("Scrivener  —  " .. chapterTitle)
    end
    if not headerBar._summary then
        return
    end
    local scope = settings.activeScope
    if scope == "session" then
        headerBar._summary:SetText("Session Ledger")
    elseif scope == "account" then
        local count = ns.Store.GetCharacterCount()
        headerBar._summary:SetText(string.format("Account • %d %s", count, count == 1 and "character" or "characters"))
    else
        local profile = ns.Store.GetCharacterProfile()
        headerBar._summary:SetText(string.format("%s-%s", profile.name, profile.realm))
    end
end

---@param showSidebar boolean
local function updatePaneLayout(showSidebar)
    if not mainFrame or not scrollFrame or not scrollChild then
        return
    end
    local topInset = HEADER_H + TOOLBAR_H + 14
    local bottomInset = FOOTER_H + 10
    local leftInset = showSidebar and (12 + SIDEBAR_W + 10) or 12
    if ledgerSidebar then
        ledgerSidebar:SetShown(showSidebar)
    end
    scrollFrame:ClearAllPoints()
    scrollFrame:SetPoint("TOPLEFT", mainFrame, "TOPLEFT", leftInset, -topInset)
    scrollFrame:SetPoint("BOTTOMRIGHT", mainFrame, "BOTTOMRIGHT", -24, bottomInset)
    local childW = FRAME_W - leftInset - 28
    scrollChild:SetWidth(childW)
end

local function renderContent()
    if not scrollChild or not scrollFrame or not updateScrollHeight then
        return
    end

    hideAllPool(rowPool)
    hideAllPool(headerPool)
    hideAllPool(cardPool)
    hideAllPool(factPool)
    hideAllPool(deedPool)
    if penNoteBtn then penNoteBtn:Hide() end
    if deedToastBtn then deedToastBtn:Hide() end
    if rosterSortBtn then rosterSortBtn:Hide() end
    if rosterSortLabel then rosterSortLabel:Hide() end

    local settings = ns.Store.GetSettings()
    local scope = settings.activeScope
    local category = settings.activeCategory
    if LEDGER_CAT_SET[category] then
        lastLedgerCategory = category
    end
    local bucket = ns.Store.GetBucketForScope(scope)

    local query = string.lower(string.gsub(searchQuery or "", "^%s*(.-)%s*$", "%1"))
    local showSidebar = LEDGER_CAT_SET[category] == true and query == ""
    updatePaneLayout(showSidebar)

    local fallbackW = showSidebar and (FRAME_W - SIDEBAR_W - 50) or (FRAME_W - 40)
    local contentW = POBUI.Widgets.GetMeasuredWidth(scrollChild, fallbackW)
    local y = 4
    local rowIdx = 1
    local headerIdx = 1
    local cardIdx = 1
    local factIdx = 1
    local deedIdx = 1

    if category == "deeds" and ns.Deeds then
        local list, unlockedTotal, totalCount = ns.Deeds.GetProgressList(scope)
        local scopeLabel = scope == "account" and "Account" or "Character"
        if deedToastBtn then
            deedToastBtn:ClearAllPoints()
            deedToastBtn:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", 0, -y)
            if deedToastBtn._label then
                deedToastBtn._label:SetText(settings.showDeedToasts ~= false and "Toasts: On" or "Toasts: Off")
            end
            deedToastBtn:Show()
        end
        y, headerIdx = placeGroupHeader(
            y,
            string.format("Deeds & Milestones (%s) — %d / %d Unlocked", scopeLabel, unlockedTotal, totalCount),
            headerIdx
        )
        y = y + 4

        local barMaxW = math.max(60, contentW - 96)
        local shownDeeds = 0
        for i = 1, #list do
            local prog = list[i]
            local line = prog.line
            local hay = string.lower(line.name .. " " .. line.verb .. " " .. line.category)
            for j = 1, #line.tiers do
                hay = hay .. " " .. string.lower(line.tiers[j].title)
            end
            if query == "" or string.find(hay, query, 1, true) then
                shownDeeds = shownDeeds + 1
                local card = getOrCreateDeedCard(scrollChild, deedIdx)
                deedIdx = deedIdx + 1
                card:ClearAllPoints()
                card:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, -y)
                card:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", 0, -y)

                local accentColor = prog.highestTier
                    and (ns.Deeds.TIER_COLORS[prog.highestTier.tier] or POBUI.Theme.ACCENT)
                    or POBUI.Theme.BORDER_SUBTLE
                POBUI.Widgets.SetColor(card._accent, accentColor)

                local titleSuffix
                if prog.highestTier then
                    titleSuffix = string.format("|cffe6c27a%s|r (%s)", prog.highestTier.title, prog.highestTier.tierName)
                elseif prog.nextTier then
                    titleSuffix = string.format("|cff8f96a3Next: %s|r", prog.nextTier.title)
                else
                    titleSuffix = ""
                end
                card._title:SetText(string.format("%s  •  %s", line.name, titleSuffix))

                if prog.nextTier then
                    local curStr = ns.Catalog.FormatValue(prog.statDef.format, prog.value)
                    local tgtStr = ns.Catalog.FormatValue(prog.statDef.format, prog.nextTier.target)
                    card._right:SetText(string.format("%s / %s", curStr, tgtStr))
                else
                    card._right:SetText("|cffb86bffMAXED|r")
                end

                for j = 1, 4 do
                    local t = line.tiers[j]
                    local pip = card._pips[j]
                    if pip and t then
                        local earned = (prog.unlocks[t.id] ~= nil) or (prog.value >= t.target)
                        if earned then
                            POBUI.Widgets.SetColor(pip, ns.Deeds.TIER_COLORS[t.tier] or POBUI.Theme.ACCENT)
                        else
                            POBUI.Widgets.SetColor(pip, POBUI.Theme.CONTROL_BG)
                        end
                    end
                end

                local fillW = math.max(1, math.floor(barMaxW * prog.progressRatio + 0.5))
                if prog.progressRatio <= 0 then
                    card._barFill:Hide()
                else
                    card._barFill:SetWidth(fillW)
                    local fillColor = prog.nextTier
                        and (ns.Deeds.TIER_COLORS[prog.nextTier.tier] or POBUI.Theme.ACCENT)
                        or ns.Deeds.TIER_COLORS[4]
                    POBUI.Widgets.SetColor(card._barFill, fillColor)
                    card._barFill:Show()
                end

                card._tooltipTitle = line.name
                local tipLines = {}
                for j = 1, #line.tiers do
                    local t = line.tiers[j]
                    local targetStr = ns.Catalog.FormatValue(prog.statDef.format, t.target)
                    local rec = prog.unlocks[t.id]
                    local statusStr
                    if rec and rec.unlockedAt and rec.unlockedAt > 0 then
                        local ds = formatTimestamp(rec.unlockedAt)
                        statusStr = ds ~= "" and ("Unlocked " .. ds) or "Unlocked"
                    elseif prog.value >= t.target then
                        statusStr = "Unlocked"
                    else
                        statusStr = targetStr
                    end
                    tipLines[#tipLines + 1] = {
                        left = string.format("[%s] %s", t.tierName, t.title),
                        right = statusStr,
                    }
                end
                card._tooltipLines = tipLines

                y = y + DEED_H + 5
            end
        end

        if shownDeeds == 0 then
            y, rowIdx = placeRow(y, "No matching deeds found.", "", nil, rowIdx)
        end
    elseif category == "chronicle" then
        if penNoteBtn then
            penNoteBtn:ClearAllPoints()
            penNoteBtn:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", 0, -y)
            penNoteBtn:Show()
        end
        y, headerIdx = placeGroupHeader(y, "The Chronicle", headerIdx)
        y = y + 4

        local entries = ns.Store.GetChronicleForScope(scope)
        local shownCount = 0
        for i = 1, #entries do
            local e = entries[i]
            local kindLabel = CHRONICLE_KIND_LABELS[e.kind] or "Note"
            local hay = string.lower((e.text or "") .. " " .. (e.zone or "") .. " " .. kindLabel .. " " .. (e.charName or ""))
            if query == "" or string.find(hay, query, 1, true) then
                shownCount = shownCount + 1
                local box = getOrCreateFact(scrollChild, factIdx)
                factIdx = factIdx + 1
                box:ClearAllPoints()
                box:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, -y)
                box:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", 0, -y)
                local accentColor = CHRONICLE_KIND_COLORS[e.kind] or POBUI.Theme.ACCENT
                POBUI.Widgets.SetColor(box._accent, accentColor)

                local tsStr = formatTimestamp(e.ts)
                local prefix = tsStr ~= "" and ("|cff8f96a3" .. tsStr .. "|r  ") or ""
                if scope == "account" and e.charName then
                    prefix = prefix .. colorizeByClass(e.classFile, e.charName) .. " — "
                end
                box._text:SetText(prefix .. (e.text or ""))
                local textH = POBUI.Widgets.GetMeasuredHeight(box._text, 16)
                local boxH = math.max(28, textH + 14)
                box:SetHeight(boxH)
                y = y + boxH + 4
            end
        end

        if shownCount == 0 then
            local emptyMsg = query ~= ""
                and "No matching chronicle entries."
                or "No entries yet. Level up, defeat bosses, loot rare+ gear, enter dungeons, or click '+ Pen Note'!"
            local box = getOrCreateFact(scrollChild, factIdx)
            box:ClearAllPoints()
            box:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, -y)
            box:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", 0, -y)
            POBUI.Widgets.SetColor(box._accent, POBUI.Theme.ACCENT)
            box._text:SetText(emptyMsg)
            box:SetHeight(34)
            y = y + 38
        end
    elseif category == "roster" then
        local sortKey = settings.rosterSortKey or "time_tracked"
        local metricDef = ns.Catalog.STAT_BY_KEY[sortKey] or ns.Catalog.STAT_BY_KEY["time_tracked"]

        if rosterSortLabel then
            rosterSortLabel:ClearAllPoints()
            rosterSortLabel:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 2, -(y + 5))
            rosterSortLabel:Show()
        end
        if rosterSortBtn then
            rosterSortBtn:ClearAllPoints()
            rosterSortBtn:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 64, -y)
            if rosterSortBtn._label then
                rosterSortBtn._label:SetText(metricDef.label)
            end
            rosterSortBtn:Show()
        end
        y = y + 30

        y, headerIdx = placeGroupHeader(y, "Alts Leaderboard — " .. metricDef.label, headerIdx)

        local chars = ns.Store.GetAllCharacters()
        local ranked = {}
        for i = 1, #chars do
            local p = chars[i].profile
            local hay = string.lower((p.name or "") .. " " .. (p.realm or ""))
            if query == "" or string.find(hay, query, 1, true) then
                local val = ns.Store.GetStatValue(p.data, metricDef)
                ranked[#ranked + 1] = { profile = p, value = val }
            end
        end
        table.sort(ranked, function(a, b)
            if a.value ~= b.value then
                return a.value > b.value
            end
            return (a.profile.name or "") < (b.profile.name or "")
        end)

        if #ranked == 0 then
            y, rowIdx = placeRow(y, "No matching characters.", "", nil, rowIdx)
        else
            for i = 1, #ranked do
                local item = ranked[i]
                local p = item.profile
                local lvlStr = p.level and ("Lvl " .. tostring(p.level) .. " • ") or ""
                local displayLabel = string.format(
                    "#%d  %s  |cff8f96a3(%s%s)|r",
                    i,
                    colorizeByClass(p.classFile, p.name or "Unknown"),
                    lvlStr,
                    p.realm or "Unknown"
                )
                local valStr = ns.Catalog.FormatValue(metricDef.format, item.value)
                local row = getOrCreateRow(scrollChild, rowIdx)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, -y)
                row:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", 0, -y)
                local alt = (rowIdx % 2) == 0
                row._altBg = alt
                POBUI.Widgets.SetColor(row._bg, alt and POBUI.Theme.CONTROL_BG or POBUI.Theme.ROW_BG)
                row._label:SetText(displayLabel)
                row._value:SetText(valStr)
                row._tooltipTitle = string.format("%s-%s", p.name or "Unknown", p.realm or "Unknown")
                row._tooltipDesc = nil
                local c = p.data.counters
                local r = p.data.records
                row._tooltipLines = {
                    { left = "Time Tracked:", right = ns.Catalog.FormatDuration(c.time_tracked or 0) },
                    { left = "Total Jumps:", right = ns.Catalog.FormatCount(c.jumps_total or 0) },
                    { left = "Distance Traveled:", right = ns.Catalog.FormatDistance(c.distance_total or 0) },
                    { left = "Kills / Deaths:", right = string.format("%s / %s", ns.Catalog.FormatCount(c.kills_total or 0), ns.Catalog.FormatCount(c.deaths_total or 0)) },
                    { left = "Longest Kill Streak:", right = ns.Catalog.FormatCount(r.longest_kill_streak or 0) },
                    { left = "Quests Completed:", right = ns.Catalog.FormatCount(c.quests_completed or 0) },
                    { left = "Dungeons Entered:", right = ns.Catalog.FormatCount(c.dungeons_entered or 0) },
                    { left = "Peak Gold Held:", right = ns.Catalog.FormatMoney(r.peak_gold or 0) },
                }
                y = y + ROW_H + 2
                rowIdx = rowIdx + 1
            end
        end
    elseif query ~= "" then
        local matchesByCategory = {}
        local catOrder = {}
        for i = 1, #ns.Catalog.STATS do
            local stat = ns.Catalog.STATS[i]
            local hay = string.lower(stat.label .. " " .. stat.group .. " " .. (stat.description or ""))
            if string.find(hay, query, 1, true) then
                if not matchesByCategory[stat.category] then
                    matchesByCategory[stat.category] = {}
                    catOrder[#catOrder + 1] = stat.category
                end
                local list = matchesByCategory[stat.category]
                list[#list + 1] = stat
            end
        end

        if #catOrder == 0 then
            y, rowIdx = placeRow(y, "No matching stats found.", "", nil, rowIdx)
        else
            local catLabels = {}
            for i = 1, #ns.Catalog.CATEGORIES do
                catLabels[ns.Catalog.CATEGORIES[i].id] = ns.Catalog.CATEGORIES[i].label
            end
            for i = 1, #catOrder do
                local catId = catOrder[i]
                y, headerIdx = placeGroupHeader(y, catLabels[catId] or catId, headerIdx)
                local list = matchesByCategory[catId]
                for j = 1, #list do
                    local stat = list[j]
                    local val = ns.Store.GetStatValue(bucket, stat)
                    y, rowIdx = placeRow(y, stat.label, ns.Catalog.FormatValue(stat.format, val), stat.description, rowIdx)
                end
                y = y + 6
            end
        end
    elseif category == "highlights" then
        -- 3x2 KPI grid
        local cols = 3
        local cardW = math.floor((contentW - CARD_GAP * (cols - 1)) / cols)
        for i = 1, #HIGHLIGHT_KEYS do
            local stat = ns.Catalog.STAT_BY_KEY[HIGHLIGHT_KEYS[i]]
            if stat then
                local col = (i - 1) % cols
                local rowNum = math.floor((i - 1) / cols)
                local card = getOrCreateCard(scrollChild, cardIdx)
                cardIdx = cardIdx + 1
                card:ClearAllPoints()
                card:SetWidth(cardW)
                card:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", col * (cardW + CARD_GAP), -(y + rowNum * (CARD_H + CARD_GAP)))
                local val = ns.Store.GetStatValue(bucket, stat)
                card._value:SetText(ns.Catalog.FormatValue(stat.format, val))
                card._label:SetText(stat.label)
            end
        end
        y = y + 2 * (CARD_H + CARD_GAP) + 4

        -- Chronicle Notes (Fun Facts)
        y, headerIdx = placeGroupHeader(y, "Chronicle Notes", headerIdx)
        local facts = ns.Catalog.BuildFunFacts(bucket, scope)
        for i = 1, #facts do
            local box = getOrCreateFact(scrollChild, factIdx)
            factIdx = factIdx + 1
            box:ClearAllPoints()
            box:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, -y)
            box:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", 0, -y)
            POBUI.Widgets.SetColor(box._accent, POBUI.Theme.ACCENT)
            box._text:SetText(facts[i])
            local textH = POBUI.Widgets.GetMeasuredHeight(box._text, 16)
            local boxH = math.max(28, textH + 14)
            box:SetHeight(boxH)
            y = y + boxH + 4
        end

        y, headerIdx, rowIdx = renderTopMapSection(
            y, "Top Zones", ns.Catalog.GetTopEntries(bucket.zones, 5), "duration", headerIdx, rowIdx
        )
        y, headerIdx, rowIdx = renderTopMapSection(
            y, "Most-Cast Spells", ns.Catalog.GetTopEntries(bucket.spells, 5), "count", headerIdx, rowIdx
        )
    else
        local stats = ns.Catalog.GetStatsForCategory(category)
        local lastGroup = nil
        for i = 1, #stats do
            local stat = stats[i]
            if stat.group ~= lastGroup then
                if lastGroup ~= nil then
                    y = y + 6
                end
                y, headerIdx = placeGroupHeader(y, stat.group, headerIdx)
                lastGroup = stat.group
            end
            local val = ns.Store.GetStatValue(bucket, stat)
            y, rowIdx = placeRow(y, stat.label, ns.Catalog.FormatValue(stat.format, val), stat.description, rowIdx)
        end

        if category == "movement" then
            y, headerIdx, rowIdx = renderTopMapSection(
                y, "Top Emotes", ns.Catalog.GetTopEntries(bucket.emotes, 8), "count", headerIdx, rowIdx
            )
        elseif category == "combat" then
            y, headerIdx, rowIdx = renderTopMapSection(
                y, "Most-Cast Spells", ns.Catalog.GetTopEntries(bucket.spells, 10), "count", headerIdx, rowIdx
            )
        elseif category == "world" then
            y, headerIdx, rowIdx = renderDungeonTimeSection(
                y, bucket.dungeons, bucket.dungeonTime, 10, headerIdx, rowIdx
            )
            y, headerIdx, rowIdx = renderXpMapSection(
                y, "Top Dungeons by XP", ns.Catalog.GetTopEntries(bucket.dungeonXp, 10), headerIdx, rowIdx
            )
            y, headerIdx, rowIdx = renderTopMapSection(
                y, "Top Zones by Time", ns.Catalog.GetTopEntries(bucket.zones, 10), "duration", headerIdx, rowIdx
            )
            y, headerIdx, rowIdx = renderXpMapSection(
                y, "Top Zones by XP", ns.Catalog.GetTopEntries(bucket.xpByZone, 10), headerIdx, rowIdx
            )
            y, headerIdx, rowIdx = renderTopMapSection(
                y, "Leveling Splits", ns.Catalog.GetTopEntries(bucket.levelSplits, 10), "duration", headerIdx, rowIdx
            )
        end
    end

    POBUI.Widgets.ApplyScrollHeight(scrollFrame, scrollChild, updateScrollHeight, y + 10)
end

local function updateTabHighlights()
    local settings = ns.Store.GetSettings()
    local Theme = POBUI.Theme
    local W = POBUI.Widgets

    for id, btn in pairs(scopeButtons) do
        W.SetTabActive(btn, id == settings.activeScope)
    end

    local activeChapter = getChapterForCategory(settings.activeCategory)
    for id, btn in pairs(chapterButtons) do
        local active = (id == activeChapter)
        btn._isActive = active
        W.SetColor(btn._bg, active and Theme.TAB_ACTIVE or Theme.PANEL_BG)
        W.SetBorderColor(btn, active and Theme.BORDER_GOLD or Theme.BORDER_SUBTLE)
        if btn._accent then
            btn._accent:SetShown(active)
        end
    end

    for id, btn in pairs(sidebarButtons) do
        local active = (id == settings.activeCategory)
        btn._isActive = active
        W.SetColor(btn._bg, active and Theme.TAB_ACTIVE or Theme.ROW_BG)
        if btn._accent then
            btn._accent:SetShown(active)
        end
        if btn._label then
            local col = active and Theme.TEXT_GOLD or Theme.TEXT_PARCHMENT
            btn._label:SetTextColor(col[1], col[2], col[3])
        end
    end
end

function UI.Refresh()
    if not mainFrame then
        return
    end
    updateHeaderSummary()
    updateTabHighlights()
    renderContent()
end

function UI.Init()
    if mainFrame or not POBUI or not POBUI.Widgets or type(CreateFrame) ~= "function" then
        return
    end

    local W = POBUI.Widgets
    local Theme = POBUI.Theme

    mainFrame = W.CreateWowFrame(FRAME_NAME, UIParent, Theme.BORDER_GOLD)
    mainFrame:SetSize(FRAME_W, FRAME_H)
    mainFrame:SetFrameStrata("HIGH")
    mainFrame:SetMovable(true)
    mainFrame:SetClampedToScreen(true)
    if mainFrame.SetClampRectInsets then
        mainFrame:SetClampRectInsets(0, 38, 0, 0)
    end
    mainFrame:Hide()
    W.RegisterEscClosable(FRAME_NAME)

    local pos = ns.Store.GetSettings().windowPos
    if pos and pos.point then
        mainFrame:ClearAllPoints()
        mainFrame:SetPoint(pos.point, UIParent, pos.relativePoint or pos.point, pos.x or 0, pos.y or 0)
    else
        mainFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    end

    headerBar = W.CreateWindowHeader(mainFrame, {
        height = HEADER_H,
        title = "Scrivener",
        icon = "Interface\\AddOns\\Scrivener\\icon.tga",
        iconSize = 18,
        summary = true,
        movableTarget = mainFrame,
        onDragStop = function()
            if mainFrame then
                local point, _, relativePoint, x, y = mainFrame:GetPoint(1)
                if point then
                    ns.Store.GetSettings().windowPos = {
                        point = point,
                        relativePoint = relativePoint or point,
                        x = x or 0,
                        y = y or 0,
                    }
                end
            end
        end,
        onClose = function()
            UI.Hide()
        end,
    })

    -- Scope toolbar + Search box
    local toolbar = CreateFrame("Frame", nil, mainFrame)
    toolbar:SetHeight(TOOLBAR_H)
    toolbar:SetPoint("TOPLEFT", headerBar, "BOTTOMLEFT", 10, -6)
    toolbar:SetPoint("TOPRIGHT", headerBar, "BOTTOMRIGHT", -10, -6)

    local scopeX = 0
    for i = 1, #SCOPES do
        local sc = SCOPES[i]
        local btn = W.CreateTabButton(toolbar, sc.label, function()
            ns.Store.GetSettings().activeScope = sc.id
            UI.Refresh()
        end, { width = 82, height = 24 })
        btn:SetPoint("LEFT", toolbar, "LEFT", scopeX, 0)
        scopeButtons[sc.id] = btn
        scopeX = scopeX + 86
    end

    searchBox = W.CreateSearchBox(toolbar, "Filter stats...", function(text)
        searchQuery = text or ""
        renderContent()
    end, 0.1)
    searchBox:SetSize(210, 24)
    searchBox:SetPoint("RIGHT", toolbar, "RIGHT", 0, 0)

    -- Divider line below toolbar
    local divider = mainFrame:CreateTexture(nil, "ARTWORK")
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 0, -4)
    divider:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", 0, -4)
    W.SetColor(divider, Theme.DIVIDER)

    -- WoW Spellbook-style right-edge vertical icon tabs
    for i = 1, #CHAPTERS do
        local ch = CHAPTERS[i]
        ---@type POBUIStyledButton
        ---@diagnostic disable-next-line: assign-type-mismatch
        local btn = CreateFrame("Button", nil, mainFrame)
        btn:SetSize(38, 38)
        btn:SetPoint("TOPLEFT", mainFrame, "TOPRIGHT", -1, -(42 + (i - 1) * 44))
        W.StylePanel(btn, Theme.PANEL_BG, Theme.BORDER_SUBTLE)

        local accent = btn:CreateTexture(nil, "OVERLAY")
        accent:SetWidth(3)
        accent:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -1, -1)
        accent:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
        W.SetColor(accent, Theme.ACCENT)
        accent:Hide()
        btn._accent = accent

        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetSize(24, 24)
        icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
        icon:SetTexture(ch.icon)
        if ch.crop then
            icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        btn._icon = icon

        btn:SetScript("OnEnter", function(self)
            if not self._isActive then
                W.SetColor(self._bg, Theme.TAB_HOVER)
            end
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(ch.title, 1, 0.85, 0.35)
                GameTooltip:AddLine(ch.desc, 0.85, 0.88, 0.92, true)
                GameTooltip:Show()
            end
        end)
        btn:SetScript("OnLeave", function(self)
            W.SetColor(self._bg, self._isActive and Theme.TAB_ACTIVE or Theme.PANEL_BG)
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
        btn:SetScript("OnClick", function()
            if ch.id == "ledger" then
                ns.Store.GetSettings().activeCategory = lastLedgerCategory or "movement"
            else
                ns.Store.GetSettings().activeCategory = ch.id
            end
            if searchBox and searchQuery ~= "" then
                searchQuery = ""
                searchBox:Clear()
            end
            UI.Refresh()
        end)
        chapterButtons[ch.id] = btn
    end

    -- Left sidebar for Career Ledger stat categories
    local topInset = HEADER_H + TOOLBAR_H + 14
    local bottomInset = FOOTER_H + 10
    ledgerSidebar = CreateFrame("Frame", nil, mainFrame)
    ledgerSidebar:SetWidth(SIDEBAR_W)
    ledgerSidebar:SetPoint("TOPLEFT", mainFrame, "TOPLEFT", 12, -topInset)
    ledgerSidebar:SetPoint("BOTTOMLEFT", mainFrame, "BOTTOMLEFT", 12, bottomInset)
    W.StylePanel(ledgerSidebar, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    for i = 1, #LEDGER_CATEGORIES do
        local cat = LEDGER_CATEGORIES[i]
        ---@type POBUIStyledButton
        ---@diagnostic disable-next-line: assign-type-mismatch
        local sbtn = CreateFrame("Button", nil, ledgerSidebar)
        sbtn:SetHeight(28)
        sbtn:SetPoint("TOPLEFT", ledgerSidebar, "TOPLEFT", 4, -(6 + (i - 1) * 32))
        sbtn:SetPoint("TOPRIGHT", ledgerSidebar, "TOPRIGHT", -4, -(6 + (i - 1) * 32))

        local bg = sbtn:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(sbtn)
        W.SetColor(bg, Theme.ROW_BG)
        sbtn._bg = bg

        local accent = sbtn:CreateTexture(nil, "ARTWORK")
        accent:SetWidth(3)
        accent:SetPoint("TOPLEFT", sbtn, "TOPLEFT", 0, 0)
        accent:SetPoint("BOTTOMLEFT", sbtn, "BOTTOMLEFT", 0, 0)
        W.SetColor(accent, Theme.ACCENT)
        accent:Hide()
        sbtn._accent = accent

        local lbl = sbtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lbl:SetPoint("LEFT", sbtn, "LEFT", 10, 0)
        lbl:SetPoint("RIGHT", sbtn, "RIGHT", -6, 0)
        lbl:SetJustifyH("LEFT")
        lbl:SetText(cat.label)
        sbtn._label = lbl

        sbtn:SetScript("OnEnter", function(self)
            if not self._isActive then
                W.SetColor(self._bg, Theme.ROW_SIDEBAR_HOVER)
            end
        end)
        sbtn:SetScript("OnLeave", function(self)
            W.SetColor(self._bg, self._isActive and Theme.TAB_ACTIVE or Theme.ROW_BG)
        end)
        sbtn:SetScript("OnClick", function()
            lastLedgerCategory = cat.id
            ns.Store.GetSettings().activeCategory = cat.id
            UI.Refresh()
        end)
        sidebarButtons[cat.id] = sbtn
    end
    ledgerSidebar:Hide()

    -- Footer bar
    local footer = CreateFrame("Frame", nil, mainFrame)
    footer:SetHeight(FOOTER_H)
    footer:SetPoint("BOTTOMLEFT", mainFrame, "BOTTOMLEFT", 10, 6)
    footer:SetPoint("BOTTOMRIGHT", mainFrame, "BOTTOMRIGHT", -10, 6)

    local hint = footer:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("LEFT", footer, "LEFT", 2, 0)
    hint:SetText("/scriv help  •  Live tracking active")

    local resetBtn = W.CreateStyledButton(footer, "Reset Session", 106, 22, function()
        ns.Store.ResetSession()
        UI.Refresh()
        if ns.Commands then
            ns.Commands.Print("Session stats reset.")
        end
    end)
    resetBtn:SetPoint("RIGHT", footer, "RIGHT", 0, 0)

    local syncBtn = W.CreateStyledButton(footer, "Sync WoW", 88, 22, function()
        if ns.Commands then
            ns.Commands.Handle("seed")
        elseif ns.Seeder then
            ns.Seeder.SeedFromWoW(true)
            UI.Refresh()
        end
    end)
    syncBtn:SetPoint("RIGHT", resetBtn, "LEFT", -6, 0)
    if W.AttachTooltip then
        W.AttachTooltip(
            syncBtn,
            "Sync Lifetime Stats from WoW",
            "Safely imports completed quests, /played time, PvP Honorable Kills, and Blizzard Statistics into this character's lifetime totals without changing Session stats."
        )
    end

    -- Scrollable content pane
    scrollFrame, scrollChild, _, updateScrollHeight = W.CreateScrollPane(mainFrame, {
        left = 12,
        top = -topInset,
        right = -24,
        bottom = bottomInset,
        trackRight = -8,
        childWidth = FRAME_W - 40,
        wheelStep = 36,
    })

    if W.CreatePromptDialog then
        noteDialog = W.CreatePromptDialog({ name = "ScrivenerNoteDialog" })
    end

    penNoteBtn = W.CreateStyledButton(scrollChild, "+ Pen Note", 96, 20, function()
        if noteDialog then
            noteDialog.Show("Pen a Chronicle Note", "", "Record", function(text)
                local zone = type(GetRealZoneText) == "function" and GetRealZoneText() or nil
                if type(issecretvalue) == "function" and issecretvalue(zone) then
                    zone = nil
                end
                if ns.Store.AddChronicleEntry("note", text, zone) then
                    UI.Refresh()
                end
            end)
        end
    end)
    penNoteBtn:Hide()

    deedToastBtn = W.CreateStyledButton(scrollChild, "Toasts: On", 92, 20, function()
        local nextVal = not (ns.Store.GetSettings().showDeedToasts ~= false)
        ns.Store.GetSettings().showDeedToasts = nextVal
        UI.Refresh()
    end)
    deedToastBtn:Hide()

    rosterSortLabel = scrollChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rosterSortLabel:SetText("Rank by:")
    rosterSortLabel:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
    rosterSortLabel:Hide()

    rosterSortBtn = W.CreateDropdownButton(scrollChild, 190, function(self)
        local opts = {}
        for i = 1, #ns.Catalog.ROSTER_METRICS do
            local key = ns.Catalog.ROSTER_METRICS[i]
            local def = ns.Catalog.STAT_BY_KEY[key]
            if def then
                opts[#opts + 1] = { value = key, label = def.label }
            end
        end
        W.ShowSelectMenu("Rank Characters By", opts, ns.Store.GetSettings().rosterSortKey or "time_tracked", function(val)
            ns.Store.GetSettings().rosterSortKey = val
            UI.Refresh()
        end, { anchor = self })
    end, { height = 22, label = "Time Tracked" })
    rosterSortBtn:Hide()

    UI.Refresh()
end

function UI.Show()
    if not mainFrame then
        UI.Init()
    end
    if mainFrame then
        UI.Refresh()
        mainFrame:Show()
    end
end

function UI.Hide()
    if mainFrame then
        mainFrame:Hide()
    end
end

function UI.Toggle()
    if UI.IsShown() then
        UI.Hide()
    else
        UI.Show()
    end
end

---@return boolean
function UI.IsShown()
    return mainFrame ~= nil and mainFrame:IsShown() == true
end

---@return Frame?
function UI.GetFrame()
    return mainFrame
end
