---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiSoundModule
---@diagnostic disable-next-line: missing-fields
local Sound = {}
ns.Sound = Sound

local SOUND_ROOT = "Interface\\AddOns\\Azerotchi\\Sounds\\"
local SPECIES_ROOT = "Interface\\AddOns\\Azerotchi\\Species\\"
Sound.THROTTLE_SECONDS = 1.5
Sound.MILESTONE_THROTTLE_SECONDS = 1.5

-- Per-cue cooldowns (seconds) for automatic ambient reactions beyond the global throttle (#313).
---@type table<string, number>
Sound.CUE_COOLDOWNS = {
    quest_complete = 15,
    dance = 10,
    eat = 20,
    drink = 20,
    campfire = 60,
    sick = 30,
    death = 15,
    falling = 15,
    grumpy = 20,
    annoyed = 20,
    pet_boop = 10,
    thanks = 10,
    wave = 10,
    jump_mimic = 8,
    toy_play = 18,
    teleport = 8,
    portal_out = 5,
    portal_in = 5,
    playdate_arrive = 5,
    discover = 5,
    hearthstone = 15,
    fishing_catch = 25,
    toy_dummy_hit = 1.8,
    toy_tonk = 3,
    toy_sparkler = 3,
    toy_plush = 2.5,
    toy_zeppelin = 2.5,
    epic_loot = 8,
    legendary_loot = 8,
}

Sound.FILES = {
    button = SOUND_ROOT .. "button.mp3",
    nap = SOUND_ROOT .. "nap.mp3",
    celebrate = SOUND_ROOT .. "celebrate.mp3",
    fanfare = SOUND_ROOT .. "fanfare.mp3",
    evolve = SOUND_ROOT .. "evolve.mp3",
    egg_crack = SOUND_ROOT .. "egg_crack.mp3",
    hatch = SOUND_ROOT .. "hatch.mp3",
    legendary_loot = SOUND_ROOT .. "legendary_loot.mp3",
    dance = SOUND_ROOT .. "dance.mp3",
    milestone = SOUND_ROOT .. "milestone.mp3",
    voice_egg = SOUND_ROOT .. "voice_egg.mp3",
    campfire = SOUND_ROOT .. "campfire.mp3",
    winter_veil = SOUND_ROOT .. "winter_veil.mp3",
    portal_out = SOUND_ROOT .. "portal_out.mp3",
    portal_in = SOUND_ROOT .. "portal_in.mp3",
    power_on = SOUND_ROOT .. "power_on.mp3",
    toy_dummy_hit = SOUND_ROOT .. "toy_dummy_hit.mp3",
    toy_tonk = SOUND_ROOT .. "toy_tonk.mp3",
    toy_sparkler = SOUND_ROOT .. "toy_sparkler.mp3",
    toy_plush = SOUND_ROOT .. "toy_plush.mp3",
    toy_zeppelin = SOUND_ROOT .. "toy_zeppelin.mp3",
    equip = SOUND_ROOT .. "equip.mp3",
    adopt = SOUND_ROOT .. "adopt.mp3",
    playdate_arrive = SOUND_ROOT .. "playdate_arrive.mp3",
    discover = SOUND_ROOT .. "discover.mp3",
    hearthstone = SOUND_ROOT .. "hearthstone.mp3",
    fishing_catch = SOUND_ROOT .. "fishing_catch.mp3",
}

local VALID_MOODS = {
    happy = true,
    sad = true,
    grumpy = true,
    annoyed = true,
    sick = true,
    eat = true,
    drink = true,
    hop = true,
}

local lastAutoPlayAt = -999
local lastMilestonePath = nil
local lastMilestonePlayAt = -999
---@type table<string, number>
local lastCuePlayAt = {}

---@return number
local function getClockNow()
    if type(GetTime) == "function" then
        return GetTime()
    end
    return ns.Store.Now()
end

---@param path string
---@param opts? { manual?: boolean, milestone?: boolean, paired?: boolean, silent?: boolean, cooldownKey?: string, cooldownSec?: number, now?: number }
---@return boolean played
local function playPath(path, opts)
    if opts and opts.silent == true then
        return false
    end
    local settings = ns.Store.GetSettings()
    if settings.soundEnabled == false then
        return false
    end

    local isManual = opts and opts.manual == true
    local isMilestone = opts and opts.milestone == true

    if (not isManual) and (not isMilestone) and settings.quietInCombat ~= false then
        if ns.Hooks and ns.Hooks.IsInCombat() then
            return false
        end
    end

    local now = (opts and opts.now) or getClockNow()
    local cooldownKey = opts and opts.cooldownKey or nil
    if not isManual then
        if isMilestone then
            -- Let the dedicated 5s evolution ceremony audio finish cleanly without being stepped on by a
            -- simultaneous PLAYER_LEVEL_UP / milestone fanfare (#381, #511).
            if lastMilestonePath == Sound.FILES.evolve
                and now >= lastMilestonePlayAt
                and (now - lastMilestonePlayAt) < 5.0
            then
                return false
            end
            if path == lastMilestonePath
                and now >= lastMilestonePlayAt
                and (now - lastMilestonePlayAt) < Sound.MILESTONE_THROTTLE_SECONDS
            then
                return false
            end
        else
            if not (opts and opts.paired == true)
                and now >= lastAutoPlayAt
                and (now - lastAutoPlayAt) < Sound.THROTTLE_SECONDS
            then
                return false
            end
            if cooldownKey then
                local cd = (opts and opts.cooldownSec) or Sound.CUE_COOLDOWNS[cooldownKey]
                local prevCueAt = lastCuePlayAt[cooldownKey] or -999
                if cd and cd > 0 and now >= prevCueAt and (now - prevCueAt) < cd then
                    return false
                end
            end
        end
    end

    if type(PlaySoundFile) ~= "function" then
        return false
    end

    local channel = settings.soundChannel or "SFX"
    local ok, willPlay = pcall(PlaySoundFile, path, channel)
    if not ok or not willPlay then
        return false
    end

    if not isManual then
        if isMilestone then
            lastMilestonePath = path
            lastMilestonePlayAt = now
        elseif cooldownKey then
            lastCuePlayAt[cooldownKey] = now
        end
        lastAutoPlayAt = now
    end
    return true
end

---Plays a shared care or milestone sound cue.
---@param cueId AzerotchiSoundCue
---@param opts? { manual?: boolean, milestone?: boolean, paired?: boolean, silent?: boolean, cooldownKey?: string, cooldownSec?: number, now?: number }
---@return boolean played
function Sound.Play(cueId, opts)
    local path = Sound.FILES[cueId]
    if not path then
        return false
    end
    return playPath(path, opts)
end

---Resolves the sound file path for a companion's species-specific voice mood.
---@param pet? AzerotchiPet
---@param mood? AzerotchiVoiceMood
---@return string
function Sound.GetVoicePath(pet, mood)
    if not pet or pet.stage == "egg" or pet.species == "mystery" then
        return Sound.FILES.voice_egg
    end
    local cleanMood = (mood and VALID_MOODS[mood]) and mood or "happy"
    local spInfo = ns.Species.Get(pet.species)
    local voiceSp = (spInfo and (spInfo.voiceSpecies or spInfo.id)) or "gryphon"
    return SPECIES_ROOT .. voiceSp .. "\\voice_" .. cleanMood .. ".mp3"
end

---Plays the active companion's species-specific voice chirp for the given mood.
---@param mood? AzerotchiVoiceMood
---@param opts? { manual?: boolean, milestone?: boolean, paired?: boolean, silent?: boolean, cooldownKey?: string, cooldownSec?: number, now?: number, pet?: AzerotchiPet }
---@return boolean played
function Sound.PlayVoice(mood, opts)
    local pet = (opts and opts.pet) or ns.Store.GetActivePet()
    local path = Sound.GetVoicePath(pet, mood)
    local effectiveOpts = opts
    if mood and Sound.CUE_COOLDOWNS[mood] and not (opts and opts.cooldownKey) then
        effectiveOpts = {
            manual = opts and opts.manual,
            milestone = opts and opts.milestone,
            paired = opts and opts.paired,
            silent = opts and opts.silent,
            cooldownKey = mood,
            cooldownSec = opts and opts.cooldownSec,
            now = opts and opts.now,
            pet = opts and opts.pet,
        }
    end
    return playPath(path, effectiveOpts)
end

---Maps a reaction ID to the appropriate cozy SFX or species voice.
---@param reactionId AzerotchiReactionId
---@param opts? { manual?: boolean, milestone?: boolean, silent?: boolean, cooldownKey?: string, cooldownSec?: number, now?: number }
---@return boolean played
function Sound.PlayReaction(reactionId, opts)
    if opts and opts.silent == true then
        return false
    end

    local function withCooldown(extra)
        local merged = {
            manual = opts and opts.manual,
            milestone = (extra and extra.milestone) or (opts and opts.milestone),
            now = opts and opts.now,
            cooldownKey = (extra and extra.cooldownKey) or (opts and opts.cooldownKey) or reactionId,
            cooldownSec = (extra and extra.cooldownSec) or (opts and opts.cooldownSec),
        }
        return merged
    end

    if reactionId == "evolve" then
        return Sound.Play("evolve", withCooldown({ milestone = true }))
    elseif reactionId == "hatch" then
        return Sound.Play("hatch", withCooldown({ milestone = true }))
    elseif reactionId == "dungeon_clear" or reactionId == "level_up" then
        return Sound.Play("fanfare", withCooldown({ milestone = true }))
    elseif reactionId == "boss_kill" then
        return Sound.Play("celebrate", withCooldown({ milestone = true }))
    elseif reactionId == "dance" then
        return Sound.Play("dance", withCooldown())
    elseif reactionId == "quest_complete" then
        return Sound.Play("celebrate", withCooldown())
    elseif reactionId == "eat" then
        return Sound.PlayVoice("eat", withCooldown())
    elseif reactionId == "drink" then
        return Sound.PlayVoice("drink", withCooldown())
    elseif reactionId == "sleep" then
        -- Automatic inn/rested transitions stay silent; only manual Nap care plays nap.mp3 (#313).
        if opts and opts.manual == true then
            return Sound.Play("nap", opts)
        end
        return false
    elseif reactionId == "campfire" then
        return Sound.Play("campfire", withCooldown())
    elseif reactionId == "sick" then
        return Sound.PlayVoice("sick", withCooldown())
    elseif reactionId == "death" or reactionId == "death_faint" or reactionId == "falling" then
        return Sound.PlayVoice("sad", withCooldown({ cooldownKey = (reactionId == "death_faint") and "death" or reactionId }))
    elseif reactionId == "grumpy" then
        return Sound.PlayVoice("grumpy", withCooldown())
    elseif reactionId == "annoyed" then
        return Sound.PlayVoice("annoyed", withCooldown())
    elseif reactionId == "jump_mimic" then
        return Sound.PlayVoice("hop", withCooldown())
    elseif reactionId == "teleport" then
        return Sound.Play("portal_out", withCooldown())
    elseif reactionId == "hearthstone" then
        return Sound.Play("hearthstone", withCooldown())
    elseif reactionId == "fishing" then
        return Sound.Play("fishing_catch", withCooldown({ cooldownKey = "fishing_catch" }))
    elseif reactionId == "pet_boop"
        or reactionId == "thanks"
        or reactionId == "wave"
    then
        local pet = ns.Store.GetActivePet()
        local mood = (pet and pet.isGrumpy) and "grumpy" or "happy"
        return Sound.PlayVoice(mood, withCooldown())
    end
    -- Visual-only ambient reactions (mail, shopping, landing, stealth, etc.) stay silent (#313).
    return false
end

function Sound.ResetThrottleForTest()
    lastAutoPlayAt = -999
    lastMilestonePath = nil
    lastMilestonePlayAt = -999
    lastCuePlayAt = {}
end
