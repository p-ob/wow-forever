---@type string, ScrivenerNS
local _, ns = ...

---@type ScrivenerDeedsModule
---@diagnostic disable-next-line: missing-fields
local Deeds = {}
ns.Deeds = Deeds

Deeds.TIER_COLORS = {
    [1] = { 0.80, 0.50, 0.25, 1.0 }, -- Bronze
    [2] = { 0.78, 0.82, 0.88, 1.0 }, -- Silver
    [3] = { 1.00, 0.82, 0.24, 1.0 }, -- Gold
    [4] = { 0.72, 0.42, 0.98, 1.0 }, -- Mythic
}

local TIER_NAMES = { "Bronze", "Silver", "Gold", "Mythic" }

---@param lineId string
---@param titles string[]
---@param targets number[]
---@return ScrivenerDeedTier[]
local function makeTiers(lineId, titles, targets)
    local out = {}
    for i = 1, #titles do
        out[i] = {
            id = lineId .. "_" .. tostring(i),
            tier = i,
            tierName = TIER_NAMES[i] or "Mythic",
            title = titles[i],
            target = targets[i],
        }
    end
    return out
end

---@type ScrivenerDeedLine[]
Deeds.LINES = {
    {
        id = "jumps",
        statKey = "jumps_total",
        category = "movement",
        name = "Leaps & Bounds",
        verb = "Jump",
        tiers = makeTiers("jumps", { "Grasshopper", "Cloudhopper", "Skybound", "Gravity's Foe" }, { 250, 2500, 15000, 100000 }),
    },
    {
        id = "distance",
        statKey = "distance_total",
        category = "movement",
        name = "Roads Traveled",
        verb = "Travel",
        tiers = makeTiers("distance", { "Wayfarer", "Marathoner", "Globetrotter", "World Walker" }, { 8800, 46112, 176000, 880000 }),
    },
    {
        id = "hearthstones",
        statKey = "hearthstones_used",
        category = "movement",
        name = "Homeward Bound",
        verb = "Use Hearthstone",
        tiers = makeTiers("hearthstones", { "Homebody", "Inn Regular", "Hearthbound", "No Place Like Home" }, { 10, 50, 250, 1000 }),
    },
    {
        id = "screenshots",
        statKey = "screenshots_taken",
        category = "movement",
        name = "Captured Moments",
        verb = "Take screenshots",
        tiers = makeTiers("screenshots", { "Shutterbug", "Archivist", "Portraitist", "Master Chronicler" }, { 5, 25, 100, 500 }),
    },
    {
        id = "kills",
        statKey = "kills_total",
        category = "combat",
        name = "Vanquisher",
        verb = "Land killing blows",
        tiers = makeTiers("kills", { "First Blood", "Slayer", "Reaper", "Living Legend" }, { 250, 2500, 15000, 100000 }),
    },
    {
        id = "kill_streak",
        statKey = "longest_kill_streak",
        category = "combat",
        name = "Unbroken Streak",
        verb = "Reach a kill streak of",
        tiers = makeTiers("kill_streak", { "Warming Up", "Unstoppable", "Juggernaut", "Immortal" }, { 25, 100, 300, 1000 }),
    },
    {
        id = "close_calls",
        statKey = "close_calls",
        category = "combat",
        name = "Brink of Death",
        verb = "Survive close calls",
        tiers = makeTiers("close_calls", { "Close Shave", "Cheating Death", "Nine Lives", "Refused to Die" }, { 3, 15, 50, 200 }),
    },
    {
        id = "critters",
        statKey = "critters_killed",
        category = "combat",
        name = "Critter Menace",
        verb = "Slay critters",
        tiers = makeTiers("critters", { "Pest Control", "Heartless", "Merciless", "Bane of Bunnies" }, { 10, 50, 250, 1000 }),
    },
    {
        id = "bosses",
        statKey = "bosses_defeated",
        category = "combat",
        name = "Boss Hunter",
        verb = "Defeat boss encounters",
        tiers = makeTiers("bosses", { "Challenger", "Dungeon Delver", "Kingslayer", "Titanbane" }, { 5, 25, 150, 500 }),
    },
    {
        id = "peak_gold",
        statKey = "peak_gold",
        category = "economy",
        name = "Deep Pockets",
        verb = "Hold at once",
        tiers = makeTiers("peak_gold", { "Silver Purse", "Gold Pouch", "Coin Hoarder", "Dragon's Hoard" }, { 100000, 1000000, 10000000, 100000000 }),
    },
    {
        id = "quests",
        statKey = "quests_completed",
        category = "world",
        name = "Tale Spinner",
        verb = "Complete quests",
        tiers = makeTiers("quests", { "Errand Runner", "Adventurer", "Loremaster", "Hero of Azeroth" }, { 50, 250, 750, 2000 }),
    },
    {
        id = "fish",
        statKey = "fish_caught",
        category = "world",
        name = "Patient Angler",
        verb = "Catch fish",
        tiers = makeTiers("fish", { "Bobber Watcher", "Angler", "Master Angler", "Lord of the Tides" }, { 25, 250, 1000, 5000 }),
    },
    {
        id = "crafts",
        statKey = "items_crafted",
        category = "world",
        name = "Master Crafter",
        verb = "Craft items",
        tiers = makeTiers("crafts", { "Apprentice", "Journeyman", "Artisan", "Grand Master" }, { 25, 250, 1000, 5000 }),
    },
}

local TOTAL_DEEDS = 0
for i = 1, #Deeds.LINES do
    TOTAL_DEEDS = TOTAL_DEEDS + #Deeds.LINES[i].tiers
end

---@return integer
function Deeds.GetTotalDeedCount()
    return TOTAL_DEEDS
end

---@param scope ScrivenerScope
---@return table<string, ScrivenerDeedUnlock>
function Deeds.GetUnlockedMap(scope)
    if scope == "account" then
        local db = ns.Store.GetDB()
        if type(db.accountDeeds) ~= "table" then
            db.accountDeeds = {}
        end
        return db.accountDeeds
    end
    local profile = ns.Store.GetCharacterProfile()
    if type(profile.deeds) ~= "table" then
        profile.deeds = {}
    end
    return profile.deeds
end

---@param scope ScrivenerScope
---@return ScrivenerDeedProgress[] list, integer unlockedTotal, integer totalCount
function Deeds.GetProgressList(scope)
    local evalScope = scope == "account" and "account" or "character"
    local bucket = ns.Store.GetBucketForScope(evalScope)
    local unlockedMap = Deeds.GetUnlockedMap(evalScope)

    local list = {}
    local unlockedTotal = 0

    for i = 1, #Deeds.LINES do
        local line = Deeds.LINES[i]
        local statDef = ns.Catalog.STAT_BY_KEY[line.statKey]
        if statDef then
            local val = ns.Store.GetStatValue(bucket, statDef)
            local unlockedCount = 0
            local highestTier = nil
            local nextTier = nil

            for j = 1, #line.tiers do
                local t = line.tiers[j]
                if unlockedMap[t.id] ~= nil or val >= t.target then
                    unlockedCount = unlockedCount + 1
                    highestTier = t
                elseif not nextTier then
                    nextTier = t
                end
            end

            unlockedTotal = unlockedTotal + unlockedCount
            local ratio = 1
            if nextTier and nextTier.target > 0 then
                ratio = math.max(0, math.min(1, val / nextTier.target))
            end

            list[#list + 1] = {
                line = line,
                statDef = statDef,
                value = val,
                unlockedCount = unlockedCount,
                highestTier = highestTier,
                nextTier = nextTier,
                progressRatio = ratio,
                unlocks = unlockedMap,
            }
        end
    end

    return list, unlockedTotal, TOTAL_DEEDS
end

-- Non-intrusive unlock toast banner (POBUI-styled, fades in/out cleanly)
---@class ScrivenerDeedToastFrame: Frame
---@field _seal Texture
---@field _kicker FontString
---@field _title FontString
---@field _sub FontString

---@type ScrivenerDeedToastFrame?
local toastFrame = nil
local toastQueue = {}
local toastShowing = false

local function showNextToast()
    if toastShowing or #toastQueue == 0 then
        return
    end
    if ns.Store.GetSettings().showDeedToasts == false then
        toastQueue = {}
        return
    end
    if not (POBUI and POBUI.Widgets and POBUI.Theme and type(CreateFrame) == "function" and UIParent) then
        toastQueue = {}
        return
    end

    local item = table.remove(toastQueue, 1)
    toastShowing = true

    if not toastFrame then
        local W = POBUI.Widgets
        local Theme = POBUI.Theme
        ---@type ScrivenerDeedToastFrame
        ---@diagnostic disable-next-line: assign-type-mismatch
        toastFrame = W.CreateWowFrame("ScrivenerDeedToast", UIParent, Theme.BORDER_GOLD)
        toastFrame:SetSize(320, 62)
        toastFrame:SetPoint("TOP", UIParent, "TOP", 0, -110)
        toastFrame:SetFrameStrata("FULLSCREEN_DIALOG")

        local seal = toastFrame:CreateTexture(nil, "ARTWORK")
        seal:SetWidth(4)
        seal:SetPoint("TOPLEFT", toastFrame, "TOPLEFT", 2, -2)
        seal:SetPoint("BOTTOMLEFT", toastFrame, "BOTTOMLEFT", 2, 2)
        toastFrame._seal = seal

        local icon = toastFrame:CreateTexture(nil, "ARTWORK")
        icon:SetSize(36, 36)
        icon:SetPoint("LEFT", toastFrame, "LEFT", 14, 0)
        icon:SetTexture("Interface\\AddOns\\Scrivener\\icon.tga")

        local kicker = toastFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        kicker:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
        kicker:SetPoint("TOPRIGHT", toastFrame, "TOPRIGHT", -12, -2)
        kicker:SetJustifyH("LEFT")
        toastFrame._kicker = kicker

        local title = toastFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", kicker, "BOTTOMLEFT", 0, -2)
        title:SetPoint("TOPRIGHT", toastFrame, "TOPRIGHT", -12, -2)
        title:SetJustifyH("LEFT")
        title:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
        toastFrame._title = title

        local sub = toastFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 10, 1)
        sub:SetPoint("BOTTOMRIGHT", toastFrame, "BOTTOMRIGHT", -12, 1)
        sub:SetJustifyH("LEFT")
        sub:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
        toastFrame._sub = sub
    end

    local tierColor = Deeds.TIER_COLORS[item.tier.tier] or POBUI.Theme.ACCENT
    POBUI.Widgets.SetColor(toastFrame._seal, tierColor)
    toastFrame._kicker:SetTextColor(tierColor[1], tierColor[2], tierColor[3])
    local scopeTag = item.scope == "account" and "Account Deed" or "Deed Unlocked"
    toastFrame._kicker:SetText(string.format("%s • %s Seal", scopeTag, item.tier.tierName))
    toastFrame._title:SetText(item.tier.title)

    local statDef = ns.Catalog.STAT_BY_KEY[item.line.statKey]
    local targetText = statDef and ns.Catalog.FormatValue(statDef.format, item.tier.target) or tostring(item.tier.target)
    toastFrame._sub:SetText(string.format("%s: %s", item.line.name, targetText))

    toastFrame:SetAlpha(1)
    toastFrame:Show()

    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(4.2, function()
            if toastFrame then
                toastFrame:Hide()
            end
            toastShowing = false
            showNextToast()
        end)
    else
        toastShowing = false
    end
end

---@param line ScrivenerDeedLine
---@param tier ScrivenerDeedTier
---@param scope "character"|"account"
function Deeds.ShowToast(line, tier, scope)
    if ns.Store.GetSettings().showDeedToasts == false then
        return
    end
    toastQueue[#toastQueue + 1] = { line = line, tier = tier, scope = scope }
    showNextToast()
end

--- Reads a single stat directly across all characters without merging unrelated maps.
---@param statDef ScrivenerStatDef
---@return number
local function getAccountStatValue(statDef)
    local db = ns.Store.GetDB()
    local total = 0
    local isMax = (statDef.aggregate == "max")
    local key = statDef.key
    for _, profile in pairs(db.characters) do
        if type(profile) == "table" and type(profile.data) == "table" then
            local src = isMax and profile.data.records or profile.data.counters
            local v = type(src) == "table" and src[key] or nil
            if type(v) == "number" then
                if isMax then
                    if v > total then
                        total = v
                    end
                else
                    total = total + v
                end
            end
        end
    end
    return total
end

---@param scope "character"|"account"
---@param silent boolean
---@param unlockedOut table[]
---@param charUnlockedIds table<string, boolean>
local function evaluateScope(scope, silent, unlockedOut, charUnlockedIds)
    local charBucket = scope == "character" and ns.Store.GetBucketForScope("character") or nil
    local unlockedMap = Deeds.GetUnlockedMap(scope)
    local now = ns.Store.Now()

    for i = 1, #Deeds.LINES do
        local line = Deeds.LINES[i]
        local statDef = ns.Catalog.STAT_BY_KEY[line.statKey]
        if statDef then
            local val = scope == "account"
                and getAccountStatValue(statDef)
                or ns.Store.GetStatValue(charBucket, statDef)
            for j = 1, #line.tiers do
                local t = line.tiers[j]
                if not unlockedMap[t.id] and val >= t.target then
                    unlockedMap[t.id] = { unlockedAt = now }
                    if scope == "character" then
                        charUnlockedIds[t.id] = true
                    end
                    unlockedOut[#unlockedOut + 1] = { line = line, tier = t, scope = scope }
                    if not silent then
                        if scope == "character" or not charUnlockedIds[t.id] then
                            local targetStr = ns.Catalog.FormatValue(statDef.format, t.target)
                            local zone = type(GetRealZoneText) == "function" and GetRealZoneText() or nil
                            if type(issecretvalue) == "function" and issecretvalue(zone) then
                                zone = nil
                            end
                            local prefix = scope == "account" and "Unlocked Account Deed" or "Unlocked Deed"
                            ns.Store.AddChronicleEntry(
                                "deed",
                                string.format("%s: %s (%s) — %s (%s)", prefix, t.title, t.tierName, line.name, targetStr),
                                zone
                            )
                        end
                        Deeds.ShowToast(line, t, scope)
                    end
                end
            end
        end
    end
end

---@param opts? { silent?: boolean }
---@return { line: ScrivenerDeedLine, tier: ScrivenerDeedTier, scope: "character"|"account" }[]
function Deeds.Evaluate(opts)
    local silent = opts ~= nil and opts.silent == true
    local newlyUnlocked = {}
    local charUnlockedIds = {}
    evaluateScope("character", silent, newlyUnlocked, charUnlockedIds)
    evaluateScope("account", silent, newlyUnlocked, charUnlockedIds)
    return newlyUnlocked
end
