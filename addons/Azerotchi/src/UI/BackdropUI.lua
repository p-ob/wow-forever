---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiBackdropUIModule
---@diagnostic disable-next-line: missing-fields
local BackdropUI = {}
ns.BackdropUI = BackdropUI

local frame = nil
local sceneryTitleFS = nil
local autoBtn = nil
local cards = {}

-- Left-pane Shell Finish elements
local shellPreviewTex = nil
local shellPreviewBgTex = nil
local shellPreviewPetTex = nil
local shellNameFS = nil
local shellRows = {}

local CARD_W = 112
local CARD_H = 86
local CARD_GAP_X = 9
local CARD_GAP_Y = 7

local function bindCardTooltip(btn, getTitleAndLines)
    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        local title, lines, titleColor = getTitleAndLines()
        local tr = titleColor and titleColor[1] or 1
        local tg = titleColor and titleColor[2] or 0.88
        local tb = titleColor and titleColor[3] or 0.45
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, tr, tg, tb)
        if lines then
            for i = 1, #lines do
                local line = lines[i]
                if type(line) == "table" then
                    GameTooltip:AddLine(line[1], line[2] or 0.9, line[3] or 0.9, line[4] or 0.9, true)
                else
                    GameTooltip:AddLine(line, 0.9, 0.9, 0.9, true)
                end
            end
        end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

---@param finishDef AzerotchiShellFinishDef
---@return boolean unlocked
---@return AzerotchiMilestoneDef? msDef
local function resolveFinishStatus(finishDef)
    if not finishDef.cosmeticId then
        return true, nil
    end
    local msDef = ns.Milestones and ns.Milestones.GetByCosmetic and ns.Milestones.GetByCosmetic(finishDef.cosmeticId) or nil
    if not msDef then
        return true, nil
    end
    local unlocked = ns.Store and ns.Store.IsMilestoneUnlocked and ns.Store.IsMilestoneUnlocked(msDef.id) or false
    return unlocked, msDef
end

---@param parent? any
local function buildFrame(parent)
    local host = parent or (ns.HubUI and ns.HubUI.GetContentHost and ns.HubUI.GetContentHost()) or UIParent
    local f = CreateFrame("Frame", "AzerotchiBackdropFrame", host)
    if host ~= UIParent then
        f:SetAllPoints(host)
    else
        f:SetSize(594, 410)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    f:EnableMouse(true)

    -- ===== LEFT PANE: SHELL FINISHES =====
    local shellHeading = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    shellHeading:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -8)
    shellHeading:SetText("Shell Finishes")

    local previewBox = CreateFrame("Frame", nil, f)
    previewBox:SetSize(204, 152)
    previewBox:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -30)
    ns.ThemeUI.ApplyCardChrome(previewBox, false)

    shellPreviewTex = previewBox:CreateTexture(nil, "ARTWORK", nil, 0)
    shellPreviewTex:SetSize(124, 124)
    shellPreviewTex:SetPoint("CENTER", previewBox, "CENTER", 0, 9)
    f._shellPreviewTex = shellPreviewTex

    -- Live backdrop & companion rendered inside the 3D preview shell's LCD cavity (#425)
    shellPreviewBgTex = previewBox:CreateTexture(nil, "ARTWORK", nil, 1)
    shellPreviewBgTex:SetSize(58, 46)
    shellPreviewBgTex:SetPoint("CENTER", shellPreviewTex, "CENTER", 0, 1)

    shellPreviewPetTex = previewBox:CreateTexture(nil, "OVERLAY", nil, 0)
    shellPreviewPetTex:SetSize(30, 30)
    shellPreviewPetTex:SetPoint("CENTER", shellPreviewBgTex, "CENTER", 0, 1)

    local plateBg = previewBox:CreateTexture(nil, "ARTWORK", nil, 2)
    plateBg:SetPoint("BOTTOMLEFT", previewBox, "BOTTOMLEFT", 2, 2)
    plateBg:SetPoint("BOTTOMRIGHT", previewBox, "BOTTOMRIGHT", -2, 2)
    plateBg:SetHeight(20)
    ns.ThemeUI.ApplyVerticalGradient(plateBg, { 0.14, 0.11, 0.085, 0.92 }, { 0.07, 0.055, 0.045, 0.96 })

    shellNameFS = previewBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    shellNameFS:SetPoint("LEFT", plateBg, "LEFT", 8, 0)
    shellNameFS:SetPoint("RIGHT", plateBg, "RIGHT", -8, 0)
    shellNameFS:SetJustifyH("CENTER")
    shellNameFS:SetText("Heirloom Bronze")

    local finishes = ns.Assets.SHELL_FINISHES or {}
    shellRows = {}
    local rowH = 38
    local rowGap = 5
    local listStartY = -190
    for i = 1, #finishes do
        local sf = finishes[i]
        local btn = CreateFrame("Button", nil, f)
        btn:SetSize(204, rowH)
        btn:SetPoint("TOPLEFT", f, "TOPLEFT", 12, listStartY - (i - 1) * (rowH + rowGap))

        local bg, border = ns.ThemeUI.ApplyCardChrome(btn, false)
        local hl = btn:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(bg)
        hl:SetColorTexture(0.96, 0.80, 0.38, 0.14)

        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetSize(28, 28)
        icon:SetPoint("LEFT", btn, "LEFT", 6, 0)
        icon:SetTexture(sf.texture, "CLAMP", "CLAMP", "LINEAR")

        local nameFS = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        nameFS:SetPoint("TOPLEFT", btn, "TOPLEFT", 40, -5)
        nameFS:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -6, -5)
        nameFS:SetJustifyH("LEFT")
        nameFS:SetText(sf.name)

        local progBg = btn:CreateTexture(nil, "ARTWORK", nil, 0)
        progBg:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 40, 6)
        progBg:SetSize(84, 5)
        progBg:SetColorTexture(0.06, 0.05, 0.04, 0.92)
        progBg:Hide()

        local progFill = btn:CreateTexture(nil, "ARTWORK", nil, 1)
        progFill:SetPoint("LEFT", progBg, "LEFT", 0, 0)
        progFill:SetSize(1, 5)
        progFill:SetColorTexture(0.76, 0.58, 0.24, 0.95)
        progFill:Hide()

        local statusFS = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        statusFS:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 40, 4)
        statusFS:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -6, 4)
        statusFS:SetJustifyH("LEFT")
        statusFS:SetText("")

        btn:SetScript("OnClick", function()
            local unlocked, msDef = resolveFinishStatus(sf)
            if not unlocked then
                if msDef and ns.MilestonesUI and ns.MilestonesUI.FocusMilestone then
                    if ns.Sound then ns.Sound.Play("button", { manual = true }) end
                    ns.MilestonesUI.FocusMilestone(msDef.id)
                end
                return
            end
            local pet = ns.Store.GetActivePet()
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            ns.Store.SetEquippedShellFinish(sf.id, pet)
            BackdropUI.Refresh()
        end)

        bindCardTooltip(btn, function()
            local unlocked, msDef = resolveFinishStatus(sf)
            local pet = ns.Store.GetActivePet()
            local curId = ns.Store.GetEquippedShellFinish(pet)
            local rar = (msDef and ns.Milestones and ns.Milestones.GetRarityDef) and ns.Milestones.GetRarityDef(msDef) or nil
            local lines = { { sf.desc, 0.92, 0.90, 0.86 } }
            if unlocked then
                if msDef then
                    local unlockText = "Unlocked by: " .. msDef.name
                    if msDef.desc and msDef.desc ~= "" then
                        unlockText = unlockText .. " — " .. msDef.desc
                    end
                    lines[#lines + 1] = { unlockText, 0.72, 0.82, 0.96 }
                else
                    lines[#lines + 1] = { "Starter shell finish (unlocked by default).", 0.78, 0.72, 0.60 }
                end
                if curId == sf.id then
                    lines[#lines + 1] = { "|cff6ee87aEquipped|r", 1, 1, 1 }
                end
                local titleCol = rar and { rar.r, rar.g, rar.b } or nil
                return sf.name, lines, titleCol
            elseif msDef then
                local cur, target = ns.Milestones.GetProgress(msDef, pet)
                local fmt = (ns.Milestones and ns.Milestones.FormatNumber) or tostring
                lines[#lines + 1] = {
                    "Unlock: " .. msDef.name .. " — " .. (msDef.desc or "") .. " (" .. fmt(cur) .. " / " .. fmt(target) .. ")",
                    0.96, 0.84, 0.52,
                }
                lines[#lines + 1] = { "Click to view in Milestones", 0.40, 0.85, 0.94 }
            end
            return sf.name, lines, { 0.72, 0.68, 0.64 }
        end)

        shellRows[i] = {
            def = sf,
            btn = btn,
            bg = bg,
            border = border,
            icon = icon,
            nameFS = nameFS,
            statusFS = statusFS,
            progBg = progBg,
            progFill = progFill,
        }
    end
    f._shellRows = shellRows

    -- ===== RIGHT PANE: TRAVEL SCENERY / BACKDROPS =====
    sceneryTitleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    sceneryTitleFS:SetPoint("TOPLEFT", f, "TOPLEFT", 230, -8)
    sceneryTitleFS:SetText("Travel Scenery")

    autoBtn = ns.ThemeUI.CreateButton(f, 162, 22, "Auto (Current Map)", "tab", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        ns.Store.SetBackdropMode("auto")
        BackdropUI.Refresh()
    end)
    autoBtn:SetPoint("TOPRIGHT", f, "TOPLEFT", 584, -4)
    f._autoBtn = autoBtn

    local catalog = ns.Assets.BACKDROP_CATALOG or {}
    local startX = 230
    local startY = -36

    cards = {}
    for i = 1, #catalog do
        local info = catalog[i]
        local col = (i - 1) % 3
        local row = math.floor((i - 1) / 3)

        local btn = CreateFrame("Button", nil, f)
        btn:SetSize(CARD_W, CARD_H)
        btn:SetPoint("TOPLEFT", f, "TOPLEFT", startX + col * (CARD_W + CARD_GAP_X), startY - row * (CARD_H + CARD_GAP_Y))

        local bg, border = ns.ThemeUI.ApplyCardChrome(btn, false)
        local hl = btn:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(bg)
        hl:SetColorTexture(0.96, 0.80, 0.38, 0.14)

        local preview = btn:CreateTexture(nil, "ARTWORK", nil, 1)
        preview:SetPoint("TOPLEFT", btn, "TOPLEFT", 3, -3)
        preview:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -3, 20)
        local bTex, u1, u2, v1, v2, bFilter = ns.Assets.GetBackdropTexCoords(info.id)
        preview:SetTexture(bTex, "CLAMP", "CLAMP", bFilter or "NEAREST")
        preview:SetTexCoord(u1, u2, v1, v2)

        local lockBadge = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lockBadge:SetPoint("CENTER", preview, "CENTER", 0, 0)
        lockBadge:SetText("|cff9b8b72???|r")
        lockBadge:Hide()

        local label = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 4, 4)
        label:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -4, 4)
        label:SetJustifyH("CENTER")
        label:SetText(info.name)

        btn:SetScript("OnClick", function()
            if not ns.Store.IsBackdropDiscovered(info.id) then
                local msDef = ns.Milestones and ns.Milestones.GetByBackdrop and ns.Milestones.GetByBackdrop(info.id) or nil
                if msDef and ns.MilestonesUI and ns.MilestonesUI.FocusMilestone then
                    if ns.Sound then ns.Sound.Play("button", { manual = true }) end
                    ns.MilestonesUI.FocusMilestone(msDef.id)
                end
                return
            end
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            ns.Store.SetBackdropMode(info.id)
            BackdropUI.Refresh()
        end)

        bindCardTooltip(btn, function()
            local msDef = ns.Milestones and ns.Milestones.GetByBackdrop and ns.Milestones.GetByBackdrop(info.id) or nil
            local rar = (msDef and ns.Milestones and ns.Milestones.GetRarityDef) and ns.Milestones.GetRarityDef(msDef) or nil
            if ns.Store.IsBackdropDiscovered(info.id) then
                local pinned = (ns.Store.GetBackdropMode() == info.id)
                local lines = {}
                if msDef then
                    local unlockText = "Unlocked by: " .. msDef.name
                    if msDef.desc and msDef.desc ~= "" then
                        unlockText = unlockText .. " — " .. msDef.desc
                    end
                    lines[#lines + 1] = { unlockText, 0.72, 0.82, 0.96 }
                else
                    lines[#lines + 1] = { "Starter scenery — " .. (info.hint or "Unlocked by default."), 0.78, 0.72, 0.60 }
                end
                if pinned then
                    lines[#lines + 1] = { "|cff6ee87aPinned|r", 1, 1, 1 }
                end
                local titleCol = rar and { rar.r, rar.g, rar.b } or nil
                return info.name, lines, titleCol
            end
            local lockedLines = { { "|cffaaaaaaLocked|r", 1, 1, 1 } }
            if msDef then
                lockedLines[#lockedLines + 1] = {
                    "Unlock: " .. msDef.name .. " — " .. (msDef.desc or info.hint or ""),
                    0.96, 0.84, 0.52,
                }
                lockedLines[#lockedLines + 1] = { "Click to view in Milestones", 0.40, 0.85, 0.94 }
            else
                lockedLines[#lockedLines + 1] = { info.hint, 0.9, 0.9, 0.9 }
            end
            return "Undiscovered Scenery", lockedLines, { 0.72, 0.68, 0.64 }
        end)

        cards[i] = {
            info = info,
            btn = btn,
            border = border,
            preview = preview,
            lockBadge = lockBadge,
            label = label,
        }
    end
    f._cards = cards

    f:Hide()
    return f
end

---@param parent? any
function BackdropUI.Init(parent)
    if not frame then
        frame = buildFrame(parent)
    end
end

---@param shown boolean
function BackdropUI.SetPanelVisible(shown)
    if not frame then
        return
    end
    if shown then
        frame:Show()
    else
        frame:Hide()
    end
end

function BackdropUI.Refresh()
    if not frame then
        return
    end
    local P = ns.ThemeUI.PALETTE
    local pet = ns.Store.GetActivePet()
    local curFinishId = ns.Store.GetEquippedShellFinish(pet)
    local curFinishDef = ns.Assets.GetShellFinishDef(curFinishId)

    if shellPreviewTex then
        shellPreviewTex:SetTexture(curFinishDef.texture, "CLAMP", "CLAMP", "LINEAR")
    end
    if shellPreviewBgTex then
        local mode = ns.Store.GetBackdropMode()
        local previewBgId = (mode ~= "auto" and mode) or (ns.ShellUI and ns.ShellUI.GetBackdrop and ns.ShellUI.GetBackdrop()) or "forest"
        local bTex, bu1, bu2, bv1, bv2, bFilter = ns.Assets.GetBackdropTexCoords(previewBgId)
        if bTex then
            shellPreviewBgTex:SetTexture(bTex, "CLAMP", "CLAMP", bFilter or "NEAREST")
            shellPreviewBgTex:SetTexCoord(bu1, bu2, bv1, bv2)
            shellPreviewBgTex:Show()
        end
    end
    if shellPreviewPetTex then
        if pet then
            local pTex, pu1, pu2, pv1, pv2, pFilter
            if pet.stage == "egg" then
                pTex, pu1, pu2, pv1, pv2, pFilter = ns.Assets.GetEggTexCoords(pet.species, 1)
            else
                pTex, pu1, pu2, pv1, pv2, pFilter = ns.Assets.GetPetTexCoords(pet.species, pet.stage == "adult" and "adult" or "baby", "idle", 1, false)
            end
            if pTex then
                shellPreviewPetTex:SetTexture(pTex, "CLAMP", "CLAMP", pFilter or "NEAREST")
                shellPreviewPetTex:SetTexCoord(pu1, pu2, pv1, pv2)
                shellPreviewPetTex:Show()
            else
                shellPreviewPetTex:Hide()
            end
        else
            shellPreviewPetTex:Hide()
        end
    end
    if shellNameFS then
        shellNameFS:SetText("|cffffe270" .. curFinishDef.name .. "|r")
    end

    for i = 1, #shellRows do
        local r = shellRows[i]
        local unlocked, msDef = resolveFinishStatus(r.def)
        local active = (curFinishId == r.def.id)
        local rar = (msDef and ns.Milestones and ns.Milestones.GetRarityDef) and ns.Milestones.GetRarityDef(msDef) or nil
        if unlocked then
            if r.icon.SetVertexColor then r.icon:SetVertexColor(1, 1, 1, 1) end
            r.icon:SetAlpha(1.0)
            if r.progBg then r.progBg:Hide() end
            if r.progFill then r.progFill:Hide() end
            local nameColor = (rar and rar.hex) or "ffffe270"
            r.nameFS:SetText("|c" .. nameColor .. r.def.name .. "|r")
            r.statusFS:ClearAllPoints()
            r.statusFS:SetPoint("BOTTOMLEFT", r.btn, "BOTTOMLEFT", 40, 4)
            r.statusFS:SetPoint("BOTTOMRIGHT", r.btn, "BOTTOMRIGHT", -6, 4)
            r.statusFS:SetJustifyH("LEFT")
            if active then
                r.statusFS:SetText("|cff6ee87aEquipped|r")
                ns.ThemeUI.ApplyVerticalGradient(r.bg, { 0.27, 0.20, 0.125, 0.98 }, { 0.17, 0.125, 0.08, 0.98 })
                r.border:SetColorTexture(0.95, 0.80, 0.34, 1.0)
            else
                r.statusFS:SetText("|cff9a8c78Click to equip|r")
                ns.ThemeUI.ApplyVerticalGradient(r.bg, P.cardBgTop, P.cardBgBot)
                r.border:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 0.88)
            end
        else
            if r.icon.SetVertexColor then r.icon:SetVertexColor(0.28, 0.28, 0.32, 1) end
            r.icon:SetAlpha(0.62)
            r.nameFS:SetText("|cff968c7e" .. r.def.name .. "|r")
            if msDef then
                local cur, target = ns.Milestones.GetProgress(msDef, pet)
                local frac = (target and target > 0) and math.max(0, math.min(1, cur / target)) or 0
                if r.progBg and r.progFill then
                    r.progBg:Show()
                    r.progFill:SetWidth(math.max(1, math.floor(84 * frac + 0.5)))
                    r.progFill:Show()
                end
                r.statusFS:ClearAllPoints()
                r.statusFS:SetPoint("BOTTOMLEFT", r.btn, "BOTTOMLEFT", 130, 3)
                r.statusFS:SetPoint("BOTTOMRIGHT", r.btn, "BOTTOMRIGHT", -6, 3)
                r.statusFS:SetJustifyH("RIGHT")
                r.statusFS:SetText("|cff9a8c78" .. tostring(cur) .. " / " .. tostring(target) .. "|r")
            else
                if r.progBg then r.progBg:Hide() end
                if r.progFill then r.progFill:Hide() end
                r.statusFS:SetText("|cff777777Locked|r")
            end
            ns.ThemeUI.ApplyVerticalGradient(r.bg, { 0.12, 0.098, 0.08, 0.84 }, { 0.085, 0.068, 0.056, 0.84 })
            r.border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.70)
        end
    end

    local discovered, total = ns.Store.GetDiscoveredBackdropCount()
    local mode = ns.Store.GetBackdropMode()

    if sceneryTitleFS then
        sceneryTitleFS:SetText("Travel Scenery (" .. tostring(discovered) .. " / " .. tostring(total) .. ")")
    end
    if autoBtn then
        local isAuto = (mode == "auto")
        if autoBtn.SetTabActive then
            autoBtn:SetTabActive(isAuto)
        end
        local autoText = isAuto
            and "|cffffe270Auto (Map) • Active|r"
            or "Auto (Follow Map)"
        if autoBtn._txt then
            autoBtn._txt:SetText(autoText)
        elseif autoBtn.SetText then
            autoBtn:SetText(autoText)
        end
    end

    for i = 1, #cards do
        local c = cards[i]
        local bTex, bu1, bu2, bv1, bv2, bFilter = ns.Assets.GetBackdropTexCoords(c.info.id)
        if bTex and c.preview then
            c.preview:SetTexture(bTex, "CLAMP", "CLAMP", bFilter or "NEAREST")
            c.preview:SetTexCoord(bu1, bu2, bv1, bv2)
        end
        local unlocked = ns.Store.IsBackdropDiscovered(c.info.id)
        local pinned = (mode == c.info.id)
        if unlocked then
            if c.preview.SetVertexColor then
                c.preview:SetVertexColor(1, 1, 1, 1)
            end
            c.preview:SetAlpha(1.0)
            if c.lockBadge then c.lockBadge:Hide() end
            c.label:SetText(pinned and ("|cffffe270" .. c.info.name .. "|r") or c.info.name)
            if pinned then
                c.border:SetColorTexture(0.95, 0.80, 0.34, 1)
            else
                c.border:SetColorTexture(0.48, 0.37, 0.21, 0.95)
            end
        else
            if c.preview.SetVertexColor then
                c.preview:SetVertexColor(0.26, 0.23, 0.20, 1)
            end
            c.preview:SetAlpha(0.32)
            if c.lockBadge then c.lockBadge:Show() end
            c.label:SetText("|cff8c7e6aUndiscovered|r")
            c.border:SetColorTexture(0.28, 0.23, 0.17, 0.85)
        end
    end
end

function BackdropUI.Show()
    if ns.HubUI then
        ns.HubUI.Show("shell")
        return
    end
    BackdropUI.Init()
    BackdropUI.Refresh()
    if frame then
        frame:Show()
    end
end

function BackdropUI.Hide()
    if ns.HubUI then
        ns.HubUI.Hide()
        return
    end
    if frame then
        frame:Hide()
    end
end

function BackdropUI.Toggle()
    if ns.HubUI then
        ns.HubUI.Toggle("shell")
        return
    end
    if frame and frame:IsShown() then
        BackdropUI.Hide()
    else
        BackdropUI.Show()
    end
end

---@return boolean
function BackdropUI.IsShown()
    if ns.HubUI then
        return ns.HubUI.IsShown() and ns.HubUI.GetActiveTab() == "shell"
    end
    return frame ~= nil and frame:IsShown() == true
end
