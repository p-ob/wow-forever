---@type string, YapperNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store

---@class YapperActions
local Actions = {}
ns.Actions = Actions

local WHO_TIMEOUT_SECONDS = 5

---@class YapperPendingWho
---@field playerKey string
---@field shortName string
---@field displayName string
---@field onComplete? fun(found: boolean, info?: WhoInfo)
---@field restoredFriends boolean

---@type YapperPendingWho?
local pendingWho = nil

---@type table<string, YapperFriendStatus>
local friendsByGuid = {}
---@type table<string, YapperFriendStatus>
local friendsByName = {}
---@type table<string, YapperFriendStatus>
local bnetFriendsByGuid = {}
---@type table<string, YapperFriendStatus>
local knownBNetByGuid = {}
---@type table<string, YapperBNetFriendInfo>
local bnetByKey = {}
---@type table<integer, YapperBNetFriendInfo>
local bnetById = {}
---@type table<string, boolean>
local guildOnlineByGuid = {}
---@type table<string, boolean>
local guildOnlineByName = {}
---@type table<string, number>
local recentOfflineByKey = {}

local RECENT_OFFLINE_TTL_SECONDS = 300
local FRIENDS_REFRESH_MIN_INTERVAL = 2.0
local lastFriendsRefreshTime = 0
local friendsRefreshPending = false
local friendsRefreshRunning = false

local function restoreFriendsWhoEvent()
    if pendingWho and not pendingWho.restoredFriends then
        pendingWho.restoredFriends = true
        if FriendsFrame and not InCombatLockdown() then
            FriendsFrame:RegisterEvent("WHO_LIST_UPDATE")
        end
    end
end

---@param nameOrKey string
---@return string
local function stripRealm(nameOrKey)
    local short = nameOrKey:match("^([^%-]+)%-")
    return short or nameOrKey
end

---@param unit UnitToken
---@param targetKey string
---@param targetShortLower string
---@param targetFirstLower? string
---@param targetGuid? string
---@return boolean
local function unitMatchesPlayer(unit, targetKey, targetShortLower, targetFirstLower, targetGuid)
    if not UnitExists or not UnitExists(unit) then
        return false
    end
    if type(targetGuid) == "string" and targetGuid ~= "" and UnitGUID then
        local uGuid = UnitGUID(unit)
        if not (hasanysecretvalues and hasanysecretvalues(uGuid)) and type(uGuid) == "string" and uGuid == targetGuid then
            return true
        end
    end
    local unitName, unitRealm = UnitName(unit)
    if hasanysecretvalues and hasanysecretvalues(unitName, unitRealm) then
        return false
    end
    if type(unitName) ~= "string" or unitName == "" then
        return false
    end
    local full = (type(unitRealm) == "string" and unitRealm ~= "") and (unitName .. "-" .. unitRealm) or unitName
    local normKey = Util.NormalizePlayer(full)
    if normKey:lower() == targetKey:lower() then
        return true
    end
    local unitLower = unitName:lower()
    if unitLower == targetShortLower then
        return true
    end
    -- WoW: Forever UnitName() often omits surnames (e.g. "Borin" vs "Borin Ironbrook")
    if targetFirstLower and targetFirstLower ~= "" and unitLower == targetFirstLower then
        return true
    end
    return false
end

---@param playerKey string
---@param displayName? string
---@param playerGuid? string
---@return UnitToken?
function Actions.FindUnitToken(playerKey, displayName, playerGuid)
    local targetShortLower = stripRealm(displayName or playerKey):lower()
    local targetFirstLower = targetShortLower:match("^(%S+)")

    local candidates = { "player", "target", "mouseover", "focus" }
    for i = 1, #candidates do
        if unitMatchesPlayer(candidates[i], playerKey, targetShortLower, targetFirstLower, playerGuid) then
            return candidates[i]
        end
    end

    if IsInRaid and IsInRaid() then
        for i = 1, 40 do
            local unit = "raid" .. i
            if unitMatchesPlayer(unit, playerKey, targetShortLower, targetFirstLower, playerGuid) then
                return unit
            end
        end
    elseif IsInGroup and IsInGroup() then
        for i = 1, 4 do
            local unit = "party" .. i
            if unitMatchesPlayer(unit, playerKey, targetShortLower, targetFirstLower, playerGuid) then
                return unit
            end
        end
    end

    return nil
end

---@param playerKey string
---@param player? YapperPlayer
function Actions.InspectPlayer(playerKey, player)
    local displayName = (player and player.name) or playerKey
    local unit = Actions.FindUnitToken(playerKey, displayName, player and player.guid)

    if unit == "player" then
        if ToggleCharacter then
            ToggleCharacter("PaperDollFrame")
        end
        return
    end

    if not unit then
        Util.Print("Target or stand near " .. Util.ColorizeName(displayName, player and player.class) .. " to inspect their character.")
        return
    end

    if CanInspect and not CanInspect(unit) then
        Util.Print(Util.ColorizeName(displayName, player and player.class) .. " is too far away to inspect.")
        return
    end

    if InspectUnit then
        InspectUnit(unit)
    end
end

---@param playerKey string
---@param player? YapperPlayer
function Actions.WhisperPlayer(playerKey, player)
    local target = (player and player.name) or playerKey
    if ChatFrame_SendTell then
        ChatFrame_SendTell(target)
    end
end

---@param playerKey string
---@param player? YapperPlayer
function Actions.InvitePlayer(playerKey, player)
    local target = (player and player.name) or playerKey
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        C_PartyInfo.InviteUnit(target)
    end
end

-- ============================================================================
-- Party Leader & Group Management Actions
-- ============================================================================

local LOOT_METHOD_LABELS = {
    [0] = "Free for All",
    [1] = "Round Robin",
    [2] = "Master Looter",
    [3] = "Group Loot",
    [4] = "Need Before Greed",
    [5] = "Personal Loot",
}

local LOOT_THRESHOLD_INFO = {
    [2] = { label = "Uncommon+", hex = "1eff00" },
    [3] = { label = "Rare+", hex = "0070dd" },
    [4] = { label = "Epic+", hex = "a335ee" },
    [5] = { label = "Legendary", hex = "ff8000" },
}

---@return boolean
function Actions.IsSelfGroupLeader()
    if UnitIsGroupLeader then
        return UnitIsGroupLeader("player") and true or false
    end
    return false
end

---@return boolean
function Actions.CanManageGroup()
    if Actions.IsSelfGroupLeader() then
        return true
    end
    if IsInRaid and IsInRaid() and UnitIsGroupAssistant then
        return UnitIsGroupAssistant("player") and true or false
    end
    return false
end

---@return integer methodId, string methodLabel, integer thresholdId, string thresholdLabel, string thresholdHex
function Actions.GetPartyLootSettings()
    local methodId = 3
    if C_PartyInfo and C_PartyInfo.GetLootMethod then
        local ok, m = pcall(C_PartyInfo.GetLootMethod)
        if ok and type(m) == "number" then
            methodId = m
        end
    end
    local thresholdId = 2
    local getThresh = _G["GetLootThreshold"]
    if type(getThresh) == "function" then
        local ok, t = pcall(getThresh)
        if ok and type(t) == "number" and LOOT_THRESHOLD_INFO[t] then
            thresholdId = t
        end
    end
    local tInfo = LOOT_THRESHOLD_INFO[thresholdId] or LOOT_THRESHOLD_INFO[2]
    return methodId, LOOT_METHOD_LABELS[methodId] or "Group Loot", thresholdId, tInfo.label, tInfo.hex
end

---@return { id: integer, label: string }[]
function Actions.GetAvailableLootMethodOptions()
    local out = {}
    if C_PartyInfo and C_PartyInfo.GetAvailableLootMethods then
        local ok, methods = pcall(C_PartyInfo.GetAvailableLootMethods)
        if ok and type(methods) == "table" and #methods > 0 then
            for i = 1, #methods do
                local id = methods[i]
                if type(id) == "number" and LOOT_METHOD_LABELS[id] then
                    table.insert(out, { id = id, label = LOOT_METHOD_LABELS[id] })
                end
            end
            if #out > 0 then
                return out
            end
        end
    end
    local defaults = { 3, 0, 1, 2, 4 }
    for i = 1, #defaults do
        local id = defaults[i]
        table.insert(out, { id = id, label = LOOT_METHOD_LABELS[id] })
    end
    return out
end

---@param methodId integer
---@param lootMasterName? string
---@return boolean
function Actions.SetPartyLootMethod(methodId, lootMasterName)
    if not Actions.IsSelfGroupLeader() then
        Util.Print("Only the group leader can change the loot method.")
        return false
    end
    if not (C_PartyInfo and C_PartyInfo.SetLootMethod) then
        return false
    end
    local master = lootMasterName
    if methodId == 2 and (type(master) ~= "string" or master == "") then
        master = (UnitName and UnitName("player")) or nil
    end
    local ok, res = pcall(C_PartyInfo.SetLootMethod, methodId, master)
    return ok and (res ~= false)
end

---@param threshold integer
---@return boolean
function Actions.SetPartyLootThreshold(threshold)
    if not Actions.IsSelfGroupLeader() then
        Util.Print("Only the group leader can change the loot threshold.")
        return false
    end
    local setThresh = _G["SetLootThreshold"]
    if type(setThresh) == "function" then
        local ok = pcall(setThresh, threshold)
        return ok and true or false
    end
    return false
end

---@param memberKey string
---@param memberName? string
---@param memberGuid? string
---@return boolean
function Actions.PromoteMemberToLeader(memberKey, memberName, memberGuid)
    if not Actions.IsSelfGroupLeader() then
        Util.Print("Only the group leader can promote a new leader.")
        return false
    end
    local unit = Actions.FindUnitToken(memberKey, memberName, memberGuid)
    local target = nil
    if unit and UnitName then
        local uName, uRealm = UnitName(unit)
        if not (hasanysecretvalues and hasanysecretvalues(uName, uRealm)) and type(uName) == "string" and uName ~= "" then
            target = (type(uRealm) == "string" and uRealm ~= "") and (uName .. "-" .. uRealm) or uName
        end
    end
    target = target or memberName or memberKey
    if C_PartyInfo and C_PartyInfo.PromoteToLeader then
        local ok = pcall(C_PartyInfo.PromoteToLeader, target)
        return ok and true or false
    end
    local legacyPromote = _G["PromoteToLeader"]
    if type(legacyPromote) == "function" then
        local ok = pcall(legacyPromote, target)
        return ok and true or false
    end
    return false
end

---@param memberKey string
---@param memberName? string
---@param memberGuid? string
---@param promote boolean
---@return boolean
function Actions.SetMemberAssistant(memberKey, memberName, memberGuid, promote)
    if not Actions.IsSelfGroupLeader() or not (IsInRaid and IsInRaid()) then
        return false
    end
    local unit = Actions.FindUnitToken(memberKey, memberName, memberGuid)
    local target = (unit and UnitName and UnitName(unit)) or memberName or memberKey
    if promote and C_PartyInfo and C_PartyInfo.PromoteToAssistant then
        local ok = pcall(C_PartyInfo.PromoteToAssistant, target)
        return ok and true or false
    elseif (not promote) and C_PartyInfo and C_PartyInfo.DemoteAssistant then
        local ok = pcall(C_PartyInfo.DemoteAssistant, target)
        return ok and true or false
    end
    return false
end

---@param memberKey string
---@param memberName? string
---@param memberGuid? string
---@param markerIndex integer 0 to clear, 1..8 for Star..Skull
---@return boolean
function Actions.SetMemberRaidMarker(memberKey, memberName, memberGuid, markerIndex)
    if not Actions.CanManageGroup() or not SetRaidTarget then
        return false
    end
    local unit = Actions.FindUnitToken(memberKey, memberName, memberGuid)
    if not unit then
        Util.Print("Could not resolve live group unit for " .. (memberName or memberKey) .. ".")
        return false
    end
    local ok = pcall(SetRaidTarget, unit, markerIndex)
    return ok and true or false
end

function Actions.DoReadyCheck()
    if not Actions.CanManageGroup() then
        Util.Print("Only the group leader or raid assistant can start a ready check.")
        return false
    end
    if C_PartyInfo and C_PartyInfo.DoReadyCheck then
        local ok = pcall(C_PartyInfo.DoReadyCheck)
        return ok and true or false
    end
    return false
end

---@param seconds integer
function Actions.DoPullCountdown(seconds)
    if not Actions.CanManageGroup() then
        Util.Print("Only the group leader or raid assistant can start a pull timer.")
        return false
    end
    if C_PartyInfo and C_PartyInfo.DoCountdown then
        local ok = pcall(C_PartyInfo.DoCountdown, seconds)
        return ok and true or false
    end
    return false
end

function Actions.ToggleRaidConversion()
    if not Actions.IsSelfGroupLeader() or not C_PartyInfo then
        return false
    end
    local inRaid = (IsInRaid and IsInRaid()) and true or false
    if inRaid and C_PartyInfo.ConvertToParty then
        local ok = pcall(C_PartyInfo.ConvertToParty)
        return ok and true or false
    elseif (not inRaid) and C_PartyInfo.ConvertToRaid then
        local ok = pcall(C_PartyInfo.ConvertToRaid)
        return ok and true or false
    end
    return false
end

function Actions.ResetAllInstances()
    if not Actions.IsSelfGroupLeader() and IsInGroup and IsInGroup() then
        Util.Print("Only the group leader can reset instances.")
        return false
    end
    if IsInInstance and IsInInstance() then
        Util.Print("Leave the instance before resetting instances.")
        return false
    end
    if ResetInstances then
        local ok = pcall(ResetInstances)
        if ok then
            Util.Print("Requested instance reset.")
            return true
        end
    end
    return false
end

function Actions.LeaveGroup()
    if C_PartyInfo and C_PartyInfo.LeaveParty then
        local ok = pcall(C_PartyInfo.LeaveParty)
        return ok and true or false
    end
    return false
end

---@param lineID? integer
---@return boolean
local function isReportableChatLine(lineID)
    if type(lineID) ~= "number" or lineID <= 0 then
        return false
    end
    if C_ChatInfo and C_ChatInfo.IsValidChatLine then
        return C_ChatInfo.IsValidChatLine(lineID) and true or false
    end
    return true
end

---@class YapperSendTarget
---@field label string
---@field chatType string
---@field target? string|integer
---@field colorHex string

---@param channelName string
---@return integer?
local function findJoinedChannelIndex(channelName)
    if not GetChannelList then
        return nil
    end
    local needle = channelName:lower()
    local list = { GetChannelList() }
    for i = 1, #list, 3 do
        local idx = list[i]
        local rawName = list[i + 1]
        if type(idx) == "number" and type(rawName) == "string" then
            local norm = Util.NormalizeChannelName(rawName, rawName):lower()
            if norm == needle or rawName:lower() == needle then
                return idx
            end
        end
    end
    return nil
end

---@param channelName string
---@return YapperJoinedChannelInfo?
function Actions.GetJoinedChannelInfo(channelName)
    if not GetChannelList or type(channelName) ~= "string" or channelName == "" then
        return nil
    end
    local needle = channelName:lower()
    local list = { GetChannelList() }
    for i = 1, #list, 3 do
        local idx = list[i]
        local rawName = list[i + 1]
        local disabled = list[i + 2]
        if type(idx) == "number" and type(rawName) == "string" and not disabled then
            local norm, _, shard = Util.ParseChannelInfo(rawName, rawName)
            if norm:lower() == needle or rawName:lower() == needle then
                return {
                    index = idx,
                    rawName = rawName,
                    shard = shard,
                }
            end
        end
    end
    return nil
end

---@return YapperSendTarget[]
function Actions.GetAvailableSendTargets()
    ---@type YapperSendTarget[]
    local targets = {
        { label = "Say", chatType = "SAY", colorHex = "f0f0f0" },
        { label = "Yell", chatType = "YELL", colorHex = "ff4c4c" },
    }

    local instanceCat = LE_PARTY_CATEGORY_INSTANCE or (Enum and Enum.PartyCategory and Enum.PartyCategory.Instance) or 2
    if IsInGroup and IsInGroup(instanceCat) then
        table.insert(targets, { label = "Instance", chatType = "INSTANCE_CHAT", colorHex = "ff7f00" })
    end
    if IsInRaid and IsInRaid() then
        table.insert(targets, { label = "Raid", chatType = "RAID", colorHex = "ff7f00" })
    elseif IsInGroup and IsInGroup() then
        table.insert(targets, { label = "Party", chatType = "PARTY", colorHex = "aaaaff" })
    end
    if IsInGuild and IsInGuild() then
        table.insert(targets, { label = "Guild", chatType = "GUILD", colorHex = "40ff40" })
    end

    if GetChannelList then
        local seen = {}
        local list = { GetChannelList() }
        for i = 1, #list, 3 do
            local idx = list[i]
            local rawName = list[i + 1]
            local disabled = list[i + 2]
            if type(idx) == "number" and type(rawName) == "string" and not disabled then
                local norm = Util.NormalizeChannelName(rawName, rawName)
                if not seen[norm] and not Util.IsHiddenAddonChannel(norm) then
                    seen[norm] = true
                    table.insert(targets, {
                        label = norm,
                        chatType = "CHANNEL",
                        target = norm,
                        colorHex = Util.GetChannelColor(norm),
                    })
                end
            end
        end
    end

    return targets
end

---@param message string
---@param chatType string
---@param target? string|integer
---@return boolean sent
function Actions.SendChat(message, chatType, target)
    local trimmed = Util.Trim(message)
    if trimmed == "" then
        return false
    end

    if trimmed:sub(1, 1) == "/" then
        Util.Print("Slash commands must be entered in WoW's default chat box.")
        return false
    end

    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        Util.Print("Chat messaging is currently restricted during this encounter.")
        return false
    end

    local resolvedTarget = target
    if chatType == "CHANNEL" and type(target) == "string" then
        local idx = findJoinedChannelIndex(target)
        if not idx then
            Util.Print("You are not currently in channel '" .. target .. "'.")
            return false
        end
        resolvedTarget = tostring(idx)
    end

    if C_ChatInfo and C_ChatInfo.SendChatMessage then
        C_ChatInfo.SendChatMessage(trimmed, chatType, nil, resolvedTarget and tostring(resolvedTarget) or nil)
        return true
    end
    return false
end

---@param playerKey string
---@param player? YapperPlayer
---@param text string
---@return boolean sent
function Actions.SendWhisper(playerKey, player, text)
    local recipient = (player and player.name) or playerKey
    return Actions.SendChat(text, "WHISPER", recipient)
end

local JOIN_CHANNEL_ALIASES = {
    LFG = "LookingForGroup",
    ["Trade (Services)"] = "Services",
    ["Trade (Local)"] = "TradeLocal",
}

---@param channelName string
---@return boolean requested
function Actions.JoinChannel(channelName)
    if type(channelName) ~= "string" or channelName == "" then
        return false
    end
    local joinTarget = JOIN_CHANNEL_ALIASES[channelName] or channelName
    if JoinPermanentChannel then
        local frameId = (DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.GetID and DEFAULT_CHAT_FRAME:GetID()) or 1
        JoinPermanentChannel(joinTarget, "", frameId, false)
    elseif JoinChannelByName then
        JoinChannelByName(joinTarget, "", (DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.GetID and DEFAULT_CHAT_FRAME:GetID()) or 1, false)
    else
        return false
    end
    Util.Print("Joining channel #" .. channelName .. "...")
    if C_Timer and C_Timer.After then
        C_Timer.After(0.6, function()
            if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.Refresh then
                ns.UI.ChatWindow.Refresh()
            end
        end)
    end
    return true
end

---@param playerKey string
---@param player? YapperPlayer
---@param msg? YapperMessage|YapperPartyMessage
function Actions.EchoChatLink(playerKey, player, msg)
    local displayName = (player and player.name) or playerKey
    local classFile = player and player.class or nil
    local colorized = Util.ColorizeName(displayName, classFile)

    local lineID = msg and Store.GetMessageLineID(msg) or nil
    local sourceMsg = msg
    if not lineID then
        local sessionLineID, sessionMsg = Store.GetSessionLineInfo(playerKey)
        lineID = sessionLineID
        if not sourceMsg then
            sourceMsg = sessionMsg
        end
    end

    local hasValidLine = isReportableChatLine(lineID)
    local linkTarget = hasValidLine
        and string.format("player:%s:%d", playerKey, lineID)
        or ("player:" .. playerKey)
    local playerLink = string.format("|H%s|h[%s]|h", linkTarget, colorized)

    if sourceMsg then
        local ts = Util.FormatMessageTimestamp(sourceMsg.t)
        local chan = (sourceMsg.c and Store.GetChannelName(sourceMsg.c)) or sourceMsg.chatType or "Party"
        local zone = sourceMsg.z and Store.GetZoneName(sourceMsg.z) or nil
        local chanLabel = zone and (chan .. " · " .. zone) or chan
        local chanColor = Util.GetChannelColor(chan)
        local suffix = hasValidLine
            and " |cff88cc88(right-click name to Report)|r"
            or " |cff8c96a6(older session — not reportable)|r"
        Util.Print(string.format(
            "|cff7c8798[%s]|r |cff%s[%s]|r %s: %s%s",
            ts,
            chanColor,
            chanLabel,
            playerLink,
            tostring(sourceMsg.m or ""),
            suffix
        ))
    else
        local suffix = hasValidLine
            and " — right-click name to Report."
            or " (no live chat line from this session to report)."
        Util.Print(playerLink .. suffix)
    end
    if Store.GetHideBlizzardChat and Store.GetHideBlizzardChat() and UIErrorsFrame and UIErrorsFrame.AddMessage then
        UIErrorsFrame:AddMessage("Echoed to Blizzard chat (unhide in Yapper Settings to view/Report).", 1, 0.84, 0.25)
    end
end

---@param playerKey string
---@param player? YapperPlayer
---@return boolean
function Actions.IsIgnored(playerKey, player)
    if not (C_FriendList and C_FriendList.IsIgnored) then
        return false
    end
    local displayName = (player and player.name) or playerKey
    if C_FriendList.IsIgnored(displayName) then
        return true
    end
    if displayName ~= playerKey and C_FriendList.IsIgnored(playerKey) then
        return true
    end
    return false
end

---@param playerKey string
---@param player? YapperPlayer
---@return boolean nowIgnored
function Actions.ToggleIgnore(playerKey, player)
    if not C_FriendList then
        return false
    end
    local displayName = (player and player.name) or playerKey
    if Actions.IsIgnored(playerKey, player) then
        if C_FriendList.DelIgnore then
            if not C_FriendList.DelIgnore(displayName) and displayName ~= playerKey then
                C_FriendList.DelIgnore(playerKey)
            end
        end
        Util.Print("Removed " .. Util.ColorizeName(displayName, player and player.class) .. " from ignore list.")
        return false
    end

    if C_FriendList.AddIgnore then
        C_FriendList.AddIgnore(displayName)
        Util.Print("Added " .. Util.ColorizeName(displayName, player and player.class) .. " to ignore list.")
        return true
    end
    return false
end

---@param bn? BNetAccountInfo
---@return YapperBNetFriendInfo?
local function extractBNetFriendInfo(bn)
    if type(bn) ~= "table" or type(bn.bnetAccountID) ~= "number" or bn.bnetAccountID <= 0 then
        return nil
    end
    local tag = (type(bn.battleTag) == "string" and bn.battleTag ~= "") and bn.battleTag or nil
    local accName = (type(bn.accountName) == "string" and bn.accountName ~= "") and bn.accountName or nil
    local note = (type(bn.note) == "string" and bn.note ~= "") and bn.note or nil
    if hasanysecretvalues and hasanysecretvalues(tag, accName, note) then
        return nil
    end

    local ga = (type(bn.gameAccountInfo) == "table") and bn.gameAccountInfo or nil
    local gameOnline = (ga and ga.isOnline) and true or false
    local isOnline = (not bn.appearOffline) and gameOnline

    local cleanDisplay = nil
    if accName and not accName:find("|K", 1, true) then
        cleanDisplay = accName
    elseif tag then
        cleanDisplay = tag:match("^([^#]+)") or tag
    end

    local rawClass = ga and rawget(ga, "classFilename") or nil
    if type(rawClass) ~= "string" or rawClass == "" then
        rawClass = (ga and type(ga.className) == "string" and ga.className ~= "")
            and ga.className:upper():gsub("%s+", "")
            or nil
    end

    local bnetKey = tag and tag:lower() or ("id:" .. tostring(bn.bnetAccountID))
    ---@type YapperBNetFriendInfo
    local info = {
        bnetKey = bnetKey,
        bnetAccountID = bn.bnetAccountID,
        battleTag = tag,
        accountName = accName,
        displayName = cleanDisplay or ("Battle.net #" .. tostring(bn.bnetAccountID)),
        isOnline = isOnline,
        isAFK = bn.isAFK and true or false,
        isDND = bn.isDND and true or false,
        note = note,
        clientProgram = ga and ga.clientProgram or nil,
        characterName = ga and ga.characterName or nil,
        classFilename = rawClass,
        areaName = ga and ga.areaName or nil,
        realmName = ga and (ga.realmDisplayName or ga.realmName) or nil,
        gameAccountID = ga and ga.gameAccountID or nil,
        richPresence = ga and ga.richPresence or nil,
    }
    return info
end

function Actions.RefreshFriendsCache()
    if friendsRefreshRunning then
        return
    end
    friendsRefreshRunning = true
    lastFriendsRefreshTime = (GetTime and GetTime()) or 0

    friendsByGuid = {}
    friendsByName = {}
    bnetFriendsByGuid = {}
    bnetByKey = {}
    bnetById = {}

    if C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex then
        local num = C_FriendList.GetNumFriends() or 0
        for i = 1, num do
            local info = C_FriendList.GetFriendInfoByIndex(i)
            if info and type(info.name) == "string" and info.name ~= "" then
                if not (hasanysecretvalues and hasanysecretvalues(info.name, info.guid, info.notes)) then
                    ---@type YapperFriendStatus
                    local status = {
                        isFriend = true,
                        isBNet = false,
                        online = info.connected and true or false,
                        note = (type(info.notes) == "string" and info.notes ~= "") and info.notes or nil,
                    }
                    if type(info.guid) == "string" and info.guid ~= "" then
                        friendsByGuid[info.guid] = status
                    end
                    local normKey, shortName = Util.NormalizePlayer(info.name)
                    friendsByName[normKey:lower()] = status
                    friendsByName[shortName:lower()] = status
                    friendsByName[info.name:lower()] = status
                end
            end
        end
    end

    if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendAccountInfo then
        local okNum, numBN = pcall(BNGetNumFriends)
        if okNum and type(numBN) == "number" and numBN > 0 then
            for i = 1, numBN do
                local okInfo, bn = pcall(C_BattleNet.GetFriendAccountInfo, i)
                if okInfo and bn then
                    local parsed = extractBNetFriendInfo(bn)
                    if parsed then
                        bnetByKey[parsed.bnetKey] = parsed
                        bnetById[parsed.bnetAccountID] = parsed

                        local ga = (type(bn.gameAccountInfo) == "table") and bn.gameAccountInfo or nil
                        local pGuid = ga and ga.playerGuid or nil
                        if type(pGuid) == "string" and pGuid ~= "" and not (hasanysecretvalues and hasanysecretvalues(pGuid)) then
                            ---@type YapperFriendStatus
                            local bnStatus = {
                                isFriend = true,
                                isBNet = true,
                                online = parsed.isOnline,
                                bnetOnline = parsed.isOnline,
                                bnetKey = parsed.bnetKey,
                                bnetCharacter = parsed.characterName,
                                note = parsed.note,
                                battleTag = parsed.battleTag,
                                accountName = parsed.accountName,
                            }
                            bnetFriendsByGuid[pGuid] = bnStatus
                            knownBNetByGuid[pGuid] = bnStatus
                            if Store.LinkPlayerToBNet then
                                Store.LinkPlayerToBNet(pGuid, parsed.bnetKey, parsed.battleTag, parsed.accountName)
                            end
                        end
                    end
                end
            end
        end
    end

    Actions.RefreshGuildCache()
    friendsRefreshRunning = false
end

function Actions.RefreshGuildCache()
    guildOnlineByGuid = {}
    guildOnlineByName = {}

    if not (IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo) then
        return
    end
    local okNum, total = pcall(GetNumGuildMembers)
    if not okNum or type(total) ~= "number" or total <= 0 then
        return
    end
    for i = 1, total do
        local okRow, fullName, _, _, _, _, _, _, _, online, _, _, _, _, _, _, _, guid = pcall(GetGuildRosterInfo, i)
        if okRow and type(fullName) == "string" and fullName ~= "" then
            if not (hasanysecretvalues and hasanysecretvalues(fullName, online, guid)) then
                local isOnline = online and true or false
                if type(guid) == "string" and guid ~= "" then
                    guildOnlineByGuid[guid] = isOnline
                end
                local normKey, shortName = Util.NormalizePlayer(fullName)
                guildOnlineByName[normKey:lower()] = isOnline
                guildOnlineByName[shortName:lower()] = isOnline
                guildOnlineByName[fullName:lower()] = isOnline
            end
        end
    end
end

---@param playerKey? string
function Actions.MarkPlayerRecentlyOffline(playerKey)
    if type(playerKey) ~= "string" or playerKey == "" then
        return
    end
    local now = (GetTime and GetTime()) or time()
    recentOfflineByKey[playerKey:lower()] = now
end

---@param playerKey? string
function Actions.ClearPlayerRecentlyOffline(playerKey)
    if type(playerKey) ~= "string" or playerKey == "" then
        return
    end
    recentOfflineByKey[playerKey:lower()] = nil
end

---@param text string
---@return boolean matched
function Actions.HandleSystemOfflineMessage(text)
    if type(text) ~= "string" or text == "" then
        return false
    end
    local pattern = "^No player named '([^']+)' is currently playing%.$"
    local errGlobal = _G["ERR_CHAT_PLAYER_NOT_FOUND_S"]
    if type(errGlobal) == "string" and errGlobal ~= "" then
        local escaped = errGlobal:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)")
        pattern = "^" .. escaped .. "$"
    end
    local missingName = text:match(pattern)
    if not missingName or missingName == "" then
        return false
    end
    local key = Store.FindPlayerByName and Store.FindPlayerByName(missingName) or nil
    if key then
        Actions.MarkPlayerRecentlyOffline(key)
        return true
    end
    local normKey = Util.NormalizePlayer(missingName)
    if normKey and normKey ~= "" then
        Actions.MarkPlayerRecentlyOffline(normKey)
        return true
    end
    return false
end

---@param onDone? fun()
function Actions.ScheduleFriendsCacheRefresh(onDone)
    if friendsRefreshPending then
        return
    end
    local now = (GetTime and GetTime()) or 0
    local elapsed = now - lastFriendsRefreshTime
    local delay = (elapsed >= FRIENDS_REFRESH_MIN_INTERVAL) and 0.25 or (FRIENDS_REFRESH_MIN_INTERVAL - elapsed)
    friendsRefreshPending = true
    if C_Timer and C_Timer.After then
        C_Timer.After(delay, function()
            friendsRefreshPending = false
            Actions.RefreshFriendsCache()
            if onDone then
                onDone()
            end
        end)
    else
        friendsRefreshPending = false
        Actions.RefreshFriendsCache()
        if onDone then
            onDone()
        end
    end
end

---@param bnetAccountID integer
---@param fallbackName? string
---@return string bnetKey, string displayName, string? battleTag
function Actions.ResolveBNetSender(bnetAccountID, fallbackName)
    local cached = bnetById[bnetAccountID]
    if not cached and C_BattleNet and C_BattleNet.GetAccountInfoByID then
        local ok, bn = pcall(C_BattleNet.GetAccountInfoByID, bnetAccountID)
        if ok and bn then
            cached = extractBNetFriendInfo(bn)
            if cached then
                bnetByKey[cached.bnetKey] = cached
                bnetById[cached.bnetAccountID] = cached
            end
        end
    end
    if cached then
        return cached.bnetKey, cached.displayName, cached.battleTag
    end
    local cleanFallback = (type(fallbackName) == "string" and fallbackName ~= "" and not fallbackName:find("|K", 1, true))
        and fallbackName
        or ("Battle.net #" .. tostring(bnetAccountID))
    return "id:" .. tostring(bnetAccountID), cleanFallback, nil
end

---@param bnetKey string
---@param fallbackAccountID? integer
---@return YapperBNetFriendInfo?
function Actions.GetBNetFriendInfo(bnetKey, fallbackAccountID)
    if type(bnetKey) == "string" and bnetByKey[bnetKey] then
        return bnetByKey[bnetKey]
    end
    if type(fallbackAccountID) == "number" and fallbackAccountID > 0 and bnetById[fallbackAccountID] then
        return bnetById[fallbackAccountID]
    end
    return nil
end

---@param bnetKey string
---@param text string
---@param fallbackAccountID? integer
---@return boolean sent
function Actions.SendBNetWhisper(bnetKey, text, fallbackAccountID)
    local trimmed = Util.Trim(text)
    if trimmed == "" then
        return false
    end
    if trimmed:sub(1, 1) == "/" then
        Util.Print("Slash commands must be entered in WoW's default chat box.")
        return false
    end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        Util.Print("Chat messaging is currently restricted during this encounter.")
        return false
    end

    local info = Actions.GetBNetFriendInfo(bnetKey, fallbackAccountID)
    local targetId = (info and info.bnetAccountID) or fallbackAccountID
    if type(targetId) ~= "number" or targetId <= 0 then
        Util.Print("Could not resolve Battle.net friend ID (friend may be offline).")
        return false
    end
    if info and not info.isOnline then
        Util.Print((info.displayName or bnetKey) .. " is currently offline on Battle.net.")
        return false
    end

    if C_BattleNet and C_BattleNet.SendWhisper then
        local ok, sent = pcall(C_BattleNet.SendWhisper, targetId, trimmed)
        if ok and sent ~= false then
            return true
        end
    end
    local legacySend = _G["BNSendWhisper"]
    if type(legacySend) == "function" then
        local ok = pcall(legacySend, targetId, trimmed)
        if ok then
            return true
        end
    end
    Util.Print("Unable to send Battle.net whisper.")
    return false
end

---@param bnetKey string
---@param fallbackAccountID? integer
---@return boolean invited
function Actions.InviteBNetFriend(bnetKey, fallbackAccountID)
    local info = Actions.GetBNetFriendInfo(bnetKey, fallbackAccountID)
    if not info or not info.isOnline or type(info.gameAccountID) ~= "number" or info.gameAccountID <= 0 then
        Util.Print("This Battle.net friend is not currently online in World of Warcraft.")
        return false
    end
    if C_BattleNet and C_BattleNet.InviteFriend then
        local ok = pcall(C_BattleNet.InviteFriend, info.gameAccountID)
        return ok and true or false
    end
    return false
end

---@param playerKey? string
---@param player? YapperPlayer
---@return YapperFriendStatus?
function Actions.GetFriendInfo(playerKey, player)
    -- Pure O(1) cache lookup (zero WoW API calls during UI rendering)
    local guid = player and player.guid or nil
    if type(guid) == "string" and guid ~= "" then
        local cached = friendsByGuid[guid]
        if cached then
            return cached
        end
        local bnetOnline = bnetFriendsByGuid[guid]
        if bnetOnline then
            return bnetOnline
        end
    end

    if type(playerKey) == "string" and playerKey ~= "" then
        local byKey = friendsByName[playerKey:lower()]
        if byKey then
            return byKey
        end
        local short = stripRealm(playerKey):lower()
        if friendsByName[short] then
            return friendsByName[short]
        end
    end

    if player and type(player.name) == "string" and player.name ~= "" then
        local byDisplay = friendsByName[player.name:lower()]
        if byDisplay then
            return byDisplay
        end
    end

    -- Persisted or session-remembered Battle.net friend link (survives relogs while BNet friend is offline or on an alt)
    local persistedBNetKey = player and player.bnetKey or nil
    local prevBNet = (type(guid) == "string" and guid ~= "") and knownBNetByGuid[guid] or nil
    local bnetKey = persistedBNetKey or (prevBNet and prevBNet.bnetKey) or nil
    if bnetKey or prevBNet then
        local liveBN = bnetKey and bnetByKey[bnetKey] or nil
        local bnetOnline = (liveBN and liveBN.isOnline) and true or false
        local charOnline = false
        if bnetOnline and liveBN and type(liveBN.characterName) == "string" and liveBN.characterName ~= "" then
            local pName = (player and player.name) or (type(playerKey) == "string" and stripRealm(playerKey)) or nil
            if pName and liveBN.characterName:lower() == pName:lower() then
                charOnline = true
            end
        end
        return {
            isFriend = true,
            isBNet = true,
            online = charOnline,
            bnetOnline = bnetOnline,
            bnetKey = bnetKey,
            bnetCharacter = liveBN and liveBN.characterName or nil,
            note = (liveBN and liveBN.note) or (prevBNet and prevBNet.note) or nil,
            battleTag = (liveBN and liveBN.battleTag) or (player and player.bnetBattleTag) or (prevBNet and prevBNet.battleTag) or nil,
            accountName = (liveBN and liveBN.accountName) or (player and player.bnetAccountName) or (prevBNet and prevBNet.accountName) or nil,
        }
    end

    return nil
end

---@param playerKey? string
---@param player? YapperPlayer
---@return YapperPlayerPresence
function Actions.GetPlayerPresence(playerKey, player)
    local friendInfo = Actions.GetFriendInfo(playerKey, player)

    -- 1. Active Party / Raid connection state
    local activeParty = Store.GetActiveParty and Store.GetActiveParty() or nil
    if activeParty and type(activeParty.members) == "table" and type(playerKey) == "string" then
        local m = activeParty.members[playerKey]
        if m and not m.left then
            if m.offline then
                return {
                    status = "offline",
                    isLive = true,
                    friendInfo = friendInfo,
                    bnetOnline = friendInfo and friendInfo.bnetOnline or nil,
                    bnetKey = friendInfo and friendInfo.bnetKey or nil,
                    bnetCharacter = friendInfo and friendInfo.bnetCharacter or nil,
                    detail = "Disconnected from group",
                }
            end
            return {
                status = "online",
                isLive = true,
                friendInfo = friendInfo,
                bnetOnline = friendInfo and friendInfo.bnetOnline or nil,
                bnetKey = friendInfo and friendInfo.bnetKey or nil,
                bnetCharacter = friendInfo and friendInfo.bnetCharacter or nil,
            }
        end
    end

    -- 2. In-game Friend or Battle.net Friend (including persisted BNet character link)
    if friendInfo then
        if friendInfo.online then
            return {
                status = "online",
                isLive = true,
                friendInfo = friendInfo,
                bnetOnline = friendInfo.bnetOnline,
                bnetKey = friendInfo.bnetKey,
                bnetCharacter = friendInfo.bnetCharacter,
            }
        end
        local detail = "Offline"
        if friendInfo.isBNet and friendInfo.bnetOnline then
            if friendInfo.bnetCharacter and friendInfo.bnetCharacter ~= "" then
                detail = "Offline · Playing " .. friendInfo.bnetCharacter
            else
                detail = "Offline · Online on Battle.net"
            end
        end
        return {
            status = "offline",
            isLive = true,
            friendInfo = friendInfo,
            bnetOnline = friendInfo.bnetOnline,
            bnetKey = friendInfo.bnetKey,
            bnetCharacter = friendInfo.bnetCharacter,
            detail = detail,
        }
    end

    -- 3. Guild roster online/offline cache
    local guildOnline = nil
    local guid = player and player.guid or nil
    if type(guid) == "string" and guid ~= "" and guildOnlineByGuid[guid] ~= nil then
        guildOnline = guildOnlineByGuid[guid]
    elseif type(playerKey) == "string" and playerKey ~= "" then
        local keyLower = playerKey:lower()
        if guildOnlineByName[keyLower] ~= nil then
            guildOnline = guildOnlineByName[keyLower]
        else
            local shortLower = stripRealm(playerKey):lower()
            if guildOnlineByName[shortLower] ~= nil then
                guildOnline = guildOnlineByName[shortLower]
            end
        end
    end
    if guildOnline == nil and player and type(player.name) == "string" and player.name ~= "" then
        local dispLower = player.name:lower()
        if guildOnlineByName[dispLower] ~= nil then
            guildOnline = guildOnlineByName[dispLower]
        end
    end
    if guildOnline ~= nil then
        return {
            status = guildOnline and "online" or "offline",
            isLive = true,
            isGuild = true,
            detail = guildOnline and "Online (Guild)" or "Offline (Guild)",
        }
    end

    -- 4. Temporary offline signal from a recent /who miss or bounced whisper
    if type(playerKey) == "string" and playerKey ~= "" then
        local markedAt = recentOfflineByKey[playerKey:lower()]
        if markedAt then
            local now = (GetTime and GetTime()) or time()
            if (now - markedAt) <= RECENT_OFFLINE_TTL_SECONDS then
                return {
                    status = "offline",
                    isLive = false,
                    detail = "Not currently online",
                }
            else
                recentOfflineByKey[playerKey:lower()] = nil
            end
        end
    end

    return {
        status = "unknown",
        isLive = false,
    }
end

---@param playerKey? string
---@param player? YapperPlayer
---@return boolean
function Actions.IsFriend(playerKey, player)
    return Actions.GetFriendInfo(playerKey, player) ~= nil
end

---@param info? YapperFriendStatus
---@return string
function Actions.FormatFriendTag(info)
    if not info then
        return ""
    end
    if info.isBNet then
        return "|cff52c8ff[BNet]|r"
    end
    return "|cff55e68a[Friend]|r"
end

---@param info? YapperFriendStatus
---@return string
function Actions.FormatFriendPip(info)
    if not info then
        return ""
    end
    if info.isBNet then
        return "|cff52c8ff*|r "
    end
    return "|cff55e68a*|r "
end

---@return boolean
function Actions.IsWhoPending()
    return pendingWho ~= nil
end

---@param playerKey string
---@param player? YapperPlayer
---@param onComplete? fun(found: boolean, info?: WhoInfo)
---@return boolean started
function Actions.LookupWho(playerKey, player, onComplete)
    if not (C_FriendList and C_FriendList.SendWho) then
        return false
    end
    if pendingWho then
        Util.Print("A /who lookup is already in progress, please wait a moment.")
        return false
    end

    local displayName = (player and player.name) or playerKey
    local shortName = stripRealm(displayName)

    local suppressedFriends = false
    if FriendsFrame and not FriendsFrame:IsShown() and not InCombatLockdown() then
        FriendsFrame:UnregisterEvent("WHO_LIST_UPDATE")
        suppressedFriends = true
    end

    pendingWho = {
        playerKey = playerKey,
        shortName = shortName,
        displayName = displayName,
        onComplete = onComplete,
        restoredFriends = not suppressedFriends,
    }

    if C_FriendList.SetWhoToUi then
        C_FriendList.SetWhoToUi(true)
    end
    C_FriendList.SendWho('n-"' .. shortName .. '"')

    local request = pendingWho
    if C_Timer and C_Timer.After then
        C_Timer.After(WHO_TIMEOUT_SECONDS, function()
            if pendingWho == request then
                restoreFriendsWhoEvent()
                pendingWho = nil
                if request.onComplete then
                    request.onComplete(false, nil)
                end
            end
        end)
    end

    return true
end

function Actions.OnWhoListUpdate()
    if not pendingWho or not C_FriendList then
        return
    end

    local request = pendingWho
    restoreFriendsWhoEvent()
    pendingWho = nil

    local numResults = C_FriendList.GetNumWhoResults and C_FriendList.GetNumWhoResults() or 0
    local needleShort = request.shortName:lower()
    local needleKey = request.playerKey:lower()

    ---@type WhoInfo?
    local matched = nil
    for i = 1, numResults do
        local info = C_FriendList.GetWhoInfo(i)
        if info and type(info.fullName) == "string" then
            local fullLower = info.fullName:lower()
            local shortLower = stripRealm(info.fullName):lower()
            if fullLower == needleKey or shortLower == needleShort then
                matched = info
                break
            end
        end
    end

    if matched then
        Actions.ClearPlayerRecentlyOffline(request.playerKey)
        Store.UpdatePlayerWhoInfo(request.playerKey, {
            level = matched.level,
            guild = matched.fullGuildName,
            area = matched.area,
            class = matched.filename,
            localizedClass = matched.classStr,
            localizedRace = matched.raceStr,
            sex = matched.gender,
        })
        if request.onComplete then
            request.onComplete(true, matched)
        end
    else
        Actions.MarkPlayerRecentlyOffline(request.playerKey)
        Util.Print(request.displayName .. " was not found online via /who (offline or opposite faction).")
        if request.onComplete then
            request.onComplete(false, nil)
        end
    end
end

-- ============================================================================
-- Blizzard Chat Config Audit, One-Click Fix, and Taint-Free Hide/Show
-- ============================================================================

local RECOMMENDED_BLIZZ_MESSAGES = {
    { group = "SAY", label = "Say" },
    { group = "YELL", label = "Yell" },
    { group = "WHISPER", label = "Whisper" },
    { group = "BN_WHISPER", label = "BNet" },
    { group = "PARTY", label = "Party" },
    { group = "GUILD", label = "Guild", requireGuild = true },
    { group = "LOOT", label = "Loot" },
}

---@return YapperChatConfigAudit
function Actions.AuditBlizzardChatConfig()
    ---@type YapperChatConfigAudit
    local audit = {
        hasIssues = false,
        missingMessages = {},
        missingMessageGroups = {},
        missingChannels = {},
        summary = "",
    }

    local getWinMsgs = _G["GetChatWindowMessages"]

    -- 1. Check message types enabled in Blizzard's General tab (ChatFrame1)
    if type(getWinMsgs) == "function" then
        local ok, msgs = pcall(function() return { getWinMsgs(1) } end)
        if ok and type(msgs) == "table" and #msgs > 0 then
            local enabled = {}
            for i = 1, #msgs do
                if type(msgs[i]) == "string" then
                    enabled[msgs[i]:upper()] = true
                end
            end
            local inGuild = (IsInGuild and IsInGuild()) and true or false
            for i = 1, #RECOMMENDED_BLIZZ_MESSAGES do
                local req = RECOMMENDED_BLIZZ_MESSAGES[i]
                if (not req.requireGuild or inGuild) and not enabled[req.group] then
                    table.insert(audit.missingMessages, req.label)
                    table.insert(audit.missingMessageGroups, req.group)
                end
            end
        end
    end

    -- 2. Check core server channels (General when outside an instance)
    local inInst = (IsInInstance and select(1, IsInInstance())) and true or false
    if not inInst and GetChannelList then
        local list = { GetChannelList() }
        local joined = {}
        for i = 1, #list, 3 do
            local rawName = list[i + 1]
            local disabled = list[i + 2]
            if type(rawName) == "string" and not disabled then
                local norm = Util.NormalizeChannelName(rawName, rawName):lower()
                joined[norm] = true
            end
        end

        if #list > 0 and not joined["general"] then
            table.insert(audit.missingChannels, "General")
        end
    end

    local allLabels = {}
    for i = 1, #audit.missingChannels do
        table.insert(allLabels, "#" .. audit.missingChannels[i])
    end
    for i = 1, #audit.missingMessages do
        table.insert(allLabels, audit.missingMessages[i])
    end

    if #allLabels > 0 then
        audit.hasIssues = true
        local preview = {}
        for i = 1, math.min(#allLabels, 5) do
            preview[i] = allLabels[i]
        end
        local extra = (#allLabels > 5) and (" +" .. (#allLabels - 5)) or ""
        audit.summary = "Blizzard General chat missing: " .. table.concat(preview, ", ") .. extra
    end

    return audit
end

---@return boolean fixedAny
function Actions.FixBlizzardChatConfig()
    local audit = Actions.AuditBlizzardChatConfig()
    if not audit.hasIssues then
        return false
    end

    local addMsgs = _G["AddChatWindowMessages"]
    local addChan = _G["AddChatWindowChannel"]
    local changed = false

    if type(addMsgs) == "function" then
        for i = 1, #audit.missingMessageGroups do
            local grp = audit.missingMessageGroups[i]
            pcall(addMsgs, 1, grp)
            if grp == "PARTY" then
                pcall(addMsgs, 1, "PARTY_LEADER")
                pcall(addMsgs, 1, "INSTANCE_CHAT")
                pcall(addMsgs, 1, "INSTANCE_CHAT_LEADER")
                pcall(addMsgs, 1, "RAID")
                pcall(addMsgs, 1, "RAID_LEADER")
            elseif grp == "WHISPER" then
                pcall(addMsgs, 1, "WHISPER_INFORM")
            elseif grp == "BN_WHISPER" then
                pcall(addMsgs, 1, "BN_WHISPER_INFORM")
            end
            changed = true
        end
    end

    for i = 1, #audit.missingChannels do
        local chName = audit.missingChannels[i]
        if JoinPermanentChannel then
            pcall(JoinPermanentChannel, chName, "", 1, false)
            changed = true
        elseif JoinChannelByName then
            pcall(JoinChannelByName, chName, "", 1, false)
            changed = true
        end
        if type(addChan) == "function" then
            pcall(addChan, 1, chName)
            changed = true
        end
    end

    if changed then
        Util.Print("Restored recommended channels & message types on Blizzard General chat.")
        if C_Timer and C_Timer.After then
            C_Timer.After(0.5, function()
                if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.Refresh then
                    ns.UI.ChatWindow.Refresh()
                end
                if ns.UI and ns.UI.SettingsWindow and ns.UI.SettingsWindow.Refresh then
                    ns.UI.SettingsWindow.Refresh()
                end
            end)
        end
    end
    return changed
end

local blizzChatHooksInstalled = false
local applyingBlizzChatVis = false

---@param frame any
---@param hidden boolean
---@param toggleHyperlinks? boolean
local function setBlizzFrameHidden(frame, hidden, toggleHyperlinks)
    if not frame or type(frame) ~= "table" then
        return
    end
    if frame.SetAlpha then
        frame:SetAlpha(hidden and 0 or 1)
    end
    if frame.EnableMouse then
        frame:EnableMouse(not hidden)
    end
    if toggleHyperlinks and frame.SetHyperlinksEnabled then
        frame:SetHyperlinksEnabled(not hidden)
    end
end

function Actions.ApplyBlizzardChatVisibility()
    if applyingBlizzChatVis then
        return
    end
    applyingBlizzChatVis = true
    local hidden = Store.GetHideBlizzardChat()

    local maxWindows = tonumber(_G["NUM_CHAT_WINDOWS"]) or 10
    for i = 1, maxWindows do
        local cf = _G["ChatFrame" .. i]
        if cf then
            setBlizzFrameHidden(cf, hidden, true)
            local eb = _G["ChatFrame" .. i .. "EditBox"]
            if eb and eb.SetIgnoreParentAlpha then
                eb:SetIgnoreParentAlpha(hidden and true or false)
            end
        end
        setBlizzFrameHidden(_G["ChatFrame" .. i .. "Tab"], hidden, false)
        setBlizzFrameHidden(_G["ChatFrame" .. i .. "ButtonFrame"], hidden, false)
    end

    setBlizzFrameHidden(_G["GeneralDockManager"], hidden, false)
    setBlizzFrameHidden(_G["QuickJoinToastButton"], hidden, false)
    setBlizzFrameHidden(_G["ChatFrameMenuButton"], hidden, false)
    setBlizzFrameHidden(_G["ChatFrameChannelButton"], hidden, false)

    if hidden and not blizzChatHooksInstalled and hooksecurefunc then
        blizzChatHooksInstalled = true
        local function reassertHidden()
            if Store.GetHideBlizzardChat() and not applyingBlizzChatVis then
                Actions.ApplyBlizzardChatVisibility()
            end
        end
        if _G["FCF_FadeInChatFrame"] then
            hooksecurefunc("FCF_FadeInChatFrame", reassertHidden)
        end
        if _G["FCF_FadeOutChatFrame"] then
            hooksecurefunc("FCF_FadeOutChatFrame", reassertHidden)
        end
        if _G["FCFTab_UpdateAlpha"] then
            hooksecurefunc("FCFTab_UpdateAlpha", reassertHidden)
        end
    end

    applyingBlizzChatVis = false
end
