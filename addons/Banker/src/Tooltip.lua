---@type string, BankerNS
local _, ns = ...

---@class BankerTooltip
local Tooltip = {}
ns.Tooltip = Tooltip

local Safe = POBCore.Safe

local initialized = false

---@param tooltip any
---@param data? table
---@return integer?
function Tooltip.ExtractItemID(tooltip, data)
    if type(data) == "table" and not ns.Util.IsSecret(data) then
        local id = data.id
        if not ns.Util.IsSecret(id) and type(id) == "number" and id > 0 then
            return id
        end
        local fromDataLink = ns.Util.ExtractItemIDFromLink(data.hyperlink)
        if fromDataLink then
            return fromDataLink
        end
    end

    if type(tooltip) == "table" and type(tooltip.GetItem) == "function" then
        local ok, _, link = Safe.TryCall(tooltip.GetItem, tooltip)
        if ok then
            return ns.Util.ExtractItemIDFromLink(link)
        end
    end

    return nil
end

local COLOR_ACTIVE_LABEL_R, COLOR_ACTIVE_LABEL_G, COLOR_ACTIVE_LABEL_B = 1.0, 0.82, 0.0
local COLOR_ACTIVE_VALUE_R, COLOR_ACTIVE_VALUE_G, COLOR_ACTIVE_VALUE_B = 1.0, 1.0, 1.0
local COLOR_EMPTY_R, COLOR_EMPTY_G, COLOR_EMPTY_B = 0.6, 0.6, 0.6
local COLOR_ALT_LABEL_R, COLOR_ALT_LABEL_G, COLOR_ALT_LABEL_B = 0.45, 0.80, 1.0
local COLOR_GUILD_LABEL_R, COLOR_GUILD_LABEL_G, COLOR_GUILD_LABEL_B = 0.25, 1.0, 0.25

local MAX_INLINE_ALTS = 3

---@param name string
---@param classFile? string
---@return string
local function formatClassColoredName(name, classFile)
    if type(classFile) ~= "string" or classFile == "" then
        return name
    end

    local cClassColor = _G.C_ClassColor
    if type(cClassColor) == "table" and type(cClassColor.GetClassColor) == "function" then
        local ok, colorObj = Safe.TryCall(cClassColor.GetClassColor, classFile)
        if ok and type(colorObj) == "table" and type(colorObj.GenerateHexColor) == "function" then
            local okHex, hex = Safe.TryCall(colorObj.GenerateHexColor, colorObj)
            if okHex and not Safe.IsSecret(hex) and type(hex) == "string" and #hex == 8 then
                return "|c" .. hex .. name .. "|r"
            end
        end
    end

    local raidColors = _G.RAID_CLASS_COLORS
    local entry = type(raidColors) == "table" and raidColors[classFile] or nil
    if type(entry) == "table" then
        if type(entry.colorStr) == "string" and #entry.colorStr == 8 then
            return "|c" .. entry.colorStr .. name .. "|r"
        end
        if type(entry.r) == "number" and type(entry.g) == "number" and type(entry.b) == "number" then
            local r = math.floor(math.max(0, math.min(1, entry.r)) * 255 + 0.5)
            local g = math.floor(math.max(0, math.min(1, entry.g)) * 255 + 0.5)
            local b = math.floor(math.max(0, math.min(1, entry.b)) * 255 + 0.5)
            return string.format("|cff%02x%02x%02x%s|r", r, g, b, name)
        end
    end

    return name
end

---@param count integer
---@return string
function Tooltip.FormatLine(count)
    if count > 0 then
        return "|cffffd100In Bank:|r " .. tostring(count)
    end
    return "|cff999999In Bank: 0|r"
end

---@param entries BankerAltCountEntry[]
---@param total integer
---@return string
function Tooltip.FormatAltSummary(entries, total)
    if type(entries) ~= "table" or #entries == 0 or type(total) ~= "number" or total <= 0 then
        return "0"
    end

    if #entries == 1 then
        local only = entries[1]
        return tostring(total) .. " (" .. formatClassColoredName(only.name, only.class) .. ")"
    end

    local parts = {}
    local limit = math.min(#entries, MAX_INLINE_ALTS)
    for i = 1, limit do
        local entry = entries[i]
        parts[#parts + 1] = formatClassColoredName(entry.name, entry.class) .. ": " .. tostring(entry.count)
    end

    local extra = #entries - limit
    if extra > 0 then
        parts[#parts + 1] = "+" .. tostring(extra) .. " more"
    end

    return tostring(total) .. " (" .. table.concat(parts, ", ") .. ")"
end

---@param entries BankerAltCountEntry[]
---@param total integer
---@return string
function Tooltip.FormatAltLine(entries, total)
    return "|cff73ccffOn Alts:|r " .. Tooltip.FormatAltSummary(entries, total)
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
    local showZero = (not ns.Store.GetSetting) or ns.Store.GetSetting("showZeroBankCount")
    if count > 0 or showZero then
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
    end

    local showAlts = (not ns.Store.GetSetting) or ns.Store.GetSetting("showAltCounts")
    if showAlts then
        local altEntries, altTotal = ns.Store.GetAltBankCounts(itemID)
        if altTotal > 0 then
            if hasDoubleLine then
                tooltip:AddDoubleLine(
                    "On Alts",
                    Tooltip.FormatAltSummary(altEntries, altTotal),
                    COLOR_ALT_LABEL_R, COLOR_ALT_LABEL_G, COLOR_ALT_LABEL_B,
                    COLOR_ACTIVE_VALUE_R, COLOR_ACTIVE_VALUE_G, COLOR_ACTIVE_VALUE_B
                )
            else
                tooltip:AddLine(Tooltip.FormatAltLine(altEntries, altTotal), 1, 1, 1)
            end
        end
    end

    local showGuild = (not ns.Store.GetSetting) or ns.Store.GetSetting("showGuildBankCount")
    if showGuild then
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
    local itemType = type(enum) == "table" and type(enum.TooltipDataType) == "table" and enum.TooltipDataType.Item or nil
    if itemType ~= nil and Safe.TryCall(
        type(processor) == "table" and processor.AddTooltipPostCall or nil,
        itemType,
        function(tooltip, data)
            Tooltip.OnTooltipItem(tooltip, data)
        end
    ) then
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
