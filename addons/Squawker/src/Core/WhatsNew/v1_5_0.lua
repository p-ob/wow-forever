---@type string, SquawkerNS
local _, ns = ...

if not (ns.WhatsNew and ns.WhatsNew.Register) then
    return
end

ns.WhatsNew.Register({
    version = "1.5.0",
    date = "2026-12-14",
    headline = "Auto-thank for stranger buffs, reorganized Settings, and a unified Chat & Social sidebar.",
    items = {
        {
            title = "Auto-thank strangers who buff you",
            body = "Turn on Auto-thank strangers who buff you under Settings > Social & Party to automatically /thank passersby outside your group, guild, and friends list after a natural 2-4.5s delay — with a 60s cooldown and automatic skip when you buffed them first.",
        },
        {
            title = "Reorganized Settings & leaner default storage",
            body = "Settings are now grouped into 8 clearer sections, and the default global message cap was tuned to 10,000 messages to keep SavedVariables lean and reloads fast.",
        },
        {
            title = "Unified Chat & Social side navigation",
            body = "The Social tab's left navigation rail now matches the Chat sidebar's adaptive width, section headers, active accents, unread badges, and presence picker so switching tabs feels seamless.",
        },
        {
            title = "Zone divider & Party Roster fixes",
            body = "All Chat now preserves chronological Entered <Zone> dividers as you travel, and live Party/Raid rosters no longer get stuck showing Unknown placeholders while player names load.",
        },
    },
})
