---@type string, ScrivenerNS
local _, ns = ...

---@type ScrivenerSeederModule
---@diagnostic disable-next-line: missing-fields
local Seeder = {}
ns.Seeder = Seeder

-- Standard Blizzard Statistics IDs mapped to Scrivener counter keys.
-- Only adopted when the server returns a valid positive number.
local STATISTIC_MAP = {
    { id = 60, key = "deaths_total", kind = "number" },
    { id = 1197, key = "kills_total", kind = "number" },
    { id = 108, key = "critters_killed", kind = "number" },
    { id = 98, key = "quests_completed", kind = "number" },
    { id = 94, key = "quests_abandoned", kind = "number" },
    { id = 349, key = "flight_paths_taken", kind = "number" },
    { id = 353, key = "hearthstones_used", kind = "number" },
    { id = 328, key = "gold_earned", kind = "money" },
    { id = 334, key = "peak_gold", kind = "record_money" },
    { id = 1519, key = "fish_caught", kind = "number" },
}

---@param val any
---@return boolean
local function isSecret(val)
    if POBCore and POBCore.Safe and POBCore.Safe.IsSecret then
        return POBCore.Safe.IsSecret(val)
    end
    return type(issecretvalue) == "function" and issecretvalue(val) == true
end

---@param raw any
---@return number?
function Seeder.ParseStatisticNumber(raw)
    if isSecret(raw) then
        return nil
    end
    if type(raw) == "number" then
        return raw > 0 and math.floor(raw) or nil
    end
    if type(raw) ~= "string" then
        return nil
    end
    -- Strip color codes and texture tags if any
    local clean = string.gsub(raw, "|c%x%x%x%x%x%x%x%x", "")
    clean = string.gsub(clean, "|r", "")
    clean = string.gsub(clean, "|T.-|t", "")
    clean = string.gsub(clean, ",", "")
    clean = string.gsub(clean, "^%s*(.-)%s*$", "%1")
    local num = tonumber(clean)
    if num and num > 0 then
        return math.floor(num)
    end
    return nil
end

---@param raw any
---@return number?
function Seeder.ParseStatisticMoney(raw)
    if isSecret(raw) then
        return nil
    end
    if type(raw) == "number" then
        return raw > 0 and math.floor(raw) or nil
    end
    if type(raw) ~= "string" or raw == "" or raw == "--" then
        return nil
    end
    local clean = string.gsub(raw, ",", "")
    local gold = tonumber(string.match(clean, "(%d+)%s*|T[^|]*GoldIcon"))
    local silver = tonumber(string.match(clean, "(%d+)%s*|T[^|]*SilverIcon"))
    local copper = tonumber(string.match(clean, "(%d+)%s*|T[^|]*CopperIcon"))
    if gold or silver or copper then
        local total = (gold or 0) * 10000 + (silver or 0) * 100 + (copper or 0)
        return total > 0 and total or nil
    end
    return Seeder.ParseStatisticNumber(raw)
end

---@param totalSeconds any
---@param levelSeconds any
function Seeder.OnTimePlayed(totalSeconds, levelSeconds)
    if not isSecret(totalSeconds) and type(totalSeconds) == "number" and totalSeconds > 0 then
        if ns.Store.SeedCounter("time_tracked", math.floor(totalSeconds)) then
            if ns.UI and ns.UI.IsShown and ns.UI.IsShown() then
                ns.UI.Refresh()
            end
        end
    end
    if not isSecret(levelSeconds) and type(levelSeconds) == "number" and levelSeconds > 0 then
        local secs = math.floor(levelSeconds)
        local profile = ns.Store.GetCharacterProfile()
        if secs > (profile.currentLevelElapsed or 0) then
            profile.currentLevelElapsed = secs
        end
        local st = ns.Tracker and ns.Tracker.GetState and ns.Tracker.GetState()
        if st and secs > (st.levelElapsed or 0) then
            st.levelElapsed = secs
        end
    end
end

---@param force? boolean
---@return integer seededCount
function Seeder.SeedFromWoW(force)
    local profile = ns.Store.GetCharacterProfile()
    if profile.seededFromWoW and not force then
        -- Still keep lifetime PvP Honorable Kills in sync across logins
        if type(GetPVPLifetimeStats) == "function" then
            local ok, hks = pcall(GetPVPLifetimeStats)
            if ok and not isSecret(hks) and type(hks) == "number" and hks > 0 then
                ns.Store.SeedCounter("pvp_honorable_kills", math.floor(hks))
            end
        end
        return 0
    end

    local seededCount = 0

    -- 1. Completed quests from server quest history
    if C_QuestLog and type(C_QuestLog.GetAllCompletedQuestIDs) == "function" then
        local ok, quests = pcall(C_QuestLog.GetAllCompletedQuestIDs)
        if ok and not isSecret(quests) and type(quests) == "table" and #quests > 0 then
            if ns.Store.SeedCounter("quests_completed", #quests) then
                seededCount = seededCount + 1
            end
        end
    end

    -- 2. Lifetime PvP Honorable Kills
    if type(GetPVPLifetimeStats) == "function" then
        local ok, hks = pcall(GetPVPLifetimeStats)
        if ok and not isSecret(hks) and type(hks) == "number" and hks > 0 then
            if ns.Store.SeedCounter("pvp_honorable_kills", math.floor(hks)) then
                seededCount = seededCount + 1
            end
        end
    end

    -- 3. Blizzard Achievements -> Statistics counters (opportunistic)
    if type(GetStatistic) == "function" then
        for i = 1, #STATISTIC_MAP do
            local entry = STATISTIC_MAP[i]
            local ok, raw = pcall(GetStatistic, entry.id)
            if ok and raw ~= nil then
                local isMoney = (entry.kind == "money" or entry.kind == "record_money")
                local val = isMoney
                    and Seeder.ParseStatisticMoney(raw)
                    or Seeder.ParseStatisticNumber(raw)
                if val and val > 0 then
                    local updated = entry.kind == "record_money"
                        and ns.Store.SeedRecord(entry.key, val)
                        or ns.Store.SeedCounter(entry.key, val)
                    if updated then
                        seededCount = seededCount + 1
                    end
                end
            end
        end
    end

    -- 3b. Seed peak gold from current coin on hand if higher
    if type(GetMoney) == "function" then
        local ok, money = pcall(GetMoney)
        if ok and not isSecret(money) and type(money) == "number" and money > 0 then
            if ns.Store.SeedRecord("peak_gold", math.floor(money)) then
                seededCount = seededCount + 1
            end
        end
    end

    profile.seededFromWoW = true

    -- 4. Request /played once so TIME_PLAYED_MSG seeds exact total time played
    if type(RequestTimePlayed) == "function" then
        pcall(RequestTimePlayed)
    end

    if seededCount > 0 and ns.Deeds then
        ns.Deeds.Evaluate({ silent = true })
    end
    if seededCount > 0 and ns.UI and ns.UI.IsShown and ns.UI.IsShown() then
        ns.UI.Refresh()
    end

    return seededCount
end
