---@type string, SquawkerNS
local _, ns = ...

local Theme = ns.Theme
local Util = ns.Util
local Actions = ns.Actions
local Widgets = ns.Widgets

ns.UI = ns.UI or {}
local UI = ns.UI

---@class SquawkerGuildBankTab
local GuildBankTab = {}
UI.GuildBankTab = GuildBankTab

local ROW_HEIGHT = 28
local LOG_ROW_HEIGHT = 24
local MAX_TABS = 8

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

local ui = {
    container = nil,
    mainFrame = nil,
    statusBar = nil,
    moneyText = nil,
    syncText = nil,
    vaultModeBtn = nil,
    logsModeBtn = nil,
    tabStrip = nil,
    tabButtons = {},
    allTabBtn = nil,
    searchRow = nil,
    searchBox = nil,
    logFilterRow = nil,
    moneyLogBtn = nil,
    itemLogBtn = nil,
    listPanel = nil,
    scrollFrame = nil,
    scrollChild = nil,
    scrollTrack = nil,
    emptyText = nil,
    itemRowPool = {},
    logRowPool = {},
}

local state = {
    mode = "vault", -- "vault" | "logs"
    logKind = "money", -- "money" | "items"
    selectedTab = 0, -- 0 = All, 1..8 = specific tab
    searchQuery = "",
    lastContentHeight = 1,
    tabMeta = {},
}

---@param updatedAt? integer
---@return string
local function formatSyncAge(updatedAt)
    if type(updatedAt) ~= "number" or updatedAt <= 0 then
        return "unknown"
    end
    local now = time and time() or 0
    if now <= 0 or updatedAt > now then
        return "just now"
    end
    local diff = now - updatedAt
    if diff < 60 then
        return "just now"
    elseif diff < 3600 then
        return string.format("%dm ago", math.floor(diff / 60))
    elseif diff < 86400 then
        return string.format("%dh ago", math.floor(diff / 3600))
    end
    return string.format("%dd ago", math.floor(diff / 86400))
end

local function refreshParent()
    if UI.SocialView and UI.SocialView.Refresh then
        UI.SocialView.Refresh()
    end
end

local function getMaxScroll()
    if not ui.scrollFrame then
        return 0
    end
    local viewH = ui.scrollFrame:GetHeight() or 1
    return math.max(0, state.lastContentHeight - viewH)
end

local function updateScrollbar()
    if not ui.scrollFrame or not ui.scrollTrack then
        return
    end
    local viewH = math.max(1, ui.scrollFrame:GetHeight() or 1)
    local cur = ui.scrollFrame:GetVerticalScroll() or 0
    Widgets.UpdateScrollbar(ui.scrollTrack, viewH, state.lastContentHeight, cur)
end

local function hidePools()
    for i = 1, #ui.itemRowPool do
        ui.itemRowPool[i]._item = nil
        ui.itemRowPool[i]:Hide()
    end
    for i = 1, #ui.logRowPool do
        ui.logRowPool[i]._link = nil
        ui.logRowPool[i]:Hide()
    end
end

---@param idx integer
local function getOrCreateItemRow(idx)
    local row = ui.itemRowPool[idx]
    if row then
        return row
    end
    row = CreateFrame("Button", nil, ui.scrollChild)
    row:SetHeight(ROW_HEIGHT)
    row:RegisterForClicks("LeftButtonUp")

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    row._bg = bg

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("LEFT", row, "LEFT", 6, 0)
    row._icon = icon

    local countText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countText:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    countText:SetJustifyH("RIGHT")
    row._countText = countText

    local tabText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tabText:SetPoint("RIGHT", countText, "LEFT", -8, 0)
    tabText:SetJustifyH("RIGHT")
    row._tabText = tabText

    local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    nameText:SetPoint("RIGHT", tabText, "LEFT", -6, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    row._nameText = nameText

    row:SetScript("OnEnter", function(self)
        Widgets.SetColor(self._bg, Theme.CONTROL_HOVER)
        if GameTooltip and self._item then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if self._item.link then
                pcall(GameTooltip.SetHyperlink, GameTooltip, self._item.link)
            else
                GameTooltip:AddLine(self._item.name or "Item", 1, 1, 1)
            end
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function(self)
        local alt = self._altRow
        self._bg:SetColorTexture(alt and 0.11 or 0.08, alt and 0.09 or 0.07, alt and 0.07 or 0.05, 0.55)
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    row:SetScript("OnClick", function(self)
        if self._item and self._item.link and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
            pcall(ChatEdit_InsertLink, self._item.link)
        end
    end)

    ui.itemRowPool[idx] = row
    return row
end

---@param idx integer
local function getOrCreateLogRow(idx)
    local row = ui.logRowPool[idx]
    if row then
        return row
    end
    row = CreateFrame("Frame", nil, ui.scrollChild)
    row:SetHeight(LOG_ROW_HEIGHT)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    row._bg = bg

    local ageText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ageText:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    ageText:SetJustifyH("RIGHT")
    row._ageText = ageText

    local descText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    descText:SetPoint("LEFT", row, "LEFT", 8, 0)
    descText:SetPoint("RIGHT", ageText, "LEFT", -8, 0)
    descText:SetJustifyH("LEFT")
    descText:SetWordWrap(false)
    row._descText = descText

    ui.logRowPool[idx] = row
    return row
end

---@param mode "vault"|"logs"
function GuildBankTab.SetMode(mode)
    if mode ~= "vault" and mode ~= "logs" then
        mode = "vault"
    end
    state.mode = mode
    if ui.scrollFrame then
        ui.scrollFrame:SetVerticalScroll(0)
    end
    refreshParent()
end

---@return "vault"|"logs"
function GuildBankTab.GetMode()
    return state.mode
end

---@param tabIdx integer
function GuildBankTab.SelectBankTab(tabIdx)
    state.selectedTab = tabIdx or 0
    if ui.scrollFrame then
        ui.scrollFrame:SetVerticalScroll(0)
    end
    refreshParent()
end

local function updateLayoutAnchors(hasSnapshot)
    if not ui.listPanel then
        return
    end
    local isVault = (state.mode == "vault")
    local isLogs = (state.mode == "logs")

    if ui.statusBar then ui.statusBar:SetShown(hasSnapshot) end
    if ui.logFilterRow then ui.logFilterRow:SetShown(hasSnapshot and isLogs) end
    if ui.tabStrip then
        ui.tabStrip:SetShown(hasSnapshot and (isVault or (isLogs and state.logKind == "items")))
        ui.tabStrip:ClearAllPoints()
        if isLogs and ui.logFilterRow then
            ui.tabStrip:SetPoint("TOPLEFT", ui.logFilterRow, "BOTTOMLEFT", 0, -4)
            ui.tabStrip:SetPoint("TOPRIGHT", ui.logFilterRow, "BOTTOMRIGHT", 0, -4)
        elseif ui.statusBar then
            ui.tabStrip:SetPoint("TOPLEFT", ui.statusBar, "BOTTOMLEFT", 0, -4)
            ui.tabStrip:SetPoint("TOPRIGHT", ui.statusBar, "BOTTOMRIGHT", 0, -4)
        end
    end
    if ui.searchRow then ui.searchRow:SetShown(hasSnapshot and isVault) end

    ui.listPanel:ClearAllPoints()
    if not hasSnapshot then
        ui.listPanel:SetPoint("TOPLEFT", ui.container, "TOPLEFT", 0, 0)
    elseif isVault and ui.searchRow then
        ui.listPanel:SetPoint("TOPLEFT", ui.searchRow, "BOTTOMLEFT", 0, -5)
    elseif isLogs and state.logKind == "items" and ui.tabStrip then
        ui.listPanel:SetPoint("TOPLEFT", ui.tabStrip, "BOTTOMLEFT", 0, -5)
    elseif isLogs and ui.logFilterRow then
        ui.listPanel:SetPoint("TOPLEFT", ui.logFilterRow, "BOTTOMLEFT", 0, -5)
    else
        ui.listPanel:SetPoint("TOPLEFT", ui.statusBar, "BOTTOMLEFT", 0, -5)
    end
    ui.listPanel:SetPoint("BOTTOMRIGHT", ui.container, "BOTTOMRIGHT", 0, 0)
end

---@param _guildRoster? SquawkerGuildRosterSnapshot
---@return string footerText, string hintText
function GuildBankTab.Refresh(_guildRoster)
    if not ui.container then
        return "Guild Bank", ""
    end

    hidePools()

    if Actions.IsGuildBankAvailable and not Actions.IsGuildBankAvailable() then
        updateLayoutAnchors(false)
        ui.emptyText:SetText("Guild Bank is not enabled on this server.")
        ui.emptyText:Show()
        state.lastContentHeight = 1
        ui.scrollChild:SetHeight(1)
        updateScrollbar()
        return "Guild Bank unavailable", ""
    end

    local snap = Actions.GetGuildBankData and Actions.GetGuildBankData() or nil
    if not snap then
        updateLayoutAnchors(false)
        ui.emptyText:SetText("No Guild Bank snapshot cached yet.\nVisit a Guild Bank vault to automatically sync items, gold, and logs.")
        ui.emptyText:Show()
        state.lastContentHeight = 1
        ui.scrollChild:SetHeight(1)
        updateScrollbar()
        return "Guild Bank · Not yet synced", "Open a Guild Bank vault in-game to sync"
    end

    updateLayoutAnchors(true)

    -- Status bar
    if ui.moneyText then
        local moneyStr = Actions.FormatGuildMoney and Actions.FormatGuildMoney(snap.money) or "0c"
        ui.moneyText:SetText("|cffd4c7a8Gold:|r " .. moneyStr)
    end
    if ui.syncText then
        if snap.isLive then
            ui.syncText:SetText("|cff40e87aLive · At Vault|r")
        elseif type(snap.syncedBy) == "string" and snap.syncedBy ~= "" then
            ui.syncText:SetText("|cff9c8f78Synced " .. formatSyncAge(snap.updatedAt) .. " via " .. snap.syncedBy .. "|r")
        else
            ui.syncText:SetText("|cff9c8f78Synced " .. formatSyncAge(snap.updatedAt) .. "|r")
        end
    end

    Widgets.SetTabActive(ui.vaultModeBtn, state.mode == "vault", "Vault")
    Widgets.SetTabActive(ui.logsModeBtn, state.mode == "logs", "Logs")

    -- Bank tab buttons
    local tabs = snap.tabs or {}
    if state.selectedTab > #tabs then
        state.selectedTab = 0
    end
    if state.mode == "logs" and state.logKind == "items" and state.selectedTab == 0 and #tabs > 0 then
        state.selectedTab = 1
    end

    if ui.allTabBtn then
        ui.allTabBtn:SetShown(state.mode == "vault")
        Widgets.SetTabActive(ui.allTabBtn, state.selectedTab == 0, "All")
    end

    local function layoutBankTabButtons()
        if not ui.tabStrip then
            return
        end
        local stripW = Widgets.GetMeasuredWidth(ui.tabStrip, 360)
        local visibleTabs = {}
        if ui.allTabBtn and ui.allTabBtn:IsShown() then
            table.insert(visibleTabs, { btn = ui.allTabBtn, baseW = 36, tabIndex = 0 })
        end
        for i = 1, MAX_TABS do
            local btn = ui.tabButtons[i]
            if btn and btn:IsShown() then
                table.insert(visibleTabs, { btn = btn, baseW = 62, tabIndex = i })
            end
        end
        local n = #visibleTabs
        if n == 0 then
            return
        end
        local gap = (stripW < 300 and n > 6) and 2 or 3
        local availW = math.max(n, stripW - ((n - 1) * gap))
        local totalBase = 0
        for i = 1, n do
            totalBase = totalBase + visibleTabs[i].baseW
        end
        local scale = math.min(1, availW / math.max(1, totalBase))
        local widths = {}
        local usedW = 0
        for i = 1, n do
            local w = math.max(1, math.floor(visibleTabs[i].baseW * scale))
            widths[i] = w
            usedW = usedW + w
        end
        -- Distribute any remaining fractional pixels within the budget (up to baseW)
        local extra = math.min(availW - usedW, totalBase - usedW)
        local idx = 1
        while extra > 0 and idx <= n do
            if widths[idx] < visibleTabs[idx].baseW then
                widths[idx] = widths[idx] + 1
                extra = extra - 1
            end
            idx = idx + 1
        end
        local prev = nil
        for i = 1, n do
            local entry = visibleTabs[i]
            local w = widths[i]
            entry.btn:SetWidth(w)
            entry.btn:ClearAllPoints()
            if prev then
                entry.btn:SetPoint("LEFT", prev, "RIGHT", gap, 0)
            else
                entry.btn:SetPoint("LEFT", ui.tabStrip, "LEFT", 0, 0)
            end
            if entry.tabIndex > 0 and entry.btn._label then
                local meta = state.tabMeta[entry.tabIndex]
                local fullName = (meta and meta.name) or ("Tab " .. tostring(entry.tabIndex))
                local label
                if w < 34 then
                    label = "T" .. tostring(entry.tabIndex)
                elseif #fullName > 9 then
                    label = fullName:sub(1, 8) .. "."
                else
                    label = fullName
                end
                entry.btn._label:SetText(label)
            end
            prev = entry.btn
        end
    end
    ui.layoutBankTabButtons = layoutBankTabButtons

    for i = 1, MAX_TABS do
        local btn = ui.tabButtons[i]
        local t = tabs[i]
        if btn then
            if t then
                local label = t.name
                if #label > 9 then
                    label = label:sub(1, 8) .. "."
                end
                Widgets.SetTabActive(btn, state.selectedTab == i, label)
                state.tabMeta[i] = {
                    name = t.name,
                    itemCount = t.items and #t.items or 0,
                    canView = t.canView,
                }
                btn:Show()
            else
                btn:Hide()
            end
        end
    end
    layoutBankTabButtons()

    local contentW = math.max(180, Widgets.GetMeasuredWidth(ui.scrollFrame, 360) - 4)
    ui.scrollChild:SetWidth(contentW)
    local yOffset = 0

    if state.mode == "vault" then
        local needle = Util.Trim(state.searchQuery):lower()
        ---@type { item: SquawkerGuildBankItem, tabName: string, tabIndex: integer }[]
        local matched = {}

        local startTab = (state.selectedTab == 0 or needle ~= "") and 1 or state.selectedTab
        local endTab = (state.selectedTab == 0 or needle ~= "") and #tabs or state.selectedTab

        for ti = startTab, endTab do
            local t = tabs[ti]
            if t and t.canView and t.items then
                for j = 1, #t.items do
                    local it = t.items[j]
                    if needle == "" or (it.name and it.name:lower():find(needle, 1, true)) then
                        table.insert(matched, {
                            item = it,
                            tabName = t.name,
                            tabIndex = ti,
                        })
                    end
                end
            end
        end

        table.sort(matched, function(a, b)
            local qa = a.item.quality or 1
            local qb = b.item.quality or 1
            if qa ~= qb then
                return qa > qb
            end
            return (a.item.name or ""):lower() < (b.item.name or ""):lower()
        end)

        for i = 1, #matched do
            local m = matched[i]
            local it = m.item
            local row = getOrCreateItemRow(i)
            row._item = it
            row._altRow = (i % 2 == 0)
            row._bg:SetColorTexture(row._altRow and 0.11 or 0.08, row._altRow and 0.09 or 0.07, row._altRow and 0.07 or 0.05, 0.55)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", ui.scrollChild, "TOPLEFT", 0, -yOffset)
            row:SetWidth(contentW)

            if it.icon then
                row._icon:SetTexture(it.icon)
                row._icon:Show()
            else
                row._icon:Hide()
            end
            local hex = QUALITY_HEX[it.quality or 1] or "ffffff"
            row._nameText:SetText("|cff" .. hex .. (it.name or "Item") .. "|r")
            row._countText:SetText((it.count and it.count > 1) and ("x" .. tostring(it.count)) or "")
            row._tabText:SetText((state.selectedTab == 0 or needle ~= "") and ("|cff8c96a6" .. m.tabName .. "|r") or "")
            row:Show()
            yOffset = yOffset + ROW_HEIGHT
        end

        if #matched == 0 then
            local msg
            if needle ~= "" then
                msg = "No guild bank items match '" .. Util.Trim(state.searchQuery) .. "'."
            elseif state.selectedTab > 0 and tabs[state.selectedTab] and not tabs[state.selectedTab].canView then
                msg = "You do not have permission to view this tab."
            else
                msg = "No items in this guild bank view."
            end
            ui.emptyText:SetText(msg)
            ui.emptyText:Show()
        else
            ui.emptyText:Hide()
        end

        state.lastContentHeight = math.max(1, yOffset)
        ui.scrollChild:SetHeight(state.lastContentHeight)
        local maxScroll = getMaxScroll()
        if (ui.scrollFrame:GetVerticalScroll() or 0) > maxScroll then
            ui.scrollFrame:SetVerticalScroll(maxScroll)
        end
        updateScrollbar()

        return string.format("%d item stack%s · %d tab%s", #matched, #matched == 1 and "" or "s", #tabs, #tabs == 1 and "" or "s"),
            "Hover for tooltip · Shift-click to link"
    end

    -- Logs mode
    Widgets.SetTabActive(ui.moneyLogBtn, state.logKind == "money", "Money Log")
    Widgets.SetTabActive(ui.itemLogBtn, state.logKind == "items", "Item Log")

    local rowCount = 0
    if state.logKind == "money" then
        local mLog = snap.moneyLog or {}
        for i = 1, #mLog do
            local entry = mLog[i]
            rowCount = rowCount + 1
            local row = getOrCreateLogRow(rowCount)
            local alt = (rowCount % 2 == 0)
            row._bg:SetColorTexture(alt and 0.11 or 0.08, alt and 0.09 or 0.07, alt and 0.07 or 0.05, 0.55)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", ui.scrollChild, "TOPLEFT", 0, -yOffset)
            row:SetWidth(contentW)

            local actor = entry.playerName or "Unknown"
            local moneyStr = Actions.FormatGuildMoney and Actions.FormatGuildMoney(entry.amount) or "0c"
            local verb
            if entry.kind == "deposit" then
                verb = "|cff40e87adeposited|r " .. moneyStr
            elseif entry.kind == "withdraw" then
                verb = "|cfff05454withdrew|r " .. moneyStr
            elseif entry.kind == "repair" then
                verb = "|cfff0b840repaired for|r " .. moneyStr
            elseif entry.kind == "withdrawForTab" then
                verb = "|cfff0b840bought tab for|r " .. moneyStr
            else
                verb = tostring(entry.kind) .. " " .. moneyStr
            end
            row._descText:SetText("|cffffd100" .. actor .. "|r " .. verb)
            row._ageText:SetText(entry.ageText or "")
            row:Show()
            yOffset = yOffset + LOG_ROW_HEIGHT
        end
    else
        local tabIdx = (state.selectedTab > 0) and state.selectedTab or 1
        local selectedTabObj = tabs[tabIdx]
        local tLog = (selectedTabObj and selectedTabObj.canView and snap.itemLogs and snap.itemLogs[tabIdx]) or {}
        for i = 1, #tLog do
            local entry = tLog[i]
            rowCount = rowCount + 1
            local row = getOrCreateLogRow(rowCount)
            local alt = (rowCount % 2 == 0)
            row._bg:SetColorTexture(alt and 0.11 or 0.08, alt and 0.09 or 0.07, alt and 0.07 or 0.05, 0.55)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", ui.scrollChild, "TOPLEFT", 0, -yOffset)
            row:SetWidth(contentW)

            local actor = entry.playerName or "Unknown"
            local itemStr = entry.itemLink or "an item"
            local qty = (entry.count and entry.count > 1) and (" x" .. tostring(entry.count)) or ""
            local verb
            if entry.kind == "deposit" then
                verb = "|cff40e87adeposited|r " .. itemStr .. qty
            elseif entry.kind == "withdraw" then
                verb = "|cfff05454withdrew|r " .. itemStr .. qty
            elseif entry.kind == "move" then
                verb = "|cff9c8f78moved|r " .. itemStr .. qty
            else
                verb = tostring(entry.kind) .. " " .. itemStr .. qty
            end
            row._descText:SetText("|cffffd100" .. actor .. "|r " .. verb)
            row._ageText:SetText(entry.ageText or "")
            row:Show()
            yOffset = yOffset + LOG_ROW_HEIGHT
        end
    end

    if rowCount == 0 then
        ui.emptyText:SetText("No recent transactions recorded.")
        ui.emptyText:Show()
    else
        ui.emptyText:Hide()
    end

    state.lastContentHeight = math.max(1, yOffset)
    ui.scrollChild:SetHeight(state.lastContentHeight)
    local maxScroll = getMaxScroll()
    if (ui.scrollFrame:GetVerticalScroll() or 0) > maxScroll then
        ui.scrollFrame:SetVerticalScroll(maxScroll)
    end
    updateScrollbar()

    return string.format("%d log entr%s", rowCount, rowCount == 1 and "y" or "ies"),
        snap.isLive and "Live vault data" or "Snapshot from last vault visit"
end

function GuildBankTab.OnActivate()
    if ns.GuildBankSync and ns.GuildBankSync.RequestCatchup then
        ns.GuildBankSync.RequestCatchup()
    end
end

function GuildBankTab.OnDeactivate()
    if ui.searchBox and ui.searchBox.editBox then
        ui.searchBox.editBox:ClearFocus()
    end
end

function GuildBankTab.OnSizeChanged()
    if not ui.container or not ui.container:IsShown() or not ui.scrollFrame or not ui.scrollChild then
        return
    end
    if ui.layoutBankTabButtons then
        ui.layoutBankTabButtons()
    end
    local contentW = math.max(180, Widgets.GetMeasuredWidth(ui.scrollFrame, 360) - 4)
    ui.scrollChild:SetWidth(contentW)
    for i = 1, #ui.itemRowPool do
        if ui.itemRowPool[i]:IsShown() then
            ui.itemRowPool[i]:SetWidth(contentW)
        end
    end
    for i = 1, #ui.logRowPool do
        if ui.logRowPool[i]:IsShown() then
            ui.logRowPool[i]:SetWidth(contentW)
        end
    end
    local maxScroll = getMaxScroll()
    if (ui.scrollFrame:GetVerticalScroll() or 0) > maxScroll then
        ui.scrollFrame:SetVerticalScroll(maxScroll)
    end
    updateScrollbar()
end

---@param container Frame
---@param mainFrame Frame
function GuildBankTab.Mount(container, mainFrame)
    if ui.container then
        return
    end
    ui.container = container
    ui.mainFrame = mainFrame

    -- Status bar: Gold + Sync badge + Vault/Logs toggle
    local statusBar = CreateFrame("Frame", nil, container)
    statusBar:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)
    statusBar:SetPoint("TOPRIGHT", container, "TOPRIGHT", 0, 0)
    statusBar:SetHeight(24)
    ui.statusBar = statusBar

    local logsModeBtn = Widgets.CreateTabButton(statusBar, "Logs", function()
        GuildBankTab.SetMode("logs")
    end, { width = 52, height = 20 })
    logsModeBtn:SetPoint("RIGHT", statusBar, "RIGHT", 0, 0)
    ui.logsModeBtn = logsModeBtn

    local vaultModeBtn = Widgets.CreateTabButton(statusBar, "Vault", function()
        GuildBankTab.SetMode("vault")
    end, { width = 54, height = 20 })
    vaultModeBtn:SetPoint("RIGHT", logsModeBtn, "LEFT", -3, 0)
    ui.vaultModeBtn = vaultModeBtn

    local moneyText = statusBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    moneyText:SetPoint("LEFT", statusBar, "LEFT", 2, 0)
    moneyText:SetJustifyH("LEFT")
    ui.moneyText = moneyText

    local syncText = statusBar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    syncText:SetPoint("LEFT", moneyText, "RIGHT", 10, 0)
    syncText:SetPoint("RIGHT", vaultModeBtn, "LEFT", -6, 0)
    syncText:SetJustifyH("LEFT")
    syncText:SetWordWrap(false)
    ui.syncText = syncText

    -- Log filter row (shown in Logs mode)
    local logFilterRow = CreateFrame("Frame", nil, container)
    logFilterRow:SetPoint("TOPLEFT", statusBar, "BOTTOMLEFT", 0, -4)
    logFilterRow:SetPoint("TOPRIGHT", statusBar, "BOTTOMRIGHT", 0, -4)
    logFilterRow:SetHeight(22)
    logFilterRow:Hide()
    ui.logFilterRow = logFilterRow

    local moneyLogBtn = Widgets.CreateTabButton(logFilterRow, "Money Log", function()
        state.logKind = "money"
        refreshParent()
    end, { width = 84, height = 20 })
    moneyLogBtn:SetPoint("LEFT", logFilterRow, "LEFT", 0, 0)
    ui.moneyLogBtn = moneyLogBtn

    local itemLogBtn = Widgets.CreateTabButton(logFilterRow, "Item Log", function()
        state.logKind = "items"
        refreshParent()
    end, { width = 76, height = 20 })
    itemLogBtn:SetPoint("LEFT", moneyLogBtn, "RIGHT", 4, 0)
    ui.itemLogBtn = itemLogBtn

    -- Bank tab strip
    local tabStrip = CreateFrame("Frame", nil, container)
    tabStrip:SetPoint("TOPLEFT", statusBar, "BOTTOMLEFT", 0, -4)
    tabStrip:SetPoint("TOPRIGHT", statusBar, "BOTTOMRIGHT", 0, -4)
    tabStrip:SetHeight(22)
    ui.tabStrip = tabStrip

    local allTabBtn = Widgets.CreateTabButton(tabStrip, "All", function()
        GuildBankTab.SelectBankTab(0)
    end, { width = 36, height = 20 })
    allTabBtn:SetPoint("LEFT", tabStrip, "LEFT", 0, 0)
    ui.allTabBtn = allTabBtn

    for i = 1, MAX_TABS do
        local idx = i
        local btn = Widgets.CreateTabButton(tabStrip, "T" .. tostring(i), function()
            GuildBankTab.SelectBankTab(idx)
        end, { width = 62, height = 20 })
        btn:Hide()
        Widgets.AttachTooltip(btn, function()
            local meta = state.tabMeta[idx]
            return (meta and meta.name) or ("Tab " .. tostring(idx))
        end, function()
            local meta = state.tabMeta[idx]
            if meta and meta.canView == false then
                return "No view permission"
            end
            return string.format("%d item stacks cached", (meta and meta.itemCount) or 0)
        end)
        ui.tabButtons[i] = btn
    end

    -- Search row (Vault mode)
    local searchRow = CreateFrame("Frame", nil, container)
    searchRow:SetPoint("TOPLEFT", tabStrip, "BOTTOMLEFT", 0, -4)
    searchRow:SetPoint("TOPRIGHT", tabStrip, "BOTTOMRIGHT", 0, -4)
    searchRow:SetHeight(24)
    ui.searchRow = searchRow

    ui.searchBox = Widgets.CreateSearchBox(searchRow, "Search guild bank items...", function(text)
        state.searchQuery = text or ""
        refreshParent()
    end)
    ui.searchBox:SetAllPoints(searchRow)

    -- List panel + scroll frame
    local listPanel = CreateFrame("Frame", nil, container)
    Widgets.StylePanel(listPanel, Theme.PANEL_BG, Theme.BORDER_SUBTLE)
    ui.listPanel = listPanel

    local scrollFrame = CreateFrame("ScrollFrame", nil, listPanel)
    scrollFrame:SetPoint("TOPLEFT", listPanel, "TOPLEFT", 4, -4)
    scrollFrame:SetPoint("BOTTOMRIGHT", listPanel, "BOTTOMRIGHT", -16, 4)
    scrollFrame:EnableMouseWheel(true)
    ui.scrollFrame = scrollFrame

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(300, 1)
    scrollFrame:SetScrollChild(scrollChild)
    ui.scrollChild = scrollChild

    ui.scrollTrack = Widgets.CreateScrollbar(listPanel, 10, function(fraction)
        local maxScroll = getMaxScroll()
        scrollFrame:SetVerticalScroll(math.floor((fraction * maxScroll) + 0.5))
        updateScrollbar()
    end)
    ui.scrollTrack:SetPoint("TOPRIGHT", listPanel, "TOPRIGHT", -3, -4)
    ui.scrollTrack:SetPoint("BOTTOMRIGHT", listPanel, "BOTTOMRIGHT", -3, 4)

    scrollFrame:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = getMaxScroll()
        local cur = self:GetVerticalScroll() or 0
        local nextVal = math.max(0, math.min(maxScroll, cur - (delta * ROW_HEIGHT * 2)))
        self:SetVerticalScroll(nextVal)
        updateScrollbar()
    end)

    ui.emptyText = listPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.emptyText:SetPoint("CENTER", scrollFrame, "CENTER", 0, 0)
    ui.emptyText:SetJustifyH("CENTER")
    ui.emptyText:Hide()
end
