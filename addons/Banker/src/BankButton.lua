---@type string, BankerNS
local _, ns = ...

---@class BankerBankButton
local BankButton = {}
ns.BankButton = BankButton

local Safe = POBCore.Safe

local MAX_PREVIEW_ITEMS = 8
local BUTTON_SIZE = 26
local ICON_TEXTURE = "Interface\\AddOns\\Banker\\icon.tga"

---@type any
local depositButton = nil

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
                if not Safe.TryMethod(tooltip, "AddDoubleLine", row.label, "x" .. tostring(row.count), 1, 1, 1, 1, 1, 1) then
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

    Safe.TryMethod(tooltip, "Show")
end

---@param bankFrame any
---@return integer
local function resolveButtonFrameLevel(bankFrame)
    local maxLevel = 0
    local ok, level = Safe.TryMethod(bankFrame, "GetFrameLevel")
    if ok and type(level) == "number" then
        maxLevel = math.max(maxLevel, level)
    end
    local subframes = { bankFrame.NineSlice, bankFrame.TitleContainer, bankFrame.BankPanel }
    for i = 1, #subframes do
        local subOk, subLevel = Safe.TryMethod(subframes[i], "GetFrameLevel")
        if subOk and type(subLevel) == "number" then
            maxLevel = math.max(maxLevel, subLevel)
        end
    end
    return maxLevel + 10
end

---@param btn any
---@param bankFrame any
local function anchorButton(btn, bankFrame)
    Safe.TryMethod(btn, "ClearAllPoints")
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
---@param enabled boolean
local function applyVisualState(btn, enabled)
    Safe.TryMethod(btn, "SetEnabled", enabled)
    local icon = btn._icon
    Safe.TryMethod(icon, "SetDesaturated", not enabled)
    if enabled then
        Safe.TryMethod(icon, "SetVertexColor", 1, 1, 1, 1)
        Safe.TryMethod(btn._border, "SetVertexColor", 0.85, 0.70, 0.35, 1.0)
    else
        Safe.TryMethod(icon, "SetVertexColor", 0.55, 0.55, 0.55, 0.85)
        Safe.TryMethod(btn._border, "SetVertexColor", 0.42, 0.38, 0.32, 0.9)
    end
end

---@param btn any
---@param text string
local function setBadgeText(btn, text)
    btn._badgeText = text
    local badge = btn._countText
    Safe.TryMethod(badge, "SetText", text)
    Safe.TryMethod(badge, text ~= "" and "Show" or "Hide")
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
    Safe.TryMethod(btn, "RegisterForClicks", "LeftButtonUp")
    local okStrata, strata = Safe.TryMethod(bankFrame, "GetFrameStrata")
    if okStrata then
        Safe.TryMethod(btn, "SetFrameStrata", strata)
    end
    Safe.TryMethod(btn, "SetFrameLevel", resolveButtonFrameLevel(bankFrame))

    local okBg, bg = Safe.TryMethod(btn, "CreateTexture", nil, "BACKGROUND")
    if okBg and type(bg) == "table" then
        Safe.TryMethod(bg, "SetAllPoints", btn)
        Safe.TryMethod(bg, "SetColorTexture", 0.08, 0.07, 0.06, 0.92)
    end

    local okIcon, icon = Safe.TryMethod(btn, "CreateTexture", nil, "ARTWORK")
    if okIcon and type(icon) == "table" then
        Safe.TryMethod(icon, "SetPoint", "TOPLEFT", btn, "TOPLEFT", 2, -2)
        Safe.TryMethod(icon, "SetPoint", "BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
        Safe.TryMethod(icon, "SetTexture", ICON_TEXTURE)
        Safe.TryMethod(icon, "SetTexCoord", 0.07, 0.93, 0.07, 0.93)
        btn._icon = icon
    end

    local okBorder, border = Safe.TryMethod(btn, "CreateTexture", nil, "OVERLAY")
    if okBorder and type(border) == "table" then
        Safe.TryMethod(border, "SetTexture", "Interface\\Buttons\\UI-Quickslot2")
        Safe.TryMethod(border, "SetPoint", "TOPLEFT", btn, "TOPLEFT", -8, 8)
        Safe.TryMethod(border, "SetPoint", "BOTTOMRIGHT", btn, "BOTTOMRIGHT", 8, -8)
        btn._border = border
    end

    Safe.TryMethod(btn, "SetHighlightTexture", "Interface\\Buttons\\ButtonHilight-Square", "ADD")

    local okText, countText = Safe.TryMethod(btn, "CreateFontString", nil, "OVERLAY", "NumberFontNormalSmall")
    if okText and type(countText) == "table" then
        Safe.TryMethod(countText, "SetPoint", "BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
        Safe.TryMethod(countText, "SetJustifyH", "RIGHT")
        Safe.TryMethod(countText, "SetTextColor", 0.25, 1.0, 0.35)
        Safe.TryMethod(countText, "Hide")
        btn._countText = countText
    end

    btn:SetScript("OnMouseDown", function(self)
        local okEnabled, enabled = Safe.TryMethod(self, "IsEnabled")
        if okEnabled and not enabled then
            return
        end
        local btnIcon = self._icon
        if type(btnIcon) == "table" and type(btnIcon.SetPoint) == "function" then
            Safe.TryMethod(btnIcon, "ClearAllPoints")
            btnIcon:SetPoint("TOPLEFT", self, "TOPLEFT", 3, -3)
            btnIcon:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -1, 1)
        end
    end)

    btn:SetScript("OnMouseUp", function(self)
        local btnIcon = self._icon
        if type(btnIcon) == "table" and type(btnIcon.SetPoint) == "function" then
            Safe.TryMethod(btnIcon, "ClearAllPoints")
            btnIcon:SetPoint("TOPLEFT", self, "TOPLEFT", 2, -2)
            btnIcon:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -2, 2)
        end
    end)

    btn:SetScript("OnClick", function()
        ns.Depositor.DepositMatching()
    end)

    btn:SetScript("OnEnter", function(self)
        showButtonTooltip(self)
    end)

    btn:SetScript("OnLeave", function()
        Safe.TryMethod(_G.GameTooltip, "Hide")
    end)

    applyVisualState(btn, false)
    setBadgeText(btn, "")

    depositButton = btn
    return depositButton
end

function BankButton.Refresh()
    if not ns.Scanner.IsBankOpen() then
        Safe.TryMethod(depositButton, "Hide")
        return
    end

    local btn = BankButton.EnsureButton()
    if not btn then
        return
    end

    local bankFrame = _G.BankFrame
    if type(bankFrame) == "table" then
        anchorButton(btn, bankFrame)
        Safe.TryMethod(btn, "SetFrameLevel", resolveButtonFrameLevel(bankFrame))
    end

    Safe.TryMethod(btn, "Show")

    if ns.Depositor.IsDepositing() then
        setBadgeText(btn, "...")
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

    local okOwned, owned = Safe.TryMethod(_G.GameTooltip, "IsOwned", btn)
    if okOwned and owned then
        showButtonTooltip(btn)
    end
end

---@return any
function BankButton.GetButton()
    return depositButton
end

function BankButton.ResetForTest()
    depositButton = nil
end
