local addonName, ns = ...
---@type string, HarvesterNS

function ns.RefreshAll()
    if ns.Pins and ns.Pins.RefreshAll then
        ns.Pins.RefreshAll()
    end
    if ns.WaypointHUD and ns.WaypointHUD.Refresh then
        ns.WaypointHUD.Refresh()
    end
    if ns.Vision and ns.Vision.Refresh then
        ns.Vision.Refresh()
    end
    if ns.UI and ns.UI.Refresh then
        ns.UI.Refresh()
    end
    if ns.SettingsUI and ns.SettingsUI.Refresh then
        ns.SettingsUI.Refresh()
    end
end

local eventFrame = CreateFrame("Frame", "HarvesterEventFrame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("SKILL_LINES_CHANGED")
eventFrame:RegisterEvent("MINIMAP_UPDATE_TRACKING")
eventFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
eventFrame:RegisterEvent("UNIT_SPELLCAST_SENT")
eventFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
eventFrame:RegisterEvent("UI_ERROR_MESSAGE")
eventFrame:RegisterEvent("CHAT_MSG_ADDON")
eventFrame:RegisterEvent("PLAYER_SOFT_INTERACT_CHANGED")
eventFrame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
eventFrame:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:RegisterEvent("PLAYER_ALIVE")
eventFrame:RegisterEvent("PLAYER_UNGHOST")
eventFrame:RegisterEvent("PLAYER_CONTROL_LOST")
eventFrame:RegisterEvent("PLAYER_CONTROL_GAINED")
eventFrame:RegisterEvent("PLAYER_LOGOUT")

local tooltipHooked = false

local function hookTooltip()
    if tooltipHooked then
        return
    end
    local tip = _G.GameTooltip
    if tip and tip.HookScript then
        tooltipHooked = true
        tip:HookScript("OnShow", function()
            ns.Recorder.CaptureTooltipName()
        end)
    end
end

eventFrame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4)
    if event == "ADDON_LOADED" then
        if arg1 == addonName then
            ns.Store.Init()
            ns.Share.Init()
            ns.Commands.Register()
            ns.WaypointHUD.Init()
            ns.FarmHUD.Init()
            ns.Vision.Init()
            ns.UI.Init()
            if ns.SettingsUI then
                ns.SettingsUI.Init()
            end
            ns.Pins.Init()
            hookTooltip()
        elseif arg1 == "Blizzard_WorldMap" then
            ns.Pins.Init()
            ns.Pins.RefreshWorldMap()
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        ns.Pins.Init()
        hookTooltip()
        if ns.Vision and ns.Vision.OnEnteringWorld then
            ns.Vision.OnEnteringWorld()
        end
        ns.RefreshAll()
    elseif event == "SKILL_LINES_CHANGED" or event == "MINIMAP_UPDATE_TRACKING" then
        ns.Pins.RefreshAll()
        if ns.Vision and ns.Vision.Refresh then
            ns.Vision.Refresh()
        end
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        ns.RefreshAll()
    elseif event == "UNIT_SPELLCAST_SENT" then
        ns.Recorder.OnSpellCastSent(arg1, arg2, arg3, arg4)
        if ns.Vision and ns.Vision.OnSpellCastSent then
            ns.Vision.OnSpellCastSent(arg1, arg4)
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        ns.Recorder.OnSpellCastSucceeded(arg1, arg2, arg3)
    elseif event == "UI_ERROR_MESSAGE" then
        ns.Recorder.OnUIErrorMessage(arg1, arg2)
    elseif event == "CHAT_MSG_ADDON" then
        ns.Share.OnAddonMessage(arg1, arg2, arg3, arg4)
    elseif event == "PLAYER_SOFT_INTERACT_CHANGED" then
        if ns.Vision and ns.Vision.OnSoftInteractChanged then
            ns.Vision.OnSoftInteractChanged(arg1, arg2)
        end
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        if ns.Vision and ns.Vision.OnNamePlateAdded then
            ns.Vision.OnNamePlateAdded(arg1)
        end
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        if ns.Vision and ns.Vision.OnNamePlateRemoved then
            ns.Vision.OnNamePlateRemoved(arg1)
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if ns.Vision and ns.Vision.OnCombatStart then
            ns.Vision.OnCombatStart()
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if ns.Vision and ns.Vision.OnCombatEnd then
            ns.Vision.OnCombatEnd()
        end
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        if ns.Vision and ns.Vision.OnGhostStateChanged then
            ns.Vision.OnGhostStateChanged()
        end
    elseif event == "PLAYER_CONTROL_LOST" or event == "PLAYER_CONTROL_GAINED" then
        if ns.Vision and ns.Vision.OnTaxiStateChanged then
            ns.Vision.OnTaxiStateChanged()
        end
    elseif event == "PLAYER_LOGOUT" then
        if ns.FarmHUD.IsEnabled() then
            ns.FarmHUD.Disable()
        end
        if ns.Vision and ns.Vision.IsEnabled() then
            ns.Vision.Shutdown()
        end
    end
end)
