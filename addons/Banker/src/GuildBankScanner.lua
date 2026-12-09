---@type string, BankerNS
local _, ns = ...

---@class BankerGuildBankScanner
local GuildBankScanner = {}
ns.GuildBankScanner = GuildBankScanner

local MAX_GUILDBANK_TABS = 8
local MAX_GUILDBANK_SLOTS_PER_TAB = 98
local QUERY_TIMEOUT_SECONDS = 2.0

local guildBankOpen = false
---@type table<integer, boolean>
local hydratedTabs = {}
---@type integer[]
local queryQueue = {}
---@type integer?
local pendingQueryTab = nil
local queryToken = 0
local queryTimedOutThisVisit = false

---@type string?
local cachedGuildKey = nil
local hasCachedGuildKey = false

---@return boolean
function GuildBankScanner.IsGuildBankAvailable()
    local cGuildBank = _G.C_GuildBank
    if type(cGuildBank) == "table" and type(cGuildBank.IsGuildBankEnabled) == "function" then
        local ok, enabled = pcall(cGuildBank.IsGuildBankEnabled)
        if ok and not ns.Util.IsSecret(enabled) then
            return enabled == true
        end
    end
    return type(_G.GetNumGuildBankTabs) == "function"
end

---@return boolean
function GuildBankScanner.IsGuildBankOpen()
    return guildBankOpen
end

function GuildBankScanner.InvalidateGuildKey()
    cachedGuildKey = nil
    hasCachedGuildKey = false
end

---@param open boolean
function GuildBankScanner.SetGuildBankOpen(open)
    guildBankOpen = open == true
    hydratedTabs = {}
    queryQueue = {}
    pendingQueryTab = nil
    queryToken = queryToken + 1
    queryTimedOutThisVisit = false
    if guildBankOpen then
        GuildBankScanner.InvalidateGuildKey()
    end
end

function GuildBankScanner.ResetSession()
    guildBankOpen = false
    hydratedTabs = {}
    queryQueue = {}
    pendingQueryTab = nil
    queryToken = queryToken + 1
    queryTimedOutThisVisit = false
    GuildBankScanner.InvalidateGuildKey()
end

---@return string?
function GuildBankScanner.GetCurrentGuildKey()
    if hasCachedGuildKey then
        return cachedGuildKey
    end

    local isInGuild = _G.IsInGuild
    if type(isInGuild) ~= "function" then
        return nil
    end
    local okInGuild, inGuild = pcall(isInGuild)
    if not okInGuild or ns.Util.IsSecret(inGuild) then
        return nil
    end
    if not inGuild then
        cachedGuildKey = nil
        hasCachedGuildKey = true
        return nil
    end

    local getGuildInfo = _G.GetGuildInfo
    if type(getGuildInfo) ~= "function" then
        return nil
    end
    local okName, guildName = pcall(getGuildInfo, "player")
    if not okName or ns.Util.IsSecret(guildName) or type(guildName) ~= "string" or guildName == "" then
        return nil
    end

    local realmName = nil
    local getRealmName = _G.GetRealmName
    if type(getRealmName) == "function" then
        local okRealm, rawRealm = pcall(getRealmName)
        if okRealm and not ns.Util.IsSecret(rawRealm) and type(rawRealm) == "string" and rawRealm ~= "" then
            realmName = rawRealm
        end
    end

    if realmName then
        cachedGuildKey = guildName .. "@" .. realmName
    else
        cachedGuildKey = guildName
    end
    hasCachedGuildKey = true
    return cachedGuildKey
end

---@return integer
local function getNumTabs()
    local getNumGuildBankTabs = _G.GetNumGuildBankTabs
    if type(getNumGuildBankTabs) ~= "function" then
        return 0
    end
    local ok, n = pcall(getNumGuildBankTabs)
    if not ok or ns.Util.IsSecret(n) or type(n) ~= "number" or n <= 0 then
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
    if not ok or ns.Util.IsSecret(isViewable) then
        return "unknown"
    end
    if isViewable == true then
        return "viewable"
    end
    return "denied"
end

---@param guildKey string
---@param tab integer
---@param getItemInfo fun(tab: integer, slot: integer): any, any
---@param getItemLink fun(tab: integer, slot: integer): any
---@return boolean scanned
local function scanSingleTab(guildKey, tab, getItemInfo, getItemLink)
    local viewState = getTabViewableState(tab)
    if viewState == "denied" then
        hydratedTabs[tab] = nil
        ns.Store.ClearGuildBankTab(guildKey, tab)
        return false
    end
    if viewState ~= "viewable" then
        return false
    end

    local tabCounts = {}
    local foundItem = false

    for slot = 1, MAX_GUILDBANK_SLOTS_PER_TAB do
        local okInfo, texture, count = pcall(getItemInfo, tab, slot)
        if okInfo
            and not ns.Util.IsSecret(texture)
            and not ns.Util.IsSecret(count)
            and texture ~= nil
            and type(count) == "number"
            and count > 0
        then
            local okLink, link = pcall(getItemLink, tab, slot)
            if okLink then
                local itemID = ns.Util.ExtractItemIDFromLink(link)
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
        return true
    end

    return false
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
            queryToken = queryToken + 1
            local token = queryToken
            pcall(queryTab, nextTab)

            local cTimer = _G.C_Timer
            if type(cTimer) == "table" and type(cTimer.After) == "function" then
                cTimer.After(QUERY_TIMEOUT_SECONDS, function()
                    if not guildBankOpen or queryToken ~= token or pendingQueryTab ~= nextTab then
                        return
                    end
                    queryTimedOutThisVisit = true
                    pendingQueryTab = nil
                    GuildBankScanner.ScanTab(nextTab)
                    queryNextTab()
                end)
            end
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
    queryToken = queryToken + 1
    queryTimedOutThisVisit = false

    local numTabs = getNumTabs()
    for tab = 1, numTabs do
        if getTabViewableState(tab) == "viewable" then
            queryQueue[#queryQueue + 1] = tab
        end
    end

    queryNextTab()
end

---@param tab integer
---@return boolean
function GuildBankScanner.ScanTab(tab)
    if not guildBankOpen or not GuildBankScanner.IsGuildBankAvailable() then
        return false
    end
    if type(tab) ~= "number" or tab < 1 or tab > MAX_GUILDBANK_TABS then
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
    if numTabs <= 0 or tab > numTabs then
        return false
    end

    return scanSingleTab(guildKey, tab, getItemInfo, getItemLink)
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
        if scanSingleTab(guildKey, tab, getItemInfo, getItemLink) then
            scannedAny = true
        end
    end

    ns.Store.PruneGuildBankTabs(guildKey, numTabs)
    return scannedAny
end

function GuildBankScanner.OnGuildBankSlotsChanged()
    if not guildBankOpen then
        return
    end

    ---@type integer?
    local targetTab = nil

    if pendingQueryTab ~= nil then
        targetTab = pendingQueryTab
        pendingQueryTab = nil
        queryToken = queryToken + 1
        if queryTimedOutThisVisit then
            -- After a timeout, an untagged event may be a late reply for the timed-out tab.
            -- Refresh readable tabs without marking pendingQueryTab hydrated (avoids wiping
            -- its cached snapshot if it is still empty/unloaded).
            GuildBankScanner.ScanGuildBank()
            queryNextTab()
            return
        end
        hydratedTabs[targetTab] = true
    else
        local getCurrentTab = _G.GetCurrentGuildBankTab
        if type(getCurrentTab) == "function" then
            local okCur, cur = pcall(getCurrentTab)
            if okCur and not ns.Util.IsSecret(cur) and type(cur) == "number" and cur >= 1 and cur <= MAX_GUILDBANK_TABS then
                targetTab = cur
                if not queryTimedOutThisVisit then
                    hydratedTabs[cur] = true
                end
            end
        end
    end

    if targetTab ~= nil and not queryTimedOutThisVisit then
        GuildBankScanner.ScanTab(targetTab)
    else
        GuildBankScanner.ScanGuildBank()
    end

    queryNextTab()
end

---@param itemID integer
---@return integer
function GuildBankScanner.GetGuildBankCount(itemID)
    if ns.Util.IsSecret(itemID) or type(itemID) ~= "number" or itemID <= 0 then
        return 0
    end

    local guildKey = GuildBankScanner.GetCurrentGuildKey()
    if not guildKey then
        return 0
    end

    return ns.Store.GetGuildBankCount(guildKey, itemID)
end
