---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiProfessionsModule
---@diagnostic disable-next-line: missing-fields
local Professions = {}
ns.Professions = Professions

local Safe = POBCore.Safe

local DISENCHANT_SPELL_ID = 13262
Professions.DISENCHANT_SPELL_ID = DISENCHANT_SPELL_ID

-- Locale-independent gathering spell IDs (Mining, Herb Gathering/Herbalism, Skinning across Classic & wowf 1.60.1.71542).
local GATHER_SPELL_MAP = {
    -- Mining
    [2575] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [2576] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [2577] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [2578] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [2579] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [3564] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [10248] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [12560] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [13611] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [29354] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [32606] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [50310] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [74517] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [1235230] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [1240951] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [1240962] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [1240973] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    [1240986] = { reaction = "gather_mining", label = "Mining", reason = "Mined a gleaming ore vein" },
    -- Herbalism / Herb Gathering
    [2366] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [2368] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [2369] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [2371] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [3570] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [9134] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [11993] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [13614] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [28695] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [50300] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [74519] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [1235236] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [1240949] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [1240960] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [1240971] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    [1240984] = { reaction = "gather_herb", label = "Herbalism", reason = "Picked fresh Azerothian herbs" },
    -- Skinning
    [8613] = { reaction = "gather_skinning", label = "Skinning", reason = "Prepared a fresh leather hide" },
    [8617] = { reaction = "gather_skinning", label = "Skinning", reason = "Prepared a fresh leather hide" },
    [8618] = { reaction = "gather_skinning", label = "Skinning", reason = "Prepared a fresh leather hide" },
    [10768] = { reaction = "gather_skinning", label = "Skinning", reason = "Prepared a fresh leather hide" },
    [13697] = { reaction = "gather_skinning", label = "Skinning", reason = "Prepared a fresh leather hide" },
    [32678] = { reaction = "gather_skinning", label = "Skinning", reason = "Prepared a fresh leather hide" },
    [50305] = { reaction = "gather_skinning", label = "Skinning", reason = "Prepared a fresh leather hide" },
    [74522] = { reaction = "gather_skinning", label = "Skinning", reason = "Prepared a fresh leather hide" },
    [1240952] = { reaction = "gather_skinning", label = "Skinning", reason = "Prepared a fresh leather hide" },
    [1240963] = { reaction = "gather_skinning", label = "Skinning", reason = "Prepared a fresh leather hide" },
    [1240974] = { reaction = "gather_skinning", label = "Skinning", reason = "Prepared a fresh leather hide" },
    [1240987] = { reaction = "gather_skinning", label = "Skinning", reason = "Prepared a fresh leather hide" },
    [1248530] = { reaction = "gather_skinning", label = "Skinning", reason = "Prepared a fresh leather hide" },
}

-- Locale-independent WoW SkillLine IDs for crafting professions (excludes field gathering).
local CRAFT_SKILLLINE_MAP = {
    [164] = { reaction = "craft_smith", label = "Blacksmithing", reason = "Hammered away at the anvil" },
    [186] = { reaction = "craft_smith", label = "Smelting", reason = "Smelted ingots at the forge" },
    [197] = { reaction = "craft_tailor", label = "Tailoring", reason = "Stitched up something cozy" },
    [165] = { reaction = "craft_tailor", label = "Leatherworking", reason = "Worked leather at the bench" },
    [129] = { reaction = "craft_tailor", label = "First Aid", reason = "Rolled crisp bandages" },
    [171] = { reaction = "craft_alchemy", label = "Alchemy", reason = "Brewed a bubbling concoction" },
    [185] = { reaction = "craft_cooking", label = "Cooking", reason = "Simmered a hearty dish" },
    [202] = { reaction = "craft_engineer", label = "Engineering", reason = "Tinkered with brass gears" },
    [755] = { reaction = "craft_engineer", label = "Jewelcrafting", reason = "Cut sparkling gems" },
    [333] = { reaction = "craft_enchant", label = "Enchanting", reason = "Wove arcane runes" },
    [773] = { reaction = "craft_enchant", label = "Inscription", reason = "Inscribed glowing glyphs" },
}

---@param profEnum any
---@return { reaction: AzerotchiReactionId, label: string, reason: string }?
local function matchProfessionEnum(profEnum)
    if Safe.IsSecret(profEnum) or type(profEnum) ~= "number" or type(Enum) ~= "table" or type(Enum.Profession) ~= "table" then
        return nil
    end
    local P = Enum.Profession
    if profEnum == P.Blacksmithing then return CRAFT_SKILLLINE_MAP[164] end
    if profEnum == P.Mining then return CRAFT_SKILLLINE_MAP[186] end
    if profEnum == P.Tailoring then return CRAFT_SKILLLINE_MAP[197] end
    if profEnum == P.Leatherworking then return CRAFT_SKILLLINE_MAP[165] end
    if profEnum == P.FirstAid then return CRAFT_SKILLLINE_MAP[129] end
    if profEnum == P.Alchemy then return CRAFT_SKILLLINE_MAP[171] end
    if profEnum == P.Cooking then return CRAFT_SKILLLINE_MAP[185] end
    if profEnum == P.Engineering then return CRAFT_SKILLLINE_MAP[202] end
    if profEnum == P.Jewelcrafting then return CRAFT_SKILLLINE_MAP[755] end
    if profEnum == P.Enchanting then return CRAFT_SKILLLINE_MAP[333] end
    if profEnum == P.Inscription then return CRAFT_SKILLLINE_MAP[773] end
    return nil
end

---@param name string
---@return AzerotchiReactionId? reactionId
---@return string? label
---@return string? reason
local function matchProfessionText(name)
    local lower = string.lower(name)
    if string.find(lower, "blacksmith", 1, true) then
        return "craft_smith", "Blacksmithing", "Hammered away at the anvil"
    elseif string.find(lower, "smelt", 1, true) then
        return "craft_smith", "Smelting", "Smelted ingots at the forge"
    elseif string.find(lower, "tailor", 1, true) then
        return "craft_tailor", "Tailoring", "Stitched up something cozy"
    elseif string.find(lower, "leatherwork", 1, true) then
        return "craft_tailor", "Leatherworking", "Worked leather at the bench"
    elseif string.find(lower, "first aid", 1, true) or string.find(lower, "bandage", 1, true) then
        return "craft_tailor", "First Aid", "Rolled crisp bandages"
    elseif string.find(lower, "alchem", 1, true) then
        return "craft_alchemy", "Alchemy", "Brewed a bubbling concoction"
    elseif string.find(lower, "cook", 1, true) then
        return "craft_cooking", "Cooking", "Simmered a hearty dish"
    elseif string.find(lower, "engineer", 1, true) then
        return "craft_engineer", "Engineering", "Tinkered with brass gears"
    elseif string.find(lower, "jewelcraft", 1, true) or string.find(lower, "prospecting", 1, true) then
        return "craft_engineer", "Jewelcrafting", "Cut sparkling gems"
    elseif string.find(lower, "disenchant", 1, true) then
        return "craft_enchant", "Disenchanting", "Unraveled arcane dust"
    elseif string.find(lower, "enchant", 1, true) or string.find(lower, "runeforg", 1, true) then
        return "craft_enchant", "Enchanting", "Wove arcane runes"
    elseif string.find(lower, "inscript", 1, true) or string.find(lower, "milling", 1, true) then
        return "craft_enchant", "Inscription", "Inscribed glowing glyphs"
    end
    return nil, nil, nil
end

---@param info any
---@return AzerotchiReactionId? reactionId
---@return string? label
---@return string? reason
local function matchProfessionInfoTable(info)
    if Safe.IsSecret(info) or type(info) ~= "table" then
        return nil, nil, nil
    end
    local pName = info.parentProfessionName or info.professionName
    local safeName = (not Safe.IsSecret(pName) and type(pName) == "string" and pName ~= "") and pName or nil
    local entry = matchProfessionEnum(info.profession)
    if not entry then
        local parentId = info.parentProfessionID
        local profId = info.professionID
        if not Safe.IsSecret(parentId) and type(parentId) == "number" then
            entry = CRAFT_SKILLLINE_MAP[parentId]
        end
        if not entry and not Safe.IsSecret(profId) and type(profId) == "number" then
            entry = CRAFT_SKILLLINE_MAP[profId]
        end
    end
    if entry then
        return entry.reaction, safeName or entry.label, entry.reason
    end
    if safeName then
        return matchProfessionText(safeName)
    end
    return nil, nil, nil
end

---Strictly checks whether `spellID` is a known crafting recipe via C_TradeSkillUI.GetProfessionInfoByRecipeID
---(plus the explicit Disenchant exception), without falling back to open profession windows or spell-name substrings.
---@param spellID? any
---@return AzerotchiReactionId? reactionId
---@return string? label
---@return string? reason
function Professions.ResolveRecipeCrafting(spellID)
    if Safe.IsSecret(spellID) or type(spellID) ~= "number" then
        return nil, nil, nil
    end
    if spellID == DISENCHANT_SPELL_ID then
        return "craft_enchant", "Disenchanting", "Unraveled arcane dust"
    end
    if type(C_TradeSkillUI) == "table" and type(C_TradeSkillUI.GetProfessionInfoByRecipeID) == "function" then
        local ok, info = pcall(C_TradeSkillUI.GetProfessionInfoByRecipeID, spellID)
        if ok then
            local r, l, reason = matchProfessionInfoTable(info)
            if r then return r, l, reason end
        end
    end
    return nil, nil, nil
end

---Resolves a crafting profession reaction from recipe spellID, open profession info/name, or spell name (secret-safe, locale-independent).
---@param spellID? any
---@param profOverride? any
---@param spellNameOverride? any
---@return AzerotchiReactionId? reactionId
---@return string? label
---@return string? reason
function Professions.ResolveCrafting(spellID, profOverride, spellNameOverride)
    if not Safe.IsSecret(spellID) and type(spellID) == "number" then
        if spellID == DISENCHANT_SPELL_ID then
            return "craft_enchant", "Disenchanting", "Unraveled arcane dust"
        end
        if type(C_TradeSkillUI) == "table" and type(C_TradeSkillUI.GetProfessionInfoByRecipeID) == "function" then
            local ok, info = pcall(C_TradeSkillUI.GetProfessionInfoByRecipeID, spellID)
            if ok then
                local r, l, reason = matchProfessionInfoTable(info)
                if r then return r, l, reason end
            end
        end
    end
    if type(profOverride) == "table" then
        local r, l, reason = matchProfessionInfoTable(profOverride)
        if r then return r, l, reason end
    elseif not Safe.IsSecret(profOverride) and type(profOverride) == "string" and profOverride ~= "" then
        local r, l, reason = matchProfessionText(profOverride)
        if r then return r, l, reason end
    end
    local sName = nil
    if not Safe.IsSecret(spellNameOverride) and type(spellNameOverride) == "string" and spellNameOverride ~= "" then
        sName = spellNameOverride
    elseif not Safe.IsSecret(spellID) and type(spellID) == "number" and type(C_Spell) == "table" and type(C_Spell.GetSpellInfo) == "function" then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        if ok and not Safe.IsSecret(info) and type(info) == "table" and not Safe.IsSecret(info.name) and type(info.name) == "string" then
            sName = info.name
        end
    end
    if sName then
        local r, l, reason = matchProfessionText(sName)
        if r then return r, l, reason end
    end
    return nil, nil, nil
end

---Resolves a gathering/harvesting reaction (Mining, Herbalism, Skinning) from spellID or spell name (secret-safe, locale-independent).
---@param spellID? any
---@param spellNameOverride? any
---@return AzerotchiReactionId? reactionId
---@return string? label
---@return string? reason
function Professions.ResolveGathering(spellID, spellNameOverride)
    if not Safe.IsSecret(spellID) and type(spellID) == "number" then
        local entry = GATHER_SPELL_MAP[spellID]
        if entry then
            return entry.reaction, entry.label, entry.reason
        end
    end
    local sName = nil
    if not Safe.IsSecret(spellNameOverride) and type(spellNameOverride) == "string" and spellNameOverride ~= "" then
        sName = spellNameOverride
    elseif not Safe.IsSecret(spellID) and type(spellID) == "number" and type(C_Spell) == "table" and type(C_Spell.GetSpellInfo) == "function" then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        if ok and not Safe.IsSecret(info) and type(info) == "table" and not Safe.IsSecret(info.name) and type(info.name) == "string" then
            sName = info.name
        end
    end
    if sName then
        local lower = string.lower(sName)
        if string.find(lower, "mining", 1, true) then
            return "gather_mining", "Mining", "Mined a gleaming ore vein"
        elseif string.find(lower, "herb gathering", 1, true) or string.find(lower, "herbalism", 1, true) then
            return "gather_herb", "Herbalism", "Picked fresh Azerothian herbs"
        elseif string.find(lower, "skinning", 1, true) then
            return "gather_skinning", "Skinning", "Prepared a fresh leather hide"
        end
    end
    return nil, nil, nil
end

---@return table?
function Professions.ReadOpenProfessionInfo()
    if type(C_TradeSkillUI) == "table" and type(C_TradeSkillUI.GetBaseProfessionInfo) == "function" then
        local ok, info = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
        if ok and not Safe.IsSecret(info) and type(info) == "table" then
            return info
        end
    end
    return nil
end
