---@type string, CommanderNS
local addonName, ns = ...

local frame = CreateFrame("Frame")
ns.Events = frame

local combatTicker = nil
local refreshPending = false

local function scheduleRefresh()
    local cTimer = _G.C_Timer
    if type(cTimer) == "table" and type(cTimer.After) == "function" then
        if refreshPending then
            return
        end
        refreshPending = true
        cTimer.After(0.05, function()
            refreshPending = false
            ns.UI.Refresh()
        end)
        return
    end
    ns.UI.Refresh()
end

local function startCombatTicker()
    if combatTicker then
        return
    end
    local cTimer = _G.C_Timer
    if type(cTimer) == "table" and type(cTimer.NewTicker) == "function" then
        combatTicker = cTimer.NewTicker(0.25, function()
            ns.UI.Refresh()
        end)
    end
end

local function stopCombatTicker()
    if combatTicker and type(combatTicker.Cancel) == "function" then
        combatTicker:Cancel()
    end
    combatTicker = nil
end

---@param unit any
---@return boolean
local function isGroupUnit(unit)
    return type(unit) == "string" and (string.sub(unit, 1, 5) == "party" or string.sub(unit, 1, 4) == "raid")
end

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:RegisterEvent("PLAYER_TARGET_CHANGED")
frame:RegisterEvent("UNIT_THREAT_LIST_UPDATE")
frame:RegisterEvent("UNIT_THREAT_SITUATION_UPDATE")
frame:RegisterEvent("UNIT_TARGET")
frame:RegisterEvent("UNIT_AURA")
frame:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
frame:RegisterEvent("UNIT_POWER_UPDATE")
frame:RegisterEvent("UNIT_MAXPOWER")
frame:RegisterEvent("UNIT_HEALTH")
frame:RegisterEvent("UNIT_MAXHEALTH")
frame:RegisterEvent("UNIT_CONNECTION")
frame:RegisterEvent("GROUP_ROSTER_UPDATE")
frame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
frame:RegisterEvent("NAME_PLATE_UNIT_REMOVED")

frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= addonName then
            return
        end
        ns.Store.Init()
        ns.Commands.Register()
        ns.UI.Init()
        if ns.SettingsUI then
            ns.SettingsUI.Init()
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        ns.Store.Init()
        ns.UI.Init()
    elseif event == "PLAYER_REGEN_DISABLED" then
        startCombatTicker()
        ns.UI.Refresh()
    elseif event == "PLAYER_REGEN_ENABLED" then
        stopCombatTicker()
        ns.UI.Refresh()
    elseif event == "PLAYER_TARGET_CHANGED" then
        ns.UI.OnTargetChanged()
    elseif event == "GROUP_ROSTER_UPDATE"
        or event == "UPDATE_SHAPESHIFT_FORM"
    then
        ns.UI.Refresh()
    elseif event == "UNIT_THREAT_LIST_UPDATE"
        or event == "UNIT_THREAT_SITUATION_UPDATE"
        or event == "NAME_PLATE_UNIT_ADDED"
        or event == "NAME_PLATE_UNIT_REMOVED"
    then
        scheduleRefresh()
    elseif event == "UNIT_TARGET" then
        if arg1 == "target" then
            scheduleRefresh()
        end
    elseif event == "UNIT_AURA" then
        if arg1 == "player" or isGroupUnit(arg1) then
            scheduleRefresh()
        end
    elseif event == "UNIT_POWER_UPDATE"
        or event == "UNIT_MAXPOWER"
        or event == "UNIT_HEALTH"
        or event == "UNIT_MAXHEALTH"
        or event == "UNIT_CONNECTION"
    then
        if isGroupUnit(arg1) then
            scheduleRefresh()
        end
    end
end)
