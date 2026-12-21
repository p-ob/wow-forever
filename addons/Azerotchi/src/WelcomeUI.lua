---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiWelcomeUIModule
---@diagnostic disable-next-line: missing-fields
local WelcomeUI = {}
ns.WelcomeUI = WelcomeUI

local ICON_TEXTURE = "Interface\\AddOns\\Azerotchi\\icon.tga"

local frame = nil
local handledClose = true

local function markWelcomeSeen()
    if ns.Store and ns.Store.GetSettings then
        ns.Store.GetSettings().welcomeSeen = true
    end
end

local function handleDismiss()
    handledClose = true
    markWelcomeSeen()
    WelcomeUI.Hide()
    if ns.ShellUI then
        ns.ShellUI.Show()
    end
end

local function handleAdoptFirst()
    handledClose = true
    markWelcomeSeen()
    WelcomeUI.Hide()
    if ns.ShellUI then
        ns.ShellUI.Show()
    end
    if ns.AdoptionUI then
        ns.AdoptionUI.Show()
    end
end

local function buildWelcomeFrame()
    local f = CreateFrame("Frame", "AzerotchiWelcomeFrame", UIParent)
    f:SetSize(412, 316)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 24)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if self.StartMoving then self:StartMoving() end
    end)
    f:SetScript("OnDragStop", function(self)
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
    end)

    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "AzerotchiWelcomeFrame")
    end

    local headerBg = ns.ThemeUI.ApplyPanelChrome(f, { headerHeight = 32, rivets = true })

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", headerBg, "LEFT", 12, 0)
    title:SetText("Welcome to Azerotchi!")

    ns.ThemeUI.CreateCloseButton(f, headerBg, handleDismiss)

    -- Emblem + warm intro
    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(52, 52)
    icon:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -46)
    icon:SetTexture(ICON_TEXTURE, "CLAMP", "CLAMP", "NEAREST")

    local introTitle = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    introTitle:SetPoint("TOPLEFT", icon, "TOPRIGHT", 12, -2)
    introTitle:SetPoint("RIGHT", f, "RIGHT", -18, 0)
    introTitle:SetJustifyH("LEFT")
    introTitle:SetText("Your Cozy Pocket Companion")

    local introBody = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    introBody:SetPoint("TOPLEFT", introTitle, "BOTTOMLEFT", 0, -4)
    introBody:SetPoint("RIGHT", f, "RIGHT", -18, 0)
    introBody:SetJustifyH("LEFT")
    introBody:SetText("Raise a pixel-art Azerothian companion right beside you on your journey from 1 to 60.")

    local bullets = {
        {
            head = "1. Adopt & Name an Egg",
            desc = "Pick from 11 iconic species (one for every WoW: Forever race plus Whelpling & Murloc) or a playstyle-driven Mystery Egg.",
        },
        {
            head = "2. Adventure to Hatch & Evolve",
            desc = "Quests, combat, Basic Campfires, professions, and exploring new zones help your egg hatch and grow into an Adult.",
        },
        {
            head = "3. Stress-Free Care & Roaming",
            desc = "Toss snacks, boops, or naps anytime (pets never die!), let them roam your UI, or right-click the shell for Quick Menu & Settings.",
        },
    }

    local y = -114
    for i = 1, #bullets do
        local b = bullets[i]
        local hFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hFS:SetPoint("TOPLEFT", f, "TOPLEFT", 20, y)
        hFS:SetPoint("TOPRIGHT", f, "TOPRIGHT", -20, y)
        hFS:SetJustifyH("LEFT")
        hFS:SetText(b.head)

        local dFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        dFS:SetPoint("TOPLEFT", hFS, "BOTTOMLEFT", 0, -2)
        dFS:SetPoint("RIGHT", f, "RIGHT", -20, 0)
        dFS:SetJustifyH("LEFT")
        dFS:SetText(b.desc)

        y = y - 48
    end

    local laterBtn = ns.ThemeUI.CreateButton(f, 132, 28, "Maybe Later", "default", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        handleDismiss()
    end)
    laterBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 16)
    f._laterBtn = laterBtn

    local adoptBtn = ns.ThemeUI.CreateButton(f, 224, 28, "Adopt Your First Egg", "primary", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        handleAdoptFirst()
    end)
    adoptBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 16)
    f._adoptBtn = adoptBtn

    f:Hide()
    f:SetScript("OnHide", function()
        if not handledClose then
            handleDismiss()
        end
    end)
    return f
end

function WelcomeUI.Init()
    if frame then
        return
    end
    frame = buildWelcomeFrame()
end

function WelcomeUI.Show()
    if not frame then
        WelcomeUI.Init()
    end
    if frame then
        handledClose = false
        frame:Show()
    end
end

function WelcomeUI.Hide()
    if frame then
        frame:Hide()
    end
end

---@return boolean
function WelcomeUI.IsShown()
    return frame ~= nil and frame:IsShown() == true
end
