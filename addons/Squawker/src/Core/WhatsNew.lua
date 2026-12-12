---@type string, SquawkerNS
local addonName, ns = ...

---@class SquawkerWhatsNew
local WhatsNew = {}
ns.WhatsNew = WhatsNew

---@type SquawkerReleaseNotes[]
local RELEASES = {}
---@type table<string, SquawkerReleaseNotes>
local BY_VERSION = {}

---@param version string
---@return integer major, integer minor, integer patch
local function parseSemver(version)
    if type(version) ~= "string" then
        return 0, 0, 0
    end
    local maj, min, pat = version:match("^(%d+)%.(%d+)%.(%d+)")
    if maj then
        return tonumber(maj) or 0, tonumber(min) or 0, tonumber(pat) or 0
    end
    maj, min = version:match("^(%d+)%.(%d+)")
    if maj then
        return tonumber(maj) or 0, tonumber(min) or 0, 0
    end
    return tonumber(version:match("^(%d+)")) or 0, 0, 0
end

---@param a SquawkerReleaseNotes
---@param b SquawkerReleaseNotes
---@return boolean
local function compareReleasesDesc(a, b)
    local aMaj, aMin, aPat = parseSemver(a.version)
    local bMaj, bMin, bPat = parseSemver(b.version)
    if aMaj ~= bMaj then
        return aMaj > bMaj
    end
    if aMin ~= bMin then
        return aMin > bMin
    end
    if aPat ~= bPat then
        return aPat > bPat
    end
    return tostring(a.version or "") > tostring(b.version or "")
end

---Registers a curated release-notes entry (from `Core/WhatsNew/v*.lua`).
---Releases are kept sorted newest-first by semantic version regardless of file load order.
---@param release SquawkerReleaseNotes
function WhatsNew.Register(release)
    if type(release) ~= "table" or type(release.version) ~= "string" or release.version == "" then
        return
    end
    local existing = BY_VERSION[release.version]
    BY_VERSION[release.version] = release
    if existing then
        for i = 1, #RELEASES do
            if RELEASES[i].version == release.version then
                RELEASES[i] = release
                break
            end
        end
    else
        table.insert(RELEASES, release)
    end
    table.sort(RELEASES, compareReleasesDesc)
end

---@return string?
function WhatsNew.GetCurrentVersion()
    if C_AddOns and C_AddOns.GetAddOnMetadata then
        local ok, ver = pcall(C_AddOns.GetAddOnMetadata, addonName or "Squawker", "Version")
        if ok and type(ver) == "string" then
            local trimmed = ver:match("^%s*(.-)%s*$")
            if trimmed and trimmed ~= "" then
                return trimmed
            end
        end
    end
    return nil
end

---@return SquawkerReleaseNotes[]
function WhatsNew.GetReleases()
    return RELEASES
end

---@param version? string
---@return SquawkerReleaseNotes?
function WhatsNew.GetReleaseForVersion(version)
    if type(version) ~= "string" or version == "" then
        return nil
    end
    return BY_VERSION[version]
end

---@return SquawkerReleaseNotes?
function WhatsNew.GetLatestRelease()
    return RELEASES[1]
end

---@return boolean shouldShow, SquawkerReleaseNotes? release
function WhatsNew.ShouldShowOnLogin()
    local Store = ns.Store
    if not Store then
        return false, nil
    end
    if Store.ShouldShowWhatsNew and not Store.ShouldShowWhatsNew() then
        return false, nil
    end
    -- Brand-new installs see WelcomeView first; never stack both dialogs.
    if Store.HasSeenWelcome and not Store.HasSeenWelcome() then
        return false, nil
    end

    local currentVersion = WhatsNew.GetCurrentVersion()
    if not currentVersion then
        return false, nil
    end

    local lastSeen = Store.GetLastSeenVersion and Store.GetLastSeenVersion() or nil
    if lastSeen == currentVersion then
        return false, nil
    end

    local release = WhatsNew.GetReleaseForVersion(currentVersion)
    if not release then
        return false, nil
    end

    return true, release
end

---@param version? string
function WhatsNew.MarkCurrentVersionSeen(version)
    local Store = ns.Store
    if not Store or not Store.SetLastSeenVersion then
        return
    end
    local target = version or WhatsNew.GetCurrentVersion()
    if type(target) == "string" and target ~= "" then
        Store.SetLastSeenVersion(target)
    end
end
