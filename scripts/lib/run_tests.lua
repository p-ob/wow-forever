---@diagnostic disable: undefined-global
-- Lightweight Lua 5.1 compile check + unit test runner for WoW: Forever addons.
package.path = "scripts/lib/?.lua;" .. package.path

local totalPassed = 0
local totalFailed = 0
local totalSkipped = 0
local quietMode = false
local filterLower = nil

local function fail(msg)
    totalFailed = totalFailed + 1
    io.write("  FAIL: " .. tostring(msg) .. "\n")
end

local function pass(msg)
    totalPassed = totalPassed + 1
    if not quietMode then
        io.write("  PASS: " .. tostring(msg) .. "\n")
    end
end

local function formatVal(v)
    if type(v) == "string" then
        return string.format("%q", v)
    end
    return tostring(v)
end

local function deepDiff(a, b, path, seen)
    if a == b then
        return nil
    end
    if type(a) ~= "table" or type(b) ~= "table" then
        return string.format("%s: expected %s, got %s", path, formatVal(b), formatVal(a))
    end
    seen = seen or {}
    if seen[a] and seen[a][b] then
        return nil
    end
    seen[a] = seen[a] or {}
    seen[a][b] = true

    for k, bv in pairs(b) do
        local keyPath = path .. "[" .. formatVal(k) .. "]"
        local diff = deepDiff(a[k], bv, keyPath, seen)
        if diff then
            return diff
        end
    end
    for k, av in pairs(a) do
        if b[k] == nil then
            local keyPath = path .. "[" .. formatVal(k) .. "]"
            return string.format("%s: unexpected key with value %s", keyPath, formatVal(av))
        end
    end
    return nil
end

local T = {}

function T.assertEqual(actual, expected, label)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", label or "assertEqual", formatVal(expected), formatVal(actual)), 2)
    end
end

function T.assertNotEqual(actual, unexpected, label)
    if actual == unexpected then
        error(string.format("%s: expected value different from %s", label or "assertNotEqual", formatVal(unexpected)), 2)
    end
end

function T.assertTrue(val, label)
    if not val then
        error((label or "assertTrue") .. ": expected truthy value, got " .. formatVal(val), 2)
    end
end

function T.assertFalse(val, label)
    if val then
        error((label or "assertFalse") .. ": expected falsy value, got " .. formatVal(val), 2)
    end
end

function T.assertNil(val, label)
    if val ~= nil then
        error((label or "assertNil") .. ": expected nil, got " .. formatVal(val), 2)
    end
end

function T.assertNotNil(val, label)
    if val == nil then
        error((label or "assertNotNil") .. ": expected non-nil value, got nil", 2)
    end
end

function T.assertContains(haystack, needle, label)
    if type(haystack) == "string" then
        if haystack:find(tostring(needle), 1, true) == nil then
            error(string.format("%s: expected %s to contain %s", label or "assertContains", formatVal(haystack), formatVal(needle)), 2)
        end
        return
    end
    if type(haystack) == "table" then
        for _, v in pairs(haystack) do
            if v == needle then
                return
            end
        end
        error(string.format("%s: expected table to contain %s", label or "assertContains", formatVal(needle)), 2)
    end
    error(string.format("%s: haystack must be string or table, got %s", label or "assertContains", type(haystack)), 2)
end

function T.assertNotContains(haystack, needle, label)
    if type(haystack) == "string" then
        if haystack:find(tostring(needle), 1, true) ~= nil then
            error(string.format("%s: expected %s not to contain %s", label or "assertNotContains", formatVal(haystack), formatVal(needle)), 2)
        end
        return
    end
    if type(haystack) == "table" then
        for _, v in pairs(haystack) do
            if v == needle then
                error(string.format("%s: expected table not to contain %s", label or "assertNotContains", formatVal(needle)), 2)
            end
        end
        return
    end
    error(string.format("%s: haystack must be string or table, got %s", label or "assertNotContains", type(haystack)), 2)
end

function T.assertDeepEqual(actual, expected, label)
    local diff = deepDiff(actual, expected, label or "root")
    if diff then
        error(diff, 2)
    end
end

function T.assertError(fn, expectedPattern, label)
    local ok, err = pcall(fn)
    if ok then
        error((label or "assertError") .. ": expected function to throw an error, but it succeeded", 2)
    end
    if expectedPattern and not tostring(err):find(expectedPattern, 1, false) then
        error(string.format("%s: error %q did not match pattern %q", label or "assertError", tostring(err), tostring(expectedPattern)), 2)
    end
    return err
end

function T.suite(name, tests, opts)
    local suiteMatches = (not filterLower) or (tostring(name):lower():find(filterLower, 1, true) ~= nil)
    local selected = {}
    for _, spec in ipairs(tests) do
        if suiteMatches or tostring(spec.name):lower():find(filterLower, 1, true) ~= nil then
            table.insert(selected, spec)
        else
            totalSkipped = totalSkipped + 1
        end
    end
    if #selected == 0 then
        return
    end

    local beforeEach = opts and opts.beforeEach or nil
    local afterEach = opts and opts.afterEach or nil
    local suiteHeaderPrinted = false

    local function ensureHeader()
        if not suiteHeaderPrinted then
            io.write("\n[" .. name .. "]\n")
            suiteHeaderPrinted = true
        end
    end

    if not quietMode then
        ensureHeader()
    end

    for _, spec in ipairs(selected) do
        local ok, err = xpcall(function()
            if beforeEach then
                beforeEach(T)
            end
            spec.fn(T)
        end, debug.traceback)
        if afterEach then
            local cleanOk, cleanErr = xpcall(function()
                afterEach(T)
            end, debug.traceback)
            if ok and not cleanOk then
                ok = false
                err = "afterEach failed: " .. tostring(cleanErr)
            end
        end
        if ok then
            pass(spec.name)
        else
            ensureHeader()
            fail(spec.name .. " -> " .. tostring(err))
        end
    end
end

-- File discovery is done by scripts/test.ps1 (cross-platform) and passed as
-- arguments of the form `compile=<path>`, `test=<path>`, `filter=<str>`, `quiet=1`,
-- `allow_zero_filter=1`, `no_summary=1`, `stats_out=<path>`.
local compileFiles, testFiles = {}, {}
local allowZeroFilter = false
local noSummary = false
local statsOutPath = nil
for _, a in ipairs(arg or {}) do
    local kind, val = a:match("^([%w_]+)=(.+)$")
    if kind == "compile" then
        table.insert(compileFiles, val)
    elseif kind == "test" then
        table.insert(testFiles, val)
    elseif kind == "filter" then
        filterLower = val:lower()
    elseif kind == "quiet" then
        quietMode = (val == "1" or val == "true")
    elseif kind == "allow_zero_filter" then
        allowZeroFilter = (val == "1" or val == "true")
    elseif kind == "no_summary" then
        noSummary = (val == "1" or val == "true")
    elseif kind == "stats_out" then
        statsOutPath = val
    else
        io.write("Unknown argument: " .. tostring(a) .. "\n")
        os.exit(2)
    end
end

local startedAt = os.clock()

-- 1. Compile every addon src/*.lua file in real Lua 5.1 (catches syntax + 60-upvalue + 200-local limits!)
local compileFailed = 0
if not quietMode and #compileFiles > 0 then
    io.write("[Lua 5.1 Bytecode Compilation]\n")
end
for _, filePath in ipairs(compileFiles) do
    local chunk, err = loadfile(filePath)
    if chunk then
        pass("compile " .. filePath)
    else
        if quietMode and compileFailed == 0 then
            io.write("[Lua 5.1 Bytecode Compilation]\n")
        end
        compileFailed = compileFailed + 1
        fail("compile " .. filePath .. " -> " .. tostring(err))
    end
end

-- Snapshot baseline _G and package.loaded so every *.tests.lua file runs in an
-- isolated Lua environment without leaking globals or wow_mock state into siblings.
local rawPairs = pairs
local baselineGlobals = {}
for k, v in rawPairs(_G) do
    baselineGlobals[k] = v
end
local baselineLoaded = {}
for k, v in rawPairs(package.loaded) do
    baselineLoaded[k] = v
end

local function restoreEnvironment()
    local toRemove = {}
    for k in rawPairs(_G) do
        if baselineGlobals[k] == nil then
            toRemove[#toRemove + 1] = k
        end
    end
    for i = 1, #toRemove do
        _G[toRemove[i]] = nil
    end
    for k, v in rawPairs(baselineGlobals) do
        if _G[k] ~= v then
            _G[k] = v
        end
    end
    local loadedToRemove = {}
    for k in rawPairs(package.loaded) do
        if baselineLoaded[k] == nil then
            loadedToRemove[#loadedToRemove + 1] = k
        end
    end
    for i = 1, #loadedToRemove do
        package.loaded[loadedToRemove[i]] = nil
    end
    for k, v in rawPairs(baselineLoaded) do
        if package.loaded[k] ~= v then
            package.loaded[k] = v
        end
    end
end

-- 2. Run every addons/<addon>/tests/**/*.tests.lua suite
local testsRanBefore = totalPassed + totalFailed
for _, testPath in ipairs(testFiles) do
    local chunk, err = loadfile(testPath)
    if not chunk then
        fail("load " .. testPath .. " -> " .. tostring(err))
    else
        local ok, suiteFn = xpcall(chunk, debug.traceback)
        if not ok then
            fail("exec " .. testPath .. " -> " .. tostring(suiteFn))
        elseif type(suiteFn) == "function" then
            local runOk, runErr = xpcall(function()
                suiteFn(T)
            end, debug.traceback)
            if not runOk then
                fail("suite " .. testPath .. " -> " .. tostring(runErr))
            end
        end
    end
    restoreEnvironment()
end
local testsExecuted = (totalPassed + totalFailed) - testsRanBefore

local elapsed = os.clock() - startedAt
if statsOutPath then
    local f = io.open(statsOutPath, "w")
    if f then
        f:write(string.format("passed=%d\nfailed=%d\nskipped=%d\ntests_executed=%d\n", totalPassed, totalFailed, totalSkipped, testsExecuted))
        f:close()
    end
end

if not noSummary then
    if filterLower then
        io.write(string.format("\nSummary: %d passed, %d failed, %d skipped (filter=%q, %.2fs)\n", totalPassed, totalFailed, totalSkipped, filterLower, elapsed))
    else
        io.write(string.format("\nSummary: %d passed, %d failed (%.2fs)\n", totalPassed, totalFailed, elapsed))
    end
end

if totalFailed > 0 then
    os.exit(1)
end
if filterLower and not allowZeroFilter and testsExecuted == 0 then
    io.write(string.format("FAIL: filter %q matched 0 tests\n", filterLower))
    os.exit(1)
end
-- Guard against silently-green runs (e.g. discovery found nothing).
if not allowZeroFilter and totalPassed == 0 then
    io.write("FAIL: no compile checks or tests were run (invoke via scripts/test.ps1)\n")
    os.exit(1)
end
