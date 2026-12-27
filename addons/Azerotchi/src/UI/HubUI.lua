---@type string, AzerotchiNS
local _, ns = ...

local C = ns.C
local EV = C.EVENT

---@type AzerotchiHubUIModule
---@diagnostic disable-next-line: missing-fields
local HubUI = {}
ns.HubUI = HubUI

local HUB_W = 610
local HUB_H = 458
local TAB_SIZE = 38
local TAB_GAP = 8

---@type { id: AzerotchiHubTabId, label: string, tip: string, iconKind: "overlay"|"cosmetic"|"shell", iconId?: string }[]
local TABS = {
    {
        id = "wardrobe",
        label = "Companion",
        tip = "Check your companion's wellness, stats, and wearable gear.",
        iconKind = "overlay",
        iconId = "gear_tank",
    },
    {
        id = "shell",
        label = "Shell & Scenery",
        tip = "Customize your heirloom shell finish and travel backdrops.",
        iconKind = "shell",
    },
    {
        id = "milestones",
        label = "Milestones",
        tip = "Browse earned, in-progress, and secret companion milestones.",
        iconKind = "overlay",
        iconId = "star",
    },
    {
        id = "journal",
        label = "Journal",
        tip = "Read your companion's timestamped adventure and care log.",
        iconKind = "overlay",
        iconId = "quest",
    },
    {
        id = "playmates",
        label = "Playmates",
        tip = "Browse nearby companions, your visitor guestbook, and fun visit stats.",
        iconKind = "overlay",
        iconId = "heart",
    },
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
    if tabId == "wardrobe" or tabId == "shell" or tabId == "milestones" or tabId == "journal" or tabId == "playmates" then
        return tabId
    end
    return "wardrobe"
end

---@param tabId AzerotchiHubTabId
local function getTabDef(tabId)
    for i = 1, #TABS do
        if TABS[i].id == tabId then
            return TABS[i]
        end
    end
    return TABS[1]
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
    elseif tabId == "playmates" then
        return ns.PlaymatesUI
    end
    return nil
end

local function syncHeaderSubtitle()
    if titleFS then
        local td = getTabDef(activeTab)
        titleFS:SetText("Pet Info  |cff9d8c78—|r  |cffffe270" .. td.label .. "|r")
    end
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
        local petId = ns.JournalUI and ns.JournalUI.GetPetId and ns.JournalUI.GetPetId() or nil
        local pet = (petId and ns.Store and ns.Store.GetPet and ns.Store.GetPet(petId))
            or (ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet())
            or nil
        if pet then
            local n = (type(pet.log) == "table") and #pet.log or 0
            countFS:SetText("|cffd2bfa0" .. tostring(n) .. (n == 1 and " entry" or " entries") .. "|r")
            return
        end
    elseif activeTab == "playmates" then
        local scope = ns.PlaymatesUI and ns.PlaymatesUI.GetScopeFilter and ns.PlaymatesUI.GetScopeFilter() or "all"
        if scope == "guestbook" then
            local entries = (ns.Store and ns.Store.GetGuestbookEntries and ns.Store.GetGuestbookEntries()) or {}
            local n = #entries
            countFS:SetText("|cffffe270" .. tostring(n) .. "|r " .. (n == 1 and "Visitor" or "Visitors"))
            return
        end
        local n = ns.Comm and ns.Comm.GetPeerCount and ns.Comm.GetPeerCount() or 0
        countFS:SetText("|cffffe270" .. tostring(n) .. "|r " .. (n == 1 and "Playmate" or "Playmates"))
        return
    end
    countFS:SetText("")
end

function HubUI.RefreshHeader()
    if not frame then
        return
    end
    syncHeaderSubtitle()
end

---@param parent any
---@param td { id: AzerotchiHubTabId, label: string, tip: string, iconKind: "overlay"|"cosmetic"|"shell", iconId?: string }
---@param index integer
local function createVerticalIconTab(parent, td, index)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(TAB_SIZE, TAB_SIZE)
    btn:SetPoint("TOPLEFT", parent, "TOPRIGHT", -2, -(44 + (index - 1) * (TAB_SIZE + TAB_GAP)))

    local P = ns.ThemeUI.PALETTE
    local border = btn:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints(btn)
    border:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 0.95)

    local bg = btn:CreateTexture(nil, "BORDER")
    bg:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, -2)
    bg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
    ns.ThemeUI.ApplyVerticalGradient(bg, P.tabInactiveTop, P.tabInactiveBot)

    -- Left recess shadow seam on inactive tabs; hidden when active so active tab bridges cleanly into frame
    local seam = btn:CreateTexture(nil, "ARTWORK", nil, 0)
    seam:SetPoint("TOPLEFT", bg, "TOPLEFT", 0, 0)
    seam:SetPoint("BOTTOMLEFT", bg, "BOTTOMLEFT", 0, 0)
    seam:SetWidth(3)
    seam:SetColorTexture(0.02, 0.015, 0.015, 0.58)

    local topSheen = btn:CreateTexture(nil, "ARTWORK", nil, 1)
    topSheen:SetPoint("TOPLEFT", bg, "TOPLEFT", 0, 0)
    topSheen:SetPoint("TOPRIGHT", bg, "TOPRIGHT", 0, 0)
    topSheen:SetHeight(1)
    topSheen:SetColorTexture(1.0, 0.88, 0.56, 0.25)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(bg)
    hl:SetColorTexture(0.96, 0.80, 0.38, 0.22)

    local icon = btn:CreateTexture(nil, "ARTWORK", nil, 2)
    icon:SetSize(26, 26)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
    if td.iconKind == "shell" then
        local sf = ns.Assets and ns.Assets.GetShellFinishDef and ns.Assets.GetShellFinishDef("bronze") or nil
        if sf and sf.texture then
            icon:SetTexture(sf.texture, "CLAMP", "CLAMP", "LINEAR")
        end
    elseif td.iconKind == "overlay" and td.iconId and ns.Assets and ns.Assets.GetOverlayTexCoords then
        local tex, u1, u2, v1, v2, oFilter = ns.Assets.GetOverlayTexCoords(td.iconId)
        if tex then
            icon:SetTexture(tex, "CLAMP", "CLAMP", oFilter or "NEAREST")
            icon:SetTexCoord(u1, u2, v1, v2)
        end
    end

    btn._border = border
    btn._bg = bg
    btn._seam = seam
    btn._icon = icon
    btn._tabId = td.id

    btn.SetTabActive = function(self, active)
        if active then
            self._border:SetColorTexture(0.95, 0.80, 0.34, 1.0)
            ns.ThemeUI.ApplyVerticalGradient(self._bg, P.tabActiveTop, P.tabActiveBot)
            if self._seam then self._seam:Hide() end
            if self._icon and self._icon.SetAlpha then self._icon:SetAlpha(1.0) end
        else
            self._border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.90)
            ns.ThemeUI.ApplyVerticalGradient(self._bg, P.tabInactiveTop, P.tabInactiveBot)
            if self._seam then self._seam:Show() end
            if self._icon and self._icon.SetAlpha then self._icon:SetAlpha(0.62) end
        end
    end

    btn:SetScript("OnClick", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        HubUI.SetActiveTab(td.id)
    end)
    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(td.label, 1, 0.88, 0.45)
        GameTooltip:AddLine(td.tip, 0.9, 0.9, 0.9, true)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    return btn
end

local function buildFrame()
    local f = CreateFrame("Frame", "AzerotchiHubFrame", UIParent)
    f:SetSize(HUB_W, HUB_H)
    f:SetPoint("CENTER", UIParent, "CENTER", -16, 12)
    f:SetFrameStrata("DIALOG")
    if f.SetToplevel then f:SetToplevel(true) end
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetScript("OnShow", function()
        local mod = getTabModule(activeTab)
        if mod then
            if mod.SetPanelVisible then
                mod.SetPanelVisible(true)
            end
            if mod.Refresh then
                mod.Refresh()
            end
        end
    end)
    f:SetScript("OnHide", function()
        local mod = getTabModule(activeTab)
        if mod and mod.SetPanelVisible then
            mod.SetPanelVisible(false)
        end
    end)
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
    titleFS:SetText("Pet Info")

    countFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countFS:SetPoint("RIGHT", headerBg, "RIGHT", -34, 0)
    countFS:SetJustifyH("RIGHT")
    countFS:SetText("")
    f._countFS = countFS

    -- WoW-style vertical icon tabs docked along the right edge
    tabButtons = {}
    for i = 1, #TABS do
        local td = TABS[i]
        tabButtons[td.id] = createVerticalIconTab(f, td, i)
    end
    f._tabButtons = tabButtons

    -- Shared inner content host where each tab mounts its panel
    contentHost = CreateFrame("Frame", "AzerotchiHubContent", f)
    contentHost:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -40)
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
        ns.Events.On(EV.ON_CARE, onLiveEvent)
        ns.Events.On(EV.ON_PET_HATCHED, onLiveEvent)
        ns.Events.On(EV.ON_PET_EVOLVED, onLiveEvent)
        ns.Events.On(EV.ON_PET_RELEASED, onLiveEvent)
        ns.Events.On(EV.ON_MILESTONE_UNLOCKED, onLiveEvent)
        ns.Events.On(EV.ON_COSMETIC_CHANGED, onLiveEvent)
        ns.Events.On(EV.ON_BACKDROP_DISCOVERED, onLiveEvent)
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
    if ns.Assets and ns.Assets.GetOverlayTexCoords then
        for i = 1, #TABS do
            local td = TABS[i]
            local btn = tabButtons[td.id]
            if td.iconKind == "overlay" and td.iconId and btn and btn._icon then
                local tex, u1, u2, v1, v2, oFilter = ns.Assets.GetOverlayTexCoords(td.iconId)
                if tex then
                    btn._icon:SetTexture(tex, "CLAMP", "CLAMP", oFilter or "NEAREST")
                    btn._icon:SetTexCoord(u1, u2, v1, v2)
                end
            end
        end
    end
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
        if frame.Raise then frame:Raise() end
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
