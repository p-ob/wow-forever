---@diagnostic disable: undefined-global, undefined-field, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Social/GuildActions", {
        {
            name = "GetGuildRoster returns empty snapshot when not in a guild",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperActions()
                Mock.Stub("IsInGuild", function() return false end)

                local roster = ns.Actions.GetGuildRoster()
                T.assertFalse(roster.inGuild, "not in guild")
                T.assertEqual(roster.onlineCount, 0, "0 online")
                T.assertEqual(roster.totalCount, 0, "0 total")
                T.assertEqual(#roster.online, 0, "empty online list")
                T.assertEqual(#roster.offline, 0, "empty offline list")

                local onC, totC, inG = ns.Actions.GetGuildSummaryCounts()
                T.assertEqual(onC, 0, "summary 0 online")
                T.assertEqual(totC, 0, "summary 0 total")
                T.assertFalse(inG, "summary not in guild")
            end,
        },
        {
            name = "GetGuildRoster sorts by rank then name, respects officer note permissions, and skips secret rows",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperActions()

                local rows = {
                    { "Zara-Camelot", "Member", 3, 60, "Mage", "Stormwind", "Raider", "Secret Officer Note", true, 0, "MAGE", 0, 0, false, false, 0, "Player-1001-0001" },
                    { "Aldric-Camelot", "Officer", 1, 60, "Paladin", "Ironforge", "MT", "Trusted", true, 1, "PALADIN", 0, 0, false, false, 0, "Player-1001-0002" },
                    { "Aria Thornfield-Camelot", "Guild Master", 0, 60, "Warrior", "Elwynn Forest", "GM", "", true, 0, "WARRIOR", 0, 0, false, false, 0, Mock.GetState().playerGuid },
                    { "Borin-Camelot", "Member", 3, 54, "Hunter", "Tanaris", "", "Alt", false, 0, "HUNTER", 0, 0, false, false, 0, "Player-1001-0004" },
                    { Mock.SECRET, "Member", 3, 60, "Rogue", "Orgrimmar", "", "", true, 0, "ROGUE", 0, 0, false, false, 0, "Player-1001-0005" },
                }

                Mock.Stub("IsInGuild", function() return true end)
                Mock.Stub("GetGuildInfo", function() return "Knights of Camelot" end)
                Mock.Stub("GetNumGuildMembers", function() return #rows, 3 end)
                Mock.Stub("GetGuildRosterInfo", function(i)
                    local r = rows[i]
                    if not r then return nil end
                    return unpack(r)
                end)
                Mock.Stub("CanGuildInvite", function() return true end)
                Mock.Stub("CanEditPublicNote", function() return true end)

                local invited = nil
                local savedNote = nil
                local canViewOff = false
                local canEditOff = false
                Mock.Stub("C_GuildInfo", {
                    GetMOTD = function() return "Raid tonight at 8pm!" end,
                    CanViewOfficerNote = function() return canViewOff end,
                    CanEditOfficerNote = function() return canEditOff end,
                    Invite = function(name) invited = name end,
                    SetNote = function(guid, note, isPublic) savedNote = { guid = guid, note = note, isPublic = isPublic } end,
                    GuildRoster = function() end,
                })

                -- Without officer note permission: officerNote is stripped
                local roster = ns.Actions.GetGuildRoster()
                T.assertTrue(roster.inGuild, "in guild")
                T.assertEqual(roster.guildName, "Knights of Camelot", "guild name")
                T.assertEqual(roster.motd, "Raid tonight at 8pm!", "guild MOTD")
                T.assertTrue(roster.canInvite, "can invite")
                T.assertFalse(roster.canViewOfficerNote, "cannot view officer notes")
                T.assertEqual(#roster.online, 3, "3 non-secret online members")
                T.assertEqual(#roster.offline, 1, "1 offline member")

                -- Sorted by rankIndex ascending (0 -> 1 -> 3)
                T.assertEqual(roster.online[1].name, "Aria Thornfield", "GM sorted first")
                T.assertTrue(roster.online[1].isSelf, "self flagged")
                T.assertEqual(roster.online[2].name, "Aldric", "Officer sorted second")
                T.assertTrue(roster.online[2].isAFK, "AFK status detected")
                T.assertNil(roster.online[2].officerNote, "officer note hidden without permission")
                T.assertEqual(roster.online[3].name, "Zara", "Member sorted third")
                T.assertEqual(roster.online[3].publicNote, "Raider", "public note preserved")

                -- Officer note edit rejected without permission, public note allowed
                T.assertFalse(ns.Actions.SetGuildMemberNote("Player-1001-0001", "Denied", false), "officer note edit blocked without permission")
                T.assertTrue(ns.Actions.SetGuildMemberNote("Player-1001-0001", "Healer", true), "public note edit succeeds")
                T.assertEqual(savedNote.note, "Healer", "public note passed to C_GuildInfo.SetNote")
                T.assertTrue(savedNote.isPublic, "isPublic=true passed")

                -- With officer note permission enabled
                canViewOff = true
                canEditOff = true
                local offRoster = ns.Actions.GetGuildRoster()
                T.assertEqual(offRoster.online[2].officerNote, "Trusted", "officer note visible with permission")
                T.assertTrue(ns.Actions.SetGuildMemberNote("Player-1001-0002", "Officer Lead", false), "officer note edit allowed with permission")
                T.assertFalse(savedNote.isPublic, "isPublic=false passed")

                -- Guild invite trims and calls C_GuildInfo.Invite
                T.assertTrue(ns.Actions.InviteToGuild("  Merlin  "), "InviteToGuild succeeds")
                T.assertEqual(invited, "Merlin", "trimmed name sent to C_GuildInfo.Invite")
                T.assertFalse(ns.Actions.InviteToGuild("   "), "blank guild invite rejected")
            end,
        },
    })
end
