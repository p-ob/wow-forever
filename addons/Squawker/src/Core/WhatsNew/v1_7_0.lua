---@type string, SquawkerNS
local _, ns = ...

if not (ns.WhatsNew and ns.WhatsNew.Register) then
    return
end

ns.WhatsNew.Register({
    version = "1.7.0",
    date = "2026-12-20",
    headline = "Settings in WoW's AddOns menu, smarter chat autocomplete, Battle.net & reactions in All Chat, Guild Chat upgrades, and Party Death Recaps.",
    items = {
        {
            title = "Settings moved to WoW's Options menu",
            body = "Squawker's settings now live right inside Esc > Options > AddOns > Squawker, split into neat sections so it's easier to find what you're looking for. Clicking the gear icon or typing /squawk settings jumps straight there without closing your chat window.",
        },
        {
            title = "Smarter typing suggestions & %t / %f shortcuts",
            body = "Typing @mentions, /w whispers (including Battle.net friends), emotes, or slash commands now pops up quick suggestions you can pick with Tab, Enter, or a click. You can also use classic WoW shortcuts like %t and %f to drop your target or focus name right into chat.",
        },
        {
            title = "Battle.net whispers & reactions in All Chat",
            body = "Your Battle.net conversations now appear right in All Chat alongside everything else, and you can react, reply, and see when friends or guildmates are typing without switching tabs. You can also invite Battle.net friends to your party, edit their note, or check their profile straight from their chat.",
        },
        {
            title = "Upgraded Guild Chat & Party Death Recaps",
            body = "The Guild Chat tab under Social now has the same handy tools as main chat — link items and abilities, search messages, highlight your name or keywords, and copy messages. In Party > Stats > Deaths, you can now click or hover a death to see what killed someone and how much damage it dealt.",
        },
        {
            title = "Alt-friendly defaults & smoother group play",
            body = "Switching alts now remembers each character's own active chat tab and Whisper-to-Invite toggle. Party Loot cleans up duplicate roll rows and flags rolls that never finished, kicking or promoting players with surnames works smoothly, and zone Defense alerts show up cleanly.",
        },
    },
})
