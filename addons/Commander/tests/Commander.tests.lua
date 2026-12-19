---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

local function makeMockTexture()
    return {
        color = nil,
        shown = true,
        alpha = 1,
        SetAllPoints = function() end,
        SetPoint = function() end,
        ClearAllPoints = function() end,
        SetHeight = function() end,
        SetWidth = function() end,
        SetTexture = function() end,
        SetTexCoord = function() end,
        SetVertexColor = function() end,
        SetAlpha = function(self, a) self.alpha = a end,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        IsShown = function(self) return self.shown end,
        SetColorTexture = function(self, r, g, b, a)
            self.color = { r, g, b, a }
        end,
    }
end

local function makeMockFontString()
    return {
        text = "",
        shown = true,
        SetPoint = function() end,
        ClearAllPoints = function() end,
        SetWidth = function() end,
        SetJustifyH = function() end,
        SetTextColor = function() end,
        SetWordWrap = function() end,
        SetText = function(self, text)
            self.text = tostring(text or "")
        end,
        Show = function(self)
            self.shown = true
        end,
        Hide = function(self)
            self.shown = false
        end,
        IsShown = function(self)
            return self.shown
        end,
    }
end

local function makeMockWidget()
    local scripts = {}
    local obj = {
        shown = true,
        width = 0,
        height = 0,
        scale = 1.0,
        mouseEnabled = true,
        minVal = 0,
        maxVal = 100,
        value = 0,
        statusColor = nil,
        scripts = scripts,
        events = {},
        SetWidth = function(self, w) self.width = w end,
        SetHeight = function(self, h) self.height = h end,
        SetSize = function(self, w, h) self.width = w; self.height = h end,
        SetScale = function(self, s) self.scale = s end,
        SetAlpha = function(self, a) self.alpha = a end,
        Enable = function(self) self.enabled = true end,
        Disable = function(self) self.enabled = false end,
        SetEnabled = function(self, enabled) self.enabled = enabled == true end,
        SetFontObject = function() end,
        SetClampedToScreen = function() end,
        SetMovable = function() end,
        EnableMouse = function(self, enabled) self.mouseEnabled = enabled end,
        RegisterForDrag = function() end,
        SetPoint = function() end,
        ClearAllPoints = function() end,
        GetPoint = function() return "CENTER", nil, "CENTER", 100, -20 end,
        StartMoving = function() end,
        StopMovingOrSizing = function() end,
        SetStatusBarTexture = function() end,
        SetMinMaxValues = function(self, lo, hi)
            self.minVal = lo
            self.maxVal = hi
        end,
        SetValue = function(self, v) self.value = v end,
        SetStatusBarColor = function(self, r, g, b, a)
            self.statusColor = { r, g, b, a }
        end,
        CreateTexture = function() return makeMockTexture() end,
        CreateFontString = function() return makeMockFontString() end,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        IsShown = function(self) return self.shown end,
        RegisterEvent = function(self, ev) self.events[ev] = true end,
        SetScript = function(_, scriptType, fn) scripts[scriptType] = fn end,
    }
    return obj
end

---@return CommanderNS, string[], any
local function loadCommander()
    Mock.Reset()
    _G.POBCore = nil
    _G.CommanderDB = nil
    _G.CommanderCharDB = nil
    _G.issecretvalue = nil
    _G.hasanysecretvalues = nil
    _G.C_Secrets = nil
    _G.C_NamePlate = nil
    _G.C_UnitAuras = nil
    _G.C_Timer = nil
    _G.UnitExists = nil
    _G.UnitCanAttack = nil
    _G.UnitIsDead = nil
    _G.UnitIsDeadOrGhost = nil
    _G.UnitIsConnected = nil
    _G.UnitIsFriend = nil
    _G.UnitIsUnit = nil
    _G.UnitName = nil
    _G.UnitClass = nil
    _G.UnitAffectingCombat = nil
    _G.InCombatLockdown = nil
    _G.IsInGroup = nil
    _G.IsInRaid = nil
    _G.GetNumGroupMembers = nil
    _G.UnitGroupRolesAssigned = nil
    _G.GetPartyAssignment = nil
    _G.UnitDetailedThreatSituation = nil
    _G.UnitThreatSituation = nil
    _G.GetThreatStatusColor = nil
    _G.UnitPower = nil
    _G.UnitPowerMax = nil
    _G.UnitHealth = nil
    _G.UnitHealthMax = nil
    _G.GetShapeshiftFormID = nil
    _G.GetShapeshiftForm = nil
    _G.PlaySound = nil
    _G.SOUNDKIT = { RAID_WARNING = 8959, READY_CHECK = 8960 }
    _G.GetTime = function() return 100 end
    _G.RAID_CLASS_COLORS = nil
    _G.UIParent = {}
    _G.SlashCmdList = {}
    _G.SLASH_COMMANDER1 = nil
    _G.SLASH_COMMANDER2 = nil
    _G.Settings = nil
    _G.InterfaceOptions_AddCategory = nil
    _G.InterfaceOptionsFrame_OpenToCategory = nil

    local printed = {}
    _G.DEFAULT_CHAT_FRAME = {
        AddMessage = function(_, msg)
            printed[#printed + 1] = msg
        end,
    }

    ---@type any
    local eventFrame = nil
    _G.CreateFrame = function(_, name)
        local w = makeMockWidget()
        if not name and not eventFrame then
            eventFrame = w
        end
        return w
    end

    local ns = {}
    Mock.LoadModule("libs/POBCore/Safe.lua", "Commander", {})
    Mock.LoadPOBUI("Commander")
    Mock.LoadModule("addons/Commander/src/Util.lua", "Commander", ns)
    Mock.LoadModule("addons/Commander/src/Store.lua", "Commander", ns)
    Mock.LoadModule("addons/Commander/src/Threat.lua", "Commander", ns)
    Mock.LoadModule("addons/Commander/src/Watchdog.lua", "Commander", ns)
    Mock.LoadModule("addons/Commander/src/HealerWatch.lua", "Commander", ns)
    Mock.LoadModule("addons/Commander/src/TankWatch.lua", "Commander", ns)
    Mock.LoadModule("addons/Commander/src/DispelWatch.lua", "Commander", ns)
    Mock.LoadModule("addons/Commander/src/UI.lua", "Commander", ns)
    Mock.LoadModule("addons/Commander/src/SettingsUI.lua", "Commander", ns)
    Mock.LoadModule("addons/Commander/src/Commands.lua", "Commander", ns)
    eventFrame = nil
    Mock.LoadModule("addons/Commander/src/Events.lua", "Commander", ns)

    ns.Store.Init()
    ns.Commands.Register()

    return ns, printed, eventFrame
end

local SECRET_TOKEN = {}

return function(T)
    T.suite("Commander Threat Engine", {
        {
            name = "sorts party threat entries and calculates tank lead over #2",
            fn = function()
                local ns = loadCommander()
                _G.IsInGroup = function() return true end
                _G.IsInRaid = function() return false end
                _G.GetNumGroupMembers = function() return 3 end
                _G.UnitExists = function(u)
                    return u == "target" or u == "player" or u == "party1" or u == "party2"
                end
                _G.UnitCanAttack = function() return true end
                _G.UnitIsDead = function() return false end
                _G.UnitIsUnit = function(a, b) return a == b end
                _G.UnitName = function(u)
                    local map = { target = "Onyxia", player = "Uther", party1 = "Jaina", party2 = "Valeera" }
                    return map[u]
                end
                _G.UnitClass = function(u)
                    local map = { player = "PALADIN", party1 = "MAGE", party2 = "ROGUE" }
                    return map[u], map[u]
                end
                _G.UnitDetailedThreatSituation = function(u)
                    if u == "player" then
                        return true, 3, 100, 100, 1000000
                    elseif u == "party1" then
                        return false, 1, 82, 82, 820000
                    elseif u == "party2" then
                        return false, 0, 55, 55, 550000
                    end
                    return nil
                end

                local snap = ns.Threat.GetTargetThreatSnapshot()
                T.assertTrue(snap.hasTarget, "has target")
                T.assertEqual(snap.mode, "detailed", "detailed mode")
                T.assertEqual(#snap.entries, 3, "three threat entries")
                T.assertEqual(snap.entries[1].name, "Uther", "tank first")
                T.assertEqual(snap.entries[2].name, "Jaina", "second highest threat")
                T.assertEqual(snap.entries[3].name, "Valeera", "third highest threat")
                T.assertEqual(snap.leadRaw, 1800, "calculates raw threat lead over #2")
                T.assertEqual(snap.secondPct, 82, "reports #2 scaled percentage")
                T.assertEqual(snap.status, 3, "player status is tanking")
            end,
        },
        {
            name = "falls back to coarse mode when C_Secrets marks threat values secret",
            fn = function()
                local ns = loadCommander()
                _G.C_Secrets = {
                    ShouldUnitThreatValuesBeSecret = function() return true end,
                    ShouldUnitThreatStateBeSecret = function() return false end,
                }
                _G.UnitExists = function(u) return u == "target" or u == "targettarget" end
                _G.UnitCanAttack = function() return true end
                _G.UnitIsDead = function() return false end
                _G.UnitName = function(u)
                    if u == "target" then return "Ragnaros" end
                    if u == "targettarget" then return "Uther" end
                    return nil
                end
                _G.UnitClass = function() return "Paladin", "PALADIN" end
                _G.UnitThreatSituation = function() return 2 end

                local snap = ns.Threat.GetTargetThreatSnapshot()
                T.assertTrue(snap.hasTarget, "has target")
                T.assertEqual(snap.mode, "coarse", "switches to coarse mode")
                T.assertEqual(snap.status, 2, "reads coarse status")
                T.assertEqual(snap.statusLabel, "Losing Aggro", "formats losing aggro label")
                T.assertEqual(snap.targetOfTarget, "Uther", "shows target of target")
                T.assertFalse(snap.stateSecret, "coarse state is readable")
            end,
        },
        {
            name = "falls back safely when UnitDetailedThreatSituation returns secret values",
            fn = function()
                local ns = loadCommander()
                _G.issecretvalue = function(v) return v == SECRET_TOKEN end
                _G.UnitExists = function(u) return u == "target" or u == "player" end
                _G.UnitCanAttack = function() return true end
                _G.UnitIsDead = function() return false end
                _G.UnitName = function() return "Boss" end
                _G.UnitDetailedThreatSituation = function()
                    return SECRET_TOKEN, SECRET_TOKEN, SECRET_TOKEN, SECRET_TOKEN, SECRET_TOKEN
                end
                _G.UnitThreatSituation = function() return 3 end

                local snap = ns.Threat.GetTargetThreatSnapshot()
                T.assertEqual(snap.mode, "coarse", "falls back to coarse mode on secret return")
                T.assertEqual(snap.status, 3, "reads coarse tanking state")
                T.assertEqual(snap.statusLabel, "Tanking", "tanking label")
            end,
        },
        {
            name = "handles fully restricted threat state without errors",
            fn = function()
                local ns = loadCommander()
                _G.C_Secrets = {
                    ShouldUnitThreatValuesBeSecret = function() return true end,
                    ShouldUnitThreatStateBeSecret = function() return true end,
                }
                _G.UnitExists = function(u) return u == "target" end
                _G.UnitCanAttack = function() return true end
                _G.UnitIsDead = function() return false end
                _G.UnitName = function() return "Boss" end

                local snap = ns.Threat.GetTargetThreatSnapshot()
                T.assertEqual(snap.mode, "coarse", "coarse mode when restricted")
                T.assertTrue(snap.stateSecret, "flags stateSecret")
                T.assertEqual(snap.statusLabel, "Restricted", "restricted label")
            end,
        },
        {
            name = "scans nearby nameplates for pack aggro while skipping current target",
            fn = function()
                local ns = loadCommander()
                _G.C_NamePlate = {
                    GetNamePlates = function()
                        return {
                            { namePlateUnitToken = "nameplate1" },
                            { namePlateUnitToken = "nameplate2" },
                            { namePlateUnitToken = "nameplate3" },
                            { namePlateUnitToken = "nameplate4" },
                            { namePlateUnitToken = "nameplate5" },
                            { namePlateUnitToken = "nameplate6" },
                        }
                    end,
                }
                _G.UnitExists = function() return true end
                _G.UnitCanAttack = function() return true end
                _G.UnitIsDead = function() return false end
                _G.UnitIsUnit = function(u1, u2) return u1 == "nameplate1" and u2 == "target" end
                _G.UnitAffectingCombat = function(u) return u ~= "nameplate6" end
                _G.C_Secrets = {
                    CanCompareUnitTokens = function() return true end,
                    ShouldUnitThreatStateBeSecret = function(_, mob) return mob == "nameplate5" end,
                }
                _G.UnitThreatSituation = function(_, mob)
                    if mob == "nameplate2" then return 3 end
                    if mob == "nameplate3" then return 2 end
                    if mob == "nameplate4" then return 0 end
                    return nil
                end

                local pack = ns.Threat.ScanPackAggro()
                T.assertEqual(pack.engaged, 4, "counts 4 off-target combat mobs")
                T.assertEqual(pack.secure, 1, "1 secure")
                T.assertEqual(pack.slipping, 1, "1 slipping")
                T.assertEqual(pack.loose, 1, "1 loose")
                T.assertEqual(pack.secretCount, 1, "1 secret")
            end,
        },
        {
            name = "computes gapToTankRaw when another group member is tanking",
            fn = function()
                local ns = loadCommander()
                _G.IsInGroup = function() return true end
                _G.IsInRaid = function() return false end
                _G.GetNumGroupMembers = function() return 2 end
                _G.UnitExists = function(u) return u == "target" or u == "player" or u == "party1" end
                _G.UnitCanAttack = function() return true end
                _G.UnitIsDead = function() return false end
                _G.UnitIsUnit = function(a, b) return a == b end
                _G.UnitName = function(u)
                    local map = { target = "Onyxia", player = "Jaina", party1 = "Uther" }
                    return map[u]
                end
                _G.UnitClass = function(u)
                    return u == "player" and "Mage" or "Paladin", u == "player" and "MAGE" or "PALADIN"
                end
                _G.UnitDetailedThreatSituation = function(u)
                    if u == "party1" then
                        return true, 3, 100, 100, 1000000
                    elseif u == "player" then
                        return false, 1, 75, 75, 750000
                    end
                    return nil
                end

                local snap = ns.Threat.GetTargetThreatSnapshot()
                T.assertEqual(snap.mode, "detailed", "detailed mode")
                T.assertEqual(snap.gapToTankRaw, 2500, "computes gap to tank for non-tanking player")
                T.assertEqual(snap.leadRaw, nil, "leadRaw is nil when not tanking")
            end,
        },
        {
            name = "falls back to coarse mode when any group member has secret threat values",
            fn = function()
                local ns = loadCommander()
                _G.IsInGroup = function() return true end
                _G.IsInRaid = function() return false end
                _G.GetNumGroupMembers = function() return 2 end
                _G.UnitExists = function(u) return u == "target" or u == "player" or u == "party1" end
                _G.UnitCanAttack = function() return true end
                _G.UnitIsDead = function() return false end
                _G.UnitIsUnit = function(a, b) return a == b end
                _G.UnitName = function() return "Unit" end
                _G.C_Secrets = {
                    ShouldUnitThreatValuesBeSecret = function(u) return u == "party1" end,
                    ShouldUnitThreatStateBeSecret = function() return false end,
                }
                _G.UnitDetailedThreatSituation = function(u)
                    if u == "player" then
                        return true, 3, 100, 100, 500000
                    end
                    return nil
                end
                _G.UnitThreatSituation = function() return 3 end

                local snap = ns.Threat.GetTargetThreatSnapshot()
                T.assertEqual(snap.mode, "coarse", "falls back to coarse instead of incomplete ranking")
                T.assertEqual(snap.status, 3, "preserves coarse status")
            end,
        },
        {
            name = "preserves nil and secret mob threat results without falling back to global threat",
            fn = function()
                local ns = loadCommander()
                _G.issecretvalue = function(v) return v == SECRET_TOKEN end
                _G.C_NamePlate = {
                    GetNamePlates = function()
                        return {
                            { namePlateUnitToken = "nameplate1" }, -- nil mob threat, out of combat (must NOT use global 3)
                            { namePlateUnitToken = "nameplate2" }, -- secret mob threat, in combat
                        }
                    end,
                }
                _G.UnitExists = function() return true end
                _G.UnitCanAttack = function() return true end
                _G.UnitIsDead = function() return false end
                _G.UnitIsUnit = function() return false end
                _G.UnitAffectingCombat = function(u) return u == "nameplate2" end
                _G.UnitThreatSituation = function(_, mob)
                    if mob == nil then return 3 end
                    if mob == "nameplate1" then return nil end
                    if mob == "nameplate2" then return SECRET_TOKEN end
                    return nil
                end

                local pack = ns.Threat.ScanPackAggro()
                T.assertEqual(pack.engaged, 1, "only combat mob is engaged")
                T.assertEqual(pack.secure, 0, "nil mob threat does not fall back to global status 3")
                T.assertEqual(pack.secretCount, 1, "secret mob threat counted as secret")
            end,
        },
        {
            name = "evaluates role-aware threat transition alerts",
            fn = function()
                local ns = loadCommander()
                T.assertEqual(ns.Threat.EvaluateAlert(3, 2, "tank"), "warning", "tank 3->2 warns")
                T.assertEqual(ns.Threat.EvaluateAlert(2, 1, "tank"), "danger", "tank 2->1 danger")
                T.assertEqual(ns.Threat.EvaluateAlert(3, 0, "tank"), "danger", "tank 3->0 danger")
                T.assertEqual(ns.Threat.EvaluateAlert(2, 3, "tank"), nil, "tank recovery no alert")

                T.assertEqual(ns.Threat.EvaluateAlert(0, 1, "dps"), "warning", "dps 0->1 warns")
                T.assertEqual(ns.Threat.EvaluateAlert(1, 2, "dps"), "danger", "dps 1->2 danger")
                T.assertEqual(ns.Threat.EvaluateAlert(2, 0, "dps"), nil, "dps drop no alert")
            end,
        },
    })

    T.suite("Commander Watchdog & Healer Watch", {
        {
            name = "detects missing and active Righteous Fury for Paladins",
            fn = function()
                local ns = loadCommander()
                _G.UnitClass = function() return "Paladin", "PALADIN" end
                local rfActive = false
                _G.C_UnitAuras = {
                    GetPlayerAuraBySpellID = function(id)
                        if id == 25780 and rfActive then
                            return { spellId = 25780 }
                        end
                        return nil
                    end,
                }

                local state = ns.Watchdog.Check()
                T.assertTrue(state.applicable, "paladin is applicable")
                T.assertTrue(state.missing, "RF missing when absent")
                T.assertEqual(state.label, "Righteous Fury Missing", "missing label")

                rfActive = true
                state = ns.Watchdog.Check()
                T.assertTrue(state.active, "RF active")
                T.assertFalse(state.missing, "RF not missing")
            end,
        },
        {
            name = "suppresses false warnings when auras are secret",
            fn = function()
                local ns = loadCommander()
                _G.UnitClass = function() return "Paladin", "PALADIN" end
                _G.C_Secrets = {
                    ShouldAurasBeSecret = function() return true end,
                }

                local state = ns.Watchdog.Check()
                T.assertTrue(state.applicable, "applicable")
                T.assertTrue(state.secret, "flagged secret")
                T.assertFalse(state.missing, "does not warn when secret")
            end,
        },
        {
            name = "checks Warrior Defensive Stance and Druid Bear Form",
            fn = function()
                local ns = loadCommander()
                _G.UnitClass = function() return "Warrior", "WARRIOR" end
                _G.GetShapeshiftFormID = function() return 17 end
                T.assertTrue(ns.Watchdog.Check().missing, "warrior battle stance warns")

                _G.GetShapeshiftFormID = function() return 18 end
                T.assertFalse(ns.Watchdog.Check().missing, "warrior defensive stance ok")

                _G.UnitClass = function() return "Druid", "DRUID" end
                _G.GetShapeshiftFormID = function() return 8 end
                T.assertFalse(ns.Watchdog.Check().missing, "druid dire bear ok")
            end,
        },
        {
            name = "tracks assigned healers, sorts aggro and lowest mana first, and detects drinking",
            fn = function()
                local ns = loadCommander()
                _G.IsInGroup = function() return true end
                _G.IsInRaid = function() return false end
                _G.GetNumGroupMembers = function() return 3 end
                _G.UnitExists = function(u) return u == "party1" or u == "party2" end
                _G.UnitIsUnit = function() return false end
                _G.UnitIsConnected = function() return true end
                _G.UnitIsDeadOrGhost = function() return false end
                _G.UnitName = function(u) return u == "party1" and "Elune" or "Anduin" end
                _G.UnitClass = function() return "Priest", "PRIEST" end
                _G.UnitGroupRolesAssigned = function() return "HEALER" end
                _G.UnitPower = function(u) return u == "party1" and 400 or 900 end
                _G.UnitPowerMax = function() return 1000 end
                _G.UnitThreatSituation = function(u) return u == "party2" and 3 or 0 end
                _G.C_UnitAuras = {
                    GetAuraDataBySpellName = function(u, name)
                        if u == "party1" and name == "Drink" then
                            return { name = "Drink" }
                        end
                        return nil
                    end,
                }

                local healers = ns.HealerWatch.GetWatchedHealers()
                T.assertEqual(#healers, 2, "two healers tracked")
                T.assertEqual(healers[1].name, "Anduin", "healer with aggro sorts first")
                T.assertTrue(healers[1].hasAggro, "flags healer aggro")
                T.assertEqual(healers[2].name, "Elune", "second healer")
                T.assertEqual(healers[2].manaPct, 40, "calculates mana pct")
                T.assertTrue(healers[2].isDrinking, "detects drinking")
            end,
        },
        {
            name = "auto-detects lone healer class in 5-man party and handles secret mana",
            fn = function()
                local ns = loadCommander()
                _G.IsInGroup = function() return true end
                _G.IsInRaid = function() return false end
                _G.GetNumGroupMembers = function() return 3 end
                _G.UnitExists = function(u) return u == "party1" or u == "party2" end
                _G.UnitIsUnit = function() return false end
                _G.UnitIsConnected = function() return true end
                _G.UnitIsDeadOrGhost = function() return false end
                _G.UnitGroupRolesAssigned = function() return "NONE" end
                _G.UnitName = function(u) return u == "party1" and "Malfurion" or "Stabby" end
                _G.UnitClass = function(u)
                    return u == "party1" and "Druid" or "Rogue", u == "party1" and "DRUID" or "ROGUE"
                end
                _G.UnitPower = function() return 750 end
                _G.UnitPowerMax = function() return 1000 end

                local healers = ns.HealerWatch.GetWatchedHealers()
                T.assertEqual(#healers, 1, "auto-detects lone healer class")
                T.assertEqual(healers[1].name, "Malfurion", "druid detected")
                T.assertEqual(healers[1].manaPct, 75, "reads mana pct")

                _G.C_Secrets = {
                    ShouldUnitPowerBeSecret = function() return true end,
                }
                healers = ns.HealerWatch.GetWatchedHealers()
                T.assertEqual(#healers, 1, "still tracks healer when mana secret")
                T.assertTrue(healers[1].manaSecret, "marks mana secret")
                T.assertEqual(healers[1].manaPct, nil, "manaPct nil when secret")
            end,
        },
    })

    T.suite("Commander UI & Slash Commands", {
        {
            name = "supports test modes, role changes, healer pinning, scale, and reset",
            fn = function()
                local ns, printed = loadCommander()
                ns.UI.Init()

                ns.Commands.Handle("test detailed")
                T.assertEqual(ns.UI.GetTestMode(), "detailed", "detailed test mode")
                T.assertTrue(ns.UI.IsVisible(), "visible in detailed test mode")

                ns.Commands.Handle("test coarse")
                T.assertEqual(ns.UI.GetTestMode(), "coarse", "coarse test mode")
                T.assertTrue(ns.UI.IsVisible(), "visible in coarse test mode")

                ns.Commands.Handle("role dps")
                T.assertEqual(ns.Store.GetRoleSetting(), "dps", "role setting dps")
                T.assertEqual(ns.Threat.GetEffectiveRole(), "dps", "effective role dps")

                ns.Commands.Handle("healer Elune")
                T.assertEqual(ns.Store.GetPinnedHealer(), "Elune", "pinned healer set")

                ns.Commands.Handle("healer clear")
                T.assertEqual(ns.Store.GetPinnedHealer(), nil, "pinned healer cleared")

                ns.Commands.Handle("scale 1.25")
                T.assertEqual(ns.Store.GetDB().scale, 1.25, "scale updated")

                ns.Commands.Handle("reset")
                T.assertEqual(ns.Store.GetRoleSetting(), "auto", "role reset to auto")
                T.assertEqual(ns.UI.GetTestMode(), "off", "test mode reset to off")
                T.assertTrue(#printed > 0, "printed command feedback")
            end,
        },
        {
            name = "keeps manually shown HUD visible out of combat and toggles from actual visibility",
            fn = function()
                local ns = loadCommander()
                ns.UI.Init()

                -- Default hideOutOfCombat=true hides frame out of combat
                T.assertFalse(ns.UI.IsVisible(), "auto-hidden out of combat by default")

                ns.Commands.Handle("show")
                T.assertTrue(ns.UI.IsVisible(), "/tanker show keeps HUD visible out of combat")

                ns.Commands.Handle("toggle")
                T.assertFalse(ns.UI.IsVisible(), "/tanker toggle hides visible HUD")

                ns.Commands.Handle("toggle")
                T.assertTrue(ns.UI.IsVisible(), "/tanker toggle shows hidden HUD out of combat")
            end,
        },
        {
            name = "resets saved target threat status on target change to prevent false aggro alarms",
            fn = function()
                local ns, _, eventFrame = loadCommander()
                local soundCount = 0
                _G.PlaySound = function()
                    soundCount = soundCount + 1
                end
                _G.InCombatLockdown = function() return true end
                _G.UnitExists = function(u) return u == "target" or u == "player" end
                _G.UnitCanAttack = function() return true end
                _G.UnitIsDead = function() return false end
                _G.UnitClass = function() return "Paladin", "PALADIN" end
                _G.UnitName = function() return "Mob" end

                local currentStatus = 3
                _G.UnitDetailedThreatSituation = function()
                    return currentStatus == 3, currentStatus, 100, 100, 500000
                end

                ns.UI.Init()
                T.assertEqual(soundCount, 0, "initial status does not alert")

                -- Switching target to a mob with status 0 must not trigger lost-aggro alarm
                currentStatus = 0
                eventFrame.scripts["OnEvent"](eventFrame, "PLAYER_TARGET_CHANGED")
                T.assertEqual(soundCount, 0, "target change resets previous status without false alert")
            end,
        },
        {
            name = "refreshes healer watch on UNIT_CONNECTION for group members",
            fn = function()
                local ns, _, eventFrame = loadCommander()
                T.assertTrue(eventFrame.events["UNIT_CONNECTION"] == true, "registers UNIT_CONNECTION")

                _G.IsInGroup = function() return true end
                _G.IsInRaid = function() return false end
                _G.GetNumGroupMembers = function() return 2 end
                _G.UnitExists = function(u) return u == "party1" end
                _G.UnitIsUnit = function() return false end
                _G.UnitGroupRolesAssigned = function(u) return u == "party1" and "HEALER" or "TANK" end
                _G.UnitName = function() return "Elune" end
                _G.UnitClass = function() return "Priest", "PRIEST" end
                _G.UnitIsDeadOrGhost = function() return false end
                _G.UnitPower = function() return 400 end
                _G.UnitPowerMax = function() return 1000 end

                local connected = true
                _G.UnitIsConnected = function() return connected end

                ns.UI.Init()
                ns.Commands.Handle("show")
                local f = ns.UI.GetFrame()
                T.assertEqual(f.healerBar.rightText.text, "40%", "shows live mana while connected")

                connected = false
                eventFrame.scripts["OnEvent"](eventFrame, "UNIT_CONNECTION", "party1")
                T.assertEqual(f.healerBar.rightText.text, "OFFLINE", "updates to OFFLINE on UNIT_CONNECTION")
            end,
        },
        {
            name = "pins player row below maxRows when player falls outside top threat entries",
            fn = function()
                local ns = loadCommander()
                _G.InCombatLockdown = function() return true end
                _G.IsInGroup = function() return true end
                _G.IsInRaid = function() return false end
                _G.GetNumGroupMembers = function() return 4 end
                _G.UnitExists = function(u)
                    return u == "target" or u == "player" or u == "party1" or u == "party2" or u == "party3"
                end
                _G.UnitCanAttack = function() return true end
                _G.UnitIsDead = function() return false end
                _G.UnitIsUnit = function(a, b) return a == b end
                _G.UnitName = function(u)
                    local map = { target = "Onyxia", player = "You", party1 = "Tank", party2 = "Mage", party3 = "Rogue" }
                    return map[u]
                end
                _G.UnitClass = function(u)
                    local map = { player = "WARRIOR", party1 = "PALADIN", party2 = "MAGE", party3 = "ROGUE" }
                    return map[u], map[u]
                end
                _G.UnitDetailedThreatSituation = function(u)
                    if u == "party1" then return true, 3, 100, 100, 1000000 end
                    if u == "party2" then return false, 1, 80, 80, 800000 end
                    if u == "party3" then return false, 0, 60, 60, 600000 end
                    if u == "player" then return false, 0, 30, 30, 300000 end
                    return nil
                end

                ns.Store.GetDB().maxRows = 2
                ns.UI.Init()
                local f = ns.UI.GetFrame()
                T.assertTrue(f.pinnedDivider:IsShown(), "shows divider before pinned player row")
                T.assertTrue(f.pinnedRow:IsShown(), "pins player row when rank > maxRows")
                T.assertTrue(string.find(f.pinnedRow.leftText.text, "4%.", 1) ~= nil, "shows player's actual rank #4")
            end,
        },
        {
            name = "captures loose pack mob target and triggers audio alerts on healer aggro or loose mob",
            fn = function()
                local ns = loadCommander()
                local sounds = {}
                _G.PlaySound = function(id) sounds[#sounds + 1] = id end
                _G.InCombatLockdown = function() return true end
                _G.IsInGroup = function() return true end
                _G.IsInRaid = function() return false end
                _G.GetNumGroupMembers = function() return 2 end
                _G.UnitExists = function(u)
                    return u == "party1" or u == "nameplate1" or u == "nameplate1target"
                end
                _G.UnitCanAttack = function(_, u) return u == "nameplate1" end
                _G.UnitIsDead = function() return false end
                _G.UnitIsDeadOrGhost = function() return false end
                _G.UnitIsConnected = function() return true end
                _G.UnitIsUnit = function() return false end
                _G.UnitAffectingCombat = function() return true end
                _G.UnitGroupRolesAssigned = function(u) return u == "party1" and "HEALER" or "TANK" end
                _G.UnitName = function(u)
                    if u == "nameplate1" then return "Defias Pillager" end
                    if u == "nameplate1target" or u == "party1" then return "Elune" end
                    return "Player"
                end
                _G.UnitClass = function(u)
                    if u == "party1" or u == "nameplate1target" then return "Priest", "PRIEST" end
                    return "Paladin", "PALADIN"
                end
                _G.UnitPower = function() return 600 end
                _G.UnitPowerMax = function() return 1000 end
                _G.C_NamePlate = {
                    GetNamePlates = function()
                        return { { namePlateUnitToken = "nameplate1" } }
                    end,
                }
                _G.UnitThreatSituation = function(unit, mob)
                    if unit == "party1" then return 3 end
                    if mob == "nameplate1" then return 0 end
                    return 0
                end

                local pack = ns.Threat.ScanPackAggro()
                T.assertEqual(pack.loose, 1, "1 loose mob")
                T.assertTrue(pack.firstLoose ~= nil, "records firstLoose mob")
                T.assertEqual(pack.firstLoose.name, "Defias Pillager", "captures loose mob name")
                T.assertEqual(pack.firstLoose.targetName, "Elune", "captures loose mob target")

                ns.UI.Init()
                T.assertEqual(#sounds, 1, "fires danger audio alert on healer aggro")
                local f = ns.UI.GetFrame()
                T.assertTrue(string.find(f.packFrame.text.text, "Defias Pillager", 1, true) ~= nil, "pack strip names loose mob")
                T.assertTrue(string.find(f.packFrame.text.text, "Elune", 1, true) ~= nil, "pack strip names mob target")
            end,
        },
        {
            name = "converts scaled drag stop and legacy CENTER anchors to top-left in frame coordinates",
            fn = function()
                local ns = loadCommander()
                _G.CommanderDB = { point = "CENTER", relPoint = "CENTER", x = 320, y = -40, scale = 1.25 }
                ns.Store.Init()
                _G.UIParent = {
                    GetTop = function() return 1000 end,
                    GetEffectiveScale = function() return 1.0 end,
                }

                ns.UI.Init()
                local f = ns.UI.GetFrame()
                f.GetLeft = function() return 400 end
                f.GetTop = function() return 700 end
                f.GetEffectiveScale = function() return 1.25 end

                -- Showing the frame normalizes legacy CENTER anchor using effective scale
                -- uiTopInFrameSpace = 1000 * (1.0 / 1.25) = 800; offsetY = 700 - 800 = -100
                ns.Commands.Handle("show")
                local db = ns.Store.GetDB()
                T.assertEqual(db.point, "TOPLEFT", "normalizes legacy CENTER anchor to TOPLEFT")
                T.assertEqual(db.x, 400, "preserves left offset in frame space")
                T.assertEqual(db.y, -100, "converts UIParent top into scaled frame space")
            end,
        },
        {
            name = "pulses danger for loose pack mobs while tanking target, and suppresses loose-pack alarms in DPS role",
            fn = function()
                local ns = loadCommander()
                local sounds = {}
                _G.PlaySound = function(id) sounds[#sounds + 1] = id end
                _G.InCombatLockdown = function() return true end
                _G.UnitExists = function(u) return u == "target" or u == "player" or u == "nameplate1" end
                _G.UnitCanAttack = function() return true end
                _G.UnitIsDead = function() return false end
                _G.UnitIsUnit = function(a, b) return a == b end
                _G.UnitAffectingCombat = function() return true end
                _G.UnitName = function(u) return u == "nameplate1" and "Add" or "Boss" end
                _G.UnitClass = function() return "Paladin", "PALADIN" end
                _G.C_NamePlate = {
                    GetNamePlates = function() return { { namePlateUnitToken = "nameplate1" } } end,
                }
                _G.UnitDetailedThreatSituation = function()
                    return true, 3, 100, 100, 500000
                end
                _G.UnitThreatSituation = function(_, mob)
                    if mob == "nameplate1" then return 0 end
                    return 3
                end

                ns.UI.Init()
                local f = ns.UI.GetFrame()
                T.assertTrue(f.glowEdges[1]:IsShown(), "loose off-target mob activates danger glow even when tanking target (status 3)")
                T.assertEqual(#sounds, 1, "tank role fires warning alert for loose pack mob")

                -- Switching to DPS role must not fire loose-pack alarms or danger glow for tanked mobs
                sounds = {}
                ns.Store.SetRoleSetting("dps")
                _G.UnitDetailedThreatSituation = function()
                    return false, 0, 20, 20, 100000
                end
                ns.UI.Refresh()
                T.assertFalse(f.glowEdges[1]:IsShown(), "DPS role does not pulse danger for player-relative loose pack mobs")
                T.assertEqual(#sounds, 0, "DPS role does not fire loose-pack audio alert")
            end,
        },
        {
            name = "refreshes visible strip tooltips on combat updates and hides them when data clears",
            fn = function()
                local ns = loadCommander()
                _G.InCombatLockdown = function() return true end
                _G.IsInGroup = function() return true end
                _G.GetNumGroupMembers = function() return 2 end
                _G.UnitExists = function(u) return u == "party1" end
                _G.UnitIsUnit = function() return false end
                _G.UnitIsConnected = function() return true end
                _G.UnitIsDeadOrGhost = function() return false end
                _G.UnitGroupRolesAssigned = function(u) return u == "party1" and "HEALER" or "TANK" end
                _G.UnitName = function() return "Elune" end
                _G.UnitClass = function() return "Priest", "PRIEST" end
                local mana = 400
                _G.UnitPower = function() return mana end
                _G.UnitPowerMax = function() return 1000 end

                local tipOwner = nil
                local tipShown = false
                local tipLines = {}
                _G.GameTooltip = {
                    SetOwner = function(_, owner)
                        tipOwner = owner
                        tipLines = {}
                    end,
                    GetOwner = function() return tipOwner end,
                    IsShown = function() return tipShown end,
                    SetText = function(_, text) tipLines[#tipLines + 1] = text end,
                    AddDoubleLine = function(_, l, r) tipLines[#tipLines + 1] = l .. " " .. r end,
                    AddLine = function(_, text) tipLines[#tipLines + 1] = text end,
                    Show = function() tipShown = true end,
                    Hide = function() tipShown = false end,
                }

                ns.UI.Init()
                local f = ns.UI.GetFrame()
                f.healerBar.scripts["OnEnter"](f.healerBar)
                T.assertTrue(tipShown, "healer tooltip shown on hover")
                T.assertTrue(string.find(tipLines[2] or "", "40%%") ~= nil, "initial tooltip shows 40% mana")

                mana = 200
                ns.UI.Refresh()
                T.assertTrue(tipShown, "tooltip remains shown while healer strip visible")
                T.assertTrue(string.find(tipLines[2] or "", "20%%") ~= nil, "live refresh updates visible healer tooltip to 20%")

                -- Hide group strip -> tooltip owned by groupBar should hide
                ns.Store.GetDB().showGroupWatch = false
                ns.UI.Refresh()
                T.assertFalse(tipShown, "hides tooltip when its strip disappears")

                -- Foreign tooltip must not be hidden
                tipOwner = {}
                tipShown = true
                ns.UI.Refresh()
                T.assertTrue(tipShown, "leaves tooltips owned by other frames untouched")
            end,
        },
        {
            name = "scopes role, pinnedHealer, and pinnedTank in CommanderCharDB while keeping layout in CommanderDB",
            fn = function()
                local ns = loadCommander()

                ns.Store.GetDB().scale = 1.25
                ns.Store.GetDB().hideOutOfCombat = false
                ns.Store.SetRoleSetting("healer")
                ns.Store.SetPinnedHealer("Elune")
                ns.Store.SetPinnedTank("Uther")

                -- Verify /commander role reports per-character role setting without error
                local printed = {}
                _G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) printed[#printed + 1] = m end }
                ns.Commands.Handle("role")
                T.assertTrue(string.find(printed[1] or "", "Role setting: healer", 1, true) ~= nil, "/commander role reads from CommanderCharDB")

                -- Simulate logging onto an alt (fresh CommanderCharDB, same account-wide CommanderDB)
                local mainCharDB = _G.CommanderCharDB
                _G.CommanderCharDB = nil
                ns.Store.Init()
                T.assertEqual(ns.Store.GetRoleSetting(), "auto", "alt starts with default auto role")
                T.assertNil(ns.Store.GetPinnedHealer(), "alt starts with no pinned healer")
                T.assertNil(ns.Store.GetPinnedTank(), "alt starts with no pinned tank")
                T.assertEqual(ns.Store.GetDB().scale, 1.25, "alt inherits account-wide scale")
                T.assertEqual(ns.Store.GetDB().hideOutOfCombat, false, "alt inherits account-wide toggles")

                -- Setting role/pins on alt does not affect main's CommanderCharDB
                ns.Store.SetRoleSetting("dps")
                ns.Store.SetPinnedHealer("Anduin")
                ns.Store.SetPinnedTank("Bolvar")
                T.assertEqual(mainCharDB.role, "healer", "main role remains isolated")
                T.assertEqual(mainCharDB.pinnedHealer, "Elune", "main pinnedHealer remains isolated")
                T.assertEqual(mainCharDB.pinnedTank, "Uther", "main pinnedTank remains isolated")
            end,
        },
    })

    T.suite("Commander Healer Mode (Druid Forms, Watchdog, Tank Watch & Dispel Watch)", {
        {
            name = "auto-detects Druid role from shapeshift form (Bear=tank, Cat/Moonkin=dps, Caster/Tree=healer)",
            fn = function()
                local ns = loadCommander()
                _G.UnitClass = function() return "Druid", "DRUID" end
                _G.UnitGroupRolesAssigned = function() return "NONE" end

                _G.GetShapeshiftFormID = function() return 5 end
                T.assertEqual(ns.Threat.GetEffectiveRole(), "tank", "Bear Form -> tank")

                _G.GetShapeshiftFormID = function() return 8 end
                T.assertEqual(ns.Threat.GetEffectiveRole(), "tank", "Dire Bear Form -> tank")

                _G.GetShapeshiftFormID = function() return 1 end
                T.assertEqual(ns.Threat.GetEffectiveRole(), "dps", "Cat Form -> dps")

                _G.GetShapeshiftFormID = function() return 31 end
                T.assertEqual(ns.Threat.GetEffectiveRole(), "dps", "Moonkin Form -> dps")

                _G.GetShapeshiftFormID = function() return 2 end
                T.assertEqual(ns.Threat.GetEffectiveRole(), "healer", "Tree of Life -> healer")

                _G.GetShapeshiftFormID = function() return nil end
                T.assertEqual(ns.Threat.GetEffectiveRole(), "healer", "Caster form -> healer")

                -- Druid form switching still works in auto mode even when assigned TANK
                _G.UnitGroupRolesAssigned = function() return "TANK" end
                _G.GetShapeshiftFormID = function() return 1 end
                T.assertEqual(ns.Threat.GetEffectiveRole(), "dps", "assigned TANK Druid in Cat Form -> dps")
                _G.GetShapeshiftFormID = function() return nil end
                T.assertEqual(ns.Threat.GetEffectiveRole(), "healer", "assigned TANK Druid in Caster form -> healer")

                -- Explicit role override beats form detection
                ns.Store.SetRoleSetting("tank")
                T.assertEqual(ns.Threat.GetEffectiveRole(), "tank", "manual role overrides Druid form")
            end,
        },
        {
            name = "checks healer buffs in Watchdog for Druid, Priest, Paladin, and Shaman",
            fn = function()
                local ns = loadCommander()
                local activeBuff = nil
                _G.C_UnitAuras = {
                    GetAuraDataBySpellName = function(_, name)
                        if name == activeBuff then
                            return { name = name }
                        end
                        return nil
                    end,
                }

                _G.UnitClass = function() return "Druid", "DRUID" end
                local st = ns.Watchdog.Check("healer")
                T.assertTrue(st.applicable, "druid healer watchdog applicable")
                T.assertTrue(st.missing, "Mark of the Wild missing")
                T.assertEqual(st.label, "Mark of the Wild Missing", "druid missing label")

                activeBuff = "Gift of the Wild"
                st = ns.Watchdog.Check("healer")
                T.assertTrue(st.active, "Gift of the Wild satisfies druid healer buff")
                T.assertFalse(st.missing, "not missing when buffed")

                activeBuff = nil
                _G.UnitClass = function() return "Priest", "PRIEST" end
                st = ns.Watchdog.Check("healer")
                T.assertTrue(st.missing, "Fortitude missing")
                T.assertEqual(st.label, "Fortitude Missing", "priest missing label")

                _G.C_Secrets = { ShouldAurasBeSecret = function() return true end }
                st = ns.Watchdog.Check("healer")
                T.assertTrue(st.secret, "suppresses healer buff warning when auras secret")
                T.assertFalse(st.missing, "missing false when secret")
            end,
        },
        {
            name = "tracks assigned and pinned tanks in TankWatch with secret-safe health",
            fn = function()
                local ns = loadCommander()
                _G.IsInGroup = function() return true end
                _G.IsInRaid = function() return false end
                _G.GetNumGroupMembers = function() return 3 end
                _G.UnitExists = function(u) return u == "party1" or u == "party2" end
                _G.UnitIsUnit = function() return false end
                _G.UnitIsConnected = function() return true end
                _G.UnitIsDeadOrGhost = function() return false end
                _G.UnitAffectingCombat = function() return true end
                _G.UnitGroupRolesAssigned = function(u) return u == "party1" and "TANK" or "DAMAGER" end
                _G.UnitName = function(u) return u == "party1" and "Uther" or "Jaina" end
                _G.UnitClass = function(u) return u == "party1" and "Paladin" or "Mage", u == "party1" and "PALADIN" or "MAGE" end
                _G.UnitHealth = function() return 4500 end
                _G.UnitHealthMax = function() return 10000 end
                _G.UnitThreatSituation = function() return 3 end

                local tanks = ns.TankWatch.GetWatchedTanks()
                T.assertEqual(#tanks, 1, "tracks assigned tank")
                T.assertEqual(tanks[1].name, "Uther", "tank name")
                T.assertEqual(tanks[1].healthPct, 45, "calculates tank health pct")
                T.assertTrue(tanks[1].hasAggro, "tank has aggro")

                -- Secret health max is handled safely
                _G.C_Secrets = { ShouldUnitHealthMaxBeSecret = function() return true end }
                tanks = ns.TankWatch.GetWatchedTanks()
                T.assertEqual(#tanks, 1, "still tracks tank when health secret")
                T.assertTrue(tanks[1].healthSecret, "marks healthSecret")
                T.assertNil(tanks[1].healthPct, "healthPct nil when secret")

                -- Tank pinning via slash command
                _G.C_Secrets = nil
                _G.UnitGroupRolesAssigned = function() return "NONE" end
                ns.Commands.Handle("tank Jaina")
                T.assertEqual(ns.Store.GetPinnedTank(), "Jaina", "/commander tank sets pinnedTank")
                tanks = ns.TankWatch.GetWatchedTanks()
                T.assertEqual(#tanks, 1, "pinned tank tracked")
                T.assertEqual(tanks[1].name, "Jaina", "pinned tank matched by name")
            end,
        },
        {
            name = "detects curable debuffs per class in DispelWatch and respects secret auras",
            fn = function()
                local ns = loadCommander()
                _G.IsInGroup = function() return true end
                _G.IsInRaid = function() return false end
                _G.GetNumGroupMembers = function() return 2 end
                _G.UnitExists = function(u) return u == "player" or u == "party1" end
                _G.UnitIsUnit = function(a, b) return a == b end
                _G.UnitIsConnected = function() return true end
                _G.UnitIsDeadOrGhost = function() return false end
                _G.UnitName = function(u) return u == "player" and "Malfurion" or "Uther" end
                _G.UnitClass = function(u)
                    if u == "player" then return "Druid", "DRUID" end
                    return "Paladin", "PALADIN"
                end

                _G.C_UnitAuras = {
                    GetDebuffDataByIndex = function(u, idx)
                        if u == "party1" and idx == 1 then
                            return { name = "Shadow Word: Pain", dispelName = "Magic", icon = 123 }
                        elseif u == "party1" and idx == 2 then
                            return { name = "Curse of Weakness", dispelName = "Curse", icon = 456 }
                        elseif u == "player" and idx == 1 then
                            return { name = "Venom Sting", dispelName = "Poison", icon = 789 }
                        end
                        return nil
                    end,
                }

                -- Druid can cure Curse & Poison (ignores Magic on party1, sorts player first)
                local dispels = ns.DispelWatch.GetDispellableDebuffs()
                T.assertEqual(#dispels, 2, "finds 2 Druid-curable debuffs")
                T.assertEqual(dispels[1].name, "Malfurion", "sorts player debuff first")
                T.assertEqual(dispels[1].dispelType, "Poison", "poison debuff on player")
                T.assertEqual(dispels[2].name, "Uther", "party1 debuff second")
                T.assertEqual(dispels[2].dispelType, "Curse", "curse debuff on party1")

                -- Secret aura gate returns empty list safely
                _G.C_Secrets = { ShouldAurasBeSecret = function() return true end }
                dispels = ns.DispelWatch.GetDispellableDebuffs()
                T.assertEqual(#dispels, 0, "returns empty list when auras are secret")
            end,
        },
        {
            name = "renders Tank Watch, Dispel Watch, and Healer Aggro Alert banner in healer mode",
            fn = function()
                local ns = loadCommander()
                local sounds = {}
                _G.PlaySound = function(id) sounds[#sounds + 1] = id end
                _G.InCombatLockdown = function() return true end
                _G.IsInGroup = function() return true end
                _G.IsInRaid = function() return false end
                _G.GetNumGroupMembers = function() return 2 end
                _G.UnitExists = function(u) return u == "player" or u == "party1" end
                _G.UnitIsUnit = function(a, b) return a == b end
                _G.UnitIsConnected = function() return true end
                _G.UnitIsDeadOrGhost = function() return false end
                _G.UnitAffectingCombat = function() return true end
                _G.UnitGroupRolesAssigned = function(u) return u == "party1" and "TANK" or "HEALER" end
                _G.UnitName = function(u) return u == "party1" and "Uther" or "Malfurion" end
                _G.UnitClass = function(u)
                    if u == "party1" then return "Paladin", "PALADIN" end
                    return "Druid", "DRUID"
                end
                _G.UnitHealth = function() return 5500 end
                _G.UnitHealthMax = function() return 10000 end
                -- Global threat status 3 on healer even with no hostile target
                _G.UnitThreatSituation = function(u)
                    if u == "player" then return 3 end
                    return 3
                end
                _G.C_UnitAuras = {
                    GetAuraDataBySpellName = function() return { name = "Mark of the Wild" } end,
                    GetDebuffDataByIndex = function(u, idx)
                        if u == "party1" and idx == 1 then
                            return { name = "Curse of Agony", dispelName = "Curse", icon = 456 }
                        end
                        return nil
                    end,
                }

                ns.UI.Init()
                local f = ns.UI.GetFrame()
                T.assertTrue(f.aggroBanner:IsShown(), "shows AGGRO ON YOU banner when healer has global threat >= 2")
                T.assertTrue(f.glowEdges[1]:IsShown(), "pulses danger border on healer aggro")
                T.assertEqual(#sounds, 1, "fires danger sound on healer aggro")
                T.assertTrue(f.groupBar:IsShown(), "shows Tank Watch strip in healer mode")
                T.assertTrue(string.find(f.groupBar.leftText.text, "Uther", 1, true) ~= nil, "Tank Watch names the tank")
                T.assertEqual(f.groupBar.rightText.text, "55%", "Tank Watch shows tank health pct")
                T.assertTrue(f.dispelBar:IsShown(), "shows Dispel Watch strip when curable debuff exists")
                T.assertTrue(string.find(f.dispelBar.leftText.text, "Curse", 1, true) ~= nil, "Dispel Watch names dispel type")
                T.assertEqual(f.dispelBar.rightText.text, "Curse of Agony", "Dispel Watch names debuff")

                -- Toggle dispel watch off via slash command
                ns.Commands.Handle("dispel")
                T.assertFalse(f.dispelBar:IsShown(), "/commander dispel hides Dispel Watch strip")
            end,
        },
        {
            name = "does not report NO AGGRO or keep HUD visible when tank threat is restricted or unavailable",
            fn = function()
                local ns = loadCommander()
                _G.InCombatLockdown = function() return false end
                _G.IsInGroup = function() return true end
                _G.IsInRaid = function() return false end
                _G.GetNumGroupMembers = function() return 2 end
                _G.UnitExists = function(u) return u == "player" or u == "party1" end
                _G.UnitIsUnit = function(a, b) return a == b end
                _G.UnitIsConnected = function() return true end
                _G.UnitIsDeadOrGhost = function() return false end
                _G.UnitAffectingCombat = function(u) return u == "party1" end
                _G.UnitGroupRolesAssigned = function(u) return u == "party1" and "TANK" or "HEALER" end
                _G.UnitName = function(u) return u == "party1" and "Uther" or "Malfurion" end
                _G.UnitClass = function(u)
                    if u == "party1" then return "Paladin", "PALADIN" end
                    return "Druid", "DRUID"
                end
                _G.UnitHealth = function() return 9000 end
                _G.UnitHealthMax = function() return 10000 end
                _G.C_Secrets = {
                    ShouldUnitThreatStateBeSecret = function(u) return u == "party1" end,
                }
                _G.C_UnitAuras = {
                    GetAuraDataBySpellName = function() return { name = "Mark of the Wild" } end,
                }

                ns.UI.Init()
                T.assertFalse(ns.UI.IsVisible(), "restricted tank threat does not keep HUD visible out of combat")

                -- When manually shown, Tank Watch shows health % without false NO AGGRO label
                ns.Commands.Handle("show")
                local f = ns.UI.GetFrame()
                T.assertEqual(f.groupBar.rightText.text, "90%", "restricted tank threat does not show NO AGGRO")
            end,
        },
        {
            name = "registers native Blizzard Options panel and wires /commander settings, header button, and controls",
            fn = function()
                local ns = loadCommander()
                local registeredPanel = nil
                local addedCategory = nil
                local openedCategoryID = nil
                _G.Settings = {
                    RegisterCanvasLayoutCategory = function(panel, name)
                        registeredPanel = panel
                        return {
                            name = name,
                            GetID = function() return 42 end,
                        }
                    end,
                    RegisterAddOnCategory = function(cat)
                        addedCategory = cat
                    end,
                    OpenToCategory = function(id)
                        openedCategoryID = id
                    end,
                }

                ns.UI.Init()
                ns.SettingsUI.Init()

                T.assertTrue(registeredPanel ~= nil, "registers Commander canvas with Blizzard Settings")
                T.assertTrue(addedCategory ~= nil, "adds Commander category to Blizzard AddOns")
                T.assertEqual(ns.SettingsUI.GetCategoryID(), 42, "captures category ID")

                -- /commander settings opens Blizzard Options straight to Commander
                ns.Commands.Handle("settings")
                T.assertEqual(openedCategoryID, 42, "/commander settings opens Commander category")

                -- Header gear button also opens Commander category
                openedCategoryID = nil
                local hud = ns.UI.GetFrame()
                hud.settingsBtn.scripts["OnClick"](hud.settingsBtn)
                T.assertEqual(openedCategoryID, 42, "header gear button opens Commander category")

                -- Interactive controls on the Options panel update Store + HUD
                local p = ns.SettingsUI.GetPanel()
                p.roleButtons[3].scripts["OnClick"](p.roleButtons[3]) -- Healer
                T.assertEqual(ns.Store.GetRoleSetting(), "healer", "role button sets role to healer")

                p.toggles["showDispelWatch"].scripts["OnClick"](p.toggles["showDispelWatch"])
                T.assertFalse(ns.Store.GetDB().showDispelWatch, "dispel checkbox toggles showDispelWatch")

                p.scalePlusBtn.scripts["OnClick"](p.scalePlusBtn)
                T.assertEqual(ns.Store.GetDB().scale, 1.05, "scale + button increments by 0.05")

                p.rowsPlusBtn.scripts["OnClick"](p.rowsPlusBtn)
                T.assertEqual(ns.Store.GetDB().maxRows, 6, "rows + button increments maxRows")

                ns.Commands.Handle("rows 8")
                T.assertEqual(ns.Store.GetDB().maxRows, 8, "/commander rows sets maxRows")
                T.assertFalse(ns.UI.IsVisible(), "HUD stays hidden out of combat")
                T.assertEqual(p.rowsValText.text, "8", "open Options panel syncs even when HUD is hidden out of combat")
            end,
        },
    })
end
