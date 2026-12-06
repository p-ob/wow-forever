---@type string, TavernKeeperNS
local _, ns = ...

local Config = ns.Config
local Store = ns.Store

ns.UI = ns.UI or {}
---@class TavernKeeperMinimapButton
local MinimapButton = {}
ns.UI.MinimapButton = MinimapButton

---@type Button?
local buttonFrame
---@type Frame?
local unreadDotFrame
local isDragging = false

---@param angleDeg number
local function positionAtAngle(angleDeg)
    if not buttonFrame or not Minimap then
        return
    end
    local rad = math.rad(angleDeg)
    local radius = ((Minimap:GetWidth() or 140) * 0.5) + 5
    local x = math.cos(rad) * radius
    local y = math.sin(rad) * radius
    buttonFrame:ClearAllPoints()
    buttonFrame:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function updateDragAngle()
    if not Minimap or not buttonFrame then
        return
    end
    local mx, my = Minimap:GetCenter()
    if not mx or not my then
        return
    end
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    if scale and scale > 0 then
        cx = cx / scale
        cy = cy / scale
    end
    local angleDeg = math.deg(math.atan2(cy - my, cx - mx))
    Store.SetMinimapAngle(angleDeg)
    positionAtAngle(angleDeg)
end

local function showTooltip(self)
    if not GameTooltip then
        return
    end
    local sessionTotal, allTotal
    if Store.GetMessageTotals then
        sessionTotal, allTotal = Store.GetMessageTotals()
    else
        _, sessionTotal = Store.GetLeaderboard("session", nil, nil)
        _, allTotal = Store.GetLeaderboard("all", nil, nil)
    end
    local unreadTotal = Store.GetTotalUnread()

    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("|cff7ec8e3TavernKeeper|r", 1, 1, 1)
    GameTooltip:AddDoubleLine("Session:", tostring(sessionTotal) .. " msgs", 0.72, 0.76, 0.82, 1, 1, 1)
    GameTooltip:AddDoubleLine("All-Time:", tostring(allTotal) .. " msgs", 0.72, 0.76, 0.82, 1, 1, 1)
    if unreadTotal > 0 then
        GameTooltip:AddDoubleLine("Unread Chat:", tostring(unreadTotal) .. " msgs", 0.72, 0.76, 0.82, 1.0, 0.82, 0.0)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Left-click: Toggle TavernKeeper", 0.45, 0.82, 0.65)
    GameTooltip:AddLine("Shift-click: Open TavernKeeper Analytics", 1.00, 0.82, 0.35)
    GameTooltip:AddLine("Right-click: Minimize / Expand TavernKeeper", 0.75, 0.82, 0.90)
    GameTooltip:AddLine("Drag: Move icon around minimap", 0.60, 0.66, 0.74)
    GameTooltip:Show()
end

function MinimapButton.Show()
    if not buttonFrame then
        return
    end
    Store.SetMinimapHidden(false)
    buttonFrame:Show()
end

function MinimapButton.Hide()
    if not buttonFrame then
        return
    end
    Store.SetMinimapHidden(true)
    buttonFrame:Hide()
end

function MinimapButton.UpdateUnreadBadge()
    if not unreadDotFrame then
        return
    end
    unreadDotFrame:SetShown(Store.GetTotalUnread() > 0)
end

function MinimapButton.ResetPosition()
    local cfg = Store.GetMinimapConfig and Store.GetMinimapConfig() or nil
    positionAtAngle((cfg and cfg.angle) or 220)
end

---@return boolean nowShown
function MinimapButton.Toggle()
    if not buttonFrame then
        return false
    end
    if buttonFrame:IsShown() then
        MinimapButton.Hide()
        return false
    end
    MinimapButton.Show()
    return true
end

function MinimapButton.Init()
    if buttonFrame or not Minimap then
        return
    end

    buttonFrame = CreateFrame("Button", "TavernKeeperMinimapButton", Minimap)
    buttonFrame:SetSize(31, 31)
    buttonFrame:SetFrameStrata("MEDIUM")
    buttonFrame:SetFrameLevel(8)
    buttonFrame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    buttonFrame:RegisterForDrag("LeftButton")

    local bg = buttonFrame:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20)
    bg:SetPoint("CENTER", buttonFrame, "CENTER", 0, 0)
    bg:SetColorTexture(0.06, 0.08, 0.11, 0.95)

    local icon = buttonFrame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", buttonFrame, "CENTER", 0, 0)
    icon:SetTexture(Config.ICON_PATH)

    if buttonFrame.CreateMaskTexture then
        local mask = buttonFrame:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(icon)
        icon:AddMaskTexture(mask)
        bg:AddMaskTexture(mask)
    end

    local border = buttonFrame:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", buttonFrame, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    local highlight = buttonFrame:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(buttonFrame)
    highlight:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    highlight:SetBlendMode("ADD")

    unreadDotFrame = CreateFrame("Frame", nil, buttonFrame)
    unreadDotFrame:SetSize(11, 11)
    unreadDotFrame:SetPoint("TOPRIGHT", buttonFrame, "TOPRIGHT", -1, -1)
    unreadDotFrame:SetFrameLevel((buttonFrame:GetFrameLevel() or 8) + 2)
    local dotRing = unreadDotFrame:CreateTexture(nil, "BACKGROUND")
    dotRing:SetAllPoints(unreadDotFrame)
    dotRing:SetColorTexture(0.06, 0.05, 0.04, 1.0)
    local dotFill = unreadDotFrame:CreateTexture(nil, "ARTWORK")
    dotFill:SetPoint("TOPLEFT", unreadDotFrame, "TOPLEFT", 1, -1)
    dotFill:SetPoint("BOTTOMRIGHT", unreadDotFrame, "BOTTOMRIGHT", -1, 1)
    dotFill:SetColorTexture(1.00, 0.78, 0.12, 1.0)
    if unreadDotFrame.CreateMaskTexture then
        local dotMask = unreadDotFrame:CreateMaskTexture()
        dotMask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        dotMask:SetAllPoints(unreadDotFrame)
        dotRing:AddMaskTexture(dotMask)
        dotFill:AddMaskTexture(dotMask)
    end
    unreadDotFrame:Hide()

    buttonFrame:SetScript("OnEnter", function(self)
        if not isDragging then
            showTooltip(self)
        end
    end)
    buttonFrame:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    buttonFrame:SetScript("OnDragStart", function(self)
        isDragging = true
        if GameTooltip then
            GameTooltip:Hide()
        end
        self:SetScript("OnUpdate", updateDragAngle)
    end)
    buttonFrame:SetScript("OnDragStop", function(self)
        isDragging = false
        self:SetScript("OnUpdate", nil)
    end)
    buttonFrame:SetScript("OnClick", function(_, mouseButton)
        if IsShiftKeyDown and IsShiftKeyDown() then
            if ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.ToggleTab then
                ns.UI.MainWindow.ToggleTab("analytics")
            elseif ns.UI and ns.UI.Toggle then
                ns.UI.Toggle()
            end
        elseif mouseButton == "RightButton" then
            if ns.UI and ns.UI.ToggleCollapse then
                ns.UI.ToggleCollapse()
            end
        else
            if ns.UI and ns.UI.Toggle then
                ns.UI.Toggle()
            end
        end
    end)

    local cfg = Store.GetMinimapConfig()
    positionAtAngle(cfg.angle or 225)
    buttonFrame:SetShown(not cfg.hidden)
end
