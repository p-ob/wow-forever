---@type string, SquawkerNS
local _, ns = ...

local Theme = ns.Theme
local Util = ns.Util
local Store = ns.Store
local Widgets = ns.Widgets
local ChatWindow = ns.UI.ChatWindow --[[@as SquawkerChatWindow]]
local ChatUI = ns._ChatUI
local ui = ChatUI.ui
local state = ChatUI.state

local LOOT_ROW_HEIGHT = 34
local ROLL_ROW_HEIGHT = 20

ChatUI.PARTY_LOOT_FILTERS = {
    { minQ = 2, label = "Uncommon+", hex = "1eff00" },
    { minQ = 3, label = "Rare+", hex = "0070dd" },
    { minQ = 4, label = "Epic+", hex = "a335ee" },
}

---@class SquawkerPartyLootRow: Button
---@field bg Texture
---@field hoverBg Texture
---@field divider Texture
---@field treeLine Texture
---@field expandLabel FontString
---@field expandArrow? Texture
---@field icon Texture
---@field itemText FontString
---@field outcomeText FontString
---@field lootItem? SquawkerPartyLootItem
---@field rollEntry? SquawkerPartyLootRoll
---@field isRollSubRow? boolean
---@field _hoveringLink? boolean
---@field _lastLinkClick? number

---@param rollType? string
---@param rollVal? integer
---@return string
local function formatRollBadge(rollType, rollVal)
    local numStr = rollVal and (" " .. tostring(rollVal)) or ""
    if rollType == "need" then
        return "|cff40ff40Need" .. numStr .. "|r"
    elseif rollType == "greed" then
        return "|cffffd100Greed" .. numStr .. "|r"
    elseif rollType == "disenchant" then
        return "|cffc080ffDE" .. numStr .. "|r"
    elseif rollType == "transmog" then
        return "|cffff80ffTmog" .. numStr .. "|r"
    elseif rollType == "pass" then
        return "|cff7c8798Passed|r"
    elseif rollType == "all_passed" then
        return "|cff7c8798All Passed|r"
    end
    return "|cff9aa4b4Looted|r"
end

---@param item SquawkerPartyLootItem
---@param party? SquawkerPartyThread
local function openLootItemContextMenu(item, party)
    ---@type SquawkerContextMenuItem[]
    local items = {
        {
            label = "Copy Item Name",
            onClick = function()
                if ns.UI and ns.UI.CopyDialog then
                    ns.UI.CopyDialog.Show(item.itemName or Util.StripChatFormatting(item.itemLink), "Copy Item Name (Ctrl+C)")
                end
            end,
        },
    }
    if party and party.active and item.itemLink and item.itemLink ~= "" then
        table.insert(items, {
            label = "Insert Link into Party Chat",
            onClick = function()
                if ui.composeInput and ui.inputWrap and ui.inputWrap:IsShown() then
                    ui.composeInput:SetFocus()
                    ui.composeInput:Insert(item.itemLink .. " ")
                    if ui.composePlaceholder then
                        ui.composePlaceholder:Hide()
                    end
                    if ChatUI.SaveCurrentDraft then
                        ChatUI.SaveCurrentDraft()
                    end
                end
            end,
        })
    end
    if item.winnerKey then
        table.insert(items, {
            label = "View Winner Profile",
            onClick = function()
                if ns.UI and ns.UI.OpenPlayerProfile then
                    ns.UI.OpenPlayerProfile(item.winnerKey)
                end
            end,
        })
    end
    Widgets.ShowContextMenu(item.itemName or "Loot Item", items)
end

---@param index integer
---@return SquawkerPartyLootRow
local function getOrCreateLootRow(index)
    local row = state.partyLootPool[index]
    if row then
        return row
    end

    row = CreateFrame("Button", nil, ui.partyLootChild) --[[@as SquawkerPartyLootRow]]
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    bg:SetColorTexture(0, 0, 0, 0)
    row.bg = bg

    local hoverBg = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    hoverBg:SetAllPoints(row)
    Widgets.SetColor(hoverBg, Theme.ROW_HOVER)
    hoverBg:Hide()
    row.hoverBg = hoverBg

    local treeLine = row:CreateTexture(nil, "ARTWORK")
    treeLine:SetSize(1, ROLL_ROW_HEIGHT)
    treeLine:SetPoint("LEFT", row, "LEFT", 14, 0)
    Widgets.SetColor(treeLine, Theme.BORDER_SUBTLE)
    treeLine:Hide()
    row.treeLine = treeLine

    local expandLabel = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    expandLabel:SetPoint("LEFT", row, "LEFT", 4, 0)
    expandLabel:SetWidth(12)
    expandLabel:SetJustifyH("CENTER")
    expandLabel:SetTextColor(0.84, 0.76, 0.56)
    row.expandLabel = expandLabel

    local expandArrow = Widgets.CreateChevronTexture(row, 9, "right")
    expandArrow:SetPoint("LEFT", row, "LEFT", 6, 0)
    if expandArrow.SetVertexColor then
        expandArrow:SetVertexColor(0.84, 0.76, 0.56, 0.92)
    end
    expandArrow:Hide()
    row.expandArrow = expandArrow

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    icon:SetPoint("LEFT", row, "LEFT", 18, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local outcomeText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Widgets.SetFontSize(outcomeText, 11)
    outcomeText:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    outcomeText:SetJustifyH("RIGHT")
    outcomeText:SetWordWrap(false)
    row.outcomeText = outcomeText

    local itemText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    Widgets.SetFontSize(itemText, 12)
    itemText:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    itemText:SetPoint("RIGHT", outcomeText, "LEFT", -8, 0)
    itemText:SetJustifyH("LEFT")
    itemText:SetWordWrap(false)
    row.itemText = itemText

    local divider = row:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 4, 0)
    divider:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, 0)
    divider:SetHeight(1)
    Widgets.SetColor(divider, Theme.DIVIDER)
    row.divider = divider

    row:SetScript("OnEnter", function(self)
        self.hoverBg:Show()
        if not self._hoveringLink and not self.isRollSubRow and self.lootItem and self.lootItem.expired and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Loot Roll Unresolved", 0.96, 0.56, 0.28)
            GameTooltip:AddLine("This roll started in-game but never received a winner or pass result from the server. The roll may have timed out, been cancelled, or bugged out.", 0.88, 0.84, 0.76, true)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function(self)
        self._hoveringLink = false
        self.hoverBg:Hide()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    Widgets.AttachChatHyperlinks(row)

    row:SetScript("OnClick", function(self, button)
        if self._lastLinkClick and (GetTime() - self._lastLinkClick) < 0.1 then
            return
        end
        if self.isRollSubRow and self.rollEntry then
            if self.rollEntry.playerKey and ns.UI and ns.UI.OpenPlayerProfile then
                ns.UI.OpenPlayerProfile(self.rollEntry.playerKey)
            end
            return
        end
        if not self.lootItem then
            return
        end
        if button == "RightButton" then
            local kind, val = ChatUI.ParseThreadId(state.activeThreadId)
            local party = (kind == "party") and Store.GetPartyById(val) or nil
            openLootItemContextMenu(self.lootItem, party)
        elseif self.lootItem.rolls and #self.lootItem.rolls > 0 then
            state.expandedPartyLoot[self.lootItem.id] = not state.expandedPartyLoot[self.lootItem.id]
            ChatWindow.Refresh()
        end
    end)

    state.partyLootPool[index] = row
    return row
end

---@param rightPane Frame
function ChatUI.BuildPartyLootPane(rightPane)
    local lootPane = CreateFrame("Frame", nil, rightPane)
    Widgets.StylePanel(lootPane, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)
    lootPane:Hide()
    ui.partyLootPane = lootPane

    -- Compact loot winner tally strip (shown when at least 1 drop has a winner)
    local tallyBar = CreateFrame("Frame", nil, lootPane)
    tallyBar:SetPoint("TOPLEFT", lootPane, "TOPLEFT", 4, -3)
    tallyBar:SetPoint("TOPRIGHT", lootPane, "TOPRIGHT", -4, -3)
    tallyBar:SetHeight(20)
    tallyBar:EnableMouse(true)
    tallyBar:Hide()
    ui.partyLootTallyBar = tallyBar

    local tallyText = tallyBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Widgets.SetFontSize(tallyText, 11)
    tallyText:SetPoint("LEFT", tallyBar, "LEFT", 4, 0)
    tallyText:SetPoint("RIGHT", tallyBar, "RIGHT", -4, 0)
    tallyText:SetJustifyH("LEFT")
    tallyText:SetWordWrap(false)
    ui.partyLootTallyText = tallyText

    local tallyDiv = tallyBar:CreateTexture(nil, "ARTWORK")
    tallyDiv:SetPoint("BOTTOMLEFT", tallyBar, "BOTTOMLEFT", 0, 0)
    tallyDiv:SetPoint("BOTTOMRIGHT", tallyBar, "BOTTOMRIGHT", 0, 0)
    tallyDiv:SetHeight(1)
    Widgets.SetColor(tallyDiv, Theme.DIVIDER)

    tallyBar:SetScript("OnEnter", function(self)
        if not GameTooltip or not self._tally or #self._tally == 0 then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:AddLine("Loot Tally (Current Filter)", 1, 0.92, 0.72)
        for i = 1, #self._tally do
            local e = self._tally[i]
            local details = {}
            if e.needCount > 0 then
                table.insert(details, "|cff40ff40" .. e.needCount .. " Need|r")
            end
            if e.greedCount > 0 then
                table.insert(details, "|cffffd100" .. e.greedCount .. " Greed|r")
            end
            local other = e.count - e.needCount - e.greedCount
            if other > 0 then
                table.insert(details, other .. " Other")
            end
            local right = tostring(e.count) .. (#details > 0 and (" (" .. table.concat(details, ", ") .. ")") or "")
            GameTooltip:AddDoubleLine(Util.ColorizeName(e.name, e.class), right, 1, 1, 1, 0.9, 0.88, 0.82)
        end
        GameTooltip:Show()
    end)
    tallyBar:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    local listWrap = CreateFrame("Frame", nil, lootPane)
    listWrap:SetPoint("TOPLEFT", lootPane, "TOPLEFT", 0, 0)
    listWrap:SetPoint("BOTTOMRIGHT", lootPane, "BOTTOMRIGHT", 0, 0)
    ui.partyLootListWrap = listWrap

    ui.partyLootScroll, ui.partyLootChild, ui.partyLootTrack, ui.updatePartyLootScroll = Widgets.CreateScrollPane(listWrap, {
        trackWidth = 6,
        right = -10,
        childWidth = 340,
        wheelStep = 36,
    })

    ui.partyLootEmpty = listWrap:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.partyLootEmpty:SetPoint("CENTER", ui.partyLootScroll, "CENTER", 0, 0)
    ui.partyLootEmpty:SetPoint("LEFT", ui.partyLootScroll, "LEFT", 16, 0)
    ui.partyLootEmpty:SetPoint("RIGHT", ui.partyLootScroll, "RIGHT", -16, 0)
    ui.partyLootEmpty:SetJustifyH("CENTER")
    ui.partyLootEmpty:Hide()
end

---@param party SquawkerPartyThread?
function ChatUI.RenderPartyLoot(party)
    if not ui.partyLootChild then
        return
    end
    local filter = ChatUI.PARTY_LOOT_FILTERS[state.partyLootFilterIndex] or ChatUI.PARTY_LOOT_FILTERS[1]
    local items = party and Store.GetPartyLoot(party.id, filter.minQ) or {}
    local tally = (party and Store.GetPartyLootTally) and Store.GetPartyLootTally(party.id, filter.minQ, items) or {}

    local showTally = #tally > 0
    if ui.partyLootTallyBar then
        ui.partyLootTallyBar:SetShown(showTally)
        ui.partyLootTallyBar._tally = tally
        if showTally and ui.partyLootTallyText then
            local parts = {}
            for i = 1, math.min(#tally, 8) do
                local e = tally[i]
                table.insert(parts, Util.ColorizeName(Util.StripRealm(e.name), e.class) .. " |cffb8ae99(" .. e.count .. ")|r")
            end
            local tail = (#tally > 8) and (" |cff7c8798+" .. (#tally - 8) .. "|r") or ""
            ui.partyLootTallyText:SetText("|cff8c96a6Won:|r " .. table.concat(parts, " |cff5e6775·|r ") .. tail)
        end
    end
    if ui.partyLootListWrap then
        ui.partyLootListWrap:ClearAllPoints()
        if showTally and ui.partyLootTallyBar then
            ui.partyLootListWrap:SetPoint("TOPLEFT", ui.partyLootTallyBar, "BOTTOMLEFT", -4, -1)
        else
            ui.partyLootListWrap:SetPoint("TOPLEFT", ui.partyLootPane, "TOPLEFT", 0, 0)
        end
        ui.partyLootListWrap:SetPoint("BOTTOMRIGHT", ui.partyLootPane, "BOTTOMRIGHT", 0, 0)
    end

    if #items == 0 then
        for i = 1, #state.partyLootPool do
            state.partyLootPool[i]:Hide()
        end
        ui.partyLootEmpty:SetText(
            party
                and ("No " .. filter.label .. " drops recorded in this run yet.\nClick the quality filter above to view all loot.")
                or "Join a party to track drops and Need/Greed rolls."
        )
        ui.partyLootEmpty:Show()
        state.partyLootContentHeight = 1
        ui.partyLootChild:SetHeight(1)
        ui.partyLootScroll:SetVerticalScroll(0)
        ui.updatePartyLootScroll(1)
        return
    end

    ui.partyLootEmpty:Hide()
    local contentW = math.max(180, Widgets.GetMeasuredWidth(ui.partyLootScroll, 340) - 4)
    ui.partyLootChild:SetWidth(contentW)

    local yOffset = 2
    local poolIdx = 0

    for i = 1, #items do
        local item = items[i]
        local rolls = item.rolls or {}
        local hasRolls = #rolls > 0
        local isExpanded = hasRolls and (state.expandedPartyLoot[item.id] == true)

        poolIdx = poolIdx + 1
        local row = getOrCreateLootRow(poolIdx)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", ui.partyLootChild, "TOPLEFT", 0, -yOffset)
        row:SetWidth(contentW)
        row:SetHeight(LOOT_ROW_HEIGHT)
        row.isRollSubRow = false
        row.lootItem = item
        row.rollEntry = nil

        if isExpanded then
            row.bg:SetColorTexture(0.22, 0.16, 0.10, 0.45)
        elseif item.expired and not item.winnerName and not item.allPassed then
            row.bg:SetColorTexture(0.24, 0.12, 0.04, 0.24)
        else
            row.bg:SetColorTexture(0, 0, 0, 0)
        end
        row.treeLine:Hide()
        if hasRolls then
            row.expandLabel:Hide()
            Widgets.SetChevronDirection(row.expandArrow, isExpanded and "down" or "right")
            row.expandArrow:Show()
        else
            row.expandArrow:Hide()
            row.expandLabel:Show()
            row.expandLabel:SetText("·")
        end

        local tex = item.icon
        if not tex and item.itemID and C_Item and C_Item.GetItemIconByID then
            tex = C_Item.GetItemIconByID(item.itemID)
        end
        row.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.icon:Show()

        row.itemText:ClearAllPoints()
        row.itemText:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.itemText:SetPoint("RIGHT", row.outcomeText, "LEFT", -8, 0)
        local qtyTag = (item.quantity and item.quantity > 1) and (" |cffb8ae99x" .. item.quantity .. "|r") or ""
        local tsTag = "|cff7c8798[" .. Util.FormatMessageTimestamp(item.t) .. "]|r "
        row.itemText:SetText(tsTag .. (item.itemLink or item.itemName or "Item") .. qtyTag)

        if item.pending then
            local rollCountStr = hasRolls and (" (" .. #rolls .. ")") or ""
            row.outcomeText:SetText("|cffffd100Rolling..." .. rollCountStr .. "|r")
        elseif item.allPassed then
            row.outcomeText:SetText(formatRollBadge("all_passed"))
        elseif item.winnerName then
            local winnerColored = Util.ColorizeName(item.winnerName, item.winnerClass)
            local rollBadge = formatRollBadge(item.winnerRollType, item.winnerRoll)
            row.outcomeText:SetText(winnerColored .. "  " .. rollBadge)
        elseif item.expired then
            row.outcomeText:SetText("|cffe88a42Unresolved (!)|r")
        else
            row.outcomeText:SetText("|cff8c96a6Dropped|r")
        end

        row.divider:SetShown(not isExpanded and i < #items)
        row:Show()
        yOffset = yOffset + LOOT_ROW_HEIGHT

        if isExpanded then
            for j = 1, #rolls do
                local r = rolls[j]
                poolIdx = poolIdx + 1
                local sub = getOrCreateLootRow(poolIdx)
                sub:ClearAllPoints()
                sub:SetPoint("TOPLEFT", ui.partyLootChild, "TOPLEFT", 0, -yOffset)
                sub:SetWidth(contentW)
                sub:SetHeight(ROLL_ROW_HEIGHT)
                sub.isRollSubRow = true
                sub.lootItem = item
                sub.rollEntry = r

                sub.bg:SetColorTexture(0.08, 0.07, 0.06, 0.55)
                sub.treeLine:Show()
                sub.expandLabel:Hide()
                sub.expandArrow:Hide()
                sub.icon:Hide()

                sub.itemText:ClearAllPoints()
                sub.itemText:SetPoint("LEFT", sub, "LEFT", 24, 0)
                sub.itemText:SetPoint("RIGHT", sub.outcomeText, "LEFT", -8, 0)
                local winStar = r.isWinner and "|cffffd100*|r " or "  "
                sub.itemText:SetText(winStar .. Util.ColorizeName(r.playerName, r.playerClass))
                sub.outcomeText:SetText(formatRollBadge(r.rollType, r.roll))
                sub.divider:SetShown(j == #rolls and i < #items)
                sub:Show()
                yOffset = yOffset + ROLL_ROW_HEIGHT
            end
        end
    end

    for i = poolIdx + 1, #state.partyLootPool do
        state.partyLootPool[i].lootItem = nil
        state.partyLootPool[i].rollEntry = nil
        state.partyLootPool[i]:Hide()
    end

    state.partyLootContentHeight = math.max(1, yOffset + 2)
    ui.partyLootChild:SetHeight(state.partyLootContentHeight)
    local maxScroll = ui.updatePartyLootScroll(state.partyLootContentHeight)
    if (ui.partyLootScroll:GetVerticalScroll() or 0) > maxScroll then
        ui.partyLootScroll:SetVerticalScroll(maxScroll)
        ui.updatePartyLootScroll(state.partyLootContentHeight)
    end
end
