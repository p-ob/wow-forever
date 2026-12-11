---@type string, SquawkerNS
local _, ns = ...

local Layout = ns.Layout
local Theme = ns.Theme
local Util = ns.Util
local Store = ns.Store
local Actions = ns.Actions
local Widgets = ns.Widgets

ns.UI = ns.UI or {}
---@class SquawkerDetailDrawer
local DetailDrawer = {}
ns.UI.DetailDrawer = DetailDrawer

-- Grouped into two tables so DetailDrawer stays well under Lua 5.1's 60-upvalue limit
local ui = {
    portraitBorders = {},
}

local state = {
    msgPool = {},
    currentPlayerKey = nil,
    currentZoneId = nil,
    currentSearchQuery = "",
    lastContentHeight = 1,
    pinnedToBottom = true,
}

---@param self SquawkerDetailMsgItem
local function showRowEchoTooltip(self)
    if not GameTooltip or not self.msgEntry then
        return
    end
    local hasLiveLine = Store.GetMessageLineID(self.msgEntry) ~= nil
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Message Actions", Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    if hasLiveLine then
        GameTooltip:AddLine("Left-click: echo to chat for Report  ·  Right-click: Copy Message or Report.", Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3], true)
    else
        GameTooltip:AddLine("Left-click: echo to chat  ·  Right-click: Copy Message.", Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3], true)
    end
    GameTooltip:Show()
end

---@param index integer
---@return SquawkerDetailMsgItem
local function getOrCreateMessageItem(index)
    local item = state.msgPool[index]
    if item then
        return item
    end

    item = CreateFrame("Button", nil, ui.scrollChild) --[[@as SquawkerDetailMsgItem]]
    item:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local highlight = item:CreateTexture(nil, "BACKGROUND")
    highlight:SetAllPoints(item)
    highlight:SetColorTexture(1.00, 0.84, 0.30, 0.12)
    highlight:Hide()
    item.highlight = highlight

    local hoverBg = item:CreateTexture(nil, "BACKGROUND", nil, 1)
    hoverBg:SetAllPoints(item)
    hoverBg:SetColorTexture(0.75, 0.62, 0.35, 0.14)
    hoverBg:Hide()
    item.hoverBg = hoverBg

    local text = item:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    local fontPath, _, fontFlags = text:GetFont()
    if fontPath then
        text:SetFont(fontPath, 12, fontFlags or "")
    end
    text:SetPoint("TOPLEFT", item, "TOPLEFT", 2, -2)
    text:SetPoint("TOPRIGHT", item, "TOPRIGHT", -2, -2)
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    text:SetWordWrap(true)
    item.text = text

    local divider = item:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("BOTTOMLEFT", item, "BOTTOMLEFT", 0, 0)
    divider:SetPoint("BOTTOMRIGHT", item, "BOTTOMRIGHT", 0, 0)
    divider:SetHeight(1)
    Widgets.SetColor(divider, Theme.DIVIDER)
    item.divider = divider

    item:SetScript("OnEnter", function(self)
        self.hoverBg:Show()
        if not self._hoveringLink then
            showRowEchoTooltip(self)
        end
    end)
    item:SetScript("OnLeave", function(self)
        self._hoveringLink = false
        self.hoverBg:Hide()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    Widgets.AttachChatHyperlinks(item, {
        onFallbackLeave = function(self)
            if self:IsMouseOver() then
                showRowEchoTooltip(self --[[@as SquawkerDetailMsgItem]])
            elseif GameTooltip then
                GameTooltip:Hide()
            end
        end,
    })

    item:SetScript("OnClick", function(self, button)
        if self._lastLinkClick and (GetTime() - self._lastLinkClick) < 0.1 then
            return
        end
        if not state.currentPlayerKey or not self.msgEntry then
            return
        end
        local playerKey = state.currentPlayerKey --[[@as string]]
        local msgEntry = self.msgEntry
        if button == "RightButton" then
            local p = Store.GetPlayer(playerKey)
            local heading = Util.ColorizeName((p and p.name) or playerKey, p and p.class or nil)
            local cleanCopy = Util.StripChatFormatting(tostring(msgEntry.m or ""):gsub("^%[To [^%]]+%]%s*", ""))
            ---@type SquawkerContextMenuItem[]
            local items = {
                {
                    label = "Copy Message",
                    onClick = function()
                        if ns.UI and ns.UI.CopyDialog then
                            ns.UI.CopyDialog.Show(cleanCopy, "Copy Message (Ctrl+C)")
                        end
                    end,
                },
                { isDivider = true },
                {
                    label = "Echo to Blizzard Chat (Report)",
                    onClick = function()
                        Actions.EchoChatLink(playerKey, Store.GetPlayer(playerKey), msgEntry)
                    end,
                },
            }
            Widgets.ShowContextMenu(heading, items)
        else
            Actions.EchoChatLink(playerKey, Store.GetPlayer(playerKey), msgEntry)
        end
    end)

    state.msgPool[index] = item
    return item
end

local function getMaxScroll()
    local viewHeight = (ui.scrollFrame and ui.scrollFrame:GetHeight()) or 1
    return math.max(0, state.lastContentHeight - viewHeight)
end

local function updateScrollbar()
    if not ui.scrollFrame or not ui.scrollTrack then
        return
    end
    local viewHeight = ui.scrollFrame:GetHeight() or 1
    local cur = ui.scrollFrame:GetVerticalScroll() or 0
    local maxScroll = getMaxScroll()
    state.pinnedToBottom = (maxScroll <= 2) or (cur >= (maxScroll - 6))
    Widgets.UpdateScrollbar(ui.scrollTrack, viewHeight, math.max(viewHeight, state.lastContentHeight), cur)
end

---@param list SquawkerBreakdownItem[]
---@param maxItems integer
---@return string
local function formatBreakdownList(list, maxItems)
    if #list == 0 then
        return "none"
    end
    local parts = {}
    local limit = math.min(#list, maxItems)
    for i = 1, limit do
        parts[i] = string.format("%s: %d", list[i].name, list[i].count)
    end
    if #list > limit then
        parts[#parts + 1] = "+" .. (#list - limit) .. " more"
    end
    return table.concat(parts, "  ·  ")
end

---@param playerKey string
---@param player SquawkerPlayer
local function renderSummary(playerKey, player)
    local displayHeading = Util.ColorizeName(player.name or playerKey, player.class)
    local isSelf = Util.IsSelfPlayer(playerKey, player)
    local presence = (not isSelf) and Actions.GetPlayerPresence(playerKey, player) or nil
    local friendInfo = presence and presence.friendInfo or Actions.GetFriendInfo(playerKey, player)
    local isOffline = (presence ~= nil) and (presence.status == "offline")
    if isSelf then
        displayHeading = displayHeading .. " |cffffd100(You)|r"
    else
        if friendInfo then
            displayHeading = displayHeading .. " " .. Actions.FormatFriendTag(friendInfo)
        end
        if isOffline then
            displayHeading = displayHeading .. " |cff8c96a6(Offline)|r"
        end
    end
    ui.titleText:SetText(displayHeading)

    Widgets.SetRacePortrait(ui.portraitTexture, player.race, player.sex, player.class)
    local r, g, b = Util.GetClassRGB(player.class)
    for i = 1, #ui.portraitBorders do
        ui.portraitBorders[i]:SetColorTexture(r, g, b, 0.85)
    end

    local faction = player.faction or Util.GetFactionFromRace(player.race)
    local hasFactionIcon = Widgets.SetFactionIcon(ui.factionIcon, faction)
    ui.factionIcon:SetShown(hasFactionIcon)
    ui.subtitleText:ClearAllPoints()
    if hasFactionIcon then
        ui.subtitleText:SetPoint("TOPLEFT", ui.portraitFrame, "TOPRIGHT", 25, -1)
    else
        ui.subtitleText:SetPoint("TOPLEFT", ui.portraitFrame, "TOPRIGHT", 8, -1)
    end
    ui.subtitleText:SetPoint("TOPRIGHT", ui.profileBox, "TOPRIGHT", 0, -1)
    ui.subtitleText:SetText(Util.FormatPlayerSubtitle(player))

    local total = player.total or 0
    local avgChars = total > 0 and math.floor(((player.chars or 0) / total) + 0.5) or 0
    local avgWords = total > 0 and (math.floor((((player.words or 0) / total) * 10) + 0.5) / 10) or 0
    ui.statsText:SetText(string.format(
        "%d msgs  |  avg %d ch / %.1f w  |  %s",
        total,
        avgChars,
        avgWords,
        Util.FormatRelativeTime(player.lastSeen)
    ))

    local metaParts = {}
    if isOffline and presence and presence.bnetOnline then
        local bnText = (presence.bnetCharacter and presence.bnetCharacter ~= "")
            and ("|cff52c8ffPlaying " .. presence.bnetCharacter .. "|r")
            or "|cff52c8ffOnline on Battle.net|r"
        table.insert(metaParts, bnText)
    end
    if friendInfo and friendInfo.note then
        table.insert(metaParts, "|cff55e68aNote:|r |cfff2e6cc" .. friendInfo.note .. "|r")
    end
    if type(player.previousNames) == "table" and #player.previousNames > 0 then
        table.insert(metaParts, "|cff8c96a6aka " .. table.concat(player.previousNames, ", ") .. "|r")
    end
    if player.guild and player.guild ~= "" then
        table.insert(metaParts, "|cff6fd68a<" .. player.guild .. ">|r")
    end
    if player.lastArea and player.lastArea ~= "" then
        local ago = player.lastWhoAt and (" (" .. Util.FormatRelativeTime(player.lastWhoAt) .. ")") or ""
        table.insert(metaParts, "|cffc8d2e0" .. player.lastArea .. "|r|cff7c8798" .. ago .. "|r")
    end
    if #metaParts > 0 then
        ui.whoMetaText:SetText(table.concat(metaParts, "  ·  "))
    else
        ui.whoMetaText:SetText("|cff5e6775Click /who for level, guild & live zone|r")
    end

    if ui.whoBtn and ui.whoBtn._label then
        ui.whoBtn._label:SetText(Actions.IsWhoPending() and "..." or "/who")
    end
    local canWho = (not isOffline) or (presence ~= nil and not presence.isLive)
    local canBNetWhisper = isOffline
        and presence ~= nil
        and presence.bnetOnline == true
        and type(presence.bnetKey) == "string"
        and presence.bnetKey ~= ""
        and (ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.OpenBNetDM ~= nil)
    local canWhisper = (not isSelf) and ((not isOffline) or canBNetWhisper)
    local canInspect = isSelf or (not isOffline)
    Widgets.SetActionButtonEnabled(ui.whoBtn, canWho)
    Widgets.SetActionButtonEnabled(ui.whisperBtn, canWhisper)
    Widgets.SetActionButtonEnabled(ui.inspectBtn, canInspect)
    if ui.friendBtn and ui.friendBtn._label then
        local isCharFriend = Actions.IsCharacterFriend and Actions.IsCharacterFriend(playerKey, player) or false
        ui.friendBtn._label:SetText(isCharFriend and "Unfriend" or "+Friend")
    end
    Widgets.SetActionButtonEnabled(ui.friendBtn, not isSelf)
    if ui.ignoreBtn and ui.ignoreBtn._label then
        local ignored = Actions.IsIgnored(playerKey, player)
        ui.ignoreBtn._label:SetText(ignored and "Unignore" or "Ignore")
    end
    Widgets.SetActionButtonEnabled(ui.ignoreBtn, not isSelf)

    local chBreakdown = Store.GetPlayerChannelBreakdown(playerKey, "all")
    ui.channelsText:SetText("|cff8c96a6Channels:|r " .. formatBreakdownList(chBreakdown, 4))

    local zoneBreakdown = Store.GetPlayerZoneBreakdown(playerKey, "all")
    if #zoneBreakdown > 0 then
        ui.zonesText:SetText("|cff8c96a6Zones:|r " .. formatBreakdownList(zoneBreakdown, 3))
    else
        ui.zonesText:SetText("|cff8c96a6Zones:|r |cff5e6775none recorded (zone channels only)|r")
    end
end

local MAX_DRAWER_MESSAGES = 200

---@param playerKey string
---@return integer shownCount, integer totalSaved
local function renderMessages(playerKey)
    local combined, totalSaved = Store.GetPlayerConversation(playerKey, state.currentZoneId)
    local contentWidth = math.max(180, Widgets.GetMeasuredWidth(ui.scrollFrame, 268) - 4)
    ui.scrollChild:SetWidth(contentWidth)

    local yOffset = 0
    local displayIdx = 0
    local startIdx = math.max(1, #combined - MAX_DRAWER_MESSAGES + 1)

    for i = startIdx, #combined do
        local record = combined[i]
        local entry = record.msg
        displayIdx = displayIdx + 1
        local item = getOrCreateMessageItem(displayIdx)
        local ts = Util.FormatMessageTimestamp(entry.t)
        local chan = Store.GetChannelName(entry.c)
        local zone = entry.z and Store.GetZoneName(entry.z) or nil
        local chanLabel = zone and (chan .. " · " .. zone) or chan
        local chanColor = Util.GetChannelColor(chan)

        local rawBody = tostring(entry.m or "")
        if record.isOutgoingDM then
            rawBody = rawBody:gsub("^%[To [^%]]+%]%s*", "")
            chanLabel = "You ->"
            chanColor = "ffb3ff"
        end

        local linkified = Util.FormatChatText(rawBody)
        local msgText, isMatch = Util.HighlightText(linkified, state.currentSearchQuery, "ffd84d")
        local line = string.format("|cff7c8798[%s]|r |cff%s[%s]|r %s", ts, chanColor, chanLabel, msgText)

        item:ClearAllPoints()
        item:SetPoint("TOPLEFT", ui.scrollChild, "TOPLEFT", 0, -yOffset)
        item:SetWidth(contentWidth)
        item.text:SetWidth(contentWidth - 4)
        item.text:SetText(line)
        item.highlight:SetShown(isMatch)
        item.msgEntry = entry

        local textHeight = item.text:GetStringHeight()
        if not textHeight or textHeight < 12 then
            textHeight = 14
        end
        local itemHeight = math.ceil(textHeight) + 8
        item:SetHeight(itemHeight)
        item.divider:Show()
        item:Show()

        yOffset = yOffset + itemHeight
    end

    if displayIdx > 0 then
        state.msgPool[displayIdx].divider:Hide()
    end

    for i = displayIdx + 1, #state.msgPool do
        state.msgPool[i].msgEntry = nil
        state.msgPool[i]:Hide()
    end

    if displayIdx == 0 then
        if state.currentZoneId then
            local zName = Store.GetZoneName(state.currentZoneId) or "this zone"
            ui.emptyText:SetText("No recent saved messages in " .. zName .. ".")
        else
            ui.emptyText:SetText("No saved messages for this player yet.")
        end
        ui.emptyText:Show()
        state.lastContentHeight = 1
        ui.scrollChild:SetHeight(1)
        ui.scrollFrame:SetVerticalScroll(0)
        return 0, totalSaved
    end

    ui.emptyText:Hide()
    state.lastContentHeight = math.max(1, yOffset)
    ui.scrollChild:SetHeight(state.lastContentHeight)
    local maxScroll = getMaxScroll()
    if state.pinnedToBottom then
        ui.scrollFrame:SetVerticalScroll(maxScroll)
    elseif ui.scrollFrame:GetVerticalScroll() > maxScroll then
        ui.scrollFrame:SetVerticalScroll(maxScroll)
    end
    return displayIdx, totalSaved
end

---@param preferredAnchor? Frame
function DetailDrawer.Reposition(preferredAnchor)
    if not ui.drawerFrame or state.userPositioned then
        return
    end
    local anchor = preferredAnchor
    if not anchor and ui.anchorFrame and ui.anchorFrame:IsShown() then
        anchor = ui.anchorFrame
    end
    if anchor and anchor:IsShown() then
        ui.drawerFrame:ClearAllPoints()
        local screenRight = UIParent and UIParent:GetRight() or 1200
        local anchorRight = anchor:GetRight() or 0
        if (anchorRight + Layout.DETAIL_WIDTH + (Layout.DRAWER_GAP * 2)) > screenRight then
            ui.drawerFrame:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -Layout.DRAWER_GAP, 0)
        else
            ui.drawerFrame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", Layout.DRAWER_GAP, 0)
        end
        -- Pin to UIParent so it stays put if the anchor window later moves or hides
        Widgets.AnchorToTopLeft(ui.drawerFrame)
        state.hasBeenPlaced = true
    elseif not state.hasBeenPlaced then
        -- First-ever placement with nothing to dock against; afterwards keep wherever it was
        ui.drawerFrame:ClearAllPoints()
        ui.drawerFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        state.hasBeenPlaced = true
    end
end

---@param preferredAnchor? Frame
function DetailDrawer.ResetPosition(preferredAnchor)
    state.userPositioned = false
    state.hasBeenPlaced = false
    if ui.drawerFrame and ui.drawerFrame:IsShown() then
        DetailDrawer.Reposition(preferredAnchor)
    end
end

function DetailDrawer.ApplyOpacity()
    if ui.drawerFrame then
        ui.drawerFrame:SetAlpha(Store.GetWindowOpacity())
    end
end

---@param height number
function DetailDrawer.SyncHeight(height)
    if not ui.drawerFrame or state.userPositioned or type(height) ~= "number" or height < Layout.MIN_MAIN_HEIGHT then
        return
    end
    local maxH = Layout.MAX_MAIN_HEIGHT or 760
    ui.drawerFrame:SetHeight(math.min(height, maxH))
    if ui.drawerFrame:IsShown() then
        local maxScroll = getMaxScroll()
        if ui.scrollFrame then
            if state.pinnedToBottom then
                ui.scrollFrame:SetVerticalScroll(maxScroll)
            elseif (ui.scrollFrame:GetVerticalScroll() or 0) > maxScroll then
                ui.scrollFrame:SetVerticalScroll(maxScroll)
            end
        end
        updateScrollbar()
    end
end

---@param parent Frame
---@param onClose? fun()
---@return Frame
function DetailDrawer.Create(parent, onClose)
    if ui.drawerFrame then
        return ui.drawerFrame
    end
    ui.anchorFrame = parent

    -- Parented to UIParent so Player Profiles work independently of Squawker - Analytics
    local drawerFrame = Widgets.CreateWowFrame("SquawkerDetailFrame", UIParent, Theme.BORDER)
    drawerFrame:SetSize(Layout.DETAIL_WIDTH, Layout.DETAIL_HEIGHT)
    drawerFrame:SetFrameStrata("MEDIUM")
    drawerFrame:SetMovable(true)
    drawerFrame:SetClampedToScreen(true)
    drawerFrame:EnableMouse(true)
    drawerFrame:Hide()
    drawerFrame:SetScript("OnHide", function()
        Util.PlayUISound("close")
    end)
    Widgets.RegisterEscClosable("SquawkerDetailFrame")
    ui.drawerFrame = drawerFrame

    local header = Widgets.CreateHeaderBar(drawerFrame, Layout.TITLE_HEIGHT)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        drawerFrame:StartMoving()
    end)
    header:SetScript("OnDragStop", function()
        drawerFrame:StopMovingOrSizing()
        state.userPositioned = true
        state.hasBeenPlaced = true
        Widgets.AnchorToTopLeft(drawerFrame, Store.SaveProfileWindowPosition)
    end)

    -- Restore the last position the player dragged the profile window to (persists across /reload)
    local saved = Store.GetProfileWindowPosition()
    if saved then
        drawerFrame:ClearAllPoints()
        drawerFrame:SetPoint(saved.point, UIParent, saved.relativePoint or saved.point, saved.x, saved.y)
        state.userPositioned = true
        state.hasBeenPlaced = true
    end

    ui.titleText = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ui.titleText:SetPoint("LEFT", header, "LEFT", 10, 0)
    ui.titleText:SetPoint("RIGHT", header, "RIGHT", -28, 0)
    ui.titleText:SetJustifyH("LEFT")
    ui.titleText:SetWordWrap(false)

    local closeBtn = Widgets.CreateCloseButton(header, function()
        DetailDrawer.Hide()
        if onClose then
            onClose()
        end
    end)
    closeBtn:SetPoint("RIGHT", header, "RIGHT", -4, 0)

    -- Profile card
    local profileBox = CreateFrame("Frame", nil, drawerFrame)
    profileBox:SetPoint("TOPLEFT", drawerFrame, "TOPLEFT", 10, -(Layout.TITLE_HEIGHT + 10))
    profileBox:SetPoint("TOPRIGHT", drawerFrame, "TOPRIGHT", -10, -(Layout.TITLE_HEIGHT + 10))
    profileBox:SetHeight(48)
    ui.profileBox = profileBox

    local portraitFrame = CreateFrame("Frame", nil, profileBox)
    portraitFrame:SetSize(44, 44)
    portraitFrame:SetPoint("LEFT", profileBox, "LEFT", 0, 0)
    ui.portraitFrame = portraitFrame

    local pBg = portraitFrame:CreateTexture(nil, "BACKGROUND")
    pBg:SetAllPoints(portraitFrame)
    pBg:SetColorTexture(0.04, 0.05, 0.07, 1)

    ui.portraitTexture = portraitFrame:CreateTexture(nil, "ARTWORK")
    ui.portraitTexture:SetPoint("TOPLEFT", portraitFrame, "TOPLEFT", 1, -1)
    ui.portraitTexture:SetPoint("BOTTOMRIGHT", portraitFrame, "BOTTOMRIGHT", -1, 1)

    local bTop = portraitFrame:CreateTexture(nil, "OVERLAY")
    bTop:SetPoint("TOPLEFT", portraitFrame, "TOPLEFT", 0, 0)
    bTop:SetPoint("TOPRIGHT", portraitFrame, "TOPRIGHT", 0, 0)
    bTop:SetHeight(1)

    local bBottom = portraitFrame:CreateTexture(nil, "OVERLAY")
    bBottom:SetPoint("BOTTOMLEFT", portraitFrame, "BOTTOMLEFT", 0, 0)
    bBottom:SetPoint("BOTTOMRIGHT", portraitFrame, "BOTTOMRIGHT", 0, 0)
    bBottom:SetHeight(1)

    local bLeft = portraitFrame:CreateTexture(nil, "OVERLAY")
    bLeft:SetPoint("TOPLEFT", portraitFrame, "TOPLEFT", 0, -1)
    bLeft:SetPoint("BOTTOMLEFT", portraitFrame, "BOTTOMLEFT", 0, 1)
    bLeft:SetWidth(1)

    local bRight = portraitFrame:CreateTexture(nil, "OVERLAY")
    bRight:SetPoint("TOPRIGHT", portraitFrame, "TOPRIGHT", 0, -1)
    bRight:SetPoint("BOTTOMRIGHT", portraitFrame, "BOTTOMRIGHT", 0, 1)
    bRight:SetWidth(1)

    ui.portraitBorders = { bTop, bBottom, bLeft, bRight }

    ui.factionIcon = profileBox:CreateTexture(nil, "ARTWORK")
    ui.factionIcon:SetSize(13, 13)
    ui.factionIcon:SetPoint("TOPLEFT", portraitFrame, "TOPRIGHT", 8, -1)

    ui.subtitleText = profileBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.subtitleText:SetPoint("TOPLEFT", portraitFrame, "TOPRIGHT", 25, -1)
    ui.subtitleText:SetPoint("TOPRIGHT", profileBox, "TOPRIGHT", 0, -1)
    ui.subtitleText:SetJustifyH("LEFT")
    ui.subtitleText:SetWordWrap(false)
    ui.subtitleText:SetTextColor(0.88, 0.91, 0.96)

    ui.whoMetaText = profileBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.whoMetaText:SetPoint("TOPLEFT", portraitFrame, "TOPRIGHT", 8, -16)
    ui.whoMetaText:SetPoint("TOPRIGHT", profileBox, "TOPRIGHT", 0, -16)
    ui.whoMetaText:SetJustifyH("LEFT")
    ui.whoMetaText:SetWordWrap(false)
    ui.whoMetaText:SetTextColor(0.75, 0.80, 0.88)

    ui.statsText = profileBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.statsText:SetPoint("BOTTOMLEFT", portraitFrame, "BOTTOMRIGHT", 8, 1)
    ui.statsText:SetPoint("BOTTOMRIGHT", profileBox, "BOTTOMRIGHT", 0, 1)
    ui.statsText:SetJustifyH("LEFT")
    ui.statsText:SetWordWrap(false)
    ui.statsText:SetTextColor(0.70, 0.76, 0.84)

    -- Compact action bar (/who, Whisper, Inspect, +Friend, Ignore)
    local actionBar = CreateFrame("Frame", nil, drawerFrame)
    actionBar:SetPoint("TOPLEFT", profileBox, "BOTTOMLEFT", 0, -6)
    actionBar:SetPoint("TOPRIGHT", profileBox, "BOTTOMRIGHT", 0, -6)
    actionBar:SetHeight(21)

    local btnGap = 4
    local totalBtnWidth = Layout.DETAIL_WIDTH - 20 - (btnGap * 4)
    local btnWidth = math.floor(totalBtnWidth / 5)

    ui.whoBtn = Widgets.CreateActionButton(actionBar, "/who", function()
        if not state.currentPlayerKey then
            return
        end
        local p = Store.GetPlayer(state.currentPlayerKey)
        local started = Actions.LookupWho(state.currentPlayerKey, p, function()
            DetailDrawer.Refresh()
        end)
        if started and ui.whoBtn._label then
            ui.whoBtn._label:SetText("...")
        end
    end)
    ui.whoBtn:SetSize(btnWidth, 21)
    ui.whoBtn:SetPoint("LEFT", actionBar, "LEFT", 0, 0)
    Widgets.AttachTooltip(
        ui.whoBtn,
        "Live /who Lookup",
        function()
            local p = state.currentPlayerKey and Store.GetPlayer(state.currentPlayerKey) or nil
            local pr = state.currentPlayerKey and Actions.GetPlayerPresence(state.currentPlayerKey, p) or nil
            if pr and pr.status == "offline" and pr.isLive then
                return "Unavailable while this character is offline."
            end
            return "Queries this player's live level, guild, and exact current zone (works for online same-faction players)."
        end
    )

    ui.whisperBtn = Widgets.CreateActionButton(actionBar, "Whisper", function()
        if not state.currentPlayerKey then
            return
        end
        local p = Store.GetPlayer(state.currentPlayerKey)
        local pr = Actions.GetPlayerPresence(state.currentPlayerKey, p)
        if pr.status == "offline" then
            if pr.bnetOnline and pr.bnetKey and ns.UI and ns.UI.ChatWindow and ns.UI.ChatWindow.OpenBNetDM then
                ns.UI.ChatWindow.OpenBNetDM(pr.bnetKey)
            end
            return
        end
        if IsShiftKeyDown and IsShiftKeyDown() then
            Actions.WhisperPlayer(state.currentPlayerKey, p)
        elseif ns.UI and ns.UI.ChatWindow and not Util.IsSelfPlayer(state.currentPlayerKey, p) then
            ns.UI.ChatWindow.OpenDM(state.currentPlayerKey)
        else
            Actions.WhisperPlayer(state.currentPlayerKey, p)
        end
    end)
    ui.whisperBtn:SetSize(btnWidth, 21)
    ui.whisperBtn:SetPoint("LEFT", ui.whoBtn, "RIGHT", btnGap, 0)
    Widgets.AttachTooltip(
        ui.whisperBtn,
        "Whisper Player",
        function()
            local p = state.currentPlayerKey and Store.GetPlayer(state.currentPlayerKey) or nil
            local pr = state.currentPlayerKey and Actions.GetPlayerPresence(state.currentPlayerKey, p) or nil
            if pr and pr.status == "offline" then
                if pr.bnetOnline and pr.bnetKey then
                    return "This character is offline — click to send a Battle.net whisper."
                end
                return "Unavailable while this player is offline."
            end
            return "Click to open a persistent DM thread in Squawker Chat. Shift-click to whisper in WoW's default chat box."
        end
    )

    ui.inspectBtn = Widgets.CreateActionButton(actionBar, "Inspect", function()
        if not state.currentPlayerKey then
            return
        end
        local p = Store.GetPlayer(state.currentPlayerKey)
        if not Util.IsSelfPlayer(state.currentPlayerKey, p) and Actions.GetPlayerPresence(state.currentPlayerKey, p).status == "offline" then
            return
        end
        Actions.InspectPlayer(state.currentPlayerKey, p)
    end)
    ui.inspectBtn:SetSize(btnWidth, 21)
    ui.inspectBtn:SetPoint("LEFT", ui.whisperBtn, "RIGHT", btnGap, 0)
    Widgets.AttachTooltip(
        ui.inspectBtn,
        "Inspect Character",
        function()
            local p = state.currentPlayerKey and Store.GetPlayer(state.currentPlayerKey) or nil
            local pr = state.currentPlayerKey and Actions.GetPlayerPresence(state.currentPlayerKey, p) or nil
            if pr and pr.status == "offline" and not Util.IsSelfPlayer(state.currentPlayerKey, p) then
                return "Cannot inspect an offline character."
            end
            return "Opens WoW's character inspect viewer if this player is targeted or nearby (~28 yds), or opens your own Character sheet if it's you."
        end
    )

    ui.friendBtn = Widgets.CreateActionButton(actionBar, "+Friend", function()
        if not state.currentPlayerKey then
            return
        end
        local p = Store.GetPlayer(state.currentPlayerKey)
        if Util.IsSelfPlayer(state.currentPlayerKey, p) then
            return
        end
        local isCharFriend = Actions.IsCharacterFriend and Actions.IsCharacterFriend(state.currentPlayerKey, p) or false
        if isCharFriend then
            Actions.RemoveCharacterFriend(state.currentPlayerKey)
        else
            Actions.AddFriend(state.currentPlayerKey)
        end
        DetailDrawer.Refresh()
    end)
    ui.friendBtn:SetSize(btnWidth, 21)
    ui.friendBtn:SetPoint("LEFT", ui.inspectBtn, "RIGHT", btnGap, 0)
    Widgets.AttachTooltip(
        ui.friendBtn,
        function()
            local p = state.currentPlayerKey and Store.GetPlayer(state.currentPlayerKey) or nil
            if state.currentPlayerKey and Actions.IsCharacterFriend and Actions.IsCharacterFriend(state.currentPlayerKey, p) then
                return "Remove Friend"
            end
            return "Add Friend"
        end,
        function()
            local p = state.currentPlayerKey and Store.GetPlayer(state.currentPlayerKey) or nil
            if state.currentPlayerKey and Actions.IsCharacterFriend and Actions.IsCharacterFriend(state.currentPlayerKey, p) then
                return "Removes this character from your WoW friends list."
            end
            return "Adds this character to your WoW friends list."
        end
    )

    ui.ignoreBtn = Widgets.CreateActionButton(actionBar, "Ignore", function()
        if not state.currentPlayerKey then
            return
        end
        Actions.ToggleIgnore(state.currentPlayerKey, Store.GetPlayer(state.currentPlayerKey))
        DetailDrawer.Refresh()
    end)
    ui.ignoreBtn:SetSize(Layout.DETAIL_WIDTH - 20 - ((btnWidth + btnGap) * 4), 21)
    ui.ignoreBtn:SetPoint("LEFT", ui.friendBtn, "RIGHT", btnGap, 0)
    Widgets.AttachTooltip(
        ui.ignoreBtn,
        function()
            local p = state.currentPlayerKey and Store.GetPlayer(state.currentPlayerKey) or nil
            if state.currentPlayerKey and Actions.IsIgnored(state.currentPlayerKey, p) then
                return "Unignore Player"
            end
            return "Ignore Player"
        end,
        function()
            local p = state.currentPlayerKey and Store.GetPlayer(state.currentPlayerKey) or nil
            if state.currentPlayerKey and Actions.IsIgnored(state.currentPlayerKey, p) then
                return "Removes this player from your WoW ignore list."
            end
            return "Adds this player to your WoW ignore list (blocks their chat in-game)."
        end
    )

    -- Channels & Zones breakdown block
    local breakdownBox = CreateFrame("Frame", nil, drawerFrame)
    breakdownBox:SetPoint("TOPLEFT", actionBar, "BOTTOMLEFT", 0, -6)
    breakdownBox:SetPoint("TOPRIGHT", actionBar, "BOTTOMRIGHT", 0, -6)
    breakdownBox:SetHeight(28)

    ui.channelsText = breakdownBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.channelsText:SetPoint("TOPLEFT", breakdownBox, "TOPLEFT", 0, 0)
    ui.channelsText:SetPoint("TOPRIGHT", breakdownBox, "TOPRIGHT", 0, 0)
    ui.channelsText:SetJustifyH("LEFT")
    ui.channelsText:SetWordWrap(false)
    ui.channelsText:SetTextColor(0.78, 0.83, 0.89)

    ui.zonesText = breakdownBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.zonesText:SetPoint("TOPLEFT", ui.channelsText, "BOTTOMLEFT", 0, -3)
    ui.zonesText:SetPoint("TOPRIGHT", ui.channelsText, "BOTTOMRIGHT", 0, -3)
    ui.zonesText:SetJustifyH("LEFT")
    ui.zonesText:SetWordWrap(false)
    ui.zonesText:SetTextColor(0.75, 0.80, 0.86)

    local sep = drawerFrame:CreateTexture(nil, "ARTWORK")
    sep:SetPoint("TOPLEFT", breakdownBox, "BOTTOMLEFT", 0, -4)
    sep:SetPoint("TOPRIGHT", breakdownBox, "BOTTOMRIGHT", 0, -4)
    sep:SetHeight(1)
    Widgets.SetColor(sep, Theme.DIVIDER)

    local footerHeight = 25

    ui.scrollFrame = CreateFrame("ScrollFrame", nil, drawerFrame)
    ui.scrollFrame:SetPoint("TOPLEFT", sep, "BOTTOMLEFT", 0, -4)
    ui.scrollFrame:SetPoint("BOTTOMRIGHT", drawerFrame, "BOTTOMRIGHT", -18, footerHeight + 6)
    ui.scrollFrame:EnableMouseWheel(true)

    ui.scrollChild = CreateFrame("Frame", nil, ui.scrollFrame)
    ui.scrollChild:SetSize(280, 1)
    ui.scrollFrame:SetScrollChild(ui.scrollChild)

    ui.scrollTrack = Widgets.CreateScrollbar(drawerFrame, 6, function(ratio)
        local maxScroll = getMaxScroll()
        ui.scrollFrame:SetVerticalScroll(ratio * maxScroll)
        updateScrollbar()
    end)
    ui.scrollTrack:SetPoint("TOPRIGHT", sep, "BOTTOMRIGHT", 0, -4)
    ui.scrollTrack:SetPoint("BOTTOMRIGHT", drawerFrame, "BOTTOMRIGHT", -8, footerHeight + 6)

    ui.scrollFrame:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = getMaxScroll()
        if maxScroll <= 0 then
            return
        end
        local nextScroll = (self:GetVerticalScroll() or 0) - (delta * 36)
        nextScroll = math.max(0, math.min(maxScroll, nextScroll))
        self:SetVerticalScroll(nextScroll)
        updateScrollbar()
    end)

    ui.emptyText = drawerFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.emptyText:SetPoint("CENTER", ui.scrollFrame, "CENTER", 0, 0)
    ui.emptyText:SetText("No saved messages for this player yet.")
    ui.emptyText:Hide()

    ui.footerText = drawerFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.footerText:SetPoint("BOTTOMLEFT", drawerFrame, "BOTTOMLEFT", 10, 10)
    ui.footerText:SetPoint("BOTTOMRIGHT", drawerFrame, "BOTTOMRIGHT", -10, 10)
    ui.footerText:SetJustifyH("LEFT")

    DetailDrawer.ApplyOpacity()
    return drawerFrame
end

---@param playerKey string
---@param zoneId? integer
---@param searchQuery? string
---@param preferredAnchor? Frame
function DetailDrawer.ShowPlayer(playerKey, zoneId, searchQuery, preferredAnchor)
    if not ui.drawerFrame then
        return
    end
    local player = Store.GetPlayer(playerKey)
    if not player then
        player = (Actions.HydratePlayerInfo and Actions.HydratePlayerInfo(playerKey)) or Store.EnsurePlayer(playerKey)
    elseif not player.class or not player.level then
        if Actions.HydratePlayerInfo then
            Actions.HydratePlayerInfo(playerKey)
        end
    end
    if not player then
        DetailDrawer.Hide()
        return
    end

    local nextQuery = (searchQuery ~= nil) and searchQuery or state.currentSearchQuery
    local isNewContext = (state.currentPlayerKey ~= playerKey) or (state.currentZoneId ~= zoneId)
    local wasShown = ui.drawerFrame:IsShown()
    state.currentPlayerKey = playerKey
    state.currentZoneId = zoneId
    state.currentSearchQuery = nextQuery
    state.lastRenderMsgCount = player.messages and #player.messages or 0
    state.lastRenderTotal = player.total or 0
    state.lastRenderLastSeen = player.lastSeen or 0
    state.lastRenderWhoAt = player.lastWhoAt or 0
    state.lastRenderBNetId = player.bnetAccountID or 0
    -- Only position when opening; content refreshes (new chat, /who, etc.) must never move the window
    if not wasShown then
        DetailDrawer.Reposition(preferredAnchor)
    end
    ui.drawerFrame:Show()
    if not wasShown then
        Util.PlayUISound("open")
    elseif isNewContext then
        Util.PlayUISound("select")
    end
    if not wasShown or isNewContext then
        ui.drawerFrame:Raise()
    end

    renderSummary(playerKey, player)

    if isNewContext then
        state.pinnedToBottom = true
    end

    local shownCount, totalSaved = renderMessages(playerKey)
    if isNewContext then
        ui.scrollFrame:SetVerticalScroll(getMaxScroll())
        if C_Timer and C_Timer.After then
            C_Timer.After(0, function()
                if ui.drawerFrame and ui.drawerFrame:IsShown() and state.currentPlayerKey == playerKey and state.pinnedToBottom then
                    ui.scrollFrame:SetVerticalScroll(getMaxScroll())
                    updateScrollbar()
                end
            end)
        end
    end

    local totalStored, maxPerPlayer, maxTotal = Store.GetRetentionStats()
    if state.currentZoneId then
        local zName = Store.GetZoneName(state.currentZoneId) or "zone"
        ui.footerText:SetText(string.format(
            "Zone %s: %d of %d saved msgs",
            zName,
            shownCount,
            totalSaved
        ))
    else
        ui.footerText:SetText(string.format(
            "Saved: %d/%d player  ·  %d/%d total",
            totalSaved,
            maxPerPlayer,
            totalStored,
            maxTotal
        ))
    end

    updateScrollbar()
end

---@param zoneId? integer
function DetailDrawer.SetZoneFilter(zoneId)
    if state.currentZoneId ~= zoneId then
        state.currentZoneId = zoneId
        DetailDrawer.Refresh()
    end
end

---@param query? string
function DetailDrawer.SetSearchQuery(query)
    local q = query or ""
    if state.currentSearchQuery ~= q then
        state.currentSearchQuery = q
        DetailDrawer.Refresh()
    end
end

---@param opts? { fullChat?: boolean }
function DetailDrawer.Refresh(opts)
    if not (ui.drawerFrame and ui.drawerFrame:IsShown() and state.currentPlayerKey) then
        return
    end
    if opts and opts.fullChat == false then
        local player = Store.GetPlayer(state.currentPlayerKey)
        if player then
            local msgCount = player.messages and #player.messages or 0
            local total = player.total or 0
            local lastSeen = player.lastSeen or 0
            local whoAt = player.lastWhoAt or 0
            local bnetId = player.bnetAccountID or 0
            if msgCount == state.lastRenderMsgCount
                and total == state.lastRenderTotal
                and lastSeen == state.lastRenderLastSeen
                and whoAt == state.lastRenderWhoAt
                and bnetId == state.lastRenderBNetId
            then
                return
            end
        end
    end
    DetailDrawer.ShowPlayer(state.currentPlayerKey, state.currentZoneId, state.currentSearchQuery)
end

function DetailDrawer.Hide()
    state.currentPlayerKey = nil
    state.currentZoneId = nil
    if ui.drawerFrame then
        ui.drawerFrame:Hide()
    end
end

---@return boolean
function DetailDrawer.IsShown()
    return ui.drawerFrame and ui.drawerFrame:IsShown() or false
end

---@return string?
function DetailDrawer.GetSelectedPlayerKey()
    return state.currentPlayerKey
end
