---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiHubUIModule
---@diagnostic disable-next-line: missing-fields
local HubUI = {}
ns.HubUI = HubUI

local HUB_W = 610
local HUB_H = 492

---@type { id: AzerotchiHubTabId, label: string, width: integer }[]
local TABS = {
    { id = "wardrobe", label = "Wardrobe", width = 104 },
    { id = "shell", label = "Shell & Scenery", width = 128 },
    { id = "milestones", label = "Milestones", width = 108 },
    { id = "journal", label = "Journal", width = 94 },
}

local frame = nil
local contentHost = nil
local titleFS = nil
local countFS = nil
local tabButtons = {}
---@type AzerotchiHubTabId
local activeTab = "wardrobe"
local eventsSubscribed = false

---@param tabId? string
---@return AzerotchiHubTabId
local function normalizeTab(tabId)
    if tabId == "wardrobe" or tabId == "shell" or tabId == "milestones" or tabId == "journal" then
        return tabId
    end
    return "wardrobe"
end

---@param tabId AzerotchiHubTabId
local function getTabModule(tabId)
    if tabId == "wardrobe" then
        return ns.WardrobeUI
    elseif tabId == "shell" then
        return ns.BackdropUI
    elseif tabId == "milestones" then
        return ns.MilestonesUI
    elseif tabId == "journal" then
        return ns.JournalUI
    end
    return nil
end

local function syncHeaderSubtitle()
    if not countFS then
        return
    end
    if activeTab == "milestones" then
        if ns.Store and ns.Store.GetUnlockedMilestoneCount then
            local unlocked, total = ns.Store.GetUnlockedMilestoneCount()
            countFS:SetText("|cffffe270" .. tostring(unlocked) .. " / " .. tostring(total) .. "|r Earned")
            return
        end
    elseif activeTab == "shell" then
        if ns.Store and ns.Store.GetDiscoveredBackdropCount then
            local disc, total = ns.Store.GetDiscoveredBackdropCount()
            countFS:SetText("|cffffe270" .. tostring(disc) .. " / " .. tostring(total) .. "|r Scenery")
            return
        end
    elseif activeTab == "wardrobe" then
        local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
        if pet then
            local info = ns.Species and ns.Species.Get and ns.Species.Get(pet.species) or nil
            local spName = (pet.species == "mystery") and "Mystery Egg" or ((info and info.name) or tostring(pet.species))
            countFS:SetText("|cffd2bfa0" .. pet.name .. " (" .. spName .. ")|r")
            return
        end
    elseif activeTab == "journal" then
        local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
        if pet then
            local n = (type(pet.log) == "table") and #pet.log or 0
            countFS:SetText("|cffd2bfa0" .. tostring(n) .. (n == 1 and " entry" or " entries") .. "|r")
            return
        end
    end
    countFS:SetText("")
end

local function buildFrame()
    local f = CreateFrame("Frame", "AzerotchiHubFrame", UIParent)
    f:SetSize(HUB_W, HUB_H)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 12)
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
        table.insert(UISpecialFrames, "AzerotchiHubFrame")
    end

    local headerBg = ns.ThemeUI.ApplyPanelChrome(f, { headerHeight = 34, rivets = true })
    ns.ThemeUI.CreateCloseButton(f, headerBg, function()
        HubUI.Hide()
    end)

    titleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    titleFS:SetPoint("LEFT", headerBg, "LEFT", 12, 0)
    titleFS:SetText("Companion Hub")

    countFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countFS:SetPoint("RIGHT", headerBg, "RIGHT", -34, 0)
    countFS:SetJustifyH("RIGHT")
    countFS:SetText("")

    -- Top-level tab strip
    tabButtons = {}
    local curX = 12
    for i = 1, #TABS do
        local td = TABS[i]
        local btn = ns.ThemeUI.CreateButton(f, td.width, 26, td.label, "tab", function()
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            HubUI.SetActiveTab(td.id)
        end)
        btn:SetPoint("TOPLEFT", f, "TOPLEFT", curX, -42)
        curX = curX + td.width + 6
        tabButtons[td.id] = btn
    end
    f._tabButtons = tabButtons

    -- Subtle divider under tab strip
    local div = f:CreateTexture(nil, "ARTWORK")
    div:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -70)
    div:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -70)
    div:SetHeight(1)
    div:SetColorTexture(0.56, 0.43, 0.18, 0.65)

    -- Shared inner content host where each tab mounts its panel
    contentHost = CreateFrame("Frame", "AzerotchiHubContent", f)
    contentHost:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -74)
    contentHost:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 8)
    f._contentHost = contentHost

    f:Hide()
    return f
end

function HubUI.Init()
    if not frame then
        frame = buildFrame()
    end
    if not eventsSubscribed and ns.Events then
        eventsSubscribed = true
        local function onLiveEvent()
            if frame and frame:IsShown() then
                HubUI.Refresh()
            end
        end
        ns.Events.On("OnCare", onLiveEvent)
        ns.Events.On("OnPetHatched", onLiveEvent)
        ns.Events.On("OnPetEvolved", onLiveEvent)
        ns.Events.On("OnPetReleased", onLiveEvent)
        ns.Events.On("OnMilestoneUnlocked", onLiveEvent)
        ns.Events.On("OnCosmeticChanged", onLiveEvent)
        ns.Events.On("OnBackdropDiscovered", onLiveEvent)
    end
end

---@return any contentHost
function HubUI.GetContentHost()
    HubUI.Init()
    return contentHost
end

---@return AzerotchiHubTabId
function HubUI.GetActiveTab()
    return activeTab
end

---@param tabId AzerotchiHubTabId
function HubUI.SetActiveTab(tabId)
    HubUI.Init()
    activeTab = normalizeTab(tabId)
    for i = 1, #TABS do
        local td = TABS[i]
        local btn = tabButtons[td.id]
        if btn and btn.SetTabActive then
            btn:SetTabActive(td.id == activeTab)
        end
        local mod = getTabModule(td.id)
        if mod then
            if td.id == activeTab then
                if mod.Init then mod.Init(contentHost) end
                if mod.SetPanelVisible then mod.SetPanelVisible(true) end
            else
                if mod.SetPanelVisible then mod.SetPanelVisible(false) end
            end
        end
    end
    HubUI.Refresh()
end

function HubUI.Refresh()
    if not frame then
        return
    end
    syncHeaderSubtitle()
    local mod = getTabModule(activeTab)
    if mod and mod.Refresh then
        mod.Refresh()
    end
end

---@param tabId? AzerotchiHubTabId
function HubUI.Show(tabId)
    HubUI.Init()
    local target = tabId and normalizeTab(tabId) or activeTab
    HubUI.SetActiveTab(target)
    if frame then
        frame:Show()
    end
end

function HubUI.Hide()
    if frame then
        frame:Hide()
    end
end

---@param tabId? AzerotchiHubTabId
function HubUI.Toggle(tabId)
    if HubUI.IsShown() and (not tabId or normalizeTab(tabId) == activeTab) then
        HubUI.Hide()
    else
        HubUI.Show(tabId)
    end
end

---@return boolean
function HubUI.IsShown()
    return frame ~= nil and frame:IsShown() == true
end
