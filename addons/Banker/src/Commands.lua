---@type string, BankerNS
local _, ns = ...

---@class BankerCommands
local Commands = {}
ns.Commands = Commands

function Commands.Register()
    _G["SLASH_BANKER1"] = "/banker"
    local slashCmdList = _G.SlashCmdList
    if type(slashCmdList) == "table" then
        slashCmdList["BANKER"] = function(msg)
            local raw = type(msg) == "string" and string.lower(string.match(msg, "^%s*(.-)%s*$") or "") or ""
            local cmd, arg = string.match(raw, "^(%S+)%s*(.*)$")
            cmd = cmd or ""
            arg = arg or ""

            if cmd == "" or cmd == "deposit" then
                ns.Depositor.DepositMatching()
            elseif cmd == "settings" or cmd == "options" or cmd == "config" then
                if ns.SettingsUI then
                    ns.SettingsUI.Open()
                end
            elseif cmd == "bags" or cmd == "upgradebags" then
                if arg == "preview" or arg == "check" then
                    ns.BagUpgrader.PreviewUpgrades("bags")
                else
                    ns.BagUpgrader.UpgradeBags("bags")
                end
            elseif cmd == "bankbags" then
                if arg == "preview" or arg == "check" then
                    ns.BagUpgrader.PreviewUpgrades("bank")
                else
                    ns.BagUpgrader.UpgradeBags("bank")
                end
            elseif cmd == "upgrade" then
                if arg == "preview" or arg == "check" then
                    ns.BagUpgrader.PreviewUpgrades("all")
                else
                    ns.BagUpgrader.UpgradeBags("all")
                end
            elseif cmd == "help" then
                ns.Util.PrintMessage("Commands:")
                ns.Util.PrintMessage("  /banker settings — open Banker in Options -> AddOns.")
                ns.Util.PrintMessage("  /banker deposit — deposit bag items that already exist in your bank.")
                ns.Util.PrintMessage("  /banker bags [preview] — upgrade equipped inventory bags with larger bags.")
                ns.Util.PrintMessage("  /banker bankbags [preview] — upgrade equipped bank bags (while bank is open).")
                ns.Util.PrintMessage("  /banker upgrade [preview] — upgrade inventory bags (and bank bags when bank is open).")
            else
                ns.Util.PrintMessage("Unknown command. Use /banker settings, /banker deposit, /banker bags, /banker bankbags, /banker upgrade, or /banker help.")
            end
        end
    end
end
