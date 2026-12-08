---@type string, BankerNS
local addonName, ns = ...

local frame = CreateFrame("Frame")
ns.Events = frame

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("BANKFRAME_OPENED")
frame:RegisterEvent("BANKFRAME_CLOSED")
frame:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
frame:RegisterEvent("BAG_UPDATE_DELAYED")
frame:RegisterEvent("BANK_TABS_CHANGED")

frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= addonName then
            return
        end
        ns.Store.Init()
        ns.Tooltip.Init()
        ns.Depositor.RegisterSlashCommand()
    elseif event == "PLAYER_ENTERING_WORLD" then
        ns.Store.Init()
        ns.Scanner.RefreshFromLiveCounts()
    elseif event == "BANKFRAME_OPENED" then
        ns.Scanner.SetBankOpen(true)
        ns.Scanner.ScanBank()
        ns.BankButton.Refresh()
    elseif event == "BANKFRAME_CLOSED" then
        ns.Depositor.Cancel()
        ns.Scanner.ScanBank()
        ns.Scanner.SetBankOpen(false)
        ns.BankButton.Refresh()
    elseif event == "PLAYERBANKSLOTS_CHANGED"
        or event == "BAG_UPDATE_DELAYED"
        or event == "BANK_TABS_CHANGED"
    then
        if ns.Scanner.IsBankOpen() then
            ns.Scanner.ScanBank()
            ns.BankButton.Refresh()
        end
    end
end)
