---@diagnostic disable: undefined-global
-- Minimal WoW: Forever Lua 5.1 runtime mock for offline unit testing.
local Mock = {}

local state = {
    now = 1795920000,
    realm = "Camelot",
    playerName = "Aria",
    playerFullName = "Aria Thornfield",
    playerGuid = "Player-1001-0000AAAA",
    playerClass = "PALADIN",
    playerRace = "Scourge",
    playerSex = 2,
    inGroup = false,
    inRaid = false,
    inInstance = false,
    instanceType = "none",
    instanceName = "",
    zoneName = "Orgrimmar",
    showTimestamps = "%H:%M ",
    units = {},
    guidInfo = {},
}

function Mock.Reset()
    state.now = 1795920000
    state.realm = "Camelot"
    state.playerName = "Aria"
    state.playerFullName = "Aria Thornfield"
    state.playerGuid = "Player-1001-0000AAAA"
    state.playerClass = "PALADIN"
    state.playerRace = "Scourge"
    state.playerSex = 2
    state.inGroup = false
    state.inRaid = false
    state.inInstance = false
    state.instanceType = "none"
    state.instanceName = ""
    state.zoneName = "Orgrimmar"
    state.showTimestamps = "%H:%M "
    state.units = {}
    state.guidInfo = {}
    state.guidInfo[state.playerGuid] = {
        "Paladin", "PALADIN", "Undead", "Scourge", 2, "Aria Thornfield", "Camelot"
    }
    _G.YapperDB = nil
    Mock.InstallGlobals()
end

function Mock.SetState(overrides)
    for k, v in pairs(overrides) do
        state[k] = v
    end
end

function Mock.GetState()
    return state
end

function Mock.SetUnit(unit, info)
    state.units[unit] = info
end

function Mock.SetGuidInfo(guid, locClass, engClass, locRace, engRace, sex, name, realm)
    state.guidInfo[guid] = { locClass, engClass, locRace, engRace, sex, name, realm }
end

function Mock.InstallGlobals()
    _G.time = function()
        return state.now
    end
    _G.date = function(fmt, ts)
        return os.date(fmt, ts or state.now)
    end
    _G.GetTime = function()
        return state.now
    end
    _G.GetRealmName = function()
        return state.realm
    end
    _G.UnitGUID = function(unit)
        if unit == "player" then
            return state.playerGuid
        end
        local u = state.units[unit]
        return u and u.guid or nil
    end
    _G.UnitName = function(unit)
        if unit == "player" then
            return state.playerName, nil
        end
        local u = state.units[unit]
        if not u then
            return nil, nil
        end
        return u.name, u.realm
    end
    _G.UnitClass = function(unit)
        if unit == "player" then
            return state.playerClass, state.playerClass
        end
        local u = state.units[unit]
        if not u then
            return nil, nil
        end
        return u.class, u.class
    end
    _G.UnitExists = function(unit)
        if unit == "player" then
            return true
        end
        return state.units[unit] ~= nil
    end
    _G.UnitIsConnected = function(unit)
        if unit == "player" then
            return true
        end
        local u = state.units[unit]
        if not u then
            return false
        end
        if u.connected == false or u.offline == true then
            return false
        end
        return true
    end
    _G.IsInGroup = function()
        return state.inGroup or state.inRaid
    end
    _G.IsInRaid = function()
        return state.inRaid
    end
    _G.IsInInstance = function()
        return state.inInstance, state.instanceType
    end
    _G.GetInstanceInfo = function()
        return state.instanceName
    end
    _G.GetRealZoneText = function()
        return state.zoneName
    end
    _G.GetZoneText = function()
        return state.zoneName
    end
    _G.GetPlayerInfoByGUID = function(guid)
        local g = state.guidInfo[guid]
        if not g then
            return nil
        end
        return unpack(g)
    end
    _G.Ambiguate = function(name)
        -- Emulate WoW Ambiguate("Name-Realm", "short"): strip own realm only
        local n, r = tostring(name):match("^([^%-]+)%-(.+)$")
        if n and r then
            local cleanR = r:gsub("%s+", "")
            if cleanR:lower() == state.realm:lower() then
                return n
            end
            return n .. "-" .. cleanR
        end
        return tostring(name)
    end
    _G.hasanysecretvalues = function()
        return false
    end
    _G.issecretvalue = function()
        return false
    end
    _G.C_Timer = {
        After = function() end,
    }
    _G.C_CVar = {
        GetCVar = function(name)
            if name == "showTimestamps" then
                return state.showTimestamps
            end
            return nil
        end,
    }
    _G.GetChatTimestampFormat = function()
        if state.showTimestamps and state.showTimestamps ~= "none" then
            return state.showTimestamps
        end
        return nil
    end
    _G.C_ClassColor = nil
    _G.RAID_CLASS_COLORS = nil
end

---Loads a WoW addon module file with `(addonName, ns)` varargs.
function Mock.LoadModule(path, addonName, ns)
    local chunk, err = loadfile(path)
    if not chunk then
        error("Failed to compile " .. path .. ": " .. tostring(err))
    end
    return chunk(addonName, ns)
end

---Creates a fresh Yapper namespace loaded with Constants, Util, and Store (plus optional split modules).
function Mock.LoadYapperCore()
    local ns = {}
    local base = "addons/Yapper/src/"
    local files = {
        "Constants.lua",
        "Util.lua",
        "Store/Core.lua",
        "Store/Settings.lua",
        "Store/Analytics.lua",
        "Store/Chat.lua",
        "Store/Party.lua",
    }
    for i = 1, #files do
        local f = io.open(base .. files[i], "r")
        if f then
            f:close()
            Mock.LoadModule(base .. files[i], "Yapper", ns)
        end
    end
    return ns
end

return Mock
