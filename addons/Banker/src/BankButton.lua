---@type string, BankerNS
local _, ns = ...

---@class BankerBankButton
local BankButton = {}
ns.BankButton = BankButton

local MAX_PREVIEW_ITEMS = 8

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

---@return any
function BankButton.EnsureButton()
    if depositButton then
        return depositButton
    end

    local bankFrame = _G.BankFrame
    if type(bankFrame) ~= "table" or type(_G.CreateFrame) ~= "function" then
        return nil
    end

    local btn = _G.CreateFrame("Button", "BankerDepositMatchingButton", bankFrame, "UIPanelButtonTemplate")
    if type(btn) ~= "table" then
        return nil
    end

    btn:SetSize(136, 22)
    btn:SetPoint("TOPLEFT", bankFrame, "TOPLEFT", 68, -31)
    if type(bankFrame.GetFrameStrata) == "function" and type(btn.SetFrameStrata) == "function" then
        btn:SetFrameStrata(bankFrame:GetFrameStrata())
    end
    if type(btn.SetFrameLevel) == "function" then
        btn:SetFrameLevel(resolveButtonFrameLevel(bankFrame))
    end
    btn:SetText("Deposit Matching")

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

    depositButton = btn
    return depositButton
end

function BankButton.Refresh()
    if not ns.Scanner.IsBankOpen() then
        if depositButton and type(depositButton.Hide) == "function" then
            depositButton:Hide()
        end
        return
    end

    local btn = BankButton.EnsureButton()
    if not btn then
        return
    end

    local bankFrame = _G.BankFrame
    if type(bankFrame) == "table" and type(btn.SetFrameLevel) == "function" then
        btn:SetFrameLevel(resolveButtonFrameLevel(bankFrame))
    end

    if type(btn.Show) == "function" then
        btn:Show()
    end

    if ns.Depositor.IsDepositing() then
        btn:SetText("Depositing...")
        if type(btn.SetEnabled) == "function" then
            btn:SetEnabled(false)
        end
    else
        local matches = ns.Depositor.GetDepositPreview()
        if #matches > 0 then
            btn:SetText(string.format("Deposit Matching (%d)", #matches))
            if type(btn.SetEnabled) == "function" then
                btn:SetEnabled(true)
            end
        else
            btn:SetText("Deposit Matching")
            if type(btn.SetEnabled) == "function" then
                btn:SetEnabled(false)
            end
        end
    end

    local tooltip = _G.GameTooltip
    if type(tooltip) == "table" and type(tooltip.IsOwned) == "function" and tooltip:IsOwned(btn) then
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
