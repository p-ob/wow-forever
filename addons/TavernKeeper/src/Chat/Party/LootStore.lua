---@type string, TavernKeeperNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store

-- ============================================================================
-- Party Loot & Roll Tracking (CHAT_MSG_LOOT + START_LOOT_ROLL + C_LootHistory)
-- ============================================================================

local MAX_PARTY_LOOT = 200
local MIN_STORED_LOOT_QUALITY = 2 -- Uncommon (green) or higher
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
    local cnQ = tonumber(itemLink:match("|cnIQ(%d):"))
    local quality = cnQ or (hex and QUALITY_BY_HEX[hex:lower()]) or 1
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
    if C_Item and C_Item.GetItemQualityByID then
        local okQ, qById = pcall(C_Item.GetItemQualityByID, itemLink)
        if okQ and not (hasanysecretvalues and hasanysecretvalues(qById)) and type(qById) == "number" then
            quality = qById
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

local function compareLootRoll(a, b)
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
end

---@param rolls TavernKeeperPartyLootRoll[]
local function sortLootRolls(rolls)
    table.sort(rolls, compareLootRoll)
end

---@param aLink string?
---@param aId integer?
---@param aName string?
---@param bLink string?
---@param bId integer?
---@param bName string?
---@return boolean
local function isSameLootItem(aLink, aId, aName, bLink, bId, bName)
    if aLink and bLink and aLink == bLink then
        return true
    end
    if aId and bId and aId == bId then
        if (not aName) or (not bName) or aName == bName then
            return true
        end
    end
    if aName and bName and aName ~= "" and aName == bName and ((not aId) or (not bId)) then
        return true
    end
    return false
end

---@param active TavernKeeperPartyThread
---@param itemLink string
---@param allowCompletedWithin? integer
---@return TavernKeeperPartyLootItem?
local function findMatchingLootEntry(active, itemLink, allowCompletedWithin)
    if not active or type(active.loot) ~= "table" then
        return nil
    end
    local targetName = itemLink:match("|h%[([^%]]+)%]|h")
    local targetID = tonumber(itemLink:match("|Hitem:(%d+)"))
    local now = time()
    for i = #active.loot, 1, -1 do
        local entry = active.loot[i]
        if isSameLootItem(entry.itemLink, entry.itemID, entry.itemName, itemLink, targetID, targetName) then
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

---@param lootList TavernKeeperPartyLootItem[]
local function prunePartyLoot(lootList)
    while #lootList > MAX_PARTY_LOOT do
        -- Evict the oldest lowest-quality item first so grey/white trash never evicts Uncommon/Rare/Epic drops
        local victimIdx = 1
        local victimQuality = lootList[1].quality or 1
        for i = 2, #lootList do
            local q = lootList[i].quality or 1
            if q < victimQuality then
                victimQuality = q
                victimIdx = i
                if victimQuality <= 0 then
                    break
                end
            end
        end
        table.remove(lootList, victimIdx)
    end
end

---@param active TavernKeeperPartyThread
---@param itemLink string
---@param idOverride? string
---@param quantity? integer
---@param pending? boolean
---@param qualityOverride? integer
---@param iconOverride? integer|string
---@return TavernKeeperPartyLootItem?
local function createLootEntry(active, itemLink, idOverride, quantity, pending, qualityOverride, iconOverride)
    local itemName, itemID, quality, icon = parseItemLinkMeta(itemLink)
    if type(qualityOverride) == "number" and qualityOverride >= 0 then
        quality = qualityOverride
    end
    if (quality or 1) < MIN_STORED_LOOT_QUALITY then
        return nil
    end
    active.loot = active.loot or {}
    lootSeq = lootSeq + 1
    local now = time()
    if iconOverride ~= nil and not icon then
        icon = iconOverride
    end
    ---@type TavernKeeperPartyLootItem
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
    prunePartyLoot(active.loot)
    return entry
end

---@param entry TavernKeeperPartyLootItem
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
            entry._rollsDirty = true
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
    entry._rollsDirty = true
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
    local rollQuality = nil
    local rollIcon = nil
    if GetLootRollItemInfo then
        local tex, _, count, quality = GetLootRollItemInfo(rollID)
        if not (hasanysecretvalues and hasanysecretvalues(count)) and type(count) == "number" and count > 1 then
            qty = count
        end
        if not (hasanysecretvalues and hasanysecretvalues(quality)) and type(quality) == "number" and quality >= 0 then
            rollQuality = quality
        end
        if not (hasanysecretvalues and hasanysecretvalues(tex)) and tex ~= nil then
            rollIcon = tex
        end
    end
    return createLootEntry(active, link, rollEntryId, qty, true, rollQuality, rollIcon) ~= nil
end

---@param text string
---@return boolean recorded
function Store.RecordPartyLootChat(text)
    local active = Store.GetActiveParty()
    if not active or type(text) ~= "string" or text == "" then
        return false
    end
    local itemLink = text:match("(|c%x%x%x%x%x%x%x%x|Hitem:[^|]+|h%[[^%]]+%]|h|r)")
        or text:match("(|cn[^:]+:|Hitem:[^|]+|h%[[^%]]+%]|h|r)")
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
            if not entry then
                return false
            end
            local dName, pKey, cls = Store.ResolvePartyParticipant(active, roller)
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
            if not entry then
                return false
            end
            local dName, pKey, cls = Store.ResolvePartyParticipant(active, selPlayer)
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
        if not entry then
            return false
        end
        local dName, pKey, cls = Store.ResolvePartyParticipant(active, passPlayer)
        upsertLootRoll(entry, dName, pKey, cls, "pass", nil)
        return true
    end

    -- 4. Everyone passed
    if clean:match("^Everyone passed on: __ITEM__") then
        local entry = findMatchingLootEntry(active, itemLink) or createLootEntry(active, itemLink, nil, qty, false)
        if not entry then
            return false
        end
        entry.pending = nil
        entry.allPassed = true
        entry.winnerRollType = "all_passed"
        entry.t = time()
        return true
    end

    -- 5. Roll winner: "You won: __ITEM__" / "You have won: __ITEM__" / "Name won: __ITEM__"
    local winPlayer = nil
    if clean:match("^You won: __ITEM__") or clean:match("^You have won: __ITEM__") then
        winPlayer = "You"
    else
        winPlayer = clean:match("^(.+) won: __ITEM__")
    end
    if winPlayer then
        local entry = findMatchingLootEntry(active, itemLink, 15) or createLootEntry(active, itemLink, nil, qty, false)
        if not entry then
            return false
        end
        local dName, pKey, cls = Store.ResolvePartyParticipant(active, winPlayer)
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
        local dName, pKey, cls = Store.ResolvePartyParticipant(active, looter)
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
        if not entry then
            return false
        end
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
    if not ok or type(drop) ~= "table" then
        return false
    end
    if hasanysecretvalues and hasanysecretvalues(drop.itemHyperlink) then
        return false
    end
    if type(drop.itemHyperlink) ~= "string" or drop.itemHyperlink == "" then
        return false
    end

    local encEntryId = "enc:" .. tostring(encounterID) .. ":" .. tostring(lootListKey)
    active.loot = active.loot or {}
    ---@type TavernKeeperPartyLootItem?
    local entry = nil
    for i = #active.loot, 1, -1 do
        if active.loot[i].id == encEntryId then
            entry = active.loot[i]
            break
        end
    end
    if not entry then
        entry = createLootEntry(active, drop.itemHyperlink, encEntryId, nil, true)
        if not entry then
            return false
        end
    end

    local allPassed = (not Util.HasSecret(drop.allPassed)) and drop.allPassed and true or nil
    entry.allPassed = allPassed
    entry.rolls = {}
    if type(drop.rollInfos) == "table" then
        for i = 1, #drop.rollInfos do
            local ri = drop.rollInfos[i]
            if type(ri) == "table"
                and not Util.HasSecret(ri.playerName, ri.playerClass, ri.state, ri.roll, ri.isWinner)
                and type(ri.playerName) == "string"
            then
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
                    local dName, pKey, cls = Store.ResolvePartyParticipant(active, ri.playerName)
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

    if type(drop.winner) == "table"
        and not Util.HasSecret(drop.winner.playerName, drop.winner.playerClass, drop.winner.roll, drop.winner.state)
        and type(drop.winner.playerName) == "string"
    then
        local dName, pKey, cls = Store.ResolvePartyParticipant(active, drop.winner.playerName)
        entry.pending = nil
        entry.winnerName = dName
        entry.winnerKey = pKey
        entry.winnerClass = drop.winner.playerClass or cls
        entry.winnerRoll = type(drop.winner.roll) == "number" and drop.winner.roll or nil
        local st = drop.winner.state
        entry.winnerRollType = (st == 0 or st == 1) and "need" or (st == 3 and "greed" or (st == 2 and "transmog" or "looted"))
    elseif allPassed then
        entry.pending = nil
        entry.winnerRollType = "all_passed"
    end

    return true
end

---@param partyId? string
---@param minQuality? integer
---@return TavernKeeperPartyLootItem[]
function Store.GetPartyLoot(partyId, minQuality)
    local thread = partyId and Store.GetPartyById(partyId) or Store.GetActiveParty()
    if not thread or type(thread.loot) ~= "table" then
        return {}
    end
    -- Prune orphaned pending rows when a matching resolved row exists within 240s
    for i = #thread.loot, 1, -1 do
        local p = thread.loot[i]
        if p.pending and (not p.rolls or #p.rolls == 0) then
            for j = #thread.loot, 1, -1 do
                if j ~= i then
                    local other = thread.loot[j]
                    if not other.pending
                        and math.abs((other.t or 0) - (p.t or 0)) <= 240
                        and isSameLootItem(p.itemLink, p.itemID, p.itemName, other.itemLink, other.itemID, other.itemName)
                    then
                        table.remove(thread.loot, i)
                        break
                    end
                end
            end
        end
    end
    local minQ = math.max(MIN_STORED_LOOT_QUALITY, minQuality or 0)
    ---@type TavernKeeperPartyLootItem[]
    local out = {}
    for i = #thread.loot, 1, -1 do
        local item = thread.loot[i]
        if (item.quality or 1) >= minQ then
            if item._rollsDirty and type(item.rolls) == "table" then
                sortLootRolls(item.rolls)
                item._rollsDirty = nil
            end
            table.insert(out, item)
        end
    end
    return out
end

local function compareLootTally(a, b)
    if a.count ~= b.count then
        return a.count > b.count
    end
    if a.needCount ~= b.needCount then
        return a.needCount > b.needCount
    end
    return (a.name or ""):lower() < (b.name or ""):lower()
end

---@param partyId? string
---@param minQuality? integer
---@param preloadedItems? TavernKeeperPartyLootItem[]
---@return TavernKeeperPartyLootTallyEntry[]
function Store.GetPartyLootTally(partyId, minQuality, preloadedItems)
    local items = preloadedItems or Store.GetPartyLoot(partyId, minQuality)
    ---@type table<string, TavernKeeperPartyLootTallyEntry>
    local byKey = {}
    ---@type TavernKeeperPartyLootTallyEntry[]
    local out = {}
    for i = 1, #items do
        local item = items[i]
        if not item.pending and not item.allPassed and item.winnerName and item.winnerName ~= "" then
            local k = (item.winnerKey or item.winnerName):lower()
            local entry = byKey[k]
            if not entry then
                entry = {
                    key = item.winnerKey or item.winnerName,
                    name = item.winnerName,
                    class = item.winnerClass,
                    count = 0,
                    needCount = 0,
                    greedCount = 0,
                }
                byKey[k] = entry
                table.insert(out, entry)
            end
            entry.count = entry.count + 1
            if item.winnerRollType == "need" then
                entry.needCount = entry.needCount + 1
            elseif item.winnerRollType == "greed" then
                entry.greedCount = entry.greedCount + 1
            end
            if item.winnerClass and not entry.class then
                entry.class = item.winnerClass
            end
        end
    end
    table.sort(out, compareLootTally)
    return out
end

---Clears all recorded loot items for a party thread (defaults to the active party).
---@param partyId? string
---@return boolean cleared
function Store.ClearPartyLoot(partyId)
    local thread = partyId and Store.GetPartyById(partyId) or Store.GetActiveParty()
    if not thread then
        return false
    end
    thread.loot = {}
    return true
end
