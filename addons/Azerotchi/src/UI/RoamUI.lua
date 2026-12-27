---@type string, AzerotchiNS
local _, ns = ...

local C = ns.C
local EV = C.EVENT
local CARE = C.CARE

---@type AzerotchiRoamUIModule
---@diagnostic disable-next-line: missing-fields
local RoamUI = {}
ns.RoamUI = RoamUI

local WALK_SPEED = 36
local HOP_DURATION = 0.65
local HOP_ARC_HEIGHT = 48
local PERCH_STAY_SECONDS = 22.0
local PERCH_PAD_X = 24
local MIN_PERCH_WIDTH = 72
local MIN_CLEAR_WALK_SPAN = 24
local PET_CLEAR_HALF_W = 28
local PET_CLEAR_HEIGHT = 56
local PET_CLEAR_Y_EPS = 4
local MAX_OBSTACLE_SCAN_DEPTH = 3
local MAX_OBSTACLE_SCAN_NODES = 250
local FALLBACK_Y = 34

local PERCH_SOURCES = {
    {
        id = "actionbar",
        label = "Action Bar",
        frames = {
            "MultiBarBottomLeft",
            "MultiBarBottomRight",
            "MainActionBar",
            "MainMenuBar",
            "ElvUI_Bar1",
            "BT4Bar1",
            "DominosFrame1",
        },
        topOverlays = {
            "MainStatusTrackingBarContainer",
            "StatusTrackingBarManager",
            "MainMenuExpBar",
            "MainMenuBarMaxLevelBar",
            "ReputationWatchBar",
        },
    },
    { id = "chat", label = "Chat Frame", frames = { "SquawkerMainFrame", "ChatFrame1" } },
    { id = "player", label = "Player Frame", frames = { "PlayerFrame" } },
    { id = "minimap", label = "Minimap", frames = { "MinimapCluster", "Minimap" } },
}

local roamFrame = nil
local petTex = nil
local cosmeticTex = nil
local overlayTex = nil
local portalTex = nil
---@type { petId: string, species: AzerotchiSpeciesId, elapsed: number, duration: number, soundPlayed: boolean }?
local roamCeremony = nil
local ROAM_CEREMONY_BUILDUP = 1.50
local animator = nil
local renderedPetId = nil

local state = {
    initialized = false,
    uncontained = false,
    portal = nil,
    pendingDungeonClear = false,
    calmSince = nil,
    posX = 480,
    posY = FALLBACK_Y,
    facing = 1,
    walking = true,
    phaseRemaining = 4.0,
    perchRemaining = PERCH_STAY_SECONDS,
    perchSyncAccum = 0,
    toyTickAccum = 0,
    currentPerch = nil,
    hop = nil,
    soloSession = nil,
    toyCtx = nil,
}

---Returns true for shell-viewport diorama scenes (campfire, dining bowls, crafting/gathering props)
---that should never float onto free-roaming UI perches (#350).
---@param reactionId? AzerotchiReactionId
---@return boolean
local function isShellOnlyReaction(reactionId)
    if type(reactionId) ~= "string" then
        return false
    end
    local def = ns.Assets and ns.Assets.REACTIONS and ns.Assets.REACTIONS[reactionId] or nil
    return def ~= nil and def.overlayMode == "scene"
end

---@return number uiW, number uiH, number uiScale
local function getUIBounds()
    local uiScale = 1.0
    local uiW = 1280
    local uiH = 720
    if UIParent then
        if type(UIParent.GetEffectiveScale) == "function" then
            local s = UIParent:GetEffectiveScale()
            if type(s) == "number" and s > 0 then uiScale = s end
        end
        if type(UIParent.GetWidth) == "function" then
            local w = UIParent:GetWidth()
            if type(w) == "number" and w > 0 then uiW = w end
        end
        if type(UIParent.GetHeight) == "function" then
            local h = UIParent:GetHeight()
            if type(h) == "number" and h > 0 then uiH = h end
        end
    end
    return uiW, uiH, uiScale
end

---@param v any
---@return boolean
local function isSafeNumber(v)
    if type(issecretvalue) == "function" and issecretvalue(v) then
        return false
    end
    return type(v) == "number"
end

---@param f any
---@param uiW number
---@param uiH number
---@param uiScale number
---@param requireBottom? boolean
---@return number? x1, number? x2, number? y1, number? y2
local function measureFrameRect(f, uiW, uiH, uiScale, requireBottom)
    if type(f) ~= "table" then
        return nil, nil, nil, nil
    end
    if type(f.IsForbidden) == "function" then
        local okF, forbidden = pcall(f.IsForbidden, f)
        if not okF or forbidden then
            return nil, nil, nil, nil
        end
    end
    if type(f.IsVisible) == "function" then
        local okV, visible = pcall(f.IsVisible, f)
        if not okV or visible ~= true then
            return nil, nil, nil, nil
        end
    elseif type(f.IsShown) == "function" then
        local okS, shown = pcall(f.IsShown, f)
        if not okS or shown ~= true then
            return nil, nil, nil, nil
        end
    end
    if type(f.GetLeft) ~= "function" or type(f.GetRight) ~= "function" or type(f.GetTop) ~= "function" then
        return nil, nil, nil, nil
    end

    local okL, left = pcall(f.GetLeft, f)
    local okR, right = pcall(f.GetRight, f)
    local okT, top = pcall(f.GetTop, f)
    if not (okL and okR and okT) or not (isSafeNumber(left) and isSafeNumber(right) and isSafeNumber(top)) then
        return nil, nil, nil, nil
    end
    local bottom = 0
    if type(f.GetBottom) == "function" then
        local okB, b = pcall(f.GetBottom, f)
        if not okB or not isSafeNumber(b) then
            return nil, nil, nil, nil
        end
        bottom = b
    elseif requireBottom then
        return nil, nil, nil, nil
    end

    local fScale = uiScale
    if type(f.GetEffectiveScale) == "function" then
        local okS, s = pcall(f.GetEffectiveScale, f)
        if okS and isSafeNumber(s) and s > 0 then
            fScale = s
        end
    end
    local ratio = fScale / uiScale
    local x1 = left * ratio
    local x2 = right * ratio
    local y1 = bottom * ratio
    local y2 = top * ratio
    if x2 <= x1 or y2 <= y1 then
        return nil, nil, nil, nil
    end
    if x2 < 0 or x1 > uiW or y2 < 0 or y1 > uiH then
        return nil, nil, nil, nil
    end
    return x1, x2, y1, y2
end

---@param frameName string
---@param uiW number
---@param uiH number
---@param uiScale number
---@return number? minX, number? maxX, number? topY, table? frameRef
local function measureFrameTopPerch(frameName, uiW, uiH, uiScale)
    local f = _G[frameName]
    local x1, x2, _, yTop = measureFrameRect(f, uiW, uiH, uiScale)
    if not (x1 and x2 and yTop) then
        return nil, nil, nil, nil
    end

    if (x2 - x1) < MIN_PERCH_WIDTH then
        return nil, nil, nil, nil
    end
    if yTop < 16 or yTop > (uiH - 72) then
        return nil, nil, nil, nil
    end

    local minX = ns.Sim.Clamp(x1 + PERCH_PAD_X, 36, uiW - 36)
    local maxX = ns.Sim.Clamp(x2 - PERCH_PAD_X, minX, uiW - 36)
    return minX, maxX, yTop, f
end

---@alias AzerotchiUIObstacle { frame: table, x1: number, x2: number, y1: number, y2: number }

---Collects visible UIParent descendant rectangles (bounded depth & node budget) that could
---obstruct a roaming companion, including controls extending beyond their parent's bounds.
---@param uiW number
---@param uiH number
---@param uiScale number
---@return AzerotchiUIObstacle[]
local function collectVisibleUIObstacles(uiW, uiH, uiScale)
    ---@type AzerotchiUIObstacle[]
    local obstacles = {}
    if not UIParent or type(UIParent.GetChildren) ~= "function" then
        return obstacles
    end

    local visited = 0

    ---@param parent any
    ---@param depth integer
    ---@param ancestorRect AzerotchiUIObstacle?
    local function scanChildren(parent, depth, ancestorRect)
        if depth > MAX_OBSTACLE_SCAN_DEPTH or visited >= MAX_OBSTACLE_SCAN_NODES then
            return
        end
        if type(parent) ~= "table" or type(parent.GetChildren) ~= "function" then
            return
        end
        local okC, children = pcall(function()
            return { parent:GetChildren() }
        end)
        if not okC or type(children) ~= "table" then
            return
        end

        for i = 1, #children do
            if visited >= MAX_OBSTACLE_SCAN_NODES then
                return
            end
            local f = children[i]
            if type(f) == "table" and f ~= roamFrame then
                local skipSubtree = false
                if type(f.IsForbidden) == "function" then
                    local okF, forbidden = pcall(f.IsForbidden, f)
                    if not okF or forbidden then
                        skipSubtree = true
                    end
                end
                if not skipSubtree then
                    if type(f.IsVisible) == "function" then
                        local okV, visible = pcall(f.IsVisible, f)
                        if not okV or visible ~= true then
                            skipSubtree = true
                        end
                    elseif type(f.IsShown) == "function" then
                        local okS, shown = pcall(f.IsShown, f)
                        if not okS or shown ~= true then
                            skipSubtree = true
                        end
                    end
                end
                if not skipSubtree and type(f.GetFrameStrata) == "function" then
                    local okSt, strata = pcall(f.GetFrameStrata, f)
                    if okSt and strata == "TOOLTIP" then
                        skipSubtree = true
                    end
                end
                if not skipSubtree and type(f.GetName) == "function" then
                    local okN, name = pcall(f.GetName, f)
                    if okN and not (type(issecretvalue) == "function" and issecretvalue(name)) and type(name) == "string" then
                        if name == "AzerotchiRoamFrame" or name:find("Tooltip", 1, true) then
                            skipSubtree = true
                        end
                    end
                end
                if not skipSubtree and type(f.GetEffectiveAlpha) == "function" then
                    local okA, alpha = pcall(f.GetEffectiveAlpha, f)
                    if okA and isSafeNumber(alpha) and alpha <= 0.05 then
                        skipSubtree = true
                    end
                elseif not skipSubtree and type(f.GetAlpha) == "function" then
                    local okA, alpha = pcall(f.GetAlpha, f)
                    if okA and isSafeNumber(alpha) and alpha <= 0.05 then
                        skipSubtree = true
                    end
                end

                if not skipSubtree then
                    visited = visited + 1
                    local nextAncestor = ancestorRect

                    -- Check whether this frame itself is a visible/interactive visual obstacle.
                    local hasRegions = true
                    local hasChildren = true
                    if type(f.GetNumRegions) == "function" then
                        local okNR, nr = pcall(f.GetNumRegions, f)
                        if okNR and isSafeNumber(nr) then
                            hasRegions = nr > 0
                        end
                    end
                    if type(f.GetNumChildren) == "function" then
                        local okNC, nc = pcall(f.GetNumChildren, f)
                        if okNC and isSafeNumber(nc) then
                            hasChildren = nc > 0
                        end
                    end
                    local isVisual = hasRegions or hasChildren
                    if not isVisual and type(f.IsMouseEnabled) == "function" then
                        local okM, m = pcall(f.IsMouseEnabled, f)
                        if okM and m == true then
                            isVisual = true
                        end
                    end

                    if isVisual then
                        local x1, x2, y1, y2 = measureFrameRect(f, uiW, uiH, uiScale, true)
                        if x1 and x2 and y1 and y2 then
                            local w = x2 - x1
                            local h = y2 - y1
                            -- Ignore tiny anchors and full-screen layout/overlay containers (still recurse into their children).
                            if w >= 12 and h >= 12 and not (w >= uiW * 0.85 and h >= uiH * 0.70) then
                                local contained = ancestorRect ~= nil
                                    and x1 >= ancestorRect.x1
                                    and x2 <= ancestorRect.x2
                                    and y1 >= ancestorRect.y1
                                    and y2 <= ancestorRect.y2
                                if not contained then
                                    local rect = {
                                        frame = f,
                                        x1 = x1,
                                        x2 = x2,
                                        y1 = y1,
                                        y2 = y2,
                                    }
                                    obstacles[#obstacles + 1] = rect
                                    nextAncestor = rect
                                end
                            end
                        end
                    end

                    if depth < MAX_OBSTACLE_SCAN_DEPTH and type(f.GetChildren) == "function" then
                        scanChildren(f, depth + 1, nextAncestor)
                    end
                end
            end
        end
    end

    scanChildren(UIParent, 1, nil)
    return obstacles
end

---Carves out horizontal spans blocked by UI frames intersecting the companion's standing band
---above `yTop` and returns the widest clear walkable span (or nil if completely obstructed).
---@param minX number
---@param maxX number
---@param yTop number
---@param obstacles AzerotchiUIObstacle[]
---@param ignoreFrames table<table, boolean>?
---@return number? clearMinX, number? clearMaxX
local function findClearWalkSpan(minX, maxX, yTop, obstacles, ignoreFrames)
    if not obstacles or #obstacles == 0 then
        return minX, maxX
    end
    local bandBottom = yTop + PET_CLEAR_Y_EPS
    local bandTop = yTop + PET_CLEAR_HEIGHT
    local segments = { { minX, maxX } }
    local clipped = false

    for i = 1, #obstacles do
        local obs = obstacles[i]
        if (not ignoreFrames or not ignoreFrames[obs.frame])
            and obs.y2 > bandBottom
            and obs.y1 < bandTop
        then
            local bx1 = obs.x1 - PET_CLEAR_HALF_W
            local bx2 = obs.x2 + PET_CLEAR_HALF_W
            if bx2 > minX and bx1 < maxX then
                local nextSegs = {}
                for s = 1, #segments do
                    local seg = segments[s]
                    local s1, s2 = seg[1], seg[2]
                    if bx2 <= s1 or bx1 >= s2 then
                        nextSegs[#nextSegs + 1] = seg
                    else
                        clipped = true
                        if bx1 > s1 then
                            nextSegs[#nextSegs + 1] = { s1, bx1 }
                        end
                        if bx2 < s2 then
                            nextSegs[#nextSegs + 1] = { bx2, s2 }
                        end
                    end
                end
                segments = nextSegs
                if #segments == 0 then
                    return nil, nil
                end
            end
        end
    end

    if not clipped then
        return minX, maxX
    end

    local bestMin, bestMax = nil, nil
    local bestW = -1
    for i = 1, #segments do
        local seg = segments[i]
        local w = seg[2] - seg[1]
        if w > bestW then
            bestW = w
            bestMin = seg[1]
            bestMax = seg[2]
        end
    end
    if not bestMin or not bestMax or bestW < MIN_CLEAR_WALK_SPAN then
        return nil, nil
    end
    return bestMin, bestMax
end

---Discovers all currently visible UI surfaces (Action Bar, Chat Frame, Player Frame, Minimap, Screen Bottom).
---@return AzerotchiPerch[]
function RoamUI.DiscoverPerches()
    local uiW, uiH, uiScale = getUIBounds()
    local obstacles = collectVisibleUIObstacles(uiW, uiH, uiScale)
    ---@type AzerotchiPerch[]
    local found = {}

    for i = 1, #PERCH_SOURCES do
        local src = PERCH_SOURCES[i]
        for j = 1, #src.frames do
            local minX, maxX, yTop, baseFrame = measureFrameTopPerch(src.frames[j], uiW, uiH, uiScale)
            if minX and maxX and yTop then
                ---@type table<table, boolean>
                local ignoreFrames = {}
                if baseFrame then
                    ignoreFrames[baseFrame] = true
                end
                -- If status/XP bars sit directly above the action bar, perch on top of them so feet aren't sunk inside.
                if src.topOverlays then
                    for k = 1, #src.topOverlays do
                        local _, _, overlayTop, overlayFrame = measureFrameTopPerch(src.topOverlays[k], uiW, uiH, uiScale)
                        if overlayTop and overlayTop > yTop and (overlayTop - yTop) <= 48 then
                            yTop = overlayTop
                            if overlayFrame then
                                ignoreFrames[overlayFrame] = true
                            end
                        end
                    end
                end
                local clearMinX, clearMaxX = findClearWalkSpan(minX, maxX, yTop, obstacles, ignoreFrames)
                if clearMinX and clearMaxX then
                    found[#found + 1] = {
                        id = src.id,
                        label = src.label,
                        minX = clearMinX,
                        maxX = clearMaxX,
                        y = yTop,
                    }
                    break
                end
            end
        end
    end

    -- Always include Screen Bottom as a fallback perch (used only when no real perches exist
    -- or when the player explicitly selects "Screen Bottom" in Settings). If the center bottom
    -- band is blocked, search the full screen bottom width before marking it obstructed.
    local botMinX = math.max(36, (uiW * 0.5) - 260)
    local botMaxX = math.min(uiW - 36, (uiW * 0.5) + 260)
    local clearBotMinX, clearBotMaxX = findClearWalkSpan(botMinX, botMaxX, FALLBACK_Y, obstacles, nil)
    if not (clearBotMinX and clearBotMaxX) then
        clearBotMinX, clearBotMaxX = findClearWalkSpan(36, uiW - 36, FALLBACK_Y, obstacles, nil)
    end
    local bottomObstructed = not (clearBotMinX and clearBotMaxX)
    found[#found + 1] = {
        id = "bottom",
        label = "Screen Bottom",
        minX = clearBotMinX or botMinX,
        maxX = clearBotMaxX or botMaxX,
        y = FALLBACK_Y,
        obstructed = bottomObstructed or nil,
    }
    return found
end

---@param perches AzerotchiPerch[]
---@param desiredId? string
---@return AzerotchiPerch?
local function selectTargetPerch(perches, desiredId)
    if desiredId then
        for i = 1, #perches do
            if perches[i].id == desiredId then
                if perches[i].obstructed then
                    return nil
                end
                return perches[i]
            end
        end
    end

    local mode = ns.Store.GetSettings().roamPerch or "multi"
    if mode == "bottom" then
        local bot = perches[#perches]
        if bot and bot.obstructed then
            return nil
        end
        return bot
    end
    if mode == "actionbar" then
        for i = 1, #perches do
            if perches[i].id == "actionbar" then
                return perches[i]
            end
        end
        local fallback = perches[1]
        if fallback and fallback.obstructed then
            return nil
        end
        return fallback
    end

    -- "multi" (Explore UI): rotate only among discovered real UI perches so the pet never drops
    -- onto the bottom-screen fallback (y = 34) over action bars / micro menu when real perches exist.
    local realPerches = {}
    for i = 1, #perches do
        if perches[i].id ~= "bottom" then
            realPerches[#realPerches + 1] = perches[i]
        end
    end
    if #realPerches == 0 then
        local bot = perches[#perches]
        if bot and bot.obstructed then
            return nil
        end
        return bot
    end

    local curId = state.currentPerch and state.currentPerch.id or nil
    if #realPerches > 1 and curId then
        local candidates = {}
        for i = 1, #realPerches do
            if realPerches[i].id ~= curId then
                candidates[#candidates + 1] = realPerches[i]
            end
        end
        if #candidates > 0 then
            local pick = candidates[math.random(1, #candidates)]
            return pick
        end
    end
    return realPerches[1]
end

local function applyRoamPosition()
    if not roamFrame then
        return
    end
    roamFrame:ClearAllPoints()
    roamFrame:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", state.posX, state.posY)
end

---@return string
function RoamUI.GetCurrentPerchId()
    return (state.currentPerch and state.currentPerch.id) or "bottom"
end

---Starts a smooth parabolic hop to another discovered UI perch (or a specific perchId).
---@param perchId? string
---@return boolean
function RoamUI.HopToPerch(perchId)
    if state.soloSession and ns.Toys and ns.Toys.CancelSoloPlay then
        ns.Toys.CancelSoloPlay()
    end
    local perches = RoamUI.DiscoverPerches()
    local target = selectTargetPerch(perches, perchId)
    if not target then
        return false
    end

    local targetX = (target.minX + target.maxX) * 0.5
    if not state.uncontained or not state.currentPerch then
        state.currentPerch = target
        state.posX = targetX
        state.posY = target.y
        state.perchRemaining = PERCH_STAY_SECONDS
        applyRoamPosition()
        return true
    end

    state.hop = {
        fromX = state.posX,
        fromY = state.posY,
        toX = targetX,
        toY = target.y,
        targetPerch = target,
        elapsed = 0,
        duration = HOP_DURATION,
    }
    state.facing = (targetX >= state.posX) and 1 or -1
    if animator then
        animator:SetFacing(state.facing)
        animator:SetBaseState("happy")
    end
    return true
end

local AUTO_ROAM_BLOCKED_REACTIONS = {
    death = true,
    death_faint = true,
    flight = true,
    boat = true,
    swimming = true,
    sick = true,
    sleep_mirror = true,
    afk_wait = true,
    afk_nap = true,
}

---Returns true when an active shell-only diorama, travel backdrop, sickness, sleep,
---or LCD power-on sequence should pause automatic calm-timer release (#453).
---@return boolean blocked
---@return string? reason
local function isAutoRoamBlocked()
    if (ns.ShellUI and ns.ShellUI.IsVisitorCameoActive and ns.ShellUI.IsVisitorCameoActive())
        or (ns.Playdate and ns.Playdate.GetActiveCameo and ns.Playdate.GetActiveCameo() ~= nil)
    then
        return true, "visit"
    end
    if ns.ShellUI and ns.ShellUI.IsSoloToyActive and ns.ShellUI.IsSoloToyActive() then
        return true, "toy"
    end
    local persistent = ns.Hooks and ns.Hooks.GetPersistentReaction and ns.Hooks.GetPersistentReaction() or nil
    if persistent and (AUTO_ROAM_BLOCKED_REACTIONS[persistent] or isShellOnlyReaction(persistent)) then
        return true, persistent
    end
    if ns.ShellUI and ns.ShellUI.IsShown and ns.ShellUI.IsShown() then
        if ns.ShellUI.IsPowerOnActive and ns.ShellUI.IsPowerOnActive() then
            return true, "power_on"
        end
        if ns.ShellUI.IsCeremonyActive and ns.ShellUI.IsCeremonyActive() then
            return true, "ceremony"
        end
        local anim = ns.ShellUI.GetAnimator and ns.ShellUI.GetAnimator() or nil
        local active = anim and anim.activeReaction or nil
        if active and (AUTO_ROAM_BLOCKED_REACTIONS[active] or isShellOnlyReaction(active)) then
            return true, active
        end
    end
    return false, nil
end

---@return boolean allowed
---@return string? reason
function RoamUI.CanLeaveShell()
    local pet = ns.Store.GetActivePet()
    if not pet then
        return false, "no_pet"
    end
    if pet.stage == "egg" then
        return false, "egg"
    end
    if (ns.Hooks and ns.Hooks.IsDead and ns.Hooks.IsDead())
        or (type(UnitIsDeadOrGhost) == "function" and UnitIsDeadOrGhost("player") == true)
    then
        return false, "dead"
    end
    if type(InCinematic) == "function" and InCinematic() == true then
        return false, "cinematic"
    end
    local settings = ns.Store.GetSettings()
    if settings.containedOnly then
        return false, "contained_only"
    end
    if ns.Hooks and ns.Hooks.IsInstanceContainmentActive() then
        return false, "instance"
    end
    if settings.autoContainInCombat and ns.Hooks and ns.Hooks.IsInCombat() then
        return false, "combat"
    end
    return true, nil
end

---@return boolean
function RoamUI.IsUncontained()
    return state.uncontained == true
end

---@return number?
function RoamUI.GetCalmSince()
    return state.calmSince
end

---@param now? number
---@return number remainingSeconds
function RoamUI.GetCalmRemaining(now)
    if state.uncontained then
        return 0
    end
    if not state.calmSince then
        local settings = ns.Store.GetSettings()
        return settings.calmCooldownSec or 180
    end
    local ts = now or ns.Store.Now()
    local cooldown = ns.Store.GetSettings().calmCooldownSec or 180
    local elapsed = ts - state.calmSince
    if elapsed >= cooldown then
        return 0
    end
    return cooldown - elapsed
end

local function syncShellVisibility()
    if ns.ShellUI and ns.ShellUI.SetRoamHidden then
        ns.ShellUI.SetRoamHidden(state.uncontained)
    end
end

local function buildRoamFrame()
    local f = CreateFrame("Button", "AzerotchiRoamFrame", UIParent)
    f:SetSize(64, 64)
    if f.SetFrameStrata then
        f:SetFrameStrata("MEDIUM")
    end
    if f.SetFrameLevel then
        f:SetFrameLevel(20)
    end
    f:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", state.posX, state.posY)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    if f.RegisterForClicks then
        f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end

    portalTex = f:CreateTexture(nil, "BORDER")
    portalTex:SetSize(56, 56)
    portalTex:SetPoint("CENTER", f, "CENTER", 0, 0)
    portalTex:Hide()

    petTex = f:CreateTexture(nil, "ARTWORK")
    petTex:SetSize(64, 64)
    petTex:SetPoint("CENTER", f, "CENTER", 0, 0)

    cosmeticTex = f:CreateTexture(nil, "OVERLAY", nil, 0)
    cosmeticTex:SetSize(28, 28)
    cosmeticTex:SetPoint("CENTER", f, "CENTER", 0, 0)
    cosmeticTex:Hide()

    overlayTex = f:CreateTexture(nil, "OVERLAY", nil, 1)
    overlayTex:SetSize(28, 28)
    overlayTex:SetPoint("TOPRIGHT", f, "TOPRIGHT", 6, 10)
    overlayTex:Hide()

    local toyPropTex = f:CreateTexture(nil, "OVERLAY", nil, 2)
    toyPropTex:SetSize(24, 24)
    toyPropTex:SetPoint("CENTER", f, "CENTER", 0, -16)
    toyPropTex:Hide()

    local toyFx1Tex = f:CreateTexture(nil, "OVERLAY", nil, 3)
    toyFx1Tex:SetSize(15, 15)
    toyFx1Tex:SetPoint("CENTER", f, "CENTER", 0, 18)
    toyFx1Tex:Hide()

    local toyFx2Tex = f:CreateTexture(nil, "OVERLAY", nil, 3)
    toyFx2Tex:SetSize(14, 14)
    toyFx2Tex:SetPoint("CENTER", f, "CENTER", 0, 22)
    toyFx2Tex:Hide()

    state.toyCtx = {
        roamFrame = f,
        petTex = petTex,
        cosmeticTex = cosmeticTex,
        overlayTex = overlayTex,
        propTex = toyPropTex,
        fx1Tex = toyFx1Tex,
        fx2Tex = toyFx2Tex,
    }

    f._petTex = petTex
    f._cosmeticTex = cosmeticTex
    f._overlayTex = overlayTex
    f._toyPropTex = toyPropTex
    f._toyFx1Tex = toyFx1Tex
    f._toyFx2Tex = toyFx2Tex

    f:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            RoamUI.Contain("manual")
            return
        end
        local pet = ns.Store.GetActivePet()
        if not pet then
            return
        end
        local now = ns.Store.Now()
        local tickRes = ns.Store.TickActivePet(now)
        if ns.OnPetUpdated then ns.OnPetUpdated(pet, tickRes) end
        local res = ns.PerformCareAction(pet, CARE.PET, now)
        if res and res.ok and res.playVisual then
            RoamUI.TriggerReaction("pet_boop")
            if ns.Sound then ns.Sound.PlayReaction("pet_boop", { manual = true }) end
        end
        if ns.OnPetUpdated then ns.OnPetUpdated(pet, nil) end
    end)

    f:SetScript("OnUpdate", function(_, dt)
        RoamUI.Step(dt)
    end)

    f:Hide()
    return f
end

function RoamUI.Init()
    if state.initialized then
        return
    end
    state.initialized = true
    animator = ns.Animator.Create({ species = "gryphon", stage = "baby", baseState = "walk" })
    roamFrame = buildRoamFrame()
    state.calmSince = ns.Store.Now()
    RoamUI.Refresh()
end

---Releases the companion from its shell into Uncontained roaming mode (if allowed).
---@param manual? boolean
---@return boolean released
---@return string? blockedReason
function RoamUI.LetOut(manual)
    if not state.initialized then
        RoamUI.Init()
    end
    local allowed, reason = RoamUI.CanLeaveShell()
    if not allowed then
        return false, reason
    end
    if state.uncontained then
        return true, nil
    end

    local perches = RoamUI.DiscoverPerches()
    local initialPerch = selectTargetPerch(perches, nil)
    if not initialPerch then
        return false, "obstructed"
    end
    state.currentPerch = initialPerch
    state.posX = (initialPerch.minX + initialPerch.maxX) * 0.5
    state.posY = initialPerch.y
    state.hop = nil

    state.uncontained = true
    state.walking = true
    state.phaseRemaining = 4.0
    state.perchRemaining = PERCH_STAY_SECONDS
    state.portal = {
        dir = "out",
        elapsed = 0,
        duration = 0.55,
    }
    if petTex and petTex.SetAlpha then
        petTex:SetAlpha(1)
    end
    if cosmeticTex and cosmeticTex.SetAlpha then
        cosmeticTex:SetAlpha(1)
    end
    if portalTex then
        local pTex, pu1, pu2, pv1, pv2, pFilter = ns.Assets.GetOverlayTexCoords("portal_1")
        if pTex then
            portalTex:SetTexture(pTex, "CLAMP", "CLAMP", pFilter or "NEAREST")
            portalTex:SetTexCoord(pu1, pu2, pv1, pv2)
        end
        portalTex:SetSize(28, 28)
        if portalTex.SetAlpha then portalTex:SetAlpha(0.9) end
        portalTex:Show()
    end
    if roamFrame then
        applyRoamPosition()
        roamFrame:Show()
    end
    RoamUI.Refresh()
    syncShellVisibility()
    if ns.ShellUI and ns.ShellUI.PlayPortalEffect then
        ns.ShellUI.PlayPortalEffect("out")
    end
    if ns.Sound then
        ns.Sound.Play("portal_out", { manual = manual == true, cooldownKey = "portal_out" })
    end
    if ns.Events then
        local activePet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
        if activePet then
            ns.Events.Emit(EV.ON_ROAM_START, activePet, ns.Store.Now())
        end
    end
    local persistent = ns.Hooks and ns.Hooks.GetPersistentReaction and ns.Hooks.GetPersistentReaction() or nil
    if persistent and not isShellOnlyReaction(persistent) then
        RoamUI.TriggerReaction(persistent, 0)
    elseif manual then
        RoamUI.TriggerReaction("wave", 2.5)
    end
    return true, nil
end

---Recalls the companion back into its shell.
---@param reason? string
---@param now? number
function RoamUI.Contain(reason, now)
    if state.soloSession then
        if ns.Toys and ns.Toys.CancelSoloPlay then
            ns.Toys.CancelSoloPlay()
        else
            RoamUI.StopSoloToyPlay()
        end
    end
    if roamCeremony then
        roamCeremony = nil
        if petTex and petTex.SetVertexColor then
            petTex:SetVertexColor(1, 1, 1, 1)
        end
        if animator then
            animator:InvalidateTextureCache()
        end
    end
    local wasOut = state.uncontained
    state.uncontained = false
    state.hop = nil
    if reason == "setting" then
        state.pendingDungeonClear = false
    end
    if animator then
        animator:ClearReaction()
    end
    local playPortalReturn = wasOut and roamFrame ~= nil and reason ~= "no_pet" and reason ~= "egg"
    if playPortalReturn then
        -- Redraw after ClearReaction so transient reaction overlays (e.g. wave) clear immediately
        -- while any equipped cosmetic stays aligned and fades smoothly with the pet.
        if animator and petTex then
            animator:ApplyToTextures(petTex, overlayTex, roamFrame, 0, 0, 22, 24, nil, cosmeticTex)
        end
        state.portal = {
            dir = "in",
            elapsed = 0,
            duration = 0.50,
        }
        if portalTex then
            local pTex, pu1, pu2, pv1, pv2, pFilter = ns.Assets.GetOverlayTexCoords("portal_1")
            if pTex then
                portalTex:SetTexture(pTex, "CLAMP", "CLAMP", pFilter or "NEAREST")
                portalTex:SetTexCoord(pu1, pu2, pv1, pv2)
            end
            portalTex:SetSize(32, 32)
            if portalTex.SetAlpha then portalTex:SetAlpha(0.95) end
            portalTex:Show()
        end
    else
        state.portal = nil
        if portalTex then portalTex:Hide() end
        if petTex and petTex.SetAlpha then petTex:SetAlpha(1) end
        if cosmeticTex and cosmeticTex.SetAlpha then cosmeticTex:SetAlpha(1) end
        if overlayTex and overlayTex.SetAlpha then overlayTex:SetAlpha(1) end
        if roamFrame then
            roamFrame:Hide()
        end
    end
    if reason == "combat" or reason == "dead" then
        state.calmSince = nil
    elseif reason == "manual" or reason == "instance" or reason == "setting" or reason == "cinematic" or reason == "obstructed" then
        state.calmSince = now or ns.Store.Now()
    end
    if wasOut then
        syncShellVisibility()
        if playPortalReturn and ns.ShellUI and ns.ShellUI.PlayPortalEffect then
            ns.ShellUI.PlayPortalEffect("in")
        end
        if playPortalReturn and ns.Sound then
            ns.Sound.Play("portal_in", { manual = (reason == "manual"), cooldownKey = "portal_in" })
        end
        local persistent = ns.Hooks and ns.Hooks.GetPersistentReaction and ns.Hooks.GetPersistentReaction() or nil
        if persistent and ns.ShellUI then
            ns.ShellUI.TriggerReaction(persistent, 0)
        end
    end
end

---@param now? number
function RoamUI.OnCombatStart(now)
    state.calmSince = nil
    local settings = ns.Store.GetSettings()
    if settings.autoContainInCombat and state.uncontained then
        RoamUI.Contain("combat", now)
    elseif roamCeremony and state.uncontained and animator then
        roamCeremony = nil
        if petTex and petTex.SetVertexColor then
            petTex:SetVertexColor(1, 1, 1, 1)
        end
        animator:InvalidateTextureCache()
        local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
        if pet then
            animator:SyncFromPet(pet)
        end
        local persistent = ns.Hooks and ns.Hooks.GetPersistentReaction and ns.Hooks.GetPersistentReaction() or nil
        if persistent and not isShellOnlyReaction(persistent) then
            animator:TriggerReaction(persistent, 0)
        end
        if petTex and roamFrame then
            animator:ApplyToTextures(petTex, overlayTex, roamFrame, 0, 0, 22, 24, nil, cosmeticTex)
        end
    end
end

---@param now? number
function RoamUI.OnCombatEnd(now)
    if (ns.Hooks and ns.Hooks.IsDead and ns.Hooks.IsDead())
        or (type(UnitIsDeadOrGhost) == "function" and UnitIsDeadOrGhost("player") == true)
    then
        state.calmSince = nil
        state.pendingDungeonClear = false
        return
    end
    local ts = now or ns.Store.Now()
    state.calmSince = ts
    if state.pendingDungeonClear then
        state.pendingDungeonClear = false
        local ok = RoamUI.LetOut(false)
        if ok then
            RoamUI.TriggerReaction("dungeon_clear", 6.0)
        end
    end
end

---@param now? number
function RoamUI.OnDeath(now)
    state.calmSince = nil
    state.pendingDungeonClear = false
    if state.uncontained then
        RoamUI.Contain("dead", now)
    end
end

---@param now? number
function RoamUI.OnResurrect(now)
    if (ns.Hooks and ns.Hooks.IsInCombat and ns.Hooks.IsInCombat())
        or (ns.Hooks and ns.Hooks.IsInstanceContainmentActive and ns.Hooks.IsInstanceContainmentActive())
    then
        return
    end
    state.calmSince = now or ns.Store.Now()
end

---@param now? number
function RoamUI.OnInstanceStateChanged(now)
    if ns.Hooks and ns.Hooks.IsInstanceContainmentActive() then
        state.pendingDungeonClear = false
        if state.uncontained then
            RoamUI.Contain("instance", now)
        end
        state.calmSince = nil
    elseif not state.calmSince
        and not (ns.Hooks and ns.Hooks.IsInCombat())
        and not (ns.Hooks and ns.Hooks.IsDead and ns.Hooks.IsDead())
    then
        state.calmSince = now or ns.Store.Now()
    end
end

---@param now? number
function RoamUI.OnInstanceClear(now)
    state.calmSince = now or ns.Store.Now()
    local ok, reason = RoamUI.LetOut(false)
    if ok then
        state.pendingDungeonClear = false
        RoamUI.TriggerReaction("dungeon_clear", 6.0)
    elseif reason == "combat" then
        -- Queue finale until combat drops so it plays immediately without waiting the full calm cooldown.
        state.pendingDungeonClear = true
    end
end

---@param now? number
---@return boolean released
function RoamUI.CheckCalmTimer(now)
    if state.uncontained then
        return false
    end
    if not state.calmSince then
        return false
    end
    local allowed = RoamUI.CanLeaveShell()
    if not allowed then
        return false
    end
    if isAutoRoamBlocked() then
        return false
    end
    if RoamUI.GetCalmRemaining(now) <= 0 then
        return RoamUI.LetOut(false)
    end
    return false
end

---@param reactionId AzerotchiReactionId
---@param durationOverride? number
---@param priorityOverride? integer
function RoamUI.TriggerReaction(reactionId, durationOverride, priorityOverride)
    if not state.uncontained or not animator or roamCeremony ~= nil or isShellOnlyReaction(reactionId) then
        return
    end
    local accepted = animator:TriggerReaction(reactionId, durationOverride, priorityOverride)
    if accepted then
        animator:ApplyToTextures(petTex, overlayTex, roamFrame, 0, 0, 22, 24, nil, cosmeticTex)
    end
end

---@param pet? AzerotchiPet
---@return boolean started
function RoamUI.PlayEvolutionCeremony(pet)
    if not state.uncontained or not roamFrame or not animator or not pet then
        return false
    end
    if (ns.Hooks and ns.Hooks.IsInCombat and ns.Hooks.IsInCombat())
        or (ns.Hooks and ns.Hooks.IsDead and ns.Hooks.IsDead())
    then
        return false
    end
    local sp = (pet.species == "mystery") and "gryphon" or pet.species
    ---@cast sp AzerotchiSpeciesId
    roamCeremony = {
        petId = pet.id,
        species = sp,
        elapsed = 0,
        duration = ROAM_CEREMONY_BUILDUP,
        soundPlayed = false,
    }
    return true
end

---@return boolean
function RoamUI.IsCeremonyActive()
    return roamCeremony ~= nil
end

---@param expectedReaction AzerotchiReactionId
---@param persistentOnly? boolean
function RoamUI.ClearReactionIf(expectedReaction, persistentOnly)
    if animator and animator:GetCurrentReactionId() == expectedReaction then
        if (not persistentOnly) or (animator.reactionRemaining == 0) then
            animator:ClearReaction()
        end
    end
end

local function stepPortalVisual(dt)
    if not state.portal then
        return false
    end
    state.portal.elapsed = state.portal.elapsed + dt
    local t = state.portal.elapsed / state.portal.duration
    local dir = state.portal.dir
    if t >= 1 then
        state.portal = nil
        if portalTex then portalTex:Hide() end
        if petTex and petTex.SetAlpha then petTex:SetAlpha(1) end
        if cosmeticTex and cosmeticTex.SetAlpha then cosmeticTex:SetAlpha(1) end
        if overlayTex and overlayTex.SetAlpha then overlayTex:SetAlpha(1) end
        if dir == "in" and not state.uncontained and roamFrame then
            roamFrame:Hide()
        end
        return dir == "in"
    end
    if portalTex then
        local pFrame = (math.floor(state.portal.elapsed * 10) % 2 == 0) and "portal_1" or "portal_2"
        local pTex, pu1, pu2, pv1, pv2, pFilter = ns.Assets.GetOverlayTexCoords(pFrame)
        if pTex then
            portalTex:SetTexture(pTex, "CLAMP", "CLAMP", pFilter or "NEAREST")
            portalTex:SetTexCoord(pu1, pu2, pv1, pv2)
        end
        local scaleFrac = (t < 0.22) and (t / 0.22) or ((t > 0.74) and ((1 - t) / 0.26) or 1.0)
        local sz = math.max(18, math.floor(72 * scaleFrac + 0.5))
        portalTex:SetSize(sz, sz)
        if portalTex.SetAlpha then
            portalTex:SetAlpha(math.max(0.2, scaleFrac))
        end
        portalTex:Show()
    end
    local petAlpha = (dir == "in") and math.max(0, 1 - t) or math.min(1, 0.25 + (t * 0.75))
    if petTex and petTex.SetAlpha then
        petTex:SetAlpha(petAlpha)
    end
    if cosmeticTex and cosmeticTex.SetAlpha then
        cosmeticTex:SetAlpha(petAlpha)
    end
    if overlayTex and overlayTex.SetAlpha then
        overlayTex:SetAlpha(petAlpha)
    end
    return dir == "in"
end

---@param dt number
function RoamUI.Step(dt)
    if state.portal and not state.uncontained then
        stepPortalVisual(dt)
        return
    end
    if not state.uncontained or not animator or not roamFrame then
        return
    end
    if state.portal then
        stepPortalVisual(dt)
    end
    local allowed, reason = RoamUI.CanLeaveShell()
    if not allowed then
        RoamUI.Contain(reason)
        return
    end
    local pet = ns.Store.GetActivePet()
    if not pet then
        RoamUI.Contain("no_pet")
        return
    end
    if renderedPetId ~= pet.id then
        roamCeremony = nil
        RoamUI.Refresh()
    end

    -- Lightweight evolution shimmer & silhouette pulse on the perch (#463)
    if roamCeremony then
        local inCombat = ns.Hooks and ns.Hooks.IsInCombat and ns.Hooks.IsInCombat() == true
        local isDead = ns.Hooks and ns.Hooks.IsDead and ns.Hooks.IsDead() == true
        if inCombat or isDead or roamCeremony.petId ~= pet.id then
            roamCeremony = nil
            if petTex and petTex.SetVertexColor then petTex:SetVertexColor(1, 1, 1, 1) end
            animator:InvalidateTextureCache()
            animator:SyncFromPet(pet)
            local persistent = ns.Hooks and ns.Hooks.GetPersistentReaction and ns.Hooks.GetPersistentReaction() or nil
            if persistent and not isShellOnlyReaction(persistent) then
                animator:TriggerReaction(persistent, 0)
            end
        else
            roamCeremony.elapsed = roamCeremony.elapsed + (dt or 0)
            -- Start the seamless 5s evolution track during the 1.5s perch buildup so its reveal burst aligns with the adult swap (#511).
            if (not roamCeremony.soundPlayed) and roamCeremony.elapsed >= 0.02 then
                roamCeremony.soundPlayed = true
                if ns.Sound then
                    ns.Sound.PlayReaction("evolve", { milestone = true })
                end
            end
            local p = ns.Sim.Clamp(roamCeremony.elapsed / roamCeremony.duration, 0, 1)
            if p < 1 then
                local showAdult = (math.floor(roamCeremony.elapsed * (4 + p * 12)) % 2 == 1)
                local st = showAdult and "adult" or "baby"
                local pTex, pu1, pu2, pv1, pv2, pFilter = ns.Assets.GetPetTexCoords(roamCeremony.species, st, "idle", 1, state.facing == -1)
                if petTex and pTex then
                    petTex:SetTexture(pTex, "CLAMP", "CLAMP", pFilter or "LINEAR")
                    petTex:SetTexCoord(pu1, pu2, pv1, pv2)
                    if petTex.SetVertexColor then
                        local glow = 0.5 + 0.5 * math.sin(roamCeremony.elapsed * 18)
                        petTex:SetVertexColor(1, 0.94 + 0.06 * glow, 0.72 + 0.28 * glow, 1)
                    end
                end
                if cosmeticTex then cosmeticTex:Hide() end
                if overlayTex then overlayTex:Hide() end
                return
            else
                local alreadyPlayedSound = roamCeremony.soundPlayed == true
                roamCeremony = nil
                if petTex and petTex.SetVertexColor then petTex:SetVertexColor(1, 1, 1, 1) end
                animator:InvalidateTextureCache()
                animator:SyncFromPet(pet)
                animator:TriggerReaction("evolve", 3.5, 65)
                if ns.Sound then
                    if not alreadyPlayedSound then
                        ns.Sound.PlayReaction("evolve", { milestone = true })
                    end
                    ns.Sound.PlayVoice("happy", { manual = true, pet = pet })
                end
            end
        end
    end

    -- Handle active parabolic jump between UI perches!
    if state.hop then
        state.hop.elapsed = state.hop.elapsed + dt
        local t = ns.Sim.Clamp(state.hop.elapsed / state.hop.duration, 0, 1)
        local arc = math.sin(t * math.pi) * HOP_ARC_HEIGHT
        state.posX = state.hop.fromX + (state.hop.toX - state.hop.fromX) * t
        state.posY = state.hop.fromY + (state.hop.toY - state.hop.fromY) * t + arc
        applyRoamPosition()

        if t >= 1 then
            state.currentPerch = state.hop.targetPerch
            state.posX = state.hop.toX
            state.posY = state.hop.toY
            state.hop = nil
            state.walking = true
            state.phaseRemaining = 4.0
            state.perchRemaining = PERCH_STAY_SECONDS
            animator:SetBaseState("walk")
            applyRoamPosition()
        end

        animator:Advance(dt)
        animator:ApplyToTextures(petTex, overlayTex, roamFrame, 0, 0, 22, 24, nil, cosmeticTex)
        return
    end

    -- Re-sync persistent conditions (death/sick) if a timed celebration expired or companion switched.
    if animator.activeReaction == nil and ns.Hooks and ns.Hooks.GetPersistentReaction then
        local persistent = ns.Hooks.GetPersistentReaction()
        if persistent and not isShellOnlyReaction(persistent) then
            animator:TriggerReaction(persistent, 0)
        end
    end

    -- Periodically remeasure current perch so moved/closed UI frames never leave the pet floating.
    state.perchSyncAccum = (state.perchSyncAccum or 0) + dt
    if state.perchSyncAccum >= 0.5 and state.currentPerch then
        state.perchSyncAccum = 0
        local perches = RoamUI.DiscoverPerches()
        local refreshed = nil
        for i = 1, #perches do
            if perches[i].id == state.currentPerch.id then
                refreshed = perches[i]
                break
            end
        end
        if refreshed and not refreshed.obstructed then
            state.currentPerch = refreshed
            state.posX = ns.Sim.Clamp(state.posX, refreshed.minX, refreshed.maxX)
            state.posY = refreshed.y
            applyRoamPosition()
        else
            if not RoamUI.HopToPerch() then
                RoamUI.Contain("obstructed")
                return
            end
            animator:Advance(dt)
            animator:ApplyToTextures(petTex, overlayTex, roamFrame, 0, 0, 22, 24, nil, cosmeticTex)
            return
        end
    end

    state.toyTickAccum = (state.toyTickAccum or 0) + dt
    if state.toyTickAccum >= 1.0 then
        state.toyTickAccum = 0
        if ns.Toys and ns.Toys.Tick then
            ns.Toys.Tick(1.0, ns.Store.Now())
        end
    end

    if state.soloSession and state.toyCtx and ns.Toys and ns.Toys.StepSoloRoam then
        if ns.Toys.StepSoloRoam(dt, pet, animator, state.toyCtx) then
            return
        end
    end

    local hasReaction = (animator.activeReaction ~= nil)
    if not hasReaction then
        -- In Explore UI ("multi") mode, periodically hop to another visible UI component!
        local mode = ns.Store.GetSettings().roamPerch or "multi"
        if mode == "multi" then
            state.perchRemaining = state.perchRemaining - dt
            if state.perchRemaining <= 0 then
                state.perchRemaining = PERCH_STAY_SECONDS
                local perches = RoamUI.DiscoverPerches()
                local realCount = 0
                for i = 1, #perches do
                    if perches[i].id ~= "bottom" then
                        realCount = realCount + 1
                    end
                end
                local curId = state.currentPerch and state.currentPerch.id or nil
                if realCount > 1 or (curId == "bottom" and realCount >= 1) then
                    RoamUI.HopToPerch()
                    animator:Advance(dt)
                    animator:ApplyToTextures(petTex, overlayTex, roamFrame, 0, 0, 22, 24, nil, cosmeticTex)
                    return
                end
            end
        end

        state.phaseRemaining = state.phaseRemaining - dt
        if state.phaseRemaining <= 0 then
            state.walking = not state.walking
            if state.walking then
                state.phaseRemaining = 4.5
                animator:SetBaseState("walk")
            else
                state.phaseRemaining = 3.0
                animator:SyncFromPet(pet)
            end
        end

        if state.walking then
            local perch = state.currentPerch
            local minX = perch and perch.minX or 380
            local maxX = perch and perch.maxX or 900
            state.posX = state.posX + (state.facing * WALK_SPEED * dt)
            if state.posX >= maxX then
                state.posX = maxX
                state.facing = -1
            elseif state.posX <= minX then
                state.posX = minX
                state.facing = 1
            end
            animator:SetFacing(state.facing)
            animator:SetBaseState("walk")
            applyRoamPosition()
        end
    end

    animator:Advance(dt)
    animator:ApplyToTextures(petTex, overlayTex, roamFrame, 0, 0, 22, 24, nil, cosmeticTex)
end

function RoamUI.Refresh()
    if not state.initialized or roamCeremony ~= nil then
        return
    end
    local pet = ns.Store.GetActivePet()
    if not pet or pet.stage == "egg" then
        if state.uncontained then
            RoamUI.Contain("egg")
        end
        renderedPetId = nil
        return
    end

    if animator then
        if renderedPetId ~= pet.id then
            animator:ClearReaction()
            renderedPetId = pet.id
        end
        animator:SyncFromPet(pet)
        if state.walking and not animator.activeReaction then
            animator:SetBaseState("walk")
        end
        if state.uncontained then
            animator:ApplyToTextures(petTex, overlayTex, roamFrame, 0, 0, 22, 24, nil, cosmeticTex)
        end
    end
end

---@return AzerotchiAnimatorInstance?
function RoamUI.GetAnimator()
    return animator
end

---@return boolean
function RoamUI.IsPortalActive()
    return state.portal ~= nil
end

---@return boolean
function RoamUI.IsHopping()
    return state.hop ~= nil
end

---@param session AzerotchiSoloToySession
function RoamUI.StartSoloToyPlay(session)
    if not state.uncontained or not roamFrame or type(session) ~= "table" then
        return
    end
    state.soloSession = session
end

function RoamUI.StopSoloToyPlay()
    local hadSolo = state.soloSession ~= nil
    state.soloSession = nil
    if state.toyCtx then
        if state.toyCtx.propTex then state.toyCtx.propTex:Hide() end
        if state.toyCtx.fx1Tex then state.toyCtx.fx1Tex:Hide() end
        if state.toyCtx.fx2Tex then state.toyCtx.fx2Tex:Hide() end
    end
    if hadSolo and animator then
        local soloPrio = (ns.Toys and ns.Toys.SOLO_REACTION_PRIORITY) or 19
        if animator.activeReaction ~= nil and animator.reactionPriority == soloPrio then
            animator:ClearReaction()
        end
        animator:SetFacing(state.facing)
        animator:InvalidateTextureCache()
        local pet = ns.Store and ns.Store.GetActivePet and ns.Store.GetActivePet() or nil
        if pet then
            animator:SyncFromPet(pet)
            if state.walking then
                animator:SetBaseState("walk")
            end
            if state.uncontained and petTex and roamFrame then
                animator:ApplyToTextures(petTex, overlayTex, roamFrame, 0, 0, 22, 24, nil, cosmeticTex)
            end
        end
    end
end

---@return boolean
function RoamUI.IsSoloToyActive()
    return state.soloSession ~= nil
end

---@return number
function RoamUI.GetPosX()
    return state.posX
end
