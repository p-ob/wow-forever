---@type string, SquawkerNS
local _, ns = ...

if not (ns.WhatsNew and ns.WhatsNew.Register) then
    return
end

ns.WhatsNew.Register({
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
})
