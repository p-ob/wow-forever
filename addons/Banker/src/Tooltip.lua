---@type string, BankerNS
local _, ns = ...

---@class BankerTooltip
local Tooltip = {}
ns.Tooltip = Tooltip

local initialized = false

---@param link any
---@return integer?
local function itemIDFromLink(link)
    if ns.Scanner.IsSecret(link) or type(link) ~= "string" then
        return nil
    end

    local cItem = _G.C_Item
    if type(cItem) == "table" and type(cItem.GetItemInfoInstant) == "function" then
        local itemID = cItem.GetItemInfoInstant(link)
        if not ns.Scanner.IsSecret(itemID) and type(itemID) == "number" and itemID > 0 then
            return itemID
        end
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

---@param tooltip any
---@param data? table
---@return integer?
function Tooltip.ExtractItemID(tooltip, data)
    if type(data) == "table" and not ns.Scanner.IsSecret(data) then
        local id = data.id
        if not ns.Scanner.IsSecret(id) and type(id) == "number" and id > 0 then
            return id
        end
        local fromDataLink = itemIDFromLink(data.hyperlink)
        if fromDataLink then
            return fromDataLink
        end
    end

    if type(tooltip) == "table" and type(tooltip.GetItem) == "function" then
        local ok, _, link = pcall(tooltip.GetItem, tooltip)
        if ok then
            return itemIDFromLink(link)
        end
    end

    return nil
end

local COLOR_ACTIVE_LABEL_R, COLOR_ACTIVE_LABEL_G, COLOR_ACTIVE_LABEL_B = 1.0, 0.82, 0.0
local COLOR_ACTIVE_VALUE_R, COLOR_ACTIVE_VALUE_G, COLOR_ACTIVE_VALUE_B = 1.0, 1.0, 1.0
local COLOR_EMPTY_R, COLOR_EMPTY_G, COLOR_EMPTY_B = 0.6, 0.6, 0.6
local COLOR_GUILD_LABEL_R, COLOR_GUILD_LABEL_G, COLOR_GUILD_LABEL_B = 0.25, 1.0, 0.25

---@param count integer
---@return string
function Tooltip.FormatLine(count)
    if count > 0 then
        return "|cffffd100In Bank:|r " .. tostring(count)
    end
    return "|cff999999In Bank: 0|r"
end

---@param count integer
---@return string
function Tooltip.FormatGuildLine(count)
    return "|cff40ff40In Guild Bank:|r " .. tostring(count)
end

---@param tooltip any
---@param data? table
function Tooltip.OnTooltipItem(tooltip, data)
    if type(tooltip) ~= "table" then
        return
    end
    local hasDoubleLine = type(tooltip.AddDoubleLine) == "function"
    local hasLine = type(tooltip.AddLine) == "function"
    if not hasDoubleLine and not hasLine then
        return
    end

    local itemID = Tooltip.ExtractItemID(tooltip, data)
    if not itemID then
        return
    end

    local count = ns.Scanner.GetBankCount(itemID)
    if hasDoubleLine then
        if count > 0 then
            tooltip:AddDoubleLine(
                "In Bank",
                tostring(count),
                COLOR_ACTIVE_LABEL_R, COLOR_ACTIVE_LABEL_G, COLOR_ACTIVE_LABEL_B,
                COLOR_ACTIVE_VALUE_R, COLOR_ACTIVE_VALUE_G, COLOR_ACTIVE_VALUE_B
            )
        else
            tooltip:AddDoubleLine(
                "In Bank",
                "0",
                COLOR_EMPTY_R, COLOR_EMPTY_G, COLOR_EMPTY_B,
                COLOR_EMPTY_R, COLOR_EMPTY_G, COLOR_EMPTY_B
            )
        end
    else
        tooltip:AddLine(Tooltip.FormatLine(count), 1, 1, 1)
    end

    local guildCount = ns.GuildBankScanner and ns.GuildBankScanner.GetGuildBankCount(itemID) or 0
    if guildCount > 0 then
        if hasDoubleLine then
            tooltip:AddDoubleLine(
                "In Guild Bank",
                tostring(guildCount),
                COLOR_GUILD_LABEL_R, COLOR_GUILD_LABEL_G, COLOR_GUILD_LABEL_B,
                COLOR_ACTIVE_VALUE_R, COLOR_ACTIVE_VALUE_G, COLOR_ACTIVE_VALUE_B
            )
        else
            tooltip:AddLine(Tooltip.FormatGuildLine(guildCount), 1, 1, 1)
        end
    end
end

---@param tooltip any
local function hookLegacyTooltip(tooltip)
    if type(tooltip) ~= "table" or type(tooltip.HookScript) ~= "function" then
        return
    end
    if type(tooltip.HasScript) == "function" and not tooltip:HasScript("OnTooltipSetItem") then
        return
    end
    tooltip:HookScript("OnTooltipSetItem", function(self)
        Tooltip.OnTooltipItem(self, nil)
    end)
end

function Tooltip.Init()
    if initialized then
        return
    end
    initialized = true

    local processor = _G.TooltipDataProcessor
    local enum = _G.Enum
    if type(processor) == "table"
        and type(processor.AddTooltipPostCall) == "function"
        and type(enum) == "table"
        and type(enum.TooltipDataType) == "table"
        and enum.TooltipDataType.Item ~= nil
    then
        processor.AddTooltipPostCall(enum.TooltipDataType.Item, function(tooltip, data)
            Tooltip.OnTooltipItem(tooltip, data)
        end)
        return
    end

    hookLegacyTooltip(_G.GameTooltip)
    hookLegacyTooltip(_G.ItemRefTooltip)
    hookLegacyTooltip(_G.ShoppingTooltip1)
    hookLegacyTooltip(_G.ShoppingTooltip2)
end

---@return boolean
function Tooltip.IsInitialized()
    return initialized
end

function Tooltip.ResetForTest()
    initialized = false
end
