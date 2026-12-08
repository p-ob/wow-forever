---@type string, BankerNS
local _, ns = ...

---@class BankerDepositor
local Depositor = {}
ns.Depositor = Depositor

local DEPOSIT_STEP_DELAY = 0.06
local activeRunId = 0
local isDepositing = false

---@param list integer[]
---@param seen table<integer, boolean>
---@param bagID any
local function appendBagID(list, seen, bagID)
    if type(bagID) == "number" and not ns.Scanner.IsSecret(bagID) and not seen[bagID] then
        seen[bagID] = true
        list[#list + 1] = bagID
    end
end

---@return integer[]
function Depositor.GetPlayerBagIDs()
    local bagIDs = {}
    local seen = {}

    local enum = _G.Enum
    if type(enum) == "table" and type(enum.BagIndex) == "table" then
        local bagIndex = enum.BagIndex
        appendBagID(bagIDs, seen, bagIndex.Backpack)
        appendBagID(bagIDs, seen, bagIndex.Bag_1)
        appendBagID(bagIDs, seen, bagIndex.Bag_2)
        appendBagID(bagIDs, seen, bagIndex.Bag_3)
        appendBagID(bagIDs, seen, bagIndex.Bag_4)
        appendBagID(bagIDs, seen, bagIndex.ReagentBag)
    end

    if #bagIDs == 0 then
        for bagID = 0, 5 do
            appendBagID(bagIDs, seen, bagID)
        end
    end

    return bagIDs
end

---@param itemID integer
---@return integer?
local function getMaxStackSize(itemID)
    local cItem = _G.C_Item
    if type(cItem) == "table" and type(cItem.GetItemMaxStackSizeByID) == "function" then
        ---@type fun(itemInfo: number): number?
        local fn = cItem.GetItemMaxStackSizeByID
        local maxStack = fn(itemID)
        if not ns.Scanner.IsSecret(maxStack) and type(maxStack) == "number" and maxStack > 0 then
            return maxStack
        end
    end
    return nil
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
        if not ns.Scanner.IsSecret(numSlots) and type(numSlots) == "number" and numSlots > 0 then
            for slot = 1, numSlots do
                local info = cContainer.GetContainerItemInfo(bagID, slot)
                if info == nil then
                    freeSlots = freeSlots + 1
                elseif type(info) == "table" and not ns.Scanner.IsSecret(info) then
                    local itemID = info.itemID
                    local stackCount = info.stackCount
                    if not ns.Scanner.IsSecret(itemID) and type(itemID) == "number" and itemID > 0 then
                        local qty = 1
                        if not ns.Scanner.IsSecret(stackCount) and type(stackCount) == "number" and stackCount > 0 then
                            qty = stackCount
                        end
                        bankCounts[itemID] = (bankCounts[itemID] or 0) + qty

                        local maxStack = getMaxStackSize(itemID)
                        if maxStack == nil then
                            unknownMaxStack[itemID] = true
                        elseif maxStack > qty then
                            partialRoom[itemID] = (partialRoom[itemID] or 0) + (maxStack - qty)
                        end
                    end
                end
            end
        end
    end

    return bankCounts, freeSlots, partialRoom, unknownMaxStack
end

---@return BankerDepositEntry[]
function Depositor.FindMatchingBagSlots()
    if not ns.Scanner.IsBankOpen() then
        return {}
    end

    local cContainer = _G.C_Container
    if type(cContainer) ~= "table"
        or type(cContainer.GetContainerNumSlots) ~= "function"
        or type(cContainer.GetContainerItemInfo) ~= "function"
    then
        return {}
    end

    local bankCounts = inspectBankState()
    local matches = {}
    local bagIDs = Depositor.GetPlayerBagIDs()

    for i = 1, #bagIDs do
        local bagID = bagIDs[i]
        local numSlots = cContainer.GetContainerNumSlots(bagID)
        if not ns.Scanner.IsSecret(numSlots) and type(numSlots) == "number" and numSlots > 0 then
            for slot = 1, numSlots do
                local info = cContainer.GetContainerItemInfo(bagID, slot)
                if type(info) == "table" and not ns.Scanner.IsSecret(info) then
                    local itemID = info.itemID
                    local isLocked = info.isLocked
                    if not ns.Scanner.IsSecret(itemID)
                        and type(itemID) == "number"
                        and itemID > 0
                        and not ns.Scanner.IsSecret(isLocked)
                        and not isLocked
                        and (bankCounts[itemID] or 0) > 0
                    then
                        local qty = 1
                        local stackCount = info.stackCount
                        if not ns.Scanner.IsSecret(stackCount) and type(stackCount) == "number" and stackCount > 0 then
                            qty = stackCount
                        end

                        local itemName = nil
                        if not ns.Scanner.IsSecret(info.itemName) and type(info.itemName) == "string" and info.itemName ~= "" then
                            itemName = info.itemName
                        end

                        local hyperlink = nil
                        if not ns.Scanner.IsSecret(info.hyperlink) and type(info.hyperlink) == "string" and info.hyperlink ~= "" then
                            hyperlink = info.hyperlink
                        end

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
    end

    return matches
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

---@param message string
local function printMessage(message)
    local chatFrame = _G.DEFAULT_CHAT_FRAME
    if type(chatFrame) == "table" and type(chatFrame.AddMessage) == "function" then
        chatFrame:AddMessage("|cffffd100Banker:|r " .. message)
    elseif type(_G.print) == "function" then
        _G.print("Banker: " .. message)
    end
end

---@param depositedStacks integer
---@param depositedItems integer
---@param skippedFull integer
local function reportResult(depositedStacks, depositedItems, skippedFull)
    if depositedStacks == 0 then
        if skippedFull > 0 then
            printMessage("Your bank is full; no matching items could be deposited.")
        else
            printMessage("No matching items found in your bags.")
        end
        return
    end

    local stackWord = depositedStacks == 1 and "stack" or "stacks"
    local itemWord = depositedItems == 1 and "item" or "items"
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
    printMessage(msg)
end

---@param bankType any
---@param bagID integer
---@param slot integer
---@return boolean
local function moveSlotToBank(bagID, slot, bankType)
    local cContainer = _G.C_Container
    if type(cContainer) ~= "table" or type(cContainer.UseContainerItem) ~= "function" then
        return false
    end

    local ok = pcall(cContainer.UseContainerItem, bagID, slot, nil, bankType, false)
    return ok == true
end

---@param onComplete? fun(depositedStacks: integer, depositedItems: integer, skippedFull: integer)
---@return boolean started
function Depositor.DepositMatching(onComplete)
    if isDepositing then
        return false
    end
    if not ns.Scanner.IsBankOpen() then
        printMessage("Open your bank first to deposit matching items.")
        return false
    end

    local queue = Depositor.FindMatchingBagSlots()
    if #queue == 0 then
        reportResult(0, 0, 0)
        if type(onComplete) == "function" then
            onComplete(0, 0, 0)
        end
        return false
    end

    local enum = _G.Enum
    local characterBankType = type(enum) == "table" and type(enum.BankType) == "table" and enum.BankType.Character or nil

    activeRunId = activeRunId + 1
    local runId = activeRunId
    isDepositing = true

    if ns.BankButton and type(ns.BankButton.Refresh) == "function" then
        ns.BankButton.Refresh()
    end

    local index = 1
    local depositedStacks = 0
    local depositedItems = 0
    local skippedFull = 0

    local function finish()
        if runId ~= activeRunId then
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

    local function scheduleNext(fn)
        local cTimer = _G.C_Timer
        if type(cTimer) == "table" and type(cTimer.After) == "function" then
            cTimer.After(DEPOSIT_STEP_DELAY, fn)
        else
            fn()
        end
    end

    local function step()
        if runId ~= activeRunId or not ns.Scanner.IsBankOpen() then
            isDepositing = false
            if ns.BankButton and type(ns.BankButton.Refresh) == "function" then
                ns.BankButton.Refresh()
            end
            return
        end

        if index > #queue then
            finish()
            return
        end

        local entry = queue[index]
        index = index + 1

        local cContainer = _G.C_Container
        local currentInfo = type(cContainer) == "table"
            and type(cContainer.GetContainerItemInfo) == "function"
            and cContainer.GetContainerItemInfo(entry.bagID, entry.slot)
            or nil

        if type(currentInfo) == "table"
            and not ns.Scanner.IsSecret(currentInfo)
            and not ns.Scanner.IsSecret(currentInfo.itemID)
            and currentInfo.itemID == entry.itemID
            and not ns.Scanner.IsSecret(currentInfo.isLocked)
            and not currentInfo.isLocked
        then
            local _, freeSlots, partialRoom, unknownMaxStack = inspectBankState()
            local canFit = freeSlots > 0
                or (partialRoom[entry.itemID] or 0) > 0
                or unknownMaxStack[entry.itemID] == true
            if canFit then
                if moveSlotToBank(entry.bagID, entry.slot, characterBankType) then
                    depositedStacks = depositedStacks + 1
                    local qty = entry.stackCount
                    if not ns.Scanner.IsSecret(currentInfo.stackCount)
                        and type(currentInfo.stackCount) == "number"
                        and currentInfo.stackCount > 0
                    then
                        qty = currentInfo.stackCount
                    end
                    depositedItems = depositedItems + qty
                end
            else
                skippedFull = skippedFull + 1
            end
        end

        if index <= #queue then
            scheduleNext(step)
        else
            finish()
        end
    end

    step()
    return true
end

function Depositor.RegisterSlashCommand()
    _G["SLASH_BANKER1"] = "/banker"
    local slashCmdList = _G.SlashCmdList
    if type(slashCmdList) == "table" then
        slashCmdList["BANKER"] = function(msg)
            local cmd = type(msg) == "string" and string.lower(string.match(msg, "^%s*(.-)%s*$") or "") or ""
            if cmd == "" or cmd == "deposit" then
                Depositor.DepositMatching()
            elseif cmd == "help" then
                printMessage("Commands: /banker deposit — deposit bag items that already exist in your bank.")
            else
                printMessage("Unknown command. Use /banker deposit or /banker help.")
            end
        end
    end
end
