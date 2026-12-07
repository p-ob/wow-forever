---@type string, BankerNS
local _, ns = ...

---@class BankerScanner
local Scanner = {}
ns.Scanner = Scanner

local bankOpen = false
local hasScannedThisSession = false
local liveBankReliable = false

---@param value any
---@return boolean
function Scanner.IsSecret(value)
    local check = _G.issecretvalue
    return check ~= nil and check(value) == true
end

---@return boolean
function Scanner.IsBankOpen()
    return bankOpen
end

---@param open boolean
function Scanner.SetBankOpen(open)
    bankOpen = open == true
end

---@return boolean
function Scanner.HasScannedThisSession()
    return hasScannedThisSession
end

function Scanner.ResetSession()
    bankOpen = false
    hasScannedThisSession = false
    liveBankReliable = false
end

---@param list integer[]
---@param seen table<integer, boolean>
---@param bagID any
local function appendBagID(list, seen, bagID)
    if type(bagID) == "number" and not Scanner.IsSecret(bagID) and not seen[bagID] then
        seen[bagID] = true
        list[#list + 1] = bagID
    end
end

---@return integer[]
function Scanner.GetCharacterBankBagIDs()
    local bagIDs = {}
    local seen = {}

    local cBank = _G.C_Bank
    local enum = _G.Enum
    if type(cBank) == "table" and type(cBank.FetchPurchasedBankTabIDs) == "function"
        and type(enum) == "table" and type(enum.BankType) == "table"
        and enum.BankType.Character ~= nil
    then
        local ok, tabIDs = pcall(cBank.FetchPurchasedBankTabIDs, enum.BankType.Character)
        if ok and type(tabIDs) == "table" then
            for i = 1, #tabIDs do
                appendBagID(bagIDs, seen, tabIDs[i])
            end
        end
    end

    if #bagIDs == 0 and type(enum) == "table" and type(enum.BagIndex) == "table" then
        local bagIndex = enum.BagIndex
        appendBagID(bagIDs, seen, bagIndex.Bank)
        appendBagID(bagIDs, seen, bagIndex.Characterbanktab)
        for tab = 1, 9 do
            appendBagID(bagIDs, seen, bagIndex["CharacterBankTab_" .. tab])
        end
    end

    return bagIDs
end

---@return boolean
function Scanner.ScanBank()
    if not bankOpen then
        return false
    end

    local cContainer = _G.C_Container
    if type(cContainer) ~= "table"
        or type(cContainer.GetContainerNumSlots) ~= "function"
        or type(cContainer.GetContainerItemInfo) ~= "function"
    then
        return false
    end

    local bagIDs = Scanner.GetCharacterBankBagIDs()
    local counts = {}
    local foundSlots = false

    for i = 1, #bagIDs do
        local bagID = bagIDs[i]
        local numSlots = cContainer.GetContainerNumSlots(bagID)
        if not Scanner.IsSecret(numSlots) and type(numSlots) == "number" and numSlots > 0 then
            foundSlots = true
            for slot = 1, numSlots do
                local info = cContainer.GetContainerItemInfo(bagID, slot)
                if type(info) == "table" and not Scanner.IsSecret(info) then
                    local itemID = info.itemID
                    local stackCount = info.stackCount
                    if not Scanner.IsSecret(itemID) and type(itemID) == "number" and itemID > 0 then
                        local qty = 1
                        if not Scanner.IsSecret(stackCount) and type(stackCount) == "number" and stackCount > 0 then
                            qty = stackCount
                        end
                        counts[itemID] = (counts[itemID] or 0) + qty
                    end
                end
            end
        end
    end

    if not foundSlots then
        return false
    end

    ns.Store.SetBankItems(counts)
    hasScannedThisSession = true
    return true
end

---@param itemID integer
---@return integer?
function Scanner.GetLiveBankCount(itemID)
    if Scanner.IsSecret(itemID) or type(itemID) ~= "number" or itemID <= 0 then
        return nil
    end

    local cItem = _G.C_Item
    if type(cItem) ~= "table" or type(cItem.GetItemCount) ~= "function" then
        return nil
    end

    ---@type fun(itemInfo: number, includeBank?: boolean, includeUses?: boolean, includeReagentBank?: boolean, includeAccountBank?: boolean): number
    local getItemCount = cItem.GetItemCount

    -- Current character only: include character bank & reagent bank, exclude account/warbank.
    local totalWithBank = getItemCount(itemID, true, false, true, false)
    local bagsOnly = getItemCount(itemID, false, false, false, false)

    if Scanner.IsSecret(totalWithBank) or Scanner.IsSecret(bagsOnly) then
        return nil
    end
    if type(totalWithBank) ~= "number" or type(bagsOnly) ~= "number" then
        return nil
    end

    local diff = totalWithBank - bagsOnly
    if diff < 0 then
        diff = 0
    end
    return diff
end

---@return boolean
function Scanner.RefreshFromLiveCounts()
    local cachedIDs = ns.Store.GetCachedItemIDs()
    if #cachedIDs == 0 then
        return false
    end

    local liveCounts = {}
    local anyPositive = false
    for i = 1, #cachedIDs do
        local itemID = cachedIDs[i]
        local liveCount = Scanner.GetLiveBankCount(itemID)
        if liveCount ~= nil then
            liveCounts[itemID] = liveCount
            if liveCount > 0 then
                anyPositive = true
            end
        end
    end

    -- Only overwrite cached zeros when we have evidence the client has populated
    -- live bank data on login (avoid wiping cache if the client delays bank sync).
    if not anyPositive then
        return false
    end

    liveBankReliable = true
    for itemID, liveCount in pairs(liveCounts) do
        ns.Store.SetItemCount(itemID, liveCount)
    end
    return true
end

---@param itemID integer
---@return integer
function Scanner.GetBankCount(itemID)
    if Scanner.IsSecret(itemID) or type(itemID) ~= "number" or itemID <= 0 then
        return 0
    end

    local liveCount = Scanner.GetLiveBankCount(itemID)
    if liveCount ~= nil then
        if liveCount > 0 then
            liveBankReliable = true
            if ns.Store.GetCachedCount(itemID) ~= liveCount then
                ns.Store.SetItemCount(itemID, liveCount)
            end
            return liveCount
        end

        if bankOpen or hasScannedThisSession or liveBankReliable then
            if ns.Store.GetCachedCount(itemID) ~= 0 then
                ns.Store.SetItemCount(itemID, 0)
            end
            return 0
        end
    end

    return ns.Store.GetCachedCount(itemID)
end
