---@type string, ScrivenerNS
local _, ns = ...

---@type ScrivenerCommandsModule
---@diagnostic disable-next-line: missing-fields
local Commands = {}
ns.Commands = Commands

local PREFIX = "|cffe6c27aScrivener:|r "

---@param text string
function Commands.Print(text)
    if DEFAULT_CHAT_FRAME and type(DEFAULT_CHAT_FRAME.AddMessage) == "function" then
        DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. text)
    end
end

---@param scope? ScrivenerScope
function Commands.PrintSummary(scope)
    local activeScope = scope or "character"
    local bucket = ns.Store.GetBucketForScope(activeScope)
    local c = bucket.counters
    local scopeLabel = activeScope == "session" and "Session"
        or (activeScope == "account" and "Account" or "Character")
    Commands.Print(string.format(
        "[%s] Jumps: %s | Kills: %s | Deaths: %s | Quests: %s | Time: %s",
        scopeLabel,
        ns.Catalog.FormatCount(c.jumps_total or 0),
        ns.Catalog.FormatCount(c.kills_total or 0),
        ns.Catalog.FormatCount(c.deaths_total or 0),
        ns.Catalog.FormatCount(c.quests_completed or 0),
        ns.Catalog.FormatDuration(c.time_tracked or 0)
    ))
end

---@param msg? string
function Commands.Handle(msg)
    local rawTrimmed = string.gsub(msg or "", "^%s*(.-)%s*$", "%1")
    local trimmed = string.lower(rawTrimmed)
    if trimmed == "" or trimmed == "toggle" or trimmed == "show" then
        ns.UI.Toggle()
    elseif trimmed == "hide" then
        ns.UI.Hide()
    elseif trimmed == "summary" or trimmed == "stats" then
        Commands.PrintSummary("character")
    elseif trimmed == "summary session" or trimmed == "session" then
        Commands.PrintSummary("session")
    elseif trimmed == "summary account" or trimmed == "account" then
        Commands.PrintSummary("account")
    elseif trimmed == "reset" or trimmed == "reset session" then
        ns.Store.ResetSession()
        ns.UI.Refresh()
        Commands.Print("Session stats reset.")
    elseif trimmed == "seed" then
        local count = ns.Seeder and ns.Seeder.SeedFromWoW(true) or 0
        ns.UI.Refresh()
        if count > 0 then
            Commands.Print(string.format("Synced %d lifetime stat(s) from WoW.", count))
        else
            Commands.Print("Requested /played and checked WoW stats (already up to date).")
        end
    elseif trimmed == "toasts" then
        local nextVal = not (ns.Store.GetSettings().showDeedToasts ~= false)
        ns.Store.GetSettings().showDeedToasts = nextVal
        ns.UI.Refresh()
        Commands.Print(nextVal and "Deed unlock banners enabled." or "Deed unlock banners muted.")
    elseif trimmed == "minimap" then
        local nextShown = not (ns.Store.GetSettings().showMinimapButton ~= false)
        ns.MinimapButton.SetShown(nextShown)
        Commands.Print(nextShown and "Minimap button shown." or "Minimap button hidden.")
    elseif string.sub(trimmed, 1, 5) == "note " then
        local rawNote = string.gsub(string.sub(rawTrimmed, 6), "^%s*(.-)%s*$", "%1")
        local zone = type(GetRealZoneText) == "function" and GetRealZoneText() or nil
        if type(issecretvalue) == "function" and issecretvalue(zone) then
            zone = nil
        end
        if ns.Store.AddChronicleEntry("note", rawNote, zone) then
            ns.UI.Refresh()
            Commands.Print("Recorded chronicle note.")
        else
            Commands.Print("Usage: /scriv note <your note>")
        end
    elseif trimmed == "help" then
        Commands.Print("Commands:")
        Commands.Print("  /scriv — Toggle the Scrivener ledger window")
        Commands.Print("  /scriv summary [session|account] — Print quick stats to chat")
        Commands.Print("  /scriv note <text> — Pen a custom entry into your Chronicle")
        Commands.Print("  /scriv reset — Reset current session stats")
        Commands.Print("  /scriv seed — Sync lifetime stats from WoW")
        Commands.Print("  /scriv toasts — Toggle Deed unlock toast banners")
        Commands.Print("  /scriv minimap — Toggle the minimap button")
    else
        Commands.Print("Unknown command. Try /scriv help.")
    end
end

function Commands.Register()
    _G["SLASH_SCRIVENER1"] = "/scriv"
    _G["SLASH_SCRIVENER2"] = "/scrivener"
    SlashCmdList["SCRIVENER"] = function(msg)
        Commands.Handle(msg)
    end
end
