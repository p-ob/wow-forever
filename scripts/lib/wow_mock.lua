---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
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
    inInstanceGroup = false,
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
    state.inInstanceGroup = false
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
    _G.SlashCmdList = {}
    _G.DEFAULT_CHAT_FRAME = {
        messages = {},
        GetID = function() return 1 end,
        AddMessage = function(self, msg)
            table.insert(self.messages, msg)
        end,
    }
    state.frames = {}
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
    _G.IsInGroup = function(category)
        if category == 2 then
            return state.inInstanceGroup and true or false
        end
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
    _G.C_FriendList = nil
    _G.C_BattleNet = nil
    _G.C_PartyInfo = nil
    _G.C_ChatInfo = nil
    _G.C_RecentAllies = nil
    _G.C_GuildInfo = nil
    _G.C_LootHistory = nil
    _G.C_VoiceChat = nil
    _G.PlayerLocation = nil
    _G.Enum = nil
    _G.BNGetNumFriends = nil
    _G.BNet_GetBNetIDAccount = nil
    _G.GetChannelList = nil
    _G.GetChatWindowMessages = nil
    _G.AddChatWindowMessages = nil
    _G.AddChatWindowChannel = nil
    _G.JoinPermanentChannel = nil
    _G.JoinChannelByName = nil
    _G.ChatEdit_DeactivateChat = nil
    _G.IsInGuild = nil
    _G.UnitIsGroupLeader = nil
    _G.UnitIsGroupAssistant = nil
    _G.GetLootThreshold = nil
    _G.SetLootThreshold = nil
    _G.ResetInstances = nil
    _G.SetRaidTarget = nil
    _G.CanInspect = nil
    _G.InspectUnit = nil
    _G.ToggleCharacter = nil
    _G.UnitLevel = nil
    _G.NUM_CHAT_WINDOWS = nil
    _G.ChatFrame1 = nil

    _G.CreateFrame = function(frameType, name, parent, template)
        local frame = {
            frameType = frameType,
            name = name,
            parent = parent,
            template = template,
            events = {},
            scripts = {},
        }
        function frame:RegisterEvent(ev)
            self.events[ev] = true
        end
        function frame:UnregisterEvent(ev)
            self.events[ev] = nil
        end
        function frame:SetScript(scriptType, fn)
            self.scripts[scriptType] = fn
        end
        function frame:GetScript(scriptType)
            return self.scripts[scriptType]
        end
        table.insert(state.frames, frame)
        return frame
    end
end

---Dispatches a WoW event to all mocked frames registered for that event.
function Mock.FireEvent(event, ...)
    for i = 1, #state.frames do
        local f = state.frames[i]
        if f.events[event] and f.scripts["OnEvent"] then
            f.scripts["OnEvent"](f, event, ...)
        end
    end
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
        "Core/Constants.lua",
        "Core/Util.lua",
        "Core/Store.lua",
        "Core/Retention.lua",
        "Core/Migrations.lua",
        "Settings/Store.lua",
        "Analytics/Store.lua",
        "Chat/Store.lua",
        "Chat/Party/Store.lua",
        "Chat/Party/LootStore.lua",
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

---Loads Yapper's Actions modules into an existing namespace (or a fresh core namespace).
function Mock.LoadYapperActions(ns)
    ns = ns or Mock.LoadYapperCore()
    local base = "addons/Yapper/src/"
    local files = {
        "Social/PlayerActions.lua",
        "Social/Presence.lua",
        "Friends/Actions.lua",
        "Chat/Party/Actions.lua",
        "Chat/Party/Voice.lua",
        "Chat/Party/Stats.lua",
        "Chat/Actions.lua",
        "Chat/BlizzardChat.lua",
    }
    for i = 1, #files do
        Mock.LoadModule(base .. files[i], "Yapper", ns)
    end
    return ns
end

---Loads Yapper's Chat UI modules (Widgets + Window/Sidebar/Messages) without creating frames.
function Mock.LoadYapperChatUI(ns)
    ns = ns or Mock.LoadYapperActions()
    local base = "addons/Yapper/src/"
    local files = {
        "UI/Widgets.lua",
        "Chat/Window.lua",
        "Chat/Sidebar.lua",
        "Chat/SidebarMenus.lua",
        "Chat/Messages.lua",
        "Chat/Party/PartyBar.lua",
    }
    for i = 1, #files do
        Mock.LoadModule(base .. files[i], "Yapper", ns)
    end
    return ns
end

return Mock
