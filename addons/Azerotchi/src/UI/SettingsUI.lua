---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiSettingsUIModule
---@diagnostic disable-next-line: missing-fields
local SettingsUI = {}
ns.SettingsUI = SettingsUI

local PAD = 16

local state = {
    panel = nil,
    categoryID = nil,
    registered = false,
    chkContainedOnly = nil,
    chkAutoContain = nil,
    chkMinimized = nil,
    chkLockPosition = nil,
    chkCombatGear = nil,
    chkDayNight = nil,
    chkWeather = nil,
    chkMinimap = nil,
    chkSound = nil,
    chkQuietCombat = nil,
    chkPeerTooltip = nil,
    scaleButtons = {},
    artStyleButtons = {},
    combatShellButtons = {},
    calmButtons = {},
    perchButtons = {},
    channelButtons = {},
    holidayButtons = {},
    socialButtons = {},
}

local SOCIAL_OPTIONS = {
    { value = "all", label = "Party & Guild" },
    { value = "party", label = "Party Only" },
    { value = "off", label = "Off" },
}

local HOLIDAY_OPTIONS = {
    { value = "auto", label = "Auto" },
    { value = "winter_veil", label = "Winter Veil" },
    { value = "off", label = "Off" },
}

local COMBAT_SHELL_OPTIONS = {
    { value = "stay", label = "Stay" },
    { value = "fade", label = "Fade" },
    { value = "minimize", label = "Minimize" },
    { value = "hide", label = "Hide" },
}

local CHANNEL_OPTIONS = {
    { value = "SFX", label = "SFX" },
    { value = "Dialog", label = "Dialog" },
    { value = "Master", label = "Master" },
}

local PERCH_OPTIONS = {
    { value = "multi", label = "Explore UI" },
    { value = "actionbar", label = "Action Bar" },
    { value = "bottom", label = "Screen Bottom" },
}

local SCALE_OPTIONS = {
    { value = 0.8, label = "0.8x" },
    { value = 1.0, label = "1.0x" },
    { value = 1.2, label = "1.2x" },
}

local ART_STYLE_OPTIONS = {
    { value = "pixel", label = "Classic Pixel" },
    { value = "storybook", label = "Storybook" },
}

local CALM_OPTIONS = {
    { value = 120, label = "2 min" },
    { value = 180, label = "3 min" },
    { value = 300, label = "5 min" },
}

---@param parent any
---@param x number
---@param y number
---@param label string
---@param onToggle fun(checked: boolean)
---@return table
local function createCheckbox(parent, x, y, label, onToggle)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(440, 22)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)

    local boxBorder = btn:CreateTexture(nil, "BACKGROUND")
    boxBorder:SetSize(16, 16)
    boxBorder:SetPoint("LEFT", btn, "LEFT", 0, 0)
    boxBorder:SetColorTexture(0.55, 0.45, 0.22, 0.85)

    local boxBg = btn:CreateTexture(nil, "BORDER")
    boxBg:SetPoint("TOPLEFT", boxBorder, "TOPLEFT", 1, -1)
    boxBg:SetPoint("BOTTOMRIGHT", boxBorder, "BOTTOMRIGHT", -1, 1)
    boxBg:SetColorTexture(0.08, 0.10, 0.16, 0.98)

    local boxCheck = btn:CreateTexture(nil, "ARTWORK")
    boxCheck:SetSize(10, 10)
    boxCheck:SetPoint("CENTER", boxBorder, "CENTER", 0, 0)
    boxCheck:SetColorTexture(0.95, 0.78, 0.26, 0.98)

    local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", boxBg, "RIGHT", 8, 0)
    txt:SetJustifyH("LEFT")
    txt:SetText(label)

    local ctl = { checked = false }
    function ctl.SetChecked(val)
        ctl.checked = val == true
        if ctl.checked then
            boxCheck:Show()
        else
            boxCheck:Hide()
        end
    end

    btn:SetScript("OnClick", function()
        ctl.SetChecked(not ctl.checked)
        onToggle(ctl.checked)
    end)

    return ctl
end

---@param parent any
---@param x number
---@param y number
---@param w number
---@param label string
---@param onClick fun()
---@return table
local function createPillButton(parent, x, y, w, label, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(w, 22)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(btn)
    bg:SetColorTexture(0.15, 0.21, 0.34, 0.95)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(btn)
    hl:SetColorTexture(0.95, 0.82, 0.42, 0.22)

    local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("CENTER", btn, "CENTER", 0, 0)
    txt:SetText(label)

    btn:SetScript("OnClick", onClick)

    local ctl = {
        btn = btn,
        bg = bg,
    }
    function ctl.SetActive(active)
        if active then
            bg:SetColorTexture(0.85, 0.64, 0.23, 0.92)
        else
            bg:SetColorTexture(0.15, 0.21, 0.34, 0.95)
        end
    end
    return ctl
end

local function buildCanvasPanel()
    local p = CreateFrame("Frame", "AzerotchiSettingsPanel", UIParent)
    p.name = "Azerotchi"

    local title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -PAD)
    title:SetText("Azerotchi")

    -- Vertical layout cursor so adding controls never requires shifting downstream offsets
    local y = -48
    local function nextY(step)
        local cur = y
        y = y - step
        return cur
    end

    -- Section 1: Containment & Roaming
    local secContain = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    secContain:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, nextY(22))
    secContain:SetText("Containment & Roaming")

    state.chkContainedOnly = createCheckbox(p, PAD, nextY(26), "Keep companion inside shell", function(checked)
        ns.Store.GetSettings().containedOnly = checked
        if checked and ns.RoamUI then
            ns.RoamUI.Contain("setting")
        end
    end)

    state.chkAutoContain = createCheckbox(p, PAD, nextY(32), "Return to shell in combat", function(checked)
        ns.Store.GetSettings().autoContainInCombat = checked
        if checked and ns.RoamUI and ns.Hooks and ns.Hooks.IsInCombat() then
            ns.RoamUI.Contain("combat")
        end
    end)

    local calmLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    calmLbl:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, nextY(18))
    calmLbl:SetText("Out-of-combat wait before roaming:")

    local calmRowY = nextY(30)
    state.calmButtons = {}
    for i = 1, #CALM_OPTIONS do
        local opt = CALM_OPTIONS[i]
        local ctl = createPillButton(p, PAD + (i - 1) * 66, calmRowY, 60, opt.label, function()
            ns.Store.GetSettings().calmCooldownSec = opt.value
            SettingsUI.Refresh()
        end)
        ctl.value = opt.value
        state.calmButtons[i] = ctl
    end

    -- Section 3: Display & Quick Actions
    local perchLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    perchLbl:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, nextY(18))
    perchLbl:SetText("Roaming perch:")

    local perchRowY = nextY(34)
    state.perchButtons = {}
    for i = 1, #PERCH_OPTIONS do
        local opt = PERCH_OPTIONS[i]
        local ctl = createPillButton(p, PAD + (i - 1) * 102, perchRowY, 96, opt.label, function()
            ns.Store.GetSettings().roamPerch = opt.value
            if ns.RoamUI and ns.RoamUI.IsUncontained() then
                ns.RoamUI.HopToPerch()
            end
            SettingsUI.Refresh()
        end)
        ctl.value = opt.value
        state.perchButtons[i] = ctl
    end

    local secDisp = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    secDisp:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, nextY(20))
    secDisp:SetText("Display & Combat")

    state.chkMinimized = createCheckbox(p, PAD, nextY(22), "Minimize shell to badge", function(checked)
        if ns.ShellUI then
            ns.ShellUI.SetMinimized(checked)
        else
            ns.Store.GetSettings().minimized = checked
        end
    end)

    state.chkLockPosition = createCheckbox(p, PAD, nextY(22), "Lock shell position", function(checked)
        if ns.ShellUI then
            ns.ShellUI.SetLocked(checked)
        else
            ns.Store.GetSettings().lockPosition = checked
        end
    end)

    state.chkCombatGear = createCheckbox(p, PAD, nextY(22), "Wear combat outfit in combat", function(checked)
        ns.Store.GetSettings().combatGearEnabled = checked
        if ns.Store.GetActivePet() and ns.Store.SetEquippedCombatCosmetic then
            ns.Store.SetEquippedCombatCosmetic(checked and "auto" or "none")
        elseif ns.Hooks and ns.Hooks.SyncPersistentReaction then
            ns.Hooks.SyncPersistentReaction()
        end
    end)

    state.chkDayNight = createCheckbox(p, PAD, nextY(22), "Day/night sky lighting", function(checked)
        ns.Store.GetSettings().dayNightEnabled = checked
        if ns.ShellUI then ns.ShellUI.Refresh() end
        if ns.WardrobeUI and ns.WardrobeUI.IsShown() then ns.WardrobeUI.Refresh() end
    end)

    state.chkWeather = createCheckbox(p, PAD, nextY(22), "Weather effects", function(checked)
        ns.Store.GetSettings().weatherEnabled = checked
        if ns.ShellUI then ns.ShellUI.Refresh() end
        if ns.WardrobeUI and ns.WardrobeUI.IsShown() then ns.WardrobeUI.Refresh() end
    end)

    state.chkMinimap = createCheckbox(p, PAD, nextY(28), "Show minimap button", function(checked)
        if ns.MinimapButton then
            ns.MinimapButton.SetShown(checked)
        else
            ns.Store.GetSettings().showMinimapButton = checked
        end
    end)

    local combatRowY = nextY(28)
    local combatLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    combatLbl:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, combatRowY)
    combatLbl:SetText("Shell in Combat:")

    state.combatShellButtons = {}
    for i = 1, #COMBAT_SHELL_OPTIONS do
        local opt = COMBAT_SHELL_OPTIONS[i]
        local ctl = createPillButton(p, PAD + 104 + (i - 1) * 70, combatRowY + 4, 64, opt.label, function()
            ns.Store.GetSettings().combatShellMode = opt.value
            if ns.ShellUI then ns.ShellUI.ApplyCombatState() end
            SettingsUI.Refresh()
        end)
        ctl.value = opt.value
        state.combatShellButtons[i] = ctl
    end

    local scaleRowY = nextY(28)
    local scaleLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    scaleLbl:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, scaleRowY)
    scaleLbl:SetText("Shell Scale:")

    state.scaleButtons = {}
    for i = 1, #SCALE_OPTIONS do
        local opt = SCALE_OPTIONS[i]
        local ctl = createPillButton(p, PAD + 104 + (i - 1) * 58, scaleRowY + 4, 52, opt.label, function()
            ns.Store.GetSettings().shellScale = opt.value
            if ns.ShellUI then ns.ShellUI.ApplyScale() end
            SettingsUI.Refresh()
        end)
        ctl.value = opt.value
        state.scaleButtons[i] = ctl
    end

    local artRowY = nextY(28)
    local artLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    artLbl:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, artRowY)
    artLbl:SetText("Art Style:")

    state.artStyleButtons = {}
    for i = 1, #ART_STYLE_OPTIONS do
        local opt = ART_STYLE_OPTIONS[i]
        local ctl = createPillButton(p, PAD + 104 + (i - 1) * 102, artRowY + 4, 96, opt.label, function()
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            ns.Store.SetArtStyle(opt.value)
        end)
        ctl.value = opt.value
        state.artStyleButtons[i] = ctl
    end
    p._artStyleButtons = state.artStyleButtons

    -- Section 4: Sound Effects
    local secAudio = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    secAudio:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, nextY(20))
    secAudio:SetText("Sound Effects")

    state.chkSound = createCheckbox(p, PAD, nextY(22), "Companion sounds & voices", function(checked)
        ns.Store.GetSettings().soundEnabled = checked
        if checked and ns.Sound then
            ns.Sound.PlayVoice("happy", { manual = true })
        end
    end)

    state.chkQuietCombat = createCheckbox(p, PAD, nextY(26), "Mute minor sounds in combat", function(checked)
        ns.Store.GetSettings().quietInCombat = checked
    end)

    local chRowY = nextY(28)
    local chLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    chLbl:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, chRowY)
    chLbl:SetText("Audio Channel:")

    state.channelButtons = {}
    for i = 1, #CHANNEL_OPTIONS do
        local opt = CHANNEL_OPTIONS[i]
        local ctl = createPillButton(p, PAD + 94 + (i - 1) * 64, chRowY + 4, 58, opt.label, function()
            ns.Store.GetSettings().soundChannel = opt.value
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            SettingsUI.Refresh()
        end)
        ctl.value = opt.value
        state.channelButtons[i] = ctl
    end

    createPillButton(p, PAD + 292, chRowY + 4, 86, "Test Voice", function()
        if ns.Sound then ns.Sound.PlayVoice("happy", { manual = true }) end
    end)

    -- Seasonal & Holiday Themes
    local holRowY = nextY(28)
    local holLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    holLbl:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, holRowY)
    holLbl:SetText("Holiday Themes:")

    state.holidayButtons = {}
    for i = 1, #HOLIDAY_OPTIONS do
        local opt = HOLIDAY_OPTIONS[i]
        local ctl = createPillButton(p, PAD + 104 + (i - 1) * 86, holRowY + 4, 80, opt.label, function()
            ns.Store.GetSettings().holidayMode = opt.value
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            if ns.Hooks and ns.Hooks.SyncPersistentReaction then
                ns.Hooks.SyncPersistentReaction()
            end
            if ns.ShellUI then ns.ShellUI.Refresh() end
            if ns.RoamUI then ns.RoamUI.Refresh() end
            SettingsUI.Refresh()
        end)
        ctl.value = opt.value
        state.holidayButtons[i] = ctl
    end

    -- Social & Playdates
    local socialRowY = nextY(28)
    local socialLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    socialLbl:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, socialRowY)
    socialLbl:SetText("Social & Playdates:")

    state.socialButtons = {}
    for i = 1, #SOCIAL_OPTIONS do
        local opt = SOCIAL_OPTIONS[i]
        local ctl = createPillButton(p, PAD + 114 + (i - 1) * 96, socialRowY + 4, 90, opt.label, function()
            ns.Store.GetSettings().socialMode = opt.value
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            if ns.Comm and ns.Comm.OnSocialModeChanged then
                ns.Comm.OnSocialModeChanged()
            end
            SettingsUI.Refresh()
        end)
        ctl.value = opt.value
        state.socialButtons[i] = ctl
    end

    state.chkPeerTooltip = createCheckbox(p, PAD, nextY(26), "Show companion on player tooltips", function(checked)
        ns.Store.GetSettings().showPeerTooltip = checked
    end)

    -- Quick Action Buttons
    local actionRowY = nextY(28)
    createPillButton(p, PAD, actionRowY, 130, "Open Daycare", function()
        if ns.MenagerieUI then ns.MenagerieUI.Show() end
    end)

    createPillButton(p, PAD + 140, actionRowY, 130, "Reset Shell Position", function()
        local s = ns.Store.GetSettings()
        s.point = nil
        s.relPoint = nil
        s.x = nil
        s.y = nil
        if ns.ShellUI then
            ns.ShellUI.SetMinimized(s.minimized)
        end
        if ns.MinimapButton then
            ns.MinimapButton.ResetPosition()
        end
        ns.Print("Shell and Minimap button positions reset to default.")
    end)

    p:SetScript("OnShow", function()
        SettingsUI.Refresh()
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
        local ok, category = pcall(settingsApi.RegisterCanvasLayoutCategory, panel, "Azerotchi", "Azerotchi")
        if ok and category then
            pcall(settingsApi.RegisterAddOnCategory, category)
            if type(category.GetID) == "function" then
                state.categoryID = category:GetID()
            else
                state.categoryID = category.ID
            end
            state.registered = true
        end
    elseif type(_G["InterfaceOptions_AddCategory"]) == "function" then
        pcall(_G["InterfaceOptions_AddCategory"], panel)
        state.registered = true
    end

    SettingsUI.Refresh()
end

function SettingsUI.Refresh()
    if not state.panel then
        return
    end
    local s = ns.Store.GetSettings()
    if state.chkContainedOnly then state.chkContainedOnly.SetChecked(s.containedOnly) end
    if state.chkAutoContain then state.chkAutoContain.SetChecked(s.autoContainInCombat) end
    if state.chkMinimized then state.chkMinimized.SetChecked(s.minimized) end
    if state.chkLockPosition then state.chkLockPosition.SetChecked(s.lockPosition) end
    if state.chkCombatGear then
        local combatEnabled = s.combatGearEnabled ~= false
        if ns.Store.GetActivePet() and ns.Store.GetEquippedCombatCosmetic then
            combatEnabled = (ns.Store.GetEquippedCombatCosmetic() ~= "none")
        end
        state.chkCombatGear.SetChecked(combatEnabled)
    end
    if state.chkDayNight then state.chkDayNight.SetChecked(s.dayNightEnabled ~= false) end
    if state.chkWeather then state.chkWeather.SetChecked(s.weatherEnabled ~= false) end
    if state.chkMinimap then state.chkMinimap.SetChecked(s.showMinimapButton ~= false) end
    if state.chkSound then state.chkSound.SetChecked(s.soundEnabled ~= false) end
    if state.chkQuietCombat then state.chkQuietCombat.SetChecked(s.quietInCombat ~= false) end
    if state.chkPeerTooltip then state.chkPeerTooltip.SetChecked(s.showPeerTooltip ~= false) end

    for i = 1, #state.combatShellButtons do
        local ctl = state.combatShellButtons[i]
        ctl.SetActive((s.combatShellMode or "stay") == ctl.value)
    end

    for i = 1, #state.scaleButtons do
        local ctl = state.scaleButtons[i]
        ctl.SetActive(math.abs((s.shellScale or 1.0) - ctl.value) < 0.01)
    end
    local curArtStyle = (ns.Store and ns.Store.GetArtStyle and ns.Store.GetArtStyle()) or s.artStyle or "pixel"
    for i = 1, #state.artStyleButtons do
        local ctl = state.artStyleButtons[i]
        ctl.SetActive(curArtStyle == ctl.value)
    end
    for i = 1, #state.calmButtons do
        local ctl = state.calmButtons[i]
        ctl.SetActive((s.calmCooldownSec or 180) == ctl.value)
    end
    for i = 1, #state.perchButtons do
        local ctl = state.perchButtons[i]
        ctl.SetActive((s.roamPerch or "multi") == ctl.value)
    end
    for i = 1, #state.channelButtons do
        local ctl = state.channelButtons[i]
        ctl.SetActive((s.soundChannel or "SFX") == ctl.value)
    end
    for i = 1, #state.holidayButtons do
        local ctl = state.holidayButtons[i]
        ctl.SetActive((s.holidayMode or "auto") == ctl.value)
    end
    for i = 1, #state.socialButtons do
        local ctl = state.socialButtons[i]
        ctl.SetActive((s.socialMode or "all") == ctl.value)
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
    if state.panel and type(_G["InterfaceOptionsFrame_OpenToCategory"]) == "function" then
        pcall(_G["InterfaceOptionsFrame_OpenToCategory"], state.panel)
        return
    end
    ns.Print("Open Esc -> Options -> AddOns -> Azerotchi to configure settings.")
end

---@return any
function SettingsUI.GetPanel()
    return state.panel
end

---@return any
function SettingsUI.GetCategoryID()
    return state.categoryID
end
