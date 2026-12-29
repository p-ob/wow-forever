---@type string, ScrivenerNS
local addonName, ns = ...

local bootstrapFrame = CreateFrame("Frame")
bootstrapFrame:RegisterEvent("ADDON_LOADED")
bootstrapFrame:RegisterEvent("PLAYER_LOGIN")

bootstrapFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == addonName then
        ns.Commands.Register()
    elseif event == "PLAYER_LOGIN" then
        ns.Store.Init()
        ns.Tracker.Init()
        if ns.Seeder then
            ns.Seeder.SeedFromWoW(false)
        end
        if ns.Deeds then
            ns.Deeds.Evaluate({ silent = true })
        end
        ns.UI.Init()
        ns.MinimapButton.Init()
        self:UnregisterEvent("PLAYER_LOGIN")
    end
end)
