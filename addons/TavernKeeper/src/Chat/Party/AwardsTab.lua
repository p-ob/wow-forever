---@type string, TavernKeeperNS
local _, ns = ...

local Theme = ns.Theme
local Util = ns.Util
local Store = ns.Store
local Actions = ns.Actions
local Widgets = ns.Widgets
local ChatUI = ns._ChatUI
local ui = ChatUI.ui
local state = ChatUI.state

local HERO_HEIGHT = 64
local TOTALS_HEIGHT = 24
local SECTION_HEIGHT = 20
local AWARD_ROW_HEIGHT = 28
local STANDING_ROW_HEIGHT = 26

---@class TavernKeeperPartyAwardRow: Button
---@field bg Texture
---@field hoverBg Texture
---@field bar StatusBar
---@field accent Texture
---@field icon Texture
---@field titleText FontString
---@field winnerText FontString
---@field valueText FontString
---@field divider Texture
---@field rowKind? "award"|"standing"
---@field awardEntry? TavernKeeperPartyAwardEntry
---@field candidate? TavernKeeperPartyAwardCandidate
---@field party? TavernKeeperPartyThread
---@field result? TavernKeeperPartyAwardsResult

---@class TavernKeeperPartyAwardHeader: Frame
---@field label FontString
---@field line Texture

---@param hex string?
---@return number r, number g, number b
local function hexToRgb(hex)
    if type(hex) ~= "string" or #hex < 6 then
        return 0.84, 0.72, 0.44
    end
    local r = (tonumber(hex:sub(1, 2), 16) or 214) / 255
    local g = (tonumber(hex:sub(3, 4), 16) or 184) / 255
    local b = (tonumber(hex:sub(5, 6), 16) or 112) / 255
    return r, g, b
end

---@param c TavernKeeperPartyAwardCandidate
local function addCandidateTooltipLines(c)
    local roleLabel = Actions.GetAwardRoleLabel and Actions.GetAwardRoleLabel(c.role) or c.role
    local roleSuffix = c.roleInferred and (roleLabel .. " (inferred)") or roleLabel
    GameTooltip:AddLine(Util.ColorizeName(c.name, c.classFilename), 1, 1, 1)
    GameTooltip:AddDoubleLine("Role:", roleSuffix, 0.72, 0.76, 0.84, 0.92, 0.88, 0.78)
    if c.hasCombatData then
        GameTooltip:AddDoubleLine("MVP Score:", string.format("%d / 100", c.mvpScore), 0.72, 0.76, 0.84, 1, 0.84, 0.36)
        GameTooltip:AddDoubleLine("  Role:", string.format("%d / 60", c.roleScore), 0.62, 0.66, 0.74, 0.9, 0.9, 0.9)
        GameTooltip:AddDoubleLine("  Execution:", string.format("%d / 15", c.executionScore or 0), 0.62, 0.66, 0.74, 0.9, 0.9, 0.9)
        GameTooltip:AddDoubleLine("  Utility:", string.format("%d / 10", c.utilityScore), 0.62, 0.66, 0.74, 0.9, 0.9, 0.9)
        GameTooltip:AddDoubleLine("  Survival:", string.format("%d / 15", c.survivalScore), 0.62, 0.66, 0.74, 0.9, 0.9, 0.9)
        GameTooltip:AddLine(" ")
        local fmt = Actions.FormatStatAmount or tostring
        if c.damage > 0 then
            GameTooltip:AddDoubleLine("Damage:", fmt(c.damage), 0.72, 0.76, 0.84, 1, 0.42, 0.32)
        end
        if c.effectiveHealing > 0 then
            GameTooltip:AddDoubleLine("Healing + Absorbs:", fmt(c.effectiveHealing), 0.72, 0.76, 0.84, 0.30, 0.85, 0.40)
        end
        if c.damageTaken > 0 then
            GameTooltip:AddDoubleLine("Damage Taken:", fmt(c.damageTaken), 0.72, 0.76, 0.84, 1, 0.62, 0.26)
        end
        if c.interrupts > 0 then
            GameTooltip:AddDoubleLine("Interrupts:", tostring(math.floor(c.interrupts)), 0.72, 0.76, 0.84, 0.65, 0.55, 0.98)
        end
        if c.dispels > 0 then
            GameTooltip:AddDoubleLine("Dispels:", tostring(math.floor(c.dispels)), 0.72, 0.76, 0.84, 0.22, 0.74, 0.97)
        end
        if c.avoidable > 0 then
            GameTooltip:AddDoubleLine("Avoidable Taken:", fmt(c.avoidable), 0.72, 0.76, 0.84, 1, 0.82, 0.40)
        end
        GameTooltip:AddDoubleLine("Deaths:", tostring(math.floor(c.deaths)), 0.72, 0.76, 0.84, c.deaths == 0 and 0.30 or 0.97, c.deaths == 0 and 0.85 or 0.44, c.deaths == 0 and 0.40 or 0.44)
    end
    if c.lootWins > 0 or c.highestRoll > 0 or c.messages > 0 then
        GameTooltip:AddLine(" ")
        if c.lootWins > 0 then
            GameTooltip:AddDoubleLine("Loot Wins:", tostring(c.lootWins), 0.72, 0.76, 0.84, 0.75, 0.52, 0.99)
        end
        if c.highestRoll > 0 then
            GameTooltip:AddDoubleLine("Highest Roll:", tostring(math.floor(c.highestRoll)), 0.72, 0.76, 0.84, 1, 0.82, 0.40)
        end
        if c.messages > 0 then
            GameTooltip:AddDoubleLine("Party Messages:", tostring(c.messages), 0.72, 0.76, 0.84, 0.43, 0.91, 0.72)
        end
    end
end

---@param party? TavernKeeperPartyThread
---@param result? TavernKeeperPartyAwardsResult
---@param candidate? TavernKeeperPartyAwardCandidate
local function openAwardsContextMenu(party, result, candidate)
    local title = candidate and Util.ColorizeName(candidate.name, candidate.classFilename) or "Party Awards"
    ---@type TavernKeeperContextMenuItem[]
    local items = {}

    if candidate and candidate.playerKey and ns.UI and ns.UI.OpenPlayerProfile then
        table.insert(items, {
            label = "View Profile",
            onClick = function()
                ns.UI.OpenPlayerProfile(candidate.playerKey)
            end,
        })
    end

    if result and (result.mvp or #(result.awards or {}) > 0) then
        if #items > 0 then
            table.insert(items, { isDivider = true })
        end
        if party and party.active then
            table.insert(items, {
                label = "Announce Awards to Party",
                color = Theme.GOLD_HIGHLIGHT,
                onClick = function()
                    local sent, err = Actions.ReportPartyAwardsToParty(party, result)
                    if not sent and err then
                        Util.Print(err)
                    end
                end,
            })
        end
        table.insert(items, {
            label = "Copy Awards Recap (Ctrl+C)",
            onClick = function()
                local lines, err = Actions.BuildPartyAwardsReportLines(party, result)
                if err or #lines == 0 then
                    Util.Print(err or "No awards to copy.")
                    return
                end
                if ns.UI and ns.UI.CopyDialog then
                    ns.UI.CopyDialog.Show(table.concat(lines, "\n"), "Copy Party Awards (Ctrl+C)")
                end
            end,
        })
    end

    if #items > 0 then
        Widgets.ShowContextMenu(title, items)
    end
end

---@param index integer
---@return TavernKeeperPartyAwardHeader
local function getOrCreateSectionHeader(index)
    local hdr = state.partyAwardsHeaderPool[index]
    if hdr then
        return hdr
    end
    hdr = CreateFrame("Frame", nil, ui.partyAwardsChild) --[[@as TavernKeeperPartyAwardHeader]]
    hdr:SetHeight(SECTION_HEIGHT)

    local label = hdr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Widgets.SetFontSize(label, 10)
    label:SetPoint("LEFT", hdr, "LEFT", 4, 0)
    label:SetTextColor(0.84, 0.72, 0.44)
    hdr.label = label

    local line = hdr:CreateTexture(nil, "ARTWORK")
    line:SetPoint("LEFT", label, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", hdr, "RIGHT", -4, 0)
    line:SetHeight(1)
    Widgets.SetColor(line, Theme.DIVIDER)
    hdr.line = line

    state.partyAwardsHeaderPool[index] = hdr
    return hdr
end

---@param index integer
---@return TavernKeeperPartyAwardRow
local function getOrCreateAwardRow(index)
    local row = state.partyAwardsPool[index]
    if row then
        return row
    end

    row = CreateFrame("Button", nil, ui.partyAwardsChild) --[[@as TavernKeeperPartyAwardRow]]
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    bg:SetColorTexture(0.08, 0.07, 0.06, 0.45)
    row.bg = bg

    local bar = CreateFrame("StatusBar", nil, row)
    bar:SetPoint("TOPLEFT", row, "TOPLEFT", 2, -2)
    bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -2, 2)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    bar:SetMinMaxValues(0, 100)
    bar:SetValue(0)
    bar:SetFrameLevel(math.max(1, row:GetFrameLevel()))
    row.bar = bar

    local hoverBg = row:CreateTexture(nil, "BORDER")
    hoverBg:SetAllPoints(row)
    Widgets.SetColor(hoverBg, Theme.ROW_HOVER)
    hoverBg:Hide()
    row.hoverBg = hoverBg

    local accent = row:CreateTexture(nil, "ARTWORK")
    accent:SetPoint("TOPLEFT", row, "TOPLEFT", 2, -2)
    accent:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 2, 2)
    accent:SetWidth(3)
    accent:SetColorTexture(0.84, 0.72, 0.44, 0.9)
    row.accent = accent

    local icon = row:CreateTexture(nil, "OVERLAY")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", row, "LEFT", 10, 0)
    row.icon = icon

    local valueText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Widgets.SetFontSize(valueText, 11)
    valueText:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    valueText:SetJustifyH("RIGHT")
    valueText:SetWordWrap(false)
    row.valueText = valueText

    local titleText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Widgets.SetFontSize(titleText, 11)
    titleText:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    titleText:SetJustifyH("LEFT")
    titleText:SetWordWrap(false)
    row.titleText = titleText

    local winnerText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    Widgets.SetFontSize(winnerText, 12)
    winnerText:SetPoint("LEFT", titleText, "RIGHT", 8, 0)
    winnerText:SetPoint("RIGHT", valueText, "LEFT", -8, 0)
    winnerText:SetJustifyH("LEFT")
    winnerText:SetWordWrap(false)
    row.winnerText = winnerText

    local divider = row:CreateTexture(nil, "OVERLAY")
    divider:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 4, 0)
    divider:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, 0)
    divider:SetHeight(1)
    Widgets.SetColor(divider, Theme.DIVIDER)
    row.divider = divider

    row:SetScript("OnEnter", function(self)
        self.hoverBg:Show()
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.rowKind == "award" and self.awardEntry then
            local a = self.awardEntry
            local r, g, b = hexToRgb(a.hex)
            GameTooltip:AddLine(a.title, r, g, b)
            GameTooltip:AddLine(a.subtitle or "", 0.72, 0.76, 0.84)
            GameTooltip:AddLine(" ")
            if a.winner then
                addCandidateTooltipLines(a.winner)
            end
        elseif self.candidate then
            addCandidateTooltipLines(self.candidate)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Left-click: view profile  ·  Right-click: options", 0.52, 0.56, 0.64)
        GameTooltip:Show()
    end)

    row:SetScript("OnLeave", function(self)
        self.hoverBg:Hide()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    row:SetScript("OnClick", function(self, button)
        local c = (self.rowKind == "award" and self.awardEntry and self.awardEntry.winner) or self.candidate
        if button == "RightButton" then
            openAwardsContextMenu(self.party, self.result, c)
        elseif c and c.playerKey and ns.UI and ns.UI.OpenPlayerProfile then
            ns.UI.OpenPlayerProfile(c.playerKey)
        end
    end)

    state.partyAwardsPool[index] = row
    return row
end

---@param rightPane Frame
function ChatUI.BuildPartyAwardsPane(rightPane)
    local awardsPane = CreateFrame("Frame", nil, rightPane)
    Widgets.StylePanel(awardsPane, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)
    awardsPane:Hide()
    ui.partyAwardsPane = awardsPane

    ui.partyAwardsScroll, ui.partyAwardsChild, ui.partyAwardsTrack, ui.updatePartyAwardsScroll = Widgets.CreateScrollPane(awardsPane, {
        top = -4,
        bottom = 4,
        left = 4,
        right = -10,
        trackWidth = 6,
        childWidth = 340,
        wheelStep = 36,
    })

    -- Hero MVP Card inside scroll child
    local hero = CreateFrame("Button", nil, ui.partyAwardsChild)
    hero:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    hero:SetHeight(HERO_HEIGHT)
    Widgets.StylePanel(hero, { 0.14, 0.11, 0.06, 0.92 }, Theme.GOLD_HIGHLIGHT)
    hero:Hide()
    ui.partyAwardsHero = hero

    local heroAccent = hero:CreateTexture(nil, "ARTWORK")
    heroAccent:SetPoint("TOPLEFT", hero, "TOPLEFT", 1, -1)
    heroAccent:SetPoint("BOTTOMLEFT", hero, "BOTTOMLEFT", 1, 1)
    heroAccent:SetWidth(4)
    heroAccent:SetColorTexture(0.96, 0.82, 0.38, 1)

    local heroHover = hero:CreateTexture(nil, "BORDER")
    heroHover:SetAllPoints(hero)
    Widgets.SetColor(heroHover, Theme.ROW_HOVER)
    heroHover:Hide()

    local heroIcon = hero:CreateTexture(nil, "OVERLAY")
    heroIcon:SetSize(32, 32)
    heroIcon:SetPoint("LEFT", hero, "LEFT", 12, 0)
    ui.partyAwardsHeroIcon = heroIcon

    local heroScore = hero:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    Widgets.SetFontSize(heroScore, 18)
    heroScore:SetPoint("TOPRIGHT", hero, "TOPRIGHT", -12, -10)
    heroScore:SetJustifyH("RIGHT")
    heroScore:SetTextColor(1, 0.84, 0.36)
    ui.partyAwardsHeroScore = heroScore

    local heroScoreSub = hero:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Widgets.SetFontSize(heroScoreSub, 10)
    heroScoreSub:SetPoint("TOPRIGHT", heroScore, "BOTTOMRIGHT", 0, -2)
    heroScoreSub:SetJustifyH("RIGHT")
    heroScoreSub:SetTextColor(0.76, 0.72, 0.62)
    heroScoreSub:SetText("MVP SCORE")

    local heroTitle = hero:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    Widgets.SetFontSize(heroTitle, 14)
    heroTitle:SetPoint("TOPLEFT", heroIcon, "TOPRIGHT", 10, -1)
    heroTitle:SetPoint("RIGHT", heroScore, "LEFT", -8, 0)
    heroTitle:SetJustifyH("LEFT")
    heroTitle:SetWordWrap(false)
    ui.partyAwardsHeroTitle = heroTitle

    local heroSub = hero:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Widgets.SetFontSize(heroSub, 11)
    heroSub:SetPoint("TOPLEFT", heroTitle, "BOTTOMLEFT", 0, -4)
    heroSub:SetPoint("RIGHT", heroScoreSub, "LEFT", -8, 0)
    heroSub:SetJustifyH("LEFT")
    heroSub:SetWordWrap(false)
    heroSub:SetTextColor(0.84, 0.82, 0.76)
    ui.partyAwardsHeroSub = heroSub

    hero:SetScript("OnEnter", function(self)
        heroHover:Show()
        if not GameTooltip or not self._candidate then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Run MVP", 1, 0.84, 0.36)
        GameTooltip:AddLine("Role-normalized across Role, Execution, Utility & Survival.", 0.72, 0.76, 0.84)
        GameTooltip:AddLine(" ")
        addCandidateTooltipLines(self._candidate)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Left-click: view profile  ·  Right-click: announce / copy", 0.52, 0.56, 0.64)
        GameTooltip:Show()
    end)

    hero:SetScript("OnLeave", function()
        heroHover:Hide()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    hero:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            openAwardsContextMenu(self._party, self._result, self._candidate)
        elseif self._candidate and self._candidate.playerKey and ns.UI and ns.UI.OpenPlayerProfile then
            ns.UI.OpenPlayerProfile(self._candidate.playerKey)
        end
    end)

    -- Party-wide Run Totals bar inside scroll child
    local totalsBar = CreateFrame("Frame", nil, ui.partyAwardsChild)
    totalsBar:SetHeight(TOTALS_HEIGHT)
    Widgets.StylePanel(totalsBar, { 0.09, 0.08, 0.07, 0.78 }, Theme.BORDER_SUBTLE)
    totalsBar:EnableMouse(true)
    totalsBar:Hide()
    ui.partyAwardsTotals = totalsBar

    local totalsText = totalsBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Widgets.SetFontSize(totalsText, 11)
    totalsText:SetPoint("LEFT", totalsBar, "LEFT", 8, 0)
    totalsText:SetPoint("RIGHT", totalsBar, "RIGHT", -8, 0)
    totalsText:SetJustifyH("CENTER")
    totalsText:SetWordWrap(false)
    ui.partyAwardsTotalsText = totalsText

    totalsBar:SetScript("OnEnter", function(self)
        if not GameTooltip or not self._result or not self._result.totals then
            return
        end
        local t = self._result.totals
        local fmt = Actions.FormatStatAmount or tostring
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Party Run Totals", 1, 0.84, 0.36)
        local dur = Actions.FormatStatDuration and Actions.FormatStatDuration(self._result.durationSeconds) or ""
        if dur ~= "" then
            GameTooltip:AddDoubleLine("Combat Time:", dur, 0.72, 0.76, 0.84, 0.92, 0.90, 0.84)
        end
        if self._result.hasCombatData then
            GameTooltip:AddLine(" ")
            GameTooltip:AddDoubleLine("Total Damage Done:", fmt(t.damage), 0.72, 0.76, 0.84, 1, 0.42, 0.32)
            GameTooltip:AddDoubleLine("Total Healing + Absorbs:", fmt(t.effectiveHealing), 0.72, 0.76, 0.84, 0.30, 0.85, 0.40)
            GameTooltip:AddDoubleLine("Total Damage Taken:", fmt(t.damageTaken), 0.72, 0.76, 0.84, 1, 0.62, 0.26)
            if t.avoidable > 0 then
                GameTooltip:AddDoubleLine("Total Avoidable Taken:", fmt(t.avoidable), 0.72, 0.76, 0.84, 1, 0.82, 0.40)
            end
            GameTooltip:AddDoubleLine("Total Interrupts:", tostring(math.floor(t.interrupts)), 0.72, 0.76, 0.84, 0.65, 0.55, 0.98)
            GameTooltip:AddDoubleLine("Total Dispels:", tostring(math.floor(t.dispels)), 0.72, 0.76, 0.84, 0.22, 0.74, 0.97)
            GameTooltip:AddDoubleLine("Total Deaths:", tostring(math.floor(t.deaths)), 0.72, 0.76, 0.84, t.deaths == 0 and 0.30 or 0.97, t.deaths == 0 and 0.85 or 0.44, t.deaths == 0 and 0.40 or 0.44)
        end
        if (t.lootCount or 0) > 0 or (t.messageCount or 0) > 0 then
            GameTooltip:AddLine(" ")
            if (t.lootCount or 0) > 0 then
                GameTooltip:AddDoubleLine("Uncommon+ Loot Drops:", tostring(t.lootCount), 0.72, 0.76, 0.84, 0.75, 0.52, 0.99)
            end
            if (t.messageCount or 0) > 0 then
                GameTooltip:AddDoubleLine("Recent Party Messages:", tostring(t.messageCount), 0.72, 0.76, 0.84, 0.43, 0.91, 0.72)
            end
        end
        GameTooltip:Show()
    end)

    totalsBar:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    local emptyText = awardsPane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    emptyText:SetPoint("CENTER", ui.partyAwardsScroll, "CENTER", 0, 0)
    emptyText:SetPoint("LEFT", ui.partyAwardsScroll, "LEFT", 18, 0)
    emptyText:SetPoint("RIGHT", ui.partyAwardsScroll, "RIGHT", -18, 0)
    emptyText:SetJustifyH("CENTER")
    emptyText:Hide()
    ui.partyAwardsEmpty = emptyText
end

---@param party TavernKeeperPartyThread?
function ChatUI.RenderPartyAwards(party)
    if not ui.partyAwardsPane or not ui.partyAwardsChild then
        return
    end

    -- Hide previous pooled items
    if ui.partyAwardsHero then
        ui.partyAwardsHero:Hide()
    end
    if ui.partyAwardsTotals then
        ui.partyAwardsTotals:Hide()
    end
    for i = 1, #state.partyAwardsHeaderPool do
        state.partyAwardsHeaderPool[i]:Hide()
    end
    for i = 1, #state.partyAwardsPool do
        state.partyAwardsPool[i]:Hide()
    end

    local result = Actions.ComputePartyAwards and Actions.ComputePartyAwards(party) or nil
    state.lastPartyAwardsResult = result

    if not result then
        ui.partyAwardsEmpty:SetText("No party selected.")
        ui.partyAwardsEmpty:Show()
        state.partyAwardsContentHeight = 1
        Widgets.ApplyScrollHeight(ui.partyAwardsScroll, ui.partyAwardsChild, ui.updatePartyAwardsScroll, 1)
        return
    end

    local hasAnything = (result.mvp ~= nil) or (#result.awards > 0)
    if not hasAnything then
        if result.hasSecrets then
            ui.partyAwardsEmpty:SetText("Combat stats are restricted during combat.\nAwards will appear once combat ends.")
        elseif result.isArchived then
            ui.partyAwardsEmpty:SetText("No combat stats or awards were captured for this archived run.")
        else
            ui.partyAwardsEmpty:SetText("No awards recorded yet.\nComplete a pull, roll on loot, or chat with your party to crown awards.")
        end
        ui.partyAwardsEmpty:Show()
        state.partyAwardsContentHeight = 1
        Widgets.ApplyScrollHeight(ui.partyAwardsScroll, ui.partyAwardsChild, ui.updatePartyAwardsScroll, 1)
        return
    end

    ui.partyAwardsEmpty:Hide()

    local scrollW = ui.partyAwardsScroll and ui.partyAwardsScroll:GetWidth() or 340
    if not scrollW or scrollW < 120 then
        scrollW = 340
    end
    ui.partyAwardsChild:SetWidth(scrollW)

    local y = 6
    local hdrIdx = 0
    local rowIdx = 0

    -- 1. Hero MVP Card
    local mvp = result.mvp
    if mvp and ui.partyAwardsHero then
        local m = mvp
        local hero = ui.partyAwardsHero
        hero:ClearAllPoints()
        hero:SetPoint("TOPLEFT", ui.partyAwardsChild, "TOPLEFT", 2, -y)
        hero:SetPoint("TOPRIGHT", ui.partyAwardsChild, "TOPRIGHT", -2, -y)
        hero._candidate = m
        hero._party = party
        hero._result = result

        Widgets.SetClassIcon(ui.partyAwardsHeroIcon, m.classFilename)
        local roleLabel = Actions.GetAwardRoleLabel(m.role)
        local roleHex = Actions.GetAwardRoleHex(m.role)
        local roleIcon = Widgets.FormatRoleIcon and Widgets.FormatRoleIcon(m.role, 14) or ""
        local roleTag = (roleIcon ~= "" and (roleIcon .. " ") or "") .. "|cff" .. roleHex .. roleLabel .. "|r"
        ui.partyAwardsHeroTitle:SetText("|cffffd100[MVP]|r  " .. Util.ColorizeName(m.name, m.classFilename) .. "  " .. roleTag)
        ui.partyAwardsHeroScore:SetText(tostring(m.mvpScore))

        local reasonStr = (#m.reasons > 0) and table.concat(m.reasons, "  ·  ") or "Top role-normalized run impact"
        local durText = Actions.FormatStatDuration and Actions.FormatStatDuration(result.durationSeconds) or ""
        if durText ~= "" then
            reasonStr = reasonStr .. "  |cff7c8798(" .. durText .. ")|r"
        end
        ui.partyAwardsHeroSub:SetText(reasonStr)

        hero:Show()
        y = y + HERO_HEIGHT + 6
    end

    -- 1b. Party-Wide Run Totals Strip
    local totals = result.totals
    if result.hasCombatData and totals and ui.partyAwardsTotals then
        local t = totals
        local fmt = Actions.FormatStatAmount or tostring
        local parts = {
            "|cffff6b52Dmg|r " .. fmt(t.damage),
            "|cff4cd964Heal|r " .. fmt(t.effectiveHealing),
            "|cffff9f43Taken|r " .. fmt(t.damageTaken),
        }
        if t.interrupts > 0 then
            table.insert(parts, "|cffa78bfaInt|r " .. tostring(math.floor(t.interrupts)))
        end
        if t.dispels > 0 then
            table.insert(parts, "|cff38bdf8Disp|r " .. tostring(math.floor(t.dispels)))
        end
        local deathColor = (t.deaths == 0) and "4cd964" or "f87171"
        table.insert(parts, "|cff" .. deathColor .. "Deaths|r " .. tostring(math.floor(t.deaths)))

        local totalsBar = ui.partyAwardsTotals
        totalsBar:ClearAllPoints()
        totalsBar:SetPoint("TOPLEFT", ui.partyAwardsChild, "TOPLEFT", 2, -y)
        totalsBar:SetPoint("TOPRIGHT", ui.partyAwardsChild, "TOPRIGHT", -2, -y)
        totalsBar._result = result
        ui.partyAwardsTotalsText:SetText("|cff8c96a6Party:|r  " .. table.concat(parts, "  |cff5e6775·|r  "))
        totalsBar:Show()
        y = y + TOTALS_HEIGHT + 8
    elseif result.mvp then
        y = y + 2
    end

    -- 2. Run Awards list (Combat + Cheeky Fun)
    if #result.awards > 0 then
        hdrIdx = hdrIdx + 1
        local hdr = getOrCreateSectionHeader(hdrIdx)
        hdr:ClearAllPoints()
        hdr:SetPoint("TOPLEFT", ui.partyAwardsChild, "TOPLEFT", 0, -y)
        hdr:SetPoint("TOPRIGHT", ui.partyAwardsChild, "TOPRIGHT", 0, -y)
        hdr.label:SetText("RUN AWARDS (" .. #result.awards .. ")")
        hdr:Show()
        y = y + SECTION_HEIGHT + 2

        for i = 1, #result.awards do
            local a = result.awards[i]
            rowIdx = rowIdx + 1
            local row = getOrCreateAwardRow(rowIdx)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", ui.partyAwardsChild, "TOPLEFT", 2, -y)
            row:SetPoint("TOPRIGHT", ui.partyAwardsChild, "TOPRIGHT", -2, -y)
            row:SetHeight(AWARD_ROW_HEIGHT)

            row.rowKind = "award"
            row.awardEntry = a
            row.candidate = a.winner
            row.party = party
            row.result = result

            local r, g, b = hexToRgb(a.hex)
            row.accent:SetColorTexture(r, g, b, 0.95)
            row.bar:SetValue(0)
            row.bar:Hide()
            row.bg:SetColorTexture(0.09, 0.08, 0.07, 0.55)

            Widgets.SetClassIcon(row.icon, a.winner and a.winner.classFilename or nil)
            row.titleText:SetWidth(116)
            row.titleText:SetText("|cff" .. (a.hex or "ffd100") .. a.title .. "|r")
            row.winnerText:SetText(a.winner and Util.ColorizeName(a.winner.name, a.winner.classFilename) or "Unknown")
            row.valueText:SetText("|cffd6d0c4" .. (a.valueText or "") .. "|r")

            row:Show()
            y = y + AWARD_ROW_HEIGHT + 2
        end
        y = y + 6
    end

    -- 3. MVP Standings (role-normalized race)
    local combatStandings = {}
    for i = 1, #result.standings do
        if result.standings[i].hasCombatData then
            table.insert(combatStandings, result.standings[i])
        end
    end

    if #combatStandings > 0 then
        hdrIdx = hdrIdx + 1
        local hdr = getOrCreateSectionHeader(hdrIdx)
        hdr:ClearAllPoints()
        hdr:SetPoint("TOPLEFT", ui.partyAwardsChild, "TOPLEFT", 0, -y)
        hdr:SetPoint("TOPRIGHT", ui.partyAwardsChild, "TOPRIGHT", 0, -y)
        hdr.label:SetText("MVP STANDINGS  |cff7c8798(ROLE-NORMALIZED)|r")
        hdr:Show()
        y = y + SECTION_HEIGHT + 2

        for i = 1, #combatStandings do
            local c = combatStandings[i]
            rowIdx = rowIdx + 1
            local row = getOrCreateAwardRow(rowIdx)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", ui.partyAwardsChild, "TOPLEFT", 2, -y)
            row:SetPoint("TOPRIGHT", ui.partyAwardsChild, "TOPRIGHT", -2, -y)
            row:SetHeight(STANDING_ROW_HEIGHT)

            row.rowKind = "standing"
            row.awardEntry = nil
            row.candidate = c
            row.party = party
            row.result = result

            local roleHex = Actions.GetAwardRoleHex(c.role)
            local r, g, b = hexToRgb(i == 1 and "ffd100" or roleHex)
            row.accent:SetColorTexture(r, g, b, 0.9)
            row.bar:Show()
            row.bar:SetStatusBarColor(r, g, b, i == 1 and 0.24 or 0.16)
            row.bar:SetValue(c.mvpScore)
            row.bg:SetColorTexture(0.08, 0.07, 0.06, 0.45)

            Widgets.SetClassIcon(row.icon, c.classFilename)
            local roleLabel = Actions.GetAwardRoleLabel(c.role)
            local roleIcon = Widgets.FormatRoleIcon and Widgets.FormatRoleIcon(c.role, 13) or ""
            row.titleText:SetWidth(78)
            row.titleText:SetText(string.format("|cff8c96a6#%d|r %s|cff%s%s|r", i, roleIcon ~= "" and (roleIcon .. " ") or "", roleHex, roleLabel))
            local nameTag = Util.ColorizeName(c.name, c.classFilename)
            if i == 1 then
                nameTag = nameTag .. " |cffffd100[MVP]|r"
            end
            row.winnerText:SetText(nameTag)
            row.valueText:SetText(string.format("|cff%s%d pts|r", i == 1 and "ffd100" or "d6d0c4", c.mvpScore))

            row:Show()
            y = y + STANDING_ROW_HEIGHT + 2
        end
    end

    state.partyAwardsContentHeight = math.max(1, y + 6)
    Widgets.ApplyScrollHeight(ui.partyAwardsScroll, ui.partyAwardsChild, ui.updatePartyAwardsScroll, state.partyAwardsContentHeight)
end
