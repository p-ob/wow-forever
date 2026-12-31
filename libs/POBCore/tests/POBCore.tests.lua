---@diagnostic disable: undefined-global, undefined-field, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

local function loadCore()
    Mock.Reset()
    _G.POBCore = nil
    _G.issecretvalue = nil
    _G.hasanysecretvalues = nil
    Mock.LoadModule("libs/POBCore/Safe.lua", "TestAddon", {})
    return _G.POBCore.Safe
end

return function(T)
    T.suite("POBCore", {
        {
            name = "Safe populates global POBCore table and respects version guards",
            fn = function()
                Mock.Reset()
                _G.POBCore = nil

                Mock.LoadModule("libs/POBCore/Safe.lua", "TestAddonA", {})
                T.assertNotNil(_G.POBCore, "global POBCore table created")
                T.assertNotNil(_G.POBCore.Safe, "POBCore.Safe populated")

                -- Newer version already loaded: loading again must not overwrite it.
                local safeRef = _G.POBCore.Safe
                _G.POBCore._safeVersion = 999
                safeRef._sentinel = "newer"

                Mock.LoadModule("libs/POBCore/Safe.lua", "TestAddonB", {})
                T.assertEqual(_G.POBCore.Safe, safeRef, "Safe table reference preserved")
                T.assertEqual(_G.POBCore.Safe._sentinel, "newer", "newer Safe version not overwritten")

                -- Older version loaded first: current version upgrades in-place preserving table identity.
                _G.POBCore._safeVersion = 0
                safeRef.TryCall = function() return false end

                Mock.LoadModule("libs/POBCore/Safe.lua", "TestAddonC", {})
                T.assertEqual(_G.POBCore.Safe, safeRef, "in-place upgrade preserves Safe reference")
                local ok, val = _G.POBCore.Safe.TryCall(function() return 42 end)
                T.assertTrue(ok, "upgraded TryCall succeeds")
                T.assertEqual(val, 42, "upgraded TryCall returns value")
            end,
        },
        {
            name = "IsSecret and HasAnySecret delegate to client globals with fallback",
            fn = function()
                local Safe = loadCore()

                T.assertFalse(Safe.IsSecret("plain"), "false when issecretvalue is absent")
                T.assertFalse(Safe.HasAnySecret("a", nil, "b"), "HasAnySecret false when globals absent")

                local secretToken = {}
                _G.issecretvalue = function(v)
                    return v == secretToken
                end

                T.assertTrue(Safe.IsSecret(secretToken), "detects secret token")
                T.assertFalse(Safe.IsSecret("plain"), "non-secret returns false")
                T.assertTrue(Safe.HasAnySecret("a", nil, secretToken), "fallback scan detects secret after nil")
                T.assertFalse(Safe.HasAnySecret("a", nil, "b"), "fallback scan returns false when none secret")

                -- When hasanysecretvalues exists, prefer it directly.
                local usedBulk = false
                _G.hasanysecretvalues = function(...)
                    usedBulk = true
                    for i = 1, select("#", ...) do
                        if select(i, ...) == secretToken then
                            return true
                        end
                    end
                    return false
                end

                T.assertTrue(Safe.HasAnySecret(1, secretToken), "uses hasanysecretvalues when available")
                T.assertTrue(usedBulk, "bulk global was invoked")
            end,
        },
        {
            name = "TryCall guards non-functions, errors, secrets, and preserves multi-returns with nils",
            fn = function()
                local Safe = loadCore()

                T.assertFalse(Safe.TryCall(nil), "nil returns false")
                T.assertFalse(Safe.TryCall("not a fn"), "non-function returns false")
                T.assertFalse(Safe.TryCall(function() error("boom") end), "throwing fn returns false")

                local ok, a, b, c = Safe.TryCall(function(x, y)
                    return x, nil, y
                end, "first", "third")
                T.assertTrue(ok, "valid fn returns true")
                T.assertEqual(a, "first", "first return preserved")
                T.assertNil(b, "embedded nil preserved")
                T.assertEqual(c, "third", "third return preserved")

                local secretToken = {}
                _G.issecretvalue = function(v)
                    return v == secretToken
                end

                local okSec1 = Safe.TryCall(function() return secretToken end)
                T.assertFalse(okSec1, "secret first return yields false")

                local okSec3 = Safe.TryCall(function() return "ok", nil, secretToken end)
                T.assertFalse(okSec3, "secret later return yields false")
            end,
        },
        {
            name = "TryString, TryNumber, and TryBool validate return types",
            fn = function()
                local Safe = loadCore()

                T.assertEqual(Safe.TryString(function() return "Guild" end), "Guild", "TryString returns non-empty string")
                T.assertNil(Safe.TryString(function() return "" end), "TryString rejects empty string")
                T.assertNil(Safe.TryString(function() return 123 end), "TryString rejects number")
                T.assertNil(Safe.TryString(nil), "TryString handles nil fn")

                T.assertEqual(Safe.TryNumber(function() return 5 end), 5, "TryNumber returns number")
                T.assertEqual(Safe.TryNumber(function() return 0 end), 0, "TryNumber allows zero")
                T.assertNil(Safe.TryNumber(function() return "5" end), "TryNumber rejects string")
                T.assertNil(Safe.TryNumber(nil), "TryNumber handles nil fn")

                T.assertEqual(Safe.TryBool(function() return true end), true, "TryBool returns true")
                T.assertEqual(Safe.TryBool(function() return false end), false, "TryBool returns false")
                T.assertNil(Safe.TryBool(function() return 1 end), "TryBool rejects non-boolean")
                T.assertNil(Safe.TryBool(nil), "TryBool handles nil fn")
            end,
        },
        {
            name = "Identity resolves WoW: Forever multi-word surnames, compact realms, and cross-realm self checks",
            fn = function()
                Mock.Reset()
                _G.POBCore = nil
                Mock.LoadModule("libs/POBCore/Safe.lua", "TestAddon", {})
                Mock.LoadModule("libs/POBCore/Identity.lua", "TestAddon", {})

                local Identity = _G.POBCore.Identity
                T.assertNotNil(Identity, "POBCore.Identity populated")

                -- Version guard preserves newer table
                local idRef = Identity
                _G.POBCore._identityVersion = 999
                idRef._sentinel = "newer"
                Mock.LoadModule("libs/POBCore/Identity.lua", "TestAddon2", {})
                T.assertEqual(_G.POBCore.Identity, idRef, "Identity reference preserved under version guard")
                T.assertEqual(_G.POBCore.Identity._sentinel, "newer", "newer Identity not overwritten")

                local origUnitName = _G.UnitName
                local origUnitFullName = _G.UnitFullName
                local origUnitGUID = _G.UnitGUID
                local origGetPlayerInfoByGUID = _G.GetPlayerInfoByGUID
                local origGetRealmName = _G.GetRealmName

                local ok, err = pcall(function()
                    _G.UnitName = function(u)
                        if u == "player" then return "Longbottom", nil end
                        return nil
                    end
                    _G.UnitFullName = function(u)
                        if u == "player" then return "Longbottom", "Doomhammer Keep" end
                        return nil
                    end
                    _G.UnitGUID = function(u)
                        if u == "player" then return "Player-1-SELF01" end
                        return nil
                    end
                    _G.GetPlayerInfoByGUID = function(guid)
                        if guid == "Player-1-SELF01" then
                            return "Hunter", "HUNTER", "Human", "Human", 2, "Longbottom Pipeweed", "Doomhammer Keep"
                        end
                        return nil
                    end
                    _G.GetRealmName = function() return "Doomhammer Keep" end

                    local fullName, realm, guid = Identity.GetUnitFullName("player")
                    T.assertEqual(fullName, "Longbottom Pipeweed", "GetUnitFullName prefers GetPlayerInfoByGUID surname")
                    T.assertEqual(realm, "Doomhammer Keep", "GetUnitFullName returns realm")
                    T.assertEqual(guid, "Player-1-SELF01", "GetUnitFullName returns guid")

                    local rawR, compactR = Identity.GetOwnRealm()
                    T.assertEqual(rawR, "Doomhammer Keep", "GetOwnRealm returns raw realm")
                    T.assertEqual(compactR, "DoomhammerKeep", "GetOwnRealm returns compact realm")

                    T.assertTrue(Identity.IsSelfOwnerKey("Longbottom Pipeweed-DoomhammerKeep"), "compact realm matches self")
                    T.assertTrue(Identity.IsSelfOwnerKey("Longbottom Pipeweed-Doomhammer Keep"), "spaced realm matches self")
                    T.assertTrue(Identity.IsSelfOwnerKey("Longbottom Pipeweed"), "bare full name matches self")
                    T.assertFalse(Identity.IsSelfOwnerKey("Longbottom Pipeweed-OtherRealm"), "same full name on another realm is NOT self")
                    T.assertFalse(Identity.IsSelfOwnerKey("Longbottom Baggins-DoomhammerKeep"), "different surname is NOT self")
                    T.assertFalse(Identity.IsSelfOwnerKey(""), "empty string returns false")
                    T.assertFalse(Identity.IsSelfOwnerKey(nil), "nil returns false")

                    -- Remote party member preserves remote realm across sources without local-realm aliasing
                    _G.UnitName = function(u)
                        if u == "party1" then return "Longbottom", nil end
                        return nil
                    end
                    _G.UnitFullName = function(u)
                        if u == "party1" then return "Longbottom", "Other Realm" end
                        return nil
                    end
                    _G.UnitGUID = function(u)
                        if u == "party1" then return "Player-2-REMOTE01" end
                        return nil
                    end
                    _G.GetPlayerInfoByGUID = function(guid)
                        if guid == "Player-2-REMOTE01" then
                            return "Mage", "MAGE", "Human", "Human", 2, "Longbottom Baggins", "Other Realm"
                        end
                        return nil
                    end
                    local remoteKeys = Identity.GetUnitChatKeys("party1")
                    local remoteSet = {}
                    for i = 1, #remoteKeys do remoteSet[remoteKeys[i]] = true end
                    T.assertTrue(remoteSet["longbottom baggins-otherrealm"] == true, "remote unit gets compact remote realm key")
                    T.assertTrue(remoteSet["longbottom baggins-other realm"] == true, "remote unit gets spaced remote realm key")
                    T.assertTrue(remoteSet["longbottom-otherrealm"] == true, "UnitName fallback inherits resolved remote realm")
                    T.assertNil(remoteSet["longbottom baggins-doomhammerkeep"], "remote unit never aliases to local realm")
                    T.assertNil(remoteSet["longbottom-doomhammerkeep"], "remote unit first-name fallback never aliases to local realm")
                    T.assertNil(remoteSet["longbottom baggins"], "remote unit omits bare name key")
                end)

                _G.UnitName = origUnitName
                _G.UnitFullName = origUnitFullName
                _G.UnitGUID = origUnitGUID
                _G.GetPlayerInfoByGUID = origGetPlayerInfoByGUID
                _G.GetRealmName = origGetRealmName
                if not ok then error(err, 0) end
            end,
        },
        {
            name = "Version parses, compares, reads metadata safely, and throttles outdated notices once per session",
            fn = function()
                Mock.Reset()
                _G.POBCore = nil
                _G.issecretvalue = nil
                _G.hasanysecretvalues = nil
                Mock.LoadModule("libs/POBCore/Safe.lua", "TestAddon", {})
                Mock.LoadModule("libs/POBCore/Version.lua", "TestAddon", {})

                local Version = _G.POBCore.Version
                T.assertNotNil(Version, "POBCore.Version populated")

                -- Version guard preserves newer table
                local verRef = Version
                _G.POBCore._versionModuleVersion = 999
                verRef._sentinel = "newer"
                Mock.LoadModule("libs/POBCore/Version.lua", "TestAddon2", {})
                T.assertEqual(_G.POBCore.Version, verRef, "Version reference preserved under version guard")
                T.assertEqual(_G.POBCore.Version._sentinel, "newer", "newer Version not overwritten")

                -- Strict semver parsing & normalization
                local maj, min, pat = Version.Parse("0.2.0")
                T.assertEqual(maj, 0, "major parsed")
                T.assertEqual(min, 2, "minor parsed")
                T.assertEqual(pat, 0, "patch parsed")
                T.assertEqual(Version.Normalize(" 1.12.03 "), "1.12.3", "trims whitespace and normalizes integers")

                -- Rejects malformed, prerelease, dev, and secret values
                local secretToken = {}
                _G.issecretvalue = function(v) return v == secretToken end
                T.assertNil(Version.Parse(secretToken), "rejects secret value")
                T.assertNil(Version.Parse(""), "rejects empty string")
                T.assertNil(Version.Parse("0.2.0-beta"), "rejects prerelease suffix")
                T.assertNil(Version.Parse("0.2.0-dev"), "rejects dev suffix")
                T.assertNil(Version.Parse("v0.2.0"), "rejects leading v")
                T.assertNil(Version.Parse("0.2"), "rejects 2-part version")
                T.assertNil(Version.Parse("0.2.0.1"), "rejects 4-part version")
                T.assertNil(Version.Parse("@project-version@"), "rejects packager placeholder")
                T.assertNil(Version.Parse(123), "rejects non-string")

                -- Numeric semver comparison
                T.assertEqual(Version.Compare("0.2.0", "0.2.0"), 0, "equal versions")
                T.assertEqual(Version.Compare("0.10.0", "0.2.0"), 1, "numeric minor comparison (0.10.0 > 0.2.0)")
                T.assertEqual(Version.Compare("0.2.0", "0.2.1"), -1, "patch comparison")
                T.assertEqual(Version.Compare("1.0.0", "0.99.99"), 1, "major comparison")
                T.assertNil(Version.Compare("0.2.0-beta", "0.2.0"), "invalid version returns nil")
                T.assertTrue(Version.IsNewer("0.3.0", "0.2.0"), "0.3.0 is newer than 0.2.0")
                T.assertFalse(Version.IsNewer("0.2.0", "0.2.0"), "same version is not newer")
                T.assertFalse(Version.IsNewer("0.1.9", "0.2.0"), "older version is not newer")
                T.assertFalse(Version.IsNewer("0.3.0-rc1", "0.2.0"), "prerelease is ignored")
                T.assertFalse(Version.IsNewer(secretToken, "0.2.0"), "secret peer version is ignored")

                -- C_AddOns.GetAddOnMetadata reading with secret/missing fallback
                local origAddOns = _G.C_AddOns
                local ok, err = pcall(function()
                    _G.C_AddOns = nil
                    T.assertNil(Version.GetAddonVersion("TestAddon"), "nil when C_AddOns missing")

                    ---@type any
                    local metaVal = "0.2.0"
                    _G.C_AddOns = {
                        GetAddOnMetadata = function(name, field)
                            if name == "TestAddon" and field == "Version" then
                                return metaVal
                            end
                            return nil
                        end,
                    }
                    T.assertEqual(Version.GetAddonVersion("TestAddon"), "0.2.0", "reads normalized metadata version")
                    metaVal = "0.2.0-dev"
                    T.assertNil(Version.GetAddonVersion("TestAddon"), "dev metadata returns nil")
                    metaVal = secretToken
                    T.assertNil(Version.GetAddonVersion("TestAddon"), "secret metadata returns nil")

                    -- Tracker: muted, then enabled, then throttled once per session
                    metaVal = "0.2.0"
                    local notices = {}
                    local allowNotify = false
                    local tracker = Version.CreateTracker({
                        addonName = "TestAddon",
                        protocolVersion = 1,
                        shouldNotify = function() return allowNotify end,
                        onOutdated = function(info) notices[#notices + 1] = info end,
                    })

                    T.assertEqual(tracker:GetLocalVersion(), "0.2.0", "tracker reads local version")
                    T.assertFalse(tracker:ObserveVersion("0.1.0", "PeerA"), "older version ignored")
                    T.assertFalse(tracker:ObserveVersion("0.2.0", "PeerA"), "same version ignored")
                    T.assertFalse(tracker:ObserveVersion("0.3.0", "PeerA"), "muted tracker suppresses callback")
                    T.assertTrue(tracker:IsOutdated(), "outdated state still recorded when muted")
                    T.assertEqual(tracker:GetLatestPeerVersion(), "0.3.0", "latest peer version recorded")
                    T.assertFalse(tracker:HasNotified(), "not marked notified while muted")
                    T.assertEqual(#notices, 0, "no callback while muted")

                    allowNotify = true
                    T.assertTrue(tracker:ObserveVersion("0.3.1", "PeerB"), "unmuted tracker notifies on newer version")
                    T.assertEqual(#notices, 1, "callback fired once")
                    T.assertEqual(notices[1].reason, "version", "notice reason is version")
                    T.assertEqual(notices[1].localVersion, "0.2.0", "localVersion passed")
                    T.assertEqual(notices[1].peerVersion, "0.3.1", "peerVersion passed")
                    T.assertEqual(notices[1].sender, "PeerB", "sender passed")
                    T.assertTrue(tracker:HasNotified(), "marked notified")

                    -- Subsequent newer versions or protocol bumps do not re-notify in same session
                    T.assertFalse(tracker:ObserveVersion("0.4.0", "PeerC"), "throttled once per session")
                    T.assertEqual(tracker:GetLatestPeerVersion(), "0.4.0", "still tracks highest version seen")
                    T.assertFalse(tracker:ObserveProtocol(2, "PeerD"), "protocol bump throttled after version notice")
                    T.assertEqual(tracker:GetHighestPeerProtocol(), 2, "still tracks highest protocol seen")
                    T.assertEqual(#notices, 1, "still only one notice per session")

                    -- Reset clears session throttle and supports protocol-mismatch trigger
                    tracker:Reset()
                    T.assertFalse(tracker:IsOutdated(), "Reset clears outdated flag")
                    T.assertFalse(tracker:HasNotified(), "Reset clears notified flag")
                    T.assertFalse(tracker:ObserveProtocol(1, "PeerE"), "same protocol ignored")
                    T.assertFalse(tracker:ObserveProtocol(1.5, "PeerE"), "non-integer protocol ignored")
                    T.assertFalse(tracker:ObserveProtocol(secretToken, "PeerE"), "secret protocol ignored")
                    T.assertTrue(tracker:ObserveProtocol(2, "PeerF"), "higher protocol triggers notice")
                    T.assertEqual(#notices, 2, "protocol notice fired after reset")
                    T.assertEqual(notices[2].reason, "protocol", "notice reason is protocol")
                    T.assertEqual(notices[2].localProtocol, 1, "localProtocol passed")
                    T.assertEqual(notices[2].peerProtocol, 2, "peerProtocol passed")
                end)

                _G.C_AddOns = origAddOns
                if not ok then error(err, 0) end
            end,
        },
        {
            name = "runner isolation sentinel (intentionally leaks _G and package.loaded for sibling file check)",
            fn = function()
                _G.__POB_RUNNER_ISOLATION_SENTINEL = "leaked_from_POBCore"
                package.loaded["__pob_runner_isolation_mod"] = { leaked = true }
                T.assertEqual(_G.__POB_RUNNER_ISOLATION_SENTINEL, "leaked_from_POBCore", "sentinel set in POBCore")
            end,
        },
    })
end
