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
    ns.Print("  /tchi | /tchi show - Show the companion shell")
    ns.Print("  /tchi hide - Hide the companion shell")
    ns.Print("  /tchi status - Show active companion status")
    ns.Print("  /tchi settings - Open AddOn Settings")
    ns.Print("  /tchi help - Show this help")
end

local function printStatus()
    local pet = ns.Store.GetActivePet()
    if not pet then
        ns.Print("No active companion yet! Type /tchi show to open your shell, then click Adopt an Egg.")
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
    local cmd = cleaned:match("^(%S+)")
    cmd = cmd and string.lower(cmd) or ""

    if cmd == "" or cmd == "show" then
        if ns.ShellUI then ns.ShellUI.Show() end
        return
    end

    if cmd == "hide" then
        if ns.ShellUI then ns.ShellUI.Hide() end
        return
    end

    if cmd == "status" then
        printStatus()
        return
    end

    if cmd == "settings" then
        if ns.SettingsUI then ns.SettingsUI.Open() end
        return
    end

    if cmd == "help" then
        printHelp()
        return
    end

    ns.Print("Unknown command. Type /tchi help for available commands.")
end

function Commands.Register()
    _G["SLASH_AZEROTCHI1"] = "/azerotchi"
    _G["SLASH_AZEROTCHI2"] = "/tchi"
    SlashCmdList["AZEROTCHI"] = function(msg)
        Commands.Handle(msg)
    end
end
