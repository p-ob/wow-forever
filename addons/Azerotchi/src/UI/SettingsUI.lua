---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiSettingsUIModule
---@diagnostic disable-next-line: missing-fields
local SettingsUI = {}
ns.SettingsUI = SettingsUI

local PAD = 16
local HEADER_HEIGHT = 44
local SCROLLBAR_WIDTH = 12
local SCROLL_WHEEL_STEP = 36
local DEFAULT_VIEW_HEIGHT = 520
local MIN_CONTENT_WIDTH = 520

local state = {
    panel = nil,
    scrollFrame = nil,
    scrollChild = nil,
    scrollBar = nil,
    updateScrollThumb = nil,
    contentHeight = 0,
    scrollOffset = 0,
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
    chkVersionNotice = nil,
    scaleButtons = {},
    combatShellButtons = {},
    calmButtons = {},
    perchButtons = {},
    channelButtons = {},
    holidayButtons = {},
    socialButtons = {},
}

local SOCIAL_OPTIONS = {
    { value = "all", label = "Friends, Party & Guild", w = 146 },
    { value = "party", label = "Friends & Party", w = 112 },
    { value = "off", label = "Off", w = 64 },
}

local HOLIDAY_OPTIONS = {
    { value = "auto", label = "Auto" },
    { value = "winter_veil", label = "Winter Veil" },
    { value = "brewfest", label = "Brewfest" },
    { value = "hallows_end", label = "Hallow's End" },
    { value = "lunar_festival", label = "Lunar Festival" },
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

---@return integer
local function getViewHeight()
    local sf = state.scrollFrame
    if sf and sf.GetHeight then
        local h = sf:GetHeight()
        if type(h) == "number" and h > 0 then
            return math.floor(h + 0.5)
        end
    end
    return DEFAULT_VIEW_HEIGHT
end

---@return integer
local function getMaxScroll()
    return math.max(0, state.contentHeight - getViewHeight())
end

---@param offset number
local function applyScroll(offset)
    local maxScroll = getMaxScroll()
    local clamped = math.floor((offset or 0) + 0.5)
    if clamped < 0 then
        clamped = 0
    elseif clamped > maxScroll then
        clamped = maxScroll
    end
    state.scrollOffset = clamped
    if state.scrollFrame and state.scrollFrame.SetVerticalScroll then
        state.scrollFrame:SetVerticalScroll(clamped)
    end
    if state.scrollBar then
        if maxScroll > 0 then
            state.scrollBar:Show()
        else
            state.scrollBar:Hide()
        end
    end
    if state.updateScrollThumb then
        state.updateScrollThumb(state.contentHeight, getViewHeight(), clamped)
    end
end

local function syncScrollLayout()
    local sf = state.scrollFrame
    local sc = state.scrollChild
    if not sf or not sc then
        return
    end
    if sf.GetWidth then
        local w = sf:GetWidth()
        if type(w) == "number" and w > 0 then
            sc:SetWidth(math.max(MIN_CONTENT_WIDTH, math.floor(w + 0.5)))
        end
    end
    applyScroll(state.scrollOffset)
end

local function buildCanvasPanel()
    local p = CreateFrame("Frame", "AzerotchiSettingsPanel", UIParent)
    p.name = "Azerotchi"

    -- Pinned top header so scrolling options never collide with the title
    local title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -PAD)
    title:SetText("Azerotchi")

    local headerDivider = p:CreateTexture(nil, "ARTWORK")
    headerDivider:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -HEADER_HEIGHT)
    headerDivider:SetPoint("TOPRIGHT", p, "TOPRIGHT", -PAD, -HEADER_HEIGHT)
    headerDivider:SetHeight(1)
    headerDivider:SetColorTexture(0.64, 0.48, 0.20, 0.45)

    -- Scrollable content viewport (#500)
    local scrollFrame = CreateFrame("ScrollFrame", nil, p)
    scrollFrame:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -(HEADER_HEIGHT + 4))
    scrollFrame:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -(SCROLLBAR_WIDTH + 18), 12)
    if scrollFrame.EnableMouseWheel then
        scrollFrame:EnableMouseWheel(true)
    end

    local c = CreateFrame("Frame", nil, scrollFrame)
    c:SetSize(MIN_CONTENT_WIDTH, 1)
    if scrollFrame.SetScrollChild then
        scrollFrame:SetScrollChild(c)
    end

    -- Vertical layout cursor so adding controls never requires shifting downstream offsets
    local y = -8
    local function nextY(step)
        local cur = y
        y = y - step
        return cur
    end

    -- Section 1: Containment & Roaming
    local secContain = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    secContain:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, nextY(22))
    secContain:SetText("Containment & Roaming")

    state.chkContainedOnly = createCheckbox(c, PAD, nextY(26), "Keep companion inside shell", function(checked)
        ns.Store.GetSettings().containedOnly = checked
        if checked and ns.RoamUI then
            ns.RoamUI.Contain("setting")
        end
    end)

    state.chkAutoContain = createCheckbox(c, PAD, nextY(30), "Return to shell in combat", function(checked)
        ns.Store.GetSettings().autoContainInCombat = checked
        if checked and ns.RoamUI and ns.Hooks and ns.Hooks.IsInCombat() then
            ns.RoamUI.Contain("combat")
        end
    end)

    local calmLbl = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    calmLbl:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, nextY(18))
    calmLbl:SetText("Out-of-combat wait before roaming:")

    local calmRowY = nextY(30)
    state.calmButtons = {}
    for i = 1, #CALM_OPTIONS do
        local opt = CALM_OPTIONS[i]
        local ctl = createPillButton(c, PAD + (i - 1) * 66, calmRowY, 60, opt.label, function()
            ns.Store.GetSettings().calmCooldownSec = opt.value
            SettingsUI.Refresh()
        end)
        ctl.value = opt.value
        state.calmButtons[i] = ctl
    end

    local perchLbl = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    perchLbl:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, nextY(18))
    perchLbl:SetText("Roaming perch:")

    local perchRowY = nextY(36)
    state.perchButtons = {}
    for i = 1, #PERCH_OPTIONS do
        local opt = PERCH_OPTIONS[i]
        local ctl = createPillButton(c, PAD + (i - 1) * 102, perchRowY, 96, opt.label, function()
            ns.Store.GetSettings().roamPerch = opt.value
            if ns.RoamUI and ns.RoamUI.IsUncontained() then
                ns.RoamUI.HopToPerch()
            end
            SettingsUI.Refresh()
        end)
        ctl.value = opt.value
        state.perchButtons[i] = ctl
    end

    -- Section 2: Display & Combat
    local secDisp = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    secDisp:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, nextY(22))
    secDisp:SetText("Display & Combat")

    state.chkMinimized = createCheckbox(c, PAD, nextY(22), "Minimize shell to badge", function(checked)
        if ns.ShellUI then
            ns.ShellUI.SetMinimized(checked)
        else
            ns.Store.GetSettings().minimized = checked
        end
    end)

    state.chkLockPosition = createCheckbox(c, PAD, nextY(22), "Lock shell position", function(checked)
        if ns.ShellUI then
            ns.ShellUI.SetLocked(checked)
        else
            ns.Store.GetSettings().lockPosition = checked
        end
    end)

    state.chkCombatGear = createCheckbox(c, PAD, nextY(22), "Wear combat outfit in combat", function(checked)
        ns.Store.GetSettings().combatGearEnabled = checked
        if ns.Store.GetActivePet() and ns.Store.SetEquippedCombatCosmetic then
            ns.Store.SetEquippedCombatCosmetic(checked and "auto" or "none")
        elseif ns.Hooks and ns.Hooks.SyncPersistentReaction then
            ns.Hooks.SyncPersistentReaction()
        end
    end)

    state.chkDayNight = createCheckbox(c, PAD, nextY(22), "Day/night sky lighting", function(checked)
        ns.Store.GetSettings().dayNightEnabled = checked
        if ns.ShellUI then ns.ShellUI.Refresh() end
        if ns.WardrobeUI and ns.WardrobeUI.IsShown() then ns.WardrobeUI.Refresh() end
    end)

    state.chkWeather = createCheckbox(c, PAD, nextY(22), "Weather effects", function(checked)
        ns.Store.GetSettings().weatherEnabled = checked
        if ns.ShellUI then ns.ShellUI.Refresh() end
        if ns.WardrobeUI and ns.WardrobeUI.IsShown() then ns.WardrobeUI.Refresh() end
    end)

    state.chkMinimap = createCheckbox(c, PAD, nextY(28), "Show minimap button", function(checked)
        if ns.MinimapButton then
            ns.MinimapButton.SetShown(checked)
        else
            ns.Store.GetSettings().showMinimapButton = checked
        end
    end)

    local combatRowY = nextY(28)
    local combatLbl = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    combatLbl:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, combatRowY)
    combatLbl:SetText("Shell in Combat:")

    state.combatShellButtons = {}
    for i = 1, #COMBAT_SHELL_OPTIONS do
        local opt = COMBAT_SHELL_OPTIONS[i]
        local ctl = createPillButton(c, PAD + 104 + (i - 1) * 70, combatRowY + 4, 64, opt.label, function()
            ns.Store.GetSettings().combatShellMode = opt.value
            if ns.ShellUI then ns.ShellUI.ApplyCombatState() end
            SettingsUI.Refresh()
        end)
        ctl.value = opt.value
        state.combatShellButtons[i] = ctl
    end

    local scaleRowY = nextY(34)
    local scaleLbl = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    scaleLbl:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, scaleRowY)
    scaleLbl:SetText("Shell Scale:")

    state.scaleButtons = {}
    for i = 1, #SCALE_OPTIONS do
        local opt = SCALE_OPTIONS[i]
        local ctl = createPillButton(c, PAD + 104 + (i - 1) * 58, scaleRowY + 4, 52, opt.label, function()
            ns.Store.GetSettings().shellScale = opt.value
            if ns.ShellUI then ns.ShellUI.ApplyScale() end
            SettingsUI.Refresh()
        end)
        ctl.value = opt.value
        state.scaleButtons[i] = ctl
    end

    -- Section 3: Sound Effects
    local secAudio = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    secAudio:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, nextY(22))
    secAudio:SetText("Sound Effects")

    state.chkSound = createCheckbox(c, PAD, nextY(22), "Companion sounds & voices", function(checked)
        ns.Store.GetSettings().soundEnabled = checked
        if checked and ns.Sound then
            ns.Sound.PlayVoice("happy", { manual = true })
        end
    end)

    state.chkQuietCombat = createCheckbox(c, PAD, nextY(26), "Mute minor sounds in combat", function(checked)
        ns.Store.GetSettings().quietInCombat = checked
    end)

    local chRowY = nextY(34)
    local chLbl = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    chLbl:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, chRowY)
    chLbl:SetText("Audio Channel:")

    state.channelButtons = {}
    for i = 1, #CHANNEL_OPTIONS do
        local opt = CHANNEL_OPTIONS[i]
        local ctl = createPillButton(c, PAD + 94 + (i - 1) * 64, chRowY + 4, 58, opt.label, function()
            ns.Store.GetSettings().soundChannel = opt.value
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            SettingsUI.Refresh()
        end)
        ctl.value = opt.value
        state.channelButtons[i] = ctl
    end

    createPillButton(c, PAD + 292, chRowY + 4, 86, "Test Voice", function()
        if ns.Sound then ns.Sound.PlayVoice("happy", { manual = true }) end
    end)

    -- Section 4: Themes & Social
    local secSocial = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    secSocial:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, nextY(22))
    secSocial:SetText("Themes & Social")

    local holRowY = nextY(28)
    local holLbl = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    holLbl:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, holRowY)
    holLbl:SetText("Holiday Themes:")

    state.holidayButtons = {}
    local holRow2Y = nextY(26)
    for i = 1, #HOLIDAY_OPTIONS do
        local opt = HOLIDAY_OPTIONS[i]
        local col = (i - 1) % 3
        local rowY = (i <= 3) and holRowY or holRow2Y
        local ctl = createPillButton(c, PAD + 104 + col * 108, rowY + 4, 102, opt.label, function()
            ns.Store.GetSettings().holidayMode = opt.value
            local hDef = (opt.value ~= "auto" and opt.value ~= "off" and ns.Assets and ns.Assets.GetHolidayDef)
                and ns.Assets.GetHolidayDef(opt.value) or nil
            if ns.Sound then
                if hDef and hDef.soundCue then
                    ns.Sound.Play(hDef.soundCue, { manual = true })
                else
                    ns.Sound.Play("button", { manual = true })
                end
            end
            if ns.Hooks and ns.Hooks.SyncPersistentReaction then
                ns.Hooks.SyncPersistentReaction()
            end
            local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
            if hDef and hDef.previewReactionId and pet and pet.stage ~= "egg" then
                if ns.ShellUI and ns.ShellUI.TriggerReaction then
                    ns.ShellUI.TriggerReaction(hDef.previewReactionId)
                end
                if ns.RoamUI and ns.RoamUI.TriggerReaction then
                    ns.RoamUI.TriggerReaction(hDef.previewReactionId)
                end
            end
            if ns.ShellUI then ns.ShellUI.Refresh() end
            if ns.RoamUI then ns.RoamUI.Refresh() end
            SettingsUI.Refresh()
        end)
        ctl.value = opt.value
        state.holidayButtons[i] = ctl
    end

    local socialRowY = nextY(28)
    local socialLbl = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    socialLbl:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, socialRowY)
    socialLbl:SetText("Social & Playdates:")

    state.socialButtons = {}
    local socialX = PAD + 114
    for i = 1, #SOCIAL_OPTIONS do
        local opt = SOCIAL_OPTIONS[i]
        local ctl = createPillButton(c, socialX, socialRowY + 4, opt.w, opt.label, function()
            ns.Store.GetSettings().socialMode = opt.value
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            if ns.Comm and ns.Comm.OnSocialModeChanged then
                ns.Comm.OnSocialModeChanged()
            end
            SettingsUI.Refresh()
        end)
        socialX = socialX + opt.w + 8
        ctl.value = opt.value
        state.socialButtons[i] = ctl
    end

    state.chkPeerTooltip = createCheckbox(c, PAD, nextY(22), "Show companion on player tooltips", function(checked)
        ns.Store.GetSettings().showPeerTooltip = checked
    end)

    state.chkVersionNotice = createCheckbox(c, PAD, nextY(32), "Notify when a newer version is available", function(checked)
        ns.Store.GetSettings().notifyOutdatedVersion = checked
    end)

    -- Quick Action Buttons
    local actionRowY = nextY(28)
    createPillButton(c, PAD, actionRowY, 130, "Open Daycare", function()
        if ns.MenagerieUI then ns.MenagerieUI.Show() end
    end)

    createPillButton(c, PAD + 140, actionRowY, 130, "Reset Shell Position", function()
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

    state.contentHeight = math.max(1, math.floor(math.abs(y) + PAD + 0.5))
    c:SetHeight(state.contentHeight)

    state.scrollFrame = scrollFrame
    state.scrollChild = c
    state.scrollOffset = 0

    local scrollBar, _, updateScrollThumb = ns.ThemeUI.CreateScrollbar(p, {
        width = SCROLLBAR_WIDTH,
        height = DEFAULT_VIEW_HEIGHT,
        wheelStep = SCROLL_WHEEL_STEP,
        getMaxOffset = getMaxScroll,
        getOffset = function()
            return state.scrollOffset
        end,
        setOffset = applyScroll,
    })
    scrollBar:ClearAllPoints()
    scrollBar:SetPoint("TOPRIGHT", p, "TOPRIGHT", -10, -(HEADER_HEIGHT + 4))
    scrollBar:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -10, 12)
    state.scrollBar = scrollBar
    state.updateScrollThumb = updateScrollThumb

    scrollFrame:SetScript("OnMouseWheel", function(_, delta)
        local maxScroll = getMaxScroll()
        if maxScroll <= 0 then
            return
        end
        local nextOff = (delta > 0) and (state.scrollOffset - SCROLL_WHEEL_STEP) or (state.scrollOffset + SCROLL_WHEEL_STEP)
        applyScroll(nextOff)
    end)

    scrollFrame:SetScript("OnSizeChanged", function()
        syncScrollLayout()
    end)

    p:SetScript("OnShow", function()
        syncScrollLayout()
        SettingsUI.Refresh()
    end)

    p._scrollFrame = scrollFrame
    p._scrollChild = c
    p._scrollBar = scrollBar

    state.panel = p
    syncScrollLayout()
    return p
end

function SettingsUI.Init()
    if state.registered then
        return
    end

    local panel = state.panel or buildCanvasPanel()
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
    if state.chkVersionNotice then state.chkVersionNotice.SetChecked(s.notifyOutdatedVersion ~= false) end

    for i = 1, #state.combatShellButtons do
        local ctl = state.combatShellButtons[i]
        ctl.SetActive((s.combatShellMode or "stay") == ctl.value)
    end

    for i = 1, #state.scaleButtons do
        local ctl = state.scaleButtons[i]
        ctl.SetActive(math.abs((s.shellScale or 1.0) - ctl.value) < 0.01)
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

    syncScrollLayout()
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

---@return integer
function SettingsUI.GetScrollOffset()
    return state.scrollOffset
end

---@param offset integer
function SettingsUI.SetScrollOffset(offset)
    applyScroll(offset)
end

---@return integer
function SettingsUI.GetContentHeight()
    return state.contentHeight
end
