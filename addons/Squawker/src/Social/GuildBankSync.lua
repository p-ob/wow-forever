---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store
local Comm = ns.Comm

---@class SquawkerGuildBankSync
local GuildBankSync = {}
ns.GuildBankSync = GuildBankSync

local MAX_TABS = 8
local MAX_SYNC_ITEM_LOGS = 20
local MAX_SYNC_MONEY_LOGS = 25
local MAX_FUTURE_SKEW_SECONDS = 300
local META_BROADCAST_COOLDOWN = 10
local PROBE_COOLDOWN = 60
local REQUEST_RESPONDER_COOLDOWN = 10
local ACTIVE_SYNC_TTL_SECONDS = 45
local MAX_GBR_RETRIES = 3
local MAX_GBT_RETRIES = 5

local REQUEST_JITTER_MIN = 0.5
local REQUEST_JITTER_MAX = 4.0
local REPLY_JITTER_MIN = 0.4
local REPLY_JITTER_MAX = 2.5

---@type (fun(guildKey: string))[]
local listeners = {}

---@class SquawkerPendingBankReq
---@field guildKey string
---@field peerKey string
---@field updatedAt integer
---@field needMoney boolean
---@field tabs table<integer, boolean>
---@field token integer
---@field attempts integer

---@type table<string, SquawkerPendingBankReq>
local pendingRequestsByPeer = {}
local requestToken = 0

---@class SquawkerActiveBankSync
---@field guildKey string
---@field peerKeyLower string
---@field targetUpdatedAt integer
---@field pendingMoney boolean
---@field pendingTabs table<integer, boolean>
---@field expiresAt number

---@type table<string, SquawkerActiveBankSync>
local activeSyncsByPeer = {}

---@type { guildKey: string, updatedAt: integer, tabHashes: table<integer, string>, token: integer }?
local pendingMetaReply = nil
local metaReplyToken = 0

---@type table<string, number>
local responderCooldowns = {}
local lastProbeAt = 0

---@return integer
local function nowEpoch()
    return time and time() or 0
end

---@return number
local function nowMono()
    if GetTime then
        local ok, t = pcall(GetTime)
        if ok and not Util.HasSecret(t) and type(t) == "number" then
            return t
        end
    end
    return nowEpoch()
end

---@param guildKey string
local function notifyListeners(guildKey)
    for i = 1, #listeners do
        pcall(listeners[i], guildKey)
    end
end

---Registers a listener notified whenever a Guild Bank snapshot is updated via peer sync.
---@param fn fun(guildKey: string)
function GuildBankSync.RegisterListener(fn)
    if type(fn) ~= "function" then
        return
    end
    for i = 1, #listeners do
        if listeners[i] == fn then
            return
        end
    end
    table.insert(listeners, fn)
end

-- ============================================================================
-- Deterministic Hashing & Compact Wire Encoding (Lua 5.1 safe)
-- ============================================================================

---@param s string
---@return string
local function hashString32(s)
    local h = 5381
    for i = 1, #s do
        h = ((h * 33) + string.byte(s, i)) % 4294967296
    end
    return string.format("%08x", h)
end

---@param s? string|number
---@return string
local function esc(s)
    if s == nil then
        return ""
    end
    local str = tostring(s)
    return (str:gsub("[%%~;,\n\r|]", function(ch)
        return string.format("%%%02X", string.byte(ch))
    end))
end

---@param s? string
---@return string
local function unesc(s)
    if type(s) ~= "string" or s == "" then
        return ""
    end
    return (s:gsub("%%(%x%x)", function(hex)
        return string.char(tonumber(hex, 16) or 63)
    end))
end

---@param s string
---@param sep string
---@return string[]
local function splitPlain(s, sep)
    local out = {}
    if type(s) ~= "string" then
        return out
    end
    local start = 1
    while true do
        local idx = s:find(sep, start, true)
        if not idx then
            table.insert(out, s:sub(start))
            break
        end
        table.insert(out, s:sub(start, idx - 1))
        start = idx + #sep
    end
    return out
end

---Computes a deterministic 8-char hex revision hash for a single Guild Bank tab + its item logs.
---@param tab? SquawkerGuildBankTab
---@param itemLogs? SquawkerGuildBankLogEntry[]
---@return string
function GuildBankSync.ComputeTabHash(tab, itemLogs)
    if type(tab) ~= "table" then
        return "00000000"
    end
    local parts = {
        tostring(tab.index or 0),
        tostring(tab.name or ""),
        tostring(tab.icon or ""),
        tab.canView and "1" or "0",
    }
    local items = type(tab.items) == "table" and tab.items or {}
    local sorted = {}
    for i = 1, #items do
        sorted[i] = items[i]
    end
    table.sort(sorted, function(a, b)
        return (a.slot or 0) < (b.slot or 0)
    end)
    for i = 1, #sorted do
        local it = sorted[i]
        table.insert(parts, table.concat({
            tostring(it.slot or 0),
            tostring(it.itemID or 0),
            tostring(it.count or 0),
            tostring(it.link or it.name or ""),
        }, ":"))
    end
    if type(itemLogs) == "table" then
        local limit = math.min(#itemLogs, MAX_SYNC_ITEM_LOGS)
        for i = 1, limit do
            local entry = itemLogs[i]
            table.insert(parts, table.concat({
                tostring(entry.kind or ""),
                tostring(entry.playerName or ""),
                tostring(entry.count or 0),
                tostring(entry.itemLink or ""),
                tostring(entry.ageText or ""),
            }, ":"))
        end
    end
    return hashString32(table.concat(parts, "\31"))
end

---Computes a deterministic 8-char hex hash for the Guild Bank money log.
---@param moneyLog? SquawkerGuildBankMoneyLogEntry[]
---@return string
function GuildBankSync.ComputeMoneyLogHash(moneyLog)
    if type(moneyLog) ~= "table" or #moneyLog == 0 then
        return "00000000"
    end
    local parts = {}
    local limit = math.min(#moneyLog, MAX_SYNC_MONEY_LOGS)
    for i = 1, limit do
        local e = moneyLog[i]
        table.insert(parts, table.concat({
            tostring(e.kind or ""),
            tostring(e.playerName or ""),
            tostring(e.amount or 0),
            tostring(e.ageText or ""),
        }, ":"))
    end
    return hashString32(table.concat(parts, "\31"))
end

---Ensures `tabHashes` and `moneyLogHash` are populated on `snapshot`.
---@param snapshot SquawkerGuildBankSnapshot
---@return table<integer, string> tabHashes, string moneyLogHash
function GuildBankSync.EnsureHashes(snapshot)
    local tabHashes = {}
    local tabs = type(snapshot.tabs) == "table" and snapshot.tabs or {}
    local itemLogs = type(snapshot.itemLogs) == "table" and snapshot.itemLogs or {}
    for i = 1, #tabs do
        local t = tabs[i]
        if t and t.canView then
            tabHashes[i] = GuildBankSync.ComputeTabHash(t, itemLogs[i])
        else
            tabHashes[i] = "00000000"
        end
    end
    local moneyLogHash = GuildBankSync.ComputeMoneyLogHash(snapshot.moneyLog)
    snapshot.tabHashes = tabHashes
    snapshot.moneyLogHash = moneyLogHash
    return tabHashes, moneyLogHash
end

-- ============================================================================
-- Guild Membership, Permissions & Staleness Comparison
-- ============================================================================

---@return integer?
local function getLocalGuildRankIndex()
    if GetGuildInfo then
        local ok, _, _, rankIndex = pcall(GetGuildInfo, "player")
        if ok and not Util.HasSecret(rankIndex) and type(rankIndex) == "number" then
            return rankIndex
        end
    end
    return nil
end

---Verifies whether `senderKey` is a member of the local player's guild and returns their 0-based `rankIndex`.
---@param senderKey? string
---@return boolean isMember, integer? rankIndex
function GuildBankSync.GetGuildMemberRank(senderKey)
    if type(senderKey) ~= "string" or senderKey == "" or not (IsInGuild and IsInGuild()) then
        return false, nil
    end
    local normSender = Util.NormalizePlayer(senderKey):lower()
    local shortSender = Util.StripRealm(normSender):lower()

    if GetNumGuildMembers and GetGuildRosterInfo then
        local okNum, total = pcall(GetNumGuildMembers)
        if okNum and not Util.HasSecret(total) and type(total) == "number" and total > 0 then
            for i = 1, total do
                local okRow, fullName, _, rankIndex = pcall(GetGuildRosterInfo, i)
                if okRow and not Util.HasSecret(fullName, rankIndex) and type(fullName) == "string" and fullName ~= "" then
                    local normMember = Util.NormalizePlayer(fullName):lower()
                    if normMember == normSender or Util.StripRealm(normMember):lower() == shortSender then
                        return true, (type(rankIndex) == "number") and rankIndex or nil
                    end
                end
            end
        end
    end

    if ns.Actions and ns.Actions.GetOnlineGuildMembers then
        local members = ns.Actions.GetOnlineGuildMembers()
        if type(members) == "table" then
            for i = 1, #members do
                local m = members[i]
                if type(m) == "table" and type(m.key) == "string" then
                    local mKey = m.key:lower()
                    if mKey == normSender or (m.nameLower and m.nameLower == shortSender) then
                        return true, nil
                    end
                end
            end
        end
    end

    return false, nil
end

---Checks whether the current character is permitted to view `tabIndex`.
---Uses live `GetGuildBankTabInfo` first, then per-character/current-rank verified permissions from a prior local vault visit.
---Fails closed (`false`) when neither confirms access (never inherits permissions from another character's snapshot).
---@param tabIndex integer
---@param localSnap? SquawkerGuildBankSnapshot
---@return boolean
function GuildBankSync.CanLocalPlayerViewTab(tabIndex, localSnap)
    if type(tabIndex) ~= "number" or tabIndex < 1 or tabIndex > MAX_TABS then
        return false
    end
    if GetGuildBankTabInfo then
        local ok, name, _, isViewable = pcall(GetGuildBankTabInfo, tabIndex)
        if ok and not Util.HasSecret(name, isViewable) and type(name) == "string" and name ~= "" then
            return isViewable and true or false
        end
    end
    local selfGuid = Util.GetSelfGUID and Util.GetSelfGUID() or nil
    if type(selfGuid) == "string" and selfGuid ~= "" and type(localSnap) == "table" and type(localSnap.charPermissions) == "table" then
        local perm = localSnap.charPermissions[selfGuid]
        if type(perm) == "table" and type(perm.tabs) == "table" then
            local curRank = getLocalGuildRankIndex()
            if curRank == nil or perm.rankIndex == nil or perm.rankIndex == curRank then
                if type(perm.tabs[tabIndex]) == "boolean" then
                    return perm.tabs[tabIndex]
                end
            end
        end
    end
    return false
end

---Checks whether a guild member at 0-based `rankIndex` is permitted to view `tabIndex`.
---Fails closed (`false`) whenever the rank's permission cannot be confirmed.
---@param rankIndex? integer
---@param tabIndex integer
---@param localSnap? SquawkerGuildBankSnapshot
---@return boolean
function GuildBankSync.CanRankViewTab(rankIndex, tabIndex, localSnap)
    if type(rankIndex) ~= "number" or type(tabIndex) ~= "number" or tabIndex < 1 or tabIndex > MAX_TABS then
        return false
    end
    -- Rank 0 is Guild Master, who always has view access to all purchased guild bank tabs.
    if rankIndex == 0 then
        return true
    end
    local localRank = getLocalGuildRankIndex()
    if localRank ~= nil and rankIndex == localRank then
        return GuildBankSync.CanLocalPlayerViewTab(tabIndex, localSnap)
    end
    -- Read-only query via GuildControlSetRank + GetGuildBankTabPermissions (only when GuildControlUI is not open).
    local gcUI = _G["GuildControlUI"]
    local gcShown = (type(gcUI) == "table" and gcUI.IsShown) and gcUI:IsShown() or false
    if not gcShown and type(_G["GuildControlSetRank"]) == "function" and type(_G["GetGuildBankTabPermissions"]) == "function" then
        local okSet = pcall(_G["GuildControlSetRank"], rankIndex + 1)
        if okSet then
            local okPerm, isViewable = pcall(_G["GetGuildBankTabPermissions"], tabIndex)
            if okPerm and not Util.HasSecret(isViewable) then
                return isViewable and true or false
            end
        end
    end
    return false
end

---Returns true when `remoteUpdatedAt` is strictly newer than `localSnap` (guarding against bogus future clocks).
---@param localSnap? SquawkerGuildBankSnapshot
---@param remoteUpdatedAt? integer
---@return boolean
function GuildBankSync.IsRemoteNewer(localSnap, remoteUpdatedAt)
    if type(remoteUpdatedAt) ~= "number" or remoteUpdatedAt <= 0 then
        return false
    end
    local now = nowEpoch()
    if now > 0 and remoteUpdatedAt > (now + MAX_FUTURE_SKEW_SECONDS) then
        return false
    end
    if type(localSnap) ~= "table" then
        return true
    end
    return remoteUpdatedAt > (localSnap.updatedAt or 0)
end

---@param otherHashes? table<integer, string>
---@param myHashes? table<integer, string>
---@return boolean
local function hashesCoverAll(otherHashes, myHashes)
    if type(myHashes) ~= "table" then
        return true
    end
    for i = 1, MAX_TABS do
        local mine = myHashes[i]
        if type(mine) == "string" and mine ~= "" and mine ~= "00000000" then
            local theirs = type(otherHashes) == "table" and otherHashes[i] or nil
            if type(theirs) ~= "string" or theirs == "" or theirs == "00000000" then
                return false
            end
        end
    end
    return true
end

---Computes which parts of a remote Guild Bank metadata notice should be requested.
---Also allows equal-timestamp announcements that supply viewable tabs currently missing locally.
---@param localSnap? SquawkerGuildBankSnapshot
---@param remoteMeta SquawkerGuildBankMetaNotice
---@param canViewFn? fun(tabIndex: integer, snap?: SquawkerGuildBankSnapshot): boolean
---@return { needMoney: boolean, tabs: integer[] }?
function GuildBankSync.ComputeNeededParts(localSnap, remoteMeta, canViewFn)
    if type(remoteMeta) ~= "table" or type(remoteMeta.updatedAt) ~= "number" or remoteMeta.updatedAt <= 0 then
        return nil
    end
    local now = nowEpoch()
    if now > 0 and remoteMeta.updatedAt > (now + MAX_FUTURE_SKEW_SECONDS) then
        return nil
    end

    local isNewer = GuildBankSync.IsRemoteNewer(localSnap, remoteMeta.updatedAt)
    local isEqualTimestamp = (not isNewer) and (type(localSnap) == "table") and ((localSnap.updatedAt or 0) == remoteMeta.updatedAt)
    if not isNewer and not isEqualTimestamp then
        return nil
    end

    local checkView = canViewFn or GuildBankSync.CanLocalPlayerViewTab

    local localMoney = localSnap and localSnap.money or nil
    local localNumTabs = (localSnap and type(localSnap.tabs) == "table") and #localSnap.tabs or 0
    local localMoneyHash = (localSnap and localSnap.moneyLogHash)
        or (localSnap and GuildBankSync.ComputeMoneyLogHash(localSnap.moneyLog))
        or "00000000"
    local needMoney = isNewer and (
        (localSnap == nil)
        or (localMoney ~= remoteMeta.money)
        or (localNumTabs ~= remoteMeta.numTabs)
        or (localMoneyHash ~= remoteMeta.moneyLogHash)
    )

    local localHashes = (localSnap and localSnap.tabHashes) or nil
    if localSnap and not localHashes then
        localHashes = GuildBankSync.EnsureHashes(localSnap)
    end

    ---@type integer[]
    local neededTabs = {}
    for tabIdx = 1, math.min(MAX_TABS, remoteMeta.numTabs or 0) do
        local remoteHash = remoteMeta.tabHashes and remoteMeta.tabHashes[tabIdx] or nil
        if remoteHash and remoteHash ~= "" and remoteHash ~= "00000000" then
            if checkView(tabIdx, localSnap) then
                local localHash = localHashes and localHashes[tabIdx] or nil
                local missingLocally = (localHash == nil or localHash == "" or localHash == "00000000")
                if (isNewer and localHash ~= remoteHash) or (isEqualTimestamp and missingLocally) then
                    table.insert(neededTabs, tabIdx)
                end
            end
        end
    end

    if not needMoney and #neededTabs == 0 then
        return nil
    end
    return {
        needMoney = needMoney,
        tabs = neededTabs,
    }
end

-- ============================================================================
-- Serialization Helpers
-- ============================================================================

---@param snap SquawkerGuildBankSnapshot
---@return string
function GuildBankSync.EncodeMeta(snap)
    local tabHashes, moneyLogHash = GuildBankSync.EnsureHashes(snap)
    local numTabs = math.min(MAX_TABS, type(snap.tabs) == "table" and #snap.tabs or 0)
    local hashList = {}
    for i = 1, numTabs do
        hashList[i] = tabHashes[i] or "00000000"
    end
    return table.concat({
        esc(snap.guildKey),
        tostring(math.floor(snap.updatedAt or 0)),
        tostring(math.floor(snap.money or 0)),
        tostring(numTabs),
        esc(moneyLogHash),
        table.concat(hashList, ","),
    }, "~")
end

---@param payload string
---@return SquawkerGuildBankMetaNotice?
function GuildBankSync.DecodeMeta(payload)
    if type(payload) ~= "string" or payload == "" then
        return nil
    end
    local fields = splitPlain(payload, "~")
    if #fields < 6 then
        return nil
    end
    local guildKey = unesc(fields[1])
    local updatedAt = tonumber(fields[2])
    local money = tonumber(fields[3])
    local numTabs = tonumber(fields[4])
    local moneyLogHash = unesc(fields[5])
    if guildKey == "" or not updatedAt or not money or not numTabs then
        return nil
    end
    numTabs = math.max(0, math.min(MAX_TABS, math.floor(numTabs)))
    local rawHashes = (fields[6] ~= "") and splitPlain(fields[6], ",") or {}
    ---@type table<integer, string>
    local tabHashes = {}
    for i = 1, numTabs do
        tabHashes[i] = rawHashes[i] or "00000000"
    end
    return {
        guildKey = guildKey,
        updatedAt = math.floor(updatedAt),
        money = math.max(0, math.floor(money)),
        numTabs = numTabs,
        moneyLogHash = moneyLogHash,
        tabHashes = tabHashes,
    }
end

---@param snap SquawkerGuildBankSnapshot
---@return string
function GuildBankSync.EncodeMoneyTransfer(snap)
    local _, moneyLogHash = GuildBankSync.EnsureHashes(snap)
    local tabs = type(snap.tabs) == "table" and snap.tabs or {}
    local numTabs = math.min(MAX_TABS, #tabs)
    local tabMetaParts = {}
    for i = 1, numTabs do
        local t = tabs[i]
        table.insert(tabMetaParts, table.concat({
            tostring(i),
            esc(t and t.name or ("Tab " .. i)),
            esc(t and t.icon or ""),
        }, ";"))
    end
    local moneyLogParts = {}
    local mLog = type(snap.moneyLog) == "table" and snap.moneyLog or {}
    local limit = math.min(#mLog, MAX_SYNC_MONEY_LOGS)
    for i = 1, limit do
        local e = mLog[i]
        table.insert(moneyLogParts, table.concat({
            esc(e.kind or ""),
            esc(e.playerName or ""),
            tostring(math.floor(e.amount or 0)),
            esc(e.ageText or ""),
        }, ";"))
    end
    return table.concat({
        "M",
        esc(snap.guildKey),
        tostring(math.floor(snap.updatedAt or 0)),
        tostring(math.floor(snap.money or 0)),
        tostring(numTabs),
        esc(moneyLogHash),
        table.concat(tabMetaParts, ","),
        table.concat(moneyLogParts, ","),
    }, "~")
end

---@param snap SquawkerGuildBankSnapshot
---@param tabIdx integer
---@return string?
function GuildBankSync.EncodeTabTransfer(snap, tabIdx)
    local tabs = type(snap.tabs) == "table" and snap.tabs or {}
    local tab = tabs[tabIdx]
    if type(tab) ~= "table" or not tab.canView then
        return nil
    end
    local itemLogs = (type(snap.itemLogs) == "table" and snap.itemLogs[tabIdx]) or {}
    local tabHash = GuildBankSync.ComputeTabHash(tab, itemLogs)
    local itemParts = {}
    local items = type(tab.items) == "table" and tab.items or {}
    for i = 1, #items do
        local it = items[i]
        table.insert(itemParts, table.concat({
            tostring(it.slot or 0),
            tostring(it.itemID or 0),
            tostring(it.count or 1),
            tostring(it.quality or 1),
            esc(it.icon or ""),
            esc(it.name or ""),
            esc(it.link or ""),
        }, ";"))
    end
    local logParts = {}
    local limit = math.min(#itemLogs, MAX_SYNC_ITEM_LOGS)
    for i = 1, limit do
        local e = itemLogs[i]
        table.insert(logParts, table.concat({
            esc(e.kind or ""),
            esc(e.playerName or ""),
            tostring(e.count or 1),
            tostring(e.tab1 or ""),
            tostring(e.tab2 or ""),
            esc(e.ageText or ""),
            esc(e.itemLink or ""),
        }, ";"))
    end
    return table.concat({
        "T",
        esc(snap.guildKey),
        tostring(math.floor(snap.updatedAt or 0)),
        tostring(tabIdx),
        esc(tab.name or ("Tab " .. tabIdx)),
        esc(tab.icon or ""),
        esc(tabHash),
        table.concat(itemParts, ","),
        table.concat(logParts, ","),
    }, "~")
end

-- ============================================================================
-- Local Snapshot Access & Merge Helpers
-- ============================================================================

---@return string? guildKey, string? guildName, SquawkerGuildBankSnapshot? snap
local function getCurrentGuildBankState()
    if not (ns.Actions and ns.Actions.GetCurrentGuildKey) then
        return nil, nil, nil
    end
    local guildKey, guildName = ns.Actions.GetCurrentGuildKey()
    if not guildKey or not guildName then
        return nil, nil, nil
    end
    local snap = Store and Store.GetGuildBankSnapshot and Store.GetGuildBankSnapshot(guildKey) or nil
    return guildKey, guildName, snap
end

---@param guildKey string
---@param guildName string
---@param existing? SquawkerGuildBankSnapshot
---@param syncedBy string
---@return SquawkerGuildBankSnapshot
local function ensureMutableSnapshot(guildKey, guildName, existing, syncedBy)
    if type(existing) == "table" then
        existing.syncedBy = syncedBy
        existing.tabs = existing.tabs or {}
        existing.itemLogs = existing.itemLogs or {}
        existing.moneyLog = existing.moneyLog or {}
        existing.tabHashes = existing.tabHashes or {}
        return existing
    end
    return {
        guildKey = guildKey,
        guildName = guildName,
        updatedAt = 0,
        syncedBy = syncedBy,
        money = 0,
        tabs = {},
        itemLogs = {},
        moneyLog = {},
        tabHashes = {},
    }
end

---@param activeSync SquawkerActiveBankSync
---@param snap SquawkerGuildBankSnapshot
local function commitIfSyncComplete(activeSync, snap)
    if activeSync.pendingMoney or next(activeSync.pendingTabs) ~= nil then
        return
    end
    snap.updatedAt = math.max(snap.updatedAt or 0, activeSync.targetUpdatedAt)
    activeSyncsByPeer[activeSync.peerKeyLower] = nil
end

---@param peerKeyLower string
---@param guildKey string
---@param updatedAt integer
---@return SquawkerActiveBankSync?
local function getValidActiveSync(peerKeyLower, guildKey, updatedAt)
    local sync = activeSyncsByPeer[peerKeyLower]
    if not sync then
        return nil
    end
    if nowMono() > sync.expiresAt then
        activeSyncsByPeer[peerKeyLower] = nil
        return nil
    end
    if sync.guildKey ~= guildKey or sync.targetUpdatedAt ~= updatedAt then
        return nil
    end
    return sync
end

---@param fields string[]
---@param sender SquawkerCommSender
local function applyMoneyTransfer(fields, sender)
    if #fields < 8 then
        return
    end
    local guildKey = unesc(fields[2])
    local updatedAt = tonumber(fields[3])
    local money = tonumber(fields[4])
    local numTabs = tonumber(fields[5])
    local moneyLogHash = unesc(fields[6])
    if not updatedAt or not money or not numTabs then
        return
    end
    updatedAt = math.floor(updatedAt)

    local myGuildKey, myGuildName, existing = getCurrentGuildBankState()
    if not myGuildKey or not myGuildName or myGuildKey ~= guildKey then
        return
    end
    local now = nowEpoch()
    if now > 0 and updatedAt > (now + MAX_FUTURE_SKEW_SECONDS) then
        return
    end
    if existing and (existing.updatedAt or 0) > updatedAt then
        return
    end

    local activeSync = getValidActiveSync(sender.key:lower(), myGuildKey, updatedAt)
    if not activeSync or not activeSync.pendingMoney then
        return
    end

    local snap = ensureMutableSnapshot(myGuildKey, myGuildName, existing, sender.name)
    snap.money = math.max(0, math.floor(money))
    snap.moneyLogHash = moneyLogHash

    numTabs = math.max(0, math.min(MAX_TABS, math.floor(numTabs)))
    local tabMetaEntries = (fields[7] ~= "") and splitPlain(fields[7], ",") or {}
    for i = 1, #tabMetaEntries do
        local sub = splitPlain(tabMetaEntries[i], ";")
        local idx = tonumber(sub[1])
        if idx and idx >= 1 and idx <= numTabs then
            local tName = unesc(sub[2])
            local rawIcon = unesc(sub[3])
            local iconVal = tonumber(rawIcon) or (rawIcon ~= "" and rawIcon or nil)
            local canView = GuildBankSync.CanLocalPlayerViewTab(idx, existing)
            local prevTab = snap.tabs[idx]
            snap.tabs[idx] = {
                index = idx,
                name = (tName ~= "") and tName or ("Tab " .. idx),
                icon = iconVal,
                canView = canView,
                items = (canView and prevTab and prevTab.items) or {},
            }
            if not canView then
                snap.itemLogs[idx] = nil
            end
        end
    end
    while #snap.tabs > numTabs do
        table.remove(snap.tabs)
    end

    ---@type SquawkerGuildBankMoneyLogEntry[]
    local moneyLog = {}
    local rawLogs = (fields[8] ~= "") and splitPlain(fields[8], ",") or {}
    for i = 1, #rawLogs do
        local sub = splitPlain(rawLogs[i], ";")
        local kind = unesc(sub[1])
        if kind ~= "" then
            local pName = unesc(sub[2])
            table.insert(moneyLog, {
                kind = kind,
                playerName = (pName ~= "") and pName or nil,
                amount = math.max(0, math.floor(tonumber(sub[3]) or 0)),
                ageText = unesc(sub[4]),
            })
        end
    end
    snap.moneyLog = moneyLog

    activeSync.pendingMoney = false
    commitIfSyncComplete(activeSync, snap)

    if Store and Store.SaveGuildBankSnapshot then
        Store.SaveGuildBankSnapshot(myGuildKey, snap)
    end
    notifyListeners(myGuildKey)
end

---@param fields string[]
---@param sender SquawkerCommSender
local function applyTabTransfer(fields, sender)
    if #fields < 9 then
        return
    end
    local guildKey = unesc(fields[2])
    local updatedAt = tonumber(fields[3])
    local tabIdx = tonumber(fields[4])
    local tabName = unesc(fields[5])
    local rawIcon = unesc(fields[6])
    local tabHash = unesc(fields[7])
    if not updatedAt or not tabIdx then
        return
    end
    updatedAt = math.floor(updatedAt)
    tabIdx = math.floor(tabIdx)
    if tabIdx < 1 or tabIdx > MAX_TABS then
        return
    end

    local myGuildKey, myGuildName, existing = getCurrentGuildBankState()
    if not myGuildKey or not myGuildName or myGuildKey ~= guildKey then
        return
    end
    local now = nowEpoch()
    if now > 0 and updatedAt > (now + MAX_FUTURE_SKEW_SECONDS) then
        return
    end
    if existing and (existing.updatedAt or 0) > updatedAt then
        return
    end

    local activeSync = getValidActiveSync(sender.key:lower(), myGuildKey, updatedAt)
    if not activeSync or not activeSync.pendingTabs[tabIdx] then
        return
    end

    -- Defense-in-depth: never apply tab contents if current character cannot view this tab
    if not GuildBankSync.CanLocalPlayerViewTab(tabIdx, existing) then
        activeSync.pendingTabs[tabIdx] = nil
        return
    end

    local snap = ensureMutableSnapshot(myGuildKey, myGuildName, existing, sender.name)
    local iconVal = tonumber(rawIcon) or (rawIcon ~= "" and rawIcon or nil)

    ---@type SquawkerGuildBankItem[]
    local items = {}
    local rawItems = (fields[8] ~= "") and splitPlain(fields[8], ",") or {}
    for i = 1, #rawItems do
        local sub = splitPlain(rawItems[i], ";")
        local slot = tonumber(sub[1])
        local count = tonumber(sub[3])
        if slot and slot >= 1 and count and count > 0 then
            local itemID = tonumber(sub[2])
            local quality = tonumber(sub[4]) or 1
            local itIconRaw = unesc(sub[5])
            local itIcon = tonumber(itIconRaw) or (itIconRaw ~= "" and itIconRaw or nil)
            local itName = unesc(sub[6])
            local itLink = unesc(sub[7])
            table.insert(items, {
                slot = math.floor(slot),
                itemID = (itemID and itemID > 0) and math.floor(itemID) or nil,
                count = math.floor(count),
                quality = math.floor(quality),
                icon = itIcon,
                name = (itName ~= "") and itName or ("Item #" .. tostring(itemID or slot)),
                link = (itLink ~= "") and itLink or nil,
            })
        end
    end

    ---@type SquawkerGuildBankLogEntry[]
    local itemLogs = {}
    local rawLogs = (fields[9] ~= "") and splitPlain(fields[9], ",") or {}
    for i = 1, #rawLogs do
        local sub = splitPlain(rawLogs[i], ";")
        local kind = unesc(sub[1])
        if kind ~= "" then
            local pName = unesc(sub[2])
            local linkStr = unesc(sub[7])
            table.insert(itemLogs, {
                kind = kind,
                playerName = (pName ~= "") and pName or nil,
                count = math.max(1, math.floor(tonumber(sub[3]) or 1)),
                tab1 = tonumber(sub[4]),
                tab2 = tonumber(sub[5]),
                ageText = unesc(sub[6]),
                itemLink = (linkStr ~= "") and linkStr or nil,
            })
        end
    end

    for i = 1, tabIdx - 1 do
        if not snap.tabs[i] then
            snap.tabs[i] = {
                index = i,
                name = "Tab " .. tostring(i),
                canView = false,
                items = {},
            }
        end
    end
    snap.tabs[tabIdx] = {
        index = tabIdx,
        name = (tabName ~= "") and tabName or ("Tab " .. tabIdx),
        icon = iconVal,
        canView = true,
        items = items,
    }
    snap.itemLogs[tabIdx] = itemLogs
    snap.tabHashes[tabIdx] = (tabHash ~= "") and tabHash or GuildBankSync.ComputeTabHash(snap.tabs[tabIdx], itemLogs)

    activeSync.pendingTabs[tabIdx] = nil
    commitIfSyncComplete(activeSync, snap)

    if Store and Store.SaveGuildBankSnapshot then
        Store.SaveGuildBankSnapshot(myGuildKey, snap)
    end
    notifyListeners(myGuildKey)
end

-- ============================================================================
-- Public Sync Triggers & Comm Handlers
-- ============================================================================

---Broadcasts the current local Guild Bank snapshot metadata over `GUILD`.
---@param force? boolean
---@return boolean sent
function GuildBankSync.BroadcastSnapshot(force)
    if not (Comm and Comm.Send) or not (IsInGuild and IsInGuild()) then
        return false
    end
    local guildKey, _, snap = getCurrentGuildBankState()
    if not guildKey or not snap or not snap.updatedAt or snap.updatedAt <= 0 then
        return false
    end
    local payload = GuildBankSync.EncodeMeta(snap)
    local opts = force and { defer = true } or {
        throttleKey = "GBM|" .. guildKey,
        minInterval = META_BROADCAST_COOLDOWN,
        defer = true,
    }
    local sent = Comm.Send("GBM", payload, "GUILD", nil, opts)
    return sent and true or false
end

---Broadcasts a lightweight catch-up probe over `GUILD` so a guildmate with a newer snapshot can announce it.
---@return boolean sent
function GuildBankSync.RequestCatchup()
    if not (Comm and Comm.Send) or not (IsInGuild and IsInGuild()) then
        return false
    end
    local guildKey, _, snap = getCurrentGuildBankState()
    if not guildKey then
        return false
    end
    local now = nowMono()
    if lastProbeAt > 0 and (now - lastProbeAt) < PROBE_COOLDOWN then
        return false
    end
    lastProbeAt = now
    local localUpdatedAt = (snap and snap.updatedAt) or 0
    local sent = Comm.Send("GBQ", esc(guildKey) .. "~" .. tostring(math.floor(localUpdatedAt)), "GUILD", nil, {
        throttleKey = "GBQ|" .. guildKey,
        minInterval = PROBE_COOLDOWN,
    })
    return sent and true or false
end

---Called after login/reload to catch up from guildmates if in a guild.
function GuildBankSync.OnLogin()
    if not (IsInGuild and IsInGuild()) then
        return
    end
    GuildBankSync.RequestCatchup()
end

---@param guildKey string
---@param updatedAt integer
---@return boolean moneyAlreadyInFlight, table<integer, boolean> tabsAlreadyInFlight
local function collectInFlightParts(guildKey, updatedAt)
    local moneyCovered = false
    local tabsCovered = {}
    local now = nowMono()

    for _, req in pairs(pendingRequestsByPeer) do
        if req.guildKey == guildKey and req.updatedAt >= updatedAt then
            if req.needMoney then
                moneyCovered = true
            end
            for tabIdx in pairs(req.tabs) do
                tabsCovered[tabIdx] = true
            end
        end
    end
    for peerKey, sync in pairs(activeSyncsByPeer) do
        if now > sync.expiresAt then
            activeSyncsByPeer[peerKey] = nil
        elseif sync.guildKey == guildKey and sync.targetUpdatedAt >= updatedAt then
            if sync.pendingMoney then
                moneyCovered = true
            end
            for tabIdx in pairs(sync.pendingTabs) do
                tabsCovered[tabIdx] = true
            end
        end
    end
    return moneyCovered, tabsCovered
end

---@param payload string
---@param sender SquawkerCommSender
---@param channel string
local function onGuildBankMeta(payload, sender, channel)
    if channel ~= "GUILD" and channel ~= "WHISPER" then
        return
    end
    if channel == "WHISPER" and not GuildBankSync.GetGuildMemberRank(sender.key) then
        return
    end
    local meta = GuildBankSync.DecodeMeta(payload)
    if not meta then
        return
    end
    local guildKey, _, localSnap = getCurrentGuildBankState()
    if not guildKey or guildKey ~= meta.guildKey then
        return
    end

    -- Polite suppression: only suppress our pending GBM reply if the peer's announcement
    -- is at least as fresh AND covers every tab we can offer.
    if pendingMetaReply
        and pendingMetaReply.guildKey == guildKey
        and meta.updatedAt >= pendingMetaReply.updatedAt
        and hashesCoverAll(meta.tabHashes, pendingMetaReply.tabHashes)
    then
        pendingMetaReply = nil
        metaReplyToken = metaReplyToken + 1
    end

    local needed = GuildBankSync.ComputeNeededParts(localSnap, meta)
    if not needed then
        return
    end

    -- Only request parts not already covered by an in-flight request/sync at >= meta.updatedAt,
    -- allowing additional peers (e.g. officers) to supply tabs the first source lacked.
    local moneyCovered, tabsCovered = collectInFlightParts(guildKey, meta.updatedAt)
    local reqMoney = needed.needMoney and (not moneyCovered)
    local reqTabs = {}
    local reqTabSet = {}
    for i = 1, #needed.tabs do
        local tabIdx = needed.tabs[i]
        if not tabsCovered[tabIdx] then
            table.insert(reqTabs, tabIdx)
            reqTabSet[tabIdx] = true
        end
    end

    if not reqMoney and #reqTabs == 0 then
        return
    end

    local wantTokens = {}
    if reqMoney then
        table.insert(wantTokens, "M")
    end
    for i = 1, #reqTabs do
        table.insert(wantTokens, tostring(reqTabs[i]))
    end

    local peerLower = sender.key:lower()
    requestToken = requestToken + 1
    local myToken = requestToken
    ---@type SquawkerPendingBankReq
    local req = {
        guildKey = guildKey,
        peerKey = sender.key,
        updatedAt = meta.updatedAt,
        needMoney = reqMoney,
        tabs = reqTabSet,
        token = myToken,
        attempts = 0,
    }
    pendingRequestsByPeer[peerLower] = req

    local reqPayload = esc(guildKey) .. "~" .. tostring(meta.updatedAt) .. "~" .. table.concat(wantTokens, ",")
    local function sendRequest()
        local curReq = pendingRequestsByPeer[peerLower]
        if not curReq or curReq.token ~= myToken then
            return
        end
        local curKey, _, curSnap = getCurrentGuildBankState()
        if curKey ~= guildKey then
            pendingRequestsByPeer[peerLower] = nil
            return
        end
        -- Re-check that we still need at least one part from this peer
        local curNeeded = GuildBankSync.ComputeNeededParts(curSnap, meta)
        if not curNeeded then
            pendingRequestsByPeer[peerLower] = nil
            return
        end
        if not (Comm and Comm.Send) then
            pendingRequestsByPeer[peerLower] = nil
            return
        end

        curReq.attempts = curReq.attempts + 1
        local ok, reason = Comm.Send("GBR", reqPayload, "WHISPER", curReq.peerKey)
        if ok then
            pendingRequestsByPeer[peerLower] = nil
            activeSyncsByPeer[peerLower] = {
                guildKey = guildKey,
                peerKeyLower = peerLower,
                targetUpdatedAt = meta.updatedAt,
                pendingMoney = curReq.needMoney,
                pendingTabs = curReq.tabs,
                expiresAt = nowMono() + ACTIVE_SYNC_TTL_SECONDS,
            }
        elseif (reason == "rate_limited" or reason == "lockdown") and curReq.attempts < MAX_GBR_RETRIES and C_Timer and C_Timer.After then
            C_Timer.After(1.5, sendRequest)
        else
            pendingRequestsByPeer[peerLower] = nil
        end
    end

    if C_Timer and C_Timer.After then
        local jitter = REQUEST_JITTER_MIN + (math.random() * (REQUEST_JITTER_MAX - REQUEST_JITTER_MIN))
        C_Timer.After(jitter, sendRequest)
    else
        sendRequest()
    end
end

---@param payload string
---@param sender SquawkerCommSender
---@param channel string
local function onGuildBankQuery(payload, sender, channel)
    if channel ~= "GUILD" then
        return
    end
    local fields = splitPlain(payload, "~")
    if #fields < 2 then
        return
    end
    local guildKey = unesc(fields[1])
    local remoteUpdatedAt = tonumber(fields[2])
    if guildKey == "" or not remoteUpdatedAt then
        return
    end
    local myGuildKey, _, localSnap = getCurrentGuildBankState()
    if not myGuildKey or myGuildKey ~= guildKey or not localSnap then
        return
    end
    local localUpdatedAt = localSnap.updatedAt or 0
    if localUpdatedAt <= remoteUpdatedAt then
        return
    end

    local myHashes = GuildBankSync.EnsureHashes(localSnap)
    metaReplyToken = metaReplyToken + 1
    local myToken = metaReplyToken
    pendingMetaReply = {
        guildKey = myGuildKey,
        updatedAt = localUpdatedAt,
        tabHashes = myHashes,
        token = myToken,
    }

    local function sendReply()
        if not pendingMetaReply or pendingMetaReply.token ~= myToken then
            return
        end
        pendingMetaReply = nil
        GuildBankSync.BroadcastSnapshot(false)
    end

    if C_Timer and C_Timer.After then
        local jitter = REPLY_JITTER_MIN + (math.random() * (REPLY_JITTER_MAX - REPLY_JITTER_MIN))
        C_Timer.After(jitter, sendReply)
    else
        sendReply()
    end
end

---@param payload string
---@param sender SquawkerCommSender
---@param channel string
local function onGuildBankRequest(payload, sender, channel)
    if channel ~= "WHISPER" then
        return
    end
    if not Comm or (Comm.IsMessagingRestricted and Comm.IsMessagingRestricted()) then
        return
    end
    -- Authenticate requester as a current guild member and resolve their rank
    local isMember, requesterRank = GuildBankSync.GetGuildMemberRank(sender.key)
    if not isMember then
        return
    end

    local fields = splitPlain(payload, "~")
    if #fields < 3 then
        return
    end
    local guildKey = unesc(fields[1])
    local reqUpdatedAt = tonumber(fields[2])
    local wantRaw = fields[3]
    if guildKey == "" or not reqUpdatedAt or wantRaw == "" then
        return
    end

    local myGuildKey, _, localSnap = getCurrentGuildBankState()
    if not myGuildKey or myGuildKey ~= guildKey or not localSnap then
        return
    end
    if (localSnap.updatedAt or 0) < reqUpdatedAt then
        return
    end

    local now = nowMono()
    local senderKeyLower = sender.key:lower()
    local lastServed = responderCooldowns[senderKeyLower]
    if lastServed and (now - lastServed) < REQUEST_RESPONDER_COOLDOWN then
        return
    end
    responderCooldowns[senderKeyLower] = now

    local wants = splitPlain(wantRaw, ",")
    ---@type string[]
    local payloads = {}
    for i = 1, #wants do
        local token = wants[i]
        if token == "M" then
            table.insert(payloads, GuildBankSync.EncodeMoneyTransfer(localSnap))
        else
            local tabIdx = tonumber(token)
            if tabIdx and tabIdx >= 1 and tabIdx <= MAX_TABS then
                local idx = math.floor(tabIdx)
                if GuildBankSync.CanRankViewTab(requesterRank, idx, localSnap) then
                    local wire = GuildBankSync.EncodeTabTransfer(localSnap, idx)
                    if wire then
                        table.insert(payloads, wire)
                    end
                end
            end
        end
    end
    if #payloads == 0 then
        return
    end

    local targetPeer = sender.key
    local function sendPayloadAt(idx, retries)
        if idx > #payloads or not Comm or (Comm.IsMessagingRestricted and Comm.IsMessagingRestricted()) then
            return
        end
        local ok, reason = false, "unsupported"
        if Comm.Send then
            ok, reason = Comm.Send("GBT", payloads[idx], "WHISPER", targetPeer)
        end
        if not ok and reason == "rate_limited" and (retries or 0) < MAX_GBT_RETRIES then
            if C_Timer and C_Timer.After then
                C_Timer.After(0.6, function()
                    sendPayloadAt(idx, (retries or 0) + 1)
                end)
            end
            return
        end
        if idx < #payloads then
            if C_Timer and C_Timer.After then
                C_Timer.After(0.6, function()
                    sendPayloadAt(idx + 1, 0)
                end)
            else
                sendPayloadAt(idx + 1, 0)
            end
        end
    end
    sendPayloadAt(1, 0)
end

---@param payload string
---@param sender SquawkerCommSender
---@param channel string
local function onGuildBankTransfer(payload, sender, channel)
    if channel ~= "WHISPER" then
        return
    end
    if not GuildBankSync.GetGuildMemberRank(sender.key) then
        return
    end
    local fields = splitPlain(payload, "~")
    if #fields < 2 then
        return
    end
    local kind = fields[1]
    if kind == "M" then
        applyMoneyTransfer(fields, sender)
    elseif kind == "T" then
        applyTabTransfer(fields, sender)
    end
end

if Comm and Comm.RegisterHandler then
    Comm.RegisterHandler("GBM", onGuildBankMeta)
    Comm.RegisterHandler("GBQ", onGuildBankQuery)
    Comm.RegisterHandler("GBR", onGuildBankRequest)
    Comm.RegisterHandler("GBT", onGuildBankTransfer)
end

---Resets transient sync state (intended for unit tests).
function GuildBankSync.ResetState()
    pendingRequestsByPeer = {}
    requestToken = requestToken + 1
    activeSyncsByPeer = {}
    pendingMetaReply = nil
    metaReplyToken = metaReplyToken + 1
    responderCooldowns = {}
    lastProbeAt = 0
end
