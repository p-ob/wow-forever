---@type string
local addonName = ...

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")

frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        print("|cff00ff00[" .. addonName .. "]|r Hello, WoW Forever!")
    end
end)

_G["SLASH_HELLOWORLD1"] = "/hw"
_G["SLASH_HELLOWORLD2"] = "/helloworld"
SlashCmdList["HELLOWORLD"] = function(msg)
    if msg and msg ~= "" then
        print("|cff00ff00[" .. addonName .. "]|r Hello, " .. msg .. "!")
    else
        print("|cff00ff00[" .. addonName .. "]|r Hello, WoW Forever!")
    end
end
