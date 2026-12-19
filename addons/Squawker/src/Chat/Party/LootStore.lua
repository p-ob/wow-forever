---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store
local Safe = POBCore.Safe

-- ============================================================================
-- Party Loot & Roll Tracking (CHAT_MSG_LOOT + START_LOOT_ROLL + C_LootHistory)
-- ============================================================================

local MAX_PARTY_LOOT = 200
local MIN_STORED_LOOT_QUALITY = 2 -- Uncommon (green) or higher
local PENDING_ROLL_TIMEOUT = 240 -- Seconds before an unresolved pending roll expires
local ROLL_ENC_MERGE_WINDOW = 10 -- Seconds within which START_LOOT_ROLL and C_LootHistory pair up
local lootSeq = 0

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
    local itemName, itemID, quality, icon = Util.ParseItemLinkMeta(itemLink)
    return itemName or itemLink, itemID, quality, icon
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

---@param rolls SquawkerPartyLootRoll[]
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

---@param active SquawkerPartyThread
---@param itemLink string
---@param allowCompletedWithin? integer
---@param allowExpiredWithin? integer
---@return SquawkerPartyLootItem?
local function findMatchingLootEntry(active, itemLink, allowCompletedWithin, allowExpiredWithin)
    if not active or type(active.loot) ~= "table" then
        return nil
    end
    local targetName = itemLink:match("|h%[([^%]]+)%]|h")
    local targetID = tonumber(itemLink:match("|Hitem:(%d+)"))
    local now = time()
    ---@type SquawkerPartyLootItem?
    local expiredFallback = nil
    for i = #active.loot, 1, -1 do
        local entry = active.loot[i]
        if isSameLootItem(entry.itemLink, entry.itemID, entry.itemName, itemLink, targetID, targetName) then
            local age = now - (entry.t or 0)
            if entry.pending and age <= PENDING_ROLL_TIMEOUT then
                return entry
            end
            if allowCompletedWithin and (not entry.pending) and (not entry.expired) and age <= allowCompletedWithin then
                return entry
            end
            if allowExpiredWithin and not expiredFallback
                and entry.expired and (not entry.winnerName) and (not entry.allPassed)
                and age <= allowExpiredWithin
            then
                expiredFallback = entry
            end
        end
    end
    return expiredFallback
end

---@param lootList SquawkerPartyLootItem[]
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

---@param active SquawkerPartyThread
---@param itemLink string
---@param idOverride? string
---@param quantity? integer
---@param pending? boolean
---@param qualityOverride? integer
---@param iconOverride? integer|string
---@return SquawkerPartyLootItem?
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
    ---@type SquawkerPartyLootItem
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

---@param entry SquawkerPartyLootItem
---@param displayName string
---@param playerKey? string
---@param classToken? string
---@param rollType "need"|"greed"|"disenchant"|"pass"|"transmog"
---@param rollValue? integer
---@param isWinner? boolean
local function upsertLootRoll(entry, displayName, playerKey, classToken, rollType, rollValue, isWinner)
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
            if isWinner ~= nil then
                r.isWinner = isWinner and true or nil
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
        isWinner = isWinner and true or nil,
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
    local link = Safe.TryString(GetLootRollItemLink, rollID)
    if not link then
        return false
    end
    local rollEntryId = "roll:" .. tostring(rollID)
    active.loot = active.loot or {}
    for i = #active.loot, 1, -1 do
        local existing = active.loot[i]
        if existing.id == rollEntryId or existing.rollID == rollID then
            return false
        end
    end
    local linkName, linkID = parseItemLinkMeta(link)
    local now = time()
    -- If C_LootHistory already created an encounter drop row for this roll in the same window, link to it instead of duplicating
    for i = #active.loot, 1, -1 do
        local existing = active.loot[i]
        if existing.pending
            and existing.rollID == nil
            and type(existing.id) == "string"
            and existing.id:sub(1, 4) == "enc:"
            and math.abs(now - (existing.t or 0)) <= ROLL_ENC_MERGE_WINDOW
            and isSameLootItem(existing.itemLink, existing.itemID, existing.itemName, link, linkID, linkName)
        then
            existing.rollID = rollID
            return false
        end
    end
    local qty = nil
    local rollQuality = nil
    local rollIcon = nil
    if GetLootRollItemInfo then
        local tex, _, count, quality = GetLootRollItemInfo(rollID)
        if not Safe.IsSecret(count) and type(count) == "number" and count > 1 then
            qty = count
        end
        if not Safe.IsSecret(quality) and type(quality) == "number" and quality >= 0 then
            rollQuality = quality
        end
        if not Safe.IsSecret(tex) and tex ~= nil then
            rollIcon = tex
        end
    end
    local created = createLootEntry(active, link, rollEntryId, qty, true, rollQuality, rollIcon)
    if created then
        created.rollID = rollID
        return true
    end
    return false
end

local ROLL_RESULT_GLOBALS = {
    { "LOOT_ROLL_ROLLED_NEED", "need" },
    { "LOOT_ROLL_ROLLED_GREED", "greed" },
    { "LOOT_ROLL_ROLLED_DE", "disenchant" },
    { "LOOT_ROLL_ROLLED_TRANSMOG", "transmog" },
}

local SELF_SELECT_GLOBALS = {
    { "LOOT_ROLL_NEED_SELF", "need" },
    { "LOOT_ROLL_GREED_SELF", "greed" },
    { "LOOT_ROLL_DISENCHANT_SELF", "disenchant" },
    { "LOOT_ROLL_TRANSMOG_SELF", "transmog" },
}

local OTHER_SELECT_GLOBALS = {
    { "LOOT_ROLL_NEED", "need" },
    { "LOOT_ROLL_GREED", "greed" },
    { "LOOT_ROLL_DISENCHANT", "disenchant" },
    { "LOOT_ROLL_TRANSMOG", "transmog" },
}

local OTHER_PASS_GLOBALS = {
    "LOOT_ROLL_PASSED_AUTO",
    "LOOT_ROLL_PASSED_AUTO_FEMALE",
    "LOOT_ROLL_PASSED",
}

local function isItemToken(v)
    return type(v) == "string" and (v == "__ITEM__" or v == "__ITEM__.")
end

---@param text string
---@return boolean recorded
function Store.RecordPartyLootChat(text)
    local active = Store.GetActiveParty()
    if not active or type(text) ~= "string" or text == "" then
        return false
    end
    -- Strip modern 12.0 Loot History hyperlink prefix (e.g. "|HlootHistory:79726081|h[Loot]|h: ")
    text = text:gsub("^%s*|c%x%x%x%x%x%x%x%x|HlootHistory:[^|]+|h%[[^%]]+%]|h|r:?%s*", "")
    text = text:gsub("^%s*|HlootHistory:[^|]+|h%[[^%]]+%]|h:?%s*", "")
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
    local rollTypeMatched, rollNumMatched, rollerMatched = nil, nil, nil
    if Util.MatchGlobalString then
        for i = 1, #ROLL_RESULT_GLOBALS do
            local ok, rNum, rItem, rPlayer = Util.MatchGlobalString(clean, ROLL_RESULT_GLOBALS[i][1])
            if ok and rNum and isItemToken(rItem) and rPlayer then
                rollTypeMatched = ROLL_RESULT_GLOBALS[i][2]
                rollNumMatched = tonumber(rNum)
                rollerMatched = rPlayer
                break
            end
        end
    end
    if not rollTypeMatched then
        local rollKind, rollNumStr, roller = clean:match("^(%a+) Roll %- (%d+) for __ITEM__ by (.+)$")
        if rollKind and rollNumStr and roller then
            local rk = rollKind:lower()
            if rk == "need" or rk == "greed" or rk == "disenchant" or rk == "transmog" then
                rollTypeMatched = rk
                rollNumMatched = tonumber(rollNumStr)
                rollerMatched = roller
            end
        end
    end
    if rollTypeMatched and rollNumMatched and rollerMatched then
        local entry = findMatchingLootEntry(active, itemLink, 30) or createLootEntry(active, itemLink, nil, qty, true)
        if not entry then
            return false
        end
        local dName, pKey, cls = Store.ResolvePartyParticipant(active, rollerMatched)
        upsertLootRoll(entry, dName, pKey, cls, rollTypeMatched, rollNumMatched)
        return true
    end

    -- 2. Roll selection: "You have selected Need for: __ITEM__" / "Name has selected Greed for: __ITEM__"
    local selPlayer, selType = nil, nil
    if Util.MatchGlobalString then
        for i = 1, #SELF_SELECT_GLOBALS do
            local ok, rItem = Util.MatchGlobalString(clean, SELF_SELECT_GLOBALS[i][1])
            if ok and isItemToken(rItem) then
                selPlayer = "You"
                selType = SELF_SELECT_GLOBALS[i][2]
                break
            end
        end
        if not selPlayer then
            for i = 1, #OTHER_SELECT_GLOBALS do
                local ok, rPlayer, rItem = Util.MatchGlobalString(clean, OTHER_SELECT_GLOBALS[i][1])
                if ok and rPlayer and isItemToken(rItem) then
                    selPlayer = rPlayer
                    selType = OTHER_SELECT_GLOBALS[i][2]
                    break
                end
            end
        end
    end
    if not selPlayer then
        local selKind = clean:match("^You have selected (%a+) for: __ITEM__")
        if selKind then
            selPlayer = "You"
        else
            selPlayer, selKind = clean:match("^(.+) has selected (%a+) for: __ITEM__")
        end
        if selPlayer and selKind then
            local rk = selKind:lower()
            if rk == "need" or rk == "greed" or rk == "disenchant" or rk == "transmog" then
                selType = rk
            else
                selPlayer = nil
            end
        end
    end
    if selPlayer and selType then
        local entry = findMatchingLootEntry(active, itemLink) or createLootEntry(active, itemLink, nil, qty, true)
        if not entry then
            return false
        end
        local dName, pKey, cls = Store.ResolvePartyParticipant(active, selPlayer)
        upsertLootRoll(entry, dName, pKey, cls, selType, nil)
        return true
    end

    -- 3. Pass: "You passed on: __ITEM__" / "Name passed on: __ITEM__" / "Name automatically passed on: __ITEM__"
    local passPlayer = nil
    if Util.MatchGlobalString then
        local okSelf, itemSelf = Util.MatchGlobalString(clean, "LOOT_ROLL_PASSED_SELF")
        if okSelf and isItemToken(itemSelf) then
            passPlayer = "You"
        end
        if not passPlayer then
            local okSelfAuto, itemSelfAuto = Util.MatchGlobalString(clean, "LOOT_ROLL_PASSED_SELF_AUTO")
            if okSelfAuto and isItemToken(itemSelfAuto) then
                passPlayer = "You"
            end
        end
        if not passPlayer then
            for i = 1, #OTHER_PASS_GLOBALS do
                local okOther, rPlayer, rItem = Util.MatchGlobalString(clean, OTHER_PASS_GLOBALS[i])
                if okOther and rPlayer and isItemToken(rItem) then
                    passPlayer = rPlayer
                    break
                end
            end
        end
    end
    if not passPlayer then
        if clean:match("^You passed on: __ITEM__") or clean:match("^You automatically passed on: __ITEM__") then
            passPlayer = "You"
        else
            passPlayer = clean:match("^(.+) automatically passed on: __ITEM__") or clean:match("^(.+) passed on: __ITEM__")
        end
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
    local allPassed = false
    if Util.MatchGlobalString then
        local okAll, itemAll = Util.MatchGlobalString(clean, "LOOT_ROLL_ALL_PASSED")
        if okAll and isItemToken(itemAll) then
            allPassed = true
        end
    end
    if not allPassed and clean:match("^Everyone passed on: __ITEM__") then
        allPassed = true
    end
    if allPassed then
        local entry = findMatchingLootEntry(active, itemLink, nil, 600) or createLootEntry(active, itemLink, nil, qty, false)
        if not entry then
            return false
        end
        entry.pending = nil
        entry.expired = nil
        entry.allPassed = true
        entry.winnerRollType = "all_passed"
        entry.t = time()
        return true
    end

    -- 5. Roll winner: "You won: __ITEM__" / "You have won: __ITEM__" / "Name won: __ITEM__"
    local winPlayer = nil
    if Util.MatchGlobalString then
        local okSelfWin, itemSelfWin = Util.MatchGlobalString(clean, "LOOT_ROLL_YOU_WON")
        if okSelfWin and isItemToken(itemSelfWin) then
            winPlayer = "You"
        else
            local okWin, rPlayer, rItem = Util.MatchGlobalString(clean, "LOOT_ROLL_WON")
            if okWin and rPlayer and isItemToken(rItem) then
                winPlayer = rPlayer
            end
        end
    end
    if not winPlayer then
        if clean:match("^You won: __ITEM__") or clean:match("^You have won: __ITEM__") then
            winPlayer = "You"
        else
            winPlayer = clean:match("^(.+) won: __ITEM__")
        end
    end
    if winPlayer then
        local entry = findMatchingLootEntry(active, itemLink, 15, 600) or createLootEntry(active, itemLink, nil, qty, false)
        if not entry then
            return false
        end
        local dName, pKey, cls = Store.ResolvePartyParticipant(active, winPlayer)
        entry.pending = nil
        entry.expired = nil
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
    if Util.MatchGlobalString then
        local okSelfLoot, itemSelfLoot = Util.MatchGlobalString(clean, "LOOT_ITEM_SELF")
        if okSelfLoot and isItemToken(itemSelfLoot) then
            looter = "You"
        end
        if not looter then
            local okSelfMult, itemSelfMult = Util.MatchGlobalString(text, "LOOT_ITEM_SELF_MULTIPLE")
            if okSelfMult and itemSelfMult == itemLink then
                looter = "You"
            end
        end
        if not looter then
            local okOtherLoot, rPlayer, rItem = Util.MatchGlobalString(clean, "LOOT_ITEM")
            if okOtherLoot and rPlayer and isItemToken(rItem) then
                looter = rPlayer
            end
        end
        if not looter then
            local okOtherMult, rPlayer, rItem = Util.MatchGlobalString(text, "LOOT_ITEM_MULTIPLE")
            if okOtherMult and rPlayer and rItem == itemLink then
                looter = rPlayer
            end
        end
    end
    if not looter then
        if clean:match("^You receive loot: __ITEM__") then
            looter = "You"
        else
            looter = clean:match("^(.+) receives loot: __ITEM__")
        end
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
    local ok, drop = Safe.TryCall(C_LootHistory.GetSortedInfoForDrop, encounterID, lootListKey)
    if not ok or type(drop) ~= "table" then
        return false
    end
    if Safe.IsSecret(drop.itemHyperlink) or type(drop.itemHyperlink) ~= "string" or drop.itemHyperlink == "" then
        return false
    end

    local encEntryId = "enc:" .. tostring(encounterID) .. ":" .. tostring(lootListKey)
    active.loot = active.loot or {}
    ---@type SquawkerPartyLootItem?
    local entry = nil
    for i = #active.loot, 1, -1 do
        if active.loot[i].id == encEntryId then
            entry = active.loot[i]
            break
        end
    end
    if not entry then
        -- Adopt a matching pending START_LOOT_ROLL row from the same window instead of creating a duplicate
        local dropName, dropID = parseItemLinkMeta(drop.itemHyperlink)
        local now = time()
        for i = #active.loot, 1, -1 do
            local candidate = active.loot[i]
            if candidate.pending
                and type(candidate.id) == "string"
                and candidate.id:sub(1, 5) == "roll:"
                and math.abs(now - (candidate.t or 0)) <= ROLL_ENC_MERGE_WINDOW
                and isSameLootItem(candidate.itemLink, candidate.itemID, candidate.itemName, drop.itemHyperlink, dropID, dropName)
            then
                if candidate.rollID == nil then
                    candidate.rollID = tonumber(candidate.id:sub(6))
                end
                candidate.id = encEntryId
                entry = candidate
                break
            end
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
    entry.rolls = entry.rolls or {}
    if type(drop.rollInfos) == "table" and #drop.rollInfos > 0 then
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
                    upsertLootRoll(
                        entry,
                        dName,
                        pKey,
                        ri.playerClass or cls,
                        rType,
                        type(ri.roll) == "number" and ri.roll or nil,
                        ri.isWinner and true or nil
                    )
                end
            end
        end
        sortLootRolls(entry.rolls)
        entry._rollsDirty = nil
    end

    if type(drop.winner) == "table"
        and not Util.HasSecret(drop.winner.playerName, drop.winner.playerClass, drop.winner.roll, drop.winner.state)
        and type(drop.winner.playerName) == "string"
    then
        local dName, pKey, cls = Store.ResolvePartyParticipant(active, drop.winner.playerName)
        entry.pending = nil
        entry.expired = nil
        entry.winnerName = dName
        entry.winnerKey = pKey
        entry.winnerClass = drop.winner.playerClass or cls
        entry.winnerRoll = type(drop.winner.roll) == "number" and drop.winner.roll or nil
        local st = drop.winner.state
        entry.winnerRollType = (st == 0 or st == 1) and "need" or (st == 3 and "greed" or (st == 2 and "transmog" or "looted"))
    elseif allPassed then
        entry.pending = nil
        entry.expired = nil
        entry.winnerRollType = "all_passed"
    end

    return true
end

---@param partyId? string
---@param minQuality? integer
---@return SquawkerPartyLootItem[]
function Store.GetPartyLoot(partyId, minQuality)
    local thread = partyId and Store.GetPartyById(partyId) or Store.GetActiveParty()
    if not thread or type(thread.loot) ~= "table" then
        return {}
    end
    -- Prune orphaned pending rows when a matching resolved row exists within 240s,
    -- collapse legacy duplicate roll:/enc: pending pairs for the same drop,
    -- and expire stale pending rows once the roll window has elapsed or the party is archived.
    local now = time()
    local isArchived = not thread.active
    for i = #thread.loot, 1, -1 do
        local p = thread.loot[i]
        if p.pending and (not p.rolls or #p.rolls == 0) then
            local isRollEntry = type(p.id) == "string" and p.id:sub(1, 5) == "roll:"
            local pRollID = isRollEntry and (p.rollID or tonumber(p.id:sub(6))) or nil
            local pruned = false
            for j = #thread.loot, 1, -1 do
                if j ~= i then
                    local other = thread.loot[j]
                    local delta = math.abs((other.t or 0) - (p.t or 0))
                    if isSameLootItem(p.itemLink, p.itemID, p.itemName, other.itemLink, other.itemID, other.itemName) then
                        local otherIsResolved = (not other.pending) and (not other.expired)
                            and (other.winnerName ~= nil or other.allPassed == true)
                        local otherIsEnc = type(other.id) == "string" and other.id:sub(1, 4) == "enc:"
                        local compatibleRollPair = isRollEntry and otherIsEnc and delta <= ROLL_ENC_MERGE_WINDOW
                            and (other.rollID == nil or (pRollID ~= nil and other.rollID == pRollID))
                        if (otherIsResolved and delta <= PENDING_ROLL_TIMEOUT) or compatibleRollPair then
                            if compatibleRollPair and other.rollID == nil and pRollID ~= nil then
                                other.rollID = pRollID
                            end
                            table.remove(thread.loot, i)
                            pruned = true
                            break
                        end
                    end
                end
            end
            if not pruned and (isArchived or (now - (p.t or 0)) > PENDING_ROLL_TIMEOUT) then
                p.pending = nil
                p.expired = true
            end
        elseif p.pending and (isArchived or (now - (p.t or 0)) > PENDING_ROLL_TIMEOUT) then
            p.pending = nil
            p.expired = true
        end
    end
    local minQ = math.max(MIN_STORED_LOOT_QUALITY, minQuality or 0)
    ---@type SquawkerPartyLootItem[]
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
---@param preloadedItems? SquawkerPartyLootItem[]
---@return SquawkerPartyLootTallyEntry[]
function Store.GetPartyLootTally(partyId, minQuality, preloadedItems)
    local items = preloadedItems or Store.GetPartyLoot(partyId, minQuality)
    ---@type table<string, SquawkerPartyLootTallyEntry>
    local byKey = {}
    ---@type SquawkerPartyLootTallyEntry[]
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

local BACKFILL_LOOT_MATCH_WINDOW = 300
local VALID_ROLL_TYPES = {
    need = true,
    greed = true,
    disenchant = true,
    pass = true,
    transmog = true,
}

---@param a SquawkerPartyLootItem
---@param b SquawkerPartyLootItem
---@return boolean
local function compareLootTime(a, b)
    return (a.t or 0) < (b.t or 0)
end

---@param s? string
---@return string
local function lowerOrEmpty(s)
    return (type(s) == "string") and s:lower() or ""
end

---Merges loot records shared by a groupmate into `thread` without duplicating drops already recorded locally.
---Each incoming record matches at most one local drop (one-to-one), and a drop already won by a different
---player is never treated as the same drop, so duplicate copies of an item stay separate.
---Existing entries only gain missing winner info and rolls from players not yet recorded; local data always wins.
---New shared entries are inserted in time order before pruning, so they cannot evict newer local drops.
---@param thread SquawkerPartyThread
---@param incoming SquawkerPartyLootItem[]
---@return integer added, integer updated
function Store.MergeBackfilledPartyLoot(thread, incoming)
    if type(thread) ~= "table" or type(incoming) ~= "table" or #incoming == 0 then
        return 0, 0
    end
    thread.loot = thread.loot or {}
    local added, updated = 0, 0
    ---@type table<SquawkerPartyLootItem, boolean>
    local usedThisMerge = {}
    for i = 1, #incoming do
        local inc = incoming[i]
        local link = type(inc) == "table" and inc.itemLink or nil
        local incT = type(inc) == "table" and inc.t or nil
        if type(link) == "string" and link:find("|Hitem:", 1, true) and type(incT) == "number"
            and not (thread.runResetAt and incT < thread.runResetAt)
        then
            local incName, incID = parseItemLinkMeta(link)
            local incWinner = lowerOrEmpty(inc.winnerKey or inc.winnerName)

            -- Prefer a drop with the same winner, then an unresolved drop; never a drop won by someone else.
            ---@type SquawkerPartyLootItem?
            local match = nil
            local matchScore = -1
            local matchDelta = math.huge
            for j = #thread.loot, 1, -1 do
                local e = thread.loot[j]
                local delta = math.abs((e.t or 0) - incT)
                if not usedThisMerge[e]
                    and delta <= BACKFILL_LOOT_MATCH_WINDOW
                    and isSameLootItem(e.itemLink, e.itemID, e.itemName, link, incID, incName)
                then
                    local eWinner = lowerOrEmpty(e.winnerKey or e.winnerName)
                    local score = -1
                    if eWinner ~= "" and incWinner ~= "" then
                        score = (eWinner == incWinner) and 2 or -1
                    else
                        score = 1
                    end
                    if score > matchScore or (score == matchScore and score >= 0 and delta < matchDelta) then
                        if score >= 0 then
                            match = e
                            matchScore = score
                            matchDelta = delta
                        end
                    end
                end
            end

            local entry = match
            local changed = false
            if entry then
                usedThisMerge[entry] = true
            else
                local itemName, itemID, quality, icon = parseItemLinkMeta(link)
                if (quality or 1) >= MIN_STORED_LOOT_QUALITY then
                    lootSeq = lootSeq + 1
                    ---@type SquawkerPartyLootItem
                    local newEntry = {
                        id = "bf-" .. tostring(math.floor(incT)) .. "-" .. tostring(lootSeq),
                        t = math.floor(incT),
                        itemLink = link,
                        itemName = itemName,
                        itemID = itemID,
                        quality = quality,
                        icon = icon,
                        quantity = (type(inc.quantity) == "number" and inc.quantity > 1) and math.floor(inc.quantity) or nil,
                        rolls = {},
                        backfilled = true,
                    }
                    -- Insert in chronological position so pruning evicts by age/quality correctly
                    local insertAt = #thread.loot + 1
                    for j = #thread.loot, 1, -1 do
                        if (thread.loot[j].t or 0) <= newEntry.t then
                            break
                        end
                        insertAt = j
                    end
                    table.insert(thread.loot, insertAt, newEntry)
                    usedThisMerge[newEntry] = true
                    entry = newEntry
                    added = added + 1
                end
            end

            if entry then
                if (not entry.winnerName or entry.winnerName == "") and type(inc.winnerName) == "string" and inc.winnerName ~= "" then
                    entry.winnerName = inc.winnerName
                    entry.winnerKey = inc.winnerKey
                    entry.winnerClass = inc.winnerClass
                    entry.winnerRollType = VALID_ROLL_TYPES[inc.winnerRollType or ""] and inc.winnerRollType or nil
                    entry.winType = inc.winType
                    entry.winnerRoll = inc.winnerRoll
                    entry.pending = nil
                    entry.expired = nil
                    changed = true
                end
                if inc.allPassed and not entry.winnerName and not entry.allPassed then
                    entry.allPassed = true
                    entry.pending = nil
                    entry.expired = nil
                    changed = true
                end
                if type(inc.rolls) == "table" then
                    entry.rolls = entry.rolls or {}
                    for r = 1, #inc.rolls do
                        local roll = inc.rolls[r]
                        if type(roll) == "table" and type(roll.playerName) == "string" and roll.playerName ~= ""
                            and VALID_ROLL_TYPES[roll.rollType or ""]
                        then
                            local rKey = (roll.playerKey or roll.playerName):lower()
                            local known = false
                            for k = 1, #entry.rolls do
                                local er = entry.rolls[k]
                                if (er.playerKey or er.playerName):lower() == rKey or er.playerName:lower() == roll.playerName:lower() then
                                    known = true
                                    break
                                end
                            end
                            if not known then
                                upsertLootRoll(entry, roll.playerName, roll.playerKey, roll.playerClass, roll.rollType, roll.roll)
                                changed = true
                            end
                        end
                    end
                end
                if changed and match then
                    updated = updated + 1
                end
            end
        end
    end
    if added > 0 then
        table.sort(thread.loot, compareLootTime)
        prunePartyLoot(thread.loot)
    end
    return added, updated
end
