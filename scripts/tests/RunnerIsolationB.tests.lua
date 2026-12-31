---@diagnostic disable: undefined-global
-- Paired with RunnerIsolationA.tests.lua to verify that scripts/lib/run_tests.lua
-- restores _G and package.loaded between sibling *.tests.lua files.
return function(T)
    T.suite("Test Runner Isolation (B)", {
        {
            name = "starts with clean _G and package.loaded after previous test file",
            fn = function()
                T.assertNil(_G.__RUNNER_ISOLATION_LEAK, "global leaked by RunnerIsolationA was cleared")
                T.assertNil(package.loaded["__runner_isolation_mod"], "package.loaded leaked by RunnerIsolationA was cleared")
            end,
        },
    })
end
