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
            local cmd = type(msg) == "string" and string.lower(string.match(msg, "^%s*(.-)%s*$") or "") or ""
            if cmd == "" or cmd == "deposit" then
                ns.Depositor.DepositMatching()
            elseif cmd == "help" then
                ns.Util.PrintMessage("Commands: /banker deposit — deposit bag items that already exist in your bank.")
            else
                ns.Util.PrintMessage("Unknown command. Use /banker deposit or /banker help.")
            end
        end
    end
end
