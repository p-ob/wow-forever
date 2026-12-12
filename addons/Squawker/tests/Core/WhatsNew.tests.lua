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
                stubAddonVersion("1.2.0")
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
                T.assertEqual(release.version, "1.2.0", "matches running addon version")

                -- Upgrading from an older seen version also triggers
                ns.Store.SetLastSeenVersion("1.1.0")
                local shouldShowUpgrade, upgradeRelease = ns.WhatsNew.ShouldShowOnLogin()
                T.assertTrue(shouldShowUpgrade, "upgrade from 1.1.0 to 1.2.0 shows What's New")
                T.assertEqual(upgradeRelease.version, "1.2.0", "matches upgraded version")

                -- Marking seen suppresses future auto-shows
                ns.WhatsNew.MarkCurrentVersionSeen()
                T.assertEqual(ns.Store.GetLastSeenVersion(), "1.2.0", "lastSeenVersion persisted")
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
            end,
        },
    })
end
