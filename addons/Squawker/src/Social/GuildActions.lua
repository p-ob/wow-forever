---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store

---@type SquawkerActions
local Actions = ns.Actions or {}
ns.Actions = Actions

local MAX_GUILDBANK_SLOTS_PER_TAB = 98
local MAX_GUILDBANK_TABS = 8
local MAX_GUILDBANK_LOG_ENTRIES = 50
local MAX_GUILD_EVENT_LOG_ENTRIES = 100

local isAtGuildBank = false
---@type table<integer, boolean>
local hydratedBankTabs = {}

---@param years? number
---@param months? number
---@param days? number
---@param hours? number
---@return number? totalDays, string? formatted
local function formatLastOnline(years, months, days, hours)
    if Util.HasSecret(years, months, days, hours) then
        return nil, nil
    end
    local y = (type(years) == "number" and years > 0) and years or 0
    local mo = (type(months) == "number" and months > 0) and months or 0
    local d = (type(days) == "number" and days > 0) and days or 0
    local h = (type(hours) == "number" and hours > 0) and hours or 0
    local totalDays = (y * 365) + (mo * 30) + d + (h / 24)
    if y > 0 then
        return totalDays, string.format("%dy ago", y)
    elseif mo > 0 then
        return totalDays, string.format("%dmo ago", mo)
    elseif d > 0 then
        return totalDays, string.format("%dd ago", d)
    elseif h > 0 then
        return totalDays, string.format("%dh ago", h)
    end
    return 0, "<1h ago"
end

---@param years? number
---@param months? number
---@param days? number
---@param hours? number
---@return string
local function formatAgeTuple(years, months, days, hours)
    local _, text = formatLastOnline(years, months, days, hours)
    return text or "just now"
end

---@param a SquawkerGuildRosterEntry
---@param b SquawkerGuildRosterEntry
---@return boolean
local function compareGuildRosterEntries(a, b)
    local ra = a.rankIndex or 99
    local rb = b.rankIndex or 99
    if ra ~= rb then
        return ra < rb
    end
    return (a.nameLower or "") < (b.nameLower or "")
end

---@return boolean
local function canGuildInvite()
    if not (IsInGuild and IsInGuild()) then
        return false
    end
    if CanGuildInvite then
        local ok, allowed = pcall(CanGuildInvite)
        if ok then
            return allowed and true or false
        end
    end
    return false
end

---@return boolean
local function canViewOfficerNote()
    if not (IsInGuild and IsInGuild()) then
        return false
    end
    if C_GuildInfo and C_GuildInfo.CanViewOfficerNote then
        local ok, allowed = pcall(C_GuildInfo.CanViewOfficerNote)
        if ok then
            return allowed and true or false
        end
    end
    return false
end

---@return boolean
local function canEditPublicNote()
    if not (IsInGuild and IsInGuild()) then
        return false
    end
    if CanEditPublicNote then
        local ok, allowed = pcall(CanEditPublicNote)
        if ok then
            return allowed and true or false
        end
    end
    return false
end

---@return boolean
local function canEditOfficerNote()
    if not (IsInGuild and IsInGuild()) then
        return false
    end
    if C_GuildInfo and C_GuildInfo.CanEditOfficerNote then
        local ok, allowed = pcall(C_GuildInfo.CanEditOfficerNote)
        if ok then
            return allowed and true or false
        end
    end
    return false
end

---@return boolean
local function canEditMotd()
    if not (IsInGuild and IsInGuild()) then
        return false
    end
    if CanEditMOTD then
        local ok, allowed = pcall(CanEditMOTD)
        if ok then
            return allowed and true or false
        end
    end
    return false
end

---@return boolean
local function canEditGuildInfo()
    if not (IsInGuild and IsInGuild()) then
        return false
    end
    if CanEditGuildInfo then
        local ok, allowed = pcall(CanEditGuildInfo)
        if ok then
            return allowed and true or false
        end
    end
    return false
end

---@return boolean
local function canGuildPromote()
    if not (IsInGuild and IsInGuild()) then
        return false
    end
    if CanGuildPromote then
        local ok, allowed = pcall(CanGuildPromote)
        if ok then
            return allowed and true or false
        end
    end
    return false
end

---@return boolean
local function canGuildDemote()
    if not (IsInGuild and IsInGuild()) then
        return false
    end
    if CanGuildDemote then
        local ok, allowed = pcall(CanGuildDemote)
        if ok then
            return allowed and true or false
        end
    end
    return false
end

---@return boolean
local function canGuildRemove()
    if not (IsInGuild and IsInGuild()) then
        return false
    end
    if CanGuildRemove then
        local ok, allowed = pcall(CanGuildRemove)
        if ok then
            return allowed and true or false
        end
    end
    return false
end

---@return string?
local function getGuildInfoText()
    if C_GuildInfo and C_GuildInfo.GetInfoText then
        local ok, txt = pcall(C_GuildInfo.GetInfoText)
        if ok and not Util.HasSecret(txt) and type(txt) == "string" then
            local trimmed = Util.Trim(txt)
            if trimmed ~= "" then
                return trimmed
            end
        end
    end
    if GetGuildInfoText then
        local ok, txt = pcall(GetGuildInfoText)
        if ok and not Util.HasSecret(txt) and type(txt) == "string" then
            local trimmed = Util.Trim(txt)
            if trimmed ~= "" then
                return trimmed
            end
        end
    end
    return nil
end

---@return string?
local function getGuildMotd()
    if C_GuildInfo and C_GuildInfo.GetMOTD then
        local ok, m = pcall(C_GuildInfo.GetMOTD)
        if ok and not (hasanysecretvalues and hasanysecretvalues(m)) and type(m) == "string" then
            local trimmed = Util.Trim(m)
            if trimmed ~= "" then
                return trimmed
            end
        end
    end
    if GetGuildRosterMOTD then
        local ok, m = pcall(GetGuildRosterMOTD)
        if ok and not (hasanysecretvalues and hasanysecretvalues(m)) and type(m) == "string" then
            local trimmed = Util.Trim(m)
            if trimmed ~= "" then
                return trimmed
            end
        end
    end
    return nil
end

---@return SquawkerGuildRosterSnapshot
function Actions.GetGuildRoster()
    local inGuild = (IsInGuild and IsInGuild()) and true or false
    ---@type SquawkerGuildRosterSnapshot
    local result = {
        inGuild = inGuild,
        guildName = nil,
        motd = nil,
        infoText = nil,
        onlineCount = 0,
        totalCount = 0,
        canInvite = false,
        canViewOfficerNote = false,
        canEditPublicNote = false,
        canEditOfficerNote = false,
        canEditMotd = false,
        canEditGuildInfo = false,
        canPromote = false,
        canDemote = false,
        canRemove = false,
        canSpeakOfficer = false,
        online = {},
        offline = {},
    }
    if not inGuild then
        return result
    end

    if GetGuildInfo then
        local okName, gName = pcall(GetGuildInfo, "player")
        if okName and not (hasanysecretvalues and hasanysecretvalues(gName)) and type(gName) == "string" and gName ~= "" then
            result.guildName = gName
        end
    end
    result.motd = getGuildMotd()
    result.infoText = getGuildInfoText()
    result.canInvite = canGuildInvite()
    result.canViewOfficerNote = canViewOfficerNote()
    result.canEditPublicNote = canEditPublicNote()
    result.canEditOfficerNote = canEditOfficerNote()
    result.canEditMotd = canEditMotd()
    result.canEditGuildInfo = canEditGuildInfo()
    result.canPromote = canGuildPromote()
    result.canDemote = canGuildDemote()
    result.canRemove = canGuildRemove()
    result.canSpeakOfficer = (Actions.CanSpeakInOfficerChat and Actions.CanSpeakInOfficerChat()) and true or false

    if not (GetNumGuildMembers and GetGuildRosterInfo) then
        return result
    end

    local okNum, total, onlineTotal = pcall(GetNumGuildMembers)
    if not okNum or type(total) ~= "number" or total <= 0 then
        return result
    end

    local countedOnline = 0
    for i = 1, total do
        local okRow, fullName, rankName, rankIndex, level, _, zone, publicNote, officerNote, online, status, classFile, _, _, _, _, _, guid = pcall(GetGuildRosterInfo, i)
        if okRow
            and not Util.HasSecret(fullName)
            and type(fullName) == "string"
            and fullName ~= ""
        then
                local isOnline = Util.SafeBool(online)
                local normKey, shortName = Util.NormalizePlayer(fullName)
                local safeRankName = Util.SafeString(rankName)
                local safeRankIndex = (not Util.HasSecret(rankIndex) and type(rankIndex) == "number") and rankIndex or 99
                local safeLevel = (not Util.HasSecret(level) and type(level) == "number" and level > 0) and level or nil
                local safeZone = Util.SafeString(zone)
                local safePublic = Util.SafeString(publicNote)
                local safeOfficer = Util.SafeString(officerNote)
                local safeClass = Util.SafeString(classFile)
                local cleanPublic = (safePublic and Util.Trim(safePublic) ~= "") and Util.Trim(safePublic) or nil
                local cleanOfficer = (result.canViewOfficerNote and safeOfficer and Util.Trim(safeOfficer) ~= "")
                    and Util.Trim(safeOfficer)
                    or nil
                local statusNum = (not Util.HasSecret(status) and type(status) == "number") and status or 0
                local cleanGuid = Util.SafeString(guid)

                local lastOnlineDays, lastOnlineText = nil, nil
                if not isOnline and GetGuildRosterLastOnline then
                    local okLast, yrs, mos, dys, hrs = pcall(GetGuildRosterLastOnline, i)
                    if okLast and not Util.HasSecret(yrs, mos, dys, hrs) then
                        lastOnlineDays, lastOnlineText = formatLastOnline(yrs, mos, dys, hrs)
                    end
                end

                ---@type SquawkerGuildRosterEntry
                local entry = {
                    index = i,
                    key = normKey,
                    fullName = fullName,
                    name = shortName,
                    nameLower = shortName:lower(),
                    rankName = safeRankName,
                    rankIndex = safeRankIndex,
                    level = safeLevel,
                    zone = safeZone,
                    publicNote = cleanPublic,
                    officerNote = cleanOfficer,
                    isOnline = isOnline,
                    isAFK = (statusNum == 1),
                    isDND = (statusNum == 2),
                    class = safeClass,
                    guid = cleanGuid,
                    isSelf = Util.IsSelfPlayer(normKey, cleanGuid and { guid = cleanGuid } or nil),
                    lastOnlineDays = lastOnlineDays,
                    lastOnlineText = lastOnlineText,
                }

                if isOnline then
                    countedOnline = countedOnline + 1
                    table.insert(result.online, entry)
                else
                    table.insert(result.offline, entry)
                end
        end
    end

    table.sort(result.online, compareGuildRosterEntries)
    table.sort(result.offline, compareGuildRosterEntries)
    result.totalCount = total
    result.onlineCount = (type(onlineTotal) == "number" and onlineTotal > 0) and onlineTotal or countedOnline
    return result
end

---@return integer onlineCount, integer totalCount, boolean inGuild
function Actions.GetGuildSummaryCounts()
    if not (IsInGuild and IsInGuild()) then
        return 0, 0, false
    end
    if Actions.GetGuildHeaderInfo then
        local _, onlineCount, totalCount = Actions.GetGuildHeaderInfo()
        return onlineCount or 0, totalCount or 0, true
    end
    return 0, 0, true
end

function Actions.RequestGuildRoster()
    if IsInGuild and IsInGuild() and C_GuildInfo and C_GuildInfo.GuildRoster then
        pcall(C_GuildInfo.GuildRoster)
    end
end

---@param name string
---@return boolean sent
function Actions.InviteToGuild(name)
    local clean = Util.Trim(name)
    if clean == "" or not canGuildInvite() then
        return false
    end
    if C_GuildInfo and C_GuildInfo.Invite then
        local ok = pcall(C_GuildInfo.Invite, clean)
        return ok and true or false
    end
    return false
end

---@param guid? string
---@param note string
---@param isPublic boolean
---@return boolean saved
function Actions.SetGuildMemberNote(guid, note, isPublic)
    if type(guid) ~= "string" or guid == "" then
        return false
    end
    if isPublic then
        if not canEditPublicNote() then
            return false
        end
    else
        if not canEditOfficerNote() then
            return false
        end
    end
    if C_GuildInfo and C_GuildInfo.SetNote then
        local ok = pcall(C_GuildInfo.SetNote, guid, tostring(note or ""), isPublic and true or false)
        return ok and true or false
    end
    return false
end

---@param name string
---@return boolean
function Actions.PromoteGuildMember(name)
    local clean = Util.Trim(name)
    if clean == "" or not canGuildPromote() then
        return false
    end
    if C_GuildInfo and C_GuildInfo.Promote then
        local ok = pcall(C_GuildInfo.Promote, clean)
        return ok and true or false
    end
    return false
end

---@param name string
---@return boolean
function Actions.DemoteGuildMember(name)
    local clean = Util.Trim(name)
    if clean == "" or not canGuildDemote() then
        return false
    end
    if C_GuildInfo and C_GuildInfo.Demote then
        local ok = pcall(C_GuildInfo.Demote, clean)
        return ok and true or false
    end
    return false
end

---@param name string
---@param guid? string
---@return boolean
function Actions.RemoveGuildMember(name, guid)
    if not canGuildRemove() then
        return false
    end
    if type(guid) == "string" and guid ~= "" and C_GuildInfo and C_GuildInfo.RemoveFromGuild then
        local ok = pcall(C_GuildInfo.RemoveFromGuild, guid)
        if ok then
            return true
        end
    end
    local clean = Util.Trim(name)
    if clean ~= "" and C_GuildInfo and C_GuildInfo.Uninvite then
        local ok = pcall(C_GuildInfo.Uninvite, clean)
        return ok and true or false
    end
    return false
end

---@param motd string
---@return boolean
function Actions.SetGuildMOTD(motd)
    if not canEditMotd() then
        return false
    end
    local text = Util.Trim(tostring(motd or ""))
    if C_GuildInfo and C_GuildInfo.SetMOTD then
        local ok = pcall(C_GuildInfo.SetMOTD, text)
        return ok and true or false
    end
    return false
end

---@param text string
---@return boolean
function Actions.SetGuildInfoText(text)
    if not canEditGuildInfo() then
        return false
    end
    local clean = tostring(text or "")
    if C_GuildInfo and C_GuildInfo.SetInfoText then
        local ok = pcall(C_GuildInfo.SetInfoText, clean)
        return ok and true or false
    end
    if SetGuildInfoText then
        local ok = pcall(SetGuildInfoText, clean)
        return ok and true or false
    end
    return false
end

function Actions.RequestGuildEventLog()
    if IsInGuild and IsInGuild() and QueryGuildEventLog then
        pcall(QueryGuildEventLog)
    end
end

---@return SquawkerGuildEventEntry[]
function Actions.GetGuildEventLog()
    ---@type SquawkerGuildEventEntry[]
    local out = {}
    if not (IsInGuild and IsInGuild() and GetNumGuildEvents and GetGuildEventInfo) then
        return out
    end
    local okNum, num = pcall(GetNumGuildEvents)
    if not okNum or type(num) ~= "number" or num <= 0 then
        return out
    end
    local startIdx = math.max(1, num - MAX_GUILD_EVENT_LOG_ENTRIES + 1)
    for i = num, startIdx, -1 do
        local ok, evType, p1, p2, rank, yrs, mos, dys, hrs = pcall(GetGuildEventInfo, i)
        if ok and not Util.HasSecret(evType, p1, p2, rank, yrs, mos, dys, hrs) and type(evType) == "string" and evType ~= "" then
            table.insert(out, {
                eventType = evType,
                player1 = (type(p1) == "string" and p1 ~= "") and Util.StripRealm(p1) or nil,
                player2 = (type(p2) == "string" and p2 ~= "") and Util.StripRealm(p2) or nil,
                rank = (type(rank) == "string" and rank ~= "") and rank or nil,
                ageText = formatAgeTuple(yrs, mos, dys, hrs),
            })
        end
    end
    return out
end

-- ============================================================================
-- Guild Bank (Live + Cached Snapshot)
-- ============================================================================

---@return string? guildKey, string? guildName
function Actions.GetCurrentGuildKey()
    if not (IsInGuild and IsInGuild()) then
        return nil, nil
    end
    local gName = nil
    if GetGuildInfo then
        local ok, n = pcall(GetGuildInfo, "player")
        if ok and not Util.HasSecret(n) and type(n) == "string" and n ~= "" then
            gName = n
        end
    end
    if not gName then
        return nil, nil
    end
    local realm = (GetRealmName and GetRealmName()) or "Realm"
    if Util.HasSecret(realm) or type(realm) ~= "string" or realm == "" then
        realm = "Realm"
    end
    return gName .. "@" .. realm, gName
end

---@return boolean
function Actions.IsGuildBankAvailable()
    if C_GuildBank and C_GuildBank.IsGuildBankEnabled then
        local ok, enabled = pcall(C_GuildBank.IsGuildBankEnabled)
        if ok and not Util.HasSecret(enabled) then
            return enabled and true or false
        end
    end
    return (GetNumGuildBankTabs ~= nil) and true or false
end

---@return boolean
function Actions.IsAtGuildBank()
    return isAtGuildBank
end

---@param open boolean
function Actions.SetAtGuildBank(open)
    isAtGuildBank = open and true or false
    hydratedBankTabs = {}
end

---@param tab integer
function Actions.MarkGuildBankTabHydrated(tab)
    if type(tab) == "number" and tab >= 1 and tab <= MAX_GUILDBANK_TABS then
        hydratedBankTabs[tab] = true
    end
end

function Actions.QueryAllGuildBankTabs()
    if not isAtGuildBank or not (IsInGuild and IsInGuild()) then
        return
    end
    local numTabs = 0
    if GetNumGuildBankTabs then
        local ok, n = pcall(GetNumGuildBankTabs)
        if ok and not Util.HasSecret(n) and type(n) == "number" then
            numTabs = math.min(MAX_GUILDBANK_TABS, math.max(0, n))
        end
    end
    for tab = 1, numTabs do
        local canView = true
        if GetGuildBankTabInfo then
            local ok, _, _, isViewable = pcall(GetGuildBankTabInfo, tab)
            if ok and not Util.HasSecret(isViewable) then
                canView = isViewable and true or false
            end
        end
        if canView then
            if QueryGuildBankTab then
                pcall(QueryGuildBankTab, tab)
            end
            if QueryGuildBankLog then
                pcall(QueryGuildBankLog, tab)
            end
        end
    end
    if QueryGuildBankLog then
        local moneyTab = MAX_GUILDBANK_TABS + 1
        pcall(QueryGuildBankLog, moneyTab)
    end
end

---@param link? string
---@return integer? itemID, string? name, integer quality
local function parseItemLinkMeta(link)
    if type(link) ~= "string" or link == "" then
        return nil, nil, 1
    end
    local itemID = tonumber(link:match("item:(%d+)"))
    local name = link:match("%[(.-)%]")
    local quality = 1
    local namedIQ = tonumber(link:match("|cnIQ(%d+):"))
    if namedIQ then
        quality = namedIQ
    else
        local colorHex = link:match("|c%x%x(%x%x%x%x%x%x)")
        if colorHex then
            local lower = colorHex:lower()
            if lower == "9d9d9d" then quality = 0
            elseif lower == "ffffff" then quality = 1
            elseif lower == "1eff00" then quality = 2
            elseif lower == "0070dd" then quality = 3
            elseif lower == "a335ee" then quality = 4
            elseif lower == "ff8000" then quality = 5
            elseif lower == "e6cc80" then quality = 6
            elseif lower == "00ccff" then quality = 7
            end
        end
    end
    if itemID and C_Item and C_Item.GetItemInfo then
        local ok, infoName, _, infoQuality = pcall(C_Item.GetItemInfo, link)
        if ok and not Util.HasSecret(infoName, infoQuality) then
            if type(infoName) == "string" and infoName ~= "" then
                name = infoName
            end
            if type(infoQuality) == "number" then
                quality = infoQuality
            end
        end
    end
    return itemID, name, quality
end

---@return SquawkerGuildBankSnapshot?
function Actions.CaptureGuildBankSnapshot()
    if not isAtGuildBank then
        return nil
    end
    local guildKey, guildName = Actions.GetCurrentGuildKey()
    if not guildKey or not guildName then
        return nil
    end
    local existing = Store and Store.GetGuildBankSnapshot and Store.GetGuildBankSnapshot(guildKey) or nil

    local money = (existing and existing.money) or 0
    if GetGuildBankMoney then
        local ok, m = pcall(GetGuildBankMoney)
        if ok and not Util.HasSecret(m) and type(m) == "number" and m >= 0 then
            money = math.floor(m)
        end
    end

    local numTabs = 0
    if GetNumGuildBankTabs then
        local ok, n = pcall(GetNumGuildBankTabs)
        if ok and not Util.HasSecret(n) and type(n) == "number" then
            numTabs = math.min(MAX_GUILDBANK_TABS, math.max(0, n))
        end
    end

    ---@type SquawkerGuildBankTab[]
    local tabs = {}
    ---@type table<integer, SquawkerGuildBankLogEntry[]>
    local itemLogs = {}

    for tab = 1, numTabs do
        local tabName = "Tab " .. tostring(tab)
        local tabIcon = nil
        local canView = false
        if GetGuildBankTabInfo then
            local ok, name, icon, isViewable = pcall(GetGuildBankTabInfo, tab)
            if ok and not Util.HasSecret(name, icon, isViewable) then
                if type(name) == "string" and name ~= "" then
                    tabName = name
                end
                tabIcon = icon
                canView = isViewable and true or false
            end
        end

        ---@type SquawkerGuildBankItem[]
        local items = {}
        local currentTab = nil
        if GetCurrentGuildBankTab then
            local okCur, cur = pcall(GetCurrentGuildBankTab)
            if okCur and not Util.HasSecret(cur) and type(cur) == "number" then
                currentTab = cur
            end
        end
        if canView and GetGuildBankItemInfo then
            for slot = 1, MAX_GUILDBANK_SLOTS_PER_TAB do
                local ok, texture, count = pcall(GetGuildBankItemInfo, tab, slot)
                if ok and not Util.HasSecret(texture, count) and texture and type(count) == "number" and count > 0 then
                    local link = nil
                    if GetGuildBankItemLink then
                        local okL, rawLink = pcall(GetGuildBankItemLink, tab, slot)
                        if okL and not Util.HasSecret(rawLink) and type(rawLink) == "string" and rawLink ~= "" then
                            link = rawLink
                        end
                    end
                    local itemID, itemName, quality = parseItemLinkMeta(link)
                    table.insert(items, {
                        slot = slot,
                        itemID = itemID,
                        link = link,
                        name = itemName or ("Item #" .. tostring(itemID or slot)),
                        quality = quality,
                        icon = texture,
                        count = count,
                    })
                end
            end
            if currentTab == tab or #items > 0 then
                hydratedBankTabs[tab] = true
            end
            if #items == 0 and not hydratedBankTabs[tab] and existing and existing.tabs and existing.tabs[tab] and #(existing.tabs[tab].items or {}) > 0 then
                items = existing.tabs[tab].items
            end
        end

        tabs[tab] = {
            index = tab,
            name = tabName,
            icon = tabIcon,
            canView = canView,
            items = items,
        }

        if canView and GetNumGuildBankTransactions and GetGuildBankTransaction then
            local okN, txCount = pcall(GetNumGuildBankTransactions, tab)
            if okN and not Util.HasSecret(txCount) and type(txCount) == "number" and txCount > 0 then
                ---@type SquawkerGuildBankLogEntry[]
                local logList = {}
                local startIdx = math.max(1, txCount - MAX_GUILDBANK_LOG_ENTRIES + 1)
                for i = txCount, startIdx, -1 do
                    local okT, kind, pName, itemLink, count, tab1, tab2, yrs, mos, dys, hrs = pcall(GetGuildBankTransaction, tab, i)
                    if okT and not Util.HasSecret(kind, pName, itemLink, count, tab1, tab2, yrs, mos, dys, hrs) and type(kind) == "string" then
                        table.insert(logList, {
                            kind = kind,
                            playerName = (type(pName) == "string" and pName ~= "") and Util.StripRealm(pName) or nil,
                            itemLink = (type(itemLink) == "string" and itemLink ~= "") and itemLink or nil,
                            count = (type(count) == "number") and count or 1,
                            tab1 = (type(tab1) == "number") and tab1 or nil,
                            tab2 = (type(tab2) == "number") and tab2 or nil,
                            ageText = formatAgeTuple(yrs, mos, dys, hrs),
                        })
                    end
                end
                itemLogs[tab] = logList
            elseif existing and existing.itemLogs and existing.itemLogs[tab] then
                itemLogs[tab] = existing.itemLogs[tab]
            end
        end
    end

    ---@type SquawkerGuildBankMoneyLogEntry[]
    local moneyLog = {}
    if GetNumGuildBankMoneyTransactions and GetGuildBankMoneyTransaction then
        local okN, mCount = pcall(GetNumGuildBankMoneyTransactions)
        if okN and not Util.HasSecret(mCount) and type(mCount) == "number" and mCount > 0 then
            local startIdx = math.max(1, mCount - MAX_GUILDBANK_LOG_ENTRIES + 1)
            for i = mCount, startIdx, -1 do
                local okT, kind, pName, amount, yrs, mos, dys, hrs = pcall(GetGuildBankMoneyTransaction, i)
                if okT and not Util.HasSecret(kind, pName, amount, yrs, mos, dys, hrs) and type(kind) == "string" then
                    table.insert(moneyLog, {
                        kind = kind,
                        playerName = (type(pName) == "string" and pName ~= "") and Util.StripRealm(pName) or nil,
                        amount = (type(amount) == "number") and math.floor(amount) or 0,
                        ageText = formatAgeTuple(yrs, mos, dys, hrs),
                    })
                end
            end
        elseif existing and existing.moneyLog then
            moneyLog = existing.moneyLog
        end
    end

    local charPerms = {}
    if existing and type(existing.charPermissions) == "table" then
        for k, v in pairs(existing.charPermissions) do
            charPerms[k] = v
        end
    end
    local selfGuid = Util.GetSelfGUID and Util.GetSelfGUID() or nil
    if type(selfGuid) == "string" and selfGuid ~= "" then
        local rankIdx = nil
        if GetGuildInfo then
            local okG, _, _, rIdx = pcall(GetGuildInfo, "player")
            if okG and not Util.HasSecret(rIdx) and type(rIdx) == "number" then
                rankIdx = rIdx
            end
        end
        local tabPerms = {}
        for tab = 1, #tabs do
            tabPerms[tab] = tabs[tab] and tabs[tab].canView and true or false
        end
        charPerms[selfGuid] = {
            rankIndex = rankIdx,
            tabs = tabPerms,
        }
    end

    ---@type SquawkerGuildBankSnapshot
    local snapshot = {
        guildKey = guildKey,
        guildName = guildName,
        updatedAt = time and time() or 0,
        money = money,
        tabs = tabs,
        itemLogs = itemLogs,
        moneyLog = moneyLog,
        charPermissions = charPerms,
    }
    if ns.GuildBankSync and ns.GuildBankSync.EnsureHashes then
        ns.GuildBankSync.EnsureHashes(snapshot)
    end
    if Store and Store.SaveGuildBankSnapshot then
        Store.SaveGuildBankSnapshot(guildKey, snapshot)
    end
    return snapshot
end

---@return SquawkerGuildBankSnapshot?
function Actions.GetGuildBankData()
    local guildKey = Actions.GetCurrentGuildKey()
    if not guildKey then
        return nil
    end
    local snap = Store and Store.GetGuildBankSnapshot and Store.GetGuildBankSnapshot(guildKey) or nil
    if snap then
        snap.isLive = isAtGuildBank
    end
    return snap
end

---@param copper? number
---@return string
function Actions.FormatGuildMoney(copper)
    local total = (type(copper) == "number" and copper > 0) and math.floor(copper) or 0
    local g = math.floor(total / 10000)
    local s = math.floor((total % 10000) / 100)
    local c = total % 100
    local parts = {}
    if g > 0 then
        table.insert(parts, string.format("|cffffd700%dg|r", g))
    end
    if s > 0 or g > 0 then
        table.insert(parts, string.format("|cffc7c7cf%ds|r", s))
    end
    table.insert(parts, string.format("|cffeda55f%dc|r", c))
    return table.concat(parts, " ")
end
