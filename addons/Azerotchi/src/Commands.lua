---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiCommandsModule
---@diagnostic disable-next-line: missing-fields
local Commands = {}
ns.Commands = Commands

---@param str? string
---@return string
local function trim(str)
    if type(str) ~= "string" then
        return ""
    end
    local trimmed = str:match("^%s*(.-)%s*$")
    return trimmed or ""
end

---@param pet AzerotchiPet
---@return string
local function formatSpeciesLabel(pet)
    if pet.species == "mystery" then
        return "Mystery Egg"
    end
    local info = ns.Species.Get(pet.species)
    return (info and info.name) or tostring(pet.species)
end

local function printHelp()
    ns.Print("Commands (/azerotchi or /tchi):")
    ns.Print("  /tchi status - Show active companion status")
    ns.Print("  /tchi show | hide | mini - Show, hide, or minimize the shell")
    ns.Print("  /tchi roam | contain - Let your companion roam or call them home")
    ns.Print("  /tchi hub | open - Open Pet Info")
    ns.Print("  /tchi daycare | menagerie - Open Companion Daycare")
    ns.Print("  /tchi wardrobe - Open Wardrobe")
    ns.Print("  /tchi shell | scenery - Open Shell & Scenery")
    ns.Print("  /tchi milestones - Open Milestones")
    ns.Print("  /tchi journal - Open Pet Journal")
    ns.Print("  /tchi settings - Open AddOn Settings")
    ns.Print("  /tchi adopt [<species>|mystery] <name> - Adopt a new egg")
    ns.Print("  /tchi rename <name> - Rename your active companion")
    ns.Print("  /tchi release - Release your active companion")
    ns.Print("  /tchi feed | pet | nap | dance - Care for or dance with your companion")
    ns.Print("  /tchi list - List this character's companions")
    ns.Print("  /tchi switch <id|name> - Switch active companion")
end

local function printStatus()
    local pet = ns.Store.GetActivePet()
    if not pet then
        local raceFile = type(UnitRace) == "function" and select(2, UnitRace("player")) or nil
        local faction = type(UnitFactionGroup) == "function" and UnitFactionGroup("player") or nil
        local affinity = ns.Species.GetAffinity(raceFile, faction)
        ns.Print("No active companion yet! Try /tchi adopt " .. affinity .. " <name> or /tchi adopt")
        return
    end

    local result = ns.Store.TickActivePet()
    if ns.OnPetUpdated then
        ns.OnPetUpdated(pet, result)
    end

    local moodState = ns.Sim.GetMoodState(pet)
    local prog, target = ns.Sim.GetStageProgress(pet)
    local line = string.format(
        "%s (%s, %s) — %s | Fullness: %d%% | Energy: %d%% | Mood: %d%% | Growth: %d/%d",
        pet.name,
        formatSpeciesLabel(pet),
        pet.stage,
        moodState,
        math.floor(pet.fullness + 0.5),
        math.floor(pet.energy + 0.5),
        math.floor(pet.mood + 0.5),
        math.floor(prog + 0.5),
        target
    )
    ns.Print(line)
end

---@param msg? string
function Commands.Handle(msg)
    local cleaned = trim(msg)
    local cmd, rest = cleaned:match("^(%S+)%s*(.*)$")
    cmd = cmd and string.lower(cmd) or "status"
    rest = trim(rest)

    if cmd == "" or cmd == "status" then
        printStatus()
        return
    end

    if cmd == "help" then
        printHelp()
        return
    end

    if cmd == "show" then
        if ns.ShellUI then ns.ShellUI.Show() end
        return
    end

    if cmd == "hide" then
        if ns.ShellUI then ns.ShellUI.Hide() end
        return
    end

    if cmd == "mini" or cmd == "minimize" then
        if ns.ShellUI then
            ns.ShellUI.SetMinimized(not ns.Store.GetSettings().minimized)
        end
        return
    end

    if cmd == "roam" or cmd == "letout" then
        if ns.RoamUI then
            local ok, reason = ns.RoamUI.LetOut(true)
            if ok then
                ns.Print("Your companion hopped out of its shell to roam!")
            elseif reason == "contained_only" then
                ns.Print("Contained Mode Only is enabled in AddOn Settings.")
            elseif reason == "instance" then
                ns.Print("Your companion stays inside its shell during dungeons.")
            elseif reason == "combat" then
                ns.Print("Your companion stays inside its shell during combat.")
            elseif reason == "egg" then
                ns.Print("Your egg needs to hatch before it can roam outside!")
            else
                ns.Print("Adopt a companion first with /tchi adopt.")
            end
        end
        return
    end

    if cmd == "contain" or cmd == "home" then
        if ns.RoamUI then
            ns.RoamUI.Contain("manual")
            ns.Print("Called your companion back into its shell.")
        end
        return
    end

    if cmd == "hub" or cmd == "open" then
        if ns.HubUI then ns.HubUI.Toggle() end
        return
    end

    if cmd == "daycare" or cmd == "menagerie" then
        if ns.MenagerieUI then ns.MenagerieUI.Toggle() end
        return
    end

    if cmd == "wardrobe" or cmd == "cosmetics" then
        if ns.WardrobeUI then ns.WardrobeUI.Toggle() end
        return
    end

    if cmd == "shell" or cmd == "scenery" or cmd == "backdrops" then
        if ns.BackdropUI then ns.BackdropUI.Toggle() end
        return
    end

    if cmd == "milestones" or cmd == "achievements" or cmd == "feats" then
        if ns.MilestonesUI then ns.MilestonesUI.Toggle() end
        return
    end

    if cmd == "journal" or cmd == "log" then
        if ns.JournalUI then ns.JournalUI.Toggle() end
        return
    end

    if cmd == "settings" then
        if ns.SettingsUI then ns.SettingsUI.Open() end
        return
    end

    if cmd == "dance" then
        local pet = ns.Store.GetActivePet()
        if not pet then
            ns.Print("Adopt a companion first with /tchi adopt.")
            return
        end
        if pet.stage == "egg" then
            ns.Print(pet.name .. " is still in its egg — wait for it to hatch before dancing!")
            return
        end
        if ns.ShellUI and ns.ShellUI.TriggerReaction then
            ns.ShellUI.TriggerReaction("dance", 5.0)
        end
        if ns.RoamUI and ns.RoamUI.TriggerReaction then
            ns.RoamUI.TriggerReaction("dance", 5.0)
        end
        if ns.Sound and ns.Sound.PlayReaction then
            ns.Sound.PlayReaction("dance", { manual = true })
        end
        return
    end

    if cmd == "release" then
        local pet = ns.Store.GetActivePet()
        if not pet then
            ns.Print("You don't have an active companion to release.")
            return
        end
        if string.lower(rest) == "confirm" then
            local ok, released = ns.Store.ReleasePet(pet.id)
            if ok and released then
                ns.Print(released.name .. " bounded off into the wilds of Azeroth. Safe travels, little friend!")
            end
        elseif ns.AdoptionUI and ns.AdoptionUI.PromptRelease then
            ns.AdoptionUI.PromptRelease({ adoptAfter = false, pet = pet })
        end
        return
    end

    if cmd == "adopt" then
        local speciesArg, petName = rest:match("^(%S+)%s*(.*)$")
        if not speciesArg or speciesArg == "" then
            if ns.AdoptionUI then
                ns.AdoptionUI.Show()
            else
                ns.Print("Usage: /tchi adopt <" .. table.concat(ns.Species.ORDER, "|") .. "|mystery> <name>")
            end
            return
        end
        local choice = string.lower(speciesArg)
        if choice ~= "mystery" and not ns.Species.IsValid(choice) then
            ns.Print("Unknown species '" .. speciesArg .. "'. Valid: " .. table.concat(ns.Species.ORDER, ", ") .. ", mystery")
            return
        end
        ---@cast choice AzerotchiEggChoice
        local prevActive = ns.Store.GetActivePet()
        local pet, err, errMsg = ns.Store.AdoptEgg(choice, trim(petName))
        if not pet then
            if err == "empty" then
                ns.Print("Please provide a name for your companion! Usage: /tchi adopt " .. choice .. " <name>")
            else
                ns.Print(errMsg or "Please choose a different name for your companion.")
            end
            return
        end
        if prevActive then
            ns.Print("Adopted " .. pet.name .. " (" .. formatSpeciesLabel(pet) .. ", id: " .. pet.id .. ")! " .. prevActive.name .. " is now relaxing in Companion Daycare.")
        else
            ns.Print("Adopted " .. pet.name .. " (" .. formatSpeciesLabel(pet) .. ", id: " .. pet.id .. ")!")
        end
        if ns.OnPetUpdated then
            ns.OnPetUpdated(pet, nil)
        end
        return
    end

    if cmd == "feed" or cmd == "pet" or cmd == "nap" then
        local pet = ns.Store.GetActivePet()
        if not pet then
            ns.Print("You don't have an active companion yet. Use /tchi adopt <species|mystery>.")
            return
        end
        local now = ns.Store.Now()
        local tickResult = ns.Store.TickActivePet(now)
        if ns.OnPetUpdated then
            ns.OnPetUpdated(pet, tickResult)
        end
        local res = ns.PerformCareAction(pet, cmd, now)
        if res and res.ok then
            if cmd == "feed" then
                ns.Print("You tossed " .. pet.name .. " a tasty snack! (Fullness: " .. math.floor(pet.fullness + 0.5) .. "%)")
            elseif cmd == "pet" then
                ns.Print("You gave " .. pet.name .. " a gentle boop! (Mood: " .. math.floor(pet.mood + 0.5) .. "%)")
            else
                ns.Print("You tucked " .. pet.name .. " in for a quick nap. (Energy: " .. math.floor(pet.energy + 0.5) .. "%)")
            end
        elseif res and res.reason == "egg" then
            ns.Print(pet.name .. " is still an egg — keep adventuring or rest by a Basic Campfire to hatch!")
        elseif res and res.reason == "annoyed" then
            ns.Print(pet.name .. " is feeling pestered — give them a moment! (" .. tostring(math.max(1, math.ceil(res.remaining or 1))) .. "s)")
        elseif res and res.reason == "cooldown" then
            ns.Print(pet.name .. " just had a snack! (" .. tostring(math.max(1, math.ceil(res.remaining or 1))) .. "s cooldown)")
        elseif res and res.reason == "stuffed" then
            ns.Print(pet.name .. " is already stuffed!")
        end
        if ns.OnPetUpdated then
            ns.OnPetUpdated(pet, nil)
        end
        return
    end

    if cmd == "scenery" or cmd == "backdrops" or cmd == "backdrop" then
        if ns.BackdropUI then
            ns.BackdropUI.Toggle()
        end
        return
    end

    if cmd == "rename" then
        local pet = ns.Store.GetActivePet()
        if not pet then
            ns.Print("You don't have an active companion to rename.")
            return
        end
        if rest == "" then
            ns.Print("Usage: /tchi rename <new name>")
            return
        end
        local oldName = pet.name
        local ok, resultOrCode, errMsg = ns.Store.RenamePet(pet.id, rest)
        if ok then
            ns.Print("Renamed " .. oldName .. " to " .. tostring(resultOrCode) .. "!")
            if ns.OnPetUpdated then
                ns.OnPetUpdated(pet, nil)
            end
            if ns.MenagerieUI and ns.MenagerieUI.IsShown() then
                ns.MenagerieUI.Refresh()
            end
            if ns.HubUI and ns.HubUI.IsShown() then
                ns.HubUI.Refresh()
            end
        else
            ns.Print(errMsg or ("Could not rename companion (" .. tostring(resultOrCode) .. ")."))
        end
        return
    end

    if cmd == "list" then
        local pets = ns.Store.ListPets()
        if #pets == 0 then
            ns.Print("You have no companions on this character yet. Adopt an egg with /tchi adopt <species|mystery> <name>.")
            return
        end
        local activeId = ns.Store.GetActivePetId()
        ns.Print("Companions (" .. tostring(#pets) .. "):")
        for i = 1, #pets do
            local p = pets[i]
            local marker = (p.id == activeId) and " [Active]" or " (In Daycare)"
            ns.Print("  " .. p.id .. ": " .. p.name .. " — " .. formatSpeciesLabel(p) .. " (" .. p.stage .. ")" .. marker)
        end
        return
    end

    if cmd == "switch" then
        if rest == "" then
            ns.Print("Usage: /tchi switch <pet-id|name> (see /tchi list)")
            return
        end
        local targetId = rest
        local own = ns.Store.ListPets()
        local foundOwn = false
        local needle = string.lower(rest)
        for i = 1, #own do
            if own[i].id == rest or string.lower(own[i].name) == needle then
                targetId = own[i].id
                foundOwn = true
                break
            end
        end
        if foundOwn and ns.Store.SetActivePet(targetId) then
            local pet = ns.Store.GetActivePet()
            if pet then
                ns.Print("Switched active companion to " .. pet.name .. " (" .. pet.id .. ").")
                if ns.OnPetUpdated then
                    ns.OnPetUpdated(pet, nil)
                end
            end
        else
            ns.Print("No companion belonging to this character found matching '" .. rest .. "'. Use /tchi list to see your companions.")
        end
        return
    end

    printHelp()
end

function Commands.Register()
    _G["SLASH_AZEROTCHI1"] = "/azerotchi"
    _G["SLASH_AZEROTCHI2"] = "/tchi"
    SlashCmdList["AZEROTCHI"] = function(msg)
        Commands.Handle(msg)
    end
end
