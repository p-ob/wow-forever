---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/Party/Store", {
        {
            name = "Party lifecycle creates, upgrades dungeon title, dedupes surnames, tracks leave/offline, and archives",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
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
                local ns = Mock.LoadSquawkerCore()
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
                local altNS = Mock.LoadSquawkerCore()
                altNS.Store.Init()
                T.assertEqual(#altNS.Store.GetArchivedParties(), 0, "alt does not see main archived parties")
            end,
        },
        {
            name = "GetSortedPartyMembers sorts leader, assistant, active members, and departed members",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()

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
                local ns = Mock.LoadSquawkerCore()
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
                local ns = Mock.LoadSquawkerCore()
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
                local ns = Mock.LoadSquawkerCore()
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
                local ns = Mock.LoadSquawkerCore()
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
                local ns = Mock.LoadSquawkerCore()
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
        {
            name = "Separates concurrent Home and Instance groups without clobbering Home party (#95)",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerActions()
                ns.Store.Init()

                local activeCats = { 1 }
                _G.LE_PARTY_CATEGORY_HOME = 1
                _G.LE_PARTY_CATEGORY_INSTANCE = 2
                _G.C_PartyInfo = {
                    GetActiveCategories = function() return activeCats end,
                    LeaveParty = function(cat)
                        _G._lastLeaveCat = cat
                    end,
                }
                _G.IsInGroup = function(cat)
                    if cat == 1 then return activeCats[1] == 1 or activeCats[2] == 1 end
                    if cat == 2 then return activeCats[1] == 2 or activeCats[2] == 2 end
                    if cat == nil then return #activeCats > 0 end
                    return false
                end
                _G.IsInRaid = function() return false end

                -- 1. Join Home party
                Mock.SetUnit("party1", { name = "Borin", class = "WARRIOR", guid = "Player-1001-0000HOME" })
                local home = ns.Store.SyncActiveParty("Home-GUID-1", false, 1)
                T.assertNotNil(home, "Home party created")
                T.assertEqual(home.category, 1, "Home thread has category=1")
                ns.Store.RecordPartyMessage("Borin-Camelot", "Borin", "WARRIOR", "queue popped!", "Party")

                -- 2. Enter Instance group while still in Home party
                activeCats = { 1, 2 }
                Mock.SetState({ zoneName = "Warsong Gulch" })
                local inst = ns.Store.SyncActiveParty("Inst-GUID-2", false, 2)
                T.assertNotNil(inst, "Instance party created")
                T.assertEqual(inst.category, 2, "Instance thread has category=2")
                T.assertTrue(home.active == true, "Home party stays active while in Instance group")
                T.assertEqual(#ns.Store.GetActiveParties(), 2, "both Home and Instance threads active")
                T.assertEqual(ns.Store.GetActiveParty(1), home, "GetActiveParty(HOME) returns Home thread")
                T.assertEqual(ns.Store.GetActiveParty(2), inst, "GetActiveParty(INSTANCE) returns Instance thread")
                T.assertEqual(ns.Store.GetActiveParty(), inst, "GetActiveParty() prefers Instance thread")

                -- Instance chat routes to Instance thread; Party chat routes to Home thread
                ns.Store.RecordPartyMessage("Stranger-Realm", "Stranger", "MAGE", "inc farm", "Instance")
                ns.Store.RecordPartyMessage("Borin-Camelot", "Borin", "WARRIOR", "nice game", "Party")
                T.assertEqual(#inst.messages, 1, "Instance message routed to Instance thread")
                T.assertEqual(#home.messages, 2, "Party message routed to Home thread")

                -- 3. Leave Instance group: only Instance archives, Home survives!
                activeCats = { 1 }
                ns.Store.ArchiveActiveParty(2)
                T.assertTrue(inst.active == false, "Instance thread archived")
                T.assertTrue(home.active == true, "Home thread still active after leaving Instance")
                T.assertEqual(ns.Store.GetActiveParty(), home, "GetActiveParty() falls back to Home thread")

                -- 4. Actions.LeaveGroup passes explicit category
                ns.Actions.LeaveGroup(2)
                T.assertEqual(_G._lastLeaveCat, 2, "LeaveGroup forwards explicit instance category")
                ns.Actions.LeaveGroup()
                T.assertEqual(_G._lastLeaveCat, 1, "LeaveGroup defaults to active home category")

                -- 5. SyncActiveParty for inactive Instance category while Home is active does not create phantom Instance thread
                local phantomInst = ns.Store.SyncActiveParty("Inst-Phantom", false, 2)
                T.assertNil(phantomInst, "SyncActiveParty(INSTANCE) returns nil when only Home is active")

                -- 6. SendGroupChat with unavailable explicit category returns false instead of falling through
                local sentMsgs = {}
                _G.C_ChatInfo = {
                    InChatMessagingLockdown = function() return false end,
                    SendChatMessage = function(msg, ctype)
                        table.insert(sentMsgs, { msg = msg, ctype = ctype })
                    end,
                }
                activeCats = { 2 }
                local sentHome = ns.Actions.SendGroupChat("secret home msg", 1)
                T.assertFalse(sentHome, "SendGroupChat(HOME) returns false when only Instance is active")
                T.assertEqual(#sentMsgs, 0, "did not leak Home message to Instance chat")

                -- 7. ResetPartyRun(home.id) while Instance is also active only resets Home, not Instance
                activeCats = { 1, 2 }
                local inst2 = ns.Store.SyncActiveParty("Inst-GUID-3", false, 2)
                home.stats = { capturedAt = 1, metrics = { damage = { total = 100 } } }
                inst2.stats = { capturedAt = 2, metrics = { damage = { total = 500 } } }
                local blizzResetCalls = 0
                _G.C_DamageMeter = {
                    ResetAllCombatSessions = function()
                        blizzResetCalls = blizzResetCalls + 1
                    end,
                }
                ns.Actions.ResetPartyRun(home.id)
                T.assertNil(home.stats, "Home thread stats cleared")
                T.assertNotNil(inst2.stats, "Instance thread stats preserved when resetting Home")
                T.assertEqual(blizzResetCalls, 0, "Blizzard combat sessions not wiped when resetting non-preferred Home thread")

                -- 8. RecordPartyMessage for unhydrated Instance does not append to Home
                activeCats = { 1 }
                ns.Store.ArchiveActiveParty(2)
                local homeCountBefore = #home.messages
                ns.Store.RecordPartyMessage("Stranger2-Realm", "Stranger2", "ROGUE", "bg callout", "Instance")
                T.assertEqual(#home.messages, homeCountBefore, "Instance message did not pollute Home thread")
                T.assertNotNil(ns.Store.GetActiveParty(2), "created Instance thread for Instance chat")

                _G._lastLeaveCat = nil
                _G.C_PartyInfo = nil
                _G.C_ChatInfo = nil
                _G.C_DamageMeter = nil
            end,
        },
        {
            name = "RecordPartyRollChat parses localized RANDOM_ROLL_RESULT including reordered positional args (#96)",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                local active = ns.Store.SyncActiveParty("Party-ROLL-LOC")
                _G.RANDOM_ROLL_RESULT = "%2$d (%3$d-%4$d) gewuerfelt von %1$s"

                local ok = ns.Store.RecordPartyRollChat("88 (1-100) gewuerfelt von Borin")
                T.assertTrue(ok, "localized reordered /roll parsed")
                T.assertEqual(#active.messages, 1, "roll message recorded")
                T.assertTrue(active.messages[1].m:find("Borin", 1, true) ~= nil, "roller name extracted from %1$s")
                T.assertTrue(active.messages[1].m:find("88", 1, true) ~= nil, "roll value extracted from %2$d")
                T.assertTrue(active.messages[1].m:find("(1-100)", 1, true) ~= nil, "min-max extracted from %3$d-%4$d")

                _G.RANDOM_ROLL_RESULT = nil
            end,
        },
        {
            name = "SyncActiveParty ignores Unknown unit placeholder names and heals stale Unknown entries",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                local rogueGuid = "Player-1001-0000ROG1"
                ns.Store.RecordMessage("ready to pull", "Downstairs Mixxup-Camelot", "Party", "Party", rogueGuid, 101)

                Mock.SetState({ inGroup = true, zoneName = "Stranglethorn Vale" })
                Mock.SetUnit("party1", { name = "Unknown", class = "ROGUE", guid = rogueGuid })
                Mock.SetUnit("party2", { name = "Unknown", class = "MAGE", guid = "Player-1001-0000NEW2" })
                _G.GetPlayerInfoByGUID = function()
                    return nil
                end

                local active = ns.Store.SyncActiveParty("Party-UNKNOWN-GUARD")
                T.assertNotNil(active, "active party created")

                -- Add an unmatched existing member to verify unresolved snapshots do not mark departed
                active.members["Borin-Camelot"] = {
                    key = "Borin-Camelot",
                    name = "Borin",
                    class = "WARRIOR",
                    guid = "Player-1001-0000OLD3",
                }
                ns.Store.SyncActiveParty("Party-UNKNOWN-GUARD")

                local rogue = active.members["Downstairs Mixxup-Camelot"]
                T.assertNotNil(rogue, "known player matched by GUID even when UnitName is Unknown")
                T.assertEqual(rogue.name, "Downstairs Mixxup", "Unknown did not overwrite known display name")
                T.assertEqual(rogue.class, "ROGUE", "class preserved")
                T.assertNil(active.members["Borin-Camelot"].left, "unmatched existing member not marked departed while another unit is unresolved")
                T.assertNil(active.members["Unknown-Camelot"], "unseen stranger with Unknown name not added as bogus member")
                T.assertNil(active.members["Unknown"], "bare Unknown key not added")

                -- Once the unresolved unit's name loads, the unmatched existing member is marked departed
                Mock.SetUnit("party2", { name = "Vex", class = "MAGE", guid = "Player-1001-0000NEW2" })
                ns.Store.SyncActiveParty("Party-UNKNOWN-GUARD")
                T.assertTrue(active.members["Borin-Camelot"].left == true, "unmatched existing member marked departed once roster resolves")
                T.assertNotNil(active.members["Vex-Camelot"], "resolved stranger added to roster")

                -- Pre-existing corrupted member with name = "Unknown" and legacy Unknown-Camelot duplicate
                rogue.name = "Unknown"
                active.members["Unknown-Camelot"] = {
                    key = "Unknown-Camelot",
                    name = "Unknown",
                    class = "ROGUE",
                    guid = rogueGuid,
                }
                ns.Store.CleanupPartyMembers()
                T.assertNotNil(active.members["Downstairs Mixxup-Camelot"], "real key survives GUID dedupe over Unknown-Camelot")
                T.assertEqual(active.members["Downstairs Mixxup-Camelot"].name, "Downstairs Mixxup", "CleanupPartyMembers repaired stale Unknown name")
                T.assertNil(active.members["Unknown-Camelot"], "legacy Unknown-Camelot duplicate removed")
            end,
        },
        {
            name = "ArchiveActiveParty preserves backfilledStats when no local stats were recorded",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerCore()
                ns.Store.Init()

                Mock.SetState({ inGroup = true, zoneName = "Deadmines" })
                local active = ns.Store.SyncActiveParty("Party-BACKFILL-ARCHIVE")
                T.assertNotNil(active, "active party created")

                active.backfilledStats = {
                    updatedAt = 500,
                    durationSeconds = 180,
                    sharedBy = "Borin",
                    metrics = {
                        damage = {
                            durationSeconds = 180,
                            maxAmount = 15000,
                            totalAmount = 15000,
                            sources = {
                                { key = "borin", name = "Borin", totalAmount = 15000 },
                            },
                        },
                    },
                }

                ns.Store.ArchiveActiveParty()
                local archivedList = ns.Store.GetArchivedParties()
                T.assertEqual(#archivedList, 1, "party with only backfilledStats is archived instead of discarded")
                local archived = archivedList[1]
                T.assertNotNil(archived, "archived party exists")
                T.assertFalse(archived.active, "party marked inactive")
                T.assertNotNil(archived.stats, "backfilledStats promoted into archived party.stats")
                T.assertEqual(archived.stats.durationSeconds, 180, "promoted stats retain durationSeconds")
                T.assertEqual(archived.stats.sharedBy, "Borin", "promoted stats retain sharedBy")
                T.assertNil(archived.backfilledStats, "temporary backfilledStats field cleared after promotion")

                -- ResetDamageMeter before archiving prevents stale backfilledStats from being archived
                Mock.Reset()
                local nsActions = Mock.LoadSquawkerActions()
                nsActions.Store.Init()
                Mock.SetState({ inGroup = true, zoneName = "Wailing Caverns" })
                local active2 = nsActions.Store.SyncActiveParty("Party-BACKFILL-RESET")
                active2.backfilledStats = {
                    updatedAt = 600,
                    durationSeconds = 120,
                    sharedBy = "Borin",
                    metrics = {
                        damage = {
                            durationSeconds = 120,
                            maxAmount = 8000,
                            totalAmount = 8000,
                            sources = { { key = "borin", name = "Borin", totalAmount = 8000 } },
                        },
                    },
                }
                nsActions.Actions.ResetDamageMeter(active2.id)
                T.assertNil(active2.backfilledStats, "ResetDamageMeter clears backfilledStats before archive")
                nsActions.Store.ArchiveActiveParty()
                T.assertEqual(#nsActions.Store.GetArchivedParties(), 0, "reset backfilled-only party is discarded on archive")

                -- Archiving a party that has BOTH local stats and backfilledStats clears dead backfilledStats
                Mock.SetState({ inGroup = true, zoneName = "Shadowfang Keep" })
                local active3 = nsActions.Store.SyncActiveParty("Party-BOTH-STATS")
                active3.stats = {
                    updatedAt = 700,
                    durationSeconds = 90,
                    metrics = { damage = { totalAmount = 20000, sources = {} } },
                }
                active3.backfilledStats = {
                    updatedAt = 650,
                    durationSeconds = 60,
                    sharedBy = "Borin",
                    metrics = { damage = { totalAmount = 5000, sources = {} } },
                }
                nsActions.Store.ArchiveActiveParty()
                local archived3 = nsActions.Store.GetArchivedParties()[1]
                T.assertNotNil(archived3, "party with local + backfilled stats archived")
                T.assertEqual(archived3.stats.durationSeconds, 90, "local stats kept over backfilledStats")
                T.assertNil(archived3.backfilledStats, "dead backfilledStats cleared on archive when local stats exist")
            end,
        },
    })
end
