---@diagnostic disable: undefined-global
-- Paired with RunnerIsolationB.tests.lua to verify that scripts/lib/run_tests.lua
-- restores _G and package.loaded between sibling *.tests.lua files.
return function(T)
    T.suite("Test Runner Isolation (A)", {
        {
            name = "intentionally sets a global and mutates package.loaded without cleanup",
            fn = function()
                _G.__RUNNER_ISOLATION_LEAK = "leaked_from_A"
                package.loaded["__runner_isolation_mod"] = { leaked = true }
                package.loaded["math"] = { stubbed = true }
                T.assertEqual(_G.__RUNNER_ISOLATION_LEAK, "leaked_from_A", "sentinel set in A")
            end,
        },
    })
end
