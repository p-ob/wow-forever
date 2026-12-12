---@type string, SquawkerNS
local addonName, ns = ...

---@class SquawkerWhatsNew
local WhatsNew = {}
ns.WhatsNew = WhatsNew

---Curated, player-facing release highlights ordered newest-first.
---Add a new entry at the top when cutting a release that should display the "What's New" dialog.
---@type SquawkerReleaseNotes[]
local RELEASES = {
    {
        version = "1.2.0",
        date = "2026-12-09",
        headline = "Smoother party quest sharing, cleaner Settings, and a decluttered Party header.",
        items = {
            {
                title = "Auto-accept shared party quests",
                body = "Optional toggle in Settings -> Party & Group (and the Party Quests menu) to accept quests and escorts shared by your group automatically. Hold Shift to bypass.",
            },
            {
                title = "Smart retry for Share All Quests",
                body = "When sharing multiple quests with your party, quests that bounce because a teammate is busy are automatically queued and retried shortly afterward.",
            },
            {
                title = "Reorganized Settings",
                body = "Grouped Settings into five clearer sections: Chat & Appearance, Alerts & Filters, Party & Group, Window & Blizzard UI, and Storage & Data.",
            },
            {
                title = "Decluttered Party header",
                body = "Combined Voice, Reset, and Leave into a compact Group menu and made the Party Chat filter expand on click so titles have more room.",
            },
        },
    },
    {
        version = "1.1.0",
        date = "2026-12-07",
        headline = "A four-tab Guild Hub, unified Social sidebar, and expanded chat capture.",
        items = {
            {
                title = "Guild Hub (Roster, Chat, Bank, Info)",
                body = "Upgraded Social -> Guild with a sortable roster and officer actions, embedded Guild/Officer chat, an offline-cached Guild Bank viewer, and editable Guild Info & Event Log.",
            },
            {
                title = "Social sidebar navigation",
                body = "Replaced stacked horizontal Social sub-tabs with a grouped left sidebar matching Chat, with your presence status anchored at the bottom.",
            },
            {
                title = "Party Chat unread badge & DM search",
                body = "The Party Chat sub-tab now blinks with an unread count while you view Roster, Loot, Stats, or Awards, and search is now available on Character DMs and Party Chat.",
            },
            {
                title = "Native /bg, /who, and /inv commands",
                body = "Send Battleground chat, run /who lookups, and invite players directly from Squawker's compose box, plus Battle.net whisper fallback for offline friends.",
            },
        },
    },
    {
        version = "1.0.1",
        date = "2026-12-06",
        headline = "Welcome to Squawker with one-click recommended setup.",
        items = {
            {
                title = "Standalone Welcome & Recommended Setup",
                body = "Moved first-time setup into its own centered dialog with a one-click Use Recommended Settings preset.",
            },
        },
    },
    {
        version = "1.0.0",
        date = "2026-12-05",
        headline = "First stable release of Squawker for World of Warcraft: Forever.",
        items = {
            {
                title = "Two-Pane Chat & Direct Messages",
                body = "Persistent channels, Character & Battle.net DMs, drag-and-drop sidebar reordering, keyword alerts, spam filtering, and WoW Keybindings support.",
            },
            {
                title = "Integrated Party & Raid Hub",
                body = "Live and archived group threads with Chat, Roster, Loot rolls, Damage Meter Stats, role-normalized Run MVP & Awards, and Party Voice controls.",
            },
            {
                title = "Social Hub & Chat Analytics",
                body = "Unified Friends & Guild views, server chat leaderboards, zone breakdowns, and draggable Player Profiles.",
            },
        },
    },
}

---@return string?
function WhatsNew.GetCurrentVersion()
    if C_AddOns and C_AddOns.GetAddOnMetadata then
        local ok, ver = pcall(C_AddOns.GetAddOnMetadata, addonName or "Squawker", "Version")
        if ok and type(ver) == "string" then
            local trimmed = ver:match("^%s*(.-)%s*$")
            if trimmed and trimmed ~= "" then
                return trimmed
            end
        end
    end
    return nil
end

---@return SquawkerReleaseNotes[]
function WhatsNew.GetReleases()
    return RELEASES
end

---@param version? string
---@return SquawkerReleaseNotes?
function WhatsNew.GetReleaseForVersion(version)
    if type(version) ~= "string" or version == "" then
        return nil
    end
    for i = 1, #RELEASES do
        if RELEASES[i].version == version then
            return RELEASES[i]
        end
    end
    return nil
end

---@return SquawkerReleaseNotes?
function WhatsNew.GetLatestRelease()
    return RELEASES[1]
end

---@return boolean shouldShow, SquawkerReleaseNotes? release
function WhatsNew.ShouldShowOnLogin()
    local Store = ns.Store
    if not Store then
        return false, nil
    end
    if Store.ShouldShowWhatsNew and not Store.ShouldShowWhatsNew() then
        return false, nil
    end
    -- Brand-new installs see WelcomeView first; never stack both dialogs.
    if Store.HasSeenWelcome and not Store.HasSeenWelcome() then
        return false, nil
    end

    local currentVersion = WhatsNew.GetCurrentVersion()
    if not currentVersion then
        return false, nil
    end

    local lastSeen = Store.GetLastSeenVersion and Store.GetLastSeenVersion() or nil
    if lastSeen == currentVersion then
        return false, nil
    end

    local release = WhatsNew.GetReleaseForVersion(currentVersion)
    if not release then
        return false, nil
    end

    return true, release
end

---@param version? string
function WhatsNew.MarkCurrentVersionSeen(version)
    local Store = ns.Store
    if not Store or not Store.SetLastSeenVersion then
        return
    end
    local target = version or WhatsNew.GetCurrentVersion()
    if type(target) == "string" and target ~= "" then
        Store.SetLastSeenVersion(target)
    end
end
