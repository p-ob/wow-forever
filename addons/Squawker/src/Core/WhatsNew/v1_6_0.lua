---@type string, SquawkerNS
local _, ns = ...

if not (ns.WhatsNew and ns.WhatsNew.Register) then
    return
end

ns.WhatsNew.Register({
    version = "1.6.0",
    date = "2026-12-17",
    headline = "Abilities linking, Party Sync & phase badges, Ding cards with Gratz reactions, Whisper-to-Invite, and expanded Auto-Thank.",
    items = {
        {
            title = "Abilities tab & clickable spell links",
            body = "The Insert Link picker now includes an Abilities tab for your spellbook and pet abilities. Squawker peers in Guild, Officer, Party/Raid, and DMs also see clickable blue [Ability] tooltips even when chat strips spell links.",
        },
        {
            title = "Party Sync & live phase/shard badges",
            body = "Start or stop Party Sync right from the Party Group menu, and spot PHASED, SHARD, WAR MODE, or TIMELINE mismatches on Party Roster cards with quick right-click actions to align phases or join a teammate's shard.",
        },
        {
            title = "Ding milestone cards & 12 reaction icons",
            body = "Leveling up shares a lightweight [Ding!] card with Guild and Party Squawker users featuring a one-click Gratz counter (with an optional normal-chat toggle), and reactions now include Gratz!, Hype, Cheers, Loot, and GG.",
        },
        {
            title = "Whisper-to-Invite & Auto-Thank for rez/heals",
            body = "Enable Whisper-to-Invite under Settings > Social & Party to auto-invite friends or guildmates on keywords like inv or +1, and Auto-Thank now thanks strangers who resurrect or heal you too.",
        },
        {
            title = "Paginated Share Quests & quality-of-life fixes",
            body = "Share Quests now paginates with difficulty-colored level tags, party kick/promote preserves WoW: Forever surnames, Battle.net hyperlink echoes no longer double-post, and brief zone border bounces collapse cleanly.",
        },
    },
})
