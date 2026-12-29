---@type string, ScrivenerNS
local _, ns = ...

---@type ScrivenerUIModule
---@diagnostic disable-next-line: missing-fields
local UI = {}
ns.UI = UI

local FRAME_NAME = "ScrivenerMainFrame"
local FRAME_W = 580
local FRAME_H = 500
local HEADER_H = 34
local TOOLBAR_H = 34
local CATBAR_H = 28
local FOOTER_H = 32
local ROW_H = 24
local CARD_H = 56
local CARD_GAP = 8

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
---@type table<string, POBUITabButton>
local categoryButtons = {}
---@type POBUISearchBox?
local searchBox = nil
---@type ScrollFrame?
local scrollFrame = nil
---@type Frame?
local scrollChild = nil
---@type (fun(contentHeight: number): number)?
local updateScrollHeight = nil

---@class ScrivenerCardFrame: Frame
---@field _value FontString
---@field _label FontString

---@class ScrivenerFactFrame: Frame
---@field _text FontString

---@class ScrivenerRowFrame: Frame
---@field _bg Texture
---@field _label FontString
---@field _value FontString
---@field _altBg? boolean
---@field _tooltipTitle? string
---@field _tooltipDesc? string

local searchQuery = ""
---@type ScrivenerRowFrame[]
local rowPool = {}
---@type POBUIGroupHeaderFrame[]
local headerPool = {}
---@type ScrivenerCardFrame[]
local cardPool = {}
---@type ScrivenerFactFrame[]
local factPool = {}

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
    return y + ROW_H + 2, rowIdx + 1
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

local function updateHeaderSummary()
    if not headerBar or not headerBar._summary then
        return
    end
    local settings = ns.Store.GetSettings()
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

local function renderContent()
    if not scrollChild or not scrollFrame or not updateScrollHeight then
        return
    end

    hideAllPool(rowPool)
    hideAllPool(headerPool)
    hideAllPool(cardPool)
    hideAllPool(factPool)

    local settings = ns.Store.GetSettings()
    local scope = settings.activeScope
    local category = settings.activeCategory
    local bucket = ns.Store.GetBucketForScope(scope)

    local contentW = POBUI.Widgets.GetMeasuredWidth(scrollChild, FRAME_W - 44)
    local y = 4
    local rowIdx = 1
    local headerIdx = 1
    local cardIdx = 1
    local factIdx = 1

    local query = string.lower(string.gsub(searchQuery or "", "^%s*(.-)%s*$", "%1"))

    if query ~= "" then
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
    for id, btn in pairs(scopeButtons) do
        POBUI.Widgets.SetTabActive(btn, id == settings.activeScope)
    end
    for id, btn in pairs(categoryButtons) do
        POBUI.Widgets.SetTabActive(btn, id == settings.activeCategory)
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

    -- Category tab bar
    local catBar = CreateFrame("Frame", nil, mainFrame)
    catBar:SetHeight(CATBAR_H)
    catBar:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 0, -4)
    catBar:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", 0, -4)

    local catWidths = {
        highlights = 86,
        movement = 128,
        combat = 122,
        economy = 112,
        world = 104,
    }
    local catX = 0
    for i = 1, #ns.Catalog.CATEGORIES do
        local cat = ns.Catalog.CATEGORIES[i]
        local w = catWidths[cat.id] or 104
        local btn = W.CreateTabButton(catBar, cat.label, function()
            ns.Store.GetSettings().activeCategory = cat.id
            if searchBox and searchQuery ~= "" then
                searchQuery = ""
                searchBox:Clear()
            end
            UI.Refresh()
        end, { width = w, height = 24 })
        btn:SetPoint("LEFT", catBar, "LEFT", catX, 0)
        categoryButtons[cat.id] = btn
        catX = catX + w + 2
    end

    -- Divider line below category tabs
    local divider = mainFrame:CreateTexture(nil, "ARTWORK")
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", catBar, "BOTTOMLEFT", 0, -2)
    divider:SetPoint("TOPRIGHT", catBar, "BOTTOMRIGHT", 0, -2)
    W.SetColor(divider, Theme.DIVIDER)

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

    -- Scrollable content pane
    local topInset = HEADER_H + TOOLBAR_H + CATBAR_H + 18
    local bottomInset = FOOTER_H + 10
    scrollFrame, scrollChild, _, updateScrollHeight = W.CreateScrollPane(mainFrame, {
        left = 12,
        top = -topInset,
        right = -24,
        bottom = bottomInset,
        trackRight = -8,
        childWidth = FRAME_W - 40,
        wheelStep = 36,
    })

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
