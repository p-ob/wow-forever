---@type string, AzerotchiNS
local addonName, ns = ...

local TICK_INTERVAL_SECONDS = 60
local ticker = nil

---@param msg string
function ns.Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cff66d9ef[Azerotchi]|r " .. tostring(msg))
    end
end

---@param pet? AzerotchiPet
---@param result? AzerotchiTickResult
function ns.OnPetUpdated(pet, result)
    if not pet or not result then
        return
    end
    if result.hatched then
        local info = ns.Species.Get(pet.species)
        local label = (info and info.name) or tostring(pet.species)
        ns.Print(pet.name .. " hatched into a baby " .. label .. "!")
    elseif result.evolved then
        local info = ns.Species.Get(pet.species)
        local label = (info and info.name) or tostring(pet.species)
        ns.Print(pet.name .. " grew into an adult " .. label .. "!")
    end
    if result.becameGrumpy then
        ns.Print(pet.name .. " is feeling grumpy. Toss them a snack or a quick pet!")
    end
end

local function startTicker()
    if ticker or not C_Timer or not C_Timer.NewTicker then
        return
    end
    ticker = C_Timer.NewTicker(TICK_INTERVAL_SECONDS, function()
        local pet = ns.Store.GetActivePet()
        if not pet then
            return
        end
        local result = ns.Store.TickActivePet()
        ns.OnPetUpdated(pet, result)
    end)
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_LOGOUT")

eventFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= addonName then
            return
        end
        ns.Store.Init()
        ns.Commands.Register()
    elseif event == "PLAYER_LOGIN" then
        local pet = ns.Store.ActivateSessionPet()
        if pet then
            local result = ns.Store.TickActivePet()
            ns.OnPetUpdated(pet, result)
        end
        startTicker()
    elseif event == "PLAYER_LOGOUT" then
        ns.Store.TickActivePet()
    end
end)
