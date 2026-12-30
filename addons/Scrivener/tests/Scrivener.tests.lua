---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

local function loadScrivener()
    Mock.Reset()
    _G.POBCore = nil
    _G.POBUI = nil
    _G.ScrivenerDB = nil
    _G.issecretvalue = nil
    _G.UnitName = function() return "Aldric" end
    _G.GetRealmName = function() return "Camelot" end
    _G.UnitClass = function() return "Paladin", "PALADIN" end
    _G.UnitLevel = function() return 24 end
    _G.UnitXP = function() return 1000 end
    _G.UnitXPMax = function() return 5000 end
    _G.UnitGUID = function(u)
        if u == "player" then return "Player-1-000001" end
        return nil
    end
    _G.UnitClassification = function() return "normal" end
    _G.UnitCreatureType = function() return "Humanoid" end
    _G.IsInInstance = function() return false, "none" end
    _G.IsBagOpen = function() return false end
    _G.WorldMapFrame = {
        shown = false,
        IsShown = function(self) return self.shown end,
    }
    _G.GetTime = function() return 100 end
    _G.UnitHealth = function() return 1000 end
    _G.UnitHealthMax = function() return 1000 end
    _G.UnitIsDeadOrGhost = function() return false end
    _G.IsResting = function() return false end
    _G.InCombatLockdown = function() return false end
    _G.IsMounted = function() return false end
    _G.IsSwimming = function() return false end
    _G.IsFlying = function() return false end
    _G.IsFalling = function() return false end
    _G.UnitOnTaxi = function() return false end
    _G.UnitIsAFK = function() return false end
    _G.GetUnitSpeed = function() return 0 end
    _G.GetMoney = function() return 50000 end
    _G.GetRepairAllCost = function() return 0, false end
    _G.GetRealZoneText = function() return "Elwynn Forest" end
    _G.GetZoneText = function() return "Elwynn Forest" end
    _G.GetPVPLifetimeStats = nil
    _G.GetStatistic = nil
    _G.RequestTimePlayed = nil
    _G.C_QuestLog = nil
    _G.C_Item = {
        GetItemQualityByID = function() return nil end,
    }
    _G.C_Spell = {
        GetSpellName = function(id)
            local map = {
                [8690] = "Hearthstone",
                [635] = "Holy Light",
                [2366] = "Herbalism",
                [1235236] = "Herb Gathering",
                [2575] = "Mining",
                [8613] = "Skinning",
                [13262] = "Disenchant",
                [1804] = "Pick Lock",
                [7620] = "Fishing",
                [433] = "Food",
                [430] = "Drink",
                [439] = "Healing Potion",
                [746] = "First Aid",
                [3275] = "Linen Bandage",
                [2329] = "Elixir of Lion's Strength",
            }
            return map[id]
        end,
        GetSpellTradeSkillLink = function(id)
            if id == 3275 or id == 2329 then
                return "|cffffd000|Henchant:" .. id .. "|h[Recipe]|h|r"
            end
            return nil
        end,
    }
    local pendingTimers = {}
    _G.C_Timer = {
        NewTicker = function(_, fn)
            return { Cancel = function() end, _fn = fn }
        end,
        After = function(_, fn)
            pendingTimers[#pendingTimers + 1] = fn
        end,
    }
    _G.SlashCmdList = {}
    _G.DEFAULT_CHAT_FRAME = {
        messages = {},
        AddMessage = function(self, msg)
            self.messages[#self.messages + 1] = msg
        end,
    }

    local hooks = {}
    _G.hooksecurefunc = function(name, fn)
        hooks[name] = fn
    end
    _G.JumpOrAscendStart = function() end
    _G.DoEmote = function() end
    _G.ReloadUI = function() end
    _G.RepairAllItems = function() end
    _G.TakeTaxiNode = function() end

    -- Load POBCore Safe + Identity first
    local safeChunk = assert(loadfile("libs/POBCore/Safe.lua"))
    safeChunk("Scrivener", {})
    local idChunk = assert(loadfile("libs/POBCore/Identity.lua"))
    idChunk("Scrivener", {})

    local ns = {}
    local files = {
        "addons/Scrivener/src/Catalog.lua",
        "addons/Scrivener/src/Store.lua",
        "addons/Scrivener/src/Deeds.lua",
        "addons/Scrivener/src/Seeder.lua",
        "addons/Scrivener/src/Trails.lua",
        "addons/Scrivener/src/MapOverlay.lua",
        "addons/Scrivener/src/Tracker.lua",
        "addons/Scrivener/src/SettingsUI.lua",
        "addons/Scrivener/src/Commands.lua",
    }
    for i = 1, #files do
        local chunk = assert(loadfile(files[i]))
        chunk("Scrivener", ns)
    end

    -- Minimal UI / MinimapButton stubs for unit testing
    ns.UI = {
        shown = false,
        refreshed = 0,
        Init = function() end,
        Show = function() ns.UI.shown = true end,
        Hide = function() ns.UI.shown = false end,
        Toggle = function() ns.UI.shown = not ns.UI.shown end,
        IsShown = function() return ns.UI.shown end,
        Refresh = function() ns.UI.refreshed = ns.UI.refreshed + 1 end,
        GetFrame = function() return nil end,
    }
    ns.MinimapButton = {
        shown = true,
        Init = function() end,
        Refresh = function() end,
        SetShown = function(v)
            ns.Store.GetSettings().showMinimapButton = v == true
            ns.MinimapButton.shown = v == true
        end,
        IsShown = function() return ns.MinimapButton.shown end,
        ResetPosition = function() end,
    }

    local createdFrames = {}
    local origCreateFrame = _G.CreateFrame
    _G.CreateFrame = function(...)
        local f = origCreateFrame and origCreateFrame(...) or {
            scripts = {},
            RegisterEvent = function() end,
            UnregisterAllEvents = function() end,
            SetScript = function(self, name, fn) self.scripts[name] = fn end,
        }
        if not f.scripts then
            f.scripts = {}
            local origSetScript = f.SetScript
            f.SetScript = function(self, name, fn)
                self.scripts[name] = fn
                if origSetScript then origSetScript(self, name, fn) end
            end
        end
        createdFrames[#createdFrames + 1] = f
        return f
    end

    ns.Store.Init()
    return ns, hooks, createdFrames
end

return function(T)
    T.suite("Scrivener Catalog formatting", {
        {
            name = "formats counts with thousand separators",
            fn = function()
                local ns = loadScrivener()
                T.assertEqual(ns.Catalog.FormatCount(0), "0")
                T.assertEqual(ns.Catalog.FormatCount(42), "42")
                T.assertEqual(ns.Catalog.FormatCount(1234), "1,234")
                T.assertEqual(ns.Catalog.FormatCount(1234567), "1,234,567")
            end,
        },
        {
            name = "formats durations cleanly across scales",
            fn = function()
                local ns = loadScrivener()
                T.assertEqual(ns.Catalog.FormatDuration(0), "0s")
                T.assertEqual(ns.Catalog.FormatDuration(45), "45s")
                T.assertEqual(ns.Catalog.FormatDuration(125), "2m 5s")
                T.assertEqual(ns.Catalog.FormatDuration(3665), "1h 1m")
                T.assertEqual(ns.Catalog.FormatDuration(86400 + 7200 + 180), "1d 2h 3m")
            end,
        },
        {
            name = "formats money in gold, silver, and copper",
            fn = function()
                local ns = loadScrivener()
                T.assertContains(ns.Catalog.FormatMoney(42), "42c")
                T.assertContains(ns.Catalog.FormatMoney(350), "3s")
                local goldStr = ns.Catalog.FormatMoney(123456)
                T.assertContains(goldStr, "12g")
                T.assertContains(goldStr, "34s")
                T.assertContains(goldStr, "56c")
            end,
        },
        {
            name = "formats distance in yards and miles",
            fn = function()
                local ns = loadScrivener()
                T.assertEqual(ns.Catalog.FormatDistance(0), "0 yd")
                T.assertEqual(ns.Catalog.FormatDistance(850), "850 yd")
                T.assertEqual(ns.Catalog.FormatDistance(1760), "1.00 mi")
                T.assertEqual(ns.Catalog.FormatDistance(4400), "2.50 mi")
                T.assertEqual(ns.Catalog.FormatDistance(1760 * 150), "150 mi")
            end,
        },
        {
            name = "sorts top entries descending with deterministic tie-breaking",
            fn = function()
                local ns = loadScrivener()
                local top = ns.Catalog.GetTopEntries({ Stormwind = 300, Elwynn = 300, Westfall = 600, Duskwood = 10 }, 3)
                T.assertEqual(#top, 3)
                T.assertEqual(top[1].key, "Westfall")
                T.assertEqual(top[2].key, "Elwynn")
                T.assertEqual(top[3].key, "Stormwind")
            end,
        },
    })

    T.suite("Scrivener Store scopes", {
        {
            name = "tracks session, character, and account-wide totals independently",
            fn = function()
                local ns = loadScrivener()
                ScrivenerDB.characters["Bryn-Camelot"] = {
                    name = "Bryn",
                    realm = "Camelot",
                    firstSeen = 100,
                    lastSeen = 200,
                    data = {
                        counters = { jumps_total = 100, kills_total = 50 },
                        records = { longest_combat = 90 },
                        zones = { ["Stormwind City"] = 500 },
                        spells = { ["Fireball"] = 20 },
                        emotes = {},
                        levelSplits = {},
                    },
                }

                ns.Store.Increment("jumps_total", 12)
                ns.Store.RecordMax("longest_combat", 45)
                ns.Store.IncrementMap("zones", "Stormwind City", 120)

                T.assertEqual(ns.Store.GetBucketForScope("session").counters.jumps_total, 12)
                T.assertEqual(ns.Store.GetBucketForScope("character").counters.jumps_total, 12)
                T.assertEqual(ns.Store.GetBucketForScope("account").counters.jumps_total, 112)
                T.assertEqual(ns.Store.GetBucketForScope("account").records.longest_combat, 90)
                T.assertEqual(ns.Store.GetBucketForScope("account").zones["Stormwind City"], 620)
                T.assertEqual(ns.Store.GetCharacterCount(), 2)

                ns.Store.ResetSession()
                T.assertNil(ns.Store.GetBucketForScope("session").counters.jumps_total)
                T.assertEqual(ns.Store.GetBucketForScope("character").counters.jumps_total, 12)
            end,
        },
        {
            name = "cleans up ghost GUID-realm and Unknown-Unknown character profiles on Init",
            fn = function()
                local ns = loadScrivener()
                ScrivenerDB.characters["Longbottom-Player69320687951F"] = {
                    name = "Longbottom",
                    realm = "Player-6932-0687951F",
                    firstSeen = 1,
                    lastSeen = 1,
                    data = ns.Store.CreateEmptyBucket(),
                }
                ScrivenerDB.characters["Unknown-Unknown"] = {
                    name = "Unknown",
                    realm = "Unknown",
                    firstSeen = 1,
                    lastSeen = 1,
                    data = ns.Store.CreateEmptyBucket(),
                }
                ns.Store.Init()
                T.assertNil(ScrivenerDB.characters["Longbottom-Player69320687951F"])
                T.assertNil(ScrivenerDB.characters["Unknown-Unknown"])
                T.assertEqual(ns.Store.GetCharacterCount(), 1)
            end,
        },
        {
            name = "migrates legacy dungeon keys in zones and xpByZone into parent region without double-counting",
            fn = function()
                local ns = loadScrivener()
                local profile = ns.Store.GetCharacterProfile()
                profile.data.zones["The Barrens"] = 300
                profile.data.zones["Wailing Caverns"] = 180
                profile.data.xpByZone["The Barrens"] = 1000
                profile.data.xpByZone["Wailing Caverns"] = 500

                ns.Store.Init()
                local data = ns.Store.GetCharacterProfile().data
                T.assertEqual(data.zones["The Barrens"], 480)
                T.assertNil(data.zones["Wailing Caverns"])
                T.assertEqual(data.dungeonTime["Wailing Caverns"], 180)
                T.assertEqual(data.xpByZone["The Barrens"], 1500)
                T.assertNil(data.xpByZone["Wailing Caverns"])
                T.assertEqual(data.dungeonXp["Wailing Caverns"], 500)
            end,
        },
    })

    T.suite("Scrivener Tracker events and hooks", {
        {
            name = "counts real jumps (next-frame takeoff) with resting and combat splits and ignores mid-air spam",
            fn = function()
                local ns, _, frames = loadScrivener()
                local now = 100.0
                _G.GetTime = function() return now end
                ns.Tracker.Init()

                local function stepFrame(dt)
                    now = now + (dt or 0.016)
                    for i = 1, #frames do
                        local fn = frames[i].scripts and frames[i].scripts.OnUpdate
                        if fn then fn(frames[i], dt or 0.016) end
                    end
                end

                -- Press while rooted (IsFalling stays false past 0.25s) -> ignored
                _G.IsFalling = function() return false end
                ns.Tracker.OnJump()
                stepFrame(0.30)

                -- Walked off a ledge (IsFalling becomes true without OnJump) -> ignored
                _G.IsFalling = function() return true end
                stepFrame(0.016)
                ns.Tracker.OnJump() -- spacebar mid-fall -> ignored
                _G.IsFalling = function() return false end
                stepFrame(0.016)

                -- Real jump #1: OnJump fires while IsFalling is still false, then next frame IsFalling becomes true
                _G.IsFalling = function() return false end
                ns.Tracker.OnJump()
                _G.IsFalling = function() return true end
                stepFrame(0.016) -- takeoff confirmed -> counts once
                ns.Tracker.OnJump() -- mid-air spam -> ignored
                ns.Tracker.OnJump()

                -- Land (1 frame) -> unlocks immediately for bunny-hopping
                _G.IsFalling = function() return false end
                stepFrame(0.016)

                -- Real jump #2 while resting (delayed frame hitch >0.25s on first OnUpdate still counts)
                _G.IsResting = function() return true end
                ns.Tracker.OnJump()
                _G.IsFalling = function() return true end
                stepFrame(0.40) -- frame hitch -> still confirmed on first physics observation

                -- Land and bunny-hop immediately BEFORE a grounded OnUpdate runs (jump #3 in combat)
                _G.IsResting = function() return false end
                _G.InCombatLockdown = function() return true end
                _G.IsFalling = function() return false end
                ns.Tracker.OnJump() -- observes grounded state directly, clears prior airborne flags
                _G.IsFalling = function() return true end
                stepFrame(0.016) -- next-frame takeoff confirmed
                _G.IsFalling = function() return false end
                stepFrame(0.016)

                -- Swimming / flying / taxi spacebar -> ignored
                _G.IsSwimming = function() return true end
                _G.IsFalling = function() return true end
                ns.Tracker.OnJump()
                _G.IsSwimming = function() return false end
                _G.IsFlying = function() return true end
                ns.Tracker.OnJump()

                local c = ns.Store.GetBucketForScope("character").counters
                T.assertEqual(c.jumps_total, 3)
                T.assertEqual(c.jumps_city, 1)
                T.assertEqual(c.jumps_combat, 1)
            end,
        },
        {
            name = "tracks combat fights, close calls, longest fight, kills, and deaths",
            fn = function()
                local ns = loadScrivener()
                ns.Tracker.Init()

                ns.Tracker.OnEvent("PLAYER_REGEN_DISABLED")
                ns.Tracker.OnTick(10)
                _G.UnitHealth = function() return 80 end
                _G.UnitHealthMax = function() return 1000 end
                ns.Tracker.OnEvent("UNIT_HEALTH", "player")
                ns.Tracker.OnEvent("PARTY_KILL", "Player-1-000001", "Creature-0-1")
                ns.Tracker.OnEvent("PARTY_KILL", "Player-1-999999", "Creature-0-2")
                ns.Tracker.OnEvent("PLAYER_REGEN_ENABLED")

                ns.Tracker.OnEvent("PLAYER_DEAD")

                local b = ns.Store.GetBucketForScope("character")
                T.assertEqual(b.counters.combats_total, 1)
                T.assertEqual(b.counters.time_combat, 10)
                T.assertEqual(b.records.longest_combat, 10)
                T.assertEqual(b.counters.close_calls, 1)
                T.assertEqual(b.counters.kills_total, 1)
                T.assertEqual(b.counters.deaths_total, 1)
            end,
        },
        {
            name = "tracks spells, hearthstones, emotes, reloads, and flight paths",
            fn = function()
                local ns = loadScrivener()
                ns.Tracker.Init()

                ns.Tracker.OnEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast1", 635)
                ns.Tracker.OnEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast2", 8690)
                ns.Tracker.OnEvent("UNIT_SPELLCAST_SUCCEEDED", "target", "cast3", 635)
                ns.Tracker.OnEmote("dance")
                ns.Tracker.OnReload()
                ns.Tracker.OnTakeTaxi()

                local b = ns.Store.GetBucketForScope("character")
                T.assertEqual(b.counters.spells_cast, 2)
                T.assertEqual(b.counters.hearthstones_used, 1)
                T.assertEqual(b.spells["Holy Light"], 1)
                T.assertEqual(b.spells["Hearthstone"], 1)
                T.assertEqual(b.counters.emotes_used, 1)
                T.assertEqual(b.emotes["DANCE"], 1)
                T.assertEqual(b.counters.reloads, 1)
                T.assertEqual(b.counters.flight_paths_taken, 1)
            end,
        },
        {
            name = "tracks gold earned/spent, repairs, visits, and loot by rarity",
            fn = function()
                local ns = loadScrivener()
                _G.GetMoney = function() return 10000 end
                ns.Tracker.Init()

                _G.GetMoney = function() return 15000 end
                ns.Tracker.OnEvent("PLAYER_MONEY")
                _G.GetMoney = function() return 12000 end
                ns.Tracker.OnEvent("PLAYER_MONEY")

                _G.GetRepairAllCost = function() return 2500, true end
                ns.Tracker.OnRepair()

                ns.Tracker.OnEvent("MERCHANT_SHOW")
                ns.Tracker.OnEvent("AUCTION_HOUSE_SHOW")
                ns.Tracker.OnEvent("MAIL_SHOW")
                ns.Tracker.OnEvent("TRADE_SHOW")

                ns.Tracker.OnEvent("CHAT_MSG_LOOT", "You receive loot: |cff1eff00|Hitem:1234::::::::24:::::|h[Green Sword]|h|rx2.")
                ns.Tracker.OnEvent("CHAT_MSG_LOOT", "You receive loot: |cffa335ee|Hitem:9999::::::::24:::::|h[Epic Helm]|h|r.")
                ns.Tracker.OnEvent("CHAT_MSG_LOOT", "PartyMember receives loot: |cff1eff00|Hitem:1234::::::::24:::::|h[Green Sword]|h|r.")

                local b = ns.Store.GetBucketForScope("character")
                T.assertEqual(b.counters.gold_earned, 5000)
                T.assertEqual(b.counters.gold_spent, 3000)
                T.assertEqual(b.counters.repair_spent, 2500)
                T.assertEqual(b.records.max_repair_bill, 2500)
                T.assertEqual(b.counters.vendor_visits, 1)
                T.assertEqual(b.counters.ah_visits, 1)
                T.assertEqual(b.counters.mail_visits, 1)
                T.assertEqual(b.counters.trades_opened, 1)
                T.assertEqual(b.counters.loot_total, 3)
                T.assertEqual(b.counters.loot_uncommon, 2)
                T.assertEqual(b.counters.loot_epic, 1)
            end,
        },
        {
            name = "tracks quests, distinguishes turn-in from abandon, and records level splits",
            fn = function()
                local ns = loadScrivener()
                ns.Tracker.Init()

                ns.Tracker.OnEvent("QUEST_ACCEPTED")
                ns.Tracker.OnEvent("QUEST_TURNED_IN", 101)
                ns.Tracker.OnEvent("QUEST_REMOVED", 101)
                ns.Tracker.OnEvent("QUEST_REMOVED", 102)

                ns.Tracker.OnTick(60)
                ns.Tracker.OnEvent("PLAYER_LEVEL_UP", 25)

                _G.GetRealZoneText = function() return "Westfall" end
                ns.Tracker.OnEvent("ZONE_CHANGED_NEW_AREA")

                local b = ns.Store.GetBucketForScope("character")
                T.assertEqual(b.counters.quests_accepted, 1)
                T.assertEqual(b.counters.quests_completed, 1)
                T.assertEqual(b.counters.quests_abandoned, 1)
                T.assertEqual(b.counters.levels_gained, 1)
                T.assertEqual(b.levelSplits["Level 24"], 60)
                T.assertEqual(b.counters.zones_entered, 1)
                T.assertEqual(b.zones["Elwynn Forest"], 60)
            end,
        },
        {
            name = "tracks distance traveled on foot, mounted, and swimming (excluding taxi)",
            fn = function()
                local ns = loadScrivener()
                ns.Tracker.Init()

                _G.GetUnitSpeed = function() return 7 end
                ns.Tracker.OnTick(10) -- 70 yd on foot

                _G.IsMounted = function() return true end
                _G.GetUnitSpeed = function() return 14 end
                ns.Tracker.OnTick(5) -- 70 yd mounted

                _G.IsMounted = function() return false end
                _G.IsSwimming = function() return true end
                _G.GetUnitSpeed = function() return 5 end
                ns.Tracker.OnTick(4) -- 20 yd swimming

                _G.IsSwimming = function() return false end
                _G.UnitOnTaxi = function() return true end
                _G.GetUnitSpeed = function() return 30 end
                ns.Tracker.OnTick(10) -- taxi ignored for distance

                local c = ns.Store.GetBucketForScope("character").counters
                T.assertEqual(c.distance_foot, 70)
                T.assertEqual(c.distance_mounted, 70)
                T.assertEqual(c.distance_swimming, 20)
                T.assertEqual(c.distance_total, 160)
            end,
        },
        {
            name = "tracks professions, consumables, bosses, streaks, dungeons, economy extras, and UI habits",
            fn = function()
                local ns = loadScrivener()
                ns.Tracker.Init()

                -- Professions & gathering (both Herbalism 2366 and Herb Gathering 1235236)
                ns.Tracker.OnEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 2366) -- Herbalism
                ns.Tracker.OnEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c1b", 1235236) -- Herb Gathering
                ns.Tracker.OnEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c2", 2575) -- Mining
                ns.Tracker.OnEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c3", 8613) -- Skinning
                ns.Tracker.OnEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c4", 13262) -- Disenchant
                ns.Tracker.OnEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c5", 1804) -- Pick Lock
                ns.Tracker.OnEvent("UNIT_SPELLCAST_CHANNEL_START", "player", "c6", 7620) -- Fishing
                ns.Tracker.OnEvent("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:6291::::::::24:::::|h[Raw Brilliant Smallfish]|h|r.")
                ns.Tracker.OnEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player", "c6", 7620)
                ns.Tracker.OnEvent("CHAT_MSG_LOOT", "You create: |cffffffff|Hitem:2589::::::::24:::::|h[Linen Bandage]|h|rx3.")

                -- Consumables vs crafting recipes (recipes must NOT count as consumables!)
                ns.Tracker.OnEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c7", 433) -- Food
                ns.Tracker.OnEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c8", 430) -- Drink
                ns.Tracker.OnEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c9", 439) -- Healing Potion
                ns.Tracker.OnEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c10", 746) -- First Aid (actual bandage use)
                ns.Tracker.OnEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c11", 3275) -- Linen Bandage recipe -> ignored
                ns.Tracker.OnEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c12", 2329) -- Elixir recipe -> ignored

                -- Bosses, elites, critters, kill streak, resurrection
                ns.Tracker.OnEvent("ENCOUNTER_END", 1, "Edwin VanCleef", 1, 5, 1)
                ns.Tracker.OnEvent("ENCOUNTER_END", 1, "Edwin VanCleef", 1, 5, 0) -- wipe ignored
                _G.UnitGUID = function(u) return u == "player" and "Player-1-000001" or "Creature-0-ELITE" end
                _G.UnitClassification = function() return "elite" end
                ns.Tracker.OnEvent("PARTY_KILL", "Player-1-000001", "Creature-0-ELITE")
                _G.UnitGUID = function(u) return u == "player" and "Player-1-000001" or "Creature-0-CRIT" end
                _G.UnitClassification = function() return "normal" end
                _G.UnitCreatureType = function() return "Critter" end
                ns.Tracker.OnEvent("PARTY_KILL", "Player-1-000001", "Creature-0-CRIT")
                ns.Tracker.OnEvent("PLAYER_DEAD")
                ns.Tracker.OnEvent("PLAYER_UNGHOST")

                -- Dungeons & exploration
                _G.IsInInstance = function() return true, "party" end
                _G.GetRealZoneText = function() return "The Deadmines" end
                ns.Tracker.OnEvent("PLAYER_ENTERING_WORLD")
                ns.Tracker.OnEvent("ZONE_CHANGED_NEW_AREA") -- same instance -> no double count
                ns.Tracker.OnEvent("CHAT_MSG_SYSTEM", "Discovered Moonbrook: 85 experience gained.")

                -- Economy & UI habits
                _G.GetMoney = function() return 250000 end
                ns.Tracker.OnEvent("PLAYER_MONEY")
                ns.Tracker.OnEvent("MERCHANT_SHOW")
                ns.Tracker.OnVendorItem()
                ns.Tracker.OnEvent("MERCHANT_CLOSED")
                ns.Tracker.OnVendorItem() -- ignored outside merchant
                ns.Tracker.OnEvent("AUCTION_HOUSE_AUCTION_CREATED", 1)
                ns.Tracker.OnEvent("PLAYER_EQUIPMENT_CHANGED", 1, true)
                ns.Tracker.OnEvent("SCREENSHOT_SUCCEEDED")

                -- Bags & Map open/close transitions: only hidden -> shown counts
                _G.IsBagOpen = function(i) return i == 0 end
                ns.Tracker.OnOpenBags() -- hidden -> shown (counts)
                _G.IsBagOpen = function() return false end
                ns.Tracker.OnOpenBags() -- shown -> hidden (ignored)

                _G.WorldMapFrame.shown = true
                ns.Tracker.OnOpenMap() -- shown (counts)
                _G.WorldMapFrame.shown = false
                ns.Tracker.OnOpenMap() -- closed (ignored)

                local b = ns.Store.GetBucketForScope("character")
                local c = b.counters
                T.assertEqual(c.herbs_gathered, 2)
                T.assertEqual(c.ore_mined, 1)
                T.assertEqual(c.beasts_skinned, 1)
                T.assertEqual(c.items_disenchanted, 1)
                T.assertEqual(c.locks_picked, 1)
                T.assertEqual(c.fishing_casts, 1)
                T.assertEqual(c.fish_caught, 1)
                T.assertEqual(c.items_crafted, 3)
                T.assertEqual(c.food_eaten, 1)
                T.assertEqual(c.drinks_drunk, 1)
                T.assertEqual(c.potions_used, 1)
                T.assertEqual(c.bandages_used, 1)
                T.assertEqual(c.bosses_defeated, 1)
                T.assertEqual(c.elites_killed, 1)
                T.assertEqual(c.critters_killed, 1)
                T.assertEqual(b.records.longest_kill_streak, 2)
                T.assertEqual(c.resurrections, 1)
                T.assertEqual(c.dungeons_entered, 1)
                T.assertEqual(b.dungeons["The Deadmines"], 1)
                T.assertEqual(c.areas_discovered, 1)
                T.assertEqual(b.records.peak_gold, 250000)
                T.assertEqual(c.items_vendored, 1)
                T.assertEqual(c.auctions_posted, 1)
                T.assertEqual(c.gear_equipped, 1)
                T.assertEqual(c.screenshots_taken, 1)
                T.assertEqual(c.bags_opened, 1)
                T.assertEqual(c.map_opened, 1)
            end,
        },
        {
            name = "persists kill streak and level time across reloads, tracks live PvP HKs, and separates initial login from reload",
            fn = function()
                local ns = loadScrivener()
                local hks = 10
                _G.GetPVPLifetimeStats = function() return hks, 2 end
                ns.Tracker.Init()

                -- Initial login counts once; reload does not increment logins
                ns.Tracker.OnEvent("PLAYER_ENTERING_WORLD", true, false)
                ns.Tracker.OnEvent("PLAYER_ENTERING_WORLD", false, true)
                T.assertEqual(ns.Store.GetBucketForScope("character").counters.logins, 1)

                -- Live PvP HK updates both session and character
                hks = 13
                ns.Tracker.OnEvent("PLAYER_PVP_KILLS_CHANGED", "player")
                T.assertEqual(ns.Store.GetBucketForScope("session").counters.pvp_honorable_kills, 3)
                T.assertEqual(ns.Store.GetBucketForScope("character").counters.pvp_honorable_kills, 13)

                -- Kill streak + seeded level time persist across reload without inflating session
                ns.Seeder.OnTimePlayed(5000, 1200)
                ns.Tracker.OnTick(60)
                ns.Tracker.OnEvent("PARTY_KILL", "Player-1-000001", "Creature-0-1")
                ns.Tracker.OnEvent("PARTY_KILL", "Player-1-000001", "Creature-0-2")

                -- Simulate reload
                ns.Tracker.Shutdown()
                ns.Store.ResetSession()
                ns.Tracker.Init()
                ns.Tracker.OnEvent("PARTY_KILL", "Player-1-000001", "Creature-0-3")
                ns.Tracker.OnTick(30)
                ns.Tracker.OnEvent("PLAYER_LEVEL_UP", 25)

                local charB = ns.Store.GetBucketForScope("character")
                local sessB = ns.Store.GetBucketForScope("session")
                T.assertEqual(charB.records.longest_kill_streak, 3)
                T.assertEqual(sessB.records.longest_kill_streak, 1)
                T.assertEqual(charB.levelSplits["Level 24"], 1290)
                T.assertEqual(sessB.levelSplits["Level 24"], 30)
            end,
        },
        {
            name = "tracks XP gained, level-up XP rollover, quest XP, XP by zone, and dungeon time",
            fn = function()
                local ns = loadScrivener()
                local xp, xpMax, lvl = 4500, 5000, 24
                _G.UnitXP = function() return xp end
                _G.UnitXPMax = function() return xpMax end
                _G.UnitLevel = function() return lvl end
                _G.GetRealZoneText = function() return "The Barrens" end
                ns.Tracker.Init()

                -- Spend 60s in The Barrens overworld + earn 900 XP
                ns.Tracker.OnTick(60)
                xp = 4800
                ns.Tracker.OnEvent("PLAYER_XP_UPDATE", "player")

                -- Level-up rollover (+600 total: 200 to finish 24 + 400 into 25)
                lvl = 25
                xpMax = 6000
                xp = 400
                ns.Tracker.OnEvent("QUEST_TURNED_IN", 200, 600, 0)
                ns.Tracker.OnEvent("PLAYER_XP_UPDATE", "player")

                -- Enter Wailing Caverns (parent region: The Barrens) and spend 120s + earn 1,000 XP inside
                _G.IsInInstance = function() return true, "party" end
                _G.GetRealZoneText = function() return "Wailing Caverns" end
                ns.Tracker.OnEvent("PLAYER_ENTERING_WORLD", false, false)
                ns.Tracker.OnTick(120)
                xp = 1400
                ns.Tracker.OnEvent("PLAYER_XP_UPDATE", "player")

                local b = ns.Store.GetBucketForScope("character")
                T.assertEqual(b.counters.xp_earned, 1900)
                T.assertEqual(b.counters.xp_quests, 600)
                -- Barrens regional totals include both overworld + Wailing Caverns
                T.assertEqual(b.zones["The Barrens"], 180)
                T.assertNil(b.zones["Wailing Caverns"])
                T.assertEqual(b.xpByZone["The Barrens"], 1900)
                T.assertNil(b.xpByZone["Wailing Caverns"])
                -- Wailing Caverns tracked individually in dungeon breakdown
                T.assertEqual(b.counters.dungeons_entered, 1)
                T.assertEqual(b.counters.time_dungeons, 120)
                T.assertEqual(b.dungeons["Wailing Caverns"], 1)
                T.assertEqual(b.dungeonTime["Wailing Caverns"], 120)
                T.assertEqual(b.dungeonXp["Wailing Caverns"], 1000)

                -- Multi-level jump (Level 25 -> 27 in one XP update: 4600 to finish 25 + 7000 for 26 + 500 into 27 = 12100)
                lvl = 26
                xpMax = 7000
                ns.Tracker.OnEvent("PLAYER_LEVEL_UP", 26)
                lvl = 27
                xpMax = 8000
                ns.Tracker.OnEvent("PLAYER_LEVEL_UP", 27)
                xp = 500
                ns.Tracker.OnEvent("PLAYER_XP_UPDATE", "player")
                T.assertEqual(b.counters.xp_earned, 1900 + 12100)
                T.assertEqual(b.dungeonXp["Wailing Caverns"], 1000 + 12100)
                T.assertEqual(b.xpByZone["The Barrens"], 1900 + 12100)
            end,
        },
        {
            name = "ignores 12.0 secret values without throwing errors",
            fn = function()
                local ns = loadScrivener()
                local secretSentinel = {}
                _G.issecretvalue = function(v) return v == secretSentinel end
                _G.UnitHealth = function() return secretSentinel end
                _G.UnitHealthMax = function() return secretSentinel end
                ns.Tracker.Init()

                ns.Tracker.OnEvent("UNIT_HEALTH", secretSentinel)
                ns.Tracker.OnEvent("PARTY_KILL", secretSentinel, "Creature-0-1")
                ns.Tracker.OnEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c", secretSentinel)
                ns.Tracker.OnEvent("CHAT_MSG_LOOT", secretSentinel)
                ns.Tracker.OnEmote(secretSentinel)
                T.assertTrue(true)
            end,
        },
    })

    T.suite("Scrivener Seeder", {
        {
            name = "seeds lifetime stats from WoW without polluting session or lowering existing values",
            fn = function()
                local ns = loadScrivener()
                local playedRequested = 0
                _G.C_QuestLog = {
                    GetAllCompletedQuestIDs = function() return { 1, 2, 3, 4, 5 } end,
                }
                _G.GetPVPLifetimeStats = function() return 42, 4 end
                _G.GetStatistic = function(id)
                    if id == 60 then return "19" end
                    if id == 1197 then return "1,234" end
                    if id == 328 then return "12|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t 34|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t 56|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t" end
                    return "--"
                end
                _G.RequestTimePlayed = function() playedRequested = playedRequested + 1 end

                ns.Store.Increment("deaths_total", 25) -- already higher than WoW's 19
                local seeded = ns.Seeder.SeedFromWoW(false)
                T.assertTrue(seeded >= 4)
                T.assertEqual(playedRequested, 1)

                ns.Tracker.OnEvent("TIME_PLAYED_MSG", 36000, 1200)

                local charC = ns.Store.GetBucketForScope("character").counters
                local sessC = ns.Store.GetBucketForScope("session").counters
                T.assertEqual(charC.quests_completed, 5)
                T.assertEqual(charC.pvp_honorable_kills, 42)
                T.assertEqual(charC.kills_total, 1234)
                T.assertEqual(charC.gold_earned, 123456)
                T.assertEqual(charC.deaths_total, 25) -- preserved higher value
                T.assertEqual(charC.time_tracked, 36000)
                T.assertNil(sessC.quests_completed) -- session untouched
                T.assertNil(sessC.kills_total)

                -- Running again without force is a no-op
                T.assertEqual(ns.Seeder.SeedFromWoW(false), 0)
            end,
        },
        {
            name = "records and retrieves Chronicle entries across session, character, and account scopes",
            fn = function()
                local ns = loadScrivener()
                ScrivenerDB.characters["Bryn-Camelot"] = {
                    name = "Bryn",
                    realm = "Camelot",
                    classFile = "MAGE",
                    level = 40,
                    firstSeen = 100,
                    lastSeen = 200,
                    chronicle = {
                        { ts = 500, kind = "boss", text = "Defeated Baron Rivendare in Stratholme" },
                    },
                    data = ns.Store.CreateEmptyBucket(),
                }

                ns.Store.AddChronicleEntry("note", "A first", "Wailing Caverns")
                ns.Store.AddChronicleEntry("note", "Z second", "Wailing Caverns")
                local sess = ns.Store.GetChronicleForScope("session")
                local char = ns.Store.GetChronicleForScope("character")
                local acct = ns.Store.GetChronicleForScope("account")
                T.assertEqual(#sess, 2)
                T.assertEqual(#char, 2)
                T.assertEqual(#acct, 3)
                -- Same-second entries preserve newest-first order in both Character and Account scopes
                T.assertEqual(char[1].text, "Z second")
                T.assertEqual(char[2].text, "A first")
                T.assertEqual(acct[1].text, "Z second")
                T.assertEqual(acct[2].text, "A first")

                ns.Store.ResetSession()
                T.assertEqual(#ns.Store.GetChronicleForScope("session"), 0)
                T.assertEqual(#ns.Store.GetChronicleForScope("character"), 2)
            end,
        },
        {
            name = "auto-records Chronicle entries on level-up, boss kill, rare+ loot, death, close call, and dungeon entry",
            fn = function()
                local ns = loadScrivener()
                ns.Tracker.Init()

                ns.Tracker.OnEvent("ENCOUNTER_END", 1, "Edwin VanCleef", 1, 5, 1)
                ns.Tracker.OnEvent("CHAT_MSG_LOOT", "You receive loot: |cffa335ee|Hitem:9999::::::::24:::::|h[Epic Helm]|h|r.")
                ns.Tracker.OnEvent("CHAT_MSG_LOOT", "You receive loot: |cff1eff00|Hitem:1234::::::::24:::::|h[Green Sword]|h|r.")
                ns.Tracker.OnEvent("PLAYER_LEVEL_UP", 25)
                ns.Tracker.OnEvent("PLAYER_DEAD")

                local entries = ns.Store.GetChronicleForScope("character")
                -- boss, epic loot (not green), level-up, death (Challenger now requires 5 bosses)
                T.assertEqual(#entries, 4)
                T.assertEqual(entries[1].kind, "death")
                T.assertEqual(entries[2].kind, "level")
                T.assertEqual(entries[3].kind, "loot")
                T.assertEqual(entries[4].kind, "boss")
            end,
        },
        {
            name = "handles /scriv note command with leading whitespace and mixed case",
            fn = function()
                local ns = loadScrivener()
                ns.Commands.Handle("   NOTE   Met a friendly Tauren in Thunder Bluff  ")
                local entries = ns.Store.GetChronicleForScope("character")
                T.assertEqual(#entries, 1)
                T.assertEqual(entries[1].kind, "note")
                T.assertEqual(entries[1].text, "Met a friendly Tauren in Thunder Bluff")
            end,
        },
    })

    T.suite("Scrivener Deeds & Milestones", {
        {
            name = "silently unlocks seeded deeds without chronicle spam and unlocks live deeds with chronicle entry",
            fn = function()
                local ns = loadScrivener()
                local toasts = {}
                ns.Deeds.ShowToast = function(line, tier, scope)
                    toasts[#toasts + 1] = { line = line.id, tier = tier.id, scope = scope }
                end

                -- Seed 300 jumps silently (unlocks Bronze Grasshopper at 250 on both character & account, 0 toasts, 0 chronicle entries)
                ns.Store.SeedCounter("jumps_total", 300)
                local silentUnlocked = ns.Deeds.Evaluate({ silent = true })
                T.assertEqual(#silentUnlocked, 2) -- character + account
                T.assertEqual(#toasts, 0)
                T.assertEqual(#ns.Store.GetChronicleForScope("character"), 0)

                -- Live jumps push past 2,500 -> Silver Cloudhopper unlocks with toast + Chronicle entry
                ns.Store.Increment("jumps_total", 2200)
                local liveUnlocked = ns.Deeds.Evaluate()
                T.assertEqual(#liveUnlocked, 2) -- character + account
                T.assertEqual(#toasts, 2)
                local chron = ns.Store.GetChronicleForScope("character")
                T.assertEqual(#chron, 1)
                T.assertEqual(chron[1].kind, "deed")
                T.assertContains(chron[1].text, "Cloudhopper")

                -- Re-evaluating does not duplicate unlocks or toasts
                local repeatUnlocked = ns.Deeds.Evaluate()
                T.assertEqual(#repeatUnlocked, 0)
                T.assertEqual(#toasts, 2)
            end,
        },
        {
            name = "computes deed progress, account-wide unlocks, and /scriv toasts toggle",
            fn = function()
                local ns = loadScrivener()
                ns.Deeds.ShowToast = function() end

                ScrivenerDB.characters["Alt-Camelot"] = {
                    name = "Alt",
                    realm = "Camelot",
                    firstSeen = 10,
                    lastSeen = 20,
                    deeds = {},
                    chronicle = {},
                    data = {
                        counters = { jumps_total = 150 },
                        records = {},
                        zones = {},
                        xpByZone = {},
                        dungeons = {},
                        dungeonTime = {},
                        dungeonXp = {},
                        spells = {},
                        emotes = {},
                        levelSplits = {},
                    },
                }

                ns.Store.Increment("jumps_total", 125)
                ns.Deeds.Evaluate()

                -- Character has 125/250 (0 unlocked, 0.5 progress); Account has 275/250 (Bronze unlocked + Chronicle entry!)
                local charList, charUnlocked, total = ns.Deeds.GetProgressList("character")
                local acctList, acctUnlocked = ns.Deeds.GetProgressList("account")
                T.assertEqual(total, ns.Deeds.GetTotalDeedCount())
                T.assertEqual(charUnlocked, 0)
                T.assertEqual(acctUnlocked, 1)
                T.assertEqual(charList[1].progressRatio, 0.5)
                T.assertEqual(acctList[1].highestTier.title, "Grasshopper")
                T.assertEqual(acctList[1].nextTier.title, "Cloudhopper")
                local chron = ns.Store.GetChronicleForScope("character")
                T.assertEqual(#chron, 1)
                T.assertContains(chron[1].text, "Account Deed")

                -- /scriv toasts toggles showDeedToasts
                T.assertTrue(ns.Store.GetSettings().showDeedToasts)
                ns.Commands.Handle("toasts")
                T.assertFalse(ns.Store.GetSettings().showDeedToasts)
                ns.Commands.Handle("toasts")
                T.assertTrue(ns.Store.GetSettings().showDeedToasts)
            end,
        },
    })

    T.suite("Scrivener Commands", {
        {
            name = "handles toggle, summary, reset, minimap, and help",
            fn = function()
                local ns = loadScrivener()
                ns.Store.Increment("jumps_total", 7)

                ns.Commands.Handle("")
                T.assertTrue(ns.UI.IsShown())
                ns.Commands.Handle("hide")
                T.assertFalse(ns.UI.IsShown())

                ns.Commands.Handle("summary")
                T.assertTrue(#_G.DEFAULT_CHAT_FRAME.messages >= 1)

                ns.Commands.Handle("reset")
                T.assertNil(ns.Store.GetBucketForScope("session").counters.jumps_total)

                ns.Commands.Handle("minimap")
                T.assertFalse(ns.MinimapButton.IsShown())
            end,
        },
    })

    T.suite("Scrivener Trails & Map Overlay", {
        {
            name = "encodes undirected desire edges symmetrically and round-trips",
            fn = function()
                local ns = loadScrivener()
                local k1 = ns.Trails.EncodeEdge(12, 34, 13, 35)
                local k2 = ns.Trails.EncodeEdge(13, 35, 12, 34)
                T.assertEqual(k1, k2)

                local x1, y1, x2, y2 = ns.Trails.DecodeEdge(k1)
                T.assertTrue(math.abs(x1 - (12 / 120)) < 0.0001)
                T.assertTrue(math.abs(y1 - (34 / 120)) < 0.0001)
                T.assertTrue(math.abs(x2 - (13 / 120)) < 0.0001)
                T.assertTrue(math.abs(y2 - (35 / 120)) < 0.0001)
            end,
        },
        {
            name = "records session polylines, travel modes, desire paths, and breaks on teleports or taxis",
            fn = function()
                local ns = loadScrivener()
                ns.Trails.Init()

                local curMap, curX, curY = 1429, 0.40, 0.50
                _G.C_Map = {
                    GetBestMapForUnit = function() return curMap end,
                    GetPlayerMapPosition = function()
                        if not curX then return nil end
                        return { GetXY = function() return curX, curY end }
                    end,
                }

                -- First sample starts segment 1
                T.assertTrue(ns.Trails.Sample(100))
                -- Tiny movement below threshold is ignored
                curX, curY = 0.401, 0.501
                T.assertFalse(ns.Trails.Sample(101))

                -- Walk a meaningful step on foot -> adds point + desire edge
                _G.GetUnitSpeed = function() return 7 end
                curX, curY = 0.42, 0.50
                T.assertTrue(ns.Trails.Sample(102))

                -- Mount up and move -> tagged mounted
                _G.IsMounted = function() return true end
                _G.GetUnitSpeed = function() return 11.2 end
                curX, curY = 0.44, 0.50
                T.assertTrue(ns.Trails.Sample(103))

                -- Walk back over the exact same grid step -> increments desire edge count instead of duplicating
                curX, curY = 0.42, 0.50
                T.assertTrue(ns.Trails.Sample(104))

                local segs = ns.Trails.GetSessionSegments(1429)
                T.assertEqual(#segs, 1)
                T.assertEqual(#segs[1], 4)
                T.assertEqual(segs[1][2].mode, "foot")
                T.assertEqual(segs[1][3].mode, "mounted")

                local edges, maxCount = ns.Trails.GetDesireEdges(1429, "character")
                -- 0.40 (gx=48) -> 0.42 (gx=50) -> 0.44 (gx=53) -> 0.42 (gx=50) rasterizes to 5 unit edges (48..53),
                -- with the 3 return edges (50..53) each incremented to count 2.
                T.assertEqual(#edges, 5)
                T.assertEqual(maxCount, 2)

                -- Large jump (hearthstone/teleport) breaks into a new segment without adding a desire edge
                curX, curY = 0.75, 0.75
                T.assertTrue(ns.Trails.Sample(105))
                T.assertEqual(#ns.Trails.GetSessionSegments(1429), 2)
                local edgesAfterTeleport = ns.Trails.GetDesireEdges(1429, "character")
                T.assertEqual(#edgesAfterTeleport, 5)

                -- Flight path records into separate transit layer (flightTrails) without polluting ground roads
                _G.IsMounted = function() return false end
                _G.UnitOnTaxi = function() return true end
                curX, curY = 0.77, 0.77
                T.assertTrue(ns.Trails.Sample(106))
                curX, curY = 0.79, 0.79
                T.assertTrue(ns.Trails.Sample(107))
                T.assertEqual(#ns.Trails.GetDesireEdges(1429, "character"), 5)
                local transitEdges = ns.Trails.GetTransitEdges(1429, "character")
                T.assertTrue(#transitEdges >= 2)

                -- Disabling transit hides/skips taxi sampling
                ns.Store.GetSettings().includeTaxiTrails = false
                curX, curY = 0.81, 0.81
                T.assertFalse(ns.Trails.Sample(108))
                _G.UnitOnTaxi = function() return false end

                -- In-zone boat/zeppelin detection: moving steadily on map while GetUnitSpeed == 0,
                -- even if the player stays mounted on deck!
                _G.IsMounted = function() return true end
                _G.GetUnitSpeed = function() return 0 end
                curX, curY = 0.20, 0.20
                T.assertTrue(ns.Trails.Sample(110))
                curX, curY = 0.23, 0.20
                T.assertTrue(ns.Trails.Sample(111))
                local allSegs = ns.Trails.GetSessionSegments(1429)
                local lastSeg = allSegs[#allSegs]
                T.assertEqual(lastSeg[#lastSeg].mode, "transport")
                -- Ground desire paths were NOT polluted by the mounted boat ride
                T.assertEqual(#ns.Trails.GetDesireEdges(1429, "character"), 5)

                -- ResetSession clears session polylines but preserves saved desire & transit paths
                ns.Store.ResetSession()
                T.assertEqual(#ns.Trails.GetSessionSegments(1429), 0)
                local edgesAfterReset = ns.Trails.GetDesireEdges(1429, "character")
                T.assertEqual(#edgesAfterReset, 5)
            end,
        },
        {
            name = "rasterizes desire edges identically regardless of travel speed and tracks global session sequence",
            fn = function()
                local ns = loadScrivener()
                ns.Trails.Init()
                _G.GetUnitSpeed = function() return 7 end

                local curMap, curX, curY = 1429, 48 / 120, 60 / 120
                _G.C_Map = {
                    GetBestMapForUnit = function() return curMap end,
                    GetPlayerMapPosition = function()
                        return { GetXY = function() return curX, curY end }
                    end,
                }

                -- Pass 1 (on foot): step 1 cell at a time 48 -> 49 -> 50 -> 51 -> 52
                local t = 100
                for gx = 48, 52 do
                    curX = gx / 120
                    t = t + 1
                    ns.Trails.Sample(t)
                end

                -- Break and repeat Pass 2 (mounted): step 2 cells at a time 48 -> 50 -> 52
                ns.Trails.BreakSegment()
                _G.IsMounted = function() return true end
                for gx = 48, 52, 2 do
                    curX = gx / 120
                    t = t + 1
                    ns.Trails.Sample(t)
                end

                local edges, maxCount = ns.Trails.GetDesireEdges(1429, "character")
                T.assertEqual(#edges, 4)
                T.assertEqual(maxCount, 2)
                for i = 1, #edges do
                    T.assertEqual(edges[i].count, 2)
                end

                -- Session points carry strictly increasing global sequence numbers across zones
                curMap, curX = 1436, 0.50
                ns.Trails.Sample(t + 2)
                local segs1429 = ns.Trails.GetSessionSegments(1429)
                local segs1436 = ns.Trails.GetSessionSegments(1436)
                local last1429Seq = segs1429[#segs1429][#segs1429[#segs1429]].seq
                local first1436Seq = segs1436[1][1].seq
                T.assertTrue(first1436Seq > last1429Seq)
            end,
        },
        {
            name = "detects cross-continent boat and zeppelin voyages and renders Azeroth world map arcs",
            fn = function()
                local ns = loadScrivener()
                ns.Trails.Init()

                local curMap, curX, curY = 1437, 0.05, 0.63 -- Menethil Harbor (Wetlands)
                _G.C_Map = {
                    GetBestMapForUnit = function() return curMap end,
                    GetPlayerMapPosition = function()
                        return { GetXY = function() return curX, curY end }
                    end,
                }
                T.assertTrue(ns.Trails.Sample(100))

                -- Cross ocean to Theramore (Dustwallow Marsh)
                curMap, curX, curY = 1445, 0.71, 0.56
                local boatRoute = ns.Trails.OnWorldTransition(130)
                T.assertNotNil(boatRoute)
                T.assertEqual(boatRoute.id, "menethil_theramore")
                T.assertEqual(boatRoute.kind, "boat")

                -- Cross by zeppelin: Orgrimmar (Durotar) -> Undercity (Tirisfal Glades)
                curMap, curX, curY = 1411, 0.51, 0.14
                T.assertTrue(ns.Trails.Sample(200))
                curMap, curX, curY = 1420, 0.61, 0.59
                local zepRoute = ns.Trails.OnWorldTransition(235)
                T.assertNotNil(zepRoute)
                T.assertEqual(zepRoute.id, "org_undercity")
                T.assertEqual(zepRoute.kind, "zeppelin")

                local voyages, maxV = ns.Trails.GetVoyages("character")
                T.assertEqual(#voyages, 2)
                T.assertEqual(maxV, 1)

                local sessVoyages = ns.Trails.GetVoyages("session")
                T.assertEqual(#sessVoyages, 2)

                -- Non-dock teleport does NOT record a voyage
                curMap, curX, curY = 1429, 0.42, 0.65
                T.assertNil(ns.Trails.OnWorldTransition(250))

                -- Hearthing from Booty Bay to a Ratchet bind point is suppressed and does NOT record a boat voyage
                curMap, curX, curY = 1434, 0.26, 0.73 -- Booty Bay
                T.assertTrue(ns.Trails.Sample(300))
                ns.Tracker.OnEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 8690) -- Hearthstone
                curMap, curX, curY = 1413, 0.63, 0.38 -- Ratchet
                T.assertNil(ns.Trails.OnWorldTransition(305))
                T.assertEqual(#ns.Trails.GetVoyages("character"), 2)
            end,
        },
        {
            name = "merges desire paths account-wide across alts and handles nil/secret positions safely",
            fn = function()
                local ns = loadScrivener()
                ns.Trails.Init()

                local edgeA = ns.Trails.EncodeEdge(10, 10, 11, 10)
                local edgeB = ns.Trails.EncodeEdge(20, 20, 21, 20)
                local profile = ns.Store.GetCharacterProfile()
                profile.trails[1429] = { [edgeA] = 3 }

                ScrivenerDB.characters["Alt-Camelot"] = {
                    name = "Alt",
                    realm = "Camelot",
                    classFile = "MAGE",
                    firstSeen = 1,
                    lastSeen = 2,
                    trails = {
                        [1429] = { [edgeA] = 4, [edgeB] = 2 },
                        [1436] = { [edgeB] = 5 },
                    },
                    data = ns.Store.CreateEmptyBucket(),
                }

                local acctEdges, acctMax = ns.Trails.GetDesireEdges(1429, "account")
                T.assertEqual(#acctEdges, 2)
                T.assertEqual(acctMax, 7)

                -- Dominant class attribution: Alt (MAGE) walked edgeA 4x vs Aldric (PALADIN) 3x -> MAGE
                local classByCount = {}
                for i = 1, #acctEdges do
                    classByCount[acctEdges[i].count] = acctEdges[i].classFile
                end
                T.assertEqual(classByCount[7], "MAGE")
                T.assertEqual(classByCount[2], "MAGE")

                -- Zone contributors preserve distinct charKey/realm even for same-name, same-class alts
                ScrivenerDB.characters["Aldric-Avalon"] = {
                    name = "Aldric",
                    realm = "Avalon",
                    classFile = "PALADIN",
                    firstSeen = 1,
                    lastSeen = 2,
                    trails = { [1429] = { [edgeB] = 1 } },
                    data = ns.Store.CreateEmptyBucket(),
                }
                local contributors = ns.Trails.GetZoneContributors(1429)
                T.assertEqual(#contributors, 3)
                T.assertEqual(contributors[1].name, "Alt")
                T.assertEqual(contributors[1].key, "Alt-Camelot")
                T.assertEqual(contributors[1].classFile, "MAGE")
                T.assertEqual(contributors[1].edges, 2)
                T.assertEqual(contributors[2].key, "Aldric-Avalon")
                T.assertEqual(contributors[2].realm, "Avalon")
                T.assertEqual(contributors[3].key, "Aldric-Camelot")
                T.assertEqual(contributors[3].realm, "Camelot")

                local acctMaps = ns.Trails.GetAllDesireMapIDs("account")
                T.assertEqual(#acctMaps, 2)

                -- Nil position (inside dungeon) or secret value does not error
                _G.issecretvalue = function(v) return v == "SECRET" end
                _G.C_Map = {
                    GetBestMapForUnit = function() return "SECRET" end,
                    GetPlayerMapPosition = function() return nil end,
                }
                T.assertFalse(ns.Trails.Sample(200))
            end,
        },
        {
            name = "renders zone and continent map lines and handles /scriv trails commands",
            fn = function()
                local ns = loadScrivener()
                ns.Trails.Init()

                local createdLines = {}
                local canvas = {
                    GetWidth = function() return 1000 end,
                    GetHeight = function() return 600 end,
                    GetFrameLevel = function() return 10 end,
                }
                local origCreateFrame = _G.CreateFrame
                _G.CreateFrame = function(frameType, name, parent)
                    local f = origCreateFrame(frameType, name, parent)
                    f.CreateLine = function(_, _, layer)
                        local line = {
                            layer = layer,
                            shown = false,
                            thickness = 1,
                            SetThickness = function(self, t) self.thickness = t end,
                            SetColorTexture = function(self, r, g, b, a) self.color = { r, g, b, a } end,
                            SetStartPoint = function(self, _, _, x, y) self.x1, self.y1 = x, y end,
                            SetEndPoint = function(self, _, _, x, y) self.x2, self.y2 = x, y end,
                            Show = function(self) self.shown = true end,
                            Hide = function(self) self.shown = false end,
                        }
                        createdLines[#createdLines + 1] = line
                        return line
                    end
                    return f
                end

                local viewedMapID = 1429
                local viewedMapType = 3
                _G.C_Map = {
                    GetMapInfo = function(id) return { mapID = id, mapType = viewedMapType, name = "Elwynn Forest" } end,
                    GetMapRectOnMap = function(childID, parentID)
                        if childID == 1429 and parentID == 1415 then
                            return 0.4, 0.5, 0.6, 0.7
                        end
                        return nil
                    end,
                    GetBestMapForUnit = function() return 1429 end,
                    GetPlayerMapPosition = function() return nil end,
                }
                _G.WorldMapFrame = {
                    shown = true,
                    IsShown = function(self) return self.shown end,
                    GetMapID = function() return viewedMapID end,
                    GetCanvas = function() return canvas end,
                    GetFrameLevel = function() return 10 end,
                    ScrollContainer = { GetCanvasScale = function() return 1 end },
                    AddDataProvider = function(self, p) self._provider = p end,
                }

                local edgeA = ns.Trails.EncodeEdge(12, 24, 14, 24)
                ns.Store.GetCharacterProfile().trails[1429] = { [edgeA] = 5 }

                ns.MapOverlay.Init()
                ns.MapOverlay.Refresh()

                local shownCount = 0
                for i = 1, #createdLines do
                    if createdLines[i].shown then shownCount = shownCount + 1 end
                end
                T.assertEqual(shownCount, 1)

                -- Continent projection (Eastern Kingdoms = 1415, mapType = 2)
                viewedMapID = 1415
                viewedMapType = 2
                ns.MapOverlay.Refresh()
                shownCount = 0
                for i = 1, #createdLines do
                    if createdLines[i].shown then shownCount = shownCount + 1 end
                end
                T.assertEqual(shownCount, 1)

                -- /scriv trails commands
                ns.Commands.Handle("trails off")
                T.assertFalse(ns.MapOverlay.IsEnabled())
                shownCount = 0
                for i = 1, #createdLines do
                    if createdLines[i].shown then shownCount = shownCount + 1 end
                end
                T.assertEqual(shownCount, 0)

                ns.Commands.Handle("trails account")
                T.assertTrue(ns.MapOverlay.IsEnabled())
                T.assertEqual(ns.Store.GetSettings().mapTrailScope, "account")

                ns.Commands.Handle("trails class")
                T.assertEqual(ns.Store.GetSettings().mapTrailColorMode, "class")
                -- Class color mode applies Paladin pink (r > b > g) to Aldric's edge
                local renderedLine = createdLines[1]
                T.assertTrue(renderedLine.color[1] > 0.90)
                T.assertTrue(renderedLine.color[3] > renderedLine.color[2])

                ns.Commands.Handle("trails heat")
                T.assertEqual(ns.Store.GetSettings().mapTrailColorMode, "heat")

                ns.Commands.Handle("trails transit")
                T.assertFalse(ns.Store.GetSettings().showTransitTrails)
                T.assertFalse(ns.Store.GetSettings().includeTaxiTrails)
                ns.Commands.Handle("trails transit")
                T.assertTrue(ns.Store.GetSettings().showTransitTrails)

                -- Azeroth World Map (mapType = 1) renders dashed arcs for recorded voyages
                ns.Store.GetCharacterProfile().voyages["menethil_theramore"] = 3
                viewedMapID = 947
                viewedMapType = 1
                ns.MapOverlay.Refresh()
                shownCount = 0
                for i = 1, #createdLines do
                    if createdLines[i].shown then shownCount = shownCount + 1 end
                end
                T.assertTrue(shownCount >= 5)

                ns.Commands.Handle("trails clear character")
                local remaining = ns.Trails.GetDesireEdges(1429, "character")
                T.assertEqual(#remaining, 0)
                T.assertEqual(#ns.Trails.GetVoyages("character"), 0)
            end,
        },
        {
            name = "fades session trails from older to newer and draws sparse directional chevrons",
            fn = function()
                local ns = loadScrivener()
                ns.Trails.Init()
                _G.GetUnitSpeed = function() return 7 end

                local createdLines = {}
                local canvas = {
                    GetWidth = function() return 1000 end,
                    GetHeight = function() return 600 end,
                    GetFrameLevel = function() return 10 end,
                }
                local origCreateFrame = _G.CreateFrame
                _G.CreateFrame = function(frameType, name, parent)
                    local f = origCreateFrame(frameType, name, parent)
                    f.CreateLine = function(_, _, layer)
                        local line = {
                            layer = layer,
                            shown = false,
                            thickness = 1,
                            SetThickness = function(self, t) self.thickness = t end,
                            SetColorTexture = function(self, r, g, b, a) self.color = { r, g, b, a } end,
                            SetStartPoint = function(self, _, _, x, y) self.x1, self.y1 = x, y end,
                            SetEndPoint = function(self, _, _, x, y) self.x2, self.y2 = x, y end,
                            Show = function(self) self.shown = true end,
                            Hide = function(self) self.shown = false end,
                        }
                        createdLines[#createdLines + 1] = line
                        return line
                    end
                    return f
                end

                local curX, curY = 0.20, 0.50
                _G.C_Map = {
                    GetMapInfo = function(id) return { mapID = id, mapType = 3, name = "Elwynn Forest" } end,
                    GetBestMapForUnit = function() return 1429 end,
                    GetPlayerMapPosition = function()
                        return { GetXY = function() return curX, curY end }
                    end,
                }
                _G.WorldMapFrame = {
                    shown = true,
                    IsShown = function(self) return self.shown end,
                    GetMapID = function() return 1429 end,
                    GetCanvas = function() return canvas end,
                    GetFrameLevel = function() return 10 end,
                    ScrollContainer = { GetCanvasScale = function() return 1 end },
                    AddDataProvider = function(self, p) self._provider = p end,
                }

                ns.Store.GetSettings().mapTrailScope = "session"
                ns.MapOverlay.Init()

                -- Record 6 points spanning 0.20 -> 0.40 (200px wide -> 5 segments + multiple chevrons)
                for step = 0, 5 do
                    curX = 0.20 + step * 0.04
                    ns.Trails.Sample(100 + step * 2)
                end
                ns.MapOverlay.Refresh()

                -- Separate the 5 horizontal session lines from diagonal chevron wings (since Sample triggers Refresh)
                local sessionLines = {}
                local chevronLines = {}
                for i = 1, #createdLines do
                    local ln = createdLines[i]
                    if ln.layer == "ARTWORK" and ln.shown then
                        if math.abs(ln.y1 - ln.y2) < 0.01 then
                            sessionLines[#sessionLines + 1] = ln
                        else
                            chevronLines[#chevronLines + 1] = ln
                        end
                    end
                end
                table.sort(sessionLines, function(a, b) return a.x1 < b.x1 end)
                T.assertEqual(#sessionLines, 5)
                T.assertTrue(#chevronLines >= 4)
                -- First segment (oldest, leftmost) is dimmer and thinner than the 5th segment (newest, rightmost)
                local oldestSeg = sessionLines[1]
                local newestSeg = sessionLines[5]
                T.assertTrue(newestSeg.color[4] > oldestSeg.color[4])
                T.assertTrue(newestSeg.thickness > oldestSeg.thickness)

                -- Toggling trails off hides both session segments and chevron wings
                ns.MapOverlay.SetEnabled(false)
                local anyShown = false
                for i = 1, #createdLines do
                    if createdLines[i].shown then anyShown = true end
                end
                T.assertFalse(anyShown)
            end,
        },
        {
            name = "filters desire paths by time window (all/30d/7d/today) and prunes expired paths via falloff",
            fn = function()
                local ns = loadScrivener()
                ns.Trails.Init()

                local today = 20800
                ns.Store.Now = function() return today * 86400 + 3600 end

                local eToday = ns.Trails.EncodeEdge(10, 10, 11, 10)
                local e5d = ns.Trails.EncodeEdge(11, 10, 12, 10)
                local e20d = ns.Trails.EncodeEdge(12, 10, 13, 10)
                local e45d = ns.Trails.EncodeEdge(13, 10, 14, 10)
                local eLegacy = ns.Trails.EncodeEdge(14, 10, 15, 10)

                ns.Store.GetCharacterProfile().trails[1429] = {
                    [eToday] = { 3, today },
                    [e5d] = { 2, today - 5 },
                    [e20d] = { 4, today - 20 },
                    [e45d] = { 1, today - 45 },
                    [eLegacy] = 5, -- legacy numeric format (lastDay = 0)
                }

                ns.Commands.Handle("trails all")
                T.assertEqual(#ns.Trails.GetDesireEdges(1429, "character"), 5)

                ns.Commands.Handle("trails 30d")
                T.assertEqual(#ns.Trails.GetDesireEdges(1429, "character"), 3)

                ns.Commands.Handle("trails 7d")
                T.assertEqual(#ns.Trails.GetDesireEdges(1429, "character"), 2)

                ns.Commands.Handle("trails today")
                T.assertEqual(#ns.Trails.GetDesireEdges(1429, "character"), 1)

                local eAltOld = ns.Trails.EncodeEdge(15, 10, 16, 10)
                ScrivenerDB.characters["Alt-Camelot"] = {
                    name = "Alt",
                    realm = "Camelot",
                    classFile = "MAGE",
                    firstSeen = 1,
                    lastSeen = 2,
                    trails = { [1429] = { [eAltOld] = { 2, today - 40 } } },
                    data = ns.Store.CreateEmptyBucket(),
                }

                -- Setting falloff 30 prunes expired edges across BOTH the current character and alts
                ns.Commands.Handle("trails falloff 30")
                T.assertEqual(ns.Store.GetSettings().mapTrailFalloffDays, 30)
                ns.Commands.Handle("trails all")
                T.assertEqual(#ns.Trails.GetDesireEdges(1429, "character"), 4)
                T.assertEqual(#ns.Trails.GetDesireEdges(1429, "account"), 4)

                ns.Commands.Handle("trails falloff off")
                T.assertEqual(ns.Store.GetSettings().mapTrailFalloffDays, 0)
            end,
        },
        {
            name = "preserves session stats, chronicle, streaks, and map trails across /reload but resets on fresh login",
            fn = function()
                local ns = loadScrivener()
                ns.Trails.Init()
                _G.GetUnitSpeed = function() return 7 end

                local curX = 0.30
                _G.C_Map = {
                    GetBestMapForUnit = function() return 1429 end,
                    GetPlayerMapPosition = function()
                        return { GetXY = function() return curX, 0.50 end }
                    end,
                }

                ns.Store.Increment("jumps_total", 14)
                ns.Store.AddChronicleEntry("note", "Before reload", "Elwynn Forest")
                ns.Tracker.OnEvent("PARTY_KILL", "Player-1-000001", "Creature-0-1")
                ns.Trails.Sample(100)
                curX = 0.33
                ns.Trails.Sample(102)

                -- Enter a dungeon before reloading -> reloading inside the same dungeon does NOT double-count it
                _G.IsInInstance = function() return true, "party" end
                _G.GetRealZoneText = function() return "The Deadmines" end
                ns.Tracker.OnEvent("ZONE_CHANGED_NEW_AREA")
                T.assertEqual(ns.Store.GetBucketForScope("session").counters.dungeons_entered, 1)

                -- Trigger /reload + PLAYER_LOGOUT
                ns.Tracker.OnReload()
                ns.Tracker.OnEvent("PLAYER_LOGOUT")
                local savedDB = _G.ScrivenerDB

                -- Simulate fresh Lua state after /reload (keeping SavedVariables & staying in The Deadmines)
                local ns2 = loadScrivener()
                _G.IsInInstance = function() return true, "party" end
                _G.GetRealZoneText = function() return "The Deadmines" end
                _G.ScrivenerDB = savedDB
                ns2.Store.Init()
                ns2.Trails.Init()
                ns2.Tracker.Shutdown()
                ns2.Tracker.Init()
                ns2.Tracker.OnEvent("PLAYER_ENTERING_WORLD", false, true)

                T.assertEqual(ns2.Store.GetBucketForScope("session").counters.jumps_total, 14)
                T.assertEqual(ns2.Store.GetBucketForScope("session").counters.reloads, 1)
                T.assertEqual(ns2.Store.GetBucketForScope("session").counters.dungeons_entered, 1)
                T.assertEqual(#ns2.Store.GetChronicleForScope("session"), 2)
                T.assertEqual(ns2.Tracker.ExportSessionState().killStreak, 1)
                T.assertEqual(ns2.Tracker.ExportSessionState().lastInstance, "The Deadmines")
                T.assertEqual(#ns2.Trails.GetSessionSegments(1429), 1)
                T.assertEqual(#ns2.Trails.GetSessionSegments(1429)[1], 2)

                -- Simulate normal logout + real fresh login -> session starts clean
                ns2.Tracker.OnEvent("PLAYER_LOGOUT")
                local savedDB2 = _G.ScrivenerDB
                local ns3 = loadScrivener()
                _G.ScrivenerDB = savedDB2
                ns3.Store.Init()
                ns3.Trails.Init()
                ns3.Tracker.Shutdown()
                ns3.Tracker.Init()
                ns3.Tracker.OnEvent("PLAYER_ENTERING_WORLD", true, false)

                T.assertNil(ns3.Store.GetBucketForScope("session").counters.jumps_total)
                T.assertEqual(#ns3.Store.GetChronicleForScope("session"), 0)
                T.assertEqual(#ns3.Trails.GetSessionSegments(1429), 0)
                T.assertNil(ns3.Store.GetCharacterProfile().lastSession)
            end,
        },
        {
            name = "keeps session trail continuous on same-map subzone changes and avoids full rebuilds during map zoom",
            fn = function()
                local ns = loadScrivener()
                ns.Trails.Init()
                _G.GetUnitSpeed = function() return 7 end

                local curX = 0.30
                _G.C_Map = {
                    GetMapInfo = function(id) return { mapID = id, mapType = 3, name = "Elwynn Forest" } end,
                    GetBestMapForUnit = function() return 1429 end,
                    GetPlayerMapPosition = function()
                        return { GetXY = function() return curX, 0.50 end }
                    end,
                }

                local createdLines = {}
                local canvas = {
                    GetWidth = function() return 1000 end,
                    GetHeight = function() return 600 end,
                    GetFrameLevel = function() return 10 end,
                }
                local origCreateFrame = _G.CreateFrame
                _G.CreateFrame = function(frameType, name, parent)
                    local f = origCreateFrame(frameType, name, parent)
                    f.CreateLine = function(_, _, layer)
                        local line = {
                            layer = layer,
                            shown = false,
                            thickness = 1,
                            SetThickness = function(self, t) self.thickness = t end,
                            SetColorTexture = function(self, r, g, b, a) self.color = { r, g, b, a } end,
                            SetStartPoint = function(self, _, _, x, y) self.x1, self.y1 = x, y end,
                            SetEndPoint = function(self, _, _, x, y) self.x2, self.y2 = x, y end,
                            Show = function(self) self.shown = true end,
                            Hide = function(self) self.shown = false end,
                        }
                        createdLines[#createdLines + 1] = line
                        return line
                    end
                    return f
                end

                local scale = 1
                local afterQueue = {}
                _G.C_Timer = {
                    NewTicker = function(_, fn) return { Cancel = function() end, _fn = fn } end,
                    After = function(_, fn) afterQueue[#afterQueue + 1] = fn end,
                }
                ---@type any
                local provider = nil
                _G.WorldMapFrame = {
                    shown = true,
                    IsShown = function(self) return self.shown end,
                    GetMapID = function() return 1429 end,
                    GetCanvas = function() return canvas end,
                    GetFrameLevel = function() return 10 end,
                    ScrollContainer = { GetCanvasScale = function() return scale end },
                    AddDataProvider = function(_, p) provider = p end,
                }

                ns.MapOverlay.Init()

                ns.Trails.Sample(100)
                curX = 0.32
                ns.Trails.Sample(102)
                -- Crossing into a subzone on the SAME uiMapID should NOT break the session segment
                _G.GetRealZoneText = function() return "Goldshire" end
                ns.Tracker.OnEvent("ZONE_CHANGED_NEW_AREA")
                curX = 0.34
                ns.Trails.Sample(104)

                local segs = ns.Trails.GetSessionSegments(1429)
                T.assertEqual(#segs, 1)
                T.assertEqual(#segs[1], 3)

                ns.MapOverlay.Refresh()

                local desireCalls = 0
                local origGetDesire = ns.Trails.GetDesireEdges
                ns.Trails.GetDesireEdges = function(m, s)
                    desireCalls = desireCalls + 1
                    return origGetDesire(m, s)
                end

                -- Zooming in (scale 1 -> 2) rescales line thicknesses AND chevron wing lengths in place without re-querying Trails
                local prevThick = createdLines[1].thickness
                ---@type any
                local chevronWing = nil
                for i = 1, #createdLines do
                    local ln = createdLines[i]
                    if ln.layer == "ARTWORK" and ln.shown and math.abs(ln.y1 - ln.y2) >= 0.01 then
                        chevronWing = ln
                        break
                    end
                end
                T.assertNotNil(chevronWing)
                local prevWingLen = math.sqrt((chevronWing.x2 - chevronWing.x1) ^ 2 + (chevronWing.y2 - chevronWing.y1) ^ 2)

                scale = 2
                provider:OnCanvasScaleChanged()
                T.assertEqual(desireCalls, 0)
                T.assertTrue(createdLines[1].thickness < prevThick)
                local newWingLen = math.sqrt((chevronWing.x2 - chevronWing.x1) ^ 2 + (chevronWing.y2 - chevronWing.y1) ^ 2)
                T.assertTrue(newWingLen < prevWingLen)

                -- Zone transition burst: OnMapChanged hides old lines immediately & coalesces into 1 deferred refresh,
                -- even if a synchronous Refresh() occurs before the queued timer fires.
                afterQueue = {}
                provider:OnMapChanged()
                ns.MapOverlay.Refresh()
                provider:OnCanvasSizeChanged()
                provider:RefreshAllData()
                T.assertEqual(#afterQueue, 1)
                afterQueue[1]()
                T.assertTrue(createdLines[1].shown)
            end,
        },
        {
            name = "records fast city flight paths using world yards and bridges adjacent zones on continent maps",
            fn = function()
                local ns = loadScrivener()
                ns.Trails.Init()

                -- Undercity (1458, small 400x400 city) -> Tirisfal Glades (1420, 3000x2000 zone) on Eastern Kingdoms (1415)
                local curMap, curX, curY = 1458, 0.60, 0.50
                local createdLines = {}
                local canvas = {
                    GetWidth = function() return 1000 end,
                    GetHeight = function() return 600 end,
                    GetFrameLevel = function() return 10 end,
                }
                local origCreateFrame = _G.CreateFrame
                _G.CreateFrame = function(frameType, name, parent)
                    local f = origCreateFrame(frameType, name, parent)
                    f.CreateLine = function(_, _, layer)
                        local line = {
                            layer = layer,
                            shown = false,
                            thickness = 1,
                            SetThickness = function(self, t) self.thickness = t end,
                            SetColorTexture = function(self, r, g, b, a) self.color = { r, g, b, a } end,
                            SetStartPoint = function(self, _, _, x, y) self.x1, self.y1 = x, y end,
                            SetEndPoint = function(self, _, _, x, y) self.x2, self.y2 = x, y end,
                            Show = function(self) self.shown = true end,
                            Hide = function(self) self.shown = false end,
                        }
                        createdLines[#createdLines + 1] = line
                        return line
                    end
                    return f
                end

                _G.UnitOnTaxi = function() return true end
                _G.C_Map = {
                    GetBestMapForUnit = function() return curMap end,
                    GetPlayerMapPosition = function()
                        return { GetXY = function() return curX, curY end }
                    end,
                    GetMapWorldSize = function(id)
                        if id == 1458 then return 400, 400 end
                        if id == 1420 then return 3000, 2000 end
                        return 0, 0
                    end,
                    GetMapInfo = function(id)
                        return { mapID = id, mapType = (id == 1415) and 2 or 3, name = "Map " .. tostring(id) }
                    end,
                    GetMapRectOnMap = function(childID, parentID)
                        if parentID ~= 1415 then return nil end
                        if childID == 1458 then return 0.50, 0.52, 0.30, 0.32 end
                        if childID == 1420 then return 0.44, 0.58, 0.24, 0.38 end
                        return nil
                    end,
                }
                _G.WorldMapFrame = {
                    shown = true,
                    IsShown = function(self) return self.shown end,
                    GetMapID = function() return 1415 end,
                    GetCanvas = function() return canvas end,
                    GetFrameLevel = function() return 10 end,
                    ScrollContainer = { GetCanvasScale = function() return 1 end },
                    AddDataProvider = function() end,
                }

                ns.Store.GetSettings().mapTrailScope = "session"
                ns.MapOverlay.Init()

                -- Flying 120 yds over 3s inside 400yd Undercity = 0.30 normalized units (36 grid cells > fallback 28 cap)
                -- still stays continuous AND records all rasterized flightTrails edges!
                T.assertTrue(ns.Trails.Sample(100))
                curX = 0.30
                T.assertTrue(ns.Trails.Sample(103))

                local ucSegs = ns.Trails.GetSessionSegments(1458)
                T.assertEqual(#ucSegs, 1)
                T.assertEqual(#ucSegs[1], 2)
                T.assertTrue(#ns.Trails.GetTransitEdges(1458, "character") >= 30)

                -- Cross border into Tirisfal Glades 1s later with only 1 point so far -> bridges cleanly
                curMap, curX, curY = 1420, 0.45, 0.52
                T.assertTrue(ns.Trails.Sample(104))

                ns.MapOverlay.Refresh()
                local countSessionLines = function()
                    local n = 0
                    for i = 1, #createdLines do
                        local ln = createdLines[i]
                        if ln.layer == "ARTWORK" and ln.shown and math.abs(ln.y1 - ln.y2) < 20 then
                            n = n + 1
                        end
                    end
                    return n
                end
                local linesWithBridge = countSessionLines()
                T.assertTrue(linesWithBridge >= 2)

                -- Explicit BreakSegment (e.g. hearth / unavailable coords) back into Undercity must NOT bridge!
                ns.Trails.BreakSegment()
                curMap, curX, curY = 1458, 0.35, 0.50
                T.assertTrue(ns.Trails.Sample(105))
                ns.MapOverlay.Refresh()
                T.assertEqual(countSessionLines(), linesWithBridge)
            end,
        },
        {
            name = "projects overlapping neighbor zones onto Zone maps and clips lines cleanly to canvas bounds",
            fn = function()
                local ns = loadScrivener()
                ns.Trails.Init()

                local curMap, curX, curY = 1420, 0.50, 0.85 -- Tirisfal Glades
                local createdLines = {}
                local canvas = {
                    GetWidth = function() return 1000 end,
                    GetHeight = function() return 600 end,
                    GetFrameLevel = function() return 10 end,
                }
                local origCreateFrame = _G.CreateFrame
                _G.CreateFrame = function(frameType, name, parent)
                    local f = origCreateFrame(frameType, name, parent)
                    f.CreateLine = function(_, _, layer)
                        local line = {
                            layer = layer,
                            shown = false,
                            thickness = 1,
                            SetThickness = function(self, t) self.thickness = t end,
                            SetColorTexture = function(self, r, g, b, a) self.color = { r, g, b, a } end,
                            SetStartPoint = function(self, _, _, x, y) self.x1, self.y1 = x, y end,
                            SetEndPoint = function(self, _, _, x, y) self.x2, self.y2 = x, y end,
                            Show = function(self) self.shown = true end,
                            Hide = function(self) self.shown = false end,
                        }
                        createdLines[#createdLines + 1] = line
                        return line
                    end
                    return f
                end

                _G.UnitOnTaxi = function() return true end
                _G.C_Map = {
                    GetBestMapForUnit = function() return curMap end,
                    GetPlayerMapPosition = function()
                        return { GetXY = function() return curX, curY end }
                    end,
                    GetMapWorldSize = function() return 3000, 2000 end,
                    GetMapInfo = function(id)
                        if id == 1415 then
                            return { mapID = 1415, mapType = 2, name = "Eastern Kingdoms" }
                        end
                        return { mapID = id, mapType = 3, parentMapID = 1415, name = "Zone " .. tostring(id) }
                    end,
                    GetMapRectOnMap = function(childID, parentID)
                        if parentID ~= 1415 then return nil end
                        -- Tirisfal (1420) overlaps the top of Silverpine (1421); Elwynn (1429) is far south
                        if childID == 1420 then return 0.44, 0.58, 0.24, 0.38 end
                        if childID == 1421 then return 0.42, 0.56, 0.34, 0.48 end
                        if childID == 1429 then return 0.46, 0.58, 0.70, 0.82 end
                        return nil
                    end,
                }
                _G.WorldMapFrame = {
                    shown = true,
                    IsShown = function(self) return self.shown end,
                    GetMapID = function() return 1421 end, -- Viewing Silverpine Forest Zone map!
                    GetCanvas = function() return canvas end,
                    GetFrameLevel = function() return 10 end,
                    ScrollContainer = { GetCanvasScale = function() return 1 end },
                    AddDataProvider = function() end,
                }

                ns.Store.GetSettings().mapTrailScope = "session"
                ns.MapOverlay.Init()

                -- Record a continuous flight in Tirisfal that crosses slightly above Silverpine's top edge (y=0.34 -> 1420 y=0.714)
                -- and back inside (each step <= 180 yd, well within 220 yd taxi limit), then crosses into Silverpine!
                curY = 0.78 -- inside Silverpine top overlap
                T.assertTrue(ns.Trails.Sample(100))
                curY = 0.69 -- 180 yd north -> above Silverpine's top edge (0.34), so clipped cleanly at y = 0!
                T.assertTrue(ns.Trails.Sample(101))
                curY = 0.78 -- 180 yd south -> back inside Silverpine top overlap (also clipped at y = 0!)
                T.assertTrue(ns.Trails.Sample(102))
                -- Cross into Silverpine Forest (1421)
                curMap, curX, curY = 1421, 0.52, 0.22
                T.assertTrue(ns.Trails.Sample(103))

                -- Also add a far-away Elwynn point that should NOT appear on Silverpine
                ns.Trails.BreakSegment()
                curMap, curX, curY = 1429, 0.50, 0.50
                T.assertTrue(ns.Trails.Sample(110))
                curX = 0.55
                T.assertTrue(ns.Trails.Sample(111))

                ns.MapOverlay.Refresh()

                local visibleArtwork = 0
                local clippedTopCount = 0
                for i = 1, #createdLines do
                    local ln = createdLines[i]
                    if ln.layer == "ARTWORK" and ln.shown then
                        visibleArtwork = visibleArtwork + 1
                        -- Every rendered line endpoint (including chevron wings) must be clipped inside [0, 1000] x [-600, 0]
                        T.assertTrue(ln.x1 >= -0.01 and ln.x1 <= 1000.01)
                        T.assertTrue(ln.x2 >= -0.01 and ln.x2 <= 1000.01)
                        T.assertTrue(ln.y1 <= 0.01 and ln.y1 >= -600.01)
                        T.assertTrue(ln.y2 <= 0.01 and ln.y2 >= -600.01)
                        if math.abs(ln.y1) < 0.01 or math.abs(ln.y2) < 0.01 then
                            clippedTopCount = clippedTopCount + 1
                        end
                    end
                end
                -- Both clipped Tirisfal border segments hit y = 0, plus cross-zone bridge into Silverpine
                T.assertTrue(clippedTopCount >= 2)
                T.assertTrue(visibleArtwork >= 3)
            end,
        },
        {
            name = "supports custom map route colors, SettingsUI registration, ColorPickerFrame, and ResetSettings",
            fn = function()
                local ns = loadScrivener()
                ns.Trails.Init()

                local registeredCatName = nil
                local openedCatID = nil
                _G.Settings = {
                    RegisterCanvasLayoutCategory = function(_, name)
                        registeredCatName = name
                        return { GetID = function() return 77 end }
                    end,
                    RegisterAddOnCategory = function() end,
                    OpenToCategory = function(id) openedCatID = id end,
                }

                ---@type any
                local pickerInfo = nil
                local pickerRGB = { 0.1, 0.9, 0.2 }
                _G.ColorPickerFrame = {
                    SetupColorPickerAndShow = function(_, info) pickerInfo = info end,
                    GetColorRGB = function() return pickerRGB[1], pickerRGB[2], pickerRGB[3] end,
                }

                ns.SettingsUI.Init()
                T.assertEqual(registeredCatName, "Scrivener")
                ns.Commands.Handle("options")
                T.assertEqual(openedCatID, 77)

                -- Clicking the Swimming swatch opens ColorPickerFrame; swatchFunc saves, cancelFunc rolls back
                local panel = ns.SettingsUI.GetPanel()
                T.assertNotNil(panel)
                local swimBtn = panel.colorSwatches.swim
                T.assertNotNil(swimBtn)
                local defR, defG, defB = ns.MapOverlay.GetRouteColor("swim")

                swimBtn:GetScript("OnClick")(swimBtn)
                T.assertNotNil(pickerInfo)
                pickerInfo.swatchFunc()
                local r1, g1, b1 = ns.MapOverlay.GetRouteColor("swim")
                T.assertTrue(math.abs(r1 - 0.1) < 0.001)
                T.assertTrue(math.abs(g1 - 0.9) < 0.001)
                T.assertTrue(math.abs(b1 - 0.2) < 0.001)

                -- Cancel restores original color
                pickerInfo.cancelFunc()
                local r2, g2, b2 = ns.MapOverlay.GetRouteColor("swim")
                T.assertTrue(math.abs(r2 - defR) < 0.001)
                T.assertTrue(math.abs(g2 - defG) < 0.001)
                T.assertTrue(math.abs(b2 - defB) < 0.001)

                -- Custom color persists and ResetSettings clears all customizations back to defaults
                ns.MapOverlay.SetRouteColor("taxi", 0.9, 0.2, 0.8)
                local tr, tg, tb = ns.MapOverlay.GetRouteColor("taxi")
                T.assertTrue(math.abs(tr - 0.9) < 0.001 and math.abs(tg - 0.2) < 0.001 and math.abs(tb - 0.8) < 0.001)

                -- Cycling falloffBtn does NOT prune mid-cycle; pruning only applies on panel OnHide for the final value
                local today = 20800
                ns.Store.Now = function() return today * 86400 + 3600 end
                local e20 = ns.Trails.EncodeEdge(10, 10, 11, 10)
                local e120 = ns.Trails.EncodeEdge(11, 10, 12, 10)
                ns.Store.GetCharacterProfile().trails[1429] = {
                    [e20] = { 2, today - 20 },
                    [e120] = { 1, today - 120 },
                }
                local falloffBtn = panel.falloffBtn
                -- Cycle Off -> 90d -> 30d -> 7d -> Off -> 90d; neither edge is pruned while clicking!
                for _ = 1, 5 do
                    falloffBtn:GetScript("OnClick")(falloffBtn)
                end
                T.assertEqual(ns.Store.GetSettings().mapTrailFalloffDays, 90)
                T.assertEqual(#ns.Trails.GetDesireEdges(1429, "character"), 2)
                -- Closing the panel applies the final 90d retention: 120d pruned, 20d kept!
                panel:GetScript("OnHide")(panel)
                T.assertEqual(#ns.Trails.GetDesireEdges(1429, "character"), 1)

                ns.Store.ResetSettings()
                local dr, dg, db = ns.MapOverlay.GetRouteColor("taxi")
                T.assertTrue(math.abs(dr - ns.MapOverlay.DEFAULT_COLORS.taxi[1]) < 0.001)
                T.assertTrue(math.abs(dg - ns.MapOverlay.DEFAULT_COLORS.taxi[2]) < 0.001)
                T.assertTrue(math.abs(db - ns.MapOverlay.DEFAULT_COLORS.taxi[3]) < 0.001)
            end,
        },
    })
end
