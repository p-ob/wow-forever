---@type string, BankerNS
local _, ns = ...

---@class BankerDepositor
local Depositor = {}
ns.Depositor = Depositor

local Safe = POBCore.Safe

local DEPOSIT_STEP_DELAY = 0.06
local MAX_LOCK_WAIT_TICKS = 10
local activeRunId = 0
local isDepositing = false

---@return integer[]
function Depositor.GetPlayerBagIDs()
    local bagIDs = {}
    local seen = {}

    local enum = _G.Enum
    if type(enum) == "table" and type(enum.BagIndex) == "table" then
        local bagIndex = enum.BagIndex
        ns.Util.AppendBagID(bagIDs, seen, bagIndex.Backpack)
        ns.Util.AppendBagID(bagIDs, seen, bagIndex.Bag_1)
        ns.Util.AppendBagID(bagIDs, seen, bagIndex.Bag_2)
        ns.Util.AppendBagID(bagIDs, seen, bagIndex.Bag_3)
        ns.Util.AppendBagID(bagIDs, seen, bagIndex.Bag_4)
        ns.Util.AppendBagID(bagIDs, seen, bagIndex.ReagentBag)
    end

    if #bagIDs == 0 then
        for bagID = 0, 5 do
            ns.Util.AppendBagID(bagIDs, seen, bagID)
        end
    end

    return bagIDs
end

---@return any
local function getCharacterBankType()
    local enum = _G.Enum
    return type(enum) == "table" and type(enum.BankType) == "table" and enum.BankType.Character or nil
end

---@param bagID integer
---@param slot integer
---@param bankType any
---@return boolean
local function isItemAllowedInBank(bagID, slot, bankType)
    if bankType == nil then
        return true
    end
    local cBank = _G.C_Bank
    if type(cBank) ~= "table" or type(cBank.IsItemAllowedInBankType) ~= "function" then
        return true
    end

    local itemLocation = _G.ItemLocation
    if type(itemLocation) ~= "table" or type(itemLocation.CreateFromBagAndSlot) ~= "function" then
        return true
    end
    local loc = itemLocation:CreateFromBagAndSlot(bagID, slot)
    if loc == nil then
        return true
    end

    local ok, allowed = Safe.TryCall(cBank.IsItemAllowedInBankType, bankType, loc)
    if not ok then
        return true
    end
    return allowed == true
end

---@return table<integer, integer> bankCounts, integer freeSlots, table<integer, integer> partialRoom, table<integer, boolean> unknownMaxStack
local function inspectBankState()
    local bankCounts = {}
    local freeSlots = 0
    local partialRoom = {}
    local unknownMaxStack = {}

    local cContainer = _G.C_Container
    if type(cContainer) ~= "table"
        or type(cContainer.GetContainerNumSlots) ~= "function"
        or type(cContainer.GetContainerItemInfo) ~= "function"
    then
        return bankCounts, freeSlots, partialRoom, unknownMaxStack
    end

    local bagIDs = ns.Scanner.GetCharacterBankBagIDs()
    for i = 1, #bagIDs do
        local bagID = bagIDs[i]
        local numSlots = cContainer.GetContainerNumSlots(bagID)
        if not ns.Util.IsSecret(numSlots) and type(numSlots) == "number" and numSlots > 0 then
            for slot = 1, numSlots do
                local itemID, qty, _, _, _, isEmpty = ns.Util.ReadContainerSlot(bagID, slot)
                if isEmpty then
                    freeSlots = freeSlots + 1
                elseif itemID then
                    bankCounts[itemID] = (bankCounts[itemID] or 0) + qty

                    local maxStack = ns.Util.GetMaxStackSize(itemID)
                    if maxStack == nil then
                        unknownMaxStack[itemID] = true
                    elseif maxStack > qty then
                        partialRoom[itemID] = (partialRoom[itemID] or 0) + (maxStack - qty)
                    end
                end
            end
        end
    end

    return bankCounts, freeSlots, partialRoom, unknownMaxStack
end

---@param bankCounts table<integer, integer>
---@return BankerDepositEntry[]
local function findMatchingBagSlotsWithCounts(bankCounts)
    local cContainer = _G.C_Container
    if type(cContainer) ~= "table"
        or type(cContainer.GetContainerNumSlots) ~= "function"
        or type(cContainer.GetContainerItemInfo) ~= "function"
    then
        return {}
    end

    local bankType = getCharacterBankType()
    local matches = {}
    local bagIDs = Depositor.GetPlayerBagIDs()

    for i = 1, #bagIDs do
        local bagID = bagIDs[i]
        local numSlots = cContainer.GetContainerNumSlots(bagID)
        if not ns.Util.IsSecret(numSlots) and type(numSlots) == "number" and numSlots > 0 then
            for slot = 1, numSlots do
                local itemID, qty, isLocked, itemName, hyperlink = ns.Util.ReadContainerSlot(bagID, slot)
                if itemID
                    and not isLocked
                    and (bankCounts[itemID] or 0) > 0
                    and isItemAllowedInBank(bagID, slot, bankType)
                then
                    matches[#matches + 1] = {
                        bagID = bagID,
                        slot = slot,
                        itemID = itemID,
                        stackCount = qty,
                        itemName = itemName,
                        hyperlink = hyperlink,
                    }
                end
            end
        end
    end

    return matches
end

---@return BankerDepositEntry[]
function Depositor.FindMatchingBagSlots()
    if not ns.Scanner.IsBankOpen() then
        return {}
    end

    local bankCounts = inspectBankState()
    return findMatchingBagSlotsWithCounts(bankCounts)
end

---@return BankerDepositEntry[] readyEntries, integer skippedFullCount
function Depositor.GetDepositPreview()
    if not ns.Scanner.IsBankOpen() then
        return {}, 0
    end

    local bankCounts, freeSlots, partialRoom, unknownMaxStack = inspectBankState()
    local matches = findMatchingBagSlotsWithCounts(bankCounts)
    if #matches == 0 then
        return {}, 0
    end

    local remainingFree = freeSlots
    local remainingPartial = {}
    for itemID, room in pairs(partialRoom) do
        remainingPartial[itemID] = room
    end

    local ready = {}
    local skippedFull = 0

    for i = 1, #matches do
        local entry = matches[i]
        local itemID = entry.itemID
        local qty = entry.stackCount

        local partialAvail = remainingPartial[itemID] or 0
        local fromPartial = qty
        if fromPartial > partialAvail then
            fromPartial = partialAvail
        end
        remainingPartial[itemID] = partialAvail - fromPartial

        local leftover = qty - fromPartial
        local depositable = fromPartial

        if leftover > 0 then
            if remainingFree > 0 then
                remainingFree = remainingFree - 1
                depositable = qty
                local maxStack = ns.Util.GetMaxStackSize(itemID)
                if maxStack and maxStack > leftover then
                    remainingPartial[itemID] = (remainingPartial[itemID] or 0) + (maxStack - leftover)
                end
            elseif unknownMaxStack[itemID] then
                depositable = qty
            end
        end

        if depositable > 0 then
            ready[#ready + 1] = {
                bagID = entry.bagID,
                slot = entry.slot,
                itemID = entry.itemID,
                stackCount = depositable,
                itemName = entry.itemName,
                hyperlink = entry.hyperlink,
            }
        end
        if depositable < qty then
            skippedFull = skippedFull + 1
        end
    end

    return ready, skippedFull
end

---@return boolean
function Depositor.IsDepositing()
    return isDepositing
end

function Depositor.Cancel()
    activeRunId = activeRunId + 1
    if isDepositing then
        isDepositing = false
        if ns.BankButton and type(ns.BankButton.Refresh) == "function" then
            ns.BankButton.Refresh()
        end
    end
end

---@param depositedStacks integer
---@param depositedItems integer
---@param skippedFull integer
local function reportResult(depositedStacks, depositedItems, skippedFull)
    if depositedStacks == 0 then
        if skippedFull > 0 then
            ns.Util.PrintMessage("Your bank is full; no matching items could be deposited.")
        else
            ns.Util.PrintMessage("No matching items found in your bags.")
        end
        return
    end

    local stackWord = ns.Util.Pluralize(depositedStacks, "stack")
    local itemWord = ns.Util.Pluralize(depositedItems, "item")
    local msg = string.format(
        "Deposited %d %s (%d %s) into your bank.",
        depositedItems,
        itemWord,
        depositedStacks,
        stackWord
    )
    if skippedFull > 0 then
        msg = msg .. " Bank is full for remaining items."
    end
    ns.Util.PrintMessage(msg)
end

---@param bagID integer
---@param slot integer
---@param bankType any
---@return boolean
local function moveSlotToBank(bagID, slot, bankType)
    local cContainer = _G.C_Container
    local ok = Safe.TryCall(
        type(cContainer) == "table" and cContainer.UseContainerItem or nil,
        bagID, slot, nil, bankType, false
    )
    return ok
end

---@return boolean
local function hasAsyncTimer()
    local cTimer = _G.C_Timer
    return type(cTimer) == "table" and type(cTimer.After) == "function"
end

---@param onComplete? fun(depositedStacks: integer, depositedItems: integer, skippedFull: integer)
---@return boolean started
function Depositor.DepositMatching(onComplete)
    if isDepositing then
        return false
    end
    if ns.BagUpgrader and ns.BagUpgrader.IsUpgrading() then
        ns.Util.PrintMessage("Wait for bag upgrades to finish before depositing matching items.")
        return false
    end
    if not ns.Scanner.IsBankOpen() then
        ns.Util.PrintMessage("Open your bank first to deposit matching items.")
        return false
    end

    local bankCounts, freeSlots, partialRoom, unknownMaxStack = inspectBankState()
    local queue = findMatchingBagSlotsWithCounts(bankCounts)
    if #queue == 0 then
        reportResult(0, 0, 0)
        if type(onComplete) == "function" then
            onComplete(0, 0, 0)
        end
        return false
    end

    local characterBankType = getCharacterBankType()

    activeRunId = activeRunId + 1
    local runId = activeRunId
    isDepositing = true

    if ns.BankButton and type(ns.BankButton.Refresh) == "function" then
        ns.BankButton.Refresh()
    end

    local remainingFree = freeSlots
    local remainingPartial = {}
    for itemID, room in pairs(partialRoom) do
        remainingPartial[itemID] = room
    end
    local remainingUnknown = unknownMaxStack

    local index = 1
    local depositedStacks = 0
    local depositedItems = 0
    local skippedFull = 0
    ---@type { bagID: integer, slot: integer, itemID: integer, beforeQty: integer, waitedTicks: integer }?
    local pendingMove = nil

    local function syncBankCapacity()
        local _, nextFree, nextPartial, nextUnknown = inspectBankState()
        remainingFree = nextFree
        remainingPartial = nextPartial
        remainingUnknown = nextUnknown
    end

    local function consumeCapacity(itemID, movedQty)
        if remainingUnknown[itemID] then
            syncBankCapacity()
            return
        end

        local partialAvail = remainingPartial[itemID] or 0
        local fromPartial = movedQty
        if fromPartial > partialAvail then
            fromPartial = partialAvail
        end
        remainingPartial[itemID] = partialAvail - fromPartial

        local leftover = movedQty - fromPartial
        if leftover > 0 and remainingFree > 0 then
            remainingFree = remainingFree - 1
            local maxStack = ns.Util.GetMaxStackSize(itemID)
            if maxStack and maxStack > leftover then
                remainingPartial[itemID] = (remainingPartial[itemID] or 0) + (maxStack - leftover)
            end
        end
    end

    ---@return boolean stillPending
    local function confirmPendingMove()
        if not pendingMove then
            return false
        end
        local move = pendingMove

        local afterItemID, afterQty, afterLocked = ns.Util.ReadContainerSlot(move.bagID, move.slot)
        if afterItemID == move.itemID
            and afterLocked
            and hasAsyncTimer()
            and move.waitedTicks < MAX_LOCK_WAIT_TICKS
        then
            move.waitedTicks = move.waitedTicks + 1
            return true
        end

        pendingMove = nil

        local movedQty = 0
        if afterItemID == nil or afterItemID ~= move.itemID then
            movedQty = move.beforeQty
        elseif afterQty < move.beforeQty then
            movedQty = move.beforeQty - afterQty
        end

        if movedQty > 0 then
            depositedStacks = depositedStacks + 1
            depositedItems = depositedItems + movedQty
            consumeCapacity(move.itemID, movedQty)
        end
        if movedQty < move.beforeQty then
            syncBankCapacity()
            local canStillFit = remainingFree > 0
                or (remainingPartial[move.itemID] or 0) > 0
                or remainingUnknown[move.itemID] == true
            if not canStillFit then
                skippedFull = skippedFull + 1
            end
        end

        return false
    end

    local function scheduleNext(fn)
        local cTimer = _G.C_Timer
        if not Safe.TryCall(type(cTimer) == "table" and cTimer.After or nil, DEPOSIT_STEP_DELAY, fn) then
            fn()
        end
    end

    local function finish()
        if runId ~= activeRunId then
            return
        end
        if confirmPendingMove() then
            scheduleNext(finish)
            return
        end
        isDepositing = false
        if ns.Scanner.IsBankOpen() then
            ns.Scanner.ScanBank()
        end
        if ns.BankButton and type(ns.BankButton.Refresh) == "function" then
            ns.BankButton.Refresh()
        end
        reportResult(depositedStacks, depositedItems, skippedFull)
        if type(onComplete) == "function" then
            onComplete(depositedStacks, depositedItems, skippedFull)
        end
    end

    local function step()
        if runId ~= activeRunId then
            return
        end
        if not ns.Scanner.IsBankOpen() then
            isDepositing = false
            if ns.BankButton and type(ns.BankButton.Refresh) == "function" then
                ns.BankButton.Refresh()
            end
            return
        end

        if confirmPendingMove() then
            scheduleNext(step)
            return
        end

        if index > #queue then
            finish()
            return
        end

        local entry = queue[index]
        index = index + 1

        local currentItemID, currentQty, currentLocked = ns.Util.ReadContainerSlot(entry.bagID, entry.slot)
        local movedThisTick = false

        if currentItemID == entry.itemID and not currentLocked and currentQty > 0 then
            local canFit = remainingFree > 0
                or (remainingPartial[entry.itemID] or 0) > 0
                or remainingUnknown[entry.itemID] == true
            if not canFit then
                syncBankCapacity()
                canFit = remainingFree > 0
                    or (remainingPartial[entry.itemID] or 0) > 0
                    or remainingUnknown[entry.itemID] == true
            end
            if canFit then
                if moveSlotToBank(entry.bagID, entry.slot, characterBankType) then
                    pendingMove = {
                        bagID = entry.bagID,
                        slot = entry.slot,
                        itemID = entry.itemID,
                        beforeQty = currentQty,
                        waitedTicks = 0,
                    }
                    movedThisTick = true
                end
            else
                skippedFull = skippedFull + 1
            end
        end

        if index <= #queue then
            scheduleNext(step)
        elseif movedThisTick then
            scheduleNext(finish)
        else
            finish()
        end
    end

    step()
    return true
end

function Depositor.RegisterSlashCommand()
    ns.Commands.Register()
end
