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

---@param pet AzerotchiPet
---@return string
local function getDominantPlaystyle(pet)
    local w = pet.weights or {}
    local bestKey = "questing"
    local bestVal = -1
    local order = { "combat", "fishing", "questing", "travel" }
    for i = 1, #order do
        local k = order[i]
        local v = w[k] or 0
        if v > bestVal then
            bestVal = v
            bestKey = k
        end
    end
    return bestKey
end

---@param pet? AzerotchiPet
---@param result? AzerotchiTickResult
function ns.OnPetUpdated(pet, result)
    local didHatch = false
    local didEvolve = false
    if pet and result then
        local now = ns.Store and ns.Store.Now and ns.Store.Now() or nil
        if result.hatched then
            didHatch = true
            local info = ns.Species.Get(pet.species)
            local label = (info and info.name) or tostring(pet.species)
            ns.Print(pet.name .. " hatched into a baby " .. label .. "!")
            if ns.Store and ns.Store.AddLog then
                local hatchReason = pet.hatchedFromMystery
                    and ("Mystery Egg (shaped by " .. getDominantPlaystyle(pet) .. ")")
                    or "Reached 1,500 growth XP"
                ns.Store.AddLog(pet, "milestone", "Hatched into a baby " .. label .. "!", hatchReason, now)
            end
        elseif result.evolved then
            didEvolve = true
            local info = ns.Species.Get(pet.species)
            local label = (info and info.name) or tostring(pet.species)
            ns.Print(pet.name .. " grew into an adult " .. label .. "!")
            if ns.Store and ns.Store.AddLog then
                ns.Store.AddLog(pet, "milestone", "Evolved into an adult " .. label .. "!", "Reached 15,000 growth XP", now)
            end
        end
        if result.becameGrumpy then
            ns.Print(pet.name .. " is feeling grumpy. Toss them a snack or a quick pet!")
            if ns.Store and ns.Store.AddLog then
                ns.Store.AddLog(pet, "mood", "Became grumpy", result.grumpyReason or "Needs attention", now)
            end
        elseif result.recoveredGrumpy then
            if ns.Store and ns.Store.AddLog then
                ns.Store.AddLog(pet, "mood", "Cheered up!", "Recovered from being grumpy", now)
            end
        elseif result.moodChanged and pet.stage ~= "egg" and ns.Store and ns.Store.AddLog then
            if result.toMood == "happy" then
                ns.Store.AddLog(pet, "mood", "Feeling happy", "Well-fed, rested, and cheerful", now, 300)
            elseif result.toMood == "hungry" then
                ns.Store.AddLog(pet, "mood", "Getting hungry", "Fullness dropped below 35%", now, 300)
            elseif result.toMood == "sleepy" then
                ns.Store.AddLog(pet, "mood", "Getting sleepy", "Energy dropped below 25%", now, 300)
            end
        end
    end
    if ns.ShellUI then
        ns.ShellUI.Refresh()
    end
    if ns.MinimapButton then
        ns.MinimapButton.Refresh()
    end
    if ns.RoamUI then
        ns.RoamUI.Refresh()
    end
    if didHatch then
        if ns.ShellUI then ns.ShellUI.TriggerReaction("hatch") end
        if ns.RoamUI then ns.RoamUI.TriggerReaction("hatch") end
        if ns.Sound then ns.Sound.PlayReaction("hatch", { milestone = true }) end
    elseif didEvolve then
        if ns.ShellUI then ns.ShellUI.TriggerReaction("evolve") end
        if ns.RoamUI then ns.RoamUI.TriggerReaction("evolve") end
        if ns.Sound then ns.Sound.PlayReaction("evolve", { milestone = true }) end
    elseif pet and result and result.becameGrumpy then
        if ns.Sound then ns.Sound.PlayVoice("grumpy") end
    end
    if ns.MenagerieUI and ns.MenagerieUI.IsShown() then
        ns.MenagerieUI.Refresh()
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
        if ns.ShellUI then ns.ShellUI.Init() end
        if ns.MinimapButton then ns.MinimapButton.Init() end
        if ns.RoamUI then ns.RoamUI.Init() end
        if ns.AdoptionUI then ns.AdoptionUI.Init() end
        if ns.MenagerieUI then ns.MenagerieUI.Init() end
        if ns.JournalUI then ns.JournalUI.Init() end
        if ns.SettingsUI then ns.SettingsUI.Init() end
        if ns.Hooks then ns.Hooks.Init() end

        local pet = ns.Store.ActivateSessionPet()
        if pet then
            local result = ns.Store.TickActivePet()
            ns.OnPetUpdated(pet, result)
            if ns.ShellUI then ns.ShellUI.Show() end
        else
            if ns.ShellUI then ns.ShellUI.Show() end
            if ns.AdoptionUI then ns.AdoptionUI.Show() end
        end
        startTicker()
    elseif event == "PLAYER_LOGOUT" then
        ns.Store.TickActivePet()
    end
end)
