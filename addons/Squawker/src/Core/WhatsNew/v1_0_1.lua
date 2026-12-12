---@type string, SquawkerNS
local _, ns = ...

if not (ns.WhatsNew and ns.WhatsNew.Register) then
    return
end

ns.WhatsNew.Register({
    version = "1.0.1",
    date = "2026-12-06",
    headline = "Welcome to Squawker with one-click recommended setup.",
    items = {
        {
            title = "Standalone Welcome & Recommended Setup",
            body = "Moved first-time setup into its own centered dialog with a one-click Use Recommended Settings preset.",
        },
    },
})
