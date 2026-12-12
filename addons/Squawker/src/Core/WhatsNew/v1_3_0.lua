---@type string, SquawkerNS
local _, ns = ...

if not (ns.WhatsNew and ns.WhatsNew.Register) then
    return
end

ns.WhatsNew.Register({
    version = "1.3.0",
    date = "2026-12-12",
    headline = "Peer-to-peer party & guild sync, movement focus guard, link picker, and responsive portrait layouts.",
    items = {
        {
            title = "Live typing indicators, Party catch-up & Guild Bank sync",
            body = "See when other Squawker users are typing in DMs, Party/Raid, and Guild chat; automatically backfill recent party chat, loot, and stats after a mid-run join or /reload; and sync fresh Guild Bank snapshots from guildmates anywhere.",
        },
        {
            title = "Release chat focus when trying to move",
            body = "Clicking the 3D world, turning your camera, or holding movement keys automatically exits chat inputs and rewinds accidental 'wwww' movement characters without losing your draft.",
        },
        {
            title = "Insert Link picker & drag-and-drop linking",
            body = "Click the chain-link icon on the compose bar to search and insert quests, bag items, equipped gear, your location, or a map pin—or drag items and spells straight onto the input box.",
        },
        {
            title = "Responsive portrait & multi-monitor layouts",
            body = "Auto-stacks the channel sidebar in tall portrait windows, expands resize bounds dynamically across secondary monitors with all-edge resize handles, and hides the title-bar close button while Blizzard chat is hidden.",
        },
        {
            title = "Streamlined Party controls & per-fight archived stats",
            body = "Folded Ready Check, Pull Timer, Role Poll, and Share Quests into the Group menu, added a compact Rules bar and member removal on Roster, and saved per-encounter combat splits on archived runs.",
        },
    },
})
