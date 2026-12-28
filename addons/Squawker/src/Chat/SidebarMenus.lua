---@type string, SquawkerNS
local _, ns = ...

local Theme = ns.Theme
local Util = ns.Util
local Store = ns.Store
local Actions = ns.Actions
local Widgets = ns.Widgets
local ChatWindow = ns.UI.ChatWindow --[[@as SquawkerChatWindow]]
local ChatUI = ns._ChatUI
local state = ChatUI.state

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

local BUILTIN_NON_JOINABLE = {
    Local = true,
    System = true,
    Combat = true,
    Guild = true,
    Officer = true,
}

---@param e SquawkerChatSidebarEntry
local function openHeaderMenu(e)
    local sectionKey = e.sectionKey --[[@as string]]
    local isCollapsed = e.isCollapsed and true or false
    ---@type SquawkerContextMenuItem[]
    local items = {
        {
            label = isCollapsed and "Expand Section" or "Collapse Section",
            onClick = function()
                Store.ToggleChatSectionCollapsed(sectionKey)
                ChatWindow.Refresh()
            end,
        },
    }
    if e.unread and e.unread > 0 and e.sectionThreadIds and #e.sectionThreadIds > 0 then
        table.insert(items, {
            label = "Mark Section as Read",
            onClick = function()
                for i = 1, #e.sectionThreadIds do
                    Store.ClearUnread(e.sectionThreadIds[i])
                end
                ChatWindow.Refresh()
            end,
        })
    end
    if sectionKey == "world" and Actions.JoinChannel and Widgets.ShowPromptDialog then
        table.insert(items, {
            label = "Join / Create Channel...",
            color = Theme.SUCCESS,
            onClick = function()
                Widgets.ShowPromptDialog("Join or Create Channel (name [password])", "", "Join", function(input)
                    local chanName, pass = Util.Trim(input):match("^(%S+)%s*(.*)$")
                    if chanName and chanName ~= "" then
                        Actions.JoinChannel(chanName, pass ~= "" and pass or nil)
                    end
                end)
            end,
        })
    elseif sectionKey == "dms" and ChatWindow.OpenDM and Widgets.ShowPromptDialog then
        table.insert(items, {
            label = "New Direct Message...",
            color = Theme.SUCCESS,
            onClick = function()
                Widgets.ShowPromptDialog("New Direct Message (character name or BattleTag)", "", "Open DM", function(input)
                    local clean = Util.Trim(input)
                    if clean ~= "" then
                        local bnFriend = Actions.FindBNetFriendByName and Actions.FindBNetFriendByName(clean) or nil
                        if bnFriend and type(bnFriend.bnetKey) == "string" and bnFriend.bnetKey ~= "" and ChatWindow.OpenBNetDM then
                            ChatWindow.OpenBNetDM(bnFriend.bnetKey)
                            return
                        end
                        local normalizedKey = Util.NormalizePlayer(clean)
                        local existingKey = Store.FindPlayerByName
                            and (Store.FindPlayerByName(normalizedKey) or Store.FindPlayerByName(clean))
                            or nil
                        local targetKey = existingKey or normalizedKey
                        if targetKey and targetKey ~= "" then
                            ChatWindow.OpenDM(targetKey)
                        end
                    end
                end)
            end,
        })
    end
    if Store.HasCustomSidebarOrder and Store.HasCustomSidebarOrder() and Store.ResetChatSidebarOrder then
        table.insert(items, { isDivider = true })
        table.insert(items, {
            label = "Reset Sidebar Order",
            color = Theme.WARNING,
            onClick = function()
                Store.ResetChatSidebarOrder()
                ChatWindow.Refresh()
            end,
        })
    end
    Widgets.ShowContextMenu(e.label, items)
end

local function openAllChatMenu()
    local totalUnread = Store.GetTotalUnread and Store.GetTotalUnread() or 0
    ---@type SquawkerContextMenuItem[]
    local items = {
        {
            label = totalUnread > 0 and ("Mark All as Read (" .. tostring(totalUnread) .. ")") or "Mark All as Read",
            disabled = totalUnread <= 0,
            onClick = function()
                if Store.ClearAllUnread then
                    Store.ClearAllUnread()
                end
                if ChatUI.NotifyExternalBadges then
                    ChatUI.NotifyExternalBadges()
                end
                ChatWindow.Refresh()
            end,
        },
    }
    if Store.HasCustomSidebarOrder and Store.HasCustomSidebarOrder() and Store.ResetChatSidebarOrder then
        table.insert(items, { isDivider = true })
        table.insert(items, {
            label = "Reset Sidebar Order",
            color = Theme.WARNING,
            onClick = function()
                Store.ResetChatSidebarOrder()
                ChatWindow.Refresh()
            end,
        })
    end
    Widgets.ShowContextMenu("All Chat", items)
end

---@param e SquawkerChatSidebarEntry
local function openDMMenu(e)
    local dm = e.dm --[[@as SquawkerDMThreadSummary]]
    local dmThreadId = e.threadId
    if dm.isBNet and dm.bnetKey then
        local bnKey = dm.bnetKey --[[@as string]]
        local bnInfo = Actions.GetBNetFriendInfo(bnKey, dm.bnetAccountID)
        local displayName = (bnInfo and bnInfo.displayName) or dm.name
        local heading = Actions.GetBNetIconMarkup(14) .. " |cff52c8ff" .. displayName .. "|r"
        ---@type SquawkerContextMenuItem[]
        local items = {}
        local sameWoW = bnInfo and Actions.IsBNetFriendInSameWoW and Actions.IsBNetFriendInSameWoW(bnInfo) or false
        local isOppositeFaction = (sameWoW and bnInfo and Actions.IsBNetFriendOppositeFaction)
            and Actions.IsBNetFriendOppositeFaction(bnInfo)
            or false
        local canInvite = false
        if sameWoW and bnInfo then
            if Actions.CanInviteBNetFriend then
                canInvite = Actions.CanInviteBNetFriend(bnInfo) and true or false
            else
                canInvite = (type(bnInfo.gameAccountID) == "number" and bnInfo.gameAccountID > 0)
            end
        end
        local profileKey = (sameWoW and bnInfo and Actions.ResolveBNetFriendPlayerKey)
            and Actions.ResolveBNetFriendPlayerKey(bnInfo)
            or nil
        if profileKey and profileKey ~= "" and ChatWindow.OpenDM then
            local charLabel = (bnInfo and bnInfo.characterName) or Util.StripRealm(profileKey)
            table.insert(items, {
                label = isOppositeFaction and ("Whisper " .. charLabel .. " (Opposite Faction)") or ("Whisper " .. charLabel),
                color = Theme.GOLD_HIGHLIGHT,
                disabled = isOppositeFaction,
                onClick = function()
                    ChatWindow.OpenDM(profileKey)
                end,
            })
        end
        if sameWoW and bnInfo and type(bnInfo.gameAccountID) == "number" and bnInfo.gameAccountID > 0 and Actions.InviteBNetFriend then
            table.insert(items, {
                label = (not canInvite) and "Invite to Party (Opposite Faction)" or "Invite to Party",
                disabled = not canInvite,
                onClick = function()
                    Actions.InviteBNetFriend(bnKey, dm.bnetAccountID)
                end,
            })
        end
        if profileKey and profileKey ~= "" and ns.UI and ns.UI.OpenPlayerProfile then
            table.insert(items, {
                label = "View Profile",
                onClick = function()
                    ns.UI.OpenPlayerProfile(profileKey)
                end,
            })
        end
        if bnInfo and type(bnInfo.bnetAccountID) == "number" and bnInfo.bnetAccountID > 0 and Actions.SetBNetFriendNote and Widgets.ShowPromptDialog then
            table.insert(items, {
                label = "Edit Note...",
                onClick = function()
                    Widgets.ShowPromptDialog("Friend Note for " .. displayName, bnInfo.note or "", "Save Note", function(noteText)
                        Actions.SetBNetFriendNote(bnInfo.bnetAccountID, noteText)
                        ChatWindow.Refresh()
                    end)
                end,
            })
        end
        if #items > 0 then
            table.insert(items, { isDivider = true })
        end
        if e.unread and e.unread > 0 and dmThreadId then
            table.insert(items, {
                label = "Mark as Read",
                onClick = function()
                    Store.ClearUnread(dmThreadId)
                    ChatWindow.Refresh()
                end,
            })
        end
        table.insert(items, {
            label = dm.isPinned and "Unpin" or "Pin to Top",
            onClick = function()
                Store.ToggleDMPinned("bnet:" .. bnKey)
                ChatWindow.Refresh()
            end,
        })
        if #items > 0 then
            table.insert(items, { isDivider = true })
        end
        table.insert(items, {
            label = "Close DM",
            color = Theme.DANGER,
            onClick = function()
                Store.DismissDM("bnet:" .. bnKey)
                if state.activeThreadId == dmThreadId then
                    ChatUI.SelectThread("all")
                    return
                end
                ChatWindow.Refresh()
            end,
        })
        Widgets.ShowContextMenu(heading, items)
        return
    end

    local dp = Store.GetPlayer(dm.playerKey)
    local heading = Util.ColorizeName(dm.name, dm.class)
    ---@type SquawkerContextMenuItem[]
    local items = {}
    ChatUI.AppendPlayerMenuItems(items, dm.playerKey, {
        displayName = dm.name or dm.playerKey,
        player = dp,
        includeDM = false,
    })
    if e.unread and e.unread > 0 and dmThreadId then
        table.insert(items, {
            label = "Mark as Read",
            onClick = function()
                Store.ClearUnread(dmThreadId)
                ChatWindow.Refresh()
            end,
        })
    end
    table.insert(items, {
        label = dm.isPinned and "Unpin" or "Pin to Top",
        onClick = function()
            Store.ToggleDMPinned(dm.playerKey)
            ChatWindow.Refresh()
        end,
    })
    table.insert(items, { isDivider = true })
    table.insert(items, {
        label = "Close DM",
        color = Theme.DANGER,
        onClick = function()
            Store.DismissDM(dm.playerKey)
            if state.activeThreadId == dmThreadId then
                ChatUI.SelectThread("all")
            else
                ChatWindow.Refresh()
            end
        end,
    })
    Widgets.ShowContextMenu(heading, items)
end

---@param e SquawkerChatSidebarEntry
local function openChannelMenu(e)
    local chName = e.channelName --[[@as string]]
    local chThreadId = e.threadId
    local isHidden = e.isHidden and true or false
    local isMuted = Store.IsChatChannelMuted(chName)
    local canJoin = (not e.isJoined) and (not ns.CITY_ONLY_CHANNELS[chName]) and (not BUILTIN_NON_JOINABLE[chName])
    local canLeave = (e.isJoined and true or false) and (not BUILTIN_NON_JOINABLE[chName])

    ---@type SquawkerContextMenuItem[]
    local items = {}
    if canJoin then
        table.insert(items, {
            label = "Join Channel",
            color = Theme.SUCCESS,
            onClick = function()
                Actions.JoinChannel(chName)
            end,
        })
    elseif canLeave and Actions.LeaveChannel then
        table.insert(items, {
            label = "Leave Channel",
            color = Theme.DANGER,
            onClick = function()
                Actions.LeaveChannel(chName)
            end,
        })
    end
    if e.unread and e.unread > 0 and chThreadId then
        table.insert(items, {
            label = "Mark as Read",
            onClick = function()
                Store.ClearUnread(chThreadId)
                ChatWindow.Refresh()
            end,
        })
    end
    table.insert(items, {
        label = isMuted and "Unmute Channel" or "Mute Channel",
        color = isMuted and Theme.SUCCESS or Theme.WARNING,
        onClick = function()
            local nowMuted = Store.ToggleChatChannelMuted(chName)
            if nowMuted and chThreadId then
                Store.ClearUnread(chThreadId)
            end
            ChatWindow.Refresh()
        end,
    })
    if not PERMANENT_CHANNELS[chName] then
        table.insert(items, { isDivider = true })
        table.insert(items, {
            label = isHidden and "Unhide Channel" or "Hide Channel",
            color = isHidden and Theme.SUCCESS or Theme.DANGER,
            onClick = function()
                local nowHidden = Store.ToggleChatChannelHidden(chName)
                if nowHidden and state.activeThreadId == chThreadId and not state.showHiddenChannels then
                    ChatUI.SelectThread("all")
                else
                    ChatWindow.Refresh()
                end
            end,
        })
    end
    Widgets.ShowContextMenu("#" .. (e.label or chName), items)
end

---@param e SquawkerChatSidebarEntry
local function openPartyMenu(e)
    local party = e.party --[[@as SquawkerPartyThread]]
    local partyThreadId = e.threadId
    local expanded = ChatUI.IsPartyExpanded(party)
    ---@type SquawkerContextMenuItem[]
    local items = {
        {
            label = "View Roster & Controls",
            color = Theme.GOLD_HIGHLIGHT,
            onClick = function()
                if ChatWindow.OpenParty then
                    ChatWindow.OpenParty(party.id, "roster")
                end
            end,
        },
        {
            label = "View Loot & Rolls",
            onClick = function()
                if ChatWindow.OpenParty then
                    ChatWindow.OpenParty(party.id, "loot")
                end
            end,
        },
        {
            label = "View Combat Stats",
            onClick = function()
                if ChatWindow.OpenParty then
                    ChatWindow.OpenParty(party.id, "stats")
                end
            end,
        },
        {
            label = "View Awards",
            onClick = function()
                if ChatWindow.OpenParty then
                    ChatWindow.OpenParty(party.id, "awards")
                end
            end,
        },
        { isDivider = true },
        {
            label = expanded and "Collapse Members" or "Expand Members",
            onClick = function()
                state.expandedParties[party.id] = not expanded
                ChatWindow.Refresh()
            end,
        },
    }
    if e.unread and e.unread > 0 and partyThreadId then
        table.insert(items, {
            label = "Mark as Read",
            onClick = function()
                Store.ClearUnread(partyThreadId)
                ChatWindow.Refresh()
            end,
        })
    end
    if e.isArchived then
        table.insert(items, { isDivider = true })
        table.insert(items, {
            label = "Delete from History",
            color = Theme.DANGER,
            onClick = function()
                if Store.DeleteArchivedParty(party.id) then
                    state.expandedParties[party.id] = nil
                    if state.activeThreadId == partyThreadId then
                        ChatUI.SelectThread("all")
                    else
                        ChatWindow.Refresh()
                    end
                end
            end,
        })
    end
    Widgets.ShowContextMenu(party.title or (party.isRaid and "Raid" or "Party"), items)
end

---@param e SquawkerChatSidebarEntry
local function openPartyMemberMenu(e)
    local member = e.member --[[@as SquawkerPartyMember]]
    local mp = Store.GetPlayer(member.key)
    if Util.IsSelfPlayer(member.key, mp) then
        return
    end
    local heading = Util.ColorizeName(member.name or member.key, member.class)
    ---@type SquawkerContextMenuItem[]
    local items = {}
    ChatUI.AppendPlayerMenuItems(items, member.key, {
        displayName = member.name or member.key,
        player = mp,
        includeDM = true,
        dmLabel = "Whisper (DM)",
        dmOfflineLabel = "Whisper (Offline)",
        includeFriend = false,
        includeInvite = e.isArchived and true or false,
        includeIgnore = true,
    })
    Widgets.ShowContextMenu(heading, items)
end

---@param e? SquawkerChatSidebarEntry
function ChatUI.OpenSidebarContextMenu(e)
    if not e then
        return
    end
    if e.kind == "header" and e.sectionKey then
        openHeaderMenu(e)
    elseif e.kind == "all" then
        openAllChatMenu()
    elseif e.kind == "dm" and e.dm then
        openDMMenu(e)
    elseif e.kind == "channel" and e.channelName then
        openChannelMenu(e)
    elseif e.kind == "party" and e.party then
        openPartyMenu(e)
    elseif e.kind == "party_member" and e.member then
        openPartyMemberMenu(e)
    end
end
