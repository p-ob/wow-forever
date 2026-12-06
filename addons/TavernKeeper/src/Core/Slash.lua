---@type string, TavernKeeperNS
local _, ns = ...

local Util = ns.Util
local UI = ns.UI

local function printHelp()
    Util.Print("Commands:")
    print("  |cffffff00/tk|r — Toggle the main TavernKeeper window")
    print("  |cffffff00/tk settings|r — Open the Settings tab inside TavernKeeper")
    print("  |cffffff00/tk help|r — Print command help")
end

local function toggleSettings()
    if UI.SettingsWindow then
        UI.SettingsWindow.Toggle()
    end
end

---@type table<string, fun()>
local COMMANDS = {
    settings = toggleSettings,
    options = toggleSettings,
    config = toggleSettings,
    help = printHelp,
    ["?"] = printHelp,
}

_G["SLASH_TAVERNKEEPER1"] = "/tk"

SlashCmdList["TAVERNKEEPER"] = function(msg)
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
        Util.Print("Unknown command '" .. tostring(cmd) .. "'. Type |cffffff00/tk help|r for options.")
    end
end
