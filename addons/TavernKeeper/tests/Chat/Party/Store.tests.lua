---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/Party/Store", {
        {
            name = "Party lifecycle creates, upgrades dungeon title, dedupes surnames, tracks leave/offline, and archives",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                ns.Store.Init()

                Mock.SetState({ inGroup = true, zoneName = "Thousand Needles" })
                Mock.SetUnit("party1", { name = "Borin Ironbrook", class = "HUNTER", guid = "Player-1001-0000BBBB" })
                Mock.SetGuidInfo("Player-1001-0000BBBB", "Hunter", "HUNTER", "Orc", "Orc", 2, "Borin Ironbrook", "Camelot")

                -- Sync before chat (UnitName("player") returns "Aria" without surname)
                local active = ns.Store.SyncActiveParty("Party-123")
                T.assertTrue(active ~= nil, "active party created")
                T.assertEqual(active.title, "Thousand Needles", "initial zone title")

                -- Now send party message with full surname "Aria Thornfield-Camelot"
                local ok, tid = ns.Store.RecordMessage("ready to pull", "Aria Thornfield-Camelot", "Party", "Party", Mock.GetState().playerGuid, 201)
                T.assertTrue(ok, "party msg recorded")
                T.assertEqual(tid, "party:" .. active.id, "mapped to party thread")

                -- Ensure "Aria" and "Aria Thornfield" were deduped into 1 member (+ Borin = 2 total)
                local memberCount = 0
                for _, m in pairs(active.members) do
                    memberCount = memberCount + 1
                    if m.guid == Mock.GetState().playerGuid then
                        T.assertEqual(m.name, "Aria Thornfield", "surname preserved in party roster")
                    end
                end
                T.assertEqual(memberCount, 2, "deduped party member count")

                -- Zone into a dungeon -> title upgrades automatically
                Mock.SetState({ inInstance = true, instanceType = "party", instanceName = "Razorfen Kraul" })
                ns.Store.SyncActiveParty()
                T.assertEqual(active.title, "Razorfen Kraul", "upgraded to dungeon name")

                -- Third member joins, then leaves while group stays active -> marked left=true
                Mock.SetUnit("party2", { name = "Willyum", class = "MAGE", guid = "Player-1001-0000WILL" })
                ns.Store.SyncActiveParty()
                T.assertTrue(active.members["Willyum-Camelot"] ~= nil, "Willyum added to roster")
                T.assertNil(active.members["Willyum-Camelot"].left, "Willyum active while in group")

                Mock.SetUnit("party2", nil)
                ns.Store.SyncActiveParty()
                T.assertTrue(active.members["Willyum-Camelot"].left == true, "Willyum marked left after leaving live group")
                T.assertNil(active.members["Borin Ironbrook-Camelot"].left, "Borin still active")

                -- Borin disconnects -> marked offline=true, then reconnects -> cleared
                Mock.SetUnit("party1", { name = "Borin Ironbrook", class = "HUNTER", guid = "Player-1001-0000BBBB", connected = false })
                ns.Store.SyncActiveParty()
                T.assertTrue(active.members["Borin Ironbrook-Camelot"].offline == true, "Borin marked offline when disconnected")

                Mock.SetUnit("party1", { name = "Borin Ironbrook", class = "HUNTER", guid = "Player-1001-0000BBBB", connected = true })
                ns.Store.SyncActiveParty()
                T.assertNil(active.members["Borin Ironbrook-Camelot"].offline, "Borin offline cleared on reconnect")

                -- Leave group -> archives party
                Mock.SetState({ inGroup = false, inInstance = false, instanceType = "none" })
                ns.Store.ArchiveActiveParty()
                T.assertNil(ns.Store.GetActiveParty(), "no active party after leaving")
                local archived = ns.Store.GetArchivedParties()
                T.assertEqual(#archived, 1, "1 archived party")
                T.assertEqual(archived[1].title, "Razorfen Kraul", "archived title preserved")

                -- Silent party (0 messages) is discarded on leave
                Mock.SetState({ inGroup = true, zoneName = "Orgrimmar" })
                ns.Store.SyncActiveParty("Party-456")
                Mock.SetState({ inGroup = false })
                ns.Store.ArchiveActiveParty()
                T.assertEqual(#ns.Store.GetArchivedParties(), 1, "silent party not archived")
            end,
        },
        {
            name = "Archived parties are scoped per character",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                ns.Store.Init()

                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                ns.Store.RecordMessage("pulling", "Mira Lightwell-Camelot", "Party", "Party", "Player-1001-0000CCCC", 304)
                Mock.SetState({ inGroup = false })
                ns.Store.ArchiveActiveParty()
                T.assertEqual(#ns.Store.GetArchivedParties(), 1, "main sees 1 archived party")

                Mock.SetState({
                    playerName = "Altchar",
                    playerFullName = "Altchar",
                    playerGuid = "Player-1001-0000ALT1",
                })
                local altNS = Mock.LoadTavernKeeperCore()
                altNS.Store.Init()
                T.assertEqual(#altNS.Store.GetArchivedParties(), 0, "alt does not see main archived parties")
            end,
        },
        {
            name = "GetSortedPartyMembers sorts leader, assistant, active members, and departed members",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()

                local thread = {
                    active = true,
                    members = {
                        ["Zed-Camelot"] = { key = "Zed-Camelot", name = "Zed", isLeader = false },
                        ["Amy-Camelot"] = { key = "Amy-Camelot", name = "Amy", isLeader = true },
                        ["Bob-Camelot"] = { key = "Bob-Camelot", name = "Bob", isAssistant = true },
                        ["Old-Camelot"] = { key = "Old-Camelot", name = "Old", left = true },
                    },
                }

                local activeOnly = ns.Store.GetSortedPartyMembers(thread, false)
                T.assertEqual(#activeOnly, 3, "departed omitted when includeLeft=false")
                T.assertEqual(activeOnly[1].name, "Amy", "leader first")
                T.assertEqual(activeOnly[2].name, "Bob", "assistant second")
                T.assertEqual(activeOnly[3].name, "Zed", "member third")

                local withLeft = ns.Store.GetSortedPartyMembers(thread, true)
                T.assertEqual(#withLeft, 4, "departed included when includeLeft=true")
                T.assertEqual(withLeft[4].name, "Old", "departed sorted last")
            end,
        },
        {
            name = "Raid Warning subtype is kept on raid thread messages while analytics stay on Raid",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                ns.Store.Init()

                Mock.SetState({ inGroup = true, inRaid = true, zoneName = "Molten Core" })
                local active = ns.Store.SyncActiveParty("Raid-1")
                T.assertTrue(active ~= nil and active.isRaid == true, "raid thread created")

                local ok, tid, chan = ns.Store.RecordMessage("Spread out!", "Borin Ironbrook-Camelot", "Raid", "Raid", "Player-1001-0000BBBB", 301, nil, "RaidWarning")
                T.assertTrue(ok, "raid warning recorded")
                T.assertEqual(tid, "party:" .. active.id, "routed to live raid thread")
                T.assertEqual(chan, "Raid", "analytics channel stays Raid")
                T.assertEqual(active.messages[1].chatType, "RaidWarning", "party message keeps RaidWarning subtype")

                ns.Store.RecordMessage("ok", "Borin Ironbrook-Camelot", "Raid", "Raid", "Player-1001-0000BBBB", 302)
                T.assertEqual(active.messages[2].chatType, "Raid", "normal raid chat defaults to Raid")
            end,
        },
        {
            name = "Group threads cap history at MAX_PARTY_MESSAGES for parties and MAX_RAID_MESSAGES for raids",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                ns.Store.Init()
                local partyCap = ns.Config.MAX_PARTY_MESSAGES
                local raidCap = ns.Config.MAX_RAID_MESSAGES
                T.assertTrue(raidCap > partyCap, "raid cap larger than party cap")

                Mock.SetState({ inGroup = true, inRaid = false })
                local party = ns.Store.SyncActiveParty("Party-cap")
                for i = 1, partyCap + 15 do
                    ns.Store.RecordPartyMessage("Borin-Camelot", "Borin", "HUNTER", "msg " .. i, "Party")
                end
                T.assertEqual(#party.messages, partyCap, "party trimmed to party cap")
                T.assertEqual(party.messages[1].m, "msg 16", "oldest party messages evicted first")

                Mock.SetState({ inRaid = true })
                for i = 1, raidCap + 5 do
                    ns.Store.RecordPartyMessage("Borin-Camelot", "Borin", "HUNTER", "raid " .. i, "Raid")
                end
                T.assertTrue(party.isRaid == true, "converted thread flagged as raid")
                T.assertEqual(#party.messages, raidCap, "raid trimmed to raid cap")
                T.assertEqual(party.messages[raidCap].m, "raid " .. (raidCap + 5), "newest raid message kept")
            end,
        },
        {
            name = "Raid roster snapshots subgroups from GetRaidRosterInfo and sorts by subgroup",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                ns.Store.Init()

                Mock.SetState({ inGroup = true, inRaid = true, zoneName = "Onyxia's Lair" })
                Mock.SetUnit("raid1", { name = "Zara", class = "MAGE", guid = "Player-1001-0000ZARA" })
                Mock.SetUnit("raid2", { name = "Alden", class = "WARRIOR", guid = "Player-1001-0000ALDN" })
                Mock.SetUnit("raid3", { name = "Bram", class = "PRIEST", guid = "Player-1001-0000BRAM" })
                _G.GetRaidRosterInfo = function(idx)
                    local groups = { [1] = 2, [2] = 1, [3] = 2 }
                    return "Unit" .. idx, 0, groups[idx]
                end

                local raid = ns.Store.SyncActiveParty("Raid-Sub-1")
                local sorted = ns.Store.GetSortedPartyMembers(raid, false)
                T.assertEqual(sorted[1].name, "Alden", "subgroup 1 member sorts first")
                T.assertEqual(sorted[1].subgroup, 1, "Alden subgroup=1")
                T.assertEqual(sorted[2].name, "Bram", "subgroup 2 sorted alphabetically (Bram before Zara)")
                T.assertEqual(sorted[2].subgroup, 2, "Bram subgroup=2")
                T.assertEqual(sorted[3].name, "Zara", "Zara follows Bram in subgroup 2")

                _G.GetRaidRosterInfo = nil
            end,
        },
        {
            name = "Snapshots live member role, dead/ghost status, and zone safely",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                ns.Store.Init()

                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                Mock.SetUnit("party1", { name = "Borin Ironbrook", class = "WARRIOR", guid = "Player-1001-0000BBBB" })
                Mock.SetUnit("party2", { name = "Kaelen", class = "PRIEST", guid = "Player-1001-0000CCCC" })

                _G.UnitGroupRolesAssigned = function(u)
                    if u == "party1" then return "TANK" end
                    if u == "party2" then return "HEALER" end
                    return "DAMAGER"
                end
                _G.UnitIsGhost = function(u) return u == "party2" end
                _G.UnitIsDeadOrGhost = function(u) return u == "party1" or u == "party2" end
                _G.C_Map = {
                    GetBestMapForUnit = function(u)
                        if u == "party1" then return 52 end
                        if u == "party2" then return 37 end
                        return nil
                    end,
                    GetMapInfo = function(id)
                        if id == 52 then return { name = "Westfall" } end
                        if id == 37 then return { name = "Elwynn Forest" } end
                        return nil
                    end,
                }

                local active = ns.Store.SyncActiveParty("Party-STATUS")
                T.assertTrue(active ~= nil, "active party created")

                local borin = active.members["Borin Ironbrook-Camelot"]
                local kaelen = active.members["Kaelen-Camelot"]
                T.assertEqual(borin.role, "TANK", "party1 tank role snapshotted")
                T.assertTrue(borin.isDead == true, "party1 dead state snapshotted")
                T.assertNil(borin.isGhost, "party1 not ghost")
                T.assertEqual(borin.zone, "Westfall", "party1 zone resolved via C_Map")

                T.assertEqual(kaelen.role, "HEALER", "party2 healer role snapshotted")
                T.assertTrue(kaelen.isGhost == true, "party2 ghost state snapshotted")
                T.assertTrue(kaelen.isDead == true, "party2 ghost implies isDead")
                T.assertEqual(kaelen.zone, "Elwynn Forest", "party2 zone resolved via C_Map")
            end,
        },
        {
            name = "Resolves WoW: Forever surnames for non-friend party members via GetPlayerInfoByGUID",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadTavernKeeperCore()
                ns.Store.Init()

                _G.IsInGroup = function() return true end
                _G.IsInRaid = function() return false end
                _G.UnitExists = function(u) return u == "player" or u == "party1" or u == "party2" end
                _G.UnitName = function(u)
                    if u == "player" then return "Aria", "Camelot" end
                    if u == "party1" then return "Dont", "Camelot" end
                    if u == "party2" then return "Koloss", "Camelot" end
                end
                _G.UnitClass = function(u)
                    if u == "party1" then return "Mage", "MAGE" end
                    if u == "party2" then return "Priest", "PRIEST" end
                    return "Mage", "MAGE"
                end
                _G.UnitGUID = function(u)
                    if u == "player" then return "Player-1001-0000AAAA" end
                    if u == "party1" then return "Player-1001-0000D001" end
                    if u == "party2" then return "Player-1001-0000K002" end
                end
                _G.GetPlayerInfoByGUID = function(guid)
                    if guid == "Player-1001-0000D001" then
                        return "Mage", "MAGE", "Undead", "Scourge", 2, "Dont Panic", "Camelot"
                    end
                    if guid == "Player-1001-0000K002" then
                        return "Priest", "PRIEST", "Undead", "Scourge", 2, "Koloss Boneweaver", "Camelot"
                    end
                    return nil
                end

                local active = ns.Store.SyncActiveParty("Party-SURNAME")
                T.assertNotNil(active, "active party created")
                local p1 = active.members["Dont Panic-Camelot"]
                local p2 = active.members["Koloss Boneweaver-Camelot"]
                T.assertNotNil(p1, "party1 keyed by full surname from GetPlayerInfoByGUID")
                T.assertEqual(p1.name, "Dont Panic", "party1 display name includes surname")
                T.assertNotNil(p2, "party2 keyed by full surname from GetPlayerInfoByGUID")
                T.assertEqual(p2.name, "Koloss Boneweaver", "party2 display name includes surname")
                T.assertNil(active.members["Dont-Camelot"], "no first-name-only duplicate for party1")
                T.assertNil(active.members["Koloss-Camelot"], "no first-name-only duplicate for party2")
            end,
        },
    })
end
