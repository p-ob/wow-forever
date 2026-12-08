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
frame:RegisterEvent("GUILDBANKFRAME_OPENED")
frame:RegisterEvent("GUILDBANKFRAME_CLOSED")
frame:RegisterEvent("GUILDBANKBAGSLOTS_CHANGED")
frame:RegisterEvent("GUILDBANK_UPDATE_TABS")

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
    elseif event == "GUILDBANKFRAME_OPENED" then
        ns.GuildBankScanner.SetGuildBankOpen(true)
        ns.GuildBankScanner.QueryAllTabs()
        ns.GuildBankScanner.ScanGuildBank()
    elseif event == "GUILDBANKFRAME_CLOSED" then
        ns.GuildBankScanner.ScanGuildBank()
        ns.GuildBankScanner.SetGuildBankOpen(false)
    elseif event == "GUILDBANKBAGSLOTS_CHANGED" then
        if ns.GuildBankScanner.IsGuildBankOpen() then
            ns.GuildBankScanner.OnGuildBankSlotsChanged()
        end
    elseif event == "GUILDBANK_UPDATE_TABS" then
        if ns.GuildBankScanner.IsGuildBankOpen() then
            ns.GuildBankScanner.ScanGuildBank()
        end
    end
end)
