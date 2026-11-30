---@type string, YapperNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store

---@type YapperActions
local Actions = ns.Actions or {}
ns.Actions = Actions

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
        if Actions.CanSendRaidWarning() then
            table.insert(targets, { label = "Raid Warning", chatType = "RAID_WARNING", colorHex = ns.CHANNEL_COLORS.RaidWarning or "ff4800" })
        end
    elseif IsInGroup and IsInGroup() then
        table.insert(targets, { label = "Party", chatType = "PARTY", colorHex = "aaaaff" })
    end
    if IsInGuild and IsInGuild() then
        table.insert(targets, { label = "Guild", chatType = "GUILD", colorHex = "40ff40" })
        if Actions.CanSpeakInOfficerChat and Actions.CanSpeakInOfficerChat() then
            table.insert(targets, { label = "Officer", chatType = "OFFICER", colorHex = ns.CHANNEL_COLORS.Officer or "40c040" })
        end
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

---@param text string
---@return boolean sent
function Actions.SendGroupChat(text)
    local instanceCat = LE_PARTY_CATEGORY_INSTANCE or (Enum and Enum.PartyCategory and Enum.PartyCategory.Instance) or 2
    if IsInGroup and IsInGroup(instanceCat) then
        return Actions.SendChat(text, "INSTANCE_CHAT")
    elseif IsInRaid and IsInRaid() then
        return Actions.SendChat(text, "RAID")
    elseif IsInGroup and IsInGroup() then
        return Actions.SendChat(text, "PARTY")
    end
    Util.Print("You are no longer in an active group.")
    return false
end

---Raid Warnings require a raid where the player is the leader or an assistant.
---@return boolean
function Actions.CanSendRaidWarning()
    if not (IsInRaid and IsInRaid()) then
        return false
    end
    if UnitIsGroupLeader and UnitIsGroupLeader("player") then
        return true
    end
    if UnitIsGroupAssistant and UnitIsGroupAssistant("player") then
        return true
    end
    return false
end

---@param text string
---@return boolean sent
function Actions.SendRaidWarning(text)
    if not Actions.CanSendRaidWarning() then
        Util.Print("Only the raid leader or an assistant can send a Raid Warning.")
        return false
    end
    return Actions.SendChat(text, "RAID_WARNING")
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
