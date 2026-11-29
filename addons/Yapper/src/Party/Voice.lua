---@type string, YapperNS
local _, ns = ...

---@type YapperActions
local Actions = ns.Actions or {}
ns.Actions = Actions

-- Runtime caches for the active party voice channel
---@type integer?
local cachedChannelID = nil
---@type table<string, integer>
local inVoiceByGuid = {}
---@type table<string, boolean>
local speakingByGuid = {}
---@type table<string, boolean>
local mutedByGuid = {}

---@param v any
---@return boolean
local function isSecret(v)
    return (hasanysecretvalues and hasanysecretvalues(v)) and true or false
end

---@return integer
local function getPreferredPartyChannelType()
    local inInstance = (IsInGroup and IsInGroup(2)) and true or false
    local cct = Enum and Enum.ChatChannelType
    if inInstance then
        return (cct and (cct.Public_Party or cct.PublicParty)) or 3
    end
    return (cct and (cct.Private_Party or cct.PrivateParty)) or 2
end

---@return integer
local function getFallbackPartyChannelType()
    local inInstance = (IsInGroup and IsInGroup(2)) and true or false
    local cct = Enum and Enum.ChatChannelType
    if inInstance then
        return (cct and (cct.Private_Party or cct.PrivateParty)) or 2
    end
    return (cct and (cct.Public_Party or cct.PublicParty)) or 3
end

---@param channelType? integer
---@return boolean
local function isPartyChannelType(channelType)
    if type(channelType) ~= "number" then
        return false
    end
    if C_ChatInfo and C_ChatInfo.IsPartyChannelType then
        local ok, res = pcall(C_ChatInfo.IsPartyChannelType, channelType)
        if ok then
            return res and true or false
        end
    end
    local cct = Enum and Enum.ChatChannelType
    local priv = (cct and (cct.Private_Party or cct.PrivateParty)) or 2
    local pub = (cct and (cct.Public_Party or cct.PublicParty)) or 3
    return channelType == priv or channelType == pub
end

---@param memberID? integer
---@param channelID? integer
---@param guid? string
---@return PlayerLocation?
local function buildVoicePlayerLocation(memberID, channelID, guid)
    local pl = _G["PlayerLocation"]
    if type(pl) ~= "table" then
        return nil
    end
    if type(memberID) == "number" and type(channelID) == "number" and type(pl.CreateFromVoiceID) == "function" then
        local ok, loc = pcall(pl.CreateFromVoiceID, pl, memberID, channelID)
        if ok and loc then
            return loc
        end
    end
    if type(guid) == "string" and guid ~= "" and type(pl.CreateFromGUID) == "function" then
        local ok, loc = pcall(pl.CreateFromGUID, pl, guid)
        if ok and loc then
            return loc
        end
    end
    return nil
end

---@return boolean
function Actions.IsVoiceAvailable()
    if not C_VoiceChat then
        return false
    end
    if C_VoiceChat.IsEnabled then
        local ok, enabled = pcall(C_VoiceChat.IsEnabled)
        if not ok or not enabled then
            return false
        end
    end
    if C_VoiceChat.CanPlayerUseVoiceChat then
        local ok, canUse = pcall(C_VoiceChat.CanPlayerUseVoiceChat)
        if not ok or not canUse then
            return false
        end
    end
    return true
end

---@return VoiceChatChannel?
function Actions.GetPartyVoiceChannel()
    if not Actions.IsVoiceAvailable() then
        return nil
    end
    if C_VoiceChat.GetChannelForChannelType then
        local ok1, ch1 = pcall(C_VoiceChat.GetChannelForChannelType, getPreferredPartyChannelType())
        if ok1 and type(ch1) == "table" and type(ch1.channelID) == "number" then
            return ch1
        end
        local ok2, ch2 = pcall(C_VoiceChat.GetChannelForChannelType, getFallbackPartyChannelType())
        if ok2 and type(ch2) == "table" and type(ch2.channelID) == "number" then
            return ch2
        end
    end
    if C_VoiceChat.GetActiveChannelID and C_VoiceChat.GetChannel then
        local okId, activeId = pcall(C_VoiceChat.GetActiveChannelID)
        if okId and type(activeId) == "number" then
            local okCh, ch = pcall(C_VoiceChat.GetChannel, activeId)
            if okCh and type(ch) == "table" and isPartyChannelType(ch.channelType) then
                return ch
            end
        end
    end
    return nil
end

---@return boolean
function Actions.IsInPartyVoice()
    local ch = Actions.GetPartyVoiceChannel()
    if not ch or type(ch.channelID) ~= "number" then
        return false
    end
    if ch.isActive then
        return true
    end
    if C_VoiceChat and C_VoiceChat.GetActiveChannelID then
        local ok, activeId = pcall(C_VoiceChat.GetActiveChannelID)
        if ok and activeId == ch.channelID then
            return true
        end
    end
    return false
end

---@return boolean
function Actions.IsVoiceJoinPending()
    if not Actions.IsVoiceAvailable() or not C_VoiceChat.IsChannelJoinPending then
        return false
    end
    local ok, pending = pcall(C_VoiceChat.IsChannelJoinPending, getPreferredPartyChannelType())
    return (ok and pending) and true or false
end

---@return boolean
function Actions.IsVoiceMuted()
    if not Actions.IsVoiceAvailable() or not C_VoiceChat.IsMuted then
        return false
    end
    local ok, muted = pcall(C_VoiceChat.IsMuted)
    return (ok and muted) and true or false
end

---@return boolean
function Actions.IsVoiceDeafened()
    if not Actions.IsVoiceAvailable() or not C_VoiceChat.IsDeafened then
        return false
    end
    local ok, deaf = pcall(C_VoiceChat.IsDeafened)
    return (ok and deaf) and true or false
end

---@return boolean
function Actions.JoinPartyVoice()
    if not Actions.IsVoiceAvailable() then
        return false
    end
    if not ((IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid())) then
        return false
    end
    local ch = Actions.GetPartyVoiceChannel()
    if ch and type(ch.channelID) == "number" and C_VoiceChat.ActivateChannel then
        local ok = pcall(C_VoiceChat.ActivateChannel, ch.channelID)
        return ok and true or false
    end
    if C_VoiceChat.RequestJoinChannelByChannelType then
        local ok = pcall(C_VoiceChat.RequestJoinChannelByChannelType, getPreferredPartyChannelType(), true)
        return ok and true or false
    end
    return false
end

---@return boolean
function Actions.LeavePartyVoice()
    if not Actions.IsVoiceAvailable() then
        return false
    end
    local ch = Actions.GetPartyVoiceChannel()
    if not ch or type(ch.channelID) ~= "number" then
        return false
    end
    if C_VoiceChat.DeactivateChannel then
        local ok = pcall(C_VoiceChat.DeactivateChannel, ch.channelID)
        if ok then
            return true
        end
    end
    if C_VoiceChat.LeaveChannel then
        local ok = pcall(C_VoiceChat.LeaveChannel, ch.channelID)
        return ok and true or false
    end
    return false
end

---@return boolean
function Actions.TogglePartyVoice()
    if Actions.IsInPartyVoice() then
        return Actions.LeavePartyVoice()
    end
    return Actions.JoinPartyVoice()
end

---@return boolean
function Actions.ToggleVoiceMuted()
    if not Actions.IsVoiceAvailable() or not C_VoiceChat.ToggleMuted then
        return false
    end
    local ok = pcall(C_VoiceChat.ToggleMuted)
    return ok and true or false
end

---@return boolean
function Actions.ToggleVoiceDeafened()
    if not Actions.IsVoiceAvailable() or not C_VoiceChat.ToggleDeafened then
        return false
    end
    local ok = pcall(C_VoiceChat.ToggleDeafened)
    return ok and true or false
end

function Actions.ClearVoiceState()
    cachedChannelID = nil
    for k in pairs(inVoiceByGuid) do
        inVoiceByGuid[k] = nil
    end
    for k in pairs(speakingByGuid) do
        speakingByGuid[k] = nil
    end
    for k in pairs(mutedByGuid) do
        mutedByGuid[k] = nil
    end
end

function Actions.SyncVoiceState()
    Actions.ClearVoiceState()
    if not Actions.IsInPartyVoice() then
        return
    end
    local ch = Actions.GetPartyVoiceChannel()
    if not ch or type(ch.channelID) ~= "number" then
        return
    end
    cachedChannelID = ch.channelID
    local members = ch.members
    if type(members) ~= "table" then
        return
    end
    for i = 1, #members do
        local m = members[i]
        if type(m) == "table" and type(m.memberID) == "number" and m.isActive ~= false then
            local guid = nil
            if C_VoiceChat.GetMemberGUID then
                local okG, g = pcall(C_VoiceChat.GetMemberGUID, m.memberID, ch.channelID)
                if okG and not isSecret(g) and type(g) == "string" and g ~= "" then
                    guid = g
                end
            end
            if guid then
                inVoiceByGuid[guid] = m.memberID
                if m.isSpeaking then
                    speakingByGuid[guid] = true
                end
                local isMuted = (m.isMutedForAll or m.isSilenced) and true or false
                if not isMuted and C_VoiceChat.IsMemberMuted then
                    local loc = buildVoicePlayerLocation(m.memberID, ch.channelID, guid)
                    if loc then
                        local okM, mutedForMe = pcall(C_VoiceChat.IsMemberMuted, loc)
                        if okM and mutedForMe then
                            isMuted = true
                        end
                    end
                end
                if isMuted then
                    mutedByGuid[guid] = true
                end
            end
        end
    end
end

---@param event string
---@param ... any
function Actions.OnVoiceEvent(event, ...)
    if event == "VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED" then
        local memberID, channelID, isSpeaking = ...
        if isSecret(memberID) or isSecret(channelID) or isSecret(isSpeaking) then
            return
        end
        if type(channelID) ~= "number" or type(memberID) ~= "number" then
            return
        end
        if cachedChannelID == nil then
            Actions.SyncVoiceState()
        end
        if cachedChannelID ~= channelID then
            return
        end
        if C_VoiceChat and C_VoiceChat.GetMemberGUID then
            local okG, guid = pcall(C_VoiceChat.GetMemberGUID, memberID, channelID)
            if okG and not isSecret(guid) and type(guid) == "string" and guid ~= "" then
                inVoiceByGuid[guid] = memberID
                speakingByGuid[guid] = isSpeaking and true or nil
                return
            end
        end
        Actions.SyncVoiceState()
        return
    end
    Actions.SyncVoiceState()
end

---@return integer
function Actions.GetPartyVoiceMemberCount()
    local count = 0
    for _ in pairs(inVoiceByGuid) do
        count = count + 1
    end
    return count
end

---@param guid? string
---@return YapperMemberVoiceState?
function Actions.GetMemberVoiceState(guid)
    if isSecret(guid) or type(guid) ~= "string" or guid == "" then
        return nil
    end
    local memberID = inVoiceByGuid[guid]
    if not memberID then
        return nil
    end
    return {
        inVoice = true,
        isSpeaking = speakingByGuid[guid] and true or false,
        isMuted = mutedByGuid[guid] and true or false,
        memberID = memberID,
    }
end

---@param guid? string
---@return boolean
function Actions.ToggleVoiceMemberMuted(guid)
    if not Actions.IsVoiceAvailable() or not C_VoiceChat.ToggleMemberMuted then
        return false
    end
    if isSecret(guid) or type(guid) ~= "string" or guid == "" then
        return false
    end
    local memberID = inVoiceByGuid[guid]
    local chID = cachedChannelID
    if not chID then
        local ch = Actions.GetPartyVoiceChannel()
        chID = ch and ch.channelID or nil
    end
    local loc = buildVoicePlayerLocation(memberID, chID, guid)
    if not loc then
        return false
    end
    local ok = pcall(C_VoiceChat.ToggleMemberMuted, loc)
    if ok then
        Actions.SyncVoiceState()
        return true
    end
    return false
end
