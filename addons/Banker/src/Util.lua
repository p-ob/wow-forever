---@type string, BankerNS
local _, ns = ...

---@class BankerUtil
local Util = {}
ns.Util = Util

local Safe = POBCore.Safe

---@type table<integer, integer>
local maxStackCache = {}

---@param value any
---@return boolean
function Util.IsSecret(value)
    return Safe.IsSecret(value)
end

---@param list integer[]
---@param seen table<integer, boolean>
---@param bagID any
function Util.AppendBagID(list, seen, bagID)
    if type(bagID) == "number" and not Util.IsSecret(bagID) and not seen[bagID] then
        seen[bagID] = true
        list[#list + 1] = bagID
    end
end

---@param link any
---@return integer?
function Util.ExtractItemIDFromLink(link)
    if Util.IsSecret(link) or type(link) ~= "string" or link == "" then
        return nil
    end

    local cItem = _G.C_Item
    local itemID = Safe.TryNumber(type(cItem) == "table" and cItem.GetItemInfoInstant or nil, link)
    if itemID and itemID > 0 then
        return itemID
    end

    local matched = string.match(link, "item:(%d+)")
    if matched then
        local parsed = tonumber(matched)
        if type(parsed) == "number" and parsed > 0 then
            return parsed
        end
    end

    return nil
end

---@param bagID integer
---@param slot integer
---@return integer? itemID, integer stackCount, boolean isLocked, string? itemName, string? hyperlink, boolean isEmpty
function Util.ReadContainerSlot(bagID, slot)
    local cContainer = _G.C_Container
    if type(cContainer) ~= "table" or type(cContainer.GetContainerItemInfo) ~= "function" then
        return nil, 0, false, nil, nil, false
    end

    local info = cContainer.GetContainerItemInfo(bagID, slot)
    if info == nil then
        return nil, 0, false, nil, nil, true
    end
    if type(info) ~= "table" or Util.IsSecret(info) then
        return nil, 0, false, nil, nil, false
    end

    local itemID = info.itemID
    if Util.IsSecret(itemID) or type(itemID) ~= "number" or itemID <= 0 then
        return nil, 0, false, nil, nil, false
    end

    local qty = 1
    local stackCount = info.stackCount
    if not Util.IsSecret(stackCount) and type(stackCount) == "number" and stackCount > 0 then
        qty = stackCount
    end

    local isLocked = Util.IsSecret(info.isLocked) or info.isLocked == true

    local itemName = nil
    if not Util.IsSecret(info.itemName) and type(info.itemName) == "string" and info.itemName ~= "" then
        itemName = info.itemName
    end

    local hyperlink = nil
    if not Util.IsSecret(info.hyperlink) and type(info.hyperlink) == "string" and info.hyperlink ~= "" then
        hyperlink = info.hyperlink
    end

    return itemID, qty, isLocked, itemName, hyperlink, false
end

---@param itemID integer
---@return integer?
function Util.GetMaxStackSize(itemID)
    if Util.IsSecret(itemID) or type(itemID) ~= "number" or itemID <= 0 then
        return nil
    end

    local cached = maxStackCache[itemID]
    if cached ~= nil then
        return cached
    end

    local cItem = _G.C_Item
    local maxStack = Safe.TryNumber(type(cItem) == "table" and cItem.GetItemMaxStackSizeByID or nil, itemID)
    if maxStack and maxStack > 0 then
        maxStackCache[itemID] = maxStack
        return maxStack
    end

    return nil
end

---@param count integer
---@param singular string
---@param plural? string
---@return string
function Util.Pluralize(count, singular, plural)
    if count == 1 then
        return singular
    end
    return plural or (singular .. "s")
end

---@param message string
function Util.PrintMessage(message)
    local chatFrame = _G.DEFAULT_CHAT_FRAME
    if type(chatFrame) == "table" and type(chatFrame.AddMessage) == "function" then
        chatFrame:AddMessage("|cffffd100Banker:|r " .. message)
    elseif type(_G.print) == "function" then
        _G.print("Banker: " .. message)
    end
end

function Util.ResetCache()
    maxStackCache = {}
end
