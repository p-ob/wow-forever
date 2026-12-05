---@type string, YapperNS
local _, ns = ...

local Util = ns.Util
local UI = ns.UI

local function printHelp()
    Util.Print("Commands:")
    print("  |cffffff00/yap|r — Toggle the main Yapper window")
    print("  |cffffff00/yap settings|r — Open the Settings tab inside Yapper")
    print("  |cffffff00/yap help|r — Print command help")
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

_G["SLASH_YAPPER1"] = "/yap"
_G["SLASH_YAPPER2"] = "/yapper"

SlashCmdList["YAPPER"] = function(msg)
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
        Util.Print("Unknown command '" .. tostring(cmd) .. "'. Type |cffffff00/yap help|r for options.")
    end
end
