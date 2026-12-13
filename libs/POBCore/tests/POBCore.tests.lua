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
            name = "TryMethod invokes table methods safely with self",
            fn = function()
                local Safe = loadCore()

                T.assertFalse(Safe.TryMethod(nil, "Foo"), "nil obj returns false")
                T.assertFalse(Safe.TryMethod({}, "Missing"), "missing method returns false")
                T.assertFalse(Safe.TryMethod({ Bad = 123 }, "Bad"), "non-function field returns false")

                local obj = {
                    prefix = "hi:",
                    Greet = function(self, name)
                        return self.prefix .. name
                    end,
                    Boom = function()
                        error("fail")
                    end,
                }

                local ok, greeting = Safe.TryMethod(obj, "Greet", "world")
                T.assertTrue(ok, "valid method succeeds")
                T.assertEqual(greeting, "hi:world", "method receives self and args")
                T.assertFalse(Safe.TryMethod(obj, "Boom"), "throwing method returns false")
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
    })
end
