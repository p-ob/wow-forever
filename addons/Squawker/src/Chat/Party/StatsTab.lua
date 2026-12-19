---@type string, SquawkerNS
local _, ns = ...

local Theme = ns.Theme
local Util = ns.Util
local Store = ns.Store
local Safe = POBCore.Safe
local Actions = ns.Actions
local Widgets = ns.Widgets
local ChatWindow = ns.UI.ChatWindow --[[@as SquawkerChatWindow]]
local ChatUI = ns._ChatUI
local ui = ChatUI.ui
local state = ChatUI.state

local TOOLBAR_HEIGHT = 26
local STATS_ROW_HEIGHT = 28
local SPELL_ROW_HEIGHT = 21
local MAX_SPELLS_PER_SOURCE = 10

---@class SquawkerPartyStatRow: Button
---@field bg Texture
---@field hoverBg Texture
---@field bar StatusBar
---@field accent Texture
---@field treeLine Texture
---@field expandLabel FontString
---@field rankText FontString
---@field icon Texture
---@field nameText FontString
---@field valueText FontString
---@field divider Texture
---@field isSpellSubRow? boolean
---@field sourceRow? SquawkerDamageMeterSourceRow
---@field spellRow? SquawkerDamageMeterSpellRow
---@field sessionData? SquawkerDamageMeterSessionData

---@param sessionData? SquawkerDamageMeterSessionData
---@param sourceRow? SquawkerDamageMeterSourceRow
local function openStatRowContextMenu(sessionData, sourceRow)
    local title = "Party Stats"
    if sourceRow and not sourceRow.nameIsSecret and type(sourceRow.name) == "string" and sourceRow.name ~= "" then
        title = Util.ColorizeName(Util.StripRealm(sourceRow.name), sourceRow.classFilename)
    end

    ---@type SquawkerContextMenuItem[]
    local items = {}

    local resolvedPlayerKey = sourceRow
        and ((Actions.ResolveStatSourcePlayerKey and Actions.ResolveStatSourcePlayerKey(sourceRow)) or sourceRow.playerKey)
        or nil
    if resolvedPlayerKey and ns.UI and ns.UI.OpenPlayerProfile then
        table.insert(items, {
            label = "View Profile",
            onClick = function()
                ns.UI.OpenPlayerProfile(resolvedPlayerKey)
            end,
        })
    end

    if sessionData and not sessionData.hasSecrets and sessionData.sources and #sessionData.sources > 0 then
        if #items > 0 then
            table.insert(items, { isDivider = true })
        end
        local isArchived = sessionData.isArchived or (sessionData.session and sessionData.session.key == "archived")
        if not isArchived then
            table.insert(items, {
                label = "Share Top 5 to Party Chat",
                onClick = function()
                    local sent, err = Actions.ReportDamageMeterToParty(sessionData, 5)
                    if not sent and err then
                        Util.Print(err)
                    end
                end,
            })
        end
        table.insert(items, {
            label = "Copy Summary (Ctrl+C)",
            onClick = function()
                local lines, err = Actions.BuildDamageMeterReportLines(sessionData, 10)
                if err or #lines == 0 then
                    Util.Print(err or "No stats to copy.")
                    return
                end
                if ns.UI and ns.UI.CopyDialog then
                    ns.UI.CopyDialog.Show(table.concat(lines, "\n"), "Copy Party Stats (Ctrl+C)")
                end
            end,
        })
    end

    if #items == 0 then
        table.insert(items, {
            label = "Combat stats are restricted while in combat",
            disabled = true,
        })
    end

    Widgets.ShowContextMenu(title, items)
end

---@param index integer
---@return SquawkerPartyStatRow
local function getOrCreateStatRow(index)
    local row = state.partyStatsPool[index]
    if row then
        return row
    end

    row = CreateFrame("Button", nil, ui.partyStatsChild) --[[@as SquawkerPartyStatRow]]
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    bg:SetColorTexture(0.08, 0.07, 0.06, 0.45)
    row.bg = bg

    local bar = CreateFrame("StatusBar", nil, row)
    bar:SetPoint("TOPLEFT", row, "TOPLEFT", 2, -2)
    bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -2, 2)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    bar:SetMinMaxValues(0, 1)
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
    accent:SetWidth(2)
    accent:SetColorTexture(0.84, 0.72, 0.44, 0.9)
    row.accent = accent

    local treeLine = row:CreateTexture(nil, "ARTWORK")
    treeLine:SetSize(1, SPELL_ROW_HEIGHT)
    treeLine:SetPoint("LEFT", row, "LEFT", 14, 0)
    Widgets.SetColor(treeLine, Theme.BORDER_SUBTLE)
    treeLine:Hide()
    row.treeLine = treeLine

    local expandLabel = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    expandLabel:SetPoint("LEFT", row, "LEFT", 6, 0)
    expandLabel:SetWidth(10)
    expandLabel:SetJustifyH("CENTER")
    expandLabel:SetTextColor(0.84, 0.76, 0.56)
    row.expandLabel = expandLabel

    local rankText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Widgets.SetFontSize(rankText, 11)
    rankText:SetPoint("LEFT", expandLabel, "RIGHT", 2, 0)
    rankText:SetWidth(18)
    rankText:SetJustifyH("RIGHT")
    rankText:SetTextColor(0.68, 0.65, 0.58)
    row.rankText = rankText

    local icon = row:CreateTexture(nil, "OVERLAY")
    icon:SetSize(18, 18)
    icon:SetPoint("LEFT", rankText, "RIGHT", 5, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local valueText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Widgets.SetFontSize(valueText, 11)
    valueText:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    valueText:SetJustifyH("RIGHT")
    valueText:SetWordWrap(false)
    row.valueText = valueText

    local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    Widgets.SetFontSize(nameText, 12)
    nameText:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    nameText:SetPoint("RIGHT", valueText, "LEFT", -8, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    row.nameText = nameText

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
        if self.isSpellSubRow and self.spellRow then
            local sp = self.spellRow
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if sp.spellID and GameTooltip.SetSpellByID then
                local okTip = pcall(GameTooltip.SetSpellByID, GameTooltip, sp.spellID)
                if not okTip then
                    GameTooltip:AddLine(sp.name or "Spell", 1, 0.92, 0.72)
                end
            else
                GameTooltip:AddLine(sp.name or "Spell", 1, 0.92, 0.72)
            end
            if sp.isDeathRecap then
                GameTooltip:AddLine(" ")
                if type(sp.sourceName) == "string" and sp.sourceName ~= "" then
                    GameTooltip:AddDoubleLine("Source:", sp.sourceName, 0.72, 0.76, 0.84, 1, 0.82, 0.45)
                end
                if not sp.amountIsSecret and type(sp.totalAmount) == "number" then
                    GameTooltip:AddDoubleLine("Damage:", "-" .. Actions.FormatStatAmount(sp.totalAmount), 0.72, 0.76, 0.84, 1, 0.42, 0.36)
                end
                if sp.overkillAmount and sp.overkillAmount > 0 then
                    GameTooltip:AddDoubleLine("Overkill:", Actions.FormatStatAmount(sp.overkillAmount), 0.72, 0.76, 0.84, 0.95, 0.55, 0.45)
                end
                if type(sp.currentHP) == "number" then
                    if type(sp.maxHealth) == "number" and sp.maxHealth > 0 then
                        local pct = math.floor((sp.currentHP / sp.maxHealth) * 100 + 0.5)
                        GameTooltip:AddDoubleLine(
                            "Remaining HP:",
                            string.format("%s / %s (%d%%)", Actions.FormatStatAmount(sp.currentHP), Actions.FormatStatAmount(sp.maxHealth), pct),
                            0.72, 0.76, 0.84, 0.88, 0.9, 0.88
                        )
                    else
                        GameTooltip:AddDoubleLine("Remaining HP:", Actions.FormatStatAmount(sp.currentHP), 0.72, 0.76, 0.84, 0.88, 0.9, 0.88)
                    end
                end
                if type(sp.relativeTime) == "number" then
                    local timingLabel = (sp.relativeTime == 0)
                        and "At death (0.0s)"
                        or string.format("%.1fs before death", math.abs(sp.relativeTime))
                    GameTooltip:AddDoubleLine("Timing:", timingLabel, 0.72, 0.76, 0.84, 0.78, 0.82, 0.88)
                end
            elseif not sp.amountIsSecret and type(sp.totalAmount) == "number" then
                GameTooltip:AddLine(" ")
                GameTooltip:AddDoubleLine("Total:", Actions.FormatStatAmount(sp.totalAmount), 0.72, 0.76, 0.84, 1, 1, 1)
                if not sp.rateIsSecret and type(sp.amountPerSecond) == "number" and sp.amountPerSecond > 0 then
                    GameTooltip:AddDoubleLine("Per Second:", Actions.FormatStatAmount(sp.amountPerSecond) .. "/s", 0.72, 0.76, 0.84, 0.9, 0.9, 0.9)
                end
                if sp.overkillAmount and sp.overkillAmount > 0 then
                    GameTooltip:AddDoubleLine("Overkill:", Actions.FormatStatAmount(sp.overkillAmount), 0.72, 0.76, 0.84, 0.95, 0.55, 0.45)
                end
            end
            GameTooltip:Show()
            return
        end

        if self.sourceRow then
            local src = self.sourceRow
            local sd = self.sessionData
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if not src.nameIsSecret and type(src.name) == "string" then
                GameTooltip:AddLine(Util.ColorizeName(Util.StripRealm(src.name), src.classFilename), 1, 1, 1)
            else
                GameTooltip:AddLine("Party Member", 1, 0.92, 0.72)
            end
            if not src.amountIsSecret and type(src.totalAmount) == "number" then
                local metric = (sd and sd.metric) or Actions.GetPartyStatMetric(state.partyStatsMetricKey)
                GameTooltip:AddDoubleLine(metric.label .. ":", Actions.FormatStatAmount(src.totalAmount), 0.72, 0.76, 0.84, 1, 1, 1)
                if metric.showRate and not src.rateIsSecret and type(src.amountPerSecond) == "number" and src.amountPerSecond > 0 then
                    GameTooltip:AddDoubleLine("Rate:", Actions.FormatStatAmount(src.amountPerSecond) .. "/s", 0.72, 0.76, 0.84, 0.9, 0.9, 0.9)
                end
                if sd and not sd.totalIsSecret and type(sd.totalAmount) == "number" and sd.totalAmount > 0 then
                    GameTooltip:AddDoubleLine("Share:", string.format("%.1f%%", (src.totalAmount / sd.totalAmount) * 100), 0.72, 0.76, 0.84, 0.84, 0.76, 0.56)
                end
            end
            if src.deathTimeSeconds and src.deathTimeSeconds > 0 then
                GameTooltip:AddDoubleLine("Died at:", Actions.FormatStatDuration(src.deathTimeSeconds), 0.72, 0.76, 0.84, 1, 0.45, 0.45)
            end
            local rowMetric = (sd and sd.metric) or Actions.GetPartyStatMetric(state.partyStatsMetricKey)
            if rowMetric and rowMetric.key == "deaths" then
                local recapRows = (src.archivedSpells and #src.archivedSpells > 0)
                    and Actions.GetArchivedSourceSpells(src)
                    or (src.deathRecapID and Actions.GetDeathRecapSpellRows and Actions.GetDeathRecapSpellRows(src.deathRecapID, 5) or nil)
                if recapRows and #recapRows > 0 then
                    local fatal = nil
                    for ri = 1, #recapRows do
                        if recapRows[ri].isDeadly then
                            fatal = recapRows[ri]
                            break
                        end
                    end
                    if fatal then
                        local killedBy = fatal.name or "Unknown"
                        if type(fatal.sourceName) == "string" and fatal.sourceName ~= "" then
                            killedBy = killedBy .. " (" .. fatal.sourceName .. ")"
                        end
                        if not fatal.amountIsSecret and type(fatal.totalAmount) == "number" and fatal.totalAmount > 0 then
                            killedBy = killedBy .. " -" .. Actions.FormatStatAmount(fatal.totalAmount)
                        end
                        GameTooltip:AddDoubleLine("Killed by:", killedBy, 0.72, 0.76, 0.84, 1, 0.55, 0.45)
                    end
                end
                GameTooltip:AddLine("Left-click: toggle death recap  ·  Right-click: options", 0.52, 0.56, 0.64)
            else
                GameTooltip:AddLine("Left-click: toggle spell breakdown  ·  Right-click: options", 0.52, 0.56, 0.64)
            end
            GameTooltip:Show()
        end
    end)

    row:SetScript("OnLeave", function(self)
        self.hoverBg:Hide()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    row:SetScript("OnClick", function(self, button)
        if self.isSpellSubRow then
            return
        end
        if not self.sourceRow then
            return
        end
        if button == "RightButton" then
            openStatRowContextMenu(self.sessionData, self.sourceRow)
        else
            local key = self.sourceRow.key
            if key then
                state.expandedPartyStats[key] = not state.expandedPartyStats[key]
                ChatWindow.Refresh()
            end
        end
    end)

    state.partyStatsPool[index] = row
    return row
end

local function openSessionMenu()
    local kind, val = ChatUI.ParseThreadId(state.activeThreadId)
    local party = (kind == "party") and Store.GetPartyById(val) or nil
    local isArchived = (party and not party.active) and true or false

    local sessions
    local dividerIndex
    local activeKey
    if isArchived then
        sessions = Actions.GetArchivedPartyStatSessions and Actions.GetArchivedPartyStatSessions(party) or {}
        if #sessions <= 1 then
            return
        end
        dividerIndex = 2
        activeKey = state.partyStatsSessionKey or "archived"
        local matched = false
        for i = 1, #sessions do
            if sessions[i].key == activeKey then
                matched = true
                break
            end
        end
        if not matched then
            activeKey = "archived"
        end
    else
        sessions = Actions.GetDamageMeterSessions()
        dividerIndex = 3
        activeKey = state.partyStatsSessionKey or "overall"
    end

    ---@type SquawkerContextMenuItem[]
    local items = {}
    for i = 1, #sessions do
        local s = sessions[i]
        if i == dividerIndex then
            table.insert(items, { isDivider = true })
        end
        local dur = Actions.FormatStatDuration(s.durationSeconds)
        local text = s.label .. (dur ~= "" and ("  |cff7c8798(" .. dur .. ")|r") or "")
        local isSelected = (s.key == activeKey)
        table.insert(items, {
            label = (isSelected and "* " or "   ") .. text,
            color = isSelected and Theme.GOLD_HIGHLIGHT or nil,
            onClick = function()
                state.partyStatsSessionKey = s.key
                state.expandedPartyStats = {}
                ChatWindow.Refresh()
            end,
        })
    end
    Widgets.ShowContextMenu("Combat Session", items)
end

---@param rightPane Frame
function ChatUI.BuildPartyStatsPane(rightPane)
    local statsPane = CreateFrame("Frame", nil, rightPane)
    Widgets.StylePanel(statsPane, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)
    statsPane:Hide()
    ui.partyStatsPane = statsPane

    -- Compact top toolbar inside the Stats pane (Session picker | Summary | Share | Reset)
    local toolbar = CreateFrame("Frame", nil, statsPane)
    toolbar:SetPoint("TOPLEFT", statsPane, "TOPLEFT", 4, -4)
    toolbar:SetPoint("TOPRIGHT", statsPane, "TOPRIGHT", -4, -4)
    toolbar:SetHeight(TOOLBAR_HEIGHT)
    ui.partyStatsToolbar = toolbar

    local tbDivider = toolbar:CreateTexture(nil, "ARTWORK")
    tbDivider:SetPoint("BOTTOMLEFT", toolbar, "BOTTOMLEFT", 0, 0)
    tbDivider:SetPoint("BOTTOMRIGHT", toolbar, "BOTTOMRIGHT", 0, 0)
    tbDivider:SetHeight(1)
    Widgets.SetColor(tbDivider, Theme.DIVIDER)

    ui.partyStatsSessionBtn = Widgets.CreateActionButton(toolbar, "Overall", openSessionMenu)
    ui.partyStatsSessionBtn:SetSize(108, 20)
    ui.partyStatsSessionBtn:SetPoint("LEFT", toolbar, "LEFT", 0, 2)
    Widgets.AttachDropdownChevron(ui.partyStatsSessionBtn)
    Widgets.AttachTooltip(ui.partyStatsSessionBtn, "Combat Session", "Switch between Overall, Current fight, or any recorded pull.")

    ui.partyStatsShareBtn = Widgets.CreateActionButton(toolbar, "Share", function(_, button)
        local kind, val = ChatUI.ParseThreadId(state.activeThreadId)
        local party = (kind == "party") and Store.GetPartyById(val) or nil
        local isArchived = (party and not party.active) and true or false
        local data
        if isArchived then
            data = Actions.GetArchivedPartyStatsData(party, state.partyStatsMetricKey, state.partyStatsSessionKey)
        else
            local sessionOpt = Actions.ResolveDamageMeterSession(state.partyStatsSessionKey)
            data = Actions.GetDamageMeterSessionData(sessionOpt, state.partyStatsMetricKey)
        end
        if isArchived or button == "RightButton" then
            local lines, err = Actions.BuildDamageMeterReportLines(data, 10)
            if err or #lines == 0 then
                Util.Print(err or "No stats to copy.")
                return
            end
            if ns.UI and ns.UI.CopyDialog then
                ns.UI.CopyDialog.Show(table.concat(lines, "\n"), "Copy Party Stats (Ctrl+C)")
            end
        else
            local sent, err = Actions.ReportDamageMeterToParty(data, 5)
            if not sent and err then
                Util.Print(err)
            end
        end
    end)
    ui.partyStatsShareBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    ui.partyStatsShareBtn:SetSize(48, 20)
    ui.partyStatsShareBtn:SetPoint("RIGHT", toolbar, "RIGHT", 0, 2)
    Widgets.AttachTooltip(ui.partyStatsShareBtn, "Share Stats", "Left-click: post top 5 to party/raid chat  ·  Right-click: copy summary.")

    local summaryText = toolbar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Widgets.SetFontSize(summaryText, 11)
    summaryText:SetPoint("LEFT", ui.partyStatsSessionBtn, "RIGHT", 8, 0)
    summaryText:SetPoint("RIGHT", ui.partyStatsShareBtn, "LEFT", -8, 0)
    summaryText:SetJustifyH("CENTER")
    summaryText:SetWordWrap(false)
    summaryText:SetTextColor(0.74, 0.72, 0.66)
    ui.partyStatsSummaryText = summaryText

    -- Scrollable content area below toolbar
    local listWrap = CreateFrame("Frame", nil, statsPane)
    listWrap:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", -4, -2)
    listWrap:SetPoint("BOTTOMRIGHT", statsPane, "BOTTOMRIGHT", 0, 0)
    ui.partyStatsListWrap = listWrap

    ui.partyStatsScroll, ui.partyStatsChild, ui.partyStatsTrack, ui.updatePartyStatsScroll = Widgets.CreateScrollPane(listWrap, {
        trackWidth = 6,
        right = -10,
        childWidth = 340,
        wheelStep = 36,
    })

    ui.partyStatsEmpty = listWrap:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.partyStatsEmpty:SetPoint("CENTER", ui.partyStatsScroll, "CENTER", 0, 12)
    ui.partyStatsEmpty:SetPoint("LEFT", ui.partyStatsScroll, "LEFT", 16, 0)
    ui.partyStatsEmpty:SetPoint("RIGHT", ui.partyStatsScroll, "RIGHT", -16, 0)
    ui.partyStatsEmpty:SetJustifyH("CENTER")
    ui.partyStatsEmpty:Hide()

    ui.partyStatsEnableBtn = Widgets.CreateActionButton(listWrap, "Enable WoW Damage Meter", function()
        Actions.EnableDamageMeter()
        if Actions.ApplyBlizzardDamageMeterVisibility then
            Actions.ApplyBlizzardDamageMeterVisibility()
        end
        ChatWindow.Refresh()
    end)
    ui.partyStatsEnableBtn:SetSize(170, 24)
    ui.partyStatsEnableBtn:SetPoint("TOP", ui.partyStatsEmpty, "BOTTOM", 0, -10)
    ui.partyStatsEnableBtn:Hide()
end

---@param tex Texture
---@param classFile? string
---@param specIconID? number
local function applySourceIcon(tex, classFile, specIconID)
    if specIconID and specIconID > 0 then
        tex:SetTexture(specIconID)
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        tex:Show()
        return
    end
    if not Widgets.SetClassIcon(tex, classFile) then
        tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    tex:Show()
end

---@param party SquawkerPartyThread?
---@return string?
local function buildOutOfZoneHint(party)
    if not party or not party.active or not party.members then
        return nil
    end
    local myZone = Util.SafeString((GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or nil)
    if not myZone or myZone == "" then
        return nil
    end
    local myZoneLower = myZone:lower()
    local awayCount = 0
    for key, m in pairs(party.members) do
        if type(m) == "table" and not m.left and not m.offline and not Util.IsSelfPlayer(key, m --[[@as SquawkerPlayer]]) then
            local mZone = Util.SafeString(m.zone)
            if mZone and mZone ~= "" and mZone:lower() ~= myZoneLower then
                awayCount = awayCount + 1
            end
        end
    end
    if awayCount <= 0 then
        return nil
    end
    local noun = awayCount == 1 and "party member is" or "party members are"
    return string.format("%d %s in another zone — combat stats only record when fighting together.", awayCount, noun)
end

---@param party SquawkerPartyThread?
function ChatUI.RenderPartyStats(party)
    if not ui.partyStatsChild then
        return
    end

    local function hideAllRows()
        for i = 1, #state.partyStatsPool do
            state.partyStatsPool[i]:Hide()
        end
    end

    local function showEmpty(msg, showEnableBtn)
        hideAllRows()
        if ui.partyStatsRangeNote then
            ui.partyStatsRangeNote:Hide()
        end
        ui.partyStatsEmpty:SetText(msg)
        ui.partyStatsEmpty:Show()
        if ui.partyStatsEnableBtn then
            ui.partyStatsEnableBtn:SetShown(showEnableBtn and true or false)
        end
        state.partyStatsContentHeight = 1
        ui.partyStatsChild:SetHeight(1)
        ui.partyStatsScroll:SetVerticalScroll(0)
        ui.updatePartyStatsScroll(1)
    end

    local status = Actions.GetDamageMeterStatus()
    local isLiveParty = (party and party.active) and true or false
    local isArchivedParty = (party and not isLiveParty) and true or false

    local sessionOpt = nil
    local data = nil
    local usingBackfill = false

    if isArchivedParty then
        local archivedSessions = Actions.GetArchivedPartyStatSessions and Actions.GetArchivedPartyStatSessions(party) or {}
        local selectedArchived = archivedSessions[1]
        if #archivedSessions > 1 and type(state.partyStatsSessionKey) == "string" then
            for i = 1, #archivedSessions do
                if archivedSessions[i].key == state.partyStatsSessionKey then
                    selectedArchived = archivedSessions[i]
                    break
                end
            end
        end
        if ui.partyStatsSessionBtn then
            if #archivedSessions > 1 and selectedArchived then
                ui.partyStatsSessionBtn:Enable()
                if ui.partyStatsSessionBtn._label then
                    local btnLabel = selectedArchived.label or "Run Overall"
                    if #btnLabel > 13 then
                        btnLabel = btnLabel:sub(1, 12) .. ".."
                    end
                    ui.partyStatsSessionBtn._label:SetText(btnLabel)
                end
            else
                ui.partyStatsSessionBtn:Disable()
                if ui.partyStatsSessionBtn._label then
                    ui.partyStatsSessionBtn._label:SetText("|cff8c96a6Run Overall|r")
                end
            end
        end
        data = Actions.GetArchivedPartyStatsData(party, state.partyStatsMetricKey, selectedArchived and selectedArchived.key or nil)
        local hasAnySaved = (data ~= nil)
        if ui.partyStatsShareBtn then
            ui.partyStatsShareBtn:ClearAllPoints()
            ui.partyStatsShareBtn:SetPoint("RIGHT", ui.partyStatsToolbar, "RIGHT", 0, 2)
            ui.partyStatsShareBtn:SetShown(hasAnySaved and data ~= nil and #data.sources > 0)
            if ui.partyStatsShareBtn._label then
                ui.partyStatsShareBtn._label:SetText("Copy")
            end
        end
        if not hasAnySaved then
            if ui.partyStatsSummaryText then
                ui.partyStatsSummaryText:SetText("")
            end
            showEmpty("No combat stats were recorded for this party.", false)
            return
        end
    else
        if ui.partyStatsSessionBtn then
            ui.partyStatsSessionBtn:Enable()
        end
        if ui.partyStatsShareBtn then
            ui.partyStatsShareBtn:ClearAllPoints()
            ui.partyStatsShareBtn:SetPoint("RIGHT", ui.partyStatsToolbar, "RIGHT", 0, 2)
            ui.partyStatsShareBtn:Show()
            if ui.partyStatsShareBtn._label then
                ui.partyStatsShareBtn._label:SetText("Share")
            end
        end

        if not status.supported then
            if ui.partyStatsSummaryText then
                ui.partyStatsSummaryText:SetText("")
            end
            showEmpty(status.failureReason or "WoW Damage Meter API is not available on this client.", false)
            return
        end

        sessionOpt = Actions.ResolveDamageMeterSession(state.partyStatsSessionKey)
        state.partyStatsSessionKey = sessionOpt.key

        if ui.partyStatsSessionBtn and ui.partyStatsSessionBtn._label then
            local btnLabel = sessionOpt.label or "Overall"
            if #btnLabel > 13 then
                btnLabel = btnLabel:sub(1, 12) .. ".."
            end
            ui.partyStatsSessionBtn._label:SetText(btnLabel)
        end

        if not status.available then
            if ui.partyStatsSummaryText then
                ui.partyStatsSummaryText:SetText("")
            end
            showEmpty(status.failureReason or "WoW Damage Meter is currently unavailable.", status.canEnable)
            return
        end

        data = Actions.GetDamageMeterSessionData(sessionOpt, state.partyStatsMetricKey)
        -- Fall back to run stats shared by a groupmate until the local meter has its own data (mid-run join).
        -- Shared stats are whole-run totals, so only use them for the Overall selection.
        local hasLive = data ~= nil and type(data.sources) == "table" and #data.sources > 0
        if not hasLive and sessionOpt and sessionOpt.key == "overall" and party and type(party.backfilledStats) == "table" and Actions.GetArchivedPartyStatsData then
            ---@diagnostic disable-next-line: missing-fields
            local sharedHolder = { stats = party.backfilledStats } ---@type SquawkerPartyThread
            local shared = Actions.GetArchivedPartyStatsData(sharedHolder, state.partyStatsMetricKey)
            if shared and #shared.sources > 0 then
                data = shared
                usingBackfill = true
            end
        end
    end

    local sources = (data and data.sources) or {}

    if ui.partyStatsSummaryText then
        if data and #sources > 0 then
            local parts = {}
            local durStr = Actions.FormatStatDuration(data.durationSeconds)
            if durStr ~= "" then
                table.insert(parts, durStr)
            end
            if not data.totalIsSecret and type(data.totalAmount) == "number" and data.totalAmount > 0 then
                table.insert(parts, "Total: " .. Actions.FormatStatAmount(data.totalAmount))
            elseif data.hasSecrets then
                table.insert(parts, "Live (In Combat)")
            end
            if usingBackfill then
                local sharedBy = party and party.backfilledStats and party.backfilledStats.sharedBy or nil
                table.insert(parts, (type(sharedBy) == "string" and sharedBy ~= "") and ("Shared by " .. sharedBy) or "Shared by groupmate")
            end
            ui.partyStatsSummaryText:SetText(table.concat(parts, "  ·  "))
        else
            ui.partyStatsSummaryText:SetText("")
        end
    end

    local outOfZoneHint = isLiveParty and buildOutOfZoneHint(party) or nil

    if not data or #sources == 0 then
        local emptyMsg
        if isArchivedParty then
            emptyMsg = "No " .. Actions.GetPartyStatMetric(state.partyStatsMetricKey).label:lower() .. " was recorded in this archived run."
        elseif status.canEnable then
            emptyMsg = "No combat data recorded yet.\nIf Blizzard's Damage Meter is disabled, click below to enable it."
        else
            emptyMsg = "No " .. Actions.GetPartyStatMetric(state.partyStatsMetricKey).label:lower() .. " recorded for " .. ((sessionOpt and sessionOpt.label) or "this session") .. " yet.\nEnter combat to populate live party stats."
        end
        if outOfZoneHint then
            emptyMsg = emptyMsg .. "\n\n|cffe0b868" .. outOfZoneHint .. "|r"
        end
        showEmpty(emptyMsg, (not isArchivedParty) and status.canEnable)
        return
    end

    ui.partyStatsEmpty:Hide()
    if ui.partyStatsEnableBtn then
        ui.partyStatsEnableBtn:Hide()
    end

    local contentWidth = math.max(180, Widgets.GetMeasuredWidth(ui.partyStatsScroll, 340) - 4)
    ui.partyStatsChild:SetWidth(contentWidth)

    local metric = data.metric
    local y = 0
    local poolIdx = 0

    for i = 1, #sources do
        local src = sources[i]
        poolIdx = poolIdx + 1
        local row = getOrCreateStatRow(poolIdx)
        row.isSpellSubRow = false
        row.sourceRow = src
        row.spellRow = nil
        row.sessionData = data

        row:SetHeight(STATS_ROW_HEIGHT)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", ui.partyStatsChild, "TOPLEFT", 0, -y)
        row:SetWidth(contentWidth)

        local isExpanded = state.expandedPartyStats[src.key] and true or false
        row.treeLine:Hide()
        row.expandLabel:Show()
        row.expandLabel:SetText(isExpanded and "-" or "+")
        row.rankText:Show()
        row.rankText:SetText(tostring(src.rank))
        row.accent:Show()

        row.icon:ClearAllPoints()
        row.icon:SetSize(18, 18)
        row.icon:SetPoint("LEFT", row.rankText, "RIGHT", 5, 0)
        applySourceIcon(row.icon, src.classFilename, src.specIconID)

        local r, g, b = Util.GetClassRGB(src.classFilename)
        row.accent:SetColorTexture(r, g, b, 0.95)
        row.bar:ClearAllPoints()
        row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", 2, -2)
        row.bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -2, 2)
        row.bar:SetStatusBarColor(r, g, b, src.isLocalPlayer and 0.42 or 0.30)

        -- Native StatusBar accepts both normal numbers and 12.0 secret values directly
        if data.maxAmount ~= nil and src.totalAmount ~= nil then
            if data.maxIsSecret or src.amountIsSecret then
                row.bar:SetMinMaxValues(0, data.maxAmount)
                row.bar:SetValue(src.totalAmount)
            elseif type(data.maxAmount) == "number" and data.maxAmount > 0 and type(src.totalAmount) == "number" then
                row.bar:SetMinMaxValues(0, data.maxAmount)
                row.bar:SetValue(src.totalAmount)
            else
                row.bar:SetMinMaxValues(0, 1)
                row.bar:SetValue(0)
            end
        else
            row.bar:SetMinMaxValues(0, 1)
            row.bar:SetValue(0)
        end

        Widgets.SetFontSize(row.nameText, 12)
        if src.nameIsSecret then
            -- Pass secret string directly to FontString without Lua string ops
            row.nameText:SetText(src.name)
            row.nameText:SetTextColor(r, g, b)
        else
            local displayName = (type(src.name) == "string" and src.name ~= "") and Util.StripRealm(src.name) or "Unknown"
            local youTag = src.isLocalPlayer and " |cff7c8798(You)|r" or ""
            row.nameText:SetText(Util.ColorizeName(displayName, src.classFilename) .. youTag)
            row.nameText:SetTextColor(1, 1, 1)
        end

        Widgets.SetFontSize(row.valueText, 11)
        if src.amountIsSecret then
            if metric.showRate and src.amountPerSecond ~= nil then
                row.valueText:SetFormattedText("%.0f (%.1f/s)", src.totalAmount, src.amountPerSecond)
            else
                row.valueText:SetFormattedText("%.0f", src.totalAmount)
            end
            row.valueText:SetTextColor(0.95, 0.93, 0.88)
        else
            local amtStr = Actions.FormatStatAmount(src.totalAmount)
            local extras = {}
            if metric.showRate and not src.rateIsSecret and type(src.amountPerSecond) == "number" and src.amountPerSecond > 0 then
                table.insert(extras, Actions.FormatStatAmount(src.amountPerSecond) .. "/s")
            end
            if not data.totalIsSecret and type(data.totalAmount) == "number" and data.totalAmount > 0 and type(src.totalAmount) == "number" then
                table.insert(extras, string.format("%.0f%%", (src.totalAmount / data.totalAmount) * 100))
            end
            if #extras > 0 then
                row.valueText:SetText("|cfff2ece0" .. amtStr .. "|r  |cff9aa4b4(" .. table.concat(extras, ", ") .. ")|r")
            else
                row.valueText:SetText("|cfff2ece0" .. amtStr .. "|r")
            end
        end

        row.divider:SetShown(not isExpanded)
        row:Show()
        y = y + STATS_ROW_HEIGHT

        -- Expanded Spell Breakdown sub-rows
        if isExpanded then
            local spells = (isArchivedParty or usingBackfill)
                and Actions.GetArchivedSourceSpells(src)
                or Actions.GetDamageMeterSourceSpells(sessionOpt, state.partyStatsMetricKey, src)
            local showCount = math.min(#spells, MAX_SPELLS_PER_SOURCE)
            for sIdx = 1, showCount do
                local sp = spells[sIdx]
                poolIdx = poolIdx + 1
                local subRow = getOrCreateStatRow(poolIdx)
                subRow.isSpellSubRow = true
                subRow.sourceRow = src
                subRow.spellRow = sp
                subRow.sessionData = data

                subRow:SetHeight(SPELL_ROW_HEIGHT)
                subRow:ClearAllPoints()
                subRow:SetPoint("TOPLEFT", ui.partyStatsChild, "TOPLEFT", 0, -y)
                subRow:SetWidth(contentWidth)

                subRow.treeLine:Show()
                subRow.expandLabel:Hide()
                subRow.rankText:Hide()
                subRow.accent:Hide()

                subRow.icon:ClearAllPoints()
                subRow.icon:SetSize(14, 14)
                subRow.icon:SetPoint("LEFT", subRow, "LEFT", 24, 0)
                subRow.icon:SetTexture(sp.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                subRow.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                subRow.icon:Show()

                subRow.bar:ClearAllPoints()
                subRow.bar:SetPoint("TOPLEFT", subRow, "TOPLEFT", 20, -2)
                subRow.bar:SetPoint("BOTTOMRIGHT", subRow, "BOTTOMRIGHT", -2, 2)
                if sp.isDeathRecap then
                    if sp.isDeadly then
                        subRow.bar:SetStatusBarColor(0.85, 0.24, 0.24, 0.32)
                    else
                        subRow.bar:SetStatusBarColor(0.76, 0.36, 0.26, 0.22)
                    end
                else
                    subRow.bar:SetStatusBarColor(0.78, 0.64, 0.34, 0.22)
                end

                if sp.maxAmount ~= nil and sp.totalAmount ~= nil then
                    if sp.amountIsSecret or Safe.IsSecret(sp.maxAmount) then
                        subRow.bar:SetMinMaxValues(0, sp.maxAmount)
                        subRow.bar:SetValue(sp.totalAmount)
                    elseif type(sp.maxAmount) == "number" and sp.maxAmount > 0 and type(sp.totalAmount) == "number" then
                        subRow.bar:SetMinMaxValues(0, sp.maxAmount)
                        subRow.bar:SetValue(sp.totalAmount)
                    else
                        subRow.bar:SetMinMaxValues(0, 1)
                        subRow.bar:SetValue(0)
                    end
                else
                    subRow.bar:SetMinMaxValues(0, 1)
                    subRow.bar:SetValue(0)
                end

                local tags = ""
                if sp.isDeathRecap then
                    if type(sp.sourceName) == "string" and sp.sourceName ~= "" then
                        tags = tags .. " |cff9aa4b4(" .. sp.sourceName .. ")|r"
                    end
                    if sp.isDeadly then
                        tags = tags .. " |cffff5555[Killing Blow]|r"
                    end
                elseif sp.isDeadly then
                    tags = tags .. " |cffff5555[Deadly]|r"
                elseif sp.isAvoidable then
                    tags = tags .. " |cffffd166[Avoidable]|r"
                end

                Widgets.SetFontSize(subRow.nameText, 11)
                subRow.nameText:SetText("|cffd6d0c4" .. (sp.name or "Spell") .. "|r" .. tags)

                Widgets.SetFontSize(subRow.valueText, 10)
                if sp.amountIsSecret then
                    subRow.valueText:SetFormattedText("%.0f", sp.totalAmount)
                    subRow.valueText:SetTextColor(0.84, 0.80, 0.72)
                elseif sp.isDeathRecap then
                    local relStr = (type(sp.relativeTime) == "number") and string.format("|cff7c8798%.1fs|r  ", sp.relativeTime) or ""
                    local dmgStr = (type(sp.totalAmount) == "number" and sp.totalAmount > 0)
                        and ("|cffff6b52-" .. Actions.FormatStatAmount(sp.totalAmount) .. "|r")
                        or "|cffc8c2b60|r"
                    local okStr = (sp.overkillAmount and sp.overkillAmount > 0)
                        and ("  |cff9aa4b4(OK " .. Actions.FormatStatAmount(sp.overkillAmount) .. ")|r")
                        or ""
                    subRow.valueText:SetText(relStr .. dmgStr .. okStr)
                else
                    local spAmt = Actions.FormatStatAmount(sp.totalAmount)
                    local pctStr = ""
                    if not src.amountIsSecret and type(src.totalAmount) == "number" and src.totalAmount > 0 and type(sp.totalAmount) == "number" then
                        pctStr = string.format("  |cff7c8798(%.0f%%)|r", (sp.totalAmount / src.totalAmount) * 100)
                    end
                    subRow.valueText:SetText("|cffc8c2b6" .. spAmt .. "|r" .. pctStr)
                end

                subRow.divider:SetShown(sIdx == showCount)
                subRow:Show()
                y = y + SPELL_ROW_HEIGHT
            end
        end
    end

    for i = poolIdx + 1, #state.partyStatsPool do
        state.partyStatsPool[i]:Hide()
    end

    if outOfZoneHint then
        if not ui.partyStatsRangeNote then
            local note = ui.partyStatsChild:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            note:SetJustifyH("LEFT")
            note:SetWordWrap(true)
            ui.partyStatsRangeNote = note
        end
        ui.partyStatsRangeNote:ClearAllPoints()
        ui.partyStatsRangeNote:SetPoint("TOPLEFT", ui.partyStatsChild, "TOPLEFT", 10, -(y + 8))
        ui.partyStatsRangeNote:SetPoint("TOPRIGHT", ui.partyStatsChild, "TOPRIGHT", -10, -(y + 8))
        ui.partyStatsRangeNote:SetText("|cffe0b868" .. outOfZoneHint .. "|r")
        ui.partyStatsRangeNote:Show()
        local noteH = ui.partyStatsRangeNote:GetStringHeight() or 0
        if noteH < 14 then
            noteH = 14
        end
        y = y + 8 + noteH + 4
    elseif ui.partyStatsRangeNote then
        ui.partyStatsRangeNote:Hide()
    end

    local totalH = math.max(1, y + 6)
    state.partyStatsContentHeight = totalH
    ui.partyStatsChild:SetHeight(totalH)
    ui.updatePartyStatsScroll(totalH)
end
