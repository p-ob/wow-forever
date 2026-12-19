---@type string, TankerNS
local _, ns = ...

local Safe = POBCore.Safe

---@class TankerCommands
local Commands = {}
ns.Commands = Commands

local function printHelp()
    ns.Util.PrintMessage("Commands:")
    ns.Util.PrintMessage("  /tanker toggle — show or hide the Tanker HUD")
    ns.Util.PrintMessage("  /tanker test [detailed|coarse|off] — preview detailed or secret-safe mode")
    ns.Util.PrintMessage("  /tanker lock | unlock — lock or unlock dragging")
    ns.Util.PrintMessage("  /tanker role <auto|tank|dps> — set alert and watchdog role")
    ns.Util.PrintMessage("  /tanker healer [name|clear] — pin your target or a player for Healer Watch")
    ns.Util.PrintMessage("  /tanker combat — toggle auto-hide out of combat")
    ns.Util.PrintMessage("  /tanker sound — toggle audio threat alerts")
    ns.Util.PrintMessage("  /tanker watchdog — toggle tank buff/stance reminder")
    ns.Util.PrintMessage("  /tanker pack — toggle off-target pack aggro strip")
    ns.Util.PrintMessage("  /tanker healerwatch — toggle Healer Watch strip")
    ns.Util.PrintMessage("  /tanker scale <0.5-2.0> — resize the HUD")
    ns.Util.PrintMessage("  /tanker reset — reset settings and position")
end

---@param msg any
function Commands.Handle(msg)
    local trimmed = ns.Util.Trim(msg)
    local cmd, rest = string.match(trimmed, "^(%S+)%s*(.-)$")
    cmd = cmd and string.lower(cmd) or ""
    rest = rest and ns.Util.Trim(rest) or ""

    local db = ns.Store.GetDB()

    if cmd == "" or cmd == "help" then
        printHelp()
    elseif cmd == "toggle" or cmd == "show" or cmd == "hide" then
        if cmd == "show" then
            ns.UI.SetVisible(true)
        elseif cmd == "hide" then
            ns.UI.SetVisible(false)
        else
            ns.UI.ToggleVisible()
        end
    elseif cmd == "lock" then
        ns.UI.SetLocked(true)
        ns.Util.PrintMessage("Frame locked.")
    elseif cmd == "unlock" then
        ns.UI.SetLocked(false)
        ns.Util.PrintMessage("Frame unlocked. Drag to reposition.")
    elseif cmd == "test" then
        local modeArg = string.lower(rest)
        if modeArg == "detailed" or modeArg == "coarse" or modeArg == "off" then
            ns.UI.SetTestMode(modeArg)
        else
            ns.UI.CycleTestMode()
        end
        ns.Util.PrintMessage("Test mode: " .. ns.UI.GetTestMode() .. ".")
    elseif cmd == "role" then
        local roleArg = string.lower(rest)
        if roleArg == "" then
            ns.Util.PrintMessage("Role setting: " .. ns.Store.GetRoleSetting() .. " (active: " .. ns.Threat.GetEffectiveRole() .. ").")
        elseif ns.Store.SetRoleSetting(roleArg) then
            ns.UI.Refresh()
            ns.Util.PrintMessage("Role set to " .. roleArg .. " (active: " .. ns.Threat.GetEffectiveRole() .. ").")
        else
            ns.Util.PrintMessage("Usage: /tanker role <auto|tank|dps>")
        end
    elseif cmd == "healer" then
        local lowerRest = string.lower(rest)
        if lowerRest == "clear" or lowerRest == "none" then
            ns.Store.SetPinnedHealer(nil)
            ns.UI.Refresh()
            ns.Util.PrintMessage("Cleared pinned healer (using automatic detection).")
        elseif rest ~= "" then
            ns.Store.SetPinnedHealer(rest)
            ns.UI.Refresh()
            ns.Util.PrintMessage("Pinned healer: " .. rest .. ".")
        else
            local targetName = (Safe.TryBool(_G.UnitExists, "target") == true and Safe.TryBool(_G.UnitIsFriend, "player", "target") ~= false)
                and ns.Util.SafeUnitName("target") or nil
            if targetName then
                ns.Store.SetPinnedHealer(targetName)
                ns.UI.Refresh()
                ns.Util.PrintMessage("Pinned healer from target: " .. targetName .. ".")
            else
                local current = ns.Store.GetPinnedHealer()
                ns.Util.PrintMessage(current and ("Pinned healer: " .. current .. ". Use /tanker healer clear to reset.") or "Target a friendly healer and run /tanker healer, or pass a name.")
            end
        end
    elseif cmd == "combat" then
        db.hideOutOfCombat = not db.hideOutOfCombat
        ns.UI.Refresh()
        ns.Util.PrintMessage("Hide out of combat: " .. (db.hideOutOfCombat and "ON" or "OFF") .. ".")
    elseif cmd == "sound" then
        db.soundAlerts = not db.soundAlerts
        ns.Util.PrintMessage("Sound alerts: " .. (db.soundAlerts and "ON" or "OFF") .. ".")
    elseif cmd == "watchdog" then
        db.showWatchdog = not db.showWatchdog
        ns.UI.Refresh()
        ns.Util.PrintMessage("Tank buff watchdog: " .. (db.showWatchdog and "ON" or "OFF") .. ".")
    elseif cmd == "pack" then
        db.showPackStrip = not db.showPackStrip
        ns.UI.Refresh()
        ns.Util.PrintMessage("Pack aggro strip: " .. (db.showPackStrip and "ON" or "OFF") .. ".")
    elseif cmd == "healerwatch" then
        db.showHealerWatch = not db.showHealerWatch
        ns.UI.Refresh()
        ns.Util.PrintMessage("Healer Watch: " .. (db.showHealerWatch and "ON" or "OFF") .. ".")
    elseif cmd == "scale" then
        local num = tonumber(rest)
        if num and num >= 0.5 and num <= 2.0 then
            db.scale = num
            ns.UI.Refresh()
            ns.Util.PrintMessage(string.format("Scale set to %.2f.", num))
        else
            ns.Util.PrintMessage("Usage: /tanker scale <0.5-2.0>")
        end
    elseif cmd == "reset" then
        ns.Store.Reset()
        ns.UI.SetTestMode("off")
        ns.UI.ResetPosition()
        ns.UI.SetLocked(false)
        ns.UI.Refresh()
        ns.Util.PrintMessage("Settings and position reset.")
    else
        ns.Util.PrintMessage("Unknown command '" .. cmd .. "'. Use /tanker help.")
    end
end

function Commands.Register()
    _G["SLASH_TANKER1"] = "/tanker"
    _G["SLASH_TANKER2"] = "/tk"
    local slashCmdList = _G.SlashCmdList
    if type(slashCmdList) == "table" then
        slashCmdList["TANKER"] = Commands.Handle
    end
end
