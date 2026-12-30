---@type string, ScrivenerNS
local _, ns = ...

---@type ScrivenerMinimapButtonModule
---@diagnostic disable-next-line: missing-fields
local MinimapButton = {}
ns.MinimapButton = MinimapButton

local DEFAULT_ANGLE = 225

---@type Button?
local buttonFrame = nil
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
    ns.Store.GetSettings().minimapAngle = angleDeg
    positionAtAngle(angleDeg)
end

---@param self Button
local function showTooltip(self)
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("|cffe6c27aScrivener|r", 1, 1, 1)

    local charBucket = ns.Store.GetBucketForScope("character")
    local sessBucket = ns.Store.GetBucketForScope("session")
    local c = charBucket.counters
    local s = sessBucket.counters

    GameTooltip:AddDoubleLine(
        "Session Jumps:",
        ns.Catalog.FormatCount(s.jumps_total or 0),
        0.72, 0.76, 0.82,
        1.0, 0.90, 0.55
    )
    GameTooltip:AddDoubleLine(
        "Character Jumps:",
        ns.Catalog.FormatCount(c.jumps_total or 0),
        0.72, 0.76, 0.82,
        0.92, 0.94, 0.98
    )
    GameTooltip:AddDoubleLine(
        "Kills / Deaths:",
        string.format("%s / %s", ns.Catalog.FormatCount(c.kills_total or 0), ns.Catalog.FormatCount(c.deaths_total or 0)),
        0.72, 0.76, 0.82,
        0.92, 0.94, 0.98
    )
    GameTooltip:AddDoubleLine(
        "Time Tracked:",
        ns.Catalog.FormatDuration(c.time_tracked or 0),
        0.72, 0.76, 0.82,
        0.72, 0.90, 1.0
    )

    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Left-click: Toggle Scrivener", 0.45, 0.85, 0.65)
    GameTooltip:AddLine("Right-click: Quick menu", 1.00, 0.85, 0.40)
    GameTooltip:AddLine("Drag: Move", 0.62, 0.68, 0.76)
    GameTooltip:Show()
end

---@param anchor Button
local function showContextMenu(anchor)
    if not POBUI or not POBUI.Widgets or not POBUI.Widgets.ShowContextMenu then
        ns.UI.Toggle()
        return
    end
    POBUI.Widgets.ShowContextMenu("Scrivener", {
        {
            label = ns.UI.IsShown() and "Hide Window" or "Open Window",
            onClick = function() ns.UI.Toggle() end,
        },
        {
            label = "Print Summary to Chat",
            onClick = function() ns.Commands.PrintSummary("character") end,
        },
        {
            label = "Settings...",
            onClick = function()
                if ns.SettingsUI and ns.SettingsUI.Open then
                    ns.SettingsUI.Open()
                end
            end,
        },
        {
            label = (ns.Store.GetSettings().showMapTrails ~= false) and "Hide Map Trails" or "Show Map Trails",
            onClick = function() ns.Commands.Handle("trails") end,
        },
        { isDivider = true },
        {
            label = "Reset Session Stats",
            onClick = function()
                ns.Store.ResetSession()
                ns.UI.Refresh()
                ns.Commands.Print("Session stats reset.")
            end,
        },
        {
            label = "Hide Minimap Button",
            onClick = function()
                MinimapButton.SetShown(false)
                ns.Commands.Print("Minimap button hidden. Run /scriv minimap to show it again.")
            end,
        },
    }, { anchor = anchor, alignRight = true })
end

function MinimapButton.Refresh()
    if not buttonFrame then
        return
    end
    local settings = ns.Store.GetSettings()
    positionAtAngle(settings.minimapAngle or DEFAULT_ANGLE)
    buttonFrame:SetShown(settings.showMinimapButton ~= false)
end

---@param shown boolean
function MinimapButton.SetShown(shown)
    ns.Store.GetSettings().showMinimapButton = shown == true
    if buttonFrame then
        buttonFrame:SetShown(shown == true)
    end
end

---@return boolean
function MinimapButton.IsShown()
    return buttonFrame ~= nil and buttonFrame:IsShown() == true
end

function MinimapButton.ResetPosition()
    ns.Store.GetSettings().minimapAngle = DEFAULT_ANGLE
    positionAtAngle(DEFAULT_ANGLE)
end

function MinimapButton.Init()
    if buttonFrame or not Minimap or type(CreateFrame) ~= "function" then
        return
    end

    buttonFrame = CreateFrame("Button", "ScrivenerMinimapButton", Minimap)
    buttonFrame:SetSize(31, 31)
    buttonFrame:SetFrameStrata("MEDIUM")
    buttonFrame:SetFrameLevel(8)
    buttonFrame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    buttonFrame:RegisterForDrag("LeftButton")

    local bg = buttonFrame:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(21, 21)
    bg:SetPoint("CENTER", buttonFrame, "CENTER", 0, 0)
    bg:SetColorTexture(0.08, 0.08, 0.12, 0.96)

    local iconTex = buttonFrame:CreateTexture(nil, "ARTWORK")
    iconTex:SetSize(20, 20)
    iconTex:SetPoint("CENTER", buttonFrame, "CENTER", 0, 0)
    iconTex:SetTexture("Interface\\AddOns\\Scrivener\\icon.tga")

    if buttonFrame.CreateMaskTexture then
        local mask = buttonFrame:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(bg)
        iconTex:AddMaskTexture(mask)
        bg:AddMaskTexture(mask)
    end

    local border = buttonFrame:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", buttonFrame, "TOPLEFT", -1, 1)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    local highlight = buttonFrame:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(buttonFrame)
    highlight:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    highlight:SetBlendMode("ADD")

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
    buttonFrame:SetScript("OnHide", function(self)
        isDragging = false
        self:SetScript("OnUpdate", nil)
    end)
    buttonFrame:SetScript("OnClick", function(self, mouseButton)
        if GameTooltip then
            GameTooltip:Hide()
        end
        if mouseButton == "RightButton" then
            showContextMenu(self)
        else
            ns.UI.Toggle()
        end
    end)

    MinimapButton.Refresh()
end
