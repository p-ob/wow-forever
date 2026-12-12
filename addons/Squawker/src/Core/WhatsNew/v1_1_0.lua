---@type string, SquawkerNS
local _, ns = ...

if not (ns.WhatsNew and ns.WhatsNew.Register) then
    return
end

ns.WhatsNew.Register({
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
})
