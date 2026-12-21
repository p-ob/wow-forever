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
local shellNameFS = nil
local shellRows = {}

local CARD_W = 112
local CARD_H = 88
local CARD_GAP_X = 9
local CARD_GAP_Y = 9

local function bindCardTooltip(btn, getTitleAndLines)
    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        local title, lines = getTitleAndLines()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 0.88, 0.45)
        if lines then
            for i = 1, #lines do
                GameTooltip:AddLine(lines[i], 0.9, 0.9, 0.9, true)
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

    shellPreviewTex = previewBox:CreateTexture(nil, "ARTWORK")
    shellPreviewTex:SetSize(118, 118)
    shellPreviewTex:SetPoint("CENTER", previewBox, "CENTER", 0, 8)
    f._shellPreviewTex = shellPreviewTex

    local plateBg = previewBox:CreateTexture(nil, "ARTWORK")
    plateBg:SetPoint("BOTTOMLEFT", previewBox, "BOTTOMLEFT", 2, 2)
    plateBg:SetPoint("BOTTOMRIGHT", previewBox, "BOTTOMRIGHT", -2, 2)
    plateBg:SetHeight(20)
    plateBg:SetColorTexture(0.06, 0.07, 0.10, 0.82)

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
        icon:SetTexture(sf.texture, "CLAMP", "CLAMP", "NEAREST")

        local nameFS = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        nameFS:SetPoint("TOPLEFT", btn, "TOPLEFT", 40, -6)
        nameFS:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -6, -6)
        nameFS:SetJustifyH("LEFT")
        nameFS:SetText(sf.name)

        local statusFS = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        statusFS:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 40, 5)
        statusFS:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -6, 5)
        statusFS:SetJustifyH("LEFT")
        statusFS:SetText("")

        btn:SetScript("OnClick", function()
            local unlocked = resolveFinishStatus(sf)
            if not unlocked then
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
            local lines = { sf.desc }
            if unlocked then
                if curId == sf.id then
                    lines[#lines + 1] = "|cff6ee87aCurrently active shell finish.|r"
                else
                    lines[#lines + 1] = "|cff6ee87aUnlocked! Click to apply this shell finish.|r"
                end
            elseif msDef then
                local cur, target = ns.Milestones.GetProgress(msDef, pet)
                lines[#lines + 1] = "|cffaaaaaaLocked — " .. msDef.name .. ": " .. msDef.desc .. " (" .. tostring(cur) .. "/" .. tostring(target) .. ")|r"
            end
            return sf.name, lines
        end)

        shellRows[i] = {
            def = sf,
            btn = btn,
            bg = bg,
            border = border,
            icon = icon,
            nameFS = nameFS,
            statusFS = statusFS,
        }
    end
    f._shellRows = shellRows

    -- ===== RIGHT PANE: TRAVEL SCENERY / BACKDROPS =====
    sceneryTitleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    sceneryTitleFS:SetPoint("TOPLEFT", f, "TOPLEFT", 230, -8)
    sceneryTitleFS:SetText("Travel Scenery")

    autoBtn = ns.ThemeUI.CreateButton(f, 354, 24, "Auto (Follow Current Map)", "primary", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        ns.Store.SetBackdropMode("auto")
        BackdropUI.Refresh()
    end)
    autoBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 230, -30)
    f._autoBtn = autoBtn

    local catalog = ns.Assets.BACKDROP_CATALOG or {}
    local startX = 230
    local startY = -64

    cards = {}
    for i = 1, #catalog do
        local info = catalog[i]
        local col = (i - 1) % 3
        local row = math.floor((i - 1) / 3)

        local btn = CreateFrame("Button", nil, f)
        btn:SetSize(CARD_W, CARD_H)
        btn:SetPoint("TOPLEFT", f, "TOPLEFT", startX + col * (CARD_W + CARD_GAP_X), startY - row * (CARD_H + CARD_GAP_Y))

        local border = btn:CreateTexture(nil, "BACKGROUND")
        border:SetAllPoints()
        border:SetColorTexture(0.35, 0.27, 0.16, 1)

        local bg = btn:CreateTexture(nil, "BORDER")
        bg:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
        bg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
        bg:SetColorTexture(0.08, 0.07, 0.06, 1)

        local preview = btn:CreateTexture(nil, "ARTWORK")
        preview:SetPoint("TOPLEFT", btn, "TOPLEFT", 3, -3)
        preview:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -3, 18)
        local bTex, u1, u2, v1, v2 = ns.Assets.GetBackdropTexCoords(info.id)
        preview:SetTexture(bTex, "CLAMP", "CLAMP", "NEAREST")
        preview:SetTexCoord(u1, u2, v1, v2)

        local label = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 4, 4)
        label:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -4, 4)
        label:SetJustifyH("CENTER")
        label:SetText(info.name)

        btn:SetScript("OnClick", function()
            if not ns.Store.IsBackdropDiscovered(info.id) then
                return
            end
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            ns.Store.SetBackdropMode(info.id)
            BackdropUI.Refresh()
        end)

        bindCardTooltip(btn, function()
            if ns.Store.IsBackdropDiscovered(info.id) then
                local pinned = (ns.Store.GetBackdropMode() == info.id)
                return info.name, {
                    pinned and "|cff6ee87aCurrently pinned on your shell.|r" or "Click to pin this backdrop on your shell.",
                    info.hint,
                }
            end
            return "Undiscovered Scenery", {
                "|cffaaaaaaLocked — explore Azeroth together to unlock.|r",
                info.hint,
            }
        end)

        cards[i] = {
            info = info,
            btn = btn,
            border = border,
            preview = preview,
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
        shellPreviewTex:SetTexture(curFinishDef.texture, "CLAMP", "CLAMP", "NEAREST")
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
            local nameColor = (rar and rar.hex) or "ffffe270"
            r.nameFS:SetText("|c" .. nameColor .. r.def.name .. "|r")
            if active then
                r.statusFS:SetText("|cff6ee87a[Active]|r")
                r.bg:SetColorTexture(P.cardActiveBg[1], P.cardActiveBg[2], P.cardActiveBg[3], P.cardActiveBg[4])
                r.border:SetColorTexture(0.95, 0.80, 0.34, 1.0)
            else
                r.statusFS:SetText("|cffb8a484Click to equip|r")
                r.bg:SetColorTexture(P.cardBg[1], P.cardBg[2], P.cardBg[3], P.cardBg[4])
                r.border:SetColorTexture(P.bronzeBorder[1], P.bronzeBorder[2], P.bronzeBorder[3], 0.88)
            end
        else
            if r.icon.SetVertexColor then r.icon:SetVertexColor(0.22, 0.22, 0.25, 1) end
            r.icon:SetAlpha(0.55)
            r.nameFS:SetText("|cff888888" .. r.def.name .. "|r")
            if msDef then
                local cur, target = ns.Milestones.GetProgress(msDef, pet)
                r.statusFS:SetText("|cff777777" .. tostring(cur) .. " / " .. tostring(target) .. " • " .. msDef.name .. "|r")
            else
                r.statusFS:SetText("|cff777777Locked|r")
            end
            r.bg:SetColorTexture(P.cardBg[1], P.cardBg[2], P.cardBg[3], 0.78)
            r.border:SetColorTexture(P.bronzeSubtle[1], P.bronzeSubtle[2], P.bronzeSubtle[3], 0.75)
        end
    end

    local discovered, total = ns.Store.GetDiscoveredBackdropCount()
    local mode = ns.Store.GetBackdropMode()

    if sceneryTitleFS then
        sceneryTitleFS:SetText("Travel Scenery (" .. tostring(discovered) .. " / " .. tostring(total) .. ")")
    end
    if autoBtn then
        local autoText = (mode == "auto")
            and "|cffffe270Auto (Follow Current Map) — Active|r"
            or "Auto (Follow Current Map)"
        if autoBtn._txt then
            autoBtn._txt:SetText(autoText)
        elseif autoBtn.SetText then
            autoBtn:SetText(autoText)
        end
    end

    for i = 1, #cards do
        local c = cards[i]
        local unlocked = ns.Store.IsBackdropDiscovered(c.info.id)
        local pinned = (mode == c.info.id)
        if unlocked then
            if c.preview.SetVertexColor then
                c.preview:SetVertexColor(1, 1, 1, 1)
            end
            c.preview:SetAlpha(1.0)
            c.label:SetText(pinned and ("|cffffe270" .. c.info.name .. "|r") or c.info.name)
            if pinned then
                c.border:SetColorTexture(0.92, 0.74, 0.28, 1)
            else
                c.border:SetColorTexture(0.45, 0.35, 0.20, 1)
            end
        else
            if c.preview.SetVertexColor then
                c.preview:SetVertexColor(0.14, 0.14, 0.16, 1)
            end
            c.preview:SetAlpha(0.55)
            c.label:SetText("|cff888888???|r")
            c.border:SetColorTexture(0.22, 0.19, 0.16, 1)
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
