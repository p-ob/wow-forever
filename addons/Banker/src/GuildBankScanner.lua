---@type string, BankerNS
local _, ns = ...

---@class BankerGuildBankScanner
local GuildBankScanner = {}
ns.GuildBankScanner = GuildBankScanner

local MAX_GUILDBANK_TABS = 8
local MAX_GUILDBANK_SLOTS_PER_TAB = 98

local guildBankOpen = false
---@type table<integer, boolean>
local hydratedTabs = {}
---@type integer[]
local queryQueue = {}
---@type integer?
local pendingQueryTab = nil

---@return boolean
function GuildBankScanner.IsGuildBankAvailable()
    local cGuildBank = _G.C_GuildBank
    if type(cGuildBank) == "table" and type(cGuildBank.IsGuildBankEnabled) == "function" then
        local ok, enabled = pcall(cGuildBank.IsGuildBankEnabled)
        if ok and not ns.Scanner.IsSecret(enabled) then
            return enabled == true
        end
    end
    return type(_G.GetNumGuildBankTabs) == "function"
end

---@return boolean
function GuildBankScanner.IsGuildBankOpen()
    return guildBankOpen
end

---@param open boolean
function GuildBankScanner.SetGuildBankOpen(open)
    guildBankOpen = open == true
    hydratedTabs = {}
    queryQueue = {}
    pendingQueryTab = nil
end

function GuildBankScanner.ResetSession()
    guildBankOpen = false
    hydratedTabs = {}
    queryQueue = {}
    pendingQueryTab = nil
end

---@return string?
function GuildBankScanner.GetCurrentGuildKey()
    local isInGuild = _G.IsInGuild
    if type(isInGuild) ~= "function" then
        return nil
    end
    local okInGuild, inGuild = pcall(isInGuild)
    if not okInGuild or ns.Scanner.IsSecret(inGuild) or not inGuild then
        return nil
    end

    local getGuildInfo = _G.GetGuildInfo
    if type(getGuildInfo) ~= "function" then
        return nil
    end
    local okName, guildName = pcall(getGuildInfo, "player")
    if not okName or ns.Scanner.IsSecret(guildName) or type(guildName) ~= "string" or guildName == "" then
        return nil
    end

    local realmName = nil
    local getRealmName = _G.GetRealmName
    if type(getRealmName) == "function" then
        local okRealm, rawRealm = pcall(getRealmName)
        if okRealm and not ns.Scanner.IsSecret(rawRealm) and type(rawRealm) == "string" and rawRealm ~= "" then
            realmName = rawRealm
        end
    end

    if realmName then
        return guildName .. "@" .. realmName
    end
    return guildName
end

---@param link any
---@return integer?
local function extractItemID(link)
    if ns.Scanner.IsSecret(link) or type(link) ~= "string" or link == "" then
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

---@return integer
local function getNumTabs()
    local getNumGuildBankTabs = _G.GetNumGuildBankTabs
    if type(getNumGuildBankTabs) ~= "function" then
        return 0
    end
    local ok, n = pcall(getNumGuildBankTabs)
    if not ok or ns.Scanner.IsSecret(n) or type(n) ~= "number" or n <= 0 then
        return 0
    end
    if n > MAX_GUILDBANK_TABS then
        return MAX_GUILDBANK_TABS
    end
    return math.floor(n)
end

---@param tab integer
---@return "viewable"|"denied"|"unknown"
local function getTabViewableState(tab)
    local getTabInfo = _G.GetGuildBankTabInfo
    if type(getTabInfo) ~= "function" then
        return "viewable"
    end
    local ok, _, _, isViewable = pcall(getTabInfo, tab)
    if not ok or ns.Scanner.IsSecret(isViewable) then
        return "unknown"
    end
    if isViewable == true then
        return "viewable"
    end
    return "denied"
end

local function queryNextTab()
    if not guildBankOpen or pendingQueryTab ~= nil then
        return
    end

    local queryTab = _G.QueryGuildBankTab
    if type(queryTab) ~= "function" then
        queryQueue = {}
        return
    end

    while #queryQueue > 0 do
        local nextTab = table.remove(queryQueue, 1)
        if getTabViewableState(nextTab) == "viewable" then
            pendingQueryTab = nextTab
            pcall(queryTab, nextTab)
            return
        end
    end
end

function GuildBankScanner.QueryAllTabs()
    if not guildBankOpen or not GuildBankScanner.IsGuildBankAvailable() then
        return
    end
    if not GuildBankScanner.GetCurrentGuildKey() then
        return
    end

    queryQueue = {}
    pendingQueryTab = nil

    local numTabs = getNumTabs()
    for tab = 1, numTabs do
        if getTabViewableState(tab) == "viewable" then
            queryQueue[#queryQueue + 1] = tab
        end
    end

    queryNextTab()
end

---@return boolean
function GuildBankScanner.ScanGuildBank()
    if not guildBankOpen or not GuildBankScanner.IsGuildBankAvailable() then
        return false
    end

    local guildKey = GuildBankScanner.GetCurrentGuildKey()
    if not guildKey then
        return false
    end

    local getItemInfo = _G.GetGuildBankItemInfo
    local getItemLink = _G.GetGuildBankItemLink
    if type(getItemInfo) ~= "function" or type(getItemLink) ~= "function" then
        return false
    end

    local numTabs = getNumTabs()
    if numTabs <= 0 then
        return false
    end

    local scannedAny = false
    for tab = 1, numTabs do
        local viewState = getTabViewableState(tab)
        if viewState == "denied" then
            hydratedTabs[tab] = nil
            ns.Store.ClearGuildBankTab(guildKey, tab)
        elseif viewState == "viewable" then
            local tabCounts = {}
            local foundItem = false

            for slot = 1, MAX_GUILDBANK_SLOTS_PER_TAB do
                local okInfo, texture, count = pcall(getItemInfo, tab, slot)
                if okInfo
                    and not ns.Scanner.IsSecret(texture)
                    and not ns.Scanner.IsSecret(count)
                    and texture ~= nil
                    and type(count) == "number"
                    and count > 0
                then
                    local okLink, link = pcall(getItemLink, tab, slot)
                    if okLink then
                        local itemID = extractItemID(link)
                        if itemID then
                            tabCounts[itemID] = (tabCounts[itemID] or 0) + count
                            foundItem = true
                        end
                    end
                end
            end

            if foundItem then
                hydratedTabs[tab] = true
            end

            if hydratedTabs[tab] then
                ns.Store.SetGuildBankTabItems(guildKey, tab, tabCounts)
                scannedAny = true
            end
        end
    end

    ns.Store.PruneGuildBankTabs(guildKey, numTabs)
    return scannedAny
end

function GuildBankScanner.OnGuildBankSlotsChanged()
    if not guildBankOpen then
        return
    end

    if pendingQueryTab ~= nil then
        hydratedTabs[pendingQueryTab] = true
        pendingQueryTab = nil
    else
        local getCurrentTab = _G.GetCurrentGuildBankTab
        if type(getCurrentTab) == "function" then
            local okCur, cur = pcall(getCurrentTab)
            if okCur and not ns.Scanner.IsSecret(cur) and type(cur) == "number" and cur >= 1 and cur <= MAX_GUILDBANK_TABS then
                hydratedTabs[cur] = true
            end
        end
    end

    GuildBankScanner.ScanGuildBank()
    queryNextTab()
end

---@param itemID integer
---@return integer
function GuildBankScanner.GetGuildBankCount(itemID)
    if ns.Scanner.IsSecret(itemID) or type(itemID) ~= "number" or itemID <= 0 then
        return 0
    end

    local guildKey = GuildBankScanner.GetCurrentGuildKey()
    if not guildKey then
        return 0
    end

    return ns.Store.GetGuildBankCount(guildKey, itemID)
end
