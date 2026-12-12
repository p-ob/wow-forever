---@type string, SquawkerNS
local _, ns = ...

if not (ns.WhatsNew and ns.WhatsNew.Register) then
    return
end

ns.WhatsNew.Register({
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
})
