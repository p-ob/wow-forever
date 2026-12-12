---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store

---@type SquawkerActions
local Actions = ns.Actions or {}
ns.Actions = Actions

local RECOMMENDED_BLIZZ_MESSAGES = {
    { group = "SAY", label = "Say" },
    { group = "YELL", label = "Yell" },
    { group = "WHISPER", label = "Whisper" },
    { group = "BN_WHISPER", label = "BNet" },
    { group = "PARTY", label = "Party" },
    { group = "RAID", label = "Raid" },
    { group = "RAID_WARNING", label = "Raid Warning" },
    { group = "INSTANCE_CHAT", label = "Instance" },
    { group = "GUILD", label = "Guild", requireGuild = true },
    { group = "LOOT", label = "Loot" },
}

---@return SquawkerChatConfigAudit
function Actions.AuditBlizzardChatConfig()
    ---@type SquawkerChatConfigAudit
    local audit = {
        hasIssues = false,
        missingMessages = {},
        missingMessageGroups = {},
        missingChannels = {},
        summary = "",
    }

    local getWinMsgs = _G["GetChatWindowMessages"]

    -- 1. Check message types enabled in Blizzard's General tab (ChatFrame1)
    if type(getWinMsgs) == "function" then
        local ok, msgs = pcall(function() return { getWinMsgs(1) } end)
        if ok and type(msgs) == "table" and #msgs > 0 then
            local enabled = {}
            for i = 1, #msgs do
                if type(msgs[i]) == "string" then
                    enabled[msgs[i]:upper()] = true
                end
            end
            local inGuild = (IsInGuild and IsInGuild()) and true or false
            for i = 1, #RECOMMENDED_BLIZZ_MESSAGES do
                local req = RECOMMENDED_BLIZZ_MESSAGES[i]
                if (not req.requireGuild or inGuild) and not enabled[req.group] then
                    table.insert(audit.missingMessages, req.label)
                    table.insert(audit.missingMessageGroups, req.group)
                end
            end
        end
    end

    -- 2. Check core server channels (General when outside an instance)
    local inInst = (IsInInstance and select(1, IsInInstance())) and true or false
    if not inInst and GetChannelList then
        local list = { GetChannelList() }
        local joined = {}
        for i = 1, #list, 3 do
            local rawName = list[i + 1]
            local disabled = list[i + 2]
            if type(rawName) == "string" and not disabled then
                local norm = Util.NormalizeChannelName(rawName, rawName):lower()
                joined[norm] = true
            end
        end

        if #list > 0 and not joined["general"] then
            table.insert(audit.missingChannels, "General")
        end
    end

    local allLabels = {}
    for i = 1, #audit.missingChannels do
        table.insert(allLabels, "#" .. audit.missingChannels[i])
    end
    for i = 1, #audit.missingMessages do
        table.insert(allLabels, audit.missingMessages[i])
    end

    if #allLabels > 0 then
        audit.hasIssues = true
        local preview = {}
        for i = 1, math.min(#allLabels, 5) do
            preview[i] = allLabels[i]
        end
        local extra = (#allLabels > 5) and (" +" .. (#allLabels - 5)) or ""
        audit.summary = "Blizzard General chat missing: " .. table.concat(preview, ", ") .. extra
    end

    return audit
end

---@return boolean fixedAny
function Actions.FixBlizzardChatConfig()
    local audit = Actions.AuditBlizzardChatConfig()
    if not audit.hasIssues then
        return false
    end

    local addMsgs = _G["AddChatWindowMessages"]
    local addChan = _G["AddChatWindowChannel"]
    local changed = false

    if type(addMsgs) == "function" then
        for i = 1, #audit.missingMessageGroups do
            local grp = audit.missingMessageGroups[i]
            pcall(addMsgs, 1, grp)
            if grp == "PARTY" then
                pcall(addMsgs, 1, "PARTY_LEADER")
            elseif grp == "INSTANCE_CHAT" then
                pcall(addMsgs, 1, "INSTANCE_CHAT_LEADER")
            elseif grp == "RAID" then
                pcall(addMsgs, 1, "RAID_LEADER")
            elseif grp == "WHISPER" then
                pcall(addMsgs, 1, "WHISPER_INFORM")
            elseif grp == "BN_WHISPER" then
                pcall(addMsgs, 1, "BN_WHISPER_INFORM")
            end
            changed = true
        end
    end

    for i = 1, #audit.missingChannels do
        local chName = audit.missingChannels[i]
        if JoinPermanentChannel then
            pcall(JoinPermanentChannel, chName, "", 1, false)
            changed = true
        elseif JoinChannelByName then
            pcall(JoinChannelByName, chName, "", 1, false)
            changed = true
        end
        if type(addChan) == "function" then
            pcall(addChan, 1, chName)
            changed = true
        end
    end

    if changed then
        Util.Print("Restored recommended channels & message types on Blizzard General chat.")
        if C_Timer and C_Timer.After then
            C_Timer.After(0.5, function()
                if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.Refresh then
                    ns.UI.ChatWindow.Refresh()
                end
                if ns.UI and ns.UI.SettingsWindow and ns.UI.SettingsWindow.Refresh then
                    ns.UI.SettingsWindow.Refresh()
                end
            end)
        end
    end
    return changed
end

local blizzChatHooksInstalled = false
local applyingBlizzChatVis = false
local pendingBlizzChatVis = false

---@param frame any
---@param hidden boolean
---@param toggleHyperlinks? boolean
local function setBlizzFrameHidden(frame, hidden, toggleHyperlinks)
    if not frame or type(frame) ~= "table" then
        return
    end
    if frame.SetAlpha then
        pcall(frame.SetAlpha, frame, hidden and 0 or 1)
    end
    if InCombatLockdown and InCombatLockdown() then
        pendingBlizzChatVis = true
        return
    end
    if frame.EnableMouse then
        pcall(frame.EnableMouse, frame, not hidden)
    end
    if toggleHyperlinks and frame.SetHyperlinksEnabled then
        pcall(frame.SetHyperlinksEnabled, frame, not hidden)
    end
end

function Actions.FlushDeferredBlizzardChatVisibility()
    if not pendingBlizzChatVis then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        return
    end
    pendingBlizzChatVis = false
    Actions.ApplyBlizzardChatVisibility()
end

function Actions.ApplyBlizzardChatVisibility()
    if applyingBlizzChatVis then
        return
    end
    applyingBlizzChatVis = true
    local hidden = Store.GetHideBlizzardChat()
    if not (InCombatLockdown and InCombatLockdown()) then
        pendingBlizzChatVis = false
    end

    local maxWindows = tonumber(_G["NUM_CHAT_WINDOWS"]) or 10
    for i = 1, maxWindows do
        local cf = _G["ChatFrame" .. i]
        if cf then
            setBlizzFrameHidden(cf, hidden, true)
            local eb = _G["ChatFrame" .. i .. "EditBox"]
            if eb and eb.SetIgnoreParentAlpha then
                if InCombatLockdown and InCombatLockdown() then
                    pendingBlizzChatVis = true
                else
                    pcall(eb.SetIgnoreParentAlpha, eb, hidden and true or false)
                end
            end
        end
        setBlizzFrameHidden(_G["ChatFrame" .. i .. "Tab"], hidden, false)
        setBlizzFrameHidden(_G["ChatFrame" .. i .. "ButtonFrame"], hidden, false)
    end

    setBlizzFrameHidden(_G["GeneralDockManager"], hidden, false)
    setBlizzFrameHidden(_G["QuickJoinToastButton"], hidden, false)
    setBlizzFrameHidden(_G["ChatFrameMenuButton"], hidden, false)
    setBlizzFrameHidden(_G["ChatFrameChannelButton"], hidden, false)

    if hidden and not blizzChatHooksInstalled and hooksecurefunc then
        blizzChatHooksInstalled = true
        local function reassertFrameHidden(chatFrame)
            if not Store.GetHideBlizzardChat() or applyingBlizzChatVis then
                return
            end
            if type(chatFrame) == "table" then
                applyingBlizzChatVis = true
                setBlizzFrameHidden(chatFrame, true, true)
                local name = chatFrame.GetName and chatFrame:GetName() or nil
                if type(name) == "string" and name ~= "" then
                    setBlizzFrameHidden(_G[name .. "Tab"], true, false)
                    setBlizzFrameHidden(_G[name .. "ButtonFrame"], true, false)
                end
                applyingBlizzChatVis = false
                return
            end
            Actions.ApplyBlizzardChatVisibility()
        end
        local function reassertTabHidden(chatTab)
            if not Store.GetHideBlizzardChat() or applyingBlizzChatVis then
                return
            end
            if type(chatTab) == "table" then
                applyingBlizzChatVis = true
                setBlizzFrameHidden(chatTab, true, false)
                applyingBlizzChatVis = false
                return
            end
            Actions.ApplyBlizzardChatVisibility()
        end
        if _G["FCF_FadeInChatFrame"] then
            hooksecurefunc("FCF_FadeInChatFrame", reassertFrameHidden)
        end
        if _G["FCF_FadeOutChatFrame"] then
            hooksecurefunc("FCF_FadeOutChatFrame", reassertFrameHidden)
        end
        if _G["FCFTab_UpdateAlpha"] then
            hooksecurefunc("FCFTab_UpdateAlpha", reassertTabHidden)
        end
    end

    applyingBlizzChatVis = false
    if ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.SyncCloseButton then
        ns.UI.MainWindow.SyncCloseButton()
    end
end

local whisperInterceptInstalled = false
local interceptingWhisper = false
local pendingInterceptBox = nil

---@param editBox any
---@return boolean intercepted
function Actions.HandleBlizzardWhisperActivate(editBox)
    if interceptingWhisper or not editBox or type(editBox) ~= "table" or not editBox.GetAttribute then
        return false
    end
    if not (ns.UI and ns.UI.ChatWindow) then
        return false
    end
    local shouldIntercept = (ns.UI.ChatWindow.IsShown and ns.UI.ChatWindow.IsShown())
        or (Store.GetHideBlizzardChat and Store.GetHideBlizzardChat())
        or (Store.GetChatCaptureEnter and Store.GetChatCaptureEnter())
    if not shouldIntercept then
        return false
    end

    local chatType = editBox:GetAttribute("chatType")
    local tellTarget = editBox:GetAttribute("tellTarget")
    if hasanysecretvalues and hasanysecretvalues(chatType, tellTarget) then
        return false
    end
    if (chatType ~= "WHISPER" and chatType ~= "BN_WHISPER") or type(tellTarget) ~= "string" or tellTarget == "" then
        return false
    end

    local currentText = (editBox.GetText and editBox:GetText()) or ""
    if hasanysecretvalues and hasanysecretvalues(currentText) then
        return false
    end
    if type(currentText) == "string" and currentText:sub(1, 1) == "/" then
        return false
    end

    local function closeBlizzEditBox()
        local deactivate = _G["ChatEdit_DeactivateChat"]
        if type(deactivate) == "function" then
            pcall(deactivate, editBox)
        elseif editBox.ClearFocus then
            pcall(editBox.ClearFocus, editBox)
        end
    end

    if chatType == "BN_WHISPER" then
        local bnetKey = nil
        local getBNetId = _G["BNet_GetBNetIDAccount"]
        if type(getBNetId) == "function" then
            local ok, acctId = pcall(getBNetId, tellTarget)
            if ok and type(acctId) == "number" and acctId > 0 then
                bnetKey = Actions.ResolveBNetSender(acctId, tellTarget)
            end
        end
        if not bnetKey and Actions.FindBNetFriendByName then
            local found = Actions.FindBNetFriendByName(tellTarget)
            if found then
                bnetKey = found.bnetKey
            end
        end
        if not bnetKey then
            return false
        end

        interceptingWhisper = true
        pcall(function()
            closeBlizzEditBox()
            ns.UI.ChatWindow.OpenBNetDM(bnetKey)
        end)
        interceptingWhisper = false
        return true
    end

    -- Standard character WHISPER
    local playerKey = (Store.FindPlayerByName and Store.FindPlayerByName(tellTarget)) or Util.NormalizePlayer(tellTarget)
    if type(playerKey) ~= "string" or playerKey == "" then
        return false
    end

    interceptingWhisper = true
    pcall(function()
        closeBlizzEditBox()
        ns.UI.ChatWindow.OpenDM(playerKey)
    end)
    interceptingWhisper = false
    return true
end

---@param editBox any
local function scheduleWhisperIntercept(editBox)
    if interceptingWhisper or not editBox or pendingInterceptBox == editBox then
        return
    end
    pendingInterceptBox = editBox
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function()
            local box = pendingInterceptBox
            pendingInterceptBox = nil
            if box then
                Actions.HandleBlizzardWhisperActivate(box)
            end
        end)
    else
        pendingInterceptBox = nil
        Actions.HandleBlizzardWhisperActivate(editBox)
    end
end

function Actions.InstallWhisperIntercept()
    if whisperInterceptInstalled then
        return
    end
    whisperInterceptInstalled = true

    -- Hook Blizzard's chat EditBoxes directly so every entry point (Friends list,
    -- Guild roster, UnitPopup, ChatFrameUtil.SendTell/SendBNetTell, /w, R) is caught.
    local maxWindows = tonumber(_G["NUM_CHAT_WINDOWS"]) or 10
    for i = 1, maxWindows do
        local eb = _G["ChatFrame" .. i .. "EditBox"]
        if eb and eb.HookScript then
            eb:HookScript("OnEditFocusGained", function(self)
                scheduleWhisperIntercept(self)
            end)
        end
    end

    if hooksecurefunc then
        if _G["ChatEdit_ActivateChat"] then
            hooksecurefunc("ChatEdit_ActivateChat", function(editBox)
                scheduleWhisperIntercept(editBox)
            end)
        end
        if _G["ChatEdit_UpdateHeader"] then
            hooksecurefunc("ChatEdit_UpdateHeader", function(editBox)
                if editBox and editBox.HasFocus and editBox:HasFocus() then
                    scheduleWhisperIntercept(editBox)
                end
            end)
        end
    end
end

local defaultChatCaptureInstalled = false
local capturingDefaultChat = false
local defaultChatRefreshPending = false

---@param msg any
---@param chatID any
---@return boolean captured
function Actions.HandleDefaultChatAddMessage(msg, chatID)
    if capturingDefaultChat then
        return false
    end
    if not (Store.GetHideBlizzardChat and Store.GetHideBlizzardChat()) then
        return false
    end
    if chatID ~= nil then
        -- Blizzard CHAT_MSG_* events pass a numeric ChatTypeInfo ID; Squawker already captures those directly.
        return false
    end
    if Util.HasSecret(msg) or type(msg) ~= "string" then
        return false
    end
    local trimmed = Util.Trim(msg)
    if trimmed == "" then
        return false
    end
    if Actions._echoingToBlizzard then
        return false
    end

    capturingDefaultChat = true
    local ok, recorded, threadId = pcall(Store.RecordSystemMessage, "addon", trimmed, "", nil, nil)
    capturingDefaultChat = false

    if ok and recorded then
        if ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.OnNewMessage then
            ns.UI.ChatWindow.OnNewMessage(threadId or "channel:System", true, trimmed)
        end
        if not defaultChatRefreshPending then
            defaultChatRefreshPending = true
            local function doRefresh()
                defaultChatRefreshPending = false
                if ns.UI and ns.UI.MainWindow and ns.UI.MainWindow.Refresh then
                    ns.UI.MainWindow.Refresh({ fullChat = false })
                elseif ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.RefreshPending then
                    ns.UI.ChatWindow.RefreshPending()
                end
            end
            if C_Timer and C_Timer.After then
                local delay = (ns.Config and ns.Config.REFRESH_THROTTLE_SECONDS) or 0.1
                C_Timer.After(delay, doRefresh)
            else
                doRefresh()
            end
        end
        return true
    end
    return false
end

function Actions.InstallDefaultChatCapture()
    if defaultChatCaptureInstalled then
        return
    end
    local frame = _G["DEFAULT_CHAT_FRAME"]
    if not frame or type(frame.AddMessage) ~= "function" then
        return
    end
    defaultChatCaptureInstalled = true
    if hooksecurefunc then
        hooksecurefunc(frame, "AddMessage", function(_, msg, _, _, _, chatID)
            Actions.HandleDefaultChatAddMessage(msg, chatID)
        end)
    end
end
