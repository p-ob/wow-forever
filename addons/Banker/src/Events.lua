---@type string, BankerNS
local addonName, ns = ...

local frame = CreateFrame("Frame")
ns.Events = frame

local buttonRefreshPending = false

local function scheduleButtonRefresh()
    if not ns.Scanner.IsBankOpen() then
        return
    end

    local cTimer = _G.C_Timer
    if type(cTimer) == "table" and type(cTimer.After) == "function" then
        if buttonRefreshPending then
            return
        end
        buttonRefreshPending = true
        cTimer.After(0, function()
            buttonRefreshPending = false
            if ns.Scanner.IsBankOpen() then
                ns.BankButton.Refresh()
            end
        end)
        return
    end

    ns.BankButton.Refresh()
end

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_GUILD_UPDATE")
frame:RegisterEvent("BANKFRAME_OPENED")
frame:RegisterEvent("BANKFRAME_CLOSED")
frame:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
frame:RegisterEvent("BAG_UPDATE_DELAYED")
frame:RegisterEvent("BANK_TABS_CHANGED")
frame:RegisterEvent("GUILDBANKFRAME_OPENED")
frame:RegisterEvent("GUILDBANKFRAME_CLOSED")
frame:RegisterEvent("GUILDBANKBAGSLOTS_CHANGED")
frame:RegisterEvent("GUILDBANK_UPDATE_TABS")
frame:RegisterEvent("EQUIP_BIND_CONFIRM")
frame:RegisterEvent("EQUIP_BIND_REFUNDABLE_CONFIRM")
frame:RegisterEvent("EQUIP_BIND_TRADEABLE_CONFIRM")
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")

frame:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if arg1 ~= addonName then
            return
        end
        ns.Store.Init()
        ns.Tooltip.Init()
        if ns.SettingsUI then
            ns.SettingsUI.Init()
        end
        ns.Commands.Register()
    elseif event == "PLAYER_ENTERING_WORLD" then
        ns.Store.Init()
        ns.GuildBankScanner.InvalidateGuildKey()
        ns.Scanner.RefreshFromLiveCounts()
    elseif event == "PLAYER_GUILD_UPDATE" then
        if arg1 == nil or arg1 == "player" then
            ns.GuildBankScanner.InvalidateGuildKey()
        end
    elseif event == "BANKFRAME_OPENED" then
        buttonRefreshPending = false
        ns.Scanner.SetBankOpen(true)
        ns.Scanner.ScanBank()
        ns.BankButton.Refresh()
        if ns.SettingsUI then
            ns.SettingsUI.Refresh()
        end
    elseif event == "BANKFRAME_CLOSED" then
        buttonRefreshPending = false
        ns.Depositor.Cancel()
        ns.BagUpgrader.Cancel()
        ns.Scanner.SetBankOpen(false)
        ns.BankButton.Refresh()
    elseif event == "PLAYERBANKSLOTS_CHANGED"
        or event == "BAG_UPDATE_DELAYED"
        or event == "BANK_TABS_CHANGED"
    then
        if ns.Scanner.IsBankOpen() then
            ns.Scanner.ScanBank()
            scheduleButtonRefresh()
        end
    elseif event == "GUILDBANKFRAME_OPENED" then
        ns.GuildBankScanner.SetGuildBankOpen(true)
        ns.GuildBankScanner.QueryAllTabs()
        ns.GuildBankScanner.ScanGuildBank()
    elseif event == "GUILDBANKFRAME_CLOSED" then
        ns.GuildBankScanner.SetGuildBankOpen(false)
    elseif event == "GUILDBANKBAGSLOTS_CHANGED" then
        if ns.GuildBankScanner.IsGuildBankOpen() then
            ns.GuildBankScanner.OnGuildBankSlotsChanged()
        end
    elseif event == "GUILDBANK_UPDATE_TABS" then
        if ns.GuildBankScanner.IsGuildBankOpen() then
            ns.GuildBankScanner.ScanGuildBank()
        end
    elseif event == "EQUIP_BIND_CONFIRM"
        or event == "EQUIP_BIND_REFUNDABLE_CONFIRM"
        or event == "EQUIP_BIND_TRADEABLE_CONFIRM"
    then
        ns.BagUpgrader.OnBindConfirm()
    elseif event == "PLAYER_REGEN_DISABLED" then
        ns.BagUpgrader.Cancel()
    elseif event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED" then
        if arg2 ~= false and ns.BagUpgrader.OnItemDataLoaded(arg1) and ns.Scanner.IsBankOpen() then
            scheduleButtonRefresh()
        end
    end
end)
