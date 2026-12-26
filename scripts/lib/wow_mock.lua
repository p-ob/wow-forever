---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
-- Minimal WoW: Forever Lua 5.1 runtime mock for offline unit & smoke testing.
local Mock = {}

---Sentinel value recognized automatically by default `issecretvalue` / `hasanysecretvalues`.
Mock.SECRET = "__SQUAWKER_MOCK_SECRET__"

local NIL_SENTINEL = {}
local stubbedGlobals = {}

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
    frames = {},
    timers = {},
}

---Creates a lightweight WoW UI region (FontString or Texture) stub.
local function createMockRegion(regionType, parent)
    local region = {
        _regionType = regionType,
        _parent = parent,
        _shown = true,
        _text = "",
        _width = 100,
        _height = 14,
        _alpha = 1,
        _points = {},
        _color = { 1, 1, 1, 1 },
        _font = { "Fonts\\FRIZQT__.TTF", 12, "" },
    }
    function region:Show() self._shown = true end
    function region:Hide() self._shown = false end
    function region:SetShown(v) self._shown = v and true or false end
    function region:IsShown() return self._shown end
    function region:IsVisible() return self._shown end
    function region:SetAlpha(a) self._alpha = a or 1 end
    function region:GetAlpha() return self._alpha end
    function region:SetText(t) self._text = t ~= nil and tostring(t) or "" end
    function region:GetText() return self._text end
    function region:SetFormattedText(fmt, ...) self._text = string.format(fmt, ...) end
    function region:SetTextColor(r, g, b, a) self._color = { r, g, b, a or 1 } end
    function region:GetTextColor() return unpack(self._color) end
    function region:SetColorTexture(r, g, b, a) self._color = { r, g, b, a or 1 } end
    function region:SetVertexColor(r, g, b, a) self._color = { r, g, b, a or 1 } end
    function region:SetTexture(tex) self._texture = tex end
    function region:GetTexture() return self._texture end
    function region:SetAtlas(atlas) self._atlas = atlas end
    function region:SetTexCoord(...) self._texCoord = { ... } end
    function region:SetBlendMode(m) self._blendMode = m end
    function region:SetDesaturated(v) self._desaturated = v and true or false end
    function region:SetMask() end
    function region:AddMaskTexture() end
    function region:SetFont(path, size, flags) self._font = { path, size, flags } end
    function region:GetFont() return unpack(self._font) end
    function region:SetFontObject() end
    function region:SetJustifyH(j) self._justifyH = j end
    function region:SetJustifyV(j) self._justifyV = j end
    function region:SetWordWrap(v) self._wordWrap = v and true or false end
    function region:SetNonSpaceWrap(v) self._nonSpaceWrap = v and true or false end
    function region:SetMaxLines(n) self._maxLines = n end
    function region:SetSpacing(s) self._spacing = s end
    function region:SetShadowOffset() end
    function region:SetShadowColor() end
    function region:SetIndentedWordWrap() end
    function region:SetPoint(...) table.insert(self._points, { ... }) end
    function region:SetAllPoints() self._points = { { "ALL" } } end
    function region:ClearAllPoints() self._points = {} end
    function region:GetNumPoints() return #self._points end
    function region:GetPoint(i)
        local p = self._points[i or 1]
        if not p then return nil end
        return unpack(p)
    end
    function region:SetWidth(w) self._width = w or 0 end
    function region:GetWidth() return self._width end
    function region:SetHeight(h) self._height = h or 0 end
    function region:GetHeight() return self._height end
    function region:SetSize(w, h) self._width = w or 0; self._height = h or 0 end
    function region:GetSize() return self._width, self._height end
    function region:GetStringWidth() return math.max(10, #self._text * 6) end
    function region:GetStringHeight()
        local w = (self._width and self._width > 0) and self._width or 200
        local lines = math.max(1, math.ceil((#self._text * 6) / w))
        return lines * ((self._font and self._font[2]) or 12)
    end
    function region:GetParent() return self._parent end
    function region:SetParent(p) self._parent = p end
    function region:SetDrawLayer() end
    function region:SetRotation() end
    return region
end

---Creates a lightweight WoW Frame/Widget stub suitable for both unit tests and full UI smoke tests.
local function createMockFrame(frameType, name, parent, template)
    local frame = {
        frameType = frameType or "Frame",
        name = name,
        parent = parent,
        template = template,
        events = {},
        scripts = {},
        _shown = true,
        _width = 400,
        _height = 300,
        _left = 100,
        _bottom = 100,
        _alpha = 1,
        _scale = 1,
        _level = 1,
        _strata = "MEDIUM",
        _enabled = true,
        _checked = false,
        _text = "",
        _value = 0,
        _minVal = 0,
        _maxVal = 100,
        _vScroll = 0,
        _vScrollRange = 0,
        _scrollChild = nil,
        _points = {},
        _children = {},
        _regions = {},
        _focused = false,
        _cursorPos = 0,
        _highlight = { 0, 0 },
    }

    if parent and type(parent) == "table" and parent._children then
        table.insert(parent._children, frame)
    end
    if name and type(name) == "string" then
        _G[name] = frame
    end

    function frame:GetName() return self.name end
    function frame:GetObjectType() return self.frameType end
    function frame:GetParent() return self.parent end
    function frame:SetParent(p) self.parent = p end
    function frame:GetChildren() return unpack(self._children) end

    -- Events & Scripts
    function frame:RegisterEvent(ev) self.events[ev] = true end
    function frame:UnregisterEvent(ev) self.events[ev] = nil end
    function frame:UnregisterAllEvents() self.events = {} end
    function frame:IsEventRegistered(ev) return self.events[ev] and true or false end
    function frame:SetScript(scriptType, fn) self.scripts[scriptType] = fn end
    function frame:GetScript(scriptType) return self.scripts[scriptType] end
    function frame:HasScript() return true end
    function frame:HookScript(scriptType, fn)
        local prev = self.scripts[scriptType]
        if prev then
            self.scripts[scriptType] = function(...)
                prev(...)
                return fn(...)
            end
        else
            self.scripts[scriptType] = fn
        end
    end

    -- Visibility & layering
    function frame:Show()
        local wasShown = self._shown
        self._shown = true
        if not wasShown and self.scripts["OnShow"] then
            self.scripts["OnShow"](self)
        end
    end
    function frame:Hide()
        local wasShown = self._shown
        self._shown = false
        if wasShown and self.scripts["OnHide"] then
            self.scripts["OnHide"](self)
        end
    end
    function frame:SetShown(v)
        if v then self:Show() else self:Hide() end
    end
    function frame:IsShown() return self._shown end
    function frame:IsVisible() return self._shown end
    function frame:SetAlpha(a) self._alpha = a or 1 end
    function frame:GetAlpha() return self._alpha end
    function frame:SetScale(s) self._scale = s or 1 end
    function frame:GetScale() return self._scale end
    function frame:GetEffectiveScale() return self._scale end
    function frame:SetFrameStrata(s) self._strata = s end
    function frame:GetFrameStrata() return self._strata end
    function frame:SetFrameLevel(l) self._level = l or 1 end
    function frame:GetFrameLevel() return self._level end
    function frame:SetToplevel() end
    function frame:Raise() end
    function frame:Lower() end
    function frame:SetIgnoreParentAlpha() end
    function frame:SetIgnoreParentScale() end
    function frame:SetClipsChildren() end

    -- Geometry
    function frame:SetPoint(...) table.insert(self._points, { ... }) end
    function frame:SetAllPoints() self._points = { { "ALL" } } end
    function frame:ClearAllPoints() self._points = {} end
    function frame:GetNumPoints() return #self._points end
    function frame:GetPoint(i)
        local p = self._points[i or 1]
        if not p then return nil end
        return unpack(p)
    end
    function frame:SetWidth(w) self._width = w or 0 end
    function frame:GetWidth() return self._width end
    function frame:SetHeight(h) self._height = h or 0 end
    function frame:GetHeight() return self._height end
    function frame:SetSize(w, h) self._width = w or 0; self._height = h or 0 end
    function frame:GetSize() return self._width, self._height end
    function frame:GetLeft() return self._left end
    function frame:GetRight() return self._left + self._width end
    function frame:GetBottom() return self._bottom end
    function frame:GetTop() return self._bottom + self._height end
    function frame:GetCenter() return self._left + self._width * 0.5, self._bottom + self._height * 0.5 end
    function frame:GetRect() return self._left, self._bottom, self._width, self._height end
    function frame:SetClampedToScreen() end
    function frame:SetClampRectInsets() end
    function frame:SetMovable(v) self._movable = v and true or false end
    function frame:IsMovable() return self._movable == true end
    function frame:SetResizable(v) self._resizable = v and true or false end
    function frame:IsResizable() return self._resizable == true end
    function frame:SetResizeBounds() end
    function frame:SetMinResize() end
    function frame:SetMaxResize() end
    function frame:SetUserPlaced() end
    function frame:StartMoving() end
    function frame:StartSizing() end
    function frame:StopMovingOrSizing() end

    -- Mouse & Keyboard
    function frame:EnableMouse() end
    function frame:EnableMouseWheel() end
    function frame:EnableKeyboard() end
    function frame:SetPropagateKeyboardInput() end
    function frame:RegisterForClicks() end
    function frame:RegisterForDrag() end
    function frame:SetHitRectInsets() end
    function frame:SetHyperlinksEnabled() end
    function frame:IsMouseOver() return false end

    -- Backdrop & Regions
    function frame:SetBackdrop(bd) self._backdrop = bd end
    function frame:SetBackdropColor(...) self._backdropColor = { ... } end
    function frame:SetBackdropBorderColor(...) self._backdropBorderColor = { ... } end
    function frame:CreateTexture()
        local t = createMockRegion("Texture", self)
        table.insert(self._regions, t)
        return t
    end
    function frame:CreateMaskTexture()
        local t = createMockRegion("MaskTexture", self)
        table.insert(self._regions, t)
        return t
    end
    function frame:CreateFontString()
        local fs = createMockRegion("FontString", self)
        table.insert(self._regions, fs)
        return fs
    end

    -- Button / CheckButton
    function frame:Enable() self._enabled = true end
    function frame:Disable() self._enabled = false end
    function frame:SetEnabled(v) self._enabled = v and true or false end
    function frame:IsEnabled() return self._enabled end
    function frame:SetChecked(v) self._checked = v and true or false end
    function frame:GetChecked() return self._checked end
    function frame:SetNormalTexture() end
    function frame:SetPushedTexture() end
    function frame:SetHighlightTexture() end
    function frame:SetDisabledTexture() end
    function frame:SetCheckedTexture() end
    function frame:SetNormalFontObject() end
    function frame:SetHighlightFontObject() end
    function frame:SetDisabledFontObject() end
    function frame:GetFontString()
        if not self._buttonFS then
            self._buttonFS = createMockRegion("FontString", self)
        end
        return self._buttonFS
    end
    function frame:Click(button)
        if self.scripts["OnClick"] then
            self.scripts["OnClick"](self, button or "LeftButton", false)
        end
    end

    -- EditBox
    local function fireEditBoxTextChanged(self)
        if self.frameType == "EditBox" and self.scripts["OnTextChanged"] and not self._inOnTextChanged then
            self._inOnTextChanged = true
            local ok, err = pcall(self.scripts["OnTextChanged"], self, false)
            self._inOnTextChanged = false
            if not ok then
                error(err, 0)
            end
        end
    end
    function frame:SetText(t)
        self._text = t ~= nil and tostring(t) or ""
        self._cursorPos = #self._text
        fireEditBoxTextChanged(self)
    end
    function frame:GetText() return self._text end
    function frame:Insert(t)
        self._text = self._text .. tostring(t or "")
        self._cursorPos = #self._text
        fireEditBoxTextChanged(self)
    end
    function frame:SetFont() end
    function frame:SetFontObject() end
    function frame:SetTextColor() end
    function frame:SetTextInsets() end
    function frame:SetAutoFocus() end
    function frame:SetMultiLine() end
    function frame:SetMaxLetters() end
    function frame:SetMaxBytes() end
    function frame:SetNumeric() end
    function frame:SetHistoryLines() end
    function frame:AddHistoryLine() end
    function frame:SetAltArrowKeyMode() end
    function frame:SetFocus() self._focused = true end
    function frame:ClearFocus() self._focused = false end
    function frame:HasFocus() return self._focused end
    function frame:SetCursorPosition(p) self._cursorPos = p or 0 end
    function frame:GetCursorPosition() return self._cursorPos end
    function frame:HighlightText(s, e) self._highlight = { s or 0, e or #self._text } end
    function frame:SetJustifyH() end
    function frame:SetJustifyV() end

    -- ScrollFrame
    function frame:SetScrollChild(child) self._scrollChild = child end
    function frame:GetScrollChild() return self._scrollChild end
    function frame:SetVerticalScroll(v) self._vScroll = v or 0 end
    function frame:GetVerticalScroll() return self._vScroll end
    function frame:GetVerticalScrollRange()
        if self._scrollChild and self._scrollChild._height then
            return math.max(0, self._scrollChild._height - self._height)
        end
        return self._vScrollRange
    end
    function frame:UpdateScrollChildRect() end

    -- Slider / StatusBar
    function frame:SetMinMaxValues(lo, hi) self._minVal = lo or 0; self._maxVal = hi or 100 end
    function frame:GetMinMaxValues() return self._minVal, self._maxVal end
    function frame:SetValue(v) self._value = v or 0 end
    function frame:GetValue() return self._value end
    function frame:SetValueStep() end
    function frame:SetObeyStepOnDrag() end
    function frame:SetOrientation() end
    function frame:SetThumbTexture() end
    function frame:SetStatusBarTexture() end
    function frame:SetStatusBarColor() end

    -- ScrollingMessageFrame / GameTooltip helpers
    function frame:SetFading() end
    function frame:SetMaxLines() end
    function frame:SetInsertMode() end
    function frame:SetIndentedWordWrap() end
    function frame:AddMessage() end
    function frame:Clear() end
    function frame:SetOwner() end
    function frame:AddLine() end
    function frame:AddDoubleLine() end
    function frame:SetHyperlink() end

    table.insert(state.frames, frame)
    return frame
end

---Temporarily overrides a global `_G[name]` and automatically restores it on `Mock.Reset()`.
function Mock.Stub(name, val)
    if stubbedGlobals[name] == nil then
        local prev = _G[name]
        stubbedGlobals[name] = (prev == nil) and NIL_SENTINEL or prev
    end
    _G[name] = val
end

local function restoreStubs()
    for name, orig in pairs(stubbedGlobals) do
        if orig == NIL_SENTINEL then
            _G[name] = nil
        else
            _G[name] = orig
        end
        stubbedGlobals[name] = nil
    end
end

function Mock.Reset()
    restoreStubs()
    _G["POBCore"] = nil
    _G["POBUI"] = nil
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
    _G.SquawkerDB = nil
    _G.SlashCmdList = {}
    _G.UISpecialFrames = {}
    _G.DEFAULT_CHAT_FRAME = {
        messages = {},
        GetID = function() return 1 end,
        AddMessage = function(self, msg)
            table.insert(self.messages, msg)
        end,
    }
    state.frames = {}
    state.timers = {}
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

---Advances mock clock by `seconds`. If `runDueTimers` is true, executes any timers due at or before the new time.
function Mock.AdvanceTime(seconds, runDueTimers)
    state.now = state.now + (tonumber(seconds) or 0)
    if runDueTimers then
        Mock.FlushTimers(true)
    end
end

---Executes queued `C_Timer.After` / `NewTimer` callbacks.
---When `onlyDue` is true, only timers with `dueAt <= state.now` are fired.
function Mock.FlushTimers(onlyDue)
    local guard = 0
    while #state.timers > 0 and guard < 100 do
        guard = guard + 1
        local runBatch = {}
        local keep = {}
        for i = 1, #state.timers do
            local entry = state.timers[i]
            if not entry.cancelled then
                if (not onlyDue) or (entry.dueAt <= state.now) then
                    table.insert(runBatch, entry)
                else
                    table.insert(keep, entry)
                end
            end
        end
        state.timers = keep
        if #runBatch == 0 then
            break
        end
        for i = 1, #runBatch do
            local entry = runBatch[i]
            if not entry.cancelled then
                entry.fn()
            end
        end
    end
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
    _G.issecretvalue = function(v)
        return v == Mock.SECRET
    end
    _G.hasanysecretvalues = function(...)
        local check = _G.issecretvalue
        for i = 1, select("#", ...) do
            local v = select(i, ...)
            if (type(check) == "function" and check(v) == true) or v == Mock.SECRET then
                return true
            end
        end
        return false
    end
    _G.C_Timer = {
        After = function(delay, fn)
            if type(fn) == "function" then
                table.insert(state.timers, {
                    dueAt = state.now + (tonumber(delay) or 0),
                    fn = fn,
                    cancelled = false,
                })
            end
        end,
        NewTimer = function(delay, fn)
            local entry = {
                dueAt = state.now + (tonumber(delay) or 0),
                fn = fn,
                cancelled = false,
            }
            if type(fn) == "function" then
                table.insert(state.timers, entry)
            end
            return {
                Cancel = function() entry.cancelled = true end,
                IsCancelled = function() return entry.cancelled end,
            }
        end,
        NewTicker = function(_, fn)
            local cancelled = false
            return {
                Cancel = function() cancelled = true end,
                IsCancelled = function() return cancelled end,
                _fn = fn,
            }
        end,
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
    _G.IsShiftKeyDown = function() return false end
    _G.IsControlKeyDown = function() return false end
    _G.IsAltKeyDown = function() return false end
    _G.InCombatLockdown = function() return false end
    _G.GetCursorPosition = function() return 0, 0 end
    _G.GetScreenWidth = function() return 1920 end
    _G.GetScreenHeight = function() return 1080 end
    _G.hooksecurefunc = function(tblOrName, fnName, hookFn)
        if type(tblOrName) == "string" then
            local orig = _G[tblOrName]
            local cb = fnName
            _G[tblOrName] = function(...)
                local r = orig and orig(...)
                cb(...)
                return r
            end
        elseif type(tblOrName) == "table" and type(fnName) == "string" then
            local orig = tblOrName[fnName]
            tblOrName[fnName] = function(...)
                local r = orig and orig(...)
                hookFn(...)
                return r
            end
        end
    end

    -- Reset optional WoW globals so no test can leak into another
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
    _G.ChatEdit_GetLastTellTarget = nil
    _G.GetDefaultLanguage = nil
    _G.GetNumLanguages = nil
    _G.GetLanguageByIndex = nil
    _G.SOUNDKIT = nil
    _G.PlaySound = nil
    _G.IsInGuild = nil
    _G.GetGuildInfo = nil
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
    _G.SetOverrideBindingClick = nil
    _G.ClearOverrideBindings = nil
    _G.ChatFrame_SendTell = nil
    _G.ChatFrame_SendBNetTell = nil

    _G.CreateFrame = createMockFrame
    _G.UIParent = createMockFrame("Frame", "UIParent", nil)
    _G.UIParent:SetSize(1920, 1080)
    _G.Minimap = createMockFrame("Frame", "Minimap", _G.UIParent)
    _G.Minimap:SetSize(140, 140)
    _G.GameTooltip = createMockFrame("GameTooltip", "GameTooltip", _G.UIParent)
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

local compiledChunkCache = {}
local tocEntriesCache = {}
local fileExistsCache = {}

local function fileExists(path)
    local cached = fileExistsCache[path]
    if cached ~= nil then
        return cached
    end
    local f = io.open(path, "r")
    if f then
        f:close()
        fileExistsCache[path] = true
        return true
    end
    fileExistsCache[path] = false
    return false
end

---Loads a WoW addon module file with `(addonName, ns)` varargs.
---Caches the compiled Lua 5.1 chunk prototype per path so repeated test setups
---skip disk I/O and re-parsing while still executing with fresh locals/closures.
function Mock.LoadModule(path, addonName, ns)
    local chunk = compiledChunkCache[path]
    if not chunk then
        local err
        chunk, err = loadfile(path)
        if not chunk then
            error("Failed to compile " .. path .. ": " .. tostring(err))
        end
        compiledChunkCache[path] = chunk
    end
    return chunk(addonName, ns)
end

---Loads the shared POBCore library (`libs/POBCore/Safe.lua`, `libs/POBCore/Identity.lua`).
function Mock.LoadPOBCore(addonName)
    Mock.LoadModule("libs/POBCore/Safe.lua", addonName or "POBCore", {})
    Mock.LoadModule("libs/POBCore/Identity.lua", addonName or "POBCore", {})
    return _G["POBCore"]
end

---Loads the shared POBUI library (`libs/POBUI/Theme.lua` and `libs/POBUI/Widgets.lua`).
function Mock.LoadPOBUI(addonName)
    Mock.LoadModule("libs/POBUI/Theme.lua", addonName or "POBUI", {})
    Mock.LoadModule("libs/POBUI/Widgets.lua", addonName or "POBUI", {})
    return _G["POBUI"]
end

---Parses a `.toc` file and loads every referenced `.lua` file in exact TOC order.
function Mock.LoadAddonFromTOC(tocPath, addonName, ns)
    ns = ns or {}
    local entries = tocEntriesCache[tocPath]
    if not entries then
        local fh, err = io.open(tocPath, "r")
        if not fh then
            error("Failed to open TOC " .. tostring(tocPath) .. ": " .. tostring(err))
        end
        local baseDir = tocPath:match("^(.*[/\\])") or ""
        entries = {}
        for rawLine in fh:lines() do
            local line = rawLine:gsub("\r$", ""):match("^%s*(.-)%s*$")
            if line ~= "" and line:sub(1, 1) ~= "#" then
                local rel = line:gsub("\\", "/")
                if rel:sub(-4):lower() == ".lua" then
                    local fullPath = baseDir .. rel
                    if not fileExists(fullPath) then
                        local libSub = rel:match("^[Ll]ibs/(.+)$")
                        if libSub then
                            fullPath = "libs/" .. libSub
                        end
                    end
                    entries[#entries + 1] = { fullPath = fullPath, rel = rel }
                end
            end
        end
        fh:close()
        tocEntriesCache[tocPath] = entries
    end
    local loaded = {}
    for i = 1, #entries do
        local entry = entries[i]
        Mock.LoadModule(entry.fullPath, addonName, ns)
        loaded[i] = entry.rel
    end
    return ns, loaded
end

---Creates a fresh Squawker namespace loaded with Constants, Util, and Store (plus optional split modules).
function Mock.LoadSquawkerCore()
    Mock.LoadPOBCore("Squawker")
    Mock.LoadPOBUI("Squawker")
    local ns = {}
    local base = "addons/Squawker/src/"
    local files = {
        "Core/Constants.lua",
        "Core/Util.lua",
        "Core/Comm.lua",
        "Core/WhatsNew.lua",
        "Core/WhatsNew/v1_4_0.lua",
        "Core/WhatsNew/v1_3_0.lua",
        "Core/WhatsNew/v1_2_0.lua",
        "Core/WhatsNew/v1_1_0.lua",
        "Core/WhatsNew/v1_0_1.lua",
        "Core/WhatsNew/v1_0_0.lua",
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
        local fullPath = base .. files[i]
        if fileExists(fullPath) then
            Mock.LoadModule(fullPath, "Squawker", ns)
        end
    end
    return ns
end

---Loads Squawker's Actions modules into an existing namespace (or a fresh core namespace).
function Mock.LoadSquawkerActions(ns)
    ns = ns or Mock.LoadSquawkerCore()
    local base = "addons/Squawker/src/"
    local files = {
        "Social/PlayerActions.lua",
        "Social/Presence.lua",
        "Social/AutoThank.lua",
        "Social/WhisperInvite.lua",
        "Social/Ding.lua",
        "Social/FriendsActions.lua",
        "Social/GuildActions.lua",
        "Social/GuildBankSync.lua",
        "Chat/Party/Actions.lua",
        "Chat/Party/Voice.lua",
        "Chat/Party/Stats.lua",
        "Chat/Party/Awards.lua",
        "Chat/Party/Backfill.lua",
        "Chat/Actions.lua",
        "Chat/Typing.lua",
        "Chat/Interactions.lua",
        "Chat/FocusGuard.lua",
        "Chat/BlizzardChat.lua",
    }
    for i = 1, #files do
        Mock.LoadModule(base .. files[i], "Squawker", ns)
    end
    return ns
end

---Loads Squawker's Chat UI modules (Widgets + Window/Compose/Sidebar/Messages) without creating frames.
function Mock.LoadSquawkerChatUI(ns)
    ns = ns or Mock.LoadSquawkerActions()
    local base = "addons/Squawker/src/"
    local files = {
        "UI/Widgets.lua",
        "Chat/Window.lua",
        "Chat/InsertPicker.lua",
        "Chat/Compose.lua",
        "Chat/Sidebar.lua",
        "Chat/SidebarMenus.lua",
        "Chat/Messages.lua",
        "Chat/Party/PartyBar.lua",
    }
    for i = 1, #files do
        Mock.LoadModule(base .. files[i], "Squawker", ns)
    end
    return ns
end

---Loads the entire Squawker addon in exact `Squawker.toc` order.
function Mock.LoadSquawkerFull(ns)
    return Mock.LoadAddonFromTOC("addons/Squawker/src/Squawker.toc", "Squawker", ns)
end

return Mock
