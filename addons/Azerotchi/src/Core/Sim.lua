---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiSimModule
---@diagnostic disable-next-line: missing-fields
local Sim = {}
ns.Sim = Sim

-- Growth thresholds (Egg -> Baby -> Adult) — true Classic/Forever 1-60 journey pacing
-- (~3,000 XP ≈ Level 1 -> ~10-12 leaving starter zone; ~30,000 XP ≈ Level 45-55 Adult)
Sim.STAGE_BABY_XP = 3000
Sim.STAGE_ADULT_XP = 30000

-- Campfire egg incubation buff (#268), Baby/Adult Campfire Rested buff (#378),
-- and Racial Affinity passive Growth XP bonus (#492).
Sim.INCUBATION_DURATION_SECONDS = 20 * 60
Sim.INCUBATION_XP_MULTIPLIER = 2.0
Sim.CAMPFIRE_RESTED_DURATION_SECONDS = 20 * 60
Sim.CAMPFIRE_RESTED_XP_MULTIPLIER = 2.0
Sim.CAMPFIRE_RESTED_DECAY_SCALE = 0.5
Sim.RACIAL_AFFINITY_XP_MULTIPLIER = 1.2

-- Gentle offline cap: 6 hours max simulated decay so breaks never punish the player.
Sim.MAX_OFFLINE_SECONDS = 6 * 3600

-- Cozy grumpy thresholds (pets never die; hysteresis avoids flapping).
Sim.GRUMPY_ENTER_THRESHOLD = 25
Sim.GRUMPY_EXIT_THRESHOLD = 40

-- Gentle decay rates per hour (at 6h cap: fullness -24, energy -18, mood -21).
local FULLNESS_DECAY_PER_HOUR = 4.0
local ENERGY_DECAY_PER_HOUR = 3.0
local MOOD_DECAY_PER_HOUR = 3.5
local RESTING_ENERGY_REGEN_PER_HOUR = 24.0
local PASSIVE_GROWTH_XP_PER_HOUR = 15.0

-- Light care interaction cooldowns for growth XP (seconds).
Sim.PET_COOLDOWN_SECONDS = 30
Sim.FEED_COOLDOWN_SECONDS = 60

-- Spam protection, care debouncing, and temporary Annoyed state (#275).
Sim.CARE_DEBOUNCE_SECONDS = 1.5
Sim.FEED_ACTION_COOLDOWN_SECONDS = 15
Sim.FULL_STUFFED_THRESHOLD = 95
Sim.ANNOYED_WINDOW_SECONDS = 12
Sim.ANNOYED_POKE_THRESHOLD = 4
Sim.ANNOYED_DURATION_SECONDS = 20

-- Ephemeral in-memory spam trackers per pet ID (not persisted in SavedVariables).
---@type table<string, number[]>
local pokeTimestampsByPet = {}
---@type table<string, number>
local lastCareVisualByPet = {}
---@type table<string, number>
local careAnimUntilByPet = {}

local CARE_VISUAL_DURATIONS = {
    feed = 3.5,
    pet = 3.0,
    nap = 3.5,
    annoyed = 4.0,
}

---@param monoNow? number
---@param fallbackNow number
---@return number
local function getCareClock(monoNow, fallbackNow)
    if type(monoNow) == "number" then
        return monoNow
    end
    if type(GetTime) == "function" then
        return GetTime()
    end
    return fallbackNow
end

function Sim.ResetSpamStateForTest()
    pokeTimestampsByPet = {}
    lastCareVisualByPet = {}
    careAnimUntilByPet = {}
end

---@param value number
---@param minVal number
---@param maxVal number
---@return number
function Sim.Clamp(value, minVal, maxVal)
    if value < minVal then
        return minVal
    end
    if value > maxVal then
        return maxVal
    end
    return value
end

---@param pet AzerotchiPet
---@return boolean becameGrumpy
---@return boolean recoveredGrumpy
---@return string? grumpyReason
local function updateGrumpyState(pet)
    local wasGrumpy = pet.isGrumpy == true
    local grumpyReason = nil
    if wasGrumpy then
        if pet.fullness >= Sim.GRUMPY_EXIT_THRESHOLD and pet.mood >= Sim.GRUMPY_EXIT_THRESHOLD then
            pet.isGrumpy = false
        end
    else
        local lowFullness = pet.fullness <= Sim.GRUMPY_ENTER_THRESHOLD
        local lowMood = pet.mood <= Sim.GRUMPY_ENTER_THRESHOLD
        if lowFullness or lowMood then
            pet.isGrumpy = true
            if lowFullness and lowMood then
                grumpyReason = "Fullness and Mood dropped low"
            elseif lowFullness then
                grumpyReason = "Fullness dropped low"
            else
                grumpyReason = "Mood dropped low"
            end
        end
    end
    local becameGrumpy = (not wasGrumpy) and pet.isGrumpy
    local recoveredGrumpy = wasGrumpy and (not pet.isGrumpy)
    return becameGrumpy, recoveredGrumpy, grumpyReason
end

---@param pet AzerotchiPet
---@param now number
---@return boolean hatched
---@return boolean evolved
---@return boolean hatchedWhileToasty
local function evaluateStage(pet, now)
    local hatched = false
    local evolved = false
    local hatchedWhileToasty = false

    if pet.stage == "egg" and pet.growthXP >= Sim.STAGE_BABY_XP then
        hatchedWhileToasty = (type(pet.warmedUntil) == "number" and pet.warmedUntil > now)
        if pet.species == "mystery" then
            pet.species = ns.Species.ResolveMystery()
        end
        pet.stage = "baby"
        pet.hatchedAt = now
        pet.warmedUntil = nil
        hatched = true
    end

    if pet.stage == "baby" and pet.growthXP >= Sim.STAGE_ADULT_XP then
        pet.stage = "adult"
        pet.adultAt = now
        evolved = true
    end

    return hatched, evolved, hatchedWhileToasty
end

---@param opts { id: string, name?: string, species?: AzerotchiEggChoice, now?: number }
---@return AzerotchiPet
function Sim.CreatePet(opts)
    local now = opts.now or 0
    ---@type AzerotchiEggChoice
    local species = opts.species or "mystery"
    if species ~= "mystery" and not ns.Species.IsValid(species) then
        species = "mystery"
    end

    local defaultName = "Mystery Egg"
    if species ~= "mystery" then
        local info = ns.Species.Get(species)
        defaultName = (info and info.name) or "Pip"
    end

    local cleanName = opts.name
    if type(cleanName) ~= "string" or cleanName == "" then
        cleanName = defaultName
    end

    ---@type AzerotchiPet
    return {
        id = opts.id,
        name = cleanName,
        species = species,
        hatchedFromMystery = (species == "mystery"),
        stage = "egg",
        growthXP = 0,
        fullness = 100,
        energy = 100,
        mood = 100,
        isGrumpy = false,
        paused = false,
        createdAt = now,
        lastTickAt = now,
        lastPetAt = 0,
        lastFeedAt = 0,
        warmedUntil = nil,
        hatchedAt = nil,
        adultAt = nil,
        log = {},
    }
end

---@param pet AzerotchiPet
---@param now? number
---@return boolean
function Sim.IsIncubating(pet, now)
    if not pet or pet.stage ~= "egg" or type(pet.warmedUntil) ~= "number" then
        return false
    end
    local ts = now or pet.lastTickAt or 0
    return ts < pet.warmedUntil
end

---@param pet AzerotchiPet
---@param now? number
---@return number remainingSeconds
function Sim.GetIncubationRemaining(pet, now)
    if not Sim.IsIncubating(pet, now) then
        return 0
    end
    local ts = now or pet.lastTickAt or 0
    return math.max(0, (pet.warmedUntil or 0) - ts)
end

---Warms an unhatched egg by a campfire, granting/refreshing the timed incubation buff.
---@param pet AzerotchiPet
---@param now? number
---@param durationSec? number
---@return boolean wasAlreadyWarmed
function Sim.WarmEgg(pet, now, durationSec)
    if not pet or pet.stage ~= "egg" then
        return false
    end
    local ts = now or pet.lastTickAt or 0
    local wasWarmed = Sim.IsIncubating(pet, ts)
    local dur = durationSec or Sim.INCUBATION_DURATION_SECONDS
    pet.warmedUntil = math.max(pet.warmedUntil or 0, ts + dur)
    return wasWarmed
end

---@param pet? AzerotchiPet
---@param now? number
---@return boolean
function Sim.IsCampfireRested(pet, now)
    if not pet or pet.stage == "egg" or type(pet.campfireRestedUntil) ~= "number" then
        return false
    end
    local ts = now or pet.lastTickAt or 0
    return ts < pet.campfireRestedUntil
end

---@param pet? AzerotchiPet
---@param now? number
---@return number remainingSeconds
function Sim.GetCampfireRestedRemaining(pet, now)
    if not pet or not Sim.IsCampfireRested(pet, now) then
        return 0
    end
    local ts = now or pet.lastTickAt or 0
    return math.max(0, (pet.campfireRestedUntil or 0) - ts)
end

---Grants or refreshes the Campfire Rested buff for a hatched (Baby/Adult) companion (#378).
---@param pet? AzerotchiPet
---@param now? number
---@param durationSec? number
---@return boolean wasAlreadyRested
function Sim.GrantCampfireRested(pet, now, durationSec)
    if not pet or pet.stage == "egg" then
        return false
    end
    local ts = now or pet.lastTickAt or 0
    local wasRested = Sim.IsCampfireRested(pet, ts)
    local dur = durationSec or Sim.CAMPFIRE_RESTED_DURATION_SECONDS
    pet.campfireRestedUntil = math.max(pet.campfireRestedUntil or 0, ts + dur)
    return wasRested
end

---Clears active temporary buffs on a companion (e.g. on player death), leaving care cooldowns & negative states intact.
---@param pet? AzerotchiPet
---@param _now? number
---@return boolean clearedAny
function Sim.ClearTemporaryBuffs(pet, _now)
    if type(pet) ~= "table" then
        return false
    end
    local cleared = false
    if pet.warmedUntil ~= nil then
        pet.warmedUntil = nil
        cleared = true
    end
    if pet.campfireRestedUntil ~= nil then
        pet.campfireRestedUntil = nil
        cleared = true
    end
    return cleared
end

---Resolves the active character's racial affinity species dynamically from WoW unit APIs
---(or explicit `raceFile`/`faction` overrides in tests), guarded against 12.0 secret values (#492).
---@param raceFile? string
---@param faction? string
---@return AzerotchiSpeciesId
function Sim.GetPlayerAffinity(raceFile, faction)
    local rf = raceFile
    if rf == nil and type(UnitRace) == "function" then
        if POBCore and POBCore.Safe and POBCore.Safe.TryCall then
            local okR, _, safeR = POBCore.Safe.TryCall(UnitRace, "player")
            if okR and type(safeR) == "string" and safeR ~= "" then
                rf = safeR
            end
        else
            local _, rawRace = UnitRace("player")
            if type(rawRace) == "string" and rawRace ~= "" then
                rf = rawRace
            end
        end
    end
    local fac = faction
    if fac == nil and type(UnitFactionGroup) == "function" then
        if POBCore and POBCore.Safe and POBCore.Safe.TryString then
            fac = POBCore.Safe.TryString(UnitFactionGroup, "player")
        else
            local rawFac = UnitFactionGroup("player")
            if type(rawFac) == "string" and rawFac ~= "" then
                fac = rawFac
            end
        end
    end
    return ns.Species.GetAffinity(rf, fac)
end

---Returns true when a companion's species matches the active character's racial affinity (#492).
---Unhatched Mystery Eggs do not qualify until they hatch into a matching species.
---@param pet? AzerotchiPet
---@param raceFile? string
---@param faction? string
---@return boolean
function Sim.HasRacialAffinity(pet, raceFile, faction)
    if type(pet) ~= "table" or type(pet.species) ~= "string" or pet.species == "" or pet.species == "mystery" then
        return false
    end
    return pet.species == Sim.GetPlayerAffinity(raceFile, faction)
end

---Returns the combined Growth XP multiplier for a companion: Campfire Incubation / Campfire Rested (2.0x)
---multiplied by Racial Affinity (1.2x -> 2.4x when stacked) (#492).
---@param pet? AzerotchiPet
---@param now? number
---@param raceFile? string
---@param faction? string
---@return number
function Sim.GetGrowthXPMultiplier(pet, now, raceFile, faction)
    if type(pet) ~= "table" then
        return 1.0
    end
    local ts = now or pet.lastTickAt or 0
    local campfireMult = Sim.IsIncubating(pet, ts) and Sim.INCUBATION_XP_MULTIPLIER
        or (Sim.IsCampfireRested(pet, ts) and Sim.CAMPFIRE_RESTED_XP_MULTIPLIER or 1.0)
    local affinityMult = Sim.HasRacialAffinity(pet, raceFile, faction) and Sim.RACIAL_AFFINITY_XP_MULTIPLIER or 1.0
    return campfireMult * affinityMult
end

---@param pet AzerotchiPet
---@param now number
---@param opts? { faction?: string, resting?: boolean }
---@return AzerotchiTickResult
function Sim.TickPet(pet, now, opts)
    local fromStage = pet.stage
    local fromMood = Sim.GetMoodState(pet)
    local lastTick = pet.lastTickAt or now
    local elapsed = now - lastTick
    if elapsed < 0 then
        elapsed = 0
    end

    local cappedElapsed = elapsed
    if cappedElapsed > Sim.MAX_OFFLINE_SECONDS then
        cappedElapsed = Sim.MAX_OFFLINE_SECONDS
    end

    local hours = cappedElapsed / 3600
    local resting = opts and opts.resting == true
    local faction = opts and opts.faction or nil

    if hours > 0 then
        -- Unhatched eggs do not decay needs or go grumpy; care begins once hatched.
        -- Hatched companions with Campfire Rested decay needs more slowly during the buffed window (#378).
        local decayScale = (pet.stage == "egg") and 0.0 or 1.0
        local restedSec = 0
        if pet.stage ~= "egg" and type(pet.campfireRestedUntil) == "number" and pet.campfireRestedUntil > lastTick then
            restedSec = math.max(0, math.min(lastTick + cappedElapsed, pet.campfireRestedUntil) - lastTick)
        end
        local effectiveDecayHours = hours - ((restedSec / 3600) * (1.0 - Sim.CAMPFIRE_RESTED_DECAY_SCALE))
        pet.fullness = Sim.Clamp(pet.fullness - (FULLNESS_DECAY_PER_HOUR * decayScale * effectiveDecayHours), 0, 100)
        pet.mood = Sim.Clamp(pet.mood - (MOOD_DECAY_PER_HOUR * decayScale * effectiveDecayHours), 0, 100)

        if resting then
            pet.energy = Sim.Clamp(pet.energy + (RESTING_ENERGY_REGEN_PER_HOUR * hours), 0, 100)
        else
            pet.energy = Sim.Clamp(pet.energy - (ENERGY_DECAY_PER_HOUR * decayScale * effectiveDecayHours), 0, 100)
        end

        -- Gentle passive growth while actively adventuring (scaled down if grumpy, boosted by Toasty Egg / Campfire Rested and Racial Affinity).
        local growthScale = pet.isGrumpy and 0.5 or 1.0
        local affinityMult = Sim.HasRacialAffinity(pet, nil, faction) and Sim.RACIAL_AFFINITY_XP_MULTIPLIER or 1.0
        local baseRatePerSec = (PASSIVE_GROWTH_XP_PER_HOUR * growthScale * affinityMult) / 3600
        local effectiveHours = hours
        if pet.stage == "egg" and type(pet.warmedUntil) == "number" and pet.warmedUntil > lastTick then
            local incubatedSec = math.max(0, math.min(lastTick + cappedElapsed, pet.warmedUntil) - lastTick)
            local boostedRatePerSec = baseRatePerSec * Sim.INCUBATION_XP_MULTIPLIER
            if boostedRatePerSec > 0 then
                local xpToHatch = math.max(0, Sim.STAGE_BABY_XP - pet.growthXP)
                local secToHatch = xpToHatch / boostedRatePerSec
                if incubatedSec > secToHatch then
                    incubatedSec = secToHatch
                end
            end
            local bonusHours = (incubatedSec / 3600) * (Sim.INCUBATION_XP_MULTIPLIER - 1.0)
            effectiveHours = hours + bonusHours
        elseif restedSec > 0 then
            local bonusHours = (restedSec / 3600) * (Sim.CAMPFIRE_RESTED_XP_MULTIPLIER - 1.0)
            effectiveHours = hours + bonusHours
        end
        pet.growthXP = pet.growthXP + (PASSIVE_GROWTH_XP_PER_HOUR * growthScale * affinityMult * effectiveHours)
    end

    if type(pet.warmedUntil) == "number" and now >= pet.warmedUntil then
        pet.warmedUntil = nil
    end
    if type(pet.campfireRestedUntil) == "number" and now >= pet.campfireRestedUntil then
        pet.campfireRestedUntil = nil
    end
    if type(pet.annoyedUntil) == "number" and now >= pet.annoyedUntil then
        pet.annoyedUntil = nil
    end

    pet.lastTickAt = now
    local becameGrumpy, recoveredGrumpy, grumpyReason = updateGrumpyState(pet)
    local hatched, evolved, hatchedWhileToasty = evaluateStage(pet, now)
    local toMood = Sim.GetMoodState(pet)

    ---@type AzerotchiTickResult
    return {
        elapsed = elapsed,
        cappedElapsed = cappedElapsed,
        hatched = hatched,
        hatchedWhileToasty = hatchedWhileToasty,
        evolved = evolved,
        fromStage = fromStage,
        toStage = pet.stage,
        species = pet.species,
        becameGrumpy = becameGrumpy,
        recoveredGrumpy = recoveredGrumpy,
        grumpyReason = grumpyReason,
        fromMood = fromMood,
        toMood = toMood,
        moodChanged = (fromMood ~= toMood),
    }
end

---@param pet? AzerotchiPet
---@param now? number
---@return boolean
function Sim.IsAnnoyed(pet, now)
    if not pet or pet.stage == "egg" or type(pet.annoyedUntil) ~= "number" then
        return false
    end
    local ts = now or pet.lastTickAt or 0
    return ts < pet.annoyedUntil
end

---@param pet? AzerotchiPet
---@param now? number
---@return number
function Sim.GetAnnoyedRemaining(pet, now)
    if not Sim.IsAnnoyed(pet, now) then
        return 0
    end
    local ts = now or (pet and pet.lastTickAt) or 0
    return math.max(0, (pet and pet.annoyedUntil or 0) - ts)
end

---@param pet? AzerotchiPet
---@return boolean
function Sim.IsStuffed(pet)
    if not pet or pet.stage == "egg" then
        return false
    end
    return (pet.fullness or 0) >= Sim.FULL_STUFFED_THRESHOLD
end

---@param pet? AzerotchiPet
---@param now? number
---@return number
function Sim.GetFeedActionCooldown(pet, now)
    if not pet or pet.stage == "egg" or type(pet.lastManualFeedAt) ~= "number" then
        return 0
    end
    local ts = now or pet.lastTickAt or 0
    local elapsed = ts - pet.lastManualFeedAt
    if elapsed < 0 then
        return 0
    end
    return math.max(0, Sim.FEED_ACTION_COOLDOWN_SECONDS - elapsed)
end

---@param pet AzerotchiPet
---@param ts number
---@param annoyedReason string
---@return boolean justAnnoyed
local function recordSpamPoke(pet, ts, annoyedReason)
    local id = pet.id or "default"
    local list = pokeTimestampsByPet[id]
    if not list then
        list = {}
        pokeTimestampsByPet[id] = list
    end
    local cutoff = ts - Sim.ANNOYED_WINDOW_SECONDS
    local kept = {}
    for i = 1, #list do
        if list[i] >= cutoff and list[i] <= ts then
            kept[#kept + 1] = list[i]
        end
    end
    kept[#kept + 1] = ts
    pokeTimestampsByPet[id] = kept

    if #kept >= Sim.ANNOYED_POKE_THRESHOLD then
        local wasAnnoyed = Sim.IsAnnoyed(pet, ts)
        pet.annoyedUntil = ts + Sim.ANNOYED_DURATION_SECONDS
        if not wasAnnoyed then
            -- Tiny playful mood dip (never harsh; grumpy hysteresis stays cozy).
            pet.mood = Sim.Clamp(pet.mood - 3, 0, 100)
            return true
        end
    end
    return false
end

---Executes a manual care action with spam protection, sub-second debouncing, feeding
---cooldown/fullness guard, reaction-cycle coalescing, and the temporary Annoyed state (#275).
---@param pet AzerotchiPet
---@param action "feed"|"pet"|"nap"
---@param now? number
---@param monoNow? number
---@return AzerotchiCareResult
function Sim.TryCare(pet, action, now, monoNow)
    local ts = now or pet.lastTickAt or 0
    if pet.stage == "egg" then
        return { ok = false, reason = "egg", playVisual = false }
    end

    if type(pet.annoyedUntil) == "number" and ts >= pet.annoyedUntil then
        pet.annoyedUntil = nil
    end

    local id = pet.id or "default"
    local monoTs = getCareClock(monoNow, ts)
    local lastVis = lastCareVisualByPet[id]
    local animUntil = careAnimUntilByPet[id]
    local isDebounced = (lastVis ~= nil) and (monoTs >= lastVis) and ((monoTs - lastVis) < Sim.CARE_DEBOUNCE_SECONDS)
    local isVisualBusy = isDebounced or ((animUntil ~= nil) and (lastVis ~= nil) and (monoTs >= lastVis) and (monoTs < animUntil))
    local busyRem = (isVisualBusy and animUntil and monoTs < animUntil) and math.max(0.1, animUntil - monoTs) or 0
    if isDebounced and lastVis then
        busyRem = math.max(busyRem, Sim.CARE_DEBOUNCE_SECONDS - (monoTs - lastVis))
    end

    local function markVisualPlayed(kind)
        lastCareVisualByPet[id] = monoTs
        careAnimUntilByPet[id] = monoTs + (CARE_VISUAL_DURATIONS[kind] or 3.0)
    end

    -- Already annoyed: refresh recovery timer on any Pet/Feed poke so recovery requires a full calm window.
    if Sim.IsAnnoyed(pet, ts) then
        if action == "pet" or action == "feed" then
            pet.annoyedUntil = ts + Sim.ANNOYED_DURATION_SECONDS
            recordSpamPoke(pet, ts, "Pestered while annoyed")
        end
        local canPlay = not isVisualBusy
        if canPlay then
            markVisualPlayed("annoyed")
        end
        return {
            ok = false,
            reason = "annoyed",
            remaining = Sim.GetAnnoyedRemaining(pet, ts),
            justAnnoyed = false,
            playVisual = canPlay,
        }
    end

    if action == "feed" then
        local cd = Sim.GetFeedActionCooldown(pet, ts)
        if cd > 0 then
            local justAnnoyed = recordSpamPoke(pet, ts, "Spammed snacks on cooldown")
            if justAnnoyed then
                local canPlay = not isVisualBusy
                if canPlay then
                    markVisualPlayed("annoyed")
                end
                return {
                    ok = false,
                    reason = "annoyed",
                    remaining = Sim.GetAnnoyedRemaining(pet, ts),
                    justAnnoyed = true,
                    annoyedReason = "Spammed snacks too quickly",
                    playVisual = canPlay,
                    deferVisualSec = (not canPlay and busyRem > 0) and busyRem or nil,
                }
            end
            return { ok = false, reason = "cooldown", remaining = cd, playVisual = false }
        end

        if Sim.IsStuffed(pet) then
            local justAnnoyed = recordSpamPoke(pet, ts, "Kept offering snacks while stuffed")
            if justAnnoyed then
                local canPlay = not isVisualBusy
                if canPlay then
                    markVisualPlayed("annoyed")
                end
                return {
                    ok = false,
                    reason = "annoyed",
                    remaining = Sim.GetAnnoyedRemaining(pet, ts),
                    justAnnoyed = true,
                    annoyedReason = "Kept offering snacks while stuffed",
                    playVisual = canPlay,
                    deferVisualSec = (not canPlay and busyRem > 0) and busyRem or nil,
                }
            end
            return { ok = false, reason = "stuffed", playVisual = false }
        end

        if isDebounced then
            return { ok = false, reason = "debounced", playVisual = false }
        end

        Sim.Feed(pet, nil, ts)
        pet.lastManualFeedAt = ts
        local canPlay = not isVisualBusy
        if canPlay then
            markVisualPlayed("feed")
        end
        return { ok = true, playVisual = canPlay }
    elseif action == "pet" then
        local justAnnoyed = recordSpamPoke(pet, ts, "Too many pokes — needed a breather")
        if justAnnoyed then
            local canPlay = not isVisualBusy
            if canPlay then
                markVisualPlayed("annoyed")
            end
            return {
                ok = false,
                reason = "annoyed",
                remaining = Sim.GetAnnoyedRemaining(pet, ts),
                justAnnoyed = true,
                annoyedReason = "Too many pokes — needed a breather",
                playVisual = canPlay,
                deferVisualSec = (not canPlay and busyRem > 0) and busyRem or nil,
            }
        end
        if isDebounced then
            return { ok = false, reason = "debounced", playVisual = false }
        end
        Sim.Pet(pet, ts)
        local canPlay = not isVisualBusy
        if canPlay then
            markVisualPlayed("pet")
        end
        return { ok = true, playVisual = canPlay }
    elseif action == "nap" then
        if isDebounced then
            return { ok = false, reason = "debounced", playVisual = false }
        end
        Sim.Nap(pet, nil, ts)
        local canPlay = not isVisualBusy
        if canPlay then
            markVisualPlayed("nap")
        end
        return { ok = true, playVisual = canPlay }
    end

    return { ok = false, reason = "debounced", playVisual = false }
end

---@param pet AzerotchiPet
---@param amount? number
---@param now? number
---@return boolean
function Sim.Feed(pet, amount, now)
    local delta = amount or 25
    local ts = now or pet.lastTickAt or 0
    local lastFeed = pet.lastFeedAt or 0
    local onCooldown = lastFeed > 0 and (ts - lastFeed) < Sim.FEED_COOLDOWN_SECONDS

    pet.fullness = Sim.Clamp(pet.fullness + delta, 0, 100)
    pet.mood = Sim.Clamp(pet.mood + 6, 0, 100)
    if not onCooldown then
        local mult = Sim.GetGrowthXPMultiplier(pet, ts)
        local xpGain = 5 * mult
        pet.growthXP = pet.growthXP + xpGain
        pet.lastFeedAt = ts
    end
    if now then
        pet.lastTickAt = now
    end
    updateGrumpyState(pet)
    return true
end

---@param pet AzerotchiPet
---@param now? number
---@return boolean
function Sim.Pet(pet, now)
    local ts = now or pet.lastTickAt or 0
    local onCooldown = pet.lastPetAt > 0 and (ts - pet.lastPetAt) < Sim.PET_COOLDOWN_SECONDS
    local moodGain = onCooldown and 4 or 15
    local baseXp = onCooldown and 0 or 5
    local mult = Sim.GetGrowthXPMultiplier(pet, ts)
    local xpGain = (baseXp > 0) and (baseXp * mult) or 0

    pet.mood = Sim.Clamp(pet.mood + moodGain, 0, 100)
    pet.growthXP = pet.growthXP + xpGain
    if not onCooldown then
        pet.lastPetAt = ts
    end
    updateGrumpyState(pet)
    return true
end

---@param pet AzerotchiPet
---@param amount? number
---@param now? number
---@return boolean
function Sim.Nap(pet, amount, now)
    local delta = amount or 30
    pet.energy = Sim.Clamp(pet.energy + delta, 0, 100)
    pet.mood = Sim.Clamp(pet.mood + 5, 0, 100)
    if now then
        pet.lastTickAt = now
    end
    updateGrumpyState(pet)
    return true
end

---@param pet AzerotchiPet
---@param amount number
---@param now? number
---@return AzerotchiTickResult
function Sim.AddGrowthXP(pet, amount, now)
    local fromStage = pet.stage
    local fromMood = Sim.GetMoodState(pet)
    local ts = now or pet.lastTickAt or 0
    if amount > 0 then
        local mult = Sim.GetGrowthXPMultiplier(pet, ts)
        local gained = amount * mult
        pet.growthXP = pet.growthXP + gained
    end

    local hatched, evolved, hatchedWhileToasty = evaluateStage(pet, ts)
    local becameGrumpy, recoveredGrumpy, grumpyReason = updateGrumpyState(pet)
    local toMood = Sim.GetMoodState(pet)

    ---@type AzerotchiTickResult
    return {
        elapsed = 0,
        cappedElapsed = 0,
        hatched = hatched,
        hatchedWhileToasty = hatchedWhileToasty,
        evolved = evolved,
        fromStage = fromStage,
        toStage = pet.stage,
        species = pet.species,
        becameGrumpy = becameGrumpy,
        recoveredGrumpy = recoveredGrumpy,
        grumpyReason = grumpyReason,
        fromMood = fromMood,
        toMood = toMood,
        moodChanged = (fromMood ~= toMood),
    }
end

---@param pet AzerotchiPet
---@return AzerotchiMoodState
function Sim.GetMoodState(pet)
    if pet.isGrumpy then
        return "grumpy"
    end
    if pet.energy <= 25 then
        return "sleepy"
    end
    if pet.fullness <= 35 then
        return "hungry"
    end
    if pet.mood >= 80 and pet.fullness >= 60 and pet.energy >= 50 then
        return "happy"
    end
    return "content"
end

---Returns current progress and target XP for the pet's current growth stage.
---@param pet AzerotchiPet
---@return number current
---@return number target
function Sim.GetStageProgress(pet)
    if pet.stage == "egg" then
        return Sim.Clamp(pet.growthXP, 0, Sim.STAGE_BABY_XP), Sim.STAGE_BABY_XP
    elseif pet.stage == "baby" then
        local span = Sim.STAGE_ADULT_XP - Sim.STAGE_BABY_XP
        return Sim.Clamp(pet.growthXP - Sim.STAGE_BABY_XP, 0, span), span
    end
    return Sim.STAGE_ADULT_XP, Sim.STAGE_ADULT_XP
end
