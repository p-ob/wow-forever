---@type string, ScrivenerNS
local addonName, ns = ...

local bootstrapFrame = CreateFrame("Frame", "ScrivenerEventFrame")
bootstrapFrame:RegisterEvent("ADDON_LOADED")
bootstrapFrame:RegisterEvent("PLAYER_LOGIN")

bootstrapFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == addonName then
            ns.Commands.Register()
        elseif arg1 == "Blizzard_WorldMap" then
            if ns.MapOverlay and ns.MapOverlay.Init then
                ns.MapOverlay.Init()
                ns.MapOverlay.Refresh()
            end
        end
    elseif event == "PLAYER_LOGIN" then
        ns.Store.Init()
        if ns.Trails then
            ns.Trails.Init()
            ns.Trails.PruneExpired()
        end
        ns.Tracker.Init()
        if ns.Store.GetCharacterProfile().pendingReload == true then
            ns.Store.RestoreSessionSnapshot()
        end
        if ns.Seeder then
            ns.Seeder.SeedFromWoW(false)
        end
        if ns.Deeds then
            ns.Deeds.Evaluate({ silent = true })
        end
        ns.UI.Init()
        if ns.MapOverlay then
            ns.MapOverlay.Init()
        end
        ns.MinimapButton.Init()
        self:UnregisterEvent("PLAYER_LOGIN")
    end
end)
