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
    elseif trimmed == "options" or trimmed == "settings" or trimmed == "config" then
        if ns.SettingsUI and ns.SettingsUI.Open then
            ns.SettingsUI.Open()
        end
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
    elseif trimmed == "trails" or string.sub(trimmed, 1, 7) == "trails " then
        local sub = string.gsub(string.sub(trimmed, 7), "^%s*(.-)%s*$", "%1")
        local settings = ns.Store.GetSettings()
        if sub == "" or sub == "toggle" then
            local nextVal = not (settings.showMapTrails ~= false)
            if ns.MapOverlay and ns.MapOverlay.SetEnabled then
                ns.MapOverlay.SetEnabled(nextVal)
            else
                settings.showMapTrails = nextVal
            end
            Commands.Print(nextVal and "World Map trails enabled." or "World Map trails hidden.")
        elseif sub == "on" then
            if ns.MapOverlay and ns.MapOverlay.SetEnabled then
                ns.MapOverlay.SetEnabled(true)
            else
                settings.showMapTrails = true
            end
            Commands.Print("World Map trails enabled.")
        elseif sub == "off" then
            if ns.MapOverlay and ns.MapOverlay.SetEnabled then
                ns.MapOverlay.SetEnabled(false)
            else
                settings.showMapTrails = false
            end
            Commands.Print("World Map trails hidden.")
        elseif sub == "session" or sub == "character" or sub == "account" then
            settings.mapTrailScope = sub
            if ns.MapOverlay and ns.MapOverlay.SetEnabled then
                ns.MapOverlay.SetEnabled(true)
            else
                settings.showMapTrails = true
            end
            Commands.Print("World Map trails scope set to " .. sub .. ".")
        elseif sub == "both" or sub == "desire" or sub == "paths" or sub == "layer both" or sub == "layer desire" or sub == "layer paths" or sub == "layer session" then
            local targetLayer = (sub == "desire" or sub == "paths" or sub == "layer desire" or sub == "layer paths") and "desire"
                or (sub == "layer session" and "session" or "both")
            settings.mapTrailLayer = targetLayer
            if ns.MapOverlay and ns.MapOverlay.Refresh then
                ns.MapOverlay.Refresh()
            end
            Commands.Print("World Map trail layer set to " .. targetLayer .. ".")
        elseif sub == "color" or sub == "color heat" or sub == "color class" or sub == "heat" or sub == "class" then
            local nextMode = (sub == "color heat" or sub == "heat") and "heat"
                or ((sub == "color class" or sub == "class") and "class"
                or ((settings.mapTrailColorMode == "class") and "heat" or "class"))
            settings.mapTrailColorMode = nextMode
            if ns.MapOverlay and ns.MapOverlay.Refresh then
                ns.MapOverlay.Refresh()
            end
            Commands.Print(nextMode == "class"
                and "World Map desire paths colored by character class."
                or "World Map desire paths colored by traffic heat.")
        elseif sub == "all" or sub == "30d" or sub == "7d" or sub == "today"
            or sub == "window all" or sub == "window 30d" or sub == "window 7d" or sub == "window today" then
            local win = string.gsub(sub, "^window%s+", "")
            settings.mapTrailWindow = win
            if ns.MapOverlay and ns.MapOverlay.Refresh then
                ns.MapOverlay.Refresh()
            end
            Commands.Print("World Map trail time window set to " .. win .. ".")
        elseif string.sub(sub, 1, 7) == "falloff" then
            local arg = string.gsub(string.sub(sub, 8), "^%s*(.-)%s*$", "%1")
            if arg == "" then
                local cur = settings.mapTrailFalloffDays or 0
                Commands.Print(cur > 0
                    and string.format("Trail auto-falloff is set to %d days.", cur)
                    or "Trail auto-falloff is off (keeping all paths).")
            elseif arg == "off" or arg == "none" or arg == "0" then
                settings.mapTrailFalloffDays = 0
                Commands.Print("Trail auto-falloff disabled.")
            else
                local days = tonumber(arg)
                if days and days >= 1 then
                    local rounded = math.floor(days)
                    settings.mapTrailFalloffDays = rounded
                    local pruned = (ns.Trails and ns.Trails.PruneExpired) and ns.Trails.PruneExpired() or 0
                    Commands.Print(string.format("Trail auto-falloff set to %d days (%d expired path(s) pruned).", rounded, pruned))
                else
                    Commands.Print("Usage: /scriv trails falloff <days|off>")
                end
            end
        elseif sub == "transit" or sub == "taxi" then
            local nextVal = not (settings.showTransitTrails ~= false)
            settings.showTransitTrails = nextVal
            settings.includeTaxiTrails = nextVal
            if ns.MapOverlay and ns.MapOverlay.Refresh then
                ns.MapOverlay.Refresh()
            end
            Commands.Print(nextVal
                and "Flight paths, boats, and zeppelins shown on map trails."
                or "Flight paths, boats, and zeppelins hidden on map trails.")
        elseif sub == "clear" or sub == "clear session" then
            if ns.Trails and ns.Trails.ResetSession then
                ns.Trails.ResetSession()
            end
            Commands.Print("Cleared session map trail.")
        elseif sub == "clear character" then
            if ns.Trails and ns.Trails.ClearCharacterTrails then
                ns.Trails.ClearCharacterTrails()
            end
            Commands.Print("Cleared this character's saved desire paths.")
        else
            Commands.Print("Usage: /scriv trails [on|off|session|character|account|both|paths|heat|class|all|30d|7d|today|falloff <days|off>|transit|clear [session|character]]")
        end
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
        Commands.Print("  /scriv options — Open Scrivener in WoW's AddOn Options menu")
        Commands.Print("  /scriv summary [session|account] — Print quick stats to chat")
        Commands.Print("  /scriv note <text> — Pen a custom entry into your Chronicle")
        Commands.Print("  /scriv reset — Reset current session stats")
        Commands.Print("  /scriv seed — Sync lifetime stats from WoW")
        Commands.Print("  /scriv toasts — Toggle Deed unlock toast banners")
        Commands.Print("  /scriv trails [session|character|account|clear] — Toggle or configure World Map trails")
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
