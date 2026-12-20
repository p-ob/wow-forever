---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiHooksModule
---@diagnostic disable-next-line: missing-fields
local Hooks = {}
ns.Hooks = Hooks

-- Optional final-boss encounter IDs for walk-in Classic/Forever dungeons so manual
-- dungeon runs trigger the same full dungeon_clear finale as LFG_COMPLETION_REWARD.
---@type table<integer, boolean>
Hooks.FINAL_BOSS_ENCOUNTERS = {
    [438] = true,  -- Taragaman / Ragefire Chasm
    [590] = true,  -- Mutanus the Devourer (Wailing Caverns)
    [1081] = true, -- Edwin VanCleef (Deadmines)
    [469] = true,  -- Archmage Arugal (Shadowfang Keep)
    [443] = true,  -- Aku'mai (Blackfathom Deeps)
    [422] = true,  -- Mekgineer Thermaplugg (Gnomeregan)
    [433] = true,  -- Charlga Razorflank (Razorfen Kraul)
    [449] = true,  -- High Inquisitor Whitemane (Scarlet Monastery Cathedral)
    [440] = true,  -- Amnennar the Coldbringer (Razorfen Downs)
    [554] = true,  -- Archaedas (Uldaman)
    [599] = true,  -- Chief Ukorz Sandscalp (Zul'Farrak)
    [429] = true,  -- Princess Theradras (Maraudon)
    [492] = true,  -- Shade of Eranikus (Sunken Temple)
    [238] = true,  -- Emperor Dagran Thaurissan (Blackrock Depths)
    [275] = true,  -- General Drakkisath (Upper Blackrock Spire)
    [368] = true,  -- Prince Tortheldrin (Dire Maul)
    [456] = true,  -- Baron Rivendare (Stratholme)
    [463] = true,  -- Darkmaster Gandling (Scholomance)
}

local SNOW_ZONE_PATTERNS = {
    "dun morogh",
    "ironforge",
    "winterspring",
    "alterac",
    "frostfire",
    "icecrown",
    "storm peaks",
    "dragonblight",
    "borean",
    "coldridge",
}

local FISH_LOOT_PATTERNS = {
    "fish",
    "snapper",
    "trout",
    "salmon",
    "clam",
    "lobster",
    "blackmouth",
    "deviate",
    "eel",
    "squid",
    "grouper",
    "bass",
    "cod",
    "crab",
}

local state = {
    inInstance = false,
    instanceCleared = false,
    inCombat = false,
    lastEatAt = 0,
    lastDrinkAt = 0,
    lastXpAt = 0,
    lastMoveAt = 0,
    lastFallAt = 0,
    lastEmoteAt = 0,
    lastLootAt = 0,
    registered = false,
    moveTicker = nil,
}

---@param v any
---@return boolean
local function isSecret(v)
    return type(issecretvalue) == "function" and issecretvalue(v) == true
end

---@return boolean
local function areAurasSecret()
    if type(InCombatLockdown) == "function" and InCombatLockdown() == true then
        return true
    end
    if type(C_Secrets) == "table" and type(C_Secrets.ShouldAurasBeSecret) == "function" then
        local ok, sec = pcall(C_Secrets.ShouldAurasBeSecret)
        if ok and sec == true then
            return true
        end
    end
    return false
end

---@return string?
local function getPlayerFaction()
    if type(UnitFactionGroup) == "function" then
        local f = UnitFactionGroup("player")
        if not isSecret(f) and type(f) == "string" then
            return f
        end
    end
    return nil
end

---@param reactionId AzerotchiReactionId
---@param durationOverride? number
local function triggerVisual(reactionId, durationOverride)
    if ns.ShellUI then
        ns.ShellUI.TriggerReaction(reactionId, durationOverride)
    end
    if Hooks.OnReaction then
        Hooks.OnReaction(reactionId, durationOverride)
    end
end

---@param amount number
---@param category? AzerotchiWeightCategory
---@param now? number
local function awardGrowth(amount, category, now)
    local pet = ns.Store.GetActivePet()
    if not pet then
        return
    end
    local ts = now or ns.Store.Now()
    local res = ns.Sim.AddGrowthXP(pet, amount, category, ts, getPlayerFaction())
    if ns.OnPetUpdated then
        ns.OnPetUpdated(pet, res)
    end
end

---@param delta number
local function adjustMood(delta)
    local pet = ns.Store.GetActivePet()
    if not pet then
        return
    end
    pet.mood = ns.Sim.Clamp(pet.mood + delta, 0, 100)
    if ns.OnPetUpdated then
        ns.OnPetUpdated(pet, nil)
    end
end

---Determines the appropriate contained screen backdrop for the player's current location.
---@param zoneText? string
---@param resting? boolean
---@param inInstance? boolean
---@return AzerotchiBackdropId
function Hooks.ResolveBackdrop(zoneText, resting, inInstance)
    if inInstance then
        return "dungeon"
    end
    if resting then
        return "inn"
    end
    if type(zoneText) == "string" and zoneText ~= "" then
        local lower = string.lower(zoneText)
        for i = 1, #SNOW_ZONE_PATTERNS do
            if string.find(lower, SNOW_ZONE_PATTERNS[i], 1, true) then
                return "snow"
            end
        end
    end
    return "forest"
end

function Hooks.UpdateInstanceAndZone()
    local inInst = false
    if type(IsInInstance) == "function" then
        local ok, inst, instType = pcall(IsInInstance)
        if ok and inst == true and (instType == "party" or instType == "raid" or instType == "scenario" or instType == "pvp" or instType == "arena") then
            inInst = true
        end
    end

    if inInst ~= state.inInstance then
        state.inInstance = inInst
        state.instanceCleared = false
    end

    local resting = type(IsResting) == "function" and IsResting() == true
    local zoneText = nil
    if type(GetRealZoneText) == "function" then
        local z = GetRealZoneText()
        if not isSecret(z) and type(z) == "string" then
            zoneText = z
        end
    end

    local biome = Hooks.ResolveBackdrop(zoneText, resting, state.inInstance)
    if ns.ShellUI then
        ns.ShellUI.SetBackdrop(biome)
    end
end

---Returns true when the companion must remain strictly contained due to an active dungeon/instance.
---@return boolean
function Hooks.IsInstanceContainmentActive()
    return state.inInstance == true and state.instanceCleared ~= true
end

---@return boolean
function Hooks.IsInCombat()
    return state.inCombat == true
end

---Scans player buffs out of combat (secret-safe) to mirror eating and drinking.
---@param now? number
function Hooks.CheckPlayerAuras(now)
    if areAurasSecret() then
        return
    end
    if type(C_UnitAuras) ~= "table" or type(C_UnitAuras.GetBuffDataByIndex) ~= "function" then
        return
    end
    local pet = ns.Store.GetActivePet()
    if not pet then
        return
    end

    local ts = now or ns.Store.Now()
    local sawFood = false
    local sawDrink = false

    for i = 1, 40 do
        local aura = C_UnitAuras.GetBuffDataByIndex("player", i)
        if aura == nil then
            break
        end
        if not isSecret(aura) and type(aura) == "table" then
            local name = aura.name
            if not isSecret(name) and type(name) == "string" then
                local lower = string.lower(name)
                if string.find(lower, "food", 1, true)
                    or string.find(lower, "eating", 1, true)
                    or string.find(lower, "refreshment", 1, true)
                then
                    sawFood = true
                elseif string.find(lower, "drink", 1, true) then
                    sawDrink = true
                end
            end
        end
    end

    if sawFood and (ts - state.lastEatAt) >= 15 then
        state.lastEatAt = ts
        ns.Sim.Feed(pet, 18, ts)
        triggerVisual("eat")
        if ns.OnPetUpdated then ns.OnPetUpdated(pet, nil) end
    elseif sawDrink and (ts - state.lastDrinkAt) >= 15 then
        state.lastDrinkAt = ts
        ns.Sim.Feed(pet, 12, ts)
        pet.energy = ns.Sim.Clamp(pet.energy + 8, 0, 100)
        triggerVisual("drink")
        if ns.OnPetUpdated then ns.OnPetUpdated(pet, nil) end
    end
end

---@param now? number
function Hooks.TriggerDungeonClear(now)
    local ts = now or ns.Store.Now()
    state.instanceCleared = true
    adjustMood(20)
    awardGrowth(40, "combat", ts)
    triggerVisual("dungeon_clear", 6.0)
    if Hooks.OnInstanceClear then
        Hooks.OnInstanceClear()
    end
end

---@param text any
---@param now? number
function Hooks.HandleTextEmote(text, now)
    if isSecret(text) or type(text) ~= "string" then
        return
    end
    local ts = now or ns.Store.Now()
    if (ts - state.lastEmoteAt) < 2 then
        return
    end
    -- Only mirror emotes performed by the player themselves.
    if not string.find(text, "^You ") then
        return
    end

    local lower = string.lower(text)
    if string.find(lower, "thank", 1, true) then
        state.lastEmoteAt = ts
        adjustMood(5)
        triggerVisual("thanks")
    elseif string.find(lower, "dance", 1, true) then
        state.lastEmoteAt = ts
        adjustMood(6)
        triggerVisual("dance")
    elseif string.find(lower, "wave", 1, true)
        or string.find(lower, "cheer", 1, true)
        or string.find(lower, "greet", 1, true)
        or string.find(lower, "bow", 1, true)
        or string.find(lower, "salute", 1, true)
    then
        state.lastEmoteAt = ts
        adjustMood(4)
        triggerVisual("wave")
    elseif string.find(lower, "pet", 1, true)
        or string.find(lower, "hug", 1, true)
        or string.find(lower, "love", 1, true)
        or string.find(lower, "cuddle", 1, true)
    then
        state.lastEmoteAt = ts
        adjustMood(8)
        triggerVisual("pet_boop")
    end
end

---@param text any
---@param now? number
function Hooks.HandleLootMessage(text, now)
    if isSecret(text) or type(text) ~= "string" then
        return
    end
    local ts = now or ns.Store.Now()
    if (ts - state.lastLootAt) < 5 then
        return
    end
    local lower = string.lower(text)
    for i = 1, #FISH_LOOT_PATTERNS do
        if string.find(lower, FISH_LOOT_PATTERNS[i], 1, true) then
            state.lastLootAt = ts
            awardGrowth(8, "fishing", ts)
            triggerVisual("fishing")
            return
        end
    end
end

---Polls lightweight movement flags (falling, swimming, mounting) out of combat.
---@param now? number
function Hooks.PollMovement(now)
    local pet = ns.Store.GetActivePet()
    if not pet then
        return
    end
    local ts = now or ns.Store.Now()

    if type(IsFalling) == "function" and IsFalling() == true then
        if (ts - state.lastFallAt) >= 4 then
            state.lastFallAt = ts
            triggerVisual("falling", 2.0)
        end
        return
    end

    if (ts - state.lastMoveAt) < 20 then
        return
    end

    if type(IsSwimming) == "function" and IsSwimming() == true then
        state.lastMoveAt = ts
        awardGrowth(3, "fishing", ts)
        triggerVisual("swimming", 3.0)
    elseif type(IsMounted) == "function" and IsMounted() == true then
        state.lastMoveAt = ts
        awardGrowth(3, "travel", ts)
    end
end

---@param event string
---@param arg1? any
---@param _arg2? any
---@param _arg3? any
---@param _arg4? any
---@param arg5? any
function Hooks.HandleEvent(event, arg1, _arg2, _arg3, _arg4, arg5)
    local now = ns.Store.Now()

    if event == "UNIT_AURA" then
        if arg1 == "player" then
            Hooks.CheckPlayerAuras(now)
        end
    elseif event == "PLAYER_DEAD" then
        adjustMood(-8)
        triggerVisual("death", 8.0)
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        local anim = ns.ShellUI and ns.ShellUI.GetAnimator() or nil
        if anim and anim:GetCurrentReactionId() == "death" then
            anim:ClearReaction()
        end
        adjustMood(6)
        triggerVisual("wave", 3.0)
    elseif event == "PLAYER_UPDATE_RESTING" then
        Hooks.UpdateInstanceAndZone()
        if type(IsResting) == "function" and IsResting() == true then
            triggerVisual("sleep", 4.0)
        end
    elseif event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_ENTERING_WORLD" then
        Hooks.UpdateInstanceAndZone()
    elseif event == "QUEST_TURNED_IN" then
        adjustMood(10)
        awardGrowth(22, "questing", now)
        triggerVisual("quest_complete")
    elseif event == "PLAYER_LEVEL_UP" then
        adjustMood(20)
        awardGrowth(45, "questing", now)
        triggerVisual("level_up")
    elseif event == "PLAYER_XP_UPDATE" then
        if arg1 == "player" and (now - state.lastXpAt) >= 15 then
            state.lastXpAt = now
            awardGrowth(4, state.inCombat and "combat" or "questing", now)
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        state.inCombat = true
    elseif event == "PLAYER_REGEN_ENABLED" then
        state.inCombat = false
    elseif event == "ENCOUNTER_START" then
        triggerVisual("boss_pull")
    elseif event == "ENCOUNTER_END" then
        local encounterID = arg1
        local success = arg5
        if success == 1 then
            if type(encounterID) == "number" and Hooks.FINAL_BOSS_ENCOUNTERS[encounterID] then
                Hooks.TriggerDungeonClear(now)
            else
                adjustMood(12)
                awardGrowth(25, "combat", now)
                triggerVisual("boss_kill")
            end
        end
    elseif event == "LFG_COMPLETION_REWARD" then
        Hooks.TriggerDungeonClear(now)
    elseif event == "CHAT_MSG_TEXT_EMOTE" then
        Hooks.HandleTextEmote(arg1, now)
    elseif event == "CHAT_MSG_TRADESKILLS" then
        if not isSecret(arg1) then
            awardGrowth(6, "questing", now)
            triggerVisual("happy", 2.5)
        end
    elseif event == "CHAT_MSG_LOOT" then
        Hooks.HandleLootMessage(arg1, now)
    end
end

local HOOK_EVENTS = {
    "UNIT_AURA",
    "PLAYER_DEAD",
    "PLAYER_ALIVE",
    "PLAYER_UNGHOST",
    "PLAYER_UPDATE_RESTING",
    "ZONE_CHANGED_NEW_AREA",
    "PLAYER_ENTERING_WORLD",
    "QUEST_TURNED_IN",
    "PLAYER_LEVEL_UP",
    "PLAYER_XP_UPDATE",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
    "ENCOUNTER_START",
    "ENCOUNTER_END",
    "LFG_COMPLETION_REWARD",
    "CHAT_MSG_TEXT_EMOTE",
    "CHAT_MSG_TRADESKILLS",
    "CHAT_MSG_LOOT",
}

function Hooks.Init()
    if state.registered then
        return
    end
    state.registered = true

    local f = CreateFrame("Frame")
    for i = 1, #HOOK_EVENTS do
        pcall(f.RegisterEvent, f, HOOK_EVENTS[i])
    end
    f:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, a5)
        Hooks.HandleEvent(event, a1, a2, a3, a4, a5)
    end)

    Hooks.UpdateInstanceAndZone()

    if not state.moveTicker and C_Timer and C_Timer.NewTicker then
        state.moveTicker = C_Timer.NewTicker(1.5, function()
            Hooks.PollMovement()
        end)
    end
end

function Hooks.ResetStateForTest()
    state.inInstance = false
    state.instanceCleared = false
    state.inCombat = false
    state.lastEatAt = 0
    state.lastDrinkAt = 0
    state.lastXpAt = 0
    state.lastMoveAt = 0
    state.lastFallAt = 0
    state.lastEmoteAt = 0
    state.lastLootAt = 0
    state.registered = false
    state.moveTicker = nil
end
