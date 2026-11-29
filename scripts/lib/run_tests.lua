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

local function listAddonDirs()
    local out = {}
    local p = io.popen('dir /ad /b "addons"')
    if p then
        for line in p:lines() do
            if line ~= "" then
                table.insert(out, line)
            end
        end
        p:close()
    end
    table.sort(out)
    return out
end

local function listFiles(dir, pattern)
    local out = {}
    local p = io.popen('dir /s /b "' .. dir:gsub("/", "\\") .. "\\" .. pattern .. '" 2>nul')
    if p then
        for line in p:lines() do
            if line ~= "" then
                table.insert(out, line)
            end
        end
        p:close()
    end
    table.sort(out)
    return out
end

local addonNames = listAddonDirs()

-- 1. Compile every addon src/*.lua file in real Lua 5.1 (catches syntax + 60-upvalue + 200-local limits!)
io.write("[Lua 5.1 Bytecode Compilation]\n")
for _, name in ipairs(addonNames) do
    local srcDir = "addons/" .. name .. "/src"
    for _, filePath in ipairs(listFiles(srcDir, "*.lua")) do
        local chunk, err = loadfile(filePath)
        if chunk then
            pass("compile " .. filePath:gsub("^.*\\addons\\", "addons\\"))
        else
            fail("compile " .. filePath .. " -> " .. tostring(err))
        end
    end
end

-- 2. Discover and run every addons/<addon>/tests/test_*.lua suite
for _, name in ipairs(addonNames) do
    local testsDir = "addons/" .. name .. "/tests"
    for _, testPath in ipairs(listFiles(testsDir, "test_*.lua")) do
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
end

io.write(string.format("\nSummary: %d passed, %d failed\n", totalPassed, totalFailed))
if totalFailed > 0 then
    os.exit(1)
end
