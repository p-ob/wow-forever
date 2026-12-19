---@type string, CommanderNS
local _, ns = ...

local Safe = POBCore.Safe

---@class CommanderCommands
local Commands = {}
ns.Commands = Commands

local function printHelp()
    ns.Util.PrintMessage("Commands:")
    ns.Util.PrintMessage("  /commander settings — open Commander in Options -> AddOns")
    ns.Util.PrintMessage("  /commander toggle — show or hide the Commander HUD")
    ns.Util.PrintMessage("  /commander test [detailed|coarse|off] — preview detailed or secret-safe mode")
    ns.Util.PrintMessage("  /commander lock | unlock — lock or unlock dragging")
    ns.Util.PrintMessage("  /commander role <auto|tank|healer|dps> — set active combat role")
    ns.Util.PrintMessage("  /commander healer [name|clear] — pin a player for Healer Watch")
    ns.Util.PrintMessage("  /commander tank [name|clear] — pin a player for Tank Watch")
    ns.Util.PrintMessage("  /commander combat — toggle auto-hide out of combat")
    ns.Util.PrintMessage("  /commander sound — toggle audio threat/aggro alerts")
    ns.Util.PrintMessage("  /commander watchdog — toggle buff/stance reminder")
    ns.Util.PrintMessage("  /commander pack — toggle off-target pack aggro strip")
    ns.Util.PrintMessage("  /commander groupwatch — toggle Healer/Tank Watch strip")
    ns.Util.PrintMessage("  /commander dispel — toggle Dispel Watch strip")
    ns.Util.PrintMessage("  /commander scale <0.5-2.0> — resize the HUD")
    ns.Util.PrintMessage("  /commander rows <1-12> — set max threat rows")
    ns.Util.PrintMessage("  /commander reset — reset settings and position")
end

---@param kind "healer"|"tank"
---@param rest string
local function handlePinTarget(kind, rest)
    local isHealer = (kind == "healer")
    local setFn = isHealer and ns.Store.SetPinnedHealer or ns.Store.SetPinnedTank
    local getFn = isHealer and ns.Store.GetPinnedHealer or ns.Store.GetPinnedTank
    local label = isHealer and "healer" or "tank"

    local lowerRest = string.lower(rest)
    if lowerRest == "clear" or lowerRest == "none" then
        setFn(nil)
        ns.UI.Refresh()
        ns.Util.PrintMessage("Cleared pinned " .. label .. " (using automatic detection).")
    elseif rest ~= "" then
        setFn(rest)
        ns.UI.Refresh()
        ns.Util.PrintMessage("Pinned " .. label .. ": " .. rest .. ".")
    else
        local targetName = (Safe.TryBool(_G.UnitExists, "target") == true and Safe.TryBool(_G.UnitIsFriend, "player", "target") ~= false)
            and ns.Util.SafeUnitName("target") or nil
        if targetName then
            setFn(targetName)
            ns.UI.Refresh()
            ns.Util.PrintMessage("Pinned " .. label .. " from target: " .. targetName .. ".")
        else
            local current = getFn()
            ns.Util.PrintMessage(current
                and ("Pinned " .. label .. ": " .. current .. ". Use /commander " .. label .. " clear to reset.")
                or ("Target a friendly " .. label .. " and run /commander " .. label .. ", or pass a name."))
        end
    end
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
    elseif cmd == "settings" or cmd == "config" or cmd == "options" then
        if ns.SettingsUI then
            ns.SettingsUI.Open()
        end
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
            ns.Util.PrintMessage("Usage: /commander role <auto|tank|healer|dps>")
        end
    elseif cmd == "healer" then
        handlePinTarget("healer", rest)
    elseif cmd == "tank" then
        handlePinTarget("tank", rest)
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
        ns.Util.PrintMessage("Buff/stance watchdog: " .. (db.showWatchdog and "ON" or "OFF") .. ".")
    elseif cmd == "pack" then
        db.showPackStrip = not db.showPackStrip
        ns.UI.Refresh()
        ns.Util.PrintMessage("Pack aggro strip: " .. (db.showPackStrip and "ON" or "OFF") .. ".")
    elseif cmd == "groupwatch" or cmd == "healerwatch" or cmd == "tankwatch" then
        db.showGroupWatch = not db.showGroupWatch
        ns.UI.Refresh()
        ns.Util.PrintMessage("Group Watch: " .. (db.showGroupWatch and "ON" or "OFF") .. ".")
    elseif cmd == "dispel" or cmd == "dispelwatch" then
        db.showDispelWatch = not db.showDispelWatch
        ns.UI.Refresh()
        ns.Util.PrintMessage("Dispel Watch: " .. (db.showDispelWatch and "ON" or "OFF") .. ".")
    elseif cmd == "scale" then
        local num = tonumber(rest)
        if num and num >= 0.5 and num <= 2.0 then
            db.scale = num
            ns.UI.Refresh()
            ns.Util.PrintMessage(string.format("Scale set to %.2f.", num))
        else
            ns.Util.PrintMessage("Usage: /commander scale <0.5-2.0>")
        end
    elseif cmd == "rows" then
        local num = tonumber(rest)
        if num and num >= 1 and num <= 12 then
            db.maxRows = math.floor(num + 0.5)
            ns.UI.Refresh()
            ns.Util.PrintMessage("Max threat rows set to " .. tostring(db.maxRows) .. ".")
        else
            ns.Util.PrintMessage("Usage: /commander rows <1-12>")
        end
    elseif cmd == "reset" then
        ns.Store.Reset()
        ns.UI.SetTestMode("off")
        ns.UI.ResetPosition()
        ns.UI.SetLocked(false)
        ns.UI.Refresh()
        ns.Util.PrintMessage("Settings and position reset.")
    else
        ns.Util.PrintMessage("Unknown command '" .. cmd .. "'. Use /commander help.")
    end
end

function Commands.Register()
    _G["SLASH_COMMANDER1"] = "/commander"
    _G["SLASH_COMMANDER2"] = "/cmd"
    local slashCmdList = _G.SlashCmdList
    if type(slashCmdList) == "table" then
        slashCmdList["COMMANDER"] = Commands.Handle
    end
end
