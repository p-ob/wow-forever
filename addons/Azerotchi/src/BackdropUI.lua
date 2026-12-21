---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiBackdropUIModule
---@diagnostic disable-next-line: missing-fields
local BackdropUI = {}
ns.BackdropUI = BackdropUI

local frame = nil
local titleFS = nil
local subtitleFS = nil
local autoBtn = nil
local cards = {}

local CARD_W = 108
local CARD_H = 76
local CARD_GAP_X = 10
local CARD_GAP_Y = 10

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

local function buildFrame()
    local f = CreateFrame("Frame", "AzerotchiBackdropFrame", UIParent)
    f:SetSize(376, 372)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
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
        table.insert(UISpecialFrames, "AzerotchiBackdropFrame")
    end

    local headerBg = ns.ThemeUI.ApplyPanelChrome(f, { headerHeight = 34, rivets = true })
    ns.ThemeUI.CreateCloseButton(f, headerBg, function()
        BackdropUI.Hide()
    end)

    titleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    titleFS:SetPoint("LEFT", headerBg, "LEFT", 12, 0)
    titleFS:SetText("Travel Scenery")

    subtitleFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitleFS:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -42)
    subtitleFS:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -42)
    subtitleFS:SetJustifyH("LEFT")
    subtitleFS:SetText("Explore Azeroth with your companion to unlock new shell backdrops.")

    autoBtn = ns.ThemeUI.CreateButton(f, 344, 24, "Auto (Follow Current Map)", "primary", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        ns.Store.SetBackdropMode("auto")
    end)
    autoBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -64)

    local catalog = ns.Assets.BACKDROP_CATALOG or {}
    local startX = 16
    local startY = -102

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

    f:Hide()
    return f
end

function BackdropUI.Init()
    if not frame then
        frame = buildFrame()
    end
end

function BackdropUI.Refresh()
    if not frame then
        return
    end
    local discovered, total = ns.Store.GetDiscoveredBackdropCount()
    local mode = ns.Store.GetBackdropMode()

    if titleFS then
        titleFS:SetText("Travel Scenery (" .. tostring(discovered) .. " / " .. tostring(total) .. ")")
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
    BackdropUI.Init()
    BackdropUI.Refresh()
    if frame then
        frame:Show()
    end
end

function BackdropUI.Hide()
    if frame then
        frame:Hide()
    end
end

function BackdropUI.Toggle()
    if frame and frame:IsShown() then
        BackdropUI.Hide()
    else
        BackdropUI.Show()
    end
end

---@return boolean
function BackdropUI.IsShown()
    return frame ~= nil and frame:IsShown() == true
end
