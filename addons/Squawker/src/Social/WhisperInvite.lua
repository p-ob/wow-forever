---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store
local Safe = POBCore.Safe

---@class SquawkerWhisperInvite
local WhisperInvite = {}
ns.WhisperInvite = WhisperInvite

WhisperInvite.DEFAULT_KEYWORDS = { "inv", "invite", "+1" }

local INVITE_COOLDOWN_SECONDS = 15
local MAX_TRACKED_KEYS = 200

---@type table<string, number>
local lastInvitedAtByKey = {}

---@return number
local function getNow()
    return Safe.TryNumber(GetTime) or (time and time() or 0)
end

---@param now number
local function pruneCooldowns(now)
    local count = 0
    for _ in pairs(lastInvitedAtByKey) do
        count = count + 1
    end
    if count <= MAX_TRACKED_KEYS then
        return
    end
    for k, ts in pairs(lastInvitedAtByKey) do
        if (now - ts) >= INVITE_COOLDOWN_SECONDS then
            lastInvitedAtByKey[k] = nil
        end
    end
end

---@return string[]
local function getActiveKeywords()
    if Store.GetWhisperInviteKeywords then
        local list = Store.GetWhisperInviteKeywords()
        if type(list) == "table" then
            return list
        end
    end
    return WhisperInvite.DEFAULT_KEYWORDS
end

---@return "both"|"guild"|"friends"
local function getActiveScope()
    if Store.GetWhisperInviteScope then
        local scope = Store.GetWhisperInviteScope()
        if scope == "guild" or scope == "friends" then
            return scope
        end
    end
    return "both"
end

---@param text any
---@return boolean
function WhisperInvite.MatchesKeyword(text)
    local clean = Util.SafeString(text)
    if not clean then
        return false
    end
    local norm = Util.Trim(clean):lower()
    if norm == "" then
        return false
    end
    local keywords = getActiveKeywords()
    for i = 1, #keywords do
        local kw = keywords[i]
        if type(kw) == "string" and kw ~= "" and (norm == kw or norm == Util.Trim(kw):lower()) then
            return true
        end
    end
    return false
end

---@return boolean
function WhisperInvite.CanAutoInvite()
    if not (Store.GetWhisperInviteEnabled and Store.GetWhisperInviteEnabled()) then
        return false
    end
    if C_PartyInfo and C_PartyInfo.IsPartyFull and Safe.TryBool(C_PartyInfo.IsPartyFull) then
        return false
    end
    local inGroup = ((IsInRaid and IsInRaid()) or (IsInGroup and IsInGroup())) and true or false
    if inGroup then
        if C_PartyInfo and C_PartyInfo.CanInvite then
            if not Safe.TryBool(C_PartyInfo.CanInvite) then
                return false
            end
        else
            local isLeader = Safe.TryBool(UnitIsGroupLeader, "player")
            local isAssist = Safe.TryBool(UnitIsGroupAssistant, "player")
            if not isLeader and not isAssist then
                return false
            end
        end
    end
    return true
end

---@param playerKey string
---@param guid? string
---@return boolean
local function isAlreadyInGroup(playerKey, guid)
    if guid and C_PartyInfo and C_PartyInfo.IsGUIDInGroup and Safe.TryBool(C_PartyInfo.IsGUIDInGroup, guid) then
        return true
    end
    local activeParty = Store.GetActiveParty and Store.GetActiveParty() or nil
    if activeParty and type(activeParty.members) == "table" then
        local m = activeParty.members[playerKey]
        if m and not m.left then
            return true
        end
        local keyLower = playerKey:lower()
        for mKey, member in pairs(activeParty.members) do
            if type(member) == "table" and not member.left then
                if guid and member.guid == guid then
                    return true
                end
                if type(mKey) == "string" and mKey:lower() == keyLower then
                    return true
                end
            end
        end
    end
    return false
end

---@param playerKey string
---@param guid? string
---@return boolean
local function isGuildMate(playerKey, guid)
    if not (IsInGuild and IsInGuild()) then
        return false
    end
    if ns.Actions and ns.Actions.IsGuildMember and ns.Actions.IsGuildMember(playerKey, guid) then
        return true
    end
    if guid and Safe.TryBool(_G["IsGuildMember"], guid) then
        return true
    end
    return false
end

---@param playerKey string
---@param guid? string
---@return boolean
local function isFriend(playerKey, guid)
    if ns.Actions and ns.Actions.IsFriend then
        local info = guid and { guid = guid } or nil
        ---@diagnostic disable-next-line: missing-fields
        if ns.Actions.IsFriend(playerKey, info) then
            return true
        end
    end
    if guid and C_FriendList and Safe.TryBool(C_FriendList.IsFriend, guid) then
        return true
    end
    if guid and C_BattleNet then
        local ok, bnInfo = Safe.TryCall(C_BattleNet.GetAccountInfoByGUID, guid)
        if ok and type(bnInfo) == "table" then
            return true
        end
    end
    return false
end

---@param playerKey string
---@param guid? string
---@return boolean
local function isIgnored(playerKey, guid)
    if guid and C_FriendList and Safe.TryBool(C_FriendList.IsIgnoredByGuid, guid) then
        return true
    end
    if ns.Actions and ns.Actions.IsIgnored then
        local p = Store.GetPlayer and Store.GetPlayer(playerKey) or nil
        if ns.Actions.IsIgnored(playerKey, p) then
            return true
        end
    end
    if C_FriendList and C_FriendList.IsIgnored and Safe.TryBool(C_FriendList.IsIgnored, playerKey) then
        return true
    end
    return false
end

---@param text any
---@param playerName any
---@param guid any
---@return boolean invited
function WhisperInvite.OnWhisper(text, playerName, guid)
    if Safe.HasAnySecret(text, playerName, guid) then
        return false
    end
    if not (Store.GetWhisperInviteEnabled and Store.GetWhisperInviteEnabled()) then
        return false
    end
    if not WhisperInvite.MatchesKeyword(text) then
        return false
    end
    if not WhisperInvite.CanAutoInvite() then
        return false
    end
    if type(playerName) ~= "string" or playerName == "" then
        return false
    end

    local safeGuid = (type(guid) == "string" and guid ~= "") and guid or nil
    local playerKey, shortName = Util.NormalizePlayer(playerName)
    if type(playerKey) ~= "string" or playerKey == "" then
        return false
    end

    local selfInfo = safeGuid and { guid = safeGuid } or nil
    ---@diagnostic disable-next-line: missing-fields
    if Util.IsSelfPlayer(playerKey, selfInfo) then
        return false
    end
    if isIgnored(playerKey, safeGuid) then
        return false
    end
    if isAlreadyInGroup(playerKey, safeGuid) then
        return false
    end

    local scope = getActiveScope()
    local allowed = false
    if scope == "guild" then
        allowed = isGuildMate(playerKey, safeGuid)
    elseif scope == "friends" then
        allowed = isFriend(playerKey, safeGuid)
    else
        allowed = isGuildMate(playerKey, safeGuid) or isFriend(playerKey, safeGuid)
    end
    if not allowed then
        return false
    end

    local now = getNow()
    local cdKey = playerKey:lower()
    local prevAt = lastInvitedAtByKey[cdKey]
    if prevAt and (now - prevAt) < INVITE_COOLDOWN_SECONDS then
        return false
    end
    local hasInviteAction = (ns.Actions and ns.Actions.InvitePlayer)
        or (C_PartyInfo and C_PartyInfo.InviteUnit)
    if not hasInviteAction then
        return false
    end

    lastInvitedAtByKey[cdKey] = now
    pruneCooldowns(now)

    if ns.Actions and ns.Actions.InvitePlayer then
        local p = Store.GetPlayer and Store.GetPlayer(playerKey) or nil
        ns.Actions.InvitePlayer(playerKey, p)
    elseif C_PartyInfo and C_PartyInfo.InviteUnit then
        Safe.TryCall(C_PartyInfo.InviteUnit, playerName)
    end

    if Util.Print then
        Util.Print("Auto-invited " .. (shortName or playerKey) .. ".")
    end
    return true
end

---@param text any
---@param bnetKey any
---@param displayName any
---@param bnSenderID any
---@return boolean invited
function WhisperInvite.OnBNetWhisper(text, bnetKey, displayName, bnSenderID)
    if Safe.HasAnySecret(text, bnetKey, displayName, bnSenderID) then
        return false
    end
    if not (Store.GetWhisperInviteEnabled and Store.GetWhisperInviteEnabled()) then
        return false
    end
    if not WhisperInvite.MatchesKeyword(text) then
        return false
    end
    if not WhisperInvite.CanAutoInvite() then
        return false
    end

    local scope = getActiveScope()
    if scope == "guild" then
        return false
    end
    if type(bnetKey) ~= "string" or bnetKey == "" then
        return false
    end

    local now = getNow()
    local cdKey = "bnet:" .. bnetKey:lower()
    local prevAt = lastInvitedAtByKey[cdKey]
    if prevAt and (now - prevAt) < INVITE_COOLDOWN_SECONDS then
        return false
    end

    if not (ns.Actions and ns.Actions.InviteBNetFriend) then
        return false
    end

    -- Check online & same-flavor quietly before invoking InviteBNetFriend so we don't spam error text on offline/other-game friends
    if ns.Actions.GetBNetFriendInfo then
        local info = ns.Actions.GetBNetFriendInfo(bnetKey, bnSenderID)
        local ownProjectID = (type(_G["WOW_PROJECT_ID"]) == "number") and _G["WOW_PROJECT_ID"] or nil
        if not info or not info.isOnline
            or (info.clientProgram ~= "WoW" and info.clientProgram ~= "WoWC")
            or type(info.characterName) ~= "string" or info.characterName == ""
            or type(info.gameAccountID) ~= "number" or info.gameAccountID <= 0
        then
            return false
        end
        if ownProjectID and type(info.wowProjectID) == "number" and info.wowProjectID ~= ownProjectID then
            return false
        end
        local fullChar = info.characterName
        if type(fullChar) == "string" then
            if type(info.realmName) == "string" and info.realmName ~= "" and not fullChar:find("-", 1, true) then
                fullChar = fullChar .. "-" .. info.realmName:gsub("%s+", "")
            end
            local charKey = Util.NormalizePlayer(fullChar)
            if charKey and charKey ~= "" then
                if isIgnored(charKey, info.playerGuid) then
                    return false
                end
                if isAlreadyInGroup(charKey, info.playerGuid) then
                    return false
                end
            end
        end
    end

    lastInvitedAtByKey[cdKey] = now
    pruneCooldowns(now)

    local ok = ns.Actions.InviteBNetFriend(bnetKey, bnSenderID)
    if ok and Util.Print then
        local label = (type(displayName) == "string" and displayName ~= "") and displayName or bnetKey
        Util.Print("Auto-invited " .. label .. ".")
    end
    return ok and true or false
end

function WhisperInvite.ResetCooldowns()
    lastInvitedAtByKey = {}
end
