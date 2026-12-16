---@type string, BankerNS
local _, ns = ...

---@class BankerBagUpgrader
local BagUpgrader = {}
ns.BagUpgrader = BagUpgrader

local Safe = POBCore.Safe

local STEP_DELAY = 0.08
local MAX_LOCK_WAIT_TICKS = 12
local MAX_SWAP_VERIFY_TICKS = 8
local MAX_BAG_SLOTS = 100

local activeRunId = 0
local isUpgrading = false
local bindConfirmTriggered = false

---@type table<integer, integer>
local bagCapacityCache = {}
---@type table<integer, boolean>
local pendingItemLoads = {}

---@param scope? string
---@return "bags"|"bank"|"all"
local function normalizeScope(scope)
    if scope == "bank" or scope == "all" then
        return scope
    end
    return "bags"
end

---@return boolean
local function hasAsyncTimer()
    local cTimer = _G.C_Timer
    return type(cTimer) == "table" and type(cTimer.After) == "function"
end

---@return boolean
local function isInCombat()
    if type(_G.InCombatLockdown) ~= "function" then
        return false
    end
    local ok, locked = Safe.TryCall(_G.InCombatLockdown)
    return ok and locked == true
end

---@return boolean
local function hasCursorItem()
    if type(_G.GetCursorInfo) ~= "function" then
        return false
    end
    local ok, cursorType = Safe.TryCall(_G.GetCursorInfo)
    return ok and cursorType ~= nil and not ns.Util.IsSecret(cursorType)
end

local function clearCursorSafe()
    if type(_G.ClearCursor) == "function" then
        Safe.TryCall(_G.ClearCursor)
    end
end

---@return any
local function getCharacterBankType()
    local enum = _G.Enum
    return type(enum) == "table" and type(enum.BankType) == "table" and enum.BankType.Character or nil
end

---@return boolean
function BagUpgrader.BankUsesPlayerBags()
    local cBank = _G.C_Bank
    if type(cBank) == "table" and type(cBank.ShouldUsePlayerBagsInBank) == "function" then
        local ok, usesBags = Safe.TryCall(cBank.ShouldUsePlayerBagsInBank)
        if ok and not ns.Util.IsSecret(usesBags) and type(usesBags) == "boolean" then
            return usesBags
        end
    end
    return true
end

---@param bagID integer
---@return integer?
local function resolveInventorySlotID(bagID)
    local cContainer = _G.C_Container
    if type(cContainer) == "table" and type(cContainer.ContainerIDToInventoryID) == "function" then
        local ok, invSlot = Safe.TryCall(cContainer.ContainerIDToInventoryID, bagID)
        if ok and not ns.Util.IsSecret(invSlot) and type(invSlot) == "number" and invSlot > 0 then
            return invSlot
        end
    end

    return nil
end

---@param bagID integer
---@return integer numSlots, integer bagFamily
local function readEquippedContainerMeta(bagID)
    local cContainer = _G.C_Container
    if type(cContainer) ~= "table" then
        return 0, 0
    end

    local numSlots = 0
    if type(cContainer.GetContainerNumSlots) == "function" then
        local ok, count = Safe.TryCall(cContainer.GetContainerNumSlots, bagID)
        if ok and not ns.Util.IsSecret(count) and type(count) == "number" and count > 0 then
            numSlots = count
        end
    end

    local bagFamily = 0
    if numSlots > 0 and type(cContainer.GetContainerNumFreeSlots) == "function" then
        local ok, _, family = Safe.TryCall(cContainer.GetContainerNumFreeSlots, bagID)
        if ok and not ns.Util.IsSecret(family) and type(family) == "number" and family >= 0 then
            bagFamily = family
        end
    end

    return numSlots, bagFamily
end

---@param invSlot integer
---@return integer? itemID, string? link
local function readEquippedBagItem(invSlot)
    local itemID = nil
    if type(_G.GetInventoryItemID) == "function" then
        local ok, id = Safe.TryCall(_G.GetInventoryItemID, "player", invSlot)
        if ok and not ns.Util.IsSecret(id) and type(id) == "number" and id > 0 then
            itemID = id
        end
    end

    local link = nil
    if type(_G.GetInventoryItemLink) == "function" then
        local ok, itemLink = Safe.TryCall(_G.GetInventoryItemLink, "player", invSlot)
        if ok and not ns.Util.IsSecret(itemLink) and type(itemLink) == "string" and itemLink ~= "" then
            link = itemLink
        end
    end

    return itemID, link
end

---@param bagID integer
---@param invSlot integer
---@param fallbackLabel string
---@return string
local function readEquippedBagName(bagID, invSlot, fallbackLabel)
    local _, link = readEquippedBagItem(invSlot)
    if link then
        return link
    end

    local cContainer = _G.C_Container
    if type(cContainer) == "table" and type(cContainer.GetBagName) == "function" then
        local ok, name = Safe.TryCall(cContainer.GetBagName, bagID)
        if ok and not ns.Util.IsSecret(name) and type(name) == "string" and name ~= "" then
            return name
        end
    end

    return fallbackLabel
end

---@return BankerEquippedBagSlot[]
function BagUpgrader.GetPlayerEquippedBagSlots()
    local slots = {}
    local bagIDs = {}
    local seen = {}

    local enum = _G.Enum
    if type(enum) == "table" and type(enum.BagIndex) == "table" then
        local bagIndex = enum.BagIndex
        ns.Util.AppendBagID(bagIDs, seen, bagIndex.Bag_1)
        ns.Util.AppendBagID(bagIDs, seen, bagIndex.Bag_2)
        ns.Util.AppendBagID(bagIDs, seen, bagIndex.Bag_3)
        ns.Util.AppendBagID(bagIDs, seen, bagIndex.Bag_4)
    end

    if #bagIDs == 0 then
        for bagID = 1, 4 do
            ns.Util.AppendBagID(bagIDs, seen, bagID)
        end
    end

    for i = 1, #bagIDs do
        local bagID = bagIDs[i]
        local invSlot = resolveInventorySlotID(bagID)
        if invSlot then
            local numSlots, bagFamily = readEquippedContainerMeta(bagID)
            local itemID, link = readEquippedBagItem(invSlot)
            local label = "Bag " .. tostring(i)
            slots[#slots + 1] = {
                kind = "bags",
                bagID = bagID,
                invSlot = invSlot,
                slotIndex = i,
                label = label,
                currentSlots = numSlots,
                bagFamily = bagFamily,
                itemID = itemID,
                itemName = numSlots > 0 and readEquippedBagName(bagID, invSlot, label) or "Empty Slot",
                hyperlink = link,
            }
        end
    end

    return slots
end

---@return BankerEquippedBagSlot[]
function BagUpgrader.GetBankEquippedBagSlots()
    if not ns.Scanner.IsBankOpen() or not BagUpgrader.BankUsesPlayerBags() then
        return {}
    end

    local enum = _G.Enum
    local bagIndex = type(enum) == "table" and type(enum.BagIndex) == "table" and enum.BagIndex or nil
    local mainBankID = bagIndex and bagIndex.Characterbanktab or -2
    local legacyBankID = bagIndex and bagIndex.Bank or -1
    -- On WoW: Forever (ShouldUsePlayerBagsInBank), CharacterBankTab_1 (6) is the built-in main bank
    -- container (e.g. 48 slots); purchased equippable bank bag slots start at CharacterBankTab_2 (7).
    local builtInBankTabID = bagIndex and bagIndex.CharacterBankTab_1 or 6

    local bankBagIDs = {}
    local seen = {}

    local cBank = _G.C_Bank
    local bankType = getCharacterBankType()
    if bankType ~= nil and type(cBank) == "table" then
        if type(cBank.FetchPurchasedBankTabIDs) == "function" then
            local ok, tabIDs = Safe.TryCall(cBank.FetchPurchasedBankTabIDs, bankType)
            if ok and type(tabIDs) == "table" then
                for i = 1, #tabIDs do
                    local id = tabIDs[i]
                    if type(id) == "number" and not ns.Util.IsSecret(id)
                        and id ~= mainBankID and id ~= legacyBankID and id ~= builtInBankTabID and id > 0
                    then
                        ns.Util.AppendBagID(bankBagIDs, seen, id)
                    end
                end
            end
        end

        if #bankBagIDs == 0 and type(cBank.FetchNumPurchasedBankTabs) == "function" then
            local ok, numTabs = Safe.TryCall(cBank.FetchNumPurchasedBankTabs, bankType)
            if ok and not ns.Util.IsSecret(numTabs) and type(numTabs) == "number" and numTabs > 1 then
                for idx = 2, numTabs do
                    local id = bagIndex and bagIndex["CharacterBankTab_" .. idx] or (5 + idx)
                    ns.Util.AppendBagID(bankBagIDs, seen, id)
                end
            end
        end
    end

    local slots = {}
    for i = 1, #bankBagIDs do
        local bagID = bankBagIDs[i]
        local invSlot = resolveInventorySlotID(bagID)
        if invSlot then
            local numSlots, bagFamily = readEquippedContainerMeta(bagID)
            local itemID, link = readEquippedBagItem(invSlot)
            local label = "Bank Bag " .. tostring(i)
            slots[#slots + 1] = {
                kind = "bank",
                bagID = bagID,
                invSlot = invSlot,
                slotIndex = i,
                label = label,
                currentSlots = numSlots,
                bagFamily = bagFamily,
                itemID = itemID,
                itemName = numSlots > 0 and readEquippedBagName(bagID, invSlot, label) or "Empty Slot",
                hyperlink = link,
            }
        end
    end

    return slots
end

---@param text string
---@return integer?
local function parseSlotCountFromLine(text)
    if ns.Util.IsSecret(text) or type(text) ~= "string" or text == "" then
        return nil
    end

    local globalFmt = _G.CONTAINER_SLOTS
    if not ns.Util.IsSecret(globalFmt) and type(globalFmt) == "string" and globalFmt ~= "" then
        local pattern = string.gsub(globalFmt, "([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
        pattern = string.gsub(pattern, "%%%%d", "(%%d+)")
        pattern = string.gsub(pattern, "%%%%s", ".+")
        local matched = string.match(text, pattern)
        if matched then
            local n = tonumber(matched)
            if type(n) == "number" and n >= 1 and n <= MAX_BAG_SLOTS then
                return math.floor(n)
            end
        end
    end

    local fallback = string.match(text, "(%d+)%s+[Ss]lot%f[%A]")
    if fallback then
        local n = tonumber(fallback)
        if type(n) == "number" and n >= 1 and n <= MAX_BAG_SLOTS then
            return math.floor(n)
        end
    end

    return nil
end

---@param tooltipData any
---@return integer?
local function parseSlotCountFromTooltipData(tooltipData)
    if type(tooltipData) ~= "table" or ns.Util.IsSecret(tooltipData) then
        return nil
    end
    local lines = tooltipData.lines
    if type(lines) ~= "table" or ns.Util.IsSecret(lines) then
        return nil
    end

    for i = 1, #lines do
        local line = lines[i]
        if type(line) == "table" and not ns.Util.IsSecret(line) then
            local count = parseSlotCountFromLine(line.leftText)
            if count then
                return count
            end
        end
    end

    return nil
end

---@param bagID integer
---@param slot integer
---@param itemID integer
---@return integer?
function BagUpgrader.GetBagItemSlotCount(bagID, slot, itemID)
    if ns.Util.IsSecret(itemID) or type(itemID) ~= "number" or itemID <= 0 then
        return nil
    end

    local cached = bagCapacityCache[itemID]
    if cached ~= nil then
        return cached
    end

    local cTooltipInfo = _G.C_TooltipInfo
    if type(cTooltipInfo) == "table" then
        if type(cTooltipInfo.GetBagItem) == "function" then
            local ok, data = Safe.TryCall(cTooltipInfo.GetBagItem, bagID, slot)
            if ok then
                local count = parseSlotCountFromTooltipData(data)
                if count then
                    bagCapacityCache[itemID] = count
                    return count
                end
            end
        end

        if type(cTooltipInfo.GetItemByID) == "function" then
            local ok, data = Safe.TryCall(cTooltipInfo.GetItemByID, itemID)
            if ok then
                local count = parseSlotCountFromTooltipData(data)
                if count then
                    bagCapacityCache[itemID] = count
                    return count
                end
            end
        end
    end

    local cItem = _G.C_Item
    if type(cItem) == "table" and type(cItem.RequestLoadItemDataByID) == "function" then
        pendingItemLoads[itemID] = true
        Safe.TryCall(cItem.RequestLoadItemDataByID, itemID)
    end

    return nil
end

---@param bagID integer
---@param slot integer
---@param itemID integer
---@return boolean
local function isItemUnboundBoE(bagID, slot, itemID)
    local cItem = _G.C_Item
    if type(cItem) ~= "table" then
        return false
    end

    local bindType = nil
    if type(cItem.GetItemInfo) == "function" then
        local ok, _, _, _, _, _, _, _, _, _, _, _, _, _, bt = Safe.TryCall(cItem.GetItemInfo, itemID)
        if ok and not ns.Util.IsSecret(bt) and type(bt) == "number" then
            bindType = bt
        end
    end

    local onEquip = 2
    local enum = _G.Enum
    if type(enum) == "table" and type(enum.ItemBind) == "table" and type(enum.ItemBind.OnEquip) == "number" then
        onEquip = enum.ItemBind.OnEquip
    end

    if bindType ~= onEquip then
        return false
    end

    local itemLocation = _G.ItemLocation
    if type(itemLocation) == "table"
        and type(itemLocation.CreateFromBagAndSlot) == "function"
        and type(cItem.IsBound) == "function"
    then
        local loc = itemLocation:CreateFromBagAndSlot(bagID, slot)
        if loc ~= nil then
            local ok, bound = Safe.TryCall(cItem.IsBound, loc)
            if ok and not ns.Util.IsSecret(bound) and bound == true then
                return false
            end
        end
    end

    return true
end

---@param itemID integer
---@return boolean isBag, integer bagFamily, boolean isNormal
local function inspectBagItemType(itemID)
    local cItem = _G.C_Item
    if type(cItem) ~= "table" or type(cItem.GetItemInfoInstant) ~= "function" then
        return false, 0, false
    end

    local ok, _, _, _, itemEquipLoc, _, classID, subClassID = Safe.TryCall(cItem.GetItemInfoInstant, itemID)
    if not ok or ns.Util.IsSecret(itemEquipLoc) or itemEquipLoc ~= "INVTYPE_BAG" then
        return false, 0, false
    end

    local bagFamily = 0
    if type(cItem.GetItemFamily) == "function" then
        local famOk, fam = Safe.TryCall(cItem.GetItemFamily, itemID)
        if famOk and not ns.Util.IsSecret(fam) and type(fam) == "number" and fam >= 0 then
            bagFamily = fam
        end
    end

    local isNormal = (bagFamily == 0)
    if isNormal and not ns.Util.IsSecret(classID) and not ns.Util.IsSecret(subClassID) then
        if type(classID) == "number" and classID ~= 1 then
            isNormal = false
        elseif type(subClassID) == "number" and subClassID ~= 0 then
            isNormal = false
        end
    end

    return true, bagFamily, isNormal
end

---@return integer[]
local function getCandidateSourceContainerIDs()
    local bagIDs = {}
    local seen = {}

    local playerBags = ns.Depositor.GetPlayerBagIDs()
    for i = 1, #playerBags do
        ns.Util.AppendBagID(bagIDs, seen, playerBags[i])
    end

    if ns.Scanner.IsBankOpen() then
        local bankBags = ns.Scanner.GetCharacterBankBagIDs()
        for i = 1, #bankBags do
            ns.Util.AppendBagID(bagIDs, seen, bankBags[i])
        end
    end

    return bagIDs
end

---@return BankerCandidateBag[]
function BagUpgrader.FindCandidateBags()
    local candidates = {}
    local cContainer = _G.C_Container
    if type(cContainer) ~= "table" or type(cContainer.GetContainerNumSlots) ~= "function" then
        return candidates
    end

    local bagIDs = getCandidateSourceContainerIDs()
    for i = 1, #bagIDs do
        local bagID = bagIDs[i]
        local numSlots = cContainer.GetContainerNumSlots(bagID)
        if not ns.Util.IsSecret(numSlots) and type(numSlots) == "number" and numSlots > 0 then
            for slot = 1, numSlots do
                local itemID, _, isLocked, itemName, hyperlink, isEmpty = ns.Util.ReadContainerSlot(bagID, slot)
                if not isEmpty and itemID and not isLocked then
                    local isBag, bagFamily, isNormal = inspectBagItemType(itemID)
                    if isBag then
                        local slotCount = BagUpgrader.GetBagItemSlotCount(bagID, slot, itemID)
                        if slotCount and slotCount > 0 then
                            candidates[#candidates + 1] = {
                                bagID = bagID,
                                slot = slot,
                                itemID = itemID,
                                slotCount = slotCount,
                                bagFamily = bagFamily,
                                isNormal = isNormal,
                                isBoE = isItemUnboundBoE(bagID, slot, itemID),
                                itemName = itemName or ("Bag #" .. tostring(itemID)),
                                hyperlink = hyperlink,
                            }
                        end
                    end
                end
            end
        end
    end

    return candidates
end

---@param target BankerEquippedBagSlot
---@param candidate BankerCandidateBag
---@return boolean
local function isCompatibleUpgrade(target, candidate)
    if candidate.slotCount <= target.currentSlots then
        return false
    end

    if target.currentSlots == 0 then
        return candidate.isNormal
    end

    if target.bagFamily == 0 then
        return candidate.isNormal
    end

    return (not candidate.isNormal) and candidate.bagFamily == target.bagFamily
end

---@param scope? "bags"|"bank"|"all"
---@return BankerBagUpgradePlan[]
function BagUpgrader.PlanUpgrades(scope)
    local normalized = normalizeScope(scope)
    local targets = {}

    if normalized == "bags" or normalized == "all" then
        local playerSlots = BagUpgrader.GetPlayerEquippedBagSlots()
        for i = 1, #playerSlots do
            targets[#targets + 1] = playerSlots[i]
        end
    end

    if (normalized == "bank" or normalized == "all") and ns.Scanner.IsBankOpen() and BagUpgrader.BankUsesPlayerBags() then
        local bankSlots = BagUpgrader.GetBankEquippedBagSlots()
        for i = 1, #bankSlots do
            targets[#targets + 1] = bankSlots[i]
        end
    end

    if #targets == 0 then
        return {}
    end

    local candidates = BagUpgrader.FindCandidateBags()
    if #candidates == 0 then
        return {}
    end

    -- Sort candidates largest first; break ties by preferring bags already in player inventory.
    table.sort(candidates, function(a, b)
        if a.slotCount ~= b.slotCount then
            return a.slotCount > b.slotCount
        end
        if a.bagID ~= b.bagID then
            return a.bagID < b.bagID
        end
        return a.slot < b.slot
    end)

    -- Sort targets: player bags before bank bags (for "all"), then smallest currentSlots first.
    table.sort(targets, function(a, b)
        if a.kind ~= b.kind then
            return a.kind == "bags"
        end
        if a.currentSlots ~= b.currentSlots then
            return a.currentSlots < b.currentSlots
        end
        return a.slotIndex < b.slotIndex
    end)

    local usedCandidate = {}
    local plans = {}

    for t = 1, #targets do
        local target = targets[t]
        for c = 1, #candidates do
            if not usedCandidate[c] and isCompatibleUpgrade(target, candidates[c]) then
                usedCandidate[c] = true
                plans[#plans + 1] = {
                    target = target,
                    candidate = candidates[c],
                }
                break
            end
        end
    end

    return plans
end

---@param excludeBagID integer
---@param preferPlayerBags boolean
---@return integer? destBagID, integer? destSlot
local function findFreeDestinationSlot(excludeBagID, preferPlayerBags)
    local cContainer = _G.C_Container
    if type(cContainer) ~= "table" or type(cContainer.GetContainerNumSlots) ~= "function" then
        return nil, nil
    end

    local searchOrder = {}
    local seen = {}

    local function appendBags(list)
        for i = 1, #list do
            local bagID = list[i]
            if bagID ~= excludeBagID then
                ns.Util.AppendBagID(searchOrder, seen, bagID)
            end
        end
    end

    local playerBags = ns.Depositor.GetPlayerBagIDs()
    local bankBags = ns.Scanner.IsBankOpen() and ns.Scanner.GetCharacterBankBagIDs() or {}

    if preferPlayerBags then
        appendBags(playerBags)
        appendBags(bankBags)
    else
        appendBags(bankBags)
        appendBags(playerBags)
    end

    local enum = _G.Enum
    local reagentBagID = type(enum) == "table" and type(enum.BagIndex) == "table" and enum.BagIndex.ReagentBag or 5

    for i = 1, #searchOrder do
        local bagID = searchOrder[i]
        if bagID ~= reagentBagID then
            local numSlots, bagFamily = readEquippedContainerMeta(bagID)
            if numSlots > 0 and bagFamily == 0 then
                for slot = 1, numSlots do
                    local _, _, isLocked, _, _, isEmpty = ns.Util.ReadContainerSlot(bagID, slot)
                    if isEmpty and not isLocked then
                        return bagID, slot
                    end
                end
            end
        end
    end

    return nil, nil
end

---@param bagID integer
---@return integer? slot, integer? itemID, boolean anyLocked
local function findFirstOccupiedSlot(bagID)
    local cContainer = _G.C_Container
    if type(cContainer) ~= "table" or type(cContainer.GetContainerNumSlots) ~= "function" then
        return nil, nil, false
    end

    local numSlots = cContainer.GetContainerNumSlots(bagID)
    if ns.Util.IsSecret(numSlots) or type(numSlots) ~= "number" or numSlots <= 0 then
        return nil, nil, false
    end

    local anyLocked = false
    for slot = 1, numSlots do
        local itemID, _, isLocked, _, _, isEmpty = ns.Util.ReadContainerSlot(bagID, slot)
        if not isEmpty then
            if isLocked then
                anyLocked = true
            elseif itemID then
                return slot, itemID, anyLocked
            end
        end
    end

    return nil, nil, anyLocked
end

---@param srcBag integer
---@param srcSlot integer
---@param dstBag integer
---@param dstSlot integer
---@return boolean
local function moveContainerItem(srcBag, srcSlot, dstBag, dstSlot)
    local cContainer = _G.C_Container
    if type(cContainer) ~= "table" or type(cContainer.PickupContainerItem) ~= "function" then
        return false
    end

    local ok1 = Safe.TryCall(cContainer.PickupContainerItem, srcBag, srcSlot)
    if not ok1 then
        clearCursorSafe()
        return false
    end

    local ok2 = Safe.TryCall(cContainer.PickupContainerItem, dstBag, dstSlot)
    if not ok2 then
        clearCursorSafe()
        return false
    end

    return true
end

---@param srcBag integer
---@param srcSlot integer
---@param targetInvSlot integer
---@return boolean
local function equipBagIntoInventorySlot(srcBag, srcSlot, targetInvSlot)
    local cContainer = _G.C_Container
    if type(cContainer) ~= "table" or type(cContainer.PickupContainerItem) ~= "function" then
        return false
    end
    if type(_G.PickupInventoryItem) ~= "function" then
        return false
    end

    local ok1 = Safe.TryCall(cContainer.PickupContainerItem, srcBag, srcSlot)
    if not ok1 then
        clearCursorSafe()
        return false
    end

    local ok2 = Safe.TryCall(_G.PickupInventoryItem, targetInvSlot)
    if not ok2 then
        clearCursorSafe()
        return false
    end

    return true
end

---@param bagID integer
---@return integer? freeSlot
local function findFirstFreeSlotInBag(bagID)
    local cContainer = _G.C_Container
    if type(cContainer) ~= "table" or type(cContainer.GetContainerNumSlots) ~= "function" then
        return nil
    end

    local numSlots = cContainer.GetContainerNumSlots(bagID)
    if ns.Util.IsSecret(numSlots) or type(numSlots) ~= "number" or numSlots <= 0 then
        return nil
    end

    for slot = 1, numSlots do
        local _, _, isLocked, _, _, isEmpty = ns.Util.ReadContainerSlot(bagID, slot)
        if isEmpty and not isLocked then
            return slot
        end
    end

    return nil
end

---@return boolean
local function hasLockedCandidateBag()
    local cContainer = _G.C_Container
    if type(cContainer) ~= "table" or type(cContainer.GetContainerNumSlots) ~= "function" then
        return false
    end

    local bagIDs = getCandidateSourceContainerIDs()
    for i = 1, #bagIDs do
        local bagID = bagIDs[i]
        local numSlots = cContainer.GetContainerNumSlots(bagID)
        if not ns.Util.IsSecret(numSlots) and type(numSlots) == "number" and numSlots > 0 then
            for slot = 1, numSlots do
                local itemID, _, isLocked, _, _, isEmpty = ns.Util.ReadContainerSlot(bagID, slot)
                if not isEmpty and itemID and isLocked then
                    local isBag = inspectBagItemType(itemID)
                    if isBag then
                        return true
                    end
                end
            end
        end
    end

    return false
end

---@param preferredBag integer
---@param preferredSlot integer
---@param excludeBag integer
---@param preferPlayerBags boolean
---@return integer? destBag, integer? destSlot
local function depositCursorItemIfHeld(preferredBag, preferredSlot, excludeBag, preferPlayerBags)
    if not hasCursorItem() then
        if preferredBag ~= excludeBag then
            return preferredBag, preferredSlot
        end
        return nil, nil
    end

    local cContainer = _G.C_Container
    if type(cContainer) ~= "table" or type(cContainer.PickupContainerItem) ~= "function" then
        clearCursorSafe()
        return nil, nil
    end

    -- Try placing back into the slot where the new bag came from if it's empty and not the swapped bag.
    if preferredBag ~= excludeBag then
        local _, _, isLocked, _, _, isEmpty = ns.Util.ReadContainerSlot(preferredBag, preferredSlot)
        if isEmpty and not isLocked then
            Safe.TryCall(cContainer.PickupContainerItem, preferredBag, preferredSlot)
            if not hasCursorItem() then
                return preferredBag, preferredSlot
            end
        end
    end

    local destBag, destSlot = findFreeDestinationSlot(excludeBag, preferPlayerBags)
    if destBag and destSlot then
        Safe.TryCall(cContainer.PickupContainerItem, destBag, destSlot)
        if not hasCursorItem() then
            return destBag, destSlot
        end
    end

    if hasCursorItem() then
        clearCursorSafe()
    end
    return nil, nil
end

---@return boolean
function BagUpgrader.IsUpgrading()
    return isUpgrading
end

function BagUpgrader.OnBindConfirm()
    if isUpgrading then
        bindConfirmTriggered = true
    end
end

function BagUpgrader.Cancel()
    activeRunId = activeRunId + 1
    if isUpgrading then
        isUpgrading = false
        bindConfirmTriggered = false
        if ns.BankButton and type(ns.BankButton.Refresh) == "function" then
            ns.BankButton.Refresh()
        end
    end
end

---@param itemID any
---@return boolean
function BagUpgrader.OnItemDataLoaded(itemID)
    if ns.Util.IsSecret(itemID) or type(itemID) ~= "number" then
        return false
    end
    if not pendingItemLoads[itemID] then
        return false
    end
    pendingItemLoads[itemID] = nil
    return true
end

function BagUpgrader.ResetCache()
    bagCapacityCache = {}
    pendingItemLoads = {}
end

---@param plan BankerBagUpgradePlan
---@return string
function BagUpgrader.FormatPlanLine(plan)
    local target = plan.target
    local candidate = plan.candidate
    local fromText = target.currentSlots > 0 and (tostring(target.currentSlots) .. "-slot") or "Empty"
    local bagLabel = candidate.hyperlink or candidate.itemName
    local boeTag = candidate.isBoE and " (BoE)" or ""
    return string.format(
        "%s: %s -> %d-slot %s%s",
        target.label,
        fromText,
        candidate.slotCount,
        bagLabel,
        boeTag
    )
end

---@param scope? "bags"|"bank"|"all"
---@return BankerBagUpgradePlan[]
function BagUpgrader.PreviewUpgrades(scope)
    local normalized = normalizeScope(scope)

    if normalized == "bank" then
        if not ns.Scanner.IsBankOpen() then
            ns.Util.PrintMessage("Open your bank first to preview bank bag upgrades.")
            return {}
        end
        if not BagUpgrader.BankUsesPlayerBags() then
            ns.Util.PrintMessage("Your bank uses fixed bank tabs rather than equippable bags.")
            return {}
        end
    end

    local plans = BagUpgrader.PlanUpgrades(normalized)
    if #plans == 0 then
        ns.Util.PrintMessage("No bag upgrades found.")
        return plans
    end

    local upgradeWord = ns.Util.Pluralize(#plans, "bag upgrade")
    ns.Util.PrintMessage(string.format("Found %d %s:", #plans, upgradeWord))
    for i = 1, #plans do
        ns.Util.PrintMessage("  " .. BagUpgrader.FormatPlanLine(plans[i]))
    end
    return plans
end

---@param scope? "bags"|"bank"|"all"
---@param onComplete? fun(upgradedCount: integer, failedReason?: string)
---@return boolean started
function BagUpgrader.UpgradeBags(scope, onComplete)
    local normalized = normalizeScope(scope)

    if isUpgrading then
        ns.Util.PrintMessage("A bag upgrade is already in progress.")
        return false
    end

    if ns.Depositor and ns.Depositor.IsDepositing() then
        ns.Util.PrintMessage("Wait for deposit matching to finish before upgrading bags.")
        return false
    end

    if isInCombat() then
        ns.Util.PrintMessage("Cannot swap bags while in combat.")
        return false
    end

    if hasCursorItem() then
        ns.Util.PrintMessage("Clear your cursor before upgrading bags.")
        return false
    end

    if normalized == "bank" then
        if not ns.Scanner.IsBankOpen() then
            ns.Util.PrintMessage("Open your bank first to upgrade bank bags.")
            return false
        end
        if not BagUpgrader.BankUsesPlayerBags() then
            ns.Util.PrintMessage("Your bank uses fixed bank tabs rather than equippable bags.")
            return false
        end
    end

    local initialPlans = BagUpgrader.PlanUpgrades(normalized)
    if #initialPlans == 0 then
        ns.Util.PrintMessage("No bag upgrades found.")
        if type(onComplete) == "function" then
            onComplete(0, nil)
        end
        return false
    end

    activeRunId = activeRunId + 1
    local runId = activeRunId
    isUpgrading = true
    bindConfirmTriggered = false

    if ns.BankButton and type(ns.BankButton.Refresh) == "function" then
        ns.BankButton.Refresh()
    end

    local upgradedCount = 0
    local replanWaitTicks = 0

    ---@type { target: BankerEquippedBagSlot, candBag: integer, candSlot: integer, candItemID: integer, candSlots: integer, oldItemID?: integer, oldSlots: integer, phase: string, triedDirect: boolean, waitTicks: integer, stagedItems: { bagID: integer, slot: integer, itemID: integer }[], abortReason?: string, settleSlot?: { bagID: integer, slot: integer }, pendingMove?: { srcBag: integer, srcSlot: integer, dstBag: integer, dstSlot: integer, itemID: integer, isCandidateMove: boolean, isStagingMove: boolean, nextPhase: string } }?
    local current = nil

    local function finish(reason)
        if runId ~= activeRunId then
            return
        end
        isUpgrading = false
        bindConfirmTriggered = false

        if ns.Scanner.IsBankOpen() then
            ns.Scanner.ScanBank()
        end
        if ns.BankButton and type(ns.BankButton.Refresh) == "function" then
            ns.BankButton.Refresh()
        end

        if reason == "bind_confirm" then
            if upgradedCount > 0 then
                local word = ns.Util.Pluralize(upgradedCount, "bag")
                ns.Util.PrintMessage(string.format(
                    "Upgraded %d %s. Confirm the Bind-on-Equip popup, then run the command again to continue.",
                    upgradedCount,
                    word
                ))
            else
                ns.Util.PrintMessage("Confirm the Bind-on-Equip popup, then run the command again to continue.")
            end
        elseif reason then
            if upgradedCount > 0 then
                local word = ns.Util.Pluralize(upgradedCount, "bag")
                ns.Util.PrintMessage(string.format("Upgraded %d %s before stopping: %s", upgradedCount, word, reason))
            else
                ns.Util.PrintMessage(reason)
            end
        else
            local word = ns.Util.Pluralize(upgradedCount, "bag")
            ns.Util.PrintMessage(string.format("Upgraded %d %s.", upgradedCount, word))
        end

        if type(onComplete) == "function" then
            onComplete(upgradedCount, reason)
        end
    end

    local function selectNextPlan()
        local plans = BagUpgrader.PlanUpgrades(normalized)
        if #plans == 0 then
            return nil
        end
        local nextPlan = plans[1]
        return {
            target = nextPlan.target,
            candBag = nextPlan.candidate.bagID,
            candSlot = nextPlan.candidate.slot,
            candItemID = nextPlan.candidate.itemID,
            candSlots = nextPlan.candidate.slotCount,
            oldItemID = nextPlan.target.itemID,
            oldSlots = nextPlan.target.currentSlots,
            phase = "prepare",
            triedDirect = false,
            waitTicks = 0,
            stagedItems = {},
            abortReason = nil,
            settleSlot = nil,
            pendingMove = nil,
        }
    end

    local step

    local function scheduleNext()
        if hasAsyncTimer() then
            _G.C_Timer.After(STEP_DELAY, step)
        else
            step()
        end
    end

    ---@param reason string
    local function failOrRestore(reason)
        if current and #current.stagedItems > 0 then
            current.abortReason = reason
            current.phase = "restore_staged"
            current.waitTicks = 0
            scheduleNext()
            return
        end
        finish(reason)
    end

    ---@param preferPlayerBags boolean
    local function onSwapConfirmed(preferPlayerBags)
        if not current then
            return
        end
        local settleBag, settleSlot = depositCursorItemIfHeld(
            current.candBag,
            current.candSlot,
            current.target.bagID,
            preferPlayerBags
        )
        upgradedCount = upgradedCount + 1
        if current.oldItemID and settleBag and settleSlot then
            current.settleSlot = { bagID = settleBag, slot = settleSlot }
        end
        if #current.stagedItems > 0 then
            current.phase = "restore_staged"
            current.waitTicks = 0
        elseif current.settleSlot then
            current.phase = "wait_settle"
            current.waitTicks = 0
        else
            current = nil
        end
        scheduleNext()
    end

    step = function()
        if runId ~= activeRunId then
            return
        end

        if isInCombat() then
            finish("Entered combat.")
            return
        end

        if bindConfirmTriggered then
            finish("bind_confirm")
            return
        end

        if not current then
            current = selectNextPlan()
            if not current then
                if hasLockedCandidateBag() and replanWaitTicks < MAX_LOCK_WAIT_TICKS then
                    replanWaitTicks = replanWaitTicks + 1
                    scheduleNext()
                    return
                end
                finish(nil)
                return
            end
            replanWaitTicks = 0
        end

        local target = current.target
        if target.kind == "bank" and not ns.Scanner.IsBankOpen() then
            finish("Bank was closed.")
            return
        end

        local preferPlayerBags = (target.kind == "bags")

        if current.phase == "wait_move" then
            local pm = current.pendingMove
            if not pm then
                current.phase = "prepare"
                scheduleNext()
                return
            end

            local srcID, _, srcLocked, _, _, srcEmpty = ns.Util.ReadContainerSlot(pm.srcBag, pm.srcSlot)
            local dstID, _, dstLocked = ns.Util.ReadContainerSlot(pm.dstBag, pm.dstSlot)
            local moved = (srcEmpty or srcID ~= pm.itemID) and (dstID == pm.itemID) and not srcLocked and not dstLocked

            if moved then
                if pm.isCandidateMove then
                    current.candBag = pm.dstBag
                    current.candSlot = pm.dstSlot
                elseif pm.isStagingMove then
                    current.stagedItems[#current.stagedItems + 1] = {
                        bagID = pm.dstBag,
                        slot = pm.dstSlot,
                        itemID = pm.itemID,
                    }
                end
                local nextPhase = pm.nextPhase or "prepare"
                current.pendingMove = nil
                current.waitTicks = 0
                current.phase = nextPhase
                scheduleNext()
                return
            end

            current.waitTicks = current.waitTicks + 1
            if current.waitTicks >= MAX_LOCK_WAIT_TICKS then
                clearCursorSafe()
                if pm.nextPhase == "restore_staged" then
                    finish(current.abortReason or "Timed out restoring staged items.")
                else
                    failOrRestore("Timed out waiting for an item move to complete.")
                end
                return
            end

            scheduleNext()
            return
        end

        if current.phase == "wait_settle" then
            local ss = current.settleSlot
            if ss then
                local _, _, isLocked = ns.Util.ReadContainerSlot(ss.bagID, ss.slot)
                if isLocked and current.waitTicks < MAX_LOCK_WAIT_TICKS then
                    current.waitTicks = current.waitTicks + 1
                    scheduleNext()
                    return
                end
            end
            current = nil
            scheduleNext()
            return
        end

        if current.phase == "wait_equip" then
            if bindConfirmTriggered then
                finish("bind_confirm")
                return
            end

            local equippedID = readEquippedBagItem(target.invSlot)
            local newNumSlots = readEquippedContainerMeta(target.bagID)
            local swapped = (equippedID == current.candItemID and newNumSlots >= current.candSlots)
                or (newNumSlots > current.oldSlots and newNumSlots >= current.candSlots)

            if swapped then
                onSwapConfirmed(preferPlayerBags)
                return
            end

            current.waitTicks = current.waitTicks + 1
            if current.waitTicks < MAX_SWAP_VERIFY_TICKS then
                scheduleNext()
                return
            end

            -- Equip did not take effect. Clear cursor and fall back to emptying target bag if we only tried direct swap.
            clearCursorSafe()
            local occupiedSlot = findFirstOccupiedSlot(target.bagID)
            if current.triedDirect and occupiedSlot ~= nil then
                current.phase = "empty_target"
                current.waitTicks = 0
                scheduleNext()
                return
            end

            failOrRestore("Could not equip " .. tostring(target.label) .. " upgrade.")
            return
        end

        -- Recheck cursor before performing any container/inventory pickup so we never swap a player-held item.
        if hasCursorItem() then
            finish("Cursor is busy; stopped bag upgrade without clearing your cursor.")
            return
        end

        if current.phase == "restore_staged" then
            if #current.stagedItems == 0 then
                if current.abortReason then
                    finish(current.abortReason)
                elseif current.settleSlot then
                    current.phase = "wait_settle"
                    current.waitTicks = 0
                    scheduleNext()
                else
                    current = nil
                    scheduleNext()
                end
                return
            end

            local staged = current.stagedItems[#current.stagedItems]
            local curID, _, isLocked, _, _, isEmpty = ns.Util.ReadContainerSlot(staged.bagID, staged.slot)
            if isLocked then
                current.waitTicks = current.waitTicks + 1
                if current.waitTicks >= MAX_LOCK_WAIT_TICKS then
                    finish(current.abortReason or "Timed out waiting to restore staged items.")
                    return
                end
                scheduleNext()
                return
            end

            current.stagedItems[#current.stagedItems] = nil
            if isEmpty or curID ~= staged.itemID then
                scheduleNext()
                return
            end

            local freeSlot = findFirstFreeSlotInBag(target.bagID)
            if not freeSlot then
                finish(current.abortReason or ("No free slots left in " .. target.label .. " to restore staged items."))
                return
            end

            if not moveContainerItem(staged.bagID, staged.slot, target.bagID, freeSlot) then
                finish(current.abortReason or ("Failed to restore staged item to " .. target.label .. "."))
                return
            end

            current.pendingMove = {
                srcBag = staged.bagID,
                srcSlot = staged.slot,
                dstBag = target.bagID,
                dstSlot = freeSlot,
                itemID = staged.itemID,
                isCandidateMove = false,
                isStagingMove = false,
                nextPhase = "restore_staged",
            }
            current.phase = "wait_move"
            current.waitTicks = 0
            scheduleNext()
            return
        end

        -- Phase: "prepare" or "empty_target"
        -- Step 1: If the candidate bag is currently inside the bag being replaced, move it out first.
        if current.candBag == target.bagID then
            local dstBag, dstSlot = findFreeDestinationSlot(target.bagID, preferPlayerBags)
            if not dstBag or not dstSlot then
                local hint = (not ns.Scanner.IsBankOpen()) and " Open your bank to use bank slots as temporary space." or ""
                failOrRestore("Not enough free bag space to move the new bag out of " .. target.label .. "." .. hint)
                return
            end

            if not moveContainerItem(current.candBag, current.candSlot, dstBag, dstSlot) then
                failOrRestore("Failed to move the new bag out of " .. target.label .. ".")
                return
            end

            current.pendingMove = {
                srcBag = current.candBag,
                srcSlot = current.candSlot,
                dstBag = dstBag,
                dstSlot = dstSlot,
                itemID = current.candItemID,
                isCandidateMove = true,
                isStagingMove = false,
                nextPhase = current.phase,
            }
            current.phase = "wait_move"
            current.waitTicks = 0
            scheduleNext()
            return
        end

        -- Step 2: If emptying the target bag (fallback after direct swap failed), move one occupied slot out.
        if current.phase == "empty_target" then
            local occSlot, occItemID, anyLocked = findFirstOccupiedSlot(target.bagID)
            if occSlot and occItemID then
                local dstBag, dstSlot = findFreeDestinationSlot(target.bagID, preferPlayerBags)
                if not dstBag or not dstSlot then
                    local hint = (not ns.Scanner.IsBankOpen()) and " Open your bank to use bank slots as temporary space." or ""
                    failOrRestore("Not enough free space to empty " .. target.label .. "." .. hint)
                    return
                end

                if not moveContainerItem(target.bagID, occSlot, dstBag, dstSlot) then
                    failOrRestore("Failed to move an item out of " .. target.label .. ".")
                    return
                end

                current.pendingMove = {
                    srcBag = target.bagID,
                    srcSlot = occSlot,
                    dstBag = dstBag,
                    dstSlot = dstSlot,
                    itemID = occItemID,
                    isCandidateMove = false,
                    isStagingMove = true,
                    nextPhase = "empty_target",
                }
                current.phase = "wait_move"
                current.waitTicks = 0
                scheduleNext()
                return
            elseif anyLocked then
                current.waitTicks = current.waitTicks + 1
                if current.waitTicks >= MAX_LOCK_WAIT_TICKS then
                    failOrRestore("Timed out waiting for locked items in " .. target.label .. ".")
                    return
                end
                scheduleNext()
                return
            end
            -- Target bag is now empty! Proceed to equip.
        end

        -- Step 3: Verify candidate is still in place and unlocked, then equip into target.invSlot.
        local curCandID, _, candLocked = ns.Util.ReadContainerSlot(current.candBag, current.candSlot)
        if candLocked then
            current.waitTicks = current.waitTicks + 1
            if current.waitTicks >= MAX_LOCK_WAIT_TICKS then
                failOrRestore("Timed out waiting for the new bag to unlock.")
                return
            end
            scheduleNext()
            return
        end

        if curCandID ~= current.candItemID then
            -- Re-plan from fresh state if the candidate moved unexpectedly (restoring any staged items first).
            if #current.stagedItems > 0 then
                current.phase = "restore_staged"
                current.waitTicks = 0
            else
                current = nil
            end
            scheduleNext()
            return
        end

        local occSlot = findFirstOccupiedSlot(target.bagID)
        if occSlot ~= nil then
            current.triedDirect = true
        end

        if not equipBagIntoInventorySlot(current.candBag, current.candSlot, target.invSlot) then
            failOrRestore("Failed to equip bag into " .. target.label .. ".")
            return
        end

        -- Deposit any swapped-out old bag immediately if the client already completed the swap synchronously.
        local equippedID = readEquippedBagItem(target.invSlot)
        local newNumSlots = readEquippedContainerMeta(target.bagID)
        if not bindConfirmTriggered
            and ((equippedID == current.candItemID and newNumSlots >= current.candSlots)
                or (newNumSlots > current.oldSlots and newNumSlots >= current.candSlots))
        then
            onSwapConfirmed(preferPlayerBags)
            return
        end

        current.phase = "wait_equip"
        current.waitTicks = 0
        scheduleNext()
    end

    step()
    return true
end
