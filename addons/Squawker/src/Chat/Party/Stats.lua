---@type string, SquawkerNS
local _, ns = ...

local Actions = ns.Actions
local Store = ns.Store
local Util = ns.Util

local isSecret = Util.HasSecret

---@param enumKey string
---@param fallback integer
---@return integer
local function resolveDamageMeterType(enumKey, fallback)
    local dmType = Enum and Enum.DamageMeterType
    if type(dmType) == "table" and type(dmType[enumKey]) == "number" then
        return dmType[enumKey]
    end
    return fallback
end

---@param enumKey string
---@param fallback integer
---@return integer
local function resolveSessionType(enumKey, fallback)
    local dmSession = Enum and Enum.DamageMeterSessionType
    if type(dmSession) == "table" and type(dmSession[enumKey]) == "number" then
        return dmSession[enumKey]
    end
    return fallback
end

---@type SquawkerPartyStatMetric[]
local METRIC_DEFS = {
    { key = "damage", label = "Damage", short = "Dmg", enumKey = "DamageDone", fallback = 0, hex = "ff6b52", showRate = true },
    { key = "healing", label = "Healing", short = "Heal", enumKey = "HealingDone", fallback = 2, hex = "4cd964", showRate = true },
    { key = "absorbs", label = "Absorbs", short = "Absorb", enumKey = "Absorbs", fallback = 4, hex = "5ac8fa", showRate = true },
    { key = "damageTaken", label = "Damage Taken", short = "Taken", enumKey = "DamageTaken", fallback = 7, hex = "ff9f43", showRate = true },
    { key = "avoidable", label = "Avoidable", short = "Avoid", enumKey = "AvoidableDamageTaken", fallback = 8, hex = "ffd166", showRate = false },
    { key = "interrupts", label = "Interrupts", short = "Int", enumKey = "Interrupts", fallback = 5, hex = "a78bfa", showRate = false },
    { key = "dispels", label = "Dispels", short = "Disp", enumKey = "Dispels", fallback = 6, hex = "38bdf8", showRate = false },
    { key = "deaths", label = "Deaths", short = "Deaths", enumKey = "Deaths", fallback = 9, hex = "f87171", showRate = false },
}

---@type table<string, SquawkerPartyStatMetric>
local METRIC_BY_KEY = {}
for i = 1, #METRIC_DEFS do
    METRIC_BY_KEY[METRIC_DEFS[i].key] = METRIC_DEFS[i]
end

---@return SquawkerPartyStatMetric[]
function Actions.GetPartyStatMetrics()
    return METRIC_DEFS
end

---@param metricKey? string
---@return SquawkerPartyStatMetric
function Actions.GetPartyStatMetric(metricKey)
    return (metricKey and METRIC_BY_KEY[metricKey]) or METRIC_DEFS[1]
end

---@param currentKey? string
---@return string
function Actions.CyclePartyStatMetric(currentKey)
    for i = 1, #METRIC_DEFS do
        if METRIC_DEFS[i].key == currentKey then
            local nextIdx = (i % #METRIC_DEFS) + 1
            return METRIC_DEFS[nextIdx].key
        end
    end
    return METRIC_DEFS[1].key
end

---@return SquawkerDamageMeterStatus
function Actions.GetDamageMeterStatus()
    if not C_DamageMeter or type(C_DamageMeter.GetCombatSessionFromType) ~= "function" then
        return {
            supported = false,
            available = false,
            enabled = false,
            canEnable = false,
            failureReason = "Damage meter API is not available on this client.",
        }
    end

    local available = true
    local failureReason = nil
    if type(C_DamageMeter.IsDamageMeterAvailable) == "function" then
        local ok, isAvail, reason = pcall(C_DamageMeter.IsDamageMeterAvailable)
        if ok then
            available = isAvail and true or false
            if type(reason) == "string" and reason ~= "" then
                failureReason = reason
            end
        end
    end

    local enabled = true
    local canEnable = false
    if C_CVar and type(C_CVar.GetCVarBool) == "function" then
        local okCvar, val = pcall(C_CVar.GetCVarBool, "damageMeterEnabled")
        if okCvar and val ~= nil then
            enabled = val and true or false
            canEnable = (not enabled) and (type(C_CVar.SetCVar) == "function")
        end
    end

    return {
        supported = true,
        available = available,
        enabled = enabled,
        canEnable = canEnable,
        failureReason = failureReason,
    }
end

---@return boolean
function Actions.EnableDamageMeter()
    if C_CVar and type(C_CVar.SetCVar) == "function" then
        local ok = pcall(C_CVar.SetCVar, "damageMeterEnabled", "1")
        return ok and true or false
    end
    return false
end

local applyingBlizzDamageMeterVis = false
local blizzDamageMeterHiddenOnce = false
local hookedDamageMeterFrames = {}
local editModeHookInstalled = false

local pendingBlizzDamageMeterVis = false

---@param frame any
---@param hidden boolean
---@param visited table<any, boolean>
---@param inCombat boolean
local function setDamageMeterTreeHidden(frame, hidden, visited, inCombat)
    if not frame or type(frame) ~= "table" or visited[frame] then
        return
    end
    visited[frame] = true
    if frame.SetAlpha then
        pcall(frame.SetAlpha, frame, hidden and 0 or 1)
    end
    if inCombat then
        pendingBlizzDamageMeterVis = true
        return
    end
    if frame.EnableMouse then
        pcall(frame.EnableMouse, frame, not hidden)
    end
    if frame.EnableMouseWheel then
        pcall(frame.EnableMouseWheel, frame, not hidden)
    end
    if frame.GetChildren then
        local okKids, kids = pcall(function()
            return { frame:GetChildren() }
        end)
        if okKids and type(kids) == "table" then
            for i = 1, #kids do
                setDamageMeterTreeHidden(kids[i], hidden, visited, false)
            end
        end
    end
end

---@return table[]
local function collectBlizzardDamageMeterFrames()
    local frames = {}
    local seen = {}
    local function add(f)
        if type(f) == "table" and not seen[f] then
            seen[f] = true
            table.insert(frames, f)
        end
    end
    local root = _G["DamageMeter"]
    add(root)
    for i = 1, 8 do
        add(_G["DamageMeterSessionWindow" .. i])
    end
    if type(root) == "table" and type(root.sessionWindows) == "table" then
        for _, win in pairs(root.sessionWindows) do
            add(win)
        end
    end
    return frames
end

local function isEditModeOpen()
    local em = _G["EditModeManagerFrame"]
    if type(em) == "table" and em.IsShown then
        local ok, shown = pcall(em.IsShown, em)
        if ok and shown then
            return true
        end
    end
    return false
end

function Actions.ApplyBlizzardDamageMeterVisibility()
    if applyingBlizzDamageMeterVis then
        return
    end
    local wantHidden = (Store and Store.GetHideBlizzardDamageMeter and Store.GetHideBlizzardDamageMeter()) and true or false
    if not wantHidden and not blizzDamageMeterHiddenOnce then
        return
    end

    applyingBlizzDamageMeterVis = true

    local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
    if not inCombat then
        pendingBlizzDamageMeterVis = false
    end

    if wantHidden then
        blizzDamageMeterHiddenOnce = true
        -- Keep the 12.0 Damage Meter engine recording while its on-screen widget stays hidden
        if C_CVar and type(C_CVar.GetCVarBool) == "function" then
            local okVal, enabled = pcall(C_CVar.GetCVarBool, "damageMeterEnabled")
            if okVal and enabled == false then
                if inCombat then
                    pendingBlizzDamageMeterVis = true
                else
                    Actions.EnableDamageMeter()
                end
            end
        end
    end

    local effectiveHidden = wantHidden and (not isEditModeOpen())
    local frames = collectBlizzardDamageMeterFrames()
    local visited = {}
    for i = 1, #frames do
        setDamageMeterTreeHidden(frames[i], effectiveHidden, visited, inCombat)
    end

    if wantHidden and hooksecurefunc then
        local function reassert()
            if applyingBlizzDamageMeterVis then
                return
            end
            if not (Store and Store.GetHideBlizzardDamageMeter and Store.GetHideBlizzardDamageMeter()) then
                return
            end
            Actions.ApplyBlizzardDamageMeterVisibility()
        end
        for i = 1, #frames do
            local f = frames[i]
            if not hookedDamageMeterFrames[f] then
                hookedDamageMeterFrames[f] = true
                if f.Show then
                    pcall(hooksecurefunc, f, "Show", reassert)
                end
                if f.SetAlpha then
                    pcall(hooksecurefunc, f, "SetAlpha", reassert)
                end
            end
        end
        local em = _G["EditModeManagerFrame"]
        if not editModeHookInstalled and type(em) == "table" then
            editModeHookInstalled = true
            if em.Show then
                pcall(hooksecurefunc, em, "Show", reassert)
            end
            if em.Hide then
                pcall(hooksecurefunc, em, "Hide", reassert)
            end
        end
    end

    if not wantHidden and not inCombat then
        blizzDamageMeterHiddenOnce = false
    end
    applyingBlizzDamageMeterVis = false
end

function Actions.FlushDeferredDamageMeterVisibility()
    if not pendingBlizzDamageMeterVis then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        return
    end
    pendingBlizzDamageMeterVis = false
    Actions.ApplyBlizzardDamageMeterVisibility()
end

---@param partyId? string
---@return boolean
function Actions.ResetDamageMeter(partyId)
    local preferredActive = Store and Store.GetActiveParty and Store.GetActiveParty() or nil
    local target = (type(partyId) == "string" and partyId ~= "" and Store and Store.GetPartyById and Store.GetPartyById(partyId))
        or preferredActive
    if target then
        target.stats = nil
        target.backfilledStats = nil
    end
    local shouldResetBlizzard = (not partyId) or (target == preferredActive)
    if shouldResetBlizzard and C_DamageMeter and type(C_DamageMeter.ResetAllCombatSessions) == "function" then
        local ok = pcall(C_DamageMeter.ResetAllCombatSessions)
        return ok and true or false
    end
    return target ~= nil
end

---Resets the whole active party run: Blizzard Damage Meter sessions, saved stats snapshot, loot, and awards cutoff.
---@param partyId? string
---@return boolean ok
function Actions.ResetPartyRun(partyId)
    local cleared = Store and Store.ResetPartyRunData and Store.ResetPartyRunData(partyId) or false
    local meterReset = Actions.ResetDamageMeter and Actions.ResetDamageMeter(partyId) or false
    return cleared or meterReset
end

---@return boolean
function Actions.IsResetOnNewInstanceEnabled()
    if C_CVar and type(C_CVar.GetCVarBool) == "function" then
        local ok, val = pcall(C_CVar.GetCVarBool, "damageMeterResetOnNewInstance")
        if ok then
            return val and true or false
        end
    end
    return false
end

---@param enabled boolean
---@return boolean
function Actions.SetResetOnNewInstanceEnabled(enabled)
    if C_CVar and type(C_CVar.SetCVar) == "function" then
        local ok = pcall(C_CVar.SetCVar, "damageMeterResetOnNewInstance", enabled and "1" or "0")
        return ok and true or false
    end
    return false
end

---@param amount number
---@return string
function Actions.FormatStatAmount(amount)
    if type(amount) ~= "number" or isSecret(amount) then
        return "?"
    end
    local absVal = math.abs(amount)
    if absVal >= 1000000000 then
        return string.format("%.2fB", amount / 1000000000)
    elseif absVal >= 1000000 then
        return string.format("%.2fM", amount / 1000000)
    elseif absVal >= 10000 then
        return string.format("%.1fk", amount / 1000)
    elseif absVal >= 1000 then
        return string.format("%.2fk", amount / 1000)
    elseif absVal == math.floor(absVal) then
        return tostring(math.floor(amount))
    else
        return string.format("%.1f", amount)
    end
end

---@param seconds? number
---@return string
function Actions.FormatStatDuration(seconds)
    if type(seconds) ~= "number" or isSecret(seconds) or seconds <= 0 then
        return ""
    end
    local total = math.floor(seconds + 0.5)
    local mins = math.floor(total / 60)
    local secs = total % 60
    if mins >= 60 then
        local hrs = math.floor(mins / 60)
        mins = mins % 60
        return string.format("%dh %dm", hrs, mins)
    elseif mins > 0 then
        return string.format("%dm %02ds", mins, secs)
    end
    return string.format("%ds", secs)
end

---@return SquawkerDamageMeterSessionOption[]
function Actions.GetDamageMeterSessions()
    ---@type SquawkerDamageMeterSessionOption[]
    local out = {
        {
            key = "overall",
            kind = "type",
            sessionType = resolveSessionType("Overall", 0),
            label = "Overall",
        },
        {
            key = "current",
            kind = "type",
            sessionType = resolveSessionType("Current", 1),
            label = "Current",
        },
    }

    if C_DamageMeter and type(C_DamageMeter.GetAvailableCombatSessions) == "function" then
        local ok, rawList = pcall(C_DamageMeter.GetAvailableCombatSessions)
        if ok and type(rawList) == "table" then
            -- Most recent combat session first
            for i = #rawList, 1, -1 do
                local s = rawList[i]
                if type(s) == "table" then
                    local sid = rawget(s, "sessionID")
                    if not isSecret(sid) and type(sid) == "number" then
                        local rawName = rawget(s, "name")
                        local rawDur = rawget(s, "durationSeconds")
                        local label = "Fight #" .. tostring(sid)
                        if not isSecret(rawName) and type(rawName) == "string" and rawName ~= "" then
                            label = rawName
                        end
                        local dur = (not isSecret(rawDur) and type(rawDur) == "number" and rawDur > 0) and rawDur or nil
                        table.insert(out, {
                            key = "id:" .. tostring(sid),
                            kind = "id",
                            sessionID = sid,
                            label = label,
                            durationSeconds = dur,
                        })
                    end
                end
            end
        end
    end

    return out
end

---@param sessionKey? string
---@return SquawkerDamageMeterSessionOption
function Actions.ResolveDamageMeterSession(sessionKey)
    local sessions = Actions.GetDamageMeterSessions()
    if type(sessionKey) == "string" and sessionKey ~= "" then
        for i = 1, #sessions do
            if sessions[i].key == sessionKey then
                return sessions[i]
            end
        end
    end
    return sessions[1]
end

---@param sessionOpt SquawkerDamageMeterSessionOption
---@param metricKey? string
---@return SquawkerDamageMeterSessionData?
function Actions.GetDamageMeterSessionData(sessionOpt, metricKey)
    if not C_DamageMeter then
        return nil
    end
    local metric = Actions.GetPartyStatMetric(metricKey)
    local meterType = resolveDamageMeterType(metric.enumKey, metric.fallback)

    local ok, rawSession
    if sessionOpt and sessionOpt.kind == "id" and type(sessionOpt.sessionID) == "number" then
        if type(C_DamageMeter.GetCombatSessionFromID) ~= "function" then
            return nil
        end
        ok, rawSession = pcall(C_DamageMeter.GetCombatSessionFromID, sessionOpt.sessionID, meterType)
    else
        if type(C_DamageMeter.GetCombatSessionFromType) ~= "function" then
            return nil
        end
        local sType = (sessionOpt and sessionOpt.sessionType) or resolveSessionType("Overall", 0)
        ok, rawSession = pcall(C_DamageMeter.GetCombatSessionFromType, sType, meterType)
    end

    if not ok or type(rawSession) ~= "table" then
        return nil
    end

    local rawMax = rawget(rawSession, "maxAmount")
    local rawTotal = rawget(rawSession, "totalAmount")
    local rawDur = rawget(rawSession, "durationSeconds")
    local rawSources = rawget(rawSession, "combatSources")

    if rawDur == nil and sessionOpt and sessionOpt.kind == "type" and type(C_DamageMeter.GetSessionDurationSeconds) == "function" then
        local okDur, durVal = pcall(C_DamageMeter.GetSessionDurationSeconds, sessionOpt.sessionType or 0)
        if okDur then
            rawDur = durVal
        end
    end

    local durationSeconds = (not isSecret(rawDur) and type(rawDur) == "number" and rawDur > 0) and rawDur or nil
    local maxIsSecret = isSecret(rawMax)
    local totalIsSecret = isSecret(rawTotal)
    local anySecret = maxIsSecret or totalIsSecret

    ---@type SquawkerDamageMeterSourceRow[]
    local sources = {}
    if type(rawSources) == "table" then
        for i = 1, #rawSources do
            local src = rawSources[i]
            if type(src) == "table" then
                local rawGuid = rawget(src, "sourceGUID")
                local rawCreatureId = rawget(src, "sourceCreatureID")
                local rawName = rawget(src, "name")
                local rawClass = rawget(src, "classFilename")
                local rawSpecIcon = rawget(src, "specIconID")
                local rawAmt = rawget(src, "totalAmount")
                local rawRate = rawget(src, "amountPerSecond")
                local rawIsLocal = rawget(src, "isLocalPlayer")
                local rawDeathRecap = rawget(src, "deathRecapID")
                local rawDeathTime = rawget(src, "deathTimeSeconds")

                local guidIsSecret = isSecret(rawGuid)
                local nameIsSecret = isSecret(rawName)
                local amtIsSecret = isSecret(rawAmt)
                local rateIsSecret = isSecret(rawRate)

                if guidIsSecret or nameIsSecret or amtIsSecret or rateIsSecret then
                    anySecret = true
                end

                local classFilename = (not isSecret(rawClass) and type(rawClass) == "string" and rawClass ~= "") and rawClass or nil
                local specIconID = (not isSecret(rawSpecIcon) and type(rawSpecIcon) == "number" and rawSpecIcon > 0) and rawSpecIcon or nil
                local isLocalPlayer = (not isSecret(rawIsLocal) and rawIsLocal == true) and true or false
                local deathRecapID = (not isSecret(rawDeathRecap) and type(rawDeathRecap) == "number" and rawDeathRecap > 0) and rawDeathRecap or nil
                local deathTimeSeconds = (not isSecret(rawDeathTime) and type(rawDeathTime) == "number" and rawDeathTime > 0) and rawDeathTime or nil

                local playerKey = nil
                local stableKey = "idx:" .. tostring(i)
                if not guidIsSecret and type(rawGuid) == "string" and rawGuid ~= "" then
                    stableKey = "guid:" .. rawGuid
                end
                if not nameIsSecret and type(rawName) == "string" and rawName ~= "" then
                    if stableKey == ("idx:" .. tostring(i)) then
                        stableKey = "name:" .. rawName:lower()
                    end
                    if Util and Util.NormalizePlayer then
                        playerKey = Util.NormalizePlayer(rawName)
                    end
                end

                -- Skip zero-amount non-secret entries (except Deaths where deathTimeSeconds may matter)
                local skipZero = (not amtIsSecret) and (type(rawAmt) == "number") and (rawAmt <= 0) and (metric.key ~= "deaths")
                if not skipZero then
                    table.insert(sources, {
                        rank = #sources + 1,
                        key = stableKey,
                        playerKey = playerKey,
                        sourceGUID = rawGuid,
                        sourceCreatureID = rawCreatureId,
                        name = rawName,
                        classFilename = classFilename,
                        specIconID = specIconID,
                        totalAmount = rawAmt,
                        amountPerSecond = rawRate,
                        isLocalPlayer = isLocalPlayer,
                        deathRecapID = deathRecapID,
                        deathTimeSeconds = deathTimeSeconds,
                        guidIsSecret = guidIsSecret,
                        nameIsSecret = nameIsSecret,
                        amountIsSecret = amtIsSecret,
                        rateIsSecret = rateIsSecret,
                    })
                end
            end
        end
    end

    return {
        metric = metric,
        session = sessionOpt,
        durationSeconds = durationSeconds,
        maxAmount = rawMax,
        totalAmount = rawTotal,
        maxIsSecret = maxIsSecret,
        totalIsSecret = totalIsSecret,
        hasSecrets = anySecret,
        sources = sources,
    }
end

local spellMetaCache = {}
local spellMetaCachedApi = nil

---@param spellId integer
---@return string? name, any icon
local function getCachedSpellMeta(spellId)
    if C_Spell ~= spellMetaCachedApi then
        spellMetaCachedApi = C_Spell
        spellMetaCache = {}
    end
    local cached = spellMetaCache[spellId]
    if cached then
        return cached.name, cached.icon
    end
    local spellName = nil
    local spellIcon = nil
    if C_Spell then
        if type(C_Spell.GetSpellName) == "function" then
            local okN, n = pcall(C_Spell.GetSpellName, spellId)
            if okN and not isSecret(n) and type(n) == "string" and n ~= "" then
                spellName = n
            end
        end
        if type(C_Spell.GetSpellTexture) == "function" then
            local okT, tex = pcall(C_Spell.GetSpellTexture, spellId)
            if okT and not isSecret(tex) and tex ~= nil then
                spellIcon = tex
            end
        end
    end
    if spellName or spellIcon then
        spellMetaCache[spellId] = { name = spellName, icon = spellIcon }
    end
    return spellName, spellIcon
end

---@param sourceRow SquawkerDamageMeterSourceRow?
---@return string?
function Actions.ResolveStatSourcePlayerKey(sourceRow)
    if not sourceRow then
        return nil
    end
    if not sourceRow.guidIsSecret and type(sourceRow.sourceGUID) == "string" and sourceRow.sourceGUID ~= "" then
        if Store and Store.FindPlayerByGUID then
            local k = Store.FindPlayerByGUID(sourceRow.sourceGUID)
            if k then
                return k
            end
        end
    end
    if not sourceRow.nameIsSecret and type(sourceRow.name) == "string" and sourceRow.name ~= "" then
        if Store and Store.FindPlayerByName then
            local k = Store.FindPlayerByName(sourceRow.name)
            if k then
                return k
            end
        end
    end
    return sourceRow.playerKey
end

local DEATH_MELEE_ICON = "Interface\\Icons\\INV_Sword_04"
local DEATH_ENV_ICON = "Interface\\Icons\\Spell_Fire_Fire"

---@param envType? string
---@return string
local function formatEnvironmentalType(envType)
    if type(envType) ~= "string" or envType == "" then
        return "Environmental"
    end
    local lower = envType:lower()
    return lower:sub(1, 1):upper() .. lower:sub(2)
end

---Reads fatal/recent combat events for a death recap ID via C_DeathRecap and
---converts them into SquawkerDamageMeterSpellRow entries for drill-down display.
---@param recapID? number
---@param maxEvents? integer
---@return SquawkerDamageMeterSpellRow[]
function Actions.GetDeathRecapSpellRows(recapID, maxEvents)
    if isSecret(recapID) or type(recapID) ~= "number" or recapID <= 0 or not C_DeathRecap then
        return {}
    end
    if type(C_DeathRecap.HasRecapEvents) == "function" then
        local okHas, hasEvents = pcall(C_DeathRecap.HasRecapEvents, recapID)
        if not okHas or isSecret(hasEvents) or not hasEvents then
            return {}
        end
    end
    if type(C_DeathRecap.GetRecapEvents) ~= "function" then
        return {}
    end
    local okEv, rawEvents = pcall(C_DeathRecap.GetRecapEvents, recapID)
    if not okEv or isSecret(rawEvents) or type(rawEvents) ~= "table" or #rawEvents == 0 then
        return {}
    end

    local maxHealth = nil
    if type(C_DeathRecap.GetRecapMaxHealth) == "function" then
        local okMax, rawMaxHP = pcall(C_DeathRecap.GetRecapMaxHealth, recapID)
        if okMax and not isSecret(rawMaxHP) and type(rawMaxHP) == "number" and rawMaxHP > 0 then
            maxHealth = rawMaxHP
        end
    end

    local limit = (type(maxEvents) == "number" and maxEvents > 0) and maxEvents or 8
    local count = math.min(#rawEvents, limit)
    local parsed = {}
    local maxHit = 0
    local latestTs = nil
    local latestIdx = nil
    local anyFatal = false

    for i = 1, count do
        local ev = rawEvents[i]
        if type(ev) == "table" then
            local rawEvent = rawget(ev, "event")
            local rawSpellId = rawget(ev, "spellId")
            if rawSpellId == nil then
                rawSpellId = rawget(ev, "spellID")
            end
            local rawSpellName = rawget(ev, "spellName")
            local rawSourceName = rawget(ev, "sourceName")
            local rawAmount = rawget(ev, "amount")
            local rawOverkill = rawget(ev, "overkill")
            local rawCurrentHP = rawget(ev, "currentHP")
            local rawTs = rawget(ev, "timestamp")
            local rawEnv = rawget(ev, "environmentalType")

            local evType = (not isSecret(rawEvent) and type(rawEvent) == "string") and rawEvent or nil
            local spellId = (not isSecret(rawSpellId) and type(rawSpellId) == "number" and rawSpellId > 0) and rawSpellId or nil
            local sourceName = (not isSecret(rawSourceName) and type(rawSourceName) == "string" and rawSourceName ~= "") and rawSourceName or nil
            local amtIsSecret = isSecret(rawAmount)
            local amount = (not amtIsSecret and type(rawAmount) == "number") and math.abs(rawAmount) or 0
            local overkill = (not isSecret(rawOverkill) and type(rawOverkill) == "number" and rawOverkill > 0) and rawOverkill or nil
            local currentHP = (not isSecret(rawCurrentHP) and type(rawCurrentHP) == "number") and math.max(0, rawCurrentHP) or nil
            local ts = (not isSecret(rawTs) and type(rawTs) == "number") and rawTs or nil
            local envType = (not isSecret(rawEnv) and type(rawEnv) == "string" and rawEnv ~= "") and rawEnv or nil

            local spellName = (not isSecret(rawSpellName) and type(rawSpellName) == "string" and rawSpellName ~= "") and rawSpellName or nil
            local spellIcon = nil
            if spellId then
                local cachedName, cachedIcon = getCachedSpellMeta(spellId)
                spellName = spellName or cachedName
                spellIcon = cachedIcon
            end
            if not spellName then
                if evType == "SWING_DAMAGE" then
                    spellName = "Melee"
                elseif evType == "ENVIRONMENTAL_DAMAGE" or envType then
                    spellName = formatEnvironmentalType(envType)
                elseif spellId then
                    spellName = "Spell #" .. tostring(spellId)
                else
                    spellName = "Fatal Hit"
                end
            end
            if not spellIcon then
                if evType == "SWING_DAMAGE" then
                    spellIcon = DEATH_MELEE_ICON
                elseif evType == "ENVIRONMENTAL_DAMAGE" or envType then
                    spellIcon = DEATH_ENV_ICON
                end
            end

            local isFatal = (overkill ~= nil)
                or (evType == "SPELL_INSTAKILL")
                or (currentHP ~= nil and currentHP <= 0)
            if isFatal then
                anyFatal = true
            end
            if amount > maxHit then
                maxHit = amount
            end
            local entryIdx = #parsed + 1
            if ts ~= nil and (latestTs == nil or ts > latestTs) then
                latestTs = ts
                latestIdx = entryIdx
            end

            local displayAmount
            if amtIsSecret then
                displayAmount = rawAmount
            else
                displayAmount = amount
            end

            table.insert(parsed, {
                spellID = spellId,
                name = spellName,
                icon = spellIcon,
                sourceName = sourceName,
                totalAmount = displayAmount,
                amountIsSecret = amtIsSecret,
                overkillAmount = overkill,
                currentHP = currentHP,
                maxHealth = maxHealth,
                timestamp = ts,
                isDeadly = isFatal,
            })
        end
    end

    if #parsed == 0 then
        return {}
    end

    if not anyFatal then
        parsed[latestIdx or 1].isDeadly = true
    end

    local barMax = (maxHealth and maxHealth > maxHit) and maxHealth or maxHit
    ---@type SquawkerDamageMeterSpellRow[]
    local out = {}
    for i = 1, #parsed do
        local p = parsed[i]
        local relTime = (latestTs ~= nil and p.timestamp ~= nil) and (p.timestamp - latestTs) or nil
        table.insert(out, {
            spellID = p.spellID,
            name = p.name,
            icon = p.icon,
            totalAmount = p.totalAmount,
            amountPerSecond = nil,
            maxAmount = barMax,
            sourceTotal = maxHealth or maxHit,
            overkillAmount = p.overkillAmount,
            isAvoidable = false,
            isDeadly = p.isDeadly,
            isDeathRecap = true,
            sourceName = p.sourceName,
            currentHP = p.currentHP,
            maxHealth = p.maxHealth,
            relativeTime = relTime,
            amountIsSecret = p.amountIsSecret,
            rateIsSecret = false,
        })
    end

    return out
end

---@param sessionOpt SquawkerDamageMeterSessionOption
---@param metricKey? string
---@param source SquawkerDamageMeterSourceRow
---@param maxSpells? integer
---@return SquawkerDamageMeterSpellRow[]
function Actions.GetDamageMeterSourceSpells(sessionOpt, metricKey, source, maxSpells)
    if not source then
        return {}
    end
    local metric = Actions.GetPartyStatMetric(metricKey)
    if metric.key == "deaths" and type(source.deathRecapID) == "number" and source.deathRecapID > 0 then
        local recapRows = Actions.GetDeathRecapSpellRows(source.deathRecapID, maxSpells)
        if #recapRows > 0 then
            return recapRows
        end
    end
    if not C_DamageMeter then
        return {}
    end
    local meterType = resolveDamageMeterType(metric.enumKey, metric.fallback)

    local ok, rawDetail
    if sessionOpt and sessionOpt.kind == "id" and type(sessionOpt.sessionID) == "number" then
        if type(C_DamageMeter.GetCombatSessionSourceFromID) ~= "function" then
            return {}
        end
        ok, rawDetail = pcall(
            C_DamageMeter.GetCombatSessionSourceFromID,
            sessionOpt.sessionID,
            meterType,
            source.sourceGUID,
            source.sourceCreatureID
        )
    else
        if type(C_DamageMeter.GetCombatSessionSourceFromType) ~= "function" then
            return {}
        end
        local sType = (sessionOpt and sessionOpt.sessionType) or resolveSessionType("Overall", 0)
        ok, rawDetail = pcall(
            C_DamageMeter.GetCombatSessionSourceFromType,
            sType,
            meterType,
            source.sourceGUID,
            source.sourceCreatureID
        )
    end

    if not ok or type(rawDetail) ~= "table" then
        return {}
    end

    local rawSpells = rawget(rawDetail, "combatSpells")
    local rawMax = rawget(rawDetail, "maxAmount")
    local rawTotal = rawget(rawDetail, "totalAmount")
    if type(rawSpells) ~= "table" then
        return {}
    end

    ---@type SquawkerDamageMeterSpellRow[]
    local out = {}
    for i = 1, #rawSpells do
        if maxSpells and #out >= maxSpells then
            break
        end
        local sp = rawSpells[i]
        if type(sp) == "table" then
            local rawSpellId = rawget(sp, "spellID")
            local rawAmt = rawget(sp, "totalAmount")
            local rawRate = rawget(sp, "amountPerSecond")
            local rawOverkill = rawget(sp, "overkillAmount")
            local rawAvoid = rawget(sp, "isAvoidable")
            local rawDeadly = rawget(sp, "isDeadly")
            local rawCreature = rawget(sp, "creatureName")

            local amtIsSecret = isSecret(rawAmt)
            local skipZero = (not amtIsSecret) and (type(rawAmt) == "number") and (rawAmt <= 0)
            if not skipZero then
                local spellId = (not isSecret(rawSpellId) and type(rawSpellId) == "number" and rawSpellId > 0) and rawSpellId or nil
                local rateIsSecret = isSecret(rawRate)

                local spellName, spellIcon = nil, nil
                if spellId then
                    spellName, spellIcon = getCachedSpellMeta(spellId)
                end
                if not spellName then
                    if not isSecret(rawCreature) and type(rawCreature) == "string" and rawCreature ~= "" then
                        spellName = rawCreature
                    elseif spellId then
                        spellName = "Spell #" .. tostring(spellId)
                    else
                        spellName = "Unknown Spell"
                    end
                end

                table.insert(out, {
                    spellID = spellId,
                    name = spellName,
                    icon = spellIcon,
                    totalAmount = rawAmt,
                    amountPerSecond = rawRate,
                    maxAmount = rawMax,
                    sourceTotal = rawTotal,
                    overkillAmount = (not isSecret(rawOverkill) and type(rawOverkill) == "number" and rawOverkill > 0) and rawOverkill or nil,
                    isAvoidable = (not isSecret(rawAvoid) and rawAvoid == true) and true or false,
                    isDeadly = (not isSecret(rawDeadly) and rawDeadly == true) and true or false,
                    amountIsSecret = amtIsSecret,
                    rateIsSecret = rateIsSecret,
                })
            end
        end
    end

    return out
end

---@param sessionData SquawkerDamageMeterSessionData?
---@param limit? integer
---@return string[] lines, string? errorReason
function Actions.BuildDamageMeterReportLines(sessionData, limit)
    if not sessionData or not sessionData.sources or #sessionData.sources == 0 then
        return {}, "No combat stats to report."
    end
    if sessionData.hasSecrets then
        return {}, "Combat values are restricted during combat. Wait until combat ends to share."
    end

    local metric = sessionData.metric or METRIC_DEFS[1]
    local sessLabel = (sessionData.session and sessionData.session.label) or "Overall"
    local durText = Actions.FormatStatDuration(sessionData.durationSeconds)
    local header = "Squawker Stats - " .. metric.label .. " (" .. sessLabel .. (durText ~= "" and (", " .. durText) or "") .. "):"

    local lines = { header }
    local maxRows = math.min(#sessionData.sources, limit or 5)
    local grandTotal = (type(sessionData.totalAmount) == "number" and sessionData.totalAmount > 0) and sessionData.totalAmount or 0

    for i = 1, maxRows do
        local src = sessionData.sources[i]
        local name = (type(src.name) == "string" and src.name ~= "") and Util.StripRealm(src.name) or "Unknown"
        local amtStr = Actions.FormatStatAmount(src.totalAmount)
        local extras = {}
        if metric.showRate and type(src.amountPerSecond) == "number" and src.amountPerSecond > 0 then
            table.insert(extras, Actions.FormatStatAmount(src.amountPerSecond) .. "/s")
        end
        if grandTotal > 0 and type(src.totalAmount) == "number" then
            table.insert(extras, string.format("%.1f%%", (src.totalAmount / grandTotal) * 100))
        end
        local suffix = (#extras > 0) and (" (" .. table.concat(extras, ", ") .. ")") or ""
        table.insert(lines, string.format("%d. %s - %s%s", i, name, amtStr, suffix))
    end

    return lines, nil
end

---@param sessionData SquawkerDamageMeterSessionData?
---@param limit? integer
---@return boolean sent, string? errorReason
function Actions.ReportDamageMeterToParty(sessionData, limit)
    local lines, err = Actions.BuildDamageMeterReportLines(sessionData, limit)
    if err or #lines == 0 then
        return false, err or "Nothing to report."
    end
    if not Actions.SendGroupChat then
        return false, "Group chat sender unavailable."
    end
    for i = 1, #lines do
        if not Actions.SendGroupChat(lines[i]) then
            return false, "You must be in a party or raid to share stats."
        end
    end
    return true, nil
end

local MAX_SNAPSHOT_SOURCES = 40
local MAX_SNAPSHOT_SPELLS = 6
local MAX_ARCHIVED_SESSIONS = 15
local MAX_ARCHIVED_SPLIT_SPELLS = 4

---@param sessionOpt SquawkerDamageMeterSessionOption
---@param maxSpells integer
---@return table<string, SquawkerPartyStatsMetricSnapshot> metricsOut, boolean anyMetric, number? bestDuration
local function snapshotMetricsForSession(sessionOpt, maxSpells)
    ---@type table<string, SquawkerPartyStatsMetricSnapshot>
    local metricsOut = {}
    local anyMetric = false
    local bestDuration = sessionOpt.durationSeconds

    for mIdx = 1, #METRIC_DEFS do
        local mDef = METRIC_DEFS[mIdx]
        local data = Actions.GetDamageMeterSessionData(sessionOpt, mDef.key)
        if data and not data.hasSecrets and data.sources and #data.sources > 0 then
            local maxAmt = (type(data.maxAmount) == "number") and data.maxAmount or 0
            local totalAmt = (type(data.totalAmount) == "number") and data.totalAmount or 0
            if data.durationSeconds and (not bestDuration or data.durationSeconds > bestDuration) then
                bestDuration = data.durationSeconds
            end

            ---@type SquawkerPartyStatsSourceSnapshot[]
            local srcList = {}
            local count = math.min(#data.sources, MAX_SNAPSHOT_SOURCES)
            for sIdx = 1, count do
                local src = data.sources[sIdx]
                if not src.nameIsSecret and not src.amountIsSecret and type(src.totalAmount) == "number" then
                    ---@type SquawkerPartyStatsSpellSnapshot[]
                    local savedSpells = {}
                    if maxSpells > 0 then
                        local rawSpells = Actions.GetDamageMeterSourceSpells(sessionOpt, mDef.key, src, maxSpells)
                        local spCount = math.min(#rawSpells, maxSpells)
                        for k = 1, spCount do
                            local sp = rawSpells[k]
                            if not sp.amountIsSecret and type(sp.totalAmount) == "number" then
                                table.insert(savedSpells, {
                                    spellID = sp.spellID,
                                    name = sp.name,
                                    icon = sp.icon,
                                    totalAmount = sp.totalAmount,
                                    amountPerSecond = (not sp.rateIsSecret and type(sp.amountPerSecond) == "number") and sp.amountPerSecond or nil,
                                    overkillAmount = sp.overkillAmount,
                                    isAvoidable = sp.isAvoidable or nil,
                                    isDeadly = sp.isDeadly or nil,
                                    isDeathRecap = sp.isDeathRecap or nil,
                                    sourceName = sp.sourceName,
                                    currentHP = sp.currentHP,
                                    maxHealth = sp.maxHealth,
                                    relativeTime = sp.relativeTime,
                                })
                            end
                        end
                    end

                    table.insert(srcList, {
                        key = src.key,
                        playerKey = src.playerKey,
                        name = (type(src.name) == "string" and src.name ~= "") and src.name or "Unknown",
                        classFilename = src.classFilename,
                        specIconID = src.specIconID,
                        totalAmount = src.totalAmount,
                        amountPerSecond = (not src.rateIsSecret and type(src.amountPerSecond) == "number") and src.amountPerSecond or nil,
                        isLocalPlayer = src.isLocalPlayer or nil,
                        deathTimeSeconds = src.deathTimeSeconds,
                        spells = (#savedSpells > 0) and savedSpells or nil,
                    })
                end
            end

            if #srcList > 0 then
                metricsOut[mDef.key] = {
                    maxAmount = maxAmt,
                    totalAmount = totalAmt,
                    durationSeconds = data.durationSeconds,
                    sources = srcList,
                }
                anyMetric = true
            end
        end
    end

    return metricsOut, anyMetric, bestDuration
end

---Captures a non-secret Overall snapshot plus recent per-fight splits onto the active party thread.
---@param party? SquawkerPartyThread
---@return boolean saved
function Actions.SnapshotActivePartyStats(party)
    local target = party or (Store and Store.GetActiveParty and Store.GetActiveParty() or nil)
    if not target or not C_DamageMeter then
        return false
    end

    local overallOpt = {
        key = "overall",
        kind = "type",
        sessionType = resolveSessionType("Overall", 0),
        label = "Overall",
    }

    local metricsOut, anyMetric, bestDuration = snapshotMetricsForSession(overallOpt, MAX_SNAPSHOT_SPELLS)
    if not anyMetric then
        return false
    end

    ---@type table<string, SquawkerPartyStatsSessionSnapshot>
    local cachedByKey = {}
    if type(target.stats) == "table" and type(target.stats.sessions) == "table" then
        for i = 1, #target.stats.sessions do
            local prev = target.stats.sessions[i]
            if type(prev) == "table" and type(prev.key) == "string" and prev.key ~= "" and type(prev.metrics) == "table" then
                cachedByKey[prev.key] = prev
            end
        end
    end

    ---@type SquawkerPartyStatsSessionSnapshot[]
    local savedSessions = {}
    local allSessions = Actions.GetDamageMeterSessions()
    local seenIdSessions = 0
    for i = 1, #allSessions do
        if #savedSessions >= MAX_ARCHIVED_SESSIONS then
            break
        end
        local sOpt = allSessions[i]
        if sOpt and sOpt.kind == "id" and type(sOpt.sessionID) == "number" then
            seenIdSessions = seenIdSessions + 1
            local optLabel = sOpt.label or ("Fight #" .. tostring(sOpt.sessionID))
            local cached = cachedByKey[sOpt.key]
            local durMatches = (sOpt.durationSeconds == nil)
                or (cached ~= nil and type(cached.durationSeconds) == "number" and type(sOpt.durationSeconds) == "number" and cached.durationSeconds >= sOpt.durationSeconds)
            -- Reuse already-snapshotted historical fights whose label & duration haven't grown;
            -- always refresh the most recent fight (seenIdSessions == 1) in case final ticks landed.
            local canReuse = (seenIdSessions > 1)
                and cached ~= nil
                and cached.label == optLabel
                and durMatches
            if canReuse then
                table.insert(savedSessions, cached)
            else
                local splitMetrics, hasSplit, splitDur = snapshotMetricsForSession(sOpt, MAX_ARCHIVED_SPLIT_SPELLS)
                if hasSplit then
                    table.insert(savedSessions, {
                        key = sOpt.key,
                        sessionID = sOpt.sessionID,
                        label = optLabel,
                        durationSeconds = splitDur or sOpt.durationSeconds,
                        metrics = splitMetrics,
                    })
                end
            end
        end
    end

    target.stats = {
        updatedAt = time and time() or 0,
        durationSeconds = bestDuration,
        metrics = metricsOut,
        sessions = (#savedSessions > 0) and savedSessions or nil,
    }
    return true
end

---Returns selectable combat session options for an archived party's saved stats snapshot.
---@param party? SquawkerPartyThread
---@return SquawkerDamageMeterSessionOption[]
function Actions.GetArchivedPartyStatSessions(party)
    if not party or type(party.stats) ~= "table" or type(party.stats.metrics) ~= "table" then
        return {}
    end
    ---@type SquawkerDamageMeterSessionOption[]
    local out = {
        {
            key = "archived",
            kind = "type",
            label = "Run Overall",
            durationSeconds = party.stats.durationSeconds,
        },
    }
    if type(party.stats.sessions) == "table" then
        for i = 1, #party.stats.sessions do
            local s = party.stats.sessions[i]
            if type(s) == "table" and type(s.key) == "string" and s.key ~= "" and type(s.metrics) == "table" then
                table.insert(out, {
                    key = s.key,
                    kind = "id",
                    sessionID = s.sessionID,
                    label = (type(s.label) == "string" and s.label ~= "") and s.label or ("Fight #" .. tostring(s.sessionID or i)),
                    durationSeconds = s.durationSeconds,
                })
            end
        end
    end
    return out
end

---Builds a renderable SquawkerDamageMeterSessionData from an archived party's saved stats snapshot.
---@param party? SquawkerPartyThread
---@param metricKey? string
---@param sessionKey? string
---@return SquawkerDamageMeterSessionData?
function Actions.GetArchivedPartyStatsData(party, metricKey, sessionKey)
    if not party or type(party.stats) ~= "table" or type(party.stats.metrics) ~= "table" then
        return nil
    end

    local metricsMap = party.stats.metrics
    local sessionOpt = {
        key = "archived",
        kind = "type",
        label = "Run Overall",
        durationSeconds = party.stats.durationSeconds,
    }
    local fallbackDuration = party.stats.durationSeconds

    if type(sessionKey) == "string" and sessionKey ~= "" and sessionKey ~= "archived" and sessionKey ~= "overall" and type(party.stats.sessions) == "table" then
        for i = 1, #party.stats.sessions do
            local s = party.stats.sessions[i]
            if type(s) == "table" and s.key == sessionKey and type(s.metrics) == "table" then
                metricsMap = s.metrics
                fallbackDuration = s.durationSeconds
                sessionOpt = {
                    key = s.key,
                    kind = "id",
                    sessionID = s.sessionID,
                    label = (type(s.label) == "string" and s.label ~= "") and s.label or ("Fight #" .. tostring(s.sessionID or i)),
                    durationSeconds = s.durationSeconds,
                }
                break
            end
        end
    end

    local metric = Actions.GetPartyStatMetric(metricKey)
    local snap = metricsMap[metric.key]
    if type(snap) ~= "table" or type(snap.sources) ~= "table" or #snap.sources == 0 then
        return {
            metric = metric,
            session = sessionOpt,
            durationSeconds = fallbackDuration,
            maxAmount = 0,
            totalAmount = 0,
            maxIsSecret = false,
            totalIsSecret = false,
            hasSecrets = false,
            isArchived = true,
            sources = {},
        }
    end

    ---@type SquawkerDamageMeterSourceRow[]
    local sources = {}
    for i = 1, #snap.sources do
        local s = snap.sources[i]
        table.insert(sources, {
            rank = i,
            key = s.key or ("arch:" .. tostring(i)),
            playerKey = s.playerKey,
            name = s.name or "Unknown",
            classFilename = s.classFilename,
            specIconID = s.specIconID,
            totalAmount = s.totalAmount or 0,
            amountPerSecond = s.amountPerSecond,
            isLocalPlayer = s.isLocalPlayer and true or false,
            deathTimeSeconds = s.deathTimeSeconds,
            guidIsSecret = false,
            nameIsSecret = false,
            amountIsSecret = false,
            rateIsSecret = false,
            archivedSpells = s.spells,
        })
    end

    return {
        metric = metric,
        session = sessionOpt,
        durationSeconds = snap.durationSeconds or fallbackDuration,
        maxAmount = snap.maxAmount or 0,
        totalAmount = snap.totalAmount or 0,
        maxIsSecret = false,
        totalIsSecret = false,
        hasSecrets = false,
        isArchived = true,
        sources = sources,
    }
end

---@param source? SquawkerDamageMeterSourceRow
---@return SquawkerDamageMeterSpellRow[]
function Actions.GetArchivedSourceSpells(source)
    if not source or type(source.archivedSpells) ~= "table" then
        return {}
    end
    local maxAmt = 0
    local maxHP = nil
    for i = 1, #source.archivedSpells do
        local sp = source.archivedSpells[i]
        local amt = sp.totalAmount or 0
        if amt > maxAmt then
            maxAmt = amt
        end
        if type(sp.maxHealth) == "number" and (not maxHP or sp.maxHealth > maxHP) then
            maxHP = sp.maxHealth
        end
    end
    local barMax = (maxHP and maxHP > maxAmt) and maxHP or maxAmt
    ---@type SquawkerDamageMeterSpellRow[]
    local out = {}
    for i = 1, #source.archivedSpells do
        local sp = source.archivedSpells[i]
        table.insert(out, {
            spellID = sp.spellID,
            name = sp.name or "Spell",
            icon = sp.icon,
            totalAmount = sp.totalAmount or 0,
            amountPerSecond = sp.amountPerSecond,
            maxAmount = sp.isDeathRecap and barMax or maxAmt,
            sourceTotal = sp.isDeathRecap and (maxHP or maxAmt) or source.totalAmount,
            overkillAmount = sp.overkillAmount,
            isAvoidable = sp.isAvoidable and true or false,
            isDeadly = sp.isDeadly and true or false,
            isDeathRecap = sp.isDeathRecap and true or nil,
            sourceName = sp.sourceName,
            currentHP = sp.currentHP,
            maxHealth = sp.maxHealth,
            relativeTime = sp.relativeTime,
            amountIsSecret = false,
            rateIsSecret = false,
        })
    end
    return out
end
