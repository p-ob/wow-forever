---@type string, YapperNS
local _, ns = ...

local Config = ns.Config
local Util = ns.Util
local Store = ns.Store

---@return string? zoneName, boolean isInstanceDungeon
local function getCurrentGroupZone()
    if IsInInstance and GetInstanceInfo then
        local inInst, instType = IsInInstance()
        if inInst and (instType == "party" or instType == "raid" or instType == "pvp" or instType == "scenario" or instType == "arena") then
            local instName = GetInstanceInfo()
            if not (hasanysecretvalues and hasanysecretvalues(instName)) and type(instName) == "string" and instName ~= "" then
                return instName, true
            end
        end
    end
    local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or nil
    if hasanysecretvalues and hasanysecretvalues(zone) then
        return nil, false
    end
    if type(zone) == "string" and zone ~= "" then
        return zone, false
    end
    return nil, false
end

---@param thread YapperPartyThread
local function dedupePartyMembers(thread)
    if not thread or type(thread.members) ~= "table" then
        return
    end
    local db = Store.GetDB()

    local function preferSecond(a, b)
        local aName = a.name or a.key or ""
        local bName = b.name or b.key or ""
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
        if src.raidTarget and not dst.raidTarget then
            dst.raidTarget = src.raidTarget
        end
        if not src.left then
            dst.left = nil
        end
        if src.offline ~= nil then
            dst.offline = src.offline and true or nil
        end
    end

    -- Backfill GUIDs from db.players where known
    for key, m in pairs(thread.members) do
        if not m.guid and db and db.players and db.players[key] and db.players[key].guid then
            m.guid = db.players[key].guid
        end
    end

    -- 1. Merge entries sharing the same GUID or both matching self
    ---@type table<string, string>
    local byGuid = {}
    local selfWinnerKey = nil
    local toDelete = {}

    for key, m in pairs(thread.members) do
        local p = db and db.players and db.players[key] or nil
        if Util.IsSelfPlayer(key, p) then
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
    local shortDeletes = {}
    for shortKey, shortM in pairs(thread.members) do
        local sName = shortM.name or shortKey
        if not sName:find(" ", 1, true) then
            local prefix = sName:lower() .. " "
            for fullKey, fullM in pairs(thread.members) do
                if fullKey ~= shortKey and not shortDeletes[fullKey] then
                    local fName = (fullM.name or fullKey):lower()
                    local classOk = (not shortM.class) or (not fullM.class) or (shortM.class == fullM.class)
                    if classOk and fName:sub(1, #prefix) == prefix then
                        mergeInto(fullM, shortM)
                        shortDeletes[shortKey] = true
                        break
                    end
                end
            end
        end
    end

    for key in pairs(shortDeletes) do
        thread.members[key] = nil
    end
end

---@param thread YapperPartyThread
local function snapshotGroupMembers(thread)
    local db = Store.GetDB()
    if not thread or not db then
        return
    end
    thread.members = thread.members or {}

    local units = { "player" }
    if IsInRaid and IsInRaid() then
        for i = 1, 40 do
            table.insert(units, "raid" .. i)
        end
    elseif IsInGroup and IsInGroup() then
        for i = 1, 4 do
            table.insert(units, "party" .. i)
        end
    end

    local presentKeys = {}
    local presentGuids = {}
    local sawSecret = false
    local snapshotCount = 0

    for i = 1, #units do
        local unit = units[i]
        if UnitExists and UnitExists(unit) then
            local uName, uRealm = UnitName(unit)
            local _, classToken = UnitClass(unit)
            local guid = UnitGUID and UnitGUID(unit) or nil
            if hasanysecretvalues and hasanysecretvalues(uName, uRealm, classToken, guid) then
                sawSecret = true
            elseif type(uName) == "string" and uName ~= "" then
                local full = (type(uRealm) == "string" and uRealm ~= "") and (uName .. "-" .. uRealm) or uName
                local memberKey, displayName = Util.NormalizePlayer(full)
                local validGuid = (type(guid) == "string" and guid ~= "") and guid or nil
                if validGuid then
                    local existingKey, existingPlayer = Store.FindPlayerByGUID(validGuid)
                    if existingKey and existingPlayer then
                        memberKey = existingKey
                        displayName = Store.PickBestDisplayName(existingPlayer.name, displayName)
                        if not classToken then
                            classToken = existingPlayer.class
                        end
                    end
                    presentGuids[validGuid] = true
                end
                presentKeys[memberKey:lower()] = true
                snapshotCount = snapshotCount + 1

                local isOffline = nil
                if unit ~= "player" and UnitIsConnected then
                    local connected = UnitIsConnected(unit)
                    if connected == false then
                        isOffline = true
                    end
                end

                local uRace = nil
                if UnitRace then
                    local _, engRace = UnitRace(unit)
                    if not (hasanysecretvalues and hasanysecretvalues(engRace)) and type(engRace) == "string" and engRace ~= "" then
                        uRace = engRace
                    end
                end
                local uSex = nil
                if UnitSex then
                    local sx = UnitSex(unit)
                    if not (hasanysecretvalues and hasanysecretvalues(sx)) and (sx == 2 or sx == 3) then
                        uSex = sx
                    end
                end
                local uLevel = nil
                if UnitLevel then
                    local lvl = UnitLevel(unit)
                    if not (hasanysecretvalues and hasanysecretvalues(lvl)) and type(lvl) == "number" and lvl > 0 then
                        uLevel = lvl
                    end
                end
                local isLeader = (UnitIsGroupLeader and UnitIsGroupLeader(unit)) and true or nil
                local isAssistant = (not isLeader) and (UnitIsGroupAssistant and UnitIsGroupAssistant(unit)) and true or nil
                local raidTarget = nil
                if GetRaidTargetIndex then
                    local mark = GetRaidTargetIndex(unit)
                    if not (hasanysecretvalues and hasanysecretvalues(mark)) and type(mark) == "number" and mark >= 1 and mark <= 8 then
                        raidTarget = mark
                    end
                end

                local existingMember = thread.members[memberKey]
                thread.members[memberKey] = {
                    key = memberKey,
                    name = Store.PickBestDisplayName(existingMember and existingMember.name or nil, displayName),
                    class = classToken or (existingMember and existingMember.class) or nil,
                    guid = validGuid or (existingMember and existingMember.guid) or nil,
                    race = uRace or (existingMember and existingMember.race) or nil,
                    sex = uSex or (existingMember and existingMember.sex) or nil,
                    level = uLevel or (existingMember and existingMember.level) or nil,
                    isLeader = isLeader,
                    isAssistant = isAssistant,
                    raidTarget = raidTarget,
                    left = nil,
                    offline = isOffline,
                }
            end
        end
    end

    dedupePartyMembers(thread)

    -- Mark members no longer in the live roster as departed (kept for archived run history)
    if thread.active and (not sawSecret) and snapshotCount > 0 then
        for key, m in pairs(thread.members) do
            local p = db.players and db.players[key] or nil
            local isSelf = Util.IsSelfPlayer(key, p)
            local stillHere = isSelf
                or presentKeys[key:lower()]
                or (m.guid and presentGuids[m.guid])
            if not stillHere then
                m.left = true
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

function Store.ArchiveActiveParty()
    local db = Store.GetDB()
    if not db or not db.parties then
        return
    end
    local now = time()
    for i = #db.parties, 1, -1 do
        local thread = db.parties[i]
        if thread.active and Store.IsOwnedByCurrentChar(thread.ownerGuid) then
            local hasMsgs = thread.messages and #thread.messages > 0
            local hasLoot = thread.loot and #thread.loot > 0
            if not hasMsgs and not hasLoot then
                table.remove(db.parties, i)
            else
                thread.active = false
                thread.endedAt = now
            end
        end
    end
    trimArchivedParties()
end

---@param partyGUID? string
---@param forceCreate? boolean
---@return YapperPartyThread?
function Store.SyncActiveParty(partyGUID, forceCreate)
    local db = Store.GetDB()
    if not db then
        return nil
    end
    db.parties = db.parties or {}

    local inRaid = (IsInRaid and IsInRaid()) and true or false
    local inGroup = inRaid or ((IsInGroup and IsInGroup()) and true or false)
    if not inGroup and not forceCreate then
        Store.ArchiveActiveParty()
        return nil
    end

    local validGuid = (type(partyGUID) == "string" and partyGUID ~= "") and partyGUID or nil
    ---@type YapperPartyThread?
    local active = nil
    for i = #db.parties, 1, -1 do
        if db.parties[i].active and Store.IsOwnedByCurrentChar(db.parties[i].ownerGuid) then
            active = db.parties[i]
            break
        end
    end

    if active and validGuid and active.partyGUID and active.partyGUID ~= validGuid then
        Store.ArchiveActiveParty()
        active = nil
    end

    local zoneName, isInstanceDungeon = getCurrentGroupZone()
    if not active then
        local now = time()
        local fallbackLabel = inRaid and "Raid" or "Party"
        active = {
            id = tostring(now) .. "-" .. tostring(math.random(1000, 9999)),
            ownerGuid = Util.GetSelfGUID(),
            partyGUID = validGuid,
            title = zoneName or fallbackLabel,
            zone = zoneName or fallbackLabel,
            startedAt = now,
            active = true,
            isRaid = inRaid,
            members = {},
            messages = {},
            loot = {},
        }
        table.insert(db.parties, active)
    else
        active.isRaid = inRaid
        if not active.ownerGuid then
            active.ownerGuid = Util.GetSelfGUID()
        end
        if validGuid and not active.partyGUID then
            active.partyGUID = validGuid
        end
        if zoneName then
            if isInstanceDungeon or active.zone == "Party" or active.zone == "Raid" then
                active.zone = zoneName
                active.title = zoneName
            end
        end
    end

    snapshotGroupMembers(active)
    return active
end

---@param senderKey string
---@param senderName string
---@param senderClass? string
---@param text string
---@param chatType? string
---@param lineID? integer
---@return string? threadId
function Store.RecordPartyMessage(senderKey, senderName, senderClass, text, chatType, lineID)
    local active = Store.SyncActiveParty(nil, true)
    if not active then
        return nil
    end
    local db = Store.GetDB()

    active.members = active.members or {}
    local existing = active.members[senderKey]
    local senderPlayer = db and db.players and db.players[senderKey] or nil
    active.members[senderKey] = {
        key = senderKey,
        name = Store.PickBestDisplayName(existing and existing.name or nil, senderName),
        class = senderClass or (existing and existing.class) or nil,
        guid = (senderPlayer and senderPlayer.guid) or (existing and existing.guid) or nil,
        race = (senderPlayer and senderPlayer.race) or (existing and existing.race) or nil,
        sex = (senderPlayer and senderPlayer.sex) or (existing and existing.sex) or nil,
        level = (senderPlayer and senderPlayer.level) or (existing and existing.level) or nil,
        isLeader = existing and existing.isLeader or nil,
        isAssistant = existing and existing.isAssistant or nil,
        raidTarget = existing and existing.raidTarget or nil,
        offline = existing and existing.offline or nil,
    }
    dedupePartyMembers(active)

    ---@type YapperPartyMessage
    local msg = {
        t = time(),
        senderKey = senderKey,
        senderName = active.members[senderKey].name,
        senderClass = active.members[senderKey].class,
        chatType = chatType,
        m = text,
    }
    table.insert(active.messages, msg)
    Store.TrackMessageLineID(msg, lineID)

    local maxMsgs = Config.MAX_PARTY_MESSAGES or 60
    while #active.messages > maxMsgs do
        table.remove(active.messages, 1)
    end

    return "party:" .. active.id
end

---@return YapperPartyThread?
function Store.GetActiveParty()
    local db = Store.GetDB()
    if not db or not db.parties then
        return nil
    end
    for i = #db.parties, 1, -1 do
        if db.parties[i].active and Store.IsOwnedByCurrentChar(db.parties[i].ownerGuid) then
            return db.parties[i]
        end
    end
    return nil
end

---@return YapperPartyThread[]
function Store.GetArchivedParties()
    local db = Store.GetDB()
    if not db or not db.parties then
        return {}
    end
    ---@type YapperPartyThread[]
    local list = {}
    for i = 1, #db.parties do
        local thread = db.parties[i]
        if not thread.active and Store.IsOwnedByCurrentChar(thread.ownerGuid)
            and ((thread.messages and #thread.messages > 0) or (thread.loot and #thread.loot > 0))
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
---@return YapperPartyThread?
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
-- Party Loot & Roll Tracking (CHAT_MSG_LOOT + START_LOOT_ROLL + C_LootHistory)
-- ============================================================================

local MAX_PARTY_LOOT = 100
local lootSeq = 0

local QUALITY_BY_HEX = {
    ["9d9d9d"] = 0,
    ["ffffff"] = 1,
    ["1eff00"] = 2,
    ["0070dd"] = 3,
    ["a335ee"] = 4,
    ["ff8000"] = 5,
    ["e6cc80"] = 6,
    ["00ccff"] = 7,
}

local ROLL_TYPE_ORDER = {
    need = 1,
    greed = 2,
    disenchant = 3,
    transmog = 4,
    pass = 5,
}

---@param itemLink string
---@return string itemName, integer? itemID, integer quality, integer|string? icon
local function parseItemLinkMeta(itemLink)
    local itemName = itemLink:match("|h%[([^%]]+)%]|h") or itemLink
    local itemID = tonumber(itemLink:match("|Hitem:(%d+)"))
    local hex = itemLink:match("|cff(%x%x%x%x%x%x)")
    local quality = (hex and QUALITY_BY_HEX[hex:lower()]) or 1
    local icon = nil

    if C_Item and C_Item.GetItemInfoInstant then
        local ok, id, _, _, _, tex = pcall(C_Item.GetItemInfoInstant, itemLink)
        if ok then
            if type(id) == "number" and id > 0 then
                itemID = id
            end
            if tex then
                icon = tex
            end
        end
    end
    if C_Item and C_Item.GetItemInfo then
        local ok, name, _, q, _, _, _, _, _, _, tex = pcall(C_Item.GetItemInfo, itemLink)
        if ok and type(name) == "string" and name ~= "" then
            itemName = name
            if type(q) == "number" then
                quality = q
            end
            if tex then
                icon = tex
            end
        end
    end

    return itemName, itemID, quality, icon
end

---@param rolls YapperPartyLootRoll[]
local function sortLootRolls(rolls)
    table.sort(rolls, function(a, b)
        if (a.isWinner and true or false) ~= (b.isWinner and true or false) then
            return a.isWinner == true
        end
        local oa = ROLL_TYPE_ORDER[a.rollType] or 9
        local ob = ROLL_TYPE_ORDER[b.rollType] or 9
        if oa ~= ob then
            return oa < ob
        end
        local ra = a.roll or -1
        local rb = b.roll or -1
        if ra ~= rb then
            return ra > rb
        end
        return (a.playerName or "") < (b.playerName or "")
    end)
end

---@param active YapperPartyThread
---@param rawName string
---@return string displayName, string? playerKey, string? classToken
local function resolvePartyParticipant(active, rawName)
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
                cls = c
            end
            return d, k, cls
        end
        return "You", nil, nil
    end

    local normKey, shortName = Util.NormalizePlayer(trimmed)
    local normLower = normKey:lower()
    local shortLower = shortName:lower()

    if active and type(active.members) == "table" then
        for key, m in pairs(active.members) do
            local mNameLower = (m.name or key):lower()
            if key:lower() == normLower or mNameLower == shortLower or mNameLower == trimmed:lower() then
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

---@param active YapperPartyThread
---@param itemLink string
---@param allowCompletedWithin? integer
---@return YapperPartyLootItem?
local function findMatchingLootEntry(active, itemLink, allowCompletedWithin)
    if not active or type(active.loot) ~= "table" then
        return nil
    end
    local now = time()
    for i = #active.loot, 1, -1 do
        local entry = active.loot[i]
        if entry.itemLink == itemLink then
            if entry.pending and (now - (entry.t or 0)) <= 240 then
                return entry
            end
            if allowCompletedWithin and (now - (entry.t or 0)) <= allowCompletedWithin then
                return entry
            end
        end
    end
    return nil
end

---@param active YapperPartyThread
---@param itemLink string
---@param idOverride? string
---@param quantity? integer
---@param pending? boolean
---@return YapperPartyLootItem
local function createLootEntry(active, itemLink, idOverride, quantity, pending)
    active.loot = active.loot or {}
    lootSeq = lootSeq + 1
    local now = time()
    local itemName, itemID, quality, icon = parseItemLinkMeta(itemLink)
    ---@type YapperPartyLootItem
    local entry = {
        id = idOverride or (tostring(now) .. "-" .. tostring(lootSeq)),
        t = now,
        itemLink = itemLink,
        itemName = itemName,
        itemID = itemID,
        quality = quality,
        icon = icon,
        quantity = (quantity and quantity > 1) and quantity or nil,
        rolls = {},
        pending = pending and true or nil,
    }
    table.insert(active.loot, entry)
    while #active.loot > MAX_PARTY_LOOT do
        table.remove(active.loot, 1)
    end
    return entry
end

---@param entry YapperPartyLootItem
---@param displayName string
---@param playerKey? string
---@param classToken? string
---@param rollType "need"|"greed"|"disenchant"|"pass"|"transmog"
---@param rollValue? integer
local function upsertLootRoll(entry, displayName, playerKey, classToken, rollType, rollValue)
    entry.rolls = entry.rolls or {}
    local targetLower = (playerKey or displayName):lower()
    local nameLower = displayName:lower()
    for i = 1, #entry.rolls do
        local r = entry.rolls[i]
        local rKeyLower = (r.playerKey or r.playerName):lower()
        if rKeyLower == targetLower or r.playerName:lower() == nameLower then
            r.playerName = Store.PickBestDisplayName(r.playerName, displayName)
            if playerKey and not r.playerKey then
                r.playerKey = playerKey
            end
            if classToken and not r.playerClass then
                r.playerClass = classToken
            end
            r.rollType = rollType
            if rollValue ~= nil then
                r.roll = rollValue
            end
            sortLootRolls(entry.rolls)
            return
        end
    end
    table.insert(entry.rolls, {
        playerName = displayName,
        playerKey = playerKey,
        playerClass = classToken,
        rollType = rollType,
        roll = rollValue,
    })
    sortLootRolls(entry.rolls)
end

---@param rollID integer
---@return boolean recorded
function Store.RecordPartyLootRollStart(rollID)
    local active = Store.GetActiveParty()
    if not active or type(rollID) ~= "number" then
        return false
    end
    local link = GetLootRollItemLink and GetLootRollItemLink(rollID) or nil
    if hasanysecretvalues and hasanysecretvalues(link) then
        return false
    end
    if type(link) ~= "string" or link == "" then
        return false
    end
    local rollEntryId = "roll:" .. tostring(rollID)
    active.loot = active.loot or {}
    for i = #active.loot, 1, -1 do
        if active.loot[i].id == rollEntryId then
            return false
        end
    end
    local qty = nil
    if GetLootRollItemInfo then
        local _, _, count = GetLootRollItemInfo(rollID)
        if not (hasanysecretvalues and hasanysecretvalues(count)) and type(count) == "number" and count > 1 then
            qty = count
        end
    end
    createLootEntry(active, link, rollEntryId, qty, true)
    return true
end

---@param text string
---@return boolean recorded
function Store.RecordPartyLootChat(text)
    local active = Store.GetActiveParty()
    if not active or type(text) ~= "string" or text == "" then
        return false
    end
    local itemLink = text:match("(|c%x%x%x%x%x%x%x%x|Hitem:[^|]+|h%[[^%]]+%]|h|r)")
        or text:match("(|Hitem:[^|]+|h%[[^%]]+%]|h)")
    if not itemLink then
        return false
    end

    local sStart, sEnd = text:find(itemLink, 1, true)
    if not sStart or not sEnd then
        return false
    end
    local tail = text:sub(sEnd + 1)
    local qty = tonumber(tail:match("^x(%d+)"))
    local clean = text:sub(1, sStart - 1) .. "__ITEM__" .. tail:gsub("^x%d+", "")
    clean = Util.Trim(clean)

    -- 1. Numeric roll result: "Need Roll - 94 for __ITEM__ by PlayerName"
    local rollKind, rollNumStr, roller = clean:match("^(%a+) Roll %- (%d+) for __ITEM__ by (.+)$")
    if rollKind and rollNumStr and roller then
        local rk = rollKind:lower()
        if rk == "need" or rk == "greed" or rk == "disenchant" or rk == "transmog" then
            local entry = findMatchingLootEntry(active, itemLink, 30) or createLootEntry(active, itemLink, nil, qty, true)
            local dName, pKey, cls = resolvePartyParticipant(active, roller)
            upsertLootRoll(entry, dName, pKey, cls, rk, tonumber(rollNumStr))
            return true
        end
    end

    -- 2. Roll selection: "You have selected Need for: __ITEM__" / "Name has selected Greed for: __ITEM__"
    local selKind = clean:match("^You have selected (%a+) for: __ITEM__")
    local selPlayer = nil
    if selKind then
        selPlayer = "You"
    else
        selPlayer, selKind = clean:match("^(.+) has selected (%a+) for: __ITEM__")
    end
    if selPlayer and selKind then
        local rk = selKind:lower()
        if rk == "need" or rk == "greed" or rk == "disenchant" or rk == "transmog" then
            local entry = findMatchingLootEntry(active, itemLink) or createLootEntry(active, itemLink, nil, qty, true)
            local dName, pKey, cls = resolvePartyParticipant(active, selPlayer)
            upsertLootRoll(entry, dName, pKey, cls, rk, nil)
            return true
        end
    end

    -- 3. Pass: "You passed on: __ITEM__" / "Name passed on: __ITEM__" / "Name automatically passed on: __ITEM__"
    local passPlayer = nil
    if clean:match("^You passed on: __ITEM__") or clean:match("^You automatically passed on: __ITEM__") then
        passPlayer = "You"
    else
        passPlayer = clean:match("^(.+) automatically passed on: __ITEM__") or clean:match("^(.+) passed on: __ITEM__")
    end
    if passPlayer then
        local entry = findMatchingLootEntry(active, itemLink) or createLootEntry(active, itemLink, nil, qty, true)
        local dName, pKey, cls = resolvePartyParticipant(active, passPlayer)
        upsertLootRoll(entry, dName, pKey, cls, "pass", nil)
        return true
    end

    -- 4. Everyone passed
    if clean:match("^Everyone passed on: __ITEM__") then
        local entry = findMatchingLootEntry(active, itemLink) or createLootEntry(active, itemLink, nil, qty, false)
        entry.pending = nil
        entry.allPassed = true
        entry.winnerRollType = "all_passed"
        entry.t = time()
        return true
    end

    -- 5. Roll winner: "You won: __ITEM__" / "Name won: __ITEM__"
    local winPlayer = nil
    if clean:match("^You won: __ITEM__") then
        winPlayer = "You"
    else
        winPlayer = clean:match("^(.+) won: __ITEM__")
    end
    if winPlayer then
        local entry = findMatchingLootEntry(active, itemLink, 15) or createLootEntry(active, itemLink, nil, qty, false)
        local dName, pKey, cls = resolvePartyParticipant(active, winPlayer)
        entry.pending = nil
        entry.allPassed = nil
        entry.winnerName = dName
        entry.winnerKey = pKey
        entry.winnerClass = cls
        entry.t = time()

        -- Mark matching roll row as winner and copy winning roll type/value
        local winLower = (pKey or dName):lower()
        local winNameLower = dName:lower()
        for i = 1, #entry.rolls do
            local r = entry.rolls[i]
            local rKeyLower = (r.playerKey or r.playerName):lower()
            if rKeyLower == winLower or r.playerName:lower() == winNameLower then
                r.isWinner = true
                entry.winnerRollType = r.rollType
                entry.winnerRoll = r.roll
            else
                r.isWinner = nil
            end
        end
        sortLootRolls(entry.rolls)
        return true
    end

    -- 6. Direct loot receipt: "You receive loot: __ITEM__" / "Name receives loot: __ITEM__"
    local looter = nil
    if clean:match("^You receive loot: __ITEM__") then
        looter = "You"
    else
        looter = clean:match("^(.+) receives loot: __ITEM__")
    end
    if looter then
        local dName, pKey, cls = resolvePartyParticipant(active, looter)
        -- Avoid duplicating a roll-won item that Blizzard echoes as "receives loot" immediately after "won:"
        local recent = findMatchingLootEntry(active, itemLink, 20)
        if recent and (not recent.pending) and recent.winnerName then
            local sameWinner = (recent.winnerKey and pKey and recent.winnerKey:lower() == pKey:lower())
                or (recent.winnerName:lower() == dName:lower())
            if sameWinner then
                return false
            end
        end
        local entry = createLootEntry(active, itemLink, nil, qty, false)
        entry.winnerName = dName
        entry.winnerKey = pKey
        entry.winnerClass = cls
        entry.winnerRollType = "looted"
        return true
    end

    return false
end

---@param encounterID integer
---@param lootListKey integer
---@return boolean updated
function Store.SyncEncounterLootDrop(encounterID, lootListKey)
    local active = Store.GetActiveParty()
    if not active or not (C_LootHistory and C_LootHistory.GetSortedInfoForDrop) then
        return false
    end
    local ok, drop = pcall(C_LootHistory.GetSortedInfoForDrop, encounterID, lootListKey)
    if not ok or type(drop) ~= "table" or type(drop.itemHyperlink) ~= "string" or drop.itemHyperlink == "" then
        return false
    end
    if hasanysecretvalues and hasanysecretvalues(drop.itemHyperlink) then
        return false
    end

    local encEntryId = "enc:" .. tostring(encounterID) .. ":" .. tostring(lootListKey)
    active.loot = active.loot or {}
    ---@type YapperPartyLootItem?
    local entry = nil
    for i = #active.loot, 1, -1 do
        if active.loot[i].id == encEntryId then
            entry = active.loot[i]
            break
        end
    end
    if not entry then
        entry = createLootEntry(active, drop.itemHyperlink, encEntryId, nil, true)
    end

    entry.allPassed = drop.allPassed and true or nil
    entry.rolls = {}
    if type(drop.rollInfos) == "table" then
        for i = 1, #drop.rollInfos do
            local ri = drop.rollInfos[i]
            if type(ri) == "table" and type(ri.playerName) == "string" then
                local st = ri.state
                local rType = "pass"
                if st == 0 or st == 1 then
                    rType = "need"
                elseif st == 2 then
                    rType = "transmog"
                elseif st == 3 then
                    rType = "greed"
                end
                if st ~= 4 then -- skip NoRoll
                    local dName, pKey, cls = resolvePartyParticipant(active, ri.playerName)
                    table.insert(entry.rolls, {
                        playerName = dName,
                        playerKey = pKey,
                        playerClass = ri.playerClass or cls,
                        rollType = rType,
                        roll = type(ri.roll) == "number" and ri.roll or nil,
                        isWinner = ri.isWinner and true or nil,
                    })
                end
            end
        end
        sortLootRolls(entry.rolls)
    end

    if type(drop.winner) == "table" and type(drop.winner.playerName) == "string" then
        local dName, pKey, cls = resolvePartyParticipant(active, drop.winner.playerName)
        entry.pending = nil
        entry.winnerName = dName
        entry.winnerKey = pKey
        entry.winnerClass = drop.winner.playerClass or cls
        entry.winnerRoll = type(drop.winner.roll) == "number" and drop.winner.roll or nil
        local st = drop.winner.state
        entry.winnerRollType = (st == 0 or st == 1) and "need" or (st == 3 and "greed" or (st == 2 and "transmog" or "looted"))
    elseif drop.allPassed then
        entry.pending = nil
        entry.winnerRollType = "all_passed"
    end

    return true
end

---@param partyId? string
---@param minQuality? integer
---@return YapperPartyLootItem[]
function Store.GetPartyLoot(partyId, minQuality)
    local thread = partyId and Store.GetPartyById(partyId) or Store.GetActiveParty()
    if not thread or type(thread.loot) ~= "table" then
        return {}
    end
    local minQ = minQuality or 0
    ---@type YapperPartyLootItem[]
    local out = {}
    for i = #thread.loot, 1, -1 do
        local item = thread.loot[i]
        if (item.quality or 1) >= minQ then
            table.insert(out, item)
        end
    end
    return out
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
        local guid = UnitGUID and UnitGUID(unitOrName) or nil
        if not (hasanysecretvalues and hasanysecretvalues(guid)) and type(guid) == "string" and guid ~= "" then
            for key, m in pairs(active.members or {}) do
                if m.guid == guid then
                    targetKey = key
                    break
                end
            end
        end
        if not targetKey and UnitName then
            local uName, uRealm = UnitName(unitOrName)
            if not (hasanysecretvalues and hasanysecretvalues(uName, uRealm)) and type(uName) == "string" and uName ~= "" then
                local full = (type(uRealm) == "string" and uRealm ~= "") and (uName .. "-" .. uRealm) or uName
                local _, resolvedKey = resolvePartyParticipant(active, full)
                targetKey = resolvedKey
            end
        end
    else
        local _, resolvedKey = resolvePartyParticipant(active, unitOrName)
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
