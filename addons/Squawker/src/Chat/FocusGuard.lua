---@type string, SquawkerNS
local _, ns = ...

local Store = ns.Store
local Util = ns.Util

---@class SquawkerFocusGuard
local FocusGuard = {}
ns.FocusGuard = FocusGuard

local IDLE_COMMIT_SECONDS = 0.60
local PROSE_WORD_WINDOW_SECONDS = 0.40
local ACTIVE_PROSE_SUPPRESS_SECONDS = 0.85
local CLEAN_TAP_MAX_SECONDS = 0.18
local CHORD_HOLD_SECONDS = 0.22
local CHORD_HOLD_COMBAT_SECONDS = 0.16
local SINGLE_HOLD_SECONDS = 0.45
local SINGLE_HOLD_COMBAT_SECONDS = 0.36
local STALE_HELD_KEY_SECONDS = 1.50
local REPEAT_RUN_COUNT = 4
local REPEAT_RUN_WINDOW_SECONDS = 1.20
local MOVING_PROSE_GRACE_SECONDS = 0.75
local BORDER_FLASH_SECONDS = 0.35

local MOVEMENT_ACTIONS = {
    "MOVEFORWARD",
    "MOVEBACKWARD",
    "STRAFELEFT",
    "STRAFERIGHT",
    "TURNLEFT",
    "TURNRIGHT",
    "JUMP",
    "MOVEANDSTEER",
    "TOGGLEAUTORUN",
}

local DEFAULT_MOVEMENT_KEYS = {
    "W",
    "A",
    "S",
    "D",
    "Q",
    "E",
    "SPACE",
}

---@class SquawkerFocusGuardKeyInfo
---@field key string
---@field char string
---@field isSpace boolean

---@class SquawkerFocusGuardEntry
---@field editBox EditBox
---@field worldOnly boolean
---@field keyboardHooked boolean
---@field borderFrame? Frame
---@field onRollback? fun(restoredText: string)
---@field cleanText string
---@field cleanCursor integer
---@field lastSeenText string
---@field burstActive boolean
---@field burstFirstChar? string
---@field burstSingleCharOnly boolean
---@field burstCharsAdded integer
---@field burstStartedAt number
---@field burstChorded boolean
---@field burstChordStartedAt number
---@field burstPrimaryKey? string
---@field burstPrimaryDownAt number
---@field heldMoveKeys table<string, number>
---@field heldMoveCount integer
---@field lastInputAt number
---@field lastProseAt number
---@field rollingBack boolean
---@field timerToken integer
---@field flashToken integer

---@type SquawkerFocusGuardEntry[]
local entries = {}
---@type table<EditBox, SquawkerFocusGuardEntry>
local entriesByBox = {}

---@type table<string, SquawkerFocusGuardKeyInfo>?
local cachedKeyMap = nil
---@type table<string, SquawkerFocusGuardKeyInfo>?
local cachedCharMap = nil
local worldFrameHooked = false

---@return number
local function nowTime()
    return (GetTime and GetTime()) or 0
end

---@return boolean
local function isInCombat()
    return (InCombatLockdown and InCombatLockdown()) and true or false
end

---@return boolean
local function isMouselookActive()
    if IsMouselooking and IsMouselooking() then
        return true
    end
    if IsMouseButtonDown and IsMouseButtonDown("RightButton") then
        return true
    end
    return false
end

---@return boolean
local function hasModifierDown()
    if IsShiftKeyDown and IsShiftKeyDown() then
        return true
    end
    if IsControlKeyDown and IsControlKeyDown() then
        return true
    end
    if IsAltKeyDown and IsAltKeyDown() then
        return true
    end
    return false
end

---@return boolean
function FocusGuard.IsEnabled()
    if Store and Store.GetAutoReleaseFocusOnMove then
        return Store.GetAutoReleaseFocusOnMove()
    end
    return true
end

function FocusGuard.InvalidateBindings()
    cachedKeyMap = nil
    cachedCharMap = nil
end

---Parses a WoW keybinding token into an unmodified printable movement key info, or nil if non-printable/modified.
---@param rawKey any
---@return SquawkerFocusGuardKeyInfo?
local function parsePrintableMovementKey(rawKey)
    if Util.HasSecret(rawKey) or type(rawKey) ~= "string" or rawKey == "" then
        return nil
    end
    local key = rawKey:upper()
    -- Modified bindings (e.g. SHIFT-W, CTRL-SPACE) or mouse/gamepad bindings are not swallowed as plain letters
    if #key > 1 and key:find("-", 1, true) then
        return nil
    end
    if key == "SPACE" then
        return { key = "SPACE", char = " ", isSpace = true }
    end
    -- Single printable ASCII character excluding '/' (slash command prefix)
    if #key == 1 and key ~= "/" then
        local byte = key:byte(1)
        if byte and byte >= 33 and byte <= 126 then
            return { key = key, char = key:lower(), isSpace = false }
        end
    end
    return nil
end

---@return table<string, SquawkerFocusGuardKeyInfo> keyMap, table<string, SquawkerFocusGuardKeyInfo> charMap
function FocusGuard.GetMovementKeyMap()
    if cachedKeyMap and cachedCharMap then
        return cachedKeyMap, cachedCharMap
    end

    ---@type table<string, SquawkerFocusGuardKeyInfo>
    local keyMap = {}
    ---@type table<string, SquawkerFocusGuardKeyInfo>
    local charMap = {}
    local lookupSucceeded = false

    local function addKey(rawKey)
        local info = parsePrintableMovementKey(rawKey)
        if info then
            keyMap[info.key] = info
            charMap[info.char] = info
        end
    end

    if type(GetBindingKey) == "function" then
        for i = 1, #MOVEMENT_ACTIONS do
            local ok, keys = pcall(function()
                return { GetBindingKey(MOVEMENT_ACTIONS[i]) }
            end)
            if ok and type(keys) == "table" then
                lookupSucceeded = true
                for j = 1, #keys do
                    addKey(keys[j])
                end
            end
        end
    end

    if not lookupSucceeded then
        for i = 1, #DEFAULT_MOVEMENT_KEYS do
            addKey(DEFAULT_MOVEMENT_KEYS[i])
        end
    end

    cachedKeyMap = keyMap
    cachedCharMap = charMap
    return keyMap, charMap
end

---@param entry SquawkerFocusGuardEntry
---@param textOverride? string
local function commitCleanSnapshot(entry, textOverride)
    local txt = (textOverride ~= nil) and textOverride or (entry.editBox:GetText() or "")
    entry.cleanText = txt
    local curPos = entry.editBox.GetCursorPosition and entry.editBox:GetCursorPosition() or nil
    if type(curPos) == "number" and curPos >= 0 and curPos <= #txt then
        entry.cleanCursor = curPos
    else
        entry.cleanCursor = #txt
    end
    entry.burstActive = false
    entry.burstFirstChar = nil
    entry.burstSingleCharOnly = true
    entry.burstCharsAdded = 0
    entry.burstStartedAt = 0
    entry.burstChorded = false
    entry.burstChordStartedAt = 0
    entry.burstPrimaryKey = nil
    entry.burstPrimaryDownAt = 0
    entry.timerToken = entry.timerToken + 1
end

---@param entry SquawkerFocusGuardEntry
local function clearHeldKeys(entry)
    entry.heldMoveKeys = {}
    entry.heldMoveCount = 0
    entry.burstPrimaryKey = nil
    entry.burstPrimaryDownAt = 0
    entry.burstChorded = false
    entry.burstChordStartedAt = 0
    entry.timerToken = entry.timerToken + 1
end

---@param entry SquawkerFocusGuardEntry
---@param now number
local function pruneStaleHeldKeys(entry, now)
    if entry.heldMoveCount == 0 then
        return
    end
    local count = 0
    for k, downAt in pairs(entry.heldMoveKeys) do
        if (now - downAt) > STALE_HELD_KEY_SECONDS then
            entry.heldMoveKeys[k] = nil
        else
            count = count + 1
        end
    end
    entry.heldMoveCount = count
    if count < 2 then
        entry.burstChorded = false
        entry.burstChordStartedAt = 0
    end
    if count == 0 then
        entry.burstPrimaryKey = nil
        entry.burstPrimaryDownAt = 0
    end
end

---@param entry SquawkerFocusGuardEntry
---@param textOverride? string
local function commitIdleBurstIfDue(entry, textOverride)
    if entry.burstActive and entry.heldMoveCount == 0 and (nowTime() - entry.lastInputAt) >= IDLE_COMMIT_SECONDS then
        commitCleanSnapshot(entry, textOverride)
    end
end

---@param entry SquawkerFocusGuardEntry
local function flashComposeBorder(entry)
    local frame = entry.borderFrame
    if not frame or not (ns.Widgets and ns.Widgets.SetBorderColor and ns.Theme) then
        return
    end
    entry.flashToken = entry.flashToken + 1
    local token = entry.flashToken
    ns.Widgets.SetBorderColor(frame, ns.Theme.BORDER_GOLD or ns.Theme.ACCENT)
    if C_Timer and C_Timer.After then
        C_Timer.After(BORDER_FLASH_SECONDS, function()
            if entry.flashToken == token then
                ns.Widgets.SetBorderColor(frame, ns.Theme.BORDER_SUBTLE)
            end
        end)
    end
end

---@param entry SquawkerFocusGuardEntry
---@param doRollback boolean
---@param flashBorder boolean
---@return boolean released
local function triggerRelease(entry, doRollback, flashBorder)
    if not FocusGuard.IsEnabled() then
        return false
    end
    local eb = entry.editBox
    if not eb or not (eb.HasFocus and eb:HasFocus()) then
        return false
    end

    commitIdleBurstIfDue(entry)
    clearHeldKeys(entry)

    if doRollback and not entry.worldOnly and entry.burstActive then
        local target = entry.cleanText or ""
        local cur = eb:GetText() or ""
        if cur ~= target then
            entry.rollingBack = true
            eb:SetText(target)
            if eb.SetCursorPosition then
                eb:SetCursorPosition(math.min(#target, entry.cleanCursor or #target))
            end
            entry.rollingBack = false
            entry.lastSeenText = target
        end
        if entry.onRollback then
            entry.onRollback(target)
        end
    end

    entry.burstActive = false
    entry.burstFirstChar = nil
    entry.burstSingleCharOnly = true
    entry.burstCharsAdded = 0
    entry.burstStartedAt = 0

    eb:ClearFocus()
    if ns.Typing and ns.Typing.NotifyStopped then
        ns.Typing.NotifyStopped()
    end
    if flashBorder then
        flashComposeBorder(entry)
    end
    return true
end

---@param prevText string
---@param newText string
---@return string? insertedChar
local function extractSingleInsertedChar(prevText, newText)
    if #newText ~= (#prevText + 1) then
        return nil
    end
    if newText:sub(1, #prevText) == prevText then
        return newText:sub(#newText, #newText)
    end
    local diffIdx = nil
    for i = 1, #prevText do
        if prevText:byte(i) ~= newText:byte(i) then
            diffIdx = i
            break
        end
    end
    if not diffIdx then
        return newText:sub(#newText, #newText)
    end
    if newText:sub(diffIdx + 1) == prevText:sub(diffIdx) then
        return newText:sub(diffIdx, diffIdx)
    end
    return nil
end

---@param entry SquawkerFocusGuardEntry
---@param now number
---@return boolean
local function isActivelyTypingProse(entry, now)
    return entry.lastProseAt > 0 and (now - entry.lastProseAt) <= ACTIVE_PROSE_SUPPRESS_SECONDS
end

---@param entry SquawkerFocusGuardEntry
local function installKeyboardHooks(entry)
    if entry.keyboardHooked then
        return
    end
    local eb = entry.editBox
    if not eb or not eb.HookScript then
        return
    end
    entry.keyboardHooked = true

    eb:HookScript("OnEditFocusGained", function(self)
        clearHeldKeys(entry)
        local txt = self:GetText() or ""
        entry.lastSeenText = txt
        commitCleanSnapshot(entry, txt)
    end)

    eb:HookScript("OnEditFocusLost", function(self)
        clearHeldKeys(entry)
        if not entry.rollingBack then
            local txt = self:GetText() or ""
            entry.lastSeenText = txt
            commitCleanSnapshot(entry, txt)
        end
    end)

    eb:HookScript("OnKeyDown", function(self, rawKey)
        if not FocusGuard.IsEnabled() or entry.rollingBack or entry.worldOnly then
            return
        end
        if Util.HasSecret(rawKey) or type(rawKey) ~= "string" or rawKey == "" then
            return
        end
        local now = nowTime()
        if hasModifierDown() then
            -- Modifier press (e.g. Shift for capitals) means intentional typing; clear any held movement keys
            -- so a missed OnKeyUp across Shift can never form a phantom chord later.
            clearHeldKeys(entry)
            entry.lastProseAt = now
            return
        end

        local key = rawKey:upper()
        local keyMap = FocusGuard.GetMovementKeyMap()
        local moveInfo = keyMap[key]
        if not moveInfo then
            -- Any non-movement key confirms active prose typing and clears any lingering held movement keys.
            clearHeldKeys(entry)
            entry.lastProseAt = now
            return
        end

        pruneStaleHeldKeys(entry, now)
        -- If a previous burst sat idle without any held movement keys, commit it before starting fresh
        commitIdleBurstIfDue(entry, self:GetText() or "")

        -- 1. Mouselook + any movement key is an immediate, unambiguous movement attempt
        if isMouselookActive() then
            if not entry.burstActive then
                commitCleanSnapshot(entry, self:GetText() or "")
                entry.burstActive = true
            end
            triggerRelease(entry, true, true)
            return
        end

        -- 2. While actively typing prose (non-movement key pressed recently), never trigger
        --    chord or single-key hold heuristics so fast key rollover cannot drop chat focus.
        if isActivelyTypingProse(entry, now) then
            return
        end

        local baseText = entry.burstActive and entry.cleanText or (self:GetText() or "")
        local isSlashCommand = baseText:match("^%s*/") ~= nil

        local existingDownAt = entry.heldMoveKeys[key]
        if existingDownAt then
            -- OS key-repeat fired OnKeyDown again while the key remained physically held
            local holdThreshold = isInCombat() and SINGLE_HOLD_COMBAT_SECONDS or SINGLE_HOLD_SECONDS
            if not isSlashCommand
                and entry.burstActive
                and entry.burstSingleCharOnly
                and (not moveInfo.isSpace or entry.cleanText == "")
                and (now - existingDownAt) >= holdThreshold
            then
                triggerRelease(entry, true, true)
            end
            return
        end

        entry.heldMoveKeys[key] = now
        entry.heldMoveCount = entry.heldMoveCount + 1

        -- Exempt slash commands (e.g. "/w ") from movement chord / hold timer heuristics
        if isSlashCommand then
            return
        end

        if entry.heldMoveCount == 1 and not entry.burstPrimaryKey then
            entry.burstPrimaryKey = key
            entry.burstPrimaryDownAt = now
            entry.timerToken = entry.timerToken + 1
            local token = entry.timerToken
            local holdThreshold = isInCombat() and SINGLE_HOLD_COMBAT_SECONDS or SINGLE_HOLD_SECONDS
            if C_Timer and C_Timer.After then
                C_Timer.After(holdThreshold, function()
                    if entry.timerToken ~= token or not FocusGuard.IsEnabled() then
                        return
                    end
                    local tNow = nowTime()
                    if isActivelyTypingProse(entry, tNow) then
                        return
                    end
                    local downAt = entry.heldMoveKeys[key]
                    if downAt
                        and entry.burstActive
                        and entry.burstSingleCharOnly
                        and (not moveInfo.isSpace or entry.cleanText == "")
                        and (tNow - downAt) >= (holdThreshold - 0.005)
                    then
                        triggerRelease(entry, true, true)
                    end
                end)
            end
        elseif entry.heldMoveCount >= 2 then
            if not entry.burstChorded then
                entry.burstChorded = true
                entry.burstChordStartedAt = now
            end
            local chordStart = entry.burstChordStartedAt
            local chordThreshold = isInCombat() and CHORD_HOLD_COMBAT_SECONDS or CHORD_HOLD_SECONDS
            local elapsedOverlap = now - chordStart
            if elapsedOverlap >= chordThreshold then
                if not entry.burstActive then
                    commitCleanSnapshot(entry, self:GetText() or "")
                    entry.burstActive = true
                end
                triggerRelease(entry, true, true)
            elseif C_Timer and C_Timer.After then
                entry.timerToken = entry.timerToken + 1
                local token = entry.timerToken
                local waitSeconds = math.max(0.01, chordThreshold - elapsedOverlap)
                C_Timer.After(waitSeconds, function()
                    if entry.timerToken ~= token
                        or not FocusGuard.IsEnabled()
                        or not entry.burstChorded
                        or entry.heldMoveCount < 2
                    then
                        return
                    end
                    local tNow = nowTime()
                    if isActivelyTypingProse(entry, tNow) then
                        return
                    end
                    if entry.burstChordStartedAt > 0 and (tNow - entry.burstChordStartedAt) >= (chordThreshold - 0.005) then
                        if not entry.burstActive then
                            commitCleanSnapshot(entry, self:GetText() or "")
                            entry.burstActive = true
                        end
                        triggerRelease(entry, true, true)
                    end
                end)
            end
        end
    end)

    eb:HookScript("OnKeyUp", function(_, rawKey)
        if Util.HasSecret(rawKey) or type(rawKey) ~= "string" or rawKey == "" then
            return
        end
        local key = rawKey:upper()
        local downAt = entry.heldMoveKeys[key]
        if not downAt then
            return
        end
        entry.heldMoveKeys[key] = nil
        entry.heldMoveCount = math.max(0, entry.heldMoveCount - 1)
        if entry.heldMoveCount < 2 then
            entry.burstChorded = false
            entry.burstChordStartedAt = 0
        end
        local heldFor = nowTime() - downAt
        if entry.heldMoveCount == 0 then
            entry.burstPrimaryKey = nil
            entry.burstPrimaryDownAt = 0
            entry.burstChorded = false
            entry.timerToken = entry.timerToken + 1
            -- Commit clean movement letters that immediately follow normal prose words (e.g. final 'a' in "mana")
            if heldFor <= CLEAN_TAP_MAX_SECONDS and entry.lastProseAt > 0 and (nowTime() - entry.lastProseAt) <= PROSE_WORD_WINDOW_SECONDS then
                commitCleanSnapshot(entry)
            end
        end
    end)

    eb:HookScript("OnTextChanged", function(self, userInput)
        if entry.rollingBack or entry.worldOnly then
            return
        end
        local text = self:GetText() or ""
        if not userInput then
            entry.lastSeenText = text
            commitCleanSnapshot(entry, text)
            return
        end

        local now = nowTime()
        local prevText = entry.lastSeenText or ""
        if entry.burstActive and entry.heldMoveCount == 0 and (now - entry.lastInputAt) >= IDLE_COMMIT_SECONDS then
            commitCleanSnapshot(entry, prevText)
        end

        entry.lastSeenText = text
        entry.lastInputAt = now

        local insertedChar = (not hasModifierDown()) and extractSingleInsertedChar(prevText, text) or nil
        local _, charMap = FocusGuard.GetMovementKeyMap()
        local charInfo = insertedChar and charMap[insertedChar:lower()] or nil

        if not charInfo then
            clearHeldKeys(entry)
            entry.lastProseAt = now
            commitCleanSnapshot(entry, text)
            return
        end

        local cLower = charInfo.char
        if not entry.burstActive then
            entry.cleanText = prevText
            entry.cleanCursor = #prevText
            entry.burstActive = true
            entry.burstFirstChar = cLower
            entry.burstSingleCharOnly = true
            entry.burstCharsAdded = 1
            entry.burstStartedAt = now
        else
            entry.burstCharsAdded = entry.burstCharsAdded + 1
            if cLower ~= entry.burstFirstChar then
                entry.burstSingleCharOnly = false
            end
        end

        if not FocusGuard.IsEnabled() then
            return
        end

        if isMouselookActive() then
            triggerRelease(entry, true, true)
            return
        end

        local isSlashCommand = (entry.cleanText or ""):match("^%s*/") ~= nil
        if not isSlashCommand
            and entry.burstSingleCharOnly
            and entry.burstCharsAdded >= REPEAT_RUN_COUNT
            and (not charInfo.isSpace or entry.cleanText == "")
            and (entry.heldMoveCount > 0 or (now - entry.burstStartedAt) <= REPEAT_RUN_WINDOW_SECONDS)
        then
            triggerRelease(entry, true, true)
        end
    end)
end

---@class SquawkerFocusGuardRegisterOpts
---@field worldOnly? boolean
---@field borderFrame? Frame
---@field onRollback? fun(restoredText: string)

---Registers an EditBox for accidental-movement focus protection.
---Calling Register again on an already-registered EditBox upgrades its options in place.
---@param editBox? EditBox
---@param opts? SquawkerFocusGuardRegisterOpts
---@return SquawkerFocusGuardEntry?
function FocusGuard.Register(editBox, opts)
    if not editBox or type(editBox) ~= "table" then
        return nil
    end
    opts = opts or {}
    local worldOnly = (opts.worldOnly == true)
    local existing = entriesByBox[editBox]
    if existing then
        if not worldOnly then
            existing.worldOnly = false
        end
        if opts.borderFrame then
            existing.borderFrame = opts.borderFrame
        end
        if opts.onRollback then
            existing.onRollback = opts.onRollback
        end
        if not existing.worldOnly then
            installKeyboardHooks(existing)
        end
        return existing
    end

    local initialText = (editBox.GetText and editBox:GetText()) or ""
    ---@type SquawkerFocusGuardEntry
    local entry = {
        editBox = editBox,
        worldOnly = worldOnly,
        keyboardHooked = false,
        borderFrame = opts.borderFrame,
        onRollback = opts.onRollback,
        cleanText = initialText,
        cleanCursor = #initialText,
        lastSeenText = initialText,
        burstActive = false,
        burstFirstChar = nil,
        burstSingleCharOnly = true,
        burstCharsAdded = 0,
        burstStartedAt = 0,
        burstChorded = false,
        burstChordStartedAt = 0,
        burstPrimaryKey = nil,
        burstPrimaryDownAt = 0,
        heldMoveKeys = {},
        heldMoveCount = 0,
        lastInputAt = 0,
        lastProseAt = 0,
        rollingBack = false,
        timerToken = 0,
        flashToken = 0,
    }
    entriesByBox[editBox] = entry
    table.insert(entries, entry)

    if not entry.worldOnly then
        installKeyboardHooks(entry)
    end
    return entry
end

---@param requireIdleProse? boolean
---@return boolean releasedAny
local function releaseFocusedEntries(requireIdleProse)
    if not FocusGuard.IsEnabled() then
        return false
    end
    local now = nowTime()
    local released = false
    for i = 1, #entries do
        local entry = entries[i]
        local eb = entry.editBox
        if eb and eb.HasFocus and eb:HasFocus() then
            local recentlyTypedProse = requireIdleProse
                and entry.lastProseAt > 0
                and (now - entry.lastProseAt) < MOVING_PROSE_GRACE_SECONDS
            if not recentlyTypedProse then
                if triggerRelease(entry, true, false) then
                    released = true
                end
            end
        end
    end
    return released
end

---Called when the player clicks directly on the 3D world (`WorldFrame`).
---@param _button? string
---@return boolean released
function FocusGuard.OnWorldMouseDown(_button)
    if not FocusGuard.IsEnabled() then
        return false
    end
    if IsModifiedClick and IsModifiedClick("CHATLINK") then
        return false
    end
    return releaseFocusedEntries(false)
end

---Called when camera mouselook or turning starts (`PLAYER_STARTED_LOOKING`, `PLAYER_STARTED_TURNING`).
---@return boolean released
function FocusGuard.OnCameraOrWorldControl()
    return releaseFocusedEntries(false)
end

---Called when character movement starts (`PLAYER_STARTED_MOVING`), preserving focus if the player is actively typing prose while autorunning.
---@return boolean released
function FocusGuard.OnPlayerStartedMoving()
    return releaseFocusedEntries(true)
end

---Snapshots any focused compose draft cleanly when combat begins (`PLAYER_REGEN_DISABLED`).
function FocusGuard.OnCombatStarted()
    for i = 1, #entries do
        local entry = entries[i]
        if not entry.worldOnly and entry.editBox and entry.editBox.HasFocus and entry.editBox:HasFocus() then
            commitIdleBurstIfDue(entry)
            if not entry.burstActive then
                commitCleanSnapshot(entry)
            end
        end
    end
end

function FocusGuard.Init()
    if worldFrameHooked then
        return
    end
    local wf = _G["WorldFrame"]
    if type(wf) == "table" and type(wf.HookScript) == "function" then
        local ok = pcall(wf.HookScript, wf, "OnMouseDown", function(_, button)
            FocusGuard.OnWorldMouseDown(button)
        end)
        if ok then
            worldFrameHooked = true
        end
    end
end
