---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field, undefined-field
local Mock = require("wow_mock")

local function loadAzerotchi(opts)
    opts = opts or {}
    local now = opts.now or 1700000000
    local printed = {}
    local tickerCount = 0

    _G.AzerotchiDB = nil
    _G.SlashCmdList = {}
    _G.DEFAULT_CHAT_FRAME = {
        AddMessage = function(_, msg)
            printed[#printed + 1] = tostring(msg)
        end,
    }
    _G.GetServerTime = function()
        return now
    end
    _G.GetTime = function()
        return now
    end
    _G.time = function()
        return now
    end
    _G.GetZoneText = nil
    _G.GetRealZoneText = nil
    _G.C_Map = nil
    _G.UnitLevel = nil
    _G.UnitName = function()
        return opts.playerName or "Aeloria"
    end
    _G.GetRealmName = function()
        return opts.realmName or "Forever"
    end
    _G.UnitRace = function()
        return opts.raceName or "Night Elf", opts.raceFile or "NightElf"
    end
    _G.UnitFactionGroup = function()
        return opts.faction or "Alliance"
    end
    _G.IsResting = function()
        return opts.resting == true
    end
    _G.C_Timer = {
        NewTicker = function(_, fn)
            tickerCount = tickerCount + 1
            return { fn = fn, Cancel = function() end }
        end,
    }

    local eventFrame = nil
    local namedFrames = {}
    local function makeMockTex()
        return {
            shown = true,
            alpha = 1,
            points = {},
            SetAllPoints = function(self) self.points = {} end,
            SetPoint = function(self, pt, rel, relPt, x, y)
                self.point = { pt, rel, relPt, x or 0, y or 0 }
                self.points[#self.points + 1] = self.point
            end,
            ClearAllPoints = function(self) self.points = {}; self.point = nil end,
            SetSize = function(self, w, h) self.width = w; self.height = h end,
            SetWidth = function(self, w) self.width = w end,
            SetHeight = function(self, h) self.height = h end,
            SetTexture = function(self, t, _, _, filter) self.texture = t; self.filterMode = filter end,
            SetTexCoord = function(self, u1, u2, v1, v2) self.uv = { u1, u2, v1, v2 } end,
            SetColorTexture = function(self, r, g, b, a) self.color = { r, g, b, a } end,
            SetVertexColor = function(self, r, g, b, a) self.vertexColor = { r, g, b, a or 1 } end,
            SetDesaturated = function(self, v) self.desaturated = (v == true) end,
            SetBlendMode = function() end,
            SetAlpha = function(self, a) self.alpha = a end,
            Show = function(self) self.shown = true end,
            Hide = function(self) self.shown = false end,
            SetShown = function(self, v) self.shown = v == true end,
            IsShown = function(self) return self.shown end,
        }
    end
    local function makeMockFS()
        return {
            text = "",
            shown = true,
            SetPoint = function() end,
            ClearAllPoints = function() end,
            SetJustifyH = function() end,
            SetText = function(self, t) self.text = tostring(t or "") end,
            Show = function(self) self.shown = true end,
            Hide = function(self) self.shown = false end,
            IsShown = function(self) return self.shown end,
        }
    end
    _G.UIParent = {}
    _G.GameTooltip = {
        SetOwner = function() end,
        SetText = function() end,
        AddLine = function() end,
        AddDoubleLine = function() end,
        Show = function() end,
        Hide = function() end,
    }
    _G.CreateFrame = function(_, name)
        local f = {
            name = name,
            shown = true,
            scale = 1,
            alpha = 1,
            mouseEnabled = true,
            moving = false,
            frameLevel = 1,
            frameStrata = "MEDIUM",
            toplevel = false,
            raiseCount = 0,
            text = "",
            events = {},
            unitEvents = {},
            scripts = {},
            RegisterEvent = function(self, ev) self.events[ev] = true end,
            RegisterUnitEvent = function(self, ev, u1, u2)
                self.events[ev] = true
                self.unitEvents[ev] = { u1, u2 }
            end,
            SetScript = function(self, s, fn) self.scripts[s] = fn end,
            SetSize = function() end,
            SetWidth = function() end,
            SetHeight = function() end,
            SetScale = function(self, sc) self.scale = sc end,
            SetAlpha = function(self, a) self.alpha = a end,
            SetFrameStrata = function(self, st) self.frameStrata = st end,
            SetToplevel = function(self, v) self.toplevel = v == true end,
            Raise = function(self) self.raiseCount = self.raiseCount + 1 end,
            SetFrameLevel = function(self, lvl) self.frameLevel = lvl end,
            GetFrameLevel = function(self) return self.frameLevel end,
            SetAllPoints = function() end,
            SetPoint = function() end,
            ClearAllPoints = function() end,
            GetPoint = function() return "CENTER", _G.UIParent, "CENTER", 0, 0 end,
            SetMovable = function() end,
            EnableMouse = function(self, v) self.mouseEnabled = v == true end,
            StartMoving = function(self) self.moving = true end,
            StopMovingOrSizing = function(self) self.moving = false end,
            SetClampedToScreen = function() end,
            RegisterForDrag = function() end,
            RegisterForClicks = function(self, ...) self.clickButtons = { ... } end,
            SetAutoFocus = function() end,
            SetMaxLetters = function() end,
            SetFontObject = function() end,
            GetText = function(self) return self.text end,
            SetText = function(self, t) self.text = tostring(t or "") end,
            ClearFocus = function() end,
            Show = function(self) self.shown = true end,
            Hide = function(self) self.shown = false end,
            SetShown = function(self, v) self.shown = v == true end,
            IsShown = function(self) return self.shown end,
            CreateTexture = function() return makeMockTex() end,
            CreateFontString = function() return makeMockFS() end,
        }
        if name then
            namedFrames[name] = f
            _G[name] = f
        end
        eventFrame = f
        return f
    end

    local ns = {}
    Mock.LoadModule("libs/POBCore/Safe.lua", "Azerotchi", ns)
    Mock.LoadModule("libs/POBCore/Identity.lua", "Azerotchi", ns)
    Mock.LoadModule("libs/POBCore/Version.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Core/Constants.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Core/Events.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Core/Species.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Core/Sim.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Core/Assets.lua", "Azerotchi", ns)
    -- Auto-load StorybookRig.lua for every species that ships one (mirrors Azerotchi.toc load order for Phase 4+)
    for i = 1, #(ns.Species and ns.Species.ORDER or {}) do
        local spId = ns.Species.ORDER[i]
        local rigPath = "addons/Azerotchi/src/Species/" .. spId .. "/StorybookRig.lua"
        local fh = io.open(rigPath, "r")
        if fh then
            fh:close()
            Mock.LoadModule(rigPath, "Azerotchi", ns)
        end
    end
    Mock.LoadModule("addons/Azerotchi/src/Core/Paperdoll.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/World/Environment.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Core/Animator.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Core/Sound.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Core/Store.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Core/Milestones.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/UI/ThemeUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/UI/SkyRenderer.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/UI/ShellUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/UI/MinimapButton.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/UI/RoamUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/UI/AdoptionUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/UI/WelcomeUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/UI/MenagerieUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/UI/HubUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/UI/JournalUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/UI/BackdropUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/UI/WardrobeUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/UI/MilestonesUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/UI/PlaymatesUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/UI/SettingsUI.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/World/Biomes.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/World/Loadout.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/World/Professions.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/World/Hooks.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/World/Comm.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/World/Toys.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/World/Playdate.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Commands.lua", "Azerotchi", ns)
    Mock.LoadModule("addons/Azerotchi/src/Init.lua", "Azerotchi", ns)

    -- Trigger ADDON_LOADED so Store & Commands initialize as in-game.
    eventFrame.scripts.OnEvent(eventFrame, "ADDON_LOADED", "Azerotchi")

    local env = {
        setNow = function(t) now = t end,
        getNow = function() return now end,
        printed = printed,
        eventFrame = eventFrame,
        frames = namedFrames,
        getTickerCount = function() return tickerCount end,
    }
    return ns, env
end

return { loadAzerotchi = loadAzerotchi }
