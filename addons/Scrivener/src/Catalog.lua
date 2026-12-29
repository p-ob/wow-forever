---@type string, ScrivenerNS
local _, ns = ...

---@type ScrivenerCatalogModule
---@diagnostic disable-next-line: missing-fields
local Catalog = {}
ns.Catalog = Catalog

Catalog.CATEGORIES = {
    { id = "highlights", label = "Highlights" },
    { id = "deeds", label = "Deeds" },
    { id = "chronicle", label = "Chronicle" },
    { id = "roster", label = "Roster" },
    { id = "movement", label = "Movement" },
    { id = "combat", label = "Combat" },
    { id = "economy", label = "Economy" },
    { id = "world", label = "World" },
}

Catalog.ROSTER_METRICS = {
    "time_tracked",
    "jumps_total",
    "distance_total",
    "kills_total",
    "deaths_total",
    "longest_kill_streak",
    "xp_earned",
    "quests_completed",
    "gold_earned",
    "peak_gold",
    "dungeons_entered",
    "bosses_defeated",
}

-- Verified Hearthstone spell IDs from WoW: Forever SpellName DB2.
Catalog.HEARTHSTONE_SPELLS = {
    [8690] = true,
    [1303762] = true,
    [1315212] = true,
}

-- Maps Classic / WoW: Forever dungeon and raid instance names to their parent overworld zone
-- so regional zone totals include time and XP earned inside that region's dungeons.
Catalog.DUNGEON_PARENT_ZONE = {
    ["Ragefire Chasm"] = "Orgrimmar",
    ["The Deadmines"] = "Westfall",
    ["Deadmines"] = "Westfall",
    ["Wailing Caverns"] = "The Barrens",
    ["Shadowfang Keep"] = "Silverpine Forest",
    ["The Stockade"] = "Stormwind City",
    ["Stormwind Stockade"] = "Stormwind City",
    ["Blackfathom Deeps"] = "Ashenvale",
    ["Gnomeregan"] = "Dun Morogh",
    ["Razorfen Kraul"] = "The Barrens",
    ["Scarlet Monastery"] = "Tirisfal Glades",
    ["Razorfen Downs"] = "The Barrens",
    ["Uldaman"] = "Badlands",
    ["Zul'Farrak"] = "Tanaris",
    ["Maraudon"] = "Desolace",
    ["The Temple of Atal'Hakkar"] = "Swamp of Sorrows",
    ["Sunken Temple"] = "Swamp of Sorrows",
    ["Blackrock Depths"] = "Burning Steppes",
    ["Blackrock Spire"] = "Burning Steppes",
    ["Lower Blackrock Spire"] = "Burning Steppes",
    ["Upper Blackrock Spire"] = "Burning Steppes",
    ["Dire Maul"] = "Feralas",
    ["Scholomance"] = "Western Plaguelands",
    ["Stratholme"] = "Eastern Plaguelands",
    ["Molten Core"] = "Burning Steppes",
    ["Onyxia's Lair"] = "Dustwallow Marsh",
    ["Blackwing Lair"] = "Burning Steppes",
    ["Zul'Gurub"] = "Stranglethorn Vale",
    ["Ruins of Ahn'Qiraj"] = "Silithus",
    ["Temple of Ahn'Qiraj"] = "Silithus",
    ["Ahn'Qiraj"] = "Silithus",
    ["Naxxramas"] = "Eastern Plaguelands",
}

---@param zoneName string
---@return string
function Catalog.GetRegionZone(zoneName)
    return Catalog.DUNGEON_PARENT_ZONE[zoneName] or zoneName
end

---@type ScrivenerStatDef[]
Catalog.STATS = {
    -- Movement & Habits
    { key = "jumps_total", label = "Total Jumps", category = "movement", group = "Movement", format = "count", description = "Every time you leaped into the air." },
    { key = "jumps_city", label = "Jumps While Resting", category = "movement", group = "Movement", format = "count", description = "Jumps made in cities and inns." },
    { key = "jumps_combat", label = "Jumps in Combat", category = "movement", group = "Movement", format = "count", description = "Jumps made while fighting." },
    { key = "distance_total", label = "Distance Traveled", category = "movement", group = "Distance", format = "distance", description = "Total distance covered on foot, mounted, and swimming." },
    { key = "distance_foot", label = "Distance on Foot", category = "movement", group = "Distance", format = "distance", description = "Distance walked or run on your own two feet." },
    { key = "distance_mounted", label = "Distance Mounted", category = "movement", group = "Distance", format = "distance", description = "Distance covered on a mount." },
    { key = "distance_swimming", label = "Distance Swum", category = "movement", group = "Distance", format = "distance", description = "Distance covered while swimming." },
    { key = "time_tracked", label = "Time Tracked", category = "movement", group = "Time Spent", format = "duration", description = "Total active time observed by Scrivener." },
    { key = "time_mounted", label = "Time Mounted", category = "movement", group = "Time Spent", format = "duration", description = "Time spent riding a mount." },
    { key = "time_swimming", label = "Time Swimming", category = "movement", group = "Time Spent", format = "duration", description = "Time spent in water." },
    { key = "time_taxi", label = "Time on Flight Paths", category = "movement", group = "Time Spent", format = "duration", description = "Time spent riding gryphons, wyverns, or bats." },
    { key = "time_resting", label = "Time in Cities & Inns", category = "movement", group = "Time Spent", format = "duration", description = "Time spent in rested areas." },
    { key = "time_afk", label = "Time AFK", category = "movement", group = "Time Spent", format = "duration", description = "Time spent flagged Away." },
    { key = "time_ghost", label = "Time Dead / Ghost", category = "movement", group = "Time Spent", format = "duration", description = "Time spent dead or running back to your corpse." },
    { key = "hearthstones_used", label = "Hearthstones Used", category = "movement", group = "Habits", format = "count", description = "Trips back home via Hearthstone." },
    { key = "emotes_used", label = "Emotes Performed", category = "movement", group = "Habits", format = "count", description = "Total /dance, /wave, /cheer, and other emotes." },
    { key = "screenshots_taken", label = "Screenshots Taken", category = "movement", group = "Habits", format = "count", description = "Moments captured with Print Screen." },
    { key = "bags_opened", label = "Bags Opened", category = "movement", group = "Habits", format = "count", description = "Times you opened your bags." },
    { key = "map_opened", label = "World Map Opened", category = "movement", group = "Habits", format = "count", description = "Times you checked the World Map." },
    { key = "logins", label = "Logins", category = "movement", group = "Habits", format = "count", description = "Number of times you logged in." },
    { key = "reloads", label = "UI Reloads", category = "movement", group = "Habits", format = "count", description = "Number of times you ran /reload." },

    -- Combat & Survival
    { key = "kills_total", label = "Killing Blows", category = "combat", group = "Combat", format = "count", description = "Enemies finished off by you." },
    { key = "elites_killed", label = "Elites & Rares Slain", category = "combat", group = "Combat", format = "count", description = "Elite, rare, and world boss enemies finished off." },
    { key = "bosses_defeated", label = "Boss Encounters Defeated", category = "combat", group = "Combat", format = "count", description = "Dungeon and raid boss encounters cleared." },
    { key = "critters_killed", label = "Critters Slain", category = "combat", group = "Combat", format = "count", description = "Innocent critters who never saw it coming." },
    { key = "pvp_honorable_kills", label = "Honorable Kills (PvP)", category = "combat", group = "Combat", format = "count", description = "Lifetime PvP Honorable Kills." },
    { key = "longest_kill_streak", label = "Longest Kill Streak", category = "combat", group = "Combat", format = "count", aggregate = "max", description = "Most killing blows achieved between deaths." },
    { key = "combats_total", label = "Fights Entered", category = "combat", group = "Combat", format = "count", description = "Separate combat encounters started." },
    { key = "time_combat", label = "Time in Combat", category = "combat", group = "Combat", format = "duration", description = "Total time spent in combat." },
    { key = "longest_combat", label = "Longest Fight", category = "combat", group = "Combat", format = "max_duration", aggregate = "max", description = "Duration of your longest single fight." },
    { key = "spells_cast", label = "Spells Cast", category = "combat", group = "Combat", format = "count", description = "Completed spell casts." },
    { key = "deaths_total", label = "Deaths", category = "combat", group = "Survival", format = "count", description = "Times you met the Spirit Healer." },
    { key = "resurrections", label = "Resurrections", category = "combat", group = "Survival", format = "count", description = "Times you returned from the dead." },
    { key = "close_calls", label = "Close Calls (<10% HP)", category = "combat", group = "Survival", format = "count", description = "Fights survived after dropping below 10% health." },
    { key = "longest_deathless", label = "Longest Deathless Streak", category = "combat", group = "Survival", format = "max_duration", aggregate = "max", description = "Longest tracked stretch without dying." },
    { key = "food_eaten", label = "Food Eaten", category = "combat", group = "Consumables", format = "count", description = "Meals eaten to restore health." },
    { key = "drinks_drunk", label = "Drinks Consumed", category = "combat", group = "Consumables", format = "count", description = "Drinks consumed to restore mana." },
    { key = "potions_used", label = "Potions & Elixirs Used", category = "combat", group = "Consumables", format = "count", description = "Potions, elixirs, and flasks quaffed." },
    { key = "bandages_used", label = "Bandages Applied", category = "combat", group = "Consumables", format = "count", description = "First Aid bandages used." },

    -- Economy & Loot
    { key = "gold_earned", label = "Gold Earned", category = "economy", group = "Coin Ledger", format = "money", description = "Total coin gained from loot, quests, vendors, and mail." },
    { key = "gold_spent", label = "Gold Spent", category = "economy", group = "Coin Ledger", format = "money", description = "Total coin spent on repairs, vendors, flights, and AH." },
    { key = "peak_gold", label = "Peak Gold Held", category = "economy", group = "Coin Ledger", format = "max_money", aggregate = "max", description = "Highest coin balance ever carried at once." },
    { key = "repair_spent", label = "Repair Bills Paid", category = "economy", group = "Coin Ledger", format = "money", description = "Total coin spent repairing gear." },
    { key = "max_repair_bill", label = "Largest Single Repair", category = "economy", group = "Coin Ledger", format = "max_money", aggregate = "max", description = "Most expensive repair click." },
    { key = "loot_total", label = "Items Looted", category = "economy", group = "Loot", format = "count", description = "Total items picked up." },
    { key = "loot_poor", label = "Poor (Gray) Looted", category = "economy", group = "Loot", format = "count", description = "Vendor trash collected." },
    { key = "loot_common", label = "Common (White) Looted", category = "economy", group = "Loot", format = "count", description = "Common items looted." },
    { key = "loot_uncommon", label = "Uncommon (Green) Looted", category = "economy", group = "Loot", format = "count", description = "Uncommon items looted." },
    { key = "loot_rare", label = "Rare (Blue) Looted", category = "economy", group = "Loot", format = "count", description = "Rare items looted." },
    { key = "loot_epic", label = "Epic (Purple) Looted", category = "economy", group = "Loot", format = "count", description = "Epic items looted." },
    { key = "loot_legendary", label = "Legendary (Orange) Looted", category = "economy", group = "Loot", format = "count", description = "Legendary items looted." },
    { key = "vendor_visits", label = "Vendor Visits", category = "economy", group = "Errands", format = "count", description = "Times you spoke with a merchant." },
    { key = "items_vendored", label = "Items Sold to Vendors", category = "economy", group = "Errands", format = "count", description = "Bag stacks sold at merchants." },
    { key = "ah_visits", label = "Auction House Visits", category = "economy", group = "Errands", format = "count", description = "Times you opened the Auction House." },
    { key = "auctions_posted", label = "Auctions Posted", category = "economy", group = "Errands", format = "count", description = "Listings posted on the Auction House." },
    { key = "mail_visits", label = "Mailbox Visits", category = "economy", group = "Errands", format = "count", description = "Times you checked your mail." },
    { key = "trades_opened", label = "Player Trades Opened", category = "economy", group = "Errands", format = "count", description = "Trade windows opened with other players." },
    { key = "gear_equipped", label = "Gear Pieces Equipped", category = "economy", group = "Errands", format = "count", description = "Equipment slots swapped or upgraded." },

    -- World & Quests
    { key = "xp_earned", label = "Total XP Earned", category = "world", group = "Quests & Leveling", format = "count", description = "Total experience points gained from all sources." },
    { key = "xp_quests", label = "XP from Quests", category = "world", group = "Quests & Leveling", format = "count", description = "Experience points awarded from turning in quests." },
    { key = "quests_completed", label = "Quests Completed", category = "world", group = "Quests & Leveling", format = "count", description = "Quests turned in." },
    { key = "quests_accepted", label = "Quests Accepted", category = "world", group = "Quests & Leveling", format = "count", description = "New quests picked up." },
    { key = "quests_abandoned", label = "Quests Abandoned", category = "world", group = "Quests & Leveling", format = "count", description = "Quests dropped before completion." },
    { key = "levels_gained", label = "Levels Gained", category = "world", group = "Quests & Leveling", format = "count", description = "Level-ups witnessed by Scrivener." },
    { key = "dungeons_entered", label = "Dungeons & Raids Entered", category = "world", group = "Dungeons & Exploration", format = "count", description = "Instance runs started." },
    { key = "time_dungeons", label = "Time in Dungeons & Raids", category = "world", group = "Dungeons & Exploration", format = "duration", description = "Total time spent inside dungeons and raids." },
    { key = "areas_discovered", label = "Areas Discovered", category = "world", group = "Dungeons & Exploration", format = "count", description = "New map subzones discovered." },
    { key = "zones_entered", label = "Zone Transitions", category = "world", group = "Dungeons & Exploration", format = "count", description = "Times you crossed into a different zone." },
    { key = "flight_paths_taken", label = "Flight Paths Taken", category = "world", group = "Dungeons & Exploration", format = "count", description = "Flights boarded from Flight Masters." },
    { key = "herbs_gathered", label = "Herbs Gathered", category = "world", group = "Professions & Gathering", format = "count", description = "Herb nodes picked." },
    { key = "ore_mined", label = "Ore Nodes Mined", category = "world", group = "Professions & Gathering", format = "count", description = "Mining veins struck." },
    { key = "beasts_skinned", label = "Beasts Skinned", category = "world", group = "Professions & Gathering", format = "count", description = "Creatures skinned for leather." },
    { key = "fishing_casts", label = "Fishing Casts", category = "world", group = "Professions & Gathering", format = "count", description = "Times you cast your fishing line." },
    { key = "fish_caught", label = "Fish Caught", category = "world", group = "Professions & Gathering", format = "count", description = "Items reeled in while fishing." },
    { key = "items_crafted", label = "Items Crafted", category = "world", group = "Professions & Gathering", format = "count", description = "Items created via professions." },
    { key = "items_disenchanted", label = "Items Disenchanted", category = "world", group = "Professions & Gathering", format = "count", description = "Items broken down into enchanting dust." },
    { key = "locks_picked", label = "Locks Picked", category = "world", group = "Professions & Gathering", format = "count", description = "Lockboxes and doors unlocked." },
}

Catalog.STAT_BY_KEY = {}
for i = 1, #Catalog.STATS do
    local stat = Catalog.STATS[i]
    Catalog.STAT_BY_KEY[stat.key] = stat
end

---@param n number
---@return string
function Catalog.FormatCount(n)
    local val = math.floor((tonumber(n) or 0) + 0.5)
    local sign = val < 0 and "-" or ""
    local s = tostring(math.abs(val))
    local formatted = s
    while true do
        local nextStr, k = string.gsub(formatted, "^(%d+)(%d%d%d)", "%1,%2")
        formatted = nextStr
        if k == 0 then
            break
        end
    end
    return sign .. formatted
end

---@param seconds number
---@return string
function Catalog.FormatDuration(seconds)
    local total = math.max(0, math.floor((tonumber(seconds) or 0) + 0.5))
    if total < 60 then
        return string.format("%ds", total)
    end
    local days = math.floor(total / 86400)
    local hours = math.floor((total % 86400) / 3600)
    local mins = math.floor((total % 3600) / 60)
    local secs = total % 60
    if days > 0 then
        return string.format("%dd %dh %dm", days, hours, mins)
    end
    if hours > 0 then
        return string.format("%dh %dm", hours, mins)
    end
    return string.format("%dm %ds", mins, secs)
end

---@param copper number
---@return string
function Catalog.FormatMoney(copper)
    local total = math.max(0, math.floor((tonumber(copper) or 0) + 0.5))
    local gold = math.floor(total / 10000)
    local silver = math.floor((total % 10000) / 100)
    local cop = total % 100
    if gold > 0 then
        return string.format("|cffffd700%sg|r |cffc7c7cf%ds|r |cffeda55f%dc|r", Catalog.FormatCount(gold), silver, cop)
    end
    if silver > 0 then
        return string.format("|cffc7c7cf%ds|r |cffeda55f%dc|r", silver, cop)
    end
    return string.format("|cffeda55f%dc|r", cop)
end

---@param yards number
---@return string
function Catalog.FormatDistance(yards)
    local yd = math.max(0, tonumber(yards) or 0)
    if yd < 1760 then
        return Catalog.FormatCount(yd) .. " yd"
    end
    local miles = yd / 1760
    if miles >= 100 then
        return Catalog.FormatCount(miles) .. " mi"
    end
    return string.format("%.2f mi", miles)
end

---@param formatType ScrivenerFormatType
---@param value number
---@return string
function Catalog.FormatValue(formatType, value)
    if formatType == "duration" or formatType == "max_duration" then
        return Catalog.FormatDuration(value)
    end
    if formatType == "money" or formatType == "max_money" then
        return Catalog.FormatMoney(value)
    end
    if formatType == "distance" then
        return Catalog.FormatDistance(value)
    end
    return Catalog.FormatCount(value)
end

---@param categoryId string
---@return ScrivenerStatDef[]
function Catalog.GetStatsForCategory(categoryId)
    local out = {}
    for i = 1, #Catalog.STATS do
        local stat = Catalog.STATS[i]
        if stat.category == categoryId then
            out[#out + 1] = stat
        end
    end
    return out
end

---@param map table<string, number>?
---@param limit? integer
---@return { key: string, value: number }[]
function Catalog.GetTopEntries(map, limit)
    local list = {}
    if type(map) ~= "table" then
        return list
    end
    for k, v in pairs(map) do
        if type(v) == "number" and v > 0 then
            list[#list + 1] = { key = tostring(k), value = v }
        end
    end
    table.sort(list, function(a, b)
        if a.value ~= b.value then
            return a.value > b.value
        end
        return a.key < b.key
    end)
    if limit and #list > limit then
        local trimmed = {}
        for i = 1, limit do
            trimmed[i] = list[i]
        end
        return trimmed
    end
    return list
end

---@param bucket ScrivenerBucket
---@param scope ScrivenerScope
---@return string[]
function Catalog.BuildFunFacts(bucket, scope)
    local facts = {}
    local c = bucket.counters or {}
    local r = bucket.records or {}

    local scopePrefix = scope == "session" and "This session"
        or (scope == "account" and "Across all characters" or "On this character")

    local totalJumps = c.jumps_total or 0
    local cityJumps = c.jumps_city or 0
    if totalJumps > 0 then
        if cityJumps > 0 then
            local pct = math.floor((cityJumps / totalJumps) * 100 + 0.5)
            facts[#facts + 1] = string.format(
                "%s, you jumped %s times (%d%% while resting in cities or inns).",
                scopePrefix, Catalog.FormatCount(totalJumps), pct
            )
        else
            facts[#facts + 1] = string.format(
                "%s, you jumped %s times.",
                scopePrefix, Catalog.FormatCount(totalJumps)
            )
        end
    end

    local distTotal = c.distance_total or 0
    if distTotal >= 100 then
        local distFoot = c.distance_foot or 0
        if distFoot > 0 then
            facts[#facts + 1] = string.format(
                "Distance traveled: %s (%s on foot).",
                Catalog.FormatDistance(distTotal), Catalog.FormatDistance(distFoot)
            )
        else
            facts[#facts + 1] = string.format(
                "Distance traveled: %s.",
                Catalog.FormatDistance(distTotal)
            )
        end
    end

    local topZones = Catalog.GetTopEntries(bucket.zones, 1)
    if topZones[1] then
        facts[#facts + 1] = string.format(
            "Favorite hangout: %s (%s spent there).",
            topZones[1].key, Catalog.FormatDuration(topZones[1].value)
        )
    end

    local xpEarned = c.xp_earned or 0
    local timeTracked = c.time_tracked or 0
    if scope == "session" and xpEarned > 0 and timeTracked >= 60 then
        local xpPerHour = math.floor((xpEarned / timeTracked) * 3600 + 0.5)
        facts[#facts + 1] = string.format(
            "Session pace: %s XP/hr (%s XP earned).",
            Catalog.FormatCount(xpPerHour), Catalog.FormatCount(xpEarned)
        )
    else
        local topXpZones = Catalog.GetTopEntries(bucket.xpByZone, 1)
        if topXpZones[1] then
            facts[#facts + 1] = string.format(
                "Top XP zone: %s (%s XP earned).",
                topXpZones[1].key, Catalog.FormatCount(topXpZones[1].value)
            )
        end
    end

    local topSpells = Catalog.GetTopEntries(bucket.spells, 1)
    if topSpells[1] then
        facts[#facts + 1] = string.format(
            "Signature spell: %s (cast %s times).",
            topSpells[1].key, Catalog.FormatCount(topSpells[1].value)
        )
    end

    local topEmotes = Catalog.GetTopEntries(bucket.emotes, 1)
    if topEmotes[1] then
        facts[#facts + 1] = string.format(
            "Go-to emote: /%s (%s times).",
            string.lower(topEmotes[1].key), Catalog.FormatCount(topEmotes[1].value)
        )
    end

    local kills = c.kills_total or 0
    local deaths = c.deaths_total or 0
    if kills > 0 and deaths > 0 then
        facts[#facts + 1] = string.format(
            "Kill-to-death ratio: %.1f (%s kills / %s deaths).",
            kills / deaths, Catalog.FormatCount(kills), Catalog.FormatCount(deaths)
        )
    elseif (r.longest_deathless or 0) >= 60 then
        facts[#facts + 1] = string.format(
            "Longest deathless streak: %s.",
            Catalog.FormatDuration(r.longest_deathless)
        )
    end

    local earned = c.gold_earned or 0
    local spent = c.gold_spent or 0
    if earned > 0 or spent > 0 then
        local net = earned - spent
        if net >= 0 then
            facts[#facts + 1] = string.format("Net coin flow: +%s.", Catalog.FormatMoney(net))
        else
            facts[#facts + 1] = string.format("Net coin flow: -%s.", Catalog.FormatMoney(-net))
        end
    end

    if #facts == 0 then
        facts[1] = "Start adventuring! Jump, cast spells, loot, or travel and Scrivener will chronicle it here."
    end

    return facts
end
