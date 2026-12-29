---@type string, ScrivenerNS
local _, ns = ...

---@type ScrivenerTrackerModule
---@diagnostic disable-next-line: missing-fields
local Tracker = {}
ns.Tracker = Tracker

local TRACKED_EVENTS = {
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
    "PLAYER_DEAD",
    "PLAYER_ALIVE",
    "PLAYER_UNGHOST",
    "UNIT_HEALTH",
    "PARTY_KILL",
    "ENCOUNTER_END",
    "UNIT_SPELLCAST_SUCCEEDED",
    "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_STOP",
    "PLAYER_MONEY",
    "MERCHANT_SHOW",
    "MERCHANT_CLOSED",
    "AUCTION_HOUSE_SHOW",
    "AUCTION_HOUSE_AUCTION_CREATED",
    "MAIL_SHOW",
    "TRADE_SHOW",
    "PLAYER_EQUIPMENT_CHANGED",
    "CHAT_MSG_LOOT",
    "CHAT_MSG_SYSTEM",
    "ZONE_CHANGED_NEW_AREA",
    "PLAYER_ENTERING_WORLD",
    "QUEST_ACCEPTED",
    "QUEST_TURNED_IN",
    "QUEST_REMOVED",
    "PLAYER_LEVEL_UP",
    "SCREENSHOT_SUCCEEDED",
    "TIME_PLAYED_MSG",
}

local QUALITY_KEYS = {
    [0] = "loot_poor",
    [1] = "loot_common",
    [2] = "loot_uncommon",
    [3] = "loot_rare",
    [4] = "loot_epic",
    [5] = "loot_legendary",
}

local COLOR_TO_QUALITY = {
    ["9d9d9d"] = 0,
    ["ffffff"] = 1,
    ["1eff00"] = 2,
    ["0070dd"] = 3,
    ["a335ee"] = 4,
    ["ff8000"] = 5,
}

local eventFrame = nil
local ticker = nil
local hooksInstalled = false
local initialized = false

local state = {
    inCombat = false,
    combatElapsed = 0,
    dippedLowHp = false,
    deathlessElapsed = 0,
    killStreak = 0,
    wasDead = false,
    atMerchant = false,
    isFishing = false,
    fishingEndedAt = 0,
    lastBagsOpenAt = -1,
    lastMoney = nil,
    lastZone = nil,
    lastInstance = nil,
    currentLevel = nil,
    levelElapsed = 0,
    questTurnedInIds = {},
    airborneJumpCounted = false,
}

---@param fn any
---@param ... any
---@return boolean
local function safeBool(fn, ...)
    if type(fn) ~= "function" then
        return false
    end
    if POBCore and POBCore.Safe and POBCore.Safe.TryBool then
        return POBCore.Safe.TryBool(fn, ...) == true
    end
    local ok, val = pcall(fn, ...)
    return ok and val == true
end

---@param fn any
---@param ... any
---@return number?
local function safeNumber(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    if POBCore and POBCore.Safe and POBCore.Safe.TryNumber then
        return POBCore.Safe.TryNumber(fn, ...)
    end
    local ok, val = pcall(fn, ...)
    if ok and type(val) == "number" then
        return val
    end
    return nil
end

---@param fn any
---@param ... any
---@return string?
local function safeString(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    if POBCore and POBCore.Safe and POBCore.Safe.TryString then
        return POBCore.Safe.TryString(fn, ...)
    end
    local ok, val = pcall(fn, ...)
    if ok and type(val) == "string" then
        return val
    end
    return nil
end

---@param val any
---@return boolean
local function isSecret(val)
    if POBCore and POBCore.Safe and POBCore.Safe.IsSecret then
        return POBCore.Safe.IsSecret(val)
    end
    return type(issecretvalue) == "function" and issecretvalue(val) == true
end

---@return string?
local function getCurrentZoneName()
    local zone = safeString(GetRealZoneText)
    if not zone or zone == "" then
        zone = safeString(GetZoneText)
    end
    if zone and zone ~= "" then
        return zone
    end
    return nil
end

local function refreshUIIfOpen()
    if ns.UI and ns.UI.IsShown and ns.UI.IsShown() then
        ns.UI.Refresh()
    end
end

local function watchForLanding()
    if not eventFrame or type(eventFrame.SetScript) ~= "function" then
        return
    end
    eventFrame:SetScript("OnUpdate", function(self)
        if not state.airborneJumpCounted or not safeBool(IsFalling) then
            state.airborneJumpCounted = false
            self:SetScript("OnUpdate", nil)
        end
    end)
end

function Tracker.OnJump()
    if safeBool(UnitIsDeadOrGhost, "player")
        or safeBool(UnitOnTaxi, "player")
        or safeBool(IsSwimming)
        or safeBool(IsFlying) then
        return
    end

    -- Clear airborne lock if the player has already landed
    if state.airborneJumpCounted and not safeBool(IsFalling) then
        state.airborneJumpCounted = false
    end

    -- Ignore mid-air spacebar spam and presses that didn't leave the ground (stunned/rooted)
    if state.airborneJumpCounted then
        return
    end
    if type(IsFalling) == "function" and not safeBool(IsFalling) then
        return
    end

    state.airborneJumpCounted = true
    watchForLanding()

    ns.Store.Increment("jumps_total", 1)
    if safeBool(IsResting) then
        ns.Store.Increment("jumps_city", 1)
    end
    if state.inCombat or safeBool(InCombatLockdown) then
        ns.Store.Increment("jumps_combat", 1)
    end
    refreshUIIfOpen()
end

---@param emote any
function Tracker.OnEmote(emote)
    if isSecret(emote) or type(emote) ~= "string" or emote == "" then
        return
    end
    ns.Store.Increment("emotes_used", 1)
    ns.Store.IncrementMap("emotes", string.upper(emote), 1)
    refreshUIIfOpen()
end

function Tracker.OnReload()
    ns.Store.Increment("reloads", 1)
end

function Tracker.OnRepair()
    if type(GetRepairAllCost) ~= "function" then
        return
    end
    local ok, cost, canRepair = pcall(GetRepairAllCost)
    if not ok or isSecret(cost) or isSecret(canRepair) then
        return
    end
    if canRepair and type(cost) == "number" and cost > 0 then
        local money = safeNumber(GetMoney) or 0
        if money >= cost then
            ns.Store.Increment("repair_spent", cost)
            ns.Store.RecordMax("max_repair_bill", cost)
            refreshUIIfOpen()
        end
    end
end

function Tracker.OnTakeTaxi()
    ns.Store.Increment("flight_paths_taken", 1)
    refreshUIIfOpen()
end

function Tracker.OnOpenBags()
    local now = safeNumber(GetTime) or 0
    if now > 0 and (now - state.lastBagsOpenAt) < 0.05 then
        return
    end
    state.lastBagsOpenAt = now
    ns.Store.Increment("bags_opened", 1)
    refreshUIIfOpen()
end

function Tracker.OnOpenMap()
    ns.Store.Increment("map_opened", 1)
    refreshUIIfOpen()
end

function Tracker.OnVendorItem()
    if not state.atMerchant then
        return
    end
    ns.Store.Increment("items_vendored", 1)
    refreshUIIfOpen()
end

---@param msg string
local function handleLootMessage(msg)
    if isSecret(msg) or type(msg) ~= "string" then
        return
    end

    -- Crafted items ("You create: [Item]x2.")
    if string.find(msg, "^You create") then
        local qtyStr = string.match(msg, "|r%s*x(%d+)")
        local qty = tonumber(qtyStr) or 1
        ns.Store.Increment("items_crafted", qty)
        refreshUIIfOpen()
        return
    end

    -- Only count self-loot messages (starts with "You receive loot:" / "You receive item:" / "You loot:")
    if not string.find(msg, "^You receive") and not string.find(msg, "^You loot") then
        return
    end
    local colorHex, itemIdStr = string.match(msg, "|cff(%x%x%x%x%x%x)|Hitem:(%d+):")
    if not itemIdStr then
        return
    end
    local qtyStr = string.match(msg, "|r%s*x(%d+)")
    local qty = tonumber(qtyStr) or 1
    ns.Store.Increment("loot_total", qty)

    local now = safeNumber(GetTime) or 0
    if state.isFishing or (state.fishingEndedAt > 0 and (now - state.fishingEndedAt) <= 2.0) then
        ns.Store.Increment("fish_caught", qty)
    end

    local quality = nil
    local itemId = tonumber(itemIdStr)
    if itemId and C_Item and type(C_Item.GetItemQualityByID) == "function" then
        quality = safeNumber(C_Item.GetItemQualityByID, itemId)
    end
    if quality == nil and colorHex then
        quality = COLOR_TO_QUALITY[string.lower(colorHex)]
    end
    local qKey = quality ~= nil and QUALITY_KEYS[quality] or nil
    if qKey then
        ns.Store.Increment(qKey, qty)
    end
    refreshUIIfOpen()
end

---@param spellId any
local function handleSpellCast(spellId)
    if isSecret(spellId) or type(spellId) ~= "number" then
        return
    end
    ns.Store.Increment("spells_cast", 1)

    local spellName = nil
    if C_Spell and type(C_Spell.GetSpellName) == "function" then
        spellName = safeString(C_Spell.GetSpellName, spellId)
    end
    if spellName and spellName ~= "" then
        ns.Store.IncrementMap("spells", spellName, 1)

        if spellName == "Herb Gathering" then
            ns.Store.Increment("herbs_gathered", 1)
        elseif spellName == "Mining" then
            ns.Store.Increment("ore_mined", 1)
        elseif spellName == "Skinning" then
            ns.Store.Increment("beasts_skinned", 1)
        elseif spellName == "Disenchant" then
            ns.Store.Increment("items_disenchanted", 1)
        elseif spellName == "Pick Lock" then
            ns.Store.Increment("locks_picked", 1)
        elseif spellName == "Food" then
            ns.Store.Increment("food_eaten", 1)
        elseif spellName == "Drink" then
            ns.Store.Increment("drinks_drunk", 1)
        elseif spellName == "Food & Drink" then
            ns.Store.Increment("food_eaten", 1)
            ns.Store.Increment("drinks_drunk", 1)
        elseif string.find(spellName, "Bandage", 1, true) or spellName == "First Aid" then
            ns.Store.Increment("bandages_used", 1)
        elseif string.find(spellName, "Potion", 1, true)
            or string.find(spellName, "Elixir", 1, true)
            or string.find(spellName, "Flask", 1, true) then
            ns.Store.Increment("potions_used", 1)
        end
    end

    if ns.Catalog.HEARTHSTONE_SPELLS[spellId] or spellName == "Hearthstone" then
        ns.Store.Increment("hearthstones_used", 1)
    end
    refreshUIIfOpen()
end

local function checkInstanceTransition()
    if type(IsInInstance) ~= "function" then
        return
    end
    local ok, inInst, instType = pcall(IsInInstance)
    if not ok or isSecret(inInst) or isSecret(instType) then
        return
    end
    if inInst and (instType == "party" or instType == "raid") then
        local instName = getCurrentZoneName() or "Unknown Instance"
        if state.lastInstance ~= instName then
            state.lastInstance = instName
            ns.Store.Increment("dungeons_entered", 1)
            ns.Store.IncrementMap("dungeons", instName, 1)
            refreshUIIfOpen()
        end
    else
        state.lastInstance = nil
    end
end

local function checkLowHp()
    if not state.inCombat or state.dippedLowHp then
        return
    end
    local hp = safeNumber(UnitHealth, "player")
    local maxHp = safeNumber(UnitHealthMax, "player")
    if hp and maxHp and maxHp > 0 and hp > 0 and (hp / maxHp) <= 0.10 then
        state.dippedLowHp = true
    end
end

---@param event string
---@param ... any
function Tracker.OnEvent(event, ...)
    if event == "PLAYER_REGEN_DISABLED" then
        state.inCombat = true
        state.combatElapsed = 0
        state.dippedLowHp = false
        ns.Store.Increment("combats_total", 1)
        checkLowHp()
        refreshUIIfOpen()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if state.inCombat then
            if state.combatElapsed > 0 then
                ns.Store.RecordMax("longest_combat", state.combatElapsed)
            end
            if state.dippedLowHp and not safeBool(UnitIsDeadOrGhost, "player") then
                ns.Store.Increment("close_calls", 1)
            end
        end
        state.inCombat = false
        state.combatElapsed = 0
        state.dippedLowHp = false
        refreshUIIfOpen()
    elseif event == "PLAYER_DEAD" then
        ns.Store.Increment("deaths_total", 1)
        state.deathlessElapsed = 0
        state.killStreak = 0
        state.dippedLowHp = false
        state.wasDead = true
        refreshUIIfOpen()
    elseif event == "PLAYER_UNGHOST" then
        ns.Store.Increment("resurrections", 1)
        state.wasDead = false
        refreshUIIfOpen()
    elseif event == "PLAYER_ALIVE" then
        if state.wasDead and not safeBool(UnitIsDeadOrGhost, "player") then
            ns.Store.Increment("resurrections", 1)
            state.wasDead = false
            refreshUIIfOpen()
        end
    elseif event == "UNIT_HEALTH" then
        local unit = ...
        if not isSecret(unit) and unit == "player" then
            checkLowHp()
        end
    elseif event == "PARTY_KILL" then
        local attackerGUID, targetGUID = ...
        local playerGUID = safeString(UnitGUID, "player")
        if not isSecret(attackerGUID) and playerGUID and attackerGUID == playerGUID then
            ns.Store.Increment("kills_total", 1)
            state.killStreak = state.killStreak + 1
            ns.Store.RecordMax("longest_kill_streak", state.killStreak)

            local curTargetGUID = safeString(UnitGUID, "target")
            if not isSecret(targetGUID) and curTargetGUID and curTargetGUID == targetGUID then
                local cls = safeString(UnitClassification, "target")
                if cls == "elite" or cls == "rareelite" or cls == "rare" or cls == "worldboss" then
                    ns.Store.Increment("elites_killed", 1)
                end
                local ctype = safeString(UnitCreatureType, "target")
                if ctype == "Critter" then
                    ns.Store.Increment("critters_killed", 1)
                end
            end
            refreshUIIfOpen()
        end
    elseif event == "ENCOUNTER_END" then
        local _, _, _, _, success = ...
        if not isSecret(success) and success == 1 then
            ns.Store.Increment("bosses_defeated", 1)
            refreshUIIfOpen()
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, _, spellId = ...
        if not isSecret(unit) and unit == "player" then
            handleSpellCast(spellId)
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        local unit, _, spellId = ...
        if not isSecret(unit) and unit == "player" and not isSecret(spellId) and type(spellId) == "number" then
            local spellName = C_Spell and type(C_Spell.GetSpellName) == "function"
                and safeString(C_Spell.GetSpellName, spellId) or nil
            if spellName == "Fishing" then
                state.isFishing = true
                ns.Store.Increment("fishing_casts", 1)
                refreshUIIfOpen()
            end
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        local unit = ...
        if not isSecret(unit) and unit == "player" and state.isFishing then
            state.isFishing = false
            state.fishingEndedAt = safeNumber(GetTime) or 0
        end
    elseif event == "PLAYER_MONEY" then
        local nowMoney = safeNumber(GetMoney)
        if nowMoney ~= nil then
            if state.lastMoney ~= nil then
                local diff = nowMoney - state.lastMoney
                if diff > 0 then
                    ns.Store.Increment("gold_earned", diff)
                elseif diff < 0 then
                    ns.Store.Increment("gold_spent", -diff)
                end
            end
            ns.Store.RecordMax("peak_gold", nowMoney)
            state.lastMoney = nowMoney
            refreshUIIfOpen()
        end
    elseif event == "MERCHANT_SHOW" then
        state.atMerchant = true
        ns.Store.Increment("vendor_visits", 1)
        refreshUIIfOpen()
    elseif event == "MERCHANT_CLOSED" then
        state.atMerchant = false
    elseif event == "AUCTION_HOUSE_SHOW" then
        ns.Store.Increment("ah_visits", 1)
        refreshUIIfOpen()
    elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then
        ns.Store.Increment("auctions_posted", 1)
        refreshUIIfOpen()
    elseif event == "MAIL_SHOW" then
        ns.Store.Increment("mail_visits", 1)
        refreshUIIfOpen()
    elseif event == "TRADE_SHOW" then
        ns.Store.Increment("trades_opened", 1)
        refreshUIIfOpen()
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        local _, hasCurrent = ...
        if not isSecret(hasCurrent) and hasCurrent ~= false then
            ns.Store.Increment("gear_equipped", 1)
            refreshUIIfOpen()
        end
    elseif event == "CHAT_MSG_LOOT" then
        local msg = ...
        handleLootMessage(msg)
    elseif event == "CHAT_MSG_SYSTEM" then
        local msg = ...
        if not isSecret(msg) and type(msg) == "string" and string.find(msg, "^Discovered ") then
            ns.Store.Increment("areas_discovered", 1)
            refreshUIIfOpen()
        end
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        local zone = getCurrentZoneName()
        if zone and zone ~= state.lastZone then
            if state.lastZone ~= nil then
                ns.Store.Increment("zones_entered", 1)
            end
            state.lastZone = zone
            refreshUIIfOpen()
        end
        checkInstanceTransition()
    elseif event == "PLAYER_ENTERING_WORLD" then
        checkInstanceTransition()
    elseif event == "SCREENSHOT_SUCCEEDED" then
        ns.Store.Increment("screenshots_taken", 1)
        refreshUIIfOpen()
    elseif event == "QUEST_ACCEPTED" then
        ns.Store.Increment("quests_accepted", 1)
        refreshUIIfOpen()
    elseif event == "QUEST_TURNED_IN" then
        local questId = ...
        if not isSecret(questId) and type(questId) == "number" then
            state.questTurnedInIds[questId] = true
        end
        ns.Store.Increment("quests_completed", 1)
        refreshUIIfOpen()
    elseif event == "QUEST_REMOVED" then
        local questId = ...
        if not isSecret(questId) and type(questId) == "number" then
            if state.questTurnedInIds[questId] then
                state.questTurnedInIds[questId] = nil
            else
                ns.Store.Increment("quests_abandoned", 1)
                refreshUIIfOpen()
            end
        end
    elseif event == "PLAYER_LEVEL_UP" then
        local newLevel = ...
        ns.Store.Increment("levels_gained", 1)
        if not isSecret(newLevel) and type(newLevel) == "number" then
            local prevLevel = state.currentLevel or (newLevel - 1)
            if state.levelElapsed > 0 and prevLevel > 0 then
                ns.Store.IncrementMap("levelSplits", string.format("Level %d", prevLevel), state.levelElapsed)
            end
            state.currentLevel = newLevel
            state.levelElapsed = 0
            local profile = ns.Store.GetCharacterProfile()
            profile.level = newLevel
        end
        refreshUIIfOpen()
    elseif event == "TIME_PLAYED_MSG" then
        local totalSeconds, levelSeconds = ...
        if ns.Seeder and ns.Seeder.OnTimePlayed then
            ns.Seeder.OnTimePlayed(totalSeconds, levelSeconds)
        end
    end
end

---@param dt? number
function Tracker.OnTick(dt)
    local step = (type(dt) == "number" and dt > 0) and dt or 1
    ns.Store.Increment("time_tracked", step)
    state.levelElapsed = state.levelElapsed + step

    if state.inCombat then
        state.combatElapsed = state.combatElapsed + step
        ns.Store.Increment("time_combat", step)
        ns.Store.RecordMax("longest_combat", state.combatElapsed)
    end

    local isDead = safeBool(UnitIsDeadOrGhost, "player")
    if isDead then
        ns.Store.Increment("time_ghost", step)
    else
        state.deathlessElapsed = state.deathlessElapsed + step
        ns.Store.RecordMax("longest_deathless", state.deathlessElapsed)
    end

    local onTaxi = safeBool(UnitOnTaxi, "player")
    local mounted = safeBool(IsMounted)
    local swimming = safeBool(IsSwimming)

    if mounted then
        ns.Store.Increment("time_mounted", step)
    end
    if swimming then
        ns.Store.Increment("time_swimming", step)
    end
    if onTaxi then
        ns.Store.Increment("time_taxi", step)
    end
    if safeBool(IsResting) then
        ns.Store.Increment("time_resting", step)
    end
    if safeBool(UnitIsAFK, "player") then
        ns.Store.Increment("time_afk", step)
    end

    if not onTaxi then
        local speed = safeNumber(GetUnitSpeed, "player")
        if speed and speed > 0 then
            local yards = speed * step
            ns.Store.Increment("distance_total", yards)
            if swimming then
                ns.Store.Increment("distance_swimming", yards)
            elseif mounted then
                ns.Store.Increment("distance_mounted", yards)
            else
                ns.Store.Increment("distance_foot", yards)
            end
        end
    end

    local zone = getCurrentZoneName()
    if zone then
        state.lastZone = zone
        ns.Store.IncrementMap("zones", zone, step)
    end

    refreshUIIfOpen()
end

local function installHooks()
    if hooksInstalled or type(hooksecurefunc) ~= "function" then
        return
    end
    hooksInstalled = true
    if type(JumpOrAscendStart) == "function" then
        hooksecurefunc("JumpOrAscendStart", Tracker.OnJump)
    end
    if type(DoEmote) == "function" then
        hooksecurefunc("DoEmote", Tracker.OnEmote)
    end
    if type(ReloadUI) == "function" then
        hooksecurefunc("ReloadUI", Tracker.OnReload)
    end
    if type(RepairAllItems) == "function" then
        hooksecurefunc("RepairAllItems", Tracker.OnRepair)
    end
    if type(TakeTaxiNode) == "function" then
        hooksecurefunc("TakeTaxiNode", Tracker.OnTakeTaxi)
    end
    if type(_G["ToggleAllBags"]) == "function" then
        hooksecurefunc("ToggleAllBags", Tracker.OnOpenBags)
    end
    if type(_G["OpenAllBags"]) == "function" then
        hooksecurefunc("OpenAllBags", Tracker.OnOpenBags)
    end
    if type(_G["ToggleBackpack"]) == "function" then
        hooksecurefunc("ToggleBackpack", Tracker.OnOpenBags)
    end
    if type(_G["ToggleWorldMap"]) == "function" then
        hooksecurefunc("ToggleWorldMap", Tracker.OnOpenMap)
    end
    if C_Container and type(C_Container.UseContainerItem) == "function" then
        hooksecurefunc(C_Container, "UseContainerItem", Tracker.OnVendorItem)
    end
end

function Tracker.Init()
    if initialized then
        return
    end
    initialized = true

    state.inCombat = safeBool(InCombatLockdown)
    state.combatElapsed = 0
    state.dippedLowHp = false
    state.deathlessElapsed = 0
    state.killStreak = 0
    state.wasDead = safeBool(UnitIsDeadOrGhost, "player")
    state.atMerchant = false
    state.isFishing = false
    state.fishingEndedAt = 0
    state.lastBagsOpenAt = -1
    state.lastMoney = safeNumber(GetMoney)
    state.lastZone = getCurrentZoneName()
    state.lastInstance = nil
    state.currentLevel = safeNumber(UnitLevel, "player")
    state.levelElapsed = 0
    state.questTurnedInIds = {}
    state.airborneJumpCounted = false

    if state.lastMoney and state.lastMoney > 0 then
        ns.Store.RecordMax("peak_gold", state.lastMoney)
    end

    ns.Store.Increment("logins", 1)

    if not eventFrame and type(CreateFrame) == "function" then
        eventFrame = CreateFrame("Frame")
        for i = 1, #TRACKED_EVENTS do
            pcall(eventFrame.RegisterEvent, eventFrame, TRACKED_EVENTS[i])
        end
        eventFrame:SetScript("OnEvent", function(_, event, ...)
            Tracker.OnEvent(event, ...)
        end)
    end

    installHooks()

    if not ticker and C_Timer and type(C_Timer.NewTicker) == "function" then
        ticker = C_Timer.NewTicker(1, function()
            Tracker.OnTick(1)
        end)
    end
end

function Tracker.Shutdown()
    if ticker and type(ticker.Cancel) == "function" then
        ticker:Cancel()
    end
    ticker = nil
    if eventFrame then
        if type(eventFrame.UnregisterAllEvents) == "function" then
            eventFrame:UnregisterAllEvents()
        end
        if type(eventFrame.SetScript) == "function" then
            eventFrame:SetScript("OnUpdate", nil)
        end
    end
    initialized = false
end

---@return table
function Tracker.GetState()
    return state
end
