---@type string, SquawkerNS
local _, ns = ...

local Safe = POBCore.Safe

---@class SquawkerUtil
local Util = {}
ns.Util = Util

---@type string?
local ownRealmCompact = nil
---@type string?
local selfGuidCache = nil
---@type string?
local selfFullNameCache = nil
---@type string?
local selfPlayerKeyLower = nil

---@return string
local function getOwnRealmCompact()
    if not ownRealmCompact or ownRealmCompact == "" then
        local realm = GetRealmName and GetRealmName() or ""
        local compact = realm:gsub("%s+", "")
        if compact ~= "" then
            ownRealmCompact = compact
        end
        return compact
    end
    return ownRealmCompact
end

---@param ... any
---@return boolean
function Util.HasSecret(...)
    return Safe.HasAnySecret(...)
end

---@param v any
---@return string?
function Util.SafeString(v)
    if Safe.IsSecret(v) or type(v) ~= "string" or v == "" then
        return nil
    end
    return v
end

---@param v any
---@return boolean
function Util.SafeBool(v)
    if Safe.IsSecret(v) then
        return false
    end
    return v and true or false
end

---@param v any
---@return number?
function Util.SafeNumber(v)
    if Safe.IsSecret(v) or type(v) ~= "number" then
        return nil
    end
    return v
end

---@param raw? string
---@return string?
function Util.NormalizeClassToken(raw)
    if type(raw) ~= "string" or raw == "" then
        return nil
    end
    local upper = raw:upper():gsub("%s+", "")
    if ns.FALLBACK_CLASS_COLORS and ns.FALLBACK_CLASS_COLORS[upper] then
        return upper
    end
    local raidColors = _G["RAID_CLASS_COLORS"]
    if raidColors and raidColors[upper] then
        return upper
    end
    local locMale = _G["LOCALIZED_CLASS_NAMES_MALE"]
    if locMale then
        for token, locName in pairs(locMale) do
            if locName == raw then
                return token
            end
        end
    end
    local locFemale = _G["LOCALIZED_CLASS_NAMES_FEMALE"]
    if locFemale then
        for token, locName in pairs(locFemale) do
            if locName == raw then
                return token
            end
        end
    end
    return nil
end

---Appends `item` to `list` and drops oldest entries if `#list > maxLen`.
---@param list any[]
---@param item any
---@param maxLen integer
function Util.PushBounded(list, item, maxLen)
    table.insert(list, item)
    while #list > maxLen do
        table.remove(list, 1)
    end
end

---Creates a coalescing debouncer backed by `C_Timer.After`.
---Calling `Trigger()` schedules `fn()` after `delay` seconds (at most one pending timer at a time).
---@param delay number
---@param fn fun()
---@return { Trigger: fun(), Cancel: fun(), IsPending: fun(): boolean }
function Util.CreateDebouncer(delay, fn)
    local pending = false
    local token = 0
    return {
        Trigger = function()
            if pending then
                return
            end
            if not C_Timer or not C_Timer.After or (delay or 0) <= 0 then
                fn()
                return
            end
            pending = true
            token = token + 1
            local myToken = token
            C_Timer.After(delay, function()
                if myToken ~= token then
                    return
                end
                pending = false
                fn()
            end)
        end,
        Cancel = function()
            pending = false
            token = token + 1
        end,
        IsPending = function()
            return pending
        end,
    }
end

---@return string?
function Util.GetSelfGUID()
    if not selfGuidCache then
        selfGuidCache = Safe.TryString(UnitGUID, "player")
    end
    return selfGuidCache
end

---@return string? fullName, string? guid
function Util.GetSelfIdentity()
    local guid = Util.GetSelfGUID()
    if selfFullNameCache then
        return selfFullNameCache, guid
    end

    -- Prefer GetPlayerInfoByGUID so WoW: Forever surnames (e.g. "Aria Thornfield") are preserved
    if guid then
        local ok, _, _, _, _, _, infoName, infoRealm = Safe.TryCall(GetPlayerInfoByGUID, guid)
        if ok and type(infoName) == "string" and infoName ~= "" then
            local realm = (type(infoRealm) == "string" and infoRealm ~= "") and infoRealm or getOwnRealmCompact()
            selfFullNameCache = (realm ~= "") and (infoName .. "-" .. realm:gsub("%s+", "")) or infoName
            return selfFullNameCache, guid
        end
    end

    local okFull, fullName, fullRealm = Safe.TryCall(UnitFullName, "player")
    if okFull and type(fullName) == "string" and fullName ~= "" then
        local cleanRealm = (type(fullRealm) == "string" and fullRealm ~= "") and fullRealm:gsub("%s+", "") or getOwnRealmCompact()
        selfFullNameCache = (cleanRealm ~= "") and (fullName .. "-" .. cleanRealm) or fullName
        return selfFullNameCache, guid
    end

    local okName, name, realm = Safe.TryCall(UnitName, "player")
    if okName and type(name) == "string" and name ~= "" then
        local cleanRealm = (type(realm) == "string" and realm ~= "") and realm:gsub("%s+", "") or getOwnRealmCompact()
        selfFullNameCache = (cleanRealm ~= "") and (name .. "-" .. cleanRealm) or name
        return selfFullNameCache, guid
    end

    return nil, guid
end

---@param playerKey? string
---@param player? SquawkerPlayer
---@return boolean
function Util.IsSelfPlayer(playerKey, player)
    local selfGuid = Util.GetSelfGUID()
    if selfGuid and player and player.guid then
        return player.guid == selfGuid
    end
    if type(playerKey) ~= "string" or playerKey == "" then
        return false
    end
    if not selfPlayerKeyLower then
        local full = Util.GetSelfIdentity()
        if full then
            local key = Util.NormalizePlayer(full)
            selfPlayerKeyLower = key:lower()
        end
    end
    return selfPlayerKeyLower ~= nil and playerKey:lower() == selfPlayerKeyLower
end

---@param msg any
function Util.Print(msg)
    print("|cff7ec8e3[Squawker]|r " .. tostring(msg))
end

---@param str? string
---@return string
function Util.Trim(str)
    if type(str) ~= "string" then
        return ""
    end
    return str:match("^%s*(.-)%s*$") or ""
end

---@param nameOrKey string
---@return string
function Util.StripRealm(nameOrKey)
    local short = nameOrKey:match("^([^%-]+)%-")
    return short or nameOrKey
end

---@param text string
---@return integer
function Util.CountWords(text)
    local count = 0
    for _ in text:gmatch("%S+") do
        count = count + 1
    end
    return count
end

---@param timestamp? integer
---@return string
function Util.GetDayKey(timestamp)
    return date("%Y-%m-%d", timestamp or time()) --[[@as string]]
end

---@param days integer
---@param now? integer
---@return string[]
function Util.GetLastNDaysKeys(days, now)
    local baseTime = now or time()
    local keys = {}
    for offset = 0, days - 1 do
        keys[offset + 1] = Util.GetDayKey(baseTime - (offset * 86400))
    end
    return keys
end

---@param timestamp? integer
---@return string
function Util.FormatRelativeTime(timestamp)
    if not timestamp then
        return "unknown"
    end
    local diff = math.max(0, time() - timestamp)
    if diff < 60 then
        return diff .. "s ago"
    elseif diff < 3600 then
        return math.floor(diff / 60) .. "m ago"
    elseif diff < 86400 then
        return math.floor(diff / 3600) .. "h ago"
    end
    return math.floor(diff / 86400) .. "d ago"
end

---@return string?
function Util.GetWoWChatTimestampFormat()
    local fmt = nil
    if GetChatTimestampFormat then
        fmt = GetChatTimestampFormat()
    elseif C_CVar and C_CVar.GetCVar then
        fmt = C_CVar.GetCVar("showTimestamps")
    end
    if type(fmt) ~= "string" then
        return nil
    end
    local trimmed = Util.Trim(fmt)
    if trimmed == "" or trimmed:lower() == "none" then
        return nil
    end
    return fmt
end

---@return string?
function Util.GetChatTimestampFormat()
    local mode = (ns.Store and ns.Store.GetChatTimestampMode and ns.Store.GetChatTimestampMode()) or "wow"
    if mode == "wow" then
        return Util.GetWoWChatTimestampFormat()
    end
    local trimmed = Util.Trim(mode)
    if trimmed == "" or trimmed:lower() == "none" then
        return nil
    end
    return mode
end

---@param timestamp integer
---@param fmt string
---@return string
local function formatTimestampWithFormat(timestamp, fmt)
    local cleanFmt = Util.Trim(fmt)
    local ok, formatted = pcall(date, cleanFmt, timestamp)
    if not ok or type(formatted) ~= "string" or formatted == "" then
        cleanFmt = "%H:%M"
        formatted = date("%H:%M", timestamp)
    end
    formatted = Util.Trim(formatted)
    -- Unwrap user-supplied brackets so callers never double-wrap as [[12:34]]
    local inner = formatted:match("^%[(.*)%]$")
    if inner and inner ~= "" then
        formatted = inner
    end
    if Util.GetDayKey(timestamp) ~= Util.GetDayKey(time()) and not cleanFmt:find("%%[mdYyBbDxF]") then
        return date("%m/%d ", timestamp) .. formatted
    end
    return formatted
end

---@param timestamp? integer
---@return string
function Util.FormatMessageTimestamp(timestamp)
    if not timestamp then
        return "--:--"
    end
    local fmt = Util.GetChatTimestampFormat() or "%H:%M"
    return formatTimestampWithFormat(timestamp, fmt)
end

---@param timestamp? integer
---@return string
function Util.FormatChatTimestampPrefix(timestamp)
    if not timestamp then
        return ""
    end
    local fmt = Util.GetChatTimestampFormat()
    if not fmt then
        return ""
    end
    return "|cff7c8798[" .. formatTimestampWithFormat(timestamp, fmt) .. "]|r "
end

---@param classFile? string
---@return number r, number g, number b
function Util.GetClassRGB(classFile)
    if classFile and C_ClassColor and C_ClassColor.GetClassColor then
        local color = C_ClassColor.GetClassColor(classFile)
        if color then
            return color.r, color.g, color.b
        end
    end
    local fallback = classFile and ns.FALLBACK_CLASS_COLORS[classFile]
    if fallback then
        return fallback[1], fallback[2], fallback[3]
    end
    local def = ns.Theme.DEFAULT_CLASS_COLOR
    return def[1], def[2], def[3]
end

local classHexCache = {}

---@param classFile? string
---@return string
function Util.GetClassHex(classFile)
    if classFile then
        local cached = classHexCache[classFile]
        if cached then
            return cached
        end
    end
    local r, g, b = Util.GetClassRGB(classFile)
    local hex = string.format(
        "%02x%02x%02x",
        math.floor(r * 255 + 0.5),
        math.floor(g * 255 + 0.5),
        math.floor(b * 255 + 0.5)
    )
    if classFile then
        classHexCache[classFile] = hex
    end
    return hex
end

---@param name string
---@param classFile? string
---@return string
function Util.ColorizeName(name, classFile)
    return "|cff" .. Util.GetClassHex(classFile) .. tostring(name) .. "|r"
end

---@param raceFile? string
---@return SquawkerFaction?
function Util.GetFactionFromRace(raceFile)
    if not raceFile then
        return nil
    end
    return ns.RACE_TO_FACTION[raceFile]
end

---@param guid? string
---@return SquawkerPlayerIdentity?
function Util.GetPlayerInfoFromGUID(guid)
    if type(guid) ~= "string" or guid == "" then
        return nil
    end
    local ok, locClass, engClass, locRace, engRace, sex = Safe.TryCall(GetPlayerInfoByGUID, guid)
    if not ok then
        return nil
    end

    local classToken = (type(engClass) == "string" and engClass ~= "") and engClass or nil
    local locClassStr = (type(locClass) == "string" and locClass ~= "") and locClass or nil
    local raceToken = (type(engRace) == "string" and engRace ~= "") and engRace or nil
    local locRaceStr = (type(locRace) == "string" and locRace ~= "") and locRace or nil
    local sexNum = (type(sex) == "number" and (sex == 2 or sex == 3)) and sex or nil

    -- Synchronous fallback for the local player if GetPlayerInfoByGUID has not hydrated yet
    local selfGuid = Util.GetSelfGUID()
    if selfGuid and guid == selfGuid then
        if not classToken then
            local okC, lc, ec = Safe.TryCall(UnitClass, "player")
            if okC then
                classToken = (type(ec) == "string" and ec ~= "") and ec or classToken
                locClassStr = (type(lc) == "string" and lc ~= "") and lc or locClassStr
            end
        end
        if not raceToken then
            local okR, lr, er = Safe.TryCall(UnitRace, "player")
            if okR then
                raceToken = (type(er) == "string" and er ~= "") and er or raceToken
                locRaceStr = (type(lr) == "string" and lr ~= "") and lr or locRaceStr
            end
        end
        if not sexNum then
            local sx = Safe.TryNumber(UnitSex, "player")
            if sx == 2 or sx == 3 then
                sexNum = sx
            end
        end
    end

    return {
        class = classToken,
        localizedClass = locClassStr,
        race = raceToken,
        localizedRace = locRaceStr,
        sex = sexNum,
        faction = Util.GetFactionFromRace(raceToken),
    }
end

---@param player SquawkerPlayer
---@return string
function Util.FormatPlayerSubtitle(player)
    local parts = {}
    local faction = player.faction or Util.GetFactionFromRace(player.race)
    if faction then
        local colorHex = (faction == "Alliance") and "7abfff" or "f57075"
        table.insert(parts, "|cff" .. colorHex .. faction .. "|r")
    end

    if player.level and player.level > 0 then
        table.insert(parts, "Lvl " .. player.level)
    end

    local raceText = player.localizedRace or player.race
    local classText = player.localizedClass or player.class
    if raceText and classText then
        table.insert(parts, raceText .. " " .. classText)
    elseif raceText then
        table.insert(parts, raceText)
    elseif classText then
        table.insert(parts, classText)
    end

    if #parts == 0 then
        return "Global chatter"
    end
    return table.concat(parts, " · ")
end

---@param text? string
---@return boolean
function Util.IsShardSuffix(text)
    if type(text) ~= "string" or text == "" then
        return false
    end
    -- Matches regional/language chat shards such as "English 52", "German 3"
    return text:match("^[%a%s]+%s+%d+$") ~= nil
end

local KNOWN_HIDDEN_ADDON_CHANNELS = {
    xtensionxtooltip2 = true,
}

---@param channelName? string
---@return boolean
function Util.IsHiddenAddonChannel(channelName)
    if type(channelName) ~= "string" or channelName == "" then
        return false
    end
    if KNOWN_HIDDEN_ADDON_CHANNELS[channelName:lower()] then
        return true
    end
    -- Random hash / background addon sync channels (e.g. CKH1L1244289Z1441)
    if not channelName:find(" ", 1, true) then
        local _, digitCount = channelName:gsub("%d", "")
        if digitCount >= 5 then
            return true
        end
    end
    return false
end

---@param text string
---@param segmentFn fun(seg: string): string
---@return string
local function transformPlainSegments(text, segmentFn)
    -- Skip WoW escape sequences (|cn...:, |cAARRGGBB, |r, |H...|h...|h, |h, |T...|t, |A...|a, ||)
    local parts = {}
    local idx = 1
    local len = #text
    while idx <= len do
        local pipePos = text:find("|", idx, true)
        if not pipePos then
            table.insert(parts, segmentFn(text:sub(idx)))
            break
        end
        if pipePos > idx then
            table.insert(parts, segmentFn(text:sub(idx, pipePos - 1)))
        end
        local code = text:sub(pipePos + 1, pipePos + 1)
        local nextIdx
        if code == "c" then
            if text:sub(pipePos + 2, pipePos + 2) == "n" then
                local colonPos = text:find(":", pipePos + 3, true)
                nextIdx = colonPos and (colonPos + 1) or (pipePos + 2)
            else
                nextIdx = pipePos + 10
            end
        elseif code == "r" or code == "h" or code == "|" then
            nextIdx = pipePos + 2
        elseif code == "H" then
            local endH = text:find("|h", pipePos + 2, true)
            if endH then
                local closeH = text:find("|h", endH + 2, true)
                nextIdx = closeH and (closeH + 2) or (endH + 2)
            else
                nextIdx = pipePos + 2
            end
        elseif code == "T" then
            local endT = text:find("|t", pipePos + 2, true)
            nextIdx = endT and (endT + 2) or (pipePos + 2)
        elseif code == "A" then
            local endA = text:find("|a", pipePos + 2, true)
            nextIdx = endA and (endA + 2) or (pipePos + 2)
        else
            nextIdx = pipePos + 1
        end
        table.insert(parts, text:sub(pipePos, nextIdx - 1))
        idx = nextIdx
    end
    return table.concat(parts)
end

---@param text string
---@param query? string
---@param colorHex? string
---@return string highlighted, boolean matched
function Util.HighlightText(text, query, colorHex)
    local needle = Util.Trim(query):lower()
    if needle == "" or type(text) ~= "string" or text == "" then
        return tostring(text or ""), false
    end

    local hex = colorHex or "ffd84d"
    local openTag = "|cff" .. hex
    local matchedAny = false

    local function highlightSegment(seg)
        if seg == "" then
            return seg
        end
        local lower = seg:lower()
        local out = {}
        local pos = 1
        local needleLen = #needle
        while true do
            local s, e = lower:find(needle, pos, true)
            if not s then
                table.insert(out, seg:sub(pos))
                break
            end
            matchedAny = true
            if s > pos then
                table.insert(out, seg:sub(pos, s - 1))
            end
            table.insert(out, openTag .. seg:sub(s, e) .. "|r")
            pos = e + 1
            if needleLen == 0 then
                break
            end
        end
        return table.concat(out)
    end

    return transformPlainSegments(text, highlightSegment), matchedAny
end

---@param text string
---@return string
function Util.LinkifyURLs(text)
    if type(text) ~= "string" or text == "" then
        return tostring(text or "")
    end
    if not text:find("://", 1, true) and not text:find("discord.gg/", 1, true) then
        return text
    end

    local function linkifySegment(seg)
        if seg == "" then
            return seg
        end
        local tokens = {}
        seg = seg:gsub("(https?://[%w%-%._~:/%?#%[%]@!%$&'%(%)%*%+,;=]+)", function(url)
            local clean, trail = url:match("^(.-)([%.,!%?;:]*)$")
            if not clean or clean == "" then
                return url
            end
            local tokenIdx = #tokens + 1
            tokens[tokenIdx] = "|Hsquawkerurl:" .. clean .. "|h|cff55b7ff" .. clean .. "|r|h"
            return "\001" .. tokenIdx .. "\001" .. (trail or "")
        end)
        seg = seg:gsub("(%f[%w]discord%.gg/[%w%-%_]+)", function(url)
            return "|Hsquawkerurl:https://" .. url .. "|h|cff55b7ff" .. url .. "|r|h"
        end)
        if #tokens > 0 then
            seg = seg:gsub("\001(%d+)\001", function(n)
                return tokens[tonumber(n)] or ""
            end)
        end
        return seg
    end

    return transformPlainSegments(text, linkifySegment)
end

local RAID_ICON_TOKENS = {
    rt1 = 1, star = 1,
    rt2 = 2, circle = 2, coin = 2,
    rt3 = 3, diamond = 3,
    rt4 = 4, triangle = 4,
    rt5 = 5, moon = 5,
    rt6 = 6, square = 6,
    rt7 = 7, cross = 7, x = 7,
    rt8 = 8, skull = 8,
}

---@param token string
---@return integer?
local function resolveRaidIconIndex(token)
    local lower = token:lower()
    local idx = RAID_ICON_TOKENS[lower]
    if idx then
        return idx
    end
    local iconTags = _G["ICON_TAG_LIST"]
    if type(iconTags) == "table" then
        local tagIdx = iconTags[lower]
        if type(tagIdx) == "number" and tagIdx >= 1 and tagIdx <= 8 then
            return tagIdx
        end
    end
    return nil
end

---Replaces WoW raid target tokens ({rt1}-{rt8}, {star}, {skull}, etc.) with inline textures,
---skipping existing WoW hyperlinks and escape sequences.
---@param text string
---@return string
function Util.ReplaceRaidIcons(text)
    if type(text) ~= "string" or text == "" then
        return tostring(text or "")
    end
    if not text:find("{", 1, true) then
        return text
    end

    local function replaceSegment(seg)
        if seg == "" or not seg:find("{", 1, true) then
            return seg
        end
        local replaced = seg:gsub("{([%w]+)}", function(token)
            local idx = resolveRaidIconIndex(token)
            if idx then
                return "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_" .. idx .. ":0|t"
            end
            return "{" .. token .. "}"
        end)
        return replaced
    end

    return transformPlainSegments(text, replaceSegment)
end

---Formats raw chat body text for display (clickable URLs + inline raid target icons).
---@param text string
---@return string
function Util.FormatChatText(text)
    return Util.ReplaceRaidIcons(Util.LinkifyURLs(text))
end

local CHANNEL_ALIASES = {
    services = "Trade (Services)",
    tradelocal = "Trade (Local)",
    lookingforgroup = "LFG",
    lfg = "LFG",
}

---@param channelName string
---@return string base, string? shard
local function stripTrailingShardNumber(channelName)
    -- Server-sharded channels on Forever can include a trailing shard index (e.g. "LookingForGroup 52")
    local base, shard = channelName:match("^(.-)%s+(%d+)$")
    if base and base ~= "" and shard and shard ~= "" then
        return Util.Trim(base), shard
    end
    return channelName, nil
end

---@param channelName string
---@return string
local function resolveChannelAlias(channelName)
    return CHANNEL_ALIASES[channelName:lower()] or channelName
end

---@param shard? string
---@return string?
function Util.FormatShardLabel(shard)
    if type(shard) ~= "string" or shard == "" then
        return nil
    end
    if shard:match("^%d+$") then
        return "Shard " .. shard
    end
    return "Shard · " .. shard
end

---@param channelBaseName? string
---@param channelName? string
---@return string channel, string? zone, string? shard
function Util.ParseChannelInfo(channelBaseName, channelName)
    local raw = channelBaseName
    if type(raw) ~= "string" or raw == "" then
        raw = channelName
    end
    if type(raw) ~= "string" or raw == "" then
        return "Channel", nil, nil
    end

    -- Strip leading channel index prefix (e.g. "2. Trade - City")
    raw = raw:gsub("^%d+%.%s*", "")
    raw = Util.Trim(raw)

    -- Split "<Base> - <Suffix>" (e.g. "General - Stormwind City", "World - English 52")
    local base, suffix = raw:match("^(.-)%s+%-%s+(.+)$")
    if (not base or base == "") and type(channelName) == "string" and channelName ~= "" then
        local fullClean = Util.Trim(channelName:gsub("^%d+%.%s*", ""))
        base, suffix = fullClean:match("^(.-)%s+%-%s+(.+)$")
    end
    if base and base ~= "" then
        local cleanBase, baseShard = stripTrailingShardNumber(Util.Trim(base))
        suffix = Util.Trim(suffix)
        local channel = resolveChannelAlias(cleanBase ~= "" and cleanBase or "Channel")
        local zone = nil
        local shard = baseShard

        if suffix ~= "" then
            if Util.IsShardSuffix(suffix) then
                shard = suffix
            elseif ns.ZONE_SCOPED_CHANNELS[channel] then
                zone = (suffix:lower() == "city") and "Capital City" or suffix
            end
        end
        return channel, zone, shard
    end

    local cleanRaw, shard = stripTrailingShardNumber(raw)
    if cleanRaw == "" then
        return "Channel", nil, shard
    end
    return resolveChannelAlias(cleanRaw), nil, shard
end

---@param channelBaseName? string
---@param channelName? string
---@return string
function Util.NormalizeChannelName(channelBaseName, channelName)
    local channel = Util.ParseChannelInfo(channelBaseName, channelName)
    return channel
end

---@param playerName string
---@return string key, string displayName
function Util.NormalizePlayer(playerName)
    local namePart, realmPart = playerName:match("^([^%-]+)%-(.+)$")
    local ownRealm = getOwnRealmCompact()
    local key
    local display

    if namePart and realmPart then
        local cleanRealm = realmPart:gsub("%s+", "")
        key = namePart .. "-" .. cleanRealm
        if ownRealm ~= "" and cleanRealm:lower() == ownRealm:lower() then
            display = namePart
        else
            display = namePart .. "-" .. cleanRealm
        end
    else
        key = (ownRealm ~= "" and (playerName .. "-" .. ownRealm)) or playerName
        display = playerName
    end

    local shortName = Safe.TryString(Ambiguate, playerName, "short")
    if shortName then
        -- Never let Ambiguate strip a WoW: Forever surname (first + last name)
        local hadSurname = display:find(" ", 1, true) ~= nil
        local keptSurname = shortName:find(" ", 1, true) ~= nil
        if not hadSurname or keptSurname then
            display = shortName
        end
    end

    return key, display
end

---Returns the best target string for WoW social APIs (whisper, invite, ignore),
---preserving the `-Realm` suffix for cross-realm players while using the clean
---display name for same-realm players.
---@param playerKey string
---@param player? SquawkerPlayer
---@return string
function Util.ResolveTargetName(playerKey, player)
    if type(playerKey) == "string" and playerKey ~= "" then
        local namePart, realmPart = playerKey:match("^([^%-]+)%-(.+)$")
        if namePart and realmPart and realmPart ~= "" then
            local ownRealm = getOwnRealmCompact()
            local cleanRealm = realmPart:gsub("%s+", "")
            if ownRealm ~= "" and cleanRealm:lower() ~= ownRealm:lower() then
                return namePart .. "-" .. cleanRealm
            end
            return (player and player.name) or namePart
        end
    end
    return (player and player.name) or playerKey
end

local CUSTOM_CHANNEL_PALETTE = {
    "6eb5d8",
    "8cd17d",
    "d4a5e8",
    "f2b880",
    "7fd4c8",
    "e89ca8",
    "b8d478",
    "98b2f2",
}

local BLIZZARD_CHAT_TYPE_MAP = {
    Local = "SAY",
    Say = "SAY",
    Yell = "YELL",
    Party = "PARTY",
    Instance = "INSTANCE_CHAT",
    Raid = "RAID",
    RaidWarning = "RAID_WARNING",
    ["Raid Warning"] = "RAID_WARNING",
    Guild = "GUILD",
    Officer = "OFFICER",
    Whisper = "WHISPER",
    WhisperInform = "WHISPER_INFORM",
    BNetWhisper = "BN_WHISPER",
    BNetWhisperInform = "BN_WHISPER_INFORM",
    System = "SYSTEM",
    BossEmote = "RAID_BOSS_EMOTE",
    BGAlert = "BG_SYSTEM_NEUTRAL",
    LootAlert = "LOOT",
    Combat = "COMBAT_XP_GAIN",
}

---@param info? table
---@return string?
local function chatTypeInfoToHex(info)
    if type(info) ~= "table" then
        return nil
    end
    local r = tonumber(info.r)
    local g = tonumber(info.g)
    local b = tonumber(info.b)
    if not r or not g or not b then
        return nil
    end
    r = math.max(0, math.min(1, r))
    g = math.max(0, math.min(1, g))
    b = math.max(0, math.min(1, b))
    return string.format("%02x%02x%02x", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

---@param channelName string
---@return string?
local function getBlizzardChannelColorHex(channelName)
    if not (ns.Store and ns.Store.GetSyncBlizzardChannelColors and ns.Store.GetSyncBlizzardChannelColors()) then
        return nil
    end
    local cti = _G["ChatTypeInfo"]
    if type(cti) ~= "table" then
        return nil
    end
    local chatType = BLIZZARD_CHAT_TYPE_MAP[channelName]
    if chatType then
        local hex = chatTypeInfoToHex(cti[chatType])
        if hex then
            return hex
        end
        if chatType == "WHISPER_INFORM" then
            return chatTypeInfoToHex(cti["WHISPER"])
        elseif chatType == "BN_WHISPER_INFORM" then
            return chatTypeInfoToHex(cti["BN_WHISPER"])
        end
        return nil
    end
    if ns.Actions and ns.Actions.GetJoinedChannelInfo then
        local info = ns.Actions.GetJoinedChannelInfo(channelName)
        if info and type(info.index) == "number" and info.index > 0 then
            return chatTypeInfoToHex(cti["CHANNEL" .. tostring(info.index)])
                or chatTypeInfoToHex(cti["CHANNEL"])
        end
    end
    return nil
end

---@return { key: string, label: string, path: string }[]
function Util.GetAvailableChatFonts()
    local list = {}
    local seenPath = {}
    local seenLabel = {}
    local builtIn = ns.CHAT_FONTS or {}
    for i = 1, #builtIn do
        local f = builtIn[i]
        table.insert(list, { key = f.key, label = f.label, path = f.path })
        if type(f.path) == "string" then
            seenPath[f.path:gsub("/", "\\"):lower()] = true
        end
        if type(f.label) == "string" then
            seenLabel[f.label:lower()] = true
        end
    end

    local libStub = _G["LibStub"]
    if type(libStub) == "function" or (type(libStub) == "table" and getmetatable(libStub) and getmetatable(libStub).__call) then
        local ok, lsm = pcall(libStub, "LibSharedMedia-3.0", true)
        if ok and type(lsm) == "table" and type(lsm.List) == "function" and type(lsm.Fetch) == "function" then
            local okList, names = pcall(lsm.List, lsm, "font")
            if okList and type(names) == "table" then
                local sorted = {}
                for i = 1, #names do
                    if type(names[i]) == "string" and names[i] ~= "" then
                        table.insert(sorted, names[i])
                    end
                end
                table.sort(sorted)
                for i = 1, #sorted do
                    local name = sorted[i]
                    local okFetch, path = pcall(lsm.Fetch, lsm, "font", name, true)
                    local normPath = (okFetch and type(path) == "string" and path ~= "") and path:gsub("/", "\\"):lower() or nil
                    local normLabel = name:lower()
                    if normPath and not seenPath[normPath] and not seenLabel[normLabel] then
                        seenPath[normPath] = true
                        seenLabel[normLabel] = true
                        table.insert(list, {
                            key = "lsm:" .. name,
                            label = name,
                            path = path,
                        })
                    end
                end
            end
        end
    end

    return list
end

---@param fontKey? string
---@return string path
function Util.ResolveChatFontPath(fontKey)
    local key = (type(fontKey) == "string" and fontKey ~= "") and fontKey or "default"
    local builtIn = ns.CHAT_FONTS or {}
    for i = 1, #builtIn do
        if builtIn[i].key == key then
            if key == "default" and type(_G["STANDARD_TEXT_FONT"]) == "string" and _G["STANDARD_TEXT_FONT"] ~= "" then
                return _G["STANDARD_TEXT_FONT"]
            end
            return builtIn[i].path
        end
    end
    if key:sub(1, 4) == "lsm:" then
        local lsmName = key:sub(5)
        local libStub = _G["LibStub"]
        if type(libStub) == "function" or (type(libStub) == "table" and getmetatable(libStub) and getmetatable(libStub).__call) then
            local ok, lsm = pcall(libStub, "LibSharedMedia-3.0", true)
            if ok and type(lsm) == "table" and type(lsm.Fetch) == "function" then
                local okFetch, path = pcall(lsm.Fetch, lsm, "font", lsmName, true)
                if okFetch and type(path) == "string" and path ~= "" then
                    return path
                end
            end
        end
    end
    if type(_G["STANDARD_TEXT_FONT"]) == "string" and _G["STANDARD_TEXT_FONT"] ~= "" then
        return _G["STANDARD_TEXT_FONT"]
    end
    return "Fonts\\FRIZQT__.TTF"
end

---@param channelName? string
---@return string hex
function Util.GetChannelColor(channelName)
    if type(channelName) ~= "string" or channelName == "" then
        return "6eb5d8"
    end
    local synced = getBlizzardChannelColorHex(channelName)
    if synced then
        return synced
    end
    local known = ns.CHANNEL_COLORS[channelName]
    if known then
        return known
    end
    local hash = 0
    for i = 1, #channelName do
        hash = (hash * 31 + channelName:byte(i)) % 1000003
    end
    return CUSTOM_CHANNEL_PALETTE[(hash % #CUSTOM_CHANNEL_PALETTE) + 1]
end

-- Group-thread message subtypes that get an inline colored tag (plain Party chat stays untagged)
---@type table<string, string>
local GROUP_CHAT_TAG_LABELS = {
    Instance = "Instance",
    Raid = "Raid",
    RaidWarning = "Raid Warning",
    BossEmote = "Boss",
    BGAlert = "BG",
    LootAlert = "LOOT",
    Roll = "Roll",
}

---@param chatType? string Group message subtype stored on SquawkerPartyMessage.chatType
---@return string tag Colored "[Label] " prefix, or "" for untagged types (e.g. Party)
function Util.FormatGroupChatTag(chatType)
    if type(chatType) ~= "string" then
        return ""
    end
    local label = GROUP_CHAT_TAG_LABELS[chatType]
    if not label then
        return ""
    end
    return "|cff" .. Util.GetChannelColor(chatType) .. "[" .. label .. "]|r "
end

---@param text? string
---@return string
function Util.StripChatFormatting(text)
    if type(text) ~= "string" or text == "" then
        return ""
    end
    local s = text
    s = s:gsub("|H[^|]*|h(.-)|h", "%1")
    s = s:gsub("|c%x%x%x%x%x%x%x%x", "")
    s = s:gsub("|cn[^:]+:", "")
    s = s:gsub("|r", "")
    s = s:gsub("|T.-|t", "")
    s = s:gsub("|A.-|a", "")
    s = s:gsub("||", "|")
    return s
end

---Removes only color escape sequences (|cAARRGGBB, |cn...:, |r), preserving hyperlinks and inline textures.
---@param text? string
---@return string
function Util.StripColorFormatting(text)
    if type(text) ~= "string" or text == "" then
        return ""
    end
    local s = text
    s = s:gsub("|c%x%x%x%x%x%x%x%x", "")
    s = s:gsub("|cn[^:]+:", "")
    s = s:gsub("|r", "")
    return s
end

---@param soundKey? string
---@return boolean played
function Util.PlayAlertSound(soundKey)
    if type(soundKey) ~= "string" or soundKey == "" or soundKey == "none" then
        return false
    end
    local byKey = ns.AlertSounds and ns.AlertSounds.BY_KEY
    local opt = byKey and byKey[soundKey] or nil
    if not opt or not opt.fallbackId or not PlaySound then
        return false
    end
    local soundKit = _G["SOUNDKIT"]
    local soundId = (soundKit and opt.soundKitKey and soundKit[opt.soundKitKey]) or opt.fallbackId
    local ok = Safe.TryCall(PlaySound, soundId, "Master")
    return ok
end

---@param soundKey? string
---@return boolean played
function Util.PlayUISound(soundKey)
    if type(soundKey) ~= "string" or soundKey == "" then
        return false
    end
    local store = ns.Store
    if store and store.GetUISoundsEnabled and not store.GetUISoundsEnabled() then
        return false
    end
    local def = ns.UISounds and ns.UISounds[soundKey] or nil
    if not def or not def.fallbackId or not PlaySound then
        return false
    end
    local soundKit = _G["SOUNDKIT"]
    local soundId = (soundKit and def.soundKitKey and soundKit[def.soundKitKey]) or def.fallbackId
    local ok = Safe.TryCall(PlaySound, soundId, "SFX")
    return ok
end

---@return string?
function Util.GetSelfFirstName()
    local full = Util.GetSelfIdentity()
    if type(full) ~= "string" or full == "" then
        return nil
    end
    local noRealm = Util.StripRealm(full)
    local first = noRealm:match("^(%S+)") or noRealm
    return (first ~= "") and first or nil
end

---@param input string|string[]|nil
---@return string[]
function Util.ParseKeywordList(input)
    local rawItems = {}
    if type(input) == "table" then
        for i = 1, #input do
            if type(input[i]) == "string" then
                table.insert(rawItems, input[i])
            end
        end
    elseif type(input) == "string" then
        for part in input:gmatch("[^,\n]+") do
            table.insert(rawItems, part)
        end
    end

    local out = {}
    local seen = {}
    for i = 1, #rawItems do
        local kw = Util.Trim(rawItems[i])
        if #kw >= 2 then
            local lower = kw:lower()
            if not seen[lower] then
                seen[lower] = true
                table.insert(out, kw)
                if #out >= 30 then
                    break
                end
            end
        end
    end
    return out
end

---@param lowerPlain string
---@param keyword string
---@return boolean
local function matchesKeywordInPlain(lowerPlain, keyword)
    local needle = keyword:lower()
    if #needle < 2 then
        return false
    end
    if needle:match("^[%w]+$") then
        return lowerPlain:find("%f[%w]" .. needle .. "%f[%W]") ~= nil
    end
    return lowerPlain:find(needle, 1, true) ~= nil
end

---@param text? string
---@param keywords? string[]
---@param selfFirstName? string
---@return string? matchedKeyword
function Util.MatchAlertKeyword(text, keywords, selfFirstName)
    if type(text) ~= "string" or text == "" then
        return nil
    end
    local hasSelf = type(selfFirstName) == "string" and #selfFirstName >= 2
    local hasKw = type(keywords) == "table" and #keywords > 0
    if not hasSelf and not hasKw then
        return nil
    end

    local plainLower = Util.StripChatFormatting(text):lower()
    if hasSelf and matchesKeywordInPlain(plainLower, selfFirstName) then
        return selfFirstName
    end
    if hasKw and keywords then
        for i = 1, #keywords do
            local kw = keywords[i]
            if type(kw) == "string" and matchesKeywordInPlain(plainLower, kw) then
                return kw
            end
        end
    end
    return nil
end

---@param text string
---@param keywords? string[]
---@param selfFirstName? string
---@param colorHex? string
---@return string highlighted, boolean matched, string? matchedKeyword
function Util.HighlightAlertKeywords(text, keywords, selfFirstName, colorHex)
    local matched = Util.MatchAlertKeyword(text, keywords, selfFirstName)
    if not matched then
        return text, false, nil
    end
    local highlighted = Util.HighlightText(text, matched, colorHex or "ffaa33")
    return highlighted, true, matched
end

---Parses a chat search query into a positive search string and any `-term` exclusions.
---Example: `"lf -boost -gdkp"` -> `"lf"`, `{ "boost", "gdkp" }`.
---@param query? string
---@return string positiveQuery, string[] excludeTerms
function Util.ParseSearchQuery(query)
    local trimmed = Util.Trim(query)
    if trimmed == "" then
        return "", {}
    end
    local posParts = {}
    local excludes = {}
    for token in trimmed:gmatch("%S+") do
        if token:sub(1, 1) == "-" and #token >= 2 then
            local term = token:sub(2):lower()
            if term ~= "" then
                table.insert(excludes, term)
            end
        else
            table.insert(posParts, token)
        end
    end
    return table.concat(posParts, " "), excludes
end

---@param haystackLower string
---@param positiveLower string
---@param excludeTerms? string[]
---@return boolean
function Util.MatchesSearchQuery(haystackLower, positiveLower, excludeTerms)
    if type(excludeTerms) == "table" then
        for i = 1, #excludeTerms do
            if haystackLower:find(excludeTerms[i], 1, true) then
                return false
            end
        end
    end
    if positiveLower ~= "" and not haystackLower:find(positiveLower, 1, true) then
        return false
    end
    return true
end

---Splits a long outgoing chat message into chunks of at most `maxBytes` (default 255),
---splitting cleanly on word boundaries without ever breaking WoW hyperlinks or UTF-8 characters.
---Expands standard WoW chat unit tokens (%t/%T/%n/%N -> target, %f/%F -> focus)
---outside WoW hyperlinks while guarding 12.0 secret unit names.
---@param text string
---@return string
function Util.ExpandChatTokens(text)
    if type(text) ~= "string" or not text:find("%", 1, true) then
        return text
    end

    local function resolveUnitToken(unit, fallback, literal)
        if not UnitName then
            return fallback
        end
        local name = UnitName(unit)
        if Util.HasSecret(name) then
            return literal
        end
        if type(name) == "string" and name ~= "" then
            return name
        end
        return fallback
    end

    local function expandPlainSegment(seg)
        if not seg:find("%", 1, true) then
            return seg
        end
        local out = {}
        local len = #seg
        local i = 1
        while i <= len do
            local p = seg:find("%", i, true)
            if not p then
                table.insert(out, seg:sub(i))
                break
            end
            if p > i then
                table.insert(out, seg:sub(i, p - 1))
            end
            local tok = seg:sub(p + 1, p + 1)
            local lower = tok:lower()
            local prevCh = (p > 1) and seg:sub(p - 1, p - 1) or ""
            local nextCh = (p + 2 <= len) and seg:sub(p + 2, p + 2) or ""
            local boundaryOk = (prevCh == "" or (not prevCh:match("[%w%%]")))
                and (nextCh == "" or (not nextCh:match("%w")))
            if boundaryOk and (lower == "t" or lower == "n") then
                table.insert(out, resolveUnitToken("target", "<no target>", "%" .. tok))
                i = p + 2
            elseif boundaryOk and lower == "f" then
                table.insert(out, resolveUnitToken("focus", "<no focus>", "%" .. tok))
                i = p + 2
            else
                table.insert(out, "%")
                i = p + 1
            end
        end
        return table.concat(out)
    end

    -- Skip WoW hyperlinks (|cxxxxxxxx|H...|h...|h|r or |H...|h...|h)
    local parts = {}
    local idx = 1
    local total = #text
    while idx <= total do
        local cs, ce = text:find("|c%x%x%x%x%x%x%x%x|H.-|h.-|h|r", idx)
        local hs, he = text:find("|H.-|h.-|h", idx)
        local ms, me = nil, nil
        if cs and (not hs or cs <= hs) then
            ms, me = cs, ce
        elseif hs then
            ms, me = hs, he
        end
        if ms and me then
            if ms > idx then
                table.insert(parts, expandPlainSegment(text:sub(idx, ms - 1)))
            end
            table.insert(parts, text:sub(ms, me))
            idx = me + 1
        else
            table.insert(parts, expandPlainSegment(text:sub(idx)))
            break
        end
    end
    return table.concat(parts)
end

---@param text string
---@param maxBytes? integer
---@return string[] chunks
function Util.SplitChatMessage(text, maxBytes)
    if type(text) ~= "string" then
        return {}
    end
    local trimmed = Util.Trim(text)
    if trimmed == "" then
        return {}
    end
    local limit = (type(maxBytes) == "number" and maxBytes >= 4) and math.floor(maxBytes) or 255
    if #trimmed <= limit then
        return { trimmed }
    end

    -- Tokenize into atomic pieces: full color+hyperlink escapes, bare hyperlinks, or plain runs
    local tokens = {}
    local idx = 1
    local len = #trimmed
    while idx <= len do
        local pipePos = trimmed:find("|", idx, true)
        if not pipePos then
            table.insert(tokens, { text = trimmed:sub(idx), atomic = false })
            break
        end
        if pipePos > idx then
            table.insert(tokens, { text = trimmed:sub(idx, pipePos - 1), atomic = false })
        end
        -- Check for |cAARRGGBB|H...|h...|h|r or |cn...:|H...|h...|h|r
        local code = trimmed:sub(pipePos + 1, pipePos + 1)
        local endPos = nil
        if code == "c" then
            local afterColor
            if trimmed:sub(pipePos + 2, pipePos + 2) == "n" then
                local colon = trimmed:find(":", pipePos + 3, true)
                afterColor = colon and (colon + 1) or nil
            else
                afterColor = pipePos + 10
            end
            if afterColor and trimmed:sub(afterColor, afterColor + 1) == "|H" then
                local h1 = trimmed:find("|h", afterColor + 2, true)
                local h2 = h1 and trimmed:find("|h", h1 + 2, true) or nil
                if h2 then
                    local afterH = h2 + 2
                    if trimmed:sub(afterH, afterH + 1) == "|r" then
                        endPos = afterH + 1
                    else
                        endPos = h2 + 1
                    end
                end
            end
        elseif code == "H" then
            local h1 = trimmed:find("|h", pipePos + 2, true)
            local h2 = h1 and trimmed:find("|h", h1 + 2, true) or nil
            if h2 then
                endPos = h2 + 1
            end
        end

        if endPos then
            table.insert(tokens, { text = trimmed:sub(pipePos, endPos), atomic = true })
            idx = endPos + 1
        else
            table.insert(tokens, { text = "|", atomic = false })
            idx = pipePos + 1
        end
    end

    -- Further split non-atomic segments into word/whitespace units
    local units = {}
    for i = 1, #tokens do
        local tok = tokens[i]
        if tok.atomic then
            table.insert(units, tok)
        else
            local seg = tok.text
            local pos = 1
            local segLen = #seg
            while pos <= segLen do
                local wsS, wsE = seg:find("%s+", pos)
                if wsS == pos then
                    table.insert(units, { text = seg:sub(wsS, wsE), atomic = false, isSpace = true })
                    pos = wsE + 1
                elseif wsS then
                    table.insert(units, { text = seg:sub(pos, wsS - 1), atomic = false })
                    pos = wsS
                else
                    table.insert(units, { text = seg:sub(pos), atomic = false })
                    break
                end
            end
        end
    end

    -- Helper to split an oversized plain word without cutting a UTF-8 multibyte character
    local function splitLongWord(word, maxLen)
        local parts = {}
        local p = 1
        local wLen = #word
        while p <= wLen do
            local e = math.min(wLen, p + maxLen - 1)
            if e < wLen then
                -- Back up if the next byte is a UTF-8 continuation byte (0x80..0xBF)
                while e >= p do
                    local nextByte = word:byte(e + 1)
                    if nextByte and nextByte >= 128 and nextByte < 192 then
                        e = e - 1
                    else
                        break
                    end
                end
                if e < p then
                    e = math.min(wLen, p + maxLen - 1)
                end
            end
            table.insert(parts, word:sub(p, e))
            p = e + 1
        end
        return parts
    end

    local chunks = {}
    local cur = ""

    local function flush()
        local c = Util.Trim(cur)
        if c ~= "" then
            table.insert(chunks, c)
        end
        cur = ""
    end

    for i = 1, #units do
        local u = units[i]
        local piece = u.text
        if u.isSpace then
            if cur ~= "" and (#cur + #piece) <= limit then
                cur = cur .. piece
            elseif cur ~= "" then
                flush()
            end
        elseif (#cur + #piece) <= limit then
            cur = cur .. piece
        else
            if cur ~= "" then
                flush()
            end
            if #piece <= limit or u.atomic then
                cur = piece
            else
                local subParts = splitLongWord(piece, limit)
                for j = 1, #subParts do
                    if j < #subParts then
                        table.insert(chunks, subParts[j])
                    else
                        cur = subParts[j]
                    end
                end
            end
        end
    end
    flush()
    return chunks
end

---@class SquawkerCompiledGlobalPattern
---@field pattern string
---@field order integer[]
---@field maxSlot integer

---@type table<string, SquawkerCompiledGlobalPattern>
local compiledGlobalPatterns = {}

---@param raw string
---@return SquawkerCompiledGlobalPattern
local function compileGlobalPattern(raw)
    local cached = compiledGlobalPatterns[raw]
    if cached then
        return cached
    end
    local parts = { "^" }
    local order = {}
    local maxSlot = 0
    local seq = 0
    local i = 1
    local len = #raw
    while i <= len do
        local ch = raw:sub(i, i)
        if ch == "%" then
            local nextCh = raw:sub(i + 1, i + 1)
            if nextCh == "%" then
                table.insert(parts, "%%")
                i = i + 2
            elseif nextCh == "s" then
                seq = seq + 1
                table.insert(parts, "(.+)")
                table.insert(order, seq)
                if seq > maxSlot then
                    maxSlot = seq
                end
                i = i + 2
            elseif nextCh == "d" then
                seq = seq + 1
                table.insert(parts, "(%d+)")
                table.insert(order, seq)
                if seq > maxSlot then
                    maxSlot = seq
                end
                i = i + 2
            else
                local posStr, spec = raw:match("^%%(%d+)%$([sd])", i)
                if posStr and spec then
                    local slot = tonumber(posStr) or (seq + 1)
                    table.insert(parts, (spec == "d") and "(%d+)" or "(.+)")
                    table.insert(order, slot)
                    if slot > maxSlot then
                        maxSlot = slot
                    end
                    i = i + #posStr + 3
                else
                    table.insert(parts, "%%")
                    i = i + 1
                end
            end
        else
            local escaped = ch:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
            if i == len and ch == "." then
                table.insert(parts, "%.?")
            else
                table.insert(parts, escaped)
            end
            i = i + 1
        end
    end
    table.insert(parts, "$")
    local entry = {
        pattern = table.concat(parts),
        order = order,
        maxSlot = maxSlot,
    }
    compiledGlobalPatterns[raw] = entry
    return entry
end

---Matches `text` against a Blizzard localized global format string (supporting `%s`, `%d`, and `%N$s`/`%N$d`).
---Returns `true` followed by captured values in logical format-argument order, or `false` if unmatched.
---@param text string
---@param globalName string
---@return boolean matched, ...
function Util.MatchGlobalString(text, globalName)
    if type(text) ~= "string" or text == "" or type(globalName) ~= "string" then
        return false
    end
    local raw = _G[globalName]
    if type(raw) ~= "string" or raw == "" then
        return false
    end
    local compiled = compileGlobalPattern(raw)
    if compiled.maxSlot == 0 then
        return text:match(compiled.pattern) ~= nil
    end
    local caps = { text:match(compiled.pattern) }
    if #caps == 0 then
        return false
    end
    local ordered = {}
    for i = 1, #compiled.order do
        ordered[compiled.order[i]] = caps[i]
    end
    return true, unpack(ordered, 1, compiled.maxSlot)
end

---Returns a monotonic timestamp in seconds (`GetTime()` when available, falling back to `time()`).
---@return number
function Util.NowMono()
    return Safe.TryNumber(GetTime) or time()
end

---Creates a simple deduplicating event listener registry with `pcall`-guarded dispatch.
---@return SquawkerEventEmitter
function Util.CreateEventEmitter()
    ---@type fun(...)[]
    local listeners = {}
    return {
        Register = function(fn)
            if type(fn) ~= "function" then
                return
            end
            for i = 1, #listeners do
                if listeners[i] == fn then
                    return
                end
            end
            table.insert(listeners, fn)
        end,
        Notify = function(...)
            for i = 1, #listeners do
                pcall(listeners[i], ...)
            end
        end,
        Clear = function()
            wipe(listeners)
        end,
    }
end

---Returns the numeric `(homeCategory, instanceCategory)` constants for WoW group APIs.
---@return integer home, integer instance
function Util.GetPartyCategories()
    local home = _G["LE_PARTY_CATEGORY_HOME"] or (Enum and Enum.PartyCategory and Enum.PartyCategory.Home) or 1
    local instance = _G["LE_PARTY_CATEGORY_INSTANCE"] or (Enum and Enum.PartyCategory and Enum.PartyCategory.Instance) or 2
    return home, instance
end

---Returns an ordered list of active group unit tokens (`raid1..N` or `party1..N`, optionally including `"player"`).
---@param includePlayer? boolean
---@return string[]
function Util.GetGroupUnitTokens(includePlayer)
    local tokens = {}
    local isRaid = IsInRaid and IsInRaid()
    if isRaid then
        local count = (GetNumGroupMembers and GetNumGroupMembers()) or 0
        if count < 1 then
            count = 40
        end
        for i = 1, count do
            table.insert(tokens, "raid" .. i)
        end
    else
        if includePlayer then
            table.insert(tokens, "player")
        end
        local subCount = (GetNumSubgroupMembers and GetNumSubgroupMembers()) or 0
        if subCount < 1 and IsInGroup and IsInGroup() then
            subCount = 4
        end
        for i = 1, subCount do
            table.insert(tokens, "party" .. i)
        end
    end
    return tokens
end

local ITEM_QUALITY_BY_HEX = {
    ["9d9d9d"] = 0,
    ["ffffff"] = 1,
    ["1eff00"] = 2,
    ["0070dd"] = 3,
    ["a335ee"] = 4,
    ["ff8000"] = 5,
    ["e6cc80"] = 6,
    ["00ccff"] = 7,
}

---Extracts `(itemName, itemID, quality, icon)` from an item link, consulting `C_Item` when available.
---@param itemLink? string
---@return string? itemName, integer? itemID, integer quality, integer|string? icon
function Util.ParseItemLinkMeta(itemLink)
    if type(itemLink) ~= "string" or itemLink == "" then
        return nil, nil, 1, nil
    end
    local itemName = itemLink:match("|h%[([^%]]+)%]|h") or itemLink:match("%[(.-)%]")
    local itemID = tonumber(itemLink:match("|Hitem:(%d+)")) or tonumber(itemLink:match("item:(%d+)"))
    local cnQ = tonumber(itemLink:match("|cnIQ(%d+):"))
    local hex = itemLink:match("|c%x%x(%x%x%x%x%x%x)")
    local quality = cnQ or (hex and ITEM_QUALITY_BY_HEX[hex:lower()]) or 1
    local icon = nil

    if C_Item then
        local ok, id, _, _, _, tex = Safe.TryCall(C_Item.GetItemInfoInstant, itemLink)
        if ok then
            if type(id) == "number" and id > 0 then
                itemID = id
            end
            if tex then
                icon = tex
            end
        end
        local qById = Safe.TryNumber(C_Item.GetItemQualityByID, itemLink)
        if qById then
            quality = qById
        end
        local okI, name, _, q, _, _, _, _, _, _, texI = Safe.TryCall(C_Item.GetItemInfo, itemLink)
        if okI then
            if type(name) == "string" and name ~= "" then
                itemName = name
            end
            if type(q) == "number" then
                quality = q
            end
            if texI then
                icon = texI
            end
        end
    end

    return itemName, itemID, quality, icon
end

local eventSeqCounter = 0
local eventSeqByObj = setmetatable({}, { __mode = "k" })

---Returns a strictly increasing session-scoped sequence number for ordering same-second events.
---@return integer
function Util.NextEventSeq()
    eventSeqCounter = eventSeqCounter + 1
    return eventSeqCounter
end

---Stamps an in-memory object with the next session sequence number (without mutating SavedVariables).
---@param obj table?
---@return integer
function Util.StampEventSeq(obj)
    local seq = Util.NextEventSeq()
    if type(obj) == "table" then
        eventSeqByObj[obj] = seq
    end
    return seq
end

---Returns the session sequence number previously stamped on `obj`, or nil if none.
---@param obj table?
---@return integer?
function Util.GetEventSeq(obj)
    if type(obj) ~= "table" then
        return nil
    end
    return eventSeqByObj[obj]
end
