---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiShellUIModule
---@diagnostic disable-next-line: missing-fields
local ShellUI = {}
ns.ShellUI = ShellUI

local SHELL_SIZE = 256
local SCREEN_W = 120
local SCREEN_H = 94
local SCREEN_OFFSET_Y = 1 -- aligns cleanly with shell.tga cavity (y: 80..174 of 256)

local shellFrame = nil
local badgeFrame = nil
local shellInteractives = {}
local careButtons = {}
local contextMenuFrame = nil
local contextMenuBackdrop = nil
local contextMenuRows = {}
local animator = nil
local currentBackdrop = "forest"
local displayedBackdrop = nil
local renderedPetId = nil
local roamHidden = false
local userHidden = false
local inCombatState = false
local combatFadeAlpha = 0.35

local screenBgTex = nil
local skyStars = {}
local skyFireflies = {}
local weatherParticles = {}
local skyAnimClock = 0
local skyRefreshAccum = 0
local petTex = nil
local overlayTex = nil
local tumbleweedTex = nil
local tumbleClock = 0
local portalTex = nil
local shellPortal = nil
local PORTAL_DURATION = 0.55
local emptyAdoptBtn = nil
local nameText = nil
local stageText = nil
local growthBarFill = nil
local pipFullness = nil
local pipEnergy = nil
local pipMood = nil
local badgeIconTex = nil
local badgeLabel = nil

local function applyDayNightLighting(backdropId)
    if not screenBgTex then
        return
    end
    local settings = ns.Store and ns.Store.GetSettings and ns.Store.GetSettings() or nil
    local dayNightOn = (not settings) or (settings.dayNightEnabled ~= false)
    local weatherOn = (not settings) or (settings.weatherEnabled ~= false)
    local outdoorBackdrop = ns.Assets and ns.Assets.IsOutdoorBackdrop and ns.Assets.IsOutdoorBackdrop(backdropId)

    if not outdoorBackdrop then
        if screenBgTex.SetVertexColor then
            screenBgTex:SetVertexColor(1, 1, 1, 1)
        end
        for i = 1, #skyStars do
            skyStars[i].tex:Hide()
        end
        for i = 1, #skyFireflies do
            skyFireflies[i].tex:Hide()
        end
        for i = 1, #weatherParticles do
            weatherParticles[i].tex:Hide()
        end
        return
    end

    local dn = dayNightOn and ns.Assets.GetDayNightState()
        or { phase = "day", r = 1.0, g = 1.0, b = 1.0, starAlpha = 0, fireflyAlpha = 0 }
    local wx = (weatherOn and ns.Assets.GetWeatherState) and ns.Assets.GetWeatherState()
        or { kind = "clear", intensity = 0, tintR = 1.0, tintG = 1.0, tintB = 1.0 }

    if screenBgTex.SetVertexColor then
        screenBgTex:SetVertexColor(dn.r * wx.tintR, dn.g * wx.tintG, dn.b * wx.tintB, 1)
    end
    local showStars = dn.starAlpha > 0.05
    for i = 1, #skyStars do
        local st = skyStars[i]
        if showStars then
            local twinkle = 0.45 + 0.55 * math.sin(skyAnimClock * st.speed + st.phase)
            if st.tex.SetAlpha then
                st.tex:SetAlpha(dn.starAlpha * twinkle)
            end
            st.tex:Show()
        else
            st.tex:Hide()
        end
    end
    -- Fireflies hide during active rain or sandstorms
    local allowFireflies = dn.fireflyAlpha > 0.05
        and wx.kind ~= "rain"
        and wx.kind ~= "sandstorm"
        and ns.Assets.FIREFLY_BACKDROPS
        and ns.Assets.FIREFLY_BACKDROPS[backdropId] == true
    for i = 1, #skyFireflies do
        local ff = skyFireflies[i]
        if allowFireflies then
            local glow = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(skyAnimClock * ff.speed + ff.phase))
            local dx = math.sin(skyAnimClock * 0.9 + ff.phase) * 5
            local dy = math.cos(skyAnimClock * 1.2 + ff.phase) * 3
            ff.tex:ClearAllPoints()
            ff.tex:SetPoint("CENTER", screenBgTex, "CENTER", ff.x + dx, ff.y + dy)
            if ff.tex.SetAlpha then
                ff.tex:SetAlpha(dn.fireflyAlpha * glow)
            end
            ff.tex:Show()
        else
            ff.tex:Hide()
        end
    end

    -- Outdoor weather particles (rain / snow / sandstorm) scaled by intensity (#328)
    local activeCount = 0
    if wx.kind ~= "clear" and #weatherParticles > 0 then
        activeCount = math.min(#weatherParticles, math.max(4, math.floor(4 + wx.intensity * (#weatherParticles - 4) + 0.5)))
    end
    local halfW = (SCREEN_W * 0.5) - 4
    local halfH = (SCREEN_H * 0.5) - 4
    local spanW = halfW * 2
    local spanH = halfH * 2
    for i = 1, #weatherParticles do
        local wp = weatherParticles[i]
        if i <= activeCount then
            if wx.kind == "rain" then
                local fallSpeed = (72 + wp.speed * 28) * (0.7 + 0.5 * wx.intensity)
                local py = halfH - ((wp.seedY * spanH + skyAnimClock * fallSpeed) % spanH)
                local px = -halfW + ((wp.seedX * spanW - skyAnimClock * 18) % spanW)
                wp.tex:SetSize(2, 7)
                wp.tex:SetColorTexture(0.68, 0.84, 0.98, 0.55 + 0.30 * wx.intensity)
                wp.tex:ClearAllPoints()
                wp.tex:SetPoint("CENTER", screenBgTex, "CENTER", px, py)
            elseif wx.kind == "snow" then
                local fallSpeed = (16 + wp.speed * 10) * (0.7 + 0.4 * wx.intensity)
                local py = halfH - ((wp.seedY * spanH + skyAnimClock * fallSpeed) % spanH)
                local sway = math.sin(skyAnimClock * (1.8 + wp.speed) + wp.phase) * 7
                local px = -halfW + ((wp.seedX * spanW + sway) % spanW)
                local sz = (i % 3 == 0) and 3 or 2
                wp.tex:SetSize(sz, sz)
                wp.tex:SetColorTexture(0.94, 0.97, 1.0, 0.65 + 0.30 * wx.intensity)
                wp.tex:ClearAllPoints()
                wp.tex:SetPoint("CENTER", screenBgTex, "CENTER", px, py)
            else -- sandstorm
                local windSpeed = (82 + wp.speed * 32) * (0.75 + 0.5 * wx.intensity)
                local px = -halfW + ((wp.seedX * spanW + skyAnimClock * windSpeed) % spanW)
                local py = halfH - ((wp.seedY * spanH + skyAnimClock * 12) % spanH)
                local len = (i % 2 == 0) and 7 or 5
                wp.tex:SetSize(len, 2)
                wp.tex:SetColorTexture(0.90, 0.74, 0.44, 0.45 + 0.35 * wx.intensity)
                wp.tex:ClearAllPoints()
                wp.tex:SetPoint("CENTER", screenBgTex, "CENTER", px, py)
            end
            wp.tex:Show()
        else
            wp.tex:Hide()
        end
    end
end

local function clearShellPortal()
    shellPortal = nil
    if portalTex then
        portalTex:Hide()
    end
    if petTex and petTex.SetAlpha then
        petTex:SetAlpha(1)
    end
    if overlayTex and overlayTex.SetAlpha then
        overlayTex:SetAlpha(1)
    end
end

---@param value number
---@return number r, number g, number b
local function needColor(value)
    if value <= 25 then
        return 0.95, 0.35, 0.35
    elseif value <= 55 then
        return 0.96, 0.78, 0.28
    end
    return 0.42, 0.88, 0.56
end

---@param pet AzerotchiPet
---@return string
local function stageLabel(pet)
    if pet.stage == "egg" then
        return "Egg"
    elseif pet.stage == "baby" then
        return "Baby"
    end
    return "Adult"
end

---@param frame any
---@param title string
---@param lines string[]
local function bindTooltip(frame, title, lines)
    if not frame or not frame.SetScript then
        return
    end
    frame:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(title, 1, 0.88, 0.45)
        for i = 1, #lines do
            GameTooltip:AddLine(lines[i], 0.9, 0.93, 0.98, true)
        end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

---@param parent any
---@param x number
---@param y number
---@param label string
---@param r number
---@param g number
---@param b number
---@return any fillTex
local function createNeedPip(parent, x, y, label, r, g, b)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(28, 10)
    holder:SetPoint("CENTER", parent, "CENTER", x, y)

    local border = holder:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints(holder)
    border:SetColorTexture(0.56, 0.41, 0.18, 0.92)

    local bg = holder:CreateTexture(nil, "ARTWORK")
    bg:SetPoint("TOPLEFT", holder, "TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -1, 1)
    bg:SetColorTexture(0.09, 0.07, 0.055, 0.92)

    local fill = holder:CreateTexture(nil, "OVERLAY")
    fill:SetPoint("TOPLEFT", holder, "TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 1, 1)
    fill:SetWidth(26)
    fill:SetColorTexture(r, g, b, 0.95)

    bindTooltip(holder, label, { "Gently reflects your companion's care and adventures." })
    return fill
end

---@param btn any
local function showCareButtonTooltip(btn)
    if not GameTooltip or not btn then
        return
    end
    GameTooltip:SetOwner(btn, "ANCHOR_TOP")
    if btn._disabled then
        GameTooltip:SetText("Egg Stage", 1, 0.88, 0.45)
        GameTooltip:AddLine("Eggs hatch as you adventure! Rest by a Basic Campfire for 2x speed.", 0.9, 0.93, 0.98, true)
        GameTooltip:AddLine("Right-click: Open Quick Menu.", 0.65, 0.72, 0.80, true)
    else
        GameTooltip:SetText(btn._tooltipTitle or "", 1, 0.88, 0.45)
        GameTooltip:AddLine(btn._tooltipBody or "", 0.9, 0.93, 0.98, true)
        local pet = ns.Store.GetActivePet()
        if pet then
            local now = ns.Store.Now()
            if ns.Sim.IsAnnoyed(pet, now) then
                local rem = math.max(1, math.ceil(ns.Sim.GetAnnoyedRemaining(pet, now)))
                GameTooltip:AddLine(string.format("Feeling pestered — give them a moment! (%ds)", rem), 1.0, 0.55, 0.52, true)
            elseif btn._action == "feed" then
                local cd = ns.Sim.GetFeedActionCooldown(pet, now)
                if cd > 0 then
                    GameTooltip:AddLine(string.format("Snack cooldown: %ds remaining.", math.max(1, math.ceil(cd))), 0.95, 0.78, 0.40, true)
                elseif ns.Sim.IsStuffed(pet) then
                    GameTooltip:AddLine("Already stuffed! Wait until they work up an appetite.", 0.95, 0.78, 0.40, true)
                end
            end
        end
    end
    GameTooltip:Show()
end

---@param parent any
---@param x number
---@param y number
---@param size number
---@param tooltipTitle string
---@param tooltipBody string
---@param onClick fun(self: any, button?: string)
---@param overlayId? AzerotchiOverlayId
---@param actionKey? "feed"|"pet"|"nap"
---@return any
local function createShellButton(parent, x, y, size, tooltipTitle, tooltipBody, onClick, overlayId, actionKey)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(size, size)
    btn:SetPoint("CENTER", parent, "CENTER", x, y)
    if btn.RegisterForClicks then
        btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end

    local icon = nil
    if overlayId then
        local oTex, ou1, ou2, ov1, ov2 = ns.Assets.GetOverlayTexCoords(overlayId)
        if oTex then
            icon = btn:CreateTexture(nil, "ARTWORK")
            icon:SetSize(20, 20)
            icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
            icon:SetTexture(oTex, "CLAMP", "CLAMP", "NEAREST")
            icon:SetTexCoord(ou1, ou2, ov1, ov2)
        end
    end

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(btn)
    hl:SetColorTexture(1, 0.95, 0.65, 0.28)

    btn._icon = icon
    btn._hl = hl
    btn._disabled = false
    btn._action = actionKey
    btn._tooltipTitle = tooltipTitle
    btn._tooltipBody = tooltipBody

    btn:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            ShellUI.ToggleContextMenu(shellFrame or self)
            return
        end
        if self._disabled then
            return
        end
        onClick(self, button)
    end)
    btn:SetScript("OnEnter", function(self)
        showCareButtonTooltip(self)
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    shellInteractives[#shellInteractives + 1] = btn
    careButtons[#careButtons + 1] = btn
    return btn
end

local function toggleRoamAction()
    if not ns.RoamUI then
        return
    end
    if ns.RoamUI.IsUncontained() then
        ns.RoamUI.Contain("manual")
        ns.Print("Called your companion back into its shell.")
    else
        local ok, reason = ns.RoamUI.LetOut(true)
        if not ok then
            if reason == "contained_only" then
                ns.Print("Contained Mode Only is enabled in AddOn Settings.")
            elseif reason == "instance" then
                ns.Print("Your companion stays safely inside its shell until the dungeon is cleared.")
            elseif reason == "combat" then
                ns.Print("Your companion stays inside its shell during combat.")
            elseif reason == "egg" then
                ns.Print("Your egg needs to hatch before it can roam outside!")
            end
        end
    end
end

local function ensureContextMenu()
    if contextMenuFrame then
        return contextMenuFrame
    end

    local backdrop = CreateFrame("Button", "AzerotchiContextMenuBackdrop", UIParent)
    backdrop:SetAllPoints(UIParent)
    backdrop:SetFrameStrata("DIALOG")
    backdrop:SetFrameLevel(90)
    if backdrop.RegisterForClicks then
        backdrop:RegisterForClicks("AnyUp")
    end
    backdrop:SetScript("OnClick", function()
        ShellUI.HideContextMenu()
    end)
    backdrop:Hide()
    contextMenuBackdrop = backdrop

    local menu = CreateFrame("Frame", "AzerotchiContextMenu", UIParent)
    menu:SetFrameStrata("DIALOG")
    menu:SetFrameLevel(100)
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)

    local headerBg = ns.ThemeUI.ApplyPanelChrome(menu, { headerHeight = 22, rivets = false })

    local header = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    header:SetPoint("LEFT", headerBg, "LEFT", 8, 0)
    header:SetText("Azerotchi")

    menu:SetScript("OnHide", function()
        if contextMenuBackdrop then
            contextMenuBackdrop:Hide()
        end
    end)

    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "AzerotchiContextMenu")
    end

    menu:Hide()
    contextMenuFrame = menu
    return menu
end

function ShellUI.HideContextMenu()
    if contextMenuFrame then
        contextMenuFrame:Hide()
    end
    if contextMenuBackdrop then
        contextMenuBackdrop:Hide()
    end
end

---@param anchorFrame? any
function ShellUI.ToggleContextMenu(anchorFrame)
    local menu = ensureContextMenu()
    if menu:IsShown() then
        ShellUI.HideContextMenu()
        return
    end

    local settings = ns.Store.GetSettings()
    local pet = ns.Store.GetActivePet()
    local isRoaming = ns.RoamUI and ns.RoamUI.IsUncontained()
    local isRequestedShown = not userHidden

    local items = {
        {
            label = isRoaming and "Call Companion Home" or "Let Out to Roam",
            action = function()
                toggleRoamAction()
            end,
        },
        {
            label = settings.minimized and "Expand Shell" or "Minimize to Badge",
            action = function()
                ShellUI.SetMinimized(not settings.minimized)
            end,
        },
        {
            label = "Menagerie",
            action = function()
                if ns.MenagerieUI then ns.MenagerieUI.Show() end
            end,
        },
        {
            label = "Pet Journal",
            action = function()
                if ns.JournalUI then ns.JournalUI.Show() end
            end,
        },
        {
            label = pet and ("Let Go of " .. pet.name .. "...") or "Adopt New Egg",
            action = function()
                if ns.AdoptionUI then
                    if pet then
                        ns.AdoptionUI.PromptRelease({ adoptAfter = false, pet = pet })
                    else
                        ns.AdoptionUI.Show()
                    end
                end
            end,
        },
        {
            label = (function()
                if ns.Store and ns.Store.GetUnlockedMilestoneCount then
                    local u, t = ns.Store.GetUnlockedMilestoneCount()
                    return "Wardrobe (" .. tostring(u) .. "/" .. tostring(t) .. ")"
                end
                return "Wardrobe & Milestones"
            end)(),
            action = function()
                if ns.WardrobeUI then ns.WardrobeUI.Show() end
            end,
        },
        {
            label = (function()
                if ns.Store and ns.Store.GetDiscoveredBackdropCount then
                    local d, t = ns.Store.GetDiscoveredBackdropCount()
                    return "Travel Scenery (" .. tostring(d) .. "/" .. tostring(t) .. ")"
                end
                return "Travel Scenery"
            end)(),
            action = function()
                if ns.BackdropUI then ns.BackdropUI.Show() end
            end,
        },
        {
            label = settings.lockPosition and "Unlock Shell Position" or "Lock Shell Position",
            action = function()
                ShellUI.SetLocked(not settings.lockPosition)
            end,
        },
        {
            label = "AddOn Settings",
            action = function()
                if ns.SettingsUI then ns.SettingsUI.Open() end
            end,
        },
        {
            label = isRequestedShown and "Hide Shell" or "Show Shell",
            action = function()
                ShellUI.Toggle()
            end,
        },
    }

    local rowH = 22
    local rowGap = 2
    local menuW = 176
    local topOffset = 31
    for i = 1, #items do
        local row = contextMenuRows[i]
        if not row then
            row = ns.ThemeUI.CreateButton(menu, menuW - 14, rowH, "", "default")
            row:SetPoint("TOPLEFT", menu, "TOPLEFT", 7, -(topOffset + (i - 1) * (rowH + rowGap)))
            row._txt:ClearAllPoints()
            row._txt:SetPoint("LEFT", row, "LEFT", 8, 0)
            row._txt:SetJustifyH("LEFT")
            row._label = row._txt
            contextMenuRows[i] = row
        end
        local item = items[i]
        row._label:SetText(item.label)
        row:SetScript("OnClick", function()
            ShellUI.HideContextMenu()
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            item.action()
        end)
        row:Show()
    end
    for i = #items + 1, #contextMenuRows do
        contextMenuRows[i]:Hide()
    end

    menu:SetSize(menuW, topOffset + (#items * (rowH + rowGap)) + 6)
    menu:ClearAllPoints()
    if anchorFrame and anchorFrame.GetPoint then
        local aw = (anchorFrame.GetWidth and anchorFrame:GetWidth()) or 0
        if aw > 100 then
            menu:SetPoint("TOPRIGHT", anchorFrame, "TOPLEFT", 8, -24)
        else
            menu:SetPoint("TOPRIGHT", anchorFrame, "BOTTOMLEFT", -2, 0)
        end
    else
        menu:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end

    if contextMenuBackdrop then
        contextMenuBackdrop:Show()
    end
    menu:Show()
end

local function savePosition(frame)
    if not frame or not frame.GetPoint then
        return
    end
    local point, _, relPoint, x, y = frame:GetPoint(1)
    if point then
        local settings = ns.Store.GetSettings()
        settings.point = point
        settings.relPoint = relPoint
        settings.x = x
        settings.y = y
    end
end

local function applySavedPosition(frame)
    local settings = ns.Store.GetSettings()
    frame:ClearAllPoints()
    if settings.point and settings.x and settings.y then
        frame:SetPoint(settings.point, UIParent, settings.relPoint or settings.point, settings.x, settings.y)
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 320, -40)
    end
end

local function makeDraggable(frame)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if ShellUI.IsLocked() then
            return
        end
        if self.StartMoving then
            self:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function(self)
        if ShellUI.IsLocked() then
            return
        end
        if self.StopMovingOrSizing then
            self:StopMovingOrSizing()
        end
        savePosition(self)
    end)
end

local function buildBadgeFrame()
    local f = CreateFrame("Button", "AzerotchiBadgeFrame", UIParent)
    f:SetSize(164, 34)
    applySavedPosition(f)
    makeDraggable(f)

    ns.ThemeUI.ApplyPanelChrome(f, { rivets = false })

    badgeIconTex = f:CreateTexture(nil, "ARTWORK")
    badgeIconTex:SetSize(24, 24)
    badgeIconTex:SetPoint("LEFT", f, "LEFT", 7, 0)
    local oTex, ou1, ou2, ov1, ov2 = ns.Assets.GetOverlayTexCoords("badge_egg")
    if oTex then
        badgeIconTex:SetTexture(oTex, "CLAMP", "CLAMP", "NEAREST")
        badgeIconTex:SetTexCoord(ou1, ou2, ov1, ov2)
    end

    badgeLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    badgeLabel:SetPoint("LEFT", badgeIconTex, "RIGHT", 6, 0)
    badgeLabel:SetPoint("RIGHT", f, "RIGHT", -8, 0)
    badgeLabel:SetJustifyH("LEFT")
    badgeLabel:SetText("Azerotchi")

    if f.RegisterForClicks then
        f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    f:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            ShellUI.ToggleContextMenu(self)
            return
        end
        ShellUI.SetMinimized(false)
    end)
    bindTooltip(f, "Azerotchi (Minimized)", {
        "Left-click to expand your companion shell.",
        "Right-click for Quick Menu.",
        "Drag to reposition.",
    })

    f:Hide()
    return f
end

---@param owner any
local function showShellTooltip(owner)
    if not GameTooltip or not owner then
        return
    end
    local pet = ns.Store.GetActivePet()
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    if not pet then
        GameTooltip:SetText("Azerotchi", 1, 0.88, 0.45)
        GameTooltip:AddLine("No companion adopted yet. Right-click to adopt an Egg!", 0.9, 0.93, 0.98, true)
        GameTooltip:Show()
        return
    end
    local now = ns.Store.Now()
    local spInfo = ns.Species.Get(pet.species)
    local spName = (spInfo and spInfo.name) or (pet.species == "mystery" and "Mystery" or tostring(pet.species))
    GameTooltip:SetText(pet.name .. " (" .. stageLabel(pet) .. " " .. spName .. ")", 1, 0.88, 0.45)
    local prog, target = ns.Sim.GetStageProgress(pet)
    local pct = (target > 0) and math.floor(ns.Sim.Clamp(prog / target, 0, 1) * 100 + 0.5) or 100
    if pet.stage == "egg" then
        local moodFlavor = pct >= 75 and "Wiggling eagerly!" or (pct >= 40 and "Warm and cozy." or "Resting quietly.")
        GameTooltip:AddLine(string.format("Incubating: %d%% (%d / %d XP) — %s", pct, math.floor(prog), target, moodFlavor), 0.72, 0.90, 1.0, true)
        if ns.Sim.IsIncubating(pet, now) then
            local remMin = math.max(1, math.ceil(ns.Sim.GetIncubationRemaining(pet, now) / 60))
            GameTooltip:AddLine(string.format("Toasty Egg: 2x hatch speed (%dm remaining)", remMin), 1.0, 0.72, 0.30, true)
        else
            GameTooltip:AddLine("Tip: Rest by a Basic Campfire for 2x hatch speed!", 0.70, 0.76, 0.84, true)
        end
    elseif pet.stage == "baby" then
        GameTooltip:AddLine(string.format("Growth to Adult: %d%% (%d / %d XP)", pct, math.floor(prog), target), 0.72, 0.90, 1.0, true)
    else
        GameTooltip:AddLine("Fully Grown Companion", 0.55, 0.92, 0.65, true)
    end
    if ns.Sim.IsAnnoyed(pet, now) then
        local rem = math.max(1, math.ceil(ns.Sim.GetAnnoyedRemaining(pet, now)))
        GameTooltip:AddLine(string.format("Feeling pestered — give them a moment! (%ds)", rem), 1.0, 0.55, 0.52, true)
    end
    GameTooltip:AddLine(ShellUI.IsLocked() and "Right-click: Quick Menu (Position locked)" or "Right-click: Quick Menu • Drag to move", 0.62, 0.68, 0.76, true)
    GameTooltip:Show()
end

local function buildShellFrame()
    local f = CreateFrame("Frame", "AzerotchiShellFrame", UIParent)
    f:SetSize(SHELL_SIZE, SHELL_SIZE)
    applySavedPosition(f)
    makeDraggable(f)
    f:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            ShellUI.ToggleContextMenu(self)
        elseif button == "LeftButton" and not ns.Store.GetActivePet() then
            if ns.Sound then ns.Sound.Play("button", { manual = true }) end
            if ns.AdoptionUI then ns.AdoptionUI.Show() end
        end
    end)
    f:SetScript("OnEnter", function(self)
        showShellTooltip(self)
    end)
    f:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    local shellTex = f:CreateTexture(nil, "BACKGROUND")
    shellTex:SetAllPoints(f)
    shellTex:SetTexture(ns.Assets.TEXTURES.shell)

    -- Recessed pixel screen container
    local screen = CreateFrame("Frame", nil, f)
    screen:SetSize(SCREEN_W, SCREEN_H)
    screen:SetPoint("CENTER", f, "CENTER", 0, SCREEN_OFFSET_Y)

    screenBgTex = screen:CreateTexture(nil, "BACKGROUND")
    screenBgTex:SetAllPoints(screen)

    -- Subtle night sky stars & warm drifting fireflies for outdoor backdrops (#322)
    skyStars = {}
    local starSpecs = {
        { x = -44, y = 32, speed = 2.1, phase = 0.2, c = { 0.95, 0.97, 1.0 } },
        { x = -22, y = 38, speed = 1.6, phase = 1.4, c = { 1.0, 0.96, 0.82 } },
        { x = 8,   y = 35, speed = 2.5, phase = 2.6, c = { 0.85, 0.94, 1.0 } },
        { x = 32,  y = 39, speed = 1.9, phase = 3.8, c = { 1.0, 0.98, 0.90 } },
        { x = 48,  y = 28, speed = 2.3, phase = 5.0, c = { 0.90, 0.95, 1.0 } },
        { x = -8,  y = 26, speed = 1.7, phase = 0.9, c = { 1.0, 0.94, 0.80 } },
    }
    for i = 1, #starSpecs do
        local sp = starSpecs[i]
        local st = screen:CreateTexture(nil, "BORDER")
        st:SetSize(2, 2)
        st:SetPoint("CENTER", screen, "CENTER", sp.x, sp.y)
        st:SetColorTexture(sp.c[1], sp.c[2], sp.c[3], 1)
        st:Hide()
        skyStars[i] = { tex = st, speed = sp.speed, phase = sp.phase }
    end

    skyFireflies = {}
    local ffSpecs = {
        { x = -34, y = -8, speed = 2.4, phase = 0.5 },
        { x = 28,  y = -4, speed = 1.9, phase = 2.1 },
        { x = 6,   y = -14, speed = 2.7, phase = 4.2 },
    }
    for i = 1, #ffSpecs do
        local fp = ffSpecs[i]
        local ft = screen:CreateTexture(nil, "BORDER")
        ft:SetSize(2, 2)
        ft:SetPoint("CENTER", screen, "CENTER", fp.x, fp.y)
        ft:SetColorTexture(1.0, 0.88, 0.36, 1)
        ft:Hide()
        skyFireflies[i] = { tex = ft, x = fp.x, y = fp.y, speed = fp.speed, phase = fp.phase }
    end

    petTex = screen:CreateTexture(nil, "ARTWORK")
    petTex:SetSize(56, 56)
    petTex:SetPoint("CENTER", screen, "CENTER", 0, 2)

    portalTex = screen:CreateTexture(nil, "BORDER")
    portalTex:SetSize(52, 52)
    portalTex:SetPoint("CENTER", screen, "CENTER", 0, 4)
    portalTex:Hide()

    overlayTex = screen:CreateTexture(nil, "OVERLAY")
    overlayTex:SetSize(26, 26)
    overlayTex:SetPoint("TOPRIGHT", screen, "TOPRIGHT", -4, -4)
    overlayTex:Hide()

    emptyAdoptBtn = ns.ThemeUI.CreateButton(screen, 102, 22, "Adopt an Egg", "primary", function()
        if ns.Sound then ns.Sound.Play("button", { manual = true }) end
        if ns.AdoptionUI then ns.AdoptionUI.Show() end
    end)
    emptyAdoptBtn:SetPoint("CENTER", screen, "CENTER", 0, 14)
    emptyAdoptBtn:Hide()
    shellInteractives[#shellInteractives + 1] = emptyAdoptBtn

    tumbleweedTex = screen:CreateTexture(nil, "ARTWORK")
    tumbleweedTex:SetSize(22, 22)
    local twTex, twu1, twu2, twv1, twv2 = ns.Assets.GetOverlayTexCoords("tumbleweed")
    if twTex then
        tumbleweedTex:SetTexture(twTex, "CLAMP", "CLAMP", "NEAREST")
        tumbleweedTex:SetTexCoord(twu1, twu2, twv1, twv2)
    end
    tumbleweedTex:SetPoint("CENTER", screen, "CENTER", -46, -16)
    tumbleweedTex:Hide()

    weatherParticles = {}
    for i = 1, 14 do
        local wt = screen:CreateTexture(nil, "ARTWORK")
        wt:SetSize(2, 6)
        wt:SetColorTexture(0.7, 0.85, 1.0, 0.7)
        wt:Hide()
        weatherParticles[i] = {
            tex = wt,
            seedX = ((i * 37) % 100) / 100,
            seedY = ((i * 53 + 17) % 100) / 100,
            speed = 0.4 + ((i * 29) % 10) * 0.1,
            phase = i * 1.3,
        }
    end

    f._emptyAdoptBtn = emptyAdoptBtn
    f._tumbleweedTex = tumbleweedTex
    f._petTex = petTex
    f._overlayTex = overlayTex
    f._screenBgTex = screenBgTex
    f._skyStars = skyStars
    f._skyFireflies = skyFireflies
    f._weatherParticles = weatherParticles

    -- Bottom screen nameplate & growth bar
    local plateBg = screen:CreateTexture(nil, "ARTWORK")
    plateBg:SetPoint("BOTTOMLEFT", screen, "BOTTOMLEFT", 0, 0)
    plateBg:SetPoint("BOTTOMRIGHT", screen, "BOTTOMRIGHT", 0, 0)
    plateBg:SetHeight(18)
    plateBg:SetColorTexture(0.06, 0.08, 0.13, 0.78)

    nameText = screen:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("BOTTOMLEFT", screen, "BOTTOMLEFT", 4, 4)
    nameText:SetJustifyH("LEFT")
    nameText:SetText("No Pet")

    stageText = screen:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    stageText:SetPoint("BOTTOMRIGHT", screen, "BOTTOMRIGHT", -4, 4)
    stageText:SetJustifyH("RIGHT")
    stageText:SetText("")

    growthBarFill = screen:CreateTexture(nil, "OVERLAY")
    growthBarFill:SetPoint("BOTTOMLEFT", screen, "BOTTOMLEFT", 0, 0)
    growthBarFill:SetHeight(2)
    growthBarFill:SetWidth(1)
    growthBarFill:SetColorTexture(0.45, 0.85, 0.98, 0.95)

    -- Upper arc need pips (Fullness, Energy, Mood)
    pipFullness = createNeedPip(f, -34, 62, "Fullness", 0.96, 0.68, 0.28)
    pipEnergy = createNeedPip(f, 0, 66, "Energy", 0.36, 0.82, 0.98)
    pipMood = createNeedPip(f, 34, 62, "Mood", 0.95, 0.42, 0.58)

    -- 3 curved Tamagotchi buttons aligned over shell.tga crimson buttons (disabled while Egg)
    createShellButton(f, -40, -78, 28, "Snack", "Toss your companion a tasty treat (+Fullness).", function()
        local pet = ns.Store.GetActivePet()
        if not pet then
            if ns.AdoptionUI then ns.AdoptionUI.Show() end
            return
        end
        local now = ns.Store.Now()
        local tickRes = ns.Store.TickActivePet(now)
        if ns.OnPetUpdated then ns.OnPetUpdated(pet, tickRes) end
        local res = ns.PerformCareAction(pet, "feed", now)
        if res and res.ok and res.playVisual then
            ShellUI.TriggerReaction("eat")
            if ns.RoamUI then ns.RoamUI.TriggerReaction("eat") end
            if ns.Sound then ns.Sound.PlayReaction("eat", { manual = true }) end
        end
        if ns.OnPetUpdated then
            ns.OnPetUpdated(pet, nil)
        else
            ShellUI.Refresh()
        end
    end, "snack", "feed")

    createShellButton(f, 0, -86, 28, "Pet / Boop", "Give your companion a gentle boop (+Mood).", function()
        local pet = ns.Store.GetActivePet()
        if not pet then
            if ns.AdoptionUI then ns.AdoptionUI.Show() end
            return
        end
        local now = ns.Store.Now()
        local tickRes = ns.Store.TickActivePet(now)
        if ns.OnPetUpdated then ns.OnPetUpdated(pet, tickRes) end
        local res = ns.PerformCareAction(pet, "pet", now)
        if res and res.ok and res.playVisual then
            ShellUI.TriggerReaction("pet_boop")
            if ns.RoamUI then ns.RoamUI.TriggerReaction("pet_boop") end
            if ns.Sound then ns.Sound.PlayReaction("pet_boop", { manual = true }) end
        end
        if ns.OnPetUpdated then
            ns.OnPetUpdated(pet, nil)
        else
            ShellUI.Refresh()
        end
    end, "heart", "pet")

    createShellButton(f, 40, -78, 28, "Nap", "Left-click: Tuck in for a nap (+Energy).\nRight-click: Open Quick Menu.", function()
        local pet = ns.Store.GetActivePet()
        if not pet then
            if ns.AdoptionUI then ns.AdoptionUI.Show() end
            return
        end
        local now = ns.Store.Now()
        local tickRes = ns.Store.TickActivePet(now)
        if ns.OnPetUpdated then ns.OnPetUpdated(pet, tickRes) end
        local res = ns.PerformCareAction(pet, "nap", now)
        if res and res.ok and res.playVisual then
            ShellUI.TriggerReaction("sleep", 3.5, 20)
            if ns.RoamUI then ns.RoamUI.TriggerReaction("sleep", 3.5, 20) end
            if ns.Sound then ns.Sound.PlayReaction("sleep", { manual = true }) end
        end
        if ns.OnPetUpdated then
            ns.OnPetUpdated(pet, nil)
        else
            ShellUI.Refresh()
        end
    end, "zzz", "nap")

    local statusRefreshAccum = 0
    local hadCareThrottle = false
    -- Live animation stepper (advances animator even while roaming so timed reactions expire instead of freezing)
    f:SetScript("OnUpdate", function(_, dt)
        if not animator then
            return
        end
        animator:Step(dt)
        statusRefreshAccum = statusRefreshAccum + (dt or 0)
        if statusRefreshAccum >= 1.0 then
            statusRefreshAccum = 0
            local active = ns.Store.GetActivePet()
            local now = ns.Store.Now()
            local hasThrottle = active ~= nil
                and (ns.Sim.IsAnnoyed(active, now) or ns.Sim.GetFeedActionCooldown(active, now) > 0)
            if hasThrottle or hadCareThrottle then
                hadCareThrottle = hasThrottle
                ShellUI.Refresh()
            end
        end
        skyAnimClock = skyAnimClock + (dt or 0)
        skyRefreshAccum = skyRefreshAccum + (dt or 0)
        if skyRefreshAccum >= 0.05 then
            skyRefreshAccum = 0
            applyDayNightLighting(displayedBackdrop or currentBackdrop)
        end
        local activePet = ns.Store.GetActivePet()
        if not activePet then
            if petTex then petTex:Hide() end
            if overlayTex then overlayTex:Hide() end
            if tumbleweedTex then
                tumbleClock = (tumbleClock + (dt or 0)) % 6.0
                if tumbleClock <= 4.2 then
                    local frac = tumbleClock / 4.2
                    local tx = -54 + (frac * 108)
                    local bounce = math.abs(math.sin(tumbleClock * 5.2)) * 6
                    local twTex, twu1, twu2, twv1, twv2 = ns.Assets.GetOverlayTexCoords("tumbleweed")
                    if twTex then
                        local rotStep = math.floor(tumbleClock * 6) % 4
                        if rotStep == 0 then
                            tumbleweedTex:SetTexCoord(twu1, twu2, twv1, twv2)
                        elseif rotStep == 1 then
                            tumbleweedTex:SetTexCoord(twu2, twu1, twv1, twv2)
                        elseif rotStep == 2 then
                            tumbleweedTex:SetTexCoord(twu2, twu1, twv2, twv1)
                        else
                            tumbleweedTex:SetTexCoord(twu1, twu2, twv2, twv1)
                        end
                    end
                    tumbleweedTex:ClearAllPoints()
                    tumbleweedTex:SetPoint("CENTER", screen, "CENTER", tx, -16 + bounce)
                    tumbleweedTex:Show()
                else
                    tumbleweedTex:Hide()
                end
            end
            return
        end
        if animator.activeReaction == nil and ns.Hooks and ns.Hooks.GetPersistentReaction then
            local persistent = ns.Hooks.GetPersistentReaction()
            if persistent then
                animator:TriggerReaction(persistent, 0)
            end
        end
        if shellPortal and portalTex then
            shellPortal.elapsed = shellPortal.elapsed + dt
            local t = shellPortal.elapsed / shellPortal.duration
            if t >= 1 then
                shellPortal = nil
                portalTex:Hide()
                if petTex and petTex.SetAlpha then petTex:SetAlpha(1) end
                if overlayTex and overlayTex.SetAlpha then overlayTex:SetAlpha(1) end
            else
                local pFrame = (math.floor(shellPortal.elapsed * 10) % 2 == 0) and "portal_1" or "portal_2"
                local pTex, pu1, pu2, pv1, pv2 = ns.Assets.GetOverlayTexCoords(pFrame)
                if pTex then
                    portalTex:SetTexture(pTex, "CLAMP", "CLAMP", "NEAREST")
                    portalTex:SetTexCoord(pu1, pu2, pv1, pv2)
                end
                local scaleFrac = (t < 0.22) and (t / 0.22) or ((t > 0.74) and ((1 - t) / 0.26) or 1.0)
                local sz = math.max(16, math.floor(66 * scaleFrac + 0.5))
                portalTex:SetSize(sz, sz)
                if portalTex.SetAlpha then
                    portalTex:SetAlpha(math.max(0.2, scaleFrac))
                end
                portalTex:Show()
                if shellPortal.dir == "in" then
                    local petAlpha = math.min(1, 0.25 + (t * 0.75))
                    if petTex and petTex.SetAlpha then petTex:SetAlpha(petAlpha) end
                    if overlayTex and overlayTex.SetAlpha then overlayTex:SetAlpha(petAlpha) end
                end
            end
        end
        if not roamHidden then
            local snap = animator:ApplyToTextures(petTex, overlayTex, screen, 0, 4, 38, 26, 26)
            local wantBg = (snap and snap.backdrop) or currentBackdrop
            if screenBgTex and wantBg ~= displayedBackdrop then
                displayedBackdrop = wantBg
                local tex, u1, u2, v1, v2 = ns.Assets.GetBackdropTexCoords(wantBg)
                screenBgTex:SetTexture(tex)
                screenBgTex:SetTexCoord(u1, u2, v1, v2)
                applyDayNightLighting(wantBg)
            end
        end
    end)

    f:SetScript("OnHide", function()
        clearShellPortal()
    end)

    f:Hide()
    return f
end

function ShellUI.Init()
    if shellFrame then
        return
    end
    animator = ns.Animator.Create({ species = "gryphon", stage = "egg", baseState = "idle" })
    shellFrame = buildShellFrame()
    badgeFrame = buildBadgeFrame()
    ShellUI.SetBackdrop("forest")
    ShellUI.ApplyScale()
    ShellUI.Refresh()
end

---@param backdropId AzerotchiBackdropId
function ShellUI.SetBackdrop(backdropId)
    currentBackdrop = backdropId or "forest"
    if not screenBgTex then
        return
    end
    local snap = animator and animator:GetRenderSnapshot() or nil
    local wantBg = (snap and snap.backdrop) or currentBackdrop
    displayedBackdrop = wantBg
    local tex, u1, u2, v1, v2 = ns.Assets.GetBackdropTexCoords(wantBg)
    screenBgTex:SetTexture(tex)
    screenBgTex:SetTexCoord(u1, u2, v1, v2)
    applyDayNightLighting(wantBg)
end

---@return AzerotchiBackdropId
function ShellUI.GetBackdrop()
    return currentBackdrop
end

function ShellUI.ApplyScale()
    local settings = ns.Store.GetSettings()
    local scale = ns.Sim.Clamp(settings.shellScale or 1.0, 0.6, 1.6)
    if shellFrame and shellFrame.SetScale then
        shellFrame:SetScale(scale)
    end
end

---@param reactionId AzerotchiReactionId
---@param durationOverride? number
---@param priorityOverride? integer
function ShellUI.TriggerReaction(reactionId, durationOverride, priorityOverride)
    if not animator then
        return
    end
    animator:TriggerReaction(reactionId, durationOverride, priorityOverride)
    if shellFrame and petTex and not roamHidden then
        local snap = animator:ApplyToTextures(petTex, overlayTex, nil, 0, 4, 38, 26, 26)
        local wantBg = (snap and snap.backdrop) or currentBackdrop
        if screenBgTex and wantBg ~= displayedBackdrop then
            displayedBackdrop = wantBg
            local tex, u1, u2, v1, v2 = ns.Assets.GetBackdropTexCoords(wantBg)
            screenBgTex:SetTexture(tex)
            screenBgTex:SetTexCoord(u1, u2, v1, v2)
            applyDayNightLighting(wantBg)
        end
    end
end

---@return AzerotchiAnimatorInstance?
function ShellUI.GetAnimator()
    return animator
end

---@param clickThrough boolean
local function setClickThrough(clickThrough)
    local enable = not clickThrough
    if shellFrame and shellFrame.EnableMouse then
        shellFrame:EnableMouse(enable)
    end
    for i = 1, #shellInteractives do
        local btn = shellInteractives[i]
        if btn and btn.EnableMouse then
            btn:EnableMouse(enable)
        end
    end
    if badgeFrame and badgeFrame.EnableMouse then
        badgeFrame:EnableMouse(enable)
    end
end

---@param locked boolean
function ShellUI.SetLocked(locked)
    ns.Store.GetSettings().lockPosition = locked == true
end

---@return boolean
function ShellUI.IsLocked()
    return ns.Store.GetSettings().lockPosition == true
end

function ShellUI.ApplyCombatState()
    if not shellFrame or not badgeFrame then
        return
    end
    local settings = ns.Store.GetSettings()
    local mode = settings.combatShellMode or "stay"

    if userHidden then
        if shellFrame then shellFrame:Hide() end
        if badgeFrame then badgeFrame:Hide() end
        return
    end

    local inCombat = inCombatState or (ns.Hooks and ns.Hooks.IsInCombat and ns.Hooks.IsInCombat() == true)
    if inCombat then
        if mode == "hide" then
            ShellUI.HideContextMenu()
            shellFrame:Hide()
            badgeFrame:Hide()
            return
        elseif mode == "minimize" then
            ShellUI.HideContextMenu()
            shellFrame:Hide()
            applySavedPosition(badgeFrame)
            badgeFrame:Show()
            if badgeFrame.SetAlpha then badgeFrame:SetAlpha(1.0) end
            setClickThrough(false)
            return
        elseif mode == "fade" then
            ShellUI.HideContextMenu()
            if settings.minimized then
                shellFrame:Hide()
                applySavedPosition(badgeFrame)
                badgeFrame:Show()
            else
                badgeFrame:Hide()
                applySavedPosition(shellFrame)
                shellFrame:Show()
            end
            if shellFrame.SetAlpha then shellFrame:SetAlpha(combatFadeAlpha) end
            if badgeFrame.SetAlpha then badgeFrame:SetAlpha(combatFadeAlpha) end
            setClickThrough(true)
            return
        end
    end

    -- Normal (out of combat or "stay" mode)
    if shellFrame.SetAlpha then shellFrame:SetAlpha(1.0) end
    if badgeFrame.SetAlpha then badgeFrame:SetAlpha(1.0) end
    setClickThrough(false)
    if settings.minimized then
        shellFrame:Hide()
        applySavedPosition(badgeFrame)
        badgeFrame:Show()
    else
        badgeFrame:Hide()
        applySavedPosition(shellFrame)
        shellFrame:Show()
    end
end

function ShellUI.OnCombatStart()
    inCombatState = true
    ShellUI.ApplyCombatState()
end

function ShellUI.OnCombatEnd()
    inCombatState = false
    ShellUI.ApplyCombatState()
end

---@param minimized boolean
function ShellUI.SetMinimized(minimized)
    local settings = ns.Store.GetSettings()
    settings.minimized = minimized == true
    if not shellFrame or not badgeFrame then
        return
    end
    if not userHidden then
        ShellUI.ApplyCombatState()
    end
    ShellUI.Refresh()
end

function ShellUI.Show()
    if not shellFrame then
        ShellUI.Init()
    end
    userHidden = false
    ShellUI.ApplyCombatState()
    ShellUI.Refresh()
end

function ShellUI.Hide()
    userHidden = true
    clearShellPortal()
    ShellUI.HideContextMenu()
    if shellFrame then shellFrame:Hide() end
    if badgeFrame then badgeFrame:Hide() end
end

---@return boolean
function ShellUI.IsShown()
    return ((shellFrame and shellFrame:IsShown()) or (badgeFrame and badgeFrame:IsShown())) == true
end

function ShellUI.Toggle()
    if not shellFrame then
        ShellUI.Init()
    end
    if not userHidden then
        ShellUI.Hide()
    else
        ShellUI.Show()
    end
end

---@param direction "out"|"in"
function ShellUI.PlayPortalEffect(direction)
    if not portalTex or not shellFrame or (shellFrame.IsShown and not shellFrame:IsShown()) then
        return
    end
    shellPortal = {
        dir = (direction == "in") and "in" or "out",
        elapsed = 0,
        duration = PORTAL_DURATION,
    }
    local pTex, pu1, pu2, pv1, pv2 = ns.Assets.GetOverlayTexCoords("portal_1")
    if pTex then
        portalTex:SetTexture(pTex, "CLAMP", "CLAMP", "NEAREST")
        portalTex:SetTexCoord(pu1, pu2, pv1, pv2)
    end
    portalTex:SetSize(24, 24)
    if portalTex.SetAlpha then
        portalTex:SetAlpha(0.85)
    end
    portalTex:Show()
end

---@return boolean
function ShellUI.IsPortalActive()
    return shellPortal ~= nil
end

---@param hidden boolean
function ShellUI.SetRoamHidden(hidden)
    roamHidden = hidden == true
    if petTex then
        if roamHidden then
            petTex:Hide()
        else
            petTex:Show()
        end
    end
    if overlayTex and roamHidden then
        overlayTex:Hide()
    end
    ShellUI.Refresh()
end

function ShellUI.Refresh()
    if not shellFrame then
        return
    end
    applyDayNightLighting(displayedBackdrop or currentBackdrop)
    local pet = ns.Store.GetActivePet()
    if not pet then
        renderedPetId = nil
        for i = 1, #careButtons do
            local btn = careButtons[i]
            btn._disabled = true
            if btn._icon then
                if btn._icon.SetAlpha then btn._icon:SetAlpha(0.25) end
                if btn._icon.SetDesaturated then btn._icon:SetDesaturated(true) end
            end
            if btn._hl and btn._hl.SetAlpha then btn._hl:SetAlpha(0) end
        end
        if petTex then petTex:Hide() end
        if overlayTex then overlayTex:Hide() end
        clearShellPortal()
        if emptyAdoptBtn then emptyAdoptBtn:Show() end
        if tumbleweedTex then tumbleweedTex:Show() end
        if nameText then nameText:SetText("") end
        if stageText then stageText:SetText("") end
        if badgeLabel then badgeLabel:SetText("Adopt an Egg") end
        if badgeIconTex then
            local oTex, ou1, ou2, ov1, ov2 = ns.Assets.GetOverlayTexCoords("badge_egg")
            if oTex then
                badgeIconTex:SetTexture(oTex, "CLAMP", "CLAMP", "NEAREST")
                badgeIconTex:SetTexCoord(ou1, ou2, ov1, ov2)
            end
        end
        if growthBarFill then
            growthBarFill:SetWidth(1)
            growthBarFill:Hide()
        end
        if pipFullness then
            pipFullness:SetColorTexture(0.25, 0.28, 0.36, 0.6)
            pipFullness:SetWidth(1)
        end
        if pipEnergy then
            pipEnergy:SetColorTexture(0.25, 0.28, 0.36, 0.6)
            pipEnergy:SetWidth(1)
        end
        if pipMood then
            pipMood:SetColorTexture(0.25, 0.28, 0.36, 0.6)
            pipMood:SetWidth(1)
        end
        if animator then
            animator:ClearReaction()
            animator.species = "mystery"
            animator.stage = "egg"
            animator:SetBaseState("idle")
        end
        return
    end

    if emptyAdoptBtn then emptyAdoptBtn:Hide() end
    if tumbleweedTex then tumbleweedTex:Hide() end
    if petTex and not roamHidden then petTex:Show() end

    if animator then
        if renderedPetId ~= pet.id then
            animator:ClearReaction()
            renderedPetId = pet.id
        end
        animator:SyncFromPet(pet)
        if not roamHidden then
            animator:ApplyToTextures(petTex, overlayTex, nil, 0, 4, 38, 26)
        end
    else
        renderedPetId = pet.id
    end

    local now = ns.Store.Now()
    local isEgg = (pet.stage == "egg")
    local isIncubating = ns.Sim.IsIncubating(pet, now)
    local isAnnoyed = ns.Sim.IsAnnoyed(pet, now)
    local feedBlocked = (not isEgg) and (isAnnoyed or ns.Sim.GetFeedActionCooldown(pet, now) > 0 or ns.Sim.IsStuffed(pet))

    local holidayId = (ns.Assets and ns.Assets.GetActiveHoliday) and ns.Assets.GetActiveHoliday() or nil
    local holidayDef = holidayId and ns.Assets.GetHolidayDef(holidayId) or nil
    local feedIconId = (holidayDef and holidayDef.snackOverlay) or "snack"

    for i = 1, #careButtons do
        local btn = careButtons[i]
        btn._disabled = isEgg
        local dimmed = isEgg or isAnnoyed or (btn._action == "feed" and feedBlocked)
        if btn._icon then
            if btn._action == "feed" then
                local fTex, fu1, fu2, fv1, fv2 = ns.Assets.GetOverlayTexCoords(feedIconId)
                if fTex then
                    btn._icon:SetTexture(fTex, "CLAMP", "CLAMP", "NEAREST")
                    btn._icon:SetTexCoord(fu1, fu2, fv1, fv2)
                end
            end
            if btn._icon.SetAlpha then
                btn._icon:SetAlpha(isEgg and 0.25 or (dimmed and 0.45 or 1.0))
            end
            if btn._icon.SetDesaturated then
                btn._icon:SetDesaturated(dimmed)
            end
        end
        if btn._hl and btn._hl.SetAlpha then
            btn._hl:SetAlpha(isEgg and 0 or 1)
        end
    end

    if nameText then
        nameText:SetText(pet.name)
    end
    if stageText then
        if roamHidden then
            stageText:SetText("Roaming")
        elseif isIncubating then
            stageText:SetText("Toasty Egg")
        elseif isAnnoyed then
            stageText:SetText("Annoyed")
        else
            stageText:SetText(stageLabel(pet))
        end
    end

    local prog, target = ns.Sim.GetStageProgress(pet)
    local ratio = (target > 0) and ns.Sim.Clamp(prog / target, 0, 1) or 1
    if growthBarFill then
        growthBarFill:Show()
        growthBarFill:SetWidth(math.max(2, math.floor(SCREEN_W * ratio)))
        if isIncubating then
            growthBarFill:SetColorTexture(1.0, 0.72, 0.25, 0.98)
        else
            growthBarFill:SetColorTexture(0.45, 0.85, 0.98, 0.95)
        end
    end

    if pipFullness then
        local r, g, b = needColor(pet.fullness)
        pipFullness:SetColorTexture(r, g, b, 0.95)
        pipFullness:SetWidth(math.max(2, math.floor(26 * (pet.fullness / 100))))
    end
    if pipEnergy then
        local r, g, b = needColor(pet.energy)
        pipEnergy:SetColorTexture(r, g, b, 0.95)
        pipEnergy:SetWidth(math.max(2, math.floor(26 * (pet.energy / 100))))
    end
    if pipMood then
        local r, g, b = needColor(pet.mood)
        pipMood:SetColorTexture(r, g, b, 0.95)
        pipMood:SetWidth(math.max(2, math.floor(26 * (pet.mood / 100))))
    end

    if badgeLabel then
        local mood = ns.Sim.GetMoodState(pet)
        badgeLabel:SetText(pet.name .. " • " .. mood)
    end
    if badgeIconTex then
        if pet.stage == "egg" then
            local eTex, eu1, eu2, ev1, ev2 = ns.Assets.GetEggTexCoords(pet.species, 1)
            badgeIconTex:SetTexture(eTex, "CLAMP", "CLAMP", "NEAREST")
            badgeIconTex:SetTexCoord(eu1, eu2, ev1, ev2)
        else
            local sp = (pet.species == "mystery") and "gryphon" or pet.species
            ---@cast sp AzerotchiSpeciesId
            local st = (pet.stage == "adult") and "adult" or "baby"
            local pTex, pu1, pu2, pv1, pv2 = ns.Assets.GetPetTexCoords(sp, st, "idle", 1, false)
            badgeIconTex:SetTexture(pTex, "CLAMP", "CLAMP", "NEAREST")
            badgeIconTex:SetTexCoord(pu1, pu2, pv1, pv2)
        end
    end
    if ns.MinimapButton then
        ns.MinimapButton.Refresh()
    end
    -- Keep an actively hovered shell or care button tooltip synced with live cooldown/Annoyed timers.
    if GameTooltip and GameTooltip.IsOwned then
        if shellFrame and GameTooltip:IsOwned(shellFrame) then
            showShellTooltip(shellFrame)
        else
            for i = 1, #careButtons do
                if GameTooltip:IsOwned(careButtons[i]) then
                    showCareButtonTooltip(careButtons[i])
                    break
                end
            end
        end
    end
end
