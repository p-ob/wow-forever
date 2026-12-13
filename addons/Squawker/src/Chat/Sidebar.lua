---@type string, SquawkerNS
local _, ns = ...

local Layout = ns.Layout
local Theme = ns.Theme
local Util = ns.Util
local Store = ns.Store
local Actions = ns.Actions
local Widgets = ns.Widgets
local ChatWindow = ns.UI.ChatWindow --[[@as SquawkerChatWindow]]
local ChatUI = ns._ChatUI
local ui = ChatUI.ui
local state = ChatUI.state

local SIDEBAR_ROW_HEIGHT = 24
local SIDEBAR_MEMBER_HEIGHT = 20
local SIDEBAR_HEADER_HEIGHT = 20

local EXCLUDED_SIDEBAR_CHANNELS = {
    Whisper = true,
    Party = true,
    Instance = true,
    Raid = true,
    RaidWarning = true,
    Channel = true,
}

local PERMANENT_CHANNELS = {
    Guild = true,
    Officer = true,
    General = true,
    LFG = true,
    Local = true,
    LocalDefense = true,
    System = true,
    Combat = true,
    Trade = true,
    ["Trade (Local)"] = true,
    ["Trade (Services)"] = true,
}

local REGULAR_SORT_ORDER = {
    Guild = 1,
    Officer = 2,
    General = 3,
    LFG = 4,
    Local = 5,
    LocalDefense = 6,
    System = 7,
    Combat = 8,
}

local TRADE_SORT_ORDER = {
    ["Trade"] = 1,
    ["Trade (Local)"] = 2,
    ["Trade (Services)"] = 3,
}

---@class SquawkerChatSidebarEntry
---@field kind "header" | "all" | "channel" | "dm" | "party" | "party_member" | "hidden_toggle" | "hint"
---@field threadId? string
---@field label string
---@field colorHex? string
---@field unread? integer
---@field isLive? boolean
---@field isArchived? boolean
---@field isExpanded? boolean
---@field isJoined? boolean
---@field isHidden? boolean
---@field sectionKey? string
---@field isCollapsed? boolean
---@field hasActiveThread? boolean
---@field isBNetOnlyUnread? boolean
---@field sectionThreadIds? string[]
---@field party? SquawkerPartyThread
---@field member? SquawkerPartyMember
---@field dm? SquawkerDMThreadSummary
---@field channelName? string
---@field channelSection? "world"|"trade"

---@class SquawkerChatSidebarRow: Button
---@field bg Texture
---@field accent Texture
---@field divider Texture
---@field unreadPip Texture
---@field statusDot Texture
---@field treeLine Texture
---@field classIcon Texture
---@field expandBtn Button
---@field expandArrow Texture
---@field _topY? number
---@field _bottomY? number
---@field badgeFrame Frame
---@field badgeBg Texture
---@field badge FontString
---@field mutedIcon FontString
---@field sectionArrow Texture
---@field pinIcon Texture
---@field label FontString
---@field entry? SquawkerChatSidebarEntry

---@return SquawkerChatSidebarEntry[]
local function buildSidebarEntries()
    ---@type SquawkerChatSidebarEntry[]
    local entries = {}

    ---@param party SquawkerPartyThread
    ---@param isLive boolean
    local function appendPartyMembers(party, isLive)
        local members = Store.GetSortedPartyMembers(party, false)
        local limit = isLive and 40 or 12
        for i = 1, math.min(#members, limit) do
            local m = members[i]
            table.insert(entries, {
                kind = "party_member",
                label = m.name or m.key,
                isLive = isLive,
                isArchived = not isLive,
                party = party,
                member = m,
            })
        end
    end

    -- 1. Active Live Party / Raid (supports concurrent Home + Instance groups)
    local activeParties = (Store.GetActiveParties and Store.GetActiveParties()) or {}
    if #activeParties == 0 then
        local fallbackActive = Store.GetActiveParty()
        if fallbackActive then
            activeParties = { fallbackActive }
        end
    end
    if #activeParties > 0 then
        local instCat = _G["LE_PARTY_CATEGORY_INSTANCE"] or (Enum and Enum.PartyCategory and Enum.PartyCategory.Instance) or 2
        local liveCollapsed = Store.IsChatSectionCollapsed("live_group")
        local liveUnread = 0
        local liveHasActive = false
        ---@type string[]
        local liveThreadIds = {}
        for i = 1, #activeParties do
            local tid = "party:" .. activeParties[i].id
            liveUnread = liveUnread + Store.GetUnread(tid)
            if state.activeThreadId == tid then
                liveHasActive = true
            end
            table.insert(liveThreadIds, tid)
        end
        table.insert(entries, {
            kind = "header",
            label = (#activeParties > 1) and "LIVE GROUPS" or "LIVE GROUP",
            sectionKey = "live_group",
            isCollapsed = liveCollapsed,
            unread = liveUnread,
            hasActiveThread = liveHasActive,
            sectionThreadIds = liveThreadIds,
        })
        if not liveCollapsed then
            for i = 1, #activeParties do
                local activeParty = activeParties[i]
                local tid = "party:" .. activeParty.id
                local isInst = (activeParty.category == instCat)
                local prefix = isInst and "Instance" or (activeParty.isRaid and "Raid" or "Party")
                local label = (activeParty.title and activeParty.title ~= "" and activeParty.title ~= prefix)
                    and (prefix .. " · " .. activeParty.title)
                    or prefix
                local expanded = ChatUI.IsPartyExpanded(activeParty)
                table.insert(entries, {
                    kind = "party",
                    threadId = tid,
                    label = label,
                    colorHex = Util.GetChannelColor(isInst and "Instance" or (activeParty.isRaid and "Raid" or "Party")),
                    unread = Store.GetUnread(tid),
                    isLive = true,
                    isExpanded = expanded,
                    party = activeParty,
                })
                if expanded then
                    appendPartyMembers(activeParty, true)
                end
            end
        end
    end

    -- 2. All Chat (always pinned) + World & Trade channels
    table.insert(entries, {
        kind = "all",
        threadId = "all",
        label = "All Chat",
        colorHex = "ffd100",
        unread = 0,
    })

    ---@type table<string, boolean>
    local seenChannels = {}
    ---@type string[]
    local channelNames = {}

    local function addChan(name)
        if type(name) ~= "string" or name == "" or EXCLUDED_SIDEBAR_CHANNELS[name] or seenChannels[name] or Util.IsHiddenAddonChannel(name) then
            return
        end
        seenChannels[name] = true
        table.insert(channelNames, name)
    end

    local availableTargets = Actions.GetAvailableSendTargets()
    ---@type table<string, boolean>
    local joinedSet = {
        ["local"] = true,
        ["system"] = true,
        ["combat"] = true,
    }
    local canOfficer = (Actions.CanSpeakInOfficerChat and Actions.CanSpeakInOfficerChat()) and true or false
    if IsInGuild and IsInGuild() then
        joinedSet["guild"] = true
        addChan("Guild")
        if canOfficer then
            joinedSet["officer"] = true
            addChan("Officer")
        end
    end
    -- Always include permanent WoW channels so the player can open & post in them anytime
    addChan("General")
    addChan("LFG")
    addChan("Local")
    addChan("LocalDefense")
    addChan("System")
    addChan("Combat")
    addChan("Trade")
    addChan("Trade (Local)")
    addChan("Trade (Services)")

    local knownChannels = Store.GetKnownChannelNames and Store.GetKnownChannelNames() or {}
    for i = 1, #knownChannels do
        local chName = knownChannels[i]
        local norm = Util.NormalizeChannelName(chName, chName)
        if norm ~= "Officer" or canOfficer then
            addChan(norm)
        end
    end
    for _, target in ipairs(availableTargets) do
        joinedSet[target.label:lower()] = true
        if target.chatType == "CHANNEL" then
            addChan(target.label)
        elseif target.chatType == "GUILD" then
            addChan("Guild")
        end
    end

    ---@type string[]
    local regularNames = {}
    ---@type string[]
    local tradeNames = {}
    ---@type string[]
    local hiddenNames = {}

    local function sortChannelList(list, sectionKey, fallbackMap)
        local customOrder = Store.GetChatChannelOrder and Store.GetChatChannelOrder(sectionKey) or {}
        local customRank = {}
        for i = 1, #customOrder do
            customRank[customOrder[i]] = i
        end
        table.sort(list, function(a, b)
            local ca, cb = customRank[a], customRank[b]
            if ca and cb and ca ~= cb then
                return ca < cb
            elseif ca and not cb then
                return true
            elseif cb and not ca then
                return false
            end
            local oa = fallbackMap[a] or 99
            local ob = fallbackMap[b] or 99
            if oa ~= ob then
                return oa < ob
            end
            return a < b
        end)
    end

    for i = 1, #channelNames do
        local name = channelNames[i]
        if (not PERMANENT_CHANNELS[name]) and Store.IsChatChannelHidden(name) then
            table.insert(hiddenNames, name)
        else
            local defaultSec = ns.CITY_ONLY_CHANNELS[name] and "trade" or "world"
            local targetSec = Store.GetChatChannelSection and Store.GetChatChannelSection(name, defaultSec) or defaultSec
            if targetSec == "trade" then
                table.insert(tradeNames, name)
            else
                table.insert(regularNames, name)
            end
        end
    end

    sortChannelList(regularNames, "world", REGULAR_SORT_ORDER)
    sortChannelList(tradeNames, "trade", TRADE_SORT_ORDER)

    local CHANNEL_DISPLAY_LABELS = {
        Combat = "Rewards",
    }

    local function appendChannelRow(name, isHidden, sectionKey)
        local tid = "channel:" .. name
        table.insert(entries, {
            kind = "channel",
            threadId = tid,
            channelName = name,
            channelSection = sectionKey,
            label = CHANNEL_DISPLAY_LABELS[name] or name,
            colorHex = Util.GetChannelColor(name),
            unread = Store.GetUnread(tid),
            isJoined = joinedSet[name:lower()] and true or false,
            isHidden = isHidden,
        })
    end

    local function appendWorldSection()
        local worldCollapsed = Store.IsChatSectionCollapsed("world")
        local worldUnread = 0
        local worldHasActive = false
        ---@type string[]
        local worldThreadIds = {}
        for i = 1, #regularNames do
            local tid = "channel:" .. regularNames[i]
            worldUnread = worldUnread + Store.GetUnread(tid)
            if state.activeThreadId == tid then
                worldHasActive = true
            end
            table.insert(worldThreadIds, tid)
        end
        for i = 1, #hiddenNames do
            local tid = "channel:" .. hiddenNames[i]
            worldUnread = worldUnread + Store.GetUnread(tid)
            if state.activeThreadId == tid then
                worldHasActive = true
            end
            table.insert(worldThreadIds, tid)
        end

        table.insert(entries, {
            kind = "header",
            label = "WORLD",
            sectionKey = "world",
            isCollapsed = worldCollapsed,
            unread = worldUnread,
            hasActiveThread = worldHasActive,
            sectionThreadIds = worldThreadIds,
        })
        if not worldCollapsed then
            for i = 1, #regularNames do
                appendChannelRow(regularNames[i], false, "world")
            end
            if #hiddenNames > 0 then
                if state.showHiddenChannels then
                    for i = 1, #hiddenNames do
                        appendChannelRow(hiddenNames[i], true, "world")
                    end
                    table.insert(entries, {
                        kind = "hidden_toggle",
                        label = string.format("- Hide %d hidden", #hiddenNames),
                    })
                else
                    table.insert(entries, {
                        kind = "hidden_toggle",
                        label = string.format("+ %d hidden", #hiddenNames),
                    })
                end
            end
        end
    end

    local function appendTradeSection()
        local tradeCollapsed = Store.IsChatSectionCollapsed("trade")
        local tradeUnread = 0
        local tradeHasActive = false
        ---@type string[]
        local tradeThreadIds = {}
        for i = 1, #tradeNames do
            local tid = "channel:" .. tradeNames[i]
            tradeUnread = tradeUnread + Store.GetUnread(tid)
            if state.activeThreadId == tid then
                tradeHasActive = true
            end
            table.insert(tradeThreadIds, tid)
        end
        table.insert(entries, {
            kind = "header",
            label = "TRADE",
            sectionKey = "trade",
            isCollapsed = tradeCollapsed,
            unread = tradeUnread,
            hasActiveThread = tradeHasActive,
            sectionThreadIds = tradeThreadIds,
        })
        if not tradeCollapsed then
            for i = 1, #tradeNames do
                appendChannelRow(tradeNames[i], false, "trade")
            end
        end
    end

    -- 3. Direct Messages (Character Whispers + Battle.net Whispers)
    local function appendDMsSection()
        local dmThreads = Store.GetDMThreads()
        local dmRows = {}
        local hasActiveDM = false
        for i = 1, math.min(#dmThreads, 25) do
            local dm = dmThreads[i]
            local tid = (dm.isBNet and dm.bnetKey) and ("bnet:" .. dm.bnetKey) or ("dm:" .. dm.playerKey)
            if tid == state.activeThreadId then
                hasActiveDM = true
            end
            table.insert(dmRows, {
                kind = "dm",
                threadId = tid,
                label = dm.name,
                unread = Store.GetUnread(tid),
                dm = dm,
            })
        end

        -- Ensure a net-new active DM (before the first whisper is sent) still appears in the sidebar
        if not hasActiveDM and type(state.activeThreadId) == "string" then
            local activeKind, activeVal = ChatUI.ParseThreadId(state.activeThreadId)
            if activeKind == "dm" and activeVal ~= "" then
                local p = Store.GetPlayer(activeVal)
                local _, fallbackName = Util.NormalizePlayer(activeVal)
                local name = (p and p.name) or fallbackName
                local isPinned = Store.IsDMPinned(activeVal)
                ---@type SquawkerDMThreadSummary
                local syntheticDM = {
                    playerKey = activeVal,
                    name = name,
                    class = p and p.class or nil,
                    lastTime = 0,
                    lastText = "",
                    unread = Store.GetUnread(state.activeThreadId),
                    isPinned = isPinned,
                }
                local insertIdx = 1
                if not isPinned then
                    while insertIdx <= #dmRows and dmRows[insertIdx].dm and dmRows[insertIdx].dm.isPinned do
                        insertIdx = insertIdx + 1
                    end
                end
                table.insert(dmRows, insertIdx, {
                    kind = "dm",
                    threadId = state.activeThreadId,
                    label = name,
                    unread = Store.GetUnread(state.activeThreadId),
                    dm = syntheticDM,
                })
            elseif activeKind == "bnet" and activeVal ~= "" then
                local thread = Store.GetBNetThread(activeVal)
                local bnInfo = Actions.GetBNetFriendInfo(activeVal, thread and thread.lastAccountID or nil)
                local name = (bnInfo and bnInfo.displayName) or (thread and thread.name) or activeVal
                local isPinned = Store.IsDMPinned("bnet:" .. activeVal)
                ---@type SquawkerDMThreadSummary
                local syntheticBNet = {
                    playerKey = "bnet:" .. activeVal,
                    name = name,
                    lastTime = 0,
                    lastText = "",
                    unread = Store.GetUnread(state.activeThreadId),
                    isBNet = true,
                    bnetKey = activeVal,
                    bnetAccountID = (bnInfo and bnInfo.bnetAccountID) or (thread and thread.lastAccountID) or nil,
                    battleTag = (bnInfo and bnInfo.battleTag) or (thread and thread.battleTag) or nil,
                    isPinned = isPinned,
                }
                local insertIdx = 1
                if not isPinned then
                    while insertIdx <= #dmRows and dmRows[insertIdx].dm and dmRows[insertIdx].dm.isPinned do
                        insertIdx = insertIdx + 1
                    end
                end
                table.insert(dmRows, insertIdx, {
                    kind = "dm",
                    threadId = state.activeThreadId,
                    label = name,
                    unread = Store.GetUnread(state.activeThreadId),
                    dm = syntheticBNet,
                })
            end
        end

        local dmsCollapsed = Store.IsChatSectionCollapsed("dms")
        local dmUnread = 0
        local dmBNetUnread = 0
        local dmHasActive = false
        ---@type string[]
        local dmThreadIds = {}
        for i = 1, #dmRows do
            local r = dmRows[i]
            local u = r.unread or 0
            dmUnread = dmUnread + u
            if r.dm and r.dm.isBNet then
                dmBNetUnread = dmBNetUnread + u
            end
            if r.threadId == state.activeThreadId then
                dmHasActive = true
            end
            if r.threadId then
                table.insert(dmThreadIds, r.threadId)
            end
        end

        table.insert(entries, {
            kind = "header",
            label = "DIRECT MESSAGES",
            sectionKey = "dms",
            isCollapsed = dmsCollapsed,
            unread = dmUnread,
            isBNetOnlyUnread = (dmUnread > 0 and dmBNetUnread == dmUnread),
            hasActiveThread = dmHasActive,
            sectionThreadIds = dmThreadIds,
        })
        if not dmsCollapsed then
            if #dmRows == 0 then
                table.insert(entries, { kind = "hint", label = "No whispers yet" })
            else
                for i = 1, #dmRows do
                    table.insert(entries, dmRows[i])
                end
            end
        end
    end

    -- 4. Past Parties (Archived)
    local function appendPastPartiesSection()
        local archived = Store.GetArchivedParties()
        if #archived == 0 then
            return
        end
        local pastCollapsed = Store.IsChatSectionCollapsed("past_parties")
        local pastHasActive = false
        for i = 1, #archived do
            if ("party:" .. archived[i].id) == state.activeThreadId then
                pastHasActive = true
                break
            end
        end
        table.insert(entries, {
            kind = "header",
            label = "PAST PARTIES",
            sectionKey = "past_parties",
            isCollapsed = pastCollapsed,
            unread = 0,
            hasActiveThread = pastHasActive,
        })
        if not pastCollapsed then
            for i = 1, #archived do
                local party = archived[i]
                local tid = "party:" .. party.id
                local ts = ChatUI.FormatPartyTimestamp(party.endedAt or party.startedAt)
                local label = (party.title or "Party")
                if ts ~= "" then
                    label = label .. " · " .. ts
                end
                local expanded = ChatUI.IsPartyExpanded(party)
                table.insert(entries, {
                    kind = "party",
                    threadId = tid,
                    label = label,
                    colorHex = "9aa4b4",
                    unread = 0,
                    isArchived = true,
                    isExpanded = expanded,
                    party = party,
                })
                if expanded then
                    appendPartyMembers(party, false)
                end
            end
        end
    end

    local sectionBuilders = {
        world = appendWorldSection,
        trade = appendTradeSection,
        dms = appendDMsSection,
        past_parties = appendPastPartiesSection,
    }
    local sectionOrder = Store.GetChatSectionOrder and Store.GetChatSectionOrder() or { "world", "trade", "dms", "past_parties" }
    for i = 1, #sectionOrder do
        local builder = sectionBuilders[sectionOrder[i]]
        if builder then
            builder()
        end
    end

    return entries
end

local REORDERABLE_SECTIONS = {
    world = true,
    trade = true,
    dms = true,
    past_parties = true,
}

local DRAG_THRESHOLD_PX = 4

local drag = {
    pending = false,
    pendingEntry = nil,
    startX = 0,
    startY = 0,
    suppressNextClick = false,
    active = false,
    kind = nil, -- "section" | "channel"
    sectionKey = nil,
    channelName = nil,
    sourceSection = nil,
    targetSectionIndex = nil,
    targetChannelSection = nil,
    targetChannelOrder = nil,
}

local function getScaledCursorPosition()
    local scale = (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
    local cx, cy = 0, 0
    if GetCursorPosition then
        cx, cy = GetCursorPosition()
        cx = cx / scale
        cy = cy / scale
    end
    return cx, cy
end

local function isDraggableEntry(e)
    if not e then
        return false
    end
    if e.kind == "header" and e.sectionKey and REORDERABLE_SECTIONS[e.sectionKey] then
        return true
    end
    if e.kind == "channel" and not e.isHidden and e.channelName and (e.channelSection == "world" or e.channelSection == "trade") then
        return true
    end
    return false
end

local function ensureDragWidgets()
    if not ui.sidebarDropLine and ui.sidebarChild then
        local line = ui.sidebarChild:CreateTexture(nil, "OVERLAY")
        line:SetHeight(2)
        Widgets.SetColor(line, Theme.ACCENT)
        line:Hide()
        ui.sidebarDropLine = line
    end
    if not ui.sidebarDragWatcher then
        local watcher = CreateFrame("Frame", "SquawkerSidebarDragWatcher", UIParent)
        watcher:SetSize(1, 1)
        watcher:Hide()
        ui.sidebarDragWatcher = watcher
    end
    if not ui.sidebarDragGhost then
        local ghost = CreateFrame("Frame", "SquawkerSidebarDragGhost", UIParent)
        ghost:SetFrameStrata("TOOLTIP")
        ghost:SetSize(136, 22)
        ghost:EnableMouse(false)
        Widgets.StylePanel(ghost, Theme.DROPDOWN_BG, Theme.BORDER_GOLD)
        local label = ghost:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetPoint("LEFT", ghost, "LEFT", 8, 0)
        label:SetPoint("RIGHT", ghost, "RIGHT", -8, 0)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        ghost._label = label
        ghost:Hide()
        ui.sidebarDragGhost = ghost
    end
end

local function updateSidebarDragVisuals(dt)
    if not drag.active or not ui.sidebarChild or not ui.sidebarScroll then
        return
    end
    local cx, cy = getScaledCursorPosition()
    if ui.sidebarDragGhost then
        ui.sidebarDragGhost:ClearAllPoints()
        ui.sidebarDragGhost:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", cx + 12, cy - 6)
    end

    -- Edge auto-scroll when dragging near top/bottom of the sidebar scroll viewport
    local scrollTop = ui.sidebarScroll.GetTop and ui.sidebarScroll:GetTop() or nil
    local scrollBottom = ui.sidebarScroll.GetBottom and ui.sidebarScroll:GetBottom() or nil
    if scrollTop and scrollBottom and dt and dt > 0 then
        local curScroll = ui.sidebarScroll:GetVerticalScroll() or 0
        local viewH = ui.sidebarScroll:GetHeight() or 1
        local maxScroll = math.max(0, (state.sidebarContentHeight or 1) - viewH)
        if maxScroll > 0 then
            if cy > (scrollTop - 18) and curScroll > 0 then
                local nextS = math.max(0, curScroll - (dt * 160))
                ui.sidebarScroll:SetVerticalScroll(nextS)
                if ui.updateSidebarScroll then
                    ui.updateSidebarScroll(state.sidebarContentHeight or 1)
                end
            elseif cy < (scrollBottom + 18) and curScroll < maxScroll then
                local nextS = math.min(maxScroll, curScroll + (dt * 160))
                ui.sidebarScroll:SetVerticalScroll(nextS)
                if ui.updateSidebarScroll then
                    ui.updateSidebarScroll(state.sidebarContentHeight or 1)
                end
            end
        end
    end

    local childTop = ui.sidebarChild.GetTop and ui.sidebarChild:GetTop() or nil
    if not childTop then
        return
    end
    local childY = childTop - cy
    local renderedCount = state.sidebarRenderedCount or 0
    local dropY = nil

    if drag.kind == "section" then
        local blocks = {}
        for i = 1, renderedCount do
            local r = state.sidebarPool[i]
            local e = r and r.entry or nil
            if r and e and e.kind == "header" and e.sectionKey and REORDERABLE_SECTIONS[e.sectionKey] then
                table.insert(blocks, {
                    sectionKey = e.sectionKey,
                    topY = r._topY or 0,
                    bottomY = r._bottomY or 0,
                })
            end
        end
        for i = 1, #blocks do
            local nextTop = (i < #blocks) and blocks[i + 1].topY or (state.sidebarContentHeight or blocks[i].bottomY)
            blocks[i].bottomY = math.max(blocks[i].bottomY, nextTop)
        end
        if #blocks > 0 then
            local slotIdx = #blocks + 1
            dropY = blocks[#blocks].bottomY - 2
            for i = 1, #blocks do
                local mid = (blocks[i].topY + blocks[i].bottomY) * 0.5
                if childY < mid then
                    slotIdx = i
                    dropY = blocks[i].topY - 2
                    break
                end
            end
            -- Map rendered block slot back into the full 4-section order
            local fullOrder = Store.GetChatSectionOrder and Store.GetChatSectionOrder() or { "world", "trade", "dms", "past_parties" }
            local withoutDragged = {}
            for i = 1, #fullOrder do
                if fullOrder[i] ~= drag.sectionKey then
                    table.insert(withoutDragged, fullOrder[i])
                end
            end
            if slotIdx > #blocks then
                drag.targetSectionIndex = #withoutDragged + 1
            else
                local anchorKey = blocks[slotIdx].sectionKey
                if anchorKey == drag.sectionKey then
                    local nextBlock = blocks[slotIdx + 1]
                    anchorKey = nextBlock and nextBlock.sectionKey or nil
                end
                local mapped = #withoutDragged + 1
                if anchorKey then
                    for i = 1, #withoutDragged do
                        if withoutDragged[i] == anchorKey then
                            mapped = i
                            break
                        end
                    end
                end
                drag.targetSectionIndex = mapped
            end
        end
    elseif drag.kind == "channel" then
        local secChannels = { world = {}, trade = {} }
        local secHeaders = {}
        local candidates = {}
        for i = 1, renderedCount do
            local r = state.sidebarPool[i]
            local e = r and r.entry or nil
            if r and e then
                if e.kind == "header" and (e.sectionKey == "world" or e.sectionKey == "trade") then
                    secHeaders[e.sectionKey] = { topY = r._topY or 0, bottomY = r._bottomY or 0 }
                elseif e.kind == "channel" and not e.isHidden and e.channelName and (e.channelSection == "world" or e.channelSection == "trade") then
                    table.insert(secChannels[e.channelSection], e.channelName)
                    table.insert(candidates, {
                        section = e.channelSection,
                        name = e.channelName,
                        topY = r._topY or 0,
                        bottomY = r._bottomY or 0,
                    })
                end
            end
        end

        local bestSection = drag.sourceSection or "world"
        local insertBeforeName = nil
        local bestDist = math.huge

        for i = 1, #candidates do
            local c = candidates[i]
            local mid = (c.topY + c.bottomY) * 0.5
            local d = math.abs(childY - mid)
            if d < bestDist then
                bestDist = d
                bestSection = c.section
                if childY < mid then
                    insertBeforeName = c.name
                    dropY = c.topY
                else
                    insertBeforeName = nil
                    -- Find next channel in same section
                    for j = i + 1, #candidates do
                        if candidates[j].section == c.section then
                            insertBeforeName = candidates[j].name
                            break
                        end
                    end
                    dropY = c.bottomY
                end
            end
        end

        -- Allow dropping directly onto a collapsed or empty WORLD/TRADE header
        for secKey, hdr in pairs(secHeaders) do
            local mid = (hdr.topY + hdr.bottomY) * 0.5
            local d = math.abs(childY - mid)
            if d < bestDist then
                bestDist = d
                bestSection = secKey
                insertBeforeName = secChannels[secKey][1]
                dropY = hdr.bottomY
            end
        end

        local nextOrder = {}
        local list = secChannels[bestSection] or {}
        local inserted = false
        for i = 1, #list do
            local n = list[i]
            if insertBeforeName and n == insertBeforeName and not inserted then
                table.insert(nextOrder, drag.channelName)
                inserted = true
            end
            if n ~= drag.channelName then
                table.insert(nextOrder, n)
            end
        end
        if not inserted then
            table.insert(nextOrder, drag.channelName)
        end
        drag.targetChannelSection = bestSection
        drag.targetChannelOrder = nextOrder
    end

    if ui.sidebarDropLine then
        if dropY then
            ui.sidebarDropLine:ClearAllPoints()
            ui.sidebarDropLine:SetPoint("TOPLEFT", ui.sidebarChild, "TOPLEFT", 4, -math.max(1, dropY))
            ui.sidebarDropLine:SetPoint("TOPRIGHT", ui.sidebarChild, "TOPRIGHT", -4, -math.max(1, dropY))
            ui.sidebarDropLine:Show()
        else
            ui.sidebarDropLine:Hide()
        end
    end
end

---@param commit boolean
local function finishSidebarDrag(commit)
    local wasActive = drag.active
    local kind = drag.kind
    local secKey = drag.sectionKey
    local targetSecIdx = drag.targetSectionIndex
    local chName = drag.channelName
    local targetChSec = drag.targetChannelSection
    local targetChOrder = drag.targetChannelOrder

    drag.pending = false
    drag.pendingEntry = nil
    drag.active = false
    drag.kind = nil
    drag.sectionKey = nil
    drag.channelName = nil
    drag.sourceSection = nil
    drag.targetSectionIndex = nil
    drag.targetChannelSection = nil
    drag.targetChannelOrder = nil

    if ui.sidebarDragWatcher then
        ui.sidebarDragWatcher:SetScript("OnUpdate", nil)
        ui.sidebarDragWatcher:Hide()
    end
    if ui.sidebarDragGhost then
        ui.sidebarDragGhost:Hide()
    end
    if ui.sidebarDropLine then
        ui.sidebarDropLine:Hide()
    end

    if wasActive and commit then
        if kind == "section" and secKey and targetSecIdx and Store.MoveChatSection then
            Store.MoveChatSection(secKey, targetSecIdx)
            Util.PlayUISound("click")
            ChatUI.RenderSidebar()
        elseif kind == "channel" and chName and targetChSec and targetChOrder and Store.ReorderChatChannel then
            Store.ReorderChatChannel(chName, targetChSec, targetChOrder)
            Util.PlayUISound("click")
            ChatUI.RenderSidebar()
        end
    end
end

---@param e SquawkerChatSidebarEntry
local function activateSidebarDrag(e)
    if not e then
        return
    end
    drag.pending = false
    drag.pendingEntry = nil
    drag.suppressNextClick = true
    if e.kind == "header" and e.sectionKey and REORDERABLE_SECTIONS[e.sectionKey] then
        drag.active = true
        drag.kind = "section"
        drag.sectionKey = e.sectionKey
    elseif e.kind == "channel" and not e.isHidden and e.channelName and (e.channelSection == "world" or e.channelSection == "trade") then
        drag.active = true
        drag.kind = "channel"
        drag.channelName = e.channelName
        drag.sourceSection = e.channelSection
    else
        return
    end

    ensureDragWidgets()
    if ui.sidebarDragGhost then
        local text = (drag.kind == "channel") and ("# " .. (e.label or e.channelName)) or (e.label or "")
        ui.sidebarDragGhost._label:SetText(text)
        ui.sidebarDragGhost:Show()
    end
    updateSidebarDragVisuals(0)
end

---@param e SquawkerChatSidebarEntry
local function beginPendingSidebarDrag(e)
    if not isDraggableEntry(e) then
        return
    end
    ensureDragWidgets()
    drag.pending = true
    drag.pendingEntry = e
    drag.suppressNextClick = false
    drag.startX, drag.startY = getScaledCursorPosition()

    if ui.sidebarDragWatcher then
        ui.sidebarDragWatcher:Show()
        ui.sidebarDragWatcher:SetScript("OnUpdate", function(_, dt)
            local down = IsMouseButtonDown and IsMouseButtonDown("LeftButton")
            if not down then
                finishSidebarDrag(drag.active)
                return
            end
            if drag.pending then
                local cx, cy = getScaledCursorPosition()
                if math.abs(cx - drag.startX) >= DRAG_THRESHOLD_PX or math.abs(cy - drag.startY) >= DRAG_THRESHOLD_PX then
                    activateSidebarDrag(drag.pendingEntry)
                end
            elseif drag.active then
                updateSidebarDragVisuals(dt)
            end
        end)
    end
end

---@param e SquawkerChatSidebarEntry
local function openSidebarContextMenu(e)
    if ChatUI.OpenSidebarContextMenu then
        ChatUI.OpenSidebarContextMenu(e)
    end
end

---@param tex Texture
---@param expanded boolean
local function setChevronExpanded(tex, expanded)
    Widgets.SetChevronDirection(tex, expanded and "down" or "right")
end

---@param badgeFrame Frame
---@param badgeBg Texture
---@param badge FontString
---@param count integer
---@param kind "channel"|"dm"|"bnet"|"party"
local function applyUnreadBadge(badgeFrame, badgeBg, badge, count, kind)
    Widgets.ApplySidebarPillBadge(badgeFrame, badgeBg, badge, count, kind)
end

---@param index integer
---@return SquawkerChatSidebarRow
local function getOrCreateSidebarRow(index)
    local row = state.sidebarPool[index]
    if row then
        return row
    end

    row = CreateFrame("Button", nil, ui.sidebarChild) --[[@as SquawkerChatSidebarRow]]
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" then
            beginPendingSidebarDrag(self.entry)
        end
    end)
    row:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" and (drag.active or drag.pending) then
            finishSidebarDrag(drag.active)
        end
    end)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", row, "TOPLEFT", 2, -1)
    bg:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -2, 1)
    bg:SetColorTexture(0, 0, 0, 0)
    row.bg = bg

    local divider = row:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOPLEFT", row, "TOPLEFT", 8, 2)
    divider:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, 2)
    divider:SetHeight(1)
    Widgets.SetColor(divider, Theme.DIVIDER)
    divider:Hide()
    row.divider = divider

    local accent = row:CreateTexture(nil, "OVERLAY")
    accent:SetPoint("TOPLEFT", row, "TOPLEFT", 2, -3)
    accent:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 2, 3)
    accent:SetWidth(2)
    Widgets.SetColor(accent, Theme.ACCENT)
    accent:Hide()
    row.accent = accent

    local unreadPip = row:CreateTexture(nil, "OVERLAY")
    unreadPip:SetSize(2, 10)
    unreadPip:SetPoint("LEFT", row, "LEFT", 2, 0)
    unreadPip:SetColorTexture(1.0, 0.80, 0.14, 0.95)
    unreadPip:Hide()
    row.unreadPip = unreadPip

    local statusDot = row:CreateTexture(nil, "OVERLAY")
    statusDot:SetSize(6, 6)
    statusDot:SetPoint("LEFT", row, "LEFT", 10, 0)
    statusDot:SetColorTexture(1.0, 0.82, 0.18, 1.0)
    if row.CreateMaskTexture then
        local dotMask = row:CreateMaskTexture()
        dotMask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        dotMask:SetAllPoints(statusDot)
        statusDot:AddMaskTexture(dotMask)
    end
    statusDot:Hide()
    row.statusDot = statusDot

    local treeLine = row:CreateTexture(nil, "ARTWORK")
    treeLine:SetPoint("TOPLEFT", row, "TOPLEFT", 11, 0)
    treeLine:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 11, 0)
    treeLine:SetWidth(1)
    Widgets.SetColor(treeLine, Theme.DIVIDER)
    treeLine:Hide()
    row.treeLine = treeLine

    local classIcon = row:CreateTexture(nil, "OVERLAY")
    classIcon:SetSize(12, 12)
    classIcon:SetPoint("LEFT", row, "LEFT", 18, 0)
    classIcon:Hide()
    row.classIcon = classIcon

    local expandBtn = CreateFrame("Button", nil, row)
    expandBtn:SetSize(16, 20)
    expandBtn:SetPoint("LEFT", row, "LEFT", 4, 0)
    local expandArrow = Widgets.CreateChevronTexture(expandBtn, 10, "down")
    expandArrow:SetPoint("CENTER", expandBtn, "CENTER", 0, 0)
    if expandArrow.SetVertexColor then
        expandArrow:SetVertexColor(0.80, 0.70, 0.48, 0.90)
    end
    expandBtn:SetScript("OnEnter", function()
        if expandArrow.SetVertexColor then
            expandArrow:SetVertexColor(1.00, 0.90, 0.54, 1.00)
        end
    end)
    expandBtn:SetScript("OnLeave", function()
        if expandArrow.SetVertexColor then
            expandArrow:SetVertexColor(0.80, 0.70, 0.48, 0.90)
        end
    end)
    expandBtn:SetScript("OnClick", function()
        local e = row.entry
        if e and e.kind == "party" and e.party and e.party.id then
            Util.PlayUISound("select")
            state.expandedParties[e.party.id] = not ChatUI.IsPartyExpanded(e.party)
            ChatWindow.Refresh()
        end
    end)
    expandBtn:Hide()
    row.expandBtn = expandBtn
    row.expandArrow = expandArrow

    local badgeFrame = CreateFrame("Frame", nil, row)
    badgeFrame:SetHeight(15)
    badgeFrame:SetWidth(18)
    badgeFrame:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    local badgeBg = badgeFrame:CreateTexture(nil, "BACKGROUND")
    badgeBg:SetAllPoints(badgeFrame)
    badgeBg:SetColorTexture(0.48, 0.32, 0.08, 0.88)
    badgeFrame:Hide()
    row.badgeFrame = badgeFrame
    row.badgeBg = badgeBg

    local badge = badgeFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Widgets.ApplyChatFont(badge, 10)
    badge:SetPoint("CENTER", badgeFrame, "CENTER", 0, 0)
    badge:SetJustifyH("CENTER")
    badge:SetTextColor(1.00, 0.88, 0.56)
    row.badge = badge

    local mutedIcon = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    mutedIcon:SetPoint("RIGHT", row, "RIGHT", -7, 0)
    mutedIcon:SetJustifyH("RIGHT")
    mutedIcon:SetText("Zz")
    mutedIcon:SetTextColor(0.56, 0.78, 1.00, 0.85)
    mutedIcon:Hide()
    row.mutedIcon = mutedIcon

    local sectionArrow = Widgets.CreateChevronTexture(row, 9, "right")
    sectionArrow:SetPoint("LEFT", row, "LEFT", 6, 0)
    if sectionArrow.SetVertexColor then
        sectionArrow:SetVertexColor(0.68, 0.56, 0.34, 0.88)
    end
    sectionArrow:Hide()
    row.sectionArrow = sectionArrow

    -- Gold pushpin marking pinned DMs
    local pinIcon = row:CreateTexture(nil, "OVERLAY")
    pinIcon:SetSize(13, 13)
    pinIcon:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    pinIcon:SetTexture(ns.Config.PIN_ICON_PATH)
    pinIcon:Hide()
    row.pinIcon = pinIcon

    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    Widgets.ApplyChatFont(label, Widgets.GetSidebarFontSize())
    label:SetPoint("LEFT", row, "LEFT", 10, 0)
    label:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    row.label = label

    row:SetScript("OnEnter", function(self)
        local e = self.entry
        if not e or e.kind == "hint" then
            return
        end
        if e.kind == "header" then
            if not e.sectionKey then
                return
            end
            Widgets.SetColor(self.bg, Theme.ROW_SIDEBAR_HOVER)
            if self.sectionArrow and self.sectionArrow.SetVertexColor then
                self.sectionArrow:SetVertexColor(1.0, 0.90, 0.52, 1.0)
            end
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(e.label, Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
                if e.isCollapsed and e.unread and e.unread > 0 then
                    local plural = (e.unread == 1) and "message" or "messages"
                    GameTooltip:AddLine(string.format("%d unread %s", e.unread, plural), 1.0, 0.85, 0.35)
                end
                GameTooltip:AddLine(e.isCollapsed and "Click to expand section" or "Click to collapse section", 0.78, 0.72, 0.58)
                GameTooltip:AddLine("Right-click for options", 0.68, 0.64, 0.54)
                GameTooltip:Show()
            end
            return
        end
        local isSelfMember = (e.kind == "party_member" and e.member)
            and Util.IsSelfPlayer(e.member.key, Store.GetPlayer(e.member.key))
            or false
        if not isSelfMember and e.threadId ~= state.activeThreadId then
            Widgets.SetColor(self.bg, Theme.ROW_SIDEBAR_HOVER)
        end
        if GameTooltip then
            if e.kind == "all" then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine("All Chat", Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
                GameTooltip:AddLine("Unified feed of all unmuted channels, DMs, and group chat", 0.78, 0.74, 0.62)
                GameTooltip:AddLine("Right-click to Mark All as Read", 0.68, 0.64, 0.54)
                GameTooltip:Show()
            elseif e.kind == "party" and e.party then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                local statusText = e.isLive and "|cff40ff40Live Group|r" or "|cff8c96a6Archived Party|r"
                GameTooltip:AddLine((e.party.title or "Party") .. "  (" .. statusText .. ")", Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
                GameTooltip:AddDoubleLine("Messages:", tostring(e.party.messages and #e.party.messages or 0), 0.72, 0.76, 0.82, 1, 1, 1)
                if e.party.startedAt then
                    GameTooltip:AddDoubleLine("Started:", ChatUI.FormatPartyTimestamp(e.party.startedAt), 0.72, 0.76, 0.82, 0.9, 0.9, 0.9)
                end
                local members = Store.GetSortedPartyMembers(e.party, false)
                if #members > 0 then
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine("Members:", 0.55, 0.78, 0.92)
                    for i = 1, math.min(#members, 10) do
                        GameTooltip:AddLine("  " .. Util.ColorizeName(members[i].name, members[i].class), 1, 1, 1)
                    end
                    if #members > 10 then
                        GameTooltip:AddLine("  +" .. (#members - 10) .. " more", 0.65, 0.70, 0.76)
                    end
                end
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Right-click for options", 0.78, 0.72, 0.58)
                GameTooltip:Show()
            elseif e.kind == "dm" and e.dm then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if e.dm.isBNet and e.dm.bnetKey then
                    local bnInfo = Actions.GetBNetFriendInfo(e.dm.bnetKey, e.dm.bnetAccountID)
                    local bnName = (bnInfo and bnInfo.displayName) or e.dm.name
                    GameTooltip:AddLine(Actions.GetBNetIconMarkup(14) .. " |cff52c8ff" .. bnName .. "|r", 1, 1, 1)
                    if bnInfo and bnInfo.battleTag then
                        GameTooltip:AddDoubleLine("BattleTag:", bnInfo.battleTag, 0.72, 0.76, 0.82, 0.72, 0.88, 1.0)
                    elseif e.dm.battleTag then
                        GameTooltip:AddDoubleLine("BattleTag:", e.dm.battleTag, 0.72, 0.76, 0.82, 0.72, 0.88, 1.0)
                    end
                    if bnInfo and bnInfo.isOnline then
                        local statusText = "|cff55e68aOnline|r"
                        if bnInfo.characterName and bnInfo.characterName ~= "" then
                            statusText = "|cff55e68a" .. bnInfo.characterName .. "|r"
                            if bnInfo.areaName and bnInfo.areaName ~= "" then
                                statusText = statusText .. " · " .. bnInfo.areaName
                            end
                        elseif bnInfo.richPresence and bnInfo.richPresence ~= "" then
                            statusText = "|cff55e68a" .. bnInfo.richPresence .. "|r"
                        end
                        GameTooltip:AddDoubleLine("Status:", statusText, 0.72, 0.76, 0.82, 1, 1, 1)
                    elseif bnInfo then
                        GameTooltip:AddDoubleLine("Status:", "|cff8c96a6Offline|r", 0.72, 0.76, 0.82, 1, 1, 1)
                    end
                    if bnInfo and bnInfo.note then
                        GameTooltip:AddDoubleLine("Note:", bnInfo.note, 0.72, 0.76, 0.82, 0.92, 0.86, 0.72)
                    end
                    if e.dm.lastTime and e.dm.lastTime > 0 then
                        GameTooltip:AddDoubleLine("Last Whisper:", Util.FormatRelativeTime(e.dm.lastTime), 0.72, 0.76, 0.82, 0.9, 0.9, 0.9)
                    end
                    if e.dm.isPinned then
                        GameTooltip:AddDoubleLine("Pinned:", "|cffffd133Yes|r", 0.72, 0.76, 0.82, 1, 1, 1)
                    end
                    if e.dm.lastText and e.dm.lastText ~= "" then
                        local preview = (#e.dm.lastText > 64) and (e.dm.lastText:sub(1, 61) .. "...") or e.dm.lastText
                        GameTooltip:AddLine(preview, Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3], true)
                    end
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine("Right-click for options (Pin, Close DM)", 0.78, 0.72, 0.58)
                    GameTooltip:Show()
                else
                    local dp = Store.GetPlayer(e.dm.playerKey)
                    local friendInfo = Actions.GetFriendInfo(e.dm.playerKey, dp)
                    local dmHeading = Util.ColorizeName(e.dm.name, e.dm.class)
                    if friendInfo then
                        dmHeading = dmHeading .. " " .. Actions.FormatFriendTag(friendInfo)
                    end
                    GameTooltip:AddLine(dmHeading, 1, 1, 1)
                    local isOffline = ChatUI.IsPlayerKnownOffline(e.dm.playerKey, dp)
                    if isOffline then
                        GameTooltip:AddDoubleLine("Status:", "|cff8c96a6Offline|r", 0.72, 0.76, 0.82, 1, 1, 1)
                    elseif friendInfo and friendInfo.online then
                        GameTooltip:AddDoubleLine("Status:", "|cff55e68aOnline|r", 0.72, 0.76, 0.82, 1, 1, 1)
                    end
                    if friendInfo and friendInfo.note then
                        GameTooltip:AddDoubleLine("Note:", friendInfo.note, 0.72, 0.76, 0.82, 0.92, 0.86, 0.72)
                    end
                    if e.dm.lastTime and e.dm.lastTime > 0 then
                        GameTooltip:AddDoubleLine("Last Whisper:", Util.FormatRelativeTime(e.dm.lastTime), 0.72, 0.76, 0.82, 0.9, 0.9, 0.9)
                    end
                    if e.dm.isPinned then
                        GameTooltip:AddDoubleLine("Pinned:", "|cffffd133Yes|r", 0.72, 0.76, 0.82, 1, 1, 1)
                    end
                    if e.dm.lastText and e.dm.lastText ~= "" then
                        local preview = (#e.dm.lastText > 64) and (e.dm.lastText:sub(1, 61) .. "...") or e.dm.lastText
                        GameTooltip:AddLine(preview, Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3], true)
                    end
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine("Right-click for options (Profile, /who, Pin, Close DM)", 0.78, 0.72, 0.58)
                    GameTooltip:Show()
                end
            elseif e.kind == "party_member" and e.member then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                local mp = Store.GetPlayer(e.member.key)
                local isSelf = Util.IsSelfPlayer(e.member.key, mp)
                local friendInfo = (not isSelf) and Actions.GetFriendInfo(e.member.key, mp) or nil
                local heading = Util.ColorizeName(e.member.name or e.member.key, e.member.class)
                local isOffline = e.isLive and ((e.member.offline == true) or (friendInfo and friendInfo.online == false))
                if isSelf then
                    heading = heading .. " |cffffd100(You)|r"
                else
                    if friendInfo then
                        heading = heading .. " " .. Actions.FormatFriendTag(friendInfo)
                    end
                    if isOffline then
                        heading = heading .. " |cff8c96a6(Offline)|r"
                    end
                end
                GameTooltip:AddLine(heading, 1, 1, 1)
                if isOffline then
                    GameTooltip:AddDoubleLine("Status:", "|cff8c96a6Offline|r", 0.72, 0.76, 0.82, 1, 1, 1)
                end
                if mp then
                    GameTooltip:AddLine(Util.FormatPlayerSubtitle(mp), 0.88, 0.84, 0.72)
                    if mp.guild and mp.guild ~= "" then
                        GameTooltip:AddLine("<" .. mp.guild .. ">", 0.44, 0.84, 0.54)
                    end
                end
                if friendInfo and friendInfo.note then
                    GameTooltip:AddLine("Note: " .. friendInfo.note, 0.92, 0.86, 0.72, true)
                end
                if not isSelf then
                    GameTooltip:AddLine("Click: Whisper (DM)  ·  Right-click: Options", 0.45, 0.82, 0.65)
                end
                GameTooltip:Show()
            elseif e.kind == "channel" and e.channelName then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine("#" .. (e.label or e.channelName), Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
                if e.channelName == "System" then
                    GameTooltip:AddLine("System feed · Level ups, skills, emotes & system", 0.78, 0.74, 0.62)
                elseif e.channelName == "Combat" then
                    GameTooltip:AddLine("Rewards feed · XP, loot, money, rep & honor (read-only)", 0.78, 0.74, 0.62)
                elseif e.isJoined then
                    local isCityOnly = (ns.CITY_ONLY_CHANNELS and ns.CITY_ONLY_CHANNELS[e.channelName]) and true or false
                    local isLocationScoped = (ns.ZONE_SCOPED_CHANNELS and ns.ZONE_SCOPED_CHANNELS[e.channelName] and not isCityOnly) and true or false
                    local joinedInfo = (e.channelName ~= "Local" and e.channelName ~= "Guild" and e.channelName ~= "Officer")
                        and Actions.GetJoinedChannelInfo(e.channelName)
                        or nil
                    local shardLabel = joinedInfo and Util.FormatShardLabel(joinedInfo.shard) or nil
                    local zoneLabel = nil
                    if isLocationScoped or isCityOnly then
                        local currentZone = Util.SafeString((GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or nil)
                        if e.channelName == "Local" or isCityOnly then
                            zoneLabel = currentZone or (joinedInfo and type(joinedInfo.zone) == "string" and joinedInfo.zone ~= "" and joinedInfo.zone or nil)
                        else
                            zoneLabel = (joinedInfo and type(joinedInfo.zone) == "string" and joinedInfo.zone ~= "" and joinedInfo.zone) or currentZone
                        end
                    end
                    if shardLabel and joinedInfo then
                        GameTooltip:AddLine("Active channel · " .. shardLabel .. " (" .. joinedInfo.rawName .. ")", 0.45, 0.85, 0.88)
                        if zoneLabel then
                            GameTooltip:AddLine("Zone: " .. zoneLabel, 0.56, 0.88, 0.66)
                        end
                    elseif zoneLabel then
                        if isCityOnly then
                            GameTooltip:AddLine("Active city channel · " .. zoneLabel, 0.56, 0.88, 0.66)
                        elseif e.channelName == "Local" then
                            GameTooltip:AddLine("Active zone · " .. zoneLabel .. " (Say / Yell)", 0.56, 0.88, 0.66)
                        else
                            GameTooltip:AddLine("Active zone · " .. zoneLabel, 0.56, 0.88, 0.66)
                        end
                    else
                        GameTooltip:AddLine("Active channel", 0.45, 0.85, 0.55)
                    end
                elseif ns.CITY_ONLY_CHANNELS[e.channelName] then
                    GameTooltip:AddLine("Capital city channel · Read-only outside cities", 0.78, 0.74, 0.62)
                elseif e.channelName == "Guild" or e.channelName == "Officer" then
                    GameTooltip:AddLine("Not currently in a guild", 0.78, 0.74, 0.62)
                else
                    GameTooltip:AddLine("Not currently joined · Viewing saved history", 0.78, 0.74, 0.62)
                end
                if Store.IsChatChannelMuted(e.channelName) then
                    GameTooltip:AddLine("Muted · Hidden from All Chat & unread badges", 0.95, 0.72, 0.36)
                end
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Right-click for options", 0.78, 0.72, 0.58)
                GameTooltip:Show()
            end
        end
    end)
    row:SetScript("OnLeave", function(self)
        local e = self.entry
        if e and e.kind == "header" then
            self.bg:SetColorTexture(0, 0, 0, 0)
            if self.sectionArrow and self.sectionArrow.SetVertexColor then
                if e.isCollapsed then
                    self.sectionArrow:SetVertexColor(0.88, 0.74, 0.44, 0.95)
                else
                    self.sectionArrow:SetVertexColor(0.68, 0.56, 0.34, 0.85)
                end
            end
        elseif e and e.threadId and e.threadId == state.activeThreadId then
            Widgets.SetColor(self.bg, Theme.ROW_ACTIVE)
        else
            self.bg:SetColorTexture(0, 0, 0, 0)
        end
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    row:SetScript("OnClick", function(self, button)
        if button == "LeftButton" and drag.suppressNextClick then
            drag.suppressNextClick = false
            return
        end
        local e = self.entry
        if not e then
            return
        end
        if button == "RightButton" then
            Util.PlayUISound("click")
            openSidebarContextMenu(e)
            return
        end
        if e.kind == "header" and e.sectionKey then
            Util.PlayUISound("select")
            Store.ToggleChatSectionCollapsed(e.sectionKey)
            ChatWindow.Refresh()
            return
        end
        if e.kind == "hidden_toggle" then
            Util.PlayUISound("select")
            state.showHiddenChannels = not state.showHiddenChannels
            ChatWindow.Refresh()
            return
        end
        if e.kind == "party_member" and e.member then
            local mp = Store.GetPlayer(e.member.key)
            if Util.IsSelfPlayer(e.member.key, mp) then
                return
            end
            if IsShiftKeyDown and IsShiftKeyDown() then
                if ns.UI and ns.UI.OpenPlayerProfile then
                    ns.UI.OpenPlayerProfile(e.member.key)
                end
            else
                Util.PlayUISound("select")
                ChatWindow.OpenDM(e.member.key)
            end
            return
        end
        if not e.threadId then
            return
        end
        Util.PlayUISound("select")
        if e.kind == "party" and e.party and e.party.id then
            if state.activeThreadId == e.threadId then
                state.expandedParties[e.party.id] = not ChatUI.IsPartyExpanded(e.party)
            else
                state.expandedParties[e.party.id] = true
            end
        end
        ChatUI.SelectThread(e.threadId)
    end)

    state.sidebarPool[index] = row
    return row
end

---@param body Frame
---@return Frame sidebarWrap
function ChatUI.BuildSidebar(body)
    local sidebarWrap = CreateFrame("Frame", nil, body)
    sidebarWrap:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    sidebarWrap:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
    sidebarWrap:SetWidth(Layout.CHAT_SIDEBAR_WIDTH)
    Widgets.StylePanel(sidebarWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    ui.sidebarScroll, ui.sidebarChild, ui.sidebarTrack, ui.updateSidebarScroll = Widgets.CreateScrollPane(sidebarWrap, {
        trackWidth = 4,
        right = -7,
        childWidth = Layout.CHAT_SIDEBAR_WIDTH - 10,
        wheelStep = 28,
    })
    sidebarWrap:SetScript("OnHide", function()
        finishSidebarDrag(false)
    end)

    return sidebarWrap
end

function ChatUI.BuildSidebarEntries()
    return buildSidebarEntries()
end

function ChatUI.RenderSidebar()
    local entries = buildSidebarEntries()
    local showTrack = (ui.sidebarTrack and ui.sidebarTrack:IsShown()) and true or false
    local fallbackW = (ui.sidebarWrap and Widgets.GetMeasuredWidth(ui.sidebarWrap, Layout.CHAT_SIDEBAR_WIDTH) or Layout.CHAT_SIDEBAR_WIDTH) - (showTrack and 9 or 4)
    local width = math.max(100, Widgets.GetMeasuredWidth(ui.sidebarScroll, fallbackW))
    ui.sidebarChild:SetWidth(width)

    local sideFontSz = Widgets.GetSidebarFontSize()
    local yOffset = 2
    for i = 1, #entries do
        local e = entries[i]
        local row = getOrCreateSidebarRow(i)
        row.entry = e
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", ui.sidebarChild, "TOPLEFT", 0, -yOffset)
        row:SetWidth(width)

        local rowTop = yOffset
        if e.kind == "header" then
            local showDivider = (i > 1)
            if showDivider then
                yOffset = yOffset + 9
                rowTop = yOffset
                row:SetPoint("TOPLEFT", ui.sidebarChild, "TOPLEFT", 0, -yOffset)
            end
            local isCollapsed = e.isCollapsed and true or false
            local showCollapsedUnread = isCollapsed and (e.unread ~= nil) and (e.unread > 0)
            row:SetHeight(SIDEBAR_HEADER_HEIGHT)
            row:EnableMouse(e.sectionKey ~= nil)
            row.bg:SetColorTexture(0, 0, 0, 0)
            row.divider:SetShown(showDivider)
            row.accent:SetShown(isCollapsed and e.hasActiveThread == true)
            row.unreadPip:Hide()
            row.statusDot:Hide()
            row.treeLine:Hide()
            row.classIcon:Hide()
            row.expandBtn:Hide()
            row.mutedIcon:Hide()
            row.pinIcon:Hide()
            row.sectionArrow:SetShown(e.sectionKey ~= nil)
            if e.sectionKey ~= nil then
                setChevronExpanded(row.sectionArrow, not isCollapsed)
                if row.sectionArrow.SetVertexColor then
                    if isCollapsed then
                        row.sectionArrow:SetVertexColor(0.88, 0.74, 0.44, 0.95)
                    else
                        row.sectionArrow:SetVertexColor(0.68, 0.56, 0.34, 0.85)
                    end
                end
            end
            row.badgeFrame:SetShown(showCollapsedUnread)
            if showCollapsedUnread then
                row.badgeFrame:ClearAllPoints()
                row.badgeFrame:SetPoint("RIGHT", row, "RIGHT", -6, 0)
                local badgeKind = "channel"
                if e.sectionKey == "dms" and e.isBNetOnlyUnread then
                    badgeKind = "bnet"
                elseif e.sectionKey == "dms" then
                    badgeKind = "dm"
                elseif e.sectionKey == "live_group" or e.sectionKey == "past_parties" then
                    badgeKind = "party"
                end
                applyUnreadBadge(row.badgeFrame, row.badgeBg, row.badge, e.unread, badgeKind)
            end
            Widgets.ApplyChatFont(row.label, 10)
            row.label:SetAlpha(1.0)
            row.label:ClearAllPoints()
            if e.sectionKey ~= nil then
                row.label:SetPoint("LEFT", row, "LEFT", 18, 0)
            else
                row.label:SetPoint("LEFT", row, "LEFT", 10, 0)
            end
            if showCollapsedUnread then
                row.label:SetPoint("RIGHT", row.badgeFrame, "LEFT", -4, 0)
            else
                row.label:SetPoint("RIGHT", row, "RIGHT", -6, 0)
            end
            local titleColor = showCollapsedUnread and "f0d48a" or "a88d56"
            row.label:SetText("|cff" .. titleColor .. e.label .. "|r")
            yOffset = yOffset + SIDEBAR_HEADER_HEIGHT
        elseif e.kind == "hint" then
            row:SetHeight(18)
            row:EnableMouse(false)
            row.bg:SetColorTexture(0, 0, 0, 0)
            row.divider:Hide()
            row.accent:Hide()
            row.unreadPip:Hide()
            row.statusDot:Hide()
            row.treeLine:Hide()
            row.classIcon:Hide()
            row.expandBtn:Hide()
            row.badgeFrame:Hide()
            row.mutedIcon:Hide()
            row.sectionArrow:Hide()
            row.pinIcon:Hide()
            Widgets.ApplyChatFont(row.label, 11)
            row.label:SetAlpha(1.0)
            row.label:ClearAllPoints()
            row.label:SetPoint("LEFT", row, "LEFT", 10, 0)
            row.label:SetPoint("RIGHT", row, "RIGHT", -6, 0)
            row.label:SetText("|cff6e6658" .. e.label .. "|r")
            yOffset = yOffset + 18
        elseif e.kind == "hidden_toggle" then
            row:SetHeight(19)
            row:EnableMouse(true)
            row.bg:SetColorTexture(0, 0, 0, 0)
            row.divider:Hide()
            row.accent:Hide()
            row.unreadPip:Hide()
            row.statusDot:Hide()
            row.treeLine:Hide()
            row.classIcon:Hide()
            row.expandBtn:Hide()
            row.badgeFrame:Hide()
            row.mutedIcon:Hide()
            row.sectionArrow:Hide()
            row.pinIcon:Hide()
            Widgets.ApplyChatFont(row.label, 11)
            row.label:SetAlpha(0.85)
            row.label:ClearAllPoints()
            row.label:SetPoint("LEFT", row, "LEFT", 10, 0)
            row.label:SetPoint("RIGHT", row, "RIGHT", -6, 0)
            row.label:SetText("|cff8c96a6" .. e.label .. "|r")
            yOffset = yOffset + 19
        elseif e.kind == "party_member" and e.member then
            row:SetHeight(SIDEBAR_MEMBER_HEIGHT)
            row:EnableMouse(true)
            row.bg:SetColorTexture(0, 0, 0, 0)
            row.divider:Hide()
            row.accent:Hide()
            row.unreadPip:Hide()
            row.statusDot:Hide()
            row.badgeFrame:Hide()
            row.mutedIcon:Hide()
            row.sectionArrow:Hide()
            row.pinIcon:Hide()
            row.expandBtn:Hide()
            row.treeLine:Show()
            Widgets.ApplyChatFont(row.label, math.max(11, sideFontSz - 1))

            local hasIcon = Widgets.SetClassIcon(row.classIcon, e.member.class)
            row.classIcon:SetShown(hasIcon)
            row.label:ClearAllPoints()
            if hasIcon then
                row.label:SetPoint("LEFT", row.classIcon, "RIGHT", 5, 0)
            else
                row.label:SetPoint("LEFT", row, "LEFT", 18, 0)
            end
            row.label:SetPoint("RIGHT", row, "RIGHT", -6, 0)

            local mp = Store.GetPlayer(e.member.key)
            local isSelf = Util.IsSelfPlayer(e.member.key, mp)
            local friendInfo = (not isSelf) and Actions.GetFriendInfo(e.member.key, mp) or nil
            local isOffline = (not isSelf) and e.isLive and ((e.member.offline == true) or (friendInfo and friendInfo.online == false))
            local fPip = (not isSelf) and Actions.FormatFriendPip(friendInfo) or ""
            local memberName = e.member.name or e.member.key
            local colored = Util.ColorizeName(memberName, e.member.class)
            if row.classIcon.SetDesaturated then
                row.classIcon:SetDesaturated(isOffline and true or false)
            end
            if isSelf then
                row.label:SetText(colored .. " |cff8c96a6(You)|r")
                row.label:SetAlpha(0.68)
                row.classIcon:SetAlpha(0.68)
            elseif isOffline then
                row.label:SetText(fPip .. "|cff8c96a6" .. memberName .. " (Offline)|r")
                row.label:SetAlpha(0.60)
                row.classIcon:SetAlpha(0.50)
            else
                row.label:SetText(fPip .. colored)
                row.label:SetAlpha(e.isArchived and 0.80 or 1.0)
                row.classIcon:SetAlpha(e.isArchived and 0.80 or 1.0)
            end
            yOffset = yOffset + SIDEBAR_MEMBER_HEIGHT
        else
            local isActive = (e.threadId == state.activeThreadId)
            local hasUnread = (e.unread ~= nil) and (e.unread > 0)
            local isPartyRow = (e.kind == "party")
            local isMutedChannel = (e.kind == "channel") and (e.channelName ~= nil) and Store.IsChatChannelMuted(e.channelName) or false
            local showTopDivider = (e.kind == "all" and i > 1)
            if showTopDivider then
                yOffset = yOffset + 6
                row:SetPoint("TOPLEFT", ui.sidebarChild, "TOPLEFT", 0, -yOffset)
            end
            row:SetHeight(SIDEBAR_ROW_HEIGHT)
            row:EnableMouse(true)
            row.divider:SetShown(showTopDivider)
            row.treeLine:Hide()
            row.classIcon:Hide()
            row.sectionArrow:Hide()
            Widgets.ApplyChatFont(row.label, sideFontSz)
            row.label:SetAlpha(1.0)
            row.accent:SetShown(isActive)
            if isActive then
                Widgets.SetColor(row.bg, Theme.ROW_ACTIVE)
            else
                row.bg:SetColorTexture(0, 0, 0, 0)
            end

            row.expandBtn:SetShown(isPartyRow)
            if isPartyRow then
                setChevronExpanded(row.expandArrow, e.isExpanded and true or false)
            end

            row.unreadPip:SetShown(hasUnread and not isActive)
            row.badgeFrame:ClearAllPoints()
            row.badgeFrame:SetPoint("RIGHT", row, "RIGHT", -6, 0)
            row.badgeFrame:SetShown(hasUnread)
            row.mutedIcon:SetShown(isMutedChannel and not hasUnread)
            local isPinnedDM = (e.kind == "dm") and e.dm ~= nil and e.dm.isPinned == true
            row.pinIcon:ClearAllPoints()
            if hasUnread then
                row.pinIcon:SetPoint("RIGHT", row.badgeFrame, "LEFT", -4, 0)
            else
                row.pinIcon:SetPoint("RIGHT", row, "RIGHT", -6, 0)
            end
            row.pinIcon:SetShown(isPinnedDM)
            if hasUnread then
                local badgeKind = "channel"
                if e.kind == "dm" and e.dm and e.dm.isBNet then
                    row.unreadPip:SetColorTexture(0.32, 0.78, 1.00, 0.95)
                    badgeKind = "bnet"
                elseif e.kind == "dm" then
                    row.unreadPip:SetColorTexture(1.00, 0.48, 0.92, 0.95)
                    badgeKind = "dm"
                elseif e.kind == "party" then
                    row.unreadPip:SetColorTexture(0.58, 0.72, 1.00, 0.95)
                    badgeKind = "party"
                else
                    row.unreadPip:SetColorTexture(1.00, 0.80, 0.18, 0.95)
                    badgeKind = "channel"
                end
                applyUnreadBadge(row.badgeFrame, row.badgeBg, row.badge, e.unread, badgeKind)
            end

            local showStatusDot = (e.kind == "party" and e.isLive) or (e.kind == "all")
            row.statusDot:SetShown(showStatusDot)
            row.statusDot:ClearAllPoints()
            row.label:ClearAllPoints()
            if isPartyRow then
                if e.isLive then
                    row.statusDot:SetPoint("LEFT", row.expandBtn, "RIGHT", 1, 0)
                    row.statusDot:SetColorTexture(0.28, 0.92, 0.45, 1.0)
                    row.label:SetPoint("LEFT", row.statusDot, "RIGHT", 5, 0)
                else
                    row.label:SetPoint("LEFT", row.expandBtn, "RIGHT", 2, 0)
                end
            elseif e.kind == "all" then
                row.statusDot:SetPoint("LEFT", row, "LEFT", 10, 0)
                row.statusDot:SetColorTexture(1.00, 0.82, 0.18, 1.0)
                row.label:SetPoint("LEFT", row.statusDot, "RIGHT", 6, 0)
            else
                row.label:SetPoint("LEFT", row, "LEFT", 10, 0)
            end
            if isPinnedDM then
                row.label:SetPoint("RIGHT", row.pinIcon, "LEFT", -4, 0)
            elseif hasUnread then
                row.label:SetPoint("RIGHT", row.badgeFrame, "LEFT", -4, 0)
            elseif isMutedChannel then
                row.label:SetPoint("RIGHT", row.mutedIcon, "LEFT", -4, 0)
            else
                row.label:SetPoint("RIGHT", row, "RIGHT", -6, 0)
            end

            local displayText = e.label
            if e.kind == "party" and e.isLive then
                displayText = "|cff" .. (e.colorHex or "aaaaff") .. e.label .. "|r"
            elseif e.kind == "party" and e.isArchived then
                displayText = "|cff8892a0" .. e.label .. "|r"
            elseif e.kind == "channel" then
                local nameColor = (hasUnread or isActive) and "ffffff" or ((e.isJoined and not isMutedChannel) and "d4c8b0" or "8a8172")
                local suffix = e.isHidden and " |cff6e6658(hidden)|r" or ""
                displayText = "|cff" .. (e.colorHex or "6eb5d8") .. "#|r |cff" .. nameColor .. e.label .. "|r" .. suffix
                if not isActive and not hasUnread and (not e.isJoined or e.isHidden or isMutedChannel) then
                    row.label:SetAlpha((e.isHidden or isMutedChannel) and 0.56 or 0.62)
                end
            elseif e.kind == "all" then
                local allColor = isActive and "ffffff" or "e6dbc4"
                displayText = "|cff" .. allColor .. e.label .. "|r"
            elseif e.kind == "dm" and e.dm then
                if e.dm.isBNet and e.dm.bnetKey then
                    local bnInfo = Actions.GetBNetFriendInfo(e.dm.bnetKey, e.dm.bnetAccountID)
                    local bnName = (bnInfo and bnInfo.displayName) or e.dm.name
                    local isOffline = bnInfo and (not bnInfo.isOnline)
                    if isOffline then
                        displayText = Actions.GetBNetIconMarkup(13) .. " |cff8c96a6" .. bnName .. " (Offline)|r"
                        if not isActive and not hasUnread then
                            row.label:SetAlpha(0.62)
                        end
                    else
                        displayText = Actions.GetBNetIconMarkup(13) .. " |cff52c8ff" .. bnName .. "|r"
                    end
                else
                    local dp = Store.GetPlayer(e.dm.playerKey)
                    local friendInfo = Actions.GetFriendInfo(e.dm.playerKey, dp)
                    local isOffline = ChatUI.IsPlayerKnownOffline(e.dm.playerKey, dp)
                    if isOffline then
                        displayText = Actions.FormatFriendPip(friendInfo) .. "|cff8c96a6" .. e.dm.name .. " (Offline)|r"
                        if not isActive and not hasUnread then
                            row.label:SetAlpha(0.62)
                        end
                    else
                        displayText = Actions.FormatFriendPip(friendInfo) .. Util.ColorizeName(e.dm.name, e.dm.class)
                    end
                end
            end
            row.label:SetText(displayText)

            yOffset = yOffset + SIDEBAR_ROW_HEIGHT
        end
        row._topY = rowTop
        row._bottomY = yOffset
        row:Show()
    end

    state.sidebarRenderedCount = #entries
    for i = #entries + 1, #state.sidebarPool do
        state.sidebarPool[i].entry = nil
        state.sidebarPool[i]:Hide()
    end

    state.sidebarContentHeight = math.max(1, yOffset + 4)
    ui.sidebarChild:SetHeight(state.sidebarContentHeight)
    ChatUI.UpdateSidebarScrollLayout()
end

function ChatUI.UpdateSidebarScrollLayout()
    if not ui.sidebarScroll or not ui.sidebarChild or not ui.updateSidebarScroll then
        return
    end
    Widgets.ApplyScrollHeight(ui.sidebarScroll, ui.sidebarChild, ui.updateSidebarScroll, state.sidebarContentHeight or 1)
    if ui.sidebarWrap then
        local showTrack = (ui.sidebarTrack and ui.sidebarTrack:IsShown()) and true or false
        local rightInset = showTrack and -7 or -2
        ui.sidebarScroll:ClearAllPoints()
        ui.sidebarScroll:SetPoint("TOPLEFT", ui.sidebarWrap, "TOPLEFT", 2, -2)
        ui.sidebarScroll:SetPoint("BOTTOMRIGHT", ui.sidebarWrap, "BOTTOMRIGHT", rightInset, 2)
        local wrapW = Widgets.GetMeasuredWidth(ui.sidebarWrap, Layout.CHAT_SIDEBAR_WIDTH)
        local targetW = math.max(100, wrapW - (showTrack and 9 or 4))
        ui.sidebarChild:SetWidth(targetW)
        local renderedCount = state.sidebarRenderedCount or 0
        for i = 1, renderedCount do
            local r = state.sidebarPool[i]
            if r then
                r:SetWidth(targetW)
            end
        end
    end
end
