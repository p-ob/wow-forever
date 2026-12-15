local _, ns = ...
---@type string, HarvesterNS

local Recorder = {}
ns.Recorder = Recorder

local Safe = POBCore.Safe

---@type { category: HarvesterCategory, name: string, castGUID?: string, timestamp: number }?
local pendingGather = nil

---@type string
local lastTooltipName = ""
---@type number
local lastTooltipTime = 0
---@type boolean
local lastTooltipIsItem = false

local function nowSec()
    return Safe.TryNumber(GetTime) or 0
end

local function isTooltipShowingItem()
    if not GameTooltip or not GameTooltip.GetItem then
        return false
    end
    local okItem, itemName, itemLink = Safe.TryCall(GameTooltip.GetItem, GameTooltip)
    if okItem and ((type(itemLink) == "string" and itemLink ~= "") or (type(itemName) == "string" and itemName ~= "")) then
        return true
    end
    return false
end

local function hasBagItemNamed(targetLower)
    if not C_Container or type(C_Container.GetContainerNumSlots) ~= "function" or type(C_Container.GetContainerItemInfo) ~= "function" then
        return false
    end
    for bag = 0, 4 do
        local slots = Safe.TryNumber(C_Container.GetContainerNumSlots, bag) or 0
        for slot = 1, slots do
            local okInfo, info = Safe.TryCall(C_Container.GetContainerItemInfo, bag, slot)
            if okInfo and type(info) == "table" then
                local itemName = ns.Util.SafeStr(info.itemName, "")
                if itemName == "" then
                    local link = ns.Util.SafeStr(info.hyperlink, "")
                    if link ~= "" then
                        itemName = string.match(link, "%[(.-)%]") or ""
                    end
                end
                if itemName ~= "" and string.lower(ns.Util.Trim(itemName)) == targetLower then
                    return true
                end
            end
        end
    end
    return false
end

local function isInventoryItemTarget(nodeName)
    local clean = ns.Util.Trim(ns.Util.SafeStr(nodeName, ""))
    if clean == "" then
        return false
    end
    local lower = string.lower(clean)
    if lastTooltipIsItem and (nowSec() - lastTooltipTime) <= 8 and string.lower(lastTooltipName) == lower then
        return true
    end
    if isTooltipShowingItem() then
        local line = _G["GameTooltipTextLeft1"]
        local ok, raw = Safe.TryCall(line and line.GetText, line)
        if ok and type(raw) == "string" and string.lower(ns.Util.Trim(raw)) == lower then
            return true
        end
    end
    return hasBagItemNamed(lower)
end

function Recorder.CaptureTooltipName()
    local line = _G["GameTooltipTextLeft1"]
    local ok, raw = Safe.TryCall(line and line.GetText, line)
    if ok and type(raw) == "string" and raw ~= "" then
        local clean = ns.Util.Trim(raw)
        if clean ~= "" then
            lastTooltipName = clean
            lastTooltipTime = nowSec()
            lastTooltipIsItem = isTooltipShowingItem()
        end
    end
end

function Recorder.ResetPending()
    pendingGather = nil
    lastTooltipIsItem = false
end

local function recordAtPlayerPosition(category, rawName, gathered)
    local rawMapID = Safe.TryNumber(C_Map and C_Map.GetBestMapForUnit, "player")
    if not rawMapID then
        return
    end
    local mapID = math.floor(rawMapID)
    local okPos, pos = Safe.TryCall(C_Map and C_Map.GetPlayerMapPosition, mapID, "player")
    if not okPos or type(pos) ~= "table" then
        return
    end
    local okXY, x, y = Safe.TryCall(pos.GetXY, pos)
    if not okXY or not x or not y or (x == 0 and y == 0) then
        return
    end

    local resolvedCat, resolvedName, icon = ns.Catalog.ResolveNode(rawName, category)
    if not resolvedCat then
        return
    end

    local isGathered = gathered ~= false
    local node, isNew, addedVariant = ns.Store.RecordNode(mapID, x, y, resolvedName, resolvedCat, icon, { gathered = isGathered })
    ns.Store.MarkVisited(node.id)
    if (isNew or addedVariant or isGathered) and ns.Share and ns.Share.BroadcastNode then
        ns.Share.BroadcastNode(node, resolvedName)
    end
    if ns.RefreshAll then
        ns.RefreshAll()
    end
end

function Recorder.OnSpellCastSent(unit, target, castGUID, spellID)
    if unit ~= "player" then
        return
    end
    local safeSpellID = ns.Util.SafeNum(spellID, 0)
    local spellCat = ns.Catalog.CategoryFromSpell(safeSpellID > 0 and safeSpellID or nil, nil)
    if not spellCat then
        return
    end

    -- Clear any prior pending gather so a rejected or newer cast can never complete a stale one.
    pendingGather = nil

    local nodeName = ns.Util.Trim(ns.Util.SafeStr(target, ""))
    if nodeName == "" and (nowSec() - lastTooltipTime) <= 5 then
        nodeName = lastTooltipName
    end

    -- For Fishing, only record if hovering/casting at a recognized fishing pool/school/wreckage
    -- (so open-water fishing doesn't pollute the map with generic nodes).
    if spellCat == "fishing" then
        local catFromName = ns.Catalog.ResolveNode(nodeName, nil)
        if catFromName ~= "fishing" then
            return
        end
    end

    -- For Opening / Pick Lock (treasure), only record world chests/footlockers (skip inventory items).
    if spellCat == "treasure" then
        if isInventoryItemTarget(nodeName) then
            return
        end
        local catFromName = ns.Catalog.ResolveNode(nodeName, nil)
        if catFromName ~= "treasure" then
            return
        end
    end

    pendingGather = {
        category = spellCat,
        name = nodeName,
        castGUID = ns.Util.SafeStr(castGUID, ""),
        timestamp = nowSec(),
    }

    -- Fishing casts don't always wait for SPELLCAST_SUCCEEDED on pool start; record immediately if pool identified.
    if spellCat == "fishing" then
        recordAtPlayerPosition(spellCat, nodeName)
        pendingGather = nil
    end
end

function Recorder.OnSpellCastSucceeded(unit, castGUID, spellID)
    if unit ~= "player" then
        return
    end

    local safeSpellID = ns.Util.SafeNum(spellID, 0)
    local spellCat = ns.Catalog.CategoryFromSpell(safeSpellID > 0 and safeSpellID or nil, nil)
    local safeGUID = ns.Util.SafeStr(castGUID, "")

    if pendingGather then
        local hasBothGuids = pendingGather.castGUID ~= "" and safeGUID ~= ""
        local sameCast
        if hasBothGuids then
            sameCast = (pendingGather.castGUID == safeGUID)
        else
            sameCast = (spellCat == pendingGather.category and (nowSec() - pendingGather.timestamp) <= 10)
        end
        if sameCast then
            recordAtPlayerPosition(pendingGather.category, pendingGather.name)
            pendingGather = nil
            return
        end
    end

    -- Fallback if SENT was missed but SUCCEEDED fired for Mining/Herbalism.
    if spellCat == "mining" or spellCat == "herbalism" then
        local nodeName = ((nowSec() - lastTooltipTime) <= 5) and lastTooltipName or ""
        recordAtPlayerPosition(spellCat, nodeName)
    end
end

local SKILL_ERROR_PATTERNS = {
    { pattern = "requires mining", category = "mining" },
    { pattern = "requires herbalism", category = "herbalism" },
    { pattern = "requires fishing", category = "fishing" },
    { pattern = "requires lockpicking", category = "treasure" },
}

---Automatically record a node when the player clicks it but their profession skill is too low.
function Recorder.OnUIErrorMessage(_, message)
    local msg = ns.Util.SafeStr(message, "")
    if msg == "" then
        return
    end
    local lower = string.lower(msg)
    local matchedCat = nil
    for i = 1, #SKILL_ERROR_PATTERNS do
        local rule = SKILL_ERROR_PATTERNS[i]
        if string.find(lower, rule.pattern, 1, true) then
            matchedCat = rule.category
            break
        end
    end
    if not matchedCat then
        return
    end

    Recorder.CaptureTooltipName()
    local nodeName = ((nowSec() - lastTooltipTime) <= 8) and lastTooltipName or ""
    -- For Lockpicking errors, only record recognized world chests/footlockers (skip locked doors and bag items).
    if matchedCat == "treasure" then
        if isInventoryItemTarget(nodeName) then
            return
        end
        if ns.Catalog.ResolveNode(nodeName, nil) ~= "treasure" then
            return
        end
    end
    recordAtPlayerPosition(matchedCat, nodeName, false)
end
