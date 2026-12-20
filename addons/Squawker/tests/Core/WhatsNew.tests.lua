---@diagnostic disable: undefined-global, undefined-field, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

local function stubAddonVersion(version)
    Mock.Stub("C_AddOns", {
        GetAddOnMetadata = function(name, key)
            if name == "Squawker" and key == "Version" then
                return version
            end
            return nil
        end,
    })
end

return function(T)
    T.suite("Core/WhatsNew", {
        {
            name = "Fresh install stamps lastSeenVersion and does not auto-show What's New over Welcome",
            fn = function()
                Mock.Reset()
                stubAddonVersion("1.2.0")
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                T.assertFalse(ns.Store.HasSeenWelcome(), "fresh install has welcomeSeen = false")
                T.assertTrue(ns.Store.ShouldShowWhatsNew(), "showWhatsNew defaults to true")
                T.assertEqual(ns.Store.GetLastSeenVersion(), "1.2.0", "fresh install stamps current version")

                local shouldShow, release = ns.WhatsNew.ShouldShowOnLogin()
                T.assertFalse(shouldShow, "does not auto-show on fresh install")
                T.assertNil(release, "no release returned when skipped")

                -- Even after Welcome is completed, fresh install already stamped 1.2.0
                ns.Store.SetWelcomeSeen(true)
                local afterWelcome = ns.WhatsNew.ShouldShowOnLogin()
                T.assertFalse(afterWelcome, "does not auto-show for same version after completing Welcome")
            end,
        },
        {
            name = "Returning install upgrading from prior or pre-feature version triggers What's New once",
            fn = function()
                Mock.Reset()
                stubAddonVersion("1.3.0")
                -- Simulate an existing SavedVariables DB from before What's New existed
                SquawkerDB = {
                    version = 1,
                    config = {
                        welcomeSeen = true,
                    },
                }

                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                T.assertTrue(ns.Store.HasSeenWelcome(), "existing install keeps welcomeSeen = true")
                T.assertNil(ns.Store.GetLastSeenVersion(), "pre-feature upgrade starts with lastSeenVersion = nil")

                local shouldShow, release = ns.WhatsNew.ShouldShowOnLogin()
                T.assertTrue(shouldShow, "upgrade from pre-feature version shows What's New")
                T.assertNotNil(release, "release notes returned")
                T.assertEqual(release.version, "1.3.0", "matches running addon version")

                -- Upgrading from an older seen version also triggers
                ns.Store.SetLastSeenVersion("1.2.0")
                local shouldShowUpgrade, upgradeRelease = ns.WhatsNew.ShouldShowOnLogin()
                T.assertTrue(shouldShowUpgrade, "upgrade from 1.2.0 to 1.3.0 shows What's New")
                T.assertEqual(upgradeRelease.version, "1.3.0", "matches upgraded version")

                -- Marking seen suppresses future auto-shows
                ns.WhatsNew.MarkCurrentVersionSeen()
                T.assertEqual(ns.Store.GetLastSeenVersion(), "1.3.0", "lastSeenVersion persisted")
                local afterMark = ns.WhatsNew.ShouldShowOnLogin()
                T.assertFalse(afterMark, "already-seen version does not re-show")
            end,
        },
        {
            name = "Opt-out setting and unrecorded patch versions suppress auto-show",
            fn = function()
                Mock.Reset()
                stubAddonVersion("1.2.0")
                SquawkerDB = {
                    version = 1,
                    config = {
                        welcomeSeen = true,
                        lastSeenVersion = "1.1.0",
                    },
                }

                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                ns.Store.SetShowWhatsNew(false)
                T.assertFalse(ns.Store.ShouldShowWhatsNew(), "opt-out persisted")
                local optedOut = ns.WhatsNew.ShouldShowOnLogin()
                T.assertFalse(optedOut, "opt-out suppresses auto-show")

                -- Re-enable, but run a hotfix version that has no curated entry
                ns.Store.SetShowWhatsNew(true)
                stubAddonVersion("1.2.99")
                local noNotes = ns.WhatsNew.ShouldShowOnLogin()
                T.assertFalse(noNotes, "version without curated release notes does not auto-show")
            end,
        },
        {
            name = "PLAYER_ENTERING_WORLD opens What's New after login timer and defers during combat lockdown",
            fn = function()
                Mock.Reset()
                stubAddonVersion("1.2.0")
                SquawkerDB = {
                    version = 1,
                    config = {
                        welcomeSeen = true,
                        lastSeenVersion = "1.1.0",
                    },
                }

                local inCombat = true
                Mock.Stub("InCombatLockdown", function()
                    return inCombat
                end)

                local ns = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")
                Mock.FireEvent("PLAYER_ENTERING_WORLD", true, false)
                Mock.FlushTimers()

                T.assertFalse(ns.UI.WhatsNewView.IsShown(), "deferred while InCombatLockdown() is true")

                -- Leaving combat opens the deferred dialog
                inCombat = false
                Mock.FireEvent("PLAYER_REGEN_ENABLED")
                T.assertTrue(ns.UI.WhatsNewView.IsShown(), "opens automatically when combat ends")

                -- Hiding while UIParent is hidden (loading screen) does NOT mark seen
                UIParent:Hide()
                ns.UI.WhatsNewView.Hide()
                T.assertEqual(ns.Store.GetLastSeenVersion(), "1.1.0", "hidden UIParent transition does not mark seen")

                -- Normal dismissal marks current version seen
                UIParent:Show()
                ns.UI.WhatsNewView.Show()
                T.assertTrue(ns.UI.WhatsNewView.IsShown(), "dialog reopened")
                ns.UI.WhatsNewView.Hide()
                T.assertEqual(ns.Store.GetLastSeenVersion(), "1.2.0", "normal close marks current version seen")
            end,
        },
        {
            name = "Store.ResetAll preserves lastSeenVersion and showWhatsNew preferences",
            fn = function()
                Mock.Reset()
                stubAddonVersion("1.2.0")
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()
                ns.Store.SetWelcomeSeen(true)
                ns.Store.SetShowWhatsNew(false)
                ns.Store.SetLastSeenVersion("1.2.0")

                ns.Store.ResetAll()
                T.assertFalse(ns.Store.ShouldShowWhatsNew(), "ResetAll preserves showWhatsNew = false")
                T.assertEqual(ns.Store.GetLastSeenVersion(), "1.2.0", "ResetAll preserves lastSeenVersion")

                -- Pre-feature install with pending nil lastSeenVersion stays nil across ResetAll
                ns.Store.SetShowWhatsNew(true)
                ns.Store.SetLastSeenVersion(nil)
                ns.Store.ResetAll()
                T.assertNil(ns.Store.GetLastSeenVersion(), "ResetAll preserves nil lastSeenVersion")
                local stillDue = ns.WhatsNew.ShouldShowOnLogin()
                T.assertTrue(stillDue, "pending What's New dialog is not suppressed by ResetAll")
            end,
        },
        {
            name = "WhatsNew.Register keeps releases sorted newest-first by semver and WhatsNewView switches versions cleanly",
            fn = function()
                Mock.Reset()
                stubAddonVersion("1.3.0")
                local ns = Mock.LoadSquawkerFull()
                Mock.FireEvent("ADDON_LOADED", "Squawker")

                -- Register out-of-order future and older versions
                ns.WhatsNew.Register({
                    version = "1.10.0",
                    date = "2026-12-20",
                    headline = "Ten minor versions later.",
                    items = { { title = "Big feature", body = "Details." } },
                })
                ns.WhatsNew.Register({
                    version = "0.9.0",
                    date = "2026-12-04",
                    headline = "Older beta.",
                    items = { { title = "Beta item", body = "Details." } },
                })

                local releases = ns.WhatsNew.GetReleases()
                T.assertEqual(releases[1].version, "1.10.0", "1.10.0 sorts ahead of 1.7.0 (numeric semver)")
                T.assertEqual(releases[2].version, "1.7.0", "1.7.0 is second")
                T.assertEqual(releases[3].version, "1.6.0", "1.6.0 is third")
                T.assertEqual(releases[4].version, "1.5.0", "1.5.0 is fourth")
                T.assertEqual(releases[5].version, "1.4.0", "1.4.0 is fifth")
                T.assertEqual(releases[6].version, "1.3.0", "1.3.0 is sixth")
                T.assertEqual(releases[#releases].version, "0.9.0", "0.9.0 sorts last")

                -- Show defaults to current version (1.3.0) and switches cleanly via SelectVersion
                ns.UI.WhatsNewView.Show()
                T.assertEqual(ns.UI.WhatsNewView.GetSelectedVersion(), "1.3.0", "defaults to running addon version")
                ns.UI.WhatsNewView.SelectVersion("1.0.0")
                T.assertEqual(ns.UI.WhatsNewView.GetSelectedVersion(), "1.0.0", "switches to selected older version")
                ns.UI.WhatsNewView.Hide()
            end,
        },
    })
end
