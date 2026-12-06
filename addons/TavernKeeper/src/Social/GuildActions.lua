---@type string, TavernKeeperNS
local _, ns = ...

local Util = ns.Util

---@type TavernKeeperActions
local Actions = ns.Actions or {}
ns.Actions = Actions

---@param a TavernKeeperGuildRosterEntry
---@param b TavernKeeperGuildRosterEntry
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

---@return TavernKeeperGuildRosterSnapshot
function Actions.GetGuildRoster()
    local inGuild = (IsInGuild and IsInGuild()) and true or false
    ---@type TavernKeeperGuildRosterSnapshot
    local result = {
        inGuild = inGuild,
        guildName = nil,
        motd = nil,
        onlineCount = 0,
        totalCount = 0,
        canInvite = false,
        canViewOfficerNote = false,
        canEditPublicNote = false,
        canEditOfficerNote = false,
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
    result.canInvite = canGuildInvite()
    result.canViewOfficerNote = canViewOfficerNote()
    result.canEditPublicNote = canEditPublicNote()
    result.canEditOfficerNote = canEditOfficerNote()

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
            and not Util.HasSecret(fullName, rankName, rankIndex, level, zone, publicNote, officerNote, online, status, classFile, guid)
            and type(fullName) == "string"
            and fullName ~= ""
        then
                local isOnline = online and true or false
                local normKey, shortName = Util.NormalizePlayer(fullName)
                local cleanPublic = (type(publicNote) == "string" and Util.Trim(publicNote) ~= "") and Util.Trim(publicNote) or nil
                local cleanOfficer = (result.canViewOfficerNote and type(officerNote) == "string" and Util.Trim(officerNote) ~= "")
                    and Util.Trim(officerNote)
                    or nil
                local statusNum = (type(status) == "number") and status or 0
                local cleanGuid = (type(guid) == "string" and guid ~= "") and guid or nil

                ---@type TavernKeeperGuildRosterEntry
                local entry = {
                    index = i,
                    key = normKey,
                    fullName = fullName,
                    name = shortName,
                    nameLower = shortName:lower(),
                    rankName = (type(rankName) == "string" and rankName ~= "") and rankName or nil,
                    rankIndex = (type(rankIndex) == "number") and rankIndex or 99,
                    level = (type(level) == "number" and level > 0) and level or nil,
                    zone = (type(zone) == "string" and zone ~= "") and zone or nil,
                    publicNote = cleanPublic,
                    officerNote = cleanOfficer,
                    isOnline = isOnline,
                    isAFK = (statusNum == 1),
                    isDND = (statusNum == 2),
                    class = (type(classFile) == "string" and classFile ~= "") and classFile or nil,
                    guid = cleanGuid,
                    isSelf = Util.IsSelfPlayer(normKey, cleanGuid and { guid = cleanGuid } or nil),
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
