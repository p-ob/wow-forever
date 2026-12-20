---@type string, SquawkerNS
local _, ns = ...

if not (ns.WhatsNew and ns.WhatsNew.Register) then
    return
end

ns.WhatsNew.Register({
    version = "1.7.0",
    date = "2026-12-20",
    headline = "Native Blizzard Options subcategories, richer compose autocomplete, Guild Chat parity, Battle.net & reactions in All Chat, and Death Recap drill-down.",
    items = {
        {
            title = "Native Esc > Options > AddOns settings",
            body = "Squawker's settings now live in WoW's native AddOns options panel, organized into expandable subcategories (Chat & Filters, Alerts & Sounds, Social & Party, Blizzard UI, and Data & Updates) without collapsing your Squawker window.",
        },
        {
            title = "Smarter chat autocomplete & %t/%f tokens",
            body = "Compose autocomplete now suggests @mentions, Battle.net friends in /w, /squawk subcommands, built-in slash commands, emotes, and addon commands. Target and focus tokens (%t, %f, %n) also expand automatically before sending.",
        },
        {
            title = "Battle.net DMs, reactions & typing in All Chat",
            body = "All Chat now merges Battle.net DMs chronologically and supports message reactions, inline replies, and multi-thread typing indicators, plus Party Invite, Edit Note, and View Profile actions for online Battle.net friends.",
        },
        {
            title = "Guild Chat parity & Party Death Recap",
            body = "Social > Guild > Chat now includes the Insert Link picker, in-thread search, byte/chunk counter, Copy/Echo actions, and mention highlights. Party > Stats > Deaths adds Death Recap drill-downs showing killing blows, attackers, and damage.",
        },
        {
            title = "Per-character threads, cleaner Loot & chat fixes",
            body = "Active threads and Whisper-to-Invite are now scoped per character, Party Loot deduplicates overlapping roll entries and flags stale unresolved rolls, slash-sent messages share the full send pipeline, and surname party actions and Defense alerts work reliably.",
        },
    },
})
