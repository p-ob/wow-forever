---@diagnostic disable: undefined-global
-- Lightweight Lua 5.1 compile check + unit test runner for WoW: Forever addons.
package.path = "scripts/lib/?.lua;" .. package.path

local totalPassed = 0
local totalFailed = 0

local function fail(msg)
    totalFailed = totalFailed + 1
    io.write("  FAIL: " .. tostring(msg) .. "\n")
end

local function pass(msg)
    totalPassed = totalPassed + 1
    io.write("  PASS: " .. tostring(msg) .. "\n")
end

local T = {}

function T.assertEqual(actual, expected, label)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", label or "assertEqual", tostring(expected), tostring(actual)), 2)
    end
end

function T.assertTrue(val, label)
    if not val then
        error((label or "assertTrue") .. ": expected truthy value, got " .. tostring(val), 2)
    end
end

function T.assertFalse(val, label)
    if val then
        error((label or "assertFalse") .. ": expected falsy value, got " .. tostring(val), 2)
    end
end

function T.assertNil(val, label)
    if val ~= nil then
        error((label or "assertNil") .. ": expected nil, got " .. tostring(val), 2)
    end
end

function T.suite(name, tests)
    io.write("\n[" .. name .. "]\n")
    for _, spec in ipairs(tests) do
        local ok, err = pcall(spec.fn, T)
        if ok then
            pass(spec.name)
        else
            fail(spec.name .. " -> " .. tostring(err))
        end
    end
end

-- File discovery is done by scripts/test.ps1 (cross-platform) and passed as
-- arguments of the form `compile=<path>` and `test=<path>`, relative to the repo root.
local compileFiles, testFiles = {}, {}
for _, a in ipairs(arg or {}) do
    local kind, path = a:match("^(%a+)=(.+)$")
    if kind == "compile" then
        table.insert(compileFiles, path)
    elseif kind == "test" then
        table.insert(testFiles, path)
    else
        io.write("Unknown argument: " .. tostring(a) .. "\n")
        os.exit(2)
    end
end

-- 1. Compile every addon src/*.lua file in real Lua 5.1 (catches syntax + 60-upvalue + 200-local limits!)
io.write("[Lua 5.1 Bytecode Compilation]\n")
for _, filePath in ipairs(compileFiles) do
    local chunk, err = loadfile(filePath)
    if chunk then
        pass("compile " .. filePath)
    else
        fail("compile " .. filePath .. " -> " .. tostring(err))
    end
end

-- 2. Run every addons/<addon>/tests/**/*.tests.lua suite
for _, testPath in ipairs(testFiles) do
    local chunk, err = loadfile(testPath)
    if not chunk then
        fail("load " .. testPath .. " -> " .. tostring(err))
    else
        local ok, suiteFn = pcall(chunk)
        if not ok then
            fail("exec " .. testPath .. " -> " .. tostring(suiteFn))
        elseif type(suiteFn) == "function" then
            suiteFn(T)
        end
    end
end

io.write(string.format("\nSummary: %d passed, %d failed\n", totalPassed, totalFailed))
if totalFailed > 0 then
    os.exit(1)
end
-- Guard against silently-green runs (e.g. discovery found nothing).
if totalPassed == 0 then
    io.write("FAIL: no compile checks or tests were run (invoke via scripts/test.ps1)\n")
    os.exit(1)
end
