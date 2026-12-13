local _, ns = ...
---@type string, HarvesterNS

local Professions = {}
ns.Professions = Professions

-- Classic / Forever profession skillLine IDs (fallback to localized name match).
local SKILL_LINE_TO_CATEGORY = {
    [186] = "mining",
    [182] = "herbalism",
    [356] = "fishing",
}

local NAME_TO_CATEGORY = {
    ["mining"] = "mining",
    ["herbalism"] = "herbalism",
    ["fishing"] = "fishing",
}

local TRACKING_RULES = {
    { category = "mining", pattern = "find minerals", label = "Find Minerals" },
    { category = "herbalism", pattern = "find herbs", label = "Find Herbs" },
    { category = "fishing", pattern = "find fish", label = "Find Fish" },
}

function Professions.GetState()
    ---@type HarvesterProfessionState
    local state = {
        mining = nil,
        herbalism = nil,
        fishing = nil,
        hasAny = false,
    }

    if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then
        return state
    end

    local p1, p2, arch, fish, cook = GetProfessions()
    local slots = { p1, p2, arch, fish, cook }
    for i = 1, 5 do
        local profIndex = slots[i]
        if profIndex then
            local name, _, skillLevel, _, _, _, skillLine = GetProfessionInfo(profIndex)
            local cat = skillLine and SKILL_LINE_TO_CATEGORY[skillLine] or nil
            if not cat and type(name) == "string" then
                cat = NAME_TO_CATEGORY[string.lower(name)]
            end
            if cat == "mining" then
                state.mining = skillLevel or 1
                state.hasAny = true
            elseif cat == "herbalism" then
                state.herbalism = skillLevel or 1
                state.hasAny = true
            elseif cat == "fishing" then
                state.fishing = skillLevel or 1
                state.hasAny = true
            end
        end
    end

    return state
end

function Professions.ShouldShowCategory(category, db, profState)
    local mode = (db and db.filterMode) or "auto"
    if mode == "all" then
        return true
    end
    if mode == "mining" or mode == "herbalism" or mode == "fishing" or mode == "treasure" then
        return category == mode
    end

    -- "auto": show categories matching active professions (plus treasure only if no gathering professions? No: keep auto strictly to active professions; if player has none, show all so addon isn't silently blank).
    local state = profState or Professions.GetState()
    if not state.hasAny then
        return true
    end
    if category == "mining" then
        return state.mining ~= nil
    elseif category == "herbalism" then
        return state.herbalism ~= nil
    elseif category == "fishing" then
        return state.fishing ~= nil
    elseif category == "treasure" then
        return false
    end
    return false
end

function Professions.GetMissingTrackings(profState)
    ---@type HarvesterMissingTracking[]
    local missing = {}
    if not C_Minimap or not C_Minimap.GetNumTrackingTypes or not C_Minimap.GetTrackingInfo then
        return missing
    end

    local state = profState or Professions.GetState()
    local count = C_Minimap.GetNumTrackingTypes() or 0
    for idx = 1, count do
        local info = C_Minimap.GetTrackingInfo(idx)
        if info and type(info.name) == "string" then
            local lower = string.lower(info.name)
            for r = 1, #TRACKING_RULES do
                local rule = TRACKING_RULES[r]
                if string.find(lower, rule.pattern, 1, true) then
                    local hasProf = state[rule.category] ~= nil
                    if hasProf and not info.active then
                        missing[#missing + 1] = {
                            category = rule.category,
                            label = info.name,
                            index = idx,
                            texture = info.texture,
                        }
                    end
                    break
                end
            end
        end
    end

    return missing
end

function Professions.EnableTracking(index)
    if C_Minimap and C_Minimap.SetTracking and index then
        C_Minimap.SetTracking(index, true)
        return true
    end
    return false
end

function Professions.EnableAllMissing()
    local missing = Professions.GetMissingTrackings()
    local enabled = 0
    for i = 1, #missing do
        if Professions.EnableTracking(missing[i].index) then
            enabled = enabled + 1
        end
    end
    return enabled
end
