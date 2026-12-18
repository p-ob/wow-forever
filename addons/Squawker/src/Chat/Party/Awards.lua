---@type string, SquawkerNS
local _, ns = ...

local Actions = ns.Actions
local Store = ns.Store
local Util = ns.Util

---@param n number
---@param lo number
---@param hi number
---@return number
local function clamp(n, lo, hi)
    if n < lo then
        return lo
    end
    if n > hi then
        return hi
    end
    return n
end

---@param role? string
---@return string
local function normalizeRole(role)
    if role == "TANK" or role == "HEALER" or role == "DAMAGER" then
        return role
    end
    return "NONE"
end

---@param role string
---@return string
function Actions.GetAwardRoleLabel(role)
    if role == "TANK" then
        return "Tank"
    elseif role == "HEALER" then
        return "Healer"
    elseif role == "DAMAGER" then
        return "DPS"
    end
    return "Flex"
end

---@param role string
---@return string
function Actions.GetAwardRoleHex(role)
    if role == "TANK" then
        return "5ac8fa"
    elseif role == "HEALER" then
        return "4cd964"
    elseif role == "DAMAGER" then
        return "ff6b52"
    end
    return "d4c4a0"
end

---@param party SquawkerPartyThread?
---@return table<string, SquawkerPartyMember> byKey, table<string, SquawkerPartyMember> byGuid, table<string, SquawkerPartyMember> byFirstLower
local function indexPartyMembers(party)
    local byKey = {}
    local byGuid = {}
    local byFirstLower = {}
    if not party or type(party.members) ~= "table" then
        return byKey, byGuid, byFirstLower
    end
    for key, m in pairs(party.members) do
        if type(m) == "table" then
            byKey[key] = m
            if type(m.guid) == "string" and m.guid ~= "" then
                byGuid[m.guid] = m
            end
            local name = m.name or key
            if type(name) == "string" and name ~= "" then
                local stripped = Util.StripRealm(name)
                local first = stripped:match("^%S+")
                if first and first ~= "" then
                    local fl = first:lower()
                    if not byFirstLower[fl] then
                        byFirstLower[fl] = m
                    end
                end
            end
        end
    end
    return byKey, byGuid, byFirstLower
end

---@param candidates table<string, SquawkerPartyAwardCandidate>
---@param key string
---@param name? string
---@param classFilename? string
---@param guid? string
---@param role? string
---@param isLocal? boolean
---@return SquawkerPartyAwardCandidate
local function getOrCreateCandidate(candidates, key, name, classFilename, guid, role, isLocal)
    local c = candidates[key]
    if not c then
        c = {
            key = key,
            playerKey = key,
            name = (type(name) == "string" and name ~= "") and Util.StripRealm(name) or key,
            classFilename = classFilename,
            guid = guid,
            assignedRole = normalizeRole(role),
            role = normalizeRole(role),
            roleInferred = false,
            isLocalPlayer = isLocal and true or false,
            damage = 0,
            healing = 0,
            absorbs = 0,
            effectiveHealing = 0,
            damageTaken = 0,
            avoidable = 0,
            nonAvoidableTaken = 0,
            interrupts = 0,
            dispels = 0,
            deaths = 0,
            messages = 0,
            lootWins = 0,
            needWins = 0,
            highestRoll = 0,
            highestRollItem = nil,
            roleScore = 0,
            executionScore = 0,
            utilityScore = 0,
            survivalScore = 0,
            mvpScore = 0,
            reasons = {},
            hasCombatData = false,
        }
        candidates[key] = c
    else
        if (not c.name or c.name == c.key) and type(name) == "string" and name ~= "" then
            c.name = Util.StripRealm(name)
        end
        if not c.classFilename and classFilename then
            c.classFilename = classFilename
        end
        if not c.guid and guid then
            c.guid = guid
        end
        if c.assignedRole == "NONE" then
            local nr = normalizeRole(role)
            if nr ~= "NONE" then
                c.assignedRole = nr
                c.role = nr
            end
        end
        if isLocal then
            c.isLocalPlayer = true
        end
    end
    return c
end

---@param source SquawkerDamageMeterSourceRow
---@param byKey table<string, SquawkerPartyMember>
---@param byGuid table<string, SquawkerPartyMember>
---@param byFirstLower table<string, SquawkerPartyMember>
---@return string key, SquawkerPartyMember? member
local function resolveSourceIdentity(source, byKey, byGuid, byFirstLower)
    if not source.guidIsSecret and type(source.sourceGUID) == "string" and source.sourceGUID ~= "" then
        local m = byGuid[source.sourceGUID]
        if m and m.key then
            return m.key, m
        end
    end
    local pKey = (Actions.ResolveStatSourcePlayerKey and Actions.ResolveStatSourcePlayerKey(source)) or source.playerKey
    if type(pKey) == "string" and pKey ~= "" then
        if byKey[pKey] then
            return pKey, byKey[pKey]
        end
    end
    if not source.nameIsSecret and type(source.name) == "string" and source.name ~= "" then
        local stripped = Util.StripRealm(source.name)
        local norm = Util.NormalizePlayer(stripped)
        if byKey[norm] then
            return norm, byKey[norm]
        end
        local first = stripped:match("^%S+")
        if first and byFirstLower[first:lower()] then
            local m = byFirstLower[first:lower()]
            if m.key then
                return m.key, m
            end
        end
        return norm, nil
    end
    return source.key or "unknown", nil
end

---@param party SquawkerPartyThread?
---@param useArchived boolean
---@return table<string, SquawkerDamageMeterSessionData> metricData, boolean hasSecrets, number? durationSeconds
local function collectCombatMetrics(party, useArchived)
    local metrics = Actions.GetPartyStatMetrics and Actions.GetPartyStatMetrics() or {}
    ---@type table<string, SquawkerDamageMeterSessionData>
    local metricData = {}
    local anySecrets = false
    local bestDuration = nil

    local overallOpt = nil
    if not useArchived and Actions.ResolveDamageMeterSession then
        overallOpt = Actions.ResolveDamageMeterSession("overall")
    end

    local anyLiveSources = false
    if not useArchived and overallOpt and Actions.GetDamageMeterSessionData then
        for i = 1, #metrics do
            local mKey = metrics[i].key
            local data = Actions.GetDamageMeterSessionData(overallOpt, mKey)
            if data then
                if data.hasSecrets then
                    anySecrets = true
                elseif data.sources and #data.sources > 0 then
                    metricData[mKey] = data
                    anyLiveSources = true
                    if data.durationSeconds and (not bestDuration or data.durationSeconds > bestDuration) then
                        bestDuration = data.durationSeconds
                    end
                end
            end
        end
    end

    -- If any live combat metric is secret/restricted, do not score partial live data
    if anySecrets then
        metricData = {}
        anyLiveSources = false
        bestDuration = nil
    end

    -- Fall back to saved party.stats snapshot (or shared party.backfilledStats for mid-run joiners)
    if (useArchived or not anyLiveSources) and party and Actions.GetArchivedPartyStatsData then
        ---@type SquawkerPartyThread?
        local statsSource = nil
        if type(party.stats) == "table" and type(party.stats.metrics) == "table" and next(party.stats.metrics) ~= nil then
            statsSource = party
        elseif type(party.backfilledStats) == "table" and type(party.backfilledStats.metrics) == "table" and next(party.backfilledStats.metrics) ~= nil then
            ---@diagnostic disable-next-line: missing-fields
            statsSource = { stats = party.backfilledStats } ---@type SquawkerPartyThread
        end
        if statsSource then
            local savedAny = false
            for i = 1, #metrics do
                local mKey = metrics[i].key
                local data = Actions.GetArchivedPartyStatsData(statsSource, mKey)
                if data and data.sources and #data.sources > 0 then
                    metricData[mKey] = data
                    savedAny = true
                    if data.durationSeconds and (not bestDuration or data.durationSeconds > bestDuration) then
                        bestDuration = data.durationSeconds
                    end
                end
            end
            if savedAny then
                anySecrets = false
            end
        end
    end

    return metricData, anySecrets, bestDuration
end

---@param list SquawkerPartyAwardCandidate[]
---@param totals table<string, number>
local function assignAndInferRoles(list, totals)
    local totalEffHeal = totals.effectiveHealing or 0
    local totalNonAvoid = totals.nonAvoidableTaken or 0

    -- First pass: infer HEALER for unassigned players with major healing share
    for i = 1, #list do
        local c = list[i]
        if c.assignedRole == "NONE" and c.hasCombatData then
            if totalEffHeal > 0 and c.effectiveHealing > 0 then
                local healShare = c.effectiveHealing / totalEffHeal
                if healShare >= 0.35 and c.effectiveHealing >= (c.damage * 0.45) then
                    c.role = "HEALER"
                    c.roleInferred = true
                end
            end
        end
    end

    -- Check if we already have a tank assigned
    local hasAssignedTank = false
    for i = 1, #list do
        if list[i].role == "TANK" then
            hasAssignedTank = true
            break
        end
    end

    -- Second pass: infer TANK for the top non-healer damage taker if no tank is assigned
    if not hasAssignedTank and totalNonAvoid > 0 and #list >= 2 then
        local bestTank = nil
        local bestTaken = 0
        for i = 1, #list do
            local c = list[i]
            if c.assignedRole == "NONE" and c.role ~= "HEALER" and c.hasCombatData then
                if c.nonAvoidableTaken > bestTaken then
                    bestTaken = c.nonAvoidableTaken
                    bestTank = c
                end
            end
        end
        if bestTank and (bestTaken / totalNonAvoid) >= 0.35 then
            bestTank.role = "TANK"
            bestTank.roleInferred = true
        end
    end

    -- Final pass: remaining unassigned combatants become DAMAGER
    for i = 1, #list do
        local c = list[i]
        if c.role == "NONE" then
            c.role = "DAMAGER"
            if c.hasCombatData then
                c.roleInferred = true
            end
        end
    end
end

---@param list SquawkerPartyAwardCandidate[]
---@param totals table<string, number>
local function scoreCandidates(list, totals)
    local numTanks = 0
    local numHealers = 0
    local numDps = 0
    local totalDpsDamage = 0
    local maxDpsDamage = 0
    local totalNonTankTaken = 0
    local numNonTanks = 0
    local combatantCount = 0

    for i = 1, #list do
        local c = list[i]
        if c.hasCombatData then
            combatantCount = combatantCount + 1
            if c.role == "TANK" then
                numTanks = numTanks + 1
            elseif c.role == "HEALER" then
                numHealers = numHealers + 1
                numNonTanks = numNonTanks + 1
                totalNonTankTaken = totalNonTankTaken + c.damageTaken
            else
                numDps = numDps + 1
                totalDpsDamage = totalDpsDamage + c.damage
                if c.damage > maxDpsDamage then
                    maxDpsDamage = c.damage
                end
                numNonTanks = numNonTanks + 1
                totalNonTankTaken = totalNonTankTaken + c.damageTaken
            end
        end
    end

    local totalDmg = totals.damage or 0
    local totalEffHeal = totals.effectiveHealing or 0
    local totalNonAvoid = totals.nonAvoidableTaken or 0
    local totalAvoid = totals.avoidable or 0
    local totalDeaths = totals.deaths or 0
    local maxInterrupts = totals.maxInterrupts or 0
    local maxDispels = totals.maxDispels or 0
    local avgDpsDamage = (numDps > 0) and (totalDpsDamage / numDps) or 0
    local avgNonTankTaken = (numNonTanks > 0) and (totalNonTankTaken / numNonTanks) or 0

    for i = 1, #list do
        local c = list[i]
        if not c.hasCombatData then
            c.roleScore = 0
            c.executionScore = 0
            c.utilityScore = 0
            c.survivalScore = 0
            c.mvpScore = 0
            c.reasons = {}
        else
            local rolePts = 0
            local reasons = {}
            local dmgShare = (totalDmg > 0) and (c.damage / totalDmg) or 0
            local healShare = (totalEffHeal > 0) and (c.effectiveHealing / totalEffHeal) or 0
            local takenShare = (totalNonAvoid > 0) and (c.nonAvoidableTaken / totalNonAvoid) or 0

            -- 1. Role (0-60 pts)
            if c.role == "HEALER" then
                local expectedShare = 0.75 / math.max(1, numHealers)
                local ratio = (expectedShare > 0) and (healShare / expectedShare) or 0
                if ratio <= 1 then
                    rolePts = 40 * ratio
                else
                    rolePts = 40 + math.min(6, (ratio - 1) * 30)
                end
                local groupBonus = 0
                if totalDeaths == 0 then
                    groupBonus = 12
                    if totalNonAvoid > 0 and c.effectiveHealing >= (totalNonAvoid * 0.50) then
                        groupBonus = 14
                    end
                elseif totalDeaths == 1 then
                    groupBonus = 7
                elseif totalDeaths == 2 then
                    groupBonus = 3
                end
                rolePts = clamp(rolePts + groupBonus, 0, 60)
                if healShare > 0 then
                    table.insert(reasons, string.format("%.0f%% healing", healShare * 100))
                end
            elseif c.role == "TANK" then
                local expectedShare = 0.55 / math.max(1, numTanks)
                local ratio = (expectedShare > 0) and (takenShare / expectedShare) or 0
                local soakPts = (ratio <= 1) and (38 * ratio) or (38 + math.min(8, (ratio - 1) * 24))
                local tankSurv = (c.deaths == 0 and 14) or (c.deaths == 1 and 7) or 0
                rolePts = clamp(soakPts + tankSurv, 0, 60)
                if takenShare > 0 then
                    table.insert(reasons, string.format("%.0f%% dmg taken", takenShare * 100))
                end
            else
                -- DAMAGER
                if c.damage <= 0 then
                    rolePts = 0
                elseif numDps <= 1 then
                    rolePts = clamp(44 + math.min(16, dmgShare * 24), 0, 60)
                else
                    local rel = (maxDpsDamage > 0) and (c.damage / maxDpsDamage) or 0
                    local carryBonus = (avgDpsDamage > 0 and c.damage > avgDpsDamage)
                        and math.min(4, ((c.damage / avgDpsDamage) - 1) * 10)
                        or 0
                    rolePts = clamp((56 * rel) + carryBonus, 0, 60)
                end
                if dmgShare > 0 then
                    table.insert(reasons, string.format("%.0f%% dmg", dmgShare * 100))
                end
            end

            -- 2. Execution (0-15 pts): role-appropriate clean play (aggro control for Tanks, avoidable/positioning for DPS & Healers)
            local execPts = 10
            if c.role == "TANK" then
                local expectedAggro = 0.65 / math.max(1, numTanks)
                if takenShare >= expectedAggro then
                    execPts = 15
                elseif takenShare >= (expectedAggro * 0.80) then
                    execPts = 12
                elseif takenShare >= (expectedAggro * 0.60) then
                    execPts = 8
                else
                    execPts = 4
                end
                if totalAvoid > 0 and c.avoidable > 0 then
                    local avoidShare = c.avoidable / totalAvoid
                    if avoidShare >= 0.30 then
                        execPts = math.max(0, execPts - 10)
                    elseif avoidShare >= 0.15 then
                        execPts = math.max(0, execPts - 5)
                    else
                        execPts = math.max(0, execPts - 2)
                    end
                end
            elseif totalAvoid > 0 then
                local avoidShare = c.avoidable / totalAvoid
                if c.avoidable == 0 then
                    execPts = 15
                elseif avoidShare < 0.15 then
                    execPts = 11
                elseif avoidShare < 0.30 then
                    execPts = 6
                else
                    execPts = 0
                end
            elseif c.damageTaken == 0 then
                execPts = 15
            elseif avgNonTankTaken > 0 then
                if c.damageTaken <= (avgNonTankTaken * 0.60) then
                    execPts = 15
                elseif c.damageTaken <= avgNonTankTaken then
                    execPts = 11
                elseif c.damageTaken <= (avgNonTankTaken * 1.40) then
                    execPts = 6
                else
                    execPts = 3
                end
            end

            -- 3. Utility (0-10 pts): unified bucket for interrupts, dispels, and hybrid contributions
            local intPts = 0
            if c.interrupts > 0 then
                intPts = math.min(7, c.interrupts * 1.5)
                if maxInterrupts > 0 and c.interrupts == maxInterrupts then
                    intPts = math.min(8, intPts + 1)
                end
                table.insert(reasons, c.interrupts .. (c.interrupts == 1 and " interrupt" or " interrupts"))
            end

            local dispPts = 0
            if c.dispels > 0 then
                dispPts = math.min(7, c.dispels * 1.5)
                if maxDispels > 0 and c.dispels == maxDispels then
                    dispPts = math.min(8, dispPts + 1)
                end
                table.insert(reasons, c.dispels .. (c.dispels == 1 and " dispel" or " dispels"))
            end

            local hybridPts = 0
            if c.role == "TANK" then
                local tankDmg = math.min(6, math.max(0, (dmgShare - 0.08) / 0.10) * 6)
                local tankHeal = math.min(4, (healShare / 0.15) * 4)
                hybridPts = tankDmg + tankHeal
            elseif c.role == "HEALER" then
                hybridPts = math.min(6, (dmgShare / 0.08) * 6)
            else
                hybridPts = math.min(6, (healShare / 0.10) * 6)
            end

            local utilityPts = clamp(intPts + dispPts + hybridPts, 0, 10)

            -- 4. Survival (0-15 pts)
            local survivalPts = 0
            if c.deaths == 0 then
                survivalPts = 15
                table.insert(reasons, "0 deaths")
            elseif c.deaths == 1 then
                survivalPts = 8
            elseif c.deaths == 2 then
                survivalPts = 3
            end

            c.roleScore = math.floor(rolePts + 0.5)
            c.executionScore = math.floor(execPts + 0.5)
            c.utilityScore = math.floor(utilityPts + 0.5)
            c.survivalScore = survivalPts
            c.mvpScore = clamp(c.roleScore + c.executionScore + c.utilityScore + c.survivalScore, 0, 100)
            c.reasons = reasons
        end
    end

    -- Sort standings: highest MVP score, then fewer deaths, then higher roleScore, then name
    table.sort(list, function(a, b)
        if a.hasCombatData ~= b.hasCombatData then
            return a.hasCombatData == true
        end
        if a.mvpScore ~= b.mvpScore then
            return a.mvpScore > b.mvpScore
        end
        if a.deaths ~= b.deaths then
            return a.deaths < b.deaths
        end
        if a.roleScore ~= b.roleScore then
            return a.roleScore > b.roleScore
        end
        return (a.name or "") < (b.name or "")
    end)

    return combatantCount
end

---@param list SquawkerPartyAwardCandidate[]
---@param totals table<string, number>
---@param combatantCount integer
---@return SquawkerPartyAwardEntry[]
local function buildAwardsList(list, totals, combatantCount)
    ---@type SquawkerPartyAwardEntry[]
    local awards = {}

    local function findBest(scoreFn, minVal, tieBreakFn)
        local best = nil
        local bestVal = minVal or 0
        for i = 1, #list do
            local c = list[i]
            local v = scoreFn(c)
            if type(v) == "number" and v > bestVal then
                best = c
                bestVal = v
            elseif type(v) == "number" and best and v == bestVal and v > (minVal or 0) and tieBreakFn then
                if tieBreakFn(c, best) then
                    best = c
                end
            end
        end
        return best, bestVal
    end

    local fmt = Actions.FormatStatAmount or tostring

    -- 1. Heavy Hitter (Top Damage)
    local topDmg, dmgVal = findBest(function(c) return c.damage end, 0)
    if topDmg and dmgVal > 0 then
        local pct = (totals.damage > 0) and string.format(" (%.0f%%)", (dmgVal / totals.damage) * 100) or ""
        table.insert(awards, {
            id = "heavy_hitter",
            title = "Heavy Hitter",
            subtitle = "Top damage dealt",
            category = "combat",
            hex = "ff6b52",
            winner = topDmg,
            valueText = fmt(dmgVal) .. pct,
        })
    end

    -- 2. Lifesaver (Top Healing + Absorbs)
    local topHeal, healVal = findBest(function(c) return c.effectiveHealing end, 0)
    if topHeal and healVal > 0 then
        local pct = (totals.effectiveHealing > 0) and string.format(" (%.0f%%)", (healVal / totals.effectiveHealing) * 100) or ""
        table.insert(awards, {
            id = "lifesaver",
            title = "Lifesaver",
            subtitle = "Top healing & absorbs",
            category = "combat",
            hex = "4cd964",
            winner = topHeal,
            valueText = fmt(healVal) .. pct,
        })
    end

    -- 3. Iron Wall (Most non-avoidable damage soaked, tiebreak fewer deaths)
    local topTank, tankVal = findBest(function(c) return c.nonAvoidableTaken end, 0, function(a, b)
        return a.deaths < b.deaths
    end)
    if topTank and tankVal > 0 then
        local pct = (totals.nonAvoidableTaken > 0) and string.format(" (%.0f%%)", (tankVal / totals.nonAvoidableTaken) * 100) or ""
        table.insert(awards, {
            id = "iron_wall",
            title = "Iron Wall",
            subtitle = "Most damage soaked",
            category = "combat",
            hex = "5ac8fa",
            winner = topTank,
            valueText = fmt(tankVal) .. pct,
        })
    end

    -- 4. Shut It Down (Interrupts)
    local topInt, intVal = findBest(function(c) return c.interrupts end, 0)
    if topInt and intVal >= 1 then
        table.insert(awards, {
            id = "shut_it_down",
            title = "Shut It Down",
            subtitle = "Most interrupts",
            category = "combat",
            hex = "a78bfa",
            winner = topInt,
            valueText = tostring(math.floor(intVal)) .. (intVal == 1 and " interrupt" or " interrupts"),
        })
    end

    -- 5. Squeaky Clean (Dispels)
    local topDisp, dispVal = findBest(function(c) return c.dispels end, 0)
    if topDisp and dispVal >= 1 then
        table.insert(awards, {
            id = "squeaky_clean",
            title = "Squeaky Clean",
            subtitle = "Most dispels",
            category = "combat",
            hex = "38bdf8",
            winner = topDisp,
            valueText = tostring(math.floor(dispVal)) .. (dispVal == 1 and " dispel" or " dispels"),
        })
    end

    -- 6. Untouchable (0 deaths & lowest avoidable when group had deaths or avoidable)
    if combatantCount >= 2 and ((totals.deaths or 0) > 0 or (totals.avoidable or 0) > 0) then
        local cleanest = nil
        for i = 1, #list do
            local c = list[i]
            if c.hasCombatData and c.deaths == 0 then
                if not cleanest then
                    cleanest = c
                elseif c.avoidable < cleanest.avoidable then
                    cleanest = c
                elseif c.avoidable == cleanest.avoidable and c.mvpScore > cleanest.mvpScore then
                    cleanest = c
                end
            end
        end
        if cleanest then
            local valTxt = (cleanest.avoidable == 0)
                and "0 deaths · 0 avoidable"
                or ("0 deaths · " .. fmt(cleanest.avoidable) .. " avoid")
            table.insert(awards, {
                id = "untouchable",
                title = "Untouchable",
                subtitle = "Cleanest survival",
                category = "combat",
                hex = "f5d061",
                winner = cleanest,
                valueText = valTxt,
            })
        end
    end

    -- === Cheeky / Fun Squawker Awards ===

    -- 7. Floor Inspector (Most deaths)
    local topDeaths, deathVal = findBest(function(c) return c.deaths end, 0)
    if topDeaths and deathVal >= 1 then
        table.insert(awards, {
            id = "floor_inspector",
            title = "Floor Inspector",
            subtitle = "Most time admiring the floor",
            category = "fun",
            hex = "f87171",
            winner = topDeaths,
            valueText = tostring(math.floor(deathVal)) .. (deathVal == 1 and " death" or " deaths"),
        })
    end

    -- 8. Fire Enthusiast (Most avoidable damage taken)
    local topAvoid, avoidVal = findBest(function(c) return c.avoidable end, 0)
    if topAvoid and avoidVal > 0 then
        table.insert(awards, {
            id = "fire_enthusiast",
            title = "Fire Enthusiast",
            subtitle = "Most avoidable damage taken",
            category = "fun",
            hex = "ff9f43",
            winner = topAvoid,
            valueText = fmt(avoidVal) .. " avoidable",
        })
    end

    -- 9. Loot Goblin (Most loot wins, min 2 wins or >= 1 Need win)
    local topLoot, lootScore = findBest(function(c)
        if c.lootWins >= 2 or c.needWins >= 1 then
            return c.lootWins * 10 + c.needWins
        end
        return 0
    end, 0, function(a, b)
        return a.highestRoll > b.highestRoll
    end)
    if topLoot and lootScore > 0 then
        local winTxt = tostring(topLoot.lootWins) .. (topLoot.lootWins == 1 and " win" or " wins")
        if topLoot.needWins > 0 then
            winTxt = winTxt .. " (" .. topLoot.needWins .. " Need)"
        end
        table.insert(awards, {
            id = "loot_goblin",
            title = "Loot Goblin",
            subtitle = "Most Uncommon+ loot wins",
            category = "fun",
            hex = "c084fc",
            winner = topLoot,
            valueText = winTxt,
        })
    end

    -- 10. Lucky Roller (Highest roll >= 85)
    local topRoll, rollVal = findBest(function(c) return c.highestRoll end, 84)
    if topRoll and rollVal >= 85 then
        table.insert(awards, {
            id = "lucky_roller",
            title = "Lucky Roller",
            subtitle = "Blessed by RNGesus",
            category = "fun",
            hex = "ffd166",
            winner = topRoll,
            valueText = "Rolled " .. tostring(math.floor(rollVal)),
        })
    end

    -- 11. Chief Squawker (Most party chat messages, >= 3)
    local topYap, yapVal = findBest(function(c) return c.messages end, 2)
    if topYap and yapVal >= 3 then
        table.insert(awards, {
            id = "chief_squawker",
            title = "Chief Squawker",
            subtitle = "Most party chat messages",
            category = "fun",
            hex = "6ee7b7",
            winner = topYap,
            valueText = tostring(math.floor(yapVal)) .. " msgs",
        })
    end

    return awards
end

---Computes role-normalized MVP standings and combat/fun awards for a live or archived party.
---@param party? SquawkerPartyThread
---@return SquawkerPartyAwardsResult
function Actions.ComputePartyAwards(party)
    if not party then
        return {
            hasCombatData = false,
            hasSecrets = false,
            isArchived = false,
            durationSeconds = nil,
            mvp = nil,
            standings = {},
            awards = {},
        }
    end

    local isArchived = (not party.active) and true or false
    local byKey, byGuid, byFirstLower = indexPartyMembers(party)

    ---@type table<string, SquawkerPartyAwardCandidate>
    local candidates = {}

    -- Seed candidates from party roster members
    for key, m in pairs(party.members or {}) do
        if type(m) == "table" then
            local p = Store and Store.GetPlayer and Store.GetPlayer(key) or nil
            local isSelf = Util.IsSelfPlayer and Util.IsSelfPlayer(key, p) or false
            getOrCreateCandidate(candidates, key, m.name or key, m.class, m.guid, m.role, isSelf)
        end
    end

    -- Pull combat metrics (live C_DamageMeter Overall or saved party.stats)
    local metricData, hasSecrets, durationSeconds = collectCombatMetrics(party, isArchived)

    local totals = {
        damage = 0,
        healing = 0,
        absorbs = 0,
        effectiveHealing = 0,
        damageTaken = 0,
        avoidable = 0,
        nonAvoidableTaken = 0,
        interrupts = 0,
        dispels = 0,
        deaths = 0,
        maxInterrupts = 0,
        maxDispels = 0,
        lootCount = 0,
        messageCount = 0,
    }

    local metricFields = {
        damage = "damage",
        healing = "healing",
        absorbs = "absorbs",
        damageTaken = "damageTaken",
        avoidable = "avoidable",
        interrupts = "interrupts",
        dispels = "dispels",
        deaths = "deaths",
    }

    for mKey, fieldName in pairs(metricFields) do
        local data = metricData[mKey]
        if data and data.sources then
            for i = 1, #data.sources do
                local src = data.sources[i]
                if not src.amountIsSecret and type(src.totalAmount) == "number" and src.totalAmount > 0 then
                    local cKey, member = resolveSourceIdentity(src, byKey, byGuid, byFirstLower)
                    local srcName = (not src.nameIsSecret and type(src.name) == "string" and src.name ~= "") and src.name or (member and member.name) or cKey
                    local srcGuid = (not src.guidIsSecret and type(src.sourceGUID) == "string" and src.sourceGUID ~= "") and src.sourceGUID or (member and member.guid) or nil
                    local c = getOrCreateCandidate(
                        candidates,
                        cKey,
                        srcName,
                        src.classFilename or (member and member.class),
                        srcGuid,
                        member and member.role or nil,
                        src.isLocalPlayer
                    )
                    c[fieldName] = (c[fieldName] or 0) + src.totalAmount
                    c.hasCombatData = true
                end
            end
        end
    end

    -- Fold in party chat message counts (Chief Squawker), honoring any run reset cutoff
    local resetAt = (type(party.runResetAt) == "number" and party.runResetAt > 0) and party.runResetAt or nil
    for i = 1, #(party.messages or {}) do
        local msg = party.messages[i]
        local afterReset = (type(msg) == "table")
            and (not msg._preReset)
            and ((not resetAt) or (type(msg.t) ~= "number") or (msg.t >= resetAt))
        local isSystemNotice = (msg.kind == "system" or msg.kind == "roll" or msg.kind == "loot")
            or (msg.chatType == "LootAlert" or msg.chatType == "Roll" or msg.chatType == "BossEmote" or msg.chatType == "BGAlert")
        if afterReset and not isSystemNotice then
            local sKey = msg.senderKey
            if (not sKey or sKey == "") and type(msg.senderName) == "string" and msg.senderName ~= "" then
                sKey = Util.NormalizePlayer(msg.senderName)
            end
            if type(sKey) == "string" and sKey ~= "" then
                local m = byKey[sKey]
                local c = getOrCreateCandidate(
                    candidates,
                    sKey,
                    msg.senderName or (m and m.name) or sKey,
                    msg.senderClass or (m and m.class),
                    m and m.guid or nil,
                    m and m.role or nil,
                    false
                )
                c.messages = c.messages + 1
                totals.messageCount = totals.messageCount + 1
            end
        end
    end

    -- Fold in party loot wins (Uncommon+ / green or higher for Loot Goblin) & rolls (Lucky Roller)
    for i = 1, #(party.loot or {}) do
        local item = party.loot[i]
        if type(item) == "table" then
            local q = (type(item.quality) == "number") and item.quality or 1
            if q >= 2 then
                totals.lootCount = totals.lootCount + 1
            end
            if q >= 2 and type(item.winnerKey) == "string" and item.winnerKey ~= "" then
                local m = byKey[item.winnerKey]
                local c = getOrCreateCandidate(
                    candidates,
                    item.winnerKey,
                    item.winnerName or (m and m.name) or item.winnerKey,
                    item.winnerClass or (m and m.class),
                    m and m.guid or nil,
                    m and m.role or nil,
                    false
                )
                c.lootWins = c.lootWins + 1
                if item.winnerRollType == "need" then
                    c.needWins = c.needWins + 1
                end
            end
            for rIdx = 1, #(item.rolls or {}) do
                local r = item.rolls[rIdx]
                if type(r) == "table" and type(r.roll) == "number" and r.roll > 0 then
                    local rKey = r.playerKey
                    if (not rKey or rKey == "") and type(r.playerName) == "string" and r.playerName ~= "" then
                        rKey = Util.NormalizePlayer(r.playerName)
                    end
                    if type(rKey) == "string" and rKey ~= "" then
                        local m = byKey[rKey]
                        local c = getOrCreateCandidate(
                            candidates,
                            rKey,
                            r.playerName or (m and m.name) or rKey,
                            r.playerClass or (m and m.class),
                            m and m.guid or nil,
                            m and m.role or nil,
                            false
                        )
                        if r.roll > c.highestRoll then
                            c.highestRoll = r.roll
                            c.highestRollItem = item.itemName
                        end
                    end
                end
            end
        end
    end

    -- Flatten candidates and compute derived totals
    ---@type SquawkerPartyAwardCandidate[]
    local list = {}
    for _, c in pairs(candidates) do
        c.effectiveHealing = c.healing + c.absorbs
        c.nonAvoidableTaken = math.max(0, c.damageTaken - c.avoidable)
        if c.hasCombatData then
            totals.damage = totals.damage + c.damage
            totals.healing = totals.healing + c.healing
            totals.absorbs = totals.absorbs + c.absorbs
            totals.effectiveHealing = totals.effectiveHealing + c.effectiveHealing
            totals.damageTaken = totals.damageTaken + c.damageTaken
            totals.avoidable = totals.avoidable + c.avoidable
            totals.nonAvoidableTaken = totals.nonAvoidableTaken + c.nonAvoidableTaken
            totals.interrupts = totals.interrupts + c.interrupts
            totals.dispels = totals.dispels + c.dispels
            totals.deaths = totals.deaths + c.deaths
            if c.interrupts > totals.maxInterrupts then
                totals.maxInterrupts = c.interrupts
            end
            if c.dispels > totals.maxDispels then
                totals.maxDispels = c.dispels
            end
        end
        table.insert(list, c)
    end

    assignAndInferRoles(list, totals)
    local combatantCount = scoreCandidates(list, totals)
    local hasCombatData = combatantCount > 0

    local mvp = (hasCombatData and list[1] and list[1].mvpScore > 0) and list[1] or nil
    local awards = buildAwardsList(list, totals, combatantCount)

    return {
        hasCombatData = hasCombatData,
        hasSecrets = hasSecrets and (not hasCombatData),
        isArchived = isArchived,
        durationSeconds = durationSeconds,
        mvp = mvp,
        standings = list,
        awards = awards,
        totals = totals,
    }
end

---Builds concise chat lines summarizing the Run MVP and top awards.
---@param party? SquawkerPartyThread
---@param result? SquawkerPartyAwardsResult
---@return string[] lines, string? errorReason
function Actions.BuildPartyAwardsReportLines(party, result)
    local res = result or Actions.ComputePartyAwards(party)
    if not res then
        return {}, "No awards available yet."
    end
    if not res.mvp and #res.awards == 0 then
        if res.hasSecrets then
            return {}, "Combat values are restricted during combat. Wait until combat ends to share."
        end
        return {}, "No combat or party awards recorded yet."
    end

    local title = (party and party.title and party.title ~= "") and party.title or "Party Run"
    local durText = Actions.FormatStatDuration and Actions.FormatStatDuration(res.durationSeconds) or ""
    local headerMeta = title .. (durText ~= "" and (", " .. durText) or "")

    local lines = {}
    local mvp = res.mvp
    if mvp then
        local m = mvp
        local roleLabel = Actions.GetAwardRoleLabel(m.role)
        local why = (#m.reasons > 0) and (": " .. table.concat(m.reasons, ", ")) or ""
        table.insert(lines, string.format(
            "Squawker Awards (%s) - MVP: %s (%s, %d pts%s)",
            headerMeta,
            m.name,
            roleLabel,
            m.mvpScore,
            why
        ))
    else
        table.insert(lines, "Squawker Awards (" .. headerMeta .. "):")
    end

    local combatParts = {}
    local funParts = {}
    for i = 1, #res.awards do
        local a = res.awards[i]
        local entry = string.format("%s: %s (%s)", a.title, a.winner.name, a.valueText)
        if a.category == "combat" then
            if #combatParts < 3 then
                table.insert(combatParts, entry)
            end
        else
            if #funParts < 3 then
                table.insert(funParts, entry)
            end
        end
    end

    if #combatParts > 0 then
        table.insert(lines, "Combat: " .. table.concat(combatParts, " | "))
    end
    if #funParts > 0 then
        table.insert(lines, "Extras: " .. table.concat(funParts, " | "))
    end

    return lines, nil
end

---@param party? SquawkerPartyThread
---@param result? SquawkerPartyAwardsResult
---@return boolean sent, string? errorReason
function Actions.ReportPartyAwardsToParty(party, result)
    local lines, err = Actions.BuildPartyAwardsReportLines(party, result)
    if err or #lines == 0 then
        return false, err or "Nothing to announce."
    end
    if not Actions.SendGroupChat then
        return false, "Group chat sender unavailable."
    end
    for i = 1, #lines do
        if not Actions.SendGroupChat(lines[i]) then
            return false, "You must be in a party or raid to announce awards."
        end
    end
    return true, nil
end
