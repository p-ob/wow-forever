-- Shared P-OB semantic version parsing, comparison, and once-per-session peer
-- outdated-version tracking helpers for WoW: Forever.
-- Uses a LibStub-style version guard so the newest embedded copy wins when
-- multiple P-OB addons are installed side-by-side.

local VERSION_MODULE_VERSION = 1

---@type POBCoreLib
local lib = _G["POBCore"]
if type(lib) ~= "table" then
    ---@diagnostic disable-next-line: missing-fields
    lib = {}
    _G["POBCore"] = lib
end
if (lib._versionModuleVersion or 0) >= VERSION_MODULE_VERSION then
    return
end
lib._versionModuleVersion = VERSION_MODULE_VERSION

local Safe = lib.Safe
local Version = lib.Version
if type(Version) ~= "table" then
    ---@diagnostic disable-next-line: missing-fields
    Version = {}
    lib.Version = Version
end

---@param v any
---@return boolean
local function isSecret(v)
    return Safe ~= nil and Safe.IsSecret(v) or false
end

---@param fn any
---@param ... any
---@return string?
local function tryString(fn, ...)
    if Safe and Safe.TryString then
        return Safe.TryString(fn, ...)
    end
    if type(fn) ~= "function" then
        return nil
    end
    local ok, val = pcall(fn, ...)
    if ok and not isSecret(val) and type(val) == "string" and val ~= "" then
        return val
    end
    return nil
end

--- Strictly parses a `major.minor.patch` semantic version string into three integers.
--- Ignores secrets, malformed strings, and prerelease/dev suffixes (e.g. `"0.2.0-beta"`).
---@param raw any
---@return integer? major, integer? minor, integer? patch
function Version.Parse(raw)
    if isSecret(raw) or type(raw) ~= "string" then
        return nil, nil, nil
    end
    local trimmed = raw:match("^%s*(.-)%s*$")
    if not trimmed or trimmed == "" then
        return nil, nil, nil
    end
    local majStr, minStr, patStr = trimmed:match("^(%d+)%.(%d+)%.(%d+)$")
    if not majStr then
        return nil, nil, nil
    end
    local maj = tonumber(majStr)
    local min = tonumber(minStr)
    local pat = tonumber(patStr)
    if not maj or not min or not pat then
        return nil, nil, nil
    end
    return maj, min, pat
end

--- Normalizes a strict `major.minor.patch` string into canonical `"M.m.p"` form, or nil if invalid.
---@param raw any
---@return string?
function Version.Normalize(raw)
    local maj, min, pat = Version.Parse(raw)
    if not maj then
        return nil
    end
    return string.format("%d.%d.%d", maj, min, pat)
end

--- Compares two strict `major.minor.patch` strings.
--- Returns `-1` if `a < b`, `0` if `a == b`, `1` if `a > b`, or `nil` if either is invalid.
---@param a any
---@param b any
---@return integer?
function Version.Compare(a, b)
    local aMaj, aMin, aPat = Version.Parse(a)
    local bMaj, bMin, bPat = Version.Parse(b)
    if not aMaj or not bMaj then
        return nil
    end
    if aMaj ~= bMaj then
        return (aMaj > bMaj) and 1 or -1
    end
    if aMin ~= bMin then
        return (aMin > bMin) and 1 or -1
    end
    if aPat ~= bPat then
        return (aPat > bPat) and 1 or -1
    end
    return 0
end

--- Returns true iff `peerVersion` is strictly newer than `localVersion` (false if either is invalid).
---@param peerVersion any
---@param localVersion any
---@return boolean
function Version.IsNewer(peerVersion, localVersion)
    return Version.Compare(peerVersion, localVersion) == 1
end

--- Reads `## Version:` for `addonName` via `C_AddOns.GetAddOnMetadata`, returning
--- a normalized `"M.m.p"` string or nil if unavailable, secret, or non-release semver.
---@param addonName any
---@return string?
function Version.GetAddonVersion(addonName)
    if isSecret(addonName) or type(addonName) ~= "string" or addonName == "" then
        return nil
    end
    if type(C_AddOns) ~= "table" or type(C_AddOns.GetAddOnMetadata) ~= "function" then
        return nil
    end
    local raw = tryString(C_AddOns.GetAddOnMetadata, addonName, "Version")
    if not raw then
        return nil
    end
    return Version.Normalize(raw)
end

--- Creates a once-per-session peer version & protocol mismatch tracker for an addon.
---@param opts? POBCoreVersionTrackerOpts
---@return POBCoreVersionTracker
function Version.CreateTracker(opts)
    opts = type(opts) == "table" and opts or {}

    local tracker = {
        addonName = (type(opts.addonName) == "string" and opts.addonName ~= "") and opts.addonName or nil,
        explicitLocalVersion = opts.localVersion,
        protocolVersion = (type(opts.protocolVersion) == "number") and opts.protocolVersion or nil,
        shouldNotify = (type(opts.shouldNotify) == "function") and opts.shouldNotify or nil,
        onOutdated = (type(opts.onOutdated) == "function") and opts.onOutdated or nil,
        cachedLocalVersion = nil,
        localVersionResolved = false,
        outdated = false,
        notified = false,
        latestPeerVersion = nil,
        highestPeerProtocol = nil,
    }

    ---@return string?
    function tracker:GetLocalVersion()
        if not self.localVersionResolved then
            self.localVersionResolved = true
            if self.explicitLocalVersion ~= nil then
                self.cachedLocalVersion = Version.Normalize(self.explicitLocalVersion)
            elseif self.addonName then
                self.cachedLocalVersion = Version.GetAddonVersion(self.addonName)
            else
                self.cachedLocalVersion = nil
            end
        end
        return self.cachedLocalVersion
    end

    ---@param peerVersion any
    ---@param sender? string
    ---@return boolean notified
    function tracker:ObserveVersion(peerVersion, sender)
        local normPeer = Version.Normalize(peerVersion)
        if not normPeer then
            return false
        end
        local localVer = self:GetLocalVersion()
        if not localVer then
            return false
        end
        if not Version.IsNewer(normPeer, localVer) then
            return false
        end
        if not self.latestPeerVersion or Version.IsNewer(normPeer, self.latestPeerVersion) then
            self.latestPeerVersion = normPeer
        end
        self.outdated = true
        if self.notified then
            return false
        end
        if self.shouldNotify and not self.shouldNotify() then
            return false
        end
        self.notified = true
        if self.onOutdated then
            self.onOutdated({
                reason = "version",
                localVersion = localVer,
                peerVersion = normPeer,
                sender = (not isSecret(sender) and type(sender) == "string") and sender or nil,
            })
        end
        return true
    end

    ---@param peerProtocol any
    ---@param sender? string
    ---@return boolean notified
    function tracker:ObserveProtocol(peerProtocol, sender)
        if isSecret(peerProtocol) or type(peerProtocol) ~= "number" then
            return false
        end
        if math.floor(peerProtocol) ~= peerProtocol then
            return false
        end
        if type(self.protocolVersion) ~= "number" or peerProtocol <= self.protocolVersion then
            return false
        end
        if not self.highestPeerProtocol or peerProtocol > self.highestPeerProtocol then
            self.highestPeerProtocol = peerProtocol
        end
        self.outdated = true
        if self.notified then
            return false
        end
        if self.shouldNotify and not self.shouldNotify() then
            return false
        end
        self.notified = true
        if self.onOutdated then
            self.onOutdated({
                reason = "protocol",
                localVersion = self:GetLocalVersion(),
                localProtocol = self.protocolVersion,
                peerProtocol = peerProtocol,
                sender = (not isSecret(sender) and type(sender) == "string") and sender or nil,
            })
        end
        return true
    end

    ---@return boolean
    function tracker:IsOutdated()
        return self.outdated == true
    end

    ---@return string?
    function tracker:GetLatestPeerVersion()
        return self.latestPeerVersion
    end

    ---@return integer?
    function tracker:GetHighestPeerProtocol()
        return self.highestPeerProtocol
    end

    ---@return boolean
    function tracker:HasNotified()
        return self.notified == true
    end

    function tracker:Reset()
        self.cachedLocalVersion = nil
        self.localVersionResolved = false
        self.outdated = false
        self.notified = false
        self.latestPeerVersion = nil
        self.highestPeerProtocol = nil
    end

    return tracker
end
