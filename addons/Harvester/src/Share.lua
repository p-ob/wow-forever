local _, ns = ...
---@type string, HarvesterNS

local Share = {}
ns.Share = Share

Share.PREFIX = "HRVST"

local MAX_PACKET_BYTES = 240
local MAX_NAME_BYTES = 80
local BATCH_PACE_SECONDS = 0.35

local CAT_CODE = {
    mining = "M",
    herbalism = "H",
    fishing = "F",
    treasure = "T",
}

local CODE_CAT = {
    M = "mining",
    H = "herbalism",
    F = "fishing",
    T = "treasure",
}

local prefixRegistered = false

local function canSendAddonMessages()
    if not C_ChatInfo or not C_ChatInfo.SendAddonMessage then
        return false
    end
    if C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        return false
    end
    return true
end

local function isSendSuccess(result)
    if result == true or result == 0 then
        return true
    end
    local enumTbl = _G["Enum"]
    if enumTbl and enumTbl.SendAddonMessageResult and enumTbl.SendAddonMessageResult.Success ~= nil then
        return result == enumTbl.SendAddonMessageResult.Success
    end
    return false
end

local function isRegisterSuccess(result)
    if result == true or result == 0 then
        return true
    end
    local enumTbl = _G["Enum"]
    if enumTbl and enumTbl.RegisterAddonMessagePrefixResult then
        local r = enumTbl.RegisterAddonMessagePrefixResult
        if result == r.Success or result == r.DuplicatePrefix then
            return true
        end
    end
    return false
end

local function isSelfSender(sender)
    if type(sender) ~= "string" or sender == "" then
        return false
    end
    if type(UnitName) ~= "function" then
        return false
    end
    local myName = ns.Util.SafeStr(UnitName("player"), "")
    if myName == "" then
        return false
    end
    local shortSender = string.match(sender, "^([^%-]+)") or sender
    return string.lower(shortSender) == string.lower(myName)
end

local function encodeNodeEntry(node, variantName)
    local code = CAT_CODE[node.category] or "M"
    local xi = math.floor((node.x or 0) * 10000 + 0.5)
    local yi = math.floor((node.y or 0) * 10000 + 0.5)
    local safeName = (variantName or node.name or ""):gsub("[;|,]", " ")
    if #safeName > MAX_NAME_BYTES then
        safeName = string.sub(safeName, 1, MAX_NAME_BYTES)
    end
    return string.format("%s,%d,%d,%s", code, xi, yi, safeName)
end

local function getActiveGroupChannel()
    if type(IsInGroup) == "function" then
        local instanceCat = _G["LE_PARTY_CATEGORY_INSTANCE"]
        if instanceCat and IsInGroup(instanceCat) then
            return "INSTANCE_CHAT"
        end
    end
    if type(IsInRaid) == "function" and IsInRaid() then
        return "RAID"
    end
    if type(IsInGroup) == "function" and IsInGroup() then
        return "PARTY"
    end
    return nil
end

local function sendRaw(payload, channel, target)
    if not canSendAddonMessages() then
        return false
    end
    if not prefixRegistered then
        Share.Init()
    end
    if not prefixRegistered then
        return false
    end
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, Share.PREFIX, payload, channel, target)
    return ok and isSendSuccess(result)
end

function Share.Init()
    if prefixRegistered then
        return
    end
    if C_ChatInfo and C_ChatInfo.IsAddonMessagePrefixRegistered and C_ChatInfo.IsAddonMessagePrefixRegistered(Share.PREFIX) then
        prefixRegistered = true
        return
    end
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        local ok, result = pcall(C_ChatInfo.RegisterAddonMessagePrefix, Share.PREFIX)
        if ok and isRegisterSuccess(result) then
            prefixRegistered = true
        elseif C_ChatInfo.IsAddonMessagePrefixRegistered and C_ChatInfo.IsAddonMessagePrefixRegistered(Share.PREFIX) then
            prefixRegistered = true
        end
    end
end

---Broadcast a single newly-recorded node (or newly-discovered variant) to Guild and active Party/Raid.
---Returns the number of channels sent to.
function Share.BroadcastNode(node, variantName)
    if not node then
        return 0
    end
    local db = ns.Store.GetDB()
    if not db.shareEnabled or not canSendAddonMessages() then
        return 0
    end

    local payload = string.format("N|1|%d|%s", node.mapID, encodeNodeEntry(node, variantName))
    if #payload > MAX_PACKET_BYTES then
        return 0
    end

    local sent = 0
    if type(IsInGuild) == "function" and IsInGuild() then
        if sendRaw(payload, "GUILD", nil) then
            sent = sent + 1
        end
    end
    local groupChan = getActiveGroupChannel()
    if groupChan then
        if sendRaw(payload, groupChan, nil) then
            sent = sent + 1
        end
    end
    return sent
end

---Share all non-test nodes for a map to a channel ("GUILD"|"PARTY"|"RAID"|"INSTANCE_CHAT"|"WHISPER").
---Returns number of nodes queued, or 0 and an error message.
function Share.ShareMap(mapID, channel, target)
    local db = ns.Store.GetDB()
    if not db.shareEnabled then
        return 0, "Node sharing is disabled. Run /hv share on to enable it."
    end
    if not canSendAddonMessages() then
        return 0, "Addon messaging is currently unavailable (e.g. combat/chat lockdown)."
    end

    local nodes = ns.Store.GetNodesForMap(mapID)
    if #nodes == 0 then
        return 0, "No recorded nodes in this zone to share."
    end

    -- Pack entries into <= MAX_PACKET_BYTES packets: B|1|<mapID>|<e1>;<e2>;...
    local header = string.format("B|1|%d|", mapID)
    local packets = {}
    local current = header

    for i = 1, #nodes do
        local node = nodes[i]
        local variants = ns.Store.GetVariantList(node)
        local namesToSend = {}
        if #variants > 0 then
            for v = 1, #variants do
                namesToSend[#namesToSend + 1] = variants[v].name
            end
        else
            namesToSend[1] = node.name
        end

        for nIdx = 1, #namesToSend do
            local entry = encodeNodeEntry(node, namesToSend[nIdx])
            if #header + #entry <= MAX_PACKET_BYTES then
                local sep = (current == header) and "" or ";"
                if #current + #sep + #entry > MAX_PACKET_BYTES then
                    if current ~= header then
                        packets[#packets + 1] = current
                    end
                    current = header .. entry
                else
                    current = current .. sep .. entry
                end
            end
        end
    end
    if current ~= header then
        packets[#packets + 1] = current
    end

    local function sendPacketAt(index, retries)
        if not ns.Store.GetDB().shareEnabled then
            return
        end
        local pkt = packets[index]
        if not pkt then
            return
        end
        if not sendRaw(pkt, channel, target) then
            if retries < 5 and C_Timer and C_Timer.After then
                C_Timer.After(2.0, function()
                    sendPacketAt(index, retries + 1)
                end)
            else
                ns.Util.Print("Node share interrupted (chat temporarily restricted).")
            end
            return
        end
        if index < #packets then
            if C_Timer and C_Timer.After then
                C_Timer.After(BATCH_PACE_SECONDS, function()
                    sendPacketAt(index + 1, 0)
                end)
            else
                sendPacketAt(index + 1, 0)
            end
        end
    end

    if #packets > 0 then
        sendPacketAt(1, 0)
    end

    return #nodes, nil
end

local function ingestEntries(mapID, entriesStr)
    local added = 0
    local merged = 0
    for entry in string.gmatch(entriesStr, "[^;]+") do
        local code, xs, ys, name = string.match(entry, "^([MHFT]),(%d+),(%d+),(.+)$")
        local cat = code and CODE_CAT[code] or nil
        local xi = tonumber(xs)
        local yi = tonumber(ys)
        if cat and xi and yi and xi >= 0 and xi <= 10000 and yi >= 0 and yi <= 10000 then
            local resolvedCat, resolvedName, icon = ns.Catalog.ResolveNode(name, cat)
            local _, isNew = ns.Store.MergeSharedNode(mapID, xi / 10000, yi / 10000, resolvedName, resolvedCat or cat, icon)
            if isNew then
                added = added + 1
            else
                merged = merged + 1
            end
        end
    end
    return added, merged
end

function Share.OnAddonMessage(prefix, text, _, sender)
    if ns.Util.IsSecret(prefix) or ns.Util.IsSecret(text) or ns.Util.IsSecret(sender) then
        return
    end
    if prefix ~= Share.PREFIX or type(text) ~= "string" then
        return
    end
    local db = ns.Store.GetDB()
    if not db.shareEnabled then
        return
    end
    if isSelfSender(sender) then
        return
    end

    local msgType, verStr, mapStr, body = string.match(text, "^([NB])|(%d+)|(%d+)|(.+)$")
    local mapID = tonumber(mapStr)
    if not msgType or verStr ~= "1" or not mapID or not body then
        return
    end

    local added, merged = ingestEntries(mapID, body)
    if added > 0 then
        if msgType == "B" then
            local shortSender = string.match(tostring(sender or "someone"), "^([^%-]+)") or tostring(sender or "someone")
            ns.Util.Print(string.format("Synced %d new node(s) from %s (%d already known).", added, shortSender, merged))
        end
        if ns.RefreshAll then
            ns.RefreshAll()
        end
    end
end
