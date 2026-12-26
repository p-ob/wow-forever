-- Shared P-OB unit & player identity helpers for WoW: Forever.
-- Preserves multi-word surnames (e.g. "Longbottom Pipeweed") via GetPlayerInfoByGUID
-- and UnitFullName, handles spaced vs compact realm names, and guards 12.0 secret values.
-- Uses a LibStub-style version guard so the newest embedded copy wins when
-- multiple P-OB addons are installed side-by-side.

local IDENTITY_VERSION = 1

---@type POBCoreLib
local lib = _G["POBCore"]
if type(lib) ~= "table" then
    ---@diagnostic disable-next-line: missing-fields
    lib = {}
    _G["POBCore"] = lib
end
if (lib._identityVersion or 0) >= IDENTITY_VERSION then
    return
end
lib._identityVersion = IDENTITY_VERSION

local Safe = lib.Safe
local Identity = lib.Identity
if type(Identity) ~= "table" then
    ---@diagnostic disable-next-line: missing-fields
    Identity = {}
    lib.Identity = Identity
end

---@param v any
---@return boolean
local function isSecret(v)
    return Safe ~= nil and Safe.IsSecret(v) or false
end

---@param fn any
---@param ... any
---@return boolean, any ...
local function tryCall(fn, ...)
    if Safe and Safe.TryCall then
        return Safe.TryCall(fn, ...)
    end
    if type(fn) ~= "function" then
        return false
    end
    return pcall(fn, ...)
end

---@param fn any
---@param ... any
---@return string?
local function tryString(fn, ...)
    if Safe and Safe.TryString then
        return Safe.TryString(fn, ...)
    end
    local ok, val = tryCall(fn, ...)
    if ok and type(val) == "string" and val ~= "" then
        return val
    end
    return nil
end

--- Strips whitespace from a non-secret realm name (e.g. "Doomhammer Keep" -> "DoomhammerKeep").
---@param realm any
---@return string?
function Identity.CompactRealm(realm)
    if isSecret(realm) or type(realm) ~= "string" then
        return nil
    end
    local compact = realm:gsub("%s+", "")
    if compact == "" then
        return nil
    end
    return compact
end

--- Returns the player's raw realm name and space-stripped compact realm name (or nil if unavailable).
---@return string? rawRealm, string? compactRealm
function Identity.GetOwnRealm()
    local raw = tryString(GetRealmName)
    if not raw then
        return nil, nil
    end
    local trimmed = raw:match("^%s*(.-)%s*$") or ""
    if trimmed == "" then
        return nil, nil
    end
    return trimmed, Identity.CompactRealm(trimmed)
end

--- Resolves a unit's full display name, realm, and GUID using 12.0 secret-safe calls.
--- Prefers `GetPlayerInfoByGUID(UnitGUID(unit))` so WoW: Forever multi-word surnames
--- (e.g. `"Longbottom Pipeweed"`) are preserved even when `UnitName` returns first name only.
---@param unit string
---@return string? fullName, string? realm, string? guid
function Identity.GetUnitFullName(unit)
    if type(unit) ~= "string" or unit == "" then
        return nil, nil, nil
    end
    local guid = tryString(UnitGUID, unit)

    if guid and type(GetPlayerInfoByGUID) == "function" then
        local ok, _, _, _, _, _, infoName, infoRealm = tryCall(GetPlayerInfoByGUID, guid)
        if ok and not isSecret(infoName) and type(infoName) == "string" then
            local cleanName = infoName:match("^%s*(.-)%s*$") or ""
            if cleanName ~= "" then
                local cleanRealm = (not isSecret(infoRealm) and type(infoRealm) == "string" and infoRealm ~= "")
                    and (infoRealm:match("^%s*(.-)%s*$") or nil)
                    or nil
                return cleanName, cleanRealm, guid
            end
        end
    end

    if type(UnitFullName) == "function" then
        local ok, fullName, fullRealm = tryCall(UnitFullName, unit)
        if ok and not isSecret(fullName) and type(fullName) == "string" then
            local cleanName = fullName:match("^%s*(.-)%s*$") or ""
            if cleanName ~= "" then
                local cleanRealm = (not isSecret(fullRealm) and type(fullRealm) == "string" and fullRealm ~= "")
                    and (fullRealm:match("^%s*(.-)%s*$") or nil)
                    or nil
                return cleanName, cleanRealm, guid
            end
        end
    end

    if type(UnitName) == "function" then
        local ok, name, realm = tryCall(UnitName, unit)
        if ok and not isSecret(name) and type(name) == "string" then
            local cleanName = name:match("^%s*(.-)%s*$") or ""
            if cleanName ~= "" then
                local cleanRealm = (not isSecret(realm) and type(realm) == "string" and realm ~= "")
                    and (realm:match("^%s*(.-)%s*$") or nil)
                    or nil
                return cleanName, cleanRealm, guid
            end
        end
    end

    return nil, nil, guid
end

---@param r any
---@return string?
local function cleanNonEmpty(r)
    if isSecret(r) or type(r) ~= "string" then
        return nil
    end
    local trimmed = r:match("^%s*(.-)%s*$") or ""
    if trimmed == "" then
        return nil
    end
    return trimmed
end

---@param keys string[]
---@param seen table<string, boolean>
---@param name any
---@param realm? string
---@param includeBare boolean
local function addUnitIdentityKeys(keys, seen, name, realm, includeBare)
    local cleanName = cleanNonEmpty(name)
    if not cleanName then
        return
    end

    local function push(k)
        local lk = string.lower(k)
        if not seen[lk] then
            seen[lk] = true
            keys[#keys + 1] = lk
        end
    end

    local cleanRealm = cleanNonEmpty(realm)
    if cleanRealm then
        push(cleanName .. "-" .. cleanRealm)
        local compactRealm = cleanRealm:gsub("%s+", "")
        if compactRealm ~= "" and compactRealm ~= cleanRealm then
            push(cleanName .. "-" .. compactRealm)
        end
    end
    if includeBare or not cleanRealm then
        push(cleanName)
    end
end

--- Builds a deduplicated list of lowercase chat identity keys for `unit`
--- covering `GetPlayerInfoByGUID`, `UnitFullName`, and `UnitName`, with both
--- spaced and compact realm forms. Preserves any resolved remote realm across all
--- sources without aliasing to the player's local realm; falls back to the player's
--- realm only when no unit realm is reported.
---@param unit string
---@return string[]
function Identity.GetUnitChatKeys(unit)
    local keys = {}
    local seen = {}
    if type(unit) ~= "string" or unit == "" then
        return keys
    end
    local ownRealm, ownCompact = Identity.GetOwnRealm()

    ---@type { name: string, realm?: string }[]
    local sources = {}
    ---@type string?
    local resolvedUnitRealm = nil

    local function collect(rawName, rawRealm)
        local n = cleanNonEmpty(rawName)
        local r = cleanNonEmpty(rawRealm)
        if r and not resolvedUnitRealm then
            resolvedUnitRealm = r
        end
        if n then
            sources[#sources + 1] = { name = n, realm = r }
        end
    end

    if type(UnitGUID) == "function" and type(GetPlayerInfoByGUID) == "function" then
        local guid = tryString(UnitGUID, unit)
        if guid and guid ~= "" then
            local ok, _, _, _, _, _, infoName, infoRealm = tryCall(GetPlayerInfoByGUID, guid)
            if ok then
                collect(infoName, infoRealm)
            end
        end
    end

    if type(UnitFullName) == "function" then
        local ok, fullName, fullRealm = tryCall(UnitFullName, unit)
        if ok then
            collect(fullName, fullRealm)
        end
    end

    if type(UnitName) == "function" then
        local ok, n, r = tryCall(UnitName, unit)
        if ok then
            collect(n, r)
        end
    end

    local isSelfUnit = (unit == "player")
        or (type(UnitIsUnit) == "function" and UnitIsUnit(unit, "player") == true)

    local effectiveRealm = resolvedUnitRealm or ownRealm
    local isRemote = false
    if (not isSelfUnit) and resolvedUnitRealm and ownCompact then
        local unitCompact = Identity.CompactRealm(resolvedUnitRealm)
        if unitCompact and string.lower(unitCompact) ~= string.lower(ownCompact) then
            isRemote = true
        end
    end

    for i = 1, #sources do
        local src = sources[i]
        addUnitIdentityKeys(keys, seen, src.name, src.realm or effectiveRealm, not isRemote)
        if isSelfUnit and ownRealm and ownRealm ~= (src.realm or effectiveRealm) then
            addUnitIdentityKeys(keys, seen, src.name, ownRealm, true)
        end
    end

    return keys
end

--- Returns true if `ownerKey` identifies the local `"player"` character
--- (handles WoW: Forever two-word surnames and spaced or compact `-Realm` suffixes;
--- a realm-qualified key from a different realm returns false even if the name matches).
---@param ownerKey? string
---@return boolean
function Identity.IsSelfOwnerKey(ownerKey)
    if isSecret(ownerKey) or type(ownerKey) ~= "string" then
        return false
    end
    local trimmed = ownerKey:match("^%s*(.-)%s*$") or ""
    if trimmed == "" then
        return false
    end
    local lowerOwner = string.lower(trimmed)
    local compactOwner = nil
    local dashIdx = string.find(lowerOwner, "-", 1, true)
    if dashIdx then
        local namePart = string.sub(lowerOwner, 1, dashIdx - 1)
        local realmPart = string.sub(lowerOwner, dashIdx + 1):gsub("%s+", "")
        if realmPart ~= "" then
            compactOwner = namePart .. "-" .. realmPart
        end
    end
    local selfKeys = Identity.GetUnitChatKeys("player")
    for i = 1, #selfKeys do
        local sk = selfKeys[i]
        if lowerOwner == sk or (compactOwner ~= nil and compactOwner == sk) then
            return true
        end
    end
    return false
end
