---@type string, SquawkerNS
local _, ns = ...

if not (ns.WhatsNew and ns.WhatsNew.Register) then
    return
end

ns.WhatsNew.Register({
    version = "1.4.0",
    date = "2026-12-12",
    headline = "Out-of-band message reactions, inline replies, and cleaner All Chat zone dividers.",
    items = {
        {
            title = "Message reactions in Guild, Party, and DMs",
            body = "Hover or right-click a message in Guild, Officer, Party/Raid, or Direct Message conversations to add quick icon reactions (with counts and tooltips showing who reacted) — completely invisible to non-Squawker clients.",
        },
        {
            title = "Inline replies with quoted previews",
            body = "Click Reply on any supported message to attach a reply banner above the compose bar. Other Squawker users see a quoted preview header above your reply, while players without Squawker just see your clean chat message.",
        },
        {
            title = "Collapsed All Chat zone dividers & sidebar zone tooltips",
            body = "All Chat now shows a single green Entered <Zone> divider across location-scoped channels instead of repeating per channel, with tooltips listing affected zoned channels and live zones on sidebar channel tooltips.",
        },
    },
})
