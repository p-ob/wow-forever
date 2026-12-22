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

---Writes milestone, grumpy, and mood transition entries from a tick result to the pet journal
---without triggering chat prints, animations, or sounds (safe to call on logout too).
---@param pet? AzerotchiPet
---@param result? AzerotchiTickResult
---@param now? number
function ns.RecordTickJournal(pet, result, now)
    if not pet or not result or not ns.Store or not ns.Store.AddLog then
        return
    end
    local ts = now or ns.Store.Now()
    if result.hatched then
        local info = ns.Species.Get(pet.species)
        local label = (info and info.name) or tostring(pet.species)
        local hatchReason = pet.hatchedFromMystery
            and "Hatched from a Mystery Egg"
            or "Reached 1,500 growth XP"
        ns.Store.AddLog(pet, "milestone", "Hatched into a baby " .. label .. "!", hatchReason, ts)
    elseif result.evolved then
        local info = ns.Species.Get(pet.species)
        local label = (info and info.name) or tostring(pet.species)
        ns.Store.AddLog(pet, "milestone", "Evolved into an adult " .. label .. "!", "Reached 15,000 growth XP", ts)
    end

    if result.becameGrumpy then
        ns.Store.AddLog(pet, "mood", "Became grumpy", result.grumpyReason or "Needs attention", ts)
    elseif result.recoveredGrumpy then
        ns.Store.AddLog(pet, "mood", "Cheered up!", "Recovered from being grumpy", ts)
    elseif result.moodChanged and pet.stage ~= "egg" then
        if result.toMood == "happy" then
            ns.Store.AddLog(pet, "mood", "Feeling happy", "Well-fed, rested, and cheerful", ts, 300)
        elseif result.toMood == "hungry" then
            ns.Store.AddLog(pet, "mood", "Getting hungry", "Fullness dropped below 35%", ts, 300)
        elseif result.toMood == "sleepy" then
            ns.Store.AddLog(pet, "mood", "Getting sleepy", "Energy dropped below 25%", ts, 300)
        end
    end
end

---Records a mood or grumpy transition produced outside of Sim.TickPet (e.g. care or direct mood rewards).
---@param pet? AzerotchiPet
---@param fromMood? AzerotchiMoodState
---@param wasGrumpy? boolean
---@param now? number
function ns.RecordMoodTransition(pet, fromMood, wasGrumpy, now)
    if not pet or not ns.Sim then
        return
    end
    local toMood = ns.Sim.GetMoodState(pet)
    local isGrumpy = pet.isGrumpy == true
    local becameGrumpy = (not wasGrumpy) and isGrumpy
    local recoveredGrumpy = (wasGrumpy == true) and (not isGrumpy)
    local grumpyReason = nil
    if becameGrumpy then
        local lowFullness = pet.fullness <= ns.Sim.GRUMPY_ENTER_THRESHOLD
        local lowMood = pet.mood <= ns.Sim.GRUMPY_ENTER_THRESHOLD
        if lowFullness and lowMood then
            grumpyReason = "Fullness and Mood dropped low"
        elseif lowFullness then
            grumpyReason = "Fullness dropped low"
        else
            grumpyReason = "Mood dropped low"
        end
    end
    if becameGrumpy or recoveredGrumpy or (fromMood ~= nil and fromMood ~= toMood) then
        ns.RecordTickJournal(pet, {
            elapsed = 0,
            cappedElapsed = 0,
            hatched = false,
            evolved = false,
            fromStage = pet.stage,
            toStage = pet.stage,
            species = pet.species,
            becameGrumpy = becameGrumpy,
            recoveredGrumpy = recoveredGrumpy,
            grumpyReason = grumpyReason,
            fromMood = fromMood,
            toMood = toMood,
            moodChanged = (fromMood ~= nil and fromMood ~= toMood),
        }, now)
    end
end

---Shared manual care handler used by Shell buttons, /tchi care commands, and RoamUI boops
---so every entry point shares spam protection, debouncing, Annoyed handling, and journal logging.
---@param pet? AzerotchiPet
---@param action "feed"|"pet"|"nap"
---@param now? number
---@param monoNow? number
---@return AzerotchiCareResult?
function ns.PerformCareAction(pet, action, now, monoNow)
    if not pet or not ns.Sim then
        return nil
    end
    local ts = now or ns.Store.Now()
    local fromMood = ns.Sim.GetMoodState(pet)
    local wasGrumpy = pet.isGrumpy == true

    local res = ns.Sim.TryCare(pet, action, ts, monoNow)
    if res.ok then
        if ns.Events then
            ns.Events.Emit("OnCare", pet, action, ts)
        end
        ns.RecordMoodTransition(pet, fromMood, wasGrumpy, ts)
    elseif res.justAnnoyed then
        if ns.Events then
            ns.Events.Emit("OnAnnoyed", pet, res.annoyedReason or "Too many pokes", ts)
            if res.playVisual then
                ns.Events.Emit("OnReaction", "annoyed", 4.0, { manual = true, now = ts })
            elseif res.deferVisualSec and C_Timer and C_Timer.After then
                local targetPet = pet
                C_Timer.After(res.deferVisualSec, function()
                    local active = ns.Store.GetActivePet()
                    if active and active.id == targetPet.id and ns.Sim.IsAnnoyed(active) then
                        ns.Events.Emit("OnReaction", "annoyed", 4.0, { manual = true })
                    end
                end)
            end
        end
    elseif res.reason == "annoyed" and res.playVisual then
        if ns.Events then
            ns.Events.Emit("OnReaction", "annoyed", 3.0, { manual = true, now = ts })
        end
    elseif res.reason == "stuffed" then
        if ns.Events then
            ns.Events.Emit("OnCareBlocked", pet, action, "stuffed", ts)
        end
    end

    return res
end

---@param pet? AzerotchiPet
---@param result? AzerotchiTickResult
function ns.OnPetUpdated(pet, result)
    local didHatch = false
    local didEvolve = false
    if pet and result then
        ns.RecordTickJournal(pet, result)
        if result.hatched then
            didHatch = true
            local info = ns.Species.Get(pet.species)
            local label = (info and info.name) or tostring(pet.species)
            ns.Print(pet.name .. " hatched into a baby " .. label .. "!")
        elseif result.evolved then
            didEvolve = true
            local info = ns.Species.Get(pet.species)
            local label = (info and info.name) or tostring(pet.species)
            ns.Print(pet.name .. " grew into an adult " .. label .. "!")
        end
        if result.becameGrumpy then
            ns.Print(pet.name .. " is grumpy — time for a snack or a pet.")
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
        if pet and ns.Events then
            local ts = ns.Store.Now()
            local wasToasty = (result and result.hatchedWhileToasty == true)
            ns.Events.Emit("OnPetHatched", pet, wasToasty, ts)
        end
    elseif didEvolve then
        if ns.ShellUI then ns.ShellUI.TriggerReaction("evolve") end
        if ns.RoamUI then ns.RoamUI.TriggerReaction("evolve") end
        if ns.Sound then ns.Sound.PlayReaction("evolve", { milestone = true }) end
        if pet and ns.Events then ns.Events.Emit("OnPetEvolved", pet, ns.Store.Now()) end
    elseif pet and result and result.becameGrumpy then
        if ns.Sound then ns.Sound.PlayReaction("grumpy") end
    end
    if pet and ns.Milestones and ns.Milestones.EvaluateAll then
        ns.Milestones.EvaluateAll(pet)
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
        if ns.Store and ns.Store.TouchLastSeen then
            ns.Store.TouchLastSeen()
        end
        local pet = ns.Store.GetActivePet()
        if not pet then
            return
        end
        local result = ns.Store.TickActivePet()
        ns.OnPetUpdated(pet, result)
    end)
end

local subscribersRegistered = false

---Wires cohesive UI, Audio, and Pet Journal subscribers to the internal Pub/Sub event bus.
local function registerEventSubscribers()
    if subscribersRegistered or not ns.Events then
        return
    end
    subscribersRegistered = true
    local E = ns.Events

    -- 1. Visual & Audio subscribers (ShellUI, RoamUI, Sound)
    E.On("OnReaction", function(reactionId, durationOverride, soundOpts)
        -- Allow manual care (including Nap/sleep) to temporarily override workshops (prio 15) without bypassing combat (24) or death (50).
        local priorityOverride = nil
        if soundOpts and soundOpts.manual and reactionId == "sleep" then
            priorityOverride = 20
        end
        if ns.ShellUI then
            ns.ShellUI.TriggerReaction(reactionId, durationOverride, priorityOverride)
        end
        if ns.RoamUI then
            ns.RoamUI.TriggerReaction(reactionId, durationOverride, priorityOverride)
        end
        if ns.Sound and not (soundOpts and soundOpts.silent) then
            ns.Sound.PlayReaction(reactionId, soundOpts)
        end
    end)

    E.On("OnClearReaction", function(expectedReaction, persistentOnly)
        local anim = ns.ShellUI and ns.ShellUI.GetAnimator() or nil
        if anim and anim:GetCurrentReactionId() == expectedReaction then
            if (not persistentOnly) or (anim.reactionRemaining == 0) then
                anim:ClearReaction()
            end
        end
        if ns.RoamUI then
            ns.RoamUI.ClearReactionIf(expectedReaction, persistentOnly)
        end
    end)

    E.On("OnCombatStart", function(ts)
        if ns.RoamUI then
            ns.RoamUI.OnCombatStart(ts)
        end
        if ns.ShellUI and ns.ShellUI.OnCombatStart then
            ns.ShellUI.OnCombatStart()
        end
    end)

    E.On("OnCombatEnd", function(ts)
        if ns.RoamUI then
            ns.RoamUI.OnCombatEnd(ts)
        end
        if ns.ShellUI and ns.ShellUI.OnCombatEnd then
            ns.ShellUI.OnCombatEnd()
        end
    end)

    -- 2. Pet Journal subscribers (all world, health, care, and milestone entries in one place)
    E.On("OnEating", function(pet, ts)
        ns.Store.AddLog(pet, "world", "Shared a meal with you", "Eating together", ts, 600)
    end)

    E.On("OnDrinking", function(pet, ts)
        ns.Store.AddLog(pet, "world", "Shared a drink with you", "Drinking together", ts, 600)
    end)

    E.On("OnCampfireWarmEgg", function(pet, ts)
        ns.Store.AddLog(pet, "world", "Warmed up by a campfire", "Toasty Egg: 2x hatch speed for 20 min", ts, 60)
    end)

    E.On("OnCampfire", function(pet, ts)
        ns.Store.AddLog(pet, "world", "Rested by a campfire", "Cozy Fire warmth", ts, 600)
    end)

    E.On("OnSickChanged", function(pet, isSick, dispelType, ts)
        if isSick then
            ns.Store.AddLog(pet, "mood", "Feeling sick", "Caught a " .. (dispelType or "harmful") .. " debuff", ts)
        else
            ns.Store.AddLog(pet, "mood", "Recovered from sickness", "Debuff cleared", ts)
        end
    end)

    E.On("OnDeath", function(pet, ts)
        ns.Store.AddLog(pet, "mood", "Got frightened!", "You fell in battle", ts, 30)
    end)

    E.On("OnResurrect", function(pet, ts)
        ns.Store.AddLog(pet, "mood", "Relieved!", "You resurrected", ts, 30)
    end)

    E.On("OnFlightStart", function(pet, ts)
        ns.Store.AddLog(pet, "world", "Took a flight path", "Soaring through the skies", ts, 300)
    end)

    E.On("OnTransportZone", function(pet, loc, ts)
        ns.Store.AddLog(pet, "world", "Explored " .. loc, "Scenic detour", ts, 300)
    end)

    E.On("OnCrafting", function(pet, profLabel, reason, ts)
        ns.Store.AddLog(pet, "world", "Helped with " .. (profLabel or "Crafting"), reason or "Workshop session", ts, 600)
    end)

    E.On("OnGathering", function(pet, gatherLabel, reason, ts)
        ns.Store.AddLog(pet, "world", "Helped gather (" .. (gatherLabel or "Gathering") .. ")", reason or "Gathered resources", ts, 600)
    end)

    E.On("OnBackdropDiscovered", function(pet, backdropId, info, ts)
        local label = (info and info.name) or tostring(backdropId)
        if pet then
            ns.Print(pet.name .. " discovered the " .. label .. " backdrop!")
            ns.Store.AddLog(pet, "milestone", "Discovered " .. label .. " scenery", "New travel backdrop unlocked", ts)
        end
        if ns.BackdropUI and ns.BackdropUI.IsShown() then
            ns.BackdropUI.Refresh()
        end
    end)

    E.On("OnLevelUp", function(pet, level, ts)
        local reason = level and ("Reached Level " .. tostring(level)) or "Ding!"
        ns.Store.AddLog(pet, "milestone", "Celebrated your level up!", reason, ts)
    end)

    E.On("OnBossKill", function(pet, bossName, ts)
        local reason = bossName and ("Defeated " .. bossName) or "Defeated a boss"
        ns.Store.AddLog(pet, "milestone", "Cheered a boss victory!", reason, ts)
    end)

    E.On("OnDungeonClear", function(pet, instReason, ts)
        if pet then
            ns.Store.AddLog(pet, "milestone", "Cheered a dungeon clear!", instReason or "Completed a dungeon", ts)
        end
        if ns.RoamUI then
            ns.RoamUI.OnInstanceClear(ts)
        end
    end)

    E.On("OnCare", function(pet, action, ts)
        if action == "feed" then
            ns.Store.AddLog(pet, "care", "Enjoyed a snack", "Manual care", ts, 600)
        elseif action == "pet" then
            ns.Store.AddLog(pet, "care", "Loved a quick boop", "Manual care", ts, 600)
        elseif action == "nap" then
            ns.Store.AddLog(pet, "care", "Took a nap", "Manual care", ts, 600)
        end
    end)

    E.On("OnAnnoyed", function(pet, reason, ts)
        ns.Store.AddLog(pet, "mood", "Got annoyed", reason or "Too many pokes", ts, 60)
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
        registerEventSubscribers()
        if ns.Milestones and ns.Milestones.RegisterSubscribers then
            ns.Milestones.RegisterSubscribers()
        end
        ns.Store.Init()
        ns.Commands.Register()
    elseif event == "PLAYER_LOGIN" then
        if ns.ShellUI then ns.ShellUI.Init() end
        if ns.MinimapButton then ns.MinimapButton.Init() end
        if ns.RoamUI then ns.RoamUI.Init() end
        if ns.AdoptionUI then ns.AdoptionUI.Init() end
        if ns.WelcomeUI then ns.WelcomeUI.Init() end
        if ns.MenagerieUI then ns.MenagerieUI.Init() end
        if ns.HubUI then ns.HubUI.Init() end
        if ns.JournalUI then ns.JournalUI.Init() end
        if ns.BackdropUI then ns.BackdropUI.Init() end
        if ns.WardrobeUI then ns.WardrobeUI.Init() end
        if ns.MilestonesUI then ns.MilestonesUI.Init() end
        if ns.SettingsUI then ns.SettingsUI.Init() end
        if ns.Hooks then ns.Hooks.Init() end

        local loginNow = ns.Store.Now()
        local shouldPowerOn = ns.Store.WasAwayForPowerOn and ns.Store.WasAwayForPowerOn(loginNow) or false
        if ns.Store.TouchLastSeen then
            ns.Store.TouchLastSeen(loginNow)
        end

        local pet = ns.Store.ActivateSessionPet(loginNow)
        if pet then
            local result = ns.Store.TickActivePet(loginNow)
            ns.OnPetUpdated(pet, result)
            if ns.Hooks and ns.Hooks.SyncPersistentReaction then
                ns.Hooks.SyncPersistentReaction()
            end
            if ns.Assets and ns.Assets.GetActiveHoliday then
                local visualHolidayId = ns.Assets.GetActiveHoliday()
                local hDef = visualHolidayId and ns.Assets.GetHolidayDef(visualHolidayId) or nil
                if hDef and hDef.soundCue and ns.Sound then
                    ns.Sound.Play(hDef.soundCue)
                end
                local calendarHolidayId = ns.Assets.GetActiveHoliday(nil, "auto")
                if calendarHolidayId and ns.Events then
                    ns.Events.Emit("OnHolidayActive", pet, calendarHolidayId, loginNow)
                end
            end
            if ns.Milestones and ns.Milestones.EvaluateAll then
                ns.Milestones.EvaluateAll(pet)
            end
            if ns.ShellUI then ns.ShellUI.Show() end
            local persistent = ns.Hooks and ns.Hooks.GetPersistentReaction and ns.Hooks.GetPersistentReaction() or nil
            local inCombat = ns.Hooks and ns.Hooks.IsInCombat and ns.Hooks.IsInCombat() or false
            if shouldPowerOn and not inCombat and persistent ~= "death" and ns.ShellUI and ns.ShellUI.PlayPowerOnSequence then
                ns.ShellUI.PlayPowerOnSequence()
            end
        else
            if not ns.Store.GetSettings().welcomeSeen and ns.WelcomeUI then
                if ns.ShellUI then ns.ShellUI.Hide() end
                ns.WelcomeUI.Show()
            else
                if ns.ShellUI then ns.ShellUI.Show() end
            end
        end
        startTicker()
    elseif event == "PLAYER_LOGOUT" then
        if ns.Store and ns.Store.TouchLastSeen then
            ns.Store.TouchLastSeen()
        end
        local pet = ns.Store.GetActivePet()
        local result = ns.Store.TickActivePet()
        if pet and result then
            ns.RecordTickJournal(pet, result)
        end
    end
end)
