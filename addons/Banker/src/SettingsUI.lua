---@type string, BankerNS
local _, ns = ...

local Theme = _G["POBUI"].Theme
local Widgets = _G["POBUI"].Widgets

---@class BankerSettingsUI
local SettingsUI = {}
ns.SettingsUI = SettingsUI

local PAD = 16
local CONTENT_WIDTH = 520

local TOOLTIP_TOGGLES = {
    { key = "showZeroBankCount", label = "Show \"In Bank: 0\" when item is not in bank" },
    { key = "showAltCounts", label = "Show \"On Alts\" bank counts on tooltips" },
    { key = "showGuildBankCount", label = "Show \"In Guild Bank\" counts on tooltips" },
}

local BANK_TOGGLES = {
    { key = "showBankButtons", label = "Show Deposit & Upgrade buttons on Bank frame" },
}

local state = {
    panel = nil,
    categoryID = nil,
    registered = false,
    confirmClearCache = false,
    confirmToken = 0,
}

local function resetClearCacheConfirm()
    state.confirmClearCache = false
    local p = state.panel
    if not p then
        return
    end
    if p.clearCacheBtn and p.clearCacheBtn._label then
        p.clearCacheBtn._label:SetText("Clear Cached Data")
        p.clearCacheBtn._label:SetTextColor(1, 0.82, 0)
    end
    if p.clearCacheHintText then
        p.clearCacheHintText:SetText("")
    end
end

---@param fs any
local function styleFont(fs)
    if type(fs.SetShadowOffset) == "function" then
        fs:SetShadowOffset(1, -1)
    end
    if type(fs.SetShadowColor) == "function" then
        fs:SetShadowColor(0, 0, 0, 1)
    end
end

---@param parent any
---@param labelText string
---@param onClick fun()
---@return any
local function createCheckbox(parent, labelText, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetHeight(22)
    btn:EnableMouse(true)

    local box = CreateFrame("Frame", nil, btn)
    box:SetWidth(14)
    box:SetHeight(14)
    box:SetPoint("LEFT", btn, "LEFT", 0, 0)

    local boxBg = box:CreateTexture(nil, "BACKGROUND")
    boxBg:SetAllPoints(box)
    boxBg:SetColorTexture(Theme.CONTROL_BG[1], Theme.CONTROL_BG[2], Theme.CONTROL_BG[3], Theme.CONTROL_BG[4])
    Widgets.AddBorder(box, Theme.BORDER_SUBTLE)

    local fill = box:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", box, "TOPLEFT", 3, -3)
    fill:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3)
    fill:SetColorTexture(1.00, 0.82, 0.24, 0.95)
    fill:Hide()
    btn.fill = fill

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", box, "RIGHT", 6, 0)
    label:SetPoint("RIGHT", btn, "RIGHT", 0, 0)
    label:SetJustifyH("LEFT")
    styleFont(label)
    label:SetText(labelText)
    btn.label = label

    btn:SetScript("OnEnter", function()
        boxBg:SetColorTexture(Theme.CONTROL_HOVER[1], Theme.CONTROL_HOVER[2], Theme.CONTROL_HOVER[3], Theme.CONTROL_HOVER[4])
    end)
    btn:SetScript("OnLeave", function()
        boxBg:SetColorTexture(Theme.CONTROL_BG[1], Theme.CONTROL_BG[2], Theme.CONTROL_BG[3], Theme.CONTROL_BG[4])
    end)
    btn:SetScript("OnClick", function()
        Widgets.PlaySound("toggle")
        onClick()
    end)

    return btn
end

---@param btn any
---@param checked boolean
local function setCheckboxState(btn, checked)
    if not btn or not btn.fill then
        return
    end
    if checked then
        btn.fill:Show()
        btn.label:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
    else
        btn.fill:Hide()
        btn.label:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
    end
end

---@return any
local function buildCanvasPanel()
    if state.panel then
        return state.panel
    end

    ---@type any
    local p = CreateFrame("Frame", "BankerOptionsPanel", _G.UIParent)
    p.name = "Banker"

    local title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -16)
    styleFont(title)
    title:SetText("Banker")

    local subtitle = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    styleFont(subtitle)
    subtitle:SetText("Item tooltip bank counts (character, alts, guild bank), matching deposits, and bag upgrades (/banker).")

    local y = 66

    -- Section 1: Tooltip Display (Account-Wide)
    y = Widgets.CreateSectionHeader(p, y, "Tooltip Display (Account-Wide)", PAD)

    p.toggles = {}
    for i = 1, #TOOLTIP_TOGGLES do
        local opt = TOOLTIP_TOGGLES[i]
        local cb = createCheckbox(p, opt.label, function()
            ns.Store.SetSetting(opt.key, not ns.Store.GetSetting(opt.key))
            SettingsUI.Refresh()
        end)
        cb:SetWidth(CONTENT_WIDTH)
        cb:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -y)
        cb.dbKey = opt.key
        p.toggles[opt.key] = cb
        y = y + 26
    end
    y = y + 10

    -- Section 2: Bank Window (Account-Wide)
    y = Widgets.CreateSectionHeader(p, y, "Bank Window (Account-Wide)", PAD)

    for i = 1, #BANK_TOGGLES do
        local opt = BANK_TOGGLES[i]
        local cb = createCheckbox(p, opt.label, function()
            ns.Store.SetSetting(opt.key, not ns.Store.GetSetting(opt.key))
            if ns.BankButton and ns.BankButton.Refresh then
                ns.BankButton.Refresh()
            end
            SettingsUI.Refresh()
        end)
        cb:SetWidth(CONTENT_WIDTH)
        cb:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -y)
        cb.dbKey = opt.key
        p.toggles[opt.key] = cb
        y = y + 26
    end
    y = y + 10

    -- Section 3: Cached Bank Data & Actions
    y = Widgets.CreateSectionHeader(p, y, "Cached Bank Data & Actions", PAD)

    local cacheSummaryText = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cacheSummaryText:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -y)
    cacheSummaryText:SetWidth(CONTENT_WIDTH)
    cacheSummaryText:SetJustifyH("LEFT")
    styleFont(cacheSummaryText)
    p.cacheSummaryText = cacheSummaryText
    y = y + 24

    local previewBagsBtn = Widgets.CreateStyledButton(p, "Preview Bag Upgrades", 148, 24, function()
        if ns.BagUpgrader and ns.BagUpgrader.PreviewUpgrades then
            ns.BagUpgrader.PreviewUpgrades("all")
        end
    end)
    previewBagsBtn:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -y)
    p.previewBagsBtn = previewBagsBtn

    local upgradeBagsBtn = Widgets.CreateStyledButton(p, "Upgrade Bags", 110, 24, function()
        if ns.BagUpgrader and ns.BagUpgrader.UpgradeBags then
            ns.BagUpgrader.UpgradeBags("all")
        end
    end)
    upgradeBagsBtn:SetPoint("LEFT", previewBagsBtn, "RIGHT", 8, 0)
    p.upgradeBagsBtn = upgradeBagsBtn

    local depositBtn = Widgets.CreateStyledButton(p, "Deposit Matching", 126, 24, function()
        if ns.Depositor and ns.Depositor.DepositMatching then
            ns.Depositor.DepositMatching()
        end
    end)
    depositBtn:SetPoint("LEFT", upgradeBagsBtn, "RIGHT", 8, 0)
    p.depositBtn = depositBtn
    y = y + 32

    local clearCacheBtn = Widgets.CreateStyledButton(p, "Clear Cached Data", 142, 24, function()
        if not state.confirmClearCache then
            state.confirmClearCache = true
            state.confirmToken = state.confirmToken + 1
            local token = state.confirmToken
            if p.clearCacheBtn._label then
                p.clearCacheBtn._label:SetText("Confirm Clear All")
                p.clearCacheBtn._label:SetTextColor(1.0, 0.35, 0.32)
            end
            if p.clearCacheHintText then
                p.clearCacheHintText:SetText("|cffff6655Click again to clear all cached characters and guild banks (account-wide).|r")
            end
            local cTimer = _G.C_Timer
            if type(cTimer) == "table" and type(cTimer.After) == "function" then
                cTimer.After(4, function()
                    if state.confirmClearCache and state.confirmToken == token then
                        resetClearCacheConfirm()
                    end
                end)
            end
            return
        end

        resetClearCacheConfirm()
        ns.Store.ClearCache()
        ns.Util.PrintMessage("Cleared cached character and guild bank data across all characters.")
        SettingsUI.Refresh()
    end)
    clearCacheBtn:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -y)
    p.clearCacheBtn = clearCacheBtn

    local resetDefaultsBtn = Widgets.CreateStyledButton(p, "Reset Defaults", 114, 24, function()
        resetClearCacheConfirm()
        ns.Store.ResetSettings()
        if ns.BankButton and ns.BankButton.Refresh then
            ns.BankButton.Refresh()
        end
        SettingsUI.Refresh()
        ns.Util.PrintMessage("Banker settings reset to defaults.")
    end)
    resetDefaultsBtn:SetPoint("LEFT", clearCacheBtn, "RIGHT", 8, 0)
    p.resetDefaultsBtn = resetDefaultsBtn
    y = y + 30

    local clearCacheHintText = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    clearCacheHintText:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -y)
    clearCacheHintText:SetWidth(CONTENT_WIDTH)
    clearCacheHintText:SetJustifyH("LEFT")
    styleFont(clearCacheHintText)
    clearCacheHintText:SetText("")
    p.clearCacheHintText = clearCacheHintText

    p:SetScript("OnShow", function()
        resetClearCacheConfirm()
        SettingsUI.Refresh()
    end)
    p:SetScript("OnHide", function()
        resetClearCacheConfirm()
    end)

    state.panel = p
    return p
end

function SettingsUI.Init()
    if state.registered then
        return
    end

    local panel = buildCanvasPanel()
    ---@type any
    local settingsApi = _G.Settings
    if type(settingsApi) == "table"
        and type(settingsApi.RegisterCanvasLayoutCategory) == "function"
        and type(settingsApi.RegisterAddOnCategory) == "function"
    then
        local ok, category = pcall(settingsApi.RegisterCanvasLayoutCategory, panel, "Banker", "Banker")
        if ok and category then
            pcall(settingsApi.RegisterAddOnCategory, category)
            if type(category.GetID) == "function" then
                state.categoryID = category:GetID()
            else
                state.categoryID = category.ID
            end
            state.registered = true
        end
    elseif type(_G.InterfaceOptions_AddCategory) == "function" then
        pcall(_G.InterfaceOptions_AddCategory, panel)
        state.registered = true
    end

    SettingsUI.Refresh()
end

function SettingsUI.Refresh()
    local p = state.panel
    if not p then
        return
    end

    for i = 1, #TOOLTIP_TOGGLES do
        local key = TOOLTIP_TOGGLES[i].key
        setCheckboxState(p.toggles[key], ns.Store.GetSetting(key))
    end
    for i = 1, #BANK_TOGGLES do
        local key = BANK_TOGGLES[i].key
        setCheckboxState(p.toggles[key], ns.Store.GetSetting(key))
    end

    if p.cacheSummaryText and ns.Store.GetCacheSummary then
        local chars, guilds, currentScanned = ns.Store.GetCacheSummary()
        local charWord = ns.Util.Pluralize(chars, "character")
        local guildWord = ns.Util.Pluralize(guilds, "guild bank")
        local scanStatus = currentScanned and "|cff55e68aScanned|r" or "|cffada085Not scanned yet|r"
        p.cacheSummaryText:SetText(string.format(
            "Cached: |cffffffff%d|r %s, |cffffffff%d|r %s  |  Current character bank: %s",
            chars, charWord, guilds, guildWord, scanStatus
        ))
    end
end

function SettingsUI.RefreshIfShown()
    if state.panel and state.panel:IsShown() then
        SettingsUI.Refresh()
    end
end

function SettingsUI.Open()
    SettingsUI.Init()
    SettingsUI.Refresh()

    ---@type any
    local settingsApi = _G.Settings
    if state.categoryID and type(settingsApi) == "table" and type(settingsApi.OpenToCategory) == "function" then
        pcall(settingsApi.OpenToCategory, state.categoryID)
        return
    end
    if state.panel and type(_G.InterfaceOptionsFrame_OpenToCategory) == "function" then
        pcall(_G.InterfaceOptionsFrame_OpenToCategory, state.panel)
        return
    end
    ns.Util.PrintMessage("Open Esc -> Options -> AddOns -> Banker to configure settings.")
end

---@return any
function SettingsUI.GetPanel()
    return state.panel
end

---@return any
function SettingsUI.GetCategoryID()
    return state.categoryID
end

function SettingsUI.ResetForTest()
    state.panel = nil
    state.categoryID = nil
    state.registered = false
    state.confirmClearCache = false
    state.confirmToken = 0
end
