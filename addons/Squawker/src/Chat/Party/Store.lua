---@type string, SquawkerNS
local _, ns = ...

local Config = ns.Config
local Util = ns.Util
local Store = ns.Store
local Safe = POBCore.Safe

---@return string? zoneName, boolean isInstanceDungeon
local function getCurrentGroupZone()
    if IsInInstance then
        local inInst, instType = IsInInstance()
        if inInst and (instType == "party" or instType == "raid" or instType == "pvp" or instType == "scenario" or instType == "arena") then
            local instName = Safe.TryString(GetInstanceInfo)
            if instName then
                return instName, true
            end
        end
    end
    local zone = Safe.TryString(GetRealZoneText) or Safe.TryString(GetZoneText)
    if zone then
        return zone, false
    end
    return nil, false
end

---@param thread SquawkerPartyThread
local function dedupePartyMembers(thread)
    if not thread or type(thread.members) ~= "table" then
        return
    end
    local db = Store.GetDB()

    local function preferSecond(a, b)
        local aKeyPlaceholder = Store.IsPlaceholderName(a.key)
        local bKeyPlaceholder = Store.IsPlaceholderName(b.key)
        if aKeyPlaceholder ~= bKeyPlaceholder then
            return aKeyPlaceholder
        end
        local aName = a.name or a.key or ""
        local bName = b.name or b.key or ""
        local aPlaceholder = Store.IsPlaceholderName(aName)
        local bPlaceholder = Store.IsPlaceholderName(bName)
        if aPlaceholder ~= bPlaceholder then
            return aPlaceholder
        end
        local aSpace = aName:find(" ", 1, true) ~= nil
        local bSpace = bName:find(" ", 1, true) ~= nil
        if bSpace and not aSpace then
            return true
        end
        if aSpace and not bSpace then
            return false
        end
        return #bName > #aName
    end

    local function mergeInto(dst, src)
        dst.name = Store.PickBestDisplayName(dst.name, src.name or "")
        if src.class and not dst.class then
            dst.class = src.class
        end
        if src.guid and not dst.guid then
            dst.guid = src.guid
        end
        if src.race and not dst.race then
            dst.race = src.race
        end
        if src.sex and not dst.sex then
            dst.sex = src.sex
        end
        if src.level and src.level > 0 and (not dst.level or dst.level <= 0) then
            dst.level = src.level
        end
        if src.isLeader then
            dst.isLeader = true
        end
        if src.isAssistant then
            dst.isAssistant = true
        end
        if src.subgroup and not dst.subgroup then
            dst.subgroup = src.subgroup
        end
        if src.raidTarget and not dst.raidTarget then
            dst.raidTarget = src.raidTarget
        end
        if src.role and not dst.role then
            dst.role = src.role
        end
        if src.zone and not dst.zone then
            dst.zone = src.zone
        end
        if src.isDead ~= nil then
            dst.isDead = src.isDead and true or nil
        end
        if src.isGhost ~= nil then
            dst.isGhost = src.isGhost and true or nil
        end
        if not src.left then
            dst.left = nil
        end
        if src.offline ~= nil then
            dst.offline = src.offline and true or nil
        end
    end

    -- Backfill GUIDs and repair placeholder display names (e.g. "Unknown") from db.players or key
    local rekeyPlaceholder = {}
    for key, m in pairs(thread.members) do
        local p = db and db.players and db.players[key] or nil
        if not m.guid and p and p.guid then
            m.guid = p.guid
        end
        local byGuidKey, byGuidPlayer = nil, nil
        if m.guid then
            byGuidKey, byGuidPlayer = Store.FindPlayerByGUID(m.guid)
        end
        if Store.IsPlaceholderName(m.name) then
            local resolved = nil
            if p and not Store.IsPlaceholderName(p.name) then
                resolved = p.name
            elseif byGuidPlayer and not Store.IsPlaceholderName(byGuidPlayer.name) then
                resolved = byGuidPlayer.name
            end
            if (not resolved) and not Store.IsPlaceholderName(key) then
                resolved = key
            end
            if resolved then
                m.name = resolved
            end
        end
        if Store.IsPlaceholderName(key) and byGuidKey and not Store.IsPlaceholderName(byGuidKey) then
            rekeyPlaceholder[key] = byGuidKey
        end
    end
    for oldKey, newKey in pairs(rekeyPlaceholder) do
        local oldMember = thread.members[oldKey]
        if oldMember then
            local existing = thread.members[newKey]
            if existing then
                mergeInto(existing, oldMember)
            else
                oldMember.key = newKey
                thread.members[newKey] = oldMember
            end
            thread.members[oldKey] = nil
        end
    end

    -- 1. Merge entries sharing the same GUID or both matching self
    ---@type table<string, string>
    local byGuid = {}
    local selfWinnerKey = nil
    local toDelete = {}

    for key, m in pairs(thread.members) do
        local p = db and db.players and db.players[key] or nil
        local selfCheckObj = (type(m.guid) == "string" and m.guid ~= "") and m or p
        if Util.IsSelfPlayer(key, selfCheckObj) then
            if not selfWinnerKey then
                selfWinnerKey = key
            else
                local winner = thread.members[selfWinnerKey]
                if preferSecond(winner, m) then
                    mergeInto(m, winner)
                    toDelete[selfWinnerKey] = true
                    selfWinnerKey = key
                else
                    mergeInto(winner, m)
                    toDelete[key] = true
                end
            end
        elseif type(m.guid) == "string" and m.guid ~= "" then
            local prevKey = byGuid[m.guid]
            if not prevKey then
                byGuid[m.guid] = key
            else
                local prev = thread.members[prevKey]
                if preferSecond(prev, m) then
                    mergeInto(m, prev)
                    toDelete[prevKey] = true
                    byGuid[m.guid] = key
                else
                    mergeInto(prev, m)
                    toDelete[key] = true
                end
            end
        end
    end

    for key in pairs(toDelete) do
        thread.members[key] = nil
    end

    -- 2. Merge first-name-only UnitName() entries (e.g. "Aria") into full surname entries (e.g. "Aria Thornfield")
    -- O(M) index by lowercase first word of multi-word names
    local fullByFirstWord = {}
    for fullKey, fullM in pairs(thread.members) do
        local fName = fullM.name or fullKey
        local firstWord = fName:match("^([^%s]+)%s+")
        if firstWord then
            local fwLower = firstWord:lower()
            local bucket = fullByFirstWord[fwLower]
            if not bucket then
                bucket = {}
                fullByFirstWord[fwLower] = bucket
            end
            table.insert(bucket, { key = fullKey, member = fullM })
        end
    end

    local shortDeletes = {}
    for shortKey, shortM in pairs(thread.members) do
        local sName = shortM.name or shortKey
        if not sName:find(" ", 1, true) then
            local candidates = fullByFirstWord[sName:lower()]
            if candidates then
                for i = 1, #candidates do
                    local cand = candidates[i]
                    if cand.key ~= shortKey and not shortDeletes[cand.key] then
                        local fullM = cand.member
                        local classOk = (not shortM.class) or (not fullM.class) or (shortM.class == fullM.class)
                        if classOk then
                            mergeInto(fullM, shortM)
                            shortDeletes[shortKey] = true
                            break
                        end
                    end
                end
            end
        end
    end

    for key in pairs(shortDeletes) do
        thread.members[key] = nil
    end

    -- 3. Merge duplicate entries sharing the same lowercase display name (e.g. realm-suffix / missing-GUID variants)
    local byName = {}
    local nameDeletes = {}
    for key, m in pairs(thread.members) do
        local nameLower = (type(m.name) == "string" and m.name ~= "") and m.name:lower() or key:lower()
        local bucket = byName[nameLower]
        if not bucket then
            byName[nameLower] = { key }
        else
            local matchedIdx = nil
            for i = 1, #bucket do
                local prevKey = bucket[i]
                local prev = thread.members[prevKey]
                local guidConflict = prev and prev.guid and m.guid and (prev.guid ~= m.guid)
                local classOk = prev and ((not prev.class) or (not m.class) or (prev.class == m.class))
                if prev and (not guidConflict) and classOk then
                    matchedIdx = i
                    if preferSecond(prev, m) then
                        mergeInto(m, prev)
                        nameDeletes[prevKey] = true
                        bucket[i] = key
                    else
                        mergeInto(prev, m)
                        nameDeletes[key] = true
                    end
                    break
                end
            end
            if not matchedIdx then
                table.insert(bucket, key)
            end
        end
    end
    for key in pairs(nameDeletes) do
        thread.members[key] = nil
    end
end

---@param thread SquawkerPartyThread
local function snapshotGroupMembers(thread)
    local db = Store.GetDB()
    if not thread or not db then
        return
    end
    thread.members = thread.members or {}

    local units = { "player" }
    ---@type table<string, integer>
    local raidSubgroupByUnit = {}
    ---@type table<string, string>
    local raidZoneByUnit = {}
    ---@type table<string, boolean>
    local raidDeadByUnit = {}
    ---@type table<string, string>
    local raidRoleByUnit = {}
    if IsInRaid and IsInRaid() then
        local getRaidInfo = _G["GetRaidRosterInfo"]
        for i = 1, 40 do
            local u = "raid" .. i
            table.insert(units, u)
            if type(getRaidInfo) == "function" then
                local okInfo, _, _, subgroup, _, _, _, zone, _, isDead, _, _, combatRole = pcall(getRaidInfo, i)
                if okInfo then
                    if not Safe.IsSecret(subgroup) and type(subgroup) == "number" and subgroup >= 1 and subgroup <= 8 then
                        raidSubgroupByUnit[u] = subgroup
                    end
                    if not Safe.IsSecret(zone) and type(zone) == "string" and zone ~= "" then
                        raidZoneByUnit[u] = zone
                    end
                    if not Safe.IsSecret(isDead) and isDead == true then
                        raidDeadByUnit[u] = true
                    end
                    if not Safe.IsSecret(combatRole) and (combatRole == "TANK" or combatRole == "HEALER" or combatRole == "DAMAGER") then
                        raidRoleByUnit[u] = combatRole
                    end
                end
            end
        end
    elseif IsInGroup and IsInGroup() then
        for i = 1, 4 do
            table.insert(units, "party" .. i)
        end
    end

    local selfZone = getCurrentGroupZone()

    local presentKeys = {}
    local presentGuids = {}
    local sawSecret = false
    local sawUnresolved = false
    local snapshotCount = 0

    for i = 1, #units do
        local unit = units[i]
        if UnitExists and UnitExists(unit) then
            local uName, uRealm = UnitName(unit)
            local _, classToken = UnitClass(unit)
            local guid = UnitGUID and UnitGUID(unit) or nil
            if Safe.HasAnySecret(uName, uRealm, classToken, guid) then
                sawSecret = true
            elseif type(uName) == "string" and uName ~= "" then
                local validGuid = (type(guid) == "string" and guid ~= "") and guid or nil
                local uNameIsPlaceholder = Store.IsPlaceholderName(uName)
                local full = (not uNameIsPlaceholder)
                    and ((type(uRealm) == "string" and uRealm ~= "") and (uName .. "-" .. uRealm) or uName)
                    or nil
                -- Prefer GetPlayerInfoByGUID so WoW: Forever surnames are preserved even for non-friends
                if validGuid then
                    local okG, _, _, _, _, _, infoName, infoRealm = Safe.TryCall(GetPlayerInfoByGUID, validGuid)
                    if okG and type(infoName) == "string" and not Store.IsPlaceholderName(infoName) then
                        local bestName = uNameIsPlaceholder and infoName or Store.PickBestDisplayName(uName, infoName)
                        local realm = (type(infoRealm) == "string" and infoRealm ~= "") and infoRealm or uRealm
                        full = (type(realm) == "string" and realm ~= "") and (bestName .. "-" .. realm) or bestName
                    end
                end
                local memberKey, displayName = nil, nil
                if full then
                    memberKey, displayName = Util.NormalizePlayer(full)
                end
                if validGuid then
                    local existingKey, existingPlayer = Store.FindPlayerByGUID(validGuid)
                    if existingKey and existingPlayer then
                        memberKey = existingKey
                        displayName = displayName
                            and Store.PickBestDisplayName(existingPlayer.name, displayName)
                            or existingPlayer.name
                        if not classToken then
                            classToken = existingPlayer.class
                        end
                    end
                    presentGuids[validGuid] = true
                end
                if not memberKey or not displayName or Store.IsPlaceholderName(displayName) then
                    sawUnresolved = true
                else
                    presentKeys[memberKey:lower()] = true
                    snapshotCount = snapshotCount + 1

                    local isOffline = nil
                    if unit ~= "player" and UnitIsConnected then
                        local connected = UnitIsConnected(unit)
                        if not Util.HasSecret(connected) and connected == false then
                            isOffline = true
                        end
                    end

                    local uRace = nil
                    local okRace, _, engRace = Safe.TryCall(UnitRace, unit)
                    if okRace and type(engRace) == "string" and engRace ~= "" then
                        uRace = engRace
                    end
                    local sx = Safe.TryNumber(UnitSex, unit)
                    local uSex = (sx == 2 or sx == 3) and sx or nil
                    local lvl = Safe.TryNumber(UnitLevel, unit)
                    local uLevel = (lvl and lvl > 0) and lvl or nil
                    local isLeader = Safe.TryBool(UnitIsGroupLeader, unit) and true or nil
                    local isAssistant = (not isLeader) and (Safe.TryBool(UnitIsGroupAssistant, unit) and true or nil) or nil
                    local mark = Safe.TryNumber(GetRaidTargetIndex, unit)
                    local raidTarget = (mark and mark >= 1 and mark <= 8) and mark or nil

                    local uRole = raidRoleByUnit[unit]
                    if not uRole then
                        local assigned = Safe.TryString(UnitGroupRolesAssigned, unit)
                        if assigned == "TANK" or assigned == "HEALER" or assigned == "DAMAGER" then
                            uRole = assigned
                        end
                    end

                    local uGhost = Safe.TryBool(UnitIsGhost, unit) and true or nil
                    local uDead = (uGhost or raidDeadByUnit[unit]) and true or nil
                    if not uDead and Safe.TryBool(UnitIsDeadOrGhost, unit) then
                        uDead = true
                    end

                    local uPhaseReason = nil
                    if unit ~= "player" and not isOffline and UnitPhaseReason then
                        uPhaseReason = Safe.TryNumber(UnitPhaseReason, unit)
                    end

                    local uZone = raidZoneByUnit[unit]
                    if not uZone then
                        if unit == "player" then
                            uZone = selfZone
                        elseif C_Map then
                            local mapID = Safe.TryNumber(C_Map.GetBestMapForUnit, unit)
                            if mapID and mapID > 0 then
                                local okMI, mapInfo = Safe.TryCall(C_Map.GetMapInfo, mapID)
                                if okMI and type(mapInfo) == "table" and not Safe.IsSecret(mapInfo.name) and type(mapInfo.name) == "string" and mapInfo.name ~= "" then
                                    uZone = mapInfo.name
                                end
                            end
                        end
                    end

                    local existingMember = thread.members[memberKey]
                    local subgroup = raidSubgroupByUnit[unit] or (existingMember and existingMember.subgroup) or nil
                    if existingMember then
                        existingMember.key = memberKey
                        existingMember.name = Store.PickBestDisplayName(existingMember.name, displayName)
                        existingMember.class = classToken or existingMember.class
                        existingMember.guid = validGuid or existingMember.guid
                        existingMember.race = uRace or existingMember.race
                        existingMember.sex = uSex or existingMember.sex
                        existingMember.level = uLevel or existingMember.level
                        existingMember.isLeader = isLeader
                        existingMember.isAssistant = isAssistant
                        existingMember.subgroup = subgroup
                        existingMember.raidTarget = raidTarget
                        existingMember.role = uRole or existingMember.role
                        existingMember.isDead = uDead
                        existingMember.isGhost = uGhost
                        existingMember.phaseReason = uPhaseReason
                        existingMember.zone = uZone or existingMember.zone
                        existingMember.left = nil
                        existingMember.offline = isOffline
                    else
                        thread.members[memberKey] = {
                            key = memberKey,
                            name = displayName,
                            class = classToken,
                            guid = validGuid,
                            race = uRace,
                            sex = uSex,
                            level = uLevel,
                            isLeader = isLeader,
                            isAssistant = isAssistant,
                            subgroup = subgroup,
                            raidTarget = raidTarget,
                            role = uRole,
                            isDead = uDead,
                            isGhost = uGhost,
                            phaseReason = uPhaseReason,
                            zone = uZone,
                            left = nil,
                            offline = isOffline,
                        }
                    end
                end
            end
        end
    end

    dedupePartyMembers(thread)

    -- Mark members no longer in the live roster as departed (kept for archived run history)
    if thread.active and (not sawSecret) and (not sawUnresolved) and snapshotCount > 0 then
        for key, m in pairs(thread.members) do
            local p = db.players and db.players[key] or nil
            local isSelf = Util.IsSelfPlayer(key, p)
            local stillHere = isSelf
                or presentKeys[key:lower()]
                or (m.guid and presentGuids[m.guid])
            if not stillHere then
                m.left = true
                m.phaseReason = nil
            else
                m.left = nil
            end
        end
    end
end

function Store.CleanupPartyMembers()
    local db = Store.GetDB()
    if not db or type(db.parties) ~= "table" then
        return
    end
    for i = 1, #db.parties do
        dedupePartyMembers(db.parties[i])
    end
end

local function trimArchivedParties()
    local db = Store.GetDB()
    if not db or not db.parties then
        return
    end
    local maxArchived = Config.MAX_ARCHIVED_PARTIES or 20
    local archivedCount = 0
    for i = 1, #db.parties do
        if not db.parties[i].active and Store.IsOwnedByCurrentChar(db.parties[i].ownerGuid) then
            archivedCount = archivedCount + 1
        end
    end
    while archivedCount > maxArchived do
        local removed = false
        for i = 1, #db.parties do
            if not db.parties[i].active and Store.IsOwnedByCurrentChar(db.parties[i].ownerGuid) then
                table.remove(db.parties, i)
                archivedCount = archivedCount - 1
                removed = true
                break
            end
        end
        if not removed then
            break
        end
    end
end

---@return integer
local function getHomeCategory()
    local homeCat = Util.GetPartyCategories()
    return homeCat
end

---@return integer
local function getInstanceCategory()
    local _, instCat = Util.GetPartyCategories()
    return instCat
end

---@return boolean inHome, boolean inInstance, boolean homeRaid, boolean instanceRaid
local function getActiveGroupCategories()
    local homeCat = getHomeCategory()
    local instCat = getInstanceCategory()
    local inHome = false
    local inInstance = false
    local usedActiveCats = false

    if C_PartyInfo and type(C_PartyInfo.GetActiveCategories) == "function" then
        local ok, cats = pcall(C_PartyInfo.GetActiveCategories)
        if ok and type(cats) == "table" then
            usedActiveCats = true
            for i = 1, #cats do
                local c = cats[i]
                if not Util.HasSecret(c) then
                    if c == homeCat then
                        inHome = true
                    elseif c == instCat then
                        inInstance = true
                    end
                end
            end
        end
    end

    if not usedActiveCats and IsInGroup then
        local h = IsInGroup(homeCat) and true or false
        local inst = IsInGroup(instCat) and true or false
        -- Guard against category-unaware mocks (`IsInGroup = function() return true end`)
        if h and inst and IsInGroup(999) then
            inHome = true
            inInstance = false
        else
            inHome = h
            inInstance = inst
        end
    end

    local homeRaid = false
    local instanceRaid = false
    if IsInRaid then
        local hRaid = IsInRaid(homeCat) and true or false
        local iRaid = IsInRaid(instCat) and true or false
        if hRaid and iRaid and IsInRaid(999) then
            if not inHome and not inInstance then
                inHome = true
            end
            homeRaid = inHome
            instanceRaid = inInstance
        else
            homeRaid = hRaid
            instanceRaid = iRaid
            if homeRaid then
                inHome = true
            end
            if instanceRaid then
                inInstance = true
            end
        end
    end

    return inHome, inInstance, homeRaid, instanceRaid
end

---@param category? integer
function Store.ArchiveActiveParty(category)
    local db = Store.GetDB()
    if not db or not db.parties then
        return
    end
    local homeCat = getHomeCategory()
    local now = time()
    for i = #db.parties, 1, -1 do
        local thread = db.parties[i]
        local threadCat = thread.category or homeCat
        if thread.active
            and Store.IsOwnedByCurrentChar(thread.ownerGuid)
            and (category == nil or threadCat == category)
        then
            if ns.Actions and ns.Actions.SnapshotActivePartyStats then
                ns.Actions.SnapshotActivePartyStats(thread)
            end
            local hasMsgs = thread.messages and #thread.messages > 0
            local hasLoot = thread.loot and #thread.loot > 0
            local hasLocalStats = type(thread.stats) == "table" and type(thread.stats.metrics) == "table" and next(thread.stats.metrics) ~= nil
            local hasBackfilledStats = type(thread.backfilledStats) == "table" and type(thread.backfilledStats.metrics) == "table" and next(thread.backfilledStats.metrics) ~= nil
            local hasStats = hasLocalStats or hasBackfilledStats
            if not hasMsgs and not hasLoot and not hasStats then
                table.remove(db.parties, i)
            else
                if not hasLocalStats and hasBackfilledStats then
                    thread.stats = thread.backfilledStats
                    thread.backfilledStats = nil
                end
                thread.active = false
                thread.endedAt = now
            end
        end
    end
    trimArchivedParties()
end

---@param db SquawkerDB
---@param cat integer
---@param isRaid boolean
---@param validGuid? string
---@param shouldSnapshot boolean
---@return SquawkerPartyThread thread, boolean createdNew
local function syncCategoryThread(db, cat, isRaid, validGuid, shouldSnapshot)
    local homeCat = getHomeCategory()
    local instCat = getInstanceCategory()
    ---@type SquawkerPartyThread?
    local active = nil
    for i = #db.parties, 1, -1 do
        local t = db.parties[i]
        if t.active and Store.IsOwnedByCurrentChar(t.ownerGuid) and (t.category or homeCat) == cat then
            active = t
            break
        end
    end

    if active and validGuid and active.partyGUID and active.partyGUID ~= validGuid then
        Store.ArchiveActiveParty(cat)
        active = nil
    end

    local zoneName, isInstanceDungeon = getCurrentGroupZone()
    local createdNew = false
    if not active then
        createdNew = true
        local now = time()
        local fallbackLabel = (cat == instCat) and "Instance" or (isRaid and "Raid" or "Party")
        active = {
            id = tostring(now) .. "-" .. tostring(math.random(1000, 9999)),
            ownerGuid = Util.GetSelfGUID(),
            partyGUID = validGuid,
            category = cat,
            title = zoneName or fallbackLabel,
            zone = zoneName or fallbackLabel,
            startedAt = now,
            active = true,
            isRaid = isRaid,
            members = {},
            messages = {},
            loot = {},
        }
        table.insert(db.parties, active)
    else
        active.category = cat
        active.isRaid = isRaid
        if not active.ownerGuid then
            active.ownerGuid = Util.GetSelfGUID()
        end
        if validGuid and not active.partyGUID then
            active.partyGUID = validGuid
        end
        if shouldSnapshot and zoneName then
            if isInstanceDungeon or active.zone == "Party" or active.zone == "Raid" or active.zone == "Instance" then
                active.zone = zoneName
                active.title = zoneName
            end
        end
    end

    if shouldSnapshot then
        snapshotGroupMembers(active)
    end
    return active, createdNew
end

---@param partyGUID? string
---@param forceCreate? boolean
---@param category? integer
---@return SquawkerPartyThread?, boolean
function Store.SyncActiveParty(partyGUID, forceCreate, category)
    local db = Store.GetDB()
    if not db then
        return nil, false
    end
    db.parties = db.parties or {}

    local homeCat = getHomeCategory()
    local instCat = getInstanceCategory()
    local inHome, inInstance, homeRaid, instanceRaid = getActiveGroupCategories()
    local validGuid = (type(partyGUID) == "string" and partyGUID ~= "") and partyGUID or nil

    if category == homeCat or category == instCat then
        local inThisCat
        local isRaidThisCat
        if category == instCat then
            inThisCat = inInstance
            isRaidThisCat = instanceRaid
        else
            inThisCat = inHome
            isRaidThisCat = homeRaid
        end
        if not inThisCat and not forceCreate then
            Store.ArchiveActiveParty(category)
            return nil, false
        end
        local shouldSnapshot = (category == instCat) or (not inInstance)
        return syncCategoryThread(db, category, isRaidThisCat, validGuid, shouldSnapshot)
    end

    if not inHome and not inInstance and not forceCreate then
        Store.ArchiveActiveParty()
        return nil, false
    end

    if not inHome and not forceCreate then
        Store.ArchiveActiveParty(homeCat)
    end
    if not inInstance then
        Store.ArchiveActiveParty(instCat)
    end

    local instThread, instCreated = nil, false
    if inInstance then
        instThread, instCreated = syncCategoryThread(db, instCat, instanceRaid, (not inHome) and validGuid or nil, true)
    end

    local homeThread, homeCreated = nil, false
    if inHome or forceCreate then
        homeThread, homeCreated = syncCategoryThread(db, homeCat, homeRaid, (not inInstance) and validGuid or nil, not inInstance)
    end

    if instThread then
        return instThread, instCreated or homeCreated
    end
    return homeThread, homeCreated
end

---@param senderKey string
---@param senderName string
---@param senderClass? string
---@param text string
---@param chatType? string
---@param lineID? integer
---@return string? threadId
function Store.RecordPartyMessage(senderKey, senderName, senderClass, text, chatType, lineID)
    local homeCat = getHomeCategory()
    local instCat = getInstanceCategory()
    local preferredCat = (chatType == "Instance") and instCat or homeCat
    local active = Store.GetActiveParty(preferredCat)
        or Store.SyncActiveParty(nil, true, preferredCat)
    if not active then
        return nil
    end
    local _, _, homeRaid, instanceRaid = getActiveGroupCategories()
    local isRaidForActive
    if (active.category or homeCat) == instCat then
        isRaidForActive = instanceRaid
    else
        isRaidForActive = homeRaid
    end
    if isRaidForActive and not active.isRaid then
        active.isRaid = true
    end
    local db = Store.GetDB()

    active.members = active.members or {}
    local existing = active.members[senderKey]
    local senderPlayer = db and db.players and db.players[senderKey] or nil
    local memberName = Store.PickBestDisplayName(existing and existing.name or nil, senderName)
    local memberClass = senderClass or (existing and existing.class) or nil
    active.members[senderKey] = {
        key = senderKey,
        name = memberName,
        class = memberClass,
        guid = (senderPlayer and senderPlayer.guid) or (existing and existing.guid) or nil,
        race = (senderPlayer and senderPlayer.race) or (existing and existing.race) or nil,
        sex = (senderPlayer and senderPlayer.sex) or (existing and existing.sex) or nil,
        level = (senderPlayer and senderPlayer.level) or (existing and existing.level) or nil,
        isLeader = existing and existing.isLeader or nil,
        isAssistant = existing and existing.isAssistant or nil,
        subgroup = existing and existing.subgroup or nil,
        role = existing and existing.role or nil,
        isDead = existing and existing.isDead or nil,
        isGhost = existing and existing.isGhost or nil,
        phaseReason = existing and existing.phaseReason or nil,
        zone = existing and existing.zone or nil,
        raidTarget = existing and existing.raidTarget or nil,
        offline = existing and existing.offline or nil,
        left = existing and existing.left or nil,
    }
    if not existing then
        dedupePartyMembers(active)
    end
    local resolved = active.members[senderKey]

    ---@type SquawkerPartyMessage
    local msg = {
        t = time(),
        senderKey = senderKey,
        senderName = (resolved and resolved.name) or memberName,
        senderClass = (resolved and resolved.class) or memberClass,
        chatType = chatType,
        m = text,
    }
    table.insert(active.messages, msg)
    Store.TrackMessageLineID(msg, lineID)

    local maxMsgs = active.isRaid
        and (Config.MAX_RAID_MESSAGES or 300)
        or (Config.MAX_PARTY_MESSAGES or 100)
    while #active.messages > maxMsgs do
        table.remove(active.messages, 1)
    end

    return "party:" .. active.id
end

---@param text string
---@param chatType? string
---@param extra? table
---@param category? integer
---@return string? threadId
function Store.RecordPartySystemMessage(text, chatType, extra, category)
    if type(text) ~= "string" or text == "" then
        return nil
    end
    local active = Store.GetActiveParty(category) or Store.SyncActiveParty(nil, false, category)
    if not active then
        return nil
    end
    active.messages = active.messages or {}
    ---@type SquawkerPartyMessage
    local msg = {
        t = time(),
        senderKey = "",
        senderName = "",
        chatType = chatType or "LootAlert",
        m = text,
    }
    if type(extra) == "table" then
        for k, v in pairs(extra) do
            msg[k] = v
        end
    end
    table.insert(active.messages, msg)

    local maxMsgs = active.isRaid
        and (Config.MAX_RAID_MESSAGES or 300)
        or (Config.MAX_PARTY_MESSAGES or 100)
    while #active.messages > maxMsgs do
        table.remove(active.messages, 1)
    end
    return "party:" .. active.id
end

---@param text string
---@return boolean recorded
function Store.RecordPartyRollChat(text)
    if type(text) ~= "string" or text == "" then
        return false
    end
    local active = Store.GetActiveParty()
    if not active then
        return false
    end
    local rollerRaw, rollStr, minStr, maxStr = nil, nil, nil, nil
    if Util.MatchGlobalString then
        local ok, r1, r2, r3, r4 = Util.MatchGlobalString(text, "RANDOM_ROLL_RESULT")
        if ok and r1 and r2 and r3 and r4 then
            rollerRaw, rollStr, minStr, maxStr = r1, r2, r3, r4
        end
    end
    if not rollerRaw then
        rollerRaw, rollStr, minStr, maxStr = text:match("^(.+) rolls (%d+) %((%d+)%-(%d+)%)$")
    end
    if not rollerRaw or not rollStr then
        return false
    end
    local displayName, _, classToken = Store.ResolvePartyParticipant(active, rollerRaw)
    local colored = Util.ColorizeName(displayName, classToken)
    local formatted = string.format("%s rolled |cffffd100%s|r |cff8c96a6(%s-%s)|r", colored, rollStr, minStr, maxStr)
    return Store.RecordPartySystemMessage(formatted, "Roll") ~= nil
end

---@param category? integer
---@return SquawkerPartyThread?
function Store.GetActiveParty(category)
    local db = Store.GetDB()
    if not db or not db.parties then
        return nil
    end
    local homeCat = getHomeCategory()
    local instCat = getInstanceCategory()
    if category ~= nil then
        for i = #db.parties, 1, -1 do
            local t = db.parties[i]
            if t.active and Store.IsOwnedByCurrentChar(t.ownerGuid) and (t.category or homeCat) == category then
                return t
            end
        end
        return nil
    end
    ---@type SquawkerPartyThread?
    local homeFallback = nil
    for i = #db.parties, 1, -1 do
        local t = db.parties[i]
        if t.active and Store.IsOwnedByCurrentChar(t.ownerGuid) then
            if (t.category or homeCat) == instCat then
                return t
            elseif not homeFallback then
                homeFallback = t
            end
        end
    end
    return homeFallback
end

---@return SquawkerPartyThread[]
function Store.GetActiveParties()
    local db = Store.GetDB()
    if not db or not db.parties then
        return {}
    end
    local homeCat = getHomeCategory()
    local instCat = getInstanceCategory()
    ---@type SquawkerPartyThread?
    local instThread = nil
    ---@type SquawkerPartyThread?
    local homeThread = nil
    for i = #db.parties, 1, -1 do
        local t = db.parties[i]
        if t.active and Store.IsOwnedByCurrentChar(t.ownerGuid) then
            if (t.category or homeCat) == instCat then
                if not instThread then
                    instThread = t
                end
            elseif not homeThread then
                homeThread = t
            end
        end
    end
    ---@type SquawkerPartyThread[]
    local list = {}
    if instThread then
        table.insert(list, instThread)
    end
    if homeThread then
        table.insert(list, homeThread)
    end
    return list
end

---@return SquawkerPartyThread[]
function Store.GetArchivedParties()
    local db = Store.GetDB()
    if not db or not db.parties then
        return {}
    end
    ---@type SquawkerPartyThread[]
    local list = {}
    for i = 1, #db.parties do
        local thread = db.parties[i]
        local hasMsgs = thread.messages and #thread.messages > 0
        local hasLoot = thread.loot and #thread.loot > 0
        local hasStats = type(thread.stats) == "table" and type(thread.stats.metrics) == "table" and next(thread.stats.metrics) ~= nil
        if not thread.active and Store.IsOwnedByCurrentChar(thread.ownerGuid)
            and (hasMsgs or hasLoot or hasStats)
        then
            table.insert(list, thread)
        end
    end
    table.sort(list, function(a, b)
        local at = a.endedAt or a.startedAt or 0
        local bt = b.endedAt or b.startedAt or 0
        return at > bt
    end)
    return list
end

---@param partyId string
---@return SquawkerPartyThread?
function Store.GetPartyById(partyId)
    local db = Store.GetDB()
    if not db or not db.parties or type(partyId) ~= "string" then
        return nil
    end
    for i = #db.parties, 1, -1 do
        if db.parties[i].id == partyId and Store.IsOwnedByCurrentChar(db.parties[i].ownerGuid) then
            return db.parties[i]
        end
    end
    return nil
end

---@param partyId string
---@return boolean deleted
function Store.DeleteArchivedParty(partyId)
    local db = Store.GetDB()
    if not db or not db.parties or type(partyId) ~= "string" then
        return false
    end
    for i = #db.parties, 1, -1 do
        if db.parties[i].id == partyId and not db.parties[i].active and Store.IsOwnedByCurrentChar(db.parties[i].ownerGuid) then
            table.remove(db.parties, i)
            Store.ClearUnread("party:" .. partyId)
            return true
        end
    end
    return false
end

-- ============================================================================
-- Party Roster Helpers
-- ============================================================================

---@param active SquawkerPartyThread
---@param rawName string
---@return string displayName, string? playerKey, string? classToken
function Store.ResolvePartyParticipant(active, rawName)
    local db = Store.GetDB()
    local trimmed = Util.Trim(rawName):gsub("%.$", "")
    if trimmed == "" or trimmed:lower() == "you" then
        local selfFull, myGuid = Util.GetSelfIdentity()
        local existingSelfKey, existingSelfPlayer = Store.FindPlayerByGUID(myGuid)
        if existingSelfKey and existingSelfPlayer then
            return existingSelfPlayer.name or selfFull or "You", existingSelfKey, existingSelfPlayer.class
        end
        if type(selfFull) == "string" and selfFull ~= "" then
            local k, d = Util.NormalizePlayer(selfFull)
            local cls = nil
            if UnitClass then
                local _, c = UnitClass("player")
                if not Util.HasSecret(c) and type(c) == "string" and c ~= "" then
                    cls = c
                end
            end
            return d, k, cls
        end
        return "You", nil, nil
    end

    local normKey, shortName = Util.NormalizePlayer(trimmed)
    local normLower = normKey:lower()
    local shortLower = shortName:lower()
    local trimmedLower = trimmed:lower()

    if active and type(active.members) == "table" then
        -- Fast direct key lookup before scanning
        local direct = active.members[normKey]
        if direct then
            return direct.name or shortName, normKey, direct.class
        end
        for key, m in pairs(active.members) do
            local mNameLower = (m.name or key):lower()
            if key:lower() == normLower or mNameLower == shortLower or mNameLower == trimmedLower then
                return m.name or shortName, key, m.class
            end
        end
        -- WoW: Forever surname prefix fallback
        local prefix = shortLower .. " "
        for key, m in pairs(active.members) do
            local mNameLower = (m.name or key):lower()
            if mNameLower:sub(1, #prefix) == prefix then
                return m.name or shortName, key, m.class
            end
        end
    end

    local p = db and db.players and db.players[normKey] or nil
    if p then
        return p.name or shortName, normKey, p.class
    end
    return shortName, normKey, nil
end

---@param thread SquawkerPartyThread
---@param includeLeft? boolean When false, omits members who left an active party
---@return SquawkerPartyMember[]
function Store.GetSortedPartyMembers(thread, includeLeft)
    ---@type SquawkerPartyMember[]
    local list = {}
    if thread and type(thread.members) == "table" then
        for _, member in pairs(thread.members) do
            if includeLeft or not (thread.active and member.left) then
                table.insert(list, member)
            end
        end
    end
    table.sort(list, function(a, b)
        local aLeft = (thread.active and a.left) and 1 or 0
        local bLeft = (thread.active and b.left) and 1 or 0
        if aLeft ~= bLeft then
            return aLeft < bLeft
        end
        if thread.isRaid and aLeft == 0 then
            local aSub = a.subgroup or 99
            local bSub = b.subgroup or 99
            if aSub ~= bSub then
                return aSub < bSub
            end
        end
        local aLead = a.isLeader and 0 or (a.isAssistant and 1 or 2)
        local bLead = b.isLeader and 0 or (b.isAssistant and 1 or 2)
        if aLead ~= bLead then
            return aLead < bLead
        end
        return (a.name or a.key) < (b.name or b.key)
    end)
    return list
end

-- ============================================================================
-- Live Ready-Check State (In-Memory)
-- ============================================================================

local readyCheckActive = false
---@type table<string, "waiting"|"ready"|"notready">
local readyCheckByKey = {}

function Store.StartReadyCheck()
    readyCheckActive = true
    readyCheckByKey = {}
    local active = Store.GetActiveParty()
    if active and type(active.members) == "table" then
        for key, m in pairs(active.members) do
            if not m.left then
                readyCheckByKey[key:lower()] = "waiting"
            end
        end
    end
end

---@param unitOrName? string
---@param isReady boolean
function Store.SetMemberReadyState(unitOrName, isReady)
    if not readyCheckActive or type(unitOrName) ~= "string" or unitOrName == "" then
        return
    end
    local active = Store.GetActiveParty()
    if not active then
        return
    end
    local targetKey = nil
    if UnitExists and UnitExists(unitOrName) then
        local guid = Safe.TryString(UnitGUID, unitOrName)
        if guid then
            for key, m in pairs(active.members or {}) do
                if m.guid == guid then
                    targetKey = key
                    break
                end
            end
        end
        if not targetKey then
            local okName, uName, uRealm = Safe.TryCall(UnitName, unitOrName)
            if okName and type(uName) == "string" and uName ~= "" then
                local full = (type(uRealm) == "string" and uRealm ~= "") and (uName .. "-" .. uRealm) or uName
                local _, resolvedKey = Store.ResolvePartyParticipant(active, full)
                targetKey = resolvedKey
            end
        end
    else
        local _, resolvedKey = Store.ResolvePartyParticipant(active, unitOrName)
        targetKey = resolvedKey
    end
    if targetKey then
        readyCheckByKey[targetKey:lower()] = isReady and "ready" or "notready"
    end
end

function Store.ClearReadyCheck()
    readyCheckActive = false
    readyCheckByKey = {}
end

---@return boolean
function Store.IsReadyCheckActive()
    return readyCheckActive
end

---@param memberKey string
---@return "waiting"|"ready"|"notready"|nil
function Store.GetMemberReadyState(memberKey)
    if not readyCheckActive or type(memberKey) ~= "string" then
        return nil
    end
    return readyCheckByKey[memberKey:lower()]
end

---Resets run-scoped party data (loot, stats snapshot, and award message cutoff) while preserving chat history.
---@param partyId? string
---@return boolean reset
function Store.ResetPartyRunData(partyId)
    local thread = partyId and Store.GetPartyById(partyId) or Store.GetActiveParty()
    if not thread then
        return false
    end
    thread.loot = {}
    thread.stats = nil
    thread.backfilledStats = nil
    thread.runResetAt = time()
    for i = 1, #(thread.messages or {}) do
        local msg = thread.messages[i]
        if type(msg) == "table" then
            msg._preReset = true
        end
    end
    return true
end

local BACKFILL_MESSAGE_DEDUPE_WINDOW = 120

---@param a SquawkerPartyMessage
---@param b SquawkerPartyMessage
---@return boolean
local function comparePartyMessageTime(a, b)
    return (a.t or 0) < (b.t or 0)
end

---Merges party chat messages shared by a groupmate into `thread` without duplicating messages already stored.
---Messages are matched by sender + text within a clock-skew window, inserted in time order, and flagged `backfilled`.
---Never triggers unread counts or alert sounds (callers only refresh the UI).
---@param thread SquawkerPartyThread
---@param incoming SquawkerPartyMessage[]
---@return integer added
function Store.MergeBackfilledPartyMessages(thread, incoming)
    if type(thread) ~= "table" or type(incoming) ~= "table" or #incoming == 0 then
        return 0
    end
    thread.messages = thread.messages or {}
    local existing = thread.messages
    local added = 0
    for i = 1, #incoming do
        local inc = incoming[i]
        if type(inc) == "table" and type(inc.m) == "string" and inc.m ~= "" and type(inc.t) == "number" then
            local incKey = (inc.senderKey or ""):lower()
            local dup = false
            for j = #existing, 1, -1 do
                local e = existing[j]
                if (type(inc.dingId) == "string" and inc.dingId ~= "" and e.dingId == inc.dingId)
                    or (e.m == inc.m
                        and (e.senderKey or ""):lower() == incKey
                        and math.abs((e.t or 0) - inc.t) <= BACKFILL_MESSAGE_DEDUPE_WINDOW)
                then
                    dup = true
                    break
                end
            end
            if not dup then
                ---@type SquawkerPartyMessage
                local msg = {
                    t = math.floor(inc.t),
                    senderKey = inc.senderKey or "",
                    senderName = inc.senderName or "",
                    senderClass = inc.senderClass,
                    chatType = inc.chatType,
                    m = inc.m,
                    dingId = inc.dingId,
                    backfilled = true,
                }
                if thread.runResetAt and msg.t < thread.runResetAt then
                    msg._preReset = true
                end
                table.insert(existing, msg)
                added = added + 1
            end
        end
    end
    if added == 0 then
        return 0
    end
    table.sort(existing, comparePartyMessageTime)
    local maxMsgs = thread.isRaid
        and (Config.MAX_RAID_MESSAGES or 300)
        or (Config.MAX_PARTY_MESSAGES or 100)
    while #existing > maxMsgs do
        table.remove(existing, 1)
    end
    return added
end
