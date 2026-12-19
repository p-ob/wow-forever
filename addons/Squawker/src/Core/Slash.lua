---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local UI = ns.UI

local function printHelp()
    Util.Print("Commands:")
    print("  |cffffff00/squawk|r — Toggle the main Squawker window")
    print("  |cffffff00/squawk settings|r — Open Squawker in Options -> AddOns")
    print("  |cffffff00/squawk whatsnew|r — Show recent release highlights")
    print("  |cffffff00/squawk reset|r — Reset Squawker window size & position to defaults")
    print("  |cffffff00/squawk help|r — Print command help")
end

local function toggleSettings()
    if UI.SettingsWindow then
        if UI.SettingsWindow.Open then
            UI.SettingsWindow.Open()
        elseif UI.SettingsWindow.Toggle then
            UI.SettingsWindow.Toggle()
        end
    end
end

local function resetLayout()
    if UI.MainWindow and UI.MainWindow.ResetLayout then
        UI.MainWindow.ResetLayout()
    elseif ns.Store and ns.Store.ResetWindowLayout then
        ns.Store.ResetWindowLayout()
    end
    Util.Print("Window position and size reset to defaults.")
end

local function openWhatsNew()
    if UI.WhatsNewView and UI.WhatsNewView.Show then
        UI.WhatsNewView.Show()
    end
end

---@type table<string, fun()>
local COMMANDS = {
    settings = toggleSettings,
    options = toggleSettings,
    config = toggleSettings,
    whatsnew = openWhatsNew,
    changelog = openWhatsNew,
    reset = resetLayout,
    help = printHelp,
    ["?"] = printHelp,
}

_G["SLASH_SQUAWKER1"] = "/squawk"

SlashCmdList["SQUAWKER"] = function(msg)
    local trimmed = Util.Trim(msg)
    if trimmed == "" then
        UI.Toggle()
        return
    end

    local cmd = trimmed:match("^(%S+)")
    local handler = cmd and COMMANDS[cmd:lower()]
    if handler then
        handler()
    else
        Util.Print("Unknown command '" .. tostring(cmd) .. "'. Type |cffffff00/squawk help|r for options.")
    end
end
