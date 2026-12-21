---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiLoadoutModule
---@diagnostic disable-next-line: missing-fields
local Loadout = {}
ns.Loadout = Loadout

local Safe = POBCore.Safe

local RANGED_WEAPON_SUBCLASSES = {
    [2] = true,  -- Bows
    [3] = true,  -- Guns
    [18] = true, -- Crossbows
}

---Determines the companion's role- and gear-correlated combat outfit from player role, class, and equipped weapons.
---@param info? table
---@return AzerotchiReactionId
function Loadout.Resolve(info)
    info = info or {}
    local role = info.role
    local cls = info.classFile

    if info.offEquipLoc == "INVTYPE_SHIELD" or (info.offClassID == 4 and info.offSubClassID == 6) or role == "TANK" then
        return "combat_tank"
    end
    if role == "HEALER" then
        return "combat_healer"
    end
    if cls == "HUNTER" or (info.rangedClassID == 2 and RANGED_WEAPON_SUBCLASSES[info.rangedSubClassID]) then
        return "combat_hunter"
    end
    if info.mainClassID == 2 and info.offClassID == 2 then
        return "combat_dualwield"
    end
    if info.mainSubClassID == 10 or info.offEquipLoc == "INVTYPE_HOLDABLE" then
        if cls == "PRIEST" then
            return "combat_healer"
        end
        return "combat_caster"
    end
    if info.mainEquipLoc == "INVTYPE_2HWEAPON" then
        return "combat_twohand"
    end
    if cls == "MAGE" or cls == "WARLOCK" then
        return "combat_caster"
    elseif cls == "PRIEST" then
        return "combat_healer"
    elseif cls == "ROGUE" then
        return "combat_dualwield"
    elseif cls == "DRUID" or cls == "SHAMAN" then
        return "combat_caster"
    end
    return "combat_twohand"
end

---@param slotId integer
---@return number? classID, number? subClassID, string? equipLoc
local function inspectEquippedSlot(slotId)
    if type(GetInventoryItemID) ~= "function" then
        return nil, nil, nil
    end
    local okId, itemID = pcall(GetInventoryItemID, "player", slotId)
    if not okId or Safe.IsSecret(itemID) or type(itemID) ~= "number" then
        return nil, nil, nil
    end
    if type(C_Item) == "table" and type(C_Item.GetItemInfoInstant) == "function" then
        local okInfo, _, _, _, equipLoc, _, classID, subClassID = pcall(C_Item.GetItemInfoInstant, itemID)
        if okInfo and not Safe.IsSecret(classID) and not Safe.IsSecret(subClassID) and not Safe.IsSecret(equipLoc) then
            return classID, subClassID, equipLoc
        end
    end
    return nil, nil, nil
end

---Inspects the player's current role, class, and equipped weapons (secret-safe).
---@return AzerotchiReactionId
function Loadout.InspectPlayer()
    local role = nil
    if type(UnitGroupRolesAssigned) == "function" then
        local okR, r = pcall(UnitGroupRolesAssigned, "player")
        if okR and not Safe.IsSecret(r) and type(r) == "string" and r ~= "NONE" then
            role = r
        end
    end

    local classFile = nil
    if type(UnitClass) == "function" then
        local okC, _, cf = pcall(UnitClass, "player")
        if okC and not Safe.IsSecret(cf) and type(cf) == "string" then
            classFile = cf
        end
    end

    local mainClassID, mainSubClassID, mainEquipLoc = inspectEquippedSlot(16)
    local offClassID, offSubClassID, offEquipLoc = inspectEquippedSlot(17)
    local rangedClassID, rangedSubClassID = inspectEquippedSlot(18)

    return Loadout.Resolve({
        role = role,
        classFile = classFile,
        mainClassID = mainClassID,
        mainSubClassID = mainSubClassID,
        mainEquipLoc = mainEquipLoc,
        offClassID = offClassID,
        offSubClassID = offSubClassID,
        offEquipLoc = offEquipLoc,
        rangedClassID = rangedClassID,
        rangedSubClassID = rangedSubClassID,
    })
end
