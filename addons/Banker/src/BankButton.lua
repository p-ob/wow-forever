---@type string, BankerNS
local _, ns = ...

---@class BankerBankButton
local BankButton = {}
ns.BankButton = BankButton

local MAX_PREVIEW_ITEMS = 8
local BUTTON_SIZE = 22
local BORDER_INSET = 6
local ICON_TEXTURE = "Interface\\AddOns\\Banker\\icon.tga"
local UPGRADE_ICON_TEXTURE = "Interface\\Icons\\INV_Misc_Bag_08"

---@type any
local depositButton = nil
---@type any
local upgradeButton = nil

---@param matches BankerDepositEntry[]
---@return { label: string, count: integer }[] summary, integer totalItems
local function summarizeMatches(matches)
    local byID = {}
    local ordered = {}
    local totalItems = 0

    for i = 1, #matches do
        local entry = matches[i]
        totalItems = totalItems + entry.stackCount

        local existing = byID[entry.itemID]
        if existing then
            existing.count = existing.count + entry.stackCount
        else
            local label = entry.hyperlink or entry.itemName or ("Item #" .. tostring(entry.itemID))
            local row = {
                label = label,
                count = entry.stackCount,
            }
            byID[entry.itemID] = row
            ordered[#ordered + 1] = row
        end
    end

    return ordered, totalItems
end

---@param button any
local function showButtonTooltip(button)
    local tooltip = _G.GameTooltip
    if type(tooltip) ~= "table" or type(tooltip.SetOwner) ~= "function" then
        return
    end

    tooltip:SetOwner(button, "ANCHOR_TOP")
    tooltip:SetText("Banker: Deposit Matching", 1.0, 0.82, 0.0)
    tooltip:AddLine(
        "Deposits items from your bags that are already stored in your character bank.",
        1.0, 1.0, 1.0, true
    )

    if ns.Depositor.IsDepositing() then
        tooltip:AddLine(" ")
        tooltip:AddLine("Depositing matching items...", 0.7, 0.7, 0.7)
    elseif ns.BagUpgrader and ns.BagUpgrader.IsUpgrading() then
        tooltip:AddLine(" ")
        tooltip:AddLine("Waiting for bag upgrades to finish...", 0.7, 0.7, 0.7)
    else
        local matches, skippedFull = ns.Depositor.GetDepositPreview()
        tooltip:AddLine(" ")
        if #matches == 0 then
            if skippedFull > 0 then
                local stackWord = ns.Util.Pluralize(skippedFull, "stack")
                tooltip:AddLine(
                    string.format("Bank is full — %d matching %s cannot fit.", skippedFull, stackWord),
                    1.0, 0.5, 0.0
                )
            else
                tooltip:AddLine("No matching items in your bags.", 0.6, 0.6, 0.6)
            end
        else
            local summary, totalItems = summarizeMatches(matches)
            local stackWord = ns.Util.Pluralize(#matches, "stack")
            local itemWord = ns.Util.Pluralize(totalItems, "item")
            tooltip:AddLine(
                string.format("Ready to deposit: %d %s (%d %s)", totalItems, itemWord, #matches, stackWord),
                0.2, 1.0, 0.2
            )

            local limit = #summary
            if limit > MAX_PREVIEW_ITEMS then
                limit = MAX_PREVIEW_ITEMS
            end
            for i = 1, limit do
                local row = summary[i]
                if type(tooltip.AddDoubleLine) == "function" then
                    tooltip:AddDoubleLine(row.label, "x" .. tostring(row.count), 1, 1, 1, 1, 1, 1)
                else
                    tooltip:AddLine(row.label .. " x" .. tostring(row.count), 1, 1, 1)
                end
            end

            if #summary > MAX_PREVIEW_ITEMS then
                tooltip:AddLine(
                    string.format("...and %d more item types", #summary - MAX_PREVIEW_ITEMS),
                    0.7, 0.7, 0.7
                )
            end

            if skippedFull > 0 then
                local fullWord = ns.Util.Pluralize(skippedFull, "stack")
                tooltip:AddLine(
                    string.format("Bank full: %d matching %s won't fully fit.", skippedFull, fullWord),
                    1.0, 0.5, 0.0
                )
            end
        end
    end

    if type(tooltip.Show) == "function" then
        tooltip:Show()
    end
end

---@param button any
local function showUpgradeButtonTooltip(button)
    local tooltip = _G.GameTooltip
    if type(tooltip) ~= "table" or type(tooltip.SetOwner) ~= "function" then
        return
    end

    tooltip:SetOwner(button, "ANCHOR_TOP")
    tooltip:SetText("Banker: Upgrade Bags", 1.0, 0.82, 0.0)
    tooltip:AddLine(
        "Replaces smaller equipped inventory and bank bags with larger bags from your inventory or bank.",
        1.0, 1.0, 1.0, true
    )

    if ns.BagUpgrader.IsUpgrading() then
        tooltip:AddLine(" ")
        tooltip:AddLine("Upgrading bags...", 0.7, 0.7, 0.7)
    elseif ns.Depositor and ns.Depositor.IsDepositing() then
        tooltip:AddLine(" ")
        tooltip:AddLine("Waiting for deposit matching to finish...", 0.7, 0.7, 0.7)
    else
        local plans = ns.BagUpgrader.PlanUpgrades("all")
        tooltip:AddLine(" ")
        if #plans == 0 then
            tooltip:AddLine("No bag upgrades found.", 0.6, 0.6, 0.6)
        else
            local word = ns.Util.Pluralize(#plans, "upgrade")
            tooltip:AddLine(
                string.format("Ready to apply %d bag %s:", #plans, word),
                0.2, 1.0, 0.2
            )
            local limit = #plans
            if limit > MAX_PREVIEW_ITEMS then
                limit = MAX_PREVIEW_ITEMS
            end
            for i = 1, limit do
                tooltip:AddLine(ns.BagUpgrader.FormatPlanLine(plans[i]), 1, 1, 1)
            end
            if #plans > MAX_PREVIEW_ITEMS then
                tooltip:AddLine(
                    string.format("...and %d more", #plans - MAX_PREVIEW_ITEMS),
                    0.7, 0.7, 0.7
                )
            end
        end
    end

    if type(tooltip.Show) == "function" then
        tooltip:Show()
    end
end

---@param bankFrame any
---@return integer
local function resolveButtonFrameLevel(bankFrame)
    local maxLevel = 0
    if type(bankFrame.GetFrameLevel) == "function" then
        maxLevel = math.max(maxLevel, bankFrame:GetFrameLevel() or 0)
    end
    local subframes = { bankFrame.NineSlice, bankFrame.TitleContainer, bankFrame.BankPanel }
    for i = 1, #subframes do
        local sub = subframes[i]
        if type(sub) == "table" and type(sub.GetFrameLevel) == "function" then
            maxLevel = math.max(maxLevel, sub:GetFrameLevel() or 0)
        end
    end
    return maxLevel + 10
end

---@param btn any
---@param bankFrame any
local function anchorButton(btn, bankFrame)
    if type(btn.ClearAllPoints) == "function" then
        btn:ClearAllPoints()
    end
    local searchBox = _G["BankItemSearchBox"]
        or (type(bankFrame) == "table" and bankFrame.BankItemSearchBox)
        or nil
    if type(searchBox) == "table" then
        btn:SetPoint("RIGHT", searchBox, "LEFT", -6, 0)
    else
        btn:SetPoint("TOPLEFT", bankFrame, "TOPLEFT", 68, -29)
    end
end

---@param btn any
---@param bankFrame any
local function anchorUpgradeButton(btn, bankFrame)
    if type(btn.ClearAllPoints) == "function" then
        btn:ClearAllPoints()
    end
    if type(depositButton) == "table" then
        btn:SetPoint("RIGHT", depositButton, "LEFT", -4, 0)
    else
        btn:SetPoint("TOPLEFT", bankFrame, "TOPLEFT", 38, -29)
    end
end

---@param btn any
---@param enabled boolean
local function applyVisualState(btn, enabled)
    if type(btn.SetEnabled) == "function" then
        btn:SetEnabled(enabled)
    end
    local icon = btn._icon
    if type(icon) == "table" then
        if type(icon.SetDesaturated) == "function" then
            icon:SetDesaturated(not enabled)
        end
        if type(icon.SetVertexColor) == "function" then
            if enabled then
                icon:SetVertexColor(1, 1, 1, 1)
            else
                icon:SetVertexColor(0.55, 0.55, 0.55, 0.85)
            end
        end
    end
    local border = btn._border
    if type(border) == "table" and type(border.SetVertexColor) == "function" then
        if enabled then
            border:SetVertexColor(0.85, 0.70, 0.35, 1.0)
        else
            border:SetVertexColor(0.42, 0.38, 0.32, 0.9)
        end
    end
end

---@param btn any
---@param text string
local function setBadgeText(btn, text)
    btn._badgeText = text
    local badge = btn._countText
    if type(badge) == "table" then
        if type(badge.SetText) == "function" then
            badge:SetText(text)
        end
        if text ~= "" then
            if type(badge.Show) == "function" then
                badge:Show()
            end
        elseif type(badge.Hide) == "function" then
            badge:Hide()
        end
    end
end

---@return any
function BankButton.EnsureButton()
    if depositButton then
        return depositButton
    end

    local bankFrame = _G.BankFrame
    if type(bankFrame) ~= "table" or type(_G.CreateFrame) ~= "function" then
        return nil
    end

    local btn = _G.CreateFrame("Button", "BankerDepositMatchingButton", bankFrame)
    if type(btn) ~= "table" then
        return nil
    end

    btn:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    anchorButton(btn, bankFrame)
    if type(btn.RegisterForClicks) == "function" then
        btn:RegisterForClicks("LeftButtonUp")
    end
    if type(bankFrame.GetFrameStrata) == "function" and type(btn.SetFrameStrata) == "function" then
        btn:SetFrameStrata(bankFrame:GetFrameStrata())
    end
    if type(btn.SetFrameLevel) == "function" then
        btn:SetFrameLevel(resolveButtonFrameLevel(bankFrame))
    end

    if type(btn.CreateTexture) == "function" then
        local bg = btn:CreateTexture(nil, "BACKGROUND")
        if type(bg) == "table" then
            if type(bg.SetAllPoints) == "function" then
                bg:SetAllPoints(btn)
            end
            if type(bg.SetColorTexture) == "function" then
                bg:SetColorTexture(0.08, 0.07, 0.06, 0.92)
            end
        end

        local icon = btn:CreateTexture(nil, "ARTWORK")
        if type(icon) == "table" then
            if type(icon.SetPoint) == "function" then
                icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
                icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
            end
            if type(icon.SetTexture) == "function" then
                icon:SetTexture(ICON_TEXTURE)
            end
            if type(icon.SetTexCoord) == "function" then
                icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            end
            btn._icon = icon
        end

        local border = btn:CreateTexture(nil, "OVERLAY")
        if type(border) == "table" then
            if type(border.SetTexture) == "function" then
                border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
            end
            if type(border.SetPoint) == "function" then
                border:SetPoint("TOPLEFT", btn, "TOPLEFT", -BORDER_INSET, BORDER_INSET)
                border:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", BORDER_INSET, -BORDER_INSET)
            end
            btn._border = border
        end
    end

    if type(btn.SetHighlightTexture) == "function" then
        btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    end

    if type(btn.CreateFontString) == "function" then
        local countText = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        if type(countText) == "table" then
            if type(countText.SetPoint) == "function" then
                countText:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
            end
            if type(countText.SetJustifyH) == "function" then
                countText:SetJustifyH("RIGHT")
            end
            if type(countText.SetTextColor) == "function" then
                countText:SetTextColor(0.25, 1.0, 0.35)
            end
            if type(countText.Hide) == "function" then
                countText:Hide()
            end
            btn._countText = countText
        end
    end

    btn:SetScript("OnMouseDown", function(self)
        local icon = self._icon
        if type(icon) == "table" and type(icon.SetPoint) == "function" and (type(self.IsEnabled) ~= "function" or self:IsEnabled()) then
            if type(icon.ClearAllPoints) == "function" then
                icon:ClearAllPoints()
            end
            icon:SetPoint("TOPLEFT", self, "TOPLEFT", 3, -3)
            icon:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -1, 1)
        end
    end)

    btn:SetScript("OnMouseUp", function(self)
        local icon = self._icon
        if type(icon) == "table" and type(icon.SetPoint) == "function" then
            if type(icon.ClearAllPoints) == "function" then
                icon:ClearAllPoints()
            end
            icon:SetPoint("TOPLEFT", self, "TOPLEFT", 2, -2)
            icon:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -2, 2)
        end
    end)

    btn:SetScript("OnClick", function()
        ns.Depositor.DepositMatching()
    end)

    btn:SetScript("OnEnter", function(self)
        showButtonTooltip(self)
    end)

    btn:SetScript("OnLeave", function()
        local tooltip = _G.GameTooltip
        if type(tooltip) == "table" and type(tooltip.Hide) == "function" then
            tooltip:Hide()
        end
    end)

    applyVisualState(btn, false)
    setBadgeText(btn, "")

    depositButton = btn
    return depositButton
end

---@return any
function BankButton.EnsureUpgradeButton()
    if upgradeButton then
        return upgradeButton
    end

    local bankFrame = _G.BankFrame
    if type(bankFrame) ~= "table" or type(_G.CreateFrame) ~= "function" then
        return nil
    end

    local btn = _G.CreateFrame("Button", "BankerUpgradeBagsButton", bankFrame)
    if type(btn) ~= "table" then
        return nil
    end

    btn:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    anchorUpgradeButton(btn, bankFrame)
    if type(btn.RegisterForClicks) == "function" then
        btn:RegisterForClicks("LeftButtonUp")
    end
    if type(bankFrame.GetFrameStrata) == "function" and type(btn.SetFrameStrata) == "function" then
        btn:SetFrameStrata(bankFrame:GetFrameStrata())
    end
    if type(btn.SetFrameLevel) == "function" then
        btn:SetFrameLevel(resolveButtonFrameLevel(bankFrame))
    end

    if type(btn.CreateTexture) == "function" then
        local bg = btn:CreateTexture(nil, "BACKGROUND")
        if type(bg) == "table" then
            if type(bg.SetAllPoints) == "function" then
                bg:SetAllPoints(btn)
            end
            if type(bg.SetColorTexture) == "function" then
                bg:SetColorTexture(0.08, 0.07, 0.06, 0.92)
            end
        end

        local icon = btn:CreateTexture(nil, "ARTWORK")
        if type(icon) == "table" then
            if type(icon.SetPoint) == "function" then
                icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
                icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
            end
            if type(icon.SetTexture) == "function" then
                icon:SetTexture(UPGRADE_ICON_TEXTURE)
            end
            if type(icon.SetTexCoord) == "function" then
                icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            end
            btn._icon = icon
        end

        local border = btn:CreateTexture(nil, "OVERLAY")
        if type(border) == "table" then
            if type(border.SetTexture) == "function" then
                border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
            end
            if type(border.SetPoint) == "function" then
                border:SetPoint("TOPLEFT", btn, "TOPLEFT", -BORDER_INSET, BORDER_INSET)
                border:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", BORDER_INSET, -BORDER_INSET)
            end
            btn._border = border
        end
    end

    if type(btn.SetHighlightTexture) == "function" then
        btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    end

    if type(btn.CreateFontString) == "function" then
        local countText = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        if type(countText) == "table" then
            if type(countText.SetPoint) == "function" then
                countText:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
            end
            if type(countText.SetJustifyH) == "function" then
                countText:SetJustifyH("RIGHT")
            end
            if type(countText.SetTextColor) == "function" then
                countText:SetTextColor(0.25, 1.0, 0.35)
            end
            if type(countText.Hide) == "function" then
                countText:Hide()
            end
            btn._countText = countText
        end
    end

    btn:SetScript("OnMouseDown", function(self)
        local icon = self._icon
        if type(icon) == "table" and type(icon.SetPoint) == "function" and (type(self.IsEnabled) ~= "function" or self:IsEnabled()) then
            if type(icon.ClearAllPoints) == "function" then
                icon:ClearAllPoints()
            end
            icon:SetPoint("TOPLEFT", self, "TOPLEFT", 3, -3)
            icon:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -1, 1)
        end
    end)

    btn:SetScript("OnMouseUp", function(self)
        local icon = self._icon
        if type(icon) == "table" and type(icon.SetPoint) == "function" then
            if type(icon.ClearAllPoints) == "function" then
                icon:ClearAllPoints()
            end
            icon:SetPoint("TOPLEFT", self, "TOPLEFT", 2, -2)
            icon:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -2, 2)
        end
    end)

    btn:SetScript("OnClick", function()
        ns.BagUpgrader.UpgradeBags("all")
    end)

    btn:SetScript("OnEnter", function(self)
        showUpgradeButtonTooltip(self)
    end)

    btn:SetScript("OnLeave", function()
        local tooltip = _G.GameTooltip
        if type(tooltip) == "table" and type(tooltip.Hide) == "function" then
            tooltip:Hide()
        end
    end)

    applyVisualState(btn, false)
    setBadgeText(btn, "")

    upgradeButton = btn
    return upgradeButton
end

function BankButton.Refresh()
    local buttonsEnabled = (not ns.Store or not ns.Store.GetSetting) or ns.Store.GetSetting("showBankButtons")
    if not ns.Scanner.IsBankOpen() or not buttonsEnabled then
        if depositButton and type(depositButton.Hide) == "function" then
            depositButton:Hide()
        end
        if upgradeButton and type(upgradeButton.Hide) == "function" then
            upgradeButton:Hide()
        end
        return
    end

    local btn = BankButton.EnsureButton()
    if not btn then
        return
    end

    local bankFrame = _G.BankFrame
    if type(bankFrame) == "table" then
        anchorButton(btn, bankFrame)
        if type(btn.SetFrameLevel) == "function" then
            btn:SetFrameLevel(resolveButtonFrameLevel(bankFrame))
        end
    end

    if type(btn.Show) == "function" then
        btn:Show()
    end

    if ns.Depositor.IsDepositing() then
        setBadgeText(btn, "...")
        applyVisualState(btn, false)
    elseif ns.BagUpgrader and ns.BagUpgrader.IsUpgrading() then
        setBadgeText(btn, "")
        applyVisualState(btn, false)
    else
        local matches = ns.Depositor.GetDepositPreview()
        if #matches > 0 then
            setBadgeText(btn, tostring(#matches))
            applyVisualState(btn, true)
        else
            setBadgeText(btn, "")
            applyVisualState(btn, false)
        end
    end

    local upBtn = BankButton.EnsureUpgradeButton()
    if upBtn then
        if type(bankFrame) == "table" then
            anchorUpgradeButton(upBtn, bankFrame)
            if type(upBtn.SetFrameLevel) == "function" then
                upBtn:SetFrameLevel(resolveButtonFrameLevel(bankFrame))
            end
        end

        if type(upBtn.Show) == "function" then
            upBtn:Show()
        end

        if ns.BagUpgrader.IsUpgrading() then
            setBadgeText(upBtn, "...")
            applyVisualState(upBtn, false)
        elseif ns.Depositor and ns.Depositor.IsDepositing() then
            setBadgeText(upBtn, "")
            applyVisualState(upBtn, false)
        else
            local plans = ns.BagUpgrader.PlanUpgrades("all")
            if #plans > 0 then
                setBadgeText(upBtn, tostring(#plans))
                applyVisualState(upBtn, true)
            else
                setBadgeText(upBtn, "")
                applyVisualState(upBtn, false)
            end
        end
    end

    local tooltip = _G.GameTooltip
    if type(tooltip) == "table" and type(tooltip.IsOwned) == "function" then
        if tooltip:IsOwned(btn) then
            showButtonTooltip(btn)
        elseif upBtn and tooltip:IsOwned(upBtn) then
            showUpgradeButtonTooltip(upBtn)
        end
    end
end

---@return any
function BankButton.GetButton()
    return depositButton
end

---@return any
function BankButton.GetUpgradeButton()
    return upgradeButton
end

function BankButton.ResetForTest()
    depositButton = nil
    upgradeButton = nil
end
