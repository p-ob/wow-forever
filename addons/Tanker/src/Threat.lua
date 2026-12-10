---@type string, TankerNS
local _, ns = ...

---@class TankerThreat
local Threat = {}
ns.Threat = Threat

local STATUS_LABELS = {
    [0] = "Safe",
    [1] = "High Threat",
    [2] = "Losing Aggro",
    [3] = "Tanking",
}

local TANK_CLASSES = {
    PALADIN = true,
    WARRIOR = true,
    DRUID = true,
}

---@param status? integer
---@return string
function Threat.GetStatusLabel(status)
    if type(status) == "number" and STATUS_LABELS[status] then
        return STATUS_LABELS[status]
    end
    return "No Threat"
end

---@return TankerEffectiveRole
function Threat.GetEffectiveRole()
    local setting = ns.Store.GetRoleSetting()
    if setting == "tank" or setting == "dps" then
        return setting
    end

    local roleFn = _G.UnitGroupRolesAssigned
    if type(roleFn) == "function" then
        local assigned = roleFn("player")
        if not ns.Util.IsSecret(assigned) then
            if assigned == "TANK" then
                return "tank"
            elseif assigned == "DAMAGER" or assigned == "HEALER" then
                return "dps"
            end
        end
    end

    if ns.Watchdog and ns.Watchdog.HasActiveTankStance() then
        return "tank"
    end

    local classFile = ns.Util.SafeUnitClass("player")
    if classFile and TANK_CLASSES[classFile] then
        return "tank"
    end

    return "dps"
end

---@param unit string
---@param mobUnit string
---@return boolean
local function shouldValuesBeSecret(unit, mobUnit)
    ---@type any
    local cSecrets = _G.C_Secrets
    if type(cSecrets) == "table" and type(cSecrets.ShouldUnitThreatValuesBeSecret) == "function" then
        return cSecrets.ShouldUnitThreatValuesBeSecret(unit, mobUnit) == true
    end
    return false
end

---@param unit string
---@param mobUnit? string
---@return boolean
local function shouldStateBeSecret(unit, mobUnit)
    ---@type any
    local cSecrets = _G.C_Secrets
    if type(cSecrets) == "table" and type(cSecrets.ShouldUnitThreatStateBeSecret) == "function" then
        return cSecrets.ShouldUnitThreatStateBeSecret(unit, mobUnit) == true
    end
    return false
end

---@param unit string
---@param mobUnit? string
---@return integer?, boolean
local function readThreatSituation(unit, mobUnit)
    if shouldStateBeSecret(unit, mobUnit) then
        return nil, true
    end
    local fn = _G.UnitThreatSituation
    if type(fn) ~= "function" then
        return nil, false
    end
    local status
    if mobUnit ~= nil then
        status = fn(unit, mobUnit)
    else
        status = fn(unit)
    end
    if ns.Util.IsSecret(status) then
        return nil, true
    end
    if type(status) == "number" then
        return status, false
    end
    return nil, false
end

---@return string[]
local function collectGroupUnits()
    local units = {}
    local isInRaid = type(_G.IsInRaid) == "function" and _G.IsInRaid() == true
    local isInGroup = type(_G.IsInGroup) == "function" and _G.IsInGroup() == true
    local numMembers = type(_G.GetNumGroupMembers) == "function" and (_G.GetNumGroupMembers() or 0) or 0

    if isInRaid and numMembers > 0 then
        local sawPlayer = false
        for i = 1, numMembers do
            local unit = "raid" .. i
            if type(_G.UnitExists) == "function" and _G.UnitExists(unit) then
                units[#units + 1] = unit
                if ns.Util.SafeUnitIsUnit(unit, "player") == true then
                    sawPlayer = true
                end
            end
            local pet = "raidpet" .. i
            if type(_G.UnitExists) == "function" and _G.UnitExists(pet) then
                units[#units + 1] = pet
            end
        end
        if not sawPlayer then
            units[#units + 1] = "player"
        end
    elseif isInGroup and numMembers > 0 then
        units[#units + 1] = "player"
        if type(_G.UnitExists) == "function" and _G.UnitExists("pet") then
            units[#units + 1] = "pet"
        end
        local partyCount = math.min(4, numMembers)
        for i = 1, partyCount do
            local unit = "party" .. i
            if type(_G.UnitExists) == "function" and _G.UnitExists(unit) then
                units[#units + 1] = unit
            end
            local pet = "partypet" .. i
            if type(_G.UnitExists) == "function" and _G.UnitExists(pet) then
                units[#units + 1] = pet
            end
        end
    else
        units[#units + 1] = "player"
        if type(_G.UnitExists) == "function" and _G.UnitExists("pet") then
            units[#units + 1] = "pet"
        end
    end

    return units
end

---@param a TankerThreatEntry
---@param b TankerThreatEntry
---@return boolean
local function sortThreatEntries(a, b)
    if a.isTanking ~= b.isTanking then
        return a.isTanking
    end
    if a.rawThreat ~= b.rawThreat then
        return a.rawThreat > b.rawThreat
    end
    if a.scaledPct ~= b.scaledPct then
        return a.scaledPct > b.scaledPct
    end
    return a.name < b.name
end

---@return boolean
local function hasAttackableTarget()
    if type(_G.UnitExists) ~= "function" or not _G.UnitExists("target") then
        return false
    end
    if type(_G.UnitIsDead) == "function" and _G.UnitIsDead("target") then
        return false
    end
    if type(_G.UnitCanAttack) == "function" and not _G.UnitCanAttack("player", "target") then
        return false
    end
    return true
end

---@return TankerThreatSnapshot
function Threat.GetTargetThreatSnapshot()
    local globalStatus = readThreatSituation("player", nil)

    if not hasAttackableTarget() then
        return {
            hasTarget = false,
            mode = "none",
            entries = {},
            playerGlobalStatus = globalStatus,
            stateSecret = false,
        }
    end

    local targetName = ns.Util.SafeUnitName("target") or "Target"
    local totName = nil
    local totClass = nil
    if type(_G.UnitExists) == "function" and _G.UnitExists("targettarget") then
        totName = ns.Util.SafeUnitName("targettarget")
        totClass = ns.Util.SafeUnitClass("targettarget")
    end

    local detailedFn = _G.UnitDetailedThreatSituation
    local valuesSecret = shouldValuesBeSecret("player", "target") or type(detailedFn) ~= "function"

    if not valuesSecret then
        local entries = {}
        local units = collectGroupUnits()
        local fellBackToSecret = false

        for i = 1, #units do
            local unit = units[i]
            local isPlayer = (unit == "player") or (ns.Util.SafeUnitIsUnit(unit, "player") == true)
            if shouldValuesBeSecret(unit, "target") then
                fellBackToSecret = true
                break
            else
                local isTanking, status, scaledPct, rawPct, rawVal = detailedFn(unit, "target")
                if ns.Util.HasAnySecret(isTanking, status, scaledPct, rawPct, rawVal) then
                    fellBackToSecret = true
                    break
                elseif status ~= nil or scaledPct ~= nil or rawVal ~= nil then
                    local rawThreat = type(rawVal) == "number" and math.floor(rawVal / 100 + 0.5) or 0
                    local name = ns.Util.SafeUnitName(unit) or (isPlayer and "You" or unit)
                    local classFile = ns.Util.SafeUnitClass(unit)
                    entries[#entries + 1] = {
                        unit = unit,
                        name = name,
                        classFile = classFile,
                        isPlayer = isPlayer,
                        isTanking = isTanking == true,
                        status = type(status) == "number" and status or 0,
                        scaledPct = type(scaledPct) == "number" and scaledPct or 0,
                        rawPct = type(rawPct) == "number" and rawPct or 0,
                        rawThreat = rawThreat,
                    }
                end
            end
        end

        if not fellBackToSecret then
            table.sort(entries, sortThreatEntries)

            local playerEntry = nil
            local playerRank = nil
            local tankEntry = nil
            local secondEntry = nil

            for idx = 1, #entries do
                local e = entries[idx]
                if e.isPlayer then
                    playerEntry = e
                    playerRank = idx
                end
                if e.isTanking and not tankEntry then
                    tankEntry = e
                end
            end
            if not tankEntry and #entries >= 1 then
                tankEntry = entries[1]
            end
            if #entries >= 2 then
                secondEntry = entries[2]
            end

            local leadRaw = nil
            local secondPct = nil
            local gapToTankRaw = nil
            if playerEntry and playerEntry.isTanking and secondEntry and not secondEntry.isPlayer then
                leadRaw = playerEntry.rawThreat - secondEntry.rawThreat
                secondPct = secondEntry.scaledPct
            elseif playerEntry and tankEntry and not playerEntry.isTanking and not tankEntry.isPlayer then
                gapToTankRaw = tankEntry.rawThreat - playerEntry.rawThreat
            end

            local playerStatus = playerEntry and playerEntry.status or nil
            return {
                hasTarget = true,
                mode = "detailed",
                targetName = targetName,
                entries = entries,
                playerEntry = playerEntry,
                playerRank = playerRank,
                tankEntry = tankEntry,
                secondEntry = secondEntry,
                leadRaw = leadRaw,
                secondPct = secondPct,
                gapToTankRaw = gapToTankRaw,
                status = playerStatus,
                statusLabel = Threat.GetStatusLabel(playerStatus),
                targetOfTarget = totName,
                targetOfTargetClass = totClass,
                playerGlobalStatus = globalStatus,
                stateSecret = false,
            }
        end
    end

    -- Coarse / secret-safe fallback mode
    local coarseStatus, stateSecret = readThreatSituation("player", "target")
    return {
        hasTarget = true,
        mode = "coarse",
        targetName = targetName,
        entries = {},
        status = coarseStatus,
        statusLabel = stateSecret and "Restricted" or Threat.GetStatusLabel(coarseStatus),
        targetOfTarget = totName,
        targetOfTargetClass = totClass,
        playerGlobalStatus = globalStatus,
        stateSecret = stateSecret,
    }
end

local PACK_STATE_PRIORITY = {
    loose = 1,
    slipping = 2,
    secret = 3,
    secure = 4,
}

---@param a TankerPackMob
---@param b TankerPackMob
---@return boolean
local function sortPackMobs(a, b)
    local pa = PACK_STATE_PRIORITY[a.state] or 9
    local pb = PACK_STATE_PRIORITY[b.state] or 9
    if pa ~= pb then
        return pa < pb
    end
    return a.name < b.name
end

---@return TankerPackSummary
function Threat.ScanPackAggro()
    local summary = {
        engaged = 0,
        secure = 0,
        slipping = 0,
        loose = 0,
        secretCount = 0,
        mobs = {},
        firstLoose = nil,
    }

    local cNamePlate = _G.C_NamePlate
    if type(cNamePlate) ~= "table" or type(cNamePlate.GetNamePlates) ~= "function" then
        return summary
    end

    local plates = cNamePlate.GetNamePlates()
    if type(plates) ~= "table" then
        return summary
    end

    local unitExists = _G.UnitExists
    local unitCanAttack = _G.UnitCanAttack
    local unitIsDead = _G.UnitIsDead
    local unitCombat = _G.UnitAffectingCombat

    for i = 1, #plates do
        local plate = plates[i]
        local unit = nil
        if type(plate) == "table" then
            unit = plate.namePlateUnitToken
            if type(unit) ~= "string" and type(plate.UnitFrame) == "table" then
                unit = plate.UnitFrame.unit
            end
        end

        if type(unit) == "string"
            and type(unitExists) == "function" and unitExists(unit)
            and (type(unitCanAttack) ~= "function" or unitCanAttack("player", unit))
            and (type(unitIsDead) ~= "function" or not unitIsDead(unit))
        then
            local isCurrentTarget = ns.Util.SafeUnitIsUnit(unit, "target") == true
            if not isCurrentTarget then
                local inCombat = false
                if type(unitCombat) == "function" then
                    local c = unitCombat(unit)
                    if not ns.Util.IsSecret(c) and c == true then
                        inCombat = true
                    end
                end

                local status, isSec = readThreatSituation("player", unit)
                ---@type "secure"|"slipping"|"loose"|"secret"|nil
                local mobState = nil
                if isSec then
                    if inCombat then
                        summary.engaged = summary.engaged + 1
                        summary.secretCount = summary.secretCount + 1
                        mobState = "secret"
                    end
                elseif status ~= nil then
                    summary.engaged = summary.engaged + 1
                    if status == 3 then
                        summary.secure = summary.secure + 1
                        mobState = "secure"
                    elseif status == 2 then
                        summary.slipping = summary.slipping + 1
                        mobState = "slipping"
                    else
                        summary.loose = summary.loose + 1
                        mobState = "loose"
                    end
                elseif inCombat then
                    summary.engaged = summary.engaged + 1
                    summary.loose = summary.loose + 1
                    mobState = "loose"
                end

                if mobState then
                    local mobName = ns.Util.SafeUnitName(unit) or "Enemy"
                    local mobTargetName = nil
                    local mobTargetClass = nil
                    local mobTargetToken = unit .. "target"
                    if mobState ~= "secure" and unitExists(mobTargetToken) then
                        mobTargetName = ns.Util.SafeUnitName(mobTargetToken)
                        mobTargetClass = ns.Util.SafeUnitClass(mobTargetToken)
                    end
                    summary.mobs[#summary.mobs + 1] = {
                        unit = unit,
                        name = mobName,
                        state = mobState,
                        targetName = mobTargetName,
                        targetClass = mobTargetClass,
                    }
                end
            end
        end
    end

    if #summary.mobs > 1 then
        table.sort(summary.mobs, sortPackMobs)
    end
    for i = 1, #summary.mobs do
        if summary.mobs[i].state == "loose" then
            summary.firstLoose = summary.mobs[i]
            break
        end
    end

    return summary
end

---@param prevStatus? integer
---@param newStatus? integer
---@param role? TankerEffectiveRole
---@return "warning"|"danger"|nil
function Threat.EvaluateAlert(prevStatus, newStatus, role)
    if type(newStatus) ~= "number" or type(prevStatus) ~= "number" or prevStatus == newStatus then
        return nil
    end
    local effectiveRole = role or Threat.GetEffectiveRole()
    if effectiveRole == "tank" then
        if prevStatus == 3 and newStatus == 2 then
            return "warning"
        elseif prevStatus >= 2 and newStatus <= 1 then
            return "danger"
        end
    else
        if prevStatus == 0 and newStatus == 1 then
            return "warning"
        elseif prevStatus <= 1 and newStatus >= 2 then
            return "danger"
        end
    end
    return nil
end

function Threat.ResetForTest()
    -- Reserved for any future cached threat state.
end
