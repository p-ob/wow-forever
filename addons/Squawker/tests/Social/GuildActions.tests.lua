---@diagnostic disable: undefined-global, undefined-field, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Social/GuildActions", {
        {
            name = "GetGuildRoster returns empty snapshot when not in a guild",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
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
                local ns = Mock.LoadSquawkerActions()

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
        {
            name = "Last online, officer management actions, MOTD/Info editing, and Guild Event Log respect permissions",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()

                Mock.Stub("IsInGuild", function() return true end)
                Mock.Stub("GetGuildInfo", function() return "Knights of Camelot" end)
                Mock.Stub("GetNumGuildMembers", function() return 2, 1 end)
                Mock.Stub("GetGuildRosterInfo", function(i)
                    if i == 1 then
                        return "Aldric-Camelot", "Officer", 1, 60, "Paladin", "Ironforge", "", "", true, 0, "PALADIN", 0, 0, false, false, 0, "Player-1001-0002"
                    elseif i == 2 then
                        return "Borin-Camelot", "Member", 3, 54, "Hunter", "Tanaris", "", "", false, 0, "HUNTER", 0, 0, false, false, 0, "Player-1001-0004"
                    end
                    return nil
                end)
                Mock.Stub("GetGuildRosterLastOnline", function(i)
                    if i == 2 then
                        return 0, 0, 3, 4
                    end
                    return 0, 0, 0, 0
                end)

                local promoted, demoted, removedGuid, savedMotd, savedInfo
                local allowAll = false
                Mock.Stub("CanGuildPromote", function() return allowAll end)
                Mock.Stub("CanGuildDemote", function() return allowAll end)
                Mock.Stub("CanGuildRemove", function() return allowAll end)
                Mock.Stub("CanEditMOTD", function() return allowAll end)
                Mock.Stub("CanEditGuildInfo", function() return allowAll end)
                Mock.Stub("C_GuildInfo", {
                    GetMOTD = function() return "Initial MOTD" end,
                    GetInfoText = function() return "Raid Tue/Thu" end,
                    Promote = function(n) promoted = n end,
                    Demote = function(n) demoted = n end,
                    RemoveFromGuild = function(g) removedGuid = g end,
                    SetMOTD = function(m) savedMotd = m end,
                    SetInfoText = function(t) savedInfo = t end,
                })

                local roster = ns.Actions.GetGuildRoster()
                T.assertEqual(roster.infoText, "Raid Tue/Thu", "info text read")
                T.assertEqual(roster.offline[1].lastOnlineText, "3d ago", "offline last online formatted")
                T.assertFalse(roster.canPromote, "cannot promote without permission")
                T.assertFalse(ns.Actions.PromoteGuildMember("Borin"), "promote blocked")
                T.assertFalse(ns.Actions.DemoteGuildMember("Borin"), "demote blocked")
                T.assertFalse(ns.Actions.RemoveGuildMember("Borin", "Player-1001-0004"), "remove blocked")
                T.assertFalse(ns.Actions.SetGuildMOTD("New MOTD"), "MOTD edit blocked")
                T.assertFalse(ns.Actions.SetGuildInfoText("New Info"), "Info edit blocked")

                allowAll = true
                local officerRoster = ns.Actions.GetGuildRoster()
                T.assertTrue(officerRoster.canPromote and officerRoster.canDemote and officerRoster.canRemove, "officer permissions detected")
                T.assertTrue(officerRoster.canEditMotd and officerRoster.canEditGuildInfo, "edit permissions detected")
                T.assertTrue(ns.Actions.PromoteGuildMember("Borin"), "promote succeeds")
                T.assertEqual(promoted, "Borin", "promoted name passed")
                T.assertTrue(ns.Actions.DemoteGuildMember("Borin"), "demote succeeds")
                T.assertEqual(demoted, "Borin", "demoted name passed")
                T.assertTrue(ns.Actions.RemoveGuildMember("Borin", "Player-1001-0004"), "remove succeeds")
                T.assertEqual(removedGuid, "Player-1001-0004", "removed GUID passed")
                T.assertTrue(ns.Actions.SetGuildMOTD("  New MOTD  "), "MOTD edit succeeds")
                T.assertEqual(savedMotd, "New MOTD", "trimmed MOTD saved")
                T.assertTrue(ns.Actions.SetGuildInfoText("Updated Info"), "Info edit succeeds")
                T.assertEqual(savedInfo, "Updated Info", "info text saved")

                -- Guild Event Log
                Mock.Stub("GetNumGuildEvents", function() return 3 end)
                Mock.Stub("GetGuildEventInfo", function(i)
                    if i == 1 then return "join", "Borin-Camelot", nil, nil, 0, 0, 2, 0 end
                    if i == 2 then return Mock.SECRET, "Secret", nil, nil, 0, 0, 0, 1 end
                    if i == 3 then return "promote", "Aldric-Camelot", "Borin-Camelot", "Raider", 0, 0, 0, 3 end
                    return nil
                end)
                local log = ns.Actions.GetGuildEventLog()
                T.assertEqual(#log, 2, "secret event skipped, 2 valid events returned newest-first")
                T.assertEqual(log[1].eventType, "promote", "newest event first")
                T.assertEqual(log[1].player1, "Aldric", "realm stripped from player1")
                T.assertEqual(log[1].player2, "Borin", "realm stripped from player2")
                T.assertEqual(log[1].rank, "Raider", "rank preserved")
                T.assertEqual(log[1].ageText, "3h ago", "age formatted")
                T.assertEqual(log[2].eventType, "join", "older event second")
            end,
        },
        {
            name = "Guild Bank snapshot captures live tabs, items, money, and logs and persists cached view",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                Mock.Stub("IsInGuild", function() return true end)
                Mock.Stub("GetGuildInfo", function() return "Knights of Camelot" end)
                Mock.Stub("GetRealmName", function() return "Camelot" end)
                Mock.Stub("C_GuildBank", { IsGuildBankEnabled = function() return true end })
                Mock.Stub("GetGuildBankMoney", function() return 123456 end)
                Mock.Stub("GetNumGuildBankTabs", function() return 2 end)
                Mock.Stub("GetCurrentGuildBankTab", function() return 1 end)
                Mock.Stub("GetGuildBankTabInfo", function(tab)
                    if tab == 1 then return "Consumables", 134830, true end
                    if tab == 2 then return "Officer Vault", 134831, false end
                    return nil
                end)
                Mock.Stub("GetGuildBankItemInfo", function(tab, slot)
                    if tab == 1 and slot == 1 then
                        return 134830, 10
                    end
                    return nil
                end)
                Mock.Stub("GetGuildBankItemLink", function(tab, slot)
                    if tab == 1 and slot == 1 then
                        return "|cff1eff00|Hitem:13446::::::::60:::::::|h[Major Healing Potion]|h|r"
                    end
                    return nil
                end)
                Mock.Stub("GetNumGuildBankTransactions", function(tab) return tab == 1 and 1 or 0 end)
                Mock.Stub("GetGuildBankTransaction", function(tab, i)
                    if tab == 1 and i == 1 then
                        return "deposit", "Aldric-Camelot", "|cff1eff00|Hitem:13446::::::::60:::::::|h[Major Healing Potion]|h|r", 10, nil, nil, 0, 0, 0, 2
                    end
                    return nil
                end)
                Mock.Stub("GetNumGuildBankMoneyTransactions", function() return 1 end)
                Mock.Stub("GetGuildBankMoneyTransaction", function(i)
                    if i == 1 then
                        return "deposit", "Aria-Camelot", 50000, 0, 0, 1, 0
                    end
                    return nil
                end)

                T.assertTrue(ns.Actions.IsGuildBankAvailable(), "guild bank enabled")
                T.assertNil(ns.Actions.CaptureGuildBankSnapshot(), "cannot capture while not at bank")

                ns.Actions.SetAtGuildBank(true)
                local snap = ns.Actions.CaptureGuildBankSnapshot()
                T.assertNotNil(snap, "snapshot captured while at bank")
                T.assertEqual(snap.money, 123456, "gold captured in copper")
                T.assertEqual(#snap.tabs, 2, "2 tabs captured")
                T.assertEqual(snap.tabs[1].name, "Consumables", "tab 1 name")
                T.assertTrue(snap.tabs[1].canView, "tab 1 viewable")
                T.assertEqual(#snap.tabs[1].items, 1, "tab 1 has 1 item stack")
                T.assertEqual(snap.tabs[1].items[1].name, "Major Healing Potion", "item name parsed from link")
                T.assertEqual(snap.tabs[1].items[1].quality, 2, "uncommon quality parsed")
                T.assertEqual(snap.tabs[1].items[1].count, 10, "stack count captured")
                T.assertFalse(snap.tabs[2].canView, "tab 2 restricted")
                T.assertEqual(#snap.itemLogs[1], 1, "tab 1 item log captured")
                T.assertEqual(#snap.moneyLog, 1, "money log captured")

                -- Leaving the bank preserves cached snapshot with isLive = false
                ns.Actions.SetAtGuildBank(false)
                local cached = ns.Actions.GetGuildBankData()
                T.assertNotNil(cached, "cached snapshot retrievable away from bank")
                T.assertFalse(cached.isLive, "marked cached when away from bank")
                T.assertEqual(cached.tabs[1].items[1].name, "Major Healing Potion", "cached item intact")

                local formatted = ns.Actions.FormatGuildMoney(123456)
                T.assertTrue(formatted:find("12g", 1, true) ~= nil and formatted:find("34s", 1, true) ~= nil and formatted:find("56c", 1, true) ~= nil, "money formatted cleanly")

                -- Revoking view permission clears cached items & logs for that tab
                ns.Actions.SetAtGuildBank(true)
                Mock.Stub("GetGuildBankTabInfo", function(tab)
                    if tab == 1 then return "Consumables", 134830, false end
                    if tab == 2 then return "Officer Vault", 134831, false end
                    return nil
                end)
                local revoked = ns.Actions.CaptureGuildBankSnapshot()
                T.assertEqual(#revoked.tabs[1].items, 0, "revoked tab items cleared")
                T.assertNil(revoked.itemLogs[1], "revoked tab item logs cleared")

                -- Confirmed-empty hydrated tab replaces stale items even when another tab is selected
                Mock.Stub("GetGuildBankTabInfo", function(tab)
                    if tab == 1 then return "Consumables", 134830, true end
                    if tab == 2 then return "Mats", 134831, true end
                    return nil
                end)
                local tab1HasItem = true
                Mock.Stub("GetGuildBankItemInfo", function(tab, slot)
                    if tab == 1 and slot == 1 and tab1HasItem then
                        return 134830, 5
                    end
                    return nil
                end)
                Mock.Stub("GetCurrentGuildBankTab", function() return 1 end)
                local hydrated = ns.Actions.CaptureGuildBankSnapshot()
                T.assertEqual(#hydrated.tabs[1].items, 1, "tab 1 hydrated with 1 item")

                -- Now tab 1 is emptied and user switches to tab 2; tab 1 was already hydrated so empty state wins
                tab1HasItem = false
                Mock.Stub("GetCurrentGuildBankTab", function() return 2 end)
                local emptied = ns.Actions.CaptureGuildBankSnapshot()
                T.assertEqual(#emptied.tabs[1].items, 0, "hydrated empty tab replaces stale cached items")
            end,
        },
    })
end
